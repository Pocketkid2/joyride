class_name CarPark
extends RefCounted
## The parking lot in front of a strip mall, a big store or a motel: asphalt with painted
## bays between the shops and the sidewalk, and one or two ways in from the street. Before a
## mod shop there are no bays: one drives straight through to where they paint cars.
##
## It follows from the building, the roads and whatever else stands there, so it is in no
## file. Everything is measured in the building's own directions: x along its front, the
## street towards -z.

enum { ASPHALT, BAYS, WALK, KERB }

const BAY := 2.75 ## metres: how wide a place to park is
const LONG := 5.1 ## and how long
const EDGE := 0.16 ## how wide the curb round it is
const GATE := 3.6 ## half of how wide a way in is
const STEP := 0.75 ## metres from one place to the next where it looks how much room there is
const PART := 1 << 24 ## in the look of a building: the wing of another one
const NARROWEST := 9.0 ## a lot that would have less width than this is none
const DEEPEST := 44.0

## From the shops outwards, by the style of the building: what it is and how deep.
const ROWS := {
	0: [[WALK, 2.1], [BAYS, LONG], [ASPHALT, 6.9], [BAYS, LONG]],
	2: [[WALK, 2.3], [ASPHALT, 5.9], [BAYS, LONG], [BAYS, LONG], [ASPHALT, 5.9], [BAYS, LONG]],
	5: [[WALK, 1.9], [BAYS, LONG], [ASPHALT, 6.6], [BAYS, LONG]],
	Rooms.MODS: [[ASPHALT, 9.6]],
	BEACH: [[BAYS, LONG], [ASPHALT, 6.9], [BAYS, LONG]],
}
const BEACH := 99 ## behind a beach there is a lot without any building

var ob := 0 ## its building
var x0 := 0.0
var x1 := 0.0
var near := 0.0 ## z where it begins, at the front of the building
var far := 0.0 ## z where it ends, before the sidewalk or some grass
var gates := PackedVector3Array() ## x of the middle of each way in, z where it ends at the sidewalk, z where that ends at the street
## What it is made of: [kind, x from, x to, z of the end nearer to the shops, z of the other,
## for bays: at which end cars drive in, -1 at the far one, 1 at the near one].
var parts: Array[Array] = []
var bays := PackedVector2Array() ## the middle of each place to park

var _at := Vector2.ZERO
var _ax := Vector2.ZERO
var _boxes: Array[Rect2] = [] ## what stands about here, in its own directions
var _signs: Array[Rect2] = [] ## and the signs at the street


## The one that building `o` has. Null for what has none.
static func of(isl: Island, o: int) -> CarPark:
	var by_sea := isl.ob_kind[o] == Island.OB_BEACH and isl.ob_look[o] & 15 == Sands.LOT
	if not by_sea and isl.ob_kind[o] != Island.OB_SHOP:
		return null
	if not by_sea and (not ROWS.has(isl.ob_look[o] & 15) or Rooms.in_town(isl.ob_look[o]) or isl.ob_look[o] & PART != 0):
		return null
	var p := CarPark.new()
	p.ob = o
	p._at = Vector2(isl.ob_x[o], isl.ob_z[o])
	p._ax = Vector2(isl.ob_c[o], isl.ob_s[o])
	return p if p._lay(isl) else null


## From the building's own directions to the island's, and back.
func place(x: float, z: float) -> Vector2:
	return Vector2(_at.x + x * _ax.x - z * _ax.y, _at.y + x * _ax.y + z * _ax.x)


func local(x: float, z: float) -> Vector2:
	var d := Vector2(x, z) - _at
	return Vector2(d.dot(_ax), _ax.cross(d))


## The square of the island it lies in, up to the street.
func bounds() -> Rect2:
	var end := far
	for g in gates:
		end = minf(end, g.z)
	var out := Rect2(place(x0, near), Vector2.ZERO)
	for p: Vector2 in [Vector2(x1, near), Vector2(x0, end), Vector2(x1, end)]:
		out = out.expand(place(p.x, p.y))
	return out.grow(1.5)


func near_square(lo: Vector2, long: float) -> bool:
	return absf(_at.x - lo.x - long * 0.5) < long * 0.5 + 60.0 and absf(_at.y - lo.y - long * 0.5) < long * 0.5 + 60.0


