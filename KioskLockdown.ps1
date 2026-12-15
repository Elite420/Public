# Catalogue PC lockdown - Windows PowerShell 5.1, run elevated / SYSTEM, 64-bit.
# Logging: console and C:\temp\catlog.txt (latest run only).
# No automatic reboot. Exit 0 success, 1 partial failure, 2 prerequisite failure.
# IMPORTANT: No supported way to completely disable Keyboard Filter breakout is verified.
# The scancode map may prevent physical Windows-key breakout but must be tested.
# Registry keys are created only when absent, avoiding destructive recreation.
$ErrorActionPreference='Stop'
$log='C:\temp\catlog.txt'
New-Item -Path 'C:\temp' -ItemType Directory -Force | Out-Null
[System.IO.File]::WriteAllText($log, '')
$script:fail=0; $script:restart=$false
function Log([string]$message,[string]$level='INFO') {
 $line='{0} [{1}] {2}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'),$level,$message
 Write-Host $line
 Add-Content -LiteralPath $log -Value $line -Encoding UTF8
}
function Step([string]$label,[scriptblock]$action) {
 try { & $action; Log "OK: $label" } catch { $script:fail++; Log "FAILED: $label - $($_.Exception.Message)" 'ERROR' }
}
function Reg([string]$path,[string]$name,[object]$value,[string]$kind='DWord') {
 if (-not (Test-Path -LiteralPath $path -PathType Container)) {
  New-Item -Path $path -Force -ErrorAction Stop | Out-Null
 }
 New-ItemProperty -Path $path -Name $name -Value $value -PropertyType $kind -Force | Out-Null
 $actual=(Get-ItemProperty -LiteralPath $path -Name $name).$name
 if ($kind -eq 'Binary') { if ([Convert]::ToBase64String([byte[]]$actual) -ne [Convert]::ToBase64String([byte[]]$value)) {throw "Readback mismatch: $path\$name"} }
 elseif ([string]$actual -cne [string]$value) {throw "Readback mismatch: $path\$name"}
}
Log 'Catalogue lockdown deployment started.'
if (-not [Environment]::Is64BitProcess) {Log 'Run with 64-bit Windows PowerShell.' 'ERROR'; exit 2}
$id=[Security.Principal.WindowsIdentity]::GetCurrent(); $principal=New-Object Security.Principal.WindowsPrincipal($id)
if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {Log 'Administrator or SYSTEM rights required.' 'ERROR'; exit 2}
Log "Computer=$env:COMPUTERNAME; Identity=$($id.Name); OS=$([Environment]::OSVersion.Version)"
$edge='HKLM:\SOFTWARE\Policies\Microsoft\Edge'
Step 'Edge kiosk address editing' {Reg $edge 'KioskAddressBarEditingEnabled' 0}
$allow=@(
'sunshinecoast.qld.gov.au','sunshinecoast.spydus.com','translink.com.au','cerge.app','scc.qld.gov.au','peterpal.com.au','company.overdrive.com','publishdrive.com','draft2digital.com','slq.qld.gov.au','ned.gov.au','qld.gov.au','assets-au-scc.kc-usercontent.com','google.com/maps','books.google.com.au','books.google.com','google.com.au/books','google.com/books','librarything.com','sunshinecoast.bookable.net.au','sunshinecoastlibraries.events.mylibrary.digital','payment.securepay.com.au','src.mastercard.com','vice-prod.sdiapi.com','fonts.googleapis.com','paynow.pmnts.io')
for($i=0;$i -lt $allow.Count;$i++){ $n=[string]($i+1); $v=$allow[$i]; Step "Edge allowlist $n = $v" {Reg "$edge\URLAllowlist" $n $v 'String'} }
Step 'Edge blocklist all other URLs' {Reg "$edge\URLBlocklist" '1' '*' 'String'}
$explorer='HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\Explorer'
$system='HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System'
$entries=@(
 @($explorer,'NoControlPanel',1),
 @('HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsCopilot','TurnOffWindowsCopilot',1),
 @('HKLM:\SOFTWARE\Policies\Microsoft\Windows\DataCollection','DoNotShowFeedbackNotifications',1),
 @($explorer,'NoWinKeys',1),
 @($system,'DisableTaskMgr',1),
 @($explorer,'NoRun',1),
 @('HKLM:\SOFTWARE\Policies\Microsoft\Windows\System','DisableCMD',1),
 @($edge,'DeveloperToolsAvailability',2),
 @($edge,'ExtensionsEnabled',0),
 @($edge,'BrowserAddProfileEnabled',0),
 @($edge,'BrowserGuestModeEnabled',0),
 @($edge,'PasswordManagerEnabled',0),
 @($edge,'AutofillAddressEnabled',0),
 @($edge,'DownloadRestrictions',3),
 @($edge,'DefaultFileSystemReadGuardSetting',2),
 @($edge,'DefaultFileSystemWriteGuardSetting',2)
)
foreach($entry in $entries){$p=[string]$entry[0];$n=[string]$entry[1];$v=[int]$entry[2];Step "Registry $n=$v" {Reg $p $n $v}}
# Disable physical left/right Windows keys and Copilot key using one combined map.
# This is defense in depth, NOT a documented way to disable Keyboard Filter breakout.
# A Windows restart is required for this mapping to take effect.
$keyboard='HKLM:\SYSTEM\CurrentControlSet\Control\Keyboard Layout'
$map=[byte[]](0,0,0,0,0,0,0,0,4,0,0,0,0,0,0x5B,0xE0,0,0,0x5C,0xE0,0,0,0x6E,0xE0,0,0,0,0)
Step 'Apply combined Windows-key and Copilot-key scancode map' {
 Reg $keyboard 'Scancode Map' $map 'Binary'
 $script:restart=$true
}
# Keyboard Filter is supported on Enterprise, Education and IoT Enterprise editions.
$feature=$null
try {$feature=Get-WindowsOptionalFeature -Online -FeatureName 'Client-KeyboardFilter' -ErrorAction Stop} catch { $script:fail++;Log "Keyboard Filter unavailable: $($_.Exception.Message)" 'ERROR' }
if($feature){
 Log "Keyboard Filter feature state: $($feature.State)"
 if($feature.State -ne 'Enabled'){
  Step 'Enable Windows Keyboard Filter optional feature' {
   $result=Enable-WindowsOptionalFeature -Online -FeatureName 'Client-KeyboardFilter' -All -NoRestart -ErrorAction Stop
   $script:restart=$true
   Log "Feature enable result: $($result.RestartNeeded)"
  }
 }
}
# WMI provider may not be available until the feature has been enabled and rebooted.
$ns='root/standardcimv2/embedded'
$providerReady=$false
try { $null=Get-CimClass -Namespace $ns -ClassName WEKF_PredefinedKey -ErrorAction Stop; $providerReady=$true }
catch { Log "Keyboard Filter WMI provider not yet available: $($_.Exception.Message)" 'WARN' }
# Preserve source rule list; adjust administrator exemption and use WMI when available.
$kf='HKLM:\SOFTWARE\Microsoft\Windows Embedded\KeyboardFilter'
$rules=[ordered]@{
 'Alt'='Allowed';'Alt+F4'='Blocked';'Alt+Space'='Blocked';'Alt+Tab'='Blocked';'Alt+Win'='Blocked';'Application'='Blocked';
 'BrowserBack'='Allowed';'BrowserFavorites'='Blocked';'BrowserForward'='Allowed';'BrowserHome'='Allowed';'BrowserRefresh'='Allowed';'BrowserSearch'='Blocked';'BrowserStop'='Allowed';
 'Ctrl'='Allowed';'Ctrl+Alt+Del'='Blocked';'Ctrl+Esc'='Blocked';'Ctrl+F4'='Blocked';'Ctrl+Tab'='Blocked';'Ctrl+Win'='Blocked';'Ctrl+Win+F'='Blocked';
 'Escape'='Blocked';'F21'='Blocked';'LaunchApp1'='Blocked';'LaunchApp2'='Blocked';'LaunchMail'='Blocked';'LaunchMediaSelect'='Blocked';
 'LShift+LAlt+NumLock'='Blocked';'LShift+LAlt+PrintScrn'='Blocked';'MediaNext'='Blocked';'MediaPlayPause'='Blocked';'MediaPrev'='Blocked';'MediaStop'='Allowed';
 'Shift'='Allowed';'Shift+Ctrl+Esc'='Blocked';'Shift+Win'='Blocked';'VolumeDown'='Blocked';'VolumeMute'='Allowed';'VolumeUp'='Blocked';
 'Win++'='Blocked';'Win+,'='Blocked';'Win+-'='Blocked';'Win+.'='Blocked';'Win+/'='Blocked';'Win+B'='Blocked';'Win+Break'='Blocked';'Win+C'='Blocked';'Win+D'='Blocked';'Win+Down'='Blocked';'Win+E'='Blocked';'Win+Enter'='Blocked';'Win+Esc'='Blocked';'Win+F'='Blocked';'Win+F1'='Blocked';'Win+H'='Blocked';'Win+Home'='Blocked';'Win+I'='Blocked';'Win+J'='Blocked';'Win+K'='Blocked';'Win+L'='Blocked';'Win+Left'='Blocked';'Win+M'='Blocked';'Win+O'='Blocked';'Win+P'='Blocked';'Win+PageDown'='Blocked';'Win+PageUp'='Blocked';'Win+Q'='Blocked';'Win+R'='Blocked';'Win+Right'='Blocked';'Win+Shift+Down'='Blocked';'Win+Shift+Left'='Blocked';'Win+Shift+Right'='Blocked';'Win+Shift+Up'='Blocked';'Win+Space'='Blocked';'Win+T'='Blocked';'Win+Tab'='Blocked';'Win+U'='Blocked';'Win+Up'='Blocked';'Win+V'='Blocked';'Win+W'='Blocked';'Win+Z'='Blocked';'Windows'='Blocked'
}
foreach($key in $rules.Keys){$k=$key;$v=$rules[$key];Step "KeyboardFilter registry $k=$v" {Reg $kf $k $v 'String'}}
foreach($pair in @(@('BreakoutKeyScanCode',91),@('DisableKeyboardFilterForAdministrators',1),@('ForceOffAccessibility',0))){$n=[string]$pair[0];$v=[int]$pair[1];Step "KeyboardFilter registry $n" {Reg $kf $n $v}}
# KBFServiceIsRunning is status, not a supported control; do not force it to 1.
Log 'Keyboard Filter has no verified supported disable-breakout setting. Physical Windows keys are remapped, but breakout suppression is NOT guaranteed.' 'WARN'
if($providerReady){
 $settings=@{'DisableKeyboardFilterForAdministrators'='true';'ForceOffAccessibility'='false';'BreakoutKeyScanCode'='91'}
 foreach($name in $settings.Keys){$n=$name;$v=$settings[$name];Step "WMI setting $n=$v" {
  $obj=Get-CimInstance -Namespace $ns -ClassName WEKF_Settings -Filter "Name='$n'" -ErrorAction Stop
  if(-not $obj){throw 'Setting not found'}
  Set-CimInstance -InputObject $obj -Property @{Value=$v} -ErrorAction Stop
  $check=Get-CimInstance -Namespace $ns -ClassName WEKF_Settings -Filter "Name='$n'"
  if([string]$check.Value -ine $v -and -not ($n -eq 'BreakoutKeyScanCode' -and [string]$check.Value -eq '0x5b')){throw "Readback $($check.Value) differs from $v"}
 }}
 $pre=@{};Get-CimInstance -Namespace $ns -ClassName WEKF_PredefinedKey | ForEach-Object {$pre[$_.Id]=$_.Id}
 $custom=@{};Get-CimInstance -Namespace $ns -ClassName WEKF_CustomKey | ForEach-Object {$custom[$_.Id]=$_.Id}
 foreach($key in $rules.Keys){
  $k=$key;$block=($rules[$key] -eq 'Blocked')
  # WMI may name some rules differently from the exported registry representation.
  $id=$null;$class=$null
  if($pre.ContainsKey($k)){$id=$pre[$k];$class='WEKF_PredefinedKey'}
  elseif($custom.ContainsKey($k)){$id=$custom[$k];$class='WEKF_CustomKey'}
  if($id){Step "WMI $class $k block=$block" {
   $obj=Get-CimInstance -Namespace $ns -ClassName $class | Where-Object {$_.Id -eq $id} | Select-Object -First 1
   Set-CimInstance -InputObject $obj -Property @{Enabled=$block} -ErrorAction Stop
   $check=Get-CimInstance -Namespace $ns -ClassName $class | Where-Object {$_.Id -eq $id} | Select-Object -First 1
   if([bool]$check.Enabled -ne $block){throw 'Readback mismatch'}
  }}
  elseif($block){
   # Custom WMI rule: add only valid combinations, report any unsupported names.
   Step "WMI custom rule $k" {
    $r=Invoke-CimMethod -Namespace $ns -ClassName WEKF_CustomKey -MethodName Add -Arguments @{CustomKey=$k} -ErrorAction Stop
    if($r.ReturnValue -ne 0){throw "Add returned $($r.ReturnValue)"}
    $check=Get-CimInstance -Namespace $ns -ClassName WEKF_CustomKey | Where-Object {$_.Id -eq $k} | Select-Object -First 1
    if(-not $check -or -not $check.Enabled){throw 'Readback failed'}
   }
  } else {Log "Allowed rule $k not present in WMI; no existing block to disable." 'WARN'}
 }
}else{
 $script:fail++
 Log 'WMI configuration not completed. Re-run after reboot; registry entries alone are not proof of active Keyboard Filter rules.' 'ERROR'
}
Log "Deployment finished. Failures=$script:fail; RestartRequired=$script:restart. No restart initiated."
if($script:fail -gt 0){exit 1}else{exit 0}
