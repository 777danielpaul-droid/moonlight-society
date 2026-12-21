#!/bin/zsh
# Render-Profil der Stadt mit Fenster. Ergebnis: _werkzeuge/bench_render_ergebnis.txt
cd "$(dirname "$0")/.."
exec /Applications/Godot.app/Contents/MacOS/Godot --path . -s _werkzeuge/bench_render.gd --resolution 1600x900
