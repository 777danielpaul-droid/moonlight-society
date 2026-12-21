#!/bin/sh
# Fuehrt alle Society-/Gossip-Tests aus (Smoketest, Gossip-Kern, Integration in der Spielwelt).
# Der Integrationstest schreibt in die echten Spielstaende; deshalb wird user:// vorher gesichert und danach
# wiederhergestellt. Optional: GODOT=/pfad/zu/godot sh run_social_tests.sh
cd "$(dirname "$0")/../../.." || exit 1
GODOT="${GODOT:-godot}"
if [ "$(uname)" = "Darwin" ]; then
	USER_DIR="$HOME/Library/Application Support/Godot/app_userdata/Moonlight Society"
else
	USER_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/godot/app_userdata/Moonlight Society"
fi
BACKUP="$(mktemp -d)"
[ -d "$USER_DIR" ] && cp -R "$USER_DIR/." "$BACKUP/"
status=0
"$GODOT" --headless --path . -s scripts/sim/tests/sim_smoke_test.gd || status=1
"$GODOT" --headless --path . -s scripts/sim/tests/gossip_test.gd || status=1
"$GODOT" --headless --path . res://scripts/sim/tests/social_integration_test.tscn || status=1
rm -rf "$USER_DIR"
mkdir -p "$USER_DIR"
cp -R "$BACKUP/." "$USER_DIR/"
rm -rf "$BACKUP"
exit $status
