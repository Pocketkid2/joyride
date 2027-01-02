extends RefCounted
## Gives the roads their heights. They follow the land as far as their steepest slope
## allows, go over or under each other where they have to, become bridges where the land
## or the water is far below, and everywhere else the land is dug or filled to meet them.

const Land := preload("res://tools/world/land.gd")
const Net := preload("res://tools/world/net.gd")
const Layout := preload("res://tools/world/layout.gd")

const STEEPEST: Array[float] = [0.052, 0.08, 0.105, 0.24, 0.23, 0.145, 0.27, 0.01] ## by class
const IN_CITY := 0.06 ## where the city lies on its plain
const UPHILL := 0.2 ## for the roads from the city into the suburbs above it
const LEVEL := 0.017 ## and on a crossing: that is nearly flat, whatever leads up to it
const EVERY := 11.0 ## metres between the points of a road
const OFTEN := 5.5 ## and of a ramp, which may turn about in a loop
const RAISED := 7.4
const OVER := 6.7 ## from one road to the one that crosses above it
const BANK := 0.55 ## how steep the earth beside a road may be
const CLEAR := 19.0 ## so far from the middle of the freeway a ramp has left it behind, see Gore.NOSE
const OVER_WATER := 6.4 ## above a channel with walls: boats go through below, and people along the wall
const DEEP := -4.0 ## where the sea bed is lower than this a street does not go on solid ground
const BRIDGED := 1.1 ## half as wide as this a brook has to be for a bridge; a smaller one goes through a pipe
const OVER_RIVER := 2.3 ## above the water of a river, so that one can wade through below
const OVER_PIPE := 1.2

var land: Land
var lay: Layout
var net: Net
var edges: Array[Net.Edge] = [] ## those that are left, in the order they are kept in
var heights: Array[PackedFloat32Array] = [] ## for each its points' heights
var decks: Array[PackedByteArray] = [] ## and for each piece between two points whether it is a bridge
var banks: Array[PackedFloat32Array] = [] ## how much each point falls to the right, see _bank
var _ring_y := PackedFloat32Array()
var _flat: Array[PackedByteArray] = [] ## the pieces of each road that belong to a crossing
var _must := {} ## edge -> its pieces that have to be bridges, whatever the land does
var rivers: RefCounted ## see Streams
var fords: Array[Array] = [] ## where a road and a river meet: number of the road, where, number of the river's point before it


func _init(p_lay: Layout, p_rivers: RefCounted) -> void:
	lay = p_lay
	rivers = p_rivers
	land = lay.land
	net = lay.net
	for e in net.edges:
		if not e.gone:
			edges.append(e)
	var room := _crossings()
	for e in edges:
		_even(e, room[e.a], room[e.b])
		_ease(e)
	for e in edges:
		_flat.append(_level_pieces(e, room[e.a], room[e.b]))
	_find_fords()
	_grade_ring()
	_ring_worst()
	_solve()
	_find_decks()
	var before := land.h.duplicate()
	_dig()
	if _ground_ends():
		land.h = before
		_dig()
	_round_bridges()
	for e in edges:
		banks.append(_bank(e))


## A bridge has no land below it that would even out its bends: where it is steep, a sharp
## bend would be a step on the inside. There it goes round in three smaller ones.
func _round_bridges() -> void:
	var many := 0
	for q in edges.size():
		var e := edges[q]
		var half: float = Net.HALF[e.cls] + Net.WALK[e.cls]
		for k in range(e.pts.size() - 2, 0, -1):
			if decks[q][k] == 0 and decks[q][k - 1] == 0:
				continue
			var a := e.pts[k] - e.pts[k - 1]
			var b := e.pts[k + 1] - e.pts[k]
			var ya := heights[q][k - 1]
			var y := heights[q][k]
			var yb := heights[q][k + 1]
			if absf(tan(a.angle_to(b) * 0.5)) * half * absf((y - ya) / a.length() + (yb - y) / b.length()) < 0.15:
				continue
			var mid := e.pts[k]
			var from := mid - a * 0.33
			var to := mid + b * 0.33
			var y0 := lerpf(y, ya, 0.33)
			var y1 := lerpf(y, yb, 0.33)
			for t: float in [1.0, 0.67, 0.33, 0.0]:
				var p := from.lerp(mid, t).lerp(mid.lerp(to, t), t)
				var h := lerpf(lerpf(y0, y, t), lerpf(y, y1, t), t)
				if t == 1.0:
					e.pts[k] = p
					heights[q][k] = h
				else:
					e.pts.insert(k, p)
					heights[q].insert(k, h)
					decks[q].insert(k, maxi(decks[q][k - 1], decks[q][k]))
			many += 1
	print("  %d steep bends on bridges made rounder" % many)


