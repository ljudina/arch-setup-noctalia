#!/usr/bin/env bash
# Update only Mattermost (upstream tarball), without the rest of 60-tools.sh.
# Usage: scripts/update-mattermost.sh [--force]
#   --force  reinstall even when the latest release is already installed
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

case "${1:-}" in
  "") ;;
  --force)
    rm -f "${MATTERMOST_DIR:-$HOME/src/mattermost-desktop/client}/.release-tag"
    ;;
  *)
    echo "Usage: $0 [--force]" >&2
    exit 2
    ;;
esac

# shellcheck source=scripts/60-tools.sh
TOOLS_DEFINE_ONLY=1 source "$ROOT_DIR/scripts/60-tools.sh"

install_mattermost

if pgrep -f com.Mattermost.Desktop >/dev/null 2>&1; then
  warn "Mattermost is running: restart it to use the installed version"
fi
