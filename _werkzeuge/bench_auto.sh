#!/bin/zsh
# AUTO-Praxistest mit Fenster (ca. 3 Minuten). Ergebnis: _werkzeuge/bench_auto_ergebnis.txt
# Der echte Spielstand wird vorher gesichert und danach wiederhergestellt, damit der Test nichts veraendert.
cd "$(dirname "$0")/.."
SAVE="$HOME/Library/Application Support/Godot/app_userdata/Moonlight Society/moonlight_society_save.json"
BACKUP="/tmp/moonlight_society_save_backup.json"
if [ -f "$SAVE" ]; then cp "$SAVE" "$BACKUP"; fi
restore() { if [ -f "$BACKUP" ]; then cp "$BACKUP" "$SAVE"; fi }
trap restore EXIT
/Applications/Godot.app/Contents/MacOS/Godot --path . -s _werkzeuge/bench_auto.gd --resolution 1600x900
