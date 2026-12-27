extends RefCounted
## Where the barriers along bridges stand. Each follows the edge of its road and ends exactly
## where it meets the barrier of another one, so that both are one line: where a ramp leaves
## the freeway or joins it, where streets meet on a bridge, and where a road goes on under
## another number.

const I := preload("res://shared/world/island.gd")

const ROOM := 4.0 ## so far behind a crossing on the ground those of a ramp begin, for cars that turn in there

var isl: I
var _on := {} ## end of a road (twice its number, one more for its end) -> which way the one goes on that takes over there


func _init(p_isl: I) -> void:
	isl = p_isl
	var at := {}
	for e in isl.edge_a.size():
		at.get_or_add(isl.edge_a[e], []).append(e * 2)
		at.get_or_add(isl.edge_b[e], []).append(e * 2 + 1)
	for n: int in at:
		for a: int in at[n]:
			var straight := -0.9
			for b: int in at[n]:
				if a == b or off(isl.edge_cls[a >> 1]) != off(isl.edge_cls[b >> 1]):
					continue
				var d := _away(b)
				if _away(a).dot(d) < straight:
					straight = _away(a).dot(d)
					_on[a] = d


## Which way a road sets out from one of its ends.
func _away(end: int) -> Vector2:
	var p := isl.edge_first[end >> 1] if end & 1 == 0 else isl.edge_first[(end >> 1) + 1] - 1
	var q := p + 1 if end & 1 == 0 else p - 1
	return Vector2(isl.pt_x[q] - isl.pt_x[p], isl.pt_z[q] - isl.pt_z[p]).normalized()


## How far from the middle of a road its barriers stand.
static func off(cls: int) -> float:
	return I.ROAD_HALF[cls] + I.ROAD_WALK[cls] + (0.15 if cls <= I.RAMP else -0.12)


## The line that a railing takes along a road, `out` metres to the right of its middle: as
## high as the road is there, for that leans in its bends.
func line(e: int, out: float) -> PackedVector3Array:
	var made := PackedVector3Array()
	var from := isl.edge_first[e]
	var last := isl.edge_first[e + 1] - 1
	for p in range(from, last + 1):
		var here := Vector2(isl.pt_x[p], isl.pt_z[p])
		var came: Vector2 = (here - Vector2(isl.pt_x[p - 1], isl.pt_z[p - 1])).normalized() if p > from else -(_on.get(e * 2, Vector2.ZERO) as Vector2)
		var goes: Vector2 = (Vector2(isl.pt_x[p + 1], isl.pt_z[p + 1]) - here).normalized() if p < last else _on.get(e * 2 + 1, Vector2.ZERO)
		var way := (came + goes).normalized()
		var right := Vector2(-way.y, way.x)
		var far := out / maxf(way.dot(goes if p < last else came), 0.7)
		var y := isl.pt_y[p] - isl.pt_bank[p] * out
		# Where two roads run into each other, both have a say in how high the ground is.
		y = beside(here + right * (far - signf(out) * 0.4), y)
		made.append(Vector3(here.x + right.x * far, y, here.y + right.y * far))
	return made


## How high a road is at a place on it that should be about as high as `y`.
func beside(p: Vector2, y: float) -> float:
	var l := isl.look(p.x, p.y, y + 1.0)
	return l.x if (l.y == I.ROAD or l.y == I.DIRT) and absf(l.x - y) < 1.0 else y


## How far outside of the barriers of all other roads as high as this one a place is; less
## than 0 between them, where nothing may stand in the way.
func outside(e: int, p: Vector2, y: float) -> float:
	var c := clampi(int((p.y + I.HALF) / I.STEP), 0, I.M - 1) * I.M + clampi(int((p.x + I.HALF) / I.STEP), 0, I.M - 1)
	var best := 1e9
	for n in range(isl._first[c], isl._first[c + 1]):
		var s := isl._segs[n]
		if isl.seg_edge[s] == e:
			continue
		var a := Vector2(isl._sx[s], isl._sz[s])
		var d := Vector2(isl._sdx[s], isl._sdz[s])
		if isl._sflat[s] != 0 and isl.past_end(s, p.x, p.y) > 0.0:
			continue
		var t := clampf((p - a).dot(d) * isl._sinv[s], 0.0, 1.0)
		if absf(isl._sy[s] + isl._sdy[s] * t - y) < 2.5:
			var cls := isl.edge_cls[isl.seg_edge[s]]
			var room := ROOM if isl.edge_cls[e] == I.RAMP and cls > I.RAMP and isl._sdeck[s] == 0 else 0.0
			best = minf(best, p.distance_to(a + d * t) - off(cls) - room)
	return best


## The barriers of one road, as [from, to, 1 on its right or -1 on its left].
func of(e: int) -> Array[Array]:
	var out: Array[Array] = []
	var first := isl.edge_first[e]
	var many := isl.edge_first[e + 1] - 1 - first
	for side: float in [-1.0, 1.0]:
		var all := PackedVector3Array()
		for p in many:
			if isl.pt_deck[first + p] == 0:
				continue
			if all.is_empty():
				all = line(e, side * off(isl.edge_cls[e]))
			var a := all[p]
			var b := all[p + 1]
			var n := maxi(ceili(a.distance_to(b) / 0.5), 1)
			var from := a
			var on := _free(e, a)
			for q in n:
				var here := a.lerp(b, float(q) / n)
				var next := a.lerp(b, (q + 1.0) / n)
				var then := _free(e, next)
				if then != on:
					var at := _where(e, here, next, on)
					if on:
						_add(out, from, at, side)
					from = at
					on = then
			if on:
				_add(out, from, b, side)
	return out


func _free(e: int, p: Vector3) -> bool:
	return outside(e, Vector2(p.x, p.z), p.y) > -0.03


## Where it meets the other barrier, between two places of which one is free.
func _where(e: int, a: Vector3, b: Vector3, free_first: bool) -> Vector3:
	var start := a if free_first else b
	var least := 0.0 if outside(e, Vector2(start.x, start.z), start.y) > 0.0 else -0.03
	for turn in 10:
		var mid := (a + b) * 0.5
		if (outside(e, Vector2(mid.x, mid.z), mid.y) > least) == free_first:
			a = mid
		else:
			b = mid
	return (a + b) * 0.5


## What is shorter than that the ends of its neighbours cover, see Build._line.
func _add(out: Array[Array], from: Vector3, to: Vector3, side: float) -> void:
	if Vector2(from.x - to.x, from.z - to.z).length() > 0.14:
		out.append([from, to, side])
