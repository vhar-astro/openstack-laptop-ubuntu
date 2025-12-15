#!/bin/bash

# Function to print status
print_status() {
    if [ "$1" -eq 0 ]; then
        echo -e "\e[32m[PASS]\e[0m $2"
    else
        echo -e "\e[31m[FAIL]\e[0m $2"
        exit 1
    fi
}

print_info() {
    echo -e "\e[34m[INFO]\e[0m $1"
}

STACK_HOME="/opt/stack"
DEVSTACK_DIR="$STACK_HOME/devstack"
LOCAL_CONF="$DEVSTACK_DIR/local.conf"

echo "========================================================"
echo "OpenStack Network Configuration Generator"
echo "========================================================"

# INN-20: Determine connectivity
print_info "Detecting active network interface..."

# Find the interface with the default route
DEFAULT_IFACE=$(ip route show default | awk '/default/ {print $5}' | head -n1)

if [ -z "$DEFAULT_IFACE" ]; then
    echo "Error: No default route found. Cannot determine connectivity."
    exit 1
fi

print_info "Active Interface: $DEFAULT_IFACE"

# Check if it's Wi-Fi (usually starts with w or wl)
# Or check based on wireless extensions
if iw dev "$DEFAULT_IFACE" info &>/dev/null 2>&1 || [[ "$DEFAULT_IFACE" == w* ]]; then
    CONN_TYPE="WIFI"
    print_info "Connectivity Type: Wi-Fi (Detected)"
else
    CONN_TYPE="ETHERNET"
    print_info "Connectivity Type: Ethernet (Detected)"
fi

# Override for this specific run based on my previous analysis 
# if the detection is ambiguous (e.g. if I was on a VM bridging to wifi).
# But the 'ip a' output clearly showed wlp0s20f3 as UP and enp... as DOWN.

# INN-24: Configure settings
echo ""
print_info "Generating local.conf configuration..."

# Get current IP address for HOST_IP (important for stable config)
HOST_IP=$(ip -4 addr show "$DEFAULT_IFACE" | grep -oP '(?<=inet\s)\d+(\.\d+){3}' | head -n1)
print_info "Detected HOST_IP: $HOST_IP"

# Prepare content
CONF_CONTENT="[[local|localrc]]
# User settings
ADMIN_PASSWORD=secret
DATABASE_PASSWORD=\$ADMIN_PASSWORD
RABBIT_PASSWORD=\$ADMIN_PASSWORD
SERVICE_PASSWORD=\$ADMIN_PASSWORD

# Lock host IP (prevents issues if DHCP changes)
HOST_IP=$HOST_IP
SERVICE_HOST=$HOST_IP

# Network Configuration
"

if [ "$CONN_TYPE" == "WIFI" ]; then
    print_info "Applying NAT/Private Networking configuration (Wi-Fi optimized)..."
    CONF_CONTENT+="# Wi-Fi / NAT Configuration - Using internal networks only
# Provider networking disabled (Wi-Fi cannot bridge due to MAC/promiscuous limitations)
Q_USE_PROVIDER_NETWORKING=False

# ML2 Plugin Configuration (REQUIRED for Neutron)
Q_PLUGIN=ml2
Q_AGENT=openvswitch
Q_ML2_PLUGIN_MECHANISM_DRIVERS=openvswitch
Q_ML2_TENANT_NETWORK_TYPE=vxlan
ENABLE_TENANT_TUNNELS=True
TUNNEL_TYPE=vxlan

# Network Ranges
FIXED_RANGE=10.0.0.0/24
NETWORK_GATEWAY=10.0.0.1
FLOATING_RANGE=172.24.4.0/24
PUBLIC_NETWORK_GATEWAY=172.24.4.1
Q_FLOATING_ALLOCATION_POOL=start=172.24.4.100,end=172.24.4.200

# OVS Configuration
OVS_PHYSICAL_BRIDGE=br-ex
PUBLIC_BRIDGE=br-ex
OVS_BRIDGE_MAPPINGS=public:br-ex

# Disable IPv6 (simpler for laptop deployment)
IP_VERSION=4
"
else
    print_info "Applying Provider Networking configuration (Ethernet)..."
    CONF_CONTENT+="# Ethernet / Provider Configuration
Q_USE_PROVIDER_NETWORKING=True

# ML2 Plugin Configuration (REQUIRED for Neutron)
Q_PLUGIN=ml2
Q_AGENT=openvswitch
Q_ML2_PLUGIN_MECHANISM_DRIVERS=openvswitch
Q_ML2_TENANT_NETWORK_TYPE=vxlan
ENABLE_TENANT_TUNNELS=True
TUNNEL_TYPE=vxlan

# Provider network interface
PUBLIC_INTERFACE=$DEFAULT_IFACE

# Network Ranges (adjust based on your physical network)
FLOATING_RANGE=192.168.1.224/27
FIXED_RANGE=10.0.0.0/24
NETWORK_GATEWAY=10.0.0.1

# OVS Configuration
OVS_PHYSICAL_BRIDGE=br-ex
PUBLIC_BRIDGE=br-ex
OVS_BRIDGE_MAPPINGS=public:br-ex

# Disable IPv6 (simpler for laptop deployment)
IP_VERSION=4
"
fi

# Basic Service Enablement (Minimal for now, can be expanded in later tasks if needed, 
# but usually local.conf needs minimal services defined or defaults are used)
# The prompt focuses on Network Config.

# INN-29: Validation
print_info "Validating IP ranges..."
# Check for conflicts with existing routes
if ip route | grep -q "172.24.4"; then
    print_info "WARNING: Potential conflict with FLOATING_RANGE 172.24.4.0/24"
fi
if ip route | grep -q "10.0.0"; then
    print_info "WARNING: Potential conflict with FIXED_RANGE 10.0.0.0/24"
fi

# Write file
print_info "Writing to $LOCAL_CONF..."

# Create the file as the stack user
sudo -u stack bash -c "cat > '$LOCAL_CONF'" <<EOF
$CONF_CONTENT
EOF

if [ -f "$LOCAL_CONF" ]; then
    print_status 0 "local.conf created successfully"
else
    print_status 1 "Failed to create local.conf"
fi

# Show content preview
echo "---------------------------------"
head -n 20 "$LOCAL_CONF"
echo "---------------------------------"
