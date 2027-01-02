class_name HomeKit
extends RefCounted
## What the homes look like from inside: floors, walls, windows, stairs and furniture, and the garage.
## It goes into the same mesh as the house itself, see HouseKit.hollow. What moves, the doors, and
## the signs in front are in HomeView.
##
## The walls outside are not there for somebody who looks at them from behind. So a
## hole in the inner wall is all it takes to see the street through a window.

const IN := HouseKit.INDOORS
const LIVED_IN := 1.2 ## in place of the number of a building, for the shader: lit more warmly than a store
const OVERHEAD := 1.3 ## and the same for a ceiling, which no light from a window reaches
const WHITE := Color("f4f1e8")
const CEILING := Color("ece9e0")
const LAMPLIGHT := Color("fff3da")
const IRON := Color("2c3436")
const STEEL := Color("9da3a4")
const WALLS: Array[Color] = [Color("efe7d6"), Color("e8e4d8"), Color("d7dbd8"), Color("e6dcc6"), Color("dfe5dc"), Color("f0ece2")]
const ROOMS: Array[Color] = [Color("cfdbe2"), Color("e6d5c8"), Color("d5decb"), Color("e9dfc4"), Color("dcd4e0"), Color("d6e2df")]
const CARPETS: Array[Color] = [Color("b9aa94"), Color("8f989c"), Color("a3947c"), Color("7f8c86"), Color("a98f86")]
const WOODS: Array[Color] = [Color("a57d63"), Color("8d7358"), Color("b8936a"), Color("6d5240"), Color("9c8567")]
const CLOTH: Array[Color] = [Color("54616a"), Color("7a4a3c"), Color("5f6e57"), Color("8a8272"), Color("3f5668"), Color("9a7b4f"), Color("6e5a68")]
const BRIGHT: Array[Color] = [Color("c8902f"), Color("a34f3e"), Color("2f6f88"), Color("5d7a52"), Color("d7c9a8"), Color("7a3f52")]
const FRONTS: Array[Color] = [Color("e8e4d8"), Color("5d6f6b"), Color("9c7a58"), Color("cfd6d6"), Color("44545e")]
const TOPS: Array[Color] = [Color("3a3d3f"), Color("c9c4b6"), Color("7c6552"), Color("8a8a86")]


static func add(b: HouseKit, h: Homes.Home) -> void:
	var t := h.frame()
	b._t = t
	b._id = LIVED_IN
	var n := hash([roundi(h.x), roundi(h.z), h.level])
	_floors(b, h, n)
	for q in range(0, h.parts.size(), 8):
		_part(b, h, q, n)
	for q in range(0, h.windows.size(), 6):
		_window(b, h, q)
	for q in range(0, h.rooms.size(), 6): # a lamp in every room
		var y := (h.rooms[q + 1] + 1.0) * h.each - 0.2
		var mid := Vector3((h.rooms[q + 2] + h.rooms[q + 3]) * 0.5, y, (h.rooms[q + 4] + h.rooms[q + 5]) * 0.5)
		if h.rooms[q + 3] - h.rooms[q + 2] < 1.0 or h.rooms[q + 5] - h.rooms[q + 4] < 1.0:
			continue
		b._mat(HouseKit.GLOW, IN)
		b.k.column(t * Transform3D(Basis.IDENTITY, mid - Vector3(0, 0.1, 0)), 0.14, 0.2, 0.1, 12, LAMPLIGHT, false)
		for m in 12:
			var a := TAU * m / 12.0
			b.k.tri(t * (mid + Vector3(0, -0.1, 0)), t * (mid + Vector3(cos(a + TAU / 12.0) * 0.14, -0.1, -sin(a + TAU / 12.0) * 0.14)), t * (mid + Vector3(cos(a) * 0.14, -0.1, -sin(a) * 0.14)), LAMPLIGHT)
	if not h.garage.is_empty():
		_garage(b, h, n)
	if h.flat: # the door to the elevator
		b._t = t
		b._mat(HouseKit.PLASTER, IN)
		var x := h.lift.x
		var z := h.hz - Homes.WALL
		for s: float in [-1.0, 1.0]:
			b._slab(Vector3(x + s * 0.56, 1.07, z - 0.02), Vector3(0.06, 1.1, 0.03), WHITE)
		b._slab(Vector3(x, 2.17, z - 0.02), Vector3(0.62, 0.06, 0.03), WHITE)
		b._box(Vector3(x, 1.05, z - 0.01), Vector3(0.5, 1.05, 0.025), _pick(HouseKit.DOORS, n))
		for y: float in [0.6, 1.5]:
			b._box(Vector3(x, y, z - 0.03), Vector3(0.34, 0.32, 0.015), _pick(HouseKit.DOORS, n).lightened(0.06))
		b._box(Vector3(x - 0.42, 1.02, z - 0.07), Vector3(0.05, 0.02, 0.04), STEEL)
		b._box(Vector3(x, 0.012, z - 0.45), Vector3(0.45, 0.012, 0.28), Color("4b4038"))


static func _pick(list: Array[String], n: int) -> Color:
	return HouseKit._of(list, absi(n))


static func _of(list: Array[Color], n: int) -> Color:
	return list[absi(n) % list.size()]


# ------------------------------------------------------------ floors, ceilings and walls

## What the floor of a room is made of.
static func _ground(b: HouseKit, kind: int, n: int) -> Color:
	match kind:
		Homes.BATH:
			b._mat(HouseKit.CONCRETE, IN)
			return Color("c3ccce")
		Homes.BEDROOM:
			if n & 8 == 0:
				b._mat(HouseKit.PLASTER, IN)
				return _of(CARPETS, n >> 4)
	b._mat(HouseKit.PLANKS, IN)
	return _of(WOODS, n >> 2)


static func _floors(b: HouseKit, h: Homes.Home, n: int) -> void:
	# What there is to lie on, floor by floor, and what lies there: the rooms, and between them
	# the doorways.
	for q in range(0, h.parts.size(), 8):
		var what := int(h.parts[q])
		if what != Rooms.FLOOR and what != Homes.SLAB or what == Rooms.FLOOR and h.parts[q + 4] < -0.001 or h.parts[q + 1] < -h.hx - 0.01 or h.parts[q + 2] > h.hx + 0.01:
			continue
		var y := h.parts[q + 4]
		var level := roundi(y / h.each)
		var slab := Rect2(h.parts[q + 1], h.parts[q + 5], h.parts[q + 2] - h.parts[q + 1], h.parts[q + 6] - h.parts[q + 5])
		for r in range(0, h.rooms.size(), 6):
			if int(h.rooms[r + 1]) == level:
				var on := slab.intersection(Rect2(h.rooms[r + 2], h.rooms[r + 4], h.rooms[r + 3] - h.rooms[r + 2], h.rooms[r + 5] - h.rooms[r + 4]))
				if on.has_area():
					var tiles := int(h.rooms[r]) == Homes.BATH
					_lay(b, on, y, _ground(b, int(h.rooms[r]), n + level), 7.0 if tiles else 1.0)
		for p in range(0, h.parts.size(), 8):
			var over := int(h.parts[p])
			if (over == Homes.OVER or over == Rooms.LINTEL and level == 0) and int(h.parts[p + 3] / h.each) == level:
				var on := slab.intersection(Rect2(h.parts[p + 1], h.parts[p + 5], h.parts[p + 2] - h.parts[p + 1], h.parts[p + 6] - h.parts[p + 5]))
				if on.has_area():
					_lay(b, on, y, _ground(b, Homes.HALL, n + level))


