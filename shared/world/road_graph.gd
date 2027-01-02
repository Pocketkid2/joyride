class_name RoadGraph
extends RefCounted
## Lanes, the turns between them, traffic lights, pavements and parking spaces.
## Traffic, police and the self-playing test client all find their way with it.
##
## There are too many roads to work all of that out at the start, so everything about
## a road or a crossing is made when somebody first comes near it.

const PITCH := 4.0 ## points along a lane are this far apart
const GREEN := 9 * 60
const YELLOW := 2 * 60
const CYCLE := 2 * (GREEN + YELLOW)
const SQUARE := 64.0
const NOSE := 2.4 ## how far a car reaches ahead of its middle
const NARROW := 2.6 ## metres between the middles of two ways, less than which two cars do not pass each other

## By class of road, see Island: how far from the middle its lanes are, how fast one
## goes there in m/s, and who gives way to whom.
const LANES: Array[Array] = [[-1.85, 1.85], [0.0], [1.9, 5.3], [1.9], [1.55], [2.1], [1.3], []]
const LIMIT: Array[float] = [27.0, 14.0, 15.0, 11.0, 9.0, 17.0, 8.0, 5.0]
const RANK: Array[int] = [5, 1, 4, 3, 2, 3, 0, 0]
const ONE_WAY: Array[bool] = [true, true, false, false, false, false, false, false]


class Lane:
	var id := 0
	var pts := PackedVector3Array()
	var length := 0.0
	var step := 1.0
	var edge := -1
	var dir := 1 ## 1 from the first to the last point of its road, -1 the other way
	var rank := 0 ## 0 the one nearest to the middle
	var from_node := -1
	var to_node := -1
	var limit := 10.0
	var phase := 0 ## which of the two halves of a crossing's lights it goes by
	var turn := -1 ## for a way across a crossing: 0 straight on, 1 right, 2 left, 3 back
	var gives_way := false ## a way across, for somebody on a lesser road
	var foes: Array[Lane] = [] ## ways across that would touch this one
	var source: Lane = null ## the lane a way across comes from
	var next: Array[Lane] = []
	var stop := 0.6 ## of a lane: how far before its end one waits, so as to be in nobody's way there
	var parts := 6.0 ## of a lane: how far along the ways that begin at its end are out of each other's way
	var joined := false
	var cars: Array = [] ## on the server: who is in it, the first in front
	var claims: Array = [] ## and of a way across, whose it is until they have left the crossing behind
	var over: Array[Array] = [] ## the lanes it leads over, where they begin close to the middle of it: [Lane, how far along]

	func place(s: float) -> Vector3:
		var f := clampf(s / step, 0.0, pts.size() - 1.001)
		var i := int(f)
		return pts[i].lerp(pts[i + 1], f - i)

	func heading(s: float) -> float:
		var i := int(clampf(s / step, 0.0, pts.size() - 1.001))
		var f := clampf(s / step, 0.0, pts.size() - 1.001) - i
		var d := (pts[i + 1] - pts[i]).normalized()
		if i + 2 < pts.size() and f > 0.5:
			d = d.lerp((pts[i + 2] - pts[i + 1]).normalized(), f - 0.5)
		elif i > 0 and f <= 0.5:
			d = d.lerp((pts[i] - pts[i - 1]).normalized(), 0.5 - f)
		return atan2(-d.x, -d.z)

	## The place on it nearest to another, looked for from `s` on: how far along.
	func follow(p: Vector3, s: float) -> float:
		var best := 1e9
		var out := s
		for i in range(maxi(int(s / step) - 1, 0), mini(int(s / step) + 5, pts.size() - 1)):
			var a := pts[i]
			var d := pts[i + 1] - a
			var t := clampf(((p.x - a.x) * d.x + (p.z - a.z) * d.z) / maxf(d.x * d.x + d.z * d.z, 0.001), 0.0, 1.0)
			var q := Vector2(p.x - a.x - d.x * t, p.z - a.z - d.z * t).length_squared()
			if q < best:
				best = q
				out = (i + t) * step
		return out

	## How sharp the bend is here: one over its radius.
	func bend(s: float) -> float:
		var i := clampi(int(s / step), 0, pts.size() - 1)
		if i < 1 or i > pts.size() - 2:
			return 0.0
		var a := pts[i] - pts[i - 1]
		var b := pts[i + 1] - pts[i]
		return absf(Vector2(a.x, a.z).angle_to(Vector2(b.x, b.z))) / step


## Finds the quickest way over the crossings.
class Finder:
	extends AStar2D
	var cost := {}

	func _compute_cost(a: int, b: int) -> float:
		return cost.get(a << 16 | b, 1e9)


var plan: Island
var _lanes := {} ## edge -> its lanes
var _made: Array[Lane] = [] ## everything there is, for forget()
var _ways := {} ## node -> the ways across it
var _at_node: Array[PackedInt32Array] = [] ## node -> the edges that meet there
var _near := {} ## square of 64 m -> edges
var _long := PackedFloat32Array() ## how long the edges are
var _finder := Finder.new()
var _steps := {} ## from one crossing to the next: by which road, see way()
var _back := {} ## [node, edge] -> how far before a crossing its road ends
var _spots := {}


