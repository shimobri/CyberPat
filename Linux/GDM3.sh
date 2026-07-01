#!/bin/bash
# GDM3 display manager hardening
# REWRITTEN - see notes at bottom

set -uo pipefail


if [ -f /etc/gdm3/custom.conf ]; then
    sudo cp /etc/gdm3/custom.conf "/etc/gdm3/custom.conf.bak.$(date +%F_%T)"

    sudo tee /etc/gdm3/custom.conf > /dev/null <<'EOL'
[daemon]
AutomaticLoginEnable=false
TimedLoginEnable=false
WaylandEnable=false

[security]
DisallowTCP=true

[xdmcp]
Enable=false

[greeter]
IncludeAll=false
Browser=false
EOL
fi

if [ -f /etc/gdm3/greeter.dconf-defaults ]; then
    sudo cp /etc/gdm3/greeter.dconf-defaults "/etc/gdm3/greeter.dconf-defaults.bak.$(date +%F_%T)"

    sudo tee /etc/gdm3/greeter.dconf-defaults > /dev/null <<'EOL'
[org/gnome/login-screen]
disable-user-list=true
disable-restart-buttons=false

[org/gnome/desktop/screensaver]
lock-enabled=true
lock-delay=0

[org/gnome/settings-daemon/plugins/power]
sleep-inactive-ac-timeout=1200
sleep-inactive-ac-type='suspend'
EOL
fi

echo "GDM3 hardened. Changes take effect on next login/restart of gdm3 --"
echo "NOT auto-restarting the display manager here since that would log out the current session."
echo "Run 'sudo systemctl restart gdm3' manually when you're ready to log out."
