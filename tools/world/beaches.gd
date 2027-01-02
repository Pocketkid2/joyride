extends RefCounted
## Finds the beaches that are made for the public, before any house stands: where a street
## comes down to a long and deep enough piece of sand, with room for a parking lot beside it.
## It puts up the lot, the house with the restrooms, palms and the towers of the lifeguards.
## What lies on the sand comes later, see tools/world/sands.gd. All other coast stays as it is.

const I := preload("res://shared/world/island.gd")
const Land := preload("res://tools/world/land.gd")

const MANY := 7 ## so many there are, on an island with some forty pieces of coast that would do
const APART := 1150.0 ## metres from one to the next
const STEP := 4.0 ## along the water
const LONG := 190.0 ## metres to either side of the lot, at most
const SHORTEST := 170.0 ## metres of sand that a public beach has at least
const LOT_DEEP := 17.4
const DEEPEST := 56.0 ## so far from the water the sand is looked for
const EACH_TOWER := 125.0

var build: RefCounted
var isl: I
var coast: PackedFloat32Array
var kept: Array[Array] = [] ## what nothing else may be built on: middle, half of it, which way its x goes


func _init(p_build: RefCounted) -> void:
	build = p_build
	isl = build.isl
	coast = build.lay.land.coast
	var found := _lots()
	found.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	var taken: Array[Vector2] = []
	for c: Array in found:
		if taken.size() >= MANY:
			break
		var at: Vector2 = c[1]
		if taken.any(func(p: Vector2) -> bool: return p.distance_to(at) < APART):
			continue
		if _open(c):
			taken.append(at)
	print("  %d public beaches, out of %d places for a lot: %s" % [isl.beaches.size(), found.size(), ", ".join(isl.beaches.map(func(b: Array) -> String: return "%s (%d, %d) %d m" % [b[0], b[1], b[2], b[5].size() / 5 * STEP]))])


func sea(p: Vector2) -> float:
	return build.shore.at(coast, p.x, p.y)


## Which way the land is.
func inland(p: Vector2) -> Vector2:
	const D := 3.0
	return Vector2(sea(p + Vector2(D, 0)) - sea(p - Vector2(D, 0)), sea(p + Vector2(0, D)) - sea(p - Vector2(0, D))).normalized()


## Places for a parking lot: [how good, middle, which way from the street, half of its length, the water].
func _lots() -> Array[Array]:
	var out: Array[Array] = []
	for e in isl.edge_a.size():
		var cls := isl.edge_cls[e]
		if cls not in [I.AVENUE, I.STREET, I.LANE, I.RURAL]:
			continue
		var l: float = build._long(e)
		if l < 60.0:
			continue
		var s := 24.0
		while s < l - 12.0:
			var at: Array = build._place(e, s)
			s += 8.0
			var p: Vector2 = at[0]
			if at[2] or sea(p) > 130.0 or sea(p) < 20.0:
				continue
			var t: Vector2 = at[1]
			for side: float in [-1.0, 1.0]:
				var n := Vector2(-t.y, t.x) * side
				var best: Array = []
				for hx: float in [30.0, 25.0, 20.0, 15.0]:
					var mid := p + n * (I.ROAD_HALF[cls] + I.ROAD_WALK[cls] + 0.5 + LOT_DEEP * 0.5)
					var d := sea(mid)
					if d < 34.0 or d > 96.0 or not _level(mid, n, hx):
						continue
					var w := _water(mid)
					if w == Vector2.INF:
						continue
					best = [hx * 1.2 - d * 0.35, mid, n, hx, w]
					break
				if best.is_empty():
					continue
				var line := _line_of_sand(best[4])
				var many := line.size() / 5
				if many * STEP < SHORTEST:
					continue
				var deep := 0.0
				for k in many:
					deep += line[k * 5 + 4] / many
				best[0] += minf(many * STEP, LONG * 2.0) * 0.14 + deep * 0.9
				best.append(line)
				out.append(best)
	return out


## The lot has to lie on dry and nearly level ground, and nothing else may be there.
func _level(mid: Vector2, n: Vector2, hx: float) -> bool:
	var ax := Vector2(n.y, -n.x)
	var hz := LOT_DEEP * 0.5
	if not build.fits(mid.x, mid.y, hx, hz, ax, 1.5, 0.15):
		return false
	var l: Vector2 = build.lie(mid.x, mid.y, hx, hz, ax)
	return l.y - l.x < 0.055 * (hx + hz) * 2.0 and l.x > I.WATER_Y + 1.5


## Down to the water from there, or INF if that is no beach.
func _water(p: Vector2) -> Vector2:
	for k in 60:
		var d := sea(p)
		if absf(d) < 0.3:
			return p
		p -= inland(p) * clampf(d, -6.0, 6.0) * 0.8
	return Vector2.INF


