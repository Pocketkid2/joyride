class_name Streets
extends RefCounted
## What a picture needs to know about the roads beyond where they are: how far along
## each of their points is, where the lines on them end, and where the lamps stand.
## Made once; after that threads only read it.

## By class of road: metres from one lamp to the next (0: none), and whether they
## stand on both sides.
const LAMPS: Array[float] = [56.0, 0.0, 38.0, 34.0, 46.0, 0.0, 0.0, 26.0]
const BOTH: Array[bool] = [false, false, true, false, false, false, false, true]
const LAMP_TALL := 7.75 ## metres, see Looks.lamp
const LAMP_ARM := 2.3 ## and how far one reaches out over the road

static var _one: Streets

var isl: Island
var s_at := PackedFloat32Array() ## for every point of a road: metres from its beginning
var long := PackedFloat32Array()
## Where the crossings at the two ends of a road reach to, in metres from that end; -99
## where there is none.
var back_a := PackedFloat32Array()
var back_b := PackedFloat32Array()
## Between which metres a road is painted as itself. What lies before and beyond belongs to
## the crossings at its ends, where nothing is painted.
var begins := PackedFloat32Array()
var ends := PackedFloat32Array()
## The straight lines across it at those two places, two for each road: a point on it, and
## which way the road lies from there. Where a road goes on as another one, both share it.
var cut_at := PackedVector2Array()
var cut_way := PackedVector2Array()
## For roads so short that the markings of both crossings meet on them: how far along that is,
## or -1; and how far from a crossing the shader may believe to be there at most.
var ridge := PackedFloat32Array()
var most := PackedFloat32Array()
var main := PackedInt32Array() ## by crossing: the class of its greatest road, whose asphalt lies in the middle
## Whether a road bends right behind such a line, so that the stripes and the line where one
## waits, which are always straight, have to be drawn by themselves.
var bent := PackedByteArray()
var paints := PackedColorArray()
var gores: Array[Gore] = [] ## where ramps leave the freeway and join it
## The roadways at crossings on or next to a bridge, by the number of the crossing:
## of each piece its road, where it starts, which way it goes, how long and half how
## wide it is, and its height at both ends.
var decked := {}
var _corners := {} ## see corners_of
var paint_first := PackedInt32Array() ## for squares of 128 m: where in `paint_of` the lines of an airfield begin that lie there
var paint_of := PackedInt32Array()
var masts := PackedVector2Array() ## what lights its aprons
var _graph: RoadGraph ## for one thread at a time
var _gates := {} ## road -> where the ways into parking lots come down to its sidewalk, and which way they go
var _one_at_a_time := Mutex.new()


static func get_it() -> Streets:
	if _one == null:
		_one = Streets.new(Island.get_it())
	return _one


func _init(p_isl: Island) -> void:
	isl = p_isl
	LandColours.prepare()
	for lot in isl.lots:
		for g in lot.gates:
			var at := lot.place(g.x, g.y - 0.3)
			_gates.get_or_add(isl.road_at(at.x, at.y), []).append(Vector4(at.x, at.y, isl.ob_s[lot.ob], -isl.ob_c[lot.ob]))
	_find_paint()
	var graph := RoadGraph.new(isl)
	for e in isl.edge_a.size():
		var s := 0.0
		for p in range(isl.edge_first[e], isl.edge_first[e + 1]):
			if p > isl.edge_first[e]:
				var by := Vector2(isl.pt_x[p] - isl.pt_x[p - 1], isl.pt_z[p] - isl.pt_z[p - 1]).length()
				s += by
				if isl.edge_cls[e] in [Island.AVENUE, Island.STREET, Island.LANE]:
					var square := Vector2i(floori(isl.pt_x[p] / TOWN), floori(isl.pt_z[p] / TOWN))
					_streets_in[square] = _streets_in.get(square, 0.0) + by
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
		var best := Island.STREET
		var rank := -1
		for e in graph.edges_at(n):
			if RoadGraph.RANK[isl.edge_cls[e]] > rank and isl.edge_cls[e] != Island.PIER:
				rank = RoadGraph.RANK[isl.edge_cls[e]]
				best = isl.edge_cls[e]
		main.append(best)
	_graph = graph
	_find_turns()
	_cuts()
	gores = Gore.all(isl)
	for c in CarDB.PAINTS:
		paints.append(c)


