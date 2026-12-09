#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DOT="$ROOT_DIR/dotfiles"

log() { printf "\n==> %s\n" "$*"; }

link_one() {
  local src="$1" dst="$2"
  mkdir -p "$(dirname "$dst")"

  # Backup real file/dir that would block the link
  if [[ -e "$dst" && ! -L "$dst" ]]; then
    local bak="${dst}.bak.$(date +%Y%m%d%H%M%S)"
    log "Backing up $dst -> $bak"
    mv "$dst" "$bak"
  fi

  # Replace wrong symlink
  if [[ -L "$dst" ]]; then
    local cur
    cur="$(readlink "$dst")"
    if [[ "$cur" != "$src" ]]; then
      log "Updating symlink $dst -> $src"
      rm -f "$dst"
      ln -s "$src" "$dst"
    else
      log "Symlink OK: $dst"
    fi
    return 0
  fi

  log "Linking $dst -> $src"
  ln -s "$src" "$dst"
}

sync_dir_entries() {
  local src_root="$1" dst_root="$2"
  [[ -d "$src_root" ]] || return 0
  shopt -s dotglob nullglob
  for item in "$src_root"/*; do
    local base
    base="$(basename "$item")"
    # .zshrc holds machine-local secrets and is gitignored; the repo only
    # ships .zshrc.template. Skip the template itself (handled below).
    [[ "$base" == ".zshrc.template" ]] && continue
    link_one "$item" "$dst_root/$base"
  done
}

# Materialize a local .zshrc from the tracked template on first install.
# The live .zshrc is gitignored so per-machine secrets never get committed.
if [[ -f "$DOT/home/.zshrc.template" && ! -e "$DOT/home/.zshrc" ]]; then
  log "Creating dotfiles/home/.zshrc from template"
  cp "$DOT/home/.zshrc.template" "$DOT/home/.zshrc"
fi

log "Applying dotfiles via symlinks"
sync_dir_entries "$DOT/home"   "$HOME"
sync_dir_entries "$DOT/config" "$HOME/.config"
mkdir -p "$HOME/Pictures"
[[ -d "$DOT/Pictures/wallpapers" ]] && link_one "$DOT/Pictures/wallpapers" "$HOME/Pictures/wallpapers"
chmod +x "$HOME/.config/hypr/scripts/"*.sh 2>/dev/null || true

# Thorium's wrapper applies $XDG_CONFIG_HOME/thorium/thorium-flags.conf to
# every launch, including ones from the Noctalia launcher that bypass
# hypr/scripts/browser.sh. Seed it so the browser never falls back to XWayland
# (blurry on scaled monitors). ~/.config/thorium is the profile dir, so this
# file is generated rather than symlinked.
thorium_flags="$HOME/.config/thorium/thorium-flags.conf"
if [[ ! -f "$thorium_flags" ]]; then
  log "Creating $thorium_flags"
  mkdir -p "$(dirname "$thorium_flags")"
  echo "--enable-features=UseOzonePlatform --ozone-platform=wayland" > "$thorium_flags"
fi

# Claude Code only raises desktop notifications by itself in Ghostty, Kitty
# and iTerm2; in foot it stays silent when it waits for input. Merge a
# Notification hook (notify-send, shown by Noctalia) into the user settings.
# ~/.claude/settings.json holds per-machine state, so it is merged with jq
# rather than symlinked, and left alone once a notify-send hook is present.
claude_settings="$HOME/.claude/settings.json"
claude_hooks="$ROOT_DIR/config/claude-hooks.json"
if [[ -f "$claude_hooks" ]] && command -v jq >/dev/null 2>&1; then
  mkdir -p "$(dirname "$claude_settings")"
  [[ -s "$claude_settings" ]] || echo '{}' > "$claude_settings"
  if jq -e '[.hooks.Notification[]?.hooks[]?.command // "" | select(contains("notify-send"))] | length > 0' \
       "$claude_settings" >/dev/null 2>&1; then
    log "Claude Code notification hook OK"
  elif claude_merged="$(jq --slurpfile add "$claude_hooks" \
       '.hooks.Notification = ((.hooks.Notification // []) + $add[0].hooks.Notification)' \
       "$claude_settings" 2>/dev/null)"; then
    log "Adding Claude Code notification hook to $claude_settings"
    printf '%s\n' "$claude_merged" > "$claude_settings"
  else
    log "Skipping Claude Code notification hook ($claude_settings is not valid JSON)"
  fi
fi

# xdg-desktop-portal 1.22+ has Requisite=graphical-session.target. A bare
# Hyprland session never activates that target, so the portal fails to start
# and GTK/libadwaita apps fall back to the light theme. Provide a session
# target (started from hyprland.lua) that binds graphical-session.target.
mkdir -p "$HOME/.config/systemd/user"
session_target="$HOME/.config/systemd/user/hyprland-session.target"
if [[ ! -f "$session_target" ]]; then
  log "Creating systemd hyprland-session.target"
  cat > "$session_target" <<'EOF'
[Unit]
Description=Hyprland session
Documentation=man:systemd.special(7)
BindsTo=graphical-session.target
Wants=graphical-session-pre.target
After=graphical-session-pre.target
EOF
  systemctl --user daemon-reload 2>/dev/null || true
fi
if [[ -d "$HOME/.local/share/nvim-php-config" ]]; then
  link_one "$HOME/.local/share/nvim-php-config" "$HOME/.config/nvim"
else
  log "Skipping nvim link (repo not found yet): $HOME/.local/share/nvim-php-config"
fi
log "Dotfiles applied"
