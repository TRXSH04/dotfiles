# Backup rollback helpers for TRXSH04 dotfiles (pure ASCII, no BOM).
# Compatible with Windows PowerShell 5.1 and PowerShell 7+.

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
    if ($rel -like 'antigravity\plugins\*') {
        return (Join-Path $UserProfile ('.gemini\config\' + $rel.Substring(12)))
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
        if ($relLow -eq 'manifest.json' -or $relLow -eq 'startup-backup.json' -or $relLow -eq 'taskbar\taskband.reg' -or $relLow -eq 'taskbar\advanced-backup.json' -or $relLow -eq 'ui-tweaks\backup.json') { continue }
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

    # 5. Restore startup entries & shortcuts snapshot (startup-backup.json)
    $startupSnapPath = Join-Path $chosen.FullName 'startup-backup.json'
    if (Test-Path -LiteralPath $startupSnapPath) {
        try {
            $startupSnaps = @(ConvertFrom-JsonArray -JsonText (Read-Utf8Text -Path $startupSnapPath))
            foreach ($ss in $startupSnaps) {
                if ($null -eq $ss -or [string]::IsNullOrWhiteSpace([string]$ss.Path)) { continue }
                try {
                    if ([string]$ss.Type -eq 'RunValue') {
                        if ([string]::IsNullOrWhiteSpace([string]$ss.Name)) { continue }
                        if ([bool]$ss.Existed) {
                            if (-not (Test-Path -LiteralPath ([string]$ss.Path))) {
                                New-Item -Path ([string]$ss.Path) -Force | Out-Null
                            }
                            $vType = if (-not [string]::IsNullOrWhiteSpace([string]$ss.ValueType)) { [string]$ss.ValueType } else { 'String' }
                            New-ItemProperty -Path ([string]$ss.Path) -Name ([string]$ss.Name) -Value $ss.Value -PropertyType $vType -Force -ErrorAction Stop | Out-Null
                            Write-Host "  [OK] Startup entry restored: $($ss.Name)" -ForegroundColor Green
                            $restoredCount++
                        } else {
                            if (Test-Path -LiteralPath ([string]$ss.Path)) {
                                $curKey = Get-Item -LiteralPath ([string]$ss.Path) -ErrorAction Stop
                                if ($curKey.GetValueNames() -contains ([string]$ss.Name)) {
                                    Remove-ItemProperty -Path ([string]$ss.Path) -Name ([string]$ss.Name) -ErrorAction Stop
                                    Write-Host "  [OK] Startup entry removed: $($ss.Name)" -ForegroundColor Green
                                    $restoredCount++
                                }
                            }
                        }
                    } elseif ([string]$ss.Type -eq 'Shortcut') {
                        if (-not [bool]$ss.Existed -and (Test-Path -LiteralPath ([string]$ss.Path))) {
                            Remove-Item -LiteralPath ([string]$ss.Path) -Force -ErrorAction Stop
                            Write-Host "  [OK] Startup shortcut removed: $($ss.Path)" -ForegroundColor Green
                            $restoredCount++
                        }
                    }
                } catch {
                    Write-Warning "Could not restore startup item $($ss.Name) ($($ss.Path)): $($_.Exception.Message)"
                    $failedCount++
                }
            }
        } catch {
            Write-Warning "Could not read startup-backup.json : $($_.Exception.Message)"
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
