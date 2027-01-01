# 1. Moderne Befehle mit eza (nur wenn installiert)
if (Get-Command eza -ErrorAction SilentlyContinue) {
    Remove-Item Alias:ls -Force -ErrorAction SilentlyContinue
    function ls { eza --icons --group-directories-first @args }
    function ll { eza -la --icons --git --group-directories-first @args }
    function tree { eza --tree --icons @args }
}

# 2. Lazy-Load für PSFzf History-Suche (Strg + R, nur wenn installiert)
if (Get-Command Set-PSReadLineKeyHandler -ErrorAction SilentlyContinue) {
    Set-PSReadLineKeyHandler -Chord 'Ctrl+r' -ScriptBlock {
        if (Get-Module -ListAvailable -Name PSFzf) {
            Import-Module PSFzf
            Set-PsFzfOption -PSReadlineChordReverseHistory 'Ctrl+r'
            Invoke-FzfPsReadlineHandlerHistory
        } else {
            Write-Host "PSFzf is not installed. Run: Install-Module PSFzf -Scope CurrentUser" -ForegroundColor Yellow
        }
    }
}

# 3. Dynamisches Farbschema & UI für fzf (lädt ~/.config/dotfiles-theme.json falls vorhanden)
function Update-FzfThemeOpts {
    $c = @{
        fg      = '#c0caf5'
        bg      = '-1'
        hl      = '#ff9e64'
        fgPlus  = '#c0caf5'
        bgPlus  = '#292e42'
        hlPlus  = '#2ac3de'
        info    = '#7aa2f7'
        prompt  = '#7dcfff'
        pointer = '#7dcfff'
        marker  = '#9ece6a'
        spinner = '#9ece6a'
        header  = '#9aa5ce'
        border  = '#565f89'
    }
    $themeState = Join-Path $HOME '.config\dotfiles-theme.json'
    if (Test-Path -LiteralPath $themeState) {
        try {
            $parsed = ([System.IO.File]::ReadAllText($themeState, [System.Text.Encoding]::UTF8)) | ConvertFrom-Json
            if ($null -ne $parsed.fzf) {
                foreach ($k in @($c.Keys)) {
                    if ($parsed.fzf.PSObject.Properties[$k] -and -not [string]::IsNullOrWhiteSpace([string]$parsed.fzf.$k)) {
                        $c[$k] = [string]$parsed.fzf.$k
                    }
                }
            }
        } catch { }
    }
    $env:FZF_DEFAULT_OPTS = @(
        "--color=fg:$($c.fg),bg:$($c.bg),hl:$($c.hl)"
        "--color=fg+:$($c.fgPlus),bg+:$($c.bgPlus),hl+:$($c.hlPlus)"
        "--color=info:$($c.info),prompt:$($c.prompt),pointer:$($c.pointer)"
        "--color=marker:$($c.marker),spinner:$($c.spinner),header:$($c.header)"
        "--color=border:$($c.border)"
        '--border=rounded'
        '--prompt="❯ "'
        '--pointer="▶"'
        '--marker="✓"'
    ) -join ' '
}
Update-FzfThemeOpts

if (Get-Command fd -ErrorAction SilentlyContinue) {
    $env:FZF_DEFAULT_COMMAND = 'fd --type f --hidden --follow --exclude .git'
}

if (Get-Command bat -ErrorAction SilentlyContinue) {
    $env:FZF_CTRL_T_OPTS = @(
        '--preview-window=hidden:right:50%:wrap'
        '--preview="bat --style=numbers --color=always --line-range :200 {} 2>nul || eza -la --color=always --icons -- {}"'
        '--bind="ctrl-/:toggle-preview"'
    ) -join ' '
} else {
    $env:FZF_CTRL_T_OPTS = @(
        '--preview-window=hidden:right:50%:wrap'
        '--preview="eza -la --color=always --icons -- {}"'
        '--bind="ctrl-/:toggle-preview"'
    ) -join ' '
}

# 4. Oh My Posh (gecacht, nur wenn vorhanden)
if (Test-Path -LiteralPath "$HOME\.omp.ps1") {
    . "$HOME\.omp.ps1"
}

# 4b. Zoxide smart cd (gecacht, nur wenn vorhanden)
if (Test-Path -LiteralPath "$HOME\.zoxide.ps1") {
    . "$HOME\.zoxide.ps1"
} elseif (Get-Command zoxide -ErrorAction SilentlyContinue) {
    Invoke-Expression (& { (zoxide init powershell | Out-String) })
}

