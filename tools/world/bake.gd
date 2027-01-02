extends SceneTree
## Makes world/island.bin. Run it with tools/world.sh after changing anything here.


## The ways of the water, which have to keep clear of all that.
static func rivers(land: RefCounted, plan: RefCounted) -> RefCounted:
	var ways := []
	for e: RefCounted in plan.net.edges:
		if not e.gone:
			ways.append([e.cls, e.pts])
	var knots := PackedVector2Array()
	for n: int in plan.net.nodes.size():
		if plan.net.at_node[n].size() > 2:
			knots.append(plan.net.nodes[n])
	return load("res://tools/world/streams.gd").new(land, ways, knots, func(p: Vector2) -> bool: return plan.region[plan.cell(p)] >= 0)


## The land and the roads in the form the game wants them.
static func roads(land: RefCounted, grade: RefCounted) -> Dictionary:
	var d := {}
	var h: PackedFloat32Array = land.h.duplicate()
	for k in h.size():
		h[k] = roundf(h[k] * 32.0) / 32.0
	d.h = h
	var use := PackedByteArray()
	use.resize(640 * 640)
	use.fill(2)
	d.use = use
	var number := {}
	var node := [PackedFloat32Array(), PackedFloat32Array(), PackedFloat32Array()]
	var a := PackedInt32Array()
	var b := PackedInt32Array()
	var cls := PackedByteArray()
	var first := PackedInt32Array()
	var x := PackedFloat32Array()
	var y := PackedFloat32Array()
	var z := PackedFloat32Array()
	var deck := PackedByteArray()
	var bank := PackedFloat32Array()
	for q: int in grade.edges.size():
		var e: RefCounted = grade.edges[q]
		first.append(x.size())
		cls.append(e.cls)
		for n: int in [e.a, e.b]:
			if not number.has(n):
				number[n] = number.size()
				node[0].append(land_round(grade.net.nodes[n].x))
				node[1].append(grade.heights[q][0 if n == e.a else -1])
				node[2].append(land_round(grade.net.nodes[n].y))
		a.append(number[e.a])
		b.append(number[e.b])
		for k in e.pts.size():
			x.append(land_round(e.pts[k].x))
			z.append(land_round(e.pts[k].y))
			y.append(grade.heights[q][k])
			bank.append(grade.banks[q][k])
			deck.append(grade.decks[q][k] if k < e.pts.size() - 1 else 0)
	first.append(x.size())
	d.node_x = node[0]
	d.node_y = node[1]
	d.node_z = node[2]
	d.edge_a = a
	d.edge_b = b
	d.edge_cls = cls
	d.edge_first = first
	d.pt_x = x
	d.pt_y = y
	d.pt_z = z
	d.pt_deck = deck
	d.pt_bank = bank
	return d


## A sixty-fourth of a metre is near enough, and packs well.
static func land_round(v: float) -> float:
	return roundf(v * 64.0) / 64.0


const KEEP: Array[String] = ["h", "use", "node_x", "node_y", "node_z", "node_flags", "edge_a", "edge_b", "edge_cls", "edge_first", "pt_x", "pt_y", "pt_z", "pt_deck", "pt_bank",
	"ob_kind", "ob_x", "ob_z", "ob_hx", "ob_hz", "ob_c", "ob_s", "ob_y0", "ob_y1", "ob_look", "fine_cell", "fine_h", "fine_top", "river_first", "river_x", "river_z", "river_y", "river_half", "pipes", "coast", "room_ob", "room_y", "room_low", "room_top", "tree_x", "tree_z", "tree_kind",
	"clinics", "stations", "spots", "quay_spots", "starts", "cranes", "crane_yaws", "lighthouses", "berths", "berth_long", "stands", "stand_kind", "bays", "paint", "lights", "runways", "sea", "names", "beaches", "sands"]


func _init() -> void:
	create_timer(0.01).timeout.connect(quit)
	var sd := 3
	var t := Time.get_ticks_msec()
	print("Land")
	var land: RefCounted = load("res://tools/world/land.gd").new(sd)
	print("Roads")
	var plan: RefCounted = load("res://tools/world/layout.gd").new(land, sd)
	print("Shores and rivers")
	var shore: RefCounted = load("res://tools/world/shoreline.gd").new(land)
	var streams := rivers(land, plan)
	print("Slopes and bridges")
	var grade: RefCounted = load("res://tools/world/grade.gd").new(plan, streams)
	print("Buildings")
	var isl: RefCounted = load("res://shared/world/island.gd").new(roads(land, grade))
	isl.node_flags = lights(isl)
	load("res://tools/world/build.gd").new(isl, grade, shore, sd).all()
	isl.coast = shore.waves(plan.quays)
	isl.sea = load("res://tools/world/waters.gd").squares(isl)
	print("  %d squares of water" % isl.sea.size())
	var d := {}
	for key in KEEP:
		d[key] = isl.get(key)
	var raw := var_to_bytes(d)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://world"))
	var f := FileAccess.open("res://world/island.bin", FileAccess.WRITE)
	f.store_32(raw.size())
	var packed := raw.compress(FileAccess.COMPRESSION_ZSTD)
	f.store_buffer(packed)
	f.close()
	print("%d solid things, %d trees planted, %.1f MB packed to %.1f MB, in %.0f s" % [isl.ob_x.size(), isl.tree_x.size(), raw.size() / 1e6, packed.size() / 1e6, (Time.get_ticks_msec() - t) / 1000.0])


## Which crossings have traffic lights: those of streets with an avenue, and of busy
## streets downtown. Where a ramp only leads away nobody has to wait for it.
static func lights(isl: RefCounted) -> PackedByteArray:
	var ways := PackedInt32Array()
	var big := PackedInt32Array()
	var small := PackedInt32Array()
	for a: PackedInt32Array in [ways, big, small]:
		pass
	ways.resize(isl.node_x.size())
	big.resize(isl.node_x.size())
	small.resize(isl.node_x.size())
	for e: int in isl.edge_a.size():
		for n: int in [isl.edge_a[e], isl.edge_b[e]]:
			ways[n] += int(isl.edge_cls[e] != 1 or n == isl.edge_b[e])
			big[n] += int(isl.edge_cls[e] == 2)
			small[n] += int(isl.edge_cls[e] in [4, 6])
	var out := PackedByteArray()
	out.resize(isl.node_x.size())
	for n in out.size():
		out[n] = int(ways[n] > 2 and (big[n] > 1 and small[n] == 0 or ways[n] > 3 and small[n] == 0 and hash(n) % 3 > 0))
	return out
