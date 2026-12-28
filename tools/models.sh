#!/bin/sh
# Makes the models the game loads anew, out of ones that others gave away: see
# client/models/CREDITS.md. What it made is kept in git, so this is needed only after
# changing anything in tools/models. It opens a window, for it takes pictures.
#   tools/models.sh plants FOLDER     client/models/plants.bin; downloads go to FOLDER
. "$(dirname "$0")/_common.sh"
case "${1:-}" in
	plants)
		[ -n "${2:-}" ] || { echo "Where should the downloads go? tools/models.sh plants FOLDER" >&2; exit 1; }
		python3 -I tools/models/get.py "$2" || exit 1
		FOLDER=$(cd "$2" && pwd) "$GODOT" --path . -s tools/models/plants.gd 2>&1 | grep -v "Can't open file\|no data to load\|^ \|^$"
		;;
	*) sed -n '2,5s/^# //p' "$0" ;;
esac
