#!/bin/bash


set -uo pipefail

touch script_log.txt
touch script_warning.txt

log_message() { echo "$1" >> "script_log.txt"; }
log_warning() { echo "$1" >> "script_warning.txt"; }

################# Updates ############################
sudo apt update -y && sudo apt upgrade -y && sudo apt dist-upgrade -y && sudo apt full-upgrade -y | sudo tee -a script_log.txt
log_message "APT Updated"

################## CIS 1.1.1: unused filesystem kernel modules #########################
KERNEL_FS_MODULES=(cramfs freevxfs hfs hfsplus overlay squashfs udf usb-storage)
log_message "CIS 1.1.1 Processing"
for MOD in "${KERNEL_FS_MODULES[@]}"; do
    echo "install $MOD /bin/true" | sudo tee "/etc/modprobe.d/cis-$MOD.conf" >/dev/null
    sudo modprobe -r "$MOD" 2>/dev/null || true
done

############## CIS 1.1.2: partition mount options ###########################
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

################# CIS 1.2.1: repo signature verification #######################
log_message "CIS 1.2.1 Processing"
UNSIGNED=$(grep -r 'deb ' /etc/apt/sources.list /etc/apt/sources.list.d/ 2>/dev/null | grep -v 'signed-by' || true)
if [ -n "$UNSIGNED" ]; then
    log_warning "Unsigned repo entries found under /etc/apt -- review manually"
fi
sudo tee /etc/apt/apt.conf.d/99cis-verify-signatures >/dev/null <<EOF
APT::Get::AllowUnauthenticated "false";
EOF

##################  CIS 1.4.1/1.4.2: bootloader password (manual) ###################
log_message "CIS 1.4.1 & 1.4.2: bootloader password requires a real, chosen password."
log_warning "GRUB password not set -- this can't be safely automated with a script-embedded default (that defeats the point). To set one:"
log_warning "  1) sudo grub-mkpasswd-pbkdf2   (note the generated hash)"
log_warning "  2) add to /etc/grub.d/40_custom: set superusers=\"root\" / password_pbkdf2 root <hash>"
log_warning "  3) sudo update-grub"
if [ -f /boot/grub/grub.cfg ]; then
    sudo chown root:root /boot/grub/grub.cfg
    sudo chmod 600 /boot/grub/grub.cfg
    sudo chmod -R go-rwx /etc/grub.d/ 2>/dev/null
fi

##################### CIS 1.5: kernel/core-dump sysctl ########################
log_message "CIS 1.5 Processing"
sudo tee /etc/sysctl.d/99-cis-hardening.conf >/dev/null <<EOF
kernel.randomize_va_space=2
kernel.core_pattern=|/bin/false
fs.suid_dumpable=0
kernel.yama.ptrace_scope=2
EOF
sudo sysctl --system >/dev/null 2>&1
echo "* hard core 0" | sudo tee -a /etc/security/limits.conf >/dev/null
log_message "Disabling Apport (automatic error reporting)..."
sudo systemctl disable apport.service 2>/dev/null || true
sudo systemctl mask apport.service 2>/dev/null || true
log_message "Ensuring prelink is not installed..."
sudo apt-get purge -y prelink 2>/dev/null || true

####################### CIS 1.6: legal banners #####################
log_message "CIS 1.6 Processing"
LEGAL_BANNER="Authorized uses only. All activity may be monitored and reported."
for FILE in /etc/motd /etc/issue /etc/issue.net; do
    echo "$LEGAL_BANNER" | sudo tee "$FILE" >/dev/null
    sudo chown root:root "$FILE"
    sudo chmod 644 "$FILE"
done

####################### CIS 2.1: unnecessary services #######################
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
            sudo apt-get purge -y "$SVC"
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
                sudo apt-get purge -y "$SVC"
                log_message "$SVC package removed."
            fi
        fi
    fi
done

######################### CIS 2.1.2: mail relay to local-only #############################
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

###################### CIS 2.2: unneeded client packages ################################
CLIENT_PKGS=(nis rsh-client talk telnet ldap-utils)
for PKG in "${CLIENT_PKGS[@]}"; do
    if dpkg -l 2>/dev/null | grep -qw "$PKG"; then
        log_message "Purging $PKG client package..."
        sudo apt-get purge -y "$PKG"
    fi
done

####################### CIS 2.4: cron permissions ################################
log_message "CIS 2.4 Processing"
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

###################### CIS 3.1: ipv6/bluetooth ##############################
log_message "CIS 3.1 Processing"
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

########################## CIS 3.2: unused network protocol modules #######################
log_message "CIS 3.2 Processing"
NET_MODULES=(dccp tipc rds sctp)
for MOD in "${NET_MODULES[@]}"; do
    echo "install $MOD /bin/true" | sudo tee "/etc/modprobe.d/cis-net-$MOD.conf" >/dev/null
    sudo modprobe -r "$MOD" 2>/dev/null || true
