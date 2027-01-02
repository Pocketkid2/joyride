extends RefCounted
## Builds a car out of its description in car_list.gd: first the skin of the metal, out of which windows,
## doors, lamps and grilles are cut; then a lining inside it, which the same windows and
## doors are cut out of; then seats, wheels and all the small things. Only the right half is made
## where the left one is the same. `near` has everything, without it there is as much as
## one sees from across the street.

const Sculpt := preload("res://tools/models/sculpt.gd")
const Body := preload("res://tools/models/car_body.gd")
const Solids := preload("res://tools/models/solids.gd")
const Piece := preload("res://tools/models/piece.gd")
const Signs := preload("res://tools/models/car_signs.gd")

## As in client/car_kit.gd.
enum { FIXED, PAINT, GLASS, HEAD, TAIL, WHEEL, SIREN_L, SIREN_R, FOLK, LIVERY, PICTURE, PLATE }

const GAP := 5 ## instead of the number of a door: the gap round one
const LID := 6 ## and what opens at the back: the lid of the trunk, or the left one of two doors there
const LEAF := 7 ## the right one of those two
const ALL := AABB(Vector3(-9, -9, -9), Vector3(18, 18, 18))
const FLANK := 0.25 ## what faces less to the side than that is not cut from there
const THICK := 0.045 ## metres from the skin to the lining
const THIN := 0.02 ## and above the doors

## What there is to make things of: part, color, how much it shines, how much that of metal.
const STUFF := {
	paint = [PAINT, "ffffff", 0.9, 0.0],
	edge = [PAINT, "5a5a5a", 0.5, 0.0],
	trim = [FIXED, "1b1c1d", 0.35, 0.0],
	black = [FIXED, "0c0d0e", 0.92, 0.0],
	under = [FIXED, "131415", 0.1, 0.0],
	well = [FIXED, "0d0d0e", 0.05, 0.0],
	line = [FIXED, "0a0a0b", 0.1, 0.0],
	dark = [FIXED, "070708", 0.1, 0.0],
	chrome = [FIXED, "d8dadc", 0.9, 1.0],
	steel = [FIXED, "8a8d90", 0.6, 0.8],
	mirror = [FIXED, "aebac2", 1.0, 1.0],
	house = [FIXED, "34373a", 0.8, 0.8],
	head = [HEAD, "f4f6f8", 0.9, 0.0],
	day = [HEAD, "ffffff", 0.9, 0.0],
	amber = [FIXED, "cf7a12", 0.9, 0.0],
	tail = [TAIL, "8c0a0c", 0.95, 0.0],
	tail_on = [TAIL, "d8181a", 0.95, 0.0],
	reverse = [FIXED, "c9cccf", 0.9, 0.2],
	reflector = [FIXED, "8a0c0c", 0.9, 0.0],
	card = [FIXED, "3b3b3c", 0.2, 0.0],
	liner = [FIXED, "a9a69e", 0.0, 0.0],
	dash = [FIXED, "27282a", 0.25, 0.0],
	seat = [FIXED, "4d4a45", 0.15, 0.0],
	floor = [FIXED, "17181a", 0.0, 0.0],
	boot = [FIXED, "8c8c92", 0.0, 0.0],
	screen = [FIXED, "10161c", 0.9, 0.0],
	tire = [WHEEL, "18191a", 0.12, 0.0],
	tread = [WHEEL, "101112", 0.05, 0.0],
	rim = [WHEEL, "b9bdc1", 0.75, 0.85],
	rim_dark = [WHEEL, "26282b", 0.7, 0.5],
	disc = [WHEEL, "6f7276", 0.55, 0.8],
	lens = [GLASS, "ffffff", 1.0, 0.0],
	plate = [PLATE, "ffffff", 0.3, 0.0],
	white = [LIVERY, "e8e8e4", 0.9, 0.0],
	livery = [LIVERY, "ffffff", 0.9, 0.0],
	box = [LIVERY, "d9dad8", 0.45, 0.0],
	canvas = [FIXED, "55533a", 0.02, 0.0],
	cloth = [FIXED, "1c1b1b", 0.03, 0.0],
	star = [LIVERY, "b9b7a2", 0.1, 0.0],
	red = [LIVERY, "b01217", 0.9, 0.0],
	blue = [LIVERY, "123a86", 0.9, 0.0],
	yellow = [FIXED, "d99a10", 0.5, 0.0],
	siren_l = [SIREN_L, "b00a10", 0.95, 0.0],
	siren_r = [SIREN_R, "0d2fc0", 0.95, 0.0],
	frame = [FIXED, "191a1b", 0.3, 0.3],
	rubber = [FIXED, "151617", 0.1, 0.0],
	bed = [FIXED, "1a1b1c", 0.15, 0.0],
}
const LENS := 20 ## the number of a pane that never breaks

var of: Dictionary
var near := true
var body: Body
var inside: Solids.Inside
var names: Array[String] = []
var panes: Array[PackedVector3Array] = [] ## the four corners of each window
var pieces: Array[Piece] = []
var counts := {}
var sights := {}
var half := Sculpt.new() ## all of the right half that is finished
var whole := Sculpt.new() ## and what is not the same on both sides
var _lined := false
var _cuts := 0
var windows: Array[Dictionary] = []
var doors: Array[PackedVector2Array] = []
var field: Object ## the skin that is being cut: that of the body, or that of a box on it
var lid := {} ## what opens at the back, see car_list.gd
var lid_shape := PackedVector2Array() ## its outline as seen from behind, as far as it is on the right
var signs := {} ## name -> what has a picture on it: seen from where, from where to where, and its place on the picture
var stuff := {}


func _init(p_of: Dictionary, p_near: bool) -> void:
	of = p_of
	near = p_near
	stuff = STUFF.duplicate(true)
	for key: String in of.get("stuff", {}):
		stuff[key] = of.stuff[key]
	body = Body.new(of.body)
	field = body
	inside = Solids.Inside.new()
	inside.body = body
	inside.thick = of.get("thick", THICK)
	var nose: float = INF
	for p: Array in of.body.nose:
		nose = minf(nose, p[1])
	var tail := -INF
	for p: Array in of.body.tail:
		tail = maxf(tail, p[1])
	sights = {
		front = Sculpt.Sight.new(Vector3(1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, -1)),
		rear = Sculpt.Sight.new(Vector3(1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, 1)),
		side = Sculpt.Sight.new(Vector3(0, 0, 1), Vector3(0, 1, 0), Vector3(1, 0, 0)),
		top = Sculpt.Sight.new(Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 1, 0)),
		front_corner = Sculpt.Sight.new(Vector3(1, 0, 1), Vector3(0, 1, 0), Vector3(1, 0, -1), Vector2(-nose, 0)),
		rear_corner = Sculpt.Sight.new(Vector3(1, 0, -1), Vector3(0, 1, 0), Vector3(1, 0, 1), Vector2(tail, 0)),
	}
	panes.resize(8)
	_plan_lid()


# ------------------------------------------------------------ what opens at the back

## Its outline. What lies on the rim of the window at the back follows from that window, and where `at` ends below
## the top of everything it is the plane `from` that it ends at.
func _plan_lid() -> void:
	lid = of.get("lid", {})
	if lid.is_empty():
		return
	var at: Array = [[-3.0, lid.at[0][1], 0.0]] + lid.at
	if lid.kind == "gate" and of.has("rear"):
		var w: Dictionary = of.rear
		for i in 8: # beside the window, and on over the edge of the roof
			var y := lerpf(w.low - 0.02, maxf(w.high, body.c_roof.at(lid.from)), i / 7.0)
			var z := body.c_back.at(y)
			for again in 3:
				z = body.c_back.at(y) - body.c_bow.y * pow((body.c_wide.at(z) - body.c_lean.at(y - body.c_belt.at(z))) / body.c_half, 2.0)
			at.append([body.c_wide.at(z) - body.c_lean.at(y - body.c_belt.at(z)) - float(w.pillar) + 0.035, y, 0.04])
	var top: float = lid.get("top", 4.0)
	at.append([at[-1][0], top, lid.get("round", 0.05) if top < 4.0 else 0.0])
	at.append([-3.0, top, 0.0])
	lid_shape = Sculpt.shape(at, lid.get("round", 0.05))


## How far a place is from the rim of it: negative within.
func lid_at(p: Vector3) -> float:
	if p.z < float(lid.from) - 0.3 or absf(p.x) > 1.6:
		return 1.0
	var q := Vector2(absf(p.x), p.y)
	var off := INF
	for i in lid_shape.size():
		off = minf(off, q.distance_squared_to(Geometry2D.get_closest_point_to_segment(q, lid_shape[i], lid_shape[(i + 1) % lid_shape.size()])))
	off = sqrt(off)
	if Geometry2D.is_point_in_polygon(q, lid_shape):
		off = -off
	if lid.kind == "leaves": # it is two of them, and they meet in the middle
		off = maxf(off, -q.x)
	return Body.most(off, float(lid.from) - p.z, lid.get("round", 0.05))


## The same for what it has inside: not for a floor or a wheel arch, which are further in than that.
func _lid_back(p: Vector3, skin: Object) -> float:
	return maxf(lid_at(p), -0.02 - float(skin.at(p)))


func _lid_number() -> int:
	return LEAF if lid.kind == "leaves" else LID


## Cuts it out of the skin, with a gap all round.
func _cut_lid(s: Sculpt, on: Object) -> void:
	var number := _lid_number()
	var metal := func(x: int) -> bool: return x & 7 == 0 and names[x >> 3] not in ["well", "gone", "under"]
	if not near:
		s.part(lid_at, metal, func(x: int) -> int: return x + number, on)
		return
	var gap: float = of.get("gap", 0.005) * 0.6
	if lid.has("top"): # all of it is on what faces back
		var all := lid_shape
		if lid.kind == "leaves":
			all = Sculpt.both(all, PackedVector2Array([Vector2(0, -9), Vector2(0, 9), Vector2(9, 9), Vector2(9, -9)]))
		var behind := AABB(Vector3(-9, -9, lid.from), Vector3(18, 18, 18))
		s.cut(Sculpt.grown(lid_shape, gap), sights.rear, metal, func(x: int) -> int: return x + GAP, on, behind, 0.2)
		s.cut(Sculpt.grown(all, -gap), sights.rear, func(x: int) -> bool: return x & 7 == GAP, func(x: int) -> int: return x - GAP + number, on, behind, 0.0)
		return
	s.part(func(p: Vector3) -> float: return lid_at(p) - gap, metal, func(x: int) -> int: return x + GAP, on)
	s.part(func(p: Vector3) -> float: return lid_at(p) + gap, func(x: int) -> bool: return x & 7 == GAP, func(x: int) -> int: return x - GAP + number, on)


