class_name Streets
extends RefCounted
## What a picture needs to know about the roads beyond where they are: how far along
## each of their points is, where the lines on them end, and where the lamps stand.
## Made once; after that threads only read it.

## By class of road: metres from one lamp to the next (0: none), and whether they
## stand on both sides.
const LAMPS: Array[float] = [56.0, 0.0, 38.0, 34.0, 46.0, 0.0, 0.0, 26.0]
const BOTH: Array[bool] = [false, false, true, false, false, false, false, true]

static var _one: Streets

var isl: Island
var s_at := PackedFloat32Array() ## for every point of a road: metres from its beginning
var long := PackedFloat32Array()
## Where the crossings at the two ends of a road reach to, in metres from that end; -99
## where there is none.
var back_a := PackedFloat32Array()
var back_b := PackedFloat32Array()
var paints := PackedColorArray()
var gores: Array[Gore] = [] ## where ramps leave the freeway and join it
## The roadways at crossings on or next to a bridge, by the number of the crossing:
## of each piece its road, where it starts, which way it goes, how long and half how
## wide it is, and its height at both ends.
var decked := {}
var _graph: RoadGraph ## for one thread at a time
var _one_at_a_time := Mutex.new()


static func get_it() -> Streets:
	if _one == null:
		_one = Streets.new(Island.get_it())
	return _one


func _init(p_isl: Island) -> void:
	isl = p_isl
	LandColours.prepare()
	var graph := RoadGraph.new(isl)
	for e in isl.edge_a.size():
		var s := 0.0
		for p in range(isl.edge_first[e], isl.edge_first[e + 1]):
			if p > isl.edge_first[e]:
				s += Vector2(isl.pt_x[p] - isl.pt_x[p - 1], isl.pt_z[p] - isl.pt_z[p - 1]).length()
			s_at.append(s)
		long.append(s)
		for n: int in [isl.edge_a[e], isl.edge_b[e]]:
			var back := -99.0
			if graph.ways_at(n) > 2:
				back = graph._setback(n, e)
				var others := false # a mere track or a driveway stops no line
				for f in graph.edges_at(n):
					# Nor do the lines on the freeway end at a ramp, see RoadPaint.
					others = others or f != e and isl.edge_cls[f] != Island.TRACK and not (isl.edge_cls[e] <= Island.RAMP and isl.edge_cls[f] <= Island.RAMP)
				if not others:
					back = -99.0
			(back_a if n == isl.edge_a[e] else back_b).append(back)
		if back_b.size() < back_a.size(): # a loop
			back_b.append(back_a[e])
	for n in isl.node_x.size():
		if graph.ways_at(n) > 2:
			_deck_at(graph, n)
	_graph = graph
	gores = Gore.all(isl)
	for c in CarDB.PAINTS:
		paints.append(c)


func _deck_at(graph: RoadGraph, n: int) -> void:
	var out: Array[Array] = []
	var any := false
	for e in graph.edges_at(n):
		var first := isl.edge_first[e]
		var last := isl.edge_first[e + 1] - 1
		for way: int in [1, -1]:
			if n != (isl.edge_a[e] if way == 1 else isl.edge_b[e]):
				continue
			var p := first if way == 1 else last
			var gone := 0.0
			while gone < 50.0 and p + way >= first and p + way <= last:
				var a := Vector2(isl.pt_x[p], isl.pt_z[p])
				var b := Vector2(isl.pt_x[p + way], isl.pt_z[p + way])
				var d := (b - a).normalized()
				var back := 2.0 if gone == 0.0 else 0.0 # no slivers where they meet
				out.append([e, a - d * back, d, a.distance_to(b) + back, Island.ROAD_HALF[isl.edge_cls[e]], isl.pt_y[p], isl.pt_y[p + way]])
				any = any or isl.pt_deck[p] == 1 or isl.pt_deck[p + way] == 1
				gone += a.distance_to(b)
				p += way
	if any:
		decked[n] = out


## A place in the middle of a road, the way it goes there and the number of its last point
## before that.
func on(e: int, s: float) -> Array:
	var a := isl.edge_first[e]
	var p := a
	var b := isl.edge_first[e + 1] - 2
	while a < b:
		p = (a + b + 1) / 2
		if s_at[p] <= s:
			a = p
		else:
			b = p - 1
	p = a
	var from := Vector3(isl.pt_x[p], isl.pt_y[p], isl.pt_z[p])
	var to := Vector3(isl.pt_x[p + 1], isl.pt_y[p + 1], isl.pt_z[p + 1])
	var d := Vector2(to.x - from.x, to.z - from.z)
	return [from.lerp(to, clampf((s - s_at[p]) / maxf(d.length(), 0.01), 0.0, 1.0)), d.normalized(), p]


## See RoadGraph.parking_in.
func parking_in(square: Vector2i) -> Array:
	_one_at_a_time.lock()
	var out := _graph.parking_in(square)
	_one_at_a_time.unlock()
	return out


## The lamps of a road, as [place, towards the road as a direction].
func lamps_of(e: int) -> Array:
	var out := []
	var cls := isl.edge_cls[e]
	var each := LAMPS[cls]
	if each == 0.0 or long[e] < 24.0:
		return out
	if cls == Island.HIGHWAY:
		var p := isl.edge_first[e]
		var u := isl.use_at(isl.pt_x[p], isl.pt_z[p])
		if u != Island.CITY and u != Island.YARD and u != Island.LAWN and u != Island.COMMON:
			return out
	var first := maxf(back_a[e], 0.0) + 7.0
	var room := long[e] - maxf(back_b[e], 0.0) - 7.0 - first
	if room < 4.0:
		return out
	var n := maxi(int(room / each), 1)
	var p := isl.edge_first[e]
	var off: float = Island.ROAD_HALF[cls] + (0.55 if Island.ROAD_WALK[cls] > 0.0 else (-0.5 if cls == Island.PIER else 0.7))
	for k in n:
		var s := first + room * (k + 0.5) / n
		while p < isl.edge_first[e + 1] - 2 and s_at[p + 1] < s:
			p += 1
		var a := Vector2(isl.pt_x[p], isl.pt_z[p])
		var d := Vector2(isl.pt_x[p + 1], isl.pt_z[p + 1]) - a
		var t := (s - s_at[p]) / maxf(d.length(), 0.01)
		var y := lerpf(isl.pt_y[p], isl.pt_y[p + 1], t)
		var dir := d.normalized()
		for side: float in ([1.0, -1.0] if BOTH[cls] else [1.0 if (k + e) % 2 == 0 or cls == Island.HIGHWAY else -1.0]):
			var right := Vector2(-dir.y, dir.x) * side
			var q := a + d * t + right * off
			var g := isl.ground(q.x, q.y, y + 1.0)
			if (g.y == Island.ROAD and cls != Island.PIER) or absf(g.x - y) > 1.0 or isl.in_something(q.x, q.y, 0.1) and cls != Island.HIGHWAY:
				continue
			out.append([Vector3(q.x, g.x, q.y), -right])
	return out
