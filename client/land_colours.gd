class_name LandColours
extends RefCounted
## What colour the land has where nothing is built: dry golden hills, woods, fields,
## beaches and bare rock. The ground near by, the far mountains and the map all ask
## here, so that nothing changes colour on the way.

## By use of the land, see Island.
const USE: Array[String] = ["8d8763", "d9c79a", "b8a062", "66803f", "6b8446", "535c37", "646740", "b7a27e", "7c9147", "c2a95a", "7a6246", "83837d", "7d7b74", "98958c", "a08a66", "8b8754", "596239", "6d8443"]
## How much of the ground there is hidden by bushes, seen from afar.
const COVER: Array[float] = [0.0, 0.0, 0.16, 0.0, 0.1, 0.7, 0.85, 0.35, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.58, 0.4, 0.0]
## Bare earth and sandstone, where a slope is cut.
const EARTH := "b8a07a"
## How much of the use is pavement rather than anything that grows.
const HARD: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1.0, 1.0, 1.0, 0.0, 0.0, 0.0, 0.0]

static var _colours := PackedColorArray()
static var _earth := Color.WHITE


## Has to be called once before threads ask.
static func prepare() -> void:
	if _colours.is_empty():
		var all := PackedColorArray()
		_earth = Color(MeshKit.hex(EARTH), 0.15)
		for n in USE.size():
			all.append(Color(MeshKit.hex(USE[n]), COVER[n]))
		_colours = all


static func of(use: int) -> Color:
	return _colours[use]


## The land at a place, flowing from one use into the next. `up` is how level it is,
## 1 for quite flat. Its alpha is how much is hidden by bushes.
static func at(isl: Island, x: float, z: float, up: float) -> Color:
	var gx := clampf((x + Island.HALF) / Island.STEP - 0.5, 0.0, Island.M - 1.001)
	var gz := clampf((z + Island.HALF) / Island.STEP - 0.5, 0.0, Island.M - 1.001)
	var i := int(gx)
	var k := int(gz) * Island.M + i
	var fx := gx - i
	var fz := gz - int(gz)
	var a := isl.use[k]
	var b := isl.use[k + 1]
	var c := isl.use[k + Island.M]
	var d := isl.use[k + Island.M + 1]
	var col := _colours[a]
	if a != b or a != c or a != d:
		col = _colours[a].lerp(_colours[b], fx).lerp(_colours[c].lerp(_colours[d], fx), fz)
	if up < 0.77: # too steep for anything to hold on to
		col = col.lerp(_earth, clampf((0.77 - up) * 6.0, 0.0, 0.9))
	return col