## What stands on it goes along with it: all that came to `s` after the first `from` triangles, each by itself or `as_one`.
func _along(s: Sculpt, from: int, as_one := false) -> void:
	if lid.is_empty() or lid.kind == "roll":
		return
	var number := _lid_number()
	var mid := Vector3.ZERO
	for t in range(from, s.label.size()):
		mid += s.v[s.idx[t * 3]] / (s.label.size() - from)
	for t in range(from, s.label.size()):
		if s.label[t] & 7 == 0:
			var p := mid if as_one else (s.v[s.idx[t * 3]] + s.v[s.idx[t * 3 + 1]] + s.v[s.idx[t * 3 + 2]]) / 3.0
			if lid_at(p) < 0.0:
				s.label[t] += number if s == half or p.x >= 0.0 else LID


## The room behind it, with the back of the lid itself.
func _boot(skin: Object, to: float) -> void:
	if not near or lid.is_empty() or not lid.has("floor") or lid.kind == "gate":
		return
	var b := Solids.Boot.new()
	b.skin = skin
	b.wells = body.wells if skin == inside else []
	b.deep = of.track - 0.3
	b.floor_ = lid.floor
	b.wide = lid.get("wide", 9.0)
	if lid.kind == "deck": # it goes on below what lies behind the seats
		b.front = lid.front if lid.has("front") else float(of.room.shelf[0]) + 0.05
		b.under = (float(of.room.shelf[1]) if of.room.has("shelf") else 9.0) - 0.04
		b.deck = float(lid.from) - 0.04
	else:
		b.front = lid.front
	var s := Sculpt.skin(b, Vector3(-1.3, 0.0, b.front - 0.15), Vector3(1.3, 3.3, to + 0.1), 0.06)
	s.label.fill(l("boot"))
	s.part(_lid_back.bind(skin), any, into("gone") if lid.kind == "roll" else func(x: int) -> int: return x + _lid_number(), b)
	s.open(is_("gone"), 0.0, into("boot"))
	s.simpler(0.005)
	s = s.copy(any, 0.0, true)
	counts.boot = s.label.size()
	half.add(s)


## Where something stands that one has put in there, and how high one has to lift it for that.
func boot_at() -> Vector4:
	if of.has("bed"):
		return Vector4(-0.17, of.bed[0], of.bed[1], of.bed[2])
	var on: Object = null
	for b: Dictionary in of.get("boxes", []):
		if lid.has("box") and b.get("name", "") == lid.box:
			on = Solids.Chest.new()
			on.mid = Vector3(b.mid[0], b.mid[1], b.mid[2])
			on.size = Vector3(b.size[0], b.size[1], b.size[2])
	var low: float = lid.get("floor", room.floor_)
	return Vector4(-0.17, low, on_skin(sights.rear, Vector2(0.17, low + 0.25), on)[0].z - 0.34, lid.at[0][1])


# ------------------------------------------------------------ labels

func l(name: String, door := 0) -> int:
	var k := names.find(name)
	if k < 0:
		k = names.size()
		names.append(name)
	return k * 8 + door


func is_(name: String) -> Callable:
	var k := l(name) >> 3
	return func(x: int) -> bool: return x >> 3 == k


## The same door, made of something else.
func into(name: String) -> Callable:
	var k := l(name)
	return func(x: int) -> int: return k + (x & 7 if x >= 0 else 0)


static func any(_x: int) -> bool:
	return true


# ------------------------------------------------------------ all of it

func make() -> Array[Piece]:
	var s := Sculpt.skin(body, Vector3(-1.3, 0.0, sights.front_corner.off.x * -1.0 - 0.1), Vector3(body.half + 0.1, 3.0, sights.rear_corner.off.x + 0.1), of.get("step", 0.03) if near else 0.06)
	s.label.fill(l("paint"))
	_wells(s)
	counts.well_holes = s.holes()
	_shell(s)
	for b: Dictionary in of.get("boxes", []):
		_box(b)
	field = body
	_room()
	if not lid.is_empty() and not lid.has("box"):
		_boot(inside, sights.rear_corner.off.x)
	_seats()
	_dash()
	_mirrors()
	_plates()
	if near:
		_handles()
	if of.has("lightbar"):
		_lightbar(of.lightbar)
	_wheels()
	if near and of.has("spare"):
		var was := whole.label.size()
		_spare(of.spare)
		_along(whole, was, true)
	if of.has("screen"):
		_screen(of.screen)
	for e: Dictionary in of.get("sheets", []):
		_sheet(e)
	if near and of.has("wipers"):
		_wipers(of.wipers)
	for e: Dictionary in of.get("extras", []):
		var was := [half.label.size(), whole.label.size()]
		_extra(e)
		_along(half, was[0], true)
		_along(whole, was[1], true)
	return done()


## Where the wheels are there is no skin, but a hollow that goes inward.
func _wells(s: Sculpt) -> void:
	var skirt: float = of.get("skirt", 0.03)
	s.part(func(p: Vector3) -> float: return p.y - body.low.at(p.z) - skirt, any, into("under"), body)
	var deep: float = of.get("well_to", of.track - 0.3) # how near the middle that goes
	for f: Array in body.wells:
		s.part(func(p: Vector3) -> float: return maxf(Vector2(p.z - f[0], p.y - f[1]).length() - f[2], deep - p.x), any, into("gone"), body)
		var line := s.rim(is_("gone"))
		var low := {}
		var arc := {}
		for e in line:
			for i: int in [e.x, e.y]:
				if not low.has(i):
					low[i] = Vector3(deep, s.v[i].y, s.v[i].z)
					var out := Vector2(s.v[i].z - f[0], s.v[i].y - f[1])
					if s.v[i].x > deep + 0.01 and absf(out.length() - f[2]) < 0.01:
						arc[snappedf(atan2(out.x, out.y), 0.001)] = low[i]
		line = line.filter(func(e: Vector3i) -> bool: return s.v[e.x].x > deep + 0.002 or s.v[e.y].x > deep + 0.002)
		s._walls(line, 0.0, into("well"), Vector3.LEFT, low)
		s.open(is_("gone"), 0.0, into("well"))
		var turns := arc.keys()
		turns.sort()
		var hub := s.v.size()
		s.v.append(Vector3(deep, f[1], f[0]))
		s.n.append(Vector3.RIGHT)
		for a: float in turns:
			s.v.append(arc[a])
			s.n.append(Vector3.RIGHT)
		for k in turns.size():
			s._facing(hub, hub + 1 + k, hub + 1 + (k + 1) % turns.size(), l("well"))


# ------------------------------------------------------------ the skin and what is cut out of it

func _sides(at: Array, round_ := 0.03) -> PackedVector2Array:
	return Sculpt.shape(at, round_)


