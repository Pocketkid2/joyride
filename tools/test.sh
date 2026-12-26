#!/bin/sh
# Everything that can be checked without a window. tools/test.sh police runs only
# the tests with that word in their name.
. "$(dirname "$0")/_common.sh"
"$GODOT" --headless --path . --import > /dev/null 2>&1
"$GODOT" --headless --path . -s tests/check_scripts.gd || exit 1
out=$("$GODOT" --headless --path . -s tests/run_tests.gd -- "--only=${1:-}" 2>&1)
code=$?
echo "$out" | grep -vE "Joyride server on|joined\.|left\.|could not join|^  (client|server): |^$|^Godot Engine"
echo "$out" | grep -q "SCRIPT ERROR" && exit 1
exit $code
