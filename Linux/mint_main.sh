#!/bin/bash

# CIS Linux Mint 22 Benchmark Hardening Script (Sections 1-4, with UFW firewall best practices from main.sh)
# Usage: Run as root after main.sh and AppArmor scripts have finished.

set -euo pipefail

########################################
# 1.1.1 Ensure unused filesystem kernel modules are not available
########################################
KERNEL_FS_MODULES=(
  cramfs freevxfs hfs hfsplus jffs2 overlay squashfs udf usb-storage
)
echo "Blacklisting unused filesystem kernel modules..."
for MOD in "${KERNEL_FS_MODULES[@]}"; do
  echo "install $MOD /bin/true" | sudo tee "/etc/modprobe.d/cis-$MOD.conf" >/dev/null
  sudo modprobe -r "$MOD" 2>/dev/null || true
done

########################################
# 1.1.2 Ensure mount options for partitions
########################################
declare -A PART_OPTS=(
  ["/tmp"]="nodev,nosuid,noexec"
  ["/dev/shm"]="nodev,nosuid,noexec"
  ["/home"]="nodev"
  ["/var"]="nodev"
  ["/var/tmp"]="nodev,nosuid,noexec"
  ["/var/log"]="nodev"
  ["/var/log/audit"]="nodev"
)
echo "Checking and advising for filesystem mount options..."
for PART in "${!PART_OPTS[@]}"; do
  if grep -E "\s$PART\s" /etc/fstab | grep -vq "${PART_OPTS[$PART]}"; then
    echo "WARNING: $PART is not properly mounted with: ${PART_OPTS[$PART]}"
    echo "Manual action required: Edit /etc/fstab and remount with correct options."
    if mountpoint -q "$PART"; then
      sudo mount -o remount,"${PART_OPTS[$PART]}" "$PART" || true
    fi
  fi
done

########################################
# 1.2.1 Ensure package repositories and GPG keys are configured
########################################
echo "Checking for unsigned APT repositories..."
UNSIGNED=$(grep -r 'deb ' /etc/apt/sources.list /etc/apt/sources.list.d/ | grep -v 'signed-by')
if [ -n "$UNSIGNED" ]; then
  echo "WARNING: Unsigned repositories found. Edit files to include signed-by options and proper GPG keys."
fi
echo "Enforcing APT GPG signature checking..."
sudo tee /etc/apt/apt.conf.d/99cis-verify-signatures >/dev/null <<EOF
APT::Get::AllowUnauthenticated "false";
EOF

########################################
# 1.4.1, 1.4.2 Bootloader password and config permissions
########################################
echo "Checking for grub password..."
GRUB_CFG="/boot/grub/grub.cfg"
if ! grep -q "password_pbkdf2" $GRUB_CFG; then
  echo "No grub password set. To set one:"
  echo "Run: grub-mkpasswd-pbkdf2"
  echo "Then add to /etc/grub.d/40_custom:"
  echo "  set superusers=\"root\""
  echo "  password_pbkdf2 root <your hash>"
  echo "Then run: sudo update-grub"
fi
echo "Setting grub config permissions..."
sudo chown root:root $GRUB_CFG
sudo chmod 600 $GRUB_CFG
sudo chmod -R go-rwx /etc/grub.d/

########################################
# 1.5 Process Hardening
########################################
echo "Configuring process hardening sysctl values..."
sudo tee /etc/sysctl.d/99-cis-hardening.conf >/dev/null <<EOF
kernel.randomize_va_space=2
kernel.core_pattern=|/bin/false
fs.suid_dumpable=0
kernel.yama.ptrace_scope=2
EOF
sudo sysctl --system
echo "* hard core 0" | sudo tee -a /etc/security/limits.conf
echo "Disabling Apport (automatic error reporting)..."
sudo systemctl disable apport.service 2>/dev/null || true
sudo systemctl mask apport.service 2>/dev/null || true
echo "Ensuring prelink is not installed..."
sudo apt-get purge -y prelink 2>/dev/null || true

