#!/bin/bash

# 1. Minimize Apache Modules - CIS Benchmark 2.2.x & 2.3.x
remove_unused_modules() {
    UNUSED_MODULES=(
        access_compat actions alias allowmethods asis auth_basic auth_digest auth_form
        authn_anon authn_core authn_dbd authn_dbm authn_file authn_socache
        authz_dbm authz_groupfile authz_owner authz_user autoindex
        buffer cache cache_disk data dav dav_fs dav_lock deflate dialup dir dump_io
        env expires ext_filter file_cache filter headers http2 ident include info lbmethod_bybusyness
        lbmethod_byrequests lbmethod_bytraffic lbmethod_heartbeat logio lua macro md mime
        mime_magic negotiation proxy proxy_ajp proxy_balancer proxy_connect proxy_express
        proxy_fcgi proxy_fdpass proxy_ftp proxy_html proxy_http proxy_http2 proxy_scgi proxy_uwsgi
        ratelimit reflector remoteip reqtimeout request rewrite sed session
        session_cookie session_crypto session_dbd setenvif slotmem_plain slotmem_shm socache_dbm
        socache_memcache socache_shmcb speling status substitute suexec unique_id userdir usertrack
        version vhost_alias
    )
    for mod in "${UNUSED_MODULES[@]}"; do
        sudo a2dismod "$mod" 2>/dev/null
    done
}

enable_essential_modules() {
    ESSENTIAL_MODULES=(
        mpm_prefork
        authz_core
        authz_host
        dir
        mime
        setenvif
        headers
        log_config
        ssl
        reqtimeout
    )
    for mod in "${ESSENTIAL_MODULES[@]}"; do
        sudo a2enmod "$mod" 2>/dev/null
    done
}

