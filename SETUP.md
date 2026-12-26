# Manual Post-Install Setup Guide

Most of the setup is already automated by `install.ps1`, including:
- Installing selected apps, fonts, **GlazeTiler**, **Python + PyQt6**, **PSFzf**, and **ZapFast** (latest MSI from GitHub)
- Downloading all 10 precompiled **Windhawk** mods (`.wh.cpp` + `.dll`s), restoring full `HKLM` metadata/settings, and restarting the Windhawk service (via a single UAC prompt if not already running as Admin)
- Installing the **Everything Service** automatically alongside that same UAC prompt when both Everything and Windhawk are selected
- Refreshing `PATH` mid-session after winget installs (and re-detecting Python / `pwsh.exe` paths before deploying configs)
- Auto-installing all 5 third-party **Flow Launcher** plugins from `Flow.Launcher.PluginsManifest` and launching Flow Launcher
- Wiring Flow Launcher's Explorer plugin to **Everything** (`Path` & `Content` search; keeping `Index` on Windows Index) and starting Everything in the background
- Mapping GlazeWM's `alt+x` keybind to stock `wt` automatically when custom `wtd` isn't installed
- Preserving existing **Spicetify** `[Backup]` metadata across re-runs and installing **Marketplace** if missing
- Creating the `Startup\YASB-AGY-Popup.lnk` shortcut for the YASB Antigravity usage popup daemon
- Regenerating `~/.omp.ps1` for your user profile
- Printing a tailored **WHAT YOU NEED TO DO NEXT** checklist at the end showing only what still applies to your run

The items below are fallback references or optional manual steps:

---

## 1. Windhawk (Automatic — Fallback List Only)

`install.ps1` now automatically downloads all 10 precompiled mods from `mods.windhawk.net`, writes their full `HKLM\SOFTWARE\Windhawk\Engine\Mods` metadata and settings, and restarts the Windhawk service. You do **not** need to click through the Windhawk UI unless the UAC prompt was declined or you ran offline.

Fallback mod list (if you ever need to install one manually):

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

*(If UAC was declined, simply re-run the installer selecting only **Windhawk** and approve the Administrator prompt.)*

---

## 2. Spicetify (If Spotify Wasn't Signed In Yet)

Spicetify only patches the **website `.exe`** version of Spotify (`Spotify.Spotify`), not the Microsoft Store app.

1. Open Spotify and sign in once (this creates `%APPDATA%\Spotify\prefs`).
2. Run:
   ```powershell
   spicetify backup apply
   ```
   *(On re-runs where a backup already exists, `install.ps1` preserves `[Backup]` metadata and automatically runs `spicetify apply` — or `spicetify restore backup apply` if metadata was cleared.)*

---

## 3. Everything Service (Only If Not Run as Admin)

To get instant NTFS indexing without UAC prompts:

- Open **Everything** -> `Tools` -> `Options` -> `General` -> check **Everything Service** -> `OK`
- *(Or re-run `.\install.ps1 -Only everything -SkipApps` as Administrator.)*

---

## 4. Google Antigravity & YASB Quota Widget *(Optional)*

1. Open **Google Antigravity** and sign in.
2. Verify the `agy` CLI works in your terminal (powers live quota data in the YASB widget).

---

## 5. Argus & ZapFast *(Optional)*

- **Argus (Task Manager):** Open Argus -> `Settings` -> enable **Replace Windows Task Manager** *(requires Admin)* so `Ctrl+Shift+Esc` launches Argus.
- **ZapFast (WhatsApp):** Open ZapFast and scan the QR code from WhatsApp on your phone.

---

## 6. Troubleshooting (Fresh PC Edge Cases)

- **`cargo install glazetiler` fails to link:** On a brand-new Windows install, Rust may need the **MSVC C++ Build Tools**. Install the "Desktop development with C++" workload from https://visualstudio.microsoft.com/visual-cpp-build-tools/, restart your terminal, and run:
  ```powershell
  cargo install --git https://github.com/Dutch-Raptor/glazetiler.git
  ```
- **Flow Launcher plugin fallback:** If you ran offline or with `-SkipApps`, install any remaining plugins printed from `flow-launcher/plugins.json` using `pm install <Name>` inside Flow Launcher.
- **GlazeWM `alt+b` (Zen Browser):** Only works if you selected the optional **Zen Browser** component (harmless if skipped).