########################################
# 1.6 Configure command line warning banners and permissions
########################################
LEGAL_BANNER="Authorized uses only. All activity may be monitored and reported."
for FILE in /etc/motd /etc/issue /etc/issue.net; do
  echo "$LEGAL_BANNER" | sudo tee $FILE >/dev/null
  sudo chown root:root $FILE
  sudo chmod 644 $FILE
done

########################################
# 1.7 Cinnamon Desktop Environment Hardening
########################################
if command -v gsettings >/dev/null; then
  echo "Configuring Cinnamon Desktop Environment security settings..."
  gsettings set org.cinnamon.desktop.lockdown disable-user-list true
  gsettings set org.cinnamon.settings-daemon.plugins.power sleep-inactive-ac-timeout 900
  gsettings set org.cinnamon.settings-daemon.plugins.power sleep-inactive-ac-type 'suspend'
  gsettings set org.cinnamon.desktop.session idle-delay 900
  gsettings set org.cinnamon.desktop.media-handling autorun-never true
fi

########################################
# 2.1 Server Services
########################################
echo "Disabling unused server services according to CIS..."
SERVER_SERVICES=(
  autofs avahi-daemon isc-dhcp-server bind9 dnsmasq slapd dovecot nfs-kernel-server nis cups rpcbind rsync snmp squid apache2 nginx xinetd xserver-xorg
)
for SVC in "${SERVER_SERVICES[@]}"; do
  if systemctl list-unit-files | grep -q "^$SVC"; then
    if systemctl is-enabled --quiet "$SVC"; then
      echo "Disabling $SVC..."
      sudo systemctl disable "$SVC" --now
    fi
    if dpkg -l | grep -qw "$SVC"; then
      echo "Purging unused server package: $SVC"
      sudo apt-get purge -y "$SVC"
    fi
  fi
done

# For FTP, TFTP, Samba, OpenSSH: ask before disabling/removing
for SVC in vsftpd tftpd samba openssh-server; do
  if systemctl list-unit-files | grep -q "^$SVC"; then
    if systemctl is-enabled --quiet "$SVC"; then
      read -r -p "Do you want to disable $SVC? (y/n): " ans
      if [[ "$ans" =~ ^[Yy]$ ]]; then
        sudo systemctl disable "$SVC" --now
      fi
    fi
    if dpkg -l | grep -qw "$SVC"; then
      read -r -p "Do you want to remove $SVC package? (y/n): " ans
      if [[ "$ans" =~ ^[Yy]$ ]]; then
        sudo apt-get purge -y "$SVC"
      fi
    fi
  fi
done

########################################
# 2.1.2 Mail Transfer Agent - local only
########################################
if [ -f /etc/postfix/main.cf ]; then
  echo "Configuring Postfix for local-only mode..."
  sudo sed -i 's/^inet_interfaces = .*/inet_interfaces = loopback-only/' /etc/postfix/main.cf || \
  echo "inet_interfaces = loopback-only" | sudo tee -a /etc/postfix/main.cf
  sudo systemctl restart postfix
fi
if [ -f /etc/exim4/update-exim4.conf.conf ]; then
  echo "Configuring Exim for local-only mode..."
  sudo sed -i "s/^dc_local_interfaces=.*/dc_local_interfaces='127.0.0.1'/" /etc/exim4/update-exim4.conf.conf
  sudo systemctl restart exim4
fi
# Add sendmail config if present...

########################################
# 2.2 Client Services
########################################
CLIENT_PKGS=(nis rsh-client talk telnet ldap-utils)
for PKG in "${CLIENT_PKGS[@]}"; do
  if dpkg -l | grep -qw "$PKG"; then
    echo "Purging $PKG client package..."
    sudo apt-get purge -y "$PKG"
  fi
done
if dpkg -l | grep -qw ftp; then
  read -r -p "Do you want to remove ftp client package? (y/n): " ans
  if [[ "$ans" =~ ^[Yy]$ ]]; then
    sudo apt-get purge -y ftp
  fi
fi

