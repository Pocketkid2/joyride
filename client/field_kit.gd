class_name FieldKit
extends RefCounted
## What stands on an airfield: the terminal, the control tower, hangars, fences and masts; and
## what there is at a military base besides.
## HouseKit asks for it and lends its tools; in a building's own directions x runs along
## its front, and that is at -z.

## The first ones as in tools/world/airfields.gd, the others as in tools/world/base.gd.
enum { TERMINAL, JETWAY, CONTROL, HANGAR, SKIN, STATION, HUT, SOCK, MAST, FENCE, WATCH, WIRE, GATE, BARRACKS, BAGS, NOTICE }
const FROM_AFAR: Array[int] = [TERMINAL, JETWAY, CONTROL, HANGAR, SKIN, STATION, WATCH, BARRACKS] ## what one sees of it a long way off
const OLIVE := "565a3f"
## Every colour that only the military base has, for HouseKit to know before the threads start.
const ARMY: Array[String] = ["6b5b45", "4a4f43", "ffe9b8", "8f9596", "c9bb9a", "bdb08f", "c4b595", "5b6152", "cdbf9d", "b5a785", "3b3f2e", "a8976f", "9c8b64", "b09f78", "e9e2c4", "27406b", "565a3f"]

const SHEETS: Array[String] = ["cfc9b8", "9da3a4", "7f8b8f", "a57d63", "8a3a2c", "bfe0dc"]
## Letters as lines on a grid 4 wide and 6 high.
const LETTERS := {
	"A": [[0, 0, 2, 6, 4, 0], [0.8, 2.2, 3.2, 2.2]], "I": [[2, 0, 2, 6]], "R": [[0, 0, 0, 6, 3, 6, 4, 5, 4, 4, 3, 3, 0, 3], [2, 3, 4, 0]],
	"P": [[0, 0, 0, 6, 3, 6, 4, 5, 4, 4, 3, 3, 0, 3]], "O": [[1, 0, 3, 0, 4, 1, 4, 5, 3, 6, 1, 6, 0, 5, 0, 1, 1, 0]], "T": [[0, 6, 4, 6], [2, 0, 2, 6]],
	"W": [[0, 6, 1, 0, 2, 4, 3, 0, 4, 6]], "E": [[4, 0, 0, 0, 0, 6, 4, 6], [0, 3, 3, 3]], "S": [[0, 1, 1, 0, 3, 0, 4, 1, 4, 2, 3, 3, 1, 3, 0, 4, 0, 5, 1, 6, 3, 6, 4, 5]],
	"C": [[4, 1, 3, 0, 1, 0, 0, 1, 0, 5, 1, 6, 3, 6, 4, 5]], "G": [[4, 5, 3, 6, 1, 6, 0, 5, 0, 1, 1, 0, 3, 0, 4, 1, 4, 3, 2.4, 3]],
	"L": [[0, 6, 0, 0, 4, 0]], "Y": [[0, 6, 2, 3, 4, 6], [2, 3, 2, 0]],
	"B": [[0, 3, 3, 3, 4, 4, 4, 5, 3, 6, 0, 6, 0, 0, 3, 0, 4, 1, 4, 2, 3, 3]], "D": [[0, 0, 0, 6, 2.6, 6, 4, 4.6, 4, 1.4, 2.6, 0, 0, 0]], "F": [[0, 0, 0, 6, 4, 6], [0, 3, 3, 3]],
	"H": [[0, 0, 0, 6], [4, 0, 4, 6], [0, 3, 4, 3]], "K": [[0, 0, 0, 6], [4, 6, 0, 2.4], [1.4, 3.6, 4, 0]], "M": [[0, 0, 0, 6, 2, 2.6, 4, 6, 4, 0]], "N": [[0, 0, 0, 6, 4, 0, 4, 6]],
	"Q": [[1, 0, 3, 0, 4, 1, 4, 5, 3, 6, 1, 6, 0, 5, 0, 1, 1, 0], [2.4, 1.8, 4.4, -0.4]], "U": [[0, 6, 0, 1, 1, 0, 3, 0, 4, 1, 4, 6]], "V": [[0, 6, 2, 0, 4, 6]]}


static func add(h: HouseKit, hx: float, hz: float, y0: float, y1: float, floors: int, look: int) -> void:
	if h.level == 2 and h._style not in FROM_AFAR:
		return
	match h._style:
		TERMINAL:
			if floors == 0:
				_hall(h, hx, hz, y0, y1)
			else:
				_wing(h, hx, hz, y0, y1)
		JETWAY:
			_jetway(h, hx, hz, y0, y1)
		CONTROL:
			if floors == 0:
				_shaft(h, hx, y0, y1)
			else:
				_cab(h, hx, y0, y1)
		HANGAR:
			_hangar(h, hx, hz, y0, y1, floors * 0.5, look & HouseKit.FLIP != 0)
		SKIN:
			h._mat(HouseKit.RIBBED)
			h._box(Vector3(0, (y0 + y1) * 0.5, 0), Vector3(hx, (y1 - y0) * 0.5, hz), _sheet(h))
		STATION:
			_station(h, hx, hz, y0, y1)
		HUT:
			_hut(h, hx, hz, y0, y1)
		SOCK:
			_sock(h, y0, y1)
		MAST:
			_mast(h, y0, y1)
		FENCE:
			_fence(h, hx, y0, y1)
		WATCH:
			if floors == 0: # the others are only its legs
				_watchtower(h, hx, y0, y1)
		WIRE:
			_wire(h, hx, y0, y1)
		GATE:
			_gatehouse(h, hx, hz, y0, y1)
		BARRACKS:
			if floors == 0:
				_barracks(h, hx, hz, y0, y1)
			else:
				_headquarters(h, hx, hz, y0, y1, floors)
		BAGS:
			_sandbags(h, hx, hz, y0, y1)
		NOTICE:
			if floors == 0:
				_notice(h, y0, y1)
			elif floors == 1:
				_name_board(h, hx, y0, y1)
			else:
				_flag(h, y0, y1)


static func _sheet(h: HouseKit) -> Color:
	return HouseKit._of(SHEETS, h._pal)


static func _plain(h: HouseKit) -> void:
	h._mat(HouseKit.PLASTER)
	h.k.tag.y = 0.0


## Words on the front, or on the back of a building.
static func _words(h: HouseKit, text: String, at: Vector3, high: float, col: Color, back := false) -> void:
	h._mat(HouseKit.GLOW)
	var u := high / 6.0
	var way := 1.0 if back else -1.0
	var x := -(text.length() * 5.6 - 1.6) * u * 0.5
	for letter in text:
		for line: Array in LETTERS.get(letter, []):
			for n in range(0, line.size() - 2, 2):
				var a := Vector2(x + line[n] * u, line[n + 1] * u)
				var b := Vector2(x + line[n + 2] * u, line[n + 3] * u)
				var d := (b - a).normalized() * u * 0.42
				var s := Vector2(-d.y, d.x)
				a -= d
				b += d
				var p: Array[Vector3] = []
				for q: Vector2 in [a - s, b - s, b + s, a + s]:
					p.append(at + Vector3(q.x * way, q.y, 0))
				h._quad(p[0], p[1], p[2], p[3], col)
		x += 5.6 * u


