#!/bin/bash

set -uo pipefail

touch script_log.txt
touch script_warning.txt

log_message() { echo "$1" >> "script_log.txt"; }
log_warning() { echo "$1" >> "script_warning.txt"; }

# 1.1.1.1 - 1.1.1.9
KERNEL_FS_MODULES=(cramfs freevxfs hfs hfsplus overlay squashfs udf usb-storage)
log_message "CIS 1.1.1 Processing"
for MOD in "${KERNEL_FS_MODULES[@]}"; do
    echo "install $MOD /bin/true" | sudo tee "/etc/modprobe.d/cis-$MOD.conf" >/dev/null
    sudo modprobe -r "$MOD" 2>/dev/null || true
done

# 1.1.2.1 - 1.1.2.7
declare -A PART_OPTS=(
    ["/tmp"]="nodev,nosuid,noexec"
    ["/dev/shm"]="nodev,nosuid,noexec"
    ["/home"]="nodev,nosuid"
    ["/var"]="nodev,nosuid"
    ["/var/tmp"]="nodev,nosuid,noexec"
    ["/var/log"]="nodev"
    ["/var/log/audit"]="nodev"
)
log_message "CIS 1.1.2 Processing"
for PART in "${!PART_OPTS[@]}"; do

    FSTAB_LINE=$(grep -E "\s${PART}\s" /etc/fstab || true)
    MISSING=""
    if [ -n "$FSTAB_LINE" ]; then
        IFS=',' read -ra REQUIRED <<< "${PART_OPTS[$PART]}"
        for opt in "${REQUIRED[@]}"; do
            echo "$FSTAB_LINE" | grep -q "$opt" || MISSING="$MISSING $opt"
        done
    else
        MISSING="(no /etc/fstab entry -- may be a systemd tmpfs mount instead, check 'systemctl status tmp.mount')"
    fi

    if [ -n "$MISSING" ]; then
        log_warning "$PART is missing option(s):$MISSING -- edit /etc/fstab and remount"
        if mountpoint -q "$PART"; then

            sudo mount -o "remount,${PART_OPTS[$PART]}" "$PART" 2>/dev/null \
                && log_message "$PART remounted with options: ${PART_OPTS[$PART]}" \
                || log_warning "$PART remount failed -- fix /etc/fstab and reboot instead"
        fi
    fi
done

# 1.2.1
log_message "CIS 1.2.1 Processing"
UNSIGNED=$(grep -r 'deb ' /etc/apt/sources.list /etc/apt/sources.list.d/ 2>/dev/null | grep -v 'signed-by' || true)
if [ -n "$UNSIGNED" ]; then
    log_warning "Unsigned repo entries found under /etc/apt -- review manually"
fi
sudo tee /etc/apt/apt.conf.d/99cis-verify-signatures >/dev/null <<EOF
APT::Get::AllowUnauthenticated "false";
EOF

#1.2.2
sudo apt update -y
sudo apt upgrade -y
sudo apt dist-upgrade -y

# 1.2.2.2
sudo mintupdate-automation upgrade enable

### APP ARMOR
# 1.3
sudo apt install apparmor apparmor-utils -y
log_warning "App Armors coming up"
if [[ -n grep "^\s*linux" /boot/grub/grub.cfg | grep -v "apparmor=1" && -n grep "^\s*linux" /boot/grub/grub.cfg | grep -v "security=apparmor"]]; then
  sudo cp /etc/default/grub /etc/default/grub.bak && \
  grep -q "apparmor=1" /etc/default/grub || sudo sed -i '/^\(GRUB_CMDLINE_LINUX="[^"]*\)"/\1 apparmor=1 security=apparmor"/' /etc/default/grub && \
  sudo sed -i 's/GRUB_CMDLINE_LINUX=" /GRUB_CMDLINE_LINUX="/' /etc/default/grub && \
  sudo update-grub
fi

#Bootloader
# 1.4
log_message "CIS 1.4 checkpoints"
GRUB_CFG="/boot/grub/grub.cfg"
if [ ! -f "$GRUB_CFG" ]; then
  log_warning "grub not found, refer to cis 1.4"
  exit 1