done

######################### CIS 3.3: network sysctl hardening #############################

log_message "CIS 3.3 Processing"

wget -qO- https://raw.githubusercontent.com/klaver/sysctl/refs/heads/master/sysctl.conf | sudo tee /etc/sysctl.conf >/dev/null

sudo sysctl --system >/dev/null 2>&1

########################## CIS 4.1: firewall #############################
log_message "CIS 4.1 Processing"
sudo apt-get install -y ufw

sudo ufw --force enable
sudo ufw default deny incoming
sudo ufw default allow outgoing
sudo ufw allow 22

sudo ufw deny 23    # telnet
sudo ufw deny 445   # smb over IP without netbios -- samba.sh explicitly allows what it needs
sudo ufw deny 139   # netbios

sudo touch /var/log/ufw.log
sudo chown root:root /var/log/ufw.log
sudo chmod 600 /var/log/ufw.log

########################## CIS 5.1: sudo hardening #######################
log_message "CIS 5.1 Processing"
dpkg -l 2>/dev/null | grep -qw sudo || { sudo apt-get update && sudo apt-get install -y sudo; }

# FIX: the original edited /etc/sudoers directly with sed/tee with no
# syntax validation. A malformed /etc/sudoers can break sudo for EVERYONE
# on the box, including you -- and if sudo itself is broken, you can't sudo
# to fix it. Always back up and validate with visudo -c before trusting the
# result; roll back automatically if validation fails.
sudo cp /etc/sudoers "/etc/sudoers.bak.$(date +%F_%T)"

if ! grep -q "^Defaults\s\+use_pty" /etc/sudoers; then
    echo "Defaults use_pty" | sudo tee -a /etc/sudoers >/dev/null
fi
if ! grep -q "^Defaults\s\+logfile=" /etc/sudoers; then
    echo "Defaults logfile=\"/var/log/sudo.log\"" | sudo tee -a /etc/sudoers >/dev/null
fi
sudo touch /var/log/sudo.log
sudo chown root:root /var/log/sudo.log
sudo chmod 600 /var/log/sudo.log

