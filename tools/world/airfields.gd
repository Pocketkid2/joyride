extends RefCounted
## Where planes come down: the airport on the west coast, half of it on ground that was won
## from the sea, and strips of bare earth in the wild north. The land is made level for them
## before any road is laid, so that all roads keep clear of them or lead there.
##
## All of it lies on the grid of 16 m, north to south or east to west, so that every
## runway has straight edges.

const I := preload("res://shared/world/island.gd")

# ------------------------------------------------------------ the airport

const LEVEL := 3.40625 ## how high it lies, a little above the wall round it
const GROUND := Rect2(-4720, 336, 528, 1936) ## all that is level
const RUNWAY := Rect2(-4640, 400, 48, 1808)
const TAXIWAYS: Array[Rect2] = [
	Rect2(-4544, 400, 16, 1808), # along the runway
	Rect2(-4592, 400, 48, 32), Rect2(-4592, 784, 48, 16), Rect2(-4592, 1168, 48, 16), Rect2(-4592, 1552, 48, 16), Rect2(-4592, 2176, 48, 32),
	Rect2(-4400, 912, 64, 16), Rect2(-4400, 1424, 64, 16), # from the road to the aprons
	Rect2(-4304, 1040, 64, 96), Rect2(-4304, 1200, 64, 96), # parking lots
]
const APRONS: Array[Rect2] = [Rect2(-4528, 464, 128, 464), Rect2(-4528, 976, 128, 464), Rect2(-4528, 1488, 128, 288)]
const PLAZAS: Array[Rect2] = [Rect2(-4352, 1008, 16, 320), Rect2(-4304, 1136, 64, 64)]
const ROAD_X := -4326.0 ## the avenue in front of the terminal
## It leads from the country roads in the north over the freeway, past the terminal and into the
## avenue through the city.
const ROAD: Array[Vector2] = [
	Vector2(-3768, 757), Vector2(-3800, 747), Vector2(-3872, 724), Vector2(-3950, 700), Vector2(-4010, 682), Vector2(-4080, 668), Vector2(-4160, 662), Vector2(-4236, 672), Vector2(-4292, 712), Vector2(-4320, 772), Vector2(-4326, 850),
	Vector2(-4326, 960), Vector2(-4326, 1080), Vector2(-4326, 1200), Vector2(-4326, 1320), Vector2(-4326, 1440), Vector2(-4326, 1560), Vector2(-4322, 1626), Vector2(-4298, 1684), Vector2(-4244, 1713)]
const NAME := "Westerly Airport"

# ------------------------------------------------------------ the strips

## Name, middle, whether it runs north to south, half its length, on which side of it the
## planes stand (1 is south or east), and how far along it.
const STRIPS: Array[Array] = [
	["Cormorant Strip", Vector2(-816, -4176), false, 320, 1, 48],
	["Gull Flats", Vector2(3984, -2256), true, 320, 1, -208],
	["Dusty Acres", Vector2(-960, -3312), false, 320, 1, -240],
	["High Mesa", Vector2(576, -1136), false, 224, 1, 64],
]
const HALF := 16.0 ## as wide as two squares
const DEEP := 48.0 ## how far back the place reaches where the planes stand
const SLOPES := 0.02 ## a strip may run up or down that much


class Strip:
	var name := ""
	var mid := Vector2.ZERO
	var along := Vector2.RIGHT
	var side := Vector2.DOWN
	var half := 320.0
	var gate := 0.0
	var y := 0.0
	var slope := 0.0

	func place(u: float, v: float) -> Vector2:
		return mid + along * u + side * v

	func level(p: Vector2) -> float:
		return y + slope * clampf((p - mid).dot(along), -half - 60.0, half + 60.0)

	## How far a place is outside of all that has to be level.
	func off(p: Vector2) -> float:
		var u := (p - mid).dot(along)
		var v := (p - mid).dot(side)
		var strip := Vector2(maxf(absf(u) - half - 50.0, 0.0), maxf(absf(v) - 34.0, 0.0)).length()
		return minf(strip, Vector2(maxf(absf(u - gate) - 68.0, 0.0), maxf(absf(v - 46.0) - 54.0, 0.0)).length())


var strips: Array[Strip] = []
var b: RefCounted ## tools/world/build.gd
var isl: I


