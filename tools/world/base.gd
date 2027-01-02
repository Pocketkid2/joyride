extends SceneTree
## Builds the military base, see shared/world/fort.gd, into an island that is already there: makes
## the ground level, lays the runway and the pavement, and puts up all that stands on it. Runs
## after bake.gd and pumps.gd. It does nothing if the base is there already.

const I := preload("res://shared/world/island.gd")
const Patch := preload("res://tools/world/patch.gd")
const Fields := preload("res://tools/world/airfields.gd")

const REACH := 120.0 ## metres round it over which the ground goes back to how it was
const Y := Fort.LEVEL
const FLIP := 1 << 26 ## as in HouseKit
const APRON := Rect2(1776, 192, 464, 80)
const ROADS: Array[Rect2] = [
	Rect2(2240, 192, 288, 16), # from the apron out of the gate, as far as the country road
	Rect2(1776, 272, 32, 32), Rect2(2096, 272, 32, 32), # to the runway
	Rect2(2128, 96, 16, 96), Rect2(1792, 96, 336, 16), # past the barracks
	Rect2(2240, 96, 96, 80), Rect2(2272, 176, 16, 16), # the motor pool
]
const EAST := Vector2.RIGHT
const SOUTH := Vector2.DOWN
const NORTH := Vector2.UP
const WEST := Vector2.LEFT

var isl: I
var patch: Patch


func _init() -> void:
	isl = I.get_it()
	for r: Array in isl.runways:
		if r[0] == Fort.NAME:
			print("The base is there already")
			quit()
			return
	patch = Patch.new(isl)
	patch.changed = true
	_shape()
	_clear()
	_pave()
	_build()
	for key: String in ["h", "use", "stands", "stand_kind", "paint", "lights", "runways", "names", "tree_x", "tree_z", "tree_kind"]:
		patch.all[key] = isl.get(key)
	patch.save()
	print("%s: %d places for vehicles, %d boxes in all now" % [Fort.NAME, isl.stands.size(), isl.ob_x.size()])
	quit()


# ------------------------------------------------------------ the land

static func _off(r: Rect2, p: Vector2) -> float:
	return Vector2(maxf(maxf(r.position.x - p.x, p.x - r.end.x), 0.0), maxf(maxf(r.position.y - p.y, p.y - r.end.y), 0.0)).length()


## Level inside, and beyond that bit by bit as it was. Where a road or a garden is the ground
## may not change: it is known every 4 m there, and the two would not fit together.
func _shape() -> void:
	var fixed := {}
	var far: Array[Vector2] = []
	var box := Fort.GROUND.grow(REACH + 200.0)
	for j in range(int((box.position.y + I.HALF) / 16.0), int((box.end.y + I.HALF) / 16.0) + 1):
		for i in range(int((box.position.x + I.HALF) / 16.0), int((box.end.x + I.HALF) / 16.0) + 1):
			var p := Vector2(i, j) * 16.0 - Vector2.ONE * I.HALF
			for q: Vector2i in [Vector2i(0, 0), Vector2i(-1, 0), Vector2i(0, -1), Vector2i(-1, -1)]:
				var c := (j + q.y) * I.M + i + q.x
				if isl._fine_of[c] >= 0:
					fixed[Vector2i(i, j)] = true
			if isl.road_room(p.x, p.y) < I.VERGE - 0.1 or isl.in_something(p.x, p.y, 10.0):
				fixed[Vector2i(i, j)] = true
			if fixed.has(Vector2i(i, j)):
				far.append(p)
	# The way in climbs evenly to the country road.
	var lane := ROADS[0]
	var top := isl.ground(Fort.ROAD_END + 8.0, lane.get_center().y).x
	var gate := Fort.GROUND.end.x
	var cut := 0.0
	var filled := 0.0
	for j in range(int((box.position.y + I.HALF) / 16.0), int((box.end.y + I.HALF) / 16.0) + 1):
		for i in range(int((box.position.x + I.HALF) / 16.0), int((box.end.x + I.HALF) / 16.0) + 1):
			var p := Vector2(i, j) * 16.0 - Vector2.ONE * I.HALF
			var k := j * I.N + i
			var was := isl.h[k]
			if p.x > gate and p.x <= Fort.ROAD_END + 1.0 and p.y > lane.position.y - 1.0 and p.y < lane.end.y + 1.0:
				isl.h[k] = lerpf(Y, top, (p.x - gate) / (Fort.ROAD_END + 8.0 - gate))
				continue
			if fixed.has(Vector2i(i, j)):
				continue
			var out := _off(Fort.GROUND, p)
			var beside := _off(Rect2(gate, lane.position.y, Fort.ROAD_END - gate, lane.size.y), p)
			if out > REACH:
				out = INF
			var goal := Y
			if beside < 60.0 and beside < out: # the slopes beside the way in
				out = beside * REACH / 60.0
				goal = lerpf(Y, top, clampf((p.x - gate) / (Fort.ROAD_END + 8.0 - gate), 0.0, 1.0))
			if out > REACH:
				continue
			var room := 1e9
			for q in far:
				room = minf(room, q.distance_to(p))
			isl.h[k] = lerpf(goal, was, smoothstep(0.0, 1.0, out / minf(REACH, out + room)))
			cut = maxf(cut, was - isl.h[k])
			filled = maxf(filled, isl.h[k] - was)
	print("  up to %.0f m are cut away and %.0f m filled in; the way in climbs %.1f m" % [cut, filled, top - Y])


