#Requires -Version 5.1
<#
.SYNOPSIS
    Monster Silent Mode / Performance Mode Toggle Utility (Universal Edition)
.DESCRIPTION
    Toggles between two fully reversible laptop modes via a single Desktop shortcut.
    The shortcut automatically renames itself to match the active mode:
    "Silent" or "Performance".

      - Silent Mode (Maximum Battery Life):
          * On supported Monster / Clevo laptops, switches Control Center to
            "Quiet Mode" via its official background service, suppresses (or
            auto-confirms) the GPU confirmation prompt, and physically powers off
            the discrete NVIDIA GPU (0 RPM fan).
          * On other laptops, safely disables the discrete GPU via Windows only
            after confirming an active integrated GPU (prevents black screen).
          * Creates and activates a dedicated, optimized "Monster Silent Battery"
            power plan — NEVER modifies Windows' built-in Balanced plan.
          * Restricts background Microsoft Store (UWP) apps and disables
            Windows transparency effects.
          * Lowers the display refresh rate to the lowest suitable supported rate
            (e.g., 165/144/240 Hz -> 60 Hz).
      - Performance Mode (Click Again):
          * Restores Control Center to "Performance Mode" and powers the discrete
            GPU back on.
          * Switches back to the previous Windows power plan (usually Balanced)
            and restores all modified settings cleanly.

    Privacy Notice:
      - Makes zero network or internet connections; collects no telemetry.
      - Contains no downloaded third-party binaries; uses only built-in Windows
        components and (when installed) the official local Control Center service.
      - Local state and logs (state.json, history.log) stay strictly in this folder.
