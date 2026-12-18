param(
    [switch]$AuditOnly,
    [switch]$Configure,

    [string]$BIOSPassword = "",

    [string]$AutoOn = "Everyday",

    [ValidateRange(0,23)]
    [int]$AutoOnHr = 6,

    [ValidateRange(0,59)]
    [int]$AutoOnMn = 0
)

#===========================================================================
# Dell BIOS Auto-On
# Universal Audit + Configuration Script
#
# Compatible with Windows PowerShell 5.1
# Designed for unattended Deep Freeze execution under SYSTEM
#
# BIOS write order:
#   1. AutoOn
#   2. AutoOnHr
#   3. AutoOnMn
#
# Each BIOS write runs in a separate PowerShell process.
#===========================================================================

$LogFile = "C:\Temp\mclogface.txt"
$ExitCode = 0
$TranscriptStarted = $false

#===========================================================================
# Logging
#===========================================================================

New-Item `
    -Path (Split-Path $LogFile) `
    -ItemType Directory `
    -Force `
    -ErrorAction Stop | Out-Null

Start-Transcript -Path $LogFile -Force -ErrorAction Stop | Out-Null

$TranscriptStarted = $true

#===========================================================================
# Helper: Execute Dell BIOS operation in a fresh PowerShell process
#===========================================================================

function Invoke-DellBIOSOperation
{
    param(
        [Parameter(Mandatory=$true)]
        [string]$Operation,

        [string]$Setting,

        [string]$Value,

        [string]$Password
    )

    $ChildScript = @'
param(
    [string]$Operation,
    [string]$Setting,
    [string]$Value,
    [string]$Password
)

$ErrorActionPreference = "Stop"

try
{
    Import-Module DellBIOSProvider -ErrorAction Stop

    if (-not (Get-PSDrive DellSmbios -ErrorAction SilentlyContinue))
    {
        throw "DellSmbios drive unavailable."
    }

    switch ($Operation)
    {
        "Read"
        {
            $Path = "DellSmbios:\PowerManagement\$Setting"

            $Result = Get-Item -Path $Path -ErrorAction Stop

            Write-Output $Result.CurrentValue
        }

        "ReadPassword"
        {
            $Result = Get-Item `
                -Path "DellSmbios:\Security\IsAdminPasswordSet" `
                -ErrorAction Stop

            Write-Output $Result.CurrentValue
        }

        "Write"
        {
            $Path = "DellSmbios:\PowerManagement\$Setting"

            Set-Item `
                -Path $Path `
                -Value $Value `
                -Password $Password `
                -ErrorAction Stop
        }

        default
        {
            throw "Unknown BIOS operation."
        }
    }

    exit 0
}
catch
{
    Write-Error $_.Exception.Message
    exit 1
}
'@

    # Encode the child script to avoid quoting problems.
    $EncodedCommand = [Convert]::ToBase64String(
        [Text.Encoding]::Unicode.GetBytes($ChildScript)
    )

    # Use environment variables to pass values to the child process.
    # This avoids embedding the password directly in the command text.

    $env:DELL_OPERATION = $Operation
    $env:DELL_SETTING   = $Setting
    $env:DELL_VALUE     = $Value
    $env:DELL_PASSWORD  = $Password

    try
    {
        $Wrapper = @'
$Operation = $env:DELL_OPERATION
$Setting   = $env:DELL_SETTING
$Value     = $env:DELL_VALUE
$Password  = $env:DELL_PASSWORD

$ErrorActionPreference = "Stop"

Import-Module DellBIOSProvider -ErrorAction Stop

switch ($Operation)
{
    "Read"
    {
        (Get-Item "DellSmbios:\PowerManagement\$Setting" -ErrorAction Stop).CurrentValue
    }

    "ReadPassword"
    {
        (Get-Item "DellSmbios:\Security\IsAdminPasswordSet" -ErrorAction Stop).CurrentValue
    }

    "Write"
    {
        Set-Item `
            -Path "DellSmbios:\PowerManagement\$Setting" `
            -Value $Value `
            -Password $Password `
            -ErrorAction Stop
    }
}
'@

        $EncodedWrapper = [Convert]::ToBase64String(
            [Text.Encoding]::Unicode.GetBytes($Wrapper)
        )

        $Output = & powershell.exe `
            -NoProfile `
            -NonInteractive `
            -ExecutionPolicy Bypass `
            -EncodedCommand $EncodedWrapper 2>&1

        $ChildExitCode = $LASTEXITCODE

        if ($ChildExitCode -ne 0)
        {
            throw "BIOS operation failed: $Operation $Setting. Details: $($Output | Out-String)"
        }

        return $Output
    }
    finally
    {
        Remove-Item Env:\DELL_OPERATION -ErrorAction SilentlyContinue
        Remove-Item Env:\DELL_SETTING   -ErrorAction SilentlyContinue
        Remove-Item Env:\DELL_VALUE     -ErrorAction SilentlyContinue
        Remove-Item Env:\DELL_PASSWORD  -ErrorAction SilentlyContinue
    }
}

