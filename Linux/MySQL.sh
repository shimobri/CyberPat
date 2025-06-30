#!/bin/bash

# CIS Oracle MySQL Community Server 5.6 Benchmark Hardening Script
# Focus: OS Config, Backup/DR, File Permissions, MySQL Permissions, Auditing/Logging, Auth, Network, Replication

set -e

#############################
# 1. OS Level Configuration #
#############################
sudo apt-get update
sudo apt-get install mysql-server -y
sudo systemctl enable mysql
sudo systemctl start mysql
sudo timedatectl set-ntp true

# File & Directory Permission Hardening
sudo chown -R mysql:mysql /etc/mysql
sudo chmod 750 /etc/mysql
sudo chmod 640 /etc/mysql/my.cnf /etc/mysql/mysql.conf.d/mysqld.cnf 2>/dev/null || true
sudo chown -R mysql:mysql /var/lib/mysql
sudo find /var/lib/mysql -type f -exec chmod 660 {} \;
sudo find /var/lib/mysql -type d -exec chmod 770 {} \;
sudo find /var/lib/mysql /etc/mysql -type f -perm -002 -exec chmod o-w {} \;

# Remove dangerous files
sudo rm -rf /var/lib/mysql/test /var/lib/mysql/performance_schema 2>/dev/null || true

###################################
# 2. Backup and Disaster Recovery #
###################################
sudo mkdir -p /var/backups/mysql
sudo chown mysql:root /var/backups/mysql
sudo chmod 770 /var/backups/mysql

sudo tee /usr/local/bin/mysql_cis_backup.sh > /dev/null <<'EOS'
#!/bin/bash
BACKUP_DIR="/var/backups/mysql"
DATE=$(date +"%Y-%m-%d_%H-%M-%S")
mysqldump --all-databases --routines --events --triggers --single-transaction --flush-logs --master-data=2 --user=root --password='1q2w3e4r5t!Q@W#E$R%T' > "$BACKUP_DIR/mysql_backup_$DATE.sql"
chmod 600 "$BACKUP_DIR/mysql_backup_$DATE.sql"
EOS
sudo chmod 700 /usr/local/bin/mysql_cis_backup.sh

# Daily backup cron job
if ! sudo crontab -l | grep -q 'mysql_cis_backup.sh'; then
    (sudo crontab -l 2>/dev/null; echo "0 3 * * * /usr/local/bin/mysql_cis_backup.sh") | sudo crontab -
fi

#########################################
# 3. File Permission and Ownership      #
# (Reiterated above for configs & data) #
#########################################
sudo chown -R mysql:mysql /etc/mysql
sudo chmod 750 /etc/mysql
sudo chmod 640 /etc/mysql/my.cnf /etc/mysql/mysql.conf.d/mysqld.cnf 2>/dev/null || true
sudo chown -R mysql:mysql /var/lib/mysql
sudo find /var/lib/mysql -type f -exec chmod 660 {} \;
sudo find /var/lib/mysql -type d -exec chmod 770 {} \;

##########################
# 4. MySQL Permissions   #
##########################
sudo mysql -u root <<EOSQL
DELETE FROM mysql.user WHERE User='';
DROP DATABASE IF EXISTS test;
DELETE FROM mysql.db WHERE Db='test' OR Db='test\\_%';
DELETE FROM mysql.user WHERE User='root' AND Host NOT IN ('localhost', '127.0.0.1', '::1');
FLUSH PRIVILEGES;
EOSQL

# Principle of Least Privilege: Example limited user
sudo mysql -u root -e "CREATE USER IF NOT EXISTS 'limited_user'@'localhost' IDENTIFIED BY '1q2w3e4r5t!Q@W#E$R%T';"
sudo mysql -u root -e "GRANT SELECT, INSERT, UPDATE, DELETE ON *.* TO 'limited_user'@'localhost';"
sudo mysql -u root -e "FLUSH PRIVILEGES;"

##############################
# 5. Auditing and Logging    #
##############################
sudo tee -a /etc/mysql/mysql.conf.d/mysqld.cnf > /dev/null <<'EOL'

# CIS Logging and Auditing Add-on
general_log = 1
general_log_file = /var/log/mysql/mysql.log
log_error = /var/log/mysql/error.log
slow_query_log = 1
slow_query_log_file = /var/log/mysql/mysql-slow.log
long_query_time = 2
log_warnings = 2
EOL

sudo touch /var/log/mysql/mysql.log /var/log/mysql/mysql-slow.log /var/log/mysql/error.log
sudo chown mysql:adm /var/log/mysql/mysql.log /var/log/mysql/mysql-slow.log /var/log/mysql/error.log
sudo chmod 640 /var/log/mysql/mysql.log /var/log/mysql/mysql-slow.log /var/log/mysql/error.log

# Log rotation for MySQL logs
sudo tee /etc/logrotate.d/mysql <<EOL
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
# 6. Authentication & Passwords  #
##################################
sudo mysql -u root <<EOSQL
INSTALL PLUGIN validate_password SONAME 'validate_password.so';
SET GLOBAL validate_password_policy=STRONG;
SET GLOBAL validate_password_length=14;
EOSQL

sudo mysql -u root -e "ALTER USER 'root'@'localhost' IDENTIFIED BY '1q2w3e4r5t!Q@W#E$R%T'; FLUSH PRIVILEGES;"

##################
# 7. Network     #
##################
sudo sed -i 's/^bind-address.*/bind-address = 127.0.0.1/' /etc/mysql/mysql.conf.d/mysqld.cnf
sudo sed -i '/^\[mysqld\]/a skip-symbolic-links\nskip-show-database\nlocal-infile=0\nskip-name-resolve\nsecure-file-priv="/var/lib/mysql-files"\n' /etc/mysql/mysql.conf.d/mysqld.cnf

# Firewall: only allow local socket for MySQL
sudo ufw allow from 127.0.0.1 to any port 3306
sudo ufw deny 3306/tcp
sudo ufw --force enable

#################
# 8. Replication#
#################
sudo mysql -u root <<EOSQL
CREATE USER IF NOT EXISTS 'replica_user'@'%' IDENTIFIED BY '1q2w3e4r5t!Q@W#E$R%T';
GRANT REPLICATION SLAVE ON *.* TO 'replica_user'@'%';
FLUSH PRIVILEGES;
EOSQL

sudo tee -a /etc/mysql/mysql.conf.d/mysqld.cnf > /dev/null <<'EOL'

# Replication and Binlog security
server-id = 1
log_bin = /var/log/mysql/mysql-bin.log
binlog_format = ROW
sync_binlog = 1
expire_logs_days = 7
EOL

sudo touch /var/log/mysql/mysql-bin.log
sudo chown mysql:adm /var/log/mysql/mysql-bin.log
sudo chmod 640 /var/log/mysql/mysql-bin.log

############################
# 9. Restart MySQL Service #
############################
sudo systemctl restart mysql

echo "MySQL 5.6 hardened per CIS Benchmark."
echo "Set/change all placeholder passwords before use!"
echo "Backups: see /usr/local/bin/mysql_cis_backup.sh. Replication, auditing/logging, perms, network, authentication, and DR ready."
