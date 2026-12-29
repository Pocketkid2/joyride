#!/usr/bin/env python3
"""Downloads what tools/models/plants.gd makes the trees of: models and a picture from
Poly Haven (CC0), 520 MB, without the maps the game has no use for.

    python3 -I tools/models/get_plants.py FOLDER
"""
import json
import os
import sys
import urllib.request

# What it is called there, and whether it says which part of a leaf's picture is leaf.
MODELS = {
    "tree_small_02": True,
    "island_tree_01": True,
    "island_tree_02": False,
    "jacaranda_tree": True,
    "fir_sapling_medium": False,
    "searsia_lucida": True,
    "searsia_burchellii": True,
    "namaqualand_boulder_04": False,
    "boulder_01": False,
}
ROCK = "rock_boulder_dry"
FROM = "https://dl.polyhaven.org/"


def ask(url):
    with urllib.request.urlopen(urllib.request.Request(url, headers={"User-Agent": "generic-client/1.0"})) as r:
        return r.read()


def fetch(url, to, size):
    if os.path.exists(to) and os.path.getsize(to) == size:
        return
    if not url.startswith(FROM):
        sys.exit("Not from where it should be: " + url)
    os.makedirs(os.path.dirname(to), exist_ok=True)
    with open(to, "wb") as f:
        f.write(ask(url))


def main():
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    folder = os.path.abspath(sys.argv[1])
    for name, mask in MODELS.items():
        files = json.loads(ask("https://api.polyhaven.com/files/" + name))
        model = files["gltf"]["1k"]["gltf"]
        fetch(model["url"], os.path.join(folder, name, "m.gltf"), model["size"])
        for path, part in model["include"].items():
            if ".." in path or path.startswith("/"):
                sys.exit("An odd path: " + path)
            if "_nor_" not in path and "_arm_" not in path: # only how light falls on them
                fetch(part["url"], os.path.join(folder, name, path), part["size"])
        if mask:
            key = next(k for k in files if k.lower().endswith("alpha"))
            picture = files[key]["1k"]["png"]
            fetch(picture["url"], os.path.join(folder, name, "alpha.png"), picture["size"])
        print(name)
    picture = json.loads(ask("https://api.polyhaven.com/files/" + ROCK))["Diffuse"]["1k"]["jpg"]
    fetch(picture["url"], os.path.join(folder, "rock.jpg"), picture["size"])


main()
