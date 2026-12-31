<#
.SYNOPSIS
    Exports local desktop configs and commits/pushes only if changes exist.
.DESCRIPTION
    Runs export.ps1, checks `git status --porcelain -uall`, runs a privacy leak
    guard (including optional gitignored .privacy-terms), and if anything changed,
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

$commonLib = Join-Path $RepoRoot 'scripts\lib\common.ps1'
if (Test-Path -LiteralPath $commonLib) {
    . $commonLib
}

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

function Invoke-Git {
    param([Parameter(Mandatory = $true)][string[]]$GitArgs)
    $prev = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        $output = @(& git -C $RepoRoot @GitArgs 2>&1 | ForEach-Object { [string]$_ })
        $code = $LASTEXITCODE
    } finally {
        $ErrorActionPreference = $prev
    }
    return [PSCustomObject]@{ ExitCode = $code; Output = $output }
}

try {
    $exportScript = Join-Path $RepoRoot 'export.ps1'
    if (-not (Test-Path -LiteralPath $exportScript)) {
        throw "export.ps1 not found at $exportScript"
    }

    & $exportScript

    $statusRes = Invoke-Git -GitArgs @('-c', 'core.quotepath=false', 'status', '--porcelain', '-uall')
    if ($statusRes.ExitCode -ne 0) {
        throw "git status failed (exit $($statusRes.ExitCode)): $($statusRes.Output -join ' ')"
    }

    $changes = @($statusRes.Output | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
    if ($changes.Count -eq 0) {
        Write-SyncLog 'No config changes detected.'
        Write-Host 'No config changes detected.' -ForegroundColor DarkGray
        exit 0
    }

    # Pre-commit privacy leak guard on all changed/untracked non-binary files (expanded via -uall)
    $binExt = @('.png','.jpg','.jpeg','.webp','.gif','.ico','.bmp','.exe','.dll','.zip','.7z','.ttf','.otf','.woff','.woff2')
    $leakTerms = New-Object System.Collections.Generic.List[string]
    [void]$leakTerms.Add(('C:' + '\\Users'))
    [void]$leakTerms.Add(('C:' + '/Users'))
    $profileLeaf = Split-Path -Path $env:USERPROFILE.TrimEnd('\') -Leaf
    if (-not [string]::IsNullOrWhiteSpace($profileLeaf) -and $profileLeaf.Length -ge 3) {
        [void]$leakTerms.Add([regex]::Escape($profileLeaf))
    }
    if (-not [string]::IsNullOrWhiteSpace($env:USERNAME) -and $env:USERNAME.Length -ge 3) {
        [void]$leakTerms.Add([regex]::Escape($env:USERNAME))
    }

    $privacyTermsPath = Join-Path $RepoRoot '.privacy-terms'
    if (Test-Path -LiteralPath $privacyTermsPath) {
        $customTerms = [System.IO.File]::ReadAllLines($privacyTermsPath, [System.Text.Encoding]::UTF8)
        foreach ($rawTerm in $customTerms) {
            $t = $rawTerm.Trim()
            if ([string]::IsNullOrWhiteSpace($t) -or $t.StartsWith('#')) { continue }
            $escaped = [regex]::Escape($t)
            if (-not $leakTerms.Contains($escaped)) {
                [void]$leakTerms.Add($escaped)
            }
        }
    }

    $leakPattern = ($leakTerms.ToArray() -join '|')
    $leaks = New-Object System.Collections.Generic.List[string]
    foreach ($line in $changes) {
        if ($line.Length -lt 4) { continue }
        $relPart = $line.Substring(3).Trim()
        if ($relPart -match ' -> (.+)$') { $relPart = $Matches[1].Trim() }
        $relPart = $relPart.Trim('"')
        $relNorm = $relPart.Replace('\', '/')
        if ($relNorm -eq '.github/workflows/verify.yml' -or $relNorm -eq 'sync.ps1' -or $relNorm -eq '.privacy-terms') { continue }
        $fullPath = Join-Path $RepoRoot ($relPart.Replace('/', '\'))
        if (-not (Test-Path -LiteralPath $fullPath -PathType Leaf)) { continue }
        $ext = [System.IO.Path]::GetExtension($fullPath).ToLowerInvariant()
        if ($binExt -contains $ext) { continue }
        $hits = Select-String -LiteralPath $fullPath -Pattern $leakPattern -CaseSensitive:$false -ErrorAction SilentlyContinue
        foreach ($h in $hits) {
            [void]$leaks.Add("${relNorm}:$($h.LineNumber): $($h.Line.Trim())")
        }
    }
    if ($leaks.Count -gt 0) {
        Write-Host "Privacy guard blocked commit ($($leaks.Count) match(es)):" -ForegroundColor Red
        foreach ($lk in $leaks) {
            Write-Host "  $lk" -ForegroundColor Yellow
        }
        throw "Privacy guard aborted sync before committing ($($leaks.Count) potential leak(s))."
    }

    $addRes = Invoke-Git -GitArgs @('add', '-A')
    if ($addRes.ExitCode -ne 0) {
        throw "git add failed (exit $($addRes.ExitCode)): $($addRes.Output -join ' ')"
    }

    $stagedRes = Invoke-Git -GitArgs @('status', '--porcelain')
    $staged = @($stagedRes.Output | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
    $fileCount = $staged.Count

    $commitMsg = if ([string]::IsNullOrWhiteSpace($Message)) {
        "Auto-sync dotfiles ($(Get-Date -Format 'yyyy-MM-dd'))"
    } else {
        $Message
    }

    $commitRes = Invoke-Git -GitArgs @('commit', '-m', $commitMsg)
    if ($commitRes.ExitCode -ne 0) {
        throw "git commit failed (exit $($commitRes.ExitCode)): $($commitRes.Output -join ' ')"
    }

    $pushRes = Invoke-Git -GitArgs @('push')
    if ($pushRes.ExitCode -ne 0) {
        throw "git push failed (exit $($pushRes.ExitCode)): $($pushRes.Output -join ' ')"
    }

    $revRes = Invoke-Git -GitArgs @('rev-parse', '--short', 'HEAD')
    $shortSha = ($revRes.Output -join '').Trim()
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