## Fast roads lean into their bends, all others are level from side to side. It begins
## and ends some way from a crossing, and the freeway is level as long as a ramp runs
## along with it.
func _bank(e: Net.Edge) -> PackedFloat32Array:
	var n := e.pts.size()
	var out := PackedFloat32Array()
	out.resize(n)
	var speed: float = [36.0, 15.0, 0.0, 0.0, 0.0, 19.0, 0.0, 0.0][e.cls]
	if speed == 0.0 or n < 9:
		return out
	var raw := PackedFloat32Array()
	raw.resize(n)
	for k in range(1, n - 1):
		var a := maxi(k - 3, 0)
		var b := mini(k + 3, n - 1)
		var turn := (e.pts[k] - e.pts[a]).angle_to(e.pts[b] - e.pts[k])
		var long := (e.pts[k].distance_to(e.pts[a]) + e.pts[b].distance_to(e.pts[k])) * 0.5
		raw[k] = clampf(0.5 * turn / long * speed * speed / 9.8, -0.075, 0.075)
	for k in n:
		var sum := 0.0
		for m in range(-4, 5):
			sum += raw[clampi(k + m, 0, n - 1)]
		var lean := sum / 9.0
		if e.cls == Net.HIGHWAY:
			lean *= smoothstep(16.0, 22.0, minf(k, n - 1 - k))
		elif e.cls == Net.RAMP:
			lean *= smoothstep(3.0, 9.0, minf(k, n - 1 - k)) * float(_from_ring(e.pts[k]) > CLEAR)
		else:
			lean *= smoothstep(2.0, 6.0, minf(k, n - 1 - k))
		out[k] = 0.0 if absf(lean) < 0.006 else roundf(lean * 1024.0) / 1024.0
	return out


## How far from each crossing its roads reach into each other. So far they are level.
func _crossings() -> PackedFloat32Array:
	var at: Array[Array] = []
	at.resize(net.nodes.size())
	for e in edges:
		if e.cls == Net.HIGHWAY or e.cls == Net.PIER:
			continue
		at[e.a].append([e, (e.pts[1] - e.pts[0]).normalized()])
		at[e.b].append([e, (e.pts[-2] - e.pts[-1]).normalized()])
	var out := PackedFloat32Array()
	out.resize(at.size())
	for n in at.size():
		var there := at[n]
		if there.size() == 1 and there[0][0].cls in [Net.STREET, Net.LANE]:
			out[n] = 12.0 # the turning place at its end
		for i in there.size():
			for j in there.size():
				if i == j or there.size() == 2 and there[0][1].dot(there[1][1]) < -0.5:
					continue
				var a: int = there[i][0].cls
				var b: int = there[j][0].cls
				if a == Net.RAMP and b == Net.RAMP:
					continue
				var c: float = there[i][1].dot(there[j][1])
				var s := maxf(absf(there[i][1].cross(there[j][1])), 0.45)
				if c < -0.93:
					continue
				var wide: float = Net.HALF[b] + Net.WALK[b] + (Net.HALF[a] + Net.WALK[a]) * maxf(c, 0.0)
				out[n] = maxf(out[n], clampf(wide / s + 1.5, 7.0, 27.0))
	return out


## Points every so often, and one where each crossing ends.
static func _even(e: Net.Edge, ra: float, rb: float) -> void:
	var l := e.length()
	var every := OFTEN if e.cls == Net.RAMP else EVERY
	var marks := PackedFloat32Array([0.0])
	if ra + rb + 6.0 < l:
		var from := 0.0
		for part: float in [ra, l - ra - rb, rb]:
			var n := maxi(roundi(part / every), 1) if part > 0.0 else 0
			for m in range(1, n + 1):
				marks.append(from + part * m / n)
			from += part
	else:
		var n := maxi(roundi(l / every), 1)
		for m in range(1, n + 1):
			marks.append(l * m / n)
	var out := PackedVector2Array([e.pts[0]])
	var k := 0
	var done := 0.0
	for m in range(1, marks.size() - 1):
		var want := marks[m]
		while k < e.pts.size() - 2 and done + e.pts[k].distance_to(e.pts[k + 1]) < want:
			done += e.pts[k].distance_to(e.pts[k + 1])
			k += 1
		out.append(e.pts[k].lerp(e.pts[k + 1], clampf((want - done) / maxf(e.pts[k].distance_to(e.pts[k + 1]), 0.001), 0.0, 1.0)))
	out.append(e.pts[-1])
	e.pts = out