func _init(p_plan: Island) -> void:
	plan = p_plan
	_at_node.resize(plan.node_x.size())
	for n in plan.node_x.size():
		_finder.add_point(n, Vector2(plan.node_x[n], plan.node_z[n]))
	for e in plan.edge_a.size():
		_at_node[plan.edge_a[e]].append(e)
		_at_node[plan.edge_b[e]].append(e)
		var l := 0.0
		var last := Vector2i(1 << 20, 0)
		for p in range(plan.edge_first[e], plan.edge_first[e + 1]):
			if p > plan.edge_first[e]:
				l += Vector2(plan.pt_x[p] - plan.pt_x[p - 1], plan.pt_z[p] - plan.pt_z[p - 1]).length()
			var c := Vector2i(floori(plan.pt_x[p] / SQUARE), floori(plan.pt_z[p] / SQUARE))
			if c != last:
				if not _near.has(c):
					_near[c] = PackedInt32Array()
				if not _near[c].has(e):
					_near[c].append(e)
				last = c
		_long.append(l)
		var cls := plan.edge_cls[e]
		if cls == Island.PIER:
			continue
		# As if it were a highway: so a straight line is never dearer than a road.
		var cost := l * dearness(e)
		for way: Array in ([[plan.edge_a[e], plan.edge_b[e]]] if ONE_WAY[cls] else [[plan.edge_a[e], plan.edge_b[e]], [plan.edge_b[e], plan.edge_a[e]]]):
			if way[0] != way[1]:
				_finder.connect_points(way[0], way[1], false)
				var key: int = way[0] << 16 | way[1]
				if cost < _finder.cost.get(key, 1e9):
					_finder.cost[key] = cost
					_steps[key] = e * 2 + int(way[0] != plan.edge_a[e] or way[1] != plan.edge_b[e])


## Lanes point at each other in circles, which nothing would ever clear up.
func forget() -> void:
	for l in _made:
		l.next.clear()
		l.cars.clear()
		l.claims.clear()
		l.foes.clear()
		l.source = null
	_made.clear()
	_lanes.clear()
	_ways.clear()


func node_pos(n: int) -> Vector3:
	return Vector3(plan.node_x[n], plan.node_y[n], plan.node_z[n])


## The roads that pass near a place.
func edges_near(p: Vector3) -> PackedInt32Array:
	return _near.get(Vector2i(floori(p.x / SQUARE), floori(p.z / SQUARE)), PackedInt32Array())


func edges_in(square: Vector2i) -> PackedInt32Array:
	return _near.get(square, PackedInt32Array())


## Lanes that pass near a place.
func near(p: Vector3) -> Array[Lane]:
	var out: Array[Lane] = []
	for e in edges_near(p):
		out.append_array(lanes_of(e))
	return out


## 0 green, 1 yellow, 2 red, for whoever comes in that half of the lights. Worked out
## from the tick, so it never has to be sent.
static func light(node: int, phase: int, tick: int) -> int:
	var t := posmod(tick + node * 397 + phase * (GREEN + YELLOW), CYCLE)
	return 0 if t < GREEN else (1 if t < GREEN + YELLOW else 2)


func has_light(n: int) -> bool:
	return plan.node_flags[n] & 1 != 0


func ways_at(n: int) -> int:
	return _at_node[n].size()


func edges_at(n: int) -> PackedInt32Array:
	return _at_node[n]


# ------------------------------------------------------------ where one is

## The road nearest to a place, and how far along it that is: [edge, metres, distance].
## Bridges count by their height.
func road_near(p: Vector3) -> Array:
	var best := 1e9
	var edge := -1
	var where := 0.0
	var mid := Vector2i(floori(p.x / SQUARE), floori(p.z / SQUARE))
	for r in 14:
		if edge >= 0 and best < (r - 1) * SQUARE * (r - 1) * SQUARE:
			break
		for dx in range(-r, r + 1):
			for dz in range(-r, r + 1):
				if maxi(absi(dx), absi(dz)) != r:
					continue
				for e: int in _near.get(mid + Vector2i(dx, dz), PackedInt32Array()):
					var s := 0.0
					if plan.edge_cls[e] == Island.PIER:
						continue
					for k in range(plan.edge_first[e], plan.edge_first[e + 1] - 1):
						var ax := plan.pt_x[k]
						var az := plan.pt_z[k]
						var vx := plan.pt_x[k + 1] - ax
						var vz := plan.pt_z[k + 1] - az
						var ll := vx * vx + vz * vz
						var t := clampf(((p.x - ax) * vx + (p.z - az) * vz) / maxf(ll, 0.01), 0.0, 1.0)
						var ox := p.x - ax - vx * t
						var oz := p.z - az - vz * t
						var oy := maxf(absf(p.y - lerpf(plan.pt_y[k], plan.pt_y[k + 1], t)) - 1.5, 0.0) * 3.0
						var d := ox * ox + oz * oz + oy * oy
						if d < best:
							best = d
							edge = e
							where = s + sqrt(ll) * t
						s += sqrt(ll)
	return [edge, where, sqrt(best)]


