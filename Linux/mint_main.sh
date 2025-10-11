#!/bin/bash

# CIS Linux Mint 22 Benchmark Hardening Script (Sections 1-7, with UFW firewall best practices from main.sh)
# Usage: Run as root after main.sh and AppArmor scripts have finished.

set -euo pipefail

script_log="script_log"

touch "$script_log.txt"
log_message() {
    echo "$1" >> "$script_log.txt"
}

###################
# # updates
sudo apt update -y && sudo apt upgrade -y 
# ########################################
# # 1.1.1 Ensure unused filesystem kernel modules are not available
# ########################################
# KERNEL_FS_MODULES=(
#   cramfs freevxfs hfs hfsplus jffs2 overlay squashfs udf usb-storage
# )
# log_message "Blacklisting unused filesystem kernel modules..."
# for MOD in "${KERNEL_FS_MODULES[@]}"; do
#   echo "install $MOD /bin/true" | sudo tee "/etc/modprobe.d/cis-$MOD.conf" >/dev/null
#   sudo modprobe -r "$MOD" 2>/dev/null || true
# done

# ########################################
# # 1.1.2 Ensure mount options for partitions
# ########################################
# declare -A PART_OPTS=(
#   ["/tmp"]="nodev,nosuid,noexec"
#   ["/dev/shm"]="nodev,nosuid,noexec"
#   ["/home"]="nodev"
#   ["/var"]="nodev"
#   ["/var/tmp"]="nodev,nosuid,noexec"
#   ["/var/log"]="nodev"
#   ["/var/log/audit"]="nodev"
# )
# log_message "Checking and advising for filesystem mount options..."
# for PART in "${!PART_OPTS[@]}"; do
#   if grep -E "\s$PART\s" /etc/fstab | grep -vq "${PART_OPTS[$PART]}"; then
#     log_message "WARNING: $PART is not properly mounted with: ${PART_OPTS[$PART]}"
#     log_message "Manual action required: Edit /etc/fstab and remount with correct options."
#     if mountpoint -q "$PART"; then
#       sudo mount -o remount,"${PART_OPTS[$PART]}" "$PART" || true
#       log_message "$PART remounted with options: ${PART_OPTS[$PART]}"
#     fi
#   fi
# done

# ########################################
# # 1.2.1 Ensure package repositories and GPG keys are configured
# ########################################
# log_message "Checking for unsigned APT repositories..."
# UNSIGNED=$(grep -r 'deb ' /etc/apt/sources.list /etc/apt/sources.list.d/ | grep -v 'signed-by')
# if [ -n "$UNSIGNED" ]; then
#   log_message "WARNING: Unsigned repositories found. Edit files to include signed-by options and proper GPG keys."
# fi
# log_message "Enforcing APT GPG signature checking..."
# sudo tee /etc/apt/apt.conf.d/99cis-verify-signatures >/dev/null <<EOF
# APT::Get::AllowUnauthenticated "false";
# EOF

# ########################################
# # 1.4.1, 1.4.2 Bootloader password and config permissions
# ########################################
# log_message "Checking for grub password..."
# GRUB_CFG="/boot/grub/grub.cfg"
# if ! grep -q "password_pbkdf2" $GRUB_CFG; then
#   log_message "No grub password set. To set one:"
#   log_message "Run: grub-mkpasswd-pbkdf2"
#   log_message "Then add to /etc/grub.d/40_custom: set superusers=\"root\" password_pbkdf2 root <your hash>"
#   log_message "Then run: sudo update-grub"
# fi
# log_message "Setting grub config permissions..."
# sudo chown root:root $GRUB_CFG
# sudo chmod 600 $GRUB_CFG
# sudo chmod -R go-rwx /etc/grub.d/

# ########################################
# # 1.5 Process Hardening
# ########################################
# log_message "Configuring process hardening sysctl values..."
# sudo tee /etc/sysctl.d/99-cis-hardening.conf >/dev/null <<EOF
# kernel.randomize_va_space=2
# kernel.core_pattern=|/bin/false
# fs.suid_dumpable=0
# kernel.yama.ptrace_scope=2
# EOF
# sudo sysctl --system
# echo "* hard core 0" | sudo tee -a /etc/security/limits.conf
# log_message "Disabling Apport (automatic error reporting)..."
# sudo systemctl disable apport.service 2>/dev/null || true
# sudo systemctl mask apport.service 2>/dev/null || true
# log_message "Ensuring prelink is not installed..."
# sudo apt-get purge -y prelink 2>/dev/null || true

