#!/bin/bash


sudo tee /etc/squid/squid.conf > /dev/null <<EOL
via off
httpd_suppress_version_string on

http_access allow all
http_access allow localhost manager
http_access deny manager
http_access allow localhost
http_access deny to_localhost
http_access deny to_linklocal
include /etc/squid/conf.d/*.conf
http_access deny all

http_port 3128
EOL

systemctl restart squid
