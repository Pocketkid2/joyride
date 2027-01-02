class_name Homes
extends RefCounted
## Houses and apartments one can buy and go into.
##
## Most houses on the island are solid. These few hundred are hollow, with rooms, stairs and
## furniture, and so are their garages. tools/world/homes.gd has picked them, divided them up and walked
## through each, and world/homes.bin has what came out of that. Here the island gets their
## walls, and everybody else gets to know what is where. Who lives in them only the
## server knows.
##
## In a home's own directions x runs along the street and -z is its front. Heights are measured
## from its lowest floor.

const FILE := "res://world/homes.bin"
const WALL := 0.18 ## how thick an outer wall is
const THIN := 0.1 ## and that of a garage

## What a part is, besides FLOOR, WALL, LINTEL and ROOF, which are as in Rooms. OVER is what is above a doorway,
## and FULL is solid and not to be seen.
enum { INNER = 40, OVER, STEP, SLAB, RAIL, FULL, FRONT_DOOR, ROLL_DOOR,
		SOFA, ARMCHAIR, LOW_TABLE, TV, SHELF, PLANT, LAMP, PICTURE, RUG, KITCHEN_ROW, FRIDGE, TABLE, CHAIR, BED, WARDROBE, DRAWERS, DESK, TUB, SHOWER, BASIN, TOILET }
const SEEN_ONLY: Array[int] = [PICTURE, RUG] ## nobody bumps into those
enum { LIVING, KITCHEN, BEDROOM, BATH, HALL, STUDY } ## what a room is for
enum { DOOR, GARAGE } ## what can be opened

const NAMES: Array[String] = ["Ranch house", "Craftsman house", "Colonial house", "Spanish house", "Modern house", "Victorian house", "Bungalow", "Beach house", "Farmhouse", "Mansion", "Cabin"]


class Home:
	var n := 0
	var ob := -1 ## the box of the house, or of the block the apartment is in
	var flat := false
	var style := 0
	var x := 0.0 ## its middle, and which way it faces, like the boxes of the island
	var z := 0.0
	var c := 1.0
	var s := 0.0
	var hx := 0.0
	var hz := 0.0
	var y := 0.0 ## its lowest floor
	var each := 2.9
	var floors := 1
	var door := Vector3.ZERO ## the front door: where along the front, half as wide, and how high
	var parts := PackedFloat32Array() ## eight numbers each: what, x from and to, y, z, and which wall its back is at
	var windows := PackedFloat32Array() ## six each: wall, floor, from and to along it, y from and to
	var rooms := PackedFloat32Array() ## six each: what for, floor, x from and to, z from and to
	var bed := Vector3.ZERO ## where one sleeps
	var lift := Vector3.ZERO ## in an apartment, before the door to the elevator
	var garage := PackedFloat32Array() ## x from and to, z from and to, its floor and its ceiling; nothing if there is none
	var roll := Vector3.ZERO ## the door of that: where, half as wide, and how high
	var level := 0 ## the floor an apartment is on
	var street := Vector3.ZERO ## outside, where one stands before the door to the street
	var sign_at := Vector4.ZERO ## where the sign stands that says it is for sale, and which way that faces
	var price := 0
	var name := ""
	var door_ob := PackedInt32Array([-1, -1]) ## the boxes of both doors

	func at(p: Vector3) -> Vector3:
		return Vector3(x + p.x * c - p.z * s, y + p.y, z + p.x * s + p.z * c)

	func to(p: Vector3) -> Vector3:
		var dx := p.x - x
		var dz := p.z - z
		return Vector3(dx * c + dz * s, p.y - y, dz * c - dx * s)

	## Which way somebody looks who looks along `yaw` in its own directions.
	func yaw_of(yaw := 0.0) -> float:
		return wrapf(yaw - atan2(s, c), -PI, PI)

	func frame() -> Transform3D:
		return Transform3D(Basis(Vector3(c, 0, s), Vector3.UP, Vector3(-s, 0, c)), Vector3(x, y, z))

	## Whether that is inside its walls.
	func holds(p: Vector3, more := 0.0) -> bool:
		var q := to(p)
		return absf(q.x) < hx + more and absf(q.z) < hz + more and q.y > -0.6 and q.y < each * floors

	func in_garage(p: Vector3, more := 0.0) -> bool:
		if garage.is_empty():
			return false
		var q := to(p)
		return q.x > garage[0] - more and q.x < garage[1] + more and q.z > garage[2] - more and q.z < garage[3] + more and q.y > garage[4] - 0.6 and q.y < garage[5]

	func garage_middle() -> Vector3:
		return Vector3((garage[0] + garage[1]) * 0.5, garage[4], (garage[2] + garage[3]) * 0.5)


## What tools/world/homes.gd has written down, or nothing.
static func read() -> Array[Home]:
	var out: Array[Home] = []
	if not FileAccess.file_exists(FILE):
		return out
	var f := FileAccess.open(FILE, FileAccess.READ)
	var size := f.get_32()
	return from_rows(bytes_to_var(f.get_buffer(f.get_length() - 4).decompress(size, FileAccess.COMPRESSION_ZSTD)))