# ########################################
# # 1.6 Configure command line warning banners and permissions
# ########################################
# LEGAL_BANNER="Authorized uses only. All activity may be monitored and reported."
# for FILE in /etc/motd /etc/issue /etc/issue.net; do
#   echo "$LEGAL_BANNER" | sudo tee $FILE >/dev/null
#   sudo chown root:root $FILE
#   sudo chmod 644 $FILE
# done

# ########################################
# # 1.7 Cinnamon Desktop Environment Hardening
# ########################################
# # if command -v gsettings >/dev/null; then
# #   log_message "Configuring Cinnamon Desktop Environment security settings..."
# #   gsettings set org.cinnamon.desktop.lockdown disable-user-list true
# #   gsettings set org.cinnamon.settings-daemon.plugins.power sleep-inactive-ac-timeout 900
# #   gsettings set org.cinnamon.settings-daemon.plugins.power sleep-inactive-ac-type 'suspend'
# #   gsettings set org.cinnamon.desktop.session idle-delay 900
# #   gsettings set org.cinnamon.desktop.media-handling autorun-never true
# # fi

# ########################################
# # 2.1 Server Services
# ########################################
# log_message "Disabling unused server services according to CIS..."
# SERVER_SERVICES=(
#   autofs avahi-daemon isc-dhcp-server bind9 dnsmasq slapd dovecot nfs-kernel-server nis cups rpcbind rsync snmp squid apache2 nginx xinetd xserver-xorg
# )
# for SVC in "${SERVER_SERVICES[@]}"; do
#   if systemctl list-unit-files | grep -q "^$SVC"; then
#     if systemctl is-enabled --quiet "$SVC"; then
#       log_message "Disabling $SVC..."
#       sudo systemctl disable "$SVC" --now
#     fi
#     if dpkg -l | grep -qw "$SVC"; then
#       log_message "Purging unused server package: $SVC"
#       sudo apt-get purge -y "$SVC"
#     fi
#   fi
# done

# for SVC in vsftpd tftpd samba openssh-server; do
#   if systemctl list-unit-files | grep -q "^$SVC"; then
#     if systemctl is-enabled --quiet "$SVC"; then
#       read -r -p "Do you want to disable $SVC? (y/n): " ans
#       log_message "Prompted user to disable $SVC: $ans"
#       if [[ "$ans" =~ ^[Yy]$ ]]; then
#         sudo systemctl disable "$SVC" --now
#         log_message "$SVC disabled."
#       fi
#     fi
#     if dpkg -l | grep -qw "$SVC"; then
#       read -r -p "Do you want to remove $SVC package? (y/n): " ans
#       log_message "Prompted user to remove $SVC: $ans"
#       if [[ "$ans" =~ ^[Yy]$ ]]; then
#         sudo apt-get purge -y "$SVC"
#         log_message "$SVC package removed."
#       fi
#     fi
#   fi
# done

# ########################################
# # 2.1.2 Mail Transfer Agent - local only
# ########################################
# if [ -f /etc/postfix/main.cf ]; then
#   log_message "Configuring Postfix for local-only mode..."
#   sudo sed -i 's/^inet_interfaces = .*/inet_interfaces = loopback-only/' /etc/postfix/main.cf || \
#   echo "inet_interfaces = loopback-only" | sudo tee -a /etc/postfix/main.cf
#   sudo systemctl restart postfix
# fi
# if [ -f /etc/exim4/update-exim4.conf.conf ]; then
#   log_message "Configuring Exim for local-only mode..."
#   sudo sed -i "s/^dc_local_interfaces=.*/dc_local_interfaces='127.0.0.1'/" /etc/exim4/update-exim4.conf.conf
#   sudo systemctl restart exim4
# fi

# ########################################
# # 2.2 Client Services
# ########################################
# CLIENT_PKGS=(nis rsh-client talk telnet ldap-utils)
# for PKG in "${CLIENT_PKGS[@]}"; do
#   if dpkg -l | grep -qw "$PKG"; then
#     log_message "Purging $PKG client package..."
#     sudo apt-get purge -y "$PKG"
#   fi
# done
# if dpkg -l | grep -qw ftp; then
#   read -r -p "Do you want to remove ftp client package? (y/n): " ans
#   log_message "Prompted user to remove ftp client: $ans"
#   if [[ "$ans" =~ ^[Yy]$ ]]; then
#     sudo apt-get purge -y ftp
#     log_message "ftp client package removed."
#   fi
# fi

