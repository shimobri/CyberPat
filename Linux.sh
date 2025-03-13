#!/bin/bash

# Function to update and upgrade the system
update_system() {
    sudo apt-get update && sudo apt-get upgrade -y
}

# Function to configure UFW firewall
configure_firewall() {
    sudo apt-get install ufw -y
    sudo ufw default deny incoming
    sudo ufw default allow outgoing
    sudo ufw allow ssh
    sudo ufw enable
    sudo ufw logging on
    sudo chmod 700 /var/log/ufw.log
}

# Function to configure SSH
configure_ssh() {
    sudo tee -a /etc/ssh/sshd_config <<EOL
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
EOL
    sudo chmod 700 /etc/ssh/sshd_config
    sudo systemctl restart sshd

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
    fi
}

# Function to install and configure unattended-upgrades
configure_unattended_upgrades() {
    sudo apt-get install unattended-upgrades -y
    sudo dpkg-reconfigure --priority=low unattended-upgrades
}

# Function to configure PAM
configure_pam() {
    sudo tee /etc/pam.d/common-auth <<EOL
auth    required                        pam_tally2.so onerr=fail deny=5 unlock_time=900
auth    requisite                       pam_faillock.so audit deny=5 unlock_time=900 even_deny_root_account
auth    [success=1 default=ignore]      pam_unix.so
auth    requisite                       pam_deny.so
auth    required                        pam_permit.so
auth    optional                        pam_cap.so
EOL

    sudo tee /etc/pam.d/common-password <<EOL
password    requisite           pam_pwquality.so retry=4 minlen=14 difok=3 dcredit=-1 ucredit=-1 lcredit=-1 ocredit=-1 minclass=3 maxrepeat=2 maxsequence=3 gecoscheck enforce_for_root
password    [success=1 default=ignore]  pam_unix.so obscure use_authtok try_first_pass sha512 remember=5
password    required            pam_permit.so
# end of pam-auth-update config
EOL
}

