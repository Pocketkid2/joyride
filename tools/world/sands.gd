extends SceneTree
## Puts on the public beaches what people bring and what belongs there, once everything else of
## the island stands: towels, umbrellas, chairs, nets, trash cans, showers and the sign at the
## street. Who lies, sits, wades and swims there is said with it, see Sands; nobody is there
## before a player comes, see Bathers.

const Patch := preload("res://tools/world/patch.gd")

const STEP := 4.0 ## the sand is known every 4 m along the water
const CAMPS := 0.155 ## for each metre of water's edge where most people are
const ROOM := 2.5 ## metres round the middle of what a few people have with them

var isl: Island
var patch: Patch
var rng := RandomNumberGenerator.new()
var out := PackedFloat32Array()
var taken: Array[Vector3] = [] ## x, z and how much room that takes


func _init() -> void:
	isl = Island.get_it()
	patch = Patch.new(isl)
	out.clear()
	var said: Array[String] = []
	for n in isl.beaches.size():
		var before := out.size()
		_beach(n)
		said.append("%s %d" % [isl.beaches[n][0], (out.size() - before) / Sands.EACH])
	patch.all.sands = out
	patch.changed = true
	patch.save()
	print("On the beaches: %s" % ", ".join(said))
	quit()


func put(what: int, p: Vector2, yaw: float, look: int) -> void:
	out.append_array(PackedFloat32Array([what, snappedf(p.x, 1.0 / 32.0), snappedf(p.y, 1.0 / 32.0), snappedf(wrapf(yaw, -PI, PI), 1.0 / 256.0), look]))


func _beach(n: int) -> void:
	var b: Array = isl.beaches[n]
	var line: PackedFloat32Array = b[5]
	var many := line.size() / 5
	rng.seed = hash(Vector2i(b[1], b[2]))
	taken.clear()
	var o: int = b[4]
	var lot := Vector2(isl.ob_x[o], isl.ob_z[o])
	var middle := 0
	for k in many:
		if Vector2(line[k * 5], line[k * 5 + 1]).distance_to(lot) < Vector2(line[middle * 5], line[middle * 5 + 1]).distance_to(lot):
			middle = k
	_sign(n, o)
	_showers(o)
	# A net on the highest sand, one on either side of the lot.
	var nets := 0
	for off: int in [9, -9, 12, -12, 16, -16, 21, -21, 26, -26]:
		if nets < 2 and _net(line, middle + off):
			nets += 1
	# Trash cans along the back of the sand.
	for k in range(middle % 11, many, 11):
		var p := _on(line, k, maxf(line[k * 5 + 4] - 3.5, 15.0))
		if _free(p, 0.9):
			patch.add(Island.OB_BEACH, p, 0.3, 0.3, Vector2(1, 0), isl.land_y(p.x, p.y) - 0.3, isl.land_y(p.x, p.y) + 0.9, Sands.BARREL)
			taken.append(Vector3(p.x, p.y, 1.2))
	# People with towels: most of them before the lot, and nearer to the water than to the street.
	var wanted := int(many * STEP * CAMPS * 0.72)
	var camps := 0
	for tries in wanted * 9:
		if camps >= wanted:
			break
		var k := clampi(roundi(middle + rng.randfn(0.0, many * 0.27)), 1, many - 2)
		var deep := line[k * 5 + 4]
		var d := 8.5 + (deep - 13.0) * pow(rng.randf(), 1.5)
		if deep > 16.0 and _camp(_on(line, k + rng.randf() - 0.5, d), Vector2(line[k * 5 + 2], line[k * 5 + 3])):
			camps += 1
	# In the water, and where it runs up the sand.
	for k in int(many * STEP / 15.0):
		var i := clampi(roundi(middle + rng.randfn(0.0, many * 0.27)), 1, many - 2)
		var p := _on(line, i, rng.randf_range(-6.5, 2.0))
		if taken.all(func(q: Vector3) -> bool: return Vector2(q.x, q.y).distance_to(p) > 2.0):
			taken.append(Vector3(p.x, p.y, 1.0))
			put(Sands.WADER, p, rng.randf() * TAU, rng.randi() & 0xFFF)
	for k in maxi(int(many * STEP / 75.0), 2):
		var i := clampi(roundi(middle + rng.randfn(0.0, many * 0.22)), 1, many - 2)
		var p := _on(line, i, rng.randf_range(-34.0, -25.0))
		put(Sands.SWIMMER, p, rng.randf() * TAU, rng.randi() & 0xFFF)
	# Surfboards stuck in the sand, and a castle somebody has built.
	for k in 2:
		var i := clampi(roundi(middle + rng.randfn(0.0, many * 0.2)), 1, many - 2)
		var p := _on(line, i, rng.randf_range(4.0, 6.5))
		if _free(p, 1.6):
			put(Sands.CASTLE, p, rng.randf() * TAU, rng.randi() & 0xFFF)
			taken.append(Vector3(p.x, p.y, 1.6))
	# And up in each tower somebody who looks out for all of them.
	for q in isl.ob_x.size():
		if isl.ob_kind[q] == Island.OB_DOCK and isl.ob_look[q] & 15 == Sands.DECK and Vector2(isl.ob_x[q], isl.ob_z[q]).distance_to(Vector2(b[1], b[2])) < b[3]:
			var ahead := Vector2(isl.ob_s[q], -isl.ob_c[q])
			put(Sands.GUARD, Vector2(isl.ob_x[q], isl.ob_z[q]) + ahead * (Sands.DECK_HALF - 0.65), _yaw(ahead), hash(q) & 0xFFF)


