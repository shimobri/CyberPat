#!/bin/bash

# CIS Docker Benchmark v1.7 Hardening Script
# Focus: Host, General, Daemon, Images/Build, Runtime, Operation, Swarm, File Permissions

set -e

echo "==[ CIS Docker Benchmark v1.7 Hardening Script ]=="

#############################################
# 1. Linux Host Specific Configuration      #
#############################################

echo "--[ 1. Host Configuration ]--"
# 1.1. Ensure a supported Linux kernel is used (manual: uname -r, check >= 3.10)
uname -r

# 1.2. Ensure only trusted users are allowed to control Docker
getent group docker || sudo groupadd docker
# Remove all users except root from docker group (add only trusted users manually after review)
sudo gpasswd -M root docker

# 1.3. Ensure auditing is enabled
sudo apt-get install -y auditd
sudo systemctl enable auditd
sudo systemctl start auditd

#############################################
# 2. General Configuration                  #
#############################################

echo "--[ 2. General Configuration ]--"
# 2.1. Ensure Docker is installed from official sources
sudo apt-get update
sudo apt-get install -y apt-transport-https ca-certificates curl gnupg lsb-release
curl -fsSL https://download.docker.com/linux/ubuntu/gpg | sudo apt-key add -
sudo add-apt-repository \
   "deb [arch=$(dpkg --print-architecture)] https://download.docker.com/linux/ubuntu \
   $(lsb_release -cs) stable"
sudo apt-get update
sudo apt-get install -y docker-ce docker-ce-cli containerd.io

# 2.2. Ensure Docker is up to date
sudo apt-get upgrade -y docker-ce docker-ce-cli containerd.io

# 2.3. Enable Docker at boot
sudo systemctl enable docker
sudo systemctl start docker

#############################################
# 3. Docker Daemon Configuration            #
#############################################

echo "--[ 3. Docker Daemon Configuration ]--"
sudo mkdir -p /etc/docker

sudo tee /etc/docker/daemon.json > /dev/null <<'EOL'
{
  "icc": false,
  "userns-remap": "default",
  "no-new-privileges": true,
  "live-restore": true,
  "log-driver": "json-file",
  "log-opts": {
    "max-size": "10m",
    "max-file": "3"
  },
  "disable-legacy-registry": true,
  "data-root": "/var/lib/docker",
  "seccomp-profile": "/etc/docker/seccomp-default.json"
}
EOL

# 3.1. Configure seccomp default profile (recommended)
sudo tee /etc/docker/seccomp-default.json > /dev/null <<'EOL'
{
  "defaultAction": "SCMP_ACT_ERRNO",
  "archMap": [],
  "syscalls": [
    {
      "names": ["accept", "accept4", "access", "alarm", "bind", "brk", "capget", "capset", "chdir", "chmod", "chown", "clock_getres", "clock_gettime", "clone", "close", "connect", "copy_file_range", "creat", "dup", "dup2", "dup3", "epoll_create", "epoll_create1", "epoll_ctl", "epoll_ctl_old", "epoll_pwait", "epoll_wait", "epoll_wait_old", "eventfd", "eventfd2", "execve", "execveat", "exit", "exit_group", "faccessat", "fadvise64", "fallocate", "fanotify_mark", "fchdir", "fchmod", "fchmodat", "fchown", "fchown32", "fchownat", "fcntl", "fcntl64", "fdatasync", "fgetxattr", "flistxattr", "flock", "fork", "fremovexattr", "fsetxattr", "fstat", "fstat64", "fstatat64", "fstatfs", "fstatfs64", "fsync", "ftruncate", "ftruncate64", "futex", "futimesat", "getcpu", "getcwd", "getdents", "getdents64", "getegid", "getegid32", "geteuid", "geteuid32", "getgid", "getgid32", "getgroups", "getgroups32", "getitimer", "getpeername", "getpgid", "getpgrp", "getpid", "getppid", "getpriority", "getrandom", "getresgid", "getresgid32", "getresuid", "getresuid32", "getrlimit", "get_robust_list", "getrusage", "getsid", "getsockname", "getsockopt", "gettid", "gettimeofday", "getuid", "getuid32", "getxattr", "inotify_add_watch", "inotify_init", "inotify_init1", "inotify_rm_watch", "io_cancel", "io_destroy", "io_getevents", "io_setup", "io_submit", "ioctl", "ioprio_get", "ioprio_set", "kill", "lchown", "lgetxattr", "link", "linkat", "listen", "listxattr", "llistxattr", "lremovexattr", "lseek", "lsetxattr", "lstat", "lstat64", "madvise", "memfd_create", "mincore", "mkdir", "mkdirat", "mknod", "mknodat", "mlock", "mlockall", "mmap", "mmap2", "mount", "mprotect", "mq_getsetattr", "mq_notify", "mq_open", "mq_timedreceive", "mq_timedsend", "mq_unlink", "mremap", "msgctl", "msgget", "msgrcv", "msgsnd", "msync", "munlock", "munlockall", "munmap", "nanosleep", "newfstatat", "open", "openat", "pause", "pipe", "pipe2", "poll", "ppoll", "prctl", "pread64", "preadv", "prlimit64", "pselect6", "pwrite64", "pwritev", "read", "readahead", "readlink", "readlinkat", "readv", "recv", "recvfrom", "recvmmsg", "recvmsg", "remap_file_pages", "removexattr", "rename", "renameat", "restart_syscall", "rmdir", "rt_sigaction", "rt_sigpending", "rt_sigprocmask", "rt_sigqueueinfo", "rt_sigreturn", "rt_sigsuspend", "rt_sigtimedwait", "rt_tgsigqueueinfo", "sched_get_priority_max", "sched_get_priority_min", "sched_getaffinity", "sched_getparam", "sched_getscheduler", "sched_rr_get_interval", "sched_setaffinity", "sched_setparam", "sched_setscheduler", "sched_yield", "select", "semctl", "semget", "semop", "semtimedop", "send", "sendfile", "sendfile64", "sendmmsg", "sendmsg", "sendto", "setfsgid", "setfsgid32", "setfsuid", "setfsuid32", "setgid", "setgid32", "setgroups", "setgroups32", "setitimer", "setpgid", "setpriority", "setregid", "setregid32", "setresgid", "setresgid32", "setresuid", "setresuid32", "setreuid", "setreuid32", "setrlimit", "set_robust_list", "setsid", "setsockopt", "setuid", "setuid32", "setxattr", "shmat", "shmctl", "shmdt", "shmget", "shutdown", "sigaltstack", "signalfd", "signalfd4", "socket", "socketcall", "socketpair", "splice", "stat", "stat64", "statfs", "statfs64", "symlink", "symlinkat", "sync", "sync_file_range", "syncfs", "sysinfo", "syslog", "tee", "tgkill", "time", "timer_create", "timer_delete", "timer_getoverrun", "timer_gettime", "timer_settime", "times", "tkill", "truncate", "truncate64", "ugetrlimit", "umask", "uname", "unlink", "unlinkat", "utime", "utimensat", "utimes", "vfork", "vmsplice", "wait4", "waitid", "waitpid", "write", "writev"],
      "action": "SCMP_ACT_ALLOW"
    }
  ]
}
EOL