func _shell(s: Sculpt) -> void:
	var later: Array[Callable] = []
	for line: Array in body.lines:
		var c: Body.Bend = line[0]
		s.part(func(p: Vector3) -> float: return p.y - c.at(p.z), is_("paint"), into("paint"), body)
	if of.has("cladding"): # plastic round the wheels and along the sill
		var c: Dictionary = of.cladding
		s.part(func(p: Vector3) -> float: return p.y - float(c.low), is_("paint"), into("trim"), body)
		for f: Array in body.wells:
			s.part(func(p: Vector3) -> float: return Vector2(p.z - f[0], p.y - f[1]).length() - f[2] - float(c.arch), is_("paint"), into("trim"), body)
	var middle: float = of.get("middle", (of.cab[0] + of.cab[1]) * 0.5)
	# The windshield and the window at the back, each in a black frame.
	for k in 2:
		var key: String = ["windshield", "rear"][k]
		if not of.has(key):
			continue
		var w: Dictionary = of[key]
		var sight: Sculpt.Sight = sights.front if k == 0 else sights.rear
		var cabin := AABB(Vector3(-2, body.c_foot, of.cab[0] if k == 0 else middle), Vector3(4, 3, middle - of.cab[0]))
		var frame := _across(w, k, 0.0)
		s.cut(frame, sight, is_("paint"), into("black"), body, cabin)
		if w.has("cowl"):
			s.cut(Sculpt.shape(w.cowl), sights.top, is_("paint"), into("trim"), body)
		var inner := _across(w, k, w.get("frame", 0.035))
		s.cut(inner, sight, is_("black"), into("pane%d" % k), body, cabin)
		windows.append({pane = k, shape = inner, sight = sight, box = cabin})
	# The sides: black where the windows are, then the doors, and the windows in both.
	var dlo := PackedVector2Array()
	if of.has("glass"):
		dlo = Sculpt.shape(of.glass)
		s.cut(dlo, sights.side, is_("paint"), into(of.get("pillars", "black")), body, ALL, FLANK)
		if of.has("belt_trim"):
			pass
	if of.has("cockpit"):
		s.cut(Sculpt.shape(of.cockpit), sights.top, any, into("gone"), body, AABB(Vector3(-9, 0.5, -9), Vector3(18, 9, 18)), 0.3)
	var gap: float = of.get("gap", 0.005)
	var solid := func(x: int) -> bool: return x & 7 == 0 and names[x >> 3] not in ["well", "pane0", "pane1", "gone"]
	for d: Array in of.get("doors", []):
		var door := Sculpt.shape(d)
		if of.has("glass") and of.has("belt"): # above that they end within the black frame of the windows
			var low := Sculpt.both(door, PackedVector2Array([Vector2(-9, -9), Vector2(-9, of.belt), Vector2(9, of.belt), Vector2(9, -9)]))
			var all := Geometry2D.merge_polygons(low, Sculpt.both(door, Sculpt.grown(dlo, -0.005)))
			door = all[0]
			for q in all:
				if Sculpt._area(q) > Sculpt._area(door):
					door = q
		doors.append(door)
	for k in doors.size():
		var number := 2 + k * 2
		if of.has("cockpit"): # the rail on top of them goes along
			var off := _beside(doors[k])
			if near:
				s.part(func(p: Vector3) -> float: return off.call(p) - gap * 0.5, solid, func(x: int) -> int: return x + GAP, body)
				s.part(func(p: Vector3) -> float: return off.call(p) + gap * 0.5, func(x: int) -> bool: return x & 7 == GAP, func(x: int) -> int: return x - GAP + number, body)
			else:
				s.part(off, solid, func(x: int) -> int: return x + number, body)
		elif near:
			s.cut(Sculpt.grown(doors[k], gap * 0.5), sights.side, solid, func(x: int) -> int: return x + GAP, body, ALL, FLANK)
			s.cut(Sculpt.grown(doors[k], -gap * 0.5), sights.side, func(x: int) -> bool: return x & 7 == GAP, func(x: int) -> int: return x - GAP + number, body, ALL, 0.0)
		else:
			s.cut(doors[k], sights.side, solid, func(x: int) -> int: return x + number, body, ALL, FLANK)
	for k in (of.get("side_windows", []) as Array).size():
		var w: Dictionary = of.side_windows[k]
		var shape := Sculpt.grown(dlo, -float(w.get("frame", 0.016)))
		if w.has("door"):
			shape = Sculpt.both(shape, Sculpt.grown(doors[w.door], -float(w.get("pillar", 0.03))))
		if w.has("from"):
			shape = Sculpt.both(shape, PackedVector2Array([Vector2(w.from, -1), Vector2(w.from, 4), Vector2(w.to, 4), Vector2(w.to, -1)]))
		if w.has("at"):
			shape = Sculpt.shape(w.at)
		s.cut(shape, sights.side, func(x: int) -> bool: return x & 7 != GAP, into("pane%d" % w.pane), body, ALL, FLANK)
		windows.append({pane = w.pane, shape = shape, sight = sights.side, box = AABB(Vector3(-5, -5, -5), Vector3(10, 10, 10)), door = (w.door * 2 + 2) if w.has("door") else 0})
	if not lid.is_empty() and not lid.has("box"):
		_cut_lid(s, body)
	for f: Dictionary in _usual() + of.get("features", []):
		_feature(s, f, later)
	counts.cut_holes = s.holes()
	# Now that all is cut, what is open is opened, and what is lower is lowered.
	if body.has_cabin: # the lining of the pillars and the roof: the skin once more, from inside
		var r: Dictionary = of.room
		var plate := s.copy(func(x: int) -> bool: return not names[x >> 3].begins_with("pane") and names[x >> 3] != "well", THIN, true, AABB(Vector3(-2, body.c_belt.at(0.0) - 0.09, r.front), Vector3(4, 3, _back() - r.front)))
		for t in plate.label.size():
			plate.label[t] = l("liner", plate.label[t] & 7 if plate.label[t] & 7 != GAP else 0)
		plate.simpler(0.0015 if near else 0.008)
		counts.plate = plate.label.size()
		half.add(plate)
	if near and not doors.is_empty():
		half.add(_seal(s))
		s.open(func(x: int) -> bool: return x & 7 == GAP, 0.006, into("edge"), Vector3.ZERO, inside)
		_meeting(s)
	for w in windows:
		var name := "pane%d" % w.pane
		var glass := s.copy(is_(name), 0.004)
		glass.simpler(0.0008 if near else 0.004)
		half.add(glass)
		s.open(is_(name), THIN + 0.006, into("trim"))
	if of.has("cockpit"):
		s.open(is_("gone"), THICK, into("dash"), Vector3.DOWN)
	for c in later:
		c.call()
	counts.holes_before = s.holes()
	counts.shell_before = s.label.size()
	counts.lines_before = Array(s.label).filter(is_("line")).size()
	for t in s.label.size(): # nobody sees how the light falls on those
		if names[s.label[t] >> 3] in ["under", "well", "line"]:
			for k in 3:
				s.v.append(s.v[s.idx[t * 3 + k]])
				s.n.append(Vector3.DOWN if names[s.label[t] >> 3] != "line" else Vector3.UP)
				s.idx[t * 3 + k] = s.v.size() - 1
	s.simpler(of.get("fine", 0.0011) if near else 0.004, of.get("light", 0.18) if near else 0.12)
	counts.lines = Array(s.label).filter(is_("line")).size()
	counts.shell = s.label.size()
	counts.holes = s.holes()
	half.add(s)


## What one sees in the gaps: black, a little below the skin. Where two doors meet in the middle it is on those.
func _seal(s: Sculpt) -> Sculpt:
	var out: Sculpt = s.copy(func(x: int) -> bool: return x & 7 == GAP, 0.03)
	out.label.fill(l("line"))
	_meeting(out)
	out.simpler(0.002)
	return out


## Where two doors meet in the middle, what is between them belongs to them.
func _meeting(s: Sculpt) -> void:
	if lid.get("kind", "") != "leaves":
		return
	for t in s.label.size():
		if s.label[t] & 7 == 0 and s.label[t] >> 3 in [l("line") >> 3, l("edge") >> 3]:
			var p := (s.v[s.idx[t * 3]] + s.v[s.idx[t * 3 + 1]] + s.v[s.idx[t * 3 + 2]]) / 3.0
			if p.x < 0.015 and p.z > float(lid.from) and p.y > float(lid.at[0][1]) + 0.002 and p.y < float(lid.top) - 0.002:
				s.label[t] += LEAF


## How far a place on the right is from the rim of that shape as seen from the side: negative within it.
static func _beside(shape: PackedVector2Array) -> Callable:
	return func(p: Vector3) -> float:
		if p.x < 0.45:
			return 1.0
		var q := Vector2(p.z, p.y)
		var off := INF
		for i in shape.size():
			off = minf(off, q.distance_to(Geometry2D.get_closest_point_to_segment(q, shape[i], shape[(i + 1) % shape.size()])))
		return -off if Geometry2D.is_point_in_polygon(q, shape) else off


## The outline of a window that goes right across: as wide as the cabin is there, less its pillars.
func _across(w: Dictionary, k: int, less: float) -> PackedVector2Array:
	var right := PackedVector2Array()
	var low: float = w.low + less * 0.6
	var high: float = w.high - less * 0.6
	var curve: Body.Bend = body.c_glass if k == 0 else body.c_back
	for i in 9:
		var y := lerpf(low, high, i / 8.0)
		var z := curve.at(y)
		for again in 3: # further back at the side
			var x := body.c_wide.at(z) - body.c_lean.at(y - body.c_belt.at(z))
			var bent := (body.c_bow.x if k == 0 else -body.c_bow.y) * pow(x / body.c_half, 2.0)
			z = curve.at(y) + bent
		right.append(Vector2(body.c_wide.at(z) - body.c_lean.at(y - body.c_belt.at(z)) - w.pillar - less, y))
	var r: float = w.get("round", 0.05)
	var at: Array = [[-0.4, low - w.get("sag", 0.0) * 0.0, 0.0]]
	at.append([right[0].x, low - w.get("sag", 0.02), r])
	for i in range(1, 8):
		at.append([right[i].x, right[i].y, 0.1])
	at.append([right[8].x, high - w.get("drop", 0.03), r])
	at.append([right[8].x * 0.5, high - w.get("drop", 0.03) * 0.25, 0.3])
	at.append([-0.4, high, 0.0])
	return Sculpt.shape(at)


## Anything else that is cut into the skin.
func _feature(s: Sculpt, f: Dictionary, later: Array[Callable]) -> void:
	if f.get("only_near", false) and not near:
		return
	if f.has("doors"): # all of them, as far as they are metal
		for t in s.label.size():
			if s.label[t] & 7 in f.get("those", [1, 2, 3, 4]) and s.label[t] >> 3 == l("paint") >> 3:
				s.label[t] = l(f.doors, s.label[t] & 7)
		return
	var sight: Sculpt.Sight = sights[f.see]
	var box := AABB(Vector3(-9, -9, -9), Vector3(18, 18, 18))
	if f.has("box"):
		box = AABB(Vector3(-9, f.box[0], f.box[2]), Vector3(18, f.box[1] - f.box[0], f.box[3] - f.box[2]))
	if f.has("line"):
		if near:
			var all := Sculpt.line(f.line, f.get("round", 0.04))
			var halves: Array[PackedVector2Array] = [all]
			if all[0].distance_to(all[-1]) < 0.001: # one that goes all round
				halves = [all.slice(0, all.size() / 2 + 1), all.slice(all.size() / 2)]
			for h in halves:
				s.cut(Sculpt.stroke(h, f.get("wide", 0.005)), sight, _but(["gone", "line", "well"], true), into("line"), field, box, 0.15)
			if not _lined:
				_lined = true
				later.append(_lines.bind(s))
		return
	var what: String = f.get("kind", "livery")
	var on: Array = f.get("on", ["paint", "trim", "black", "under"])
	var shape := Sculpt.shape(f.at, f.get("round", 0.03))
	if f.has("picture"):
		var own := "%s@%d" % [what, _cuts]
		_cuts += 1
		stuff[own] = [stuff[on[0]][0], stuff[on[0]][1], stuff[on[0]][2], 0.0] if not f.has("tint") else [LIVERY, f.tint, stuff[on[0]][2], 0.0]
		var rect := Rect2(shape[0], Vector2.ZERO)
		for q in shape:
			rect = rect.expand(q)
		signs[own] = [f.see, rect, f.picture]
		s.cut(shape, sight, _among(on), into(own), field, box)
		return
	if f.has("frame"):
		s.cut(Sculpt.grown(shape, f.frame[1]), sight, _among(on), into(f.frame[0]), field, box)
		on = on + [f.frame[0]]
	var deep: float = f.get("deep", 0.0)
	if deep > 0.0 and near:
		var own := "%s@%d" % [what, _cuts] # a place of its own, or two beside each other would sink as one
		_cuts += 1
		stuff[own] = stuff[what]
		s.cut(shape, sight, _among(on), into(own), field, box)
		later.append(_lower.bind(s, own, f, shape))
		for e: Dictionary in f.get("parts", []):
			s.cut(Sculpt.shape(e.at, e.get("round", 0.02)), sight, is_(own), into(e.kind), field, box)
			var both_ := _among([own, e.kind])
			later[-1] = _lower.bind(s, own, f, shape, both_)
	else:
		s.cut(shape, sight, _among(on), into(what if near else f.get("far", what)), field, box)
		for e: Dictionary in f.get("parts", []):
			s.cut(Sculpt.shape(e.at, e.get("round", 0.02)), sight, is_(what if near else f.get("far", what)), into(e.kind), field, box)