func _find_paint() -> void:
	var many := PackedInt32Array()
	many.resize(80 * 80 + 1)
	var where := PackedInt32Array()
	for m in range(0, isl.paint.size(), 6):
		var at := int(((isl.paint[m + 2] + isl.paint[m + 4]) * 0.5 + Island.HALF) / 128.0) * 80 + int(((isl.paint[m + 1] + isl.paint[m + 3]) * 0.5 + Island.HALF) / 128.0)
		where.append(at)
		many[at] += 1
	var sum := 0
	for c in many.size():
		paint_first.append(sum)
		sum += many[c]
	paint_of.resize(sum)
	var next := paint_first.duplicate()
	for n in where.size():
		paint_of[next[where[n]]] = n
		next[where[n]] += 1
	for o in isl.ob_x.size():
		if isl.ob_kind[o] == Island.OB_FIELD and isl.ob_look[o] & 15 == FieldKit.MAST:
			masts.append(Vector2(isl.ob_x[o], isl.ob_z[o]))



## Where the crossings at both ends of every road begin.
func _cuts() -> void:
	for e in isl.edge_a.size():
		for last in 2:
			var n := isl.edge_b[e] if last == 1 else isl.edge_a[e]
			var cls := isl.edge_cls[e]
			var back := back_b[e] if last == 1 else back_a[e]
			if back < 0.0:
				back = 0.0
				if _graph.ways_at(n) == 1 and (cls == Island.STREET or cls == Island.LANE):
					back = Island.BULB - 0.6 # one turns round there
			back = minf(back, long[e])
			(ends if last == 1 else begins).append(long[e] - back if last == 1 else back)
			var at := on(e, long[e] - back if last == 1 else back)
			var way: Vector2 = at[1] * (-1.0 if last == 1 else 1.0)
			if back == 0.0:
				# Of all the others the one that goes on where this one ends.
				var straight := -0.5
				var mine := way
				for f in _graph.edges_at(n):
					if f == e or isl.edge_cls[f] == Island.TRACK and cls != Island.TRACK:
						continue
					var d := _first_way(f, n)
					if mine.dot(d) < straight:
						straight = mine.dot(d)
						way = (mine - d).normalized()
			cut_at.append(Vector2(at[0].x, at[0].z))
			cut_way.append(way)
			var turns := 0
			if back > 0.0 and long[e] > back + 12.0 and (cls == Island.AVENUE or cls == Island.STREET or cls == Island.RAMP):
				for s: float in [2.0, 4.3, 7.0]:
					turns = maxi(turns, int((on(e, long[e] - back - s if last == 1 else back + s)[1] as Vector2).dot(at[1]) < 0.9994))
			bent.append(turns)
		var room := ends[e] - begins[e]
		var both := back_a[e] >= 0.0 and back_b[e] >= 0.0
		ridge.append((long[e] + back_a[e] - back_b[e]) * 0.5 if both and room < 24.0 else -1.0)
		# Too short for lines where one waits and stripes to walk on at both ends: then the two
		# crossings are one, with nothing painted on it.
		most.append(40.0 if not both or room > 12.0 else 0.0)


## Which way a road sets out from a crossing.
func _first_way(e: int, n: int) -> Vector2:
	var p := isl.edge_first[e] if isl.edge_a[e] == n else isl.edge_first[e + 1] - 1
	var q := p + 1 if isl.edge_a[e] == n else p - 1
	return Vector2(isl.pt_x[q] - isl.pt_x[p], isl.pt_z[q] - isl.pt_z[p]).normalized()


## Where a road is that passes near a place: how far to the right of its middle the place
## lies, how far along the road, the nearest point of its middle, which way it goes there and
## the number of its last point before that. Empty if it is too far off.
func along(e: int, x: float, z: float) -> PackedFloat32Array:
	var c := clampi(int((z + Island.HALF) / Island.STEP), 0, Island.M - 1) * Island.M + clampi(int((x + Island.HALF) / Island.STEP), 0, Island.M - 1)
	var best := 1e9
	var out := PackedFloat32Array()
	for n in range(isl._first[c], isl._first[c + 1]):
		var s := isl._segs[n]
		if isl._sroad[s] != e:
			continue
		var dx := isl._sdx[s]
		var dz := isl._sdz[s]
		var px := x - isl._sx[s]
		var pz := z - isl._sz[s]
		var t := clampf((px * dx + pz * dz) * isl._sinv[s], 0.0, 1.0)
		px -= dx * t
		pz -= dz * t
		var d := px * px + pz * pz
		if d < best:
			best = d
			var l := sqrt(isl._sinv[s])
			var p := s + e
			out = PackedFloat32Array([(dx * pz - dz * px) * l, lerpf(s_at[p], s_at[p + 1], t), isl._sx[s] + dx * t, isl._sz[s] + dz * t, dx * l, dz * l, p])
	return out