# ------------------------------------------------------------ the terminal

## A hall of glass under a roof that rises like a wing over the road in front of it.
static func _hall(h: HouseKit, hx: float, hz: float, y0: float, y1: float) -> void:
	var y := y0 + 0.85
	var tall := y1 - y
	var roof: Array[Vector2] = [Vector2(-hz - 9.5, tall * 0.86), Vector2(-hz - 5.0, tall * 0.92), Vector2(-hz * 0.72, tall * 0.985), Vector2(-hz * 0.36, tall), Vector2(0, tall * 0.97), Vector2(hz * 0.4, tall * 0.88), Vector2(hz * 0.75, tall * 0.76), Vector2(hz + 4.0, tall * 0.62)]
	var top := func(z: float) -> float:
		for m in roof.size() - 1:
			if z <= roof[m + 1].x:
				return y + lerpf(roof[m].y, roof[m + 1].y, (z - roof[m].x) / (roof[m + 1].x - roof[m].x)) - 0.4
		return y
	h._solid(hx * 0.97, hz * 0.97, y0, y + tall * 0.6)
	var glass := HouseKit._c("5f7880")
	glass.a = 0.75
	h._mat(HouseKit.CONCRETE)
	h._ring(-hx, -hz, hx, hz, y0, y + 0.5, y, HouseKit._c("9a9890"))
	h._mat(HouseKit.PLASTER, HouseKit.CURTAIN)
	var fy: float = top.call(-hz)
	var by: float = top.call(hz)
	h._wall(Vector2(hx, -hz), Vector2(-hx, -hz), y + 0.5, fy, y + 0.5, glass, 1.6)
	h._wall(Vector2(-hx, hz), Vector2(hx, hz), y + 0.5, by, y + 0.5, glass, 1.6)
	var cuts: Array[float] = [-hz]
	for p in roof:
		if absf(p.x) < hz - 0.1:
			cuts.append(p.x)
	cuts.append(hz)
	for m in cuts.size() - 1:
		var a := cuts[m]
		var b := cuts[m + 1]
		var ya: float = top.call(a)
		var yb: float = top.call(b)
		h._quad(Vector3(hx, y + 0.5, b), Vector3(hx, y + 0.5, a), Vector3(hx, ya, a), Vector3(hx, yb, b), glass, Vector2(-b, 0), Vector2(-a, 0), Vector2(-a, ya - y - 0.5), Vector2(-b, yb - y - 0.5))
		h._quad(Vector3(-hx, y + 0.5, a), Vector3(-hx, y + 0.5, b), Vector3(-hx, yb, b), Vector3(-hx, ya, a), glass, Vector2(a, 0), Vector2(b, 0), Vector2(b, yb - y - 0.5), Vector2(a, ya - y - 0.5))
	_plain(h)
	var white := HouseKit._c("f4f4ee")
	var out := hx + 2.5
	for m in roof.size() - 1:
		var a := roof[m]
		var b := roof[m + 1]
		h._quad(Vector3(-out, y + b.y, b.x), Vector3(out, y + b.y, b.x), Vector3(out, y + a.y, a.x), Vector3(-out, y + a.y, a.x), white)
		if h.level == 2:
			continue
		h._quad(Vector3(out, y + b.y - 0.55, b.x), Vector3(-out, y + b.y - 0.55, b.x), Vector3(-out, y + a.y - 0.55, a.x), Vector3(out, y + a.y - 0.55, a.x), white.darkened(0.25))
		h._quad(Vector3(out, y + b.y - 0.55, b.x), Vector3(out, y + a.y - 0.55, a.x), Vector3(out, y + a.y, a.x), Vector3(out, y + b.y, b.x), white)
		h._quad(Vector3(-out, y + a.y - 0.55, a.x), Vector3(-out, y + b.y - 0.55, b.x), Vector3(-out, y + b.y, b.x), Vector3(-out, y + a.y, a.x), white)
	if h.level == 2:
		return
	for e: Array in [[roof[0], -1.0], [roof[-1], 1.0]]:
		var p: Vector2 = e[0]
		var s: float = e[1]
		h._quad(Vector3(-out * s, y + p.y - 0.55, p.x), Vector3(out * s, y + p.y - 0.55, p.x), Vector3(out * s, y + p.y, p.x), Vector3(-out * s, y + p.y, p.x), white)
	# Slanting columns along the kerb, and between them the ways in.
	var many := 10
	for m in many + 1:
		var x := -hx + hx * 2.0 * m / many
		h._beam(Vector3(x, y - 0.1, -hz - 5.2), Vector3(x, y + tall * 0.88 - 0.4, -hz - 7.6), 0.22, white.darkened(0.08))
	_words(h, "WESTERLY AIRPORT", Vector3(0, y + 9.6, -hz - 0.18), 1.7, HouseKit._c("ffffff"))
	_words(h, "WESTERLY", Vector3(0, y + 7.6, hz + 0.18), 1.3, HouseKit._c("ffffff"), true)
	_plain(h)
	for s: float in [-1.0, 1.0]:
		for q: float in [0.22, 0.62]:
			_entrance(h, Vector3(s * hx * q, y, -hz), white)
	# What turns up on a roof like that: ducts and an antenna.
	if h.level == 0:
		for m in 4:
			h._box(Vector3(-hx * 0.6 + m * hx * 0.4, y + tall * 0.9, hz * 0.45), Vector3(2.2, 1.1, 1.6), HouseKit._c("b0b4b4"))


static func _entrance(h: HouseKit, at: Vector3, white: Color) -> void:
	_plain(h)
	h._box(at + Vector3(0, 1.6, -0.9), Vector3(3.4, 1.6, 0.9), white.darkened(0.1))
	if h.level > 0:
		return
	h._mat(HouseKit.GLASS)
	for m in 4:
		h._box(at + Vector3(-2.35 + m * 1.57, 1.25, -1.83), Vector3(0.7, 1.2, 0.02), HouseKit._c("2c3436"))
	h._mat(HouseKit.GLOW)
	h._box(at + Vector3(0, 2.8, -1.83), Vector3(2.6, 0.18, 0.02), HouseKit._c("ffe2a0"))


