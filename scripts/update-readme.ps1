<#
.SYNOPSIS
    Generates wallpaper contact sheet and syncs README.md auto-managed sections.
.DESCRIPTION
    Creates assets/wallpapers-preview.jpg (6-column thumbnail grid) and updates
    AUTO:KEYBINDS and AUTO:WINDHAWK blocks inside README.md directly from the
    repository configs. Use -Check in CI to verify README.md is up to date.
    Pure ASCII, no BOM. Compatible with Windows PowerShell 5.1 and PowerShell 7+.
#>

[CmdletBinding()]
param(
    [switch]$Check,
    [switch]$SkipContactSheet
)

$ErrorActionPreference = 'Stop'

$RepoRoot = Split-Path -Path $PSScriptRoot -Parent
$Utf8NoBom = New-Object System.Text.UTF8Encoding($false)
$ReadmePath = Join-Path $RepoRoot 'README.md'

function Read-Utf8Local {
    param([string]$Path)
    return [System.IO.File]::ReadAllText($Path, [System.Text.Encoding]::UTF8)
}

function Write-WallpaperContactSheet {
    $wpDir = Join-Path $RepoRoot 'wallpapers'
    $outPath = Join-Path $RepoRoot 'assets\wallpapers-preview.jpg'
    if (-not (Test-Path -LiteralPath $wpDir)) { return }

    $files = @(Get-ChildItem -LiteralPath $wpDir -File | Where-Object { $_.Extension -match '^\.(jpg|jpeg|png)$' } | Sort-Object Name)
    if ($files.Count -eq 0) { return }

    Add-Type -AssemblyName System.Drawing
    $cols = 6
    $rows = [int][Math]::Ceiling($files.Count / [double]$cols)
    $cellW = 240
    $cellH = 135
    $pad = 8
    $canvasW = ($cols * $cellW) + (($cols + 1) * $pad)
    $canvasH = ($rows * $cellH) + (($rows + 1) * $pad)

    $bmp = New-Object System.Drawing.Bitmap($canvasW, $canvasH, [System.Drawing.Imaging.PixelFormat]::Format24bppRgb)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $encParams = New-Object System.Drawing.Imaging.EncoderParameters(1)
    try {
        $g.Clear([System.Drawing.Color]::FromArgb(20, 22, 31))
        $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
        $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::HighQuality

        for ($i = 0; $i -lt $files.Count; $i++) {
            $col = $i % $cols
            $row = [int][Math]::Floor($i / [double]$cols)
            $dx = $pad + ($col * ($cellW + $pad))
            $dy = $pad + ($row * ($cellH + $pad))
            try {
                $img = [System.Drawing.Image]::FromFile($files[$i].FullName)
                try {
                    # Center-crop aspect fill into cellW x cellH
                    $srcAspect = $img.Width / [double]$img.Height
                    $dstAspect = $cellW / [double]$cellH
                    if ($srcAspect -gt $dstAspect) {
                        $cropH = $img.Height
                        $cropW = [int][Math]::Round($cropH * $dstAspect)
                        $cropX = [int][Math]::Round(($img.Width - $cropW) / 2.0)
                        $cropY = 0
                    } else {
                        $cropW = $img.Width
                        $cropH = [int][Math]::Round($cropW / $dstAspect)
                        $cropX = 0
                        $cropY = [int][Math]::Round(($img.Height - $cropH) / 2.0)
                    }
                    $dstRect = New-Object System.Drawing.Rectangle($dx, $dy, $cellW, $cellH)
                    $srcRect = New-Object System.Drawing.Rectangle($cropX, $cropY, $cropW, $cropH)
                    $g.DrawImage($img, $dstRect, $srcRect, [System.Drawing.GraphicsUnit]::Pixel)
                } finally {
                    $img.Dispose()
                }
            } catch { }
        }

        $jpegCodec = [System.Drawing.Imaging.ImageCodecInfo]::GetImageEncoders() | Where-Object { $_.MimeType -eq 'image/jpeg' } | Select-Object -First 1
        $encParams.Param[0] = New-Object System.Drawing.Imaging.EncoderParameter([System.Drawing.Imaging.Encoder]::Quality, [long]82)
        $assetsDir = Split-Path -Path $outPath -Parent
        if (-not (Test-Path -LiteralPath $assetsDir)) { New-Item -ItemType Directory -Path $assetsDir -Force | Out-Null }
        $bmp.Save($outPath, $jpegCodec, $encParams)
        $kb = [Math]::Round((Get-Item -LiteralPath $outPath).Length / 1KB, 1)
        Write-Host "OK Contact sheet: assets/wallpapers-preview.jpg ($($files.Count) wallpapers, $kb KB)" -ForegroundColor Green
    } finally {
        $encParams.Dispose()
        $g.Dispose()
        $bmp.Dispose()
    }
}

