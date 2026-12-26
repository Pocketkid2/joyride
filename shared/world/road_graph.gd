class_name RoadGraph
extends RefCounted
## Lanes, the turns between them, traffic lights and pavements. Traffic, police and
## the self-playing test client all find their way with it.

const PITCH := 4.0 ## points along a lane are this far apart
const N := CityPlan.LINES
const GREEN := 9 * 60
const YELLOW := 2 * 60
const CYCLE := 2 * (GREEN + YELLOW)
const PATH_IN := 2.0 ## how far from the kerb people walk


class Lane:
	var id := 0
	var pts := PackedVector3Array()
	var length := 0.0
	var step := 1.0
	var axis := 0 ## 0 runs north to south, 1 west to east
	var dir := 1
	var from_node := -1
	var to_node := -1
	var limit := 10.0
	var turn := -1 ## for a way across a crossing: 0 straight on, 1 right, 2 left, 3 back
	var next: Array[Lane] = []
	var cars: Array = [] ## on the server: who is in it, the first in front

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


var plan: CityPlan
var lanes: Array[Lane] = [] ## along the streets
var ways: Array[Lane] = [] ## across the crossings
var at_node: Array = [] ## node -> the ways across it
var out_of: Array = [] ## node -> the lanes that leave it
var _near := {} ## square of 64 m -> lanes


func _init(p_plan: CityPlan) -> void:
	plan = p_plan
	for k in N * N:
		at_node.append([] as Array[Lane])
		out_of.append([] as Array[Lane])
	for i in N:
		for j in N - 1:
			if plan.has_u(i, j):
				_street(0, i, j)
			if plan.has_v(j, i):
				_street(1, i, j)
	for a in lanes:
		_join(a)


## Lanes point at each other in circles, which nothing would ever clear up.
func forget() -> void:
	for l in lanes + ways:
		l.next.clear()
		l.cars.clear()


func node_pos(n: int) -> Vector3:
	return plan.at(plan.lu[n / N], plan.lv[n % N])


## Lanes that pass near a place.
func near(p: Vector3) -> Array:
	return _near.get(Vector2i(floori(p.x / 64.0), floori(p.z / 64.0)), [])


## 0 green, 1 yellow, 2 red, for whoever comes along `axis`. Worked out from the
## tick, so it never has to be sent.
static func light(node: int, axis: int, tick: int) -> int:
	var t := posmod(tick + node * 397 + axis * (GREEN + YELLOW), CYCLE)
	return 0 if t < GREEN else (1 if t < GREEN + YELLOW else 2)


func has_light(n: int) -> bool:
	return plan._ways(n / N, n % N) > 2


func closest_lane(p: Vector3) -> Lane:
	var best: Lane = null
	var least := 1e9
	for dx in [0, -1, 1]:
		for dz in [0, -1, 1]:
			for l: Lane in near(p + Vector3(dx * 64.0, 0, dz * 64.0)):
				for q in l.pts:
					var d := q.distance_squared_to(p)
					if d < least:
						least = d
						best = l
	return best


func closest_node(p: Vector3) -> int:
	var l := closest_lane(p)
	if l == null:
		var c := plan.to_city(p.x, p.z)
		return clampi(plan.column(c.x), 0, N - 1) * N + clampi(plan.row(c.y), 0, N - 1)
	return l.from_node if l.pts[0].distance_squared_to(p) < l.pts[l.pts.size() - 1].distance_squared_to(p) else l.to_node


## The crossings on the way from one to another, both included.
func route(from: int, to: int) -> PackedInt32Array:
	var came := PackedInt32Array()
	came.resize(N * N)
	came.fill(-1)
	came[to] = to
	var open := PackedInt32Array([to])
	var k := 0
	while k < open.size() and came[from] < 0:
		var n := open[k]
		k += 1
		var i := n / N
		var j := n % N
		if plan.has_u(i, j) and came[n + 1] < 0:
			came[n + 1] = n
			open.append(n + 1)
		if plan.has_u(i, j - 1) and came[n - 1] < 0:
			came[n - 1] = n
			open.append(n - 1)
		if plan.has_v(i, j) and came[n + N] < 0:
			came[n + N] = n
			open.append(n + N)
		if plan.has_v(i - 1, j) and came[n - N] < 0:
			came[n - N] = n
			open.append(n - N)
	var path := PackedInt32Array()
	var at := from
	while came[at] >= 0:
		path.append(at)
		if at == to:
			break
		at = came[at]
	return path


## The lane from one crossing to the one beside it.
func between(a: int, b: int) -> Lane:
	for l: Lane in out_of[a]:
		if l.to_node == b:
			return l
	return null


# ------------------------------------------------------------ pavements
# Every crossing has four corners: bit 0 is the east side, bit 1 the south side.

func corner_uv(c: int) -> Vector2:
	var i := (c >> 2) / N
	var j := (c >> 2) % N
	return Vector2(plan.lu[i] + (plan.hu[i] + PATH_IN) * (1 if c & 1 else -1), plan.lv[j] + (plan.hv[j] + PATH_IN) * (1 if c & 2 else -1))


