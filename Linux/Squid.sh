#!/bin/bash

set -uo pipefail

configure_squid() {
    if ! dpkg -l 2>/dev/null | grep -qw squid && [ ! -f /etc/squid/squid.conf ]; then
        echo "Squid is not installed on this box. Not installing it blindly --"
        echo "only harden Squid if it's actually a required service for this"
        echo "image. If it IS required: sudo apt-get install squid -y, then re-run."
        return
    fi

    sudo apt-get install -y squid

    sudo cp /etc/squid/squid.conf "/etc/squid/squid.conf.bak.$(date +%F_%T)" 2>/dev/null

    # Dedicated group for whoever is allowed to actually use this proxy.
    getent group squidusers >/dev/null || sudo groupadd squidusers

    sudo tee /etc/squid/squid.conf > /dev/null <<'EOL'
# --- CIS Squid Benchmark hardening ---

acl localnet src 10.0.0.0/8
acl localnet src 172.16.0.0/12
acl localnet src 192.168.0.0/16
acl localnet src fc00::/7
acl localnet src fe80::/10

acl SSL_ports port 443
acl Safe_ports port 80          # http
acl Safe_ports port 443         # https
acl Safe_ports port 21          # ftp
acl Safe_ports port 70          # gopher
acl Safe_ports port 210         # wais
acl Safe_ports port 1025-65535  # unregistered ports
acl Safe_ports port 280         # http-mgmt
acl Safe_ports port 488         # gss-http
acl Safe_ports port 591         # filemaker
acl Safe_ports port 777         # multiling http
acl CONNECT method CONNECT

# Deny everything by default, then open up only what's explicitly needed.
# This ordering matters: Squid evaluates http_access rules top to bottom
# and stops at the first match.
http_access deny !Safe_ports
http_access deny CONNECT !SSL_ports
http_access deny to_localhost
http_access allow localhost manager
http_access deny manager

# Only allow the local network / an authenticated group -- edit localnet
# above to match your actual internal subnet, don't leave RFC1918 blanket
# rules if this proxy is internet-facing.
http_access allow localnet
http_access deny all

# Identify the proxy without leaking internal details
visible_hostname squid-proxy
httpd_suppress_version_string on

# Don't forward the client's real internal IP or software fingerprint
forwarded_for delete
via off

# Reasonable size/connection limits (adjust to your environment)
request_body_max_size 10 MB
client_lifetime 1 hour
half_closed_clients off

# Logging
access_log /var/log/squid/access.log squid
cache_log /var/log/squid/cache.log

# Restrict the cache manager interface to localhost only
http_port 3128
EOL

    sudo mkdir -p /var/log/squid
    sudo chown -R proxy:proxy /var/log/squid
    sudo chmod 750 /var/log/squid

    sudo chown -R root:root /etc/squid
    sudo find /etc/squid -type f -exec chmod 640 {} \;
    sudo chown root:proxy /etc/squid/squid.conf
    sudo chmod 640 /etc/squid/squid.conf

    if sudo squid -k parse 2>&1 | grep -qi "FATAL\|ERROR"; then
        echo "[ERROR] squid.conf failed validation -- NOT restarting squid."
        sudo squid -k parse
        return 1
    fi

    sudo systemctl enable squid
    sudo systemctl restart squid
    echo "[OK] Squid restarted with hardened config."
    echo "[NOTE] Edit the 'acl localnet' lines above to match your actual internal"
    echo "       subnet before relying on this in a real deployment -- as written"
    echo "       it allows any RFC1918 address, which may be broader than you want."

    sudo ufw allow 3128/tcp >/dev/null 2>&1
}

configure_squid
