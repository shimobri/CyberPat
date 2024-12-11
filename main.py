import os
import pwd

os.system("""
Maded by shimobri and his NJROTC Cyber Patriot XVII team, 17-1844 
""")

class bordercolors:
    HEADER = '\033[95m'
    OKBLUE = '\033[94m'
    OKCYAN = '\033[96m'
    OKGREEN = '\033[92m'
    WARNING = '\033[93m'
    FAIL = '\033[91m'
    ENDC = '\033[0m'
    BOLD = '\033[1m'
    UNDERLINE = '\033[4m'


Text_common_auth = """
#
# /etc/pam.d/common-auth - authentication settings common to all services
#
# This file is included from other service-specific PAM config files,
# and should contain a list of the authentication modules that define
# the central authentication scheme for use on the system
# (e.g., /etc/shadow, LDAP, Kerberos, etc.).  The default is to use the
# traditional Unix authentication mechanisms.
#
# As of pam 1.0.1-6, this file is managed by pam-auth-update by default.
# To take advantage of this, it is recommended that you configure any
# local modules either before or after the default block, and use
# pam-auth-update to manage selection of other modules.  See
# pam-auth-update(8) for details.

# here are the per-package modules (the "Primary" block)
auth    [success=1 default=ignore]      pam_unix.so
# here's the fallback if no module succeeds
auth    requisite                       pam_deny.so
# prime the stack with a positive return value if there isn't one already;
# this avoids us returning an error just because nothing sets a success code
# since the modules above will each just jump around
auth    required                        pam_permit.so
# and here are more per-package modules (the "Additional" block)
auth    optional                        pam_cap.so 
# end of pam-auth-update config
auth    requisite                       pam_faillock.so
audit   deny=5 unlock_time=900 even_deny_root_account
"""
Text_common_password = """
#
# /etc/pam.d/common-password - password-related modules common to all services
#
# This file is included from other service-specific PAM config files,
# and should contain a list of modules that define the services to be
# used to change user passwords.  The default is pam_unix.

# Explanation of pam_unix options:
# The "yescrypt" option enables
#hashed passwords using the yescrypt algorithm, introduced in Debian
#11.  Without this option, the default is Unix crypt.  Prior releases
#used the option "sha512"; if a shadow password hash will be shared
#between Debian 11 and older releases replace "yescrypt" with "sha512"
#for compatibility .  The "obscure" option replaces the old
#`OBSCURE_CHECKS_ENAB' option in login.defs.  See the pam_unix manpage
#for other options.

# As of pam 1.0.1-6, this file is managed by pam-auth-update by default.
# To take advantage of this, it is recommended that you configure any
# local modules either before or after the default block, and use
# pam-auth-update to manage selection of other modules.  See
# pam-auth-update(8) for details.

# here are the per-package modules (the "Primary" block)
password  requisite     retry=4 minlen=14 difok=3 dcredit=-1 ucredit=-1 lcredit=-1 ocredit=-1 minclass=3 maxrepeat=2 maxsequence=3 gecoscheck Enforce_for_root
password	requisite			pam_cracklib.so retry=3 minlen=8 difok=3
password	[success=1 default=ignore]	pam_unix.so obscure use authtok
try_first_pass_sha512
# here's the fallback if no module succeeds
password	requisite			pam_deny.so
# prime the stack with a positive return value if there isn't one already;
# this avoids us returning an error just because nothing sets a success code
# since the modules above will each just jump around
password	required			pam_permit.so
# and here are more per-package modules (the "Additional" block)
password	optional	        pam_gnome_keyring.so 
# end of pam-auth-update config
"""
Text_login_defs = """
#
# /etc/login.defs - Configuration control definitions for the login package.
#
# Three items must be defined:  MAIL_DIR, ENV_SUPATH, and ENV_PATH.
# If unspecified, some arbitrary (and possibly incorrect) value will
# be assumed.  All other items are optional - if not specified then
# the described action or option will be inhibited.
#
# Comment lines (lines beginning with "#") and blank lines are ignored.
#
# Modified for Linux.  --marekm

# REQUIRED for useradd/userdel/usermod
#   Directory where mailboxes reside, _or_ name of file, relative to the
#   home directory.  If you _do_ define MAIL_DIR and MAIL_FILE,
#   MAIL_DIR takes precedence.
#
#   Essentially:
#      - MAIL_DIR defines the location of users mail spool files
#        (for mbox use) by appending the username to MAIL_DIR as defined
#        below.
#      - MAIL_FILE defines the location of the users mail spool files as the
#        fully-qualified filename obtained by prepending the user home
#        directory before $MAIL_FILE
#
# NOTE: This is no more used for setting up users MAIL environment variable
#       which is, starting from shadow 4.0.12-1 in Debian, entirely the
#       job of the pam_mail PAM modules
#       See default PAM configuration files provided for
#       login, su, etc.
#
# This is a temporary situation: setting these variables will soon
# move to /etc/default/useradd and the variables will then be
# no more supported
MAIL_DIR        /var/mail
#MAIL_FILE      .mail

#
# Enable logging and display of /var/log/faillog login failure info.
# This option conflicts with the pam_tally PAM module.
#
FAILLOG_ENAB		yes

#
# Enable display of unknown usernames when login failures are recorded.
#
# WARNING: Unknown usernames may become world readable. 
# See #290803 and #298773 for details about how this could become a security
# concern
LOG_UNKFAIL_ENAB	no

#
# Enable logging of successful logins
#
LOG_OK_LOGINS		no

#
# Enable "syslog" logging of su activity - in addition to sulog file logging.
# SYSLOG_SG_ENAB does the same for newgrp and sg.
#
SYSLOG_SU_ENAB		yes
SYSLOG_SG_ENAB		yes

#
# If defined, all su activity is logged to this file.
#
#SULOG_FILE	/var/log/sulog

#
# If defined, file which maps tty line to TERM environment parameter.
# Each line of the file is in a format something like "vt100  tty01".
#
#TTYTYPE_FILE	/etc/ttytype

#
# If defined, login failures will be logged here in a utmp format
# last, when invoked as lastb, will read /var/log/btmp, so...
#
FTMP_FILE	/var/log/btmp

#
# If defined, the command name to display when running "su -".  For
# example, if this is defined as "su" then a "ps" will display the
# command is "-su".  If not defined, then "ps" would display the
# name of the shell actually being run, e.g. something like "-sh".
#
SU_NAME		su

#
# If defined, file which inhibits all the usual chatter during the login
# sequence.  If a full pathname, then hushed mode will be enabled if the
# user's name or shell are found in the file.  If not a full pathname, then
# hushed mode will be enabled if the file exists in the user's home directory.
#
HUSHLOGIN_FILE	.hushlogin
#HUSHLOGIN_FILE	/etc/hushlogins

#
# *REQUIRED*  The default PATH settings, for superuser and normal users.
#
# (they are minimal, add the rest in the shell startup files)
ENV_SUPATH	PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
ENV_PATH	PATH=/usr/local/bin:/usr/bin:/bin:/usr/local/games:/usr/games

#
# Terminal permissions
#
#	TTYGROUP	Login tty will be assigned this group ownership.
#	TTYPERM		Login tty will be set to this permission.
#
# If you have a "write" program which is "setgid" to a special group
# which owns the terminals, define TTYGROUP to the group number and
# TTYPERM to 0620.  Otherwise leave TTYGROUP commented out and assign
# TTYPERM to either 622 or 600.
#
# In Debian /usr/bin/bsd-write or similar programs are setgid tty
# However, the default and recommended value for TTYPERM is still 0600
# to not allow anyone to write to anyone else console or terminal

# Users can still allow other people to write them by issuing 
# the "mesg y" command.

TTYGROUP	tty
TTYPERM		0600

#
# Login configuration initializations:
#
#	ERASECHAR	Terminal ERASE character ('\010' = backspace).
#	KILLCHAR	Terminal KILL character ('\025' = CTRL/U).
#	UMASK		Default "umask" value.
#
# The ERASECHAR and KILLCHAR are used only on System V machines.
# 
# UMASK is the default umask value for pam_umask and is used by
# useradd and newusers to set the mode of the new home directories.
# 022 is the "historical" value in Debian for UMASK
# 027, or even 077, could be considered better for privacy
# There is no One True Answer here : each sysadmin must make up his/her
# mind.
#
# If USERGROUPS_ENAB is set to "yes", that will modify this UMASK default value
# for private user groups, i. e. the uid is the same as gid, and username is
# the same as the primary group name: for these, the user permissions will be
# used as group permissions, e. g. 022 will become 002.
#
# Prefix these values with "0" to get octal, "0x" to get hexadecimal.
#
ERASECHAR	0177
KILLCHAR	025
UMASK		022

# HOME_MODE is used by useradd(8) and newusers(8) to set the mode for new
# home directories.
# If HOME_MODE is not set, the value of UMASK is used to create the mode.
HOME_MODE	0750

#
# Password aging controls:
#
#	PASS_MAX_DAYS	Maximum number of days a password may be used.
#	PASS_MIN_DAYS	Minimum number of days allowed between password changes.
#	PASS_WARN_AGE	Number of days warning given before a password expires.
#
PASS_MAX_DAYS  15	
PASS_MIN_DAYS  7
PASS_WARN_AGE  7	

#
# Min/max values for automatic uid selection in useradd
#
UID_MIN			 1000
UID_MAX			60000
# System accounts
#SYS_UID_MIN		  100
#SYS_UID_MAX		  999

#
# Min/max values for automatic gid selection in groupadd
#
GID_MIN			 1000
GID_MAX			60000
# System accounts
#SYS_GID_MIN		  100
#SYS_GID_MAX		  999

#
# Max number of login retries if password is bad. This will most likely be
# overriden by PAM, since the default pam_unix module has it's own built
# in of 3 retries. However, this is a safe fallback in case you are using
# an authentication module that does not enforce PAM_MAXTRIES.
#
LOGIN_RETRIES		5

#
# Max time in seconds for login
#
LOGIN_TIMEOUT		60

#
# Which fields may be changed by regular users using chfn - use
# any combination of letters "frwh" (full name, room number, work
# phone, home phone).  If not defined, no changes are allowed.
# For backward compatibility, "yes" = "rwh" and "no" = "frwh".
# 
CHFN_RESTRICT		rwh

#
# Should login be allowed if we can't cd to the home directory?
# Default in no.
#
DEFAULT_HOME	yes

#
# If defined, this command is run when removing a user.
# It should remove any at/cron/print jobs etc. owned by
# the user to be removed (passed as the first argument).
#
#USERDEL_CMD	/usr/sbin/userdel_local

#
# Enable setting of the umask group bits to be the same as owner bits
# (examples: 022 -> 002, 077 -> 007) for non-root users, if the uid is
# the same as gid, and username is the same as the primary group name.
#
# If set to yes, userdel will remove the user's group if it contains no
# more members, and useradd will create by default a group with the name
# of the user.
#
USERGROUPS_ENAB yes

#
# Instead of the real user shell, the program specified by this parameter
# will be launched, although its visible name (argv[0]) will be the shell's.
# The program may do whatever it wants (logging, additional authentification,
# banner, ...) before running the actual shell.
#
# FAKE_SHELL /bin/fakeshell

#
# If defined, either full pathname of a file containing device names or
# a ":" delimited list of device names.  Root logins will be allowed only
# upon these devices.
#
# This variable is used by login and su.
#
#CONSOLE	/etc/consoles
#CONSOLE	console:tty01:tty02:tty03:tty04

#
# List of groups to add to the user's supplementary group set
# when logging in on the console (as determined by the CONSOLE
# setting).  Default is none.
#
# Use with caution - it is possible for users to gain permanent
# access to these groups, even when not logged in on the console.
# How to do it is left as an exercise for the reader...
#
# This variable is used by login and su.
#
#CONSOLE_GROUPS		floppy:audio:cdrom

#
# If set to "yes", new passwords will be encrypted using the MD5-based
# algorithm compatible with the one used by recent releases of FreeBSD.
# It supports passwords of unlimited length and longer salt strings.
# Set to "no" if you need to copy encrypted passwords to other systems
# which don't understand the new algorithm.  Default is "no".
#
# This variable is deprecated. You should use ENCRYPT_METHOD.
#
#MD5_CRYPT_ENAB	no

#
# If set to MD5 , MD5-based algorithm will be used for encrypting password
# If set to SHA256, SHA256-based algorithm will be used for encrypting password
# If set to SHA512, SHA512-based algorithm will be used for encrypting password
# If set to DES, DES-based algorithm will be used for encrypting password (default)
# Overrides the MD5_CRYPT_ENAB option
#
# Note: It is recommended to use a value consistent with
# the PAM modules configuration.
#
ENCRYPT_METHOD SHA512

#
# Only used if ENCRYPT_METHOD is set to SHA256 or SHA512.
#
# Define the number of SHA rounds.
# With a lot of rounds, it is more difficult to brute forcing the password.
# But note also that it more CPU resources will be needed to authenticate
# users.
#
# If not specified, the libc will choose the default number of rounds (5000).
# The values must be inside the 1000-999999999 range.
# If only one of the MIN or MAX values is set, then this value will be used.
# If MIN > MAX, the highest value will be used.
#
# SHA_CRYPT_MIN_ROUNDS 5000
# SHA_CRYPT_MAX_ROUNDS 5000

################# OBSOLETED BY PAM ##############
#						#
# These options are now handled by PAM. Please	#
# edit the appropriate file in /etc/pam.d/ to	#
# enable the equivelants of them.
#
###############

#MOTD_FILE
#DIALUPS_CHECK_ENAB
#LASTLOG_ENAB
#MAIL_CHECK_ENAB
#OBSCURE_CHECKS_ENAB
#PORTTIME_CHECKS_ENAB
#SU_WHEEL_ONLY
#CRACKLIB_DICTPATH
#PASS_CHANGE_TRIES
#PASS_ALWAYS_WARN
#ENVIRON_FILE
#NOLOGINS_FILE
#ISSUE_FILE
#PASS_MIN_LEN
#PASS_MAX_LEN
#ULIMIT
#ENV_HZ
#CHFN_AUTH
#CHSH_AUTH
#FAIL_DELAY

################# OBSOLETED #######################
#						  #
# These options are no more handled by shadow.    #
#                                                 #
# Shadow utilities will display a warning if they #
# still appear.                                   #
#                                                 #
###################################################

# CLOSE_SESSIONS
# LOGIN_STRING
# NO_PASSWORD_CONSOLE
# QMAIL_DIR
"""
Text_sshd_config = """
#Reference File
# Package generated configuration file
# See the sshd_config(5) manpage for details

AllowTcpForwarding yes
ClientAliveCountMax 2
Compression no
MaxSessions 2
AllowAgentForwarding no

# What ports, IPs and protocols we listen for
Port 21
# Use these options to restrict which interfaces/protocols sshd will bind to
#ListenAddress ::
#ListenAddress 0.0.0.0
Protocol 2
# HostKeys for protocol version 2
HostKey /etc/ssh/ssh_host_rsa_key
HostKey /etc/ssh/ssh_host_dsa_key
HostKey /etc/ssh/ssh_host_ecdsa_key
#Privilege Separation is turned on for security
UsePrivilegeSeparation sandbox

# Lifetime and size of ephemeral version 1 server key
KeyRegenerationInterval 3600
ServerKeyBits 768

# Logging
SyslogFacility AUTH
LogLevel VERBOSE

# Authentication:
LoginGraceTime 120
PermitRootLogin no
StrictModes yes

RSAAuthentication yes
PubkeyAuthentication yes
#AuthorizedKeysFile %h/.ssh/authorized_keys

# Don't read the user's ~/.rhosts and ~/.shosts files
IgnoreRhosts yes
# For this to work you will also need host keys in /etc/ssh_known_hosts
RhostsRSAAuthentication no
# similar for protocol version 2
HostbasedAuthentication no
# Uncomment if you don't trust ~/.ssh/known_hosts for RhostsRSAAuthentication
#IgnoreUserKnownHosts yes

# To enable empty passwords, change to yes (NOT RECOMMENDED)
PermitEmptyPasswords no

# Change to yes to enable challenge-response passwords (beware issues with
# some PAM modules and threads)
ChallengeResponseAuthentication no

# Change to no to disable tunnelled clear text passwords
#PasswordAuthentication yes

# Kerberos options
#KerberosAuthentication no
#KerberosGetAFSToken no
#KerberosOrLocalPasswd yes
#KerberosTicketCleanup yes

# GSSAPI options
#GSSAPIAuthentication no
#GSSAPICleanupCredentials yes

X11Forwarding no
X11DisplayOffset 10
PrintMotd no
PrintLastLog yes
TCPKeepAlive yes
#UseLogin no
MaxAuthTries 4

#MaxStartups 10:30:60
#Banner /etc/issue.net

# Allow client to pass locale environment variables
AcceptEnv LANG LC_*

Subsystem sftp /usr/lib/openssh/sftp-server

# Set this to 'yes' to enable PAM authentication, account processing,
# and session processing. If this is enabled, PAM authentication will
# be allowed through the ChallengeResponseAuthentication and
# PasswordAuthentication.  Depending on your PAM configuration,
# PAM authentication via ChallengeResponseAuthentication may bypass
# the setting of "PermitRootLogin without-password".
# If you just want the PAM account and session checks to run without
# PAM authentication, then enable this but set PasswordAuthentication
# and ChallengeResponseAuthentication to 'no'.
UsePAM yes
HostbasedAuthentication no
PasswordAuthentication no
PermitUserEnvironment no
"""
Malware_list = ['netcat-openbsd', 'apache2', 'libcrack2', '42', '4g8', 'adfind', 'adm', 'advancedipscanner', 'advancedrun', 'adore', 'aidra', 'aisleriot', 'aircrack', 'alaeda', 'amap', 'angryipscanner', 'anydesk', 'arches', 'atera', 'asyncrat', 'autohotkey', 'backproxy', 'badbunny', 'binom', 'bliss', 'boldmove', 'brundle', 'bukowski', 'caveat', 'ccleaner', 'cephei', 'cheese', 'cloudsnooper', 'cobaltstrike', 'coin', 'connectwise', 'crack', 'deluge', 'deluge-gtk', 'devnull', 'discord', 'dmitry', 'effusion', 'energymech', 'ettercap', 'ettermap', 'evilgnome', 'ezuri', 'fcrackzip', 'firejail', 'gafgyt', 'gameconqueror', 'goldeneye', 'gonnacry', 'handofthief', 'hashcat', 'hasher', 'hotrat', 'hping', 'hummingbad', 'hydra', 'icedid', 'icecast', 'icecast2', 'icefire', 'iodine', 'iodine_client', 'iobitdriverbooster', 'iobitunlocker', 'john', 'kaiten', 'keygen', 'kinsing', 'kork', 'kryptina', 'lacrimae', 'lazagne', 'lcrack', 'lightaidra', 'lilocked', 'linuxdarlloz', 'linuxencoder', 'linuxlupper', 'linuxmillen', 'linuxremaiten', 'linuxlion', 'logkeys', 'luabot', 'mallox', 'manaplus', 'masscan', 'mayhem', 'medusa', 'megasync', 'memcached', 'mighty', 'mimikatz', 'mirai', 'mozi', 'netcat', 'netcat-traditional', 'netpass', 'nessus', 'newaidra', 'nginx', 'nikto', 'nmap', 'nyadr-op', 'nuxbee', 'ophcrack', 'p0f', 'pchunter', 'pdqdeploy', 'perfctl', 'pilot', 'pigmygoat', 'pnscan', 'podloso', 'processhacker', 'psexec', 'pyrit', 'pyxie', 'ramen', 'ransomexx', 'rclone', 'redis-cli', 'redis-server', 'regasm', 'relx', 'revouninstaller', 'rexob', 'rike', 'rst', 'samba', 'slapper', 'slubstick', 'snakso', 'speakup', 'ssh', 'staog', 'syslogk', 'tcpdump', 'teamviewer', 'telnet', 'tightvnc', 'tsunami', 'turla', 'tycoon', 'unicornscan', 'useradd', 'varnishd', 'vatetloader', 'vermilionstrike', 'vit', 'waterfall', 'winter', 'winux', 'wireshark', 'witvirus', 'xorddos', 'zariche', 'zeitgeist', 'zenmap', 'zipworm', 'zmap']


