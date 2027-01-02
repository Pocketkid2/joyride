extends RefCounted
## The shape of the island before anything is built on it: where the sea begins, how
## high the land is and what grows there.

const Rivers := preload("res://tools/world/rivers.gd")
const Airfields := preload("res://tools/world/airfields.gd")

const HALF := 5120.0
const STEP := 16.0
const N := 641 ## heights along one side
const SEA := -1.4

## Added to the distance from the coast: x, z, metres, radius. More is land.
const BUMPS: Array[Array] = [
	[-1500, 4450, -1300, 560], [-3500, 3700, 420, 420], [900, -4500, -900, 520], [3500, -3400, 500, 600],
	[4650, 700, -900, 560], [-4700, -900, -420, 380], [2300, 4500, -420, 420], [-3300, -3900, -500, 520], [-4300, 1500, 300, 500],
]
## Hills with a name: x, z, height, radius east-west, radius north-south. They are the
## suburbs above the city.
const HILLS: Array[Array] = [
	[-1500, 830, 100, 620, 310], [-300, 740, 92, 700, 330], [1100, 800, 90, 650, 320], [2300, 930, 84, 500, 290],
	[-2600, 780, 88, 500, 340],
]
## The one hill the city goes round: only villas stand on it.
const SIGNAL: Array[float] = [2060.0, 2040.0, 30.0, 250.0, 185.0]
## The city itself lies on a plain that rises by this much from the sea to the foot of
## the hills. So its blocks are level: nobody builds a grid of streets on a slope who
## does not have to.
const PLAIN := 5.0
## Towns on level ground of their own: x, z, radius, height.
const SHELVES: Array[Array] = [[2950, -520, 480, 34], [-1950, -3250, 400, 20], [3750, 760, 380, 9], [520, -3700, 420, 6]]
## Where the land rises and rivers cut mountains out of it: x, z, radius east-west and
## north-south, how much.
const RANGES: Array[Array] = [[0, -950, 2900, 1900, 1.0], [-2650, -2050, 1550, 1500, 0.72], [2350, -2150, 1300, 1050, 0.55]]
## Where it does not, for the farms and towns: x, z, both radii.
const VALLEYS: Array[Array] = [[2950, -650, 900, 850], [-1950, -3250, 420, 420], [520, -3700, 440, 440], [2950, -3000, 640, 640], [-3000, -2750, 330, 330]]
## The suburbs above the city begin where the second of them is, and north of the first
## it is all mountains.
const FOOT := Vector2(130.0, 720.0)
## The channel that comes up from the harbour.
const CHANNEL: Array[Vector2] = [Vector2(-1500, 4100), Vector2(-1420, 3500), Vector2(-1180, 3000), Vector2(-1080, 2500), Vector2(-820, 2050), Vector2(-780, 1750)]

var h := PackedFloat32Array()
var coast := PackedFloat32Array() ## metres to the coast, less than 0 in the sea
var _first_coast := PackedFloat32Array() ## the same before it was rounded to steps of 16 m, see Shoreline
var fields := Airfields.new() ## where planes come down
var _rough := FastNoiseLite.new()
var _ridge := FastNoiseLite.new()
var _soft := FastNoiseLite.new()


func _init(p_seed: int) -> void:
	for n: Array in [[_rough, 1.0 / 900.0, 4], [_ridge, 1.0 / 1500.0, 5], [_soft, 1.0 / 420.0, 3]]:
		var noise: FastNoiseLite = n[0]
		noise.seed = p_seed + n[2] * 7
		noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		noise.frequency = n[1]
		noise.fractal_octaves = n[2]
		noise.fractal_type = FastNoiseLite.FRACTAL_RIDGED if noise == _ridge else FastNoiseLite.FRACTAL_FBM
	_find_coast()
	_raise()


func at(k: int, l: int) -> float:
	return h[clampi(l, 0, N - 1) * N + clampi(k, 0, N - 1)]


func height(x: float, z: float) -> float:
	return _between(h, x, z)


func inland(x: float, z: float) -> float:
	return _between(coast, x, z)


func _between(a: PackedFloat32Array, x: float, z: float) -> float:
	var gx := clampf((x + HALF) / STEP, 0.0, N - 1.001)
	var gz := clampf((z + HALF) / STEP, 0.0, N - 1.001)
	var i := int(gx)
	var j := int(gz)
	var k := j * N + i
	return lerpf(lerpf(a[k], a[k + 1], gx - i), lerpf(a[k + N], a[k + N + 1], gx - i), gz - j)


## Which way is up, and how steeply, over `r` metres.
func slope(x: float, z: float, r := 40.0) -> Vector2:
	return Vector2(height(x + r, z) - height(x - r, z), height(x, z + r) - height(x, z - r)) / (2.0 * r)


