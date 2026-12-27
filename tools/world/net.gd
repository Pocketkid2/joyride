extends RefCounted
## Roads as they are being laid. Whatever is laid across a road that is there already
## meets it in a crossing, or stops short of it if the crossing would be a bad one.
## So the network is always one that can be driven, whatever pattern it came from.

enum { HIGHWAY, RAMP, AVENUE, STREET, LANE, RURAL, TRACK, PIER }

const HALF: Array[float] = [5.4, 3.3, 8.5, 5.6, 4.7, 4.3, 3.0, 13.0]
const WALK: Array[float] = [0.0, 0.0, 3.5, 3.0, 1.8, 0.0, 0.0, 0.0]
const CELL := 40.0
const SNAP := 27.0 ## a crossing this near to another one becomes the same


class Edge:
	var id := 0
	var a := 0
	var b := 0
	var cls := 0
	var pts := PackedVector2Array()
	var gone := false
	var free := false ## high above or below: nothing on the ground meets it
	var region := -1

	func length() -> float:
		var l := 0.0
		for k in pts.size() - 1:
			l += pts[k].distance_to(pts[k + 1])
		return l

	func place(s: float) -> Vector2:
		for k in pts.size() - 1:
			var d := pts[k].distance_to(pts[k + 1])
			if s <= d or k == pts.size() - 2:
				return pts[k].lerp(pts[k + 1], clampf(s / maxf(d, 0.001), 0.0, 1.0))
			s -= d
		return pts[0]

	func heading(s: float) -> Vector2:
		return (place(s + 2.0) - place(s - 2.0)).normalized()


class Hit:
	var edge: Edge
	var seg := 0
	var at := Vector2.ZERO
	var t := 1e9


var nodes := PackedVector2Array()
var at_node: Array[PackedInt32Array] = [] ## the edges that meet there
var edges: Array[Edge] = []
var level_of := {} ## node -> fixed height, if it has one
var why := {} ## what was turned down, and for which reason
var _cells := {}
var _node_cells := {}


func add_node(p: Vector2) -> int:
	nodes.append(p)
	at_node.append(PackedInt32Array())
	var c := Vector2i((p / CELL).floor())
	if not _node_cells.has(c):
		_node_cells[c] = PackedInt32Array()
	_node_cells[c].append(nodes.size() - 1)
	return nodes.size() - 1


func add_edge(a: int, b: int, cls: int, pts: PackedVector2Array, free := false) -> Edge:
	var e := Edge.new()
	e.id = edges.size()
	e.a = a
	e.b = b
	e.cls = cls
	e.pts = pts
	e.pts[0] = nodes[a]
	e.pts[-1] = nodes[b]
	e.free = free
	edges.append(e)
	at_node[a].append(e.id)
	at_node[b].append(e.id)
	for k in pts.size() - 1:
		for c in _around(pts[k], pts[k + 1], 0.0):
			if not _cells.has(c):
				_cells[c] = []
			_cells[c].append(Vector2i(e.id, k))
	return e


func remove(e: Edge) -> void:
	e.gone = true
	for n: int in [e.a, e.b]:
		var k := at_node[n].find(e.id)
		if k >= 0:
			at_node[n].remove_at(k)


## Cut an edge in two at a point of its segment `seg`.
func split(e: Edge, seg: int, p: Vector2) -> int:
	var n := add_node(p)
	var first := e.pts.slice(0, seg + 1)
	var second := e.pts.slice(seg + 1)
	if first[-1].distance_to(p) < 2.0 and first.size() > 1:
		first.resize(first.size() - 1)
	if second[0].distance_to(p) < 2.0 and second.size() > 1:
		second = second.slice(1)
	first.append(p)
	second.insert(0, p)
	remove(e)
	add_edge(e.a, n, e.cls, first, e.free).region = e.region
	add_edge(n, e.b, e.cls, second, e.free).region = e.region
	return n


func split_at(e: Edge, s: float) -> int:
	for k in e.pts.size() - 1:
		var d := e.pts[k].distance_to(e.pts[k + 1])
		if s <= d or k == e.pts.size() - 2:
			return split(e, k, e.pts[k].lerp(e.pts[k + 1], clampf(s / d, 0.0, 1.0)))
		s -= d
	return -1