def log(msg):
    print(bordercolors.OKCYAN + msg + bordercolors.ENDC + '\n')
def warn(msg):
    print(bordercolors.WARNING + msg + bordercolors.ENDC + '\n')
def edit_policy(preset, conf):
    with open(conf, 'r') as configfile:
        for line in configfile:
            preset.write(line)
        configfile.close()
    with open(conf, 'w') as configfile:
        for line in preset:
            configfile.write(line)
        configfile.close() 
def read(filename):
    data = []
    with open(filename, "r") as f:
        for line in f.readlines():
            data.append(line.split(":")[0])
        data.sort()



def updates():
    sudoer_passwd = input("Enter sudoer password.")
    os.system('sudo apt-get update')
    os.system(sudoer_passwd)
    os.system('sudo apt-get upgrade')
    os.system('sudo apt-get dist-upgrade')
    log('Update Completed')
def network():
    files = open("/etc/resolv.conf")
    files.write("""
    nameserver 1.1.1.1
    nameserver 1.0.0.1
    """)
    log("Network server setted")
def firewalls():
    os.system("sudo ufw enable")
    log("Firewall Enabled.")
def login_defs_edit():
    edit_policy('Texts_login_defs', '/etc/login.defs')
    log("Login.defs Update Completed.")
def sshd_config_edit():
    edit_policy('Texts_sshd_config', '/etc/ssh/sshd_config')
    log("SSHD Config Updated")
