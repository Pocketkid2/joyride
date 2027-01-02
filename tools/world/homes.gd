extends SceneTree
## Picks the houses and apartments one can buy, divides them into rooms and furnishes them, walks
## through every one of them, drives a car into every garage, and writes those where all of that worked
## into world/homes.bin. Runs after everything else that changes the island: it goes by the numbers
## of its boxes.
##
##     ONLY=12  just so many of each, for trying things out

const FloorPlan := preload("res://tools/world/floor_plan.gd")
const HOUSES := 300
const FLATS := 60
const TRIED := 3 ## so many times as many are built and walked through
const APART := 110.0 ## metres from one to the next
const UNIT := 7.2 ## metres from the window of an apartment to its door
const LETTERS := "ABCDEFGHJKLMNP"

## For each style: half as wide and as high as its front door is, as HouseKit draws them.
const DOORS: Array[Vector2] = [Vector2(0.52, 2.12), Vector2(0.52, 2.15), Vector2(0.56, 2.3), Vector2(0.6, 2.3), Vector2(0.6, 2.4), Vector2(0.5, 2.4), Vector2(0.52, 2.15), Vector2(0.8, 2.15), Vector2(0.52, 2.15), Vector2(0.95, 2.7), Vector2(0.5, 2.05)]
## And dollars for a square metre.
const RATE: Array[float] = [150.0, 170.0, 190.0, 200.0, 260.0, 210.0, 150.0, 200.0, 150.0, 300.0, 110.0]
## Windows, as in building.gdshader: how large their square is, and what of it is glass.
const SASH := [Vector2(3.1, 2.9), Vector4(0.3, 0.3, 0.7, 0.8)]
const WIDE := [Vector2(3.6, 2.9), Vector4(0.06, 0.1, 0.94, 0.9)]
const TALL := [Vector2(2.0, 3.1), Vector4(0.24, 0.2, 0.76, 0.86)]
const BALCONY := [Vector2(4.2, 3.4), Vector4(0.2, 0.04, 0.8, 0.74)]

var bare: Island ## as it is without them
var why := {} ## what was wrong, and how often
var rng := RandomNumberGenerator.new()


func _init() -> void:
	rng.seed = 20270102
	bare = Island.new(Island.unpack(), [])
	var only := int(OS.get_environment("ONLY")) if OS.has_environment("ONLY") else 0
	var houses := only if only > 0 else HOUSES
	var flats := only if only > 0 else FLATS
	var some: Array = _some_houses(houses * TRIED)
	some.append_array(_some_flats(flats * 2))
	print("%d were divided up. Not among them: %s" % [some.size(), why])
	why.clear()
	var isl := Island.new(Island.unpack(), some)
	var good: Array = []
	for h in isl.homes:
		var bad := _walk_through(isl, h)
		if bad == "":
			good.append(some[h.n])
		else:
			why[bad] = why.get(bad, 0) + 1
			if only > 0 or OS.has_environment("LOUD"):
				print("  %s at %s: %s" % [h.name, Vector3(h.x, h.y, h.z).round(), bad])
	print("%d are fine. The others: %s" % [good.size(), why])
	if OS.has_environment("DRAW"):
		_draw(some, OS.get_environment("DRAW"))
	var out := _spread(good, houses, flats)
	var raw := var_to_bytes(out)
	var f := FileAccess.open(Homes.FILE, FileAccess.WRITE)
	f.store_32(raw.size())
	f.store_buffer(raw.compress(FileAccess.COMPRESSION_ZSTD))
	f.close()
	var sorts := {}
	var garages := 0
	var parts := 0
	for row: Dictionary in out:
		var key: String = "apartment" if row.flat else Homes.NAMES[row.style]
		sorts[key] = sorts.get(key, 0) + 1
		garages += int(not (row.garage as PackedFloat32Array).is_empty())
		parts += (row.parts as PackedFloat32Array).size() / 8
	print("Homes: %d, %d of them with a garage, %d boxes, %s" % [out.size(), garages, parts, sorts])
	quit()


