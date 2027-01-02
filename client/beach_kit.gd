class_name BeachKit
extends RefCounted
## What stands on a public beach for good: the towers of the lifeguards, the house with the
## restrooms, nets, trash cans, showers and signs. HouseKit asks for it and lends its tools;
## in the directions of each box the sea lies towards -z, and before the restrooms the lot.
##
## What lies on the sand, umbrellas, towels and all that, is drawn by BeachView.

const COLOURS: Array[String] = ["7fb2c9", "e9eff0", "5d93ac", "d9b45a", "b8763c", "7b5434", "3f5f73", "c9462f", "f2f0e6", "2f5570", "6f7f86", "efe6d0", "a8b9bd", "2d3336"]


static func add(h: HouseKit, hx: float, hz: float, y0: float, y1: float, look: int) -> void:
	match look & 15:
		Sands.CABIN:
			_cabin(h, hx, hz, y0, y1, look >> 4 & 63)
		Sands.LEG:
			_leg(h, y0, y1)
		Sands.RAILING:
			_railing(h, hx, hz, y0, y1)
		Sands.RESTROOMS:
			_restrooms(h, hx, hz, y0, y1)
		Sands.POST:
			_post(h, y0, y1)
		Sands.BARREL:
			_barrel(h, hx, y0, y1)
		Sands.SHOWER:
			_shower(h, y0, y1)
		Sands.SIGN:
			_sign(h, hx, y0, y1, look >> 4 & 63)


static func _plain(h: HouseKit, stuff := HouseKit.PLASTER) -> void:
	h._mat(stuff)
	h.k.tag.y = 0.0


## The cabin of a lifeguard: boards painted light blue, wider above than below, windows all round
## with shutters that are held open, a hip roof that sticks out, and a big number.
static func _cabin(h: HouseKit, hx: float, hz: float, y0: float, y1: float, number: int) -> void:
	var wall := HouseKit._c("7fb2c9")
	var trim := HouseKit._c("e9eff0")
	var roof := HouseKit._c("5d93ac")
	var eaves := y1 - 0.12
	h._mat(HouseKit.BOARDS)
	# It leans out a little to all sides.
	var lo := [Vector3(-hx + 0.12, y0, hz - 0.12), Vector3(hx - 0.12, y0, hz - 0.12), Vector3(hx - 0.12, y0, -hz + 0.12), Vector3(-hx + 0.12, y0, -hz + 0.12)]
	var hi := [Vector3(-hx, eaves, hz), Vector3(hx, eaves, hz), Vector3(hx, eaves, -hz), Vector3(-hx, eaves, -hz)]
	for m in 4:
		var n := (m + 1) % 4
		var wide: float = lo[m].distance_to(lo[n])
		h._quad(lo[m], lo[n], hi[n], hi[m], wall, Vector2.ZERO, Vector2(wide, 0), Vector2(wide, eaves - y0), Vector2(0, eaves - y0))
	_plain(h)
	var out := 0.42
	var top := Vector3(0, y1 + 0.62, 0)
	var rim: Array[Vector3] = [Vector3(-hx - out, eaves, hz + out), Vector3(hx + out, eaves, hz + out), Vector3(hx + out, eaves, -hz - out), Vector3(-hx - out, eaves, -hz - out)]
	h._mat(HouseKit.ROOFING)
	for m in 4:
		h._quad(rim[m], rim[(m + 1) % 4], top, top, roof, Vector2(0, 0), Vector2(hx * 2.0 + out * 2.0, 0), Vector2(hx + out, 1.9), Vector2(hx + out, 1.9))
	_plain(h)
	h._quad(rim[3], rim[2], rim[1], rim[0], trim.darkened(0.25))
	if h.level > 1:
		return
	for m in 4: # a board round the edge of the roof
		var a := rim[m]
		var b := rim[(m + 1) % 4]
		h._quad(a + Vector3(0, -0.11, 0), b + Vector3(0, -0.11, 0), b + Vector3(0, 0.03, 0), a + Vector3(0, 0.03, 0), trim)
	# Windows: to the sea nearly the whole front, at the sides a smaller one.
	var high := eaves - y0
	for m in 4:
		if m == 0: # behind is the door
			continue
		var along := Basis(Vector3.UP, [0.0, -PI * 0.5, PI, PI * 0.5][m] + PI)
		var away := [hz, hx, hz, hx][m] as float
		var half := (0.82 if m == 2 else 0.55) * (hx if m % 2 == 0 else hz)
		var at := func(x: float, y: float, off: float) -> Vector3: # on that wall, which leans
			return along * Vector3(x, 0, -(away - 0.12 * (1.0 - y / high)) - off) + Vector3(0, y0 + y, 0)
		h._mat(HouseKit.GLASS)
		h._quad(at.call(half, 1.05, 0.02), at.call(-half, 1.05, 0.02), at.call(-half, 1.85, 0.02), at.call(half, 1.85, 0.02), HouseKit._c("3f5f73"))
		if h.level == 0:
			_plain(h)
			for bar: Array in [[-half - 0.06, half + 0.06, 0.98, 1.05], [-half - 0.06, half + 0.06, 1.85, 1.92], [-half - 0.06, -half, 1.05, 1.85], [half, half + 0.06, 1.05, 1.85], [-0.03, 0.03, 1.05, 1.85]]:
				h._quad(at.call(bar[1], bar[2], 0.045), at.call(bar[0], bar[2], 0.045), at.call(bar[0], bar[3], 0.045), at.call(bar[1], bar[3], 0.045), trim)
			# the shutter over it, held up
			var a: Vector3 = at.call(half + 0.05, 1.93, 0.03)
			var b: Vector3 = at.call(-half - 0.05, 1.93, 0.03)
			var far: Vector3 = along * Vector3(0, 0, -0.62)
			h._quad(a + far, b + far, b, a, wall.darkened(0.12))
			h._quad(a, b, b + far, a + far, wall.darkened(0.4))
	if h.level > 0:
		return
	# The door, the number on both sides of the roof's corner and a can for rescues.
	h._quad(Vector3(-0.42, y0, hz + 0.0), Vector3(0.42, y0, hz + 0.0), Vector3(0.42, y0 + 1.95, hz + 0.01), Vector3(-0.42, y0 + 1.95, hz + 0.01), trim)
	h._quad(Vector3(0.28, y0 + 0.95, hz + 0.02), Vector3(0.34, y0 + 0.95, hz + 0.02), Vector3(0.34, y0 + 1.05, hz + 0.02), Vector3(0.28, y0 + 1.05, hz + 0.02), HouseKit._c("2d3336"))
	for side: float in [-1.0, 1.0]:
		_number(h, str(number), side, hx, y0 + 0.14, hz)
	var can := HouseKit._c("c9462f")
	h._box(Vector3(hx * 0.62, y0 + 0.42, -hz - 0.06), Vector3(0.09, 0.33, 0.07), can)
	h._box(Vector3(hx * 0.62, y0 + 0.78, -hz - 0.06), Vector3(0.03, 0.04, 0.03), HouseKit._c("2d3336"))