func _init() -> void:
	for d in STRIPS:
		var s := Strip.new()
		s.name = d[0]
		s.mid = d[1]
		s.along = Vector2.DOWN if d[2] else Vector2.RIGHT
		s.side = (Vector2.RIGHT if d[2] else Vector2.DOWN) * float(d[4])
		s.half = d[3]
		s.gate = d[5]
		strips.append(s)


# ------------------------------------------------------------ the land

## How far a place is inside the airport, less than 0 beyond it.
static func inside(x: float, z: float) -> float:
	return minf(minf(x - GROUND.position.x, GROUND.end.x - x), minf(z - GROUND.position.y, GROUND.end.y - z))


## Makes level what has to be. `land` is tools/world/land.gd.
func shape(land: RefCounted) -> void:
	for s in strips:
		var sum := 0.0
		var run := 0.0
		var rise := 0.0
		var n := 0
		for u in range(-int(s.half), int(s.half) + 1, 16):
			for v in range(-24, 25, 24):
				var p := s.place(u, v)
				var y: float = land.height(p.x, p.y)
				sum += y
				n += 1
				rise += u * y
				run += u * u
		s.y = sum / n
		s.slope = clampf(rise / run, -SLOPES, SLOPES)
		print("  %s lies %.0f m up and rises by %.1f %%" % [s.name, s.y, s.slope * 100.0])
	for j in land.N:
		for i in land.N:
			var k: int = j * land.N + i
			if land.coast[k] < 0.0:
				continue
			var p := Vector2(i * 16.0 - 5120.0, j * 16.0 - 5120.0)
			var out := -inside(p.x, p.y)
			if out < 90.0:
				land.h[k] = lerpf(land.h[k], LEVEL, 1.0 - smoothstep(0.0, 90.0, out))
			for s in strips:
				out = s.off(p) if p.distance_to(s.mid) < s.half + 260.0 else 1e9
				if out < 100.0:
					land.h[k] = lerpf(land.h[k], s.level(p), 1.0 - smoothstep(0.0, 100.0, out))


## Whether a road that looks for its own way may not go there.
func blocks(p: Vector2) -> bool:
	if inside(p.x, p.y) > -30.0:
		return true
	for s in strips:
		var d := p - s.mid
		if absf(d.dot(s.along)) < s.half + 110.0 and absf(d.dot(s.side)) < 44.0:
			return true
	return false


## Whether it belongs to an airfield, so that nothing else is built or planted there.
func takes(p: Vector2, more := 0.0) -> bool:
	if inside(p.x, p.y) > -more:
		return true
	for s in strips:
		if p.distance_squared_to(s.mid) < (s.half + 200.0) * (s.half + 200.0) and s.off(p) < more:
			return true
	return false


## Whether planes come down over it: beyond both ends of a runway nothing big is built.
func below_planes(p: Vector2, more: float) -> bool:
	if _on_the_way(p, RUNWAY.get_center(), Vector2.DOWN, RUNWAY.size.y * 0.5, more):
		return true
	for s in strips:
		if _on_the_way(p, s.mid, s.along, s.half, more):
			return true
	return false


func _on_the_way(p: Vector2, mid: Vector2, along: Vector2, half: float, more: float) -> bool:
	var u := absf((p - mid).dot(along)) - half
	return u > -more and u < 420.0 + more and absf((p - mid).cross(along)) < 30.0 + u * 0.08 + more


## The ground that planes roll on. No road that comes by may cut into it.
func keeps(p: Vector2) -> bool:
	for s in strips:
		var u := (p - s.mid).dot(s.along)
		var v := (p - s.mid).dot(s.side)
		if absf(u) < s.half + 60.0 and absf(v) < 36.0 or absf(u - s.gate) < 60.0 and v > 0.0 and v < HALF + DEEP + 2.0:
			return true
	return false


## Where the way to a strip begins: at the edge of the place where the planes stand.
func gate_of(s: Strip) -> Vector2:
	return s.place(s.gate + 4.0, HALF + DEEP - 4.0)


# ------------------------------------------------------------ what is built there

## Styles of what stands on an airfield, see client/field_kit.gd.
enum { TERMINAL, JETWAY, CONTROL, HANGAR, SKIN, STATION, HUT, SOCK, MAST, FENCE }

func build(p_build: RefCounted) -> void:
	b = p_build
	isl = b.isl
	_airport()
	for s in strips:
		_strip(s)
	print("  %d places for planes, %d lines and %d lights on %d airfields" % [isl.stands.size(), isl.paint.size() / 6, isl.lights.size() / 3, isl.runways.size()])


