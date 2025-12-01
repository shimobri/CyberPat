#!/bin/bash


set -euo pipefall
touch script_log.txt
touch script_warning.txt

log_message() {
  echo "$1" >> "script_log.txt"
}
log_warning() {
  echo "$1" >> "script_warning.txt"
}

################# Updates ############################
sudo apt update -y && sudo apt upgrade -y && sudo apt dist-upgrade -y && sudo apt full-upgrade -y | sudo tee -a script_log.txt
log_message "APT Updated"

################## CIS 1.1.1 #########################
KERNEL_FS_MODULES=(
  cramfs freevxfs hfs hfsplus overlay squashfs udf usb-storage
)
log_message "CIS 1.1.1 Processing"

for MOD in "${KERNEL_FS_MODULES[@]}"; do 
  echo "install $MOD /bin/true" | sudo tee "/etc/modprobe.d/cis-$MOD.conf" >/dev/null
  sudo modprobe -r "$MOD" 2>/dev/null || true
done

############## CIS 1.1.2 ###########################
declare -A PART_OPTS=(
  ["/tmp"]="nodev,nosuid,noexec"
  ["/dev/shm"]="nodev,nosuid,noexec"
  ["/home"]="nodev"
  ["/var"]="nodev"
  ["/var/tmp"]="nodev,nosuid,noexec"
  ["/var/log"]="nodev"
  ["/var/log/audit"]="nodev"  
)
log_message "CIS 1.1.2 Processing"
for PART in "${!PART_OPTS[@]}"; do
  if grep -E "\s$PART\s" /etc/fstab | grep -vq "${PART_OPTS[$PART]}"; then
    log_warning "$PART is not properly mounted with: ${PART_OPTS[$PART]}, edit /etc/fstab and remount with correct options"
    if mountpoint -q "$PART"; then
      sudo mount -o remount, "${PART_OPTS[$PART]}" "$PART" || true
      log_message "$PART remounted with options: ${PART_OPTS[$PART]}"
    fi
  fi
done

################# CIS 1.2.1 #######################
log_message "CIS 1.2.1 Processing"
UNSIGNED=$(grep -r 'deb ' /etc/apt/sources.list /etc/apt/sources.list.d/ | grep -v 'signed-by')
if [ -n "$UNSIGNED" ]; then
  log_warning "Unsigned repo founded for /etc/apt"
fi
sudo tee /etc/apt/apt.conf.d/99cis-verify-signatures >/dev/null <<EOF
APT::Get::AllowUnauthenticated "false";
EOF

################## CIS 1.4.1/2 ###################
log_message "CIS 1.4.1 & 1.4.2 Processing"
GRUB_CFG="/boot/grub/grub.cfg"
if ! grep -q "password_pbkdf2" $GRUB_CFG; then
  log_warning "grub passwd missing, run `grub-mkpasswd-pbkdf2`, then add to /etc/grub.d/40_custom >> set superusers=\"root\" password_pbkdf2 root <ur hash>, then run `sudo update-grub`"
fi
sudo chown root:root $GRUB_CFG
sudo chmod 600 $GRUB_CFG
sudo chmod -R go-rwx /etc/grub.d/

##################### CIS 1.5 ########################
log_message "CIS 1.5 Processing"
sudo tee /etc/sysctl.d/99-cis-hardening.conf >/dev/null <<EOF
kernel.randomize_va_space=2
kernel.core_pattern=|/bin/false
fs.suid_dumpable=0
kernel.yama.ptrace_scope=2
EOF
sudo sysctl --system
echo "* hard core 0" | sudo tee -a /etc/security/limits.conf
log_message "Disabling Apport (automatic error reporting)..."
sudo systemctl disable apport.service 2>/dev/null || true
sudo systemctl mask apport.service 2>/dev/null || true
log_message "Ensuring prelink is not installed..."
sudo apt-get purge -y prelink 2>/dev/null || true

