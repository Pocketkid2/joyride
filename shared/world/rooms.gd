class_name Rooms
extends RefCounted
## Buildings one can go into: gas stations, diners, burger bars, gun stores, clothing
## stores, hair salons, police stations, garages and mod shops. What they sell is in Stores.
##
## The island keeps only where each stands and how large it is. What it is made of
## follows from that, here, for whoever asks: the island gets boxes to walk on and to
## bump into, the window panes among them, and the client draws the same boxes.
##
## In a building's own directions x runs along the street and -z is its front. Heights
## are measured from its floor.

## What a part is.
enum { FLOOR, WALL, LINTEL, ROOF, COUNTER, SHELF, COOLER, TABLE, BENCH, STOOL, KITCHEN, BIN, RACK, HANGERS, MIRROR, CHAIR, DUMMY,
		DESK, BUNK, BARS, YARD, POWER, SOLID, BOXES, CANS, TOOLS, TIRES }

## Styles, as in tools/world/build.gd.
const DINER := 1
const BURGERS := 3
const PETROL := 4
const GUNS := 9
const CLOTHES := 10
const HAIR := 11
const POLICE := 12
const GARAGE := 13
const MODS := 14

const FENCE := 2.3 ## how high the wall round a police yard is: one can just climb over

const W := 0.09 ## half as thick as a wall
const HIGH := 3.0 ## to the ceiling
const SILL := 0.36 ## low enough to step over once the glass is gone
const HEAD := 2.6 ## and to the top of windows and door
const DOOR := 0.95 ## half as wide as the way in
const PANE := 2.3 ## no window is much wider than this
const BAR := 0.05 ## half of what stands between two of them
const STEP_UP := 0.1 ## the floor is this much above the ground outside

const TALL := 4.4 ## to the ceiling of a mod shop, which vans drive into
const BAY_HIGH := 3.7 ## the way in for them
const BAY := 2.7 ## and half as wide as that is


class Part:
	var what := 0
	var at := Vector3.ZERO ## its middle
	var half := Vector3.ZERO

	func _init(p_what: int, x0: float, x1: float, y0: float, y1: float, z0: float, z1: float) -> void:
		what = p_what
		at = Vector3(x0 + x1, y0 + y1, z0 + z1) * 0.5
		half = Vector3(x1 - x0, y1 - y0, z1 - z0) * 0.5


## What a pane is. Glass breaks at a touch, the others take a bullet, a blast or a car.
enum { GLASS, GATE, CELL, LOCKED }

## A sheet of glass, or a door that is no way in until it is broken: its middle, half its
## width and height, and the way it faces.
class Pane:
	var kind := GLASS
	var at := Vector3.ZERO
	var wide := 0.0
	var high := 0.0
	var out := Vector2(0, -1)


class Plan:
	var parts: Array[Part] = []
	var panes: Array[Pane] = []
	var door := 0.0 ## where in the front one comes in
	var till := Vector2.ZERO ## and where one pays
	var clerk_from := Vector2.ZERO ## whoever works there goes to and fro between these two places
	var clerk_to := Vector2.ZERO
	var clerk_way := Vector2(0, -1) ## and that is where the customers are
	var inside := Rect2() ## as much of it as has a roof one can stand under; all of it if this is empty

	# --- a police station's
	var cells: Array[Vector2] = [] ## where somebody sits who was arrested
	var bays: Array[Vector2] = [] ## where a car stands in the yard, its nose to the gate
	var shelf := Vector2.ZERO ## where cargo is put down there, one beside the other along z
	var power := Vector2.ZERO ## before the box with the switches, outside
	var evidence := Vector2.ZERO
	var lock := Vector2.ZERO ## the door of the room where that is

	# --- a garage's
	var ring := Vector2.ZERO ## outside, where cars are taken in and brought out

	# --- a mod shop's
	var bay := Vector2.ZERO ## where a car stands while they work on it, its nose to the back


