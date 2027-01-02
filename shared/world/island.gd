class_name Island
extends RefCounted
## The whole island: 10 by 10 km of land and sea, 500 km of roads, a city and its towns.
##
## It is made once, by tools/world/bake.gd, and comes with the game as one file, so
## client and server always have the same. The simulation asks it directly: how high is
## the ground here, what is it made of, what is in the way. That needs no physics
## engine, so a server can keep players at opposite ends of the island without loading
## anything, and a client can replay any tick.

enum { ROAD, PAVING, LOT, GRASS, WATER, SAND, DIRT }
## What the land is used for, in squares of 16 m.
## DRY is golden grass, SAGE low grey bushes, SCRUB the thick dark ones higher up, FOREST
## the oaks in the canyons and COMMON the open green between the houses of a suburb. TURF is
## mown short round a runway, RUNWAY to APRON are the pavement there, and AIRSTRIP is bare earth.
enum { SEA, BEACH, DRY, LAWN, PARK, FOREST, SCRUB, ROCK, FIELD_A, FIELD_B, FIELD_C, CITY, YARD, PLAZA, BARE, SAGE, PINES, COMMON, TURF, RUNWAY, TAXIWAY, APRON, AIRSTRIP }
enum { HIGHWAY, RAMP, AVENUE, STREET, LANE, RURAL, TRACK, PIER }
enum { OB_TOWER, OB_BLOCK, OB_HOUSE, OB_GARAGE, OB_SHOP, OB_SHED, OB_BOX, OB_BARN, OB_SILO, OB_TANK, OB_TRAILER, OB_CANOPY, OB_CHURCH, OB_RAIL, OB_WALL, OB_LEG, OB_SIGN, OB_CRANE, OB_ROOM, OB_PANE, OB_HEDGE, OB_PLAY, OB_STEPS, OB_BANK, OB_CUSHION, OB_QUAY, OB_DOCK, OB_FIELD, OB_JUMP, OB_BEACH }
## Lines on the ground of an airfield, and its lights.
enum { YELLOW, WHITE, RED, BLACK }
enum { L_WHITE, L_BLUE, L_GREEN, L_RED, L_AMBER, L_BEACON, L_MARK, L_SLOPE }
## Who stands where on an airfield, see AirDB.parks. The last ones are at the military base.
enum { S_SMALL, S_BUSH, S_FARM, S_PROP, S_JET, S_LINER, S_FLOATS, S_HELI, S_HELI_BIG, S_FIGHTER, S_ARMY_HELI, S_JEEP, S_TRUCK }
enum { T_BROAD, T_PALM, T_PINE, T_CYPRESS, T_OAK, T_BLOSSOM, T_BUSH, T_DEAD, T_GUM, T_BOULDER, TREES }

const MESH: Array[int] = [9, 11] ## what on an airfield is only wire: FENCE and WIRE in FieldKit
const FILE := "res://world/island.bin"
const LIMIT := 5060.0 ## nobody gets further out than this
const HALF := 5120.0
const STEP := 16.0 ## heights and uses are kept this far apart
const N := 641
const M := 640
const CELL := 32.0 ## obstacles are looked up in squares of this size
const CELLS := 320
const WATER_Y := -1.4
const KERB := 0.14
const VERGE := 9.0 ## over so many metres the land beside a road comes level with it
const ROAD_HALF: Array[float] = [5.4, 3.3, 8.5, 5.6, 4.7, 4.3, 3.0, 13.0]
const ROAD_WALK: Array[float] = [0.0, 0.0, 3.5, 3.0, 1.8, 0.0, 0.0, 0.0]
const WET := 0.12 ## a river at least that deep is water and no longer wet stones
const RIVERSIDE := 9.0 ## so far from the water of a river one still asks for it
const BULB := 9.5 ## where a street ends one can turn round
const BEHIND := 4.5 ## metres behind the box of such a wall where the ground is still shaped by it
const ROUND := 1.0 ## the curve there begins and ends so far below and above the top of the wall
const UNDER := 1.7 ## so far below a bridge one still counts as on it
## Trunks by kind of tree: how thick, and the least and the most height.
const TRUNK: Array[float] = [0.3, 0.24, 0.3, 0.22, 0.45, 0.2, 0.0, 0.25, 0.35, 0.8]
const TREE_LOW: Array[float] = [6.5, 9.0, 9.0, 7.0, 7.0, 4.5, 0.8, 5.0, 13.0, 1.1]
const TREE_HIGH: Array[float] = [11.0, 15.0, 19.0, 12.0, 11.0, 7.0, 1.9, 9.0, 23.0, 2.0]
## How far its leaves reach out from the trunk and how high up they begin, for one metre of
## height, see TreeKit.
const CROWN: Array[float] = [0.46, 0.39, 0.23, 0.12, 0.64, 0.46, 0.8, 0.28, 0.32, 1.02]
const CROWN_LOW: Array[float] = [0.28, 0.55, 0.05, 0.0, 0.25, 0.25, 0.0, 0.3, 0.25, 0.0]

static var _one: Island

var h := PackedFloat32Array()
var use := PackedByteArray()

var coast := PackedByteArray() ## for every height how far it is from the edge of the sea, see coast_at

# The road network. Edge e has the points from edge_first[e] up to edge_first[e + 1].
var node_x := PackedFloat32Array()
var node_y := PackedFloat32Array()
var node_z := PackedFloat32Array()
var node_flags := PackedByteArray() ## 1: has traffic lights
var edge_a := PackedInt32Array()
var edge_b := PackedInt32Array()
var edge_cls := PackedByteArray()
var edge_first := PackedInt32Array()
var pt_x := PackedFloat32Array()
var pt_y := PackedFloat32Array()
var pt_z := PackedFloat32Array()
var pt_deck := PackedByteArray() ## from this point to the next it is a bridge
## How the road is banked in a bend: metres that it falls for every metre to the right.
## 0 nearly everywhere. A straight road never leans.
var pt_bank := PackedFloat32Array()

# The rivers and brooks: lines from the source down to the sea or to the one that they join.
# Line n has the points from river_first[n] up to river_first[n + 1].
var river_first := PackedInt32Array()
var river_x := PackedFloat32Array()
var river_z := PackedFloat32Array()
var river_y := PackedFloat32Array() ## how high the water is
var river_half := PackedFloat32Array() ## and how wide, from the middle
var pipes := PackedFloat32Array() ## where a brook goes under a road or comes out again, five each: x, z, which way one looks out, how high the water is and how wide
var _has_river := PackedByteArray() ## squares of 16 m with one in or near them
var _rivers := {} ## those -> the points that begin a piece of one there

# Everything solid is an upright box, turned about its middle.
var ob_kind := PackedByteArray()
var ob_x := PackedFloat32Array()
var ob_z := PackedFloat32Array()
var ob_hx := PackedFloat32Array()
var ob_hz := PackedFloat32Array()
var ob_c := PackedFloat32Array()
var ob_s := PackedFloat32Array()
var ob_y0 := PackedFloat32Array()
var ob_y1 := PackedFloat32Array()
var ob_look := PackedInt32Array() ## colour, style and chance for whoever draws it; or the slope, see line_of
var cells: Array[PackedInt32Array] = []

# Buildings one can go into, see Rooms. The box of the whole building lies deep under
# the ground, for whoever wants to know how large it is and which way it faces.
# Where the ground has been cut or filled for a house its height is kept every 4 m.
var fine_cell := PackedInt32Array() ## those squares of 16 m
var fine_h := PackedFloat32Array() ## 25 heights of each, row by row, its roads included
var fine_top := PackedFloat32Array() ## and the highest of them
var _fine_of := PackedInt32Array() ## square of 16 m -> its number among them, or -1

# Houses and apartments one can buy, which are hollow as well.
var homes: Array[Homes.Home] = []
var shells := {} ## square of 32 m -> the boxes in it that are only for drawing
var _hollow := {} ## those boxes -> the home
var _home_cells := {} ## square of 32 m -> the homes that reach into it
var hideout_door := -1 ## the box of the door of the Hideout

var room_ob := PackedInt32Array()
var room_y := PackedFloat32Array() ## its floor
var room_low := PackedFloat32Array() ## the lowest ground round it
var room_top := PackedFloat32Array() ## and its roof
var _room_in: Array[Rect2] = [] ## as much of each as has a roof
var room_panes := PackedInt32Array() ## the first pane of each, and one more at the end
var pane_ob := PackedInt32Array() ## the box of every pane
var pane_room := PackedInt32Array()
var _pane_y := PackedFloat32Array() ## where a pane belongs: its lower and upper edge
var _pane_kind := PackedByteArray()
var _room_cells := {} ## square of 32 m -> the rooms that reach into it
var _print := 0

# Trees that were planted. Those in the woods grow by themselves, see trees_in.
var tree_x := PackedFloat32Array()
var tree_z := PackedFloat32Array()
var tree_kind := PackedByteArray()