static func _lay(b: HouseKit, r: Rect2, y: float, col: Color, fine := 1.0) -> void:
	var p := r.position
	var e := r.end
	b._quad(Vector3(p.x, y, e.y), Vector3(e.x, y, e.y), Vector3(e.x, y, p.y), Vector3(p.x, y, p.y), col, Vector2(p.x, e.y) * fine, e * fine, Vector2(e.x, p.y) * fine, p * fine)


## The colour of the walls of a room.
static func _paint(kind: int, n: int) -> Color:
	match kind:
		Homes.BATH:
			return Color("dfe8e8")
		Homes.BEDROOM, Homes.STUDY:
			return _of(ROOMS, n >> 6)
	return _of(WALLS, n >> 9)


static func _part(b: HouseKit, h: Homes.Home, q: int, n: int) -> void:
	var what := int(h.parts[q])
	var low := Vector3(h.parts[q + 1], h.parts[q + 3], h.parts[q + 5])
	var high := Vector3(h.parts[q + 2], h.parts[q + 4], h.parts[q + 6])
	var mid := (low + high) * 0.5
	var half := (high - low) * 0.5
	b._t = h.frame()
	match what:
		Homes.FULL, Rooms.FLOOR:
			return
		Rooms.ROOF, Homes.SLAB:
			b._mat(HouseKit.PLASTER, IN)
			b.k.tag.y = OVERHEAD
			b._quad(low, Vector3(high.x, low.y, low.z), Vector3(high.x, low.y, high.z), Vector3(low.x, low.y, high.z), CEILING)
			b._mat(HouseKit.PLASTER, IN)
			if what == Homes.SLAB: # its edges, where the stairs come up
				b._ring(low.x, low.z, high.x, high.z, low.y, high.y, 0.0, WHITE)
			return
		Rooms.WALL, Rooms.LINTEL, Homes.INNER, Homes.OVER:
			_wall(b, h, low, high, what, n)
			return
		Homes.STEP:
			b._mat(HouseKit.PLASTER, IN)
			b._box(Vector3(mid.x, (high.y - 0.03) * 0.5, mid.z), Vector3(half.x, (high.y - 0.03) * 0.5, half.z), WHITE, false)
			b._mat(HouseKit.PLANKS, IN)
			b._slab(Vector3(mid.x, high.y - 0.015, mid.z - 0.015), Vector3(half.x + 0.015, 0.015, half.z + 0.015), _of(WOODS, n >> 2))
			return
		Homes.RAIL:
			_rail(b, low, high, _of(WOODS, n >> 2))
			return
	# Furniture, with its back at the wall it stands at: in its own directions that is at +z, and x
	# is how wide it is.
	var out: Vector3 = [Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(-1, 0, 0)][int(h.parts[q + 7])]
	b._t = h.frame() * Transform3D(Basis(Vector3.UP.cross(out), Vector3.UP, out), Vector3(mid.x, low.y, mid.z))
	if absf(out.x) > 0.5:
		half = Vector3(half.z, half.y, half.x)
	_thing(b, h, what, half, hash([n, q]), n, q)


## What one sees of a wall: every side of it that is indoors, piece by piece in the colour of the room before
## it, with its skirting board and with holes where there are windows.
static func _wall(b: HouseKit, h: Homes.Home, low: Vector3, high: Vector3, what: int, n: int) -> void:
	var in_it := low.x > -h.hx - 0.01 and high.x < h.hx + 0.01 and low.z > -h.hz - 0.01 and high.z < h.hz + 0.01
	for side in 4: # as in FloorPlan: front, right, back, left. This side of the wall looks that way.
		var along_x := side % 2 == 0
		var plane: float = [low.z, high.x, high.z, low.x][side]
		var out: float = [-1.0, 1.0, 1.0, -1.0][side]
		if in_it and absf(plane) > (h.hz if along_x else h.hx) - 0.01:
			continue
		if not in_it and absf(plane - (h.garage[2] - Homes.THIN if along_x else INF)) < 0.01:
			continue
		var from := low.x if along_x else low.z
		var to := high.x if along_x else high.z
		if not in_it: # of the garage
			b._mat(HouseKit.PLASTER, IN)
			_piece(b, along_x, plane, out, from, to, low.y, high.y, 0.0, Color("cfcabd"))
			continue
		for level in h.floors:
			var y0 := maxf(low.y, level * h.each)
			var y1 := minf(high.y, (level + 1) * h.each)
			if y1 - y0 < 0.01:
				continue
			var stops: Array = [] ## [from, to, colour, the room's kind]
			for r in range(0, h.rooms.size(), 6):
				if int(h.rooms[r + 1]) != level:
					continue
				var edge := h.rooms[r + ((4 if out > 0.0 else 5) if along_x else (2 if out > 0.0 else 3))]
				if absf(edge - plane) > 0.03:
					continue
				var a := maxf(from, h.rooms[r + (2 if along_x else 4)])
				var e := minf(to, h.rooms[r + (3 if along_x else 5)])
				if e - a > 0.01:
					stops.append([a, e, _paint(int(h.rooms[r]), n + level)])
			stops.sort_custom(func(a: Array, e: Array) -> bool: return a[0] < e[0])
			var at := from
			var all: Array = []
			for s: Array in stops:
				if s[0] - at > 0.01:
					all.append([at, s[0], _of(WALLS, n >> 9)])
				all.append(s)
				at = maxf(at, s[1])
			if to - at > 0.01:
				all.append([at, to, _of(WALLS, n >> 9)])
			for s: Array in all:
				b._mat(HouseKit.PLASTER, IN)
				_with_windows(b, h, along_x, plane, out, s[0], s[1], y0, y1, s[2], what == Rooms.WALL or what == Rooms.LINTEL, level)
				if y0 < level * h.each + 0.05 and (s[1] as float) - (s[0] as float) > 0.15:
					b._mat(HouseKit.PLASTER, IN)
					_piece(b, along_x, plane + out * 0.014, out, s[0], s[1], y0, y0 + 0.09, 0.0, WHITE)
					_ledge(b, along_x, plane, out * 0.014, s[0], s[1], y0 + 0.09, WHITE)
	if what == Homes.OVER or what == Rooms.LINTEL:
		b._mat(HouseKit.PLASTER, IN)
		b._quad(low, Vector3(high.x, low.y, low.z), Vector3(high.x, low.y, high.z), Vector3(low.x, low.y, high.z), WHITE)
	if in_it and (what == Homes.OVER or what == Rooms.LINTEL):
		_casing(b, h, low, high, what == Rooms.LINTEL)