########################################
# 2.3 Time Synchronization
########################################
# log_message "Ensuring systemd-timesyncd is enabled and configured..."
# if ! systemctl is-enabled --quiet systemd-timesyncd; then
#   sudo systemctl enable systemd-timesyncd --now
# fi
# if ! systemctl is-active --quiet systemd-timesyncd; then
#   sudo systemctl start systemd-timesyncd
# fi
# if [ -f /etc/systemd/timesyncd.conf ]; then
#   NTP_SERVER="time.nist.gov"
#   sudo sed -i "s|^#NTP=.*$|NTP=$NTP_SERVER|" /etc/systemd/timesyncd.conf
#   sudo sed -i "s|^NTP=.*$|NTP=$NTP_SERVER|" /etc/systemd/timesyncd.conf
#   sudo systemctl restart systemd-timesyncd
# fi

########################################
# 2.4 Job Schedulers: Cron
########################################
# log_message "Ensuring cron daemon is enabled and running..."
# if ! systemctl is-enabled --quiet cron; then
#   sudo systemctl enable cron
# fi
# if ! systemctl is-active --quiet cron; then
#   sudo systemctl start cron
# fi

# CRON_PATHS=(
#   /etc/crontab
#   /etc/cron.hourly
#   /etc/cron.daily
#   /etc/cron.weekly
#   /etc/cron.monthly
#   /etc/cron.d
# )
# for PTH in "${CRON_PATHS[@]}"; do
#   if [ -e "$PTH" ]; then
#     sudo chown root:root "$PTH"
#     if [ -d "$PTH" ]; then
#       sudo chmod 700 "$PTH"
#     else
#       sudo chmod 600 "$PTH"
#     fi
#   fi
# done

# CRON_USERS=$(ls /var/spool/cron/crontabs 2>/dev/null || true)
# for USER in $CRON_USERS; do
#   sudo chown root:crontab "/var/spool/cron/crontabs/$USER"
#   sudo chmod 600 "/var/spool/cron/crontabs/$USER"
# done

# ########################################
# # 3.1 Config Network Devices
# ########################################
# log_message "Checking IPv6 status..."
# if [ "$(sysctl -n net.ipv6.conf.all.disable_ipv6)" = "1" ]; then
#   log_message "IPv6 is disabled."
# else
#   log_message "IPv6 is enabled. If not used, consider disabling by adding net.ipv6.conf.all.disable_ipv6=1 to /etc/sysctl.d/cis-network.conf"
# fi

# log_message "Checking for Bluetooth services..."
# if systemctl list-unit-files | grep -q '^bluetooth'; then
#   if systemctl is-enabled --quiet bluetooth; then
#     log_message "Bluetooth service is enabled. Disabling..."
#     sudo systemctl disable bluetooth --now
#   fi
#   if dpkg -l | grep -qw bluetooth; then
#     log_message "Purging bluetooth package..."
#     sudo apt-get purge -y bluetooth
#   fi
# fi

# ########################################
# # 3.2 Configure Network Kernel Modules
# ########################################
# log_message "Blacklisting unused network kernel modules..."
# NET_MODULES=(dccp tipc rds sctp)
# for MOD in "${NET_MODULES[@]}"; do
#   echo "install $MOD /bin/true" | sudo tee "/etc/modprobe.d/cis-net-$MOD.conf" >/dev/null
#   sudo modprobe -r "$MOD" 2>/dev/null || true
# done

# ########################################
# # 3.3 Configure Network Kernel Parameters
# ########################################
# log_message "Configuring network kernel parameters (sysctl)..."
# sudo tee /etc/sysctl.d/99-cis-network.conf >/dev/null <<EOF
# # 3.3.1 Disable IP forwarding and redirects
# net.ipv4.ip_forward=0
# net.ipv6.conf.all.forwarding=0
# net.ipv4.conf.all.send_redirects=0
# net.ipv4.conf.default.send_redirects=0
# net.ipv4.conf.all.accept_redirects=0
# net.ipv4.conf.default.accept_redirects=0
# net.ipv4.conf.all.secure_redirects=0
# net.ipv4.conf.default.secure_redirects=0
# net.ipv6.conf.all.accept_redirects=0
# net.ipv6.conf.default.accept_redirects=0
# net.ipv4.conf.all.accept_source_route=0
# net.ipv4.conf.default.accept_source_route=0
# net.ipv6.conf.all.accept_source_route=0
# net.ipv6.conf.default.accept_source_route=0
# net.ipv4.icmp_echo_ignore_broadcasts=1
# net.ipv4.icmp_ignore_bogus_error_responses=1
# net.ipv6.conf.all.router_solicitations=0
# net.ipv6.conf.default.router_solicitations=0