## The sand to both sides of a place at the water, every 4 m: where, which way the land is, and how deep it is.
func _line_of_sand(w: Vector2) -> PackedFloat32Array:
	var ways: Array[PackedFloat32Array] = []
	for side: float in [-1.0, 1.0]:
		var one := PackedFloat32Array()
		var p := w
		var straight := inland(w)
		for k in int(LONG / STEP):
			var n := inland(p)
			if n.dot(straight) < 0.25: # round a point, or into the mouth of a river
				break
			var deep := _deep(p, n)
			if deep < 20.0:
				break
			if side < 0.0 or k > 0:
				one.append_array(PackedFloat32Array([p.x, p.y, n.x, n.y, deep]))
			p += Vector2(-n.y, n.x) * side * STEP
			p -= inland(p) * sea(p)
		ways.append(one)
	var out := PackedFloat32Array()
	for k in range(ways[0].size() / 5 - 1, -1, -1):
		out.append_array(ways[0].slice(k * 5, k * 5 + 5))
	out.append_array(ways[1])
	return out


## How many metres of sand there are from the water up; 0 where a wall, a pier or a river is.
func _deep(p: Vector2, n: Vector2) -> float:
	var wall: Vector3 = build.lay.quays.at(p)
	if wall != Vector3.INF and wall.z > 0.0 and wall.x < 70.0 or isl.by_river(p.x, p.y, 14.0) or isl.road_room(p.x, p.y) < 6.0:
		return 0.0
	var d := 2.0
	while d < DEEPEST:
		var q := p + n * d
		if d > 8.0 and isl.use_at(q.x, q.y) != I.BEACH or isl.road_room(q.x, q.y) < 1.5 or isl.by_river(q.x, q.y, 6.0) or isl.in_something(q.x, q.y, 0.5):
			break
		d += 2.0
	return d


## Puts it all there. False if it turns out that cars have no way in.
func _open(c: Array) -> bool:
	var mid: Vector2 = c[1]
	var n: Vector2 = c[2]
	var hx: float = c[3]
	var line: PackedFloat32Array = c[5]
	var ax := Vector2(n.y, -n.x)
	var l: Vector2 = build.lie(mid.x, mid.y, hx, LOT_DEEP * 0.5, ax)
	var o: int = build.add(I.OB_BEACH, mid.x, mid.y, hx, LOT_DEEP * 0.5, ax, l.x - 0.3, l.y + 0.3, Sands.LOT)
	var lot := CarPark.of(isl, o)
	if lot == null or lot.bays.size() < 10 or lot.gates.is_empty():
		build._undo()
		return false
	kept.append([mid, Vector2(hx, LOT_DEEP * 0.5 + 3.0), ax])
	var many := line.size() / 5
	var middle := Vector2(line[many / 2 * 5], line[many / 2 * 5 + 1])
	var name_ := _name(middle)
	var reach := 0.0
	for k in many:
		reach = maxf(reach, Vector2(line[k * 5], line[k * 5 + 1]).distance_to(middle))
	isl.beaches.append([name_, middle.x, middle.y, reach + 40.0, o, line])
	_house(c, n, ax, hx)
	_towers(line, c[4])
	# Palms in a row at both ends of the lot and behind it.
	for side: float in [-1.0, 1.0]:
		for k in 3:
			build._tree(mid + ax * side * (hx + 2.2) + n * (k - 1) * 6.5, I.T_PALM, 0.6)
	var k := -hx + 4.0
	while k < hx - 2.0:
		build._tree(mid + ax * k + n * (LOT_DEEP * 0.5 + 1.8), I.T_PALM, 0.6)
		k += 9.5
	return true


func _name(p: Vector2) -> String:
	var best := ""
	var least := 1e9
	var all: Array = []
	for d in build.lay.districts:
		all.append([d[0], d[1]])
	for b in isl.names:
		all.append([b[0], Vector2(b[1], b[2])])
	for a: Array in all:
		var d: float = p.distance_to(a[1])
		if d < least:
			least = d
			best = a[0]
	return best + ("" if best.ends_with("Beach") else " Beach")


## Whether nothing is in the way of a box there, and it is dry.
func _clear(p: Vector2, hx: float, hz: float, ax: Vector2, least: float, room := 0.8) -> bool:
	for q: Vector2 in build._rim(p.x, p.y, hx, hz, ax):
		if sea(q) < least or isl.road_room(q.x, q.y) < room or isl.by_river(q.x, q.y, 3.0) or isl.in_something(q.x, q.y, room):
			return false
		if in_kept(q, 0.4):
			return false
	return not isl.in_something(p.x, p.y, room)


func in_kept(q: Vector2, more: float) -> bool:
	for b in kept:
		var d: Vector2 = q - b[0]
		if absf(d.dot(b[2])) < b[1].x + more and absf((b[2] as Vector2).cross(d)) < b[1].y + more:
			return true
	return false