## What grew there, and what the land was used for.
func _clear() -> void:
	var area := Fort.GROUND.grow(8.0)
	var lane := ROADS[0].grow(4.0)
	var x := PackedFloat32Array()
	var z := PackedFloat32Array()
	var kind := PackedByteArray()
	for t in isl.tree_x.size():
		var p := Vector2(isl.tree_x[t], isl.tree_z[t])
		if not area.has_point(p) and not lane.has_point(p):
			x.append(p.x)
			z.append(p.y)
			kind.append(isl.tree_kind[t])
	print("  %d trees and bushes are gone" % (isl.tree_x.size() - x.size()))
	isl.tree_x = x
	isl.tree_z = z
	isl.tree_kind = kind
	for o in isl.ob_x.size():
		if Fort.GROUND.grow(12.0).has_point(Vector2(isl.ob_x[o], isl.ob_z[o])) and isl.ob_y1[o] > -100.0:
			printerr("  something stands there already: %d at %.0f, %.0f" % [o, isl.ob_x[o], isl.ob_z[o]])
	for j in I.M:
		for i in I.M:
			var p := Vector2(i + 0.5, j + 0.5) * 16.0 - Vector2.ONE * I.HALF
			if Fort.GROUND.has_point(p):
				isl.use[j * I.M + i] = I.TURF if p.y > 272.0 else I.BARE
			elif (Fort.GROUND.grow(24.0).has_point(p) or Rect2(2368, 152, 80, 96).has_point(p)) and isl.use[j * I.M + i] not in [I.ROCK, I.SEA]:
				isl.use[j * I.M + i] = I.TURF # nothing grows close to the fence, nor where one comes in
			elif Fort.GROUND.grow(48.0).has_point(p) and isl.use[j * I.M + i] in [I.FOREST, I.PINES, I.SCRUB, I.FIELD_A, I.FIELD_B, I.FIELD_C]:
				isl.use[j * I.M + i] = I.DRY # one is to see who comes
			elif isl.use[j * I.M + i] in [I.FOREST, I.PINES] and absf(p.y - 320.0) < 90.0 and p.x > 1500.0 and p.x < 2560.0:
				isl.use[j * I.M + i] = I.DRY # and nothing tall stands where planes come in


func _cover(r: Rect2, use: int) -> void:
	for j in range(roundi((r.position.y + I.HALF) / 16.0), roundi((r.end.y + I.HALF) / 16.0)):
		for i in range(roundi((r.position.x + I.HALF) / 16.0), roundi((r.end.x + I.HALF) / 16.0)):
			isl.use[j * I.M + i] = use


func _line(col: int, from: Vector2, to: Vector2, wide: float) -> void:
	var many := maxi(ceili(from.distance_to(to) / 48.0), 1)
	for k in many:
		var p := from.lerp(to, float(k) / many)
		var q := from.lerp(to, (k + 1.0) / many)
		isl.paint.append_array(PackedFloat32Array([col, p.x, p.y, q.x, q.y, wide]))