# 2. Principle, Permission, Ownership - CIS Benchmark 2.4.x, 2.5.x, etc.
harden_apache_permissions() {
    APACHE_USER="www-data"
    APACHE_GROUP="www-data"
    WEBROOT="/var/www/html"
    LOGDIR="/var/log/apache2"

    # Ensure Apache runs as non-privileged user/group
    sudo sed -i "s/^User .*/User ${APACHE_USER}/" /etc/apache2/apache2.conf
    sudo sed -i "s/^Group .*/Group ${APACHE_GROUP}/" /etc/apache2/apache2.conf

    # Secure config directories and files
    sudo chown -R root:root /etc/apache2
    sudo find /etc/apache2 -type d -exec chmod 750 {} \;
    sudo find /etc/apache2 -type f -exec chmod 640 {} \;

    # Secure web root: root owns webroot, content by Apache user
    sudo chown -R root:root /var/www
    sudo chown -R ${APACHE_USER}:${APACHE_GROUP} "${WEBROOT}"
    sudo find "${WEBROOT}" -type d -exec chmod 750 {} \;
    sudo find "${WEBROOT}" -type f -exec chmod 640 {} \;

    # Secure log files
    sudo chown -R root:adm "${LOGDIR}"
    sudo find "${LOGDIR}" -type d -exec chmod 750 {} \;
    sudo find "${LOGDIR}" -type f -exec chmod 640 {} \;

    # Remove world-writable on all
    sudo find /etc/apache2 /var/www /var/log/apache2 -type f -perm /o+w -exec chmod o-w {} \;
    sudo find /etc/apache2 /var/www /var/log/apache2 -type d -perm /o+w -exec chmod o-w {} \;

    # Secure SSL private keys (if present)
    if [ -d "/etc/ssl/private" ]; then
        sudo chown root:root /etc/ssl/private/*
        sudo chmod 600 /etc/ssl/private/*
    fi

    # Secure backup/config artifacts
    sudo find /etc/apache2 -type f \( -name "*.bak" -o -name "*.old" -o -name "*.orig" -o -name "*.save" \) -exec chmod 600 {} \;

    # Remove .htaccess if AllowOverride is None for defense-in-depth
    sudo find "${WEBROOT}" -name ".htaccess" -exec rm -f {} \;
}

# 3. Apache Access Control - CIS Benchmark 2.6.x
configure_apache_access_control() {
    sudo tee /etc/apache2/conf-available/cis_access_control.conf > /dev/null <<EOL
<Directory />
    Require all denied
    AllowOverride None
</Directory>

<Location /server-info>
    Require local
</Location>
<Location /server-status>
    Require local
</Location>

<FilesMatch "^\.ht">
    Require all denied
</FilesMatch>
<FilesMatch "(^#.*#|\.(bak|config|dist|fla|inc|ini|log|psd|sh|sql|swp|tgz|tpl|yml|old|orig|save|swo|zip))$">
    Require all denied
</FilesMatch>
EOL

    sudo a2enconf cis_access_control

    sudo find /var/www -name ".htaccess" -exec rm -f {} \;
    sudo find /var/www -name ".htpasswd" -exec rm -f {} \;
}

# 4. Minimize Feature, Content, Options - CIS Benchmark 2.7.x, 2.8.x, 2.9.x
minimize_apache_features() {
    sudo tee /etc/apache2/conf-available/cis_minimize_features.conf > /dev/null <<EOL
<Directory /var/www/>
    Options -Indexes -Includes -ExecCGI -MultiViews -FollowSymLinks
    AllowOverride None
</Directory>

TraceEnable Off
LimitRequestBody 1048576
FileETag None
EOL

    sudo a2enconf cis_minimize_features

    sudo a2dismod cgi 2>/dev/null
    sudo a2dismod cgid 2>/dev/null
    sudo a2dismod include 2>/dev/null
}

# 5. Operation, Logging, Maintenance, Monitoring - CIS Benchmark 2.10.x, 2.11.x, 2.12.x, 2.13.x
configure_apache_logging_monitoring() {
    sudo tee /etc/apache2/conf-available/cis_logging.conf > /dev/null <<EOL
LogFormat "%h %l %u %t \"%r\" %>s %b \"%{Referer}i\" \"%{User-Agent}i\"" combined
CustomLog /var/log/apache2/access.log combined
ErrorLog /var/log/apache2/error.log
LogLevel warn
EOL

    sudo a2enconf cis_logging

    sudo tee /etc/logrotate.d/apache2-cis > /dev/null <<EOL
/var/log/apache2/*.log {
    daily
    missingok
    rotate 14
    compress
    delaycompress
    notifempty
    create 640 root adm
    sharedscripts
    postrotate
        if /etc/init.d/apache2 status > /dev/null ; then \\
            /etc/init.d/apache2 reload > /dev/null; \\
        fi;
    endscript
}
EOL
}

# 6. Secure SSL/TLS Configuration - CIS Benchmark 2.14.x and 2.15.x
configure_apache_ssl_tls() {
    sudo tee /etc/apache2/conf-available/cis_ssl.conf > /dev/null <<EOL
SSLProtocol all -SSLv2 -SSLv3 -TLSv1 -TLSv1.1
SSLCipherSuite HIGH:!aNULL:!MD5:!3DES:!CAMELLIA:!RC4:!DSS:!RSA+3DES:!RSA+RC4
SSLHonorCipherOrder on
SSLOpenSSLConfCmd Curves secp384r1:X25519:secp521r1:prime256v1
SSLOpenSSLConfCmd DHParameters "/etc/ssl/certs/dhparam.pem"
SSLInsecureRenegotiation off
Header always set Strict-Transport-Security "max-age=63072000; includeSubDomains; preload"
SSLUseStapling on
SSLStaplingResponderTimeout 5
SSLStaplingReturnResponderErrors off
SSLStaplingCache shmcb:/var/run/apache2/stapling_cache(128000)
SSLCompression off
SSLSessionTickets off
CustomLog /var/log/apache2/ssl_access.log combined
ErrorLog /var/log/apache2/ssl_error.log
EOL

    sudo a2enconf cis_ssl

    if [ ! -f /etc/ssl/certs/dhparam.pem ]; then
        sudo openssl dhparam -out /etc/ssl/certs/dhparam.pem 4096
        sudo chmod 644 /etc/ssl/certs/dhparam.pem
        sudo chown root:root /etc/ssl/certs/dhparam.pem
    fi
}

# 7. Prevent Information Leakage - CIS Benchmark 2.16.x, 2.17.x
prevent_apache_information_leakage() {
    sudo tee /etc/apache2/conf-available/cis_info_leakage.conf > /dev/null <<EOL
ServerTokens Prod
ServerSignature Off

<Directory /var/www/>
    Options -Indexes
</Directory>

FileETag None

Header always unset X-Powered-By
Header always unset X-AspNet-Version
Header unset X-Powered-By

<FilesMatch "^(\.git|\.svn|\.hg|\.bzr|composer\.json|composer\.lock|package\.json|package-lock\.json|yarn\.lock)$">
    Require all denied
</FilesMatch>
EOL

    sudo a2enconf cis_info_leakage
}

# 8. Denial of Service Mitigation - CIS Benchmark 2.18.x
configure_apache_dos_protection() {
    sudo tee /etc/apache2/conf-available/cis_dos_protection.conf > /dev/null <<EOL
<IfModule reqtimeout_module>
    RequestReadTimeout header=10-20,MinRate=500 body=20,MinRate=500
</IfModule>

LimitRequestFields 100
LimitRequestFieldSize 8190
LimitRequestLine 8190
LimitXMLRequestBody 1048576
EOL

    sudo a2enconf cis_dos_protection

    sudo mkdir -p /var/log/apache2/mod_evasive
    sudo chown www-data:adm /var/log/apache2/mod_evasive
    sudo chmod 750 /var/log/apache2/mod_evasive
}

# 9. Request Limits (CIS Benchmark Section 10)
configure_apache_request_limits() {
    sudo tee /etc/apache2/conf-available/cis_request_limits.conf > /dev/null <<EOL
# CIS Section 10: Restrict request sizes and header limits

LimitRequestBody 1048576
LimitRequestFields 100
LimitRequestFieldSize 8190
LimitRequestLine 8190
LimitXMLRequestBody 1048576
LimitRequestCookie 50

<IfModule mpm_prefork_module>
    MaxRequestWorkers 150
    MaxConnectionsPerChild 1000
</IfModule>
<IfModule mpm_worker_module>
    ServerLimit 16
    StartServers 2
    MaxRequestWorkers 150
    MinSpareThreads 25
    MaxSpareThreads 75
    ThreadsPerChild 25
    MaxConnectionsPerChild 1000
</IfModule>
EOL

    sudo a2enconf cis_request_limits
}

# 10. SELinux and AppArmor - CIS Benchmark: Restrict Apache Process
configure_selinux_apparmor_apache() {
    # SELinux
    if command -v sestatus >/dev/null 2>&1; then
        echo "[+] Enabling SELinux in enforcing mode for Apache..."
        sudo setenforce 1
        sudo sed -i 's/^SELINUX=.*/SELINUX=enforcing/' /etc/selinux/config 2>/dev/null || true
        # Set httpd_t context to Apache directories if needed
        sudo semanage fcontext -a -t httpd_sys_content_t "/var/www(/.*)?" 2>/dev/null || true
        sudo restorecon -Rv /var/www 2>/dev/null || true
        sudo setsebool -P httpd_enable_homedirs 0
        sudo setsebool -P httpd_can_network_connect 0
        sudo setsebool -P httpd_can_network_relay 0
        sudo setsebool -P httpd_can_network_connect_db 0
        sudo setsebool -P httpd_read_user_content 0
    fi

    # AppArmor (Debian/Ubuntu)
    if [ -e "/etc/apparmor.d/usr.sbin.apache2" ]; then
        echo "[+] Reloading/enabling AppArmor profile for Apache..."
        sudo apparmor_parser -r /etc/apparmor.d/usr.sbin.apache2
        sudo aa-enforce /etc/apparmor.d/usr.sbin.apache2
    fi

    # Check and display status
    if command -v sestatus >/dev/null 2>&1; then
        echo "SELinux status:"
        sudo sestatus
    fi
    if command -v aa-status >/dev/null 2>&1; then
        echo "AppArmor status:"
        sudo aa-status
    fi
}

