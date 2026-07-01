#!/bin/bash
# CIS Docker Benchmark hardening
# REWRITTEN - see notes at bottom. The original had a daemon.json key that
# does not exist, which would have stopped the Docker daemon from starting
# at all.

set -uo pipefail

echo "==[ CIS Docker Benchmark Hardening ]=="

#############################################
# 1. Host configuration
#############################################
echo "--[ 1. Host configuration ]--"
uname -r

getent group docker >/dev/null || sudo groupadd docker

echo "[NOTE] Current docker group members (review and trim manually if needed):"
getent group docker

sudo apt-get update
sudo apt-get install -y auditd
sudo systemctl enable auditd
sudo systemctl start auditd

#############################################
# 2. General configuration
#############################################
echo "--[ 2. General configuration ]--"
sudo apt-get install -y apt-transport-https ca-certificates curl gnupg lsb-release

# FIX: `apt-key add` is deprecated/removed on modern Ubuntu/Mint. Using the
# current keyring method instead.
sudo install -m 0755 -d /etc/apt/keyrings
if [ ! -f /etc/apt/keyrings/docker.gpg ]; then
    curl -fsSL https://download.docker.com/linux/ubuntu/gpg | sudo gpg --dearmor -o /etc/apt/keyrings/docker.gpg
    sudo chmod a+r /etc/apt/keyrings/docker.gpg
fi

UBUNTU_CODENAME_FOR_DOCKER=$(. /etc/os-release && echo "${UBUNTU_CODENAME:-$VERSION_CODENAME}")
echo \
  "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.gpg] https://download.docker.com/linux/ubuntu \
  ${UBUNTU_CODENAME_FOR_DOCKER} stable" | sudo tee /etc/apt/sources.list.d/docker.list > /dev/null

sudo apt-get update
sudo apt-get install -y docker-ce docker-ce-cli containerd.io
sudo apt-get upgrade -y docker-ce docker-ce-cli containerd.io

sudo systemctl enable docker

#############################################
# 3. Docker daemon configuration
#############################################
echo "--[ 3. Docker daemon configuration ]--"
sudo mkdir -p /etc/docker


sudo tee /etc/docker/daemon.json > /dev/null <<'EOL'
{
  "icc": false,
  "no-new-privileges": true,
  "live-restore": true,
  "log-driver": "json-file",
  "log-opts": {
    "max-size": "10m",
    "max-file": "3"
  },
  "userland-proxy": false
}
EOL

sudo chown root:root /etc/docker/daemon.json
sudo chmod 644 /etc/docker/daemon.json

# FIX: systemd override previously duplicated --userns-remap from
# daemon.json (conflict, see above) and the seccomp custom profile is gone
# (see above) -- this override now only sets things that AREN'T also in
# daemon.json.
sudo mkdir -p /etc/systemd/system/docker.service.d
sudo tee /etc/systemd/system/docker.service.d/10-cis.conf > /dev/null <<'EOL'
[Service]
ExecStart=
ExecStart=/usr/bin/dockerd --host=unix:///var/run/docker.sock --log-level=info --default-ulimit nofile=1024:4096
EOL

#############################################
# 4. Images / build files
#############################################
echo "--[ 4. Container images and build files ]--"
echo "[MANUAL] Review Dockerfiles: use COPY not ADD, avoid unnecessary packages, only pull from trusted registries."
# FIX: original just did `export DOCKER_CONTENT_TRUST=1` in the script's own
# shell -- that variable dies the moment the script exits and does nothing
# persistent. Put it where it actually sticks for future shells if you want
# it enforced system-wide.
if ! grep -q "DOCKER_CONTENT_TRUST" /etc/environment 2>/dev/null; then
    echo "DOCKER_CONTENT_TRUST=1" | sudo tee -a /etc/environment > /dev/null
fi

#############################################
# 5. Container runtime configuration
#############################################
echo "--[ 5. Container runtime configuration ]--"
echo "[MANUAL] Launch containers with: --read-only --security-opt=no-new-privileges:true --user <uid> --cap-drop=ALL"
echo "[MANUAL] Never run containers with --privileged or mount /var/run/docker.sock into a container."

#############################################
# 6. Docker operation security
#############################################
echo "--[ 6. Docker operation security ]--"
sudo mkdir -p /etc/audit/rules.d
sudo tee /etc/audit/rules.d/docker-cis.rules > /dev/null <<'AUDIT'
-w /usr/bin/dockerd -k docker
-w /usr/bin/docker -k docker
-w /etc/docker/ -p wa -k docker
-w /lib/systemd/system/docker.service -k docker
-w /lib/systemd/system/docker.socket -k docker
AUDIT
sudo augenrules --load 2>/dev/null || sudo systemctl restart auditd

sudo chown root:root /etc/docker
sudo chmod 700 /etc/docker

#############################################
# 7. Docker Swarm (only relevant if you actually use Swarm)
#############################################
echo "--[ 7. Docker Swarm ]--"
if command -v docker >/dev/null && sudo docker info 2>/dev/null | grep -q 'Swarm: active'; then
    echo "[MANUAL] Swarm is active -- ensure autolock is enabled and join tokens are rotated regularly."
fi

echo "--[ Applying changes ]--"
sudo systemctl daemon-reload
if sudo systemctl restart docker; then
    sudo chown root:docker /var/run/docker.sock 2>/dev/null
    sudo chmod 660 /var/run/docker.sock 2>/dev/null
    echo "[OK] Docker restarted with hardened config."
else
    echo "[ERROR] Docker failed to restart -- check 'journalctl -u docker' before assuming it's hardened."
fi

echo "CIS Docker benchmark hardening applied. Manual review still needed for Dockerfiles, run flags, and group membership."
