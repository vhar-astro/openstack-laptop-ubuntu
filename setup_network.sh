#!/bin/bash
source /opt/stack/devstack/openrc admin admin

echo "Creating Public Network..."
openstack network create --external --provider-physical-network public --provider-network-type flat public
openstack subnet create --network public --subnet-range 172.24.4.0/24 --gateway 172.24.4.1 --allocation-pool start=172.24.4.10,end=172.24.4.200 --no-dhcp public-subnet

echo "Creating Private Network..."
openstack network create private
openstack subnet create --network private --subnet-range 10.0.0.0/24 --gateway 10.0.0.1 --dns-nameserver 8.8.8.8 private-subnet

echo "Creating Router..."
openstack router create router1
openstack router set --external-gateway public router1
openstack router add subnet router1 private-subnet

echo "Network Setup Complete."
openstack network list
openstack router list
