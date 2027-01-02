class_name HouseKit
extends RefCounted
## Everything that was built. The island knows a building only as a plain box with a
## style, a colour and a number of its own; here it gets walls, windows, a roof, a
## porch and whatever else belongs to its kind.
##
## `level` says for how far away it is meant, as in TileBuilder: 0 with every detail,
## 1 walls and roofs, 2 the bare shape.
##
## In a building's own directions x runs along the street and -z is its front.

enum { PLASTER, BRICK, BOARDS, BATTENS, SHINGLE, LOGS, RIBBED, CONTAINER, TILES, ROOFING, GLOW, GLASS, CONCRETE, STONE, PLANKS, GARAGE_DOOR }
enum { NONE, SASH, WIDE, PUNCHED, CURTAIN, RIBBON, OVER_SHOPS, GLASS_OVER_SHOPS, CAR_PARK, BALCONY, SHOP, TALL, HIGH_UP, SLIT, INDOORS, GOODS }
## As in tools/world/build.gd.
enum { RANCH, CRAFTSMAN, COLONIAL, SPANISH, MODERN, VICTORIAN, BUNGALOW, STILTS, FARMHOUSE, MANSION, CABIN }
const PART := 1 << 24
const TURNED := 1 << 25
const FLIP := 1 << 26
const DECK := 1.9 ## how deep the one of a house on stilts is

## The sign of a gas station, from its top down: a board with its emblem, and under that one for
## the prices. Half of how wide that is, how far down it begins, and how far off the middle it is.
const PRICES_WIDE := 1.75
const PRICES_AT := 1.5
const PRICES_OUT := 0.2
const CELL_WIDE: Array[float] = [3.0, 3.1, 3.6, 2.7, 1.6, 6.0, 5.4, 3.2, 6.0, 4.2, 4.0, 2.0, 4.0, 2.4]

const STUCCO: Array[String] = ["e6dcc6", "efe7d6", "d9c3a0", "e3c9a4", "cdbb9b", "d8b48e", "f0ece2", "c9b79f", "d7cdbb", "bfae92", "e8d3b8", "c8a78a"]
const WOOD: Array[String] = ["f1efe8", "d7dbd8", "8ea0a4", "6f8389", "b9c2b2", "8d9a80", "c9b48c", "5d6b72", "a34f3e", "7c6552", "dfd2b4", "4e5a56", "9fb0b8", "caa57a"]
const LADIES: Array[String] = ["c9d6d2", "e3c4b0", "a9bfcb", "d9c987", "b7a3b8", "9fb59a", "d99c86", "e9e2cc", "7f97a8", "c47f73", "88a7a0", "efd7dc"]
const PASTEL: Array[String] = ["f0d9c4", "bfe0dc", "f4e6a9", "f2bfae", "cfe1ee", "e9e6da", "a9cfc8", "f0c98c"]
const DARK_ROOF: Array[String] = ["4a4644", "5b4c42", "3c4246", "6a5a4b", "555c5e", "6f5347", "44503f"]
const CLAY: Array[String] = ["b4623f", "a8573a", "c07a50", "9a5540", "b86f4c"]
const BRICKS: Array[String] = ["8f4f3c", "a5664a", "7a4336", "b98766", "6d4a40", "a57d63", "93584a"]
const TOWER_COLOURS: Array[String] = ["a9a79c", "b7aa92", "8c9a9e", "c9c3b4", "7d868a", "9b8f80", "d8d4c8"]
const GLASSES: Array[String] = ["4d6470", "5f7880", "3f5560", "6f8a86", "56606e", "7a8c94"]
const TRIM: Array[String] = ["f4f1e8", "f4f1e8", "3a3f42", "5a4636", "f4f1e8", "2f4a44"]
const DOORS: Array[String] = ["8b2f27", "2f5560", "3b3a36", "6b4a30", "c08a2e", "3f5d43", "e8e2d2", "244056"]
const BOXES: Array[String] = ["b04a35", "2f6f88", "c8902f", "5d7a52", "8a8f91", "7a3f52", "d1c8b2", "3f5f8f"]
const HEDGE: Array[String] = ["4f6b34", "587539", "466030", "5f7a3d"]
const PLAY: Array[String] = ["d8432f", "2f78c4", "f0b429", "3f9a4c"]
const SIGNS: Array[String] = ["d23b2e", "1f6fb0", "e0a02a", "2f8a5a", "7b3fa0", "e8562a", "14857d", "c22e6a"]
const SPRAYS: Array[String] = ["d8322b", "f07a1e", "f4c91f", "5cb538", "1ea7a0", "2a6fd6", "7a3cc0", "e0408f", "f5f3ee", "1b1d20"] ## what is in the cans of a mod shop

static var _colours := {}

var isl: Island
var level := 0
var k := MeshKit.new()
## Plain boxes a little smaller than the buildings, for finding what stands behind them.
var solid := PackedVector3Array()
var solid_idx := PackedInt32Array()
var _in_town := false ## the store being drawn lies at the foot of a taller house
var brush: Array[PackedFloat32Array] = [] ## what is planted round the houses, by shape, see BrushKit

# The building at hand.
var _t := Transform3D.IDENTITY
var _id := 0.0
var _pal := 0
var _chance := 0
var _style := 0
var _gap: Homes.Home = null ## if one can go into it, so that its doors are holes
var _front := false ## and the front door is in this box


func _init(p_isl: Island, p_level: int) -> void:
	isl = p_isl
	level = p_level
	if level == 0:
		brush = BrushKit.heap()


## Called once before threads start, so that they only read.
static func prepare() -> void:
	if not _colours.is_empty():
		return
	var all := {}
	for list: Array[String] in [STUCCO, WOOD, LADIES, PASTEL, DARK_ROOF, CLAY, BRICKS, TOWER_COLOURS, GLASSES, TRIM, DOORS, BOXES, SIGNS, SPRAYS, HEDGE, PLAY, BLOCKS, RUBBLE, QUAYS, FieldKit.ARMY, BeachKit.COLOURS]:
		for hex in list:
			all[hex] = MeshKit.hex(hex)
	for hex: String in ["7b4d3d", "8b9090", "3d4244", "9a9890", "b9b6ab", "6b5a48", "8d7358", "f4f1e8", "2a2d2f", "c9c4b6", "4a5558", "2f7f9a", "d7d0bf", "c9622f", "2f7f86", "ff5a36", "ffe2a0", "2c3436", "1f6d74", "b33a2c",
			"40666a", "9da3a4", "7a5b41", "a9a79d", "5f6a6c", "8a3a2c", "e8e4d8", "9b9a94", "b0b4b4", "f4f4ee", "86c04a", "b9cdd2", "2f5fb0", "0f6b3f", "e9b51c", "54616a", "c43a2e", "7f8b8f", "6d5a45", "cfc9b8", "4b4038", "1c2022", "ffffff", "d9c08a", "b5533c", "a57d63", "5b4632", "2b2f33", "3f4a38", "9c8567", "a68f70", "8e9497", "c9772c", "e8e2d2", "15181a", "d9d6cb"]:
		all[hex] = MeshKit.hex(hex)
	_colours = all


static func _c(hex: String) -> Color:
	return _colours[hex]


static func _of(list: Array[String], n: int) -> Color:
	return _colours[list[n % list.size()]]


## Everything whose middle is in this square.
func tile(x0: float, z0: float, size: float) -> void:
	var n := int(size / Island.CELL)
	var i0 := int((x0 + Island.HALF) / Island.CELL)
	var j0 := int((z0 + Island.HALF) / Island.CELL)
	for j in range(j0, j0 + n):
		for i in range(i0, i0 + n):
			for o in isl.cells[j * Island.CELLS + i]:
				var x := isl.ob_x[o]
				var z := isl.ob_z[o]
				# Every one belongs to one square of 32 m only.
				if x >= i * Island.CELL - Island.HALF and x < (i + 1) * Island.CELL - Island.HALF and z >= j * Island.CELL - Island.HALF and z < (j + 1) * Island.CELL - Island.HALF:
					add(o)
			for o: int in isl.shells.get(j * Island.CELLS + i, PackedInt32Array()):
				hollow(o)
			for r in isl.rooms_near((i + 0.5) * Island.CELL - Island.HALF, (j + 0.5) * Island.CELL - Island.HALF):
				var o := isl.room_ob[r]
				if Island._cell(isl.ob_x[o], isl.ob_z[o]) == j * Island.CELLS + i:
					room(r)
	for m in isl.cranes.size():
		var p := isl.cranes[m]
		if p.x >= x0 and p.z >= z0 and p.x < x0 + size and p.z < z0 + size:
			_crane(p, isl.crane_yaws[m], m)


## A house one can go into, something that belongs to it, or a block with an apartment like that:
## the same as any other from outside, with a hole where there is a door. Nothing of it reaches into
## the rooms, which come with the house itself.
func hollow(o: int) -> void:
	var h := isl.home_of(o)
	if level > 0:
		add(o)
		return
	_gap = h
	_front = o == h.ob and not h.flat
	var first := k.idx.size()
	add(o)
	_gap = null
	_front = false
	if not h.flat:
		var to := h.frame().affine_inverse()
		k.cut_out(to, Vector3(-h.hx + 0.03, -0.3, -h.hz + 0.03), Vector3(h.hx - 0.03, h.each * h.floors - 0.1, h.hz - 0.03), first)
		if not h.garage.is_empty():
			var g := h.garage
			k.cut_out(to, Vector3(g[0] - Homes.THIN + 0.03, g[4] - 0.2, g[2] - Homes.THIN + 0.03), Vector3(g[1] + Homes.THIN - 0.03, g[5] + 0.06, g[3] + Homes.THIN - 0.03), first)
	if o == h.ob:
		HomeKit.add(self, h)


## From here on everything is measured in the directions of this box.
func _begin(o: int) -> void:
	var look := isl.ob_look[o]
	_in_town = false
	_t = Transform3D(Basis(Vector3(isl.ob_c[o], 0, isl.ob_s[o]), Vector3.UP, Vector3(-isl.ob_s[o], 0, isl.ob_c[o])), Vector3(isl.ob_x[o], 0, isl.ob_z[o]))
	_id = 0.02 + (hash(o) & 1023) / 1050.0
	_style = look & 15
	_pal = (look >> 10) & 63
	_chance = (look >> 16) & 255
	k.tag1 = Vector2.ZERO
	k.tag = Vector2(0, 0)


func add(o: int) -> void:
	var kind := isl.ob_kind[o]
	var hx := isl.ob_hx[o]
	var hz := isl.ob_hz[o]
	var y0 := isl.ob_y0[o]
	var y1 := isl.ob_y1[o]
	var look := isl.ob_look[o]
	if kind == Island.OB_STEPS or y1 < isl.land_y(isl.ob_x[o], isl.ob_z[o]) - 20.0: # drawn with its house; or taken out of the way
		return
	if level == 2:
		if kind == Island.OB_BANK or kind == Island.OB_HEDGE or kind == Island.OB_PLAY or kind == Island.OB_RAIL or kind == Island.OB_WALL or kind == Island.OB_CUSHION or kind == Island.OB_BEACH and look & 15 not in [Sands.CABIN, Sands.RESTROOMS] or kind == Island.OB_SIGN and look & 15 != 8 or kind == Island.OB_CRANE:
			return
		y0 -= 4.0
	_begin(o)
	if kind == Island.OB_RAIL or kind == Island.OB_WALL or kind == Island.OB_HEDGE:
		var line := isl.line_of(o)
		_t.basis.x.y = line.y / (hx * 2.0) # upright, but along the slope
		y0 += absf(line.y) * 0.5
		y1 = line.x
	var floors := (look >> 4) & 63
	# Low houses in the distance hide next to nothing, but there are ten thousand of them.
	if _gap == null and level < 2 and y1 - y0 > (4.0 if level == 0 else 12.0) and kind in [Island.OB_TOWER, Island.OB_BLOCK, Island.OB_HOUSE, Island.OB_SHOP, Island.OB_SHED]:
		# One can look through under a house on stilts.
		_solid(hx * 0.95, hz * 0.95, y0 if kind != Island.OB_HOUSE or _style != STILTS else y0 + 3.0, y1 - 0.1)
	match kind:
		Island.OB_HOUSE:
			_house(o, hx, hz, y0, y1, floors, look)
		Island.OB_GARAGE:
			_garage(o, hx, hz, y0, y1, look)
		Island.OB_BLOCK:
			_block(hx, hz, y0, y1, floors, look)
		Island.OB_TOWER:
			_tower(hx, hz, y0, y1, look)
		Island.OB_SHOP:
			_shop(hx, hz, y0, y1, floors)
		Island.OB_SHED:
			_shed(hx, hz, y0, y1)
		Island.OB_BOX:
			_containers(hx, hz, y0, y1, floors)
		Island.OB_BARN:
			_barn(hx, hz, y0, y1)
		Island.OB_SILO:
			_silo(hx, y0, y1)
		Island.OB_TANK:
			_tank(hx, y0, y1)
		Island.OB_TRAILER:
			_trailer(o, hx, hz, y0, y1)
		Island.OB_CANOPY:
			_canopy(hx, hz, y0, y1)
		Island.OB_CHURCH:
			_church(hx, hz, y0, y1)
		Island.OB_RAIL:
			_rail(hx, y0, y1, _style)
		Island.OB_WALL:
			_mat(CONCRETE)
			_box(Vector3(0, (y0 + y1) * 0.5, 0), Vector3(hx, (y1 - y0) * 0.5, hz), _c("a9a79d"))
		Island.OB_LEG:
			_leg(hx, hz, y0, y1)
		Island.OB_SIGN:
			_sign(y0, y1)
		Island.OB_HEDGE:
			_hedge(hx, hz, y0, y1, floors * 0.1)
		Island.OB_PLAY:
			_play(hx, hz, y0, y1)
		Island.OB_CUSHION:
			_cushion(hx, hz, y0, y1)
		Island.OB_BANK:
			_bank(hx, hz, y0, isl.line_of(o), look >> 4 & 63)
		Island.OB_QUAY:
			_quay(hx, hz, y1, look)
		Island.OB_DOCK:
			_dock(hx, hz, y0, y1, look)
		Island.OB_JUMP:
			if look & Sands.WOODEN != 0:
				BeachKit.way_up(self, hx, hz, isl.line_of(o))
			elif look & 2 == 0:
				_ramp(hx, hz, y0, isl.line_of(o), look & 1 == 1)
		Island.OB_FIELD:
			FieldKit.add(self, hx, hz, y0, y1, floors, look)
		Island.OB_BEACH:
			BeachKit.add(self, hx, hz, y0, y1, look)


## A box that nothing can be seen through.
func _solid(hx: float, hz: float, y0: float, y1: float) -> void:
	var n := solid.size()
	for y: float in [y0, y1]:
		for q: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			solid.append(_t * Vector3(q.x * hx, y, q.y * hz))
	for f: int in [0, 1, 2, 0, 2, 3, 4, 6, 5, 4, 7, 6, 0, 5, 1, 0, 4, 5, 1, 6, 2, 1, 5, 6, 2, 7, 3, 2, 6, 7, 3, 4, 0, 3, 7, 4]:
		solid_idx.append(n + f)


# ------------------------------------------------------------ parts

func _mat(stuff: int, windows := NONE) -> void:
	k.tag = Vector2(stuff + windows * 16, _id if windows > 0 or stuff <= BATTENS or stuff == CONCRETE or stuff == SHINGLE else 0.0)


func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color, ta := Vector2.ZERO, tb := Vector2.ZERO, tc := Vector2.ZERO, td := Vector2.ZERO) -> void:
	k.quad(_t * a, _t * b, _t * c, _t * d, col, ta, tb, tc, td)


## A box without a floor, measured in metres on its faces.
func _box(at: Vector3, half: Vector3, col: Color, top := true) -> void:
	var x0 := at.x - half.x
	var x1 := at.x + half.x
	var y0 := at.y - half.y
	var y1 := at.y + half.y
	var z0 := at.z - half.z
	var z1 := at.z + half.z
	_ring(x0, z0, x1, z1, y0, y1, 0.0, col)
	if top:
		_quad(Vector3(x0, y1, z1), Vector3(x1, y1, z1), Vector3(x1, y1, z0), Vector3(x0, y1, z0), col, Vector2(x0, z1), Vector2(x1, z1), Vector2(x1, z0), Vector2(x0, z0))


func _slab(at: Vector3, half: Vector3, col: Color) -> void:
	_box(at, half, col)
	_quad(at + Vector3(-half.x, -half.y, -half.z), at + Vector3(half.x, -half.y, -half.z), at + Vector3(half.x, -half.y, half.z), at + Vector3(-half.x, -half.y, half.z), col.darkened(0.3))


## Four walls. `floor_y` is where up begins, `cell` how wide a window's square is: the
## walls are measured so that whole ones fit.
func _ring(x0: float, z0: float, x1: float, z1: float, y0: float, y1: float, floor_y: float, col: Color, cell := 0.0) -> void:
	var c: Array[Vector2] = [Vector2(x0, z1), Vector2(x1, z1), Vector2(x1, z0), Vector2(x0, z0)]
	for m in 4:
		_wall(c[m], c[(m + 1) % 4], y0, y1, floor_y, col, cell)


func _wall(a: Vector2, b: Vector2, y0: float, y1: float, floor_y: float, col: Color, cell := 0.0) -> void:
	var w := a.distance_to(b)
	if cell > 0.0:
		w = maxf(roundf(w / cell), 1.0) * cell
	_quad(Vector3(a.x, y0, a.y), Vector3(b.x, y0, b.y), Vector3(b.x, y1, b.y), Vector3(a.x, y1, a.y), col,
			Vector2(0, y0 - floor_y), Vector2(w, y0 - floor_y), Vector2(w, y1 - floor_y), Vector2(0, y1 - floor_y))


## Four walls with a hole in the front one: its middle, half as wide as it is, and from where to
## where it goes up.
func _ring_with_gap(hx: float, hz: float, y0: float, y1: float, floor_y: float, col: Color, cell: float, at: float, half: float, low: float, high: float) -> void:
	_wall(Vector2(-hx, hz), Vector2(hx, hz), y0, y1, floor_y, col, cell)
	_wall(Vector2(hx, hz), Vector2(hx, -hz), y0, y1, floor_y, col, cell)
	_wall(Vector2(-hx, -hz), Vector2(-hx, hz), y0, y1, floor_y, col, cell)
	var per := maxf(roundf(hx * 2.0 / cell), 1.0) * cell / (hx * 2.0) if cell > 0.0 else 1.0
	for p: Array in [[hx, at + half, y0, y1], [at - half, -hx, y0, y1], [at + half, at - half, high, y1], [at + half, at - half, y0, low]]:
		var a: float = p[0]
		var b: float = p[1]
		var from: float = p[2]
		var to: float = p[3]
		if a - b > 0.001 and to - from > 0.001:
			_quad(Vector3(a, from, -hz), Vector3(b, from, -hz), Vector3(b, to, -hz), Vector3(a, to, -hz), col,
					Vector2((hx - a) * per, from - floor_y), Vector2((hx - b) * per, from - floor_y), Vector2((hx - b) * per, to - floor_y), Vector2((hx - a) * per, to - floor_y))


## Walls with windows from `floor_y` up as far as whole floors go, plain ones above
## and a foundation below.
func _storeys(hx: float, hz: float, y0: float, y1: float, floor_y: float, each: float, stuff: int, windows: int, col: Color, foot := true) -> void:
	var top := floor_y + floorf((y1 - floor_y + 0.02) / each) * each
	var cell := CELL_WIDE[windows]
	if y0 < floor_y - 0.02:
		_mat(CONCRETE if foot else stuff)
		_ring(-hx, -hz, hx, hz, y0, floor_y, floor_y, _c("9a9890") if foot else col)
	if top > floor_y + 0.1:
		_mat(stuff, windows)
		if _front:
			_ring_with_gap(hx, hz, floor_y, top, floor_y, col, cell, _gap.door.x, _gap.door.y, floor_y, floor_y + _gap.door.z)
		else:
			_ring(-hx, -hz, hx, hz, floor_y, top, floor_y, col, cell)
	if y1 > top + 0.02:
		_mat(stuff)
		_ring(-hx, -hz, hx, hz, top, y1, floor_y, col)


func _flat(hx: float, hz: float, y: float, col: Color) -> void:
	_quad(Vector3(-hx, y, hz), Vector3(hx, y, hz), Vector3(hx, y, -hz), Vector3(-hx, y, -hz), col, Vector2(-hx, hz), Vector2(hx, hz), Vector2(hx, -hz), Vector2(-hx, -hz))


## A flat roof with a rim round it.
func _parapet(hx: float, hz: float, y: float, high: float, col: Color, roof: Color) -> void:
	_mat(PLASTER)
	k.tag.y = 0.0
	_flat(hx, hz, y, roof)
	if level == 2 or high <= 0.0:
		return
	var w := 0.16
	var c: Array[Vector2] = [Vector2(-hx, hz), Vector2(hx, hz), Vector2(hx, -hz), Vector2(-hx, -hz)]
	for m in 4:
		var a := c[m]
		var b := c[(m + 1) % 4]
		var ia := a - a.sign() * w
		var ib := b - b.sign() * w
		_quad(Vector3(a.x, y, a.y), Vector3(b.x, y, b.y), Vector3(b.x, y + high, b.y), Vector3(a.x, y + high, a.y), col)
		_quad(Vector3(a.x, y + high, a.y), Vector3(b.x, y + high, b.y), Vector3(ib.x, y + high, ib.y), Vector3(ia.x, y + high, ia.y), col.lightened(0.08))
		if level == 0:
			_quad(Vector3(ib.x, y, ib.y), Vector3(ia.x, y, ia.y), Vector3(ia.x, y + high, ia.y), Vector3(ib.x, y + high, ib.y), col.darkened(0.12))


## A roof with a ridge along x, `rise` high, standing out by `over`. `gable` closes the
## ends with that wall; otherwise they slope as well.
func _roof(at: Vector3, hx: float, hz: float, rise: float, over: float, roof: Color, stuff: int, gable: Color, wall_stuff: int, hip := false, turned := false, trim := Color(0, 0, 0, 0)) -> void:
	var keep := _t
	_t = _t * Transform3D(Basis(Vector3.UP, PI * 0.5) if turned else Basis.IDENTITY, at)
	if turned:
		var s := hx
		hx = hz
		hz = s
	var ex := hx + over
	var ez := hz + over
	var drop := -rise * over / hz
	var up := sqrt(ez * ez + (rise - drop) * (rise - drop))
	var rx := maxf(hx - hz, 0.0) if hip else ex
	_mat(stuff)
	k.tag.y = _id
	var a := Vector3(-ex, drop, ez)
	var b := Vector3(ex, drop, ez)
	var c := Vector3(ex, drop, -ez)
	var d := Vector3(-ex, drop, -ez)
	var r0 := Vector3(-rx, rise, 0)
	var r1 := Vector3(rx, rise, 0)
	_quad(a, b, r1, r0, roof, Vector2(-ex, 0), Vector2(ex, 0), Vector2(rx, up), Vector2(-rx, up))
	_quad(c, d, r0, r1, roof, Vector2(-ex, 0), Vector2(ex, 0), Vector2(rx, up), Vector2(-rx, up))
	if hip:
		_quad(b, c, r1, r1, roof, Vector2(-ez, 0), Vector2(ez, 0), Vector2(0, up), Vector2(0, up))
		_quad(d, a, r0, r0, roof, Vector2(-ez, 0), Vector2(ez, 0), Vector2(0, up), Vector2(0, up))
	else:
		_mat(wall_stuff)
		_quad(Vector3(hx, 0, hz), Vector3(hx, 0, -hz), Vector3(hx, rise, 0), Vector3(hx, rise, 0), gable, Vector2(0, 0), Vector2(hz * 2.0, 0), Vector2(hz, rise), Vector2(hz, rise))
		_quad(Vector3(-hx, 0, -hz), Vector3(-hx, 0, hz), Vector3(-hx, rise, 0), Vector3(-hx, rise, 0), gable, Vector2(0, 0), Vector2(hz * 2.0, 0), Vector2(hz, rise), Vector2(hz, rise))
	if level == 0 and over > 0.05:
		# Its underside and the boards along its edges.
		var t := Vector3(0, -0.16, 0)
		if trim.a == 0.0:
			trim = _c("f4f1e8")
		_mat(PLASTER)
		k.tag.y = 0.0
		var under := trim.darkened(0.35)
		if hip:
			_quad(d + t, c + t, b + t, a + t, under)
		else:
			_quad(r0 + t, r1 + t, b + t, a + t, under)
			_quad(r1 + t, r0 + t, d + t, c + t, under)
			for s: float in [-1.0, 1.0]:
				var e0 := b if s > 0.0 else d
				var e1 := c if s > 0.0 else a
				var r := r1 if s > 0.0 else r0
				_quad(e0 + t, r + t, r, e0, trim)
				_quad(r + t, e1 + t, e1, r, trim)
		_quad(a + t, b + t, b, a, trim)
		_quad(c + t, d + t, d, c, trim)
		if hip:
			_quad(b + t, c + t, c, b, trim)
			_quad(d + t, a + t, a, d, trim)
	_t = keep


## A roof that falls one way, towards -z.
func _lean_to(x0: float, x1: float, z_low: float, z_high: float, y_low: float, y_high: float, roof: Color, stuff: int) -> void:
	_mat(stuff)
	k.tag.y = _id
	var l := absf(z_high - z_low)
	var a := Vector3(x1, y_low, z_low)
	var b := Vector3(x0, y_low, z_low)
	var c := Vector3(x0, y_high, z_high)
	var d := Vector3(x1, y_high, z_high)
	if z_low > z_high:
		_quad(b, a, d, c, roof, Vector2(x0, 0), Vector2(x1, 0), Vector2(x1, l), Vector2(x0, l))
	else:
		_quad(a, b, c, d, roof, Vector2(x1, 0), Vector2(x0, 0), Vector2(x0, l), Vector2(x1, l))
	if level == 0:
		_mat(PLASTER)
		k.tag.y = 0.0
		var t := Vector3(0, -0.14, 0)
		var trim := _c("f4f1e8")
		if z_low > z_high:
			_quad(b + t, a + t, a, b, trim)
			_quad(c + t, d + t, a + t, b + t, trim.darkened(0.35))
		else:
			_quad(a + t, b + t, b, a, trim)
			_quad(d + t, c + t, b + t, a + t, trim.darkened(0.35))
		_quad(d + t, a + t, a, d, trim)
		_quad(a + t, d + t, d, a, trim)
		_quad(b + t, c + t, c, b, trim)
		_quad(c + t, b + t, b, c, trim)


func _post(at: Vector3, r: float, high: float, col: Color, sides := 4) -> void:
	if sides == 4:
		_box(at + Vector3(0, high * 0.5, 0), Vector3(r, high * 0.5, r), col, false)
	else:
		k.column(_t * Transform3D(Basis.IDENTITY, at), r, r * 0.88, high, sides, col, false)


## A door in the front wall, with its frame and a lamp beside it.
func _door(x: float, z: float, floor_y: float, col: Color, wide := 0.52, tall := 2.15, glass := false) -> void:
	if level > 0:
		if level == 1:
			_mat(PLASTER)
			k.tag.y = 0.0
			_quad(Vector3(x + wide, floor_y, z - 0.03), Vector3(x - wide, floor_y, z - 0.03), Vector3(x - wide, floor_y + tall, z - 0.03), Vector3(x + wide, floor_y + tall, z - 0.03), col)
		return
	_mat(PLASTER)
	k.tag.y = 0.0
	var trim := _c("f4f1e8")
	if _gap != null and not _gap.flat: # the door itself moves, see HomeView
		for s: float in [-1.0, 1.0]:
			_slab(Vector3(x + s * (wide + 0.12), floor_y + tall * 0.5 + 0.08, z - 0.03), Vector3(0.12, tall * 0.5 + 0.1, 0.045), trim)
		_slab(Vector3(x, floor_y + tall + 0.09, z - 0.03), Vector3(wide, 0.09, 0.045), trim)
		_mat(GLOW)
		_box(Vector3(x + wide + 0.42, floor_y + 1.95, z - 0.1), Vector3(0.06, 0.1, 0.07), _c("ffe2a0"))
		return
	_box(Vector3(x, floor_y + tall * 0.5 + 0.08, z - 0.03), Vector3(wide + 0.24, tall * 0.5 + 0.1, 0.045), trim)
	_box(Vector3(x, floor_y + tall * 0.5, z - 0.06), Vector3(wide, tall * 0.5, 0.045), col)
	for s: float in [-0.5, 0.5]:
		_box(Vector3(x + s * wide, floor_y + tall * 0.27, z - 0.09), Vector3(wide * 0.32, tall * 0.17, 0.025), col.darkened(0.14))
		if glass:
			_mat(GLASS)
		_box(Vector3(x + s * wide, floor_y + tall * 0.7, z - 0.09), Vector3(wide * 0.32, tall * 0.2, 0.025), _c("2a2d2f") if glass else col.darkened(0.14))
		_mat(PLASTER)
		k.tag.y = 0.0
	_box(Vector3(x + wide * 0.8, floor_y + 1.0, z - 0.13), Vector3(0.03, 0.03, 0.04), _c("c9c4b6"))
	_mat(GLOW)
	_box(Vector3(x + wide + 0.42, floor_y + 1.95, z - 0.1), Vector3(0.06, 0.1, 0.07), _c("ffe2a0"))


