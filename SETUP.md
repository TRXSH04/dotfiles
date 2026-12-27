# Interactive Dotfiles Setup & Verification Checklist

> Every time you run `install.ps1`, it also writes a personalized copy to **`~/DOTFILES-CHECKLIST.md`** with only the components, warnings, and smoke tests from that run.
> Use **this** file as the master interactive guide (check off boxes in GitHub, VS Code, or Obsidian).

---

## 1. Quick Pre-Flight Checks

- [ ] Running **Windows 10/11** with `winget` available (`winget --version`).
- [ ] **Internet connection** active (needed for apps, fonts, Flow plugins, and Windhawk precompiled mods).
- [ ] If installing **Spicetify**: confirm you do **not** have the Microsoft Store Spotify app installed (use the website `.exe` / `Spotify.Spotify`).
- [ ] If installing **Zen Browser** configs: open Zen **once** before running the installer so it creates its real default profile, then close Zen.
- [ ] Decide whether you want **Admin** or **standard PowerShell** — standard works best (you'll get one single UAC prompt for Windhawk + Everything Service, and Spicetify won't block Admin execution).

Run the installer:

```powershell
irm https://raw.githubusercontent.com/TRXSH04/dotfiles/main/install.ps1 | iex
```

---

## 2. What `install.ps1` Automates vs What You Might Still Do

### Automated
- Installs selected apps, fonts, **GlazeTiler**, **Python 3.13 + PyQt6**, **PSFzf**, and **ZapFast** (latest MSI from GitHub)
- Downloads & activates all 10 precompiled **Windhawk** mods + full `HKLM` metadata/settings + restarts the Windhawk service *(reuses matching local mods on re-runs)*
- Registers login auto-start for **GlazeWM**, **YASB**, and **Flow Launcher** under `HKCU\Software\Microsoft\Windows\CurrentVersion\Run` (no Admin needed)
- Installs and starts the **Everything Service** via UAC automatically even if Windhawk isn't selected *(bundled into one single UAC prompt when both Everything & Windhawk are selected)*
- Safely skips **Spicetify** CLI/Marketplace installation and `backup apply` if PowerShell is running as Administrator *(preventing broken Spotify permissions)* and adds a clear non-Admin follow-up command
- Auto-installs all 5 third-party **Flow Launcher** plugins from `Flow.Launcher.PluginsManifest` and starts Flow Launcher
- Wires Flow Launcher's Explorer plugin to **Everything** (`Path` & `Content` search; keeping `Index` on Windows Index)
- Applies optional **Windows UI Tweaks** (Dark Mode, Explorer file extensions, Snap Assist off, Bing search off) with an HKCU snapshot for one-command rollback
- Auto-decouples cross-component defaults:
  - **YASB** hides `agy_usage` (and skips `YASB-AGY-Popup.lnk`) if Antigravity / `agy` isn't present
  - **Windows Terminal** switches `defaultProfile` to Windows PowerShell if PowerShell 7 isn't installed
  - **GlazeWM** maps `alt+x` to `wt` if custom `wtd` isn't installed, and live-reloads if already running
  - **PowerShell profile** guards `eza`, `PSFzf`, `.omp.ps1`, `git`, `sync-dots`, and non-Sixel Fastfetch fallbacks so missing tools never throw errors
- Preserves existing **Spicetify** `[Backup]` metadata across re-runs (and retries `backup apply` if Spotify updated)
- Saves backups (including `manifest.json`, `Taskband.reg`, taskbar toggles, and UI tweak snapshots) to `~/.dotfiles-backup/<timestamp>` and generates **`~/DOTFILES-CHECKLIST.md`**

---

## 3. Post-Install Smoke-Test Checklist

### Desktop & Launcher
- [ ] **GlazeWM:** Reload with `Alt+Shift+R`; press `Alt+X` to open Terminal.
- [ ] **YASB:** Top bar is visible with workspaces, clock, volume, battery, and tray icons.
- [ ] **Flow Launcher:** Press `Ctrl+Space` and search for a file (`doc:` uses Everything content search).
- [ ] **Everything:** Tray icon is running and indexing without UAC prompts.
- [ ] **Windhawk:** Tray icon is active and taskbar, File Explorer, Start Menu, and Alt+Tab styling match.
- [ ] **Wallpapers:** Confirm images exist in `~/Wallpapers`.

### Terminal & Shell
- [ ] **PowerShell 7 + Oh My Posh:** Open a new tab; check prompt rendering, `ls` icons, and `Ctrl+R` history search.
- [ ] **Windows Terminal:** TokyoNightStorm colors, acrylic blur, and JetBrainsMono Nerd Font glyphs render cleanly.
- [ ] **Fastfetch:** Run `fastfetch` in Windows Terminal 1.22+ — transparent Sixel Pond butterfly + aligned 3-group info blocks (`GlazeWM`, clean GPU/Display/Battery) + pastel flower bars.
- [ ] **btop:** Run `btop` — transparent terminal-matched theme with rounded Braille graphs.

### Apps & Extras *(if selected)*
- [ ] **Spicetify:** Open Spotify — Hazy theme and Marketplace tab are loaded.
- [ ] **Zen Browser:** Open `about:preferences#zenMarketplace` — 10 Zen Mods (including **SuperPins**) are loaded.
- [ ] **Google Antigravity:** Sign in and run `agy usage --json` in a terminal.
- [ ] **Argus:** Launch Argus (or press `Ctrl+Shift+Esc` after enabling Task Manager replacement).
- [ ] **ZapFast:** Scan the WhatsApp QR code to link your device.
- [ ] **Clean Taskbar:** Pinned icons are cleared and Widgets/Chat/Task View are hidden.
- [ ] **Windows UI Tweaks:** Dark Mode and file extensions are enabled; Snap Assist and Bing Start search are disabled.