# # 3.3.2 Enable reverse path filtering and TCP SYN cookies
# net.ipv4.conf.all.rp_filter=1
# net.ipv4.conf.default.rp_filter=1
# net.ipv4.tcp_syncookies=1

# # 3.3.3 Log suspicious packets
# net.ipv4.conf.all.log_martians=1
# net.ipv4.conf.default.log_martians=1
# EOF
# sudo sysctl --system

# ########################################
# # 4.1 Firewall: GUFW/ufw
# ########################################
# log_message "CIS Section 4: Ensuring GUFW and UFW Firewall..."

# if ! dpkg -l | grep -qw gufw; then
#   log_message "Installing gufw package..."
#   sudo apt-get update
#   sudo apt-get install -y gufw
# else
#   log_message "gufw package already installed."
# fi

# if ! dpkg -l | grep -qw ufw; then
#   log_message "Installing ufw firewall package..."
#   sudo apt-get install -y ufw
# fi

# log_message "Enabling and configuring ufw firewall to CIS highest standard..."
# sudo ufw default deny incoming
# sudo ufw default allow outgoing
# sudo ufw allow 22/tcp
# sudo ufw limit 22/tcp
# sudo ufw allow 443/tcp
# sudo ufw deny 80/tcp
# sudo ufw deny 23/tcp
# sudo ufw deny 21/tcp
# sudo ufw deny 25/tcp
# sudo ufw deny 445/tcp
# sudo ufw deny 139/tcp
# sudo ufw logging high
# sudo ufw --force enable
# sudo systemctl enable ufw

# sudo touch /var/log/ufw.log
# sudo chown root:root /var/log/ufw.log
# sudo chmod 600 /var/log/ufw.log

# log_message "CIS Linux Mint 22 Section 1-4 hardening complete."

# ########################################
# # 5.1 Privilege Escalation Controls (sudo and su)
# ########################################

# if ! dpkg -l | grep -qw sudo; then
#   log_message "Installing sudo..."
#   sudo apt-get update
#   sudo apt-get install -y sudo
# fi

# if ! grep -q "^Defaults\s\+use_pty" /etc/sudoers; then
#   echo "Defaults use_pty" | sudo tee -a /etc/sudoers
#   log_message "Added Defaults use_pty to /etc/sudoers"
# fi

# if ! grep -q "^Defaults\s\+logfile=" /etc/sudoers; then
#   echo "Defaults logfile=\"/var/log/sudo.log\"" | sudo tee -a /etc/sudoers
#   log_message "Configured sudo logfile in /etc/sudoers"
# fi
# sudo touch /var/log/sudo.log
# sudo chown root:root /var/log/sudo.log
# sudo chmod 600 /var/log/sudo.log

# for file in /etc/sudoers /etc/sudoers.d/*; do
#   if sudo grep -q "!authenticate" "$file"; then
#     log_message "REMOVING: !authenticate from $file"
#     sudo sed -i '/!authenticate/d' "$file"
#   fi
#   if sudo grep -q "NOPASSWD" "$file"; then
#     log_message "REMOVING: NOPASSWD from $file"
#     sudo sed -i '/NOPASSWD/d' "$file"
#   fi
# done

# sudo sed -i '/timestamp_timeout/d' /etc/sudoers /etc/sudoers.d/*

# if ! grep -q "^Defaults\s\+timestamp_timeout=" /etc/sudoers; then
#   echo "Defaults timestamp_timeout=5" | sudo tee -a /etc/sudoers
#   log_message "Set sudo timestamp_timeout to 5 minutes"
# fi

# sudo groupadd -f wheel
# sudo dpkg-statoverride --update --add root wheel 4750 /bin/su
# log_message "Restricted su command to wheel group"

########################################
# 5.2 PAM Hardening
########################################

