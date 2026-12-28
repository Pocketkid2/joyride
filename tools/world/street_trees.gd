extends SceneTree
## Looks at every tree that stands on a sidewalk of world/island.bin and moves those along
## the street that are in the way: in a driveway, before the door of a building that stands at
## the sidewalk, or right beside a street lamp. What finds no better place nearby is taken
## out. Runs after bake.gd, because only then is it known where all of that is.

const LAMP := 3.0 ## metres that a trunk keeps from a lamp
const TREE := 6.0 ## and from the next tree
const FAR := 7.0 ## how far one is moved at most

var isl: Island
var st: Streets


func _init() -> void:
	isl = Island.get_it()
	st = Streets.get_it()
	var on := {} # road * 2, plus 1 for its right side -> trees
	var whose := {} # tree -> the street it is nearest to
	var stay := PackedByteArray()
	stay.resize(isl.tree_x.size())
	stay.fill(1)
	var graph := RoadGraph.new(isl)
	for e in isl.edge_a.size():
		var cls := isl.edge_cls[e]
		if Island.ROAD_WALK[cls] == 0.0:
			continue
		var seen := {}
		for p in range(isl.edge_first[e], isl.edge_first[e + 1]):
			for z: float in [-1.0, 0.0, 1.0]:
				for x: float in [-1.0, 0.0, 1.0]:
					for back: float in [0.0, 0.5]:
						var q := mini(p + 1, isl.edge_first[e + 1] - 1)
						var c := isl._cell(lerpf(isl.pt_x[p], isl.pt_x[q], back) + x * Island.CELL * 0.6, lerpf(isl.pt_z[p], isl.pt_z[q], back) + z * Island.CELL * 0.6)
						if seen.has(c):
							continue
						seen[c] = true
						for t in isl._planted[c]:
							var at := st.along(e, isl.tree_x[t], isl.tree_z[t])
							if at.is_empty():
								continue
							var out := absf(at[0]) - Island.ROAD_HALF[cls]
							if out > 0.2 and out < Island.ROAD_WALK[cls] - 0.2 and at[1] > 0.5 and at[1] < st.long[e] - 0.5:
								if not whose.has(t) or out < whose[t][2]:
									whose[t] = [at[1], t, out, e * 2 + int(at[0] > 0.0)]
	for t: int in whose:
		var key: int = whose[t][3]
		if not on.has(key):
			on[key] = []
		on[key].append(whose[t])
	var moved := 0
	var gone := 0
	var well := 0
	for key: int in on:
		var e := key / 2
		var side := 1.0 if key % 2 == 1 else -1.0
		var cls := isl.edge_cls[e]
		var no: Array[Vector2] = [] # from where to where along the street none may stand
		for g in st._drives_to(e, side):
			no.append(Vector2(g.x - 0.5, g.y + 0.5))
		for l: Array in st.lamps_of(e):
			var at := st.along(e, l[0].x, l[0].z)
			if not at.is_empty() and signf(at[0]) == side:
				no.append(Vector2(at[1] - LAMP, at[1] + LAMP))
		for d in _doors(e, side):
			no.append(d)
		var trees: Array = on[key]
		trees.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
		var least := 15.0 if graph.ways_at(isl.edge_a[e]) != 2 else 1.0
		var most := st.long[e] - (15.0 if graph.ways_at(isl.edge_b[e]) != 2 else 1.0)
		for k in trees.size():
			var t: int = trees[k][1]
			if _free(trees[k][0], no):
				well += 1
				continue
			var found := false
			for m in range(1, int(FAR * 4.0) + 1):
				for way: float in [1.0, -1.0]:
					var s: float = trees[k][0] + way * m * 0.25
					if found or s < least or s > most or not _free(s, no, 0.15):
						continue
					if k > 0 and s - float(trees[k - 1][0]) < TREE or k + 1 < trees.size() and float(trees[k + 1][0]) - s < TREE:
						continue
					var at := st.on(e, s)
					var d: Vector2 = at[1]
					var to := Vector2(at[0].x, at[0].z) + Vector2(-d.y, d.x) * side * (Island.ROAD_HALF[cls] + float(trees[k][2]))
					to = (to * 8.0).round() / 8.0
					if isl.pt_deck[at[2]] == 1 or isl.in_something(to.x, to.y, 0.9) or isl.ground(to.x, to.y, -1e9).y != Island.PAVING:
						continue
					isl.tree_x[t] = to.x
					isl.tree_z[t] = to.y
					trees[k][0] = s
					found = true
			if found:
				moved += 1
			else:
				stay[t] = 0
				trees[k][0] = -1e9 if k == 0 else trees[k - 1][0]
				gone += 1
	var x := PackedFloat32Array()
	var z := PackedFloat32Array()
	var kind := PackedByteArray()
	for t in stay.size():
		if stay[t] == 1:
			x.append(isl.tree_x[t])
			z.append(isl.tree_z[t])
			kind.append(isl.tree_kind[t])
	var f := FileAccess.open(Island.FILE, FileAccess.READ)
	var size := f.get_32()
	var all: Dictionary = bytes_to_var(f.get_buffer(f.get_length() - 4).decompress(size, FileAccess.COMPRESSION_ZSTD))
	f.close()
	all.tree_x = x
	all.tree_z = z
	all.tree_kind = kind
	var raw := var_to_bytes(all)
	f = FileAccess.open(Island.FILE, FileAccess.WRITE)
	f.store_32(raw.size())
	f.store_buffer(raw.compress(FileAccess.COMPRESSION_ZSTD))
	f.close()
	print("Street trees: %d stand well, %d moved, %d taken out" % [well, moved, gone])
	quit()