fi
if [[ grep -q "^set superusers" "$GRUB_CFG" && grep -q "^password_pbkdf2" "$GRUB_CFG" ]]; then
  log_message "GRUB configured"
else
  GRUB_USER="grubadmin"
  read -s -p "Enter new GRUB password for $GRUB_USER: " GRUB_PASSWD
  echo ""

  HASH=$(printf "%s\n%s\n" "$GRUB_PASSWD" "$GRUB_PASSWD" | \
    grub-mkpasswd-pbkdf2 --iteration-count=600000 --salt=64 | \
    awk '/grub.pbkdf2/ {print $NF}')

  sudo tee -a /etc/grub.d/40_custom >/dev/null <<EOF
set superusers="$GRUB_USER"
password_pbkdf2 $GRUB_USER $HASH
EOF
  chmod 755 /etc/grub.d/40-custom
fi
update grub

#1.5
log_message "CIS 1.5 checkpoints"
sudo tee /etc/sysctl.d/99-cis-hardening.conf >/dev/null <<EOF
kernel.randomize_va_space=2
kernel.core_pattern=|/bin/false
fs.suid_dumpable=0
kernel.yama.ptrace_scope=2
EOF
sudo sysctl --system >/dev/null 2>&1

echo "* hard core 0" | sudo tee -a /etc/security/limits.conf >/dev/null
sudo systemctl disable apport.service 2>/dev/null || true
sudo systemctl mask apport.service 2>/dev/null || true
sudo apt-get purge -y prelink apport 2>/dev/null || true

#1.6
log_message "CIS 1.6"
LEGAL_BANNER="Authorized uses only. All activity may be monitored and reported."
for FILE in /etc/issue /etc/issue.net; do
    echo "$LEGAL_BANNER" | sudo tee "$FILE" >/dev/null
    sudo chown root:root "$FILE"
    sudo chmod 644 "$FILE"
done

#1.7
log_message "CIS 1.7"
# Basically lightdm + cinnoman
gsettings set org.cinnamon.desktop.screensaver lock-delay 5
gsettings set org.cinnamon.desktop.session idle-delay 900
gsettings set org.cinnamon.desktop.media-handling autorun-never true

log_message "Done with CIS Section 1"


#2.1
log_message "CIS 2.1 Process"
# FIX: these are services almost never legitimately needed on a hardened
# workstation/server and safe to auto-disable without asking.
ALWAYS_DISABLE_SERVICES=(autofs avahi-daemon isc-dhcp-server bind9 dnsmasq slapd dovecot nfs-kernel-server nis rpcbind rsync snmp xinetd)
for SVC in "${ALWAYS_DISABLE_SERVICES[@]}"; do
    if systemctl list-unit-files 2>/dev/null | grep -q "^$SVC"; then
        if systemctl is-enabled --quiet "$SVC" 2>/dev/null; then
            log_message "Disabling $SVC..."
            sudo systemctl disable "$SVC" --now
        fi
        if dpkg -l 2>/dev/null | grep -qw "$SVC"; then
            log_message "Purging unused server package: $SVC"
            sudo apt-get purge --autoremove -y "$SVC"
        fi
    fi
done


for SVC in apache2 nginx squid vsftpd pure-ftpd proftpd tftpd samba smbd openssh-server mysql mariadb-server docker cups xserver-xorg; do
    if systemctl list-unit-files 2>/dev/null | grep -q "^$SVC"; then
        if systemctl is-enabled --quiet "$SVC" 2>/dev/null; then
            read -r -p "Do you want to disable $SVC? Only say yes if it's NOT a required service on this image (y/n): " ans
            log_message "Prompted user to disable $SVC: $ans"
            if [[ "$ans" =~ ^[Yy]$ ]]; then
                sudo systemctl disable "$SVC" --now
                log_message "$SVC disabled."
            fi
        fi
        if dpkg -l 2>/dev/null | grep -qw "$SVC"; then
            read -r -p "Do you want to remove the $SVC package? (y/n): " ans
            log_message "Prompted user to remove $SVC: $ans"
            if [[ "$ans" =~ ^[Yy]$ ]]; then
                sudo apt-get purge --autoremove -y "$SVC"
                log_message "$SVC package removed."
            fi
        fi
    fi