## Lowers what was cut out, and puts in it what belongs there.
func _lower(s: Sculpt, own: String, f: Dictionary, shape: PackedVector2Array, all := Callable()) -> void:
	if not all.is_valid():
		all = is_(own)
	if f.get("lens", false):
		var cover := s.copy(all, 0.0015)
		for t in cover.label.size():
			cover.label[t] = l("lens", cover.label[t] & 7)
		cover.simpler(0.001)
		half.add(cover)
	var same := func(x: int) -> int: return x
	s.sink(all, f.deep, into(f.get("walls", "line")), same, Vector3.DOWN if f.see == "top" and f.deep > 0.1 else Vector3.ZERO)
	var sight: Sculpt.Sight = sights[f.see]
	var was := half.label.size()
	for b: Dictionary in f.get("bars", []):
		_bars(shape, sight, b)
	for b: Array in f.get("bulbs", []):
		_bulb(sight, Vector2(b[0], b[1]), b[2], f.deep)
	for b: Dictionary in f.get("strips", []):
		_strip(sight, Sculpt.line(b.at, b.get("round", 0.05)), b.get("wide", 0.012), b.get("sunk", 0.012), b.get("kind", "day"), b.get("thick", 0.008))
	if f.get("rolls", false): # the door of a truck, with all that is on it
		for t in s.label.size():
			if all.call(s.label[t]):
				s.label[t] += LID
		for t in range(was, half.label.size()):
			half.label[t] += LID
	elif field == body or not lid.is_empty() and lid.has("box"):
		_along(half, was)


## Where somebody who looks along there sees the skin, and which way it faces.
func on_skin(sight: Sculpt.Sight, at: Vector2, room: Object = null) -> Array[Vector3]:
	var p := sight.a * (at.x - sight.off.x) / sight.a.length_squared() + sight.b * (at.y - sight.off.y) / sight.b.length_squared()
	p += sight.to * (4.0 - p.dot(sight.to))
	var on: Object = field if room == null else room
	for again in 90:
		var d: float = on.at(p)
		if d < 0.0002 or d > 5.0:
			break
		p -= sight.to * minf(d * 0.85, 0.2) # further off the formula is not to be trusted
	return [p, Sculpt.slope(on, p).normalized()]


## Bars across an opening: `every` so often, so `high`, and so far behind the skin.
func _bars(shape: PackedVector2Array, sight: Sculpt.Sight, b: Dictionary) -> void:
	var box := Rect2(shape[0], Vector2.ZERO)
	for q in shape:
		box = box.expand(q)
	var up: bool = b.get("upright", false)
	var from := box.position.x if up else box.position.y
	var to := box.end.x if up else box.end.y
	from = maxf(from, 0.0) if up else from
	var many := maxi(roundi((to - from) / float(b.every)), 1)
	for k in range(0 if up and from <= 0.0 else 1, many):
		var c := from + (to - from) * k / many
		var those := PackedVector2Array()
		var a := box.position.y if up else maxf(box.position.x, 0.0)
		var e := box.end.y if up else box.end.x
		var steps := ceili((e - a) / 0.01)
		var lo := INF
		var hi := -INF
		for i in steps + 1:
			var t := lerpf(a, e, i / float(steps))
			if t <= float(b.get("until", 9.0)) and Geometry2D.is_point_in_polygon(Vector2(c, t) if up else Vector2(t, c), shape):
				lo = minf(lo, t)
				hi = maxf(hi, t)
		if hi - lo < 0.02:
			continue
		var parts := maxi(ceili((hi - lo) / 0.12), 1)
		for i in parts + 1:
			var t := lerpf(lo, hi, i / float(parts))
			those.append(Vector2(c, t) if up else Vector2(t, c))
		_strip(sight, those, b.high, b.get("sunk", 0.008), b.get("kind", "black"), b.get("thick", 0.012))


## A bar along a line on the skin, so wide, so far behind it or before it.
func _strip(sight: Sculpt.Sight, along: PackedVector2Array, wide: float, in_: float, what: String, thick := 0.008, door := 0, into_ := half) -> void:
	var rows: Array[PackedVector3Array] = []
	for k in along.size():
		var on := on_skin(sight, along[k])
		var way := along[mini(k + 1, along.size() - 1)] - along[maxi(k - 1, 0)]
		var ahead := (sight.a * way.x / sight.a.length_squared() + sight.b * way.y / sight.b.length_squared()).normalized()
		ahead = (ahead - on[1] * ahead.dot(on[1])).normalized()
		var side := on[1].cross(ahead) * wide * 0.5
		var p := on[0] - on[1] * in_
		if absf(along[k].x) < 0.001 and sight.a.z == 0.0 and sight.a.x == 1.0:
			p.x = 0.0
		rows.append(PackedVector3Array([p - side - on[1] * thick, p - side, p + side, p + side - on[1] * thick, on[1], side.normalized()]))
	for k in rows.size() - 1:
		var a := rows[k]
		var b := rows[k + 1]
		for f in 3:
			var from := into_.v.size()
			for r in [a, b]:
				for c in 2:
					into_.v.append(r[f + c])
					into_.n.append([(r[4] * 0.35 - r[5]).normalized(), (r[4] + r[5] * (c - 0.5) * 0.9).normalized(), (r[4] * 0.35 + r[5]).normalized()][f])
			into_._facing(from, from + 2, from + 1, l(what, door))
			into_._facing(from + 2, from + 3, from + 1, l(what, door))
	for k: int in [0, rows.size() - 1]:
		var r := rows[k]
		var out := (r[1] - rows[1 if k == 0 else k - 1][1]).normalized()
		if absf(r[1].x) < 0.001:
			continue
		var from := into_.v.size()
		for c in 4:
			into_.v.append(r[c])
			into_.n.append(out)
		into_._facing(from, from + 1, from + 2, l(what, door))
		into_._facing(from, from + 2, from + 3, l(what, door))


## A round lamp behind the glass: a bright ring and a lens in it.
func _bulb(sight: Sculpt.Sight, at: Vector2, r: float, deep: float) -> void:
	var on := on_skin(sight, at)
	var out := (Vector3(0, 0, signf(on[1].z)) * 0.75 + on[1] * 0.25).normalized()
	var mid := on[0] - on[1] * deep * 0.55
	_round(half, mid, out, r, deep * 0.5, "chrome", "head")


## A short pipe with a lens in it.
func _round(s: Sculpt, mid: Vector3, out: Vector3, r: float, deep: float, ring: String, lens: String, many := 12) -> void:
	var side := out.cross(Vector3.UP if absf(out.y) < 0.9 else Vector3.RIGHT).normalized()
	var up := side.cross(out)
	var from := s.v.size()
	for k in many:
		var w := side * cos(k * TAU / many) + up * sin(k * TAU / many)
		for p: Array in [[w * r * 1.16 - out * deep, w], [w * r * 1.16, (w + out).normalized()], [w * r, out], [w * r * 0.97, (w * 0.8 + out).normalized()], [w * r * 0.55 + out * r * 0.22, (w * 0.4 + out).normalized()]]:
			s.v.append(mid + p[0])
			s.n.append(p[1])
	s.v.append(mid + out * r * 0.3)
	s.n.append(out)
	for k in many:
		var a := from + k * 5
		var b := from + (k + 1) % many * 5
		for i: int in [0, 1, 3]:
			s._facing(a + i, b + i, a + i + 1, l(ring if i < 3 else lens))
			s._facing(b + i, b + i + 1, a + i + 1, l(ring if i < 3 else lens))
		s._facing(a + 4, b + 4, from + many * 5, l(lens))


func _lines(s: Sculpt) -> void:
	s.sink(is_("line"), 0.007, into("line"), into("line"))


func _among(those: Array) -> Callable:
	var k := those.map(func(x: String) -> int: return l(x) >> 3)
	return func(x: int) -> bool: return x >> 3 in k and x & 7 != GAP


func _but(those: Array, _gap: bool) -> Callable:
	var k := those.map(func(x: String) -> int: return l(x) >> 3)
	return func(x: int) -> bool: return x >> 3 not in k and x & 7 != GAP


# ------------------------------------------------------------ inside

var room: Solids.Room

## The lining: what one sees of a car from its seats, and of its doors when they are open.
func _room() -> void:
	_lining()


## How far back the room with the seats goes: as far as what opens there, or only to where the trunk begins.
func _back() -> float:
	if lid.get("kind", "") in ["gate", "door"]:
		return 9.0
	return minf(of.room.back, float(lid.from) - 0.08) if lid.get("kind", "") == "deck" else float(of.room.back)


func _lining() -> void:
	var r: Dictionary = of.room
	room = Solids.Room.new()
	room.skin = inside
	room.wells = body.wells
	room.deep = of.track - 0.3
	room.front = r.front
	room.back = _back()
	room.wide = r.get("wide", 9.0)
	room.floor_ = r.get("floor", 0.2)
	room.shelf = Vector2(r.shelf[0], r.shelf[1]) if r.has("shelf") else room.shelf
	if lid.get("kind", "") == "gate" and r.has("shelf"): # one sees how far down it goes there
		room.shelf.y = lid.floor
	room.nose = Vector2(r.nose[0], r.nose[1]) if r.has("nose") else room.nose
	var s := Sculpt.skin(room, Vector3(-1.3, 0.0, room.front - 0.15), Vector3(body.half + 0.1, 3.0, minf(room.back, sights.rear_corner.off.x) + 0.15), 0.05 if near else 0.1)
	s.label.fill(l("card"))
	if body.has_cabin: # above that there is the lining of the pillars
		var wall: float = float(r.back) - 0.07 if r.get("wall", false) else 9.0 # the one between the cab and what is behind it stays
		s.part(func(p: Vector3) -> float: return maxf(body.c_belt.at(p.z) + 0.012 - p.y, p.z - wall), any, into("gone"), room)
	for w in windows:
		s.cut(w.shape, w.sight, any, into("gone"), room, w.box, 0.05 if w.pane < 2 else FLANK)
	if of.has("cockpit"):
		s.cut(Sculpt.shape(of.cockpit), sights.top, any, into("gone"), room, AABB(Vector3(-9, 0.6, -9), Vector3(18, 9, 18)), -9.0)
	for k in doors.size():
		var still := func(x: int) -> bool: return x & 7 == 0 and x >> 3 != l("gone") >> 3
		if of.has("cockpit"):
			s.part(_beside(doors[k]), still, func(x: int) -> int: return x + 2 + k * 2, room)
		else:
			s.cut(doors[k], sights.side, still, func(x: int) -> int: return x + 2 + k * 2, room, ALL, FLANK)
	if lid.get("kind", "") in ["gate", "door"]:
		s.part(_lid_back.bind(inside), func(x: int) -> bool: return x & 7 == 0 and x >> 3 != l("gone") >> 3, func(x: int) -> int: return x + LID, room)
		if r.has("shelf"): # what is behind the last seats is the trunk
			s.part(func(p: Vector3) -> float: return float(r.shelf[0]) + 0.06 - p.z, func(x: int) -> bool: return x == l("card"), into("boot"), room)
	s.open(is_("gone"), 0.0, into("card"))
	for t in s.label.size():
		if s.label[t] & 7 == 0 and s.label[t] >> 3 == l("card") >> 3 and s.n[s.idx[t * 3]].y + s.n[s.idx[t * 3 + 1]].y + s.n[s.idx[t * 3 + 2]].y < -2.4:
			s.label[t] = l("floor")
	s.simpler(0.004 if near else 0.015)
	s = s.copy(any, 0.0, true)
	counts.room = s.label.size()
	half.add(s)
	if near: # what stands between two doors
		for k in doors.size():
			_post(of.seams[k + 1], k == doors.size() - 1)