#>
[CmdletBinding()]
param(
    [switch]$Status,
    [switch]$DryRun,
    [switch]$EnsurePlanOnly,
    [switch]$ResetPlan,
    [switch]$Install,
    [switch]$Uninstall,
    [ValidateSet('Toggle', 'Silent', 'Performance')]
    [string]$TargetMode = 'Toggle',
    [switch]$NoPause
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

try {
    $Host.UI.RawUI.WindowTitle = 'Monster Silent / Performance Mode Toggle'
} catch { }

# ==============================================================================
#  UNIVERSAL CONSTANTS (Zero hardcoded personal or hardware-specific IDs)
# ==============================================================================
$Script:Config = @{
    # Built-in Windows Balanced power scheme GUID (NEVER modified directly)
    BalancedBaseGuid     = '381b4222-f694-41f0-9685-ff5bb260df2e'
    CustomPlanName       = 'Monster Silent Battery'
    CustomPlanDesc       = 'Optimized power plan for silent operation and maximum battery life'

    # Power subgroup and setting GUIDs
    SubProcessor         = '54533251-82be-4824-96c1-47b60b740d00'
    GuidPerfBoostMode    = 'be337238-0d82-4146-a960-4f3749d470c7'
    GuidProcThrottleMax  = 'bc5038f7-23e0-4960-96da-33abaf5935ec'
    GuidProcThrottleMax1 = 'bc5038f7-23e0-4960-96da-33abaf5935ed'
    GuidProcThrottleMin  = '893dee8e-2bef-41e0-89c6-b55d0929964c'
    GuidProcThrottleMin1 = '893dee8e-2bef-41e0-89c6-b55d0929964d'
    GuidPerfEpp          = '36687f9e-e3a5-4dbf-b1dc-15eb381c6863'
    GuidPerfEpp1         = '36687f9e-e3a5-4dbf-b1dc-15eb381c6864'
    GuidSysCoolPol       = '94d3a615-a899-4ac5-ae2b-e4d8f634367f'

    SubPciExpress        = '501a4d13-42af-4429-9fd1-a8218c268e20'
    GuidAspm             = 'ee12f906-d277-404b-b6da-e5fa1a576df5'

    SubWireless          = '19cbb8fa-5279-450e-9fac-8a3d5fedd0c1'
    GuidWirelessPower    = '12bbebe6-58d6-4636-95bb-3217ef867c1a'

    SubUsb               = '2a737441-1930-4402-8d77-b2bebba308a3'
    GuidUsbSuspend       = '48e6b7a6-50f5-4782-a5d4-53bb8f07e226'

    SubIntelGraphics     = '44f3beca-a7c0-460e-9df2-bb8b99e0cba6'
    GuidIntelGfxPlan     = '3619c3f2-afb2-4afc-b0e9-e7fef372de36'

    SubEnergySaver       = 'de830923-a562-41af-a086-e3a2c6bad2da'
    GuidEsThreshold      = 'e69653ca-cf7f-4f05-aa73-cb833fa90ad4'
    GuidEsPolicy         = '5c5bb349-ad29-4ee2-9d0b-2b25270f7a81'

    SubDesktopBg         = '0d7dbae2-4294-402a-ba8e-26777e8488cd'
    GuidSlideshow        = '309dce9b-bef4-4119-9921-a851fb12f0f4'

    SubMultimedia        = '9596fb26-9850-41fd-ac3e-f7c3c00afd4b'
    GuidVideoPlayback    = '34c7b99f-9a6d-4b3c-8dc7-b6693b78cef4'

    SubSleep             = '238c9fa8-0aad-41ed-83f4-97be242c8f20'
    GuidWakeTimers       = 'bd3b718a-0680-4d9d-8ab2-e1d2b4ac806d'
    GuidSleepIdle        = '29f6c1db-86da-48c5-9fdb-f2b67b1f44da'

    SubDisplay           = '7516b95f-f776-4464-8c53-06167f40cc99'
    GuidDisplayIdle      = '3c0bc021-c8a8-4e07-a973-6b14cbcb2b7e'

    # Reversible per-user (HKCU) registry settings
    BgAppsRegPath        = 'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\BackgroundAccessApplications'
    BgAppsValueName      = 'GlobalUserDisabled'

    ThemeRegPath         = 'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Themes\Personalize'
    TransparencyName     = 'EnableTransparency'

    # Monster / Clevo Control Center (DCHU) component names
    DchuServiceName      = 'CCDCHUService'
    FnKeyAppxName        = 'CLEVOCO.FnhotkeysandOSD'
    OutLogName           = 'OutLog'
    OutLogSource         = 'PowerBIOSServer_Out'
    InLogName            = 'PowerBiosServerLog'
    InLogSource          = 'PowerBiosServerSource'

    # Clevo ModeType values (AppSettings Page 1, Offset 1 -> 0x0101)
    CcModeQuiet          = 0
    CcModePowerSaving    = 1
    CcModePerformance    = 2
    CcModeEntertainment  = 3
    CcModeQuietPlus      = 4

    IconRelPath          = 'assets\icon.ico'
    PreferredBatteryHz   = 60
    MinSafeBatteryHz     = 48
    MaxLogLines          = 160
}

$Script:SystemRoot      = if ($env:SystemRoot) { $env:SystemRoot } else { 'C:\Windows' }
$Script:ProgramFilesX86 = if (${env:ProgramFiles(x86)}) { ${env:ProgramFiles(x86)} } else { 'C:\Program Files (x86)' }
$Script:ProgramFilesX64 = if ($env:ProgramFiles) { $env:ProgramFiles } else { 'C:\Program Files' }

$Script:ScriptDir  = if ($PSScriptRoot) { $PSScriptRoot } else { Split-Path -Parent $MyInvocation.MyCommand.Path }
$Script:ScriptPath = $PSCommandPath
$Script:ScriptLeaf = Split-Path -Leaf $PSCommandPath
$Script:StateFile  = Join-Path $Script:ScriptDir 'state.json'
$Script:LogFile    = Join-Path $Script:ScriptDir 'history.log'

$Script:HasWarning = $false
$Script:HasError   = $false

# ==============================================================================
#  HELPER FUNCTIONS
# ==============================================================================
function Get-ObjProp {
    param(
        $Object,
        [Parameter(Mandatory)][string]$Name,
        $Default = $null
    )
    if ($null -eq $Object) { return $Default }
    if ($Object -is [System.Collections.IDictionary]) {
        if ($Object.Contains($Name)) { return $Object[$Name] }
        return $Default
    }
    $prop = $Object.PSObject.Properties[$Name]
    if ($null -ne $prop) { return $prop.Value }
    return $Default
}

function Resolve-ShortcutIconLocation {
    $customIcon = Join-Path $Script:ScriptDir $Script:Config.IconRelPath
    if (Test-Path -LiteralPath $customIcon) {
        return "$customIcon,0"
    }
    return (Join-Path $Script:SystemRoot 'System32\powercpl.dll') + ',0'
}

function Invoke-NativeCommand {
    param(
        [Parameter(Mandatory)][string]$FilePath,
        [string[]]$Arguments = @()
    )
    $prevEap = $ErrorActionPreference
    try {
        # Prevent PowerShell 5.1 from turning native stderr output into a terminating error
        $ErrorActionPreference = 'Continue'
        $raw  = @(& $FilePath @Arguments 2>&1)
        $code = $LASTEXITCODE
        $lines = @($raw | ForEach-Object { "$_" })
        return [PSCustomObject]@{
            ExitCode = $code
            Lines    = $lines
            Text     = ($lines -join [Environment]::NewLine)
        }
    } catch {
        return [PSCustomObject]@{
            ExitCode = -1
            Lines    = @("$($_.Exception.Message)")
            Text     = "$($_.Exception.Message)"
        }
    } finally {
        $ErrorActionPreference = $prevEap
    }
}

function Write-Log {
    param([string]$Message)
    if ($DryRun) { return }
    try {
        $ts = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
        Add-Content -LiteralPath $Script:LogFile -Value "[$ts] $Message" -Encoding UTF8 -ErrorAction Stop
        $lines = @(Get-Content -LiteralPath $Script:LogFile -Encoding UTF8 -ErrorAction Stop)
        if ($lines.Count -gt $Script:Config.MaxLogLines) {
            $lines | Select-Object -Last $Script:Config.MaxLogLines | Set-Content -LiteralPath $Script:LogFile -Encoding UTF8
        }
    } catch { }
}

function Write-Step {
    param(
        [ValidateSet('OK', 'INFO', 'SKIP', 'WARN', 'ERROR')]
        [string]$Level,
        [string]$Message
    )
    $color = switch ($Level) {
        'OK'    { 'Green' }
        'INFO'  { 'Cyan' }
        'SKIP'  { 'DarkGray' }
        'WARN'  { 'Yellow'; $Script:HasWarning = $true }
        'ERROR' { 'Red';    $Script:HasError   = $true }
    }
    $tag = switch ($Level) {
        'OK'    { '[OK]    ' }
        'INFO'  { '[INFO]  ' }
        'SKIP'  { '[SKIP]  ' }
        'WARN'  { '[WARN]  ' }
        'ERROR' { '[ERROR] ' }
    }
    Write-Host "$tag$Message" -ForegroundColor $color
    Write-Log "$tag$Message"
}

function Test-IsAdmin {
    try {
        $identity  = [Security.Principal.WindowsIdentity]::GetCurrent()
        $principal = New-Object Security.Principal.WindowsPrincipal($identity)
        return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    } catch {
        return $false
    }
}

function Invoke-SelfElevate {
    $argList = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$($Script:ScriptPath)`"")
    if ($Install) {
        $argList += '-Install'
    } elseif ($Uninstall) {
        $argList += '-Uninstall'
    } elseif ($EnsurePlanOnly) {
        $argList += '-EnsurePlanOnly'
        if ($ResetPlan) { $argList += '-ResetPlan' }
    } elseif ($TargetMode -ne 'Toggle') {
        $argList += @('-TargetMode', $TargetMode)
    }
    if ($NoPause) {
        $argList += '-NoPause'
    }
    try {
        Start-Process -FilePath 'powershell.exe' -ArgumentList $argList -Verb RunAs -ErrorAction Stop | Out-Null
        exit 0
    } catch {
        Write-Host ''
        Write-Host '[CANCELLED] Administrator permission was denied. No changes were made.' -ForegroundColor Yellow
        if (-not $NoPause) {
            Start-Sleep -Seconds 3
        }
        exit 1
    }
}

# ==============================================================================
#  DYNAMIC GPU DISCOVERY AND SAFETY GUARDS (Language-Independent)
# ==============================================================================
function Convert-PnpDeviceToAdapter {
    param([Parameter(Mandatory)]$Dev)
    $instanceId = "$($Dev.InstanceId)".Trim()
    if (-not $instanceId) { return $null }

    $friendly = ''
    if ($null -ne $Dev.PSObject.Properties['FriendlyName'] -and $Dev.FriendlyName) {
        $friendly = "$($Dev.FriendlyName)".Trim()
    }
    $mfr = ''
    if ($null -ne $Dev.PSObject.Properties['Manufacturer'] -and $Dev.Manufacturer) {
        $mfr = "$($Dev.Manufacturer)".Trim()
    }

    $present = $true
    if ($null -ne $Dev.PSObject.Properties['Present']) {
        $present = [bool]$Dev.Present
    }
    $problem = ''
    if ($null -ne $Dev.PSObject.Properties['Problem'] -and $null -ne $Dev.Problem) {
        $problem = "$($Dev.Problem)"
    }
    $rawStatus = ''
    if ($null -ne $Dev.PSObject.Properties['Status'] -and $null -ne $Dev.Status) {
        $rawStatus = "$($Dev.Status)"
    }

    $status = if (-not $present -or $problem -eq 'CM_PROB_PHANTOM') {
        'Disconnected'
    } elseif ($problem -eq 'CM_PROB_DISABLED' -or $rawStatus -eq 'Error') {
        if ($problem -eq 'CM_PROB_DISABLED') { 'Disabled' } else { 'Error' }
    } elseif ($rawStatus -eq 'OK') {
        'Started'
    } else {
        if ($rawStatus) { $rawStatus } else { 'Unknown' }
    }

    return [PSCustomObject]@{
        InstanceId   = $instanceId
        Description  = $friendly
        Manufacturer = $mfr
        Status       = $status
    }
}

function Parse-PnpXmlDevices {
    param([string]$XmlText)
    $devices = @()
    if (-not $XmlText) { return $devices }
    try {
        [xml]$doc = $XmlText
        $nodes = @($doc.SelectNodes('//Device'))
        foreach ($n in $nodes) {
            $id = "$($n.GetAttribute('InstanceId'))".Trim()
            if (-not $id) { continue }
            $rawStatus = "$($n.Status)".Trim()
            $normStatus = switch -Regex ($rawStatus) {
                '^(Started|OK)$'        { 'Started'; break }
                '^Disconnected$'        { 'Disconnected'; break }
                '^Disabled$'            { 'Disabled'; break }
                default                 { if ($rawStatus) { $rawStatus } else { 'Unknown' } }
            }
            $devices += [PSCustomObject]@{
                InstanceId   = $id
                Description  = "$($n.DeviceDescription)".Trim()
                Manufacturer = "$($n.ManufacturerName)".Trim()
                Status       = $normStatus
            }
        }
    } catch { }
    return $devices
}

function Parse-PnpDeviceBlocks {
    param([string[]]$Lines)
    $devices = @()
    $current = $null
    foreach ($rawLine in $Lines) {
        $line = "$rawLine".TrimEnd()
        if ($line -match '^\s*Instance ID:\s*(.+)$') {
            if ($null -ne $current) { $devices += [PSCustomObject]$current }
            $current = [ordered]@{
                InstanceId   = $Matches[1].Trim()
                Description  = ''
                Manufacturer = ''
                Status       = 'Unknown'
            }
        } elseif ($null -ne $current) {
            if ($line -match '^\s*Device Description:\s*(.+)$') {
                $current['Description'] = $Matches[1].Trim()
            } elseif ($line -match '^\s*Manufacturer Name:\s*(.+)$') {
                $current['Manufacturer'] = $Matches[1].Trim()
            } elseif ($line -match '^\s*Status:\s*(.+)$') {
                $current['Status'] = $Matches[1].Trim()
            }
        }
    }
    if ($null -ne $current) { $devices += [PSCustomObject]$current }
    return $devices
}

function Get-LaptopGpuAdapters {
    $byId = @{}

    # Method 1: Language-independent Get-PnpDevice (CIM)
    try {
        if (Get-Command -Name 'Get-PnpDevice' -ErrorAction SilentlyContinue) {
            $pnpDevs = @(Get-PnpDevice -Class Display -ErrorAction Stop)
            foreach ($pd in $pnpDevs) {
                $conv = Convert-PnpDeviceToAdapter -Dev $pd
                if ($null -ne $conv) {
                    $key = $conv.InstanceId.ToUpperInvariant()
                    if (-not $byId.ContainsKey($key)) {
                        $byId[$key] = $conv
                    }
                }
            }
        }
    } catch { }

    # Method 2: pnputil XML output (locale-neutral structure)
    if ($byId.Count -eq 0) {
        foreach ($pnpArgs in @(
            @('/enum-devices', '/class', 'Display', '/format', 'xml'),
            @('/enum-devices', '/class', 'Display', '/disconnected', '/format', 'xml')
        )) {
            $res = Invoke-NativeCommand -FilePath 'pnputil.exe' -Arguments $pnpArgs
            if ($res.ExitCode -eq 0 -and $res.Text) {
                foreach ($dev in @(Parse-PnpXmlDevices -XmlText $res.Text)) {
                    $key = $dev.InstanceId.ToUpperInvariant()
                    if (-not $byId.ContainsKey($key)) {
                        $byId[$key] = $dev
                    }
                }
            }
        }
    }

    # Method 3: Legacy English text parser fallback
    if ($byId.Count -eq 0) {
        foreach ($pnpArgs in @(
            @('/enum-devices', '/class', 'Display'),
            @('/enum-devices', '/class', 'Display', '/disconnected')
        )) {
            $res = Invoke-NativeCommand -FilePath 'pnputil.exe' -Arguments $pnpArgs
            if ($res.ExitCode -eq 0 -and $res.Lines.Count -gt 0) {
                foreach ($dev in @(Parse-PnpDeviceBlocks -Lines $res.Lines)) {
                    $key = $dev.InstanceId.ToUpperInvariant()
                    if (-not $byId.ContainsKey($key)) {
                        $byId[$key] = $dev
                    }
                }
            }
        }
    }

    $all = @($byId.Values)
    $dgpu = $null
    $igpu = $null

    # Priority 1: NVIDIA discrete GPU
    $dgpu = $all | Where-Object {
        $_.InstanceId -match '^PCI\\VEN_10DE' -or $_.Manufacturer -match 'NVIDIA'
    } | Select-Object -First 1

    # Priority 2: Discrete AMD GPU paired with an Intel adapter
    if ($null -eq $dgpu) {
        $hasIntel = @($all | Where-Object { $_.InstanceId -match '^PCI\\VEN_8086' }).Count -gt 0
        $amdDev   = $all | Where-Object { $_.InstanceId -match '^PCI\\VEN_1002' } | Select-Object -First 1
        if ($hasIntel -and $null -ne $amdDev) {
            $dgpu = $amdDev
        }
    }

    # Priority 3: Dual-AMD systems (AMD Ryzen iGPU + AMD Radeon discrete GPU)
    if ($null -eq $dgpu) {
        $amdDevs = @($all | Where-Object { $_.InstanceId -match '^PCI\\VEN_1002' })
        if ($amdDevs.Count -ge 2) {
            $dgpu = $amdDevs | Where-Object {
                $_.Description -match '\b(RX|Radeon\s+Pro|Radeon\s+R[79])\b'
            } | Select-Object -First 1
            if ($null -eq $dgpu) {
                $dgpu = $amdDevs | Where-Object {
                    $_.Description -notmatch 'Radeon(\(TM\))?\s+Graphics$|Vega|\b[678]\d0M\b'
                } | Select-Object -First 1
            }
        }
    }

    # Integrated GPU (Intel preferred; AMD iGPU supported alongside NVIDIA or AMD dGPU)
    if ($null -ne $dgpu) {
        $igpu = $all | Where-Object {
            $_.InstanceId -ne $dgpu.InstanceId -and (
                $_.InstanceId -match '^PCI\\VEN_8086' -or
                (($dgpu.InstanceId -match '^PCI\\VEN_(10DE|1002)') -and $_.InstanceId -match '^PCI\\VEN_1002')
            )
        } | Select-Object -First 1
    } else {
        $igpu = $all | Where-Object {
            $_.InstanceId -match '^PCI\\VEN_8086' -or $_.InstanceId -match '^PCI\\VEN_1002'
        } | Select-Object -First 1
    }

    return [PSCustomObject]@{
        All  = $all
        Dgpu = $dgpu
        Igpu = $igpu
    }
}

function Get-PnpDeviceById {
    param([Parameter(Mandatory)][string]$InstanceId)

    # Method 1: Language-independent Get-PnpDevice
    try {
        if (Get-Command -Name 'Get-PnpDevice' -ErrorAction SilentlyContinue) {
            $pd = Get-PnpDevice -InstanceId $InstanceId -ErrorAction Stop | Select-Object -First 1
            if ($null -ne $pd) {
                $conv = Convert-PnpDeviceToAdapter -Dev $pd
                if ($null -ne $conv) { return $conv }
            }
        }
    } catch { }

    # Method 2: pnputil XML output
    foreach ($pnpArgs in @(
        @('/enum-devices', '/instanceid', $InstanceId, '/format', 'xml'),
        @('/enum-devices', '/instanceid', $InstanceId, '/disconnected', '/format', 'xml')
    )) {
        $res = Invoke-NativeCommand -FilePath 'pnputil.exe' -Arguments $pnpArgs
        if ($res.ExitCode -eq 0 -and $res.Text) {
            $parsed = @(Parse-PnpXmlDevices -XmlText $res.Text)
            if ($parsed.Count -gt 0) {
                return $parsed[0]
            }
        }
    }

    # Method 3: Legacy text parser fallback
    foreach ($pnpArgs in @(
        @('/enum-devices', '/instanceid', $InstanceId),
        @('/enum-devices', '/instanceid', $InstanceId, '/disconnected')
    )) {
        $res = Invoke-NativeCommand -FilePath 'pnputil.exe' -Arguments $pnpArgs
        if ($res.ExitCode -eq 0 -and $res.Lines.Count -gt 0) {
            $parsed = @(Parse-PnpDeviceBlocks -Lines $res.Lines)
            if ($parsed.Count -gt 0) {
                return $parsed[0]
            }
        }
    }
    return $null
}

function Test-SafeToDisableDgpu {
    param([Parameter(Mandatory)]$Gpus)
    if ($null -eq $Gpus.Dgpu) {
        Write-Step 'SKIP' 'No discrete GPU detected; applying power plan and Windows battery optimizations only.'
        return $false
    }
    if ($null -eq $Gpus.Igpu -or $Gpus.Igpu.Status -ne 'Started') {
        $igpuState = if ($null -eq $Gpus.Igpu) { 'Not found' } else { $Gpus.Igpu.Status }
        Write-Step 'ERROR' "Integrated GPU is not active (Status: $igpuState). Refusing to disable discrete GPU to prevent a black screen!"
        return $false
    }
    return $true
}

function Repair-DeviceManagerDisabledGpu {
    param($Dgpu)
    if ($null -eq $Dgpu) { return }
    $live = Get-PnpDeviceById -InstanceId $Dgpu.InstanceId
    if ($null -ne $live -and $live.Status -eq 'Disabled') {
        if ($DryRun) {
            Write-Step 'INFO' "[DRY-RUN] $($live.Description) is disabled in Device Manager and will be re-enabled first."
            return
        }
        [void](Invoke-NativeCommand -FilePath 'pnputil.exe' -Arguments @('/enable-device', $live.InstanceId))
        Start-Sleep -Milliseconds 1500
    }
}

function Set-DgpuViaPnpUtil {
    param(
        [Parameter(Mandatory)]$Gpus,
        [Parameter(Mandatory)][ValidateSet('Enable', 'Disable')][string]$Action
    )
    if ($null -eq $Gpus.Dgpu) {
        Write-Step 'SKIP' 'No discrete GPU detected.'
        return $true
    }
    $dgpu = Get-PnpDeviceById -InstanceId $Gpus.Dgpu.InstanceId
    if ($null -eq $dgpu) { $dgpu = $Gpus.Dgpu }

    if ($Action -eq 'Disable') {
        if (-not (Test-SafeToDisableDgpu -Gpus $Gpus)) { return $false }
        if ($dgpu.Status -in @('Disabled', 'Disconnected')) {
            Write-Step 'SKIP' "$($dgpu.Description) is already off ($($dgpu.Status))."
            return $true
        }
        if ($DryRun) {
            Write-Step 'INFO' "[DRY-RUN] $($dgpu.Description) will be disabled via Windows (active iGPU verified)."
            return $true
        }
        $res = Invoke-NativeCommand -FilePath 'pnputil.exe' -Arguments @('/disable-device', $dgpu.InstanceId)
        $code = $res.ExitCode
        Start-Sleep -Milliseconds 1200
        $after = Get-PnpDeviceById -InstanceId $dgpu.InstanceId
        if ($null -ne $after -and $after.Status -in @('Disabled', 'Disconnected')) {
            Write-Step 'OK' "$($dgpu.Description) disabled."
            return $true
        }
        if ($code -eq 3010) {
            Write-Step 'WARN' "$($dgpu.Description) could not fully turn off because an open app is using it."
            return $false
        }
        Write-Step 'WARN' "Failed to disable $($dgpu.Description) (Exit code: $code)."
        return $false
    } else {
        if ($dgpu.Status -eq 'Started') {
            Write-Step 'SKIP' "$($dgpu.Description) is already active."
            return $true
        }
        if ($dgpu.Status -eq 'Disconnected') {
            Write-Step 'WARN' "$($dgpu.Description) appears disconnected at hardware level; you may need to re-enable it from Control Center."
            return $false
        }
        if ($DryRun) {
            Write-Step 'INFO' "[DRY-RUN] $($dgpu.Description) will be re-enabled via Windows."
            return $true
        }
        $res = Invoke-NativeCommand -FilePath 'pnputil.exe' -Arguments @('/enable-device', $dgpu.InstanceId)
        $code = $res.ExitCode
        Start-Sleep -Milliseconds 1500
        $after = Get-PnpDeviceById -InstanceId $dgpu.InstanceId
        if ($null -ne $after -and $after.Status -eq 'Started') {
            Write-Step 'OK' "$($dgpu.Description) re-enabled."
            return $true
        }
        if ($code -eq 3010) {
            Write-Step 'WARN' "A restart is required to finish enabling $($dgpu.Description)."
            return $false
        }
        Write-Step 'ERROR' "Failed to enable $($dgpu.Description) (Exit code: $code)."
        return $false
    }
}

# ==============================================================================
#  DYNAMIC CONTROL CENTER DISCOVERY (Monster / Clevo DCHU)
# ==============================================================================
function Resolve-InsydeDchuDllPath {
    foreach ($p in @(
        (Join-Path $Script:ProgramFilesX86 'ControlCenter\InsydeDCHU.dll'),
        (Join-Path $Script:ProgramFilesX64 'ControlCenter\InsydeDCHU.dll')
    )) {
        if (Test-Path -LiteralPath $p) { return $p }
    }

    foreach ($regRoot in @(
        'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*',
        'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*'
    )) {
        try {
            $entries = @(Get-ItemProperty -Path $regRoot -ErrorAction SilentlyContinue | Where-Object {
                $null -ne $_.PSObject.Properties['DisplayName'] -and $_.DisplayName -match 'Control\s*Center'
            })
            foreach ($e in $entries) {
                if ($null -ne $e.PSObject.Properties['InstallLocation'] -and $e.InstallLocation) {
                    $cand = Join-Path $e.InstallLocation 'InsydeDCHU.dll'
                    if (Test-Path -LiteralPath $cand) { return $cand }
                }
            }
        } catch { }
    }
    return $null
}

function Resolve-Cc30WkPath {
    try {
        $fnProc = Get-Process -Name 'FnKey' -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($null -ne $fnProc -and $fnProc.Path) {
            $cand = Join-Path (Split-Path -Parent $fnProc.Path) 'cc30wk.exe'
            if (Test-Path -LiteralPath $cand) { return $cand }
        }
    } catch { }

    try {
        $pkg = Get-AppxPackage -Name $Script:Config.FnKeyAppxName -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($null -eq $pkg) {
            $pkg = Get-AppxPackage -AllUsers -Name $Script:Config.FnKeyAppxName -ErrorAction SilentlyContinue | Select-Object -First 1
        }
        if ($null -ne $pkg -and $pkg.InstallLocation) {
            $cand = Join-Path $pkg.InstallLocation 'FnKey\cc30wk.exe'
            if (Test-Path -LiteralPath $cand) { return $cand }
        }
    } catch { }

    try {
        $winApps = Join-Path $Script:ProgramFilesX64 'WindowsApps'
        $dirs = @(Get-ChildItem -LiteralPath $winApps -Filter "$($Script:Config.FnKeyAppxName)_*" -Directory -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending)
        foreach ($d in $dirs) {
            $cand = Join-Path $d.FullName 'FnKey\cc30wk.exe'
            if (Test-Path -LiteralPath $cand) { return $cand }
        }
    } catch { }

    return $null
}

function Get-ControlCenterInfo {
    $dllPath = Resolve-InsydeDchuDllPath
    $addFn   = if ($dllPath) { Join-Path (Split-Path -Parent $dllPath) 'DCHU\AddFn.exe' } else { $null }
    if ($addFn -and -not (Test-Path -LiteralPath $addFn)) { $addFn = $null }

    $svc = $null
    try { $svc = Get-Service -Name $Script:Config.DchuServiceName -ErrorAction SilentlyContinue } catch { }

    $cc30wk = Resolve-Cc30WkPath

    $hasOutLog = $false
    $hasInLog  = $false
    try { $hasOutLog = [System.Diagnostics.EventLog]::SourceExists($Script:Config.OutLogSource) } catch { }
    try { $hasInLog  = [System.Diagnostics.EventLog]::SourceExists($Script:Config.InLogSource) } catch { }

    # Compatibility tier (1: Full CC4.0, 2: Partial Clevo DCHU, 3: Universal Windows)
    $tier = 3
    if ($dllPath -and $null -ne $svc -and $cc30wk -and $hasOutLog -and $hasInLog) {
        $tier = 1
    } elseif ($dllPath -and $hasOutLog) {
        $tier = 2
    } elseif ($dllPath -and $null -ne $svc -and $cc30wk) {
        # Non-admin sessions may lack permission to query EventLog sources
        if (-not (Test-IsAdmin)) { $tier = 1 }
    }

    return [PSCustomObject]@{
        Tier      = $tier
        DllPath   = $dllPath
        AddFnPath = $addFn
        Service   = $svc
        Cc30Wk    = $cc30wk
        HasOutLog = $hasOutLog
        HasInLog  = $hasInLog
    }
}

$Script:LoadedDchuDllPath = $null
function Initialize-ClevoDchuType {
    param([string]$DllPath)
    if (-not $DllPath -or -not (Test-Path -LiteralPath $DllPath)) { return $false }
    if ('MonsterSilent.ClevoDchu.NativeMethods' -as [type]) { return $true }

    $escapedDll = $DllPath.Replace('\', '\\')
    $memberDef = @"
[System.Runtime.InteropServices.DllImport("$escapedDll", CallingConvention = System.Runtime.InteropServices.CallingConvention.Cdecl)]
public static extern int ReadAppSettings(int page, int offset, int length, byte[] buffer);

[System.Runtime.InteropServices.DllImport("$escapedDll", CallingConvention = System.Runtime.InteropServices.CallingConvention.Cdecl)]
public static extern int WriteAppSettings(int page, int offset, int length, byte[] buffer);
"@
    try {
        Add-Type -Namespace 'MonsterSilent.ClevoDchu' -Name 'NativeMethods' -MemberDefinition $memberDef -ErrorAction Stop | Out-Null
        $Script:LoadedDchuDllPath = $DllPath
        return $true
    } catch {
        return $false
    }
}

function Get-ControlCenterPage1State {
    param($CcInfo)
    if ($null -eq $CcInfo -or -not $CcInfo.DllPath) { return $null }
    if (-not (Initialize-ClevoDchuType -DllPath $CcInfo.DllPath)) { return $null }
    try {
        # Always allocate 4096 bytes because InsydeDCHU.dll may copy a full 4 KB block
        $buf = New-Object byte[] 4096
        $rc  = [MonsterSilent.ClevoDchu.NativeMethods]::ReadAppSettings(1, 0, 64, $buf)
        if ($rc -eq 0) { return $null }
        return [PSCustomObject]@{
            PowerMode              = [int]$buf[1]   # 0x0101
            QuiteNvPowerOffDisable = [int]$buf[5]   # 0x0105
            AcPowerMode            = [int]$buf[16]  # 0x0110
            LockPowerMode          = [int]$buf[35]  # 0x0123
        }
    } catch {
        return $null
    }
}

function Set-ControlCenterAppSettingByte {
    param(
        [Parameter(Mandatory)]$CcInfo,
        [Parameter(Mandatory)][int]$Page,
        [Parameter(Mandatory)][int]$Offset,
        [Parameter(Mandatory)][byte]$Value
    )
    if ($DryRun) { return $true }
    if (-not (Initialize-ClevoDchuType -DllPath $CcInfo.DllPath)) { return $false }
    try {
        $buf = New-Object byte[] 4096
        $buf[0] = $Value
        $rc = [MonsterSilent.ClevoDchu.NativeMethods]::WriteAppSettings($Page, $Offset, 1, $buf)
        return ($rc -ne 0)
    } catch {
        return $false
    }
}

function Get-ControlCenterModeName {
    param($ModeValue)
    if ($null -eq $ModeValue) { return 'Unavailable' }
    switch ([int]$ModeValue) {
        0 { return 'Quiet (0)' }
        1 { return 'Power Saving (1)' }
        2 { return 'Performance (2)' }
        3 { return 'Entertainment (3)' }
        4 { return 'Quiet / GPU Off (4)' }
        default { return "Unknown ($ModeValue)" }
    }
}

function Initialize-PopupHelperType {
    if ('MonsterSilent.PopupHelper.NativeMethods' -as [type]) { return $true }
    $code = @'
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Text;

namespace MonsterSilent.PopupHelper {
    public static class NativeMethods {
        private const int GWL_STYLE = -16;
        private const int BS_TYPEMASK = 0x000F;
        private const int BS_PUSHBUTTON = 0x0000;
        private const int BS_DEFPUSHBUTTON = 0x0001;
        private const int BS_RADIOBUTTON = 0x0004;
        private const int BS_AUTORADIOBUTTON = 0x0009;
        private const uint BM_GETCHECK = 0x00F0;
        private const uint BM_CLICK = 0x00F5;

        [StructLayout(LayoutKind.Sequential)]
        public struct RECT {
            public int Left;
            public int Top;
            public int Right;
            public int Bottom;
        }

        private class CtrlInfo {
            public IntPtr Handle;
            public int Left;
            public int Top;
        }

        private delegate bool EnumWindowsProc(IntPtr hWnd, IntPtr lParam);

        [DllImport("user32.dll")]
        private static extern bool EnumWindows(EnumWindowsProc lpEnumFunc, IntPtr lParam);

        [DllImport("user32.dll")]
        private static extern bool EnumChildWindows(IntPtr hWndParent, EnumWindowsProc lpEnumFunc, IntPtr lParam);

        [DllImport("user32.dll")]
        private static extern bool IsWindowVisible(IntPtr hWnd);

        [DllImport("user32.dll")]
        private static extern uint GetWindowThreadProcessId(IntPtr hWnd, out uint lpdwProcessId);

        [DllImport("user32.dll", CharSet = CharSet.Auto)]
        private static extern int GetClassName(IntPtr hWnd, StringBuilder lpClassName, int nMaxCount);

        [DllImport("user32.dll")]
        private static extern int GetWindowLong(IntPtr hWnd, int nIndex);

        [DllImport("user32.dll")]
        private static extern bool GetWindowRect(IntPtr hWnd, out RECT lpRect);

        [DllImport("user32.dll")]
        private static extern IntPtr SendMessage(IntPtr hWnd, uint Msg, IntPtr wParam, IntPtr lParam);

        [DllImport("user32.dll")]
        private static extern bool PostMessage(IntPtr hWnd, uint Msg, IntPtr wParam, IntPtr lParam);

        [DllImport("user32.dll")]
        private static extern bool SetForegroundWindow(IntPtr hWnd);

        public static bool ConfirmQuietGpuPopup(int[] fnKeyPids) {
            if (fnKeyPids == null || fnKeyPids.Length == 0) return false;
            HashSet<uint> pidSet = new HashSet<uint>();
            foreach (int p in fnKeyPids) {
                if (p > 0) pidSet.Add((uint)p);
            }
            if (pidSet.Count == 0) return false;

            List<IntPtr> candidateTops = new List<IntPtr>();
            EnumWindows(delegate(IntPtr hWnd, IntPtr lParam) {
                if (!IsWindowVisible(hWnd)) return true;
                uint pid = 0;
                GetWindowThreadProcessId(hWnd, out pid);
                if (pidSet.Contains(pid)) {
                    candidateTops.Add(hWnd);
                }
                return true;
            }, IntPtr.Zero);

            foreach (IntPtr top in candidateTops) {
                List<CtrlInfo> radios = new List<CtrlInfo>();
                List<CtrlInfo> buttons = new List<CtrlInfo>();

                EnumChildWindows(top, delegate(IntPtr child, IntPtr lParam) {
                    if (!IsWindowVisible(child)) return true;
                    StringBuilder sb = new StringBuilder(64);
                    GetClassName(child, sb, sb.Capacity);
                    string cls = sb.ToString();
                    if (cls.IndexOf("BUTTON", StringComparison.OrdinalIgnoreCase) >= 0) {
                        int style = GetWindowLong(child, GWL_STYLE);
                        int type = style & BS_TYPEMASK;
                        RECT r;
                        if (GetWindowRect(child, out r)) {
                            CtrlInfo info = new CtrlInfo();
                            info.Handle = child;
                            info.Left = r.Left;
                            info.Top = r.Top;
                            if (type == BS_RADIOBUTTON || type == BS_AUTORADIOBUTTON) {
                                radios.Add(info);
                            } else if (type == BS_PUSHBUTTON || type == BS_DEFPUSHBUTTON) {
                                buttons.Add(info);
                            }
                        }
                    }
                    return true;
                }, IntPtr.Zero);

                // Strictly match the FnKey dialog with exactly 2 radio buttons and at least 2 push buttons
                if (radios.Count == 2 && buttons.Count >= 2) {
                    SetForegroundWindow(top);
                    // Top radio button = "Disable NVIDIA GPU" (language-independent)
                    CtrlInfo topRadio = radios[0].Top <= radios[1].Top ? radios[0] : radios[1];
                    if (SendMessage(topRadio.Handle, BM_GETCHECK, IntPtr.Zero, IntPtr.Zero) == IntPtr.Zero) {
                        SendMessage(topRadio.Handle, BM_CLICK, IntPtr.Zero, IntPtr.Zero);
                    }
                    // Leftmost push button = OK (language-independent)
                    CtrlInfo okButton = buttons[0];
                    for (int i = 1; i < buttons.Count; i++) {
                        if (buttons[i].Left < okButton.Left) {
                            okButton = buttons[i];
                        }
                    }
                    PostMessage(okButton.Handle, BM_CLICK, IntPtr.Zero, IntPtr.Zero);
                    return true;
                }
            }
            return false;
        }
    }
}
'@
    try {
        Add-Type -TypeDefinition $code -ErrorAction Stop | Out-Null
        return $true
    } catch {
        return $false
    }
}

function Confirm-FnKeyQuietPopupIfVisible {
    try {
        $pids = @(Get-Process -Name 'FnKey' -ErrorAction SilentlyContinue | ForEach-Object { [int]$_.Id })
        if ($pids.Count -eq 0) { return $false }
        if (-not (Initialize-PopupHelperType)) { return $false }
        return [MonsterSilent.PopupHelper.NativeMethods]::ConfirmQuietGpuPopup($pids)
    } catch {
        return $false
    }
}

function Ensure-ControlCenterBackendReady {
    param([Parameter(Mandatory)]$CcInfo)
    if ($DryRun) { return $true }

    if ($null -ne $CcInfo.Service) {
        try {
            $svc = Get-Service -Name $Script:Config.DchuServiceName -ErrorAction Stop
            if ($svc.Status -ne 'Running') {
                Start-Service -Name $Script:Config.DchuServiceName -ErrorAction Stop
                Start-Sleep -Seconds 2
            }
        } catch {
            Write-Step 'ERROR' "Failed to start Control Center service: $($_.Exception.Message)"
            return $false
        }
    }

    $fn = Get-Process -Name 'FnKey' -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($null -eq $fn -and $CcInfo.AddFnPath -and (Test-Path -LiteralPath $CcInfo.AddFnPath)) {
        try {
            Start-Process -FilePath $CcInfo.AddFnPath -WindowStyle Hidden -ErrorAction SilentlyContinue | Out-Null
            for ($w = 0; $w -lt 12; $w++) {
                Start-Sleep -Milliseconds 500
                $fn = Get-Process -Name 'FnKey' -ErrorAction SilentlyContinue | Select-Object -First 1
                if ($null -ne $fn) {
                    Start-Sleep -Seconds 1
                    break
                }
            }
        } catch { }
    }

    # Wait briefly if FnKey just launched (e.g., right after Windows boot/login) so it finishes init
    if ($null -ne $fn) {
        try {
            $ageSec = ((Get-Date) - $fn.StartTime).TotalSeconds
            if ($ageSec -ge 0 -and $ageSec -lt 14) {
                $waitSec = [int][Math]::Ceiling(14 - $ageSec)
                Write-Step 'INFO' "Control Center backend just started; waiting ${waitSec}s for initialization..."
                Start-Sleep -Seconds $waitSec
            }
        } catch { }
    }

    return $true
}

function Close-ControlCenterGuiIfOpen {
    if ($DryRun) { return }
    try {
        $procs = @(Get-Process -Name 'CC40' -ErrorAction SilentlyContinue)
        if ($procs.Count -gt 0) {
            foreach ($p in $procs) {
                try { [void]$p.CloseMainWindow() } catch { }
            }
            Start-Sleep -Milliseconds 600
            Get-Process -Name 'CC40' -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
            Start-Sleep -Milliseconds 300
        }
    } catch { }
}

function Send-ControlCenterEvent {
    param(
        [Parameter(Mandatory)][string]$LogName,
        [Parameter(Mandatory)][string]$Source,
        [Parameter(Mandatory)][string]$Message
    )
    if ($DryRun) { return $true }
    $el = $null
    try {
        if (-not [System.Diagnostics.EventLog]::SourceExists($Source)) {
            return $false
        }
        $el = New-Object System.Diagnostics.EventLog
        $el.Log    = $LogName
        $el.Source = $Source
        $el.WriteEntry($Message)
        return $true
    } catch {
        return $false
    } finally {
        if ($null -ne $el) { $el.Dispose() }
    }
}

function Set-ControlCenterSilentGpuOff {
    param(
        [Parameter(Mandatory)]$CcInfo,
        [Parameter(Mandatory)]$Gpus,
        [Parameter(Mandatory)]$StateObj
    )

    # Handle iGPU-only laptops (e.g., Monster Huma) cleanly before dGPU safety checks
    if ($null -eq $Gpus.Dgpu) {
        if ($CcInfo.Tier -eq 3) {
            Write-Step 'SKIP' 'No discrete GPU detected; applying power plan and Windows battery optimizations only.'
            return $true
        }
        if ($DryRun) {
            Write-Step 'INFO' "[DRY-RUN] No discrete GPU detected; Control Center will switch to 'Quiet Mode'."
            return $true
        }
        if (-not (Ensure-ControlCenterBackendReady -CcInfo $CcInfo)) {
            return $false
        }
        Close-ControlCenterGuiIfOpen
        $sentQuietNoGpu = Send-ControlCenterEvent -LogName $Script:Config.OutLogName -Source $Script:Config.OutLogSource -Message 'clevocc30^101^0'
        if ($sentQuietNoGpu) {
            Write-Step 'OK' "Control Center switched to 'Quiet Mode' (no discrete GPU present)."
            return $true
        }
        Write-Step 'WARN' 'Failed to send Control Center Quiet Mode command.'
        return $false
    }

    if (-not (Test-SafeToDisableDgpu -Gpus $Gpus)) {
        return $false
    }

    $dgpuName = $Gpus.Dgpu.Description

    # TIER 3: Universal Windows mode (no Monster/Clevo Control Center)
    if ($CcInfo.Tier -eq 3) {
        Write-Step 'SKIP' 'Monster/Clevo Control Center service not found; using universal Windows battery + GPU mode.'
        return (Set-DgpuViaPnpUtil -Gpus $Gpus -Action 'Disable')
    }

    if ($DryRun) {
        if ($CcInfo.Tier -eq 1) {
            Write-Step 'INFO' "[DRY-RUN] Control Center will switch to 'Quiet Mode' (popup suppressed / auto-confirmed) and power off $dgpuName."
        } else {
            Write-Step 'INFO' "[DRY-RUN] Control Center will switch to 'Quiet Mode' and disable $dgpuName."
        }
        return $true
    }

    if (-not (Ensure-ControlCenterBackendReady -CcInfo $CcInfo)) {
        return $false
    }

    # Re-check cc30wk.exe after FnKey starts (upgrades Tier 2 -> Tier 1 when FnKey was initially closed)
    if ($CcInfo.Tier -eq 2 -and -not $CcInfo.Cc30Wk) {
        $lateCc30 = Resolve-Cc30WkPath
        if ($lateCc30 -and $CcInfo.HasInLog) {
            $CcInfo.Cc30Wk = $lateCc30
            $CcInfo.Tier   = 1
        }
    }

    Repair-DeviceManagerDisabledGpu -Dgpu $Gpus.Dgpu
    Close-ControlCenterGuiIfOpen

    $ccState   = Get-ControlCenterPage1State -CcInfo $CcInfo
    $gpuBefore = Get-PnpDeviceById -InstanceId $Gpus.Dgpu.InstanceId

    # TIER 2: Clevo DCHU found without cc30wk.exe
    if ($CcInfo.Tier -eq 2) {
        $sentQuiet = Send-ControlCenterEvent -LogName $Script:Config.OutLogName -Source $Script:Config.OutLogSource -Message 'clevocc30^101^0'
        if ($sentQuiet) {
            Write-Step 'OK' "Control Center switched to 'Quiet Mode'."
        } else {
            Write-Step 'WARN' 'Failed to send Control Center Quiet Mode command.'
        }
        Start-Sleep -Milliseconds 1200
        $gpuNow = Get-PnpDeviceById -InstanceId $Gpus.Dgpu.InstanceId
        if ($null -ne $gpuNow -and $gpuNow.Status -eq 'Started') {
            return (Set-DgpuViaPnpUtil -Gpus $Gpus -Action 'Disable')
        }
        return $sentQuiet
    }

    # TIER 1: Full Monster / Clevo Control Center 4.0 integration
    $origNvOffDis = if ($null -ne $ccState) { [int]$ccState.QuiteNvPowerOffDisable } else { 0 }
    if ($null -eq (Get-ObjProp $StateObj 'PrevQuiteNvOffDisable' $null)) {
        $StateObj['PrevQuiteNvOffDisable'] = $origNvOffDis
    }

    $alreadyQuiet  = ($null -ne $ccState -and $ccState.PowerMode -eq $Script:Config.CcModeQuietPlus)
    $alreadyGpuOff = ($null -eq $gpuBefore -or $gpuBefore.Status -eq 'Disconnected')
    if ($alreadyQuiet -and $alreadyGpuOff) {
        Write-Step 'SKIP' "Control Center is already in 'Quiet Mode' and $dgpuName is powered off (0 RPM)."
        return $true
    }

    # 1. Temporarily set 0x0105 (Quite_NVPowerOff_Disable) = 1 so FnKey skips the popup dialog
    $suppressedPopup = $false
    $modeCommandSent = $false
    $popupConfirmed  = $false
    try {
        if (-not $alreadyQuiet) {
            $suppressedPopup = Set-ControlCenterAppSettingByte -CcInfo $CcInfo -Page 1 -Offset 5 -Value 1

            $sentMode = Send-ControlCenterEvent -LogName $Script:Config.OutLogName -Source $Script:Config.OutLogSource -Message 'clevocc30^101^4'
            if (-not $sentMode) {
                Write-Step 'ERROR' 'Failed to send Control Center Quiet Mode command (OutLog).'
                return $false
            }
            $modeCommandSent = $true

            # Safety net: auto-confirm if a different FnKey build still displays the dialog
            for ($p = 0; $p -lt 10; $p++) {
                Start-Sleep -Milliseconds 150
                if (Confirm-FnKeyQuietPopupIfVisible) {
                    $popupConfirmed = $true
                    Write-Log 'Auto-confirmed FnKey GPU confirmation dialog.'
                    break
                }
            }
        }
    } finally {
        # Restore 0x0105: 0 after switching to Quiet mode, or original value if command failed
        if ($suppressedPopup) {
            $restoreVal = if ($modeCommandSent) { [byte]0 } else { [byte]$origNvOffDis }
            [void](Set-ControlCenterAppSettingByte -CcInfo $CcInfo -Page 1 -Offset 5 -Value $restoreVal)
        }
    }

    # 2. If the popup did not trigger power-off and GPU is still connected, invoke cc30wk.exe 0x0013 0
    if (-not $popupConfirmed) {
        $gpuMid = Get-PnpDeviceById -InstanceId $Gpus.Dgpu.InstanceId
        if ($null -ne $gpuMid -and $gpuMid.Status -ne 'Disconnected') {
            $sentGpuOff = Send-ControlCenterEvent -LogName $Script:Config.InLogName -Source $Script:Config.InLogSource -Message "w_arg254^$($CcInfo.Cc30Wk) 0x0013 0"
            if (-not $sentGpuOff) {
                Write-Step 'ERROR' 'Failed to send Control Center discrete GPU power-off command.'
                return $false
            }
        }
    }

    # 3. Wait until GPU is Disconnected and Quiet mode is confirmed (up to ~9 seconds)
    $gpuDisconnected = $false
    $modeConfirmed   = $false
    for ($i = 0; $i -lt 11; $i++) {
        Start-Sleep -Milliseconds 850
        $g = Get-PnpDeviceById -InstanceId $Gpus.Dgpu.InstanceId
        $c = Get-ControlCenterPage1State -CcInfo $CcInfo
        if ($null -eq $g -or $g.Status -eq 'Disconnected') {
            $gpuDisconnected = $true
        }
        if ($null -ne $c -and $c.PowerMode -in @($Script:Config.CcModeQuietPlus, $Script:Config.CcModeQuiet)) {
            $modeConfirmed = $true
        }
        if ($gpuDisconnected -and $modeConfirmed -and ($null -eq $c -or $c.LockPowerMode -eq 0)) {
            break
        }
    }

    # Retry Quiet mode command once if Control Center missed it (e.g., busy right after boot)
    if (-not $modeConfirmed) {
        $retrySuppressed = $false
        $retrySent       = $false
        try {
            Write-Log 'Retrying Control Center Quiet Mode command (OutLog).'
            $retrySuppressed = Set-ControlCenterAppSettingByte -CcInfo $CcInfo -Page 1 -Offset 5 -Value 1
            $retrySent = Send-ControlCenterEvent -LogName $Script:Config.OutLogName -Source $Script:Config.OutLogSource -Message 'clevocc30^101^4'
            if ($retrySent) {
                for ($p = 0; $p -lt 6; $p++) {
                    Start-Sleep -Milliseconds 150
                    if (Confirm-FnKeyQuietPopupIfVisible) {
                        Write-Log 'Auto-confirmed FnKey GPU confirmation dialog on retry.'
                        break
                    }
                }
            }
        } finally {
            if ($retrySuppressed) {
                $restoreVal = if ($retrySent) { [byte]0 } else { [byte]$origNvOffDis }
                [void](Set-ControlCenterAppSettingByte -CcInfo $CcInfo -Page 1 -Offset 5 -Value $restoreVal)
            }
        }
        if ($retrySent) {
            for ($r = 0; $r -lt 5; $r++) {
                Start-Sleep -Milliseconds 850
                $g = Get-PnpDeviceById -InstanceId $Gpus.Dgpu.InstanceId
                $c = Get-ControlCenterPage1State -CcInfo $CcInfo
                if ($null -eq $g -or $g.Status -eq 'Disconnected') { $gpuDisconnected = $true }
                if ($null -ne $c -and $c.PowerMode -in @($Script:Config.CcModeQuietPlus, $Script:Config.CcModeQuiet)) { $modeConfirmed = $true }
                if ($gpuDisconnected -and $modeConfirmed) { break }
            }
        }
    }

    # Clear LockPowerMode if stuck
    $cAfter = Get-ControlCenterPage1State -CcInfo $CcInfo
    if ($null -ne $cAfter -and $cAfter.LockPowerMode -ne 0) {
        [void](Set-ControlCenterAppSettingByte -CcInfo $CcInfo -Page 1 -Offset 35 -Value 0)
    }

    if ($gpuDisconnected) {
        Write-Step 'OK' "Control Center switched to 'Quiet Mode' and $dgpuName powered off (Fan: 0 RPM)."
        return $true
    } elseif ($modeConfirmed) {
        Write-Step 'WARN' "Control Center switched to 'Quiet Mode', but $dgpuName has not powered off yet (an app may still be using it)."
        return $false
    } else {
        Write-Step 'ERROR' 'Could not verify Control Center Quiet Mode switch.'
        return $false
    }
}

function Set-ControlCenterPerformanceGpuOn {
    param(
        [Parameter(Mandatory)]$CcInfo,
        [Parameter(Mandatory)]$Gpus,
        $SavedState
    )

    $dgpuName = if ($null -ne $Gpus.Dgpu) { $Gpus.Dgpu.Description } else { 'Discrete GPU' }

    # TIER 3: Universal Windows mode
    if ($CcInfo.Tier -eq 3) {
        Write-Step 'SKIP' 'Monster/Clevo Control Center service not found; using universal Windows restore.'
        return (Set-DgpuViaPnpUtil -Gpus $Gpus -Action 'Enable')
    }

    if ($DryRun) {
        Write-Step 'INFO' "[DRY-RUN] Control Center will switch back to 'Performance Mode' and power on $dgpuName."
        return $true
    }

    if (-not (Ensure-ControlCenterBackendReady -CcInfo $CcInfo)) {
        return $false
    }

    # Re-check cc30wk.exe after FnKey starts (upgrades Tier 2 -> Tier 1 when FnKey was initially closed)
    if ($CcInfo.Tier -eq 2 -and -not $CcInfo.Cc30Wk) {
        $lateCc30 = Resolve-Cc30WkPath
        if ($lateCc30 -and $CcInfo.HasInLog) {
            $CcInfo.Cc30Wk = $lateCc30
            $CcInfo.Tier   = 1
        }
    }

    Close-ControlCenterGuiIfOpen

    # Restore Quite_NVPowerOff_Disable if it was captured
    $prevNvDis = Get-ObjProp $SavedState 'PrevQuiteNvOffDisable' $null
    if ($null -ne $prevNvDis) {
        [void](Set-ControlCenterAppSettingByte -CcInfo $CcInfo -Page 1 -Offset 5 -Value ([byte][int]$prevNvDis))
    }

    $ccBefore = Get-ControlCenterPage1State -CcInfo $CcInfo
    if ($null -ne $ccBefore -and $ccBefore.LockPowerMode -ne 0) {
        [void](Set-ControlCenterAppSettingByte -CcInfo $CcInfo -Page 1 -Offset 35 -Value 0)
    }

    $gpuBefore    = if ($null -ne $Gpus.Dgpu) { Get-PnpDeviceById -InstanceId $Gpus.Dgpu.InstanceId } else { $null }
    $alreadyPerf  = ($null -ne $ccBefore -and $ccBefore.PowerMode -eq $Script:Config.CcModePerformance)
    $alreadyGpuOn = ($null -eq $Gpus.Dgpu) -or ($null -ne $gpuBefore -and $gpuBefore.Status -eq 'Started')

    if ($alreadyPerf -and $alreadyGpuOn) {
        Write-Step 'SKIP' "Control Center is already in 'Performance Mode' and $dgpuName is active."
        return $true
    }

    # TIER 2: Clevo DCHU without cc30wk.exe
    if ($CcInfo.Tier -eq 2) {
        $sentPerf2 = Send-ControlCenterEvent -LogName $Script:Config.OutLogName -Source $Script:Config.OutLogSource -Message 'clevocc30^101^2'
        if ($sentPerf2) {
            Write-Step 'OK' "Control Center switched to 'Performance Mode'."
        } else {
            Write-Step 'WARN' 'Failed to send Control Center Performance Mode command.'
        }
        $gpuRes = Set-DgpuViaPnpUtil -Gpus $Gpus -Action 'Enable'
        return ($sentPerf2 -and $gpuRes)
    }

    # TIER 1: Full Monster / Clevo Control Center 4.0 integration
    $sentPerf = Send-ControlCenterEvent -LogName $Script:Config.OutLogName -Source $Script:Config.OutLogSource -Message 'clevocc30^101^2'
    if (-not $sentPerf) {
        Write-Step 'ERROR' 'Failed to send Control Center Performance Mode command (OutLog).'
        return $false
    }

    $gpuStarted = ($null -eq $Gpus.Dgpu)
    $perfSet    = $false
    for ($i = 0; $i -lt 9; $i++) {
        Start-Sleep -Milliseconds 850
        if ($null -ne $Gpus.Dgpu) {
            $g = Get-PnpDeviceById -InstanceId $Gpus.Dgpu.InstanceId
            if ($null -ne $g -and $g.Status -eq 'Started') { $gpuStarted = $true }
        }
        $c = Get-ControlCenterPage1State -CcInfo $CcInfo
        if ($null -ne $c -and $c.PowerMode -eq $Script:Config.CcModePerformance) { $perfSet = $true }
        if ($gpuStarted -and $perfSet) { break }
    }

    # Failsafe: retry Performance mode command and/or wake GPU if either step was missed
    if (-not $perfSet -or -not $gpuStarted) {
        if (-not $perfSet) {
            Write-Log 'Retrying Control Center Performance Mode command (OutLog).'
            [void](Send-ControlCenterEvent -LogName $Script:Config.OutLogName -Source $Script:Config.OutLogSource -Message 'clevocc30^101^2')
        }
        if (-not $gpuStarted -and $null -ne $Gpus.Dgpu -and $CcInfo.Cc30Wk) {
            [void](Send-ControlCenterEvent -LogName $Script:Config.InLogName -Source $Script:Config.InLogSource -Message "w_arg254^$($CcInfo.Cc30Wk) 0x0013 1")
        }
        for ($i = 0; $i -lt 8; $i++) {
            Start-Sleep -Milliseconds 850
            if ($null -ne $Gpus.Dgpu) {
                $g = Get-PnpDeviceById -InstanceId $Gpus.Dgpu.InstanceId
                if ($null -ne $g -and $g.Status -eq 'Started') { $gpuStarted = $true }
            }
            $c = Get-ControlCenterPage1State -CcInfo $CcInfo
            if ($null -ne $c -and $c.PowerMode -eq $Script:Config.CcModePerformance) { $perfSet = $true }
            if ($gpuStarted -and $perfSet) { break }
        }
    }

    if ($null -ne $Gpus.Dgpu) {
        Repair-DeviceManagerDisabledGpu -Dgpu $Gpus.Dgpu
        $gFinal = Get-PnpDeviceById -InstanceId $Gpus.Dgpu.InstanceId
        if ($null -ne $gFinal -and $gFinal.Status -eq 'Started') { $gpuStarted = $true }
    }

    $cFinal = Get-ControlCenterPage1State -CcInfo $CcInfo
    if ($null -ne $cFinal -and $cFinal.PowerMode -eq $Script:Config.CcModePerformance) { $perfSet = $true }

    if ($perfSet -and $gpuStarted) {
        Write-Step 'OK' "Control Center restored to 'Performance Mode' and $dgpuName is active."
        return $true
    } elseif ($gpuStarted) {
        $finalModeVal = Get-ObjProp $cFinal 'PowerMode' $null
        Write-Step 'WARN' "$dgpuName is active, but Control Center mode could not be fully verified (Mode: $(Get-ControlCenterModeName $finalModeVal))."
        return $false
    } else {
        $st = if ($null -ne $Gpus.Dgpu) {
            $tmpG = Get-PnpDeviceById -InstanceId $Gpus.Dgpu.InstanceId
            if ($tmpG) { $tmpG.Status } else { 'Not found' }
        } else { 'None' }
        Write-Step 'ERROR' "$dgpuName is not active yet (Status: $st). Wait a few seconds and try again."
        return $false
    }
}

# ==============================================================================
#  DEDICATED OPTIMIZED BATTERY POWER PLAN ('Monster Silent Battery')
#  Strictly separate from Windows' built-in Balanced plan!
# ==============================================================================
function Get-ActivePowerPlanGuid {
    $res = Invoke-NativeCommand -FilePath 'powercfg.exe' -Arguments @('/getactivescheme')
    if ($res.Text -match '([0-9a-fA-F]{8}-(?:[0-9a-fA-F]{4}-){3}[0-9a-fA-F]{12})') {
        return $Matches[1].ToLowerInvariant()
    }
    return $null
}

function Find-PowerPlanGuidByName {
    param([Parameter(Mandatory)][string]$PlanName)
    $res = Invoke-NativeCommand -FilePath 'powercfg.exe' -Arguments @('/list')
    $escaped = [regex]::Escape($PlanName)
    if ($res.Text -match "([0-9a-fA-F]{8}-(?:[0-9a-fA-F]{4}-){3}[0-9a-fA-F]{12})\s+\($escaped\)") {
        return $Matches[1].ToLowerInvariant()
    }
    return $null
}

function Test-PowerPlanExists {
    param([Parameter(Mandatory)][string]$PlanGuid)
    $res = Invoke-NativeCommand -FilePath 'powercfg.exe' -Arguments @('/list')
    return ($res.Text -match [regex]::Escape($PlanGuid))
}

function Set-PowerPlanSettingSilent {
    param(
        [Parameter(Mandatory)][string]$PlanGuid,
        [Parameter(Mandatory)][string]$SubgroupGuid,
        [Parameter(Mandatory)][string]$SettingGuid,
        [int]$DcValue = -1,
        [int]$AcValue = -1
    )
    if ($DryRun) { return $true }
    $ok = $true
    if ($DcValue -ge 0) {
        $res = Invoke-NativeCommand -FilePath 'powercfg.exe' -Arguments @('/setdcvalueindex', $PlanGuid, $SubgroupGuid, $SettingGuid, "$DcValue")
        if ($res.ExitCode -ne 0) { $ok = $false }
    }
    if ($AcValue -ge 0) {
        $res = Invoke-NativeCommand -FilePath 'powercfg.exe' -Arguments @('/setacvalueindex', $PlanGuid, $SubgroupGuid, $SettingGuid, "$AcValue")
        if ($res.ExitCode -ne 0) { $ok = $false }
    }
    return $ok
}

function Restore-SilentPlanEppGuard {
    param([Parameter(Mandatory)][string]$PlanGuid)
    if ($DryRun) { return }
    if ($PlanGuid.ToLowerInvariant() -eq $Script:Config.BalancedBaseGuid) { return }
    $c = $Script:Config
    [void](Set-PowerPlanSettingSilent -PlanGuid $PlanGuid -SubgroupGuid $c.SubProcessor -SettingGuid $c.GuidPerfEpp  -DcValue 90 -AcValue 75)
    [void](Set-PowerPlanSettingSilent -PlanGuid $PlanGuid -SubgroupGuid $c.SubProcessor -SettingGuid $c.GuidPerfEpp1 -DcValue 90 -AcValue 75)
}

function Apply-OptimizedBatteryPlanSettings {
    param([Parameter(Mandatory)][string]$PlanGuid)

    # Hard safety guard: NEVER modify Windows' built-in Balanced power plan
    if ($PlanGuid.ToLowerInvariant() -eq $Script:Config.BalancedBaseGuid) {
        throw 'Refusing to modify the built-in Balanced power plan.'
    }

    $c = $Script:Config

    # Processor (common Intel hybrid P/E-core & AMD settings; unsupported ones are silently skipped)
    [void](Set-PowerPlanSettingSilent -PlanGuid $PlanGuid -SubgroupGuid $c.SubProcessor     -SettingGuid $c.GuidPerfBoostMode    -DcValue 0   -AcValue 3)
    [void](Set-PowerPlanSettingSilent -PlanGuid $PlanGuid -SubgroupGuid $c.SubProcessor     -SettingGuid $c.GuidProcThrottleMax  -DcValue 60  -AcValue 75)
    [void](Set-PowerPlanSettingSilent -PlanGuid $PlanGuid -SubgroupGuid $c.SubProcessor     -SettingGuid $c.GuidProcThrottleMax1 -DcValue 60  -AcValue 75)
    [void](Set-PowerPlanSettingSilent -PlanGuid $PlanGuid -SubgroupGuid $c.SubProcessor     -SettingGuid $c.GuidProcThrottleMin  -DcValue 5   -AcValue 5)
    [void](Set-PowerPlanSettingSilent -PlanGuid $PlanGuid -SubgroupGuid $c.SubProcessor     -SettingGuid $c.GuidProcThrottleMin1 -DcValue 5   -AcValue 5)
    [void](Set-PowerPlanSettingSilent -PlanGuid $PlanGuid -SubgroupGuid $c.SubProcessor     -SettingGuid $c.GuidPerfEpp          -DcValue 90  -AcValue 75)
    [void](Set-PowerPlanSettingSilent -PlanGuid $PlanGuid -SubgroupGuid $c.SubProcessor     -SettingGuid $c.GuidPerfEpp1         -DcValue 90  -AcValue 75)
    [void](Set-PowerPlanSettingSilent -PlanGuid $PlanGuid -SubgroupGuid $c.SubProcessor     -SettingGuid $c.GuidSysCoolPol       -DcValue 0   -AcValue 0)

    # PCIe ASPM, Wi-Fi, USB, Intel Graphics
    [void](Set-PowerPlanSettingSilent -PlanGuid $PlanGuid -SubgroupGuid $c.SubPciExpress    -SettingGuid $c.GuidAspm             -DcValue 2   -AcValue 2)
    [void](Set-PowerPlanSettingSilent -PlanGuid $PlanGuid -SubgroupGuid $c.SubWireless      -SettingGuid $c.GuidWirelessPower    -DcValue 3)
    [void](Set-PowerPlanSettingSilent -PlanGuid $PlanGuid -SubgroupGuid $c.SubUsb           -SettingGuid $c.GuidUsbSuspend       -DcValue 1)
    [void](Set-PowerPlanSettingSilent -PlanGuid $PlanGuid -SubgroupGuid $c.SubIntelGraphics -SettingGuid $c.GuidIntelGfxPlan     -DcValue 0)

    # Windows Energy Saver (100% Aggressive on battery)
    [void](Set-PowerPlanSettingSilent -PlanGuid $PlanGuid -SubgroupGuid $c.SubEnergySaver   -SettingGuid $c.GuidEsThreshold      -DcValue 100)
    [void](Set-PowerPlanSettingSilent -PlanGuid $PlanGuid -SubgroupGuid $c.SubEnergySaver   -SettingGuid $c.GuidEsPolicy         -DcValue 1)

    # Desktop background, Multimedia, Sleep, and Display idle timeouts
    [void](Set-PowerPlanSettingSilent -PlanGuid $PlanGuid -SubgroupGuid $c.SubDesktopBg     -SettingGuid $c.GuidSlideshow        -DcValue 1)
    [void](Set-PowerPlanSettingSilent -PlanGuid $PlanGuid -SubgroupGuid $c.SubMultimedia    -SettingGuid $c.GuidVideoPlayback    -DcValue 2)
    [void](Set-PowerPlanSettingSilent -PlanGuid $PlanGuid -SubgroupGuid $c.SubSleep         -SettingGuid $c.GuidWakeTimers       -DcValue 0)
    [void](Set-PowerPlanSettingSilent -PlanGuid $PlanGuid -SubgroupGuid $c.SubSleep         -SettingGuid $c.GuidSleepIdle        -DcValue 600)
    [void](Set-PowerPlanSettingSilent -PlanGuid $PlanGuid -SubgroupGuid $c.SubDisplay       -SettingGuid $c.GuidDisplayIdle      -DcValue 180)
}

function Ensure-OptimizedBatteryPowerPlan {
    param([switch]$ForceReset)
    $planName = $Script:Config.CustomPlanName
    $existingGuid = Find-PowerPlanGuidByName -PlanName $planName

    if ($DryRun) {
        if ($existingGuid) {
            if ($ForceReset) {
                Write-Step 'INFO' "[DRY-RUN] Existing separate '$planName' plan ($existingGuid) will be reset to recommended defaults (Balanced untouched)."
            } else {
                Write-Step 'INFO' "[DRY-RUN] Existing separate '$planName' plan ($existingGuid) will be used (user customizations preserved; Balanced untouched)."
            }
            return $existingGuid
        } else {
            Write-Step 'INFO' "[DRY-RUN] Dedicated '$planName' plan will be created from Balanced (Balanced remains untouched)."
            return $null
        }
    }

    $planGuid = $existingGuid
    $createdNew = $false
    if (-not $planGuid) {
        $dupRes = Invoke-NativeCommand -FilePath 'powercfg.exe' -Arguments @('/duplicatescheme', $Script:Config.BalancedBaseGuid)
        if ($dupRes.ExitCode -ne 0 -or $dupRes.Text -notmatch '([0-9a-fA-F]{8}-(?:[0-9a-fA-F]{4}-){3}[0-9a-fA-F]{12})') {
            Write-Step 'ERROR' "Failed to create dedicated '$planName' power plan."
            return $null
        }
        $planGuid = $Matches[1].ToLowerInvariant()
        [void](Invoke-NativeCommand -FilePath 'powercfg.exe' -Arguments @('/changename', $planGuid, $planName, $Script:Config.CustomPlanDesc))
        Write-Step 'OK' "Created dedicated '$planName' power plan (Balanced left untouched)."
        $createdNew = $true
    }

    if ($createdNew -or $ForceReset) {
        Apply-OptimizedBatteryPlanSettings -PlanGuid $planGuid
        Write-Step 'OK' "Applied optimized silent & battery settings to '$planName'."
    } else {
        # Preserve user's custom timeouts/settings; only ensure Control Center hasn't reset EPP
        Restore-SilentPlanEppGuard -PlanGuid $planGuid
        Write-Step 'SKIP' "Using existing '$planName' plan (custom edits preserved; use -ResetPlan to restore defaults)."
    }
    return $planGuid
}

function Set-ActivePowerPlan {
    param(
        [Parameter(Mandatory)][string]$PlanGuid,
        [Parameter(Mandatory)][string]$PlanLabel,
        [switch]$ForceApply
    )
    if (-not (Test-PowerPlanExists -PlanGuid $PlanGuid)) {
        Write-Step 'ERROR' "Power plan '$PlanLabel' was not found on this system ($PlanGuid)."
        return $false
    }
    $current = Get-ActivePowerPlanGuid
    if (-not $ForceApply -and $current -eq $PlanGuid.ToLowerInvariant()) {
        Write-Step 'SKIP' "Power plan is already set to '$PlanLabel'."
        return $true
    }
    if ($DryRun) {
        Write-Step 'INFO' "[DRY-RUN] Power plan will switch to '$PlanLabel'."
        return $true
    }
    $res = Invoke-NativeCommand -FilePath 'powercfg.exe' -Arguments @('/setactive', $PlanGuid)
    if ($res.ExitCode -eq 0) {
        if ($ForceApply -and $current -eq $PlanGuid.ToLowerInvariant()) {
            Write-Step 'OK' "Refreshed active power plan '$PlanLabel'."
        } else {
            Write-Step 'OK' "Switched power plan to '$PlanLabel'."
        }
        return $true
    }
    Write-Step 'ERROR' "Failed to switch power plan to '$PlanLabel' (Exit code: $($res.ExitCode))."
    return $false
}

# ==============================================================================
#  REGISTRY HELPERS (2 reversible per-user HKCU settings)
# ==============================================================================
function Get-RegistryValueState {
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][string]$Name
    )
    try {
        if (-not (Test-Path -LiteralPath $Path)) {
            return [PSCustomObject]@{ Existed = $false; Value = $null }
        }
        $props = Get-ItemProperty -LiteralPath $Path -Name $Name -ErrorAction Stop
        return [PSCustomObject]@{ Existed = $true; Value = [int]$props.$Name }
    } catch {
        return [PSCustomObject]@{ Existed = $false; Value = $null }
    }
}

function Set-RegistryDwordValue {
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][string]$Name,
        [Parameter(Mandatory)][int]$Value
    )
    if ($DryRun) { return $true }
    try {
        if (-not (Test-Path -LiteralPath $Path)) {
            New-Item -Path $Path -Force -ErrorAction Stop | Out-Null
        }
        New-ItemProperty -LiteralPath $Path -Name $Name -Value $Value -PropertyType DWord -Force -ErrorAction Stop | Out-Null
        return $true
    } catch {
        return $false
    }
}

function Restore-RegistryDwordState {
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][string]$Name,
        [Parameter(Mandatory)]$SavedState
    )
    if ($null -eq $SavedState) { return $true }
    if ($DryRun) { return $true }
    try {
        $existed = [bool](Get-ObjProp $SavedState 'Existed' $false)
        $val     = Get-ObjProp $SavedState 'Value' $null
        if ($existed -and $null -ne $val) {
            return (Set-RegistryDwordValue -Path $Path -Name $Name -Value ([int]$val))
        } else {
            if (Test-Path -LiteralPath $Path) {
                $cur = Get-ItemProperty -LiteralPath $Path -Name $Name -ErrorAction SilentlyContinue
                if ($null -ne $cur) {
                    Remove-ItemProperty -LiteralPath $Path -Name $Name -ErrorAction Stop
                }
            }
            return $true
        }
    } catch {
        return $false
    }
}

# ==============================================================================
#  DYNAMIC DISPLAY REFRESH RATE (60 / 120 / 144 / 165 / 240 / 300 Hz...)
# ==============================================================================
function Initialize-DisplayNativeType {
    if ('MonsterSilent.DisplayHelper.NativeMethods' -as [type]) { return }
    Add-Type -Namespace 'MonsterSilent.DisplayHelper' -Name 'NativeMethods' -MemberDefinition @'
public const int ENUM_CURRENT_SETTINGS = -1;
public const int CDS_UPDATEREGISTRY = 0x00000001;
public const int CDS_TEST = 0x00000002;
public const int DISP_CHANGE_SUCCESSFUL = 0;
public const int DM_BITSPERPEL = 0x00040000;
public const int DM_PELSWIDTH = 0x00080000;
public const int DM_PELSHEIGHT = 0x00100000;
public const int DM_DISPLAYFREQUENCY = 0x00400000;

[System.Runtime.InteropServices.StructLayout(System.Runtime.InteropServices.LayoutKind.Sequential, CharSet = System.Runtime.InteropServices.CharSet.Auto)]
public struct DEVMODE {
    [System.Runtime.InteropServices.MarshalAs(System.Runtime.InteropServices.UnmanagedType.ByValTStr, SizeConst = 32)]
    public string dmDeviceName;
    public short dmSpecVersion;
    public short dmDriverVersion;
    public short dmSize;
    public short dmDriverExtra;
    public int dmFields;
    public int dmPositionX;
    public int dmPositionY;
    public int dmDisplayOrientation;
    public int dmDisplayFixedOutput;
    public short dmColor;
    public short dmDuplex;
    public short dmYResolution;
    public short dmTTOption;
    public short dmCollate;
    [System.Runtime.InteropServices.MarshalAs(System.Runtime.InteropServices.UnmanagedType.ByValTStr, SizeConst = 32)]
    public string dmFormName;
    public short dmLogPixels;
    public int dmBitsPerPel;
    public int dmPelsWidth;
    public int dmPelsHeight;
    public int dmDisplayFlags;
    public int dmDisplayFrequency;
    public int dmICMMethod;
    public int dmICMIntent;
    public int dmMediaType;
    public int dmDitherType;
    public int dmReserved1;
    public int dmReserved2;
    public int dmPanningWidth;
    public int dmPanningHeight;
}

[System.Runtime.InteropServices.DllImport("user32.dll", CharSet = System.Runtime.InteropServices.CharSet.Auto)]
public static extern bool EnumDisplaySettings(string lpszDeviceName, int iModeNum, ref DEVMODE lpDevMode);

[System.Runtime.InteropServices.DllImport("user32.dll", CharSet = System.Runtime.InteropServices.CharSet.Auto)]
public static extern int ChangeDisplaySettings(ref DEVMODE lpDevMode, int dwFlags);

public static DEVMODE GetCurrentMode() {
    DEVMODE dm = new DEVMODE();
    dm.dmSize = (short)System.Runtime.InteropServices.Marshal.SizeOf(typeof(DEVMODE));
    if (!EnumDisplaySettings(null, ENUM_CURRENT_SETTINGS, ref dm)) {
        dm.dmPelsWidth = 0;
    }
    return dm;
}

public static int[] GetSupportedRefreshRates() {
    DEVMODE cur = GetCurrentMode();
    if (cur.dmPelsWidth <= 0 || cur.dmPelsHeight <= 0) {
        return new int[0];
    }
    System.Collections.Generic.HashSet<int> rates = new System.Collections.Generic.HashSet<int>();
    DEVMODE mode = new DEVMODE();
    mode.dmSize = (short)System.Runtime.InteropServices.Marshal.SizeOf(typeof(DEVMODE));
    int i = 0;
    while (EnumDisplaySettings(null, i, ref mode)) {
        if (mode.dmPelsWidth == cur.dmPelsWidth &&
            mode.dmPelsHeight == cur.dmPelsHeight &&
            mode.dmBitsPerPel == cur.dmBitsPerPel &&
            mode.dmDisplayOrientation == cur.dmDisplayOrientation &&
            mode.dmDisplayFrequency > 0) {
            rates.Add(mode.dmDisplayFrequency);
        }
        i++;
    }
    int[] arr = new int[rates.Count];
    rates.CopyTo(arr);
    System.Array.Sort(arr);
    return arr;
}

public static int SetRefreshRateSafe(int targetHz) {
    DEVMODE cur = GetCurrentMode();
    if (cur.dmPelsWidth <= 0 || cur.dmPelsHeight <= 0) {
        return -99;
    }
    if (cur.dmDisplayFrequency == targetHz) {
        return 0;
    }
    DEVMODE mode = new DEVMODE();
    mode.dmSize = (short)System.Runtime.InteropServices.Marshal.SizeOf(typeof(DEVMODE));
    int i = 0;
    bool found = false;
    while (EnumDisplaySettings(null, i, ref mode)) {
        if (mode.dmPelsWidth == cur.dmPelsWidth &&
            mode.dmPelsHeight == cur.dmPelsHeight &&
            mode.dmBitsPerPel == cur.dmBitsPerPel &&
            mode.dmDisplayOrientation == cur.dmDisplayOrientation &&
            mode.dmDisplayFrequency == targetHz) {
            found = true;
            break;
        }
        i++;
    }
    if (!found) {
        return -98;
    }
    mode.dmFields = DM_BITSPERPEL | DM_PELSWIDTH | DM_PELSHEIGHT | DM_DISPLAYFREQUENCY;
    int testResult = ChangeDisplaySettings(ref mode, CDS_TEST);
    if (testResult != DISP_CHANGE_SUCCESSFUL) {
        return testResult;
    }
    return ChangeDisplaySettings(ref mode, CDS_UPDATEREGISTRY);
}
'@ -ErrorAction Stop | Out-Null
}

function Get-DisplayRefreshInfo {
    try {
        Initialize-DisplayNativeType
        $cur = [MonsterSilent.DisplayHelper.NativeMethods]::GetCurrentMode()
        if ($cur.dmPelsWidth -le 0 -or $cur.dmDisplayFrequency -le 0) {
            return $null
        }
        $rates = @([MonsterSilent.DisplayHelper.NativeMethods]::GetSupportedRefreshRates())
        return [PSCustomObject]@{
            Width     = [int]$cur.dmPelsWidth
            Height    = [int]$cur.dmPelsHeight
            CurrentHz = [int]$cur.dmDisplayFrequency
            Rates     = $rates
        }
    } catch {
        return $null
    }
}

function Select-TargetBatteryRefreshRate {
    param([Parameter(Mandatory)]$DisplayInfo)
    $curHz = [int]$DisplayInfo.CurrentHz
    $rates = @($DisplayInfo.Rates | Sort-Object -Unique)

    # Prefer 60 Hz when supported and current rate is higher
    if (($rates -contains $Script:Config.PreferredBatteryHz) -and $curHz -gt $Script:Config.PreferredBatteryHz) {
        return [int]$Script:Config.PreferredBatteryHz
    }

    # Fallback: lowest supported rate >= 48 Hz below current rate
    $lower = @($rates | Where-Object { $_ -ge $Script:Config.MinSafeBatteryHz -and $_ -lt $curHz })
    if ($lower.Count -gt 0) {
        return [int]$lower[0]
    }

    return $null
}

# ==============================================================================
#  STATE FILE (state.json) HELPERS
# ==============================================================================
function Read-SavedState {
    if (-not (Test-Path -LiteralPath $Script:StateFile)) {
        return $null
    }
    try {
        return (Get-Content -LiteralPath $Script:StateFile -Raw -Encoding UTF8 | ConvertFrom-Json)
    } catch {
        Write-Step 'WARN' 'Could not read state.json; proceeding with safe defaults.'
        return $null
    }
}

function Save-StateFile {
    param([Parameter(Mandatory)]$StateObj)
    if ($DryRun) { return }
    try {
        $json = $StateObj | ConvertTo-Json -Depth 4
        Set-Content -LiteralPath $Script:StateFile -Value $json -Encoding UTF8 -ErrorAction Stop
    } catch {
        Write-Step 'WARN' "Failed to save state file: $($_.Exception.Message)"
    }
}

function Remove-StateFile {
    if ($DryRun) { return }
    try {
        if (Test-Path -LiteralPath $Script:StateFile) {
            Remove-Item -LiteralPath $Script:StateFile -Force -ErrorAction Stop
        }
    } catch {
        Write-Step 'WARN' "Failed to remove state.json: $($_.Exception.Message)"
    }
}

# ==============================================================================
#  DESKTOP SHORTCUT AUTO-RENAME (Silent / Performance)
# ==============================================================================
function Initialize-ShellNotifyType {
    if ('MonsterSilent.ShellHelper.NativeMethods' -as [type]) { return }
    Add-Type -Namespace 'MonsterSilent.ShellHelper' -Name 'NativeMethods' -MemberDefinition @'
[System.Runtime.InteropServices.DllImport("shell32.dll", CharSet = System.Runtime.InteropServices.CharSet.Unicode)]
public static extern void SHChangeNotify(int wEventId, uint uFlags, string dwItem1, string dwItem2);
'@ -ErrorAction Stop | Out-Null
}

function Test-IsOurShortcut {
    param(
        [Parameter(Mandatory)][string]$ShortcutPath,
        [Parameter(Mandatory)]$WshShell
    )
    try {
        if (-not (Test-Path -LiteralPath $ShortcutPath)) { return $false }
        $sc = $WshShell.CreateShortcut($ShortcutPath)
        return ([bool]$sc.Arguments -and $sc.Arguments.IndexOf($Script:ScriptLeaf, [System.StringComparison]::OrdinalIgnoreCase) -ge 0)
    } catch {
        return $false
    }
}

function Find-OurDesktopShortcutPath {
    $desktop = [Environment]::GetFolderPath('Desktop')
    if (-not $desktop -or -not (Test-Path -LiteralPath $desktop)) { return $null }
    $wsh = $null
    try {
        $wsh = New-Object -ComObject WScript.Shell
        foreach ($known in @('Silent.lnk', 'Performance.lnk', 'Monster Silent.lnk', 'Monster Performance.lnk')) {
            $cand = Join-Path $desktop $known
            if (Test-IsOurShortcut -ShortcutPath $cand -WshShell $wsh) { return $cand }
        }
        foreach ($f in @(Get-ChildItem -LiteralPath $desktop -Filter '*.lnk' -File -ErrorAction SilentlyContinue)) {
            if (Test-IsOurShortcut -ShortcutPath $f.FullName -WshShell $wsh) { return $f.FullName }
        }
        return $null
    } catch {
        return $null
    } finally {
        if ($null -ne $wsh) {
            try { [void][System.Runtime.InteropServices.Marshal]::ReleaseComObject($wsh) } catch { }
        }
    }
}

function Update-DesktopShortcutName {
    param(
        [Parameter(Mandatory)][ValidateSet('Silent', 'Performance')]
        [string]$ActiveLabel
    )

    if ($DryRun) {
        Write-Step 'INFO' "[DRY-RUN] Desktop shortcut will be renamed to '$ActiveLabel'."
        return
    }

    $desktop = [Environment]::GetFolderPath('Desktop')
    if (-not $desktop -or -not (Test-Path -LiteralPath $desktop)) {
        Write-Step 'SKIP' 'Desktop folder unavailable; shortcut name unchanged.'
        return
    }

    $targetName = "$ActiveLabel.lnk"
    $targetPath = Join-Path $desktop $targetName
    $wsh = $null
    try {
        $wsh = New-Object -ComObject WScript.Shell

        # If another unrelated app owns Silent.lnk / Performance.lnk, use 'Monster <Label>.lnk'
        if ((Test-Path -LiteralPath $targetPath) -and -not (Test-IsOurShortcut -ShortcutPath $targetPath -WshShell $wsh)) {
            $targetName = "Monster $ActiveLabel.lnk"
            $targetPath = Join-Path $desktop $targetName
            if ((Test-Path -LiteralPath $targetPath) -and -not (Test-IsOurShortcut -ShortcutPath $targetPath -WshShell $wsh)) {
                Write-Step 'WARN' "Another unrelated '$ActiveLabel.lnk' and 'Monster $ActiveLabel.lnk' exist on the Desktop; skipping rename."
                return
            }
        }

        if (Test-IsOurShortcut -ShortcutPath $targetPath -WshShell $wsh) {
            foreach ($oldName in @('Silent.lnk', 'Performance.lnk', 'Monster Silent.lnk', 'Monster Performance.lnk')) {
                $cand = Join-Path $desktop $oldName
                if (-not [string]::Equals($cand, $targetPath, [System.StringComparison]::OrdinalIgnoreCase) -and (Test-IsOurShortcut -ShortcutPath $cand -WshShell $wsh)) {
                    Remove-Item -LiteralPath $cand -Force -ErrorAction SilentlyContinue
                    try {
                        Initialize-ShellNotifyType
                        [MonsterSilent.ShellHelper.NativeMethods]::SHChangeNotify(0x00000004, 0x3005, $cand, $null)
                    } catch { }
                }
            }
            Write-Step 'SKIP' "Desktop shortcut is already named '$([System.IO.Path]::GetFileNameWithoutExtension($targetName))'."
            return
        }

        $existingPath = Find-OurDesktopShortcutPath
        if ($existingPath) {
            $moved = $false
            for ($attempt = 0; $attempt -lt 3; $attempt++) {
                try {
                    [System.IO.File]::Move($existingPath, $targetPath)
                    $moved = $true
                    break
                } catch {
                    Start-Sleep -Milliseconds 200
                }
            }
            if ($moved) {
                try {
                    Initialize-ShellNotifyType
                    # 0x3005 = SHCNF_PATHW | SHCNF_FLUSH | SHCNF_FLUSHNOWAIT
                    [MonsterSilent.ShellHelper.NativeMethods]::SHChangeNotify(0x00000001, 0x3005, $existingPath, $targetPath)
                } catch { }
                Write-Step 'OK' "Desktop shortcut renamed to '$([System.IO.Path]::GetFileNameWithoutExtension($targetName))'."
            } else {
                Write-Step 'WARN' "Failed to rename Desktop shortcut to '$([System.IO.Path]::GetFileNameWithoutExtension($targetName))'."
            }
        } else {
            $psExePath = Join-Path $Script:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
            $sc = $wsh.CreateShortcut($targetPath)
            $sc.TargetPath       = $psExePath
            $sc.Arguments        = "-NoProfile -ExecutionPolicy Bypass -File `"$($Script:ScriptPath)`""
            $sc.WorkingDirectory = $Script:ScriptDir
            $sc.IconLocation     = Resolve-ShortcutIconLocation
            $sc.Description      = 'Monster Silent / Performance Mode Toggle'
            $sc.Save()
            $b = [System.IO.File]::ReadAllBytes($targetPath)
            $b[0x15] = $b[0x15] -bor 0x20
            [System.IO.File]::WriteAllBytes($targetPath, $b)
            try {
                Initialize-ShellNotifyType
                [MonsterSilent.ShellHelper.NativeMethods]::SHChangeNotify(0x00000002, 0x3005, $targetPath, $null)
            } catch { }
            Write-Step 'OK' "Created Desktop shortcut named '$([System.IO.Path]::GetFileNameWithoutExtension($targetName))'."
        }
    } catch {
        Write-Step 'WARN' "Could not update Desktop shortcut name: $($_.Exception.Message)"
    } finally {
        if ($null -ne $wsh) {
            try { [void][System.Runtime.InteropServices.Marshal]::ReleaseComObject($wsh) } catch { }
        }
    }
}

