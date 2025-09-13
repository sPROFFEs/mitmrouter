#!/bin/bash

CONFIG_FILE="mitmrouter.conf"
LOG_FILE="mitmrouter.log"
DNSMASQ_CONF="tmp_dnsmasq.conf"
HOSTAPD_CONF="tmp_hostapd.conf"
MITM_RULES_FILE="mitm_rules.conf"

load_config() {
    if [[ -f "$CONFIG_FILE" ]]; then
        source "$CONFIG_FILE"
    else
        BR_IFACE="br0"
        WAN_IFACE="eth0"
        LAN_IFACE="eth1"
        WIFI_IFACE="wlan0"
        WIFI_SSID="MITM_Router"
        WIFI_PASSWORD="changeme123"
        WIFI_CHANNEL="11"
        WIFI_COUNTRY="US"
        LAN_IP="192.168.200.1"
        LAN_SUBNET="255.255.255.0"
        LAN_DHCP_START="192.168.200.10"
        LAN_DHCP_END="192.168.200.100"
        LAN_DNS_SERVER="1.1.1.1"
        save_config
    fi
}

save_config() {
    cat > "$CONFIG_FILE" << EOF
BR_IFACE="$BR_IFACE"
WAN_IFACE="$WAN_IFACE"
LAN_IFACE="$LAN_IFACE"
WIFI_IFACE="$WIFI_IFACE"
WIFI_SSID="$WIFI_SSID"
WIFI_PASSWORD="$WIFI_PASSWORD"
WIFI_CHANNEL="$WIFI_CHANNEL"
WIFI_COUNTRY="$WIFI_COUNTRY"
LAN_IP="$LAN_IP"
LAN_SUBNET="$LAN_SUBNET"
LAN_DHCP_START="$LAN_DHCP_START"
LAN_DHCP_END="$LAN_DHCP_END"
LAN_DNS_SERVER="$LAN_DNS_SERVER"
EOF
    echo "Configuration saved to $CONFIG_FILE"
}

log_message() {
    echo "$(date '+%Y-%m-%d %H:%M:%S') - $1" | tee -a "$LOG_FILE"
}

check_root() {
    if [[ $EUID -ne 0 ]]; then
        echo "This script must be run as root (use sudo)"
        exit 1
    fi
}

detect_interfaces() {
    echo "Detecting network interfaces..."
    echo "Available interfaces:"
    ip link show | grep -E '^[0-9]+:' | cut -d: -f2 | tr -d ' ' | grep -v lo
    echo ""
}

validate_interface() {
    local iface="$1"
    if ! ip link show "$iface" &>/dev/null; then
        echo "Interface $iface not found!"
        return 1
    fi
    return 0
}

check_wifi_capability() {
    local iface="$1"
    if ! iw dev "$iface" info &>/dev/null; then
        echo "Interface $iface is not a WiFi interface!"
        return 1
    fi

    if ! iw phy "phy$(iw dev $iface info | grep wiphy | cut -d' ' -f2)" info | grep -q "* AP"; then
        echo "Interface $iface does not support AP mode!"
        return 1
    fi

    return 0
}

show_status() {
    clear
    echo "================================"
    echo "    MITM Router Status"
    echo "================================"

    echo -e "\n[Bridge Status]"
    if ip link show "$BR_IFACE" &>/dev/null; then
        echo "✓ Bridge $BR_IFACE is UP"
        ip addr show "$BR_IFACE" | grep "inet "
    else
        echo "✗ Bridge $BR_IFACE is DOWN"
    fi

    echo -e "\n[Interface Status]"
    for iface in "$WAN_IFACE" "$LAN_IFACE" "$WIFI_IFACE"; do
        if ip link show "$iface" &>/dev/null; then
            status=$(ip link show "$iface" | grep -o "state [A-Z]*" | cut -d' ' -f2)
            echo "• $iface: $status"
        else
            echo "• $iface: NOT FOUND"
        fi
    done

    echo -e "\n[Service Status]"
    if pgrep dnsmasq > /dev/null; then
        echo "✓ DHCP Server (dnsmasq) running"
    else
        echo "✗ DHCP Server (dnsmasq) stopped"
    fi

    if pgrep hostapd > /dev/null; then
        echo "✓ WiFi Access Point (hostapd) running"
    else
        echo "✗ WiFi Access Point (hostapd) stopped"
    fi

    echo -e "\n[MITM Rules]"
    local mitm_rules=$(iptables -t nat -L PREROUTING | grep -c "REDIRECT")
    echo "Active MITM redirect rules: $mitm_rules"

    echo -e "\n[Connected Clients]"
    if [[ -f "/var/lib/dhcp/dhcpd.leases" ]] || [[ -f "/tmp/dhcp.leases" ]]; then
        lease_file="/var/lib/dhcp/dhcpd.leases"
        [[ -f "/tmp/dhcp.leases" ]] && lease_file="/tmp/dhcp.leases"
        awk '/lease/ { ip = $2 } /client-hostname/ { hostname = $2; gsub(/[";]/, "", hostname) } /binding state active/ { print "• " ip " (" hostname ")" }' "$lease_file" 2>/dev/null || echo "No active leases found"
    else
        echo "DHCP lease file not found"
    fi

    echo -e "\nPress any key to continue..."
    read -n 1
}