static func _around(p: Vector2, q: Vector2, more: float) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var lo := Vector2i(((p.min(q) - Vector2(more, more)) / CELL).floor())
	var hi := Vector2i(((p.max(q) + Vector2(more, more)) / CELL).floor())
	for x in range(lo.x, hi.x + 1):
		for y in range(lo.y, hi.y + 1):
			out.append(Vector2i(x, y))
	return out


func near_node(p: Vector2, r: float, but := -1) -> int:
	var best := -1
	for c in _around(p, p, r):
		for n: int in _node_cells.get(c, PackedInt32Array()):
			if n != but and not at_node[n].is_empty() and nodes[n].distance_to(p) < r:
				r = nodes[n].distance_to(p)
				best = n
	return best


func _seg(v: Vector2i) -> Edge:
	return edges[v.x]


## The first road on the ground that a straight line meets. What meets at `from` does
## not count while it is still close to it.
func first_hit(p: Vector2, q: Vector2, from := -1) -> Hit:
	var best: Hit = null
	for c in _around(p, q, 0.0):
		for v: Vector2i in _cells.get(c, []):
			var e := edges[v.x]
			if e.gone or e.free:
				continue
			var x: Variant = Geometry2D.segment_intersects_segment(p, q, e.pts[v.y], e.pts[v.y + 1])
			if x == null:
				continue
			if from >= 0 and (e.a == from or e.b == from) and nodes[from].distance_to(x) < 9.0:
				continue
			var t := p.distance_to(x)
			if best == null or t < best.t:
				best = Hit.new()
				best.edge = e
				best.seg = v.y
				best.at = x
				best.t = t
	return best


## How far the nearest road on the ground is, leaving out those at two crossings.
func off_road(p: Vector2, most: float, but_a := -1, but_b := -1, high := false) -> float:
	var best := most
	for c in _around(p, p, most):
		for v: Vector2i in _cells.get(c, []):
			var e := edges[v.x]
			if e.gone or e.free and not high:
				continue
			if but_a >= 0 and (e.a == but_a or e.b == but_a) or but_b >= 0 and (e.a == but_b or e.b == but_b):
				continue
			best = minf(best, Geometry2D.get_closest_point_to_segment(p, e.pts[v.y], e.pts[v.y + 1]).distance_to(p))
	return best


## The nearest point of a road on the ground, or INF.
func nearest(p: Vector2, most: float) -> Vector2:
	var out := Vector2.INF
	for c in _around(p, p, most):
		for v: Vector2i in _cells.get(c, []):
			var e := edges[v.x]
			if e.gone or e.free:
				continue
			var q := Geometry2D.get_closest_point_to_segment(p, e.pts[v.y], e.pts[v.y + 1])
			if q.distance_to(p) < most:
				most = q.distance_to(p)
				out = q
	return out


## Where a road coming from `p` can best join the others: an old or a new crossing.
func doorway(want: Vector2, p: Vector2, most: float) -> int:
	var best := 1e9
	var node := -1
	var hit := Hit.new()
	var seen := {}
	for c in _around(want, want, most):
		for v: Vector2i in _cells.get(c, []):
			var e := edges[v.x]
			if e.gone or e.free or e.cls <= RAMP or e.cls == PIER or seen.has(v):
				continue
			seen[v] = true
			for q: Vector2 in [e.pts[v.y], (e.pts[v.y] + e.pts[v.y + 1]) * 0.5]:
				var dir := (p - q).normalized()
				var bad := q.distance_to(want) + q.distance_to(p) * 0.5
				if bad >= best or q.distance_to(want) > most:
					continue
				var n := near_node(q, 34.0)
				if n >= 0:
					if nodes[n].distance_to(q) < 12.0 and (e.a == n or e.b == n) and room_at(n, dir, 0.95):
						best = bad
						node = n
				elif absf((e.pts[v.y + 1] - e.pts[v.y]).normalized().dot(dir)) < 0.6:
					best = bad
					node = -1
					hit.edge = e
					hit.seg = v.y
					hit.at = q
	if node >= 0 or best > 1e8:
		return node
	return split(hit.edge, hit.seg, hit.at)


