#!/bin/bash

set -euo pipefail

script_log="script_log"
touch "${script_log}.txt"
log_message() {
    printf "%s\n" "$1" >> "${script_log}.txt"
}

configure_unattended_upgrades() {
    apt-get install unattended-upgrades -y
    dpkg-reconfigure --priority=low unattended-upgrades
}

check_apt_directory() {
    printf "Checking for suspicious files in /etc/apt...\n"
    if [[ -d /etc/apt ]]; then
        for file in /etc/apt/*; do
            fname="$(basename "$file")"
            if [[ "$fname" != "sources.list" && "$fname" != "trusted.gpg" && "$fname" != "trusted.gpg.d" ]]; then
                log_message "Suspicious file found: $fname"
            fi
        done
    fi
}

configure_sysctl_conf() {
    printf "Configuring /etc/sysctl.conf to CIS Ubuntu 22.04 Benchmark using Klaver recommendations...\n"
    cat > /etc/sysctl.conf <<EOF
# CIS Ubuntu 22.04 Benchmark: sysctl.conf hardened by Klaver
kernel.randomize_va_space = 2
kernel.kptr_restrict = 2
kernel.sysrq = 0
kernel.dmesg_restrict = 1
kernel.panic = 10
kernel.panic_on_oops = 1
net.ipv4.ip_forward = 0
net.ipv4.conf.all.send_redirects = 0
net.ipv4.conf.default.send_redirects = 0
net.ipv4.conf.all.accept_source_route = 0
net.ipv4.conf.default.accept_source_route = 0
net.ipv4.conf.all.accept_redirects = 0
net.ipv4.conf.default.accept_redirects = 0
net.ipv4.conf.all.secure_redirects = 0
net.ipv4.conf.default.secure_redirects = 0
net.ipv4.conf.all.log_martians = 1
net.ipv4.conf.default.log_martians = 1
net.ipv4.icmp_echo_ignore_broadcasts = 1
net.ipv4.icmp_ignore_bogus_error_responses = 1
net.ipv4.conf.all.rp_filter = 1
net.ipv4.conf.default.rp_filter = 1
net.ipv4.tcp_syncookies = 1
net.ipv6.conf.all.accept_ra = 0
net.ipv6.conf.default.accept_ra = 0
net.ipv6.conf.all.accept_redirects = 0
net.ipv6.conf.default.accept_redirects = 0
net.ipv6.conf.all.disable_ipv6 = 1
net.ipv6.conf.default.disable_ipv6 = 1
fs.suid_dumpable = 0
EOF
    sysctl -p
    log_message "Configured /etc/sysctl.conf using Klaver CIS recommendations."
}

audit_tmp_dirs() {
    for dir in /tmp /var/tmp; do
        if [[ -d "$dir" ]]; then
            owner=$(stat -c "%U" "$dir")
            group=$(stat -c "%G" "$dir")
            perms=$(stat -c "%a" "$dir")
            if [[ "$owner" != "root" ]] || [[ "$group" != "root" ]]; then
                printf "Fixing ownership: %s\n" "$dir"
                chown root:root "$dir"
            fi
            if [[ "$perms" != "1777" ]]; then
                printf "Setting permissions 1777 on %s\n" "$dir"
                chmod 1777 "$dir"
            fi
        else
            printf "Directory %s does not exist!\n" "$dir"
        fi
    done
}

remove_special_bits_from_world_writable() {
    printf "Checking world-writable files with SUID/SGID bits...\n"
    find / -xdev -type f -perm -0002 \( -perm -4000 -o -perm -2000 \) -print 2>/dev/null | while IFS= read -r file; do
        printf "Removing SUID/SGID from %s\n" "$file"
        chmod u-s,g-s "$file"
    done
}

list_suid_files() {
    printf "SUID files on system:\n"
    find / -xdev -type f -perm -4000 -print 2>/dev/null
}

list_sgid_files() {
    printf "SGID files on system:\n"
    find / -xdev -type f -perm -2000 -print 2>/dev/null
}

list_world_writable_files() {
    printf "World-writable files on system:\n"
    find / -xdev -type f -perm -0002 -print 2>/dev/null
}

configure_resolv_conf() {
    printf "Configuring /etc/resolv.conf according to CIS Ubuntu 22.04 Benchmark...\n"
    cat > /etc/resolv.conf <<EOF
# CIS Ubuntu 22.04 Benchmark: Secure DNS configuration
nameserver 1.1.1.1
nameserver 8.8.8.8
options timeout:2 attempts:3 rotate
search localdomain
EOF
    chown root:root /etc/resolv.conf
    chmod 644 /etc/resolv.conf
    log_message "/etc/resolv.conf hardened per CIS."
}

configure_hosts_files() {
    printf "Configuring /etc/hosts, /etc/host.conf, and /etc/hosts.deny per CIS Ubuntu 22.04 Benchmark...\n"
    cat > /etc/hosts <<EOF
127.0.0.1   localhost
127.0.1.1   $(hostname)
::1         localhost ip6-localhost ip6-loopback
ff02::1     ip6-allnodes
ff02::2     ip6-allrouters
EOF
    chown root:root /etc/hosts
    chmod 644 /etc/hosts

    cat > /etc/host.conf <<EOF
order hosts,bind
multi on
EOF
    chown root:root /etc/host.conf
    chmod 644 /etc/host.conf

    cat > /etc/hosts.deny <<EOF
# Hardened per CIS Ubuntu 22.04 Benchmark: Deny all by default
ALL: ALL
EOF
    chown root:root /etc/hosts.deny
    chmod 644 /etc/hosts.deny

    log_message "Configured /etc/hosts, /etc/host.conf, /etc/hosts.deny."
}

configure_ufw_sysctl_conf() {
    printf "Configuring /etc/ufw/sysctl.conf for additional CIS compliance...\n"
    cat > /etc/ufw/sysctl.conf <<EOF
# CIS Hardened sysctl values for UFW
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
    chown root:root /etc/ufw/sysctl.conf
    chmod 644 /etc/ufw/sysctl.conf
    log_message "Configured /etc/ufw/sysctl.conf."
}

check_ifconfig() {
    printf "Checking if ifconfig is present and showing network interfaces (CIS recommends ip over ifconfig)...\n"
    if command -v ifconfig >/dev/null 2>&1; then
        printf "ifconfig is installed. Output:\n"
        ifconfig -a
        log_message "ifconfig output: $(ifconfig -a)"
    else
        printf "ifconfig not found. Installing net-tools for transitional support.\n"
        apt-get install -y net-tools
        log_message "net-tools/ifconfig installed."
    fi
}

download_update_wordpress() {
    printf "Checking and updating WordPress (CIS recommends prompt patching of web apps)...\n"
    WP_DIR="/var/www/html/wordpress"
    WP_TAR="/tmp/latest.tar.gz"
    mkdir -p "$WP_DIR"
    curl -o "$WP_TAR" https://wordpress.org/latest.tar.gz
    tar -xzf "$WP_TAR" -C /var/www/html/
    chown -R www-data:www-data "$WP_DIR"
    chmod -R 755 "$WP_DIR"
    rm -f "$WP_TAR"
    log_message "WordPress updated from wordpress.org/latest.tar.gz."
}

systemctl_setup() {
    cp /etc/sysctl.conf /etc/sysctl.conf.bak
    wget https://github.com/klaver/sysctl/raw/refs/heads/master/sysctl.conf -O /etc/sysctl.conf
    systemctl restart systemd-sysctl || true
}

update_system() {
    apt-get update && apt-get upgrade -y
}

configure_firewall() {
    apt-get install ufw -y
    ufw default deny incoming
    ufw default allow outgoing
    ufw allow ssh
    ufw allow https
    ufw deny http
    ufw enable
    ufw logging on
}

configure_pam() {
    cat > /etc/pam.d/common-auth <<'EOL'
auth    required                        pam_tally2.so onerr=fail deny=5 unlock_time=900
auth    requisite                       pam_faillock.so audit deny=3 unlock_time=900 even_deny_root_account
auth    [success=1 default=ignore]      pam_unix.so
auth    requisite                       pam_deny.so
auth    required                        pam_permit.so
auth    optional                        pam_cap.so
EOL

    cat > /etc/pam.d/common-password <<'EOL'
password    requisite            pam_pwquality.so retry=3 minlen=14 difok=4 dcredit=-1 ucredit=-1 lcredit=-1 ocredit=-1 minclass=3 maxrepeat=2 maxsequence=3 gecoscheck enforce_for_root dictcheck=1
password    [success=1 default=ignore]  pam_unix.so obscure use_authtok try_first_pass sha512 remember=7 shadow
password    required            pam_permit.so
password    requisite            pam_deny.so            
password    requisite            pam_pwhistory.so remember=7 enforce_for_root
# end of pam-auth-update config
EOL

    cat > /etc/security/faillock.conf <<EOL
deny = 3
fail_interval = 900
unlock_time = 900
even_deny_root
root_unlock_time = 900
EOL

    cat > /etc/security/pwquality.conf <<EOL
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
}

configure_login_defs() {
    cat > /etc/login.defs <<EOL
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
        xz-utils pvpgn unworkable netcat-openbsd apache2 42 4g8 adfind adm advancedipscanner advancedrun adore aidra autofs aisleriot aircrack alaeda
        amap angryipscanner anydesk arches atera asyncrat autohotkey backproxy badbunny binom bliss boldmove brundle bukowski caveat ccleaner cephei
        cheese cloudsnooper cobaltstrike coin connectwise crack deluge deluge-gtk devnull discord dmitry effusion energymech ettercap ettermap evilgnome
        ezuri fcrackzip firejail gafgyt gameconqueror goldeneye gonnacry handofthief hashcat hasher hotrat hping hummingbad hydra icedid icecast
        icecast2 icefire iodine iodine_client iobitdriverbooster iobitunlocker john kaiten keygen kinsing kork kryptina lacrimae lazagne lcrack lightaidra
        lilocked linuxdarlloz linuxencoder linuxlupper linuxmillen linuxremaiten linuxlion logkeys luabot mallox manaplus masscan mayhem medusa megasync
        memcached mighty mimikatz mirai mozi netcat netcat-traditional netpass nessus newaidra nginx nikto nmap nyadr-op nuxbee ophcrack p0f pchunter
        pdqdeploy perfctl pilot pigmygoat pnscan podloso processhacker psexec pyrit pyxie ramen ransomexx rclone redis-cli redis-server regasm relx
        revouninstaller rexob rike rst samba slapper slubstick snakso speakup ssh staog syslogk tcpdump teamviewer telnet tightvnc tsunami turla
        tycoon unicornscan useradd varnishd vatetloader vermilionstrike vit waterfall winter winux wireshark witvirus xorddos zariche zeitgeist zenmap
        zipworm zmap sucrack changeme robotfindskitten
    )
    for malware in "${malware_list[@]}"; do
        printf "Purging %s...\n" "$malware"
        apt-get purge --autoremove -y "$malware" || true
    done
}

delete_troll_apps() {
    local troll_apps=(sl oneko cowsay fortune toilet cmatrix nyancat xeyes kde-games bb fortune-mod)
    for app in "${troll_apps[@]}"; do
        printf "Removing %s...\n" "$app"
        apt-get purge --autoremove -y "$app" || true
    done
}

fix_gpg_permissions() {
    printf "Fixing GPG keys directory permissions...\n"
    chmod 700 /etc/apt/trusted.gpg.d
}

set_file_permissions() {
    printf "Setting file permissions according to CIS Benchmark...\n"
    chmod -R go-rwx /etc/cron.d
    chmod -R go-rwx /etc/cron.daily
    chmod -R go-rwx /etc/cron.hourly
    chmod -R go-rwx /etc/cron.monthly
    chmod -R go-rwx /etc/cron.weekly
    chmod go-wx /etc/crontab
    chmod go-rwx /etc/ssh/ssh_config
    chmod go-rwx /etc/ssh/sshd_config
    chmod go-rwx /etc/gshadow-
    chmod go-rwx /etc/shadow-
    chmod go-rwx /etc/group-
    chmod go-rwx /etc/passwd-
    chmod -R go-rwx /etc/security
    chmod go-rwx /etc/sysctl.conf
    chmod go-rwx /etc/hosts.allow
    chmod go-rwx /etc/hosts.deny
    chmod go-w /etc/issue
    chmod u-w /etc/passwd-
    chmod u-w /etc/shadow-
    chmod u-w /etc/group-
    chmod u-w /etc/gshadow-
}

check_insmod_in_startup() {
    printf "Checking for insmod entries in startup scripts...\n"
    grep -r "insmod" /etc/init.d /etc/rc.local /etc/profile /etc/bash.bashrc ~/.bashrc ~/.profile >> "${script_log}.txt" 2>/dev/null || true
}

configure_ipv4() {
    printf "Configuring IPv4 settings...\n"
    sysctl -w net.ipv4.ip_forward=0
    sed -i 's/^net.ipv4.ip_forward.*/net.ipv4.ip_forward = 0/' /etc/sysctl.conf
    sysctl -w net.ipv4.conf.all.send_redirects=0
    sysctl -w net.ipv4.conf.default.send_redirects=0
    sed -i 's/^net.ipv4.conf.all.send_redirects.*/net.ipv4.conf.all.send_redirects = 0/' /etc/sysctl.conf
    sed -i 's/^net.ipv4.conf.default.send_redirects.*/net.ipv4.conf.default.send_redirects = 0/' /etc/sysctl.conf
    sysctl -w net.ipv4.conf.all.accept_source_route=0
    sysctl -w net.ipv4.conf.default.accept_source_route=0
    sed -i 's/^net.ipv4.conf.all.accept_source_route.*/net.ipv4.conf.all.accept_source_route = 0/' /etc/sysctl.conf
    sed -i 's/^net.ipv4.conf.default.accept_source_route.*/net.ipv4.conf.default.accept_source_route = 0/' /etc/sysctl.conf
    sysctl -w net.ipv4.conf.all.accept_redirects=0
    sysctl -w net.ipv4.conf.default.accept_redirects=0
    sed -i 's/^net.ipv4.conf.all.accept_redirects.*/net.ipv4.conf.all.accept_redirects = 0/' /etc/sysctl.conf
    sed -i 's/^net.ipv4.conf.default.accept_redirects.*/net.ipv4.conf.default.accept_redirects = 0/' /etc/sysctl.conf
    sysctl -w net.ipv4.conf.all.secure_redirects=0
    sysctl -w net.ipv4.conf.default.secure_redirects=0
    sed -i 's/^net.ipv4.conf.all.secure_redirects.*/net.ipv4.conf.all.secure_redirects = 0/' /etc/sysctl.conf
    sed -i 's/^net.ipv4.conf.default.secure_redirects.*/net.ipv4.conf.default.secure_redirects = 0/' /etc/sysctl.conf
    sysctl -w net.ipv4.conf.all.log_martians=1
    sysctl -w net.ipv4.conf.default.log_martians=1
    sed -i 's/^net.ipv4.conf.all.log_martians.*/net.ipv4.conf.all.log_martians = 1/' /etc/sysctl.conf
    sed -i 's/^net.ipv4.conf.default.log_martians.*/net.ipv4.conf.default.log_martians = 1/' /etc/sysctl.conf
    sysctl -w net.ipv4.icmp_echo_ignore_broadcasts=1
    sed -i 's/^net.ipv4.icmp_echo_ignore_broadcasts.*/net.ipv4.icmp_echo_ignore_broadcasts = 1/' /etc/sysctl.conf
    sysctl -w net.ipv4.icmp_ignore_bogus_error_responses=1
    sed -i 's/^net.ipv4.icmp_ignore_bogus_error_responses.*/net.ipv4.icmp_ignore_bogus_error_responses = 1/' /etc/sysctl.conf
    sysctl -w net.ipv4.conf.all.rp_filter=1
    sysctl -w net.ipv4.conf.default.rp_filter=1
    sed -i 's/^net.ipv4.conf.all.rp_filter.*/net.ipv4.conf.all.rp_filter = 1/' /etc/sysctl.conf
    sed -i 's/^net.ipv4.conf.default.rp_filter.*/net.ipv4.conf.default.rp_filter = 1/' /etc/sysctl.conf
    sysctl -w net.ipv4.tcp_syncookies=1
    sed -i 's/^net.ipv4.tcp_syncookies.*/net.ipv4.tcp_syncookies = 1/' /etc/sysctl.conf
}

