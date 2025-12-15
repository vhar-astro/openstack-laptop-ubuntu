#!/bin/bash

STACK_HOME="/opt/stack"
DEVSTACK_DIR="$STACK_HOME/devstack"
LOG_FILE="$DEVSTACK_DIR/deployment_output.log"

echo "Preparing for deployment..."

# -----------------------------------------------------------------------------
# Pre-flight: Ensure Open vSwitch is installed and running (REQUIRED for Neutron)
# -----------------------------------------------------------------------------
echo "Checking Open vSwitch dependencies..."

if ! command -v ovs-vsctl &>/dev/null; then
    echo "Installing Open vSwitch..."
    sudo apt-get update -qq
    sudo apt-get install -y openvswitch-switch openvswitch-common
    if [ $? -ne 0 ]; then
        echo "ERROR: Failed to install Open vSwitch. Neutron will fail."
        exit 1
    fi
fi

# Ensure OVS service is running
if ! systemctl is-active --quiet openvswitch-switch; then
    echo "Starting Open vSwitch service..."
    sudo systemctl enable --now openvswitch-switch
    sleep 2
fi

if systemctl is-active --quiet openvswitch-switch; then
    echo "[OK] Open vSwitch is running"
    ovs-vsctl --version | head -1
else
    echo "ERROR: Open vSwitch failed to start. Neutron will fail."
    exit 1
fi

# -----------------------------------------------------------------------------
# Pre-flight: Verify kernel modules for VXLAN tunneling
# -----------------------------------------------------------------------------
echo "Checking kernel modules..."
if ! lsmod | grep -q vxlan; then
    echo "Loading vxlan kernel module..."
    sudo modprobe vxlan
fi

if ! lsmod | grep -q openvswitch; then
    echo "Loading openvswitch kernel module..."
    sudo modprobe openvswitch
fi

echo "[OK] Required kernel modules loaded"

# -----------------------------------------------------------------------------

# Ensure ownership
echo "Fixing ownership of $STACK_HOME..."
sudo chown -R stack:stack "$STACK_HOME"

echo "Starting DevStack deployment..."
echo "This process will take 20-40 minutes."
echo "Logs will be available at $LOG_FILE"

# Run stack.sh as stack user, in background, nohup
# We use a wrapper to ensure the environment is right
sudo -u stack -H bash -c "cd $DEVSTACK_DIR && nohup ./stack.sh > $LOG_FILE 2>&1 & echo \$! > $DEVSTACK_DIR/stack_pid"

echo "Deployment started. PID: $(cat $DEVSTACK_DIR/stack_pid)"
echo "You can monitor the progress with: tail -f $LOG_FILE"