## Which way an edge leaves a crossing.
func leaves(n: int, e: Edge) -> Vector2:
	var far := 14.0
	if e.a == n and (e.b != n or true):
		for k in range(1, e.pts.size()):
			if e.pts[k].distance_to(nodes[n]) >= far or k == e.pts.size() - 1:
				return (e.pts[k] - nodes[n]).normalized()
	for k in range(e.pts.size() - 2, -1, -1):
		if e.pts[k].distance_to(nodes[n]) >= far or k == 0:
			return (e.pts[k] - nodes[n]).normalized()
	return Vector2.RIGHT


func room_at(n: int, dir: Vector2, least := 0.9) -> bool:
	if at_node[n].size() >= 4:
		return false
	for id in at_node[n]:
		if absf(leaves(n, edges[id]).angle_to(dir)) < least:
			return false
	return true


func _no(reason: String) -> int:
	why[reason] = why.get(reason, 0) + 1
	return -1


func _meet(hit: Hit, dir: Vector2, last: int) -> int:
	var e := hit.edge
	if e.cls == HIGHWAY or e.cls == RAMP or e.cls == PIER:
		return _no("highway")
	var n := near_node(hit.at, SNAP)
	if n >= 0 and n != last and (e.a == n or e.b == n):
		if last >= 0 and nodes[last].distance_to(nodes[n]) < 30.0:
			return _no("too soon")
		if room_at(n, -dir):
			return n
	if last >= 0 and nodes[last].distance_to(hit.at) < 30.0:
		return _no("too soon")
	if n >= 0:
		return _beside(e, hit.at, n, dir, last)
	var along := (e.pts[hit.seg + 1] - e.pts[hit.seg]).normalized()
	if absf(along.dot(dir)) > 0.74:
		return _no("slanting")
	return split(e, hit.seg, hit.at)


## That crossing is full: meet the road a little further along it.
func _beside(e: Edge, at: Vector2, n: int, dir: Vector2, last: int) -> int:
	var l := e.length()
	var from := 0.0
	if e.b == n:
		from = l
	elif e.a != n:
		return _no("beside another road")
	var s := SNAP + 3.0
	var where := e.place(absf(from - s))
	# On this side of the crossing, or is it on the other one?
	if e.a == e.b or l < s + SNAP + 3.0 or where.distance_to(at) > SNAP + 12.0:
		return _no("full")
	if last >= 0 and nodes[last].distance_to(where) < 34.0 or near_node(where, SNAP) >= 0 or absf(e.heading(absf(from - s)).dot(dir)) > 0.74:
		return _no("full")
	return split_at(e, absf(from - s))


## Lay a road along a path. `dead` says how long a loose end has to be to stay; 0
## cuts every loose end back to the last crossing. `gap` is how near it may run
## beside another road.
func lay(path: PackedVector2Array, cls: int, dead := 0.0, gap := 34.0, from := -1, region := -1) -> Array[Edge]:
	var made: Array[Edge] = []
	var last := from
	var cur := PackedVector2Array([nodes[from] if from >= 0 else path[0]])
	var loose_start := from < 0
	for k in path.size() - 1:
		var p := cur[-1]
		var q := path[k + 1]
		for tries in 6:
			if p.distance_to(q) < 0.5:
				break
			var dir := (q - p).normalized()
			var hit := first_hit(p, q, last)
			if hit == null:
				cur.append(q)
				break
			var before := cur[maxi(cur.size() - 2, 0)]
			var way := (hit.at - before).normalized() if before.distance_to(hit.at) > 6.0 else dir
			var n := _meet(hit, way, last)
			if n < 0:
				_end(made, last, cur, cls, dead, gap, loose_start, region)
				last = -1
				loose_start = true
				cur = PackedVector2Array([hit.at + dir * 0.5])
				p = cur[0]
				continue
			var near := maxf(9.0, nodes[n].distance_to(hit.at) * 1.5)
			while cur.size() > 1 and cur[-1].distance_to(nodes[n]) < near:
				cur.resize(cur.size() - 1)
			cur.append(nodes[n])
			if last >= 0:
				_try(made, last, n, cls, cur, gap, region)
			elif dead > 0.0 and loose_start and _long(cur) >= dead:
				_try(made, add_node(cur[0]), n, cls, cur, gap, region)
			loose_start = false
			last = n
			cur = PackedVector2Array([nodes[n]])
			p = nodes[n]
			if not room_at(n, dir, 0.8):
				last = -1
				loose_start = true
				cur = PackedVector2Array([nodes[n] + dir * 12.0])
				p = cur[0]
			if (q - p).dot(dir) < 3.0:
				break
	_end(made, last, cur, cls, dead, gap, loose_start, region)
	return made


