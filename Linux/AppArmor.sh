#!/bin/bash


set -uo pipefail

configure_apparmor() {
    sudo apt-get update
    sudo apt-get install -y apparmor apparmor-utils apparmor-profiles
    sudo systemctl enable apparmor
    sudo systemctl start apparmor


    echo "Enforcing AppArmor profiles (this can take a moment)..."
    for profile in /etc/apparmor.d/*; do
        [ -f "$profile" ] || continue
        sudo aa-enforce "$profile" >/dev/null 2>&1 || echo "  [warn] could not enforce: $(basename "$profile")"
    done


    if [ -f /etc/default/grub ] && ! grep -q "apparmor=1" /etc/default/grub; then
        sudo sed -i 's/GRUB_CMDLINE_LINUX_DEFAULT="/&apparmor=1 security=apparmor /' /etc/default/grub
        sudo update-grub
        echo "[NOTE] Kernel boot parameters changed -- this only takes effect after a reboot."
    fi

    if sudo aa-status 2>/dev/null | grep -q "apparmor module is loaded"; then
        echo "AppArmor is active and running."
    else
        echo "[WARN] AppArmor does not appear to be running. Check the configuration."
    fi
}


configure_apparmor_profiles() {
    for p in usr.sbin.cupsd usr.sbin.dhcpd usr.sbin.mysqld usr.sbin.nmbd usr.sbin.smbd usr.sbin.named; do
        if [ -f "/etc/apparmor.d/$p" ]; then
            sudo aa-enforce "/etc/apparmor.d/$p" >/dev/null 2>&1
        fi
    done
}

configure_apparmor
configure_apparmor_profiles
sudo aa-status
echo "AppArmor configuration applied successfully."

