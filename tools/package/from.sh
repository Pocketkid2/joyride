#!/bin/sh
# What the last commit has of everything that ends up in a download, as a short number.
# The build id leaves out pictures; this does not.
# Outside of git there is no last commit to tell apart from another, so it is 0.
git rev-parse -q --verify HEAD > /dev/null 2>&1 || { echo 0; exit 0; }
git ls-tree -r HEAD -- main.gd main.tscn project.godot assets boot client server shared \
	tools/package.sh tools/package .github/workflows/release.yml | git hash-object --stdin | cut -c 1-12