# ==============================================================================
#  STATUS DISPLAY (-Status)
# ==============================================================================
function Show-CurrentStatus {
    $gpus   = Get-LaptopGpuAdapters
    $ccInfo = Get-ControlCenterInfo
    $cc     = Get-ControlCenterPage1State -CcInfo $ccInfo
    $plan   = Get-ActivePowerPlanGuid
    $custom = Find-PowerPlanGuidByName -PlanName $Script:Config.CustomPlanName
    $disp   = Get-DisplayRefreshInfo
    $bg     = Get-RegistryValueState -Path $Script:Config.BgAppsRegPath -Name $Script:Config.BgAppsValueName
    $trans  = Get-RegistryValueState -Path $Script:Config.ThemeRegPath -Name $Script:Config.TransparencyName
    $state  = Read-SavedState

    $scPath = Find-OurDesktopShortcutPath
    $scText = if ($scPath) { [System.IO.Path]::GetFileNameWithoutExtension($scPath) } else { 'Not found' }

    $tierText = switch ($ccInfo.Tier) {
        1 { 'Full Support (Monster/Clevo Control Center + Hardware GPU Power-Off)' }
        2 { 'Partial Support (Clevo DCHU + Universal GPU Toggle)' }
        default { 'Universal Windows Mode (No Control Center detected)' }
    }

    $dgpuText = if ($null -ne $gpus.Dgpu) { "$($gpus.Dgpu.Description) [$($gpus.Dgpu.Status)]" } else { 'Not found' }
    $igpuText = if ($null -ne $gpus.Igpu) { "$($gpus.Igpu.Description) [$($gpus.Igpu.Status)]" } else { 'Not found' }
    $ccText   = if ($null -ne $cc) { Get-ControlCenterModeName $cc.PowerMode } else { 'Unavailable' }

    $planText = if ($custom -and $plan -eq $custom) {
        "$($Script:Config.CustomPlanName) ($plan)"
    } elseif ($plan -eq $Script:Config.BalancedBaseGuid) {
        "Balanced ($plan)"
    } elseif ($plan) {
        $plan
    } else {
        'Unavailable'
    }

    $dispText = if ($null -ne $disp) {
        $rateStr = ($disp.Rates | Sort-Object -Unique) -join ', '
        "$($disp.Width)x$($disp.Height) @ $($disp.CurrentHz) Hz (Supported: $rateStr Hz)"
    } else {
        'Unavailable'
    }

    Write-Host ''
    Write-Host '=== CURRENT SYSTEM STATUS ===' -ForegroundColor Cyan
    Write-Host ("  Desktop Shortcut       : $scText")
    Write-Host ("  Compatibility Tier     : $tierText")
    Write-Host ("  Control Center Mode    : $ccText")
    Write-Host ("  Discrete GPU (dGPU)    : $dgpuText")
    Write-Host ("  Integrated GPU (iGPU)  : $igpuText")
    Write-Host ("  Active Power Plan      : $planText")
    Write-Host ("  Dedicated Silent Plan  : " + ($(if ($custom) { "Ready ($custom)" } else { 'Not created yet (created on install/first run)' })))
    Write-Host ("  Display Refresh Rate   : $dispText")
    Write-Host ("  Background UWP Block   : " + ($(if ($bg.Existed -and $bg.Value -eq 1) { 'Enabled (Restricted)' } else { 'Disabled (Normal)' })))
    Write-Host ("  Transparency Effects   : " + ($(if ($trans.Existed -and $trans.Value -eq 0) { 'Disabled' } else { 'Enabled' })))
    Write-Host ("  Saved State Mode       : " + (Get-ObjProp $state 'Mode' 'None (Performance)'))
    Write-Host ''
}