static func _level_pieces(e: Net.Edge, ra: float, rb: float) -> PackedByteArray:
	var out := PackedByteArray()
	var l := e.length()
	var s := 0.0
	for k in e.pts.size() - 1:
		var long := e.pts[k].distance_to(e.pts[k + 1])
		var mid := s + long * 0.5
		out.append(int(mid < ra or l - mid < rb))
		s += long
	return out


## No bend sharper than a car can take: the corners are pulled in.
static func _ease(e: Net.Edge) -> void:
	var most: float = [0.2, 0.3, 0.35, 0.55, 0.62, 0.42, 0.55, 9.0][e.cls]
	var n := e.pts.size()
	for tries in 40:
		var fine := true
		for k in range(1, n - 1):
			var a := e.pts[k] - e.pts[k - 1]
			var b := e.pts[k + 1] - e.pts[k]
			if absf(a.angle_to(b)) > most:
				fine = false
				e.pts[k] = e.pts[k].lerp((e.pts[k - 1] + e.pts[k + 1]) * 0.5, 0.45)
		if fine:
			break


# ------------------------------------------------------------ the highway

func _grade_ring() -> void:
	var n := lay.ring.size()
	var want := PackedFloat32Array()
	var low := PackedFloat32Array()
	for k in n:
		var sum := 0.0
		var least := 1e9
		for off: float in [-12.0, 0.0, 12.0]:
			var p := lay.ring[k] + Layout.right(lay.ring_way(lay.ring_at[k])) * off
			var y := land.height(p.x, p.y)
			sum += y / 3.0
			least = minf(least, y)
		var up := lay.raised(lay.ring_at[k])
		want.append(maxf(sum, 2.6) + up * RAISED)
		low.append(3.2 if least < 0.4 else 2.2)
		for f in fords:
			if edges[f[0]].cls == Net.HIGHWAY and lay.ring[k].distance_to(f[1]) < 34.0:
				low[k] = maxf(low[k], rivers.y[f[2]] + (OVER_RIVER + 0.8 if rivers.half[f[2]] > BRIDGED else OVER_PIPE + 0.4))
	# The mean of the lowest line above and the highest line below that are nowhere
	# steeper than allowed is itself nowhere steeper.
	var above := want.duplicate()
	var below := want.duplicate()
	for tries in 3:
		for m in n * 2:
			for back in 2:
				var k := (m if back == 0 else n * 2 - 1 - m) % n
				var q := (k + 1) % n if back == 0 else (k - 1 + n) % n
				var most := STEEPEST[Net.HIGHWAY] * lay.ring[k].distance_to(lay.ring[q])
				above[q] = maxf(above[q], above[k] - most)
				below[q] = minf(below[q], below[k] + most)
	for k in n:
		_ring_y.append(maxf((above[k] + below[k]) * 0.5, low[k]))
	for tries in 60:
		var last := _ring_y[n - 1]
		for k in n:
			var here := _ring_y[k]
			_ring_y[k] = maxf(here * 0.5 + (last + _ring_y[(k + 1) % n]) * 0.25, low[k])
			last = here


func _ring_worst() -> void:
	var n := lay.ring.size()
	var worst := 0.0
	var at := Vector2.ZERO
	for k in n:
		var g := absf(_ring_y[(k + 1) % n] - _ring_y[k]) / lay.ring[k].distance_to(lay.ring[(k + 1) % n])
		if g > worst:
			worst = g
			at = lay.ring[k]
	print("  highway at most %.3f steep at %s" % [worst, at])


func ring_height(p: Vector2) -> float:
	var s := lay.ring_near(p)
	var k := lay.ring_at.bsearch(s, false) - 1
	var q := (k + 1) % lay.ring.size()
	return lerpf(_ring_y[k], _ring_y[q], clampf((s - lay.ring_at[k]) / lay.ring[k].distance_to(lay.ring[q]), 0.0, 1.0))


func _from_ring(p: Vector2) -> float:
	return p.distance_to(lay.ring_place(lay.ring_near(p)))


# ------------------------------------------------------------ all the others

