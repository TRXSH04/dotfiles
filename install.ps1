<#
.SYNOPSIS
    Interactive installer for TRXSH04 Windows dotfiles.
.DESCRIPTION
    Supports both local execution (.\install.ps1) and remote one-liner execution:
      irm https://raw.githubusercontent.com/TRXSH04/dotfiles/main/install.ps1 | iex

    Installs selected apps/fonts (optional), backs up existing configs, and deploys
    GlazeWM, YASB, Everything (wired directly as Flow Launcher's Explorer search
    engine), Flow Launcher, Windhawk mod settings, Spicetify, and Wallpapers
    with automatic path templating for the current Windows user.
    Compatible with Windows PowerShell 5.1 and PowerShell 7+.
.PARAMETER All
    Non-interactive mode: select all 7 components (and install apps unless -SkipApps is set).
.PARAMETER Only
    Non-interactive mode: install only the specified components
    (glazewm, yasb, flow-launcher, everything, windhawk, spicetify, wallpapers).
.PARAMETER InstallApps
    Enable installing missing apps and fonts.
.PARAMETER SkipApps
    Skip installing missing apps and fonts.
.PARAMETER NoBackup
    Do not back up existing configuration files before overwriting.
#>

[CmdletBinding()]
param(
    [switch]$All,
    [string[]]$Only,
    [switch]$InstallApps,
    [switch]$SkipApps,
    [switch]$NoBackup
)

$ErrorActionPreference = 'Stop'

$RepoZipUrl = 'https://github.com/TRXSH04/dotfiles/archive/refs/heads/main.zip'
$Utf8NoBom = New-Object System.Text.UTF8Encoding($false)
$UserProfile = $env:USERPROFILE.TrimEnd('\')
$UserProfileSlash = $UserProfile -replace '\\', '/'
$AppData = $env:APPDATA.TrimEnd('\')
$Timestamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$BackupRoot = Join-Path $UserProfile ".dotfiles-backup\$Timestamp"
$ValidComponents = @('glazewm', 'yasb', 'flow-launcher', 'everything', 'windhawk', 'spicetify', 'wallpapers')

function Write-Utf8NoBom {
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [Parameter(Mandatory = $true)][string]$Content
    )
    $dir = Split-Path -Path $Path -Parent
    if (-not (Test-Path -LiteralPath $dir)) {
        New-Item -ItemType Directory -Path $dir -Force | Out-Null
    }
    [System.IO.File]::WriteAllText($Path, $Content, $Utf8NoBom)
}

function Read-Utf8Text {
    param([Parameter(Mandatory = $true)][string]$Path)
    return [System.IO.File]::ReadAllText($Path, [System.Text.Encoding]::UTF8)
}

function Ensure-Dir {
    param([Parameter(Mandatory = $true)][string]$Path)
    if (-not (Test-Path -LiteralPath $Path)) {
        New-Item -ItemType Directory -Path $Path -Force | Out-Null
    }
}

function Backup-Path {
    param(
        [Parameter(Mandatory = $true)][string]$TargetPath,
        [Parameter(Mandatory = $true)][string]$RelativeName
    )
    if ($NoBackup) { return }
    if (-not (Test-Path -LiteralPath $TargetPath)) { return }

    $dest = Join-Path $BackupRoot $RelativeName
    $destParent = Split-Path -Path $dest -Parent
    Ensure-Dir -Path $destParent

    if (Test-Path -LiteralPath $TargetPath -PathType Container) {
        Copy-Item -LiteralPath $TargetPath -Destination $dest -Recurse -Force
    } else {
        Copy-Item -LiteralPath $TargetPath -Destination $dest -Force
    }
}

function Detect-PythonwPath {
    $cmd = Get-Command pythonw.exe -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($null -ne $cmd -and -not [string]::IsNullOrWhiteSpace($cmd.Source)) {
        return ($cmd.Source -replace '\\', '/')
    }
    $localPy = Join-Path $env:LOCALAPPDATA 'Python\bin\pythonw.exe'
    if (Test-Path -LiteralPath $localPy) {
        return ($localPy -replace '\\', '/')
    }
    return "$UserProfileSlash/AppData/Local/Python/bin/pythonw.exe"
}

function Find-SpicetifyExe {
    $cmd = Get-Command spicetify -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($null -ne $cmd -and -not [string]::IsNullOrWhiteSpace($cmd.Source)) {
        return $cmd.Source
    }
    $fallback = Join-Path $env:LOCALAPPDATA 'spicetify\spicetify.exe'
    if (Test-Path -LiteralPath $fallback) {
        return $fallback
    }
    return $null
}

function Find-EverythingExe {
    $candidates = @(
        (Join-Path $env:ProgramFiles 'Everything\Everything.exe'),
        (Join-Path ${env:ProgramFiles(x86)} 'Everything\Everything.exe')
    )
    foreach ($p in $candidates) {
        if (-not [string]::IsNullOrWhiteSpace($p) -and (Test-Path -LiteralPath $p)) {
            return $p
        }
    }
    $cmd = Get-Command Everything.exe -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($null -ne $cmd -and -not [string]::IsNullOrWhiteSpace($cmd.Source)) {
        return $cmd.Source
    }
    return $null
}

function Test-CanAnimate {
    try {
        return (-not [Console]::IsOutputRedirected)
    } catch {
        return $false
    }
}

function Show-PacmanBar {
    param(
        [Parameter(Mandatory = $true)][string]$Label,
        [int]$Percent = 0,
        [int]$Frame = 0,
        [string]$Suffix = '',
        [switch]$Indeterminate,
        [switch]$Done
    )
    if ($Percent -lt 0) { $Percent = 0 }
    if ($Percent -gt 100) { $Percent = 100 }

    $canAnimate = Test-CanAnimate
    if (-not $canAnimate) {
        if ($Done) {
            if ([string]::IsNullOrWhiteSpace($Suffix)) {
                Write-Host "  $Label ... 100%" -ForegroundColor Green
            } else {
                Write-Host "  $Label ... $Suffix" -ForegroundColor Green
            }
        }
        return
    }

    $width = 28
    try {
        $winW = [Console]::WindowWidth
        if ($winW -gt 0 -and $winW -lt 76) {
            $width = [Math]::Max(12, $winW - 48)
        }
    } catch {
        $width = 28
    }

    $lbl = $Label
    if ($lbl.Length -gt 24) {
        $lbl = $lbl.Substring(0, 24)
    } else {
        $lbl = $lbl.PadRight(24)
    }

    $statusText = if ([string]::IsNullOrWhiteSpace($Suffix)) {
        ('{0,3}%' -f $Percent)
    } else {
        $Suffix
    }

    if ($Done -or ($Percent -ge 100 -and -not $Indeterminate)) {
        $doneTrack = '-' * $width
        Write-Host "`r  $lbl [" -NoNewline -ForegroundColor Cyan
        Write-Host $doneTrack -NoNewline -ForegroundColor Green
        Write-Host "] $statusText        " -ForegroundColor Green
        return
    }

    $pos = if ($Indeterminate) {
        $Frame % $width
    } else {
        [Math]::Min($width - 1, [Math]::Max(0, [int][Math]::Floor(($Percent / 100.0) * $width)))
    }

    $eaten = if ($pos -gt 0) { '-' * $pos } else { '' }
    $pacman = if (($Frame % 2) -eq 0) { 'C' } else { 'c' }
    $sb = New-Object System.Text.StringBuilder
    for ($col = $pos + 1; $col -lt $width; $col++) {
        if (($col % 3) -eq 0) {
            [void]$sb.Append('o')
        } else {
            [void]$sb.Append(' ')
        }
    }
    $remaining = $sb.ToString()

    Write-Host "`r  $lbl [" -NoNewline -ForegroundColor Cyan
    if ($eaten.Length -gt 0) {
        Write-Host $eaten -NoNewline -ForegroundColor DarkCyan
    }
    Write-Host $pacman -NoNewline -ForegroundColor Yellow
    if ($remaining.Length -gt 0) {
        Write-Host $remaining -NoNewline -ForegroundColor White
    }
    Write-Host "] $statusText        " -NoNewline -ForegroundColor Cyan
}

function Show-PacmanSweep {
    param(
        [Parameter(Mandatory = $true)][string]$Label,
        [int]$FromPercent = 0,
        [int]$ToPercent = 100,
        [int]$Steps = 12,
        [int]$DelayMs = 35,
        [switch]$FinishLine
    )
    if ($Steps -lt 1) { $Steps = 1 }
    if (Test-CanAnimate) {
        for ($i = 0; $i -le $Steps; $i++) {
            $pct = [int][Math]::Round($FromPercent + (($ToPercent - $FromPercent) * ($i / [double]$Steps)))
            Show-PacmanBar -Label $Label -Percent $pct -Frame $i
            if ($i -lt $Steps) {
                Start-Sleep -Milliseconds $DelayMs
            }
        }
        if ($FinishLine) {
            Show-PacmanBar -Label $Label -Percent $ToPercent -Done
        }
    } elseif ($FinishLine) {
        Write-Host "  $Label ... done" -ForegroundColor Green
    }
}

function Format-ByteSize {
    param([long]$Bytes)
    if ($Bytes -ge 1MB) {
        return ('{0:N1} MB' -f ($Bytes / 1MB))
    }
    return ('{0:N0} KB' -f [Math]::Max(0, [Math]::Round($Bytes / 1KB)))
}

function Test-PyQt6Installed {
    $pyCmd = Get-Command python.exe -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($null -eq $pyCmd) {
        $pyFallback = Join-Path $env:LOCALAPPDATA 'Python\bin\python.exe'
        if (Test-Path -LiteralPath $pyFallback) {
            $pyExe = $pyFallback
        } else {
            return $false
        }
    } else {
        $pyExe = $pyCmd.Source
    }
    $prev = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        & $pyExe -c 'import PyQt6' 2>$null | Out-Null
        return ($LASTEXITCODE -eq 0)
    } catch {
        return $false
    } finally {
        $ErrorActionPreference = $prev
    }
}