static func from_rows(rows: Array) -> Array[Home]:
	var out: Array[Home] = []
	for row: Dictionary in rows:
		var h := Home.new()
		for key: String in row:
			h.set(key, row[key])
		h.n = out.size()
		out.append(h)
	return out


## Every box of the island that is hollow now, or that something else stands for: those of the houses, of what
## is built onto them and of their garages, and of the blocks with apartments.
static func hollow(plan: Island, homes: Array[Home]) -> Dictionary:
	var out := {}
	for h in homes:
		out[h.ob] = h
		if not h.flat:
			for o in wings(plan, h.ob):
				out[o] = h
	return out


## What belongs to a house: its wings and its garage. They come right after it.
static func wings(plan: Island, o: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	var q := o + 1
	while q < plan.ob_kind.size() and (plan.ob_kind[q] == Island.OB_STEPS or plan.ob_look[q] & PART != 0 and plan.ob_kind[q] in [Island.OB_HOUSE, Island.OB_GARAGE]):
		if plan.ob_kind[q] != Island.OB_STEPS:
			out.append(q)
		q += 1
	return out


const PART := 1 << 24 ## as in HouseKit: it stands beside a house


# ------------------------------------------------------------ doors

static func open(plan: Island, h: Home, which: int, wide_open: bool) -> void:
	var o := h.door_ob[which]
	if o < 0:
		return
	var y0 := h.y if which == DOOR else h.y + h.garage[4]
	var high := h.door.z if which == DOOR else h.roll.z
	plan.lift_box(o, y0 - (1000.0 if wide_open else 0.0), y0 + high - (1000.0 if wide_open else 0.0))


static func is_open(plan: Island, h: Home, which: int) -> bool:
	return h.door_ob[which] >= 0 and plan.ob_y1[h.door_ob[which]] < -500.0


static func shut_all(plan: Island) -> void:
	for h in plan.homes:
		open(plan, h, DOOR, false)
		open(plan, h, GARAGE, false)


# ------------------------------------------------------------ what there is to do there

enum { FOR_SALE = 1, MINE, GUEST } ## what a home is to somebody
enum { AT_SIGN, AT_DOOR, AT_STREET, AT_LIFT, AT_BED } ## and where in it, or before it, they stand


class Where:
	var home: Home
	var is_ := FOR_SALE
	var what := AT_SIGN
	var at := Vector3.ZERO
	var reach := 2.0


static func _places(h: Home, is_: int) -> Array[Where]:
	var out: Array[Where] = []
	var put := func(what: int, at: Vector3, reach: float) -> void:
		var w := Where.new()
		w.home = h
		w.is_ = is_
		w.what = what
		w.at = at
		w.reach = reach
		out.append(w)
	if h.flat:
		put.call(AT_STREET, h.street, 1.9)
		put.call(AT_LIFT, h.at(h.lift), 1.3)
	else:
		if is_ == FOR_SALE:
			put.call(AT_SIGN, Vector3(h.sign_at.x, h.sign_at.y, h.sign_at.z), 2.2)
		if is_ != GUEST:
			put.call(AT_DOOR, h.at(Vector3(h.door.x, 0.0, -h.hz)), 1.9)
	if is_ != FOR_SALE:
		put.call(AT_BED, h.at(h.bed), 1.95)
	return out


## The nearest place of a home that has something for somebody who stands there, or null. `known` says
## what each home is to them, by its number.
static func at_hand(plan: Island, at: Vector3, known: Dictionary) -> Where:
	var best: Where = null
	var least := INF
	for n in plan.homes_near(at.x, at.z):
		if not known.has(n):
			continue
		for w in _places(plan.homes[n], known[n]):
			var off := Vector2(w.at.x - at.x, w.at.z - at.z).length()
			if off < w.reach and off < least and absf(w.at.y - at.y) < 1.6:
				least = off
				best = w
	return best


## Whether that place is of any use to them now: whoever has a case in their hand wants to put that down,
## and in the middle of something else nobody buys a home.
static func counts(w: Where, carries: bool, busy: bool) -> bool:
	return w.what in [AT_STREET, AT_LIFT] or not carries and (w.what == AT_BED or not busy)


## "2 bedrooms, 1,720 sq ft, garage"
static func about(h: Home) -> String:
	var beds := 0
	for k in range(0, h.rooms.size(), 6):
		beds += int(int(h.rooms[k]) == BEDROOM)
	var says := "%d bedroom%s, %s sq ft" % [beds, "" if beds == 1 else "s", Money.text(roundi(h.hx * h.hz * 4.0 * h.floors * 10.764 / 10.0) * 10).trim_prefix("$")]
	if h.flat:
		return "%s, on floor %d" % [says, h.level + 1]
	return "%s, %s%s" % [says, "one floor" if h.floors == 1 else "two floors", "" if h.garage.is_empty() else ", with a garage"]