static var _made := {}


## How high it is to the ceiling.
static func high(style: int) -> float:
	return TALL if style == MODS else HIGH


## Where in the front of a mod shop cars drive in.
static func bay_x(hx: float, chance: int) -> float:
	return (hx - 4.9) * (1.0 if chance & 1 else -1.0)


## Whether it lies at the foot of a taller house, right on the sidewalk, and not behind
## parking spaces of its own. `look` is that of the building.
static func in_town(look: int) -> bool:
	return look >> 4 & 63 == 2 and look & 15 != 5


## The plan for one of these. Only for a single thread; `of` is for all.
static func plan(style: int, hx: float, hz: float, chance: int) -> Plan:
	var key := [style, hx, hz, chance & 3]
	if not _made.has(key):
		_made[key] = of(style, hx, hz, chance)
	return _made[key]


static func of(style: int, hx: float, hz: float, chance: int) -> Plan:
	var p := Plan.new()
	var side := 1.0 if chance & 1 else -1.0
	if style == POLICE:
		_station(p, hx, hz, side)
		return p
	if style == GARAGE:
		_garage(p, hx, hz, side)
		return p
	if style == MODS:
		_mods(p, hx, hz, side)
		return p
	p.door = side * hx * (0.12 if style == PETROL else 0.3)
	_add(p, FLOOR, -hx, hx, -2.2, 0.0, -hz, hz)
	_add(p, ROOF, -hx, hx, HIGH, HIGH + 1.2, -hz, hz)
	# The front: windows on both sides of the door.
	_windows(p, Vector2(-hx, -hz + W), Vector2(p.door - DOOR, -hz + W), Vector2(0, -1))
	_windows(p, Vector2(p.door + DOOR, -hz + W), Vector2(hx, -hz + W), Vector2(0, -1))
	_add(p, LINTEL, p.door - DOOR, p.door + DOOR, HEAD, HIGH, -hz, -hz + W * 2.0)
	# The back is a wall, and at the sides there is glass towards the street.
	_add(p, WALL, -hx, hx, 0.0, HIGH, hz - W * 2.0, hz)
	var glass_to := hz * (0.3 if style != PETROL else -0.1)
	for s: float in [-1.0, 1.0]:
		var x := s * (hx - W)
		if style == GUNS: # nobody looks in from the side
			_add(p, WALL, x - W, x + W, 0.0, HIGH, -hz + W * 2.0, hz - W * 2.0)
			continue
		_windows(p, Vector2(x, -hz + W * 2.0), Vector2(x, glass_to), Vector2(s, 0))
		_add(p, WALL, x - W, x + W, 0.0, HIGH, glass_to, hz - W * 2.0)
	if style == GUNS:
		_guns(p, hx, hz, side)
	elif style == PETROL:
		_store(p, hx, hz, side)
	elif style == CLOTHES:
		_clothes(p, hx, hz, side)
	elif style == HAIR:
		_salon(p, hx, hz, side)
	else:
		_diner(p, hx, hz, side, style)
	return p


static func _add(p: Plan, what: int, x0: float, x1: float, y0: float, y1: float, z0: float, z1: float) -> void:
	p.parts.append(Part.new(what, minf(x0, x1), maxf(x0, x1), y0, y1, minf(z0, z1), maxf(z0, z1)))


