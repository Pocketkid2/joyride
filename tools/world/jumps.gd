extends SceneTree
## Looks for places for the ramps in build.gd: a clear and even run-up, something to jump over,
## and a clear and even piece of land to come down on. Prints them, the best first.
var p: Island
func room(x: float, z: float, r: float) -> bool:
	var y := p.ground(x, z).x
	var q := p.push_out(x, z, r, y + 0.6, y + 3.5)
	return q.distance_to(Vector2(x, z)) < 0.01
func _init() -> void:
	p = Island.get_it()
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	var found: Array = []
	var t0 := Time.get_ticks_msec()
	var tried := 0
	while Time.get_ticks_msec() - t0 < 230000:
		tried += 1
		var x := rng.randf_range(-4700, 4700)
		var z := rng.randf_range(-4400, 4500)
		var l := p.look(x, z)
		if l.y == Island.WATER or l.y == Island.ROAD or l.y == Island.DIRT:
			continue
		var yaw := rng.randf() * TAU
		var f := Vector2(cos(yaw), sin(yaw))
		var y0 := l.x
		# the run-up
		var ok := true
		var last := y0
		var slope := 0.0
		for k in range(0, 24):
			var q := Vector2(x, z) - f * (7.0 + k * 5.0)
			var g := p.look(q.x, q.y)
			if g.y == Island.WATER or absf(g.x - last) > 0.55 or (k > 0 and absf((g.x - last) - slope) > 0.3) or p.road_at(q.x, q.y) >= 0 and k < 3:
				ok = false
				break
			slope = g.x - last if k > 0 else 0.0
			last = g.x
		if not ok or absf(last - y0) > 7.0:
			continue
		# what lies ahead
		var score := 0.0
		var road := 0.0
		var wet := 0
		var low := y0
		var gap := 0.0
		for k in range(1, 9):
			var q := Vector2(x, z) + f * (7.0 + k * 4.0)
			var g := p.look(q.x, q.y)
			low = minf(low, g.x)
			if g.y == Island.WATER:
				wet += 1
			var e := p.road_at(q.x, q.y)
			if e >= 0:
				road = maxf(road, [6.0, 3.0, 5.0, 2.0, 0.5, 3.0, 1.0, 0.0][p.edge_cls[e]])
		score = road + wet * 1.0 + clampf((y0 - low) * 0.8, 0.0, 6.0)
		if score < 3.0:
			continue
		# landing: from 38 to 110 m beyond the lip
		var ahead := 0.0
		for k in range(0, 17):
			var q := Vector2(x, z) + f * (42.0 + k * 5.0)
			var g := p.look(q.x, q.y)
			if g.y == Island.WATER or g.x > y0 + 1.5 + k * 0.1 or k > 0 and absf(g.x - ahead) > 1.0:
				ok = false
				break
			ahead = g.x
		if not ok:
			continue
		for k in range(-24, 23):
			var q := Vector2(x, z) + f * k * 5.0
			var r := 4.5 if k < 9 else 6.5
			if k * 5.0 > 5.0 and k * 5.0 < 40.0:
				r = 3.0
			if not room(q.x, q.y, r):
				ok = false
				break
		if not ok:
			continue
		found.append([score, x, z, yaw, p.place_name(x, z), road, wet, y0 - low, p.use_at(x, z)])
	found.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	print("tried ", tried, " found ", found.size())
	var kept: Array = []
	for a in found:
		var near := false
		for b in kept:
			near = near or Vector2(a[1] - b[1], a[2] - b[2]).length() < 350.0
		if near:
			continue
		kept.append(a)
		print("%.1f  %.0f %.0f  yaw %.2f  %s  road %.0f wet %d drop %.1f use %d" % a)
	quit()