## Its number below the windows at the side.
static func _number(h: HouseKit, text: String, side: float, hx: float, y: float, _hz: float) -> void:
	_plain(h)
	const HIGH := 0.70
	var x0 := -Digits.wide(text) * 0.5
	for bar: Array in Digits.bars(text, false):
		var c: PackedVector2Array = bar[0]
		var p: Array[Vector3] = []
		for q in c:
			var up := q.y * HIGH
			p.append(Vector3(side * (hx - 0.12 * (1.0 - (up + 0.14) / 2.2) + 0.015), y + up, -side * (q.x + x0) * HIGH))
		for m in range(1, p.size() - 1):
			h._quad(p[0], p[m], p[m + 1], p[m + 1], HouseKit._c("f2f0e6"))


## Legs of thick timber, and from one to the next two that cross each other.
static func _leg(h: HouseKit, y0: float, y1: float) -> void:
	_plain(h)
	var wood := HouseKit._c("b8763c")
	h._box(Vector3(0, (y0 + y1) * 0.5, 0), Vector3(0.09, (y1 - y0) * 0.5, 0.09), wood)


## The braces between the legs belong to the deck: only that is known to stand in the middle.
static func deck(h: HouseKit, hx: float, hz: float, y0: float, y1: float) -> void:
	h._mat(HouseKit.PLANKS)
	h._boards(hx, hz, y1, HouseKit._c("c9c4b6"))
	_plain(h)
	var wood := HouseKit._c("b8763c")
	h._ring(-hx, -hz, hx, hz, y0, y1 - 0.05, y1, wood)
	h._quad(Vector3(-hx, y0, -hz), Vector3(hx, y0, -hz), Vector3(hx, y0, hz), Vector3(-hx, y0, hz), wood.darkened(0.45))
	if h.level > 1:
		return
	var leg := hx - 0.3
	var low := y1 - Sands.DECK_HIGH + 0.25
	for m in 4:
		var way := Basis(Vector3.UP, m * PI * 0.5)
		for s: float in [-1.0, 1.0]:
			var a := way * Vector3(-leg * s, 0, leg) + Vector3(0, low, 0)
			var b := way * Vector3(leg * s, 0, leg) + Vector3(0, y0 - 0.1, 0)
			var d := (b - a).normalized()
			h.k.box(h._t * Transform3D(Basis(d, way * Vector3.BACK, d.cross(way * Vector3.BACK)), (a + b) * 0.5), Vector3(a.distance_to(b) * 0.5, 0.025, 0.06), wood.darkened(0.1))