## What colour the front door of a house has, and whether there is glass in it.
static func front_door(style: int, pal: int) -> Color:
	return _c("6d5a45") if style == SPANISH else _of(DOORS, pal >> 1)


static func glass_door(style: int, chance: int) -> bool:
	return style in [CRAFTSMAN, BUNGALOW, VICTORIAN, MANSION, MODERN] or style == RANCH and chance & 32 == 0


## And that of a garage.
static func roll_door(chance: int) -> Color:
	return [_c("f4f1e8"), _c("e8e4d8"), _c("6d5a45"), _c("54616a"), _c("f4f1e8"), _c("cfc9b8")][chance >> 5 & 7 if chance >> 5 < 6 else 0]


## Steps before a door that no path leads to, as many as it takes down to the ground.
## `way` is 1 for a door at the back.
func _stoop(x: float, z: float, floor_y: float, wide := 0.52, way := -1.0) -> void:
	if level > 0:
		return
	_mat(CONCRETE)
	var top := floor_y - 0.02
	var from := z
	for m in 12:
		var deep := 0.95 if m == 0 else 0.29
		var at := _t * Vector3(x, 0, from + way * deep)
		var ground := isl.ground(at.x, at.z, -1e9).x
		if top < ground + 0.03:
			return
		_box(Vector3(x, (top + ground) * 0.5 - 0.15, from + way * deep * 0.5), Vector3(wide + 0.3, (top - ground) * 0.5 + 0.15, deep * 0.5), _c("b9b6ab"))
		from += way * deep
		top -= 0.17
func _chimney(x: float, z: float, y0: float, y1: float, col: Color, stuff := BRICK, half := 0.42) -> void:
	if level == 2:
		return
	_mat(stuff)
	_box(Vector3(x, (y0 + y1) * 0.5, z), Vector3(half, (y1 - y0) * 0.5, half * 0.75), col)
	if level == 0:
		_box(Vector3(x, y1 + 0.06, z), Vector3(half + 0.07, 0.07, half * 0.75 + 0.07), col.lightened(0.15))
		_box(Vector3(x, y1 + 0.22, z), Vector3(half * 0.4, 0.12, half * 0.35), _c("3d4244"))


## Shutters left and right of the windows in the front wall.
func _shutters(hx: float, z: float, floor_y: float, each: float, floors: int, cell: float, col: Color, but := -1) -> void:
	if level > 0:
		return
	_mat(BOARDS)
	k.tag.y = 0.0
	var n := maxi(roundi(hx * 2.0 / cell), 1)
	var w := hx * 2.0 / n
	for f in floors:
		for m in n:
			if f == 0 and m == but:
				continue
			var x := -hx + (m + 0.5) * w
			for s: float in [-1.0, 1.0]:
				_box(Vector3(x + s * w * 0.29, floor_y + each * (f + 0.55), z - 0.03), Vector3(w * 0.055, each * 0.26, 0.03), col)


## A railing from one place to another.
func _fence(a: Vector3, b: Vector3, high: float, col: Color, solid := false) -> void:
	if level > 0:
		return
	_mat(PLASTER)
	k.tag.y = 0.0
	var d := b - a
	var n := maxi(roundi(d.length() / 0.16), 2) if not solid else 1
	var side := Vector3(d.z, 0, -d.x).normalized() * 0.03
	var up := Vector3(0, high, 0)
	for y: float in ([high, 0.12] if not solid else [high]):
		var t := Vector3(0, y, 0)
		_quad(a + t - side, a + t + side, b + t + side, b + t - side, col)
		_quad(a + t - Vector3(0, 0.05, 0) + side, b + t - Vector3(0, 0.05, 0) + side, b + t + side, a + t + side, col)
		_quad(b + t - Vector3(0, 0.05, 0) - side, a + t - Vector3(0, 0.05, 0) - side, a + t - side, b + t - side, col)
	if solid:
		_quad(a + side, b + side, b + side + up, a + side + up, col)
		_quad(b - side, a - side, a - side + up, b - side + up, col)
		return
	var step := d / n
	var along := d.normalized() * 0.018
	for m in n + 1:
		var p := a + step * m
		_quad(p - along + side * 0.4, p + along + side * 0.4, p + along + side * 0.4 + up, p - along + side * 0.4 + up, col)
		_quad(p + along - side * 0.4, p - along - side * 0.4, p - along - side * 0.4 + up, p + along - side * 0.4 + up, col)


## How many whole windows the front has, and the middle of the one nearest to `x`.
static func _between_windows(hx: float, cell: float, x: float) -> float:
	var n := maxi(roundi(hx * 2.0 / cell), 1)
	var m := clampi(int((x + hx) / (hx * 2.0) * n), 0, n - 1)
	return -hx + (m + 0.5) * hx * 2.0 / n


# ------------------------------------------------------------ homes

## Where the front door of a house is, in its own directions. Whoever plants the garden
## has to know: see tools/world/build.gd.
static func door_x(style: int, hx: float, chance: int) -> float:
	var side := 1.0 if chance & 16 else -1.0
	match style:
		RANCH:
			return _between_windows(hx, CELL_WIDE[SASH], side * -hx * 0.2)
		CRAFTSMAN, BUNGALOW:
			return _between_windows(hx, CELL_WIDE[SASH], side * hx * 0.3)
		SPANISH:
			return _between_windows(hx, CELL_WIDE[SASH], -side * hx * 0.25)
		MODERN:
			return side * hx * 0.7
		VICTORIAN:
			return -side * hx * 0.55
		STILTS:
			return _between_windows(hx, CELL_WIDE[WIDE if chance & 2 else SASH], 0.0)
		CABIN:
			return _between_windows(hx, CELL_WIDE[SASH], side * hx * 0.2)
	return _between_windows(hx, CELL_WIDE[SASH], 0.0)


## How high a floor of a house is, and how much there is above the last one.
static func storey_of(style: int, hz: float, floors: int, part: bool) -> Vector2:
	if style == VICTORIAN and (not part and hz > 6.9 or floors == 3):
		return Vector2(3.1, 0.8)
	return Vector2(2.9, 0.4)


## Where the lowest floor of a house lies, how high each is, and how many there are.
## What stands beside a house may be lower: as many as fit above the ground.
static func floor_at(on: Island, o: int, y0 := on.ob_y0[o]) -> Vector3:
	var look := on.ob_look[o]
	var floors := (look >> 4) & 63
	var each := storey_of(look & 15, on.ob_hz[o], floors, look & PART != 0)
	var top := on.ob_y1[o] - each.y
	floors = clampi(roundi((top - y0 - 0.6) / each.x), 1, maxi(floors, 1))
	return Vector3(top - floors * each.x, each.x, floors)


## The covered porch along the front, for styles that have one: its middle, half its
## width and how deep it is.
static func porch_of(style: int, hx: float, chance: int) -> Vector3:
	match style:
		CRAFTSMAN:
			return Vector3(0.0, hx * 0.98, 2.3)
		BUNGALOW:
			return Vector3(0.0, hx * 0.98, 2.3) if chance & 64 else Vector3((1.0 if chance & 16 else -1.0) * hx * 0.45, hx * 0.55, 2.3)
		FARMHOUSE:
			return Vector3(0.0, hx, 2.2)
		CABIN:
			return Vector3(0.0, hx * 0.96, 1.9)
	return Vector3.ZERO


static func posts_of(porch: Vector3) -> int:
	return clampi(roundi(porch.y * 2.0 / 2.7), 1, 5)


## Where one leaves the house: x, how far that is before the wall, half the width of the
## landing there or 0 if it is a porch, and half the width of the path.
static func front_of(style: int, hx: float, chance: int) -> Vector4:
	var x := door_x(style, hx, chance)
	match style:
		CRAFTSMAN, BUNGALOW, FARMHOUSE, CABIN:
			# Between two posts, the nearest pair to the door.
			var porch := porch_of(style, hx, chance)
			var step := (porch.y * 2.0 - 0.32) / posts_of(porch)
			var first := porch.x - porch.y + 0.16
			first += clampf(floorf((x - first) / step), 0.0, posts_of(porch) - 1.0) * step
			return Vector4(clampf(x, first + minf(1.0, step * 0.5), first + step - minf(1.0, step * 0.5)), porch.z, 0.0, 0.6)
		MANSION:
			return Vector4(x, 2.2, 0.0, 1.0)
		RANCH:
			return Vector4(x, 1.5, 0.95, 0.6)
		COLONIAL:
			return Vector4(x, 1.25, 1.28, 0.65)
		MODERN:
			return Vector4(x, 1.35, 1.0, 0.7)
	return Vector4(x, 1.1, 0.95, 0.6)


static func trailer_floor(on: Island, o: int) -> float:
	return maxf(on.ground(on.ob_x[o], on.ob_z[o], -1e9).x + 0.55, on.ob_y0[o] + 0.6)


func _house(o: int, hx: float, hz: float, y0: float, y1: float, _floors: int, look: int) -> void:
	var part := look & PART != 0
	var turned := look & TURNED != 0
	var lies := floor_at(isl, o, y0)
	var floor_y := lies.x
	var each := lies.y
	var floors := int(lies.z)
	var stuff := PLASTER
	var windows := SASH
	var col := _of(STUCCO, _pal)
	var trim := _of(TRIM, _pal >> 2)
	var roof := _of(DARK_ROOF, _chance >> 3)
	var roof_stuff := ROOFING
	var pitch := 0.42
	var over := 0.55
	var hip := false
	var gable_stuff := -1
	match _style:
		RANCH:
			stuff = [PLASTER, BOARDS, BATTENS, BRICK][_chance & 3]
			col = _of(BRICKS, _pal) if stuff == BRICK else (_of(STUCCO, _pal) if stuff == PLASTER else _of(WOOD, _pal))
			pitch = 0.3
			over = 0.75
			hip = _chance & 12 == 0
		CRAFTSMAN:
			stuff = SHINGLE if _chance & 1 == 0 else BOARDS
			col = _of(WOOD, _pal)
			pitch = 0.46
			over = 0.8
			turned = not turned if hz > hx else turned
			gable_stuff = SHINGLE
		COLONIAL:
			stuff = BRICK if _chance & 3 == 0 else BOARDS
			col = _of(BRICKS, _pal) if stuff == BRICK else (_c("f1efe8") if _chance & 4 else _of(WOOD, _pal))
			trim = _c("f4f1e8")
			pitch = 0.55
			over = 0.35
		SPANISH:
			col = _of(STUCCO, _pal)
			trim = _c("4b4038")
			roof = _of(CLAY, _chance >> 3)
			roof_stuff = TILES
			pitch = 0.32
			over = 0.45
			hip = _chance & 2 == 0
		MODERN:
			col = [_c("f4f1e8"), _c("e8e4d8"), _c("9b9a94"), _c("cfc9b8"), _c("54616a")][_pal % 5]
			windows = WIDE
			trim = _c("1c2022")
		VICTORIAN:
			stuff = BOARDS
			col = _of(LADIES, _pal)
			trim = _c("f4f1e8")
			windows = TALL
			pitch = 0.9
			over = 0.35
			turned = hz > hx
			gable_stuff = SHINGLE
		BUNGALOW:
			stuff = [PLASTER, BOARDS, SHINGLE][_chance % 3]
			col = _of(PASTEL if _chance & 8 else WOOD, _pal)
			pitch = 0.4
			hip = _chance & 1 == 0
			over = 0.7
		STILTS:
			stuff = BOARDS if _chance & 1 else BATTENS
			col = _of(PASTEL, _pal)
			trim = _c("f4f1e8")
			windows = WIDE if _chance & 2 else SASH
			roof = [_c("9da3a4"), _c("54616a"), _c("b33a2c"), _c("b0b4b4")][_chance >> 4 & 3]
			roof_stuff = RIBBED
			pitch = 0.36
			over = 0.8
		FARMHOUSE:
			stuff = BOARDS
			col = _c("f1efe8") if _chance & 3 else _of(WOOD, _pal)
			trim = _c("f4f1e8") if _chance & 4 else _c("1c2022")
			roof = _c("3d4244") if _chance & 8 else _c("9da3a4")
			roof_stuff = RIBBED
			pitch = 0.75
			over = 0.45
		MANSION:
			stuff = PLASTER if _chance & 1 else STONE
			col = _of(STUCCO, _pal)
			windows = SASH
			hip = true
			pitch = 0.5
			over = 0.6
			if _chance & 2:
				roof = _of(CLAY, _chance >> 3)
				roof_stuff = TILES
		_:
			stuff = LOGS
			col = [_c("8d7358"), _c("6d5a45"), _c("a57d63")][_pal % 3]
			trim = _c("3a3f42") if _chance & 1 else _c("5a4636")
			pitch = 0.85
			over = 0.7
			roof = [_c("3d4244"), _c("4b4038"), _c("8a3a2c"), _c("44503f")][_chance >> 4 & 3]
			roof_stuff = RIBBED if _chance & 4 else ROOFING
	col.a = trim.get_luminance()
	if level == 0 and not part:
		_garden(hx, hz)
		_walk(o)
	if _style == MODERN:
		_modern(hx, hz, y0, y1, floor_y, floors, each, stuff, windows, col, part)
		return
	if _style == STILTS and not part:
		_on_stilts(o, hx, hz, y0, y1, floor_y, floors, each, stuff, windows, col, roof, pitch, over, look)
		return
	_storeys(hx, hz, y0, y1, floor_y, each, stuff, windows, col)
	var width := hx if turned else hz
	var rise := width * pitch
	if gable_stuff < 0:
		gable_stuff = stuff
	_roof(Vector3(0, y1, 0), hx, hz, rise, over if not part or level < 2 else 0.3, roof, roof_stuff, col, gable_stuff, hip, turned, trim)
	if level == 2 or part:
		if level == 0 and part and _style == SPANISH and turned: # a round-headed window
			_mat(PLASTER)
			k.tag.y = 0.0
			_box(Vector3(0, floor_y + 2.7, -hz - 0.04), Vector3(0.9, 0.08, 0.05), _c("6d5a45"))
		return
	var side := 1.0 if _chance & 16 else -1.0
	var door := _of(DOORS, _pal >> 1)
	var cell := CELL_WIDE[windows]
	match _style:
		RANCH:
			var x := door_x(_style, hx, _chance)
			_door(x, -hz, floor_y, door, 0.52, 2.12, _chance & 32 == 0)
			_porch_roof(x, hz, 1.9, 1.5, floor_y, roof, roof_stuff, trim, 2)
			_chimney(side * -hx * 0.62, hz * 0.2, y1, y1 + rise + 0.7, _of(BRICKS, _pal))
			if stuff == BATTENS or stuff == BOARDS: # a skirt of stone along the front
				if level == 0:
					_mat(STONE)
					if _gap == null:
						_box(Vector3(0, floor_y + 0.3, -hz - 0.04), Vector3(hx * 0.98, 0.42, 0.05), _c("a9a79d"))
					else:
						for p: Vector2 in [Vector2(-hx * 0.98, x - 0.75), Vector2(x + 0.75, hx * 0.98)]:
							_box(Vector3((p.x + p.y) * 0.5, floor_y + 0.3, -hz - 0.04), Vector3((p.y - p.x) * 0.5, 0.42, 0.05), _c("a9a79d"))
			_shutters(hx, -hz, floor_y, each, 1, cell, door, clampi(int((x + hx) / (hx * 2.0) * maxi(roundi(hx * 2.0 / cell), 1)), 0, 9))
		CRAFTSMAN, BUNGALOW:
			var x := door_x(_style, hx, _chance)
			_door(x, -hz, floor_y, door, 0.52, 2.15, true)
			_porch(hx, hz, floor_y, y1 if floors == 1 else floor_y + each, roof, roof_stuff, _c("f4f1e8"), true)
			_chimney(-side * (hx + 0.2), 0.0, y0, y1 + rise * 0.72 + 0.8, _of(BRICKS, _pal >> 1), STONE if _chance & 32 else BRICK, 0.5)
			if _style == CRAFTSMAN and floors == 1 and _chance & 128: # a dormer
				_dormer(0.0, hx, hz, y1, rise, turned, roof, roof_stuff, col)
		COLONIAL:
			var x := door_x(_style, hx, _chance)
			_door(x, -hz, floor_y, door, 0.56, 2.3)
			_shutters(hx, -hz, floor_y, each, floors, cell, [_c("2f4a44"), _c("1c2022"), _c("8a3a2c"), _c("54616a")][_pal & 3], clampi(int((x + hx) / (hx * 2.0) * maxi(roundi(hx * 2.0 / cell), 1)), 0, 9))
			_porch_roof(x, hz, 1.25, 1.2, floor_y, roof, roof_stuff, _c("f4f1e8"), 8)
			_chimney(side * (hx - 0.6), 0.0, y1, y1 + rise + 0.9, _of(BRICKS, _pal))
			if _chance & 64 and level == 0:
				for s: float in [-0.5, 0.5]:
					_dormer(s * hx * 1.1, hx, hz, y1, rise, turned, roof, roof_stuff, col)
		SPANISH:
			var x := door_x(_style, hx, _chance)
			_door(x, -hz, floor_y, _c("6d5a45"), 0.6, 2.3)
			if level == 0: # an arch over the door, beams that stick out of the wall
				_mat(PLASTER)
				for m in 7:
					var a := PI * m / 6.0
					_box(Vector3(x - cos(a) * 0.95, floor_y + 2.2 + sin(a) * 0.62, -hz - 0.1), Vector3(0.2, 0.13, 0.12), col.lightened(0.1))
				k.tag.y = 0.0
				if floors == 2:
					var bx := _between_windows(hx, cell, side * hx * 0.4)
					_box(Vector3(bx, floor_y + each - 0.02, -hz - 0.5), Vector3(1.3, 0.07, 0.5), _c("6d5a45"))
					_fence(Vector3(bx + 1.28, floor_y + each + 0.05, -hz - 0.97), Vector3(bx - 1.28, floor_y + each + 0.05, -hz - 0.97), 0.95, _c("1c2022"))
					_fence(Vector3(bx + 1.28, floor_y + each + 0.05, -hz), Vector3(bx + 1.28, floor_y + each + 0.05, -hz - 0.97), 0.95, _c("1c2022"))
					_fence(Vector3(bx - 1.28, floor_y + each + 0.05, -hz - 0.97), Vector3(bx - 1.28, floor_y + each + 0.05, -hz), 0.95, _c("1c2022"))
				else:
					for m in int(hx * 2.0 / 1.1):
						_box(Vector3(-hx + 0.5 + m * 1.1, y1 - 0.42, -hz - 0.14), Vector3(0.07, 0.07, 0.16), _c("6d5a45"))
			_chimney(side * hx * 0.55, 0.2, y1, y1 + rise + 0.7, col, PLASTER)
		VICTORIAN:
			_bay(side, hx, hz, floor_y, floors, each, col, y1)
			var x := door_x(_style, hx, _chance)
			_door(x, -hz, floor_y, door, 0.5, 2.4, true)
			if level == 0:
				_mat(PLASTER)
				k.tag.y = 0.0
				_box(Vector3(x, floor_y + 2.95, -hz - 0.45), Vector3(0.95, 0.09, 0.5), _c("f4f1e8"))
				for s: float in [-1.0, 1.0]:
					_post(Vector3(x + s * 0.8, floor_y - 0.1, -hz - 0.8), 0.07, 3.0, _c("f4f1e8"), 6)
				# A cornice with little brackets.
				_box(Vector3(0, y1 - 0.12, -hz - 0.12), Vector3(hx + 0.05, 0.12, 0.16), _c("f4f1e8"))
				for m in int(hx * 2.0 / 0.7):
					_box(Vector3(-hx + 0.35 + m * 0.7, y1 - 0.36, -hz - 0.08), Vector3(0.06, 0.13, 0.1), _c("f4f1e8"))
				if turned: # a pattern in the gable
					_box(Vector3(0, y1 + rise * 0.36, -hz - 0.05), Vector3(0.45, 0.5, 0.05), _c("f4f1e8"))
					_mat(GLASS)
					_box(Vector3(0, y1 + rise * 0.36, -hz - 0.08), Vector3(0.33, 0.38, 0.05), _c("2a2d2f"))
			_chimney(-side * hx * 0.6, hz * 0.4, y1, y1 + rise * 0.6 + 1.0, _of(BRICKS, _pal), BRICK, 0.34)
		FARMHOUSE:
			var x := door_x(_style, hx, _chance)
			_door(x, -hz, floor_y, door, 0.52, 2.15)
			_porch(hx, hz, floor_y, floor_y + each, roof, roof_stuff, _c("f4f1e8"), false)
			# A gable across the front.
			_roof(Vector3(0, y1, -hz * 0.5), hx * 0.4, hz * 0.52, hx * 0.4 * 0.95, 0.35, roof, roof_stuff, col, BOARDS, false, true, trim)
			_chimney(side * hx * 0.7, 0.0, y1, y1 + rise + 0.6, _of(BRICKS, _pal))
		MANSION:
			var x := door_x(_style, hx, _chance)
			_door(x, -hz, floor_y, door, 0.95, 2.7, true)
			if level < 2: # a portico as high as the house
				var deep := 2.2
				_mat(CONCRETE)
				_box(Vector3(x, (floor_y + 0.02 + y0) * 0.5, -hz - deep * 0.5), Vector3(3.0, (floor_y + 0.02 - y0) * 0.5, deep * 0.5), _c("b9b6ab"))
				_mat(PLASTER)
				k.tag.y = 0.0
				for m in 4:
					var px := x - 2.6 + m * 1.733
					_post(Vector3(px, floor_y, -hz - deep + 0.3), 0.19, floors * each - 0.4, _c("f4f1e8"), 8 if level == 0 else 4)
				_box(Vector3(x, y1 - 0.55, -hz - deep * 0.5), Vector3(3.05, 0.25, deep * 0.5), _c("f4f1e8"))
				_roof(Vector3(x, y1 - 0.3, -hz - deep * 0.5 + 0.6), 3.05, deep * 0.5 + 0.6, 1.35, 0.15, roof, roof_stuff, _c("f4f1e8"), PLASTER, false, true)
			for s: float in [-1.0, 1.0]:
				_chimney(s * hx * 0.72, 0.3, y1, y1 + rise + 0.5, _of(BRICKS, _pal), STONE)
			_pool(hx, hz, side)
		CABIN:
			var x := door_x(_style, hx, _chance)
			_door(x, -hz, floor_y, door, 0.5, 2.05)
			_porch(hx, hz, floor_y, floor_y + each, roof, roof_stuff, _c("8d7358"), false)
			_chimney(-side * (hx + 0.3), 0.0, y0, y1 + rise * 0.8 + 1.0, _c("9b9a94"), STONE, 0.55)
	if level == 0:
		_bits(hx, hz, y1, floor_y, rise, side)


## Small things that everybody has: a box for the air conditioning, a dish, a meter.
func _bits(hx: float, hz: float, y1: float, floor_y: float, _rise: float, side: float) -> void:
	_mat(PLASTER)
	k.tag.y = 0.0
	if _chance & 3 != 0:
		var on := _t * Vector3(side * hx * 0.5, 0, hz + 0.55)
		var y := isl.ground(on.x, on.z, -1e9).x
		_box(Vector3(side * hx * 0.5, y + 0.36, hz + 0.55), Vector3(0.45, 0.46, 0.36), _c("b0b4b4"))
		_box(Vector3(side * hx * 0.5, y + 0.84, hz + 0.55), Vector3(0.36, 0.02, 0.28), _c("3d4244"))
	_box(Vector3(side * (hx + 0.06), floor_y + 1.3, hz * 0.6), Vector3(0.07, 0.24, 0.16), _c("7f8b8f"))
	if _chance & 24 == 8:
		k.column(_t * Transform3D(Basis(Vector3.RIGHT, -1.1), Vector3(-side * hx * 0.8, y1 + 0.35, -hz - 0.2)), 0.05, 0.36, 0.1, 9, _c("b0b4b4"))
	# A back door with its steps, unless something was built there or the hill is in the way.
	var out := _t * Vector3(-side * hx * 0.35, 0, hz + 0.8)
	if _gap != null or isl.ground(out.x, out.z, -1e9).x > floor_y + 0.2 or isl.push_out(out.x, out.z, 0.2, floor_y + 0.3, floor_y + 1.5, false) != Vector2(out.x, out.z):
		return
	_stoop(-side * hx * 0.35, hz, floor_y, 0.45, 1.0)
	_mat(PLASTER)
	k.tag.y = 0.0
	_box(Vector3(-side * hx * 0.35, floor_y + 1.05, hz + 0.03), Vector3(0.62, 1.12, 0.05), _c("f4f1e8"))
	_mat(GLASS)
	_box(Vector3(-side * hx * 0.35, floor_y + 1.05, hz + 0.06), Vector3(0.5, 1.0, 0.05), _c("2a2d2f"))


## A small roof on posts over a door.
func _porch_roof(x: float, hz: float, wide: float, deep: float, floor_y: float, roof: Color, stuff: int, trim: Color, sides: int) -> void:
	if level == 2:
		return
	_roof(Vector3(x, floor_y + 2.75, -hz - deep * 0.5), wide, deep * 0.5, wide * 0.4, 0.12, roof, stuff, _c("f4f1e8"), PLASTER, false, true, trim)
	if level > 0:
		return
	_mat(PLASTER)
	k.tag.y = 0.0
	for s: float in [-1.0, 1.0]:
		_post(Vector3(x + s * (wide - 0.12), floor_y - 0.4, -hz - deep + 0.14), 0.08 if sides < 8 else 0.12, 3.15, _c("f4f1e8"), 4 if sides < 8 else 8)


## A covered porch along the front.
func _porch(hx: float, hz: float, floor_y: float, y_wall: float, roof: Color, stuff: int, trim: Color, stout: bool) -> void:
	if level == 2:
		return
	var porch := porch_of(_style, hx, _chance)
	var mid := porch.x
	var wide := porch.y
	var deep := porch.z
	var z := -hz - deep
	_lean_to(mid - wide - 0.25, mid + wide + 0.25, z - 0.3, -hz, y_wall - 0.55, y_wall + 0.12, roof, stuff)
	_mat(PLANKS)
	var foot := floor_y - 0.83
	if level == 0: # closed down to the ground
		for q: Vector2 in [Vector2(mid - wide, z), Vector2(mid, z), Vector2(mid + wide, z)]:
			var p := _t * Vector3(q.x, 0, q.y)
			foot = minf(foot, isl.ground(p.x, p.z, -1e9).x - 0.15)
	_box(Vector3(mid, (floor_y - 0.01 + foot) * 0.5, -hz - deep * 0.5), Vector3(wide, (floor_y - 0.01 - foot) * 0.5, deep * 0.5), _c("9b9a94"))
	var n := posts_of(porch)
	_mat(PLASTER)
	k.tag.y = 0.0
	for m in n + 1:
		var x := mid - wide + 0.16 + m * (wide * 2.0 - 0.32) / n
		if level == 1:
			_post(Vector3(x, floor_y, z + 0.16), 0.09, y_wall - 0.5 - floor_y, trim)
			continue
		if stout:
			_mat(STONE)
			_box(Vector3(x, floor_y + 0.45, z + 0.18), Vector3(0.24, 0.5, 0.24), _c("a9a79d"))
			_mat(PLASTER)
			k.tag.y = 0.0
			_box(Vector3(x, floor_y + 0.95 + (y_wall - floor_y - 1.45) * 0.5, z + 0.18), Vector3(0.12, (y_wall - floor_y - 1.45) * 0.5, 0.12), trim, false)
		else:
			_post(Vector3(x, floor_y, z + 0.16), 0.065, y_wall - 0.5 - floor_y, trim)
	if level == 0:
		_box(Vector3(mid, y_wall - 0.6, z + 0.16), Vector3(wide, 0.1, 0.07), trim)
		var gap := 0.75
		var gate := front_of(_style, hx, _chance).x
		if mid + wide - 0.2 > gate + gap:
			_fence(Vector3(mid + wide - 0.2, floor_y, z + 0.16), Vector3(gate + gap, floor_y, z + 0.16), 0.85, trim)
		if gate - gap > mid - wide + 0.2:
			_fence(Vector3(gate - gap, floor_y, z + 0.16), Vector3(mid - wide + 0.2, floor_y, z + 0.16), 0.85, trim)
		for s: float in [-1.0, 1.0]: # and at its ends
			_fence(Vector3(mid + s * (wide - 0.06), floor_y, z + 0.16), Vector3(mid + s * (wide - 0.06), floor_y, -hz), 0.85, trim)


