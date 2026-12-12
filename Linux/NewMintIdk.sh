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
if ! grep -q "apparmor=1" /boot/grub/grub.cfg || \
   ! grep -q "security=apparmor" /boot/grub/grub.cfg; then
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
if grep -q "^set superusers" "$GRUB_CFG" && grep -q "^password_pbkdf2" "$GRUB_CFG" ; then
  log_message "GRUB configured"
else
  GRUB_USER="grubadmin"
  read -s -p "Enter new GRUB password for $GRUB_USER: " GRUB_PASSWD
  echo ""

  HASH=$(printf "%s\n%s\n" "$GRUB_PASSWD" "$GRUB_PASSWD" | \
    grub-mkpasswd-pbkdf2 --iteration-count=600000 --salt=64 | \
    awk '/grub.pbkdf2/ {print $NF}')
    
  if [[ -z "$HASH" ]]; then
        log_warning "GRUB password hash generation failed"
        exit 1   
  fi

  sudo tee -a /etc/grub.d/40_custom >/dev/null <<EOF
set superusers="$GRUB_USER"
password_pbkdf2 $GRUB_USER $HASH
EOF
  chmod 755 /etc/grub.d/40_custom
fi
update-grub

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



#4.1
#basically firewall
log_message "CIS 4.1 Processing"
sudo apt-get install -y ufw

sudo ufw default deny incoming
sudo ufw default deny routed
sudo ufw default allow outgoing

sudo ufw deny 23    # telnet
sudo ufw deny 139   # netbios

sudo ufw --force enable
ufw logging on

sudo touch /var/log/ufw.log
sudo chown root:root /var/log/ufw.log
sudo chmod 600 /var/log/ufw.log

#5.1
log_message "CIS 5.1"
sudo apt install -y sudo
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
    echo "Defaults timestamp_timeout=15" | sudo tee -a /etc/sudoers >/dev/null
fi

if sudo visudo -c >/dev/null 2>&1; then
    log_message "sudoers syntax OK after edits."
else
    log_warning "sudoers file is BROKEN after edits -- restoring backup immediately."
    sudo cp "$(ls -t /etc/sudoers.bak.* | head -1)" /etc/sudoers
fi

#5.2 aka PAM
log_message "CIS 5.2"
sudo apt-get install -y libpam-runtime libpam-modules libpam-pwquality

# sudo tee /etc/pam.d/common-auth >/dev/null <<EOL
# auth    requisite                       pam_faillock.so audit deny=5 unlock_time=900 even_deny_root
# auth    [success=1 default=ignore]      pam_unix.so sha512
# auth    requisite                       pam_deny.so
# auth    required                        pam_permit.so
# auth    optional                        pam_cap.so
# EOL

# sudo tee /etc/pam.d/common-password >/dev/null <<EOL
# password requisite           pam_pwquality.so retry=3 minlen=14 difok=3 dcredit=-1 ucredit=-1 lcredit=-1 ocredit=-1 minclass=3 maxrepeat=2 maxsequence=3 gecoscheck enforce_for_root
# password requisite           pam_pwhistory.so remember=24 enforce_for_root use_authtok
# password [success=1 default=ignore] pam_unix.so sha512 obscure try_first_pass use_authtok
# password required            pam_permit.so
# password requisite           pam_deny.so
# EOL

sudo tee /usr/share/pam-configs/faillock <<EOL
Name: Enable pam_faillock to deny access
Default: yes
Priority: 0
Auth-Type: Primary
Auth:
    [default=die]            pam_faillock.so authfail
EOL

sudo tee /usr/share/pam-configs/faillock_notify <<EOL
# /usr/share/pam-configs/my_faillock_notify
Name: Notify of failed login attempts
Default: yes
Priority: 1024
Auth-Type: Primary
Auth:
    requisite   pam_faillock.so preauth
Account-Type: Primary
Account:
    required        pam_faillock.so
EOL

sudo tee /usr/share/pam-configs/pwquality <<EOL
Name: Pwquality password strength checking
Default: yes
Priority: 1024
Conflicts: cracklib
Password-Type: Primary
Password:
    requisite            pam_pwquality.so retry=3
EOL

sudo tee /usr/share/pam-configs/pwhistory <<EOL
Name: Pwhistory password history checking
Default: yes
Priority: 1024
Password-Type: Primary
Password:
    requisite            pam_pwhistory.so remember=24 enforce_for_root use_authtok
EOL

sudo tee /etc/security/faillock.conf >/dev/null <<EOL
deny = 5
fail_interval = 900
unlock_time = 900
even_deny_root
root_unlock_time = 900
EOL

sudo tee /etc/security/pwquality.conf >/dev/null <<EOL
retry=3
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

pam-auth-update --enable unix
pam-auth-update --enable faillock
pam-auth-update --enable faillock_notify
pam-auth-update --enable pwquality
pam-auth-update --enable pwhistory

#5.3
log_message "CIS 5.3"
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

file="/etc/shells"
if sudo grep -q "nologin" "$file" 2>/dev/null; then
    sudo sed -i '/nologin/d' "$file"
fi

for files in /etc/bashrc /etc/profile /etc/bash.bashrc /etc/profile.d/*.sh; do
    echo "TMOUT=900" | sudo tee -a "$files" >/dev/null
    echo "readonly TMOUT" | sudo tee -a "$files" >/dev/null
    echo "export TMOUT" | sudo tee -a "$files" >/dev/null
    echo "umask 027" | sudo tee -a "$files" >/dev/null
done