func _solve() -> void:
	# Every crossing is one unknown, and so is every point between.
	var many := net.nodes.size()
	var y := PackedFloat32Array()
	var want := PackedFloat32Array()
	var least := PackedFloat32Array()
	var most := PackedFloat32Array()
	var fixed := PackedByteArray()
	var where := net.nodes.duplicate()
	var chains: Array[PackedInt32Array] = []
	for e in edges:
		var c := PackedInt32Array([e.a])
		for k in range(1, e.pts.size() - 1):
			c.append(where.size())
			where.append(e.pts[k])
		c.append(e.b)
		chains.append(c)
	var total := where.size()
	y.resize(total)
	want.resize(total)
	least.resize(total)
	most.resize(total)
	fixed.resize(total)
	most.fill(1e9)
	for k in total:
		var h := land.height(where[k].x, where[k].y)
		want[k] = maxf(h, 1.0) + 0.1
		least[k] = 0.9 if h > 0.3 else 3.4
		y[k] = want[k]
	for k in edges.size():
		if edges[k].cls == Net.HIGHWAY:
			for v in chains[k]:
				y[v] = ring_height(where[v])
				fixed[v] = 1
		elif edges[k].cls == Net.PIER:
			for v in chains[k]:
				y[v] = 3.4 # as high as the streets along the water
				fixed[v] = 1
		elif edges[k].cls == Net.RAMP: # level with the highway until it is clear of it
			for v in chains[k]:
				if _from_ring(where[v]) < CLEAR:
					y[v] = ring_height(where[v])
					fixed[v] = 1
	for s in land.fields.strips: # the ways to the airstrips end there, and not below them
		var gate: Vector2 = land.fields.gate_of(s)
		for k in total:
			if where[k].distance_squared_to(gate) < 9.0:
				y[k] = land.height(where[k].x, where[k].y) + 0.05
				fixed[k] = 1
	# Over or under the highway.
	var crossings := 0
	var high := {}
	for k in edges.size():
		if edges[k].cls != Net.HIGHWAY and edges[k].cls != Net.RAMP:
			continue
		for m in edges[k].pts.size() - 1:
			for c in Net._around(edges[k].pts[m], edges[k].pts[m + 1], 0.0):
				if not high.has(c):
					high[c] = []
				high[c].append(Vector2i(k, m))
	for k in edges.size():
		var e := edges[k]
		if e.cls == Net.HIGHWAY or e.cls == Net.RAMP:
			continue
		for m in e.pts.size() - 1:
			for c in Net._around(e.pts[m], e.pts[m + 1], 0.0):
				for v: Vector2i in high.get(c, []):
					var f := edges[v.x]
					var x: Variant = Geometry2D.segment_intersects_segment(e.pts[m], e.pts[m + 1], f.pts[v.y], f.pts[v.y + 1])
					if x == null or f.cls == Net.RAMP and minf(f.pts[0].distance_to(x), f.pts[-1].distance_to(x)) < 14.0:
						continue # or there a ramp begins or ends
					crossings += 1
					var h := ring_height(x)
					var below := f.free or f.cls == Net.RAMP or lay.raised(lay.ring_near(x)) > 0.9
					_bridge(v.x if below else k, x, 13.0 if below else 17.0)
					for n in e.pts.size():
						if e.pts[n].distance_to(x) < 19.0:
							var u := chains[k][n]
							if below:
								most[u] = minf(most[u], h - 6.0)
							else:
								least[u] = maxf(least[u], h + OVER)
	_over_channels(chains, where, least)
	_over_rivers(chains, where, least)
	var links := _links(chains, where)
	print("  %d points, %d times a road goes over or under the highway, %d close neighbours" % [total, crossings, links.size()])
	# What the fixed heights leave room for ...
	var low := least.duplicate()
	var high_y := most.duplicate()
	for v in total:
		if fixed[v] == 1:
			low[v] = y[v]
			high_y[v] = y[v]
	low = _reach(low, chains, where, links, -1.0)
	high_y = _reach(high_y, chains, where, links, 1.0)
	for v in total:
		want[v] = clampf(want[v], low[v], high_y[v]) if low[v] <= high_y[v] else (low[v] + high_y[v]) * 0.5
		if fixed[v] == 1:
			want[v] = y[v]
	# ... and in it the mean of the lowest way above and the highest way below.
	var above := want.duplicate()
	var below := want.duplicate()
	above = _reach(above, chains, where, links, -1.0)
	below = _reach(below, chains, where, links, 1.0)
	for v in total:
		if fixed[v] == 0:
			y[v] = (above[v] + below[v]) * 0.5
	for tries in 26:
		var sum := PackedFloat32Array()
		var count := PackedInt32Array()
		sum.resize(many)
		count.resize(many)
		for c in chains:
			var n := c.size()
			sum[c[0]] += y[c[1]]
			count[c[0]] += 1
			sum[c[n - 1]] += y[c[n - 2]]
			count[c[n - 1]] += 1
			var last := y[c[0]]
			for k in range(1, n - 1):
				var v := c[k]
				var here := y[v]
				if fixed[v] == 0:
					y[v] = clampf(here * 0.5 + (last + y[c[k + 1]]) * 0.25, least[v], maxf(most[v], least[v]))
				last = here
		for v in many:
			if count[v] > 0 and fixed[v] == 0:
				y[v] = clampf(lerpf(y[v], sum[v] / count[v], 0.35), least[v], maxf(most[v], least[v]))
		for l in links:
			var a := int(l.x)
			var b := int(l.y)
			var off := y[a] - y[b]
			if absf(off) > l.z:
				off -= l.z * signf(off)
				if fixed[a] == 1 or fixed[b] == 1:
					if fixed[a] == 0:
						y[a] -= off
					elif fixed[b] == 0:
						y[b] += off
				else:
					y[a] -= off * 0.5
					y[b] += off * 0.5
	# That has rounded things off, also where they have to be exact. So once more.
	for v in total:
		if fixed[v] == 0:
			y[v] = clampf(y[v], low[v], high_y[v]) if low[v] <= high_y[v] else (low[v] + high_y[v]) * 0.5
	above = _reach(y, chains, where, links, -1.0)
	below = _reach(y, chains, where, links, 1.0)
	for v in total:
		if fixed[v] == 0:
			y[v] = (above[v] + below[v]) * 0.5
	var worst := {}
	for q in chains.size():
		var c := chains[q]
		var out := PackedFloat32Array()
		for k in c.size():
			out.append(roundf(y[c[k]] * 64.0) / 64.0)
			if k > 0:
				var g := absf(y[c[k]] - y[c[k - 1]]) / maxf(where[c[k]].distance_to(where[c[k - 1]]), 1.0)
				if g > worst.get(edges[q].cls, [0.0])[0]:
					worst[edges[q].cls] = [snappedf(g, 0.001), Vector2i(where[c[k]])]
		heights.append(out)
	print("  steepest by class: ", worst)


