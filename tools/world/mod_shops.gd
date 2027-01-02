extends SceneTree
## Puts up the mod shops, where cars get another color and darker windows: each beside a street
## in a town, near to where one is wanted, on a level piece of land that nobody needs. Trees
## that stand there are taken out. Runs after bake.gd and base.gd, and does nothing if there
## are some already.

const Patch := preload("res://tools/world/patch.gd")
const WANTED: Array[Vector2] = [Vector2(-3400, 2050), Vector2(-1500, 2450), Vector2(1250, 2400), Vector2(300, 3650), Vector2(2900, 3000), Vector2(2950, -520), Vector2(520, -3650), Vector2(-4330, -420), Vector2(2950, -3000), Vector2(-1950, -3250)]
const NEAR := 600.0 ## metres from there
const APART := 900.0 ## from one to the next
const HALF := Vector2(7.0, 5.6)
const BACK := 9.9 ## metres from the sidewalk to the front
const UNEVEN := 0.24 ## metres that the ground under it may rise
const STEP := 0.13 ## and how far its floor may be above that where cars drive in
const SLOPE := 0.3 ## and that before it

var isl: Island
var patch: Patch
var _done: Array[Vector2] = []


func _init() -> void:
	isl = Island.get_it()
	if not isl.rooms_of(Rooms.MODS).is_empty():
		print("There are mod shops already")
		quit()
		return
	patch = Patch.new(isl)
	var gone := PackedByteArray()
	gone.resize(isl.tree_x.size())
	for want in WANTED:
		_put(want, gone)
	var kept := {"tree_x": PackedFloat32Array(), "tree_z": PackedFloat32Array(), "tree_kind": PackedByteArray()}
	for t in gone.size():
		if gone[t] == 0:
			kept.tree_x.append(isl.tree_x[t])
			kept.tree_z.append(isl.tree_z[t])
			kept.tree_kind.append(isl.tree_kind[t])
	patch.all.merge(kept, true)
	print("Mod shops: %d, and %d trees had to go" % [_done.size(), gone.count(1)])
	patch.save()
	quit()


func _put(want: Vector2, gone: PackedByteArray) -> void:
	var found: Array[Array] = []
	for e in isl.edge_a.size():
		var cls := isl.edge_cls[e]
		if cls not in [Island.AVENUE, Island.STREET, Island.LANE]:
			continue
		for p in range(isl.edge_first[e], isl.edge_first[e + 1] - 1):
			var a := Vector2(isl.pt_x[p], isl.pt_z[p])
			var b := Vector2(isl.pt_x[p + 1], isl.pt_z[p + 1])
			if isl.pt_deck[p] == 1 or a.distance_to(want) > NEAR + 60.0 or a.distance_to(b) < 0.5:
				continue
			var t := (b - a).normalized()
			var s := 0.0
			while s < a.distance_to(b):
				for side: float in [-1.0, 1.0]:
					var n := Vector2(-t.y, t.x) * side
					var edge := a + t * s + n * (Island.ROAD_HALF[cls] + Island.ROAD_WALK[cls])
					var worth := edge.distance_to(want)
					if worth < NEAR:
						found.append([worth, edge, n])
				s += 6.0
	found.sort_custom(func(x: Array, y: Array) -> bool: return x[0] < y[0])
	for f in found:
		if _try(f[1], f[2], gone):
			return
	print("NO ROOM for a mod shop at %s" % want)


