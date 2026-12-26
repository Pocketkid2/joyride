#!/bin/sh
# Start the game. Options go to it: tools/play.sh --play --preset=0
. "$(dirname "$0")/_common.sh"
exec "$GODOT" --path . -- "$@"