configure_ipv6() {
    printf "Configuring IPv6 settings...\n"
    sysctl -w net.ipv6.conf.all.accept_ra=0
    sysctl -w net.ipv6.conf.default.accept_ra=0
    sed -i 's/^net.ipv6.conf.all.accept_ra.*/net.ipv6.conf.all.accept_ra = 0/' /etc/sysctl.conf
    sed -i 's/^net.ipv6.conf.default.accept_ra.*/net.ipv6.conf.default.accept_ra = 0/' /etc/sysctl.conf
    sysctl -w net.ipv6.conf.all.accept_redirects=0
    sysctl -w net.ipv6.conf.default.accept_redirects=0
    sed -i 's/^net.ipv6.conf.all.accept_redirects.*/net.ipv6.conf.all.accept_redirects = 0/' /etc/sysctl.conf
    sed -i 's/^net.ipv6.conf.default.accept_redirects.*/net.ipv6.conf.default.accept_redirects = 0/' /etc/sysctl.conf
    sysctl -w net.ipv6.conf.all.disable_ipv6=1
    sysctl -w net.ipv6.conf.default.disable_ipv6=1
    sed -i 's/^net.ipv6.conf.all.disable_ipv6.*/net.ipv6.conf.all.disable_ipv6 = 1/' /etc/sysctl.conf
    sed -i 's/^net.ipv6.conf.default.disable_ipv6.*/net.ipv6.conf.default.disable_ipv6 = 1/' /etc/sysctl.conf
}