sudo apt-get install -y libpam-modules libpam-pwquality

sudo tee /etc/pam.d/common-auth >/dev/null <<EOL
auth    required                        pam_tally2.so onerr=fail deny=5 unlock_time=900 even_deny_root_account
auth    requisite                       pam_faillock.so audit deny=3 unlock_time=900 even_deny_root_account
auth    [success=1 default=ignore]      pam_unix.so sha512
auth    requisite                       pam_deny.so
auth    required                        pam_permit.so
auth    optional                        pam_cap.so
EOL

sudo tee /etc/pam.d/common-password >/dev/null <<EOL
password requisite           pam_pwquality.so retry=3 minlen=12 difok=3 reject_username dcredit=-1 ucreddifok=3 reject_username/etcit=-1 lcredit=-1 ocredit=-1 minclass=3 maxrepeat=2 maxsequence=3 gecoscheck enforce_for_root dictcheck usercheck enforcing=1
password requisite           pam_pwhistory.so remember=7 enforce_for_root
password [success=1 default=ignore] pam_unix.so sha512 obscure try_first_pass shadow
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
minlen=12
difok=3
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

# sudo chage --maxdays 15 --mindays 7 --warndays 7 --inactive 30 root

# cut -d: -f1 /etc/shadow | while read -r user; do
#   sudo chage --lastday "$(date +%s)" "$user"
# done

# ROOT_UIDS=$(awk -F: '($3 == 0) { print $1 }' /etc/passwd)
# if [ "$ROOT_UIDS" != "root" ]; then
#   log_message "WARNING: More than one UID 0 account found: $ROOT_UIDS"
# fi

# ROOT_GIDS=$(awk -F: '($3 == 0) { print $1 }' /etc/group)
# if [ "$ROOT_GIDS" != "root" ]; then
#   log_message "WARNING: More than one GID 0 group found: $ROOT_GIDS"
# fi


# sudo passwd -l -u root
# sudo tee /etc/ssh/sshd_config >/dev/null <<EOF
# Port 22
# Protocol 2
# PermitEmptyPasswords no
# PermitRootLogin no
# LoginGraceTime 120
# StrictModes yes
# RSAAuthentication yes
# PubkeyAuthentication yes
# HostbasedAuthentication no
# PasswordAuthentication no
# PermitUserEnvironment no
# MaxAuthTries 4
# AllowTcpForwarding no
# X11Forwarding no
# IgnoreRhosts yes
# PermitTunnel no
# AllowAgentForwarding no
# Ciphers aes256-ctr,aes192-ctr,aes128-ctr
# EOF

# if [ -f /etc/ssh/ssh_config ]; then
#     sudo tee -a /etc/ssh/ssh_config <<EOL
# Host *
#     Protocol 2
#     ForwardAgent no
#     ForwardX11 no
#     RhostsRSAAuthentication no
#     RSAAuthentication yes
#     PasswordAuthentication no
#     HostbasedAuthentication no
#     GSSAPIAuthentication no
#     GSSAPIDelegateCredentials no
#     UseRoaming no
#     BatchMode no
#     CheckHostIP yes
#     AddressFamily inet
# EOL
#     sudo chmod 600 /etc/ssh/ssh_config
#     log_message "ssh_config configured"
# fi
# sudo chmod 600 /etc/ssh/sshd_config
# log_message "sshd_config configured"

    
# ROOT_PATH=$(sudo -i env | grep "^PATH=")
# IFS=':' read -ra DIRS <<< "${ROOT_PATH/PATH=/}"
# for DIR in "${DIRS[@]}"; do
#   if [ ! -d "$DIR" ] || [ "$(stat -c %U "$DIR")" != "root" ] || [ "$(stat -c %G "$DIR")" != "root" ] || [ "$(stat -c %a "$DIR")" -gt 755 ]; then
#     log_message "WARNING: $DIR in root's PATH has improper ownership/permissions"
#   fi
# done

# if ! grep -q "umask 027" /root/.profile; then
#   echo "umask 027" | sudo tee -a /root/.profile
# fi

# awk -F: '($3 < 1000 && $1 != "root") {print $1}' /etc/passwd | while read -r user; do
#   sudo usermod -s /usr/sbin/nologin "$user"
# done

# awk -F: '($7 == "/usr/sbin/nologin") {print $1}' /etc/passwd | while read -r user; do
#   sudo usermod -L "$user"
# done