function Expand-Placeholders {
    param(
        [Parameter(Mandatory = $true)][string]$Content,
        [Parameter(Mandatory = $true)][string]$PythonwPath
    )
    $result = $Content.Replace('{{PYTHONW_PATH}}', $PythonwPath)
    $result = $result.Replace('{{USERPROFILE_SLASH}}', $UserProfileSlash)
    $result = $result.Replace('{{APPDATA}}', $AppData)
    return $result
}

function Test-IsAdmin {
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = New-Object Security.Principal.WindowsPrincipal($identity)
    return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Test-JetBrainsNerdFontInstalled {
    $fontDirs = @(
        (Join-Path $env:WINDIR 'Fonts'),
        (Join-Path $env:LOCALAPPDATA 'Microsoft\Windows\Fonts')
    )
    foreach ($dir in $fontDirs) {
        if (Test-Path -LiteralPath $dir) {
            $match = Get-ChildItem -LiteralPath $dir -File -ErrorAction SilentlyContinue |
                Where-Object { $_.Name -match '(?i)JetBrainsMono.*Nerd' } |
                Select-Object -First 1
            if ($null -ne $match) { return $true }
        }
    }
    return $false
}

function Test-WingetPackageInstalled {
    param([Parameter(Mandatory = $true)][string]$Id)
    if (-not (Get-Command winget -ErrorAction SilentlyContinue)) { return $false }
    $output = winget list --id $Id -e --accept-source-agreements 2>$null
    return ($LASTEXITCODE -eq 0 -and ($output -join "`n") -match [regex]::Escape($Id))
}

function Install-WingetPackage {
    param(
        [Parameter(Mandatory = $true)][string]$Id,
        [Parameter(Mandatory = $true)][string]$Label,
        [System.Collections.ArrayList]$Summary
    )
    if (-not (Get-Command winget -ErrorAction SilentlyContinue)) {
        [void]$Summary.Add("[WARN] winget not found; skipped installing $Label ($Id).")
        return
    }
    if (Test-WingetPackageInstalled -Id $Id) {
        Write-Host "  [SKIP] $Label is already installed." -ForegroundColor DarkGray
        [void]$Summary.Add("[SKIP] $Label already installed.")
        return
    }
    Write-Host "  [INSTALL] Installing $Label ($Id)..." -ForegroundColor Cyan
    winget install --id $Id -e --accept-source-agreements --accept-package-agreements
    if ($LASTEXITCODE -eq 0) {
        [void]$Summary.Add("[OK] Installed $Label ($Id).")
    } else {
        Write-Warning "Failed to install $Label ($Id) (exit code $LASTEXITCODE)."
        [void]$Summary.Add("[WARN] Failed to install $Label ($Id) (exit code $LASTEXITCODE).")
    }
}

function Install-SpicetifyCli {
    param([System.Collections.ArrayList]$Summary)
    if ($null -ne (Find-SpicetifyExe)) {
        Write-Host "  [SKIP] Spicetify CLI is already installed." -ForegroundColor DarkGray
        [void]$Summary.Add("[SKIP] Spicetify CLI already installed.")
        return
    }
    Write-Host "  [INSTALL] Installing Spicetify CLI and Marketplace..." -ForegroundColor Cyan
    try {
        $origPref = $ErrorActionPreference
        $ErrorActionPreference = 'Continue'
        Invoke-RestMethod -UseBasicParsing 'https://raw.githubusercontent.com/spicetify/cli/main/install.ps1' | Invoke-Expression
        Invoke-RestMethod -UseBasicParsing 'https://raw.githubusercontent.com/spicetify/marketplace/main/resources/install.ps1' | Invoke-Expression
        $ErrorActionPreference = $origPref
        [void]$Summary.Add("[OK] Installed Spicetify CLI and Marketplace.")
    } catch {
        Write-Warning "Spicetify installation encountered an error: $($_.Exception.Message)"
        [void]$Summary.Add("[WARN] Spicetify install error: $($_.Exception.Message)")
    }
}

function Show-InteractiveMenu {
    param(
        [Parameter(Mandatory = $true)][array]$Items,
        [Parameter(Mandatory = $true)][ref]$InstallAppsFlag
    )
    while ($true) {
        Write-Host ""
        Write-Host "========================================" -ForegroundColor Cyan
        Write-Host "   TRXSH04 Windows Dotfiles Installer   " -ForegroundColor Cyan
        Write-Host "========================================" -ForegroundColor Cyan
        Write-Host ""

        for ($i = 0; $i -lt $Items.Count; $i++) {
            $mark = if ($Items[$i].Selected) { 'x' } else { ' ' }
            $color = if ($Items[$i].Selected) { 'Green' } else { 'Gray' }
            Write-Host ("  [{0}] {1}. {2}" -f $mark, ($i + 1), $Items[$i].Label) -ForegroundColor $color
        }

        $appsMark = if ($InstallAppsFlag.Value) { 'x' } else { ' ' }
        $appsColor = if ($InstallAppsFlag.Value) { 'Yellow' } else { 'Gray' }
        Write-Host ""
        Write-Host ("  [{0}] {1}. Install missing apps & fonts (winget + Spicetify CLI + JetBrainsMono Nerd Font)" -f $appsMark, ($Items.Count + 1)) -ForegroundColor $appsColor

        Write-Host ""
        Write-Host "Enter numbers to toggle (e.g. 1 3 5 or 2,4), [a] All, [n] None, [Enter] Start, [q] Quit" -ForegroundColor DarkGray
        $choice = Read-Host "Selection"

        if ([string]::IsNullOrWhiteSpace($choice)) {
            return $true
        }

        $trimmed = $choice.Trim().ToLowerInvariant()
        if ($trimmed -eq 'q') {
            return $false
        } elseif ($trimmed -eq 'a') {
            foreach ($item in $Items) { $item.Selected = $true }
            $InstallAppsFlag.Value = $true
        } elseif ($trimmed -eq 'n') {
            foreach ($item in $Items) { $item.Selected = $false }
            $InstallAppsFlag.Value = $false
        } else {
            $tokens = $trimmed -split '[\s,]+' | Where-Object { -not [string]::IsNullOrWhiteSpace($_) }
            foreach ($tok in $tokens) {
                $num = 0
                if ([int]::TryParse($tok, [ref]$num)) {
                    if ($num -ge 1 -and $num -le $Items.Count) {
                        $Items[$num - 1].Selected = -not $Items[$num - 1].Selected
                    } elseif ($num -eq ($Items.Count + 1)) {
                        $InstallAppsFlag.Value = -not $InstallAppsFlag.Value
                    }
                }
            }
        }
    }
}

# ==============================================================================
# Determine RepoRoot (local clone vs remote zip)
# ==============================================================================
$TempDir = $null
$TempZip = $null
$RepoRoot = $null

try {
    if (-not [string]::IsNullOrWhiteSpace($PSScriptRoot) -and (Test-Path -LiteralPath (Join-Path $PSScriptRoot 'glazewm\config.yaml'))) {
        $RepoRoot = $PSScriptRoot
        Write-Host "Using local repository: $RepoRoot" -ForegroundColor Cyan
    } else {
        $guid = [guid]::NewGuid().ToString('N')
        $TempZip = Join-Path $env:TEMP "trxsh04-dotfiles-$guid.zip"
        $TempDir = Join-Path $env:TEMP "trxsh04-dotfiles-$guid"

        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
        $wc = New-Object System.Net.WebClient
        try {
            $dlTask = $wc.DownloadFileTaskAsync([Uri]$RepoZipUrl, $TempZip)
            $frame = 0
            while (-not $dlTask.IsCompleted) {
                $bytesNow = 0L
                if (Test-Path -LiteralPath $TempZip) {
                    try {
                        $bytesNow = (Get-Item -LiteralPath $TempZip -ErrorAction Stop).Length
                    } catch {
                        $bytesNow = 0L
                    }
                }
                $sizeLabel = Format-ByteSize -Bytes $bytesNow
                Show-PacmanBar -Label 'Downloading dotfiles' -Indeterminate -Frame $frame -Suffix $sizeLabel
                $frame++
                Start-Sleep -Milliseconds 70
            }
            if ($dlTask.IsFaulted) {
                throw $dlTask.Exception.InnerException
            }
            $finalBytes = 0L
            if (Test-Path -LiteralPath $TempZip) {
                $finalBytes = (Get-Item -LiteralPath $TempZip).Length
            }
            $finalSizeLabel = Format-ByteSize -Bytes $finalBytes
            Show-PacmanBar -Label 'Downloading dotfiles' -Percent 100 -Done -Suffix $finalSizeLabel
        } finally {
            $wc.Dispose()
        }

        Show-PacmanSweep -Label 'Extracting archive' -Steps 10 -DelayMs 25 -FinishLine
        Expand-Archive -LiteralPath $TempZip -DestinationPath $TempDir -Force

        $extracted = Get-ChildItem -LiteralPath $TempDir -Directory | Select-Object -First 1
        if ($null -eq $extracted) {
            throw "Downloaded archive did not contain a repository folder."
        }
        $RepoRoot = $extracted.FullName
        Write-Host "Extracted repository to temporary folder: $RepoRoot" -ForegroundColor DarkGray
    }

    # ==============================================================================
    # Selection Menu / CLI Flags
    # ==============================================================================
    $menuItems = @(
        [PSCustomObject]@{ Key = 'glazewm';       Label = 'GlazeWM (tiling window manager config)';                                 Selected = $true },
        [PSCustomObject]@{ Key = 'yasb';          Label = 'YASB (status bar, styles, custom Antigravity usage widget)';             Selected = $true },
        [PSCustomObject]@{ Key = 'flow-launcher'; Label = 'Flow Launcher (settings, custom tb theme, safe plugin configs)';         Selected = $true },
        [PSCustomObject]@{ Key = 'everything';    Label = 'Everything (voidtools search backend for Flow Launcher)';                Selected = $true },
        [PSCustomObject]@{ Key = 'windhawk';      Label = 'Windhawk (10 active mods + registry settings, requires Admin)';          Selected = $true },
        [PSCustomObject]@{ Key = 'spicetify';     Label = 'Spicetify (config-xpui.ini + Hazy theme)';                               Selected = $true },
        [PSCustomObject]@{ Key = 'wallpapers';    Label = 'Wallpapers (34 images -> ~\Wallpapers)';                                 Selected = $true }
    )

    $doInstallApps = $true
    if ($SkipApps) {
        $doInstallApps = $false
    } elseif ($InstallApps) {
        $doInstallApps = $true
    }

    $nonInteractive = $All -or ($null -ne $Only -and $Only.Count -gt 0)
    if ($nonInteractive) {
        if ($null -ne $Only -and $Only.Count -gt 0) {
            $requested = @($Only | ForEach-Object { $_ -split ',' } | ForEach-Object { $_.Trim().ToLowerInvariant() } | Where-Object { $_ -ne '' })
            foreach ($r in $requested) {
                if ($ValidComponents -notcontains $r) {
                    throw "Unknown component '$r'. Valid values: $($ValidComponents -join ', ')"
                }
            }
            foreach ($item in $menuItems) {
                $item.Selected = ($requested -contains $item.Key)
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
    $pythonwPath = Detect-PythonwPath
    $isAdmin = Test-IsAdmin

    Write-Host ""
    Write-Host "Selected components: $($selectedKeys -join ', ')" -ForegroundColor Cyan
    Write-Host "Install missing apps/fonts: $doInstallApps" -ForegroundColor Cyan
    if (-not $NoBackup) {
        Write-Host "Backups (for overwritten files): $BackupRoot" -ForegroundColor DarkGray
    }
    Write-Host ""
    Show-PacmanSweep -Label 'Preparing setup' -Steps 12 -DelayMs 25 -FinishLine
    Write-Host ""

    # ==============================================================================
    # Optional App & Font Installation
    # ==============================================================================
    if ($doInstallApps) {
        Write-Host "--- Checking / Installing Apps & Fonts ---" -ForegroundColor Cyan

        if ($selectedKeys -contains 'glazewm') {
            Install-WingetPackage -Id 'glzr-io.glazewm' -Label 'GlazeWM' -Summary $summary
        }
        if ($selectedKeys -contains 'yasb') {
            Install-WingetPackage -Id 'AmN.yasb' -Label 'YASB' -Summary $summary
        }
        if ($selectedKeys -contains 'flow-launcher') {
            Install-WingetPackage -Id 'Flow-Launcher.Flow-Launcher' -Label 'Flow Launcher' -Summary $summary
        }
        if (($selectedKeys -contains 'everything') -or ($selectedKeys -contains 'flow-launcher')) {
            Install-WingetPackage -Id 'voidtools.Everything' -Label 'Everything (Flow Launcher search backend)' -Summary $summary
        }
        if ($selectedKeys -contains 'windhawk') {
            Install-WingetPackage -Id 'RamenSoftware.Windhawk' -Label 'Windhawk' -Summary $summary
        }
        if ($selectedKeys -contains 'spicetify') {
            $storeSpotify = Get-AppxPackage -Name 'SpotifyAB.SpotifyMusic' -ErrorAction SilentlyContinue
            if ($null -ne $storeSpotify) {
                Write-Warning "Microsoft Store version of Spotify detected (SpotifyAB.SpotifyMusic). Spicetify does NOT support the Store version — please uninstall it and use the website version."
                [void]$summary.Add("[WARN] Microsoft Store Spotify detected; uninstall it so Spicetify can patch the website version.")
            }

            $spotifyExe = Join-Path $AppData 'Spotify\Spotify.exe'
            if (-not (Test-Path -LiteralPath $spotifyExe)) {
                Install-WingetPackage -Id 'Spotify.Spotify' -Label 'Spotify (Website .exe)' -Summary $summary
            } else {
                Write-Host "  [SKIP] Spotify (Website .exe) is already installed." -ForegroundColor DarkGray
                [void]$summary.Add("[SKIP] Spotify (Website .exe) already installed.")
            }

            Install-SpicetifyCli -Summary $summary
        }

        if (($selectedKeys -contains 'glazewm') -or ($selectedKeys -contains 'yasb') -or ($selectedKeys -contains 'flow-launcher')) {
            if (Test-JetBrainsNerdFontInstalled) {
                Write-Host "  [SKIP] JetBrainsMono Nerd Font is already installed." -ForegroundColor DarkGray
                [void]$summary.Add("[SKIP] JetBrainsMono Nerd Font already installed.")
            } else {
                Install-WingetPackage -Id 'DEVCOM.JetBrainsMonoNerdFont' -Label 'JetBrainsMono Nerd Font' -Summary $summary
            }
        }
        Write-Host ""
    }

    # ==============================================================================
    # Config Deployment
    # ==============================================================================
    Write-Host "--- Deploying Configurations ---" -ForegroundColor Cyan
    $deployTotal = $selectedKeys.Count
    $deployDone = 0

    # 1. GlazeWM
    if ($selectedKeys -contains 'glazewm') {
        $prevPct = [int][Math]::Round(($deployDone / [double]$deployTotal) * 100)
        $deployDone++
        $nextPct = [int][Math]::Round(($deployDone / [double]$deployTotal) * 100)
        Show-PacmanSweep -Label 'Deploying GlazeWM' -FromPercent $prevPct -ToPercent $nextPct -Steps 10 -DelayMs 25 -FinishLine:($deployDone -eq $deployTotal)
        $src = Join-Path $RepoRoot 'glazewm\config.yaml'
        $dst = Join-Path $UserProfile '.glzr\glazewm\config.yaml'
        if (Test-Path -LiteralPath $src) {
            Backup-Path -TargetPath $dst -RelativeName 'glazewm\config.yaml'
            $rendered = Expand-Placeholders -Content (Read-Utf8Text -Path $src) -PythonwPath $pythonwPath
            Write-Utf8NoBom -Path $dst -Content $rendered
            Write-Host "  [OK] GlazeWM -> $dst" -ForegroundColor Green
            [void]$summary.Add("[OK] GlazeWM config deployed to $dst")
            [void]$summary.Add("[INFO] Optional: install 'glazetiler' via cargo if you want the startup_commands entry to run.")
        }
    }

    # 2. YASB
    if ($selectedKeys -contains 'yasb') {
        $prevPct = [int][Math]::Round(($deployDone / [double]$deployTotal) * 100)
        $deployDone++
        $nextPct = [int][Math]::Round(($deployDone / [double]$deployTotal) * 100)
        Show-PacmanSweep -Label 'Deploying YASB' -FromPercent $prevPct -ToPercent $nextPct -Steps 10 -DelayMs 25 -FinishLine:($deployDone -eq $deployTotal)
        $yasbSrcDir = Join-Path $RepoRoot 'yasb'
        $yasbDstDir = Join-Path $UserProfile '.config\yasb'
        if (Test-Path -LiteralPath $yasbSrcDir) {
            Ensure-Dir -Path $yasbDstDir

            foreach ($f in @('config.yaml', 'styles.css')) {
                $sf = Join-Path $yasbSrcDir $f
                $df = Join-Path $yasbDstDir $f
                if (Test-Path -LiteralPath $sf) {
                    Backup-Path -TargetPath $df -RelativeName "yasb\$f"
                    $rendered = Expand-Placeholders -Content (Read-Utf8Text -Path $sf) -PythonwPath $pythonwPath
                    Write-Utf8NoBom -Path $df -Content $rendered
                }
            }

            foreach ($sub in @('assets', 'scripts')) {
                $sSub = Join-Path $yasbSrcDir $sub
                $dSub = Join-Path $yasbDstDir $sub
                if (Test-Path -LiteralPath $sSub) {
                    Backup-Path -TargetPath $dSub -RelativeName "yasb\$sub"
                    Ensure-Dir -Path $dSub
                    Copy-Item -Path (Join-Path $sSub '*') -Destination $dSub -Recurse -Force
                }
            }

            Write-Host "  [OK] YASB -> $yasbDstDir" -ForegroundColor Green
            [void]$summary.Add("[OK] YASB config, styles, assets, and agy scripts deployed to $yasbDstDir")
            [void]$summary.Add("[INFO] YASB agy_usage widget uses pythonw: $pythonwPath (requires 'agy' CLI for live quota data).")
            if (-not (Test-PyQt6Installed)) {
                [void]$summary.Add("[INFO] Install Python + 'pip install PyQt6' for the YASB Antigravity usage popup.")
            }
        }
    }

    # 3. Everything (deploy & start BEFORE Flow Launcher so it connects immediately)
    if ($selectedKeys -contains 'everything') {
        $prevPct = [int][Math]::Round(($deployDone / [double]$deployTotal) * 100)
        $deployDone++
        $nextPct = [int][Math]::Round(($deployDone / [double]$deployTotal) * 100)
        Show-PacmanSweep -Label 'Deploying Everything' -FromPercent $prevPct -ToPercent $nextPct -Steps 10 -DelayMs 25 -FinishLine:($deployDone -eq $deployTotal)
        $evSrc = Join-Path $RepoRoot 'everything\Everything.ini'
        $evDstDir = Join-Path $AppData 'Everything'
        $evDst = Join-Path $evDstDir 'Everything.ini'
        if (Test-Path -LiteralPath $evSrc) {
            $evExe = Find-EverythingExe
            $currentSessionId = [System.Diagnostics.Process]::GetCurrentProcess().SessionId
            $evUserProcs = @(Get-Process -Name 'Everything' -ErrorAction SilentlyContinue | Where-Object { $_.SessionId -eq $currentSessionId })
            if ($evUserProcs.Count -gt 0) {
                Write-Host "  [INFO] Stopping running Everything before writing config..." -ForegroundColor DarkGray
                if ($null -ne $evExe) {
                    $prev = $ErrorActionPreference
                    $ErrorActionPreference = 'Continue'
                    try {
                        & $evExe -exit | Out-Null
                    } finally {
                        $ErrorActionPreference = $prev
                    }
                    Start-Sleep -Milliseconds 800
                }
                $evUserProcs = @(Get-Process -Name 'Everything' -ErrorAction SilentlyContinue | Where-Object { $_.SessionId -eq $currentSessionId })
                if ($evUserProcs.Count -gt 0) {
                    $evUserProcs | Stop-Process -Force -ErrorAction SilentlyContinue
                    Start-Sleep -Milliseconds 300
                }
            }

            Ensure-Dir -Path $evDstDir
            Backup-Path -TargetPath $evDst -RelativeName 'everything\Everything.ini'
            Copy-Item -LiteralPath $evSrc -Destination $evDst -Force

            if ($null -ne $evExe) {
                $evSvc = $null
                $evSvcCheckFailed = $false
                try {
                    $evSvc = Get-Service -Name 'Everything' -ErrorAction SilentlyContinue
                } catch {
                    $evSvcCheckFailed = $true
                }
                if ($null -eq $evSvc -and -not $evSvcCheckFailed) {
                    if ($isAdmin) {
                        $prev = $ErrorActionPreference
                        $ErrorActionPreference = 'Continue'
                        try {
                            & $evExe -install-service | Out-Null
                            if ($LASTEXITCODE -eq 0) {
                                [void]$summary.Add("[OK] Installed Everything Service for instant NTFS indexing.")
                            } else {
                                [void]$summary.Add("[WARN] Everything Service install exited with code $LASTEXITCODE.")
                            }
                        } finally {
                            $ErrorActionPreference = $prev
                        }
                    } else {
                        [void]$summary.Add("[INFO] Enable 'Everything Service' in Everything Options (or re-run install.ps1 as Administrator) for instant NTFS indexing without UAC prompts.")
                    }
                } elseif ($evSvcCheckFailed -and -not $isAdmin) {
                    [void]$summary.Add("[INFO] Enable 'Everything Service' in Everything Options (or re-run install.ps1 as Administrator) for instant NTFS indexing without UAC prompts.")
                }

                $hklmRun = Get-ItemProperty -Path 'HKLM:\Software\Microsoft\Windows\CurrentVersion\Run' -Name 'Everything' -ErrorAction SilentlyContinue
                $hkcuRun = Get-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' -Name 'Everything' -ErrorAction SilentlyContinue
                if ($null -eq $hklmRun -and $null -eq $hkcuRun) {
                    if ($isAdmin) {
                        $prev = $ErrorActionPreference
                        $ErrorActionPreference = 'Continue'
                        try {
                            & $evExe -install-run-on-system-startup | Out-Null
                        } finally {
                            $ErrorActionPreference = $prev
                        }
                    } else {
                        Set-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' -Name 'Everything' -Value ('"' + $evExe + '" -startup')
                    }
                }

                Start-Process -FilePath $evExe -ArgumentList '-startup' | Out-Null
                Write-Host "  [INFO] Started Everything in background (-startup)." -ForegroundColor DarkGray
            } else {
                [void]$summary.Add("[INFO] Everything.exe not found yet; install 'voidtools.Everything' so Flow Launcher can connect to it.")
            }

            Write-Host "  [OK] Everything -> $evDst" -ForegroundColor Green
            [void]$summary.Add("[OK] Everything config deployed to $evDst")
        }
    }

    # 4. Flow Launcher
    if ($selectedKeys -contains 'flow-launcher') {
        $prevPct = [int][Math]::Round(($deployDone / [double]$deployTotal) * 100)
        $deployDone++
        $nextPct = [int][Math]::Round(($deployDone / [double]$deployTotal) * 100)
        Show-PacmanSweep -Label 'Deploying Flow Launcher' -FromPercent $prevPct -ToPercent $nextPct -Steps 10 -DelayMs 25 -FinishLine:($deployDone -eq $deployTotal)
        $flowSrcDir = Join-Path $RepoRoot 'flow-launcher'
        $flowDstDir = Join-Path $AppData 'FlowLauncher'
        if (Test-Path -LiteralPath $flowSrcDir) {
            $flowExePath = $null
            $flowProcs = @(Get-Process -Name 'Flow.Launcher' -ErrorAction SilentlyContinue)
            if ($flowProcs.Count -gt 0) {
                try {
                    $flowExePath = $flowProcs[0].Path
                } catch {
                    $flowExePath = $null
                }
                Write-Host "  [INFO] Stopping running Flow Launcher before writing configs..." -ForegroundColor DarkGray
                $flowProcs | Stop-Process -Force -ErrorAction SilentlyContinue
                Start-Sleep -Milliseconds 500
            }

            $dstSettings = Join-Path $flowDstDir 'Settings'
            $dstThemes = Join-Path $flowDstDir 'Themes'
            Ensure-Dir -Path $dstSettings
            Ensure-Dir -Path $dstThemes

            $mainSrc = Join-Path $flowSrcDir 'Settings\Settings.json'
            $mainDst = Join-Path $dstSettings 'Settings.json'
            if (Test-Path -LiteralPath $mainSrc) {
                Backup-Path -TargetPath $mainDst -RelativeName 'flow-launcher\Settings\Settings.json'
                Copy-Item -LiteralPath $mainSrc -Destination $mainDst -Force
            }

            $themeSrc = Join-Path $flowSrcDir 'Themes\tb.xaml'
            $themeDst = Join-Path $dstThemes 'tb.xaml'
            if (Test-Path -LiteralPath $themeSrc) {
                Backup-Path -TargetPath $themeDst -RelativeName 'flow-launcher\Themes\tb.xaml'
                Copy-Item -LiteralPath $themeSrc -Destination $themeDst -Force
            }

            $srcPluginsSettings = Join-Path $flowSrcDir 'Settings\Plugins'
            $dstPluginsSettings = Join-Path $dstSettings 'Plugins'
            if (Test-Path -LiteralPath $srcPluginsSettings) {
                Ensure-Dir -Path $dstPluginsSettings
                foreach ($pDir in (Get-ChildItem -LiteralPath $srcPluginsSettings -Directory)) {
                    $targetPDir = Join-Path $dstPluginsSettings $pDir.Name
                    Backup-Path -TargetPath $targetPDir -RelativeName "flow-launcher\Settings\Plugins\$($pDir.Name)"
                    Ensure-Dir -Path $targetPDir
                    Copy-Item -Path (Join-Path $pDir.FullName '*') -Destination $targetPDir -Recurse -Force
                }
            }

            # Wire Flow Launcher's Explorer plugin (Index = Windows Index, Path & Content = Everything)
            $evExeForFlow = Find-EverythingExe
            $explorerSettingsPath = Join-Path $dstPluginsSettings 'Flow.Launcher.Plugin.Explorer\Settings.json'
            if (Test-Path -LiteralPath $explorerSettingsPath) {
                $expObj = (Read-Utf8Text -Path $explorerSettingsPath) | ConvertFrom-Json
            } else {
                Ensure-Dir -Path (Split-Path -Path $explorerSettingsPath -Parent)
                $expObj = New-Object PSObject
            }
            $evPathValue = if ($null -ne $evExeForFlow) { $evExeForFlow } else { $null }
            foreach ($pair in @(
                @{ Name = 'IndexSearchEngine'; Value = 0 },
                @{ Name = 'PathEnumerationEngine'; Value = 1 },
                @{ Name = 'ContentSearchEngine'; Value = 1 },
                @{ Name = 'EverythingEnabled'; Value = $true },
                @{ Name = 'WarnWindowsSearchServiceOff'; Value = $true },
                @{ Name = 'EverythingInstalledPath'; Value = $evPathValue }
            )) {
                if ($expObj.PSObject.Properties[$pair.Name]) {
                    $expObj.$($pair.Name) = $pair.Value
                } else {
                    $expObj | Add-Member -MemberType NoteProperty -Name $pair.Name -Value $pair.Value
                }
            }
            Write-Utf8NoBom -Path $explorerSettingsPath -Content ($expObj | ConvertTo-Json -Depth 20)
            [void]$summary.Add("[OK] Flow Launcher Explorer plugin configured (Index = Windows Index, Path & Content = Everything).")

            if (($selectedKeys -notcontains 'everything') -and ($null -ne $evExeForFlow)) {
                $currentSessionId = [System.Diagnostics.Process]::GetCurrentProcess().SessionId
                $evRunning = @(Get-Process -Name 'Everything' -ErrorAction SilentlyContinue | Where-Object { $_.SessionId -eq $currentSessionId })
                if ($evRunning.Count -eq 0) {
                    Start-Process -FilePath $evExeForFlow -ArgumentList '-startup' | Out-Null
                    Write-Host "  [INFO] Started Everything in background (-startup)." -ForegroundColor DarkGray
                }
            }

            if ($null -ne $flowExePath -and (Test-Path -LiteralPath $flowExePath)) {
                Start-Process -FilePath $flowExePath | Out-Null
                Write-Host "  [INFO] Restarted Flow Launcher." -ForegroundColor DarkGray
            }

            Write-Host "  [OK] Flow Launcher -> $flowDstDir" -ForegroundColor Green
            [void]$summary.Add("[OK] Flow Launcher settings and theme 'tb.xaml' deployed to $flowDstDir")

            $pluginsManifestPath = Join-Path $flowSrcDir 'plugins.json'
            if (Test-Path -LiteralPath $pluginsManifestPath) {
                $plugins = (Read-Utf8Text -Path $pluginsManifestPath) | ConvertFrom-Json
                if ($null -ne $plugins) {
                    $pluginList = @($plugins)
                    if ($pluginList.Count -gt 0) {
                        Write-Host "  [INFO] Third-party Flow Launcher plugins to install via 'pm install <Name>':" -ForegroundColor Yellow
                        foreach ($pl in $pluginList) {
                            Write-Host "         - pm install $($pl.Name)  (v$($pl.Version))" -ForegroundColor DarkGray
                        }
                        $names = ($pluginList | ForEach-Object { $_.Name }) -join ', '
                        [void]$summary.Add("[INFO] Flow Launcher plugins to install via 'pm install': $names")
                    }
                }
            }
        }
    }

    # 5. Windhawk
    if ($selectedKeys -contains 'windhawk') {
        $prevPct = [int][Math]::Round(($deployDone / [double]$deployTotal) * 100)
        $deployDone++
        $nextPct = [int][Math]::Round(($deployDone / [double]$deployTotal) * 100)
        Show-PacmanSweep -Label 'Deploying Windhawk' -FromPercent $prevPct -ToPercent $nextPct -Steps 10 -DelayMs 25 -FinishLine:($deployDone -eq $deployTotal)
        $modsJsonPath = Join-Path $RepoRoot 'windhawk\mods.json'
        if (Test-Path -LiteralPath $modsJsonPath) {
            $mods = @((Read-Utf8Text -Path $modsJsonPath) | ConvertFrom-Json)
            if ($isAdmin) {
                $hklm = [Microsoft.Win32.Registry]::LocalMachine
                $baseKey = $hklm.CreateSubKey('SOFTWARE\Windhawk\Engine\Mods')
                try {
                    foreach ($mod in $mods) {
                        $modKey = $baseKey.CreateSubKey([string]$mod.id)
                        try {
                            $modKey.SetValue('Disabled', [int]$mod.disabled, [Microsoft.Win32.RegistryValueKind]::DWord)
                            if ($null -ne $mod.settings -and @($mod.settings).Count -gt 0) {
                                $settingsKey = $modKey.CreateSubKey('Settings')
                                try {
                                    foreach ($entry in @($mod.settings)) {
                                        $kindName = [string]$entry.kind
                                        switch ($kindName) {
                                            'DWord' {
                                                $settingsKey.SetValue([string]$entry.name, [int]$entry.value, [Microsoft.Win32.RegistryValueKind]::DWord)
                                            }
                                            'QWord' {
                                                $settingsKey.SetValue([string]$entry.name, [long]$entry.value, [Microsoft.Win32.RegistryValueKind]::QWord)
                                            }
                                            'ExpandString' {
                                                $settingsKey.SetValue([string]$entry.name, [string]$entry.value, [Microsoft.Win32.RegistryValueKind]::ExpandString)
                                            }
                                            default {
                                                $settingsKey.SetValue([string]$entry.name, [string]$entry.value, [Microsoft.Win32.RegistryValueKind]::String)
                                            }
                                        }
                                    }
                                } finally {
                                    $settingsKey.Close()
                                }
                            }
                        } finally {
                            $modKey.Close()
                        }
                    }
                } finally {
                    $baseKey.Close()
                }
                Write-Host "  [OK] Windhawk ($($mods.Count) mod settings written to HKLM)." -ForegroundColor Green
                [void]$summary.Add("[OK] Windhawk registry settings restored for $($mods.Count) mods.")
            } else {
                Write-Warning "Skipping Windhawk HKLM registry restore (not running as Administrator)."
                [void]$summary.Add("[WARN] Windhawk skipped: re-run PowerShell as Administrator with '.\install.ps1 -Only windhawk -SkipApps'.")
            }

            Write-Host "  [INFO] Install these $($mods.Count) mods in the Windhawk UI so they compile with the restored settings:" -ForegroundColor Yellow
            foreach ($mod in $mods) {
                Write-Host "         - $($mod.id) (v$($mod.version))" -ForegroundColor DarkGray
            }
        }
    }

    # 6. Spicetify
    if ($selectedKeys -contains 'spicetify') {
        $prevPct = [int][Math]::Round(($deployDone / [double]$deployTotal) * 100)
        $deployDone++
        $nextPct = [int][Math]::Round(($deployDone / [double]$deployTotal) * 100)
        Show-PacmanSweep -Label 'Deploying Spicetify' -FromPercent $prevPct -ToPercent $nextPct -Steps 10 -DelayMs 25 -FinishLine:($deployDone -eq $deployTotal)
        $spSrcDir = Join-Path $RepoRoot 'spicetify'
        $spDstDir = Join-Path $AppData 'spicetify'
        if (Test-Path -LiteralPath $spSrcDir) {
            Ensure-Dir -Path $spDstDir

            $iniSrc = Join-Path $spSrcDir 'config-xpui.ini'
            $iniDst = Join-Path $spDstDir 'config-xpui.ini'
            if (Test-Path -LiteralPath $iniSrc) {
                Backup-Path -TargetPath $iniDst -RelativeName 'spicetify\config-xpui.ini'
                $renderedIni = Expand-Placeholders -Content (Read-Utf8Text -Path $iniSrc) -PythonwPath $pythonwPath
                Write-Utf8NoBom -Path $iniDst -Content $renderedIni
            }

            $hazySrc = Join-Path $spSrcDir 'Themes\Hazy'
            $hazyDst = Join-Path $spDstDir 'Themes\Hazy'
            if (Test-Path -LiteralPath $hazySrc) {
                Backup-Path -TargetPath $hazyDst -RelativeName 'spicetify\Themes\Hazy'
                Ensure-Dir -Path $hazyDst
                Copy-Item -Path (Join-Path $hazySrc '*') -Destination $hazyDst -Recurse -Force
            }

            Write-Host "  [OK] Spicetify -> $spDstDir" -ForegroundColor Green
            [void]$summary.Add("[OK] Spicetify config-xpui.ini and Hazy theme deployed to $spDstDir")

            $spicetifyExe = Find-SpicetifyExe
            $spotifyPrefs = Join-Path $AppData 'Spotify\prefs'
            if ($null -ne $spicetifyExe) {
                if (-not (Test-Path -LiteralPath $spotifyPrefs)) {
                    [void]$summary.Add("[INFO] Open Spotify once and sign in (to create prefs), then run 'spicetify backup apply'.")
                } else {
                    $runApply = $All
                    if (-not $nonInteractive) {
                        $ans = Read-Host "  Run 'spicetify backup apply' now? (y/N)"
                        $runApply = ($ans.Trim().ToLowerInvariant() -eq 'y')
                    }
                    if ($runApply) {
                        try {
                            $prev = $ErrorActionPreference
                            $ErrorActionPreference = 'Continue'
                            & $spicetifyExe backup apply
                            $spCode = $LASTEXITCODE
                            $ErrorActionPreference = $prev
                            if ($spCode -eq 0) {
                                [void]$summary.Add("[OK] Executed 'spicetify backup apply'.")
                            } else {
                                [void]$summary.Add("[WARN] 'spicetify backup apply' exited with code $spCode.")
                            }
                        } catch {
                            Write-Warning "spicetify backup apply failed: $($_.Exception.Message)"
                            [void]$summary.Add("[WARN] 'spicetify backup apply' failed: $($_.Exception.Message)")
                        }
                    } else {
                        [void]$summary.Add("[INFO] Run 'spicetify backup apply' whenever you're ready.")
                    }
                }
            } else {
                [void]$summary.Add("[INFO] Install Spicetify CLI, sign into Spotify (website version), then run 'spicetify backup apply'.")
            }
        }
    }

    # 7. Wallpapers
    if ($selectedKeys -contains 'wallpapers') {
        $prevPct = [int][Math]::Round(($deployDone / [double]$deployTotal) * 100)
        $deployDone++
        $nextPct = [int][Math]::Round(($deployDone / [double]$deployTotal) * 100)
        Show-PacmanSweep -Label 'Deploying Wallpapers' -FromPercent $prevPct -ToPercent $nextPct -Steps 10 -DelayMs 25 -FinishLine:($deployDone -eq $deployTotal)
        $wpSrcDir = Join-Path $RepoRoot 'wallpapers'
        $wpDstDir = Join-Path $UserProfile 'Wallpapers'
        if (Test-Path -LiteralPath $wpSrcDir) {
            Ensure-Dir -Path $wpDstDir
            $wpFiles = Get-ChildItem -LiteralPath $wpSrcDir -File
            foreach ($wp in $wpFiles) {
                Copy-Item -LiteralPath $wp.FullName -Destination (Join-Path $wpDstDir $wp.Name) -Force
            }
            Write-Host "  [OK] Wallpapers ($($wpFiles.Count) files) -> $wpDstDir" -ForegroundColor Green
            [void]$summary.Add("[OK] Copied $($wpFiles.Count) wallpapers to $wpDstDir")
        }
    }

    # ==============================================================================
    # Summary
    # ==============================================================================
    Write-Host ""
    Write-Host "========================================" -ForegroundColor Cyan
    Write-Host "                 Summary                " -ForegroundColor Cyan
    Write-Host "========================================" -ForegroundColor Cyan
    foreach ($line in $summary) {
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
    if (-not $NoBackup -and (Test-Path -LiteralPath $BackupRoot)) {
        Write-Host ""
        Write-Host "Previous configs backed up to: $BackupRoot" -ForegroundColor DarkGray
    }
    Write-Host ""
} finally {
    if (-not [string]::IsNullOrWhiteSpace($TempZip) -and (Test-Path -LiteralPath $TempZip)) {
        Remove-Item -LiteralPath $TempZip -Force -ErrorAction SilentlyContinue
    }
    if (-not [string]::IsNullOrWhiteSpace($TempDir) -and (Test-Path -LiteralPath $TempDir)) {
        Remove-Item -LiteralPath $TempDir -Recurse -Force -ErrorAction SilentlyContinue
    }
}
