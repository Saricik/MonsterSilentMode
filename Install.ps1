#Requires -Version 5.1
<#
.SYNOPSIS
    Monster Silent Mode Installer
.DESCRIPTION
    1. Creates/updates the dedicated "Monster Silent Battery" power plan
       without modifying Windows' built-in Balanced plan.
    2. Prints detected GPU, Control Center tier, and display refresh rates.
    3. Adds the Desktop shortcut ("Performance" or "Silent") with the custom icon.
#>
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

try { $Host.UI.RawUI.WindowTitle = 'Monster Silent Mode - Setup' } catch { }

function Test-IsAdmin {
    try {
        $id = [Security.Principal.WindowsIdentity]::GetCurrent()
        $pr = New-Object Security.Principal.WindowsPrincipal($id)
        return $pr.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    } catch {
        return $false
    }
}

if (-not (Test-IsAdmin)) {
    try {
        Start-Process -FilePath 'powershell.exe' -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$PSCommandPath`"") -Verb RunAs -ErrorAction Stop | Out-Null
        exit 0
    } catch {
        Write-Host '[CANCELLED] Administrator permission is required for setup.' -ForegroundColor Yellow
        Start-Sleep -Seconds 3
        exit 1
    }
}

$scriptDir  = Split-Path -Parent $PSCommandPath
$mainScript = Join-Path $scriptDir 'MonsterSilentMode.ps1'
$customIcon = Join-Path $scriptDir 'assets\icon.ico'
$iconLoc    = if (Test-Path -LiteralPath $customIcon) { "$customIcon,0" } else { 'C:\Windows\System32\powercpl.dll,0' }

if (-not (Test-Path -LiteralPath $mainScript)) {
    Write-Host '[ERROR] MonsterSilentMode.ps1 not found. Extract the entire ZIP archive before running Install.bat.' -ForegroundColor Red
    [void](Read-Host 'Press Enter to close')
    exit 1
}

Write-Host ''
Write-Host '======================================================' -ForegroundColor Cyan
Write-Host '  MONSTER SILENT MODE - SETUP' -ForegroundColor Cyan
Write-Host '======================================================' -ForegroundColor Cyan
Write-Host ''

# 1. Create / update the dedicated power plan (Balanced is never modified)
& $mainScript -EnsurePlanOnly -NoPause
if ($LASTEXITCODE -ne 0) {
    Write-Host '[WARN] There was an issue creating the dedicated power plan.' -ForegroundColor Yellow
}

# 2. Show detected system status
$statusText = (& $mainScript -Status | Out-String)
Write-Host $statusText

# 3. Pick initial shortcut name based on live state
$initialLabel = 'Performance'
if ($statusText -match 'Control Center Mode\s*:\s*Quiet') {
    $initialLabel = 'Silent'
} elseif ($statusText -match 'Discrete GPU \(dGPU\)\s*:.*\[(Disconnected|Disabled)\]') {
    $initialLabel = 'Silent'
}

# 4. Create Desktop shortcut with Run-As-Admin flag and custom logo icon
$desktop   = [Environment]::GetFolderPath('Desktop')
$targetLnk = Join-Path $desktop "$initialLabel.lnk"
$wsh = $null
try {
    $wsh = New-Object -ComObject WScript.Shell

    # Remove any older shortcut pointing to this script
    foreach ($f in @(Get-ChildItem -LiteralPath $desktop -Filter '*.lnk' -File -ErrorAction SilentlyContinue)) {
        try {
            $oldSc = $wsh.CreateShortcut($f.FullName)
            if ($oldSc.Arguments -and $oldSc.Arguments.IndexOf('MonsterSilentMode.ps1', [System.StringComparison]::OrdinalIgnoreCase) -ge 0) {
                if (-not [string]::Equals($f.FullName, $targetLnk, [System.StringComparison]::OrdinalIgnoreCase)) {
                    Remove-Item -LiteralPath $f.FullName -Force -ErrorAction SilentlyContinue
                }
            }
        } catch { }
    }

    if (Test-Path -LiteralPath $targetLnk) {
        $checkSc = $wsh.CreateShortcut($targetLnk)
        if (-not ($checkSc.Arguments -and $checkSc.Arguments.IndexOf('MonsterSilentMode.ps1', [System.StringComparison]::OrdinalIgnoreCase) -ge 0)) {
            $targetLnk = Join-Path $desktop "Monster $initialLabel.lnk"
        }
    }

    $sc = $wsh.CreateShortcut($targetLnk)
    $sc.TargetPath       = 'C:\Windows\System32\WindowsPowerShell\v1.0\powershell.exe'
    $sc.Arguments        = "-NoProfile -ExecutionPolicy Bypass -File `"$mainScript`""
    $sc.WorkingDirectory = $scriptDir
    $sc.IconLocation     = $iconLoc
    $sc.Description      = 'Monster Silent / Performance Mode Toggle'
    $sc.Save()

    # Enable "Run as Administrator" flag (SLDF_RUNAS_USER = 0x20)
    $bytes = [System.IO.File]::ReadAllBytes($targetLnk)
    $bytes[0x15] = $bytes[0x15] -bor 0x20
    [System.IO.File]::WriteAllBytes($targetLnk, $bytes)

    try {
        Add-Type -Namespace 'MonsterSilentSetup.Shell' -Name 'N' -MemberDefinition @'
[System.Runtime.InteropServices.DllImport("shell32.dll", CharSet = System.Runtime.InteropServices.CharSet.Unicode)]
public static extern void SHChangeNotify(int wEventId, uint uFlags, string dwItem1, string dwItem2);
'@ -ErrorAction Stop | Out-Null
        [MonsterSilentSetup.Shell.N]::SHChangeNotify(0x00000002, 0x2005, $targetLnk, $null)
    } catch { }

    Write-Host "[OK]    Desktop shortcut created: $targetLnk" -ForegroundColor Green
} catch {
    Write-Host "[ERROR] Failed to create Desktop shortcut: $($_.Exception.Message)" -ForegroundColor Red
} finally {
    if ($null -ne $wsh) {
        try { [void][System.Runtime.InteropServices.Marshal]::ReleaseComObject($wsh) } catch { }
    }
}

Write-Host ''
Write-Host 'Setup complete!' -ForegroundColor Green
Write-Host 'Double-click the Desktop shortcut anytime to toggle between Silent and Performance.' -ForegroundColor Cyan
Write-Host 'Note: Keep this folder in place so the shortcut can find its scripts and icon.' -ForegroundColor DarkGray
Write-Host ''
[void](Read-Host 'Press Enter to close')
