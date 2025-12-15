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

STACK_HOME="/opt/stack"
DEVSTACK_DIR="$STACK_HOME/devstack"
OPENRC="$DEVSTACK_DIR/openrc"
LOG_FILE="$DEVSTACK_DIR/deployment_output.log"

echo "========================================================"
echo "OpenStack Deployment Verification"
echo "========================================================"

# Check if stack.sh is running
if pgrep -f "stack.sh" > /dev/null; then
    print_info "stack.sh is still running. Please wait for it to complete."
    exit 1
fi

# Check for success in log
if sudo grep -q "This is your host IP" "$LOG_FILE"; then
    print_status 0 "Deployment completed successfully (found success message in log)"
else
    print_info "WARNING: Success message not found in log. Checking services anyway..."
fi

# Source credentials
print_info "Sourcing credentials ($OPENRC)..."
if [ ! -f "$OPENRC" ]; then
    print_status 1 "openrc file not found at $OPENRC"
    exit 1
fi

# We need to source openrc and run commands. 
# Best to do this in a subshell or passed to sudo
# But 'openstack' client needs env vars.
# We'll run commands as 'stack' user who has access to the file easily
# and we can wrap the source command.

run_openstack_cmd() {
    sudo -u stack bash -c "source $OPENRC admin admin && $1"
}

# INN-28: Verify Services
print_info "Verifying Service Status..."

# Check Systemd units
FAILED_UNITS=$(sudo systemctl list-units 'devstack@*' --state=failed --no-legend)
if [ -n "$FAILED_UNITS" ]; then
    print_status 1 "Some services failed to start:"
    echo "$FAILED_UNITS"
else
    print_status 0 "All devstack services are running (none failed)"
fi

# Check OpenStack CLI
print_info "Checking OpenStack API access..."
run_openstack_cmd "openstack service list" > /tmp/os_services
if [ $? -eq 0 ]; then
    print_status 0 "OpenStack API is accessible"
    echo "Services found: $(wc -l < /tmp/os_services)"
else
    print_status 1 "Failed to access OpenStack API"
fi

# Check Manila specifically
print_info "Checking Manila..."
run_openstack_cmd "manila service-list" > /tmp/manila_services
if grep -q "manila-share" /tmp/manila_services; then
    print_status 0 "Manila Share service is registered"
else
    print_status 1 "Manila Share service NOT found"
fi

# Check Swift specifically
print_info "Checking Swift..."
run_openstack_cmd "swift stat" > /tmp/swift_stat
if [ $? -eq 0 ]; then
    print_status 0 "Swift is accessible"
else
    print_status 1 "Swift is NOT accessible"
fi

# INN-30: Functional Test
print_info "Running Functional Tests..."

# Create Manila Share Type if not exists
print_info "Creating default share type..."
run_openstack_cmd "manila type-create default False" 2>/dev/null

# Create a test share
SHARE_NAME="test-share-$$"
print_info "Creating test share '$SHARE_NAME'..."
run_openstack_cmd "manila create NFS 1 --name $SHARE_NAME --share-type default"

# Wait for available
print_info "Waiting for share to become available..."
for i in {1..20}; do
    STATUS=$(run_openstack_cmd "manila show $SHARE_NAME -c status -f value")
    if [ "$STATUS" == "available" ]; then
        print_status 0 "Share '$SHARE_NAME' created and available"
        break
    elif [ "$STATUS" == "error" ]; then
        print_status 1 "Share '$SHARE_NAME' went to ERROR state"
        break
    fi
    sleep 5
done

if [ "$STATUS" != "available" ]; then
    print_status 1 "Share creation timed out or failed"
fi

# Cleanup
print_info "Cleaning up..."
run_openstack_cmd "manila delete $SHARE_NAME"

echo ""
echo "========================================================"
echo "Verification Complete."
echo "========================================================"