## About how long it takes to drive from one place to another, in seconds.
func time_between(a: Vector3, b: Vector3) -> float:
	var sum := 0.0
	for step in way(a, INF, b):
		sum += _long[step >> 1] / LIMIT[plan.edge_cls[step >> 1]] + 3.0
	return sum


## The lane one is in, or should be in, going a certain way.
func closest_lane(p: Vector3, yaw := INF) -> Lane:
	var at := road_near(p)
	if at[0] < 0:
		return null
	var best: Lane = null
	var least := 1e9
	for l in lanes_of(at[0]):
		var s := lane_s(l, at[1])
		var d := l.place(s).distance_to(p)
		if yaw != INF:
			d += 3.0 * absf(angle_difference(l.heading(s), yaw))
		if d < least:
			least = d
			best = l
	return best


## How far along a lane one is after so many metres of its road.
func lane_s(l: Lane, s: float) -> float:
	var from := _start(l.edge, l.from_node) if l.dir == 1 else _long[l.edge] - _start(l.edge, l.from_node)
	return clampf((s - from) * l.dir, 0.0, l.length)


# ------------------------------------------------------------ finding a way

## The crossings on the way from one to another, both included.
func route(from: int, to: int) -> PackedInt32Array:
	return PackedInt32Array(Array(_finder.get_id_path(from, to)))


## The way from where a car is to a place, as steps: a road * 2, plus 1 if it is driven
## from its last point to its first. The last one leads past the place.
func way(p: Vector3, yaw: float, goal: Vector3) -> PackedInt32Array:
	var out := PackedInt32Array()
	var to := road_near(goal)
	var here := closest_lane(p, yaw)
	if to[0] < 0 or here == null:
		return out
	var both := not ONE_WAY[plan.edge_cls[here.edge]]
	var on := here.edge * 2 + int(here.dir < 0)
	if here.edge == to[0]:
		var past: float = (to[1] - road_near(p)[1]) * here.dir
		if past > -4.0:
			return PackedInt32Array([on])
		if both and past > -200.0: # turn round in the road
			return PackedInt32Array([on ^ 1])
	var least := 1e9
	var best := PackedInt32Array()
	var first := on
	var last := 0
	for turned in 2:
		if turned == 1 and not both:
			break
		var from := here.to_node if turned == 0 else here.from_node
		for back in 2:
			if back == 1 and ONE_WAY[plan.edge_cls[to[0]]]:
				break
			var path := route(from, plan.edge_b[to[0]] if back == 1 else plan.edge_a[to[0]])
			if path.is_empty():
				continue
			var cost: float = (_long[to[0]] - to[1] if back == 1 else to[1]) * dearness(to[0]) + turned * 70.0
			for k in path.size() - 1:
				cost += _finder.cost[path[k] << 16 | path[k + 1]]
			if path.size() > 1 and _steps[path[0] << 16 | path[1]] >> 1 == here.edge and ways_at(path[0]) > 1:
				cost += 300.0
			if cost < least:
				least = cost
				best = path
				first = on ^ turned
				last = to[0] * 2 + back
	if least > 1e8:
		return out
	out.append(first)
	for k in best.size() - 1:
		out.append(_steps[best[k] << 16 | best[k + 1]])
	if out[out.size() - 1] != last:
		out.append(last)
	return out


## The road on from one step, straight ahead wherever there is a choice, for so many metres.
## It stays on the kind of road it is on if it can: on the freeway it passes the exits.
func straight_on(step: int, far: float) -> PackedInt32Array:
	var out := PackedInt32Array([step])
	while far > 0.0 and out.size() < 200:
		var e := step >> 1
		var n := node_to(step)
		var ahead := -leaves(n, e)
		var best := -1
		var least := 2.0 # further round than that is back
		for o in _at_node[n]:
			var next := o * 2 + int(plan.edge_a[o] != n)
			if o == e or ONE_WAY[plan.edge_cls[o]] and next & 1 or plan.edge_cls[o] == Island.PIER:
				continue
			var off := absf(ahead.angle_to(leaves(n, o)))
			if plan.edge_cls[o] != plan.edge_cls[e]:
				off += 0.25
			if off < least:
				least = off
				best = next
		if best < 0 or out.has(best):
			break
		out.append(best)
		step = best
		far -= _long[best >> 1]
	return out


## How much dearer a metre of this road is than one of the highway.
func dearness(e: int) -> float:
	return LIMIT[Island.HIGHWAY] / LIMIT[plan.edge_cls[e]]


func lane_of(step: int) -> Lane:
	var all := lanes_of(step >> 1)
	return all[all.size() / 2 if step & 1 else 0]