## The corners between two roads that meet at a crossing. Of each: the two roads, where their
## kerbs meet, where the far sides of their pavements do, and in how many metres round these
## the grid of the ground is too coarse to find both.
class Nook:
	var a := 0
	var b := 0
	var kerb := Vector2.ZERO
	var far := Vector2.ZERO
	var from_a := Vector2.ZERO ## which way it lies from the one road,
	var from_b := Vector2.ZERO ## and from the other
	var around := 0.0


func corners_of(n: int) -> Array[Nook]:
	_one_at_a_time.lock()
	var out: Array[Nook] = []
	if _corners.has(n):
		out = _corners[n]
	else:
		if _corners.size() > 4000:
			_corners.clear()
		out = _find_corners(n)
		_corners[n] = out
	_one_at_a_time.unlock()
	return out


func _find_corners(n: int) -> Array[Nook]:
	var out: Array[Nook] = []
	var arms := []
	for e in _graph.edges_at(n):
		for way: int in [1, -1]:
			if n != (isl.edge_a[e] if way == 1 else isl.edge_b[e]) or isl.edge_cls[e] == Island.PIER:
				continue
			var p := isl.edge_first[e] if way == 1 else isl.edge_first[e + 1] - 1
			if isl.pt_deck[p if way == 1 else p - 1] == 1:
				continue
			var d := Vector2(isl.pt_x[p + way] - isl.pt_x[p], isl.pt_z[p + way] - isl.pt_z[p]).normalized()
			arms.append([d.angle(), e, d])
	if arms.size() < 2 or _graph.ways_at(n) < 3:
		return out
	arms.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for k in arms.size():
		var a: Array = arms[k]
		var b: Array = arms[(k + 1) % arms.size()]
		var open := fposmod(b[0] - a[0], TAU)
		var ca := isl.edge_cls[a[1]]
		var cb := isl.edge_cls[b[1]]
		if a[1] == b[1] or open < 0.2 or open > PI - 0.06 or ca <= Island.RAMP and cb <= Island.RAMP:
			continue
		var c := Nook.new()
		c.a = a[1]
		c.b = b[1]
		var here := Vector2(isl.node_x[n], isl.node_z[n])
		# To the left of the one and to the right of the other, seen from the crossing.
		c.from_a = Vector2(-a[2].y, a[2].x)
		c.from_b = Vector2(b[2].y, -b[2].x)
		if not _solve(c, here, Island.ROAD_HALF[ca], Island.ROAD_HALF[cb]):
			continue
		c.kerb = _at
		c.far = _at
		c.around = clampf(2.9 / tan(absf(PI - c.from_a.angle_to(c.from_b)) * 0.5), 2.9, 16.0)
		if Island.ROAD_WALK[ca] + Island.ROAD_WALK[cb] > 0.0 and _solve(c, here, Island.ROAD_HALF[ca] + Island.ROAD_WALK[ca], Island.ROAD_HALF[cb] + Island.ROAD_WALK[cb]):
			c.far = _at
		out.append(c)
	return out


var _at := Vector2.ZERO ## what _solve found


## The place so many metres from the middle of the one road and so many from that of the
## other, between them. Both may bend on the way there.
func _solve(c: Nook, here: Vector2, wa: float, wb: float) -> bool:
	var na := c.from_a
	var nb := c.from_b
	_at = here + _meet(na, wa, nb, wb)
	for turn in 6:
		var ma := along(c.a, _at.x, _at.y)
		var mb := along(c.b, _at.x, _at.y)
		if ma.is_empty() or mb.is_empty() or _at.distance_to(here) > 45.0:
			return false
		var va := _at - Vector2(ma[2], ma[3])
		var vb := _at - Vector2(mb[2], mb[3])
		if va.length() < 0.5 or vb.length() < 0.5:
			return false
		na = va.normalized()
		nb = vb.normalized()
		if absf(va.length() - wa) < 0.01 and absf(vb.length() - wb) < 0.01:
			c.from_a = na
			c.from_b = nb
			return true
		if absf(na.cross(nb)) < 0.08:
			return false
		_at += _meet(na, wa - va.length(), nb, wb - vb.length())
	return false


