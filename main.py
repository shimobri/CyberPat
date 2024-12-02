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


def log(msg):
    print(bordercolors.OKCYAN + msg + bordercolors.ENDC + '\n')
def warn(msg):
    print(bordercolors.WARNING + msg + bordercolors.ENDC + '\n')
def edit_policy(preset, conf):
    with open(conf, 'r') as configfile, open('./backups/' + preset, 'w') as bak:
        for line in configfile:
            bak.write(line)
        configfile.close()
        bak.close()
    with open('./preset_files/' + preset, 'r') as presetfile, open(conf, 'w') as configfile:
        for line in presetfile:
            configfile.write(line)
        presetfile.close()
        configfile.close() 
def read(filename):
    data = []
    with open(filename, "r") as f:
        for line in f.readlines():
            data.append(line.split(":")[0])
        data.sort()


def uncompleted():
    log("""
Here is the following list of what is uncapable by this programs, please do it by hand.
        1. Apache server setup (if readme required)
        2. Fix the penlity (if there is any, just undo what this bot did)
        3. Seeking backdoors, just use "ps aux" or following command
""")
def updates():
    sudoer_passwd = input("Enter sudoer password.")
    os.system('sudo apt-get update')
    os.system(sudoer_passwd)
    os.system('sudo apt-get upgrade')
    os.system('sudo apt-get dist-upgrade')
    log('Update Completed')
def firewalls():
    os.system("sudo ufw enable")
    log("Firewall Enabled.")
def login_defs_edit():
    edit_policy('Texts/login.defs', '/etc/login.defs')
    log("Login.defs Update Completed.")
def sshd_config_edit():
    edit_policy('Texts/sshd_config', '/etc/ssh/sshd_config')
    log("SSHD Config Updated")
def common_password_edit():
    edit_policy('Texts/common-password', '/etc/pam.d/common-password')
    log("Common Password Updated")
def common_auth_edit():
    edit_policy('Texts/common-auth', '/etc/pam.d/common-auth')
    log("Common Auth Updated")
def passwd_quality_check():
    os.system("sudo apt-get install libpam-pwquality")
    log("Libpam Passwdquality Installed, please change the config by hand")
def DMs_edit():
    usr_choice = input("Which DMs did readme request, LightDM or GDM").lower()
    if usr_choice == "lightdm":
        pass #Can not find the templates, will work on it when able to get the templates
    elif usr_choice == "gdm":
        pass
    else:
        log("What is wrong with you...Enter something that is requested")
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