func _no(what: String) -> Dictionary:
	why[what] = why.get(what, 0) + 1
	return {}


# ------------------------------------------------------------ houses

func _some_houses(many: int) -> Array:
	var all: Array[PackedInt32Array] = []
	for style in Homes.NAMES.size():
		all.append(PackedInt32Array())
	for o in bare.ob_x.size():
		if bare.ob_kind[o] == Island.OB_HOUSE and bare.ob_look[o] & HouseKit.PART == 0:
			all[bare.ob_look[o] & 15].append(o)
	var out: Array = []
	var taken: Array[Vector2] = []
	var turn := 0
	while out.size() < many and turn < 4000: # one of each style in turn
		var of := all[turn % all.size()]
		turn += 1
		for tries in 12:
			if of.is_empty():
				break
			var k := rng.randi() % of.size()
			var o := of[k]
			of.remove_at(k)
			all[(turn - 1) % all.size()] = of
			var at := Vector2(bare.ob_x[o], bare.ob_z[o])
			if taken.any(func(q: Vector2) -> bool: return q.distance_to(at) < APART * 0.6):
				continue
			var row := _house(o)
			if not row.is_empty():
				out.append(row)
				taken.append(at)
				break
	return out


func _house(o: int) -> Dictionary:
	var look := bare.ob_look[o]
	var style := look & 15
	var chance := look >> 16 & 255
	var lies := HouseKit.floor_at(bare, o)
	var floors := int(lies.z)
	if style == HouseKit.STILTS or floors > 2:
		return _no("built otherwise")
	var p := FloorPlan.new()
	p.hx = bare.ob_hx[o]
	p.hz = bare.ob_hz[o]
	p.each = lies.y
	p.floors = floors
	p.chance = chance
	var door_x := HouseKit.door_x(style, p.hx, chance)
	p.side = -signf(door_x) if absf(door_x) > 0.1 else (1.0 if chance & 1 else -1.0)
	var door := door_x * p.side # now it is at 0 or less
	var size := DOORS[style]
	var at := func(x: float, z: float) -> Vector2:
		return Vector2(bare.ob_x[o] + x * bare.ob_c[o] - z * bare.ob_s[o], bare.ob_z[o] + x * bare.ob_s[o] + z * bare.ob_c[o])
	# Nowhere does the ground come up through the floor.
	for a in range(-4, 5):
		for b in range(-4, 5):
			var q: Vector2 = at.call(p.hx * 0.97 * a / 4.0, p.hz * 0.97 * b / 4.0)
			if bare.land_y(q.x, q.y) > lies.x - 0.06:
				return _no("the hill is in it")
	var glass: Array = WIDE if style == HouseKit.MODERN else TALL if style == HouseKit.VICTORIAN else SASH
	p.cell = glass[0]
	p.inset = glass[1]
	p.blind = func(wall: int, along: float, y: float) -> bool:
		var q := Vector2(along, -p.hz - 0.35)
		match wall:
			FloorPlan.RIGHT:
				q = Vector2(p.hx + 0.35, along)
			FloorPlan.BACK:
				q = Vector2(along, p.hz + 0.35)
			FloorPlan.LEFT:
				q = Vector2(-p.hx - 0.35, along)
		if style == HouseKit.MODERN and wall == FloorPlan.FRONT and absf(along - door) < p.hx * 0.3 + 0.3:
			return true # behind the strip of wood
		var out: Vector2 = at.call(q.x * p.side, q.y)
		return bare.push_out(out.x, out.y, 0.05, lies.x + y - 0.3, lies.x + y + 0.3).distance_to(out) > 0.001 or bare.land_y(out.x, out.y) > lies.x + y - 0.4
	p.shell(door, size.x, size.y, bare.ob_y1[o] - lies.x)
	if floors == 1:
		p.bungalow(door)
	else:
		if p.hz < 4.3:
			return _no("no room for the stairs")
		p.house(door)
	if not p.marks.has("bed"):
		return _no("no room for a bed")
	p.turned()
	var garage := PackedFloat32Array()
	var roll := Vector3.ZERO
	for w in Homes.wings(bare, o):
		var dx := bare.ob_x[w] - bare.ob_x[o]
		var dz := bare.ob_z[w] - bare.ob_z[o]
		var mid := Vector2(dx * bare.ob_c[o] + dz * bare.ob_s[o], dz * bare.ob_c[o] - dx * bare.ob_s[o])
		var box := Rect2(mid - Vector2(bare.ob_hx[w], bare.ob_hz[w]), Vector2(bare.ob_hx[w], bare.ob_hz[w]) * 2.0)
		box = _without(box, Rect2(-p.hx, -p.hz, p.hx * 2.0, p.hz * 2.0))
		var y0 := bare.ob_y0[w] - lies.x
		var y1 := bare.ob_y1[w] - lies.x
		if bare.ob_kind[w] != Island.OB_GARAGE:
			p.box(Homes.FULL, box.position.x, box.end.x, y0, y1, box.position.y, box.end.y)
			continue
		if not garage.is_empty():
			return _no("two garages")
		var front: Vector2 = at.call(mid.x, box.position.y - 0.4)
		var y := maxf(bare.ground(front.x, front.y, -1e9).x, bare.ob_y0[w] + 0.3) + 0.03 - lies.x # as in HouseKit
		var high := minf(2.25, y1 - y - 0.15)
		var half := minf(bare.ob_hx[w] - 0.45, 2.6)
		if high < 2.0 or box.size.y - Homes.THIN * 2.0 < 5.1 or box.size.x < 3.9:
			return _no("too small a garage")
		for a in range(-4, 5):
			for b in range(-4, 5):
				var q: Vector2 = at.call(box.get_center().x + box.size.x * 0.48 * a / 4.0, box.get_center().y + box.size.y * 0.48 * b / 4.0)
				if bare.land_y(q.x, q.y) > lies.x + y - 0.01:
					return _no("the hill is in the garage")
		var t := Homes.THIN
		var x0 := box.position.x
		var x1 := box.end.x
		var z0 := box.position.y
		var z1 := box.end.y
		var up := minf(y1 - 0.12, y + 3.0)
		p.box(Rooms.FLOOR, x0, x1, y - 1.2, y, z0, z1)
		p.box(Rooms.ROOF, x0, x1, up, y1, z0, z1)
		p.box(Rooms.WALL, x0, x0 + t, y, up, z0, z1)
		p.box(Rooms.WALL, x1 - t, x1, y, up, z0, z1)
		p.box(Rooms.WALL, x0 + t, x1 - t, y, up, z1 - t, z1)
		p.box(Rooms.WALL, x0 + t, mid.x - half, y, up, z0, z0 + t)
		p.box(Rooms.WALL, mid.x + half, x1 - t, y, up, z0, z0 + t)
		p.box(Rooms.LINTEL, mid.x - half, mid.x + half, y + high, up, z0, z0 + t)
		garage = PackedFloat32Array([x0 + t, x1 - t, z0 + t, z1 - t, y, up])
		roll = Vector3(mid.x, half, high)
	var out: Vector2 = at.call(door_x, -p.hz - 1.0)
	var row := _row(p, {
		"ob": o, "flat": false, "style": style, "x": bare.ob_x[o], "z": bare.ob_z[o], "c": bare.ob_c[o], "s": bare.ob_s[o], "y": lies.x,
		"door": Vector3(door_x, size.x, size.y), "garage": garage, "roll": roll,
		"street": Vector3(out.x, maxf(bare.ground(out.x, out.y, lies.x + 0.3).x, bare.top_under(out.x, out.y, 0.3, lies.x + 0.5)), out.y),
		"price": _round((p.hx * p.hz * 4.0 * floors) * RATE[style] + (0.0 if garage.is_empty() else 4000.0)),
		"name": "%s, %s" % [Homes.NAMES[style], _where(o)],
	})
	row["sign_at"] = _sign(o, door_x, p.hz, garage, roll)
	if row.sign_at == Vector4.ZERO:
		return _no("no place for a sign")
	return row


