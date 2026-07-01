#!/bin/bash

set -uo pipefail

ROOT_PW=$(openssl rand -base64 18)
APP_PW=$(openssl rand -base64 18)

#############################
# 1. OS-level configuration
#############################
sudo apt-get update
sudo apt-get install -y mysql-server
sudo systemctl enable mysql
sudo systemctl start mysql
sudo timedatectl set-ntp true


CNF_FILE="/etc/mysql/mysql.conf.d/mysqld.cnf"
[ -f "$CNF_FILE" ] || CNF_FILE="/etc/mysql/my.cnf"

sudo chown -R mysql:mysql /etc/mysql
sudo chmod 750 /etc/mysql
sudo chmod 640 "$CNF_FILE" 2>/dev/null
sudo chown -R mysql:mysql /var/lib/mysql
sudo find /var/lib/mysql -type f -exec chmod 660 {} \;
sudo find /var/lib/mysql -type d -exec chmod 770 {} \;

echo "(Not touching performance_schema -- it's a system database, not test data.)"

###################################
# 2. Backup and disaster recovery
###################################
sudo mkdir -p /var/backups/mysql
sudo chown mysql:root /var/backups/mysql
sudo chmod 770 /var/backups/mysql


sudo install -m 600 -o root -g root /dev/null /root/.mysql_backup.cnf
sudo tee /root/.mysql_backup.cnf > /dev/null <<EOL
[client]
user=root
password=${ROOT_PW}
EOL

sudo tee /usr/local/bin/mysql_cis_backup.sh > /dev/null <<'EOS'
#!/bin/bash
BACKUP_DIR="/var/backups/mysql"
DATE=$(date +"%Y-%m-%d_%H-%M-%S")
mysqldump --defaults-extra-file=/root/.mysql_backup.cnf \
  --all-databases --routines --events --triggers --single-transaction --flush-logs \
  > "$BACKUP_DIR/mysql_backup_$DATE.sql"
chmod 600 "$BACKUP_DIR/mysql_backup_$DATE.sql"
# Keep the last 14 days only
find "$BACKUP_DIR" -name "mysql_backup_*.sql" -mtime +14 -delete
EOS
sudo chmod 700 /usr/local/bin/mysql_cis_backup.sh
sudo chown root:root /usr/local/bin/mysql_cis_backup.sh

if ! sudo crontab -l 2>/dev/null | grep -q 'mysql_cis_backup.sh'; then
    (sudo crontab -l 2>/dev/null; echo "0 3 * * * /usr/local/bin/mysql_cis_backup.sh") | sudo crontab -
fi

##########################
# 3. MySQL permissions
##########################
sudo mysql -u root <<'EOSQL'
DELETE FROM mysql.user WHERE User='';
DROP DATABASE IF EXISTS test;
DELETE FROM mysql.db WHERE Db='test' OR Db LIKE 'test\\_%';
DELETE FROM mysql.user WHERE User='root' AND Host NOT IN ('localhost', '127.0.0.1', '::1');
FLUSH PRIVILEGES;
EOSQL


##############################
# 5. Auditing and logging
##############################
if ! sudo grep -q "CIS Logging and Auditing Add-on" "$CNF_FILE" 2>/dev/null; then
sudo tee -a "$CNF_FILE" > /dev/null <<'EOL'

# CIS Logging and Auditing Add-on
[mysqld]
general_log = 0
general_log_file = /var/log/mysql/mysql.log
log_error = /var/log/mysql/error.log
slow_query_log = 1
slow_query_log_file = /var/log/mysql/mysql-slow.log
long_query_time = 2
log_warnings = 2
EOL
fi

sudo touch /var/log/mysql/mysql.log /var/log/mysql/mysql-slow.log /var/log/mysql/error.log
sudo chown mysql:adm /var/log/mysql/mysql.log /var/log/mysql/mysql-slow.log /var/log/mysql/error.log
sudo chmod 640 /var/log/mysql/mysql.log /var/log/mysql/mysql-slow.log /var/log/mysql/error.log

sudo tee /etc/logrotate.d/mysql-cis > /dev/null <<'EOL'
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

##################################
# 6. Network
##################################
if ! sudo grep -q "^bind-address" "$CNF_FILE" 2>/dev/null; then
    echo "bind-address = 127.0.0.1" | sudo tee -a "$CNF_FILE" > /dev/null
else
    sudo sed -i 's/^bind-address.*/bind-address = 127.0.0.1/' "$CNF_FILE"
fi


sudo mkdir -p /var/lib/mysql-files
sudo chown mysql:mysql /var/lib/mysql-files
sudo chmod 750 /var/lib/mysql-files

if ! sudo grep -q "CIS network hardening" "$CNF_FILE" 2>/dev/null; then
sudo tee -a "$CNF_FILE" > /dev/null <<'EOL'

# CIS network hardening
[mysqld]
skip-symbolic-links
local-infile=0
skip-name-resolve
secure_file_priv=/var/lib/mysql-files
EOL
fi

# UFW: local-only access for the DB port
sudo ufw allow from 127.0.0.1 to any port 3306 >/dev/null 2>&1

##################################
# 7. Password policy
##################################
sudo mysql -u root -e \
  "INSTALL COMPONENT 'file://component_validate_password';" 2>/dev/null || true
sudo mysql -u root <<EOSQL
SET PERSIST validate_password.policy = STRONG;
SET PERSIST validate_password.length = 14;
EOSQL

sudo mysql -u root -e "ALTER USER 'root'@'localhost' IDENTIFIED BY '${ROOT_PW}'; FLUSH PRIVILEGES;"
sudo sed -i "s/^password=.*/password=${ROOT_PW}/" /root/.mysql_backup.cnf

##################################
# 8. Restart and verify
##################################
echo "Restarting MySQL..."
if sudo systemctl restart mysql; then
    echo "[OK] MySQL restarted successfully."
else
    echo "[ERROR] MySQL failed to restart -- check 'journalctl -u mysql' before assuming any of this took effect."
    exit 1
fi

echo "================================================================"
echo "MySQL hardened per CIS Benchmark."
echo "NEW ROOT PASSWORD (save this now, shown only once): ${ROOT_PW}"
echo "Backup script: /usr/local/bin/mysql_cis_backup.sh (daily via cron, 14-day retention)"
echo "================================================================"
