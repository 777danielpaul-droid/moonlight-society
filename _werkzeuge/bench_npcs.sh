#!/bin/zsh
# Misst mit Fenster, was zusaetzliche sichtbare 3D-NPCs kosten. Ergebnis: _werkzeuge/bench_npcs_ergebnis.txt
cd "$(dirname "$0")/.."
exec /Applications/Godot.app/Contents/MacOS/Godot --path . -s _werkzeuge/bench_npcs.gd --resolution 1600x900
