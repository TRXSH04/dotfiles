<#
.SYNOPSIS
    Interactive installer for TRXSH04 Windows dotfiles.
.DESCRIPTION
    Supports both local execution (.\install.ps1) and remote one-liner execution:
      irm https://raw.githubusercontent.com/TRXSH04/dotfiles/main/install.ps1 | iex

    Thin pure-ASCII bootstrapper that loads modular helpers from scripts/lib/.
    Compatible with Windows PowerShell 5.1 and PowerShell 7+.
.PARAMETER All
    Non-interactive mode: select all 17 components (and install apps unless -SkipApps is set).
.PARAMETER Only
    Non-interactive mode: install only the specified components.
.PARAMETER InstallApps
    Enable installing missing apps and fonts.
.PARAMETER SkipApps
    Skip installing missing apps and fonts.
.PARAMETER NoBackup
    Do not back up existing configuration files before overwriting.
.PARAMETER Check
    Run a fast local health check (dot-doctor) without modifying files or downloading the full repo.
.PARAMETER Rollback
    Restore a previous backup from ~/.dotfiles-backup (no full repo download required).
.PARAMETER BackupId
    Optional backup timestamp folder name (or 'latest') to use with -Rollback.
#>

[CmdletBinding()]
param(
    [switch]$All,
    [string[]]$Only,
    [switch]$InstallApps,
    [switch]$SkipApps,
    [switch]$NoBackup,
    [switch]$Check,
    [switch]$Diff,
    [switch]$Toast,
    [switch]$Rollback,
    [string]$BackupId = ''
)

$ErrorActionPreference = 'Stop'