static func _long(pts: PackedVector2Array) -> float:
	var l := 0.0
	for k in pts.size() - 1:
		l += pts[k].distance_to(pts[k + 1])
	return l


func _end(made: Array[Edge], last: int, cur: PackedVector2Array, cls: int, dead: float, gap: float, _loose: bool, region: int) -> void:
	if last < 0 or dead <= 0.0 or cur.size() < 2:
		return
	# Back from whatever is close to the end.
	while cur.size() > 2 and off_road(cur[-1], 46.0, last) < 46.0:
		cur.resize(cur.size() - 1)
	if _long(cur) < dead or off_road(cur[-1], 46.0, last) < 46.0:
		_no("loose end")
		return
	_try(made, last, add_node(cur[-1]), cls, cur, gap, region)


func _try(made: Array[Edge], a: int, b: int, cls: int, pts: PackedVector2Array, gap: float, region: int) -> void:
	if a == b:
		_no("round to itself")
		return
	for id in at_node[a]: # the same two crossings once more, and hardly another way
		var o := edges[id]
		if (o.a == b or o.b == b) and absf(o.length() - _long(pts)) < 60.0:
			_no("there already")
			return
	var l := _long(pts)
	var e := Edge.new()
	e.pts = pts
	var s := 18.0
	while s < l - 18.0:
		# Near its ends it has to come close to what it meets there.
		var room := minf(gap, minf(s if at_node[a].size() > 0 else gap, l - s if at_node[b].size() > 0 else gap) * 0.55)
		if off_road(e.place(s), room, a, b) < room:
			_no("too close, class %d" % cls)
			return
		s += 12.0
	made.append(add_edge(a, b, cls, pts))
	made[-1].region = region


# ------------------------------------------------------------ putting it in order

## Take away loose ends shorter than `keep`, and what hangs together with nothing.
func tidy(keep: float) -> void:
	var again := true
	while again:
		again = false
		for e in edges:
			if e.gone or e.free or e.cls == RAMP or e.cls == PIER:
				continue
			var ends := int(at_node[e.a].size() == 1) + int(at_node[e.b].size() == 1)
			if ends > 0 and (e.length() < keep or e.cls == AVENUE or ends == 2):
				remove(e)
				again = true
	var seen := PackedInt32Array()
	seen.resize(nodes.size())
	var best := 0
	var most := 0
	var mark := 0
	for n in nodes.size():
		if seen[n] != 0 or at_node[n].is_empty():
			continue
		mark += 1
		var open := PackedInt32Array([n])
		var many := 0
		seen[n] = mark
		while not open.is_empty():
			var m := open[open.size() - 1]
			open.remove_at(open.size() - 1)
			many += 1
			for id in at_node[m]:
				for o: int in [edges[id].a, edges[id].b]:
					if seen[o] == 0:
						seen[o] = mark
						open.append(o)
		if many > most:
			most = many
			best = mark
	for e in edges:
		if not e.gone and seen[e.a] != best:
			remove(e)


## Two roads of one kind that meet where nothing else does are one road.
func join_up() -> void:
	for n in nodes.size():
		if at_node[n].size() != 2 or level_of.has(n):
			continue
		var e := edges[at_node[n][0]]
		var f := edges[at_node[n][1]]
		if e == f or e.cls != f.cls or e.free or f.free or e.cls <= RAMP or e.cls == PIER or e.a == e.b or f.a == f.b:
			continue
		var p := e.pts.duplicate()
		var q := f.pts.duplicate()
		if e.b != n:
			p.reverse()
		if f.a != n:
			q.reverse()
		var a := e.a if e.b == n else e.b
		var b := f.b if f.a == n else f.a
		if a == b:
			continue
		p.append_array(q.slice(1))
		remove(e)
		remove(f)
		add_edge(a, b, e.cls, p).region = e.region


