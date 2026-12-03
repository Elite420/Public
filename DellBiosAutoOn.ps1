#===========================================================================
# Dell BIOS Auto-On Configuration
#===========================================================================

$LogFile = "C:\Temp\mclogface.txt"

# Create log folder if needed
New-Item -Path (Split-Path $LogFile) -ItemType Directory -Force | Out-Null

# Start logging
Start-Transcript -Path $LogFile -Append -Force

Write-Host "================================================================="
Write-Host "Script started: $(Get-Date)"
Write-Host "================================================================="

$BIOSPassword = "delphi"
$AutoOnDay    = "EveryDay"
$AutoOnHour   = 6
$AutoOnMinute = 0

try {

    Write-Host "Checking for DellBIOSProvider module..."

    #===========================================================================
    # Install DellBIOSProvider if missing
    #===========================================================================

    if (-not (Get-Module -ListAvailable -Name DellBIOSProvider)) {

        Write-Host "DellBIOSProvider not found. Installing..."

        try {
            Write-Host "Setting PSGallery as trusted..."
            Set-PSRepository -Name PSGallery -InstallationPolicy Trusted -ErrorAction Stop

            Write-Host "Installing DellBIOSProvider..."
            Install-Module DellBIOSProvider `
                -Scope AllUsers `
                -Force `
                -AllowClobber `
                -ErrorAction Stop

            Write-Host "DellBIOSProvider installation completed."
        }
        catch {
            Write-Error "Failed to install DellBIOSProvider"
            Write-Error $_
            throw
        }
    }
    else {
        Write-Host "DellBIOSProvider already installed."
    }

    #===========================================================================
    # Import Module
    #===========================================================================

    Write-Host "Importing DellBIOSProvider..."

    try {
        Import-Module DellBIOSProvider -Force -ErrorAction Stop
        Write-Host "Module imported successfully."
    }
    catch {
        Write-Error "Unable to load DellBIOSProvider."
        Write-Error $_
        throw
    }

    #===========================================================================
    # Verify Dell PSDrive
    #===========================================================================

    Write-Host "Checking DellSmbios PSDrive..."

    $DellDrive = Get-PSDrive DellSmbios -ErrorAction SilentlyContinue

    if (-not $DellDrive) {
        throw "DellSmbios PSDrive not found. Device may not support DellBIOSProvider."
    }

    Write-Host "DellSmbios PSDrive found."

    # Useful diagnostics
    Write-Host ""
    Write-Host "PowerManagement path contents:"
    Get-ChildItem DellSmbios:\PowerManagement | Format-Table -AutoSize
    Write-Host ""

    #===========================================================================
    # Configure BIOS
    #===========================================================================

    Write-Host "Setting AutoOn = $AutoOnDay"

    Set-Item `
        -Path "DellSmbios:\PowerManagement\AutoOn" `
        -Value $AutoOnDay `
        -Password $BIOSPassword `
        -ErrorAction Stop

    Write-Host "Setting AutoOnHr = $AutoOnHour"

    Set-Item `
        -Path "DellSmbios:\PowerManagement\AutoOnHr" `
        -Value $AutoOnHour `
        -Password $BIOSPassword `
        -ErrorAction Stop

    Write-Host "Setting AutoOnMn = $AutoOnMinute"

    Set-Item `
        -Path "DellSmbios:\PowerManagement\AutoOnMn" `
        -Value $AutoOnMinute `
        -Password $BIOSPassword `
        -ErrorAction Stop

    Write-Host ""
    Write-Host "Auto-On configured successfully."
    Write-Host "Schedule: $AutoOnDay"
    Write-Host ("Time: {0:D2}:{1:D2}" -f $AutoOnHour, $AutoOnMinute)
}
catch {
    Write-Error ""
    Write-Error "SCRIPT FAILED"
    Write-Error $_
    Write-Error ($_ | Format-List * -Force | Out-String)
    exit 1
}
finally {
    Write-Host ""
    Write-Host "Script finished: $(Get-Date)"
    Stop-Transcript
}
