# Windows Dotfiles

My Windows desktop setup with an interactive one-command installer.

## Install

Run in PowerShell *(prompts once for UAC if installing Windhawk mods or the Everything Service from a standard terminal)*:

```powershell
irm https://raw.githubusercontent.com/TRXSH04/dotfiles/main/install.ps1 | iex
```

## Included

- **GlazeWM** — `glazewm/config.yaml` (+ auto-installs **GlazeTiler**)
- **YASB** — `yasb/` (config, styles, custom Antigravity usage widget + Python/`PyQt6`)
- **Flow Launcher** — `flow-launcher/` (settings, `tb.xaml` theme, plugin list)
- **Everything** — `everything/Everything.ini` (voidtools search backend, auto-wired to Flow Launcher)
- **PowerShell 7 + Oh My Posh** — `powershell/` (profile, `tokyonight_storm.omp.json`, `eza`, `fzf` + `PSFzf`, `sync-dots`)
- **Windows Terminal** — `windows-terminal/settings.json` (`TokyoNightStorm`, acrylic, JetBrainsMono Nerd Font)
- **Fastfetch** — `fastfetch/` (Pond Linux butterfly logo + 3-group tree layout)
- **btop** — `btop/btop.conf` (follows terminal theme, transparent, rounded braille graphs)
- **Windhawk** — `windhawk/mods.json` (10 precompiled mods + full HKLM settings, auto-installed)
- **Spicetify** — `spicetify/` (`config-xpui.ini`, `Hazy` theme)
- **Wallpapers** — `wallpapers/` (34 images)
- **Zen Browser** *(optional)* — `zen/` (Zen Mods, `customKeys.json`, `user.js` & UI prefs — no pins, tabs, or personal data)
- **Google Antigravity** *(optional)* — installs `Google.Antigravity` via winget (powers the YASB Antigravity usage widget)
- **Argus** *(optional)* — installs `Ray-lea.Argus` via winget (modern Rust Task Manager)
- **ZapFast** *(optional)* — installs latest Windows MSI from `crmne/zapfast` (native Rust WhatsApp client)
- **Clean Taskbar** *(optional)* — unpins all Windows 11 taskbar apps and hides Widgets, Chat, and Task View (backs up pins first)

<details>
<summary>CLI Flags</summary>

```powershell
.\install.ps1 -All                        # install apps + all configs
.\install.ps1 -Only glazewm,yasb -SkipApps
.\install.ps1 -Only windhawk -SkipApps    # run as Administrator
.\install.ps1 -All -NoBackup
```
</details>

<details>
<summary>Post-Install Notes</summary>

Most steps (Windhawk precompiled mods + settings, Everything Service, Flow Launcher plugins, GlazeTiler, PyQt6, PATH refresh, YASB popup startup shortcut, GlazeWM `wtd`->`wt` fallback, Windows Terminal `pwsh.exe` detection) are automated by `install.ps1`. At the end, it prints a tailored **What You Need To Do Next** checklist. See **[SETUP.md](SETUP.md)** for the full reference guide.

- **Windhawk:** Automatically downloads all 10 precompiled mods, restores settings, and restarts the Windhawk service (approving the single UAC prompt).
- **Spicetify:** Sign into the website version of Spotify (`Spotify.Spotify`) once, then run `spicetify backup apply` (or `spicetify apply` on re-runs).
- **Optional apps:** Everything Service (if installed without Windhawk/UAC), Antigravity sign-in + `agy` CLI, Argus Task Manager replacement, and ZapFast WhatsApp QR login.
</details>

<details>
<summary>Syncing Changes</summary>

```powershell
.\sync.ps1                        # export + commit + push only if changed
.\sync.ps1 -Message "Your note"   # custom commit message
```
*(Or run `sync-dots` from anywhere in PowerShell.)*
</details>