## Roads that cross a channel do so on a bridge, high enough for whoever goes along it.
func _over_channels(chains: Array[PackedInt32Array], where: PackedVector2Array, least: PackedFloat32Array) -> void:
	for q in edges.size():
		var e := edges[q]
		if e.cls not in [Net.AVENUE, Net.STREET, Net.LANE, Net.RURAL]:
			continue
		var over := 0
		var out := false # over the water, and not only up to it
		for p in e.pts:
			var s := lay.quays.at(p)
			out = out or s != Vector3.INF and s.x < -3.0 and s.z > 0.0
		if not out:
			continue
		for k in e.pts.size() - 1:
			for t: float in [0.0, 0.5]:
				var s := lay.quays.at(e.pts[k].lerp(e.pts[k + 1], t))
				if s == Vector3.INF or s.x > lay.quays.WIDE + 1.5 or s.z == 0.0:
					continue
				if not _must.has(q):
					_must[q] = PackedByteArray()
					_must[q].resize(e.pts.size())
				_must[q][k] = 1
				for m: int in [k, k + 1]:
					least[chains[q][m]] = maxf(least[chains[q][m]], OVER_WATER)
				over += 1
		if over > 0:
			print("  a road of kind %d crosses the channel at %s" % [e.cls, e.place(e.length() * 0.5)])


func _find_fords() -> void:
	var near := {}
	for n in rivers.first.size() - 1:
		for p in range(rivers.first[n], rivers.first[n + 1] - 1):
			for c in Net._around(rivers.at(p), rivers.at(p + 1), 0.0):
				if not near.has(c):
					near[c] = PackedInt32Array()
				near[c].append(p)
	for q in edges.size():
		if edges[q].cls == Net.PIER:
			continue
		var pts := edges[q].pts
		var seen := {}
		for k in pts.size() - 1:
			for c in Net._around(pts[k], pts[k + 1], 0.0):
				for p: int in near.get(c, PackedInt32Array()):
					var x: Variant = Geometry2D.segment_intersects_segment(pts[k], pts[k + 1], rivers.at(p), rivers.at(p + 1))
					if x != null and not seen.has(p):
						seen[p] = true
						fords.append([q, x, p])


