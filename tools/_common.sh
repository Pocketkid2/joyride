# Finds Godot: $GODOT, or whatever is on the path or in the usual places.
cd "$(dirname "$0")/.." || exit 1
if [ -z "${GODOT:-}" ]; then
	for g in godot godot4 /Applications/Godot.app/Contents/MacOS/Godot; do
		if command -v "$g" > /dev/null 2>&1; then GODOT=$g; break; fi
	done
fi
if [ -z "${GODOT:-}" ]; then
	echo "Godot 4.8 or later is needed: https://godotengine.org/download" >&2
	echo "If it is somewhere unusual: GODOT=/path/to/godot $0" >&2
	exit 1
fi
[ -d .godot ] || "$GODOT" --headless --path . --import > /dev/null 2>&1