## The frame round a doorway, on both sides of the wall, and what lines it.
static func _casing(b: HouseKit, h: Homes.Home, low: Vector3, high: Vector3, front: bool) -> void:
	var y0 := floorf(low.y / h.each) * h.each
	var along_x := high.x - low.x > high.z - low.z if not front else true
	# The wall is as thick as the shorter side; a narrow doorway is still wider than that.
	var mid := (low + high) * 0.5
	var half := (high - low) * 0.5
	var wide := half.x if along_x else half.z
	var thick := half.z if along_x else half.x
	b._mat(HouseKit.PLASTER, IN)
	for s: float in [-1.0, 1.0]:
		var off := s * (wide + 0.045)
		var at := Vector3(mid.x + off, (y0 + low.y) * 0.5, mid.z) if along_x else Vector3(mid.x, (y0 + low.y) * 0.5, mid.z + off)
		var size := Vector3(0.045, (low.y - y0) * 0.5, thick + 0.018)
		b._box(at, size if along_x else Vector3(size.z, size.y, size.x), WHITE, false)
	var size := Vector3(wide + 0.09, 0.045, thick + 0.018)
	b._slab(Vector3(mid.x, low.y + 0.045, mid.z), size if along_x else Vector3(size.z, size.y, size.x), WHITE)


static func _with_windows(b: HouseKit, h: Homes.Home, along_x: bool, plane: float, out: float, from: float, to: float, y0: float, y1: float, col: Color, outer: bool, level: int) -> void:
	var at := from
	if outer:
		# The wall at the back of the house is the one whose inner side looks to the front.
		var wall := (2 if out < 0.0 else 0) if along_x else (1 if out < 0.0 else 3)
		var here: Array = []
		for w in range(0, h.windows.size(), 6):
			if int(h.windows[w]) == wall and int(h.windows[w + 1]) == level and h.windows[w + 2] < to - 0.005 and h.windows[w + 3] > from + 0.005:
				here.append(w) # or a part of it: one over the front door belongs to three pieces of wall
		here.sort_custom(func(a: int, e: int) -> bool: return h.windows[a + 2] < h.windows[e + 2])
		for w: int in here:
			var a := maxf(h.windows[w + 2], from)
			var e := minf(h.windows[w + 3], to)
			_piece(b, along_x, plane, out, at, a, y0, y1, level * h.each, col)
			_piece(b, along_x, plane, out, a, e, y0, minf(h.windows[w + 4], y1), level * h.each, col)
			_piece(b, along_x, plane, out, a, e, maxf(h.windows[w + 5], y0), y1, level * h.each, col)
			at = e
	_piece(b, along_x, plane, out, at, to, y0, y1, level * h.each, col)


## A piece of wall, looking towards `out` along z if it goes along x, else along x.
static func _piece(b: HouseKit, along_x: bool, plane: float, out: float, from: float, to: float, y0: float, y1: float, floor_y: float, col: Color) -> void:
	if to - from < 0.005 or y1 - y0 < 0.005:
		return
	var a := from
	var e := to
	if (out < 0.0) == along_x: # anticlockwise as seen from before it
		a = to
		e = from
	var at := func(s: float, y: float) -> Vector3: return Vector3(s, y, plane) if along_x else Vector3(plane, y, s)
	b._quad(at.call(a, y0), at.call(e, y0), at.call(e, y1), at.call(a, y1), col, Vector2(a, y0 - floor_y), Vector2(e, y0 - floor_y), Vector2(e, y1 - floor_y), Vector2(a, y1 - floor_y))


## The upper side of a narrow board at a wall.
static func _ledge(b: HouseKit, along_x: bool, plane: float, deep: float, from: float, to: float, y: float, col: Color) -> void:
	var r := Rect2(from, minf(plane, plane + deep), to - from, absf(deep)) if along_x else Rect2(minf(plane, plane + deep), from, absf(deep), to - from)
	_lay(b, r, y, col)


## What is round a window on the inside: its reveal, a sill and the bars.
static func _window(b: HouseKit, h: Homes.Home, q: int) -> void:
	var wall := int(h.windows[q])
	var along_x := wall % 2 == 0
	var s0 := h.windows[q + 2]
	var s1 := h.windows[q + 3]
	var y0 := h.windows[q + 4]
	var y1 := h.windows[q + 5]
	var out := -1.0 if wall == 0 or wall == 3 else 1.0
	var far := (h.hz if along_x else h.hx) * out ## the outside of the wall
	var near := far - out * Homes.WALL
	var at := func(s: float, y: float, d: float) -> Vector3: return Vector3(s, y, d) if along_x else Vector3(d, y, s)
	b._t = h.frame()
	b._mat(HouseKit.PLASTER, IN)
	var mid := (s0 + s1) * 0.5
	var bars := IRON if h.style == HouseKit.MODERN or h.flat else WHITE
	for p: Array in [[mid, y0 - 0.0, s1 - s0, 0.03], [mid, y1, s1 - s0, 0.03], [s0, (y0 + y1) * 0.5, 0.03, y1 - y0], [s1, (y0 + y1) * 0.5, 0.03, y1 - y0]]: # what lines the hole
		var size := Vector3((p[2] as float) * 0.5, (p[3] as float) * 0.5, Homes.WALL * 0.5 - 0.012)
		b._slab(at.call(p[0], p[1], (far + near) * 0.5 + 0.0), size if along_x else Vector3(size.z, size.y, size.x), WHITE)
	for p: Array in [[mid, y0 - 0.05, (s1 - s0) * 0.5 + 0.07, 0.04, 0.02], [mid, y0 + 0.005, (s1 - s0) * 0.5 + 0.09, 0.015, 0.05], [mid, y1 + 0.045, (s1 - s0) * 0.5 + 0.09, 0.045, 0.02], [s0 - 0.045, (y0 + y1) * 0.5, 0.045, (y1 - y0) * 0.5, 0.02], [s1 + 0.045, (y0 + y1) * 0.5, 0.045, (y1 - y0) * 0.5, 0.02]]:
		var size := Vector3(p[2], p[3], p[4])
		b._slab(at.call(p[0], p[1], near), size if along_x else Vector3(size.z, size.y, size.x), WHITE)
	var deep := far - out * 0.05
	var upright: Array = [0.5] if h.style == HouseKit.MODERN or h.flat else []
	for u: float in upright:
		var size := Vector3(0.025, (y1 - y0) * 0.5, 0.02)
		b._slab(at.call(lerpf(s0, s1, u), (y0 + y1) * 0.5, deep), size if along_x else Vector3(size.z, size.y, size.x), bars)
	if upright.is_empty():
		var size := Vector3((s1 - s0) * 0.5, 0.025, 0.02)
		b._slab(at.call(mid, (y0 + y1) * 0.5, deep), size if along_x else Vector3(size.z, size.y, size.x), bars)
	for p: Array in [[mid, y0 + 0.03, (s1 - s0) * 0.5, 0.03], [mid, y1 - 0.03, (s1 - s0) * 0.5, 0.03], [s0 + 0.03, (y0 + y1) * 0.5, 0.03, (y1 - y0) * 0.5], [s1 - 0.03, (y0 + y1) * 0.5, 0.03, (y1 - y0) * 0.5]]:
		var size := Vector3(p[2], p[3], 0.02)
		b._slab(at.call(p[0], p[1], deep), size if along_x else Vector3(size.z, size.y, size.x), bars)


