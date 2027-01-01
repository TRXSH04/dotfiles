# Toggle Focus / Zen Mode: collapses GlazeWM gaps, pauses YASB, and mutes Windows toasts.
# Pure ASCII, no BOM. Compatible with Windows PowerShell 5.1 and PowerShell 7+.

$ErrorActionPreference = 'Stop'

$Utf8NoBom = New-Object System.Text.UTF8Encoding($false)
$UserProfile = $env:USERPROFILE.TrimEnd('\')
$StatePath = Join-Path $env:TEMP 'trxsh04-focus-mode.json'
$GlazeCfgPath = Join-Path $UserProfile '.glzr\glazewm\config.yaml'
$NotifKey = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Notifications\Settings'
$NotifName = 'NOC_GLOBAL_SETTING_TOASTS_ENABLED'

function Invoke-GlazeReloadLocal {
    $exe = Join-Path $env:ProgramFiles 'glzr.io\GlazeWM\glazewm.exe'
    if (-not (Test-Path -LiteralPath $exe)) {
        $cmd = Get-Command glazewm.exe -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($null -ne $cmd) { $exe = $cmd.Source }
    }
    if (-not [string]::IsNullOrWhiteSpace($exe) -and (Test-Path -LiteralPath $exe)) {
        $prev = $ErrorActionPreference
        $ErrorActionPreference = 'Continue'
        try { & $exe command wm-reload-config 2>$null | Out-Null } catch { } finally { $ErrorActionPreference = $prev }
    }
}

if (Test-Path -LiteralPath $StatePath) {
    # Exit Focus Mode: restore saved state
    $state = ([System.IO.File]::ReadAllText($StatePath, [System.Text.Encoding]::UTF8)) | ConvertFrom-Json

    if ((Test-Path -LiteralPath $GlazeCfgPath) -and -not [string]::IsNullOrWhiteSpace([string]$state.gapsBlock)) {
        $txt = [System.IO.File]::ReadAllText($GlazeCfgPath, [System.Text.Encoding]::UTF8)
        $restored = [regex]::Replace($txt, '(?ms)^gaps:\r?\n(?:[ \t]+[^\r\n]*\r?\n)*', ([string]$state.gapsBlock), 1)
        [System.IO.File]::WriteAllText($GlazeCfgPath, $restored, $Utf8NoBom)
        Invoke-GlazeReloadLocal
    }

    try {
        if ([bool]$state.notifExisted) {
            if (-not (Test-Path -LiteralPath $NotifKey)) { New-Item -Path $NotifKey -Force | Out-Null }
            Set-ItemProperty -Path $NotifKey -Name $NotifName -Value ([int]$state.notifValue) -Type DWord -ErrorAction Stop
        } else {
            Remove-ItemProperty -Path $NotifKey -Name $NotifName -ErrorAction SilentlyContinue
        }
    } catch { }

    if ([bool]$state.yasbWasRunning) {
        $yasbExe = if (-not [string]::IsNullOrWhiteSpace([string]$state.yasbExe) -and (Test-Path -LiteralPath ([string]$state.yasbExe))) {
            [string]$state.yasbExe
        } else {
            Join-Path $env:ProgramFiles 'YASB\yasb.exe'
        }
        if (Test-Path -LiteralPath $yasbExe) {
            Start-Process -FilePath $yasbExe | Out-Null
        }
    }

    Remove-Item -LiteralPath $StatePath -Force -ErrorAction SilentlyContinue
    Write-Host 'Focus Mode: OFF' -ForegroundColor Cyan
    exit 0
}

# Enter Focus Mode: snapshot current state
$yasbProcs = @(Get-Process -Name 'yasb' -ErrorAction SilentlyContinue)
$yasbWasRunning = ($yasbProcs.Count -gt 0)
$yasbExe = ''
if ($yasbWasRunning) {
    try { $yasbExe = [string]$yasbProcs[0].Path } catch { $yasbExe = '' }
}

$gapsBlock = ''
if (Test-Path -LiteralPath $GlazeCfgPath) {
    $txt = [System.IO.File]::ReadAllText($GlazeCfgPath, [System.Text.Encoding]::UTF8)
    $m = [regex]::Match($txt, '(?ms)^gaps:\r?\n(?:[ \t]+[^\r\n]*\r?\n)*')
    if ($m.Success) {
        $gapsBlock = $m.Value
        $zeroGaps = "gaps:`r`n  scale_with_dpi: true`r`n  inner_gap: '0px'`r`n  outer_gap:`r`n    top: '0px'`r`n    right: '0px'`r`n    bottom: '0px'`r`n    left: '0px'`r`n"
        $updated = [regex]::Replace($txt, '(?ms)^gaps:\r?\n(?:[ \t]+[^\r\n]*\r?\n)*', $zeroGaps, 1)
        [System.IO.File]::WriteAllText($GlazeCfgPath, $updated, $Utf8NoBom)
        Invoke-GlazeReloadLocal
    }
}

$notifExisted = $false
$notifVal = 1
try {
    if (Test-Path -LiteralPath $NotifKey) {
        $k = Get-Item -LiteralPath $NotifKey -ErrorAction Stop
        if ($k.GetValueNames() -contains $NotifName) {
            $notifExisted = $true
            $notifVal = [int]$k.GetValue($NotifName)
        }
    } else {
        New-Item -Path $NotifKey -Force | Out-Null
    }
    Set-ItemProperty -Path $NotifKey -Name $NotifName -Value 0 -Type DWord -ErrorAction Stop
} catch { }

if ($yasbWasRunning) {
    $yasbProcs | Stop-Process -Force -ErrorAction SilentlyContinue
}

$snap = [ordered]@{
    yasbWasRunning = $yasbWasRunning
    yasbExe        = $yasbExe
    gapsBlock      = $gapsBlock
    notifExisted   = $notifExisted
    notifValue     = $notifVal
}
[System.IO.File]::WriteAllText($StatePath, (ConvertTo-Json -InputObject $snap -Depth 4), $Utf8NoBom)
Write-Host 'Focus Mode: ON' -ForegroundColor Green
