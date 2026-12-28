class_name CraftDB
extends RefCounted
## What only boats have, a column for each, beginning with the first of them; the functions
## below answer for planes and helicopters too, whose columns are in AirDB. What
## they share with cars, such as their size and seats, is in CarDB. How they move is in
## BoatMotor, and how they look in client/craft_kit.gd.
##
## Every boat is drawn after one of its kind that exists: its length, its width, how high its
## sides stand out of the water, where one stands at the wheel. A boat's own place is
## in the middle of it, at the water line.

const FIRST := CarDB.SPRAT

const PUSH: Array[float] = [6.5, 2.6, 4.4, 3.9, 5.2, 2.3, 0.7, 0.5, 0.75] ## m/s² that its engines give it
const LAG: Array[float] = [2.6, 1.8, 1.6, 1.3, 1.2, 0.9, 0.7, 0.5, 0.4] ## how much of all its power they gain in a second
const BACK: Array[float] = [3.0, 3.0, 4.0, 4.0, 4.5, 3.5, 2.0, 2.5, 3.0] ## m/s in reverse
const DRAFT: Array[float] = [0.3, 0.18, 0.4, 0.5, 0.55, 0.8, 1.7, 1.9, 1.7] ## how deep it goes
const SOFT: Array[float] = [0.22, 0.3, 0.4, 0.5, 0.5, 0.7, 0.8, 1.6, 1.6] ## metres it has to be pushed down until the water carries twice its weight
const RISE: Array[float] = [0.2, 0.1, 0.24, 0.28, 0.32, 0.25, 0.0, 0.0, 0.1] ## metres it comes up when it is fast
const TRIM: Array[float] = [0.1, 0.08, 0.09, 0.075, 0.07, 0.05, 0.0, 0.01, 0.015] ## and how far its bow does, in radians
const BANK: Array[float] = [0.5, 0.1, 0.26, 0.24, 0.24, 0.1, -0.16, -0.06, -0.045] ## how far it leans into a bend, or out of it
const SIDE: Array[float] = [9.0, 3.6, 6.8, 5.6, 6.2, 3.0, 0.9, 0.55, 1.2] ## m/s² to the side at the most
const TIGHT: Array[float] = [3.5, 4.5, 6.0, 8.0, 12.0, 11.0, 10.0, 24.0, 38.0] ## metres: the smallest circle it can go in
const QUICK: Array[float] = [5.0, 3.4, 3.0, 2.4, 2.0, 1.5, 1.3, 0.8, 0.6] ## how soon it follows the wheel, per second
const KEEL: Array[float] = [2.3, 2.5, 2.4, 2.2, 1.8, 2.0, 1.6, 1.0, 0.8] ## how little it slips sideways, per second
const TALL: Array[float] = [1.2, 0.9, 1.6, 2.5, 1.2, 3.1, 1.6, 5.5, 6.6] ## how far up it is solid, for bridges and piers
const MAST: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 14.6, 8.0, 9.2] ## and how high something thin stands up
const HOLDS: Array[float] = [7.0, 9.0, 9.0, 13.0, 16.0, 99.0, 99.0, 99.0, 99.0] ## m/s lost at once that throw people out over the bow

## Where people are in it: to the right of its middle, above the water and towards the stern. For
## somebody who sits that is where they sit, for the others what they stand on. The first is
## at the wheel.
enum { SITS, STANDS, RIDES }
const SEATS: Array[Array] = [
	[Vector3(0, 0.62, 0.12), Vector3(0, 0.66, 0.68)],
	[Vector3(0.3, 0.44, 1.62), Vector3(-0.42, 0.44, 0.35), Vector3(0.42, 0.44, 0.35), Vector3(0, 0.48, -1.2)],
	[Vector3(0, 0.98, 0.62), Vector3(0, 0.98, 1.42), Vector3(-0.98, 0.72, -0.7), Vector3(0.98, 0.72, -0.7)],
	[Vector3(-0.36, 0.42, 0.62), Vector3(0.36, 0.42, 0.62), Vector3(-0.55, 0.9, -1.9), Vector3(0.55, 0.9, -1.9)],
	[Vector3(0.44, 0.62, 1.15), Vector3(-0.44, 0.62, 1.15), Vector3(0.44, 0.62, 2.25), Vector3(-0.44, 0.62, 2.25)],
	[Vector3(0.62, 0.78, -0.35), Vector3(-0.68, 1.3, -0.2), Vector3(0.7, 1.05, 4.05), Vector3(-0.7, 1.05, 4.05)],
	[Vector3(0, 0.42, 4.35), Vector3(0.95, 0.86, 2.6), Vector3(-0.95, 0.86, 2.6), Vector3(0.95, 0.86, 1.8)],
	[Vector3(0.5, 2.33, -3.36), Vector3(-0.7, 2.33, -3.2), Vector3(1.3, 1.0, 1.6), Vector3(-1.3, 1.0, 2.6)],
	[Vector3(0.75, 4.55, -3.02), Vector3(-0.75, 4.55, -2.9), Vector3(1.1, 2.38, 11.1), Vector3(-1.1, 2.38, 11.1)],
]
const POSES: Array[Array] = [
	[RIDES, RIDES], [SITS, SITS, SITS, SITS], [RIDES, RIDES, SITS, SITS], [STANDS, STANDS, SITS, SITS],
	[SITS, SITS, SITS, SITS], [STANDS, SITS, SITS, SITS], [STANDS, SITS, SITS, SITS], [STANDS, STANDS, STANDS, STANDS], [STANDS, STANDS, SITS, SITS],
]
## The way each looks: 0 ahead, else how far round to the left, in radians.
const TURNS: Array[Array] = [
	[0, 0], [0, 0, 0, PI], [0, 0, -PI / 2, PI / 2], [0, 0, 0, 0],
	[0, 0, 0, 0], [0, 0, 0, 0], [0, PI / 2, -PI / 2, PI / 2], [0, 0, PI, PI], [0, 0, 0, 0],
]

