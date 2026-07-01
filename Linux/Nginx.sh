#!/bin/bash


set -uo pipefail

sudo apt-get update
sudo apt-get install -y nginx openssl
sudo apt-get install --only-upgrade -y nginx
sudo systemctl enable nginx
nginx -v

# 1. Minimize modules
DYNAMIC_MODULES=(ngx_http_geoip_module ngx_http_image_filter_module ngx_http_xslt_filter_module
  ngx_http_perl_module ngx_http_dav_module ngx_http_flv_module ngx_http_mp4_module
  ngx_http_random_index_module ngx_http_secure_link_module ngx_http_degradation_module
  ngx_http_slice_module)
for mod in "${DYNAMIC_MODULES[@]}"; do
    [ -f "/etc/nginx/modules-enabled/${mod}.so" ] && sudo rm -f "/etc/nginx/modules-enabled/${mod}.so"
done

# 2. TLS cert (self-signed; swap for a real cert if you have one for this image)
SSL_CERT="/etc/ssl/certs/nginx-selfsigned.crt"
SSL_KEY="/etc/ssl/private/nginx-selfsigned.key"
if [ ! -f "$SSL_CERT" ] || [ ! -f "$SSL_KEY" ]; then
    sudo openssl req -x509 -nodes -days 365 -newkey rsa:2048 \
      -keyout "$SSL_KEY" -out "$SSL_CERT" \
      -subj "/C=US/ST=State/L=City/O=Org/CN=$(hostname)"
    sudo chmod 600 "$SSL_KEY"
    sudo chmod 644 "$SSL_CERT"
fi

if [ ! -f /etc/ssl/certs/dhparam.pem ]; then
    echo "Generating DH params (a few seconds)..."
    sudo openssl dhparam -out /etc/ssl/certs/dhparam.pem 2048
    sudo chmod 644 /etc/ssl/certs/dhparam.pem
fi

# 3. Main nginx.conf
sudo tee /etc/nginx/nginx.conf > /dev/null <<EOL
user www-data;
worker_processes auto;
worker_rlimit_nofile 4096;

error_log /var/log/nginx/error.log warn;
pid /run/nginx.pid;

events {
    worker_connections 1024;
    multi_accept on;
}

http {
    include       /etc/nginx/mime.types;
    default_type  application/octet-stream;

    server_tokens off;

    log_format main '\$remote_addr - \$remote_user [\$time_local] "\$request" '
                    '\$status \$body_bytes_sent "\$http_referer" '
                    '"\$http_user_agent" "\$http_x_forwarded_for"';
    access_log /var/log/nginx/access.log main;

    client_max_body_size 1m;
    client_body_buffer_size 128k;
    client_header_buffer_size 1k;
    large_client_header_buffers 2 1k;

    send_timeout 10;
    keepalive_timeout 60 60;
    client_body_timeout 10;
    client_header_timeout 10;
    reset_timedout_connection on;

    gzip on;
    gzip_disable "msie6";
    gzip_vary on;
    gzip_comp_level 6;
    gzip_types text/plain text/css application/json application/javascript text/xml application/xml text/javascript;

    # FIX: original defined limit_req_zone/limit_conn_zone here under names
    # ("req_limit_per_ip"/"conn_limit_per_ip") that no server block actually
    # used -- a second, DIFFERENT pair of zone names ("default"/"addr") was
    # defined again in conf.d/limit_req.conf and THOSE were the ones
    # referenced by the site config. The zones below were pure dead weight.
    # Consolidated to a single definition, used by name in the site config.
    limit_req_zone \$binary_remote_addr zone=default:10m rate=10r/s;
    limit_conn_zone \$binary_remote_addr zone=addr:10m;

    ssl_protocols TLSv1.2 TLSv1.3;
    ssl_prefer_server_ciphers on;
    ssl_ciphers 'ECDHE-ECDSA-CHACHA20-POLY1305:ECDHE-RSA-CHACHA20-POLY1305:ECDHE-RSA-AES256-GCM-SHA384:ECDHE-ECDSA-AES256-GCM-SHA384:ECDHE-RSA-AES128-GCM-SHA256:ECDHE-ECDSA-AES128-GCM-SHA256';
    ssl_session_cache shared:SSL:10m;
    ssl_session_timeout 10m;
    ssl_dhparam /etc/ssl/certs/dhparam.pem;

    add_header X-Frame-Options "SAMEORIGIN" always;
    add_header X-Content-Type-Options "nosniff" always;
    add_header Referrer-Policy "no-referrer-when-downgrade" always;
    add_header Content-Security-Policy "default-src 'self'; script-src 'self'; style-src 'self'; object-src 'none';" always;
    add_header Strict-Transport-Security "max-age=63072000; includeSubDomains" always;

    types_hash_max_size 2048;
    include /etc/nginx/conf.d/*.conf;
    include /etc/nginx/sites-enabled/*;
}
EOL

# 4. Access-control / hidden-file blocks, split into its own conf.d file
sudo tee /etc/nginx/conf.d/access-control.conf > /dev/null <<'EOL'
server {
    listen 80 default_server;
    listen [::]:80 default_server;
    server_name _;
    return 301 https://$host$request_uri;
}
EOL


sudo rm -f /etc/nginx/sites-enabled/default
sudo tee /etc/nginx/sites-available/default > /dev/null <<EOL
server {
    listen 443 ssl default_server;
    listen [::]:443 ssl default_server;
    server_name _;

    ssl_certificate     $SSL_CERT;
    ssl_certificate_key $SSL_KEY;

    root /var/www/html;
    index index.html index.htm;

    location ~ /\.ht  { deny all; }
    location ~ /\.git { deny all; }
    location ~* (?:README|readme|LICENSE|license|install\.sh|setup\.sh)\$ { deny all; }

    location /nginx_status {
        allow 127.0.0.1;
        deny all;
        access_log off;
    }

    location / {
        limit_req zone=default burst=20 nodelay;
        limit_conn addr 10;
        try_files \$uri \$uri/ =404;
    }
}
EOL
sudo ln -sf /etc/nginx/sites-available/default /etc/nginx/sites-enabled/default

# 5. Remove default page / autoindex artifacts
sudo rm -f /var/www/html/index.nginx-debian.html
sudo find /var/www/html -name '.git' -type d -exec rm -rf {} + 2>/dev/null


sudo chown root:root /etc/nginx/nginx.conf
sudo chmod 644 /etc/nginx/nginx.conf
sudo chown -R root:root /etc/nginx/conf.d /etc/nginx/sites-available /etc/nginx/sites-enabled
sudo find /etc/nginx/conf.d /etc/nginx/sites-available /etc/nginx/sites-enabled -type f -exec chmod 644 {} \;
sudo chown -R www-data:www-data /var/www/html
sudo find /var/www/html -type d -exec chmod 750 {} \;
sudo find /var/www/html -type f -exec chmod 640 {} \;
sudo chmod 640 /var/log/nginx/*.log 2>/dev/null
sudo chown root:adm /var/log/nginx/*.log 2>/dev/null

sudo ufw allow 'Nginx Full' >/dev/null 2>&1

# 6. Validate before reloading -- never push a config you haven't tested.
if sudo nginx -t; then
    sudo systemctl reload nginx 2>/dev/null || sudo systemctl restart nginx
    echo "[OK] Nginx reloaded with hardened config."
else
    echo "[ERROR] nginx -t failed -- NOT reloading a broken config. Fix the error above first."
    exit 1
fi

echo "NGINX hardened. HTTPS is now actually live on :443 with a self-signed cert; HTTP redirects to it."

# ---------------------------------------------------------------------------