## Whether there is a window behind something that stands at a wall.
static func _at_window(h: Homes.Home, q: int) -> bool:
	var wall := int(h.parts[q + 7])
	var along_x := wall % 2 == 0
	var from := h.parts[q + (1 if along_x else 5)]
	var to := h.parts[q + (2 if along_x else 6)]
	var back := absf(h.parts[q + [5, 2, 6, 1][wall]])
	if back < (h.hz if along_x else h.hx) - Homes.WALL - 0.2:
		return false # that wall is between two rooms
	for w in range(0, h.windows.size(), 6):
		if int(h.windows[w]) == wall and int(h.windows[w + 1]) == int((h.parts[q + 3] + 0.1) / h.each) and h.windows[w + 2] < to and h.windows[w + 3] > from:
			return true
	return false


static func _rail(b: HouseKit, low: Vector3, high: Vector3, wood: Color) -> void:
	var along_x := high.x - low.x > high.z - low.z
	var mid := (low + high) * 0.5
	var long := high.x - low.x if along_x else high.z - low.z
	b._mat(HouseKit.PLANKS, IN)
	b._slab(Vector3(mid.x, high.y - 0.03, mid.z), Vector3(long * 0.5, 0.03, 0.03) if along_x else Vector3(0.03, 0.03, long * 0.5), wood)
	b._mat(HouseKit.PLASTER, IN)
	var n := maxi(roundi(long / 0.13), 2)
	for m in n + 1:
		var s := -long * 0.5 + long * m / n
		var at := Vector3(mid.x + s, (low.y + high.y) * 0.5 - 0.03, mid.z) if along_x else Vector3(mid.x, (low.y + high.y) * 0.5 - 0.03, mid.z + s)
		var thick := 0.035 if m == 0 or m == n else 0.012
		b._box(at, Vector3(thick, (high.y - low.y) * 0.5 - 0.03, thick), WHITE, false)


static func _garage(b: HouseKit, h: Homes.Home, n: int) -> void:
	var g := h.garage
	b._t = h.frame()
	b._mat(HouseKit.CONCRETE, IN)
	_lay(b, Rect2(g[0], g[2] - Homes.THIN, g[1] - g[0], g[3] - g[2] + Homes.THIN), g[4], Color("a9a79d"))
	b._mat(HouseKit.GLOW, IN)
	var mid := (g[0] + g[1]) * 0.5
	for z: float in [lerpf(g[2], g[3], 0.3), lerpf(g[2], g[3], 0.75)]:
		b._box(Vector3(mid, g[5] - 0.03, z), Vector3(0.62, 0.03, 0.05), Color("fff7e6"), false)
		b._quad(Vector3(mid - 0.62, g[5] - 0.06, z - 0.05), Vector3(mid + 0.62, g[5] - 0.06, z - 0.05), Vector3(mid + 0.62, g[5] - 0.06, z + 0.05), Vector3(mid - 0.62, g[5] - 0.06, z + 0.05), Color("fff7e6"))
	# A board high up on the back wall, with boxes and cans on it, and tools under it.
	var wide := minf((g[1] - g[0]) * 0.5 - 0.3, 1.9)
	var y := g[4] + 1.62
	if g[5] - y < 0.5:
		return
	b._mat(HouseKit.PLANKS, IN)
	b._slab(Vector3(mid, y, g[3] - 0.17), Vector3(wide, 0.018, 0.17), _of(WOODS, n))
	b._mat(HouseKit.PLASTER, IN)
	var x := -wide + 0.1
	var m := 0
	while x < wide - 0.3:
		var w := 0.1 + (hash([n, m]) & 7) * 0.022
		var tall := 0.09 + (hash([n, m, 1]) & 7) * 0.013
		if hash([n, m, 2]) % 4 > 0:
			b._box(Vector3(mid + x + w, y + 0.018 + tall, g[3] - 0.17), Vector3(w - 0.01, tall, 0.12), [Color("a57d63"), Color("a34f3e"), Color("54616a"), Color("c9b48c"), Color("2f6f88")][hash([n, m, 3]) % 5])
		x += w * 2.0
		m += 1
	for t in 5:
		b._box(Vector3(mid - wide * 0.6 + t * wide * 0.3, y - 0.28, g[3] - 0.02), Vector3(0.025, 0.14, 0.012), IRON if t % 2 == 0 else Color("a34f3e"))


# ------------------------------------------------------------ furniture