## What colours each is painted in.
const PAINTS: Array[Array] = [
	["e23b2e", "f2c21a", "1f6fc4", "2bb58a", "e8e8e4", "ef7d1f"], ["6d7455", "8a8069", "9aa0a0", "4f6150"],
	["3c4043", "d9651f", "8c9296", "b53227"], ["e9ecea", "a9cfd8", "1f3a5c", "bcd6b4", "e8d9b0"],
	["d8281f", "f0b51d", "12243f", "e86a1c", "ecece8", "167a7a"], ["e9ebe6", "1f3450", "2c5f5a", "7c2a26"],
	["1f3f73", "a02c28", "1c5a4a", "23272b"], ["1f5fa8", "e6e6de", "9c2b24", "2c6a4c", "23282c"], ["eef0ee", "1c2b44", "dfe3e2"],
]

const CLIMB := 1.65 ## metres from its side somebody can still get in


static func paint(model: int, number: int) -> Color:
	if model >= AirDB.FIRST:
		return AirDB.paint(model, number)
	var all := PAINTS[model - FIRST]
	return Color(all[number % all.size()])


static func is_boat(model: int) -> bool:
	return CarDB.KIND[model] == CarDB.BOAT


static func seat(model: int, k: int) -> Vector3:
	return SEATS[model - FIRST][k] if model < AirDB.FIRST else AirDB.SEATS[model - AirDB.FIRST][k]


static func pose(model: int, k: int) -> int:
	return POSES[model - FIRST][k] if model < AirDB.FIRST else SITS


static func turned(model: int, k: int) -> float:
	return TURNS[model - FIRST][k] if model < AirDB.FIRST else 0.0


## How far up it is solid.
static func tall(model: int) -> float:
	return TALL[model - FIRST] if model < AirDB.FIRST else AirDB.ROOF[model - AirDB.FIRST]


## How wide it is so far ahead of its middle: from there on it narrows towards the bow.
static func wide_at(model: int, ahead: float) -> float:
	if model >= AirDB.FIRST:
		return AirDB.wide_at(model, ahead)
	var l := CarDB.HALF_LONG[model]
	var t := clampf((ahead / l - 0.1) / 0.9, 0.0, 1.0)
	return CarDB.HALF_WIDE[model] * (1.0 - t * t * 0.8)


## One that fits a berth so long, by any number.
static func moored(long: float, n: int) -> int:
	if long < 6.0:
		return [CarDB.SPRAT, CarDB.MINNOW, CarDB.MINNOW, CarDB.SPRAT][n & 3]
	if long < 9.0:
		return [CarDB.HERRING, CarDB.MARLIN, CarDB.MARLIN, CarDB.HERRING, CarDB.MINNOW, CarDB.MARLIN, CarDB.HERRING, CarDB.SPRAT][n & 7]
	if long < 10.0: # in a marina small ones lie between the large
		return [CarDB.SPRAT, CarDB.HERRING, CarDB.MARLIN, CarDB.GROUPER, CarDB.BARRACUDA, CarDB.HALYARD, CarDB.MARLIN, CarDB.MINNOW,
				CarDB.GROUPER, CarDB.BARRACUDA, CarDB.HALYARD, CarDB.HERRING, CarDB.SPRAT, CarDB.MARLIN, CarDB.HALYARD, CarDB.BARRACUDA][n & 15]
	if long < 13.5:
		return [CarDB.HALYARD, CarDB.GROUPER, CarDB.BARRACUDA, CarDB.HALYARD, CarDB.GROUPER, CarDB.HALYARD, CarDB.MARLIN, CarDB.BARRACUDA][n & 7]
	if long < 22.0:
		return CarDB.HADDOCK
	return CarDB.MERIDIAN