## Whether a place is on it, or no further than `more` beside, or on a way in up to the street.
func in_reach(x: float, z: float, more: float) -> bool:
	var p := local(x, z)
	return p.x > x0 - more and p.x < x1 + more and p.y < near and p.y > far - more or in_gate(p, more)


## Whether there is asphalt or concrete of it at a place.
func paves(x: float, z: float) -> bool:
	var p := local(x, z)
	if p.x > x0 and p.x < x1 and p.y < near and p.y > far:
		return true
	return in_gate(p, 0.0) and p.y > _gate_end(p)


## Whether a place in its own directions is on a way in, sidewalk and all, or no further
## than `more` beside it.
func in_gate(p: Vector2, more: float) -> bool:
	for g in gates:
		if absf(p.x - g.x) < GATE + more and p.y < near and p.y > g.z:
			return true
	return false


func _gate_end(p: Vector2) -> float:
	for g in gates:
		if absf(p.x - g.x) < GATE:
			return g.y
	return INF


# ------------------------------------------------------------ how it is laid

func _lay(isl: Island) -> bool:
	var hx := isl.ob_hx[ob]
	var by_sea := isl.ob_kind[ob] == Island.OB_BEACH
	near = isl.ob_hz[ob] if by_sea else -isl.ob_hz[ob]
	var style := isl.ob_look[ob] & 15 if not by_sea else BEACH
	var rows: Array = ROWS[style]
	var deep := 0.0
	for r: Array in rows:
		deep += r[1]
	# How much room there is up to the sidewalk, and what is in the way.
	var lo := -hx - (1.5 if not by_sea else 0.0)
	var hi := hx + (1.5 if not by_sea else 0.0)
	var n := int((hi - lo) / STEP)
	var free := PackedByteArray()
	free.resize(n + 1)
	free.fill(1)
	var ends := PackedFloat32Array() # where the sidewalk begins, at each of them
	ends.resize(n + 1)
	for k in range(0, n + 1, 2):
		ends[k] = _to_street(isl, lo + k * STEP, 0.0 if k == 0 or ends[k - 2] == INF else near - ends[k - 2] - 3.0)
		if k > 0:
			ends[k - 1] = (ends[k] + ends[k - 2]) * 0.5
	if n % 2 == 1:
		ends[n] = ends[n - 1]
	for k in n + 1:
		if ends[k] > near - (rows[0][1] + LONG + 5.0 if style != Rooms.MODS else LONG): # not even one row
			free[k] = 0
	_look_about(isl, near - DEEPEST)
	for b in _boxes:
		if b.end.y < near - deep:
			continue
		for k in n + 1:
			var x := lo + k * STEP
			if x > b.position.x - 1.2 and x < b.end.x + 1.2:
				free[k] = 0
	# The longest stretch without anything.
	var best := Vector2i(0, -1)
	var from := 0
	for k in n + 2:
		if k <= n and free[k] == 1:
			continue
		if k - 1 - from > best.y - best.x:
			best = Vector2i(from, k - 1)
		from = k + 1
	x0 = lo + best.x * STEP
	x1 = lo + best.y * STEP
	if x1 - x0 < NARROWEST:
		return false
	var street := -INF
	for k in range(best.x, best.y + 1):
		street = maxf(street, ends[k])
	far = maxf(near - deep, street + 0.35)
	for easy: bool in [false, true]:
		if gates.is_empty():
			_find_gates(isl, ends, lo, easy, Rooms.bay_x(hx, isl.ob_look[ob] >> 16) if style == Rooms.MODS else INF)
	if gates.is_empty():
		return false
	_paint(rows)
	return style == Rooms.MODS or not bays.is_empty()


## Where the sidewalk begins straight ahead of `x`, looked for from so many metres on; INF if
## there is no street.
func _to_street(isl: Island, x: float, s: float) -> float:
	s = maxf(s, 0.0)
	while s < DEEPEST:
		var p := place(x, near - 0.3 - s)
		var room := isl.road_room(p.x, p.y)
		if room < 0.05:
			return near - 0.3 - s
		s += maxf(room - 0.03, 0.04)
	return INF