## `half` is how large it is, its foot at 0 and its back at +z. `own` is a number of its own, `n`
## one the whole home has.
static func _thing(b: HouseKit, h: Homes.Home, what: int, half: Vector3, own: int, n: int, q: int) -> void:
	var wood := _of(WOODS, n >> 5)
	var cloth := _of(CLOTH, n >> 7)
	var x := half.x
	var z := half.z
	var tall := half.y * 2.0
	b._mat(HouseKit.PLASTER, IN)
	match what:
		Homes.SOFA, Homes.ARMCHAIR:
			_sofa(b, x, z, cloth if what == Homes.SOFA else _of(CLOTH, n >> 10), own)
		Homes.LOW_TABLE, Homes.TABLE:
			b._mat(HouseKit.PLANKS, IN)
			b._slab(Vector3(0, tall - 0.02, 0), Vector3(x, 0.02, z), wood)
			for s: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
				b._box(Vector3(s.x * (x - 0.05), tall * 0.5 - 0.02, s.y * (z - 0.05)), Vector3(0.03, tall * 0.5 - 0.02, 0.03), wood.darkened(0.15), false)
			b._mat(HouseKit.PLASTER, IN)
			if what == Homes.LOW_TABLE:
				b._box(Vector3(-x * 0.3, tall + 0.015, 0.02), Vector3(0.11, 0.015, 0.15), _of(BRIGHT, own))
				b._box(Vector3(-x * 0.28, tall + 0.04, 0.0), Vector3(0.1, 0.01, 0.13), _of(BRIGHT, own >> 3))
				_round(b, Vector3(x * 0.4, tall, 0), 0.035, 0.04, 0.09, 8, WHITE)
			else: # fruit in a bowl
				_round(b, Vector3(0, tall, 0), 0.07, 0.16, 0.07, 10, _of(BRIGHT, own + 2))
				for m in 4:
					b.k.box(b._t * Transform3D(Basis(Vector3.UP, m * 1.3), Vector3(cos(m * 1.6) * 0.06, tall + 0.08, sin(m * 1.6) * 0.06)), Vector3(0.035, 0.035, 0.035), [Color("a8412f"), Color("c8902f"), Color("7f9a3e")][(own + m) % 3], Vector2(0.6, 0.6))
		Homes.CHAIR:
			b._mat(HouseKit.PLANKS, IN)
			b._slab(Vector3(0, tall - 0.02, 0), Vector3(x, 0.02, z), wood)
			for s: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
				b._box(Vector3(s.x * (x - 0.025), (tall if s.y < 0.0 else 0.88) * 0.5, s.y * (z - 0.025)), Vector3(0.018, (tall if s.y < 0.0 else 0.88) * 0.5, 0.018), wood.darkened(0.15))
			for y: float in [0.62, 0.74, 0.86]:
				b._slab(Vector3(0, y, z - 0.025), Vector3(x - 0.04, 0.025, 0.01), wood)
		Homes.TV:
			b._mat(HouseKit.PLANKS, IN)
			b._slab(Vector3(0, tall * 0.5 + 0.04, 0), Vector3(x, tall * 0.5 - 0.04, z), wood)
			b._mat(HouseKit.PLASTER, IN)
			for m in 3:
				b._box(Vector3((m - 1) * x * 0.66, tall * 0.5 + 0.04, -z - 0.006), Vector3(x * 0.315, tall * 0.5 - 0.07, 0.008), WHITE if n & 1 else wood.lightened(0.08))
			b._box(Vector3(0, tall + 0.01, 0.06), Vector3(0.22, 0.01, 0.1), IRON)
			b._box(Vector3(0, tall + 0.06, 0.08), Vector3(0.05, 0.05, 0.02), IRON, false)
			b._slab(Vector3(0, tall + 0.44, 0.08), Vector3(0.66, 0.38, 0.022), Color("15181a"))
			b._mat(HouseKit.GLASS, IN)
			b._quad(Vector3(0.64, tall + 0.08, 0.055), Vector3(-0.64, tall + 0.08, 0.055), Vector3(-0.64, tall + 0.8, 0.055), Vector3(0.64, tall + 0.8, 0.055), Color("1d2a33"))
		Homes.SHELF:
			b._mat(HouseKit.PLANKS, IN)
			for s: float in [-1.0, 1.0]:
				b._box(Vector3(s * (x - 0.012), tall * 0.5, 0), Vector3(0.012, tall * 0.5, z), wood)
			b._quad(Vector3(x, 0, z - 0.01), Vector3(-x, 0, z - 0.01), Vector3(-x, tall, z - 0.01), Vector3(x, tall, z - 0.01), wood.darkened(0.25))
			var rows := 5
			for m in rows + 1:
				b._mat(HouseKit.PLANKS, IN)
				var y := 0.06 + m * (tall - 0.08) / rows
				b._slab(Vector3(0, y, 0), Vector3(x - 0.024, 0.012, z), wood)
				if m == rows:
					continue
				b._mat(HouseKit.PLASTER, IN)
				var s := -x + 0.05
				var k := 0
				while s < x - 0.08: # books, and now and then something else
					var r := hash([own, m, k])
					k += 1
					var wide := 0.018 + (r & 7) * 0.004
					if r >> 4 & 15 == 0:
						s += 0.1
						continue
					var up := 0.1 + (r >> 8 & 7) * 0.007
					b._box(Vector3(s + wide, y + 0.012 + up, 0.03), Vector3(wide - 0.002, up, 0.09), [_of(BRIGHT, r >> 12), _of(CLOTH, r >> 15), Color("d7cdbb")][(r >> 20) % 3])
					s += wide * 2.0
		Homes.PLANT:
			_round(b, Vector3.ZERO, 0.13, 0.17, 0.3, 10, _of(BRIGHT, own) if own & 1 else WHITE)
			b.k.tag = Vector2(IN * 16, 2.0)
			for m in 11:
				var a := m * 2.4 + own % 6
				var dir := Vector3(cos(a), 0, sin(a))
				var lean := 0.1 + (m % 4) * 0.055
				var foot := Vector3(0, 0.28, 0)
				var knee := Vector3(0, 0.55 + (m % 5) * 0.13, 0) + dir * lean
				var tip := knee + dir * 0.1 + Vector3(0, 0.1 - (m % 3) * 0.12, 0)
				var side := Vector3(-dir.z, 0, dir.x) * 0.055
				var green := Color("4f6b34").lerp(Color("7f9a4e"), (m % 4) * 0.25)
				b._quad(foot, knee - side, tip, knee + side, green, Vector2(0, 0), Vector2(0, 0.5), Vector2(0.1, 0.9), Vector2(0.2, 0.5))
				b._quad(foot, knee + side, tip, knee - side, green.darkened(0.15), Vector2(0, 0), Vector2(0, 0.5), Vector2(0.1, 0.9), Vector2(0.2, 0.5))
		Homes.LAMP:
			_round(b, Vector3.ZERO, 0.14, 0.13, 0.025, 12, IRON)
			_round(b, Vector3(0, 0.02, 0), 0.012, 0.012, tall - 0.3, 6, IRON)
			b._mat(HouseKit.GLOW)
			b.k.column(b._t * Transform3D(Basis.IDENTITY, Vector3(0, tall - 0.3, 0)), 0.18, 0.12, 0.28, 12, Color("ffe2a0"), true)
		Homes.PICTURE:
			_picture(b, x, half.y, own, n)
		Homes.RUG:
			b._slab(Vector3(0, 0.005, 0), Vector3(x, 0.005, z), _of(BRIGHT, n >> 12).darkened(0.25))
			_lay(b, Rect2(-x + 0.12, -z + 0.12, x * 2.0 - 0.24, z * 2.0 - 0.24), 0.0125, _of(WALLS, n >> 4).darkened(0.1))
			_lay(b, Rect2(-x + 0.22, -z + 0.22, x * 2.0 - 0.44, z * 2.0 - 0.44), 0.0145, _of(BRIGHT, n >> 12).lightened(0.05))
		Homes.KITCHEN_ROW:
			_kitchen(b, h, q, x, z, tall, n)
		Homes.FRIDGE:
			var white := n >> 3 & 1 == 0
			var col := Color("e3e5e3") if white else Color("a7adaf")
			b._box(Vector3(0, tall * 0.5, 0.03), Vector3(x, tall * 0.5, z - 0.03), col.darkened(0.12))
			b._slab(Vector3(0, 1.24, -z + 0.03), Vector3(x - 0.004, tall - 1.24 - 0.01, 0.03), col)
			b._slab(Vector3(0, 0.33, -z + 0.03), Vector3(x - 0.004, 0.28, 0.03), col)
			for y: float in [1.1, 0.56]:
				b._slab(Vector3(-x + 0.08, y, -z - 0.025), Vector3(0.012, 0.16, 0.012), STEEL.darkened(0.2))
		Homes.BED:
			_bed(b, x, z, wood, own, n)
		Homes.WARDROBE:
			b._mat(HouseKit.PLANKS, IN)
			b._box(Vector3(0, tall * 0.5, 0), Vector3(x, tall * 0.5, z), wood)
			b._mat(HouseKit.PLASTER, IN)
			var doors := maxi(roundi(x * 2.0 / 0.5), 2)
			for m in doors:
				var w := x * 2.0 / doors
				b._box(Vector3(-x + (m + 0.5) * w, tall * 0.5 + 0.03, -z - 0.01), Vector3(w * 0.5 - 0.008, tall * 0.5 - 0.06, 0.012), WHITE if n & 2 else wood.lightened(0.07))
				b._box(Vector3(-x + (m + (0.88 if m % 2 == 0 else 0.12)) * w, 1.0, -z - 0.03), Vector3(0.008, 0.07, 0.01), STEEL)
		Homes.DRAWERS:
			b._mat(HouseKit.PLANKS, IN)
			b._box(Vector3(0, tall * 0.5, 0), Vector3(x, tall * 0.5, z), wood)
			b._mat(HouseKit.PLASTER, IN)
			for m in 4:
				var y := 0.1 + (m + 0.5) * (tall - 0.14) / 4.0
				b._box(Vector3(0, y, -z - 0.008), Vector3(x - 0.02, (tall - 0.14) / 8.0 - 0.008, 0.01), WHITE if n & 2 else wood.lightened(0.07))
				for s: float in [-0.45, 0.45]:
					b._box(Vector3(s * x, y, -z - 0.026), Vector3(0.03, 0.008, 0.01), STEEL)
			_round(b, Vector3(-x * 0.6, tall, 0), 0.05, 0.07, 0.16, 8, _of(BRIGHT, own))
			b._slab(Vector3(x * 0.4, tall + 0.1, 0.05), Vector3(0.07, 0.1, 0.008), wood.darkened(0.3))
		Homes.DESK:
			b._mat(HouseKit.PLANKS, IN)
			b._slab(Vector3(0, tall - 0.015, 0), Vector3(x, 0.018, z), wood)
			b._box(Vector3(x - 0.22, tall * 0.5 - 0.02, 0), Vector3(0.2, tall * 0.5 - 0.02, z - 0.04), wood.darkened(0.08), false)
			for s: float in [-1.0, 1.0]:
				b._box(Vector3(-x + 0.03, tall * 0.5 - 0.02, s * (z - 0.05)), Vector3(0.022, tall * 0.5 - 0.02, 0.022), IRON, false)
			b._mat(HouseKit.PLASTER, IN)
			b._box(Vector3(-0.1, tall + 0.012, 0.16), Vector3(0.12, 0.008, 0.08), IRON)
			b._box(Vector3(-0.1, tall + 0.07, 0.18), Vector3(0.02, 0.07, 0.012), IRON, false)
			b._slab(Vector3(-0.1, tall + 0.3, 0.17), Vector3(0.31, 0.18, 0.012), Color("15181a"))
			b._mat(HouseKit.GLASS, IN)
			b._quad(Vector3(0.195, tall + 0.135, 0.156), Vector3(-0.395, tall + 0.135, 0.156), Vector3(-0.395, tall + 0.465, 0.156), Vector3(0.195, tall + 0.465, 0.156), Color("33566b"))
			b._mat(HouseKit.PLASTER, IN)
			b._slab(Vector3(-0.1, tall + 0.015, -0.12), Vector3(0.2, 0.008, 0.065), Color("3a3d3f"))
			b._box(Vector3(x * 0.7, tall + 0.03, 0.1), Vector3(0.11, 0.03, 0.14), _of(BRIGHT, own))
		Homes.TUB:
			var white := Color("f2f3f1")
			b._box(Vector3(0, tall * 0.5, -z + 0.02), Vector3(x, tall * 0.5, 0.02), white, false)
			for s: float in [-1.0, 1.0]:
				b._box(Vector3(s * (x - 0.03), tall * 0.5, 0), Vector3(0.03, tall * 0.5, z), white)
				b._slab(Vector3(0, tall - 0.02, s * (z - 0.04)), Vector3(x, 0.02, 0.04), white)
			_lay(b, Rect2(-x, -z, x * 2.0, z * 2.0), 0.16, Color("dde4e4"))
			b._wall(Vector2(x, z - 0.08), Vector2(-x, z - 0.08), 0.16, tall, 0.0, white)
			b._wall(Vector2(-x, -z + 0.08), Vector2(x, -z + 0.08), 0.16, tall, 0.0, Color("dde4e4"))
			b._slab(Vector3(x - 0.1, tall + 0.1, 0), Vector3(0.08, 0.015, 0.02), STEEL)
			b._box(Vector3(x - 0.03, tall + 0.06, 0), Vector3(0.015, 0.06, 0.02), STEEL)
		Homes.SHOWER:
			b._box(Vector3(0, 0.05, 0), Vector3(x, 0.05, z), Color("f2f3f1"))
			for s: Vector2 in [Vector2(-1, -1), Vector2(1, -1)]:
				b._box(Vector3(s.x * (x - 0.012), tall * 0.5, s.y * (z - 0.012)), Vector3(0.012, tall * 0.5, 0.012), STEEL, false)
			b._slab(Vector3(0, tall - 0.012, -z + 0.012), Vector3(x, 0.012, 0.012), STEEL)
			b._box(Vector3(0, 1.0, z - 0.03), Vector3(0.05, 0.05, 0.03), STEEL)
			b._box(Vector3(0, 1.5, z - 0.03), Vector3(0.01, 0.45, 0.01), STEEL)
			b._slab(Vector3(0, 1.95, z - 0.12), Vector3(0.09, 0.012, 0.09), STEEL)
		Homes.BASIN:
			b._box(Vector3(0, tall * 0.5 - 0.03, 0.02), Vector3(x - 0.03, tall * 0.5 - 0.03, z - 0.03), _of(FRONTS, n >> 8), false)
			for s: float in [-1.0, 1.0]:
				b._box(Vector3(s * (x - 0.03) * 0.5, tall * 0.5, -z + 0.045), Vector3((x - 0.03) * 0.5 - 0.01, tall * 0.5 - 0.09, 0.008), _of(FRONTS, n >> 8).lightened(0.08))
			b._slab(Vector3(0, tall - 0.03, 0), Vector3(x, 0.03, z), Color("f2f3f1"))
			_lay(b, Rect2(-x * 0.6, -z * 0.6, x * 1.2, z * 1.1), tall + 0.002, Color("c9d2d2"))
			b._box(Vector3(0, tall + 0.07, z * 0.72), Vector3(0.015, 0.07, 0.015), STEEL)
			b._slab(Vector3(0, tall + 0.13, z * 0.45), Vector3(0.012, 0.012, z * 0.3), STEEL)
			if _at_window(h, q):
				return
			b._slab(Vector3(0, 1.58, z - 0.012), Vector3(x * 0.72, 0.38, 0.012), WHITE)
			b._mat(HouseKit.GLASS, IN)
			b._quad(Vector3(x * 0.68, 1.22, z - 0.026), Vector3(-x * 0.68, 1.22, z - 0.026), Vector3(-x * 0.68, 1.94, z - 0.026), Vector3(x * 0.68, 1.94, z - 0.026), Color("a9bcc2"))
		Homes.TOILET:
			var white := Color("f2f3f1")
			b._box(Vector3(0, 0.56, z - 0.1), Vector3(x - 0.02, 0.2, 0.09), white)
			b._box(Vector3(0, 0.775, z - 0.1), Vector3(x - 0.005, 0.015, 0.105), white)
			_round(b, Vector3(0, 0, -0.06), 0.11, 0.15, 0.36, 10, white)
			b.k.column(b._t * Transform3D(Basis.from_scale(Vector3(1, 1, 1.25)), Vector3(0, 0.36, -0.08)), 0.19, 0.19, 0.035, 12, white.darkened(0.04), true)