sudo sed -i '/nologin/d' /etc/shells

echo "TMOUT=900" | sudo tee -a /etc/profile
echo "umask 027" | sudo tee -a /etc/profile

log_message "CIS Linux Mint 22 Section 5 access control hardening complete."

########################################
# 6.1 System Logging
########################################

log_message "Ensuring systemd-journald service is enabled and active..."
sudo systemctl enable systemd-journald
sudo systemctl start systemd-journald

log_message "Configuring systemd-journald log rotation and access..."
sudo sed -i '/^.*SystemMaxUse/d' /etc/systemd/journald.conf
sudo sed -i '/^.*SystemKeepFree/d' /etc/systemd/journald.conf
sudo sed -i '/^.*MaxRetentionSec/d' /etc/systemd/journald.conf
echo "SystemMaxUse=500M" | sudo tee -a /etc/systemd/journald.conf
echo "SystemKeepFree=100M" | sudo tee -a /etc/systemd/journald.conf
echo "MaxRetentionSec=1month" | sudo tee -a /etc/systemd/journald.conf

log_message "Configuring journald options (Compress, Storage)..."
sudo sed -i '/^.*Compress/d' /etc/systemd/journald.conf
sudo sed -i '/^.*Storage/d' /etc/systemd/journald.conf
echo "Compress=yes" | sudo tee -a /etc/systemd/journald.conf
echo "Storage=persistent" | sudo tee -a /etc/systemd/journald.conf

log_message "Disabling ForwardToSyslog in journald..."
sudo sed -i '/^.*ForwardToSyslog/d' /etc/systemd/journald.conf
echo "ForwardToSyslog=no" | sudo tee -a /etc/systemd/journald.conf

log_message "Ensuring systemd-journal-remote is installed..."
sudo apt-get install -y systemd-journal-remote

log_message "Ensuring systemd-journal-upload is enabled and active, authentication configured..."
sudo systemctl enable systemd-journal-upload
sudo systemctl start systemd-journal-upload
sudo sed -i '/^.*UploadAuthentication/d' /etc/systemd/journal-upload.conf
echo "UploadAuthentication=yes" | sudo tee -a /etc/systemd/journal-upload.conf

log_message "Ensuring systemd-journal-remote service is NOT enabled..."
sudo systemctl disable systemd-journal-remote
sudo systemctl stop systemd-journal-remote

log_message "Setting log file and directory permissions..."
sudo find /var/log -type f -exec chmod 600 {} \;
sudo find /var/log -type d -exec chmod 700 {} \;
sudo chown -R root:root /var/log

########################################
# 6.2 System Auditing
########################################

log_message "Ensuring auditd package is installed..."
sudo apt-get install -y auditd audispd-plugins

log_message "Enabling and starting auditd service..."
sudo systemctl enable auditd
sudo systemctl start auditd

log_message "Ensuring audit for processes before auditd is enabled..."
sudo sed -i '/^GRUB_CMDLINE_LINUX/ s/"$/ audit=1"/' /etc/default/grub
sudo update-grub

log_message "Configuring audit_backlog_limit..."
sudo sed -i '/^GRUB_CMDLINE_LINUX/ s/"$/ audit_backlog_limit=8192"/' /etc/default/grub
sudo update-grub

log_message "Configuring audit log storage and retention..."
sudo sed -i '/^max_log_file =/d' /etc/audit/auditd.conf
sudo sed -i '/^max_log_file_action =/d' /etc/audit/auditd.conf
sudo sed -i '/^space_left_action =/d' /etc/audit/auditd.conf
sudo sed -i '/^admin_space_left_action =/d' /etc/audit/auditd.conf
sudo sed -i '/^action_mail_acct =/d' /etc/audit/auditd.conf
echo "max_log_file = 50" | sudo tee -a /etc/audit/auditd.conf
echo "max_log_file_action = HALT" | sudo tee -a /etc/audit/auditd.conf
echo "space_left_action = email" | sudo tee -a /etc/audit/auditd.conf
echo "admin_space_left_action = halt" | sudo tee -a /etc/audit/auditd.conf
echo "action_mail_acct = root" | sudo tee -a /etc/audit/auditd.conf

log_message "Setting audit log file permissions..."
sudo find /var/log/audit -type f -exec chmod 600 {} \;
sudo find /var/log/audit -type d -exec chmod 700 {} \;
sudo chown -R root:root /var/log/audit

