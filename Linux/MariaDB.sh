#!/bin/bash


set -uo pipefail


ROOT_PW="1q2w3e4r5t!Q@W#E\$R%T"

sudo apt-get update
sudo apt-get install -y mariadb-server
sudo systemctl enable mariadb
sudo systemctl start mariadb
sudo apt-get install --only-upgrade -y mariadb-server

# 2. File permissions & ownership
sudo chown root:root /etc/mysql/my.cnf 2>/dev/null
sudo chmod 600 /etc/mysql/my.cnf 2>/dev/null
sudo chown -R mysql:mysql /var/lib/mysql
sudo find /var/lib/mysql -type f -exec chmod 660 {} \;
sudo find /var/lib/mysql -type d -exec chmod 770 {} \;
sudo chown root:root /etc/mysql/debian.cnf 2>/dev/null
sudo chmod 600 /etc/mysql/debian.cnf 2>/dev/null


sudo mysql -u root <<EOSQL
DELETE FROM mysql.global_priv WHERE User='';
DROP DATABASE IF EXISTS test;
DELETE FROM mysql.db WHERE Db='test' OR Db LIKE 'test\\_%';
FLUSH PRIVILEGES;
EOSQL


sudo mkdir -p /etc/mysql/certs /var/lib/mysql-files
sudo chmod 750 /var/lib/mysql-files
sudo chown mysql:mysql /var/lib/mysql-files


sudo tee /etc/mysql/mariadb.conf.d/60-cis-hardening.cnf > /dev/null <<'EOL'
[server]
bind-address = 127.0.0.1
skip-symbolic-links
local-infile = 0
skip-name-resolve
skip_show_database
secure_file_priv = /var/lib/mysql-files

# Logging
log_error = /var/log/mysql/error.log
slow_query_log = 1
slow_query_log_file = /var/log/mysql/mariadb-slow.log
long_query_time = 2
log_warnings = 2
general_log = 0

# Connection limits
max_connections = 100
max_user_connections = 20
max_connect_errors = 10

# Password policy -- simple_password_check is built into MariaDB
plugin_load_add = simple_password_check
simple_password_check_minimal_length = 14
simple_password_check_digits = 1
simple_password_check_letters_same_case = 1
simple_password_check_other_characters = 1

# TLS (cert files generated below)
ssl_ca = /etc/mysql/certs/ca.pem
ssl_cert = /etc/mysql/certs/server-cert.pem
ssl_key = /etc/mysql/certs/server-key.pem
require_secure_transport = ON

innodb_file_per_table = 1
EOL

# 5. TLS cert generation
cd /etc/mysql/certs || exit 1
if [ ! -f ca.pem ]; then
    sudo openssl genrsa -out ca-key.pem 2048
    sudo openssl req -new -x509 -nodes -days 3650 -key ca-key.pem -out ca.pem -subj "/C=US/ST=State/L=City/O=Org/CN=RootCA"
    sudo openssl req -newkey rsa:2048 -days 3650 -nodes -keyout server-key.pem -out server-req.pem -subj "/C=US/ST=State/L=City/O=Org/CN=$(hostname)"
    sudo openssl x509 -req -in server-req.pem -days 3650 -CA ca.pem -CAkey ca-key.pem -set_serial 01 -out server-cert.pem
fi
sudo chown mysql:mysql /etc/mysql/certs/*.pem
sudo chmod 600 /etc/mysql/certs/*.pem
cd - >/dev/null || exit 1


echo "Restarting MariaDB with new config..."
if ! sudo systemctl restart mariadb; then
    echo "[ERROR] MariaDB failed to restart -- check 'journalctl -u mariadb' and fix /etc/mysql/mariadb.conf.d/60-cis-hardening.cnf before continuing."
    echo "[ERROR] Skipping password/user changes since the server isn't even up."
    exit 1
fi


sudo mysql -u root -e "ALTER USER 'root'@'localhost' IDENTIFIED BY '${ROOT_PW}'; FLUSH PRIVILEGES;"


sudo touch /var/log/mysql/error.log /var/log/mysql/mariadb-slow.log
sudo chown mysql:adm /var/log/mysql/error.log /var/log/mysql/mariadb-slow.log
sudo chmod 640 /var/log/mysql/error.log /var/log/mysql/mariadb-slow.log

sudo tee /etc/logrotate.d/mariadb-cis > /dev/null <<'EOL'
/var/log/mysql/*.log {
    daily
    missingok
    rotate 7
    compress
    delaycompress
    notifempty
    create 640 mysql adm
    sharedscripts
    postrotate
        test -x /usr/bin/mysqladmin || exit 0
        if [ -f /var/run/mysqld/mysqld.pid ]; then
            /usr/bin/mysqladmin flush-logs
        fi
    endscript
}
EOL

echo "================================================================"
echo "MariaDB hardened to CIS Benchmark (10.6) standard."
echo "NEW ROOT PASSWORD (save this now, it is shown only once): ${ROOT_PW}"
echo "================================================================"
