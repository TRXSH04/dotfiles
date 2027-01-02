# Declarative component registry for TRXSH04 dotfiles (pure ASCII, no BOM).
# Compatible with Windows PowerShell 5.1 and PowerShell 7+.

function Get-DotfilesComponents {
    return @(
        [PSCustomObject]@{
            Key            = 'glazewm'
            Name           = 'GlazeWM'
            Category       = 'Desktop & Launcher'
            Tag            = ''
            Summary        = 'Tiling window manager + GlazeTiler auto-tiling'
            Downloads      = @('GlazeWM', 'Rustup + GlazeTiler (cargo)', 'JetBrainsMono Nerd Font')
            Configs        = '~/.glzr/glazewm/config.yaml'
            InstalledState = 'new'
            Selected       = $true
        },
        [PSCustomObject]@{
            Key            = 'yasb'
            Name           = 'YASB'
            Category       = 'Desktop & Launcher'
            Tag            = ''
            Summary        = 'Top status bar with workspaces, clock, audio & widgets'
            Downloads      = @('YASB', 'Python 3.13 + PyQt6 (pip)', 'JetBrainsMono Nerd Font')
            Configs        = '~/.config/yasb/ (auto-hides agy_usage if no Antigravity)'
            InstalledState = 'new'
            Selected       = $true
        },
        [PSCustomObject]@{
            Key            = 'flow-launcher'
            Name           = 'Flow Launcher'
            Category       = 'Desktop & Launcher'
            Tag            = ''
            Summary        = 'Spotlight-style launcher wired to Everything search'
            Downloads      = @('Flow Launcher', 'Everything', 'JetBrainsMono Nerd Font')
            Configs        = 'Settings, tb.xaml theme, 5 plugins auto-installed'
            InstalledState = 'new'
            Selected       = $true
        },
        [PSCustomObject]@{
            Key            = 'everything'
            Name           = 'Everything'
            Category       = 'Desktop & Launcher'
            Tag            = ''
            Summary        = 'Instant NTFS file search backend for Flow Launcher'
            Downloads      = @('Everything')
            Configs        = 'Everything.ini + background startup & service'
            InstalledState = 'new'
            Selected       = $true
        },
        [PSCustomObject]@{
            Key            = 'windhawk'
            Name           = 'Windhawk'
            Category       = 'Desktop & Launcher'
            Tag            = '[UAC prompt]'
            Summary        = '9 Windows 11 UI mods (taskbar, explorer, settings, menu)'
            Downloads      = @('Windhawk')
            Configs        = '9 precompiled mods + HKLM settings (auto-installed)'
            InstalledState = 'new'
            Selected       = $true
        },
        [PSCustomObject]@{
            Key            = 'wallpapers'
            Name           = 'Wallpapers'
            Category       = 'Desktop & Launcher'
            Tag            = ''
            Summary        = 'Copies curated compressed wallpapers to ~/Wallpapers'
            Downloads      = @()
            Configs        = 'Compressed wallpapers -> ~/Wallpapers'
            InstalledState = 'new'
            Selected       = $true
        },
        [PSCustomObject]@{
            Key            = 'powershell'
            Name           = 'PowerShell 7 + Oh My Posh'
            Category       = 'Terminal & Shell'
            Tag            = ''
            Summary        = 'Modern PS7 shell with Liquid Glass prompt, eza, zoxide, fd, bat & fzf'
            Downloads      = @('PowerShell 7', 'Oh My Posh', 'eza', 'fzf', 'zoxide', 'fd', 'bat', 'PSFzf (module)', 'JetBrainsMono Nerd Font')
            Configs        = 'Guarded PS7 profile, OMP theme, regenerated .omp.ps1'
            InstalledState = 'new'
            Selected       = $true
        },
        [PSCustomObject]@{
            Key            = 'windows-terminal'
            Name           = 'Windows Terminal'
            Category       = 'Terminal & Shell'
            Tag            = ''
            Summary        = 'Liquid Glass colors, acrylic blur & Nerd Font'
            Downloads      = @('Windows Terminal', 'JetBrainsMono Nerd Font')
            Configs        = 'Windows Terminal settings.json (auto-detects pwsh.exe)'
            InstalledState = 'new'
            Selected       = $true
        },
        [PSCustomObject]@{
            Key            = 'fastfetch'
            Name           = 'Fastfetch'
            Category       = 'Terminal & Shell'
            Tag            = ''
            Summary        = 'Pond butterfly system summary (Sixel art, GlazeWM + aligned layout)'
            Downloads      = @('Fastfetch', 'JetBrainsMono Nerd Font')
            Configs        = '~/.config/fastfetch/ (config.jsonc + sixel/png/braille)'
            InstalledState = 'new'
            Selected       = $true
        },
        [PSCustomObject]@{
            Key            = 'btop'
            Name           = 'btop'
            Category       = 'Terminal & Shell'
            Tag            = ''
            Summary        = 'Terminal-themed system monitor with Braille graphs'
            Downloads      = @('btop4win-LHM (GitHub)', 'JetBrainsMono Nerd Font')
            Configs        = 'btop.conf (TTY theme, transparent, rounded corners)'
            InstalledState = 'new'
            Selected       = $true
        },
        [PSCustomObject]@{
            Key            = 'spicetify'
            Name           = 'Spicetify'
            Category       = 'Apps & Extras'
            Tag            = ''
            Summary        = 'Spotify Hazy theme + Marketplace (website .exe only)'
            Downloads      = @('Spotify (website .exe)', 'Spicetify CLI + Marketplace')
            Configs        = 'config-xpui.ini (preserves backup) + Hazy theme'
            InstalledState = 'new'
            Selected       = $true
        },
        [PSCustomObject]@{
            Key            = 'zen'
            Name           = 'Zen Browser'
            Category       = 'Apps & Extras'
            Tag            = '[optional]'
            Summary        = '10 Zen Mods, shortcuts & UI prefs (no pins or history)'
            Downloads      = @('Zen Browser')
            Configs        = 'zen-themes.json, customKeys.json, chrome/, user.js'
            InstalledState = 'new'
            Selected       = $false
        },
        [PSCustomObject]@{
            Key            = 'antigravity'
            Name           = 'Google Antigravity'
            Category       = 'Apps & Extras'
            Tag            = '[optional]'
            Summary        = 'Installs Antigravity + custom theme plugins (powers YASB quota widget)'
            Downloads      = @('Google Antigravity')
            Configs        = '~/.gemini/config/plugins/ (Liquid Glass Studio theme plugin)'
            InstalledState = 'new'
            Selected       = $false
        },
        [PSCustomObject]@{
            Key            = 'argus'
            Name           = 'Argus (Task Manager)'
            Category       = 'Apps & Extras'
            Tag            = '[optional]'
            Summary        = 'Modern Rust Task Manager replacement'
            Downloads      = @('Argus')
            Configs        = 'App install only'
            InstalledState = 'new'
            Selected       = $false
        },
        [PSCustomObject]@{
            Key            = 'zapfast'
            Name           = 'ZapFast (WhatsApp)'
            Category       = 'Apps & Extras'
            Tag            = '[optional]'
            Summary        = 'Lightweight native Rust WhatsApp desktop client'
            Downloads      = @('ZapFast (GitHub MSI)')
            Configs        = 'App install only'
            InstalledState = 'new'
            Selected       = $false
        },
        [PSCustomObject]@{
            Key            = 'taskbar'
            Name           = 'Clean Taskbar'
            Category       = 'Apps & Extras'
            Tag            = '[optional]'
            Summary        = 'Unpins taskbar apps & hides Widgets/Chat/Task View'
            Downloads      = @()
            Configs        = 'Backs up pins & Taskband.reg before clearing'
            InstalledState = 'action'
            Selected       = $false
        },
        [PSCustomObject]@{
            Key            = 'ui-tweaks'
            Name           = 'Windows UI Tweaks'
            Category       = 'Apps & Extras'
            Tag            = '[optional]'
            Summary        = 'Dark Mode, file extensions, Snap Assist & Bing search off'
            Downloads      = @()
            Configs        = 'Snapshots HKCU keys so -Rollback restores them'
            InstalledState = 'action'
            Selected       = $false
        }
    )
}