## The place that is so far along the one direction and so far along the other.
static func _meet(na: Vector2, a: float, nb: Vector2, b: float) -> Vector2:
	var by := na.cross(nb)
	if absf(by) < 0.05:
		by = 0.05 * (1.0 if by >= 0.0 else -1.0)
	return Vector2(a * nb.y - b * na.y, b * na.x - a * nb.x) / by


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


# ------------------------------------------------------------ sidewalks

## How one side of a road is paved. Its slabs are about as long as they are wide, square to
## the kerb, and come out even from one corner to the next.
class Walk:
	var from := 0.0 ## metres along the road where the first of them begins,
	var to := 0.0 ## and where the last one ends
	var each := 1.5 ## how long they are
	var green := PackedVector2Array() ## from where to where grass grows between kerb and slabs
	var slant_from := 0.0 ## how far the seam to the circle at a dead end moves along with each metre outwards
	var slant_to := 0.0

	## Which slab lies here, counted from the first one, and how much of it is behind.
	func number(out: float, s: float) -> float:
		const EVENS_OUT := 6.0 # metres until they lie square to the kerb again
		if slant_from > 0.0 and s < from + EVENS_OUT:
			var off := maxf(out, 0.0) * slant_from
			s = from + (s - from - off) * EVENS_OUT / (EVENS_OUT - off)
		elif slant_to > 0.0 and s > to - EVENS_OUT:
			var off := maxf(out, 0.0) * slant_to
			s = to - (to - s - off) * EVENS_OUT / (EVENS_OUT - off)
		return (s - from) / each


const DRIVE_GAP := 0.35 ## metres of pavement on either side of a driveway
const LAWN_FROM := 9.0 ## no strip of grass comes nearer to a corner than this
var _walks := {} ## road * 2, plus 1 for its right side -> Walk
var _seams := {} ## see seams_of
var _turn := PackedFloat32Array() ## see _find_turns


## How wide one slab is, by how wide the pavement is. Where there is a strip of grass it takes
## the place of the row at the kerb.
static func slab_of(walk: float) -> float:
	return walk if walk < 2.4 else walk * 0.5


func walk_of(e: int, right: bool) -> Walk:
	var key := e * 2 + int(right)
	_one_at_a_time.lock()
	var w: Walk = _walks.get(key)
	_one_at_a_time.unlock()
	if w == null:
		w = _lay(e, 1.0 if right else -1.0)
		_one_at_a_time.lock()
		if _walks.size() > 6000:
			_walks.clear()
		_walks[key] = w
		_one_at_a_time.unlock()
	return w


func _lay(e: int, side: float) -> Walk:
	var w := Walk.new()
	var cls := isl.edge_cls[e]
	var half: float = Island.ROAD_HALF[cls]
	var walk: float = Island.ROAD_WALK[cls]
	w.to = long[e]
	for last in 2:
		var n := isl.edge_b[e] if last == 1 else isl.edge_a[e]
		var at := 0.0
		if _dead_end(n, e):
			at = sqrt(Island.BULB * Island.BULB - half * half)
			var slant := tan(acos(half / Island.BULB) * 0.5)
			if last == 1:
				w.slant_to = slant
			else:
				w.slant_from = slant
			at = long[e] - at if last == 1 else at
		else:
			at = long[e] if last == 1 else 0.0
			for c in corners_of(n):
				if c.a != e and c.b != e:
					continue
				var on_it := along(e, c.kerb.x, c.kerb.y)
				if not on_it.is_empty() and signf(on_it[0]) == side and (on_it[1] > long[e] * 0.5) == (last == 1):
					at = on_it[1]
		if last == 1:
			w.to = maxf(at, w.from + 0.5)
		else:
			w.from = at
	var one := slab_of(walk)
	w.each = (w.to - w.from) / maxi(roundi((w.to - w.from) / one), 1)
	if cls != Island.AVENUE and cls != Island.STREET:
		return w
	# Grass where something grows behind the pavement as well.
	var from := 0.0
	var to := long[e]
	if _graph.ways_at(isl.edge_a[e]) != 2:
		from = maxf(maxf(w.from + walk + 1.5, begins[e] + LAWN_FROM - 4.0), LAWN_FROM)
	if _graph.ways_at(isl.edge_b[e]) != 2:
		to = minf(minf(w.to - walk - 1.5, ends[e] - LAWN_FROM + 4.0), long[e] - LAWN_FROM)
	var gaps := _drives_to(e, side)
	var begun := -1.0
	var s := from
	while s < to + 4.0:
		var here := minf(s, to)
		var at := on(e, here)
		var d: Vector2 = at[1]
		var p := Vector2(at[0].x, at[0].z) + Vector2(-d.y, d.x) * side * (half + walk + 2.0)
		var soft: bool = LandColours.HARD[isl.use_at(p.x, p.y)] < 0.5 and isl.pt_deck[at[2]] == 0 and to > from
		if soft and begun < 0.0:
			begun = here
		if begun >= 0.0 and (not soft or here == to):
			_grow(w.green, begun, here if soft else here - 4.0, gaps)
			begun = -1.0
		s += 4.0
	return w


