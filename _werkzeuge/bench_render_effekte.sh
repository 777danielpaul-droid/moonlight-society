#!/bin/zsh
# Render-Profil Teil 2 (einzelne Effekte, Lichter, Aufloesung) mit Fenster. Ergebnis: _werkzeuge/bench_render_effekte_ergebnis.txt
cd "$(dirname "$0")/.."
exec /Applications/Godot.app/Contents/MacOS/Godot --path . -s _werkzeuge/bench_render_effekte.gd --resolution 1600x900