## A stretch of wall that is mostly glass.
static func _windows(p: Plan, a: Vector2, b: Vector2, out: Vector2, up := HIGH) -> void:
	var l := a.distance_to(b)
	var t := (b - a) / l
	var n := maxi(ceili((l - 0.3) / PANE), 1)
	var thick := out.abs() * W
	var box := func(what: int, from: float, to: float, y0: float, y1: float) -> void:
		var u := a + t * from
		var v := a + t * to
		_add(p, what, minf(u.x, v.x) - thick.x, maxf(u.x, v.x) + thick.x, y0, y1, minf(u.y, v.y) - thick.y, maxf(u.y, v.y) + thick.y)
	box.call(LINTEL, 0.0, l, HEAD, up)
	box.call(WALL, 0.0, l, 0.0, SILL)
	var each := l / n
	for k in n + 1:
		var s := clampf(k * each, BAR, l - BAR)
		box.call(WALL, s - BAR, s + BAR, SILL, HEAD)
	for k in n:
		var q := Pane.new()
		var from := maxf(k * each, BAR) + BAR
		var to := minf((k + 1) * each, l - BAR) - BAR
		var mid := a + t * (from + to) * 0.5
		q.at = Vector3(mid.x, (SILL + HEAD) * 0.5, mid.y)
		q.wide = (to - from) * 0.5
		q.high = (HEAD - SILL) * 0.5
		q.out = out
		p.panes.append(q)


## Shelves, a wall of cold drinks and the till.
static func _store(p: Plan, hx: float, hz: float, side: float) -> void:
	var back := hz - W * 2.0
	_add(p, COOLER, -hx + 1.4, hx - 1.4, 0.0, 2.25, back - 0.75, back)
	# The till stands on the side of the door that has more room, along the wall.
	var x := -side * (hx - 1.9)
	_add(p, COUNTER, x - 0.35, x + 0.35, 0.0, 1.05, -hz + 1.5, 0.6)
	_add(p, SHELF, -side * (hx - W * 2.0), -side * (hx - W * 2.0 - 0.35), 0.0, 2.1, -hz * 0.1 + 0.1, 0.9)
	p.till = Vector2(x + side * 1.0, -hz + 2.2)
	p.clerk_from = Vector2(-side * (hx - 1.05), -hz + 1.9)
	p.clerk_to = Vector2(-side * (hx - 1.05), minf(-hz * 0.1 - 0.35, 0.1))
	p.clerk_way = Vector2(side, 0)
	var from := x + side * 2.6
	var to := side * (hx - 1.6)
	var z := -hz + 2.6
	while z < back - 2.0:
		_add(p, SHELF, from, to, 0.0, 1.45, z, z + 0.62)
		z += 2.1
	_add(p, BIN, side * (hx - 0.75), side * (hx - 0.3), 0.0, 0.9, -hz + 0.5, -hz + 0.95)


## Long guns on the wall, a counter of glass before them, and shelves along the sides.
static func _guns(p: Plan, hx: float, hz: float, side: float) -> void:
	var back := hz - W * 2.0
	_add(p, RACK, -hx + 0.8, hx - 0.8, 0.85, 2.5, back - 0.12, back)
	var z := back - 1.75
	_add(p, COUNTER, -side * (hx - W * 2.0), side * (hx - 1.7), 0.0, 1.02, z, z + 0.6)
	p.till = Vector2(p.door * 0.5, z - 0.75)
	p.clerk_from = Vector2(-side * (hx - 0.9), back - 0.64)
	p.clerk_to = Vector2(side * (hx - 2.1), back - 0.64)
	for s: float in [-1.0, 1.0]:
		_add(p, SHELF, s * (hx - W * 2.0), s * (hx - W * 2.0 - 0.4), 0.0, 1.9, -hz + 1.9, z - 1.5)
	# And one in the middle of the half without the door.
	_add(p, SHELF, -side * 1.2, -side * (hx - 2.1), 0.0, 1.3, -hz + 2.3, -hz + 2.95)


