# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What This Is

A modular, idempotent Arch Linux setup for a Wayland-based development environment. Hyprland is the compositor, Noctalia v5 (native Wayland shell, no Qt/Quickshell) provides the desktop shell (bar, launcher, lock screen, notifications, clipboard history, wallpaper theming), and all configs are managed via symlinks from this repo.

## Running the Installer

```bash
./install.sh    # Do NOT use sudo; individual scripts call sudo as needed
```

Safe to re-run at any time. All package installs use `--needed --noconfirm`. Existing files are backed up with `.bak.TIMESTAMP` before symlink creation.

## Architecture

### Execution Flow

`install.sh` sources `scripts/lib.sh` (shared helpers), then runs each step via `source`:

```
00-prereq.sh  -> git, base-devel, curl
10-pacman.sh  -> packages from config/pacman.txt + config/fonts.txt (includes noctalia from extra)
20-paru.sh     -> paru from a distro repo if one has it (CachyOS), else paru-bin from AUR
30-aur.sh     -> packages from config/paru.txt
50-ohmyzsh.sh -> Oh My Zsh + Powerlevel10k + zsh plugin symlinks
60-tools.sh   -> Atuin, Go tools, Mattermost (upstream tarball), remove Noctalia v4 leftovers, Noctalia check
65-nvim.sh    -> clone/update ljudina/php.nvim into ~/.local/share/nvim-php-config
70-dotfiles.sh-> symlink dotfiles/ into ~ and ~/.config
45-powerfix.sh-> install on-battery CPU power cap, dGPU watcher and power logger from powerfix/
40-services.sh-> Wi-Fi (iwd, as NetworkManager backend when NM is installed), bluetooth, power-profiles-daemon, docker (runs last)
```

Scripts are numbered for ordering but `install.sh` controls the actual sequence (note: 40 runs after 70).

### Package Lists (`config/`)

Plain text files, one package per line. Comments (`#`) and blank lines are ignored. Parsed by `read_pkgs_file()` in `lib.sh` using `grep -Ev '^\s*($|#)'`.

- `pacman.txt` -- official repo packages
- `paru.txt` -- AUR packages (installed via paru)
- `fonts.txt` -- font packages

### Dotfiles Deployment (`70-dotfiles.sh`)

Symlink-based: `dotfiles/home/*` -> `~/`, `dotfiles/config/*` -> `~/.config/`. Editing `~/.config/hypr/hyprland.lua` edits the repo file directly.

`Pictures/` is handled differently: only `dotfiles/Pictures/wallpapers` is linked (to `~/Pictures/wallpapers`) — the top-level `Pictures/` is not walked like `home/` and `config/` are.

The `link_one()` function backs up existing real files, updates stale symlinks, and creates new ones. `sync_dir_entries()` iterates top-level entries (with `dotglob`) and calls `link_one` for each.

After linking, the script also:
- `chmod +x` on every `~/.config/hypr/scripts/*.sh`
- symlinks `~/.local/share/nvim-php-config` -> `~/.config/nvim` (the Neovim config cloned by `65-nvim.sh`)
- writes `~/.config/systemd/user/hyprland-session.target` if missing (see below)
- merges the `Notification` hook from `config/claude-hooks.json` into `~/.claude/settings.json` with `jq` (skipped once a `notify-send` hook is there). Claude Code only notifies by itself in Ghostty, Kitty and iTerm2, so in foot this hook is what puts "Claude needs input" into Noctalia's notifications. The settings file holds per-machine state, so it is merged, never symlinked; to change the hook, edit the JSON and remove the old entry from `~/.claude/settings.json` before re-running

`hyprland-session.target` is a systemd user target that `BindsTo` `graphical-session.target`. `hyprland.lua` starts it from the `hyprland.start` event, which activates `graphical-session.target`. `xdg-desktop-portal` 1.22+ has `Requisite=graphical-session.target`, so without this the portal never starts and GTK/libadwaita apps (Nautilus, LibreOffice) fall back to the light theme regardless of the gsettings/Noctalia dark setting.