func _where(o: int) -> String:
	var at := bare.place_name(bare.ob_x[o], bare.ob_z[o])
	if at != "":
		return at
	var best := ""
	var least := INF
	for n: Array in bare.names:
		var d: float = Vector2(bare.ob_x[o] - n[1], bare.ob_z[o] - n[2]).length() - n[3]
		if d < least:
			least = d
			best = n[0]
	return "near " + best


static func _round(sum: float) -> int:
	return roundi(sum / 500.0) * 500


func _row(p: FloorPlan, more: Dictionary) -> Dictionary:
	var parts := PackedFloat32Array()
	for q: Array in p.parts:
		for k in 8:
			parts.append(snappedf(q[k], 0.001))
	var windows := PackedFloat32Array()
	for w: Array in p.windows:
		for k in 6:
			windows.append(w[k])
	var rooms := PackedFloat32Array()
	for r in p.rooms:
		rooms.append_array([r.kind, r.level, r.box.position.x, r.box.end.x, r.box.position.y, r.box.end.y])
	var row := {"hx": p.hx, "hz": p.hz, "each": p.each, "floors": p.floors, "parts": parts, "windows": windows, "rooms": rooms, "bed": p.marks.get("bed", Vector3.ZERO), "lift": p.marks.get("lift", Vector3.ZERO), "garage": PackedFloat32Array()}
	row.merge(more, true)
	return row