## Racks with clothes on hangers, folded ones on shelves, dummies in the window and a
## tall mirror.
static func _clothes(p: Plan, hx: float, hz: float, side: float) -> void:
	var back := hz - W * 2.0
	_add(p, COUNTER, p.door - 1.1, p.door + 1.1, 0.0, 1.02, back - 1.55, back - 1.0)
	p.till = Vector2(p.door, back - 2.3)
	p.clerk_from = Vector2(p.door - 0.7, back - 0.52)
	p.clerk_to = Vector2(p.door + 0.7, back - 0.52)
	_add(p, MIRROR, -side * (hx - 0.9), -side * (hx - 2.1), 0.12, 2.15, back - 0.06, back)
	_add(p, SHELF, -side * (hx - 2.5), p.door - side * 1.5, 0.0, 1.9, back - 0.42, back)
	var from := p.door - side * 1.5
	var to := -side * (hx - 1.0)
	for z: float in [-hz + 2.7, -hz + 4.6]:
		if z < back - 2.6: # nothing stands between the door and the till
			_add(p, HANGERS, from, lerpf(from, to, 0.5) + side * 0.45, 0.0, 1.5, z - 0.24, z + 0.24)
			_add(p, HANGERS, lerpf(from, to, 0.5) - side * 0.45, to, 0.0, 1.5, z - 0.24, z + 0.24)
			_add(p, HANGERS, p.door + side * 1.5, side * (hx - 0.8), 0.0, 1.5, z - 0.24, z + 0.24)
	var x := -hx + 1.2
	while x < hx - 1.0:
		if absf(x - p.door) > 1.7:
			_add(p, DUMMY, x - 0.22, x + 0.22, 0.0, 1.75, -hz + 0.55, -hz + 0.95)
		x += 1.9


## Chairs in a row before their mirrors, and a bench for those who wait.
static func _salon(p: Plan, hx: float, hz: float, side: float) -> void:
	var back := hz - W * 2.0
	var many := maxi(int((hx * 2.0 - 1.6) / 1.9), 2)
	for k in many:
		var x := (k + 0.5 - many * 0.5) * 1.9
		_add(p, CHAIR, x - 0.32, x + 0.32, 0.0, 1.05, back - 1.75, back - 1.05)
		_add(p, MIRROR, x - 0.55, x + 0.55, 0.95, 2.2, back - 0.06, back)
		_add(p, SHELF, x - 0.6, x + 0.6, 0.0, 0.85, back - 0.35, back)
	_add(p, COUNTER, -side * (hx - 0.9), -side * (hx - 2.6), 0.0, 1.02, -hz + 2.1, -hz + 2.65)
	p.till = Vector2(p.door * 0.5, back - 2.5)
	p.clerk_from = Vector2(-side * (hx - 1.1), -hz + 3.15)
	p.clerk_to = Vector2(-side * (hx - 2.4), -hz + 3.15)
	_add(p, BENCH, p.door + side * 1.5, side * (hx - 0.5), 0.0, 0.48, -hz + 0.4, -hz + 0.9)


## A long counter with stools or a menu above it, and tables by the windows.
static func _diner(p: Plan, hx: float, hz: float, side: float, style: int) -> void:
	var back := hz - W * 2.0
	_add(p, KITCHEN, -hx + 1.2, hx - 1.2, 0.0, 0.95, back - 0.65, back)
	var z := back - 2.3
	_add(p, COUNTER, -side * (hx - 1.0), side * (hx - 2.4), 0.0, 1.05, z, z + 0.6)
	p.till = Vector2(p.door * 0.6, z - 0.7)
	p.clerk_from = Vector2(-side * (hx - 1.6), back - 1.18)
	p.clerk_to = Vector2(side * (hx - 2.8), back - 1.18)
	if style == DINER:
		var s := -hx + 1.8
		while s < hx - 2.8:
			_add(p, STOOL, -side * s - 0.17, -side * s + 0.17, 0.0, 0.72, z - 0.62, z - 0.28)
			s += 1.15
	# Tables with benches along the front, not in the way of the door.
	var x := -hx + 1.55
	while x < hx - 1.4:
		if absf(x - p.door) > 2.1:
			_add(p, TABLE, x - 0.38, x + 0.38, 0.0, 0.76, -hz + 0.35, -hz + 1.75)
			for s: float in [-1.0, 1.0]:
				_add(p, BENCH, x + s * 0.72 - 0.22, x + s * 0.72 + 0.22, 0.0, 0.48 if style == BURGERS else 1.0, -hz + 0.35, -hz + 1.75)
		x += 2.05