## Half as wide as the channel is there, before anybody built walls along it.
static func channel_half(z: float) -> float:
	return lerpf(120.0, 34.0, clampf((4000.0 - z) / 1500.0, 0.0, 1.0))


## Where its middle is there.
static func channel_at(z: float) -> float:
	for k in CHANNEL.size() - 1:
		if z > CHANNEL[k + 1].y or k == CHANNEL.size() - 2:
			return lerpf(CHANNEL[k].x, CHANNEL[k + 1].x, clampf((CHANNEL[k].y - z) / (CHANNEL[k].y - CHANNEL[k + 1].y), 0.0, 1.0))
	return 0.0


func _find_coast() -> void:
	coast.resize(N * N)
	_first_coast.resize(N * N)
	var wet := PackedByteArray()
	wet.resize(N * N)
	for j in N:
		for i in N:
			var x := i * STEP - HALF
			var z := j * STEP - HALF
			var f := 1.0 - pow(pow(absf(x) / 4560.0, 2.7) + pow(absf(z - 60.0) / 4420.0, 2.7), 1.0 / 2.7)
			var d := f * 4400.0 + _rough.get_noise_2d(x, z) * 620.0
			for b in BUMPS:
				d += b[2] * exp(-((x - b[0]) * (x - b[0]) + (z - b[1]) * (z - b[1])) / (2.0 * b[3] * b[3]))
			for k in CHANNEL.size() - 1:
				var q := Geometry2D.get_closest_point_to_segment(Vector2(x, z), CHANNEL[k], CHANNEL[k + 1])
				d = minf(d, q.distance_to(Vector2(x, z)) - channel_half(q.y))
			d = maxf(d, Airfields.inside(x, z)) # won from the sea
			_first_coast[j * N + i] = d
			wet[j * N + i] = int(d < 0.0)
	# Ponds are filled in and islets sunk: only what hangs together with the edge is sea.
	var sea := _spread(wet, 1, 0)
	var land := _spread(wet, 0, (N / 2) * N + N / 2)
	for k in N * N:
		wet[k] = 1 if sea[k] == 1 or land[k] == 0 else 0
	# Distances: near enough by two passes with straight and slanting steps.
	for k in N * N:
		coast[k] = 1e6
	for j in range(1, N - 1):
		for i in range(1, N - 1):
			var k := j * N + i
			if wet[k] != wet[k + 1] or wet[k] != wet[k + N] or wet[k] != wet[k - 1] or wet[k] != wet[k - N]:
				coast[k] = STEP * 0.5
	for dir: int in [1, -1]:
		for jj in range(1, N - 1):
			var j := jj if dir == 1 else N - 1 - jj
			for ii in range(1, N - 1):
				var i := ii if dir == 1 else N - 1 - ii
				var k := j * N + i
				coast[k] = minf(coast[k], minf(minf(coast[k - dir], coast[k - dir * N]) + STEP, minf(coast[k - dir * N - 1], coast[k - dir * N + 1]) + STEP * 1.414))
	for j in N:
		for i in N:
			var k := clampi(j, 1, N - 2) * N + clampi(i, 1, N - 2)
			coast[j * N + i] = absf(coast[k]) * (-1.0 if wet[k] == 1 else 1.0)


func _spread(wet: PackedByteArray, what: int, from: int) -> PackedByteArray:
	var seen := PackedByteArray()
	seen.resize(N * N)
	var open := PackedInt32Array([from])
	seen[from] = 1
	while not open.is_empty():
		var k := open[open.size() - 1]
		open.remove_at(open.size() - 1)
		var i := k % N
		for q: int in [k - 1 if i > 0 else -1, k + 1 if i < N - 1 else -1, k - N, k + N]:
			if q >= 0 and q < N * N and seen[q] == 0 and wet[q] == what:
				seen[q] = 1
				open.append(q)
	return seen


## 1 where the city stands, 0 beyond it.
static func city(x: float, z: float) -> float:
	return smoothstep(1130.0, 1470.0, z) * (1.0 - smoothstep(3950.0, 4500.0, absf(x)))


static func blob(x: float, z: float, cx: float, cz: float, rx: float, rz: float) -> float:
	return Vector2((x - cx) / rx, (z - cz) / rz).length()


