#!/bin/zsh
# Verkehrs-Test ohne Fenster (Stillstand, Ruck, Autobahn).
cd "$(dirname "$0")/.."
exec /Applications/Godot.app/Contents/MacOS/Godot --headless --path . -s _werkzeuge/traffic_check.gd