# ------------------------------------------------------------ where the police are, and where cars are kept

const YARD_AT := 4.5 ## from there on, to one side, the lot of a police station has no roof

## A hall with a long counter, behind it cells and a locked room, and beside all that a yard
## with a wall and a gate for what they have taken away. `s` is the side of the yard.
static func _station(p: Plan, hx: float, hz: float, s: float) -> void:
	var back := hz - W * 2.0
	p.door = s * -3.0
	p.inside = Rect2(minf(-hx * s, YARD_AT * s), -hz, hx + YARD_AT, hz * 2.0)
	var box := func(what: int, x0: float, x1: float, y0: float, y1: float, z0: float, z1: float) -> void:
		_add(p, what, s * x0, s * x1, y0, y1, z0, z1)
	_add(p, FLOOR, -hx, hx, -2.2, 0.0, -hz, hz)
	box.call(ROOF, -hx, YARD_AT, HIGH, HIGH + 1.2, -hz, hz)
	# The front, from the outer corner to the door and from there to the yard.
	var z := -hz + W
	for part: Vector2 in [Vector2(-hx, -3.0 - DOOR), Vector2(-3.0 + DOOR, YARD_AT)]:
		var a := minf(part.x * s, part.y * s)
		var b := maxf(part.x * s, part.y * s)
		_windows(p, Vector2(a, z), Vector2(b, z), Vector2(0, -1))
	box.call(LINTEL, -3.0 - DOOR, -3.0 + DOOR, HEAD, HIGH, -hz, -hz + W * 2.0)
	box.call(WALL, -hx, YARD_AT, 0.0, HIGH, back, hz)
	box.call(WALL, -hx, -hx + W * 2.0, 0.0, HIGH, -hz + W * 2.0, back)
	box.call(WALL, YARD_AT - W * 2.0, YARD_AT, 0.0, HIGH, -hz + W * 2.0, back)
	# The counter. Past its far end one gets to the cells.
	box.call(COUNTER, -10.4, YARD_AT - W * 2.0, 0.0, 1.08, -1.0, -0.4)
	p.till = Vector2(s * -4.0, -1.75)
	p.clerk_from = Vector2(s * -7.0, 0.22)
	p.clerk_to = Vector2(s * 1.0, 0.22)
	box.call(BENCH, 0.2, 3.6, 0.0, 0.48, -hz + 0.45, -hz + 0.95)
	box.call(BIN, -5.0, -4.6, 0.0, 0.8, -hz + 0.45, -hz + 0.85)
	# Two cells side by side, their doors to the passage.
	for k in 2:
		var x := -hx + W * 2.0 + k * 2.9
		box.call(BARS, x, x + 0.9, 0.0, HIGH, 3.56, 3.64)
		box.call(BARS, x + 1.9, x + 2.8, 0.0, HIGH, 3.56, 3.64)
		box.call(LINTEL, x + 0.9, x + 1.9, 2.2, HIGH, 3.56, 3.64)
		box.call(WALL, x + 2.8, x + 2.9, 0.0, HIGH, 3.56, back)
		box.call(BUNK, x + 0.25, x + 2.55, 0.0, 0.46, back - 0.8, back)
		p.panes.append(_gate(CELL, Vector2(s * (x + 1.4), 3.6), 0.5, 0.0, 2.2, Vector2(0, -1)))
		p.cells.append(Vector2(s * (x + 1.4), 4.9))
	# Two desks between that and the room nobody but them has a key to.
	for x: float in [-6.6, -4.2]:
		box.call(DESK, x - 0.75, x + 0.75, 0.0, 0.76, 4.5, 5.25)
	box.call(SHELF, -7.6, -3.2, 0.0, 1.9, back - 0.4, back)
	box.call(WALL, -2.6, -2.5, 0.0, HIGH, 2.6, back)
	box.call(WALL, -2.6, -1.7, 0.0, HIGH, 2.6, 2.7)
	box.call(LINTEL, -1.7, -0.6, 2.2, HIGH, 2.6, 2.7)
	box.call(WALL, -0.6, YARD_AT - W * 2.0, 0.0, HIGH, 2.6, 2.7)
	p.lock = Vector2(s * -1.15, 2.65)
	p.panes.append(_gate(LOCKED, p.lock, 0.55, 0.0, 2.2, Vector2(0, -1)))
	box.call(BOXES, 0.2, YARD_AT - W * 2.0, 0.0, 2.1, back - 0.5, back)
	box.call(BOXES, YARD_AT - W * 2.0 - 0.5, YARD_AT - W * 2.0, 0.0, 2.1, 2.9, 5.6)
	p.evidence = Vector2(s * 1.6, 5.4)
	# The yard, and beside its gate the box with the switches.
	box.call(YARD, YARD_AT, 6.6, 0.0, FENCE, -hz, -hz + 0.2)
	box.call(YARD, 13.4, hx, 0.0, FENCE, -hz, -hz + 0.2)
	box.call(YARD, hx - 0.2, hx, 0.0, FENCE, -hz + 0.2, hz - 0.2)
	box.call(YARD, YARD_AT, hx, 0.0, FENCE, hz - 0.2, hz)
	p.panes.append(_gate(GATE, Vector2(s * 10.0, -hz + 0.1), 3.4, 0.06, FENCE - 0.1, Vector2(0, -1)))
	box.call(POWER, 5.05, 6.05, 0.25, 1.75, -hz - 0.3, -hz)
	p.power = Vector2(s * 5.55, -hz - 0.8)
	p.bays = [Vector2(s * 8.5, 2.2), Vector2(s * 12.0, 2.2)]
	p.shelf = Vector2(s * 5.5, 5.6)