func _cover(r: Rect2, use: int) -> void:
	for j in range(roundi((r.position.y + 5120.0) / 16.0), roundi((r.end.y + 5120.0) / 16.0)):
		for i in range(roundi((r.position.x + 5120.0) / 16.0), roundi((r.end.x + 5120.0) / 16.0)):
			isl.use[j * I.M + i] = use


## The highest precision there is: every corner of its squares at one height.
func _flatten(r: Rect2, y: float) -> void:
	for j in range(roundi((r.position.y + 5120.0) / 16.0), roundi((r.end.y + 5120.0) / 16.0) + 1):
		for i in range(roundi((r.position.x + 5120.0) / 16.0), roundi((r.end.x + 5120.0) / 16.0) + 1):
			isl.h[j * I.N + i] = y


func _line(col: int, from: Vector2, to: Vector2, wide: float) -> void:
	var many := maxi(ceili(from.distance_to(to) / 48.0), 1)
	for k in many:
		var p := from.lerp(to, float(k) / many)
		var q := from.lerp(to, (k + 1.0) / many)
		isl.paint.append_array(PackedFloat32Array([col, p.x, p.y, q.x, q.y, wide]))


func _light(kind: int, p: Vector2) -> void:
	isl.lights.append_array(PackedFloat32Array([kind, p.x, p.y]))


## A plane or a helicopter; `nose` is where its nose points.
func _stand(p: Vector2, nose: Vector2, kind: int) -> void:
	isl.stands.append(Vector3(p.x, p.y, atan2(-nose.x, -nose.y)))
	isl.stand_kind.append(kind)


## Something with its front towards `front`; the place is that of its middle.
func _put(style: int, p: Vector2, front: Vector2, hx: float, hz: float, y0: float, y1: float, floors := 0, palette := 0, flags := 0) -> void:
	b.add(I.OB_FIELD, p.x, p.y, hx, hz, Vector2(-front.y, front.x), y0, y1, b.look_of(style, floors, palette, hash(Vector2i(p)) & 255) | flags)


## A hangar with its doors open, or a closed one. The walls are boxes of their own, so that
## one can go and roll into it.
func _hangar(p: Vector2, front: Vector2, hx: float, hz: float, y: float, eave: float, top: float, palette: int, open: bool) -> void:
	if open:
		var ax := Vector2(-front.y, front.x)
		for s: float in [-1.0, 1.0]:
			_put(SKIN, p + ax * s * (hx - 0.15), front, 0.15, hz, y - 0.6, y + eave, 0, palette)
		_put(SKIN, p - front * (hz - 0.15), front, hx - 0.3, 0.15, y - 0.6, y + eave, 0, palette)
		_put(HANGAR, p, front, hx, hz, y + eave, y + top, int(eave * 2.0), palette)
	else:
		_put(HANGAR, p, front, hx, hz, y - 0.6, y + top, int(eave * 2.0), palette, b.FLIP)


const SEGMENTS := {"0": "abcdef", "1": "bc", "2": "abged", "3": "abgcd", "4": "fgbc", "5": "afgcd", "6": "afgecd", "7": "abc", "8": "abcdefg", "9": "abcdfg"}

## A number for whoever comes flying along `up`: `mid` is its middle.
func _number(text: String, mid: Vector2, up: Vector2) -> void:
	const W := 2.6
	const H := 6.0
	const T := 1.2
	var right := Vector2(-up.y, up.x)
	for n in text.length():
		var c := mid + right * (n - (text.length() - 1) * 0.5) * 8.6
		for s in SEGMENTS[text[n]] as String:
			var a := Vector2.ZERO
			var e := Vector2.ZERO
			match s:
				"a", "g", "d":
					var y: float = {"a": H, "g": 0.0, "d": -H}[s]
					a = Vector2(-W - T * 0.5, y)
					e = Vector2(W + T * 0.5, y)
				"b", "c":
					a = Vector2(W, T * 0.5 if s == "b" else -T * 0.5)
					e = Vector2(W, H - T * 0.5 if s == "b" else -H + T * 0.5)
				"f", "e":
					a = Vector2(-W, T * 0.5 if s == "f" else -T * 0.5)
					e = Vector2(-W, H - T * 0.5 if s == "f" else -H + T * 0.5)
			_line(I.WHITE, c + right * a.x + up * a.y, c + right * e.x + up * e.y, T)