## A road stays of one kind until the next crossing, for an avenue that turns into a lane in
## a bend has no good shape. Where two kinds meet and nothing else, the avenue gives way to
## the smaller road, and of two others the shorter one becomes what the longer one is. Two
## that double back on each other there lead nowhere one could not go before, and are taken
## away.
func one_kind() -> void:
	var changed := 0
	var gone := 0
	for turn in 8:
		var some := false
		for n in nodes.size():
			if at_node[n].size() != 2:
				continue
			var e := edges[at_node[n][0]]
			var f := edges[at_node[n][1]]
			if e.cls == f.cls or e.free or f.free or HIGHWAY in [e.cls, f.cls] or PIER in [e.cls, f.cls]:
				continue
			some = true
			var bend := absf(angle_difference(leaves(n, e).angle(), leaves(n, f).angle()))
			if RAMP not in [e.cls, f.cls] and bend < 1.15 and _way_round(e, f):
				remove(e)
				remove(f)
				gone += 1
				continue
			var mine := e
			var other := f
			if RAMP in [e.cls, f.cls]:
				if e.cls == RAMP:
					mine = f
					other = e
			elif f.cls == AVENUE or e.cls != AVENUE and f.length() < e.length():
				mine = f
				other = e
			changed += 1
			remove(mine)
			var a := mine.a
			var b := mine.b
			var pts := mine.pts
			if other.cls == RAMP and (other.b == n) != (a == n): # one goes on the way the ramp does
				pts.reverse()
				a = mine.b
				b = mine.a
			add_edge(a, b, other.cls, pts).region = mine.region
			if other.cls == RAMP:
				_one_ramp(n)
		join_up()
		if not some:
			break
	print("  %d roads made one kind up to the next crossing, %d pairs that doubled back taken away" % [changed, gone])


## Whether one can still get from the far end of the one road to that of the other when both
## are gone, or one of them leads nowhere else.
func _way_round(e: Edge, f: Edge) -> bool:
	var n := e.a if e.a == f.a or e.a == f.b else e.b
	var from := e.a + e.b - n
	var to := f.a + f.b - n
	if at_node[from].size() == 1 or at_node[to].size() == 1:
		return true
	var seen := {from: true}
	var open: Array[int] = [from]
	while not open.is_empty() and seen.size() < 4000:
		var m: int = open.pop_front()
		if m == to:
			return true
		for id in at_node[m]:
			if id == e.id or id == f.id:
				continue
			for o: int in [edges[id].a, edges[id].b]:
				if not seen.has(o):
					seen[o] = true
					open.append(o)
	return false


## Two ramps that go on in each other are one, and it goes round in a curve there.
func _one_ramp(n: int) -> void:
	var e := edges[at_node[n][0]]
	var f := edges[at_node[n][1]]
	if e.b != n:
		var swap := e
		e = f
		f = swap
	var p := e.pts.duplicate()
	var q := f.pts.duplicate()
	while p.size() > 2 and p[-1].distance_to(nodes[n]) < 16.0:
		p.resize(p.size() - 1)
	while q.size() > 2 and q[0].distance_to(nodes[n]) < 16.0:
		q = q.slice(1)
	if q.size() == 2 and q[0].distance_to(nodes[n]) < 1.0 and q[0].distance_to(q[1]) > 24.0:
		q[0] = q[0].move_toward(q[1], 14.0)
	var from := p[-1]
	var to := q[0]
	for k in range(1, 4): # between the two, drawn towards the corner
		var t := k / 4.0
		p.append(from.lerp(nodes[n], t).lerp(nodes[n].lerp(to, t), t))
	p.append_array(q)
	remove(e)
	remove(f)
	add_edge(e.a, f.b, RAMP, p)