func _light(kind: int, p: Vector2) -> void:
	isl.lights.append_array(PackedFloat32Array([kind, p.x, p.y]))


func _stand(p: Vector2, nose: Vector2, kind: int) -> void:
	isl.stands.append(Vector3(p.x, p.y, atan2(-nose.x, -nose.y)))
	isl.stand_kind.append(kind)


## Something with its front towards `front`.
func _put(style: int, p: Vector2, front: Vector2, hx: float, hz: float, y0: float, y1: float, floors := 0, palette := 0, flags := 0) -> void:
	patch.add(I.OB_FIELD, p, hx, hz, Vector2(-front.y, front.x), y0, y1, style | mini(floors, 63) << 4 | (palette & 63) << 10 | (hash(Vector2i(p)) & 255) << 16 | flags)


func _number(text: String, mid: Vector2, up: Vector2) -> void:
	const W := 2.2
	const H := 5.0
	const T := 1.0
	var right := Vector2(-up.y, up.x)
	for n in text.length():
		var c := mid + right * (n - (text.length() - 1) * 0.5) * 7.4
		for s in Fields.SEGMENTS[text[n]] as String:
			var a := Vector2(-W - T * 0.5, {"a": H, "g": 0.0, "d": -H}.get(s, 0.0))
			var e := Vector2(-a.x, a.y)
			if s in "bcfe":
				var x := W if s in "bc" else -W
				var up_there := s in "bf"
				a = Vector2(x, T * 0.5 if up_there else -T * 0.5)
				e = Vector2(x, H - T * 0.5 if up_there else -H + T * 0.5)
			_line(I.WHITE, c + right * a.x + up * a.y, c + right * e.x + up * e.y, T)


func _pave() -> void:
	_cover(Fort.RUNWAY, I.RUNWAY)
	_cover(APRON, I.APRON)
	for r in ROADS:
		_cover(r, I.TAXIWAY)
	var run := Fort.RUNWAY
	var mid := run.get_center()
	isl.runways.append([Fort.NAME, mid.x, mid.y, run.size.x * 0.5, run.size.y * 0.5, true])
	isl.names.append([Fort.NAME, Fort.FENCE.get_center().x, Fort.FENCE.get_center().y, 340.0, true])
	for s: float in [-1.0, 1.0]:
		_line(I.WHITE, Vector2(run.position.x + 3.0, mid.y + s * 14.6), Vector2(run.end.x - 3.0, mid.y + s * 14.6), 0.6)
	var x := run.position.x + 62.0
	while x < run.end.x - 84.0:
		_line(I.WHITE, Vector2(x, mid.y), Vector2(x + 24.0, mid.y), 0.6)
		x += 40.0
	for way: float in [1.0, -1.0]:
		var from := Vector2(run.position.x if way > 0.0 else run.end.x, mid.y)
		var on := Vector2(way, 0)
		for k in 4:
			for s: float in [-1.0, 1.0]:
				_line(I.WHITE, from + Vector2(0, s * (2.4 + k * 3.2)) + on * 5.0, from + Vector2(0, s * (2.4 + k * 3.2)) + on * 27.0, 1.6)
		_number("09" if way > 0.0 else "27", from + on * 42.0, on)
		for s: float in [-1.0, 1.0]:
			_line(I.WHITE, from + Vector2(0, s * 7.0) + on * 120.0, from + Vector2(0, s * 7.0) + on * 150.0, 3.2)
			for k in 6:
				_light(I.L_GREEN, from + Vector2(0, s * (1.4 + k * 2.6)) - on * 2.0)
		for k in 10: # where wheels come down
			var z := (1.0 if k & 1 else -1.0) * (1.8 + (hash([k, way, 5]) % 100) * 0.03)
			var at := 70.0 + hash([k, way, 6]) % 90
			_line(I.BLACK, from + Vector2(0, z) + on * at, from + Vector2(0, z) + on * (at + 60.0 + hash([k, way, 7]) % 50), 0.45)
		for k in 4:
			_light(I.L_SLOPE, from + Vector2(0, -way * (19.0 + k * 2.4)) + on * 110.0)
	x = run.position.x
	while x <= run.end.x + 1.0:
		for s: float in [-1.0, 1.0]:
			_light(I.L_WHITE, Vector2(clampf(x, run.position.x + 1.0, run.end.x - 1.0), mid.y + s * 17.0))
		x += 54.4
	# A yellow line from the apron to either end, and where one waits before the runway.
	_line(I.YELLOW, Vector2(1792, 262), Vector2(2112, 262), 0.3)
	for m: float in [1792, 2112]:
		_line(I.YELLOW, Vector2(m, 262), Vector2(m, mid.y - 1.0), 0.3)
		for k in 2:
			_line(I.YELLOW, Vector2(m - 15.0, 298.0 + k * 0.8), Vector2(m + 15.0, 298.0 + k * 0.8), 0.3)
		for s: float in [-1.0, 1.0]:
			for z: float in [276, 300]:
				_light(I.L_BLUE, Vector2(m + s * 17.0, z))
	# The road in, as on any other: yellow in the middle, white at the edges.
	for part: Array in [[2242.0, 2350.0], [2370.0, Fort.ROAD_END - 4.0]]:
		for s: float in [-0.14, 0.14]:
			_line(I.YELLOW, Vector2(part[0], 200.0 + s), Vector2(part[1], 200.0 + s), 0.12)
		for s: float in [-6.6, 6.6]:
			_line(I.WHITE, Vector2(part[0], 200.0 + s), Vector2(part[1], 200.0 + s), 0.12)
	for s: float in [-1.0, 1.0]: # STOP lines on either side of the gate
		_line(I.WHITE, Vector2(Fort.GATE.x + s * 5.0, 200.0 - s * 1.5), Vector2(Fort.GATE.x + s * 5.0, 200.0 - s * 7.5), 0.5)


