<#
.SYNOPSIS
    Interactive installer for TRXSH04 Windows dotfiles.
.DESCRIPTION
    Supports both local execution (.\install.ps1) and remote one-liner execution:
      irm https://raw.githubusercontent.com/TRXSH04/dotfiles/main/install.ps1 | iex

    Installs selected apps/fonts (optional), backs up existing configs, and deploys
    GlazeWM (with GlazeTiler), YASB (with Python/PyQt6), Everything (wired to
    Flow Launcher's Path & Content search), Flow Launcher, PowerShell 7 + Oh My Posh,
    Windows Terminal, Fastfetch (Pond butterfly), btop (terminal theme), Windhawk
    mod settings, Spicetify, Wallpapers, optional Zen Browser (customizations only -
    no pins, tabs, or personal data), optional Google Antigravity, optional Argus
    (Task Manager), optional ZapFast (WhatsApp), optional Clean Taskbar,
    and optional Windows UI Tweaks
    with automatic path templating for the current Windows user.
    Compatible with Windows PowerShell 5.1 and PowerShell 7+.
.PARAMETER All
    Non-interactive mode: select all 17 components (and install apps unless -SkipApps is set).
.PARAMETER Only
    Non-interactive mode: install only the specified components
    (glazewm, yasb, flow-launcher, everything, powershell, windows-terminal, fastfetch, btop, windhawk, spicetify, wallpapers, zen, antigravity, argus, zapfast, taskbar, ui-tweaks).
.PARAMETER InstallApps
    Enable installing missing apps and fonts.
.PARAMETER SkipApps
    Skip installing missing apps and fonts.
.PARAMETER NoBackup
    Do not back up existing configuration files before overwriting.
.PARAMETER Check
    Run a fast local health check (dot-doctor) without modifying files or downloading the repo.
.PARAMETER Rollback
    Restore a previous backup from ~/.dotfiles-backup (no downloads required).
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
    [switch]$Rollback,
    [string]$BackupId = ''
)

$ErrorActionPreference = 'Stop'

