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
    (Task Manager), optional ZapFast (WhatsApp), and optional Clean Taskbar
    with automatic path templating for the current Windows user.
    Compatible with Windows PowerShell 5.1 and PowerShell 7+.
.PARAMETER All
    Non-interactive mode: select all 16 components (and install apps unless -SkipApps is set).
.PARAMETER Only
    Non-interactive mode: install only the specified components
    (glazewm, yasb, flow-launcher, everything, powershell, windows-terminal, fastfetch, btop, windhawk, spicetify, wallpapers, zen, antigravity, argus, zapfast, taskbar).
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
$ValidComponents = @('glazewm', 'yasb', 'flow-launcher', 'everything', 'powershell', 'windows-terminal', 'fastfetch', 'btop', 'windhawk', 'spicetify', 'wallpapers', 'zen', 'antigravity', 'argus', 'zapfast', 'taskbar')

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

    if (Test-Path -LiteralPath $TargetPath -PathType Container) {
        Copy-Item -LiteralPath $TargetPath -Destination $dest -Recurse -Force
    } else {
        Copy-Item -LiteralPath $TargetPath -Destination $dest -Force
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
    $cmd = Get-Command pythonw.exe -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($null -ne $cmd -and -not [string]::IsNullOrWhiteSpace($cmd.Source)) {
        return ($cmd.Source -replace '\\', '/')
    }
    $localPy = Join-Path $env:LOCALAPPDATA 'Python\bin\pythonw.exe'
    if (Test-Path -LiteralPath $localPy) {
        return ($localPy -replace '\\', '/')
    }
    $pyExe = Find-PythonExe
    if ($null -ne $pyExe) {
        $sibPyw = Join-Path (Split-Path -Path $pyExe -Parent) 'pythonw.exe'
        if (Test-Path -LiteralPath $sibPyw) {
            return ($sibPyw -replace '\\', '/')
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
    $cmd = Get-Command pwsh.exe -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($null -ne $cmd -and -not [string]::IsNullOrWhiteSpace($cmd.Source)) {
        return $cmd.Source
    }
    $candidates = @(
        (Join-Path $env:ProgramFiles 'PowerShell\7\pwsh.exe'),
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
        if ($null -ne $defaultProfilePath -and (Test-Path -LiteralPath $defaultProfilePath)) {
            return $defaultProfilePath
        }
        if ($null -ne $firstProfilePath -and (Test-Path -LiteralPath $firstProfilePath)) {
            return $firstProfilePath
        }
    }

    $profilesDir = Join-Path $zenRoot 'Profiles'
    if (Test-Path -LiteralPath $profilesDir) {
        $fallback = Get-ChildItem -LiteralPath $profilesDir -Directory -Filter '*.Default*' -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($null -ne $fallback) {
            return $fallback.FullName
        }
        $anyProfile = Get-ChildItem -LiteralPath $profilesDir -Directory -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($null -ne $anyProfile) {
            return $anyProfile.FullName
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
        if ($null -ne $pwshExe) {
            & $pwshExe -NoProfile -NonInteractive -Command "`$ConfirmPreference = 'None'; Install-Module -Name PSFzf -Scope CurrentUser -Force -AllowClobber -ErrorAction Stop"
            $modCode = $LASTEXITCODE
        } else {
            $oldConfirm = $ConfirmPreference
            $ConfirmPreference = 'None'
            try {
                Install-Module -Name PSFzf -Scope CurrentUser -Force -AllowClobber -ErrorAction Stop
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
        Refresh-SessionPath
        [void]$Summary.Add("[OK] Installed $Label ($Id).")
    } elseif ($LASTEXITCODE -eq -1978335107) {
        Write-Host "  [RETRY] Retrying $Label with --scope machine..." -ForegroundColor Yellow
        winget install --id $Id -e --scope machine --accept-source-agreements --accept-package-agreements
        if ($LASTEXITCODE -eq 0) {
            Refresh-SessionPath
            [void]$Summary.Add("[OK] Installed $Label ($Id) [machine scope].")
        } elseif ($LASTEXITCODE -eq -1978335107) {
            [void]$Summary.Add("[INFO] $Label is user-scoped; run 'winget install --id $Id -e' in a non-admin terminal.")
        } else {
            Write-Warning "Failed to install $Label ($Id) (exit code $LASTEXITCODE)."
            [void]$Summary.Add("[WARN] Failed to install $Label ($Id) (exit code $LASTEXITCODE).")
        }
    } else {
        Write-Warning "Failed to install $Label ($Id) (exit code $LASTEXITCODE)."
        [void]$Summary.Add("[WARN] Failed to install $Label ($Id) (exit code $LASTEXITCODE).")
    }
}

function Install-ZapFast {
    param([System.Collections.ArrayList]$Summary)
    $localDir = Join-Path $env:LOCALAPPDATA 'Programs\ZapFast'
    $cmd = Get-Command zapfast.exe -ErrorAction SilentlyContinue | Select-Object -First 1
    if ((Test-Path -LiteralPath $localDir) -or ($null -ne $cmd)) {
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

    $installedIds = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($pDir in (Get-ChildItem -LiteralPath $dstPluginsRoot -Directory -ErrorAction SilentlyContinue)) {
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

    $missing = @($pluginList | Where-Object { -not $installedIds.Contains([string]$_.ID) })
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
        foreach ($dl in @($item.Downloads)) {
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
        [int]$Width = 76
    )
    $out = $Text
    if ($out.Length -gt $Width) {
        $out = $out.Substring(0, $Width)
    } elseif ($out.Length -lt $Width) {
        $out = $out.PadRight($Width)
    }
    Write-Host $out -ForegroundColor $ForegroundColor
}

function Render-InteractiveMenuFrame {
    param(
        [Parameter(Mandatory = $true)][array]$Items,
        [Parameter(Mandatory = $true)][bool]$IncludeApps,
        [Parameter(Mandatory = $true)][int]$CursorIndex,
        [Parameter(Mandatory = $true)][int]$PacFrame,
        [string]$StatusMsg = '',
        [string]$PresetName = '',
        [int]$BoxWidth = 76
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

    # Header bar + interactive Pac-Man track (1 line)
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

    # Compact 1-line component rows
    for ($i = 0; $i -lt $Items.Count; $i++) {
        $item = $Items[$i]
        $isCur = ($i -eq $CursorIndex)
        $ptr = if ($isCur) { '>' } else { ' ' }
        $mark = if ($item.Selected) { 'x' } else { ' ' }
        $numStr = ('{0,2}' -f ($i + 1))
        $dlCount = @($item.Downloads).Count
        $badge = if ($dlCount -eq 0) {
            '[repo only]'
        } elseif (-not $IncludeApps) {
            '[cfg only]'
        } elseif ($dlCount -eq 1) {
            '[1 pkg]'
        } else {
            "[$dlCount pkgs]"
        }
        $tagPart = if ([string]::IsNullOrWhiteSpace($item.Tag)) { '' } else { " $($item.Tag)" }
        $leftText = ("  {0} [{1}] {2}. {3}{4}" -f $ptr, $mark, $numStr, $item.Name, $tagPart)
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

    # Live Inspector Box for the highlighted row (5 lines)
    $borderH = '+' + ('-' * ($BoxWidth - 2)) + '+'
    Write-TuiLine -Text $borderH -ForegroundColor DarkCyan -Width $BoxWidth
    if ($CursorIndex -lt $Items.Count) {
        $cur = $Items[$CursorIndex]
        $curDlList = @($cur.Downloads)
        $dlDesc = if ($curDlList.Count -eq 0) {
            'None (bundled directly in repo)'
        } elseif (-not $IncludeApps) {
            '(skipped - app downloads are OFF)'
        } else {
            ($curDlList -join ', ')
        }
        $cfgDesc = [string]$cur.Configs
        $hdrTitle = "  Inspecting: $($cur.Name)"
        if (-not [string]::IsNullOrWhiteSpace($cur.Tag)) {
            $hdrTitle += " $($cur.Tag)"
        }
        $line1 = '| ' + $hdrTitle.TrimStart().PadRight($innerW) + ' |'
        $dText = "Downloads: $dlDesc"
        if ($dText.Length -gt $innerW) { $dText = $dText.Substring(0, $innerW - 3) + '...' }
        $cText = "Configs:   $cfgDesc"
        if ($cText.Length -gt $innerW) { $cText = $cText.Substring(0, $innerW - 3) + '...' }
        Write-TuiLine -Text $line1 -ForegroundColor Cyan -Width $BoxWidth
        Write-TuiLine -Text ('| ' + $dText.PadRight($innerW) + ' |') -ForegroundColor White -Width $BoxWidth
        Write-TuiLine -Text ('| ' + $cText.PadRight($innerW) + ' |') -ForegroundColor Gray -Width $BoxWidth
    } else {
        $hdrTitle = 'Inspecting: Download & install missing apps, tools & fonts'
        $dText = if ($IncludeApps) {
            'Mode: ON  - installs missing winget apps, cargo/pip tools & fonts'
        } else {
            'Mode: OFF - skips all downloads and deploys config files only'
        }
        $cText = 'Tip: Press [Space] or [d] anytime to flip app downloads ON/OFF'
        Write-TuiLine -Text ('| ' + $hdrTitle.PadRight($innerW) + ' |') -ForegroundColor Cyan -Width $BoxWidth
        Write-TuiLine -Text ('| ' + $dText.PadRight($innerW) + ' |') -ForegroundColor White -Width $BoxWidth
        Write-TuiLine -Text ('| ' + $cText.PadRight($innerW) + ' |') -ForegroundColor Gray -Width $BoxWidth
    }
    Write-TuiLine -Text $borderH -ForegroundColor DarkCyan -Width $BoxWidth

    # Deduplicated live download summary (2 lines max)
    $selCount = @($Items | Where-Object { $_.Selected }).Count
    $plannedDownloads = @(Get-SelectedDownloadsList -Items $Items -IncludeApps $IncludeApps)
    if ($selCount -eq 0) {
        Write-TuiLine -Text '  Will download (0): Nothing selected.' -ForegroundColor Yellow -Width $BoxWidth
        Write-TuiLine -Text '' -ForegroundColor Gray -Width $BoxWidth
    } elseif (-not $IncludeApps) {
        Write-TuiLine -Text "  Selected: $selCount component(s) | App downloads: OFF (configs only)" -ForegroundColor Yellow -Width $BoxWidth
        Write-TuiLine -Text '' -ForegroundColor Gray -Width $BoxWidth
    } else {
        $summaryText = if ($plannedDownloads.Count -eq 0) {
            '  Will download (0): none'
        } else {
            "  Will download ($($plannedDownloads.Count)): $($plannedDownloads -join ', ')"
        }
        if ($summaryText.Length -le $BoxWidth) {
            Write-TuiLine -Text $summaryText -ForegroundColor Cyan -Width $BoxWidth
            Write-TuiLine -Text '' -ForegroundColor Gray -Width $BoxWidth
        } else {
            $cut = $summaryText.LastIndexOf(', ', $BoxWidth - 1)
            if ($cut -lt 20) { $cut = $BoxWidth }
            $firstLine = $summaryText.Substring(0, $cut)
            $secondLine = '    ' + $summaryText.Substring($cut).TrimStart(',', ' ')
            if ($secondLine.Length -gt $BoxWidth) {
                $secondLine = $secondLine.Substring(0, $BoxWidth - 3) + '...'
            }
            Write-TuiLine -Text $firstLine -ForegroundColor Cyan -Width $BoxWidth
            Write-TuiLine -Text $secondLine -ForegroundColor DarkCyan -Width $BoxWidth
        }
    }

    # Toast / preset indicator + controls bar
    $toastLine = if (-not [string]::IsNullOrWhiteSpace($StatusMsg)) {
        "  >> $StatusMsg"
    } elseif (-not [string]::IsNullOrWhiteSpace($PresetName)) {
        "  Preset: $PresetName"
    } else {
        ''
    }
    $toastColor = if ($StatusMsg -match 'Select at least') { 'Red' } else { 'Magenta' }
    Write-TuiLine -Text $toastLine -ForegroundColor $toastColor -Width $BoxWidth
    Write-TuiLine -Text '  [Up/Dn/jk] Move [Space] Toggle [p] Preset [d] DL [a/n] All [Enter] [q]' -ForegroundColor DarkGray -Width $BoxWidth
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

        for ($i = 0; $i -lt $Items.Count; $i++) {
            $item = $Items[$i]
            $mark = if ($item.Selected) { 'x' } else { ' ' }
            $numStr = ('{0,2}' -f ($i + 1))
            $titleColor = if ($item.Selected) { 'Green' } else { 'Gray' }

            Write-Host ("  [{0}] {1}. {2}" -f $mark, $numStr, $item.Name) -NoNewline -ForegroundColor $titleColor
            if (-not [string]::IsNullOrWhiteSpace($item.Tag)) {
                $tagColor = if ($item.Tag -match 'Admin') { 'Yellow' } else { 'DarkCyan' }
                Write-Host "  $($item.Tag)" -ForegroundColor $tagColor
            } else {
                Write-Host ""
            }

            $dlList = @($item.Downloads)
            if ($dlList.Count -eq 0) {
                Write-Host "          Downloads: None (bundled in repo)" -ForegroundColor DarkGray
            } elseif ($InstallAppsFlag.Value) {
                $dlText = $dlList -join ', '
                $dlColor = if ($item.Selected) { 'Cyan' } else { 'DarkGray' }
                Write-Host "          Downloads: $dlText" -ForegroundColor $dlColor
            } else {
                Write-Host "          Downloads: (skipped - configs only)" -ForegroundColor DarkGray
            }

            Write-Host "          Configs:   $($item.Configs)" -ForegroundColor DarkGray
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
        } elseif ($plannedDownloads.Count -eq 0) {
            Write-Host "  Selected: $selectedCount component(s) | Will download (0): none" -ForegroundColor Cyan
        } else {
            Write-Host "  Will download ($($plannedDownloads.Count)): $($plannedDownloads -join ', ')" -ForegroundColor Cyan
        }
        Write-Host "--------------------------------------------------------------" -ForegroundColor DarkGray
        Write-Host ""
        Write-Host "Toggle numbers (e.g. 1 3 10 or 2,5), [a] All, [n] None, [d] Downloads, [Enter] Start, [q] Quit" -ForegroundColor DarkGray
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
        @{ Name = 'Core Rice';       Keys = @('glazewm','yasb','flow-launcher','everything','powershell','windows-terminal','fastfetch','btop','windhawk','spicetify','wallpapers'); Apps = $true },
        @{ Name = 'Full Everything'; Keys = @($Items | ForEach-Object { $_.Key }); Apps = $true },
        @{ Name = 'Terminal Stack';  Keys = @('powershell','windows-terminal','fastfetch','btop'); Apps = $true },
        @{ Name = 'Configs Only';    Keys = $null; Apps = $false }
    )
    $presetIdx = 0
    $cursor = 0
    $maxIdx = $Items.Count # 0..Items.Count-1 are components; Items.Count is downloads toggle
    $pacFrame = 0
    $statusMsg = ''
    $boxW = 76
    try {
        $winW = [Console]::WindowWidth
        if ($winW -gt 0 -and $winW -lt 78) {
            $boxW = [Math]::Max(58, $winW - 2)
        }
    } catch {
        $boxW = 76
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
                -BoxWidth $boxW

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
                $InstallAppsFlag.Value = $false
                $statusMsg = 'Cleared all selections'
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
        [PSCustomObject]@{
            Key       = 'glazewm'
            Name      = 'GlazeWM'
            Tag       = ''
            Downloads = @('GlazeWM', 'Rustup + GlazeTiler (cargo)', 'JetBrainsMono Nerd Font')
            Configs   = '~/.glzr/glazewm/config.yaml'
            Selected  = $true
        },
        [PSCustomObject]@{
            Key       = 'yasb'
            Name      = 'YASB'
            Tag       = ''
            Downloads = @('YASB', 'Python 3.13 + PyQt6 (pip)', 'JetBrainsMono Nerd Font')
            Configs   = '~/.config/yasb/ (bar, styles, Antigravity widget)'
            Selected  = $true
        },
        [PSCustomObject]@{
            Key       = 'flow-launcher'
            Name      = 'Flow Launcher'
            Tag       = ''
            Downloads = @('Flow Launcher', 'Everything', 'JetBrainsMono Nerd Font')
            Configs   = 'Settings, tb.xaml theme, Explorer wired to Everything'
            Selected  = $true
        },
        [PSCustomObject]@{
            Key       = 'everything'
            Name      = 'Everything'
            Tag       = ''
            Downloads = @('Everything')
            Configs   = 'Everything.ini + background startup & service'
            Selected  = $true
        },
        [PSCustomObject]@{
            Key       = 'powershell'
            Name      = 'PowerShell 7 + Oh My Posh'
            Tag       = ''
            Downloads = @('PowerShell 7', 'Oh My Posh', 'eza', 'fzf', 'PSFzf (module)', 'JetBrainsMono Nerd Font')
            Configs   = 'PS7 profile, TokyoNight OMP theme, regenerated .omp.ps1'
            Selected  = $true
        },
        [PSCustomObject]@{
            Key       = 'windows-terminal'
            Name      = 'Windows Terminal'
            Tag       = ''
            Downloads = @('Windows Terminal', 'JetBrainsMono Nerd Font')
            Configs   = 'TokyoNightStorm scheme, acrylic, Nerd Font'
            Selected  = $true
        },
        [PSCustomObject]@{
            Key       = 'fastfetch'
            Name      = 'Fastfetch'
            Tag       = ''
            Downloads = @('Fastfetch', 'JetBrainsMono Nerd Font')
            Configs   = '~/.config/fastfetch/ (Pond butterfly + 3-group tree)'
            Selected  = $true
        },
        [PSCustomObject]@{
            Key       = 'btop'
            Name      = 'btop'
            Tag       = ''
            Downloads = @('btop4win', 'JetBrainsMono Nerd Font')
            Configs   = 'btop.conf (terminal TTY theme, transparent, braille)'
            Selected  = $true
        },
        [PSCustomObject]@{
            Key       = 'windhawk'
            Name      = 'Windhawk'
            Tag       = '[Admin required]'
            Downloads = @('Windhawk')
            Configs   = '10 mod registry settings (HKLM)'
            Selected  = $true
        },
        [PSCustomObject]@{
            Key       = 'spicetify'
            Name      = 'Spicetify'
            Tag       = ''
            Downloads = @('Spotify (website .exe)', 'Spicetify CLI + Marketplace')
            Configs   = 'config-xpui.ini + Hazy theme'
            Selected  = $true
        },
        [PSCustomObject]@{
            Key       = 'wallpapers'
            Name      = 'Wallpapers'
            Tag       = ''
            Downloads = @()
            Configs   = '34 images -> ~/Wallpapers'
            Selected  = $true
        },
        [PSCustomObject]@{
            Key       = 'zen'
            Name      = 'Zen Browser'
            Tag       = '[optional]'
            Downloads = @('Zen Browser')
            Configs   = 'Mods, shortcuts, user.js & UI prefs (no pins/history)'
            Selected  = $false
        },
        [PSCustomObject]@{
            Key       = 'antigravity'
            Name      = 'Google Antigravity'
            Tag       = '[optional]'
            Downloads = @('Google Antigravity')
            Configs   = 'App install only (powers YASB Antigravity widget)'
            Selected  = $false
        },
        [PSCustomObject]@{
            Key       = 'argus'
            Name      = 'Argus (Task Manager)'
            Tag       = '[optional]'
            Downloads = @('Argus')
            Configs   = 'App install only (modern Rust Task Manager)'
            Selected  = $false
        },
        [PSCustomObject]@{
            Key       = 'zapfast'
            Name      = 'ZapFast (WhatsApp)'
            Tag       = '[optional]'
            Downloads = @('ZapFast (GitHub MSI)')
            Configs   = 'App install only (native Rust WhatsApp client)'
            Selected  = $false
        },
        [PSCustomObject]@{
            Key       = 'taskbar'
            Name      = 'Clean Taskbar'
            Tag       = '[optional]'
            Downloads = @()
            Configs   = 'Unpin all taskbar apps + hide Widgets/Chat/Task View'
            Selected  = $false
        }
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
            Install-GlazeTiler -Summary $summary
        }
        if ($selectedKeys -contains 'yasb') {
            Install-WingetPackage -Id 'AmN.yasb' -Label 'YASB' -Summary $summary
            Install-PyQt6 -Summary $summary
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
            if ($null -ne $storeSpotify) {
                Write-Warning "Microsoft Store version of Spotify detected (SpotifyAB.SpotifyMusic). Spicetify does NOT support the Store version -- please uninstall it and use the website version."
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

            # Create Startup shortcut for the YASB Antigravity usage popup daemon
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

            $pluginsManifestPath = Join-Path $flowSrcDir 'plugins.json'
            if (Test-Path -LiteralPath $pluginsManifestPath) {
                $remainingPlugins = @()
                if ($doInstallApps) {
                    $remainingPlugins = @(Install-FlowLauncherPlugins -PluginsManifestPath $pluginsManifestPath -FlowDstDir $flowDstDir -Summary $summary)
                } else {
                    $remainingPlugins = @(ConvertFrom-JsonArray -JsonText (Read-Utf8Text -Path $pluginsManifestPath))
                }
                if ($remainingPlugins.Count -gt 0) {
                    Write-Host "  [INFO] Third-party Flow Launcher plugins to install via 'pm install <Name>':" -ForegroundColor Yellow
                    foreach ($pl in $remainingPlugins) {
                        Write-Host "         - pm install $($pl.Name)  (v$($pl.Version))" -ForegroundColor DarkGray
                    }
                    $names = ($remainingPlugins | ForEach-Object { $_.Name }) -join ', '
                    [void]$summary.Add("[INFO] Flow Launcher plugins to install via 'pm install': $names")
                }
            }

            if ($null -ne $flowExePath -and (Test-Path -LiteralPath $flowExePath)) {
                Start-Process -FilePath $flowExePath | Out-Null
                Write-Host "  [INFO] Restarted Flow Launcher." -ForegroundColor DarkGray
            }

            Write-Host "  [OK] Flow Launcher -> $flowDstDir" -ForegroundColor Green
            [void]$summary.Add("[OK] Flow Launcher settings and theme 'tb.xaml' deployed to $flowDstDir")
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
            $mods = @(ConvertFrom-JsonArray -JsonText (Read-Utf8Text -Path $modsJsonPath))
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
                                    foreach ($entry in $mod.settings) {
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
            $hasSpBackup = Test-Path -LiteralPath (Join-Path $spDstDir 'Backup\xpui.spa')
            $spArgs = if ($hasSpBackup) { @('apply') } else { @('backup', 'apply') }
            $spCmdLabel = "spicetify $($spArgs -join ' ')"
            if ($null -ne $spicetifyExe) {
                if (-not (Test-Path -LiteralPath $spotifyPrefs)) {
                    [void]$summary.Add("[INFO] Open Spotify once and sign in (to create prefs), then run '$spCmdLabel'.")
                } else {
                    $runApply = $All
                    if (-not $nonInteractive) {
                        $ans = Read-Host "  Run '$spCmdLabel' now? (y/N)"
                        $runApply = ($ans.Trim().ToLowerInvariant() -eq 'y')
                    }
                    if ($runApply) {
                        try {
                            $prev = $ErrorActionPreference
                            $ErrorActionPreference = 'Continue'
                            & $spicetifyExe @spArgs
                            $spCode = $LASTEXITCODE
                            $ErrorActionPreference = $prev
                            if ($spCode -eq 0) {
                                [void]$summary.Add("[OK] Executed '$spCmdLabel'.")
                            } else {
                                [void]$summary.Add("[WARN] '$spCmdLabel' exited with code $spCode.")
                            }
                        } catch {
                            Write-Warning "$spCmdLabel failed: $($_.Exception.Message)"
                            [void]$summary.Add("[WARN] '$spCmdLabel' failed: $($_.Exception.Message)")
                        }
                    } else {
                        [void]$summary.Add("[INFO] Run '$spCmdLabel' whenever you're ready.")
                    }
                }
            } else {
                [void]$summary.Add("[INFO] Install Spicetify CLI, sign into Spotify (website version), then run '$spCmdLabel'.")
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
                $zenExe = Find-ZenExe
                if ($null -ne $zenExe) {
                    try {
                        $p = Start-Process -FilePath $zenExe -ArgumentList @('-headless', '-CreateProfile', '"Default User"') -PassThru -ErrorAction Stop
                        if ($null -ne $p) {
                            $exited = $p.WaitForExit(8000)
                            if (-not $exited -and -not $p.HasExited) {
                                Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue
                            }
                        }
                    } catch { }
                    Start-Sleep -Milliseconds 500
                    $zenProfile = Find-ZenProfileDir
                }
            }

            if ($null -eq $zenProfile) {
                Write-Warning "Zen Browser profile not found. Open Zen once to create a profile, then re-run the installer (select only Zen, or run '.\install.ps1 -Only zen -SkipApps')."
                [void]$summary.Add("[INFO] Open Zen Browser once to create a profile, then re-run the installer (select only Zen, or run '.\install.ps1 -Only zen -SkipApps').")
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
            [void]$summary.Add("[INFO] Sign into Google Antigravity (and ensure 'agy' CLI is set up) for live YASB quota data.")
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
            foreach ($ffFile in @('config.jsonc', 'pond-butterfly.txt')) {
                $sf = Join-Path $ffSrcDir $ffFile
                $df = Join-Path $ffDstDir $ffFile
                if (Test-Path -LiteralPath $sf) {
                    Backup-Path -TargetPath $df -RelativeName "fastfetch\$ffFile"
                    Write-Utf8NoBom -Path $df -Content (Read-Utf8Text -Path $sf)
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
            [void]$summary.Add("[INFO] Optional: open Argus -> Settings -> Replace Windows Task Manager (requires Admin).")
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
            [void]$summary.Add("[INFO] Launch ZapFast once and scan the WhatsApp QR code to link your device.")
        }
    }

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
        if (Test-Path -LiteralPath $advPath) {
            $advToggles = @(
                @{ Name = 'TaskbarDa'; Label = 'Widgets' },
                @{ Name = 'TaskbarMn'; Label = 'Chat' },
                @{ Name = 'ShowTaskViewButton'; Label = 'Task View' }
            )
            foreach ($item in $advToggles) {
                try {
                    $curVal = $null
                    $currentProp = Get-ItemProperty -Path $advPath -Name $item.Name -ErrorAction SilentlyContinue
                    if ($null -ne $currentProp) {
                        $curVal = $currentProp.($item.Name)
                    }
                    if ($null -ne $curVal -and $curVal -eq 0) {
                        continue
                    }
                    Set-ItemProperty -Path $advPath -Name $item.Name -Value 0 -Type DWord -ErrorAction Stop
                } catch {
                    [void]$blockedToggles.Add("$($item.Name) ($($item.Label))")
                }
            }
        }

        Write-Host "  [INFO] Restarting Explorer to refresh taskbar..." -ForegroundColor DarkGray
        Stop-Process -Name 'explorer' -Force -ErrorAction SilentlyContinue
        Start-Sleep -Milliseconds 1200
        if (@(Get-Process -Name 'explorer' -ErrorAction SilentlyContinue).Count -eq 0) {
            Start-Process -FilePath 'explorer.exe' | Out-Null
        }

        Write-Host "  [OK] Clean Taskbar -> unpinned taskbar apps & restarted Explorer" -ForegroundColor Green
        if ($blockedToggles.Count -gt 0) {
            $blockedList = $blockedToggles -join ', '
            Write-Host "  [INFO] Windows protected $blockedList -- toggle off manually in Settings > Personalization > Taskbar." -ForegroundColor Yellow
            [void]$summary.Add("[INFO] Cleared taskbar pins; Windows protected $blockedList -- toggle off manually in Settings > Personalization > Taskbar.")
        } else {
            [void]$summary.Add("[OK] Cleared taskbar pins and hid Widgets, Chat, and Task View.")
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