## On either side of the hall: two floors with the gates on the upper one.
static func _wing(h: HouseKit, hx: float, hz: float, y0: float, y1: float) -> void:
	var y := y0 + 0.85
	h._solid(hx * 0.97, hz * 0.97, y0, y1 - 0.1)
	var white := HouseKit._c("e8e4d8")
	h._mat(HouseKit.CONCRETE)
	h._ring(-hx, -hz, hx, hz, y0, y + 0.4, y, HouseKit._c("9a9890"))
	var wall := HouseKit._c("d7d0bf")
	wall.a = 0.2
	h._mat(HouseKit.PLASTER, HouseKit.RIBBON)
	h._ring(-hx, -hz, hx, hz, y + 0.4, y + 4.0, y + 0.4, wall, 6.0)
	var glass := HouseKit._c("5f7880")
	glass.a = 0.75
	h._mat(HouseKit.PLASTER, HouseKit.CURTAIN)
	h._ring(-hx, -hz, hx, hz, y + 4.0, y + 7.6, y + 4.0, glass, 1.6)
	_plain(h)
	h._ring(-hx - 0.5, -hz - 0.5, hx + 0.5, hz + 0.5, y + 7.6, y1, y, white)
	if h.level < 2:
		h._quad(Vector3(-hx - 0.5, y + 7.6, -hz - 0.5), Vector3(hx + 0.5, y + 7.6, -hz - 0.5), Vector3(hx + 0.5, y + 7.6, hz + 0.5), Vector3(-hx - 0.5, y + 7.6, hz + 0.5), white.darkened(0.3))
		_plain(h)
		h._box(Vector3(0, y + 4.0, -hz - 2.2), Vector3(hx, 0.18, 2.2), white)
	h._parapet(hx + 0.5, hz + 0.5, y1, 0.8, white, HouseKit._c("b0b4b4"))
	if h.level == 0:
		_plain(h)
		for m in 5: # machines that keep it cool
			var x := -hx * 0.8 + m * hx * 0.4
			h._box(Vector3(x, y1 + 0.9, hz * (0.3 if m & 1 else -0.25)), Vector3(2.4, 0.9, 1.4), HouseKit._c("9da3a4"))
		for m in 6: # doors for the bags
			h._garage_door(-hx + 7.0 + m * (hx * 2.0 - 14.0) / 5.0, -hz, y, 1.6, 2.6, HouseKit._c("4a5558")) if m & 1 else h._door(-hx + 7.0 + m * (hx * 2.0 - 14.0) / 5.0, -hz, y, HouseKit._c("2c3436"), 0.9, 2.3, true)


## From the upper floor to the door of a plane, which is at the end with the greater x.
static func _jetway(h: HouseKit, hx: float, hz: float, y0: float, y1: float) -> void:
	var white := HouseKit._c("e8e4d8")
	var grey := HouseKit._c("9da3a4")
	var ground := h.isl.land_y(h._t.origin.x, h._t.origin.z)
	var y := (y0 + y1) * 0.5
	h._mat(HouseKit.RIBBED)
	h._slab(Vector3(-hx * 0.3, y, 0), Vector3(hx * 0.7, (y1 - y0) * 0.5, hz), white)
	h._slab(Vector3(hx * 0.52, y - 0.08, 0), Vector3(hx * 0.32, (y1 - y0) * 0.5 - 0.12, hz - 0.14), grey)
	if h.level == 2:
		return
	_plain(h)
	var head := Transform3D(Basis.IDENTITY, Vector3(hx * 0.86, y0 - 0.05, 0))
	h.k.column(h._t * head, 1.95, 1.95, y1 - y0 + 0.2, 12 if h.level == 0 else 7, white)
	h.k.column(h._t * Transform3D(Basis.IDENTITY, Vector3(-hx + 0.6, y0 - 0.1, 0)), 1.9, 1.9, y1 - y0 + 0.25, 12 if h.level == 0 else 7, white)
	h._box(Vector3(hx + 0.55, y - 0.1, 0), Vector3(0.75, (y1 - y0) * 0.44, 1.35), HouseKit._c("2a2d2f"))
	if h.level == 0:
		h._mat(HouseKit.GLASS)
		for s: float in [-1.0, 1.0]:
			h._box(Vector3(-hx * 0.3, y + 0.25, s * (hz + 0.01)), Vector3(hx * 0.58, 0.42, 0.02), HouseKit._c("54616a"))
		_plain(h)
	# It stands on wheels, so that it can follow the plane.
	for s: float in [-1.0, 1.0]:
		h._beam(Vector3(hx * 0.42, ground + 0.7, s * 1.3), Vector3(hx * 0.42, y0, s * 1.3), 0.16, HouseKit._c("e9b51c"))
		h._box(Vector3(hx * 0.42, ground + 0.42, s * 1.3), Vector3(0.45, 0.42, 0.22), HouseKit._c("1c2022"))
	h._beam(Vector3(hx * 0.42, ground + 0.8, -1.3), Vector3(hx * 0.42, ground + 0.8, 1.3), 0.14, HouseKit._c("e9b51c"))
	h._beam(Vector3(-hx + 0.6, ground, 0), Vector3(-hx + 0.6, y0, 0), 0.4, grey)


# ------------------------------------------------------------ the tower

static func _shaft(h: HouseKit, hx: float, y0: float, y1: float) -> void:
	h._solid(hx * 0.85, hx * 0.85, y0, y1)
	var col := HouseKit._c("e8e4d8")
	h._mat(HouseKit.CONCRETE)
	h._ring(-hx, -hx, hx, hx, y0, y0 + 4.6, y0 + 0.8, HouseKit._c("b9b6ab"))
	h._flat(hx, hx, y0 + 4.6, HouseKit._c("b9b6ab"))
	var r := hx * 0.82
	h._mat(HouseKit.PLASTER, HouseKit.NONE)
	h._ring(-r, -r, r, r, y0 + 4.6, y1, y0, col)
	if h.level == 2:
		return
	# A strip of windows up each side, where the stairs are.
	var glass := HouseKit._c("5f7880")
	glass.a = 0.5
	h._mat(HouseKit.PLASTER, HouseKit.CURTAIN)
	for s: float in [-1.0, 1.0]:
		var z := s * (r + 0.02)
		h._quad(Vector3(-0.8 * s, y0 + 5.2, z), Vector3(0.8 * s, y0 + 5.2, z), Vector3(0.8 * s, y1 - 1.0, z), Vector3(-0.8 * s, y1 - 1.0, z), glass, Vector2(0, 0), Vector2(1.6, 0), Vector2(1.6, y1 - y0 - 6.2), Vector2(0, y1 - y0 - 6.2))
	h._door(0, -hx, y0 + 0.85, HouseKit._c("2f5560"), 0.6, 2.2)