func _dormer(x: float, _hx: float, hz: float, y1: float, rise: float, turned: bool, roof: Color, stuff: int, col: Color) -> void:
	if turned or level > 0:
		return
	var y := y1 + rise * 0.22
	var z := -hz * 0.62
	_mat(BOARDS, SASH)
	_ring(x - 0.8, z - 0.1, x + 0.8, z + hz * 0.55, y, y + 1.35, y - 0.62, col, 3.1)
	_roof(Vector3(x, y + 1.3, z + hz * 0.22), 0.8, hz * 0.32, 0.55, 0.18, roof, stuff, col, BOARDS, false, true)


## Windows that stand out from the front, all the way up.
func _bay(side: float, hx: float, hz: float, floor_y: float, floors: int, each: float, col: Color, y1: float) -> void:
	if level == 2:
		return
	var x := side * hx * 0.42
	var w := hx * 0.44
	var d := 0.75
	var top := floor_y + floors * each - 0.05
	var a := Vector2(x + w, -hz)
	var b := Vector2(x + w * 0.55, -hz - d)
	var c := Vector2(x - w * 0.55, -hz - d)
	var e := Vector2(x - w, -hz)
	_mat(BOARDS, TALL)
	for p: Array in [[a, b], [b, c], [c, e]]:
		_wall(p[0], p[1], floor_y, top, floor_y, col, 2.0)
	_mat(BOARDS)
	for p: Array in [[a, b], [b, c], [c, e]]:
		_wall(p[0], p[1], floor_y - 1.3, floor_y, floor_y, col.darkened(0.15))
	_mat(ROOFING)
	var tip := Vector3(x, minf(top + 0.75, y1 + 0.5), -hz)
	for p: Array in [[a, b], [b, c], [c, e]]:
		k.tri(_t * Vector3(p[0].x, top, p[0].y), _t * Vector3(p[1].x, top, p[1].y), _t * tip, _c("4b4038"))
	if level == 0:
		_mat(PLASTER)
		k.tag.y = 0.0
		for f in floors + 1:
			var y := floor_y + f * each - 0.06
			for p: Array in [[a, b], [b, c], [c, e]]:
				var n: Vector2 = ((p[1] as Vector2) - p[0]).orthogonal().normalized() * 0.05
				_quad(Vector3(p[0].x + n.x, y - 0.1, p[0].y + n.y), Vector3(p[1].x + n.x, y - 0.1, p[1].y + n.y), Vector3(p[1].x + n.x, y + 0.1, p[1].y + n.y), Vector3(p[0].x + n.x, y + 0.1, p[0].y + n.y), _c("f4f1e8"))


## White boxes, much glass, a roof that reaches out and a wall of wood.
func _modern(hx: float, hz: float, y0: float, y1: float, floor_y: float, floors: int, each: float, stuff: int, windows: int, col: Color, part: bool) -> void:
	var side := 1.0 if _chance & 16 else -1.0
	if level == 2:
		_storeys(hx, hz, y0, y1, floor_y, each, stuff, windows, col)
		_parapet(hx, hz, y1, 0.0, col, _c("b9b6ab"))
		return
	_storeys(hx, hz, y0, y1, floor_y, each, stuff, windows, col)
	_mat(PLASTER)
	k.tag.y = 0.0
	if _chance & 1 or part:
		_parapet(hx, hz, y1, 0.35, col, _c("b9b6ab"))
	else: # a thin roof that reaches far out
		_slab(Vector3(0, y1 + 0.1, -0.35), Vector3(hx + 0.9, 0.13, hz + 0.9), _c("e8e4d8") if _chance & 2 else _c("2a2d2f"))
	if part:
		return
	# One strip of the front is clad in wood, or stone.
	var w := hx * 0.3
	var x := door_x(MODERN, hx, _chance)
	_mat(PLANKS if _chance & 4 else STONE)
	var clad := _c("a57d63") if _chance & 4 else _c("9b9a94")
	if _gap == null:
		_box(Vector3(x, (floor_y + y1) * 0.5, -hz - 0.06), Vector3(w, (y1 - floor_y) * 0.5 + 0.1, 0.1), clad)
	else:
		var d := _gap.door
		for s: float in [-1.0, 1.0]:
			_box(Vector3(x + s * (w + d.y) * 0.5, (floor_y + y1) * 0.5, -hz - 0.06), Vector3((w - d.y) * 0.5, (y1 - floor_y) * 0.5 + 0.1, 0.1), clad)
		_slab(Vector3(x, (floor_y + d.z + y1 + 0.1) * 0.5, -hz - 0.06), Vector3(d.y, (y1 + 0.1 - floor_y - d.z) * 0.5, 0.1), clad)
	_door(x, -hz - 0.12, floor_y, _of(DOORS, _pal >> 1), 0.6, 2.4, true)
	if floors > 1: # a balcony with a wall of glass
		var bx := -side * hx * 0.32
		_mat(PLASTER)
		k.tag.y = 0.0
		_slab(Vector3(bx, floor_y + each - 0.05, -hz - 0.75), Vector3(hx * 0.62, 0.1, 0.75), _c("e8e4d8"))
		if level == 0:
			_mat(GLASS)
			for p: Array in [[Vector3(bx + hx * 0.6, 0, -hz - 1.45), Vector3(bx - hx * 0.6, 0, -hz - 1.45)], [Vector3(bx + hx * 0.6, 0, -hz), Vector3(bx + hx * 0.6, 0, -hz - 1.45)], [Vector3(bx - hx * 0.6, 0, -hz - 1.45), Vector3(bx - hx * 0.6, 0, -hz)]]:
				var up := Vector3(0, floor_y + each + 0.05, 0)
				_fence((p[0] as Vector3) + up, (p[1] as Vector3) + up, 1.0, _c("54616a"), true)
	if level == 0:
		_mat(CONCRETE)
		_box(Vector3(-side * hx * 0.3, floor_y - 0.34, hz + 1.3), Vector3(hx * 0.6, 0.33, 1.3), _c("b9b6ab"))
		_mat(PLASTER)
		k.tag.y = 0.0
		for m in 1 + (_chance >> 6): # panels that catch the sun
			_quad(Vector3(-hx * 0.6 + m * 1.5, y1 + 0.42, 0.9), Vector3(-hx * 0.6 + m * 1.5 + 1.35, y1 + 0.42, 0.9), Vector3(-hx * 0.6 + m * 1.5 + 1.35, y1 + 0.95, -0.7), Vector3(-hx * 0.6 + m * 1.5, y1 + 0.95, -0.7), _c("244056"))
	_pool(hx, hz, side)


## Up on posts by the beach, with a deck in front and stairs.
func _on_stilts(o: int, hx: float, hz: float, y0: float, y1: float, floor_y: float, floors: int, each: float, stuff: int, windows: int, col: Color, roof: Color, pitch: float, over: float, look: int) -> void:
	var up := floor_y + (each if floors > 1 else 0.0)
	var white := _c("f4f1e8")
	if floors > 1: # the space underneath, behind a lattice
		_mat(BATTENS)
		_ring(-hx, -hz, hx, hz, y0, up, floor_y, _c("8d7358"))
	_storeys(hx, hz, up, y1, up, each, stuff, windows, col)
	_roof(Vector3(0, y1, 0), hx, hz, (hx if hz > hx else hz) * pitch, over, roof, RIBBED, col, stuff, _chance & 8 != 0, hz > hx)
	if level == 2:
		return
	var deep := DECK
	_mat(PLANKS)
	_slab(Vector3(0, up - 0.1, -hz - deep * 0.5), Vector3(hx, 0.1, deep * 0.5), _c("a57d63"))
	_mat(PLASTER)
	k.tag.y = 0.0
	for m in 4:
		_post(Vector3(-hx + 0.12 + m * (hx * 2.0 - 0.24) / 3.0, y0, -hz - deep + 0.15), 0.11, up - y0 - 0.1, _c("8d7358"), 4)
	_door(door_x(STILTS, hx, _chance), -hz, up, _of(DOORS, _pal), 0.8, 2.15, true)
	if level > 0:
		return
	_fence(Vector3(hx - 0.05, up, -hz - deep + 0.05), Vector3(-hx + 0.05, up, -hz - deep + 0.05), 0.95, white)
	for s: float in [-1.0, 1.0]: # on one side the stairs begin, see FrontWalk
		var stairs := s == (1.0 if look & FrontWalk.TURN else -1.0)
		_fence(Vector3(s * (hx - 0.05), up, -hz), Vector3(s * (hx - 0.05), up, -hz - deep + (FrontWalk.WIDE if stairs else 0.05)), 0.95, white)
	if floors > 1:
		_garage_door(0.0, -hz, floor_y - 0.05, minf(hx * 0.7, 2.6), 2.3, white)
		_drive(o, minf(hx * 0.7, 2.6) + 0.35, hz)


func _garage_door(x: float, z: float, y: float, half: float, high: float, col: Color) -> void:
	_mat(GARAGE_DOOR)
	if _gap == null:
		_quad(Vector3(x + half, y, z - 0.05), Vector3(x - half, y, z - 0.05), Vector3(x - half, y + high, z - 0.05), Vector3(x + half, y + high, z - 0.05), col, Vector2(0, 0), Vector2(half * 2.0, 0), Vector2(half * 2.0, high), Vector2(0, high))
	if level > 0:
		return
	_mat(PLASTER)
	k.tag.y = 0.0
	var trim := _c("f4f1e8")
	for s: float in [-1.0, 1.0]:
		_box(Vector3(x + s * (half + 0.09), y + high * 0.5, z - 0.05), Vector3(0.09, high * 0.5 + 0.15, 0.06), trim)
	_box(Vector3(x, y + high + 0.08, z - 0.05), Vector3(half + 0.18, 0.09, 0.06), trim)


## The garage of a home, always with its door to the street.
func _garage(o: int, hx: float, hz: float, y0: float, y1: float, look: int) -> void:
	var col := _of(STUCCO, _pal)
	var roof := _of(DARK_ROOF, _chance >> 3)
	var roof_stuff := ROOFING
	var stuff := PLASTER
	var pitch := 0.4
	match _style:
		RANCH:
			stuff = [PLASTER, BOARDS, BATTENS, BRICK][_chance & 3]
			col = _of(BRICKS, _pal) if stuff == BRICK else (_of(STUCCO, _pal) if stuff == PLASTER else _of(WOOD, _pal))
			pitch = 0.3
		SPANISH:
			roof = _of(CLAY, _chance >> 3)
			roof_stuff = TILES
			pitch = 0.32
		MODERN:
			col = [_c("f4f1e8"), _c("e8e4d8"), _c("9b9a94"), _c("cfc9b8"), _c("54616a")][_pal % 5]
		COLONIAL:
			stuff = BRICK if _chance & 3 == 0 else BOARDS
			col = _of(BRICKS, _pal) if stuff == BRICK else (_c("f1efe8") if _chance & 4 else _of(WOOD, _pal))
		VICTORIAN:
			stuff = BOARDS
			col = _of(LADIES, _pal)
			pitch = 0.7
		MANSION:
			stuff = PLASTER if _chance & 1 else STONE
			if _chance & 2:
				roof = _of(CLAY, _chance >> 3)
				roof_stuff = TILES
		FARMHOUSE:
			stuff = BOARDS
			col = _c("f1efe8") if _chance & 3 else _of(WOOD, _pal)
			roof = _c("3d4244") if _chance & 8 else _c("9da3a4")
			roof_stuff = RIBBED
			pitch = 0.7
		BUNGALOW:
			stuff = [PLASTER, BOARDS, SHINGLE][_chance % 3]
			col = _of(PASTEL if _chance & 8 else WOOD, _pal)
		_:
			stuff = SHINGLE if _chance & 1 == 0 else BOARDS
			col = _of(WOOD, _pal)
	_mat(stuff)
	if _gap != null:
		var low := _gap.y + _gap.garage[4]
		_ring_with_gap(hx, hz, y0, y1, y0, col, 0.0, 0.0, _gap.roll.y, low, low + _gap.roll.z)
	else:
		_ring(-hx, -hz, hx, hz, y0, y1, y0, col)
	if _style == MODERN:
		_parapet(hx, hz, y1, 0.3, col, _c("b9b6ab"))
	else:
		var turned := look & TURNED != 0
		_roof(Vector3(0, y1, 0), hx, hz, (hx if turned else hz) * pitch, 0.4, roof, roof_stuff, col, stuff, false, turned)
	if level == 2:
		return
	var front := _t * Vector3(0, 0, -hz - 0.4)
	var y := maxf(isl.ground(front.x, front.z, -1e9).x, y0 + 0.3) + 0.03
	var high := minf(2.25, y1 - y - 0.15)
	if high < 1.2:
		return
	var half := hx - 0.45
	var door := roll_door(_chance)
	if half > 2.3 and _chance & 64 and _gap == null: # two doors side by side
		for s: float in [-1.0, 1.0]:
			_garage_door(s * (half * 0.5 + 0.06), -hz, y, half * 0.5 - 0.12, high, door)
	else:
		_garage_door(0.0, -hz, y, minf(half, 2.6), high, door)
	_drive(o, hx, hz)


const DRIVE_MOST := 24.0 ## metres that a driveway is long at most


## Half the width of the driveway of box `o`, or 0 if it has none.
static func drive_of(on: Island, o: int) -> float:
	match on.ob_kind[o]:
		Island.OB_GARAGE:
			return minf(on.ob_hx[o] - 0.35, 2.7)
		Island.OB_HOUSE:
			if on.ob_look[o] & 15 == STILTS and on.ob_look[o] & PART == 0 and floor_at(on, o).z > 1.0:
				return minf(minf(on.ob_hx[o] * 0.7, 2.6), 2.7)
	return 0.0


## The way from a garage down to the street, laid on the ground.
func _drive(o: int, hx: float, hz: float) -> void:
	var half := minf(hx - 0.35, 2.7)
	var w := FrontWalk.before(isl, o)
	var far := w.reach(0.0, -hz)
	if far < 0.0 or far > DRIVE_MOST:
		return
	var n := maxi(ceili(far / (1.2 if level == 0 else 3.0)), 1)
	_mat(CONCRETE)
	k.tag.y = 0.0
	var col := _c("a9a79d") if _chance & 32 else _c("9b9a94")
	var down := Vector3(0, -0.3, 0)
	var y := w.sheet(half, -hz, far, n, level != 0)
	var many := 4 if level == 0 else 2 # parts across, for it may bend
	for m in n:
		var z0 := -hz - far * m / n
		var z1 := -hz - far * (m + 1) / n
		var q := m * 5
		for s in many:
			var x0 := half * (s * 2.0 / many - 1.0)
			var x1 := half * ((s + 1) * 2.0 / many - 1.0)
			var a := q + s * 4 / many
			var b := q + (s + 1) * 4 / many
			_quad(Vector3(x0, y[a], z0), Vector3(x1, y[b], z0), Vector3(x1, y[b + 5], z1), Vector3(x0, y[a + 5], z1), col, Vector2(x0, z0), Vector2(x1, z0), Vector2(x1, z1), Vector2(x0, z1))
		if level == 0:
			_quad(Vector3(half, y[q + 4], z0) + down, Vector3(half, y[q + 9], z1) + down, Vector3(half, y[q + 9], z1), Vector3(half, y[q + 4], z0), col.darkened(0.1))
			_quad(Vector3(-half, y[q + 5], z1) + down, Vector3(-half, y[q], z0) + down, Vector3(-half, y[q], z0), Vector3(-half, y[q + 5], z1), col.darkened(0.1))


# ------------------------------------------------------------ gardens

## What a garden begins with: shrubs along the front of the house, to its taste, left and
## right of the door and wherever no garage stands.
func _garden(hx: float, hz: float) -> void:
	var door := front_of(_style, hx, _chance).x
	var out := 0.75
	if _style == CRAFTSMAN or _style == BUNGALOW or _style == FARMHOUSE or _style == CABIN:
		out = 2.3 + 0.7 # in front of the porch
	elif _style == STILTS:
		out = 2.5
	var step := 1.25 if _style != MODERN else 1.0
	var n := int((hx * 2.0 - 0.6) / step)
	for m in n:
		var h := hash(_chance * 97 + _pal * 13 + m)
		var x := -hx + 0.3 + (m + 0.5) * (hx * 2.0 - 0.6) / n
		if absf(x - door) < 1.35:
			if _style != MANSION and _style != COLONIAL or absf(absf(x - door) - 1.2) > 0.5:
				continue
		_shrub(x, -hz - out - (h & 3) * 0.05, h, m)
	if _chance & 96 != 0: # and something at the corners
		for s: float in [-1.0, 1.0]:
			_shrub(s * (hx + 0.7), -hz - 0.2, hash(_chance + _pal * 5 + int(s)), 0 if s < 0.0 else 1)


func _shrub(x: float, z: float, h: int, m: int) -> void:
	var p := _t * Vector3(x, 0, z)
	if isl.in_something(p.x, p.z, 0.5) or isl.road_room(p.x, p.z) < 0.7:
		return
	p.y = isl.ground(p.x, p.z, -1e9).x - 0.05
	var some := (h >> 8 & 255) / 255.0
	var turn := (h >> 16 & 63) * 0.1
	var green := BrushKit.tint(BrushKit.LEAFY, h)
	match _style:
		COLONIAL, MANSION, RANCH: # clipped round, all alike, and roses between them
			if m % 3 == 1 and _chance & 1:
				BrushKit.plant(brush, BrushKit.BLOOM, p, 0.5, 0.85, turn, green, [BrushKit.WHITE, BrushKit.CRIMSON, BrushKit.ROSE, BrushKit.WHITE][_pal & 3])
			else:
				BrushKit.plant(brush, BrushKit.DOME, p, 0.52, 0.95, turn, _of(HEDGE, _pal))
		SPANISH:
			if m % 4 == 0: # bougainvillea climbs the wall
				BrushKit.plant(brush, BrushKit.BLOOM, p + _t.basis * Vector3(0, 0, 0.4), 0.95, 2.3 + some * 0.5, turn, green, BrushKit.MAGENTA if _chance & 4 else BrushKit.ORANGE)
			elif m % 4 == 2:
				BrushKit.plant(brush, BrushKit.SPIKE, p, 0.55, 0.7, turn, BrushKit.tint(BrushKit.AGAVE, h))
			else:
				BrushKit.plant(brush, BrushKit.BLOOM, p, 0.5, 0.6, turn, BrushKit.tint(BrushKit.SAGE_GREY, h), BrushKit.VIOLET)
		MODERN:
			if (m + _pal) % 3 == 0:
				BrushKit.plant(brush, BrushKit.SPIKE, p, 0.5, 0.72, turn, BrushKit.tint(BrushKit.AGAVE, h))
			else:
				BrushKit.plant(brush, BrushKit.TUFT, p, 0.5, 0.85, turn, BrushKit.tint(BrushKit.STRAW if _pal & 1 else BrushKit.FERN, h))
		CABIN:
			if h & 1:
				BrushKit.plant(brush, BrushKit.TUFT, p, 0.6, 0.6, turn, BrushKit.tint(BrushKit.FERN, h))
		STILTS:
			BrushKit.plant(brush, BrushKit.TUFT if h & 1 else BrushKit.SPIKE, p, 0.5, 0.75, turn, BrushKit.tint(BrushKit.DUNE if h & 1 else BrushKit.AGAVE, h))
		_: # a bit of everything
			if h % 5 < 2:
				BrushKit.plant(brush, BrushKit.BLOOM, p, 0.55 + some * 0.2, 0.7 + some * 0.4, turn, green, [BrushKit.ROSE, BrushKit.VIOLET, BrushKit.WHITE, BrushKit.GOLD, BrushKit.CRIMSON, BrushKit.VIOLET][(h >> 3) % 6])
			elif h % 5 < 4:
				BrushKit.plant(brush, BrushKit.DOME, p, 0.5 + some * 0.2, 0.7 + some * 0.4, turn, green)
			else:
				BrushKit.plant(brush, BrushKit.TUFT, p, 0.5, 0.7, turn, BrushKit.tint(BrushKit.FERN, h))


## From the door to the street, see FrontWalk: what lies on the ground, the stairs, and
## railings where one would fall.
func _walk(o: int) -> void:
	var w := FrontWalk.of(isl, o)
	if w == null:
		return
	var stuff := CONCRETE
	var laid := _c("b9b6ab") if _chance & 32 else _c("a9a79d")
	var rail := _c("1c2022")
	var tile := 1.0
	if isl.ob_kind[o] == Island.OB_TRAILER:
		laid = _c("a9a79d")
	else:
		match _style:
			SPANISH:
				laid = _c("b5533c")
				tile = 1.8
			CRAFTSMAN, BUNGALOW, VICTORIAN, FARMHOUSE:
				rail = _c("f4f1e8")
				if _chance & 7 == 1:
					laid = _c("b5533c")
			CABIN: # trodden earth
				laid = _c("8d7358")
				rail = _c("6d5a45")
			STILTS:
				stuff = PLANKS
				rail = _c("f4f1e8")
			MANSION:
				rail = _c("f4f1e8")
	var steps := laid if stuff == CONCRETE else _c("a57d63")
	if isl.ob_kind[o] == Island.OB_TRAILER or _style == CABIN:
		stuff = PLANKS
		steps = _c("8d7358")
	var hand: Array[Vector3] = [Vector3.INF, Vector3.INF, Vector3.INF, Vector3.INF] # where each railing has got to
	var number := 0
	for p in w.parts:
		var x0 := p[1]
		var z0 := p[2]
		var x1 := p[3]
		var z1 := p[4]
		if int(p[0]) == FrontWalk.SLAB:
			_mat(CONCRETE)
			k.tag.y = 0.0
			var gap := 0.07 if _style == MODERN else 0.0
			var c: Array[Vector3] = [Vector3(x0, p[5], z1), Vector3(x1, p[6], z1), Vector3(x1, p[8], z0 + gap), Vector3(x0, p[7], z0 + gap)]
			_quad(c[0], c[1], c[2], c[3], laid, Vector2(x0, z1) * tile, Vector2(x1, z1) * tile, Vector2(x1, z0 + gap) * tile, Vector2(x0, z0 + gap) * tile)
			var down := Vector3(0, -0.22, 0)
			_quad(c[1] + down, c[2] + down, c[2], c[1], laid.darkened(0.1))
			_quad(c[3] + down, c[0] + down, c[0], c[3], laid.darkened(0.1))
			hand.fill(Vector3.INF)
			continue
		var y := p[5]
		var low := minf(p[6] - 0.12, y - 0.12)
		var high := y - p[6]
		_mat(stuff if high > 0.2 else CONCRETE)
		k.tag.y = 0.0
		if stuff == PLANKS and high > 0.75: # one sees through under these
			_slab(Vector3((x0 + x1) * 0.5, y - 0.04, (z0 + z1) * 0.5), Vector3((x1 - x0) * 0.5, 0.04, (z1 - z0) * 0.5 + 0.02), steps)
			if int(p[0]) == FrontWalk.PLATE:
				for q: Vector2 in [Vector2(x0 + 0.06, z0 + 0.06), Vector2(x1 - 0.06, z0 + 0.06), Vector2(x0 + 0.06, z1 - 0.06), Vector2(x1 - 0.06, z1 - 0.06)]:
					_box(Vector3(q.x, (y + low) * 0.5, q.y), Vector3(0.05, (y - low) * 0.5 - 0.05, 0.05), steps.darkened(0.2), false)
		else:
			_box(Vector3((x0 + x1) * 0.5, (y + low) * 0.5, (z0 + z1) * 0.5), Vector3((x1 - x0) * 0.5, (y - low) * 0.5, (z1 - z0) * 0.5), steps if high > 0.2 else laid)
		_mat(PLASTER)
		k.tag.y = 0.0
		var sides := int(p[7])
		number += 1
		for m in 4:
			if sides & (1 << m) == 0 or high < (0.62 if int(p[0]) == FrontWalk.PLATE else 0.5):
				hand[m] = Vector3.INF
				continue
			var a := Vector3([x0 + 0.05, x1 - 0.05, x1, x1][m], y, [z1, z1, z0 + 0.05, z1 - 0.05][m])
			var b := Vector3([x0 + 0.05, x1 - 0.05, x0, x0][m], y, [z0, z0, z0 + 0.05, z1 - 0.05][m])
			var up := Vector3(0, 0.92, 0)
			if int(p[0]) == FrontWalk.PLATE:
				_fence(a, b, 0.92, rail)
				hand[m] = Vector3.INF
				continue
			var mid := (a + b) * 0.5
			if hand[m] != Vector3.INF:
				_beam(hand[m], mid + up, 0.03, rail)
				if stuff == PLANKS: # what the steps rest on
					_beam(hand[m] - Vector3(0, 1.04, 0), mid - Vector3(0, 0.12, 0), 0.06, steps.darkened(0.2))
			hand[m] = mid + up
			if number % 2 == 0:
				_box(mid + Vector3(0, 0.42, 0), Vector3(0.018, 0.46, 0.018), rail, false)


## Green walls, clipped straight but still leaves. Low ones are kept deep below the
## ground, where nobody runs into them.
func _hedge(hx: float, hz: float, y0: float, y1: float, tall: float) -> void:
	if _style == 1:
		y0 = y1 + 5.0 - 0.3
		y1 = y0 + 0.3 + tall
	_mat(PLASTER)
	k.tag.y = 2.0 # leaves, see the shader
	var col := _of(HEDGE, _pal)
	if level > 0:
		_box(Vector3(0, (y0 + y1) * 0.5, 0), Vector3(hx, (y1 - y0) * 0.5, hz), col)
		return
	var n := maxi(roundi(hx * 2.0 / 0.9), 1)
	var last: Array[Vector3] = []
	for m in n + 1:
		var h := hash(int(_t.origin.x * 8.0) * 31 + int(_t.origin.z * 8.0) + m * 7)
		var x := -hx + m * hx * 2.0 / n
		var bulge := (h & 15) * 0.006 - 0.045
		var lift := (h >> 4 & 15) * 0.006 - 0.045
		var ring: Array[Vector3] = [Vector3(x, y0, -hz * 0.92), Vector3(x, y1 - 0.14 + lift, -hz - bulge), Vector3(x, y1 + lift, -hz * 0.68), Vector3(x, y1 + lift, hz * 0.68), Vector3(x, y1 - 0.14 + lift, hz + bulge), Vector3(x, y0, hz * 0.92)]
		if m == 0 or m == n:
			var a := [ring[0], ring[5], ring[4], ring[1]] if m == n else [ring[5], ring[0], ring[1], ring[4]]
			var b := [ring[1], ring[4], ring[3], ring[2]] if m == n else [ring[4], ring[1], ring[2], ring[3]]
			for f: Array in [a, b]:
				_quad(f[1], f[0], f[3], f[2], col, Vector2(f[1].z, f[1].y - y0), Vector2(f[0].z, f[0].y - y0), Vector2(f[3].z, f[3].y - y0), Vector2(f[2].z, f[2].y - y0))
		if m > 0:
			var from := x - hx * 2.0 / n
			var up := PackedFloat32Array([0.0, y1 - y0 - 0.14, y1 - y0, y1 - y0 + hz * 1.36, y1 - y0 + 0.14, 0.0])
			for q in 5:
				var light := 1.12 if q == 2 else (1.05 if q == 1 or q == 3 else 1.0)
				_quad(last[q + 1], ring[q + 1], ring[q], last[q], col * light, Vector2(from, up[q + 1]), Vector2(x, up[q + 1]), Vector2(x, up[q]), Vector2(from, up[q]))
		last = ring


