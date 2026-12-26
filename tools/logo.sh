#!/bin/sh
# Draws the icon, the start picture and the name again after a change in
# assets/logo/source/draw.py.
. "$(dirname "$0")/_common.sh"
at=$(mktemp -d)
logo=$(pwd)/assets/logo
python3 "$logo/source/draw.py" "$at" || exit 1
"$GODOT" --headless --path "$at" -s "$logo/source/render.gd" -- "$at/icon.svg" "$logo/icon.png" 1 \
	"$at/start.svg" "$logo/start.png" 1 "$at/title.svg" "$logo/title.png" 1 | grep png
rm -r "$at"
