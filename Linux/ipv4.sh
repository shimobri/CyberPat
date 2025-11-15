#!/bin/bash

if systemctl list-unit-files | grep -q '^bluetooth'; then
  if systemctl is-enabled --quiet bluetooth; then
    log_message "Bluetooth service is enabled. Disabling..."
    sudo systemctl disable bluetooth --now
  fi
  if dpkg -l | grep -qw bluetooth; then
    log_message "Purging bluetooth package..."
    sudo apt-get purge -y bluetooth
  fi
fi

sudo tee /etc/sysctl.d/99-cis-network.conf >/dev/null <<EOF
# 3.3.1 Disable IP forwarding and redirects
net.ipv4.ip_forward=0
net.ipv6.conf.all.forwarding=0
net.ipv4.conf.all.send_redirects=0
net.ipv4.conf.default.send_redirects=0
net.ipv4.conf.all.accept_redirects=0
net.ipv4.conf.default.accept_redirects=0
net.ipv4.conf.all.secure_redirects=0
net.ipv4.conf.default.secure_redirects=0
net.ipv6.conf.all.accept_redirects=0
net.ipv6.conf.default.accept_redirects=0
net.ipv4.conf.all.accept_source_route=0
net.ipv4.conf.default.accept_source_route=0
net.ipv6.conf.all.accept_source_route=0
net.ipv6.conf.default.accept_source_route=0
net.ipv4.icmp_echo_ignore_broadcasts=1
net.ipv4.icmp_ignore_bogus_error_responses=1
net.ipv6.conf.all.router_solicitations=0
net.ipv6.conf.default.router_solicitations=0

# 3.3.2 Enable reverse path filtering and TCP SYN cookies
net.ipv4.conf.all.rp_filter=1
net.ipv4.conf.default.rp_filter=1
net.ipv4.tcp_syncookies=1

# 3.3.3 Log suspicious packets
net.ipv4.conf.all.log_martians=1
net.ipv4.conf.default.log_martians=1
EOF
sudo sysctl --system