## A strip of grass from here to there, without the driveways that lead across it.
static func _grow(out: PackedVector2Array, from: float, to: float, gaps: PackedVector2Array) -> void:
	for g in gaps:
		if g.y < from or g.x > to:
			continue
		if g.x - from > 2.0:
			out.append(Vector2(from, g.x))
		from = maxf(from, g.y)
	if to - from > 2.0:
		out.append(Vector2(from, to))


## Where driveways come down to one side of a road, in order: from and to, in metres along it.
func _drives_to(e: int, side: float) -> PackedVector2Array:
	var out: Array[Vector2] = []
	var cls := isl.edge_cls[e]
	var edge: float = Island.ROAD_HALF[cls] + Island.ROAD_WALK[cls]
	var seen := {}
	for p in range(isl.edge_first[e], isl.edge_first[e + 1] - 1):
		var a := Vector2(isl.pt_x[p], isl.pt_z[p])
		var b := Vector2(isl.pt_x[p + 1], isl.pt_z[p + 1])
		for j in range(maxi(int((minf(a.y, b.y) - 45.0 + Island.HALF) / Island.CELL), 0), mini(int((maxf(a.y, b.y) + 45.0 + Island.HALF) / Island.CELL), Island.CELLS - 1) + 1):
			for i in range(maxi(int((minf(a.x, b.x) - 45.0 + Island.HALF) / Island.CELL), 0), mini(int((maxf(a.x, b.x) + 45.0 + Island.HALF) / Island.CELL), Island.CELLS - 1) + 1):
				if seen.has(j * Island.CELLS + i):
					continue
				seen[j * Island.CELLS + i] = true
				for o in isl.cells[j * Island.CELLS + i]:
					var half := HouseKit.drive_of(isl, o)
					if half <= 0.0 or seen.has(-1 - o):
						continue
					seen[-1 - o] = true
					var w := FrontWalk.before(isl, o)
					var far := w.reach(0.0, -isl.ob_hz[o])
					if far >= 0.0 and far <= HouseKit.DRIVE_MOST:
						_drive_to(out, e, side, edge, w.place(0.0, -isl.ob_hz[o] - far - 0.3), Vector2(isl.ob_s[o], -isl.ob_c[o]), half)
	for g: Vector4 in _gates.get(e, []):
		_drive_to(out, e, side, edge, Vector2(g.x, g.y), Vector2(g.z, g.w), CarPark.GATE)
	out.sort()
	return PackedVector2Array(out)


## Adds one that comes down to the sidewalk there, heading that way.
func _drive_to(out: Array[Vector2], e: int, side: float, edge: float, at: Vector2, ahead: Vector2, half: float) -> void:
	var on_it := along(e, at.x, at.y)
	if on_it.is_empty() or signf(on_it[0]) != side or absf(absf(on_it[0]) - edge) > 1.0:
		return
	# It may come down at a slant.
	var square := maxf(absf(ahead.cross(Vector2(on_it[4], on_it[5]))), 0.5)
	var on_way := ahead.dot(Vector2(on_it[4], on_it[5])) / square * Island.ROAD_WALK[isl.edge_cls[e]]
	half = half / square + DRIVE_GAP
	out.append(Vector2(on_it[1] - half + minf(on_way, 0.0), on_it[1] + half + maxf(on_way, 0.0)))