# Function to configure login definitions
configure_login_defs() {
    sudo tee /etc/login.defs <<EOL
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

# Function to configure display managers
configure_display_managers() {
    if [ -f /etc/gdm3/custom.conf ]; then
        sudo tee /etc/gdm3/custom.conf <<EOL
[security]
DisallowTCP=true
AllowRoot=false
AllowRemoteRoot=false
AllowRemoteAutoLogin=false
klaver=true

[xdmcp]
Enable=false

[greeter]
IncludeAll=true
Browser=true
EOL
    elif [ -f /etc/lightdm/lightdm.conf ]; then
        sudo tee /etc/lightdm/lightdm.conf <<EOL
[Seat:*]
greeter-session=lightdm-gtk-greeter
user-session=default
greeter-hide-users=true
allow-guest=false
autologin-guest=false
autologin-user=none
xserver-command=X -core
[LightDM]
#start-default-seat=true
#greeter-user=lightdm
#minimum-display-number=0
#minimum-vt=7
#lock-memory=true
#user-authority-in-system-dir=false
#guest-account-script=guest-account
#logind-check-graphical=false
#log-directory=/var/log/lightdm
#run-directory=/var/run/lightdm
#cache-directory=/var/cache/lightdm
#sessions-directory=/usr/share/lightdm/sessions:/usr/share/xsessions:/usr/share/wayland-sessions
#remote-sessions-directory=/usr/share/lightdm/remote-sessions
#greeters-directory=$XDG_DATA_DIRS/lightdm/greeters:$XDG_DATA_DIRS/xgreeters
EOL
    fi
}

# Function to configure Apache2
configure_apache2() {
    if systemctl is-active --quiet apache2; then
        sudo apt-get install apache2 -y
        sudo systemctl enable apache2
        sudo systemctl start apache2
        sudo tee /etc/apache2/conf-available/security.conf <<EOL
ServerTokens Prod
ServerSignature Off
TraceEnable Off
<Directory />
    Options None
    AllowOverride None
    Order Deny,Allow
    Deny from all
</Directory>
EOL
        sudo a2enconf security
        sudo systemctl restart apache2
    fi
}

# Function to configure Samba
configure_samba() {
    if systemctl is-active --quiet smbd; then
        sudo apt-get install samba -y
        sudo cp /etc/samba/smb.conf /etc/samba/smb.conf.bak
        sudo tee /etc/samba/smb.conf <<EOL
[global]
   workgroup = WORKGROUP
   server string = Samba Server %v
   security = user
   map to guest = bad user
   dns proxy = no

[Public]
   path = /samba/public
   writable = no
   guest ok = yes
   read only = yes
   force user = nobody
EOL
        sudo mkdir -p /samba/public
        sudo chmod -R 0755 /samba/public
        sudo chown -R nobody:nogroup /samba/public
        sudo systemctl restart smbd
    fi
}

# Function to configure Squid
configure_squid() {
    if systemctl is-active --quiet squid; then
        sudo apt-get install squid -y
        sudo cp /etc/squid/squid.conf /etc/squid/squid.conf.bak
        sudo tee /etc/squid/squid.conf <<EOL
http_port 3128
acl localnet src 10.0.0.0/8    # RFC1918 possible internal network
acl localnet src 172.16.0.0/12  # RFC1918 possible internal network
acl localnet src 192.168.0.0/16 # RFC1918 possible internal network
acl SSL_ports port 443
acl Safe_ports port 80        # http
acl Safe_ports port 21        # ftp
acl Safe_ports port 443       # https
acl Safe_ports port 70        # gopher
acl Safe_ports port 210       # wais
acl Safe_ports port 1025-65535 # unregistered ports
acl Safe_ports port 280       # http-mgmt
acl Safe_ports port 488       # gss-http
acl Safe_ports port 591       # filemaker
acl Safe_ports port 777       # multiling http
acl CONNECT method CONNECT
http_access allow localnet
http_access deny all
EOL
        sudo systemctl restart squid
    fi
}

# Function to configure Docker
configure_docker() {
    if systemctl is-active --quiet docker; then
        sudo apt-get install apt-transport-https ca-certificates curl software-properties-common -y
        curl -fsSL https://download.docker.com/linux/ubuntu/gpg | sudo apt-key add -
        sudo add-apt-repository "deb [arch=amd64] https://download.docker.com/linux/ubuntu $(lsb_release -cs) stable"
        sudo apt-get update
        sudo apt-get install docker-ce -y
        sudo systemctl enable docker
        sudo systemctl start docker
        sudo usermod -aG docker "$USER"
    fi
}

# Function to configure MySQL
configure_mysql() {
    if systemctl is-active --quiet mysql; then
        sudo apt-get install mysql-server -y
        sudo systemctl enable mysql
        sudo systemctl start mysql
        sudo mysql_secure_installation <<EOF

y
secret_password
secret_password
y
y
y
y
EOF
    fi
}

# Function to configure PHP
configure_php() {
    if systemctl is-active --quiet php7.4-fpm || systemctl is-active --quiet php8.0-fpm; then
        sudo apt-get install php libapache2-mod-php php-mysql -y
        sudo systemctl restart apache2
    fi
}

# Function to purge malware and prohibited software
purge_malware() {
    local malware_list=(
        'xz-utils' 'pvpgn' 'unworkable' 'netcat-openbsd' 'apache2' '42' '4g8' 'adfind' 'adm' 'advancedipscanner' 'advancedrun' 'adore' 'aidra' 'autofs' 'aisleriot' 'aircrack' 'alaeda'
        'amap' 'angryipscanner' 'anydesk' 'arches' 'atera' 'asyncrat' 'autohotkey' 'backproxy' 'badbunny' 'binom' 'bliss' 'boldmove' 'brundle' 'bukowski' 'caveat' 'ccleaner' 'cephei'
        'cheese' 'cloudsnooper' 'cobaltstrike' 'coin' 'connectwise' 'crack' 'deluge' 'deluge-gtk' 'devnull' 'discord' 'dmitry' 'effusion' 'energymech' 'ettercap' 'ettermap' 'evilgnome'
        'ezuri' 'fcrackzip' 'firejail' 'gafgyt' 'gameconqueror' 'goldeneye' 'gonnacry' 'handofthief' 'hashcat' 'hasher' 'hotrat' 'hping' 'hummingbad' 'hydra' 'icedid' 'icecast'
        'icecast2' 'icefire' 'iodine' 'iodine_client' 'iobitdriverbooster' 'iobitunlocker' 'john' 'kaiten' 'keygen' 'kinsing' 'kork' 'kryptina' 'lacrimae' 'lazagne' 'lcrack' 'lightaidra'
        'lilocked' 'linuxdarlloz' 'linuxencoder' 'linuxlupper' 'linuxmillen' 'linuxremaiten' 'linuxlion' 'logkeys' 'luabot' 'mallox' 'manaplus' 'masscan' 'mayhem' 'medusa' 'megasync'
        'memcached' 'mighty' 'mimikatz' 'mirai' 'mozi' 'netcat' 'netcat-traditional' 'netpass' 'nessus' 'newaidra' 'nginx' 'nikto' 'nmap' 'nyadr-op' 'nuxbee' 'ophcrack' 'p0f' 'pchunter'
        'pdqdeploy' 'perfctl' 'pilot' 'pigmygoat' 'pnscan' 'podloso' 'processhacker' 'psexec' 'pyrit' 'pyxie' 'ramen' 'ransomexx' 'rclone' 'redis-cli' 'redis-server' 'regasm' 'relx'
        'revouninstaller' 'rexob' 'rike' 'rst' 'samba' 'slapper' 'slubstick' 'snakso' 'speakup' 'ssh' 'staog' 'syslogk' 'tcpdump' 'teamviewer' 'telnet' 'tightvnc' 'tsunami' 'turla'
        'tycoon' 'unicornscan' 'useradd' 'varnishd' 'vatetloader' 'vermilionstrike' 'vit' 'waterfall' 'winter' 'winux' 'wireshark' 'witvirus' 'xorddos' 'zariche' 'zeitgeist' 'zenmap'
        'zipworm' 'zmap' 'sucrack' 'changeme'
    )
    for malware in "${malware_list[@]}"; do
        echo "Purging $malware..."
        sudo apt-get purge --autoremove -y "$malware"
    done
}

# Function to delete non-work-related or troll applications
delete_troll_apps() {
    local troll_apps=(
        'sl' 'oneko' 'cowsay' 'fortune' 'toilet' 'cmatrix' 'nyancat' 'xeyes' 'kde-games' 'bb' 'fortune-mod'
    )
    for app in "${troll_apps[@]}"; do
        echo "Removing $app..."
        sudo apt-get purge --autoremove -y "$app"
    done
}

# Function to detect potential backdoors
detect_backdoors() {
    echo "Detecting potential backdoors..."

    # Check for unauthorized users
    echo "Checking for unauthorized users..."
    awk -F: '$3 >= 1000 { print $1 }' /etc/passwd

    # Check for suspicious processes
    echo "Checking for suspicious processes..."
    ps aux | grep -E "nc|netcat|ncat|bash|sh"

    # Check for unexpected open ports
    echo "Checking for unexpected open ports..."
    sudo netstat -tulnp

    # Check for altered files
    echo "Checking for altered files..."
    sudo debsums -s

    echo "Backdoor detection completed."
}

# Function to clear crontab
clear_crontab() {
    echo "Clearing crontab..."
    crontab -r
    sudo tee /etc/crontab
EOL
# /etc/crontab: system-wide crontab
# Unlike any other crontab you don't have to run the `crontab'
# command to install the new version when you edit this file
# and files in /etc/cron.d. These files also have username fields,
# that none of the other crontabs do.

SHELL=/bin/sh
PATH=/usr/local/sbin:/usr/local/bin:/sbin:/bin:/usr/sbin:/usr/bin

# m h dom mon dow user  command
17 *    * * *   root    cd / && run-parts --report /etc/cron.hourly
25 6    * * *   root    test -x /usr/sbin/anacron || ( cd / && run-parts --report /etc/cron.daily )
47 6    * * 7   root    test -x /usr/sbin/anacron || ( cd / && run-parts --report /etc/cron.weekly )
52 6    1 * *   root    test -x /usr/sbin/anacron || ( cd / && run-parts --report /etc/cron.monthly )
#
EOL
}

# Function to fix GPG keys directory permissions
fix_gpg_permissions() {
    echo "Fixing GPG keys directory permissions..."
    sudo chmod 700 /etc/apt/trusted.gpg.d
}

# Function to check for suspicious files in /etc/apt
check_apt_directory() {
    echo "Checking for suspicious files in /etc/apt..."
    for file in $(ls /etc/apt); do
        if [[ "$file" != "sources.list" && "$file" != "trusted.gpg" && "$file" != "trusted.gpg.d" ]]; then
            echo "Suspicious file found: $file"
        fi
    done
}

# Function to configure sysctl for security
configure_sysctl() {
    sudo wget https://rentry.co/klaveritsysctl/raw -O /etc/sysctl.conf
    sudo sysctl -p
}

# Function to install and run Lynis for system audit
run_lynis_audit() {
    sudo apt-get install lynis -y
    sudo lynis audit system
}

# Function to configure AppArmor
configure_apparmor() {
    sudo apt-get install apparmor -y
    sudo systemctl enable apparmor
    sudo systemctl start apparmor
    sudo aa-enforce /etc/apparmor.d/*
}

# Function to configure Seafile/Seahub if installed
configure_seafile() {
    if [ -d /opt/seafile ]; then
        echo "Configuring Seafile..."
        sudo tee /opt/seafile/conf/seahub_settings.py <<EOL
# Seahub settings
SESSION_COOKIE_HTTPONLY = True
SESSION_COOKIE_SECURE = True
PASSWORD_MIN_LENGTH = 10
PASSWORD_STRENGTH_LEVEL = 3
EOL
        sudo chmod 700 /opt/seafile/conf/seahub_settings.py
        sudo tee -a /opt/seafile/conf/seafile.conf <<EOL
[fileserver]
enable_access_log = true
EOL
    fi
}

# Function to set up a LAMP stack and WordPress
setup_lamp_wordpress() {
    # Install Apache2, MySQL server, and PHP modules
    sudo apt-get install apache2 mysql-server libapache2-mod-php php-mysql -y

    # Start and enable Apache2 service
    sudo systemctl start apache2
    sudo systemctl enable apache2

    # Secure MySQL installation
    sudo mysql_secure_installation

    # Create MySQL database and user for WordPress
    sudo mysql -u root -p <<MYSQL_SCRIPT
CREATE DATABASE wordpress;
CREATE USER 'wordpress'@'localhost' IDENTIFIED BY 'password';
GRANT ALL PRIVILEGES ON wordpress.* TO 'wordpress'@'localhost';
FLUSH PRIVILEGES;
EXIT;
MYSQL_SCRIPT

    # Download and extract WordPress
    wget https://wordpress.org/latest.tar.gz
    tar -xzvf latest.tar.gz

    # Remove default Apache HTML directory and copy WordPress files
    sudo rm -r /var/www/html
    sudo cp -r wordpress /var/www/html

    # Change into the WordPress directory
    cd /var/www/html

    # Edit wp-config-sample.php with database details
    sudo sed -i "s/database_name_here/wordpress/" wp-config-sample.php
    sudo sed -i "s/username_here/wordpress/" wp-config-sample.php
    sudo sed -i "s/password_here/password/" wp-config-sample.php
}
    # Rename wp-config-s

# Main script execution
update_system
configure_firewall
chmod 700 /etc
configure_ssh
configure_unattended_upgrades
configure_pam
configure_login_defs
configure_display_managers
configure_apache2
configure_samba
configure_squid
configure_docker
configure_mysql
configure_php
detect_backdoors
clear_crontab
fix_gpg_permissions
configure_sysctl
run_lynis_audit
configure_apparmor
configure_seafile
setup_lamp_wordpress
purge_malware
delete_troll_apps
echo "Security and service configuration completed."