####################### CIS 1.6 #####################
log_message "CIS 1.6 Processing"
LEGAL_BANNER="Authorized uses only. All activity may be monitored and reported."
for FILE in /etc/motd /etc/issue /etc/issue.net; do
  echo "$LEGAL_BANNER" | sudo tee $FILE >/dev/null
  sudo chown root:root $FILE
  sudo chmod 644 $FILE
done

#######################3 CIS 2.1 #######################
log_message "CIS 2.1 Process"
SERVER_SERVICES=(
  autofs avahi-daemon isc-dhcp-server bind9 dnsmasq slapd dovecot nfs-kernel-server nis cups rpcbind rsync snmp nginx xinetd xserver-xorg
)
for SVC in "${SERVER_SERVICES[@]}"; do
  if systemctl list-unit-files | grep -q "^$SVC"; then
    if systemctl is-enabled --quiet "$SVC"; then
      log_message "Disabling $SVC..."
      sudo systemctl disable "$SVC" --now
    fi
    if dpkg -l | grep -qw "$SVC"; then
      log_message "Purging unused server package: $SVC"
      sudo apt-get purge -y "$SVC"
    fi
  fi
done

for SVC in apache2 squid vsftpd tftpd samba openssh-server; do
  if systemctl list-unit-files | grep -q "^$SVC"; then
    if systemctl is-enabled --quiet "$SVC"; then
      read -r -p "Do you want to disable $SVC? (y/n): " ans
      log_message "Prompted user to disable $SVC: $ans"
      if [[ "$ans" =~ ^[Yy]$ ]]; then
        sudo systemctl disable "$SVC" --now
        log_message "$SVC disabled."
      fi
    fi
    if dpkg -l | grep -qw "$SVC"; then
      read -r -p "Do you want to remove $SVC package? (y/n): " ans
      log_message "Prompted user to remove $SVC: $ans"
      if [[ "$ans" =~ ^[Yy]$ ]]; then
        sudo apt-get purge -y "$SVC"
        log_message "$SVC package removed."
      fi
    fi
  fi
done

######################### CIS 2.1.2 #############################
if [ -f /etc/postfix/main.cf ]; then
  log_message "Configuring Postfix for local-only mode..."
  sudo sed -i 's/^inet_interfaces = .*/inet_interfaces = loopback-only/' /etc/postfix/main.cf || \
  echo "inet_interfaces = loopback-only" | sudo tee -a /etc/postfix/main.cf
  sudo systemctl restart postfix
fi
if [ -f /etc/exim4/update-exim4.conf.conf ]; then
  log_message "Configuring Exim for local-only mode..."
  sudo sed -i "s/^dc_local_interfaces=.*/dc_local_interfaces='127.0.0.1'/" /etc/exim4/update-exim4.conf.conf
  sudo systemctl restart exim4
fi

###################### CIS 2.2 ################################
CLIENT_PKGS=(nis rsh-client talk telnet ldap-utils)
for PKG in "${CLIENT_PKGS[@]}"; do
  if dpkg -l | grep -qw "$PKG"; then
    log_message "Purging $PKG client package..."
    sudo apt-get purge -y "$PKG"
  fi
done

####################### CIS 2.4 ################################
log_message "CIS 2.4 Processing"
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

CRON_USERS=$(ls /var/spool/cron/crontabs 2>/dev/null || true)
for USER in $CRON_USERS; do
  sudo chown root:crontab "/var/spool/cron/crontabs/$USER"
  sudo chmod 600 "/var/spool/cron/crontabs/$USER"
done

###################### CIS 3.1 ##############################
log_message "CIS 3.1 Processing"
if [ "$(sysctl -n net.ipv6.conf.all.disable_ipv6)" = "1" ]; then
  log_message "IPv6 is disabled."
else
  log_warning "IPv6 is enabled. If not used, consider disabling by adding net.ipv6.conf.all.disable_ipv6=1 to /etc/sysctl.d/cis-network.conf"
fi

log_message "Checking for Bluetooth services..."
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

########################## CIS 3.2 #######################
log_message "CIS 3.2 Processing"
NET_MODULES=(dccp tipc rds sctp)
for MOD in "${NET_MODULES[@]}"; do
  echo "install $MOD /bin/true" | sudo tee "/etc/modprobe.d/cis-net-$MOD.conf" >/dev/null
  sudo modprobe -r "$MOD" 2>/dev/null || true