# ------------------------------------------------------------ what stands there

func _build() -> void:
	_fence()
	for p in Fort.TOWERS:
		var front := (Fort.FENCE.get_center() - p).normalized() * -1.0
		front = Vector2(signf(front.x), 0)
		for a: float in [-1.0, 1.0]:
			for b: float in [-1.0, 1.0]:
				_put(FieldKit.WATCH, p + Vector2(a, b) * 1.8, front, 0.14, 0.14, Y - 0.5, Y + Fort.TOWER_HIGH - 0.25, 1)
		_put(FieldKit.WATCH, p, front, 1.7, 1.7, Y + Fort.TOWER_HIGH - 0.25, Y + Fort.TOWER_HIGH)
	# The gate.
	_put(FieldKit.GATE, Fort.GATE, EAST, 1.5, 1.9, Y - 0.5, Y + 3.0)
	for s: float in [-1.0, 1.0]:
		_put(FieldKit.BAGS, Fort.GATE + Vector2(-9.0, s * 11.5), EAST, 2.2, 0.38, Y - 0.2, Y + 1.0)
		_put(FieldKit.BAGS, Fort.GATE + Vector2(-10.8, s * 9.7), SOUTH, 1.5, 0.38, Y - 0.2, Y + 1.0)
	var y := isl.land_y(2392, 182)
	_put(FieldKit.NOTICE, Vector2(2392, 182), EAST, 3.6, 0.3, y - 0.8, y + 2.6, 1)
	# Hangars open to the apron, and a closed one.
	for k in 4:
		_hangar(Vector2(1804.0 + k * 33.0, 174.0), SOUTH, 14.0, 13.0, 6.5, 9.6, 1, true)
		_line(I.YELLOW, Vector2(1804.0 + k * 33.0, 186.0), Vector2(1804.0 + k * 33.0, 262.0), 0.25)
		if k != 2:
			_stand(Vector2(1804.0 + k * 33.0, 183.0), SOUTH, I.S_FIGHTER)
	_hangar(Vector2(1942.0, 173.0), SOUTH, 18.0, 14.0, 7.5, 11.0, 2, false)
	for k in 5: # the flight line
		_stand(Vector2(1936.0 + k * 20.0, 250.0), SOUTH, I.S_FIGHTER)
		_line(I.YELLOW, Vector2(1936.0 + k * 20.0, 262.0), Vector2(1936.0 + k * 20.0, 246.0), 0.25)
		for s: float in [-1.0, 1.0]:
			_line(I.WHITE, Vector2(1936.0 + k * 20.0 + s * 7.0, 232.0), Vector2(1936.0 + k * 20.0 + s * 7.0, 252.0), 0.15)
	for k in 3: # and where the helicopters come down
		var p := Vector2(2158.0 + k * 32.0, 238.0)
		for m in 20:
			_line(I.YELLOW, p + Vector2.from_angle(TAU * m / 20.0) * 11.0, p + Vector2.from_angle(TAU * (m + 1) / 20.0) * 11.0, 0.5)
		for s: float in [-1.0, 1.0]:
			_line(I.WHITE, p + Vector2(s * 2.2, -3.2), p + Vector2(s * 2.2, 3.2), 0.8)
		_line(I.WHITE, p + Vector2(-1.8, 0), p + Vector2(1.8, 0), 0.8)
		_stand(p, SOUTH, I.S_ARMY_HELI)
	# The tower and the headquarters, with the flag in front of it.
	_put(FieldKit.CONTROL, Vector2(1988, 176), SOUTH, 3.6, 3.6, Y - 0.8, Y + 18.0)
	_put(FieldKit.CONTROL, Vector2(1988, 176), SOUTH, 5.0, 5.0, Y + 18.0, Y + 28.0, 1)
	_light(I.L_BEACON, Vector2(1988, 176))
	_put(FieldKit.BARRACKS, Vector2(2052, 170), SOUTH, 20.0, 9.0, Y - 0.6, Y + 7.6, 2)
	_put(FieldKit.NOTICE, Vector2(2052, 186), EAST, 0.1, 0.1, Y - 0.5, Y + 11.0, 2)
	# Barracks on both sides of their road.
	for k in 6:
		_put(FieldKit.BARRACKS, Vector2(1812.0 + k * 38.0, 84.0), SOUTH, 14.0, 5.5, Y - 0.6, Y + 3.9, 0, k)
	for k in 6:
		_put(FieldKit.BARRACKS, Vector2(1812.0 + k * 38.0, 124.0), NORTH, 14.0, 5.5, Y - 0.6, Y + 3.9, 0, k + 1)
	# Round huts for what had better not go off, each with sand in front of it.
	for k in 3:
		var p := Vector2(2050.0 + k * 24.0, 80.0)
		_hangar(p, SOUTH, 5.5, 8.5, 1.8, 4.2, 2, false)
		_put(FieldKit.BAGS, p + Vector2(0, 11.8), SOUTH, 3.4, 0.38, Y - 0.2, Y + 1.25)
	# Fuel, and what has been brought and not put away yet.
	for k in 3:
		patch.add(I.OB_TANK, Vector2(2170.0 + k * 14.0, 120.0), 5.2, 5.2, Vector2.RIGHT, Y - 0.6, Y + 7.0, 2 << 10 | 9 << 16)
	for k in 6:
		patch.add(I.OB_BOX, Vector2(2164.0 + (k % 3) * 14.0, 148.0 + (k / 3) * 8.0), 6.1, 1.22, Vector2.RIGHT, Y - 0.1, Y + 2.48 * (1 + int(k % 3 == 1)), (1 + int(k % 3 == 1)) << 4 | (3 + (k & 1) * 4) << 10 | (k * 41 & 255) << 16)
	# The motor pool: an open workshop, trucks in one row and jeeps in the other.
	_hangar(Vector2(2288, 82), SOUTH, 21.0, 10.0, 5.5, 8.0, 1, true)
	_stand(Vector2(2276, 84), SOUTH, I.S_TRUCK)
	_stand(Vector2(2300, 84), SOUTH, I.S_JEEP)
	for k in 6:
		var p := Vector2(2252.0 + k * 5.5, 120.0)
		_stand(p, SOUTH, I.S_TRUCK)
	for k in 7:
		_line(I.WHITE, Vector2(2249.25 + k * 5.5, 115.5), Vector2(2249.25 + k * 5.5, 124.5), 0.12)
	for k in 8:
		_stand(Vector2(2294.0 + k * 4.6, 120.0), SOUTH, I.S_JEEP)
	for k in 9:
		_line(I.WHITE, Vector2(2291.7 + k * 4.6, 116.5), Vector2(2291.7 + k * 4.6, 123.5), 0.12)
	_stand(Vector2(2334.0, 186.0), SOUTH, I.S_JEEP) # one for the guards at the gate, and one before the headquarters
	_stand(Vector2(2078.0, 188.0), WEST, I.S_JEEP)
	_stand(Vector2(1990.0, 104.0), WEST, I.S_TRUCK)
	# Light for all of it, and something to hide behind.
	for p: Vector2 in [Vector2(1786, 196), Vector2(1924, 196), Vector2(2032, 196), Vector2(2136, 196), Vector2(2244, 212)]:
		_put(FieldKit.MAST, p, SOUTH, 0.25, 0.25, Y - 0.5, Y + 16.0)
	for p: Vector2 in [Vector2(2340, 110), Vector2(2240, 170), Vector2(1900, 104), Vector2(2120, 92), Vector2(2332, 212)]:
		_put(FieldKit.MAST, p, WEST if p.x > 2300.0 else SOUTH, 0.25, 0.25, Y - 0.5, Y + 13.0)
	for p: Vector2 in [Vector2(2210, 282), Vector2(1900, 284), Vector2(2120, 180), Vector2(2240, 218), Vector2(1772, 226), Vector2(2150, 90), Vector2(2000, 142)]:
		_put(FieldKit.BAGS, p, SOUTH, 2.6, 0.38, Y - 0.2, Y + 1.0)
		_put(FieldKit.BAGS, p + Vector2(-2.3, 1.6), EAST, 1.3, 0.38, Y - 0.2, Y + 1.0)
	_put(FieldKit.SOCK, Vector2(2060, 290), SOUTH, 0.12, 0.12, Y - 0.5, Y + 6.5)