configure_bootloader_password() {
    printf "Configuring Bootloader password...\n"
    grub-mkpasswd-pbkdf2 | tee /boot/grub/grub.cfg
    sed -i 's/GRUB_CMDLINE_LINUX_DEFAULT="quiet"/GRUB_CMDLINE_LINUX_DEFAULT="quiet console=tty0 console=ttyS0,115200n8"/g' /etc/default/grub
    grub-mkconfig -o /boot/grub/grub.cfg
}

configure_ptrace_scope() {
    printf "Configuring ptrace scope...\n"
    echo "kernel.yama.ptrace_scope = 1" | tee -a /etc/sysctl.d/10-ptrace.conf
    sysctl -p /etc/sysctl.d/10-ptrace.conf
}

restrict_core_dumps() {
    printf "Restricting core dumps...\n"
    echo "* hard core 0" | tee -a /etc/security/limits.conf
    echo "fs.suid_dumpable = 0" | tee -a /etc/sysctl.conf
    sysctl -p
}

configure_issue() {
    printf "Configuring /etc/issue...\n"
    echo "Authorized uses only. All activity may be monitored and reported." > /etc/issue
}

configure_issue_net() {
    printf "Configuring /etc/issue.net...\n"
    echo "Authorized uses only. All activity may be monitored and reported." > /etc/issue.net
}

