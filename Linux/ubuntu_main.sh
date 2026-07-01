#!/bin/bash

set -uo pipefail

script_log="script_log"
touch "${script_log}.txt"
log_message() { printf "%s\n" "$1" >> "${script_log}.txt"; }

configure_unattended_upgrades() {
    sudo apt-get install -y unattended-upgrades
    sudo dpkg-reconfigure --priority=low unattended-upgrades
}

check_apt_directory() {
    printf "Checking for suspicious files in /etc/apt...\n"
    if [[ -d /etc/apt ]]; then
        for file in /etc/apt/*; do
            fname="$(basename "$file")"
            if [[ "$fname" != "sources.list" && "$fname" != "trusted.gpg" && "$fname" != "trusted.gpg.d" ]]; then
                log_message "File present in /etc/apt: $fname (review if unexpected)"
            fi
        done
    fi
}

configure_sysctl_conf() {
    printf "Configuring sysctl hardening...\n"
    wget -qO- https://raw.githubusercontent.com/klaver/sysctl/refs/heads/master/sysctl.conf | sudo tee /etc/sysctl.conf >/dev/null
    sudo sysctl --system >/dev/null 2>&1
    log_message "Configured CIS sysctl hardening."
}

audit_tmp_dirs() {
    for dir in /tmp /var/tmp; do
        if [[ -d "$dir" ]]; then
            owner=$(stat -c "%U" "$dir"); group=$(stat -c "%G" "$dir"); perms=$(stat -c "%a" "$dir")
            [[ "$owner" == "root" && "$group" == "root" ]] || { printf "Fixing ownership: %s\n" "$dir"; sudo chown root:root "$dir"; }
            [[ "$perms" == "1777" ]] || { printf "Setting permissions 1777 on %s\n" "$dir"; sudo chmod 1777 "$dir"; }
        fi
    done
}

remove_special_bits_from_world_writable() {
    printf "Checking world-writable files with SUID/SGID bits...\n"
    find / -xdev -type f -perm -0002 \( -perm -4000 -o -perm -2000 \) -print 2>/dev/null | while IFS= read -r file; do
        printf "Removing SUID/SGID from %s\n" "$file"
        sudo chmod u-s,g-s "$file"
    done
}

list_suid_files()          { printf "SUID files:\n";  find / -xdev -type f -perm -4000 -print 2>/dev/null; }
list_sgid_files()          { printf "SGID files:\n";  find / -xdev -type f -perm -2000 -print 2>/dev/null; }
list_world_writable_files(){ printf "World-writable files:\n"; find / -xdev -type f -perm -0002 -print 2>/dev/null; }

configure_resolv_conf() {
    printf "Configuring /etc/resolv.conf...\n"
    sudo tee /etc/resolv.conf >/dev/null <<EOF
nameserver 1.1.1.1
nameserver 8.8.8.8
options timeout:2 attempts:3 rotate
EOF
    sudo chown root:root /etc/resolv.conf
    sudo chmod 644 /etc/resolv.conf
}

configure_hosts_files() {
    printf "Configuring /etc/hosts, /etc/host.conf, /etc/hosts.deny...\n"
    sudo tee /etc/hosts >/dev/null <<EOF
127.0.0.1   localhost
127.0.1.1   $(hostname)
::1         localhost ip6-localhost ip6-loopback
ff02::1     ip6-allnodes
ff02::2     ip6-allrouters
EOF
    sudo chown root:root /etc/hosts; sudo chmod 644 /etc/hosts

    sudo tee /etc/host.conf >/dev/null <<EOF
order hosts,bind
multi on
EOF
    sudo chown root:root /etc/host.conf; sudo chmod 644 /etc/host.conf

    sudo tee /etc/hosts.deny >/dev/null <<EOF
ALL: ALL
EOF
    sudo chown root:root /etc/hosts.deny; sudo chmod 644 /etc/hosts.deny
}

configure_ufw_sysctl_conf() {

    
    sudo tee /etc/ufw/sysctl.conf >/dev/null <<EOF
net/ipv4/ip_forward=0
net/ipv4/conf/all/send_redirects=0
net/ipv4/conf/default/send_redirects=0
net/ipv4/conf/all/accept_source_route=0
net/ipv4/conf/default/accept_source_route=0
net/ipv4/conf/all/accept_redirects=0
net/ipv4/conf/default/accept_redirects=0
net/ipv4/conf/all/secure_redirects=0
net/ipv4/conf/default/secure_redirects=0
net/ipv4/conf/all/log_martians=1
net/ipv4/conf/default/log_martians=1
net/ipv4/icmp_echo_ignore_broadcasts=1
net/ipv4/icmp_ignore_bogus_error_responses=1
net/ipv4/conf/all/rp_filter=1
net/ipv4/conf/default/rp_filter=1
net/ipv4/tcp_syncookies=1
EOF
    sudo chown root:root /etc/ufw/sysctl.conf
    sudo chmod 644 /etc/ufw/sysctl.conf
}

check_ifconfig() {
    if ! command -v ifconfig >/dev/null 2>&1; then
        sudo apt-get install -y net-tools
    fi
}



update_system() { sudo apt-get update && sudo apt-get upgrade -y; }

configure_firewall() {
    sudo apt-get install -y ufw
    sudo ufw default deny incoming
    sudo ufw default allow outgoing
    sudo ufw allow ssh

    sudo ufw --force enable
    sudo ufw logging on
}

configure_pam() {
    sudo tee /etc/pam.d/common-auth >/dev/null <<'EOL'
auth    requisite                       pam_faillock.so audit deny=5 unlock_time=900 even_deny_root_account
auth    [success=1 default=ignore]      pam_unix.so
auth    requisite                       pam_deny.so
auth    required                        pam_permit.so
auth    optional                        pam_cap.so
EOL

    sudo tee /etc/pam.d/common-password >/dev/null <<'EOL'
password    requisite            pam_pwquality.so retry=4 minlen=14 difok=4 dcredit=-1 ucredit=-1 lcredit=-1 ocredit=-1 minclass=3 maxrepeat=2 maxsequence=3 gecoscheck enforce_for_root dictcheck=1
password    [success=1 default=ignore]  pam_unix.so obscure use_authtok try_first_pass sha512 remember=7 shadow
password    required            pam_permit.so
password    requisite            pam_deny.so
password    requisite            pam_pwhistory.so remember=7 enforce_for_root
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
    sudo apt-get install -y libpam-pwquality
    sudo pam-auth-update --enable faillock 2>/dev/null || true
}

configure_login_defs() {
    sudo tee /etc/login.defs >/dev/null <<EOL
PASS_MAX_DAYS   15
PASS_MIN_DAYS   7
PASS_MIN_LEN    12
PASS_WARN_AGE   7
UID_MIN         1000
UID_MAX         60000
GID_MIN         1000
GID_MAX         60000
UMASK           027
ENCRYPT_METHOD  SHA512
EOL
}


purge_malware() {
    local malware_list=(
        mirai gafgyt kaiten tsunami bashlite qbot mozi
        kinsing xmrig cryptonight minerd
        xorddos perfctl slubstick lightaidra newaidra aisleriot-backdoor
        icefire lockbit ransomexx gonnacry goldeneye hasher
        hummingbad icedid trickbot emotet
        pvpgn unworkable adfind advancedipscanner advancedrun anydesk
        asyncrat coldroot hoaxshell metasploit-payload
        backproxy badbunny boldmove brundle caveat cephei
        devnull effusion energymech ettercap-rootkit
        handofthief hotrat icecast-backdoor iodine_client
        kork lacrimae linuxdarlloz linuxencoder linuxlupper
        linuxmillen linuxremaiten linuxlion lilocked logkeys
        luabot mallox manaplus masscan-rootkit mayhem medusa-rootkit
        p0f-rootkit pchunter psexec-trojan pyxie ramen
        rexob rike rst samba-backdoor slapper snakso staog
        syslogk tycoon vermilionstrike waterfall winter winux
        witvirus xorddos zariche zeitgeist-rootkit zipworm sucrack
    )
    for malware in "${malware_list[@]}"; do
        if dpkg -l 2>/dev/null | grep -qw "$malware"; then
            printf "Purging suspicious package: %s\n" "$malware"
            sudo apt-get purge --autoremove -y "$malware" || true
        fi
    done
    log_message "Malware purge complete. This list is intentionally conservative -- also manually review 'dpkg -l' and running processes ('ps aux', 'ss -tulpn') for anything unexpected, since no static package list can catch a custom or renamed binary dropped outside apt."
}

delete_troll_apps() {
    local troll_apps=(sl oneko cowsay fortune toilet cmatrix nyancat xeyes bb fortune-mod)
    for app in "${troll_apps[@]}"; do
        if dpkg -l 2>/dev/null | grep -qw "$app"; then
            printf "Removing %s...\n" "$app"
            sudo apt-get purge --autoremove -y "$app" || true
        fi
    done
}

fix_gpg_permissions() { sudo chmod 700 /etc/apt/trusted.gpg.d 2>/dev/null; }

set_file_permissions() {
    printf "Setting file permissions per CIS Benchmark...\n"
    sudo chmod -R go-rwx /etc/cron.d /etc/cron.daily /etc/cron.hourly /etc/cron.monthly /etc/cron.weekly 2>/dev/null
    sudo chmod go-wx /etc/crontab
    sudo chmod go-rwx /etc/ssh/ssh_config 2>/dev/null
    sudo chmod go-rwx /etc/ssh/sshd_config 2>/dev/null
    sudo chmod go-rwx /etc/gshadow- /etc/shadow- /etc/group- /etc/passwd- 2>/dev/null
    sudo chmod -R go-rwx /etc/security
    sudo chmod go-rwx /etc/sysctl.conf 2>/dev/null
    sudo chmod go-rwx /etc/hosts.allow /etc/hosts.deny 2>/dev/null
    sudo chmod go-w /etc/issue
}

check_insmod_in_startup() {
    printf "Checking for insmod entries in startup scripts...\n"
    grep -r "insmod" /etc/init.d /etc/rc.local /etc/profile /etc/bash.bashrc 2>/dev/null >> "${script_log}.txt" || true
}

configure_ipv4() {
    printf "Confirming IPv4 hardening (set via /etc/sysctl.d/99-cis-ubuntu.conf, applying live too)...\n"
    sudo sysctl -w net.ipv4.ip_forward=0 >/dev/null
    sudo sysctl -w net.ipv4.conf.all.send_redirects=0 >/dev/null
    sudo sysctl -w net.ipv4.conf.all.accept_source_route=0 >/dev/null
    sudo sysctl -w net.ipv4.conf.all.accept_redirects=0 >/dev/null
    sudo sysctl -w net.ipv4.conf.all.log_martians=1 >/dev/null
    sudo sysctl -w net.ipv4.conf.all.rp_filter=1 >/dev/null
    sudo sysctl -w net.ipv4.tcp_syncookies=1 >/dev/null
}

configure_ipv6() {
    sudo sysctl -w net.ipv6.conf.all.accept_ra=0 >/dev/null
    sudo sysctl -w net.ipv6.conf.all.accept_redirects=0 >/dev/null
}


configure_bootloader_password() {
    printf "Setting a GRUB bootloader password...\n"
    echo "This will prompt you to enter a password twice."
    local HASH
    HASH=$(grub-mkpasswd-pbkdf2 | grep -o 'grub\.pbkdf2\.sha512\.[^ ]*')
    if [ -z "$HASH" ]; then
        log_message "GRUB password entry was cancelled or failed -- bootloader password NOT set."
        return
    fi
    sudo tee -a /etc/grub.d/40_custom >/dev/null <<EOF

set superusers="root"
password_pbkdf2 root ${HASH}
EOF
    sudo update-grub
    log_message "GRUB bootloader password set. IMPORTANT: you'll need username 'root' and this password at the GRUB menu to edit boot entries."
}

configure_ptrace_scope() {
    echo "kernel.yama.ptrace_scope = 2" | sudo tee /etc/sysctl.d/10-ptrace.conf >/dev/null
    sudo sysctl -p /etc/sysctl.d/10-ptrace.conf >/dev/null 2>&1
}

restrict_core_dumps() {
    grep -q "hard core 0" /etc/security/limits.conf || echo "* hard core 0" | sudo tee -a /etc/security/limits.conf >/dev/null
    grep -q "^fs.suid_dumpable" /etc/sysctl.d/99-cis-ubuntu.conf 2>/dev/null || echo "fs.suid_dumpable = 0" | sudo tee -a /etc/sysctl.d/99-cis-ubuntu.conf >/dev/null
    sudo sysctl --system >/dev/null 2>&1
}

configure_issue()     { echo "Authorized uses only. All activity may be monitored and reported." | sudo tee /etc/issue >/dev/null; }
configure_issue_net() { echo "Authorized uses only. All activity may be monitored and reported." | sudo tee /etc/issue.net >/dev/null; }

ensure_time_synchronization() { sudo timedatectl set-ntp true; }

configure_systemd_timesyncd() {
    sudo apt-get install -y systemd-timesyncd
    sudo systemctl enable systemd-timesyncd
    sudo systemctl start systemd-timesyncd
}


disable_if_present() {
    local svc="$1"
    if systemctl list-unit-files 2>/dev/null | grep -q "^${svc}"; then
        sudo systemctl disable "$svc" --now 2>/dev/null
    fi
}

ensure_necessary_services() {
    for svc in avahi-daemon autofs isc-dhcp-server dnsmasq iscsid rpcbind rsync xinetd; do
        disable_if_present "$svc"
    done
}


review_client_services() {
    if systemctl list-unit-files 2>/dev/null | grep -q "^cups"; then
        read -r -p "Disable CUPS printing service? Only if this isn't a required service (y/n): " ans
        [[ "$ans" =~ ^[Yy]$ ]] && sudo systemctl disable cups --now
    fi
}

main() {
    update_system
    configure_firewall
    configure_pam
    configure_login_defs
    configure_unattended_upgrades
    ensure_necessary_services
    fix_gpg_permissions
    set_file_permissions
    check_apt_directory
    configure_sysctl_conf
    configure_ipv4
    configure_ipv6
    configure_bootloader_password
    configure_ptrace_scope
    restrict_core_dumps
    configure_issue
    configure_issue_net
    review_client_services
    ensure_time_synchronization
    configure_systemd_timesyncd
    disable_if_present nfs-client
    disable_if_present nfs-kernel-server
    configure_resolv_conf
    configure_hosts_files
    configure_ufw_sysctl_conf
    check_ifconfig
    audit_tmp_dirs
    remove_special_bits_from_world_writable
    list_suid_files
    list_sgid_files
    list_world_writable_files
    purge_malware
    delete_troll_apps
    check_insmod_in_startup
    echo "Done. See ${script_log}.txt for details. Review anything flagged there."
}

main
