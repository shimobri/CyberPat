#!/bin/bash

# Function to configure MySQL
configure_mysql() {
    if systemctl is-active --quiet mysql; then
        sudo apt-get install mysql-server -y
        sudo systemctl enable mysql
        sudo systemctl start mysql
        sudo mysql_secure_installation <<EOF

y
secret_password
secret_password
y
y
y
y
EOF
    fi
}

sudo ufw allow mysql
# Main script execution
configure_mysql
