#!/bin/sh
# Run a server without a window: tools/server.sh --port=27665 --city=1 --stats
. "$(dirname "$0")/_common.sh"
exec "$GODOT" --headless --path . -- --server "$@"