## What is left of a rectangle where another one reaches into it: the longer part beside it.
static func _without(a: Rect2, b: Rect2) -> Rect2:
	var q := a.intersection(b)
	if not q.has_area():
		return a
	if q.size.x < q.size.y:
		if q.get_center().x > a.get_center().x:
			return Rect2(a.position, Vector2(q.position.x - a.position.x, a.size.y))
		return Rect2(q.end.x, a.position.y, a.end.x - q.end.x, a.size.y)
	if q.get_center().y > a.get_center().y:
		return Rect2(a.position, Vector2(a.size.x, q.position.y - a.position.y))
	return Rect2(a.position.x, q.end.y, a.size.x, a.end.y - q.end.y)


## Out on the lawn, as near to the street as there is one: where nothing stands, and neither in
## the way to the door nor before the garage.
func _sign(o: int, door: float, hz: float, garage: PackedFloat32Array, roll: Vector3) -> Vector4:
	var c := bare.ob_c[o]
	var s := bare.ob_s[o]
	for far: float in [12.0, 10.5, 9.0, 8.0, 7.0, 6.0, 5.0, 4.0, 3.0, 2.2]:
		for off: float in [2.4, -2.4, 3.4, -3.4, 4.6, -4.6, 6.0, -6.0, 1.9, -1.9]:
			var x := door + off
			var z := -hz - far
			if not garage.is_empty() and absf(x - roll.x) < roll.y + 1.2:
				continue
			var at := Vector2(bare.ob_x[o] + x * c - z * s, bare.ob_z[o] + x * s + z * c)
			var g := bare.ground(at.x, at.y)
			if g.y != Island.GRASS and g.y != Island.DIRT and g.y != Island.SAND or bare.road_room(at.x, at.y) < 0.5 or bare.lot_at(at.x, at.y) != null:
				continue
			if absf(g.x - bare.land_y(bare.ob_x[o], bare.ob_z[o])) > 3.0 or bare.push_out(at.x, at.y, 0.7, g.x + 0.1, g.x + 2.2).distance_to(at) > 0.01:
				continue
			# Across the way to the street nothing but street.
			var free := true
			for k in range(1, 5):
				var b := Vector2(bare.ob_x[o] + x * c - (z - k) * s, bare.ob_z[o] + x * s + (z - k) * c)
				free = free and bare.push_out(b.x, b.y, 0.4, g.x + 0.6, g.x + 1.6).distance_to(b) < 0.01
			if free:
				return Vector4(at.x, g.x, at.y, -atan2(s, c))
	return Vector4.ZERO


