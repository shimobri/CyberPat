#!/bin/bash

# Function to configure AppArmor
configure_apparmor() {
    sudo apt-get install apparmor -y
    sudo systemctl enable apparmor
    sudo systemctl start apparmor
    sudo aa-enforce /etc/apparmor.d/*
}

# Main script execution
configure_apparmor
