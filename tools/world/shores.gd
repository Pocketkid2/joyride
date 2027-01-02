extends RefCounted
## Where land and water meet: walls along the channel and in the port, with stairs down to
## floating docks where streets end there; wooden piers on the beaches where streets end,
## and marinas. And where boats lie.

const I := preload("res://shared/world/island.gd")
const Quays := preload("res://tools/world/quays.gd")

const BED := -5.6 ## how deep the water is before the walls
const DOCK := -0.85 ## how high floating docks are: half a metre above the water
const RISE := 0.26 ## of a step
const TREAD := 0.34
const STAIR := 1.5 ## how wide stairs are
## Looks of a dock. The boxes of stairs, and what carries a pier, are drawn on their own.
enum { WALL, PORT_WALL, PIER, FLOATS, STAIRS, PILE, GANGWAY }

## Streets that end at the sea there get a marina: a place near it, and which way out is.
const MARINAS: Array[Array] = [
	["Kelder Point", Vector2(-4591, -374)], ["Gannet Cove", Vector2(879, -3753)], ["Point Loam", Vector2(3398, 3837)],
	["Palm Row", Vector2(1027, 4189)], ["Saltpan", Vector2(4163, 953)], ["Shingle End", Vector2(-3801, 3643)],
]

var isl: I
var quays: Quays
var build: RefCounted
var land: RefCounted
var docks := PackedVector2Array() ## where there are docks and piers already
var _walls := PackedInt32Array() ## the boxes of the walls


func _init(p_build: RefCounted) -> void:
	build = p_build
	isl = build.isl
	quays = build.lay.quays
	land = build.lay.land


# ------------------------------------------------------------ walls

## How high the land is behind a wall whose top is `top`, `s` metres from it, where it was
## `was` before.
func _behind(s: float, top: float, was: float) -> float:
	var flat := top - 0.06
	if s <= 14.0:
		return flat
	var want := lerpf(flat, maxf(flat, 3.4), smoothstep(14.0, 55.0, s))
	return lerpf(maxf(minf(was, flat + (s - 14.0) * 0.3), want), was, smoothstep(100.0, 130.0, s))


## How deep the water is before it.
func _before(s: float, was: float) -> float:
	return lerpf(minf(was, BED), minf(was, -3.6), smoothstep(40.0, 90.0, -s))


## Raises the land up to the walls, digs the water before them, and puts them up.
func walls() -> void:
	var was := isl.h.duplicate()
	var natural := func(p: Vector2) -> float:
		var u := clampf((p.x + I.HALF) / I.STEP, 0.0, I.M - 0.001)
		var v := clampf((p.y + I.HALF) / I.STEP, 0.0, I.M - 0.001)
		var k := int(v) * I.N + int(u)
		return lerpf(lerpf(was[k], was[k + 1], u - int(u)), lerpf(was[k + I.N], was[k + I.N + 1], u - int(u)), v - int(v))
	# First all of it as if it were land,
	var near := {}
	for j in I.N:
		for i in I.N:
			var s := quays.at(Vector2(i * I.STEP - I.HALF, j * I.STEP - I.HALF))
			if s == Vector3.INF:
				continue
			var k := j * I.N + i
			if s.x > -40.0:
				near[k] = s
			if s.x > 0.0 or s.z > 0.0 and s.x > -40.0:
				isl.h[k] = _behind(maxf(s.x, 0.0), s.y, was[k])
	# with heights every 4 m along the wall,
	var fine := []
	for j in I.M:
		for i in I.M:
			var k := j * I.N + i
			if near.has(k) and quays.at(Vector2((i + 0.5) * I.STEP - I.HALF, (j + 0.5) * I.STEP - I.HALF)).x < 21.0 and absf(near[k].x) < 34.0:
				build._make_fine(i, j)
				fine.append(j * I.M + i)
	# then the water.
	for c: int in fine:
		for v in 5:
			for u in 5:
				var gi := c % I.M * 4 + u
				var gj := c / I.M * 4 + v
				var p := Vector2(gi * 4.0 - I.HALF, gj * 4.0 - I.HALF)
				var s := quays.at(p)
				build._fixed[gj * (I.M * 4 + 1) + gi] = true
				if s != Vector3.INF and s.x < 6.3:
					var y: float = natural.call(p)
					if s.z > 0.0:
						y = _before(minf(s.x, 0.0), y)
					isl.fine_h[isl._fine_of[c] * 25 + v * 5 + u] = roundf(y * 32.0) / 32.0
	for j in I.N:
		for i in I.N:
			var k := j * I.N + i
			var s := quays.at(Vector2(i * I.STEP - I.HALF, j * I.STEP - I.HALF))
			if s != Vector3.INF and s.x < 6.3:
				isl.h[k] = _before(minf(s.x, 0.0), was[k]) if s.z > 0.0 else was[k]
			isl.h[k] = roundf(isl.h[k] * 32.0) / 32.0
	for c in I.M * I.M: # what lies highest in each square
		var k := c / I.M * I.N + c % I.M
		isl._top[c] = maxf(isl._top[c], maxf(maxf(isl.h[k], isl.h[k + 1]), maxf(isl.h[k + I.N], isl.h[k + I.N + 1])) + I.KERB)
	_stand()