function Get-ValidComponentKeys {
    return @(Get-DotfilesComponents | ForEach-Object { [string]$_.Key })
}

function Get-EffectiveItemDownloads {
    param(
        [Parameter(Mandatory = $true)][object]$Item,
        [Parameter(Mandatory = $true)][array]$Items
    )
    $raw = @($Item.Downloads)
    if ($Item.Key -ne 'yasb') { return $raw }
    $agyItem = $Items | Where-Object { $_.Key -eq 'antigravity' } | Select-Object -First 1
    $agyWanted = ($null -ne $agyItem) -and (
        ([bool]$agyItem.Selected) -or
        ($agyItem.PSObject.Properties['InstalledState'] -and ($agyItem.InstalledState -eq 'installed'))
    )
    if ($agyWanted) { return $raw }
    return @($raw | Where-Object { $_ -ne 'Python 3.13 + PyQt6 (pip)' })
}

function Get-SelectedDownloadsList {
    param(
        [Parameter(Mandatory = $true)][array]$Items,
        [Parameter(Mandatory = $true)][bool]$IncludeApps
    )
    $result = New-Object System.Collections.Generic.List[string]
    if (-not $IncludeApps) {
        return @()
    }
    foreach ($item in $Items) {
        if (-not $item.Selected) { continue }
        foreach ($dl in @(Get-EffectiveItemDownloads -Item $item -Items $Items)) {
            if (-not [string]::IsNullOrWhiteSpace($dl) -and -not $result.Contains($dl)) {
                [void]$result.Add($dl)
            }
        }
    }
    return $result.ToArray()
}

