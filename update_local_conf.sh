#!/bin/bash

LOCAL_CONF="/opt/stack/devstack/local.conf"

echo "Appending Service Configuration to $LOCAL_CONF..."

# Prepare content to append
# Using a temporary file to construct the content
cat <<EOF > /tmp/local_conf_append
# -----------------------------------------------------------------------------
# Service Enablement & Configuration
# -----------------------------------------------------------------------------

# Logging
LOGFILE=\$DEST/logs/stack.sh.log
VERBOSE=True
LOG_COLOR=True

# Images
DOWNLOAD_DEFAULT_IMAGES=True
IMAGE_URLS="http://download.cirros-cloud.net/0.6.2/cirros-0.6.2-x86_64-disk.img"

# Enable Core Services (Nova, Neutron, Glance, Keystone, Cinder)
enable_service rabbit mysql key
enable_service n-api n-crt n-cpu n-cond n-sch n-novnc n-cauth
enable_service placement-api placement-client
enable_service g-api g-reg
enable_service c-sch c-api c-vol

# Enable Neutron services (with base neutron service)
enable_service neutron neutron-api
enable_service q-svc q-agt q-dhcp q-l3 q-meta

# Horizon (Dashboard) - Optional but good for verification
enable_service horizon

# -----------------------------------------------------------------------------
# Swift (Object Storage)
# -----------------------------------------------------------------------------
enable_service s-proxy s-object s-container s-account
SWIFT_HASH=66a3d6b56c1f
SWIFT_REPLICAS=1
SWIFT_LOOPBACK_DISK_SIZE=5G

# -----------------------------------------------------------------------------
# Manila (Shared File Systems)
# -----------------------------------------------------------------------------
enable_plugin manila https://opendev.org/openstack/manila
enable_service manila m-api m-sch m-shr

# Manila Backend - LVM (Simpler for AIO than Generic/ServiceVM)
MANILA_SERVICE_IMAGE_ENABLED=False
MANILA_BACKEND_NAME=lvm
SHARE_DRIVER=manila.share.drivers.lvm.LVMShareDriver
MANILA_ENABLED_BACKENDS=lvm

# -----------------------------------------------------------------------------
# Cinder (Block Storage)
# -----------------------------------------------------------------------------
CINDER_LOOPBACK_DISK_SIZE=10G

# -----------------------------------------------------------------------------
# Neutron ML2 Plugin Configuration (CRITICAL for OVS)
# -----------------------------------------------------------------------------
[[post-config|/etc/neutron/plugins/ml2/ml2_conf.ini]]
[ml2]
type_drivers = flat,vlan,vxlan
tenant_network_types = vxlan
mechanism_drivers = openvswitch

[ml2_type_flat]
flat_networks = public

[ml2_type_vxlan]
vni_ranges = 1:1000

[[post-config|/etc/neutron/plugins/ml2/openvswitch_agent.ini]]
[ovs]
bridge_mappings = public:br-ex

[agent]
tunnel_types = vxlan
l2_population = False

[[post-config|/etc/neutron/neutron.conf]]
[DEFAULT]
router_distributed = False

EOF

# Append to local.conf using sudo and the stack user (or root, file ownership matters)
# Since the file is owned by stack (or root depending on how it was created), 
# we should ensure it remains accessible.
sudo sh -c "cat /tmp/local_conf_append >> $LOCAL_CONF"

if [ $? -eq 0 ]; then
    echo "Configuration appended successfully."
    tail -n 20 $LOCAL_CONF
else
    echo "Failed to append configuration."
    exit 1
fi
