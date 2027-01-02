extends RefCounted
## The rivers. Rain falls on the mountains, and this finds the way the water takes from
## everywhere up there down to the sea: along the canyons, round the towns, across as few roads
## as it can. Where enough of it comes together a brook begins, and the more there is the wider
## it gets. It runs after the roads are laid and before they are given their heights, so that
## they get their bridges.

const Land := preload("res://tools/world/land.gd")
const Net := preload("res://tools/world/net.gd")
const Airfields := preload("res://tools/world/airfields.gd")

const N := Land.N
const STEP := Land.STEP
const WATER := -1.4
const FALLS := 0.0025 ## a river goes down by at least that much for every metre
const SINKS := 2.0 ## so far below the land beside it a river lies, where it need not be less
const FILLS := 3.0 ## and where the land dips it has filled it up by no more than that
const LEAST := 0.1 ## square kilometres of mountain that it takes for a brook
const RIVER := 0.5 ## and for it to be one that reaches the sea: what comes to less is left out
const TURNS := 7 ## times that the water looks for its way: each time it rather goes where there was a brook
const DRY_FROM := 640.0 ## what falls on the suburbs south of here goes down the drains
const TOWN := 1.6 ## how much further it goes round a town

# What comes of it: lines from the source down, each up to where it joins another or the sea.
var first := PackedInt32Array([0])
var x := PackedFloat32Array()
var z := PackedFloat32Array()
var y := PackedFloat32Array() ## how high the water is
var half := PackedFloat32Array() ## and how wide, from the middle

var land: RefCounted
var roads: Array = [] ## [class, points] each
var knots := PackedVector2Array() ## where roads cross

var cost := PackedFloat32Array()
var to := PackedInt32Array() ## which way the water goes, -1 in the sea
var level := PackedFloat32Array()
var water := PackedFloat32Array() ## km² of mountain it comes from
var _order := PackedInt32Array()
var _pools := FastNoiseLite.new()
var _ways := PackedInt32Array([-1, 1, -N, N, -N - 1, -N + 1, N - 1, N + 1])


## `town` says for a place whether somebody lives there.
func _init(p_land: RefCounted, p_roads: Array, p_knots: PackedVector2Array, town: Callable) -> void:
	land = p_land
	roads = p_roads
	knots = p_knots
	_pools.seed = 17
	_pools.frequency = 1.0 / 90.0
	_pools.fractal_octaves = 2
	_survey(town)
	for turn in TURNS:
		_fall()
		_gather()
		if turn < TURNS - 1:
			for k in N * N:
				if water[k] > LEAST * 0.6 and cost[k] > 0.08:
					cost[k] *= 0.5
	_leave_out()
	_trace()


## A point of a line.
func at(p: int) -> Vector2:
	return Vector2(x[p], z[p])


## The line that it belongs to.
func of(p: int) -> int:
	return first.bsearch(p, false) - 1


static func spot(k: int) -> Vector2:
	return Vector2(k % N, k / N) * STEP - Vector2(Land.HALF, Land.HALF)


# ------------------------------------------------------------ where it may go

func _survey(town: Callable) -> void:
	cost.resize(N * N)
	cost.fill(1.0)
	# Where rain alone would take it. Brooks have cut their canyons there, see Rivers.
	var natural := _natural()
	for k in N * N:
		var p := spot(k)
		if land.fields.takes(p, 40.0):
			cost[k] = 60.0
		elif natural[k] > 0.04:
			cost[k] = 0.45
		if town.call(p):
			cost[k] += TOWN
		if absf(p.x) > 4980.0 or absf(p.y) > 4980.0:
			cost[k] = 1e6
	for r in roads:
		if r[0] == Net.PIER:
			continue
		var near: float = Net.HALF[r[0]] + Net.WALK[r[0]] + 9.0
		_along(r[1], near, 5.0 if r[0] != Net.HIGHWAY else 9.0)
	for p in knots:
		_around(p, 34.0, 9.0)


func _along(pts: PackedVector2Array, r: float, more: float) -> void:
	var done := {}
	for q in pts.size() - 1:
		var lo := ((pts[q].min(pts[q + 1]) + Vector2(Land.HALF - r, Land.HALF - r)) / STEP).ceil().clamp(Vector2.ZERO, Vector2(N - 1, N - 1))
		var hi := ((pts[q].max(pts[q + 1]) + Vector2(Land.HALF + r, Land.HALF + r)) / STEP).floor().clamp(Vector2.ZERO, Vector2(N - 1, N - 1))
		for j in range(int(lo.y), int(hi.y) + 1):
			for i in range(int(lo.x), int(hi.x) + 1):
				var k := j * N + i
				if not done.has(k) and Geometry2D.get_closest_point_to_segment(spot(k), pts[q], pts[q + 1]).distance_to(spot(k)) < r:
					done[k] = true
					cost[k] += more


func _around(p: Vector2, r: float, more: float) -> void:
	_along(PackedVector2Array([p, p + Vector2(0.1, 0.0)]), r, more)