## The room at its top, with glass that leans outward so that nothing is mirrored in it.
static func _cab(h: HouseKit, hx: float, y0: float, y1: float) -> void:
	var white := HouseKit._c("f4f4ee")
	var sides := 8
	var at := func(y: float) -> Transform3D: return h._t * Transform3D(Basis(Vector3.UP, PI / 8.0), Vector3(0, y, 0))
	var r := hx * 1.02
	_plain(h)
	h.k.column(at.call(y0 - 1.6), hx * 0.62, r * 1.12, 1.6, sides, white.darkened(0.12), false)
	h.k.column(at.call(y0), r * 1.12, r * 1.12, 0.3, sides, white)
	h.k.column(at.call(y0 + 0.3), r * 0.88, r * 0.9, 1.5, sides, white, false)
	h._mat(HouseKit.GLASS)
	h.k.column(at.call(y0 + 1.8), r * 0.9, r * 1.08, 2.7, sides, HouseKit._c("2c3436"), false)
	_plain(h)
	for m in sides:
		if h.level < 2:
			var a := TAU * (m + 0.5) / sides
			var d := Vector3(cos(a), 0, sin(a))
			h._beam(d * r * 0.905 + Vector3(0, y0 + 1.8, 0), d * r * 1.09 + Vector3(0, y0 + 4.5, 0), 0.08, white)
			var n := Vector3(cos(TAU * (m + 1.5) / sides), 0, sin(TAU * (m + 1.5) / sides))
			for q: float in [0.75, 1.25]: # the rail of the walk round it
				h._beam(d * r * 1.1 + Vector3(0, y0 + q, 0), n * r * 1.1 + Vector3(0, y0 + q, 0), 0.035, HouseKit._c("9da3a4"))
			h._beam(d * r * 1.1 + Vector3(0, y0 + 0.3, 0), d * r * 1.1 + Vector3(0, y0 + 1.25, 0), 0.035, HouseKit._c("9da3a4"))
	h.k.column(at.call(y0 + 4.5), r * 1.16, r * 1.16, 0.5, sides, white)
	h.k.column(at.call(y0 + 4.42), r * 1.16, 0.0, -0.01, sides, white.darkened(0.3))
	h.k.column(at.call(y0 + 5.0), r * 0.42, r * 0.36, 1.5, sides, HouseKit._c("9da3a4"))
	for m in 3:
		var p := Vector3([-1.2, 0.9, 0.2][m], y0 + 6.4, [0.4, -0.7, 1.1][m])
		h.k.column(h._t * Transform3D(Basis.IDENTITY, p), 0.07, 0.03, y1 - y0 - 6.4 - m * 0.6, 4, HouseKit._c("9da3a4"))
	h._mat(HouseKit.GLOW)
	h._box(Vector3(-1.2, y1 + 0.12, 0.4), Vector3(0.16, 0.16, 0.16), HouseKit._c("ff5a36"))


# ------------------------------------------------------------ hangars

## The roof of a hangar and what closes its ends above the doors; with `shut` also the walls
## and the doors. An open one has walls of its own, see tools/world/airfields.gd.
static func _hangar(h: HouseKit, hx: float, hz: float, y0: float, y1: float, eave: float, shut: bool) -> void:
	var col := _sheet(h)
	var roof := HouseKit._c("b0b4b4") if h._pal % 3 != 1 else HouseKit._c("8b9090")
	var low := y0
	if shut:
		low = y0 + 0.6 + eave
		h._solid(hx * 0.96, hz * 0.96, y0, low)
		h._mat(HouseKit.RIBBED)
		h._ring(-hx, -hz, hx, hz, y0, low, y0, col)
	var rise := y1 - low
	var n: int = [12, 8, 5][h.level]
	var arc: Array[Vector2] = []
	for m in n + 1:
		var x := -hx + hx * 2.0 * m / n
		arc.append(Vector2(x, low + rise * (1.0 - pow(absf(x / hx), 2.2))))
	var over := 0.35
	h._mat(HouseKit.RIBBED)
	for m in n:
		var a := arc[m]
		var b := arc[m + 1]
		var u := hx * 2.0 * m / n
		var v := hx * 2.0 * (m + 1) / n
		h._quad(Vector3(a.x, a.y + 0.08, hz + over), Vector3(b.x, b.y + 0.08, hz + over), Vector3(b.x, b.y + 0.08, -hz - over), Vector3(a.x, a.y + 0.08, -hz - over), roof, Vector2(0, u), Vector2(0, v), Vector2(hz * 2.0, v), Vector2(hz * 2.0, u))
		for s: float in [-1.0, 1.0]:
			var z := s * hz
			var p := Vector3(a.x if s > 0.0 else b.x, low, z)
			var q := Vector3(b.x if s > 0.0 else a.x, low, z)
			var pt := Vector3(p.x, a.y if s > 0.0 else b.y, z)
			var qt := Vector3(q.x, b.y if s > 0.0 else a.y, z)
			h._quad(p, q, qt, pt, col, Vector2(p.x, 0), Vector2(q.x, 0), Vector2(q.x, qt.y - low), Vector2(p.x, pt.y - low))
			if not shut and h.level < 2: # from inside
				h._quad(q - Vector3(0, 0, s * 0.1), p - Vector3(0, 0, s * 0.1), pt - Vector3(0, 0, s * 0.1), qt - Vector3(0, 0, s * 0.1), col.darkened(0.25), Vector2(p.x, 0), Vector2(q.x, 0), Vector2(q.x, qt.y - low), Vector2(p.x, pt.y - low))
		if not shut and h.level < 2:
			h._quad(Vector3(b.x, b.y - 0.02, hz), Vector3(a.x, a.y - 0.02, hz), Vector3(a.x, a.y - 0.02, -hz), Vector3(b.x, b.y - 0.02, -hz), roof.darkened(0.35), Vector2(0, v), Vector2(0, u), Vector2(hz * 2.0, u), Vector2(hz * 2.0, v))
	if h.level == 2:
		return
	var dark := HouseKit._c("54616a")
	if shut: # doors that slide past each other
		var leaves := maxi(roundi(hx / 4.0), 2) * 2
		var wide := hx * 1.84 / leaves
		for m in leaves:
			var x := -hx * 0.92 + wide * (m + 0.5)
			h._mat(HouseKit.RIBBED)
			h._box(Vector3(x, (y0 + low) * 0.5 + 0.2, -hz - (0.18 if m & 1 else 0.36)), Vector3(wide * 0.5 + 0.1, (low - y0) * 0.5 - 0.5, 0.09), col.darkened(0.12 if m & 1 else 0.18))
			if h.level == 0:
				h._mat(HouseKit.GLASS)
				h._box(Vector3(x, low - 2.4, -hz - (0.29 if m & 1 else 0.47)), Vector3(wide * 0.36, 0.55, 0.01), HouseKit._c("2c3436"))
		_plain(h)
		h._box(Vector3(0, low - 0.25, -hz - 0.34), Vector3(hx * 0.98, 0.2, 0.34), dark)
		return
	# An open one: a floor, the doors pushed to the sides, and lamps under the roof.
	var floor_at := func(x: float, z: float) -> Vector3:
		var p: Vector3 = h._t * Vector3(x, 0, z)
		return Vector3(x, h.isl.land_y(p.x, p.z) + 0.035, z)
	h._mat(HouseKit.CONCRETE)
	h.k.tag.y = 0.0
	var before := -hz - (5.2 if hz > 8.5 else 2.5)
	for m in 2:
		for q in 3:
			var x0 := -hx + 0.3 + (hx - 0.3) * m
			var x1 := x0 + hx - 0.3
			var z0 := lerpf(before, hz - 0.3, q / 3.0)
			var z1 := lerpf(before, hz - 0.3, (q + 1) / 3.0)
			h._quad(floor_at.call(x0, z1), floor_at.call(x1, z1), floor_at.call(x1, z0), floor_at.call(x0, z0), HouseKit._c("9b9a94"), Vector2(x0, z1), Vector2(x1, z1), Vector2(x1, z0), Vector2(x0, z0))
	var foot: float = low - eave
	h._mat(HouseKit.RIBBED)
	for s: float in [-1.0, 1.0]:
		for m in 2:
			h._box(Vector3(s * (hx - 0.75 - m * 0.12), foot + eave * 0.5, -hz - 0.12 - m * 0.16), Vector3(0.72, eave * 0.5 - 0.05, 0.06), col.darkened(0.15 + 0.06 * m))
	_plain(h)
	h._slab(Vector3(0, low - 0.12, -hz - 0.2), Vector3(hx, 0.14, 0.24), dark)
	if h.level == 0:
		for m in 4: # the ribs that carry the roof
			var z := -hz + hz * 2.0 * (m + 0.5) / 4.0
			for q in range(0, n, 2):
				h._beam(Vector3(arc[q].x, arc[q].y - 0.2, z), Vector3(arc[q + 2].x, arc[q + 2].y - 0.2, z), 0.08, dark)
		h._box(Vector3(hx * 0.55, foot + 0.45, hz - 0.8), Vector3(hx * 0.3, 0.45, 0.4), HouseKit._c("8a3a2c")) # a workbench
		h._box(Vector3(hx * 0.55, foot + 0.93, hz - 0.8), Vector3(hx * 0.31, 0.03, 0.44), HouseKit._c("8d7358"))
		h._box(Vector3(-hx + 0.8, foot + 0.55, hz - 1.4), Vector3(0.35, 0.55, 0.6), HouseKit._c("b33a2c"))
	h._mat(HouseKit.GLOW)
	for s: float in [-0.45, 0.45]:
		h._slab(Vector3(s * hx, low + rise * 0.4, 0), Vector3(0.12, 0.05, hz * 0.5), HouseKit._c("ffe2a0"))


