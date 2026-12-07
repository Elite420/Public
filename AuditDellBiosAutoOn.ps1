#===========================================================================
# Dell BIOS Auto-On Audit
# Read-Only Audit Script
#===========================================================================

$LogFile = "C:\Temp\mclogface.txt"

# Desired settings for comparison
$DesiredAutoOn   = "Everyday"
$DesiredAutoOnHr = 6
$DesiredAutoOnMn = 0

# Create log directory
New-Item -Path (Split-Path $LogFile) -ItemType Directory -Force | Out-Null

# Start with a fresh log each run
if (Test-Path $LogFile)
{
    Remove-Item $LogFile -Force -ErrorAction SilentlyContinue
}

Start-Transcript -Path $LogFile -Force

try
{
    Write-Host "========================================================="
    Write-Host "Dell BIOS Auto-On Audit"
    Write-Host "Started: $(Get-Date)"
    Write-Host "Computer: $env:COMPUTERNAME"
    Write-Host "User: $(whoami)"
    Write-Host "========================================================="

    #---------------------------------------------------------------------
    # Install DellBIOSProvider if missing
    #---------------------------------------------------------------------

    if (-not (Get-Module -ListAvailable -Name DellBIOSProvider))
    {
        Write-Host ""
        Write-Host "DellBIOSProvider not found. Installing..."

        [Net.ServicePointManager]::SecurityProtocol =
            [Net.SecurityProtocolType]::Tls12

        Install-PackageProvider `
            -Name NuGet `
            -MinimumVersion 2.8.5.201 `
            -Force `
            -ForceBootstrap `
            -ErrorAction Stop

        Import-PackageProvider `
            -Name NuGet `
            -Force `
            -ErrorAction Stop

        Set-PSRepository `
            -Name PSGallery `
            -InstallationPolicy Trusted `
            -ErrorAction Stop

        Install-Module `
            -Name DellBIOSProvider `
            -Scope AllUsers `
            -Force `
            -AllowClobber `
            -ErrorAction Stop

        Write-Host "DellBIOSProvider installed successfully."
    }
    else
    {
        Write-Host ""
        Write-Host "DellBIOSProvider already installed."
    }

    #---------------------------------------------------------------------
    # Read BIOS Information
    #---------------------------------------------------------------------

    Write-Host ""
    Write-Host "========================================================="
    Write-Host "BIOS INFORMATION"
    Write-Host "========================================================="

    powershell.exe `
        -NoProfile `
        -ExecutionPolicy Bypass `
        -Command "Import-Module DellBIOSProvider; Get-Item DellSmbios:\PowerManagement\AutoOn; Get-Item DellSmbios:\PowerManagement\AutoOnHr; Get-Item DellSmbios:\PowerManagement\AutoOnMn; Get-ChildItem DellSmbios:\Security | Where-Object { `$_.Attribute -match 'Password' -or `$_.Attribute -match 'Lockout' }"

    #---------------------------------------------------------------------
    # Collect Values
    #---------------------------------------------------------------------

    $AuditValues = powershell.exe `
        -NoProfile `
        -ExecutionPolicy Bypass `
        -Command "
            Import-Module DellBIOSProvider
            `$AutoOn=(Get-Item DellSmbios:\PowerManagement\AutoOn).CurrentValue
            `$AutoOnHr=(Get-Item DellSmbios:\PowerManagement\AutoOnHr).CurrentValue
            `$AutoOnMn=(Get-Item DellSmbios:\PowerManagement\AutoOnMn).CurrentValue
            Write-Output ""`$AutoOn|`$AutoOnHr|`$AutoOnMn""
        "

    $Parts = $AuditValues.Trim().Split('|')

    $AutoOn   = $Parts[0]
    $AutoOnHr = [int]$Parts[1]
    $AutoOnMn = [int]$Parts[2]

    Write-Host ""
    Write-Host "========================================================="
    Write-Host "SUMMARY"
    Write-Host "========================================================="
    Write-Host "AutoOn   = $AutoOn"
    Write-Host "AutoOnHr = $AutoOnHr"
    Write-Host "AutoOnMn = $AutoOnMn"

    Write-Host ""

    if (
        $AutoOn -eq $DesiredAutoOn -and
        $AutoOnHr -eq $DesiredAutoOnHr -and
        $AutoOnMn -eq $DesiredAutoOnMn
    )
    {
        Write-Host "#########################################################"
        Write-Host "# COMPLIANT"
        Write-Host "# BIOS Auto-On is configured for Everyday at 06:00"
        Write-Host "#########################################################"
    }
    else
    {
        Write-Host "#########################################################"
        Write-Host "# NON-COMPLIANT"
        Write-Host "# Expected : Everyday 06:00"
        Write-Host "# Detected : $AutoOn $($AutoOnHr.ToString('00')):$($AutoOnMn.ToString('00'))"
        Write-Host "#########################################################"
    }

    Write-Host ""
    Write-Host "AUDIT COMPLETED SUCCESSFULLY"
}
catch
{
    Write-Host ""
    Write-Host "==================== AUDIT FAILED ===================="

    Write-Host "Message:"
    Write-Host $_.Exception.Message

    Write-Host ""

    Write-Host "Full Exception:"
    $_ | Format-List * -Force

    Write-Host ""

    Write-Host "======================================================"

    exit 1
}
finally
{
    Write-Host ""
    Write-Host "Finished: $(Get-Date)"
    Stop-Transcript
}