func node_to(step: int) -> int:
	return plan.edge_a[step >> 1] if step & 1 else plan.edge_b[step >> 1]


# ------------------------------------------------------------ pavements
# A pavement is one side of a road. Its two ends are known by one number: road * 4,
# plus 2 for the end at its last point, plus 1 for the side to the right of the way
# from its first point to its last.

func has_pavement(e: int) -> bool:
	return Island.ROAD_WALK[plan.edge_cls[e]] > 0.0


## How far from the middle of a road people walk. Trees, lamps and grass have the half of a
## wide pavement that lies at the kerb.
func _off(e: int, side: int) -> float:
	var cls := plan.edge_cls[e]
	var walk: float = Island.ROAD_WALK[cls]
	return (Island.ROAD_HALF[cls] + walk * (0.56 if walk < 2.4 else 0.74)) * (1.0 if side == 1 else -1.0)


## The way along a road's middle at some metres: the place and the direction.
func middle(e: int, s: float) -> Array:
	var last := plan.edge_first[e + 1] - 2
	for k in range(plan.edge_first[e], last + 1):
		var a := Vector2(plan.pt_x[k], plan.pt_z[k])
		var d := Vector2(plan.pt_x[k + 1], plan.pt_z[k + 1]) - a
		var l := d.length()
		if s <= l or k == last:
			var t := clampf(s / maxf(l, 0.001), 0.0, 1.0)
			return [a + d * t, d / maxf(l, 0.001), lerpf(plan.pt_y[k], plan.pt_y[k + 1], t)]
		s -= l
	return []


## Where on the pavement one is.
func pavement(e: int, side: int, s: float) -> Vector3:
	var m := middle(e, s)
	var p: Vector2 = m[0] + Vector2(-m[1].y, m[1].x) * _off(e, side)
	return Vector3(p.x, plan.ground(p.x, p.y, m[2] + 1.0).x, p.y)


## Where a pavement ends, in metres along its road.
func end_s(c: int) -> float:
	var e := c >> 2
	var n := plan.edge_b[e] if c & 2 else plan.edge_a[e]
	var back := minf(_setback(n, e) + 1.6, _long[e] * 0.45)
	return _long[e] - back if c & 2 else back


func corner_pos(c: int) -> Vector3:
	return pavement(c >> 2, c & 1, end_s(c))


## The ends of pavements one can walk to from this one. `phases` gets the half of the
## lights to wait for where a road has to be crossed, and -1 elsewhere.
func walks(c: int, phases: PackedInt32Array) -> PackedInt32Array:
	var out := PackedInt32Array([c ^ 2])
	phases.clear()
	phases.append(-1)
	var e := c >> 2
	var n := plan.edge_b[e] if c & 2 else plan.edge_a[e]
	out.append(c ^ 1) # over to the other side
	phases.append(phase_of(n, e))
	# Round the corner: the next road that way.
	var mine := leaves(n, e)
	# Looking away from the crossing, is this pavement to the right?
	var right := (c & 1 == 1) == (c & 2 == 0)
	var best := -1
	var least := 1e9
	for f in _at_node[n]:
		if f == e:
			continue
		var turn := fposmod(mine.angle_to(leaves(n, f)) * (1.0 if right else -1.0), TAU)
		if turn < least:
			least = turn
			best = f
	if best >= 0 and has_pavement(best):
		var at_last := plan.edge_b[best] == n
		# On that road it is the other hand's side.
		out.append(best << 2 | (2 if at_last else 0) | int((not right) == (not at_last)))
		phases.append(-1)
	return out


# ------------------------------------------------------------ building it

## Which way a road leaves a crossing.
func leaves(n: int, e: int) -> Vector2:
	var a := plan.edge_first[e]
	var b := plan.edge_first[e + 1] - 1
	var from := a if plan.edge_a[e] == n else b
	var step := 1 if from == a else -1
	var p := Vector2(plan.pt_x[from], plan.pt_z[from])
	var k := from + step
	while (k + step - a) * (b - k - step) >= 0 and k + step >= a and k + step <= b and Vector2(plan.pt_x[k], plan.pt_z[k]).distance_to(p) < 12.0:
		k += step
	return (Vector2(plan.pt_x[k], plan.pt_z[k]) - p).normalized()


## How far from the middle of a crossing the others' roadways reach into this one.
func _setback(n: int, e: int) -> float:
	var key := n << 14 | e
	if _back.has(key):
		return _back[key]
	var mine := leaves(n, e)
	var half: float = Island.ROAD_HALF[plan.edge_cls[e]]
	var out := 0.0
	if _at_node[n].size() == 1:
		out = 2.0
	elif _at_node[n].size() > 2:
		for f in _at_node[n]:
			if f == e:
				continue
			# Between the freeway and a ramp one changes lanes, and that takes a while.
			if plan.edge_cls[e] == Island.RAMP and plan.edge_cls[f] == Island.HIGHWAY:
				out = Gore.TAPER + 4.0
				break
			if plan.edge_cls[e] == Island.HIGHWAY and plan.edge_cls[f] == Island.RAMP:
				out = maxf(out, 4.0)
				continue
			var d := leaves(n, f)
			var c := mine.dot(d)
			var s := absf(mine.cross(d))
			if c < -0.92:
				continue
			out = maxf(out, clampf((Island.ROAD_HALF[plan.edge_cls[f]] + half * c) / maxf(s, 0.3), 2.0, 26.0))
		if plan.edge_cls[e] > Island.RAMP:
			out = _round_bends(n, e, out)
	_back[key] = out
	return out