# ==============================================================================
#  MODE SWITCH ROUTINES
# ==============================================================================
function Enable-SilentMode {
    Write-Host ''
    Write-Host '======================================================' -ForegroundColor Cyan
    Write-Host '  ACTIVATING SILENT MODE (MAX BATTERY LIFE)...' -ForegroundColor Cyan
    Write-Host '======================================================' -ForegroundColor Cyan
    Write-Host ''

    $gpus   = Get-LaptopGpuAdapters
    $ccInfo = Get-ControlCenterInfo

    # 1. Capture current settings if not already saved (PrevHz is captured right before changing Hz)
    $existingState = Read-SavedState
    if ($null -eq $existingState -or (Get-ObjProp $existingState 'Mode' '') -ne 'SILENT') {
        $activePlan = Get-ActivePowerPlanGuid
        $customGuid = Find-PowerPlanGuidByName -PlanName $Script:Config.CustomPlanName
        $prevPlan   = if ($activePlan -and $activePlan -ne $customGuid) { $activePlan } else { $Script:Config.BalancedBaseGuid }
        $prevBg     = Get-RegistryValueState -Path $Script:Config.BgAppsRegPath -Name $Script:Config.BgAppsValueName
        $prevTrans  = Get-RegistryValueState -Path $Script:Config.ThemeRegPath -Name $Script:Config.TransparencyName

        $stateObj = [ordered]@{
            Mode                  = 'SILENT'
            ActivatedAt           = (Get-Date -Format 'o')
            PrevPowerPlanGuid     = $prevPlan
            PrevBgApps            = @{ Existed = $prevBg.Existed; Value = $prevBg.Value }
            PrevTrans             = @{ Existed = $prevTrans.Existed; Value = $prevTrans.Value }
            PrevHz                = $null
            ChangedHz             = $false
            PrevQuiteNvOffDisable = $null
        }
        Save-StateFile -StateObj $stateObj
    } else {
        $oldBg    = Get-ObjProp $existingState 'PrevBgApps' $null
        $oldTrans = Get-ObjProp $existingState 'PrevTrans'  $null
        $stateObj = [ordered]@{
            Mode                  = 'SILENT'
            ActivatedAt           = (Get-ObjProp $existingState 'ActivatedAt' (Get-Date -Format 'o'))
            PrevPowerPlanGuid     = (Get-ObjProp $existingState 'PrevPowerPlanGuid' $Script:Config.BalancedBaseGuid)
            PrevBgApps            = @{ Existed = [bool](Get-ObjProp $oldBg 'Existed' $false); Value = (Get-ObjProp $oldBg 'Value' $null) }
            PrevTrans             = @{ Existed = [bool](Get-ObjProp $oldTrans 'Existed' $false); Value = (Get-ObjProp $oldTrans 'Value' $null) }
            PrevHz                = (Get-ObjProp $existingState 'PrevHz' $null)
            ChangedHz             = [bool](Get-ObjProp $existingState 'ChangedHz' $false)
            PrevQuiteNvOffDisable = (Get-ObjProp $existingState 'PrevQuiteNvOffDisable' $null)
        }
    }

    # 2. Activate dedicated 'Monster Silent Battery' plan FIRST so Control Center never alters Balanced
    $planGuid = Ensure-OptimizedBatteryPowerPlan -ForceReset:$ResetPlan
    if ($planGuid) {
        [void](Set-ActivePowerPlan -PlanGuid $planGuid -PlanLabel $Script:Config.CustomPlanName -ForceApply)
    } elseif ($DryRun) {
        Write-Step 'INFO' "[DRY-RUN] Power plan will switch to '$($Script:Config.CustomPlanName)'."
    }

    # 3. Switch Control Center to Quiet Mode and power off discrete GPU (popup suppressed)
    $ccSilentOk = Set-ControlCenterSilentGpuOff -CcInfo $ccInfo -Gpus $gpus -StateObj $stateObj
    Save-StateFile -StateObj $stateObj

    # 4. Guard PERFEPP/PERFEPP1 on 'Monster Silent Battery' in case Control Center wrote to the active plan
    if ($planGuid -and -not $DryRun) {
        Restore-SilentPlanEppGuard -PlanGuid $planGuid
        [void](Invoke-NativeCommand -FilePath 'powercfg.exe' -Arguments @('/setactive', $planGuid))
    }

    # 5. Restrict background Store (UWP) apps
    if (Set-RegistryDwordValue -Path $Script:Config.BgAppsRegPath -Name $Script:Config.BgAppsValueName -Value 1) {
        if ($DryRun) {
            Write-Step 'INFO' '[DRY-RUN] Background Microsoft Store (UWP) apps will be restricted.'
        } else {
            Write-Step 'OK' 'Background Microsoft Store (UWP) apps restricted.'
        }
    } else {
        Write-Step 'WARN' 'Failed to update background apps setting.'
    }

    # 6. Disable transparency effects
    if (Set-RegistryDwordValue -Path $Script:Config.ThemeRegPath -Name $Script:Config.TransparencyName -Value 0) {
        if ($DryRun) {
            Write-Step 'INFO' '[DRY-RUN] Windows transparency effects will be disabled.'
        } else {
            Write-Step 'OK' 'Windows transparency effects disabled.'
        }
    } else {
        Write-Step 'WARN' 'Failed to update transparency setting.'
    }

    # 7. Lower display refresh rate AFTER GPU disconnect (reads the actual active laptop panel)
    $liveDisp = Get-DisplayRefreshInfo
    if ($null -ne $liveDisp) {
        $targetHz = Select-TargetBatteryRefreshRate -DisplayInfo $liveDisp
        if ($null -ne $targetHz) {
            if ($DryRun) {
                Write-Step 'INFO' "[DRY-RUN] Display refresh rate will change from $($liveDisp.CurrentHz) Hz to $targetHz Hz."
            } else {
                try {
                    Initialize-DisplayNativeType
                    $res = [MonsterSilent.DisplayHelper.NativeMethods]::SetRefreshRateSafe($targetHz)
                    if ($res -eq 0) {
                        if (-not $stateObj['ChangedHz']) {
                            $stateObj['PrevHz'] = [int]$liveDisp.CurrentHz
                        }
                        $stateObj['ChangedHz'] = $true
                        Save-StateFile -StateObj $stateObj
                        Write-Step 'OK' "Display refresh rate changed: $($liveDisp.CurrentHz) Hz -> $targetHz Hz."
                    } else {
                        Write-Step 'WARN' "Could not set display refresh rate to $targetHz Hz (Code: $res)."
                    }
                } catch {
                    Write-Step 'WARN' "Failed to change display refresh rate: $($_.Exception.Message)"
                }
            }
        } else {
            Write-Step 'SKIP' "Display refresh rate is already at its lowest suitable value ($($liveDisp.CurrentHz) Hz)."
        }
    } else {
        Write-Step 'SKIP' 'Display refresh rate unavailable (unchanged).'
    }

    # 8. Rename Desktop shortcut to 'Silent'
    if ($DryRun -or $ccSilentOk) {
        Update-DesktopShortcutName -ActiveLabel 'Silent'
    } else {
        $liveCc = Get-ControlCenterPage1State -CcInfo $ccInfo
        if ($null -ne $liveCc -and $liveCc.PowerMode -in @($Script:Config.CcModeQuietPlus, $Script:Config.CcModeQuiet)) {
            Update-DesktopShortcutName -ActiveLabel 'Silent'
        }
    }

    Write-Host ''
    if ($Script:HasError) {
        Write-Host '  Silent Mode finished with errors. Please review the messages above.' -ForegroundColor Red
    } elseif ($Script:HasWarning) {
        Write-Host '  Silent Mode finished with warnings. Please review the messages above.' -ForegroundColor Yellow
    } else {
        Write-Host '  Silent Mode is ready! Click again to restore Performance Mode and all previous settings.' -ForegroundColor Green
    }
    Write-Host ''
}