func _stand() -> void:
	var line := quays.line
	var deep := Quays.WIDE * 0.5
	var many := 0
	for k in line.size() - 1:
		if k == quays.city:
			continue
		var a := line[k]
		var b := line[k + 1]
		var t := (b - a).normalized()
		var n := Vector2(-t.y, t.x) # towards the water
		# On the outside of a bend it has to be longer, or there would be a gap behind.
		var more := PackedFloat32Array([0.0, 0.0])
		for end: int in [0, 1]:
			var o := k - 1 if end == 0 else k + 1
			if o >= 0 and o < line.size() - 1 and o != quays.city:
				var turn := (line[o + 1] - line[o]).normalized().angle_to(t) * (1.0 if end == 0 else -1.0)
				if turn > 0.0:
					more[end] = minf(Quays.WIDE * tan(turn * 0.5), Quays.WIDE)
		var parts := maxi(ceili(a.distance_to(b) / 26.0), ceili(absf(quays.top[k + 1] - quays.top[k]) / 0.0625))
		for q in parts:
			var p := a.lerp(b, float(q) / parts) - t * (more[0] if q == 0 else 0.0)
			var r := a.lerp(b, (q + 1.0) / parts) + t * (more[1] if q == parts - 1 else 0.0)
			var y := lerpf(quays.top[k], quays.top[k + 1], (q + 0.5) / parts)
			for part: PackedVector2Array in _but_rivers(p, r, n):
				var mid := (part[0] + part[1]) * 0.5 - n * deep
				# Its front looks to the water, as that of a house to the street.
				_walls.append(build.add(I.OB_QUAY, mid.x, mid.y, part[0].distance_to(part[1]) * 0.5, deep, Vector2(-n.y, n.x), BED - 1.5, y, (PORT_WALL if y > 2.6 else WALL) | quays.wet[k] << 4 | hash(many) % 64 << 10))
				many += 1


## A piece of wall, or what is left and right of a river that comes out through it.
func _but_rivers(p: Vector2, r: Vector2, n: Vector2) -> Array[PackedVector2Array]:
	var rivers: RefCounted = build.grade.rivers
	var t := (r - p).normalized()
	for q in rivers.x.size() - 1:
		if absf(rivers.x[q] - p.x) > 90.0 or absf(rivers.z[q] - p.y) > 90.0 or rivers.first.has(q + 1):
			continue
		var x: Variant = Geometry2D.segment_intersects_segment(p, r, rivers.at(q), rivers.at(q + 1))
		if x == null:
			continue
		var room: float = rivers.half[q] + 1.3
		var out: Array[PackedVector2Array] = []
		if p.distance_to(x) - room > 1.0:
			out.append(PackedVector2Array([p, x - t * room]))
		if r.distance_to(x) - room > 1.0:
			out.append(PackedVector2Array([x + t * room, r]))
		return out
	return [PackedVector2Array([p, r])]


# ------------------------------------------------------------ docks

func _on_a_bridge(p: Vector2, r: float) -> bool:
	for a in 9:
		var q := p + (Vector2.from_angle(a * TAU / 8.0) * r if a < 8 else Vector2.ZERO)
		var l := isl.look(q.x, q.y, 1e9)
		if l.y == I.ROAD and l.x > isl.look(q.x, q.y, -1e9).x + 1.0:
			return true
	return false


func _apart(p: Vector2, least: float) -> bool:
	for q in docks:
		if q.distance_to(p) < least:
			return false
	return true


func _box(look: int, at: Vector2, ax: Vector2, hx: float, hz: float, y0: float, y1: float) -> void:
	build.add(I.OB_DOCK, at.x, at.y, hx, hz, ax, y0, y1, look)