## Where roads bend close to a crossing it reaches further or less far than two straight ones
## would. And one does not walk across in the middle of a bend, but behind it.
func _round_bends(n: int, e: int, out: float) -> float:
	var mine := _first_points(n, e)
	var others: Array[PackedVector2Array] = []
	var halves := PackedFloat32Array()
	var straight := mine.size() < 3
	for f in _at_node[n]:
		if f != e and plan.edge_cls[f] != Island.PIER:
			others.append(_first_points(n, f))
			halves.append(Island.ROAD_HALF[plan.edge_cls[f]] - 0.05)
			straight = straight and others[-1].size() < 3
	if straight:
		return out
	var half: float = Island.ROAD_HALF[plan.edge_cls[e]]
	var most := _long[e] * 0.45
	var last := 0.0
	var s := 0.25
	var gone := 0.0
	for k in mine.size() - 1:
		var way := (mine[k + 1] - mine[k]).normalized()
		var long := mine[k].distance_to(mine[k + 1])
		while s < gone + long and s < last + 14.0:
			var mid := mine[k] + way * (s - gone)
			for side: float in [-half, half]:
				var p := mid + Vector2(-way.y, way.x) * side
				for o in others.size():
					for m in others[o].size() - 1:
						if Geometry2D.get_closest_point_to_segment(p, others[o][m], others[o][m + 1]).distance_to(p) < halves[o]:
							last = s
							break
			s += 0.25
		gone += long
	out = clampf(last, 2.0, maxf(most, 2.0))
	gone = 0.0
	var limit := minf(out + 9.0, most)
	for k in range(1, mine.size() - 1):
		gone += mine[k - 1].distance_to(mine[k])
		var turn := absf((mine[k] - mine[k - 1]).angle_to(mine[k + 1] - mine[k]))
		var inside := half * tan(turn * 0.5) # so far before and after it the inner side of the bend is missing
		if turn > 0.07 and gone + inside > out - 0.1 and gone - inside < out + 4.3 and gone + inside < limit:
			out = maxf(gone + inside + 0.1, out)
	return out


## The points of a road from a crossing on, some 50 m of it: only its two ends if it is straight.
func _first_points(n: int, e: int) -> PackedVector2Array:
	var from := plan.edge_first[e]
	var to := plan.edge_first[e + 1] - 1
	var step := 1 if plan.edge_a[e] == n else -1
	var p := from if step == 1 else to
	var out := PackedVector2Array([Vector2(plan.pt_x[p], plan.pt_z[p])])
	var gone := 0.0
	while gone < 50.0 and p + step >= from and p + step <= to:
		p += step
		var q := Vector2(plan.pt_x[p], plan.pt_z[p])
		gone += out[-1].distance_to(q)
		if out.size() > 1 and (out[-1] - out[-2]).normalized().dot((q - out[-1]).normalized()) > 0.9995:
			out[-1] = q
		else:
			out.append(q)
	return out


func _start(e: int, n: int) -> float:
	return minf(_setback(n, e) + (1.5 if _at_node[n].size() > 2 else 0.0), _long[e] * 0.4)


func _stop(e: int, n: int) -> float:
	return minf(_setback(n, e) + (4.2 if _at_node[n].size() > 2 else 0.0), _long[e] * 0.4)


## Crossings have two halves of their lights: the main road, and whatever crosses it.
func phase_of(n: int, e: int) -> int:
	var main := _at_node[n][0]
	for f in _at_node[n]:
		if RANK[plan.edge_cls[f]] > RANK[plan.edge_cls[main]]:
			main = f
	return 0 if absf(leaves(n, main).cross(leaves(n, e))) < 0.7 else 1


