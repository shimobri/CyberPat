#!/bin/bash


set -uo pipefail

configure_samba() {

    if ! dpkg -l 2>/dev/null | grep -qw samba && [ ! -f /etc/samba/smb.conf ]; then
        echo "Samba is not installed on this box. Not installing it blindly --"
        echo "only install/harden Samba if it's actually a required service for"
        echo "this image (check the scenario README). If it IS required, run:"
        echo "  sudo apt-get install samba -y"
        echo "then re-run this script."
        return
    fi

    sudo apt-get install -y samba

    if [ -f /etc/samba/smb.conf ]; then
        sudo cp /etc/samba/smb.conf "/etc/samba/smb.conf.bak.$(date +%F_%T)"
    fi

    # Dedicated group for the writable share instead of relying on "nobody"
    getent group sambashare >/dev/null || sudo groupadd sambashare


    sudo tee /etc/samba/smb.conf > /dev/null <<'EOL'
[global]
   workgroup = WORKGROUP
   server string = Samba Server %v
   security = user
   map to guest = never
   dns proxy = no
   # FIX: SMBv1 was never disabled in the original -- it's the protocol
   # behind EternalBlue/WannaCry and basically every "why is my Samba box
   # getting owned" writeup. This is the single most important line added
   # to this file.
   server min protocol = SMB2_10
   client min protocol = SMB2_10
   server signing = mandatory
   ntlm auth = ntlmv2-only
   restrict anonymous = 2

[Public]
   path = /samba/public
   browseable = yes
   read only = yes
   guest ok = no
   force user = nobody
   force group = nogroup

[sambashare]
   comment = Samba on Ubuntu
   path = /mnt/sambashare
   read only = no
   browseable = yes
   guest ok = no
   valid users = @sambashare
   force group = sambashare
   create mask = 0660
   directory mask = 0770
EOL

    sudo mkdir -p /samba/public
    sudo chmod 0755 /samba/public
    sudo chown nobody:nogroup /samba/public

    sudo mkdir -p /mnt/sambashare
    sudo chown root:sambashare /mnt/sambashare
    sudo chmod 0770 /mnt/sambashare

    sudo chmod 644 /etc/samba/smb.conf
    sudo chown root:root /etc/samba/smb.conf

    if sudo testparm -s >/dev/null 2>&1; then
        sudo systemctl enable smbd
        sudo systemctl restart smbd
        # nmbd only matters for legacy NetBIOS name resolution/browsing --
        # enable it too if this network actually relies on that.
        sudo systemctl enable nmbd 2>/dev/null
        sudo systemctl restart nmbd 2>/dev/null
        echo "[OK] Samba restarted with hardened config."
        echo "[NOTE] 'valid users = @sambashare' means no one can write to"
        echo "       [sambashare] until you add them: sudo usermod -aG sambashare <username>"
    else
        echo "[ERROR] smb.conf failed testparm validation -- NOT restarting smbd."
        sudo testparm -s
        return 1
    fi

    sudo ufw allow samba >/dev/null 2>&1
}

configure_samba