## A place for a boat of up to `long` metres; its bow points along `way`.
func _berth(p: Vector2, way: Vector2, long: float) -> void:
	isl.berths.append(Vector3(p.x, p.y, atan2(-way.x, -way.y)))
	isl.berth_long.append(long)


## Stairs from `top` down to a floating dock, going along `way` from `from`, the middle of
## its upper end. Returns how far they reach.
func _stairs(from: Vector2, way: Vector2, top: float) -> float:
	var many := ceili((top - DOCK) / RISE) - 1
	var rise := (top - DOCK) / (many + 1)
	for k in many:
		var y := top - rise * (k + 1)
		_box(STAIRS, from + way * TREAD * (k + 0.5), way, TREAD * 0.5, STAIR * 0.5, y - 0.3, y)
	return many * TREAD


## All of them.
func build_docks() -> void:
	var ends: Array[Array] = [] # where a street ends, and which way it goes on from there
	for e in isl.edge_a.size():
		if isl.edge_cls[e] not in [I.STREET, I.LANE, I.RURAL]:
			continue
		for back in 2:
			var p := isl.edge_first[e] if back == 0 else isl.edge_first[e + 1] - 1
			var q := p + 1 if back == 0 else p - 1
			var node := isl.edge_a[e] if back == 0 else isl.edge_b[e]
			if _ways(node) == 1:
				var at := Vector2(isl.pt_x[p], isl.pt_z[p])
				ends.append([at, (at - Vector2(isl.pt_x[q], isl.pt_z[q])).normalized(), isl.pt_y[p]])
	var along := 0
	for end in ends:
		along += int(_at_the_wall(end[0]))
	# And where no street ends for a while.
	var gone := 0.0
	for k in quays.city:
		var d := quays.line[k].distance_to(quays.line[k + 1])
		gone += d
		if gone > 130.0 and quays.wet[k] == 1 and _landing(k, d * 0.5, 170.0):
			gone = 0.0
			along += 1
	var out := 0
	var marinas := 0
	for m in MARINAS:
		ends.sort_custom(func(a: Array, b: Array) -> bool: return a[0].distance_to(m[1]) < b[0].distance_to(m[1]))
		for n in 8:
			if ends[n][0].distance_to(m[1]) < 500.0 and _pier(ends[n][0], ends[n][1], ends[n][2], true):
				marinas += 1
				break
	ends.sort_custom(func(a: Array, b: Array) -> bool: return hash(a[0]) < hash(b[0]))
	for end in ends:
		out += int(_pier(end[0], end[1], end[2], false))
	print("  %d landings along the walls, %d piers, %d marinas, room for %d boats" % [along, out, marinas, isl.berths.size()])


var _many := PackedInt32Array()

func _ways(node: int) -> int:
	if _many.is_empty():
		_many.resize(isl.node_x.size())
		for e in isl.edge_a.size():
			_many[isl.edge_a[e]] += 1
			_many[isl.edge_b[e]] += 1
	return _many[node]


func _at_the_wall(p: Vector2) -> bool:
	var s := quays.at(p)
	if s == Vector3.INF or s.x > 75.0 or s.x < 0.0:
		return false
	var best := 1e9
	var where := -1
	var far := 0.0
	for k in quays.city:
		var d := quays.line[k + 1] - quays.line[k]
		var t := clampf((p - quays.line[k]).dot(d) / d.length_squared(), 0.0, 1.0)
		var off := p.distance_to(quays.line[k] + d * t)
		if off < best and quays.wet[k] == 1:
			best = off
			where = k
			far = t * d.length()
	return where >= 0 and _landing(where, far, 60.0)