static func _round(b: HouseKit, at: Vector3, r0: float, r1: float, high: float, sides: int, col: Color) -> void:
	b.k.column(b._t * Transform3D(Basis.IDENTITY, at), r0, r1, high, sides, col)


static func _sofa(b: HouseKit, x: float, z: float, col: Color, own: int) -> void:
	var arm := 0.1
	b._box(Vector3(0, 0.16, 0), Vector3(x - 0.02, 0.1, z - 0.02), col.darkened(0.15), false)
	for s: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		b._box(Vector3(s.x * (x - 0.06), 0.03, s.y * (z - 0.06)), Vector3(0.02, 0.03, 0.02), IRON, false)
	for s: float in [-1.0, 1.0]:
		b.k.box(b._t * Transform3D(Basis.IDENTITY, Vector3(s * (x - arm), 0.34, 0)), Vector3(arm, 0.28, z), col, Vector2(0.86, 0.97))
	b.k.box(b._t * Transform3D(Basis(Vector3.RIGHT, 0.1), Vector3(0, 0.55, z - 0.13)), Vector3(x - arm * 1.9, 0.32, 0.11), col, Vector2(0.97, 0.75))
	var seats := maxi(roundi((x * 2.0 - arm * 4.0) / 0.62), 1)
	var w := (x * 2.0 - arm * 4.0) / seats
	for m in seats:
		var at := -x + arm * 2.0 + (m + 0.5) * w
		b.k.box(b._t * Transform3D(Basis.IDENTITY, Vector3(at, 0.34, -0.09)), Vector3(w * 0.5 - 0.008, 0.095, z - 0.16), col.lightened(0.05), Vector2(0.95, 0.95))
		b.k.box(b._t * Transform3D(Basis(Vector3.RIGHT, 0.16), Vector3(at, 0.6, z - 0.28)), Vector3(w * 0.5 - 0.012, 0.19, 0.07), col.lightened(0.05), Vector2(0.94, 0.7))
	if seats > 1: # cushions
		for s: float in [-1.0, 1.0]:
			b.k.box(b._t * Transform3D(Basis(Vector3.UP, -s * 0.35) * Basis(Vector3.RIGHT, 0.3) * Basis(Vector3.BACK, s * 0.15), Vector3(s * (x - arm * 2.0 - 0.2), 0.59, z - 0.42)), Vector3(0.19, 0.18, 0.055), _of(BRIGHT, own + int(s)), Vector2(0.9, 0.7))