# ------------------------------------------------------------ and the rest

## Where the fire engines stand, always with a way out to the runway.
static func _station(h: HouseKit, hx: float, hz: float, y0: float, y1: float) -> void:
	var y := y0 + 0.65
	h._solid(hx * 0.95, hz * 0.95, y0, y1 - 0.1)
	var col := HouseKit._c("e8e4d8")
	h._mat(HouseKit.BRICK)
	h._ring(-hx, -hz, hx, hz, y0, y + 1.0, y, HouseKit._c("8f4f3c"))
	h._mat(HouseKit.PLASTER, HouseKit.HIGH_UP)
	h._ring(-hx, -hz, hx, hz, y + 1.0, y1, y + 2.6, col, 4.0)
	h._parapet(hx, hz, y1, 0.7, HouseKit._c("b33a2c"), HouseKit._c("8b9090"))
	if h.level == 2:
		return
	for m in 4:
		h._garage_door(-hx + 4.6 + m * 6.0, -hz, y, 2.2, 4.4, HouseKit._c("c43a2e"))
	h._door(hx - 2.0, -hz, y, HouseKit._c("2c3436"), 0.55, 2.2, true)
	_plain(h)
	h._quad(Vector3(-hx, y + 0.02, -hz), Vector3(hx, y + 0.02, -hz), Vector3(hx, y + 0.02, -hz - 11.2), Vector3(-hx, y + 0.02, -hz - 11.2), HouseKit._c("9b9a94"))


static func _hut(h: HouseKit, hx: float, hz: float, y0: float, y1: float) -> void:
	var front := h._t * Vector3(0, 0, -hz - 0.4)
	var y := maxf(h.isl.land_y(front.x, front.z) + 0.12, y0 + 0.3)
	var col := HouseKit._of(HouseKit.WOOD, h._pal * 3 + 1)
	h._mat(HouseKit.CONCRETE)
	h._ring(-hx, -hz, hx, hz, y0, y, y, HouseKit._c("9a9890"))
	h._mat(HouseKit.BOARDS, HouseKit.WIDE if hx > 8.0 else HouseKit.SASH)
	h._ring(-hx, -hz, hx, hz, y, y1, y + 0.1, col, 3.6 if hx > 8.0 else 3.1)
	h._roof(Vector3(0, y1, 0), hx, hz, hz * 0.42, 0.5, HouseKit._of(HouseKit.DARK_ROOF, h._chance), HouseKit.RIBBED, col, HouseKit.BOARDS)
	if h.level == 2:
		return
	h._door(hx * 0.1, -hz, y, HouseKit._of(HouseKit.DOORS, h._chance), 0.5, 2.1, true)
	_plain(h)
	var white := HouseKit._c("f4f1e8")
	h._slab(Vector3(0, y1 - 0.12, -hz - 1.2), Vector3(hx * 0.8, 0.07, 1.25), white)
	for s: float in [-1.0, 1.0]:
		h._post(Vector3(s * hx * 0.76, y - 0.5, -hz - 2.25), 0.06, y1 - y + 0.4, white)
	h._mat(HouseKit.PLANKS)
	h._box(Vector3(0, y - 0.32, -hz - 1.2), Vector3(hx * 0.8, 0.3, 1.25), HouseKit._c("9c8567"))
	if h.level == 0:
		_plain(h)
		h._slab(Vector3(-hx * 0.42, y + 0.45, -hz - 0.6), Vector3(0.8, 0.04, 0.25), HouseKit._c("7b4d3d"))
		for s: float in [-0.7, 0.7]:
			h._box(Vector3(-hx * 0.42 + s, y + 0.2, -hz - 0.6), Vector3(0.05, 0.22, 0.22), HouseKit._c("2a2d2f"))


## It shows where the wind comes from: over this island nearly always from the sea in the west.
static func _sock(h: HouseKit, y0: float, y1: float) -> void:
	_plain(h)
	h._post(Vector3(0, y0, 0), 0.07, y1 - y0, HouseKit._c("f4f4ee"), 6 if h.level == 0 else 4)
	var wind := h._t.basis.inverse() * Vector3(0.93, -0.24, 0.28).normalized()
	var side := wind.cross(Vector3.UP).normalized()
	var up := side.cross(wind)
	var sides := 8 if h.level == 0 else 5
	var from := Vector3(0, y1 - 0.35, 0)
	for m in 5:
		var a := from + wind * (0.1 + m * 0.62)
		var b := from + wind * (0.1 + (m + 1) * 0.62)
		var ra := 0.42 - m * 0.05
		var rb := 0.42 - (m + 1) * 0.05
		var col := HouseKit._c("c9622f") if m & 1 == 0 else HouseKit._c("f4f4ee")
		for q in sides:
			var s0 := side * cos(TAU * q / sides) + up * sin(TAU * q / sides)
			var s1 := side * cos(TAU * (q + 1) / sides) + up * sin(TAU * (q + 1) / sides)
			h._quad(a + s0 * ra, a + s1 * ra, b + s1 * rb, b + s0 * rb, col)
			h._quad(a + s1 * ra, a + s0 * ra, b + s0 * rb, b + s1 * rb, col.darkened(0.3))


