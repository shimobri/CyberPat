#!/bin/bash

# Linux Mint-specific hardening: covers risks NOT addressed by CyberPat/Linux/main.sh or LightDM.sh
# Run AFTER main.sh and LightDM.sh for maximum Mint security.

set -euo pipefail

# 1. Ensure MintUpdate manager applies ALL updates, including kernel/security (users may skip in Mint UI)
if command -v gsettings >/dev/null; then
    echo "Configuring MintUpdate to show and apply ALL update levels..."
    gsettings set com.linuxmint.updates level4-visible true
    gsettings set com.linuxmint.updates level5-visible true
    gsettings set com.linuxmint.updates auto-update true
fi

# 2. Remove Mint-specific welcome and installer utilities (potential attack surface)
for PKG in mintwelcome mintinstall mintstick; do
    if dpkg-query -W -f='${Status}' $PKG 2>/dev/null | grep -q "installed"; then
        echo "Purging $PKG..."
        sudo apt-get purge -y $PKG
    fi
done

# 3. Remove Flatpak and Snap (not CIS-standard, but Mint ships these by default)
for PKG in flatpak; do
    if dpkg-query -W -f='${Status}' $PKG 2>/dev/null | grep -q "installed"; then
        echo "Purging $PKG (containerized app risk)..."
        sudo apt-get purge -y $PKG
    fi
done

# 5. Remove gufw (Mint's GUI firewall) if CLI firewall rules are enforced by main.sh
if command -v gufw >/dev/null; then
    echo "Removing GUI firewall (gufw): CLI firewall enforced by main.sh"
    sudo apt-get purge -y gufw
fi

# 6. Disable Mint-specific telemetry, reporting, and system feedback
for CONF in /etc/default/mintreport /etc/default/mintsystem; do
    if [ -f "$CONF" ]; then
        echo "Disabling telemetry in $CONF..."
        sudo sed -i 's/^enabled=true$/enabled=false/' "$CONF"
    fi
done

# 7. Audit ~/.local/share/applications for world-writable .desktop files (launcher risk)
if [ -d "$HOME/.local/share/applications" ]; then
    echo "Securing ~/.local/share/applications from world-writable .desktop files..."
    find "$HOME/.local/share/applications" -type f -perm -0002 -exec chmod o-w {} \;
fi