func _airport() -> void:
	const X := -4616.0
	const TAXI := -4536.0
	var north := RUNWAY.position.y
	var south := RUNWAY.end.y
	var y := LEVEL
	_flatten(RUNWAY.grow(16.0), y)
	_flatten(Rect2(-4560, 400, 224, 1808), y)
	_flatten(Rect2(-4304, 1040, 64, 256), y)
	# All of it is grass, as far as the wall and the road leave room for any.
	for j in I.M:
		for i in I.M:
			var p := Vector2((i + 0.5) * 16.0 - 5120.0, (j + 0.5) * 16.0 - 5120.0)
			if inside(p.x, p.y) > 0.0 and isl.use[j * I.M + i] != I.SEA:
				isl.use[j * I.M + i] = I.TURF
	_cover(RUNWAY, I.RUNWAY)
	for r in TAXIWAYS:
		_cover(r, I.TAXIWAY)
	for r in APRONS:
		_cover(r, I.APRON)
	for r in PLAZAS:
		_cover(r, I.PLAZA)
	isl.runways.append([NAME, X, (north + south) * 0.5, RUNWAY.size.x * 0.5, RUNWAY.size.y * 0.5, true])
	# The runway: its edges, its middle, and where it begins from either end.
	for s: float in [-1.0, 1.0]:
		_line(I.WHITE, Vector2(X + s * 22.4, north + 3.0), Vector2(X + s * 22.4, south - 3.0), 0.9)
	var z := north + 78.0
	while z < south - 100.0:
		_line(I.WHITE, Vector2(X, z), Vector2(X, z + 30.0), 0.9)
		z += 50.0
	for way: float in [1.0, -1.0]:
		var from := Vector2(X, north if way > 0.0 else south)
		var up := Vector2(0, way)
		for k in 6:
			for s: float in [-1.0, 1.0]:
				_line(I.WHITE, from + Vector2(s * (2.7 + k * 3.3), 0) + up * 6.0, from + Vector2(s * (2.7 + k * 3.3), 0) + up * 36.0, 1.8)
		_number("18" if way > 0.0 else "36", from + up * 54.0, up)
		for s: float in [-1.0, 1.0]:
			_line(I.WHITE, from + Vector2(s * 12.0, 0) + up * 300.0, from + Vector2(s * 12.0, 0) + up * 345.0, 6.0)
			for q: Array in [[150.0, 3], [450.0, 2], [600.0, 1]]:
				for m: int in q[1]:
					_line(I.WHITE, from + Vector2(s * (10.0 + m * 3.6), 0) + up * q[0], from + Vector2(s * (10.0 + m * 3.6), 0) + up * (q[0] + 22.0), 1.9)
			for k in 8:
				_light(I.L_GREEN, from + Vector2(s * (1.8 + k * 3.1), 0) - up * 2.0)
		for k in 14: # where wheels come down
			var x := (1.0 if k & 1 else -1.0) * (2.4 + (hash([k, way]) % 100) * 0.05)
			var z0 := 190.0 + (hash([k, way, 1]) % 130)
			_line(I.BLACK, from + Vector2(x, 0) + up * z0, from + Vector2(x, 0) + up * (z0 + 90.0 + hash([k, way, 2]) % 80), 0.55)
		for k in 4: # one sees by their colours whether one comes in too high or too low
			_light(I.L_SLOPE, from + Vector2(-way * (30.0 + k * 3.0), 0) + up * 310.0)
	z = north
	while z <= south + 1.0:
		for s: float in [-1.0, 1.0]:
			_light(I.L_WHITE, Vector2(X + s * 26.0, clampf(z, north + 1.0, south - 1.0)))
		z += 56.5
	# The taxiway, and where one waits before the runway.
	_line(I.YELLOW, Vector2(TAXI, north + 16.0), Vector2(TAXI, south - 16.0), 0.35)
	for r: Rect2 in TAXIWAYS.slice(1, 6):
		var m := r.get_center().y
		_line(I.YELLOW, Vector2(X + 1.0, m), Vector2(TAXI - 0.5, m), 0.35)
		for k in 4:
			var x := -4570.0 + k * 0.75
			if k < 2:
				for q in int(r.size.y / 2.0):
					_line(I.YELLOW, Vector2(x, r.position.y + q * 2.0 + 0.5), Vector2(x, r.position.y + q * 2.0 + 1.5), 0.3)
			else:
				_line(I.YELLOW, Vector2(x, r.position.y + 0.4), Vector2(x, r.end.y - 0.4), 0.3)
	z = north + 60.0
	while z < south - 40.0:
		_light(I.L_BLUE, Vector2(TAXI - 9.0, z))
		var on_apron := false
		for r in APRONS:
			on_apron = on_apron or z > r.position.y - 2.0 and z < r.end.y + 2.0
		if not on_apron:
			_light(I.L_BLUE, Vector2(TAXI + 9.0, z))
		z += 40.0
	# On the aprons a line for whoever passes, and one to every place.
	for r in APRONS:
		var x := -4488.0
		_line(I.YELLOW, Vector2(x, r.position.y + 12.0), Vector2(x, r.end.y - 12.0), 0.3)
		for m: float in [r.position.y + 12.0, r.end.y - 12.0]:
			_line(I.YELLOW, Vector2(TAXI + 0.5, m), Vector2(x, m), 0.3)
	for m: float in [496, 640, 780, 900, 1000, 1090, 1168, 1246, 1336, 1410, 1500, 1615, 1760]:
		_put(MAST, Vector2(-4402.0, m), Vector2.LEFT, 0.25, 0.25, y - 0.5, y + 19.0)
	_terminal()
	_small_planes()
	_big_hangars()
	_fences()
	# The road in front of it, lined with palms, and the lots for those who come by car.
	z = 800.0
	while z < 1640.0:
		for s: float in [-1.0, 1.0]:
			var p := Vector2(ROAD_X + s * 13.6, z)
			if absf(z - 920.0) > 14.0 and absf(z - 1432.0) > 14.0 and (absf(z - 1168.0) > 160.0 or s > 0.0):
				b._tree(p, I.T_PALM, -1.0)
		z += 24.0
	for r: Rect2 in [TAXIWAYS[8], TAXIWAYS[9]]:
		for row: Array in [[3.0, 1.0], [15.6, -1.0], [21.4, 1.0], [34.0, -1.0], [39.8, 1.0], [52.4, -1.0]]:
			for k in 30:
				var at := Vector2(r.position.x + row[0], r.position.y + 7.0 + k * 2.8)
				isl.bays.append(Vector3(at.x, at.y, atan2(-float(row[1]) * (1.0 if hash([k, row[0]]) & 3 else -1.0), 0.0)))
			for k in 31:
				var m: float = r.position.y + 5.6 + k * 2.8
				_line(I.WHITE, Vector2(r.position.x + row[0] - 2.6, m), Vector2(r.position.x + row[0] + 2.6, m), 0.12)
	for k in 6:
		b._tree(Vector2(-4298.0 + k * 10.5, 1144.0), I.T_PALM, -1.0)
		b._tree(Vector2(-4298.0 + k * 10.5, 1192.0), I.T_PALM, -1.0)


