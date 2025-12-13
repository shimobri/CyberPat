#!/bin/bash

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
# log_message "CIS 1.4.1 & 1.4.2 Processing"
# GRUB_CFG="/boot/grub/grub.cfg"
# if ! grep -q "password_pbkdf2" $GRUB_CFG; then
#   log_warning "grub passwd missing, run $(grub-mkpasswd-pbkdf2), then add to /etc/grub.d/40_custom >> set superusers=\"root\" password_pbkdf2 root <ur hash>, then run $(sudo update-grub)"
# fi
# sudo chown root:root $GRUB_CFG
# sudo chmod 600 $GRUB_CFG
# sudo chmod -R go-rwx /etc/grub.d/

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
# Kernel sysctl configuration file for Linux
#
# Version 1.14 - 2019-04-05
# Michiel Klaver - IT Professional
# http://klaver.it/linux/ for the latest version - http://klaver.it/bsd/ for a BSD variant
#
# This file should be saved as /etc/sysctl.conf and can be activated using the command:
# sysctl -e -p /etc/sysctl.conf
#
# For binary values, 0 is disabled, 1 is enabled.  See sysctl(8) and sysctl.conf(5) for more details.
#
# Tested with: Ubuntu 14.04 LTS kernel version 3.13
#              Debian 7 kernel version 3.2
#              CentOS 7 kernel version 3.10

#
# Intended use for dedicated server systems at high-speed networks with loads of RAM and bandwidth available
# Optimised and tuned for high-performance web/ftp/mail/dns servers with high connection-rates
# DO NOT USE at busy networks or xDSL/Cable connections where packetloss can be expected
# ----------

# Credits:
# http://www.enigma.id.au/linux_tuning.txt
# http://www.securityfocus.com/infocus/1729
# http://fasterdata.es.net/TCP-tuning/linux.html
# http://fedorahosted.org/ktune/browser/sysctl.ktune
# http://www.cymru.com/Documents/ip-stack-tuning.html
# http://www.kernel.org/doc/Documentation/networking/ip-sysctl.txt
# http://www.frozentux.net/ipsysctl-tutorial/chunkyhtml/index.html
# http://knol.google.com/k/linux-performance-tuning-and-measurement
# http://www.cyberciti.biz/faq/linux-kernel-tuning-virtual-memory-subsystem/
# http://www.redbooks.ibm.com/abstracts/REDP4285.html
# http://www.speedguide.net/read_articles.php?id=121
# http://lartc.org/howto/lartc.kernel.obscure.html
# http://en.wikipedia.org/wiki/Sysctl
# https://blog.cloudflare.com/http-2-prioritization-with-nginx/



###
### GENERAL SYSTEM SECURITY OPTIONS ###
###

# Controls the System Request debugging functionality of the kernel
kernel.sysrq = 0

# Controls whether core dumps will append the PID to the core filename.
# Useful for debugging multi-threaded applications.
kernel.core_uses_pid = 1

#Allow for more PIDs
kernel.pid_max = 65535

# The contents of /proc/<pid>/maps and smaps files are only visible to
# readers that are allowed to ptrace() the process
kernel.maps_protect = 1

#Enable ExecShield protection
kernel.exec-shield = 1
kernel.randomize_va_space = 2

# Controls the maximum size of a message, in bytes
kernel.msgmnb = 65535

# Controls the default maxmimum size of a mesage queue
kernel.msgmax = 65535

# Restrict core dumps
fs.suid_dumpable = 0

# Hide exposed kernel pointers
kernel.kptr_restrict = 1



###
### IMPROVE SYSTEM MEMORY MANAGEMENT ###
###

# Increase size of file handles and inode cache
fs.file-max = 209708

# Do less swapping
vm.swappiness = 30
vm.dirty_ratio = 30
vm.dirty_background_ratio = 5

# specifies the minimum virtual address that a process is allowed to mmap
vm.mmap_min_addr = 4096

# 50% overcommitment of available memory
vm.overcommit_ratio = 50
vm.overcommit_memory = 0

# Set maximum amount of memory allocated to shm to 256MB
kernel.shmmax = 268435456
kernel.shmall = 268435456

