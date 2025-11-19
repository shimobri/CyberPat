#!/bin/bash


set -euo pipefall
touch script_log.txt
touch script_warning.txt

log_message() {
  echo "$1" >> "script_log.txt"
}
log_warning() {
  echo "$1" >> "script_warning.txt"
}

################# Updates ############################
sudo apt update -y && sudo apt upgrade -y && sudo apt dist-upgrade -y && sudo apt full-upgrade -y &>> script_log.txt
log_message "APT Updated"

################## CIS 1.1.1 #########################
KERNEL_FS_MODULES = (
  cramfs freevxfs hfs hfsplus overlay squashfs udf usb-storage
)
log_message "CIS 1.1.1 Processing"

for MOD in "${KERNEL_FS_MODULES[@]}"; do 
  echo "install $MOD /bin/true" | sudo tee "/etc/modprobe.d/cis-$MOD.conf" >/dev/null
  sudo modprobe -r "$MOD" 2>/dev/null || true
done

############## CIS 1.1.2 ###########################
declare -A PART_OPTS = (
  ["/tmp"] = "nodev,nosuid,noexec"
  ["/dev/shm"] = "nodev,nosuid,noexec"
  ["/home"] = "nodev"
  ["/var"] = "nodev"
  ["/var/tmp"] = "nodev,nosuid,noexec"
  ["/var/log"] = "nodev"
  ["/var/log/audit"] = "nodev"  
)
log_message "CIS 1.1.2 Processing"
for PART in "${!PART_OPTS[@]}"; do
  if grep -E "\s$PART\s" /etc/fstab | grep -vq "${PART_OPTS[$PART]}"; then
    log_warning "$PART is not properly mounted with: ${PART_OPTS[$PART]}, edit /etc/fstab and remount with correct options"
    if mountpoint -q "$PART"; then
      sudo mount -o remount, "${PART_OPTS[$PART]}" "$PART" || true
      log_message "$PART remounted with options: ${PART_OPTS[$PART]}"
    fi
  fi
done

################# CIS 1.2.1 #######################
log_message "CIS 1.2.1 Processing"
UNSIGNED = $(grep -r 'deb ' /etc/apt/sources.list /etc/apt/sources.list.d/ | grep -v 'signed-by')
if [-n "$UNSIGNED" ]; then
  log_warning "Unsigned repo founded for /etc/apt"
fi
sudo tee /etc/apt/apt.conf.d/99cis-verify-signatures >/dev/null <<EOF
APT::Get::AllowUnauthenticated "false";
EOF
