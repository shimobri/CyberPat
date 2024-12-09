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

"""
Text_sshd_config = """

"""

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
admin_usr_check()
usr_passwd_update()
