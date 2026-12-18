#!/bin/bash
# Usage: scripts/install.sh [--restart]. Builds ARemote and installs it to ~/Applications (override: INSTALL_DIR).
# --restart also quits the running ARemote and opens the installed copy.
set -euo pipefail
cd "$(dirname "$0")/.."
DIR="${INSTALL_DIR:-$HOME/Applications}"
./scripts/build.sh ARemote
mkdir -p "$DIR"
NEW="$DIR/.ARemote.new.app"
rm -rf "$NEW"
ditto dist/ARemote.app "$NEW"
codesign --verify --strict "$NEW"
rm -rf "$DIR/ARemote.app"
mv "$NEW" "$DIR/ARemote.app"
echo "Installed: $DIR/ARemote.app"
if [ "${1:-}" = "--restart" ]; then
  pkill -x ARemote || true
  for _ in $(seq 1 50); do pgrep -x ARemote >/dev/null || break; sleep 0.1; done
  open "$DIR/ARemote.app"
elif pgrep -x ARemote >/dev/null; then
  echo "ARemote is still running: quit it and open the installed copy."
fi
