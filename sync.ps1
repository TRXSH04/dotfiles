<#
.SYNOPSIS
    Exports local desktop configs and commits/pushes only if changes exist.
.DESCRIPTION
    Runs export.ps1, checks `git status --porcelain`, and if anything changed,
    stages, commits, and pushes to origin. Logs activity to sync.log (gitignored)
    and keeps only the last 100 log lines.
    Compatible with Windows PowerShell 5.1 and PowerShell 7+.
.PARAMETER Message
    Optional custom commit message.
#>

[CmdletBinding()]
param(
    [string]$Message
)

$ErrorActionPreference = 'Stop'

$RepoRoot = $PSScriptRoot
if ([string]::IsNullOrWhiteSpace($RepoRoot)) {
    $RepoRoot = (Get-Location).Path
}
$LogPath = Join-Path $RepoRoot 'sync.log'
$Utf8NoBom = New-Object System.Text.UTF8Encoding($false)

function Write-SyncLog {
    param([Parameter(Mandatory = $true)][string]$Text)

    $ts = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
    $entry = "[$ts] $Text"

    $lines = New-Object System.Collections.Generic.List[string]
    if (Test-Path -LiteralPath $LogPath) {
        $existing = [System.IO.File]::ReadAllLines($LogPath, [System.Text.Encoding]::UTF8)
        foreach ($l in $existing) {
            [void]$lines.Add($l)
        }
    }
    [void]$lines.Add($entry)

    if ($lines.Count -gt 100) {
        $start = $lines.Count - 100
        $trimmed = $lines.GetRange($start, 100)
    } else {
        $trimmed = $lines
    }

    [System.IO.File]::WriteAllLines($LogPath, $trimmed.ToArray(), $Utf8NoBom)
}

try {
    $exportScript = Join-Path $RepoRoot 'export.ps1'
    if (-not (Test-Path -LiteralPath $exportScript)) {
        throw "export.ps1 not found at $exportScript"
    }

    & $exportScript

    $status = @(git -C $RepoRoot status --porcelain 2>&1)
    if ($LASTEXITCODE -ne 0) {
        throw "git status failed (exit $LASTEXITCODE): $($status -join ' ')"
    }

    $changes = @($status | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) })
    if ($changes.Count -eq 0) {
        Write-SyncLog 'No config changes detected.'
        Write-Host 'No config changes detected.' -ForegroundColor DarkGray
        exit 0
    }

    $addOut = git -C $RepoRoot add -A 2>&1
    if ($LASTEXITCODE -ne 0) {
        throw "git add failed (exit $LASTEXITCODE): $($addOut -join ' ')"
    }

    $staged = @(git -C $RepoRoot status --porcelain 2>&1 | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) })
    $fileCount = $staged.Count

    $commitMsg = if ([string]::IsNullOrWhiteSpace($Message)) {
        "Auto-sync dotfiles ($(Get-Date -Format 'yyyy-MM-dd'))"
    } else {
        $Message
    }

    $commitOut = git -C $RepoRoot commit -m $commitMsg 2>&1
    if ($LASTEXITCODE -ne 0) {
        throw "git commit failed (exit $LASTEXITCODE): $($commitOut -join ' ')"
    }

    $pushOut = git -C $RepoRoot push 2>&1
    if ($LASTEXITCODE -ne 0) {
        throw "git push failed (exit $LASTEXITCODE): $($pushOut -join ' ')"
    }

    $shortSha = (git -C $RepoRoot rev-parse --short HEAD 2>&1).Trim()
    $logMsg = "Synced $fileCount file(s) -> commit $shortSha."
    Write-SyncLog $logMsg
    Write-Host $logMsg -ForegroundColor Green
    exit 0
} catch {
    $errMsg = "ERROR: $($_.Exception.Message)"
    Write-SyncLog $errMsg
    Write-Error $errMsg
    exit 1
}