function Enable-PerformanceMode {
    Write-Host ''
    Write-Host '======================================================' -ForegroundColor Yellow
    Write-Host '  RESTORING PERFORMANCE (NORMAL) MODE...' -ForegroundColor Yellow
    Write-Host '======================================================' -ForegroundColor Yellow
    Write-Host ''

    $gpus   = Get-LaptopGpuAdapters
    $ccInfo = Get-ControlCenterInfo
    $saved  = Read-SavedState

    # 1. Switch back to previous power plan (or Balanced) FIRST so Control Center never overwrites 'Monster Silent Battery' EPP
    $customGuid = Find-PowerPlanGuidByName -PlanName $Script:Config.CustomPlanName
    $targetPlan = Get-ObjProp $saved 'PrevPowerPlanGuid' $null
    if (-not $targetPlan -or $targetPlan -eq $customGuid -or -not (Test-PowerPlanExists -PlanGuid $targetPlan)) {
        $targetPlan = $Script:Config.BalancedBaseGuid
    }
    $planLabel = if ($targetPlan -eq $Script:Config.BalancedBaseGuid) { 'Balanced' } else { "Previous plan ($targetPlan)" }
    [void](Set-ActivePowerPlan -PlanGuid $targetPlan -PlanLabel $planLabel)

    # 2. Restore Control Center Performance Mode and power on discrete GPU
    $ccPerfOk = Set-ControlCenterPerformanceGpuOn -CcInfo $ccInfo -Gpus $gpus -SavedState $saved

    # 3. Restore background Store (UWP) apps
    $prevBg = Get-ObjProp $saved 'PrevBgApps' $null
    if ($null -ne $prevBg) {
        if (Restore-RegistryDwordState -Path $Script:Config.BgAppsRegPath -Name $Script:Config.BgAppsValueName -SavedState $prevBg) {
            if ($DryRun) {
                Write-Step 'INFO' '[DRY-RUN] Background Microsoft Store (UWP) apps will be restored.'
            } else {
                Write-Step 'OK' 'Background Microsoft Store (UWP) apps restored.'
            }
        } else {
            Write-Step 'WARN' 'Failed to restore background apps setting.'
        }
    } else {
        Write-Step 'SKIP' 'No saved background apps setting (unchanged).'
    }

    # 4. Restore transparency effects
    $prevTrans = Get-ObjProp $saved 'PrevTrans' $null
    if ($null -ne $prevTrans) {
        if (Restore-RegistryDwordState -Path $Script:Config.ThemeRegPath -Name $Script:Config.TransparencyName -SavedState $prevTrans) {
            if ($DryRun) {
                Write-Step 'INFO' '[DRY-RUN] Windows transparency effects will be restored.'
            } else {
                Write-Step 'OK' 'Windows transparency effects restored.'
            }
        } else {
            Write-Step 'WARN' 'Failed to restore transparency setting.'
        }
    } else {
        Write-Step 'SKIP' 'No saved transparency setting (unchanged).'
    }

    # 5. Restore display refresh rate if we changed it and the active panel supports it
    $changedHz = [bool](Get-ObjProp $saved 'ChangedHz' $false)
    $prevHz    = Get-ObjProp $saved 'PrevHz' $null
    if ($changedHz -and $null -ne $prevHz) {
        $hzVal = [int]$prevHz
        if ($DryRun) {
            Write-Step 'INFO' "[DRY-RUN] Display refresh rate will be restored to $hzVal Hz."
        } else {
            try {
                Initialize-DisplayNativeType
                $curDisp = Get-DisplayRefreshInfo
                if ($null -ne $curDisp -and $curDisp.CurrentHz -eq $hzVal) {
                    Write-Step 'SKIP' "Display refresh rate is already $hzVal Hz."
                } elseif ($null -ne $curDisp -and -not ($curDisp.Rates -contains $hzVal)) {
                    Write-Step 'SKIP' "Current display does not report $hzVal Hz (e.g., external monitor still waking); skipped."
                } else {
                    $res = [MonsterSilent.DisplayHelper.NativeMethods]::SetRefreshRateSafe($hzVal)
                    if ($res -eq 0) {
                        Write-Step 'OK' "Display refresh rate restored to $hzVal Hz."
                    } else {
                        Write-Step 'WARN' "Could not restore display refresh rate to $hzVal Hz (Code: $res)."
                    }
                }
            } catch {
                Write-Step 'WARN' "Failed to restore display refresh rate: $($_.Exception.Message)"
            }
        }
    } else {
        Write-Step 'SKIP' 'Display refresh rate is managed by Control Center.'
    }

    # 6. Clear state file if no critical errors occurred
    if (-not $Script:HasError) {
        Remove-StateFile
    } else {
        Write-Step 'WARN' 'Errors occurred, so state.json was kept for safety; click again to retry.'
    }

    # 7. Rename Desktop shortcut to 'Performance'
    if ($DryRun -or $ccPerfOk) {
        Update-DesktopShortcutName -ActiveLabel 'Performance'
    } else {
        $liveCc = Get-ControlCenterPage1State -CcInfo $ccInfo
        if ($null -ne $liveCc -and $liveCc.PowerMode -eq $Script:Config.CcModePerformance) {
            Update-DesktopShortcutName -ActiveLabel 'Performance'
        }
    }

    Write-Host ''
    if ($Script:HasError) {
        Write-Host '  Performance Mode restore finished with errors. Please review the messages above.' -ForegroundColor Red
    } elseif ($Script:HasWarning) {
        Write-Host '  Performance Mode restore finished with warnings. Please review the messages above.' -ForegroundColor Yellow
    } else {
        Write-Host '  Performance Mode is active! Discrete GPU is on and all settings are restored.' -ForegroundColor Green
    }
    Write-Host ''
}

