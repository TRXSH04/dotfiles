# Windows Dotfiles

My Windows desktop setup with a clean, interactive one-command installer.

![Terminal showcase: Fastfetch and btop](assets/terminal-showcase.jpg)

<details>
<summary>Fastfetch Preview (Full-Width Sixel Butterfly)</summary>

![Fastfetch standalone preview](assets/fastfetch-showcase.jpg)

</details>

<details>
<summary>Wallpapers Contact Sheet (42 Curated Wallpapers)</summary>

![Wallpapers contact sheet](assets/wallpapers-preview.jpg)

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
- **GlazeWM** — `glazewm/config.yaml` (+ GlazeTiler, login auto-start, centered utility floats, workspace auto-routing, Focus Mode, Keybinds HUD, live reload)
- **YASB** — `yasb/` (bar, styles, Media now-playing pill, Antigravity quota widget, Keybinds HUD, Wallpaper Accent sync, Focus Mode, Python/`PyQt6`)
- **Flow Launcher** — `flow-launcher/` (settings, `tb.xaml` theme, login auto-start, Plugins Manager enabled, 5 plugins auto-installed)
- **Everything** — `everything/Everything.ini` (wired to Flow Launcher Path & Content search; Index stays on Windows Index)
- **Windhawk** — `windhawk/mods.json` (9 precompiled mods + HKLM settings, auto-installed & reused)
- **Wallpapers** — `wallpapers/` (42 compressed JPEGs, ~14.3 MB total, max 2560px)

### Terminal & Shell
- **PowerShell 7 + Oh My Posh** — `powershell/` (guarded profile, Liquid Glass prompt palette in `tokyonight_storm.omp.json`, `eza`, `zoxide`, `fd`, `bat`, `fzf` + `PSFzf`, theme/wallpaper helpers)
- **Windows Terminal** — `windows-terminal/settings.json` (`LiquidGlass` default + `TokyoNightStorm`, acrylic, JetBrainsMono Nerd Font, dynamic `{{PWSH_PATH}}`)
- **Fastfetch** — `fastfetch/` (transparent Sixel Pond butterfly + narrow side-by-side variant + Braille fallback)
- **btop** — `btop/btop.conf` (auto-installs `btop4win-LHM` from GitHub for CPU temps & GPU graphs, transparent, rounded Braille graphs)

### Optional Extras
- **Spicetify** — `spicetify/` (`Hazy` theme + Marketplace; website `Spotify.Spotify` `.exe` only)
- **Zen Browser** — `zen/` (10 Zen Mods including SuperPins, shortcuts & UI prefs — auto-tunes cache by RAM, no pins/history)
- **Google Antigravity** — `Google.Antigravity` via winget + `antigravity/plugins/liquid-glass/` (**Liquid Glass Studio** theme plugin — auto-deployed & tracked)
- **Argus** — `Ray-lea.Argus` via winget (modern Rust Task Manager)
- **ZapFast** — latest Windows MSI from `crmne/zapfast` (native Rust WhatsApp client)
- **Clean Taskbar** — backs up pins & `Taskband.reg`, unpins apps, hides Widgets/Chat/Task View
- **Windows UI Tweaks** — Dark Mode, file extensions, Snap Assist off, Bing search off (snapshotted for rollback)

### Themes & Automation
- **Unified Theme Switcher** — `themes/` (`liquid-glass` default, `tokyonight-storm`, `catppuccin-mocha`, `rose-pine`, `gruvbox-dark`) synced across GlazeWM, YASB, Windows Terminal, Oh My Posh & FZF
- **Dynamic Wallpaper Accents** — `yasb/scripts/wall_accent.py` samples your wallpaper and updates GlazeWM focused borders + YASB `--yasb-accent`
- **Local Overrides** — create gitignored `glazewm/local.yaml`, `yasb/styles.local.css`, or `zen/user.local.js` for machine-specific tweaks

## Commands

```powershell
# PowerShell profile helpers
dot-doctor                                # check every app, service, config & Windhawk mod
dot-diff                                  # detect live config drift against repo templates
set-theme -List                           # list available themes
set-theme catppuccin-mocha                # switch palette across desktop, terminal & prompt
set-wall                                  # pick a random wallpaper & sync borders/accents
focus-mode                                # toggle Focus / Zen Mode (zero gaps, hide YASB, mute toasts)
update-dots                               # pull latest dotfiles & re-apply configs (no app installs)
update-dots -Only fastfetch               # re-apply one component
restore-dots                              # restore a backup from ~/.dotfiles-backup (one command)
sync-dots "Your note"                     # export + privacy-check + commit + push (owner machine)

# Installer & maintenance scripts
.\install.ps1 -All                        # install apps + all 17 configs
.\install.ps1 -Only glazewm,yasb -SkipApps
.\install.ps1 -Check                      # same as dot-doctor
.\install.ps1 -Diff                       # same as dot-diff (-Toast for silent notification)
.\install.ps1 -Rollback -BackupId latest  # same as restore-dots latest
.\scripts\register-drift-task.ps1         # weekly quiet drift toast (-Unregister to remove)
.\scripts\update-readme.ps1               # regenerate wallpaper contact sheet & README sections
```

