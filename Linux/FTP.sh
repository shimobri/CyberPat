#!/bin/bash


set -uo pipefail

harden_vsftpd() {
    echo "Configuring vsftpd..."
    sudo mkdir -p /etc/ssl/private
    if [ ! -f /etc/ssl/certs/vsftpd.crt ]; then
        sudo openssl req -x509 -nodes -days 365 -newkey rsa:2048 \
          -keyout /etc/ssl/private/vsftpd.key -out /etc/ssl/certs/vsftpd.crt \
          -subj "/C=US/ST=State/L=City/O=Org/CN=$(hostname)"
    fi
    sudo chmod 600 /etc/ssl/private/vsftpd.key

    sudo cp /etc/vsftpd.conf "/etc/vsftpd.conf.bak.$(date +%F_%T)" 2>/dev/null
    sudo tee /etc/vsftpd.conf > /dev/null <<EOF
listen=YES
listen_ipv6=NO
anonymous_enable=NO
local_enable=YES
write_enable=NO
chroot_local_user=YES
allow_writeable_chroot=NO
userlist_enable=YES
userlist_file=/etc/vsftpd.user_list
userlist_deny=NO
hide_ids=YES
log_ftp_protocol=YES
xferlog_enable=YES
xferlog_std_format=YES
dual_log_enable=YES
pam_service_name=vsftpd
ssl_enable=YES
rsa_cert_file=/etc/ssl/certs/vsftpd.crt
rsa_private_key_file=/etc/ssl/private/vsftpd.key
ssl_ciphers=HIGH
ssl_tlsv1_2=YES
ssl_sslv2=NO
ssl_sslv3=NO
ssl_tlsv1=NO
require_ssl_reuse=NO
force_local_data_ssl=YES
force_local_logins_ssl=YES
max_clients=10
max_per_ip=3
EOF

    if dpkg --compare-versions "$(dpkg-query -W -f='${Version}' vsftpd 2>/dev/null)" ge "3.0.5" 2>/dev/null; then
        echo "ssl_tlsv1_3=YES" | sudo tee -a /etc/vsftpd.conf > /dev/null
    fi

    sudo touch /etc/vsftpd.user_list
    sudo chmod 600 /etc/vsftpd.conf
    sudo systemctl enable vsftpd
    sudo systemctl restart vsftpd


    sleep 1
    if sudo systemctl is-active --quiet vsftpd; then
        echo "[OK] vsftpd restarted successfully."
    else
        echo "[ERROR] vsftpd failed to start. Config error, most likely:"
        sudo journalctl -u vsftpd -n 15 --no-pager
    fi
    echo "[NOTE] write_enable=NO means uploads are blocked. Flip to YES only if this image actually requires FTP uploads."
}

harden_pureftpd() {
    echo "Configuring pure-ftpd..."
    sudo mkdir -p /etc/ssl/private
    if [ ! -f /etc/ssl/private/pure-ftpd.pem ]; then
        sudo openssl req -x509 -nodes -days 365 -newkey rsa:2048 \
          -keyout /etc/ssl/private/pure-ftpd.pem -out /etc/ssl/private/pure-ftpd.pem \
          -subj "/C=US/ST=State/L=City/O=Org/CN=$(hostname)"
    fi
    sudo chmod 600 /etc/ssl/private/pure-ftpd.pem

    sudo mkdir -p /etc/pure-ftpd/conf
    echo "no"  | sudo tee /etc/pure-ftpd/conf/AnonymousOnly > /dev/null
    echo "yes" | sudo tee /etc/pure-ftpd/conf/NoAnonymous > /dev/null
    echo "yes" | sudo tee /etc/pure-ftpd/conf/ChrootEveryone > /dev/null
    echo "2"   | sudo tee /etc/pure-ftpd/conf/TLS > /dev/null
    echo "3"   | sudo tee /etc/pure-ftpd/conf/MaxClientsPerIP > /dev/null
    echo "yes" | sudo tee /etc/pure-ftpd/conf/VerboseLog > /dev/null
    echo "no"  | sudo tee /etc/pure-ftpd/conf/AllowUserFXP > /dev/null
    echo "no"  | sudo tee /etc/pure-ftpd/conf/AllowAnonymousFXP > /dev/null
    echo "no"  | sudo tee /etc/pure-ftpd/conf/AnonymousCanCreateDirs > /dev/null
    echo "yes" | sudo tee /etc/pure-ftpd/conf/AnonymousCantUpload > /dev/null
    echo "no"  | sudo tee /etc/pure-ftpd/conf/AllowDotFiles > /dev/null
    if [ -e /etc/pure-ftpd/conf/CertFile ] || true; then
        echo "/etc/ssl/private/pure-ftpd.pem" | sudo tee /etc/pure-ftpd/conf/CertFile > /dev/null
    fi
    sudo systemctl enable pure-ftpd
    sudo systemctl restart pure-ftpd
}