# 5. Responsiver Fastfetch-Wrapper (verhindert abgeschnittene Zeilen in schmalen Fenstern)
if (Get-Command fastfetch.exe -CommandType Application -ErrorAction SilentlyContinue) {
    function fastfetch {
        $ffCmd = Get-Command fastfetch.exe -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
        if (-not $ffCmd) { return }
        $ffExe = $ffCmd.Source
        if ($args.Count -gt 0) {
            & $ffExe @args
            return
        }
        $cols = 0
        try { $cols = $Host.UI.RawUI.WindowSize.Width } catch { $cols = 0 }
        $smLogo = Join-Path $HOME '.config\fastfetch\pond-butterfly-sm.sixel'
        $ffCfg = Join-Path $HOME '.config\fastfetch\config.jsonc'
        $usesSixelLogo = $false
        if (Test-Path -LiteralPath $ffCfg) {
            try {
                $usesSixelLogo = [System.IO.File]::ReadAllText($ffCfg, [System.Text.Encoding]::UTF8) -match 'pond-butterfly\.sixel'
            } catch {
                $usesSixelLogo = $false
            }
        }
        if ($cols -gt 0 -and $cols -lt 54) {
            & $ffExe --logo none --disable-linewrap false
        } elseif ($cols -gt 0 -and $cols -lt 82 -and $usesSixelLogo -and (Test-Path -LiteralPath $smLogo)) {
            & $ffExe --logo-type raw --logo $smLogo --logo-position left --logo-width 17 --logo-height 10 --logo-padding-top 5 --logo-padding-left 0 --logo-padding-right 1 --separator " "
        } else {
            & $ffExe
        }
    }
}

# 6. Dotfiles syncen (Export + Commit + Push)
function sync-dots {
    param([string]$Message)
    $syncScript = Join-Path $HOME 'dotfiles\sync.ps1'
    if (-not (Test-Path -LiteralPath $syncScript)) {
        Write-Host "Dotfiles repo not found at $HOME\dotfiles (missing sync.ps1)." -ForegroundColor Yellow
        return
    }
    if ($Message) {
        & $syncScript -Message $Message
    } else {
        & $syncScript
    }
}

# 7. Dotfiles Health Check (lokal oder remote)
function dot-doctor {
    $localInstaller = Join-Path $HOME 'dotfiles\install.ps1'
    if (Test-Path -LiteralPath $localInstaller) {
        & $localInstaller -Check
        return
    }
    $tmp = Join-Path $env:TEMP ("trxsh04-doctor-" + [guid]::NewGuid().ToString('N') + '.ps1')
    try {
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
        Invoke-WebRequest -Uri 'https://raw.githubusercontent.com/TRXSH04/dotfiles/main/install.ps1' -OutFile $tmp -UseBasicParsing
        & $tmp -Check
    } finally {
        if (Test-Path -LiteralPath $tmp) {
            Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue
        }
    }
}

# 7b. Dotfiles Drift Check (vergleicht Repo-Templates mit Live-Configs)
function dot-diff {
    param(
        [switch]$ShowLines,
        [switch]$Toast
    )
    $localInstaller = Join-Path $HOME 'dotfiles\install.ps1'
    if (-not (Test-Path -LiteralPath $localInstaller)) {
        Write-Host "Dotfiles repo not found at $HOME\dotfiles." -ForegroundColor Yellow
        return
    }
    $params = @{ Diff = $true }
    if ($ShowLines) { $params['Toast'] = $false }
    if ($Toast) { $params['Toast'] = $true }
    & $localInstaller @params
}