def common_password_edit():
    edit_policy('Texts_common_password', '/etc/pam.d/common-password')
    log("Common Password Updated")
def common_auth_edit():
    edit_policy('Texts_common_auth', '/etc/pam.d/common-auth')
    log("Common Auth Updated")
def passwd_quality_check():
    os.system("sudo apt-get install libpam-pwquality")
    log("Libpam Passwdquality Installed")
def auth_usr_passwd_edit():
    for person in read('/etc/passwd'):
        userid = pwd.getpwnam(person).pw_uid
        if userid >= 1000:
            os.system('sudo passwd', person)
    log("All Auth. User Password Changes to 1q2w3e4r5t!Q@W#E$R%T")
def auth_usr_check():
    users = []
    usr_inp = input("Enter the users (one at a time), type 0 when finish.")
    while usr_inp != 0:
        users.append(usr_inp)
        usr_inp = input("Enter the users (one at a time), type 0 when finish.")
    for person in read("/etc/passwd"):
        userid = pwd.getpwnam(person).pw_uid
        if userid >= 1000 and person not in users:
            # User exists when they are not supposed to. Remove them.
            os.system("sudo deluser -rf " + person)
            log("Removed user: " + person) 
def root_usr_check():
    for person in read("/etc/passwd"):
        userid = pwd.getpwnam(person).pw_uid
        if userid == 0 and person != "root":
            process = os.system("ps -u", person)
            content = process.readline()
            process_id = content[2]
            process_id = process_id[0:5].replace(" ", "")
            os.system("kill -9", [process_id])
            os.system("sudo deluser", person)
            log("Removed Un-auth Root User", person)
