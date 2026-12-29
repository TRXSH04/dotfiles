<#
.SYNOPSIS
    Exports local Windows desktop configs into this dotfiles repository.
.DESCRIPTION
    Copies and sanitizes GlazeWM, YASB, Flow Launcher, Everything, Windhawk, Spicetify,
    Wallpapers, PowerShell + Oh My Posh, Windows Terminal, Zen Browser
    (customizations only), Fastfetch, and btop from the current user profile into
    the repository directory.
    Compatible with Windows PowerShell 5.1 and PowerShell 7+.
#>

[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'

$RepoRoot = $PSScriptRoot
if ([string]::IsNullOrWhiteSpace($RepoRoot)) {
    $RepoRoot = (Get-Location).Path
}

$Utf8NoBom = New-Object System.Text.UTF8Encoding($false)
$UserProfile = $env:USERPROFILE.TrimEnd('\')
$UserProfileSlash = $UserProfile -replace '\\', '/'
$AppData = $env:APPDATA.TrimEnd('\')
$LocalAppData = $env:LOCALAPPDATA.TrimEnd('\')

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
    param(
        [Parameter(Mandatory = $true)][string]$Path
    )
    return [System.IO.File]::ReadAllText($Path, [System.Text.Encoding]::UTF8)
}

function Ensure-Dir {
    param([Parameter(Mandatory = $true)][string]$Path)
    if (-not (Test-Path -LiteralPath $Path)) {
        New-Item -ItemType Directory -Path $Path -Force | Out-Null
    }
}

function Replace-UserPathsSlash {
    param([Parameter(Mandatory = $true)][string]$Content)

    $pythonwPattern = '(?i)' + [regex]::Escape($UserProfileSlash) + '/AppData/Local/(?:Programs/)?Python/[^\r\n"''` ]*pythonw\.exe'
    $result = [regex]::Replace($Content, $pythonwPattern, '{{PYTHONW_PATH}}')

    $genericPythonwPattern = '(?i)[A-Za-z]:/Users/[^/\r\n"''`]+/AppData/Local/(?:Programs/)?Python/[^\r\n"''` ]*pythonw\.exe'
    $result = [regex]::Replace($result, $genericPythonwPattern, '{{PYTHONW_PATH}}')

    $profilePattern = '(?i)' + [regex]::Escape($UserProfileSlash)
    $result = [regex]::Replace($result, $profilePattern, '{{USERPROFILE_SLASH}}')

    $localAppDataSlash = $LocalAppData -replace '\\', '/'
    if ($localAppDataSlash -match '(?i)^[A-Za-z]:/Users/') {
        $localPattern = '(?i)' + [regex]::Escape($localAppDataSlash)
        $result = [regex]::Replace($result, $localPattern, '{{USERPROFILE_SLASH}}/AppData/Local')
    }

    return $result
}

function Replace-AppDataPaths {
    param([Parameter(Mandatory = $true)][string]$Content)

    $genericPattern = '(?i)[A-Za-z]:\\Users\\[^\\\r\n]+\\AppData\\Roaming'
    $result = [regex]::Replace($Content, $genericPattern, '{{APPDATA}}')

    $exactPattern = '(?i)' + [regex]::Escape($AppData)
    $result = [regex]::Replace($result, $exactPattern, '{{APPDATA}}')

    return $result
}

function Replace-UserPathsJson {
    param([Parameter(Mandatory = $true)][string]$Content)

    $userProfileJson = $UserProfile.Replace('\', '\\')
    $genericPattern = '(?i)[A-Za-z]:\\\\Users\\\\[^\\\\"\r\n]+'
    $result = [regex]::Replace($Content, $genericPattern, '{{USERPROFILE_JSON}}')

    $exactPattern = '(?i)' + [regex]::Escape($userProfileJson)
    $result = [regex]::Replace($result, $exactPattern, '{{USERPROFILE_JSON}}')

    return $result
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

function Find-BtopConfigFile {
    $candidates = @(
        (Join-Path $UserProfile 'scoop\persist\btop\btop.conf'),
        (Join-Path $UserProfile 'scoop\apps\btop\current\btop.conf'),
        (Join-Path $UserProfile '.config\btop\btop.conf')
    )
    foreach ($p in $candidates) {
        if (Test-Path -LiteralPath $p) {
            return $p
        }
    }
    $wingetRoots = @(
        (Join-Path $LocalAppData 'Microsoft\WinGet\Packages'),
        (Join-Path $env:ProgramFiles 'WinGet\Packages')
    )
    foreach ($wingetPkgs in $wingetRoots) {
        if (-not [string]::IsNullOrWhiteSpace($wingetPkgs) -and (Test-Path -LiteralPath $wingetPkgs)) {
            $match = Get-ChildItem -LiteralPath $wingetPkgs -Directory -Filter 'aristocratos.btop4win*' -ErrorAction SilentlyContinue |
                ForEach-Object { Get-ChildItem -LiteralPath $_.FullName -Recurse -File -Filter 'btop.conf' -ErrorAction SilentlyContinue } |
                Select-Object -First 1
            if ($null -ne $match) {
                return $match.FullName
            }
        }
    }
    return $null
}

Write-Host "Exporting configs from $UserProfile to $RepoRoot ..." -ForegroundColor Cyan

# ==============================================================================
# 1. GlazeWM
# ==============================================================================
$glazeSrc = Join-Path $UserProfile '.glzr\glazewm\config.yaml'
$glazeDst = Join-Path $RepoRoot 'glazewm\config.yaml'
if (Test-Path -LiteralPath $glazeSrc) {
    $content = Read-Utf8Text -Path $glazeSrc
    $content = Replace-UserPathsSlash -Content $content
    Write-Utf8NoBom -Path $glazeDst -Content $content
    Write-Host "  [OK] GlazeWM -> glazewm\config.yaml" -ForegroundColor Green
} else {
    Write-Warning "GlazeWM config not found at $glazeSrc"
}

# ==============================================================================
# 2. YASB
# ==============================================================================
$yasbSrc = Join-Path $UserProfile '.config\yasb'
$yasbDst = Join-Path $RepoRoot 'yasb'
if (Test-Path -LiteralPath $yasbSrc) {
    Ensure-Dir -Path (Join-Path $yasbDst 'assets')
    Ensure-Dir -Path (Join-Path $yasbDst 'scripts')

    foreach ($file in @('config.yaml', 'styles.css')) {
        $srcFile = Join-Path $yasbSrc $file
        if (Test-Path -LiteralPath $srcFile) {
            $content = Read-Utf8Text -Path $srcFile
            $content = Replace-UserPathsSlash -Content $content
            Write-Utf8NoBom -Path (Join-Path $yasbDst $file) -Content $content
        }
    }

    $logoSrc = Join-Path $yasbSrc 'assets\agy_logo.png'
    if (Test-Path -LiteralPath $logoSrc) {
        Copy-Item -LiteralPath $logoSrc -Destination (Join-Path $yasbDst 'assets\agy_logo.png') -Force
    }

    $allowedScripts = @('agy_usage.py', 'agy_popup.py', 'agy_toggle.py')
    foreach ($scriptName in $allowedScripts) {
        $scriptSrc = Join-Path $yasbSrc "scripts\$scriptName"
        if (Test-Path -LiteralPath $scriptSrc) {
            Copy-Item -LiteralPath $scriptSrc -Destination (Join-Path $yasbDst "scripts\$scriptName") -Force
        }
    }

    Write-Host "  [OK] YASB -> yasb\" -ForegroundColor Green
} else {
    Write-Warning "YASB config directory not found at $yasbSrc"
}

# ==============================================================================
# 3. Flow Launcher
# ==============================================================================
$flowSrc = Join-Path $AppData 'FlowLauncher'
$flowDst = Join-Path $RepoRoot 'flow-launcher'
$excludedFlowPlugins = @(
    'Flow.GeminiActions',
    'AI Assistant for Gemini',
    'Flow.Launcher.Plugin.Todos'
)

if (Test-Path -LiteralPath $flowSrc) {
    $flowSettingsDst = Join-Path $flowDst 'Settings'
    $flowPluginsSettingsDst = Join-Path $flowSettingsDst 'Plugins'
    $flowThemesDst = Join-Path $flowDst 'Themes'

    Ensure-Dir -Path $flowSettingsDst
    Ensure-Dir -Path $flowThemesDst

    # Main Settings.json (sanitize PythonExecutablePath and any hardcoded user paths)
    $mainSettingsSrc = Join-Path $flowSrc 'Settings\Settings.json'
    if (Test-Path -LiteralPath $mainSettingsSrc) {
        $mainContent = Read-Utf8Text -Path $mainSettingsSrc
        try {
            $mainObj = $mainContent | ConvertFrom-Json
            if ($null -ne $mainObj.PluginSettings) {
                if ($mainObj.PluginSettings.PSObject.Properties['PythonExecutablePath']) {
                    $mainObj.PluginSettings.PythonExecutablePath = ''
                } else {
                    $mainObj.PluginSettings | Add-Member -MemberType NoteProperty -Name 'PythonExecutablePath' -Value ''
                }
            }
            $mainContent = $mainObj | ConvertTo-Json -Depth 20
        } catch {
            $mainContent = [regex]::Replace($mainContent, '"PythonExecutablePath"\s*:\s*"[^"]*"', '"PythonExecutablePath": ""')
        }
        $mainContent = Replace-UserPathsJson -Content $mainContent
        Write-Utf8NoBom -Path (Join-Path $flowSettingsDst 'Settings.json') -Content $mainContent
    }

    # Custom theme tb.xaml
    $themeSrc = Join-Path $flowSrc 'Themes\tb.xaml'
    if (Test-Path -LiteralPath $themeSrc) {
        Copy-Item -LiteralPath $themeSrc -Destination (Join-Path $flowThemesDst 'tb.xaml') -Force
    }

    # Safe plugin settings (clean target dir first for idempotency)
    if (Test-Path -LiteralPath $flowPluginsSettingsDst) {
        Remove-Item -LiteralPath $flowPluginsSettingsDst -Recurse -Force
    }
    Ensure-Dir -Path $flowPluginsSettingsDst

    $srcPluginSettingsRoot = Join-Path $flowSrc 'Settings\Plugins'
    if (Test-Path -LiteralPath $srcPluginSettingsRoot) {
        $pluginDirs = Get-ChildItem -LiteralPath $srcPluginSettingsRoot -Directory | Sort-Object Name
        foreach ($dir in $pluginDirs) {
            if ($excludedFlowPlugins -contains $dir.Name) {
                continue
            }

            $jsonFiles = Get-ChildItem -LiteralPath $dir.FullName -File -Filter '*.json' |
                Where-Object { $_.Name -notlike '*.bak' } |
                Sort-Object Name

            if ($jsonFiles.Count -eq 0) {
                continue
            }

            $dstPluginDir = Join-Path $flowPluginsSettingsDst $dir.Name
            Ensure-Dir -Path $dstPluginDir

            foreach ($jf in $jsonFiles) {
                $rawJson = Read-Utf8Text -Path $jf.FullName
                if ($dir.Name -eq 'Flow.Launcher.Plugin.Shell' -and $jf.Name -eq 'Settings.json') {
                    $shellObj = $rawJson | ConvertFrom-Json
                    if ($shellObj.PSObject.Properties['CommandHistory']) {
                        $shellObj.CommandHistory = New-Object PSObject
                    } else {
                        $shellObj | Add-Member -MemberType NoteProperty -Name 'CommandHistory' -Value (New-Object PSObject)
                    }
                    $rawJson = $shellObj | ConvertTo-Json -Depth 20
                } elseif ($dir.Name -eq 'Flow.Launcher.Plugin.Program' -and $jf.Name -eq 'Settings.json') {
                    $progObj = $rawJson | ConvertFrom-Json
                    if ($progObj.PSObject.Properties['LastIndexTime']) {
                        $progObj.LastIndexTime = $null
                    }
                    $rawJson = $progObj | ConvertTo-Json -Depth 20
                } elseif ($dir.Name -eq 'Flow.Launcher.Plugin.Explorer' -and $jf.Name -eq 'Settings.json') {
                    $expObj = $rawJson | ConvertFrom-Json
                    foreach ($pair in @(
                        @{ Name = 'IndexSearchEngine'; Value = 0 },
                        @{ Name = 'PathEnumerationEngine'; Value = 1 },
                        @{ Name = 'ContentSearchEngine'; Value = 1 },
                        @{ Name = 'EverythingEnabled'; Value = $true },
                        @{ Name = 'WarnWindowsSearchServiceOff'; Value = $true },
                        @{ Name = 'EverythingInstalledPath'; Value = $null }
                    )) {
                        if ($expObj.PSObject.Properties[$pair.Name]) {
                            $expObj.$($pair.Name) = $pair.Value
                        } else {
                            $expObj | Add-Member -MemberType NoteProperty -Name $pair.Name -Value $pair.Value
                        }
                    }
                    $rawJson = $expObj | ConvertTo-Json -Depth 20
                }
                $rawJson = Replace-UserPathsJson -Content $rawJson
                Write-Utf8NoBom -Path (Join-Path $dstPluginDir $jf.Name) -Content $rawJson
            }
        }
    }

    # Export installed third-party plugin manifest (plugins.json)
    $pluginsManifest = @()
    $srcPluginsDir = Join-Path $flowSrc 'Plugins'
    if (Test-Path -LiteralPath $srcPluginsDir) {
        $pluginJsonFiles = Get-ChildItem -LiteralPath $srcPluginsDir -Directory |
            ForEach-Object { Join-Path $_.FullName 'plugin.json' } |
            Where-Object { Test-Path -LiteralPath $_ }

        foreach ($pj in $pluginJsonFiles) {
            $meta = (Read-Utf8Text -Path $pj) | ConvertFrom-Json
            $pluginsManifest += [ordered]@{
                ID            = [string]$meta.ID
                Name          = [string]$meta.Name
                Version       = [string]$meta.Version
                Author        = [string]$meta.Author
                Website       = [string]$meta.Website
                ActionKeyword = [string]$meta.ActionKeyword
            }
        }
    }
    $pluginsManifest = @($pluginsManifest | Sort-Object { $_.Name }, { $_.ID })
    $pluginsJson = ConvertTo-Json -InputObject $pluginsManifest -Depth 10
    Write-Utf8NoBom -Path (Join-Path $flowDst 'plugins.json') -Content $pluginsJson

    Write-Host "  [OK] Flow Launcher -> flow-launcher\" -ForegroundColor Green
} else {
    Write-Warning "Flow Launcher directory not found at $flowSrc"
}

# ==============================================================================
# 4. Everything
# ==============================================================================
$everythingSrc = Join-Path $AppData 'Everything\Everything.ini'
$everythingDst = Join-Path $RepoRoot 'everything\Everything.ini'
if (Test-Path -LiteralPath $everythingSrc) {
    $evContent = Read-Utf8Text -Path $everythingSrc
    $scrubKeys = @(
        'ntfs_volume_guids',
        'ntfs_volume_paths',
        'ntfs_volume_roots',
        'ntfs_volume_includes',
        'ntfs_volume_load_recent_changes',
        'ntfs_volume_include_onlys',
        'ntfs_volume_monitors',
        'refs_volume_guids',
        'refs_volume_paths',
        'refs_volume_roots',
        'refs_volume_includes',
        'refs_volume_load_recent_changes',
        'refs_volume_include_onlys',
        'refs_volume_monitors',
        'etp_server_username',
        'etp_server_password',
        'http_server_username',
        'http_server_password',
        'connect_history_hosts',
        'connect_history_ports',
        'connect_history_usernames',
        'connect_history_link_types',
        'search'
    )
    foreach ($key in $scrubKeys) {
        $pattern = '(?m)^' + [regex]::Escape($key) + '=[^\r\n]*'
        $evContent = [regex]::Replace($evContent, $pattern, "$key=")
    }
    Write-Utf8NoBom -Path $everythingDst -Content $evContent
    Write-Host "  [OK] Everything -> everything\Everything.ini" -ForegroundColor Green
} else {
    Write-Warning "Everything config not found at $everythingSrc"
}

# ==============================================================================
# 5. Windhawk
# ==============================================================================
$windhawkDst = Join-Path $RepoRoot 'windhawk'
$windhawkProfilePath = 'C:\ProgramData\Windhawk\userprofile.json'
$modVersions = @{}
if (Test-Path -LiteralPath $windhawkProfilePath) {
    $whProfile = (Read-Utf8Text -Path $windhawkProfilePath) | ConvertFrom-Json
    if ($whProfile.mods) {
        foreach ($prop in $whProfile.mods.PSObject.Properties) {
            $modVersions[$prop.Name] = [string]$prop.Value.version
        }
    }
}

$hklmBase = [Microsoft.Win32.RegistryKey]::OpenBaseKey([Microsoft.Win32.RegistryHive]::LocalMachine, [Microsoft.Win32.RegistryView]::Registry64)
$modsKey = $hklmBase.OpenSubKey('SOFTWARE\Windhawk\Engine\Mods')
if ($null -ne $modsKey) {
    try {
        Ensure-Dir -Path $windhawkDst
        $exportedMods = @()
        $modNames = $modsKey.GetSubKeyNames() | Sort-Object

        foreach ($modId in $modNames) {
            $modKey = $modsKey.OpenSubKey($modId)
            if ($null -eq $modKey) { continue }
            try {
                $disabledVal = $modKey.GetValue('Disabled', 0)
                $versionVal = [string]$modKey.GetValue('Version', '')
                if ([string]::IsNullOrWhiteSpace($versionVal) -and $modVersions.ContainsKey($modId)) {
                    $versionVal = $modVersions[$modId]
                }
                $includeVal = [string]$modKey.GetValue('Include', '')
                $excludeVal = [string]$modKey.GetValue('Exclude', '')
                $archVal = [string]$modKey.GetValue('Architecture', '')
                $includeCustomVal = [string]$modKey.GetValue('IncludeCustom', '')
                $excludeCustomVal = [string]$modKey.GetValue('ExcludeCustom', '')
                $includeExcludeCustomOnlyVal = [int]$modKey.GetValue('IncludeExcludeCustomOnly', 0)
                $patternsCriticalVal = [int]$modKey.GetValue('PatternsMatchCriticalSystemProcesses', 0)

                $settingsList = @()
                $settingsKey = $modKey.OpenSubKey('Settings')
                if ($null -ne $settingsKey) {
                    try {
                        $valNames = $settingsKey.GetValueNames() | Sort-Object
                        foreach ($vName in $valNames) {
                            $vKind = $settingsKey.GetValueKind($vName).ToString()
                            $vData = $settingsKey.GetValue($vName)
                            if ($vKind -eq 'DWord') {
                                $vData = [int]$vData
                            } elseif ($vKind -eq 'QWord') {
                                $vData = [long]$vData
                            } elseif ($vKind -eq 'String' -or $vKind -eq 'ExpandString') {
                                $vData = [string]$vData
                            }
                            $settingsList += [ordered]@{
                                name  = [string]$vName
                                kind  = $vKind
                                value = $vData
                            }
                        }
                    } finally {
                        $settingsKey.Close()
                    }
                }

                $exportedMods += [ordered]@{
                    id                                   = [string]$modId
                    version                              = $versionVal
                    disabled                             = [int]$disabledVal
                    include                              = $includeVal
                    exclude                              = $excludeVal
                    architecture                         = $archVal
                    includeCustom                        = $includeCustomVal
                    excludeCustom                        = $excludeCustomVal
                    includeExcludeCustomOnly             = $includeExcludeCustomOnlyVal
                    patternsMatchCriticalSystemProcesses = $patternsCriticalVal
                    settings                             = @($settingsList)
                }
            } finally {
                $modKey.Close()
            }
        }

        $modsJson = ConvertTo-Json -InputObject @($exportedMods) -Depth 10
        Write-Utf8NoBom -Path (Join-Path $windhawkDst 'mods.json') -Content $modsJson
        Write-Host "  [OK] Windhawk ($($exportedMods.Count) mods) -> windhawk\mods.json" -ForegroundColor Green
    } finally {
        $modsKey.Close()
        $hklmBase.Close()
    }
} else {
    $hklmBase.Close()
    Write-Warning 'Windhawk registry key HKLM:\SOFTWARE\Windhawk\Engine\Mods not found.'
}

# ==============================================================================
# 6. Spicetify
# ==============================================================================
$spicetifySrc = Join-Path $AppData 'spicetify'
$spicetifyDst = Join-Path $RepoRoot 'spicetify'
if (Test-Path -LiteralPath $spicetifySrc) {
    Ensure-Dir -Path $spicetifyDst

    $iniSrc = Join-Path $spicetifySrc 'config-xpui.ini'
    if (Test-Path -LiteralPath $iniSrc) {
        $iniContent = Read-Utf8Text -Path $iniSrc
        $iniContent = Replace-AppDataPaths -Content $iniContent
        if (Test-Path -LiteralPath (Join-Path $spicetifySrc 'Themes\Hazy')) {
            $iniContent = [regex]::Replace($iniContent, '(?m)^current_theme\s*=\s*(marketplace)?\s*$', 'current_theme          = Hazy')
        }
        $iniContent = [regex]::Replace($iniContent, '(?m)^version\s*=.*$', 'version = ')
        $iniContent = [regex]::Replace($iniContent, '(?m)^with\s*=.*$', 'with    = ')
        Write-Utf8NoBom -Path (Join-Path $spicetifyDst 'config-xpui.ini') -Content $iniContent
    }

    $hazySrc = Join-Path $spicetifySrc 'Themes\Hazy'
    $hazyDst = Join-Path $spicetifyDst 'Themes\Hazy'
    if (Test-Path -LiteralPath $hazySrc) {
        Ensure-Dir -Path $hazyDst
        foreach ($themeFile in @('color.ini', 'theme.js', 'user.css')) {
            $tfSrc = Join-Path $hazySrc $themeFile
            if (Test-Path -LiteralPath $tfSrc) {
                Copy-Item -LiteralPath $tfSrc -Destination (Join-Path $hazyDst $themeFile) -Force
            }
        }
    }

    Write-Host "  [OK] Spicetify -> spicetify\" -ForegroundColor Green
} else {
    Write-Warning "Spicetify directory not found at $spicetifySrc"
}

# ==============================================================================
# 7. Wallpapers (compressed in-repo JPEGs: max 2560px, quality 88)
# ==============================================================================
$wpSrc = Join-Path $UserProfile 'Wallpapers'
$wpDst = Join-Path $RepoRoot 'wallpapers'
$imageExtensions = @('.png', '.jpg', '.jpeg', '.webp', '.gif', '.bmp', '.avif')
$maxDim = 2560
$jpegQuality = [long]88

if (Test-Path -LiteralPath $wpSrc) {
    Ensure-Dir -Path $wpDst
    Add-Type -AssemblyName System.Drawing

    $jpegCodec = [System.Drawing.Imaging.ImageCodecInfo]::GetImageEncoders() |
        Where-Object { $_.MimeType -eq 'image/jpeg' } |
        Select-Object -First 1
    $encParams = New-Object System.Drawing.Imaging.EncoderParameters(1)
    $encParams.Param[0] = New-Object System.Drawing.Imaging.EncoderParameter(
        [System.Drawing.Imaging.Encoder]::Quality,
        $jpegQuality
    )
    $ffmpegCmd = Get-Command ffmpeg.exe -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1

    $wpFiles = @(Get-ChildItem -LiteralPath $wpSrc -File |
        Where-Object { $imageExtensions -contains $_.Extension.ToLowerInvariant() } |
        Sort-Object Name)

    # Compute unique destination names (disambiguate stem collisions like wallpaper (10).jpg vs .png)
    $stemGroups = @{}
    foreach ($wp in $wpFiles) {
        $stem = [System.IO.Path]::GetFileNameWithoutExtension($wp.Name)
        $stemKey = $stem.ToLowerInvariant()
        if (-not $stemGroups.ContainsKey($stemKey)) {
            $stemGroups[$stemKey] = New-Object System.Collections.Generic.List[object]
        }
        [void]$stemGroups[$stemKey].Add($wp)
    }

    $targets = New-Object System.Collections.Generic.List[object]
    $validNames = @{}
    foreach ($wp in $wpFiles) {
        $stem = [System.IO.Path]::GetFileNameWithoutExtension($wp.Name)
        $ext = $wp.Extension.ToLowerInvariant().TrimStart('.')
        $group = $stemGroups[$stem.ToLowerInvariant()]
        if ($group.Count -gt 1 -and $ext -ne 'jpg') {
            $outName = "${stem}-${ext}.jpg"
        } else {
            $outName = "${stem}.jpg"
        }
        $validNames[$outName.ToLowerInvariant()] = $true
        [void]$targets.Add([PSCustomObject]@{ Source = $wp; OutName = $outName; Ext = $ext })
    }

    # Remove stale files no longer in ~/Wallpapers
    $existingDst = @(Get-ChildItem -LiteralPath $wpDst -File -ErrorAction SilentlyContinue)
    foreach ($ef in $existingDst) {
        if (-not $validNames.ContainsKey($ef.Name.ToLowerInvariant())) {
            Remove-Item -LiteralPath $ef.FullName -Force
        }
    }

    $encodedCount = 0
    $skippedCount = 0
    $failedCount = 0

    foreach ($t in $targets) {
        $src = $t.Source
        $dstPath = Join-Path $wpDst $t.OutName
        if (Test-Path -LiteralPath $dstPath) {
            $dstInfo = Get-Item -LiteralPath $dstPath
            if ($dstInfo.Length -gt 0 -and $dstInfo.LastWriteTimeUtc -ge $src.LastWriteTimeUtc) {
                $skippedCount++
                continue
            }
        }

        $converted = $false
        if ($t.Ext -ne 'avif' -and $t.Ext -ne 'webp') {
            try {
                $img = [System.Drawing.Image]::FromFile($src.FullName)
                try {
                    $ow = $img.Width
                    $oh = $img.Height
                    if ($ow -gt $maxDim -or $oh -gt $maxDim) {
                        $scale = [Math]::Min($maxDim / [double]$ow, $maxDim / [double]$oh)
                        $nw = [Math]::Max(1, [int][Math]::Round($ow * $scale))
                        $nh = [Math]::Max(1, [int][Math]::Round($oh * $scale))
                    } else {
                        $nw = $ow
                        $nh = $oh
                    }
                    $bmp = New-Object System.Drawing.Bitmap($nw, $nh, [System.Drawing.Imaging.PixelFormat]::Format24bppRgb)
                    try {
                        $g = [System.Drawing.Graphics]::FromImage($bmp)
                        try {
                            $g.Clear([System.Drawing.Color]::Black)
                            $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
                            $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::HighQuality
                            $g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
                            $g.CompositingQuality = [System.Drawing.Drawing2D.CompositingQuality]::HighQuality
                            $g.DrawImage($img, 0, 0, $nw, $nh)
                        } finally {
                            $g.Dispose()
                        }
                        $bmp.Save($dstPath, $jpegCodec, $encParams)
                        $converted = $true
                    } finally {
                        $bmp.Dispose()
                    }
                } finally {
                    $img.Dispose()
                }
            } catch {
                $converted = $false
            }
        }

        if (-not $converted -and $null -ne $ffmpegCmd) {
            $scaleFilter = "scale='min($maxDim,iw)':'min($maxDim,ih)':force_original_aspect_ratio=decrease"
            $prevEap = $ErrorActionPreference
            $ErrorActionPreference = 'Continue'
            try {
                & $ffmpegCmd.Source -y -v error -i $src.FullName -frames:v 1 -vf $scaleFilter -q:v 3 $dstPath
                if ($LASTEXITCODE -eq 0 -and (Test-Path -LiteralPath $dstPath) -and (Get-Item -LiteralPath $dstPath).Length -gt 0) {
                    $converted = $true
                }
            } finally {
                $ErrorActionPreference = $prevEap
            }
        }

        if ($converted) {
            $encodedCount++
        } else {
            Write-Warning "Could not compress wallpaper: $($src.Name)"
            $failedCount++
        }
    }

    $encParams.Dispose()

    $outFiles = @(Get-ChildItem -LiteralPath $wpDst -File -ErrorAction SilentlyContinue)
    $totalBytes = ($outFiles | Measure-Object -Property Length -Sum).Sum
    if ($null -eq $totalBytes) { $totalBytes = 0L }
    $totalMb = [Math]::Round($totalBytes / 1MB, 1)
    Write-Host "  [OK] Wallpapers ($($outFiles.Count) files, $totalMb MB compressed; $encodedCount updated, $skippedCount cached) -> wallpapers\" -ForegroundColor Green
    if ($failedCount -gt 0) {
        Write-Warning "$failedCount wallpaper(s) failed to compress."
    }
} else {
    Write-Warning "Wallpapers directory not found at $wpSrc"
}

# ==============================================================================
# 8. PowerShell + Oh My Posh
# ==============================================================================
$psDstDir = Join-Path $RepoRoot 'powershell'
$psProfileSrc = Join-Path $UserProfile 'Documents\PowerShell\Microsoft.PowerShell_profile.ps1'
$ompThemeSrc = Join-Path $UserProfile 'tokyonight_storm.omp.json'
$exportedPsCount = 0

if (Test-Path -LiteralPath $psProfileSrc) {
    Ensure-Dir -Path $psDstDir
    Write-Utf8NoBom -Path (Join-Path $psDstDir 'Microsoft.PowerShell_profile.ps1') -Content (Read-Utf8Text -Path $psProfileSrc)
    $exportedPsCount++
}
if (Test-Path -LiteralPath $ompThemeSrc) {
    Ensure-Dir -Path $psDstDir
    Write-Utf8NoBom -Path (Join-Path $psDstDir 'tokyonight_storm.omp.json') -Content (Read-Utf8Text -Path $ompThemeSrc)
    $exportedPsCount++
}
if ($exportedPsCount -gt 0) {
    Write-Host "  [OK] PowerShell + Oh My Posh -> powershell\" -ForegroundColor Green
} else {
    Write-Warning "PowerShell profile / Oh My Posh theme not found."
}

# ==============================================================================
# 9. Windows Terminal
# ==============================================================================
$wtSrc = Join-Path $LocalAppData 'Packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe\LocalState\settings.json'
$wtDst = Join-Path $RepoRoot 'windows-terminal\settings.json'
if (Test-Path -LiteralPath $wtSrc) {
    $wtContent = Read-Utf8Text -Path $wtSrc
    $wtContent = Replace-UserPathsJson -Content $wtContent
    Write-Utf8NoBom -Path $wtDst -Content $wtContent
    Write-Host "  [OK] Windows Terminal -> windows-terminal\settings.json" -ForegroundColor Green
} else {
    Write-Warning "Windows Terminal settings not found at $wtSrc"
}

# ==============================================================================
# 10. Zen Browser (customizations only - no pins, tabs, or personal data)
# ==============================================================================
$zenProfile = Find-ZenProfileDir
$zenDst = Join-Path $RepoRoot 'zen'
if ($null -ne $zenProfile -and (Test-Path -LiteralPath $zenProfile)) {
    if (Test-Path -LiteralPath $zenDst) {
        Remove-Item -LiteralPath $zenDst -Recurse -Force
    }
    Ensure-Dir -Path $zenDst

    $userJsSrc = Join-Path $zenProfile 'user.js'
    if (Test-Path -LiteralPath $userJsSrc) {
        $userJsContent = Read-Utf8Text -Path $userJsSrc
        $userJsContent = [regex]::Replace($userJsContent, '(?i)\(old [^\)]*user path\)', '(old user path)')
        Write-Utf8NoBom -Path (Join-Path $zenDst 'user.js') -Content $userJsContent
    }

    $activeModIds = @()
    $themesJsonSrc = Join-Path $zenProfile 'zen-themes.json'
    if (Test-Path -LiteralPath $themesJsonSrc) {
        $themesObj = (Read-Utf8Text -Path $themesJsonSrc) | ConvertFrom-Json
        if ($null -ne $themesObj) {
            $activeModIds = @($themesObj.PSObject.Properties | ForEach-Object { $_.Name })
            $prettyThemes = $themesObj | ConvertTo-Json -Depth 20
            Write-Utf8NoBom -Path (Join-Path $zenDst 'zen-themes.json') -Content $prettyThemes
        }
    }

    $keysSrc = Join-Path $zenProfile 'customKeys.json'
    if (Test-Path -LiteralPath $keysSrc) {
        $keysObj = (Read-Utf8Text -Path $keysSrc) | ConvertFrom-Json
        $prettyKeys = $keysObj | ConvertTo-Json -Depth 20
        Write-Utf8NoBom -Path (Join-Path $zenDst 'customKeys.json') -Content $prettyKeys
    }

    $chromeSrc = Join-Path $zenProfile 'chrome'
    $chromeDst = Join-Path $zenDst 'chrome'
    if (Test-Path -LiteralPath $chromeSrc) {
        Ensure-Dir -Path $chromeDst

        $themesCssSrc = Join-Path $chromeSrc 'zen-themes.css'
        if (Test-Path -LiteralPath $themesCssSrc) {
            $cssContent = Read-Utf8Text -Path $themesCssSrc
            $cssContent = [regex]::Replace($cssContent, '(?m)^\* FILE GENERATED AT:[^\r\n]*', '* FILE GENERATED AT: (sanitized)')
            Write-Utf8NoBom -Path (Join-Path $chromeDst 'zen-themes.css') -Content $cssContent
        }

        foreach ($extraCss in @('userChrome.css', 'userContent.css')) {
            $extraSrc = Join-Path $chromeSrc $extraCss
            if (Test-Path -LiteralPath $extraSrc) {
                Write-Utf8NoBom -Path (Join-Path $chromeDst $extraCss) -Content (Read-Utf8Text -Path $extraSrc)
            }
        }

        $modsSrcRoot = Join-Path $chromeSrc 'zen-themes'
        if ((Test-Path -LiteralPath $modsSrcRoot) -and $activeModIds.Count -gt 0) {
            $modsDstRoot = Join-Path $chromeDst 'zen-themes'
            Ensure-Dir -Path $modsDstRoot
            foreach ($modId in $activeModIds) {
                $modSrcDir = Join-Path $modsSrcRoot $modId
                if (Test-Path -LiteralPath $modSrcDir) {
                    $modDstDir = Join-Path $modsDstRoot $modId
                    Ensure-Dir -Path $modDstDir
                    foreach ($entry in @(Get-ChildItem -LiteralPath $modSrcDir -Force -ErrorAction SilentlyContinue)) {
                        Copy-Item -LiteralPath $entry.FullName -Destination $modDstDir -Recurse -Force
                    }
                }
            }
        }
    }

    $prefsSrc = Join-Path $zenProfile 'prefs.js'
    if (Test-Path -LiteralPath $prefsSrc) {
        $allowPattern = '^user_pref\("(mod\.|uc\.|theme\.|toolkit\.legacyUserProfileCustomizations\.stylesheets|sidebar\.visibility|zen\.view\.|zen\.urlbar\.|zen\.tabs\.|zen\.tab-unloader\.|zen\.themes\.|zen\.glance\.|zen\.keyboard\.|zen\.swipe\.|zen\.workspaces\.continue-where-left-off|zen\.workspaces\.show-workspace-indicator|zen\.library\.hidden-tabs|zen\.library\.media\.enabled)'
        $safePrefs = @(Get-Content -LiteralPath $prefsSrc -Encoding UTF8 |
            Where-Object { $_ -match $allowPattern } |
            Sort-Object)
        $prefsHeader = @(
            '// Auto-exported Zen UI & Mod preferences (no pins, workspaces, or personal data)'
            ''
        )
        Write-Utf8NoBom -Path (Join-Path $zenDst 'zen-prefs.js') -Content (($prefsHeader + $safePrefs) -join "`r`n")
    }

    Write-Host "  [OK] Zen Browser (customizations only, $($activeModIds.Count) mods) -> zen\" -ForegroundColor Green
} else {
    Write-Warning "Zen Browser profile not found."
}

# ==============================================================================
# 11. Fastfetch
# ==============================================================================
$ffSrcDir = Join-Path $UserProfile '.config\fastfetch'
$ffDstDir = Join-Path $RepoRoot 'fastfetch'
if (Test-Path -LiteralPath $ffSrcDir) {
    $ffExported = 0
    foreach ($ffFile in @('config.jsonc', 'pond-butterfly.txt', 'pond-butterfly.sixel', 'pond-butterfly-sm.sixel')) {
        $srcFile = Join-Path $ffSrcDir $ffFile
        if (Test-Path -LiteralPath $srcFile) {
            Ensure-Dir -Path $ffDstDir
            Write-Utf8NoBom -Path (Join-Path $ffDstDir $ffFile) -Content (Read-Utf8Text -Path $srcFile)
            $ffExported++
        }
    }
    foreach ($ffBin in @('pond-butterfly.png')) {
        $srcFile = Join-Path $ffSrcDir $ffBin
        if (Test-Path -LiteralPath $srcFile) {
            Ensure-Dir -Path $ffDstDir
            Copy-Item -LiteralPath $srcFile -Destination (Join-Path $ffDstDir $ffBin) -Force
            $ffExported++
        }
    }
    if ($ffExported -gt 0) {
        Write-Host "  [OK] Fastfetch ($ffExported files) -> fastfetch\" -ForegroundColor Green
    } else {
        Write-Warning "No Fastfetch config files found in $ffSrcDir"
    }
} else {
    Write-Warning "Fastfetch config directory not found at $ffSrcDir"
}

# ==============================================================================
# 12. btop
# ==============================================================================
$btopSrc = Find-BtopConfigFile
$btopDst = Join-Path $RepoRoot 'btop\btop.conf'
if ($null -ne $btopSrc -and (Test-Path -LiteralPath $btopSrc)) {
    Write-Utf8NoBom -Path $btopDst -Content (Read-Utf8Text -Path $btopSrc)
    Write-Host "  [OK] btop -> btop\btop.conf" -ForegroundColor Green
} else {
    Write-Warning "btop.conf not found."
}

Write-Host "Export complete." -ForegroundColor Cyan