const BLOCKS: Array[String] = ["b3a184", "a59a86", "9f917a", "b8a88c", "a39c8e"]
const RUBBLE: Array[String] = ["8d8577", "9a8f7c", "857c6e", "958a78"]

## A wall that holds back a hillside, with its front at -hz: of brick, of large blocks or of
## rough stone. Its rows are level, its top runs along with the road. The earth behind it
## belongs to the ground, see TileBuilder._banks.
func _bank(hx: float, hz: float, y0: float, line: Vector2, pal: int) -> void:
	var col := _of([BRICKS, BLOCKS, RUBBLE][_style], pal)
	var each := 0.4 if _style == 1 else 1.0 # blocks are bricks, only larger
	_mat(STONE if _style == 2 else BRICK)
	var ya := line.x - line.y * 0.5
	var yb := line.x + line.y * 0.5
	var foot := floorf(y0 / 3.0) * 3.0 # so that the rows of two pieces meet
	var u := hx * 2.0 * each
	_quad(Vector3(hx, y0, -hz), Vector3(-hx, y0, -hz), Vector3(-hx, ya, -hz), Vector3(hx, yb, -hz), col,
			Vector2(0, (y0 - foot) * each), Vector2(u, (y0 - foot) * each), Vector2(u, (ya - foot) * each), Vector2(0, (yb - foot) * each))
	for s: float in [-1.0, 1.0]: # its ends, as far as the earth behind it stands out from the hill
		var y := ya if s < 0.0 else yb
		var next := _t * Vector3(s * (hx + 0.4), 0, 0)
		if absf(isl.bank_top(next.x, next.z, -1e8) - y) < 0.25:
			continue # the next piece begins there
		var was := y
		var parts := 6 if level == 0 else 2
		for m in parts:
			var za := lerpf(-hz, hz + 0.3, float(m) / parts)
			var zb := lerpf(-hz, hz + 0.3, (m + 1.0) / parts)
			var p := _t * Vector3(s * (hx - 0.05), 0, zb)
			var hill := isl.look(p.x, p.z, -1e9).x
			var now := maxf(isl.bank_top(p.x, p.z, hill), hill)
			var a := za if s < 0.0 else zb
			var b := zb if s < 0.0 else za
			var at_a := was if s < 0.0 else now
			var at_b := now if s < 0.0 else was
			_quad(Vector3(s * hx, y0, a), Vector3(s * hx, y0, b), Vector3(s * hx, at_b, b), Vector3(s * hx, at_a, a), col,
					Vector2(a * each, (y0 - foot) * each), Vector2(b * each, (y0 - foot) * each), Vector2(b * each, (at_b - foot) * each), Vector2(a * each, (at_a - foot) * each))
			was = now
	_t.basis.x.y = line.y / (hx * 2.0)
	_mat(CONCRETE)
	_box(Vector3(0, line.x + 0.03, -hz + 0.13), Vector3(hx, 0.08, 0.21), _c("b9b6ab") if _style != 2 else col.lightened(0.08))


## As in tools/world/build.gd.
enum { PAD, SWINGS, TOWER, SEESAW, BENCH, TABLE, RIDER, ARCH, NOTHING }

## What children climb on, and where their parents sit.
func _play(hx: float, hz: float, y0: float, y1: float) -> void:
	_mat(PLASTER)
	k.tag.y = 0.0
	var steel := _c("9da3a4")
	var a := _of(PLAY, _pal)
	var b := _of(PLAY, _pal + 1)
	var c := _of(PLAY, _pal + 2)
	match _style:
		PAD:
			_quad(Vector3(-hx, y1, hz), Vector3(hx, y1, hz), Vector3(hx, y1, -hz), Vector3(-hx, y1, -hz), _c("d9c08a"), Vector2(0, hz), Vector2(hx, hz), Vector2(hx, 0), Vector2(0, 0))
			_mat(PLANKS)
			for s: float in [-1.0, 1.0]: # a sill of wood all round
				_box(Vector3(s * hx, (y0 + y1) * 0.5 + 0.06, 0), Vector3(0.12, (y1 - y0) * 0.5 + 0.06, hz + 0.12), _c("a57d63"))
				_box(Vector3(0, (y0 + y1) * 0.5 + 0.06, s * hz), Vector3(hx, (y1 - y0) * 0.5 + 0.06, 0.12), _c("a57d63"))
		SWINGS: # two frames 4.8 m apart: this is the left one
			for s: float in [0.0, 4.8]:
				for q: float in [-1.0, 1.0]:
					_beam(Vector3(s, y0, q * hz), Vector3(s, y1, 0), 0.05, a)
				_beam(Vector3(s, y0 + 1.0, -hz * 0.55), Vector3(s, y0 + 1.0, hz * 0.55), 0.035, a)
			_beam(Vector3(-0.1, y1, 0), Vector3(4.9, y1, 0), 0.055, a)
			if level == 0:
				for m in 3:
					var x := 0.9 + m * 1.5
					var away := [0.0, 0.35, -0.15][m] as float
					for q: float in [-0.22, 0.22]:
						_beam(Vector3(x + q, y1, 0), Vector3(x + q, y0 + 0.55, away), 0.012, steel)
					_box(Vector3(x, y0 + 0.53, away), Vector3(0.25, 0.025, 0.11), _c("2b2f33"))
		TOWER: # a platform with a roof, a slide at the back and rungs in front
			_mat(PLANKS)
			_box(Vector3(0, y1 - 0.06, 0), Vector3(hx, 0.06, hz), _c("a57d63"))
			_mat(PLASTER)
			k.tag.y = 0.0
			for q: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
				_post(Vector3(q.x * (hx - 0.05), y0, q.y * (hz - 0.05)), 0.05, y1 - y0 + 1.7, b)
			var top := y1 + 1.7
			var tip := _t * Vector3(0, top + 0.75, 0)
			var e: Array[Vector3] = [Vector3(-hx - 0.2, top, hz + 0.2), Vector3(hx + 0.2, top, hz + 0.2), Vector3(hx + 0.2, top, -hz - 0.2), Vector3(-hx - 0.2, top, -hz - 0.2)]
			for m in 4:
				k.tri(_t * e[m], _t * e[(m + 1) % 4], tip, a)
				k.tri(_t * e[(m + 1) % 4], _t * e[m], _t * Vector3(0, top + 0.1, 0), a.darkened(0.4))
			for s: float in [-1.0, 1.0]:
				_box(Vector3(s * hx, y1 + 0.42, 0), Vector3(0.025, 0.36, hz - 0.1), c)
			if level == 0:
				for m in 5:
					_beam(Vector3(-0.4, y0 + 0.28 + m * 0.27, -hz - 0.08), Vector3(0.4, y0 + 0.28 + m * 0.27, -hz - 0.08), 0.022, steel)
			# The slide, 2.7 m long.
			var up := Vector3(0, y1, hz)
			var low := Vector3(0, y0 + 0.25, hz + 2.3)
			var end := Vector3(0, y0 + 0.2, hz + 2.75)
			var w := Vector3(0.3, 0, 0)
			var rim := Vector3(0, 0.17, 0)
			for p: Array in [[up, low], [low, end]]:
				_quad(p[1] - w, p[1] + w, p[0] + w, p[0] - w, c)
				_quad(p[0] - w, p[0] + w, p[1] + w, p[1] - w, c.darkened(0.35))
				for s: float in [-1.0, 1.0]:
					_quad(p[0] + w * s, p[1] + w * s, p[1] + w * s + rim, p[0] + w * s + rim, c.lightened(0.08))
					_quad(p[1] + w * s, p[0] + w * s, p[0] + w * s + rim, p[1] + w * s + rim, c.lightened(0.08))
		SEESAW:
			_beam(Vector3(0, y0, -0.25), Vector3(0, y1, 0), 0.05, a)
			_beam(Vector3(0, y0, 0.25), Vector3(0, y1, 0), 0.05, a)
			var lean := 0.24
			_beam(Vector3(-1.6, y1 - lean, 0), Vector3(1.6, y1 + lean, 0), 0.07, c)
			for s: float in [-1.0, 1.0]:
				_box(Vector3(s * 1.45, y1 + lean * s * 0.9 + 0.08, 0), Vector3(0.17, 0.03, 0.14), b)
				_beam(Vector3(s * 1.15, y1 + lean * s * 0.72, 0), Vector3(s * 1.15, y1 + lean * s * 0.72 + 0.34, 0), 0.02, steel)
				_beam(Vector3(s * 1.15, y1 + lean * s * 0.72 + 0.34, -0.17), Vector3(s * 1.15, y1 + lean * s * 0.72 + 0.34, 0.17), 0.02, steel)
		RIDER: # a horse on a spring
			_beam(Vector3(0, y0, 0), Vector3(0, y0 + 0.4, 0), 0.07, steel)
			_box(Vector3(0, y0 + 0.55, 0), Vector3(0.1, 0.13, 0.36), a)
			_box(Vector3(0, y0 + 0.78, -0.33), Vector3(0.07, 0.2, 0.1), a)
			_box(Vector3(0, y0 + 0.92, -0.42), Vector3(0.065, 0.08, 0.15), a)
			_beam(Vector3(-0.2, y0 + 0.82, -0.22), Vector3(0.2, y0 + 0.82, -0.22), 0.018, _c("2b2f33"))
		ARCH: # a ladder that bends over
			var before := Vector3.ZERO
			var n := 9 if level == 0 else 5
			for m in n + 1:
				var t := PI * m / n
				var p := Vector3(-cos(t) * hx, y0 + sin(t) * (y1 - y0), 0)
				if m > 0:
					for s: float in [-1.0, 1.0]:
						_beam(before + Vector3(0, 0, s * hz), p + Vector3(0, 0, s * hz), 0.032, b)
				_beam(p - Vector3(0, 0, hz), p + Vector3(0, 0, hz), 0.022, c)
				before = p
		BENCH:
			_mat(PLANKS)
			_box(Vector3(0, y1 - 0.03, 0), Vector3(hx, 0.03, hz * 0.8), _c("a57d63"))
			_box(Vector3(0, y1 + 0.32, hz * 0.85), Vector3(hx, 0.17, 0.03), _c("a57d63"))
			_mat(PLASTER)
			k.tag.y = 0.0
			for s: float in [-0.75, 0.75]:
				_box(Vector3(s * hx, (y0 + y1) * 0.5 - 0.03, 0), Vector3(0.035, (y1 - y0) * 0.5, hz * 0.7), _c("2b2f33"))
				_box(Vector3(s * hx, y1 + 0.2, hz * 0.95), Vector3(0.03, 0.28, 0.03), _c("2b2f33"))
		TABLE:
			_mat(PLANKS)
			_box(Vector3(0, y1 - 0.03, 0), Vector3(hx, 0.035, hz * 0.85), _c("a57d63"))
			for s: float in [-1.0, 1.0]:
				_slab(Vector3(0, y1 - 0.32, s * 0.78), Vector3(hx, 0.03, 0.14), _c("a57d63"))
				_beam(Vector3(s * hx * 0.7, y0, -0.75), Vector3(s * hx * 0.7, y1 - 0.06, 0.3), 0.045, _c("5b4632"))
				_beam(Vector3(s * hx * 0.7, y0, 0.75), Vector3(s * hx * 0.7, y1 - 0.06, -0.3), 0.045, _c("5b4632"))


## A bar from one place to another, with four sides.
func _beam(a: Vector3, b: Vector3, r: float, col: Color) -> void:
	var d := (b - a).normalized()
	var x := d.cross(Vector3.UP if absf(d.y) < 0.9 else Vector3.RIGHT).normalized() * r
	var y := x.cross(d).normalized() * r
	var c: Array[Vector3] = [x + y, y - x, -x - y, x - y]
	for m in 4:
		_quad(a + c[(m + 1) % 4], a + c[m], b + c[m], b + c[(m + 1) % 4], col)


## Behind the better houses, where the ground is level enough.
func _pool(hx: float, hz: float, side: float) -> void:
	if level == 2 or _chance & 7 > 4:
		return
	var x := -side * hx * 0.25
	var z := hz + 7.2
	var lo := 1e9
	var hi := -1e9
	for c: Vector2 in [Vector2(-4.4, -2.7), Vector2(4.4, -2.7), Vector2(4.4, 2.7), Vector2(-4.4, 2.7), Vector2.ZERO]:
		var p := _t * Vector3(x + c.x, 0, z + c.y)
		var g := isl.ground(p.x, p.z, -1e9)
		if g.y == Island.ROAD or g.y == Island.PAVING or isl.in_something(p.x, p.z, 1.6) or isl.road_room(p.x, p.z) < 1.0:
			return
		lo = minf(lo, g.x)
		hi = maxf(hi, g.x)
	if hi - lo > 0.9:
		return
	var y := hi + 0.08
	_mat(CONCRETE)
	_box(Vector3(x, (lo + y) * 0.5 - 0.2, z), Vector3(4.6, (y - lo) * 0.5 + 0.2, 2.9), _c("b9b6ab"))
	_mat(GLASS)
	_quad(Vector3(x - 3.6, y + 0.03, z + 1.9), Vector3(x + 3.6, y + 0.03, z + 1.9), Vector3(x + 3.6, y + 0.03, z - 1.9), Vector3(x - 3.6, y + 0.03, z - 1.9), _c("2f7f9a").lightened(0.1))
	if level == 0:
		_mat(PLASTER)
		k.tag.y = 0.0
		for m in 2: # places to lie in the sun
			_box(Vector3(x - 2.4 + m * 1.6, y + 0.22, z + 2.45), Vector3(0.32, 0.06, 0.4), _c("f4f1e8"))
			_box(Vector3(x - 2.4 + m * 1.6, y + 0.42, z + 2.8), Vector3(0.32, 0.22, 0.05), _c("f4f1e8"))


# ------------------------------------------------------------ the city

func _on_the_roof(hx: float, hz: float, y: float, n: int, tank: bool) -> void:
	if level == 2:
		return
	_mat(PLASTER)
	k.tag.y = 0.0
	for m in n:
		var h := hash(_chance * 31 + _pal + m * 7)
		var at := Vector3((h % 100 / 50.0 - 1.0) * hx * 0.62, y, ((h >> 7) % 100 / 50.0 - 1.0) * hz * 0.62)
		var s := Vector3(0.8 + (h >> 14 & 3) * 0.35, 0.5 + (h >> 16 & 3) * 0.2, 0.9 + (h >> 18 & 1) * 0.5)
		_box(at + Vector3(0, s.y, 0), s, _c("8b9090") if m % 2 == 0 else _c("b0b4b4"))
		if level == 0:
			_box(at + Vector3(0, s.y * 2.0 + 0.04, 0), Vector3(s.x * 0.7, 0.05, s.z * 0.7), _c("3d4244"))
	if level == 0: # the way up
		_box(Vector3(-hx * 0.35, y + 1.2, hz * 0.45), Vector3(1.5, 1.2, 1.3), _c("b9b6ab"))
		_box(Vector3(-hx * 0.35, y + 1.0, hz * 0.45 - 1.32), Vector3(0.45, 1.0, 0.03), _c("4a5558"))
	if tank:
		var at := _t * Transform3D(Basis.IDENTITY, Vector3(hx * 0.45, y, -hz * 0.35))
		var sides := 10 if level == 0 else 6
		k.column(at, 0.9, 0.9, 1.5, 4, _c("3d4244"), false)
		_mat(PLANKS)
		k.column(at.translated_local(Vector3(0, 1.5, 0)), 1.3, 1.25, 2.1, sides, _c("7a5b41"))
		k.column(at.translated_local(Vector3(0, 3.6, 0)), 1.42, 0.0, 0.75, sides, _c("3d4244"))


func _block(hx: float, hz: float, y0: float, y1: float, floors: int, look: int) -> void:
	var part := look & PART != 0
	var each := 3.4
	var floor_y := y1 - 0.9 - floors * each if not part else y0 + 0.5
	if part:
		floors = int((y1 - floor_y) / each)
	if not part and absf(floor_y - y0 - 0.6) > 4.0: # the foot of a tower has higher floors
		each = 3.8
		floor_y = y1 - 1.0 - floors * each
	var stuff := PLASTER
	var windows := PUNCHED
	var ground_floor := NONE
	var col := _of(STUCCO, _pal)
	var trim := 0.9
	match _style:
		0, 4:
			stuff = BRICK
			col = _of(BRICKS, _pal)
			windows = PUNCHED
			ground_floor = OVER_SHOPS
			trim = 0.9 if _chance & 1 else 0.1
		1:
			windows = BALCONY
			col = _of(STUCCO if _chance & 1 else PASTEL, _pal)
		2:
			stuff = CONCRETE
			windows = RIBBON
			ground_floor = GLASS_OVER_SHOPS
			col = _of(TOWER_COLOURS, _pal)
		3:
			stuff = CONCRETE
			windows = GLASS_OVER_SHOPS
			ground_floor = GLASS_OVER_SHOPS
			col = _of(TOWER_COLOURS, _pal)
		5:
			stuff = CONCRETE
			ground_floor = OVER_SHOPS
			col = _of(TOWER_COLOURS, _pal + 1)
			trim = 0.2
		6:
			stuff = PLASTER if _chance & 1 else BRICK
			col = _of(PASTEL if _chance & 2 else STUCCO, _pal) if _chance & 1 else _of(BRICKS, _pal)
			ground_floor = OVER_SHOPS
		7:
			stuff = CONCRETE
			windows = CAR_PARK
			col = _c("cfc9b8") if _chance & 1 else _c("b9b6ab")
	col.a = trim
	if part:
		ground_floor = NONE
	if ground_floor != NONE and floors > 0:
		# The street's floor has shops, the back only a wall.
		_mat(CONCRETE)
		_ring(-hx, -hz, hx, hz, y0, floor_y, floor_y, _c("9a9890"))
		_mat(stuff, ground_floor)
		_ring(-hx, -hz, hx, hz, floor_y, floor_y + 3.4, floor_y, col, 5.4)
		if each > 3.4:
			_mat(stuff)
			_ring(-hx, -hz, hx, hz, floor_y + 3.4, floor_y + each, floor_y, col)
		if floors > 1:
			_mat(stuff, windows)
			_ring(-hx, -hz, hx, hz, floor_y + each, floor_y + floors * each, floor_y + each - (3.4 if windows != PUNCHED else 0.0), col, CELL_WIDE[windows])
		_mat(stuff)
		_ring(-hx, -hz, hx, hz, floor_y + floors * each, y1, floor_y, col)
	else:
		_storeys(hx, hz, y0, y1, floor_y, each, stuff, windows, col)
	_parapet(hx, hz, y1 + 0.01, 0.55 if _style != 7 else 1.0, col, _c("3d4244") if _chance & 4 else _c("9b9a94"))
	if level == 2:
		return
	if _style != 7:
		_on_the_roof(hx, hz, y1, 1 + (_chance & 3), _style in [0, 4] and _chance & 12 == 0 and floors > 3)
	if level > 0 or part:
		return
	_mat(PLASTER)
	k.tag.y = 0.0
	var light := col.lightened(0.22)
	light.a = 1.0
	match _style:
		0, 4, 5, 6: # a cornice, a band above the shops, awnings, a ladder for fires
			_box(Vector3(0, y1 + 0.3, -hz - 0.16), Vector3(hx + 0.12, 0.2, 0.2), light)
			_box(Vector3(0, floor_y + 3.55, -hz - 0.08), Vector3(hx, 0.12, 0.1), light)
			for m in maxi(roundi(hx * 2.0 / 5.4), 1):
				var h := hash(_chance * 7 + m + _pal * 77)
				if h % 5 < 3:
					var w := hx * 2.0 / maxi(roundi(hx * 2.0 / 5.4), 1)
					var x := -hx + (m + 0.5) * w
					var c := _of(SIGNS, h >> 4).darkened(0.15)
					var hw := w * 0.42
					var a := Vector3(x + hw, floor_y + 2.45, -hz - 1.15)
					var b := Vector3(x - hw, floor_y + 2.45, -hz - 1.15)
					var up := Vector3(0, 0.55, 1.13)
					_quad(a, b, b + up, a + up, c)
					_quad(b, a, a + up, b + up, c.darkened(0.45))
					_quad(a - Vector3(0, 0.22, 0), b - Vector3(0, 0.22, 0), b, a, c.lightened(0.25))
					_quad(b - Vector3(0, 0.22, 0), a - Vector3(0, 0.22, 0), a, b, c.darkened(0.3))
			if _style != 6 and floors > 2 and hx > 4.5 and _chance & 32:
				_fire_ladder(hx * (0.45 if _chance & 64 else -0.45), hz, floor_y, floors, each)
		1: # balconies
			var n := maxi(roundi(hx * 2.0 / 4.2), 1)
			for f in range(1, floors):
				for m in n:
					var x := -hx + (m + 0.5) * hx * 2.0 / n
					var y := floor_y + f * each
					for s: float in [-1.0, 1.0]:
						var z := s * (hz + 0.55)
						_box(Vector3(x, y - 0.06, z), Vector3(1.55, 0.09, 0.56), light)
						if s < 0.0:
							_fence(Vector3(x + 1.5, y, z - 0.52), Vector3(x - 1.5, y, z - 0.52), 0.95, _c("1c2022"), _chance & 8 != 0)
						else:
							_fence(Vector3(x - 1.5, y, z + 0.52), Vector3(x + 1.5, y, z + 0.52), 0.95, _c("1c2022"), _chance & 8 != 0)
			_door(0.0, -hz, floor_y, _c("2a2d2f"), 0.95, 2.35, true)
			_stoop(0.0, -hz, floor_y, 0.95)
			_box(Vector3(0, floor_y + 2.75, -hz - 0.8), Vector3(1.6, 0.1, 0.8), light)
		2, 3:
			_box(Vector3(0, floor_y + 3.6, -hz - 0.7), Vector3(hx * 0.4, 0.12, 0.7), _c("2a2d2f"))
			for m in maxi(int(hx / 2.0), 2) + 1: # piers from top to bottom
				var x := -hx + m * hx * 2.0 / maxi(int(hx / 2.0), 2)
				for s: float in [-1.0, 1.0]:
					_box(Vector3(x, (floor_y + each + y1) * 0.5, s * (hz + 0.06)), Vector3(0.14, (y1 - floor_y - each) * 0.5, 0.1), light, false)
		7:
			for f in floors:
				_box(Vector3(0, floor_y + f * each + 0.55, -hz - 0.05), Vector3(hx + 0.05, 0.55, 0.08), light)
				_box(Vector3(0, floor_y + f * each + 0.55, hz + 0.05), Vector3(hx + 0.05, 0.55, 0.08), light)
			_box(Vector3(0, floor_y + 3.0, -hz - 0.1), Vector3(3.2, 0.4, 0.1), _c("1f6d74"))


func _fire_ladder(x: float, hz: float, floor_y: float, floors: int, each: float) -> void:
	var iron := _c("2a2d2f")
	for f in range(1, floors):
		var y := floor_y + f * each + 0.1
		_box(Vector3(x, y, -hz - 0.55), Vector3(1.6, 0.05, 0.55), iron)
		_fence(Vector3(x + 1.58, y, -hz - 1.08), Vector3(x - 1.58, y, -hz - 1.08), 0.9, iron)
		if f < floors - 1:
			var s := 1.0 if f % 2 == 0 else -1.0
			var a := Vector3(x + s * 1.1, y, -hz - 0.5)
			var b := Vector3(x - s * 1.1, y + each, -hz - 0.5)
			for z: float in [-0.28, 0.28]:
				var p := a + Vector3(0, 0, z)
				var q := b + Vector3(0, 0, z)
				var t := Vector3(0, 0.12, 0)
				_quad(p, q, q + t, p + t, iron)
				_quad(q, p, p + t, q + t, iron)
			for m in 9:
				_box(a.lerp(b, (m + 0.5) / 9.0), Vector3(0.12, 0.02, 0.28), iron)


func _tower(hx: float, hz: float, y0: float, y1: float, look: int) -> void:
	var part := look & PART != 0
	var top := look & FLIP != 0
	var stuff := CONCRETE
	var windows := PUNCHED
	var each := 3.4
	var col := _of(TOWER_COLOURS, _pal)
	var fin := Color(0, 0, 0, 0)
	match _style:
		1:
			stuff = STONE if _chance & 2 else BRICK
			col = _of(TOWER_COLOURS, _pal + 3) if stuff == STONE else _of(BRICKS, _pal)
			fin = col.lightened(0.18)
		2:
			windows = CURTAIN
			each = 3.6
			stuff = PLASTER
			col = _of(GLASSES, _pal)
		3:
			windows = RIBBON
			each = 3.6
		4:
			windows = CURTAIN
			each = 3.6
			stuff = PLASTER
			col = _of(GLASSES, _pal + 2)
			fin = _c("b0b4b4")
		5:
			windows = SLIT
			each = 3.6
			col = _of(TOWER_COLOURS, _pal + 1)
			fin = col.lightened(0.1)
	col.a = 0.15 if _style != 1 else 0.8
	var floor_y := y0 + (0.9 if not part else 0.4)
	var under := floor_y + floorf((y1 - floor_y - 0.6) / each) * each
	if not part and _chance & 8 == 0 and y1 - floor_y > 12.0: # a hall behind glass
		_mat(CONCRETE)
		_ring(-hx, -hz, hx, hz, y0, floor_y, floor_y, _c("9a9890"))
		_mat(stuff, SHOP)
		_ring(-hx, -hz, hx, hz, floor_y, floor_y + 4.4, floor_y, col, 4.0)
		var rest := floor_y + 4.4
		under = rest + floorf((y1 - rest - 0.6) / each) * each
		_mat(stuff, windows)
		_ring(-hx, -hz, hx, hz, rest, under, rest, col, CELL_WIDE[windows])
	else:
		_mat(CONCRETE)
		if not part:
			_ring(-hx, -hz, hx, hz, y0, floor_y, floor_y, _c("9a9890"))
		_mat(stuff, windows)
		_ring(-hx, -hz, hx, hz, floor_y if not part else y0, under, floor_y, col, CELL_WIDE[windows])
	_mat(stuff)
	_ring(-hx, -hz, hx, hz, under, y1, floor_y, col.darkened(0.1))
	_parapet(hx, hz, y1, 0.9, col.darkened(0.1), _c("8b9090") if _chance & 1 else _c("3d4244"))
	if level < 2 and fin.a > 0.0: # piers all the way up
		_mat(PLASTER)
		k.tag.y = 0.0
		var each_fin := 4.8 if _style == 4 else (CELL_WIDE[windows] * 2.0 if level == 0 else CELL_WIDE[windows] * 4.0)
		var from := floor_y + (4.4 if not part else -0.5)
		for d in 2:
			var a := hx if d == 0 else hz
			var b := hz if d == 0 else hx
			var n := maxi(roundi(a * 2.0 / each_fin), 2)
			for m in n + 1:
				var p := -a + m * a * 2.0 / n
				for s: float in [-1.0, 1.0]:
					var at := Vector3(p, (from + y1) * 0.5 + 0.4, s * (b + 0.12))
					var half := Vector3(0.2, (y1 - from) * 0.5 + 0.4, 0.2)
					if d == 1:
						at = Vector3(at.z, at.y, at.x)
						half = Vector3(half.z, half.y, half.x)
					_box(at, half, fin, level == 0)
	if not top:
		return
	_on_the_roof(hx, hz, y1, 3, false)
	var tall := y1 - isl.land_y(_t.origin.x, _t.origin.z)
	_mat(PLASTER)
	k.tag.y = 0.0
	if _style == 1 and level < 2: # it ends in a small pyramid
		_box(Vector3(0, y1 + 1.6, 0), Vector3(hx * 0.62, 1.6, hz * 0.62), col)
		_mat(ROOFING)
		k.column(_t * Transform3D(Basis(Vector3.UP, PI * 0.25), Vector3(0, y1 + 3.2, 0)), minf(hx, hz) * 0.8, 0.0, 6.0, 4, _c("5f6a6c") if _chance & 4 else _c("2f7f86"))
	elif _style == 4 and level < 2:
		_box(Vector3(0, y1 + 1.4, 0), Vector3(hx * 0.8, 1.4, hz * 0.8), _c("54616a"))
	if tall > 75.0:
		var high := 12.0 + (_chance & 31) * 0.5
		var base := y1 + (9.0 if _style == 1 else 0.0)
		_mat(PLASTER)
		k.tag.y = 0.0
		k.column(_t * Transform3D(Basis.IDENTITY, Vector3(0, base, 0)), 0.32, 0.07, high, 5 if level < 2 else 3, _c("8b9090"))
		_mat(GLOW)
		_box(Vector3(0, base + high + 0.2, 0), Vector3(0.3, 0.3, 0.3) * (1.0 if level < 2 else 2.0), _c("ff5a36"))