## How much land the rain runs together from at every place, if nobody had built anything.
func _natural() -> PackedFloat32Array:
	var h: PackedFloat32Array = land.h
	var up := PackedFloat32Array()
	var down := PackedInt32Array()
	up.resize(N * N)
	down.resize(N * N)
	down.fill(-2)
	var heap: Array[PackedInt32Array] = []
	for b in 3000:
		heap.append(PackedInt32Array())
	for k in N * N:
		if land.coast[k] < 0.0:
			down[k] = -1
			up[k] = WATER
			heap[0].append(k)
	var order := PackedInt32Array()
	for b in heap.size():
		var n := 0
		while n < heap[b].size():
			var k := heap[b][n]
			n += 1
			order.append(k)
			var i := k % N
			if i < 1 or k < N or i > N - 2 or k >= N * (N - 1):
				continue
			for d in _ways:
				if down[k + d] == -2:
					down[k + d] = k
					up[k + d] = maxf(h[k + d], up[k] + 0.01)
					heap[clampi(int((up[k + d] - WATER) * 4.0), b, heap.size() - 1)].append(k + d)
	var out := PackedFloat32Array()
	out.resize(N * N)
	for m in range(order.size() - 1, -1, -1):
		var k := order[m]
		if down[k] < 0:
			continue
		var best := 0.0
		var goes := down[k]
		for q in 8:
			var s := (up[k] - up[k + _ways[q]]) / (1.0 if q < 4 else 1.414)
			if s > best:
				best = s
				goes = k + _ways[q]
		out[k] += 256.0 / 1e6
		out[goes] += out[k]
	return out


# ------------------------------------------------------------ the way down

## From the sea up into the mountains, always on from wherever that has cost the least so far.
func _fall() -> void:
	var h: PackedFloat32Array = land.h
	_order.clear()
	to.resize(N * N)
	to.fill(-2)
	level.resize(N * N)
	var best := PackedFloat32Array()
	best.resize(N * N)
	best.fill(1e12)
	var done := PackedByteArray()
	done.resize(N * N)
	var heap: Array[PackedInt32Array] = []
	for b in 12000:
		heap.append(PackedInt32Array())
	for k in N * N:
		if land.coast[k] < 0.0:
			to[k] = -1
			level[k] = WATER
			best[k] = 0.0
			heap[0].append(k)
	for b in heap.size():
		var n := 0
		while n < heap[b].size():
			var k := heap[b][n]
			n += 1
			if done[k] == 1:
				continue
			done[k] = 1
			_order.append(k)
			var i := k % N
			if i < 1 or k < N or i > N - 2 or k >= N * (N - 1):
				continue
			for q in 8:
				var on := k + _ways[q]
				if done[on] == 1:
					continue
				var far := STEP if q < 4 else STEP * 1.41421
				var least := level[k] + FALLS * far
				var y := h[on] - SINKS
				var cut := maxf(least - y, 0.0)
				var c := best[k] + far * ((cost[on] + cost[k]) * 0.5 + cut * (2.5 + 0.25 * cut))
				if c < best[on]:
					best[on] = c
					to[on] = k
					level[on] = maxf(least, y)
					heap[mini(int(c / 8.0), heap.size() - 1)].append(on)


## The water that comes together, if it rains on the mountains and nowhere else.
func _gather() -> void:
	water.resize(N * N)
	water.fill(0.0)
	for m in range(_order.size() - 1, -1, -1):
		var k := _order[m]
		if to[k] < 0:
			continue
		if spot(k).y < DRY_FROM:
			water[k] += 256.0 / 1e6 * smoothstep(50.0, 130.0, land.h[k])
		water[to[k]] += water[k]


## Brooks that reach the sea as no more than that are not worth their bridges.
func _leave_out() -> void:
	var out := PackedByteArray()
	out.resize(N * N)
	for k in _order: # from the sea up
		if to[k] < 0:
			continue
		out[k] = out[to[k]] if to[to[k]] >= 0 else int(water[k] < RIVER)
	for k in N * N:
		if out[k] == 1:
			water[k] = 0.0


# ------------------------------------------------------------ lines

const EVERY := 8.0 ## metres from one point of a line to the next

## Half as wide as so much water is, that has come `on` metres from the foot of the mountains.
static func wide(a: float, on: float) -> float:
	return 0.3 * pow(a / LEAST, 0.62) * (1.0 + minf(on / 1600.0, 1.7))