func _post(z: float, last: bool) -> void:
	var rows: Array[PackedVector3Array] = []
	var high: float = of.get("post", 1.3)
	for k in 7:
		var y := lerpf(room.floor_, high, k / 6.0)
		var p := on_skin(sights.side, Vector2(z, y), room)[0]
		if p.x < 0.3: # no longer inside
			break
		var w := 0.05 if not last else 0.06
		rows.append(PackedVector3Array([Vector3(p.x - 0.006, y, z - w), Vector3(p.x - 0.006, y, z + w), Vector3(p.x - 0.045, y, z + w * 0.7), Vector3(p.x - 0.045, y, z - w * 0.7)]))
	var outs: Array[Vector3] = [Vector3.RIGHT, Vector3.BACK, Vector3.LEFT, Vector3.FORWARD]
	for k in rows.size() - 1:
		for f in 4:
			var from := half.v.size()
			for r in [rows[k], rows[k + 1]]:
				for c in 2:
					half.v.append(r[(f + c) % 4])
					half.n.append(outs[f])
			var what := l("card")
			half._facing(from, from + 2, from + 1, what)
			half._facing(from + 2, from + 3, from + 1, what)


func _seats() -> void:
	for k in (of.seats as Array).size():
		var at: Array = of.seats[k]
		var e := Solids.Seat.new()
		e.hips = Vector3(at[0], at[1], at[2])
		e.lean = at[3] if at.size() > 4 and at[4] == "own" else maxf(at[3], 0.22)
		e.low = room.floor_
		var about: Dictionary = of.get("seat", {})
		for key: String in about:
			e.set(key, about[key])
		if k > 0:
			e.bench = at[0]
			e.long = 0.46
			e.thick = 0.16
			e.puff = 0.02
			for key: String in of.get("bench", {}):
				e.set(key, of.bench[key])
		var s := Sculpt.skin(e, Vector3(0.0 if k > 0 else at[0] - 0.36, e.low - 0.05, at[2] - 0.55), Vector3(at[0] + 0.36, at[1] + 1.05, at[2] + 0.65), 0.03 if near else 0.07, k > 0)
		s.label.fill(l("seat"))
		s.simpler(of.get("seat_fine", 0.0035) if near else 0.015)
		counts["seat%d" % k] = s.label.size()
		half.add(s)


func _dash() -> void:
	var about: Dictionary = of.dash
	var e := Solids.Dash.new()
	e.body = body
	for key: String in about:
		e.set(key, about[key])
	e.low = room.floor_
	e.wheel = of.steering
	e.front = room.front
	e.side = body.half
	var s := Sculpt.skin(e, Vector3(-e.side - 0.06, e.low - 0.05, e.front - 0.06), Vector3(e.side + 0.06, e.top + 0.15, maxf(e.console.z, e.face) + 0.1), 0.045 if near else 0.1, false)
	s.label.fill(l("dash"))
	s.simpler(0.005 if near else 0.015)
	counts.dash = s.label.size()
	whole.add(s)
	# the instruments, and a screen in the middle
	var at: Vector3 = of.steering
	if near:
		_tablet(Vector3(at.x, e.top - 0.045, e.face + 0.03), Vector3(0, 0.25, 1), Vector2(0.15, 0.045), "screen")
		if about.get("screen", true):
			_tablet(Vector3(0, e.top - 0.05, e.face + 0.035), Vector3(0, 0.1, 1), Vector2(0.13, 0.075), "screen")
	_steering(at, of.get("tilt", 0.42))


func _tablet(mid: Vector3, out: Vector3, size: Vector2, what: String) -> void:
	out = out.normalized()
	var side := Vector3.UP.cross(out).normalized()
	var up := out.cross(side)
	_block([mid - side * size.x - up * size.y, mid + side * size.x - up * size.y, mid + side * size.x + up * size.y, mid - side * size.x + up * size.y], out * 0.008, "dash")
	var from := whole.v.size()
	for c: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		whole.v.append(mid + side * c.x * (size.x - 0.006) + up * c.y * (size.y - 0.006) + out * 0.009)
		whole.n.append(out)
	whole._facing(from, from + 1, from + 2, l(what))
	whole._facing(from, from + 2, from + 3, l(what))


## The steering wheel: a ring, three spokes and a hub, on a column.
func _steering(mid: Vector3, tilt: float) -> void:
	var out := Vector3(0, sin(tilt), cos(tilt))
	var side := Vector3.RIGHT
	var up := out.cross(side)
	var r: float = of.get("wheel_r", 0.18)
	var many := 24 if near else 10
	var round_ := 6 if near else 3
	var from := whole.v.size()
	for k in many:
		var w := side * cos(k * TAU / many) + up * sin(k * TAU / many)
		for i in round_:
			var n := w * cos(i * TAU / round_) + out * sin(i * TAU / round_)
			whole.v.append(mid + w * r + n * 0.014)
			whole.n.append(n)
	for k in many:
		for i in round_:
			var a := from + k * round_ + i
			var b := from + (k + 1) % many * round_ + i
			var c := from + k * round_ + (i + 1) % round_
			var d := from + (k + 1) % many * round_ + (i + 1) % round_
			whole._facing(a, b, c, l("dash"))
			whole._facing(b, d, c, l("dash"))
	for w: Vector3 in [side, -side, -up]:
		var across := w.cross(out) * 0.018
		_block([mid + w * 0.03 - across, mid + w * 0.03 + across, mid + w * r + across, mid + w * r - across], out * 0.006, "dash" if w != -up else "steel")
	_round(whole, mid + out * 0.008, out, 0.05, 0.07, "dash", "dash", 10 if near else 6)
	_block([mid - side * 0.03, mid + side * 0.03, mid + side * 0.03 - out * 0.3, mid - side * 0.03 - out * 0.3], up * 0.03, "dash")


## A flat thing with four corners, so thick to both sides.
func _block(q: Array, thick: Vector3, what: String, into_ := whole, door := 0) -> void:
	var mid: Vector3 = (q[0] + q[1] + q[2] + q[3]) / 4.0
	var faces: Array = [[q[0] + thick, q[1] + thick, q[2] + thick, q[3] + thick], [q[0] - thick, q[1] - thick, q[2] - thick, q[3] - thick]]
	for k in 4:
		faces.append([q[k] + thick, q[(k + 1) % 4] + thick, q[(k + 1) % 4] - thick, q[k] - thick])
	for f: Array in faces:
		var n: Vector3 = (f[1] - f[0]).cross(f[2] - f[0]).normalized()
		n *= signf(n.dot((f[0] + f[1] + f[2] + f[3]) / 4.0 - mid))
		var from := into_.v.size()
		for p: Vector3 in f:
			into_.v.append(p)
			into_.n.append(n)
		into_._facing(from, from + 1, from + 2, l(what, door))
		into_._facing(from, from + 2, from + 3, l(what, door))


# ------------------------------------------------------------ outside

## Both outside mirrors. They are on the doors, and go along when those open.
func _mirrors() -> void:
	if not of.has("mirror"):
		return
	var w: Dictionary = of.mirror
	var mid := Vector3(w.at[0], w.at[1], w.at[2])
	var size := Vector3(w.size[0], w.size[1], w.size[2]) if w.has("size") else Vector3(0.115, 0.075, 0.07)
	var e := Solids.Egg.new(mid, size, w.get("power", 2.8))
	e.flat = Plane(Vector3(-0.12, 0, 1).normalized(), mid + Vector3(0, 0, 0.02))
	var s := Sculpt.skin(e, mid - size * 1.2, mid + size * 1.2, 0.022 if near else 0.06, false)
	s.label.fill(l("%s|mirror" % w.get("kind", "paint"), 2 if not doors.is_empty() else 0))
	var edge := PackedVector2Array()
	for k in (28 if near else 10):
		var way := Vector2.from_angle(TAU * k / (28.0 if near else 10.0))
		edge.append(Vector2(mid.x, mid.y) + Vector2(signf(way.x) * pow(absf(way.x), 0.6) * size.x, signf(way.y) * pow(absf(way.y), 0.6) * size.y) * 0.84)
	s.cut(edge, sights.rear, any, into("mirror|mirror"), null, ALL, 0.5)
	if near:
		s.sink(is_("mirror|mirror"), 0.006, into("black|mirror"), into("mirror|mirror"), Vector3.FORWARD)
		for t in s.label.size():
			if s.label[t] >> 3 == l("mirror|mirror") >> 3:
				for k in 3:
					s.n[s.idx[t * 3 + k]] = Vector3(-0.12, 0.1, 1).normalized()
	s.simpler((0.0012 if w.get("kind", "paint") != "chrome" else 0.0005) if near else 0.006)
	counts.mirror = s.label.size()
	half.add(s)
	var from_: float = mid.z + w.get("foot", -0.02)
	var foot := on_skin(sights.side, Vector2(from_, mid.y - size.y * 0.8 if body.has_cabin else minf(mid.y - size.y * 0.8, body.top_at(from_) - 0.05)))[0]
	var arm := mid + Vector3(-size.x * 0.5, -size.y * 0.6, -0.01)
	_block([foot + Vector3(-0.02, 0, -0.045), foot + Vector3(-0.02, 0, 0.03), arm + Vector3(0, 0, 0.02), arm + Vector3(0, 0, -0.03)], Vector3(0, 0.012, 0), "trim|mirror", half, 2 if not doors.is_empty() else 0)