# ------------------------------------------------------------ shops

## `hollow` leaves out the walls, for a building one can go into.
func _shop(hx: float, hz: float, y0: float, y1: float, floors: int, hollow := false) -> void:
	var front := _t * Vector3(0, 0, -hz - 0.3)
	var floor_y := maxf(isl.ground(front.x, front.z, y1).x, y0 + 0.3) + 0.06
	var sign_col := _of(SIGNS, _pal)
	var col := _of(STUCCO, _pal >> 1)
	col.a = 0.2
	var stuff := PLASTER
	if _in_town:
		_town_front(hx, hz, y0, y1, floor_y, hollow)
		return
	match _style:
		0: # a row of shops under one long roof
			_shop_front(hx, hz, y0, y1, floor_y, col, stuff)
			_parapet(hx, hz, y1, 0.7, col, _c("9b9a94"))
			if level < 2:
				_mat(TILES if _chance & 1 else PLASTER)
				var c := _of(CLAY, _chance) if _chance & 1 else sign_col.darkened(0.2)
				_box(Vector3(0, y1 + 0.2, -hz - 1.0), Vector3(hx, 0.75, 0.1), c)
				_mat(PLASTER)
				k.tag.y = 0.0
				_slab(Vector3(0, floor_y + 3.4, -hz - 1.0), Vector3(hx, 0.1, 1.05), _c("e8e4d8"))
				if level == 0:
					for m in int(hx / 2.6) + 1:
						_post(Vector3(-hx + 0.2 + m * (hx * 2.0 - 0.4) / int(hx / 2.6), floor_y - 0.2, -hz - 1.9), 0.13, 3.6, _c("e8e4d8"))
				_on_the_roof(hx, hz, y1, 4, false)
		1: # a diner: chrome, a rounded top and a ribbon of colour
			if not hollow:
				_mat(PLASTER, SHOP)
				_ring(-hx, -hz, hx, hz, floor_y, y1, floor_y, _c("cfc9b8"), 4.0)
				_mat(CONCRETE)
				_ring(-hx, -hz, hx, hz, y0, floor_y, floor_y, _c("9a9890"))
			_mat(PLASTER)
			k.tag.y = 0.0
			_slab(Vector3(0, y1 + 0.1, 0), Vector3(hx + 0.6, 0.18, hz + 0.6), sign_col)
			if level < 2:
				_slab(Vector3(0, y1 + 0.42, 0), Vector3(hx + 0.2, 0.16, hz + 0.2), _c("ffffff"))
				_mat(GLOW)
				_box(Vector3(0, y1 + 1.3, -hz * 0.6), Vector3(hx * 0.5, 0.55, 0.12), sign_col.lightened(0.2))
		2: # as large as a field, with one great door
			_mat(CONCRETE)
			_ring(-hx, -hz, hx, hz, y0, y1, floor_y, col)
			_parapet(hx, hz, y1, 0.8, col, _c("cfc9b8"))
			if level < 2:
				_mat(PLASTER)
				k.tag.y = 0.0
				_box(Vector3(0, floor_y + 4.9, -hz - 0.5), Vector3(8.0, 5.0, 0.6), sign_col)
				_mat(PLASTER, SHOP)
				_wall(Vector2(6.0, -hz - 1.13), Vector2(-6.0, -hz - 1.13), floor_y, floor_y + 4.4, floor_y, _c("e8e4d8"), 4.0)
				_mat(GLOW)
				_box(Vector3(0, floor_y + 7.6, -hz - 1.15), Vector3(5.2, 0.85, 0.08), _c("ffffff"))
				_mat(PLASTER)
				k.tag.y = 0.0
				for m in int(hx / 5.0): # a band of colour along the front
					var x := 10.0 + m * 5.0
					if x < hx - 1.0:
						for s: float in [-1.0, 1.0]:
							_box(Vector3(s * x, floor_y + 3.0, -hz - 0.03), Vector3(1.6, 3.0, 0.05), sign_col.darkened(0.25))
				_on_the_roof(hx, hz, y1, 7, false)
		3: # something quick to eat
			if not hollow:
				_shop_front(hx, hz, y0, y1, floor_y, col, BRICK if _chance & 1 else PLASTER)
			_roof(Vector3(0, y1, 0), hx, hz, hz * 0.55, 0.7, sign_col.darkened(0.15), ROOFING, col, PLASTER, true)
			if level < 2:
				_mat(GLOW)
				_box(Vector3(0, y1 + 0.75, -hz - 0.35), Vector3(hx * 0.45, 0.5, 0.1), _c("ffe2a0"))
		4: # what goes with the petrol
			if not hollow:
				_shop_front(hx, hz, y0, y1, floor_y, _c("e8e4d8"), PLASTER)
			_parapet(hx, hz, y1, 0.75, sign_col, _c("9b9a94"))
			if level < 2:
				_mat(PLASTER)
				k.tag.y = 0.0
				_box(Vector3(0, y1 + 0.35, -hz - 0.1), Vector3(hx + 0.05, 0.4, 0.12), sign_col)
				_mat(GLOW)
				_box(Vector3(0, y1 + 0.35, -hz - 0.24), Vector3(hx * 0.3, 0.24, 0.04), _c("ffffff"))
		Rooms.GUNS: # a gun store: blocks of concrete, dark above, and a rifle on a red board
			if not hollow:
				_shop_front(hx, hz, y0, y1, floor_y, _c("a9a79d"), BRICK)
			_parapet(hx, hz, y1, 0.8, _c("2c3436"), _c("9b9a94"))
			if level < 2:
				_mat(PLASTER)
				k.tag.y = 0.0
				_box(Vector3(0, y1 + 0.5, -hz - 0.1), Vector3(hx * 0.62, 0.8, 0.12), _c("b33a2c"))
				_mat(GLOW)
				_long_gun(Vector3(0, y1 + 0.5, -hz - 0.24), 2.6, 0.03, _c("ffffff"))
		Rooms.CLOTHES, Rooms.HAIR:
			if not hollow:
				_shop_front(hx, hz, y0, y1, floor_y, _of(PASTEL, _pal >> 1) if _style == Rooms.CLOTHES else _c("e8e4d8"), PLASTER)
			_parapet(hx, hz, y1, 0.8, sign_col, _c("9b9a94"))
			if level < 2:
				_mat(PLASTER)
				k.tag.y = 0.0
				_box(Vector3(0, y1 + 0.45, -hz - 0.1), Vector3(hx * 0.62, 0.75, 0.12), sign_col.darkened(0.45))
				_mat(GLOW)
				_emblem(Vector3(0, y1 + 0.45, -hz - 0.24), 0.6)
		5: # a motel: a gallery with a row of doors on both floors
			var each := 2.9
			_storeys(hx, hz, y0, y1, floor_y, each, PLASTER, SASH, _of(PASTEL, _pal), true)
			_slab(Vector3(0, y1 + 0.1, -0.7), Vector3(hx + 0.4, 0.14, hz + 1.1), _c("e8e4d8"))
			if level < 2:
				_mat(CONCRETE)
				if floors > 1:
					_slab(Vector3(0, floor_y + each - 0.08, -hz - 0.75), Vector3(hx, 0.09, 0.75), _c("b9b6ab"))
				var n := maxi(roundi(hx * 2.0 / 3.1), 1)
				_mat(PLASTER)
				k.tag.y = 0.0
				for m in n + 1:
					var x := -hx + m * hx * 2.0 / n
					_post(Vector3(clampf(x, -hx + 0.1, hx - 0.1), floor_y - 0.2, -hz - 1.4), 0.06, y1 - floor_y + 0.2, _c("f4f1e8"))
					if m < n and level == 0:
						for f in mini(floors, 2):
							_box(Vector3(x + 0.55, floor_y + f * each + 1.03, -hz - 0.03), Vector3(0.45, 1.03, 0.05), sign_col)
				if floors > 1:
					_fence(Vector3(hx, floor_y + each, -hz - 1.45), Vector3(-hx, floor_y + each, -hz - 1.45), 0.95, _c("f4f1e8"))
		_: # a booth on the pier
			_mat(BOARDS)
			var c := _of(PASTEL, _pal)
			_ring(-hx, -hz, hx, hz, y0, y1, floor_y, c)
			_roof(Vector3(0, y1, 0), hx, hz, hz * 0.5, 0.4, sign_col, RIBBED, c, BOARDS, true)
			if level < 2:
				_mat(PLASTER)
				k.tag.y = 0.0
				_box(Vector3(0, floor_y + 1.7, -hz - 0.03), Vector3(hx * 0.7, 0.7, 0.04), _c("2a2d2f"))
				_box(Vector3(0, floor_y + 0.95, -hz - 0.2), Vector3(hx * 0.75, 0.06, 0.25), _c("e8e4d8"))
				var n := int(hx * 1.4 / 0.4)
				for m in n: # a striped awning
					var x := -hx * 0.7 + (m + 0.5) * hx * 1.4 / n
					var w := hx * 0.7 / n
					_quad(Vector3(x + w, floor_y + 2.4, -hz - 0.9), Vector3(x - w, floor_y + 2.4, -hz - 0.9), Vector3(x - w, floor_y + 2.75, -hz), Vector3(x + w, floor_y + 2.75, -hz), sign_col if m % 2 == 0 else _c("ffffff"))
				_mat(GLOW)
				_box(Vector3(0, y1 + 0.35, -hz - 0.42), Vector3(hx * 0.6, 0.26, 0.05), _c("ffe2a0"))


# ------------------------------------------------------------ buildings one can go into

func room(r: int) -> void:
	var o := isl.room_ob[r]
	var hx := isl.ob_hx[o]
	var hz := isl.ob_hz[o]
	var y := isl.room_y[r]
	var top := isl.room_top[r]
	_begin(o)
	_in_town = Rooms.in_town(isl.ob_look[o])
	if _style == Rooms.MODS: # what lies before it is a CarPark
		_mod_shop(r, hx, hz, y, top)
		return
	if level < 2:
		_apron(hx, hz, y)
	if _style == Rooms.POLICE or _style == Rooms.GARAGE:
		_hall(r, hx, hz, y, top)
		return
	if level > 0:
		_shop(hx, hz, isl.room_low[r] - (4.0 if level == 2 else 0.0), top, 1)
		return
	_shop(hx, hz, isl.room_low[r], top, 1, true)
	var stuff := BRICK if _style == Rooms.GUNS or _style == Rooms.BURGERS and _chance & 1 else PLASTER
	var out := _c("cfc9b8")
	match _style:
		Rooms.GUNS:
			out = _c("a9a79d")
		Rooms.BURGERS:
			out = _of(STUCCO, _pal >> 1)
		Rooms.PETROL, Rooms.HAIR:
			out = _c("e8e4d8")
		Rooms.CLOTHES:
			out = _of(PASTEL, _pal >> 1)
	var paint := [_c("f4f1e8"), _of(PASTEL, _pal), _c("e8e4d8"), _of(PASTEL, _pal + 3)][_chance % 4] as Color
	var sign_col := _of(SIGNS, _pal)
	_mat(CONCRETE)
	_ring(-hx, -hz, hx, hz, isl.room_low[r], y, y, _c("9a9890"))
	_mat(stuff)
	_ring(-hx, -hz, hx, hz, y + Rooms.HIGH, top, y, out)
	_mat(CONCRETE, INDOORS)
	_flat(hx, hz, y, _c("cfc9b8"))
	_mat(PLASTER, INDOORS)
	var up := y + Rooms.HIGH
	_quad(Vector3(-hx, up, -hz), Vector3(hx, up, -hz), Vector3(hx, up, hz), Vector3(-hx, up, hz), _c("e8e4d8"))
	_mat(GLOW)
	var n := maxi(int(hx / 2.2), 2)
	for m in n: # lamps in the ceiling
		var x := -hx + (m + 0.5) * hx * 2.0 / n
		for z: float in [-hz * 0.42, hz * 0.42]:
			_quad(Vector3(x - 0.6, up - 0.02, z - 0.15), Vector3(x + 0.6, up - 0.02, z - 0.15), Vector3(x + 0.6, up - 0.02, z + 0.15), Vector3(x - 0.6, up - 0.02, z + 0.15), _c("ffffff"))
	var plan := isl.room_plan(r)
	for p in plan.parts:
		var at := p.at + Vector3(0, y, 0)
		match p.what:
			Rooms.WALL, Rooms.LINTEL:
				var frame := p.half.y <= 0.05 or minf(p.half.x, p.half.z) <= 0.06
				_two_faced(at, p.half, hx, hz, PLASTER if frame else stuff, _c("3d4244") if frame else out, paint, y)
			Rooms.COUNTER:
				_mat(PLANKS, INDOORS)
				_box(at, p.half, _c("8d7358"), false)
				_mat(PLASTER, INDOORS)
				_slab(at + Vector3(0, p.half.y, 0), Vector3(p.half.x + 0.04, 0.03, p.half.z + 0.04), _c("3d4244"))
				_till(Vector3(plan.till.x, y + 1.08, plan.till.y), at, p.half)
			Rooms.RACK:
				_mat(PLANKS, INDOORS)
				_box(at, p.half, _c("a57d63"))
				_mat(PLASTER, INDOORS)
				var many := int(p.half.x * 2.0 / 1.5)
				for m in many:
					for row in 3:
						if (_chance + m * 5 + row * 3) % 7 != 0: # one of them is sold
							_long_gun(at + Vector3((m + 0.5) * p.half.x * 2.0 / many - p.half.x, (row - 1) * 0.52, -p.half.z - 0.03), 0.64, 0.03, _c("2a2d2f"), _c("5b4632") if (m + row) % 2 == 0 else _c("2b2f33"))
			Rooms.SHELF:
				_mat(PLASTER, GOODS)
				_box(at, p.half, _c("cfc9b8"))
			Rooms.COOLER:
				_mat(PLASTER, GOODS)
				_box(at, p.half, _c("ffffff"))
				_mat(PLASTER, INDOORS)
				_box(at + Vector3(0, p.half.y - 0.14, -p.half.z - 0.02), Vector3(p.half.x, 0.14, 0.03), sign_col)
				for m in int(p.half.x / 0.45) + 1:
					_box(Vector3(at.x - p.half.x + m * p.half.x * 2.0 / int(p.half.x / 0.45), at.y, at.z - p.half.z - 0.015), Vector3(0.03, p.half.y, 0.025), _c("2c3436"))
			Rooms.TABLE:
				_mat(PLASTER, INDOORS)
				_slab(at + Vector3(0, p.half.y - 0.03, 0), Vector3(p.half.x, 0.03, p.half.z), _c("e8e4d8"))
				_post(Vector3(at.x, y, at.z), 0.05, p.half.y * 2.0, _c("5f6a6c"))
			Rooms.BENCH:
				_mat(PLASTER, INDOORS)
				_box(at, p.half, sign_col.darkened(0.15))
			Rooms.STOOL:
				_mat(PLASTER, INDOORS)
				_post(Vector3(at.x, y, at.z), 0.04, p.half.y * 2.0, _c("9da3a4"))
				_slab(at + Vector3(0, p.half.y - 0.05, 0), Vector3(p.half.x, 0.05, p.half.z), sign_col)
			Rooms.KITCHEN:
				_mat(RIBBED, INDOORS)
				_box(at, p.half, _c("b0b4b4"))
				_mat(PLASTER, INDOORS)
				_box(at + Vector3(0, 1.5, 0.05), Vector3(p.half.x * 0.6, 0.25, 0.3), _c("9da3a4"))
				_mat(GLOW) # what there is to eat
				for m in 3:
					_box(Vector3(at.x + (m - 1) * p.half.x * 0.62, y + 2.55, at.z - 0.15), Vector3(p.half.x * 0.27, 0.27, 0.03), [_c("ffe2a0"), sign_col.lightened(0.3), _c("ffffff")][m])
			Rooms.BIN:
				_mat(PLASTER, INDOORS)
				_box(at, p.half, _c("4a5558"))
			Rooms.HANGERS:
				_hangers(at, p.half, y)
			Rooms.MIRROR:
				_mat(PLASTER, INDOORS)
				_box(at, p.half, _c("8d7358") if _style == Rooms.CLOTHES else _c("9da3a4"))
				_mat(GLOW)
				_quad(at + Vector3(p.half.x - 0.05, -p.half.y + 0.05, -p.half.z - 0.01), at + Vector3(-p.half.x + 0.05, -p.half.y + 0.05, -p.half.z - 0.01), at + Vector3(-p.half.x + 0.05, p.half.y - 0.05, -p.half.z - 0.01), at + Vector3(p.half.x - 0.05, p.half.y - 0.05, -p.half.z - 0.01), _c("b9cdd2"))
			Rooms.CHAIR:
				_barber_chair(Vector3(at.x, y, at.z), sign_col)
			Rooms.DUMMY:
				_dummy(Vector3(at.x, y, at.z), hash([r, at.x]))
	if _style == Rooms.HAIR: # what every barber has beside the door
		var pole := Vector3(plan.door + (Rooms.DOOR + 0.42) * (1.0 if _chance & 1 else -1.0), y + 1.55, -hz - 0.2)
		_mat(PLASTER)
		k.tag.y = 0.0
		for s: float in [-1.0, 1.0]:
			_box(pole + Vector3(0, s * 0.56, 0), Vector3(0.12, 0.06, 0.12), _c("9da3a4"))
		_mat(GLOW)
		for m in 8:
			k.column(_t * Transform3D(Basis.IDENTITY, pole + Vector3(0, -0.5 + m * 0.125, 0)), 0.09, 0.09, 0.125, 8, [_c("c43a2e"), _c("ffffff"), _c("2f5fb0"), _c("ffffff")][m % 4], false)
	# A lit word over the door, and a mat in front of it.
	_mat(GLOW)
	_box(Vector3(plan.door, y + Rooms.HEAD + 0.2, -hz - 0.02), Vector3(0.62, 0.12, 0.03), _c("ff5a36"))
	_mat(PLASTER)
	k.tag.y = 0.0
	_box(Vector3(plan.door, y + 0.01, -hz + 0.8), Vector3(0.75, 0.012, 0.5), _c("2c3436"))


## A police station with its yard, or a garage. Part of either has a roof and can be gone into.
func _hall(r: int, hx: float, hz: float, y: float, top: float) -> void:
	var plan := isl.room_plan(r)
	var police := _style == Rooms.POLICE
	var low := isl.room_low[r] - (4.0 if level == 2 else 0.0)
	var out := _c("c9c4b6") if police else _c("cfc9b8")
	var band := _c("2f5fb0") if police else _of(SIGNS, _pal)
	var under := plan.inside if police else Rect2(-hx, -hz, hx * 2.0, hz * 2.0)
	var wide := under.size.x * 0.5
	var whole := _t
	_mat(CONCRETE)
	_ring(-hx, -hz, hx, hz, low, y, y, _c("9a9890"))
	if police:
		_flat(hx, hz, y, _c("9a9890"))
	# From here on x is measured from the middle of what has a roof.
	var off := Vector3(under.get_center().x, 0, 0)
	_t = whole.translated_local(off)
	_parapet(wide, hz, top, 0.8, out.darkened(0.12), _c("9b9a94"))
	if level > 0:
		_mat(PLASTER)
		_ring(-wide, -hz, wide, hz, y, top, y, out)
		_mat(PLASTER, SHOP)
		var a := plan.inside.position.x - off.x
		_wall(Vector2(a + plan.inside.size.x, -hz - 0.02), Vector2(a, -hz - 0.02), y, y + Rooms.HIGH, y, out, 4.0)
	_mat(PLASTER)
	k.tag.y = 0.0
	if level < 2:
		_box(Vector3(0, top - 0.3, -hz - 0.05), Vector3(wide + 0.03, 0.42, 0.08), band)
		FieldKit._words(self, "POLICE" if police else "GARAGE", Vector3(0.0 if police else plan.ring.x, top - 0.53, -hz - 0.14), 0.46, _c("ffffff"))
	for p in plan.parts:
		var at := p.at + Vector3(0, y, 0) - off
		match p.what:
			Rooms.YARD:
				_mat(CONCRETE)
				_box(at, p.half, _c("a9a79d"))
				if level == 0:
					_slab(at + Vector3(0, p.half.y, 0), Vector3(p.half.x + 0.03, 0.05, p.half.z + 0.03), _c("8b9090"))
			Rooms.SOLID:
				for s: float in [-1.0, 1.0]:
					_garage_door(at.x + s * p.half.x * 0.49, -hz, y, p.half.x * 0.42, 2.75, _c("e8e4d8") if _chance & 2 else _c("8b9090"))
	if level > 0:
		for q in plan.panes:
			if q.kind == Rooms.GATE: # nearer by it is a thing of its own, see RoomGlass
				_mat(PLASTER)
				k.tag.y = 0.0
				_box(q.at + Vector3(0, y, 0) - off, Vector3(q.wide, q.high, 0.04), _c("7f8b8f"))
		return
	_inside_hall(plan, y, off, wide, hz, top, out, band)
	if police: # lines for the cars they have taken away
		_mat(PLASTER)
		k.tag.y = 0.0
		var x := (plan.bays[0].x + plan.bays[1].x) * 0.5 - off.x
		for s: float in [-1.0, 0.0, 1.0]:
			var m := x + s * absf(plan.bays[1].x - plan.bays[0].x)
			_quad(Vector3(m - 0.05, y + 0.015, 5.4), Vector3(m + 0.05, y + 0.015, 5.4), Vector3(m + 0.05, y + 0.015, -1.6), Vector3(m - 0.05, y + 0.015, -1.6), _c("f4f1e8"))
		_mat(GLOW) # a blue lamp on either side of the door
		for s: float in [-1.0, 1.0]:
			_box(Vector3(plan.door - off.x + s * (Rooms.DOOR + 0.3), y + 2.2, -hz - 0.14), Vector3(0.1, 0.2, 0.1), _c("2f78c4"))
	_mat(PLASTER)
	k.tag.y = 0.0
	_box(Vector3(plan.door - off.x, y + 0.01, -hz + 0.8), Vector3(0.75, 0.012, 0.5), _c("2c3436"))
	_t = whole


## A dark hall with bright stripes and a huge can of paint on its roof. One drives in through the
## wide opening, which is never shut.
func _mod_shop(r: int, hx: float, hz: float, y: float, top: float) -> void:
	var plan := isl.room_plan(r)
	var side := signf(plan.bay.x)
	var out := _c("3d4244")
	var col := _of(SPRAYS, _pal % 8)
	var up := y + Rooms.TALL
	_mat(CONCRETE)
	_ring(-hx, -hz, hx, hz, isl.room_low[r] - (4.0 if level == 2 else 0.0), y, y, _c("9a9890"))
	_parapet(hx, hz, top, 0.7, out, _c("9b9a94"))
	if level > 0:
		_mat(PLASTER)
		_ring(-hx, -hz, hx, hz, y, top, y, out)
	else:
		_mat(PLASTER)
		_ring(-hx, -hz, hx, hz, up, top, y, out)
	_mat(PLASTER)
	k.tag.y = 0.0
	_box(Vector3(0, up + 0.85, -hz - 0.05), Vector3(hx + 0.03, 0.62, 0.08), col)
	# The can, with a shoulder, a rim and a cap.
	var can := Vector3(-side * (hx - 1.7), top + (0.7 if level == 2 else 0.0), -hz + 1.8)
	var n := 16 if level == 0 else 8
	k.column(_t * Transform3D(Basis.IDENTITY, can), 0.85, 0.85, 2.5, n, col, false)
	k.column(_t * Transform3D(Basis.IDENTITY, can + Vector3(0, 0.55, 0)), 0.87, 0.87, 0.9, n, _c("f4f1e8"), false)
	k.column(_t * Transform3D(Basis.IDENTITY, can + Vector3(0, 2.5, 0)), 0.85, 0.5, 0.35, n, _c("9da3a4"), false)
	k.column(_t * Transform3D(Basis.IDENTITY, can + Vector3(0, 2.85, 0)), 0.42, 0.36, 0.6, n, _c("2c3436"))
	if level == 2:
		return
	FieldKit._words(self, "MOD SHOP", Vector3(0, up + 0.44, -hz - 0.14), 0.82, _c("ffffff"))
	_mat(PLASTER)
	k.tag.y = 0.0
	for m in 3: # the stripes, up both sides and the back
		var c := [col, _c("f4f1e8"), _of(SPRAYS, _pal % 8 + 3)][m] as Color
		for s: float in [-1.0, 1.0]:
			var z := -hz + 2.2 + m * 0.95
			var a := Vector3(s * (hx + 0.02), y + 0.1, z)
			var b := Vector3(s * (hx + 0.02), top - 0.1, z + 3.4)
			var w := Vector3(0, 0, 0.32)
			if s > 0.0:
				_quad(a + w, a - w, b - w, b + w, c)
			else:
				_quad(a - w, a + w, b + w, b - w, c)
		var x := -hx + 3.0 + m * 0.95
		_quad(Vector3(x - 0.32, y + 0.1, hz + 0.02), Vector3(x + 0.32, y + 0.1, hz + 0.02), Vector3(x + 3.72, top - 0.1, hz + 0.02), Vector3(x + 3.08, top - 0.1, hz + 0.02), c)
	if level > 0:
		_quad(Vector3(plan.bay.x + Rooms.BAY, y, -hz - 0.02), Vector3(plan.bay.x - Rooms.BAY, y, -hz - 0.02), Vector3(plan.bay.x - Rooms.BAY, y + Rooms.BAY_HIGH, -hz - 0.02), Vector3(plan.bay.x + Rooms.BAY, y + Rooms.BAY_HIGH, -hz - 0.02), _c("1c2022"))
		_mat(PLASTER, SHOP)
		var a := -hx if side > 0.0 else plan.bay.x + Rooms.BAY + 0.4
		var b := plan.bay.x - Rooms.BAY - 0.4 if side > 0.0 else hx
		_wall(Vector2(b, -hz - 0.02), Vector2(a, -hz - 0.02), y, y + Rooms.HIGH, y, out, 4.0)
		return
	_in_the_mod_shop(plan, hx, hz, y, out, col)