## A road goes over a river on a bridge as long as that is wide where the two cross, and a
## brook goes under the road in a pipe. Beside one it lies higher than the water.
func _over_rivers(chains: Array[PackedInt32Array], where: PackedVector2Array, least: PackedFloat32Array) -> void:
	var bridges := 0
	for f in fords:
		var q: int = f[0]
		var e := edges[q]
		var half: float = rivers.half[f[2]]
		var level: float = rivers.y[f[2]]
		var n: int = rivers.of(f[2])
		var from := maxi(f[2] - 14, rivers.first[n])
		var to := mini(f[2] + 14, rivers.first[n + 1] - 2)
		var wide := Net.HALF[e.cls] + Net.WALK[e.cls] + half + 1.3
		if half > BRIDGED:
			bridges += 1
			if not _must.has(q):
				_must[q] = PackedByteArray()
				_must[q].resize(e.pts.size())
		for k in e.pts.size() - 1:
			if e.pts[k].distance_to(f[1]) > 110.0:
				continue
			var off := 1e9
			for t: float in [0.0, 0.25, 0.5, 0.75, 1.0]:
				var p := e.pts[k].lerp(e.pts[k + 1], t)
				for m in range(from, to + 1):
					off = minf(off, p.distance_to(Geometry2D.get_closest_point_to_segment(p, rivers.at(m), rivers.at(m + 1))))
			if off < wide:
				if half > BRIDGED:
					_must[q][k] = 1
				for m: int in [k, k + 1]:
					least[chains[q][m]] = maxf(least[chains[q][m]], level + (OVER_RIVER + clampf(half - 2.0, 0.0, 1.5) * 0.5 if half > BRIDGED else OVER_PIPE + half * 0.5))
	# Beside a river.
	var near := {}
	for v in where.size():
		var c := Vector2i((where[v] / 32.0).floor())
		if not near.has(c):
			near[c] = PackedInt32Array()
		near[c].append(v)
	for p in rivers.x.size():
		var c := Vector2i((rivers.at(p) / 32.0).floor())
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				for v: int in near.get(c + Vector2i(dx, dz), PackedInt32Array()):
					if where[v].distance_to(rivers.at(p)) < 16.0 + rivers.half[p]:
						least[v] = maxf(least[v], rivers.y[p] + 0.7)
	print("  %d times a road crosses a river, %d bridges" % [fords.size(), bridges])


## Points of different roads that lie so close together that one is on the other's
## pavement: they may not differ much in height. Two of them and by how much.
func _links(chains: Array[PackedInt32Array], where: PackedVector2Array) -> Array[Vector3]:
	var here := {}
	for q in chains.size():
		if edges[q].cls == Net.HIGHWAY or edges[q].cls == Net.PIER:
			continue
		for k in range(1, chains[q].size() - 1):
			var c := Vector2i((where[chains[q][k]] / 16.0).floor())
			if edges[q].cls == Net.RAMP and _from_ring(where[chains[q][k]]) < 24.0:
				continue # as high as the freeway, whatever passes below
			if not here.has(c):
				here[c] = PackedInt32Array()
			here[c].append_array([q, chains[q][k]])
	var out: Array[Vector3] = []
	for c: Vector2i in here:
		var mine: PackedInt32Array = here[c]
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				var theirs: PackedInt32Array = here.get(c + Vector2i(dx, dz), PackedInt32Array())
				for i in range(0, mine.size(), 2):
					for j in range(0, theirs.size(), 2):
						if mine[i] > theirs[j] or mine[i] == theirs[j] and theirs[j + 1] - mine[i + 1] < 3:
							continue
						var a := edges[mine[i]].cls
						var b := edges[theirs[j]].cls
						var d := where[mine[i + 1]].distance_to(where[theirs[j + 1]])
						var touch: float = Net.HALF[a] + Net.WALK[a] + Net.HALF[b] + Net.WALK[b]
						if d < touch + 5.0:
							out.append(Vector3(mine[i + 1], theirs[j + 1], 0.017 * d + 0.35 * maxf(d - touch, 0.0)))
	return out


func _bridge(q: int, x: Vector2, reach: float) -> void:
	var e := edges[q]
	if not _must.has(q):
		_must[q] = PackedByteArray()
		_must[q].resize(e.pts.size())
	for k in e.pts.size() - 1:
		if Geometry2D.get_closest_point_to_segment(x, e.pts[k], e.pts[k + 1]).distance_to(x) < reach:
			_must[q][k] = 1


