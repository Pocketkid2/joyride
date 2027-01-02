extends RefCounted
## Cuts the beds of the rivers into the land, on the grid of 4 m: flat and stony where the
## water runs, with banks that are the steeper the deeper it had to cut. Where the land dips
## lower than the water there is a low bank to hold it.

const I := preload("res://shared/world/island.gd")
const FLAT := 2.9 ## at least that far from the middle it is flat, for the points of the grid are 4 m apart
const WET := 2.5 ## and that much further than the water, so that this ends in a curve and not in corners of the grid
const REACH := 30.0 ## how far from the water a bank may go up
const WIDE := I.M * 4 + 1

var isl: I
var build: RefCounted
var _y := {} ## point of the grid -> how high it is to be
var _off := {} ## and how far it is from the water


func _init(p_build: RefCounted, rivers: RefCounted) -> void:
	build = p_build
	isl = build.isl
	isl.river_first = rivers.first
	isl.river_x = rivers.x
	isl.river_z = rivers.z
	isl.river_y = rivers.y
	isl.river_half = rivers.half
	for n in isl.river_first.size() - 1:
		for p in range(isl.river_first[n], isl.river_first[n + 1] - 1):
			_piece(p)
	var many := 0
	var was := isl.fine_cell.size()
	for key: int in _y:
		var i := key % WIDE
		var j := key / WIDE
		var x := i * 4.0 - I.HALF
		var z := j * 4.0 - I.HALF
		var much := smoothstep(0.3, 3.5, _solid_room(x, z))
		if much == 0.0:
			continue
		var y := isl.look(x, z, -1e9).x
		var goal := clampf(y, _y[key].x, _y[key].y)
		if _off[key] < 1.5:
			build._fixed[key] = true
		if absf(goal - y) < 0.04:
			continue
		many += 1
		build._put_height(i, j, roundf(lerpf(y, goal, much) * 32.0) / 32.0)
	isl.index_rivers()
	_find_pipes()
	print("  %d points of the grid lie in river beds, in %d more squares" % [many, isl.fine_cell.size() - was])


## The lowest and the highest that the land may be round a piece of a river.
func _piece(p: int) -> void:
	var a := Vector2(isl.river_x[p], isl.river_z[p])
	var b := Vector2(isl.river_x[p + 1], isl.river_z[p + 1])
	var ab := b - a
	var ll := maxf(ab.length_squared(), 0.01)
	var far := maxf(maxf(isl.river_half[p], isl.river_half[p + 1]) + WET, FLAT) + REACH
	for j in range(maxi(ceili((minf(a.y, b.y) - far + I.HALF) / 4.0), 0), mini(int((maxf(a.y, b.y) + far + I.HALF) / 4.0), WIDE - 1) + 1):
		for i in range(maxi(ceili((minf(a.x, b.x) - far + I.HALF) / 4.0), 0), mini(int((maxf(a.x, b.x) + far + I.HALF) / 4.0), WIDE - 1) + 1):
			var at := Vector2(i * 4.0 - I.HALF, j * 4.0 - I.HALF)
			var t := clampf((at - a).dot(ab) / ll, 0.0, 1.0)
			var d := at.distance_to(a + ab * t)
			if d > far:
				continue
			var level := lerpf(isl.river_y[p], isl.river_y[p + 1], t)
			var half := lerpf(isl.river_half[p], isl.river_half[p + 1], t)
			var bed := maxf(half + WET, FLAT)
			var e := d - bed
			# Where it bends to and fro there are banks of stones, now on this side, now on that.
			var side := signf(ab.cross(at - a))
			var stones := maxf(side * sin((p + t) * 8.0 / (16.0 + half * 7.0)), 0.0) * half * 1.7 * smoothstep(0.9, 1.6, half)
			var key := j * WIDE + i
			var lo := -1e9
			var hi := 1e9
			if e < 0.0:
				var deep := minf(0.1 + 0.13 * half, 0.75)
				hi = level - lerpf(deep, 0.1, pow(d / bed, 2.0))
				lo = hi if level > I.WATER_Y + 0.05 else lo
			elif e < stones:
				hi = level - 0.1 + minf(e * 0.25, 0.2) + 0.25 * e / stones
				lo = hi - 0.05
			else:
				e -= stones
				var cut := isl.land_y(at.x, at.y) - level
				hi = level - 0.1 + minf(stones, 0.8) * 0.5 + e * clampf(0.42 + cut * 0.045, 0.42, 1.05)
				if e < 7.0 and level > I.WATER_Y + 0.3:
					lo = minf(level + 0.2 - maxf(e - 2.5, 0.0) * 0.45, hi)
			if _y.has(key):
				var old: Vector2 = _y[key]
				hi = minf(hi, old.y)
				lo = minf(maxf(lo, old.x), hi)
				e = minf(e, _off[key])
			_y[key] = Vector2(lo, hi)
			_off[key] = e


## Where a brook goes under a road that lies on the ground, and comes out again: a wall with
## a hole in it on either side.
func _find_pipes() -> void:
	const ROOM := 1.5
	for n in isl.river_first.size() - 1:
		var under := false
		for p in range(isl.river_first[n], isl.river_first[n + 1] - 1):
			var a := Vector2(isl.river_x[p], isl.river_z[p])
			var b := Vector2(isl.river_x[p + 1], isl.river_z[p + 1])
			var way := (b - a).normalized()
			for m in 8:
				var at := a.lerp(b, m / 8.0)
				var now := _solid_room(at.x, at.y) < ROOM
				if now != under:
					var out := way if under else -way # which way one looks out of it
					var level := lerpf(isl.river_y[p], isl.river_y[p + 1], m / 8.0)
					isl.pipes.append_array(PackedFloat32Array([at.x, at.y, out.angle(), level, isl.river_half[p]]))
				under = now
	print("  brooks go through %d pipes" % (isl.pipes.size() / 10))


## How far it is to a road that lies on the ground; under bridges a river goes on.
func _solid_room(x: float, z: float) -> float:
	var c := clampi(int((z + I.HALF) / I.STEP), 0, I.M - 1) * I.M + clampi(int((x + I.HALF) / I.STEP), 0, I.M - 1)
	var best := I.VERGE
	for n in range(isl._first[c], isl._first[c + 1]):
		var s := isl._segs[n]
		if isl._sdeck[s] == 1:
			continue
		var px := x - isl._sx[s]
		var pz := z - isl._sz[s]
		var t := clampf((px * isl._sdx[s] + pz * isl._sdz[s]) * isl._sinv[s], 0.0, 1.0)
		best = minf(best, Vector2(px - isl._sdx[s] * t, pz - isl._sdz[s] * t).length() - isl._sout[s])
	return best