## How far along its road a place on the pavement counts for the slabs, seen from point `p` of
## that road and the piece behind it. In a bend they lie like the pieces of a fan, so that
## none begins or ends in the middle of the pavement.
func fanned(e: int, p: int, x: float, z: float) -> float:
	var a := Vector2(isl.pt_x[p], isl.pt_z[p])
	var d := Vector2(isl.pt_x[p + 1], isl.pt_z[p + 1]) - a
	var l := d.length()
	d /= l
	var off := Vector2(x, z) - a
	var c := d.cross(off)
	var t0 := _turn[p]
	var t1 := _turn[p + 1]
	return s_at[p] + (d.dot(off) - c * t0) / maxf(l - c * (t0 + t1), l * 0.3) * l


## The tangent of half the angle by which roads turn to the right at each of their points.
func _find_turns() -> void:
	_turn.resize(isl.pt_x.size())
	for e in isl.edge_a.size():
		for p in range(isl.edge_first[e], isl.edge_first[e + 1]):
			var here := Vector2(isl.pt_x[p], isl.pt_z[p])
			var before := Vector2.ZERO
			var after := Vector2.ZERO
			if p > isl.edge_first[e]:
				before = (here - Vector2(isl.pt_x[p - 1], isl.pt_z[p - 1])).normalized()
			if p < isl.edge_first[e + 1] - 1:
				after = (Vector2(isl.pt_x[p + 1], isl.pt_z[p + 1]) - here).normalized()
			if before == Vector2.ZERO or after == Vector2.ZERO: # where it goes on as another one
				var n := isl.edge_a[e] if before == Vector2.ZERO else isl.edge_b[e]
				for f in _graph.edges_at(n):
					if f != e and _graph.ways_at(n) == 2:
						if before == Vector2.ZERO:
							before = -_first_way(f, n)
						else:
							after = _first_way(f, n)
			if before != Vector2.ZERO and after != Vector2.ZERO:
				_turn[p] = clampf(tan(before.angle_to(after) * 0.5), -0.6, 0.6)


func _dead_end(n: int, e: int) -> bool:
	return _graph.ways_at(n) == 1 and (isl.edge_cls[e] == Island.STREET or isl.edge_cls[e] == Island.LANE)


## Where the pavement of one road meets that of the next one round a crossing: straight lines
## from a corner of the kerb outwards, as far from the one road as from the other. A place on
## each, and which way it goes.
func seams_of(n: int) -> PackedVector4Array:
	_one_at_a_time.lock()
	var out := PackedVector4Array()
	if _seams.has(n):
		out = _seams[n]
	else:
		if _seams.size() > 6000:
			_seams.clear()
		out = _find_seams(n)
		_seams[n] = out
	_one_at_a_time.unlock()
	return out


func _find_seams(n: int) -> PackedVector4Array:
	var out := PackedVector4Array()
	var here := Vector2(isl.node_x[n], isl.node_z[n])
	var arms := []
	for e in _graph.edges_at(n):
		for way: int in [1, -1]:
			if n == (isl.edge_a[e] if way == 1 else isl.edge_b[e]) and isl.edge_cls[e] != Island.PIER:
				var p := isl.edge_first[e] if way == 1 else isl.edge_first[e + 1] - 1
				var d := Vector2(isl.pt_x[p + way] - isl.pt_x[p], isl.pt_z[p + way] - isl.pt_z[p]).normalized()
				arms.append([d.angle(), e, d])
	if arms.size() == 1:
		if _dead_end(n, arms[0][1]):
			var half: float = Island.ROAD_HALF[isl.edge_cls[arms[0][1]]]
			var d: Vector2 = arms[0][2]
			for side: float in [-1.0, 1.0]:
				var right := Vector2(-d.y, d.x) * side
				var at := d * sqrt(Island.BULB * Island.BULB - half * half) + right * half
				var way := (right + at / Island.BULB).normalized()
				out.append(Vector4(here.x + at.x, here.y + at.y, way.x, way.y))
		return out
	arms.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var corners := corners_of(n)
	for k in arms.size():
		var a: Array = arms[k]
		var b: Array = arms[(k + 1) % arms.size()]
		var found := false
		for c in corners:
			if c.a == a[1] and c.b == b[1]:
				var way := (c.from_a + c.from_b).normalized()
				if Island.ROAD_WALK[isl.edge_cls[c.a]] > 0.0 and Island.ROAD_WALK[isl.edge_cls[c.b]] > 0.0:
					out.append(Vector4(c.kerb.x, c.kerb.y, way.x, way.y))
				found = true
				break
		if not found:
			var way := Vector2.from_angle(a[0] + fposmod(b[0] - a[0], TAU) * 0.5)
			out.append(Vector4(here.x, here.y, way.x, way.y))
	return out


