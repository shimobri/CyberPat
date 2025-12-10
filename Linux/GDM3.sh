#!/bin/bash

# Function to configure display managers
configure_display_managers() {
    if [ -f /etc/gdm3/custom.conf ]; then
        sudo tee /etc/gdm3/custom.conf <<EOL
[security]
DisallowTCP=true
AllowRoot=false
AllowRemoteRoot=false
AllowRemoteAutoLogin=false

[xdmcp]
Enable=false

[greeter]
IncludeAll=true
Browser=true
EOL
    fi

    if [ -f /etc/gdm3/greeter.dconf-defaults ]; then
        sudo tee /etc/gdm3/greeter.dconf-defaults <<EOL
[org/gnome/login-screen]
disable-user-list=true

[org/gnome/settings-daemon/lougins/power]
sleep-inactive-ac-timeout=1200
sleep-inactive-ac-type='suspend'
EOL

}


# Main script execution
configure_display_managers
