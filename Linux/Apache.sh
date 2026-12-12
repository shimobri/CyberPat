#!/bin/bash
# Apache2 hardening - CIS Apache HTTP Server Benchmark
# REWRITTEN - see notes at bottom for what was wrong with the original

set -uo pipefail

remove_unused_modules() {
    local UNUSED_MODULES=(
        access_compat actions alias allowmethods asis auth_basic auth_digest auth_form
        authn_anon authn_core authn_dbd authn_dbm authn_file authn_socache
        authz_dbm authz_groupfile authz_owner authz_user autoindex
        buffer cache cache_disk data dav dav_fs dav_lock deflate dialup dir dump_io
        env expires ext_filter file_cache filter headers http2 ident include info
        lbmethod_bybusyness lbmethod_byrequests lbmethod_bytraffic lbmethod_heartbeat
        logio lua macro md mime mime_magic negotiation proxy proxy_ajp proxy_balancer
        proxy_connect proxy_express proxy_fcgi proxy_fdpass proxy_ftp proxy_html
        proxy_http proxy_http2 proxy_scgi proxy_uwsgi ratelimit reflector remoteip
        reqtimeout request rewrite sed session session_cookie session_crypto session_dbd
        setenvif slotmem_plain slotmem_shm socache_dbm socache_memcache socache_shmcb
        speling status substitute suexec unique_id userdir usertrack version vhost_alias
    )
    for mod in "${UNUSED_MODULES[@]}"; do
        sudo a2dismod "$mod" >/dev/null 2>&1
    done
}

enable_essential_modules() {
    # dir, mime, setenvif, headers, log_config are needed for the directives below
    local ESSENTIAL_MODULES=(mpm_prefork authz_core authz_host dir mime setenvif headers log_config ssl reqtimeout)
    for mod in "${ESSENTIAL_MODULES[@]}"; do
        sudo a2enmod "$mod" >/dev/null 2>&1
    done
}

harden_apache_permissions() {
    local APACHE_USER="www-data"
    local APACHE_GROUP="www-data"
    local WEBROOT="/var/www/html"
    local LOGDIR="/var/log/apache2"

    sudo sed -i "s/^User .*/User ${APACHE_USER}/" /etc/apache2/apache2.conf
    sudo sed -i "s/^Group .*/Group ${APACHE_GROUP}/" /etc/apache2/apache2.conf

    sudo chown -R root:root /etc/apache2
    sudo find /etc/apache2 -type d -exec chmod 750 {} \;
    sudo find /etc/apache2 -type f -exec chmod 640 {} \;

    sudo chown -R root:root /var/www
    sudo chown -R "${APACHE_USER}:${APACHE_GROUP}" "${WEBROOT}"
    sudo find "${WEBROOT}" -type d -exec chmod 750 {} \;
    sudo find "${WEBROOT}" -type f -exec chmod 640 {} \;

    sudo chown -R root:adm "${LOGDIR}"
    sudo find "${LOGDIR}" -type d -exec chmod 750 {} \;
    sudo find "${LOGDIR}" -type f -exec chmod 640 {} \;

    if [ -d "/etc/ssl/private" ]; then
        sudo find /etc/ssl/private -maxdepth 1 -type f -exec chown root:root {} \; -exec chmod 600 {} \;
    fi

    sudo find /etc/apache2 -type f \( -name "*.bak" -o -name "*.old" -o -name "*.orig" -o -name "*.save" \) -exec chmod 600 {} \;
    sudo find "${WEBROOT}" -name ".htaccess" -delete
}


configure_apache_access_control() {
    sudo tee /etc/apache2/conf-available/cis-access-control.conf > /dev/null <<'EOL'
<Directory />
    AllowOverride None
    Require all denied
    Options -Indexes -Includes -FollowSymLinks
</Directory>

<Directory /var/www/>
    AllowOverride None
    Require all granted
    Options -Indexes -Includes -ExecCGI -MultiViews -FollowSymLinks
</Directory>

<Location /server-status>
    Require local
</Location>
<Location /server-info>
    Require local
</Location>

TraceEnable Off
ServerSignature Off
ServerTokens Prod
FileETag None
EOL
    sudo a2enconf cis-access-control >/dev/null 2>&1
    sudo find /var/www -name ".htaccess" -delete
    sudo find /var/www -name ".htpasswd" -delete
}

minimize_apache_features() {
    sudo a2dismod cgi >/dev/null 2>&1
    sudo a2dismod cgid >/dev/null 2>&1
    sudo a2dismod include >/dev/null 2>&1
}

configure_apache_security_headers() {
    sudo tee /etc/apache2/conf-available/cis-security-headers.conf > /dev/null <<'EOL'
Header always append X-Frame-Options SAMEORIGIN
Header always set X-Content-Type-Options "nosniff"
Header always set Referrer-Policy "no-referrer-when-downgrade"
Header always set Content-Security-Policy "default-src 'self'; script-src 'self'; object-src 'none';"
EOL
    sudo a2enconf cis-security-headers >/dev/null 2>&1
}

configure_apache_dos_protection() {
    sudo tee /etc/apache2/conf-available/cis-dos-protection.conf > /dev/null <<'EOL'
<IfModule reqtimeout_module>
    RequestReadTimeout header=10-20,MinRate=500 body=20,MinRate=500
</IfModule>

LimitRequestFields 100
LimitRequestFieldSize 8190
LimitRequestLine 8190
LimitRequestBody 1048576
LimitXMLRequestBody 1048576

<IfModule mpm_prefork_module>
    MaxRequestWorkers 150
    MaxConnectionsPerChild 1000
</IfModule>
EOL
    sudo a2enconf cis-dos-protection >/dev/null 2>&1
}


configure_apparmor_apache() {
    if [ -e "/etc/apparmor.d/usr.sbin.apache2" ]; then
        sudo apparmor_parser -r /etc/apparmor.d/usr.sbin.apache2 2>/dev/null
        sudo aa-enforce /etc/apparmor.d/usr.sbin.apache2 2>/dev/null
    fi
}

configure_apache2() {
    sudo apt-get update
    sudo apt-get install -y apache2

    remove_unused_modules
    echo "stage 1"
    enable_essential_modules
    echo "stage 2"
    harden_apache_permissions
    echo "stage 3"
    configure_apache_access_control
    echo "stage 4"
    minimize_apache_features
    echo "stage 5"
    configure_apache_security_headers
    echo "stage 6"
    configure_apache_dos_protection
    echo "stage 7"
    configure_apparmor_apache

    sudo systemctl enable apache2

    # FIX: always check config syntax before (re)starting. The old script
    # would blindly restart and just leave apache2 dead if any of the conf
    # files above had a typo -- you'd lose the whole web service silently.
    if sudo apache2ctl configtest 2>&1 | grep -q "Syntax OK"; then
        sudo systemctl restart apache2
        echo "[OK] Apache restarted successfully."
    else
        echo "[ERROR] Apache config test FAILED -- not restarting a broken config."
        sudo apache2ctl configtest
    fi
}

sudo ufw allow 'Apache Full' >/dev/null 2>&1

configure_apache2
