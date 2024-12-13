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


logindef_replacing1 = "PASS_MAX_DAYS  99999"
logindef_replaced1 = "PASS_MAX_DAYS  15"
logindef_replacing2 = "PASS_MIN_DAYS  0"
logindef_replaced2 = "PASS_MIN_DAYS  7"
sshd_replacing1 = "Protocol 1"
sshd_replaced1 = "Protocol 2"
sshd_replacing2 = "#Port 22"
sshd_replaced2 = "Port 21"
sshd_replacing3 = "PermitRootLogin yes"
sshd_replaced3 = "PermitRootLogin no"
sshd_replacing4 = "#MaxAuthTries 6"
sshd_replaced4 = "MaxAuthTries 4"
sshd_replacing5 = "PermitEmptyPasswords yes"
sshd_replaced5 = "PermitEmptyPasswords no"
sshd_replacing6 = "X11Forwarding yes"
sshd_replaced6 = "X11Forwarding no"
sshd_replacing7 = "#PermitUserEnvironment no"
sshd_replaced7 = "PermitUserEnvironment no"
commonpasswd_replacing = "pam_permit.so"
commonpasswd_replaced = "pam_permit.so retry=4 minlen=14 difok=3 dcredit=-1 ucredit=-1 lcredit=-1 ocredit=-1 minclass=3 maxrepeat=2 maxsequence=3 gecoscheck enforce_for_root"
commonauth_replacing = "nullok"
commonauth_replaced = ""


Malware_list = ['netcat-openbsd', 'apache2', 'libcrack2', '42', '4g8', 'adfind', 'adm', 'advancedipscanner', 'advancedrun', 'adore', 'aidra', 'autofs', 'aisleriot', 'aircrack', 'alaeda', 'amap', 'angryipscanner', 'anydesk', 'arches', 'atera', 'asyncrat', 'autohotkey', 'backproxy', 'badbunny', 'binom', 'bliss', 'boldmove', 'brundle', 'bukowski', 'caveat', 'ccleaner', 'cephei', 'cheese', 'cloudsnooper', 'cobaltstrike', 'coin', 'connectwise', 'crack', 'deluge', 'deluge-gtk', 'devnull', 'discord', 'dmitry', 'effusion', 'energymech', 'ettercap', 'ettermap', 'evilgnome', 'ezuri', 'fcrackzip', 'firejail', 'gafgyt', 'gameconqueror', 'goldeneye', 'gonnacry', 'handofthief', 'hashcat', 'hasher', 'hotrat', 'hping', 'hummingbad', 'hydra', 'icedid', 'icecast', 'icecast2', 'icefire', 'iodine', 'iodine_client', 'iobitdriverbooster', 'iobitunlocker', 'john', 'kaiten', 'keygen', 'kinsing', 'kork', 'kryptina', 'lacrimae', 'lazagne', 'lcrack', 'lightaidra', 'lilocked', 'linuxdarlloz', 'linuxencoder', 'linuxlupper', 'linuxmillen', 'linuxremaiten', 'linuxlion', 'logkeys', 'luabot', 'mallox', 'manaplus', 'masscan', 'mayhem', 'medusa', 'megasync', 'memcached', 'mighty', 'mimikatz', 'mirai', 'mozi', 'netcat', 'netcat-traditional', 'netpass', 'nessus', 'newaidra', 'nginx', 'nikto', 'nmap', 'nyadr-op', 'nuxbee', 'ophcrack', 'p0f', 'pchunter', 'pdqdeploy', 'perfctl', 'pilot', 'pigmygoat', 'pnscan', 'podloso', 'processhacker', 'psexec', 'pyrit', 'pyxie', 'ramen', 'ransomexx', 'rclone', 'redis-cli', 'redis-server', 'regasm', 'relx', 'revouninstaller', 'rexob', 'rike', 'rst', 'samba', 'slapper', 'slubstick', 'snakso', 'speakup', 'ssh', 'staog', 'syslogk', 'tcpdump', 'teamviewer', 'telnet', 'tightvnc', 'tsunami', 'turla', 'tycoon', 'unicornscan', 'useradd', 'varnishd', 'vatetloader', 'vermilionstrike', 'vit', 'waterfall', 'winter', 'winux', 'wireshark', 'witvirus', 'xorddos', 'zariche', 'zeitgeist', 'zenmap', 'zipworm', 'zmap']


def log(msg):
    print(bordercolors.OKCYAN + msg + bordercolors.ENDC + '\n')
def warn(msg):
    print(bordercolors.WARNING + msg + bordercolors.ENDC + '\n')
def edit_policy(conf, replacing, replaced):
#conf being abs path and preset being text var
    with open(conf, 'r') as f:
        log(type(f))
        f.replace(replacing, replaced)
        if conf == "/etc/pam.d/common-auth":
            f = f + "\nauth    requisite            pam_faillock.so\naudit    deny=5 unlock_time=900 even_deny_root_account"
def read(filename):
    data = []
    with open(filename, "r") as f:
        for line in f.readlines():
            data.append(line.split(":")[0])
        data.sort()



def updates():
    os.system('sudo apt-get update')
    os.system('sudo apt-get upgrade')
    os.system('sudo apt-get dist-upgrade')
    log('Update Completed')
# def network():
#     files = open("/etc/resolv.conf")
#     files.write("""
#     nameserver 1.1.1.1
#     nameserver 1.0.0.1
#     """)
#     log("Network server setted")
def firewalls():
    os.system("sudo ufw enable")
    log("Firewall Enabled.")
def login_defs_edit():
    edit_policy('/etc/login.defs', logindef_replacing1, logindef_replaced1)
    edit_policy('/etc/login.defs', logindef_replacing2, logindef_replaced2)
    log("Login.defs Update Completed.")
def sshd_config_edit():
    edit_policy('/etc/ssh/sshd_config', sshd_replacing1, sshd_replaced1)
    edit_policy('/etc/ssh/sshd_config', sshd_replacing2, sshd_replaced2)
    edit_policy('/etc/ssh/sshd_config', sshd_replacing3, sshd_replaced3)
    edit_policy('/etc/ssh/sshd_config', sshd_replacing4, sshd_replaced4)
    edit_policy('/etc/ssh/sshd_config', sshd_replacing5, sshd_replaced5)
    edit_policy('/etc/ssh/sshd_config', sshd_replacing6, sshd_replaced6)
    edit_policy('/etc/ssh/sshd_config', sshd_replacing7, sshd_replaced7)
    log("SSHD Config Updated")
def common_password_edit():
    edit_policy('/etc/pam.d/common-password', commonpasswd_replacing, commonpasswd_replaced)
    log("Common Password Updated")
def common_auth_edit():
    edit_policy('/etc/pam.d/common-auth', commonauth_replacing, commonauth_replaced)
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
#network()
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
