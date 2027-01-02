# Live config drift detector (dot-diff) for TRXSH04 dotfiles (pure ASCII, no BOM).
# Compatible with Windows PowerShell 5.1 and PowerShell 7+.

function Send-DriftToast {
    param(
        [Parameter(Mandatory = $true)][string]$Title,
        [Parameter(Mandatory = $true)][string]$Body
    )
    try {
        $safeTitle = [System.Security.SecurityElement]::Escape($Title)
        $safeBody = [System.Security.SecurityElement]::Escape($Body)
        $aumid = '{1AC14E77-02E7-4E5D-B744-2EB1AE5198B7}\WindowsPowerShell\v1.0\powershell.exe'
        [void][Windows.UI.Notifications.ToastNotificationManager, Windows.UI.Notifications, ContentType = WindowsRuntime]
        [void][Windows.Data.Xml.Dom.XmlDocument, Windows.Data.Xml.Dom.XmlDocument, ContentType = WindowsRuntime]
        $xml = New-Object Windows.Data.Xml.Dom.XmlDocument
        $xml.LoadXml("<toast><visual><binding template=`"ToastGeneric`"><text>$safeTitle</text><text>$safeBody</text></binding></visual></toast>")
        $toast = [Windows.UI.Notifications.ToastNotification]::new($xml)
        [Windows.UI.Notifications.ToastNotificationManager]::CreateToastNotifier($aumid).Show($toast)
    } catch { }
}

function Normalize-DiffText {
    param([string]$Text)
    if ($null -eq $Text) { return '' }
    return (($Text -replace "`r`n", "`n") -replace "`r", "`n").TrimEnd("`n")
}

function Get-LineDeltaSummary {
    param(
        [string]$Expected,
        [string]$Actual
    )
    $expLines = if ($Expected.Length -gt 0) { $Expected -split "`n" } else { @() }
    $actLines = if ($Actual.Length -gt 0) { $Actual -split "`n" } else { @() }
    $diffs = Compare-Object -ReferenceObject $expLines -DifferenceObject $actLines
    $added = @($diffs | Where-Object { $_.SideIndicator -eq '=>' }).Count
    $removed = @($diffs | Where-Object { $_.SideIndicator -eq '<=' }).Count
    return "+$added / -$removed line(s)"
}

function Invoke-DotfilesDiff {
    param(
        [Parameter(Mandatory = $true)][string]$RepoRoot,
        [switch]$Toast,
        [switch]$ShowLines
    )
    $pythonwPath = Detect-PythonwPath
    $pwshPath = Find-PwshExe
    if ($null -eq $pwshPath) { $pwshPath = '' }
    $btopDir = Find-BtopConfigDir
    $zenProf = Find-ZenProfileDir

    $pairs = New-Object System.Collections.Generic.List[object]

    $addPair = {
        param([string]$Name, [string]$SrcRel, [string]$DstPath, [string]$Mode = 'template')
        $srcFull = Join-Path $RepoRoot $SrcRel
        if (-not (Test-Path -LiteralPath $srcFull)) { return }
        [void]$pairs.Add([PSCustomObject]@{
            Name    = $Name
            SrcPath = $srcFull
            DstPath = $DstPath
            Mode    = $Mode
        })
    }

    & $addPair 'glazewm/config.yaml' 'glazewm\config.yaml' (Join-Path $UserProfile '.glzr\glazewm\config.yaml') 'template'
    & $addPair 'yasb/config.yaml' 'yasb\config.yaml' (Join-Path $UserProfile '.config\yasb\config.yaml') 'template'
    & $addPair 'yasb/styles.css' 'yasb\styles.css' (Join-Path $UserProfile '.config\yasb\styles.css') 'template'
    & $addPair 'yasb/agy_usage.py' 'yasb\scripts\agy_usage.py' (Join-Path $UserProfile '.config\yasb\scripts\agy_usage.py') 'raw'
    & $addPair 'yasb/agy_popup.py' 'yasb\scripts\agy_popup.py' (Join-Path $UserProfile '.config\yasb\scripts\agy_popup.py') 'raw'
    & $addPair 'yasb/agy_toggle.py' 'yasb\scripts\agy_toggle.py' (Join-Path $UserProfile '.config\yasb\scripts\agy_toggle.py') 'raw'
    & $addPair 'yasb/keybinds_hud.py' 'yasb\scripts\keybinds_hud.py' (Join-Path $UserProfile '.config\yasb\scripts\keybinds_hud.py') 'raw'
    & $addPair 'yasb/keybinds_toggle.py' 'yasb\scripts\keybinds_toggle.py' (Join-Path $UserProfile '.config\yasb\scripts\keybinds_toggle.py') 'raw'
    & $addPair 'yasb/wall_accent.py' 'yasb\scripts\wall_accent.py' (Join-Path $UserProfile '.config\yasb\scripts\wall_accent.py') 'raw'
    & $addPair 'yasb/focus_mode.ps1' 'yasb\scripts\focus_mode.ps1' (Join-Path $UserProfile '.config\yasb\scripts\focus_mode.ps1') 'raw'
    & $addPair 'flow/Settings.json' 'flow-launcher\Settings\Settings.json' (Join-Path $AppData 'FlowLauncher\Settings\Settings.json') 'template'
    & $addPair 'flow/tb.xaml' 'flow-launcher\Themes\tb.xaml' (Join-Path $AppData 'FlowLauncher\Themes\tb.xaml') 'raw'
    & $addPair 'everything.ini' 'everything\Everything.ini' (Join-Path $AppData 'Everything\Everything.ini') 'skip_if_diff_keys'
    & $addPair 'ps/profile.ps1' 'powershell\Microsoft.PowerShell_profile.ps1' (Join-Path $UserProfile 'Documents\PowerShell\Microsoft.PowerShell_profile.ps1') 'raw'
    & $addPair 'ps/omp.json' 'powershell\tokyonight_storm.omp.json' (Join-Path $UserProfile 'tokyonight_storm.omp.json') 'raw'
    & $addPair 'wt/settings.json' 'windows-terminal\settings.json' (Join-Path $LocalAppData 'Packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe\LocalState\settings.json') 'template'
    & $addPair 'fastfetch/config' 'fastfetch\config.jsonc' (Join-Path $UserProfile '.config\fastfetch\config.jsonc') 'raw'
    if ($null -ne $btopDir) {
        & $addPair 'btop/btop.conf' 'btop\btop.conf' (Join-Path $btopDir 'btop.conf') 'raw'
    }
    & $addPair 'spicetify/Hazy.css' 'spicetify\Themes\Hazy\user.css' (Join-Path $AppData 'spicetify\Themes\Hazy\user.css') 'raw'
    if ($null -ne $zenProf) {
        & $addPair 'zen/user.js' 'zen\user.js' (Join-Path $zenProf 'user.js') 'zen_userjs'
        & $addPair 'zen/customKeys.json' 'zen\customKeys.json' (Join-Path $zenProf 'customKeys.json') 'raw'
    }
    $agyPlugins = @(Get-AntigravityThemePluginDirs -RootDir (Join-Path $RepoRoot 'antigravity\plugins'))
    foreach ($pDir in $agyPlugins) {
        $pDst = Join-Path $UserProfile ('.gemini\config\plugins\' + $pDir.Name)
        $pManifest = Join-Path $pDir.FullName 'plugin.json'
        if (Test-Path -LiteralPath $pManifest) {
            & $addPair ('agy/' + $pDir.Name + '/plugin.json') ('antigravity\plugins\' + $pDir.Name + '\plugin.json') (Join-Path $pDst 'plugin.json') 'raw'
        }
        $pThemes = Join-Path $pDir.FullName 'themes'
        if (Test-Path -LiteralPath $pThemes) {
            foreach ($tf in @(Get-ChildItem -LiteralPath $pThemes -File -Filter '*.json' -ErrorAction SilentlyContinue | Sort-Object Name)) {
                & $addPair ('agy/' + $pDir.Name + '/themes/' + $tf.Name) ('antigravity\plugins\' + $pDir.Name + '\themes\' + $tf.Name) (Join-Path $pDst ('themes\' + $tf.Name)) 'raw'
            }
        }
        $pAssets = Join-Path $pDir.FullName 'assets'
        if (Test-Path -LiteralPath $pAssets) {
            $assetPrefix = $pAssets.TrimEnd('\') + '\'
            foreach ($af in @(Get-ChildItem -LiteralPath $pAssets -Recurse -File -ErrorAction SilentlyContinue | Sort-Object FullName)) {
                $relAsset = $af.FullName.Substring($assetPrefix.Length)
                $relSlash = $relAsset.Replace('\', '/')
                $mode = if ($af.Extension.ToLowerInvariant() -eq '.svg') { 'raw' } else { 'binary_hash' }
                & $addPair ('agy/' + $pDir.Name + '/assets/' + $relSlash) ('antigravity\plugins\' + $pDir.Name + '\assets\' + $relAsset) (Join-Path $pDst ('assets\' + $relAsset)) $mode
            }
        }
    }

    $synced = 0
    $drifted = 0
    $missing = 0
    $driftedNames = New-Object System.Collections.Generic.List[string]

    Write-Host ""
    Write-Host "============================================================================" -ForegroundColor DarkCyan
    Write-Host "  TRXSH04 DOTFILES DRIFT CHECK (dot-diff)" -ForegroundColor Cyan
    Write-Host "============================================================================" -ForegroundColor DarkCyan
    Write-Host ""

    foreach ($item in $pairs) {
        if (-not (Test-Path -LiteralPath $item.DstPath)) {
            $missing++
            Write-Host ("  [MISS]  {0,-44} not deployed" -f $item.Name) -ForegroundColor DarkGray
            continue
        }

        if ($item.Mode -eq 'skip_if_diff_keys') {
            $synced++
            Write-Host ("  [SYNC]  {0,-44} present (runtime keys ignored)" -f $item.Name) -ForegroundColor DarkGreen
            continue
        }

        if ($item.Mode -eq 'binary_hash') {
            $srcHash = (Get-FileHash -LiteralPath $item.SrcPath -Algorithm SHA256).Hash
            $dstHash = (Get-FileHash -LiteralPath $item.DstPath -Algorithm SHA256).Hash
            if ($srcHash -eq $dstHash) {
                $synced++
                Write-Host ("  [SYNC]  {0,-44} in sync" -f $item.Name) -ForegroundColor Green
            } else {
                $drifted++
                [void]$driftedNames.Add($item.Name)
                Write-Host ("  [DRIFT] {0,-44} binary changed" -f $item.Name) -ForegroundColor Yellow
            }
            continue
        }

        $expected = Read-Utf8Text -Path $item.SrcPath
        $actual = Read-Utf8Text -Path $item.DstPath
        if ($item.Mode -eq 'template') {
            $expected = Expand-Placeholders -Content $expected -PythonwPath $pythonwPath -PwshPath $pwshPath
        } elseif ($item.Mode -eq 'zen_userjs') {
            $actual = [regex]::Replace($actual, '(?m)^// --- Base user\.js ---\r?\n?', '')
            $actual = [regex]::Replace($actual, '(?m)^// --- Zen UI & Mod Preferences ---[\s\S]*$', '')
        }

        $expNorm = Normalize-DiffText -Text $expected
        $actNorm = Normalize-DiffText -Text $actual
        if ($expNorm -eq $actNorm) {
            $synced++
            Write-Host ("  [SYNC]  {0,-44} in sync" -f $item.Name) -ForegroundColor Green
        } else {
            $drifted++
            [void]$driftedNames.Add($item.Name)
            $delta = Get-LineDeltaSummary -Expected $expNorm -Actual $actNorm
            Write-Host ("  [DRIFT] {0,-44} {1}" -f $item.Name, $delta) -ForegroundColor Yellow
            if ($ShowLines) {
                $dLines = @(Compare-Object -ReferenceObject ($expNorm -split "`n") -DifferenceObject ($actNorm -split "`n") | Select-Object -First 8)
                foreach ($dl in $dLines) {
                    $sym = if ($dl.SideIndicator -eq '=>') { '+' } else { '-' }
                    $col = if ($dl.SideIndicator -eq '=>') { 'Cyan' } else { 'DarkYellow' }
                    Write-Host ("          {0} {1}" -f $sym, $dl.InputObject) -ForegroundColor $col
                }
            }
        }
    }

    Write-Host ""
    Write-Host "----------------------------------------------------------------------------" -ForegroundColor DarkGray
    Write-Host ("  In sync: {0}  |  Drifted: {1}  |  Missing: {2}" -f $synced, $drifted, $missing) -ForegroundColor Cyan
    Write-Host "----------------------------------------------------------------------------" -ForegroundColor DarkGray
    Write-Host ""

    if ($Toast -and $drifted -gt 0) {
        $listTxt = ($driftedNames.ToArray() | Select-Object -First 4) -join ', '
        if ($drifted -gt 4) { $listTxt += ", +$($drifted - 4) more" }
        Send-DriftToast -Title "Dotfiles drift detected ($drifted file(s))" -Body "$listTxt. Run 'sync-dots' or 'dot-diff'."
    }

    return [PSCustomObject]@{
        Synced       = $synced
        Drifted      = $drifted
        Missing      = $missing
        DriftedNames = $driftedNames.ToArray()
    }
}