func lanes_of(e: int) -> Array[Lane]:
	if _lanes.has(e):
		return _lanes[e]
	var out: Array[Lane] = []
	var cls := plan.edge_cls[e]
	var a := plan.edge_a[e]
	var b := plan.edge_b[e]
	for dir: int in ([1] if ONE_WAY[cls] else [1, -1]):
		var from := a if dir == 1 else b
		var to := b if dir == 1 else a
		var s0 := _start(e, from)
		var s1 := _long[e] - _stop(e, to)
		var offs: Array = LANES[cls]
		for rank in offs.size():
			var l := Lane.new()
			var n := maxi(roundi((s1 - s0) / PITCH), 2)
			for k in n + 1:
				var s := lerpf(s0, s1, float(k) / n)
				var m := middle(e, s if dir == 1 else _long[e] - s)
				var right := Vector2(-m[1].y, m[1].x) * float(dir)
				var p: Vector2 = m[0] + right * float(offs[rank])
				l.pts.append(Vector3(p.x, plan.ground(p.x, p.y, m[2] + 0.8).x, p.y))
			for k in n:
				l.length += l.pts[k].distance_to(l.pts[k + 1])
			l.step = l.length / n
			l.edge = e
			l.dir = dir
			l.rank = rank
			l.from_node = from
			l.to_node = to
			l.limit = LIMIT[cls]
			l.phase = phase_of(to, e)
			l.id = _made.size()
			_made.append(l)
			out.append(l)
	_lanes[e] = out
	return out


## The lanes and ways that follow after one, made when they are first asked for.
## Whether a way across turns so far round that a long car hardly gets through: two streets
## that meet at a point. There is always another way, and that is the one they take.
static func folds(w: Lane) -> bool:
	return w.turn > 0 and w.turn < 3 and absf(angle_difference(w.heading(0.0), w.heading(w.length))) > 2.5


func next_of(l: Lane) -> Array[Lane]:
	if not l.joined and l.turn < 0:
		across(l.to_node)
	return l.next


## Every way across a crossing.
func across(n: int) -> Array[Lane]:
	if _ways.has(n):
		return _ways[n]
	var out: Array[Lane] = []
	_ways[n] = out
	var arrive: Array[Lane] = []
	var leave: Array[Lane] = []
	for e in _at_node[n]:
		for l in lanes_of(e):
			if l.to_node == n:
				arrive.append(l)
			if l.from_node == n:
				leave.append(l)
	for a in arrive:
		a.joined = true
		for w in _turns(a, leave):
			out.append(w)
		for w in a.next:
			for v in a.next:
				while w != v and a.parts < minf(w.length, v.length) and w.place(a.parts).distance_squared_to(v.place(a.parts)) < NARROW * NARROW:
					a.parts += 1.0
	for w in out:
		for b in leave:
			var upto := _swept(w, b) if b != w.next[0] else 0.0
			if upto > 0.0:
				w.over.append([b, upto])
	for w in out:
		for v in out:
			var beside := w.source.edge == v.source.edge and w.turn > 0 and v.turn == w.turn # two next to each other in a turn need more room than there is
			if w.source != v.source and (beside or _touch(w.pts, v.pts) or _touch(w.pts, _begins(v.next[0])) or _touch(v.pts, _begins(w.next[0])) or _leads_over(w, v.next[0]) or _leads_over(v, w.next[0])):
				w.foes.append(v)
				if RANK[plan.edge_cls[v.source.edge]] > RANK[plan.edge_cls[w.source.edge]] or w.turn == 2 and v.turn == 0 and v.source.edge != w.source.edge:
					w.gives_way = true
	for a in arrive:
		var end := a.pts[a.pts.size() - 1]
		var way := (end - a.pts[a.pts.size() - 2]).normalized()
		while a.stop < minf(5.0, a.length - 1.0) and out.any(func(w: Lane) -> bool: return w.source != a and _sweeps(w, end - way * a.stop, end + way * (NOSE - a.stop))):
			a.stop += 0.4
		# Who is past that place is in the way of those who come by there, wherever they go.
		for w in out:
			if w.source != a and _sweeps(w, end - way * a.stop, end + way * NOSE):
				for v: Lane in a.next:
					if not w.foes.has(v):
						w.foes.append(v)
						v.foes.append(w)
	return out


## How far along a lane that leaves the crossing somebody on that way across comes close to
## whoever is in it, or 0. Where two crossings are close together that is all of it.
static func _swept(w: Lane, l: Lane) -> float:
	var upto := 0.0
	var s := 0.0
	while s < minf(l.length, 12.0):
		var p := l.place(s)
		for k in range(1, w.pts.size()):
			if Geometry3D.get_closest_point_to_segment(p, w.pts[k - 1], w.pts[k]).distance_squared_to(p) < 4.8:
				upto = s + 0.1
				break
		s += 1.0
	return upto


static func _leads_over(w: Lane, l: Lane) -> bool:
	return w.over.any(func(o: Array) -> bool: return o[0] == l)


## Whether somebody on that way across would scrape along a car that stands from here to there.
static func _sweeps(w: Lane, from: Vector3, to: Vector3) -> bool:
	for p in w.pts:
		if Geometry3D.get_closest_point_to_segment(p, from, to).distance_squared_to(p) < 4.0:
			return true
	return false


## Where the tail of a car is that has just left a crossing.
static func _begins(l: Lane) -> PackedVector3Array:
	return PackedVector3Array([l.place(0.0), l.place(2.2), l.place(4.4)])


static func _touch(a: PackedVector3Array, b: PackedVector3Array) -> bool:
	for p in a:
		for q in b:
			if absf(p.x - q.x) < NARROW and absf(p.z - q.z) < NARROW and p.distance_squared_to(q) < NARROW * NARROW:
				return true
	return false


