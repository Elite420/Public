#===========================================================================
# Dell BIOS Auto-On Configuration
# Production Version
#===========================================================================

$LogFile = "C:\Temp\mclogface.txt"
$BIOSPassword = "delphi"

# Desired settings
$DesiredAutoOn   = "Everyday"
$DesiredAutoOnHr = 5
$DesiredAutoOnMn = 50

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
    Write-Host "Dell BIOS Auto-On Configuration"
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
    # Apply BIOS settings
    #---------------------------------------------------------------------

    $Commands = @(
        "Import-Module DellBIOSProvider; Set-Item DellSmbios:\PowerManagement\AutoOnHr $DesiredAutoOnHr -Password '$BIOSPassword'",
        "Import-Module DellBIOSProvider; Set-Item DellSmbios:\PowerManagement\AutoOnMn $DesiredAutoOnMn -Password '$BIOSPassword'",
        "Import-Module DellBIOSProvider; Set-Item DellSmbios:\PowerManagement\AutoOn $DesiredAutoOn -Password '$BIOSPassword'"
    )

    foreach ($Command in $Commands)
    {
        Write-Host ""
        Write-Host "Running:"
        Write-Host $Command

        powershell.exe `
            -NoProfile `
            -ExecutionPolicy Bypass `
            -Command $Command

        Write-Host "Exit Code: $LASTEXITCODE"

        if ($LASTEXITCODE -ne 0)
        {
            throw "Failed BIOS command: $Command"
        }
    }

    #---------------------------------------------------------------------
    # Verification
    #---------------------------------------------------------------------

    Write-Host ""
    Write-Host "========================================================="
    Write-Host "FINAL BIOS SETTINGS"
    Write-Host "========================================================="

    powershell.exe `
        -NoProfile `
        -ExecutionPolicy Bypass `
        -Command "Import-Module DellBIOSProvider; Get-Item DellSmbios:\PowerManagement\AutoOn; Get-Item DellSmbios:\PowerManagement\AutoOnHr; Get-Item DellSmbios:\PowerManagement\AutoOnMn"

    Write-Host ""
    Write-Host "#########################################################"
    Write-Host "# SUCCESS: BIOS COMMANDS COMPLETED"
    Write-Host "# Review values above."
    Write-Host "#########################################################"
}
catch
{
    Write-Host ""
    Write-Host "==================== FAILURE ===================="

    Write-Host "Message:"
    Write-Host $_.Exception.Message

    Write-Host ""

    Write-Host "Full Exception:"
    $_ | Format-List * -Force

    Write-Host ""

    Write-Host "Stack Trace:"
    Write-Host $_.ScriptStackTrace

    Write-Host ""
    Write-Host "================================================="

    exit 1
}
finally
{
    Write-Host ""
    Write-Host "Finished: $(Get-Date)"
    Stop-Transcript
}