$RepoZipUrl = 'https://github.com/TRXSH04/dotfiles/archive/refs/heads/main.zip'
$Utf8NoBom = New-Object System.Text.UTF8Encoding($false)
$UserProfile = $env:USERPROFILE.TrimEnd('\')
$UserProfileSlash = $UserProfile -replace '\\', '/'
$AppData = $env:APPDATA.TrimEnd('\')
$Timestamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$BackupRoot = Join-Path $UserProfile ".dotfiles-backup\$Timestamp"
$ValidComponents = @('glazewm', 'yasb', 'flow-launcher', 'everything', 'powershell', 'windows-terminal', 'fastfetch', 'btop', 'windhawk', 'spicetify', 'wallpapers', 'zen', 'antigravity', 'argus', 'zapfast', 'taskbar', 'ui-tweaks')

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

function ConvertFrom-JsonArray {
    param([Parameter(Mandatory = $true)][string]$JsonText)
    $parsed = $JsonText | ConvertFrom-Json
    if ($null -eq $parsed) { return @() }
    if ($parsed -is [System.Array]) {
        return $parsed
    }
    return ,@($parsed)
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

    $isDir = Test-Path -LiteralPath $TargetPath -PathType Container
    if ($isDir) {
        if (Test-Path -LiteralPath $dest) {
            Remove-Item -LiteralPath $dest -Recurse -Force
        }
        Copy-Item -LiteralPath $TargetPath -Destination $dest -Recurse -Force
    } else {
        Copy-Item -LiteralPath $TargetPath -Destination $dest -Force
    }

    # Record exact target path in manifest.json so -Rollback restores verbatim
    try {
        $manifestPath = Join-Path $BackupRoot 'manifest.json'
        $entries = New-Object System.Collections.Generic.List[object]
        if (Test-Path -LiteralPath $manifestPath) {
            $existing = @(ConvertFrom-JsonArray -JsonText (Read-Utf8Text -Path $manifestPath))
            foreach ($ex in $existing) {
                if ($null -ne $ex -and ([string]$ex.RelativeName) -ne $RelativeName) {
                    [void]$entries.Add($ex)
                }
            }
        }
        [void]$entries.Add([PSCustomObject]@{
            RelativeName = $RelativeName
            TargetPath   = $TargetPath
            IsDir        = [bool]$isDir
        })
        $json = ConvertTo-Json -InputObject @($entries.ToArray()) -Depth 5
        Write-Utf8NoBom -Path $manifestPath -Content $json
    } catch { }
}

function Test-RunStartupRegistered {
    param([Parameter(Mandatory = $true)][string]$Name)
    $hklmVal = Get-ItemProperty -Path 'HKLM:\Software\Microsoft\Windows\CurrentVersion\Run' -Name $Name -ErrorAction SilentlyContinue
    $hkcuVal = Get-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' -Name $Name -ErrorAction SilentlyContinue
    return (($null -ne $hklmVal) -or ($null -ne $hkcuVal))
}

function Register-RunStartup {
    param(
        [Parameter(Mandatory = $true)][string]$Name,
        [Parameter(Mandatory = $true)][string]$Command
    )
    if (Test-RunStartupRegistered -Name $Name) {
        return $false
    }
    try {
        $runKey = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'
        if (-not (Test-Path -LiteralPath $runKey)) {
            New-Item -Path $runKey -Force | Out-Null
        }
        Set-ItemProperty -Path $runKey -Name $Name -Value $Command -ErrorAction Stop
        return $true
    } catch {
        return $false
    }
}

function Find-PythonExe {
    $candidates = New-Object System.Collections.Generic.List[string]
    $cmd = Get-Command python.exe -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($null -ne $cmd -and -not [string]::IsNullOrWhiteSpace($cmd.Source)) {
        [void]$candidates.Add($cmd.Source)
    }
    $localPy = Join-Path $env:LOCALAPPDATA 'Python\bin\python.exe'
    if (Test-Path -LiteralPath $localPy) {
        [void]$candidates.Add($localPy)
    }
    $progPyDir = Join-Path $env:LOCALAPPDATA 'Programs\Python'
    if (Test-Path -LiteralPath $progPyDir) {
        $progPy = @(Get-ChildItem -LiteralPath $progPyDir -Directory -Filter 'Python3*' -ErrorAction SilentlyContinue |
            Sort-Object Name -Descending)
        foreach ($d in $progPy) {
            $exe = Join-Path $d.FullName 'python.exe'
            if (Test-Path -LiteralPath $exe) {
                [void]$candidates.Add($exe)
            }
        }
    }

    foreach ($p in $candidates) {
        if (-not (Test-Path -LiteralPath $p)) { continue }
        if ($p -match '(?i)\\Microsoft\\WindowsApps\\python\.exe$') { continue }
        $prev = $ErrorActionPreference
        $ErrorActionPreference = 'Continue'
        try {
            & $p --version 2>$null | Out-Null
            if ($LASTEXITCODE -eq 0) {
                return $p
            }
        } catch {
            continue
        } finally {
            $ErrorActionPreference = $prev
        }
    }
    return $null
}

function Detect-PythonwPath {
    $pyExe = Find-PythonExe
    if ($null -ne $pyExe) {
        $sibPyw = Join-Path (Split-Path -Path $pyExe -Parent) 'pythonw.exe'
        if (Test-Path -LiteralPath $sibPyw) {
            return ($sibPyw -replace '\\', '/')
        }
    }
    $localPy = Join-Path $env:LOCALAPPDATA 'Python\bin\pythonw.exe'
    if (Test-Path -LiteralPath $localPy) {
        return ($localPy -replace '\\', '/')
    }
    $cmd = Get-Command pythonw.exe -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($null -ne $cmd -and -not [string]::IsNullOrWhiteSpace($cmd.Source)) {
        if ($cmd.Source -notmatch '(?i)\\Microsoft\\WindowsApps\\pythonw\.exe$') {
            return ($cmd.Source -replace '\\', '/')
        }
    }
    return "$UserProfileSlash/AppData/Local/Python/bin/pythonw.exe"
}

function Find-CargoExe {
    $cmd = Get-Command cargo.exe -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($null -ne $cmd -and -not [string]::IsNullOrWhiteSpace($cmd.Source)) {
        return $cmd.Source
    }
    $fallback = Join-Path $UserProfile '.cargo\bin\cargo.exe'
    if (Test-Path -LiteralPath $fallback) {
        return $fallback
    }
    return $null
}

function Find-OhMyPoshExe {
    $cmd = Get-Command oh-my-posh -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($null -ne $cmd -and -not [string]::IsNullOrWhiteSpace($cmd.Source)) {
        return $cmd.Source
    }
    $candidates = @(
        (Join-Path $env:LOCALAPPDATA 'Programs\oh-my-posh\bin\oh-my-posh.exe'),
        (Join-Path $env:LOCALAPPDATA 'Microsoft\WindowsApps\oh-my-posh.exe')
    )
    foreach ($p in $candidates) {
        if (-not [string]::IsNullOrWhiteSpace($p) -and (Test-Path -LiteralPath $p)) {
            return $p
        }
    }
    return $null
}

function Find-PwshExe {
    $pfPwsh = Join-Path $env:ProgramFiles 'PowerShell\7\pwsh.exe'
    if (-not [string]::IsNullOrWhiteSpace($pfPwsh) -and (Test-Path -LiteralPath $pfPwsh)) {
        return $pfPwsh
    }
    $cmd = Get-Command pwsh.exe -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($null -ne $cmd -and -not [string]::IsNullOrWhiteSpace($cmd.Source)) {
        return $cmd.Source
    }
    $candidates = @(
        (Join-Path $env:LOCALAPPDATA 'Microsoft\WindowsApps\Microsoft.PowerShell_8wekyb3d8bbwe\pwsh.exe'),
        (Join-Path $env:LOCALAPPDATA 'Microsoft\WindowsApps\pwsh.exe')
    )
    foreach ($p in $candidates) {
        if (-not [string]::IsNullOrWhiteSpace($p) -and (Test-Path -LiteralPath $p)) {
            return $p
        }
    }
    return $null
}

function Find-ZenExe {
    $candidates = @(
        (Join-Path $env:ProgramFiles 'Zen Browser\zen.exe'),
        (Join-Path $env:LOCALAPPDATA 'Zen Browser\zen.exe'),
        (Join-Path $env:LOCALAPPDATA 'Programs\Zen Browser\zen.exe')
    )
    if (-not [string]::IsNullOrWhiteSpace(${env:ProgramFiles(x86)})) {
        $candidates += (Join-Path ${env:ProgramFiles(x86)} 'Zen Browser\zen.exe')
    }
    foreach ($p in $candidates) {
        if (-not [string]::IsNullOrWhiteSpace($p) -and (Test-Path -LiteralPath $p)) {
            return $p
        }
    }
    $cmd = Get-Command zen.exe -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($null -ne $cmd -and -not [string]::IsNullOrWhiteSpace($cmd.Source)) {
        return $cmd.Source
    }
    return $null
}

function Find-ZenProfileDir {
    $zenRoot = Join-Path $AppData 'zen'
    $profilesIni = Join-Path $zenRoot 'profiles.ini'
    if (Test-Path -LiteralPath $profilesIni) {
        $iniLines = [System.IO.File]::ReadAllLines($profilesIni, [System.Text.Encoding]::UTF8)
        $section = ''
        $installDefault = $null
        $profilePath = $null
        $profileIsRel = $true
        $profileIsDefault = $false
        $defaultProfilePath = $null
        $firstProfilePath = $null

        foreach ($rawLine in $iniLines) {
            $line = $rawLine.Trim()
            if ($line -match '^\[(.+)\]$') {
                if (-not [string]::IsNullOrWhiteSpace($profilePath)) {
                    $resolvedPath = if ($profileIsRel) {
                        Join-Path $zenRoot ($profilePath -replace '/', '\')
                    } else {
                        $profilePath
                    }
                    if ($null -eq $firstProfilePath) {
                        $firstProfilePath = $resolvedPath
                    }
                    if ($profileIsDefault -and $null -eq $defaultProfilePath) {
                        $defaultProfilePath = $resolvedPath
                    }
                }
                $section = $Matches[1]
                $profilePath = $null
                $profileIsRel = $true
                $profileIsDefault = $false
                continue
            }
            if ($section -like 'Install*' -and $line -match '^Default=(.+)$') {
                if ($null -eq $installDefault) {
                    $installDefault = Join-Path $zenRoot ($Matches[1].Trim() -replace '/', '\')
                }
            } elseif ($section -like 'Profile*') {
                if ($line -match '^Path=(.+)$') {
                    $profilePath = $Matches[1].Trim()
                } elseif ($line -match '^IsRelative=(\d+)$') {
                    $profileIsRel = ($Matches[1] -eq '1')
                } elseif ($line -match '^Default=1$') {
                    $profileIsDefault = $true
                }
            }
        }
        if (-not [string]::IsNullOrWhiteSpace($profilePath)) {
            $resolvedPath = if ($profileIsRel) {
                Join-Path $zenRoot ($profilePath -replace '/', '\')
            } else {
                $profilePath
            }
            if ($null -eq $firstProfilePath) {
                $firstProfilePath = $resolvedPath
            }
            if ($profileIsDefault -and $null -eq $defaultProfilePath) {
                $defaultProfilePath = $resolvedPath
            }
        }

        if ($null -ne $installDefault -and (Test-Path -LiteralPath $installDefault)) {
            return $installDefault
        }
        if ($null -ne $defaultProfilePath -and (Test-Path -LiteralPath (Join-Path $defaultProfilePath 'prefs.js'))) {
            return $defaultProfilePath
        }
        if ($null -ne $firstProfilePath -and (Test-Path -LiteralPath (Join-Path $firstProfilePath 'prefs.js'))) {
            return $firstProfilePath
        }
    }

    $profilesDir = Join-Path $zenRoot 'Profiles'
    if (Test-Path -LiteralPath $profilesDir) {
        $withPrefs = @(Get-ChildItem -LiteralPath $profilesDir -Directory -ErrorAction SilentlyContinue |
            Where-Object { Test-Path -LiteralPath (Join-Path $_.FullName 'prefs.js') } |
            Sort-Object { (Get-Item -LiteralPath (Join-Path $_.FullName 'prefs.js')).LastWriteTime } -Descending)
        if ($withPrefs.Count -gt 0) {
            return $withPrefs[0].FullName
        }
    }
    return $null
}

function Find-BtopConfigDir {
    $scoopPersist = Join-Path $UserProfile 'scoop\persist\btop'
    if (Test-Path -LiteralPath $scoopPersist) {
        return $scoopPersist
    }
    $scoopCurrent = Join-Path $UserProfile 'scoop\apps\btop\current'
    if (Test-Path -LiteralPath $scoopCurrent) {
        return $scoopCurrent
    }
    $wingetRoots = @(
        (Join-Path $env:LOCALAPPDATA 'Microsoft\WinGet\Packages'),
        (Join-Path $env:ProgramFiles 'WinGet\Packages')
    )
    foreach ($wingetPkgs in $wingetRoots) {
        if (-not [string]::IsNullOrWhiteSpace($wingetPkgs) -and (Test-Path -LiteralPath $wingetPkgs)) {
            $exe = Get-ChildItem -LiteralPath $wingetPkgs -Directory -Filter 'aristocratos.btop4win*' -ErrorAction SilentlyContinue |
                ForEach-Object { Get-ChildItem -LiteralPath $_.FullName -Recurse -File -Include 'btop4win.exe', 'btop.exe' -ErrorAction SilentlyContinue } |
                Select-Object -First 1
            if ($null -ne $exe) {
                return $exe.DirectoryName
            }
        }
    }
    foreach ($cmdName in @('btop4win.exe', 'btop.exe')) {
        $cmd = Get-Command $cmdName -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($null -ne $cmd -and -not [string]::IsNullOrWhiteSpace($cmd.Source)) {
            $dir = Split-Path -Path $cmd.Source -Parent
            if ($dir -notmatch '(?i)(scoop\\shims|WinGet\\Links)$') {
                return $dir
            }
            try {
                $item = Get-Item -LiteralPath $cmd.Source -ErrorAction Stop
                if ($null -ne $item.Target -and @($item.Target).Count -gt 0) {
                    $resolved = [string](@($item.Target)[0])
                    if (Test-Path -LiteralPath $resolved) {
                        return (Split-Path -Path $resolved -Parent)
                    }
                }
            } catch {
                continue
            }
        }
    }
    return $null
}

function Find-SpicetifyExe {
    $cmd = Get-Command spicetify -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($null -ne $cmd -and -not [string]::IsNullOrWhiteSpace($cmd.Source)) {
        return $cmd.Source
    }
    $candidates = @(
        (Join-Path $env:LOCALAPPDATA 'spicetify\spicetify.exe'),
        (Join-Path $UserProfile 'spicetify-cli\spicetify.exe')
    )
    foreach ($p in $candidates) {
        if (-not [string]::IsNullOrWhiteSpace($p) -and (Test-Path -LiteralPath $p)) {
            return $p
        }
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

function Find-FlowLauncherExe {
    $flRoot = Join-Path $env:LOCALAPPDATA 'FlowLauncher'
    $direct = Join-Path $flRoot 'Flow.Launcher.exe'
    if (Test-Path -LiteralPath $direct) {
        return $direct
    }
    if (Test-Path -LiteralPath $flRoot) {
        $appDirs = @(Get-ChildItem -LiteralPath $flRoot -Directory -Filter 'app-*' -ErrorAction SilentlyContinue | Sort-Object Name -Descending)
        foreach ($d in $appDirs) {
            $exe = Join-Path $d.FullName 'Flow.Launcher.exe'
            if (Test-Path -LiteralPath $exe) {
                return $exe
            }
        }
    }
    $cmd = Get-Command Flow.Launcher.exe -ErrorAction SilentlyContinue | Select-Object -First 1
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

function Test-CanUseTui {
    try {
        return ((-not [Console]::IsOutputRedirected) -and (-not [Console]::IsInputRedirected))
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
            if ($FinishLine -and $pct -ge 100) {
                $pct = 99
            }
            Show-PacmanBar -Label $Label -Percent $pct -Frame $i
            if ($i -lt $Steps) {
                Start-Sleep -Milliseconds $DelayMs
            }
        }
        if ($FinishLine) {
            Show-PacmanBar -Label $Label -Percent $ToPercent -Done
        } else {
            Write-Host ""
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
    $pyExe = Find-PythonExe
    if ($null -eq $pyExe) {
        return $false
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

function Install-PyQt6 {
    param([System.Collections.ArrayList]$Summary)
    if (Test-PyQt6Installed) {
        Write-Host "  [SKIP] PyQt6 is already installed." -ForegroundColor DarkGray
        [void]$Summary.Add("[SKIP] PyQt6 already installed.")
        return
    }
    $pyExe = Find-PythonExe
    if ($null -eq $pyExe) {
        Install-WingetPackage -Id 'Python.Python.3.13' -Label 'Python 3.13 (for YASB Antigravity widget)' -Summary $Summary
        $pyExe = Find-PythonExe
    }
    if ($null -ne $pyExe) {
        Write-Host "  [INSTALL] Installing PyQt6 via pip..." -ForegroundColor Cyan
        $prev = $ErrorActionPreference
        $ErrorActionPreference = 'Continue'
        try {
            & $pyExe -m pip install --quiet PyQt6
            if ($LASTEXITCODE -eq 0) {
                [void]$Summary.Add("[OK] Installed PyQt6 via pip.")
            } else {
                [void]$Summary.Add("[WARN] 'pip install PyQt6' exited with code $LASTEXITCODE.")
            }
        } catch {
            [void]$Summary.Add("[WARN] Failed to install PyQt6: $($_.Exception.Message)")
        } finally {
            $ErrorActionPreference = $prev
        }
    } else {
        [void]$Summary.Add("[INFO] Restart terminal after Python setup and run: pip install PyQt6")
    }
}

function Install-GlazeTiler {
    param([System.Collections.ArrayList]$Summary)
    $gtCmd = Get-Command glazetiler.exe -ErrorAction SilentlyContinue | Select-Object -First 1
    $gtCargo = Join-Path $UserProfile '.cargo\bin\glazetiler.exe'
    if (($null -ne $gtCmd) -or (Test-Path -LiteralPath $gtCargo)) {
        Write-Host "  [SKIP] GlazeTiler is already installed." -ForegroundColor DarkGray
        [void]$Summary.Add("[SKIP] GlazeTiler already installed.")
        return
    }
    $cargoExe = Find-CargoExe
    if ($null -eq $cargoExe) {
        Install-WingetPackage -Id 'Rustlang.Rustup' -Label 'Rustup (for GlazeTiler)' -Summary $Summary
        $cargoExe = Find-CargoExe
    }
    if ($null -ne $cargoExe) {
        Write-Host "  [INSTALL] Building/installing GlazeTiler via cargo..." -ForegroundColor Cyan
        $prev = $ErrorActionPreference
        $ErrorActionPreference = 'Continue'
        try {
            & $cargoExe install --git https://github.com/Dutch-Raptor/glazetiler.git
            if ($LASTEXITCODE -eq 0) {
                [void]$Summary.Add("[OK] Installed GlazeTiler via cargo.")
            } else {
                [void]$Summary.Add("[WARN] 'cargo install glazetiler' exited with code $LASTEXITCODE.")
            }
        } catch {
            [void]$Summary.Add("[WARN] Failed to install GlazeTiler: $($_.Exception.Message)")
        } finally {
            $ErrorActionPreference = $prev
        }
    } else {
        [void]$Summary.Add("[INFO] Restart terminal after Rustup setup and run: cargo install --git https://github.com/Dutch-Raptor/glazetiler.git")
    }
}

function Install-PSFzfModule {
    param([System.Collections.ArrayList]$Summary)
    $ps7ModDir = Join-Path $UserProfile 'Documents\PowerShell\Modules\PSFzf'
    if ((Test-Path -LiteralPath $ps7ModDir) -or ($null -ne (Get-Module -ListAvailable -Name PSFzf -ErrorAction SilentlyContinue))) {
        Write-Host "  [SKIP] PSFzf module is already installed." -ForegroundColor DarkGray
        [void]$Summary.Add("[SKIP] PSFzf module already installed.")
        return
    }
    Write-Host "  [INSTALL] Installing PSFzf PowerShell module..." -ForegroundColor Cyan
    $pwshExe = Find-PwshExe
    $prev = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
        if ($null -ne $pwshExe) {
            & $pwshExe -NoProfile -NonInteractive -Command "[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12; `$ConfirmPreference = 'None'; Install-Module -Name PSFzf -Scope CurrentUser -Force -AllowClobber -Confirm:`$false -ErrorAction Stop"
            $modCode = $LASTEXITCODE
        } else {
            $oldConfirm = $ConfirmPreference
            $ConfirmPreference = 'None'
            try {
                if ($null -eq (Get-PackageProvider -Name NuGet -ListAvailable -ErrorAction SilentlyContinue)) {
                    Install-PackageProvider -Name NuGet -MinimumVersion 2.8.5.201 -Scope CurrentUser -Force -Confirm:$false | Out-Null
                }
                Install-Module -Name PSFzf -Scope CurrentUser -Force -AllowClobber -Confirm:$false -ErrorAction Stop
                $modCode = 0
            } finally {
                $ConfirmPreference = $oldConfirm
            }
        }
        if ($modCode -eq 0) {
            [void]$Summary.Add("[OK] Installed PSFzf module.")
        } else {
            [void]$Summary.Add("[WARN] PSFzf install exited with code $modCode.")
        }
    } catch {
        Write-Warning "PSFzf installation encountered an error: $($_.Exception.Message)"
        [void]$Summary.Add("[WARN] PSFzf install failed: $($_.Exception.Message)")
    } finally {
        $ErrorActionPreference = $prev
    }
}

function Add-NextStep {
    param(
        [Parameter(Mandatory = $true)][AllowEmptyCollection()][System.Collections.ArrayList]$List,
        [Parameter(Mandatory = $true)][string]$Title,
        [Parameter(Mandatory = $true)][string]$Detail,
        [string]$Command = '',
        [switch]$Optional
    )
    [void]$List.Add([PSCustomObject]@{
        Title    = $Title
        Detail   = $Detail
        Command  = $Command
        Optional = [bool]$Optional
    })
}

function Expand-Placeholders {
    param(
        [Parameter(Mandatory = $true)][string]$Content,
        [Parameter(Mandatory = $true)][string]$PythonwPath
    )
    $userProfileJson = $UserProfile.Replace('\', '\\')
    $result = $Content.Replace('{{PYTHONW_PATH}}', $PythonwPath)
    $result = $result.Replace('{{USERPROFILE_SLASH}}', $UserProfileSlash)
    $result = $result.Replace('{{USERPROFILE_JSON}}', $userProfileJson)
    $result = $result.Replace('{{APPDATA}}', $AppData)
    return $result
}

function Test-IsAdmin {
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = New-Object Security.Principal.WindowsPrincipal($identity)
    return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Copy-DirContentsSafe {
    param(
        [Parameter(Mandatory = $true)][string]$SourceDir,
        [Parameter(Mandatory = $true)][string]$DestinationDir
    )
    Ensure-Dir -Path $DestinationDir
    foreach ($entry in @(Get-ChildItem -LiteralPath $SourceDir -Force -ErrorAction SilentlyContinue)) {
        Copy-Item -LiteralPath $entry.FullName -Destination $DestinationDir -Recurse -Force -ErrorAction Stop
    }
}

function Test-AntigravityInstalled {
    return (
        (Test-Path -LiteralPath (Join-Path $env:LOCALAPPDATA 'Programs\Antigravity\Antigravity.exe')) -or
        (Test-Path -LiteralPath (Join-Path $env:LOCALAPPDATA 'agy\bin\agy.exe')) -or
        ($null -ne (Get-Command agy -ErrorAction SilentlyContinue | Select-Object -First 1))
    )
}

function Test-ZapFastInstalled {
    return (
        (Test-Path -LiteralPath (Join-Path $env:LOCALAPPDATA 'Programs\ZapFast\zapfast.exe')) -or
        (Test-Path -LiteralPath (Join-Path $env:ProgramFiles 'ZapFast\zapfast.exe')) -or
        ($null -ne (Get-Command zapfast.exe -ErrorAction SilentlyContinue | Select-Object -First 1))
    )
}

function Get-MissingFlowLauncherPlugins {
    param(
        [Parameter(Mandatory = $true)][string]$PluginsManifestPath,
        [Parameter(Mandatory = $true)][string]$FlowDstDir
    )
    if (-not (Test-Path -LiteralPath $PluginsManifestPath)) { return @() }
    $pluginList = @(ConvertFrom-JsonArray -JsonText (Read-Utf8Text -Path $PluginsManifestPath))
    if ($pluginList.Count -eq 0) { return @() }

    $dstPluginsRoot = Join-Path $FlowDstDir 'Plugins'
    $installedIds = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
    if (Test-Path -LiteralPath $dstPluginsRoot) {
        foreach ($pDir in @(Get-ChildItem -LiteralPath $dstPluginsRoot -Directory -ErrorAction SilentlyContinue)) {
            $metaPath = Join-Path $pDir.FullName 'plugin.json'
            if (Test-Path -LiteralPath $metaPath) {
                try {
                    $meta = (Read-Utf8Text -Path $metaPath) | ConvertFrom-Json
                    if (-not [string]::IsNullOrWhiteSpace($meta.ID)) {
                        [void]$installedIds.Add([string]$meta.ID)
                    }
                } catch { }
            }
        }
    }

    return @($pluginList | Where-Object { -not $installedIds.Contains([string]$_.ID) })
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
    $prev = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        $output = winget list --id $Id -e --accept-source-agreements 2>$null
        return ($LASTEXITCODE -eq 0 -and ($output -join "`n") -match [regex]::Escape($Id))
    } catch {
        return $false
    } finally {
        $ErrorActionPreference = $prev
    }
}

function Refresh-SessionPath {
    $seen = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
    $parts = New-Object System.Collections.Generic.List[string]
    $rawSources = @(
        [Environment]::GetEnvironmentVariable('Path', 'Machine'),
        [Environment]::GetEnvironmentVariable('Path', 'User'),
        $env:PATH,
        (Join-Path $UserProfile '.cargo\bin'),
        (Join-Path $env:LOCALAPPDATA 'Python\bin'),
        (Join-Path $env:LOCALAPPDATA 'Programs\oh-my-posh\bin'),
        (Join-Path $env:LOCALAPPDATA 'spicetify'),
        (Join-Path $env:LOCALAPPDATA 'Microsoft\WindowsApps'),
        (Join-Path $env:LOCALAPPDATA 'Microsoft\WinGet\Links'),
        (Join-Path $env:ProgramFiles 'WinGet\Links')
    )
    foreach ($src in $rawSources) {
        if ([string]::IsNullOrWhiteSpace($src)) { continue }
        foreach ($entry in ($src -split ';')) {
            $trimmed = $entry.Trim().TrimEnd('\')
            if ([string]::IsNullOrWhiteSpace($trimmed)) { continue }
            if ($seen.Add($trimmed)) {
                [void]$parts.Add($trimmed)
            }
        }
    }
    $env:PATH = $parts -join ';'
}

function Install-WingetPackage {
    param(
        [Parameter(Mandatory = $true)][string]$Id,
        [Parameter(Mandatory = $true)][string]$Label,
        [System.Collections.ArrayList]$Summary,
        [switch]$SkipInstalledCheck
    )
    if (-not (Get-Command winget -ErrorAction SilentlyContinue)) {
        [void]$Summary.Add("[WARN] winget not found; skipped installing $Label ($Id).")
        return
    }
    if ((-not $SkipInstalledCheck) -and (Test-WingetPackageInstalled -Id $Id)) {
        Write-Host "  [SKIP] $Label is already installed." -ForegroundColor DarkGray
        [void]$Summary.Add("[SKIP] $Label already installed.")
        return
    }
    Write-Host "  [INSTALL] Installing $Label ($Id)..." -ForegroundColor Cyan
    $prev = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        winget install --id $Id -e --accept-source-agreements --accept-package-agreements
        $wgCode = $LASTEXITCODE
        if ($wgCode -eq 0) {
            Refresh-SessionPath
            [void]$Summary.Add("[OK] Installed $Label ($Id).")
        } elseif ($wgCode -eq -1978335189) {
            Write-Host "  [SKIP] $Label is already installed and up to date." -ForegroundColor DarkGray
            [void]$Summary.Add("[SKIP] $Label already installed (up to date).")
        } elseif ($wgCode -eq -1978335146) {
            Write-Host "  [SKIP] $Label installer cannot run as Administrator (run 'winget install --id $Id -e' in a normal terminal)." -ForegroundColor Yellow
            [void]$Summary.Add("[INFO] $Label cannot run as Administrator; run 'winget install --id $Id -e' in a non-admin terminal.")
        } elseif ($wgCode -eq -1978335107) {
            Write-Host "  [RETRY] Retrying $Label with --scope machine..." -ForegroundColor Yellow
            winget install --id $Id -e --scope machine --accept-source-agreements --accept-package-agreements
            $wgCode = $LASTEXITCODE
            if ($wgCode -eq 0) {
                Refresh-SessionPath
                [void]$Summary.Add("[OK] Installed $Label ($Id) [machine scope].")
            } elseif ($wgCode -eq -1978335189) {
                Write-Host "  [SKIP] $Label is already installed and up to date." -ForegroundColor DarkGray
                [void]$Summary.Add("[SKIP] $Label already installed (up to date).")
            } elseif ($wgCode -eq -1978335146) {
                Write-Host "  [SKIP] $Label installer cannot run as Administrator (run 'winget install --id $Id -e' in a normal terminal)." -ForegroundColor Yellow
                [void]$Summary.Add("[INFO] $Label cannot run as Administrator; run 'winget install --id $Id -e' in a non-admin terminal.")
            } elseif ($wgCode -eq -1978335107) {
                [void]$Summary.Add("[INFO] $Label is user-scoped; run 'winget install --id $Id -e' in a non-admin terminal.")
            } else {
                Write-Warning "Failed to install $Label ($Id) (exit code $wgCode)."
                [void]$Summary.Add("[WARN] Failed to install $Label ($Id) (exit code $wgCode).")
            }
        } else {
            Write-Warning "Failed to install $Label ($Id) (exit code $wgCode)."
            [void]$Summary.Add("[WARN] Failed to install $Label ($Id) (exit code $wgCode).")
        }
    } finally {
        $ErrorActionPreference = $prev
    }
}

function Install-ZapFast {
    param([System.Collections.ArrayList]$Summary)
    if (Test-ZapFastInstalled) {
        Write-Host "  [SKIP] ZapFast is already installed." -ForegroundColor DarkGray
        [void]$Summary.Add("[SKIP] ZapFast already installed.")
        return
    }

    Write-Host "  [INSTALL] Downloading latest ZapFast MSI from GitHub..." -ForegroundColor Cyan
    $msiPath = $null
    try {
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
        $rel = Invoke-RestMethod -Uri 'https://api.github.com/repos/crmne/zapfast/releases/latest' -Headers @{ 'User-Agent' = 'TRXSH04-dotfiles' } -UseBasicParsing
        $archPattern = if ($env:PROCESSOR_ARCHITECTURE -eq 'ARM64') { '*aarch64-pc-windows-msvc.msi' } else { '*x86_64-pc-windows-msvc.msi' }
        $asset = @($rel.assets | Where-Object { $_.name -like $archPattern }) | Select-Object -First 1
        if ($null -eq $asset) {
            throw "No matching Windows MSI asset found ($archPattern) in release $($rel.tag_name)."
        }
        $msiPath = Join-Path $env:TEMP $asset.name
        Invoke-WebRequest -Uri $asset.browser_download_url -OutFile $msiPath -Headers @{ 'User-Agent' = 'TRXSH04-dotfiles' } -UseBasicParsing
        Write-Host "  [INSTALL] Running ZapFast installer ($($rel.tag_name))..." -ForegroundColor Cyan
        $proc = Start-Process -FilePath 'msiexec.exe' -ArgumentList @('/i', ('"' + $msiPath + '"'), '/passive', '/norestart') -Wait -PassThru
        if ($proc.ExitCode -eq 0 -or $proc.ExitCode -eq 3010) {
            Refresh-SessionPath
            [void]$Summary.Add("[OK] Installed ZapFast $($rel.tag_name).")
        } else {
            Write-Warning "ZapFast MSI exited with code $($proc.ExitCode)."
            [void]$Summary.Add("[WARN] ZapFast MSI exited with code $($proc.ExitCode).")
        }
    } catch {
        Write-Warning "ZapFast installation failed: $($_.Exception.Message)"
        [void]$Summary.Add("[WARN] ZapFast install failed: $($_.Exception.Message)")
    } finally {
        if (-not [string]::IsNullOrWhiteSpace($msiPath) -and (Test-Path -LiteralPath $msiPath)) {
            Remove-Item -LiteralPath $msiPath -Force -ErrorAction SilentlyContinue
        }
    }
}

function Install-FlowLauncherPlugins {
    param(
        [Parameter(Mandatory = $true)][string]$PluginsManifestPath,
        [Parameter(Mandatory = $true)][string]$FlowDstDir,
        [System.Collections.ArrayList]$Summary
    )
    if (-not (Test-Path -LiteralPath $PluginsManifestPath)) { return @() }
    $pluginList = @(ConvertFrom-JsonArray -JsonText (Read-Utf8Text -Path $PluginsManifestPath))
    if ($pluginList.Count -eq 0) { return @() }

    $dstPluginsRoot = Join-Path $FlowDstDir 'Plugins'
    Ensure-Dir -Path $dstPluginsRoot

    $missing = @(Get-MissingFlowLauncherPlugins -PluginsManifestPath $PluginsManifestPath -FlowDstDir $FlowDstDir)
    if ($missing.Count -eq 0) {
        Write-Host "  [SKIP] All Flow Launcher plugins already installed." -ForegroundColor DarkGray
        [void]$Summary.Add("[SKIP] All $($pluginList.Count) Flow Launcher plugins already installed.")
        return @()
    }

    $remoteManifest = $null
    try {
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
        $manifestResp = Invoke-WebRequest -Uri 'https://raw.githubusercontent.com/Flow-Launcher/Flow.Launcher.PluginsManifest/main/plugins.json' -Headers @{ 'User-Agent' = 'TRXSH04-dotfiles' } -UseBasicParsing
        $remoteManifest = @(ConvertFrom-JsonArray -JsonText $manifestResp.Content)
    } catch {
        Write-Warning "Could not fetch Flow Launcher plugin manifest: $($_.Exception.Message)"
        return $missing
    }

    $failed = New-Object System.Collections.Generic.List[object]
    foreach ($pl in $missing) {
        $entry = $remoteManifest | Where-Object { [string]$_.ID -ieq [string]$pl.ID } | Select-Object -First 1
        if ($null -eq $entry -or [string]::IsNullOrWhiteSpace($entry.UrlDownload)) {
            [void]$failed.Add($pl)
            continue
        }
        $guid = [guid]::NewGuid().ToString('N')
        $tmpZip = Join-Path $env:TEMP "fl-plugin-$guid.zip"
        $tmpDir = Join-Path $env:TEMP "fl-plugin-$guid"
        try {
            Write-Host "  [INSTALL] Flow plugin: $($pl.Name)..." -ForegroundColor Cyan
            Invoke-WebRequest -Uri $entry.UrlDownload -OutFile $tmpZip -Headers @{ 'User-Agent' = 'TRXSH04-dotfiles' } -UseBasicParsing
            Expand-Archive -LiteralPath $tmpZip -DestinationPath $tmpDir -Force
            $pluginJson = Get-ChildItem -LiteralPath $tmpDir -Recurse -File -Filter 'plugin.json' -ErrorAction SilentlyContinue | Select-Object -First 1
            if ($null -eq $pluginJson) {
                throw "plugin.json not found in archive."
            }
            $srcFolder = $pluginJson.DirectoryName
            $safeName = ([string]$pl.Name -replace '[^A-Za-z0-9._-]', '_')
            $ver = if (-not [string]::IsNullOrWhiteSpace($entry.Version)) { [string]$entry.Version } else { [string]$pl.Version }
            $dstFolder = Join-Path $dstPluginsRoot "$safeName-$ver"
            if (Test-Path -LiteralPath $dstFolder) {
                Remove-Item -LiteralPath $dstFolder -Recurse -Force
            }
            Ensure-Dir -Path $dstFolder
            Copy-Item -Path (Join-Path $srcFolder '*') -Destination $dstFolder -Recurse -Force
            [void]$Summary.Add("[OK] Installed Flow Launcher plugin: $($pl.Name) (v$ver)")
        } catch {
            Write-Warning "Failed to auto-install Flow plugin '$($pl.Name)': $($_.Exception.Message)"
            [void]$failed.Add($pl)
        } finally {
            if (Test-Path -LiteralPath $tmpZip) { Remove-Item -LiteralPath $tmpZip -Force -ErrorAction SilentlyContinue }
            if (Test-Path -LiteralPath $tmpDir) { Remove-Item -LiteralPath $tmpDir -Recurse -Force -ErrorAction SilentlyContinue }
        }
    }
    return $failed.ToArray()
}

function Install-SpicetifyCli {
    param(
        [System.Collections.ArrayList]$Summary,
        [switch]$SkipUserPathUpdate
    )
    $spInstallDir = Join-Path $env:LOCALAPPDATA 'spicetify'
    $spExeDst = Join-Path $spInstallDir 'spicetify.exe'
    $marketplaceDir = Join-Path $AppData 'spicetify\CustomApps\marketplace'
    $marketplaceManifest = Join-Path $marketplaceDir 'manifest.json'
    $marketplaceThemeDir = Join-Path $AppData 'spicetify\Themes\marketplace'
    $marketplaceThemeIni = Join-Path $marketplaceThemeDir 'color.ini'

    $hasCli = $null -ne (Find-SpicetifyExe)
    $hasMarketplace = (Test-Path -LiteralPath $marketplaceManifest) -and (Test-Path -LiteralPath $marketplaceThemeIni)

    if ($hasCli -and $hasMarketplace) {
        Write-Host "  [SKIP] Spicetify CLI and Marketplace are already installed." -ForegroundColor DarkGray
        [void]$Summary.Add("[SKIP] Spicetify CLI and Marketplace already installed.")
        return
    }
    if (Test-IsAdmin) {
        Write-Host "  [SKIP] Spicetify CLI/Marketplace install skipped while running as Administrator (run in a normal terminal)." -ForegroundColor Yellow
        [void]$Summary.Add("[WARN] Spicetify CLI/Marketplace install skipped (running as Administrator).")
        return
    }

    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

    if (-not $hasCli) {
        $guid = [guid]::NewGuid().ToString('N')
        $tmpZip = Join-Path $env:TEMP "spicetify-cli-$guid.zip"
        try {
            Write-Host "  [INSTALL] Downloading latest Spicetify CLI from GitHub..." -ForegroundColor Cyan
            $rel = Invoke-RestMethod -Uri 'https://api.github.com/repos/spicetify/cli/releases/latest' -Headers @{ 'User-Agent' = 'TRXSH04-dotfiles' } -UseBasicParsing
            $archPattern = if ($env:PROCESSOR_ARCHITECTURE -eq 'ARM64') { '*windows-arm64.zip' } else { '*windows-x64.zip' }
            $asset = @($rel.assets | Where-Object { $_.name -like $archPattern }) | Select-Object -First 1
            if ($null -eq $asset -or [string]::IsNullOrWhiteSpace($asset.browser_download_url)) {
                throw "No matching Windows ZIP asset found ($archPattern) in release $($rel.tag_name)."
            }
            Invoke-WebRequest -Uri $asset.browser_download_url -OutFile $tmpZip -Headers @{ 'User-Agent' = 'TRXSH04-dotfiles' } -UseBasicParsing
            Ensure-Dir -Path $spInstallDir
            Expand-Archive -LiteralPath $tmpZip -DestinationPath $spInstallDir -Force
            if (-not (Test-Path -LiteralPath $spExeDst)) {
                $nestedExe = Get-ChildItem -LiteralPath $spInstallDir -Recurse -File -Filter 'spicetify.exe' -ErrorAction SilentlyContinue | Select-Object -First 1
                if ($null -ne $nestedExe) {
                    Copy-DirContentsSafe -SourceDir $nestedExe.DirectoryName -DestinationDir $spInstallDir
                }
            }
            if (-not (Test-Path -LiteralPath $spExeDst)) {
                throw "spicetify.exe was not found after extracting $($asset.name)."
            }
            if (-not $SkipUserPathUpdate) {
                $userPath = [Environment]::GetEnvironmentVariable('Path', 'User')
                $userEntries = @()
                if (-not [string]::IsNullOrWhiteSpace($userPath)) {
                    $userEntries = @($userPath -split ';' | ForEach-Object { $_.Trim().TrimEnd('\') } | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
                }
                $spNorm = $spInstallDir.TrimEnd('\')
                $alreadyOnPath = @($userEntries | Where-Object { $_ -ieq $spNorm }).Count -gt 0
                if (-not $alreadyOnPath) {
                    $newUserPath = if ($userEntries.Count -gt 0) { ($userEntries -join ';') + ';' + $spNorm } else { $spNorm }
                    [Environment]::SetEnvironmentVariable('Path', $newUserPath, 'User')
                }
                Refresh-SessionPath
            }
            Write-Host "  [OK] Installed Spicetify CLI ($($rel.tag_name)) -> $spInstallDir" -ForegroundColor Green
            [void]$Summary.Add("[OK] Installed Spicetify CLI ($($rel.tag_name)).")
        } catch {
            Write-Warning "Spicetify CLI installation encountered an error: $($_.Exception.Message)"
            [void]$Summary.Add("[WARN] Spicetify CLI install error: $($_.Exception.Message)")
        } finally {
            if (Test-Path -LiteralPath $tmpZip) {
                Remove-Item -LiteralPath $tmpZip -Force -ErrorAction SilentlyContinue
            }
        }
    } else {
        Write-Host "  [SKIP] Spicetify CLI is already installed." -ForegroundColor DarkGray
        [void]$Summary.Add("[SKIP] Spicetify CLI already installed.")
    }

    if (-not $hasMarketplace) {
        $guid = [guid]::NewGuid().ToString('N')
        $tmpZip = Join-Path $env:TEMP "spicetify-mp-$guid.zip"
        $tmpDir = Join-Path $env:TEMP "spicetify-mp-$guid"
        try {
            Write-Host "  [INSTALL] Downloading latest Spicetify Marketplace..." -ForegroundColor Cyan
            Invoke-WebRequest -Uri 'https://github.com/spicetify/marketplace/releases/latest/download/marketplace.zip' -OutFile $tmpZip -Headers @{ 'User-Agent' = 'TRXSH04-dotfiles' } -UseBasicParsing
            Expand-Archive -LiteralPath $tmpZip -DestinationPath $tmpDir -Force
            $manifestFile = Get-ChildItem -LiteralPath $tmpDir -Recurse -File -Filter 'manifest.json' -ErrorAction SilentlyContinue | Select-Object -First 1
            if ($null -eq $manifestFile) {
                throw "manifest.json not found in marketplace.zip."
            }
            if (Test-Path -LiteralPath $marketplaceDir) {
                Remove-Item -LiteralPath $marketplaceDir -Recurse -Force -ErrorAction SilentlyContinue
            }
            Copy-DirContentsSafe -SourceDir $manifestFile.DirectoryName -DestinationDir $marketplaceDir
            if (-not (Test-Path -LiteralPath $marketplaceThemeIni)) {
                Write-Utf8NoBom -Path $marketplaceThemeIni -Content "[Marketplace]`r`n"
            }
            Write-Host "  [OK] Installed Spicetify Marketplace -> $marketplaceDir" -ForegroundColor Green
            [void]$Summary.Add("[OK] Installed Spicetify Marketplace.")
        } catch {
            Write-Warning "Spicetify Marketplace installation encountered an error: $($_.Exception.Message)"
            [void]$Summary.Add("[WARN] Spicetify Marketplace install error: $($_.Exception.Message)")
        } finally {
            if (Test-Path -LiteralPath $tmpZip) {
                Remove-Item -LiteralPath $tmpZip -Force -ErrorAction SilentlyContinue
            }
            if (Test-Path -LiteralPath $tmpDir) {
                Remove-Item -LiteralPath $tmpDir -Recurse -Force -ErrorAction SilentlyContinue
            }
        }
    } else {
        Write-Host "  [SKIP] Spicetify Marketplace is already installed." -ForegroundColor DarkGray
        [void]$Summary.Add("[SKIP] Spicetify Marketplace already installed.")
    }
}

function Get-WindhawkSubfolders {
    param([string]$Architecture = '')
    $isArm64 = ($env:PROCESSOR_ARCHITECTURE -eq 'ARM64')
    $archTokens = @()
    if ([string]::IsNullOrWhiteSpace($Architecture)) {
        $archTokens = @('x86', 'x86-64')
    } else {
        $archTokens = @($Architecture -split '\|' | ForEach-Object { $_.Trim().ToLowerInvariant() } | Where-Object { $_ -ne '' })
    }
    $subs = New-Object System.Collections.Generic.List[string]
    foreach ($tok in $archTokens) {
        switch ($tok) {
            'x86' {
                if (-not $subs.Contains('32')) { [void]$subs.Add('32') }
            }
            'x86-64' {
                if (-not $subs.Contains('64')) { [void]$subs.Add('64') }
                if ($isArm64 -and -not $subs.Contains('arm64')) { [void]$subs.Add('arm64') }
            }
            'amd64' {
                if (-not $subs.Contains('64')) { [void]$subs.Add('64') }
            }
            'arm64' {
                if ($isArm64 -and -not $subs.Contains('arm64')) { [void]$subs.Add('arm64') }
            }
        }
    }
    return $subs.ToArray()
}

function Stage-WindhawkPrecompiledMods {
    param(
        [Parameter(Mandatory = $true)][AllowEmptyCollection()][array]$Mods,
        [Parameter(Mandatory = $true)][string]$StageDir
    )
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    $baseUrl = 'https://mods.windhawk.net/mods'
    $srcOutDir = Join-Path $StageDir 'ModsSource'
    Ensure-Dir -Path $srcOutDir

    $records = New-Object System.Collections.Generic.List[object]
    $headers = @{ 'User-Agent' = 'TRXSH04-dotfiles' }
    $whDataRoot = Join-Path $env:ProgramData 'Windhawk'
    $hklmRead = $null
    $modsReadKey = $null
    try {
        $hklmRead = [Microsoft.Win32.RegistryKey]::OpenBaseKey([Microsoft.Win32.RegistryHive]::LocalMachine, [Microsoft.Win32.RegistryView]::Registry64)
        $modsReadKey = $hklmRead.OpenSubKey('SOFTWARE\Windhawk\Engine\Mods', $false)
    } catch {
        $modsReadKey = $null
    }

    try {
        foreach ($mod in $Mods) {
            $modId = [string]$mod.id
            $modVer = [string]$mod.version
            $modArch = if ($mod.PSObject.Properties['architecture']) { [string]$mod.architecture } else { '' }
            $modInclude = if ($mod.PSObject.Properties['include']) { [string]$mod.include } else { '' }
            $modExclude = if ($mod.PSObject.Properties['exclude']) { [string]$mod.exclude } else { '' }
            $modIncCustom = if ($mod.PSObject.Properties['includeCustom']) { [string]$mod.includeCustom } else { '' }
            $modExcCustom = if ($mod.PSObject.Properties['excludeCustom']) { [string]$mod.excludeCustom } else { '' }
            $modCustomOnly = if ($mod.PSObject.Properties['includeExcludeCustomOnly']) { [int]$mod.includeExcludeCustomOnly } else { 0 }
            $modCritical = if ($mod.PSObject.Properties['patternsMatchCriticalSystemProcesses']) { [int]$mod.patternsMatchCriticalSystemProcesses } else { 0 }
            $modDisabled = if ($mod.PSObject.Properties['disabled']) { [int]$mod.disabled } else { 0 }
            $modSettings = if ($mod.PSObject.Properties['settings'] -and $null -ne $mod.settings) { @($mod.settings) } else { @() }

            $subfolders = @(Get-WindhawkSubfolders -Architecture $modArch)
            $libFileName = ''
            $stagedOk = $false
            $reuseExisting = $false
            $errText = ''

            # Smart reuse: skip re-downloading when exact version + source + all DLLs are already present
            if ($null -ne $modsReadKey -and -not [string]::IsNullOrWhiteSpace($modVer) -and $subfolders.Count -gt 0) {
                $existingModKey = $null
                try {
                    $existingModKey = $modsReadKey.OpenSubKey($modId, $false)
                    if ($null -ne $existingModKey) {
                        $exVer = [string]$existingModKey.GetValue('Version', '')
                        $exLib = [string]$existingModKey.GetValue('LibraryFileName', '')
                        $exCpp = Join-Path $whDataRoot "ModsSource\$modId.wh.cpp"
                        if (($exVer -eq $modVer) -and -not [string]::IsNullOrWhiteSpace($exLib) -and (Test-Path -LiteralPath $exCpp)) {
                            $allDllsPresent = $true
                            foreach ($sf in $subfolders) {
                                $exDll = Join-Path $whDataRoot "Engine\Mods\$sf\$exLib"
                                if (-not (Test-Path -LiteralPath $exDll) -or (Get-Item -LiteralPath $exDll).Length -le 0) {
                                    $allDllsPresent = $false
                                    break
                                }
                            }
                            if ($allDllsPresent) {
                                $reuseExisting = $true
                                $libFileName = $exLib
                                $stagedOk = $true
                                Write-Host "  [REUSE] Windhawk mod: $modId (v$modVer) already present -- refreshing settings" -ForegroundColor DarkGray
                            }
                        }
                    }
                } catch {
                    $reuseExisting = $false
                } finally {
                    if ($null -ne $existingModKey) { $existingModKey.Close() }
                }
            }

            if (-not $reuseExisting) {
                Write-Host "  [DOWNLOAD] Windhawk mod: $modId (v$modVer)..." -ForegroundColor Cyan
                try {
                    if ($subfolders.Count -eq 0) {
                        throw "No supported architecture subfolders for '$modArch'."
                    }

                    $cppDst = Join-Path $srcOutDir "$modId.wh.cpp"
                    Invoke-WebRequest -Uri "$baseUrl/$modId.wh.cpp" -OutFile $cppDst -Headers $headers -UseBasicParsing -ErrorAction Stop

                    $tryVersions = New-Object System.Collections.Generic.List[string]
                    if (-not [string]::IsNullOrWhiteSpace($modVer)) {
                        [void]$tryVersions.Add($modVer)
                    }

                    $lastDlErr = $null
                    $downloaded = $false
                    for ($attempt = 0; $attempt -lt 2 -and -not $downloaded; $attempt++) {
                        $verToUse = if ($attempt -lt $tryVersions.Count) { $tryVersions[$attempt] } else { '' }
                        if ([string]::IsNullOrWhiteSpace($verToUse)) {
                            $vResp = Invoke-WebRequest -Uri "$baseUrl/$modId/versions.json" -Headers $headers -UseBasicParsing -ErrorAction Stop
                            $vList = @(ConvertFrom-JsonArray -JsonText $vResp.Content)
                            if ($vList.Count -eq 0) {
                                throw "No versions found in versions.json for $modId."
                            }
                            $verToUse = [string]$vList[$vList.Count - 1].version
                        }

                        $rand6 = Get-Random -Minimum 100000 -Maximum 999999
                        $candidateLib = "${modId}_${verToUse}_${rand6}.dll"
                        $tempFiles = New-Object System.Collections.Generic.List[string]
                        try {
                            foreach ($sf in $subfolders) {
                                $sfDir = Join-Path $StageDir "Engine\Mods\$sf"
                                Ensure-Dir -Path $sfDir
                                $dllDst = Join-Path $sfDir $candidateLib
                                Invoke-WebRequest -Uri "$baseUrl/$modId/${verToUse}_${sf}.dll" -OutFile $dllDst -Headers $headers -UseBasicParsing -ErrorAction Stop
                                [void]$tempFiles.Add($dllDst)
                            }
                            $modVer = $verToUse
                            $libFileName = $candidateLib
                            $downloaded = $true
                        } catch {
                            $lastDlErr = $_.Exception.Message
                            foreach ($tf in $tempFiles) {
                                if (Test-Path -LiteralPath $tf) {
                                    Remove-Item -LiteralPath $tf -Force -ErrorAction SilentlyContinue
                                }
                            }
                            if ($attempt -eq 0) {
                                try {
                                    $vResp = Invoke-WebRequest -Uri "$baseUrl/$modId/versions.json" -Headers $headers -UseBasicParsing -ErrorAction Stop
                                    $vList = @(ConvertFrom-JsonArray -JsonText $vResp.Content)
                                    if ($vList.Count -gt 0) {
                                        $latestVer = [string]$vList[$vList.Count - 1].version
                                        if (-not [string]::IsNullOrWhiteSpace($latestVer) -and -not $tryVersions.Contains($latestVer)) {
                                            [void]$tryVersions.Add($latestVer)
                                        } else {
                                            break
                                        }
                                    } else {
                                        break
                                    }
                                } catch {
                                    break
                                }
                            }
                        }
                    }

                    if (-not $downloaded) {
                        throw "Failed to download precompiled DLL(s): $lastDlErr"
                    }
                    $stagedOk = $true
                } catch {
                    $errText = $_.Exception.Message
                    Write-Warning "Failed to stage Windhawk mod '$modId': $errText"
                }
            }

            [void]$records.Add([ordered]@{
                id                                   = $modId
                version                              = $modVer
                libraryFileName                      = $libFileName
                disabled                             = $modDisabled
                include                              = $modInclude
                exclude                              = $modExclude
                architecture                         = $modArch
                includeCustom                        = $modIncCustom
                excludeCustom                        = $modExcCustom
                includeExcludeCustomOnly             = $modCustomOnly
                patternsMatchCriticalSystemProcesses = $modCritical
                settings                             = @($modSettings)
                subfolders                           = @($subfolders)
                stagedOk                             = $stagedOk
                reuseExisting                        = $reuseExisting
                error                                = $errText
            })
        }
    } finally {
        if ($null -ne $modsReadKey) { $modsReadKey.Close() }
        if ($null -ne $hklmRead) { $hklmRead.Close() }
    }

    return $records.ToArray()
}

function Invoke-PrivilegedSetup {
    param(
        [string]$WindhawkStageDir = '',
        [string]$WindhawkManifestPath = '',
        [string]$EverythingExe = '',
        [bool]$DisableStartWebSuggestions = $false,
        [string]$TargetUserSid = '',
        [bool]$IsAdmin = $false
    )
    $guid = [guid]::NewGuid().ToString('N')
    $configPath = Join-Path $env:TEMP "trxsh04-priv-cfg-$guid.json"
    $workerPath = Join-Path $env:TEMP "trxsh04-priv-run-$guid.ps1"
    $resultPath = Join-Path $env:TEMP "trxsh04-priv-res-$guid.json"

    $cfg = [ordered]@{
        windhawkStageDir           = $WindhawkStageDir
        windhawkManifestPath       = $WindhawkManifestPath
        everythingExe              = $EverythingExe
        disableStartWebSuggestions = $DisableStartWebSuggestions
        targetUserSid              = $TargetUserSid
        resultPath                 = $resultPath
    }
    Write-Utf8NoBom -Path $configPath -Content (ConvertTo-Json -InputObject $cfg -Depth 5)

    $workerCode = @'
param([string]$ConfigPath)
$ErrorActionPreference = 'Stop'
$utf8NoBom = New-Object System.Text.UTF8Encoding($false)
$cfg = ([System.IO.File]::ReadAllText($ConfigPath, [System.Text.Encoding]::UTF8)) | ConvertFrom-Json
$res = [ordered]@{
    windhawkInstalled            = 0
    windhawkFailed               = 0
    windhawkErrors               = @()
    everythingServiceOk          = $false
    disableStartWebSuggestionsOk = $false
    error                        = ''
}
$whErrors = New-Object System.Collections.Generic.List[string]
try {
    if (-not [string]::IsNullOrWhiteSpace($cfg.windhawkManifestPath) -and (Test-Path -LiteralPath $cfg.windhawkManifestPath)) {
        $whDataRoot = Join-Path $env:ProgramData 'Windhawk'
        $whSrcDst = Join-Path $whDataRoot 'ModsSource'
        $whModsDst = Join-Path $whDataRoot 'Engine\Mods'
        foreach ($d in @($whSrcDst, (Join-Path $whModsDst '32'), (Join-Path $whModsDst '64'))) {
            if (-not (Test-Path -LiteralPath $d)) {
                New-Item -ItemType Directory -Path $d -Force | Out-Null
            }
        }

        $rawManifest = [System.IO.File]::ReadAllText($cfg.windhawkManifestPath, [System.Text.Encoding]::UTF8)
        $parsedMods = $rawManifest | ConvertFrom-Json
        $mods = if ($null -eq $parsedMods) { @() } elseif ($parsedMods -is [System.Array]) { $parsedMods } else { ,@($parsedMods) }

        $hklm = [Microsoft.Win32.RegistryKey]::OpenBaseKey([Microsoft.Win32.RegistryHive]::LocalMachine, [Microsoft.Win32.RegistryView]::Registry64)
        $baseKey = $hklm.CreateSubKey('SOFTWARE\Windhawk\Engine\Mods')
        try {
            $epochSec = [int][Math]::Floor(((Get-Date).ToUniversalTime() - (New-Object DateTime(1970, 1, 1, 0, 0, 0, [DateTimeKind]::Utc))).TotalSeconds)
            foreach ($mod in $mods) {
                $modId = [string]$mod.id
                if (-not [bool]$mod.stagedOk) {
                    $res.windhawkFailed++
                    [void]$whErrors.Add("${modId}: $($mod.error)")
                    continue
                }
                try {
                    $libName = [string]$mod.libraryFileName
                    $reuseExisting = $false
                    if ($mod.PSObject.Properties['reuseExisting']) {
                        $reuseExisting = [bool]$mod.reuseExisting
                    }
                    if (-not $reuseExisting) {
                        $srcCpp = Join-Path $cfg.windhawkStageDir "ModsSource\$modId.wh.cpp"
                        if (-not (Test-Path -LiteralPath $srcCpp)) {
                            throw "Staged source missing for $modId."
                        }
                        Copy-Item -LiteralPath $srcCpp -Destination (Join-Path $whSrcDst "$modId.wh.cpp") -Force

                        $sfArr = if ($mod.subfolders -is [System.Array]) { $mod.subfolders } else { ,@($mod.subfolders) }
                        foreach ($sf in $sfArr) {
                            $sfStr = [string]$sf
                            $srcDll = Join-Path $cfg.windhawkStageDir "Engine\Mods\$sfStr\$libName"
                            $dstSubDir = Join-Path $whModsDst $sfStr
                            if (-not (Test-Path -LiteralPath $dstSubDir)) {
                                New-Item -ItemType Directory -Path $dstSubDir -Force | Out-Null
                            }
                            if (-not (Test-Path -LiteralPath $srcDll)) {
                                throw "Staged DLL missing: $srcDll"
                            }
                            Copy-Item -LiteralPath $srcDll -Destination (Join-Path $dstSubDir $libName) -Force

                            $prefix = $modId + '_'
                            foreach ($oldFile in @(Get-ChildItem -LiteralPath $dstSubDir -File -Filter "$prefix*.dll" -ErrorAction SilentlyContinue)) {
                                if ($oldFile.Name -ieq $libName) { continue }
                                $tail = $oldFile.Name.Substring($prefix.Length, $oldFile.Name.Length - $prefix.Length - 4)
                                if ($tail -match '(^|_)[0-9]+$') {
                                    Remove-Item -LiteralPath $oldFile.FullName -Force -ErrorAction SilentlyContinue
                                }
                            }
                        }
                    }

                    $modKey = $baseKey.CreateSubKey($modId)
                    try {
                        $modKey.SetValue('LibraryFileName', $libName, [Microsoft.Win32.RegistryValueKind]::String)
                        $modKey.SetValue('Version', [string]$mod.version, [Microsoft.Win32.RegistryValueKind]::String)
                        $modKey.SetValue('Disabled', [int]$mod.disabled, [Microsoft.Win32.RegistryValueKind]::DWord)
                        $modKey.SetValue('Include', [string]$mod.include, [Microsoft.Win32.RegistryValueKind]::String)
                        $modKey.SetValue('Exclude', [string]$mod.exclude, [Microsoft.Win32.RegistryValueKind]::String)
                        $modKey.SetValue('Architecture', [string]$mod.architecture, [Microsoft.Win32.RegistryValueKind]::String)
                        $modKey.SetValue('SettingsChangeTime', $epochSec, [Microsoft.Win32.RegistryValueKind]::DWord)
                        if (-not [string]::IsNullOrWhiteSpace([string]$mod.includeCustom)) {
                            $modKey.SetValue('IncludeCustom', [string]$mod.includeCustom, [Microsoft.Win32.RegistryValueKind]::String)
                        }
                        if (-not [string]::IsNullOrWhiteSpace([string]$mod.excludeCustom)) {
                            $modKey.SetValue('ExcludeCustom', [string]$mod.excludeCustom, [Microsoft.Win32.RegistryValueKind]::String)
                        }
                        if ([int]$mod.includeExcludeCustomOnly -ne 0) {
                            $modKey.SetValue('IncludeExcludeCustomOnly', [int]$mod.includeExcludeCustomOnly, [Microsoft.Win32.RegistryValueKind]::DWord)
                        }
                        if ([int]$mod.patternsMatchCriticalSystemProcesses -ne 0) {
                            $modKey.SetValue('PatternsMatchCriticalSystemProcesses', [int]$mod.patternsMatchCriticalSystemProcesses, [Microsoft.Win32.RegistryValueKind]::DWord)
                        }

                        $settingsKey = $modKey.CreateSubKey('Settings')
                        try {
                            foreach ($existingName in @($settingsKey.GetValueNames())) {
                                $settingsKey.DeleteValue($existingName, $false)
                            }
                            if ($null -ne $mod.settings) {
                                $sArr = if ($mod.settings -is [System.Array]) { $mod.settings } else { ,@($mod.settings) }
                                foreach ($entry in $sArr) {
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
                            }
                        } finally {
                            $settingsKey.Close()
                        }
                    } finally {
                        $modKey.Close()
                    }
                    $res.windhawkInstalled++
                } catch {
                    $res.windhawkFailed++
                    [void]$whErrors.Add("${modId}: $($_.Exception.Message)")
                }
            }
        } finally {
            $baseKey.Close()
            $hklm.Close()
        }

        $whSvc = Get-Service -Name 'Windhawk' -ErrorAction SilentlyContinue
        if ($null -ne $whSvc) {
            try {
                if ($whSvc.Status -eq 'Running') {
                    Restart-Service -Name 'Windhawk' -Force -ErrorAction Stop
                } else {
                    Start-Service -Name 'Windhawk' -ErrorAction Stop
                }
            } catch {
                [void]$whErrors.Add("Windhawk service restart: $($_.Exception.Message)")
            }
        }
    }

    if (-not [string]::IsNullOrWhiteSpace($cfg.everythingExe) -and (Test-Path -LiteralPath $cfg.everythingExe)) {
        $prev = $ErrorActionPreference
        $ErrorActionPreference = 'Continue'
        try {
            $evSvcPre = Get-Service -Name 'Everything' -ErrorAction SilentlyContinue
            $installCode = 0
            if ($null -eq $evSvcPre) {
                & $cfg.everythingExe -install-service | Out-Null
                $installCode = $LASTEXITCODE
            }
            $evSvcPost = Get-Service -Name 'Everything' -ErrorAction SilentlyContinue
            if ($null -ne $evSvcPost -and $evSvcPost.Status -ne 'Running') {
                Start-Service -Name 'Everything' -ErrorAction SilentlyContinue
                $evSvcPost = Get-Service -Name 'Everything' -ErrorAction SilentlyContinue
            }
            if (($null -ne $evSvcPost -and $evSvcPost.Status -eq 'Running') -or ($null -eq $evSvcPre -and $installCode -eq 0)) {
                $res.everythingServiceOk = $true
            }
            & $cfg.everythingExe -install-run-on-system-startup | Out-Null
        } finally {
            $ErrorActionPreference = $prev
        }
    }

    if ($cfg.disableStartWebSuggestions -and -not [string]::IsNullOrWhiteSpace([string]$cfg.targetUserSid)) {
        try {
            $hku = [Microsoft.Win32.RegistryKey]::OpenBaseKey([Microsoft.Win32.RegistryHive]::Users, [Microsoft.Win32.RegistryView]::Default)
            try {
                $polSubPath = "$($cfg.targetUserSid)\Software\Policies\Microsoft\Windows\Explorer"
                $polKey = $hku.CreateSubKey($polSubPath)
                try {
                    $polKey.SetValue('DisableSearchBoxSuggestions', 1, [Microsoft.Win32.RegistryValueKind]::DWord)
                    $res.disableStartWebSuggestionsOk = $true
                } finally {
                    $polKey.Close()
                }
            } finally {
                $hku.Close()
            }
        } catch {
            $res.disableStartWebSuggestionsOk = $false
        }
    }
} catch {
    $res.error = $_.Exception.Message
}
$res.windhawkErrors = $whErrors.ToArray()
[System.IO.File]::WriteAllText($cfg.resultPath, (ConvertTo-Json -InputObject $res -Depth 6), $utf8NoBom)
'@
    Write-Utf8NoBom -Path $workerPath -Content $workerCode

    $out = [PSCustomObject]@{
        uacDeclined                  = $false
        windhawkInstalled            = 0
        windhawkFailed               = 0
        windhawkErrors               = @()
        everythingServiceOk          = $false
        disableStartWebSuggestionsOk = $false
        error                        = ''
    }

    try {
        if ($IsAdmin) {
            $workerSb = [scriptblock]::Create($workerCode)
            & $workerSb -ConfigPath $configPath
        } else {
            Write-Host "  [UAC] Requesting Administrator permission to install Windhawk mods & system services..." -ForegroundColor Yellow
            try {
                $proc = Start-Process -FilePath 'powershell.exe' -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', ('"' + $workerPath + '"'), '-ConfigPath', ('"' + $configPath + '"')) -Verb RunAs -Wait -PassThru -ErrorAction Stop
                if ($null -eq $proc) {
                    $out.uacDeclined = $true
                    return $out
                }
            } catch {
                $out.uacDeclined = $true
                $out.error = $_.Exception.Message
                return $out
            }
        }

        if (Test-Path -LiteralPath $resultPath) {
            $parsed = (Read-Utf8Text -Path $resultPath) | ConvertFrom-Json
            $out.windhawkInstalled = [int]$parsed.windhawkInstalled
            $out.windhawkFailed = [int]$parsed.windhawkFailed
            $out.windhawkErrors = if ($null -ne $parsed.windhawkErrors) { @($parsed.windhawkErrors) } else { @() }
            $out.everythingServiceOk = [bool]$parsed.everythingServiceOk
            if ($parsed.PSObject.Properties['disableStartWebSuggestionsOk']) {
                $out.disableStartWebSuggestionsOk = [bool]$parsed.disableStartWebSuggestionsOk
            }
            $out.error = [string]$parsed.error
        } else {
            $out.error = 'Elevated helper did not write a result file.'
        }
    } finally {
        foreach ($tmp in @($configPath, $workerPath, $resultPath)) {
            if (-not [string]::IsNullOrWhiteSpace($tmp) -and (Test-Path -LiteralPath $tmp)) {
                Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue
            }
        }
    }

    return $out
}

function Get-EffectiveItemDownloads {
    param(
        [Parameter(Mandatory = $true)][object]$Item,
        [Parameter(Mandatory = $true)][array]$Items
    )
    $raw = @($Item.Downloads)
    if ($Item.Key -ne 'yasb') { return $raw }
    $agyItem = $Items | Where-Object { $_.Key -eq 'antigravity' } | Select-Object -First 1
    $agyWanted = ($null -ne $agyItem) -and (
        ([bool]$agyItem.Selected) -or
        ($agyItem.PSObject.Properties['InstalledState'] -and ($agyItem.InstalledState -eq 'installed'))
    )
    if ($agyWanted) { return $raw }
    return @($raw | Where-Object { $_ -ne 'Python 3.13 + PyQt6 (pip)' })
}

function Get-SelectedDownloadsList {
    param(
        [Parameter(Mandatory = $true)][array]$Items,
        [Parameter(Mandatory = $true)][bool]$IncludeApps
    )
    $result = New-Object System.Collections.Generic.List[string]
    if (-not $IncludeApps) {
        return @()
    }
    foreach ($item in $Items) {
        if (-not $item.Selected) { continue }
        foreach ($dl in @(Get-EffectiveItemDownloads -Item $item -Items $Items)) {
            if (-not [string]::IsNullOrWhiteSpace($dl) -and -not $result.Contains($dl)) {
                [void]$result.Add($dl)
            }
        }
    }
    return $result.ToArray()
}

function Write-TuiLine {
    param(
        [string]$Text = '',
        [string]$ForegroundColor = 'Gray',
        [int]$Width = 76,
        [switch]$NoNewline
    )
    $out = $Text
    if ($out.Length -gt $Width) {
        $out = $out.Substring(0, $Width)
    } elseif ($out.Length -lt $Width) {
        $out = $out.PadRight($Width)
    }
    Write-Host $out -ForegroundColor $ForegroundColor -NoNewline:$NoNewline
}

function Test-ComponentInstalledQuick {
    param([Parameter(Mandatory = $true)][string]$Key)
    switch ($Key) {
        'glazewm' {
            if ((Test-Path -LiteralPath (Join-Path $env:ProgramFiles 'glzr.io\GlazeWM\glazewm.exe')) -or ($null -ne (Get-Command glazewm.exe -ErrorAction SilentlyContinue))) { return 'installed' }
            return 'new'
        }
        'yasb' {
            if ((Test-Path -LiteralPath (Join-Path $env:ProgramFiles 'YASB\yasb.exe')) -or ($null -ne (Get-Command yasb.exe -ErrorAction SilentlyContinue))) { return 'installed' }
            return 'new'
        }
        'flow-launcher' {
            if ($null -ne (Find-FlowLauncherExe)) { return 'installed' }
            return 'new'
        }
        'everything' {
            if ($null -ne (Find-EverythingExe)) { return 'installed' }
            return 'new'
        }
        'windhawk' {
            if (Test-Path -LiteralPath (Join-Path $env:ProgramFiles 'Windhawk\windhawk.exe')) { return 'installed' }
            return 'new'
        }
        'wallpapers' {
            $wpDir = Join-Path $UserProfile 'Wallpapers'
            if ((Test-Path -LiteralPath $wpDir) -and (@(Get-ChildItem -LiteralPath $wpDir -File -ErrorAction SilentlyContinue).Count -gt 0)) { return 'installed' }
            return 'new'
        }
        'powershell' {
            if ($null -ne (Find-PwshExe)) { return 'installed' }
            return 'new'
        }
        'windows-terminal' {
            $wtDir = Join-Path $env:LOCALAPPDATA 'Packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe\LocalState'
            if ((Test-Path -LiteralPath $wtDir) -or ($null -ne (Get-Command wt.exe -ErrorAction SilentlyContinue))) { return 'installed' }
            return 'new'
        }
        'fastfetch' {
            if ($null -ne (Get-Command fastfetch.exe -ErrorAction SilentlyContinue)) { return 'installed' }
            return 'new'
        }
        'btop' {
            if ($null -ne (Find-BtopConfigDir)) { return 'installed' }
            return 'new'
        }
        'spicetify' {
            $spOk = ($null -ne (Find-SpicetifyExe)) -and
                    (Test-Path -LiteralPath (Join-Path $AppData 'Spotify\Spotify.exe')) -and
                    (Test-Path -LiteralPath (Join-Path $AppData 'spicetify\CustomApps\marketplace\manifest.json')) -and
                    (Test-Path -LiteralPath (Join-Path $AppData 'spicetify\Themes\Hazy\user.css'))
            if ($spOk) { return 'installed' }
            return 'new'
        }
        'zen' {
            if ($null -ne (Find-ZenExe)) { return 'installed' }
            return 'new'
        }
        'antigravity' {
            if (Test-AntigravityInstalled) { return 'installed' }
            return 'new'
        }
        'argus' {
            if ((Test-Path -LiteralPath (Join-Path $env:LOCALAPPDATA 'Programs\Argus\argus.exe')) -or (Test-Path -LiteralPath (Join-Path $env:ProgramFiles 'Argus\argus.exe')) -or ($null -ne (Get-Command argus.exe -ErrorAction SilentlyContinue))) { return 'installed' }
            return 'new'
        }
        'zapfast' {
            if (Test-ZapFastInstalled) { return 'installed' }
            return 'new'
        }
        'taskbar' {
            return 'action'
        }
        'ui-tweaks' {
            return 'action'
        }
    }
    return 'new'
}

function Get-ComponentDependencyHint {
    param(
        [Parameter(Mandatory = $true)][object]$Item,
        [Parameter(Mandatory = $true)][array]$Items,
        [Parameter(Mandatory = $true)][bool]$IncludeApps
    )
    $isSel = @{}
    foreach ($it in $Items) { $isSel[$it.Key] = [bool]$it.Selected }

    switch ($Item.Key) {
        'windows-terminal' {
            if (-not $isSel['powershell'] -and ($null -eq (Find-PwshExe))) {
                return 'Note: PowerShell 7 is OFF -- Terminal will default to Windows PowerShell.'
            }
        }
        'yasb' {
            if (-not $isSel['antigravity'] -and -not (Test-AntigravityInstalled)) {
                return 'Note: Antigravity is OFF -- YASB will hide the agy_usage widget cleanly.'
            }
        }
        'spicetify' {
            if (Test-IsAdmin) {
                return 'Note: Admin terminal -- Spicetify install/apply deferred to non-Admin.'
            }
        }
        'flow-launcher' {
            if (-not $isSel['everything'] -and $IncludeApps) {
                return 'Note: Everything will still be installed as Flow Launcher search backend.'
            }
        }
        'windhawk' {
            if (-not (Test-IsAdmin)) {
                return 'Note: Shows 1 UAC prompt to install precompiled mods & restart service.'
            }
        }
        'zen' {
            if ($null -eq (Find-ZenProfileDir)) {
                return 'Note: Open Zen once first so it creates a profile before deploying mods.'
            }
        }
        'taskbar' {
            return 'Note: Backs up pins first; Windows 11 may require toggling Widgets manually.'
        }
        'ui-tweaks' {
            return 'Note: Dark Mode, file extensions, Snap Assist off (fits GlazeWM), Bing search off.'
        }
    }
    return ''
}

function Render-InteractiveMenuFrame {
    param(
        [Parameter(Mandatory = $true)][array]$Items,
        [Parameter(Mandatory = $true)][bool]$IncludeApps,
        [Parameter(Mandatory = $true)][int]$CursorIndex,
        [Parameter(Mandatory = $true)][int]$PacFrame,
        [string]$StatusMsg = '',
        [string]$PresetName = '',
        [int]$BoxWidth = 76,
        [bool]$UseGrouped = $true
    )
    $innerW = $BoxWidth - 4
    $trackW = 18
    $pos = $PacFrame % $trackW
    $eaten = if ($pos -gt 0) { '-' * $pos } else { '' }
    $pac = if (($PacFrame % 2) -eq 0) { 'C' } else { 'c' }
    $sbRem = New-Object System.Text.StringBuilder
    for ($col = $pos + 1; $col -lt $trackW; $col++) {
        if (($col % 3) -eq 0) {
            [void]$sbRem.Append('o')
        } else {
            [void]$sbRem.Append(' ')
        }
    }
    $remStr = $sbRem.ToString()

    $adminYes = Test-IsAdmin
    $adminText = if ($adminYes) { 'Admin: YES' } else { 'Admin: NO ' }
    $adminColor = if ($adminYes) { 'Green' } else { 'Yellow' }

    # Header bar + interactive Pac-Man track
    $titleLeft = '  TRXSH04 DOTFILES  ['
    $titleRight = "]  $adminText"
    $padGap = $BoxWidth - ($titleLeft.Length + $trackW + $titleRight.Length)
    if ($padGap -lt 0) { $padGap = 0 }
    Write-TuiLine -Text ('=' * $BoxWidth) -ForegroundColor Cyan -Width $BoxWidth
    Write-Host $titleLeft -NoNewline -ForegroundColor Cyan
    if ($eaten.Length -gt 0) {
        Write-Host $eaten -NoNewline -ForegroundColor DarkCyan
    }
    Write-Host $pac -NoNewline -ForegroundColor Yellow
    if ($remStr.Length -gt 0) {
        Write-Host $remStr -NoNewline -ForegroundColor White
    }
    Write-Host ']  ' -NoNewline -ForegroundColor Cyan
    Write-Host $adminText -NoNewline -ForegroundColor $adminColor
    if ($padGap -gt 0) { Write-Host (' ' * $padGap) -NoNewline }
    Write-Host ""
    Write-TuiLine -Text ('=' * $BoxWidth) -ForegroundColor Cyan -Width $BoxWidth

    # Component rows (grouped with headers when window is tall enough)
    $lastCat = ''
    for ($i = 0; $i -lt $Items.Count; $i++) {
        $item = $Items[$i]
        if ($UseGrouped -and ($item.Category -ne $lastCat)) {
            $lastCat = $item.Category
            $catHeader = ('  -- ' + $lastCat.ToUpperInvariant() + ' ')
            $catPad = $BoxWidth - $catHeader.Length - 2
            if ($catPad -gt 0) { $catHeader += ('-' * $catPad) }
            Write-TuiLine -Text $catHeader -ForegroundColor DarkCyan -Width $BoxWidth
        }

        $isCur = ($i -eq $CursorIndex)
        $ptr = if ($isCur) { '>' } else { ' ' }
        $mark = if ($item.Selected) { 'x' } else { ' ' }
        $numStr = ('{0,2}' -f ($i + 1))
        $dlCount = @(Get-EffectiveItemDownloads -Item $item -Items $Items).Count
        $instState = if ($item.PSObject.Properties['InstalledState']) { [string]$item.InstalledState } else { 'new' }
        $badge = if ($instState -eq 'action') {
            '[action]'
        } elseif ($instState -eq 'installed') {
            '[installed]'
        } elseif ($dlCount -eq 0) {
            '[repo]'
        } elseif (-not $IncludeApps) {
            '[cfg only]'
        } elseif ($dlCount -eq 1) {
            '[new: 1 pkg]'
        } else {
            "[new: $dlCount pkgs]"
        }
        $tagPart = if ([string]::IsNullOrWhiteSpace($item.Tag)) { '' } else { " $($item.Tag)" }
        $leftText = ("  {0} [{1}] {2}. {3}{4}" -f $ptr, $mark, $numStr, $item.Name, $tagPart)
        $maxLeft = $BoxWidth - $badge.Length - 3
        if ($maxLeft -ge 10 -and $leftText.Length -gt $maxLeft) {
            $leftText = $leftText.Substring(0, $maxLeft - 3) + '...'
        }
        $gap = $BoxWidth - $leftText.Length - $badge.Length - 2
        if ($gap -lt 1) { $gap = 1 }
        $rowLine = $leftText + (' ' * $gap) + $badge

        $fg = if ($isCur) {
            'Yellow'
        } elseif ($item.Selected) {
            'Green'
        } else {
            'Gray'
        }
        Write-TuiLine -Text $rowLine -ForegroundColor $fg -Width $BoxWidth
    }

    # Downloads toggle row
    $dlIdx = $Items.Count
    $isDlCur = ($CursorIndex -eq $dlIdx)
    $dlPtr = if ($isDlCur) { '>' } else { ' ' }
    $dlMark = if ($IncludeApps) { 'x' } else { ' ' }
    $dlState = if ($IncludeApps) { '[ON]' } else { '[OFF]' }
    $dlLeft = ("  {0} [{1}] {2,2}. Download & install missing apps, tools & fonts" -f $dlPtr, $dlMark, ($dlIdx + 1))
    $dlGap = $BoxWidth - $dlLeft.Length - $dlState.Length - 2
    if ($dlGap -lt 1) { $dlGap = 1 }
    $dlLine = $dlLeft + (' ' * $dlGap) + $dlState
    $dlFg = if ($isDlCur) {
        'Yellow'
    } elseif ($IncludeApps) {
        'Cyan'
    } else {
        'DarkGray'
    }
    Write-TuiLine -Text $dlLine -ForegroundColor $dlFg -Width $BoxWidth

    # Live Inspector Box (4 content lines)
    $borderH = '+' + ('-' * ($BoxWidth - 2)) + '+'
    Write-TuiLine -Text $borderH -ForegroundColor DarkCyan -Width $BoxWidth
    if ($CursorIndex -lt $Items.Count) {
        $cur = $Items[$CursorIndex]
        $curDlList = @(Get-EffectiveItemDownloads -Item $cur -Items $Items)
        $curState = if ($cur.PSObject.Properties['InstalledState']) { [string]$cur.InstalledState } else { 'new' }
        $stateWord = switch ($curState) {
            'installed' { 'installed' }
            'action'    { 'system action' }
            default     { 'not installed yet' }
        }
        $hdrTitle = "Inspecting: $($cur.Name) ($stateWord)"
        if ($hdrTitle.Length -gt $innerW) { $hdrTitle = $hdrTitle.Substring(0, $innerW - 3) + '...' }

        $doesText = "Does:       $($cur.Summary)"
        if ($doesText.Length -gt $innerW) { $doesText = $doesText.Substring(0, $innerW - 3) + '...' }

        $dlDesc = if ($curDlList.Count -eq 0) {
            'None (bundled directly in repo)'
        } elseif (-not $IncludeApps) {
            '(skipped - app downloads are OFF)'
        } else {
            ($curDlList -join ', ')
        }
        $dText = "Downloads:  $dlDesc"
        if ($dText.Length -gt $innerW) { $dText = $dText.Substring(0, $innerW - 3) + '...' }

        $depHint = Get-ComponentDependencyHint -Item $cur -Items $Items -IncludeApps $IncludeApps
        $noteContent = if (-not [string]::IsNullOrWhiteSpace($depHint)) { $depHint } else { "Configs:    $($cur.Configs)" }
        if ($noteContent.Length -gt $innerW) { $noteContent = $noteContent.Substring(0, $innerW - 3) + '...' }
        $noteColor = if (-not [string]::IsNullOrWhiteSpace($depHint)) { 'Yellow' } else { 'Gray' }

        Write-TuiLine -Text ('| ' + $hdrTitle.PadRight($innerW) + ' |') -ForegroundColor Cyan -Width $BoxWidth
        Write-TuiLine -Text ('| ' + $doesText.PadRight($innerW) + ' |') -ForegroundColor White -Width $BoxWidth
        Write-TuiLine -Text ('| ' + $dText.PadRight($innerW) + ' |') -ForegroundColor DarkCyan -Width $BoxWidth
        Write-TuiLine -Text ('| ' + $noteContent.PadRight($innerW) + ' |') -ForegroundColor $noteColor -Width $BoxWidth
    } else {
        $hdrTitle = 'Inspecting: Download & install missing apps, tools & fonts'
        $doesText = 'Does:       Installs missing apps/fonts via winget, cargo, pip & GitHub'
        $dText = if ($IncludeApps) {
            'Mode:       ON  - installs missing packages automatically'
        } else {
            'Mode:       OFF - skips all downloads and deploys configs only'
        }
        $cText = 'Tip:        Press [Space] or [d] anytime to flip downloads ON/OFF'
        Write-TuiLine -Text ('| ' + $hdrTitle.PadRight($innerW) + ' |') -ForegroundColor Cyan -Width $BoxWidth
        Write-TuiLine -Text ('| ' + $doesText.PadRight($innerW) + ' |') -ForegroundColor White -Width $BoxWidth
        Write-TuiLine -Text ('| ' + $dText.PadRight($innerW) + ' |') -ForegroundColor DarkCyan -Width $BoxWidth
        Write-TuiLine -Text ('| ' + $cText.PadRight($innerW) + ' |') -ForegroundColor Gray -Width $BoxWidth
    }
    Write-TuiLine -Text $borderH -ForegroundColor DarkCyan -Width $BoxWidth

    # Summary line (1 line) + toast + controls
    $selCount = @($Items | Where-Object { $_.Selected }).Count
    $plannedDownloads = @(Get-SelectedDownloadsList -Items $Items -IncludeApps $IncludeApps)
    if ($selCount -eq 0) {
        Write-TuiLine -Text '  Selected: 0 | Nothing will be installed.' -ForegroundColor Yellow -Width $BoxWidth
    } elseif (-not $IncludeApps) {
        Write-TuiLine -Text "  Selected: $selCount component(s) | App downloads: OFF (configs only)" -ForegroundColor Yellow -Width $BoxWidth
    } else {
        $dlSummary = if ($plannedDownloads.Count -eq 0) {
            "  Selected: $selCount | Downloads: none"
        } else {
            "  Selected: $selCount | Downloads ($($plannedDownloads.Count)): $($plannedDownloads -join ', ')"
        }
        if ($dlSummary.Length -gt $BoxWidth) {
            $dlSummary = $dlSummary.Substring(0, $BoxWidth - 3) + '...'
        }
        Write-TuiLine -Text $dlSummary -ForegroundColor Cyan -Width $BoxWidth
    }

    $toastLine = if (-not [string]::IsNullOrWhiteSpace($StatusMsg)) {
        "  >> $StatusMsg"
    } elseif (-not [string]::IsNullOrWhiteSpace($PresetName)) {
        "  Preset: $PresetName  ([1] Core [2] Full [3] Terminal [4] Configs)"
    } else {
        ''
    }
    $toastColor = if ($StatusMsg -match 'Select at least') { 'Red' } else { 'Magenta' }
    Write-TuiLine -Text $toastLine -ForegroundColor $toastColor -Width $BoxWidth
    Write-TuiLine -Text '  [Up/Dn] Move [Space] Toggle [1-4/p] Preset [d] DL [a/n] All [Enter] [q]' -ForegroundColor DarkGray -Width $BoxWidth -NoNewline
}

function Show-FallbackMenu {
    param(
        [Parameter(Mandatory = $true)][array]$Items,
        [Parameter(Mandatory = $true)][ref]$InstallAppsFlag
    )
    $adminState = if (Test-IsAdmin) { 'Yes' } else { 'No' }
    $adminColor = if (Test-IsAdmin) { 'Green' } else { 'Yellow' }

    while ($true) {
        Write-Host ""
        Write-Host "==============================================================" -ForegroundColor Cyan
        Write-Host "             TRXSH04 Windows Dotfiles Installer               " -ForegroundColor Cyan
        Write-Host "==============================================================" -ForegroundColor Cyan
        Write-Host "  Running as Admin: " -NoNewline -ForegroundColor DarkGray
        Write-Host $adminState -ForegroundColor $adminColor
        Write-Host ""

        $lastCat = ''
        for ($i = 0; $i -lt $Items.Count; $i++) {
            $item = $Items[$i]
            if ($item.Category -ne $lastCat) {
                $lastCat = $item.Category
                Write-Host ("  -- {0} --" -f $lastCat.ToUpperInvariant()) -ForegroundColor DarkCyan
            }
            $mark = if ($item.Selected) { 'x' } else { ' ' }
            $numStr = ('{0,2}' -f ($i + 1))
            $titleColor = if ($item.Selected) { 'Green' } else { 'Gray' }
            $instState = if ($item.PSObject.Properties['InstalledState']) { " [$($item.InstalledState)]" } else { '' }

            Write-Host ("  [{0}] {1}. {2}{3}" -f $mark, $numStr, $item.Name, $instState) -NoNewline -ForegroundColor $titleColor
            if (-not [string]::IsNullOrWhiteSpace($item.Tag)) {
                $tagColor = if ($item.Tag -match 'UAC|Admin') { 'Yellow' } else { 'DarkCyan' }
                Write-Host "  $($item.Tag)" -ForegroundColor $tagColor
            } else {
                Write-Host ""
            }
            Write-Host "          $($item.Summary)" -ForegroundColor DarkGray
        }

        $appsMark = if ($InstallAppsFlag.Value) { 'x' } else { ' ' }
        $appsColor = if ($InstallAppsFlag.Value) { 'Yellow' } else { 'Gray' }
        Write-Host ""
        Write-Host ("  [{0}] {1,2}. Download & install missing apps, tools & fonts" -f $appsMark, ($Items.Count + 1)) -ForegroundColor $appsColor

        Write-Host ""
        Write-Host "--------------------------------------------------------------" -ForegroundColor DarkGray
        $selectedCount = @($Items | Where-Object { $_.Selected }).Count
        $plannedDownloads = @(Get-SelectedDownloadsList -Items $Items -IncludeApps $InstallAppsFlag.Value)
        if ($selectedCount -eq 0) {
            Write-Host "  Nothing selected." -ForegroundColor Yellow
        } elseif (-not $InstallAppsFlag.Value) {
            Write-Host "  Selected: $selectedCount component(s) | App downloads: OFF (configs only)" -ForegroundColor Yellow
        } else {
            Write-Host "  Will download ($($plannedDownloads.Count)): $($plannedDownloads -join ', ')" -ForegroundColor Cyan
        }
        Write-Host "--------------------------------------------------------------" -ForegroundColor DarkGray
        Write-Host "Toggle numbers (e.g. 1 3 10), [a] All, [n] None, [d] Downloads, [Enter] Start, [q] Quit" -ForegroundColor DarkGray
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
        } elseif ($trimmed -eq 'd') {
            $InstallAppsFlag.Value = -not $InstallAppsFlag.Value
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

function Show-InteractiveMenu {
    param(
        [Parameter(Mandatory = $true)][array]$Items,
        [Parameter(Mandatory = $true)][ref]$InstallAppsFlag
    )
    if (-not (Test-CanUseTui)) {
        return (Show-FallbackMenu -Items $Items -InstallAppsFlag $InstallAppsFlag)
    }

    $presets = @(
        @{ Name = 'Core Rice';       Keys = @('glazewm','yasb','flow-launcher','everything','windhawk','wallpapers','powershell','windows-terminal','fastfetch','btop','spicetify'); Apps = $true },
        @{ Name = 'Full Everything'; Keys = @($Items | ForEach-Object { $_.Key }); Apps = $true },
        @{ Name = 'Terminal Stack';  Keys = @('powershell','windows-terminal','fastfetch','btop'); Apps = $true },
        @{ Name = 'Configs Only';    Keys = $null; Apps = $false }
    )
    $presetIdx = 0
    $cursor = 0
    $maxIdx = $Items.Count
    $pacFrame = 0
    $statusMsg = ''
    $boxW = 76
    $useGrouped = $true
    try {
        $winW = [Console]::WindowWidth
        if ($winW -gt 0 -and $winW -lt 78) {
            $boxW = [Math]::Max(40, $winW - 2)
        }
        $winH = [Console]::WindowHeight
        if ($winH -gt 0 -and $winH -lt 36) {
            $useGrouped = $false
        }
    } catch {
        $boxW = 76
        $useGrouped = $true
    }

    $prevCursorVisible = $true
    try {
        $prevCursorVisible = [Console]::CursorVisible
        [Console]::CursorVisible = $false
    } catch {
        $prevCursorVisible = $true
    }

    try {
        try { Clear-Host } catch { }
        while ($true) {
            try {
                [Console]::SetCursorPosition(0, 0)
            } catch {
                try { Clear-Host } catch { }
            }

            Render-InteractiveMenuFrame `
                -Items $Items `
                -IncludeApps $InstallAppsFlag.Value `
                -CursorIndex $cursor `
                -PacFrame $pacFrame `
                -StatusMsg $statusMsg `
                -PresetName $presets[$presetIdx].Name `
                -BoxWidth $boxW `
                -UseGrouped $useGrouped

            $keyInfo = [Console]::ReadKey($true)
            $pacFrame++
            $statusMsg = ''

            $k = $keyInfo.Key
            $ch = [string]$keyInfo.KeyChar
            $chLower = $ch.ToLowerInvariant()

            if ($k -eq [ConsoleKey]::UpArrow -or $chLower -eq 'k' -or $chLower -eq 'w') {
                $cursor--
                if ($cursor -lt 0) { $cursor = $maxIdx }
            } elseif ($k -eq [ConsoleKey]::DownArrow -or $chLower -eq 'j' -or $chLower -eq 's') {
                $cursor++
                if ($cursor -gt $maxIdx) { $cursor = 0 }
            } elseif ($k -eq [ConsoleKey]::Spacebar) {
                if ($cursor -lt $Items.Count) {
                    $Items[$cursor].Selected = -not $Items[$cursor].Selected
                    $state = if ($Items[$cursor].Selected) { 'ON' } else { 'OFF' }
                    $statusMsg = "$($Items[$cursor].Name) -> $state"
                } else {
                    $InstallAppsFlag.Value = -not $InstallAppsFlag.Value
                    $state = if ($InstallAppsFlag.Value) { 'ON' } else { 'OFF' }
                    $statusMsg = "App downloads -> $state"
                }
            } elseif ($chLower -eq 'd') {
                $InstallAppsFlag.Value = -not $InstallAppsFlag.Value
                $state = if ($InstallAppsFlag.Value) { 'ON' } else { 'OFF' }
                $statusMsg = "App downloads -> $state"
            } elseif ($chLower -eq '1' -or $chLower -eq '2' -or $chLower -eq '3' -or $chLower -eq '4') {
                $presetIdx = ([int]$chLower) - 1
                $p = $presets[$presetIdx]
                if ($null -ne $p.Keys) {
                    foreach ($item in $Items) {
                        $item.Selected = ($p.Keys -contains $item.Key)
                    }
                }
                $InstallAppsFlag.Value = $p.Apps
                $statusMsg = "Preset [$chLower]: $($p.Name)"
            } elseif ($chLower -eq 'p') {
                $presetIdx = ($presetIdx + 1) % $presets.Count
                $p = $presets[$presetIdx]
                if ($null -ne $p.Keys) {
                    foreach ($item in $Items) {
                        $item.Selected = ($p.Keys -contains $item.Key)
                    }
                }
                $InstallAppsFlag.Value = $p.Apps
                $statusMsg = "Applied preset: $($p.Name)"
            } elseif ($chLower -eq 'a') {
                foreach ($item in $Items) { $item.Selected = $true }
                $InstallAppsFlag.Value = $true
                $presetIdx = 1
                $statusMsg = 'Selected all components + downloads ON'
            } elseif ($chLower -eq 'n') {
                foreach ($item in $Items) { $item.Selected = $false }
                $dlStateWord = if ($InstallAppsFlag.Value) { 'ON' } else { 'OFF' }
                $statusMsg = "Cleared all components (downloads: $dlStateWord; [d] to toggle)"
            } elseif ($k -eq [ConsoleKey]::Enter) {
                $selCount = @($Items | Where-Object { $_.Selected }).Count
                if ($selCount -eq 0) {
                    $statusMsg = 'Select at least 1 component first (or press q to quit).'
                } else {
                    Write-Host ""
                    return $true
                }
            } elseif ($chLower -eq 'q' -or $k -eq [ConsoleKey]::Escape) {
                Write-Host ""
                return $false
            }
        }
    } finally {
        try {
            [Console]::CursorVisible = $prevCursorVisible
        } catch { }
    }
}

function Write-DoctorLine {
    param(
        [Parameter(Mandatory = $true)][ValidateSet('OK', 'WARN', 'MISS', 'OPT')][string]$Status,
        [Parameter(Mandatory = $true)][string]$Label,
        [Parameter(Mandatory = $true)][string]$Detail,
        [string]$Hint = ''
    )
    $tag = switch ($Status) {
        'OK'   { '[OK]  ' }
        'WARN' { '[WARN]' }
        'MISS' { '[MISS]' }
        'OPT'  { '[OPT] ' }
    }
    $color = switch ($Status) {
        'OK'   { 'Green' }
        'WARN' { 'Yellow' }
        'MISS' { 'Red' }
        'OPT'  { 'DarkGray' }
    }
    Write-Host ("  {0} " -f $tag) -NoNewline -ForegroundColor $color
    Write-Host ("{0,-18}" -f $Label) -NoNewline -ForegroundColor White
    Write-Host $Detail -ForegroundColor Gray
    if (-not [string]::IsNullOrWhiteSpace($Hint)) {
        Write-Host ("         -> {0}" -f $Hint) -ForegroundColor DarkYellow
    }
}

function Invoke-DotfilesDoctor {
    $record = {
        param([string]$St, [string]$Lbl, [string]$Det, [string]$Hnt = '')
        Write-DoctorLine -Status $St -Label $Lbl -Detail $Det -Hint $Hnt
        switch ($St) {
            'OK'   { $script:docOk++ }
            'WARN' { $script:docWarn++ }
            'MISS' { $script:docMiss++ }
            'OPT'  { $script:docOpt++ }
        }
    }
    $script:docOk = 0
    $script:docWarn = 0
    $script:docMiss = 0
    $script:docOpt = 0

    Write-Host ""
    Write-Host "============================================================================" -ForegroundColor DarkCyan
    Write-Host "  TRXSH04 DOTFILES DOCTOR" -ForegroundColor Cyan
    Write-Host "============================================================================" -ForegroundColor DarkCyan

    Write-Host ""
    Write-Host "  Desktop & Launcher" -ForegroundColor Cyan
    $glazeExe = Test-Path -LiteralPath (Join-Path $env:ProgramFiles 'glzr.io\GlazeWM\glazewm.exe')
    $glazeCmd = $null -ne (Get-Command glazewm.exe -ErrorAction SilentlyContinue)
    $glazeCfg = Test-Path -LiteralPath (Join-Path $UserProfile '.glzr\glazewm\config.yaml')
    $glazeRun = $null -ne (Get-Process -Name 'glazewm' -ErrorAction SilentlyContinue | Select-Object -First 1)
    if (($glazeExe -or $glazeCmd) -and $glazeCfg) {
        $runTxt = if ($glazeRun) { 'running' } else { 'not running' }
        $autoTxt = if (Test-RunStartupRegistered -Name 'GlazeWM') { 'autostart' } else { 'no autostart' }
        if ($autoTxt -eq 'no autostart') {
            & $record 'WARN' 'GlazeWM' "installed, config present ($runTxt, $autoTxt)" 'Run: .\install.ps1 -Only glazewm -SkipApps'
        } else {
            & $record 'OK' 'GlazeWM' "installed, config present ($runTxt, $autoTxt)" ''
        }
    } elseif ($glazeExe -or $glazeCmd) {
        & $record 'WARN' 'GlazeWM' 'installed, config missing' 'Run: .\install.ps1 -Only glazewm -SkipApps'
    } else {
        & $record 'MISS' 'GlazeWM' 'not installed' 'Run: .\install.ps1 -Only glazewm'
    }

    $gtCmd = Get-Command glazetiler.exe -ErrorAction SilentlyContinue | Select-Object -First 1
    $gtCargo = Join-Path $UserProfile '.cargo\bin\glazetiler.exe'
    if ($gtCmd -or (Test-Path -LiteralPath $gtCargo)) {
        & $record 'OK' 'GlazeTiler' 'installed' ''
    } else {
        & $record 'WARN' 'GlazeTiler' 'not found' 'cargo install --git https://github.com/Dutch-Raptor/glazetiler.git'
    }

    $yasbInstalled = (Test-Path -LiteralPath (Join-Path $env:ProgramFiles 'YASB\yasb.exe')) -or ($null -ne (Get-Command yasb.exe -ErrorAction SilentlyContinue))
    $yasbCfg = Test-Path -LiteralPath (Join-Path $UserProfile '.config\yasb\config.yaml')
    $pyExe = Find-PythonExe
    $hasPyQt6 = $false
    if ($pyExe) {
        $prevErr = $ErrorActionPreference
        $ErrorActionPreference = 'Continue'
        try {
            $null = & $pyExe -c "import PyQt6" 2>$null
            if ($LASTEXITCODE -eq 0) { $hasPyQt6 = $true }
        } catch {
            $hasPyQt6 = $false
        } finally {
            $ErrorActionPreference = $prevErr
        }
    }
    $needsPyQt6 = Test-AntigravityInstalled
    if ($yasbInstalled -and $yasbCfg -and ($hasPyQt6 -or -not $needsPyQt6)) {
        $yasbAuto = Test-RunStartupRegistered -Name 'YASB'
        $yasbDetail = if ($hasPyQt6) { 'installed, config present, PyQt6 ready' } else { 'installed, config present' }
        if ($yasbAuto) {
            & $record 'OK' 'YASB' "$yasbDetail (autostart)" ''
        } else {
            & $record 'WARN' 'YASB' "$yasbDetail (no autostart)" 'Run: .\install.ps1 -Only yasb -SkipApps'
        }
    } elseif ($yasbInstalled -and $yasbCfg) {
        & $record 'WARN' 'YASB' 'installed, PyQt6 missing (needed for agy popup)' 'Run: pip install PyQt6'
    } elseif ($yasbInstalled) {
        & $record 'WARN' 'YASB' 'installed, config missing' 'Run: .\install.ps1 -Only yasb -SkipApps'
    } else {
        & $record 'MISS' 'YASB' 'not installed' 'Run: .\install.ps1 -Only yasb'
    }

    $flExe = Find-FlowLauncherExe
    $flCfg = Test-Path -LiteralPath (Join-Path $AppData 'FlowLauncher\Settings\Settings.json')
    if ($flExe -and $flCfg) {
        $flAuto = Test-RunStartupRegistered -Name 'Flow.Launcher'
        if ($flAuto) {
            & $record 'OK' 'Flow Launcher' 'installed, Settings.json present (autostart)' ''
        } else {
            & $record 'WARN' 'Flow Launcher' 'installed, Settings.json present (no autostart)' 'Run: .\install.ps1 -Only flow-launcher -SkipApps'
        }
    } elseif ($flExe) {
        & $record 'WARN' 'Flow Launcher' 'installed, Settings.json missing' 'Run: .\install.ps1 -Only flow-launcher -SkipApps'
    } else {
        & $record 'MISS' 'Flow Launcher' 'not installed' 'Run: .\install.ps1 -Only flow-launcher'
    }

    $evExe = Find-EverythingExe
    $evSvc = Get-Service -Name 'Everything' -ErrorAction SilentlyContinue
    $evCfg = Test-Path -LiteralPath (Join-Path $AppData 'Everything\Everything.ini')
    if ($evExe -and $evSvc -and $evSvc.Status -eq 'Running' -and $evCfg) {
        & $record 'OK' 'Everything' 'installed, service running, config present' ''
    } elseif ($evExe -and $evSvc -and $evSvc.Status -eq 'Running') {
        & $record 'WARN' 'Everything' 'installed, service running, Everything.ini missing' 'Run: .\install.ps1 -Only everything -SkipApps'
    } elseif ($evExe -and $evSvc) {
        & $record 'WARN' 'Everything' "installed, service is $($evSvc.Status)" 'Open Everything Options -> enable Everything Service'
    } elseif ($evExe) {
        & $record 'WARN' 'Everything' 'installed, Everything Service missing' 'Run: .\install.ps1 -Only everything -SkipApps (click Yes on UAC)'
    } else {
        & $record 'MISS' 'Everything' 'not installed' 'Run: .\install.ps1 -Only everything'
    }

    $whExe = Test-Path -LiteralPath (Join-Path $env:ProgramFiles 'Windhawk\windhawk.exe')
    $whSvc = Get-Service -Name 'Windhawk' -ErrorAction SilentlyContinue
    $expectedMods = @()
    if (-not [string]::IsNullOrWhiteSpace($PSScriptRoot)) {
        $modsJsonDocPath = Join-Path $PSScriptRoot 'windhawk\mods.json'
        if (Test-Path -LiteralPath $modsJsonDocPath) {
            try {
                $docMods = @(ConvertFrom-JsonArray -JsonText (Read-Utf8Text -Path $modsJsonDocPath))
                $expectedMods = @($docMods | ForEach-Object { [string]$_.id } | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
            } catch {
                $expectedMods = @()
            }
        }
    }
    if ($expectedMods.Count -eq 0) {
        $expectedMods = @(
            'explorer-details-better-file-sizes',
            'overhaulded-alt-tab',
            'taskbar-autohide-instant-show',
            'taskbar-tray-system-icon-tweaks',
            'taskbar-volume-control',
            'windows-11-file-explorer-styler',
            'windows-11-notification-center-styler',
            'windows-11-settings-styler',
            'windows-11-start-menu-styler',
            'windows-11-taskbar-styler'
        )
    }
    $compiledMods = 0
    try {
        $hklm64 = [Microsoft.Win32.RegistryKey]::OpenBaseKey([Microsoft.Win32.RegistryHive]::LocalMachine, [Microsoft.Win32.RegistryView]::Registry64)
        try {
            $modsKey = $hklm64.OpenSubKey('SOFTWARE\Windhawk\Engine\Mods')
            if ($modsKey) {
                try {
                    foreach ($mid in $expectedMods) {
                        $mk = $modsKey.OpenSubKey($mid)
                        if ($mk) {
                            try {
                                $libName = $mk.GetValue('LibraryFileName')
                                if ($libName -is [string] -and -not [string]::IsNullOrWhiteSpace($libName)) {
                                    $compiledMods++
                                }
                            } finally {
                                $mk.Close()
                            }
                        }
                    }
                } finally {
                    $modsKey.Close()
                }
            }
        } finally {
            $hklm64.Close()
        }
    } catch { }
    if ($whExe -and $whSvc -and $whSvc.Status -eq 'Running' -and $compiledMods -eq $expectedMods.Count) {
        & $record 'OK' 'Windhawk' "service running, $compiledMods/$($expectedMods.Count) mods active" ''
    } elseif ($whExe) {
        $svcTxt = if ($whSvc) { "service $($whSvc.Status)" } else { 'service missing' }
        & $record 'WARN' 'Windhawk' "$svcTxt, $compiledMods/$($expectedMods.Count) mods compiled" 'Run: .\install.ps1 -Only windhawk -SkipApps (accept UAC)'
    } else {
        & $record 'MISS' 'Windhawk' 'not installed' 'Run: .\install.ps1 -Only windhawk'
    }

    $wpDir = Join-Path $UserProfile 'Wallpapers'
    $wpCnt = 0
    if (Test-Path -LiteralPath $wpDir) {
        $wpCnt = @(Get-ChildItem -LiteralPath $wpDir -File -ErrorAction SilentlyContinue | Where-Object { $_.Extension -match '^\.(png|jpg|jpeg|webp|gif|bmp|avif)$' }).Count
    }
    if ($wpCnt -gt 0) {
        & $record 'OK' 'Wallpapers' "$wpCnt image(s) in ~/Wallpapers" ''
    } else {
        & $record 'WARN' 'Wallpapers' 'no images in ~/Wallpapers' 'Run: .\install.ps1 -Only wallpapers'
    }

    Write-Host ""
    Write-Host "  Terminal & Shell" -ForegroundColor Cyan
    $pwshExe = Find-PwshExe
    $psProfile = Test-Path -LiteralPath (Join-Path $UserProfile 'Documents\PowerShell\Microsoft.PowerShell_profile.ps1')
    if ($pwshExe -and $psProfile) {
        & $record 'OK' 'PowerShell 7' 'installed, profile present' ''
    } elseif ($pwshExe) {
        & $record 'WARN' 'PowerShell 7' 'installed, profile missing' 'Run: .\install.ps1 -Only powershell -SkipApps'
    } else {
        & $record 'MISS' 'PowerShell 7' 'not installed' 'Run: .\install.ps1 -Only powershell'
    }

    $ompExe = Find-OhMyPoshExe
    $ompCache = Test-Path -LiteralPath (Join-Path $UserProfile '.omp.ps1')
    if ($ompExe -and $ompCache) {
        & $record 'OK' 'Oh My Posh' 'installed, ~/.omp.ps1 cached' ''
    } elseif ($ompExe) {
        & $record 'WARN' 'Oh My Posh' 'installed, ~/.omp.ps1 missing' 'Run: .\install.ps1 -Only powershell -SkipApps'
    } else {
        & $record 'MISS' 'Oh My Posh' 'not installed' 'Run: .\install.ps1 -Only powershell'
    }

    $hasEza = $null -ne (Get-Command eza.exe -ErrorAction SilentlyContinue)
    $hasFzf = $null -ne (Get-Command fzf.exe -ErrorAction SilentlyContinue)
    $ps7PsFzfDir = Join-Path $UserProfile 'Documents\PowerShell\Modules\PSFzf'
    $hasPsFzf = (Test-Path -LiteralPath $ps7PsFzfDir) -or ($null -ne (Get-Module -ListAvailable -Name PSFzf -ErrorAction SilentlyContinue | Select-Object -First 1))
    if ($hasEza -and $hasFzf -and $hasPsFzf) {
        & $record 'OK' 'CLI Helpers' 'eza, fzf, PSFzf ready' ''
    } else {
        $missCli = @()
        if (-not $hasEza) { $missCli += 'eza' }
        if (-not $hasFzf) { $missCli += 'fzf' }
        if (-not $hasPsFzf) { $missCli += 'PSFzf' }
        & $record 'WARN' 'CLI Helpers' "missing: $($missCli -join ', ')" 'Run: .\install.ps1 -Only powershell'
    }

    if (Test-JetBrainsNerdFontInstalled) {
        & $record 'OK' 'Nerd Font' 'JetBrainsMono Nerd Font installed' ''
    } else {
        & $record 'WARN' 'Nerd Font' 'JetBrainsMono Nerd Font missing' 'Run: .\install.ps1 -Only windows-terminal'
    }

    $wtExe = $null -ne (Get-Command wt.exe -ErrorAction SilentlyContinue)
    $wtCfg = Test-Path -LiteralPath (Join-Path $env:LOCALAPPDATA 'Packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe\LocalState\settings.json')
    if ($wtExe -and $wtCfg) {
        & $record 'OK' 'Windows Terminal' 'installed, settings.json present' ''
    } elseif ($wtExe) {
        & $record 'WARN' 'Windows Terminal' 'installed, settings.json missing' 'Run: .\install.ps1 -Only windows-terminal -SkipApps'
    } else {
        & $record 'MISS' 'Windows Terminal' 'not installed' 'Run: .\install.ps1 -Only windows-terminal'
    }

    $ffCmd = Get-Command fastfetch.exe -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    $ffDir = Join-Path $UserProfile '.config\fastfetch'
    $ffFilesOk = (Test-Path -LiteralPath (Join-Path $ffDir 'config.jsonc')) -and
        (Test-Path -LiteralPath (Join-Path $ffDir 'pond-butterfly.sixel')) -and
        (Test-Path -LiteralPath (Join-Path $ffDir 'pond-butterfly-sm.sixel'))
    if ($ffCmd -and $ffFilesOk) {
        & $record 'OK' 'Fastfetch' 'installed, Sixel assets present' ''
    } elseif ($ffCmd) {
        & $record 'WARN' 'Fastfetch' 'installed, config or sixel asset missing' 'Run: .\install.ps1 -Only fastfetch -SkipApps'
    } else {
        & $record 'MISS' 'Fastfetch' 'not installed' 'Run: .\install.ps1 -Only fastfetch'
    }

    $btopDir = Find-BtopConfigDir
    $btopCmd = ($null -ne (Get-Command btop.exe -ErrorAction SilentlyContinue)) -or
        ($null -ne (Get-Command btop4win.exe -ErrorAction SilentlyContinue)) -or
        (($null -ne $btopDir) -and (Test-Path -LiteralPath (Join-Path $btopDir 'btop4win.exe')))
    $btopCfg = ($null -ne $btopDir) -and (Test-Path -LiteralPath (Join-Path $btopDir 'btop.conf'))
    if ($btopCmd -and $btopCfg) {
        & $record 'OK' 'btop' 'installed, btop.conf present' ''
    } elseif ($btopCmd) {
        & $record 'WARN' 'btop' 'installed, btop.conf missing' 'Run: .\install.ps1 -Only btop -SkipApps'
    } else {
        & $record 'MISS' 'btop' 'not installed' 'Run: .\install.ps1 -Only btop'
    }

    Write-Host ""
    Write-Host "  Apps & Extras (optional)" -ForegroundColor Cyan
    $spicetifyExe = Find-SpicetifyExe
    $spotifyExe = Test-Path -LiteralPath (Join-Path $AppData 'Spotify\Spotify.exe')
    $storeSpotifyPkg = Get-AppxPackage -Name 'SpotifyAB.SpotifyMusic' -ErrorAction SilentlyContinue
    $hasMpManifest = Test-Path -LiteralPath (Join-Path $AppData 'spicetify\CustomApps\marketplace\manifest.json')
    $hasHazyCss = Test-Path -LiteralPath (Join-Path $AppData 'spicetify\Themes\Hazy\user.css')
    if (($null -ne $storeSpotifyPkg) -and (-not $spotifyExe)) {
        & $record 'WARN' 'Spicetify' 'Microsoft Store Spotify detected (unsupported)' 'Get-AppxPackage *SpotifyAB.SpotifyMusic* | Remove-AppxPackage; winget install --id Spotify.Spotify -e'
    } elseif ($spicetifyExe -and $spotifyExe -and $hasMpManifest -and $hasHazyCss) {
        & $record 'OK' 'Spicetify' 'CLI, Marketplace, Hazy & Spotify website exe ready' ''
    } elseif ($spicetifyExe -or $spotifyExe -or $hasMpManifest -or $hasHazyCss) {
        $spMissing = New-Object System.Collections.Generic.List[string]
        if (-not $spotifyExe) { [void]$spMissing.Add('Spotify .exe') }
        if (-not $spicetifyExe) { [void]$spMissing.Add('CLI') }
        if (-not $hasMpManifest) { [void]$spMissing.Add('Marketplace') }
        if (-not $hasHazyCss) { [void]$spMissing.Add('Hazy theme') }
        & $record 'WARN' 'Spicetify' ("missing: " + ($spMissing -join ', ')) 'Run: .\install.ps1 -Only spicetify'
    } else {
        & $record 'OPT' 'Spicetify' 'not installed (optional)' ''
    }

    $zenExe = Find-ZenExe
    $zenProf = Find-ZenProfileDir
    $hasSuperPins = $false
    if ($zenProf) {
        $zmPath = Join-Path $zenProf 'zen-themes.json'
        if (Test-Path -LiteralPath $zmPath) {
            try {
                $zmText = [System.IO.File]::ReadAllText($zmPath, [System.Text.Encoding]::UTF8)
                if ($zmText -match 'ad97bb70-0066-4e42-9b5f-173a5e42c6fc') { $hasSuperPins = $true }
            } catch { }
        }
    }
    if ($zenExe -and $hasSuperPins) {
        & $record 'OK' 'Zen Browser' 'installed, SuperPins mod present' ''
    } elseif ($zenExe) {
        & $record 'WARN' 'Zen Browser' 'installed, SuperPins mod missing' 'Run: .\install.ps1 -Only zen -SkipApps'
    } else {
        & $record 'OPT' 'Zen Browser' 'not installed (optional)' ''
    }

    if (Test-AntigravityInstalled) {
        & $record 'OK' 'Antigravity' 'installed' ''
    } else {
        & $record 'OPT' 'Antigravity' 'not installed (optional)' ''
    }

    $hasArgus = (Test-Path -LiteralPath (Join-Path $env:LOCALAPPDATA 'Programs\Argus\argus.exe')) -or (Test-Path -LiteralPath (Join-Path $env:ProgramFiles 'Argus\argus.exe')) -or ($null -ne (Get-Command argus.exe -ErrorAction SilentlyContinue))
    if ($hasArgus) {
        & $record 'OK' 'Argus' 'installed' ''
    } else {
        & $record 'OPT' 'Argus' 'not installed (optional)' ''
    }

    if (Test-ZapFastInstalled) {
        & $record 'OK' 'ZapFast' 'installed' ''
    } else {
        & $record 'OPT' 'ZapFast' 'not installed (optional)' ''
    }

    Write-Host ""
    Write-Host "----------------------------------------------------------------------------" -ForegroundColor DarkGray
    Write-Host ("  OK: {0}  |  Warn: {1}  |  Missing: {2}  |  Optional not installed: {3}" -f $script:docOk, $script:docWarn, $script:docMiss, $script:docOpt) -ForegroundColor Cyan
    Write-Host "----------------------------------------------------------------------------" -ForegroundColor DarkGray
    Write-Host ""
}

function Get-LegacyBackupTarget {
    param([Parameter(Mandatory = $true)][string]$RelativeName)
    $rel = $RelativeName.Replace('/', '\')
    if ($rel -eq 'glazewm\config.yaml') { return (Join-Path $UserProfile '.glzr\glazewm\config.yaml') }
    if ($rel -like 'yasb\*') { return (Join-Path $UserProfile ('.config\' + $rel)) }
    if ($rel -eq 'everything\Everything.ini') { return (Join-Path $AppData 'Everything\Everything.ini') }
    if ($rel -like 'flow-launcher\*') { return (Join-Path $AppData ('FlowLauncher\' + $rel.Substring(14))) }
    if ($rel -like 'spicetify\*') { return (Join-Path $AppData ('spicetify\' + $rel.Substring(10))) }
    if ($rel -eq 'powershell\Microsoft.PowerShell_profile.ps1') { return (Join-Path $UserProfile 'Documents\PowerShell\Microsoft.PowerShell_profile.ps1') }
    if ($rel -eq 'powershell\tokyonight_storm.omp.json') { return (Join-Path $UserProfile 'tokyonight_storm.omp.json') }
    if ($rel -eq 'powershell\.omp.ps1') { return (Join-Path $UserProfile '.omp.ps1') }
    if ($rel -eq 'windows-terminal\settings.json') { return (Join-Path $env:LOCALAPPDATA 'Packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe\LocalState\settings.json') }
    if ($rel -like 'fastfetch\*') { return (Join-Path $UserProfile ('.config\' + $rel)) }
    if ($rel -eq 'btop\btop.conf') {
        $bd = Find-BtopConfigDir
        if ($bd) { return (Join-Path $bd 'btop.conf') }
        return $null
    }
    if ($rel -like 'zen\*') {
        $zp = Find-ZenProfileDir
        if ($zp) { return (Join-Path $zp $rel.Substring(4)) }
        return $null
    }
    if ($rel -eq 'taskbar\UserPinnedTaskBar') {
        return (Join-Path $AppData 'Microsoft\Internet Explorer\Quick Launch\User Pinned\TaskBar')
    }
    return $null
}

function Invoke-DotfilesRollback {
    param([string]$BackupId = '')

    $backupsBase = Join-Path $UserProfile '.dotfiles-backup'
    if (-not (Test-Path -LiteralPath $backupsBase)) {
        Write-Host "No backups found at $backupsBase." -ForegroundColor Yellow
        return
    }
    $dirs = @(Get-ChildItem -LiteralPath $backupsBase -Directory -ErrorAction SilentlyContinue | Sort-Object Name -Descending)
    if ($dirs.Count -eq 0) {
        Write-Host "No backup folders found in $backupsBase." -ForegroundColor Yellow
        return
    }

    $chosen = $null
    if (-not [string]::IsNullOrWhiteSpace($BackupId)) {
        if ($BackupId.ToLowerInvariant() -eq 'latest') {
            $chosen = $dirs[0]
        } else {
            $chosen = $dirs | Where-Object { $_.Name -eq $BackupId } | Select-Object -First 1
            if ($null -eq $chosen) {
                Write-Host "Backup '$BackupId' not found in $backupsBase." -ForegroundColor Red
                Write-Host ("Available backups: " + (($dirs | ForEach-Object { $_.Name }) -join ', ')) -ForegroundColor DarkGray
                return
            }
        }
    } else {
        Write-Host ""
        Write-Host "============================================================================" -ForegroundColor DarkCyan
        Write-Host "  TRXSH04 DOTFILES ROLLBACK" -ForegroundColor Cyan
        Write-Host "============================================================================" -ForegroundColor DarkCyan
        Write-Host ""
        for ($i = 0; $i -lt $dirs.Count; $i++) {
            $d = $dirs[$i]
            $subNames = @(Get-ChildItem -LiteralPath $d.FullName -Directory -ErrorAction SilentlyContinue | ForEach-Object { $_.Name })
            $fileCnt = @(Get-ChildItem -LiteralPath $d.FullName -Recurse -File -ErrorAction SilentlyContinue | Where-Object { $_.Name -ne 'manifest.json' }).Count
            $tag = if ($i -eq 0) { ' [latest]' } else { '' }
            Write-Host ("  [{0}] {1}{2}  ({3} file(s): {4})" -f ($i + 1), $d.Name, $tag, $fileCnt, ($subNames -join ', ')) -ForegroundColor White
        }
        Write-Host ""
        $choice = Read-Host "Select backup number to restore (or 'q' to cancel)"
        if ([string]::IsNullOrWhiteSpace($choice) -or $choice.Trim().ToLowerInvariant() -eq 'q') {
            Write-Host "Rollback cancelled." -ForegroundColor Yellow
            return
        }
        $idx = 0
        if (-not [int]::TryParse($choice.Trim(), [ref]$idx) -or $idx -lt 1 -or $idx -gt $dirs.Count) {
            Write-Host "Invalid selection '$choice'." -ForegroundColor Red
            return
        }
        $chosen = $dirs[$idx - 1]
    }

    Write-Host ""
    Write-Host "Restoring backup: $($chosen.FullName)" -ForegroundColor Cyan
    $restoredCount = 0
    $failedCount = 0
    $restartExplorer = $false
    $restartEverything = $false
    $everythingExeForRestart = $null
    $restartFlow = $false
    $flowExeForRestart = $null
    $reloadGlaze = $false
    $stoppedEverything = $false
    $stoppedFlow = $false
    $handledRels = @{}

    $prepareTarget = {
        param([string]$RelLow)
        if ($RelLow -eq 'everything\everything.ini' -and -not $stoppedEverything) {
            $stoppedEverything = $true
            $evExeStop = Find-EverythingExe
            $curSid = [System.Diagnostics.Process]::GetCurrentProcess().SessionId
            $evProcs = @(Get-Process -Name 'Everything' -ErrorAction SilentlyContinue | Where-Object { $_.SessionId -eq $curSid })
            if ($evProcs.Count -gt 0) {
                Write-Host "  [INFO] Stopping Everything before restoring Everything.ini..." -ForegroundColor DarkGray
                if ($null -ne $evExeStop) {
                    $prevEv = $ErrorActionPreference
                    $ErrorActionPreference = 'Continue'
                    try {
                        & $evExeStop -exit | Out-Null
                    } finally {
                        $ErrorActionPreference = $prevEv
                    }
                    Start-Sleep -Milliseconds 800
                }
                $evProcs = @(Get-Process -Name 'Everything' -ErrorAction SilentlyContinue | Where-Object { $_.SessionId -eq $curSid })
                if ($evProcs.Count -gt 0) {
                    $evProcs | Stop-Process -Force -ErrorAction SilentlyContinue
                    Start-Sleep -Milliseconds 300
                }
                $restartEverything = $true
                $everythingExeForRestart = $evExeStop
            }
        } elseif ($RelLow -like 'flow-launcher\*' -and -not $stoppedFlow) {
            $stoppedFlow = $true
            $flProcs = @(Get-Process -Name 'Flow.Launcher' -ErrorAction SilentlyContinue)
            if ($flProcs.Count -gt 0) {
                try { $flowExeForRestart = $flProcs[0].Path } catch { $flowExeForRestart = $null }
                Write-Host "  [INFO] Stopping Flow Launcher before restoring configs..." -ForegroundColor DarkGray
                $flProcs | Stop-Process -Force -ErrorAction SilentlyContinue
                Start-Sleep -Milliseconds 500
                $restartFlow = $true
            }
        } elseif ($RelLow -eq 'glazewm\config.yaml') {
            $reloadGlaze = $true
        }
    }

    # 1. Restore items recorded in manifest.json (exact paths)
    $manifestPath = Join-Path $chosen.FullName 'manifest.json'
    if (Test-Path -LiteralPath $manifestPath) {
        $entries = @(ConvertFrom-JsonArray -JsonText (Read-Utf8Text -Path $manifestPath))
        foreach ($ent in $entries) {
            if ($null -eq $ent -or [string]::IsNullOrWhiteSpace([string]$ent.RelativeName) -or [string]::IsNullOrWhiteSpace([string]$ent.TargetPath)) { continue }
            $rel = ([string]$ent.RelativeName).Replace('/', '\')
            $relLow = $rel.ToLowerInvariant()
            $handledRels[$relLow] = $true
            $srcItem = Join-Path $chosen.FullName $rel
            $dstItem = [string]$ent.TargetPath
            if (-not (Test-Path -LiteralPath $srcItem)) { continue }
            try {
                . $prepareTarget -RelLow $relLow
                if ([bool]$ent.IsDir -or (Test-Path -LiteralPath $srcItem -PathType Container)) {
                    Copy-DirContentsSafe -SourceDir $srcItem -DestinationDir $dstItem
                } else {
                    Ensure-Dir -Path (Split-Path -Path $dstItem -Parent)
                    Copy-Item -LiteralPath $srcItem -Destination $dstItem -Force -ErrorAction Stop
                }
                Write-Host "  [OK] $rel -> $dstItem" -ForegroundColor Green
                $restoredCount++
                if ($relLow -like 'taskbar\*') { $restartExplorer = $true }
            } catch {
                Write-Warning "Failed to restore $rel : $($_.Exception.Message)"
                $failedCount++
            }
        }
    }

    # 2. Fallback for legacy backups without manifest.json
    $taskbarDir = Join-Path $chosen.FullName 'taskbar\UserPinnedTaskBar'
    if ((Test-Path -LiteralPath $taskbarDir) -and -not $handledRels.ContainsKey('taskbar\userpinnedtaskbar')) {
        $dstTb = Get-LegacyBackupTarget -RelativeName 'taskbar\UserPinnedTaskBar'
        if ($dstTb) {
            try {
                Copy-DirContentsSafe -SourceDir $taskbarDir -DestinationDir $dstTb
                Write-Host "  [OK] taskbar\UserPinnedTaskBar -> $dstTb" -ForegroundColor Green
                $restoredCount++
                $restartExplorer = $true
            } catch {
                Write-Warning "Failed to restore taskbar pins: $($_.Exception.Message)"
                $failedCount++
            }
        }
    }

    $allFiles = @(Get-ChildItem -LiteralPath $chosen.FullName -Recurse -File -ErrorAction SilentlyContinue)
    foreach ($f in $allFiles) {
        $rel = $f.FullName.Substring($chosen.FullName.Length).TrimStart('\')
        $relLow = $rel.ToLowerInvariant()
        if ($relLow -eq 'manifest.json' -or $relLow -eq 'taskbar\taskband.reg' -or $relLow -eq 'taskbar\advanced-backup.json' -or $relLow -eq 'ui-tweaks\backup.json') { continue }
        if ($relLow -like 'taskbar\userpinnedtaskbar\*') { continue }
        if ($handledRels.ContainsKey($relLow)) { continue }
        $skipHandledDir = $false
        foreach ($hk in $handledRels.Keys) {
            if ($relLow.StartsWith($hk + '\')) { $skipHandledDir = $true; break }
        }
        if ($skipHandledDir) { continue }

        $dstPath = Get-LegacyBackupTarget -RelativeName $rel
        if ([string]::IsNullOrWhiteSpace($dstPath)) {
            Write-Host "  [SKIP] Unknown legacy target for $rel" -ForegroundColor DarkGray
            continue
        }
        try {
            . $prepareTarget -RelLow $relLow
            Ensure-Dir -Path (Split-Path -Path $dstPath -Parent)
            Copy-Item -LiteralPath $f.FullName -Destination $dstPath -Force -ErrorAction Stop
            Write-Host "  [OK] $rel -> $dstPath" -ForegroundColor Green
            $restoredCount++
        } catch {
            Write-Warning "Failed to restore $rel : $($_.Exception.Message)"
            $failedCount++
        }
    }

    # 3. Restore Taskband.reg if backed up
    $tbReg = Join-Path $chosen.FullName 'taskbar\Taskband.reg'
    if (Test-Path -LiteralPath $tbReg) {
        try {
            $prev = $ErrorActionPreference
            $ErrorActionPreference = 'Continue'
            try {
                & reg.exe import $tbReg 2>$null | Out-Null
                if ($LASTEXITCODE -eq 0) {
                    Write-Host "  [OK] Imported taskbar\Taskband.reg" -ForegroundColor Green
                    $restoredCount++
                    $restartExplorer = $true
                } else {
                    Write-Warning "reg import Taskband.reg exited with code $LASTEXITCODE"
                    $failedCount++
                }
            } finally {
                $ErrorActionPreference = $prev
            }
        } catch {
            Write-Warning "Failed to import Taskband.reg: $($_.Exception.Message)"
            $failedCount++
        }
    }

    # 4. Restore taskbar advanced toggles & Windows UI Tweaks registry snapshots
    foreach ($snapRel in @('taskbar\advanced-backup.json', 'ui-tweaks\backup.json')) {
        $snapPath = Join-Path $chosen.FullName $snapRel
        if (-not (Test-Path -LiteralPath $snapPath)) { continue }
        try {
            $snaps = @(ConvertFrom-JsonArray -JsonText (Read-Utf8Text -Path $snapPath))
            foreach ($s in $snaps) {
                if ($null -eq $s -or [string]::IsNullOrWhiteSpace([string]$s.Path) -or [string]::IsNullOrWhiteSpace([string]$s.Name)) { continue }
                try {
                    $curExisted = $false
                    $curVal = $null
                    if (Test-Path -LiteralPath ([string]$s.Path)) {
                        $curKey = Get-Item -LiteralPath ([string]$s.Path) -ErrorAction Stop
                        if ($curKey.GetValueNames() -contains ([string]$s.Name)) {
                            $curExisted = $true
                            $curVal = $curKey.GetValue([string]$s.Name)
                        }
                    }
                    if ([bool]$s.Existed) {
                        if ($curExisted -and ([string]$curVal -eq [string]$s.Value)) {
                            continue
                        }
                        if (-not (Test-Path -LiteralPath ([string]$s.Path))) {
                            New-Item -Path ([string]$s.Path) -Force | Out-Null
                        }
                        New-ItemProperty -Path ([string]$s.Path) -Name ([string]$s.Name) -Value $s.Value -PropertyType ([string]$s.Type) -Force -ErrorAction Stop | Out-Null
                    } else {
                        if (-not $curExisted) {
                            continue
                        }
                        Remove-ItemProperty -Path ([string]$s.Path) -Name ([string]$s.Name) -ErrorAction Stop
                    }
                    Write-Host "  [OK] Registry value restored: $($s.Name)" -ForegroundColor Green
                    $restoredCount++
                    $restartExplorer = $true
                } catch {
                    $isPolicyKey = ([string]$s.Path) -match 'Software\\Policies\\'
                    if ($isPolicyKey -and (-not (Test-IsAdmin)) -and ($_.Exception -is [System.UnauthorizedAccessException])) {
                        Write-Host "  [INFO] Skipped admin-only policy restore ($($s.Name)); re-run 'restore-dots' as Admin to revert it." -ForegroundColor DarkGray
                    } else {
                        Write-Warning "Could not restore registry value $($s.Name): $($_.Exception.Message)"
                        $failedCount++
                    }
                }
            }
        } catch {
            Write-Warning "Could not read $snapRel : $($_.Exception.Message)"
            $failedCount++
        }
    }

    if ($restartEverything) {
        if ($null -eq $everythingExeForRestart -or -not (Test-Path -LiteralPath $everythingExeForRestart)) {
            $everythingExeForRestart = Find-EverythingExe
        }
        if ($null -ne $everythingExeForRestart -and (Test-Path -LiteralPath $everythingExeForRestart)) {
            Start-Process -FilePath $everythingExeForRestart -ArgumentList '-startup' | Out-Null
            Write-Host "  [INFO] Restarted Everything in background (-startup)." -ForegroundColor DarkGray
        }
    }

    if ($restartFlow) {
        if ($null -eq $flowExeForRestart -or -not (Test-Path -LiteralPath $flowExeForRestart)) {
            $flowExeForRestart = Find-FlowLauncherExe
        }
        if ($null -ne $flowExeForRestart -and (Test-Path -LiteralPath $flowExeForRestart)) {
            Start-Process -FilePath $flowExeForRestart | Out-Null
            Write-Host "  [INFO] Restarted Flow Launcher." -ForegroundColor DarkGray
        }
    }

    if ($reloadGlaze) {
        $curSid = [System.Diagnostics.Process]::GetCurrentProcess().SessionId
        $gwRunProcs = @(Get-Process -Name 'glazewm' -ErrorAction SilentlyContinue | Where-Object { $_.SessionId -eq $curSid })
        if ($gwRunProcs.Count -gt 0) {
            $gwReloadExe = Join-Path $env:ProgramFiles 'glzr.io\GlazeWM\glazewm.exe'
            if (-not (Test-Path -LiteralPath $gwReloadExe)) {
                $gwCmd = Get-Command glazewm.exe -ErrorAction SilentlyContinue | Select-Object -First 1
                if ($null -ne $gwCmd) { $gwReloadExe = $gwCmd.Source }
            }
            if ($null -ne $gwReloadExe -and (Test-Path -LiteralPath $gwReloadExe)) {
                $prevGw = $ErrorActionPreference
                $ErrorActionPreference = 'Continue'
                try {
                    & $gwReloadExe command wm-reload-config 2>$null | Out-Null
                    Write-Host "  [INFO] Reloaded GlazeWM config." -ForegroundColor DarkGray
                } catch { } finally {
                    $ErrorActionPreference = $prevGw
                }
            }
        }
    }

    if ($restartExplorer) {
        Write-Host "  [INFO] Restarting Explorer to apply restored taskbar/UI settings..." -ForegroundColor DarkGray
        Stop-Process -Name 'explorer' -Force -ErrorAction SilentlyContinue
        Start-Sleep -Milliseconds 1200
        if (@(Get-Process -Name 'explorer' -ErrorAction SilentlyContinue).Count -eq 0) {
            Start-Process -FilePath 'explorer.exe' | Out-Null
        }
    }

    Write-Host ""
    Write-Host "Rollback complete: $restoredCount restored, $failedCount failed." -ForegroundColor Cyan
}

# ==============================================================================
# Determine RepoRoot (local clone vs remote zip)
# ==============================================================================
$TempDir = $null
$TempZip = $null
$RepoRoot = $null

try {
    if ($Check) {
        Invoke-DotfilesDoctor
        return
    }
    if ($Rollback) {
        Invoke-DotfilesRollback -BackupId $BackupId
        return
    }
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
        [PSCustomObject]@{
            Key            = 'glazewm'
            Name           = 'GlazeWM'
            Category       = 'Desktop & Launcher'
            Tag            = ''
            Summary        = 'Tiling window manager + GlazeTiler auto-tiling'
            Downloads      = @('GlazeWM', 'Rustup + GlazeTiler (cargo)', 'JetBrainsMono Nerd Font')
            Configs        = '~/.glzr/glazewm/config.yaml'
            InstalledState = 'new'
            Selected       = $true
        },
        [PSCustomObject]@{
            Key            = 'yasb'
            Name           = 'YASB'
            Category       = 'Desktop & Launcher'
            Tag            = ''
            Summary        = 'Top status bar with workspaces, clock, audio & widgets'
            Downloads      = @('YASB', 'Python 3.13 + PyQt6 (pip)', 'JetBrainsMono Nerd Font')
            Configs        = '~/.config/yasb/ (auto-hides agy_usage if no Antigravity)'
            InstalledState = 'new'
            Selected       = $true
        },
        [PSCustomObject]@{
            Key            = 'flow-launcher'
            Name           = 'Flow Launcher'
            Category       = 'Desktop & Launcher'
            Tag            = ''
            Summary        = 'Spotlight-style launcher wired to Everything search'
            Downloads      = @('Flow Launcher', 'Everything', 'JetBrainsMono Nerd Font')
            Configs        = 'Settings, tb.xaml theme, 5 plugins auto-installed'
            InstalledState = 'new'
            Selected       = $true
        },
        [PSCustomObject]@{
            Key            = 'everything'
            Name           = 'Everything'
            Category       = 'Desktop & Launcher'
            Tag            = ''
            Summary        = 'Instant NTFS file search backend for Flow Launcher'
            Downloads      = @('Everything')
            Configs        = 'Everything.ini + background startup & service'
            InstalledState = 'new'
            Selected       = $true
        },
        [PSCustomObject]@{
            Key            = 'windhawk'
            Name           = 'Windhawk'
            Category       = 'Desktop & Launcher'
            Tag            = '[UAC prompt]'
            Summary        = '10 Windows 11 UI mods (taskbar, explorer, alt-tab, menu)'
            Downloads      = @('Windhawk')
            Configs        = '10 precompiled mods + HKLM settings (auto-installed)'
            InstalledState = 'new'
            Selected       = $true
        },
        [PSCustomObject]@{
            Key            = 'wallpapers'
            Name           = 'Wallpapers'
            Category       = 'Desktop & Launcher'
            Tag            = ''
            Summary        = 'Copies curated compressed wallpapers to ~/Wallpapers'
            Downloads      = @()
            Configs        = 'Compressed wallpapers -> ~/Wallpapers'
            InstalledState = 'new'
            Selected       = $true
        },
        [PSCustomObject]@{
            Key            = 'powershell'
            Name           = 'PowerShell 7 + Oh My Posh'
            Category       = 'Terminal & Shell'
            Tag            = ''
            Summary        = 'Modern PS7 shell with TokyoNight prompt, eza & fzf'
            Downloads      = @('PowerShell 7', 'Oh My Posh', 'eza', 'fzf', 'PSFzf (module)', 'JetBrainsMono Nerd Font')
            Configs        = 'Guarded PS7 profile, OMP theme, regenerated .omp.ps1'
            InstalledState = 'new'
            Selected       = $true
        },
        [PSCustomObject]@{
            Key            = 'windows-terminal'
            Name           = 'Windows Terminal'
            Category       = 'Terminal & Shell'
            Tag            = ''
            Summary        = 'TokyoNightStorm colors, acrylic blur & Nerd Font'
            Downloads      = @('Windows Terminal', 'JetBrainsMono Nerd Font')
            Configs        = 'Windows Terminal settings.json (auto-detects pwsh.exe)'
            InstalledState = 'new'
            Selected       = $true
        },
        [PSCustomObject]@{
            Key            = 'fastfetch'
            Name           = 'Fastfetch'
            Category       = 'Terminal & Shell'
            Tag            = ''
            Summary        = 'Pond butterfly system summary (Sixel art, GlazeWM + aligned layout)'
            Downloads      = @('Fastfetch', 'JetBrainsMono Nerd Font')
            Configs        = '~/.config/fastfetch/ (config.jsonc + sixel/png/braille)'
            InstalledState = 'new'
            Selected       = $true
        },
        [PSCustomObject]@{
            Key            = 'btop'
            Name           = 'btop'
            Category       = 'Terminal & Shell'
            Tag            = ''
            Summary        = 'Terminal-themed system monitor with Braille graphs'
            Downloads      = @('btop4win', 'JetBrainsMono Nerd Font')
            Configs        = 'btop.conf (TTY theme, transparent, rounded corners)'
            InstalledState = 'new'
            Selected       = $true
        },
        [PSCustomObject]@{
            Key            = 'spicetify'
            Name           = 'Spicetify'
            Category       = 'Apps & Extras'
            Tag            = ''
            Summary        = 'Spotify Hazy theme + Marketplace (website .exe only)'
            Downloads      = @('Spotify (website .exe)', 'Spicetify CLI + Marketplace')
            Configs        = 'config-xpui.ini (preserves backup) + Hazy theme'
            InstalledState = 'new'
            Selected       = $true
        },
        [PSCustomObject]@{
            Key            = 'zen'
            Name           = 'Zen Browser'
            Category       = 'Apps & Extras'
            Tag            = '[optional]'
            Summary        = '10 Zen Mods, shortcuts & UI prefs (no pins or history)'
            Downloads      = @('Zen Browser')
            Configs        = 'zen-themes.json, customKeys.json, chrome/, user.js'
            InstalledState = 'new'
            Selected       = $false
        },
        [PSCustomObject]@{
            Key            = 'antigravity'
            Name           = 'Google Antigravity'
            Category       = 'Apps & Extras'
            Tag            = '[optional]'
            Summary        = 'Installs Antigravity (powers YASB live quota widget)'
            Downloads      = @('Google Antigravity')
            Configs        = 'App install only'
            InstalledState = 'new'
            Selected       = $false
        },
        [PSCustomObject]@{
            Key            = 'argus'
            Name           = 'Argus (Task Manager)'
            Category       = 'Apps & Extras'
            Tag            = '[optional]'
            Summary        = 'Modern Rust Task Manager replacement'
            Downloads      = @('Argus')
            Configs        = 'App install only'
            InstalledState = 'new'
            Selected       = $false
        },
        [PSCustomObject]@{
            Key            = 'zapfast'
            Name           = 'ZapFast (WhatsApp)'
            Category       = 'Apps & Extras'
            Tag            = '[optional]'
            Summary        = 'Lightweight native Rust WhatsApp desktop client'
            Downloads      = @('ZapFast (GitHub MSI)')
            Configs        = 'App install only'
            InstalledState = 'new'
            Selected       = $false
        },
        [PSCustomObject]@{
            Key            = 'taskbar'
            Name           = 'Clean Taskbar'
            Category       = 'Apps & Extras'
            Tag            = '[optional]'
            Summary        = 'Unpins taskbar apps & hides Widgets/Chat/Task View'
            Downloads      = @()
            Configs        = 'Backs up pins & Taskband.reg before clearing'
            InstalledState = 'action'
            Selected       = $false
        },
        [PSCustomObject]@{
            Key            = 'ui-tweaks'
            Name           = 'Windows UI Tweaks'
            Category       = 'Apps & Extras'
            Tag            = '[optional]'
            Summary        = 'Dark Mode, file extensions, Snap Assist & Bing search off'
            Downloads      = @()
            Configs        = 'Snapshots HKCU keys so -Rollback restores them'
            InstalledState = 'action'
            Selected       = $false
        }
    )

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
    $deferredEverythingExe = ''
    $pythonwPath = Detect-PythonwPath
    $isAdmin = Test-IsAdmin

    $currentUserSid = try { [Security.Principal.WindowsIdentity]::GetCurrent().User.Value } catch { '' }
    $wantPrivStartPolicy = (-not $isAdmin) -and ($selectedKeys -contains 'ui-tweaks')
    $privStartPolicyApplied = $false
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

    # ==============================================================================
    # Optional App & Font Installation
    # ==============================================================================
    if ($doInstallApps) {
        Write-Host "--- Checking / Installing Apps & Fonts ---" -ForegroundColor Cyan

        if ($selectedKeys -contains 'glazewm') {
            Install-WingetPackage -Id 'glzr-io.glazewm' -Label 'GlazeWM' -Summary $summary
            Install-GlazeTiler -Summary $summary
        }
        if ($selectedKeys -contains 'yasb') {
            Install-WingetPackage -Id 'AmN.yasb' -Label 'YASB' -Summary $summary
            if (($selectedKeys -contains 'antigravity') -or (Test-AntigravityInstalled)) {
                Install-PyQt6 -Summary $summary
            } else {
                Write-Host "  [SKIP] Python/PyQt6 not needed (Antigravity not selected/installed)." -ForegroundColor DarkGray
            }
        }
        if ($selectedKeys -contains 'flow-launcher') {
            Install-WingetPackage -Id 'Flow-Launcher.Flow-Launcher' -Label 'Flow Launcher' -Summary $summary
        }
        if (($selectedKeys -contains 'everything') -or ($selectedKeys -contains 'flow-launcher')) {
            Install-WingetPackage -Id 'voidtools.Everything' -Label 'Everything (Flow Launcher search backend)' -Summary $summary
        }
        if ($selectedKeys -contains 'powershell') {
            Install-WingetPackage -Id 'Microsoft.PowerShell' -Label 'PowerShell 7' -Summary $summary
            Install-WingetPackage -Id 'JanDeDobbeleer.OhMyPosh' -Label 'Oh My Posh' -Summary $summary
            Install-WingetPackage -Id 'eza-community.eza' -Label 'eza (modern ls)' -Summary $summary
            Install-WingetPackage -Id 'junegunn.fzf' -Label 'fzf (fuzzy finder)' -Summary $summary
            Install-PSFzfModule -Summary $summary
        }
        if ($selectedKeys -contains 'windows-terminal') {
            Install-WingetPackage -Id 'Microsoft.WindowsTerminal' -Label 'Windows Terminal' -Summary $summary
        }
        if ($selectedKeys -contains 'fastfetch') {
            Install-WingetPackage -Id 'Fastfetch-cli.Fastfetch' -Label 'Fastfetch' -Summary $summary
        }
        if ($selectedKeys -contains 'btop') {
            Install-WingetPackage -Id 'aristocratos.btop4win' -Label 'btop4win' -Summary $summary
        }
        if ($selectedKeys -contains 'zen') {
            Install-WingetPackage -Id 'Zen-Team.Zen-Browser' -Label 'Zen Browser' -Summary $summary
        }
        if ($selectedKeys -contains 'antigravity') {
            Install-WingetPackage -Id 'Google.Antigravity' -Label 'Google Antigravity' -Summary $summary
        }
        if ($selectedKeys -contains 'argus') {
            Install-WingetPackage -Id 'Ray-lea.Argus' -Label 'Argus (Task Manager)' -Summary $summary
        }
        if ($selectedKeys -contains 'zapfast') {
            Install-ZapFast -Summary $summary
        }
        if ($selectedKeys -contains 'windhawk') {
            Install-WingetPackage -Id 'RamenSoftware.Windhawk' -Label 'Windhawk' -Summary $summary
        }
        if ($selectedKeys -contains 'spicetify') {
            $storeSpotify = Get-AppxPackage -Name 'SpotifyAB.SpotifyMusic' -ErrorAction SilentlyContinue
            $spotifyExe = Join-Path $AppData 'Spotify\Spotify.exe'
            if ($null -ne $storeSpotify) {
                Write-Warning "Microsoft Store version of Spotify detected (SpotifyAB.SpotifyMusic). Spicetify does NOT support the Store version -- please uninstall it and use the website version."
                if (-not (Test-IsAdmin)) {
                    $doRemoveStore = $false
                    if (-not $nonInteractive) {
                        $rmAns = Read-Host "  Remove Microsoft Store Spotify now so the website version can install? (Y/n)"
                        $rmTrim = if ($null -ne $rmAns) { $rmAns.Trim().ToLowerInvariant() } else { '' }
                        $doRemoveStore = ($rmTrim -eq '') -or ($rmTrim -eq 'y') -or ($rmTrim -eq 'yes')
                    } elseif ((-not $All) -and (-not (Test-Path -LiteralPath $spotifyExe))) {
                        $doRemoveStore = $true
                        Write-Host "  [INFO] Removing Microsoft Store Spotify so website Spotify can install..." -ForegroundColor Cyan
                    }
                    if ($doRemoveStore) {
                        try {
                            Stop-Process -Name 'Spotify' -Force -ErrorAction SilentlyContinue
                            Get-AppxPackage -Name 'SpotifyAB.SpotifyMusic' -ErrorAction SilentlyContinue | Remove-AppxPackage -ErrorAction Stop
                            Start-Sleep -Milliseconds 800
                            $storeSpotify = Get-AppxPackage -Name 'SpotifyAB.SpotifyMusic' -ErrorAction SilentlyContinue
                            if ($null -eq $storeSpotify) {
                                Write-Host "  [OK] Removed Microsoft Store Spotify." -ForegroundColor Green
                                [void]$summary.Add("[OK] Removed Microsoft Store Spotify.")
                            } else {
                                Write-Warning "Microsoft Store Spotify is still installed after removal attempt."
                                [void]$summary.Add("[WARN] Microsoft Store Spotify could not be removed automatically.")
                            }
                        } catch {
                            Write-Warning "Failed to remove Microsoft Store Spotify: $($_.Exception.Message)"
                            [void]$summary.Add("[WARN] Failed to remove Microsoft Store Spotify: $($_.Exception.Message)")
                        }
                    }
                }
                if ($null -ne $storeSpotify) {
                    [void]$summary.Add("[WARN] Microsoft Store Spotify detected; uninstall it so Spicetify can patch the website version.")
                }
            }

            if (-not (Test-Path -LiteralPath $spotifyExe)) {
                if ($null -ne $storeSpotify) {
                    Write-Host "  [SKIP] Skipping Spotify (Website .exe) download while Microsoft Store Spotify is installed (installer fails with exit code 29)." -ForegroundColor Yellow
                    [void]$summary.Add("[SKIP] Skipped Spotify (Website .exe) download until Microsoft Store Spotify is removed.")
                } elseif (Test-IsAdmin) {
                    Write-Host "  [SKIP] Spotify (Website .exe) installer cannot run as Administrator (run in a normal terminal)." -ForegroundColor Yellow
                    [void]$summary.Add("[INFO] Spotify (Website .exe) cannot install as Administrator; run 'winget install --id Spotify.Spotify -e' in a normal terminal.")
                } else {
                    Install-WingetPackage -Id 'Spotify.Spotify' -Label 'Spotify (Website .exe)' -Summary $summary -SkipInstalledCheck
                    if (-not (Test-Path -LiteralPath $spotifyExe)) {
                        for ($spWait = 0; $spWait -lt 30; $spWait++) {
                            Start-Sleep -Milliseconds 500
                            if (Test-Path -LiteralPath $spotifyExe) { break }
                        }
                    }
                }
            } else {
                Write-Host "  [SKIP] Spotify (Website .exe) is already installed." -ForegroundColor DarkGray
                [void]$summary.Add("[SKIP] Spotify (Website .exe) already installed.")
            }

            Install-SpicetifyCli -Summary $summary
        }

        if (($selectedKeys -contains 'glazewm') -or ($selectedKeys -contains 'yasb') -or ($selectedKeys -contains 'flow-launcher') -or ($selectedKeys -contains 'powershell') -or ($selectedKeys -contains 'windows-terminal') -or ($selectedKeys -contains 'fastfetch') -or ($selectedKeys -contains 'btop')) {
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
    $pythonwPath = Detect-PythonwPath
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
            if ($null -eq (Get-Command wtd.exe -ErrorAction SilentlyContinue)) {
                $rendered = $rendered.Replace('shell-exec wtd', 'shell-exec wt')
                [void]$summary.Add("[INFO] Custom 'wtd' not found; mapped GlazeWM alt+x to stock 'wt'.")
            }
            Write-Utf8NoBom -Path $dst -Content $rendered
            $gwStartupExe = Join-Path $env:ProgramFiles 'glzr.io\GlazeWM\glazewm.exe'
            if (-not (Test-Path -LiteralPath $gwStartupExe)) {
                $gwFound = Get-Command glazewm.exe -ErrorAction SilentlyContinue | Select-Object -First 1
                if ($null -ne $gwFound) { $gwStartupExe = $gwFound.Source }
            }
            if (Test-Path -LiteralPath $gwStartupExe) {
                if (Register-RunStartup -Name 'GlazeWM' -Command ('"' + $gwStartupExe + '"')) {
                    Write-Host "  [INFO] Registered GlazeWM to auto-start on login." -ForegroundColor DarkGray
                    [void]$summary.Add("[OK] Registered GlazeWM login auto-start.")
                }
            }
            $gwProcs = @(Get-Process -Name 'glazewm' -ErrorAction SilentlyContinue | Where-Object { $_.SessionId -eq [System.Diagnostics.Process]::GetCurrentProcess().SessionId })
            if ($gwProcs.Count -gt 0) {
                $gwReloadExe = $null
                $gwExe = Get-Command glazewm.exe -ErrorAction SilentlyContinue | Select-Object -First 1
                if ($null -ne $gwExe) {
                    $gwReloadExe = $gwExe.Source
                } elseif (Test-Path -LiteralPath $gwStartupExe) {
                    $gwReloadExe = $gwStartupExe
                }
                if ($null -ne $gwReloadExe) {
                    $prev = $ErrorActionPreference
                    $ErrorActionPreference = 'Continue'
                    try {
                        & $gwReloadExe command wm-reload-config 2>$null | Out-Null
                    } catch { } finally {
                        $ErrorActionPreference = $prev
                    }
                }
            }
            Write-Host "  [OK] GlazeWM -> $dst" -ForegroundColor Green
            [void]$summary.Add("[OK] GlazeWM config deployed to $dst")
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
            $hasAgy = ($selectedKeys -contains 'antigravity') -or (Test-AntigravityInstalled)

            foreach ($f in @('config.yaml', 'styles.css')) {
                $sf = Join-Path $yasbSrcDir $f
                $df = Join-Path $yasbDstDir $f
                if (Test-Path -LiteralPath $sf) {
                    Backup-Path -TargetPath $df -RelativeName "yasb\$f"
                    $rendered = Expand-Placeholders -Content (Read-Utf8Text -Path $sf) -PythonwPath $pythonwPath
                    if (($f -eq 'config.yaml') -and -not $hasAgy) {
                        $rendered = [regex]::Replace($rendered, '(?m)^(\s*)- agy_usage\b', '$1# - agy_usage')
                    }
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

            if ($hasAgy) {
                $popupScript = Join-Path $yasbDstDir 'scripts\agy_popup.py'
                if (Test-Path -LiteralPath $popupScript) {
                    try {
                        $startupDir = Join-Path $AppData 'Microsoft\Windows\Start Menu\Programs\Startup'
                        Ensure-Dir -Path $startupDir
                        $lnkPath = Join-Path $startupDir 'YASB-AGY-Popup.lnk'
                        $wsh = New-Object -ComObject WScript.Shell
                        $shortcut = $wsh.CreateShortcut($lnkPath)
                        $shortcut.TargetPath = ($pythonwPath -replace '/', '\')
                        $shortcut.Arguments = ('"' + $popupScript + '" --daemon')
                        $shortcut.WorkingDirectory = (Join-Path $yasbDstDir 'scripts')
                        $shortcut.Save()
                        [void]$summary.Add("[OK] Created Startup shortcut: YASB-AGY-Popup.lnk")
                    } catch {
                        [void]$summary.Add("[WARN] Could not create YASB-AGY-Popup.lnk: $($_.Exception.Message)")
                    }
                }
                [void]$summary.Add("[INFO] YASB agy_usage widget uses pythonw: $pythonwPath (requires 'agy' CLI for live quota data).")
                if (-not (Test-PyQt6Installed)) {
                    Add-NextStep -List $nextSteps -Title 'Install PyQt6 for YASB popup' -Detail 'Restart your terminal so Python is on PATH, then run:' -Command 'pip install PyQt6'
                }
            } else {
                Write-Host "  [INFO] Antigravity not selected/detected -- hid agy_usage widget in YASB bar." -ForegroundColor DarkGray
                [void]$summary.Add("[INFO] Antigravity not selected/detected -- hid agy_usage widget in YASB bar (uncomment '- agy_usage' in ~/.config/yasb/config.yaml if you install it later).")
            }

            $yasbStartupExe = Join-Path $env:ProgramFiles 'YASB\yasb.exe'
            if (-not (Test-Path -LiteralPath $yasbStartupExe)) {
                $yasbFound = Get-Command yasb.exe -ErrorAction SilentlyContinue | Select-Object -First 1
                if ($null -ne $yasbFound) { $yasbStartupExe = $yasbFound.Source }
            }
            if (Test-Path -LiteralPath $yasbStartupExe) {
                if (Register-RunStartup -Name 'YASB' -Command ('"' + $yasbStartupExe + '"')) {
                    Write-Host "  [INFO] Registered YASB to auto-start on login." -ForegroundColor DarkGray
                    [void]$summary.Add("[OK] Registered YASB login auto-start.")
                }
            }
            Write-Host "  [OK] YASB -> $yasbDstDir" -ForegroundColor Green
            [void]$summary.Add("[OK] YASB config, styles, assets, and agy scripts deployed to $yasbDstDir")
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
                $evSvcNeedsPriv = ($null -eq $evSvc) -or ($evSvc.Status -ne 'Running') -or $evSvcCheckFailed
                if ($evSvcNeedsPriv) {
                    if ($isAdmin) {
                        $prev = $ErrorActionPreference
                        $ErrorActionPreference = 'Continue'
                        try {
                            $evInstallCode = 0
                            if ($null -eq $evSvc -and -not $evSvcCheckFailed) {
                                & $evExe -install-service | Out-Null
                                $evInstallCode = $LASTEXITCODE
                            }
                            $evSvcNow = Get-Service -Name 'Everything' -ErrorAction SilentlyContinue
                            if ($null -ne $evSvcNow -and $evSvcNow.Status -ne 'Running') {
                                Start-Service -Name 'Everything' -ErrorAction SilentlyContinue
                                $evSvcNow = Get-Service -Name 'Everything' -ErrorAction SilentlyContinue
                            }
                            if (($null -ne $evSvcNow -and $evSvcNow.Status -eq 'Running') -or ($null -eq $evSvc -and $evInstallCode -eq 0)) {
                                [void]$summary.Add("[OK] Everything Service installed and running for instant NTFS indexing.")
                            } else {
                                [void]$summary.Add("[WARN] Everything Service could not be started (exit code $evInstallCode).")
                                Add-NextStep -List $nextSteps -Title 'Enable Everything Service' -Detail 'Open Everything -> Tools -> Options -> General -> check Everything Service -> OK.'
                            }
                        } finally {
                            $ErrorActionPreference = $prev
                        }
                    } else {
                        $deferredEverythingExe = $evExe
                    }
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
                        Register-RunStartup -Name 'Everything' -Command ('"' + $evExe + '" -startup') | Out-Null
                    }
                }

                if ([string]::IsNullOrWhiteSpace($deferredEverythingExe)) {
                    Start-Process -FilePath $evExe -ArgumentList '-startup' | Out-Null
                    Write-Host "  [INFO] Started Everything in background (-startup)." -ForegroundColor DarkGray
                } else {
                    Write-Host "  [INFO] Deferring Everything startup until UAC service install completes." -ForegroundColor DarkGray
                }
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
                $existingPyPath = ''
                if (Test-Path -LiteralPath $mainDst) {
                    try {
                        $oldMain = (Read-Utf8Text -Path $mainDst) | ConvertFrom-Json
                        if ($null -ne $oldMain.PluginSettings -and -not [string]::IsNullOrWhiteSpace([string]$oldMain.PluginSettings.PythonExecutablePath)) {
                            $candPy = [string]$oldMain.PluginSettings.PythonExecutablePath
                            if (Test-Path -LiteralPath $candPy) {
                                $existingPyPath = $candPy
                            }
                        }
                    } catch { }
                }
                Backup-Path -TargetPath $mainDst -RelativeName 'flow-launcher\Settings\Settings.json'
                $renderedMain = Expand-Placeholders -Content (Read-Utf8Text -Path $mainSrc) -PythonwPath $pythonwPath
                if (-not [string]::IsNullOrWhiteSpace($existingPyPath)) {
                    try {
                        $newMain = $renderedMain | ConvertFrom-Json
                        if ($null -ne $newMain.PluginSettings) {
                            if ($newMain.PluginSettings.PSObject.Properties['PythonExecutablePath']) {
                                $newMain.PluginSettings.PythonExecutablePath = $existingPyPath
                            } else {
                                $newMain.PluginSettings | Add-Member -MemberType NoteProperty -Name 'PythonExecutablePath' -Value $existingPyPath
                            }
                        }
                        $renderedMain = $newMain | ConvertTo-Json -Depth 20
                    } catch { }
                }
                Write-Utf8NoBom -Path $mainDst -Content $renderedMain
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

            $pluginsManifestPath = Join-Path $flowSrcDir 'plugins.json'
            if (Test-Path -LiteralPath $pluginsManifestPath) {
                $remainingPlugins = @()
                if ($doInstallApps) {
                    $remainingPlugins = @(Install-FlowLauncherPlugins -PluginsManifestPath $pluginsManifestPath -FlowDstDir $flowDstDir -Summary $summary)
                } else {
                    $remainingPlugins = @(Get-MissingFlowLauncherPlugins -PluginsManifestPath $pluginsManifestPath -FlowDstDir $flowDstDir)
                }
                if ($remainingPlugins.Count -gt 0) {
                    Write-Host "  [INFO] Third-party Flow Launcher plugins to install via 'pm install <Name>':" -ForegroundColor Yellow
                    foreach ($pl in $remainingPlugins) {
                        Write-Host "         - pm install $($pl.Name)  (v$($pl.Version))" -ForegroundColor DarkGray
                    }
                    $names = ($remainingPlugins | ForEach-Object { $_.Name }) -join ', '
                    Add-NextStep -List $nextSteps -Title 'Install remaining Flow Launcher plugins' -Detail "Enable Plugins Manager in Flow Launcher Settings first, then run 'pm install <Name>' for: $names"
                }
            }

            if ($null -eq $flowExePath -or -not (Test-Path -LiteralPath $flowExePath)) {
                $flowExePath = Find-FlowLauncherExe
            }
            if ($null -ne $flowExePath -and (Test-Path -LiteralPath $flowExePath)) {
                if (Register-RunStartup -Name 'Flow.Launcher' -Command ('"' + $flowExePath + '"')) {
                    Write-Host "  [INFO] Registered Flow Launcher to auto-start on login." -ForegroundColor DarkGray
                    [void]$summary.Add("[OK] Registered Flow Launcher login auto-start.")
                }
                Start-Process -FilePath $flowExePath | Out-Null
                Write-Host "  [INFO] Started Flow Launcher." -ForegroundColor DarkGray
            }

            Write-Host "  [OK] Flow Launcher -> $flowDstDir" -ForegroundColor Green
            [void]$summary.Add("[OK] Flow Launcher settings and theme 'tb.xaml' deployed to $flowDstDir")
        }
    }

    # 5. Windhawk (downloads precompiled mods + writes HKLM settings + restarts service)
    if ($selectedKeys -contains 'windhawk') {
        $prevPct = [int][Math]::Round(($deployDone / [double]$deployTotal) * 100)
        $deployDone++
        $nextPct = [int][Math]::Round(($deployDone / [double]$deployTotal) * 100)
        Show-PacmanSweep -Label 'Deploying Windhawk' -FromPercent $prevPct -ToPercent $nextPct -Steps 10 -DelayMs 25 -FinishLine:($deployDone -eq $deployTotal)
        $modsJsonPath = Join-Path $RepoRoot 'windhawk\mods.json'
        if (Test-Path -LiteralPath $modsJsonPath) {
            $mods = @(ConvertFrom-JsonArray -JsonText (Read-Utf8Text -Path $modsJsonPath))
            $whStageDir = Join-Path $env:TEMP ("trxsh04-wh-stage-" + [guid]::NewGuid().ToString('N'))
            Ensure-Dir -Path $whStageDir
            try {
                $stagedRecords = @(Stage-WindhawkPrecompiledMods -Mods $mods -StageDir $whStageDir)
                $whManifestPath = Join-Path $whStageDir 'manifest.json'
                Write-Utf8NoBom -Path $whManifestPath -Content (ConvertTo-Json -InputObject $stagedRecords -Depth 10)

                $privRes = Invoke-PrivilegedSetup -WindhawkStageDir $whStageDir -WindhawkManifestPath $whManifestPath -EverythingExe $deferredEverythingExe -DisableStartWebSuggestions $wantPrivStartPolicy -TargetUserSid $currentUserSid -IsAdmin $isAdmin
                if ($wantPrivStartPolicy -and $privRes.disableStartWebSuggestionsOk) {
                    $privStartPolicyApplied = $true
                    $wantPrivStartPolicy = $false
                }
                if (-not [string]::IsNullOrWhiteSpace($deferredEverythingExe)) {
                    $evToStartLater = $deferredEverythingExe
                    if ($privRes.everythingServiceOk) {
                        [void]$summary.Add("[OK] Installed Everything Service for instant NTFS indexing.")
                    } elseif ($privRes.uacDeclined) {
                        Add-NextStep -List $nextSteps -Title 'Enable Everything Service' -Detail 'UAC was declined. Open Everything -> Tools -> Options -> General -> check Everything Service -> OK.'
                    } else {
                        Add-NextStep -List $nextSteps -Title 'Enable Everything Service' -Detail 'Open Everything -> Tools -> Options -> General -> check Everything Service -> OK.'
                    }
                    $deferredEverythingExe = ''
                    if (Test-Path -LiteralPath $evToStartLater) {
                        Start-Process -FilePath $evToStartLater -ArgumentList '-startup' | Out-Null
                        Write-Host "  [INFO] Started Everything in background (-startup)." -ForegroundColor DarkGray
                    }
                }

                $whExe = Join-Path $env:ProgramFiles 'Windhawk\windhawk.exe'
                $whAppPresent = Test-Path -LiteralPath $whExe
                if ($privRes.uacDeclined) {
                    Write-Warning "UAC prompt was declined. Windhawk mods and settings were not installed."
                    [void]$summary.Add("[WARN] Windhawk skipped because UAC elevation was declined.")
                    Add-NextStep -List $nextSteps -Title 'Install Windhawk mods (UAC required)' -Detail 'Re-run the installer and click Yes on the Administrator prompt (select only Windhawk).' -Command 'irm https://raw.githubusercontent.com/TRXSH04/dotfiles/main/install.ps1 | iex'
                } elseif ($privRes.windhawkFailed -eq 0 -and $privRes.windhawkInstalled -eq $mods.Count -and [string]::IsNullOrWhiteSpace($privRes.error)) {
                    Write-Host "  [OK] Windhawk -> installed & activated $($privRes.windhawkInstalled) precompiled mods + settings" -ForegroundColor Green
                    [void]$summary.Add("[OK] Windhawk installed & activated $($privRes.windhawkInstalled) precompiled mods + HKLM settings.")
                    if ($whAppPresent) {
                        $whUiRunning = @(Get-Process -Name 'windhawk' -ErrorAction SilentlyContinue | Where-Object { $_.SessionId -eq [System.Diagnostics.Process]::GetCurrentProcess().SessionId }).Count -gt 0
                        if (-not $whUiRunning) {
                            try {
                                Start-Process -FilePath $whExe -ArgumentList '-tray-only' | Out-Null
                                Write-Host "  [INFO] Launched Windhawk tray process." -ForegroundColor DarkGray
                            } catch { }
                        }
                    } else {
                        Add-NextStep -List $nextSteps -Title 'Install Windhawk app' -Detail 'Mods & settings were restored, but Windhawk.exe is missing. Install it to activate the mods:' -Command 'winget install --id RamenSoftware.Windhawk -e'
                    }
                } else {
                    $errSummary = if (-not [string]::IsNullOrWhiteSpace($privRes.error)) {
                        $privRes.error
                    } else {
                        ($privRes.windhawkErrors -join '; ')
                    }
                    Write-Warning "Windhawk installed $($privRes.windhawkInstalled)/$($mods.Count) mods. Issues: $errSummary"
                    [void]$summary.Add("[WARN] Windhawk installed $($privRes.windhawkInstalled)/$($mods.Count) mods ($($privRes.windhawkFailed) failed).")
                    Add-NextStep -List $nextSteps -Title 'Finish Windhawk mods' -Detail "Open the Windhawk UI and install any missing mods listed in windhawk/mods.json ($($privRes.windhawkFailed) failed)."
                }
            } finally {
                if (Test-Path -LiteralPath $whStageDir) {
                    Remove-Item -LiteralPath $whStageDir -Recurse -Force -ErrorAction SilentlyContinue
                }
            }
        }
    }

    # 5b. Standalone Everything Service UAC elevation (when Windhawk wasn't selected)
    if (-not [string]::IsNullOrWhiteSpace($deferredEverythingExe)) {
        $evToStartLater = $deferredEverythingExe
        $evPrivRes = Invoke-PrivilegedSetup -EverythingExe $evToStartLater -DisableStartWebSuggestions $wantPrivStartPolicy -TargetUserSid $currentUserSid -IsAdmin $isAdmin
        if ($wantPrivStartPolicy -and $evPrivRes.disableStartWebSuggestionsOk) {
            $privStartPolicyApplied = $true
            $wantPrivStartPolicy = $false
        }
        if ($evPrivRes.everythingServiceOk) {
            [void]$summary.Add("[OK] Everything Service installed and running for instant NTFS indexing.")
        } elseif ($evPrivRes.uacDeclined) {
            Add-NextStep -List $nextSteps -Title 'Enable Everything Service' -Detail 'UAC was declined. Open Everything -> Tools -> Options -> General -> check Everything Service -> OK.'
        } else {
            Add-NextStep -List $nextSteps -Title 'Enable Everything Service' -Detail 'Open Everything -> Tools -> Options -> General -> check Everything Service -> OK.'
        }
        $deferredEverythingExe = ''
        if (Test-Path -LiteralPath $evToStartLater) {
            Start-Process -FilePath $evToStartLater -ArgumentList '-startup' | Out-Null
            Write-Host "  [INFO] Started Everything in background (-startup)." -ForegroundColor DarkGray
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
            $preservedVer = ''
            $preservedWith = ''
            if (Test-Path -LiteralPath $iniDst) {
                try {
                    $existingIni = Read-Utf8Text -Path $iniDst
                    if ($existingIni -match '(?ms)\[Backup\](.*?)(?=\r?\n\[|\z)') {
                        $backupSection = $Matches[1]
                        if ($backupSection -match '(?m)^version\s*=\s*([^\r\n]+)') {
                            $preservedVer = $Matches[1].Trim()
                        }
                        if ($backupSection -match '(?m)^with\s*=\s*([^\r\n]+)') {
                            $preservedWith = $Matches[1].Trim()
                        }
                    }
                } catch { }
            }
            if (Test-Path -LiteralPath $iniSrc) {
                Backup-Path -TargetPath $iniDst -RelativeName 'spicetify\config-xpui.ini'
                $renderedIni = Expand-Placeholders -Content (Read-Utf8Text -Path $iniSrc) -PythonwPath $pythonwPath
                if (-not [string]::IsNullOrWhiteSpace($preservedVer)) {
                    $renderedIni = [regex]::Replace($renderedIni, '(?m)^version\s*=[^\r\n]*', ('version = ' + $preservedVer.Replace('$', '$$')))
                }
                if (-not [string]::IsNullOrWhiteSpace($preservedWith)) {
                    $renderedIni = [regex]::Replace($renderedIni, '(?m)^with\s*=[^\r\n]*', ('with    = ' + $preservedWith.Replace('$', '$$')))
                }
                Write-Utf8NoBom -Path $iniDst -Content $renderedIni
            }

            $hazySrc = Join-Path $spSrcDir 'Themes\Hazy'
            $hazyDst = Join-Path $spDstDir 'Themes\Hazy'
            if (Test-Path -LiteralPath $hazySrc) {
                Backup-Path -TargetPath $hazyDst -RelativeName 'spicetify\Themes\Hazy'
                Ensure-Dir -Path $hazyDst
                Copy-Item -Path (Join-Path $hazySrc '*') -Destination $hazyDst -Recurse -Force
            }

            $mpManifestPath = Join-Path $spDstDir 'CustomApps\marketplace\manifest.json'
            $mpThemeIniPath = Join-Path $spDstDir 'Themes\marketplace\color.ini'
            if ((Test-Path -LiteralPath $mpManifestPath) -and (-not (Test-Path -LiteralPath $mpThemeIniPath))) {
                Write-Utf8NoBom -Path $mpThemeIniPath -Content "[Marketplace]`r`n"
            }

            Write-Host "  [OK] Spicetify -> $spDstDir" -ForegroundColor Green
            [void]$summary.Add("[OK] Spicetify config-xpui.ini and Hazy theme deployed to $spDstDir")

            $spicetifyExe = Find-SpicetifyExe
            $spotifyExePath = Join-Path $AppData 'Spotify\Spotify.exe'
            $spotifyPrefs = Join-Path $AppData 'Spotify\prefs'
            $hasWebsiteSpotify = Test-Path -LiteralPath $spotifyExePath
            $hasStoreSpotify = $null -ne (Get-AppxPackage -Name 'SpotifyAB.SpotifyMusic' -ErrorAction SilentlyContinue)

            if (($null -ne $spicetifyExe) -and (-not $isAdmin) -and $hasWebsiteSpotify -and (-not (Test-Path -LiteralPath $spotifyPrefs))) {
                Write-Host "  [INFO] Spotify needs to launch & sign in once to create 'prefs' before Spicetify can patch it." -ForegroundColor Yellow
                if (-not $nonInteractive) {
                    $launchAns = Read-Host "  Launch Spotify now and wait for sign-in so Spicetify applies automatically? (Y/n)"
                    $launchTrim = if ($null -ne $launchAns) { $launchAns.Trim().ToLowerInvariant() } else { '' }
                    if (($launchTrim -eq '') -or ($launchTrim -eq 'y') -or ($launchTrim -eq 'yes')) {
                        try {
                            Start-Process -FilePath $spotifyExePath | Out-Null
                            Write-Host "  [WAIT] Sign into Spotify... waiting for prefs (press any key to skip waiting)." -ForegroundColor Cyan
                            $waitStart = Get-Date
                            while (((Get-Date) - $waitStart).TotalSeconds -lt 180) {
                                if ((Test-Path -LiteralPath $spotifyPrefs) -and ((Get-Item -LiteralPath $spotifyPrefs -ErrorAction SilentlyContinue).Length -gt 0)) {
                                    Start-Sleep -Seconds 2
                                    Write-Host "  [OK] Detected Spotify sign-in (prefs created)." -ForegroundColor Green
                                    break
                                }
                                $skipWait = $false
                                try {
                                    if ([Console]::KeyAvailable) {
                                        $null = [Console]::ReadKey($true)
                                        $skipWait = $true
                                    }
                                } catch { }
                                if ($skipWait) {
                                    Write-Host "  [INFO] Skipped waiting for Spotify sign-in." -ForegroundColor DarkGray
                                    break
                                }
                                Start-Sleep -Milliseconds 500
                            }
                        } catch {
                            Write-Warning "Could not launch Spotify automatically: $($_.Exception.Message)"
                        }
                    }
                }
            }

            $hasUnpatchedXpui = Test-Path -LiteralPath (Join-Path $AppData 'Spotify\Apps\xpui.spa')
            $hasSpBackupFile = Test-Path -LiteralPath (Join-Path $spDstDir 'Backup\xpui.spa')
            $hasBackupVersion = -not [string]::IsNullOrWhiteSpace($preservedVer)
            $needClearFirst = $false
            if ($hasUnpatchedXpui) {
                $needClearFirst = $hasSpBackupFile
                $spArgs = @('backup', 'apply')
                $spCmdLabel = if ($needClearFirst) { 'spicetify clear && spicetify backup apply' } else { 'spicetify backup apply' }
            } elseif ($hasSpBackupFile -and $hasBackupVersion) {
                $spArgs = @('apply')
                $spCmdLabel = 'spicetify apply'
            } elseif ($hasSpBackupFile) {
                $spArgs = @('restore', 'backup', 'apply')
                $spCmdLabel = 'spicetify restore backup apply'
            } else {
                $spArgs = @('backup', 'apply')
                $spCmdLabel = 'spicetify backup apply'
            }
            $spicetifyApplied = $false
            if (-not $hasWebsiteSpotify) {
                if ($hasStoreSpotify) {
                    Add-NextStep -List $nextSteps -Title 'Replace Microsoft Store Spotify with website version' -Detail 'Spicetify only supports the website .exe. Run this in a normal PowerShell window to swap it:' -Command 'Get-AppxPackage *SpotifyAB.SpotifyMusic* | Remove-AppxPackage; winget install --id Spotify.Spotify -e'
                } elseif ($isAdmin) {
                    Add-NextStep -List $nextSteps -Title 'Install Spotify (Website .exe) in a normal terminal' -Detail 'Spotify blocks Admin installation. Open a regular PowerShell window and run:' -Command 'winget install --id Spotify.Spotify -e'
                }
            }
            if ($null -ne $spicetifyExe) {
                if ($isAdmin) {
                    Write-Host "  [INFO] Skipping '$spCmdLabel' while running as Administrator (Spicetify blocks admin execution to avoid breaking Spotify permissions)." -ForegroundColor Yellow
                    [void]$summary.Add("[WARN] Skipped '$spCmdLabel' because PowerShell is running as Administrator.")
                    Add-NextStep -List $nextSteps -Title 'Run Spicetify in a normal (non-Admin) terminal' -Detail 'Spicetify blocks Admin mode to prevent breaking Spotify permissions. Open a regular PowerShell window and run:' -Command $spCmdLabel
                } elseif (-not (Test-Path -LiteralPath $spotifyPrefs)) {
                    Add-NextStep -List $nextSteps -Title 'Apply Spicetify theme' -Detail 'Open the website version of Spotify, sign in once (creates prefs), then run:' -Command $spCmdLabel
                } else {
                    $runApply = $nonInteractive
                    if (-not $nonInteractive) {
                        $ans = Read-Host "  Run '$spCmdLabel' now? (Y/n)"
                        $ansTrim = if ($null -ne $ans) { $ans.Trim().ToLowerInvariant() } else { '' }
                        $runApply = ($ansTrim -eq '') -or ($ansTrim -eq 'y') -or ($ansTrim -eq 'yes')
                    }
                    if ($runApply) {
                        $prev = $ErrorActionPreference
                        $ErrorActionPreference = 'Continue'
                        try {
                            if ($needClearFirst) {
                                & $spicetifyExe clear
                            }
                            & $spicetifyExe @spArgs
                            $spCode = $LASTEXITCODE
                            if (($spCode -ne 0) -and ($spArgs.Count -eq 1) -and ($spArgs[0] -eq 'apply')) {
                                Write-Host "  [RETRY] 'spicetify apply' failed (Spotify may have updated); retrying 'spicetify restore backup apply'..." -ForegroundColor Yellow
                                $spArgs = @('restore', 'backup', 'apply')
                                $spCmdLabel = 'spicetify restore backup apply'
                                & $spicetifyExe @spArgs
                                $spCode = $LASTEXITCODE
                            }
                            if ($spCode -eq 0) {
                                $spicetifyApplied = $true
                                Write-Host "  [OK] Spicetify applied (Hazy theme + Marketplace)." -ForegroundColor Green
                                [void]$summary.Add("[OK] Spicetify applied (Hazy theme + Marketplace).")
                            } else {
                                [void]$summary.Add("[WARN] '$spCmdLabel' exited with code $spCode.")
                            }
                        } catch {
                            Write-Warning "$spCmdLabel failed: $($_.Exception.Message)"
                            [void]$summary.Add("[WARN] '$spCmdLabel' failed: $($_.Exception.Message)")
                        } finally {
                            $ErrorActionPreference = $prev
                        }
                    }
                    if (-not $spicetifyApplied) {
                        Add-NextStep -List $nextSteps -Title 'Apply Spicetify theme' -Detail 'When ready (with Spotify signed in), run:' -Command $spCmdLabel
                    }
                }
            } elseif ($isAdmin) {
                Add-NextStep -List $nextSteps -Title 'Install Spicetify in a normal (non-Admin) terminal' -Detail 'Spicetify CLI warns/aborts in Admin mode. Open a regular PowerShell window and run:' -Command '.\install.ps1 -Only spicetify'
            } else {
                Add-NextStep -List $nextSteps -Title 'Install & apply Spicetify' -Detail 'Re-run Spicetify setup in a normal PowerShell window after signing into Spotify:' -Command '.\install.ps1 -Only spicetify'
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
        $wpImgExt = @('.png', '.jpg', '.jpeg', '.webp', '.gif', '.bmp', '.avif')
        if (Test-Path -LiteralPath $wpSrcDir) {
            $wpFiles = @(Get-ChildItem -LiteralPath $wpSrcDir -File -ErrorAction SilentlyContinue | Where-Object { $wpImgExt -contains $_.Extension.ToLowerInvariant() })
            Ensure-Dir -Path $wpDstDir
            foreach ($wp in $wpFiles) {
                Copy-Item -LiteralPath $wp.FullName -Destination (Join-Path $wpDstDir $wp.Name) -Force
            }
            Write-Host "  [OK] Wallpapers ($($wpFiles.Count) files) -> $wpDstDir" -ForegroundColor Green
            [void]$summary.Add("[OK] Copied $($wpFiles.Count) wallpapers to $wpDstDir")
        }
    }

    # 8. PowerShell + Oh My Posh
    if ($selectedKeys -contains 'powershell') {
        $prevPct = [int][Math]::Round(($deployDone / [double]$deployTotal) * 100)
        $deployDone++
        $nextPct = [int][Math]::Round(($deployDone / [double]$deployTotal) * 100)
        Show-PacmanSweep -Label 'Deploying PowerShell' -FromPercent $prevPct -ToPercent $nextPct -Steps 10 -DelayMs 25 -FinishLine:($deployDone -eq $deployTotal)
        $psSrcDir = Join-Path $RepoRoot 'powershell'
        if (Test-Path -LiteralPath $psSrcDir) {
            $profileSrc = Join-Path $psSrcDir 'Microsoft.PowerShell_profile.ps1'
            $profileDst = Join-Path $UserProfile 'Documents\PowerShell\Microsoft.PowerShell_profile.ps1'
            if (Test-Path -LiteralPath $profileSrc) {
                Backup-Path -TargetPath $profileDst -RelativeName 'powershell\Microsoft.PowerShell_profile.ps1'
                Write-Utf8NoBom -Path $profileDst -Content (Read-Utf8Text -Path $profileSrc)
            }

            $themeSrc = Join-Path $psSrcDir 'tokyonight_storm.omp.json'
            $themeDst = Join-Path $UserProfile 'tokyonight_storm.omp.json'
            if (Test-Path -LiteralPath $themeSrc) {
                Backup-Path -TargetPath $themeDst -RelativeName 'powershell\tokyonight_storm.omp.json'
                Write-Utf8NoBom -Path $themeDst -Content (Read-Utf8Text -Path $themeSrc)
            }

            $ompInitDst = Join-Path $UserProfile '.omp.ps1'
            Backup-Path -TargetPath $ompInitDst -RelativeName 'powershell\.omp.ps1'
            $ompExe = Find-OhMyPoshExe
            $ompInitWritten = $false
            if ($null -ne $ompExe -and (Test-Path -LiteralPath $themeDst)) {
                $prev = $ErrorActionPreference
                $ErrorActionPreference = 'Continue'
                try {
                    $ompInitLines = @(& $ompExe init pwsh --config $themeDst 2>$null)
                    if ($LASTEXITCODE -eq 0 -and $ompInitLines.Count -gt 0) {
                        Write-Utf8NoBom -Path $ompInitDst -Content ($ompInitLines -join "`r`n")
                        $ompInitWritten = $true
                    }
                } catch {
                    $ompInitWritten = $false
                } finally {
                    $ErrorActionPreference = $prev
                }
            }
            if (-not $ompInitWritten) {
                $fallbackInit = 'if (Get-Command oh-my-posh -ErrorAction SilentlyContinue) { oh-my-posh init pwsh --config "$HOME\tokyonight_storm.omp.json" | Invoke-Expression }'
                Write-Utf8NoBom -Path $ompInitDst -Content $fallbackInit
            }

            Write-Host "  [OK] PowerShell + Oh My Posh -> $profileDst" -ForegroundColor Green
            [void]$summary.Add("[OK] PowerShell 7 profile, TokyoNight theme, and .omp.ps1 deployed.")
        }
    }

    # 9. Windows Terminal
    if ($selectedKeys -contains 'windows-terminal') {
        $prevPct = [int][Math]::Round(($deployDone / [double]$deployTotal) * 100)
        $deployDone++
        $nextPct = [int][Math]::Round(($deployDone / [double]$deployTotal) * 100)
        Show-PacmanSweep -Label 'Deploying Terminal' -FromPercent $prevPct -ToPercent $nextPct -Steps 10 -DelayMs 25 -FinishLine:($deployDone -eq $deployTotal)
        $wtSrc = Join-Path $RepoRoot 'windows-terminal\settings.json'
        $wtLocalState = Join-Path $env:LOCALAPPDATA 'Packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe\LocalState'
        if (Test-Path -LiteralPath $wtSrc) {
            Ensure-Dir -Path $wtLocalState
            $wtDst = Join-Path $wtLocalState 'settings.json'
            Backup-Path -TargetPath $wtDst -RelativeName 'windows-terminal\settings.json'
            $renderedWt = Expand-Placeholders -Content (Read-Utf8Text -Path $wtSrc) -PythonwPath $pythonwPath
            $resolvedPwsh = Find-PwshExe
            $pwshTarget = if ($null -ne $resolvedPwsh) { $resolvedPwsh.Replace('\', '\\') } else { 'pwsh.exe' }
            $storePwshPattern = '(?i)[A-Za-z]:\\\\Users\\\\[^\\\\"]+\\\\AppData\\\\Local\\\\Microsoft\\\\WindowsApps\\\\Microsoft\.PowerShell_8wekyb3d8bbwe\\\\pwsh\.exe'
            $renderedWt = [regex]::Replace($renderedWt, $storePwshPattern, $pwshTarget.Replace('$', '$$'))
            if ($null -eq $resolvedPwsh) {
                $renderedWt = $renderedWt.Replace('"defaultProfile": "{574e775e-4f2a-5b96-ac1e-a2962a402336}"', '"defaultProfile": "{61c54bbd-c2c6-5271-96e7-009a87ff44bf}"')
                Write-Host "  [INFO] PowerShell 7 not found -- defaulted Windows Terminal to Windows PowerShell." -ForegroundColor DarkGray
                [void]$summary.Add("[INFO] PowerShell 7 not found -- set Windows Terminal defaultProfile to Windows PowerShell.")
                Add-NextStep -List $nextSteps -Title 'Install PowerShell 7 (for custom prompt)' -Detail 'Windows Terminal defaulted to Windows PowerShell. Install PS7 anytime:' -Command 'winget install --id Microsoft.PowerShell -e' -Optional
            }
            Write-Utf8NoBom -Path $wtDst -Content $renderedWt
            Write-Host "  [OK] Windows Terminal -> $wtDst" -ForegroundColor Green
            [void]$summary.Add("[OK] Windows Terminal settings deployed to $wtDst")
        }
    }

    # 10. Zen Browser (customizations only - no pins, tabs, or personal data)
    if ($selectedKeys -contains 'zen') {
        $prevPct = [int][Math]::Round(($deployDone / [double]$deployTotal) * 100)
        $deployDone++
        $nextPct = [int][Math]::Round(($deployDone / [double]$deployTotal) * 100)
        Show-PacmanSweep -Label 'Deploying Zen Browser' -FromPercent $prevPct -ToPercent $nextPct -Steps 10 -DelayMs 25 -FinishLine:($deployDone -eq $deployTotal)
        $zenSrc = Join-Path $RepoRoot 'zen'
        if (Test-Path -LiteralPath $zenSrc) {
            $zenExePath = $null
            $zenProcs = @(Get-Process -Name 'zen' -ErrorAction SilentlyContinue)
            if ($zenProcs.Count -gt 0) {
                try {
                    $zenExePath = $zenProcs[0].Path
                } catch {
                    $zenExePath = $null
                }
                Write-Host "  [INFO] Stopping running Zen Browser before writing configs..." -ForegroundColor DarkGray
                $zenProcs | Stop-Process -Force -ErrorAction SilentlyContinue
                Start-Sleep -Milliseconds 600
            }

            $zenProfile = Find-ZenProfileDir
            if ($null -eq $zenProfile) {
                Write-Warning "Zen Browser profile not found. Open Zen once so it creates its real default profile, close it, then re-run selecting only Zen Browser (downloads OFF)."
                [void]$summary.Add("[WARN] Zen Browser profile not found yet.")
                Add-NextStep -List $nextSteps -Title 'Finish Zen Browser config' -Detail 'Open Zen Browser once so it creates its real default profile, close it, then re-run selecting only Zen Browser (downloads OFF).' -Command 'irm https://raw.githubusercontent.com/TRXSH04/dotfiles/main/install.ps1 | iex'
            } else {
                foreach ($jsonFile in @('zen-themes.json', 'customKeys.json')) {
                    $jfSrc = Join-Path $zenSrc $jsonFile
                    $jfDst = Join-Path $zenProfile $jsonFile
                    if (Test-Path -LiteralPath $jfSrc) {
                        Backup-Path -TargetPath $jfDst -RelativeName "zen\$jsonFile"
                        Copy-Item -LiteralPath $jfSrc -Destination $jfDst -Force
                    }
                }

                $chromeSrc = Join-Path $zenSrc 'chrome'
                $chromeDst = Join-Path $zenProfile 'chrome'
                if (Test-Path -LiteralPath $chromeSrc) {
                    Backup-Path -TargetPath $chromeDst -RelativeName 'zen\chrome'
                    Ensure-Dir -Path $chromeDst
                    Copy-Item -Path (Join-Path $chromeSrc '*') -Destination $chromeDst -Recurse -Force
                }

                $combinedParts = New-Object System.Collections.Generic.List[string]
                $userJsSrc = Join-Path $zenSrc 'user.js'
                if (Test-Path -LiteralPath $userJsSrc) {
                    [void]$combinedParts.Add('// --- Base user.js ---')
                    [void]$combinedParts.Add((Read-Utf8Text -Path $userJsSrc).TrimEnd())
                }
                $zenPrefsSrc = Join-Path $zenSrc 'zen-prefs.js'
                if (Test-Path -LiteralPath $zenPrefsSrc) {
                    if ($combinedParts.Count -gt 0) { [void]$combinedParts.Add('') }
                    [void]$combinedParts.Add('// --- Zen UI & Mod Preferences ---')
                    [void]$combinedParts.Add((Read-Utf8Text -Path $zenPrefsSrc).TrimEnd())
                }
                if ($combinedParts.Count -gt 0) {
                    $userJsDst = Join-Path $zenProfile 'user.js'
                    Backup-Path -TargetPath $userJsDst -RelativeName 'zen\user.js'
                    Write-Utf8NoBom -Path $userJsDst -Content (($combinedParts -join "`r`n") + "`r`n")
                }

                if ($null -ne $zenExePath -and (Test-Path -LiteralPath $zenExePath)) {
                    Start-Process -FilePath $zenExePath | Out-Null
                    Write-Host "  [INFO] Restarted Zen Browser." -ForegroundColor DarkGray
                }

                Write-Host "  [OK] Zen Browser -> $zenProfile" -ForegroundColor Green
                [void]$summary.Add("[OK] Zen Browser customizations (mods, shortcuts, user.js & UI prefs - no pins/history) deployed to $zenProfile")
            }
        }
    }

    # 11. Google Antigravity (app install only)
    if ($selectedKeys -contains 'antigravity') {
        $prevPct = [int][Math]::Round(($deployDone / [double]$deployTotal) * 100)
        $deployDone++
        $nextPct = [int][Math]::Round(($deployDone / [double]$deployTotal) * 100)
        Show-PacmanSweep -Label 'Checking Antigravity' -FromPercent $prevPct -ToPercent $nextPct -Steps 10 -DelayMs 25 -FinishLine:($deployDone -eq $deployTotal)
        if (-not $doInstallApps) {
            [void]$summary.Add("[INFO] Google Antigravity is app-only; re-run without -SkipApps to install Google.Antigravity.")
        } else {
            Write-Host "  [OK] Google Antigravity -> ready" -ForegroundColor Green
            Add-NextStep -List $nextSteps -Title 'Sign into Google Antigravity' -Detail 'Sign in so the agy CLI works for live quota data in the YASB widget.' -Optional
        }
    }

    # 12. Fastfetch
    if ($selectedKeys -contains 'fastfetch') {
        $prevPct = [int][Math]::Round(($deployDone / [double]$deployTotal) * 100)
        $deployDone++
        $nextPct = [int][Math]::Round(($deployDone / [double]$deployTotal) * 100)
        Show-PacmanSweep -Label 'Deploying Fastfetch' -FromPercent $prevPct -ToPercent $nextPct -Steps 10 -DelayMs 25 -FinishLine:($deployDone -eq $deployTotal)
        $ffSrcDir = Join-Path $RepoRoot 'fastfetch'
        $ffDstDir = Join-Path $UserProfile '.config\fastfetch'
        if (Test-Path -LiteralPath $ffSrcDir) {
            Ensure-Dir -Path $ffDstDir
            foreach ($ffFile in @('config.jsonc', 'pond-butterfly.txt', 'pond-butterfly.sixel', 'pond-butterfly-sm.sixel')) {
                $sf = Join-Path $ffSrcDir $ffFile
                $df = Join-Path $ffDstDir $ffFile
                if (Test-Path -LiteralPath $sf) {
                    Backup-Path -TargetPath $df -RelativeName "fastfetch\$ffFile"
                    Write-Utf8NoBom -Path $df -Content (Read-Utf8Text -Path $sf)
                }
            }
            foreach ($ffBin in @('pond-butterfly.png')) {
                $sf = Join-Path $ffSrcDir $ffBin
                $df = Join-Path $ffDstDir $ffBin
                if (Test-Path -LiteralPath $sf) {
                    Backup-Path -TargetPath $df -RelativeName "fastfetch\$ffBin"
                    Copy-Item -LiteralPath $sf -Destination $df -Force
                }
            }
            Write-Host "  [OK] Fastfetch -> $ffDstDir" -ForegroundColor Green
            [void]$summary.Add("[OK] Fastfetch config and Pond butterfly logo deployed to $ffDstDir")
        }
    }

    # 13. btop
    if ($selectedKeys -contains 'btop') {
        $prevPct = [int][Math]::Round(($deployDone / [double]$deployTotal) * 100)
        $deployDone++
        $nextPct = [int][Math]::Round(($deployDone / [double]$deployTotal) * 100)
        Show-PacmanSweep -Label 'Deploying btop' -FromPercent $prevPct -ToPercent $nextPct -Steps 10 -DelayMs 25 -FinishLine:($deployDone -eq $deployTotal)
        $btopSrc = Join-Path $RepoRoot 'btop\btop.conf'
        if (Test-Path -LiteralPath $btopSrc) {
            $btopContent = Read-Utf8Text -Path $btopSrc
            $btopDstDir = Find-BtopConfigDir
            if ($null -ne $btopDstDir) {
                $btopDst = Join-Path $btopDstDir 'btop.conf'
                Backup-Path -TargetPath $btopDst -RelativeName 'btop\btop.conf'
                Write-Utf8NoBom -Path $btopDst -Content $btopContent

                # Keep Scoop current\btop.conf synced if separate from persist\btop
                $scoopCurrent = Join-Path $UserProfile 'scoop\apps\btop\current\btop.conf'
                if (($btopDstDir -ieq (Join-Path $UserProfile 'scoop\persist\btop')) -and (Test-Path -LiteralPath $scoopCurrent)) {
                    $hPersist = (Get-FileHash -LiteralPath $btopDst).Hash
                    $hCurrent = (Get-FileHash -LiteralPath $scoopCurrent).Hash
                    if ($hPersist -ne $hCurrent) {
                        Write-Utf8NoBom -Path $scoopCurrent -Content $btopContent
                    }
                }
                Write-Host "  [OK] btop -> $btopDst" -ForegroundColor Green
                [void]$summary.Add("[OK] btop config deployed to $btopDst")
            } else {
                $fallbackDir = Join-Path $UserProfile '.config\btop'
                $fallbackDst = Join-Path $fallbackDir 'btop.conf'
                Ensure-Dir -Path $fallbackDir
                Write-Utf8NoBom -Path $fallbackDst -Content $btopContent
                Write-Host "  [OK] btop -> $fallbackDst (fallback)" -ForegroundColor Green
                [void]$summary.Add("[INFO] btop4win executable not found; saved btop.conf to $fallbackDst. Install 'aristocratos.btop4win' (or 'scoop install btop') and re-run '.\install.ps1 -Only btop -SkipApps'.")
            }
        }
    }

    # 14. Argus (app install only)
    if ($selectedKeys -contains 'argus') {
        $prevPct = [int][Math]::Round(($deployDone / [double]$deployTotal) * 100)
        $deployDone++
        $nextPct = [int][Math]::Round(($deployDone / [double]$deployTotal) * 100)
        Show-PacmanSweep -Label 'Checking Argus' -FromPercent $prevPct -ToPercent $nextPct -Steps 10 -DelayMs 25 -FinishLine:($deployDone -eq $deployTotal)
        if (-not $doInstallApps) {
            [void]$summary.Add("[INFO] Argus is app-only; re-run without -SkipApps to install Ray-lea.Argus.")
        } else {
            Write-Host "  [OK] Argus -> ready" -ForegroundColor Green
            Add-NextStep -List $nextSteps -Title 'Replace Windows Task Manager with Argus' -Detail 'Open Argus -> Settings -> enable Replace Windows Task Manager (requires Admin) for Ctrl+Shift+Esc.' -Optional
        }
    }

    # 15. ZapFast (app install only)
    if ($selectedKeys -contains 'zapfast') {
        $prevPct = [int][Math]::Round(($deployDone / [double]$deployTotal) * 100)
        $deployDone++
        $nextPct = [int][Math]::Round(($deployDone / [double]$deployTotal) * 100)
        Show-PacmanSweep -Label 'Checking ZapFast' -FromPercent $prevPct -ToPercent $nextPct -Steps 10 -DelayMs 25 -FinishLine:($deployDone -eq $deployTotal)
        if (-not $doInstallApps) {
            [void]$summary.Add("[INFO] ZapFast is app-only; re-run without -SkipApps to install ZapFast.")
        } else {
            Write-Host "  [OK] ZapFast -> ready" -ForegroundColor Green
            Add-NextStep -List $nextSteps -Title 'Link ZapFast to WhatsApp' -Detail 'Launch ZapFast once and scan the WhatsApp QR code from your phone.' -Optional
        }
    }

    $needsExplorerRestart = $false

    # 16. Clean Taskbar (unpin all apps + hide Widgets/Chat/Task View)
    if ($selectedKeys -contains 'taskbar') {
        $prevPct = [int][Math]::Round(($deployDone / [double]$deployTotal) * 100)
        $deployDone++
        $nextPct = [int][Math]::Round(($deployDone / [double]$deployTotal) * 100)
        Show-PacmanSweep -Label 'Cleaning Taskbar' -FromPercent $prevPct -ToPercent $nextPct -Steps 10 -DelayMs 25 -FinishLine:($deployDone -eq $deployTotal)

        $taskbarPinnedDir = Join-Path $AppData 'Microsoft\Internet Explorer\Quick Launch\User Pinned\TaskBar'
        if (-not $NoBackup) {
            Backup-Path -TargetPath $taskbarPinnedDir -RelativeName 'taskbar\UserPinnedTaskBar'
            try {
                $regBackupDir = Join-Path $BackupRoot 'taskbar'
                Ensure-Dir -Path $regBackupDir
                $regBackupFile = Join-Path $regBackupDir 'Taskband.reg'
                $prev = $ErrorActionPreference
                $ErrorActionPreference = 'Continue'
                try {
                    & reg.exe export 'HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\Taskband' $regBackupFile /y 2>$null | Out-Null
                } finally {
                    $ErrorActionPreference = $prev
                }
            } catch { }
        }

        if (Test-Path -LiteralPath $taskbarPinnedDir) {
            foreach ($lnk in @(Get-ChildItem -LiteralPath $taskbarPinnedDir -File -Filter '*.lnk' -ErrorAction SilentlyContinue)) {
                Remove-Item -LiteralPath $lnk.FullName -Force -ErrorAction SilentlyContinue
            }
        }

        $taskbandPath = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Taskband'
        try {
            if (-not (Test-Path -LiteralPath $taskbandPath)) {
                New-Item -Path $taskbandPath -Force -ErrorAction Stop | Out-Null
            }
            Set-ItemProperty -Path $taskbandPath -Name 'Favorites' -Value ([byte[]](0xFF)) -Type Binary -ErrorAction Stop
            if ($null -ne (Get-ItemProperty -Path $taskbandPath -Name 'FavoritesResolve' -ErrorAction SilentlyContinue)) {
                Remove-ItemProperty -Path $taskbandPath -Name 'FavoritesResolve' -ErrorAction Stop
            }
        } catch {
            Write-Warning "Could not update Taskband registry values: $($_.Exception.Message)"
            [void]$summary.Add("[WARN] Could not clear Taskband registry values: $($_.Exception.Message)")
        }

        $advPath = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'
        $blockedToggles = New-Object System.Collections.Generic.List[string]
        $tbAdvSnapshot = New-Object System.Collections.Generic.List[object]
        if (Test-Path -LiteralPath $advPath) {
            $advToggles = @(
                @{ Name = 'TaskbarDa'; Label = 'Widgets' },
                @{ Name = 'TaskbarMn'; Label = 'Chat' },
                @{ Name = 'ShowTaskViewButton'; Label = 'Task View' }
            )
            foreach ($item in $advToggles) {
                $existed = $false
                $origVal = $null
                $origType = 'DWord'
                try {
                    $regItem = Get-Item -LiteralPath $advPath -ErrorAction Stop
                    if ($regItem.GetValueNames() -contains $item.Name) {
                        $existed = $true
                        $origVal = $regItem.GetValue($item.Name)
                        $kind = $regItem.GetValueKind($item.Name)
                        if ($null -ne $kind) { $origType = $kind.ToString() }
                    }
                } catch { }
                if (-not $NoBackup) {
                    [void]$tbAdvSnapshot.Add([PSCustomObject]@{
                        Path    = $advPath
                        Name    = $item.Name
                        Existed = [bool]$existed
                        Value   = $origVal
                        Type    = $origType
                    })
                }
                if ($existed -and ($origVal -eq 0)) {
                    continue
                }
                try {
                    Set-ItemProperty -Path $advPath -Name $item.Name -Value 0 -Type DWord -ErrorAction Stop
                } catch {
                    [void]$blockedToggles.Add("$($item.Name) ($($item.Label))")
                }
            }
            if (-not $NoBackup -and $tbAdvSnapshot.Count -gt 0) {
                try {
                    $tbAdvSnapPath = Join-Path $BackupRoot 'taskbar\advanced-backup.json'
                    Write-Utf8NoBom -Path $tbAdvSnapPath -Content (ConvertTo-Json -InputObject @($tbAdvSnapshot.ToArray()) -Depth 5)
                } catch { }
            }
        }

        $needsExplorerRestart = $true

        Write-Host "  [OK] Clean Taskbar -> unpinned taskbar apps" -ForegroundColor Green
        if ($blockedToggles.Count -gt 0) {
            $blockedList = $blockedToggles -join ', '
            Write-Host "  [INFO] Windows protected $blockedList -- toggle off manually in Settings > Personalization > Taskbar." -ForegroundColor Yellow
            [void]$summary.Add("[OK] Cleared taskbar pins (Windows protected: $blockedList).")
            Add-NextStep -List $nextSteps -Title "Hide taskbar toggle(s): $blockedList" -Detail 'Windows blocks scripts from changing this -- toggle it off in Settings -> Personalization -> Taskbar.'
        } else {
            [void]$summary.Add("[OK] Cleared taskbar pins and hid Widgets, Chat, and Task View.")
        }
    }

    # 17. Windows UI Tweaks (optional: Dark Mode, file extensions, Snap Assist off, Bing search off)
    if ($selectedKeys -contains 'ui-tweaks') {
        $prevPct = [int][Math]::Round(($deployDone / [double]$deployTotal) * 100)
        $deployDone++
        $nextPct = [int][Math]::Round(($deployDone / [double]$deployTotal) * 100)
        Show-PacmanSweep -Label 'Applying UI Tweaks' -FromPercent $prevPct -ToPercent $nextPct -Steps 10 -DelayMs 25 -FinishLine:($deployDone -eq $deployTotal)

        $uiTweaks = @(
            @{ Path = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize'; Name = 'AppsUseLightTheme'; Value = 0; Type = 'DWord'; Label = 'Dark Mode (apps)' },
            @{ Path = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize'; Name = 'SystemUsesLightTheme'; Value = 0; Type = 'DWord'; Label = 'Dark Mode (system)' },
            @{ Path = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'; Name = 'HideFileExt'; Value = 0; Type = 'DWord'; Label = 'Show file extensions' },
            @{ Path = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'; Name = 'SnapAssist'; Value = 0; Type = 'DWord'; Label = 'Disable Snap Assist' },
            @{ Path = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'; Name = 'EnableSnapAssistFlyout'; Value = 0; Type = 'DWord'; Label = 'Disable Snap flyout' },
            @{ Path = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'; Name = 'EnableSnapBar'; Value = 0; Type = 'DWord'; Label = 'Disable Snap bar' },
            @{ Path = 'HKCU:\Control Panel\Desktop'; Name = 'WindowArrangementActive'; Value = '0'; Type = 'String'; Label = 'Disable Aero Snap drag' },
            @{ Path = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Search'; Name = 'BingSearchEnabled'; Value = 0; Type = 'DWord'; Label = 'Disable Bing search' },
            @{ Path = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Search'; Name = 'CortanaConsent'; Value = 0; Type = 'DWord'; Label = 'Disable Cortana consent' },
            @{ Path = 'HKCU:\Software\Policies\Microsoft\Windows\Explorer'; Name = 'DisableSearchBoxSuggestions'; Value = 1; Type = 'DWord'; Label = 'Disable Start web suggestions'; AdminOnly = $true }
        )

        $uiSnapshot = New-Object System.Collections.Generic.List[object]
        $uiChanged = 0
        $uiBlocked = New-Object System.Collections.Generic.List[string]
        $uiAdminSkipped = New-Object System.Collections.Generic.List[string]

        foreach ($tw in $uiTweaks) {
            if (($tw.Name -eq 'DisableSearchBoxSuggestions') -and $privStartPolicyApplied) {
                if (-not $NoBackup -and $null -ne $preStartPolicySnap) {
                    [void]$uiSnapshot.Add($preStartPolicySnap)
                }
                $uiChanged++
                continue
            }

            $existed = $false
            $origVal = $null
            $origType = $tw.Type
            try {
                if (Test-Path -LiteralPath $tw.Path) {
                    $regItem = Get-Item -LiteralPath $tw.Path -ErrorAction Stop
                    $valNames = $regItem.GetValueNames()
                    if ($valNames -contains $tw.Name) {
                        $existed = $true
                        $origVal = $regItem.GetValue($tw.Name)
                        $kind = $regItem.GetValueKind($tw.Name)
                        if ($null -ne $kind) { $origType = $kind.ToString() }
                    }
                }
            } catch { }

            if (-not $NoBackup) {
                [void]$uiSnapshot.Add([PSCustomObject]@{
                    Path    = $tw.Path
                    Name    = $tw.Name
                    Existed = [bool]$existed
                    Value   = $origVal
                    Type    = $origType
                })
            }

            if ($existed -and ([string]$origVal -eq [string]$tw.Value)) {
                continue
            }

            if (([bool]$tw.AdminOnly) -and (-not $isAdmin)) {
                [void]$uiAdminSkipped.Add($tw.Label)
                continue
            }

            try {
                if (-not (Test-Path -LiteralPath $tw.Path)) {
                    New-Item -Path $tw.Path -Force -ErrorAction Stop | Out-Null
                }
                New-ItemProperty -Path $tw.Path -Name $tw.Name -Value $tw.Value -PropertyType $tw.Type -Force -ErrorAction Stop | Out-Null
                $uiChanged++
            } catch {
                [void]$uiBlocked.Add($tw.Label)
            }
        }

        if (-not $NoBackup -and $uiSnapshot.Count -gt 0) {
            try {
                $uiSnapPath = Join-Path $BackupRoot 'ui-tweaks\backup.json'
                Write-Utf8NoBom -Path $uiSnapPath -Content (ConvertTo-Json -InputObject @($uiSnapshot.ToArray()) -Depth 5)
            } catch { }
        }

        if ($uiChanged -gt 0) {
            $needsExplorerRestart = $true
        }

        if ($uiBlocked.Count -gt 0) {
            $blockedUiStr = $uiBlocked -join ', '
            Write-Host "  [WARN] Windows UI Tweaks -> $uiChanged updated, blocked: $blockedUiStr" -ForegroundColor Yellow
            [void]$summary.Add("[WARN] Applied Windows UI Tweaks ($uiChanged updated; blocked: $blockedUiStr).")
        } elseif ($uiAdminSkipped.Count -gt 0) {
            $skippedAdminStr = $uiAdminSkipped -join ', '
            Write-Host "  [OK] Windows UI Tweaks -> applied ($uiChanged updated; undo with 'restore-dots')" -ForegroundColor Green
            Write-Host "  [INFO] Skipped admin-only policy ($skippedAdminStr) -- run as Admin or alongside Windhawk/Everything to apply." -ForegroundColor DarkGray
            [void]$summary.Add("[OK] Applied Windows UI Tweaks ($uiChanged updated; $skippedAdminStr requires Admin).")
        } else {
            Write-Host "  [OK] Windows UI Tweaks -> applied ($uiChanged updated; undo with 'restore-dots')" -ForegroundColor Green
            [void]$summary.Add("[OK] Applied Windows UI Tweaks (Dark Mode, file extensions, Snap Assist off, Bing search off).")
        }
    }

    if ($needsExplorerRestart) {
        Write-Host "  [INFO] Restarting Explorer to apply taskbar/UI changes..." -ForegroundColor DarkGray
        Stop-Process -Name 'explorer' -Force -ErrorAction SilentlyContinue
        Start-Sleep -Milliseconds 1200
        if (@(Get-Process -Name 'explorer' -ErrorAction SilentlyContinue).Count -eq 0) {
            Start-Process -FilePath 'explorer.exe' | Out-Null
        }
    }

    # Check if GlazeTiler / PyQt6 / CLI tools warrant a Next Step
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

    # ==============================================================================
    # Install Summary & What You Need To Do Next
    # ==============================================================================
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