done

######################### CIS 3.3 #############################
log_message "CIS 3.3 Processing"
sudo tee /etc/sysctl.conf >/dev/null <<EOF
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

########################## CIS 4.1 ##########################
log_message "CIS 4.1 Processing"
sudo ufw enable
sudo ufw default deny incoming
sudo ufw default allow outgoing
sudo ufw allow 22
sudo ufw allow 443
sudo ufw deny 80
sudo ufw deny 23
sudo ufw deny 21
sudo ufw deny 25
sudo ufw deny 445
sudo ufw deny 139

sudo touch /var/log/ufw.log
sudo chown root:root /var/log/ufw.log
sudo chmod 600 /var/log/ufw.log

########################## CIS 5.1 #######################3
log_message "CIS 5.1 Processing"
if ! dpkg -l | grep -qw sudo; then
  log_message "Installing sudo..."
  sudo apt-get update
  sudo apt-get install -y sudo
fi

if ! grep -q "^Defaults\s\+use_pty" /etc/sudoers; then
  echo "Defaults use_pty" | sudo tee -a /etc/sudoers
  log_message "Added Defaults use_pty to /etc/sudoers"
fi

if ! grep -q "^Defaults\s\+logfile=" /etc/sudoers; then
  echo "Defaults logfile=\"/var/log/sudo.log\"" | sudo tee -a /etc/sudoers
  log_message "Configured sudo logfile in /etc/sudoers"
fi
sudo touch /var/log/sudo.log
sudo chown root:root /var/log/sudo.log
sudo chmod 600 /var/log/sudo.log