func _terminal() -> void:
	var y := LEVEL
	var mid := Vector2(-4374, 1168)
	_put(TERMINAL, mid, Vector2.RIGHT, 40.0, 25.0, y - 0.8, y + 17.0, 0, 0)
	for s: float in [-1.0, 1.0]:
		_put(TERMINAL, mid + Vector2(-1.0, s * 84.0), Vector2.RIGHT, 44.0, 21.0, y - 0.8, y + 11.5, 1, 0)
	for k in 4:
		var z: float = 1168.0 + [-102.0, -54.0, 54.0, 102.0][k]
		_stand(Vector2(-4407.0, z), Vector2.RIGHT, I.S_LINER)
		_line(I.YELLOW, Vector2(-4487.5, z), Vector2(-4411.0, z), 0.3)
		_line(I.YELLOW, Vector2(-4411.0, z - 3.0), Vector2(-4411.0, z + 3.0), 0.3)
		for s: float in [-1.0, 1.0]:
			_line(I.WHITE, Vector2(-4448.0, z + s * 20.5), Vector2(-4404.0, z + s * 20.5), 0.2)
		# From the upper floor to the door, on its left.
		var from := Vector2(-4395.0, z - 15.0)
		var to := Vector2(-4412.2, z - 4.6)
		var way := (to - from).normalized()
		_put(JETWAY, (from + to) * 0.5, Vector2(way.y, -way.x), from.distance_to(to) * 0.5 + 1.2, 1.55, y + 2.55, y + 5.4)
	_put(CONTROL, Vector2(-4376, 1346), Vector2.RIGHT, 3.6, 3.6, y - 0.8, y + 33.0)
	_put(CONTROL, Vector2(-4376, 1346), Vector2.RIGHT, 5.0, 5.0, y + 33.0, y + 43.0, 1)
	_light(I.L_BEACON, Vector2(-4376, 1346))
	_put(STATION, Vector2(-4378, 948), Vector2.LEFT, 15.0, 11.0, y - 0.6, y + 7.0)