### Shared Library (`scripts/lib.sh`)

Key helpers: `log`/`warn`/`err` (colored output), `need_cmd` (assert command exists), `read_pkgs_file` (parse package list), `pac_install_file`/`aur_install_file` (install from list file), `enable_service_now`/`enable_service`/`start_service_timeout` (systemd wrappers).

All scripts use `set -euo pipefail`.

### Desktop Shell: Noctalia v5 + Hyprland

Noctalia replaces waybar, rofi, hyprlock, hyprpaper, and cliphist. Installed from the official `extra` repo (`noctalia`, listed in `config/pacman.txt`). Started with `noctalia` from the `hyprland.start` event in `hyprland.lua`. Hyprland keybinds drive it with `noctalia msg <command>` (`panel-toggle launcher|session|clipboard`, `panel-toggle control-center notifications`, `settings-toggle`, `session lock`, `bar-toggle`, `window-switcher hold`, `volume-up|down|mute`, `mic-mute`, `brightness-up|down`). `noctalia msg --help` lists every command.

Config is TOML: `dotfiles/config/noctalia/config.toml` (symlinked to `~/.config/noctalia/`, every `*.toml` there is merged and hot-reloaded). Changes made in the Settings UI land in `~/.local/state/noctalia/settings.toml`, which overrides the repo file and is intentionally not tracked. Plugins are Luau (`plugin.toml` + `.luau`), enabled via `[plugins].enabled`, and are fetched by the shell into `~/.local/state/noctalia/plugins/`; nothing plugin-related lives in this repo.

v4 (Quickshell `noctalia-shell` + `noctalia-qs`) is unmaintained upstream and its `settings.json`/QML plugins are not compatible. `60-tools.sh` removes those packages (plus `cliphist`, `matugen`, `wl-clip-persist`, `qt6-multimedia`) when present. The optional Hyprland colour template (Settings -> Templates) writes `~/.config/hypr/noctalia.lua`, which `hyprland.lua` loads with a guarded `pcall(require, "noctalia")`.

### Hyprland Helper Scripts (`dotfiles/config/hypr/scripts/`)

Wired into `hyprland.lua` via Lua startup events, direct execution, or binds:

- `autostart.sh` -- starts the `foot --server` daemon (shared backend for all `footclient` instances) plus a startup `footclient` pinned to workspace 2, and launches `udiskie` (USB automount) and the AC-power watcher (Wi-Fi lives in Noctalia's bar `network` widget, so no tray applet); invoked from the `hyprland.start` event
- `ac-power-watcher.sh` -- background loop that flips `power-profiles-daemon` between `performance` (AC online) and `power-saver` (AC offline); only acts on state changes so manual selection sticks
- `lid-monitor.sh` -- reconciles the `eDP-1` panel against `/proc/acpi/button/lid/*/state`; idempotent, safe to call from lid event, hotplug, or session start
- `monitor-watcher.sh` -- parallel watcher on Hyprland IPC and `/proc` lid state that re-runs `lid-monitor.sh` (works around dropped `bindl` lid events during dock hotplug cascades)
- `browser.sh` -- resolves whichever Thorium AUR build is installed (`thorium-browser-avx2`, `-avx`, `-sse4`, or plain `thorium-browser`) and launches it with the Wayland ozone flags; `hyprland.lua` (SUPER+B) and `mail.sh` use it. `70-dotfiles.sh` also seeds `~/.config/thorium/thorium-flags.conf` with the same flags and `hyprland.lua` pins `XDG_CONFIG_HOME`, because Thorium's wrapper only reads that file when the variable is set; this keeps launcher-started windows off XWayland (blurry on scaled monitors)
- `noctalia-restart.sh` -- the only sanctioned way to restart the shell. Refuses while the session is locked (noctalia is also the ext-session-lock client; killing it while locked drops the lock, Hyprland shows a red "lock app crashed" screen, and the restarted shell does not re-lock). Relaunches via `hyprctl dispatch` so the new process inherits the compositor environment
- `chat.sh` -- startup chat client for workspace 4: launches Mattermost from the upstream tarball at `~/src/mattermost-desktop/client/com.Mattermost.Desktop` (override the directory with `MATTERMOST_DIR`), falling back to a packaged `mattermost-desktop` on `PATH`. Mattermost is not in `config/paru.txt`: `install_mattermost` in `60-tools.sh` resolves the latest tag from the GitHub `releases/latest` redirect, unpacks the tarball there, records the tag in `client/.release-tag` (re-runs upgrade only when the tag changes) and writes `~/.local/share/applications/com.Mattermost.Desktop.desktop`. Network failures only warn
- `mail.sh` -- startup mail client for workspace 3: launches the Chrome Outlook PWA desktop entry if present, otherwise writes a Gmail PWA desktop entry (`gmail-pwa.desktop`, a Thorium `--app` window) and launches that; both window classes are pinned to workspace 3 by window rules in `hyprland.lua`

### Power Fix (`powerfix/`, `45-powerfix.sh`)

Caps CPU package power (MSR RAPL) while on battery to prevent hard power-offs when CPU peak draw exceeds what the battery pack can deliver (hit on ThinkPad P14s Gen 4 / i7-1370P during video calls). Portable across laptops: the script detects the Mains supply by type, captures the machine's own firmware limits at boot into `/run/rapl-powercap.stock`, and applies battery caps as percentages of them (PL1 40%, PL2 45%, PL4 30%; override via `/etc/default/rapl-powercap`). No-ops on hardware without Intel RAPL (AMD), so it installs everywhere.

Deployed as: `/usr/local/bin/rapl-powercap.sh` (logic), a udev rule (re-apply on plug/unplug), `rapl-powercap.service` (apply at boot), and a system-sleep hook (re-apply after resume, since MSR limits reset on wake). Check activity with `journalctl -t rapl-powercap`.

The CPU cap alone did not stop the power-offs (one more on 2026-11-17 with caps active and the CPU near idle), so two more pieces are installed by the same step:

- `dgpu-battery.sh` + `dgpu-battery.service` + udev rule: RAPL does not cover the NVIDIA dGPU. The NVIDIA driver powers it down by itself (runtime D3) when no process has it open, so on battery the script only watches for holders every 15 s, logs them and sends a desktop notification; it never kills anything. Removing the device from the PCI bus was tried on 2026-11-17 and must not be reintroduced: the card stayed powered without a driver (about 15 W battery draw instead of about 10.5 W suspended) and a bridge rescan on AC did not bring it back. No-op without an NVIDIA GPU. Opt out with `DGPU_BATTERY_WATCH=0` in `/etc/default/dgpu-battery`. Log: `journalctl -t dgpu-battery`. `hyprland.lua` sets `SAL_DISABLE_OPENCL=1` because LibreOffice otherwise holds the dGPU open for OpenCL.
- `power-trace.sh` + `power-trace.service`: flight recorder. Appends one fsynced line per second on battery (every 10 s on AC) to `/var/log/power-trace.log` with battery watts and volts, CPU package watts, hottest thermal zone, fan RPM and dGPU state. Reads sysfs only (never `nvidia-smi`, which would wake the dGPU). Each boot writes a `# start` marker, so after a power-off the lines just above the latest marker show the state at death. Rotates to `.1` at 16 MB.

### Neovim

External config repo (`ljudina/php.nvim`) cloned to `~/.local/share/nvim-php-config`, symlinked to `~/.config/nvim` by `70-dotfiles.sh`. Not stored in this repo's dotfiles.

## Common Changes

**Add a pacman package:** Add line to `config/pacman.txt`
**Add an AUR package:** Add line to `config/paru.txt`
**Add a new dotfile config:** Place in `dotfiles/config/<app>/` (will be symlinked to `~/.config/<app>`)
**Add a home dotfile:** Place in `dotfiles/home/` (will be symlinked to `~/`)
**Add a new install step:** Create `scripts/NN-name.sh`, add `run_step "NN-name.sh"` to `install.sh`
**Modify Hyprland keybinds/config:** Edit `dotfiles/config/hypr/hyprland.lua`
**Persist a Noctalia change made in its Settings UI:** copy the key from `~/.local/state/noctalia/settings.toml` into `dotfiles/config/noctalia/config.toml`, then delete it from `settings.toml` so the override stops shadowing the repo value. Leave runtime state there (`config_version`, `lockscreen_widgets`, `wallpaper.last`, `wallpaper.monitors.*`)
**Update only Mattermost:** run `scripts/update-mattermost.sh` (`--force` reinstalls the current release). It sources `60-tools.sh` with `TOOLS_DEFINE_ONLY=1`, which makes that file return before running its steps, then calls `install_mattermost`
**Modify autostart programs:** Edit `dotfiles/config/hypr/scripts/autostart.sh`
**Restart Noctalia (apply a config/env change):** run `~/.config/hypr/scripts/noctalia-restart.sh`. Never `pkill noctalia` directly: it is the lock-screen client, and killing it while the session is locked (e.g. while a long-running task is still working after the user pressed SUPER+L) strands the user on Hyprland's red screen. Check `noctalia msg status` (`"locked"`) before any action that disturbs the shell
**Add a Hyprland helper script:** Place in `dotfiles/config/hypr/scripts/` (made executable on install by `70-dotfiles.sh`)

## CachyOS

The installer also targets CachyOS (checked against the August 2026 release). Differences it handles:

- `paru` is no longer in the CachyOS installer but is in the `[cachyos]` repo; `20-paru.sh` installs from the repo when `pacman -Si paru` succeeds. `[cachyos]` sits above `[extra]` in `pacman.conf`, so repo order (not version) decides which build of a shared package name wins.
- NetworkManager is the CachyOS default network stack. `40-services.sh` writes `/etc/NetworkManager/conf.d/wifi_backend.conf` (`wifi.backend=iwd`), disables `wpa_supplicant`, and enables `iwd`, so `iwctl` keeps working and only one supplicant owns the card. Wi-Fi profiles created under wpa_supplicant may need re-adding.
- The CachyOS "Hyprland Noctalia" profile installs `cachyos-hypr-noctalia`, `uwsm` and `noctalia-greeter`. Choose the plain "Hyprland" session in the greeter. `hyprland.lua` still copes with the UWSM session (`INVOCATION_ID` set): it skips starting `hyprland-session.target` and exits via `uwsm stop`. The skel configs that package drops into `~/.config/hypr` and `~/.config/noctalia` are backed up by `70-dotfiles.sh`.
- `[cachyos]` still ships `noctalia-shell` 4.x (Quickshell v4); `60-tools.sh` removes it like any other v4 leftover. Noctalia v5 (`noctalia`) comes from Arch `extra` only.
- `linux-cachyos` builds Intel RAPL/powercap as modules, so `powerfix/` works unchanged. Do not install `tuned-cachy`; it replaces `power-profiles-daemon`, which the AC watcher needs.
- CachyOS enables `ufw` and its own update timer (Cachy-Update); neither conflicts with this setup. CachyOS pacman blocks network access for scriptlets and hooks, which does not affect anything here.

## Conventions

- All bash scripts use `set -euo pipefail` and source `lib.sh` for helpers
- Scripts are idempotent: check before install, use `--needed`, guard with `command -v`
- Package list files use `#` for comments and are sectioned by category
- `|| true` is used where failure is acceptable (e.g., `gsettings set ... || true`)
- Hyprland program values (`menu`, `powermenu`, `lockscreen`) are Lua locals near the top of `hyprland.lua` and referenced in keybinds below
- `misc.allow_session_lock_restore = true` and the `locked = true` flag on the SUPER+L bind are a pair: if the lock client ever dies, pressing SUPER+L on the red screen re-locks through the running noctalia and restores the password prompt instead of requiring a reboot
- Noctalia layer rule (namespace `^noctalia-(bar-.+|notification|dock|panel|attached-panel|osd|window-switcher)$`) uses `no_anim` so Hyprland does not double-animate the shell's own surface animations