func _in_the_mod_shop(plan: Rooms.Plan, hx: float, hz: float, y: float, out: Color, col: Color) -> void:
	var up := y + Rooms.TALL
	var bay := plan.bay.x
	var paint := _c("d9d6cb")
	_mat(CONCRETE, INDOORS)
	_flat(hx, hz, y + 0.01, _c("a9a79d"))
	_mat(PLASTER, INDOORS)
	_quad(Vector3(-hx, up, -hz), Vector3(hx, up, -hz), Vector3(hx, up, hz), Vector3(-hx, up, hz), _c("b0b4b4"))
	_mat(GLOW)
	for s: float in [-1.0, 1.0]: # long tubes over both sides of the car
		_box(Vector3(bay + s * 1.9, up - 0.08, -0.3), Vector3(0.09, 0.05, 2.9), _c("ffffff"))
		_quad(Vector3(bay + s * 1.9 - 0.09, up - 0.13, -3.2), Vector3(bay + s * 1.9 + 0.09, up - 0.13, -3.2), Vector3(bay + s * 1.9 + 0.09, up - 0.13, 2.6), Vector3(bay + s * 1.9 - 0.09, up - 0.13, 2.6), _c("ffffff"))
	for z: float in [-hz * 0.5, hz * 0.45]:
		var x := -signf(bay) * (hx - 2.6)
		_quad(Vector3(x - 0.9, up - 0.02, z - 0.15), Vector3(x + 0.9, up - 0.02, z - 0.15), Vector3(x + 0.9, up - 0.02, z + 0.15), Vector3(x - 0.9, up - 0.02, z + 0.15), _c("ffffff"))
	_mat(PLASTER, INDOORS) # the door for cars, rolled up, and the rails it runs in
	k.column(_t * Transform3D(Basis(Vector3.UP, Vector3.LEFT, Vector3.BACK), Vector3(bay + Rooms.BAY, y + Rooms.BAY_HIGH + 0.34, -hz + 0.46)), 0.26, 0.26, Rooms.BAY * 2.0, 10, _c("9da3a4"))
	for s: float in [-1.0, 1.0]:
		_box(Vector3(bay + s * (Rooms.BAY + 0.05), y + Rooms.BAY_HIGH * 0.5, -hz + 0.24), Vector3(0.05, Rooms.BAY_HIGH * 0.5, 0.06), _c("e9b51c"))
	# Where the car goes: a frame of yellow on the floor, with a drain in its middle.
	var yellow := _c("e9b51c")
	for s: float in [-1.0, 1.0]:
		_stripe(Rect2(bay + s * 1.75 - 0.05, -4.3, 0.1, 7.9), y, yellow)
	_stripe(Rect2(bay - 1.8, 3.5, 3.6, 0.1), y, yellow)
	_stripe(Rect2(bay - 0.16, -3.0, 0.32, 5.0), y, _c("54616a"))
	for p in plan.parts:
		var at := p.at + Vector3(0, y, 0)
		match p.what:
			Rooms.WALL, Rooms.LINTEL:
				var frame := p.half.y <= 0.05 or minf(p.half.x, p.half.z) <= 0.06
				_two_faced(at, p.half, hx, hz, PLASTER, _c("9da3a4") if frame else out, paint, y)
			Rooms.COUNTER:
				_mat(PLASTER, INDOORS)
				_box(at, p.half, col.darkened(0.25), false)
				_slab(at + Vector3(0, p.half.y, 0), Vector3(p.half.x + 0.04, 0.03, p.half.z + 0.04), _c("2c3436"))
				_till(Vector3(plan.till.x, y + 1.08, plan.till.y), at, p.half)
			Rooms.BENCH:
				_mat(PLASTER, INDOORS)
				_box(at, p.half, _c("2c3436"))
			Rooms.CANS:
				_cans(at, p.half)
			Rooms.TOOLS:
				_tools(at, p.half, col)
			Rooms.TIRES:
				_mat(PLASTER, INDOORS)
				for m in 4:
					var turn := Basis(Vector3.UP, m * 0.7)
					k.column(_t * Transform3D(turn, Vector3(at.x + (m % 2) * 0.03, y + m * 0.23, at.z)), 0.34, 0.34, 0.21, 12, _c("1c2022"))
				k.column(_t * Transform3D(Basis.IDENTITY, Vector3(at.x + 0.03, y + 0.9, at.z)), 0.21, 0.19, 0.01, 10, _c("b0b4b4"))
			Rooms.BIN: # the compressor: a tank on feet with a motor on it
				_mat(PLASTER, INDOORS)
				k.column(_t * Transform3D(Basis(Vector3.UP, Vector3.LEFT, Vector3.BACK), Vector3(at.x + p.half.x, y + 0.42, at.z)), 0.25, 0.25, p.half.x * 2.0, 12, _c("c43a2e"))
				for s: float in [-1.0, 1.0]:
					_box(Vector3(at.x + s * (p.half.x - 0.2), y + 0.1, at.z), Vector3(0.04, 0.1, 0.2), _c("2c3436"))
				_box(Vector3(at.x - 0.1, y + 0.84, at.z), Vector3(0.22, 0.18, 0.16), _c("2c3436"))
				k.column(_t * Transform3D(Basis(Vector3.RIGHT, Vector3.FORWARD, Vector3.UP), Vector3(at.x + 0.35, y + 0.86, at.z + 0.1)), 0.17, 0.17, 0.08, 12, _c("9da3a4"))
	_mat(GLOW)
	_box(Vector3(plan.door, y + Rooms.HEAD + 0.25, -hz - 0.02), Vector3(0.62, 0.12, 0.03), _c("ff5a36"))
	_mat(PLASTER)
	k.tag.y = 0.0
	_box(Vector3(plan.door, y + 0.01, -hz + 0.8), Vector3(0.75, 0.012, 0.5), _c("2c3436"))


func _stripe(r: Rect2, y: float, col: Color) -> void:
	y += 0.022
	_quad(Vector3(r.position.x, y, r.end.y), Vector3(r.end.x, y, r.end.y), Vector3(r.end.x, y, r.position.y), Vector3(r.position.x, y, r.position.y), col)


## Boards along a wall, full of cans of paint in order of their color.
func _cans(at: Vector3, half: Vector3) -> void:
	_mat(PLASTER, INDOORS)
	var y := at.y - half.y
	for m in 5:
		_slab(Vector3(at.x, y + 0.1 + m * 0.5, at.z), Vector3(half.x, 0.018, half.z), _c("7f8b8f"))
		if m == 4:
			break
		var n := int((half.x * 2.0 - 0.1) / 0.15)
		for i in n:
			var h := hash([_id, m, i])
			if h % 9 == 0:
				continue
			var c := _of(SPRAYS, i * SPRAYS.size() / n + m * 3)
			var x := at.x - half.x + 0.12 + i * 0.15
			_box(Vector3(x, y + 0.225 + m * 0.5, at.z - 0.06), Vector3(0.045, 0.105, 0.045), c)
			_box(Vector3(x, y + 0.35 + m * 0.5, at.z - 0.06), Vector3(0.028, 0.022, 0.028), _c("f4f1e8"))
	for s: float in [-1.0, 0.0, 1.0]:
		_box(Vector3(at.x + s * (half.x - 0.02), at.y, at.z), Vector3(0.02, half.y, half.z), _c("5f6a6c"))


## A workbench with a tool chest on it, and a board with tools on the wall behind.
func _tools(at: Vector3, half: Vector3, col: Color) -> void:
	_mat(PLANKS, INDOORS)
	_slab(at + Vector3(0, half.y - 0.04, 0), Vector3(half.x, 0.04, half.z), _c("a57d63"))
	_mat(PLASTER, INDOORS)
	var wall := signf(at.x)
	for s: float in [-1.0, 1.0]:
		_box(at + Vector3(0, -0.04, s * (half.z - 0.08)), Vector3(half.x - 0.05, half.y - 0.04, 0.05), _c("5f6a6c"))
	_slab(at + Vector3(0, -0.45, 0), Vector3(half.x - 0.05, 0.02, half.z - 0.1), _c("5f6a6c"))
	var chest := at + Vector3(wall * 0.05, half.y + 0.24, -half.z + 0.5)
	_box(chest, Vector3(0.22, 0.24, 0.36), col)
	for m in 4:
		_slab(chest + Vector3(-wall * 0.225, -0.17 + m * 0.11, 0), Vector3(0.008, 0.01, 0.3), _c("9da3a4"))
	_box(at + Vector3(0, half.y + 0.07, half.z - 0.5), Vector3(0.1, 0.07, 0.14), _c("2f5fb0")) # a vise
	_box(at + Vector3(0, half.y + 0.12, half.z - 0.85), Vector3(0.045, 0.12, 0.045), _of(SPRAYS, _chance))
	_box(at + Vector3(0.1 * wall, half.y + 0.12, half.z - 1.05), Vector3(0.045, 0.12, 0.045), _of(SPRAYS, _chance + 4))
	var board := Vector3(at.x + wall * (half.x - 0.02), at.y + half.y + 0.95, at.z)
	_slab(board, Vector3(0.015, 0.5, half.z - 0.15), _c("a57d63"))
	for m in 11:
		var h := hash([_chance, m])
		var z := lerpf(-half.z + 0.4, half.z - 0.4, m / 10.0)
		var long := 0.12 + (h & 7) * 0.02
		_slab(board + Vector3(-wall * 0.025, 0.3 - long, z), Vector3(0.012, long, 0.018), _c("9da3a4"))
		_slab(board + Vector3(-wall * 0.027, 0.3, z), Vector3(0.016, 0.05, 0.03 + (h >> 3 & 3) * 0.012), _c("c43a2e") if h & 8 else _c("2c3436"))


func _inside_hall(plan: Rooms.Plan, y: float, off: Vector3, wide: float, hz: float, top: float, out: Color, band: Color) -> void:
	var paint := _c("e8e4d8")
	var up := y + Rooms.HIGH
	_mat(PLASTER)
	_ring(-wide, -hz, wide, hz, up, top, y, out)
	var x0 := plan.inside.position.x - off.x
	var x1 := x0 + plan.inside.size.x
	_mat(CONCRETE, INDOORS)
	_quad(Vector3(x0, y + 0.012, hz), Vector3(x1, y + 0.012, hz), Vector3(x1, y + 0.012, -hz), Vector3(x0, y + 0.012, -hz), _c("b0b4b4"), Vector2(x0, hz), Vector2(x1, hz), Vector2(x1, -hz), Vector2(x0, -hz))
	_mat(PLASTER, INDOORS)
	_quad(Vector3(x0, up, -hz), Vector3(x1, up, -hz), Vector3(x1, up, hz), Vector3(x0, up, hz), paint)
	_mat(GLOW)
	var n := maxi(int(plan.inside.size.x / 4.4), 1)
	for m in n:
		var x := x0 + (m + 0.5) * plan.inside.size.x / n
		for z: float in [-hz * 0.6, hz * 0.1, hz * 0.7]:
			_quad(Vector3(x - 0.6, up - 0.02, z - 0.15), Vector3(x + 0.6, up - 0.02, z - 0.15), Vector3(x + 0.6, up - 0.02, z + 0.15), Vector3(x - 0.6, up - 0.02, z + 0.15), _c("ffffff"))
	for p in plan.parts:
		var at := p.at + Vector3(0, y, 0) - off
		match p.what:
			Rooms.WALL, Rooms.LINTEL:
				var frame := p.half.y <= 0.05 or minf(p.half.x, p.half.z) <= 0.04
				_two_faced(at, p.half, wide, hz, PLASTER, _c("3d4244") if frame else out, paint, y)
			Rooms.SOLID: # the wall of the office, and those outside
				_mat(PLASTER)
				_ring(at.x - p.half.x, -hz, at.x + p.half.x, hz, y, up, y, out)
				_mat(PLASTER, INDOORS)
				var x := x1 if at.x > 0.0 else x0
				var s := -signf(at.x) * 0.01
				_wall(Vector2(x + s, hz * s * 100.0), Vector2(x + s, hz * -s * 100.0), y, up, y, paint)
			Rooms.COUNTER:
				_mat(PLANKS, INDOORS)
				_box(at, p.half, _c("8d7358"), false)
				_mat(PLASTER, INDOORS)
				_slab(at + Vector3(0, p.half.y, 0), Vector3(p.half.x + 0.04, 0.03, p.half.z + 0.04), _c("3d4244"))
				_till(Vector3(plan.till.x - off.x, y + 1.08, plan.till.y), at, p.half)
			Rooms.SHELF:
				_mat(PLASTER, GOODS)
				_box(at, p.half, _c("cfc9b8"))
			Rooms.BOXES:
				_boxes(at, p.half, y)
			Rooms.BENCH:
				_mat(PLASTER, INDOORS)
				_box(at, p.half, band.darkened(0.3))
			Rooms.BIN:
				_mat(PLASTER, INDOORS)
				_box(at, p.half, _c("4a5558"))
			Rooms.DESK:
				_mat(PLANKS, INDOORS)
				_slab(at + Vector3(0, p.half.y - 0.03, 0), Vector3(p.half.x, 0.03, p.half.z), _c("a57d63"))
				_mat(PLASTER, INDOORS)
				for s: float in [-1.0, 1.0]:
					_box(at + Vector3(s * (p.half.x - 0.2), -0.03, 0), Vector3(0.18, p.half.y - 0.03, p.half.z - 0.05), _c("5f6a6c"))
				_slab(at + Vector3(0.1, p.half.y + 0.24, 0.12), Vector3(0.28, 0.18, 0.03), _c("2c3436"))
				_box(at + Vector3(0.1, p.half.y + 0.03, 0.12), Vector3(0.04, 0.04, 0.04), _c("2c3436"))
				_box(at + Vector3(0.1, p.half.y + 0.015, -0.14), Vector3(0.2, 0.015, 0.07), _c("4a5558"))
				_mat(GLOW)
				_box(at + Vector3(0.1, p.half.y + 0.24, 0.08), Vector3(0.25, 0.15, 0.012), _c("40666a"))
				_mat(PLASTER, INDOORS) # and a chair
				_slab(at + Vector3(0, 0.08, -0.75), Vector3(0.23, 0.04, 0.22), _c("2c3436"))
				_slab(at + Vector3(0, 0.42, -0.98), Vector3(0.22, 0.25, 0.03), _c("2c3436"))
				_post(Vector3(at.x, y, at.z - 0.75), 0.04, 0.42, _c("9da3a4"))
			Rooms.BUNK:
				_mat(PLASTER, INDOORS)
				_box(at, p.half, _c("9da3a4"))
				_slab(at + Vector3(0, p.half.y + 0.05, 0), Vector3(p.half.x - 0.04, 0.05, p.half.z - 0.04), _c("4a5558"))
				_slab(at + Vector3(p.half.x - 0.35, p.half.y + 0.13, 0), Vector3(0.24, 0.05, p.half.z - 0.12), _c("e8e4d8"))
			Rooms.BARS:
				_mat(PLASTER, INDOORS)
				_bars(at, p.half.x, p.half.y)
			Rooms.POWER:
				_mat(PLASTER)
				k.tag.y = 0.0
				_box(at, p.half, _c("7f8b8f"))
				_slab(at + Vector3(0, p.half.y + 0.03, 0), Vector3(p.half.x + 0.05, 0.03, p.half.z + 0.05), _c("5f6a6c"))
				_box(at + Vector3(0, 0, -p.half.z), Vector3(0.012, p.half.y - 0.06, 0.008), _c("2c3436"))
				_box(at + Vector3(0.09, 0, -p.half.z - 0.02), Vector3(0.025, 0.1, 0.025), _c("2c3436"))
				_post(Vector3(at.x - p.half.x + 0.12, at.y + p.half.y, at.z + p.half.z - 0.08), 0.045, top - at.y - p.half.y - 0.6, _c("8b9090"))
				_mat(GLOW) # a flash on yellow
				var on := at + Vector3(-0.25, 0.25, -p.half.z - 0.012)
				_quad(on + Vector3(0.16, -0.12, 0), on + Vector3(-0.16, -0.12, 0), on + Vector3(0, 0.17, 0), on + Vector3(0, 0.17, 0), _c("e9b51c"))
				_quad(on + Vector3(0.02, -0.08, -0.005), on + Vector3(-0.01, -0.08, -0.005), on + Vector3(-0.03, 0.06, -0.005), on + Vector3(0.02, 0.06, -0.005), _c("2c3436"))


## Round bars from floor to ceiling, with a rail across them.
func _bars(at: Vector3, half: float, high: float) -> void:
	var iron := _c("5f6a6c")
	var n := maxi(roundi(half * 2.0 / 0.13), 2)
	for m in n + 1:
		_post(Vector3(at.x - half + 0.02 + m * (half * 2.0 - 0.04) / n, at.y - high, at.z), 0.018, high * 2.0, iron)
	for y: float in [-high + 0.05, 0.0, high - 0.05]:
		_slab(at + Vector3(0, y, 0), Vector3(half, 0.03, 0.022), iron)


## Boards on posts, full of cartons.
func _boxes(at: Vector3, half: Vector3, y: float) -> void:
	_mat(PLASTER, INDOORS)
	var along := half.x > half.z
	var long := maxf(half.x, half.z)
	var deep := minf(half.x, half.z)
	for m in 4:
		_slab(Vector3(at.x, y + 0.12 + m * 0.6, at.z), half * Vector3(1, 0, 1) + Vector3(0, 0.02, 0), _c("7f8b8f"))
		if m == 3:
			continue
		var s := -long + 0.05
		while s < long - 0.3:
			var h := hash([_id, m, roundi(s * 20.0)])
			var w := 0.17 + (h & 7) * 0.02
			if s + w * 2.0 > long:
				break
			if h % 5 > 0:
				var high := 0.12 + (h >> 4 & 7) * 0.016
				var mid := Vector3(at.x, y + 0.14 + m * 0.6 + high, at.z) + (Vector3(s + w, 0, 0) if along else Vector3(0, 0, s + w))
				_box(mid, Vector3(w - 0.01, high, deep - 0.05) if along else Vector3(deep - 0.05, high, w - 0.01), [_c("a57d63"), _c("a68f70"), _c("9c8567"), _c("cfc9b8")][h >> 8 & 3])
			s += w * 2.0
	for s: float in [-1.0, 1.0]:
		_box(Vector3(at.x + (s * (half.x - 0.02) if along else 0.0), y + 1.0, at.z + (0.0 if along else s * (half.z - 0.02))), Vector3(0.02, 1.0, deep) if along else Vector3(deep, 1.0, 0.02), _c("5f6a6c"))


## A gate of the police yard, the door of a cell or of their store room, as something by itself.
func gate(p: Rooms.Pane) -> void:
	_t = Transform3D.IDENTITY
	_id = 0.4
	k.tag1 = Vector2.ZERO
	match p.kind:
		Rooms.CELL:
			_mat(PLASTER, INDOORS)
			_bars(p.at, p.wide - 0.02, p.high)
			_slab(p.at + Vector3(p.wide * 0.8, 0, -0.03), Vector3(0.09, 0.12, 0.05), _c("2c3436"))
		Rooms.LOCKED:
			_mat(PLASTER, INDOORS)
			_slab(p.at, Vector3(p.wide, p.high, 0.03), _c("4a5558"))
			_slab(p.at + Vector3(p.wide * 0.78, -0.05, 0), Vector3(0.05, 0.02, 0.08), _c("9da3a4"))
			_mat(GLOW)
			_box(p.at + Vector3(0, 0.55, -0.035), Vector3(0.24, 0.05, 0.005), _c("e9b51c"))
		_:
			_mat(PLASTER)
			k.tag.y = 0.0
			var iron := _c("7f8b8f")
			for y: float in [-p.high + 0.05, p.high - 0.05]:
				_slab(p.at + Vector3(0, y, 0), Vector3(p.wide, 0.05, 0.04), iron)
			var n := roundi(p.wide * 2.0 / 0.16)
			for m in n + 1:
				var x := -p.wide + 0.03 + m * (p.wide * 2.0 - 0.06) / n
				_box(p.at + Vector3(x, 0, 0), Vector3(0.045 if m % 11 == 0 else 0.016, p.high - 0.08, 0.02), iron)
			_mat(GLOW)
			_box(p.at + Vector3(0, 0.1, -0.05), Vector3(0.45, 0.16, 0.012), _c("c43a2e"))
			_box(p.at + Vector3(0, 0.1, -0.065), Vector3(0.33, 0.035, 0.004), _c("ffffff"))


## A rail on two posts, and clothes on hangers all along it.
func _hangers(at: Vector3, half: Vector3, y: float) -> void:
	_mat(PLASTER, INDOORS)
	var iron := _c("9da3a4")
	for s: float in [-1.0, 1.0]:
		_box(Vector3(at.x + s * (half.x - 0.03), y + half.y, at.z), Vector3(0.02, half.y, 0.02), iron, false)
		_box(Vector3(at.x + s * (half.x - 0.03), y + 0.03, at.z), Vector3(0.03, 0.03, half.z), iron)
	_box(Vector3(at.x, y + half.y * 2.0 - 0.02, at.z), Vector3(half.x, 0.02, 0.02), iron)
	var many := int((half.x * 2.0 - 0.2) / 0.11)
	for m in many:
		var r := hash([_id, at.x, at.z, m / 3]) # three of a kind side by side
		var long := 0.36 + (r >> 8 & 3) * 0.06
		var col: Color = Outfit.CLOTH[r % Outfit.CLOTH.size()][1]
		var x := at.x - half.x + 0.15 + m * 0.11
		if hash([_id, at.z, m]) % 9 == 0: # one is gone
			continue
		var top := y + half.y * 2.0 - 0.1
		# Shoulders that slope, and what hangs from them.
		_quad(Vector3(x - 0.035, top - long * 2.0, at.z + 0.2), Vector3(x - 0.035, top - long * 2.0, at.z - 0.2), Vector3(x - 0.035, top - 0.1, at.z - 0.22), Vector3(x - 0.035, top - 0.1, at.z + 0.22), col)
		_quad(Vector3(x + 0.035, top - long * 2.0, at.z - 0.2), Vector3(x + 0.035, top - long * 2.0, at.z + 0.2), Vector3(x + 0.035, top - 0.1, at.z + 0.22), Vector3(x + 0.035, top - 0.1, at.z - 0.22), col.darkened(0.12))
		for s: float in [-1.0, 1.0]:
			var a := Vector3(x - 0.035 * s, top - long * 2.0, at.z + 0.2 * s)
			_quad(a, a + Vector3(0.07 * s, 0, 0), a + Vector3(0.07 * s, long * 2.0 - 0.1, 0.02 * s), a + Vector3(0, long * 2.0 - 0.1, 0.02 * s), col.darkened(0.06))
			var b := Vector3(x - 0.035 * s, top - 0.1, at.z + 0.22 * s)
			_quad(b, b + Vector3(0.07 * s, 0, 0), Vector3(x + 0.035 * s, top, at.z + 0.05 * s), Vector3(x - 0.035 * s, top, at.z + 0.05 * s), col.lightened(0.06))


func _barber_chair(at: Vector3, col: Color) -> void:
	_mat(PLASTER, INDOORS)
	var iron := _c("9da3a4")
	k.column(_t * Transform3D(Basis.IDENTITY, at), 0.27, 0.25, 0.05, 10, iron)
	k.column(_t * Transform3D(Basis.IDENTITY, at + Vector3(0, 0.05, 0)), 0.06, 0.06, 0.36, 8, iron, false)
	col = col.darkened(0.35)
	_slab(at + Vector3(0, 0.47, -0.02), Vector3(0.27, 0.07, 0.27), col)
	# One sits looking at the mirror, with the back to the door.
	_slab(at + Vector3(0, 0.82, -0.3), Vector3(0.25, 0.28, 0.05), col)
	_slab(at + Vector3(0, 1.2, -0.31), Vector3(0.12, 0.07, 0.04), col)
	for s: float in [-1.0, 1.0]:
		_slab(at + Vector3(s * 0.31, 0.68, -0.04), Vector3(0.035, 0.025, 0.22), iron)
		_box(at + Vector3(s * 0.31, 0.57, -0.2), Vector3(0.02, 0.1, 0.02), iron, false)
	_slab(at + Vector3(0, 0.2, 0.36), Vector3(0.2, 0.02, 0.09), iron)


## Somebody of plaster who shows what is in fashion.
func _dummy(at: Vector3, r: int) -> void:
	_mat(PLASTER, INDOORS)
	var skin := _c("e8e4d8")
	var coat: Color = Outfit.CLOTH[r % Outfit.CLOTH.size()][1]
	var legs: Color = Outfit.PANTS_CLOTH[(r >> 8) % Outfit.PANTS_CLOTH.size()][1]
	var stand := _t * Transform3D(Basis.IDENTITY, at)
	k.column(stand, 0.2, 0.19, 0.03, 10, _c("5f6a6c"))
	for s: float in [-1.0, 1.0]:
		k.column(stand.translated_local(Vector3(s * 0.085, 0.08, 0)), 0.05, 0.085, 0.82, 7, legs, false)
		var arm := Transform3D(Basis(Vector3.BACK, s * 0.13), Vector3(s * 0.25, 0.84, 0.0))
		k.column(stand * arm, 0.036, 0.055, 0.56, 6, coat, false)
		k.column(stand * arm.translated_local(Vector3(0, -0.1, 0)), 0.02, 0.034, 0.1, 6, skin, false)
	for part: Array in [[0.86, 0.165, 0.150, 0.18], [1.04, 0.150, 0.185, 0.27], [1.31, 0.185, 0.120, 0.12]]: # hips, chest and shoulders
		k.column(stand * Transform3D(Basis.from_scale(Vector3(1.0, 1.0, 0.66)), Vector3(0, part[0], 0)), part[1], part[2], part[3], 10, coat, part[0] > 1.3)
	k.column(stand.translated_local(Vector3(0, 1.42, 0)), 0.05, 0.045, 0.11, 7, skin, false)
	_round(stand.translated_local(Vector3(0, 1.51, 0)), 0.055, 0.085, 0.13, 9, skin)


## A rifle seen from the side, its barrel towards +x.
func _long_gun(at: Vector3, half: float, thick: float, iron: Color, wood := Color.TRANSPARENT) -> void:
	if wood.a == 0.0:
		wood = iron
	_box(at + Vector3(half * 0.45, half * 0.055, 0), Vector3(half * 0.55, half * 0.025, thick * 0.6), iron) # the barrel
	_box(at + Vector3(half * 0.2, 0, 0), Vector3(half * 0.22, half * 0.045, thick), wood)
	_box(at + Vector3(-half * 0.2, half * 0.03, 0), Vector3(half * 0.2, half * 0.075, thick), iron)
	_box(at + Vector3(-half * 0.16, half * 0.17, 0), Vector3(half * 0.16, half * 0.035, thick * 0.7), iron) # a telescope
	_box(at + Vector3(-half * 0.24, -half * 0.1, 0), Vector3(half * 0.045, half * 0.08, thick * 0.8), wood)
	_box(at + Vector3(-half * 0.55, -half * 0.03, 0), Vector3(half * 0.16, half * 0.06, thick), wood)
	_box(at + Vector3(-half * 0.84, -half * 0.08, 0), Vector3(half * 0.14, half * 0.1, thick), wood)


## A box whose faces belong to the outside or to the inside.
func _two_faced(at: Vector3, half: Vector3, hx: float, hz: float, stuff: int, out: Color, paint: Color, floor_y: float) -> void:
	for m in 4:
		var n: Vector2 = [Vector2(0, 1), Vector2(1, 0), Vector2(0, -1), Vector2(-1, 0)][m]
		var t := Vector2(n.y, -n.x)
		var mid := Vector2(at.x, at.z) + Vector2(n.x * half.x, n.y * half.z)
		var wide := absf(t.x) * half.x + absf(t.y) * half.z
		var inside := absf(mid.x) < hx - 0.02 and absf(mid.y) < hz - 0.02
		_mat(PLASTER if inside else stuff, INDOORS if inside else NONE)
		var a := mid - t * wide
		var b := mid + t * wide
		_wall(a, b, at.y - half.y, at.y + half.y, floor_y, paint if inside else out)
	_mat(PLASTER, INDOORS)
	var x := half.x
	var z := half.z
	_quad(at + Vector3(-x, half.y, z), at + Vector3(x, half.y, z), at + Vector3(x, half.y, -z), at + Vector3(-x, half.y, -z), paint)
	_quad(at + Vector3(-x, -half.y, -z), at + Vector3(x, -half.y, -z), at + Vector3(x, -half.y, z), at + Vector3(-x, -half.y, z), paint.darkened(0.2))


## Where one pays, on the counter nearest to where the customer stands.
func _till(from: Vector3, at: Vector3, half: Vector3) -> void:
	var p := Vector3(clampf(from.x, at.x - half.x + 0.3, at.x + half.x - 0.3), from.y, clampf(from.z, at.z - half.z + 0.3, at.z + half.z - 0.3))
	_box(p + Vector3(0, 0.08, 0), Vector3(0.2, 0.08, 0.2), _c("2c3436"))
	_mat(GLOW)
	_box(p + Vector3(0, 0.3, 0), Vector3(0.14, 0.1, 0.14), _c("40666a"))