$RepoZipUrl = 'https://github.com/TRXSH04/dotfiles/archive/refs/heads/main.zip'
$RawBaseUrl = 'https://raw.githubusercontent.com/TRXSH04/dotfiles/main'
$Utf8NoBom = New-Object System.Text.UTF8Encoding($false)
$UserProfile = $env:USERPROFILE.TrimEnd('\')
$UserProfileSlash = $UserProfile -replace '\\', '/'
$AppData = $env:APPDATA.TrimEnd('\')
$LocalAppData = $env:LOCALAPPDATA.TrimEnd('\')
$Timestamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$BackupRoot = Join-Path $UserProfile ".dotfiles-backup\$Timestamp"
$script:SkipAnimations = $false

$TempDir = $null
$TempZip = $null
$RepoRoot = $null
$LibDir = $null

try {
    $hasLocalLib = (-not [string]::IsNullOrWhiteSpace($PSScriptRoot)) -and
                   (Test-Path -LiteralPath (Join-Path $PSScriptRoot 'scripts\lib\common.ps1'))

    if ($hasLocalLib) {
        $RepoRoot = $PSScriptRoot
        $LibDir = Join-Path $RepoRoot 'scripts\lib'
    } elseif ($Check -or $Diff -or $Rollback) {
        # Fast remote path: download only the required helper modules
        $guid = [guid]::NewGuid().ToString('N')
        $TempDir = Join-Path $env:TEMP "trxsh04-lib-$guid"
        $LibDir = Join-Path $TempDir 'scripts\lib'
        New-Item -ItemType Directory -Path $LibDir -Force | Out-Null

        $neededMods = if ($Check) {
            @('common.ps1', 'registry.ps1', 'doctor.ps1')
        } elseif ($Diff) {
            @('common.ps1', 'diff.ps1')
        } else {
            @('common.ps1', 'rollback.ps1')
        }
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
        foreach ($modFile in $neededMods) {
            $dstMod = Join-Path $LibDir $modFile
            Invoke-WebRequest -Uri "$RawBaseUrl/scripts/lib/$modFile" -OutFile $dstMod -UseBasicParsing -ErrorAction Stop
        }
        $RepoRoot = $TempDir
    } else {
        # Full remote install (irm | iex)
        $guid = [guid]::NewGuid().ToString('N')
        $TempZip = Join-Path $env:TEMP "trxsh04-dotfiles-$guid.zip"
        $TempDir = Join-Path $env:TEMP "trxsh04-dotfiles-$guid"

        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
        Write-Host "Downloading dotfiles archive..." -ForegroundColor Cyan
        $wc = New-Object System.Net.WebClient
        try {
            $dlTask = $wc.DownloadFileTaskAsync([Uri]$RepoZipUrl, $TempZip)
            $canStatus = $false
            try { $canStatus = -not [Console]::IsOutputRedirected } catch { $canStatus = $false }
            while (-not $dlTask.IsCompleted) {
                if ($canStatus -and (Test-Path -LiteralPath $TempZip)) {
                    try {
                        $mb = [Math]::Round((Get-Item -LiteralPath $TempZip -ErrorAction Stop).Length / 1MB, 1)
                        Write-Host "`r  Downloading... $mb MB   " -NoNewline -ForegroundColor DarkCyan
                    } catch { }
                }
                Start-Sleep -Milliseconds 120
            }
            if ($dlTask.IsFaulted) {
                throw $dlTask.Exception.InnerException
            }
            if ($canStatus) {
                Write-Host "`r  Downloaded archive.        " -ForegroundColor Green
            }
        } finally {
            $wc.Dispose()
        }

        Write-Host "Extracting archive..." -ForegroundColor Cyan
        Expand-Archive -LiteralPath $TempZip -DestinationPath $TempDir -Force
        $extracted = Get-ChildItem -LiteralPath $TempDir -Directory | Select-Object -First 1
        if ($null -eq $extracted) {
            throw "Downloaded archive did not contain a repository folder."
        }
        $RepoRoot = $extracted.FullName
        $LibDir = Join-Path $RepoRoot 'scripts\lib'
        Write-Host "Extracted repository to temporary folder: $RepoRoot" -ForegroundColor DarkGray
    }

    if ($Check) {
        . (Join-Path $LibDir 'common.ps1')
        . (Join-Path $LibDir 'registry.ps1')
        . (Join-Path $LibDir 'doctor.ps1')
        Invoke-DotfilesDoctor -RepoRootDir $RepoRoot
        return
    }

    if ($Diff) {
        . (Join-Path $LibDir 'common.ps1')
        . (Join-Path $LibDir 'diff.ps1')
        [void](Invoke-DotfilesDiff -RepoRoot $RepoRoot -Toast:$Toast)
        return
    }

    if ($Rollback) {
        . (Join-Path $LibDir 'common.ps1')
        . (Join-Path $LibDir 'rollback.ps1')
        Invoke-DotfilesRollback -BackupId $BackupId
        return
    }

    if ($hasLocalLib) {
        Write-Host "Using local repository: $RepoRoot" -ForegroundColor Cyan
    }

    foreach ($mod in @('common.ps1', 'registry.ps1', 'tui.ps1', 'packages.ps1', 'deploy.ps1')) {
        . (Join-Path $LibDir $mod)
    }

    $menuItems = @(Get-DotfilesComponents)
    $validComponents = @(Get-ValidComponentKeys)
    foreach ($mi in $menuItems) {
        $mi.InstalledState = Test-ComponentInstalledQuick -Key $mi.Key
    }

    $doInstallApps = $true
    if ($SkipApps) {
        $doInstallApps = $false
    } elseif ($InstallApps) {
        $doInstallApps = $true
    }

    $nonInteractive = $All -or ($null -ne $Only -and $Only.Count -gt 0)
    $script:SkipAnimations = [bool]$nonInteractive

    if ($nonInteractive) {
        if ($null -ne $Only -and $Only.Count -gt 0) {
            $requested = @($Only | ForEach-Object { $_ -split ',' } | ForEach-Object { $_.Trim().ToLowerInvariant() } | Where-Object { $_ -ne '' })
            foreach ($r in $requested) {
                if ($validComponents -notcontains $r) {
                    throw "Unknown component '$r'. Valid values: $($validComponents -join ', ')"
                }
            }
            foreach ($item in $menuItems) {
                $item.Selected = ($requested -contains $item.Key)
            }
        } else {
            foreach ($item in $menuItems) {
                $item.Selected = $true
            }
        }
    } else {
        $proceed = Show-InteractiveMenu -Items $menuItems -InstallAppsFlag ([ref]$doInstallApps)
        if (-not $proceed) {
            Write-Host "Installation cancelled." -ForegroundColor Yellow
            return
        }
    }

    $selectedKeys = @($menuItems | Where-Object { $_.Selected } | ForEach-Object { $_.Key })
    if ($selectedKeys.Count -eq 0) {
        Write-Host "No components selected. Nothing to do." -ForegroundColor Yellow
        return
    }

    $summary = New-Object System.Collections.ArrayList
    $nextSteps = New-Object System.Collections.ArrayList
    $isAdmin = Test-IsAdmin

    $currentUserSid = try { [Security.Principal.WindowsIdentity]::GetCurrent().User.Value } catch { '' }
    $wantPrivStartPolicy = (-not $isAdmin) -and ($selectedKeys -contains 'ui-tweaks')
    $preStartPolicySnap = $null
    if ($wantPrivStartPolicy) {
        $polPath = 'HKCU:\Software\Policies\Microsoft\Windows\Explorer'
        $polExisted = $false
        $polOrigVal = $null
        $polOrigType = 'DWord'
        try {
            if (Test-Path -LiteralPath $polPath) {
                $polItem = Get-Item -LiteralPath $polPath -ErrorAction Stop
                if ($polItem.GetValueNames() -contains 'DisableSearchBoxSuggestions') {
                    $polExisted = $true
                    $polOrigVal = $polItem.GetValue('DisableSearchBoxSuggestions')
                    $polKind = $polItem.GetValueKind('DisableSearchBoxSuggestions')
                    if ($null -ne $polKind) { $polOrigType = $polKind.ToString() }
                }
            }
        } catch { }
        $preStartPolicySnap = [PSCustomObject]@{
            Path    = $polPath
            Name    = 'DisableSearchBoxSuggestions'
            Existed = [bool]$polExisted
            Value   = $polOrigVal
            Type    = $polOrigType
        }
        if ($polExisted -and ([string]$polOrigVal -eq '1')) {
            $wantPrivStartPolicy = $false
        }
    }

    Write-Host ""
    Write-Host "Selected components: $($selectedKeys -join ', ')" -ForegroundColor Cyan
    Write-Host "Install missing apps/fonts: $doInstallApps" -ForegroundColor Cyan
    if (-not $NoBackup) {
        Write-Host "Backups (for overwritten files): $BackupRoot" -ForegroundColor DarkGray
    }
    Write-Host ""
    Show-PacmanSweep -Label 'Preparing setup' -Steps 12 -DelayMs 25 -FinishLine
    Write-Host ""

    if ($doInstallApps) {
        Invoke-DotfilesAppInstalls -SelectedKeys $selectedKeys -NonInteractive $nonInteractive -AllFlag ([bool]$All) -Summary $summary
    }

    Invoke-DotfilesDeploy `
        -RepoRoot $RepoRoot `
        -SelectedKeys $selectedKeys `
        -DoInstallApps $doInstallApps `
        -NonInteractive $nonInteractive `
        -IsAdmin $isAdmin `
        -WantPrivStartPolicy $wantPrivStartPolicy `
        -CurrentUserSid $currentUserSid `
        -PreStartPolicySnap $preStartPolicySnap `
        -Summary $summary `
        -NextSteps $nextSteps

    if (($selectedKeys -contains 'glazewm') -and $doInstallApps) {
        $gtCmd = Get-Command glazetiler.exe -ErrorAction SilentlyContinue | Select-Object -First 1
        $gtCargo = Join-Path $UserProfile '.cargo\bin\glazetiler.exe'
        if (($null -eq $gtCmd) -and -not (Test-Path -LiteralPath $gtCargo)) {
            Add-NextStep -List $nextSteps -Title 'Finish installing GlazeTiler' -Detail 'Restart your terminal so Cargo is on PATH, then run (if linking fails, install MSVC C++ Build Tools):' -Command 'cargo install --git https://github.com/Dutch-Raptor/glazetiler.git'
        }
    }

    $cliToolInstalled = @($summary | Where-Object {
        $_ -match '^\[OK\] Installed (PowerShell 7|Oh My Posh|eza|fzf|PSFzf|Fastfetch|btop4win|GlazeTiler|JetBrainsMono Nerd Font)'
    }).Count -gt 0
    if ($cliToolInstalled) {
        Add-NextStep -List $nextSteps -Title 'Restart your terminal' -Detail 'Opens a fresh shell with updated PATH, fonts, and prompt.'
    }

    $skipCount = @($summary | Where-Object { $_.StartsWith('[SKIP]') }).Count
    Write-Host ""
    Write-Host "========================================" -ForegroundColor Cyan
    Write-Host "            INSTALL SUMMARY             " -ForegroundColor Cyan
    Write-Host "========================================" -ForegroundColor Cyan
    foreach ($line in $summary) {
        if ($line.StartsWith('[SKIP]')) { continue }
        if ($line.StartsWith('[OK]')) {
            Write-Host "  $line" -ForegroundColor Green
        } elseif ($line.StartsWith('[WARN]')) {
            Write-Host "  $line" -ForegroundColor Yellow
        } elseif ($line.StartsWith('[INFO]')) {
            Write-Host "  $line" -ForegroundColor Cyan
        } else {
            Write-Host "  $line" -ForegroundColor DarkGray
        }
    }
    if ($skipCount -gt 0) {
        Write-Host "  [SKIP] $skipCount item(s) already installed." -ForegroundColor DarkGray
    }

    Write-Host ""
    Write-Host "========================================" -ForegroundColor Cyan
    Write-Host "       WHAT YOU NEED TO DO NEXT         " -ForegroundColor Cyan
    Write-Host "========================================" -ForegroundColor Cyan
    if ($nextSteps.Count -eq 0) {
        Write-Host "  All done! Everything is configured and ready to use." -ForegroundColor Green
    } else {
        $reqSteps = @($nextSteps | Where-Object { -not $_.Optional })
        $optSteps = @($nextSteps | Where-Object { $_.Optional })
        $stepNum = 1
        foreach ($st in $reqSteps) {
            Write-Host ("  {0}. {1}" -f $stepNum, $st.Title) -ForegroundColor Yellow
            Write-Host ("     {0}" -f $st.Detail) -ForegroundColor White
            if (-not [string]::IsNullOrWhiteSpace($st.Command)) {
                Write-Host ("     -> {0}" -f $st.Command) -ForegroundColor Cyan
            }
            $stepNum++
        }
        foreach ($st in $optSteps) {
            Write-Host ("  {0}. [Optional] {1}" -f $stepNum, $st.Title) -ForegroundColor Cyan
            Write-Host ("     {0}" -f $st.Detail) -ForegroundColor Gray
            if (-not [string]::IsNullOrWhiteSpace($st.Command)) {
                Write-Host ("     -> {0}" -f $st.Command) -ForegroundColor Cyan
            }
            $stepNum++
        }
    }

    Write-Host ""
    if (-not $NoBackup -and (Test-Path -LiteralPath $BackupRoot)) {
        Write-Host "Backups saved to: $BackupRoot (undo anytime with 'restore-dots')" -ForegroundColor DarkGray
    }
    Write-Host "Run 'dot-doctor' anytime to verify your setup." -ForegroundColor DarkGray
    Write-Host "Docs & troubleshooting: https://github.com/TRXSH04/dotfiles" -ForegroundColor DarkGray
    Write-Host ""
} finally {
    if (-not [string]::IsNullOrWhiteSpace($TempZip) -and (Test-Path -LiteralPath $TempZip)) {
        Remove-Item -LiteralPath $TempZip -Force -ErrorAction SilentlyContinue
    }
    if (-not [string]::IsNullOrWhiteSpace($TempDir) -and (Test-Path -LiteralPath $TempDir)) {
        Remove-Item -LiteralPath $TempDir -Recurse -Force -ErrorAction SilentlyContinue
    }
}