func _free(s: float, no: Array[Vector2], more := 0.0) -> bool:
	for n in no:
		if s > n.x - more and s < n.y + more:
			return false
	return true


## Before which parts of a side of the street people come out of a building or a garden.
func _doors(e: int, side: float) -> Array[Vector2]:
	var out: Array[Vector2] = []
	var edge: float = Island.ROAD_HALF[isl.edge_cls[e]] + Island.ROAD_WALK[isl.edge_cls[e]]
	var ways: Array = _ways_in()
	for w: Array in ways:
		var at: Vector2 = w[0]
		if absf(at.x - isl.pt_x[isl.edge_first[e]]) > st.long[e] + 40.0 or absf(at.y - isl.pt_z[isl.edge_first[e]]) > st.long[e] + 40.0:
			continue
		var on := st.along(e, at.x, at.y)
		if on.is_empty() or signf(on[0]) != side or absf(on[0]) > edge + 14.0:
			continue
		out.append(Vector2(on[1] - w[1], on[1] + w[1]))
	return out


var _in: Array = []

## Where the paths of the houses come out at the sidewalk, and the doors of the buildings one
## can go into: the place, and how much on either side is kept free.
func _ways_in() -> Array:
	if _in.is_empty():
		for o in isl.ob_x.size():
			if isl.ob_kind[o] != Island.OB_HOUSE and isl.ob_kind[o] != Island.OB_TRAILER or isl.ob_kind[o] == Island.OB_HOUSE and isl.ob_look[o] & HouseKit.PART != 0:
				continue
			var w := FrontWalk.of(isl, o)
			if w == null or w.parts.is_empty():
				continue
			var last := w.parts[0]
			for p in w.parts:
				if minf(p[2], p[4]) < minf(last[2], last[4]):
					last = p
			_in.append([w.place((last[1] + last[3]) * 0.5, minf(last[2], last[4])), 1.3])
		for r in isl.room_ob.size():
			var o := isl.room_ob[r]
			var p := isl.in_room(r, Vector3(0.0, 0.0, -isl.ob_hz[o] - 1.0))
			_in.append([Vector2(p.x, p.z), 1.7])
	return _in