# ------------------------------------------------------------ apartments

func _some_flats(many: int) -> Array:
	var all := PackedInt32Array()
	for o in bare.ob_x.size():
		if bare.ob_kind[o] == Island.OB_BLOCK and bare.ob_look[o] & 15 == 1 and bare.ob_look[o] & HouseKit.PART == 0:
			all.append(o)
	var out: Array = []
	var taken: Array[Vector2] = []
	while out.size() < many and not all.is_empty():
		var k := rng.randi() % all.size()
		var o := all[k]
		all.remove_at(k)
		var at := Vector2(bare.ob_x[o], bare.ob_z[o])
		if taken.any(func(q: Vector2) -> bool: return q.distance_to(at) < 60.0):
			continue
		var row := _flat(o)
		if not row.is_empty():
			out.append(row)
			taken.append(at)
	return out


func _flat(o: int) -> Dictionary:
	var hx := bare.ob_hx[o]
	var hz := bare.ob_hz[o]
	var y0 := bare.ob_y0[o]
	var y1 := bare.ob_y1[o]
	var floors := bare.ob_look[o] >> 4 & 63
	var ground := y1 - 0.9 - floors * 3.4
	if floors < 2 or absf(ground - y0 - 0.6) > 4.0 or hz * 2.0 < UNIT + 1.0 or not Homes.wings(bare, o).is_empty():
		return _no("no such block")
	var n := maxi(roundi(hx * 2.0 / 4.2), 1)
	if n < 2:
		return _no("too narrow a block")
	var cell := hx * 2.0 / n
	var level := 1 + rng.randi() % (floors - 1)
	var first := rng.randi() % (n - 1)
	var back := rng.randf() < 0.35
	var p := FloorPlan.new()
	p.hx = cell
	p.hz = UNIT * 0.5
	p.each = 3.4
	p.chance = bare.ob_look[o] >> 16 & 255
	p.side = 1.0 if rng.randf() < 0.5 else -1.0
	p.cell = BALCONY[0]
	p.inset = BALCONY[1]
	p.shell(0.0, 0.0, 0.0, 3.4)
	p.flat()
	if not p.marks.has("bed"):
		return _no("no room for a bed")
	p.turned()
	# Where it is in the block, and what of that is round it.
	var mid := Vector2(-hx + (first + 1) * cell, -hz + UNIT * 0.5)
	var c := bare.ob_c[o]
	var s := bare.ob_s[o]
	var low := Vector2(-hx - mid.x, -hz - mid.y)
	var high := Vector2(hx - mid.x, hz - mid.y)
	if back: # it looks the other way
		mid.y = -mid.y
		low = Vector2(-hx + mid.x, -hz - mid.y)
		high = Vector2(hx + mid.x, hz - mid.y)
		low = Vector2(-hx + mid.x, mid.y - hz)
		high = Vector2(hx + mid.x, mid.y + hz)
	var y := ground + level * 3.4
	p.box(Homes.FULL, low.x, high.x, y0 - y, -0.6, low.y, high.y)
	p.box(Homes.FULL, low.x, high.x, 3.4, y1 - y, low.y, high.y)
	p.box(Homes.FULL, low.x, -p.hx, -0.6, 3.4, low.y, high.y)
	p.box(Homes.FULL, p.hx, high.x, -0.6, 3.4, low.y, high.y)
	p.box(Homes.FULL, -p.hx, p.hx, -0.6, 3.4, p.hz, high.y)
	var at := func(x: float, z: float) -> Vector2:
		return Vector2(bare.ob_x[o] + x * c - z * s, bare.ob_z[o] + x * s + z * c)
	var m: Vector2 = at.call(mid.x, mid.y)
	var out: Vector2 = at.call(0.0, -hz - 1.5)
	var g := bare.ground(out.x, out.y)
	if absf(g.x - ground) > 2.2 or g.y == Island.WATER or bare.push_out(out.x, out.y, 0.4, g.x + 0.3, g.x + 1.7).distance_to(out) > 0.01:
		return _no("no way to its door")
	var plate: Vector2 = at.call(1.75, -hz - 0.07)
	return _row(p, {
		"ob": o, "flat": true, "x": m.x, "z": m.y, "c": -c if back else c, "s": -s if back else s, "y": y, "level": level,
		"street": Vector3(out.x, g.x, out.y), "sign_at": Vector4(plate.x, maxf(ground + 1.5, g.x + 1.5), plate.y, -atan2(s, c)),
		"price": _round(p.hx * p.hz * 4.0 * 170.0 * (1.0 + 0.05 * level)),
		"name": "Apartment %d%s, %s" % [level + 1, LETTERS[(first + (n if back else 0)) % LETTERS.length()], _where(o)],
	})


