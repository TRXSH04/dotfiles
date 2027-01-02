# App installation and config deployment for TRXSH04 dotfiles (pure ASCII, no BOM).
# Compatible with Windows PowerShell 5.1 and PowerShell 7+.

function Invoke-DotfilesAppInstalls {
    param(
        [Parameter(Mandatory = $true)][array]$SelectedKeys,
        [Parameter(Mandatory = $true)][bool]$NonInteractive,
        [Parameter(Mandatory = $true)][bool]$AllFlag,
        [Parameter(Mandatory = $true)][AllowEmptyCollection()][System.Collections.ArrayList]$Summary
    )
    Write-Host "--- Checking / Installing Apps & Fonts ---" -ForegroundColor Cyan

    if ($SelectedKeys -contains 'glazewm') {
        Install-WingetPackage -Id 'glzr-io.glazewm' -Label 'GlazeWM' -Summary $Summary
        Install-GlazeTiler -Summary $Summary
    }
    if ($SelectedKeys -contains 'yasb') {
        Install-WingetPackage -Id 'AmN.yasb' -Label 'YASB' -Summary $Summary
        if (($SelectedKeys -contains 'antigravity') -or (Test-AntigravityInstalled)) {
            Install-PyQt6 -Summary $Summary
        } else {
            Write-Host "  [SKIP] Python/PyQt6 not needed (Antigravity not selected/installed)." -ForegroundColor DarkGray
        }
    }
    if ($SelectedKeys -contains 'flow-launcher') {
        Install-WingetPackage -Id 'Flow-Launcher.Flow-Launcher' -Label 'Flow Launcher' -Summary $Summary
    }
    if (($SelectedKeys -contains 'everything') -or ($SelectedKeys -contains 'flow-launcher')) {
        Install-WingetPackage -Id 'voidtools.Everything' -Label 'Everything (Flow Launcher search backend)' -Summary $Summary
    }
    if ($SelectedKeys -contains 'powershell') {
        Install-WingetPackage -Id 'Microsoft.PowerShell' -Label 'PowerShell 7' -Summary $Summary
        Install-WingetPackage -Id 'JanDeDobbeleer.OhMyPosh' -Label 'Oh My Posh' -Summary $Summary
        Install-WingetPackage -Id 'eza-community.eza' -Label 'eza (modern ls)' -Summary $Summary
        Install-WingetPackage -Id 'junegunn.fzf' -Label 'fzf (fuzzy finder)' -Summary $Summary
        Install-WingetPackage -Id 'ajeetdsouza.zoxide' -Label 'zoxide (smart cd)' -Summary $Summary
        Install-WingetPackage -Id 'sharkdp.fd' -Label 'fd (fast find)' -Summary $Summary
        Install-WingetPackage -Id 'sharkdp.bat' -Label 'bat (syntax cat)' -Summary $Summary
        Install-PSFzfModule -Summary $Summary
    }
    if ($SelectedKeys -contains 'windows-terminal') {
        Install-WingetPackage -Id 'Microsoft.WindowsTerminal' -Label 'Windows Terminal' -Summary $Summary
    }
    if ($SelectedKeys -contains 'fastfetch') {
        Install-WingetPackage -Id 'Fastfetch-cli.Fastfetch' -Label 'Fastfetch' -Summary $Summary
    }
    if ($SelectedKeys -contains 'btop') {
        Install-BtopLhm -Summary $Summary
    }
    if ($SelectedKeys -contains 'zen') {
        Install-WingetPackage -Id 'Zen-Team.Zen-Browser' -Label 'Zen Browser' -Summary $Summary
    }
    if ($SelectedKeys -contains 'antigravity') {
        Install-WingetPackage -Id 'Google.Antigravity' -Label 'Google Antigravity' -Summary $Summary
    }
    if ($SelectedKeys -contains 'argus') {
        Install-WingetPackage -Id 'Ray-lea.Argus' -Label 'Argus (Task Manager)' -Summary $Summary
    }
    if ($SelectedKeys -contains 'zapfast') {
        Install-ZapFast -Summary $Summary
    }
    if ($SelectedKeys -contains 'windhawk') {
        Install-WingetPackage -Id 'RamenSoftware.Windhawk' -Label 'Windhawk' -Summary $Summary
    }
    if ($SelectedKeys -contains 'spicetify') {
        $storeSpotify = Get-AppxPackage -Name 'SpotifyAB.SpotifyMusic' -ErrorAction SilentlyContinue
        $spotifyExe = Join-Path $AppData 'Spotify\Spotify.exe'
        if ($null -ne $storeSpotify) {
            Write-Warning "Microsoft Store version of Spotify detected (SpotifyAB.SpotifyMusic). Spicetify does NOT support the Store version -- please uninstall it and use the website version."
            if (-not (Test-IsAdmin)) {
                $doRemoveStore = $false
                if (-not $NonInteractive) {
                    $rmAns = Read-Host "  Remove Microsoft Store Spotify now so the website version can install? (Y/n)"
                    $rmTrim = if ($null -ne $rmAns) { $rmAns.Trim().ToLowerInvariant() } else { '' }
                    $doRemoveStore = ($rmTrim -eq '') -or ($rmTrim -eq 'y') -or ($rmTrim -eq 'yes')
                } elseif ((-not $AllFlag) -and (-not (Test-Path -LiteralPath $spotifyExe))) {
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
                            [void]$Summary.Add("[OK] Removed Microsoft Store Spotify.")
                        } else {
                            Write-Warning "Microsoft Store Spotify is still installed after removal attempt."
                            [void]$Summary.Add("[WARN] Microsoft Store Spotify could not be removed automatically.")
                        }
                    } catch {
                        Write-Warning "Failed to remove Microsoft Store Spotify: $($_.Exception.Message)"
                        [void]$Summary.Add("[WARN] Failed to remove Microsoft Store Spotify: $($_.Exception.Message)")
                    }
                }
            }
            if ($null -ne $storeSpotify) {
                [void]$Summary.Add("[WARN] Microsoft Store Spotify detected; uninstall it so Spicetify can patch the website version.")
            }
        }

        if (-not (Test-Path -LiteralPath $spotifyExe)) {
            if ($null -ne $storeSpotify) {
                Write-Host "  [SKIP] Skipping Spotify (Website .exe) download while Microsoft Store Spotify is installed (installer fails with exit code 29)." -ForegroundColor Yellow
                [void]$Summary.Add("[SKIP] Skipped Spotify (Website .exe) download until Microsoft Store Spotify is removed.")
            } elseif (Test-IsAdmin) {
                Write-Host "  [SKIP] Spotify (Website .exe) installer cannot run as Administrator (run in a normal terminal)." -ForegroundColor Yellow
                [void]$Summary.Add("[INFO] Spotify (Website .exe) cannot install as Administrator; run 'winget install --id Spotify.Spotify -e' in a normal terminal.")
            } else {
                Install-WingetPackage -Id 'Spotify.Spotify' -Label 'Spotify (Website .exe)' -Summary $Summary -SkipInstalledCheck
                if (-not (Test-Path -LiteralPath $spotifyExe)) {
                    for ($spWait = 0; $spWait -lt 30; $spWait++) {
                        Start-Sleep -Milliseconds 500
                        if (Test-Path -LiteralPath $spotifyExe) { break }
                    }
                }
            }
        } else {
            Write-Host "  [SKIP] Spotify (Website .exe) is already installed." -ForegroundColor DarkGray
            [void]$Summary.Add("[SKIP] Spotify (Website .exe) already installed.")
        }

        Install-SpicetifyCli -Summary $Summary
    }

    if (($SelectedKeys -contains 'glazewm') -or ($SelectedKeys -contains 'yasb') -or ($SelectedKeys -contains 'flow-launcher') -or ($SelectedKeys -contains 'powershell') -or ($SelectedKeys -contains 'windows-terminal') -or ($SelectedKeys -contains 'fastfetch') -or ($SelectedKeys -contains 'btop')) {
        if (Test-JetBrainsNerdFontInstalled) {
            Write-Host "  [SKIP] JetBrainsMono Nerd Font is already installed." -ForegroundColor DarkGray
            [void]$Summary.Add("[SKIP] JetBrainsMono Nerd Font already installed.")
        } else {
            Install-WingetPackage -Id 'DEVCOM.JetBrainsMonoNerdFont' -Label 'JetBrainsMono Nerd Font' -Summary $Summary
        }
    }
    Write-Host ""
}

