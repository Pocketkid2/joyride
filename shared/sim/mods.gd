class_name Mods
extends RefCounted
## What a mod shop does to a car: another color, and darker windows. A car keeps its color as
## one number. Below MIXED that is one of CarDB.PAINTS, as cars come from the factory; with
## that bit it is a color somebody has picked, with 5 bits each for red, green and blue.

const MIXED := 0x8000
const PAINT_COSTS := 300

## The colors that hang on the wall, eight to a row, from light to dark or round the circle.
const COLORS: Array[Array] = [
	["White", Color("f3f2ed")], ["Silver", Color("a9afb3")], ["Gray", Color("6d7479")], ["Charcoal", Color("34383c")], ["Black", Color("0d0e10")], ["Cream", Color("d8ccab")], ["Bronze", Color("8a6a3c")], ["Brown", Color("47301f")],
	["Red", Color("b5161b")], ["Dark red", Color("5a1015")], ["Orange", Color("d95414")], ["Gold", Color("d39a1e")], ["Yellow", Color("f0c517")], ["Lime", Color("9cc728")], ["Green", Color("1c7a3a")], ["Dark green", Color("143f2a")],
	["Mint", Color("7ecbb0")], ["Teal", Color("0e7c81")], ["Sky blue", Color("63aede")], ["Blue", Color("1a54b8")], ["Navy blue", Color("14224a")], ["Purple", Color("5a2a92")], ["Hot pink", Color("d6337f")], ["Pink", Color("e597b6")],
]
## How dark the windows are: what it is called, how much light is lost, and what it costs.
const TINTS: Array[Array] = [["No tint", 0.0, 50], ["Light", 0.4, 100], ["Medium", 0.65, 150], ["Dark", 0.85, 200], ["Limo black", 1.0, 250]]


static func mixed(c: Color) -> int:
	return MIXED | clampi(roundi(c.r * 31.0), 0, 31) << 10 | clampi(roundi(c.g * 31.0), 0, 31) << 5 | clampi(roundi(c.b * 31.0), 0, 31)


static func unmixed(paint: int) -> Color:
	return Color((paint >> 10 & 31) / 31.0, (paint >> 5 & 31) / 31.0, (paint & 31) / 31.0)


## What one would call a color somebody has mixed: the nearest of those on the wall.
static func named(c: Color) -> String:
	var best := ""
	var least := INF
	for q in COLORS:
		var d: Color = q[1]
		var off := (d.r - c.r) * (d.r - c.r) + (d.g - c.g) * (d.g - c.g) + (d.b - c.b) * (d.b - c.b)
		if off < least:
			least = off
			best = q[0]
	return best


## What it costs to make one that has this into one that has that.
static func price(model: int, paint: int, tint: int, to_paint: int, to_tint: int) -> int:
	var sum := 0
	if CarDB.coat(model, paint) != CarDB.coat(model, to_paint):
		sum += PAINT_COSTS
	if tint != to_tint:
		sum += TINTS[to_tint][2]
	return sum


static func dark(tint: int) -> float:
	return TINTS[clampi(tint, 0, TINTS.size() - 1)][1]