# 8. Dotfiles aktualisieren & Configs neu ausrollen (ohne Apps, ausser -InstallApps)
function update-dots {
    param(
        [string[]]$Only,
        [switch]$InstallApps
    )
    $repoDir = Join-Path $HOME 'dotfiles'
    $localInstaller = Join-Path $repoDir 'install.ps1'
    if ((Get-Command git -ErrorAction SilentlyContinue) -and (Test-Path -LiteralPath (Join-Path $repoDir '.git')) -and (Test-Path -LiteralPath $localInstaller)) {
        $dirty = @(git -C $repoDir status --porcelain 2>$null | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
        if ($dirty.Count -gt 0) {
            Write-Host "Local changes detected in $repoDir -- skipping git pull so nothing is overwritten." -ForegroundColor Yellow
            Write-Host "Commit/stash them or run sync-dots first." -ForegroundColor DarkGray
            return
        }
        Write-Host "Pulling latest dotfiles..." -ForegroundColor Cyan
        git -C $repoDir pull --ff-only
        if ($LASTEXITCODE -ne 0) {
            Write-Host "git pull --ff-only failed." -ForegroundColor Red
            return
        }
        $params = @{}
        if (-not $InstallApps) { $params['SkipApps'] = $true }
        if ($Only -and $Only.Count -gt 0) { $params['Only'] = $Only }
        & $localInstaller @params
        return
    }
    $tmp = Join-Path $env:TEMP ("trxsh04-update-" + [guid]::NewGuid().ToString('N') + '.ps1')
    try {
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
        Invoke-WebRequest -Uri 'https://raw.githubusercontent.com/TRXSH04/dotfiles/main/install.ps1' -OutFile $tmp -UseBasicParsing
        $params = @{}
        if (-not $InstallApps) { $params['SkipApps'] = $true }
        if ($Only -and $Only.Count -gt 0) { $params['Only'] = $Only }
        & $tmp @params
    } finally {
        if (Test-Path -LiteralPath $tmp) {
            Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue
        }
    }
}

# 9. Dotfiles Rollback (stellt ein Backup aus ~/.dotfiles-backup wieder her)
function restore-dots {
    param([string]$BackupId = '')
    $localInstaller = Join-Path $HOME 'dotfiles\install.ps1'
    $params = @{ Rollback = $true }
    if (-not [string]::IsNullOrWhiteSpace($BackupId)) { $params['BackupId'] = $BackupId }
    if (Test-Path -LiteralPath $localInstaller) {
        & $localInstaller @params
        return
    }
    $tmp = Join-Path $env:TEMP ("trxsh04-rollback-" + [guid]::NewGuid().ToString('N') + '.ps1')
    try {
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
        Invoke-WebRequest -Uri 'https://raw.githubusercontent.com/TRXSH04/dotfiles/main/install.ps1' -OutFile $tmp -UseBasicParsing
        & $tmp @params
    } finally {
        if (Test-Path -LiteralPath $tmp) {
            Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue
        }
    }
}

# 10. Theme Switcher (Palette auf GlazeWM, YASB, Terminal, OMP & FZF anwenden)
function set-theme {
    param(
        [Parameter(Position = 0)][string]$Name = '',
        [switch]$List,
        [switch]$FromWallpaper
    )
    $themeScript = Join-Path $HOME 'dotfiles\scripts\theme.ps1'
    if (-not (Test-Path -LiteralPath $themeScript)) {
        Write-Host "Theme script not found at $themeScript." -ForegroundColor Yellow
        return
    }
    if ($List) {
        & $themeScript -List
    } elseif ($FromWallpaper) {
        & $themeScript -FromWallpaper
    } else {
        & $themeScript -Name $Name
        Update-FzfThemeOpts
    }
}

# 11. Wallpaper setzen + GlazeWM/YASB Akzent automatisch anpassen
function set-wall {
    param([Parameter(Position = 0)][string]$File = '')
    $wpDir = Join-Path $HOME 'Wallpapers'
    if (-not (Test-Path -LiteralPath $wpDir)) {
        Write-Host "Wallpapers folder not found at $wpDir." -ForegroundColor Yellow
        return
    }
    $exts = @('.jpg', '.jpeg', '.png', '.webp', '.bmp')
    if ([string]::IsNullOrWhiteSpace($File)) {
        $chosen = Get-ChildItem -LiteralPath $wpDir -File |
            Where-Object { $exts -contains $_.Extension.ToLowerInvariant() } |
            Get-Random
    } elseif (Test-Path -LiteralPath $File) {
        $chosen = Get-Item -LiteralPath $File
    } else {
        $chosen = Get-ChildItem -LiteralPath $wpDir -File |
            Where-Object { ($exts -contains $_.Extension.ToLowerInvariant()) -and ($_.Name -like "*$File*") } |
            Select-Object -First 1
    }
    if ($null -eq $chosen) {
        Write-Host "No matching wallpaper found." -ForegroundColor Yellow
        return
    }
    Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public class WallpaperNative {
    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    public static extern int SystemParametersInfo(int uAction, int uParam, string lpvParam, int fuWinIni);
}
"@ -ErrorAction SilentlyContinue
    [void][WallpaperNative]::SystemParametersInfo(20, 0, $chosen.FullName, 3)
    Write-Host "Set wallpaper: $($chosen.Name)" -ForegroundColor Cyan
    $themeScript = Join-Path $HOME 'dotfiles\scripts\theme.ps1'
    if (Test-Path -LiteralPath $themeScript) {
        & $themeScript -FromWallpaper -WallpaperPath $chosen.FullName
    }
}

# 12. Focus / Zen Mode umschalten
function focus-mode {
    $fm = Join-Path $HOME '.config\yasb\scripts\focus_mode.ps1'
    if (-not (Test-Path -LiteralPath $fm)) {
        $fm = Join-Path $HOME 'dotfiles\yasb\scripts\focus_mode.ps1'
    }
    if (Test-Path -LiteralPath $fm) {
        & $fm
    } else {
        Write-Host "focus_mode.ps1 not found." -ForegroundColor Yellow
    }
}