## The concrete a station or a diner stands on, from the pavement to behind the house.
## It lies on the ground as that is, which is level here.
func _apron(hx: float, hz: float, y: float) -> void:
	var petrol := _style == Rooms.PETROL
	var wide := 18.0 if petrol else (hx if _in_town else hx + 3.0)
	var from := -26.6 if petrol else (-hz - 0.95 if _in_town else -hz - 9.6)
	var to := hz + 1.4
	var nx := 12 if level == 0 else 4
	var nz := 11 if level == 0 else 4
	var up := 0.025 if level == 0 else 0.06
	var high := PackedFloat32Array()
	for j in nz + 1:
		for i in nx + 1:
			var p := _t * Vector3(lerpf(-wide, wide, float(i) / nx), 0, lerpf(from, to, float(j) / nz))
			high.append(isl.ground(p.x, p.z, y + 2.0).x + up)
	_mat(CONCRETE)
	var col := _c("b9b6ab")
	for j in nz:
		for i in nx:
			var x0 := lerpf(-wide, wide, float(i) / nx)
			var x1 := lerpf(-wide, wide, float(i + 1) / nx)
			var z0 := lerpf(from, to, float(j) / nz)
			var z1 := lerpf(from, to, float(j + 1) / nz)
			var c := j * (nx + 1) + i
			_quad(Vector3(x0, high[c + nx + 1], z1), Vector3(x1, high[c + nx + 2], z1), Vector3(x1, high[c + 1], z0), Vector3(x0, high[c], z0), col,
					Vector2(x0, z1), Vector2(x1, z1), Vector2(x1, z0), Vector2(x0, z0))
	if level > 0 or _in_town or _style == Rooms.GARAGE:
		return
	_mat(PLASTER)
	k.tag.y = 0.0
	var line := _c("f4f1e8")
	var n := int(wide / 1.45)
	for m in n + 1: # places to park in front of the door
		var x := -wide + 0.4 + m * (wide * 2.0 - 0.8) / n
		_flat_strip(x - 0.05, x + 0.05, -hz - 5.6, -hz - 1.4, y, line)
	if petrol: # yellow round the pumps
		for s: float in [-5.0, 5.0]:
			for t: float in [-1.0, 1.0]:
				_flat_strip(s - 1.5, s + 1.5, -16.0 + t * 0.75 - 0.05, -16.0 + t * 0.75 + 0.05, y, _c("c8902f"))


## A line painted on that, which follows the ground.
func _flat_strip(x0: float, x1: float, z0: float, z1: float, y: float, col: Color) -> void:
	var along := z1 - z0 > x1 - x0
	var n := maxi(int(maxf(z1 - z0, x1 - x0) / 1.5), 1)
	var was := Vector2.ZERO
	for m in n + 1:
		var u := float(m) / n
		var a := _t * (Vector3(x0, 0, lerpf(z1, z0, u)) if along else Vector3(lerpf(x0, x1, u), 0, z1))
		var b := _t * (Vector3(x1, 0, lerpf(z1, z0, u)) if along else Vector3(lerpf(x0, x1, u), 0, z0))
		var now := Vector2(isl.ground(a.x, a.z, y + 2.0).x, isl.ground(b.x, b.z, y + 2.0).x) + Vector2(0.045, 0.045)
		if m > 0:
			var v := float(m - 1) / n
			if along:
				_quad(Vector3(x0, was.x, lerpf(z1, z0, v)), Vector3(x1, was.y, lerpf(z1, z0, v)), Vector3(x1, now.y, lerpf(z1, z0, u)), Vector3(x0, now.x, lerpf(z1, z0, u)), col)
			else:
				_quad(Vector3(lerpf(x0, x1, v), was.x, z1), Vector3(lerpf(x0, x1, u), now.x, z1), Vector3(lerpf(x0, x1, u), now.y, z0), Vector3(lerpf(x0, x1, v), was.y, z0), col)
		was = now


## The ground floor of a house in the city: a band with the store's sign above its windows,
## and an awning over the sidewalk.
func _town_front(hx: float, hz: float, y0: float, y1: float, floor_y: float, hollow: bool) -> void:
	var col := _of(SIGNS, _pal) if _style != Rooms.GUNS else _c("b33a2c")
	if not hollow:
		_shop_front(hx, hz, y0, y1, floor_y, _c("cfc9b8"), PLASTER)
	if level == 2:
		return
	_mat(PLASTER)
	k.tag.y = 0.0
	_box(Vector3(0, y1 - 0.62, -hz - 0.06), Vector3(hx - 0.1, 0.5, 0.08), col.darkened(0.3))
	_mat(GLOW)
	_emblem(Vector3(0, y1 - 0.62, -hz - 0.16), 0.4)
	if level > 0:
		return
	for s: float in [-1.0, 1.0]: # a line of light to both sides of it
		_box(Vector3(s * hx * 0.62, y1 - 0.62, -hz - 0.15), Vector3(hx * 0.24, 0.05, 0.02), _c("ffe2a0"))
	_mat(PLASTER)
	k.tag.y = 0.0
	var n := int(hx * 2.0 / 0.5)
	for m in n:
		var x := -hx + (m + 0.5) * hx * 2.0 / n
		var w := hx / n
		var c := col if m % 2 == 0 else _c("f4f1e8")
		var low := y1 - 1.75
		_quad(Vector3(x + w, low, -hz - 1.1), Vector3(x - w, low, -hz - 1.1), Vector3(x - w, y1 - 1.2, -hz), Vector3(x + w, y1 - 1.2, -hz), c)
		_quad(Vector3(x - w, low, -hz - 1.1), Vector3(x + w, low, -hz - 1.1), Vector3(x + w, y1 - 1.2, -hz), Vector3(x - w, y1 - 1.2, -hz), c.darkened(0.3))
		_quad(Vector3(x + w, low - 0.16, -hz - 1.1), Vector3(x - w, low - 0.16, -hz - 1.1), Vector3(x - w, low, -hz - 1.1), Vector3(x + w, low, -hz - 1.1), c)


## What a store has on its sign, about `r` metres to each side of its middle, for those who
## look along +z.
func _emblem(at: Vector3, r: float) -> void:
	var white := _c("ffffff")
	var stroke := func(a: Vector2, b: Vector2, thick: float, col := white) -> void:
		var d := (b - a).normalized()
		var n := Vector2(-d.y, d.x) * thick
		var on := func(p: Vector2) -> Vector3: return at + Vector3(-p.x * r, p.y * r, 0)
		_quad(on.call(a - n), on.call(b - n), on.call(b + n), on.call(a + n), col)
	match _style:
		Rooms.CLOTHES: # a shirt
			stroke.call(Vector2(0, -0.9), Vector2(0, 0.7), 0.5)
			stroke.call(Vector2(-0.35, 0.6), Vector2(-0.95, 0.05), 0.24)
			stroke.call(Vector2(0.35, 0.6), Vector2(0.95, 0.05), 0.24)
		Rooms.HAIR: # scissors
			stroke.call(Vector2(-0.55, -0.35), Vector2(0.5, 0.95), 0.09)
			stroke.call(Vector2(0.55, -0.35), Vector2(-0.5, 0.95), 0.09)
			for s: float in [-1.0, 1.0]:
				for m in 8:
					var a := Vector2.from_angle(m * TAU / 8.0) * 0.27
					var b := Vector2.from_angle((m + 1.0) * TAU / 8.0) * 0.27
					stroke.call(Vector2(s * 0.62, -0.6) + a, Vector2(s * 0.62, -0.6) + b, 0.08)
		Rooms.GUNS:
			_long_gun(at + Vector3(0, 0, -0.01), r * 3.0, 0.02, white)
		Rooms.BURGERS: # a burger
			var bun := _c("ffe2a0")
			stroke.call(Vector2(-0.9, 0.45), Vector2(0.9, 0.45), 0.2, bun)
			stroke.call(Vector2(-0.65, 0.72), Vector2(0.65, 0.72), 0.14, bun)
			stroke.call(Vector2(-1.0, 0.1), Vector2(1.0, 0.1), 0.1, _c("86c04a"))
			stroke.call(Vector2(-0.95, -0.2), Vector2(0.95, -0.2), 0.16, _c("ff5a36"))
			stroke.call(Vector2(-0.85, -0.6), Vector2(0.85, -0.6), 0.2, bun)
		_: # a cup, and steam above it
			stroke.call(Vector2(0, -0.8), Vector2(0, 0.25), 0.55)
			stroke.call(Vector2(0.5, 0.05), Vector2(0.95, 0.05), 0.09)
			stroke.call(Vector2(0.9, 0.1), Vector2(0.9, -0.5), 0.09)
			stroke.call(Vector2(0.95, -0.45), Vector2(0.5, -0.45), 0.09)
			for s: float in [-0.3, 0.0, 0.3]:
				stroke.call(Vector2(s, 0.45), Vector2(s + 0.1, 0.9), 0.06)


func _shop_front(hx: float, hz: float, y0: float, y1: float, floor_y: float, col: Color, stuff: int) -> void:
	_mat(CONCRETE)
	_ring(-hx, -hz, hx, hz, y0, floor_y, floor_y, _c("9a9890"))
	_mat(stuff)
	_wall(Vector2(-hx, hz), Vector2(hx, hz), floor_y, y1, floor_y, col)
	_wall(Vector2(hx, hz), Vector2(hx, -hz), floor_y, y1, floor_y, col)
	_wall(Vector2(-hx, -hz), Vector2(-hx, hz), floor_y, y1, floor_y, col)
	_mat(stuff, SHOP)
	_wall(Vector2(hx, -hz), Vector2(-hx, -hz), floor_y, minf(floor_y + 4.4, y1), floor_y, col, 4.0)
	if y1 > floor_y + 4.41:
		_mat(stuff)
		_wall(Vector2(hx, -hz), Vector2(-hx, -hz), floor_y + 4.4, y1, floor_y, col)


func _canopy(hx: float, hz: float, y0: float, y1: float) -> void:
	_mat(PLASTER)
	k.tag.y = 0.0
	var col := _of(SIGNS, _pal)
	_slab(Vector3(0, (y0 + y1) * 0.5, 0), Vector3(hx, (y1 - y0) * 0.5, hz), _c("e8e4d8"))
	if level < 2:
		for s: float in [-1.0, 1.0]:
			_box(Vector3(0, (y0 + y1) * 0.5, s * (hz + 0.03)), Vector3(hx + 0.04, 0.22, 0.04), col)
			_box(Vector3(s * (hx + 0.03), (y0 + y1) * 0.5, 0), Vector3(0.04, 0.22, hz + 0.04), col)
			_post(Vector3(s * 5.0, y0 - 4.8, 0), 0.22, 4.9, _c("e8e4d8"))
		_mat(GLOW)
		for m in 3: # lamps underneath
			_quad(Vector3(-hx * 0.6 + m * hx * 0.6 - 0.5, y0 - 0.02, -0.3), Vector3(-hx * 0.6 + m * hx * 0.6 + 0.5, y0 - 0.02, -0.3), Vector3(-hx * 0.6 + m * hx * 0.6 + 0.5, y0 - 0.02, 0.3), Vector3(-hx * 0.6 + m * hx * 0.6 - 0.5, y0 - 0.02, 0.3), _c("ffffff"))


func _sign(y0: float, y1: float) -> void:
	_mat(PLASTER)
	k.tag.y = 0.0
	var col := _of(SIGNS, _pal)
	if _style == 8: # a hoarding beside the road; its x looks along the road
		_post(Vector3(0, y0, 0), 0.32, y1 - y0 - 4.0, _c("5f6a6c"), 8 if level == 0 else 4)
		if level < 2:
			_box(Vector3(0, y1 - 4.3, 0), Vector3(0.5, 0.12, 6.4), _c("5f6a6c"))
		_mat(PLASTER)
		k.tag.y = 0.0
		var flip := _t
		_t = _t * Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3.ZERO)
		for s: float in [-1.0, 1.0]:
			var c := _of(SIGNS, _pal + (0 if s > 0.0 else 3))
			_box(Vector3(0, y1 - 2.1, s * 0.28), Vector3(6.6, 2.1, 0.12), _c("e8e4d8") if _chance & 1 else c)
			if level < 2: # shapes that might be an advertisement
				var z := s * 0.42
				var d := _of(SIGNS, _pal + 2 + _chance % 3)
				_box(Vector3(-3.6, y1 - 2.1, z), Vector3(2.0, 1.4, 0.03), d)
				_box(Vector3(2.2, y1 - 1.4, z), Vector3(3.2, 0.42, 0.03), _c("1c2022") if _chance & 1 else _c("ffffff"))
				_box(Vector3(1.6, y1 - 2.5, z), Vector3(2.4, 0.2, 0.03), _c("1c2022") if _chance & 1 else _c("ffffff"))
				_box(Vector3(1.2, y1 - 3.1, z), Vector3(1.9, 0.16, 0.03), c.darkened(0.3))
		_t = flip
		return
	if _style == 15: # at an exit from the freeway, for those who come along it
		_exit_sign(y0, y1)
		return
	if _style == Rooms.PETROL:
		_price_sign(y0, y1, col)
		return
	# A board on a pole.
	var wide := 1.7 if _style != 2 else 2.4
	_post(Vector3(0, y0, 0), 0.16, y1 - y0 - 1.0, _c("5f6a6c"), 6 if level == 0 else 4)
	_mat(PLASTER)
	k.tag.y = 0.0
	_box(Vector3(0, y1 - 0.9, 0), Vector3(0.22, 1.0, wide), _c("e8e4d8"))
	_mat(GLOW if _style != Rooms.GUNS else PLASTER)
	for s: float in [-1.0, 1.0]:
		_box(Vector3(s * 0.2, y1 - 0.75, 0), Vector3(0.06, 0.75, wide - 0.12), col if _style != Rooms.GUNS else _c("b33a2c"))
		if _style == Rooms.GUNS:
			if level < 2:
				_mat(GLOW)
				var flat := _t
				_t = _t * Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3.ZERO)
				_long_gun(Vector3(0, y1 - 0.75, s * 0.27), 1.3, 0.02, _c("ffffff"))
				_t = flat
				_mat(PLASTER)
		elif level < 2 and (_style == Rooms.CLOTHES or _style == Rooms.HAIR):
			var flat := _t
			_t = _t * Transform3D(Basis(Vector3.UP, PI * 0.5 * s), Vector3.ZERO)
			_mat(PLASTER)
			_box(Vector3(0, y1 - 0.75, -0.265), Vector3(wide - 0.12, 0.75, 0.01), col.darkened(0.5))
			_mat(GLOW)
			_emblem(Vector3(0, y1 - 0.75, -0.29), 0.62)
			_t = flat
		elif level < 2:
			_box(Vector3(s * 0.27, y1 - 0.7, 0), Vector3(0.02, 0.2, wide * 0.62), _c("ffffff"))
			_box(Vector3(s * 0.27, y1 - 1.18, 0), Vector3(0.02, 0.09, wide * 0.42), _c("ffe2a0"))


## At a gas station, for both ways along the road. The numbers are in PriceSigns.
func _price_sign(y0: float, y1: float, col: Color) -> void:
	_post(Vector3(0, y0, 0), 0.2, y1 - y0 - 0.3, _c("5f6a6c"), 8 if level == 0 else 4)
	_mat(PLASTER)
	k.tag.y = 0.0
	_slab(Vector3(0, y1 - 0.7, 0), Vector3(PRICES_OUT + 0.06, 0.7, PRICES_WIDE + 0.1), _c("e8e4d8"))
	_slab(Vector3(0, y1 - PRICES_AT - 1.02, 0), Vector3(PRICES_OUT - 0.02, 1.12, PRICES_WIDE + 0.06), _c("d9d6cb"))
	for s: float in [-1.0, 1.0]:
		_mat(GLOW)
		_box(Vector3(s * (PRICES_OUT + 0.06), y1 - 0.7, 0), Vector3(0.03, 0.6, PRICES_WIDE), col)
		if level < 2:
			var out := s * (PRICES_OUT + 0.1)
			var on := func(z: float, y: float) -> Vector3: return Vector3(out, y1 - 0.7 + y, -s * z)
			var n := 12 if level == 0 else 6 # a drop, and a line to both sides of it
			for m in n:
				var a := PI * 0.14 - TAU * 0.64 * m / n
				var b := PI * 0.14 - TAU * 0.64 * (m + 1) / n
				k.tri(_t * (on.call(0.0, 0.42) as Vector3), _t * (on.call(cos(b) * 0.26, sin(b) * 0.26 - 0.14) as Vector3), _t * (on.call(cos(a) * 0.26, sin(a) * 0.26 - 0.14) as Vector3), _c("ffffff"))
			for z: float in [-1.0, 1.0]:
				_box(Vector3(out, y1 - 0.72, z * 1.02), Vector3(0.01, 0.09, 0.52), _c("ffffff"))
		_mat(PLASTER)
		k.tag.y = 0.0
		_box(Vector3(s * (PRICES_OUT - 0.01), y1 - PRICES_AT - 1.02, 0), Vector3(0.01, 1.03, PRICES_WIDE - 0.02), _c("15181a"))


## White on green: the word, and an arrow that points up along the ramp.
func _exit_sign(y0: float, y1: float) -> void:
	for s: float in [-0.7, 0.7]:
		_post(Vector3(0.05, y0, s), 0.05, y1 - y0 - 0.2, _c("9da3a4"))
	_mat(PLASTER)
	k.tag.y = 0.0
	var y := y1 - 0.8
	var white := _c("f4f4ee")
	_slab(Vector3(0, y, 0), Vector3(0.03, 0.8, 1.05), _c("9da3a4"))
	var stroke := func(a: Vector2, b: Vector2, thick: float) -> void:
		var d := (b - a).normalized()
		var n := Vector2(-d.y, d.x) * thick
		var on := func(p: Vector2, out: float) -> Vector3: return Vector3(-0.034 - out, y + p.y, p.x)
		_quad(on.call(a - n, 0.004), on.call(b - n, 0.004), on.call(b + n, 0.004), on.call(a + n, 0.004), white)
	# White all round the edge.
	_quad(Vector3(-0.032, y - 0.77, -1.02), Vector3(-0.032, y - 0.77, 1.02), Vector3(-0.032, y + 0.77, 1.02), Vector3(-0.032, y + 0.77, -1.02), white)
	_quad(Vector3(-0.034, y - 0.73, -0.98), Vector3(-0.034, y - 0.73, 0.98), Vector3(-0.034, y + 0.73, 0.98), Vector3(-0.034, y + 0.73, -0.98), _c("0f6b3f"))
	if level > 0:
		return
	# E, X, I and T, each half a metre high.
	var x := -0.72
	stroke.call(Vector2(x, 0.1), Vector2(x, 0.62), 0.045)
	for h: float in [0.145, 0.36, 0.575]:
		stroke.call(Vector2(x, h), Vector2(x + (0.3 if h != 0.36 else 0.25), h), 0.045)
	x = -0.27
	stroke.call(Vector2(x, 0.1), Vector2(x + 0.36, 0.62), 0.05)
	stroke.call(Vector2(x, 0.62), Vector2(x + 0.36, 0.1), 0.05)
	stroke.call(Vector2(0.27, 0.1), Vector2(0.27, 0.62), 0.045)
	stroke.call(Vector2(0.62, 0.1), Vector2(0.62, 0.62), 0.045)
	stroke.call(Vector2(0.44, 0.575), Vector2(0.8, 0.575), 0.045)
	stroke.call(Vector2(-0.22, -0.6), Vector2(0.17, -0.21), 0.055)
	stroke.call(Vector2(-0.1, -0.12), Vector2(0.255, -0.12), 0.05)
	stroke.call(Vector2(0.21, -0.45), Vector2(0.21, -0.12), 0.05)


## Before the end of a barrier: sections of steel that fold up when somebody runs into
## them, and a face with black and yellow stripes. Its x looks along the road.
func _cushion(hx: float, hz: float, y0: float, y1: float) -> void:
	_mat(PLASTER)
	k.tag.y = 0.0
	var steel := _c("9da3a4")
	var y := (y0 + y1) * 0.5
	var high := (y1 - y0) * 0.5
	_box(Vector3(0.2, y, 0), Vector3(hx - 0.2, high - 0.06, hz - 0.08), steel.darkened(0.25))
	_box(Vector3(-hx + 0.2, y, 0), Vector3(0.2, high, hz), _c("e9b51c"))
	if level > 0:
		return
	for s: float in [-1.0, 1.0]:
		for h: float in [0.2, 0.62]:
			_box(Vector3(0.2, y1 - h, s * (hz - 0.05)), Vector3(hx - 0.2, 0.13, 0.05), steel)
	for m in 4:
		_box(Vector3(-hx + 0.85 + m * 0.78, y, 0), Vector3(0.04, high + 0.02, hz + 0.02), steel.darkened(0.12))
	for m in 4: # the stripes slope down to the ramp's side as well as to the other
		for s: float in [-1.0, 1.0]:
			var h := y1 - 0.08 - m * 0.26
			_quad(Vector3(-hx - 0.004, h - 0.13 - 0.3 * maxf(-s, 0.0), minf(s, 0.0) * hz), Vector3(-hx - 0.004, h - 0.13 - 0.3 * maxf(s, 0.0), maxf(s, 0.0) * hz),
					Vector3(-hx - 0.004, h - 0.3 * maxf(s, 0.0), maxf(s, 0.0) * hz), Vector3(-hx - 0.004, h - 0.3 * maxf(-s, 0.0), minf(s, 0.0) * hz), _c("1c2022"))


# ------------------------------------------------------------ work and country

func _shed(hx: float, hz: float, y0: float, y1: float) -> void:
	var front := _t * Vector3(0, 0, -hz - 0.3)
	var floor_y := maxf(isl.ground(front.x, front.z, -1e9).x, y0 + 0.3) + 0.05
	var col := [_c("9da3a4"), _c("a57d63"), _c("7f8b8f"), _c("cfc9b8"), _c("5f6a6c"), _c("8a3a2c")][_pal % 6] as Color
	col.a = 0.4
	_mat(CONCRETE)
	_ring(-hx, -hz, hx, hz, y0, floor_y + 1.1, floor_y, _c("9b9a94"))
	_mat(RIBBED if _style != 2 else BRICK, HIGH_UP if y1 - floor_y > 7.0 else NONE)
	_ring(-hx, -hz, hx, hz, floor_y + 1.1, y1, y1 - 6.2 if y1 - floor_y > 7.0 else floor_y, col if _style != 2 else _of(BRICKS, _pal), 4.0)
	var roof := col.darkened(0.3)
	if _style == 1 and level < 2: # a roof like the teeth of a saw
		var n := maxi(roundi(hx / 4.0), 2)
		var w := hx * 2.0 / n
		for m in n:
			var x := -hx + m * w
			_mat(RIBBED)
			_quad(Vector3(x, y1, hz), Vector3(x + w, y1 + w * 0.42, hz), Vector3(x + w, y1 + w * 0.42, -hz), Vector3(x, y1, -hz), roof, Vector2(0, 0), Vector2(0, w), Vector2(hz * 2.0, w), Vector2(hz * 2.0, 0))
			_quad(Vector3(x, y1, hz), Vector3(x + w, y1, hz), Vector3(x + w, y1 + w * 0.42, hz), Vector3(x + w, y1 + w * 0.42, hz), col)
			_quad(Vector3(x + w, y1, -hz), Vector3(x, y1, -hz), Vector3(x + w, y1 + w * 0.42, -hz), Vector3(x + w, y1 + w * 0.42, -hz), col)
			_mat(GLASS)
			_quad(Vector3(x + w, y1, hz), Vector3(x + w, y1, -hz), Vector3(x + w, y1 + w * 0.42, -hz), Vector3(x + w, y1 + w * 0.42, hz), _c("54616a"))
	else:
		_roof(Vector3(0, y1, 0), hx, hz, minf(hx, hz) * 0.24, 0.25, roof, RIBBED, col, RIBBED, false, hz > hx)
	if level == 2:
		return
	var x := -hx + 4.0
	var m := 0
	while x < hx - 3.0: # doors for lorries, a ramp in front
		_garage_door(x, -hz - 0.02, floor_y, 1.9, 3.9, _c("4a5558") if m % 3 else _c("cfc9b8"))
		if level == 0:
			_mat(PLASTER)
			k.tag.y = 0.0
			for s: float in [-1.0, 1.0]:
				_box(Vector3(x + s * 1.7, floor_y + 0.4, -hz - 0.2), Vector3(0.12, 0.4, 0.12), _c("c8902f"))
		x += 7.0
		m += 1
	if level == 0:
		_door(hx - 1.4, -hz, floor_y, _c("4a5558"), 0.48, 2.1)
		_stoop(hx - 1.4, -hz, floor_y, 0.48)
		_mat(GLOW)
		for q in m:
			_box(Vector3(-hx + 4.0 + q * 7.0, floor_y + 4.5, -hz - 0.25), Vector3(0.25, 0.1, 0.2), _c("ffe2a0"))


func _containers(hx: float, hz: float, y0: float, y1: float, floors: int) -> void:
	var y := y1 - floors * 2.6 + 0.12
	for m in maxi(floors, 1):
		var col := _of(BOXES, hash(_pal * 9 + _chance + m))
		_mat(CONTAINER)
		_ring(-hx, -hz, hx, hz, y if m > 0 else y0, y + 2.5, y, col)
		if m == floors - 1 or level == 0:
			_flat(hx, hz, y + 2.5, col.darkened(0.15))
		if level == 0:
			_mat(PLASTER)
			k.tag.y = 0.0
			for s: float in [-1.0, 1.0]: # corner posts, bars on the doors
				for q: float in [-1.0, 1.0]:
					_box(Vector3(s * (hx - 0.06), y + 1.25, q * (hz - 0.05)), Vector3(0.09, 1.27, 0.08), col.darkened(0.25))
			for q: float in [-0.7, -0.25, 0.25, 0.7]:
				_box(Vector3(hx + 0.03, y + 1.25, q * hz), Vector3(0.03, 1.1, 0.03), _c("b0b4b4"))
			_box(Vector3(0, y + 1.7, -hz - 0.01), Vector3(1.3, 0.3, 0.02), col.lightened(0.5))
		y += 2.6


func _barn(hx: float, hz: float, y0: float, y1: float) -> void:
	var front := _t * Vector3(0, 0, -hz - 0.3)
	var floor_y := maxf(isl.ground(front.x, front.z, -1e9).x, y0 + 0.3) + 0.03
	var col := [_c("8a3a2c"), _c("6d5a45"), _c("e8e4d8")][_style % 3] as Color
	_mat(BATTENS)
	_ring(-hx, -hz, hx, hz, y0, y1, floor_y, col)
	# A roof that bends halfway, its ridge from front to back.
	var x1 := hx * 0.62
	var h1 := hx * 0.62
	var h2 := hx * 0.95
	var e := 0.5
	var roof := _c("5f6a6c") if _chance & 1 else _c("4b4038")
	var out: Array[Vector2] = [Vector2(hx + 0.35, -0.35), Vector2(x1, h1), Vector2(0, h2), Vector2(-x1, h1), Vector2(-hx - 0.35, -0.35)]
	_mat(RIBBED)
	for m in 4:
		var a := out[m]
		var b := out[m + 1]
		var l := a.distance_to(b)
		_quad(Vector3(a.x, y1 + a.y, hz + e), Vector3(a.x, y1 + a.y, -hz - e), Vector3(b.x, y1 + b.y, -hz - e), Vector3(b.x, y1 + b.y, hz + e), roof, Vector2(0, 0), Vector2(hz * 2.0, 0), Vector2(hz * 2.0, l), Vector2(0, l))
		if level == 0:
			_quad(Vector3(a.x, y1 + a.y - 0.1, -hz - e), Vector3(a.x, y1 + a.y - 0.1, hz + e), Vector3(b.x, y1 + b.y - 0.1, hz + e), Vector3(b.x, y1 + b.y - 0.1, -hz - e), roof.darkened(0.5))
	_mat(BATTENS)
	for s: float in [-1.0, 1.0]:
		var p: Array[Vector3] = [Vector3(-hx, y1, s * hz), Vector3(hx, y1, s * hz), Vector3(x1, y1 + h1, s * hz), Vector3(0, y1 + h2, s * hz), Vector3(-x1, y1 + h1, s * hz)]
		if s > 0.0:
			_quad(p[0], p[1], p[2], p[4], col, Vector2(0, 0), Vector2(hx * 2, 0), Vector2(hx + x1, h1), Vector2(hx - x1, h1))
			k.tri(_t * p[4], _t * p[2], _t * p[3], col)
		else:
			_quad(p[1], p[0], p[4], p[2], col, Vector2(0, 0), Vector2(hx * 2, 0), Vector2(hx + x1, h1), Vector2(hx - x1, h1))
			k.tri(_t * p[2], _t * p[4], _t * p[3], col)
	if level == 2:
		return
	var white := _c("f4f1e8")
	_mat(PLASTER)
	k.tag.y = 0.0
	for s: float in [-1.0, 1.0]: # big doors with a cross on them
		var z := s * (hz + 0.05)
		_box(Vector3(0, floor_y + 1.9, z), Vector3(2.0, 1.9, 0.05), col.darkened(0.2))
		if level == 0:
			for q: float in [-2.0, 0.0, 2.0]:
				_box(Vector3(q, floor_y + 1.9, z + s * 0.04), Vector3(0.09, 1.95, 0.05), white)
			for q: float in [0.05, 3.8]:
				_box(Vector3(0, floor_y + q, z + s * 0.04), Vector3(2.05, 0.09, 0.05), white)
			_box(Vector3(0, y1 + h1 * 0.6, z), Vector3(0.75, 0.75, 0.06), white)
			_box(Vector3(0, y1 + h1 * 0.6, z + s * 0.03), Vector3(0.6, 0.6, 0.06), _c("2a2d2f"))


