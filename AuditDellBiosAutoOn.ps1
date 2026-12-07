param(
    [switch]$AuditOnly,
    [switch]$Configure,

    [string]$BIOSPassword = "",

    [string]$AutoOn = "Everyday",

    [int]$AutoOnHr = 6,

    [int]$AutoOnMn = 0
)

#===========================================================================
# Dell BIOS Auto-On Script
# Audit + Configure
#===========================================================================

$LogFile = "C:\Temp\mclogface.txt"

New-Item -Path (Split-Path $LogFile) -ItemType Directory -Force | Out-Null

if (Test-Path $LogFile)
{
    Remove-Item $LogFile -Force -ErrorAction SilentlyContinue
}

Start-Transcript -Path $LogFile -Force

try
{
    Write-Host "========================================================="
    Write-Host "Dell BIOS Auto-On"
    Write-Host "Started: $(Get-Date)"
    Write-Host "Computer: $env:COMPUTERNAME"
    Write-Host "User: $(whoami)"
    Write-Host "========================================================="

    if ($AuditOnly)
    {
        Write-Host "Mode: AUDIT"
    }
    elseif ($Configure)
    {
        Write-Host "Mode: CONFIGURE"
    }
    else
    {
        throw "Specify either -AuditOnly or -Configure"
    }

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
        Write-Host "DellBIOSProvider already installed."
    }

    #---------------------------------------------------------------------
    # Configuration Mode
    #---------------------------------------------------------------------

    if ($Configure)
    {
        if ([string]::IsNullOrWhiteSpace($BIOSPassword))
        {
            throw "BIOSPassword must be supplied when using -Configure"
        }

        Write-Host ""
        Write-Host "Applying configuration..."
        Write-Host "AutoOn   : $AutoOn"
        Write-Host "AutoOnHr : $AutoOnHr"
        Write-Host "AutoOnMn : $AutoOnMn"

        $Commands = @(
            "Import-Module DellBIOSProvider; Set-Item DellSmbios:\PowerManagement\AutoOnHr $AutoOnHr -Password '$BIOSPassword'",
            "Import-Module DellBIOSProvider; Set-Item DellSmbios:\PowerManagement\AutoOnMn $AutoOnMn -Password '$BIOSPassword'",
            "Import-Module DellBIOSProvider; Set-Item DellSmbios:\PowerManagement\AutoOn $AutoOn -Password '$BIOSPassword'"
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
    }

    #---------------------------------------------------------------------
    # Audit Section
    #---------------------------------------------------------------------

    Write-Host ""
    Write-Host "========================================================="
    Write-Host "CURRENT BIOS SETTINGS"
    Write-Host "========================================================="

    $CurrentAutoOn = (
        powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "
            Import-Module DellBIOSProvider
            (Get-Item DellSmbios:\PowerManagement\AutoOn).CurrentValue
        "
    ).Trim()

    $CurrentAutoOnHr = (
        powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "
            Import-Module DellBIOSProvider
            (Get-Item DellSmbios:\PowerManagement\AutoOnHr).CurrentValue
        "
    ).Trim()

    $CurrentAutoOnMn = (
        powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "
            Import-Module DellBIOSProvider
            (Get-Item DellSmbios:\PowerManagement\AutoOnMn).CurrentValue
        "
    ).Trim()

    $AdminPasswordSet = (
        powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "
            Import-Module DellBIOSProvider
            (Get-Item DellSmbios:\Security\IsAdminPasswordSet).CurrentValue
        "
    ).Trim()

    Write-Host "Current AutoOn   : $CurrentAutoOn"
    Write-Host "Current AutoOnHr : $CurrentAutoOnHr"
    Write-Host "Current AutoOnMn : $CurrentAutoOnMn"
    Write-Host "Admin Password Set : $AdminPasswordSet"

    if ($Configure)
    {
        Write-Host ""
        Write-Host "========================================================="
        Write-Host "CONFIGURATION RESULT"
        Write-Host "========================================================="

        if (
            $CurrentAutoOn -eq $AutoOn -and
            [int]$CurrentAutoOnHr -eq $AutoOnHr -and
            [int]$CurrentAutoOnMn -eq $AutoOnMn
        )
        {
            Write-Host "#########################################################"
            Write-Host "# SUCCESS"
            Write-Host "# BIOS settings match requested values."
            Write-Host "#########################################################"
        }
        else
        {
            Write-Host "#########################################################"
            Write-Host "# FAILURE"
            Write-Host "# BIOS settings do not match requested values."
            Write-Host "#########################################################"
            exit 1
        }
    }

    Write-Host ""
    Write-Host "Finished successfully."
}
catch
{
    Write-Host ""
    Write-Host "==================== FAILURE ===================="

    Write-Host $_.Exception.Message

    Write-Host ""

    $_ | Format-List * -Force

    exit 1
}
finally
{
    Write-Host ""
    Write-Host "Finished: $(Get-Date)"
    Stop-Transcript
}