## Corners one can walk to from here. Those across a road come with its axis in
## `axes`, the others with -1.
func walks(c: int, axes: PackedInt32Array) -> PackedInt32Array:
	var n := c >> 2
	var i := n / N
	var j := n % N
	var east := c & 1
	var south := (c >> 1) & 1
	var out := PackedInt32Array()
	axes.clear()
	if east and plan.has_v(i, j):
		out.append(((n + N) << 2) | (south << 1))
		axes.append(-1)
	if not east and plan.has_v(i - 1, j):
		out.append(((n - N) << 2) | (south << 1) | 1)
		axes.append(-1)
	if south and plan.has_u(i, j):
		out.append(((n + 1) << 2) | east)
		axes.append(-1)
	if not south and plan.has_u(i, j - 1):
		out.append(((n - 1) << 2) | 2 | east)
		axes.append(-1)
	out.append(c ^ 1)
	axes.append(0)
	out.append(c ^ 2)
	axes.append(1)
	return out


# ------------------------------------------------------------ building it

func _street(axis: int, i: int, j: int) -> void:
	var half := plan.hu[i] if axis == 0 else plan.hv[i]
	var mid := plan.lu[i] if axis == 0 else plan.lv[i]
	var cross := plan.lv if axis == 0 else plan.lu
	var cross_half := plan.hv if axis == 0 else plan.hu
	var a := i * N + j if axis == 0 else j * N + i
	var b := a + (1 if axis == 0 else N)
	for dir: int in [1, -1]:
		var first := j if dir == 1 else j + 1
		var last := j + 1 if dir == 1 else j
		var from := cross[first] + dir * (cross_half[first] + 1.5)
		var to := cross[last] - dir * (cross_half[last] + 4.2)
		for off: float in ([1.9, 5.3] if half == CityPlan.AVENUE else [1.9]):
			# Traffic keeps right: going south that is west, going east it is south.
			var side := mid + off * (-dir if axis == 0 else dir)
			var raw := PackedVector3Array()
			var parts := maxi(int(absf(to - from) / 3.0), 2)
			for k in parts + 1:
				var t := lerpf(from, to, float(k) / parts)
				raw.append(plan.at(side, t) if axis == 0 else plan.at(t, side))
			var l := _lane(raw)
			l.axis = axis
			l.dir = dir
			l.from_node = a if dir == 1 else b
			l.to_node = b if dir == 1 else a
			l.limit = 15.0 if half == CityPlan.AVENUE else 10.5
			l.id = lanes.size()
			lanes.append(l)
			out_of[l.from_node].append(l)
			var known := {}
			for p in l.pts:
				var sq := Vector2i(floori(p.x / 64.0), floori(p.z / 64.0))
				if not known.has(sq):
					known[sq] = true
					if not _near.has(sq):
						_near[sq] = []
					_near[sq].append(l)


func _lane(raw: PackedVector3Array) -> Lane:
	var l := Lane.new()
	var total := 0.0
	for k in raw.size() - 1:
		total += raw[k].distance_to(raw[k + 1])
	var n := maxi(roundi(total / PITCH), 2)
	l.length = total
	l.step = total / n
	var k := 0
	var done := 0.0
	for m in n + 1:
		var want := minf(m * l.step, total)
		while k < raw.size() - 2 and done + raw[k].distance_to(raw[k + 1]) < want:
			done += raw[k].distance_to(raw[k + 1])
			k += 1
		var part := raw[k].distance_to(raw[k + 1])
		l.pts.append(raw[k].lerp(raw[k + 1], clampf((want - done) / maxf(part, 0.001), 0.0, 1.0)))
	return l


func _join(a: Lane) -> void:
	var inner := true
	var outer := true
	for o: Lane in out_of[a.from_node]: # which of its street's lanes this one is
		if o != a and o.to_node == a.to_node:
			if o.id < a.id:
				inner = false
			else:
				outer = false
	var found: Array = []
	var any: Array = [] # for a lane whose street ends where its turn does not exist
	for b: Lane in out_of[a.to_node]:
		var b_inner := true
		var b_outer := true
		for o: Lane in out_of[b.from_node]:
			if o != b and o.to_node == b.to_node:
				if o.id < b.id:
					b_inner = false
				else:
					b_outer = false
		var turn := 0
		if b.axis == a.axis:
			turn = 0 if b.dir == a.dir else 3
		else:
			# South to west, west to north, north to east and east to south are right turns.
			turn = 1 if (b.dir == -a.dir if a.axis == 0 else b.dir == a.dir) else 2
		if turn == 0 and (inner and b_inner or outer and b_outer) or turn == 1 and outer and b_outer or turn == 2 and inner and b_inner or turn == 3 and inner and b_inner:
			found.append([turn, b])
		elif turn != 3 and any.is_empty():
			any.append([turn, b])
	if found.is_empty() or found.size() == 1 and found[0][0] == 3 and not any.is_empty():
		found = any
	var only_back := found.size() == 1
	for f: Array in found:
		if f[0] == 3 and not only_back:
			continue
		var b: Lane = f[1]
		var p0 := a.pts[a.pts.size() - 1]
		var p3 := b.pts[0]
		var d0 := (p0 - a.pts[a.pts.size() - 2]).normalized()
		var d3 := (b.pts[1] - p3).normalized()
		var pull := p0.distance_to(p3) * 0.4
		var raw := PackedVector3Array()
		for k in 13:
			var p := p0.bezier_interpolate(p0 + d0 * pull, p3 - d3 * pull, p3, k / 12.0)
			p.y = plan.base_y(p.x, p.z)
			raw.append(p)
		var w := _lane(raw)
		w.axis = a.axis
		w.dir = a.dir
		w.from_node = a.to_node
		w.to_node = a.to_node
		w.turn = f[0]
		w.limit = [12.0, 5.5, 7.0, 4.0][w.turn]
		w.next.append(b)
		w.id = lanes.size() + ways.size()
		ways.append(w)
		at_node[a.to_node].append(w)
		a.next.append(w)