########################################
# 2.3 Time Synchronization
########################################
echo "Ensuring systemd-timesyncd is enabled and configured..."
if ! systemctl is-enabled --quiet systemd-timesyncd; then
  sudo systemctl enable systemd-timesyncd --now
fi
if ! systemctl is-active --quiet systemd-timesyncd; then
  sudo systemctl start systemd-timesyncd
fi
if [ -f /etc/systemd/timesyncd.conf ]; then
  NTP_SERVER="time.nist.gov"
  sudo sed -i "s|^#NTP=.*$|NTP=$NTP_SERVER|" /etc/systemd/timesyncd.conf
  sudo sed -i "s|^NTP=.*$|NTP=$NTP_SERVER|" /etc/systemd/timesyncd.conf
  sudo systemctl restart systemd-timesyncd
fi

########################################
# 2.4 Job Schedulers: Cron
########################################
echo "Ensuring cron daemon is enabled and running..."
if ! systemctl is-enabled --quiet cron; then
  sudo systemctl enable cron
fi
if ! systemctl is-active --quiet cron; then
  sudo systemctl start cron
fi

CRON_PATHS=(
  /etc/crontab
  /etc/cron.hourly
  /etc/cron.daily
  /etc/cron.weekly
  /etc/cron.monthly
  /etc/cron.d
)
for PTH in "${CRON_PATHS[@]}"; do
  if [ -e "$PTH" ]; then
    sudo chown root:root "$PTH"
    if [ -d "$PTH" ]; then
      sudo chmod 700 "$PTH"
    else
      sudo chmod 600 "$PTH"
    fi
  fi
done

# User crontab - recommend review
CRON_USERS=$(ls /var/spool/cron/crontabs 2>/dev/null || true)
for USER in $CRON_USERS; do
  sudo chown root:crontab "/var/spool/cron/crontabs/$USER"
  sudo chmod 600 "/var/spool/cron/crontabs/$USER"
done

########################################
# 3.1 Config Network Devices
########################################
echo "Checking IPv6 status..."
if [ "$(sysctl -n net.ipv6.conf.all.disable_ipv6)" = "1" ]; then
  echo "IPv6 is disabled."
else
  echo "IPv6 is enabled. If not used, consider disabling by adding net.ipv6.conf.all.disable_ipv6=1 to /etc/sysctl.d/cis-network.conf"
fi

echo "Checking for Bluetooth services..."
if systemctl list-unit-files | grep -q '^bluetooth'; then
  if systemctl is-enabled --quiet bluetooth; then
    echo "Bluetooth service is enabled. Disabling..."
    sudo systemctl disable bluetooth --now
  fi
  if dpkg -l | grep -qw bluetooth; then
    echo "Purging bluetooth package..."
    sudo apt-get purge -y bluetooth
  fi
fi

########################################
# 3.2 Configure Network Kernel Modules
########################################
echo "Blacklisting unused network kernel modules..."
NET_MODULES=(dccp tipc rds sctp)
for MOD in "${NET_MODULES[@]}"; do
  echo "install $MOD /bin/true" | sudo tee "/etc/modprobe.d/cis-net-$MOD.conf" >/dev/null
  sudo modprobe -r "$MOD" 2>/dev/null || true
done

########################################
# 3.3 Configure Network Kernel Parameters
########################################
echo "Configuring network kernel parameters (sysctl)..."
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

########################################
# 4.1 Firewall: GUFW/ufw
########################################
echo "CIS Section 4: Ensuring GUFW and UFW Firewall..."

# 4.1.1 Ensure gufw package is installed
if ! dpkg -l | grep -qw gufw; then
  echo "Installing gufw package..."
  sudo apt-get update
  sudo apt-get install -y gufw
else
  echo "gufw package already installed."
fi

# 4.1.2 Ensure ufw service is enabled and configured to highest CIS standard
if ! dpkg -l | grep -qw ufw; then
  echo "Installing ufw firewall package..."
  sudo apt-get install -y ufw
fi

echo "Enabling and configuring ufw firewall to CIS highest standard..."

# Default policies
sudo ufw default deny incoming
sudo ufw default allow outgoing