configure_interfaces() {
    clear
    echo "================================"
    echo "   Interface Configuration"
    echo "================================"

    detect_interfaces

    echo "Current configuration:"
    echo "WAN Interface: $WAN_IFACE"
    echo "LAN Interface: $LAN_IFACE"
    echo "WiFi Interface: $WIFI_IFACE"
    echo ""

    read -p "Configure WAN interface [$WAN_IFACE]: " new_wan
    [[ -n "$new_wan" ]] && WAN_IFACE="$new_wan"

    read -p "Configure LAN interface [$LAN_IFACE]: " new_lan
    [[ -n "$new_lan" ]] && LAN_IFACE="$new_lan"

    read -p "Configure WiFi interface [$WIFI_IFACE]: " new_wifi
    [[ -n "$new_wifi" ]] && WIFI_IFACE="$new_wifi"

    echo "Validating interfaces..."
    for iface in "$WAN_IFACE" "$LAN_IFACE" "$WIFI_IFACE"; do
        if ! validate_interface "$iface"; then
            echo "Please check your interface configuration."
            read -p "Press any key to continue..."
            return 1
        fi
    done

    if ! check_wifi_capability "$WIFI_IFACE"; then
        echo "Please select a different WiFi interface."
        read -p "Press any key to continue..."
        return 1
    fi

    echo "✓ All interfaces validated successfully!"
    save_config
    read -p "Press any key to continue..."
}

configure_wifi() {
    clear
    echo "================================"
    echo "    WiFi Configuration"
    echo "================================"

    echo "Current WiFi settings:"
    echo "SSID: $WIFI_SSID"
    echo "Password: $WIFI_PASSWORD"
    echo "Channel: $WIFI_CHANNEL"
    echo "Country: $WIFI_COUNTRY"
    echo ""

    read -p "WiFi SSID [$WIFI_SSID]: " new_ssid
    [[ -n "$new_ssid" ]] && WIFI_SSID="$new_ssid"

    read -p "WiFi Password [$WIFI_PASSWORD]: " new_password
    [[ -n "$new_password" ]] && WIFI_PASSWORD="$new_password"

    read -p "WiFi Channel [$WIFI_CHANNEL]: " new_channel
    [[ -n "$new_channel" ]] && WIFI_CHANNEL="$new_channel"

    read -p "Country Code [$WIFI_COUNTRY]: " new_country
    [[ -n "$new_country" ]] && WIFI_COUNTRY="$new_country"

    save_config
    echo "WiFi configuration saved!"
    read -p "Press any key to continue..."
}

configure_network() {
    clear
    echo "================================"
    echo "   Network Configuration"
    echo "================================"

    echo "Current network settings:"
    echo "LAN IP: $LAN_IP"
    echo "Subnet Mask: $LAN_SUBNET"
    echo "DHCP Range: $LAN_DHCP_START - $LAN_DHCP_END"
    echo "DNS Server: $LAN_DNS_SERVER"
    echo ""

    read -p "LAN IP Address [$LAN_IP]: " new_ip
    [[ -n "$new_ip" ]] && LAN_IP="$new_ip"

    read -p "Subnet Mask [$LAN_SUBNET]: " new_subnet
    [[ -n "$new_subnet" ]] && LAN_SUBNET="$new_subnet"

    read -p "DHCP Start IP [$LAN_DHCP_START]: " new_start
    [[ -n "$new_start" ]] && LAN_DHCP_START="$new_start"

    read -p "DHCP End IP [$LAN_DHCP_END]: " new_end
    [[ -n "$new_end" ]] && LAN_DHCP_END="$new_end"

    read -p "DNS Server [$LAN_DNS_SERVER]: " new_dns
    [[ -n "$new_dns" ]] && LAN_DNS_SERVER="$new_dns"

    save_config
    echo "Network configuration saved!"
    read -p "Press any key to continue..."
}