## Which way somebody looks who looks there.
static func _yaw(d: Vector2) -> float:
	return atan2(-d.x, -d.y)


## A place on the sand, so far from the water.
func _on(line: PackedFloat32Array, k: float, d: float) -> Vector2:
	var many := line.size() / 5
	k = clampf(k, 0.0, many - 1.001)
	var i := int(k)
	var p := Vector2(line[i * 5], line[i * 5 + 1]).lerp(Vector2(line[i * 5 + 5], line[i * 5 + 6]), k - i)
	var n := Vector2(line[i * 5 + 2], line[i * 5 + 3]).lerp(Vector2(line[i * 5 + 7], line[i * 5 + 8]), k - i).normalized()
	return p + n * d


## Whether there is nothing but sand, `r` metres round.
func _free(p: Vector2, r: float) -> bool:
	for q in taken:
		if Vector2(q.x, q.y).distance_to(p) < q.z + r:
			return false
	for m in 8:
		var q := p + Vector2.from_angle(m * TAU / 8.0) * r
		if isl.road_room(q.x, q.y) < 1.0 or isl.lot_at(q.x, q.y, 1.0) != null or isl.in_something(q.x, q.y, 0.5) or isl.ground(q.x, q.y).y != Island.SAND or isl.by_river(q.x, q.y, 1.5):
			return false
	if isl.in_something(p.x, p.y, r):
		return false
	var t := isl.trees_in(Island._cell(p.x, p.y))
	for dz in [-r - 1.0, 0.0, r + 1.0]:
		for dx in [-r - 1.0, 0.0, r + 1.0]:
			var c := Island._cell(p.x + dx, p.y + dz)
			if c != Island._cell(p.x, p.y):
				t.append_array(isl.trees_in(c))
	for q in range(0, t.size(), 5):
		if Vector2(t[q], t[q + 1]).distance_to(p) < r + (0.4 if int(t[q + 4]) != Island.T_BUSH else 1.0):
			return false
	return absf(isl.land_y(p.x + 3.0, p.y) - isl.land_y(p.x - 3.0, p.y)) < 1.3


## What one to four people have brought: an umbrella, towels or low chairs, a cooler, a bag.
func _camp(p: Vector2, inland: Vector2) -> bool:
	if not _free(p, ROOM):
		return false
	taken.append(Vector3(p.x, p.y, ROOM))
	var sun := rng.randf_range(-0.45, 0.45) # which way they have turned, off the water
	var to_sea := (-inland).rotated(sun)
	var side := Vector2(-to_sea.y, to_sea.x)
	var yaw := _yaw(to_sea)
	var people: int = [1, 2, 2, 2, 3, 3, 4][rng.randi() % 7]
	var shade := rng.randf() < 0.68
	var sits := rng.randf() < 0.30 # they have chairs with them
	var colour := rng.randi() & 15
	if shade:
		put(Sands.UMBRELLA, p - to_sea * 0.55, yaw + PI + rng.randf_range(-0.5, 0.5), rng.randi() & 15)
	for k in people:
		var x := (k - (people - 1) * 0.5) * 1.12
		var at := p + side * (x + rng.randf_range(-0.10, 0.10) + (0.35 if people == 1 and shade else 0.0)) + to_sea * rng.randf_range(0.15, 0.5)
		var turned := yaw + rng.randf_range(-0.10, 0.10)
		var there := rng.randf() < 0.86 # the others are in the water
		var how := Sands.NOBODY if not there else Sands.SITS if sits or rng.randf() < 0.34 else Sands.ON_BACK if rng.randf() < 0.62 else Sands.ON_FRONT
		put(Sands.CHAIR if sits else Sands.TOWEL, at, turned, how | ((colour + k * 5) & 15) << 2 | (rng.randi() & 0x3F) << 6)
	if rng.randf() < 0.55:
		put(Sands.COOLER, p + side * ((people * 0.56 + 0.42) * (1.0 if colour & 1 else -1.0)) - to_sea * 0.35, yaw + rng.randf_range(-0.5, 0.5), rng.randi() & 15)
	if rng.randf() < 0.6:
		put(Sands.BAG, p - side * ((people * 0.56 + 0.34) * (1.0 if colour & 1 else -1.0)) - to_sea * 0.5, rng.randf() * TAU, rng.randi() & 15)
	if rng.randf() < 0.10:
		put(Sands.BOARD, p - to_sea * 1.5 + side * rng.randf_range(-0.8, 0.8), yaw + rng.randf_range(-0.6, 0.6), rng.randi() & 15)
	return true