## Lamps high above the aprons.
static func _mast(h: HouseKit, y0: float, y1: float) -> void:
	_plain(h)
	var grey := HouseKit._c("9da3a4")
	h._post(Vector3(0, y0, 0), 0.2, y1 - y0, grey, 8 if h.level == 0 else 4)
	h._box(Vector3(0, y1, 0), Vector3(1.8, 0.1, 0.12), grey)
	for m in 4:
		var x := -1.5 + m
		_plain(h)
		h._box(Vector3(x, y1 + 0.35, -0.12), Vector3(0.36, 0.26, 0.16), HouseKit._c("54616a"))
		h._mat(HouseKit.GLOW)
		h._quad(Vector3(x + 0.32, y1 + 0.1, -0.24), Vector3(x - 0.32, y1 + 0.1, -0.24), Vector3(x - 0.32, y1 + 0.58, -0.3), Vector3(x + 0.32, y1 + 0.58, -0.3), HouseKit._c("ffe2a0"))


static func _fence(h: HouseKit, hx: float, y0: float, y1: float) -> void:
	_plain(h)
	var grey := HouseKit._c("9da3a4")
	var y := y0 + 0.3
	h._box(Vector3(0, y1 - 0.35, 0), Vector3(hx, 0.025, 0.025), grey)
	var many := maxi(roundi(hx / 1.5), 1)
	for m in many + 1:
		var x := -hx + hx * 2.0 * m / many
		h._box(Vector3(x, (y + y1 - 0.3) * 0.5, 0), Vector3(0.035, (y1 - 0.3 - y) * 0.5, 0.035), grey, false)
		if h.level == 0:
			h._beam(Vector3(x, y1 - 0.32, 0), Vector3(x, y1, -0.28), 0.02, grey)
	if h.level > 0:
		return
	for m in 5: # wire
		h._box(Vector3(0, y + 0.12 + m * 0.34, 0), Vector3(hx, 0.008, 0.008), grey.darkened(0.15), false)
	for m in 3:
		h._box(Vector3(0, y1 - 0.24 + m * 0.11, -0.08 - m * 0.09), Vector3(hx, 0.008, 0.008), grey.darkened(0.3), false)
	# Crosswise, so that one sees it is a mesh.
	for m in many * 2:
		var x := -hx + hx * (m + 0.5) / many
		var w := hx * 0.5 / many
		h._beam(Vector3(x - w, y, 0), Vector3(x + w, y1 - 0.35, 0), 0.007, grey)
		h._beam(Vector3(x + w, y, 0), Vector3(x - w, y1 - 0.35, 0), 0.007, grey)


# ------------------------------------------------------------ at the military base

## The box is the floor the guard stands on; the rest is drawn to it, from the ground to the roof.
static func _watchtower(h: HouseKit, r: float, y0: float, y1: float) -> void:
	var foot := h.isl.land_y(h._t.origin.x, h._t.origin.z)
	var wood := HouseKit._c("6b5b45")
	var green := HouseKit._c(OLIVE)
	_plain(h)
	for a: float in [-1.0, 1.0]:
		for b: float in [-1.0, 1.0]:
			h._beam(Vector3(a * (r + 0.25), foot - 0.5, b * (r + 0.25)), Vector3(a * (r - 0.1), y0, b * (r - 0.1)), 0.11, wood)
			if h.level < 2:
				h._beam(Vector3(a * (r - 0.1), y1, b * (r - 0.1)), Vector3(a * (r - 0.1), y1 + 2.35, b * (r - 0.1)), 0.06, wood)
	h._slab(Vector3(0, (y0 + y1) * 0.5, 0), Vector3(r, (y1 - y0) * 0.5, r), wood)
	h._mat(HouseKit.BOARDS)
	for s: float in [-1.0, 1.0]: # boards to the chest, and at the back an opening for the ladder
		h._box(Vector3(s * (r - 0.05), y1 + 0.5, 0), Vector3(0.05, 0.5, r), green)
		if s < 0.0:
			h._box(Vector3(0, y1 + 0.5, s * (r - 0.05)), Vector3(r, 0.5, 0.05), green)
		else:
			for q: float in [-1.0, 1.0]:
				h._box(Vector3(q * (r * 0.5 + 0.2), y1 + 0.5, s * (r - 0.05)), Vector3(r * 0.5 - 0.2, 0.5, 0.05), green)
	h._roof(Vector3(0, y1 + 2.35, 0), r, r, 0.55, 0.45, HouseKit._c("4a4f43"), HouseKit.RIBBED, green, HouseKit.BOARDS, true)
	if h.level == 2:
		return
	_plain(h)
	for m in 2: # crosswise between its legs
		var a := lerpf(foot, y0, m * 0.5 + 0.03)
		var b := lerpf(foot, y0, m * 0.5 + 0.47)
		for s: float in [-1.0, 1.0]:
			for way: float in [-1.0, 1.0]:
				h._beam(Vector3(-way * r, a, s * r), Vector3(way * r, b, s * r), 0.045, wood)
				h._beam(Vector3(s * r, a, -way * r), Vector3(s * r, b, way * r), 0.045, wood)
	for s: float in [-0.28, 0.28]:
		h._beam(Vector3(s, foot, r + 0.55), Vector3(s, y1 + 0.9, r + 0.02), 0.035, wood)
	if h.level > 0:
		return
	for m in int((y1 - foot) / 0.34):
		var t := (m + 0.7) * 0.34 / (y1 + 0.9 - foot)
		h._beam(Vector3(-0.28, lerpf(foot, y1 + 0.9, t), r + lerpf(0.55, 0.02, t)), Vector3(0.28, lerpf(foot, y1 + 0.9, t), r + lerpf(0.55, 0.02, t)), 0.02, wood)
	# A searchlight on the rail.
	h._box(Vector3(r * 0.55, y1 + 1.12, -r + 0.1), Vector3(0.05, 0.12, 0.05), HouseKit._c("3a3f42"))
	h._box(Vector3(r * 0.55, y1 + 1.36, -r + 0.02), Vector3(0.17, 0.17, 0.14), HouseKit._c("3a3f42"))
	h._mat(HouseKit.GLOW)
	h._box(Vector3(r * 0.55, y1 + 1.36, -r - 0.13), Vector3(0.13, 0.13, 0.01), HouseKit._c("ffe9b8"))


## A fence of wire, with coils of a worse kind on top.
static func _wire(h: HouseKit, hx: float, y0: float, y1: float) -> void:
	_plain(h)
	var grey := HouseKit._c("8f9596")
	var y := y0 + 0.3
	var top := y1 - 0.75
	var many := maxi(roundi(hx / 1.5), 1)
	h._box(Vector3(0, top, 0), Vector3(hx, 0.025, 0.025), grey)
	for m in many + 1:
		var x := -hx + hx * 2.0 * m / many
		h._box(Vector3(x, (y0 + top) * 0.5, 0), Vector3(0.04, (top - y0) * 0.5, 0.04), grey, false)
		for s: float in [-1.0, 1.0]:
			if h.level == 0:
				h._beam(Vector3(x, top - 0.02, 0), Vector3(x, y1 - 0.1, s * 0.34), 0.02, grey)
	if h.level > 0: # the coil is what one sees of it from further off
		h._box(Vector3(0, y1 - 0.38, 0), Vector3(hx, 0.012, 0.3), grey.darkened(0.1))
		return
	for m in 7:
		h._box(Vector3(0, y + 0.1 + m * (top - y - 0.1) / 7.0, 0), Vector3(hx, 0.007, 0.007), grey.darkened(0.15), false)
	for m in many * 2:
		var x := -hx + hx * (m + 0.5) / many
		var w := hx * 0.5 / many
		h._beam(Vector3(x - w, y, 0), Vector3(x + w, top, 0), 0.006, grey)
		h._beam(Vector3(x + w, y, 0), Vector3(x - w, top, 0), 0.006, grey)
	var turns := roundi(hx * 2.0 / 0.42)
	var at := func(a: float) -> Vector3: return Vector3(-hx + a / turns * hx * 2.0, y1 - 0.38 + sin(a * TAU) * 0.33, cos(a * TAU) * 0.33)
	for m in turns * 6:
		h._beam(at.call(m / 6.0), at.call((m + 1) / 6.0), 0.008, grey.lightened(0.15))