func _turns(a: Lane, leave: Array[Lane]) -> Array[Lane]:
	var ca := plan.edge_cls[a.edge]
	var outer := a.rank == LANES[ca].size() - 1
	var inner := a.rank == 0
	var d0 := a.pts[a.pts.size() - 1] - a.pts[a.pts.size() - 2]
	var found: Array[Array] = []
	var any: Array[Array] = []
	for b in leave:
		if b.edge == a.edge:
			any.append([3, b])
			continue
		var cb := plan.edge_cls[b.edge]
		var b_outer := b.rank == LANES[cb].size() - 1
		var b_inner := b.rank == 0
		var d1 := b.pts[1] - b.pts[0]
		var bend := Vector2(d0.x, d0.z).angle_to(Vector2(d1.x, d1.z)) # more than 0 to the right
		var turn := 0 if absf(bend) < 0.7 else (1 if bend > 0.0 else 2)
		if ca == Island.RAMP and cb == Island.RAMP:
			continue
		var ok := false
		if ca == Island.HIGHWAY and cb == Island.RAMP:
			ok = outer
		elif ca == Island.RAMP and cb == Island.HIGHWAY:
			ok = b_outer
		else:
			ok = turn == 0 and (inner and b_inner or outer and b_outer) or turn == 1 and outer and b_outer or turn == 2 and inner and b_inner
		if ok:
			found.append([turn, b])
		elif cb != Island.RAMP or ca != Island.HIGHWAY:
			any.append([turn, b])
	if found.is_empty():
		any.sort_custom(func(x: Array, y: Array) -> bool: return x[0] < y[0])
		found = any.slice(0, 1)
	var out: Array[Lane] = []
	for f in found:
		var b: Lane = f[1]
		var p0 := a.pts[a.pts.size() - 1]
		var p3 := b.pts[0]
		var t0 := d0.normalized()
		var t3 := (b.pts[1] - p3).normalized()
		var far := p0.distance_to(p3)
		var pull := far * 0.4
		if f[0] == 3: # round in a loop
			pull = maxf(far, 4.0) * 1.5
		var w := Lane.new()
		var n := maxi(roundi((far * 1.15 + (8.0 if f[0] == 3 else 0.0)) / 2.5), 2)
		for k in n + 1:
			var p := p0.bezier_interpolate(p0 + t0 * pull, p3 - t3 * pull, p3, float(k) / n)
			p.y = plan.ground(p.x, p.z, maxf(p0.y, p3.y) + 1.0).x
			w.pts.append(p)
		for k in n:
			w.length += w.pts[k].distance_to(w.pts[k + 1])
		w.length = maxf(w.length, 0.2)
		w.step = w.length / n
		w.edge = a.edge
		w.dir = a.dir
		w.phase = a.phase
		w.from_node = a.to_node
		w.to_node = a.to_node
		w.turn = f[0]
		w.limit = minf([minf(a.limit, b.limit), 6.0, 7.5, 4.0][w.turn], maxf(b.limit, a.limit))
		if ways_at(a.to_node) == 2:
			w.limit = minf(a.limit, b.limit)
		w.source = a
		w.joined = true
		w.next.append(b)
		w.id = _made.size()
		_made.append(w)
		a.next.append(w)
		out.append(w)
	return out


const PASSES := 1.2 ## metres that others need beside the middle of their lane
const LONGEST := 3.2 ## and half of how long they are

## Whether a car can stand there without being in anybody's way, which it is where the road
## bends or another one comes close.
func _off_the_lanes(p: Vector2, high: float, way: Vector2, model: int) -> bool:
	var long := way * CarDB.HALF_LONG[model]
	var wide := Vector2(-way.y, way.x) * CarDB.HALF_WIDE[model]
	var corners: Array[Vector2] = [p + long + wide, p + long - wide, p - long + wide, p - long - wide, p + wide, p - wide, p]
	for e: int in edges_near(Vector3(p.x, high, p.y)):
		for l in lanes_of(e):
			for i in l.pts.size() - 1:
				var from := Vector2(l.pts[i].x, l.pts[i].z)
				var to := Vector2(l.pts[i + 1].x, l.pts[i + 1].z)
				if absf(l.pts[i].y - high) > 5.0 or absf(from.x - p.x) > 12.0 or absf(from.y - p.y) > 12.0:
					continue
				# In a bend the corners of a long truck swing out.
				var k := ceili(LONGEST / l.step)
				var before := l.pts[maxi(i - k, 0)]
				var after := l.pts[mini(i + 1 + k, l.pts.size() - 1)]
				var bend := absf((from - Vector2(before.x, before.z)).angle_to(Vector2(after.x, after.z) - to))
				var room := PASSES + LONGEST * bend * 0.25
				for q in corners:
					if Geometry2D.get_closest_point_to_segment(q, from, to).distance_squared_to(q) < room * room:
						return false
				var d := from - p
				if maxf(absf(d.dot(way)) - long.length(), absf(d.dot(wide.normalized())) - wide.length()) < PASSES * 0.8:
					return false
	return true