## The way up: planks between two rails.
static func way_up(h: HouseKit, hx: float, hz: float, line: Vector2) -> void:
	var ya := line.x - line.y * 0.5
	var yb := line.x + line.y * 0.5
	var at := func(x: float, y: float, z: float) -> Vector3: return Vector3(x, lerpf(ya, yb, (x + hx) / (hx * 2.0)) + y, z)
	h._mat(HouseKit.PLANKS)
	var grey := HouseKit._c("c9c4b6")
	h._quad(at.call(-hx, 0.0, hz), at.call(hx, 0.0, hz), at.call(hx, 0.0, -hz), at.call(-hx, 0.0, -hz), grey, Vector2(hz, -hx), Vector2(hz, hx), Vector2(-hz, hx), Vector2(-hz, -hx))
	_plain(h)
	var wood := HouseKit._c("b8763c")
	h._quad(at.call(-hx, -0.1, -hz), at.call(hx, -0.1, -hz), at.call(hx, -0.1, hz), at.call(-hx, -0.1, hz), wood.darkened(0.45))
	for s: float in [-1.0, 1.0]:
		var z := hz * s
		for b: Array in [[-0.16, 0.0, 0.03], [0.92, 1.0, 0.035], [0.48, 0.54, 0.025]]:
			var t: float = b[2]
			var c: Array[Vector3] = [at.call(-hx, b[0], z + t), at.call(hx, b[0], z + t), at.call(hx, b[1], z + t), at.call(-hx, b[1], z + t), at.call(-hx, b[0], z - t), at.call(hx, b[0], z - t), at.call(hx, b[1], z - t), at.call(-hx, b[1], z - t)]
			h._quad(c[0], c[1], c[2], c[3], wood)
			h._quad(c[5], c[4], c[7], c[6], wood)
			h._quad(c[3], c[2], c[6], c[7], wood)
		if h.level == 0:
			for m in 5:
				var x := lerpf(-hx + 0.1, hx - 0.1, m / 4.0)
				var foot: Vector3 = at.call(x, 0.0, z)
				h._box(foot + Vector3(0, 0.42, 0), Vector3(0.04, 0.58, 0.04), wood)


static func _railing(h: HouseKit, hx: float, hz: float, y0: float, y1: float) -> void:
	if h.level > 1:
		return
	_plain(h)
	var wood := HouseKit._c("b8763c")
	h._box(Vector3(0, y1 - 0.03, 0), Vector3(maxf(hx, 0.05), 0.03, maxf(hz, 0.05)), wood)
	h._box(Vector3(0, lerpf(y0, y1, 0.5), 0), Vector3(maxf(hx, 0.03), 0.03, maxf(hz, 0.03)), wood)
	var long := maxf(hx, hz)
	var many := maxi(roundi(long / 0.7), 1)
	for m in many + 1:
		var s := lerpf(-long + 0.04, long - 0.04, float(m) / many)
		h._box(Vector3(s if hx > hz else 0.0, (y0 + y1) * 0.5, 0.0 if hx > hz else s), Vector3(0.04, (y1 - y0) * 0.5, 0.04), wood)


## A low house of split block with a wide flat roof: doors at both ends of its front, and
## light comes in through a strip below the roof.
static func _restrooms(h: HouseKit, hx: float, hz: float, y0: float, y1: float) -> void:
	var wall := HouseKit._c("efe6d0")
	var eaves := y1 - 0.45
	h._mat(HouseKit.CONCRETE)
	h._ring(-hx, -hz, hx, hz, y0, eaves, y0 + 0.6, wall)
	_plain(h)
	h._box(Vector3(0, (eaves + y1) * 0.5 - 0.09, 0), Vector3(hx - 0.15, (y1 - eaves) * 0.5 - 0.09, hz - 0.15), HouseKit._c("2d3336"))
	h._slab(Vector3(0, y1 - 0.09, 0), Vector3(hx + 0.75, 0.09, hz + 0.95), HouseKit._c("5d93ac"))
	if h.level > 1:
		return
	var floor_ := y0 + 0.7
	h._box(Vector3(0, floor_ - 0.25, -hz - 0.9), Vector3(hx + 0.5, 0.27, 0.95), HouseKit._c("c9c4b6")) # where one stands before it
	for side: float in [-1.0, 1.0]:
		var x := side * (hx - 1.5)
		h._quad(Vector3(x + 0.55, floor_, -hz - 0.015), Vector3(x - 0.55, floor_, -hz - 0.015), Vector3(x - 0.55, floor_ + 2.1, -hz - 0.015), Vector3(x + 0.55, floor_ + 2.1, -hz - 0.015), HouseKit._c("2f5570"))
		if h.level == 0:
			FieldKit._words(h, "MEN" if side > 0.0 else "WOMEN", Vector3(x - side * 1.35, floor_ + 1.45, -hz - 0.02), 0.20, HouseKit._c("2f5570"))
			_plain(h)
	if h.level == 0: # a bench and a fountain to drink from in between
		h._box(Vector3(0, floor_ + 0.42, -hz - 0.28), Vector3(0.95, 0.035, 0.2), HouseKit._c("b8763c"))
		for side: float in [-0.75, 0.75]:
			h._box(Vector3(side, floor_ + 0.2, -hz - 0.28), Vector3(0.05, 0.2, 0.16), HouseKit._c("6f7f86"))