## Where the guards at the gate sit, between the two lanes. The bars are always up: who
## comes in by mistake is to get out again.
static func _gatehouse(h: HouseKit, hx: float, hz: float, y0: float, y1: float) -> void:
	var y := h.isl.land_y(h._t.origin.x, h._t.origin.z)
	h._mat(HouseKit.CONCRETE)
	h._box(Vector3(0, (y0 + y + 0.18) * 0.5, 0), Vector3(hx + 0.75, (y + 0.18 - y0) * 0.5, hz + 1.1), HouseKit._c("b9b6ab"))
	h._mat(HouseKit.PLASTER)
	var wall := HouseKit._c("c9bb9a")
	h._ring(-hx, -hz, hx, hz, y + 0.18, y + 1.15, y, wall)
	h._mat(HouseKit.GLASS)
	h._ring(-hx + 0.03, -hz + 0.03, hx - 0.03, hz - 0.03, y + 1.15, y1 - 0.35, y, HouseKit._c("2c3436"))
	_plain(h)
	for a: float in [-1.0, 1.0]:
		for b: float in [-1.0, 1.0]:
			h._box(Vector3(a * (hx - 0.05), (y + y1) * 0.5 + 0.3, b * (hz - 0.05)), Vector3(0.07, (y1 - y) * 0.5 - 0.5, 0.07), wall, false)
	h._slab(Vector3(0, y1 - 0.18, 0), Vector3(hx + 0.55, 0.18, hz + 0.55), HouseKit._c(OLIVE))
	if h.level == 2:
		return
	for s: float in [-1.0, 1.0]:
		var from := Vector3(s * (hx + 0.42), y + 1.05, -hz - 0.5)
		h._box(from - Vector3(0, 0.45, 0), Vector3(0.16, 0.45, 0.16), HouseKit._c("e9b51c"))
		var way := Vector3(s * 0.2, 1.0, 0).normalized()
		for m in 8:
			h._beam(from + way * (m * 0.8), from + way * ((m + 1) * 0.8), 0.055, HouseKit._c("c43a2e") if m & 1 else HouseKit._c("f4f4ee"))
	if h.level == 0:
		h._mat(HouseKit.GLOW)
		h._slab(Vector3(0, y1 - 0.4, 0), Vector3(0.5, 0.03, 0.12), HouseKit._c("ffe2a0"))
		h._mat(HouseKit.PLASTER)
		_words(h, "STOP", Vector3(0, y + 0.45, -hz - 0.03), 0.42, HouseKit._c("c43a2e"))


## Where they sleep and eat: long and low, all alike.
static func _barracks(h: HouseKit, hx: float, hz: float, y0: float, y1: float) -> void:
	var y := y0 + 0.75
	var col := HouseKit._c(["c9bb9a", "bdb08f", "c4b595"][h._pal % 3])
	h._solid(hx * 0.96, hz * 0.96, y0, y1 - 0.1)
	h._mat(HouseKit.CONCRETE)
	h._ring(-hx, -hz, hx, hz, y0, y, y, HouseKit._c("9a9890"))
	h._mat(HouseKit.PLASTER, HouseKit.SASH)
	h._ring(-hx, -hz, hx, hz, y, y1, y + 0.05, col, 3.1)
	h._roof(Vector3(0, y1, 0), hx, hz, hz * 0.36, 0.6, HouseKit._c("5b6152"), HouseKit.RIBBED, col, HouseKit.PLASTER)
	if h.level == 2:
		return
	for x: float in [-hx * 0.62, hx * 0.62]:
		h._door(x, -hz, y, HouseKit._c(OLIVE), 0.55, 2.15, true)
		_plain(h)
		h._slab(Vector3(x, y + 2.5, -hz - 0.7), Vector3(1.1, 0.05, 0.7), HouseKit._c("5b6152"))
		h._mat(HouseKit.CONCRETE)
		h._box(Vector3(x, y - 0.35, -hz - 0.75), Vector3(1.0, 0.34, 0.75), HouseKit._c("9a9890"))
	if h.level == 0: # what number it has, and what cools it
		_plain(h)
		for m in 3:
			h._box(Vector3(-hx * 0.3 + m * hx * 0.3, y + 1.0, hz + 0.25), Vector3(0.42, 0.34, 0.25), HouseKit._c("9da3a4"))


## Two floors with a flat roof, and somebody important upstairs.
static func _headquarters(h: HouseKit, hx: float, hz: float, y0: float, y1: float, floors: int) -> void:
	var y := y0 + 0.75
	var col := HouseKit._c("cdbf9d")
	h._solid(hx * 0.96, hz * 0.96, y0, y1 - 0.1)
	h._storeys(hx, hz, y0, y1, y, (y1 - y - 0.3) / floors, HouseKit.PLASTER, HouseKit.PUNCHED, col)
	h._parapet(hx, hz, y1, 0.8, HouseKit._c("b5a785"), HouseKit._c("8b9090"))
	if h.level == 2:
		return
	h._door(0, -hz, y, HouseKit._c(OLIVE), 0.85, 2.3, true)
	_plain(h)
	h._slab(Vector3(0, y + 3.0, -hz - 1.5), Vector3(3.2, 0.14, 1.5), HouseKit._c(OLIVE))
	for s: float in [-2.9, 2.9]:
		h._post(Vector3(s, y - 0.6, -hz - 2.7), 0.1, 3.5, HouseKit._c("e8e4d8"), 6)
	h._mat(HouseKit.CONCRETE)
	h._box(Vector3(0, y - 0.35, -hz - 1.6), Vector3(3.4, 0.34, 1.6), HouseKit._c("9a9890"))
	if h.level == 0:
		_words(h, "HEADQUARTERS", Vector3(0, y + 3.2, -hz - 2.98), 0.5, HouseKit._c("e8e4d8"))
		_plain(h)
		for m in 3:
			h._box(Vector3(-hx * 0.55 + m * hx * 0.5, y1 + 0.6, hz * 0.3), Vector3(1.5, 0.6, 1.0), HouseKit._c("9da3a4"))
		for m in 3:
			h._post(Vector3(hx * 0.6 + m * 0.9, y1, -hz * 0.4 + m * 0.7), 0.04, 5.5 - m, HouseKit._c("9da3a4"))