done

if [ -f /etc/postfix/main.cf ]; then
    log_message "Configuring Postfix for local-only mode..."
    sudo sed -i 's/^inet_interfaces = .*/inet_interfaces = loopback-only/' /etc/postfix/main.cf || \
      echo "inet_interfaces = loopback-only" | sudo tee -a /etc/postfix/main.cf >/dev/null
    sudo systemctl restart postfix
fi
if [ -f /etc/exim4/update-exim4.conf.conf ]; then
    log_message "Configuring Exim for local-only mode..."
    sudo sed -i "s/^dc_local_interfaces=.*/dc_local_interfaces='127.0.0.1'/" /etc/exim4/update-exim4.conf.conf
    sudo systemctl restart exim4
fi


#2.2
log_message "CIS 2.2"
CLIENT_PKGS=(nis rsh-client talk telnet ldap-utils)
for PKG in "${CLIENT_PKGS[@]}"; do
    if dpkg -l 2>/dev/null | grep -qw "$PKG"; then
        log_message "Purging $PKG client package..."
        sudo apt-get purge -y "$PKG"
    fi
done

#2.3
# sudo apt purge --autoremove -y chrony
# TBD, will be done after State

#2.4
log_message "CIS 2.4"

sudo systemctl is-enabled --quiet cron || sudo systemctl enable cron
sudo systemctl is-active --quiet cron || sudo systemctl start cron

CRON_PATHS=(/etc/crontab /etc/cron.hourly /etc/cron.daily /etc/cron.weekly /etc/cron.monthly /etc/cron.d)
for PTH in "${CRON_PATHS[@]}"; do
    if [ -e "$PTH" ]; then
        sudo chown root:root "$PTH"
        [ -d "$PTH" ] && sudo chmod 700 "$PTH" || sudo chmod 600 "$PTH"
    fi
done

if [ -d /var/spool/cron/crontabs ]; then
    for USER in $(ls /var/spool/cron/crontabs 2>/dev/null); do
        sudo chown root:crontab "/var/spool/cron/crontabs/$USER" 2>/dev/null
        sudo chmod 600 "/var/spool/cron/crontabs/$USER" 2>/dev/null
    done
fi

log_message "Done with section 2"

#3.1
log_message "CIS 3.1"
if [ "$(sysctl -n net.ipv6.conf.all.disable_ipv6 2>/dev/null)" = "1" ]; then
    log_message "IPv6 is disabled."
else
    log_warning "IPv6 is enabled. If not used, add net.ipv6.conf.all.disable_ipv6=1 to /etc/sysctl.d/cis-network.conf"
fi

if systemctl list-unit-files 2>/dev/null | grep -q '^bluetooth'; then
    if systemctl is-enabled --quiet bluetooth 2>/dev/null; then
        log_message "Bluetooth service is enabled. Disabling..."
        sudo systemctl disable bluetooth --now
    fi
    if dpkg -l 2>/dev/null | grep -qw bluetooth; then
        sudo apt-get purge -y bluetooth
    fi
fi

#3.2
log_message "CIS 3.2"
NET_MODULES=(dccp tipc rds sctp)
for MOD in "${NET_MODULES[@]}"; do
    echo "install $MOD /bin/true" | sudo tee "/etc/modprobe.d/cis-net-$MOD.conf" >/dev/null
    sudo modprobe -r "$MOD" 2>/dev/null || true
done

#3.3 aka klaver
wget -qO- https://raw.githubusercontent.com/klaver/sysctl/refs/heads/master/sysctl.conf | sudo tee /etc/sysctl.conf >/dev/null

sudo sysctl --system >/dev/null 2>&1

log_message "Done with CIS section 3"