## Rivers on a grid like to run straight along it. This bends them all a little.
func _bend(lift: PackedFloat32Array) -> void:
	var straight := h.duplicate()
	var wind := FastNoiseLite.new()
	wind.seed = _rough.seed + 90
	wind.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	wind.frequency = 1.0 / 1100.0
	wind.fractal_type = FastNoiseLite.FRACTAL_NONE
	for j in N:
		for i in N:
			var k := j * N + i
			if lift[k] > 0.0:
				var x := i * STEP - HALF
				var z := j * STEP - HALF
				var much := smoothstep(0.0, 0.3, lift[k])
				h[k] = _between(straight, x + much * (wind.get_noise_2d(x, z) * 125.0 + wind.get_noise_2d(x * 2.6, z * 2.6 + 9000.0) * 24.0),
						z + much * (wind.get_noise_2d(x + 7000.0, z) * 125.0 + wind.get_noise_2d(x * 2.6 + 7000.0, z * 2.6) * 24.0))


func _raise() -> void:
	h.resize(N * N)
	var lift := PackedFloat32Array()
	lift.resize(N * N)
	for j in N:
		for i in N:
			var x := i * STEP - HALF
			var z := j * STEP - HALF
			var d := coast[j * N + i]
			if d < 0.0:
				h[j * N + i] = SEA - 0.4 + maxf(d * 0.055, -26.0)
				continue
			# From the beach up to a plain.
			var rough := _rough.get_noise_2d(x * 1.7 + 900.0, z * 1.7)
			var y := SEA - 0.4 + 5.2 * smoothstep(0.0, 110.0, d) + 13.0 * smoothstep(110.0, 1500.0, d) * (1.0 + rough)
			var warp := _soft.get_noise_2d(x * 0.35, z * 0.35) * 420.0
			var ridge := 0.5 + 0.5 * _ridge.get_noise_2d(x + warp * 0.6, z)
			# The foot of the mountains, on which the suburbs above the city lie. Everything
			# north of it is left to the rivers.
			var foot := smoothstep(FOOT.y, FOOT.x, z)
			var m := 1.0 - smoothstep(0.42, 1.0, blob(x + warp, z - warp, 0.0, -950.0, 2850.0, 2050.0))
			y += m * (75.0 + 430.0 * ridge * ridge) * (1.0 - foot)
			for q in HILLS:
				var e := blob(x + warp * 0.18, z + warp * 0.12, q[0], q[1], q[3], q[4])
				y += q[2] * exp(-e * e * 0.9)
			y += _soft.get_noise_2d(x, z) * 9.0 * smoothstep(80.0, 400.0, d)
			var up := 0.0
			for q in RANGES:
				up = maxf(up, q[4] * (1.0 - smoothstep(0.3, 1.0, blob(x + warp * 0.6, z - warp * 0.6, q[0], q[1], q[2], q[3]))))
			for q in VALLEYS:
				up *= smoothstep(0.75, 1.9, blob(x, z, q[0], q[1], q[2], q[3]))
			lift[j * N + i] = up * foot * smoothstep(90.0, 480.0, d) if up * foot > 0.004 and d > 100.0 else 0.0
			h[j * N + i] = y
	h = Rivers.carve(h, lift, N, STEP, _rough.seed)
	_bend(lift)
	Rivers.soften(h, lift, N, 1, 0.5)
	for j in N:
		for i in N:
			var x := i * STEP - HALF
			var z := j * STEP - HALF
			var d := coast[j * N + i]
			if d < 0.0:
				continue
			var y := h[j * N + i]
			var rough := _rough.get_noise_2d(x * 1.7 + 900.0, z * 1.7)
			# The farmland in the east is a wide shelf.
			var shelf := 1.0 - smoothstep(0.55, 1.15, blob(x, z, 2950.0, -650.0, 1250.0, 1200.0))
			y = lerpf(y, 34.0 + 7.0 * rough, shelf * smoothstep(60.0, 500.0, d))
			# A high valley for the village in the mountains.
			var basin := 1.0 - smoothstep(0.55, 1.6, blob(x, z, -620.0, -1720.0, 520.0, 440.0))
			y = lerpf(y, 205.0 + (x + 620.0) * 0.035 - (z + 1720.0) * 0.05 + 14.0 * rough, basin)
			for q in SHELVES:
				y = lerpf(y, minf(q[3], SEA - 0.4 + 5.2 * smoothstep(0.0, 110.0, d) + q[3] * smoothstep(110.0, 500.0, d)), 1.0 - smoothstep(0.85, 1.7, blob(x, z, q[0], q[1], q[2], q[2])))
			var level := SEA - 0.4 + 5.2 * smoothstep(0.0, 110.0, d) + PLAIN * smoothstep(110.0, 1700.0, d)
			var e := blob(x, z, SIGNAL[0], SIGNAL[1], SIGNAL[3], SIGNAL[4])
			level += SIGNAL[2] * exp(-e * e * 0.9)
			y = lerpf(y, level, city(x, z))
			h[j * N + i] = maxf(y, SEA + 0.15)
	fields.shape(self)