log_message "Configuring audit rules..."
sudo tee /etc/audit/rules.d/cis.rules >/dev/null <<'EOF'
# Collect changes to sudoers
-w /etc/sudoers -p wa -k scope
-w /etc/sudoers.d/ -p wa -k scope
-a always,exit -F arch=b64 -S execve -C uid!=euid -k actions
-a always,exit -F arch=b32 -S execve -C uid!=euid -k actions
-w /var/log/sudo.log -p wa -k logins
-w /etc/adjtime -p wa -k time-change
-w /etc/passwd -p wa -k user-change
-w /etc/group -p wa -k group-change
-w /etc/shadow -p wa -k shadow-change
-w /etc/gshadow -p wa -k gshadow-change
-w /etc/audit/ -p wa -k auditconf
-a always,exit -F path=/usr/bin/sudo -F perm=x -k sudo
-a always,exit -F path=/bin/su -F perm=x -k su
-a always,exit -F arch=b64 -S open,openat,creat,truncate,ftruncate -F exit=-EACCES -k unsuccessful
-a always,exit -F arch=b32 -S open,openat,creat,truncate,ftruncate -F exit=-EACCES -k unsuccessful
-w /etc/passwd -p wa -k user-group
-w /etc/group -p wa -k user-group
-w /etc/shadow -p wa -k user-group
-w /etc/gshadow -p wa -k user-group
-a always,exit -F arch=b64 -S chmod,chown,fchmod,fchown -k perm-mod
-a always,exit -F arch=b32 -S chmod,chown,fchmod,fchown -k perm-mod
-a always,exit -F arch=b64 -S mount -k mount
-a always,exit -F arch=b32 -S mount -k mount
-w /var/run/utmp -p wa -k session
-w /var/log/wtmp -p wa -k session
-w /var/log/btmp -p wa -k session
-a always,exit -F arch=b64 -S unlink,unlinkat,rename,renameat -F auid>=1000 -F auid!=4294967295 -k delete
-a always,exit -F arch=b32 -S unlink,unlinkat,rename,renameat -F auid>=1000 -F auid!=4294967295 -k delete
-w /etc/selinux/ -p wa -k mac-policy
-a always,exit -F path=/usr/bin/chcon -F perm=x -k mac-mod
-a always,exit -F path=/usr/bin/setfacl -F perm=x -k mac-mod
-a always,exit -F path=/usr/bin/chacl -F perm=x -k mac-mod
-a always,exit -F path=/usr/sbin/usermod -F perm=x -k mac-mod
-w /sbin/insmod -p x -k modules
-w /sbin/rmmod -p x -k modules
-w /sbin/modprobe -p x -k modules
-e 2
EOF

sudo augenrules --load
sudo systemctl restart auditd

if ! diff <(auditctl -l) <(cat /etc/audit/audit.rules); then
  log_message "WARNING: Audit config mismatch"
fi


########################################
# 6.3 Integrity Checking
########################################

log_message "Ensuring AIDE is installed..."
sudo apt-get install -y aide

log_message "Initializing AIDE database..."
sudo aideinit

log_message "Setting up regular AIDE checks..."
sudo tee /etc/cron.daily/aide_check >/dev/null <<'EOF'
#!/bin/bash
/usr/bin/aide.wrapper --check
EOF
sudo chmod 700 /etc/cron.daily/aide_check

log_message "Protecting integrity of audit tools with cryptographic hashes..."
for tool in /usr/sbin/auditctl /usr/sbin/auditd /usr/bin/aide /usr/sbin/ausearch /usr/sbin/aureport; do
  sha256sum "$tool" >> /etc/audit/audit_tool_hashes.sha256
done
sudo chmod 600 /etc/audit/audit_tool_hashes.sha256
sudo chown root:root /etc/audit/audit_tool_hashes.sha256

log_message "CIS Linux Mint 22 Section 6 logging, auditing, and integrity hardening complete."

########################################
# 7.1 System File Permission
########################################

log_message "7.1.1: Securing sensitive system files..."
sudo chmod 644 /etc/passwd /etc/group /etc/shells
sudo chmod 600 /etc/shadow /etc/gshadow /etc/security/opasswd
sudo chmod 644 /etc/passwd- /etc/group- /etc/gshadow- /etc/shadow-
sudo chown root:root /etc/passwd /etc/passwd- /etc/group /etc/group- /etc/shadow /etc/shadow- /etc/gshadow /etc/gshadow- /etc/shells /etc/security/opasswd

