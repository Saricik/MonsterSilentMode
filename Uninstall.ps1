#Requires -Version 5.1
<#
.SYNOPSIS
    Monster Silent Mode Uninstaller
.DESCRIPTION
    1. If currently in Silent mode, restores Performance mode and previous settings first.
    2. Deletes the dedicated "Monster Silent Battery" power plan (never touches Balanced).
    3. Removes only Desktop shortcuts created for MonsterSilentMode.ps1.
    4. Removes state.json and history.log from this folder.
#>
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

try { $Host.UI.RawUI.WindowTitle = 'Monster Silent Mode - Uninstall' } catch { }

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
        Write-Host '[CANCELLED] Administrator permission is required to uninstall.' -ForegroundColor Yellow
        Start-Sleep -Seconds 3
        exit 1
    }
}

$scriptDir  = Split-Path -Parent $PSCommandPath
$mainScript = Join-Path $scriptDir 'MonsterSilentMode.ps1'
$planName   = 'Monster Silent Battery'
$balanced   = '381b4222-f694-41f0-9685-ff5bb260df2e'

Write-Host ''
Write-Host '======================================================' -ForegroundColor Yellow
Write-Host '  MONSTER SILENT MODE - UNINSTALL' -ForegroundColor Yellow
Write-Host '======================================================' -ForegroundColor Yellow
Write-Host ''

# 1. Restore Performance mode first if currently in Silent mode
if (Test-Path -LiteralPath $mainScript) {
    $statePath = Join-Path $scriptDir 'state.json'
    $isSilent = $false
    if (Test-Path -LiteralPath $statePath) {
        try {
            $st = Get-Content -LiteralPath $statePath -Raw -Encoding UTF8 | ConvertFrom-Json
            if ($st.PSObject.Properties['Mode'] -and $st.Mode -eq 'SILENT') { $isSilent = $true }
        } catch { }
    }
    if ($isSilent) {
        Write-Host '[INFO] System is in Silent mode; restoring Performance mode first...' -ForegroundColor Cyan
        & $mainScript -TargetMode Performance -NoPause
    }
}

# 2. Delete the dedicated 'Monster Silent Battery' power plan (switch to Balanced first if active)
$list = (& powercfg.exe /list 2>&1) | Out-String
$escaped = [regex]::Escape($planName)
if ($list -match "([0-9a-fA-F]{8}-(?:[0-9a-fA-F]{4}-){3}[0-9a-fA-F]{12})\s+\($escaped\)") {
    $planGuid = $Matches[1].ToLowerInvariant()
    if ($planGuid -ne $balanced) {
        $activeOut = (& powercfg.exe /getactivescheme 2>&1) | Out-String
        if ($activeOut -match [regex]::Escape($planGuid)) {
            & powercfg.exe /setactive $balanced 2>&1 | Out-Null
        }
        & powercfg.exe /delete $planGuid 2>&1 | Out-Null
        if ($LASTEXITCODE -eq 0) {
            Write-Host "[OK]    Removed dedicated power plan '$planName'." -ForegroundColor Green
        } else {
            Write-Host "[WARN]  Could not remove power plan '$planName'." -ForegroundColor Yellow
        }
    }
} else {
    Write-Host "[SKIP]  Power plan '$planName' does not exist." -ForegroundColor DarkGray
}

# 3. Remove Desktop shortcuts belonging to this tool
$desktop = [Environment]::GetFolderPath('Desktop')
$wsh = $null
try {
    $wsh = New-Object -ComObject WScript.Shell
    $removedCount = 0
    foreach ($f in @(Get-ChildItem -LiteralPath $desktop -Filter '*.lnk' -File -ErrorAction SilentlyContinue)) {
        try {
            $sc = $wsh.CreateShortcut($f.FullName)
            if ($sc.Arguments -and $sc.Arguments.IndexOf('MonsterSilentMode.ps1', [System.StringComparison]::OrdinalIgnoreCase) -ge 0) {
                Remove-Item -LiteralPath $f.FullName -Force -ErrorAction Stop
                Write-Host "[OK]    Removed Desktop shortcut: $($f.Name)" -ForegroundColor Green
                $removedCount++
            }
        } catch { }
    }
    if ($removedCount -eq 0) {
        Write-Host '[SKIP]  No matching Desktop shortcut found.' -ForegroundColor DarkGray
    }
} finally {
    if ($null -ne $wsh) {
        try { [void][System.Runtime.InteropServices.Marshal]::ReleaseComObject($wsh) } catch { }
    }
}

# 4. Clean up local state and log files
foreach ($fn in @('state.json', 'history.log')) {
    $fp = Join-Path $scriptDir $fn
    if (Test-Path -LiteralPath $fp) {
        Remove-Item -LiteralPath $fp -Force -ErrorAction SilentlyContinue
        Write-Host "[OK]    Removed $fn." -ForegroundColor Green
    }
}

Write-Host ''
Write-Host 'Uninstall complete! You can now safely delete this folder.' -ForegroundColor Green
Write-Host ''
[void](Read-Host 'Press Enter to close')
