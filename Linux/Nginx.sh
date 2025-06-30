#!/bin/bash

# CIS NGINX Benchmark Hardening Script
# Reference: https://github.com/shimobri/CyberPat/blob/main/CIS_NGINX_Benchmark_v2.1.0.pdf

# 0. Software configuration (CIS 1.x)
sudo apt-get update
sudo apt-get install --only-upgrade nginx -y
sudo apt-get install --reinstall nginx -y
sudo systemctl enable nginx

# Audit: Ensure NGINX is the latest LTS version
nginx -v

# 1. Minimize NGINX Modules (CIS 2.x)
DYNAMIC_MODULES=(ngx_http_geoip_module ngx_http_image_filter_module ngx_http_xslt_filter_module ngx_http_perl_module ngx_http_dav_module ngx_http_flv_module ngx_http_mp4_module ngx_http_random_index_module ngx_http_secure_link_module ngx_http_degradation_module ngx_http_slice_module)
for mod in "${DYNAMIC_MODULES[@]}"; do
    if [ -f "/etc/nginx/modules-enabled/${mod}.so" ]; then
        sudo rm "/etc/nginx/modules-enabled/${mod}.so"
    fi
done

# 2. Account Security (CIS 3.x)
sudo sed -i 's/^user .*/user www-data;/' /etc/nginx/nginx.conf

# 3. Ownership and Permission (CIS 4.x)
sudo chown root:root /etc/nginx/nginx.conf
sudo chmod 600 /etc/nginx/nginx.conf
sudo chown -R root:root /etc/nginx/conf.d /etc/nginx/sites-available /etc/nginx/sites-enabled
sudo chmod -R go-rwx /etc/nginx/conf.d /etc/nginx/sites-available /etc/nginx/sites-enabled
sudo chown -R www-data:www-data /var/www/html
sudo find /var/www/html -type d -exec chmod 750 {} \;
sudo find /var/www/html -type f -exec chmod 640 {} \;

# 4. Network Configuration (CIS 5.x)
sudo ufw allow 'Nginx Full'
sudo ufw --force enable

# ----- FULL /etc/nginx/nginx.conf to CIS Benchmark Standard -----
sudo tee /etc/nginx/nginx.conf > /dev/null <<'EOL'
user www-data;
worker_processes auto;

worker_rlimit_nofile 4096;

error_log /var/log/nginx/error.log warn;
pid /run/nginx.pid;

events {
    worker_connections 1024; # CIS 10.6
    use epoll;
    multi_accept on;
}