## Two posts with a net, and four who play. It hangs across the beach, so that nobody has the sun
## over the sea in their eyes alone.
func _net(line: PackedFloat32Array, k: int) -> bool:
	if k < 3 or k > line.size() / 5 - 4:
		return false
	var deep := line[k * 5 + 4]
	if deep < 26.0:
		return false
	var n := Vector2(line[k * 5 + 2], line[k * 5 + 3])
	for d: float in [deep - 7.5, deep - 10.5, deep - 14.0]:
		if d < 14.0:
			break
		var p := _on(line, k, d)
		var t := Vector2(-n.y, n.x)
		var ok := true
		for a: float in [-1.0, 0.0, 1.0]:
			ok = ok and _free(p + t * a * 5.6, 4.6)
		if not ok:
			continue
		for side: float in [-1.0, 1.0]:
			var q := p + n * side * (Sands.NET_HALF + 0.05)
			var y := isl.land_y(q.x, q.y)
			patch.add(Island.OB_BEACH, q, 0.06, 0.06, n, y - 0.5, Sands.net_y(isl, Vector3(p.x, 0, p.y), Vector3(n.x, 0, n.y)) + 2.5, Sands.POST)
		taken.append(Vector3(p.x, p.y, 4.5))
		for a: float in [-1.0, 1.0]:
			taken.append(Vector3(p.x + t.x * a * 5.6, p.y + t.y * a * 5.6, 4.5))
		put(Sands.NET, p, atan2(-n.y, n.x), rng.randi() & 15)
		for q: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]: # across the net, and along it
			put(Sands.PLAYER, p + t * q.x * 3.9 + n * q.y * 1.9, _yaw(-t * q.x), rng.randi() & 0xFFF)
		return true
	return false


## The name of the beach beside the way in from the street.
func _sign(n: int, o: int) -> void:
	var lot := CarPark.of(isl, o)
	if lot == null or lot.gates.is_empty():
		return
	var g := lot.gates[0]
	for side: float in [1.0, -1.0]:
		for off: float in [3.0, 4.0, 5.5, 8.0]:
			# On the strip between the sidewalk and the cars.
			var q := lot.place(g.x + side * (CarPark.GATE + off), lot.far - 0.1)
			if isl.road_room(q.x, q.y) < 0.15 or isl.in_something(q.x, q.y, 1.9):
				continue
			var clear := true
			for t in isl.tree_x.size():
				clear = clear and Vector2(isl.tree_x[t], isl.tree_z[t]).distance_to(q) > 2.4
			if clear:
				var y := isl.land_y(q.x, q.y)
				patch.add(Island.OB_BEACH, q, 1.9, 0.1, Vector2(isl.ob_c[o], isl.ob_s[o]), y - 0.6, y + 2.3, Sands.SIGN | n << 4)
				return


## To wash off the sand, beside the restrooms.
func _showers(lot: int) -> void:
	for o in isl.ob_x.size():
		if isl.ob_kind[o] != Island.OB_BEACH or isl.ob_look[o] & 15 != Sands.RESTROOMS or Vector2(isl.ob_x[o] - isl.ob_x[lot], isl.ob_z[o] - isl.ob_z[lot]).length() > 70.0:
			continue
		var ax := Vector2(isl.ob_c[o], isl.ob_s[o])
		for side: float in [1.0, -1.0]:
			var p := Vector2(isl.ob_x[o], isl.ob_z[o]) + ax * side * (isl.ob_hx[o] + 2.6)
			if isl.road_room(p.x, p.y) > 2.0 and isl.lot_at(p.x, p.y, 1.5) == null and not isl.in_something(p.x, p.y, 1.4):
				var y := isl.land_y(p.x, p.y)
				patch.add(Island.OB_BEACH, p, 0.15, 0.15, ax, y - 0.5, y + 2.25, Sands.SHOWER)
				taken.append(Vector3(p.x, p.y, 1.8))
				return