# Only allow necessary ports
sudo ufw allow 22/tcp      # SSH
sudo ufw limit 22/tcp      # Rate limit SSH (prevents brute force)
sudo ufw allow 443/tcp     # HTTPS

# Explicitly deny HTTP (insecure)
sudo ufw deny 80/tcp

# Block other common risky services
sudo ufw deny 23/tcp       # Telnet
sudo ufw deny 21/tcp       # FTP
sudo ufw deny 25/tcp       # SMTP
sudo ufw deny 445/tcp      # SMB
sudo ufw deny 139/tcp      # NetBIOS

# Enable logging at high level
sudo ufw logging high

# Enable UFW and ensure it's enabled at boot
sudo ufw --force enable
sudo systemctl enable ufw

# Set log file permissions
sudo touch /var/log/ufw.log
sudo chown root:root /var/log/ufw.log
sudo chmod 600 /var/log/ufw.log

echo "CIS Linux Mint 22 Section 1-4 hardening complete."

#!/bin/bash

# Section 5: Access Control - Privilege Escalation and User Environment (CIS Linux Mint 22 Benchmark)

########################################
# 5.1 Privilege Escalation Controls (sudo and su)
########################################

# 5.1.1 Ensure sudo is installed
if ! dpkg -l | grep -qw sudo; then
  echo "Installing sudo..."
  sudo apt-get update
  sudo apt-get install -y sudo
fi

# 5.1.2 Ensure sudo always uses pty
# Purpose: Ensures all sudo commands are executed in a pseudo-terminal (pty), which improves logging and security.
if ! grep -q "^Defaults\s\+use_pty" /etc/sudoers; then
  echo "Defaults use_pty" | sudo tee -a /etc/sudoers
fi

# 5.1.3 Ensure sudo log file exists
if ! grep -q "^Defaults\s\+logfile=" /etc/sudoers; then
  echo "Defaults logfile=\"/var/log/sudo.log\"" | sudo tee -a /etc/sudoers
fi
sudo touch /var/log/sudo.log
sudo chown root:root /var/log/sudo.log
sudo chmod 600 /var/log/sudo.log