## Lets every height reach along the roads as far as their steepest slopes carry it:
## with sign -1 as a floor for the others, with 1 as a ceiling.
func _reach(from: PackedFloat32Array, chains: Array[PackedInt32Array], where: PackedVector2Array, links: Array[Vector3], sign: float) -> PackedFloat32Array:
	var v := from.duplicate()
	var rise: Array[PackedFloat32Array] = []
	for q in chains.size():
		var c := chains[q]
		var r := PackedFloat32Array()
		for k in c.size() - 1:
			var most := STEEPEST[edges[q].cls]
			if edges[q].cls != Net.HIGHWAY and edges[q].cls != Net.RAMP and where[c[k]].y > 1560.0 and Land.city(where[c[k]].x, where[c[k]].y) == 1.0 and Land.blob(where[c[k]].x, where[c[k]].y, Land.SIGNAL[0], Land.SIGNAL[1], 560.0, 420.0) > 1.0:
				most = IN_CITY
			elif edges[q].cls == Net.RURAL and where[c[k]].y > 450.0 and where[c[k]].y < 1560.0 and absf(where[c[k]].x) < 3400.0:
				most = UPHILL
			r.append((LEVEL if _flat[q][k] == 1 else most) * where[c[k]].distance_to(where[c[k + 1]]))
		rise.append(r)
	for tries in 400:
		var moved := false
		for o in chains.size():
			var q := o if tries % 2 == 0 else chains.size() - 1 - o
			var c := chains[q]
			var r := rise[q]
			var n := c.size()
			var x := v[c[0]] * sign
			for k in range(1, n):
				x = minf(x + r[k - 1], v[c[k]] * sign)
				v[c[k]] = x * sign
			var first := v[c[0]]
			for k in range(n - 2, -1, -1):
				x = minf(x + r[k], v[c[k]] * sign)
				v[c[k]] = x * sign
			moved = moved or absf(v[c[0]] - first) > 0.001
		for l in links:
			var a := int(l.x)
			var b := int(l.y)
			if v[a] * sign > v[b] * sign + l.z:
				v[a] = v[b] + l.z * sign
				moved = true
			elif v[b] * sign > v[a] * sign + l.z:
				v[b] = v[a] + l.z * sign
				moved = true
		if not moved and tries > 3:
			break
	return v


func _find_decks() -> void:
	var over := 0.0
	for q in edges.size():
		var e := edges[q]
		var n := e.pts.size()
		var up := PackedByteArray()
		up.resize(n)
		for k in n:
			var h := land.height(e.pts[k].x, e.pts[k].y)
			# Streets with houses stand on solid ground, however much earth that takes, and
			# down to the beach: only where the water is deep they become bridges.
			var wet := h < (0.1 if e.cls <= Net.RAMP else DEEP)
			up[k] = int(heights[q][k] > h + ([2.6, 3.4, 10.0, 99.0, 99.0, 10.0, 6.0, 0.0][e.cls]) or wet or e.cls == Net.PIER)
		var deck := PackedByteArray()
		for k in n - 1:
			deck.append(up[k] | up[k + 1] | (_must[q][k] if _must.has(q) else 0))
		for k in range(1, deck.size() - 1): # no single gaps
			if deck[k] == 0 and deck[k - 1] == 1 and deck[k + 1] == 1:
				deck[k] = 1
		# One can turn round at the end of a street: that place is never a bridge.
		if e.cls == Net.STREET or e.cls == Net.LANE:
			var s := 0.0
			var l := e.length()
			for k in deck.size():
				var to := s + e.pts[k].distance_to(e.pts[k + 1])
				if net.at_node[e.a].size() == 1 and s < 30.0 or net.at_node[e.b].size() == 1 and l - to < 30.0:
					deck[k] = 0
				s = to
		for k in deck.size():
			if deck[k] == 1:
				over += e.pts[k].distance_to(e.pts[k + 1])
		decks.append(deck)
	var by := {}
	for q in edges.size():
		for k in decks[q].size():
			if decks[q][k] == 1:
				by[edges[q].cls] = by.get(edges[q].cls, 0.0) + edges[q].pts[k].distance_to(edges[q].pts[k + 1]) / 1000.0
	print("  %.1f km of bridges: %s" % [over / 1000.0, by])