func _hangar(p: Vector2, front: Vector2, hx: float, hz: float, eave: float, top: float, palette: int, open: bool) -> void:
	if open:
		var ax := Vector2(-front.y, front.x)
		for s: float in [-1.0, 1.0]:
			_put(FieldKit.SKIN, p + ax * s * (hx - 0.15), front, 0.15, hz, Y - 0.6, Y + eave, 0, palette)
		_put(FieldKit.SKIN, p - front * (hz - 0.15), front, hx - 0.3, 0.15, Y - 0.6, Y + eave, 0, palette)
		_put(FieldKit.HANGAR, p, front, hx, hz, Y + eave, Y + top, int(eave * 2.0), palette)
	else:
		_put(FieldKit.HANGAR, p, front, hx, hz, Y - 0.6, Y + top, int(eave * 2.0), palette, FLIP)


## All round, with a way through at the gate alone, and signs on the outside of it.
func _fence() -> void:
	var f := Fort.FENCE
	var ends := [[f.position, Vector2(f.end.x, f.position.y), NORTH], [Vector2(f.end.x, f.position.y), Vector2(f.end.x, Fort.GATE.y - Fort.GATE_HALF), EAST],
			[Vector2(f.end.x, Fort.GATE.y + Fort.GATE_HALF), f.end, EAST], [f.end, Vector2(f.position.x, f.end.y), SOUTH], [Vector2(f.position.x, f.end.y), f.position, WEST]]
	var n := 0
	for e: Array in ends:
		var from: Vector2 = e[0]
		var to: Vector2 = e[1]
		var front: Vector2 = e[2]
		var many := ceili(from.distance_to(to) / 24.0)
		for k in many:
			var a := from.lerp(to, float(k) / many)
			var b := from.lerp(to, (k + 1.0) / many)
			_put(FieldKit.WIRE, (a + b) * 0.5, front, a.distance_to(b) * 0.5, 0.06, Y - 0.3, Y + Fort.WIRE)
			n += 1
			if n % 4 == 2:
				_put(FieldKit.NOTICE, a.lerp(b, 0.5) + front * 0.25, front, 0.95, 0.06, Y - 0.3, Y + 2.3)
	for s: float in [-1.0, 1.0]: # and at the road, for whoever comes that way
		var at := Vector2(2460.0, 200.0 + s * 10.5)
		var y := isl.land_y(at.x, at.y)
		_put(FieldKit.NOTICE, at, EAST, 0.95, 0.06, y - 0.6, y + 2.3)