## Whatever stands before the building.
func _look_about(isl: Island, to: float) -> void:
	var seen := {ob: true}
	var hx := isl.ob_hx[ob] + 3.0
	for j in 5:
		for i in 5:
			var c := place(lerpf(-hx, hx, i / 4.0), lerpf(near, to, j / 4.0))
			for o in isl.cells[Island._cell(c.x, c.y)]:
				if seen.has(o):
					continue
				seen[o] = true
				if isl.ob_y1[o] < -500.0:
					continue
				var mid := local(isl.ob_x[o], isl.ob_z[o])
				var c1 := absf(_ax.x * isl.ob_c[o] + _ax.y * isl.ob_s[o])
				var s1 := absf(_ax.x * isl.ob_s[o] - _ax.y * isl.ob_c[o])
				var half := Vector2(isl.ob_hx[o] * c1 + isl.ob_hz[o] * s1, isl.ob_hx[o] * s1 + isl.ob_hz[o] * c1)
				if mid.y - half.y < near - 0.2 and mid.y + half.y > to:
					(_signs if isl.ob_kind[o] == Island.OB_SIGN else _boxes).append(Rect2(mid - half, half * 2.0))


## One way in, or two if it is wide: where the sidewalk runs straight and neither a tree nor a
## sign is in the way. If there is no such place an `easy` look finds one nearer to a crossing,
## or one where a tree has to go. If it is known where it should be, `there`, that is how it is done.
func _find_gates(isl: Island, ends: PackedFloat32Array, lo: float, easy: bool, there := INF) -> void:
	var wide := x1 - x0
	var many := 2 if wide > 34.0 else 1
	for m in many:
		var want := lerpf(x0, x1, 0.5 if many == 1 else (0.2 if m == 0 else 0.8)) if there == INF else clampf(there, x0 + GATE, x1 - GATE)
		for k in int(wide / 0.5) * 2: # the nearest place to where it should be
			var x := want + (k + 1) / 2 * (0.5 if k & 1 else -0.5)
			if x < x0 + GATE or x > x1 - GATE:
				continue
			var a := clampi(roundi((x - GATE - lo) / STEP), 0, ends.size() - 1)
			var b := clampi(roundi((x + GATE - lo) / STEP), 0, ends.size() - 1)
			var bad := absf(ends[a] - ends[b]) > 1.6 or ends[a] == INF or ends[b] == INF
			for g in gates:
				bad = bad or absf(g.x - x) < GATE * 2.0 + 6.0
			if bad:
				continue
			var end := minf(ends[a], ends[b])
			var at := Vector3(x, end - 0.1, _to_road(isl, x, end))
			if at.z > -INF and _gate_free(isl, at, easy):
				gates.append(at)
				break


## Where the sidewalk ends at the street; -INF if that is no street one can turn in from.
func _to_road(isl: Island, x: float, z: float) -> float:
	for m in 24:
		var p := place(x, z - m * 0.25)
		var c := clampi(int((p.y + Island.HALF) / Island.STEP), 0, Island.M - 1) * Island.M + clampi(int((p.x + Island.HALF) / Island.STEP), 0, Island.M - 1)
		for n in range(isl._first[c], isl._first[c + 1]):
			var s := isl._segs[n]
			var d := Vector2(p.x - isl._sx[s], p.y - isl._sz[s])
			var way := Vector2(isl._sdx[s], isl._sdz[s])
			var t := clampf(d.dot(way) * isl._sinv[s], 0.0, 1.0)
			if (d - way * t).length() < isl._shalf[s]:
				var cls := isl.edge_cls[isl.seg_edge[s]]
				var level := absf(isl._sy[s] + isl._sdy[s] * t - isl.look(p.x, p.y, -1e9).x) < 0.8
				if cls == Island.HIGHWAY or cls == Island.RAMP or isl._sdeck[s] == 1 or not level or absf(way.normalized().dot(_ax)) < 0.9:
					return -INF
				return z - m * 0.25
	return -INF