# ------------------------------------------------------------ whether one can live there

const GRID := 0.2

## Nothing, or what is wrong with it.
func _walk_through(isl: Island, h: Homes.Home) -> String:
	Homes.open(isl, h, Homes.DOOR, true)
	Homes.open(isl, h, Homes.GARAGE, true)
	var from := h.at(h.lift)
	if not h.flat:
		var bad := _goes_in(isl, h)
		if bad != "":
			return bad
		from = h.at(Vector3(h.door.x, 0.0, -h.hz + 0.9))
	var been := _flood(isl, h, from)
	for k in range(0, h.rooms.size(), 6):
		var box := Rect2(h.rooms[k + 2], h.rooms[k + 4], h.rooms[k + 3] - h.rooms[k + 2], h.rooms[k + 5] - h.rooms[k + 4])
		var y := h.rooms[k + 1] * h.each
		if not been.any(func(q: Vector3) -> bool: return absf(q.y - y) < 0.1 and box.grow(-0.3).has_point(Vector2(q.x, q.z))):
			return "no way into the %s on floor %d" % [["living room", "kitchen", "bedroom", "bath", "hall", "study"][int(h.rooms[k])], int(h.rooms[k + 1])]
	if not been.any(func(q: Vector3) -> bool: return absf(q.y - h.bed.y) < 0.1 and Vector2(q.x - h.bed.x, q.z - h.bed.z).length() < 1.9):
		return "no way to the bed"
	if not h.garage.is_empty():
		return _parks(isl, h)
	return ""


## From the porch in through the door.
func _goes_in(isl: Island, h: Homes.Home) -> String:
	var st := ActorState.new()
	st.pos = h.at(Vector3(h.door.x, 0.05, -h.hz - 0.8))
	st.grounded = true
	var cmd := InputCmd.new()
	cmd.yaw = h.yaw_of(PI)
	cmd.move_y = 127
	cmd.quantize()
	for k in 60:
		FootMotor.step(st, cmd, isl, 1.0 / 60.0)
	var q := h.to(st.pos)
	return "" if q.z > -h.hz + 0.5 and absf(q.y) < 0.05 else "the door is no way in: %s" % q.snappedf(0.1)


func _flood(isl: Island, h: Homes.Home, from: Vector3) -> Array:
	var start := h.to(from)
	var seen := {}
	var out: Array = []
	var open: Array = [[Vector2i.ZERO, start]]
	seen[Vector3i(0, 0, 0)] = true
	while not open.is_empty() and out.size() < 9000:
		var here: Array = open.pop_back()
		out.append(here[1])
		for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var c: Vector2i = here[0] + d
			var q := Vector3(start.x + c.x * GRID, here[1].y, start.z + c.y * GRID)
			if absf(q.x) > h.hx or absf(q.z) > h.hz:
				continue
			var w := h.at(q)
			if isl.push_out(w.x, w.z, FootMotor.RADIUS, w.y + FootMotor.STEP, w.y + FootMotor.HEIGHT).distance_to(Vector2(w.x, w.z)) > 0.02:
				continue
			var y := maxf(isl.ground(w.x, w.z, w.y + FootMotor.STEP).x, isl.top_under(w.x, w.z, FootMotor.RADIUS * 0.8, w.y + FootMotor.STEP))
			if absf(y - w.y) > FootMotor.STEP or isl.bottom_over(w.x, w.z, FootMotor.RADIUS * 0.8, y + 0.1) < y + FootMotor.HEIGHT:
				continue
			q.y = y - h.y
			var key := Vector3i(c.x, roundi(q.y), c.y)
			if not seen.has(key):
				seen[key] = true
				open.append([c, q])
	return out