# Places that matter to the rules.
var tills := {} ## by the style of a building one can go into, see Rooms: where one pays, not from the file
var posts := PackedVector3Array() ## for each room where whoever works there goes to and fro, from and to, and which way the customers are
var clinics := PackedVector3Array()
var stations := PackedVector3Array()
var spots := PackedVector3Array() ## where cargo is left and wanted
var quay_spots := PackedVector3Array() ## where the tide brings it
var starts := PackedVector3Array() ## where one begins
var cranes := PackedVector3Array()
var crane_yaws := PackedFloat32Array()
var lighthouses := PackedVector3Array()
var berths := PackedVector3Array() ## where boats lie: x, z, and which way the bow points
var berth_long := PackedFloat32Array() ## and for how long a boat there is room
var stands := PackedVector3Array() ## where planes and helicopters stand: x, z of the nose, or of the middle on a pad, and which way that points
var stand_kind := PackedByteArray() ## and which of them
var bays := PackedVector3Array() ## where cars park beside no street: x, z, which way they look
var paint := PackedFloat32Array() ## lines on airfields, six numbers each: colour, from x, z, to x, z, how wide
var lights := PackedFloat32Array() ## and lights there, three each: kind, x, z
var runways: Array = [] ## [name of the airfield, x, z, half of it east to west, half of it north to south, whether it is paved]
var sea := PackedInt32Array() ## the water that boats get to, as squares, see SeaWay
var beaches: Array = [] ## the public ones: [name, x, z, how far it reaches, the box of its parking lot, where the sand begins: x, z, which way the land is (two numbers) and how deep the sand is, every 4 m along the water]
var sands := PackedFloat32Array() ## and what lies and stands there, see Sands
var names: Array = [] ## [name, x, z, how far it reaches, whether it is a town]

# Worked out from the above. The pieces of the roads, for looking them up:
var seg_edge := PackedInt32Array()
var _sx := PackedFloat32Array()
var _sz := PackedFloat32Array()
var _sdx := PackedFloat32Array()
var _sdz := PackedFloat32Array()
var _sinv := PackedFloat32Array() ## one over the square of its length
var _sy := PackedFloat32Array()
var _sdy := PackedFloat32Array()
var _sbank := PackedFloat32Array()
var _sdbank := PackedFloat32Array()
var _shalf := PackedFloat32Array()
var _sout := PackedFloat32Array()
var _sdeck := PackedByteArray()
var _sflat := PackedByteArray() ## 1: it ends at a line where it begins, 2: where it ends, see _flat_ends
var _sway := PackedVector2Array() ## for both: which way it lies from there
var _sroad := PackedInt32Array() ## its edge, or for the turning place at its end another number
var _sdirt := PackedByteArray() ## by those numbers: 1 for a track
var _first := PackedInt32Array() ## square of 16 m -> the first of its entries in _segs
var _segs := PackedInt32Array()
var _top := PackedFloat32Array() ## and the highest ground in it
var _has_deck := PackedByteArray()
var _has_bank := PackedByteArray() ## 1 where a wall holds back the earth beside a road
var _banks := {} ## square of 16 m -> those walls
var _has_floor := PackedByteArray() ## 1 where there is a quay, a dock or the floor of a store, whose top is ground like any other
var _floors := {} ## square of 16 m -> those
var ramps := PackedInt32Array() ## to jump off with a car: the box of the high end of each. It rises along its x
var ladders := PackedVector4Array() ## down the walls of quays: where, how high up they go, and which way they face
var _ladders := {} ## square of 32 m -> which of those
var lots: Array[CarPark] = [] ## the parking lots in front of shops
var _has_lot := PackedByteArray() ## 1 where there is one, by squares of 16 m
var _lots := {} ## square of 16 m -> the numbers of those
var _planted: Array[PackedInt32Array] = []
var _near_big := PackedByteArray() ## squares of 32 m with a bridge or a freeway in or near them
var _trees := {} ## square of 32 m -> what trees_in found, for the simulation and its thread alone


## The one island there is. It takes a moment the first time.
static func get_it() -> Island:
	if _one == null:
		_one = Island.new(unpack())
	return _one


## What is in the file.
static func unpack() -> Dictionary:
	var f := FileAccess.open(FILE, FileAccess.READ)
	var size := f.get_32()
	return bytes_to_var(f.get_buffer(f.get_length() - 4).decompress(size, FileAccess.COMPRESSION_ZSTD))


## `rows` are the homes one can buy, if not those that come with the game: see tools/world/homes.gd.
func _init(d: Dictionary, rows: Variant = null) -> void:
	for key: String in d:
		set(key, d[key])
	homes = Homes.read() if rows == null else Homes.from_rows(rows)
	_hollow = Homes.hollow(self, homes)
	_fine_of.resize(M * M)
	_fine_of.fill(-1)
	for n in fine_cell.size():
		_fine_of[fine_cell[n]] = n
	_index_roads()
	index_rivers()
	cells.resize(CELLS * CELLS)
	_has_bank.resize(M * M)
	_has_floor.resize(M * M)
	_planted.resize(CELLS * CELLS)
	for o in ob_x.size():
		if _hollow.has(o):
			_shell(o)
		else:
			_index(o)
	for t in tree_x.size():
		_planted[_cell(tree_x[t], tree_z[t])].append(t)
	_has_lot.resize(M * M)
	for o in ob_x.size():
		var lot := CarPark.of(self, o)
		if lot != null:
			_add_lot(lot)
	_furnish()


## Notes in which squares a parking lot lies, ways in and all, and takes away the trees and
## bushes that were planted there.
func _add_lot(lot: CarPark) -> void:
	var box := lot.bounds()
	for j in range(maxi(int((box.position.y + HALF) / STEP), 0), mini(int((box.end.y + HALF) / STEP), M - 1) + 1):
		for i in range(maxi(int((box.position.x + HALF) / STEP), 0), mini(int((box.end.x + HALF) / STEP), M - 1) + 1):
			var c := j * M + i
			_has_lot[c] = 1
			if not _lots.has(c):
				_lots[c] = PackedInt32Array()
			_lots[c].append(lots.size())
			var here := _planted[_cell((i + 0.5) * STEP - HALF, (j + 0.5) * STEP - HALF)]
			for n in range(here.size() - 1, -1, -1):
				if lot.in_reach(tree_x[here[n]], tree_z[here[n]], 0.6):
					here.remove_at(n)
			_planted[_cell((i + 0.5) * STEP - HALF, (j + 0.5) * STEP - HALF)] = here
	lots.append(lot)


## The parking lot a place is on, or no further than `more` beside, ways in from the street
## and all. Null if there is none.
func lot_at(x: float, z: float, more := 0.0) -> CarPark:
	var c := clampi(int((z + HALF) / STEP), 0, M - 1) * M + clampi(int((x + HALF) / STEP), 0, M - 1)
	if _has_lot[c] == 1:
		for n: int in _lots[c]:
			if lots[n].in_reach(x, z, more):
				return lots[n]
	return null


## What lies on the ground in a square where there is a parking lot.
func _soil(c: int, x: float, z: float) -> int:
	if _has_lot[c] == 1:
		for n: int in _lots[c]:
			if lots[n].paves(x, z):
				return LOT
	return KIND_OF[use[c]]


## Client and server compare it, to be sure that they are on the same island.
func fingerprint() -> int:
	return _print


# ------------------------------------------------------------ rooms

## Puts up the walls, the panes and the furniture of all the buildings one can go into.
func _furnish() -> void:
	for r in room_ob.size():
		var o := room_ob[r]
		var p := room_plan(r)
		for part in p.parts:
			_put(OB_ROOM, r, Vector2(part.at.x, part.at.z), part.half.x, part.half.z, room_y[r] + part.at.y - part.half.y, room_top[r] if part.what == Rooms.ROOF else room_y[r] + part.at.y + part.half.y)
			if part.what == Rooms.FLOOR:
				_paves(ob_x.size() - 1, absf(ob_c[o]) * part.half.x + absf(ob_s[o]) * part.half.z, absf(ob_s[o]) * part.half.x + absf(ob_c[o]) * part.half.z)
		var style := ob_look[o] & 15
		if not tills.has(style):
			tills[style] = PackedVector3Array()
		tills[style].append(in_room(r, Vector3(p.till.x, 0.0, p.till.y)))
		posts.append(in_room(r, Vector3(p.clerk_from.x, 0.0, p.clerk_from.y)))
		posts.append(in_room(r, Vector3(p.clerk_to.x, 0.0, p.clerk_to.y)))
		posts.append(in_room(r, Vector3(p.clerk_way.x, 0.0, p.clerk_way.y)) - in_room(r, Vector3.ZERO))
		_room_in.append(p.inside if p.inside.has_area() else Rect2(-ob_hx[o], -ob_hz[o], ob_hx[o] * 2.0, ob_hz[o] * 2.0))
		room_panes.append(pane_ob.size())
		for q in p.panes:
			pane_ob.append(ob_x.size())
			pane_room.append(r)
			_pane_kind.append(q.kind)
			var y := room_y[r] + q.at.y
			_pane_y.append_array([y - q.high, y + q.high])
			_put(OB_PANE, r, Vector2(q.at.x, q.at.z), q.wide if q.out.x == 0.0 else 0.03, q.wide if q.out.x != 0.0 else 0.03, y - q.high, y + q.high)
		var ex := ob_hx[o] + ob_hz[o] + 3.0
		for cz in range(int((ob_z[o] - ex + HALF) / CELL), int((ob_z[o] + ex + HALF) / CELL) + 1):
			for cx in range(int((ob_x[o] - ex + HALF) / CELL), int((ob_x[o] + ex + HALF) / CELL) + 1):
				var c := cz * CELLS + cx
				if not _room_cells.has(c):
					_room_cells[c] = PackedInt32Array()
				_room_cells[c].append(r)
	room_panes.append(pane_ob.size())
	for h in homes:
		_settle(h)
	Hideout.build(self)
	_print = hash([ob_x, ob_z, ob_y1, h, fine_h, pt_x, pt_y, clinics, spots, tree_x, tree_z, tree_kind]) & 0xFFFFFFFF