func _try(edge: Vector2, n: Vector2, gone: PackedByteArray) -> bool:
	var at := edge + n * (BACK + HALF.y)
	for d in _done:
		if d.distance_to(at) < APART:
			return false
	for r in isl.room_ob.size():
		if Vector2(isl.ob_x[isl.room_ob[r]], isl.ob_z[isl.room_ob[r]]).distance_to(at) < 165.0:
			return false
	var ax := Vector2(n.y, -n.x) # its front looks to the street
	var least := 1e9
	var most := -1e9
	for i in range(-5, 6):
		for j in 13:
			var p := edge + ax * (i / 5.0 * (HALF.x + 1.6)) + n * (0.5 + j / 12.0 * (BACK + HALF.y * 2.0 + 0.6))
			var use := isl.use_at(p.x, p.y)
			if isl.road_room(p.x, p.y) < 0.05 or use in [Island.SEA, Island.BEACH, Island.PARK, Island.COMMON] or use >= Island.TURF or isl.lot_at(p.x, p.y, 0.8) != null:
				return false
			if j * (BACK + HALF.y * 2.0) / 12.0 > BACK - 0.5:
				var y := isl.ground(p.x, p.y, -1e9).x
				least = minf(least, y)
				most = maxf(most, y)
	if most - least > UNEVEN:
		return false
	for i in range(-7, 8):
		var p := edge + ax * i + n * (BACK - 0.2)
		if most - isl.ground(p.x, p.y, -1e9).x > STEP:
			return false
	for i in range(-4, 5):
		for j in 6:
			var p := edge + ax * (i / 4.0 * HALF.x) + n * (0.3 + j / 5.0 * (BACK - 0.6))
			if absf(isl.ground(p.x, p.y, -1e9).x - most) > SLOPE:
				return false
	# Between the sidewalk and its back there may be nothing that stands.
	var mid := edge + n * ((BACK + HALF.y * 2.0) * 0.5 + 0.1)
	var half := Vector2(HALF.x + 1.2, (BACK + HALF.y * 2.0) * 0.5 + 0.3)
	for o in isl.ob_x.size():
		if isl.ob_y1[o] < most - 1.0:
			continue
		var d := Vector2(isl.ob_x[o], isl.ob_z[o]) - mid
		if d.length() > half.length() + isl.ob_hx[o] + isl.ob_hz[o]:
			continue
		var bx := Vector2(isl.ob_c[o], isl.ob_s[o])
		var c := absf(ax.dot(bx))
		var s := absf(ax.cross(bx))
		if absf(d.dot(ax)) < half.x + isl.ob_hx[o] * c + isl.ob_hz[o] * s and absf(ax.cross(d)) < half.y + isl.ob_hx[o] * s + isl.ob_hz[o] * c:
			return false
	# The floor lies just above the ground, so that cars roll in.
	var y := ceilf((most + 0.03) * 32.0) / 32.0
	var h := hash([roundi(edge.x), roundi(edge.y)])
	var look := Rooms.MODS | 1 << 4 | (h & 63) << 10 | (h >> 8 & 255) << 16
	var was := isl.ob_x.size()
	patch.add(Island.OB_SHOP, at, HALF.x, HALF.y, ax, least - 0.6, y + Rooms.TALL + 1.0, look)
	var lot := CarPark.of(isl, was)
	var bay := Rooms.bay_x(HALF.x, look >> 16)
	if lot == null or absf(lot.gates[0].x - bay) > 0.6 or lot.near - lot.far < BACK - 1.2:
		_undo()
		return false
	var o: int = patch.all.ob_x.size() - 1
	for row: Array in [["room_ob", o], ["room_y", y], ["room_low", floorf((least - 0.6) * 16.0) / 16.0], ["room_top", y + Rooms.TALL + 1.0]]:
		var list: Variant = patch.all[row[0]]
		list.append(row[1])
		patch.all[row[0]] = list
	# As with all of them, the box of the whole building lies under the ground.
	var tops: PackedFloat32Array = patch.all.ob_y1
	var lows: PackedFloat32Array = patch.all.ob_y0
	tops[o] = lows[o] - 60.0
	lows[o] = tops[o] - 1.0
	patch.all.ob_y1 = tops
	patch.all.ob_y0 = lows
	_done.append(at)
	for t in isl.tree_x.size():
		var d := Vector2(isl.tree_x[t], isl.tree_z[t]) - mid
		var by_x := absf(d.dot(ax))
		var by_z := ax.cross(d)
		if by_x < half.x + 1.0 and absf(by_z) < half.y + 1.0 or absf(d.dot(ax) - bay) < CarPark.GATE + 0.8 and by_z < 0.0 and by_z > -half.y - 6.0:
			gone[t] = 1
	print("Mod shop in %s at %.0f, %.0f: the ground rises %.2f m, its floor is %.2f m above the lowest of it" % [isl.place_name(at.x, at.y), at.x, at.y, most - least, y - least])
	return true


## Takes the last box away again.
func _undo() -> void:
	for key: String in ["ob_kind", "ob_x", "ob_z", "ob_hx", "ob_hz", "ob_c", "ob_s", "ob_y0", "ob_y1", "ob_look"]:
		var list: Variant = patch.all[key]
		list.resize(list.size() - 1)
		patch.all[key] = list
		var here: Variant = isl.get(key)
		here.resize(here.size() - 1)
		isl.set(key, here)
	var o := isl.ob_x.size()
	for c in isl.cells.size():
		if not isl.cells[c].is_empty() and isl.cells[c][-1] == o:
			isl.cells[c].resize(isl.cells[c].size() - 1)