---

## 4. Optional Manual Setup

- [ ] **Spicetify (if Spotify wasn't signed in yet or installer ran as Admin):** Open a **standard (non-Admin)** PowerShell, make sure Spotify (`Spotify.Spotify`) is signed in once, then run:
  ```powershell
  spicetify backup apply
  ```
- [ ] **Everything Service (only if the UAC prompt was declined):** Open **Everything** -> `Tools` -> `Options` -> `General` -> check **Everything Service** -> `OK`.
- [ ] **Google Antigravity:** Sign in so the `agy` CLI powers live quota data in YASB *(if you install Antigravity later, uncomment `- agy_usage` in `~/.config/yasb/config.yaml`)*.
- [ ] **Argus (Task Manager):** Open Argus -> `Settings` -> enable **Replace Windows Task Manager** *(requires Admin)* so `Ctrl+Shift+Esc` launches Argus.
- [ ] **ZapFast (WhatsApp):** Open ZapFast and scan the QR code from WhatsApp on your phone.
- [ ] **Windows 11 Taskbar Widgets:** If Windows UCPD blocked `TaskbarDa`, toggle **Widgets** off manually in **Settings -> Personalization -> Taskbar**.

---

## 5. Troubleshooting — Things That Could Go Wrong

### GlazeTiler fails to compile (`cargo install glazetiler` link error)
- [ ] Install the **MSVC C++ Build Tools** ("Desktop development with C++") from https://visualstudio.microsoft.com/visual-cpp-build-tools/.
- [ ] Restart your terminal and run:
  ```powershell
  cargo install --git https://github.com/Dutch-Raptor/glazetiler.git
  ```

### Spicetify refuses to patch Spotify
- [ ] Confirm you installed the **website `.exe`** (`Spotify.Spotify`), not the Microsoft Store app (`SpotifyAB.SpotifyMusic`).
- [ ] After a Spotify update, run:
  ```powershell
  spicetify backup apply
  ```

### Zen Browser mods didn't load / space name tag still visible
- [ ] Zen Browser removed native support for `zen.workspaces.show-workspace-indicator` — on this setup, **SuperPins** (`ad97bb70-0066-4e42-9b5f-173a5e42c6fc`) hides `.zen-current-workspace-indicator` via CSS.
- [ ] Open Zen **once** so it creates its real default profile (check `about:profiles`), close Zen, then re-run `install.ps1` selecting **only Zen Browser** with downloads **OFF** (`d`).
- [ ] If you only want the tag hidden without SuperPins, set `toolkit.legacyUserProfileCustomizations.stylesheets = true` in `about:config` and add this to `chrome/userChrome.css`:
  ```css
  .zen-current-workspace-indicator,
  #zen-current-workspace-indicator,
  #zen-current-workspace-indicator-container {
    display: none !important;
  }
  ```

### Windhawk mods didn't activate (fallback list)
If you declined the UAC prompt or ran offline, re-run the installer selecting **only Windhawk** and click **Yes** on the UAC prompt. Fallback manual mod list:

- [ ] `explorer-details-better-file-sizes` (v1.6)
- [ ] `overhaulded-alt-tab` (v1.3.3)
- [ ] `taskbar-autohide-instant-show` (v2.2)
- [ ] `taskbar-tray-system-icon-tweaks` (v1.3.2)
- [ ] `taskbar-volume-control` (v1.3.1)
- [ ] `windows-11-file-explorer-styler` (v1.7.2)
- [ ] `windows-11-notification-center-styler` (v1.8)
- [ ] `windows-11-settings-styler` (v1.2.1)
- [ ] `windows-11-start-menu-styler` (v1.8)
- [ ] `windows-11-taskbar-styler` (v1.11.2)

### Flow Launcher plugin fallback
- [ ] If you ran offline or with `-SkipApps`, open Flow Launcher **Settings -> Plugins**, enable **Plugins Manager** (disabled by default in this config), then run `pm install <Name>` for each plugin in `flow-launcher/plugins.json`.

### Missing Nerd Font glyphs / boxes in Windows Terminal
- [ ] Fully close and reopen Windows Terminal after installing `DEVCOM.JetBrainsMonoNerdFont` so the font cache refreshes.

### Quick health check & updates
- [ ] Run `dot-doctor` (or `.\install.ps1 -Check`) to verify every app, config, service, and compiled Windhawk mod in under a second.
- [ ] Run `update-dots` to pull the latest repo changes and re-apply configs without reinstalling apps (`update-dots -Only <component>` for one component).

### Fastfetch butterfly looks garbled in an older / non-Sixel terminal
- [ ] The default logo uses transparent Sixel (`pond-butterfly.sixel`), which requires **Windows Terminal 1.22+**.
- [ ] In older terminals without Sixel support, edit `~/.config/fastfetch/config.jsonc` and change the `logo` section to `"type": "file"` and `"source": "~/.config/fastfetch/pond-butterfly.txt"` (plus remove `"width"`/`"height"`).

---

## 6. How to Roll Back (Undo)

Every file, taskbar pin set, and Windows UI tweak modified by `install.ps1` is backed up to `~/.dotfiles-backup/<yyyyMMdd-HHmmss>/` with an exact `manifest.json`.

- **One-command rollback (recommended):**
  ```powershell
  restore-dots              # interactive picker (or: .\install.ps1 -Rollback)
  restore-dots latest       # restore the most recent backup right away
  ```
- **Manual fallback:** Copy any original file back from its matching subfolder inside `~/.dotfiles-backup/<timestamp>/`, and for taskbar pins double-click `taskbar\Taskband.reg` and restart `explorer.exe`.
