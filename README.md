# Windows Dotfiles

My Windows desktop setup with an interactive one-command installer.

![Desktop setup — GlazeWM, YASB, and Spicetify Hazy](screenshots/desktop.jpg)

![Flow Launcher — custom tb theme and YASB bar](screenshots/flow-launcher.jpg)

## Install

Run in PowerShell *(as **Administrator** if restoring Windhawk or installing the Everything Service)*:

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
- **Windhawk** — `windhawk/mods.json` (10 mods + settings)
- **Spicetify** — `spicetify/` (`config-xpui.ini`, `Hazy` theme)
- **Wallpapers** — `wallpapers/` (34 images)
- **Zen Browser** *(optional)* — `zen/` (Zen Mods, `customKeys.json`, `user.js` & UI prefs — no pins, tabs, or personal data)
- **Google Antigravity** *(optional)* — installs `Google.Antigravity` via winget (powers the YASB Antigravity usage widget)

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

- **Windhawk:** Install the 10 listed mods in the Windhawk UI so they compile with the restored settings.
- **Spicetify:** Uses the official Spotify **website `.exe`** (`Spotify.Spotify`), not the Microsoft Store app. Sign into Spotify once, then run `spicetify backup apply`.
- **Flow Launcher:** Run `pm install <Name>` for each plugin printed from `flow-launcher/plugins.json`.
- **Everything:** Installed and wired to Flow Launcher's Path & Content search (keeping Index Search on Windows Index) and launched in the background (`-startup`). Run as Administrator (or enable *Everything Service* in Everything Options) for instant NTFS indexing without UAC prompts.
- **GlazeTiler & PyQt6:** Installed automatically with `glazewm` (via Rust/Cargo) and `yasb` (via `pip`). If Rustup/Python was just installed, restart your terminal once so PATH refreshes and finish installing if warned.
- **GlazeWM keybinds:** `alt+x` launches `wtd` (custom Windows Terminal Dev build — change to `wt` for stock Windows Terminal); `alt+b` launches `zen` (now an optional component in the interactive menu, or pass `-Only zen` / `-All`; harmless if skipped).
- **PowerShell + Oh My Posh:** `~/.omp.ps1` is regenerated automatically for your user profile on install.
- **Optional:** Google Antigravity can be installed directly from the interactive menu (`-Only antigravity` or `-All`). Sign in and ensure `agy` CLI is set up for live quota data in the YASB widget.
</details>

<details>
<summary>Syncing Changes</summary>

```powershell
.\sync.ps1                        # export + commit + push only if changed
.\sync.ps1 -Message "Your note"   # custom commit message
```
*(Or run `sync-dots` from anywhere in PowerShell.)*
</details>
