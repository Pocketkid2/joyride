#!/bin/sh
# Everything that can be checked without a window. tools/test.sh police runs only
# the tests with that word in their name, and tools/test.sh --part=1/4 a quarter of all.
. "$(dirname "$0")/_common.sh"
"$GODOT" --headless --path . --import > /dev/null 2>&1
"$GODOT" --headless --path . -s tests/check_scripts.gd || exit 1
case "${1:-}" in --*) which=$1 ;; *) which="--only=${1:-}" ;; esac
out=$("$GODOT" --headless --path . -s tests/run_tests.gd -- "$which" 2>&1)
code=$?
echo "$out" | grep -vE "Joyride server on|joined\.|left\.|could not join|^  (client|server): |^$|^Godot Engine"
echo "$out" | grep -q "SCRIPT ERROR" && exit 1
exit $code