# Daemon file permissions
sudo chown root:root /etc/docker/daemon.json /etc/docker/seccomp-default.json
sudo chmod 600 /etc/docker/daemon.json /etc/docker/seccomp-default.json

# Systemd override for daemon (CIS: custom ExecStart, cgroup driver)
sudo mkdir -p /etc/systemd/system/docker.service.d
sudo tee /etc/systemd/system/docker.service.d/10-cis.conf > /dev/null <<'EOL'
[Service]
ExecStart=
ExecStart=/usr/bin/dockerd --host=unix:///var/run/docker.sock --log-level=info --default-ulimit nofile=1024:4096 --userns-remap=default
EOL

#############################################
# 4. Container Images and Build Files Config#
#############################################

echo "--[ 4. Container Images and Build Files ]--"
# 4.1. Restrict Dockerfile ADD (CIS: use COPY not ADD)
echo "CIS: Ensure all Dockerfiles use COPY instead of ADD (manual check)."
# 4.2. Do not install unnecessary packages in images (manual: review Dockerfiles)
# 4.3. Scan images for vulnerabilities (enable Docker Content Trust)
export DOCKER_CONTENT_TRUST=1
# 4.4. Only use trusted base images (manual: FROM statements in Dockerfiles)

# 4.5. Disable legacy registry (already in daemon.json)

#############################################
# 5. Container Runtime Configuration        #
#############################################

echo "--[ 5. Container Runtime Configuration ]--"
# 5.1. Default options: --read-only, --no-new-privileges, --user, --cap-drop=ALL
echo "CIS: Launch containers with: --read-only --no-new-privileges --user <uid> --cap-drop=ALL --security-opt=no-new-privileges:true"
# 5.2. Do not use privileged containers
# 5.3. Do not mount Docker socket inside containers
# 5.4. Use --tmpfs for temporary storage

#############################################
# 6. Docker Operation Security              #
#############################################

echo "--[ 6. Docker Operation Security ]--"
# 6.1. Audit Docker daemon and files
sudo tee /etc/audit/rules.d/docker-cis.rules > /dev/null <<'AUDIT'
-w /usr/bin/dockerd -k docker
-w /usr/bin/docker -k docker
-w /etc/docker/ -p wa -k docker
-w /lib/systemd/system/docker.service -k docker
-w /lib/systemd/system/docker.socket -k docker
AUDIT
sudo systemctl restart auditd 2>/dev/null || true

# 6.2. Restrict Docker socket permissions and ownership
sudo chown root:docker /var/run/docker.sock
sudo chmod 660 /var/run/docker.sock

# 6.3. Set Docker directory permissions
sudo chown root:root /etc/docker/
sudo chmod 700 /etc/docker/

#############################################
# 7. Docker Swarm Configuration             #
#############################################

echo "--[ 7. Docker Swarm Configuration ]--"
# 7.1. Enable swarm mode securely (if using Swarm)
if command -v docker >/dev/null; then
    if ! docker info 2>/dev/null | grep -q 'Swarm: active'; then
        echo "CIS: If you use Docker Swarm, initialize with --autolock"
        # docker swarm init --autolock  # Uncomment and use only if needed
    fi
    # 7.2. Rotate swarm join tokens regularly (manual step)
    # 7.3. Enforce mutual TLS, manager autolock (CIS default)
fi

#############################################
# 8. Files Permission, Ownership            #
#############################################

echo "--[ 8. File Permissions and Ownership ]--"
# Already set above for /etc/docker, daemon.json, seccomp, docker.sock, systemd overrides

echo "CIS Docker v1.7 benchmark hardening applied."
echo "Please review the CIS controls for additional manual and environment-specific tasks."
echo "Manual review required for Dockerfiles, container launch flags, user group memberships, and image trust."