func _silo(r: float, y0: float, y1: float) -> void:
	var at := _t * Transform3D(Basis.IDENTITY, Vector3(0, y0, 0))
	var sides: int = [14, 9, 6][level]
	_mat(RIBBED if _chance & 1 else CONCRETE)
	var col := _c("b0b4b4") if _chance & 1 else _c("cfc9b8")
	var high := y1 - y0 - r * 0.5
	_round(at, r, r, high, sides, col)
	_mat(PLASTER)
	k.tag.y = 0.0
	k.column(at.translated_local(Vector3(0, high, 0)), r, r * 0.55, r * 0.42, sides, _c("9da3a4"), false)
	k.column(at.translated_local(Vector3(0, high + r * 0.42, 0)), r * 0.55, 0.0, r * 0.18, sides, _c("9da3a4"), false)
	if level == 0:
		for m in int(high / 0.5):
			_box(Vector3(0, y0 + 1.0 + m * 0.5, -r - 0.18), Vector3(0.24, 0.02, 0.02), _c("5f6a6c"))


func _tank(r: float, y0: float, y1: float) -> void:
	var at := _t * Transform3D(Basis.IDENTITY, Vector3(0, y0, 0))
	var sides: int = [20, 12, 7][level]
	_mat(PLASTER)
	var col := [_c("f1efe8"), _c("cfc9b8"), _c("9da3a4"), _c("bfe0dc")][_pal & 3] as Color
	_round(at, r, r, y1 - y0, sides, col)
	_mat(PLASTER)
	k.tag.y = 0.0
	k.column(at.translated_local(Vector3(0, y1 - y0, 0)), r, 0.0, r * 0.12, sides, col.darkened(0.08), false)
	if level < 2:
		k.column(at.translated_local(Vector3(0, (y1 - y0) * 0.72, 0)), r + 0.05, r + 0.05, 0.7, sides, _of(SIGNS, _pal >> 2).darkened(0.1), false)
	if level == 0: # stairs that wind up its side
		var n := int((y1 - y0 - 0.6) / 0.28)
		for m in n:
			var a := m * 0.28 * 1.15 / r
			var keep := _t
			_t = _t * Transform3D(Basis(Vector3.UP, a), Vector3.ZERO)
			_box(Vector3(0, y0 + 0.75 + m * 0.28, -r - 0.45), Vector3(0.18, 0.03, 0.45), _c("5f6a6c"))
			_t = keep


## A round wall, measured in metres.
func _round(at: Transform3D, r0: float, r1: float, high: float, sides: int, col: Color) -> void:
	for m in sides:
		var a := TAU * m / sides
		var b := TAU * (m + 1) / sides
		var da := Vector3(cos(a), 0, -sin(a))
		var db := Vector3(cos(b), 0, -sin(b))
		var up := Vector3(0, high, 0)
		k.quad(at * (da * r0), at * (db * r0), at * (db * r1 + up), at * (da * r1 + up), col, Vector2(a * r0, 0), Vector2(b * r0, 0), Vector2(b * r0, high), Vector2(a * r0, high))


func _trailer(o: int, hx: float, hz: float, y0: float, y1: float) -> void:
	var floor_y := trailer_floor(isl, o)
	var col := _of(PASTEL if _chance & 1 else WOOD, _pal)
	col.a = 0.95
	_mat(BATTENS)
	_ring(-hx + 0.1, -hz + 0.1, hx - 0.1, hz - 0.1, y0, floor_y, y0, _c("9b9a94"))
	_mat(BOARDS, SASH)
	_ring(-hx, -hz, hx, hz, floor_y, y1, floor_y - 0.35, col, 3.1)
	if _style & 1:
		_roof(Vector3(0, y1, 0), hx, hz, 0.45, 0.12, _c("9da3a4"), RIBBED, col, BOARDS, false, true)
	else:
		_mat(RIBBED)
		_flat(hx + 0.08, hz + 0.08, y1 + 0.05, _c("cfc9b8"))
	if level == 2:
		return
	_mat(PLASTER)
	k.tag.y = 0.0
	_box(Vector3(hx + 0.02, floor_y + 1.35, 0), Vector3(0.03, 0.12, hz), _of(SIGNS, _pal))
	_box(Vector3(-hx - 0.02, floor_y + 1.35, 0), Vector3(0.03, 0.12, hz), _of(SIGNS, _pal))
	if level > 0:
		return
	# A door in the side, steps, an awning on two poles.
	var s := 1.0 if _chance & 2 else -1.0
	_box(Vector3(s * (hx + 0.03), floor_y + 1.0, -hz * 0.3), Vector3(0.04, 1.0, 0.42), _of(DOORS, _pal))
	_walk(o)
	_mat(PLASTER)
	k.tag.y = 0.0
	if _style > 1:
		var x := s * (hx + 1.9)
		var c := _of(SIGNS, _pal >> 1).lightened(0.3)
		var a := Vector3(x, y1 - 0.65, hz * 0.45)
		var b := Vector3(x, y1 - 0.65, -hz * 0.65)
		var up := Vector3(-s * 1.9, 0.5, 0)
		_quad(a, b, b + up, a + up, c)
		_quad(b, a, a + up, b + up, c.darkened(0.2))
		for z: float in [hz * 0.45, -hz * 0.65]:
			_post(Vector3(x, y0, z), 0.03, y1 - 0.65 - y0, _c("b0b4b4"))
	k.column(_t * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, floor_y + 0.35, -hz - 1.15)), 0.3, 0.3, 1.0, 9, _c("e8e4d8"))


func _church(hx: float, hz: float, y0: float, y1: float) -> void:
	var white := _c("f4f1e8")
	white.a = 0.3
	var front := _t * Vector3(0, 0, -hz - 0.3)
	var floor_y := maxf(isl.ground(front.x, front.z, -1e9).x, y0 + 0.3) + 0.1
	_mat(BOARDS, TALL)
	_ring(-hx, -hz, hx, hz, floor_y, floor_y + 3.1, floor_y, white, 2.0)
	_mat(BOARDS)
	_ring(-hx, -hz, hx, hz, floor_y + 3.1, y1, floor_y, white)
	_mat(CONCRETE)
	_ring(-hx, -hz, hx, hz, y0, floor_y, floor_y, _c("9a9890"))
	_roof(Vector3(0, y1, 0), hx, hz, hx * 1.05, 0.4, _c("3d4244"), ROOFING, white, BOARDS, false, true)
	# The tower over the door.
	_mat(BOARDS)
	_ring(-1.6, -hz - 1.4, 1.6, -hz + 1.8, y0, y1 + 6.0, floor_y, white)
	_mat(ROOFING)
	k.column(_t * Transform3D(Basis(Vector3.UP, PI * 0.25), Vector3(0, y1 + 6.0, -hz + 0.2)), 2.6, 0.0, 6.5, 4, _c("3d4244"))
	if level == 2:
		return
	_mat(PLASTER)
	k.tag.y = 0.0
	_box(Vector3(0, y1 + 13.0, -hz + 0.2), Vector3(0.06, 0.8, 0.06), _c("c9c4b6"))
	_box(Vector3(0, y1 + 13.2, -hz + 0.2), Vector3(0.38, 0.06, 0.06), _c("c9c4b6"))
	for s: Vector3 in [Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3(-1, 0, 0)]:
		_box(Vector3(0, y1 + 4.4, -hz + 0.2) + s * 1.62, Vector3(0.6 if s.z != 0.0 else 0.04, 0.9, 0.6 if s.x != 0.0 else 0.04), _c("2a2d2f"))
	_door(0.0, -hz - 1.4, floor_y, _c("8a3a2c"), 0.9, 2.6)
	_stoop(0.0, -hz - 1.4, floor_y, 0.9)


func _rail(hx: float, y0: float, y1: float, cls: int) -> void:
	_mat(PLASTER)
	k.tag.y = 0.0
	if cls <= Island.RAMP: # a low wall of concrete
		_mat(CONCRETE)
		_box(Vector3(0, (y0 + y1) * 0.5, 0), Vector3(hx, (y1 - y0) * 0.5, 0.14), _c("b9b6ab"))
		return
	var col := _c("40666a") if cls != Island.PIER else _c("e8e4d8")
	if cls == Island.RURAL or cls == Island.TRACK:
		col = _c("9da3a4")
	if level > 0:
		_box(Vector3(0, y1 - 0.35, 0), Vector3(hx, 0.3, 0.05), col.darkened(0.2))
		return
	_box(Vector3(0, y1 - 0.06, 0), Vector3(hx, 0.06, 0.08), col)
	_box(Vector3(0, y1 - 0.42, 0), Vector3(hx, 0.035, 0.04), col)
	_box(Vector3(0, y1 - 0.75, 0), Vector3(hx, 0.035, 0.04), col)
	var n := maxi(roundi(hx / 1.1), 1)
	for m in n:
		_box(Vector3(-hx + (m + 0.5) * hx * 2.0 / n, y1 - 0.55, 0), Vector3(0.05, 0.55, 0.05), col, false)


func _leg(hx: float, hz: float, y0: float, y1: float) -> void:
	_mat(PLASTER)
	k.tag.y = 0.0
	var at := _t * Transform3D(Basis.IDENTITY, Vector3(0, y0, 0))
	match _style:
		1: # petrol pumps on their island
			if level == 2:
				return
			var y := y0 + 0.5
			_mat(CONCRETE)
			_box(Vector3(0, y + 0.05, 0), Vector3(1.6, 0.12, 0.6), _c("b9b6ab"))
			_mat(PLASTER)
			k.tag.y = 0.0
			for s: float in [-0.5, 0.5]:
				_box(Vector3(s * 1.1, y + 1.0, 0), Vector3(0.32, 0.9, 0.24), _c("e8e4d8"))
				if level == 0:
					_box(Vector3(s * 1.1, y + 1.45, 0), Vector3(0.26, 0.2, 0.26), _c("1c2022"))
					_box(Vector3(s * 1.1, y + 0.55, 0), Vector3(0.33, 0.3, 0.25), _c("c43a2e"))
					_box(Vector3(s * 1.1 + 0.36, y + 0.95, 0), Vector3(0.04, 0.35, 0.05), _c("1c2022"))
		2: # a lighthouse
			var high := y1 - y0
			var sides: int = [16, 10, 7][level]
			for n in 5:
				k.column(at.translated_local(Vector3(0, high * 0.17 * n, 0)), 2.6 - n * 0.24, 2.36 - n * 0.24, high * 0.17, sides, _c("f4f1e8") if n % 2 == 0 else _c("c43a2e"), false)
			var top := at.translated_local(Vector3(0, high * 0.85, 0))
			k.column(top, 2.1, 2.1, 0.4, sides, _c("2c3436"))
			_mat(GLOW)
			k.column(top.translated_local(Vector3(0, 0.4, 0)), 0.95, 0.95, 2.0, 10, _c("ffe2a0"))
			_mat(PLASTER)
			k.tag.y = 0.0
			k.column(top.translated_local(Vector3(0, 2.4, 0)), 1.6, 0.0, 1.5, sides, _c("2c3436"))
			if level == 0:
				_door(0.0, -2.55, y0 + 1.0, _c("2f5560"), 0.5, 2.0)
				_stoop(0.0, -2.55, y0 + 1.0, 0.5)
		3: # a mast on a summit
			var high := y1 - y0
			for m in 3:
				var a := TAU * m / 3.0
				var p := Vector3(cos(a), 0, sin(a))
				k.box(_t * Transform3D(Basis.IDENTITY, Vector3(p.x * 0.7, y0 + high * 0.5, p.z * 0.7)), Vector3(0.09, high * 0.5, 0.09), _c("c43a2e"))
			if level < 2:
				for m in int(high / 3.0):
					_box(Vector3(0, y0 + 1.5 + m * 3.0, 0), Vector3(0.8, 0.07, 0.8), _c("f4f1e8") if m % 2 == 0 else _c("c43a2e"))
				for m in 4:
					k.column(_t * Transform3D(Basis(Vector3.UP, m * 1.7) * Basis(Vector3.RIGHT, -PI * 0.5), Vector3(0, y0 + high * (0.6 + m * 0.1), 0)).translated_local(Vector3(0, 0.8, 0)), 0.2, 0.9, 0.35, 10, _c("e8e4d8"))
			_mat(GLOW)
			_box(Vector3(0, y1 + 0.3, 0), Vector3(0.35, 0.35, 0.35) * (1.0 if level < 2 else 2.0), _c("ff5a36"))
		4: # the town's water
			var high := y1 - y0
			var sides: int = [14, 9, 6][level]
			var white := [_c("e8e4d8"), _c("bfe0dc"), _c("cfe1ee")][_pal % 3] as Color
			for m in 6:
				var a := TAU * m / 6.0
				_post(Vector3(cos(a) * 2.9, y0, sin(a) * 2.9), 0.16, high * 0.72, white)
			k.column(at, 0.5, 0.5, high * 0.72, 6, white, false)
			var r := 4.3
			k.column(at.translated_local(Vector3(0, high * 0.64, 0)), 1.2, r, high * 0.1, sides, white.darkened(0.1), false)
			_round(at.translated_local(Vector3(0, high * 0.74, 0)), r, r, high * 0.2, sides, white)
			k.column(at.translated_local(Vector3(0, high * 0.94, 0)), r + 0.1, 0.0, high * 0.1, sides, _c("c43a2e") if _chance & 1 else _c("1f6d74"), false)
			_mat(GLOW)
			_box(Vector3(0, y0 + high * 1.05, 0), Vector3(0.2, 0.2, 0.2), _c("ff5a36"))
		_: # a pillar of a bridge, with a head that carries it
			_mat(CONCRETE)
			if level == 2:
				_box(Vector3(0, (y0 + y1) * 0.5, 0), Vector3(hx, (y1 - y0) * 0.5, hz), _c("b9b6ab"), false)
				return
			k.tag.y = _id
			_round(at, hx * 1.12, hx * 1.12, y1 - y0 - 1.3, 10 if level == 0 else 6, _c("b9b6ab"))
			_mat(PLASTER)
			k.tag.y = 0.0
			var wide := 4.2 if hx > 1.0 else 3.0
			k.box(_t * Transform3D(Basis.IDENTITY, Vector3(0, y1 - 0.7, 0)), Vector3(hx * 0.95, 0.7, wide), _c("a9a79d"), Vector2.ONE)


## A wall by the water, seen from there: blocks of stone with a slab on top, a ladder every
## now and then, and what ships are tied to.
func _quay(hx: float, hz: float, y1: float, look: int) -> void:
	var foot := Island.WATER_Y - 0.8
	var stone := _of(QUAYS, look & 1)
	_mat(STONE if look & 1 == 0 else CONCRETE)
	var lip := 0.34
	_ring(-hx, -hz, hx, hz, foot, y1 - lip, y1, stone)
	_mat(CONCRETE)
	var top := _c("a9a79d")
	if level > 0:
		_box(Vector3(0, y1 - lip * 0.5, 0), Vector3(hx, lip * 0.5, hz), top)
		return
	# The slab along its edge stands out a little.
	_box(Vector3(0, y1 - lip * 0.5, 0.3), Vector3(hx, lip * 0.5, hz - 0.3), top)
	_box(Vector3(0, y1 - lip * 0.5, 0.28 - hz), Vector3(hx, lip * 0.5, 0.36), _c("c9c4b6"))
	_mat(PLASTER)
	k.tag.y = 0.0
	# Weed as high as the tide comes.
	_quad(Vector3(hx, foot, -hz - 0.012), Vector3(-hx, foot, -hz - 0.012), Vector3(-hx, Island.WATER_Y + 0.42, -hz - 0.012), Vector3(hx, Island.WATER_Y + 0.42, -hz - 0.012), _c("3f4a38"))
	if look >> 4 & 1 == 0:
		return
	if hx > 5.0 and look >> 5 & 1 == 0:
		_ladder(-hz, foot, y1)
	var iron := _c("2b2f33")
	var many := maxi(roundi(hx / 6.0), 0)
	for m in many:
		var x := -hx + (m + 0.5) * hx * 2.0 / many
		if absf(x) < 1.0:
			x += 1.6
		var at := _t * Transform3D(Basis.IDENTITY, Vector3(x, y1, 0.75 - hz))
		k.column(at, 0.17, 0.14, 0.34, 8, iron, false)
		k.column(at.translated_local(Vector3(0, 0.34, 0)), 0.24, 0.2, 0.12, 8, iron)
	if look & 1 == 1: # old tires, for ships to lean on
		for m in many:
			var x := -hx + (m + 0.05) * hx * 2.0 / many
			k.column(_t * Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(x, y1 - 1.5, -hz)), 0.55, 0.5, 0.24, 12, _c("1c2022"))
			k.column(_t * Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(x, y1 - 1.5, -hz - 0.2)), 0.28, 0.28, 0.05, 10, _c("4a5558"))


## Its rungs stand out from the wall at `z`, and it goes on a little above it.
func _ladder(z: float, y0: float, y1: float) -> void:
	var col := _c("e9b51c")
	for side: float in [-0.26, 0.26]:
		_box(Vector3(side, (y0 + y1) * 0.5 + 0.02, z - 0.16), Vector3(0.03, (y1 - y0) * 0.5 + 0.02, 0.03), col)
		_box(Vector3(side, y1 + 0.02, z + 0.12), Vector3(0.03, 0.03, 0.3), col)
	for m in int((y1 - y0) / 0.3):
		_box(Vector3(0, y1 - 0.12 - m * 0.3, z - 0.16), Vector3(0.26, 0.018, 0.018), col)


const QUAYS: Array[String] = ["b9ad98", "9a9890"]

## Docks, piers and what carries them. The kinds are those of tools/world/shores.gd.
## One piece of a ramp to jump off: steel plates on a frame of beams, closed at the sides,
## with stripes at the end where one leaves it.
func _ramp(hx: float, hz: float, y0: float, line: Vector2, last: bool) -> void:
	var ya := line.x - line.y * 0.5
	var yb := line.x + line.y * 0.5
	var plate := _c("8e9497")
	var side := _c("c9772c")
	_mat(PLASTER)
	k.tag.y = 0.0
	_quad(Vector3(-hx, ya, hz), Vector3(hx, yb, hz), Vector3(hx, yb, -hz), Vector3(-hx, ya, -hz), plate)
	for s: float in [-1.0, 1.0]:
		var a := Vector3(-hx, y0, hz * s)
		var b := Vector3(hx, y0, hz * s)
		var c := Vector3(hx, yb - 0.04, hz * s)
		var d := Vector3(-hx, ya - 0.04, hz * s)
		if s > 0.0:
			_quad(a, b, c, d, side)
		else:
			_quad(b, a, d, c, side)
		# a rim along the edge
		var e := Vector3(0, 0, 0.09 * s)
		var w := Vector3(0, 0.1, 0)
		if s > 0.0:
			_quad(d + e, c + e, c + e + w, d + e + w, _c("e8e2d2"))
			_quad(d + e + w, c + e + w, c - e + w, d - e + w, _c("e8e2d2"))
		else:
			_quad(c + e, d + e, d + e + w, c + e + w, _c("e8e2d2"))
			_quad(d - e + w, c - e + w, c + e + w, d + e + w, _c("e8e2d2"))
	if last:
		_quad(Vector3(hx, y0, hz), Vector3(hx, y0, -hz), Vector3(hx, yb, -hz), Vector3(hx, yb, hz), side.darkened(0.25))
	if level > 0:
		return
	var up := Vector3(0, 0.012, 0)
	var at := func(x: float, z: float) -> Vector3: return Vector3(x, lerpf(ya, yb, (x + hx) / (hx * 2.0)), z) + up
	for m in 3: # where one plate meets the next
		var x := lerpf(-hx, hx, m / 3.0)
		_quad(at.call(x, hz - 0.1), at.call(x + 0.05, hz - 0.1), at.call(x + 0.05, -hz + 0.1), at.call(x, -hz + 0.1), plate.darkened(0.35))
	if last:
		var each := (hz * 2.0 - 0.3) / 7.0
		for m in 7:
			var z := hz - 0.15 - m * each
			_quad(at.call(hx - 0.75, z), at.call(hx - 0.02, z), at.call(hx - 0.02, z - each), at.call(hx - 0.75, z - each), _c("e9b51c") if m % 2 == 0 else _c("1c2022"))
	else:
		for s: float in [-1.0, 1.0]: # an arrow
			_quad(at.call(-hx * 0.35, s * hz * 0.42), at.call(-hx * 0.35 + 0.55, s * hz * 0.42), at.call(hx * 0.5 + 0.55, 0.0), at.call(hx * 0.5, 0.0), _c("e8e2d2"))
			_quad(at.call(hx * 0.5, 0.0), at.call(hx * 0.5 + 0.55, 0.0), at.call(-hx * 0.35 + 0.55, s * hz * 0.42), at.call(-hx * 0.35, s * hz * 0.42), _c("e8e2d2"))


func _dock(hx: float, hz: float, y0: float, y1: float, look: int) -> void:
	match look & 15:
		2: # a pier, from its beams up
			_mat(PLANKS)
			var wood := _c("9c8567")
			_boards(hx, hz, y1, wood)
			if level < 2:
				_mat(PLASTER)
				k.tag.y = 0.0
				var dark := _c("6b5a48")
				_ring(-hx, -hz, hx, hz, y0, y1 - 0.07, y1, dark)
				_quad(Vector3(-hx, y0, -hz), Vector3(hx, y0, -hz), Vector3(hx, y0, hz), Vector3(-hx, y0, hz), dark.darkened(0.4))
			if level == 0: # beams across it, over the piles
				var many := maxi(roundi(hx / 3.0), 1)
				for m in many:
					_box(Vector3(-hx + (m + 0.5) * hx * 2.0 / many, y0 - 0.12, 0), Vector3(0.12, 0.12, hz + 0.12), _c("5b4632"))
		3: # one that floats: planks on a frame, with pieces of plastic below
			_mat(PLANKS)
			_boards(hx, hz, y1, _c("a68f70"))
			_mat(PLASTER)
			k.tag.y = 0.0
			_ring(-hx, -hz, hx, hz, y1 - 0.24, y1 - 0.05, y1, _c("8d7358"))
			if level < 2:
				_ring(-hx + 0.1, -hz + 0.08, hx - 0.1, hz - 0.08, y0, y1 - 0.24, y1, _c("2b2f33"))
			if level == 0:
				var many := maxi(roundi(hx / 4.0), 1)
				for m in many: # cleats
					var x := -hx + (m + 0.5) * hx * 2.0 / many
					for side: float in ([-1.0, 1.0] if hz > 0.7 else [1.0]):
						_box(Vector3(x, y1 + 0.05, side * (hz - 0.12)), Vector3(0.05, 0.05, 0.03), _c("9da3a4"))
						_box(Vector3(x, y1 + 0.11, side * (hz - 0.12)), Vector3(0.15, 0.022, 0.026), _c("9da3a4"))
				if hx > 3.5: # what keeps it in its place
					for side: float in [-1.0, 1.0]:
						k.column(_t * Transform3D(Basis.IDENTITY, Vector3(side * (hx - 0.3), y0 - 2.5, hz - 0.2)), 0.14, 0.14, 4.6, 8, _c("9da3a4"))
		4: # a step of stairs
			_mat(PLASTER)
			k.tag.y = 0.0
			_slab(Vector3(0, y1 - 0.03, 0), Vector3(hx, 0.03, hz), _c("9da3a4"))
			if level == 0:
				for side: float in [-1.0, 1.0]:
					_box(Vector3(0, (y0 + y1) * 0.5, side * (hz - 0.03)), Vector3(hx + 0.01, (y1 - y0) * 0.5, 0.03), _c("7f8b8f"))
		Sands.DECK: # where a lifeguard stands
			BeachKit.deck(self, hx, hz, y0, y1)
		5: # a pile
			_mat(PLASTER)
			k.tag.y = 0.0
			k.column(_t * Transform3D(Basis.IDENTITY, Vector3(0, y0, 0)), hx, hx, y1 - y0, 8 if level == 0 else 5, _c("6b5a48"), false)


## Boards across a box that is long in x.
func _boards(hx: float, hz: float, y: float, col: Color) -> void:
	_quad(Vector3(-hx, y, hz), Vector3(hx, y, hz), Vector3(hx, y, -hz), Vector3(-hx, y, -hz), col, Vector2(hz, -hx), Vector2(hz, hx), Vector2(-hz, hx), Vector2(-hz, -hx))
	if level < 2:
		_ring(-hx, -hz, hx, hz, y - 0.07, y, y, col.darkened(0.15))


## Harbour cranes that reach out over the water.
func _crane(p: Vector3, yaw: float, n: int) -> void:
	var xf := Transform3D(Basis(Vector3.UP, yaw), p)
	var col := _c("c9622f") if n % 2 == 0 else _c("2f7f86")
	k.tag = Vector2(PLASTER, 0)
	k.tag1 = Vector2.ZERO
	var bar := func(at: Vector3, half: Vector3, c := col) -> void:
		k.box(xf * Transform3D(Basis.IDENTITY, at), half, c)
	for c: Vector2 in [Vector2(-11.5, -4), Vector2(11.5, -4), Vector2(11.5, 4), Vector2(-11.5, 4)]:
		bar.call(Vector3(c.x, 13.0, c.y), Vector3(0.5, 13.2, 0.5))
	for z: float in [-4.0, 4.0]:
		bar.call(Vector3(0, 10.0, z), Vector3(11.5, 0.4, 0.4))
		bar.call(Vector3(0, 26.0, z), Vector3(12.0, 0.6, 0.5))
	for z: float in [-2.6, 2.6]:
		bar.call(Vector3(12.0, 27.6, z), Vector3(30.0, 0.8, 0.4))
	if level < 2:
		for m in 13:
			bar.call(Vector3(-16.0 + m * 4.7, 27.6, 0), Vector3(0.2, 0.3, 2.6))
		bar.call(Vector3(-7.0, 30.0, 0), Vector3(5.0, 1.8, 3.0), _c("d7d0bf"))
		bar.call(Vector3(24.0, 25.4, 0), Vector3(1.6, 1.3, 1.4), _c("e8e4d8"))
	bar.call(Vector3(0, 38.0, 0), Vector3(0.5, 10.5, 0.5))
	k.box(xf * Transform3D(Basis(Vector3.BACK, -0.33), Vector3(20.0, 41.0, 0)), Vector3(21.0, 0.16, 0.16), col)
	k.box(xf * Transform3D(Basis(Vector3.BACK, 0.75), Vector3(-7.6, 38.5, 0)), Vector3(11.0, 0.16, 0.16), col)
	k.tag = Vector2(GLOW, 0)
	k.box(xf * Transform3D(Basis.IDENTITY, Vector3(0, 48.8, 0)), Vector3(0.35, 0.35, 0.35), _c("ff5a36"))