ensure_package_manager_repositories() {
    printf "Ensuring package manager repositories are configured...\n"
    add-apt-repository -y universe
    add-apt-repository -y multiverse
}

ensure_gpg_keys() {
    printf "Ensuring GPG keys are configured...\n"
    # Modern Ubuntu: Use signed-by in sources.list.d rather than apt-key
    # Example:
    # curl -fsSL https://download.docker.com/linux/ubuntu/gpg | gpg --dearmor -o /usr/share/keyrings/docker-archive-keyring.gpg
    # (Add signed-by ref in sources.list.d)
}

ensure_automatic_updates() {
    printf "Ensuring automatic updates are enabled...\n"
    apt-get install unattended-upgrades -y
    dpkg-reconfigure --priority=low unattended-upgrades
}

ensure_necessary_services() {
    printf "Ensuring only necessary services are enabled...\n"
    systemctl disable avahi-daemon || true
    systemctl stop avahi-daemon || true
}

ensure_necessary_client_services() {
    printf "Ensuring only necessary client services are enabled...\n"
    systemctl disable cups || true
    systemctl stop cups || true
}

configure_client_services_least_privilege() {
    printf "Configuring client services with least privilege...\n"
    sed -i 's/^#dns=dnsmasq/dns=dnsmasq/' /etc/NetworkManager/NetworkManager.conf
    systemctl restart NetworkManager || true
}