def admin_usr_check():
    admins = []
    usr_inp = input("Enter the admin (one at a time), type 0 when finish.")
    while usr_inp != 0:
        admins.append(usr_inp)
        usr_inp = input("Enter the admin (one at a time), type 0 when finish.")
    files = open('/etc/group')
    content = files.readline()
    usr_adm = content[4]
    usr_adm = usr_adm.split(", ")
    for person in usr_adm:
        if usr_adm[person] not in admins:
            os.system("deluser", person, "adm")
            log("Fake Admins", person, "Removed")
    log("All Fakes Admins Removed")
def usr_passwd_update():
    for person in read("/etc/passwd"):
        os.system("sudo passwd", person)
        os.system("q1w2e3r4t5Q!W@E#R$T%")
        log(person, "Password Changed to q1w2e3r4t5Q!W@E#R$T%")
def malware_removes(malware):
    for i in malware:
        os.system("sudo apt-get purge --autoremove", malware[i])
        log("Malware/Application", malware[i], "removed")
    log("All malware/application on the list completed")


updates()
network()
firewalls()
login_defs_edit()
sshd_config_edit()
common_password_edit()
common_auth_edit()
passwd_quality_check()
auth_usr_passwd_edit()
auth_usr_check()
root_usr_check()
malware_removes(Malware_list)
admin_usr_check()
usr_passwd_update()
