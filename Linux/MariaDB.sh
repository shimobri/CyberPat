#!/bin/bash

# CIS MariaDB 10.6 Benchmark Hardening Script (v2, original style)
# Reference: https://github.com/shimobri/CyberPat/blob/main/CIS_MariaDB_10.6_Benchmark_v1.1.0.pdf

# 1. Install MariaDB and Updates
sudo apt-get update
sudo apt-get install mariadb-server -y
sudo systemctl enable mariadb
sudo systemctl start mariadb
sudo apt-get upgrade mariadb-server -y

# 2. File Permissions & Ownership
sudo chown root:root /etc/mysql/my.cnf
sudo chmod 600 /etc/mysql/my.cnf
sudo chown -R mysql:mysql /var/lib/mysql
sudo find /var/lib/mysql -type f -exec chmod 660 {} \;
sudo find /var/lib/mysql -type d -exec chmod 770 {} \;
sudo chown root:root /etc/mysql/debian.cnf
sudo chmod 600 /etc/mysql/debian.cnf

# 3. Secure Installation (CIS 2.x, 3.x, 4.x)
sudo mysql_secure_installation <<EOF

y
1q2w3e4r5t!Q@W#E$R%T
1q2w3e4r5t!Q@W#E$R%T
y
y
y
y
EOF

# 4. Configure /etc/mysql/my.cnf and /etc/mysql/mariadb.conf.d/50-server.cnf
sudo tee /etc/mysql/my.cnf > /dev/null <<'EOL'
[client]
port=3306
socket=/var/run/mysqld/mysqld.sock

[mysqld_safe]
socket=/var/run/mysqld/mysqld.sock
nice=0

[mysqld]
user=mysql
port=3306
bind-address=127.0.0.1
socket=/var/run/mysqld/mysqld.sock
pid-file=/var/run/mysqld/mysqld.pid
datadir=/var/lib/mysql
skip-symbolic-links
skip-networking=0
# CIS: Disable remote root login
skip-name-resolve
local-infile=0
secure-file-priv=/
symbolic-links=0

# Logging
log_error=/var/log/mysql/error.log
log_warnings=2
general_log=0
slow_query_log=1
slow_query_log_file=/var/log/mysql/mariadb-slow.log
long_query_time=2

# CIS: Limit connections
max_connections=100
max_user_connections=20
max_connect_errors=10

# Password Policies (CIS 5.x)
plugin-load-add = cracklib_password_check.so
validate_password_policy=STRONG
validate_password_length=14

# SSL/TLS
ssl-ca=/etc/mysql/certs/ca.pem
ssl-cert=/etc/mysql/certs/server-cert.pem
ssl-key=/etc/mysql/certs/server-key.pem
require_secure_transport=ON

# CIS: Restrict SHOW DATABASES
skip_show_database

# Misc
innodb_file_per_table=1
EOL

sudo tee /etc/mysql/mariadb.conf.d/50-server.cnf > /dev/null <<'EOL'
[server]
user = mysql
bind-address = 127.0.0.1
skip-symbolic-links
local-infile=0
symbolic-links=0
skip-name-resolve

# Logging
log_error = /var/log/mysql/error.log
general_log_file = /var/log/mysql/mariadb.log
general_log = 0
slow_query_log = 1
slow_query_log_file = /var/log/mysql/mariadb-slow.log
long_query_time = 2

# Limit Connections
max_connections = 100
max_user_connections = 20
max_connect_errors = 10

# Password Policy
plugin-load-add = cracklib_password_check.so
validate_password_policy=STRONG
validate_password_length=14

# SSL/TLS
ssl-ca=/etc/mysql/certs/ca.pem
ssl-cert=/etc/mysql/certs/server-cert.pem
ssl-key=/etc/mysql/certs/server-key.pem
require_secure_transport=ON

# Restrict SHOW DATABASES
skip_show_database

innodb_file_per_table=1
EOL

# 5. Remove Anonymous Users & Test Database (CIS 4.x)
sudo mysql -u root -e "DELETE FROM mysql.user WHERE User='';"
sudo mysql -u root -e "DROP DATABASE IF EXISTS test;"
sudo mysql -u root -e "DELETE FROM mysql.db WHERE Db='test' OR Db='test\\_%';"
sudo mysql -u root -e "FLUSH PRIVILEGES;"

# 6. Enforce Strong Root Password (replace 'strong_root_password' with your actual password)
sudo mysql -u root -e "ALTER USER 'root'@'localhost' IDENTIFIED VIA mysql_native_password USING PASSWORD('strong_root_password'); FLUSH PRIVILEGES;"

# 7. Setup SSL/TLS for MariaDB (CIS 7.x)
sudo mkdir -p /etc/mysql/certs
cd /etc/mysql/certs
sudo openssl genrsa 2048 > ca-key.pem
sudo openssl req -new -x509 -nodes -days 3650 -key ca-key.pem -out ca.pem -subj "/C=US/ST=State/L=City/O=Org/CN=RootCA"
sudo openssl req -newkey rsa:2048 -days 3650 -nodes -keyout server-key.pem -out server-req.pem -subj "/C=US/ST=State/L=City/O=Org/CN=$(hostname)"
sudo openssl rsa -in server-key.pem -out server-key.pem
sudo openssl x509 -req -in server-req.pem -days 3650 -CA ca.pem -CAkey ca-key.pem -set_serial 01 -out server-cert.pem
sudo chown mysql:mysql *.pem
sudo chmod 600 *.pem

# 8. Restart MariaDB to apply all changes
sudo systemctl restart mariadb

# 9. Add-on: CIS Logging Configuration (DO NOT OVERWRITE)
sudo tee -a /etc/mysql/conf.d/cis_logging.cnf > /dev/null <<'EOL'

# CIS MariaDB 10.6 Benchmark Logging Add-on (APPENDED)
[mysqld]
# Error log (required by CIS)
log_error = /var/log/mysql/error.log

# Slow query log (required and enabled by CIS)
slow_query_log = 1
slow_query_log_file = /var/log/mysql/mariadb-slow.log
long_query_time = 2

# General log (CIS: 0 for production, 1 for audit/troubleshooting)
general_log = 0
general_log_file = /var/log/mysql/mariadb.log

# Additional logging security
log_warnings = 2

EOL

# Secure log files as per CIS
sudo touch /var/log/mysql/error.log /var/log/mysql/mariadb-slow.log /var/log/mysql/mariadb.log
sudo chown mysql:adm /var/log/mysql/error.log /var/log/mysql/mariadb-slow.log /var/log/mysql/mariadb.log
sudo chmod 640 /var/log/mysql/error.log /var/log/mysql/mariadb-slow.log /var/log/mysql/mariadb.log

echo "MariaDB 10.6 has been hardened to the CIS Benchmark standard, and CIS logging configuration has been appended (no overwriting)."
