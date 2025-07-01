#!/bin/bash

# Function to install and configure pure-ftpd
configure_pureftpd() {
    # Install pure-ftpd
    sudo apt-get install pure-ftpd -y
    
    # Create self-signed certificates
    sudo mkdir -p /etc/ssl/private
    sudo openssl req -x509 -nodes -days 7300 -newkey rsa:2048 -keyout /etc/ssl/private/pure-ftpd.pem -out /etc/ssl/private/pure-ftpd.pem
    
    # Set permissions for the certificate file
    sudo chmod 600 /etc/ssl/private/pure-ftpd.pem

    # Configure pure-ftpd
    sudo tee /etc/pure-ftpd/pure-ftpd.conf <<EOL
TLS 2
NoAnonymous yes
AnonymousOnly no
UnixAuthentication yes
PamAuthentication yes
ChrootEveryone yes
EOL

if dpkg -l | grep -q pure-ftpd; then
        log_message "Hardening Pure-FTPD configuration per CIS Benchmark..."
        sudo mkdir -p /etc/pure-ftpd/conf
        echo "no" | sudo tee /etc/pure-ftpd/conf/AnonymousOnly
        echo "yes" | sudo tee /etc/pure-ftpd/conf/ChrootEveryone
        echo "2" | sudo tee /etc/pure-ftpd/conf/TLS
        echo "3" | sudo tee /etc/pure-ftpd/conf/MaxClientsPerIP
        echo "yes" | sudo tee /etc/pure-ftpd/conf/NoAnonymous
        echo "yes" | sudo tee /etc/pure-ftpd/conf/VerboseLog
        echo "no" | sudo tee /etc/pure-ftpd/conf/AllowUserFXP
        echo "no" | sudo tee /etc/pure-ftpd/conf/AllowAnonymousFXP
        echo "no" | sudo tee /etc/pure-ftpd/conf/AnonymousCanCreateDirs
        echo "no" | sudo tee /etc/pure-ftpd/conf/AnonymousCantUpload
        echo "no" | sudo tee /etc/pure-ftpd/conf/AllowDotFiles
        echo "yes" | sudo tee /etc/pure-ftpd/conf/DisplayDotFiles
        sudo systemctl restart pure-ftpd
        log_message "Pure-FTPD hardened and restarted."
    fi

    sudo chmod 600 /etc/pure-ftpd/pure-ftpd.conf
    
    # Restart pure-ftpd service
    sudo systemctl restart pure-ftpd

}

# Function to install and configure vsftpd
configure_vsftpd() {
    # Install vsftpd
    sudo apt-get install vsftpd -y
    
    # Create self-signed certificates
    sudo openssl req -x509 -nodes -days 365 -newkey rsa:2048 -keyout /etc/ssl/private/vsftpd.key -out /etc/ssl/certs/vsftpd.crt
    
    # Configure vsftpd
    if dpkg -l | grep -q vsftpd; then
        log_message "Hardening VSFTPD configuration per CIS Benchmark..."
        sudo cp /etc/vsftpd.conf /etc/vsftpd.conf.bak.$(date +%F_%T)
        sudo tee /etc/vsftpd.conf > /dev/null <<EOF
listen=YES
listen_ipv6=NO
anonymous_enable=NO
local_enable=YES
write_enable=NO
chroot_local_user=YES
allow_writeable_chroot=NO
allow_anon_ssl=NO
anon_upload_enable=NO
anon_mkdir_write_enable=NO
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
rsa_cert_file=/etc/ssl/certs/vsftpd.conf
rsa_private_key_file=/etc/ssl/private/vsftpd.key
ssl_ciphers=HIGH
ssl_tlsv1_1=YES
ssl_tlsv1_2=YES
ssl_sslv2=NO
ssl_sslv3=NO
require_ssl_reuse=YES
force_local_data_ssl=YES
force_local_logins_ssl=YES
max_clients=10
max_per_ip=3
EOF
        sudo chmod 600 /etc/vsftpd.conf
        sudo systemctl restart vsftpd
        log_message "VSFTPD hardened and restarted."
    fi
    
    # Restart vsftpd service
    sudo systemctl restart vsftpd
}

# Function to install and configure proftpd
configure_proftpd() {
    # Install proftpd
    sudo apt-get install proftpd -y
    
    # Create self-signed certificates
    sudo openssl req -x509 -nodes -days 365 -newkey rsa:2048 -keyout /etc/ssl/private/proftpdServerkey.pem -out /etc/ssl/private/proftpdCertificate.pem
    
    # Configure proftpd
    sudo tee /etc/proftpd/tls.conf <<EOL
TLSEngine on
TLSLog /var/log/proftpd/tls.log
TLSProtocol TLSv1.2
TLSRSACertificateFile /etc/ssl/private/proftpdCertificate.pem
TLSRSACertificateKeyFile /etc/ssl/private/proftpdServerkey.pem
TLSRequired no
EOL

    sudo chmod 600 /etc/proftpd/tls.conf
    
    if dpkg -l | grep -q proftpd; then
        log_message "Hardening ProFTPD configuration per CIS Benchmark..."
        sudo cp /etc/proftpd/proftpd.conf /etc/proftpd/proftpd.conf.bak.$(date +%F_%T)
        sudo tee /etc/proftpd/proftpd.conf > /dev/null <<EOF
ServerName                      "ProFTPD"
ServerType                      standalone
DefaultServer                   on

Port                            21
Umask                           077 077
MaxInstances                    5

User                            proftpd
Group                           nogroup

AllowOverwrite                  off
DefaultRoot                     ~
RequireValidShell               on
<Global>
    RootLogin                   off
    UseFtpUsers                 on
    DeferWelcome                on
    IdentLookups                off
    DisplayLogin                welcome.msg
    DisplayFirstChdir           .message
    AllowRetrieveRestart        on
    AllowStoreRestart           on
    MaxLoginAttempts            3
    TimeoutLogin                60
    TimeoutIdle                 300
    TimeoutNoTransfer           120
    TimeoutStalled              120
    LogFormat                   default "%h %l %u %t \"%r\" %s %b"
    ExtendedLog                 /var/log/proftpd/access.log WRITE,READ default
    ExtendedLog                 /var/log/proftpd/auth.log AUTH auth
    TLSRequired                 on
    TLSRSACertificateFile       /etc/ssl/certs/ssl-cert-snakeoil.pem
    TLSRSACertificateKeyFile    /etc/ssl/private/ssl-cert-snakeoil.key
    TLSCipherSuite              HIGH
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
        sudo systemctl restart proftpd
        log_message "ProFTPD hardened and restarted."
    fi
    
    # Restart proftpd service
    sudo systemctl restart proftpd
}

sudo ufw allow ftp
# Main script execution
configure_pureftpd
configure_vsftpd
configure_proftpd