static func _gate(kind: int, at: Vector2, wide: float, y0: float, y1: float, out: Vector2) -> Pane:
	var q := Pane.new()
	q.kind = kind
	q.at = Vector3(at.x, (y0 + y1) * 0.5, at.y)
	q.wide = wide
	q.high = (y1 - y0) * 0.5
	q.out = out
	return q


## An office with somebody in it, and beside that two doors that roll up. What is behind
## them nobody gets to see.
static func _garage(p: Plan, hx: float, hz: float, s: float) -> void:
	var back := hz - W * 2.0
	var ends := -hx + 5.8
	p.door = s * (ends - 1.35)
	p.inside = Rect2(minf(-hx * s, ends * s), -hz, 5.8, hz * 2.0)
	var box := func(what: int, x0: float, x1: float, y0: float, y1: float, z0: float, z1: float) -> void:
		_add(p, what, s * x0, s * x1, y0, y1, z0, z1)
	_add(p, FLOOR, -hx, hx, -2.2, 0.0, -hz, hz)
	_add(p, ROOF, -hx, hx, HIGH, HIGH + 1.2, -hz, hz)
	box.call(SOLID, ends, hx, 0.0, HIGH, -hz, hz)
	var z := -hz + W
	var a := minf(-hx * s, (ends - 1.35 - DOOR) * s)
	_windows(p, Vector2(a, z), Vector2(a + 5.8 - 1.35 - DOOR, z), Vector2(0, -1))
	box.call(LINTEL, ends - 1.35 - DOOR, ends - 1.35 + DOOR, HEAD, HIGH, -hz, -hz + W * 2.0)
	box.call(WALL, ends - 1.35 + DOOR, ends, 0.0, HIGH, -hz, -hz + W * 2.0)
	box.call(WALL, -hx, -hx + W * 2.0, 0.0, HIGH, -hz + W * 2.0, back)
	box.call(WALL, -hx, ends, 0.0, HIGH, back, hz)
	box.call(COUNTER, -hx + W * 2.0, ends - 1.3, 0.0, 1.05, 0.9, 1.5)
	box.call(SHELF, -hx + 0.6, ends - 1.4, 0.0, 2.0, back - 0.4, back)
	box.call(BENCH, -hx + 0.35, -hx + 0.85, 0.0, 0.48, -hz + 1.0, -hz + 3.2)
	p.till = Vector2(s * (ends - 2.6), 0.2)
	p.clerk_from = Vector2(s * (-hx + 1.0), 2.3)
	p.clerk_to = Vector2(s * (ends - 1.9), 2.3)
	p.ring = Vector2(s * (ends + hx) * 0.5, -hz - 5.0)


