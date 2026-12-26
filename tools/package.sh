#!/bin/sh
# Packs the game for people without Godot: a download for each system, which gets every
# later version by itself (see boot/starter.gd). GitHub runs this for every version
# (.github/workflows/release.yml), so there is little need to do it by hand.
#
#   tools/package.sh [folder]     where to put it all; build/ unless you say
#
# It takes Godot's export templates (Editor > Manage Export Templates).
. "$(dirname "$0")/_common.sh"
OUT=${1:-build}
mkdir -p "$OUT" && OUT=$(cd "$OUT" && pwd) || exit 1
STAGE=$OUT/project
rm -rf "$OUT/project"
mkdir -p "$STAGE"
touch "$OUT/.gdignore"
set -e

# A copy to work in, with everything git knows of or would add; or without git, all
# there is.
if git rev-parse --is-inside-work-tree > /dev/null 2>&1; then
	git ls-files -co --exclude-standard
else
	find . -type f ! -path "./.godot/*" ! -path "./build/*" ! -path "./.git/*" ! -name .DS_Store | sed 's|^\./||'
fi | while IFS= read -r f; do [ ! -f "$f" ] || printf '%s\n' "$f"; done > "$OUT/files.txt"
tar -cf - -T "$OUT/files.txt" | tar -xf - -C "$STAGE"
rm "$OUT/files.txt"
cp -R .godot "$STAGE/.godot"
cp tools/package/presets.cfg "$STAGE/export_presets.cfg"

# Godot says little about what went wrong, and ends with 0 all the same.
run() {
	"$GODOT" --headless --path "$STAGE" "$@" > "$OUT/log.txt" 2>&1 || { cat "$OUT/log.txt"; exit 1; }
	grep -A 2 "ERROR" "$OUT/log.txt" || true
}
made() {
	[ -s "$1" ] && return
	cat "$OUT/log.txt"
	echo "Godot did not make $1" >&2
	exit 1
}
sha256() { if command -v sha256sum >/dev/null 2>&1; then sha256sum "$1"; else shasum -a 256 "$1"; fi | cut -d ' ' -f 1; }

# Scripts that are newer than what Godot last looked at.
run --import

# The game, and what there is to know about it.
run -- --write-build-id
made "$STAGE/build_id.txt"
# A test may want another version to update to.
[ -n "$JOYRIDE_STAMP" ] && printf '%s\n' "$JOYRIDE_STAMP" > "$STAGE/build_id.txt"
ID=$(tr -d '\r\n' < "$STAGE/build_id.txt")
rm -f "$OUT/game.pck"
run --export-pack Game "$OUT/game.pck"
made "$OUT/game.pck"
NEEDED=$(sed -n 's/^const NEEDED := \([0-9]*\).*/\1/p' boot/starter.gd)
printf '{"id": "%s", "made": %s, "starter": %s, "size": %s, "sha256": "%s", "from": "%s"}\n' "$ID" "$(date +%s)" "$NEEDED" \
	"$(($(wc -c < "$OUT/game.pck")))" "$(sha256 "$OUT/game.pck")" "$(sh tools/package/from.sh)" > "$OUT/update.json"
echo "Packed $ID"
[ "$2" = "game" ] && { rm -rf "$STAGE"; exit 0; }

# The starter for each system, with that game in it.
cp "$OUT/game.pck" "$STAGE/game.pck"
cp "$OUT/update.json" "$STAGE/game.json"
for system in windows linux linux-arm64; do
	rm -rf "$OUT/$system"
	mkdir -p "$OUT/$system/Joyride"
done
run --export-release Windows "$OUT/windows/Joyride/Joyride.exe"
made "$OUT/windows/Joyride/Joyride.exe"
run --export-release Linux "$OUT/linux/Joyride/Joyride"
made "$OUT/linux/Joyride/Joyride"
run --export-release "Linux ARM" "$OUT/linux-arm64/Joyride/Joyride"
made "$OUT/linux-arm64/Joyride/Joyride"
rm -f "$OUT"/Joyride-*
run --export-release macOS "$OUT/Joyride-mac.zip"
made "$OUT/Joyride-mac.zip"
(cd tools/package && zip -q -9 "$OUT/Joyride-mac.zip" "Host a server.command")
cp "tools/package/Host a server.bat" "$OUT/windows/Joyride/"
(cd "$OUT/windows/Joyride" && zip -q -9 ../../Joyride-windows.zip *)
for system in linux linux-arm64; do
	cp tools/package/host-a-server.sh "$OUT/$system/Joyride/"
	chmod +x "$OUT/$system/Joyride/"*
	cp tools/package/joyride.service "$OUT/$system/Joyride/"
	tar -czf "$OUT/Joyride-$system.tar.gz" -C "$OUT/$system" Joyride
	rm -r "$OUT/$system"
done
rm -r "$OUT/windows" "$STAGE" "$OUT/log.txt"
ls -l "$OUT"