## In from the street with an ordinary car, and whether one can get out of it there.
func _parks(isl: Island, h: Homes.Home) -> String:
	var cs := CarState.new()
	cs.model = CarDB.HERON
	var at := h.at(Vector3(h.roll.x, h.garage[4], h.garage[2] - 6.5))
	at.y = isl.ground(at.x, at.z, at.y + 1.0).x
	CarMotor.put(cs, isl, at, h.yaw_of(PI))
	var cmd := InputCmd.new()
	var mid := (h.garage[2] + h.garage[3]) * 0.5
	for k in 60 * 14:
		var q := h.to(cs.pos)
		var v := cs.vel.length()
		cmd.move_y = (60 if v < 2.5 else 0) if q.z < mid - 0.35 else (-127 if v > 0.3 and cs.vel.dot(cs.forward()) > 0.0 else 0)
		cmd.buttons = InputCmd.JUMP if q.z >= mid - 0.35 and v <= 0.3 else 0
		CarMotor.step(cs, cmd, isl, 1.0 / 60.0)
		cs.snap()
	var p := h.to(cs.pos)
	if not h.in_garage(cs.pos) or absf(p.z - mid) > 1.3 or p.z - CarDB.HALF_LONG[cs.model] < h.garage[2] - 0.05:
		if OS.has_environment("LOUD"):
			print("    %s is as far as it got, and the garage goes from %s to %s, floor %.2f, level %s" % [p.snappedf(0.1), snappedf(h.garage[2], 0.1), snappedf(h.garage[3], 0.1), h.garage[4], at.y - h.y])
		return "a car does not get into the garage"
	var off := CarMotor.half_wide(cs) + 0.6
	var fwd := cs.forward()
	var right := Vector3(-fwd.z, 0.0, fwd.x)
	var foot := CarMotor.foot(cs)
	for s: float in [-1.0, 1.0]:
		var b := foot + right * s * off
		if isl.push_out(b.x, b.z, 0.34, foot.y + 0.5, foot.y + 1.7).distance_to(Vector2(b.x, b.z)) < 0.05:
			return ""
	return "no room to get out of the car"


## As many as are wanted, of every style some, and none of them close to another.
func _spread(good: Array, houses: int, flats: int) -> Array:
	var out: Array = []
	var taken: Array[Vector2] = []
	var by := {}
	for row: Dictionary in good:
		var key: int = -1 if row.flat else row.style
		if not by.has(key):
			by[key] = []
		by[key].append(row)
	for key: int in by: # those with a garage first: there are few enough of them
		var some: Array = by[key]
		by[key] = some.filter(func(r: Dictionary) -> bool: return not (r.garage as PackedFloat32Array).is_empty())
		by[key].append_array(some.filter(func(r: Dictionary) -> bool: return (r.garage as PackedFloat32Array).is_empty()))
	var left := houses
	var turn := 0
	var styles := by.keys().filter(func(k: int) -> bool: return k >= 0)
	styles.sort()
	while left > 0 and not styles.is_empty():
		var k: int = styles[turn % styles.size()]
		if by[k].is_empty():
			styles.erase(k)
			continue
		turn += 1
		var row: Dictionary = by[k].pop_front()
		var at := Vector2(row.x, row.z)
		if taken.any(func(q: Vector2) -> bool: return q.distance_to(at) < APART):
			continue
		taken.append(at)
		out.append(row)
		left -= 1
	for row: Dictionary in (by.get(-1, []) as Array).slice(0, flats):
		out.append(row)
	return out


