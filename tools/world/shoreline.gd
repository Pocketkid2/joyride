extends RefCounted
## The line where land and water meet. The roads are laid by a coast that is only known in
## steps of 16 m: good enough for them, but from the air its corners show. Once they lie this
## finds the same line exactly, takes the corners off it, and gives the beach its shape: the
## slope that the waves run up, and the level sand behind it.

const Land := preload("res://tools/world/land.gd")

const REACH := 150.0 ## metres to both sides of it that are made anew
const ROUND := 3 ## how often the line is smoothed
const N := Land.N
const STEP := Land.STEP
const WATER := -1.4 ## where the surface is, see Island.WATER_Y

var land: RefCounted


func _init(p_land: RefCounted) -> void:
	land = p_land
	_settle()


## How high a beach is that far from the water, which is where it is 0.
static func beach(s: float) -> float:
	if s <= 0.0: # shallow first, so that one can wade
		return WATER + maxf(s * 0.062 - 0.35 * smoothstep(-20.0, -60.0, s), -26.0)
	return WATER + 1.75 * (1.0 - exp(-s / 15.0)) + s * 0.004 + 2.55 * smoothstep(38.0, 110.0, s)


## The same as the land was made with, see Land._raise.
static func _old(s: float) -> float:
	if s < 0.0:
		return Land.SEA - 0.4 + maxf(s * 0.055, -26.0)
	return Land.SEA - 0.4 + 5.2 * smoothstep(0.0, 110.0, s)


func _settle() -> void:
	var exact := _distances()
	for r in ROUND:
		exact = _rounder(exact)
	# The rest of the land keeps what it has above the beach it was given.
	for k in N * N:
		var s := exact[k]
		var was: float = land.coast[k]
		if absf(s) > REACH and absf(was) > REACH:
			continue
		var p := Vector2(k % N, k / N) * STEP - Vector2(Land.HALF, Land.HALF)
		if land.fields.keeps(p) or land.fields.inside(p.x, p.y) > -8.0:
			continue
		var y := beach(s)
		if s > 0.0 and was > 0.0:
			y += (land.h[k] - _old(was)) * smoothstep(6.0, 70.0, s)
		if s > 0.0:
			y = maxf(y, beach(minf(s, 40.0)))
		land.h[k] = lerpf(y, land.h[k], smoothstep(110.0, REACH, absf(s)) if was * s > 0.0 else 0.0)
	land.coast = exact


const WASH := 24.0 ## metres to both sides of the water with heights every 4 m
const CUSPS := 1.7 ## the waves cut it in and out by that much

## Gives the edge of the water its heights every 4 m, once the land is there. What is further
## off, and at walls and roads, stays as it is.
func finely(build: RefCounted) -> void:
	const M := Land.N - 1
	const WIDE := M * 4 + 1
	var isl: RefCounted = build.isl
	var quays: RefCounted = build.lay.quays
	var coast: PackedFloat32Array = land.coast
	var wind := FastNoiseLite.new()
	wind.seed = 41
	wind.frequency = 1.0 / 46.0
	wind.fractal_octaves = 2
	var mine := {}
	for j in range(1, M - 1):
		for i in range(1, M - 1):
			var k := j * N + i
			var lo := minf(minf(coast[k], coast[k + 1]), minf(coast[k + N], coast[k + N + 1]))
			var hi := maxf(maxf(coast[k], coast[k + 1]), maxf(coast[k + N], coast[k + N + 1]))
			if lo > WASH or hi < -WASH or isl._fine_of[j * M + i] >= 0:
				continue
			var p := Vector2(i + 0.5, j + 0.5) * STEP - Vector2(Land.HALF, Land.HALF)
			var wall: Vector3 = quays.at(p)
			if wall != Vector3.INF and wall.z > 0.0 and wall.x < 60.0 or land.fields.keeps(p) or Land.Airfields.inside(p.x, p.y) > -24.0:
				continue
			mine[j * M + i] = true
	for c: int in mine:
		build._make_fine(c % M, c / M)
	var done := {}
	for c: int in mine:
		var k := c / M * N + c % M
		var corners := PackedFloat32Array([beach(coast[k]), beach(coast[k + 1]), beach(coast[k + N]), beach(coast[k + N + 1])])
		for v in 5:
			for u in 5:
				var i := c % M * 4 + u
				var j := c / M * 4 + v
				if done.has(j * WIDE + i):
					continue
				done[j * WIDE + i] = true
				var all := true # no square beside it that stays as it was
				for b in range((j - 1) / 4, j / 4 + 1):
					for a in range((i - 1) / 4, i / 4 + 1):
						all = all and mine.has(b * M + a)
				var x := i * 4.0 - Land.HALF
				var z := j * 4.0 - Land.HALF
				var much := smoothstep(0.5, 7.0, isl.road_room(x, z))
				if not all or much == 0.0:
					continue
				var s := at(coast, x, z)
				s += CUSPS * wind.get_noise_2d(x, z) * 1.6 * smoothstep(34.0, 12.0, absf(s))
				var flat := lerpf(lerpf(corners[0], corners[1], u * 0.25), lerpf(corners[2], corners[3], u * 0.25), v * 0.25)
				var was: float = isl.look(x, z, -1e9).x
				build._put_height(i, j, roundf((was + (beach(s) - flat) * much) * 32.0) / 32.0)
	print("  %d squares of shore" % mine.size())


