#!/usr/bin/env python3
"""Writes into shared/sim/car_db.gd how large the cars are, where their axles are and how far
apart the wheels, as measured by tools/models/cars.gd (shared/sim/car_shapes.gd)."""
import re

shapes = open("shared/sim/car_shapes.gd").read()
size = re.findall(r"size = Vector3\(([\d.]+), ([\d.]+), ([\d.]+)\)", shapes)
found = {
    "HALF_WIDE": [s[0] for s in size],
    "HIGH": [s[1] for s in size],
    "HALF_LONG": [s[2] for s in size],
    "BASE": re.findall(r"base = ([\d.]+)", shapes),
    "TRACK": re.findall(r"track = ([\d.]+)", shapes),
}
path = "shared/sim/car_db.gd"
text = open(path).read()
for name, values in found.items():
    assert len(values) == len(size)
    line = re.search(r"const %s: Array\[float\] = \[(.*?)(,?)(\]?)\n" % name, text)
    text = text[: line.start(1)] + ", ".join("%g" % float(v) for v in values) + text[line.end(1) :]
open(path, "w").write(text)
