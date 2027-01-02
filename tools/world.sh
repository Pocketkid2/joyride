#!/bin/sh
# Makes the island anew: world/island.bin, which the game and the server play on,
# world/homes.bin, the homes on it that one can buy and go into, and
# world/island_picture.bin, what it looks like from far away. Takes eight minutes.
# Needed after changing anything in tools/world; what it made is kept in git.
#   tools/world.sh            both
#   tools/world.sh picture    only the picture, after changing colours
. "$(dirname "$0")/_common.sh"
if [ "${1:-}" != "picture" ]; then
	rm -f world/homes.bin # what is in there would be taken for a part of the new island
	"$GODOT" --headless --path . -s tools/world/bake.gd
	"$GODOT" --headless --path . -s tools/world/hangars.gd
	"$GODOT" --headless --path . -s tools/world/pumps.gd
	"$GODOT" --headless --path . -s tools/world/base.gd
	"$GODOT" --headless --path . -s tools/world/mod_shops.gd
	"$GODOT" --headless --path . -s tools/world/street_trees.gd
	"$GODOT" --headless --path . -s tools/world/sands.gd
	"$GODOT" --headless --path . -s tools/world/homes.gd
fi
"$GODOT" --headless --path . -s tools/world/picture.gd