## The restrooms, between the lot and the sand.
func _house(c: Array, n: Vector2, ax: Vector2, hx: float) -> void:
	var mid: Vector2 = c[1]
	const HX := 5.2
	const HZ := 2.7
	var best := Vector2.INF
	var best_ax := ax
	var least := 1e9
	for way: Vector2 in [n, ax, -ax]:
		var along := Vector2(-way.y, way.x)
		for off: float in [5.5, 7.5, 10.0, 13.0]:
			for s: float in [0.0, -8.0, 8.0, -16.0, 16.0]:
				var out := (LOT_DEEP * 0.5 if way == n else hx) + off
				var p := mid + way * out + along * s
				var turned := Vector2(-inland(p).y, inland(p).x)
				var d := sea(p)
				if d + off * 2.0 < least and _clear(p, HX, HZ, turned, 24.0):
					var l: Vector2 = build.lie(p.x, p.y, HX, HZ, turned)
					if l.y - l.x < 1.3:
						least = d + off * 2.0
						best = p
						best_ax = turned
	if best == Vector2.INF:
		return
	var l: Vector2 = build.lie(best.x, best.y, HX, HZ, best_ax)
	build.add(I.OB_BEACH, best.x, best.y, HX, HZ, best_ax, l.x - 0.6, l.y + 0.1 + 3.0, build.look_of(Sands.RESTROOMS, 0, hash(Vector2i(best)) & 63, 0))


## Lifeguards stand every 125 m, the first one straight down from the lot.
func _towers(line: PackedFloat32Array, from: Vector2) -> void:
	var many := line.size() / 5
	var first := 0
	for k in many:
		if Vector2(line[k * 5], line[k * 5 + 1]).distance_to(from) < Vector2(line[first * 5], line[first * 5 + 1]).distance_to(from):
			first = k
	var each := int(EACH_TOWER / STEP)
	var number := 1
	for k in range(first % each, many, each):
		for slip: int in [0, 2, -2, 4, -4]:
			var q := clampi(k + slip, 1, many - 2)
			var p := Vector2(line[q * 5], line[q * 5 + 1])
			var n := Vector2(line[q * 5 + 2], line[q * 5 + 3])
			if line[q * 5 + 4] > 30.0 and _tower(p + n * clampf(line[q * 5 + 4] * 0.42, 15.0, 21.0), n, number):
				number += 1
				break


## One of their towers: a deck on four legs with a cabin on it, railings, and a way up from behind.
func _tower(p: Vector2, n: Vector2, number: int) -> bool:
	const HALF := Sands.DECK_HALF
	var ax := Vector2(-n.y, n.x) # its x runs along the water, its z away from it
	if ax.cross(n) < 0.0:
		ax = -ax
	var long := 6.6
	if not _clear(p + n * (long * 0.5), HALF + 0.6, HALF + long * 0.5 + 1.0, ax, 9.0, 1.0):
		return false
	var ground: float = isl.land_y(p.x, p.y)
	var top := ground + Sands.DECK_HIGH
	build.add(I.OB_DOCK, p.x, p.y, HALF, HALF, ax, top - 0.16, top, Sands.DECK)
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			var q := p + ax * x * (HALF - 0.3) + n * z * (HALF - 0.3)
			build.add(I.OB_BEACH, q.x, q.y, 0.09, 0.09, ax, isl.land_y(q.x, q.y) - 0.5, top - 0.16, Sands.LEG)
	var cabin := p + n * 0.55
	build.add(I.OB_BEACH, cabin.x, cabin.y, 1.2, 1.15, ax, top, top + 2.3, build.look_of(Sands.CABIN, number, isl.beaches.size(), 0))
	for x: float in [-1.0, 1.0]:
		var q := p + ax * x * (HALF - 0.04)
		build.add(I.OB_BEACH, q.x, q.y, 0.04, HALF, ax, top, top + 1.0, Sands.RAILING)
	var ahead := p - n * (HALF - 0.04)
	build.add(I.OB_BEACH, ahead.x, ahead.y, HALF, 0.04, ax, top, top + 1.0, Sands.RAILING)
	for x: float in [-1.0, 1.0]: # behind, to both sides of the way up
		var q := p + ax * x * (HALF + 0.75) * 0.5 + n * (HALF - 0.04)
		build.add(I.OB_BEACH, q.x, q.y, (HALF - 0.75) * 0.5, 0.04, ax, top, top + 1.0, Sands.RAILING)
	var foot := p + n * (HALF + long)
	build._line(I.OB_JUMP, (foot + p + n * HALF) * 0.5, long, 0.75, -n, isl.land_y(foot.x, foot.y) + 0.02, top, 0.3, 0.0, Sands.WOODEN)
	return true
