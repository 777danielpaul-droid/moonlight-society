#!/bin/zsh
# Skalierungstest der Society-Simulation (ohne Fenster). Ergebnis: _werkzeuge/bench_society_ergebnis.txt
cd "$(dirname "$0")/.."
exec /Applications/Godot.app/Contents/MacOS/Godot --headless --path . -s _werkzeuge/bench_society.gd