manage_mitm_rules() {
    clear
    echo "================================"
    echo "    MITM Rules Management"
    echo "================================"

    echo "1. View current MITM rules"
    echo "2. Add HTTP redirect rule"
    echo "3. Add HTTPS redirect rule"
    echo "4. Add custom redirect rule"
    echo "5. Remove all MITM rules"
    echo "6. Save current rules"
    echo "7. Load saved rules"
    echo "8. Back to main menu"
    echo ""
    read -p "Select option [1-8]: " mitm_choice

    case $mitm_choice in
        1)
            echo "Current MITM rules:"
            iptables -t nat -L PREROUTING -n --line-numbers | grep REDIRECT
            ;;
        2)
            read -p "Target IP address: " target_ip
            read -p "Redirect to port [8080]: " redirect_port
            [[ -z "$redirect_port" ]] && redirect_port="8080"
            iptables -t nat -A PREROUTING -i "$BR_IFACE" -p tcp -d "$target_ip" --dport 80 -j REDIRECT --to-ports "$redirect_port"
            log_message "Added HTTP redirect rule: $target_ip:80 -> :$redirect_port"
            ;;
        3)
            read -p "Target IP address: " target_ip
            read -p "Redirect to port [8443]: " redirect_port
            [[ -z "$redirect_port" ]] && redirect_port="8443"
            iptables -t nat -A PREROUTING -i "$BR_IFACE" -p tcp -d "$target_ip" --dport 443 -j REDIRECT --to-ports "$redirect_port"
            log_message "Added HTTPS redirect rule: $target_ip:443 -> :$redirect_port"
            ;;
        4)
            read -p "Target IP address: " target_ip
            read -p "Target port: " target_port
            read -p "Redirect to port: " redirect_port
            iptables -t nat -A PREROUTING -i "$BR_IFACE" -p tcp -d "$target_ip" --dport "$target_port" -j REDIRECT --to-ports "$redirect_port"
            log_message "Added custom redirect rule: $target_ip:$target_port -> :$redirect_port"
            ;;
        5)
            iptables -t nat -F PREROUTING
            log_message "Removed all MITM rules"
            echo "All MITM rules removed!"
            ;;
        6)
            iptables-save | grep "PREROUTING.*REDIRECT" > "$MITM_RULES_FILE"
            echo "MITM rules saved to $MITM_RULES_FILE"
            ;;
        7)
            if [[ -f "$MITM_RULES_FILE" ]]; then
                while read -r rule; do
                    iptables-restore <<< "$rule"
                done < "$MITM_RULES_FILE"
                echo "MITM rules loaded from $MITM_RULES_FILE"
            else
                echo "No saved rules file found!"
            fi
            ;;
        8)
            return
            ;;
        *)
            echo "Invalid option!"
            ;;
    esac

    [[ $mitm_choice != 8 ]] && read -p "Press any key to continue..."
}

start_router() {
    clear
    echo "================================"
    echo "    Starting MITM Router"
    echo "================================"

    log_message "Starting MITM router setup"

    echo "Stopping existing services..."
    killall wpa_supplicant dnsmasq hostapd 2>/dev/null

    echo "Resetting network interfaces..."
    for iface in "$LAN_IFACE" "$BR_IFACE" "$WIFI_IFACE"; do
        ifconfig "$iface" 0.0.0.0 2>/dev/null
        ifconfig "$iface" down 2>/dev/null
    done
    brctl delbr "$BR_IFACE" 2>/dev/null

    echo "Creating configuration files..."
    cat > "$DNSMASQ_CONF" << EOF
interface=$BR_IFACE
dhcp-range=$LAN_DHCP_START,$LAN_DHCP_END,$LAN_SUBNET,12h
dhcp-option=6,$LAN_DNS_SERVER
dhcp-leasefile=/tmp/dhcp.leases
log-dhcp
EOF

    cat > "$HOSTAPD_CONF" << EOF
interface=$WIFI_IFACE
bridge=$BR_IFACE
ssid=$WIFI_SSID
country_code=$WIFI_COUNTRY
hw_mode=g
channel=$WIFI_CHANNEL
wpa=2
wpa_passphrase=$WIFI_PASSWORD
wpa_key_mgmt=WPA-PSK
wpa_pairwise=CCMP
ieee80211n=1
EOF

    echo "Bringing up interfaces and bridge..."
    ifconfig "$WIFI_IFACE" up
    ifconfig "$WAN_IFACE" up
    ifconfig "$LAN_IFACE" up
    brctl addbr "$BR_IFACE"
    brctl addif "$BR_IFACE" "$LAN_IFACE"
    ifconfig "$BR_IFACE" up

    echo "Setting up iptables..."
    iptables --flush
    iptables -t nat --flush
    iptables -t nat -A POSTROUTING -o "$WAN_IFACE" -j MASQUERADE
    iptables -A FORWARD -m conntrack --ctstate RELATED,ESTABLISHED -j ACCEPT
    iptables -A FORWARD -i "$BR_IFACE" -o "$WAN_IFACE" -j ACCEPT

    echo "Setting static IP on bridge interface..."
    ifconfig "$BR_IFACE" inet "$LAN_IP" netmask "$LAN_SUBNET"

    echo "Starting DHCP server..."
    dnsmasq -C "$DNSMASQ_CONF" &

    echo "Starting WiFi Access Point..."
    hostapd "$HOSTAPD_CONF" &

    sleep 3

    if pgrep dnsmasq > /dev/null && pgrep hostapd > /dev/null; then
        echo "✓ MITM Router started successfully!"
        log_message "MITM router started successfully"
        echo "SSID: $WIFI_SSID"
        echo "Gateway: $LAN_IP"
        echo "DHCP Range: $LAN_DHCP_START - $LAN_DHCP_END"
    else
        echo "✗ Failed to start some services. Check the logs."
        log_message "Failed to start MITM router services"
    fi

    read -p "Press any key to continue..."
}

