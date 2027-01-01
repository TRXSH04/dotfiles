<#
.SYNOPSIS
    Registers or removes a quiet scheduled task that checks dotfiles drift.
.DESCRIPTION
    Creates Scheduled Task 'TRXSH04-Dotfiles-DriftCheck' to run
    `install.ps1 -Diff -Toast` weekly or at logon.
    Pure ASCII, no BOM. Compatible with Windows PowerShell 5.1 and PowerShell 7+.
#>

[CmdletBinding()]
param(
    [switch]$Unregister,
    [ValidateSet('Weekly', 'AtLogon')][string]$Schedule = 'Weekly'
)

$ErrorActionPreference = 'Stop'
$TaskName = 'TRXSH04-Dotfiles-DriftCheck'
$RepoRoot = Split-Path -Path $PSScriptRoot -Parent
$InstallerPath = Join-Path $RepoRoot 'install.ps1'

if ($Unregister) {
    $existing = Get-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue
    if ($null -eq $existing) {
        Write-Host "Scheduled task '$TaskName' is not registered." -ForegroundColor DarkGray
        exit 0
    }
    Unregister-ScheduledTask -TaskName $TaskName -Confirm:$false
    Write-Host "Removed scheduled task '$TaskName'." -ForegroundColor Green
    exit 0
}

if (-not (Test-Path -LiteralPath $InstallerPath)) {
    throw "Installer not found at $InstallerPath"
}

$argStr = "-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$InstallerPath`" -Diff -Toast"
$action = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument $argStr -WorkingDirectory $RepoRoot
$trigger = if ($Schedule -eq 'AtLogon') {
    New-ScheduledTaskTrigger -AtLogOn
} else {
    New-ScheduledTaskTrigger -Weekly -DaysOfWeek Sunday -At 18:00
}
$settings = New-ScheduledTaskSettingsSet -StartWhenAvailable -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries

Register-ScheduledTask -TaskName $TaskName -Action $action -Trigger $trigger -Settings $settings -Description 'Checks live configs against dotfiles repo and shows a quiet toast on drift.' -Force | Out-Null
Write-Host "Registered scheduled task '$TaskName' ($Schedule)." -ForegroundColor Green
