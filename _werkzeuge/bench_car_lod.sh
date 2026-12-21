#!/bin/zsh
# Auto-Profil (woraus besteht ein NPC-Auto, was kostet GPU-Zeit?) mit Fenster, ca. 2 Minuten.
# Ergebnis: _werkzeuge/bench_car_lod_ergebnis.txt. Der echte Spielstand wird gesichert und danach wiederhergestellt.
cd "$(dirname "$0")/.."
SAVE="$HOME/Library/Application Support/Godot/app_userdata/Moonlight Society/moonlight_society_save.json"
BACKUP="/tmp/moonlight_society_save_backup.json"
if [ -f "$SAVE" ]; then cp "$SAVE" "$BACKUP"; fi
restore() { if [ -f "$BACKUP" ]; then cp "$BACKUP" "$SAVE"; fi }
trap restore EXIT
/Applications/Godot.app/Contents/MacOS/Godot --path . -s _werkzeuge/bench_car_lod.gd --resolution 1600x900
