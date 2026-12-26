extends RefCounted
## Lets rain make the mountains. The land is lifted a little at a time, and every brook
## cuts down the faster the more water comes together in it. What is left standing
## between the canyons are long ridges with side ridges of their own, as in the coastal
## mountains of California. Noise alone makes spikes and lumps.
##
## It is worked out on a coarse grid first and then on finer ones, so that the big
## canyons are there before the small ones.

const CUT := 0.2 ## how fast water cuts
const GATHER := 0.4 ## and how much faster where more of it comes together
const STEEPEST := 0.72 ## earth does not lie any steeper than that
const ROUNDS: Array[int] = [130, 34, 12] ## of lifting and cutting, on grids of 64, 32 and 16 m
const LIFT := 10.5 ## metres a round, where the land rises the most


## `h` is what the land is like without them, below which nothing is cut, and `lift` how much it rises, 0 to 1, both
## `n` by `n` numbers `step` metres apart. Where it is 0 nothing changes: there the
## rivers end.
static func carve(h: PackedFloat32Array, lift: PackedFloat32Array, n: int, step: float, p_seed: int) -> PackedFloat32Array:
	var noise := FastNoiseLite.new()
	noise.seed = p_seed + 401
	noise.frequency = 1.0 / 260.0
	noise.fractal_octaves = 3
	var now := PackedFloat32Array()
	var last := 0
	for level in ROUNDS.size():
		var by := 4 >> level
		var w := (n - 1) / by + 1
		var base := PackedFloat32Array()
		var up := PackedFloat32Array()
		base.resize(w * w)
		up.resize(w * w)
		for j in w:
			for i in w:
				base[j * w + i] = h[j * by * n + i * by]
				up[j * w + i] = lift[j * by * n + i * by] * (1.0 + 0.35 * noise.get_noise_2d(i * by * step * 0.35, j * by * step * 0.35))
		var cur := base.duplicate()
		for j in w:
			for i in w:
				var k := j * w + i
				if up[k] <= 0.0:
					continue
				var rough := noise.get_noise_2d(i * by * step, j * by * step)
				if level == 0:
					cur[k] += 6.0 + 6.0 * rough
				else: # what the coarser grid says, and a little of its own
					var a := (j >> 1) * last + (i >> 1)
					var x1 := a + (i & 1)
					var z1 := a + (j & 1) * last
					cur[k] = (now[a] + now[x1] + now[z1] + now[z1 + (i & 1)]) * 0.25 + rough * 2.5
		now = _rain(cur, up, w, step * by, ROUNDS[level], LIFT if level == 0 else LIFT * 0.6, base)
		last = w
	return now


static func _rain(cur: PackedFloat32Array, up: PackedFloat32Array, w: int, dx: float, rounds: int, lift: float, floor_h: PackedFloat32Array) -> PackedFloat32Array:
	var rises := PackedInt32Array()
	for k in w * w:
		if up[k] > 0.0:
			rises.append(k)
	var many := rises.size()
	var ways := PackedInt32Array([-1, 1, -w, w, -w - 1, -w + 1, w - 1, w + 1])
	var to := PackedInt32Array()
	to.resize(w * w)
	var far := PackedFloat32Array()
	far.resize(w * w)
	var water := PackedFloat32Array()
	water.resize(w * w)
	var order := PackedInt64Array()
	order.resize(many)
	var slant := dx * 1.41421
	var cell := dx * dx
	# Water never runs quite straight: every place likes some ways better than others.
	var rng := RandomNumberGenerator.new()
	rng.seed = w
	var likes := PackedFloat32Array()
	likes.resize(w * w)
	for k in w * w:
		likes[k] = rng.randf()
	for r in rounds:
		# Which way it flows from every place: down the steepest side.
		for m in many:
			var k := rises[m]
			var y := cur[k]
			var best := 0.0
			var goes := -1
			for d in 8:
				var s := (y - cur[k + ways[d]]) / (dx if d < 4 else slant) * (0.9 + 0.2 * likes[k + ways[d]])
				if s > best:
					best = s
					goes = d
			to[k] = k + ways[goes] if goes >= 0 else -1
			far[k] = dx if goes < 4 else slant
			water[k] = cell
			order[m] = int((y + 100.0) * 1024.0) << 24 | k
		order.sort()
		# From the top down the water gathers,
		for m in range(many - 1, -1, -1):
			var k := order[m] & 0xFFFFFF
			if to[k] >= 0:
				water[to[k]] += water[k]
		# and from the bottom up everything is lifted and cut.
		for m in many:
			var k := order[m] & 0xFFFFFF
			var t := to[k]
			if t < 0: # a hole fills up until it runs over
				var least := 1e9
				for d in 8:
					least = minf(least, cur[k + ways[d]])
				cur[k] = maxf(cur[k], least) + 0.3
				continue
			var f := CUT * pow(water[k], GATHER) / far[k]
			var y := (cur[k] + lift * up[k] + f * cur[t]) / (1.0 + f)
			cur[k] = maxf(minf(y, cur[t] + STEEPEST * far[k]), floor_h[k])
	return cur


## Takes the edge off ridges and beds.
static func soften(h: PackedFloat32Array, lift: PackedFloat32Array, n: int, times: int, much: float) -> void:
	for r in times:
		var was := h.duplicate()
		for j in range(1, n - 1):
			for i in range(1, n - 1):
				var k := j * n + i
				if lift[k] > 0.0:
					h[k] = lerpf(was[k], (was[k - 1] + was[k + 1] + was[k - n] + was[k + n]) * 0.2 + (was[k - n - 1] + was[k - n + 1] + was[k + n - 1] + was[k + n + 1]) * 0.05, much)