## Sacks of sand in rows, each row half a sack further on than the one below it.
static func _sandbags(h: HouseKit, hx: float, hz: float, y0: float, y1: float) -> void:
	h._mat(HouseKit.PLASTER)
	var foot := h.isl.land_y(h._t.origin.x, h._t.origin.z)
	var rows := maxi(roundi((y1 - foot) / 0.25), 1)
	var sand: Array[Color] = [HouseKit._c("a8976f"), HouseKit._c("9c8b64"), HouseKit._c("b09f78")]
	if h.level > 0:
		h._box(Vector3(0, (y0 + y1) * 0.5, 0), Vector3(hx, (y1 - y0) * 0.5, hz), sand[1])
		return
	h._box(Vector3(0, (y0 + y1) * 0.5 - 0.06, 0), Vector3(hx - 0.08, (y1 - y0) * 0.5 - 0.04, hz - 0.1), sand[1].darkened(0.35))
	var each := 0.62
	for r in rows:
		var y := lerpf(foot, y1, (r + 0.5) / rows)
		var many := roundi(hx * 2.0 / each)
		for m in many + (r & 1):
			var x := -hx + (m + 0.5 - (r & 1) * 0.5) * hx * 2.0 / many
			var wide := hx / many * 0.97
			if r & 1 and (m == 0 or m == many):
				wide *= 0.5
				x += wide * (1.0 if m == 0 else -1.0)
			var col := sand[(m * 7 + r * 3 + h._chance) % 3]
			var half := (y1 - foot) / rows * 0.5
			var d := hz * (0.97 - 0.06 * ((m + r) % 2))
			# A cushion: narrower above and below than in the middle.
			for s: float in [-1.0, 1.0]:
				h._quad(Vector3(x - s * wide, y, s * d), Vector3(x + s * wide, y, s * d), Vector3(x + s * wide * 0.9, y + half, s * d * 0.72), Vector3(x - s * wide * 0.9, y + half, s * d * 0.72), col)
				h._quad(Vector3(x - s * wide * 0.9, y - half, s * d * 0.72), Vector3(x + s * wide * 0.9, y - half, s * d * 0.72), Vector3(x + s * wide, y, s * d), Vector3(x - s * wide, y, s * d), col.darkened(0.12))
				h._quad(Vector3(x + s * wide, y - half, s * d * 0.72), Vector3(x + s * wide, y - half, -s * d * 0.72), Vector3(x + s * wide, y + half, -s * d * 0.72), Vector3(x + s * wide, y + half, s * d * 0.72), col.darkened(0.06))
			if r == rows - 1:
				h._quad(Vector3(x - wide * 0.9, y + half, d * 0.72), Vector3(x + wide * 0.9, y + half, d * 0.72), Vector3(x + wide * 0.9, y + half, -d * 0.72), Vector3(x - wide * 0.9, y + half, -d * 0.72), col.lightened(0.06))


static func _notice(h: HouseKit, y0: float, y1: float) -> void:
	_plain(h)
	var foot := h.isl.land_y(h._t.origin.x, h._t.origin.z)
	for s: float in [-0.75, 0.75]:
		h._post(Vector3(s, y0, 0.05), 0.04, y1 - y0, HouseKit._c("9da3a4"))
	var mid := (foot + 1.0 + y1) * 0.5
	h._slab(Vector3(0, mid, 0), Vector3(0.95, (y1 - foot - 1.0) * 0.5, 0.02), HouseKit._c("f4f4ee"))
	h._box(Vector3(0, y1 - 0.22, -0.025), Vector3(0.95, 0.22, 0.005), HouseKit._c("c43a2e"))
	if h.level > 0:
		return
	_words(h, "WARNING", Vector3(0, y1 - 0.36, -0.045), 0.28, HouseKit._c("ffffff"))
	_words(h, "MILITARY AREA", Vector3(0, y1 - 0.74, -0.035), 0.16, HouseKit._c("1c2022"))
	_words(h, "KEEP OUT", Vector3(0, y1 - 1.06, -0.035), 0.2, HouseKit._c("c43a2e"))


## What it is called, in front of the gate.
static func _name_board(h: HouseKit, hx: float, y0: float, y1: float) -> void:
	var foot := h.isl.land_y(h._t.origin.x, h._t.origin.z)
	h._mat(HouseKit.STONE)
	h._box(Vector3(0, (y0 + foot + 0.7) * 0.5, 0), Vector3(hx, (foot + 0.7 - y0) * 0.5, 0.3), HouseKit._c("a39c8e"))
	_plain(h)
	h._slab(Vector3(0, (foot + 0.7 + y1) * 0.5, 0), Vector3(hx - 0.15, (y1 - foot - 0.7) * 0.5, 0.12), HouseKit._c(OLIVE))
	if h.level > 0:
		return
	var pale := HouseKit._c("e9e2c4")
	_words(h, "FORT TAMARACK", Vector3(0, y1 - 0.72, -0.14), 0.44, pale)
	_words(h, "RESTRICTED AREA", Vector3(0, y1 - 1.2, -0.14), 0.24, pale)


## A flag, blue with a white star, in the wind from the sea.
static func _flag(h: HouseKit, y0: float, y1: float) -> void:
	_plain(h)
	h._post(Vector3(0, y0, 0), 0.07, y1 - y0, HouseKit._c("e8e4d8"), 6 if h.level == 0 else 4)
	var wind := h._t.basis.inverse() * Vector3(0.95, 0.0, 0.3).normalized()
	var side := wind.cross(Vector3.UP)
	var blue := HouseKit._c("27406b")
	var at := func(u: float, v: float) -> Vector3: return Vector3(0, y1 - 0.15 - v * 1.7 - u * u * 0.25, 0) + wind * (0.08 + u * 3.0) + side * sin(u * 7.0) * 0.16 * u
	var parts := 8 if h.level == 0 else 3
	for m in parts:
		var a := float(m) / parts
		var b := (m + 1.0) / parts
		h._quad(at.call(a, 1.0), at.call(b, 1.0), at.call(b, 0.0), at.call(a, 0.0), blue)
		h._quad(at.call(b, 1.0), at.call(a, 1.0), at.call(a, 0.0), at.call(b, 0.0), blue)
	if h.level > 0:
		return
	var white := HouseKit._c("f4f4ee")
	for s: float in [-1.0, 1.0]:
		for m in 5: # five points, each a kite from the middle of it
			var point := func(k: float, r: float) -> Vector3: return at.call(0.5 + sin(k * TAU / 10.0) * r / 3.0, 0.5 - cos(k * TAU / 10.0) * r / 1.7) + side * s * 0.02
			var left: Vector3 = point.call(m * 2.0 - 1.0, 0.2)
			var right: Vector3 = point.call(m * 2.0 + 1.0, 0.2)
			h._quad(point.call(0.0, 0.0), right if s > 0.0 else left, point.call(m * 2.0, 0.52), left if s > 0.0 else right, white)