# ------------------------------------------------------------ homes

## The box of a house one can go into is only there for whoever draws it: nobody bumps into that.
func _shell(o: int) -> void:
	var c := _cell(ob_x[o], ob_z[o])
	if not shells.has(c):
		shells[c] = PackedInt32Array()
	shells[c].append(o)


## Its walls, its floors and its furniture, and its doors, which are shut.
func _settle(h: Homes.Home) -> void:
	for k in range(0, h.parts.size(), 8):
		var what := int(h.parts[k])
		if what in Homes.SEEN_ONLY:
			continue
		var x0 := h.parts[k + 1]
		var x1 := h.parts[k + 2]
		var z0 := h.parts[k + 5]
		var z1 := h.parts[k + 6]
		_box_of(h, Vector2(x0 + x1, z0 + z1) * 0.5, (x1 - x0) * 0.5, (z1 - z0) * 0.5, h.y + h.parts[k + 3], h.y + h.parts[k + 4])
		if what == Rooms.FLOOR:
			_paves(ob_x.size() - 1, absf(h.c) * (x1 - x0) * 0.5 + absf(h.s) * (z1 - z0) * 0.5, absf(h.s) * (x1 - x0) * 0.5 + absf(h.c) * (z1 - z0) * 0.5)
	if not h.flat:
		h.door_ob[Homes.DOOR] = ob_x.size()
		_box_of(h, Vector2(h.door.x, -h.hz + Homes.WALL * 0.5), h.door.y, 0.05, h.y, h.y + h.door.z)
	if not h.garage.is_empty():
		h.door_ob[Homes.GARAGE] = ob_x.size()
		_box_of(h, Vector2(h.roll.x, h.garage[2] - Homes.THIN * 0.5), h.roll.y, 0.05, h.y + h.garage[4], h.y + h.garage[4] + h.roll.z)
	var ex := h.hx + h.hz + 12.0
	for cz in range(int((h.z - ex + HALF) / CELL), int((h.z + ex + HALF) / CELL) + 1):
		for cx in range(int((h.x - ex + HALF) / CELL), int((h.x + ex + HALF) / CELL) + 1):
			var c := cz * CELLS + cx
			if not _home_cells.has(c):
				_home_cells[c] = PackedInt32Array()
			_home_cells[c].append(h.n)


func _box_of(h: Homes.Home, at: Vector2, hx: float, hz: float, y0: float, y1: float) -> void:
	put_box(Vector2(h.x + at.x * h.c - at.y * h.s, h.z + at.x * h.s + at.y * h.c), Vector2(h.c, h.s), hx, hz, y0, y1)


## Something solid that is drawn elsewhere. `way` is the cosine and the sine of how it is turned.
func put_box(at: Vector2, way: Vector2, hx: float, hz: float, y0: float, y1: float) -> void:
	ob_kind.append(OB_ROOM)
	ob_x.append(at.x)
	ob_z.append(at.y)
	ob_hx.append(hx)
	ob_hz.append(hz)
	ob_c.append(way.x)
	ob_s.append(way.y)
	ob_y0.append(y0)
	ob_y1.append(y1)
	ob_look.append(0)
	_index(ob_x.size() - 1)


## The home somebody is in, its garage included, or null.
func home_at(p: Vector3) -> Homes.Home:
	for n: int in _home_cells.get(_cell(p.x, p.z), PackedInt32Array()):
		if homes[n].holds(p) or homes[n].in_garage(p):
			return homes[n]
	return null


## The home a box of the island belongs to that is only there for drawing.
func home_of(o: int) -> Homes.Home:
	return _hollow.get(o)


func homes_near(x: float, z: float) -> PackedInt32Array:
	return _home_cells.get(_cell(x, z), PackedInt32Array())


func room_plan(r: int) -> Rooms.Plan:
	var o := room_ob[r]
	return Rooms.of(ob_look[o] & 15, ob_hx[o], ob_hz[o], (ob_look[o] >> 16) & 255)


## A box of a room, given in the directions of its building.
func _put(kind: int, r: int, at: Vector2, hx: float, hz: float, y0: float, y1: float) -> void:
	var b := room_ob[r]
	var o := ob_x.size()
	ob_kind.append(kind)
	ob_x.append(ob_x[b] + at.x * ob_c[b] - at.y * ob_s[b])
	ob_z.append(ob_z[b] + at.x * ob_s[b] + at.y * ob_c[b])
	ob_hx.append(hx)
	ob_hz.append(hz)
	ob_c.append(ob_c[b])
	ob_s.append(ob_s[b])
	ob_y0.append(y0)
	ob_y1.append(y1)
	ob_look.append(0)
	_index(o)


## A place in a building, from its own directions and its floor to those of the island.
func in_room(r: int, p: Vector3) -> Vector3:
	var o := room_ob[r]
	return Vector3(ob_x[o] + p.x * ob_c[o] - p.z * ob_s[o], room_y[r] + p.y, ob_z[o] + p.x * ob_s[o] + p.z * ob_c[o])


## And back.
func to_room(r: int, p: Vector3) -> Vector3:
	var o := room_ob[r]
	var dx := p.x - ob_x[o]
	var dz := p.z - ob_z[o]
	return Vector3(dx * ob_c[o] + dz * ob_s[o], p.y - room_y[r], dz * ob_c[o] - dx * ob_s[o])


func rooms_near(x: float, z: float) -> PackedInt32Array:
	return _room_cells.get(_cell(x, z), PackedInt32Array())


## What kind of store has its till within `reach`, or -1.
func store_at(p: Vector3, reach: float) -> int:
	var best := -1
	for style: int in tills:
		for q: Vector3 in tills[style]:
			var d := q.distance_to(p)
			if d < reach:
				reach = d
				best = style
	return best


## The room somebody stands in, or -1.
func room_at(p: Vector3) -> int:
	for r in rooms_near(p.x, p.z):
		var q := to_room(r, p)
		var o := room_ob[r]
		if _room_in[r].has_point(Vector2(q.x, q.z)) and q.y > -0.6 and q.y < Rooms.high(ob_look[o] & 15):
			return r
	return -1


## The middle of as much of a room as has a roof, in its own directions.
func room_middle(r: int) -> Vector2:
	return _room_in[r].get_center()


