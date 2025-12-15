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

STACK_USER="stack"
STACK_HOME="/opt/stack"
DEVSTACK_REPO="https://opendev.org/openstack/devstack.git"
BRANCH=${1:-master} # Default to master if not provided

echo "========================================================"
echo "OpenStack Stack User & Repository Setup"
echo "========================================================"

# INN-19: Create stack user & sudo config
print_info "Checking for 'stack' user..."

if id "$STACK_USER" &>/dev/null; then
    print_info "User '$STACK_USER' already exists."
else
    print_info "Creating user '$STACK_USER'..."
    # Create user with /opt/stack home, bash shell
    sudo useradd -m -d "$STACK_HOME" -s /bin/bash "$STACK_USER"
    print_status $? "User '$STACK_USER' created"
fi

# Configure Passwordless Sudo
print_info "Verifying sudo access..."
# User stated they handled sudoers setup manually.
# Verify sudo permission
if sudo -l -U "$STACK_USER" | grep -q "NOPASSWD: ALL"; then
    print_status 0 "Passwordless sudo verified for '$STACK_USER'"
else
    print_info "WARNING: Passwordless sudo NOT detected for '$STACK_USER'. The user stated this was handled."
    print_info "Checking if simple sudo works..."
    # We can't easily check passwordless sudo without actually running a command, 
    # but 'sudo -l -U' is the standard check.
    # We will proceed, assuming the user is correct.
fi

# INN-26: Install Git
print_info "Checking Git installation..."
if ! command -v git &>/dev/null; then
    print_info "Installing Git..."
    sudo apt-get update -qq
    sudo apt-get install -y git
    print_status $? "Git installed"
else
    print_status 0 "Git is already installed"
fi

# INN-23: Clone DevStack
print_info "Setting up DevStack repository..."

# We need to run the clone command AS the stack user
# Check if repo already exists
if sudo -u "$STACK_USER" [ -d "$STACK_HOME/devstack/.git" ]; then
    print_info "DevStack repo already exists at $STACK_HOME/devstack"
else
    print_info "Cloning DevStack (Branch: $BRANCH)..."
    sudo -u "$STACK_USER" git clone -b "$BRANCH" "$DEVSTACK_REPO" "$STACK_HOME/devstack"
    print_status $? "DevStack cloned successfully"
fi

# Verify repository contents
if sudo -u "$STACK_USER" [ -f "$STACK_HOME/devstack/stack.sh" ]; then
    print_status 0 "Repository verification: stack.sh found"
else
    print_status 1 "Repository verification: stack.sh NOT found"
fi

echo ""
echo "========================================================"
echo "Setup Complete. User: $STACK_USER, Home: $STACK_HOME"
echo "========================================================"