# Keep at least 64MB of free RAM space available
vm.min_free_kbytes = 65535



###
### GENERAL NETWORK SECURITY OPTIONS ###
###

#Prevent SYN attack, enable SYNcookies (they will kick-in when the max_syn_backlog reached)
net.ipv4.tcp_syncookies = 1
net.ipv4.tcp_syn_retries = 2
net.ipv4.tcp_synack_retries = 2
net.ipv4.tcp_max_syn_backlog = 4096

# Disables packet forwarding
net.ipv4.ip_forward = 0
net.ipv4.conf.all.forwarding = 0
net.ipv4.conf.default.forwarding = 0
net.ipv6.conf.all.forwarding = 0
net.ipv6.conf.default.forwarding = 0

# Disables IP source routing
net.ipv4.conf.all.send_redirects = 0
net.ipv4.conf.default.send_redirects = 0
net.ipv4.conf.all.accept_source_route = 0
net.ipv4.conf.default.accept_source_route = 0
net.ipv6.conf.all.accept_source_route = 0
net.ipv6.conf.default.accept_source_route = 0

# Enable IP spoofing protection, turn on source route verification
net.ipv4.conf.all.rp_filter = 1
net.ipv4.conf.default.rp_filter = 1

# Disable ICMP Redirect Acceptance
net.ipv4.conf.all.accept_redirects = 0
net.ipv4.conf.default.accept_redirects = 0
net.ipv4.conf.all.secure_redirects = 0
net.ipv4.conf.default.secure_redirects = 0
net.ipv6.conf.all.accept_redirects = 0
net.ipv6.conf.default.accept_redirects = 0

# Enable Log Spoofed Packets, Source Routed Packets, Redirect Packets
net.ipv4.conf.all.log_martians = 1
net.ipv4.conf.default.log_martians = 1

# Decrease the time default value for tcp_fin_timeout connection
net.ipv4.tcp_fin_timeout = 7

# Decrease the time default value for connections to keep alive
net.ipv4.tcp_keepalive_time = 300
net.ipv4.tcp_keepalive_probes = 5
net.ipv4.tcp_keepalive_intvl = 15

# Don't relay bootp
net.ipv4.conf.all.bootp_relay = 0

# Don't proxy arp for anyone
net.ipv4.conf.all.proxy_arp = 0

# Turn on the tcp_timestamps, accurate timestamp make TCP congestion control algorithms work better
net.ipv4.tcp_timestamps = 1

# Don't ignore directed pings
net.ipv4.icmp_echo_ignore_all = 0

# Enable ignoring broadcasts request
net.ipv4.icmp_echo_ignore_broadcasts = 1

# Enable bad error message Protection
net.ipv4.icmp_ignore_bogus_error_responses = 1

# Allowed local port range
net.ipv4.ip_local_port_range = 16384 65535

# Enable a fix for RFC1337 - time-wait assassination hazards in TCP
net.ipv4.tcp_rfc1337 = 1

# Do not auto-configure IPv6
net.ipv6.conf.all.autoconf=0
net.ipv6.conf.all.accept_ra=0
net.ipv6.conf.default.autoconf=0
net.ipv6.conf.default.accept_ra=0
net.ipv6.conf.eth0.autoconf=0
net.ipv6.conf.eth0.accept_ra=0



###
### TUNING NETWORK PERFORMANCE ###
###

# Use BBR TCP congestion control and set tcp_notsent_lowat to 16384 to ensure HTTP/2 prioritization works optimally
# Do a 'modprobe tcp_bbr' first (kernel > 4.9)
# Fall-back to htcp if bbr is unavailable (older kernels)
net.ipv4.tcp_congestion_control = htcp
net.ipv4.tcp_congestion_control = bbr
net.ipv4.tcp_notsent_lowat = 16384
    
# For servers with tcp-heavy workloads, enable 'fq' queue management scheduler (kernel > 3.12)
net.core.default_qdisc = fq

# Turn on the tcp_window_scaling
net.ipv4.tcp_window_scaling = 1

# Increase the read-buffer space allocatable
net.ipv4.tcp_rmem = 8192 87380 16777216
net.ipv4.udp_rmem_min = 16384
net.core.rmem_default = 262144
net.core.rmem_max = 16777216