func _gate_free(isl: Island, g: Vector3, easy: bool) -> bool:
	for z: float in [g.z, (g.y + g.z) * 0.5, g.y, (g.y + far) * 0.5, far]:
		for side: float in [-1.0, 0.0, 1.0]:
			var p := place(g.x + side * GATE, z)
			for t in isl._planted[Island._cell(p.x, p.y)]:
				if easy or isl.tree_kind[t] == Island.T_BUSH:
					continue
				var q := local(isl.tree_x[t], isl.tree_z[t])
				if absf(q.x - g.x) < GATE + 0.7 and q.y > g.z - 0.5 and q.y < far:
					return false
	if _hits(Rect2(g.x - GATE, g.z, GATE * 2.0, near - g.z).grow(0.6)):
		return false
	# The corner of a crossing is no place to turn in.
	var road := place(g.x, g.z - 1.0)
	for n in _crossings_near(isl, road):
		if Vector2(isl.node_x[n], isl.node_z[n]).distance_to(road) < (12.0 if easy else 17.0):
			return false
	return true


## The crossings at the ends of the roads there.
func _crossings_near(isl: Island, at: Vector2) -> PackedInt32Array:
	var seen := {}
	var c := clampi(int((at.y + Island.HALF) / Island.STEP), 0, Island.M - 1) * Island.M + clampi(int((at.x + Island.HALF) / Island.STEP), 0, Island.M - 1)
	for n in range(isl._first[c], isl._first[c + 1]):
		var e := isl.seg_edge[isl._segs[n]]
		seen[isl.edge_a[e]] = true
		seen[isl.edge_b[e]] = true
	return PackedInt32Array(seen.keys())


## The rows, with the bays that nothing is in the way of, and a curb round them all but where
## cars drive in.
func _paint(rows: Array) -> void:
	var left := x0 + EDGE
	var right := x1 - EDGE
	var last := far + EDGE
	parts.append([KERB, x0, left, near, far, 0])
	parts.append([KERB, right, x1, near, far, 0])
	var x := left
	var by_x := Array(gates)
	by_x.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.x < b.x)
	for g: Vector3 in by_x:
		_strip(KERB, x, g.x - GATE, last, far)
		_strip(ASPHALT, maxf(g.x - GATE, left), minf(g.x + GATE, right), last, g.y)
		x = g.x + GATE
	_strip(KERB, x, right, last, far)
	var z := near
	for r in rows.size():
		var kind: int = rows[r][0]
		var end := maxf(z - rows[r][1], last)
		if z - end < 0.05:
			break
		if kind != BAYS or z - end < LONG - 0.4:
			_strip(ASPHALT if kind == BAYS else kind, left, right, z, end)
			z = end
			continue
		# Cars get into them from the aisle beside them. A double row has aisles all round.
		var twin: bool = rows[r - 1][0] == BAYS or r + 1 < rows.size() and rows[r + 1][0] == BAYS
		var opens := -1 if r + 1 < rows.size() and rows[r + 1][0] == ASPHALT else 1
		var room := 6.4 if twin and right - left > 30.0 else 0.4
		var n := int((right - left - room * 2.0) / BAY)
		var from := (left + right - n * BAY) * 0.5
		var begun := 0
		_strip(ASPHALT, left, from, z, end)
		for k in n + 1:
			if k < n and _bay_free(from + (k + 0.5) * BAY, z, end):
				bays.append(Vector2(from + (k + 0.5) * BAY, (z + end) * 0.5))
				continue
			_strip(BAYS, from + begun * BAY, from + k * BAY, z, end, opens)
			if k < n:
				_strip(ASPHALT, from + k * BAY, from + (k + 1) * BAY, z, end)
			begun = k + 1
		_strip(ASPHALT, from + n * BAY, right, z, end)
		z = end
	_strip(ASPHALT, left, right, z, last)


func _strip(kind: int, a: float, b: float, z: float, end: float, opens := 0) -> void:
	if b - a > 0.02 and z - end > 0.02:
		parts.append([kind, a, b, z, end, opens])


func _bay_free(x: float, z: float, end: float) -> bool:
	for g in gates:
		if absf(x - g.x) < GATE + BAY * 0.5 + 0.2 and end < far + LONG + 0.2:
			return false
	return not _hits(Rect2(x - BAY * 0.5, end, BAY, z - end))


func _hits(room: Rect2) -> bool:
	for b in _boxes:
		if b.intersects(room):
			return true
	for b in _signs:
		if b.intersects(room):
			return true
	return false
