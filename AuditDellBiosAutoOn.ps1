#===========================================================================
# Dell BIOS Auto-On Audit
#===========================================================================

$LogFile = "C:\Temp\mclogface.txt"

# Desired settings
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
    # Install DellBIOSProvider if required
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
    # Display BIOS Information
    #---------------------------------------------------------------------

    Write-Host ""
    Write-Host "========================================================="
    Write-Host "CURRENT BIOS SETTINGS"
    Write-Host "========================================================="

    powershell.exe `
        -NoProfile `
        -ExecutionPolicy Bypass `
        -Command "
            Import-Module DellBIOSProvider
            Get-Item DellSmbios:\PowerManagement\AutoOn
            Get-Item DellSmbios:\PowerManagement\AutoOnHr
            Get-Item DellSmbios:\PowerManagement\AutoOnMn
        "

    #---------------------------------------------------------------------
    # Retrieve Current Values
    #---------------------------------------------------------------------

    $CurrentAutoOn = (
        powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "
            Import-Module DellBIOSProvider
            (Get-Item DellSmbios:\PowerManagement\AutoOn).CurrentValue
        "
    ).Trim()

    $CurrentAutoOnHr = [int](
        powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "
            Import-Module DellBIOSProvider
            (Get-Item DellSmbios:\PowerManagement\AutoOnHr).CurrentValue
        "
    )

    $CurrentAutoOnMn = [int](
        powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "
            Import-Module DellBIOSProvider
            (Get-Item DellSmbios:\PowerManagement\AutoOnMn).CurrentValue
        "
    )

    Write-Host ""
    Write-Host "========================================================="
    Write-Host "SUMMARY"
    Write-Host "========================================================="
    Write-Host "Current AutoOn   : $CurrentAutoOn"
    Write-Host "Current AutoOnHr : $CurrentAutoOnHr"
    Write-Host "Current AutoOnMn : $CurrentAutoOnMn"

    Write-Host ""
    Write-Host "Expected AutoOn   : $DesiredAutoOn"
    Write-Host "Expected AutoOnHr : $DesiredAutoOnHr"
    Write-Host "Expected AutoOnMn : $DesiredAutoOnMn"

    Write-Host ""

    if (
        ($CurrentAutoOn -eq $DesiredAutoOn) -and
        ($CurrentAutoOnHr -eq $DesiredAutoOnHr) -and
        ($CurrentAutoOnMn -eq $DesiredAutoOnMn)
    )
    {
        Write-Host "#########################################################"
        Write-Host "# COMPLIANT"
        Write-Host "# BIOS Auto-On matches required configuration."
        Write-Host "#########################################################"
    }
    else
    {
        Write-Host "#########################################################"
        Write-Host "# NON-COMPLIANT"
        Write-Host "# BIOS Auto-On does not match required configuration."
        Write-Host "#"
        Write-Host "# Expected: $DesiredAutoOn $($DesiredAutoOnHr.ToString('00')):$($DesiredAutoOnMn.ToString('00'))"
        Write-Host "# Actual:   $CurrentAutoOn $($CurrentAutoOnHr.ToString('00')):$($CurrentAutoOnMn.ToString('00'))"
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