const TOWN := 256.0 ## metres: squares in which the streets are counted
var _streets_in := {} ## square -> metres of streets and avenues in it

## Whether a freeway leads through a town there, by how many streets are about. Only then it
## has lamps.
func in_town(at: Vector3) -> bool:
	var i := floori(at.x / TOWN - 0.5)
	var j := floori(at.z / TOWN - 0.5)
	var u := at.x / TOWN - 0.5 - i
	var v := at.z / TOWN - 0.5 - j
	var many := lerpf(lerpf(_streets_in.get(Vector2i(i, j), 0.0), _streets_in.get(Vector2i(i + 1, j), 0.0), u), lerpf(_streets_in.get(Vector2i(i, j + 1), 0.0), _streets_in.get(Vector2i(i + 1, j + 1), 0.0), u), v)
	return many > 190.0


## The lamps of a road, as [place, towards the road as a direction, metres along it, whether
## on a bridge]. One that would stand under a bridge, in another road or in the way into a
## parking lot stands a little further along, or nowhere.
func lamps_of(e: int) -> Array:
	var out := []
	var cls := isl.edge_cls[e]
	var each := LAMPS[cls]
	if each == 0.0 or long[e] < 24.0:
		return out
	var first := maxf(back_a[e], 0.0) + 7.0
	var room := long[e] - maxf(back_b[e], 0.0) - 7.0 - first
	if room < 4.0:
		return out
	var n := maxi(int(room / each), 1)
	for k in n:
		var s := first + room * (k + 0.5) / n
		for side: float in ([1.0, -1.0] if BOTH[cls] else [1.0 if (k + e) % 2 == 0 or cls == Island.HIGHWAY else -1.0]):
			var l := _lamp(e, s, side)
			if l.is_empty():
				continue
			if not _in_the_way(e, l):
				out.append(l)
				continue
			var found := false
			for m in range(1, int(minf(room / n * 0.45, 20.0) / 2.0) + 1):
				for way: float in [1.0, -1.0]:
					if found:
						continue
					l = _lamp(e, s + way * m * 2.0, side)
					if not l.is_empty() and not _in_the_way(e, l) and not _by_a_tree(l[0]):
						out.append(l)
						found = true
	return out


## One of them, where it would stand; empty if it cannot.
func _lamp(e: int, s: float, side: float) -> Array:
	var cls := isl.edge_cls[e]
	var at := on(e, s)
	var mid := Vector2(at[0].x, at[0].z)
	var y: float = at[0].y
	var dir: Vector2 = at[1]
	var deck := isl.pt_deck[at[2]] == 1
	if cls == Island.HIGHWAY and not in_town(at[0]):
		return []
	var right := Vector2(-dir.y, dir.x) * side
	if deck and Island.ROAD_WALK[cls] == 0.0 and cls != Island.PIER: # it stands on the barrier
		var on_it := mid + right * (Island.ROAD_HALF[cls] + 0.2)
		return [Vector3(on_it.x, y, on_it.y), -right, s, true]
	var q := mid + right * (Island.ROAD_HALF[cls] + (0.55 if Island.ROAD_WALK[cls] > 0.0 else (-0.5 if cls == Island.PIER else 0.7)))
	var g := isl.ground(q.x, q.y, y + 1.0)
	if (g.y == Island.ROAD and cls != Island.PIER) or absf(g.x - y) > 1.0 or isl.in_something(q.x, q.y, 0.1) and cls != Island.HIGHWAY:
		return []
	return [Vector3(q.x, g.x, q.y), -right, s, deck]


## Whether one would come up through another road, or stand in the way into a parking lot.
func _in_the_way(e: int, l: Array) -> bool:
	return isl.post_blocked(e, l[0], l[1], LAMP_TALL, LAMP_ARM) or isl.lot_at(l[0].x, l[0].z, 0.8) != null


func _by_a_tree(at: Vector3) -> bool:
	for t in isl._planted[isl._cell(at.x, at.z)]:
		if isl.tree_kind[t] != Island.T_BUSH and Vector2(isl.tree_x[t] - at.x, isl.tree_z[t] - at.z).length() < 3.0:
			return true
	return false