<details>
<summary>Keybinds</summary>

<!-- AUTO:KEYBINDS:START -->
| Shortcut | Action | Source |
| --- | --- | --- |
| `Alt + X` | Launch Windows Terminal (`wtd` / `wt`) | GlazeWM |
| `Alt + B` | Launch Zen Browser | GlazeWM |
| `Alt + G` | Toggle Antigravity usage popup | GlazeWM |
| `Alt + F1` | Toggle live searchable Keybinds HUD (`Alt + /`) | GlazeWM |
| `Alt + Z` | Toggle Focus / Zen Mode (zero gaps, hide YASB, mute toasts) | GlazeWM |
| `Alt + H` | Focus window (`H / J / K / L` or Arrows) | GlazeWM |
| `Alt + Shift + H` | Move window (`H / J / K / L` or Arrows) | GlazeWM |
| `Alt + 1` | Switch workspace (`1-9`) | GlazeWM |
| `Alt + Shift + 1` | Move window to workspace (`1-9`) | GlazeWM |
| `Alt + A` | Previous / next / recent workspace (`A / S / D`) | GlazeWM |
| `Alt + R` | Enter resize mode (`H/J/K/L`, `Esc` to exit) | GlazeWM |
| `Alt + Shift + Space` | Float centered / tile (`Alt + T`) / fullscreen (`Alt + F`) | GlazeWM |
| `Alt + Shift + C` | Close focused window | GlazeWM |
| `Alt + Shift + R` | Reload GlazeWM config | GlazeWM |
| `Alt + Shift + P` | Pause / resume GlazeWM | GlazeWM |
| `Alt + E` | Toggle YASB wallpaper gallery | YASB |
| `Ctrl + Space` | Open Flow Launcher | Flow Launcher |
| `Ctrl + Alt + G` | Flow Launcher Dialog Jump | Flow Launcher |
| `Ctrl + R` | Fuzzy search PowerShell history (`PSFzf`) | PowerShell |
<!-- AUTO:KEYBINDS:END -->

</details>

<details>
<summary>Windhawk Mods</summary>

<!-- AUTO:WINDHAWK:START -->
Total active mods exported in `windhawk/mods.json`: **9**

- `explorer-details-better-file-sizes` (v1.6)
- `taskbar-autohide-instant-show` (v2.2)
- `taskbar-tray-system-icon-tweaks` (v1.3.2)
- `taskbar-volume-control` (v1.3.1)
- `windows-11-file-explorer-styler` (v1.7.2)
- `windows-11-notification-center-styler` (v1.8)
- `windows-11-settings-styler` (v1.2.1)
- `windows-11-start-menu-styler` (v1.8)
- `windows-11-taskbar-styler` (v1.11.2)
<!-- AUTO:WINDHAWK:END -->

</details>

<details>
<summary>Troubleshooting & Rollback</summary>

- **Spicetify:** Requires the website `.exe` (`Spotify.Spotify`), not the Microsoft Store app, and must be run in a **non-Admin** terminal (`spicetify backup apply`).
- **Zen Browser:** Open Zen once first so it creates its profile, then re-run `-Only zen -SkipApps`. **SuperPins** hides the workspace name tag via CSS (Zen removed the native pref).
- **GlazeTiler link error:** Install MSVC C++ Build Tools ("Desktop development with C++"), restart your terminal, and run `cargo install --git https://github.com/Dutch-Raptor/glazetiler.git`.
- **Everything UAC prompt:** Only needed if you declined UAC during install — open Everything → `Tools` → `Options` → `General` → check **Everything Service**.
- **Windows 11 Widgets stayed on:** Windows blocks scripts from changing `TaskbarDa` — turn Widgets off in **Settings → Personalization → Taskbar**.
- **Fastfetch looks garbled:** Requires Windows Terminal 1.22+ for Sixel; in older terminals set `"type": "file"` and `"source": "~/.config/fastfetch/pond-butterfly.txt"` in `~/.config/fastfetch/config.jsonc` (remove `"width"`/`"height"`).
- **Undo / Rollback:** Backups live in `~/.dotfiles-backup/<timestamp>/` — run `restore-dots` (or `restore-dots latest`) anytime to restore files, startup entries, taskbar pins, and UI tweaks.

</details>
