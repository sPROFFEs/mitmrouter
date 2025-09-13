# MITM Router Tool

![Architecture Diagram](arch.jpg)

## Overview

This tool sets up a Linux-based router that can intercept and analyze network traffic for **security research and testing purposes**. It creates a controlled network environment where IoT devices or other network clients can be analyzed for security vulnerabilities, protocol compliance, and traffic patterns.

## ⚠️ Legal and Ethical Notice

**IMPORTANT**: This tool is intended for:
- Security research and testing
- Educational purposes
- Testing your own devices and networks
- Authorized penetration testing

**DO NOT** use this tool on networks or devices you do not own or have explicit permission to test. Unauthorized interception of network traffic may violate laws in your jurisdiction.

## Architecture

The tool creates a bridged network setup where:
1. **IoT Devices** connect via WiFi (hostapd) or Ethernet
2. **Bridge Interface (br0)** combines WiFi and Ethernet connections
3. **iptables rules** redirect traffic to analysis tools
4. **mitmproxy** (SSL proxy tool) analyzes intercepted traffic
5. **WAN interface** provides internet connectivity

## Prerequisites

- Linux system with root access
- Network interfaces: WiFi adapter (with AP mode support), Ethernet interface(s)
- Required packages: `hostapd`, `dnsmasq`, `bridge-utils`, `iptables`

```bash
# Install required packages (Ubuntu/Debian)
sudo apt update
sudo apt install hostapd dnsmasq bridge-utils iptables-persistent

# Install mitmproxy for traffic analysis
pip install mitmproxy
```

## Usage

1. **Run the tool with root privileges:**
   ```bash
   sudo ./mitmrouter_menu.sh
   ```

2. **Configure interfaces (Menu Option 4):**
   - Set your WAN interface (internet connection)
   - Set your LAN interface (wired network)
   - Set your WiFi interface (must support AP mode)

3. **Configure WiFi settings (Menu Option 5):**
   - Set SSID name
   - Set WiFi password
   - Choose channel and country code

4. **Configure network settings (Menu Option 6):**
   - Set IP range for your test network
   - Configure DHCP settings
   - Set DNS server

5. **Start the router (Menu Option 2):**
   - Creates bridge interface
   - Starts WiFi access point
   - Starts DHCP server
   - Sets up routing rules

6. **Manage MITM rules (Menu Option 7):**
   - Add traffic redirection rules
   - Redirect HTTP/HTTPS traffic to analysis tools
   - Save/load rule configurations

## Configuration Files

- `mitmrouter.conf` - Main configuration file
- `mitm_rules.conf` - Saved iptables rules
- `mitmrouter.log` - Activity logs

## Example Use Cases

### IoT Security Testing
Test IoT devices for:
- Unencrypted communications
- Certificate validation issues
- API security flaws
- Data leakage

### Network Protocol Analysis
Analyze network protocols:
- HTTP/HTTPS traffic patterns
- Custom IoT protocols
- Authentication mechanisms
- Data encryption implementation

### Educational Purposes
Learn about:
- Network security concepts
- Traffic analysis techniques
- Router configuration
- Linux networking

## Traffic Analysis

Once the router is running and MITM rules are configured, you can use tools like:

```bash
# Start mitmproxy to analyze HTTP/HTTPS traffic
mitmproxy -p 8080 --set confdir=~/.mitmproxy

# Or use mitmweb for browser-based interface
mitmweb -p 8080 --web-port 8081
```

## Menu Options

1. **Show Status** - Display current router and service status
2. **Start Router** - Initialize the MITM router setup
3. **Stop Router** - Shutdown router and clean up
4. **Configure Interfaces** - Set network interface assignments
5. **Configure WiFi Settings** - Set SSID, password, channel
6. **Configure Network Settings** - Set IP ranges and DHCP
7. **Manage MITM Rules** - Add/remove traffic redirection rules
8. **Show Logs** - View system and service logs
9. **View Current Configuration** - Display current settings
10. **Exit** - Quit the application

## Troubleshooting

### WiFi Interface Issues
- Ensure your WiFi adapter supports AP mode: `iw list | grep "Supported interface modes"`
- Check if interface is being used by NetworkManager: `nmcli device status`

### Bridge Setup Issues
- Verify bridge-utils is installed: `which brctl`
- Check kernel bridge support: `lsmod | grep bridge`

### Service Startup Issues
- Check hostapd logs: `journalctl -u hostapd`
- Check dnsmasq logs: `journalctl -u dnsmasq`
- Verify interface permissions and driver support

## Security Considerations

- Always use this tool in isolated test environments
- Be aware of local laws regarding network monitoring
- Implement proper access controls on your test network
- Secure any captured traffic data appropriately
- Consider the privacy implications of traffic analysis

## Acknowledgments

This project is based on the original work by [nmatt0](https://github.com/nmatt0). Original repository: https://github.com/nmatt0

## License

This tool is for educational and security research purposes only. Users are responsible for ensuring compliance with applicable laws and regulations.