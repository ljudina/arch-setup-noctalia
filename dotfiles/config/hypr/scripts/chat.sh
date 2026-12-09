#!/usr/bin/env bash
# Launch the Mattermost desktop client.
#
# Mattermost is installed by hand from the upstream Linux tarball, unpacked to
# ~/src/mattermost-desktop/client (override with MATTERMOST_DIR). It is not in
# config/paru.txt. A packaged mattermost-desktop on PATH is used as a fallback
# so machines that still have the AUR build keep working.
set -euo pipefail

client="${MATTERMOST_DIR:-$HOME/src/mattermost-desktop/client}/com.Mattermost.Desktop"

if [[ -x "$client" ]]; then
  exec "$client" "$@"
fi

if command -v mattermost-desktop >/dev/null 2>&1; then
  exec mattermost-desktop "$@"
fi

echo "chat.sh: Mattermost not found at $client and no mattermost-desktop on PATH" >&2
exit 127