## A floating dock along the wall, `far` metres along its piece `k`, with stairs down to it.
func _landing(k: int, far: float, least: float) -> bool:
	const LONG := 24.0
	var line := quays.line
	var at := line[k] + (line[k + 1] - line[k]).normalized() * far
	# Straight, whatever the wall does.
	var a := _along(k, far - LONG * 0.5)
	var b := _along(k, far + LONG * 0.5)
	if a == Vector2.INF or b == Vector2.INF or a.distance_to(b) < LONG - 0.8:
		return false
	var t := (b - a).normalized()
	var n := Vector2(-t.y, t.x)
	# In front of every bit of the wall.
	var out := 0.0
	for q in 13:
		out = maxf(out, (_along(k, far + LONG * (q / 12.0 - 0.5)) - a).dot(n))
	var top := quays.at(at).y
	var mid := (a + b) * 0.5 + n * (out - ((a + b) * 0.5 - a).dot(n))
	if not _apart(mid, least) or _on_a_bridge(mid + n * 4.0, 17.0) or out > 0.6:
		return false
	for q in 5: # and nobody opposite
		var w := mid + n * 15.0 + t * (q * 8.0 - 16.0)
		if quays.at(w).x > -9.0 or isl.land_y(w.x, w.y) > -4.0:
			return false
	docks.append(mid)
	for o in _walls: # there are stairs, and no ladder behind them
		if Vector2(isl.ob_x[o], isl.ob_z[o]).distance_to(mid) < LONG * 0.5 + 9.0:
			isl.ob_look[o] |= 32
	var from := mid - t * (LONG * 0.5) + n * STAIR * 0.5
	var gone := _stairs(from, t, top)
	_box(FLOATS, mid + t * (gone * 0.5) + n * STAIR * 0.5, t, (LONG - gone) * 0.5, STAIR * 0.5, DOCK - 0.75, DOCK)
	_box(FLOATS, mid + n * (STAIR + 1.1), t, LONG * 0.5, 1.1, DOCK - 0.75, DOCK)
	var side := n * (STAIR + 2.2)
	if quays.top[k] > 2.6: # there is more water, and larger boats
		_berth(mid + side + n * 2.7, t, 21.0)
	else:
		_berth(mid + side + n * 1.7 - t * 6.2, t, 9.0)
		_berth(mid + side + n * 1.5 + t * 6.2, t if hash(k) & 1 else -t, 7.0)
	return true


## A place `far` metres along the wall from the beginning of piece `k`.
func _along(k: int, far: float) -> Vector2:
	var line := quays.line
	while far < 0.0:
		k -= 1
		if k < 0:
			return Vector2.INF
		far += line[k].distance_to(line[k + 1])
	while k < quays.city and far > line[k].distance_to(line[k + 1]):
		far -= line[k].distance_to(line[k + 1])
		k += 1
	if k >= quays.city:
		return Vector2.INF
	return line[k] + (line[k + 1] - line[k]).normalized() * far