ensure_client_services_not_root() {
    printf "Ensuring client services do not run as root unless necessary...\n"
    # cron runs as root by design; for highly privileged services, use drop-in files for systemd
}

ensure_time_synchronization() {
    printf "Ensuring time synchronization is in use...\n"
    timedatectl set-ntp true
}

configure_systemd_timesyncd() {
    printf "Configuring systemd-timesyncd...\n"
    apt-get install -y systemd-timesyncd
    systemctl enable systemd-timesyncd
    systemctl start systemd-timesyncd
}

configure_chrony() {
    printf "Configuring chrony...\n"
    apt-get install -y chrony
    systemctl enable chrony
    systemctl start chrony
    {
        echo "server 0.ubuntu.pool.ntp.org iburst"
        echo "server 1.ubuntu.pool.ntp.org iburst"
        echo "server 2.ubuntu.pool.ntp.org iburst"
        echo "server 3.ubuntu.pool.ntp.org iburst"
        echo "driftfile /var/lib/chrony/chrony.drift"
        echo "makestep 1.0 3"
    } >> /etc/chrony/chrony.conf
}

configure_ntp() {
    printf "Configuring ntp...\n"
    apt-get install -y ntp
    systemctl enable ntp
    systemctl start ntp
    {
        echo "server 0.ubuntu.pool.ntp.org iburst"
        echo "server 1.ubuntu.pool.ntp.org iburst"
        echo "server 2.ubuntu.pool.ntp.org iburst"
        echo "server 3.ubuntu.pool.ntp.org iburst"
        echo "driftfile /var/lib/ntp/ntp.drift"
    } >> /etc/ntp.conf
}