## One of the two a net hangs between.
static func _post(h: HouseKit, y0: float, y1: float) -> void:
	_plain(h)
	h.k.column(h._t * Transform3D(Basis.IDENTITY, Vector3(0, y0, 0)), 0.05, 0.05, y1 - y0, 8 if h.level == 0 else 4, HouseKit._c("a8b9bd"))
	if h.level == 0:
		h._box(Vector3(0, y0 + 0.9 + 0.5, 0), Vector3(0.1, 0.9, 0.1), HouseKit._c("2f5570")) # padded, so that nobody gets hurt


static func _barrel(h: HouseKit, r: float, y0: float, y1: float) -> void:
	_plain(h)
	var tin := HouseKit._c("2f5570")
	h.k.column(h._t * Transform3D(Basis.IDENTITY, Vector3(0, y0, 0)), r, r, y1 - y0, 12 if h.level == 0 else 6, tin, false)
	h.k.column(h._t * Transform3D(Basis.IDENTITY, Vector3(0, y1 - 0.22, 0)), r * 0.93, r * 0.93, 0.01, 12 if h.level == 0 else 6, HouseKit._c("2d3336"))
	if h.level == 0:
		for y: float in [0.3, 0.62]:
			h.k.column(h._t * Transform3D(Basis.IDENTITY, Vector3(0, lerpf(y0 + 0.3, y1, y), 0)), r * 1.03, r * 1.03, 0.03, 12, tin.lightened(0.12))


## To wash off the sand: a slab, a post and two shower heads.
static func _shower(h: HouseKit, y0: float, y1: float) -> void:
	_plain(h)
	var tile := HouseKit._c("7fb2c9")
	h.k.column(h._t * Transform3D(Basis.IDENTITY, Vector3(0, y0, 0)), 0.16, 0.14, y1 - y0, 10 if h.level == 0 else 5, tile)
	if h.level > 0:
		return
	h._box(Vector3(0, y0 + 0.5 + 0.03, 0), Vector3(1.1, 0.03, 1.1), HouseKit._c("c9c4b6"))
	for side: float in [-1.0, 1.0]:
		h._box(Vector3(side * 0.25, y1 - 0.15, 0), Vector3(0.14, 0.02, 0.02), HouseKit._c("a8b9bd"))
		h._box(Vector3(side * 0.38, y1 - 0.19, 0), Vector3(0.06, 0.025, 0.06), HouseKit._c("a8b9bd"))
		h._box(Vector3(side * 0.16, y0 + 1.5, 0), Vector3(0.03, 0.03, 0.03), HouseKit._c("a8b9bd"))


## The name of the beach on boards between two posts, for those who come from the street.
static func _sign(h: HouseKit, hx: float, y0: float, y1: float, beach: int) -> void:
	_plain(h)
	var wood := HouseKit._c("7b5434")
	for side: float in [-1.0, 1.0]:
		h._box(Vector3(side * (hx - 0.1), (y0 + y1) * 0.5, 0), Vector3(0.09, (y1 - y0) * 0.5, 0.09), wood)
	h._slab(Vector3(0, y1 - 0.62, 0), Vector3(hx - 0.19, 0.5, 0.045), HouseKit._c("2f5570"))
	if h.level > 0:
		return
	var text: String = (h.isl.beaches[beach][0] as String).to_upper() if beach < h.isl.beaches.size() else "BEACH"
	var high := minf(0.36, (hx * 2.0 - 0.7) / (text.length() * 5.6) * 6.0)
	for back: bool in [false, true]:
		FieldKit._words(h, text, Vector3(0, y1 - 0.62 - high * 0.5, 0.06 if back else -0.06), high, HouseKit._c("f2f0e6"), back)