#===========================================================================
# Main Script
#===========================================================================

try
{
    Write-Host "========================================================="
    Write-Host "Dell BIOS Auto-On"
    Write-Host "Started: $(Get-Date)"
    Write-Host "Computer: $env:COMPUTERNAME"
    Write-Host "User: $(whoami)"
    Write-Host "========================================================="

    #-----------------------------------------------------------------------
    # Validate operating mode
    #-----------------------------------------------------------------------

    if ($AuditOnly -and $Configure)
    {
        throw "Specify either -AuditOnly or -Configure, not both."
    }

    if (-not $AuditOnly -and -not $Configure)
    {
        throw "Specify either -AuditOnly or -Configure."
    }

    if ($AuditOnly)
    {
        Write-Host "Mode: AUDIT"
    }
    else
    {
        Write-Host "Mode: CONFIGURE"
    }

    #-----------------------------------------------------------------------
    # Install DellBIOSProvider if missing
    #-----------------------------------------------------------------------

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
            -ErrorAction Stop | Out-Null

        Import-PackageProvider `
            -Name NuGet `
            -Force `
            -ErrorAction Stop | Out-Null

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

    #-----------------------------------------------------------------------
    # Read initial BIOS configuration
    #-----------------------------------------------------------------------

    Write-Host ""
    Write-Host "========================================================="
    Write-Host "INITIAL BIOS SETTINGS"
    Write-Host "========================================================="

    $InitialAutoOn = (
        Invoke-DellBIOSOperation -Operation Read -Setting AutoOn
    ).ToString().Trim()

    $InitialAutoOnHr = (
        Invoke-DellBIOSOperation -Operation Read -Setting AutoOnHr
    ).ToString().Trim()

    $InitialAutoOnMn = (
        Invoke-DellBIOSOperation -Operation Read -Setting AutoOnMn
    ).ToString().Trim()

    $AdminPasswordSet = (
        Invoke-DellBIOSOperation -Operation ReadPassword
    ).ToString().Trim()

    Write-Host "AutoOn             : $InitialAutoOn"
    Write-Host "AutoOnHr           : $InitialAutoOnHr"
    Write-Host "AutoOnMn           : $InitialAutoOnMn"
    Write-Host "Admin Password Set : $AdminPasswordSet"

    #-----------------------------------------------------------------------
    # Configuration Mode
    #-----------------------------------------------------------------------

    if ($Configure)
    {
        if ([string]::IsNullOrWhiteSpace($BIOSPassword))
        {
            throw "BIOSPassword must be supplied when using -Configure."
        }

        Write-Host ""
        Write-Host "========================================================="
        Write-Host "REQUESTED CONFIGURATION"
        Write-Host "========================================================="

        Write-Host "AutoOn   : $AutoOn"
        Write-Host "AutoOnHr : $AutoOnHr"
        Write-Host "AutoOnMn : $AutoOnMn"

        #-------------------------------------------------------------------
        # Step 1: Enable Auto-On first
        #-------------------------------------------------------------------

        if ($InitialAutoOn -ne $AutoOn)
        {
            Write-Host ""
            Write-Host "STEP 1: Configuring AutoOn = $AutoOn"

            Invoke-DellBIOSOperation `
                -Operation Write `
                -Setting AutoOn `
                -Value $AutoOn `
                -Password $BIOSPassword | Out-Null

            Write-Host "AutoOn write completed."
        }
        else
        {
            Write-Host ""
            Write-Host "STEP 1: AutoOn already matches requested value."
        }

        #-------------------------------------------------------------------
        # Step 2: Configure hour
        #-------------------------------------------------------------------

        if ([int]$InitialAutoOnHr -ne $AutoOnHr)
        {
            Write-Host ""
            Write-Host "STEP 2: Configuring AutoOnHr = $AutoOnHr"

            Invoke-DellBIOSOperation `
                -Operation Write `
                -Setting AutoOnHr `
                -Value $AutoOnHr `
                -Password $BIOSPassword | Out-Null

            Write-Host "AutoOnHr write completed."
        }
        else
        {
            Write-Host ""
            Write-Host "STEP 2: AutoOnHr already matches requested value."
        }

        #-------------------------------------------------------------------
        # Step 3: Configure minute
        #-------------------------------------------------------------------

        if ([int]$InitialAutoOnMn -ne $AutoOnMn)
        {
            Write-Host ""
            Write-Host "STEP 3: Configuring AutoOnMn = $AutoOnMn"

            Invoke-DellBIOSOperation `
                -Operation Write `
                -Setting AutoOnMn `
                -Value $AutoOnMn `
                -Password $BIOSPassword | Out-Null

            Write-Host "AutoOnMn write completed."
        }
        else
        {
            Write-Host ""
            Write-Host "STEP 3: AutoOnMn already matches requested value."
        }
    }

    #-----------------------------------------------------------------------
    # Final Audit
    #-----------------------------------------------------------------------

    Write-Host ""
    Write-Host "========================================================="
    Write-Host "FINAL BIOS SETTINGS"
    Write-Host "========================================================="

    $CurrentAutoOn = (
        Invoke-DellBIOSOperation -Operation Read -Setting AutoOn
    ).ToString().Trim()

    $CurrentAutoOnHr = (
        Invoke-DellBIOSOperation -Operation Read -Setting AutoOnHr
    ).ToString().Trim()

    $CurrentAutoOnMn = (
        Invoke-DellBIOSOperation -Operation Read -Setting AutoOnMn
    ).ToString().Trim()

    Write-Host "AutoOn             : $CurrentAutoOn"
    Write-Host "AutoOnHr           : $CurrentAutoOnHr"
    Write-Host "AutoOnMn           : $CurrentAutoOnMn"
    Write-Host "Admin Password Set : $AdminPasswordSet"

    #-----------------------------------------------------------------------
    # Final Result
    #-----------------------------------------------------------------------

    if ($Configure)
    {
        Write-Host ""
        Write-Host "========================================================="
        Write-Host "CONFIGURATION RESULT"
        Write-Host "========================================================="

        if (
            ($CurrentAutoOn -eq $AutoOn) -and
            ([int]$CurrentAutoOnHr -eq $AutoOnHr) -and
            ([int]$CurrentAutoOnMn -eq $AutoOnMn)
        )
        {
            Write-Host "#########################################################"
            Write-Host "# SUCCESS"
            Write-Host "# BIOS settings match requested values."
            Write-Host "#########################################################"
        }
        else
        {
            throw "Final BIOS settings do not match requested configuration."
        }
    }
    else
    {
        Write-Host ""
        Write-Host "#########################################################"
        Write-Host "# AUDIT COMPLETED SUCCESSFULLY"
        Write-Host "#########################################################"
    }
}
catch
{
    $ExitCode = 1

    Write-Host ""
    Write-Host "#########################################################"
    Write-Host "# FAILURE"
    Write-Host "#########################################################"

    Write-Host "Message:"
    Write-Host $_.Exception.Message

    Write-Host ""
    Write-Host "Stack Trace:"
    Write-Host $_.ScriptStackTrace
}
finally
{
    Write-Host ""
    Write-Host "Finished: $(Get-Date)"

    if ($TranscriptStarted)
    {
        Stop-Transcript | Out-Null
    }
}

exit $ExitCode