# ------------------------------------------------------------ parking spaces

## Parked cars in a square of 64 m: [place, heading, a number of its own] each.
func parking_in(c: Vector2i) -> Array:
	if _spots.has(c):
		return _spots[c]
	var out := []
	_spots[c] = out
	var lo := Vector2(c) * SQUARE
	for e: int in _near.get(c, PackedInt32Array()):
		var cls := plan.edge_cls[e]
		if cls != Island.STREET and cls != Island.LANE:
			continue
		var off := 4.4 if cls == Island.STREET else 3.72
		var s := _start(e, plan.edge_a[e]) + 9.0
		var to := _long[e] - _start(e, plan.edge_b[e]) - 9.0
		var k := 0
		while s < to:
			for side in 2:
				var h := hash([e, k, side])
				if h % 100 < (24 if cls == Island.STREET else 13):
					var m := middle(e, s)
					var way := (m[1] as Vector2) * (1.0 if side == 1 else -1.0) # they stand on the right
					var p: Vector2 = m[0] + Vector2(-way.y, way.x) * off
					if p.x >= lo.x and p.y >= lo.y and p.x < lo.x + SQUARE and p.y < lo.y + SQUARE and _off_the_lanes(p, m[2], way, CarDB.parked(h >> 8)):
						# And not before the way into a parking lot.
						var beside := p + Vector2(-way.y, way.x) * 2.2
						if plan.lot_at(beside.x, beside.y, 2.2) == null:
							out.append([Vector3(p.x, plan.ground(p.x, p.y, m[2] + 1.0).x, p.y), atan2(-way.x, -way.y), h])
			s += 7.0
			k += 1
	# In front of shops and garages.
	var seen := {}
	for q in 4:
		for o: int in plan.cells[Island._cell(lo.x + 16.0 + (q & 1) * 32.0, lo.y + 16.0 + (q >> 1) * 32.0)]:
			if seen.has(o):
				continue
			seen[o] = true
			var ax := Vector2(plan.ob_c[o], plan.ob_s[o])
			var front := Vector2(ax.y, -ax.x) # towards the street
			var mid := Vector2(plan.ob_x[o], plan.ob_z[o])
			var places: Array[Vector2] = []
			var chance := 30
			if plan.ob_kind[o] == Island.OB_GARAGE:
				places.append(mid + front * (plan.ob_hz[o] + 3.1))
				chance = 45
			elif plan.ob_kind[o] == Island.OB_SHOP and plan.ob_look[o] & 15 in [Rooms.DINER, Rooms.BURGERS, Rooms.CLOTHES, Rooms.HAIR] and not Rooms.in_town(plan.ob_look[o]):
				for row in 2:
					var x := -plan.ob_hx[o] + 2.0
					while x < plan.ob_hx[o] - 1.0:
						places.append(mid + ax * x + front * (plan.ob_hz[o] + 4.4 + row * 8.2))
						x += 2.9
			for k in places.size():
				var p := places[k]
				var h := hash([o, k, 5])
				if h % 100 >= chance or p.x < lo.x or p.y < lo.y or p.x >= lo.x + SQUARE or p.y >= lo.y + SQUARE:
					continue
				var g := plan.ground(p.x, p.y, -1e9)
				if g.y == Island.ROAD or g.y == Island.WATER or plan.road_room(p.x, p.y) < 2.4 or plan.in_something(p.x, p.y, 2.2) or plan.by_river(p.x, p.y, 2.5):
					continue
				var way := front if h >> 8 & 1 == 0 else -front
				out.append([Vector3(p.x, g.x, p.y), atan2(-way.x, -way.y), h])
	# On the parking lots of strip malls, big stores and motels, between the lines.
	for lot in plan.lots:
		if not lot.near_square(lo, SQUARE):
			continue
		for k in lot.bays.size():
			var h := hash([lot.ob, k, 5])
			var p := lot.place(lot.bays[k].x, lot.bays[k].y)
			if h % 100 < 32 and p.x >= lo.x and p.y >= lo.y and p.x < lo.x + SQUARE and p.y < lo.y + SQUARE:
				var way := Vector2(-plan.ob_s[lot.ob], plan.ob_c[lot.ob]) * (1.0 if h >> 8 & 3 != 0 else -1.0)
				out.append([Vector3(p.x, plan.ground(p.x, p.y, -1e9).x, p.y), atan2(-way.x, -way.y), h])
	# And on those of the airport.
	for k in plan.bays.size():
		var b := plan.bays[k]
		var h := hash([k, 77])
		if h % 100 < 34 and b.x >= lo.x and b.y >= lo.y and b.x < lo.x + SQUARE and b.y < lo.y + SQUARE:
			out.append([Vector3(b.x, plan.ground(b.x, b.y).x, b.y), b.z, h])
	return out