function Test-ComponentInstalledQuick {
    param([Parameter(Mandatory = $true)][string]$Key)
    switch ($Key) {
        'glazewm' {
            if ((Test-Path -LiteralPath (Join-Path $env:ProgramFiles 'glzr.io\GlazeWM\glazewm.exe')) -or ($null -ne (Get-Command glazewm.exe -ErrorAction SilentlyContinue))) { return 'installed' }
            return 'new'
        }
        'yasb' {
            if ((Test-Path -LiteralPath (Join-Path $env:ProgramFiles 'YASB\yasb.exe')) -or ($null -ne (Get-Command yasb.exe -ErrorAction SilentlyContinue))) { return 'installed' }
            return 'new'
        }
        'flow-launcher' {
            if ($null -ne (Find-FlowLauncherExe)) { return 'installed' }
            return 'new'
        }
        'everything' {
            if ($null -ne (Find-EverythingExe)) { return 'installed' }
            return 'new'
        }
        'windhawk' {
            if (Test-Path -LiteralPath (Join-Path $env:ProgramFiles 'Windhawk\windhawk.exe')) { return 'installed' }
            return 'new'
        }
        'wallpapers' {
            $wpDir = Join-Path $UserProfile 'Wallpapers'
            if ((Test-Path -LiteralPath $wpDir) -and (@(Get-ChildItem -LiteralPath $wpDir -File -ErrorAction SilentlyContinue).Count -gt 0)) { return 'installed' }
            return 'new'
        }
        'powershell' {
            if ($null -ne (Find-PwshExe)) { return 'installed' }
            return 'new'
        }
        'windows-terminal' {
            $wtDir = Join-Path $env:LOCALAPPDATA 'Packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe\LocalState'
            if ((Test-Path -LiteralPath $wtDir) -or ($null -ne (Get-Command wt.exe -ErrorAction SilentlyContinue))) { return 'installed' }
            return 'new'
        }
        'fastfetch' {
            if ($null -ne (Get-Command fastfetch.exe -ErrorAction SilentlyContinue)) { return 'installed' }
            return 'new'
        }
        'btop' {
            if ($null -ne (Find-BtopConfigDir)) { return 'installed' }
            return 'new'
        }
        'spicetify' {
            $spOk = ($null -ne (Find-SpicetifyExe)) -and
                    (Test-Path -LiteralPath (Join-Path $AppData 'Spotify\Spotify.exe')) -and
                    (Test-Path -LiteralPath (Join-Path $AppData 'spicetify\CustomApps\marketplace\manifest.json')) -and
                    (Test-Path -LiteralPath (Join-Path $AppData 'spicetify\Themes\Hazy\user.css'))
            if ($spOk) { return 'installed' }
            return 'new'
        }
        'zen' {
            if ($null -ne (Find-ZenExe)) { return 'installed' }
            return 'new'
        }
        'antigravity' {
            if (Test-AntigravityInstalled) { return 'installed' }
            return 'new'
        }
        'argus' {
            if ((Test-Path -LiteralPath (Join-Path $env:LOCALAPPDATA 'Programs\Argus\argus.exe')) -or (Test-Path -LiteralPath (Join-Path $env:ProgramFiles 'Argus\argus.exe')) -or ($null -ne (Get-Command argus.exe -ErrorAction SilentlyContinue))) { return 'installed' }
            return 'new'
        }
        'zapfast' {
            if (Test-ZapFastInstalled) { return 'installed' }
            return 'new'
        }
        'taskbar' {
            return 'action'
        }
        'ui-tweaks' {
            return 'action'
        }
    }
    return 'new'
}

function Get-ComponentDependencyHint {
    param(
        [Parameter(Mandatory = $true)][object]$Item,
        [Parameter(Mandatory = $true)][array]$Items,
        [Parameter(Mandatory = $true)][bool]$IncludeApps
    )
    $isSel = @{}
    foreach ($it in $Items) { $isSel[$it.Key] = [bool]$it.Selected }

    switch ($Item.Key) {
        'windows-terminal' {
            if (-not $isSel['powershell'] -and ($null -eq (Find-PwshExe))) {
                return 'Note: PowerShell 7 is OFF -- Terminal will default to Windows PowerShell.'
            }
        }
        'yasb' {
            if (-not $isSel['antigravity'] -and -not (Test-AntigravityInstalled)) {
                return 'Note: Antigravity is OFF -- YASB will hide the agy_usage widget cleanly.'
            }
        }
        'spicetify' {
            if (Test-IsAdmin) {
                return 'Note: Admin terminal -- Spicetify install/apply deferred to non-Admin.'
            }
        }
        'flow-launcher' {
            if (-not $isSel['everything'] -and $IncludeApps) {
                return 'Note: Everything will still be installed as Flow Launcher search backend.'
            }
        }
        'windhawk' {
            if (-not (Test-IsAdmin)) {
                return 'Note: Shows 1 UAC prompt to install precompiled mods & restart service.'
            }
        }
        'zen' {
            if ($null -eq (Find-ZenProfileDir)) {
                return 'Note: Open Zen once first so it creates a profile before deploying mods.'
            }
        }
        'taskbar' {
            return 'Note: Backs up pins first; Windows 11 may require toggling Widgets manually.'
        }
        'ui-tweaks' {
            return 'Note: Dark Mode, file extensions, Snap Assist off (fits GlazeWM), Bing search off.'
        }
    }
    return ''
}