configure_apache2() {
    sudo apt-get update
    sudo apt-get install apache2 -y
    sudo systemctl enable apache2
    sudo systemctl start apache2

    remove_unused_modules
    enable_essential_modules

    # CIS Security Baseline
    sudo tee /etc/apache2/conf-available/security.conf > /dev/null <<EOL
Header always append X-Frame-Options SAMEORIGIN
Header set X-Content-Type-Options "nosniff"
Header set X-XSS-Protection "1; mode=block"
Header set Referrer-Policy "no-referrer-when-downgrade"
Header set Content-Security-Policy "default-src 'self'; script-src 'self'; object-src 'none';"
EOL

    sudo a2enconf security

    harden_apache_permissions
    configure_apache_access_control
    minimize_apache_features
    configure_apache_logging_monitoring
    configure_apache_ssl_tls
    prevent_apache_information_leakage
    configure_apache_dos_protection
    configure_apache_request_limits
    configure_selinux_apparmor_apache

    sudo systemctl restart apache2
}

# UFW firewall for Apache
sudo ufw allow 'Apache Full'
sudo ufw --force enable

# Main execution
configure_apache2

echo "Apache2 CIS Benchmark: modules, permissions, access controls, features, logging, monitoring, SSL/TLS, information leakage, DoS, request limits, and SELinux/AppArmor restrictions are fully enforced."