func _trace() -> void:
	# Up from every mouth, always along whatever brings the most; the others join it.
	var from := {}
	for k in _order:
		if to[k] >= 0 and water[k] > LEAST:
			if not from.has(to[k]):
				from[to[k]] = PackedInt32Array()
			from[to[k]].append(k)
	var ends: Array = [] # [cell of a line's lower end, the line it joins or -1]
	for k: int in from:
		if to[k] == -1:
			for q: int in from[k]:
				ends.append([q, -1, k])
	ends.sort_custom(func(a: Array, b: Array) -> bool: return water[a[0]] > water[b[0]])
	var line_of := {} # cell -> the line through it
	while not ends.is_empty():
		var end: Array = ends.pop_front()
		var cells := PackedInt32Array([end[2], end[0]])
		var k: int = end[0]
		while from.has(k):
			var best := -1
			for q: int in from[k]:
				if best < 0 or water[q] > water[best]:
					best = q
			for q: int in from[k]:
				if q != best:
					ends.append([q, first.size() - 1, k])
			cells.append(best)
			k = best
		if cells.size() < 9 and end[1] >= 0: # less than 130 m: that is a puddle
			continue
		cells.reverse()
		_line(cells, end[1])
		for c in cells:
			line_of[c] = first.size() - 2
	var long := 0.0
	for n in first.size() - 1:
		long += (first[n + 1] - first[n]) * EVERY
	print("  %d rivers and brooks, %.1f km of them, the widest %.1f m" % [first.size() - 1, long / 1000.0, Array(half).max() * 2.0])


func _line(cells: PackedInt32Array, joins: int) -> void:
	var pts := PackedVector2Array()
	for k in cells:
		pts.append(spot(k))
	# A grid has corners, water has none.
	for turn in 5:
		var was := pts.duplicate()
		for k in range(1, pts.size() - 1):
			pts[k] = (was[k - 1] + was[k] * 2.0 + was[k + 1]) * 0.25
	pts = Net.smooth(pts, EVERY)
	# The end lies on the line it joins.
	var last := -1
	if joins >= 0:
		var least := 1e9
		for p in range(first[joins], first[joins + 1]):
			var d := Vector2(x[p], z[p]).distance_squared_to(pts[-1])
			if d < least:
				least = d
				last = p
		pts[-1] = Vector2(x[last], z[last])
	# In the mountains it lies at the very bottom of its canyon.
	for turn in 14:
		var was := pts.duplicate()
		for k in range(1, pts.size() - 1):
			var p := was[k]
			var t := (was[k + 1] - was[k - 1]).normalized()
			var side := Vector2(-t.y, t.x)
			var tilt: float = (land.height(p.x + side.x * 7.0, p.y + side.y * 7.0) - land.height(p.x - side.x * 7.0, p.y - side.y * 7.0)) / 14.0
			var push := clampf(-tilt * 9.0, -2.5, 2.5) * smoothstep(0.03, 0.12, absf(tilt))
			pts[k] = (was[k - 1] + was[k + 1]) * 0.2 + p * 0.6 + side * push
	pts = Net.smooth(pts, EVERY)
	# How much water, and how wide that makes it.
	var n := pts.size()
	var w := PackedFloat32Array()
	var on := 0.0
	var c := 0
	for k in n:
		while c < cells.size() - 1 and spot(cells[c + 1]).distance_squared_to(pts[k]) < spot(cells[c]).distance_squared_to(pts[k]):
			c += 1
		if k > 0 and land.height(pts[k].x, pts[k].y) < 70.0:
			on += EVERY
		w.append(wide(maxf(water[cells[c]], LEAST), on))
	for turn in 20:
		for k in range(1, n - 1):
			w[k] = (w[k - 1] + w[k] * 2.0 + w[k + 1]) * 0.25
	for k in n: # no river is as wide everywhere
		w[k] *= 1.0 + 0.5 * _pools.get_noise_2d(pts[k].x, pts[k].y)
	# And how high it stands: always down, and a little below the land. Where that goes up and
	# down the water cuts through the one and has filled the other.
	var high := PackedFloat32Array()
	var above := PackedFloat32Array()
	for k in n:
		var t := (pts[mini(k + 1, n - 1)] - pts[maxi(k - 1, 0)]).normalized()
		var low := 1e9
		for side: float in [-6.0, 0.0, 6.0]:
			low = minf(low, land.height(pts[k].x - t.y * side, pts[k].y + t.x * side))
		high.append(low - lerpf(0.25, SINKS, clampf((w[k] - 0.4) / 2.6, 0.0, 1.0)))
	above = high.duplicate()
	for k in range(1, n):
		high[k] = minf(high[k], high[k - 1] - FALLS * EVERY)
		above[n - 1 - k] = maxf(above[n - 1 - k], above[n - k] + FALLS * EVERY)
	for k in n:
		high[k] = maxf(minf((high[k] + above[k]) * 0.5, high[k] + FILLS), WATER)
	if last >= 0:
		for m in n:
			var k := n - 1 - m
			high[k] = maxf(high[k], y[last] + FALLS * EVERY * m)
			if m < 12:
				high[k] = minf(high[k], y[last] + 0.35 * EVERY * m)
	if joins < 0: # out into the sea, so that it does not end at the edge of the water
		var on_way := (pts[-1] - pts[-4]).normalized()
		for k in 4:
			pts.append(pts[-1] + on_way * EVERY)
			high.append(WATER)
			w.append(w[-1])
	for k in pts.size():
		x.append(pts[k].x)
		z.append(pts[k].y)
		y.append(high[k])
		half.append(w[k])
	first.append(x.size())
