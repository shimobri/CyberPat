@echo off

:: Enable User Account Control (UAC)
echo Enabling User Account Control (UAC)...
reg add "HKLM\Software\Microsoft\Windows\CurrentVersion\Policies\System" /v EnableLUA /t REG_DWORD /d 1 /f

:: Set UAC to prompt for credentials on the secure desktop
echo Setting UAC to prompt for credentials on the secure desktop...
reg add "HKLM\Software\Microsoft\Windows\CurrentVersion\Policies\System" /v ConsentPromptBehaviorAdmin /t REG_DWORD /d 1 /f

:: Enable Windows Firewall
echo Enabling Windows Firewall...
netsh advfirewall set allprofiles state on

:: Set Windows Defender real-time protection
echo Enabling Windows Defender real-time protection...
reg add "HKLM\Software\Policies\Microsoft\Windows Defender\Real-Time Protection" /v DisableRealtimeMonitoring /t REG_DWORD /d 0 /f

:: Enable Windows Defender Cloud Protection
echo Enabling Windows Defender Cloud Protection...
reg add "HKLM\Software\Policies\Microsoft\Windows Defender\Spynet" /v SpynetReporting /t REG_DWORD /d 2 /f

:: Enable Windows Defender Automatic Sample Submission
echo Enabling Windows Defender Automatic Sample Submission...
reg add "HKLM\Software\Policies\Microsoft\Windows Defender\Spynet" /v SubmitSamplesConsent /t REG_DWORD /d 2 /f

:: Set Account Lockout Policy - Lockout Duration (30 minutes)
echo Setting Account Lockout Policy - Lockout Duration (30 minutes)...
net accounts /lockoutduration:30

:: Set Account Lockout Policy - Lockout Threshold (10 attempts)
echo Setting Account Lockout Policy - Lockout Threshold (10 attempts)...
net accounts /lockoutthreshold:10

:: Set Account Lockout Policy - Reset Counter (30 minutes)
echo Setting Account Lockout Policy - Reset Counter (30 minutes)...
net accounts /lockoutwindow:30

:: Set Password Policy - Minimum Password Length (14 characters)
echo Setting Password Policy - Minimum Password Length (14 characters)...
net accounts /minpwlen:14

:: Set Password Policy - Maximum Password Age (90 days)
echo Setting Password Policy - Maximum Password Age (90 days)...
net accounts /maxpwage:90

:: Set Password Policy - Minimum Password Age (30 days)
echo Setting Password Policy - Minimum Password Age (30 days)...
net accounts /minpwage:30

:: Enable Password Complexity Requirements
echo Enabling Password Complexity Requirements...
secedit /configure /db secedit.sdb /cfg %windir%\inf\defltbase.inf /areas SECURITYPOLICY

:: Enable Windows Update
echo Enabling Windows Update...
sc config wuauserv start= auto
sc start wuauserv

:: Disable unnecessary services
echo Disabling unnecessary services...
sc config RemoteRegistry start= disabled
sc config SSDPSRV start= disabled
sc config upnphost start= disabled

:: Configure audit policies
echo Configuring audit policies...
auditpol /set /subcategory:"Logon" /success:enable /failure:enable
auditpol /set /subcategory:"Account Lockout" /success:enable /failure:enable
auditpol /set /subcategory:"Account Logon" /success:enable /failure:enable
auditpol /set /subcategory:"Object Access" /success:enable /failure:enable

:: Set local security policies
echo Setting local security policies...
secedit /configure /db secedit.sdb /cfg %windir%\inf\defltbase.inf /areas SECURITYPOLICY

:: Configure network security settings
echo Configuring network security settings...
reg add "HKLM\System\CurrentControlSet\Services\LanmanServer\Parameters" /v AutoShareWks /t REG_DWORD /d 0 /f
reg add "HKLM\System\CurrentControlSet\Services\LanmanServer\Parameters" /v AutoShareServer /t REG_DWORD /d 0 /f

:: Apply software restriction policies
echo Applying software restriction policies...
reg add "HKLM\Software\Policies\Microsoft\Windows\Safer\CodeIdentifiers" /v DefaultLevel /t REG_DWORD /d 262144 /f
reg add "HKLM\Software\Policies\Microsoft\Windows\Safer\CodeIdentifiers" /v PolicyScope /t REG_DWORD /d 1 /f

:: Disable guest account
echo Disabling guest account...
net user guest /active:no

:: Rename the default administrative account
echo Renaming the default administrative account...
wmic useraccount where name='Administrator' rename 'CyberAdmin'

:: Ensure the system is fully updated
echo Ensuring the system is fully updated...
powershell -Command "Install-WindowsUpdate -AcceptAll -AutoReboot"

echo Security policies have been configured successfully.
pause
