#!/bin/bash


sudo tee -a /etc/squid/squid.conf > /dev/null <<EOL
via off
httpd_suppres
EOL