function Invoke-DotfilesDeploy {
    param(
        [Parameter(Mandatory = $true)][string]$RepoRoot,
        [Parameter(Mandatory = $true)][array]$SelectedKeys,
        [Parameter(Mandatory = $true)][bool]$DoInstallApps,
        [Parameter(Mandatory = $true)][bool]$NonInteractive,
        [Parameter(Mandatory = $true)][bool]$IsAdmin,
        [Parameter(Mandatory = $true)][bool]$WantPrivStartPolicy,
        [Parameter(Mandatory = $true)][string]$CurrentUserSid,
        [object]$PreStartPolicySnap,
        [Parameter(Mandatory = $true)][AllowEmptyCollection()][System.Collections.ArrayList]$Summary,
        [Parameter(Mandatory = $true)][AllowEmptyCollection()][System.Collections.ArrayList]$NextSteps
    )
    $deferredEverythingExe = ''
    $privStartPolicyApplied = $false
    $pythonwPath = Detect-PythonwPath
    $resolvedPwshPath = Find-PwshExe
    if ($null -eq $resolvedPwshPath) { $resolvedPwshPath = '' }

    Write-Host "--- Deploying Configurations ---" -ForegroundColor Cyan
    $deployTotal = $SelectedKeys.Count
    $deployDone = 0

    # 1. GlazeWM
    if ($SelectedKeys -contains 'glazewm') {
        $prevPct = [int][Math]::Round(($deployDone / [double]$deployTotal) * 100)
        $deployDone++
        $nextPct = [int][Math]::Round(($deployDone / [double]$deployTotal) * 100)
        Show-PacmanSweep -Label 'Deploying GlazeWM' -FromPercent $prevPct -ToPercent $nextPct -Steps 10 -DelayMs 25 -FinishLine:($deployDone -eq $deployTotal)
        $src = Join-Path $RepoRoot 'glazewm\config.yaml'
        $dst = Join-Path $UserProfile '.glzr\glazewm\config.yaml'
        if (Test-Path -LiteralPath $src) {
            Backup-Path -TargetPath $dst -RelativeName 'glazewm\config.yaml'
            $rendered = Expand-Placeholders -Content (Read-Utf8Text -Path $src) -PythonwPath $pythonwPath -PwshPath $resolvedPwshPath
            if ($null -eq (Get-Command wtd.exe -ErrorAction SilentlyContinue)) {
                $rendered = $rendered.Replace('shell-exec wtd', 'shell-exec wt')
                [void]$Summary.Add("[INFO] Custom 'wtd' not found; mapped GlazeWM alt+x to stock 'wt'.")
            }
            $glazeLocal = Join-Path $RepoRoot 'glazewm\local.yaml'
            if (Test-Path -LiteralPath $glazeLocal) {
                $rendered = $rendered.TrimEnd() + "`r`n`r`n# --- Local override ---`r`n" + (Read-Utf8Text -Path $glazeLocal)
                [void]$Summary.Add("[INFO] Appended local override glazewm/local.yaml.")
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
                    [void]$Summary.Add("[OK] Registered GlazeWM login auto-start.")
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
            [void]$Summary.Add("[OK] GlazeWM config deployed to $dst")
        }
    }

    # 2. YASB
    if ($SelectedKeys -contains 'yasb') {
        $prevPct = [int][Math]::Round(($deployDone / [double]$deployTotal) * 100)
        $deployDone++
        $nextPct = [int][Math]::Round(($deployDone / [double]$deployTotal) * 100)
        Show-PacmanSweep -Label 'Deploying YASB' -FromPercent $prevPct -ToPercent $nextPct -Steps 10 -DelayMs 25 -FinishLine:($deployDone -eq $deployTotal)
        $yasbSrcDir = Join-Path $RepoRoot 'yasb'
        $yasbDstDir = Join-Path $UserProfile '.config\yasb'
        if (Test-Path -LiteralPath $yasbSrcDir) {
            Ensure-Dir -Path $yasbDstDir
            $hasAgy = ($SelectedKeys -contains 'antigravity') -or (Test-AntigravityInstalled)

            foreach ($f in @('config.yaml', 'styles.css')) {
                $sf = Join-Path $yasbSrcDir $f
                $df = Join-Path $yasbDstDir $f
                if (Test-Path -LiteralPath $sf) {
                    Backup-Path -TargetPath $df -RelativeName "yasb\$f"
                    $rendered = Expand-Placeholders -Content (Read-Utf8Text -Path $sf) -PythonwPath $pythonwPath -PwshPath $resolvedPwshPath
                    if (($f -eq 'config.yaml') -and -not $hasAgy) {
                        $rendered = [regex]::Replace($rendered, '(?m)^(\s*)- agy_usage\b', '$1# - agy_usage')
                    }
                    if ($f -eq 'styles.css') {
                        $yasbLocalCss = Join-Path $RepoRoot 'yasb\styles.local.css'
                        if (Test-Path -LiteralPath $yasbLocalCss) {
                            $rendered = $rendered.TrimEnd() + "`r`n`r`n/* --- Local override --- */`r`n" + (Read-Utf8Text -Path $yasbLocalCss)
                        }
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
                        $lnkExisted = Test-Path -LiteralPath $lnkPath
                        if ($lnkExisted) {
                            Backup-Path -TargetPath $lnkPath -RelativeName 'startup\YASB-AGY-Popup.lnk'
                        }
                        Record-StartupBackupEntry -Type 'Shortcut' -Path $lnkPath -Name 'YASB-AGY-Popup.lnk' -Existed $lnkExisted
                        $wsh = New-Object -ComObject WScript.Shell
                        $shortcut = $wsh.CreateShortcut($lnkPath)
                        $shortcut.TargetPath = ($pythonwPath -replace '/', '\')
                        $shortcut.Arguments = ('"' + $popupScript + '" --daemon')
                        $shortcut.WorkingDirectory = (Join-Path $yasbDstDir 'scripts')
                        $shortcut.Save()
                        [void]$Summary.Add("[OK] Created Startup shortcut: YASB-AGY-Popup.lnk")
                    } catch {
                        [void]$Summary.Add("[WARN] Could not create YASB-AGY-Popup.lnk: $($_.Exception.Message)")
                    }
                }
                [void]$Summary.Add("[INFO] YASB agy_usage widget uses pythonw: $pythonwPath (requires 'agy' CLI for live quota data).")
                if (-not (Test-PyQt6Installed)) {
                    Add-NextStep -List $NextSteps -Title 'Install PyQt6 for YASB popup' -Detail 'Restart your terminal so Python is on PATH, then run:' -Command 'pip install PyQt6'
                }
            } else {
                Write-Host "  [INFO] Antigravity not selected/detected -- hid agy_usage widget in YASB bar." -ForegroundColor DarkGray
                [void]$Summary.Add("[INFO] Antigravity not selected/detected -- hid agy_usage widget in YASB bar (uncomment '- agy_usage' in ~/.config/yasb/config.yaml if you install it later).")
            }

            $yasbStartupExe = Join-Path $env:ProgramFiles 'YASB\yasb.exe'
            if (-not (Test-Path -LiteralPath $yasbStartupExe)) {
                $yasbFound = Get-Command yasb.exe -ErrorAction SilentlyContinue | Select-Object -First 1
                if ($null -ne $yasbFound) { $yasbStartupExe = $yasbFound.Source }
            }
            if (Test-Path -LiteralPath $yasbStartupExe) {
                if (Register-RunStartup -Name 'YASB' -Command ('"' + $yasbStartupExe + '"')) {
                    Write-Host "  [INFO] Registered YASB to auto-start on login." -ForegroundColor DarkGray
                    [void]$Summary.Add("[OK] Registered YASB login auto-start.")
                }
            }
            Write-Host "  [OK] YASB -> $yasbDstDir" -ForegroundColor Green
            [void]$Summary.Add("[OK] YASB config, styles, assets, and agy scripts deployed to $yasbDstDir")
        }
    }

    # 3. Everything (deploy & start BEFORE Flow Launcher so it connects immediately)
    if ($SelectedKeys -contains 'everything') {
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
                    if ($IsAdmin) {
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
                                [void]$Summary.Add("[OK] Everything Service installed and running for instant NTFS indexing.")
                            } else {
                                [void]$Summary.Add("[WARN] Everything Service could not be started (exit code $evInstallCode).")
                                Add-NextStep -List $NextSteps -Title 'Enable Everything Service' -Detail 'Open Everything -> Tools -> Options -> General -> check Everything Service -> OK.'
                            }
                        } finally {
                            $ErrorActionPreference = $prev
                        }
                    } else {
                        $deferredEverythingExe = $evExe
                    }
                }

                if (-not (Test-RunStartupRegistered -Name 'Everything')) {
                    if ($IsAdmin) {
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
                [void]$Summary.Add("[INFO] Everything.exe not found yet; install 'voidtools.Everything' so Flow Launcher can connect to it.")
            }

            Write-Host "  [OK] Everything -> $evDst" -ForegroundColor Green
            [void]$Summary.Add("[OK] Everything config deployed to $evDst")
        }
    }

    # 4. Flow Launcher
    if ($SelectedKeys -contains 'flow-launcher') {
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
                $renderedMain = Expand-Placeholders -Content (Read-Utf8Text -Path $mainSrc) -PythonwPath $pythonwPath -PwshPath $resolvedPwshPath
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
            foreach ($pair in (Get-FlowExplorerSettingsSpec -EverythingInstalledPath $evPathValue)) {
                if ($expObj.PSObject.Properties[$pair.Name]) {
                    $expObj.$($pair.Name) = $pair.Value
                } else {
                    $expObj | Add-Member -MemberType NoteProperty -Name $pair.Name -Value $pair.Value
                }
            }
            Write-Utf8NoBom -Path $explorerSettingsPath -Content ($expObj | ConvertTo-Json -Depth 20)
            [void]$Summary.Add("[OK] Flow Launcher Explorer plugin configured (Index = Windows Index, Path & Content = Everything).")

            if (($SelectedKeys -notcontains 'everything') -and ($null -ne $evExeForFlow)) {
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
                if ($DoInstallApps) {
                    $remainingPlugins = @(Install-FlowLauncherPlugins -PluginsManifestPath $pluginsManifestPath -FlowDstDir $flowDstDir -Summary $Summary)
                } else {
                    $remainingPlugins = @(Get-MissingFlowLauncherPlugins -PluginsManifestPath $pluginsManifestPath -FlowDstDir $flowDstDir)
                }
                if ($remainingPlugins.Count -gt 0) {
                    Write-Host "  [INFO] Third-party Flow Launcher plugins to install via 'pm install <Name>':" -ForegroundColor Yellow
                    foreach ($pl in $remainingPlugins) {
                        Write-Host "         - pm install $($pl.Name)  (v$($pl.Version))" -ForegroundColor DarkGray
                    }
                    $names = ($remainingPlugins | ForEach-Object { $_.Name }) -join ', '
                    Add-NextStep -List $NextSteps -Title 'Install remaining Flow Launcher plugins' -Detail "Enable Plugins Manager in Flow Launcher Settings first, then run 'pm install <Name>' for: $names"
                }
            }

            $stableFlowExe = Join-Path $env:LOCALAPPDATA 'FlowLauncher\Flow.Launcher.exe'
            if (Test-Path -LiteralPath $stableFlowExe) {
                $flowStartupExe = $stableFlowExe
            } elseif (-not [string]::IsNullOrWhiteSpace($flowExePath) -and (Test-Path -LiteralPath $flowExePath)) {
                $flowStartupExe = $flowExePath
            } else {
                $flowStartupExe = Find-FlowLauncherExe
            }
            if ($null -eq $flowExePath -or -not (Test-Path -LiteralPath $flowExePath)) {
                $flowExePath = $flowStartupExe
            }
            if (-not [string]::IsNullOrWhiteSpace($flowStartupExe) -and (Test-Path -LiteralPath $flowStartupExe)) {
                if (Register-RunStartup -Name 'Flow.Launcher' -Command ('"' + $flowStartupExe + '"') -AltNames @('Flow Launcher')) {
                    Write-Host "  [INFO] Registered Flow Launcher to auto-start on login." -ForegroundColor DarkGray
                    [void]$Summary.Add("[OK] Registered Flow Launcher login auto-start.")
                }
            }
            if (-not [string]::IsNullOrWhiteSpace($flowExePath) -and (Test-Path -LiteralPath $flowExePath)) {
                Start-Process -FilePath $flowExePath | Out-Null
                Write-Host "  [INFO] Started Flow Launcher." -ForegroundColor DarkGray
            }

            Write-Host "  [OK] Flow Launcher -> $flowDstDir" -ForegroundColor Green
            [void]$Summary.Add("[OK] Flow Launcher settings and theme 'tb.xaml' deployed to $flowDstDir")
        }
    }

    # 5. Windhawk (downloads precompiled mods + writes HKLM settings + restarts service)
    if ($SelectedKeys -contains 'windhawk') {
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

                $privRes = Invoke-PrivilegedSetup -WindhawkStageDir $whStageDir -WindhawkManifestPath $whManifestPath -EverythingExe $deferredEverythingExe -DisableStartWebSuggestions $WantPrivStartPolicy -TargetUserSid $CurrentUserSid -IsAdmin $IsAdmin
                if ($WantPrivStartPolicy -and $privRes.disableStartWebSuggestionsOk) {
                    $privStartPolicyApplied = $true
                    $WantPrivStartPolicy = $false
                }
                if (-not [string]::IsNullOrWhiteSpace($deferredEverythingExe)) {
                    $evToStartLater = $deferredEverythingExe
                    if ($privRes.everythingServiceOk) {
                        [void]$Summary.Add("[OK] Installed Everything Service for instant NTFS indexing.")
                    } elseif ($privRes.uacDeclined) {
                        Add-NextStep -List $NextSteps -Title 'Enable Everything Service' -Detail 'UAC was declined. Open Everything -> Tools -> Options -> General -> check Everything Service -> OK.'
                    } else {
                        Add-NextStep -List $NextSteps -Title 'Enable Everything Service' -Detail 'Open Everything -> Tools -> Options -> General -> check Everything Service -> OK.'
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
                    [void]$Summary.Add("[WARN] Windhawk skipped because UAC elevation was declined.")
                    Add-NextStep -List $NextSteps -Title 'Install Windhawk mods (UAC required)' -Detail 'Re-run the installer and click Yes on the Administrator prompt (select only Windhawk).' -Command 'irm https://raw.githubusercontent.com/TRXSH04/dotfiles/main/install.ps1 | iex'
                } elseif ($privRes.windhawkFailed -eq 0 -and $privRes.windhawkInstalled -eq $mods.Count -and [string]::IsNullOrWhiteSpace($privRes.error)) {
                    Write-Host "  [OK] Windhawk -> installed & activated $($privRes.windhawkInstalled) precompiled mods + settings" -ForegroundColor Green
                    [void]$Summary.Add("[OK] Windhawk installed & activated $($privRes.windhawkInstalled) precompiled mods + HKLM settings.")
                    if ($whAppPresent) {
                        $whUiRunning = @(Get-Process -Name 'windhawk' -ErrorAction SilentlyContinue | Where-Object { $_.SessionId -eq [System.Diagnostics.Process]::GetCurrentProcess().SessionId }).Count -gt 0
                        if (-not $whUiRunning) {
                            try {
                                Start-Process -FilePath $whExe -ArgumentList '-tray-only' | Out-Null
                                Write-Host "  [INFO] Launched Windhawk tray process." -ForegroundColor DarkGray
                            } catch { }
                        }
                    } else {
                        Add-NextStep -List $NextSteps -Title 'Install Windhawk app' -Detail 'Mods & settings were restored, but Windhawk.exe is missing. Install it to activate the mods:' -Command 'winget install --id RamenSoftware.Windhawk -e'
                    }
                } else {
                    $errSummary = if (-not [string]::IsNullOrWhiteSpace($privRes.error)) {
                        $privRes.error
                    } else {
                        ($privRes.windhawkErrors -join '; ')
                    }
                    Write-Warning "Windhawk installed $($privRes.windhawkInstalled)/$($mods.Count) mods. Issues: $errSummary"
                    [void]$Summary.Add("[WARN] Windhawk installed $($privRes.windhawkInstalled)/$($mods.Count) mods ($($privRes.windhawkFailed) failed).")
                    Add-NextStep -List $NextSteps -Title 'Finish Windhawk mods' -Detail "Open the Windhawk UI and install any missing mods listed in windhawk/mods.json ($($privRes.windhawkFailed) failed)."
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
        $evPrivRes = Invoke-PrivilegedSetup -EverythingExe $evToStartLater -DisableStartWebSuggestions $WantPrivStartPolicy -TargetUserSid $CurrentUserSid -IsAdmin $IsAdmin
        if ($WantPrivStartPolicy -and $evPrivRes.disableStartWebSuggestionsOk) {
            $privStartPolicyApplied = $true
            $WantPrivStartPolicy = $false
        }
        if ($evPrivRes.everythingServiceOk) {
            [void]$Summary.Add("[OK] Everything Service installed and running for instant NTFS indexing.")
        } elseif ($evPrivRes.uacDeclined) {
            Add-NextStep -List $NextSteps -Title 'Enable Everything Service' -Detail 'UAC was declined. Open Everything -> Tools -> Options -> General -> check Everything Service -> OK.'
        } else {
            Add-NextStep -List $NextSteps -Title 'Enable Everything Service' -Detail 'Open Everything -> Tools -> Options -> General -> check Everything Service -> OK.'
        }
        $deferredEverythingExe = ''
        if (Test-Path -LiteralPath $evToStartLater) {
            Start-Process -FilePath $evToStartLater -ArgumentList '-startup' | Out-Null
            Write-Host "  [INFO] Started Everything in background (-startup)." -ForegroundColor DarkGray
        }
    }

    # 6. Spicetify
    if ($SelectedKeys -contains 'spicetify') {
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
                $renderedIni = Expand-Placeholders -Content (Read-Utf8Text -Path $iniSrc) -PythonwPath $pythonwPath -PwshPath $resolvedPwshPath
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
            [void]$Summary.Add("[OK] Spicetify config-xpui.ini and Hazy theme deployed to $spDstDir")

            $spicetifyExe = Find-SpicetifyExe
            $spotifyExePath = Join-Path $AppData 'Spotify\Spotify.exe'
            $spotifyPrefs = Join-Path $AppData 'Spotify\prefs'
            $hasWebsiteSpotify = Test-Path -LiteralPath $spotifyExePath
            $hasStoreSpotify = $null -ne (Get-AppxPackage -Name 'SpotifyAB.SpotifyMusic' -ErrorAction SilentlyContinue)

            if (($null -ne $spicetifyExe) -and (-not $IsAdmin) -and $hasWebsiteSpotify -and (-not (Test-Path -LiteralPath $spotifyPrefs))) {
                Write-Host "  [INFO] Spotify needs to launch & sign in once to create 'prefs' before Spicetify can patch it." -ForegroundColor Yellow
                if (-not $NonInteractive) {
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
                $spCmdLabel = if ($needClearFirst) { 'spicetify clear; spicetify backup apply' } else { 'spicetify backup apply' }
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
                    Add-NextStep -List $NextSteps -Title 'Replace Microsoft Store Spotify with website version' -Detail 'Spicetify only supports the website .exe. Run this in a normal PowerShell window to swap it:' -Command 'Get-AppxPackage *SpotifyAB.SpotifyMusic* | Remove-AppxPackage; winget install --id Spotify.Spotify -e'
                } elseif ($IsAdmin) {
                    Add-NextStep -List $NextSteps -Title 'Install Spotify (Website .exe) in a normal terminal' -Detail 'Spotify blocks Admin installation. Open a regular PowerShell window and run:' -Command 'winget install --id Spotify.Spotify -e'
                }
            }
            if ($null -ne $spicetifyExe) {
                if ($IsAdmin) {
                    Write-Host "  [INFO] Skipping '$spCmdLabel' while running as Administrator (Spicetify blocks admin execution to avoid breaking Spotify permissions)." -ForegroundColor Yellow
                    [void]$Summary.Add("[WARN] Skipped '$spCmdLabel' because PowerShell is running as Administrator.")
                    Add-NextStep -List $NextSteps -Title 'Run Spicetify in a normal (non-Admin) terminal' -Detail 'Spicetify blocks Admin mode to prevent breaking Spotify permissions. Open a regular PowerShell window and run:' -Command $spCmdLabel
                } elseif (-not (Test-Path -LiteralPath $spotifyPrefs)) {
                    Add-NextStep -List $NextSteps -Title 'Apply Spicetify theme' -Detail 'Open the website version of Spotify, sign in once (creates prefs), then run:' -Command $spCmdLabel
                } else {
                    $runApply = $NonInteractive
                    if (-not $NonInteractive) {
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
                                [void]$Summary.Add("[OK] Spicetify applied (Hazy theme + Marketplace).")
                            } else {
                                [void]$Summary.Add("[WARN] '$spCmdLabel' exited with code $spCode.")
                            }
                        } catch {
                            Write-Warning "$spCmdLabel failed: $($_.Exception.Message)"
                            [void]$Summary.Add("[WARN] '$spCmdLabel' failed: $($_.Exception.Message)")
                        } finally {
                            $ErrorActionPreference = $prev
                        }
                    }
                    if (-not $spicetifyApplied) {
                        Add-NextStep -List $NextSteps -Title 'Apply Spicetify theme' -Detail 'When ready (with Spotify signed in), run:' -Command $spCmdLabel
                    }
                }
            } elseif ($IsAdmin) {
                Add-NextStep -List $NextSteps -Title 'Install Spicetify in a normal (non-Admin) terminal' -Detail 'Spicetify CLI warns/aborts in Admin mode. Open a regular PowerShell window and run:' -Command '.\install.ps1 -Only spicetify'
            } else {
                Add-NextStep -List $NextSteps -Title 'Install & apply Spicetify' -Detail 'Re-run Spicetify setup in a normal PowerShell window after signing into Spotify:' -Command '.\install.ps1 -Only spicetify'
            }
        }
    }

    # 7. Wallpapers
    if ($SelectedKeys -contains 'wallpapers') {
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
            [void]$Summary.Add("[OK] Copied $($wpFiles.Count) wallpapers to $wpDstDir")
        }
    }

    # 8. PowerShell + Oh My Posh
    if ($SelectedKeys -contains 'powershell') {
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
                    # Use --print so ~/.omp.ps1 stores the static init script instead of spawning oh-my-posh twice
                    $ompInitLines = @(& $ompExe init pwsh --config $themeDst --print 2>$null)
                    if ($LASTEXITCODE -ne 0 -or $ompInitLines.Count -eq 0) {
                        $ompInitLines = @(& $ompExe init pwsh --config $themeDst 2>$null)
                    }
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

            $zoxideCmd = Get-Command zoxide.exe -ErrorAction SilentlyContinue | Select-Object -First 1
            if ($null -ne $zoxideCmd) {
                $zoxideInitDst = Join-Path $UserProfile '.zoxide.ps1'
                $prev = $ErrorActionPreference
                $ErrorActionPreference = 'Continue'
                try {
                    $zLines = @(& $zoxideCmd.Source init powershell 2>$null)
                    if ($LASTEXITCODE -eq 0 -and $zLines.Count -gt 0) {
                        Write-Utf8NoBom -Path $zoxideInitDst -Content ($zLines -join "`r`n")
                        [void]$Summary.Add("[OK] Generated cached ~/.zoxide.ps1 init script.")
                    }
                } catch { } finally {
                    $ErrorActionPreference = $prev
                }
            }

            Write-Host "  [OK] PowerShell + Oh My Posh -> $profileDst" -ForegroundColor Green
            [void]$Summary.Add("[OK] PowerShell 7 profile, TokyoNight theme, and .omp.ps1 deployed.")
        }
    }

    # 9. Windows Terminal
    if ($SelectedKeys -contains 'windows-terminal') {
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
            $renderedWt = Expand-Placeholders -Content (Read-Utf8Text -Path $wtSrc) -PythonwPath $pythonwPath -PwshPath $resolvedPwshPath
            $pwshTarget = if (-not [string]::IsNullOrWhiteSpace($resolvedPwshPath)) { $resolvedPwshPath.Replace('\', '\\') } else { 'pwsh.exe' }
            $storePwshPattern = '(?i)[A-Za-z]:\\\\Users\\\\[^\\\\"]+\\\\AppData\\\\Local\\\\Microsoft\\\\WindowsApps\\\\Microsoft\.PowerShell_8wekyb3d8bbwe\\\\pwsh\.exe'
            $renderedWt = [regex]::Replace($renderedWt, $storePwshPattern, $pwshTarget.Replace('$', '$$'))
            if ([string]::IsNullOrWhiteSpace($resolvedPwshPath)) {
                $renderedWt = $renderedWt.Replace('"defaultProfile": "{574e775e-4f2a-5b96-ac1e-a2962a402336}"', '"defaultProfile": "{61c54bbd-c2c6-5271-96e7-009a87ff44bf}"')
                Write-Host "  [INFO] PowerShell 7 not found -- defaulted Windows Terminal to Windows PowerShell." -ForegroundColor DarkGray
                [void]$Summary.Add("[INFO] PowerShell 7 not found -- set Windows Terminal defaultProfile to Windows PowerShell.")
                Add-NextStep -List $NextSteps -Title 'Install PowerShell 7 (for custom prompt)' -Detail 'Windows Terminal defaulted to Windows PowerShell. Install PS7 anytime:' -Command 'winget install --id Microsoft.PowerShell -e' -Optional
            }
            Write-Utf8NoBom -Path $wtDst -Content $renderedWt
            Write-Host "  [OK] Windows Terminal -> $wtDst" -ForegroundColor Green
            [void]$Summary.Add("[OK] Windows Terminal settings deployed to $wtDst")
        }
    }

    # 10. Zen Browser (customizations only - no pins, tabs, or personal data)
    if ($SelectedKeys -contains 'zen') {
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
                [void]$Summary.Add("[WARN] Zen Browser profile not found yet.")
                Add-NextStep -List $NextSteps -Title 'Finish Zen Browser config' -Detail 'Open Zen Browser once so it creates its real default profile, close it, then re-run selecting only Zen Browser (downloads OFF).' -Command 'irm https://raw.githubusercontent.com/TRXSH04/dotfiles/main/install.ps1 | iex'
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
                    $hw = Get-MachineProfile
                    $baseZenJs = (Read-Utf8Text -Path $userJsSrc).TrimEnd()
                    $memCacheVal = if ($hw.TotalRamGB -lt 16) { '32768' } else { '65536' }
                    $baseZenJs = [regex]::Replace($baseZenJs, '(user_pref\("media\.memory_cache_max_size",\s*)\d+(\);)', ('${1}' + $memCacheVal + '${2}'))
                    $baseZenJs = [regex]::Replace($baseZenJs, '(?m)^// === Fastfox Performance Tweaks[^\r\n]*', "// === Fastfox Performance Tweaks (auto-tuned for $($hw.TotalRamGB) GB RAM) ===")
                    [void]$combinedParts.Add('// --- Base user.js ---')
                    [void]$combinedParts.Add($baseZenJs)
                }
                $zenLocalJs = Join-Path $zenSrc 'user.local.js'
                if (Test-Path -LiteralPath $zenLocalJs) {
                    [void]$combinedParts.Add('')
                    [void]$combinedParts.Add('// --- Local override ---')
                    [void]$combinedParts.Add((Read-Utf8Text -Path $zenLocalJs).TrimEnd())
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
                [void]$Summary.Add("[OK] Zen Browser customizations (mods, shortcuts, user.js & UI prefs - no pins/history) deployed to $zenProfile")
            }
        }
    }

    # 11. Google Antigravity (app install + theme plugins)
    if ($SelectedKeys -contains 'antigravity') {
        $prevPct = [int][Math]::Round(($deployDone / [double]$deployTotal) * 100)
        $deployDone++
        $nextPct = [int][Math]::Round(($deployDone / [double]$deployTotal) * 100)
        Show-PacmanSweep -Label 'Deploying Antigravity' -FromPercent $prevPct -ToPercent $nextPct -Steps 10 -DelayMs 25 -FinishLine:($deployDone -eq $deployTotal)
        $agyPluginsSrc = Join-Path $RepoRoot 'antigravity\plugins'
        $themePlugins = @(Get-AntigravityThemePluginDirs -RootDir $agyPluginsSrc)
        $agyPluginsDst = Join-Path $UserProfile '.gemini\config\plugins'
        if ($themePlugins.Count -gt 0) {
            Ensure-Dir -Path $agyPluginsDst
            $deployedNames = New-Object System.Collections.Generic.List[string]
            $themeLabels = New-Object System.Collections.Generic.List[string]
            foreach ($pDir in $themePlugins) {
                $dstPluginDir = Join-Path $agyPluginsDst $pDir.Name
                Backup-Path -TargetPath $dstPluginDir -RelativeName ('antigravity\plugins\' + $pDir.Name)
                Copy-AntigravityThemePlugin -SrcDir $pDir.FullName -DstDir $dstPluginDir
                [void]$deployedNames.Add($pDir.Name)
                $pThemesDir = Join-Path $pDir.FullName 'themes'
                foreach ($tf in @(Get-ChildItem -LiteralPath $pThemesDir -File -Filter '*.json' -ErrorAction SilentlyContinue | Sort-Object Name)) {
                    try {
                        $tObj = (Read-Utf8Text -Path $tf.FullName) | ConvertFrom-Json
                        if (-not [string]::IsNullOrWhiteSpace([string]$tObj.label)) {
                            [void]$themeLabels.Add([string]$tObj.label)
                        }
                    } catch { }
                }
            }
            $nameList = $deployedNames.ToArray() -join ', '
            Write-Host "  [OK] Google Antigravity theme plugin(s) -> $agyPluginsDst ($nameList)" -ForegroundColor Green
            [void]$Summary.Add("[OK] Google Antigravity theme plugin(s) deployed to $agyPluginsDst ($nameList)")
            if ($themeLabels.Count -gt 0) {
                $labelList = $themeLabels.ToArray() -join ', '
                Add-NextStep -List $NextSteps -Title 'Apply Antigravity theme' -Detail "Open Antigravity -> Settings > Appearance > Preset and select '$labelList' (or click Apply on the plugin card)." -Optional
            }
        } elseif (-not $DoInstallApps) {
            [void]$Summary.Add("[INFO] Google Antigravity has no repo theme plugins; re-run without -SkipApps to install Google.Antigravity.")
        }
        if ($DoInstallApps) {
            Write-Host "  [OK] Google Antigravity -> ready" -ForegroundColor Green
            Add-NextStep -List $NextSteps -Title 'Sign into Google Antigravity' -Detail 'Sign in so the agy CLI works for live quota data in the YASB widget.' -Optional
        }
    }

    # 12. Fastfetch
    if ($SelectedKeys -contains 'fastfetch') {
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
            [void]$Summary.Add("[OK] Fastfetch config and Pond butterfly logo deployed to $ffDstDir")
        }
    }

    # 13. btop
    if ($SelectedKeys -contains 'btop') {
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

                $scoopCurrent = Join-Path $UserProfile 'scoop\apps\btop\current\btop.conf'
                if (($btopDstDir -ieq (Join-Path $UserProfile 'scoop\persist\btop')) -and (Test-Path -LiteralPath $scoopCurrent)) {
                    $hPersist = (Get-FileHash -LiteralPath $btopDst).Hash
                    $hCurrent = (Get-FileHash -LiteralPath $scoopCurrent).Hash
                    if ($hPersist -ne $hCurrent) {
                        Write-Utf8NoBom -Path $scoopCurrent -Content $btopContent
                    }
                }
                Write-Host "  [OK] btop -> $btopDst" -ForegroundColor Green
                [void]$Summary.Add("[OK] btop config deployed to $btopDst")
            } else {
                $fallbackDir = Join-Path $UserProfile '.config\btop'
                $fallbackDst = Join-Path $fallbackDir 'btop.conf'
                Ensure-Dir -Path $fallbackDir
                Write-Utf8NoBom -Path $fallbackDst -Content $btopContent
                Write-Host "  [OK] btop -> $fallbackDst (fallback)" -ForegroundColor Green
                [void]$Summary.Add("[INFO] btop4win executable not found; saved btop.conf to $fallbackDst. Install 'aristocratos.btop4win' (or 'scoop install btop') and re-run '.\install.ps1 -Only btop -SkipApps'.")
            }
        }
    }

    # 14. Argus (app install only)
    if ($SelectedKeys -contains 'argus') {
        $prevPct = [int][Math]::Round(($deployDone / [double]$deployTotal) * 100)
        $deployDone++
        $nextPct = [int][Math]::Round(($deployDone / [double]$deployTotal) * 100)
        Show-PacmanSweep -Label 'Checking Argus' -FromPercent $prevPct -ToPercent $nextPct -Steps 10 -DelayMs 25 -FinishLine:($deployDone -eq $deployTotal)
        if (-not $DoInstallApps) {
            [void]$Summary.Add("[INFO] Argus is app-only; re-run without -SkipApps to install Ray-lea.Argus.")
        } else {
            Write-Host "  [OK] Argus -> ready" -ForegroundColor Green
            Add-NextStep -List $NextSteps -Title 'Replace Windows Task Manager with Argus' -Detail 'Open Argus -> Settings -> enable Replace Windows Task Manager (requires Admin) for Ctrl+Shift+Esc.' -Optional
        }
    }

    # 15. ZapFast (app install only)
    if ($SelectedKeys -contains 'zapfast') {
        $prevPct = [int][Math]::Round(($deployDone / [double]$deployTotal) * 100)
        $deployDone++
        $nextPct = [int][Math]::Round(($deployDone / [double]$deployTotal) * 100)
        Show-PacmanSweep -Label 'Checking ZapFast' -FromPercent $prevPct -ToPercent $nextPct -Steps 10 -DelayMs 25 -FinishLine:($deployDone -eq $deployTotal)
        if (-not $DoInstallApps) {
            [void]$Summary.Add("[INFO] ZapFast is app-only; re-run without -SkipApps to install ZapFast.")
        } else {
            Write-Host "  [OK] ZapFast -> ready" -ForegroundColor Green
            Add-NextStep -List $NextSteps -Title 'Link ZapFast to WhatsApp' -Detail 'Launch ZapFast once and scan the WhatsApp QR code from your phone.' -Optional
        }
    }

    $needsExplorerRestart = $false

    # 16. Clean Taskbar (unpin all apps + hide Widgets/Chat/Task View)
    if ($SelectedKeys -contains 'taskbar') {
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
            [void]$Summary.Add("[WARN] Could not clear Taskband registry values: $($_.Exception.Message)")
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
            [void]$Summary.Add("[OK] Cleared taskbar pins (Windows protected: $blockedList).")
            Add-NextStep -List $NextSteps -Title "Hide taskbar toggle(s): $blockedList" -Detail 'Windows blocks scripts from changing this -- toggle it off in Settings -> Personalization -> Taskbar.'
        } else {
            [void]$Summary.Add("[OK] Cleared taskbar pins and hid Widgets, Chat, and Task View.")
        }
    }

    # 17. Windows UI Tweaks
    if ($SelectedKeys -contains 'ui-tweaks') {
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
                if (-not $NoBackup -and $null -ne $PreStartPolicySnap) {
                    [void]$uiSnapshot.Add($PreStartPolicySnap)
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

            if (([bool]$tw.AdminOnly) -and (-not $IsAdmin)) {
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
            [void]$Summary.Add("[WARN] Applied Windows UI Tweaks ($uiChanged updated; blocked: $blockedUiStr).")
        } elseif ($uiAdminSkipped.Count -gt 0) {
            $skippedAdminStr = $uiAdminSkipped -join ', '
            Write-Host "  [OK] Windows UI Tweaks -> applied ($uiChanged updated; undo with 'restore-dots')" -ForegroundColor Green
            Write-Host "  [INFO] Skipped admin-only policy ($skippedAdminStr) -- run as Admin or alongside Windhawk/Everything to apply." -ForegroundColor DarkGray
            [void]$Summary.Add("[OK] Applied Windows UI Tweaks ($uiChanged updated; $skippedAdminStr requires Admin).")
        } else {
            Write-Host "  [OK] Windows UI Tweaks -> applied ($uiChanged updated; undo with 'restore-dots')" -ForegroundColor Green
            [void]$Summary.Add("[OK] Applied Windows UI Tweaks (Dark Mode, file extensions, Snap Assist off, Bing search off).")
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
}
