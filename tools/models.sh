#!/bin/sh
# Makes the models the game loads anew, out of ones that others gave away: see
# client/models/CREDITS.md. What it made is kept in git, so this is needed only after
# changing anything in tools/models. It opens a window, for it takes pictures.
#   tools/models.sh plants FOLDER     client/models/plants.bin; downloads go to FOLDER
#   tools/models.sh cars FOLDER       client/models/cars.bin and shared/sim/car_shapes.gd, out of
#                                     nothing but tools/models/car_list.gd; FOLDER is for what is
#                                     half done. Then see tools/lean_table.gd
#   tools/models.sh people FOLDER     client/models/people.bin
#   tools/models.sh moves FOLDER      client/models/moves.bin: how people walk, run and stand
. "$(dirname "$0")/_common.sh"
case "${1:-}" in
	cars)
		[ -n "${2:-}" ] || { echo "Where should the single cars go? tools/models.sh cars FOLDER" >&2; exit 1; }
		mkdir -p "$2" && FOLDER=$(cd "$2" && pwd) && export FOLDER GODOT || exit 1
		rm -f "$FOLDER"/car_[0-9]*.bin
		i=0
		while [ $i -lt 20 ]; do echo $i; i=$((i + 1)); done |
			xargs -P "${JOBS:-4}" -I{} sh -c 'ONLY={} DIR="$FOLDER" "$GODOT" --headless --path . -s tools/models/cars.gd 2>&1 | grep triangles'
		[ "$(ls "$FOLDER"/car_[0-9]*.bin | wc -l)" -eq 20 ] || { echo "Not every car was made: try again" >&2; exit 1; }
		FROM="$FOLDER" "$GODOT" --path . -s tools/models/cars.gd 2>&1 | grep "MB in the file" || exit 1
		python3 -I tools/models/sizes.py
		;;
	plants|people|moves)
		[ -n "${2:-}" ] || { echo "Where should the downloads go? tools/models.sh $1 FOLDER" >&2; exit 1; }
		get=$1
		[ "$1" = moves ] && get=people
		python3 -I "tools/models/get_$get.py" "$2" || exit 1
		FOLDER=$(cd "$2" && pwd) "$GODOT" --path . -s "tools/models/$1.gd" 2>&1 | grep -v "Can't open file\|no data to load\|^ \|^$"
		;;
	*) sed -n '2,11s/^# //p' "$0" ;;
esac