## The north end is for everybody who has a plane of their own, and for helicopters.
func _small_planes() -> void:
	var y := LEVEL
	for k in 3:
		var p := Vector2(-4504.0 + k * 32.0, 490.0)
		for m in 16:
			var a := Vector2.from_angle(TAU * m / 16.0) * 9.0
			var e := Vector2.from_angle(TAU * (m + 1) / 16.0) * 9.0
			_line(I.YELLOW, p + a, p + e, 0.5)
		for s: float in [-1.0, 1.0]:
			_line(I.WHITE, p + Vector2(-3.0, s * 2.0), p + Vector2(3.0, s * 2.0), 0.8)
		_line(I.WHITE, p + Vector2(0, -1.6), p + Vector2(0, 1.6), 0.8)
		_stand(p, Vector2.LEFT, I.S_HELI_BIG if k == 0 else I.S_HELI)
	var kinds: Array[int] = [I.S_SMALL, I.S_SMALL, I.S_BUSH, I.S_SMALL, I.S_FARM, I.S_PROP, I.S_PROP, I.S_JET, I.S_JET]
	var z := 536.0
	for k in kinds.size():
		var room: float = 14.0 if kinds[k] in [I.S_SMALL, I.S_BUSH] else (18.0 if kinds[k] == I.S_FARM else 21.0)
		z += room * 0.5
		_stand(Vector2(-4452.0, z), Vector2.LEFT, kinds[k])
		_line(I.YELLOW, Vector2(-4487.5, z), Vector2(-4449.0, z), 0.25)
		z += room * 0.5
	for k in 5: # the last of them is the largest
		var p := Vector2(-4386.0, 556.0 + k * 27.0)
		_hangar(p, Vector2.LEFT, 10.0, 9.0, y, 5.2, 7.2, k, k != 2)
		if k == 1:
			_stand(p + Vector2(-5.0, 0), Vector2.LEFT, I.S_BUSH)
	_hangar(Vector2(-4384.0, 706.0), Vector2.LEFT, 17.0, 14.0, y, 7.5, 10.5, 1, true)
	_stand(Vector2(-4394.0, 706.0), Vector2.LEFT, I.S_JET)
	_put(HUT, Vector2(-4386.0, 750.0), Vector2.LEFT, 13.0, 7.0, y - 0.6, y + 5.4, 0, 1)
	_put(SOCK, Vector2(-4568.0, 700.0), Vector2.LEFT, 0.12, 0.12, y - 0.5, y + 7.0)
	_put(SOCK, Vector2(-4568.0, 1900.0), Vector2.LEFT, 0.12, 0.12, y - 0.5, y + 7.0)


## In the south large planes are mended, and cargo comes and goes.
func _big_hangars() -> void:
	var y := LEVEL
	_hangar(Vector2(-4374.0, 1524.0), Vector2.LEFT, 27.0, 25.0, y, 15.0, 21.0, 0, true)
	_hangar(Vector2(-4374.0, 1586.0), Vector2.LEFT, 27.0, 25.0, y, 15.0, 21.0, 0, false)
	_stand(Vector2(-4420.0, 1650.0), Vector2.RIGHT, I.S_LINER)
	_stand(Vector2(-4424.0, 1700.0), Vector2.RIGHT, I.S_PROP)
	_line(I.YELLOW, Vector2(-4487.5, 1650.0), Vector2(-4424.0, 1650.0), 0.3)
	_line(I.YELLOW, Vector2(-4487.5, 1700.0), Vector2(-4427.0, 1700.0), 0.3)
	b.add(I.OB_SHED, -4374.0, 1662.0, 36.0, 17.0, Vector2(0, 1), y - 0.6, y + 9.0, b.look_of(0, 1, 3, 77))
	for k in 4: # fuel
		b.add(I.OB_TANK, -4386.0 + (k & 1) * 15.0, 1738.0 + (k >> 1) * 15.0, 5.6, 5.6, Vector2(1, 0), y - 0.6, y + 8.0, b.look_of(0, 0, 2, 9))
	for k in 5: # what waits to be loaded
		var p := Vector2(-4412.0 + (k & 1) * 0.0, 1716.0 + k * 7.0)
		b.add(I.OB_BOX, p.x, p.y, 6.1, 1.22, Vector2(1, 0), y - 0.1, y + 2.48, b.look_of(0, 1, k * 3, k * 41))


