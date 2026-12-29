# Windows Dotfiles

My Windows desktop setup with a clean, interactive one-command installer.

![Terminal showcase: Fastfetch and btop](assets/terminal-showcase.jpg)

<details>
<summary>Fastfetch Preview (Full-Width Sixel Butterfly)</summary>

![Fastfetch standalone preview](assets/fastfetch-showcase.jpg)

</details>

## Install

Run in a **standard (non-Admin)** PowerShell window — you'll get one UAC prompt if installing Windhawk mods or the Everything Service, and Spicetify requires non-Admin:

```powershell
irm https://raw.githubusercontent.com/TRXSH04/dotfiles/main/install.ps1 | iex
```

The interactive chooser shows `[installed]` / `[new]` status and supports 4 quick presets:
- `[1]` **Core Rice** — desktop, terminal, Windhawk, Spicetify & wallpapers
- `[2]` **Full Everything** — all 17 components
- `[3]` **Terminal Stack** — PowerShell 7 + Oh My Posh, Windows Terminal, Fastfetch & btop
- `[4]` **Configs Only** — deploys configs without downloading apps

## What's Included

### Desktop & Launcher
- **GlazeWM** — `glazewm/config.yaml` (+ GlazeTiler, login auto-start, centered utility floats, live reload)
- **YASB** — `yasb/` (bar, styles, Antigravity widget + Python/`PyQt6`, login auto-start; auto-hides `agy_usage` without Antigravity)
- **Flow Launcher** — `flow-launcher/` (settings, `tb.xaml` theme, login auto-start, 5 plugins auto-installed)
- **Everything** — `everything/Everything.ini` (wired to Flow Launcher Path & Content search; Index stays on Windows Index)
- **Windhawk** — `windhawk/mods.json` (9 precompiled mods + HKLM settings, auto-installed & reused)
- **Wallpapers** — `wallpapers/` (42 compressed JPEGs, ~14.3 MB total, max 2560px)

### Terminal & Shell
- **PowerShell 7 + Oh My Posh** — `powershell/` (guarded profile, `tokyonight_storm.omp.json`, `eza`, `fzf` + `PSFzf`, helper commands)
- **Windows Terminal** — `windows-terminal/settings.json` (`TokyoNightStorm`, acrylic, JetBrainsMono Nerd Font)
- **Fastfetch** — `fastfetch/` (transparent Sixel Pond butterfly + narrow side-by-side variant + Braille fallback)
- **btop** — `btop/btop.conf` (follows terminal theme, transparent, rounded Braille graphs)

### Optional Extras
- **Spicetify** — `spicetify/` (`Hazy` theme + Marketplace; website `Spotify.Spotify` `.exe` only)
- **Zen Browser** — `zen/` (10 Zen Mods including SuperPins, shortcuts & UI prefs — no pins, tabs, or history)
- **Google Antigravity** — `Google.Antigravity` via winget (powers the YASB quota widget)
- **Argus** — `Ray-lea.Argus` via winget (modern Rust Task Manager)
- **ZapFast** — latest Windows MSI from `crmne/zapfast` (native Rust WhatsApp client)
- **Clean Taskbar** — backs up pins & `Taskband.reg`, unpins apps, hides Widgets/Chat/Task View
- **Windows UI Tweaks** — Dark Mode, file extensions, Snap Assist off, Bing search off (snapshotted for rollback)

## Commands

```powershell
# PowerShell profile helpers
dot-doctor                                # check every app, service, config & Windhawk mod
update-dots                               # pull latest dotfiles & re-apply configs (no app installs)
update-dots -Only fastfetch               # re-apply one component
restore-dots                              # restore a backup from ~/.dotfiles-backup (one command)
sync-dots "Your note"                     # export + commit + push changes (owner machine)

# Installer flags
.\install.ps1 -All                        # install apps + all 17 configs
.\install.ps1 -Only glazewm,yasb -SkipApps
.\install.ps1 -Check                      # same as dot-doctor
.\install.ps1 -Rollback -BackupId latest  # same as restore-dots latest
```

<details>
<summary>Keybinds</summary>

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
<summary>Troubleshooting & Rollback</summary>

- **Spicetify:** Requires the website `.exe` (`Spotify.Spotify`), not the Microsoft Store app, and must be run in a **non-Admin** terminal (`spicetify backup apply`).
- **Zen Browser:** Open Zen once first so it creates its profile, then re-run `-Only zen -SkipApps`. **SuperPins** hides the workspace name tag via CSS (Zen removed the native pref).
- **GlazeTiler link error:** Install MSVC C++ Build Tools ("Desktop development with C++"), restart your terminal, and run `cargo install --git https://github.com/Dutch-Raptor/glazetiler.git`.
- **Everything UAC prompt:** Only needed if you declined UAC during install — open Everything → `Tools` → `Options` → `General` → check **Everything Service**.
- **Windows 11 Widgets stayed on:** Windows blocks scripts from changing `TaskbarDa` — turn Widgets off in **Settings → Personalization → Taskbar**.
- **Fastfetch looks garbled:** Requires Windows Terminal 1.22+ for Sixel; in older terminals set `"type": "file"` and `"source": "~/.config/fastfetch/pond-butterfly.txt"` in `~/.config/fastfetch/config.jsonc` (remove `"width"`/`"height"`).
- **Undo / Rollback:** Backups live in `~/.dotfiles-backup/<timestamp>/` — run `restore-dots` (or `restore-dots latest`) anytime to restore files, taskbar pins, and UI tweaks.

</details>