static func _bed(b: HouseKit, x: float, z: float, wood: Color, own: int, n: int) -> void:
	# As wide as a bed is; what is left beside it has a small table with a lamp.
	var beside := x * 2.0 > 1.9
	var half := x - 0.275 if beside else x
	var off := 0.275 if beside else 0.0
	b._mat(HouseKit.PLANKS, IN)
	b._slab(Vector3(off, 0.5, z - 0.03), Vector3(half, 0.5, 0.03), wood)
	b._box(Vector3(off, 0.19, 0), Vector3(half, 0.09, z - 0.02), wood.darkened(0.05))
	for s: Vector2 in [Vector2(-1, -1), Vector2(1, -1)]:
		b._box(Vector3(off + s.x * (half - 0.05), 0.06, s.y * (z - 0.07)), Vector3(0.03, 0.06, 0.03), wood.darkened(0.2), false)
	b._mat(HouseKit.PLASTER, IN)
	b.k.box(b._t * Transform3D(Basis.IDENTITY, Vector3(off, 0.39, -0.02)), Vector3(half - 0.03, 0.12, z - 0.06), Color("efece4"), Vector2(0.98, 0.99))
	var cover := _of(CLOTH, own) if own & 1 else _of(BRIGHT, own >> 2)
	b.k.box(b._t * Transform3D(Basis.IDENTITY, Vector3(off, 0.405, -0.32)), Vector3(half + 0.01, 0.135, z - 0.34), cover, Vector2(0.96, 0.99))
	b.k.box(b._t * Transform3D(Basis.IDENTITY, Vector3(off, 0.545, z - 0.86)), Vector3(half * 0.965, 0.012, 0.14), cover.lightened(0.35), Vector2(0.99, 0.95))
	var pillows := 2 if half > 0.65 else 1
	for m in pillows:
		var at := off + ((m * 2 - 1) * half * 0.49 if pillows == 2 else 0.0)
		b.k.box(b._t * Transform3D(Basis(Vector3.RIGHT, 0.22), Vector3(at, 0.57, z - 0.33)), Vector3(half * (0.43 if pillows == 2 else 0.7), 0.065, 0.2), Color("f6f4ee"), Vector2(0.86, 0.8))
	if beside:
		var at := -x + 0.25
		b._mat(HouseKit.PLANKS, IN)
		b._box(Vector3(at, 0.24, z - 0.22), Vector3(0.21, 0.24, 0.2), wood)
		b._mat(HouseKit.PLASTER, IN)
		b._box(Vector3(at, 0.34, z - 0.425), Vector3(0.18, 0.08, 0.008), WHITE if n & 2 else wood.lightened(0.07))
		_round(b, Vector3(at, 0.48, z - 0.2), 0.05, 0.02, 0.16, 8, _of(BRIGHT, own >> 4))
		b._mat(HouseKit.GLOW)
		b.k.column(b._t * Transform3D(Basis.IDENTITY, Vector3(at, 0.63, z - 0.2)), 0.11, 0.07, 0.15, 10, Color("ffe2a0"), true)


