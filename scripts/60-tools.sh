#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "$ROOT_DIR/scripts/lib.sh"

install_atuin() {
  if command -v atuin >/dev/null 2>&1; then
    log "Atuin already installed"
    return 0
  fi
  log "Installing Atuin"
  curl --proto '=https' --tlsv1.2 -LsSf https://setup.atuin.sh | sh
}

install_go_tools() {
  if ! command -v go >/dev/null 2>&1; then
    warn "Go not found, skipping Go tools"
    return 0
  fi

  log "Installing Go tools (templ, air)"
  go install github.com/a-h/templ/cmd/templ@latest
  go install github.com/air-verse/air@latest
}

install_mattermost() {
  # Mattermost desktop from the upstream release tarball (not the AUR build),
  # unpacked to ~/src/mattermost-desktop/client, where hypr/scripts/chat.sh
  # looks for it. Installs the latest release and upgrades on later runs; the
  # installed tag is recorded in .release-tag inside the client directory.
  # Any failure only warns, so an offline run does not abort the installer.
  local client_dir="${MATTERMOST_DIR:-$HOME/src/mattermost-desktop/client}"
  local repo_url="https://github.com/mattermost/desktop"
  local arch tag version current tmp desktop_file

  case "$(uname -m)" in
    x86_64) arch="x64" ;;
    aarch64) arch="arm64" ;;
    *)
      warn "Mattermost: no upstream tarball for $(uname -m), skipping"
      return 0
      ;;
  esac

  # releases/latest redirects to releases/tag/<tag>; this avoids the rate
  # limited API and needs no JSON parser.
  tag="$(curl -fsSLI -o /dev/null -w '%{url_effective}' "$repo_url/releases/latest" 2>/dev/null || true)"
  tag="${tag##*/}"
  if [[ ! "$tag" =~ ^v[0-9]+(\.[0-9]+)+$ ]]; then
    warn "Mattermost: could not resolve the latest release, skipping"
    return 0
  fi
  version="${tag#v}"

  current="$(cat "$client_dir/.release-tag" 2>/dev/null || true)"
  if [[ "$current" == "$tag" && -x "$client_dir/com.Mattermost.Desktop" ]]; then
    log "Mattermost $tag already installed"
  else
    log "Installing Mattermost $tag to $client_dir"
    mkdir -p "$(dirname "$client_dir")"
    # Unpack next to the target so the final swap is a rename on one filesystem.
    tmp="$(mktemp -d "$(dirname "$client_dir")/.mattermost.XXXXXX")"
    if ! curl -fsSL "$repo_url/releases/download/$tag/mattermost-desktop-$version-linux-$arch.tar.gz" \
      | tar -xz -C "$tmp" --strip-components=1 \
      || [[ ! -x "$tmp/com.Mattermost.Desktop" ]]; then
      rm -rf "$tmp"
      warn "Mattermost: download or unpack of $tag failed, keeping the current install"
      return 0
    fi
    printf '%s\n' "$tag" >"$tmp/.release-tag"
    chmod 755 "$tmp"
    # A running client keeps its already opened files; the new version is
    # used from the next start.
    rm -rf "$client_dir.old"
    if [[ -e "$client_dir" ]]; then
      mv "$client_dir" "$client_dir.old"
    fi
    mv "$tmp" "$client_dir"
    rm -rf "$client_dir.old"
  fi

  # Same entry the tarball's create_desktop_file.sh generates.
  desktop_file="$HOME/.local/share/applications/com.Mattermost.Desktop.desktop"
  mkdir -p "$(dirname "$desktop_file")"
  cat >"$desktop_file" <<EOF
[Desktop Entry]
Name=Mattermost
Comment=Mattermost Desktop application for Linux
Exec="$client_dir/com.Mattermost.Desktop" %U
Terminal=false
Type=Application
MimeType=x-scheme-handler/mattermost
Icon=$client_dir/app_icon.png
Categories=Network;InstantMessaging;
StartupWMClass=com.Mattermost.Desktop
EOF
}

remove_noctalia_v4() {
  # Noctalia v5 is a native rewrite packaged as "noctalia" in extra. The v4
  # Quickshell packages and their helpers are no longer used by this setup.
  # CachyOS still ships noctalia-shell 4.x in its [cachyos] repo, so this also
  # covers a CachyOS install that picked it up.
  # Removed one at a time so a package with other dependants does not block
  # the rest. -Rns also drops deps that become orphans (e.g. qt6-multimedia).
  local pkg
  for pkg in noctalia-shell noctalia-qs cliphist matugen wl-clip-persist; do
    pacman -Q "$pkg" >/dev/null 2>&1 || continue
    log "Removing Noctalia v4 leftover: $pkg"
    sudo pacman -Rns --noconfirm "$pkg" || warn "Could not remove $pkg (check dependants)"
  done
}

warn_uwsm_session() {
  # CachyOS's Hyprland profile installs uwsm and a greeter offering a
  # "Hyprland (UWSM)" session. hyprland.lua copes with it, but the plain
  # "Hyprland" session matches how this setup is tested.
  if pacman -Q uwsm >/dev/null 2>&1; then
    warn "uwsm is installed: pick the plain \"Hyprland\" session in the greeter, not \"Hyprland (UWSM)\""
  fi
}

setup_noctalia() {
  if ! command -v noctalia >/dev/null 2>&1; then
    warn "noctalia not found (should be installed from config/pacman.txt). Skipping setup."
    return 0
  fi
  # Noctalia is started from the Hyprland startup event in hyprland.lua and
  # reads every *.toml in ~/.config/noctalia (symlinked from dotfiles/config).
  log "Noctalia v5 present: $(noctalia --version 2>/dev/null | head -1)"
}

set_gnome_dark() {
  if ! command -v gsettings >/dev/null 2>&1; then
    warn "gsettings not available, skipping GNOME dark mode"
    return 0
  fi
  log "Setting GNOME color-scheme prefer-dark (if schema exists)"
  gsettings set org.gnome.desktop.interface color-scheme 'prefer-dark' 2>/dev/null || true
}

# update-mattermost.sh sources this file only for the functions above.
if [[ -n "${TOOLS_DEFINE_ONLY:-}" ]]; then
  return 0
fi

install_atuin
install_go_tools
install_mattermost
remove_noctalia_v4
setup_noctalia
warn_uwsm_session
set_gnome_dark