for file in /etc/sudoers /etc/sudoers.d/*; do
  if sudo grep -q "!authenticate" "$file"; then
    log_warning "REMOVING: !authenticate from $file"
    sudo sed -i '/!authenticate/d' "$file"
  fi
  if sudo grep -q "NOPASSWD" "$file"; then
    log_warning "REMOVING: NOPASSWD from $file"
    sudo sed -i '/NOPASSWD/d' "$file"
  fi
done

sudo sed -i '/timestamp_timeout/d' /etc/sudoers /etc/sudoers.d/*

if ! grep -q "^Defaults\s\+timestamp_timeout=" /etc/sudoers; then
  echo "Defaults timestamp_timeout=5" | sudo tee -a /etc/sudoers
  log_message "Set sudo timestamp_timeout to 5 minutes"
fi

######################### CIS 5.2 ########################
log_message "CIS 5.2 Processing"

sudo apt-get install -y libpam-modules libpam-pwquality

sudo tee /etc/pam.d/common-auth >/dev/null <<EOL
auth    requisite                       pam_faillock.so audit deny=5 unlock_time=900 even_deny_root_account
auth    [success=1 default=ignore]      pam_unix.so sha512
auth    requisite                       pam_deny.so
auth    required                        pam_permit.so
auth    optional                        pam_cap.so
EOL

sudo tee /etc/pam.d/common-password >/dev/null <<EOL
password requisite           pam_pwquality.so retry=4 minlen=14 difok=3 dcredit=-1 ucredit=-1 lcredit=-1 ocredit=-1 minclass=3 maxrepeat=2 maxsequence=3 gecoscheck enforce_for_root
password requisite           pam_pwhistory.so remember=7 enforce_for_root
password [success=1 default=ignore] pam_unix.so sha512 remember=3 obscure try_first_pass shadow yescrypt retry=4 minlen=14 difok=3 dcredit=-1 ucredit=-1 lcredit=-1 ocredit=-1 minclass=3 maxrepeat=2 maxsequence=3 gecoscheck enforce_for_root
password required            pam_permit.so
password requisite           pam_deny.so
EOL

sudo tee /etc/security/faillock.conf >/dev/null <<EOL
deny = 5
fail_interval = 900
unlock_time = 900
even_deny_root
root_unlock_time = 900
EOL

sudo tee /etc/security/pwquality.conf >/dev/null <<EOL
retry=4
minlen=14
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

sudo touch /usr/share/pam-configs/faillock
sudo tee /usr/share/pam-configs/faillock >/dev/null <<EOL
Name: Lockout on failed logins
Default: no
Priority: 0 Auth-Type:
Primary Auth:
    [default=die]         pam_faillock.so authfail
EOL

sudo touch /usr/share/pam-configs/faillock_reset
sudo tee /usr/share/pam-configs/faillock_reset >/dev/null <<EOL
Name: Reset lockout on success
Default: no
Priority: 0
Auth-Type: Additional Auth:
    required              pam_faillock.so authsucc
EOL

sudo touch /usr/share/pam-configs/faillock_notify
sudo tee /usr/share/pam-configs/faillock_notify >/dev/null <<EOL
Name: Notify on account lockout
Default: no
Priority: 1024 Auth
Type: Primary Auth:
    requisite             pam_faillock.so preauth
EOL

sudo pam-auth-update

########################## CIS 5.3 #############################
log_message "CIS 5.3 Processing"

sudo chage --maxdays 15 --mindays 7 --warndays 7 --inactive 30 root

sudo su

cut -d: -f1 /etc/shadow | while read -r user; do
  sudo chage --lastday "$(date +%s)" "$user"
  sudo chage --maxdays 15 --mindays 7 --warndays 7 --inactive 30 "$user"
done

ROOT_UIDS=$(awk -F: '($3 == 0) { print $1 }' /etc/passwd)
if [ "$ROOT_UIDS" != "root" ]; then
  log_warning "WARNING: More than one UID 0 account found: $ROOT_UIDS"
fi

ROOT_GIDS=$(awk -F: '($3 == 0) { print $1 }' /etc/group)
if [ "$ROOT_GIDS" != "root" ]; then
  log_warning "WARNING: More than one GID 0 group found: $ROOT_GIDS"
fi

sudo tee /etc/login.defs >/dev/null <<EOF
PASS_MAX_DAYS   15
PASS_MIN_DAYS   7
PASS_MIN_LEN    14
PASS_WARN_AGE   7
UID_MIN         1000
UID_MAX         60000
GID_MIN         1000
GID_MAX         60000
UMASK           027
ENCRYPT_METHOD  SHA512
EOF

sudo tee /etc/ssh/sshd_config >/dev/null <<EOF
Port 22
Protocol 2
PermitEmptyPasswords no
PermitRootLogin no
LoginGraceTime 120
StrictModes yes
RSAAuthentication yes
PubkeyAuthentication yes
HostbasedAuthentication no
PasswordAuthentication no
PermitUserEnvironment no
MaxAuthTries 4
AllowTcpForwarding no
X11Forwarding no
IgnoreRhosts yes
PermitTunnel no
AllowAgentForwarding no
Ciphers aes256-ctr,aes192-ctr,aes128-ctr
EOF

if [ -f /etc/ssh/ssh_config ]; then
    sudo tee -a /etc/ssh/ssh_config <<EOL
Host *
    Protocol 2
    ForwardAgent no
    ForwardX11 no
    RhostsRSAAuthentication no
    RSAAuthentication yes
    PasswordAuthentication no
    HostbasedAuthentication no
    GSSAPIAuthentication no
    GSSAPIDelegateCredentials no
    UseRoaming no
    BatchMode no
    CheckHostIP yes
    AddressFamily inet
EOL
    sudo chmod 600 /etc/ssh/ssh_config
    log_message "ssh_config configured"
fi
sudo chmod 600 /etc/ssh/sshd_config

sudo sed -i '/nologin/d' /etc/shells

echo "TMOUT=900" | sudo tee -a /etc/profile
echo "umask 027" | sudo tee -a /etc/profile

sudo passwd -l root

############################ CIS 6.1 ###############################
log_message "CIS 6.1 Processing"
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

########################333 CIS 6.3 ################################
log_message "CIS 6.3 Processing"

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

####################### CIS 7.1 ########################

log_message "7.1.1: Securing sensitive system files..."
sudo chmod 644 /etc/passwd /etc/group /etc/shells
sudo chmod 600 /etc/shadow /etc/gshadow /etc/security/opasswd
sudo chmod 644 /etc/passwd- /etc/group- /etc/gshadow- /etc/shadow-
sudo chown root:root /etc/passwd /etc/passwd- /etc/group /etc/group- /etc/shadow /etc/shadow- /etc/gshadow /etc/gshadow- /etc/shells /etc/security/opasswd

log_message "7.1.2: Securing world-writable files and directories..."
find / -xdev -type f -perm -0002 -exec chmod o-w {} \; -exec log_message "Removed world-writable from file: {}" \;
find / -xdev -type d -perm -0002 -exec chmod o-w {} \; -exec log_message "Removed world-writable from dir: {}" \;

log_message "7.1.3: Checking for files/directories without owner/group..."
find / -xdev \( -nouser -o -nogroup \) -print | sudo tee -a script_log.txt
find / -xdev \( -nouser -o -nogroup \) -exec chown root:root {} \; -exec log_message "Fixed owner/group for: {}" \;

log_message "7.1.4: Reviewing SUID and SGID files..."
log_warning "Hunting for weird SUID/SGID files"
find / -xdev -type f \( -perm -4000 -o -perm -2000 \) -print | tee -a script_warning.txt

##########################3 CIS 7.2 ##########################
log_message "7.2.1: Ensuring accounts use shadowed passwords..."
awk -F: '($2 != "x") {print $1}' /etc/passwd | while read -r user; do
    log_warning "User $user does not use shadowed password"
done

log_message "7.2.2: Ensuring /etc/shadow password fields are not empty..."
awk -F: '($2 == "" ) {print $1}' /etc/shadow | while read -r user; do
    log_warning "User $user has empty password field in /etc/shadow"
done

log_message "7.2.3: Ensuring all groups in /etc/passwd exist in /etc/group..."
awk -F: '{print $4}' /etc/passwd | while read -r group; do
    if ! grep -q "^$group:" /etc/group; then
        log_warning "Group $group referenced in /etc/passwd does not exist in /etc/group"
    fi
done

log_message "7.2.4: Ensuring shadow group is empty..."
if [ "$(awk -F: '/^shadow:/ {print $4}' /etc/group)" != "" ]; then
    log_warning "Shadow group is not empty"
fi

log_message "7.2.5: Ensuring no duplicated UIDs, GIDs, usernames, groupnames..."
awk -F: '{print $3}' /etc/passwd | sort | uniq -d | while read -r uid; do
    log_warning "Duplicate UID found: $uid"
done
awk -F: '{print $3}' /etc/group | sort | uniq -d | while read -r gid; do
    log_warning "Duplicate GID found: $gid"
done
awk -F: '{print $1}' /etc/passwd | sort | uniq -d | while read -r user; do
    log_warning "Duplicate username found: $user"
done
awk -F: '{print $1}' /etc/group | sort | uniq -d | while read -r group; do
    log_warning "Duplicate groupname found: $group"
done

log_message "7.2.6: Ensuring interactive user home directories are configured..."
awk -F: '($3 >= 1000 && $7 !~ /(nologin|false)/) {print $6}' /etc/passwd | while read -r home; do
    if [ ! -d "$home" ]; then
        log_warning "Home directory $home does not exist"
    else
        sudo chmod 750 "$home"
        sudo chown "$(basename "$home")":"$(basename "$home")" "$home"
    fi
done

log_message "7.2.7: Ensuring dot files access in home directories is configured..."
awk -F: '($3 >= 1000 && $7 !~ /(nologin|false)/) {print $6}' /etc/passwd | while read -r home; do
    if [ -d "$home" ]; then
        find "$home" -maxdepth 1 -name ".*" -type f -exec chmod 600 {} \; -exec log_message "Secured dot file: {} in $home" \;
    fi
done

############################ User Deleting #########################


############################# Chmods ###############################
log_message "Start changing permissions"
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
chmod 644 /etc/shadow
chmod 644 /etc/group
chmod 644 /etc/passwd