static func _kitchen(b: HouseKit, h: Homes.Home, q: int, x: float, z: float, tall: float, n: int) -> void:
	var front := _of(FRONTS, n >> 8)
	var top := _of(TOPS, n >> 11)
	b._box(Vector3(0, 0.05, 0.04), Vector3(x, 0.05, z - 0.04), IRON, false)
	b._box(Vector3(0, tall * 0.5 + 0.03, 0.01), Vector3(x, tall * 0.5 - 0.07, z - 0.02), front.darkened(0.2), false)
	b._slab(Vector3(0, tall - 0.02, -0.008), Vector3(x + 0.004, 0.02, z + 0.006), top)
	var many := maxi(roundi(x * 2.0 / 0.6), 2)
	var w := x * 2.0 / many
	var stove := 0 if n & 64 else many - 1
	for m in many:
		var at := -x + (m + 0.5) * w
		if m == stove:
			b._box(Vector3(at, 0.47, -z + 0.005), Vector3(w * 0.5 - 0.008, 0.35, 0.012), Color("2a2d2f"))
			b._mat(HouseKit.GLASS, IN)
			b._box(Vector3(at, 0.43, -z - 0.008), Vector3(w * 0.36, 0.16, 0.006), Color("15181a"))
			b._mat(HouseKit.PLASTER, IN)
			b._slab(Vector3(at, 0.68, -z - 0.035), Vector3(w * 0.38, 0.01, 0.01), STEEL)
			for s in 4:
				b._box(Vector3(at + (s - 1.5) * 0.11, 0.78, -z - 0.012), Vector3(0.016, 0.016, 0.012), STEEL)
			b._slab(Vector3(at, tall + 0.004, 0), Vector3(w * 0.5 - 0.01, 0.006, z - 0.05), Color("1c2022"))
			for s: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
				_round(b, Vector3(at + s.x * w * 0.24, tall + 0.01, s.y * 0.13), 0.075, 0.075, 0.006, 12, Color("44494c"))
			continue
		if (m + (n >> 4)) % 3 == 0: # drawers
			for y: float in [0.22, 0.44, 0.66]:
				b._box(Vector3(at, y + 0.02, -z + 0.005), Vector3(w * 0.5 - 0.006, 0.1, 0.012), front)
				b._box(Vector3(at, y + 0.07, -z - 0.018), Vector3(0.07, 0.006, 0.008), STEEL)
		else:
			b._box(Vector3(at, 0.47, -z + 0.005), Vector3(w * 0.5 - 0.006, 0.35, 0.012), front)
			b._box(Vector3(at + (w * 0.36 if m % 2 == 0 else -w * 0.36), 0.7, -z - 0.018), Vector3(0.007, 0.06, 0.008), STEEL)
	# The sink, in the middle of what is left.
	var sink := -x + (many * 0.5 + (0.5 if stove == 0 else -0.5)) * w
	_lay_in(b, Rect2(sink - 0.26, -0.17, 0.52, 0.34), tall + 0.0015, STEEL)
	_lay_in(b, Rect2(sink - 0.23, -0.14, 0.46, 0.28), tall + 0.0035, Color("6f777a"))
	b._box(Vector3(sink, tall + 0.11, z - 0.09), Vector3(0.012, 0.11, 0.012), STEEL)
	b._slab(Vector3(sink, tall + 0.21, z - 0.18), Vector3(0.01, 0.01, 0.1), STEEL)
	# Cupboards above, and tiles between, where there is no window.
	var wall := int(h.parts[q + 7])
	var along_x := wall % 2 == 0
	var level := roundi(h.parts[q + 3] / h.each)
	var back := Vector2(h.parts[q + 1], h.parts[q + 2]) if along_x else Vector2(h.parts[q + 5], h.parts[q + 6])
	for o in range(0, h.windows.size(), 6):
		if int(h.windows[o]) == wall and int(h.windows[o + 1]) == level and h.windows[o + 2] < back.y + 0.1 and h.windows[o + 3] > back.x - 0.1:
			return
	b._mat(HouseKit.CONCRETE, IN)
	b._quad(Vector3(x, tall, z - 0.006), Vector3(-x, tall, z - 0.006), Vector3(-x, 1.5, z - 0.006), Vector3(x, 1.5, z - 0.006), Color("dfe3df"), Vector2(0, 0), Vector2(x * 18.0, 0), Vector2(x * 18.0, 6.0), Vector2(0, 6.0))
	b._mat(HouseKit.PLASTER, IN)
	for m in many:
		var at := -x + (m + 0.5) * w
		if m == stove: # a hood
			b.k.box(b._t * Transform3D(Basis.IDENTITY, Vector3(at, 1.68, z - 0.24)), Vector3(w * 0.48, 0.08, 0.24), STEEL, Vector2(0.45, 0.5))
			b._box(Vector3(at, 2.0, z - 0.14), Vector3(0.12, 0.26, 0.12), STEEL)
			continue
		b._slab(Vector3(at, 1.84, z - 0.17), Vector3(w * 0.5, 0.34, 0.17), front.darkened(0.2))
		b._box(Vector3(at, 1.84, z - 0.345), Vector3(w * 0.5 - 0.006, 0.335, 0.01), front)
		b._box(Vector3(at + (w * 0.36 if m % 2 == 0 else -w * 0.36), 1.6, z - 0.365), Vector3(0.007, 0.06, 0.008), STEEL)


static func _lay_in(b: HouseKit, r: Rect2, y: float, col: Color) -> void:
	_lay(b, r, y, col)


## Something to look at: hills and a sun, the sea, or only shapes.
static func _picture(b: HouseKit, x: float, half_y: float, own: int, n: int) -> void:
	var y := half_y
	var frame := [IRON, WHITE, _of(WOODS, n)][own % 3] as Color
	b._slab(Vector3(0, y, 0), Vector3(x, y, 0.014), frame)
	var z := -0.0165
	var w := x - 0.045
	var t := y - 0.045
	var at := func(a: float, c: float, d := 0.0) -> Vector3: return Vector3(-a * w, y + c * t, z - d)
	var sky := [Color("cfdde0"), Color("e8c9a0"), Color("dccfb8"), Color("a9c4cc")][own >> 2 & 3] as Color
	b._quad(at.call(-1, -1), at.call(1, -1), at.call(1, 1), at.call(-1, 1), sky)
	match own >> 4 & 3:
		0, 1: # hills before the sky
			b._quad(at.call(-1, -1, 0.001), at.call(1, -1, 0.001), at.call(1, 0.1, 0.001), at.call(-1, -0.25, 0.001), Color("7f8c6a"))
			b._quad(at.call(-1, -1, 0.002), at.call(1, -1, 0.002), at.call(1, -0.55, 0.002), at.call(-1, -0.05, 0.002), Color("55664a"))
			b._quad(at.call(0.25, 0.35, 0.001), at.call(0.45, 0.35, 0.001), at.call(0.45, 0.62, 0.001), at.call(0.25, 0.62, 0.001), Color("e0a060"))
		2: # the sea
			b._quad(at.call(-1, -1, 0.001), at.call(1, -1, 0.001), at.call(1, -0.1, 0.001), at.call(-1, -0.1, 0.001), Color("3f6f86"))
			b._quad(at.call(-1, -1, 0.002), at.call(1, -1, 0.002), at.call(1, -0.8, 0.002), at.call(-1, -0.45, 0.002), Color("d8c49a"))
			b._quad(at.call(-0.25, -0.18, 0.002), at.call(0.05, -0.18, 0.002), at.call(-0.05, 0.45, 0.002), at.call(-0.07, 0.45, 0.002), WHITE)
		_: # shapes
			for m in 5:
				var a := -0.8 + (own >> (m * 3) & 7) * 0.16
				var c := -0.75 + (own >> (m * 3 + 2) & 7) * 0.13
				b._quad(at.call(a, c, 0.001 + m * 0.001), at.call(a + 0.45, c, 0.001 + m * 0.001), at.call(a + 0.45, c + 0.5, 0.001 + m * 0.001), at.call(a, c + 0.5, 0.001 + m * 0.001), _of(BRIGHT, own + m * 5))
