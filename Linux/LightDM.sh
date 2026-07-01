#!/bin/bash


set -uo pipefail

if [ -f /etc/lightdm/lightdm.conf ]; then
    sudo cp /etc/lightdm/lightdm.conf "/etc/lightdm/lightdm.conf.bak.$(date +%F_%T)"
    sudo tee /etc/lightdm/lightdm.conf > /dev/null <<'EOL'
[Seat:*]
greeter-session=lightdm-gtk-greeter
user-session=default
greeter-hide-users=true
allow-guest=false
autologin-guest=false
autologin-user=none
# FIX: original used `xserver-command=X -core`, where -core tells the X
# server to allow core dumps on crash. That's the opposite of hardening --
# a core dump can capture sensitive memory (e.g. parts of a password being
# typed) to disk. Dropped the -core flag, and disabled the X TCP listener
# too since nothing legitimate needs it.
xserver-command=X -nolisten tcp

[XDMCPServer]
enabled=false
EOL
fi

echo "LightDM hardened. Changes take effect on next login/restart of lightdm --"
echo "NOT auto-restarting the display manager here since that would log out the current session."
echo "Run 'sudo systemctl restart lightdm' manually when you're ready to log out."