http {
    include       /etc/nginx/mime.types;
    default_type  application/octet-stream;

    # CIS 6.1: Hide version tokens
    server_tokens off;

    # CIS 7.1, 7.2: Logging
    log_format main '$remote_addr - $remote_user [$time_local] "$request" '
                    '$status $body_bytes_sent "$http_referer" '
                    '"$http_user_agent" "$http_x_forwarded_for"';
    access_log /var/log/nginx/access.log main;
    error_log /var/log/nginx/error.log warn;

    # CIS 8.2: Restrict request sizes
    client_max_body_size 1m;
    client_body_buffer_size 128k;
    client_header_buffer_size 1k;
    large_client_header_buffers 2 1k;

    # CIS 10.5: Timeout settings
    send_timeout 10;
    keepalive_timeout 60 60;
    client_body_timeout 10;
    client_header_timeout 10;
    reset_timedout_connection on;

    # CIS 11.2: Gzip security
    gzip on;
    gzip_disable "msie6";
    gzip_vary on;
    gzip_proxied any;
    gzip_comp_level 6;
    gzip_buffers 16 8k;
    gzip_http_version 1.1;
    gzip_types text/plain text/css application/json application/javascript text/xml application/xml application/xml+rss text/javascript;

    # CIS 10.1, 10.2, 10.3, 10.4, 10.5, 10.7: Request limits
    limit_req_zone $binary_remote_addr zone=req_limit_per_ip:10m rate=10r/s;
    limit_conn_zone $binary_remote_addr zone=conn_limit_per_ip:10m;

    # CIS 8.3, 8.4: TLS/SSL (typically in server block)
    # ssl_protocols TLSv1.2 TLSv1.3;
    # ssl_ciphers 'ECDHE-ECDSA-CHACHA20-POLY1305:ECDHE-RSA-CHACHA20-POLY1305:ECDHE-RSA-AES256-GCM-SHA384:ECDHE-ECDSA-AES256-GCM-SHA384:ECDHE-RSA-AES128-GCM-SHA256:ECDHE-ECDSA-AES128-GCM-SHA256';
    # ssl_prefer_server_ciphers on;
    # ssl_session_cache shared:SSL:10m;
    # ssl_session_timeout 10m;
    # ssl_stapling on;
    # ssl_stapling_verify on;

    # CIS 9.x: Security Headers
    add_header X-Frame-Options "SAMEORIGIN" always;
    add_header X-Content-Type-Options "nosniff" always;
    add_header X-XSS-Protection "1; mode=block" always;
    add_header Referrer-Policy "no-referrer-when-downgrade" always;
    add_header Content-Security-Policy "default-src 'self'; script-src 'self'; style-src 'self'; object-src 'none';" always;
    add_header Strict-Transport-Security "max-age=63072000; includeSubDomains; preload" always;

    types_hash_max_size 2048;
    include /etc/nginx/conf.d/*.conf;
    include /etc/nginx/sites-enabled/*;
}
EOL
# ----- END FULL /etc/nginx/nginx.conf -----

# 5. Information Disclosure (CIS 6.x)
sudo rm -f /var/www/html/index.nginx-debian.html /var/www/html/index.html
sudo sed -i 's/autoindex on;/autoindex off;/' /etc/nginx/nginx.conf
sudo find /var/www/html -name '.git' -type d -exec chmod 700 {} \; -exec chown -R root:root {} \; -exec rm -rf {} \;

# 6. Logging (CIS 7.x)
sudo chmod 640 /var/log/nginx/*.log
sudo chown root:adm /var/log/nginx/*.log

# 7. TLS & SSL configuration (CIS 8.x)
sudo apt-get install openssl -y
SSL_CERT="/etc/ssl/certs/nginx-selfsigned.crt"
SSL_KEY="/etc/ssl/private/nginx-selfsigned.key"
if [ ! -f "$SSL_CERT" ] || [ ! -f "$SSL_KEY" ]; then
    sudo openssl req -x509 -nodes -days 365 -newkey rsa:4096 \
      -keyout $SSL_KEY -out $SSL_CERT \
      -subj "/C=US/ST=Denial/L=Springfield/O=Dis/CN=example.com"
    sudo chmod 600 $SSL_KEY
    sudo chmod 644 $SSL_CERT
fi

if [ ! -f /etc/ssl/certs/dhparam.pem ]; then
    sudo openssl dhparam -out /etc/ssl/certs/dhparam.pem 4096
    sudo chmod 644 /etc/ssl/certs/dhparam.pem
    sudo chown root:root /etc/ssl/certs/dhparam.pem
fi

sudo tee /etc/nginx/conf.d/ssl_cis.conf <<EOL
ssl_protocols TLSv1.2 TLSv1.3;
ssl_prefer_server_ciphers on;
ssl_ciphers 'ECDHE-ECDSA-CHACHA20-POLY1305:ECDHE-RSA-CHACHA20-POLY1305:ECDHE-RSA-AES256-GCM-SHA384:ECDHE-ECDSA-AES256-GCM-SHA384:ECDHE-RSA-AES128-GCM-SHA256:ECDHE-ECDSA-AES128-GCM-SHA256';
ssl_session_cache shared:SSL:10m;
ssl_session_timeout 10m;
ssl_stapling on;
ssl_stapling_verify on;
ssl_certificate $SSL_CERT;
ssl_certificate_key $SSL_KEY;
ssl_dhparam /etc/ssl/certs/dhparam.pem;
add_header Strict-Transport-Security "max-age=63072000; includeSubDomains; preload" always;
EOL

# 8. Access Control (CIS 9.x)
sudo tee /etc/nginx/conf.d/access_control.conf <<EOL
location ~ /\.ht {
    deny all;
}
location ~ /\.git {
    deny all;
}
location ~* (?:README|readme|LICENSE|license|install\.sh|setup\.sh)$ {
    deny all;
}
location /nginx_status {
    allow 127.0.0.1;
    deny all;
    access_log off;
}
EOL

# 9. Request Limit (CIS 10.x)
sudo tee /etc/nginx/conf.d/limit_req.conf <<EOL
limit_req_zone \$binary_remote_addr zone=default:10m rate=10r/s;
limit_conn_zone \$binary_remote_addr zone=addr:10m;
EOL

# 10. Browser Security Setting (CIS 11.x)
sudo tee /etc/nginx/conf.d/security_headers.conf <<EOL
add_header X-Frame-Options "SAMEORIGIN" always;
add_header X-Content-Type-Options "nosniff" always;
add_header X-XSS-Protection "1; mode=block" always;
add_header Referrer-Policy "no-referrer-when-downgrade" always;
add_header Content-Security-Policy "default-src 'self'; script-src 'self'; style-src 'self'; object-src 'none';" always;
EOL

# Configure a secure default server
sudo tee /etc/nginx/sites-available/default <<EOL
server {
    listen 80 default_server;
    listen [::]:80 default_server;
    server_name _;
    include /etc/nginx/conf.d/*.conf;

    location / {
        limit_req zone=default burst=20 nodelay;
        limit_conn addr 10;
        client_max_body_size 1m;
        client_body_buffer_size 128k;
        client_header_buffer_size 1k;
        large_client_header_buffers 2 1k;
        proxy_set_header Host \$host;
        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto \$scheme;
        try_files \$uri \$uri/ =404;
    }
}
EOL

sudo rm -f /etc/nginx/sites-enabled/default
sudo ln -s /etc/nginx/sites-available/default /etc/nginx/sites-enabled/default

# Reload and restart NGINX to apply changes
sudo nginx -t && sudo systemctl reload nginx

echo "NGINX has been hardened and configured to the CIS Benchmark standard. See /etc/nginx/nginx.conf for full CIS alignment."
