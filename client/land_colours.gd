class_name LandColours
extends RefCounted
## What colour the land has where nothing is built. Nearly all of it is brown, dry grass
## of about one colour; the green out there is that of trees and bushes. Only lawns and
## parks, which somebody waters, are green themselves. The ground near by, the far
## mountains and the map all ask here, so that nothing changes colour on the way.

## By use of the land, see Island.
const USE: Array[String] = ["9a8a66", "d9c79a", "ab9466", "6a8444", "6a8444", "a08a60", "a69064", "ab9672", "b39c62", "bda363", "86694a", "83837d", "7d7b74", "98958c", "a18a66", "aa9468", "9c875f", "6a8444",
		"a59566", "a59566", "a59566", "a59566", "cdb591"]
## How much of the ground there is hidden by bushes. It is what BrushKit plants, and what
## is seen of them from further off than they are drawn.
const COVER: Array[float] = [0.0, 0.0, 0.06, 0.0, 0.0, 0.2, 0.42, 0.18, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.2, 0.14, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
const BUSH := "62693d"
## Bare earth and sandstone, where a slope is cut.
const EARTH := "ad9570"
## How much of the use is pavement rather than anything that grows.
const HARD: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1.0, 1.0, 1.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1.0, 1.0, 1.0, 0.0]
## Runways, taxiways and aprons end in sharp edges, so for the land round them they are grass,
## and this is what they are themselves.
const TARMAC: Array[String] = ["5f6162", "6c6e6f", "9f9f9a"]

const STONES := "a59c8a" ## the bed of a river
const DAMP := "7d8750" ## and what grows beside it

static var _colours := PackedColorArray()
static var _stones := Color.WHITE
static var _damp := Color.WHITE
static var _earth := Color.WHITE
static var _tarmac := PackedColorArray()


## Has to be called once before threads ask.
static func prepare() -> void:
	if _colours.is_empty():
		var all := PackedColorArray()
		_earth = Color(MeshKit.hex(EARTH), 0.15)
		_stones = MeshKit.hex(STONES)
		_damp = MeshKit.hex(DAMP)
		for n in USE.size():
			all.append(Color(MeshKit.hex(USE[n]), COVER[n]))
		for hex in TARMAC:
			_tarmac.append(MeshKit.hex(hex))
		_colours = all


static func of(use: int) -> Color:
	return _colours[use]


static func stones() -> Color:
	return _stones


static func damp() -> Color:
	return _damp


## The pavement of an airfield; `use` has to be one of RUNWAY, TAXIWAY and APRON.
static func tarmac(use: int) -> Color:
	return _tarmac[use - Island.RUNWAY]


static func is_tarmac(use: int) -> bool:
	return use >= Island.RUNWAY and use <= Island.APRON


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