function Format-KeyLabel {
    param([string]$Raw)
    $parts = @($Raw -split '\+' | ForEach-Object {
        $t = $_.Trim().ToLowerInvariant()
        switch ($t) {
            'alt'   { 'Alt' }
            'ctrl'  { 'Ctrl' }
            'shift' { 'Shift' }
            'win'   { 'Win' }
            'space' { 'Space' }
            'left'  { 'Left' }
            'right' { 'Right' }
            'up'    { 'Up' }
            'down'  { 'Down' }
            'oem_2' { '/' }
            'f1'    { 'F1' }
            default { $t.ToUpperInvariant() }
        }
    })
    return ($parts -join ' + ')
}

function Build-KeybindsMarkdown {
    $glazeTxt = Read-Utf8Local -Path (Join-Path $RepoRoot 'glazewm\config.yaml')
    $yasbTxt = Read-Utf8Local -Path (Join-Path $RepoRoot 'yasb\config.yaml')
    $flowObj = (Read-Utf8Local -Path (Join-Path $RepoRoot 'flow-launcher\Settings\Settings.json')) | ConvertFrom-Json

    $rows = New-Object System.Collections.Generic.List[string]
    [void]$rows.Add('| Shortcut | Action | Source |')
    [void]$rows.Add('| --- | --- | --- |')

    $wantGlaze = @(
        @{ Bind = 'alt+x'; Desc = 'Launch Windows Terminal (`wtd` / `wt`)' },
        @{ Bind = 'alt+b'; Desc = 'Launch Zen Browser' },
        @{ Bind = 'alt+g'; Desc = 'Toggle Antigravity usage popup' },
        @{ Bind = 'alt+f1'; Desc = 'Toggle live searchable Keybinds HUD (`Alt + /`)' },
        @{ Bind = 'alt+z'; Desc = 'Toggle Focus / Zen Mode (zero gaps, hide YASB, mute toasts)' },
        @{ Bind = 'alt+h'; Desc = 'Focus window (`H / J / K / L` or Arrows)' },
        @{ Bind = 'alt+shift+h'; Desc = 'Move window (`H / J / K / L` or Arrows)' },
        @{ Bind = 'alt+1'; Desc = 'Switch workspace (`1-9`)' },
        @{ Bind = 'alt+shift+1'; Desc = 'Move window to workspace (`1-9`)' },
        @{ Bind = 'alt+a'; Desc = 'Previous / next / recent workspace (`A / S / D`)' },
        @{ Bind = 'alt+r'; Desc = 'Enter resize mode (`H/J/K/L`, `Esc` to exit)' },
        @{ Bind = 'alt+shift+space'; Desc = 'Float centered / tile (`Alt + T`) / fullscreen (`Alt + F`)' },
        @{ Bind = 'alt+shift+c'; Desc = 'Close focused window' },
        @{ Bind = 'alt+shift+r'; Desc = 'Reload GlazeWM config' },
        @{ Bind = 'alt+shift+p'; Desc = 'Pause / resume GlazeWM' }
    )
    foreach ($w in $wantGlaze) {
        if ($glazeTxt -match [regex]::Escape("'$($w.Bind)'")) {
            [void]$rows.Add("| ``$(Format-KeyLabel $w.Bind)`` | $($w.Desc) | GlazeWM |")
        }
    }

    if ($yasbTxt -match 'keys:\s*"alt\+e"') {
        [void]$rows.Add('| `Alt + E` | Toggle YASB wallpaper gallery | YASB |')
    }

    if (-not [string]::IsNullOrWhiteSpace([string]$flowObj.Hotkey)) {
        [void]$rows.Add("| ``$($flowObj.Hotkey)`` | Open Flow Launcher | Flow Launcher |")
    }
    if (-not [string]::IsNullOrWhiteSpace([string]$flowObj.DialogJumpHotkey)) {
        [void]$rows.Add("| ``$($flowObj.DialogJumpHotkey)`` | Flow Launcher Dialog Jump | Flow Launcher |")
    }

    [void]$rows.Add('| `Ctrl + R` | Fuzzy search PowerShell history (`PSFzf`) | PowerShell |')
    return ($rows.ToArray() -join "`n")
}