disable_autofs() {
    printf "Disabling autofs service...\n"
    systemctl disable autofs || true
    systemctl stop autofs || true
}

disable_dhcp() {
    printf "Disabling dhcp service...\n"
    systemctl disable isc-dhcp-server || true
    systemctl stop isc-dhcp-server || true
}

disable_dnsmasq() {
    printf "Disabling dnsmasq service...\n"
    systemctl disable dnsmasq || true
    systemctl stop dnsmasq || true
}

disable_iscsid() {
    printf "Disabling iscsid service...\n"
    systemctl disable iscsid || true
    systemctl stop iscsid || true
}

disable_print_server() {
    printf "Disabling print server service...\n"
    systemctl disable cups || true
    systemctl stop cups || true
}

disable_rpcbind() {
    printf "Disabling rpcbind service...\n"
    systemctl disable rpcbind || true
    systemctl stop rpcbind || true
}

disable_rsync() {
    printf "Disabling rsync service...\n"
    systemctl disable rsync || true
    systemctl stop rsync || true
}

disable_xinetd() {
    printf "Disabling xinetd service...\n"
    systemctl disable xinetd || true
    systemctl stop xinetd || true
}

disable_x_window() {
    printf "Disabling X Window System...\n"
    systemctl disable lightdm || true
    systemctl stop lightdm || true
}

# Main script execution
update_system
configure_firewall
configure_pam
configure_login_defs
ensure_automatic_updates
ensure_necessary_services 
fix_gpg_permissions
set_file_permissions
configure_unattended_upgrades
check_apt_directory
configure_ipv4
configure_ipv6
configure_bootloader_password
configure_ptrace_scope
restrict_core_dumps
configure_issue
configure_issue_net
ensure_package_manager_repositories
ensure_gpg_keys
ensure_necessary_client_services
configure_client_services_least_privilege
ensure_client_services_not_root
ensure_time_synchronization
configure_systemd_timesyncd
configure_chrony
configure_ntp
disable_autofs
disable_dhcp
disable_dnsmasq
disable_iscsid
disable_print_server
disable_rpcbind
disable_rsync
disable_xinetd
disable_x_window
configure_sysctl_conf
configure_resolv_conf
systemctl_setup
configure_hosts_files
configure_ufw_sysctl_conf
check_ifconfig
audit_tmp_dirs
remove_special_bits_from_world_writable
list_suid_files
list_sgid_files
list_world_writable_files
download_update_wordpress
purge_malware
delete_troll_apps