## Something that is not on every car.
func _extra(e: Dictionary) -> void:
	if e.get("only_near", true) and not near:
		return
	var door: int = e.get("door", 0)
	if e.has("egg"):
		var at := Vector3(e.egg[0], e.egg[1], e.egg[2])
		var size := Vector3(e.size[0], e.size[1], e.size[2])
		if e.get("on", "") == "side": # as far out as the skin is there
			at = on_skin(sights.side, Vector2(at.z, at.y))[0] + Vector3(at.x, 0, 0)
		elif e.get("on", "") == "top":
			at = on_skin(sights.top, Vector2(at.z, at.x))[0] + Vector3(0, at.y, 0)
		var s := Sculpt.skin(Solids.Egg.new(at, size, e.get("power", 2.5), Basis.from_euler(Vector3(e.get("pitch", 0.0), e.get("yaw", 0.0), e.get("roll", 0.0)))), at - Vector3.ONE * size.length(), at + Vector3.ONE * size.length(), e.get("step", minf(size.x, minf(size.y, size.z)) * 0.7), false)
		s.label.fill(l(e.kind if stuff.has(e.kind) else "white|sign", door))
		if e.has("picture"): # on what faces ahead and back
			for k in 2:
				var own := "livery@%s%d" % [e.picture, k]
				stuff[own] = [LIVERY, "ffffff", 0.9, 0.0]
				signs[own] = [["front", "rear"][k], Rect2(at.x - size.x, at.y - size.y, size.x * 2.0, size.y * 2.0), e.picture]
				for t in s.label.size():
					if (s.n[s.idx[t * 3]] + s.n[s.idx[t * 3 + 1]] + s.n[s.idx[t * 3 + 2]]).z * [-1.0, 1.0][k] > 1.8:
						s.label[t] = l(own)
		s.simpler(e.get("fine", 0.0015) if near else 0.008)
		(half if e.get("twice", true) else whole).add(s)
	elif e.has("bell"): # the nozzle of a jet: one looks into it
		var mid := Vector3(e.bell[0], e.bell[1], e.bell[2])
		for row: Array in [[0.0, 1.14, -1.6, 1.14, e.kind], [0.0, 1.0, 0.0, 1.14, e.kind], [-1.5, 0.66, 0.0, 1.0, e.kind], [-1.5, 0.0, -1.5, 0.66, "dark"]]:
			_cone(mid, float(row[0]) * e.r, float(row[1]) * e.r, float(row[2]) * e.r, float(row[3]) * e.r, row[4])
	elif e.has("pipe"):
		_round(half if e.get("twice", true) else whole, Vector3(e.pipe[0], e.pipe[1], e.pipe[2]), Vector3(0, 0, 1), e.r, e.get("deep", 0.1), e.get("kind", "chrome"), "dark", 12)
	elif e.has("strip"):
		_strip(sights[e.see], Sculpt.line(e.strip, e.get("round", 0.05)), e.wide, e.get("sunk", -0.004), e.kind, e.get("thick", 0.008), door, half if e.get("twice", true) else whole)
	elif e.has("rail"): # along the roof, from where to where
		var along: Array = []
		for k in 9:
			var on := on_skin(sights.top, Vector2(lerpf(e.rail[0], e.rail[1], k / 8.0), e.x))[0]
			along.append(on + Vector3(0, float(e.up) if k > 0 and k < 8 else -0.005, 0))
		_tube(along, e.r, e.kind, 6)
	elif e.has("tube"):
		_tube(e.tube.map(func(p: Array) -> Vector3: return Vector3(p[0], p[1], p[2])), e.r, e.kind, e.get("many", 8) if near else 5, half if e.get("twice", true) else whole, door)
	elif e.has("block"):
		var q: Array = e.block.map(func(p: Array) -> Vector3: return Vector3(p[0], p[1], p[2]))
		_block(q, Vector3(e.thick[0], e.thick[1], e.thick[2]), e.kind, half if e.get("twice", true) else whole, door)


## A piece of a cone about a line along the car, seen from behind: from so far back and so wide to so far back and so wide.
func _cone(mid: Vector3, z0: float, r0: float, z1: float, r1: float, what: String, many := 16) -> void:
	var from := half.v.size()
	var out := Vector2(-(z1 - z0), r1 - r0).normalized()
	out = out if out.y > 0.0 or is_zero_approx(out.y) and out.x > 0.0 else -out
	for i in many:
		var d := Vector3(cos(i * TAU / many), sin(i * TAU / many), 0)
		for q: Vector2 in [Vector2(z0, r0), Vector2(z1, r1)]:
			half.v.append(mid + d * q.y + Vector3(0, 0, q.x))
			half.n.append(d * out.x + Vector3(0, 0, out.y))
	for i in many:
		var a := from + i * 2
		var b := from + (i + 1) % many * 2
		half._facing(a, b, a + 1, l(what))
		half._facing(b, b + 1, a + 1, l(what))


## What nearly all of them have, in short: the handles of the doors, the flap over the tank, lights to the side.
func _usual() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for h: Array in of.get("handles", []): # how far back, how high, which door
		out.append({see = "side", at = [[h[0], h[1] - 0.022], [h[0], h[1] + 0.022], [h[0] + 0.15, h[1] + 0.026], [h[0] + 0.15, h[1] - 0.018]], round = 0.02, kind = of.get("handle_bed", "paint"), deep = 0.014, walls = "edge"})
	if of.has("flap"):
		var f: Array = of.flap
		out.append({see = "side", line = [[f[0], f[1] - 0.07], [f[0] + 0.15, f[1] - 0.065], [f[0] + 0.15, f[1] + 0.075], [f[0], f[1] + 0.07], [f[0], f[1] - 0.07]], round = 0.035, wide = 0.004})
	return out


func _handles() -> void:
	for h: Array in of.get("handles", []):
		_strip(sights.side, Sculpt.line([[h[0] - 0.02, h[1] + 0.002], [h[0] + 0.17, h[1] + 0.006]]), 0.024, -0.022, of.get("handle", "paint"), 0.014, h[2])


## A box on the car, or a tank or a step under it, with things cut into it just as into the body.
func _box(b: Dictionary) -> void:
	if b.get("only_near", false) and not near:
		return
	var e := Solids.Chest.new()
	e.mid = Vector3(b.mid[0], b.mid[1], b.mid[2])
	e.size = Vector3(b.size[0], b.size[1], b.size[2])
	e.r = b.get("r", 0.03)
	e.arch = b.get("arch", 0.0)
	e.ribs = b.get("ribs", 0.0)
	e.slope = b.get("slope", 0.0)
	field = e
	var alone := e.mid.x != 0.0
	var step: float = b.get("step", 0.07) * (1.0 if near else 1.6)
	var s := Sculpt.skin(e, e.mid - e.size - Vector3.ONE * step * 1.6 - Vector3(0, 0, absf(e.slope)), e.mid + e.size + Vector3.ONE * step * 1.6 + Vector3(0, e.arch, absf(e.slope)), step, not alone)
	s.label.fill(l(b.kind, b.get("door", 0)))
	_lined = false
	var opens: bool = not lid.is_empty() and lid.get("box", "") == b.get("name", "-")
	if opens and lid.kind != "roll":
		_cut_lid(s, e)
	var later: Array[Callable] = []
	for f: Dictionary in b.get("features", []):
		var g := f.duplicate()
		g.on = f.get("on", [b.kind])
		_feature(s, g, later)
	if opens and near:
		var shell := Solids.Shell.new()
		shell.of = e
		shell.thick = lid.get("thick", THICK)
		if lid.kind != "roll":
			half.add(_seal(s))
			s.open(func(x: int) -> bool: return x & 7 == GAP, 0.0005, into("edge"), Vector3.ZERO, shell)
			_meeting(s)
		_boot(shell, e.mid.z + e.size.z)
	for c in later:
		c.call()
	s.simpler(b.get("fine", 0.0008) if near else 0.004, 0.3 if near else 0.12)
	counts["box%d" % roundi(e.mid.z * 10.0)] = s.label.size()
	(half if b.get("twice", true) else whole).add(s)
	field = body


## Red to the left and blue to the right on a bar on the roof, and white in the middle.
func _lightbar(b: Dictionary) -> void:
	var mid := Vector3(0, b.at[0], b.at[1])
	var wide: float = b.wide
	var long: float = b.long
	var foot := Solids.Egg.new(mid, Vector3(wide * 0.96, 0.022, long * 0.9), 6.0)
	var s := Sculpt.skin(foot, mid - Vector3(wide + 0.1, 0.1, long + 0.1), mid + Vector3(wide + 0.1, 0.1, long + 0.1), 0.05, false)
	s.label.fill(l("trim|bar"))
	s.simpler(0.002 if near else 0.006)
	whole.add(s)
	for k in 3:
		var from: float = [-wide, -wide * 0.26, wide * 0.26][k]
		var to: float = [-wide * 0.27, wide * 0.25, wide][k]
		var e := Solids.Egg.new(mid + Vector3((from + to) * 0.5, 0.055, 0), Vector3((to - from) * 0.5, 0.045, long), 5.0)
		s = Sculpt.skin(e, e.mid - e.size - Vector3.ONE * 0.06, e.mid + e.size + Vector3.ONE * 0.06, 0.04, false)
		s.label.fill(l(["siren_l", "chrome|bar", "siren_r"][k]))
		s.simpler(0.0015 if near else 0.006)
		whole.add(s)
	for x: float in [-1.0, 1.0]: # what it stands on
		var on := on_skin(sights.top, Vector2(mid.z, wide * 0.7))[0] if not b.has("foot") else Vector3(0, b.foot, 0)
		_block([Vector3(x * wide * 0.66, on.y - 0.01, mid.z - 0.05), Vector3(x * wide * 0.74, on.y - 0.01, mid.z - 0.05), Vector3(x * wide * 0.74, mid.y, mid.z - 0.05), Vector3(x * wide * 0.66, mid.y, mid.z - 0.05)], Vector3(0, 0, 0.03), "trim|bar")


## A wheel that hangs on the back.
func _spare(at: Array) -> void:
	var keep := half
	half = Sculpt.new()
	_axle = "|0"
	_tire = of.tire
	_wheel(of.rims, Vector3.ZERO)
	var turn := Basis(Vector3.UP, -PI * 0.5)
	for i in half.v.size():
		half.v[i] = turn * half.v[i] + Vector3(at[0], at[1], at[2])
		half.n[i] = turn * half.n[i]
	for t in half.label.size():
		var name := names[half.label[t] >> 3].get_slice("|", 0)
		half.label[t] = l("rubber" if name in ["tire", "tread"] else "steel" if name in ["rim", "disc"] else "frame")
	whole.add(half)
	half = keep