harden_proftpd() {
    echo "Configuring proftpd..."
    sudo mkdir -p /etc/ssl/private
    if [ ! -f /etc/ssl/private/proftpdCertificate.pem ]; then
        sudo openssl req -x509 -nodes -days 365 -newkey rsa:2048 \
          -keyout /etc/ssl/private/proftpdServerkey.pem -out /etc/ssl/private/proftpdCertificate.pem \
          -subj "/C=US/ST=State/L=City/O=Org/CN=$(hostname)"
    fi
    sudo chmod 600 /etc/ssl/private/proftpdServerkey.pem


    sudo cp /etc/proftpd/proftpd.conf "/etc/proftpd/proftpd.conf.bak.$(date +%F_%T)" 2>/dev/null
    sudo tee /etc/proftpd/proftpd.conf > /dev/null <<EOF
ServerName                      "ProFTPD"
ServerType                      standalone
DefaultServer                   on
Port                            21
Umask                           077 077
MaxInstances                    30
User                            proftpd
Group                           nogroup
AllowOverwrite                  off
DefaultRoot                     ~
RequireValidShell               on

<Global>
    RootLogin                   off
    DeferWelcome                on
    IdentLookups                off
    AllowRetrieveRestart        on
    AllowStoreRestart           on
    MaxLoginAttempts            3
    TimeoutLogin                60
    TimeoutIdle                 300
    TimeoutNoTransfer           120
    TimeoutStalled              120
    ExtendedLog                 /var/log/proftpd/access.log WRITE,READ default
    TLSEngine                   on
    TLSLog                      /var/log/proftpd/tls.log
    TLSProtocol                 TLSv1.2 TLSv1.3
    TLSRequired                 on
    TLSRSACertificateFile       /etc/ssl/private/proftpdCertificate.pem
    TLSRSACertificateKeyFile    /etc/ssl/private/proftpdServerkey.pem
    TLSCipherSuite               HIGH
</Global>

<Anonymous ~ftp>
    User                        ftp
    Group                       nogroup
    UserAlias                   anonymous ftp
    RequireValidShell           off
    MaxClients                  0
    <Limit LOGIN>
        DenyAll
    </Limit>
</Anonymous>
EOF
    sudo chmod 600 /etc/proftpd/proftpd.conf
    sudo systemctl enable proftpd
    sudo systemctl restart proftpd
}

main() {
    local found=0
    if dpkg -l 2>/dev/null | grep -qw vsftpd; then
        found=1
        harden_vsftpd
    fi
    if dpkg -l 2>/dev/null | grep -qw pure-ftpd; then
        found=1
        harden_pureftpd
    fi
    if dpkg -l 2>/dev/null | grep -qw proftpd; then
        found=1
        harden_proftpd
    fi

    if [ "$found" -eq 0 ]; then
        echo "No FTP server (vsftpd/pure-ftpd/proftpd) is installed on this box."
        echo "If FTP is not a required scored service per the README, leave it that way."
        echo "If it IS required, install exactly ONE: 'sudo apt-get install vsftpd' is the simplest, then re-run this script."
        return
    fi

    sudo ufw allow ftp >/dev/null 2>&1
    echo "FTP hardening complete for whichever server was already installed."
}

main
