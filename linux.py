import os
import pwd
from io import StringIO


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


Malware_list = ['pvpgn', 'unworkable', 'netcat-openbsd', 'apache2', '42', '4g8', 'adfind', 'adm', 'advancedipscanner', 'advancedrun', 'adore', 'aidra', 'autofs', 'aisleriot', 'aircrack', 'alaeda', \
                'amap', 'angryipscanner', 'anydesk', 'arches', 'atera', 'asyncrat', 'autohotkey', 'backproxy', 'badbunny', 'binom', 'bliss', 'boldmove', 'brundle', 'bukowski',\
                'caveat', 'ccleaner', 'cephei', 'cheese', 'cloudsnooper', 'cobaltstrike', 'coin', 'connectwise', 'crack', 'deluge', 'deluge-gtk', 'devnull', 'discord', 'dmitry',\
                'effusion', 'energymech', 'ettercap', 'ettermap', 'evilgnome', 'ezuri', 'fcrackzip', 'firejail', 'gafgyt', 'gameconqueror', 'goldeneye', 'gonnacry', 'handofthief',\
                'hashcat', 'hasher', 'hotrat', 'hping', 'hummingbad', 'hydra', 'icedid', 'icecast', 'icecast2', 'icefire', 'iodine', 'iodine_client', 'iobitdriverbooster',\
                'iobitunlocker', 'john', 'kaiten', 'keygen', 'kinsing', 'kork', 'kryptina', 'lacrimae', 'lazagne', 'lcrack', 'lightaidra', 'lilocked', 'linuxdarlloz', \
                'linuxencoder', 'linuxlupper', 'linuxmillen', 'linuxremaiten', 'linuxlion', 'logkeys', 'luabot', 'mallox', 'manaplus', 'masscan', 'mayhem', 'medusa', 'megasync',\
                'memcached', 'mighty', 'mimikatz', 'mirai', 'mozi', 'netcat', 'netcat-traditional', 'netpass', 'nessus', 'newaidra', 'nginx', 'nikto', 'nmap', 'nyadr-op',\
                'nuxbee', 'ophcrack', 'p0f', 'pchunter', 'pdqdeploy', 'perfctl', 'pilot', 'pigmygoat', 'pnscan', 'podloso', 'processhacker', 'psexec', 'pyrit', 'pyxie', 'ramen',\
                'ransomexx', 'rclone', 'redis-cli', 'redis-server', 'regasm', 'relx', 'revouninstaller', 'rexob', 'rike', 'rst', 'samba', 'slapper', 'slubstick', 'snakso',\
                'speakup', 'ssh', 'staog', 'syslogk', 'tcpdump', 'teamviewer', 'telnet', 'tightvnc', 'tsunami', 'turla', 'tycoon', 'unicornscan', 'useradd', 'varnishd',\
                'vatetloader', 'vermilionstrike', 'vit', 'waterfall', 'winter', 'winux', 'wireshark', 'witvirus', 'xorddos', 'zariche', 'zeitgeist', 'zenmap', 'zipworm', 'zmap']


def log(msg):
    print(bordercolors.OKCYAN + msg + bordercolors.ENDC + '\n')
def text(msg):
    print(bordercolors.OKBLUE + msg + bordercolors.ENDC+ '\n')
def warn(msg):
    print(bordercolors.WARNING + msg + bordercolors.ENDC + '\n')
# def edit_policy(conf, replacing, replaced):
# #conf being abs path and preset being text var
#     try:
#         with open(conf,'w') as config:
#             with open(conf, 'r') as files:
#             files = files.read()
#             files.replace(replacing, replaced)
#             if conf == "/etc/pam.d/common-auth":
#                 files = files + "\nauth    requisite            pam_faillock.so\naudit    deny=5 unlock_time=900 even_deny_root_account"
#             config = StringIO(files)
#         config.close()
#     except:
#         with open(conf,'w') as config:
#             with open(conf, 'w+') as files:
#             files = files.read()
#             files.replace(replacing, replaced)
#             if conf == "/etc/pam.d/common-auth":
#                 files = files + "\nauth    requisite            pam_faillock.so\naudit    deny=5 unlock_time=900 even_deny_root_account"
#             config = StringIO(files)
#         config.close()        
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
def firewalls():
    os.system("sudo ufw enable")
    log("Firewall Enabled.")
# def login_defs_edit():
#     edit_policy('/etc/login.defs', logindef_replacing1, logindef_replaced1)
#     edit_policy('/etc/login.defs', logindef_replacing2, logindef_replaced2)
#     log("Login.defs Update Completed.")
# def sshd_config_edit():
#     edit_policy('/etc/ssh/sshd_config', sshd_replacing1, sshd_replaced1)
#     edit_policy('/etc/ssh/sshd_config', sshd_replacing2, sshd_replaced2)
#     edit_policy('/etc/ssh/sshd_config', sshd_replacing3, sshd_replaced3)
#     edit_policy('/etc/ssh/sshd_config', sshd_replacing4, sshd_replaced4)
#     edit_policy('/etc/ssh/sshd_config', sshd_replacing5, sshd_replaced5)
#     edit_policy('/etc/ssh/sshd_config', sshd_replacing6, sshd_replaced6)
#     edit_policy('/etc/ssh/sshd_config', sshd_replacing7, sshd_replaced7)
#     os.system("systemctl restart ssh")
#     log("SSHD Config Updated")
# def common_password_edit():
#     edit_policy('/etc/pam.d/common-password', commonpasswd_replacing, commonpasswd_replaced)
#     log("Common Password Updated")
# def common_auth_edit():
#     edit_policy('/etc/pam.d/common-auth', commonauth_replacing, commonauth_replaced)
#     log("Common Auth Updated")
def passwd_quality_check():
    os.system("sudo apt-get install libpam-pwquality")
    log("Libpam Passwdquality Installed")
def malware_removes(malware):
    for i in range(len(malware)):
        os.system(f"sudo apt-get purge --autoremove {malware[i]}")
        log(f"Malware/Application {malware[i]} removed")
    log("All malware/application on the list completed")
    warn("dpkg check the following 'crack', '.apkg'\n")



text("Maded by shimobri and his NJROTC Cyber Patriot XVII team, 17-1844")
input("Please run the script in root")
updates()
firewalls()
# login_defs_edit()
# sshd_config_edit()
# common_password_edit()
# common_auth_edit()
passwd_quality_check()
malware_removes(Malware_list)
