# Package installation and privileged setup helpers for TRXSH04 dotfiles (pure ASCII, no BOM).
# Compatible with Windows PowerShell 5.1 and PowerShell 7+.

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

function Install-BtopLhm {
    param([Parameter(Mandatory = $true)][AllowEmptyCollection()][System.Collections.ArrayList]$Summary)
    $dstDir = Join-Path $env:LOCALAPPDATA 'Programs\btop4win'
    $exeDst = Join-Path $dstDir 'btop4win.exe'
    $lhmDll = Join-Path $dstDir 'LibreHardwareMonitorLib.dll'
    if ((Test-Path -LiteralPath $exeDst) -and (Test-Path -LiteralPath $lhmDll)) {
        Write-Host "  [SKIP] btop4win-LHM is already installed." -ForegroundColor DarkGray
        [void]$Summary.Add("[SKIP] btop4win-LHM already installed.")
        return
    }
    $guid = [guid]::NewGuid().ToString('N')
    $tmpZip = Join-Path $env:TEMP "btop4win-lhm-$guid.zip"
    $tmpDir = Join-Path $env:TEMP "btop4win-lhm-$guid"
    try {
        Write-Host "  [INSTALL] Downloading latest btop4win-LHM from GitHub..." -ForegroundColor Cyan
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
        $rel = Invoke-RestMethod -Uri 'https://api.github.com/repos/aristocratos/btop4win/releases/latest' -Headers @{ 'User-Agent' = 'TRXSH04-dotfiles' } -UseBasicParsing
        $asset = @($rel.assets | Where-Object { $_.name -like '*LHM*x64*.zip' -or $_.name -eq 'btop4win-LHM-x64.zip' }) | Select-Object -First 1
        if ($null -eq $asset -or [string]::IsNullOrWhiteSpace($asset.browser_download_url)) {
            throw "No LHM x64 ZIP asset found in release $($rel.tag_name)."
        }
        Invoke-WebRequest -Uri $asset.browser_download_url -OutFile $tmpZip -Headers @{ 'User-Agent' = 'TRXSH04-dotfiles' } -UseBasicParsing
        Expand-Archive -LiteralPath $tmpZip -DestinationPath $tmpDir -Force
        $foundExe = Get-ChildItem -LiteralPath $tmpDir -Recurse -File -Filter 'btop4win.exe' -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($null -eq $foundExe) {
            throw "btop4win.exe not found inside $($asset.name)."
        }
        Ensure-Dir -Path $dstDir
        Copy-DirContentsSafe -SourceDir $foundExe.DirectoryName -DestinationDir $dstDir

        $userPath = [Environment]::GetEnvironmentVariable('Path', 'User')
        $entries = @()
        if (-not [string]::IsNullOrWhiteSpace($userPath)) {
            $entries = @($userPath -split ';' | ForEach-Object { $_.Trim().TrimEnd('\') } | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
        }
        $norm = $dstDir.TrimEnd('\')
        if (@($entries | Where-Object { $_ -ieq $norm }).Count -eq 0) {
            $newPath = if ($entries.Count -gt 0) { ($entries -join ';') + ';' + $norm } else { $norm }
            [Environment]::SetEnvironmentVariable('Path', $newPath, 'User')
        }
        Refresh-SessionPath
        Write-Host "  [OK] Installed btop4win-LHM ($($rel.tag_name)) -> $dstDir" -ForegroundColor Green
        [void]$Summary.Add("[OK] Installed btop4win-LHM ($($rel.tag_name)).")
    } catch {
        Write-Warning "btop4win-LHM GitHub install failed ($($_.Exception.Message)); falling back to winget."
        Install-WingetPackage -Id 'aristocratos.btop4win' -Label 'btop4win' -Summary $Summary
    } finally {
        if (Test-Path -LiteralPath $tmpZip) { Remove-Item -LiteralPath $tmpZip -Force -ErrorAction SilentlyContinue }
        if (Test-Path -LiteralPath $tmpDir) { Remove-Item -LiteralPath $tmpDir -Recurse -Force -ErrorAction SilentlyContinue }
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
                Write-Host "  [DOWNLOAD] Windhawk mod: $modId..." -ForegroundColor Cyan
                try {
                    if ($subfolders.Count -eq 0) {
                        throw "No supported architecture subfolders for '$modArch'."
                    }

                    # Download latest .wh.cpp and resolve matching latest version first to avoid source/DLL drift
                    $cppDst = Join-Path $srcOutDir "$modId.wh.cpp"
                    Invoke-WebRequest -Uri "$baseUrl/$modId.wh.cpp" -OutFile $cppDst -Headers $headers -UseBasicParsing -ErrorAction Stop

                    $tryVersions = New-Object System.Collections.Generic.List[string]
                    try {
                        $vResp = Invoke-WebRequest -Uri "$baseUrl/$modId/versions.json" -Headers $headers -UseBasicParsing -ErrorAction Stop
                        $vList = @(ConvertFrom-JsonArray -JsonText $vResp.Content)
                        if ($vList.Count -gt 0) {
                            $latestVer = [string]$vList[$vList.Count - 1].version
                            if (-not [string]::IsNullOrWhiteSpace($latestVer)) {
                                [void]$tryVersions.Add($latestVer)
                            }
                        }
                    } catch { }
                    if (-not [string]::IsNullOrWhiteSpace($modVer) -and -not $tryVersions.Contains($modVer)) {
                        [void]$tryVersions.Add($modVer)
                    }
                    if ($tryVersions.Count -eq 0) {
                        throw "No versions found for $modId."
                    }

                    $lastDlErr = $null
                    $downloaded = $false
                    foreach ($verToUse in $tryVersions) {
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
                            break
                        } catch {
                            $lastDlErr = $_.Exception.Message
                            foreach ($tf in $tempFiles) {
                                if (Test-Path -LiteralPath $tf) {
                                    Remove-Item -LiteralPath $tf -Force -ErrorAction SilentlyContinue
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