## One tall hall: cars drive in on one side, always open, and on the other there is a counter
## with somebody behind it and a wall full of paint.
static func _mods(p: Plan, hx: float, hz: float, s: float) -> void:
	var back := hz - W * 2.0
	var bay := hx - 4.9
	var box := func(what: int, x0: float, x1: float, y0: float, y1: float, z0: float, z1: float) -> void:
		_add(p, what, s * x0, s * x1, y0, y1, z0, z1)
	_add(p, FLOOR, -hx, hx, -2.2, 0.0, -hz, hz)
	_add(p, ROOF, -hx, hx, TALL, TALL + 1.0, -hz, hz)
	# The front: a window, the door, another one, and the way in for cars.
	var door := -hx + 2.9
	p.door = s * door
	var z := -hz + W
	for w: Vector2 in [Vector2(-hx, door - DOOR), Vector2(door + DOOR, bay - BAY - 0.4)]:
		_windows(p, Vector2(minf(w.x * s, w.y * s), z), Vector2(maxf(w.x * s, w.y * s), z), Vector2(0, -1), TALL)
	box.call(LINTEL, door - DOOR, door + DOOR, HEAD, TALL, -hz, -hz + W * 2.0)
	box.call(WALL, bay - BAY - 0.4, bay - BAY, 0.0, TALL, -hz, -hz + W * 2.0)
	box.call(LINTEL, bay - BAY, bay + BAY, BAY_HIGH, TALL, -hz, -hz + W * 2.0)
	box.call(WALL, bay + BAY, hx, 0.0, TALL, -hz, -hz + W * 2.0)
	for side: float in [-1.0, 1.0]:
		box.call(WALL, side * hx - W * (1.0 + side), side * hx + W * (1.0 - side), 0.0, TALL, -hz + W * 2.0, back)
	box.call(WALL, -hx, hx, 0.0, TALL, back, hz)
	# Where one talks to them, and what they have.
	box.call(COUNTER, -hx + W * 2.0, -hx + 3.4, 0.0, 1.05, 1.0, 1.6)
	box.call(CANS, -hx + 0.5, bay - BAY - 0.2, 0.0, 2.3, back - 0.4, back)
	box.call(BENCH, -hx + 0.3, -hx + 0.8, 0.0, 0.48, -hz + 0.9, -hz + 2.9)
	# Beside the car a bench full of tools, and behind it new tires and a compressor.
	box.call(TOOLS, hx - W * 2.0 - 0.62, hx - W * 2.0, 0.0, 0.95, -2.6, 1.4)
	box.call(TIRES, hx - 1.0, hx - 0.3, 0.0, 0.92, back - 0.85, back - 0.15)
	box.call(BIN, bay - 0.9, bay + 0.4, 0.0, 1.05, back - 0.62, back - 0.05)
	p.bay = Vector2(s * bay, -0.5)
	p.till = Vector2(s * (-hx + 2.0), 0.3)
	p.clerk_from = Vector2(s * (-hx + 1.0), 2.5)
	p.clerk_to = Vector2(s * (-hx + 3.6), 2.5)