log_message "7.1.2: Securing world-writable files and directories..."
find / -xdev -type f -perm -0002 -exec chmod o-w {} \; -exec log_message "Removed world-writable from file: {}" \;
find / -xdev -type d -perm -0002 -exec chmod o-w {} \; -exec log_message "Removed world-writable from dir: {}" \;

log_message "7.1.3: Checking for files/directories without owner/group..."
find / -xdev \( -nouser -o -nogroup \) -print | tee -a "$script_log.txt"
find / -xdev \( -nouser -o -nogroup \) -exec chown root:root {} \; -exec log_message "Fixed owner/group for: {}" \;

log_message "7.1.4: Reviewing SUID and SGID files..."
find / -xdev -type f \( -perm -4000 -o -perm -2000 \) -print | tee -a "$script_log.txt"


########################################
# 7.2 Local User and Group Setting
########################################

# log_message "7.2.1: Ensuring accounts use shadowed passwords..."
# awk -F: '($2 != "x") {print $1}' /etc/passwd | while read -r user; do
#     log_message "User $user does not use shadowed password"
# done

# log_message "7.2.2: Ensuring /etc/shadow password fields are not empty..."
# awk -F: '($2 == "" ) {print $1}' /etc/shadow | while read -r user; do
#     log_message "User $user has empty password field in /etc/shadow"
# done

# log_message "7.2.3: Ensuring all groups in /etc/passwd exist in /etc/group..."
# awk -F: '{print $4}' /etc/passwd | while read -r group; do
#     if ! grep -q "^$group:" /etc/group; then
#         log_message "Group $group referenced in /etc/passwd does not exist in /etc/group"
#     fi
# done

# log_message "7.2.4: Ensuring shadow group is empty..."
# if [ "$(awk -F: '/^shadow:/ {print $4}' /etc/group)" != "" ]; then
#     log_message "Shadow group is not empty"
# fi

# log_message "7.2.5: Ensuring no duplicated UIDs, GIDs, usernames, groupnames..."
# awk -F: '{print $3}' /etc/passwd | sort | uniq -d | while read -r uid; do
#     log_message "Duplicate UID found: $uid"
# done
# awk -F: '{print $3}' /etc/group | sort | uniq -d | while read -r gid; do
#     log_message "Duplicate GID found: $gid"
# done
# awk -F: '{print $1}' /etc/passwd | sort | uniq -d | while read -r user; do
#     log_message "Duplicate username found: $user"
# done
# awk -F: '{print $1}' /etc/group | sort | uniq -d | while read -r group; do
#     log_message "Duplicate groupname found: $group"
# done

# log_message "7.2.6: Ensuring interactive user home directories are configured..."
# awk -F: '($3 >= 1000 && $7 !~ /(nologin|false)/) {print $6}' /etc/passwd | while read -r home; do
#     if [ ! -d "$home" ]; then
#         log_message "Home directory $home does not exist"
#     else
#         sudo chmod 750 "$home"
#         sudo chown "$(basename "$home")":"$(basename "$home")" "$home"
#     fi
# done

# log_message "7.2.7: Ensuring dot files access in home directories is configured..."
# awk -F: '($3 >= 1000 && $7 !~ /(nologin|false)/) {print $6}' /etc/passwd | while read -r home; do
#     if [ -d "$home" ]; then
#         find "$home" -maxdepth 1 -name ".*" -type f -exec chmod 600 {} \; -exec log_message "Secured dot file: {} in $home" \;
#     fi
# done

# log_message "CIS Linux Mint 22 Section 7 system maintenance hardening complete."


########################################
#Extra setting
########################################
chmod go-wx /etc/crontab 
chmod -R go-rwx /etc/security 
chmod go-rwx /etc/sysctl.conf 
chmod go-rwx /etc/hosts.allow 
chmod go-rwx /etc/hosts.deny 
chmod go-w /etc/issue 
chmod 700 /etc/apt/trusted.gpg.d
chmod 644 /etc/resolv.conf
chmod 644 /etc/hosts
chmod 644 /etc/host.conf
chmod 644 /etc/hosts.deny
chmod 644 /etc/ufw/sysctl.conf
log_message "Extra files permission set"


log_message "CIS Linux Mint 22 Benchmark Complete - shimobri"