for file in /etc/sudoers /etc/sudoers.d/*; do
    [ -f "$file" ] || continue
    if sudo grep -q "!authenticate" "$file" 2>/dev/null; then
        log_warning "Removing !authenticate from $file"
        sudo sed -i '/!authenticate/d' "$file"
    fi
    if sudo grep -q "NOPASSWD" "$file" 2>/dev/null; then
        log_warning "Removing NOPASSWD from $file"
        sudo sed -i '/NOPASSWD/d' "$file"
    fi
done

sudo sed -i '/timestamp_timeout/d' /etc/sudoers
if ! grep -q "^Defaults\s\+timestamp_timeout=" /etc/sudoers; then
    echo "Defaults timestamp_timeout=5" | sudo tee -a /etc/sudoers >/dev/null
fi

if sudo visudo -c >/dev/null 2>&1; then
    log_message "sudoers syntax OK after edits."
else
    log_warning "sudoers file is BROKEN after edits -- restoring backup immediately."
    sudo cp "$(ls -t /etc/sudoers.bak.* | head -1)" /etc/sudoers
fi

######################### CIS 5.2: PAM password quality ########################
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
password [success=1 default=ignore] pam_unix.so sha512 remember=3 obscure try_first_pass shadow yescrypt use_authtok
password required            pam_permit.so
password requisite           pam_deny.so
EOL

sudo tee /usr/share/pam-configs/faillock_notify <<EOL
# /usr/share/pam-configs/my_faillock_notify
Name: Notify of failed login attempts
Default: no
Priority: 1024
Auth-Type: Primary
Auth:
    requisite   pam_faillock.so preauth
EOL

sudo tee /usr/share/pam-configs/my_faillock <<EOL
# /usr/share/pam-configs/my_faillock
Name: Enforce failed login attempt counter
Default: no
Priority: 0
Auth-Type: Primary
Auth:
    [default=die]   pam_faillock.so authfail
    sufficient  pam_faillock.so authsucc
EOL

sudo tee /usr/share/pam-configs/faillock_reset << EOL
# /usr/share/pam-configs/faillock_reset
Name: Reset faillock counter on success
Default: no
Priority: 10
Auth-Type: Primary
Auth:
    sufficient   pam_faillock.so authsucc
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

sudo pam-auth-update --enable faillock 2>/dev/null || true

########################## CIS 5.3: password aging #############################
log_message "CIS 5.3 Processing"


for user in $(awk -F: '($3 >= 1000 || $3 == 0) { print $1}' /etc/passwd); do
    sudo chage --maxdays 15 --mindays 7 --warndays 7 --inactive 30 "$user" 2>/dev/null
    log_message "Password aging policy applied to $user"
done

ROOT_UIDS=$(awk -F: '($3 == 0) { print $1 }' /etc/passwd)
[ "$ROOT_UIDS" = "root" ] || log_warning "WARNING: more than one UID 0 account found: $ROOT_UIDS"

ROOT_GIDS=$(awk -F: '($3 == 0) { print $1 }' /etc/group)
[ "$ROOT_GIDS" = "root" ] || log_warning "WARNING: more than one GID 0 group found: $ROOT_GIDS"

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

echo "TMOUT=900" | sudo tee -a /etc/profile >/dev/null
echo "readonly TMOUT" | sudo tee -a /etc/profile >/dev/null
echo "umask 027" | sudo tee -a /etc/profile >/dev/null

sudo passwd -l root
log_message "Root account password login locked (sudo-based access is unaffected)."

############################ CIS 6.1: journald / log permissions ###############################
log_message "CIS 6.1 Processing"
sudo systemctl enable systemd-journald
sudo systemctl start systemd-journald

sudo sed -i '/^SystemMaxUse/d;/^SystemKeepFree/d;/^MaxRetentionSec/d;/^Compress/d;/^Storage/d;/^ForwardToSyslog/d' /etc/systemd/journald.conf
{
    echo "SystemMaxUse=500M"
    echo "SystemKeepFree=100M"
    echo "MaxRetentionSec=1month"
    echo "Compress=yes"
    echo "Storage=persistent"
    echo "ForwardToSyslog=no"
} | sudo tee -a /etc/systemd/journald.conf >/dev/null
sudo systemctl restart systemd-journald

# FIX: original also installed+enabled systemd-journal-upload with no
# actual remote log-server URL configured anywhere -- with no target, that
# service just fails/restart-loops forever, generating noise for nothing.
# Only set this up if you actually have a central log collector; left as a
# manual note instead of auto-enabling something non-functional.
log_message "Skipping systemd-journal-upload -- only enable this if you have an actual remote log server configured (set URL= in /etc/systemd/journal-upload.conf first)."

sudo find /var/log -type f -exec chmod 600 {} \; 2>/dev/null
sudo find /var/log -type d -exec chmod 700 {} \; 2>/dev/null
sudo chown -R root:root /var/log

########################### CIS 6.3: file integrity monitoring ################################
log_message "CIS 6.3 Processing"
sudo apt-get install -y aide aide-common
log_message "Initializing AIDE database (this can take a few minutes)..."
sudo aideinit 2>/dev/null || sudo aide --init
[ -f /var/lib/aide/aide.db.new ] && sudo mv /var/lib/aide/aide.db.new /var/lib/aide/aide.db 2>/dev/null

sudo tee /etc/cron.daily/aide_check >/dev/null <<'EOF'
#!/bin/bash
/usr/bin/aide.wrapper --check 2>&1 | logger -t aide-check
EOF
sudo chmod 700 /etc/cron.daily/aide_check

sudo touch /etc/audit/audit_tool_hashes.sha256
for tool in /usr/sbin/auditctl /usr/sbin/auditd /usr/bin/aide /usr/sbin/ausearch /usr/sbin/aureport; do
    [ -x "$tool" ] && sha256sum "$tool" | sudo tee -a /etc/audit/audit_tool_hashes.sha256 >/dev/null
done
sudo chmod 600 /etc/audit/audit_tool_hashes.sha256
sudo chown root:root /etc/audit/audit_tool_hashes.sha256

####################### CIS 7.1: file ownership/permissions ########################
log_message "7.1.1: Securing sensitive system files..."
sudo chmod 644 /etc/passwd /etc/group /etc/shells
sudo chmod 600 /etc/shadow /etc/gshadow /etc/security/opasswd 2>/dev/null
sudo chown root:root /etc/passwd /etc/group /etc/shadow /etc/gshadow /etc/shells 2>/dev/null

# FIX: `find ... -exec log_message {} \;` cannot work -- log_message is a
# shell FUNCTION, and `find -exec` executes external binaries via exec(),
# it has no way to call a bash function. Every single match in the
# original would fail with "log_message: No such file or directory",
# spamming stderr without ever actually logging anything. Using a proper
# while-read loop instead so the function calls actually work, and logging
# a summary count so script_log.txt doesn't balloon to thousands of lines.
log_message "7.1.2: Removing world-writable bit from files/dirs (excluding intentional ones)..."
WW_COUNT=0
# FIX: the original's find had NO exclusions, so it would also strip the
# world-writable bit from /tmp, /var/tmp, and /dev/shm -- which are
# SUPPOSED to be world-writable (mode 1777, protected by the sticky bit,
# not the write bit). Stripping write access from /tmp breaks any
# application that needs to create temp files there, which is most of
# them. Excluding the intentionally-world-writable directories.
while IFS= read -r f; do
    sudo chmod o-w "$f"
    WW_COUNT=$((WW_COUNT + 1))
done < <(find / -xdev -type f -perm -0002 \
            -not -path "/tmp/*" -not -path "/var/tmp/*" -not -path "/dev/shm/*" \
            2>/dev/null)
log_message "Removed world-writable bit from $WW_COUNT file(s) (excluding /tmp, /var/tmp, /dev/shm)."

log_message "7.1.3: Checking for files/directories without a valid owner/group..."
NOOWNER_COUNT=0
while IFS= read -r f; do
    sudo chown root:root "$f" 2>/dev/null
    NOOWNER_COUNT=$((NOOWNER_COUNT + 1))
done < <(find / -xdev \( -nouser -o -nogroup \) -print 2>/dev/null)
log_message "Fixed owner/group on $NOOWNER_COUNT file(s) with no valid owner."

log_message "7.1.4: Reviewing SUID/SGID files (informational -- review before removing any bits)..."
find / -xdev -type f \( -perm -4000 -o -perm -2000 \) -print 2>/dev/null | while IFS= read -r f; do
    log_warning "SUID/SGID file present: $f"
done

##########################  CIS 7.2: account integrity checks ##########################
log_message "7.2.1: Checking for accounts without shadowed passwords..."
awk -F: '($2 != "x") {print $1}' /etc/passwd | while read -r user; do
    log_warning "User $user does not use shadowed password"
done

log_message "7.2.2: Checking for empty password fields in /etc/shadow..."
sudo awk -F: '($2 == "" ) {print $1}' /etc/shadow | while read -r user; do
    log_warning "User $user has an empty password field in /etc/shadow"
done

log_message "7.2.4: Checking that the shadow group is empty..."
if [ -n "$(awk -F: '/^shadow:/ {print $4}' /etc/group)" ]; then
    log_warning "Shadow group is not empty"
fi

log_message "7.2.5: Checking for duplicate UID/GID/usernames/groupnames..."
awk -F: '{print $3}' /etc/passwd | sort | uniq -d | while read -r uid; do log_warning "Duplicate UID: $uid"; done
awk -F: '{print $3}' /etc/group  | sort | uniq -d | while read -r gid; do log_warning "Duplicate GID: $gid"; done

log_message "7.2.6: Checking interactive user home directories..."
awk -F: '($3 >= 1000 && $7 !~ /(nologin|false)/) {print $6}' /etc/passwd | while read -r home; do
    if [ ! -d "$home" ]; then
        log_warning "Home directory $home does not exist"
    else
        sudo chmod 750 "$home"
    fi
done

############################# Permission touch-ups ###############################
log_message "Final permission pass"
# FIX: this whole block ran with NO sudo in the original -- if the script
# isn't already running as root, every one of these silently fails with
# "Operation not permitted" while looking like it succeeded (no set -e to
# catch it). Added sudo consistently.
sudo chmod go-wx /etc/crontab
sudo chmod -R go-rwx /etc/security
sudo chmod go-rwx /etc/sysctl.conf 2>/dev/null
sudo chmod go-rwx /etc/hosts.allow 2>/dev/null
sudo chmod go-rwx /etc/hosts.deny 2>/dev/null
sudo chmod go-w /etc/issue
sudo chmod 700 /etc/apt/trusted.gpg.d 2>/dev/null
sudo chmod 644 /etc/resolv.conf 2>/dev/null
sudo chmod 644 /etc/hosts
sudo chmod 644 /etc/host.conf 2>/dev/null

##############################  Auditd ##############################
log_message "Ensuring auditd package is installed..."
sudo apt-get install -y auditd audispd-plugins

sudo systemctl enable auditd
sudo systemctl start auditd

sudo sed -i '/^max_log_file /d;/^max_log_file_action /d;/^space_left_action /d;/^admin_space_left_action /d;/^action_mail_acct /d' /etc/audit/auditd.conf
{
    echo "max_log_file = 50"
    echo "max_log_file_action = HALT"
    echo "space_left_action = email"
    echo "admin_space_left_action = halt"
    echo "action_mail_acct = root"
} | sudo tee -a /etc/audit/auditd.conf >/dev/null

sudo find /var/log/audit -type f -exec chmod 600 {} \; 2>/dev/null
sudo find /var/log/audit -type d -exec chmod 700 {} \; 2>/dev/null
sudo chown -R root:root /var/log/audit 2>/dev/null

echo "Done. Warnings needing manual review are in script_warning.txt, log in script_log.txt."
