<#
.SYNOPSIS
    Unified theme switcher and wallpaper accent sync for TRXSH04 dotfiles.
.DESCRIPTION
    Applies a palette from themes/*.json across GlazeWM borders, YASB CSS
    variables, Windows Terminal color scheme, Oh My Posh palette, and FZF
    runtime config (~/.config/dotfiles-theme.json). Also supports syncing
    GlazeWM + YASB accents directly from the current desktop wallpaper.
    Compatible with Windows PowerShell 5.1 and PowerShell 7+.
#>

[CmdletBinding()]
param(
    [string]$Name = '',
    [switch]$List,
    [switch]$FromWallpaper,
    [string]$WallpaperPath = '',
    [string]$AccentHex = ''
)

$ErrorActionPreference = 'Stop'

$RepoRoot = Split-Path -Path $PSScriptRoot -Parent
$ThemesDir = Join-Path $RepoRoot 'themes'
$Utf8NoBom = New-Object System.Text.UTF8Encoding($false)
$UserProfile = $env:USERPROFILE.TrimEnd('\')
$LocalAppData = $env:LOCALAPPDATA.TrimEnd('\')

$commonLib = Join-Path $RepoRoot 'scripts\lib\common.ps1'
if (Test-Path -LiteralPath $commonLib) {
    . $commonLib
}

if ($List) {
    if (-not (Test-Path -LiteralPath $ThemesDir)) {
        Write-Host "No themes directory found at $ThemesDir." -ForegroundColor Yellow
        exit 0
    }
    $files = @(Get-ChildItem -LiteralPath $ThemesDir -File -Filter '*.json' | Sort-Object Name)
    Write-Host "Available themes:" -ForegroundColor Cyan
    foreach ($f in $files) {
        $obj = (Read-Utf8Text -Path $f.FullName) | ConvertFrom-Json
        Write-Host ("  {0,-20} {1}  (border {2}, accent {3})" -f $obj.name, $obj.displayName, $obj.borderFocused, $obj.yasbAccent) -ForegroundColor White
    }
    exit 0
}

function Invoke-GlazeReload {
    $glazeExe = Join-Path $env:ProgramFiles 'glzr.io\GlazeWM\glazewm.exe'
    if (-not (Test-Path -LiteralPath $glazeExe)) {
        $cmd = Get-Command glazewm.exe -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($null -ne $cmd) { $glazeExe = $cmd.Source }
    }
    $curSid = [System.Diagnostics.Process]::GetCurrentProcess().SessionId
    $running = @(Get-Process -Name 'glazewm' -ErrorAction SilentlyContinue | Where-Object { $_.SessionId -eq $curSid })
    if ($running.Count -gt 0 -and -not [string]::IsNullOrWhiteSpace($glazeExe) -and (Test-Path -LiteralPath $glazeExe)) {
        $prev = $ErrorActionPreference
        $ErrorActionPreference = 'Continue'
        try { & $glazeExe command wm-reload-config 2>$null | Out-Null } catch { } finally { $ErrorActionPreference = $prev }
    }
}

function Set-GlazeBorders {
    param([string]$FocusedHex, [string]$OtherHex = '')
    $glazeCfg = Join-Path $UserProfile '.glzr\glazewm\config.yaml'
    if (-not (Test-Path -LiteralPath $glazeCfg)) { return $false }
    $txt = Read-Utf8Text -Path $glazeCfg
    $orig = $txt
    $txt = [regex]::Replace(
        $txt,
        '(?s)(focused_window:.*?border:\s*\r?\n(?:\s*enabled:[^\r\n]*\r?\n)?\s*color:\s*[''"]?)#[0-9a-fA-F]{3,8}([''"]?)',
        ('${1}' + $FocusedHex + '${2}'),
        1
    )
    if (-not [string]::IsNullOrWhiteSpace($OtherHex)) {
        $txt = [regex]::Replace(
            $txt,
            '(?s)(other_windows:.*?border:\s*\r?\n(?:\s*enabled:[^\r\n]*\r?\n)?\s*color:\s*[''"]?)#[0-9a-fA-F]{3,8}([''"]?)',
            ('${1}' + $OtherHex + '${2}'),
            1
        )
    }
    if ($txt -ne $orig) {
        Write-Utf8NoBom -Path $glazeCfg -Content $txt
        Invoke-GlazeReload
        return $true
    }
    return $false
}

function Set-YasbAccentVars {
    param([string]$Accent, [string]$Hover, [string]$Fg)
    $cssPath = Join-Path $UserProfile '.config\yasb\styles.css'
    if (-not (Test-Path -LiteralPath $cssPath)) { return $false }
    $txt = Read-Utf8Text -Path $cssPath
    $orig = $txt
    $txt = [regex]::Replace($txt, '(--yasb-accent\s*:\s*)#[0-9a-fA-F]{3,8}', ('${1}' + $Accent), 1)
    if (-not [string]::IsNullOrWhiteSpace($Hover)) {
        $txt = [regex]::Replace($txt, '(--yasb-accent-hover\s*:\s*)#[0-9a-fA-F]{3,8}', ('${1}' + $Hover), 1)
    }
    if (-not [string]::IsNullOrWhiteSpace($Fg)) {
        $txt = [regex]::Replace($txt, '(--yasb-accent-fg\s*:\s*)#[0-9a-fA-F]{3,8}', ('${1}' + $Fg), 1)
    }
    if ($txt -ne $orig) {
        Write-Utf8NoBom -Path $cssPath -Content $txt
        return $true
    }
    return $false
}

if (-not [string]::IsNullOrWhiteSpace($AccentHex)) {
    $hex = $AccentHex.Trim()
    if ($hex -notmatch '^#[0-9a-fA-F]{6}$') {
        throw "AccentHex must be a 6-digit hex color like #4cc2ff."
    }
    [void](Set-GlazeBorders -FocusedHex $hex)
    [void](Set-YasbAccentVars -Accent $hex -Hover $hex -Fg '#000000')
    Write-Host "Applied custom accent $hex to GlazeWM and YASB." -ForegroundColor Green
    exit 0
}

if ($FromWallpaper) {
    $pyExe = Find-PythonExe
    $wallScript = Join-Path $UserProfile '.config\yasb\scripts\wall_accent.py'
    if (-not (Test-Path -LiteralPath $wallScript)) {
        $wallScript = Join-Path $RepoRoot 'yasb\scripts\wall_accent.py'
    }
    if ($null -ne $pyExe -and (Test-Path -LiteralPath $wallScript) -and (Test-PyQt6Installed)) {
        $pyArgs = @($wallScript, '--once')
        if (-not [string]::IsNullOrWhiteSpace($WallpaperPath)) {
            $pyArgs += $WallpaperPath
        }
        & $pyExe @pyArgs
        if ($LASTEXITCODE -ne 0) {
            throw "wall_accent.py exited with code $LASTEXITCODE"
        }
        exit 0
    }

    # Pure PowerShell System.Drawing fallback when Python/PyQt6 is unavailable
    $wp = $WallpaperPath
    if ([string]::IsNullOrWhiteSpace($wp)) {
        $wp = [string](Get-ItemProperty -Path 'HKCU:\Control Panel\Desktop' -Name 'WallPaper' -ErrorAction SilentlyContinue).WallPaper
    }
    if ([string]::IsNullOrWhiteSpace($wp) -or -not (Test-Path -LiteralPath $wp)) {
        throw "Current wallpaper file not found."
    }
    Add-Type -AssemblyName System.Drawing
    $bmp = New-Object System.Drawing.Bitmap($wp)
    try {
        $sumR = 0L; $sumG = 0L; $sumB = 0L; $cnt = 0L
        $stepX = [Math]::Max(1, [int]($bmp.Width / 24))
        $stepY = [Math]::Max(1, [int]($bmp.Height / 24))
        for ($y = 0; $y -lt $bmp.Height; $y += $stepY) {
            for ($x = 0; $x -lt $bmp.Width; $x += $stepX) {
                $px = $bmp.GetPixel($x, $y)
                if ($px.GetSaturation() -ge 0.2 -and $px.GetBrightness() -ge 0.15 -and $px.GetBrightness() -le 0.9) {
                    $sumR += $px.R; $sumG += $px.G; $sumB += $px.B; $cnt++
                }
            }
        }
        $accent = if ($cnt -gt 0) {
            '#{0:x2}{1:x2}{2:x2}' -f [int]($sumR / $cnt), [int]($sumG / $cnt), [int]($sumB / $cnt)
        } else {
            '#4cc2ff'
        }
    } finally {
        $bmp.Dispose()
    }
    [void](Set-GlazeBorders -FocusedHex $accent)
    [void](Set-YasbAccentVars -Accent $accent -Hover $accent -Fg '#000000')
    Write-Host "Applied wallpaper accent $accent (System.Drawing fallback) from $wp" -ForegroundColor Green
    exit 0
}

if ([string]::IsNullOrWhiteSpace($Name)) {
    throw "Specify -Name <theme>, -FromWallpaper, or -List."
}

$themeFile = Join-Path $ThemesDir ($Name.ToLowerInvariant() + '.json')
if (-not (Test-Path -LiteralPath $themeFile)) {
    $avail = @(Get-ChildItem -LiteralPath $ThemesDir -File -Filter '*.json' | ForEach-Object { $_.BaseName }) -join ', '
    throw "Theme '$Name' not found. Available: $avail"
}

$theme = (Read-Utf8Text -Path $themeFile) | ConvertFrom-Json

# 1. GlazeWM borders
[void](Set-GlazeBorders -FocusedHex ([string]$theme.borderFocused) -OtherHex ([string]$theme.borderOther))

# 2. YASB CSS accent vars
[void](Set-YasbAccentVars -Accent ([string]$theme.yasbAccent) -Hover ([string]$theme.yasbAccentHover) -Fg ([string]$theme.yasbAccentFg))

# 3. Windows Terminal scheme + default colorScheme
$wtSettingsPath = Join-Path $LocalAppData 'Packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe\LocalState\settings.json'
if (Test-Path -LiteralPath $wtSettingsPath) {
    $wtObj = (Read-Utf8Text -Path $wtSettingsPath) | ConvertFrom-Json
    $schemeList = New-Object System.Collections.Generic.List[object]
    $replaced = $false
    if ($null -ne $wtObj.schemes) {
        foreach ($s in @($wtObj.schemes)) {
            if ([string]$s.name -eq [string]$theme.wtSchemeName) {
                [void]$schemeList.Add($theme.terminal)
                $replaced = $true
            } else {
                [void]$schemeList.Add($s)
            }
        }
    }
    if (-not $replaced) {
        [void]$schemeList.Add($theme.terminal)
    }
    $wtObj.schemes = @($schemeList.ToArray())
    if ($null -ne $wtObj.profiles -and $null -ne $wtObj.profiles.defaults) {
        if ($wtObj.profiles.defaults.PSObject.Properties['colorScheme']) {
            $wtObj.profiles.defaults.colorScheme = [string]$theme.wtSchemeName
        } else {
            $wtObj.profiles.defaults | Add-Member -MemberType NoteProperty -Name 'colorScheme' -Value ([string]$theme.wtSchemeName)
        }
    }
    Write-Utf8NoBom -Path $wtSettingsPath -Content ($wtObj | ConvertTo-Json -Depth 20)
}

# 4. Oh My Posh palette + cached ~/.omp.ps1
$ompThemePath = Join-Path $UserProfile 'tokyonight_storm.omp.json'
if (Test-Path -LiteralPath $ompThemePath) {
    $ompObj = (Read-Utf8Text -Path $ompThemePath) | ConvertFrom-Json
    if ($null -ne $ompObj.palette -and $null -ne $theme.omp) {
        foreach ($prop in $theme.omp.PSObject.Properties) {
            if ($ompObj.palette.PSObject.Properties[$prop.Name]) {
                $ompObj.palette.$($prop.Name) = [string]$prop.Value
            } else {
                $ompObj.palette | Add-Member -MemberType NoteProperty -Name $prop.Name -Value ([string]$prop.Value)
            }
        }
        Write-Utf8NoBom -Path $ompThemePath -Content ($ompObj | ConvertTo-Json -Depth 20)
    }
    $ompExe = Find-OhMyPoshExe
    if ($null -ne $ompExe) {
        $ompInitDst = Join-Path $UserProfile '.omp.ps1'
        $prev = $ErrorActionPreference
        $ErrorActionPreference = 'Continue'
        try {
            $lines = @(& $ompExe init pwsh --config $ompThemePath --print 2>$null)
            if ($LASTEXITCODE -eq 0 -and $lines.Count -gt 0) {
                Write-Utf8NoBom -Path $ompInitDst -Content ($lines -join "`r`n")
            }
        } finally {
            $ErrorActionPreference = $prev
        }
    }
}

# 5. Active theme state file for PowerShell FZF colors
$statePath = Join-Path $UserProfile '.config\dotfiles-theme.json'
$stateObj = [ordered]@{
    name        = [string]$theme.name
    displayName = [string]$theme.displayName
    accent      = [string]$theme.yasbAccent
    fzf         = $theme.fzf
}
Write-Utf8NoBom -Path $statePath -Content (ConvertTo-Json -InputObject $stateObj -Depth 6)

Write-Host "Switched theme to $($theme.displayName) ($($theme.name))." -ForegroundColor Green