## The rooms of one kind.
func rooms_of(style: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	for r in room_ob.size():
		if ob_look[room_ob[r]] & 15 == style:
			out.append(r)
	return out


## Which way somebody looks who looks along `yaw` in the directions of a room.
func room_yaw(r: int, yaw := 0.0) -> float:
	var o := room_ob[r]
	return wrapf(yaw - atan2(ob_s[o], ob_c[o]), -PI, PI)


## What a pane is, see Rooms.
func pane_kind(n: int) -> int:
	return _pane_kind[n]


## Whether that is in the evidence room of a police station.
func behind_lock(r: int, p: Vector3) -> bool:
	var by := room_plan(r)
	if by.lock == Vector2.ZERO or room_at(p) != r:
		return false
	var at := to_room(r, p)
	var x := at.x * signf(by.evidence.x)
	return at.z > by.lock.y + 0.05 and x > -2.5 and x < Rooms.YARD_AT


## Just outside the door of a room, and just inside it.
func room_door(r: int) -> PackedVector3Array:
	var o := room_ob[r]
	var x := room_plan(r).door
	return PackedVector3Array([in_room(r, Vector3(x, 0.0, -ob_hz[o] - 1.0)), in_room(r, Vector3(x, 0.0, -ob_hz[o] + 1.1))])


## Something that is not always in the way: a door that opens, for one.
func lift_box(o: int, y0: float, y1: float) -> void:
	ob_y0[o] = y0
	ob_y1[o] = y1


## A pane that is broken lies where nobody can touch it.
func break_pane(n: int, gone: bool) -> void:
	var o := pane_ob[n]
	ob_y0[o] = _pane_y[n * 2] - (1000.0 if gone else 0.0)
	ob_y1[o] = _pane_y[n * 2 + 1] - (1000.0 if gone else 0.0)


func pane_whole(n: int) -> bool:
	return ob_y1[pane_ob[n]] > -500.0


func mend_all() -> void:
	for n in pane_ob.size():
		break_pane(n, false)


## The whole panes a straight line goes through, and how far along: [pane, metres] each.
func panes_on(from: Vector3, dir: Vector3, reach: float) -> Array:
	var out := []
	for r in room_ob.size():
		var o := room_ob[r]
		var to := Vector2(ob_x[o] - from.x, ob_z[o] - from.z)
		var flat := Vector2(dir.x, dir.z)
		var t := clampf(to.dot(flat) / maxf(flat.length_squared(), 1e-6), 0.0, reach)
		if to.distance_squared_to(flat * t) > (ob_hx[o] + ob_hz[o]) * (ob_hx[o] + ob_hz[o]):
			continue
		for n in range(room_panes[r], room_panes[r + 1]):
			var d := _ray_box(pane_ob[n], from, dir)
			if d < reach:
				out.append([n, d])
	return out


## The whole panes within `reach` of a place.
func panes_near(p: Vector3, reach: float) -> PackedInt32Array:
	var out := PackedInt32Array()
	for r in rooms_near(p.x, p.z):
		for n in range(room_panes[r], room_panes[r + 1]):
			if pane_whole(n):
				var o := pane_ob[n]
				var dx := p.x - ob_x[o]
				var dz := p.z - ob_z[o]
				var ox := maxf(absf(dx * ob_c[o] + dz * ob_s[o]) - ob_hx[o], 0.0)
				var oz := maxf(absf(dz * ob_c[o] - dx * ob_s[o]) - ob_hz[o], 0.0)
				var oy := maxf(maxf(ob_y0[o] - p.y, p.y - ob_y1[o]), 0.0)
				if ox * ox + oz * oz + oy * oy < reach * reach:
					out.append(n)
	return out


static func _cell(x: float, z: float) -> int:
	return clampi(int((z + HALF) / CELL), 0, CELLS - 1) * CELLS + clampi(int((x + HALF) / CELL), 0, CELLS - 1)


## Wheels stand on its top as on any other ground. `ex` and `ez` are how far it reaches.
func _paves(o: int, ex: float, ez: float) -> void:
	for cz in range(int((ob_z[o] - ez + HALF) / STEP), int((ob_z[o] + ez + HALF) / STEP) + 1):
		for cx in range(int((ob_x[o] - ex + HALF) / STEP), int((ob_x[o] + ex + HALF) / STEP) + 1):
			var c := cz * M + cx
			_has_floor[c] = 1
			if not _floors.has(c):
				_floors[c] = PackedInt32Array()
			_floors[c].append(o)


func _index(o: int) -> void:
	if ob_kind[o] == OB_BEACH and ob_look[o] & 15 == Sands.LOT:
		return
	var ex := absf(ob_c[o]) * ob_hx[o] + absf(ob_s[o]) * ob_hz[o]
	var ez := absf(ob_s[o]) * ob_hx[o] + absf(ob_c[o]) * ob_hz[o]
	for cz in range(maxi(int((ob_z[o] - ez + HALF) / CELL), 0), mini(int((ob_z[o] + ez + HALF) / CELL), CELLS - 1) + 1):
		for cx in range(maxi(int((ob_x[o] - ex + HALF) / CELL), 0), mini(int((ob_x[o] + ex + HALF) / CELL), CELLS - 1) + 1):
			cells[cz * CELLS + cx].append(o)
	if ob_kind[o] == OB_BANK:
		ex += BEHIND
		ez += BEHIND
		for cz in range(int((ob_z[o] - ez + HALF) / STEP), int((ob_z[o] + ez + HALF) / STEP) + 1):
			for cx in range(int((ob_x[o] - ex + HALF) / STEP), int((ob_x[o] + ex + HALF) / STEP) + 1):
				var c := cz * M + cx
				_has_bank[c] = 1
				if not _banks.has(c):
					_banks[c] = PackedInt32Array()
				_banks[c].append(o)
	elif ob_kind[o] == OB_QUAY or ob_kind[o] == OB_DOCK or ob_kind[o] == OB_JUMP and ob_look[o] & 2 == 0:
		if ob_kind[o] == OB_JUMP and ob_look[o] & 1:
			ramps.append(o)
		_paves(o, ex, ez)
		# As HouseKit draws them.
		if ob_kind[o] == OB_QUAY and ob_look[o] >> 4 & 3 == 1 and ob_hx[o] > 5.0:
			var way := Vector2(ob_s[o], -ob_c[o])
			var at := Vector2(ob_x[o], ob_z[o]) + way * ob_hz[o]
			var c := Vector2i(floori(at.x / 32.0), floori(at.y / 32.0))
			if not _ladders.has(c):
				_ladders[c] = PackedInt32Array()
			_ladders[c].append(ladders.size())
			ladders.append(Vector4(at.x, ob_y1[o], at.y, way.angle()))


## The ladder one can get hold of there, as in `ladders`, or -1.
func ladder_at(p: Vector3) -> int:
	if _ladders.is_empty() or p.y < WATER_Y - 2.5:
		return -1
	for dx: float in [-1.0, 1.0]:
		for dz: float in [-1.0, 1.0]:
			for k: int in _ladders.get(Vector2i(floori((p.x + dx) / 32.0), floori((p.z + dz) / 32.0)), PackedInt32Array()):
				var l := ladders[k]
				if p.y < l.y + 0.1 and absf(p.x - l.x) < 1.2 and absf(p.z - l.z) < 1.2:
					var way := Vector2.from_angle(l.w)
					var off := Vector2(p.x - l.x, p.z - l.z)
					if absf(off.dot(way.orthogonal())) < 0.75 and off.dot(way) > -0.5 and off.dot(way) < 1.0:
						return k
	return -1


## A road is as wide as it is round its ends too, for where two meet at an angle the outside
## of that bend belongs to them. But where a side street comes to a road that goes straight
## on, that round end would stick out on its far side. So only the two roads on either side
## of about half a turn or more keep theirs, and the others end at the line along which these
## two run. For each road at its beginning and its end: which way it lies from that line, or
## nothing.
func _flat_ends() -> PackedVector2Array:
	var flat := PackedVector2Array()
	flat.resize(edge_a.size() * 2)
	var at: Array[PackedInt32Array] = []
	at.resize(node_x.size())
	for e in edge_a.size():
		at[edge_a[e]].append(e * 2)
		at[edge_b[e]].append(e * 2 + 1)
	for ends in at:
		if ends.size() < 3:
			continue
		var turned: Array[Vector2] = []
		for c in ends:
			var p := edge_first[c >> 1] if c & 1 == 0 else edge_first[(c >> 1) + 1] - 1
			var q := p + 1 if c & 1 == 0 else p - 1
			turned.append(Vector2(atan2(pt_z[q] - pt_z[p], pt_x[q] - pt_x[p]), c))
		turned.sort()
		var main := -1
		for k in turned.size():
			flat[int(turned[k].y)] = Vector2.from_angle(turned[k].x)
			if fposmod(turned[(k + 1) % turned.size()].x - turned[k].x, TAU) > PI - 0.02:
				main = k
		if main < 0:
			continue
		var a := turned[main]
		var b := turned[(main + 1) % turned.size()]
		var along := (Vector2.from_angle(a.x) - Vector2.from_angle(b.x)).normalized()
		for t in turned:
			var side := Vector2(-along.y, along.x)
			if side.dot(Vector2.from_angle(t.x)) < 0.0:
				side = -side
			flat[int(t.y)] = side
		flat[int(a.y)] = Vector2.ZERO
		flat[int(b.y)] = Vector2.ZERO
	return flat


## How far a place is beyond the line where this piece of road ends because another one goes
## on there; much less than 0 if it has no such end.
func past_end(s: int, x: float, z: float) -> float:
	var out := -1e9
	if _sflat[s] & 1 != 0:
		var way := _sway[s * 2]
		out = -((x - _sx[s]) * way.x + (z - _sz[s]) * way.y)
	if _sflat[s] & 2 != 0:
		var way := _sway[s * 2 + 1]
		out = maxf(out, -((x - _sx[s] - _sdx[s]) * way.x + (z - _sz[s] - _sdz[s]) * way.y))
	return out


func _index_roads() -> void:
	var flat := _flat_ends()
	var ways := PackedInt32Array()
	ways.resize(node_x.size())
	_sdirt.resize(edge_a.size() * 2)
	for e in edge_a.size():
		_sdirt[e] = int(edge_cls[e] == TRACK)
		ways[edge_a[e]] += 1
		ways[edge_b[e]] += 1
		for p in range(edge_first[e], edge_first[e + 1] - 1):
			_piece(e, p, p + 1, ROAD_HALF[edge_cls[e]], ROAD_WALK[edge_cls[e]], pt_deck[p])
			if p == edge_first[e] and flat[e * 2] != Vector2.ZERO:
				_sflat[-1] = 1
				_sway[-2] = flat[e * 2]
			if p == edge_first[e + 1] - 2 and flat[e * 2 + 1] != Vector2.ZERO:
				_sflat[-1] |= 2
				_sway[-1] = flat[e * 2 + 1]
	for e in edge_a.size():
		if edge_cls[e] == STREET or edge_cls[e] == LANE:
			for p: int in [edge_first[e], edge_first[e + 1] - 1]:
				if ways[edge_a[e] if p == edge_first[e] else edge_b[e]] == 1:
					_piece(e, p, p, BULB, ROAD_WALK[edge_cls[e]], 0)
	# Which pieces matter in which square: first how many, then where.
	var count := PackedInt32Array()
	count.resize(M * M + 1)
	var spans := PackedInt32Array()
	_near_big.resize(CELLS * CELLS)
	for s in seg_edge.size():
		if _sdeck[s] == 1 or edge_cls[seg_edge[s]] <= RAMP:
			var far := _sout[s] + 15.0 # as far as a crown reaches
			for j in range(maxi(int((minf(_sz[s], _sz[s] + _sdz[s]) - far + HALF) / CELL), 0), mini(int((maxf(_sz[s], _sz[s] + _sdz[s]) + far + HALF) / CELL), CELLS - 1) + 1):
				for i in range(maxi(int((minf(_sx[s], _sx[s] + _sdx[s]) - far + HALF) / CELL), 0), mini(int((maxf(_sx[s], _sx[s] + _sdx[s]) + far + HALF) / CELL), CELLS - 1) + 1):
					_near_big[j * CELLS + i] = 1
		var reach := _sout[s] + (VERGE if _sdeck[s] == 0 else 1.0)
		var i0 := clampi(int((minf(_sx[s], _sx[s] + _sdx[s]) - reach + HALF) / STEP), 0, M - 1)
		var i1 := clampi(int((maxf(_sx[s], _sx[s] + _sdx[s]) + reach + HALF) / STEP), 0, M - 1)
		var j0 := clampi(int((minf(_sz[s], _sz[s] + _sdz[s]) - reach + HALF) / STEP), 0, M - 1)
		var j1 := clampi(int((maxf(_sz[s], _sz[s] + _sdz[s]) + reach + HALF) / STEP), 0, M - 1)
		spans.append_array([i0, i1, j0, j1])
		for j in range(j0, j1 + 1):
			for i in range(i0, i1 + 1):
				count[j * M + i] += 1
	_first.resize(M * M + 1)
	_top.resize(M * M)
	_has_deck.resize(M * M)
	var total := 0
	for c in M * M:
		_first[c] = total
		total += count[c]
		var k := c / M * N + c % M
		_top[c] = maxf(maxf(h[k], h[k + 1]), maxf(h[k + N], h[k + N + 1])) + KERB
	for n in fine_top.size():
		_top[fine_cell[n]] = maxf(_top[fine_cell[n]], fine_top[n] + KERB)
	_first[M * M] = total
	_segs.resize(total)
	var at := _first.duplicate()
	for s in seg_edge.size():
		var most := maxf(_sy[s], _sy[s] + _sdy[s]) + KERB
		for j in range(spans[s * 4 + 2], spans[s * 4 + 3] + 1):
			for i in range(spans[s * 4], spans[s * 4 + 1] + 1):
				var c := j * M + i
				_segs[at[c]] = s
				at[c] += 1
				_top[c] = maxf(_top[c], most)
				if _sdeck[s] == 1:
					_has_deck[c] = 1


func _piece(e: int, p: int, q: int, half: float, walk: float, deck: int) -> void:
	seg_edge.append(e)
	_sroad.append(e if p != q else edge_a.size() + e)
	var dx := pt_x[q] - pt_x[p]
	var dz := pt_z[q] - pt_z[p]
	_sx.append(pt_x[p])
	_sz.append(pt_z[p])
	_sdx.append(dx)
	_sdz.append(dz)
	_sinv.append(1.0 / maxf(dx * dx + dz * dz, 0.0001))
	_sy.append(pt_y[p])
	_sdy.append(pt_y[q] - pt_y[p])
	_sbank.append(pt_bank[p])
	_sdbank.append(pt_bank[q] - pt_bank[p])
	_shalf.append(half)
	_sout.append(half + walk)
	_sdeck.append(deck)
	_sflat.append(0)
	_sway.append(Vector2.ZERO)
	_sway.append(Vector2.ZERO)


func index_rivers() -> void:
	_has_river.resize(M * M)
	_has_river.fill(0)
	_rivers.clear()
	for n in river_first.size() - 1:
		for p in range(river_first[n], river_first[n + 1] - 1):
			var far := maxf(river_half[p], river_half[p + 1]) + RIVERSIDE
			for j in range(maxi(int((minf(river_z[p], river_z[p + 1]) - far + HALF) / STEP), 0), mini(int((maxf(river_z[p], river_z[p + 1]) + far + HALF) / STEP), M - 1) + 1):
				for i in range(maxi(int((minf(river_x[p], river_x[p + 1]) - far + HALF) / STEP), 0), mini(int((maxf(river_x[p], river_x[p + 1]) + far + HALF) / STEP), M - 1) + 1):
					var c := j * M + i
					if _has_river[c] == 0:
						_has_river[c] = 1
						_rivers[c] = PackedInt32Array()
					_rivers[c].append(p)


## The river next to a place: how high its water is there, how far it is to its middle, and
## how wide the water is from there. Where none is near that is 1e9 away.
func river_at(x: float, z: float) -> Vector3:
	var out := Vector3(-1e9, 1e9, 0.0)
	var c := clampi(int((z + HALF) / STEP), 0, M - 1) * M + clampi(int((x + HALF) / STEP), 0, M - 1)
	if _has_river[c] == 0:
		return out
	var best := 1e9
	for p: int in _rivers[c]:
		var ax := river_x[p]
		var az := river_z[p]
		var dx := river_x[p + 1] - ax
		var dz := river_z[p + 1] - az
		var t := clampf(((x - ax) * dx + (z - az) * dz) / maxf(dx * dx + dz * dz, 0.01), 0.0, 1.0)
		var ox := x - ax - dx * t
		var oz := z - az - dz * t
		var half := lerpf(river_half[p], river_half[p + 1], t)
		var off := sqrt(ox * ox + oz * oz)
		if off - half < best:
			best = off - half
			out = Vector3(lerpf(river_y[p], river_y[p + 1], t), off, half)
	return out


## How far a place is from the edge of the sea, less than 0 in the water, up to 60 m.
func coast_at(x: float, z: float) -> float:
	if coast.is_empty():
		return 60.0
	var gx := clampf((x + HALF) / STEP, 0.0, M - 0.001)
	var gz := clampf((z + HALF) / STEP, 0.0, M - 0.001)
	var k := int(gz) * N + int(gx)
	var fx := gx - int(gx)
	return (lerpf(lerpf(coast[k], coast[k + 1], fx), lerpf(coast[k + N], coast[k + N + 1], fx), gz - int(gz)) - 127.0) * 0.5


static func _square_of(x: float, z: float) -> int:
	return clampi(int((z + HALF) / STEP), 0, M - 1) * M + clampi(int((x + HALF) / STEP), 0, M - 1)


## How far its bed reaches from the middle, where the water does so far: see tools/world/beds.gd.
static func bed_half(water: float) -> float:
	return maxf(water + 2.5, 2.9)


## Whether a place is in the bed of a river or no further than that from it.
func by_river(x: float, z: float, more: float) -> bool:
	var r := river_at(x, z)
	return r.y < bed_half(r.z) + more


## How deep the water of a river is over ground that is `y` high, or 0.
func wades(x: float, z: float, y: float) -> float:
	if _has_river[clampi(int((z + HALF) / STEP), 0, M - 1) * M + clampi(int((x + HALF) / STEP), 0, M - 1)] == 0:
		return 0.0
	var r := river_at(x, z)
	return maxf(r.x - y, 0.0) if r.y < r.z + 0.3 and r.x - y < 2.0 else 0.0


## How deep one is in the water there with one's feet `y` high, be it the sea or a river.
func deep_at(x: float, z: float, y: float) -> float:
	var deep := maxf(WATER_Y - y, wades(x, z, y))
	return deep if deep > 0.0 and look(x, z, y + 0.5).y == WATER else 0.0


## Where something light comes to lie that falls down there: on the ground, or on the water.
func rests_at(x: float, z: float, y := 1e9) -> float:
	var g := ground(x, z, y)
	return g.x if g.y != WATER else maxf(WATER_Y, g.x + wades(x, z, g.x))


## Railings, walls beside a road and hedges are not level: they run along with what they
## stand on. Their box holds all of that. What this says is how high the top is in the
## middle, and how many metres it rises from one end to the other. What holds back the
## earth is walked upon, so that its box is as high as its lower end, and so is a ramp.
func line_of(o: int) -> Vector2:
	var up := (ob_look[o] >> 16) / 64.0
	if ob_kind[o] == OB_BANK or ob_kind[o] == OB_JUMP:
		return Vector2(ob_y1[o] + absf(up) * 0.5 + (ob_look[o] >> 10 & 63) / 1024.0, up)
	return Vector2(ob_y1[o] - absf(up) * 0.5 + (ob_look[o] >> 10 & 63) / 1024.0 * float(ob_kind[o] != OB_HEDGE), up)


# ------------------------------------------------------------ the ground

## How high the earth lies behind a wall that holds it back, or -1e9 where there is none.
## By the wall it is level with its top. Where the hillside, which is `hill` high here,
## comes out of that, the one curves into the other.
func bank_top(x: float, z: float, hill: float) -> float:
	var c := clampi(int((z + HALF) / STEP), 0, M - 1) * M + clampi(int((x + HALF) / STEP), 0, M - 1)
	var best := -1e9
	if _has_bank[c] == 0:
		return best
	for o: int in _banks[c]:
		var dx := x - ob_x[o]
		var dz := z - ob_z[o]
		var along := dx * ob_c[o] + dz * ob_s[o]
		var back := dz * ob_c[o] - dx * ob_s[o]
		if absf(along) <= ob_hx[o] and back >= -ob_hz[o] and back < ob_hz[o] + BEHIND and ob_y1[o] > -500.0:
			var line := line_of(o)
			var top := line.x + line.y * along / (ob_hx[o] * 2.0)
			var lift := maxf(ROUND - absf(hill - top), 0.0)
			lift *= lift / (4.0 * ROUND)
			if back > ob_hz[o]:
				lift *= 1.0 - smoothstep(0.0, BEHIND, back - ob_hz[o])
				top = hill
			best = maxf(best, maxf(hill, top) + lift)
	return best


## The lie of the land, without roads.
func land_y(x: float, z: float) -> float:
	var gx := clampf((x + HALF) / STEP, 0.0, M - 0.001)
	var gz := clampf((z + HALF) / STEP, 0.0, M - 0.001)
	var i := int(gx)
	var j := int(gz)
	if _fine_of[j * M + i] >= 0:
		return _fine_y(_fine_of[j * M + i], gx - i, gz - j)
	var k := j * N + i
	var fx := gx - i
	return lerpf(lerpf(h[k], h[k + 1], fx), lerpf(h[k + N], h[k + N + 1], fx), gz - j)


## The same in a square where somebody has built; u and v go from 0 to 1 across it.
func _fine_y(n: int, u: float, v: float) -> float:
	var a := mini(int(u * 4.0), 3)
	var b := mini(int(v * 4.0), 3)
	var k := n * 25 + b * 5 + a
	u = u * 4.0 - a
	return lerpf(lerpf(fine_h[k], fine_h[k + 1], u), lerpf(fine_h[k + 5], fine_h[k + 6], u), v * 4.0 - b)


## x is how high the ground is, y what it is made of. Where one road passes above
## another, or a wall holds back the earth, `y` says from how high one is looking down.
func ground(x: float, z: float, y := 1e9) -> Vector2:
	var l := look(x, z, y)
	return Vector2(l.x + l.z, l.y)


## The highest quay, dock or floor of a store under a place that is not above `y`, or -1e9.
func floor_under(x: float, z: float, y: float) -> float:
	var best := -1e9
	for o: int in _floors.get(clampi(int((z + HALF) / STEP), 0, M - 1) * M + clampi(int((x + HALF) / STEP), 0, M - 1), PackedInt32Array()):
		var top := ob_y1[o]
		var dx := x - ob_x[o]
		var dz := z - ob_z[o]
		if ob_kind[o] == OB_JUMP:
			var line := line_of(o)
			top = line.x + line.y * (dx * ob_c[o] + dz * ob_s[o]) / (ob_hx[o] * 2.0)
		if top <= best or top - 0.3 > y:
			continue
		if absf(dx * ob_c[o] + dz * ob_s[o]) <= ob_hx[o] and absf(dz * ob_c[o] - dx * ob_s[o]) <= ob_hz[o]:
			best = top
	return best


## The same with the height of the kerb apart, in z: wheels roll over that. `bare` leaves
## out quays, docks and floors.
func look(x: float, z: float, y := 1e9, bare := false) -> Vector3:
	var gx := clampf((x + HALF) / STEP, 0.0, M - 0.001)
	var gz := clampf((z + HALF) / STEP, 0.0, M - 0.001)
	var i := int(gx)
	var j := int(gz)
	var c := j * M + i
	if _has_floor[c] == 1 and not bare:
		var top := floor_under(x, z, y)
		if top > -1e8:
			var under := look(x, z, y, true)
			return under if under.x + under.z > top else Vector3(top, PAVING, 0.0)
	var out := 0.0
	var verge := VERGE
	if _fine_of[c] >= 0:
		out = _fine_y(_fine_of[c], gx - i, gz - j)
		verge = 2.0 # there it comes level with the road by itself
	else:
		var k := j * N + i
		var fx := gx - i
		out = lerpf(lerpf(h[k], h[k + 1], fx), lerpf(h[k + N], h[k + N + 1], fx), gz - j)
	var from := _first[c]
	var to := _first[c + 1]
	if from == to:
		if out < WATER_Y - 0.05 or _has_river[c] == 1 and wades(x, z, out) > WET:
			return Vector3(out, WATER, 0.0)
		return Vector3(out, KIND_OF[use[c]] if _has_lot[c] == 0 else _soil(c, x, z), 0.0)
	var on_road := false
	var on_walk := false
	var dirt := false
	var most := 0.0 ## how much of a road's height counts, 0 .. 1
	var sum := 0.0
	var weight := 0.0
	var kerbs := 0.0
	var deck := -1e9 ## and the same for bridges
	var deck_sum := 0.0
	var deck_weight := 0.0
	var deck_most := 0.0
	var deck_kerb := 0.0
	var on_deck := false ## on the roadway of one of them, where no pavement of another counts
	var road := -1
	var d2 := 1e9 ## of the nearest piece of this road
	var ry := 0.0
	var half := 0.0
	var edge_out := 0.0
	var is_deck := false
	var beyond := false ## past the end of this road, where another goes on
	for n in range(from, to + 1):
		var s := _segs[n] if n < to else -1
		var r := _sroad[s] if s >= 0 else -2
		if r != road:
			if d2 < 1e8:
				if is_deck:
					if d2 < edge_out * edge_out and y > ry - UNDER and ry > deck - 2.5 and not beyond:
						if ry > deck + 2.5: # another one, above
							deck_sum = 0.0
							deck_weight = 0.0
							deck_most = 0.0
							on_deck = false
						on_deck = on_deck or d2 < half * half
						var w := 1.0 / (d2 * d2 * d2 + 40.0)
						deck = maxf(deck, ry)
						deck_sum += ry * w
						deck_weight += w
						if w > deck_most:
							deck_most = w
							deck_kerb = 0.0 if d2 < half * half else KERB
				else:
					var d := sqrt(d2)
					if beyond:
						pass
					elif d < half:
						on_road = true
						dirt = _sdirt[road] == 1
					elif d < edge_out:
						on_walk = true
					var f := 1.0 if d < edge_out + 0.4 else 1.0 - (d - edge_out - 0.4) / (verge - 0.4)
					if f > 0.0:
						var w := f / (d2 * d2 * d2 + 40.0)
						sum += ry * w
						weight += w
						if edge_out > half and not beyond:
							kerbs += w
						most = maxf(most, f)
			road = r
			d2 = 1e9
			if s < 0:
				break
		var px := x - _sx[s]
		var pz := z - _sz[s]
		var dx := _sdx[s]
		var dz := _sdz[s]
		var t := clampf((px * dx + pz * dz) * _sinv[s], 0.0, 1.0)
		px -= dx * t
		pz -= dz * t
		var q := px * px + pz * pz
		if q < d2:
			var so := _sout[s]
			if q > (so + VERGE) * (so + VERGE):
				continue
			d2 = q
			ry = _sy[s] + _sdy[s] * t
			var lean := _sbank[s] + _sdbank[s] * t
			if lean != 0.0:
				ry -= lean * clampf((dx * pz - dz * px) * sqrt(_sinv[s]), -so, so)
			half = _shalf[s]
			edge_out = so
			is_deck = _sdeck[s] == 1
			beyond = _sflat[s] != 0 and past_end(s, x, z) > 0.0
	if weight > 0.0:
		most = most * most * (3.0 - 2.0 * most)
		out = lerpf(out, sum / weight, most)
		kerbs /= weight
	if _has_bank[c] == 1 and not on_road and not on_walk and deck_weight == 0.0:
		var top := bank_top(x, z, out)
		if top > out and y > top - 0.2:
			return Vector3(top, KIND_OF[use[c]], 0.0)
	if deck_weight > 0.0:
		if on_deck:
			deck_kerb = 0.0
		var level := deck_sum / deck_weight
		if weight > 0.0 and most > 0.99 and absf(sum / weight - level) < 1.5: # where a bridge begins
			level = (deck_sum + sum) / (deck_weight + weight)
			return Vector3(level, ROAD, 0.0 if on_road else deck_kerb)
		if level > out - 0.6 or not on_road and not on_walk:
			return Vector3(level, ROAD, deck_kerb)
	if on_road:
		return Vector3(out, DIRT if dirt else ROAD, 0.0)
	if on_walk:
		return Vector3(out, PAVING, KERB)
	if out < WATER_Y - 0.05 or _has_river[c] == 1 and wades(x, z, out) > WET:
		return Vector3(out, WATER, 0.0)
	return Vector3(out, KIND_OF[use[c]] if _has_lot[c] == 0 else _soil(c, x, z), KERB * most * kerbs)


const KIND_OF: Array[int] = [SAND, SAND, GRASS, GRASS, GRASS, GRASS, GRASS, GRASS, GRASS, GRASS, GRASS, LOT, LOT, LOT, DIRT, GRASS, GRASS, GRASS, GRASS, LOT, LOT, LOT, DIRT]


func ground_y(x: float, z: float, y := 1e9) -> float:
	return ground(x, z, y).x


func use_at(x: float, z: float) -> int:
	return use[clampi(int((z + HALF) / STEP), 0, M - 1) * M + clampi(int((x + HALF) / STEP), 0, M - 1)]


## What kinds of people one meets there, see Outfit: suits between the towers, hard hats at the
## docks, cowboy hats in the country, and half and half in the small towns by the sea.
func folk_at(x: float, z: float) -> int:
	match use_at(x, z):
		CITY, PLAZA:
			return Outfit.CITY
		YARD, APRON, TAXIWAY:
			return Outfit.WORK
	for q: Array in names:
		if q[4] and Vector2(x - q[1], z - q[2]).length_squared() < q[3] * q[3]:
			for k in 12:
				if use_at(q[1] + cos(TAU * k / 12.0) * 620.0, q[2] + sin(TAU * k / 12.0) * 620.0) == SEA:
					return Outfit.COUNTRY | Outfit.TOWN
			return Outfit.COUNTRY
	return Outfit.TOWN if z > 700.0 else Outfit.COUNTRY


## How far it is from here to the edge of the nearest road and its pavement, less than
## 0 on it. No more than about VERGE is ever told.
func road_room(x: float, z: float) -> float:
	var c := clampi(int((z + HALF) / STEP), 0, M - 1) * M + clampi(int((x + HALF) / STEP), 0, M - 1)
	var best := VERGE
	for n in range(_first[c], _first[c + 1]):
		var s := _segs[n]
		var px := x - _sx[s]
		var pz := z - _sz[s]
		var t := clampf((px * _sdx[s] + pz * _sdz[s]) * _sinv[s], 0.0, 1.0)
		best = minf(best, Vector2(px - _sdx[s] * t, pz - _sdz[s] * t).length() - _sout[s])
	return best


## The road under or nearest to a place, if there is one within a few metres: the edge.
func road_at(x: float, z: float) -> int:
	var c := clampi(int((z + HALF) / STEP), 0, M - 1) * M + clampi(int((x + HALF) / STEP), 0, M - 1)
	var best := 1e9
	var edge := -1
	for n in range(_first[c], _first[c + 1]):
		var s := _segs[n]
		var px := x - _sx[s]
		var pz := z - _sz[s]
		var t := clampf((px * _sdx[s] + pz * _sdz[s]) * _sinv[s], 0.0, 1.0)
		var d := Vector2(px - _sdx[s] * t, pz - _sdz[s] * t).length() - _sout[s]
		if d < best:
			best = d
			edge = seg_edge[s]
	return edge


## Whether a post that tall with its foot there, whose arm reaches out that way, would come
## up through a road that lies higher, such as a freeway or its ramp, or stand on one. `e` is
## the road it belongs to, or -1 if it may not stand on any.
func post_blocked(e: int, foot: Vector3, dir: Vector2, tall: float, arm: float) -> bool:
	var c := clampi(int((foot.z + HALF) / STEP), 0, M - 1) * M + clampi(int((foot.x + HALF) / STEP), 0, M - 1)
	for n in range(_first[c], _first[c + 1]):
		var s := _segs[n]
		var other := seg_edge[s]
		if other == e:
			continue
		for part: float in [0.0, 0.5, 1.0]:
			var px := foot.x + dir.x * arm * part - _sx[s]
			var pz := foot.z + dir.y * arm * part - _sz[s]
			var t := clampf((px * _sdx[s] + pz * _sdz[s]) * _sinv[s], 0.0, 1.0)
			var up := _sy[s] + _sdy[s] * t - foot.y
			var off := Vector2(px - _sdx[s] * t, pz - _sdz[s] * t).length()
			if up > 1.0 and up < tall + 1.5 and off < _sout[s] + 0.6: # a bridge is over a meter thick
				return true
			if part == 0.0 and absf(up) <= 1.0 and off < ROAD_HALF[edge_cls[other]] + 0.15:
				return true
	return false


func place_name(x: float, z: float) -> String:
	var best := ""
	var least := 1.0
	for n: Array in names:
		var d: float = Vector2(x - n[1], z - n[2]).length() / n[3]
		if d < least:
			least = d
			best = n[0]
	return best


# ------------------------------------------------------------ trees

## The trees in a square of 32 m, five numbers for each: x, z, its foot, its height and
## its kind. Pure, so that threads can ask for the same square at once.
func trees_in(c: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	if c < 0 or c >= CELLS * CELLS:
		return out
	for t in _planted[c]:
		var kind := tree_kind[t]
		_add_tree(out, c, tree_x[t], tree_z[t], ground(tree_x[t], tree_z[t], -1e9).x, (hash(t) & 0xFF) / 255.0, kind)
	var cx := (c % CELLS) * CELL - HALF
	var cz := (c / CELLS) * CELL - HALF
	for q in 14:
		var r := hash(c * 14 + q)
		var x := cx + (r & 0x3FF) * CELL / 1024.0
		var z := cz + ((r >> 10) & 0x3FF) * CELL / 1024.0
		var u := use_at(x, z)
		var chance: float = WILD[u]
		if chance == 0.0 or q * 0.0714 > chance or road_room(x, z) < 3.0:
			continue
		var g := ground(x, z, -1e9)
		if g.x < WATER_Y + 1.6 or _has_river[_square_of(x, z)] == 1 and by_river(x, z, 1.5) or in_something(x, z, 1.2) or lot_at(x, z, 1.0) != null or Hideout.keeps_clear(x, z, 1.5):
			continue
		var luck := (r >> 20) & 0xFF
		var kind := T_BUSH
		match u:
			FOREST: # live oaks and sycamores
				kind = T_OAK if luck < 145 else (T_BROAD if luck < 205 else T_BUSH)
			PINES:
				kind = T_PINE if luck < 175 else (T_OAK if luck < 205 else T_BUSH)
			PARK:
				kind = T_BROAD if luck < 95 else (T_OAK if luck < 160 else (T_GUM if luck < 205 else T_BLOSSOM))
			COMMON:
				kind = T_BROAD if luck < 80 else (T_OAK if luck < 135 else (T_GUM if luck < 165 else (T_PALM if luck < 188 else (T_BLOSSOM if luck < 222 else (T_PINE if luck < 240 else T_CYPRESS)))))
			BEACH:
				kind = T_PALM if luck < 130 else T_BUSH
			DRY:
				kind = T_OAK if luck < 120 else T_BUSH
			SAGE:
				kind = T_BUSH if luck < 225 else T_OAK
			SCRUB:
				kind = T_BUSH if luck < 222 else (T_OAK if luck < 246 else T_BOULDER)
			ROCK:
				kind = T_BOULDER if luck < 165 else T_BUSH
		_add_tree(out, c, x, z, g.x, ((hash(r) >> 4) & 0xFF) / 255.0, kind)
	return out


## Where its leaves would hang into a freeway or a bridge there is a bush instead, or nothing.
func _add_tree(out: PackedFloat32Array, c: int, x: float, z: float, foot: float, size: float, kind: int) -> void:
	var tall := lerpf(TREE_LOW[kind], TREE_HIGH[kind], size)
	if _near_big[c] == 1 and _in_big_road(x, z, foot, tall, kind):
		if kind == T_BUSH or road_room(x, z) < 2.0:
			return
		kind = T_BUSH
		tall = lerpf(TREE_LOW[kind], TREE_HIGH[kind], size)
		if _in_big_road(x, z, foot, tall, kind):
			return
	out.append_array([x, z, foot, tall, kind])


## Whether a tree would reach into the room that a freeway, a ramp or any bridge needs, with
## the barriers at its sides and whoever drives there.
func _in_big_road(x: float, z: float, foot: float, tall: float, kind: int) -> bool:
	var r := CROWN[kind] * tall * 1.14 + 0.4
	var low := foot + CROWN_LOW[kind] * tall
	for j in range(maxi(int((z - r + HALF) / STEP), 0), mini(int((z + r + HALF) / STEP), M - 1) + 1):
		for i in range(maxi(int((x - r + HALF) / STEP), 0), mini(int((x + r + HALF) / STEP), M - 1) + 1):
			for n in range(_first[j * M + i], _first[j * M + i + 1]):
				var s := _segs[n]
				if _sdeck[s] == 0 and edge_cls[seg_edge[s]] > RAMP:
					continue
				var px := x - _sx[s]
				var pz := z - _sz[s]
				var t := clampf((px * _sdx[s] + pz * _sdz[s]) * _sinv[s], 0.0, 1.0)
				var y := _sy[s] + _sdy[s] * t
				if foot + tall < y - 1.6 or foot > y + 5.0:
					continue
				var room := _sout[s] + 0.3 + (r if low < y + 5.0 else 0.35) # or only its trunk
				if Vector2(px - _sdx[s] * t, pz - _sdz[s] * t).length_squared() < room * room:
					return true
	return false


## Trees in every 14 places of a square, by use.
const WILD: Array[float] = [0.0, 0.09, 0.15, 0.0, 0.5, 1.0, 0.5, 0.3, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.2, 0.75, 0.3, 0.0, 0.0, 0.0, 0.0, 0.0]


func _trees_here(c: int) -> PackedFloat32Array:
	var t: Variant = _trees.get(c)
	if t == null:
		if _trees.size() > 6000:
			_trees.clear()
		t = trees_in(c)
		_trees[c] = t
	return t


func in_something(x: float, z: float, r: float) -> bool:
	for o in cells[_cell(x, z)]:
		var dx := x - ob_x[o]
		var dz := z - ob_z[o]
		if absf(dx * ob_c[o] + dz * ob_s[o]) < ob_hx[o] + r and absf(dz * ob_c[o] - dx * ob_s[o]) < ob_hz[o] + r:
			return true
	return false


# ------------------------------------------------------------ what is in the way

## Move an upright cylinder out of everything solid between two heights. The threads that
## build the picture have to say that they are not the simulation: two at once would tear
## the list of trees it keeps apart, and with it the whole game.
func push_out(x: float, z: float, r: float, y_lo: float, y_hi: float, in_sim := true) -> Vector2:
	x = clampf(x, -LIMIT, LIMIT)
	z = clampf(z, -LIMIT, LIMIT)
	var x1 := int((x + r + HALF) / CELL)
	var z1 := int((z + r + HALF) / CELL)
	for cz in range(int((z - r + HALF) / CELL), z1 + 1):
		for cx in range(int((x - r + HALF) / CELL), x1 + 1):
			for o in cells[cz * CELLS + cx]:
				if ob_y1[o] <= y_lo or ob_y0[o] >= y_hi:
					continue
				var dx := x - ob_x[o]
				var dz := z - ob_z[o]
				var c := ob_c[o]
				var s := ob_s[o]
				var lx := dx * c + dz * s
				var lz := dz * c - dx * s
				var hx := ob_hx[o]
				var hz := ob_hz[o]
				if absf(lx) >= hx + r or absf(lz) >= hz + r:
					continue
				if ob_kind[o] == OB_JUMP and lx < hx and absf(lz) < hz: # that goes up it, or is on it
					continue
				var qx := clampf(lx, -hx, hx)
				var qz := clampf(lz, -hz, hz)
				var ox := lx - qx
				var oz := lz - qz
				var d2 := ox * ox + oz * oz
				if d2 > 0.0:
					if d2 >= r * r:
						continue
					var k := r / sqrt(d2)
					lx = qx + ox * k
					lz = qz + oz * k
				elif hx - absf(lx) < hz - absf(lz):
					lx = (hx + r) * (1.0 if lx >= 0.0 else -1.0)
				else:
					lz = (hz + r) * (1.0 if lz >= 0.0 else -1.0)
				x = ob_x[o] + lx * c - lz * s
				z = ob_z[o] + lx * s + lz * c
			var t := _trees_here(cz * CELLS + cx) if in_sim else trees_in(cz * CELLS + cx)
			for q in range(0, t.size(), 5):
				var thick := TRUNK[int(t[q + 4])]
				if thick == 0.0 or t[q + 2] + t[q + 3] * 0.7 <= y_lo or t[q + 2] - 0.3 >= y_hi:
					continue
				var dx := x - t[q]
				var dz := z - t[q + 1]
				var d2 := dx * dx + dz * dz
				var most := r + thick
				if d2 < most * most and d2 > 0.0:
					var k := most / sqrt(d2)
					x = t[q] + dx * k
					z = t[q + 1] + dz * k
	return Vector2(x, z)


var _crests := PackedFloat32Array() ## by square of 32 m, once somebody has asked

## The highest top of anything there: over that one flies freely.
func crest(x: float, z: float) -> float:
	if absf(x) > HALF - 1.0 or absf(z) > HALF - 1.0:
		return WATER_Y
	if _crests.is_empty():
		_crests.resize(CELLS * CELLS)
		_crests.fill(NAN)
	var c := _cell(x, z)
	var top := _crests[c]
	if is_nan(top):
		top = WATER_Y
		for o in cells[c]:
			top = maxf(top, ob_y1[o])
		var t := _trees_here(c)
		for q in range(0, t.size(), 5):
			top = maxf(top, t[q + 2] + t[q + 3])
		_crests[c] = top
	return top


## The highest top of anything solid under a circle, no higher than `below`.
func top_under(x: float, z: float, r: float, below: float) -> float:
	var best := -1e9
	for o in cells[_cell(x, z)]:
		var top := ob_y1[o]
		if top <= best or top > below:
			continue
		var dx := x - ob_x[o]
		var dz := z - ob_z[o]
		if absf(dx * ob_c[o] + dz * ob_s[o]) < ob_hx[o] + r and absf(dz * ob_c[o] - dx * ob_s[o]) < ob_hz[o] + r:
			best = top
	return best


## The lowest underside of anything solid over a circle, no lower than `above`.
func bottom_over(x: float, z: float, r: float, above: float) -> float:
	var best := 1e9
	for o in cells[_cell(x, z)]:
		var low := ob_y0[o]
		if low >= best or low < above:
			continue
		var dx := x - ob_x[o]
		var dz := z - ob_z[o]
		if absf(dx * ob_c[o] + dz * ob_s[o]) < ob_hx[o] + r and absf(dz * ob_c[o] - dx * ob_s[o]) < ob_hz[o] + r:
			best = low
	return best


## How far a straight line gets before it meets the ground or anything solid.
func ray(from: Vector3, dir: Vector3, reach: float) -> float:
	var best := reach
	# Square by square along the line, first of 16 m for the ground. Most of them lie
	# well below it.
	var i := int((from.x + HALF) / STEP)
	var j := int((from.z + HALF) / STEP)
	var sx := 1 if dir.x > 0.0 else -1
	var sz := 1 if dir.z > 0.0 else -1
	var ddx := STEP / absf(dir.x) if absf(dir.x) > 1e-6 else 1e9
	var ddz := STEP / absf(dir.z) if absf(dir.z) > 1e-6 else 1e9
	var tx := ((i + (1 if sx > 0 else 0)) * STEP - HALF - from.x) / dir.x if absf(dir.x) > 1e-6 else 1e9
	var tz := ((j + (1 if sz > 0 else 0)) * STEP - HALF - from.z) / dir.z if absf(dir.z) > 1e-6 else 1e9
	var t := 0.0
	while i >= 0 and j >= 0 and i < M and j < M and t < best:
		var leaves := minf(minf(tx, tz), best)
		var c := j * M + i
		if minf(from.y + dir.y * t, from.y + dir.y * leaves) < _top[c]:
			var step := 1.1 if _has_deck[c] == 1 else 2.5
			var a := t
			while a < leaves:
				var b := minf(a + step, leaves)
				var p := from + dir * b
				if p.y < _top[c] and p.y < ground(p.x, p.z, p.y).x:
					var lo := a
					var hi := b
					for k in 6:
						var mid := (lo + hi) * 0.5
						p = from + dir * mid
						if p.y < ground(p.x, p.z, p.y).x:
							hi = mid
						else:
							lo = mid
					best = lo
					break
				a = b
		t = leaves
		if tx < tz:
			tx += ddx
			i += sx
		else:
			tz += ddz
			j += sz
	# And of 32 m for what stands on it.
	i = int((from.x + HALF) / CELL)
	j = int((from.z + HALF) / CELL)
	ddx = CELL / absf(dir.x) if absf(dir.x) > 1e-6 else 1e9
	ddz = CELL / absf(dir.z) if absf(dir.z) > 1e-6 else 1e9
	tx = ((i + (1 if sx > 0 else 0)) * CELL - HALF - from.x) / dir.x if absf(dir.x) > 1e-6 else 1e9
	tz = ((j + (1 if sz > 0 else 0)) * CELL - HALF - from.z) / dir.z if absf(dir.z) > 1e-6 else 1e9
	while i >= 0 and j >= 0 and i < CELLS and j < CELLS:
		for o in cells[j * CELLS + i]:
			var d := _ray_box(o, from, dir)
			if d < best and ob_kind[o] != OB_PANE and (ob_kind[o] != OB_FIELD or not ob_look[o] & 15 in MESH): # one sees and shoots through glass, and through wire
				best = d
		var trees := _trees_here(j * CELLS + i)
		for q in range(0, trees.size(), 5):
			var thick := TRUNK[int(trees[q + 4])]
			if thick == 0.0:
				continue
			# Where the line passes the trunk, seen from above.
			var ox := trees[q] - from.x
			var oz := trees[q + 1] - from.z
			var flat := dir.x * dir.x + dir.z * dir.z
			var near := (ox * dir.x + oz * dir.z) / maxf(flat, 1e-6)
			if near <= 0.0 or near >= best:
				continue
			var ex := ox - dir.x * near
			var ez := oz - dir.z * near
			var y := from.y + dir.y * near - trees[q + 2]
			if ex * ex + ez * ez < thick * thick and y > -0.5 and y < trees[q + 3] * 0.7:
				best = near
		if minf(tx, tz) > best:
			break
		if tx < tz:
			tx += ddx
			i += sx
		else:
			tz += ddz
			j += sz
	return best


## How far a level line gets before it meets something as big as a house.
func wall_ahead(from: Vector3, dir: Vector3, reach: float) -> float:
	var best := reach
	var seen := -1
	for step in range(0, int(reach) + 8, 8):
		var p := from + dir * minf(step, reach)
		var c := _cell(p.x, p.z)
		if c == seen or step > best:
			continue
		seen = c
		for o in cells[c]:
			if ob_y1[o] > from.y + 1.5 and ob_y0[o] < from.y and ob_hx[o] > 1.5 and ob_hz[o] > 1.5 and ob_kind[o] < OB_RAIL:
				best = minf(best, _ray_box(o, from, dir))
	return best


func clear(a: Vector3, b: Vector3) -> bool:
	var d := a.distance_to(b)
	return d < 0.1 or ray(a, (b - a) / d, d) >= d - 0.05


func _ray_box(o: int, from: Vector3, dir: Vector3) -> float:
	var c := ob_c[o]
	var s := ob_s[o]
	var dx := from.x - ob_x[o]
	var dz := from.z - ob_z[o]
	var t0 := 0.0
	var t1 := 1e9
	for a in 3:
		var p: float
		var d: float
		var lo: float
		var hi: float
		if a == 0:
			p = dx * c + dz * s
			d = dir.x * c + dir.z * s
			hi = ob_hx[o]
			lo = -hi
		elif a == 1:
			p = dz * c - dx * s
			d = dir.z * c - dir.x * s
			hi = ob_hz[o]
			lo = -hi
		else:
			p = from.y
			d = dir.y
			lo = ob_y0[o]
			hi = ob_y1[o]
		if absf(d) < 1e-9:
			if p < lo or p > hi:
				return 1e9
			continue
		var a0 := (lo - p) / d
		var a1 := (hi - p) / d
		t0 = maxf(t0, minf(a0, a1))
		t1 = minf(t1, maxf(a0, a1))
		if t0 > t1:
			return 1e9
	return t0 if t0 > 0.0 else 1e9 # what one is inside of does not count
