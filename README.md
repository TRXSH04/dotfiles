# Windows Dotfiles

My Windows desktop setup with a clean, interactive one-command installer.

![Terminal showcase: Fastfetch and btop](assets/terminal-showcase.jpg)

## Install

Run in PowerShell *(prompts once for UAC if installing Windhawk mods or the Everything Service from a standard terminal)*:

```powershell
irm https://raw.githubusercontent.com/TRXSH04/dotfiles/main/install.ps1 | iex
```

The interactive chooser groups components into **Desktop & Launcher**, **Terminal & Shell**, and **Apps & Extras**, shows instant `[installed]` / `[new]` status, highlights cross-component notes (e.g. YASB auto-hiding `agy_usage` when Antigravity isn't selected), and supports **1–4 quick presets**:

- `[1]` **Core Rice** — main desktop, terminal, Windhawk, Spicetify & wallpapers
- `[2]` **Full Everything** — all 17 components
- `[3]` **Terminal Stack** — PowerShell 7 + Oh My Posh, Windows Terminal, Fastfetch & btop
- `[4]` **Configs Only** — deploys configs without downloading apps

At the end of every run, the installer generates a personalized interactive checklist at **`~/DOTFILES-CHECKLIST.md`** with checkboxes for what succeeded, what still needs action, tailored smoke tests, and troubleshooting.

<details>
<summary>Fastfetch Preview (Full-Width Sixel Butterfly)</summary>

![Fastfetch standalone preview](assets/fastfetch-showcase.jpg)

</details>

## Included

### Desktop & Launcher
- **GlazeWM** — `glazewm/config.yaml` (+ auto-installs **GlazeTiler**, registers login auto-start, maps `alt+x` to `wt` when `wtd` isn't installed, ignores Flow Launcher & YASB, floats utility/dialog apps centered, live-reloads if running)
- **YASB** — `yasb/` (config, styles, Antigravity usage widget + Python/`PyQt6`; registers login auto-start, auto-hides `agy_usage` if Antigravity isn't installed)
- **Flow Launcher** — `flow-launcher/` (settings, `tb.xaml` theme, registers login auto-start, 5 plugins auto-installed)
- **Everything** — `everything/Everything.ini` (wired to Flow Launcher's Path & Content search, keeping Index on Windows Index)
- **Windhawk** — `windhawk/mods.json` (10 precompiled mods + full HKLM settings, auto-installed & reused on re-runs)
- **Wallpapers** — `wallpapers/` (39 compressed JPEGs, ~12 MB total, max 2560px — no separate release download needed; originals in `~/Wallpapers` stay untouched)

### Terminal & Shell
- **PowerShell 7 + Oh My Posh** — `powershell/` (guarded profile, `tokyonight_storm.omp.json`, `eza`, `fzf` + `PSFzf`, `sync-dots`, `update-dots`, `restore-dots`, `dot-doctor`, responsive `fastfetch` wrapper)
- **Windows Terminal** — `windows-terminal/settings.json` (`TokyoNightStorm`, acrylic, JetBrainsMono Nerd Font; auto-detects `pwsh.exe` or falls back to Windows PowerShell)
- **Fastfetch** — `fastfetch/` (transparent Sixel Pond butterfly `pond-butterfly.sixel` + compact side-by-side `pond-butterfly-sm.sixel` + `pond-butterfly.png` & Braille fallback `pond-butterfly.txt`, GlazeWM detection, aligned 3-group TokyoNight layout)
- **btop** — `btop/btop.conf` (follows terminal theme, transparent, rounded Braille graphs)

### Apps & Extras
- **Spicetify** — `spicetify/` (`config-xpui.ini` preserving backup metadata + `Hazy` theme + Marketplace)
- **Zen Browser** *(optional)* — `zen/` (10 Zen Mods including SuperPins, `customKeys.json`, `user.js` & UI prefs — no pins, tabs, or personal data)
- **Google Antigravity** *(optional)* — installs `Google.Antigravity` via winget (powers the YASB Antigravity usage widget)
- **Argus** *(optional)* — installs `Ray-lea.Argus` via winget (modern Rust Task Manager)
- **ZapFast** *(optional)* — installs latest Windows MSI from `crmne/zapfast` (native Rust WhatsApp client)
- **Clean Taskbar** *(optional)* — backs up pins & `Taskband.reg`, unpins taskbar apps, and hides Widgets/Chat/Task View
- **Windows UI Tweaks** *(optional)* — enables Dark Mode and Explorer file extensions, disables Snap Assist (so it never fights GlazeWM) and Bing Start search; snapshots HKCU keys for one-command rollback

<details>
<summary>Keybinds Cheatsheet</summary>

| Shortcut | Action |
| --- | --- |
| `Alt + X` | Launch Windows Terminal (`wtd` / `wt`) |
| `Alt + B` | Launch Zen Browser |
| `Alt + G` | Toggle Antigravity usage popup |
| `Alt + E` | Toggle YASB wallpaper gallery |
| `Alt + H / J / K / L` *(or Arrows)* | Focus window left / down / up / right |
| `Alt + Shift + H / J / K / L` | Move window left / down / up / right |
| `Alt + 1–9` / `Alt + Shift + 1–9` | Switch workspace / move window to workspace |
| `Alt + A / S / D` | Previous / next / recent workspace |
| `Alt + R` | Enter resize mode (`H/J/K/L`, `Esc` to exit) |
| `Alt + Shift + Space` / `Alt + T` / `Alt + F` | Float centered / tile / fullscreen |
| `Alt + Shift + C` | Close focused window |
| `Alt + Shift + R` | Reload GlazeWM config |
| `Alt + Shift + P` | Pause / resume GlazeWM |
| `Ctrl + Space` | Open Flow Launcher |
| `Ctrl + R` | Fuzzy search PowerShell history (`PSFzf`) |

</details>

<details>
<summary>CLI Flags & Helper Commands</summary>

```powershell
# Installer flags
.\install.ps1 -Check                      # fast local health check (no downloads)
.\install.ps1 -Rollback                   # interactive backup rollback (no downloads)
.\install.ps1 -Rollback -BackupId latest  # restore the newest backup immediately
.\install.ps1 -All                        # install apps + all configs
.\install.ps1 -Only glazewm,yasb -SkipApps
.\install.ps1 -Only windhawk -SkipApps    # single UAC prompt if not Admin
.\install.ps1 -All -NoBackup

# PowerShell profile helpers
dot-doctor                                # check every app, service, config & Windhawk mod
update-dots                               # pull latest dotfiles & re-apply configs (no app installs)
update-dots -Only fastfetch               # re-apply one component
restore-dots                              # restore a timestamped backup in one command
sync-dots "Your note"                     # export + commit + push changes (owner machine)
```
</details>

<details>
<summary>Checklist & Troubleshooting</summary>

- **Per-run checklist:** Generated automatically at `~/DOTFILES-CHECKLIST.md` after every run.
- **Health check:** Run `dot-doctor` (or `.\install.ps1 -Check`) anytime to spot missing configs, services, or Windhawk mods.
- **Master interactive guide:** See **[SETUP.md](SETUP.md)** for pre-flight checks, smoke tests, troubleshooting (Zen/SuperPins, Store Spotify, GlazeTiler MSVC, UCPD Widgets, non-Sixel Fastfetch), and rollback instructions.
</details>

<details>
<summary>Syncing Changes</summary>

```powershell
.\sync.ps1                        # export + commit + push only if changed
.\sync.ps1 -Message "Your note"   # custom commit message
```
*(Or run `sync-dots` from anywhere in PowerShell.)*
</details>