## Between the road and the planes, with two ways through that are always open.
func _fences() -> void:
	for part: Array in [[796.0, 911.0], [929.0, 1062.0], [1274.0, 1423.0], [1441.0, 1720.0]]:
		var from: float = part[0]
		var many := ceili((part[1] - from) / 24.0)
		var each: float = (part[1] - from) / many
		for k in many:
			_put(FENCE, Vector2(-4344.0, from + each * (k + 0.5)), Vector2.RIGHT, each * 0.5, 0.06, LEVEL - 0.3, LEVEL + 2.2)


# ------------------------------------------------------------ out in the country

func _strip(s: Strip) -> void:
	var flat := func(p: Vector2) -> float: return isl.land_y(p.x, p.y)
	# Nothing grows round it, nor where one comes in from either end.
	for j in I.M:
		for i in I.M:
			var p := Vector2((i + 0.5) * 16.0 - 5120.0, (j + 0.5) * 16.0 - 5120.0)
			var u := (p - s.mid).dot(s.along)
			var v := (p - s.mid).dot(s.side)
			var k := j * I.M + i
			if isl.use[k] == I.SEA or isl.use[k] == I.ROCK:
				continue
			if absf(u) < s.half and absf(v) < HALF or absf(u - s.gate) < 40.0 and v > HALF and v < HALF + DEEP:
				isl.use[k] = I.AIRSTRIP
			elif absf(v) < 40.0 + maxf(absf(u) - s.half, 0.0) * 0.2 and absf(u) < s.half + 190.0 or absf(u - s.gate) < 72.0 and v > 0.0 and v < 104.0:
				isl.use[k] = I.TURF
	var across := Vector2(absf(s.along.y), absf(s.along.x)) * HALF
	var long := s.along.abs() * s.half
	isl.runways.append([s.name, s.mid.x, s.mid.y, across.x + long.x, across.y + long.y, false])
	var u := -s.half
	while u <= s.half:
		for q: float in [-1.0, 1.0]:
			_light(I.L_MARK, s.place(u, q * (HALF + 1.0)))
		u += 40.0
	u = -s.half
	while u <= s.half:
		for q: float in [-1.0, 1.0]:
			_light(I.L_AMBER, s.place(u + 20.0 * signf(-u), q * (HALF + 1.0)))
		u += 80.0
	var kinds: Array = {"Cormorant Strip": [I.S_BUSH, I.S_SMALL, I.S_HELI], "Gull Flats": [I.S_SMALL, I.S_BUSH, I.S_SMALL], "Dusty Acres": [I.S_FARM, I.S_FARM, I.S_BUSH], "High Mesa": [I.S_BUSH, I.S_HELI, I.S_BUSH]}[s.name]
	for k in 3:
		_stand(s.place(s.gate - 26.0 + k * 19.0 + (6.0 if k == 2 else 0.0), HALF + 14.0), -s.side, kinds[k])
	var at := s.place(s.gate - 24.0, HALF + DEEP + 10.0)
	_hangar(at, -s.side, 9.0, 8.0, flat.call(at), 4.6, 6.6, 2 + hash(s.name) % 3, true)
	at = s.place(s.gate + 26.0, HALF + DEEP + 8.0)
	_put(HUT, at, -s.side, 5.0, 3.6, flat.call(at) - 0.8, flat.call(at) + 3.4, 0, 2 + hash(s.name) % 3)
	at = s.place(s.gate + 41.0, HALF + DEEP + 6.0)
	b.add(I.OB_TANK, at.x, at.y, 1.5, 1.5, Vector2(1, 0), flat.call(at) - 0.5, flat.call(at) + 3.0, b.look_of(0, 0, 2, 9))
	at = s.place(s.gate + 60.0, HALF + 14.0)
	_put(SOCK, at, -s.side, 0.12, 0.12, flat.call(at) - 0.5, flat.call(at) + 6.0)
