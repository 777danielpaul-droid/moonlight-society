#!/bin/zsh
# Szenen-Profil (welche Unterteile der Stadt kosten bei Nacht GPU-Zeit?) mit Fenster, ca. 8-10 Minuten.
# Ergebnis: _werkzeuge/bench_scene_parts_ergebnis.txt. Der echte Spielstand wird gesichert und danach wiederhergestellt.
# Voraussetzung: Bildschirm entsperrt. Bei gesperrtem Bildschirm drosselt macOS das Fenster; der Test bricht dann ab.
cd "$(dirname "$0")/.."
SAVE="$HOME/Library/Application Support/Godot/app_userdata/Moonlight Society/moonlight_society_save.json"
BACKUP="/tmp/moonlight_society_save_backup.json"
if [ -f "$SAVE" ]; then cp "$SAVE" "$BACKUP"; fi
restore() { if [ -f "$BACKUP" ]; then cp "$BACKUP" "$SAVE"; fi }
trap restore EXIT
# caffeinate -dimsu: Display, Leerlauf und System wach halten, solange der Test laeuft
caffeinate -dimsu /Applications/Godot.app/Contents/MacOS/Godot --path . -s _werkzeuge/bench_scene_parts.gd --resolution 1600x900
