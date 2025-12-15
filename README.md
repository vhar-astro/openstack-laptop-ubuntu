# OpenStack Laptop Development Environment

A DevStack-based OpenStack all-in-one (AIO) deployment optimized for laptop development environments running Ubuntu 24.04. This project provides a complete OpenStack installation suitable for testing new features and contributing to upstream OpenStack projects.

## Project Overview

This deployment includes:
- **Nova** - Compute service
- **Neutron** - Networking service (ML2/OVS with VXLAN tunneling)
- **Glance** - Image service
- **Keystone** - Identity service
- **Cinder** - Block storage
- **Swift** - Object storage
- **Manila** - Shared file systems
- **Horizon** - Web dashboard

The configuration is specifically tuned for laptop environments with Wi-Fi connectivity, using internal networking (NAT) instead of provider networking which requires Ethernet.

## Prerequisites

### System Requirements

| Resource      | Minimum    | Recommended |
|----------     |---------   |-------------|
| RAM           | 8 GB       | 16 GB+      |
| Disk Space    | 50 GB free | 100 GB+     |
| CPU Cores     | 4          | 8+          |

### Operating System

- **Ubuntu 24.04 LTS** (Noble Numbat) - Required
- Fresh installation recommended

### Network Connectivity

- **Wi-Fi**: Supported with internal networking only (NAT mode). Provider networking is not available due to MAC address and promiscuous mode limitations.
- **Ethernet**: Full support including provider networking for floating IPs on physical network.

## Installation Instructions

Run the scripts in the following order from the `openstack-laptop-ubuntu` directory:

```bash
cd openstack-laptop-ubuntu
```

### Step 1: Prepare the Environment

Checks system requirements and configures network services:

```bash
sudo ./prepare_openstack_env.sh
```

This script:
- Verifies Ubuntu 24.04, RAM (8GB+), and disk space (50GB+)
- Disables UFW firewall
- Handles NetworkManager (keeps it active for Wi-Fi, disables for Ethernet)
- Checks DNS configuration

### Step 2: Create Stack User

Creates the `stack` user and clones DevStack:

```bash
sudo ./create_stack_user.sh [branch]
```

Optional: Specify a branch (defaults to `master`):
```bash
sudo ./create_stack_user.sh stable/2024.2
```

**Important**: Before running, ensure the `stack` user has passwordless sudo access:
```bash
echo "stack ALL=(ALL) NOPASSWD: ALL" | sudo tee /etc/sudoers.d/stack
```

### Step 3: Configure Network

Generates `local.conf` with network configuration:

```bash
sudo ./configure_network.sh
```

This script:
- Auto-detects Wi-Fi vs Ethernet connectivity
- Configures ML2/OVS with VXLAN tunneling
- Sets HOST_IP to your current IP address (critical for DHCP environments)
- Configures appropriate network ranges

### Step 4: Add Service Configuration

Appends service enablement to `local.conf`:

```bash
sudo ./update_local_conf.sh
```

This adds:
- Core services (Nova, Neutron, Glance, Keystone, Cinder)
- Swift object storage
- Manila shared file systems
- Horizon dashboard
- ML2 plugin post-configuration

### Step 5: Deploy OpenStack

Starts the DevStack deployment:

```bash
sudo ./deploy.sh
```

**Note**: This process takes **20-40 minutes**. Monitor progress with:
```bash
tail -f /opt/stack/devstack/deployment_output.log
```

### Step 6: Verify Deployment

Validates the installation:

```bash
sudo ./verify_deployment.sh
```

This checks:
- All DevStack services are running
- OpenStack API is accessible
- Manila and Swift are functional
- Creates and deletes a test Manila share

## Accessing Horizon Dashboard

### URL Format
```
http://<HOST_IP>/dashboard
```

To find your HOST_IP:
```bash
grep "^HOST_IP=" /opt/stack/devstack/local.conf
```

Or check the deployment output:
```bash
grep "host IP" /opt/stack/devstack/deployment_output.log
```

### Default Credentials

| Field | Value |
|-------|-------|
| Domain | default |
| Username | admin |
| Password | secret |

Alternative user: `demo` / `secret` (limited privileges)

### Troubleshooting Horizon 403 Forbidden

If you get a 403 error, fix Apache permissions:
```bash
sudo chmod 755 /opt/stack
sudo systemctl restart apache2
```

## Using OpenStack CLI

### Source Credentials

Before running any OpenStack commands:

```bash
# As admin user
source /opt/stack/devstack/openrc admin admin

# As demo user (limited privileges)
source /opt/stack/devstack/openrc demo demo
```

### Verify Installation

```bash
# Check authentication
openstack token issue

# List services
openstack service list

# List endpoints
openstack endpoint list

# List compute services
openstack compute service list

# List network agents
openstack network agent list
```

### Common Commands

```bash
# List instances
openstack server list

# List images
openstack image list

# List networks
openstack network list

# List volumes
openstack volume list

# List Manila shares
manila list
```

### Make CLI Persistent

Add to your `.bashrc`:
```bash
echo "source /opt/stack/devstack/openrc admin admin" >> ~/.bashrc
```

## Troubleshooting

### IP Address Change Issue

**Symptom**: Services fail with connection errors to old IP address, 503 errors, or Keystone unreachable.

**Cause**: DHCP assigned a new IP address after the initial deployment. All OpenStack services are configured with the old IP.

**Solution**: Use the IP reconfiguration script from the `openstack-deployment` directory:

```bash
cd ../openstack-deployment
sudo ./fix_ip_redeploy.sh
```

This script:
1. Detects your current IP address
2. Compares it with the configured HOST_IP
3. Updates `local.conf` with the new IP
4. Runs `stack.sh` to redeploy (takes 20-40 minutes)

**Prevention**: Consider configuring a static IP address for your laptop when using DevStack.

### Wi-Fi vs Ethernet Networking

| Feature | Wi-Fi | Ethernet |
|---------|-------|----------|
| Internal Networks | Yes | Yes |
| VXLAN Tunneling | Yes | Yes |
| Provider Networks | No | Yes |
| Floating IPs (external) | No | Yes |
| Instance-to-Instance | Yes | Yes |
| Instance Internet Access | Via NAT | Direct or NAT |

**Wi-Fi Limitations**:
- Cannot use provider networking (requires promiscuous mode)
- Cannot assign floating IPs from your physical network
- Instances access internet via NAT through the host

### Service Recovery

If services fail after a reboot:
```bash
cd /opt/stack/devstack
./rejoin-stack.sh
```

To completely restart:
```bash
cd /opt/stack/devstack
./unstack.sh
./stack.sh
```

### Checking Service Logs

```bash
# View all DevStack services
systemctl list-units 'devstack@*'

# Check specific service
journalctl -u devstack@neutron-api -f

# View stack.sh log
less /opt/stack/logs/stack.sh.log
```

### Common Issues

| Issue | Solution |
|-------|----------|
| Horizon 403 Forbidden | `sudo chmod 755 /opt/stack && sudo systemctl restart apache2` |
| Keystone unreachable | Check if IP changed, run `fix_ip_redeploy.sh` |
| Neutron agent down | `sudo systemctl restart devstack@q-agt` |
| OVS not running | `sudo systemctl restart openvswitch-switch` |
| Database connection refused | `sudo systemctl restart mariadb` |

## Directory Structure

```
openstack-laptop-ubuntu/
├── prepare_openstack_env.sh   # System prerequisites check
├── create_stack_user.sh       # User and repo setup
├── configure_network.sh       # Network configuration generator
├── update_local_conf.sh       # Service configuration
├── deploy.sh                  # Deployment launcher
├── verify_deployment.sh       # Post-deployment verification
└── README.md                  # This file

/opt/stack/
├── devstack/                  # DevStack installation
│   ├── local.conf            # Configuration file
│   ├── openrc                # CLI credentials
│   ├── stack.sh              # Main installer
│   └── unstack.sh            # Cleanup script
├── logs/                      # Service logs
├── data/                      # Runtime data
└── [project dirs]/            # OpenStack project sources
```

## Contributing to OpenStack

This environment is set up for development. To contribute:

1. **Find the project source**:
   ```bash
   ls /opt/stack/
   # e.g., /opt/stack/nova, /opt/stack/neutron
   ```

2. **Make changes** in the project directory

3. **Restart the service**:
   ```bash
   sudo systemctl restart devstack@n-api  # for Nova API
   ```

4. **Run tests**:
   ```bash
   cd /opt/stack/nova
   tox -e py312
   ```

## References

- [DevStack Documentation](https://docs.openstack.org/devstack/latest/)
- [OpenStack Installation Guide](https://docs.openstack.org/install-guide/)
- [Neutron Networking Guide](https://docs.openstack.org/neutron/latest/)
- [OpenStack Contributor Guide](https://docs.openstack.org/contributors/)