# Increase the write-buffer-space allocatable
net.ipv4.tcp_wmem = 8192 65536 16777216
net.ipv4.udp_wmem_min = 16384
net.core.wmem_default = 262144
net.core.wmem_max = 16777216

# Increase number of incoming connections
net.core.somaxconn = 32768

# Increase number of incoming connections backlog
net.core.netdev_max_backlog = 16384
net.core.dev_weight = 64

# Increase the maximum amount of option memory buffers
net.core.optmem_max = 65535

# Increase the tcp-time-wait buckets pool size to prevent simple DOS attacks
net.ipv4.tcp_max_tw_buckets = 1440000

# try to reuse time-wait connections, but don't recycle them (recycle can break clients behind NAT)
net.ipv4.tcp_tw_recycle = 0
net.ipv4.tcp_tw_reuse = 1

# Limit number of orphans, each orphan can eat up to 16M (max wmem) of unswappable memory
net.ipv4.tcp_max_orphans = 16384
net.ipv4.tcp_orphan_retries = 0

# Limit the maximum memory used to reassemble IP fragments (CVE-2018-5391)
net.ipv4.ipfrag_low_thresh = 196608
net.ipv6.ip6frag_low_thresh = 196608
net.ipv4.ipfrag_high_thresh = 262144
net.ipv6.ip6frag_high_thresh = 262144


# don't cache ssthresh from previous connection
net.ipv4.tcp_no_metrics_save = 1
net.ipv4.tcp_moderate_rcvbuf = 1

# Increase size of RPC datagram queue length
net.unix.max_dgram_qlen = 50

# Don't allow the arp table to become bigger than this
net.ipv4.neigh.default.gc_thresh3 = 2048

# Tell the gc when to become aggressive with arp table cleaning.
# Adjust this based on size of the LAN. 1024 is suitable for most /24 networks
net.ipv4.neigh.default.gc_thresh2 = 1024

# Adjust where the gc will leave arp table alone - set to 32.
net.ipv4.neigh.default.gc_thresh1 = 32

# Adjust to arp table gc to clean-up more often
net.ipv4.neigh.default.gc_interval = 30

# Increase TCP queue length
net.ipv4.neigh.default.proxy_qlen = 96
net.ipv4.neigh.default.unres_qlen = 6

# Enable Explicit Congestion Notification (RFC 3168), disable it if it doesn't work for you
net.ipv4.tcp_ecn = 1
net.ipv4.tcp_reordering = 3

# How many times to retry killing an alive TCP connection
net.ipv4.tcp_retries2 = 15
net.ipv4.tcp_retries1 = 3

# Avoid falling back to slow start after a connection goes idle
# keeps our cwnd large with the keep alive connections (kernel > 3.6)
net.ipv4.tcp_slow_start_after_idle = 0

# Allow the TCP fastopen flag to be used, beware some firewalls do not like TFO! (kernel > 3.7)
net.ipv4.tcp_fastopen = 3

# This will enusre that immediatly subsequent connections use the new values
net.ipv4.route.flush = 1
net.ipv6.route.flush = 1



###
### Comments/suggestions/additions are welcome!
###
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
Priority: 1024 
Auth-Type: Primary Auth:
    requisite             pam_faillock.so preauth
EOL

sudo pam-auth-update

########################## CIS 5.3 #############################
log_message "CIS 5.3 Processing"

for user in $(awk -F: '($3 >= 1000 || $3 == 0) { print $1}' /etc/passwd); do
  sudo chage --maxdays 15 --mindays 7 --warndays 7 --inactive 30 "$user"
done

cut -d: -f1 /etc/shadow | while read -r user; do
  sudo chage --lastday "$(date +%s)" "$user"
  sudo chage --maxdays 15 --mindays 7 --warndays 7 --inactive 30 "$user"
  log_message "Max and Min age changed for $user"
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

##############################3 Auditd ##############################3
log_message "Ensuring auditd package is installed..."
sudo apt-get install -y auditd audispd-plugins

log_message "Enabling and starting auditd service..."
sudo systemctl enable auditd
sudo systemctl start auditd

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