# ------------------------------------------------------------ to look at

const PAINTED := {Rooms.WALL: "3a3a3a", Homes.INNER: "555555", Rooms.LINTEL: "b06a2a", Homes.OVER: "d9a066", Homes.STEP: "c9b28a", Homes.RAIL: "7a4a20", Homes.SOFA: "5577cc", Homes.ARMCHAIR: "5577cc", Homes.LOW_TABLE: "a07a50", Homes.TV: "111111", Homes.SHELF: "8a5a30",
		Homes.PLANT: "2f8a3f", Homes.LAMP: "e0c030", Homes.PICTURE: "cc3355", Homes.RUG: "e5d5e5", Homes.KITCHEN_ROW: "77aaaa", Homes.FRIDGE: "99ccdd", Homes.TABLE: "b08050", Homes.CHAIR: "c09060", Homes.BED: "dd7799", Homes.WARDROBE: "6a4a30", Homes.DRAWERS: "8a6a50", Homes.DESK: "aa8866",
		Homes.TUB: "99bbee", Homes.SHOWER: "99bbee", Homes.BASIN: "77aaee", Homes.TOILET: "4488ee"}

## The plan of each from above, both floors side by side, 20 dots a metre.
func _draw(some: Array, to: String) -> void:
	for h in Homes.from_rows(some):
		var d := 16.0
		var size := Vector2i(int((h.hx * 2.0 + 8.0) * d), int((h.hz * 2.0 + 8.0) * d))
		var im := Image.create(size.x * h.floors, size.y, false, Image.FORMAT_RGB8)
		im.fill(Color("f4f4ee"))
		for level in h.floors:
			var spot := func(x0: float, x1: float, z0: float, z1: float) -> Rect2i:
				var a := Vector2i(roundi((x0 + h.hx + 4.0) * d) + size.x * level, roundi((h.hz + 4.0 - z1) * d))
				return Rect2i(a, Vector2i(maxi(roundi((x1 - x0) * d), 1), maxi(roundi((z1 - z0) * d), 1)))
			for lifted: bool in [false, true]:
				for k in range(0, h.parts.size(), 8):
					var what := int(h.parts[k])
					var y := h.parts[k + 3]
					var over := what in [Rooms.LINTEL, Homes.OVER]
					if not PAINTED.has(what) or over != lifted or h.parts[k + 4] < level * h.each + 0.005 or y > (level + 1) * h.each - 0.3 or what == Homes.STEP and level == 1:
						continue
					if y > level * h.each + 2.3:
						continue
					im.fill_rect(spot.call(h.parts[k + 1], h.parts[k + 2], h.parts[k + 5], h.parts[k + 6]), Color(PAINTED[what]))
			for k in range(0, h.windows.size(), 6):
				if int(h.windows[k + 1]) != level:
					continue
				var a := h.windows[k + 2]
				var b := h.windows[k + 3]
				match int(h.windows[k]):
					FloorPlan.FRONT:
						im.fill_rect(spot.call(a, b, -h.hz, -h.hz + 0.12), Color("66ccff"))
					FloorPlan.BACK:
						im.fill_rect(spot.call(a, b, h.hz - 0.12, h.hz), Color("66ccff"))
					FloorPlan.LEFT:
						im.fill_rect(spot.call(-h.hx, -h.hx + 0.12, a, b), Color("66ccff"))
					FloorPlan.RIGHT:
						im.fill_rect(spot.call(h.hx - 0.12, h.hx, a, b), Color("66ccff"))
		im.save_png("%s/%s_%d.png" % [to, ["ranch", "crafts", "colonial", "spanish", "modern", "victorian", "bungalow", "stilts", "farm", "mansion", "cabin"][h.style] if not h.flat else "flat", h.n])