## Where the land reaches up to a bridge after all, the road lies on it: from both ends
## of every bridge as far as that goes.
func _ground_ends() -> bool:
	var many := 0
	for q in edges.size():
		var e := edges[q]
		if e.cls == Net.PIER:
			continue
		var near := 1.5 if e.cls <= Net.RAMP else 2.6
		for back in 2:
			var solid := true # the crossing or the road before it
			for m in decks[q].size():
				var k := m if back == 0 else decks[q].size() - 1 - m
				if decks[q][k] == 0:
					solid = true
					continue
				if not solid:
					continue
				for t: float in [0.0, 0.5, 1.0]:
					var p := e.pts[k].lerp(e.pts[k + 1], t)
					var h := land.height(p.x, p.y)
					solid = solid and h > lerpf(heights[q][k], heights[q][k + 1], t) - near and h > DEEP
				if solid and not (_must.has(q) and _must[q][k] == 1):
					decks[q][k] = 0
					many += 1
				else:
					solid = false
	print("  %d pieces of bridges lie on the ground" % many)
	return many > 0


func _dig() -> void:
	const N := Land.N
	var lo := PackedFloat32Array()
	var hi := PackedFloat32Array()
	var sum := PackedFloat32Array()
	var weight := PackedFloat32Array()
	for a: PackedFloat32Array in [lo, hi, sum, weight]:
		a.resize(N * N)
	lo.fill(-1e9)
	hi.fill(1e9)
	sum.resize(N * N)
	weight.resize(N * N)
	lo.resize(N * N)
	lo.fill(-1e9)
	hi.resize(N * N)
	hi.fill(1e9)
	for q in edges.size():
		var e := edges[q]
		var flat: float = Net.HALF[e.cls] + Net.WALK[e.cls] + 3.0
		for k in e.pts.size() - 1:
			var a := e.pts[k]
			var b := e.pts[k + 1]
			var ya := heights[q][k]
			var yb := heights[q][k + 1]
			var deck := decks[q][k] == 1
			var reach := 70.0 if not deck else 26.0
			var i0 := clampi(ceili((minf(a.x, b.x) - reach + Land.HALF) / Land.STEP), 0, N - 1)
			var i1 := clampi(floori((maxf(a.x, b.x) + reach + Land.HALF) / Land.STEP), 0, N - 1)
			var j0 := clampi(ceili((minf(a.y, b.y) - reach + Land.HALF) / Land.STEP), 0, N - 1)
			var j1 := clampi(floori((maxf(a.y, b.y) + reach + Land.HALF) / Land.STEP), 0, N - 1)
			var ab := b - a
			var ll := maxf(ab.length_squared(), 0.01)
			for j in range(j0, j1 + 1):
				for i in range(i0, i1 + 1):
					var p := Vector2(i * Land.STEP - Land.HALF, j * Land.STEP - Land.HALF)
					var t := clampf((p - a).dot(ab) / ll, 0.0, 1.0)
					var d := p.distance_to(a + ab * t)
					if d > reach:
						continue
					var y := lerpf(ya, yb, t)
					var v := j * N + i
					var far := maxf(d - flat, 0.0)
					if deck: # the land stays below it
						hi[v] = minf(hi[v], y - 1.6 + far * 0.9)
						continue
					lo[v] = maxf(lo[v], y - far * BANK)
					hi[v] = minf(hi[v], y + far * BANK)
					var w := 1.0 / (d * d + 9.0)
					sum[v] += y * w
					weight[v] += w
	var moved := 0.0
	for v in N * N:
		var h := land.h[v]
		if land.coast[v] < -12.0 and lo[v] < h: # only a road's own bank goes out into the sea
			continue
		if land.fields.keeps(Vector2(v % N, v / N) * Land.STEP - Vector2(Land.HALF, Land.HALF)):
			continue
		var out := h
		if lo[v] > hi[v]:
			out = sum[v] / weight[v] if weight[v] > 0.0 else hi[v]
		else:
			out = clampf(h, lo[v], hi[v])
		moved += absf(out - h) * 256.0
		land.h[v] = out
	print("  %.1f million m3 of earth moved" % (moved / 1e6))


## How well the land meets the roads: the largest steps left beside them.
func check() -> void:
	var bad := 0
	var worst := 0.0
	var at := Vector2.ZERO
	for q in edges.size():
		for k in edges[q].pts.size() - 1:
			if decks[q][k] == 1:
				continue
			var p := edges[q].pts[k]
			var d := absf(land.height(p.x, p.y) - heights[q][k])
			bad += int(d > 1.5)
			if d > worst:
				worst = d
				at = p
	print("  land and road differ by more than 1.5 m at %d points, at most %.1f m at %s" % [bad, worst, at])