## A road that ends right beside another one is led into it, or taken away if it is no
## more than a stub.
func finish_ends() -> void:
	var joined := 0
	var cut := 0
	for n in nodes.size():
		if at_node[n].size() != 1:
			continue
		var e := edges[at_node[n][0]]
		if e.gone or e.cls in [HIGHWAY, RAMP, PIER]:
			continue
		var other := e.b if e.a == n else e.a
		var best: Edge = null
		var seg := 0
		var where := Vector2.ZERO
		var least := 1e9
		for c in _around(nodes[n], nodes[n], 40.0):
			for v: Vector2i in _cells.get(c, []):
				var f := edges[v.x]
				if f.gone or f == e or f.cls <= RAMP or f.cls == PIER:
					continue
				var q := Geometry2D.get_closest_point_to_segment(nodes[n], f.pts[v.y], f.pts[v.y + 1])
				var d := q.distance_to(nodes[n]) - HALF[f.cls] - WALK[f.cls] - (9.5 + WALK[e.cls] if e.cls in [STREET, LANE] else HALF[e.cls])
				if d < 3.0 and d < least:
					least = d
					best = f
					seg = v.y
					where = q
		if best == null:
			continue
		var into := near_node(where, 16.0, n)
		if into == other or nodes[other].distance_to(where) < 34.0:
			remove(e)
			cut += 1
			continue
		if into < 0:
			into = split(best, seg, where)
		var pts := e.pts.duplicate()
		if e.b == n:
			pts.append(nodes[into])
		else:
			pts.insert(0, nodes[into])
		var out := (nodes[other] - nodes[into]).normalized() if pts.size() < 3 else ((pts[-3] if e.b == n else pts[2]) - nodes[into]).normalized()
		remove(e)
		if room_at(into, out, 0.7):
			add_edge(e.a if e.b == n else into, into if e.b == n else e.b, e.cls, pts).region = e.region
			joined += 1
		else:
			cut += 1
	print("  %d ends led into the road beside them, %d stubs taken away" % [joined, cut])


## What laying roads piece by piece has left behind: roads that turn back on themselves right
## at a crossing, crossings that lie on a road which knows nothing of them, and roads that
## run across each other as if the other were not there.
func mend() -> void:
	var folded := 0
	for e: Edge in edges.duplicate():
		if e.gone or e.cls <= RAMP or e.cls == PIER:
			continue
		var pts := e.pts.duplicate()
		for last in 2:
			var turn := 0 # where it turns back
			var gone := 0.0
			for p in range(1, pts.size() - 1):
				gone += pts[p - 1].distance_to(pts[p])
				if gone > 70.0:
					break
				if (pts[p] - pts[p - 1]).normalized().dot((pts[p + 1] - pts[p]).normalized()) < -0.3:
					turn = p
			if turn > 0:
				for p in turn:
					pts.remove_at(1)
				while pts.size() > 2 and (pts[1].distance_to(pts[0]) < 14.0 or (pts[1] - pts[0]).normalized().dot((pts[2] - pts[1]).normalized()) < 0.7):
					pts.remove_at(1)
			pts.reverse()
		if pts.size() < e.pts.size():
			remove(e)
			add_edge(e.a, e.b, e.cls, pts, e.free).region = e.region
			folded += 1
	var on_it := 0
	for n in nodes.size():
		if at_node[n].is_empty():
			continue
		var high := false
		for id in at_node[n]:
			high = high or edges[id].free or edges[id].cls <= RAMP or edges[id].cls == PIER
		if high:
			continue
		var where := _road_under(nodes[n], n)
		if where.x >= 0:
			_through(edges[where.x], where.y, n)
			on_it += 1
	var across := 0
	var k := 0
	while k < edges.size(): # those that are split go on at the end of the list
		var e := edges[k]
		k += 1
		if e.gone or e.free or e.cls <= RAMP or e.cls == PIER:
			continue
		for m in e.pts.size() - 1:
			var hit := _across(e, m)
			if hit == null:
				continue
			var f := hit.edge
			var n := near_node(hit.at, 9.0)
			if n < 0:
				n = add_node(hit.at)
			if f.a != n and f.b != n:
				_through(f, hit.seg, n)
			if e.a != n and e.b != n:
				_through(e, m, n)
			across += 1
			_no_twins(n)
			break
		if across > 40:
			push_error("roads that cross again and again")
			break
	print("  %d roads unfolded, %d crossings joined to the road they lay on, %d new ones where roads ran across each other" % [folded, on_it, across])


## Of two short roads between the same two crossings one is enough.
func _no_twins(n: int) -> void:
	for id: int in at_node[n].duplicate():
		for other: int in at_node[n].duplicate():
			var e := edges[id]
			var f := edges[other]
			if id == other or e.gone or f.gone or e.a + e.b != f.a + f.b or e.a != f.a and e.a != f.b or e.length() > 70.0 or f.length() > 70.0:
				continue
			remove(f if e.cls <= f.cls else e)


