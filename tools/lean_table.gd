extends SceneTree
## Tries out for every car, seat and direction how far somebody has to lean out of the
## window to shoot over there, and prints what goes into shared/sim/car_lean.gd:
##
##     godot --headless --path . -s tools/lean_table.gd
##
## A row each for a rifle, a bat and a rocket launcher.
## Wanted is the least that gets chest, arms and weapon past the metal, and that changes
## little from one direction to the next. --only=1,6 does only those cars.

const Clip := preload("res://tools/car_clip.gd")
const NEAR := 0.014 ## metres somebody may be in something: skin and shirts give way
const MOST := 0.03 ## and where there is no other way
const WITH: Array[Array] = [[WeaponDB.CARBINE, WeaponDB.SMG, WeaponDB.MACHINE_GUN, WeaponDB.HUNTING, WeaponDB.SHOTGUN], [WeaponDB.BAT], [WeaponDB.ROCKET]] ## as in CarLean


var _bumps := 0.0 ## how far something goes into what is on the roof: that may be if there is no other way


func _init() -> void:
	var only := CmdArgs.get_string("only").split(",", false)
	var t := Time.get_ticks_msec()
	for m in CarDB.COUNT:
		if only.is_empty() or str(m) in only:
			for seat in range(1, CarDB.SEATS[m]):
				var all := WITH.map(func(those: Array) -> String: return "\"%s\"" % _seat(m, seat, those))
				print("\t%d: [%s,\n\t\t\t%s,\n\t\t\t%s], # %s, seat %d" % ([m * 4 + seat] + all + [CarDB.NAMES[m], seat]))
	printerr("%.0f s" % ((Time.get_ticks_msec() - t) * 0.001))
	quit()


func _seat(m: int, seat: int, those: Array) -> String:
	var side := 1.0 if seat % 2 == 1 else -1.0
	CarLean.trial = Vector3(0, 0, 0.3)
	var bodies := those.map(func(w: int) -> BodyMoves: return Clip.posed(m, seat, w, Vector3.FORWARD))
	var can: Array[Array] = [] # for each direction what would do, each with what it costs
	for k in CarLean.BINS:
		var ways := []
		for x in range(0, 8):
			for y in range(0, 8):
				for z in range(0, 13):
					var how := CarLean.read(x, y, z)
					CarLean.trial = how
					_bumps = 0.0
					var deep := _deep(bodies, m, seat, side, CarLean.direction(side, k))
					if deep <= MOST:
						var off := how.x + sin(how.z) * 0.72 # how far that puts the head
						ways.append([how, maxf(off + 0.05, 0.0) + how.y * 0.4 + maxf(how.y - 0.14, 0.0) * 4.0 + how.z * 0.25 + maxf(deep - NEAR, 0.0) * 30.0 + _bumps * 10.0, x, y, z])
		ways.sort_custom(func(p: Array, q: Array) -> bool: return p[1] < q[1])
		can.append(ways.slice(0, 90))
	CarLean.trial = Vector3.INF
	return _smooth(can)


## How far anything goes into the car there, level, up and down.
func _deep(bodies: Array, m: int, seat: int, side: float, flat: Vector3) -> float:
	# A shot has to get away as well: level, or over the roof at least upwards.
	if CarAim.way(m, seat, bodies[0].hold.weapon, (flat + Vector3(0, 0.0 if flat.x * side > -0.2 else 0.3, 0)).normalized()).blocked:
		return 1.0
	var deep := 0.0
	for b: BodyMoves in bodies:
		for up: float in [0.0, 0.35, -0.3]:
			if up < 0.0 and flat.x * side < 0.3:
				continue # down there the car itself is in the way
			var dir := (flat + Vector3(0, up, 0)).normalized()
			Clip.turned(b, dir)
			var rods := Clip.rods(b, dir)
			if not Clip.is_out(m, seat, rods):
				return 1.0
			deep = maxf(deep, Clip.worst(m, side, rods, MOST)[0])
			if deep > MOST:
				return deep
			_bumps = maxf(_bumps, Clip.worst(m, side, rods, 1e9, true)[0])
	return deep


## The cheapest way all around, where every change costs as well.
func _smooth(can: Array[Array]) -> String:
	var n := can.size()
	var out := []
	out.resize(n)
	# Begin behind a gap, or anywhere twice round.
	var begin := 0
	for k in n:
		if can[k].is_empty() and not can[(k + 1) % n].is_empty():
			begin = k + 1
	var costs := []
	var from := []
	for j in n * 2:
		var here: Array = can[(begin + j) % n]
		var was: Array = can[(begin + j - 1 + n) % n]
		var c := PackedFloat32Array()
		var f := PackedInt32Array()
		for q: Array in here:
			var best := 0.0
			var by := -1
			if j > 0 and not was.is_empty():
				best = 1e9
				for i in was.size():
					var d: Vector3 = (q[0] as Vector3) - was[i][0]
					var takes: float = costs[j - 1][i] + d.x * d.x * 4.0 + d.y * d.y * 4.0 + d.z * d.z * 2.5
					if takes < best:
						best = takes
						by = i
			c.append(best + q[1])
			f.append(by)
		costs.append(c)
		from.append(f)
	var at := -1
	for j in range(n * 2 - 1, -1, -1):
		if can[(begin + j) % n].is_empty():
			at = -1
			continue
		if at < 0:
			at = 0
			for i in costs[j].size():
				if costs[j][i] < costs[j][at]:
					at = i
		if j < n * 3 / 2 and j >= n / 2: # the middle of it no longer knows where it began
			var q: Array = can[(begin + j) % n][at]
			out[(begin + j) % n] = CarLean.letters(q[2], q[3], q[4])
		at = from[j][at]
	var s := ""
	for k in n:
		s += out[k] if out[k] != null else "---"
	return s
