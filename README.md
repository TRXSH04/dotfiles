# Windows Dotfiles (`TRXSH04/dotfiles`)

Personal Windows desktop rice configuration with an interactive one-command installer and a re-sync exporter.

## Quick Start

Run this in PowerShell on any Windows 10/11 machine (run as **Administrator** if you also want to restore Windhawk registry settings):

```powershell
irm https://raw.githubusercontent.com/TRXSH04/dotfiles/main/install.ps1 | iex
```

Or clone locally and run:

```powershell
git clone https://github.com/TRXSH04/dotfiles.git "$env:USERPROFILE\dotfiles"
cd "$env:USERPROFILE\dotfiles"
.\install.ps1
```

## What's Included

| Component | Repository Path | Target Path | Notes |
| --- | --- | --- | --- |
| **GlazeWM** | `glazewm/` | `~\.glzr\glazewm\config.yaml` | Tiling window manager config (`{{USERPROFILE_SLASH}}` & `{{PYTHONW_PATH}}` templated) |
| **YASB** | `yasb/` | `~\.config\yasb\` | Top bar config, styles, assets, and custom Antigravity usage widget (`agy_usage.py`, `agy_popup.py`, `agy_toggle.py`) |
| **Flow Launcher** | `flow-launcher/` | `%APPDATA%\FlowLauncher\` | `Settings.json`, custom `tb.xaml` theme, sanitized plugin configs, and `plugins.json` manifest |
| **Windhawk** | `windhawk/mods.json` | `HKLM:\SOFTWARE\Windhawk\Engine\Mods\` | 10 active mods with exported `DWord`/`String` registry settings |
| **Spicetify** | `spicetify/` | `%APPDATA%\spicetify\` | `config-xpui.ini` (`{{APPDATA}}` templated) + `Hazy` theme |
| **Wallpapers** | `wallpapers/` | `~\Wallpapers\` | 34 curated desktop wallpapers |

> **Security:** API keys, personal todos, search/command histories, runtime caches, logs, and `.bak` files are intentionally excluded and gitignored (e.g. `Flow.GeminiActions`, `AI Assistant for Gemini`, `Flow.Launcher.Plugin.Todos`, `History.json`, `agy_*_cache.json`).

## Interactive Menu & CLI Flags

Running `.\install.ps1` with no flags opens a numbered checklist where you can toggle any of the 6 components plus optional app/font installation (`winget`, Spicetify CLI + Marketplace, `JetBrainsMono Nerd Font`).

Non-interactive flags:

```powershell
# Install apps + apply all 6 components without prompting
.\install.ps1 -All

# Apply only specific components and skip app installation
.\install.ps1 -Only glazewm,yasb -SkipApps

# Apply Windhawk registry settings (run PowerShell as Administrator)
.\install.ps1 -Only windhawk -SkipApps

# Skip creating a backup in ~\.dotfiles-backup\<timestamp>\
.\install.ps1 -All -NoBackup
```

## Post-Install Notes

- **Windhawk:** Writing to `HKLM:\SOFTWARE\Windhawk\Engine\Mods` requires an **Administrator** PowerShell prompt. After restoring the settings, install the 10 listed mods inside the Windhawk UI so Windhawk compiles them with your saved configuration.
- **Flow Launcher plugins:** Open Flow Launcher and run `pm install <PluginName>` for each entry printed from `flow-launcher/plugins.json`.
- **GlazeWM optional tool:** The `startup_commands` entry launches `glazetiler` if installed (via `cargo`).
- **YASB Antigravity widget:** Uses your detected `pythonw.exe` path (substituted into `{{PYTHONW_PATH}}`) and reads live quota via the `agy` CLI (`agy usage --json`).
- **Spicetify:** Run `spicetify backup apply` once Spotify is installed and signed in.

## Re-Syncing Local Changes

To export your latest live configs and automatically commit + push **only if something changed** (logged to gitignored `sync.log`):

```powershell
cd "$env:USERPROFILE\dotfiles"
.\sync.ps1

# Or with a custom commit message:
.\sync.ps1 -Message "Update GlazeWM keybinds"
```

If you prefer to review diffs manually before committing:

```powershell
cd "$env:USERPROFILE\dotfiles"
.\export.ps1
git status
git add -A
git commit -m "Sync latest dotfiles"
git push
```
