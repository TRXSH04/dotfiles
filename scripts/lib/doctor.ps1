# Health-check doctor for TRXSH04 dotfiles (pure ASCII, no BOM).
# Compatible with Windows PowerShell 5.1 and PowerShell 7+.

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
    param([string]$RepoRootDir = '')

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
    $hasPyQt6 = Test-PyQt6Installed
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
        $flAuto = Test-RunStartupRegistered -Name 'Flow.Launcher' -AltNames @('Flow Launcher')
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
    $modsSearchRoot = if (-not [string]::IsNullOrWhiteSpace($RepoRootDir)) { $RepoRootDir } else { $script:RepoRoot }
    if (-not [string]::IsNullOrWhiteSpace($modsSearchRoot)) {
        $modsJsonDocPath = Join-Path $modsSearchRoot 'windhawk\mods.json'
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
    $hasZoxide = $null -ne (Get-Command zoxide.exe -ErrorAction SilentlyContinue)
    $hasFd = $null -ne (Get-Command fd.exe -ErrorAction SilentlyContinue)
    $hasBat = $null -ne (Get-Command bat.exe -ErrorAction SilentlyContinue)
    $ps7PsFzfDir = Join-Path $UserProfile 'Documents\PowerShell\Modules\PSFzf'
    $hasPsFzf = (Test-Path -LiteralPath $ps7PsFzfDir) -or ($null -ne (Get-Module -ListAvailable -Name PSFzf -ErrorAction SilentlyContinue | Select-Object -First 1))
    if ($hasEza -and $hasFzf -and $hasZoxide -and $hasFd -and $hasBat -and $hasPsFzf) {
        & $record 'OK' 'CLI Helpers' 'eza, fzf, zoxide, fd, bat, PSFzf ready' ''
    } else {
        $missCli = @()
        if (-not $hasEza) { $missCli += 'eza' }
        if (-not $hasFzf) { $missCli += 'fzf' }
        if (-not $hasZoxide) { $missCli += 'zoxide' }
        if (-not $hasFd) { $missCli += 'fd' }
        if (-not $hasBat) { $missCli += 'bat' }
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
    $btopHasLhm = ($null -ne $btopDir) -and (Test-Path -LiteralPath (Join-Path $btopDir 'LibreHardwareMonitorLib.dll'))
    if ($btopCmd -and $btopCfg) {
        $lhmTag = if ($btopHasLhm) { ' (LHM GPU/temp ready)' } else { ' (standard build - no LHM DLLs)' }
        & $record 'OK' 'btop' "installed, btop.conf present$lhmTag" ''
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
        $repoPlugins = @(Get-AntigravityThemePluginDirs -RootDir (Join-Path $RepoRoot 'antigravity\plugins'))
        if ($repoPlugins.Count -gt 0) {
            $missingPlugins = @($repoPlugins | Where-Object {
                -not (Test-Path -LiteralPath (Join-Path $UserProfile ('.gemini\config\plugins\' + $_.Name + '\plugin.json')))
            } | ForEach-Object { $_.Name })
            if ($missingPlugins.Count -eq 0) {
                & $record 'OK' 'Antigravity' ('installed, theme plugin(s): ' + (($repoPlugins | ForEach-Object { $_.Name }) -join ', ')) ''
            } else {
                & $record 'WARN' 'Antigravity' ('installed, missing theme plugin(s): ' + ($missingPlugins -join ', ')) 'Run: .\install.ps1 -Only antigravity -SkipApps'
            }
        } else {
            & $record 'OK' 'Antigravity' 'installed' ''
        }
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