stop_router() {
    clear
    echo "================================"
    echo "    Stopping MITM Router"
    echo "================================"

    log_message "Stopping MITM router"

    echo "Stopping services..."
    killall wpa_supplicant dnsmasq hostapd 2>/dev/null

    echo "Resetting network interfaces..."
    for iface in "$LAN_IFACE" "$BR_IFACE" "$WIFI_IFACE"; do
        ifconfig "$iface" 0.0.0.0 2>/dev/null
        ifconfig "$iface" down 2>/dev/null
    done
    brctl delbr "$BR_IFACE" 2>/dev/null

    echo "Clearing iptables..."
    iptables --flush
    iptables -t nat --flush

    echo "Cleaning up temporary files..."
    rm -f "$DNSMASQ_CONF" "$HOSTAPD_CONF"

    echo "✓ MITM Router stopped successfully!"
    log_message "MITM router stopped successfully"

    read -p "Press any key to continue..."
}

show_logs() {
    clear
    echo "================================"
    echo "        System Logs"
    echo "================================"

    echo "[Recent MITM Router Logs]"
    if [[ -f "$LOG_FILE" ]]; then
        tail -20 "$LOG_FILE"
    else
        echo "No logs found."
    fi

    echo -e "\n[DHCP Logs]"
    journalctl -u dnsmasq --no-pager -n 10 2>/dev/null || echo "No DHCP logs available"

    echo -e "\n[WiFi AP Logs]"
    journalctl -u hostapd --no-pager -n 10 2>/dev/null || echo "No WiFi AP logs available"

    read -p "Press any key to continue..."
}

main_menu() {
    while true; do
        clear
        echo "================================"
        echo "      MITM Router Manager"
        echo "================================"
        echo ""
        echo "1.  Show Status"
        echo "2.  Start Router"
        echo "3.  Stop Router"
        echo "4.  Configure Interfaces"
        echo "5.  Configure WiFi Settings"
        echo "6.  Configure Network Settings"
        echo "7.  Manage MITM Rules"
        echo "8.  Show Logs"
        echo "9.  View Current Configuration"
        echo "10. Exit"
        echo ""
        echo "Current Status: $(pgrep dnsmasq > /dev/null && pgrep hostapd > /dev/null && echo "RUNNING" || echo "STOPPED")"
        echo ""
        read -p "Select option [1-10]: " choice

        case $choice in
            1) show_status ;;
            2) start_router ;;
            3) stop_router ;;
            4) configure_interfaces ;;
            5) configure_wifi ;;
            6) configure_network ;;
            7) manage_mitm_rules ;;
            8) show_logs ;;
            9)
                clear
                echo "Current Configuration:"
                cat "$CONFIG_FILE"
                read -p "Press any key to continue..."
                ;;
            10)
                echo "Exiting..."
                exit 0
                ;;
            *)
                echo "Invalid option!"
                sleep 1
                ;;
        esac
    done
}

SCRIPT_RELATIVE_DIR=$(dirname "${BASH_SOURCE[0]}")
cd "$SCRIPT_RELATIVE_DIR"

check_root
load_config
main_menu