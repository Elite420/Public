# Reverses the settings deployed by CatalogueLockdown_NoPhysicalBreakout.ps1.
# Windows PowerShell 5.1, 64-bit, elevated administrator or SYSTEM.
# Removes only named policy values, not entire policy keys.
# WARNING: Original values cannot be restored without a pre-deployment backup.
# No automatic restart. Log overwrites C:\temp\catlog.txt.
$ErrorActionPreference = 'Stop'
$log = 'C:\temp\catlog.txt'
New-Item -ItemType Directory -Path 'C:\temp' -Force | Out-Null
[IO.File]::WriteAllText($log, '')
$script:failures=0
$script:restart=$false
function Log([string]$text,[string]$level='INFO') {
 $line='{0} [{1}] {2}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'),$level,$text
 Write-Host $line
 Add-Content -LiteralPath $log -Value $line -Encoding UTF8
}
function Step([string]$label,[scriptblock]$action) {
 try { & $action; Log "OK: $label" }
 catch { $script:failures++; Log "FAILED: $label - $($_.Exception.Message)" 'ERROR' }
}
function RemoveValue([string]$path,[string]$name) {
 if (-not (Test-Path -LiteralPath $path)) {Log "Already absent: $path\$name";return}
 $key=Get-Item -LiteralPath $path
 if ($key.GetValueNames() -cnotcontains $name) {Log "Already absent: $path\$name";return}
 Remove-ItemProperty -LiteralPath $path -Name $name -ErrorAction Stop
 $key=Get-Item -LiteralPath $path
 if ($key.GetValueNames() -ccontains $name) {throw 'Value still exists after removal'}
}
Log 'Catalogue lockdown reversal started.'
if (-not [Environment]::Is64BitProcess) {Log 'Requires 64-bit Windows PowerShell.' 'ERROR';exit 2}
$identity=[Security.Principal.WindowsIdentity]::GetCurrent()
$principal=New-Object Security.Principal.WindowsPrincipal($identity)
if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {Log 'Administrator or SYSTEM required.' 'ERROR';exit 2}
Log "Computer=$env:COMPUTERNAME; Identity=$($identity.Name)"
$edge='HKLM:\SOFTWARE\Policies\Microsoft\Edge'
$edgeValues=@('KioskAddressBarEditingEnabled','DeveloperToolsAvailability','ExtensionsEnabled','BrowserAddProfileEnabled','BrowserGuestModeEnabled','PasswordManagerEnabled','AutofillAddressEnabled','DownloadRestrictions','DefaultFileSystemReadGuardSetting','DefaultFileSystemWriteGuardSetting')
foreach($name in $edgeValues){$n=$name;Step "Remove Edge policy $n" {RemoveValue $edge $n}}
# Remove numbered entries deployed by the lockdown script, preserving unrelated entries.
for($i=1;$i -le 26;$i++){$n=[string]$i;Step "Remove Edge URLAllowlist $n" {RemoveValue "$edge\URLAllowlist" $n}}
Step 'Remove Edge URLBlocklist 1' {RemoveValue "$edge\URLBlocklist" '1'}
$entries=@(
 @('HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\Explorer','NoControlPanel'),
 @('HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsCopilot','TurnOffWindowsCopilot'),
 @('HKLM:\SOFTWARE\Policies\Microsoft\Windows\DataCollection','DoNotShowFeedbackNotifications'),
 @('HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\Explorer','NoWinKeys'),
 @('HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System','DisableTaskMgr'),
 @('HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\Explorer','NoRun'),
 @('HKLM:\SOFTWARE\Policies\Microsoft\Windows\System','DisableCMD')
)
foreach($item in $entries){$p=[string]$item[0];$n=[string]$item[1];Step "Remove Windows policy $n" {RemoveValue $p $n}}
# Only remove the scancode map if it matches the map installed by the deployment script.
$keyboard='HKLM:\SYSTEM\CurrentControlSet\Control\Keyboard Layout'
$installed=[byte[]](0,0,0,0,0,0,0,0,4,0,0,0,0,0,0x5B,0xE0,0,0,0x5C,0xE0,0,0,0x6E,0xE0,0,0,0,0)
Step 'Remove deployed scancode map if unchanged' {
 $existing=(Get-ItemProperty -LiteralPath $keyboard -Name 'Scancode Map' -ErrorAction SilentlyContinue).'Scancode Map'
 if($null -eq $existing){Log 'Scancode Map already absent.'}
 elseif([Convert]::ToBase64String([byte[]]$existing) -eq [Convert]::ToBase64String($installed)){
  RemoveValue $keyboard 'Scancode Map';$script:restart=$true
 } else {Log 'Scancode Map differs from deployed map; preserved to avoid removing unrelated configuration.' 'WARN'}
}
# Disable the optional feature. This is the supported mechanism for deactivating filtering.
Step 'Disable Keyboard Filter optional feature' {
 $feature=Get-WindowsOptionalFeature -Online -FeatureName 'Client-KeyboardFilter' -ErrorAction Stop
 if($feature.State -eq 'Disabled'){Log 'Keyboard Filter already disabled.'}
 elseif($feature.State -eq 'Enabled'){
  $result=Disable-WindowsOptionalFeature -Online -FeatureName 'Client-KeyboardFilter' -NoRestart -ErrorAction Stop
  $script:restart=$true
  Log "Keyboard Filter disabled; restart needed: $($result.RestartNeeded)"
 }else {throw "Unexpected feature state $($feature.State); check after reboot"}
}
# Remove only the Keyboard Filter registry values named in the original file.
$kf='HKLM:\SOFTWARE\Microsoft\Windows Embedded\KeyboardFilter'
$names=@('Alt','Alt+F4','Alt+Space','Alt+Tab','Alt+Win','Application','BreakoutKeyScanCode','BrowserBack','BrowserFavorites','BrowserForward','BrowserHome','BrowserRefresh','BrowserSearch','BrowserStop','Ctrl','Ctrl+Alt+Del','Ctrl+Esc','Ctrl+F4','Ctrl+Tab','Ctrl+Win','Ctrl+Win+F','DisableKeyboardFilterForAdministrators','Escape','F21','ForceOffAccessibility','LaunchApp1','LaunchApp2','LaunchMail','LaunchMediaSelect','LShift+LAlt+NumLock','LShift+LAlt+PrintScrn','MediaNext','MediaPlayPause','MediaPrev','MediaStop','Shift','Shift+Ctrl+Esc','Shift+Win','VolumeDown','VolumeMute','VolumeUp','Win++','Win+,','Win+-','Win+.','Win+/','Win+B','Win+Break','Win+C','Win+D','Win+Down','Win+E','Win+Enter','Win+Esc','Win+F','Win+F1','Win+H','Win+Home','Win+I','Win+J','Win+K','Win+L','Win+Left','Win+M','Win+O','Win+P','Win+PageDown','Win+PageUp','Win+Q','Win+R','Win+Right','Win+Shift+Down','Win+Shift+Left','Win+Shift+Right','Win+Shift+Up','Win+Space','Win+T','Win+Tab','Win+U','Win+Up','Win+V','Win+W','Win+Z','Windows')
foreach($name in $names){$n=$name;Step "Remove Keyboard Filter registry value $n" {RemoveValue $kf $n}}
# Do not delete KBFServiceIsRunning; it is service state, not a lockdown rule.
Log "Unlock completed. Failures=$script:failures; RestartRequired=$script:restart. No restart initiated."
if($script:failures){exit 1}else{exit 0}
