#!/bin/zsh
# Startet Moonlight Society direkt (ohne Godot-Editor).
cd "$(dirname "$0")"
exec /Applications/Godot.app/Contents/MacOS/Godot --path .