## Glass that stands in a door without a frame round it: its outline as [z, y, x].
func _sheet(e: Dictionary) -> void:
	var from := half.v.size()
	var n := Vector3.ZERO
	var at: Array = e.at.map(func(p: Array) -> Vector3: return Vector3(p[2], p[1], p[0]))
	for k in at.size() - 2:
		n += (at[k + 1] - at[0]).cross(at[k + 2] - at[0])
	n = n.normalized() * signf(n.x)
	for p: Vector3 in at:
		half.v.append(p)
		half.n.append(n)
	for k in range(1, at.size() - 1):
		half._facing(from, from + k, from + k + 1, l("pane%d" % e.pane, e.get("door", 0)))


## A windshield in a frame of its own, for cars without a roof: x is `wide`, and then `low` and `high` say how far back and how high.
func _screen(e: Dictionary) -> void:
	var at := func(s: float, t: float) -> Vector3:
		return Vector3(s * lerpf(e.wide[0], e.wide[1], t), lerpf(e.low[1], e.high[1], t) - float(e.get("sag", 0.02)) * s * s * (1.0 - t), lerpf(e.low[0], e.high[0], t) + float(e.bow) * s * s)
	var many := 7 if near else 3
	var from := half.v.size()
	for i in many + 1:
		for k in 2:
			var s := i / float(many)
			var p: Vector3 = at.call(s, k)
			var n: Vector3 = (at.call(s + 0.01, k) - at.call(s - 0.01, k)).cross(at.call(s, 1.0) - at.call(s, 0.0)).normalized()
			half.v.append(p)
			half.n.append(n * (1.0 if n.z < 0.0 else -1.0))
	for i in many:
		var a := from + i * 2
		half._facing(a, a + 1, a + 2, l("pane0"))
		half._facing(a + 2, a + 1, a + 3, l("pane0"))
	var r: float = e.get("frame", 0.02)
	var round_: Array = []
	for i in many + 1:
		round_.append(at.call(i / float(many), 0.0))
	_tube(round_, r * 0.8, e.get("foot", "black"), 6)
	round_ = []
	for i in many + 1:
		round_.append(at.call(i / float(many), 1.0))
	for i in range(1, 5):
		round_.append(at.call(1.0, 1.0 - i / 4.0) + Vector3(0, -0.03 if i == 4 else 0.0, 0))
	_tube(round_, r, e.get("kind", "paint"), 8 if near else 5)


## A pipe along those places.
func _tube(along: Array, r: float, what: String, round_ := 8, into_ := half, door := 0) -> void:
	var s := into_
	var from := s.v.size()
	var side := Vector3.ZERO
	for k in along.size():
		var p: Vector3 = along[k]
		var before: Vector3 = (p - along[k - 1]).normalized() if k > 0 else Vector3.ZERO
		var after: Vector3 = (along[k + 1] - p).normalized() if k < along.size() - 1 else Vector3.ZERO
		var way := (before + after).normalized()
		if side == Vector3.ZERO:
			side = way.cross(Vector3.UP if absf(way.y) < 0.8 else Vector3.RIGHT).normalized()
		side = (side - way * side.dot(way)).normalized()
		var up := side.cross(way)
		var wider := 1.0 if k == 0 or k == along.size() - 1 else 1.0 / maxf(way.dot(before), 0.5)
		for i in round_:
			var d := side * cos(i * TAU / round_) * wider + up * sin(i * TAU / round_)
			var q := p + d * r
			if p.x == 0.0: # the other half goes on there
				q.x = 0.0
			s.v.append(q)
			s.n.append(d.normalized())
	for k in along.size() - 1:
		for i in round_:
			var a := from + k * round_ + i
			var b := from + k * round_ + (i + 1) % round_
			s._facing(a, b, a + round_, l(what, door))
			s._facing(b, b + round_, a + round_, l(what, door))
	for k: int in [0, along.size() - 1]:
		if along[k].x == 0.0:
			continue
		var out: Vector3 = (along[k] - along[1 if k == 0 else k - 1]).normalized()
		var at := s.v.size()
		for i in round_:
			s.v.append(s.v[from + k * round_ + i])
			s.n.append(out)
		for i in range(1, round_ - 1):
			s._facing(at, at + i, at + i + 1, l(what, door))


## License plates: as large as real ones, 12 inches by 6.
func _plates() -> void:
	for p: Array in of.get("plates", []): # from where, how high, and how far before the skin
		var sight: Sculpt.Sight = sights[p[0]]
		for b: Dictionary in of.get("boxes", []):
			if p.size() > 3 and p[3] == b.get("name", ""):
				field = Solids.Chest.new()
				field.mid = Vector3(b.mid[0], b.mid[1], b.mid[2])
				field.size = Vector3(b.size[0], b.size[1], b.size[2])
		var beside: float = p[4] if p.size() > 4 else 0.0
		var on := on_skin(sight, Vector2(beside, p[1]))
		field = body
		var out := Vector3(0, on[1].y * 0.6, on[1].z).normalized()
		var mid := Vector3(beside, on[0].y, on[0].z) + out * float(p[2])
		var was := whole.label.size()
		var side := Vector3.UP.cross(out).normalized()
		var up := out.cross(side)
		_block([mid - side * 0.157 - up * 0.081, mid + side * 0.157 - up * 0.081, mid + side * 0.157 + up * 0.081, mid - side * 0.157 + up * 0.081], out * 0.006, "trim")
		var own := "plate@%s" % p[0]
		stuff[own] = stuff.plate
		var from := whole.v.size()
		var corners: Array[Vector2] = [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]
		for c in corners:
			whole.v.append(mid + side * c.x * 0.1524 + up * c.y * 0.0762 + out * 0.0075)
			whole.n.append(out)
		signs[own] = [p[0], Rect2(-0.1524, mid.y - 0.0762 * up.y, 0.3048, 0.1524 * up.y), "plates", beside]
		whole._facing(from, from + 1, from + 2, l(own))
		whole._facing(from, from + 2, from + 3, l(own))
		if p[0] == "rear":
			_along(whole, was, true)


## Two wipers lying on the windshield, both with their arms to the driver's side.
func _wipers(w: Dictionary) -> void:
	for x: float in w.at:
		var line := PackedVector2Array()
		for k in 7:
			line.append(Vector2(x + k / 6.0 * float(w.long), float(w.low) + float(w.get("rise", 0.05)) * sin(k / 6.0 * PI * 0.55)))
		_strip(sights.front, line, 0.016, -0.014, "black", 0.012, 0, whole)
		var foot := on_skin(sights.front, Vector2(x + float(w.long) * 0.98, float(w.low) - 0.035))[0]
		var tip := on_skin(sights.front, Vector2(x + float(w.long) * 0.5, float(w.low) + 0.035))[0]
		_tube([foot + Vector3(0, 0.005, 0), (foot + tip) * 0.5 + Vector3(0, 0.022, -0.008), tip + Vector3(0, 0.014, -0.008)], 0.006, "black", 5, whole)


# ------------------------------------------------------------ wheels

func _wheels() -> void:
	if not near:
		return
	var w: Dictionary = of.rims
	counts.wheels_from = half.label.size()
	for k in body.wells.size():
		_axle = "|%d" % k # what turns about one axle is not the same as what turns about the other
		_tire = of.tires[k] if of.has("tires") else of.tire
		_wheel(w, Vector3(float(of.track) + (float(of.tire[1]) - float(_tire[1])), _tire[0], body.wells[k][0]))
	counts.wheels = half.label.size() - counts.get("wheels_from", 0)


var _axle := ""
var _tire := [] ## of the axle it is at: radius, and half as wide


func _ring(mid: Vector3, line: Array, many: int, what: String, smooth := true) -> void:
	# `line` are places across the wheel: how far out, how far from its middle
	var s := half
	for k in line.size() - 1:
		var a: Array = line[k]
		var b: Array = line[k + 1]
		var from := s.v.size()
		var flat := Vector2(b[1] - a[1], -(b[0] - a[0])).normalized()
		var na := flat
		var nb := flat
		if smooth:
			if k > 0:
				var c: Array = line[k - 1]
				na = (Vector2(a[1] - c[1], -(a[0] - c[0])).normalized() + flat).normalized()
				na = na if na.dot(flat) > 0.8 else flat
			if k < line.size() - 2:
				var c: Array = line[k + 2]
				nb = (Vector2(c[1] - b[1], -(c[0] - b[0])).normalized() + flat).normalized()
				nb = nb if nb.dot(flat) > 0.8 else flat
		for i in many:
			var d := Vector3(0, sin(i * TAU / many), cos(i * TAU / many))
			s.v.append(mid + Vector3(a[0], 0, 0) + d * a[1])
			s.n.append((Vector3.RIGHT * na.x + d * na.y).normalized())
			s.v.append(mid + Vector3(b[0], 0, 0) + d * b[1])
			s.n.append((Vector3.RIGHT * nb.x + d * nb.y).normalized())
		for i in many:
			var j := (i + 1) % many
			s._facing(from + i * 2, from + j * 2, from + i * 2 + 1, l(what + _axle))
			s._facing(from + j * 2, from + j * 2 + 1, from + i * 2 + 1, l(what + _axle))