## The same for the game, in steps of half a metre with 127 for the line itself: the waves
## break along it. At walls the water is deep.
func waves(quays: RefCounted) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(N * N)
	for k in N * N:
		var s: float = land.coast[k]
		var p := Vector2(k % N, k / N) * STEP - Vector2(Land.HALF, Land.HALF)
		var wall: Vector3 = quays.at(p)
		if wall != Vector3.INF and wall.z > 0.0:
			s = minf(s, lerpf(-63.0, 63.0, smoothstep(30.0, 90.0, absf(wall.x))))
		out[k] = clampi(roundi(s * 2.0) + 127, 0, 254)
	return out


## How far every place is from the line, less than 0 in the sea: exactly where that is near.
func _distances() -> PackedFloat32Array:
	var raw: PackedFloat32Array = land._first_coast.duplicate()
	# Islets have been sunk, and ponds are filled now: only what hangs together with the edge is sea.
	var wet := PackedByteArray()
	wet.resize(N * N)
	for k in N * N:
		wet[k] = int(land.coast[k] < 0.0)
	var sea: PackedByteArray = land._spread(wet, 1, 0)
	for k in N * N:
		if (raw[k] < 0.0) != (sea[k] == 1):
			raw[k] = clampf(-raw[k], -9.0, 9.0)
	var out := PackedFloat32Array()
	out.resize(N * N)
	out.fill(1e9)
	var many := 0
	for j in range(1, N - 2):
		for i in range(1, N - 2):
			var k := j * N + i
			var at := [raw[k], raw[k + 1], raw[k + N + 1], raw[k + N]]
			var cuts: Array[Vector2] = []
			for q in 4:
				var a: float = at[q]
				var b: float = at[(q + 1) % 4]
				if (a < 0.0) != (b < 0.0):
					var from := Vector2([0, 1, 1, 0][q], [0, 0, 1, 1][q])
					var to := Vector2([1, 1, 0, 0][q], [0, 1, 1, 0][q])
					cuts.append((from.lerp(to, a / (a - b)) + Vector2(i, j)) * STEP)
			for c in range(0, cuts.size() - 1, 2):
				many += 1
				_near(out, cuts[c], cuts[c + 1])
	for k in N * N:
		if out[k] > 1e8: # further off than that it need not be exact
			out[k] = maxf(absf(land.coast[k]), REACH + 20.0)
		if sea[k] == 1:
			out[k] = -out[k]
	print("  %.0f km of coast" % (many * 13.0 / 1000.0))
	return out


func _near(out: PackedFloat32Array, a: Vector2, b: Vector2) -> void:
	var far := REACH + 40.0
	var lo := ((a.min(b) - Vector2(far, far)) / STEP).ceil().clamp(Vector2.ZERO, Vector2(N - 1, N - 1))
	var hi := ((a.max(b) + Vector2(far, far)) / STEP).floor().clamp(Vector2.ZERO, Vector2(N - 1, N - 1))
	for j in range(int(lo.y), int(hi.y) + 1):
		for i in range(int(lo.x), int(hi.x) + 1):
			var p := Vector2(i, j) * STEP
			var d := p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b))
			if d < out[j * N + i]:
				out[j * N + i] = d


func _rounder(d: PackedFloat32Array) -> PackedFloat32Array:
	var out := d.duplicate()
	for j in range(1, N - 1):
		for i in range(1, N - 1):
			var k := j * N + i
			if absf(d[k]) < REACH + 20.0:
				out[k] = d[k] * 0.25 + (d[k - 1] + d[k + 1] + d[k - N] + d[k + N]) * 0.125 + (d[k - N - 1] + d[k - N + 1] + d[k + N - 1] + d[k + N + 1]) * 0.0625
	return out


## How far a place is from the line, as even as a road: between its corners the field is a
## curve that goes through all of them.
static func at(d: PackedFloat32Array, x: float, z: float) -> float:
	var gx := clampf((x + Land.HALF) / STEP, 1.0, N - 2.001)
	var gz := clampf((z + Land.HALF) / STEP, 1.0, N - 2.001)
	var i := int(gx)
	var j := int(gz)
	var u := gx - i
	var v := gz - j
	var rows := PackedFloat32Array([0, 0, 0, 0])
	for m in 4:
		var k := (j + m - 1) * N + i
		rows[m] = cubic_interpolate(d[k], d[k + 1], d[k - 1], d[mini(k + 2, N * N - 1)], u)
	return cubic_interpolate(rows[1], rows[2], rows[0], rows[3], v)