# 5.1.4 Ensure password required for sudo (remove !authenticate and NOPASSWD)
for file in /etc/sudoers /etc/sudoers.d/*; do
  if sudo grep -q "!authenticate" "$file"; then
    echo "REMOVING: !authenticate from $file" >> script_log.txt
    sudo sed -i '/!authenticate/d' "$file"
  fi
  if sudo grep -q "NOPASSWD" "$file"; then
    echo "REMOVING: NOPASSWD from $file" >> script_log.txt
    sudo sed -i '/NOPASSWD/d' "$file"
  fi
done

# 5.1.5 Ensure re-authentication for sudo is not disabled globally
sudo sed -i '/timestamp_timeout/d' /etc/sudoers /etc/sudoers.d/*

# 5.1.6 Ensure sudo authentication timeout is configured (CIS recommends <=15)
if ! grep -q "^Defaults\s\+timestamp_timeout=" /etc/sudoers; then
  echo "Defaults timestamp_timeout=5" | sudo tee -a /etc/sudoers
fi

# 5.1.7 Restrict su command access (only wheel/admin group)
sudo groupadd -f wheel
sudo dpkg-statoverride --update --add root wheel 4750 /bin/su

########################################
# 5.2 PAM Hardening (see also ubuntu_main.sh)
########################################

sudo apt-get install -y libpam-modules libpam-pwquality
sudo apt-get install -y pam-auth-update

sudo tee /etc/pam.d/common-auth >/dev/null <<EOL
auth    required                        pam_tally2.so onerr=fail deny=5 unlock_time=900 even_deny_root_account
auth    requisite                       pam_faillock.so audit deny=3 unlock_time=900 even_deny_root_account
auth    [success=1 default=ignore]      pam_unix.so sha512 use_authtok
auth    requisite                       pam_deny.so
auth    required                        pam_permit.so
auth    optional                        pam_cap.so
EOL

sudo tee /etc/pam.d/common-password >/dev/null <<EOL
password requisite           pam_pwquality.so retry=3 minlen=14 difok=4 dcredit=-1 ucredit=-1 lcredit=-1 ocredit=-1 minclass=3 maxrepeat=2 maxsequence=3 gecoscheck enforce_for_root dictcheck usercheck enforcing=1
password requisite           pam_pwhistory.so remember=7 use_authtok enforce_for_root
password [success=1 default=ignore] pam_unix.so sha512 use_authtok obscure try_first_pass shadow
password required            pam_permit.so
password requisite           pam_deny.so
EOL

sudo tee /etc/security/faillock.conf >/dev/null <<EOL
deny = 3
fail_interval = 900
unlock_time = 900
even_deny_root
root_unlock_time = 900
EOL

sudo tee /etc/security/pwquality.conf >/dev/null <<EOL
retry=3
minlen=14
difok=4
dcredit=-1
ucredit=-1
lcredit=-1
ocredit=-1
minclass=3
maxrepeat=2
maxsequence=3
gecoscheck
enforce_for_root
dictcheck=1
usercheck=1
enforcing=1
EOL

########################################
# 5.3 User Accounts and Environment
########################################

# 5.3.1.1 Password expiration, min/max/warn days, hashing, inactivity lock
sudo chage --maxdays 15 --mindays 7 --warndays 7 --inactive 30 root

# 5.3.1.2 Ensure all user last password change is in the past
for user in $(cut -d: -f1 /etc/shadow); do
  sudo chage --lastday $(date +%s) "$user"
done

# 5.3.2.1 Ensure root is only UID 0 account
ROOT_UIDS=$(awk -F: '($3 == 0) { print $1 }' /etc/passwd)
if [ "$ROOT_UIDS" != "root" ]; then
  echo "WARNING: More than one UID 0 account found: $ROOT_UIDS" >> script_log.txt
fi

# 5.3.2.2 Ensure root group is only GID 0 account
ROOT_GIDS=$(awk -F: '($3 == 0) { print $1 }' /etc/group)
if [ "$ROOT_GIDS" != "root" ]; then
  echo "WARNING: More than one GID 0 group found: $ROOT_GIDS" >> script_log.txt
fi

# 5.3.2.3 Ensure root access is controlled (disable empty password/root login over SSH)
sudo passwd -l -u root
sudo sed -i 's/^PermitRootLogin.*/PermitRootLogin no/' /etc/ssh/sshd_config

# 5.3.2.4 Ensure root path integrity
ROOT_PATH=$(sudo -i env | grep "^PATH=")
for DIR in $(echo "$ROOT_PATH" | sed 's/^PATH=//' | tr ':' ' '); do
  if [ ! -d "$DIR" ] || [ "$(stat -c %U "$DIR")" != "root" ] || [ "$(stat -c %G "$DIR")" != "root" ] || [ "$(stat -c %a "$DIR")" -gt 755 ]; then
    echo "WARNING: $DIR in root's PATH has improper ownership/permissions" >> script_log.txt
  fi
done

# 5.3.2.5 Ensure root user umask is configured
if ! grep -q "umask 027" /root/.profile; then
  echo "umask 027" | sudo tee -a /root/.profile
fi

# 5.3.2.6 Ensure system accounts do not have valid login shells
for user in $(awk -F: '($3 < 1000 && $1 != \"root\") {print $1}' /etc/passwd); do
  sudo usermod -s /usr/sbin/nologin "$user"
done

# 5.3.2.7 Ensure accounts without valid login shells are locked
for user in $(awk -F: '($7 == \"/usr/sbin/nologin\") {print $1}' /etc/passwd); do
  sudo usermod -L "$user"
done

# 5.3.3.1 Ensure nologin is not listed in /etc/shells
sudo sed -i '/nologin/d' /etc/shells

# 5.3.3.2 Default shell timeout and umask
echo "TMOUT=900" | sudo tee -a /etc/profile
echo "umask 027" | sudo tee -a /etc/profile

echo "CIS Linux Mint 22 Section 5 access control hardening complete."