## Seen from outside on the right: a tire, a rim with its spokes, and the brake behind them.
func _wheel(w: Dictionary, mid: Vector3) -> void:
	var r: float = _tire[0]
	var h: float = _tire[1]
	var b: float = w.r ## where the tire ends and the rim begins
	var many := 28
	_ring(mid, [[h * 0.86, b], [h * 1.0, lerpf(b, r, 0.42)], [h * 0.9, r - 0.014]], many, "tire")
	_ring(mid, [[h * 0.9, r - 0.014], [h * 0.74, r - 0.001], [-h * 0.74, r - 0.001], [-h, lerpf(b, r, 0.5)]], many, "tread")
	_ring(mid, [[-h * 0.45, b - 0.03], [h * 0.84, b - 0.014], [h * 0.90, b - 0.004], [h * 0.86, b + 0.004]], many, w.get("barrel", "rim"))
	var face := h * 0.84 ## how far out the spokes are at the rim
	var hub := face - float(w.get("dish", 0.012)) ## and in the middle
	# behind them the brake, and nothing beyond it
	_ring(mid, [[-h * 0.1, 0.03], [-h * 0.1, b * 0.80]], 20, "disc")
	_ring(mid, [[-h * 0.45, 0.0], [-h * 0.45, b - 0.01]], 20, "rim_dark")
	if w.has("behind"): # a plate that closes what is between the spokes
		_ring(mid, [0.0, 0.3, 0.45, 0.65, 0.85, 0.96].map(func(q: float) -> Array: return [lerpf(hub, face, q) - 0.024, q * b]), 24, w.behind)
	# and what one sees of it from under the car
	_ring(mid, [[-h, lerpf(b, r, 0.5)], [-h * 0.84, b], [-h * 0.55, b - 0.012], [-h * 0.50, 0.0]], 20, "tread")
	var kind: String = w.get("kind", "rim")
	if w.has("spokes"):
		var n: int = w.spokes
		for k in n:
			var turn := k * TAU / n + PI * 0.5
			for twin: float in ([-1.0, 1.0] if w.get("twin", 0.0) > 0.0 else [0.0]):
				var lean: float = w.get("twin", 0.0) * twin
				_spoke(mid, turn, turn + lean, 0.045, b - 0.012, w.wide[0], w.wide[1], hub, face, w.get("thick", 0.03), kind)
		_ring(mid, [[hub + 0.004, 0.0], [hub + 0.006, 0.034], [hub + 0.002, 0.062], [hub - 0.02, 0.066]], 14, kind)
		_ring(mid, [[hub + 0.012, 0.0], [hub + 0.011, 0.026], [hub + 0.009, 0.03]], 12, w.get("cap", "rim_dark"))
	else: # a steel wheel, or a cap over it
		var line: Array = w.disc.map(func(q: Array) -> Array: return [face + q[0], q[1] * b])
		_ring(mid, line, 28, kind)
		for k in int(w.get("holes", 0)):
			var a := k * TAU / int(w.holes)
			var at := float(w.hole[0]) * b
			var d := Vector3(0, sin(a), cos(a))
			var t := Vector3(0, cos(a), -sin(a))
			var x := face + float(w.hole[3]) + 0.0015
			var from := half.v.size()
			half.v.append(mid + d * at + Vector3(x, 0, 0))
			half.n.append(Vector3.RIGHT)
			for i in 8:
				var q := d * cos(i * TAU / 8.0) * float(w.hole[1]) + t * sin(i * TAU / 8.0) * float(w.hole[2])
				half.v.append(mid + d * at + q + Vector3(x + float(w.hole[4]) * cos(i * TAU / 8.0), 0, 0))
				half.n.append(Vector3.RIGHT)
			for i in 8:
				half._facing(from, from + 1 + i, from + 1 + (i + 1) % 8, l("rim_dark" + _axle))
	for k in int(w.get("nuts", 5)):
		var a := k * TAU / int(w.get("nuts", 5)) + 0.3
		var at := mid + Vector3(0, sin(a), cos(a)) * float(w.get("nut", 0.047))
		_round_nut(at + Vector3(hub + float(w.get("nut_out", 0.004)), 0, 0))


func _round_nut(at: Vector3) -> void:
	var from := half.v.size()
	for i in 6:
		var d := Vector3(0, sin(i * TAU / 6), cos(i * TAU / 6))
		half.v.append(at + d * 0.009)
		half.n.append((d + Vector3.RIGHT).normalized())
	for i in range(1, 5):
		half._facing(from, from + i, from + i + 1, l("rim_dark" + _axle))


## One spoke from the hub to the rim: its face, and two slanting sides that go inward.
func _spoke(mid: Vector3, from_a: float, to_a: float, r0: float, r1: float, w0: float, w1: float, x0: float, x1: float, thick: float, kind: String) -> void:
	var rows: Array[PackedVector3Array] = []
	var s := half
	for k in 4:
		var t := k / 3.0
		var a := lerpf(from_a, to_a, t)
		var d := Vector3(0, sin(a), cos(a))
		var side := Vector3(0, cos(a), -sin(a))
		var r := lerpf(r0, r1, t)
		var wide := lerpf(w0, w1, t) * 0.5
		var x := lerpf(x0, x1, t * t * (1.6 - 0.6 * t))
		var c := mid + d * r
		rows.append(PackedVector3Array([c - side * (wide + 0.004) + Vector3(x - thick, 0, 0), c - side * wide + Vector3(x - 0.005, 0, 0), c - side * (wide - 0.005) + Vector3(x, 0, 0),
				c + side * (wide - 0.005) + Vector3(x, 0, 0), c + side * wide + Vector3(x - 0.005, 0, 0), c + side * (wide + 0.004) + Vector3(x - thick, 0, 0), side]))
	for k in 3:
		for f in 5:
			var from := s.v.size()
			for r in [rows[k], rows[k + 1]]:
				for c in 2:
					s.v.append(r[f + c])
					s.n.append([-r[6], (Vector3.RIGHT - r[6]).normalized(), Vector3.RIGHT, (Vector3.RIGHT + r[6]).normalized(), r[6]][f])
			s._facing(from, from + 2, from + 1, l(kind + _axle))
			s._facing(from + 2, from + 3, from + 1, l(kind + _axle))


# ------------------------------------------------------------ what it is in the end

## Both halves as pieces.
func done() -> Array[Piece]:
	half.mirror(func(x: int) -> int:
		var name: String = names[x >> 3]
		if name.begins_with("pane") and name.to_int() >= 2:
			return l("pane%d" % (name.to_int() + 1)) + (x & 7) - (1 if x & 7 else 0)
		return x - (1 if x & 7 not in [0, LID] else 0)) # the lid of a trunk is one thing
	half.add(whole)
	var by := {}
	for t in half.label.size():
		var k := half.label[t]
		if not by.has(k):
			by[k] = PackedInt32Array()
		var line: PackedInt32Array = by[k]
		line.append_array(PackedInt32Array([half.idx[t * 3], half.idx[t * 3 + 1], half.idx[t * 3 + 2]]))
		by[k] = line
	for k: int in by:
		pieces.append(_piece(names[k >> 3], k & 7, by[k]))
	return pieces


## Rays at the car from all sides: how many see the back of something first, which would mean
## there is a hole. Gives a few places where.
func see_through(many := 20000) -> Array[Vector3]:
	var all := PackedVector3Array()
	for p in pieces:
		if p.part != GLASS:
			for i in p.idx:
				all.append(p.v[i])
	var faces := TriangleMesh.new()
	faces.create_from_faces(all)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var out: Array[Vector3] = []
	for k in many:
		var to := Vector3(rng.randf_range(-0.9, 0.9), rng.randf_range(0.3, 1.5), rng.randf_range(-2.4, 2.4))
		var from := to + Vector3(rng.randfn(), absf(rng.randfn()) * 0.7 + 0.02, rng.randfn()).normalized() * 8.0
		var hit := faces.intersect_ray(from, (to - from).normalized())
		if not hit.is_empty():
			var f: int = hit.face_index * 3
			if (all[f + 1] - all[f]).cross(all[f + 2] - all[f]).dot(to - from) < 0.0:
				out.append(hit.position)
	return out


func _piece(name: String, door: int, those: PackedInt32Array) -> Piece:
	var p := Piece.new()
	p.name = name
	p.door = door
	p.door_was = door
	if name.begins_with("pane"):
		p.part = GLASS
		p.pane = name.to_int()
	else:
		var m: Array = stuff[name.get_slice("|", 0)]
		p.part = m[0]
		p.col = Color(m[1] as String).srgb_to_linear()
		p.gloss = m[2]
		p.metal = m[3]
		if p.part == GLASS:
			p.pane = LENS
	if signs.has(name) or p.part == PLATE:
		p.slot = 0
	if p.part == WHEEL:
		p.out = of.track
		p.hinge = Vector2(body.wells[name.get_slice("|", 1).to_int()][0], of.tire[0])
	if door >= LID:
		_hang(p)
	elif door > 0:
		var seams: Array = of.seams
		var z: float = seams[(door - 1) >> 1]
		p.hinge = Vector2((body.wide_at(0.6, z) - 0.04) * (1.0 if door % 2 == 0 else -1.0), z)
		if of.get("wings", false): # it goes up and out, see lid.gdshaderinc
			p.door = door + 10
	var to := {}
	for i in those:
		if not to.has(i):
			to[i] = p.v.size()
			p.v.append(half.v[i])
			p.n.append(half.n[i])
			p.uv.append(_on_sign(name, half.v[i]) if signs.has(name) else Vector2.ZERO)
		p.idx.append(to[i])
	p.measure()
	return p


## What that turns about which opens at the back, and the number it has in the game, which says how: 6 is the lid of a
## trunk and 8 a tailgate, both hinged on top, 7 a door hinged at the side, and 9 rolls up.
func _hang(p: Piece) -> void:
	var z: float = lid.from
	match lid.kind:
		"deck", "gate":
			p.door = 6 if lid.kind == "deck" else 8
			p.hinge = Vector2(lid.hinge[0], lid.hinge[1]) if lid.has("hinge") else Vector2(on_skin(sights.top, Vector2(z + 0.02, 0.0))[0].y - 0.03, z + 0.02)
		"leaves", "door":
			p.door = 7
			var wide: float = lid.at[-1][0]
			var on := Solids.Chest.new() if lid.has("box") else null
			for b: Dictionary in of.get("boxes", []):
				if on != null and b.get("name", "") == lid.box:
					on.mid = Vector3(b.mid[0], b.mid[1], b.mid[2])
					on.size = Vector3(b.size[0], b.size[1], b.size[2])
			var back := on_skin(sights.rear, Vector2(wide, (float(lid.at[0][1]) + float(lid.top)) * 0.5), on)[0].z
			p.hinge = Vector2((wide + 0.015) * (-1.0 if p.door_was == LID and lid.kind == "leaves" else 1.0), back - 0.01)
		"roll":
			p.door = 9
			p.hinge = Vector2(lid.top, 0.0)


## Where a corner of what has a picture on it is on that picture, which reads the right way round on both sides.
func _on_sign(name: String, p: Vector3) -> Vector2:
	var of_: Array = signs[name]
	var rect: Rect2 = of_[1]
	var q: Vector2 = (sights[of_[0]] as Sculpt.Sight).of(p)
	if of_.size() > 3:
		q.x -= of_[3]
	var share := Vector2.ZERO
	match of_[0]:
		"side":
			share.x = (q.x - rect.position.x) / rect.size.x
			share.x = share.x if p.x < 0.0 else 1.0 - share.x
		"front":
			share.x = 0.5 - q.x / rect.end.x * 0.5
		_:
			share.x = 0.5 + q.x / rect.end.x * 0.5
	share.y = (rect.end.y - q.y) / rect.size.y
	return Signs.at(of_[2], share)