## A wooden pier from the end of a street out over the beach, as far as there is enough
## water for boats. At its end is a dock that floats; in a marina that one goes on, with
## others to both sides of it.
func _pier(from: Vector2, way: Vector2, y: float, marina: bool) -> bool:
	const HALF := 1.7
	var s := quays.at(from)
	if s != Vector3.INF and s.x < 135.0 or land.inland(from.x, from.y) > 100.0 or y > 7.0:
		return false
	# The shortest way out, within reason.
	var best := 1e9
	var t := way
	for a in 13:
		var d := way.rotated((a - 6) * 0.15)
		var far := 0.0
		while far < 260.0 and isl.land_y(from.x + d.x * far, from.y + d.y * far) > I.WATER_Y - 2.4:
			far += 4.0
		var cost := far * (1.0 + absf(a - 6) * 0.02)
		if cost < best:
			best = cost
			t = d
	if best > 190.0:
		return false
	var shore := 0.0
	while isl.land_y(from.x + t.x * shore, from.y + t.y * shore) > I.WATER_Y - 2.4:
		shore += 2.0
	var n := Vector2(-t.y, t.x)
	var end := from + t * (shore + (4.0 if marina else 10.0))
	var reach := 86.0 if marina else 20.0
	if not _apart(end, 90.0) or marina and not _apart(end + t * reach, 130.0):
		return false
	# Nobody lives there, no road goes there, and there is water all the way.
	var start := I.BULB + 2.2
	var length := (end - from).length()
	var x := start + 3.0
	while x < length + reach:
		for side: float in ([-1.0, 0.0, 1.0] if x < length + 4.0 else [-2.0, -1.0, 0.0, 1.0, 2.0]):
			var wide := 3.0 if x < length - 4.0 else (9.0 if not marina else 11.0)
			var p := from + t * x + n * side * wide
			if absf(p.x) > 4990.0 or absf(p.y) > 4990.0 or isl.road_room(p.x, p.y) < 0.5 or _on_a_bridge(p, 3.0) or isl.in_something(p.x, p.y, 2.0):
				return false
			if x > length - 6.0 and isl.land_y(p.x, p.y) > I.WATER_Y - (1.6 if x < length + 6.0 else 1.9):
				return false
		x += 4.0
	docks.append(end)
	if marina:
		docks.append(end + t * 50.0)
		docks.append(end + t * 90.0)
	var top := roundf((y + 0.06) * 16.0) / 16.0
	# Planks on piles, in pieces.
	var many := ceili((length - start) / 18.0)
	var each := (length - start) / many
	for k in many:
		_box(PIER | (1 if k == many - 1 else 0) << 4, from + t * (start + each * (k + 0.5)), t, each * 0.5, HALF, top - 0.34, top)
		for side: float in [-1.0, 1.0]:
			var r := from + t * (start + each * (k + 0.5)) + n * side * (HALF - 0.1)
			build.add(I.OB_RAIL, r.x, r.y, each * 0.5, 0.12, t, top - 0.4, top + 0.95, I.PIER)
	# Its head lies across.
	var head := end + t * 2.0
	_box(PIER, head, t, 2.0, 6.0, top - 0.34, top)
	for side: float in [-1.0, 1.0]:
		var r := end + n * side * 3.8
		build.add(I.OB_RAIL, r.x, r.y, 2.2, 0.12, n, top - 0.4, top + 0.95, I.PIER)
	x = start + 6.0
	while x < length + 4.0:
		for side: float in [-1.0, 1.0]:
			var p := from + t * x + n * side * (HALF - 0.05)
			_box(PILE, p, t, 0.17, 0.17, minf(isl.land_y(p.x, p.y), I.WATER_Y) - 1.0, top - 0.3)
		x += 6.0
	for a: Vector2 in [Vector2(0.3, 5.7), Vector2(3.7, 5.7), Vector2(0.3, -5.7), Vector2(3.7, -5.7)]:
		var p := end + t * a.x + n * a.y
		_box(PILE, p, t, 0.17, 0.17, isl.land_y(p.x, p.y) - 1.0, top - 0.3)
	# Stairs along its outer edge, down to what floats there.
	var edge := end + t * (4.0 + STAIR * 0.5)
	var down := _stairs(edge - n * 6.0, n, top)
	var rest := 12.0 - down
	_box(FLOATS, edge + n * (down * 0.5), n, rest * 0.5, STAIR * 0.5, DOCK - 0.75, DOCK)
	if not marina:
		_box(FLOATS, edge + t * (STAIR * 0.5 + 1.2), n, 6.0, 1.2, DOCK - 0.75, DOCK)
		_berth(edge + t * (STAIR * 0.5 + 2.4 + 1.9), n, 12.0)
		build.add(I.OB_RAIL, end.x + t.x * 3.9 + n.x * 1.2, end.y + t.y * 3.9 + n.y * 1.2, 4.7, 0.12, n, top - 0.4, top + 0.95, I.PIER)
		return true
	build.add(I.OB_RAIL, end.x + t.x * 3.9 + n.x * 1.2, end.y + t.y * 3.9 + n.y * 1.2, 4.7, 0.12, n, top - 0.4, top + 0.95, I.PIER)
	# The long one, and the fingers between the boats.
	var root := edge + t * (STAIR * 0.5)
	const MAIN := 72.0
	for k in 3:
		_box(FLOATS, root + t * MAIN * (k + 0.5) / 3.0, t, MAIN / 6.0, 1.25, DOCK - 0.75, DOCK)
	for side: float in [-1.0, 1.0]:
		var at := 9.0
		var turn := 0
		while at < MAIN + 0.5:
			var wide: float = [4.4, 5.2, 4.4, 6.0][turn % 4] # room for a boat on either side
			var fl: float = [8.0, 10.0, 8.0, 13.0][turn % 4] # as long as that
			_box(FLOATS, root + t * at + n * side * (1.25 + fl * 0.5), n, fl * 0.5, 0.6, DOCK - 0.75, DOCK)
			_berth(root + t * (at - 0.6 - wide * 0.5) + n * side * (1.9 + fl * 0.55), n * side * (1.0 if hash([at, side]) & 3 else -1.0), fl + 1.5)
			at += wide + 1.2
			if at < MAIN + 0.5:
				_berth(root + t * (at - 0.6 - wide * 0.5) + n * side * (1.9 + fl * 0.55), n * side, fl + 1.5)
				at += wide
			turn += 1
	# At its head there is room for a yacht or, at every other one, a plane on floats comes
	# alongside. Its nose lies as far beyond its middle as in Airfields.
	if isl.stand_kind.count(I.S_FLOATS) <= isl.berth_long.count(22.0):
		var nose := root + t * (MAIN + 3.4) + n * 4.6
		isl.stands.append(Vector3(nose.x, nose.y, atan2(-n.x, -n.y)))
		isl.stand_kind.append(I.S_FLOATS)
	else:
		_berth(root + t * (MAIN + 2.6), n, 22.0)
	return true