## The road on the ground, and which piece of it, that a crossing lies on without belonging to it.
func _road_under(p: Vector2, n: int) -> Vector2i:
	for c in _around(p, p, 6.0):
		for v: Vector2i in _cells.get(c, []):
			var e := edges[v.x]
			if e.gone or e.free or e.cls <= RAMP or e.cls == PIER or e.a == n or e.b == n:
				continue
			if Geometry2D.get_closest_point_to_segment(p, e.pts[v.y], e.pts[v.y + 1]).distance_to(p) < 4.0:
				return v
	return Vector2i(-1, -1)


## The next road that a piece of another runs across without a crossing.
func _across(e: Edge, m: int) -> Hit:
	for c in _around(e.pts[m], e.pts[m + 1], 0.0):
		for v: Vector2i in _cells.get(c, []):
			var f := edges[v.x]
			if f == e or f.gone or f.free or f.cls <= RAMP or f.cls == PIER:
				continue
			var x: Variant = Geometry2D.segment_intersects_segment(e.pts[m], e.pts[m + 1], f.pts[v.y], f.pts[v.y + 1])
			if x == null:
				continue
			var at: Vector2 = x
			var known := false
			for n: int in [e.a, e.b]:
				known = known or (n == f.a or n == f.b) and nodes[n].distance_to(at) < 9.0
			if known:
				continue
			var hit := Hit.new()
			hit.edge = f
			hit.seg = v.y
			hit.at = at
			return hit
	return null


## Lead a road through a crossing that is there already.
func _through(e: Edge, seg: int, n: int) -> void:
	var first := e.pts.slice(0, seg + 1)
	var second := e.pts.slice(seg + 1)
	while first.size() > 1 and first[-1].distance_to(nodes[n]) < 5.0:
		first.resize(first.size() - 1)
	while second.size() > 1 and second[0].distance_to(nodes[n]) < 5.0:
		second = second.slice(1)
	first.append(nodes[n])
	second.insert(0, nodes[n])
	remove(e)
	add_edge(e.a, n, e.cls, first, e.free).region = e.region
	add_edge(n, e.b, e.cls, second, e.free).region = e.region


static func smooth(raw: PackedVector2Array, step: float, closed := false) -> PackedVector2Array:
	# Through every point, evenly spaced.
	var out := PackedVector2Array()
	var n := raw.size()
	for k in (n if closed else n - 1):
		var p0 := raw[(k - 1 + n) % n] if closed or k > 0 else raw[0] * 2.0 - raw[1]
		var p1 := raw[k]
		var p2 := raw[(k + 1) % n]
		var p3 := raw[(k + 2) % n] if closed or k < n - 2 else raw[n - 1] * 2.0 - raw[n - 2]
		var many := maxi(roundi(p1.distance_to(p2) / step), 1)
		for m in many:
			out.append(p1.cubic_interpolate(p2, p0, p3, float(m) / many))
	if not closed:
		out.append(raw[n - 1])
	return out


func paint(img: Image, half: float, px: float) -> void:
	var cols: Array[Color] = [Color("ff5a3c"), Color("ffa63c"), Color("ffe08a"), Color("f4f4f4"), Color("cfd6e0"), Color("ffd0ff"), Color("8a5a30"), Color("60e0ff")]
	for cls: int in [6, 4, 3, 5, 2, 7, 1, 0]:
		for e in edges:
			if e.gone or e.cls != cls:
				continue
			for k in e.pts.size() - 1:
				var d := e.pts[k].distance_to(e.pts[k + 1])
				for m in int(d * px) + 1:
					var p := (e.pts[k].lerp(e.pts[k + 1], m / (d * px + 0.001)) + Vector2(half, half)) * px
					img.set_pixelv(Vector2i(p).clamp(Vector2i.ZERO, img.get_size() - Vector2i.ONE * 2), cols[cls])
					if cls in [0, 2]:
						img.set_pixelv(Vector2i(p + Vector2(1, 0)).clamp(Vector2i.ZERO, img.get_size() - Vector2i.ONE * 2), cols[cls])
