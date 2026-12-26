<#
.SYNOPSIS
    Exports local Windows desktop configs into this dotfiles repository.
.DESCRIPTION
    Copies and sanitizes GlazeWM, YASB, Flow Launcher, Everything, Windhawk, Spicetify,
    and Wallpapers from the current user profile into the repository directory.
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

    $pythonwPattern = '(?i)' + [regex]::Escape($UserProfileSlash) + '/AppData/Local/Python/bin/pythonw\.exe'
    $result = [regex]::Replace($Content, $pythonwPattern, '{{PYTHONW_PATH}}')

    $genericPythonwPattern = '(?i)[A-Za-z]:/Users/[^/\s"''`]+/AppData/Local/Python/bin/pythonw\.exe'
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

    # Main Settings.json
    $mainSettingsSrc = Join-Path $flowSrc 'Settings\Settings.json'
    if (Test-Path -LiteralPath $mainSettingsSrc) {
        $mainContent = Read-Utf8Text -Path $mainSettingsSrc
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

$modsKey = [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey('SOFTWARE\Windhawk\Engine\Mods')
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
                $versionVal = ''
                if ($modVersions.ContainsKey($modId)) {
                    $versionVal = $modVersions[$modId]
                }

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
                    id       = [string]$modId
                    version  = $versionVal
                    disabled = [int]$disabledVal
                    settings = @($settingsList)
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
    }
} else {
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
# 7. Wallpapers
# ==============================================================================
$wpSrc = Join-Path $UserProfile 'Wallpapers'
$wpDst = Join-Path $RepoRoot 'wallpapers'
$imageExtensions = @('.png', '.jpg', '.jpeg', '.webp', '.gif', '.bmp')

if (Test-Path -LiteralPath $wpSrc) {
    if (Test-Path -LiteralPath $wpDst) {
        Remove-Item -LiteralPath $wpDst -Recurse -Force
    }
    Ensure-Dir -Path $wpDst

    $wpFiles = Get-ChildItem -LiteralPath $wpSrc -File |
        Where-Object { $imageExtensions -contains $_.Extension.ToLowerInvariant() } |
        Sort-Object Name

    foreach ($wp in $wpFiles) {
        Copy-Item -LiteralPath $wp.FullName -Destination (Join-Path $wpDst $wp.Name) -Force
    }

    Write-Host "  [OK] Wallpapers ($($wpFiles.Count) files) -> wallpapers\" -ForegroundColor Green
} else {
    Write-Warning "Wallpapers directory not found at $wpSrc"
}

Write-Host "Export complete." -ForegroundColor Cyan
