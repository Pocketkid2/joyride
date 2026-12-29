#!/bin/sh
# Makes the models the game loads anew, out of ones that others gave away: see
# client/models/CREDITS.md. What it made is kept in git, so this is needed only after
# changing anything in tools/models. It opens a window, for it takes pictures.
#   tools/models.sh plants FOLDER     client/models/plants.bin; downloads go to FOLDER
#   tools/models.sh cars FOLDER       client/models/cars.bin and shared/sim/car_shapes.gd;
#                                     then see tools/lean_table.gd
#   tools/models.sh people FOLDER     client/models/people.bin
. "$(dirname "$0")/_common.sh"
case "${1:-}" in
	plants|cars|people)
		[ -n "${2:-}" ] || { echo "Where should the downloads go? tools/models.sh $1 FOLDER" >&2; exit 1; }
		python3 -I "tools/models/get_$1.py" "$2" || exit 1
		FOLDER=$(cd "$2" && pwd) "$GODOT" --path . -s "tools/models/$1.gd" 2>&1 | grep -v "Can't open file\|no data to load\|^ \|^$"
		;;
	*) sed -n '2,8s/^# //p' "$0" ;;
esac