# ==============================================================================
#  INSTALL & UNINSTALL ROUTINES (Invoked by Install.bat / Uninstall.bat)
# ==============================================================================
function Invoke-InstallRoutine {
    try { $Host.UI.RawUI.WindowTitle = 'Monster Silent Mode - Setup' } catch { }

    Write-Host ''
    Write-Host '======================================================' -ForegroundColor Cyan
    Write-Host '  MONSTER SILENT MODE - SETUP' -ForegroundColor Cyan
    Write-Host '======================================================' -ForegroundColor Cyan
    Write-Host ''

    # 1. Create / update the dedicated power plan with recommended defaults (Balanced is never modified)
    $created = Ensure-OptimizedBatteryPowerPlan -ForceReset
    if ($null -eq $created) {
        Write-Step 'WARN' 'There was an issue creating the dedicated power plan.'
    }

    # 2. Show detected system status
    Show-CurrentStatus

    # 3. Pick initial shortcut name based on live state
    $gpus    = Get-LaptopGpuAdapters
    $ccInfo  = Get-ControlCenterInfo
    $ccState = Get-ControlCenterPage1State -CcInfo $ccInfo
    $initialLabel = 'Performance'
    if (($null -ne $ccState -and $ccState.PowerMode -in @($Script:Config.CcModeQuiet, $Script:Config.CcModeQuietPlus)) -or
        ($null -ne $gpus.Dgpu -and $gpus.Dgpu.Status -in @('Disconnected', 'Disabled'))) {
        $initialLabel = 'Silent'
    }

    # 4. Create Desktop shortcut with Run-As-Admin flag and custom logo icon
    $desktop = [Environment]::GetFolderPath('Desktop')
    if (-not $desktop -or -not (Test-Path -LiteralPath $desktop)) {
        Write-Step 'ERROR' 'Desktop folder unavailable; could not create shortcut.'
    } else {
        $psExePath = Join-Path $Script:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
        $targetLnk = Join-Path $desktop "$initialLabel.lnk"
        $wsh = $null
        try {
            $wsh = New-Object -ComObject WScript.Shell

            # Avoid overwriting an unrelated shortcut with the same name
            if ((Test-Path -LiteralPath $targetLnk) -and -not (Test-IsOurShortcut -ShortcutPath $targetLnk -WshShell $wsh)) {
                $targetLnk = Join-Path $desktop "Monster $initialLabel.lnk"
            }

            # Remove any older shortcut pointing to this script
            foreach ($f in @(Get-ChildItem -LiteralPath $desktop -Filter '*.lnk' -File -ErrorAction SilentlyContinue)) {
                if ((Test-IsOurShortcut -ShortcutPath $f.FullName -WshShell $wsh) -and
                    -not [string]::Equals($f.FullName, $targetLnk, [System.StringComparison]::OrdinalIgnoreCase)) {
                    Remove-Item -LiteralPath $f.FullName -Force -ErrorAction SilentlyContinue
                    try {
                        Initialize-ShellNotifyType
                        [MonsterSilent.ShellHelper.NativeMethods]::SHChangeNotify(0x00000004, 0x3005, $f.FullName, $null)
                    } catch { }
                }
            }

            $sc = $wsh.CreateShortcut($targetLnk)
            $sc.TargetPath       = $psExePath
            $sc.Arguments        = "-NoProfile -ExecutionPolicy Bypass -File `"$($Script:ScriptPath)`""
            $sc.WorkingDirectory = $Script:ScriptDir
            $sc.IconLocation     = Resolve-ShortcutIconLocation
            $sc.Description      = 'Monster Silent / Performance Mode Toggle'
            $sc.Save()

            # Enable "Run as Administrator" flag (SLDF_RUNAS_USER = 0x20)
            $bytes = [System.IO.File]::ReadAllBytes($targetLnk)
            $bytes[0x15] = $bytes[0x15] -bor 0x20
            [System.IO.File]::WriteAllBytes($targetLnk, $bytes)

            try {
                Initialize-ShellNotifyType
                [MonsterSilent.ShellHelper.NativeMethods]::SHChangeNotify(0x00000002, 0x3005, $targetLnk, $null)
            } catch { }

            Write-Step 'OK' "Desktop shortcut created: $targetLnk"
        } catch {
            Write-Step 'ERROR' "Failed to create Desktop shortcut: $($_.Exception.Message)"
        } finally {
            if ($null -ne $wsh) {
                try { [void][System.Runtime.InteropServices.Marshal]::ReleaseComObject($wsh) } catch { }
            }
        }
    }

    Write-Host ''
    Write-Host 'Setup complete!' -ForegroundColor Green
    Write-Host 'Double-click the Desktop shortcut anytime to toggle between Silent and Performance.' -ForegroundColor Cyan
    Write-Host 'Note: Keep this folder in place so the shortcut can find its script and icon.' -ForegroundColor DarkGray
    Write-Host ''
    if (-not $NoPause) {
        [void](Read-Host 'Press Enter to close')
    }
}

function Invoke-UninstallRoutine {
    try { $Host.UI.RawUI.WindowTitle = 'Monster Silent Mode - Uninstall' } catch { }

    $planName = $Script:Config.CustomPlanName
    $balanced = $Script:Config.BalancedBaseGuid

    Write-Host ''
    Write-Host '======================================================' -ForegroundColor Yellow
    Write-Host '  MONSTER SILENT MODE - UNINSTALL' -ForegroundColor Yellow
    Write-Host '======================================================' -ForegroundColor Yellow
    Write-Host ''

    # 1. Restore Performance mode first if in Silent mode (check state.json AND live state)
    $saved      = Read-SavedState
    $gpus       = Get-LaptopGpuAdapters
    $ccInfo     = Get-ControlCenterInfo
    $ccState    = Get-ControlCenterPage1State -CcInfo $ccInfo
    $activePlan = Get-ActivePowerPlanGuid
    $customGuid = Find-PowerPlanGuidByName -PlanName $planName

    $isSilent = (
        ((Get-ObjProp $saved 'Mode' '') -eq 'SILENT') -or
        ($null -ne $ccState -and $ccState.PowerMode -in @($Script:Config.CcModeQuiet, $Script:Config.CcModeQuietPlus)) -or
        ($null -ne $gpus.Dgpu -and $gpus.Dgpu.Status -in @('Disconnected', 'Disabled')) -or
        ($customGuid -and $activePlan -eq $customGuid)
    )
    if ($isSilent) {
        Write-Host '[INFO] System appears to be in Silent mode; restoring Performance mode first...' -ForegroundColor Cyan
        Enable-PerformanceMode
    }

    # 2. Delete all dedicated 'Monster Silent Battery' power plans (switch to Balanced first only if active)
    $listRes = Invoke-NativeCommand -FilePath 'powercfg.exe' -Arguments @('/list')
    $escaped = [regex]::Escape($planName)
    $planMatches = [regex]::Matches($listRes.Text, "([0-9a-fA-F]{8}-(?:[0-9a-fA-F]{4}-){3}[0-9a-fA-F]{12})\s+\($escaped\)")
    if ($planMatches.Count -gt 0) {
        $activeRes = Invoke-NativeCommand -FilePath 'powercfg.exe' -Arguments @('/getactivescheme')
        foreach ($m in $planMatches) {
            $planGuid = $m.Groups[1].Value.ToLowerInvariant()
            if ($planGuid -eq $balanced) { continue }
            if ($activeRes.Text -match [regex]::Escape($planGuid)) {
                [void](Invoke-NativeCommand -FilePath 'powercfg.exe' -Arguments @('/setactive', $balanced))
            }
            $delRes = Invoke-NativeCommand -FilePath 'powercfg.exe' -Arguments @('/delete', $planGuid)
            if ($delRes.ExitCode -eq 0) {
                Write-Step 'OK' "Removed dedicated power plan '$planName' ($planGuid)."
            } else {
                Write-Step 'WARN' "Could not remove power plan '$planName' ($planGuid)."
            }
        }
    } else {
        Write-Step 'SKIP' "Power plan '$planName' does not exist."
    }

    # 3. Remove Desktop shortcuts belonging to this tool and notify Explorer
    $desktop = [Environment]::GetFolderPath('Desktop')
    if ($desktop -and (Test-Path -LiteralPath $desktop)) {
        $wsh = $null
        try {
            $wsh = New-Object -ComObject WScript.Shell
            $removedCount = 0
            foreach ($f in @(Get-ChildItem -LiteralPath $desktop -Filter '*.lnk' -File -ErrorAction SilentlyContinue)) {
                if (Test-IsOurShortcut -ShortcutPath $f.FullName -WshShell $wsh) {
                    try {
                        Remove-Item -LiteralPath $f.FullName -Force -ErrorAction Stop
                        try {
                            Initialize-ShellNotifyType
                            [MonsterSilent.ShellHelper.NativeMethods]::SHChangeNotify(0x00000004, 0x3005, $f.FullName, $null)
                        } catch { }
                        Write-Step 'OK' "Removed Desktop shortcut: $($f.Name)"
                        $removedCount++
                    } catch {
                        Write-Step 'WARN' "Could not remove Desktop shortcut: $($f.Name)"
                    }
                }
            }
            if ($removedCount -eq 0) {
                Write-Step 'SKIP' 'No matching Desktop shortcut found.'
            }
        } finally {
            if ($null -ne $wsh) {
                try { [void][System.Runtime.InteropServices.Marshal]::ReleaseComObject($wsh) } catch { }
            }
        }
    }

    # 4. Clean up local state and log files
    foreach ($fn in @('state.json', 'history.log')) {
        $fp = Join-Path $Script:ScriptDir $fn
        if (Test-Path -LiteralPath $fp) {
            Remove-Item -LiteralPath $fp -Force -ErrorAction SilentlyContinue
            Write-Host "[OK]    Removed $fn." -ForegroundColor Green
        }
    }

    Write-Host ''
    Write-Host 'Uninstall complete! You can now safely delete this folder.' -ForegroundColor Green
    Write-Host ''
    if (-not $NoPause) {
        [void](Read-Host 'Press Enter to close')
    }
}

# ==============================================================================
#  MAIN ENTRY POINT
# ==============================================================================
if ($Status) {
    Show-CurrentStatus
    exit 0
}

if (-not $DryRun -and -not (Test-IsAdmin)) {
    Invoke-SelfElevate
}

if ($EnsurePlanOnly) {
    $created = Ensure-OptimizedBatteryPowerPlan -ForceReset:$ResetPlan
    if ($null -eq $created) { exit 1 }
    exit 0
}

$mutexCreated = $false
$mutex = $null
try {
    $mutex = New-Object System.Threading.Mutex($true, 'Local\MonsterSilentMode_Mutex', [ref]$mutexCreated)
    if (-not $mutexCreated) {
        Write-Host '[WARN] This tool is already running. Please wait for the previous run to finish.' -ForegroundColor Yellow
        if (-not $NoPause) { Start-Sleep -Seconds 3 }
        exit 0
    }

    if ($Install) {
        Invoke-InstallRoutine
        exit 0
    }
    if ($Uninstall) {
        Invoke-UninstallRoutine
        exit 0
    }

    $modeToApply = $TargetMode
    if ($modeToApply -eq 'Toggle') {
        $gpus    = Get-LaptopGpuAdapters
        $ccInfo  = Get-ControlCenterInfo
        $ccState = Get-ControlCenterPage1State -CcInfo $ccInfo
        $saved   = Read-SavedState

        $isGpuOff       = ($null -ne $gpus.Dgpu -and $gpus.Dgpu.Status -in @('Disconnected', 'Disabled'))
        $isCcQuiet      = ($null -ne $ccState -and $ccState.PowerMode -in @($Script:Config.CcModeQuietPlus, $Script:Config.CcModeQuiet))
        $isSavedSilent  = ((Get-ObjProp $saved 'Mode' '') -eq 'SILENT')

        if ($isSavedSilent -or $isGpuOff -or $isCcQuiet) {
            $modeToApply = 'Performance'
        } else {
            $modeToApply = 'Silent'
        }
    }

    if ($modeToApply -eq 'Silent') {
        Enable-SilentMode
    } else {
        Enable-PerformanceMode
    }

    if (-not $NoPause) {
        if ($Script:HasWarning -or $Script:HasError) {
            Write-Host 'Keeping this window open so you can review the warnings/errors above.' -ForegroundColor Yellow
            [void](Read-Host 'Press Enter to close')
        } else {
            Write-Host 'This window will close automatically in 5 seconds...' -ForegroundColor DarkGray
            Start-Sleep -Seconds 5
        }
    }
}
catch {
    Write-Host ''
    Write-Host "[UNEXPECTED ERROR] $($_.Exception.Message)" -ForegroundColor Red
    Write-Log "[UNEXPECTED ERROR] $($_.Exception.Message)"
    if (-not $NoPause) {
        [void](Read-Host 'Press Enter to close')
    }
    exit 1
}
finally {
    if ($null -ne $mutex) {
        if ($mutexCreated) {
            try { $mutex.ReleaseMutex() } catch { }
        }
        $mutex.Dispose()
    }
}
