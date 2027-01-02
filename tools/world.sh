#!/bin/sh
# Makes the island anew: world/island.bin, which the game and the server play on, and
# world/island_picture.bin, what it looks like from far away. Takes three minutes.
# Needed after changing anything in tools/world; what it made is kept in git.
#   tools/world.sh            both
#   tools/world.sh picture    only the picture, after changing colours
. "$(dirname "$0")/_common.sh"
if [ "${1:-}" != "picture" ]; then
	"$GODOT" --headless --path . -s tools/world/bake.gd
	"$GODOT" --headless --path . -s tools/world/hangars.gd
	"$GODOT" --headless --path . -s tools/world/pumps.gd
	"$GODOT" --headless --path . -s tools/world/base.gd
	"$GODOT" --headless --path . -s tools/world/mod_shops.gd
	"$GODOT" --headless --path . -s tools/world/street_trees.gd
fi
"$GODOT" --headless --path . -s tools/world/picture.gd
