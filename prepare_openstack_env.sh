#!/bin/bash

# Function to print status
print_status() {
    if [ "$1" -eq 0 ]; then
        echo -e "\e[32m[PASS]\e[0m $2"
    else
        echo -e "\e[31m[FAIL]\e[0m $2"
    fi
}

print_info() {
    echo -e "\e[34m[INFO]\e[0m $1"
}

echo "========================================================"
echo "OpenStack DevStack Prerequisites Check & Setup"
echo "========================================================"

# INN-18: Hardware & OS Verification
print_info "Checking System Requirements..."

# OS Check
if lsb_release -d | grep -q "Ubuntu 24.04"; then
    print_status 0 "OS is Ubuntu 24.04"
else
    print_status 1 "OS is NOT Ubuntu 24.04 (Found: $(lsb_release -d | cut -f2))"
fi

# Disk Space Check (Need >= 50GB)
# Get available space in GB (rounded down)
ROOT_AVAIL_GB=$(df -BG / | awk 'NR==2 {print $4}' | tr -d 'G')
if [ "$ROOT_AVAIL_GB" -ge 50 ]; then
    print_status 0 "Disk Space: ${ROOT_AVAIL_GB}GB available (>= 50GB)"
else
    print_status 1 "Disk Space: ${ROOT_AVAIL_GB}GB available (< 50GB)"
fi

# RAM Check (Need >= 8GB)
# Get total RAM in MB
Total_Mem=$(free -m | awk '/^Mem:/{print $2}')
if [ "$Total_Mem" -ge 7800 ]; then # allowing slight margin below 8192
    print_status 0 "RAM: $(free -h | awk '/^Mem:/{print $2}') (>= 8GB)"
else
    print_status 1 "RAM: $(free -h | awk '/^Mem:/{print $2}') (< 8GB)"
fi

# Kernel Check
print_info "Kernel Version: $(uname -r)"

echo ""

# INN-22: Manage NetworkManager and UFW
print_info "Managing Network Services..."

# Detect connection type to decide NetworkManager handling
DEFAULT_IFACE=$(ip route show default | awk '/default/ {print $5}' | head -n1)
if iw dev "$DEFAULT_IFACE" info &>/dev/null 2>&1 || [[ "$DEFAULT_IFACE" == w* ]]; then
    CONN_TYPE="WIFI"
else
    CONN_TYPE="ETHERNET"
fi

# NetworkManager - Only disable if on Ethernet (Wi-Fi needs it!)
if [ "$CONN_TYPE" == "ETHERNET" ]; then
    if systemctl is-active --quiet NetworkManager; then
        echo "Stopping and disabling NetworkManager (Ethernet mode)..."
        sudo systemctl stop NetworkManager
        sudo systemctl disable NetworkManager
        if ! systemctl is-active --quiet NetworkManager; then
            print_status 0 "NetworkManager stopped and disabled (Ethernet mode)"
        else
            print_status 1 "Failed to stop NetworkManager"
        fi
    else
        print_status 0 "NetworkManager is already inactive"
    fi
else
    print_info "Keeping NetworkManager active (required for Wi-Fi connectivity)"
    print_info "DevStack will use internal networking only - this is expected for Wi-Fi"
    print_status 0 "NetworkManager kept active for Wi-Fi"
fi

# UFW
if sudo ufw status | grep -q "Status: active"; then
    echo "Disabling UFW..."
    sudo ufw disable
    print_status 0 "UFW disabled"
else
    print_status 0 "UFW is already disabled"
fi

echo ""

# INN-27: DNS & VPN Check
print_info "Checking DNS Configuration..."
if command -v nmcli >/dev/null 2>&1; then
    nmcli dev show | grep DNS
else
    grep "nameserver" /etc/resolv.conf
fi
print_info "Please verify above DNS settings do not interfere with local resolution (e.g. corporate VPNs)."

echo ""
echo "========================================================"
echo "Preparation Complete."
echo "========================================================"
