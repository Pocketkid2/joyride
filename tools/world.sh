#!/bin/sh
# Makes the island anew: world/island.bin, which the game and the server play on, and
# world/island_picture.bin, what it looks like from far away. Takes about a minute.
# Needed after changing anything in tools/world; what it made is kept in git.
#   tools/world.sh            both
#   tools/world.sh picture    only the picture, after changing colours
. "$(dirname "$0")/_common.sh"
if [ "${1:-}" != "picture" ]; then
	"$GODOT" --headless --path . -s tools/world/bake.gd
fi
"$GODOT" --headless --path . -s tools/world/picture.gd