function Build-WindhawkMarkdown {
    $mods = (Read-Utf8Local -Path (Join-Path $RepoRoot 'windhawk\mods.json')) | ConvertFrom-Json
    $lines = New-Object System.Collections.Generic.List[string]
    [void]$lines.Add("Total active mods exported in ``windhawk/mods.json``: **$($mods.Count)**")
    [void]$lines.Add('')
    foreach ($m in ($mods | Sort-Object id)) {
        [void]$lines.Add("- ``$($m.id)`` (v$($m.version))")
    }
    return ($lines.ToArray() -join "`n")
}

function Replace-AutoBlock {
    param(
        [string]$Content,
        [string]$Name,
        [string]$Body
    )
    $startTag = "<!-- AUTO:${Name}:START -->"
    $endTag = "<!-- AUTO:${Name}:END -->"
    $pattern = '(?s)' + [regex]::Escape($startTag) + '.*?' + [regex]::Escape($endTag)
    if ($Content -notmatch $pattern) {
        throw "Missing marker block $startTag ... $endTag in README.md"
    }
    $replacement = "$startTag`n$Body`n$endTag"
    return [regex]::Replace($Content, $pattern, $replacement.Replace('$', '$$'), 1)
}

if (-not $Check -and -not $SkipContactSheet) {
    Write-WallpaperContactSheet
}

$originalReadme = Read-Utf8Local -Path $ReadmePath
$eol = if ($originalReadme.Contains("`r`n")) { "`r`n" } else { "`n" }
$normReadme = $originalReadme -replace "`r`n", "`n"
$updatedReadme = Replace-AutoBlock -Content $normReadme -Name 'KEYBINDS' -Body (Build-KeybindsMarkdown)
$updatedReadme = Replace-AutoBlock -Content $updatedReadme -Name 'WINDHAWK' -Body (Build-WindhawkMarkdown)

if ($Check) {
    if ($updatedReadme.TrimEnd("`n") -ne $normReadme.TrimEnd("`n")) {
        throw 'README.md auto-generated sections are out of date. Run: .\scripts\update-readme.ps1'
    }
    Write-Host 'OK README sync: AUTO:KEYBINDS and AUTO:WINDHAWK are up to date.' -ForegroundColor Green
    exit 0
}

$finalReadme = if ($eol -eq "`r`n") { $updatedReadme -replace "`n", "`r`n" } else { $updatedReadme }
[System.IO.File]::WriteAllText($ReadmePath, $finalReadme, $Utf8NoBom)
Write-Host 'OK README updated: AUTO:KEYBINDS and AUTO:WINDHAWK synced.' -ForegroundColor Green
