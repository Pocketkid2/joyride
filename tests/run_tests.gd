extends SceneTree
## Checks the rules of the game and of its network, without a window:
##   godot --headless --path . -s tests/run_tests.gd
##   godot --headless --path . -s tests/run_tests.gd -- --only=police
##   godot --headless --path . -s tests/run_tests.gd -- --part=1/4     a quarter of them

const DT := NetConfig.TICK_DT

var _failed := 0
var _checks := 0
var _plan: Island
var _graph: RoadGraph
var _port := 20000 + OS.get_process_id() % 110 * 250 ## so that several at once do not get in each other's way


func _initialize() -> void:
	Engine.physics_ticks_per_second = NetConfig.TICK_RATE
	_plan = Island.get_it()
	_graph = RoadGraph.new(_plan)
	Ledger.path = "user://test_ledger.json"
	Records.path = "user://test_records.json"
	DirAccess.remove_absolute(Ledger.path) # from a run that was cut short
	DirAccess.remove_absolute(Records.path)
	_all.call_deferred()


func _all() -> void:
	var only := CmdArgs.get_string("only")
	var part := CmdArgs.get_string("part", "1/1").split_floats("/") # so that several can share the work
	var n := 0
	for m in get_method_list():
		var called: String = m.name
		if called.begins_with("test_") and (only == "" or called.contains(only)):
			n += 1
			if n % int(part[1]) != int(part[0]) - 1:
				continue
			var before := _failed
			var t := Time.get_ticks_msec()
			await call(called)
			print("%s  %s  (%d ms)" % ["ok    " if _failed == before else "FAILED", called.substr(5).replace("_", " "), Time.get_ticks_msec() - t])
	DirAccess.remove_absolute(Ledger.path)
	DirAccess.remove_absolute(Records.path)
	print("%d checks, %d failed" % [_checks, _failed])
	quit(1 if _failed > 0 else 0)


func check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		print("        not so: ", what)


# ------------------------------------------------------------ the island

func test_the_island_is_as_big_as_wanted() -> void:
	check(Island.HALF * 2.0 >= 10000.0, "10 km from one side to the other")
	var land := 0
	var high := 0.0
	for u in _plan.use:
		land += int(u != Island.SEA)
	for y in _plan.h:
		high = maxf(high, y)
	var share := land / float(_plan.use.size())
	check(share > 0.45 and share < 0.8, "%.0f %% of it is land" % (share * 100.0))
	check(high > 350.0, "with mountains: %.0f m" % high)
	for k in 400: # sea all round
		var p := Vector2.from_angle(k * TAU / 400.0) * Island.HALF * 2.0
		p = p.clamp(-Vector2.ONE * (Island.HALF - 9.0), Vector2.ONE * (Island.HALF - 9.0))
		if _plan.use_at(p.x, p.y) != Island.SEA:
			check(false, "land at the rim: %s" % p.round())
	check(_plan.spots.size() >= 100 and _plan.tills.size() == Stores.KINDS.size() and _plan.tills[Rooms.GUNS].size() >= 6 and _plan.tills[Rooms.GUNS].size() <= 12 and _plan.clinics.size() >= 5 and _plan.stations.size() >= 5 and _plan.starts.size() >= 1 and _plan.lighthouses.size() == 4 and _plan.cranes.size() > 0 and _plan.quay_spots.size() > 0, "all that the rules need")
	var out := StreamPeerBuffer.new()
	Protocol.put_pos(out, Vector3(-5050.3, 412.4, 5049.8))
	out.seek(0)
	check(Protocol.get_pos(out).distance_to(Vector3(-5050.3, 412.4, 5049.8)) < 0.05, "its furthest corner fits into a snapshot")
	for y: float in [-199.0, -1.4, 0.0, 823.99, 824.0, 2000.3, 2871.99, 2872.0, 6967.9, 6968.1, 9144.0, 15100.0]:
		out = StreamPeerBuffer.new()
		Protocol.put_pos(out, Vector3(8000.0, y, -8100.0))
		out.seek(0)
		var back := Protocol.get_pos(out)
		check(out.get_size() == 8 and absf(back.y - y) <= (0.009 if y < 820.0 else 0.07) and Vector2(back.x - 8000.0, back.z + 8100.0).length() < 0.002, "and so does a plane at %.0f m, off by %.3f" % [y, back.y - y])


## Long ridges with canyons between them, as behind Malibu, and no needles of rock.
func test_mountains_are_ridges() -> void:
	var needles := 0
	var steep := 0
	var high := 0
	for j in range(4, Island.N - 4, 4):
		for i in range(4, Island.N - 4, 4):
			var y := _plan.h[j * Island.N + i]
			if y < 90.0:
				continue
			high += 1
			var around := maxf(maxf(_plan.h[j * Island.N + i - 4], _plan.h[j * Island.N + i + 4]), maxf(_plan.h[(j - 4) * Island.N + i], _plan.h[(j + 4) * Island.N + i]))
			needles += int(y - around > Island.STEP * 4.0 * 0.6)
			steep += int(absf(_plan.h[j * Island.N + i + 1] - _plan.h[j * Island.N + i - 1]) > Island.STEP * 2.0 * 1.3)
	check(high > 1500 and needles == 0 and steep < high / 50, "%d high places, %d needles, %d cliffs" % [high, needles, steep])


## Trees and here and there a playground on the open green between the houses.
func test_greens_have_trees_and_playgrounds() -> void:
	var squares := 0
	var bare := 0
	for c in range(0, Island.CELLS * Island.CELLS, 3):
		var x := (c % Island.CELLS + 0.5) * Island.CELL - Island.HALF
		var z := (c / Island.CELLS + 0.5) * Island.CELL - Island.HALF
		var green := true
		for p: Vector2 in [Vector2(-12, -12), Vector2(12, -12), Vector2(12, 12), Vector2(-12, 12), Vector2.ZERO]:
			green = green and _plan.use_at(x + p.x, z + p.y) == Island.COMMON
		if green:
			squares += 1
			var trees := 0
			for d: int in [0, 1, -1, Island.CELLS, -Island.CELLS]:
				trees += _plan.trees_in(c + d).size() / 5
			bare += int(trees < 3)
	check(squares > 200 and bare < squares / 20, "%d of %d greens have hardly a tree" % [bare, squares])
	var pads := PackedVector2Array()
	for o in _plan.ob_kind.size():
		if _plan.ob_kind[o] != Island.OB_PLAY or _plan.ob_look[o] & 15 != 0:
			continue
		var p := Vector2(_plan.ob_x[o], _plan.ob_z[o])
		pads.append(p)
		for q: Vector2 in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1), Vector2.ZERO]:
			var x := q.x * _plan.ob_hx[o]
			var z := q.y * _plan.ob_hz[o]
			var at := p + Vector2(x * _plan.ob_c[o] - z * _plan.ob_s[o], x * _plan.ob_s[o] + z * _plan.ob_c[o])
			var up := _plan.ob_y1[o] - _plan.land_y(at.x, at.y)
			if _plan.road_room(at.x, at.y) < 2.0 or up < 0.0 or up > 1.3:
				check(false, "the playground at %s: %.1f m from a road, %.2f m above the ground" % [p, _plan.road_room(at.x, at.y), up])
	var close := 0
	for a in pads.size():
		for b in a:
			close += int(pads[a].distance_to(pads[b]) < 300.0)
	check(pads.size() >= 40 and pads.size() < 200 and close == 0, "%d playgrounds, %d close together" % [pads.size(), close])


## Hedges stand round gardens, in some neighborhoods and not in others, and leave doors
## and roads alone.
func test_hedges() -> void:
	var with := {}
	var houses := {}
	var on_road := 0
	var lone := 0
	var hard := 0
	for o in _plan.ob_kind.size():
		var x := _plan.ob_x[o]
		var z := _plan.ob_z[o]
		var place := Vector2i(floori(x / 260.0), floori(z / 260.0))
		if _plan.ob_kind[o] == Island.OB_HOUSE:
			houses[place] = houses.get(place, 0) + 1
		elif _plan.ob_kind[o] == Island.OB_HEDGE:
			with[place] = with.get(place, 0) + 1
			for s: float in [-1.0, 0.0, 1.0]:
				on_road += int(_plan.road_room(x + s * _plan.ob_hx[o] * _plan.ob_c[o], z + s * _plan.ob_hx[o] * _plan.ob_s[o]) < 0.0)
			if o % 7 == 0:
				var near := false
				for d in 25:
					for q in _plan.cells[Island._cell(x + (d % 5 - 2) * 20.0, z + (d / 5 - 2) * 20.0)]:
						near = near or _plan.ob_kind[q] == Island.OB_HOUSE or _plan.ob_kind[q] == Island.OB_GARAGE
				lone += int(not near)
				if _plan.ob_look[o] & 15 == 1: # one can step over it
					var y := _plan.land_y(x, z)
					hard += int(_plan.push_out(x, z, 0.1, y + 0.1, y + 1.8).distance_to(Vector2(x, z)) > 0.01)
	var plain := 0
	var many := 0
	for place: Vector2i in houses:
		if houses[place] > 15:
			many += 1
			plain += int(not with.has(place))
	check(with.size() > 60 and plain > many / 3, "%d places have hedges; %d of %d with many houses have none" % [with.size(), plain, many])
	check(on_road == 0 and lone == 0 and hard == 0, "%d on a road, %d far from any house, %d low ones that stop one" % [on_road, lone, hard])


## Bushes grow all over, but not the same ones everywhere, and nowhere in the way.
func test_bushes_grow_by_biome() -> void:
	WorldView.prepare()
	var squares := PackedInt32Array()
	var plants := PackedInt32Array()
	squares.resize(LandColours.USE.size())
	plants.resize(LandColours.USE.size())
	var wrong := 0
	for c in range(5, Island.CELLS * Island.CELLS, 11):
		var x := (c % Island.CELLS + 0.5) * Island.CELL - Island.HALF
		var z := (c / Island.CELLS + 0.5) * Island.CELL - Island.HALF
		var heaps: Array = [BrushKit.heap(), BrushKit.heap(), BrushKit.heap()]
		BrushKit.wild(_plan, c, heaps)
		var u := _plan.use_at(x, z)
		squares[u] += 1
		for heap: Array[PackedFloat32Array] in heaps:
			for some in heap:
				plants[u] += some.size() / 16
				for k in range(0, some.size(), 16):
					var px := some[k + 3]
					var pz := some[k + 11]
					var wide := Vector2(some[k], some[k + 2]).length()
					wrong += int(_plan.in_something(px, pz, 0.4) and absf(_plan.bank_top(px, pz, _plan.look(px, pz, -1e9).x) - some[k + 7]) > 0.6 or _plan.road_room(px, pz) < wide * 0.8 - 0.35 or some[k + 7] < Island.WATER_Y)
	check(wrong == 0, "%d stand on a road, in a house or in the sea" % wrong)
	var each := func(u: int) -> float: return plants[u] / maxf(squares[u], 1.0)
	check(each.call(Island.SCRUB) > 20.0 and each.call(Island.SAGE) > 15.0, "brush on the mountains: %.0f and %.0f in 32 m" % [each.call(Island.SCRUB), each.call(Island.SAGE)])
	for u: int in [Island.DRY, Island.FOREST, Island.PINES, Island.BEACH, Island.PARK, Island.COMMON]:
		check(each.call(u) > 1.5 and each.call(u) < 30.0, "some of them on %d: %.1f" % [u, each.call(u)])
	check(each.call(Island.CITY) < 1.5 and each.call(Island.FIELD_A) < 5.0, "hardly any in the city and on the fields: %.1f, %.1f" % [each.call(Island.CITY), each.call(Island.FIELD_A)])


func test_the_highway_goes_all_the_way_round() -> void:
	# Along it from one place, and back to it from the other side.
	var next := {}
	for e in _plan.edge_a.size():
		if _plan.edge_cls[e] == Island.HIGHWAY:
			next[_plan.edge_a[e]] = e
	var longest := 0.0
	for start: int in next:
		var n := start
		var long := 0.0
		var turned := 0.0
		var last := Vector2(_plan.node_x[n], _plan.node_z[n])
		for k in next.size():
			if not next.has(n):
				break
			var e: int = next[n]
			for p in range(_plan.edge_first[e], _plan.edge_first[e + 1]):
				var q := Vector2(_plan.pt_x[p], _plan.pt_z[p])
				turned += last.angle_to(q)
				last = q
			long += _graph._long[e]
			n = _plan.edge_b[e]
			if n == start:
				break
		if n == start and absf(turned) > TAU * 0.95:
			longest = maxf(longest, long)
	check(longest > 20000.0, "a ring of %.0f km" % (longest / 1000.0))


func test_every_road_leads_everywhere() -> void:
	var from := _graph.closest_lane(_plan.clinics[0]).to_node
	var lost := 0
	var many := 0
	for n in range(0, _plan.node_x.size(), 3):
		var cars := false
		for e in _graph.edges_at(n):
			cars = cars or _plan.edge_cls[e] != Island.PIER
		if cars:
			many += 1
			lost += int(_graph.route(from, n).is_empty() or _graph.route(n, from).is_empty())
	check(lost == 0, "%d of %d crossings cannot be reached, or not left" % [lost, many])


func _bank(e: int, s: float) -> float:
	for k in range(_plan.edge_first[e], _plan.edge_first[e + 1] - 1):
		var l := Vector2(_plan.pt_x[k + 1] - _plan.pt_x[k], _plan.pt_z[k + 1] - _plan.pt_z[k]).length()
		if s <= l:
			return lerpf(_plan.pt_bank[k], _plan.pt_bank[k + 1], s / l)
		s -= l
	return 0.0


## Up and down as they like, but to a side only where a bend is banked.
func test_roads_do_not_lean() -> void:
	var over := 0
	var all := 0
	for e in _plan.edge_a.size():
		var cls := _plan.edge_cls[e]
		if cls == Island.PIER:
			continue
		var half: float = Island.ROAD_HALF[cls] - 0.6
		var s := 2.0 + e % 9
		while s < _graph._long[e]:
			var m := _graph.middle(e, s)
			var right := Vector2(-m[1].y, m[1].x) * half
			var a: Vector2 = m[0] + right
			var b: Vector2 = m[0] - right
			var lean := (_plan.look(a.x, a.y, m[2] + 1.0).x - _plan.look(b.x, b.y, m[2] + 1.0).x) / half * 0.5 + _bank(e, s)
			all += 1
			over += int(absf(lean) > 0.02)
			s += 12.0
	check(over < all * 0.002, "%d of %d places lean more than 2 %%" % [over, all])


## On a bridge every road that comes to a crossing has its own pavement. None of them
## goes on across the roadway of another.
func test_crossings_on_bridges_are_clear() -> void:
	var streets := Streets.get_it()
	var kerbs := 0
	var looked := 0
	for n: int in streets.decked:
		for q: Array in streets.decked[n]:
			for along: float in [3.0, 6.0, 9.0, 12.0]:
				if along > q[3]:
					break
				for share: float in [-0.85, -0.4, 0.0, 0.4, 0.85]:
					var at: Vector2 = q[1] + q[2] * along + Vector2(-q[2].y, q[2].x) * q[4] * share
					looked += 1
					kerbs += int(_plan.look(at.x, at.y, lerpf(q[5], q[6], along / q[3]) + 0.8).z > 0.01)
	check(looked > 1000 and kerbs == 0, "%d of %d places on the roadway have a kerb" % [kerbs, looked])


func test_crossings_are_flat() -> void:
	var over := 0
	var all := 0
	for n in _plan.node_x.size():
		var edges := _graph.edges_at(n)
		if edges.size() < 3:
			continue
		var fast := false
		for e in edges: # where a ramp leaves the highway the highway goes on as it was
			fast = fast or _plan.edge_cls[e] == Island.HIGHWAY
		if fast:
			continue
		all += 1
		var p := _graph.node_pos(n)
		var worst := 0.0
		for k in 32:
			var r := 3.0 if k < 16 else 6.0
			var l := _plan.look(p.x + cos(k * TAU / 16.0) * r, p.z + sin(k * TAU / 16.0) * r, p.y + 1.0)
			if l.y == Island.ROAD:
				worst = maxf(worst, absf(l.x - p.y) / r)
		over += int(worst > 0.025)
	check(all > 1500 and over <= 4, "%d of %d crossings are steeper than they should be" % [over, all])


func test_traffic_lights_stand_beside_the_road() -> void:
	var many := 0
	var wrong := 0
	for n in _plan.node_x.size():
		if not _graph.has_light(n):
			continue
		for e in _graph.edges_at(n):
			if RoadGraph.ONE_WAY[_plan.edge_cls[e]] and _plan.edge_b[e] != n or _plan.edge_cls[e] == Island.TRACK:
				continue
			var xf := Signals.stand(_graph, n, e)
			many += 1
			wrong += int(_plan.ground(xf.origin.x, xf.origin.z, xf.origin.y).y == Island.ROAD)
	check(many > 100 and wrong == 0, "%d of %d stand in somebody's way" % [wrong, many])


## Nothing tall beside a road comes up through a freeway that passes over it, or stands on the
## ramp beside it: every lamp and every traffic light of the island, bit by bit.
func test_nothing_sticks_up_through_a_road() -> void:
	var st := Streets.get_it()
	var lamps := 0
	var hits := 0
	for e in _plan.edge_a.size():
		if _plan.edge_cls[e] == Island.PIER: # there they stand on the planks
			continue
		for l: Array in st.lamps_of(e):
			lamps += 1
			var top: Vector3 = l[0] + Vector3(0, 7.6, 0)
			hits += int(_through_a_road(l[0], top) or _through_a_road(top, top + Vector3(l[1].x, 0, l[1].y) * 2.2))
	check(lamps > 7000 and hits == 0, "%d of %d lamps stick into a road" % [hits, lamps])
	var lights := 0
	hits = 0
	for n in _plan.node_x.size():
		if not _graph.has_light(n):
			continue
		for e in _graph.edges_at(n):
			if RoadGraph.ONE_WAY[_plan.edge_cls[e]] and _plan.edge_b[e] != n or _plan.edge_cls[e] == Island.TRACK:
				continue
			lights += 1
			var xf := Signals.stand(_graph, n, e)
			hits += int(_through_a_road(xf.origin, xf * Vector3(0, 6, 0)) or _through_a_road(xf * Vector3(0, 5.75, 0), xf * Vector3(-Signals.ARM, 5.9, 0)))
	check(lights > 2000 and hits == 0, "%d of %d traffic lights do" % [hits, lights])


## Whether something thin between two places passes through the asphalt of a road or through
## the room of the cars on it.
func _through_a_road(from: Vector3, to: Vector3) -> bool:
	for k in 17:
		var p := from.lerp(to, k / 16.0)
		var c := TileBuilder._square_at(p.x, p.z)
		for n in range(_plan._first[c], _plan._first[c + 1]):
			var s := _plan._segs[n]
			var d := Vector2(p.x - _plan._sx[s], p.z - _plan._sz[s])
			var way := Vector2(_plan._sdx[s], _plan._sdz[s])
			var t := d.dot(way) * _plan._sinv[s]
			if t < 0.0 or t > 1.0:
				continue
			var over := p.y - _plan._sy[s] - _plan._sdy[s] * t
			if over > -0.6 and over < 4.3 and (d - way * t).length() < Island.ROAD_HALF[_plan.edge_cls[_plan.seg_edge[s]]] - 0.05 and (over > 0.3 or k > 0):
				return true
	return false


## Strip malls, big stores and motels have a parking lot, and cars stand in its bays: never
## on grass, never in the way in.
func test_shops_have_parking_lots() -> void:
	var shops := 0
	for o in _plan.ob_x.size():
		var look := _plan.ob_look[o]
		shops += int(_plan.ob_kind[o] == Island.OB_SHOP and CarPark.ROWS.has(look & 15) and not Rooms.in_town(look) and look & CarPark.PART == 0)
	check(shops > 200 and _plan.lots.size() > shops * 0.95, "%d of %d have one" % [_plan.lots.size(), shops])
	var bays := 0
	var bad := 0
	var no_way := 0
	for lot in _plan.lots:
		for b in lot.bays:
			var p := lot.place(b.x, b.y)
			bays += 1
			bad += int(_plan.ground(p.x, p.y).y != Island.LOT or _plan.in_something(p.x, p.y, 0.9) or b.y < lot.far + 4.0 and lot.in_gate(b, 1.0))
		for g in lot.gates:
			var street := lot.place(g.x, g.z - 1.0)
			no_way += int(_plan.ground(street.x, street.y).y != Island.ROAD)
			for z: float in [g.z, g.y, lot.far, lot.far + 2.0]:
				var p := lot.place(g.x, z)
				no_way += int(_plan.in_something(p.x, p.y, 0.9))
	check(bays > 4000 and bad == 0, "%d of %d bays are no place for a car" % [bad, bays])
	check(no_way == 0, "%d ways in lead nowhere" % no_way)
	# What is parked in front of those shops stands on one, and no tree does.
	var cars := 0
	var off := 0
	for lot in _plan.lots:
		var c := Vector2i(floori(_plan.ob_x[lot.ob] / RoadGraph.SQUARE), floori(_plan.ob_z[lot.ob] / RoadGraph.SQUARE))
		for spot: Array in _graph.parking_in(c):
			var p := lot.local(spot[0].x, spot[0].z)
			if absf(p.x) < _plan.ob_hx[lot.ob] and p.y < lot.near and p.y > lot.far:
				cars += 1
				off += int(_plan.ground(spot[0].x, spot[0].z).y != Island.LOT)
		for t in _plan.trees_in(Island._cell(_plan.ob_x[lot.ob], _plan.ob_z[lot.ob])).size() / 5:
			var all := _plan.trees_in(Island._cell(_plan.ob_x[lot.ob], _plan.ob_z[lot.ob]))
			off += int(lot.in_reach(all[t * 5], all[t * 5 + 1], 0.0))
	check(cars > 400 and off == 0, "%d of %d cars or trees are wrong there" % [off, cars])
	# And it is drawn as large as it is.
	WorldView.prepare()
	var lot := _plan.lots[7]
	var want := (lot.x1 - lot.x0) * (lot.near - lot.far)
	for g in lot.gates:
		want += CarPark.GATE * 2.0 * (lot.far - g.y)
	for level in 2:
		var size := TileBuilder.SIZE[level]
		var got := 0.0
		var keys := {}
		for p: Vector2 in [Vector2(lot.x0, lot.near), Vector2(lot.x1, lot.near), Vector2(lot.x0, lot.far - 1.0), Vector2(lot.x1, lot.far - 1.0), Vector2((lot.x0 + lot.x1) * 0.5, lot.far)]:
			var at := lot.place(p.x, p.y)
			keys[Vector3i(int((at.x + Island.HALF) / size), int((at.y + Island.HALF) / size), level)] = true
		for key: Vector3i in keys:
			var ground: Array = TileBuilder.build(key).ground
			var v: PackedVector3Array = ground[Mesh.ARRAY_VERTEX]
			var tag: PackedVector2Array = ground[Mesh.ARRAY_TEX_UV2]
			var idx: PackedInt32Array = ground[Mesh.ARRAY_INDEX]
			for t in range(0, idx.size(), 3):
				var mid := (v[idx[t]] + v[idx[t + 1]] + v[idx[t + 2]]) / 3.0
				if tag[idx[t]].x > 29.0 and _plan.lot_at(mid.x, mid.z, 0.1) == lot:
					var a := v[idx[t + 1]] - v[idx[t]]
					var b := v[idx[t + 2]] - v[idx[t]]
					got += absf(a.x * b.z - a.z * b.x) * 0.5
		check(absf(got / want - 1.0) < 0.03, "%.0f m2 of it are drawn, it has %.0f" % [got, want])


## What the worker threads make: whole, the same every time, and facing the right way.
func test_squares_are_sound() -> void:
	WorldView.prepare()
	var places := [Vector2(60, 2900), Vector2(-3500, 1980), Vector2(100, 1050), Vector2(-2550, 3480), Vector2(-620, -1720), Vector2(0, 0), Vector2(3748, 2325)]
	for level in 3:
		var corners := 0
		var upside_down := 0
		var bad := 0
		for p: Vector2 in places:
			var s := TileBuilder.SIZE[level]
			var key := Vector3i(int((p.x + Island.HALF) / s), int((p.y + Island.HALF) / s), level)
			var b := TileBuilder.build(key)
			for a: Array in [b.ground, b.far_ground, b.walls, b.cars]:
				if a.is_empty():
					continue
				var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
				var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
				var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
				corners += v.size()
				if n.size() != v.size() or idx.size() % 3 != 0:
					bad += 1
					continue
				for k in v.size():
					bad += int(not v[k].is_finite() or not n[k].is_finite() or absf(v[k].y) > 1200.0)
				for k in range(0, idx.size(), 3):
					if maxi(idx[k], maxi(idx[k + 1], idx[k + 2])) >= v.size():
						bad += 1
						continue
					var face := (v[idx[k + 2]] - v[idx[k]]).cross(v[idx[k + 1]] - v[idx[k]])
					if a == b.ground and face.length() > 0.01 and face.normalized().y < -0.5 and n[idx[k]].y > 0.5:
						upside_down += 1
			var again := TileBuilder.build(key)
			check(hash(again.ground) == hash(b.ground) and hash(again.walls) == hash(b.walls) and hash(again.trees) == hash(b.trees) and hash(again.brush) == hash(b.brush), "level %d at %s comes out the same twice" % [level, p])
		check(corners > 5000 and bad == 0 and upside_down == 0, "level %d: %d corners, %d broken, %d upside down" % [level, corners, bad, upside_down])


## No gaps one can see through to the sea: wherever the ground ends, more of it goes on
## at the same height. Only the ends of bridges, which are inside the land, do not count.
## Buildings hide what is behind them, and that is then not drawn. One must not be able
## to look through any that does so.
func test_what_hides_others_is_solid() -> void:
	WorldView.prepare()
	var size: float = TileBuilder.SIZE[TileBuilder.NEAR]
	var seen := {}
	var boxes := 0
	for r in range(0, _plan.room_ob.size(), 4):
		var o := _plan.room_ob[r]
		var at := Vector3(_plan.ob_x[o], _plan.room_y[r] + 1.5, _plan.ob_z[o])
		var key := Vector3i(int((at.x + Island.HALF) / size), int((at.z + Island.HALF) / size), TileBuilder.NEAR)
		if seen.has(key):
			continue
		seen[key] = true
		var b := TileBuilder.build(key)
		for k in range(0, b.solid.size(), 8):
			boxes += 1
			# Corners 0, 1 and 3 are the lower ones beside each other, 4 is above 0.
			var from := at - b.solid[k]
			var wide := b.solid[k + 1] - b.solid[k]
			var long := b.solid[k + 3] - b.solid[k]
			var inside := from.dot(wide) > 0.0 and from.dot(wide) < wide.length_squared() and from.dot(long) > 0.0 and from.dot(long) < long.length_squared()
			if inside and at.y > b.solid[k].y and at.y < b.solid[k + 4].y:
				check(false, "store %d with its windows hides what is behind it" % r)
	check(seen.size() > 15 and boxes > 100, "%d buildings around %d stores" % [boxes, seen.size()])


## Houses are cut into gentle slopes. Only where it is steep do they stand on a high
## foundation, and never on the side of their door.
func test_houses_sit_in_their_ground() -> void:
	var homes := 0
	var high := 0
	var worst := 0.0
	var buried := 0
	var leaning := 0
	var level := 0
	var hanging := 0
	for o in _plan.ob_kind.size():
		if _plan.ob_kind[o] != Island.OB_HOUSE or _plan.ob_look[o] & HouseKit.PART != 0 or _plan.ob_look[o] & 15 == HouseKit.STILTS:
			continue
		homes += 1
		var style := _plan.ob_look[o] & 15
		var hx := _plan.ob_hx[o]
		var hz := _plan.ob_hz[o]
		var y := HouseKit.floor_at(_plan, o).x
		var w := FrontWalk.before(_plan, o)
		var door := HouseKit.front_of(style, hx, _plan.ob_look[o] >> 16 & 255)
		var yard := w.place(door.x, -hz - door.y - 0.3)
		var up := y - _plan.ground(yard.x, yard.y, -1e9).x
		high += int(up > 1.3)
		worst = maxf(worst, up)
		buried += int(up < 0.0)
		var low := 1e9
		var top := -1e9
		for x: float in [-1.0, 0.0, 1.0]:
			for z: float in [-1.0, 0.0, 1.0]:
				var q := w.place(x * hx, z * hz)
				var g := _plan.ground(q.x, q.y, -1e9).x
				low = minf(low, g)
				top = maxf(top, g)
		level += int(top - low < 0.5)
		hanging += int(y - low > 2.5)
		leaning += int(y - low > 7.5)
	check(homes > 12000 and high < homes / 300 and worst < 2.4 and buried == 0, "of %d front doors %d are high above the ground, %.1f m at most, and %d under it" % [homes, high, worst, buried])
	check(level > homes * 8 / 10 and hanging > 100 and hanging < homes / 12 and leaning == 0, "%d houses stand on level ground, %d on a high foundation, %d on one too high" % [level, hanging, leaning])


## From every front door a way leads to the street that one can walk, with nothing on it.
func test_every_home_has_a_way_to_the_street() -> void:
	var homes := 0
	var none := 0
	var steep := 0
	var short := 0
	var blocked := 0
	var overgrown := 0
	var walked := 0
	var stuck := 0
	for o in _plan.ob_kind.size():
		if _plan.ob_kind[o] != Island.OB_TRAILER and (_plan.ob_kind[o] != Island.OB_HOUSE or _plan.ob_look[o] & HouseKit.PART != 0):
			continue
		homes += 1
		var w := FrontWalk.of(_plan, o)
		if w == null:
			none += 1
			continue
		if w.parts.is_empty(): # the porch reaches as far as the street
			continue
		var y := INF
		var places: Array[Vector3] = []
		for p in w.parts:
			var laid := int(p[0]) == FrontWalk.SLAB
			var from := (p[5] + p[6]) * 0.5 if laid else p[5]
			steep += int(y != INF and absf(from - y) > 0.3)
			y = (p[7] + p[8]) * 0.5 if laid else p[5]
			var at := w.place((p[1] + p[3]) * 0.5, (p[2] + p[4]) * 0.5)
			places.append(Vector3(at.x, (from + y) * 0.5, at.y))
		var last := w.parts[w.parts.size() - 1]
		var end := w.place((last[1] + last[3]) * 0.5, last[2] - 0.05)
		var kerb := _plan.look(end.x, end.y, y + 1.0)
		short += int(_plan.road_room(end.x, end.y) > 0.1 or absf(kerb.x + kerb.z - y) > 0.35)
		if homes % 7 != 0:
			continue
		for p in places:
			var free := _plan.push_out(p.x, p.z, 0.3, p.y + 0.6, p.y + 1.7)
			blocked += int(free.distance_to(Vector2(p.x, p.z)) > 0.05)
		var trees := _plan.trees_in(Island._cell(places[-1].x, places[-1].z))
		for t in range(0, trees.size(), 5):
			for p in places:
				overgrown += int(Vector2(trees[t] - p.x, trees[t + 1] - p.z).length() < 0.6)
		if homes % 210 != 0:
			continue
		# Somebody comes home.
		walked += 1
		var st := ActorState.new()
		st.alive = true
		st.pos = Vector3(end.x, kerb.x + kerb.z, end.y)
		st.grounded = true
		var cmd := InputCmd.new()
		cmd.move_y = 90
		var k := places.size() - 1
		for tick in 1500:
			if k < 0:
				break
			var d := places[k] - st.pos
			if Vector2(d.x, d.z).length() < 0.25:
				k -= 1
				continue
			cmd.yaw = atan2(-d.x, -d.z)
			FootMotor.step(st, cmd, _plan, DT)
		for n in 20: # until it has come down from the last step
			FootMotor.step(st, InputCmd.new(), _plan, DT)
		if k >= 0 or absf(st.pos.y - places[0].y) > 0.4:
			stuck += 1
			print("        house %d: %d of %d parts to go, at %s for %s" % [o, k + 1, places.size(), st.pos, places[maxi(k, 0)]])
	check(homes > 12000 and none == 0, "%d of %d homes have no way to the street" % [none, homes])
	check(steep == 0, "%d steps are too high" % steep)
	check(short == 0, "%d ways end before the street, or above it" % short)
	check(blocked == 0, "something stands on them in %d places" % blocked)
	check(overgrown == 0, "%d trees grow on them" % overgrown)
	check(walked > 50 and stuck == 0, "%d of %d could not walk home" % [stuck, walked])


## Railings and the walls of the highway run along with the road, and meet at their ends.
func test_railings_follow_the_road() -> void:
	var worst := 0.0
	var off := 0
	var many := 0
	for o in _plan.ob_kind.size():
		var kind := _plan.ob_kind[o]
		if kind != Island.OB_RAIL and kind != Island.OB_WALL or _plan.ob_y1[o] < _plan.land_y(_plan.ob_x[o], _plan.ob_z[o]) - 20.0:
			continue
		many += 1
		var line := _plan.line_of(o)
		var ax := Vector2(_plan.ob_c[o], _plan.ob_s[o])
		var out := Vector2(-ax.y, ax.x)
		var hx := _plan.ob_hx[o]
		for s: float in [-1.0, 1.0]:
			var x := s * maxf(hx - 0.3, 0.0)
			var top := line.x + line.y * x / (hx * 2.0)
			var p := Vector2(_plan.ob_x[o], _plan.ob_z[o]) + ax * x
			var best := 1e9
			if kind == Island.OB_RAIL:
				for side: float in [-0.9, -0.5, 0.5, 0.9]:
					var g := _plan.look(p.x + out.x * side, p.y + out.y * side, top)
					if g.y == Island.ROAD or g.y == Island.PAVING:
						best = minf(best, absf(top - 0.95 - g.x))
			else: # between two halves of a highway, each of which leans by itself
				var a := _plan.look(p.x + out.x * 4.0, p.y + out.y * 4.0, top + 0.3)
				var b := _plan.look(p.x - out.x * 4.0, p.y - out.y * 4.0, top + 0.3)
				if a.y == Island.ROAD and b.y == Island.ROAD:
					best = absf(top - 0.85 - (a.x + b.x) * 0.5)
			if best < 1e8:
				worst = maxf(worst, best)
				off += int(best > 0.16)
	check(many > 5000 and off == 0, "%d ends of %d railings are not as high above the road as they should, up to %.2f m off" % [off, many, worst])


## Every ramp leaves the freeway and joins it by a lane of its own that nothing stands in,
## with a cushion where the two part, and none is steep.
func test_ramps() -> void:
	var gores := Gore.all(_plan)
	var ramps := 0
	var steepest := 0.0
	var loops := 0
	for e in _plan.edge_a.size():
		if _plan.edge_cls[e] != Island.RAMP:
			continue
		ramps += 1
		var turned := 0.0
		var was := Vector2.ZERO
		for p in range(_plan.edge_first[e], _plan.edge_first[e + 1] - 1):
			var d := Vector2(_plan.pt_x[p + 1] - _plan.pt_x[p], _plan.pt_z[p + 1] - _plan.pt_z[p])
			steepest = maxf(steepest, absf(_plan.pt_y[p + 1] - _plan.pt_y[p]) / d.length())
			if was != Vector2.ZERO:
				turned += was.angle_to(d)
			was = d
		loops += int(absf(turned) > 2.8)
	check(ramps >= 50 and gores.size() == ramps, "%d ramps, each with its end at the freeway: %d" % [ramps, gores.size()])
	check(loops >= 8, "%d of them go round like a leaf of clover" % loops)
	check(steepest < 0.09, "none climbs more than %.1f %%" % (steepest * 100.0))
	var cushions := 0
	var signs := 0
	for o in _plan.ob_kind.size():
		cushions += int(_plan.ob_kind[o] == Island.OB_CUSHION)
		signs += int(_plan.ob_kind[o] == Island.OB_SIGN and _plan.ob_look[o] & 15 == 15)
	var exits := 0
	var blocked := 0
	var steps := 0
	for g in gores:
		exits += int(g.leaves)
		check(g.gore > Gore.TAPER and g.nose > g.gore + 8.0 and g.nose < 200.0, "ramp %d has a triangle: %.0f to %.0f m" % [g.ramp, g.gore, g.nose])
		for u in range(2, int(g.nose) + 25, 2): # a car's width in the middle of each lane
			for which: Array in [[g.ramp, 0.0], [g.beside, 1.9], [g.beside, -1.9]]:
				var at := Gore._on(_plan, which[0], u, g.leaves)
				var p: Vector2 = at[0] + Vector2(-at[1].y, at[1].x) * which[1]
				var y: float = at[2]
				blocked += int(_plan.push_out(p.x, p.y, 1.0, y + 0.35, y + 1.5).distance_to(p) > 0.02)
				steps += int(absf(_plan.look(p.x, p.y, y + 1.0).x - y) > 0.3)
	check(cushions > 0 and signs == exits, "%d signs say EXIT at %d exits, %d cushions" % [signs, exits, cushions])
	check(blocked == 0, "nothing stands in the lanes: %d" % blocked)
	check(steps == 0, "and they are level with each other: %d" % steps)


## Where a road is cut into a hillside a wall holds it back here and there. One can walk
## on the level ground behind it, drive along before it, and it stands on no road.
func test_walls_hold_back_the_hills() -> void:
	var long := 0.0
	var stuffs := {}
	var low := 0
	var gaps := 0
	var wrong := 0
	var over := 0 # where the hill rises on right behind the wall
	for o in _plan.ob_kind.size():
		if _plan.ob_kind[o] != Island.OB_BANK or _plan.ob_y1[o] < _plan.land_y(_plan.ob_x[o], _plan.ob_z[o]) - 20.0:
			continue
		long += _plan.ob_hx[o] * 2.0
		stuffs[_plan.ob_look[o] & 15] = true
		var line := _plan.line_of(o)
		var ax := Vector2(_plan.ob_c[o], _plan.ob_s[o])
		var back := Vector2(-ax.y, ax.x)
		var mid := Vector2(_plan.ob_x[o], _plan.ob_z[o])
		var hz := _plan.ob_hz[o]
		var before := mid - back * (hz + 0.5)
		var behind := mid + back * (hz + 0.1)
		low += int(line.x - _plan.ground(before.x, before.y, -1e9).x < 0.7)
		gaps += int(_plan.ground(behind.x, behind.y, -1e9).x < line.x - 0.35)
		# From above one stands on it, from the road one stands before it.
		if _plan.ground(mid.x, mid.y, -1e9).x > line.x - 0.05:
			over += 1
			continue
		wrong += int(absf(_plan.ground(mid.x, mid.y, line.x + 0.5).x - line.x) > 0.35 or _plan.ground(mid.x, mid.y, line.x - 1.0).x > line.x - 0.05 or _plan.road_room(before.x, before.y) < 0.0 and _plan.road_room(mid.x, mid.y) < 0.0)
	check(long > 1500.0 and long < 9000.0 and stuffs.size() == 3, "here and there, not everywhere: %.1f km, of %d kinds" % [long / 1000.0, stuffs.size()])
	check(low == 0 and gaps < 6 and wrong == 0 and over < 25, "%d are too low, behind %d the ground falls away, %d are not solid ground, at %d the hill is higher" % [low, gaps, wrong, over])


## No crown floats: some wood ends in every cloud of leaves, near by and further off.
func test_crowns_sit_on_their_trunks() -> void:
	for kind in Island.TREES:
		if kind in [Island.T_BUSH, Island.T_BOULDER, Island.T_DEAD]:
			continue
		for shape: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1)]:
			var k := TreeKit.grow(kind, shape.x, shape.y)
			var called := "tree %d, shape %d%s" % [kind, shape.x, ", further off" if shape.y == 1 else ""]
			var ends: Array[Vector3] = [] # of every piece of wood
			var top := 0.0
			var foot := 1.0
			var clouds: Array = [] # triangles that hang together
			var of := {}
			for t in k.idx.size() / 3:
				var p: Array[Vector3] = [k.v[k.idx[t * 3]], k.v[k.idx[t * 3 + 1]], k.v[k.idx[t * 3 + 2]]]
				if k.uv[k.idx[t * 3]].y < 0.9:
					for q in p:
						foot = minf(foot, q.y)
						top = maxf(top, q.y)
					ends.append_array(p)
					continue
				var mine := []
				for q in p:
					var at := Vector3i((q * 20000.0).round())
					if of.has(at) and of[at] != mine:
						var other: Array = of[at]
						for b: Array in mine:
							for r: Vector3 in b:
								of[Vector3i((r * 20000.0).round())] = other
						other.append_array(mine)
						clouds.erase(mine)
						mine = other
					of[at] = mine
				mine.append(p)
				for q in p:
					of[Vector3i((q * 20000.0).round())] = mine
				if not clouds.any(func(c: Array) -> bool: return is_same(c, mine)):
					clouds.append(mine)
			check(foot < -0.02, "%s stands in the ground: %.2f" % [called, foot])
			if kind in [Island.T_PALM, Island.T_PINE, Island.T_CYPRESS]: # leaves all along the trunk
				var low := 1.0
				for c: Array in clouds:
					for b: Array in c:
						for q: Vector3 in b:
							low = minf(low, q.y)
				check(top > low + 0.05, "%s: the trunk ends at %.2f, the leaves begin at %.2f" % [called, top, low])
				continue
			var loose := 0
			for c: Array in clouds:
				var held := false
				for q in ends:
					var under := 0
					for b: Array in c: # an odd number of leaves below it: it is inside
						var a2 := Vector2(b[0].x, b[0].z)
						var b2 := Vector2(b[1].x, b[1].z)
						var c2 := Vector2(b[2].x, b[2].z)
						if Geometry2D.point_is_inside_triangle(Vector2(q.x, q.z), a2, b2, c2):
							var n: Vector3 = (b[1] - b[0]).cross(b[2] - b[0])
							if absf(n.y) > 1e-9:
								under += int(b[0].y - ((q.x - b[0].x) * n.x + (q.z - b[0].z) * n.z) / n.y < q.y)
					if under % 2 == 1:
						held = true
						break
				loose += int(not held)
			check(clouds.size() > 0 and loose == 0, "%s: %d of %d clouds of leaves float" % [called, loose, clouds.size()])


## The trees with pictures on them: as high and as wide as everybody takes them for who plants
## them or bumps into them, and with a shadow that costs less than they do.
func test_real_trees_are_what_they_seem() -> void:
	var all := PlantKit.read()
	for kind in Island.TREES:
		for shape in 2:
			var name := "%s%d" % [PlantKit.NAMES[kind], shape]
			if not all.has(name):
				check(shape == 1, "%s is there" % name)
				continue
			var m: Dictionary = all[name]
			var v: PackedVector3Array = m.near.v
			var top := 0.0
			var foot := 1.0
			var wide := 0.0
			var bark := PackedFloat32Array() # how far it is from the middle where one bumps into it
			var mid := Vector2.ZERO
			var low := PackedVector2Array()
			for q in v.size():
				top = maxf(top, v[q].y)
				foot = minf(foot, v[q].y)
				if m.near.uv2[q].y < 0.99 and kind != Island.T_BUSH: # the corners of cards are empty
					wide = maxf(wide, Vector2(v[q].x, v[q].z).length())
				if absf(m.near.uv2[q].y - 0.8) < 0.01 and v[q].y > 0.02 and v[q].y < 0.22:
					low.append(Vector2(v[q].x, v[q].z))
					mid += low[-1]
			check(top > 0.78 and top < 1.15 and foot < 0.0 or kind == Island.T_BUSH and top < 1.3, "%s goes from %.2f to %.2f" % [name, foot, top])
			check(wide < Island.CROWN[kind] + 0.06, "%s reaches %.2f, and is taken to reach %.2f" % [name, wide, Island.CROWN[kind]])
			check(m.near.idx.size() / 3 < 900 and m.hull.idx.size() / 3 < 800 and (not m.has("far") or m.far.idx.size() / 3 <= 30), "%s: %d triangles, %d for its shadow" % [name, m.near.idx.size() / 3, m.hull.idx.size() / 3])
			if kind in [Island.T_BUSH, Island.T_BOULDER, Island.T_CYPRESS]:
				continue
			mid /= low.size()
			for q in low:
				bark.append(q.distance_to(mid))
			bark.sort()
			var thick := bark[bark.size() / 4] * (Island.TREE_LOW[kind] + Island.TREE_HIGH[kind]) * 0.5
			check(mid.length() < 0.06 and thick < Island.TRUNK[kind] * 1.6 + 0.05 and thick > Island.TRUNK[kind] * 0.4, "%s: a trunk %.2f m thick for one of %.2f, %.2f off" % [name, thick, Island.TRUNK[kind], mid.length()])
	check(PlantKit.layer("spray searsia_lucida 0.0") > 0, "bushes find their leaves")


## Whoever changes them gets others at once, and shadows with them.
func test_trees_change_with_the_setting() -> void:
	var was := Settings.real_trees
	Settings.real_trees = false
	var view := WorldView.new()
	root.add_child(view)
	var c := -1
	for q in range(0, Island.CELLS * Island.CELLS, 7):
		if _plan.trees_in(q).size() >= 60:
			c = q
			break
	var at := Vector2(c % Island.CELLS + 0.5, c / Island.CELLS + 0.5) * Island.CELL
	var key := Vector3i(int(at.x / 128.0), int(at.y / 128.0), TileBuilder.NEAR)
	view._place(TileBuilder.build(key))
	var tile: WorldView.Tile = view.tiles[key]
	check(tile.trees.size() > 0 and tile.shades.is_empty(), "%d kinds of simple trees, which throw their own shadows" % tile.trees.size())
	Settings.real_trees = true
	view.apply_settings()
	var right := 0
	for m: MultiMeshInstance3D in tile.trees:
		var q: int = tile.trees[m]
		right += int(m.multimesh.mesh in [PlantKit.near(q >> 1, q & 1), PlantKit.mid(q >> 1, q & 1)] and m.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	check(right == tile.trees.size() and tile.shades.size() == right, "%d of %d are real ones now, with %d shades" % [right, tile.trees.size(), tile.shades.size()])
	Settings.real_trees = false
	view.apply_settings()
	check(tile.shades.is_empty(), "and back")
	Settings.real_trees = was
	view.queue_free()
	await process_frame


## Squares are built by several threads at once, while the simulation goes on. Only it may
## write down which trees it has found: when both did, the game was gone now and then.
func test_threads_leave_the_trees_alone() -> void:
	WorldView.prepare()
	var plan := Island.get_it()
	plan._trees.clear()
	plan._crests.clear()
	var built := 0
	for k in 160:
		var key := Vector3i(k * 7 % 80, 20 + k / 4, TileBuilder.NEAR)
		built += int(not TileBuilder.build(key).walls.is_empty())
	check(built > 60, "%d squares with houses" % built)
	check(plan._trees.is_empty() and plan._crests.is_empty(), "%d squares of trees written down by them" % plan._trees.size())


func test_the_ground_has_no_gaps() -> void:
	WorldView.prepare()
	var corners := 0
	var gaps := 0
	for k in 40:
		var at := _plan.spots[k * 8]
		var size := TileBuilder.SIZE[TileBuilder.NEAR]
		var key := Vector3i(int((at.x + Island.HALF) / size), int((at.z + Island.HALF) / size), TileBuilder.NEAR)
		var inside := Rect2(key.x * size - Island.HALF, key.y * size - Island.HALF, size, size).grow(-0.3)
		var b := TileBuilder.build(key)
		var v: PackedVector3Array = b.ground[Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array = b.ground[Mesh.ARRAY_INDEX]
		corners += idx.size()
		var ends := {} # edges of only one triangle
		for t in range(0, idx.size(), 3):
			for m in 3:
				var p := Vector3i((v[idx[t + m]] * 50.0).round())
				var q := Vector3i((v[idx[t + (m + 1) % 3]] * 50.0).round())
				if p != q and not ends.erase([q, p]):
					ends[[p, q]] = true
		var near := {}
		for e: Array in ends:
			var p := Vector3(e[0]) / 50.0
			var q := Vector3(e[1]) / 50.0
			for cx in range(floori(minf(p.x, q.x) / 4.0), floori(maxf(p.x, q.x) / 4.0) + 1):
				for cz in range(floori(minf(p.z, q.z) / 4.0), floori(maxf(p.z, q.z) / 4.0) + 1):
					near.get_or_add(Vector2i(cx, cz), []).append([p, q])
		for e: Array in ends:
			var p := Vector3(e[0]) / 50.0
			var q := Vector3(e[1]) / 50.0
			if not inside.has_point(Vector2(p.x, p.z)) or not inside.has_point(Vector2(q.x, q.z)) or minf(p.y, q.y) < -3.0 or Vector2(p.x - q.x, p.z - q.z).length() < 0.1:
				continue
			var mid := p.lerp(q, 0.37)
			var gap := INF
			for o: Array in near.get(Vector2i(floori(mid.x / 4.0), floori(mid.z / 4.0)), []):
				var d := Vector2(o[1].x - o[0].x, o[1].z - o[0].z)
				var w := Vector2(mid.x - o[0].x, mid.z - o[0].z)
				if o[0] == p and o[1] == q or d.length_squared() < 0.001:
					continue
				var t := w.dot(d) / d.length_squared()
				if t > -0.01 and t < 1.01 and absf(w.cross(d.normalized())) < 0.04:
					gap = minf(gap, absf(lerpf(o[0].y, o[1].y, t) - mid.y))
			gaps += int(gap > 0.05 and gap < 1.0)
	check(corners > 200000 and gaps * 6000 < corners, "%d gaps in %d corners" % [gaps, corners])


## Where two cells of the ground meet, one cut finely or along a kerb and the other not, or each
## in a square of its own, both are equally high, or there is a wall between them.
func test_the_ground_fits_together() -> void:
	WorldView.prepare()
	var isl := Island.get_it()
	var looked := 0
	var bad := PackedStringArray()
	# Corners at which it did not once, and other spots on the island.
	var at: Array[Vector3] = [Vector3(372, 0, 1407), Vector3(-1383, 0, -1791), Vector3(638, 0, 1395), Vector3(640, 0, 1294), Vector3(2252, 0, 2274), Vector3(3384, 0, 2951), Vector3(1533, 0, 2711)]
	for m in 10:
		at.append(_plan.spots[m * 31])
	for spot in at:
		var sides := {} # line of the grid, and which 4 m of it -> [what ends there from one side, from the other, walls]
		var keys := {}
		for d: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1)]:
			keys[Vector2i(int((spot.x + Island.HALF) / 128.0), int((spot.z + Island.HALF) / 128.0)) + d] = true
		for key: Vector2i in keys:
			var b := TileBuilder.new()
			b.isl = isl
			b.st = Streets.get_it()
			b.level = TileBuilder.NEAR
			b.size = 128.0
			b.x0 = key.x * 128.0 - Island.HALF
			b.z0 = key.y * 128.0 - Island.HALF
			b._lattice()
			b._ground()
			var v := b.k.v
			for t in range(0, b.k.idx.size(), 3):
				var mid := (v[b.k.idx[t]] + v[b.k.idx[t + 1]] + v[b.k.idx[t + 2]]) / 3.0
				for m in 3:
					var p := v[b.k.idx[t + m]]
					var q := v[b.k.idx[t + (m + 1) % 3]]
					for s in 2:
						var i := 0 if s == 0 else 2
						var line := roundf(p[i] / 4.0) * 4.0
						if absf(p[i] - line) > 0.004 or absf(q[i] - line) > 0.004 or absf(p[2 - i] - q[2 - i]) < 0.02:
							continue
						var off := mid[i] - line
						var way := [p, q] if p[2 - i] < q[2 - i] else [q, p]
						for part in range(floori(way[0][2 - i] / 4.0 + 0.001), floori(way[1][2 - i] / 4.0 - 0.001) + 1):
							sides.get_or_add(Vector3i(s, int(line), part), [[], [], []])[2 if absf(off) < 0.002 else int(off > 0.0)].append(way)
		for where: Vector3i in sides:
			var all: Array = sides[where]
			if all[0].is_empty() or all[1].is_empty():
				continue
			for m in 20:
				var at_t := (where.z + (m + 0.47) / 20.0) * 4.0
				var off := INF
				for t: float in [at_t - 0.012, at_t + 0.012]: # not right on the edge of a kerb
					var high: Array[float] = [-1e9, -1e9, -1e9]
					for side in 3:
						for way: Array in all[side]:
							var from: Vector3 = way[0]
							var to: Vector3 = way[1]
							var i := 2 if where.x == 0 else 0
							if t >= from[i] and t <= to[i]:
								high[side] = maxf(high[side], lerpf(from.y, to.y, (t - from[i]) / (to[i] - from[i])))
					off = minf(off, absf(high[0] - high[1]) if minf(high[0], high[1]) > -1e8 and high[2] < -1e8 else 0.0)
				looked += 1
				if off > 0.02:
					bad.append("%.1f,%.1f: %.2f" % [where.y if where.x == 0 else at_t, at_t if where.x == 0 else where.y, off])
	check(looked > 100000 and bad.is_empty(), "%d of %d places do not fit: %s" % [bad.size(), looked, ", ".join(bad.slice(0, 6))])


## Nothing but asphalt on a roadway: no pavement of another street, no grass, no kerb across
## it. Looks at all places where a bridge meets the ground, and at some of the others.
func test_nothing_lies_across_a_road() -> void:
	WorldView.prepare()
	var size := TileBuilder.SIZE[TileBuilder.NEAR]
	var per := int(size / Island.STEP)
	var many := int(Island.HALF * 2.0 / size)
	var keys: Array[Vector3i] = []
	for j in many:
		for i in many:
			var road := false
			var bridge := false
			var ground := false
			for v in per:
				for u in per:
					var c := (j * per + v) * Island.M + i * per + u
					for m in range(_plan._first[c], _plan._first[c + 1]):
						road = true
						bridge = bridge or _plan._sdeck[_plan._segs[m]] == 1
						ground = ground or _plan._sdeck[_plan._segs[m]] == 0
			if bridge and ground or road and (j * many + i) % 11 == 0:
				keys.append(Vector3i(i, j, TileBuilder.NEAR))
	var found: Array[Dictionary] = []
	found.resize(keys.size())
	WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(func(n: int) -> void: found[n] = _across_roads(keys[n]), keys.size()))
	var worst := 0.0
	var at := Vector2i.ZERO
	var spots := 0
	for f in found:
		for spot: Vector2i in f:
			spots += int(f[spot] > 2.0)
			if f[spot] > worst:
				worst = f[spot]
				at = spot * 24
	check(keys.size() > 300 and worst < 8.0, "%d squares: at most %.1f m² of something else lie on a road, near %s; more than 2 m² at %d places" % [keys.size(), worst, at, spots])


## The kerb goes round every block without a hole, also where streets meet, bend and end.
func test_no_kerb_has_a_hole() -> void:
	WorldView.prepare()
	var size := TileBuilder.SIZE[TileBuilder.NEAR]
	var keys: Array[Vector3i] = []
	var seen := {}
	for n in _plan.node_x.size():
		var e: int = _graph.edges_at(n)[0]
		if Island.ROAD_WALK[_plan.edge_cls[e]] == 0.0 or n % (2 if _graph.ways_at(n) == 1 else 11) != 0:
			continue
		var key := Vector3i(int((_plan.node_x[n] + Island.HALF) / size), int((_plan.node_z[n] + Island.HALF) / size), TileBuilder.NEAR)
		if not seen.has(key):
			seen[key] = true
			keys.append(key)
	var found := PackedInt32Array()
	var ends := PackedInt32Array()
	found.resize(keys.size())
	ends.resize(keys.size())
	var lock := Mutex.new()
	WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(func(m: int) -> void:
		var got := _kerb_holes(keys[m])
		lock.lock()
		found[m] = got.x
		ends[m] = got.y
		lock.unlock(), keys.size()))
	var holes := 0
	var all := 0
	var worst := 0
	for m in keys.size():
		holes += found[m]
		all += ends[m]
		if found[m] > found[worst]:
			worst = m
	check(keys.size() > 100 and all > 10000 and holes < all / 500, "%d open ends among %d pieces of kerb, most of them in square %s" % [holes, all, keys[worst]])


## How many ends of kerbs in a square stand up without another piece going on there, and how
## many pieces there are.
func _kerb_holes(key: Vector3i) -> Vector2i:
	var size := TileBuilder.SIZE[key.z]
	var b := TileBuilder.new()
	b.isl = _plan
	b.st = Streets.get_it()
	b.size = size
	b.x0 = key.x * size - Island.HALF
	b.z0 = key.y * size - Island.HALF
	b._lattice()
	b._ground()
	var stone := MeshKit.hex("a9a79d")
	stone.a = 0.45
	var v := b.k.v
	var ends := {}
	var many := 0
	var k := 0
	while k + 3 < v.size():
		if b.k.c[k] != stone or b.k.c[k + 3] != stone or Vector2(v[k].x - v[k + 3].x, v[k].z - v[k + 3].z).length() > 0.001:
			k += 1
			continue
		many += 1
		for m in 2:
			var p := v[k + m]
			var at := Vector2i(roundi(p.x * 25.0), roundi(p.z * 25.0))
			if p.x > b.x0 + 0.05 and p.x < b.x0 + size - 0.05 and p.z > b.z0 + 0.05 and p.z < b.z0 + size - 0.05:
				var was: Vector2 = ends.get(at, Vector2.ZERO) # how many end there, and how high
				ends[at] = Vector2(was.x + 1.0, maxf(was.y, v[k + 3 - m].y - p.y))
		k += 4
	var holes := 0
	for at: Vector2i in ends:
		if ends[at].x == 1.0 and ends[at].y > 0.05:
			var others := 0
			for j in range(-1, 2):
				for i in range(-1, 2):
					others += int((i != 0 or j != 0) and ends.has(at + Vector2i(i, j)))
			holes += int(others == 0)
	return Vector2i(holes, many)


## Slabs lie along their street: a groove begins at its kerb and goes straight out from it,
## and no slab is much longer or shorter than the others.
func test_slabs_follow_their_street() -> void:
	var st := Streets.get_it()
	var worst := 0.0
	var short := 9.0
	var long := 0.0
	var many := 0
	for e in _plan.edge_a.size():
		var walk: float = Island.ROAD_WALK[_plan.edge_cls[e]]
		if walk == 0.0 or st.long[e] < 40.0:
			continue
		for right: bool in [false, true]:
			var w := st.walk_of(e, right)
			many += 1
			short = minf(short, w.each / Streets.slab_of(walk))
			long = maxf(long, w.each / Streets.slab_of(walk))
			# A groove meets the kerb at a right angle, but for bends, where it halves the angle.
			for p in range(_plan.edge_first[e] + 1, _plan.edge_first[e + 1] - 1):
				var a := Vector2(_plan.pt_x[p] - _plan.pt_x[p - 1], _plan.pt_z[p] - _plan.pt_z[p - 1])
				var c := Vector2(_plan.pt_x[p + 1] - _plan.pt_x[p], _plan.pt_z[p + 1] - _plan.pt_z[p])
				var out := (a.normalized() + c.normalized()).normalized().orthogonal() * (-1.0 if right else 1.0)
				if a.length() < 14.0 or c.length() < 14.0 or absf(a.angle_to(c)) > 0.5:
					continue
				var at := Vector2(_plan.pt_x[p], _plan.pt_z[p]) + out * (Island.ROAD_HALF[_plan.edge_cls[e]] + walk)
				worst = maxf(worst, absf(st.fanned(e, p - 1, at.x, at.y) - st.fanned(e, p, at.x, at.y)))
	check(many > 3000 and short > 0.6 and long < 1.6, "slabs are %.2f to %.2f times as long as wide along %d sidewalks" % [short, long, many])
	check(worst < 0.05, "grooves go on round a bend: at most %.3f m off" % worst)


## Trees on sidewalks have a hole in the pavement, and none stands in a driveway or right
## beside a lamp.
func test_street_trees_stand_well() -> void:
	WorldView.prepare()
	var st := Streets.get_it()
	var size := TileBuilder.SIZE[TileBuilder.NEAR]
	var on := {}
	var bad := 0
	var many := 0
	for t in _plan.tree_x.size():
		if _plan.tree_kind[t] == Island.T_BUSH or _plan.tree_kind[t] == Island.T_BOULDER:
			continue
		var x := _plan.tree_x[t]
		var z := _plan.tree_z[t]
		if _plan.ground(x, z, -1e9).y == Island.PAVING and _plan._near_big[Island._cell(x, z)] == 0: # below a freeway it is no tree
			var key := Vector3i(int((x + Island.HALF) / size), int((z + Island.HALF) / size), TileBuilder.NEAR)
			on[key] = on.get(key, 0) + 1
			many += 1
	for e in _plan.edge_a.size():
		if _plan.edge_cls[e] != Island.STREET or e % 9 != 0:
			continue
		for lamp: Array in st.lamps_of(e):
			for t in _plan._planted[_plan._cell(lamp[0].x, lamp[0].z)]:
				if _plan.tree_kind[t] != Island.T_BUSH:
					bad += int(Vector2(_plan.tree_x[t] - lamp[0].x, _plan.tree_z[t] - lamp[0].z).length() < 2.0)
		for side: float in [-1.0, 1.0]:
			for g in st._drives_to(e, side):
				var at := st.on(e, (g.x + g.y) * 0.5)
				var d: Vector2 = at[1]
				var p := Vector2(at[0].x, at[0].z) + Vector2(-d.y, d.x) * side * (Island.ROAD_HALF[Island.STREET] + 0.75)
				for t in _plan._planted[_plan._cell(p.x, p.y)]:
					if _plan.tree_kind[t] != Island.T_BUSH:
						bad += int(Vector2(_plan.tree_x[t] - p.x, _plan.tree_z[t] - p.y).length() < 1.3)
	check(many > 5000 and bad < 3, "%d of %d stand in a driveway or at a lamp" % [bad, many])
	var holes := 0
	var trees := 0
	for key: Vector3i in on:
		if (key.x + key.y * 3) % 12 != 0:
			continue
		var b := TileBuilder.new()
		b.isl = _plan
		b.st = st
		b.size = size
		b.x0 = key.x * size - Island.HALF
		b.z0 = key.y * size - Island.HALF
		b._lattice()
		b._tree_pits()
		trees += on[key]
		var k := 0
		while k + 13 < b.k.v.size():
			if b.k.uv2[k].x == 13.0 and b.k.v[k] == b.k.v[k + 13]:
				holes += 1
				k += 14
			else:
				k += 1
	check(trees > 300 and holes >= trees, "%d holes in the pavement for %d trees on it" % [holes, trees])


## Whatever road one stands on at a crossing is drawn as that road, up to its very edge,
## and so are the pavements between them.
func test_crossings_are_drawn_as_they_are() -> void:
	WorldView.prepare()
	var g := Streets.get_it()._graph
	var keys := {}
	var many := 0
	for n in range(0, _plan.node_x.size(), 23):
		if g.ways_at(n) > 2:
			many += 1
			var s := TileBuilder.SIZE[TileBuilder.NEAR]
			keys.get_or_add(Vector2i(int((_plan.node_x[n] + Island.HALF) / s), int((_plan.node_z[n] + Island.HALF) / s)), []).append(Vector2(_plan.node_x[n], _plan.node_z[n]))
	var sum := _drawn_right(keys)
	check(many > 60 and sum.x > 20000.0 and sum.y < sum.x * 0.0001 and sum.z < sum.x * 0.0002, "%d crossings, %.0f m²: %.1f m² drawn as something else, %.1f m² in the colour of another road" % [many, sum.x, sum.y, sum.z])


## Between a ramp and its freeway the ground begins right behind the painted triangle.
func test_nothing_joins_a_ramp_to_its_freeway() -> void:
	WorldView.prepare()
	var gores := Streets.get_it().gores
	var keys := {}
	for g in range(0, gores.size(), 3):
		var at := Vector2(gores[g].tip.x, gores[g].tip.z) + gores[g].way * 20.0
		var s := TileBuilder.SIZE[TileBuilder.NEAR]
		keys.get_or_add(Vector2i(((at + Vector2(Island.HALF, Island.HALF)) / s).floor()), []).append(at)
	var sum := _drawn_right(keys)
	check(gores.size() > 40 and sum.x > 5000.0 and sum.y < 5.0, "%d ramps, %.0f m²: %.1f m² drawn as something else" % [gores.size(), sum.x, sum.y])


## A road stays what it is until the next crossing.
func test_roads_keep_their_kind() -> void:
	var g := RoadGraph.new(_plan)
	var bad := 0
	for n in _plan.node_x.size():
		var ways := g.edges_at(n)
		if g.ways_at(n) == 2 and ways.size() == 2:
			var a := _plan.edge_cls[ways[0]]
			var b := _plan.edge_cls[ways[1]]
			bad += int(a != b and a != Island.PIER and b != Island.PIER)
	check(bad == 0, "%d places where one kind of road turns into another without a crossing" % bad)


func _drawn_right(keys: Dictionary) -> Vector3:
	var found: Array[Vector3] = []
	found.resize(keys.size())
	WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(func(k: int) -> void: found[k] = _square_right(keys.keys()[k], keys.values()[k]), keys.size()))
	var sum := Vector3.ZERO
	for f in found:
		sum += f
	return sum


## How much was looked at round these places, how much of it is the wrong kind of ground
## and how much the wrong kind of road, in m².
func _square_right(tile: Vector2i, spots: Array) -> Vector3:
	const D := 0.5
	var b := TileBuilder.new()
	b.isl = _plan
	b.st = Streets.get_it()
	b.level = TileBuilder.NEAR
	b.size = TileBuilder.SIZE[b.level]
	b.x0 = tile.x * b.size - Island.HALF
	b.z0 = tile.y * b.size - Island.HALF
	b._lattice()
	b._ground()
	var k := b.k
	var paving := MeshKit.hex("9a988f")
	var out := Vector3.ZERO
	for t in range(0, k.idx.size(), 3):
		var p := k.v[k.idx[t]]
		var q := k.v[k.idx[t + 1]]
		var r := k.v[k.idx[t + 2]]
		var det := (q.x - p.x) * (r.z - p.z) - (r.x - p.x) * (q.z - p.z)
		if absf(det) < 0.0001:
			continue
		var col := k.c[k.idx[t]]
		var walk := k.uv2[k.idx[t]].x # with slabs, or with slabs and grass
		var shown := 0 if col.a > 0.6 else (1 if walk > 0.5 and walk < 2.5 or absf(col.r - paving.r) + absf(col.g - paving.g) + absf(col.b - paving.b) < 0.01 else 2)
		for j in range(ceili(minf(p.z, minf(q.z, r.z)) / D - 0.5), floori(maxf(p.z, maxf(q.z, r.z)) / D - 0.5) + 1):
			for i in range(ceili(minf(p.x, minf(q.x, r.x)) / D - 0.5), floori(maxf(p.x, maxf(q.x, r.x)) / D - 0.5) + 1):
				var x := (i + 0.5) * D
				var z := (j + 0.5) * D
				var w1 := ((x - p.x) * (r.z - p.z) - (r.x - p.x) * (z - p.z)) / det
				var w2 := ((q.x - p.x) * (z - p.z) - (x - p.x) * (q.z - p.z)) / det
				if w1 < 0.0 or w2 < 0.0 or w1 + w2 > 1.0:
					continue
				var near := false
				for at: Vector2 in spots:
					near = near or at.distance_to(Vector2(x, z)) < 22.0
				var c := TileBuilder._square_at(x, z)
				if not near or _plan._has_deck[c] == 1:
					continue
				b._probe(x, z, c, p.y)
				var is_ := 0 if b.p_d0 < -0.2 else (1 if b.p_d0 > 0.2 and b.p_d1 < -0.2 else (2 if b.p_d1 > 0.2 and b.p_d0 > 0.2 else -1))
				if is_ < 0:
					continue
				out.x += D * D
				if is_ != shown:
					out.y += D * D
				elif is_ == 0:
					# It has the colour of one of the roads that lie here.
					var fits := false
					for m in range(_plan._first[c], _plan._first[c + 1]):
						var want := TileBuilder._asphalt(_plan.edge_cls[_plan.seg_edge[_plan._segs[m]]])
						fits = fits or absf(col.r - want.r) + absf(col.g - want.g) + absf(col.b - want.b) < 0.01
					out.z += 0.0 if fits else D * D
	return out


func test_roads_only_cross_at_crossings() -> void:
	var cross := 0
	for e in _plan.edge_a.size():
		for p in range(_plan.edge_first[e], _plan.edge_first[e + 1] - 1):
			var a := Vector2(_plan.pt_x[p], _plan.pt_z[p])
			var b := Vector2(_plan.pt_x[p + 1], _plan.pt_z[p + 1])
			var c := TileBuilder._square_at((a.x + b.x) * 0.5, (a.y + b.y) * 0.5)
			for m in range(_plan._first[c], _plan._first[c + 1]):
				var s := _plan._segs[m]
				var f := _plan.seg_edge[s]
				if f <= e or _plan._sroad[s] != f or absf(_plan.pt_y[p] - _plan._sy[s]) > 2.5:
					continue
				var u := Vector2(_plan._sx[s], _plan._sz[s])
				var hit: Variant = Geometry2D.segment_intersects_segment(a, b, u, u + Vector2(_plan._sdx[s], _plan._sdz[s]))
				if hit == null:
					continue
				var meet := false
				for n: int in [_plan.edge_a[e], _plan.edge_b[e]]:
					meet = meet or (n == _plan.edge_a[f] or n == _plan.edge_b[f]) and Vector2(_plan.node_x[n], _plan.node_z[n]).distance_to(hit) < 3.0
				cross += int(not meet)
	check(cross == 0, "%d roads run across another one without a crossing" % cross)


## No leaf reaches into a freeway, a ramp or a bridge, or over their barriers.
func test_no_tree_reaches_into_a_freeway() -> void:
	var meshes: Array[PackedVector3Array] = []
	var real := PlantKit.read()
	for kind in Island.TREES:
		for s in 2:
			var both := TreeKit.grow(kind, s, 0).v
			var m: Dictionary = real.get("%s%d" % [PlantKit.NAMES[kind], s], real[PlantKit.NAMES[kind] + "0"]).near
			for t in range(0, m.idx.size(), 3): # what can be seen of a card ends at the middles of its edges
				for q in 3:
					both.append((m.v[m.idx[t + q]] + m.v[m.idx[t + (q + 1) % 3]]) * 0.5)
			meshes.append(both)
	var many := 0
	var bad := 0
	for c in Island.CELLS * Island.CELLS:
		if _plan._near_big[c] == 0 or c % 3 != 0:
			continue
		var t := _plan.trees_in(c)
		for q in range(0, t.size(), 5):
			many += 1
			var r := hash(Vector2(t[q], t[q + 1]))
			var wide := t[q + 3] * (0.86 + ((r >> 20) & 31) * 0.009)
			var b := Basis(Vector3.UP, ((r >> 12) & 255) * TAU / 256.0).scaled_local(Vector3(wide, t[q + 3], wide))
			var at := Vector3(t[q], t[q + 2] - 0.05, t[q + 1])
			var mesh := meshes[int(t[q + 4]) * 2 + (r >> 26 & 1)]
			var reaches := false
			for v in range(0, mesh.size(), 3):
				var p := at + b * mesh[v]
				var k := TileBuilder._square_at(p.x, p.z)
				for n in range(_plan._first[k], _plan._first[k + 1]):
					var s := _plan._segs[n]
					if _plan._sdeck[s] == 0 and _plan.edge_cls[_plan.seg_edge[s]] > Island.RAMP:
						continue
					var d := Vector2(p.x - _plan._sx[s], p.z - _plan._sz[s])
					var way := Vector2(_plan._sdx[s], _plan._sdz[s])
					var u := clampf(d.dot(way) * _plan._sinv[s], 0.0, 1.0)
					var y := _plan._sy[s] + _plan._sdy[s] * u
					reaches = reaches or (d - way * u).length() < _plan._sout[s] + 0.3 and p.y > y - 1.2 and p.y < y + 4.5
				if reaches:
					break
			bad += int(reaches)
	check(many > 500 and bad == 0, "%d of %d trees by a freeway or a bridge reach into it" % [bad, many])


## Where the barrier of a freeway ends and that of a ramp or a bridge begins, the two meet.
func test_barriers_meet() -> void:
	var from := {}
	var to := {}
	var grid := {}
	for o in _plan.ob_x.size():
		if _plan.ob_kind[o] != Island.OB_RAIL or _plan.ob_look[o] & 7 > Island.RAMP:
			continue
		var l := _plan.line_of(o)
		var hx := _plan.ob_hx[o]
		var half := Vector3(_plan.ob_c[o], l.y / (hx * 2.0), _plan.ob_s[o]) * (hx - 0.15)
		var m := Vector3(_plan.ob_x[o], l.x, _plan.ob_z[o])
		from[o] = m - half
		to[o] = m + half
		for q in 5:
			var p := m + half * (q * 0.5 - 1.0)
			grid.get_or_add(Vector2i(floori(p.x / 8.0), floori(p.z / 8.0)), {})[o] = true
	var joined := 0
	var apart := 0
	var at := Vector3.ZERO
	for o: int in from:
		for last in 2:
			var p: Vector3 = to[o] if last == 1 else from[o]
			var least := 1e9
			for i in range(-1, 2):
				for j in range(-1, 2):
					for f: int in grid.get(Vector2i(floori(p.x / 8.0) + i, floori(p.z / 8.0) + j), {}):
						if f == o:
							continue
						var a: Vector3 = from[f]
						var b: Vector3 = to[f]
						var d := Vector2(b.x - a.x, b.z - a.z)
						var q := a.lerp(b, clampf(Vector2(p.x - a.x, p.z - a.z).dot(d) / maxf(d.length_squared(), 0.0001), 0.0, 1.0))
						if absf(q.y - p.y) < 2.0:
							least = minf(least, Vector2(q.x - p.x, q.z - p.z).length() + absf(q.y - p.y))
			if least < 0.25:
				joined += 1
			elif least < 1.5:
				apart += 1
				at = p
	check(joined > 5000 and apart < 6, "%d ends of freeway barriers meet the next one, %d miss it, as at %s" % [joined, apart, at.round()])


## How much of what is drawn on the roadways of a square is no road, by places of 24 m.
func _across_roads(key: Vector3i) -> Dictionary:
	var b := TileBuilder.new()
	b.isl = _plan
	b.st = Streets.get_it()
	b.level = key.z
	b.size = TileBuilder.SIZE[key.z]
	b.x0 = key.x * b.size - Island.HALF
	b.z0 = key.y * b.size - Island.HALF
	b._lattice()
	b._ground()
	b._bridges()
	var asphalt: Array[Color] = []
	for cls in Island.ROAD_HALF.size():
		asphalt.append(TileBuilder._asphalt(cls))
	var found := {}
	var k := b.k
	for t in range(0, k.idx.size(), 3):
		var i := k.idx[t]
		if k.uv2[i].x > 0.0 or asphalt.any(func(a: Color) -> bool: return absf(a.r - k.c[i].r) + absf(a.g - k.c[i].g) + absf(a.b - k.c[i].b) < 0.01):
			continue
		var p := k.v[i]
		var q := k.v[k.idx[t + 1]]
		var r := k.v[k.idx[t + 2]]
		var area := (q - p).cross(r - p).length() * 0.5
		if area < 0.02:
			continue
		var mid := (p + q + r) / 3.0
		for w: Vector3 in [mid, (mid + p) * 0.5, (mid + q) * 0.5, (mid + r) * 0.5]:
			if _on_a_roadway(w):
				var spot := Vector2i(floori(w.x / 24.0), floori(w.z / 24.0))
				found[spot] = found.get(spot, 0.0) + area * 0.25
	return found


## Whether a place lies on a roadway or right above it, and not only at its edge.
func _on_a_roadway(w: Vector3) -> bool:
	var c := clampi(int((w.z + Island.HALF) / Island.STEP), 0, Island.M - 1) * Island.M + clampi(int((w.x + Island.HALF) / Island.STEP), 0, Island.M - 1)
	for n in range(_plan._first[c], _plan._first[c + 1]):
		var s := _plan._segs[n]
		var px := w.x - _plan._sx[s]
		var pz := w.z - _plan._sz[s]
		var t := (px * _plan._sdx[s] + pz * _plan._sdz[s]) * _plan._sinv[s]
		if _plan.edge_cls[_plan.seg_edge[s]] == Island.PIER and t != clampf(t, 0.0, 1.0):
			continue # its planks have a straight end
		if _plan._sflat[s] != 0 and _plan.past_end(s, w.x, w.z) > 0.0:
			continue # nor has a side street a round one
		t = clampf(t, 0.0, 1.0)
		var over := w.y - _plan._sy[s] - _plan._sdy[s] * t
		if over > -0.03 and over < 2.5 and Vector2(px - _plan._sdx[s] * t, pz - _plan._sdz[s] * t).length() < _plan._shalf[s] - 0.3:
			return true
	return false


## What the player asked for: no fog within a kilometre, on any setting.
func test_one_can_see_far() -> void:
	for p in 3:
		check(Settings.FOG_FROM[p] >= 1000.0 and Settings.VIEW[p] >= Settings.FOG_FROM[p] * 2.0 and Settings.MID[p] > Settings.NEAR[p], "%s: fog from %.0f m, sight %.0f m" % [Settings.PRESETS[p], Settings.FOG_FROM[p], Settings.VIEW[p]])


func test_graphics_settings() -> void:
	var was := ConfigFile.new()
	Settings.write_video(was)
	for p in 3:
		Settings.use_preset(p)
		check(Settings.preset_now() == p, "%s is itself" % Settings.PRESETS[p])
		check(Settings.occlusion == 0, "and has no ambient occlusion")
	Settings.shadows = 0
	check(Settings.preset_now() == 3, "with one thing changed it is none of them")
	Settings.occlusion = 2
	Settings.fps_limit = 144
	Settings.vsync = false
	Settings.scale = 0.67
	Settings.brush = 0
	Settings.real_trees = false
	Settings.real_cars = false
	Settings.real_people = false
	var kept := ConfigFile.new()
	Settings.write_video(kept)
	Settings.use_preset(1)
	check(Settings.brush == 1 and Settings.real_trees and Settings.real_cars and Settings.real_people, "a preset sets the bushes, the trees, the vehicles and the people as well")
	Settings.occlusion = 0
	Settings.fps_limit = 0
	Settings.vsync = true
	Settings.read_video(kept)
	check(Settings.view == 2 and Settings.brush == 0 and not Settings.real_trees and not Settings.real_cars and not Settings.real_people and Settings.shadows == 0 and Settings.occlusion == 2 and Settings.fps_limit == 144 and not Settings.vsync and is_equal_approx(Settings.scale, 0.67), "all of it is kept")
	# What 0.3 wrote down.
	var old := ConfigFile.new()
	old.set_value("video", "preset", 0)
	Settings.read_video(old)
	check(Settings.preset_now() == 0, "settings of an older version are taken over")
	old = ConfigFile.new()
	old.set_value("video", "trees", 2)
	Settings.read_video(old)
	check(Settings.brush == 2, "who had many trees gets many bushes")
	var odd := ConfigFile.new()
	odd.set_value("video", "fps_limit", 7)
	odd.set_value("video", "shadows", 99)
	odd.set_value("video", "scale", 0.01)
	odd.set_value("video", "smoothing", 77)
	Settings.read_video(odd)
	check(Settings.smoothing == Settings.FXAA and Settings.SMOOTHING[Settings.FXAA] == Viewport.MSAA_DISABLED, "FXAA is the last way to smooth edges, and does without the others")
	Settings.apply(self)
	check(Settings._over_it != null, "it goes over the picture")
	Settings.smoothing = 1
	Settings.apply(self)
	check(Settings._over_it == null, "and is gone with another setting")
	check(Settings.fps_limit == 0 and Settings.shadows == 2 and Settings.scale == 0.5, "nonsense in the file does no harm")
	Settings.read_video(was)
	# The page: one choice sets the others, and it fits the smallest window.
	var page := GraphicsPanel.new()
	page.theme = UiKit.theme()
	root.add_child(page)
	await process_frame
	var picks := page.find_children("*", "OptionButton", true, false)
	picks[0].item_selected.emit(2)
	check(Settings.preset_now() == 2 and picks[1].selected == 2 and picks[8].selected == 2, "high makes everything high")
	picks[8].item_selected.emit(0)
	check(Settings.shadows == 0 and picks[0].selected == 3, "and without shadows it says Custom")
	var size := page.get_combined_minimum_size()
	check(size.x <= 1240.0 and size.y <= 640.0, "it fits: %d x %d" % [size.x, size.y])
	page.queue_free()
	Settings.read_video(was)
	Settings.apply(self)
	await process_frame


func test_the_map_shows_the_way() -> void:
	var from := _plan.clinics[0]
	var to := _plan.spots[7]
	var line := Guide.find(_graph, from, INF, to).line
	check(line.size() > 3, "there is one")
	if line.size() > 3:
		check(line[0].distance_to(Vector2(from.x, from.z)) < 60.0 and line[-1].distance_to(Vector2(to.x, to.z)) < 60.0, "from here to there")
		var gap := 0.0
		for k in line.size() - 1:
			gap = maxf(gap, line[k].distance_to(line[k + 1]))
		check(gap < 260.0, "without a jump: %.0f m" % gap)


func test_a_mark_on_the_map_leads_there() -> void:
	var guide := Guide.new(_graph)
	var from := _plan.clinics[0]
	var to := _plan.stations[3]
	check(not guide.follow(from, INF, false, Vector3.ZERO, 0.5) and guide.to_mark.line.is_empty(), "no mark, no way")
	guide.set_mark(to.x, to.z)
	check(guide.marked and absf(guide.mark.y - _plan.ground(to.x, to.z).x) < 60.0, "there it is")
	for k in 4:
		guide.follow(from, INF, false, Vector3.ZERO, 0.5)
	check(guide.to_mark.line.size() > 3 and guide.to_mark.length() > Vector2(from.x - to.x, from.z - to.z).length() * 0.9, "%.0f m by road" % guide.to_mark.length())
	check(not guide.follow(from, INF, false, Vector3.ZERO, 0.5) and guide.marked, "it stays while one is on the way")
	check(guide.follow(guide.mark, INF, false, Vector3.ZERO, 0.5) and not guide.marked, "and goes when one is there")


## A mark on a player goes wherever they go, and is never done with.
func test_a_mark_that_follows_somebody() -> void:
	var guide := Guide.new(_graph)
	var from := _plan.clinics[0]
	guide.go_after(7, _plan.stations[3])
	check(guide.marked and guide.after == 7, "after somebody")
	for k in 4:
		guide.follow(from, INF, false, Vector3.ZERO, 0.5)
	var end: Vector2 = guide.to_mark.line[-1]
	guide.moved(_plan.stations[0])
	for k in 4:
		guide.follow(from, INF, false, Vector3.ZERO, 0.5)
	check(guide.to_mark.line[-1].distance_to(end) > 100.0, "they are somewhere else, and so is the end of the way")
	check(not guide.follow(guide.mark, INF, false, Vector3.ZERO, 0.5) and guide.marked and guide.after == 7, "beside them it stays on")
	guide.set_mark(from.x, from.z)
	check(guide.after == 0, "a place on the map is a place again")
	guide.go_after(7, _plan.stations[3])
	guide.clear_mark()
	check(not guide.marked and guide.after == 0, "and it can be taken away")


## In a plane the way is a straight line, and on a boat it is over water, however far round.
func test_planes_and_boats_have_their_own_way() -> void:
	var guide := Guide.new(_graph)
	var from := Vector3(-3000, 300, 2500)
	guide.set_mark(2950, -520)
	guide.follow(from, 0.0, false, Vector3.ZERO, 0.1, Guide.AIR)
	check(guide.to_mark.line.size() == 2 and absf(guide.to_mark.length() - Vector2(from.x - 2950, from.z + 520).length()) < 0.5, "straight there")
	check(guide.follow(Vector3(2950, 900, -400), 0.0, false, Vector3.ZERO, 0.1, Guide.AIR) and not guide.marked, "and flying over it is enough")
	check(Guide.degrees(Vector2(0, -1)) == 360 and Guide.degrees(Vector2(1, 0)) == 90 and Guide.degrees(Vector2(0, 1)) == 180 and Guide.degrees(Vector2(-1, 0)) == 270, "north, east, south and west")
	check(_plan.sea.size() > 3000 and _plan.sea.size() < 30000, "%d squares of water" % _plan.sea.size())
	var most := 0
	for t: Array in [[0, Vector2(4700, 200)], [40, Vector2(-770, 1750)], [90, Vector2(500, -4300)], [140, Vector2(-4900, -500)], [200, Vector2(0, 0)]]:
		var b := _plan.berths[t[0] % _plan.berths.size()]
		var began := Time.get_ticks_msec()
		var line := SeaWay.find(_plan, Vector2(b.x, b.y), t[1])
		most = maxi(most, Time.get_ticks_msec() - began)
		check(line.size() > 1, "there is a way from berth %d" % t[0])
		if line.size() < 2:
			continue
		var dry := 0
		for k in range(1, line.size() - 1): # from the berth itself to open water there may be a dock
			for s in int(line[k].distance_to(line[k + 1]) / 4.0):
				var p := line[k].move_toward(line[k + 1], s * 4.0)
				dry += int(_plan.land_y(p.x, p.y) > Island.WATER_Y - 0.4)
		check(dry == 0, "%d corners from berth %d to %s, %d times over land" % [line.size(), t[0], line[-1].round(), dry])
		check(line[-1].distance_to(t[1]) < 12.0 or _plan.look(t[1].x, t[1].y).y != Island.WATER, "and it ends there")
	check(most < 1500, "it takes %d ms at the most" % most)
	# The same by the guide, which has it looked for while the game goes on.
	guide.set_mark(-770, 1750)
	var at := Vector3(-1300, Island.WATER_Y, 4040)
	for k in 200:
		guide.follow(at, 0.0, false, Vector3.ZERO, 0.05, Guide.SEA)
		if guide.to_mark.line.size() > 1:
			break
		OS.delay_msec(10)
	check(guide.to_mark.line.size() > 3 and guide.to_mark.line[0].distance_to(Vector2(at.x, at.z)) < 0.1 and guide.to_mark.length() > 2300.0, "round the quay and up the canal: %.0f m" % guide.to_mark.length())
	guide.follow(at, INF, false, Vector3.ZERO, 0.1, Guide.ROAD)
	guide.follow(at, INF, false, Vector3.ZERO, 0.7, Guide.ROAD)
	check(guide.to_mark.bends.size() > 0 or guide.to_mark.line.size() > 5, "back on land it goes by road")


## The sea ends where the land begins, and no land goes on beneath it: from far up nobody
## could tell which of two things so close together is on top.
func test_no_land_lies_under_the_sea() -> void:
	WorldView.prepare()
	var n := int(Island.HALF * 2.0 / TileBuilder.SIZE[TileBuilder.FAR])
	var under := 0
	var land := 0
	for key: Vector3i in [Vector3i(0, n / 2, TileBuilder.FAR), Vector3i(n / 2, n - 1, TileBuilder.FAR), Vector3i(n / 2 - 1, n - 2, TileBuilder.FAR), Vector3i(n - 1, n / 3, TileBuilder.FAR), Vector3i(n - 2, n / 2, TileBuilder.FAR)]:
		var b := TileBuilder.build(key)
		if b.far_ground.is_empty():
			continue
		for v: Vector3 in b.far_ground[Mesh.ARRAY_VERTEX]:
			land += 1
			under += int(v.y < Island.WATER_Y - 0.01)
	check(land > 200 and under == 0, "%d of %d corners lie under water" % [under, land])
	var k := MeshKit.new()
	k.quad(Vector3(0, -2, 0), Vector3(4, -2, 0), Vector3(4, 2, 0), Vector3(0, 2, 0), Color.WHITE)
	k.cut_below(0.0)
	var area := 0.0
	for t in range(0, k.idx.size(), 3):
		area += (k.v[k.idx[t + 1]] - k.v[k.idx[t]]).cross(k.v[k.idx[t + 2]] - k.v[k.idx[t]]).length() * 0.5
		for c in 3:
			check(k.v[k.idx[t + c]].y > -0.001 and k.n[k.idx[t + c]].length() > 0.9, "what is left is above the water")
	check(absf(area - 8.0) < 0.01, "and it is half of it: %.2f" % area)


## Freeways are lit where there is a town around them, and dark out in the country.
func test_freeways_are_lit_in_town() -> void:
	var st := Streets.get_it()
	var lit := 0
	var alone := 0
	var dark := 0
	for e in _plan.edge_a.size():
		if _plan.edge_cls[e] != Island.HIGHWAY:
			continue
		var lamps := st.lamps_of(e)
		lit += lamps.size()
		for l: Array in lamps:
			alone += int(not st.in_town(l[0]))
		if lamps.is_empty():
			dark += _plan.pt_x.slice(_plan.edge_first[e], _plan.edge_first[e + 1]).size()
	check(lit > 200 and dark > 200 and alone < lit / 30, "%d lamps on freeways, %d of them just out of town, and %d places without" % [lit, alone, dark])


## How steep the streets of a district are: [their length, how much of it is steeper than 3 %, the worst].
func _steep(name: String) -> Vector3:
	var sum := Vector3.ZERO
	var centre := Vector2.INF
	for n in _plan.names:
		if n[0] == name:
			centre = Vector2(n[1], n[2])
	for e in _plan.edge_a.size():
		if _plan.edge_cls[e] != Island.STREET and _plan.edge_cls[e] != Island.AVENUE:
			continue
		for p in range(_plan.edge_first[e], _plan.edge_first[e + 1] - 1):
			if Vector2(_plan.pt_x[p], _plan.pt_z[p]).distance_to(centre) > 420.0:
				continue
			var l := Vector2(_plan.pt_x[p + 1] - _plan.pt_x[p], _plan.pt_z[p + 1] - _plan.pt_z[p]).length()
			var g := absf(_plan.pt_y[p + 1] - _plan.pt_y[p]) / maxf(l, 1.0)
			sum += Vector3(l, l if g > 0.03 else 0.0, 0.0)
			sum.z = maxf(sum.z, g)
	return sum


func test_the_city_is_level() -> void:
	for name: String in ["Merchant Square", "Glasshouse", "Lantern Hill", "Tallmast", "Milliner's", "Old Harbor", "Orchard Park", "Linden", "Quayside", "Promenade"]:
		var s := _steep(name)
		check(s.x > 1500.0 and s.y < s.x * 0.02 and s.z < 0.061, "%s: %.1f km of streets, %.0f m of them steeper than 3 %%, at most %.1f %%" % [name, s.x * 0.001, s.y, s.z * 100.0])


# ------------------------------------------------------------ stores and diners

func test_stores_stand_on_level_ground() -> void:
	var by := {}
	for r in _plan.room_ob.size():
		var o := _plan.room_ob[r]
		var style := _plan.ob_look[o] & 15
		by[style] = by.get(style, 0) + 1
		var deep := 24.0 if style == Rooms.PETROL else 6.0
		var least := 1e9
		var most := -1e9
		for x: float in [-0.9, 0.0, 0.9]:
			for z: float in [-deep, -deep * 0.5, -1.0]:
				var p := _plan.in_room(r, Vector3(x * _plan.ob_hx[o], 0.0, -_plan.ob_hz[o] + z))
				var y := _plan.ground(p.x, p.z, _plan.room_y[r] + 0.3).x
				least = minf(least, y)
				most = maxf(most, y)
		check(most - least < 0.4 and absf(most - _plan.room_y[r]) < 0.35, "the ground before %d is level: %.2f to %.2f, the floor at %.2f" % [r, least, most, _plan.room_y[r]])
	check(by.get(Rooms.PETROL, 0) >= 12 and by.get(Rooms.DINER, 0) >= 9 and by.get(Rooms.BURGERS, 0) >= 9 and by.get(Rooms.CLOTHES, 0) >= 9 and by.get(Rooms.HAIR, 0) >= 9, "there are enough of each: %s" % by)
	var stores: int = _plan.room_ob.size() - by.get(Rooms.POLICE, 0) - by.get(Rooms.GARAGE, 0) - by.get(Rooms.MODS, 0)
	check(by.get(Rooms.MODS, 0) >= 8 and by.get(Rooms.MODS, 0) <= 12, "%d mod shops" % by.get(Rooms.MODS, 0))
	check(stores <= 80 and by.get(Rooms.GARAGE, 0) <= 12 and _plan.clinics.size() <= 18 and _plan.stations.size() <= 16, "and not so many that they clutter the map: %d stores, %d garages, %d hospitals, %d police stations" % [stores, by.get(Rooms.GARAGE, 0), _plan.clinics.size(), _plan.stations.size()])
	for a in _plan.room_ob.size():
		for b in a:
			var p := _plan.room_ob[a]
			var q := _plan.room_ob[b]
			var off := Vector2(_plan.ob_x[p] - _plan.ob_x[q], _plan.ob_z[p] - _plan.ob_z[q]).length()
			var least := 400.0 if _plan.ob_look[p] & 15 == _plan.ob_look[q] & 15 else 45.0 if _plan.ob_look[p] & 15 in Stores.DESKS or _plan.ob_look[q] & 15 in Stores.DESKS else 150.0
			check(off > least, "stores %d and %d are %.0f m apart" % [a, b, off])


var _stood := Vector3.ZERO ## where the last walk ended


## Walks the way officers do. How long it takes, or 30.
func _walk(from: Vector3, to: Vector3, odd: bool) -> float:
	var st := ActorState.new()
	st.pos = from
	var t := 0.0
	while t < 30.0 and Vector2(st.pos.x - to.x, st.pos.z - to.z).length() > 1.6:
		var d := Police.by_the_door(_plan, st.pos, to) - st.pos
		var cmd := InputCmd.new()
		cmd.yaw = atan2(-d.x, -d.z)
		cmd.move_y = 127
		cmd.buttons = InputCmd.SPRINT
		if st.vel.length() < 1.0 and t > 0.3:
			cmd.buttons |= InputCmd.JUMP
			cmd.move_x = 70 if odd else -70
		cmd.quantize()
		FootMotor.step(st, cmd, _plan, DT)
		t += DT
	for k in 60:
		FootMotor.step(st, InputCmd.new(), _plan, DT)
	_stood = st.pos
	return t


func test_one_can_walk_into_every_store() -> void:
	var tried := 0
	var blocked := 0
	for r in _plan.room_ob.size():
		var door := _plan.room_door(r)
		var till := _plan.room_plan(r).till
		var inside := _plan.in_room(r, Vector3(till.x, 0.0, till.y))
		check(_walk(door[0], inside, r % 2 == 0) < 9.0, "in by the door of %d, to the till" % r)
		check(absf(_stood.y - _plan.room_y[r]) < 0.05, "and one stands on its floor: %.2f m off" % (_stood.y - _plan.room_y[r]))
		check(_plan.room_at(inside) == r and _plan.room_at(door[0]) == -1, "one knows whether one is in it")
		if r % 6 == 0:
			var behind := _plan.in_room(r, Vector3(1.0, 0.0, _plan.ob_hz[_plan.room_ob[r]] + 2.0))
			tried += 1
			if not Rooms.in_town(_plan.ob_look[_plan.room_ob[r]]): # those stand in a row with their neighbors
				tried += 1
				blocked += int(_walk(behind, inside, r % 4 == 0) > 20.0)
			blocked += int(_walk(inside, door[0] + (door[0] - door[1]) * 3.0, r % 4 == 0) > 12.0)
	check(blocked <= tried / 15, "officers come round from behind and out again: %d of %d do not" % [blocked, tried])


func test_all_places_can_be_walked_to() -> void:
	for list: PackedVector3Array in [_plan.spots, _plan.clinics, _plan.stations, _plan.quay_spots]:
		for p in list:
			check(_walk_to_road(p), "from %s one gets to a road" % p)


func _walk_to_road(p: Vector3) -> bool:
	var seen := {Vector2i.ZERO: true}
	var edge: Array[Vector2i] = [Vector2i.ZERO]
	var k := 0
	while k < edge.size() and k < 20000:
		var c := edge[k]
		k += 1
		var here := _plan.ground(p.x + c.x * 0.5, p.z + c.y * 0.5, p.y + 3.0)
		if here.y == Island.ROAD or here.y == Island.DIRT and _plan.road_at(p.x + c.x * 0.5, p.z + c.y * 0.5) >= 0:
			return true
		for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n := c + d
			var x := p.x + n.x * 0.5
			var z := p.z + n.y * 0.5
			var g := _plan.ground(x, z, here.x + 1.0)
			if not seen.has(n) and g.y != Island.WATER and absf(g.x - here.x) < 0.6 and _plan.push_out(x, z, 0.34, g.x + 0.5, g.x + 1.78).distance_to(Vector2(x, z)) < 0.05:
				seen[n] = true
				edge.append(n)
	return false


# ------------------------------------------------------------ moving

func _any_cmd(rng: RandomNumberGenerator, was: InputCmd) -> InputCmd:
	var c := InputCmd.new()
	c.seq = was.seq + 1
	c.yaw = was.yaw + rng.randf_range(-0.1, 0.1)
	c.pitch = rng.randf_range(-0.5, 0.5)
	c.move_x = was.move_x if rng.randf() < 0.95 else rng.randi_range(-127, 127)
	c.move_y = was.move_y if rng.randf() < 0.95 else rng.randi_range(-60, 127)
	c.lean = was.lean if rng.randf() < 0.95 else rng.randi_range(-127, 127)
	c.buttons = was.buttons if rng.randf() < 0.9 else rng.randi() & (InputCmd.JUMP | InputCmd.SPRINT | InputCmd.FIRE | InputCmd.AIM | InputCmd.RELOAD)
	c.quantize()
	return c


## What prediction stands on: from what goes over the wire, the same commands lead
## to exactly the same place.
func test_replay_is_exact() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for run in 12:
		var st := ActorState.new()
		st.owned = 15
		st.pos = _plan.spots[run * 3]
		var car: CarState = null
		if run % 2 == 1:
			car = CarState.new()
			car.model = run % CarDB.COUNT
			car.pos = st.pos
			st.car = 9
		st.snap()
		var cmds: Array[InputCmd] = []
		var c := InputCmd.new()
		for k in 600:
			c = _any_cmd(rng, c)
			var w := StreamPeerBuffer.new()
			c.write(w)
			w.seek(0)
			cmds.append(InputCmd.read(w, c.seq))
		var mid: ActorState
		var mid_car: CarState = null
		for k in 600:
			if k == 300:
				var w := StreamPeerBuffer.new()
				st.write(w)
				w.seek(0)
				mid = ActorState.read(w)
				if car != null:
					w = StreamPeerBuffer.new()
					car.write(w)
					w.seek(0)
					mid_car = CarState.read(w)
			PlayerSim.step(st, car, cmds[k], _plan, DT)
		for k in range(300, 600):
			PlayerSim.step(mid, mid_car, cmds[k], _plan, DT)
		check(mid.pos == st.pos and mid.vel == st.vel and mid.mag == st.mag and mid.cooldown == st.cooldown, "run %d on foot: %s and %s" % [run, st.pos, mid.pos])
		if car != null:
			check(mid_car.pos == car.pos and mid_car.vel == car.vel and mid_car.rot == car.rot and mid_car.turn == car.turn and mid_car.steer == car.steer, "run %d driving: %s and %s" % [run, car.pos, mid_car.pos])


## A server and a client do not know of cars in the same order.
func test_between_two_cars() -> void:
	var at := _road()
	var ends: Array[Vector3] = []
	for order in 2:
		var cars: Array[CarState] = []
		for k in 2:
			var c := CarState.new()
			c.model = CarDB.DRAY
			c.pos = at + Vector3(2.3 if k == order else 0.0, 0, 0)
			cars.append(c)
		var st := ActorState.new()
		st.pos = at + Vector3(1.1, 0, 2.2)
		var cmd := InputCmd.new()
		cmd.move_y = 127
		for k in 90:
			PlayerSim.step(st, null, cmd, _plan, DT, cars)
		ends.append(st.pos)
	check(ends[0] == ends[1], "wedged in the same place, whichever car comes first: %s and %s" % ends)


## Under the deck of a house by the beach: a jump ends at it, and not inside the house.
func test_decks_stop_a_jump() -> void:
	var tried := 0
	var through := 0
	for o in _plan.ob_kind.size():
		if _plan.ob_kind[o] != Island.OB_HOUSE or _plan.ob_look[o] & 15 != HouseKit.STILTS or _plan.ob_look[o] & HouseKit.PART != 0 or tried >= 40:
			continue
		var at := FrontWalk.before(_plan, o).place(0.0, -_plan.ob_hz[o] - 0.8)
		var over := _plan.bottom_over(at.x, at.y, 0.2, _plan.ob_y0[o] + 2.0)
		if over > _plan.ob_y1[o]:
			continue
		tried += 1
		var st := ActorState.new()
		st.pos = Vector3(at.x, _plan.ground(at.x, at.y, over - 0.5).x, at.y)
		st.grounded = true
		var cmd := InputCmd.new()
		for k in 60:
			cmd.buttons = InputCmd.JUMP if k == 3 else 0
			FootMotor.step(st, cmd, _plan, DT)
			through += int(st.pos.y + FootMotor.HEIGHT > over + 0.01 or Vector2(st.pos.x, st.pos.z).distance_to(at) > 0.4)
	check(tried > 20 and through == 0, "under %d decks, %d ticks somewhere else" % [tried, through])


func test_nobody_walks_through_walls() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 8
	var inside := 0
	var under := 0
	for run in 10:
		var st := ActorState.new()
		st.pos = _plan.spots[run * 5]
		var c := InputCmd.new()
		for k in 1500:
			c = _any_cmd(rng, c)
			c.move_y = 127
			c.buttons &= ~(InputCmd.AIM | InputCmd.FIRE)
			FootMotor.step(st, c, _plan, DT)
			inside += int(_plan.push_out(st.pos.x, st.pos.z, 0.1, st.pos.y + 0.6, st.pos.y + 1.7).distance_to(Vector2(st.pos.x, st.pos.z)) > 0.05)
			under += int(st.pos.y < _plan.ground(st.pos.x, st.pos.z, st.pos.y + 1.0).x - 0.8)
	check(inside < 3, "%d ticks inside something" % inside) # between two steps it can take one more to get out
	check(under == 0, "%d ticks below the ground" % under)


## A level place without end, to measure cars on.
class Plain extends Island:
	func _init() -> void:
		super({})
	func _index_roads() -> void:
		pass
	func look(_x: float, _z: float, _y := 1e9, _bare := false) -> Vector3:
		return Vector3(5.0, ROAD, 0.0)
	func push_out(x: float, z: float, _r: float, _lo: float, _hi: float, _in_sim := true) -> Vector2:
		return Vector2(x, z)


var _plain: Plain = null


func _on_plain(model: int, speed := 0.0) -> CarState:
	if _plain == null:
		_plain = Plain.new()
	var c := CarState.new()
	c.model = model
	CarMotor.put(c, _plain, Vector3(0, 5.0, 0), 0.0)
	c.vel = Vector3(0, 0, -speed)
	return c


func _drive(c: CarState, seconds: float, stick := 0.0, gas := 0.0, hand := false) -> void:
	var cmd := InputCmd.new()
	cmd.move_x = roundi(stick * 127.0)
	cmd.move_y = roundi(gas * 127.0)
	cmd.buttons = InputCmd.JUMP if hand else 0
	for k in roundi(seconds * 60.0):
		CarMotor.step(c, cmd, _plain, DT)
		c.snap()


## The angle between where a car points and where it goes, in degrees.
func _slip(c: CarState) -> float:
	var fwd := c.forward()
	return absf(rad_to_deg(atan2(c.vel.x * -fwd.z + c.vel.z * fwd.x, c.vel.dot(fwd))))


func _lean_of(c: CarState) -> float:
	return rad_to_deg(asin(clampf(absf(c.right_up()), 0.0, 1.0)))


func test_the_front_wheels_steer() -> void:
	for m in CarDB.COUNT:
		var c := _on_plain(m)
		_drive(c, 1.0, 1.0)
		check(c.steer > 0.99 and absf(c.yaw) < 0.01 and c.pos.length() < 5.05, "%s: standing, the stick turns the wheels and not the car: %.2f, %.3f" % [CarDB.NAMES[m], c.steer, c.yaw])
		# Rolling slowly it follows where they point, on the circle that follows from
		# their angle and how far apart the axles are.
		c = _on_plain(m, 3.5)
		_drive(c, 1.0, 1.0, 0.15)
		var circle := Vector2(c.vel.x, c.vel.z).length() / maxf(absf(c.turn.y), 0.001)
		var meant := Vector2(CarDB.BASE[m] / tan(CarMotor.LOCK), CarDB.BASE[m] * 0.5).length()
		check(c.turn.y < 0.0 and circle > meant * 0.95 and circle < meant * 1.12, "%s turns on a circle of %.1f m, by its wheels %.1f" % [CarDB.NAMES[m], circle, meant])
		# And in a street it still nearly does, with the wheel all the way over.
		for speed: float in [10.0, 15.0]:
			c = _on_plain(m, speed)
			_drive(c, 1.2, 1.0, 0.3)
			circle = Vector2(c.vel.x, c.vel.z).length() / maxf(absf(c.turn.y), 0.001)
			meant = Vector2(CarDB.BASE[m] / tan(c.steer * CarMotor.LOCK), CarDB.BASE[m] * 0.5).length()
			check(circle > meant * 0.85 and circle < meant * 1.35, "%s at %.0f mph: a circle of %.1f m, by its wheels %.1f" % [CarDB.NAMES[m], speed * 2.237, circle, meant])


func test_tyres_hold_well() -> void:
	for m in CarDB.COUNT:
		var called := CarDB.NAMES[m]
		var tall := CarDB.CENTRE[m] > 0.9
		var c := _on_plain(m, 20.0)
		_drive(c, 1.6, 1.0 if not tall else 0.6, 0.5)
		var g := absf(c.turn.y) * c.vel.length() / 9.81
		check(g > CarDB.GRIP[m] * (0.75 if not tall else 0.45) and g > 0.6, "%s turns with %.2f g at 45 mph" % [called, g])
		check(_slip(c) < 9.0 and not c.tipped(), "%s goes where it points: %.0f degrees off" % [called, _slip(c)])
		check(c.vel.length() / absf(c.turn.y) < (30.5 if CarDB.MASS[m] < 2.5 else 36.0), "%s gets round a bend of %.0f m at 45 mph" % [called, c.vel.length() / absf(c.turn.y)])
		_drive(c, 1.2, 0.0, 0.3)
		check(absf(c.turn.y) < 0.05 and _slip(c) < 1.0, "%s goes straight when the stick is let go" % called)
		c = _on_plain(m, 26.8)
		var from := c.pos
		_drive(c, 4.0, 0.0, -1.0)
		c.vel = Vector3.ZERO if c.vel.length() < 9.1 else c.vel # by then it goes back
		_drive(c, 0.1)
		check(c.pos.distance_to(from) < 45.0, "%s stops from 60 mph in %.0f m" % [called, c.pos.distance_to(from)])


## Only the strongest cars with the fewest electronics spin their wheels when the light turns green.
func test_everyday_cars_do_not_squeal() -> void:
	for m in CarDB.COUNT:
		var strong: bool = m in [CarDB.KESTREL, CarDB.SKIFF, CarDB.TERN]
		var squeals := 0
		var c := _on_plain(m)
		for k in 240:
			_drive(c, DT, 0.0, 1.0)
			squeals += int(c.slides)
		check(squeals == 0 or strong and squeals < 45, "%s: %d ticks of squealing off the line" % [CarDB.NAMES[m], squeals])
		if strong:
			continue
		# Nor when one just turns into another street.
		squeals = 0
		c = _on_plain(m, 7.0)
		for k in 90:
			_drive(c, DT, 0.7, 0.4)
			squeals += int(c.slides)
		check(squeals < 10, "%s: %d ticks of it round a corner" % [CarDB.NAMES[m], squeals])


## The higher the weight, the more it leans, and the highest of all fall over.
func test_weight_leans_and_tips() -> void:
	var leans := {}
	for m in CarDB.COUNT:
		var c := _on_plain(m, 20.0)
		_drive(c, 0.8, 1.0, 0.3)
		leans[m] = _lean_of(c)
	check(leans[CarDB.SKIFF] < leans[CarDB.HERON] and leans[CarDB.HERON] < leans[CarDB.MORAINE], "a sports car leans less than a sedan, that less than an SUV: %.1f, %.1f, %.1f degrees" % [leans[CarDB.SKIFF], leans[CarDB.HERON], leans[CarDB.MORAINE]])
	for m: int in [CarDB.PLOVER, CarDB.HERON, CarDB.SKIFF, CarDB.POLICE, CarDB.KESTREL, CarDB.MORAINE]:
		var c := _on_plain(m, 28.0)
		_drive(c, 0.7, -1.0, 0.5)
		_drive(c, 3.0, 1.0, 0.5)
		check(not c.tipped(), "%s does not fall over on a level road" % CarDB.NAMES[m])
	var c := _on_plain(CarDB.BARROW, 24.0)
	_drive(c, 0.8, -1.0, 0.5)
	_drive(c, 2.5, 1.0, 0.5)
	check(c.tipped(), "a truck that is thrown about does")
	c = _on_plain(CarDB.BARROW, 24.0)
	_drive(c, 4.0, 0.4, 0.5)
	check(not c.tipped() and absf(c.yaw) > 0.5, "and one that is driven with care does not")


func test_the_handbrake_brings_the_tail_round() -> void:
	for m: int in [CarDB.PLOVER, CarDB.HERON, CarDB.SKIFF, CarDB.POLICE, CarDB.KESTREL]:
		var c := _on_plain(m, 20.0)
		_drive(c, 0.7, 1.0)
		var without := _slip(c)
		c = _on_plain(m, 20.0)
		_drive(c, 0.7, 1.0, 0.0, true)
		check(_slip(c) > 6.0 and _slip(c) < 17.0 and _slip(c) > without * 3.0 and c.slides, "%s slides, but not far: %.0f degrees, %.0f without" % [CarDB.NAMES[m], _slip(c), without])
	# Let go of soon enough, it catches itself.
	var c := _on_plain(CarDB.HERON, 20.0)
	_drive(c, 0.4, 1.0, 0.0, true)
	_drive(c, 1.5)
	check(_slip(c) < 2.0 and c.vel.length() > 8.0, "and catches itself: %.0f degrees" % _slip(c))


func test_the_handbrake_does_not_spin_a_fast_car() -> void:
	for m in CarDB.COUNT:
		if m == CarDB.BARROW:
			continue # a tall truck is for slower corners
		for speed: float in [30.0, 40.0]:
			var c := _on_plain(m, speed)
			var from := c.yaw
			_drive(c, 1.5, 0.0, 0.0, true)
			check(absf(angle_difference(from, c.yaw)) < 0.05 and _slip(c) < 3.0, "%s at %.0f mph: straight on it stays straight, %.1f degrees" % [CarDB.NAMES[m], speed * 2.237, _slip(c)])
			for gas: float in [0.0, 1.0]:
				c = _on_plain(m, speed)
				var worst := 0.0
				for k in 72: # more than a second of handbrake with the wheel all the way over
					_drive(c, DT, 1.0, gas, true)
					worst = maxf(worst, _slip(c))
				_drive(c, 1.8, 0.0, gas)
				check(worst < 28.0 and _slip(c) < 8.0, "%s at %.0f mph%s: it slides %.0f degrees and catches itself, %.1f left" % [CarDB.NAMES[m], speed * 2.237, " on the gas" if gas > 0.0 else "", worst, _slip(c)])


## On a highway it is first of all a brake.
func test_the_handbrake_stops_a_car() -> void:
	for m in CarDB.COUNT:
		var c := _on_plain(m, 30.0)
		var from := c.pos
		_drive(c, 9.0, 0.0, 0.0, true)
		check(c.vel.length() < 1.0 and c.pos.distance_to(from) < 105.0, "%s stops from 67 mph with the handbrake alone in %.0f m" % [CarDB.NAMES[m], c.pos.distance_to(from)])


func test_a_car_on_its_roof_can_be_rolled_back() -> void:
	for m in CarDB.COUNT:
		for lies: float in [100.0, 178.0, -95.0]:
			var c := _on_plain(m)
			c.lie(Quaternion(Vector3.FORWARD, deg_to_rad(lies)))
			c.pos.y += 2.6
			_drive(c, 5.0)
			# (A low one that is a little past its side falls back onto its wheels, and a Firetail turns in the air.)
			check((c.tipped() or lies < 120.0 or m == CarDB.FIRETAIL) and c.vel == Vector3.ZERO and c.turn == Vector3.ZERO, "%s lies still on its side or roof" % CarDB.NAMES[m])
			check(absf(CarMotor.foot(c).y - 5.0) < 0.35, "on the ground, not in it: %.2f" % (CarMotor.foot(c).y - 5.0))
			var k := 0
			while c.tipped() and k < 600:
				_drive(c, DT, 1.0)
				k += 1
			_drive(c, 3.0)
			check((c.rot * Vector3.UP).y > 0.99, "%s from %.0f degrees: the stick gets it back on its wheels, after %.1f s" % [CarDB.NAMES[m], lies, k * DT])
	var c := _on_plain(CarDB.POLICE)
	c.lie(Quaternion(Vector3.FORWARD, 1.7))
	c.pos.y += 1.0
	_drive(c, 3.0)
	var driver := Driver.new(_graph)
	for k in 600:
		if not c.tipped():
			break
		CarMotor.step(c, driver.drive(c, DT), _plain, DT)
		c.snap()
	check(not c.tipped(), "the police know that too")


## In the air the left stick tilts it, the way it is pushed.
func test_the_stick_tilts_a_car_in_the_air() -> void:
	for m in CarDB.COUNT:
		var called := CarDB.NAMES[m]
		for way: Vector2 in [Vector2(0, 1), Vector2(0, -1), Vector2(1, 0), Vector2(-1, 0), Vector2.ZERO]:
			var c := _on_plain(m, 25.0)
			c.pos.y += 4.0
			c.vel.y = 5.0
			c.grounded = false
			var cmd := InputCmd.new()
			cmd.move_x = roundi(way.x * 127.0)
			cmd.lean = roundi(way.y * 127.0)
			for k in 42:
				CarMotor.step(c, cmd, _plain, DT)
				c.snap()
			var nose := rad_to_deg(asin((c.rot * Vector3.FORWARD).y))
			var right := rad_to_deg(asin(c.right_up()))
			if way.y != 0.0:
				check(nose * way.y < -20.0 and nose * way.y > -75.0 and absf(right) < 1.0, "%s: stick %s, nose %.0f degrees" % [called, "ahead" if way.y > 0.0 else "back", nose])
			elif way.x != 0.0:
				check(right * way.x < -25.0 and right * way.x > -85.0 and absf(nose) < 1.0, "%s: stick to the %s, right side %.0f degrees" % [called, "right" if way.x > 0.0 else "left", right])
			else:
				check(absf(nose) < 1.0 and absf(right) < 1.0, "%s flies level when nobody touches the stick" % called)
			check(absf(c.vel.z + 25.0) < 1.0, "%s: and it flies on the same way" % called)
		# A kerb is no jump: steering stays steering.
		var c := _on_plain(m, 20.0)
		c.pos.y += 0.25
		_drive(c, 0.6, 1.0 if CarDB.CENTRE[m] < 0.9 else 0.5)
		check(absf(c.right_up()) < 0.3 and not c.tipped(), "%s: a hop does not roll it: %.2f" % [called, c.right_up()])


func test_the_heavy_one_wins() -> void:
	for pair: Array in [[CarDB.BARROW, CarDB.WREN], [CarDB.WREN, CarDB.BARROW]]:
		var a := _on_plain(pair[0], 15.0)
		var b := _on_plain(pair[1])
		b.pos.z = -(CarDB.HALF_LONG[pair[0]] + CarDB.HALF_LONG[pair[1]] - 0.1)
		var before := a.vel.z * CarDB.MASS[a.model]
		var into := CarMotor.collide(a, b)
		var after := a.vel.z * CarDB.MASS[a.model] + b.vel.z * CarDB.MASS[b.model]
		check(into > 14.0 and absf(after - before) < 0.01 * absf(before), "nothing is lost when %s runs into %s: %.1f and %.1f" % [CarDB.NAMES[a.model], CarDB.NAMES[b.model], before, after])
		if pair[0] == CarDB.BARROW:
			check(b.vel.length() > 14.0 and a.vel.length() > 10.0, "a truck pushes a small car away: %.1f, and goes on: %.1f" % [b.vel.length(), a.vel.length()])
		else:
			check(b.vel.length() < 4.0 and a.vel.z > -1.0, "a small car does little to a truck: %.1f" % b.vel.length())


## A car nobody sits in stays where it was left, on every hill there is a road on.
func test_parked_cars_do_not_creep() -> void:
	var steep := 0
	var idle := InputCmd.new()
	for e in range(0, _plan.edge_a.size(), 3):
		if _graph._long[e] < 40.0:
			continue
		var l: RoadGraph.Lane = _graph.lanes_of(e)[0]
		var s := l.length * 0.5
		if absf(l.place(s + 5.0).y - l.place(s - 5.0).y) < 1.1:
			continue
		steep += 1
		if steep > 12:
			break
		var c := CarState.new()
		c.model = steep % CarDB.COUNT
		CarMotor.put(c, _plan, l.place(s), l.heading(s))
		c.vel = Vector3(0.0, 0.0, 0.3)
		for k in 240:
			CarMotor.step(c, idle, _plan, DT)
			c.snap()
		check(c.vel == Vector3.ZERO and c.pos.distance_to(l.place(s)) < 0.6, "%s rests on a hill: %.2f m, %s" % [CarDB.NAMES[c.model], c.pos.distance_to(l.place(s)), c.vel])
	check(steep > 6, "there are hills to try it on: %d" % steep)


func test_how_a_car_lies_goes_over_the_wire() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 12
	var worst := 0.0
	for k in 400:
		var car := Car.new()
		car.st.model = k % CarDB.ALL
		car.st.power = rng.randf_range(-1.0, 1.0)
		car.st.lie(Quaternion(Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1)).normalized(), rng.randf_range(-PI, PI)))
		car.st.steer = rng.randf_range(-1.0, 1.0)
		var w := StreamPeerBuffer.new()
		car.pack(w)
		w.seek(0)
		var s := Remote.Sample.read(w, 1)
		check(s.lies and absf(s.steer - car.st.steer) < 0.01 and w.get_available_bytes() == 0, "all of it arrives")
		check(not CarDB.is_craft(car.st.model) or absf((s.glass - 128) / 100.0 - car.st.power) < 0.01, "and how hard the engine of a boat or a plane works")
		w = StreamPeerBuffer.new()
		car.st.write(w)
		w.seek(0)
		var c := CarState.read(w)
		check(c.model == car.st.model and not c.differs(car.st) and w.get_available_bytes() == 0, "and so does all that its driver is told")
		worst = maxf(worst, rad_to_deg(s.rot.angle_to(car.st.rot)))
	check(worst < 0.25, "the worst is %.2f degrees off" % worst)


func test_cars_find_their_way() -> void:
	var late := 0
	for n in 12:
		var from := _city_lane(n * 331 + 17)
		var car := CarState.new()
		car.model = n % CarDB.COUNT
		CarMotor.put(car, _plan, from.pts[2], from.heading(8.0))
		var driver := Driver.new(_graph)
		driver.goal = _near_spot(car.pos, 700.0 + n * 150.0)
		var ticks := 0
		while car.pos.distance_to(driver.goal) > 14.0 and ticks < 24000 and not car.dead:
			CarMotor.step(car, driver.drive(car, DT), _plan, DT)
			car.snap()
			ticks += 1
		late += int(ticks >= 24000 or car.dead)
	check(late == 0, "%d of 12 drives did not arrive" % late)


## The autopilot of a car, from one street to another and then straight on: it gets there on the
## road, does not hit anything and does not drive on when it is there.
func test_the_autopilot_drives() -> void:
	var none: Array[CarState] = []
	for n in 3:
		var from := _city_lane(n * 517 + 40)
		var to := _city_lane(n * 811 + 900)
		var goal := to.place(to.length * 0.5)
		var car := CarState.new()
		car.model = [1, 6, 9][n]
		CarMotor.put(car, _plan, from.place(8.0), from.heading(8.0))
		check(Cruise.bars(car) == "", "there is one")
		var it := Cruise.new(_graph)
		it.begin(car)
		var t := 0
		var bumps := 0
		var out := 0.0
		while t < 60 * 900 and (it.over == "" or car.vel.length() > 0.3):
			CarMotor.step(car, it.step(car, DT, t, true, goal, PackedVector2Array(), false, none, PackedVector3Array()), _plan, DT)
			car.snap()
			t += 1
			bumps += int(car.bump > 1.0)
			if t % 30 == 0:
				out = maxf(out, _graph.road_near(car.pos)[2])
		check(it.over == "You are there." and Vector2(car.pos.x - goal.x, car.pos.z - goal.z).length() < 30.0, "%s, %.0f m from it after %d s" % [it.over, car.pos.distance_to(goal), t / 60])
		check(bumps < 3 and out < 16.0, "on the road: %d bumps, %.1f m from the middle at most" % [bumps, out])
	# Without a waypoint it goes on along the road, and stops for whoever stands on it.
	var lane := _city_lane(300)
	var car := CarState.new()
	car.model = 1
	CarMotor.put(car, _plan, lane.place(8.0), lane.heading(8.0))
	var it := Cruise.new(_graph)
	it.begin(car)
	var out := 0.0
	var began := car.pos
	for t in 60 * 40:
		CarMotor.step(car, it.step(car, DT, t, false, Vector3.ZERO, PackedVector2Array(), false, none, PackedVector3Array()), _plan, DT)
		car.snap()
		out = maxf(out, _graph.road_near(car.pos)[2]) if t % 30 == 0 else out
	check(car.pos.distance_to(began) > 150.0 and out < 14.0, "straight on for %.0f m, %.1f m from the middle at most" % [car.pos.distance_to(began), out])
	lane = _city_lane(300)
	CarMotor.put(car, _plan, lane.place(4.0), lane.heading(4.0))
	var who := PackedVector3Array([lane.place(44.0)])
	it = Cruise.new(_graph)
	it.begin(car)
	var left := -1.0
	var near := 1e9
	for t in 60 * 16:
		CarMotor.step(car, it.step(car, DT, t, false, Vector3.ZERO, PackedVector2Array(), false, none, who), _plan, DT)
		car.snap()
		var d := who[0] - car.pos
		if car.vel.length() < 0.05 and t > 60 and left < 0.0:
			left = d.dot(car.forward()) - CarDB.HALF_LONG[1]
		var off := Vector2(maxf(absf(d.dot(car.forward())) - CarDB.HALF_LONG[1], 0.0), maxf(absf(d.dot(car.forward().cross(Vector3.UP))) - CarDB.HALF_WIDE[1], 0.0))
		near = minf(near, off.length())
	check(left > 0.5 and left < 12.0, "it stops %.1f m before somebody who stands on the road" % left)
	check(near > 0.5, "and when they stay there it goes round them, %.1f m away" % near)


## Straight on is the same road, as far as there is one.
func test_straight_on() -> void:
	var back := 0
	var gaps := 0
	var long := 0
	for n in 60:
		var e := (n * 977 + 13) % _plan.edge_a.size()
		if _plan.edge_cls[e] == Island.PIER or _plan.edge_cls[e] == Island.RAMP:
			continue
		var steps := _graph.straight_on(e * 2, 1500.0)
		long += int(steps.size() > 3)
		for k in range(1, steps.size()):
			var n0 := _graph.node_to(steps[k - 1])
			var before := steps[k - 1] >> 1
			var next := steps[k] >> 1
			gaps += int(n0 not in [_plan.edge_a[next], _plan.edge_b[next]] or _graph.node_to(steps[k]) == n0 and _plan.edge_a[next] != _plan.edge_b[next])
			back += int(next == before or absf((-_graph.leaves(n0, before)).angle_to(_graph.leaves(n0, next))) > 2.0)
	check(gaps == 0 and back == 0 and long > 20, "%d gaps, %d turns back, %d of them go on for a while" % [gaps, back, long])


## And those of a boat, a plane and a helicopter.
func test_the_autopilot_sails_and_flies() -> void:
	var none: Array[CarState] = []
	var boat := CarState.new()
	boat.model = CraftDB.FIRST + 1
	var b := Vector2(-1300, 4040)
	BoatMotor.put(boat, _plan, Vector3(b.x, 0, b.y), 0.0)
	var goal := Vector2(-770, 1750)
	var line := SeaWay.find(_plan, b, goal)
	var it := Cruise.new(_graph)
	it.begin(boat)
	var t := 0
	while t < 60 * 600 and it.over == "":
		while line.size() > 2 and Vector2(boat.pos.x, boat.pos.z).distance_to(line[1]) < 25.0:
			line.remove_at(1)
		line[0] = Vector2(boat.pos.x, boat.pos.z)
		CarMotor.step(boat, it.step(boat, DT, t, true, Vector3(goal.x, 0, goal.y), line, false, none, PackedVector3Array()), _plan, DT)
		boat.snap()
		t += 1
	check(it.over == "You are there." and Vector2(boat.pos.x, boat.pos.z).distance_to(goal) < 60.0, "the boat goes up the canal: %s after %d s, %.0f m off" % [it.over, t / 60, Vector2(boat.pos.x, boat.pos.z).distance_to(goal)])
	# A plane, straight and level and then to a place behind it.
	var plane := CarState.new()
	plane.model = AirDB.FIRST
	check(Cruise.bars(plane) != "" or not plane.grounded, "on the ground there is none for a plane")
	plane.pos = Vector3(-1500, _plan.land_y(-1500, 3000) + 260.0, 3000)
	plane.face(0.4)
	plane.grounded = false
	plane.power = 0.7
	plane.vel = plane.forward() * AirDB.STALL[0] * 1.5
	it = Cruise.new(_graph)
	it.begin(plane)
	var high := plane.pos.y
	for k in 60 * 40:
		CarMotor.step(plane, it.step(plane, DT, k, false, Vector3.ZERO, PackedVector2Array(), false, none, PackedVector3Array()), _plan, DT)
		plane.snap()
	check(not plane.dead and absf(angle_difference(atan2(-plane.vel.x, -plane.vel.z), 0.4)) < 0.06 and plane.pos.y > high - 15.0 and absf(AirMotor.bank_of(Basis(plane.rot))) < 0.1, "it flies straight and level: %.1f degrees off, %.0f m higher" % [rad_to_deg(angle_difference(atan2(-plane.vel.x, -plane.vel.z), 0.4)), plane.pos.y - high])
	var there := Vector3(-1500, 0, 3600)
	var least := 1e9
	for k in 60 * 120:
		CarMotor.step(plane, it.step(plane, DT, k, true, there, PackedVector2Array(), false, none, PackedVector3Array()), _plan, DT)
		plane.snap()
		least = minf(least, Vector2(plane.pos.x - there.x, plane.pos.z - there.z).length())
	check(not plane.dead and least < 150.0, "and over the waypoint: %.0f m beside it" % least)
	var heli := CarState.new()
	heli.model = AirDB.FIRST + AirDB.PLANES
	heli.pos = Vector3(-1500, _plan.land_y(-1500, 3000) + 120.0, 3000)
	heli.face(0.0)
	heli.grounded = false
	heli.power = 0.7
	it = Cruise.new(_graph)
	it.begin(heli)
	there = Vector3(-900, _plan.ground(-900, 2600).x, 2600)
	var off := 0.0
	for k in 60 * 90:
		off = Vector2(heli.pos.x - there.x, heli.pos.z - there.z).length()
		CarMotor.step(heli, it.step(heli, DT, k, off > Guide.THERE[Guide.AIR] and it.over == "", there, PackedVector2Array(), false, none, PackedVector3Array()), _plan, DT)
		heli.snap()
	check(not heli.dead and not heli.grounded and heli.vel.length() < 1.5 and off < 170.0, "a helicopter stops there in the air: %.1f m/s, %.0f m off" % [heli.vel.length(), off])


## Some lane in the city that is long enough to do something on.
func _city_lane(n: int) -> RoadGraph.Lane:
	while true:
		var e := n % _plan.edge_a.size()
		n += 7
		if _plan.edge_cls[e] == Island.STREET and _graph._long[e] > 60.0 and _plan.edge_b[e] != _plan.edge_a[e]:
			return _graph.lanes_of(e)[0]
	return null


## The place for cargo that is about this far away.
func _near_spot(from: Vector3, off: float) -> Vector3:
	var best := _plan.spots[0]
	for p in _plan.spots:
		if absf(p.distance_to(from) - off) < absf(best.distance_to(from) - off):
			best = p
	return best


# ------------------------------------------------------------ a server without a network

class Visit:
	## A server and one player in it, who does what a test says.
	var game: GameServer
	var p: ServerPlayer
	var friends: Array[ServerPlayer] = [] ## who only look on
	var seq := 0

	func step(buttons := 0, ahead := 0, turn := 0, yaw := 0.0) -> void:
		var c := InputCmd.new()
		seq += 1
		c.seq = seq
		c.buttons = buttons
		c.move_y = ahead
		c.move_x = turn
		c.yaw = yaw
		c.render_tick = game.tick - 6
		c.quantize()
		p.inputs.append(c)
		for f in friends:
			var idle := InputCmd.new()
			idle.seq = seq
			idle.render_tick = c.render_tick
			f.inputs.append(idle)
		game.step()

	func wait(seconds: float) -> void:
		for k in int(seconds * NetConfig.TICK_RATE):
			step()

	func tap(button: int) -> void:
		step(button)
		step()

	func put(at: Vector3) -> void:
		p.body.st.pos = at
		p.body.st.vel = Vector3.ZERO
		p.body.pos = at
		wait(0.1)

	## At the counter, and whoever works there has come over.
	func at_till(kind: int, which := 0) -> void:
		put(game.plan.tills[kind][which])
		for k in 40:
			if game.crowd.serves(kind, p.body.pos):
				break
			wait(0.25)


func _server(police := false) -> GameServer:
	var game := GameServer.new()
	_port += 1
	game.port = _port
	game.with_police = police
	root.add_child(game)
	game.set_physics_process(false)
	return game


func _greet(game: GameServer, peer: int, name: String, token := "", build := "") -> ServerPlayer:
	game._greeting[peer] = 1 << 40
	var w := Protocol.writer(Protocol.C_HELLO)
	w.put_u16(NetConfig.PROTOCOL_VERSION)
	w.put_utf8_string(build if build != "" else BuildInfo.id())
	w.put_utf8_string(name)
	w.put_utf8_string(token)
	game._on_packet(peer, w.data_array)
	return game.players.get(peer)


func _visit(police := false, token := "") -> Visit:
	var v := Visit.new()
	v.game = _server(police)
	v.p = _greet(v.game, 11, "Tester", token)
	v.wait(3.5) # until nothing protects them any more
	return v


func _over(v: Visit) -> void:
	v.p = null
	v.friends.clear()
	v.game.queue_free()


## A car nobody uses, right next to the player.
func _give_car(v: Visit, model := 0) -> Car:
	var car := Car.new()
	car.mode = Car.LOOSE
	car.touched = true
	car.st.model = model
	car.st.pos = v.p.body.st.pos + Vector3(2.0, 0.0, 0.0)
	car.pos = car.st.pos
	car.left_at = v.game.tick
	v.game.loose.append(car)
	v.game.add(car)
	v.wait(0.1)
	return car


## Where one stands to get in by the door of that seat.
func _door(car: Car, seat: int) -> Vector3:
	var span := CarShape.door_of(car.st.model, seat)
	var side := 1.0 if seat % 2 == 1 else -1.0
	return CarMotor.foot(car.st) + Basis(Vector3.UP, car.st.yaw) * Vector3(side * (CarDB.HALF_WIDE[car.st.model] + 0.6), 0, (span.x + span.y) * 0.5)


## Somebody else on the same server, who does nothing by themselves.
func _another(v: Visit, peer: int, at: Vector3) -> ServerPlayer:
	var p := _greet(v.game, peer, "Friend %d" % peer)
	v.wait(0.1)
	p.body.st.pos = at
	p.body.pos = at
	p.protect_until = 0
	v.friends.append(p)
	return p


func test_cars_can_be_taken_and_left() -> void:
	var v := _visit()
	v.put(_road())
	var car := _give_car(v)
	var along := _city_lane(400).pts[4] - _road()
	car.st.face(atan2(-along.x, -along.z))
	v.wait(0.1)
	v.put(_door(car, 0))
	v.tap(InputCmd.USE)
	check(v.p.body.car == car and v.p.body.st.seat == 0, "F gets one in")
	var from := car.st.pos
	for k in int(GameServer.GET_IN * NetConfig.TICK_RATE) - 3:
		v.step(0, 127)
	check(car.st.pos.distance_to(from) < 0.05, "it stands until its driver has sat down")
	for k in 120:
		v.step(0, 127)
	check(car.st.pos.distance_to(from) > 8.0, "the car drives")
	check(v.p.body.pos.distance_to(car.st.pos) < 0.01, "whoever is in it comes along")
	v.tap(InputCmd.USE)
	check(v.p.body.car == car, "one does not jump out at speed")
	for k in 90:
		v.step(InputCmd.JUMP)
	v.tap(InputCmd.USE)
	check(v.p.body.car == null and car.riders[0] == null, "F gets one out again")
	check(v.p.body.pos.distance_to(car.st.pos) < 4.0, "next to the car")
	var stood := v.p.body.st.pos
	for k in 30:
		v.step(InputCmd.PICK * (WeaponDB.PISTOL + 1), 127)
	check(v.p.body.st.pos.distance_to(stood) < 0.8, "where one shuts the door before one walks off: %.2f m" % v.p.body.st.pos.distance_to(stood))
	check(v.p.body.st.slot == WeaponDB.PISTOL, "and can say what to have in hand: %d" % v.p.body.st.slot)
	for k in 60:
		v.step(0, 127)
	check(v.p.body.st.pos.distance_to(stood) > 2.0, "and then goes where one likes")
	_over(v)


func test_whoever_sits_in_a_car_gets_out_when_it_is_taken() -> void:
	var v := _visit()
	v.put(_road())
	for model: int in [1, 5, 0]:
		var car := _give_car(v, model)
		car.mode = Car.LANE
		car.driver_look = 77
		var sat := CarDB.company(car.eid, model)
		car.folk = sat
		var seats := 0
		for k in 4:
			seats += sat >> k & 1
		v.game.crowd.bail_out(car, true)
		var out := v.game.crowd.walkers.filter(func(p: Person) -> bool: return p.out_of == car.eid)
		check(out.size() == seats and out[0].look == 77 and out[0].out_seat == 0, "%d of %d leave the %s, the driver as one saw them" % [out.size(), seats, CarDB.NAMES[model]])
		var stood: Vector3 = out[0].pos
		v.wait(0.7)
		check(out[0].pos.distance_to(stood) < 0.01, "that takes them a moment")
		v.wait(2.0)
		check(out[0].out_of == 0 and out[0].pos.distance_to(stood) > 2.0, "then they run: %.1f m" % out[0].pos.distance_to(stood))
		v.game.remove(car)
	_over(v)


## A car of the traffic, with a driver and somebody next to them, that stands on a long
## straight road; and the way it faces.
func _with_two(v: Visit, model := CarDB.HERON) -> Car:
	var l := _city_lane(400)
	var car := Car.new()
	car.mode = Car.LANE
	car.lane = l
	car.s = l.length * 0.4
	car.st.model = model
	car.driver_look = 77
	l.cars.append(car)
	v.game.traffic._place(car)
	v.game.traffic.cars.append(car)
	v.game.add(car)
	car.folk = 3
	return car


func _out_of(v: Visit, car: Car) -> Array:
	return v.game.crowd.walkers.filter(func(p: Person) -> bool: return p.out_of == car.eid)


## How badly a crash hurts goes by how hard it is, and who gets out goes by that.
func test_a_crash_hurts_by_how_hard_it_is() -> void:
	var last := 0.0
	for hard: float in [7.0, 10.0, 15.0, 20.0, 30.0]:
		var now := Crash.harm_of(hard, hard)
		check(now > last and Crash.harm_of(hard, 0.0) > now and Crash.harm_of(hard, -hard) < now, "%.0f m/s at once: %.0f of 100, more from the side and less from behind" % [hard, now])
		last = now
	check(Crash.harm_of(6.0, 6.0) == 0.0 and last > 100.0, "a bump does nothing, the worst kills")
	check(Crash.harm_of(13.4, 13.4, true) < 10.0 and Crash.harm_of(22.0, 22.0, true) < 35.0 and Crash.harm_of(36.0, 36.0, true) > 100.0, "into a wall at 30 mph a player loses less than 10 of 100, at 50 mph less than 35, and at 80 mph everything")
	check(GameServer.harm_on_foot(4.5, true) < 10.0 and GameServer.harm_on_foot(13.4, true) < 35.0 and GameServer.harm_on_foot(31.0, true) > 100.0, "hit on foot at 10 mph less than 10, at 30 mph less than 35, and at 70 it is over")
	var v := _visit()
	v.put(_road() + Vector3(0, 0, 60.0))
	# Not so hard, from behind: they stay in until it stands, and only then get out.
	var car := _with_two(v)
	var fwd := car.st.forward()
	v.game._index()
	var ram := _give_car(v, CarDB.HERON)
	CarMotor.put(ram.st, _plan, car.st.pos - fwd * 4.8, car.st.yaw)
	ram.st.vel = fwd * 14.0
	ram.pos = ram.st.pos
	v.game._stir(ram)
	v.game._index()
	var rolls := 0
	var out := []
	for k in 240:
		v.step()
		if k == 12: # or it rolls on and bumps into them once more
			v.game.remove(ram)
		if out.is_empty():
			out = _out_of(v, car)
		if car.mode == Car.LOOSE and car.st.vel.length() > 1.5:
			rolls += 1
			check(car.folk == 3 and _out_of(v, car).is_empty(), "nobody gets out of a car that rolls")
	check(rolls > 20, "and it did roll: %d ticks" % rolls)
	check(car.folk == 0 and out.size() == 2, "once it stands they do: %d" % out.size())
	check(out.all(func(p: Person) -> bool: return p.st.alive and p.run_over < 0), "alive, and not run over")
	v.game.remove(car)
	# Very hard, from behind: they die in their seats, and there they stay.
	car = _with_two(v)
	v.game.crash.knock_loose(car)
	car.st.vel = car.st.forward() * 32.0
	v.game.crash.jolt(car, Vector3.ZERO)
	check(car.folk == 0 and car.slain == 3 and not car.driven(), "whoever dies stays in the seat: %d, %d" % [car.folk, car.slain])
	car.st.vel = Vector3.ZERO
	v.wait(3.0)
	check(car.slain == 3 and _out_of(v, car).is_empty(), "and does not get out later")
	var w := StreamPeerBuffer.new()
	car.pack(w)
	w.seek(0)
	check(Remote.Sample.read(w, 1).folk == 3 << 4 and w.get_available_bytes() == 0, "others are told so")
	v.put(_door(car, 0))
	v.game._use(v.p)
	check(v.p.body.car == car and car.slain == 2, "whoever takes the wheel pulls the body out")
	out = _out_of(v, car)
	check(out.size() == 1 and not out[0].st.alive and out[0].look == 77 and not v.game.crowd.walkers.any(func(p: Person) -> bool: return p.st.alive and p.out_of == car.eid), "which lies beside the car")
	v.game._leave_car(v.p.body)
	v.game.remove(car)
	_over(v)


func test_a_hard_stop_throws_people_out_ahead() -> void:
	var v := _visit()
	v.put(_road() + Vector3(0, 0, 60.0))
	var flew := 0
	var stayed := 0
	for n in 12:
		var car := _with_two(v)
		var fwd := car.st.forward()
		v.game.crash.knock_loose(car)
		car.st.vel = fwd * -3.0
		v.game.crash.jolt(car, fwd * 20.0)
		var out := _out_of(v, car)
		flew += out.size()
		stayed += int(car.folk & 1 or car.slain & 1) + int(car.folk & 2 or car.slain & 2)
		for p: Person in out:
			var ahead := (p.pos - car.pos).dot(fwd)
			check(ahead > 0.2 and p.st.vel.dot(fwd) > 6.0 and p.pos.y > car.pos.y + 1.0, "out through the windshield: %.1f m ahead, %.1f m/s" % [ahead, p.st.vel.dot(fwd)])
			check(car.glass & 1 == 1, "which breaks")
			v.p.near.clear()
		v.wait(1.6)
		for p: Person in out:
			check((p.pos - car.pos).dot(fwd) > CarDB.HALF_LONG[car.st.model], "and comes down ahead of the car: %.1f m" % (p.pos - car.pos).dot(fwd))
			check(absf(p.pos.y - _plan.ground(p.pos.x, p.pos.z, p.pos.y + 0.5).x) < 0.1, "on the ground")
			v.game.remove(p)
		v.game.remove(car)
	check(flew > 3 and stayed > 6, "some do, and those with a belt on do not: %d and %d" % [flew, stayed])
	_over(v)


## Players in a car are people too.
func test_a_crash_hurts_players() -> void:
	var v := _visit()
	v.put(_road())
	var car := _give_car(v)
	v.put(_door(car, 0))
	v.game._use(v.p)
	v.wait(1.5)
	v.p.protect_until = 0
	var st := v.p.body.st
	var fwd := car.st.forward()
	v.game.crash.jolt(car, fwd * 4.0)
	check(st.health == 100, "a bump does nothing")
	v.game.crash.jolt(car, fwd * 14.0)
	check(st.health < 95 and st.health > 70 and v.p.body.car == car, "a crash at 31 mph hurts: %d left" % st.health)
	st.health = 100
	v.game.crash.jolt(car, fwd * 26.0)
	check(v.p.body.car == null and car.riders[0] == null and st.alive and st.down > 0.0 and st.health < 60, "a hard one throws them out: %d left" % st.health)
	for k in 90:
		v.step()
	check((st.pos - car.st.pos).dot(fwd) > CarDB.HALF_LONG[car.st.model], "ahead of the car: %.1f m" % (st.pos - car.st.pos).dot(fwd))
	st.pos = _door(car, 0)
	v.tap(InputCmd.USE)
	check(v.p.body.car == null and st.down > 0.0, "nobody gets into a car while they lie there")
	v.wait(3.0)
	check(st.down == 0.0 and st.grounded, "and they get up again")
	# From behind nobody flies out, but it can kill all the same.
	v.put(_door(car, 0))
	v.game._use(v.p)
	v.wait(1.5)
	st.health = 100
	v.game.crash.jolt(car, car.st.forward() * -45.0)
	check(not st.alive and v.p.body.car == car and st.car == car.eid, "whoever dies stays in the seat")
	car.st.vel = car.st.forward() * 6.0
	var from := car.st.pos
	v.wait(1.0)
	check(car.st.pos.distance_to(from) > 2.0 and st.pos.distance_to(car.st.pos) < 0.2, "and goes along with the car, which rolls on: %.1f m" % car.st.pos.distance_to(from))
	v.wait(4.0)
	check(st.alive and v.p.body.car == null and st.car == 0 and car.riders[0] == null, "until they wake up elsewhere")
	_over(v)


func test_a_car_that_is_hit_keeps_its_speed() -> void:
	var v := _visit()
	v.put(_road() + Vector3(0, 0, 60.0))
	for n in 3: # in each of the three kinds of ticks
		var car := _with_two(v)
		v.step()
		while v.game.tick % 3 != n:
			v.step()
		var fwd := car.st.forward()
		v.game.crash.knock_loose(car)
		car.st.vel = fwd * 15.0
		v.step()
		check(car.st.vel.dot(fwd) > 14.0, "as a loose car should: %.1f m/s" % car.st.vel.dot(fwd))
		v.game.remove(car)
	_over(v)


func test_an_officer_can_die_in_the_car() -> void:
	var v := _visit(true)
	v.put(_road())
	var car := Car.new()
	car.mode = Car.POLICE
	car.st.model = CarDB.POLICE
	car.folk = 1
	car.cmd = InputCmd.new()
	car.mind = Driver.new(_graph)
	CarMotor.put(car.st, _plan, _road() + Vector3(6, 0, 0), 0.0)
	car.pos = car.st.pos
	car.left_at = v.game.tick
	v.game.police.cars.append(car)
	v.game.add(car)
	check(car.driven(), "somebody drives a patrol car")
	v.game.crash.jolt(car, car.st.forward() * -40.0)
	check(car.slain == 1 and car.mode == Car.LOOSE and not car.driven() and v.game.loose.has(car), "with its officer dead it is nobody's")
	v.wait(1.0)
	check(car.mode == Car.LOOSE and not v.game.police.cars.has(car) and car.st.vel.length() < 0.5, "and stays where it is")
	_over(v)


func test_people_swim_out_of_a_car_that_sinks() -> void:
	var v := _visit()
	var at := Vector3.ZERO
	for k in 400: # a little way out from some shore
		var way := Vector3.RIGHT.rotated(Vector3.UP, k * 0.37)
		for off in range(3000, 5600, 25):
			var q := way * off
			if _plan.ground(q.x, q.z, 50.0).y == Island.WATER and _plan.ground(q.x, q.z, 50.0).x < Island.WATER_Y - 2.5:
				at = q
				break
		if at != Vector3.ZERO:
			break
	v.put(Vector3(at.x, Island.WATER_Y, at.z) - at.normalized() * 60.0)
	var car := _with_two(v)
	v.game.crash.knock_loose(car)
	car.st.pos = Vector3(at.x, Island.WATER_Y - 1.2, at.z)
	car.pos = car.st.pos
	car.st.dead = true
	v.game._burn(0.05)
	var out := _out_of(v, car)
	check(out.size() == 2 and out.all(func(p: Person) -> bool: return p.st.swims and p.st.alive), "both get out and swim: %d" % out.size())
	var from: Vector3 = out[0].pos if not out.is_empty() else at
	for k in 60 * 40:
		v.step()
		if out.all(func(p: Person) -> bool: return not p.st.swims):
			break
	check(out.all(func(p: Person) -> bool: return not p.st.swims and p.st.grounded), "to land: %.0f m" % (out[0].pos.distance_to(from) if not out.is_empty() else 0.0))
	_over(v)


func test_bodies() -> void:
	for who in Outfit.PEOPLE.size():
		for plain: bool in [false, true]:
			var mesh := BodyKit.mesh(who, plain)
			var a := mesh.surface_get_arrays(0)
			var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
			var limbs: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
			var box := AABB(v[0], Vector3.ZERO)
			var bad := 0
			for k in v.size():
				if int(limbs[k].x + 0.5) != BodyKit.GUN: # what they have in hand lies at their feet
					box = box.expand(v[k])
				bad += int(not v[k].is_finite() or absf(n[k].length() - 1.0) > 0.05)
			check(bad == 0 and box.position.y > -0.03 and box.end.y < 2.05 and box.size.x < 1.6, "body %d is whole: %s, %d bad corners" % [who, box, bad])
			check(v.size() < (1600 if plain else 5000), "and not too fine: %d corners" % v.size())
	# And in everything one can buy.
	var worst := 0
	var broken := 0
	for sex: int in [Outfit.MAN, Outfit.WOMAN]:
		for k in maxi(Outfit.CUTS.size(), Outfit.TOPS.size() * Outfit.PANTS.size()):
			for hat: Array in Outfit.HATS:
				var o := Outfit.like(0)
				o.sex = sex
				o.above = Outfit.TOPS[k % Outfit.TOPS.size()][0]
				o.below = Outfit.PANTS[k / Outfit.TOPS.size() % Outfit.PANTS.size()][0]
				o.hair = Outfit.CUTS[k % Outfit.CUTS.size()][0]
				o.hat = hat[0]
				o.beard = k % 3 == 0
				var a := BodyKit.mesh_of(o).surface_get_arrays(0)
				var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
				var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
				worst = maxi(worst, v.size())
				for i in v.size():
					broken += int(not v[i].is_finite() or absf(n[i].length() - 1.0) > 0.05 or v[i].y > 2.1)
	check(broken == 0 and worst < 5000, "nor does any haircut, hat or shirt break one: %d corners at most, %d bad" % [worst, broken])


## From wherever one looks at a head there is one, whatever hair is on it, and so there is a neck
## in every collar.
func test_heads_have_no_holes() -> void:
	for sex: int in [Outfit.MAN, Outfit.WOMAN]:
		var holes := ""
		for cut: Array in Outfit.CUTS:
			for above in BodyKit.ABOVE.size():
				if (int(cut[0]) + above) % 2 == 0 or above == Outfit.ARMY or sex == Outfit.WOMAN and Outfit.HERS.has(above):
					continue
				var o := Outfit.of(0, 11)
				o.sex = sex
				o.hair = cut[0]
				o.above = above
				o.hat = (int(cut[0]) * 7 + above) % (Outfit.HARD + 1)
				var a := BodyKit.new().build(o, false)
				var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
				var faces := PackedVector3Array()
				for i: int in a[Mesh.ARRAY_INDEX]: # (100 times as large: it does not hit very small ones)
					faces.append(v[i] * 100.0)
				var wisps := BodyKit._wisps(o)
				if not wisps.is_empty():
					for i: int in wisps[Mesh.ARRAY_INDEX]:
						faces.append(wisps[Mesh.ARRAY_VERTEX][i] * 100.0)
				var mesh := TriangleMesh.new()
				mesh.create_from_faces(faces)
				for y: float in [1.49, 1.505, 1.52, 1.535, 1.55, 1.57, 1.60, 1.64, 1.70]:
					for w in 48:
						for up: float in [0.0] if y < 1.70 else [0.0, 0.4, 0.8, 1.2]:
							var to := Vector3(cos(TAU * w / 48.0 + 0.031) * cos(up), sin(up), sin(TAU * w / 48.0 + 0.031) * cos(up))
							var from := Vector3(0.0013, y, lerpf(0.01, 0.0, (y - 1.5) / 0.2))
							var missed := 0
							for off: Vector3 in [Vector3.ZERO, Vector3(0.0011, 0.0007, 0.0009), Vector3(-0.0008, 0.0012, 0.0010)]:
								var hit := mesh.intersect_ray((from + off + to) * 100.0, -to)
								if not hit.is_empty() and (hit.position * 0.01 - from).dot(to) > 0.02:
									break
								missed += 1
							if missed == 3 and holes.length() < 300:
								holes += " %s with top %d at %.3f from %d;" % [cut[1], above, y, w * 7.5]
		check(holes == "", "nobody of sex %d has a hole in the head:%s" % [sex, holes])


## From no side does one see the sky through somebody's head, neck or shoulders: whoever looks
## into something from behind has to see its other side from the front.
func test_one_cannot_see_through_anybody() -> void:
	for sex: int in [Outfit.MAN, Outfit.WOMAN]:
		var all: Array[Vector2i] = []
		for cut: Array in Outfit.CUTS:
			if sex == Outfit.MAN or not int(cut[0]) in [Outfit.AFRO, Outfit.BOB]: # (that hangs free all round)
				all.append(Vector2i(cut[0], Outfit.TEE))
		for above in BodyKit.ABOVE.size():
			if not above in [Outfit.ARMY, Outfit.APRON, Outfit.TEE] and not (sex == Outfit.WOMAN and Outfit.HERS.has(above)):
				all.append(Vector2i(Outfit.BALD, above))
		for what in all:
			var o := Outfit.of(0, 11)
			o.sex = sex
			o.hair = what.x
			o.above = what.y
			o.hat = 0
			var n := _seen_through(BodyKit.new().build(o, false))
			check(n < 16, "one sees through somebody of sex %d with hair %d and top %d in %d places" % [sex, what.x, what.y, n])


func _seen_through(a: Array) -> int:
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var faces := PackedVector3Array()
	for t in range(0, idx.size(), 3):
		if maxf(v[idx[t]].y, maxf(v[idx[t + 1]].y, v[idx[t + 2]].y)) > 1.30:
			for k in 3: # (100 times as large: it does not hit very small ones)
				faces.append(v[idx[t + k]] * 100.0)
	var mesh := TriangleMesh.new()
	mesh.create_from_faces(faces)
	var through := 0
	for round_ in 8:
		for tilt: float in [0.0, 0.35, 0.7]:
			var from := Vector3(cos(TAU * round_ / 8.0 + 0.1) * cos(tilt), sin(tilt), sin(TAU * round_ / 8.0 + 0.1) * cos(tilt))
			var right := Vector3.UP.cross(from).normalized()
			var up := from.cross(right)
			for h in range(-26, 40):
				for w in range(-32, 33):
					var at := (Vector3(0.0003, 1.58, 0.005) + right * (w * 0.004) + up * (h * 0.0041)) * 100.0 + from * 60.0
					var inside := Vector3.ZERO
					for deep in 12:
						var hit := mesh.intersect_ray(at, -from)
						if hit.is_empty():
							through += int(inside.y > 142.0 and absf(inside.x) < 13.0)
							break
						var i: int = hit.face_index * 3
						if (faces[i + 2] - faces[i]).cross(faces[i + 1] - faces[i]).dot(from) > 0.0:
							break
						inside = hit.position
						at = hit.position - from * 0.002
	return through


## No hair comes out through a hat, whatever is under it and on whatever head.
func test_hats_go_over_hair() -> void:
	for hat in range(Outfit.CAP, Outfit.HARD + 1):
		var out := 0
		var all := 0
		var worst := ""
		for sex: int in [Outfit.MAN, Outfit.WOMAN]:
			for cut: Array in Outfit.CUTS:
				var o := Outfit.like(0)
				o.sex = sex
				o.hair = cut[0]
				o.hat = hat
				o.shape = Outfit.any_shape(int(cut[0]) * 3 + sex)
				var a := BodyKit.new().build(o, false)
				var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
				var limb: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
				var stuff: PackedVector2Array = a[Mesh.ARRAY_TEX_UV2]
				var cover := PackedVector3Array()
				var under := {}
				for i: int in a[Mesh.ARRAY_INDEX]:
					if int(limb[i].x + 0.5) != BodyKit.HEAD or v[i].y < 1.62:
						continue
					if int(stuff[i].x) in [1, 2, 4, 6]:
						cover.append(v[i] * 100.0)
					elif v[i].y > 1.74:
						under[i] = true
				cover.resize(cover.size() / 3 * 3)
				var mesh := TriangleMesh.new()
				mesh.create_from_faces(cover)
				var n := 0
				for i: int in under:
					var to := (v[i] - Vector3(0, 1.70, 0.005)).normalized()
					# From outside straight in: is there hair before there is a hat, where there is one?
					var hit := mesh.intersect_ray((v[i] + to * 0.3) * 100.0, -to)
					n += int(not hit.is_empty() and (v[i] - hit.position * 0.01).dot(to) > 0.004 and (hit.position * 0.01 - Vector3(0, 1.70, 0.005)).dot(to) > 0.05)
				all += under.size()
				out += n
				if n > 2:
					worst += " %s %s: %d;" % [Outfit.SEXES[sex], cut[1], n]
		check(out <= all / 250, "%d of %d corners of hair come out through hat %d:%s" % [out, all, hat, worst])


## There are suits in the city and cowboy hats in the country, and hard hats where people work.
func test_people_are_dressed_for_where_they_live() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var seen := {}
	for where: int in [Outfit.CITY, Outfit.TOWN, Outfit.COUNTRY, Outfit.WORK]:
		var n := {suit = 0, country = 0, hard = 0, faces = {}, shapes = {}, all = {}}
		for k in 400:
			var o := Outfit.of(Person.WALKER, Outfit.someone(where, rng))
			n.suit += int(o.above in [Outfit.SUIT, Outfit.BLAZER, Outfit.OFFICE])
			n.country += int(o.hat in [Outfit.COWBOY, Outfit.STRAW, Outfit.TRUCKER] or o.above in [Outfit.WESTERN, Outfit.OVERALLS, Outfit.PLAID])
			n.hard += int(o.hat == Outfit.HARD or o.above == Outfit.HIVIS)
			n.faces[o.face + o.sex * 100] = true
			n.shapes[o.shape] = true
			n.all[o.pack()] = true
		seen[where] = n
		check(n.faces.size() == 20 and n.shapes.size() > 380 and n.all.size() > 380, "of 400 people hardly two are alike: %d faces, %d builds, %d ways to dress" % [n.faces.size(), n.shapes.size(), n.all.size()])
	check(seen[Outfit.CITY].suit > 100 and seen[Outfit.CITY].country < 40, "in the city %d of 400 go to an office and %d come from the country" % [seen[Outfit.CITY].suit, seen[Outfit.CITY].country])
	check(seen[Outfit.COUNTRY].country > 240 and seen[Outfit.COUNTRY].suit < 30, "out there it is the other way round: %d and %d" % [seen[Outfit.COUNTRY].suit, seen[Outfit.COUNTRY].country])
	check(seen[Outfit.WORK].hard > 80 and seen[Outfit.TOWN].hard < 40, "%d have a hard hat or a vest at the harbor, and %d in a town" % [seen[Outfit.WORK].hard, seen[Outfit.TOWN].hard])
	var places := {}
	for spot in _plan.spots:
		places[_plan.folk_at(spot.x, spot.z)] = true
	check(_plan.folk_at(_road().x, _road().z) == Outfit.CITY and places.size() >= 3, "and there are such places: %s" % [places.keys()])


## Everybody has a build of their own: heavy people are wider and their hands do not hang in their hips.
func test_builds() -> void:
	var wide := {}
	for sex: int in [Outfit.MAN, Outfit.WOMAN]:
		for weight: int in [1, 8, 15]:
			var o := Outfit.like(0)
			o.sex = sex
			o.above = Outfit.TEE
			o.set_much(Outfit.WEIGHT, weight)
			var a := BodyKit.new().build(o, false)
			var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var limb: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
			var far := 0.0
			var deep := 0.0
			for i in v.size():
				if int(limb[i].x + 0.5) in [0, BodyKit.LEG_L, BodyKit.LEG_R] and v[i].y > 0.78 and v[i].y < 1.08:
					far = maxf(far, absf(v[i].x))
					deep = maxf(deep, absf(v[i].z))
			wide[[sex, weight]] = far + deep
			# Where the hand hangs: as in person.gdshader.
			var hand := 0.185 + 0.055 + BodyKit._how_wide(a) * BodyKit.WIDE
			check(hand > far + 0.005, "%s of weight %d: the hips go out to %.2f m and the hand hangs at %.2f" % [Outfit.SEXES[sex], weight, far, hand])
		check(wide[[sex, 15]] > wide[[sex, 8]] + 0.025 and wide[[sex, 8]] > wide[[sex, 1]] + 0.01, "thin, usual and heavy are %.3f, %.3f and %.3f m to the side and to the back" % [wide[[sex, 1]], wide[[sex, 8]], wide[[sex, 15]]])
	var o := Outfit.new()
	for axis in Outfit.AXES:
		o.set_much(axis, 1 + axis)
	check(range(Outfit.AXES).all(func(k: int) -> bool: return o.shape >> k * 4 & 15 == 1 + k) and Outfit.shape_of(o.shape) == o.shape and Outfit.shape_of(0) == 0, "each of %d sliders is kept by itself: %x" % [Outfit.AXES, o.shape])
	var tallest := Outfit.new()
	tallest.set_much(Outfit.HEIGHT, 15)
	var least := Outfit.new()
	least.sex = Outfit.WOMAN
	least.set_much(Outfit.HEIGHT, 1)
	check(tallest.tall() < 1.07 and least.tall() > 0.87 and tallest.tall() > least.tall() + 0.1, "from %.2f to %.2f m" % [least.tall() * 1.78, tallest.tall() * 1.78])


## The camera stays out of any car that stops behind somebody, and is as far away as usual otherwise.
func test_camera_stays_out_of_cars() -> void:
	var client := GameClient.new()
	var inside := 0
	var short := 0
	var near := 0
	for m in CarDB.COUNT:
		var r := Remote.new()
		r.model = m
		r.cs.model = m
		r.cs.face(0.7)
		client._cars.assign([r])
		for k in 400:
			r.pos = Vector3(cos(k * 0.37), 0, sin(k * 0.37)) * lerpf(1.5, 9.0, fmod(k * 0.618, 1.0))
			r.cs.pos = r.pos
			var from := Vector3(0, [1.5, 1.1, 2.4][k % 3], 0)
			var way := Vector3(cos(k * 1.7), [0.1, 0.3, -0.1][k / 3 % 3], sin(k * 1.7)).normalized()
			if GameClient._in_hull(m, r.cs.rot.inverse() * (from - r.pos)):
				continue
			var at := client._short_of_cars(from, way, 5.0)
			inside += int(GameClient._in_hull(m, r.cs.rot.inverse() * (from + way * at - r.pos)) and at > 0.25)
			near += int(at < 5.0)
			short += int(at < 5.0 and not GameClient._in_hull(m, r.cs.rot.inverse() * (from + way * 5.0 - r.pos)))
	check(inside == 0 and short == 0 and near > 80, "it came to stand in front of a car %d times, %d times in one, and %d times for nothing" % [near, inside, short])
	client._cars.clear()
	client.free()


## Nobody's hat comes out of a roof, nor an elbow out of a door, in any car or aircraft.
func test_everybody_fits_in() -> void:
	var bodies: Array[Array] = []
	for k in 2:
		var o := Outfit.like(0)
		o.sex = k
		o.above = Outfit.JACKET
		o.hat = Outfit.COWBOY
		o.hair = Outfit.SHORT
		o.set_much(Outfit.WEIGHT, 11)
		bodies.append(BodyKit.new().build(o, true, true))
	for m in CarDB.ALL:
		if CarDB.KIND[m] == CarDB.BOAT or m == CarDB.TERN:
			continue
		var faces := PackedVector3Array()
		var mesh := CarKit.near(m) if m < CarDB.COUNT else AirKit.near(m)
		for s in mesh.get_surface_count():
			var a := mesh.surface_get_arrays(s)
			for i: int in a[Mesh.ARRAY_INDEX]:
				faces.append(a[Mesh.ARRAY_VERTEX][i] * 10.0)
		var shell := TriangleMesh.new()
		shell.create_from_faces(faces)
		var worst := ""
		for seat in CarDB.SEATS[m]:
			var sits := BodyMoves.sitting(m, seat)
			var high := 0.0
			for body in bodies:
				var a := body.duplicate(true)
				BodyKit._bend(a, sits)
				for p: Vector3 in a[Mesh.ARRAY_VERTEX]:
					if p.y < sits.at.y + 0.62:
						continue
					# Up from there something has to come before the sky does.
					if shell.intersect_ray(p * 10.0, Vector3.UP).is_empty():
						var below := shell.intersect_ray(p * 10.0, Vector3.DOWN)
						high = maxf(high, p.y - below.position.y * 0.1 if not below.is_empty() else 1.0)
			if high > 0.004:
				worst += " seat %d %.1f cm;" % [seat, high * 100.0]
		check(worst == "", "a hat comes out of the roof of the %s:%s" % [CarDB.NAMES[m], worst])


## What people are put together from: there is all of it for men and women, and pants stay under
## what is worn over them.
func test_clothes_fit_each_other() -> void:
	var all := BodyKit.read()
	check(BodyKit._open().faces.size() == 2 * BodyKit.EACH + 1, "ten faces of men, ten of women, and a beard")
	var o := Outfit.new()
	var seen := {}
	for sex: int in [Outfit.MAN, Outfit.WOMAN]:
		o.sex = sex
		for skin in Outfit.SKINS.size():
			o.face = skin
			for beard: bool in [false, true]:
				o.beard = beard
				seen[BodyKit.face(o)] = true
		for hair: String in BodyKit.HAIR:
			check(all.heads[sex].has(hair), "%s can have their hair %s" % [["men", "women"][sex], hair])
		for above in BodyKit.ABOVE.size():
			var own := BodyKit.ABOVE[above] in BodyKit.WHOLE
			if own or sex == Outfit.WOMAN and Outfit.HERS.has(above): # those were made for each other, or only for men
				continue
			var top: Dictionary = all.tops[sex][BodyKit.ABOVE[above]]
			var pants: Dictionary = all.below[sex].long
			var kit := BodyKit.new()
			kit._add(pants.near)
			kit._tuck(0, top.round)
			var out := 0
			for p in kit.v:
				if p.y > BodyKit._hem(p, top.round) + 0.004 and p.y < 1.05 and p.y > BodyKit.LOWEST:
					out += int(_ray_out(top.near, p) < Vector2(p.x, p.z - 0.01).length() - 0.001)
			check(out <= 2, "pants stay under the %s: %d corners do not" % [BodyKit.ABOVE[above], out])
	check(seen.size() == 3 * BodyKit.EACH and seen.keys().max() == 3 * BodyKit.EACH - 1, "and every face is somebody's")


## How far out a piece of clothing is in the direction of that corner.
func _ray_out(part: Dictionary, p: Vector3) -> float:
	var from := Vector3(0, p.y, 0.01)
	var to := (Vector3(p.x, p.y, p.z) - from).normalized()
	var far := 0.0
	var v: PackedVector3Array = part.v
	var idx: PackedInt32Array = part.idx
	for t in range(0, idx.size(), 3):
		if part.limb[idx[t]].x in [2.0, 3.0]:
			continue
		var hit: Variant = Geometry3D.ray_intersects_triangle(from, to, v[idx[t]], v[idx[t + 1]], v[idx[t + 2]])
		if hit != null:
			far = maxf(far, from.distance_to(hit))
	return far if far > 0.0 else 9.0


## Nobody's feet stand out below a boat or a plane.
func test_feet_stay_inside() -> void:
	for m in range(CarDB.COUNT, CarDB.ALL):
		var mesh: ArrayMesh = AirKit.near(m) if AirDB.is_air(m) else CraftKit.near(m)
		var a := mesh.surface_get_arrays(0)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		for seat in CarDB.SEATS[m]:
			var sits := BodyMoves.sitting(m, seat)
			var least := 9.0
			for foot: Vector3 in [sits.foot_l, sits.foot_r]:
				var low := 9.0
				for t in range(0, idx.size(), 3):
					var hit: Variant = Geometry3D.ray_intersects_triangle(foot + Vector3(0, 0.3, 0), Vector3.DOWN, v[idx[t]], v[idx[t + 1]], v[idx[t + 2]])
					if hit != null:
						low = minf(low, hit.y)
				least = minf(least, foot.y - 0.09 - low)
			check(least > -0.01, "on seat %d of the %s the soles are %.2f m above its bottom" % [seat, CarDB.NAMES[m], least])


## What one has chosen is one number, and any number is something one can wear.
func test_outfits() -> void:
	var twice := 0
	var changed := 0
	var wrong := 0
	for look in 400:
		var o := Outfit.of(Person.PLAYER, look)
		var n := o.pack()
		wrong += int(n <= 0 or n & ~Outfit.CLOTHES != 0)
		twice += int(Outfit.of(Person.PLAYER, look, n).pack() != n)
		var odd := Outfit.of(Person.PLAYER, look, (hash([look, 3]) << 5 | 1 | hash(look) << 32) & Outfit.BADGE - 1)
		changed += int(odd.sex != o.sex or odd.face != o.face or odd.tone != o.tone or odd.shape != o.shape)
		wrong += int(odd.coat >= odd.tops_in().size() or odd.above == Outfit.UNIFORM or not Outfit.HATS.any(func(h: Array) -> bool: return h[0] == odd.hat) or odd.hair > Outfit.BALD or odd.legs >= Outfit.PANTS_CLOTH.size() or odd.shoes >= Outfit.SHOES.size() or odd.hair_tint >= Outfit.HAIR.size())
	check(twice == 0 and wrong == 0, "an outfit comes back as it was: %d do not, %d are nothing one can wear" % [twice, wrong])
	check(changed == 0, "and nobody becomes somebody else")
	wrong = 0
	for look in 400:
		var n := hash([look, 9]) & 0xFFFF | 1 # anything may come over the wire
		var chosen := Outfit.with_body(0, n)
		var o := Outfit.of(Person.PLAYER, look, chosen)
		wrong += int(o.sex != (n >> 1 & 1) or o.face >= BodyKit.EACH or o.tone > Outfit.TONES.size() or o.above == Outfit.UNIFORM or o.skin().a < 1.0)
		wrong += int(o.pack() & Outfit.WHO != chosen & Outfit.WHO or o.pack() & Outfit.BADGE != 0 or o.pack() >= 1 << 53) # a ledger writes it down as JSON has it
		wrong += int(Outfit.with_body(o.pack(), 0) != o.pack() & Outfit.CLOTHES)
		var bald := Outfit.of(Person.PLAYER, look)
		bald.hair = Outfit.BALD
		var both := Outfit.of(Person.PLAYER, look, Outfit.with_body(bald.pack(), n))
		wrong += int(both.sex != o.sex or both.face != o.face or both.hair != Outfit.BALD or both.coat != bald.coat)
	check(wrong == 0, "who one is and what one wears are chosen on their own: %d are mixed up" % wrong)
	var tones := {}
	for k in Outfit.TONES.size():
		var o := Outfit.new()
		o.tone = k + 1
		tones[o.tone_now()] = true
		check(k == 0 or Outfit.TONES[k][1].get_luminance() < Outfit.TONES[k - 1][1].get_luminance(), "%s is darker than the one before" % Outfit.TONES[k][0])
	check(tones.size() == Outfit.TONES.size(), "each color of skin is found again")
	var now := Outfit.of(Person.PLAYER, 5)
	var then := Outfit.of(Person.PLAYER, 5)
	check(then.price(now, Rooms.CLOTHES) == 0 and then.price(now, Rooms.HAIR) == 0, "what one has on costs nothing")
	then.above = Outfit.SUIT if now.above != Outfit.SUIT else Outfit.JACKET
	then.coat = 0
	check(then.price(now, Rooms.CLOTHES) == (400 if then.above == Outfit.SUIT else 120), "a suit costs what is on its tag: %d" % then.price(now, Rooms.CLOTHES))
	check(then.price(now, Rooms.HAIR) == -1, "no hairdresser sells one")
	then.hair = (now.hair + 1) % 3
	check(then.price(now, Rooms.CLOTHES) == -1, "nor does anybody cut hair among the shirts")


## Whoever rides along sees an even flight although the commands of the pilot come in bunches.
func test_a_passenger_rides_evenly() -> void:
	var v := _visit()
	var car := Car.new()
	car.st.model = AirDB.FIRST + 4
	car.st.pos = Vector3(0, 900, 0)
	car.st.grounded = false
	car.st.vel = Vector3(0, 0, -120)
	car.riders[0] = v.p.body
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	var scratch := StreamPeerBuffer.new()
	var owed := 0
	var raw := PackedFloat64Array()
	var told := PackedFloat64Array()
	for tick in 1200:
		car.late += 1.0
		owed += 1
		var n := 0 if rng.randf() < 0.45 else mini(owed, 4)
		for k in n:
			car.st.pos += car.st.vel * DT
			car.late -= 1.0
		owed -= n
		if tick % 3 == 0:
			car.refresh(tick, scratch)
			if tick > 300:
				raw.append(car.st.pos.z)
				told.append(car._shown_pos().z)
	var uneven := func(at: PackedFloat64Array) -> float:
		var sum := 0.0
		for k in range(1, at.size()):
			sum += (at[k] - at[k - 1] + 6.0) ** 2
		return sqrt(sum / at.size())
	check(uneven.call(raw) > 1.0 and uneven.call(told) < uneven.call(raw) * 0.15, "between two snapshots it is %.2f m off without that, and %.2f m with it" % [uneven.call(raw), uneven.call(told)])
	check(absf(car._shown_pos().z - car.st.pos.z) < 120.0 * 0.1 + 0.1, "and never far from where it is")
	car.riders[0] = null
	car.refresh(1200, scratch)
	check(car._shown_pos() == car.st.pos, "without a player at the controls nothing is evened out")
	# When a snapshot is late one sees it go on turning and climbing.
	var it := Remote.new()
	it.kind = Protocol.CAR
	for k in 3:
		var s := Remote.Sample.new()
		s.tick = k * 3
		s.lies = true
		s.rot = Quaternion(Vector3.UP, k * 0.06)
		s.pos = Vector3(0, k * 1.0, k * -6.0)
		s.vel = Vector3(0, 0, -120)
		it.push(s)
	it.sample(9.0)
	check(absf(it.rot.angle_to(Quaternion(Vector3.UP, 0.18))) < 0.01 and absf(it.pos.y - 3.0) < 0.1 and absf(it.pos.z + 18.0) < 0.1, "it is where it would be: %s" % it.pos)
	_over(v)


## Who one is costs nothing, everybody sees it, and it stays on under a uniform. The server does
## not write it down: it comes with the player.
func test_who_one_is() -> void:
	Ledger.path = "user://test_ledger.json"
	DirAccess.remove_absolute(Ledger.path)
	var word := "a word nobody else knows"
	var v := _visit(false, word)
	v.game.ledger = Ledger.new()
	var friend := _greet(v.game, 12, "Friend")
	var b := v.p.body
	check(b.chosen == 0, "nobody has to choose")
	var was := Outfit.of(Person.PLAYER, b.look)
	var o := Outfit.of(Person.PLAYER, b.look)
	o.sex = 1 - was.sex
	o.face = 4
	o.tone = 7
	o.shape = Outfit.any_shape(77)
	var be := func(n: int) -> void:
		var w := Protocol.writer(Protocol.C_BODY)
		w.put_u16(n)
		w.put_u64(o.shape)
		v.game._on_packet(11, w.data_array)
		v.wait(0.5)
	be.call(o.body())
	var now := Outfit.of(Person.PLAYER, b.look, b.chosen)
	check(now.sex == o.sex and now.face == 4 and now.tone == 7 and v.p.cash == 150, "one is somebody else, for free")
	var told := Remote.new()
	var r := Protocol.reader(b.fixed)
	told.read_fixed(r, Protocol.PERSON)
	check(told.chosen == b.chosen and friend != null, "and whoever meets them sees it")
	check(told.shaped == o.shape and b.shaped == o.shape and Outfit.of(Person.PLAYER, b.look, told.chosen, told.shaped).shape == o.shape, "with the build and the face they gave themselves")
	o.shape = 0x0123456789ABCDEF # anything may come over the wire
	be.call(o.body())
	check(Outfit.AXES * 4 == 56 and b.shaped >> 56 == 0 and range(Outfit.AXES).all(func(k: int) -> bool: return b.shaped >> k * 4 & 15 > 0), "of which there is only so much: %x" % b.shaped)
	be.call(0)
	check(Outfit.of(Person.PLAYER, b.look, b.chosen).face == 4, "nothing is not somebody")
	# On duty it is the uniform that one wears, and oneself in it.
	v.p.own_clothes = b.chosen
	b.chosen = Outfit.of(Person.PLAYER, b.look, b.chosen).pack() | Outfit.BADGE
	o.tone = 2
	be.call(o.body())
	now = Outfit.of(Person.PLAYER, b.look, b.chosen)
	check(now.above == Outfit.UNIFORM and now.tone == 2, "also in uniform")
	b.chosen = v.p.own_clothes
	v.p.own_clothes = -1
	check(Outfit.of(Person.PLAYER, b.look, b.chosen).tone == 2 and v.p.clothes() == 0, "and out of it again")
	# What one buys goes on that body.
	v.p.cash = 1000
	v.at_till(Rooms.CLOTHES)
	o = Outfit.of(Person.PLAYER, b.look, b.chosen)
	o.above = Outfit.JACKET if o.above != Outfit.JACKET else Outfit.HOODIE
	v.game._wear(v.p, o.pack())
	now = Outfit.of(Person.PLAYER, b.look, b.chosen)
	check(now.above == o.above and now.tone == 2 and now.face == 4 and v.p.cash < 1000, "a new top goes on that body")
	check(v.p.clothes() > 0 and v.p.clothes() < Outfit.BADGE, "and the ledger only has the clothes")
	_over(v)


## Somebody gets into every car there is, from either side, and out again.
func test_getting_in_and_out() -> void:
	for m in CarDB.COUNT:
		var car := Remote.new()
		car.kind = Protocol.CAR
		car.model = m
		car.node = MeshInstance3D.new()
		root.add_child(car.node)
		var wide := CarDB.HALF_WIDE[m]
		var doors := {}
		var near := CarKit.near(m).surface_get_arrays(0)
		for uv: Vector2 in near[Mesh.ARRAY_TEX_UV]:
			if uv.y < 5.5 or uv.y > 10.5: # the rest is what opens at the back. Those above 10 go up
				doors[int(uv.y) % 10] = true
		check(doors.size() == (CarShape.seams_of(m).size() - 1) * 2 + 1, "%s has all its doors: %s" % [CarDB.NAMES[m], doors.keys()])
		for side: float in [-1.0, 1.0]:
			var moves := BodyMoves.new()
			var from := BodyMoves.Pose.new()
			from.at = Vector3(side * (wide + 1.2), BodyMoves.HIPS, 0.8)
			moves.get_in(car, 0, from, false, true)
			var open := 0.0
			var long := 0.0
			var jump := 0.0
			var was := Vector3.INF
			var through := 0
			while not moves.settled() and long < 4.0:
				moves.with_car(DT, Vector3.ZERO, 0.0, 1.0)
				long += DT
				open = maxf(open, car._doors[0 if side < 0.0 else 1])
				var hips := moves.place * Vector3(moves.hips.x, BodyMoves.HIPS + moves.hips.y, moves.hips.z)
				if was != Vector3.INF:
					jump = maxf(jump, hips.distance_to(was))
				was = hips
				# The head goes in below the edge of the roof.
				var head := moves.place * (Vector3(0, BodyMoves.HIPS + moves.hips.y, 0) + (Basis(Vector3.RIGHT, -moves.chest.x) * Basis(Vector3.BACK, moves.chest.z)) * Vector3(0, 0.78, 0))
				if m != CarDB.TERN and absf(head.x) < wide * 0.72 and head.y > CarShape.roof_of(m) + 0.06:
					through += 1
			var sits := CarShape.seat_at(m, 0)
			check(long < GameServer.GET_IN + 0.75 and open > 0.9 and car._doors == Vector4.ZERO, "%s from %s: %.2f s, the door goes to %.2f and is shut again" % [CarDB.NAMES[m], "the left" if side < 0.0 else "the right", long, open])
			check(was.distance_to(sits) < 0.2 and jump < 0.22, "ends on the seat, %.2f m off, without a jump: %.2f m" % [was.distance_to(sits), jump])
			check(through == 0, "and not through the roof: %d pictures" % through)
			var hand := moves.place * Vector3(moves.hand_l.x, moves.hand_l.y, moves.hand_l.z)
			check(moves.hand_l.w == 1.0 and hand.distance_to(sits) < 0.75 and hand.z < sits.z - 0.2, "the hands are at the wheel")
			moves.get_out(car, 0, side)
			var to := Vector3(side * (wide + 0.6), 0.0, 0.0)
			long = 0.0
			while moves.with_car(DT, to, 0.3, 1.0) and long < 4.0:
				long += DT
			var end := moves.place * Vector3.ZERO
			check(moves.car == null and long < GameServer.GET_OUT + 0.45 and Vector2(end.x - to.x, end.z - to.z).length() < 0.15, "out again in %.2f s, %.2f m from where they are" % [long, end.distance_to(to)])
		car.node.free()


func _road() -> Vector3:
	return _city_lane(400).pts[3]


func test_two_share_a_car() -> void:
	var v := _visit()
	v.put(_road())
	var car := _give_car(v)
	var q := _greet(v.game, 12, "Friend")
	q.body.st.pos = car.st.pos + Vector3(2, 0, 0)
	q.body.pos = q.body.st.pos
	v.tap(InputCmd.USE)
	var c := InputCmd.new()
	c.seq = 1
	c.buttons = InputCmd.USE
	q.inputs.append(c)
	v.step()
	check(q.body.car == car and q.body.st.seat == 1, "the second gets the seat beside the driver")
	v.game._on_gone(11)
	check(car.riders[0] == null and v.game.players.size() == 1, "the driver leaves the game, the car stays")
	_over(v)


func test_cargo_pays() -> void:
	var v := _visit()
	check(v.game.runs.crates.size() + v.game.fares.all.size() == Runs.AT_FIRST, "there is cargo about")
	var crate: Crate = v.game.runs.crates[0]
	v.put(crate.pos)
	var had := v.p.cash
	v.tap(InputCmd.TAKE)
	check(v.p.cargo == crate, "E takes it")
	v.tap(InputCmd.TAKE)
	check(v.p.cargo == null, "and puts it down")
	v.tap(InputCmd.TAKE)
	check(v.p.cargo != null and v.p.cargo.pay == crate.pay, "somebody can take it up again")
	v.put(crate.goal)
	v.wait(0.7)
	check(v.p.cargo == null and v.p.cash >= had + crate.pay, "it pays: %d, had %d" % [v.p.cash, had])
	v.game.runs._leave(_plan.spots[7], false)
	v.put(v.game.runs.crates[-1].pos)
	v.tap(InputCmd.TAKE)
	v.p.cargo_until = v.game.tick
	had = v.p.cash
	v.wait(0.7)
	check(v.p.cargo == null and v.p.cash == had, "too late pays nothing")
	_over(v)


## It is a briefcase, and one has it in one hand.
func test_a_case_in_the_hand() -> void:
	var v := _visit()
	var st := v.p.body.st
	var crate := v.game.runs._leave(_plan.spots[7], false)
	crate.goal = _plan.spots[8]
	v.put(crate.pos)
	st.owned = (1 << WeaponDB.FISTS) | (1 << WeaponDB.PISTOL) | (1 << WeaponDB.SHOTGUN)
	st.slot = WeaponDB.SHOTGUN
	check(v.p.body.holds == 0 and not st.carries, "at first there is nothing in it")
	v.tap(InputCmd.TAKE)
	v.wait(0.1)
	check(v.p.cargo == crate and st.carries and v.p.body.holds == crate.looks() + 1, "E takes it, and everybody can see that")
	check(st.slot == WeaponDB.FISTS, "what takes both hands is put away")
	var pick := func(w: int) -> void:
		var c := InputCmd.new()
		v.seq += 1
		c.seq = v.seq
		c.buttons = InputCmd.PICK * (w + 1)
		c.quantize()
		v.p.inputs.append(c)
		v.game.step()
	pick.call(WeaponDB.SHOTGUN)
	check(st.slot == WeaponDB.FISTS, "and stays there")
	v.wait(0.5)
	pick.call(WeaponDB.PISTOL)
	check(st.slot == WeaponDB.PISTOL, "a pistol can be used all the same")
	v.wait(0.5)
	pick.call(WeaponDB.FISTS)
	v.tap(InputCmd.TAKE)
	v.wait(0.1)
	check(v.p.cargo == null and not st.carries and v.p.body.holds == 0 and st.slot == WeaponDB.SHOTGUN, "with empty hands they have what they had before")
	# It stands beside them, where one can get at it: not in a wall, and not in the air.
	var bad := PackedStringArray()
	var many := 0
	for k in range(0, _plan.spots.size(), 11):
		for turn in 4:
			var at := _plan.spots[k] + Basis(Vector3.UP, turn * PI * 0.5) * Vector3(0.0, 0.0, 1.5)
			var free := _plan.push_out(at.x, at.z, FootMotor.RADIUS, at.y + 0.3, at.y + FootMotor.HEIGHT)
			var g := _plan.ground(free.x, free.y, at.y + 1.0)
			if g.y == Island.WATER or absf(g.x - at.y) > 0.5:
				continue
			st.pos = Vector3(free.x, g.x, free.y)
			st.yaw = turn * PI * 0.5
			st.grounded = true
			many += 1
			var put := v.game.runs.beside(v.p)
			var h := _plan.ground(put.x, put.z, put.y + 0.3)
			if put.distance_to(st.pos) > 0.9 or absf(h.x - put.y) > 0.05 or _plan.push_out(put.x, put.z, 0.1, put.y + 0.3, put.y + 0.5).distance_to(Vector2(put.x, put.z)) > 0.08: # it may stand on a step
				bad.append("%s beside %s" % [put, st.pos])
	check(many > 60 and bad.is_empty(), "of %d that are put down each stands well: %s" % [many, ", ".join(bad)])
	_over(v)


## It can go into a trunk, and there it stays until somebody takes it out again.
func test_a_case_in_the_trunk() -> void:
	var v := _visit()
	v.p.protect_until = 1 << 40
	var runs := v.game.runs
	var from := _road()
	var crate := runs._leave(from, false)
	crate.goal = _near_spot(from, 900.0)
	crate.pay = 400
	v.put(from)
	var car := _give_car(v, CarDB.HERON)
	_set_down(v, car, from + Vector3(6, 0, 0))
	runs.take(v.p)
	var h := v.p.haul
	check(v.p.cargo == crate and h != null, "somebody has it")
	v.p.cargo_until -= 25 * GameServer.RATE
	var due := v.p.cargo_until
	# Anywhere else it is only put down.
	v.put(CarMotor.foot(car.st) + car.st.forward() * 4.0)
	check(runs.trunk_at(v.p) == null, "before the car there is no trunk")
	v.put(CarMotor.trunk(car.st))
	check(runs.trunk_at(v.p) == car, "but behind it")
	v.tap(InputCmd.TAKE)
	check(v.p.cargo == null and not v.p.body.st.carries and runs.holds(car) and v.p.haul == h and h.crate.car == car and h.due == due, "E puts it in there, and the clock goes on")
	check(h.crate.pay == 400 and h.crate.goal == crate.goal and v.p.body.st.busy > 0.5, "it is the same, and that takes a moment")
	var w := StreamPeerBuffer.new()
	w.data_array = v.game._drops_packet()
	w.seek(1)
	var told := []
	for k in w.get_u8():
		var d := [w.get_u16(), Protocol.get_v3(w), w.get_u16(), w.get_u8(), w.get_u16()]
		told.append(d)
	var there: Array = told.filter(func(d: Array) -> bool: return d[0] == car.eid)
	check(there.size() == 1 and there[0][3] == Protocol.CARGO | Protocol.IN_TRUNK, "everybody is told which car it is in")
	check(v.game.ents.values().all(func(e: Ent) -> bool: return not (e is Crate) or e != h.crate), "and it stands nowhere else")
	v.wait(1.0)
	v.tap(InputCmd.TAKE)
	check(v.p.cargo != null and v.p.cargo.pay == 400 and not runs.holds(car) and v.p.cargo_until == due and v.p.haul == h, "E takes it out again, and the clock is the same")
	v.wait(1.0)
	# Whoever gets in with it has it in the trunk.
	v.put(_door(car, 0))
	v.game._use(v.p)
	check(v.p.body.car == car and v.p.cargo == null and runs.holds(car) and v.p.haul == h and h.due == due, "whoever gets in puts it into the trunk")
	check(v.game.hauls.led(h), "and is known to drive it")
	# One has to get out, take it out and walk in with it.
	var had := v.p.cash
	var goal := h.crate.goal
	_set_down(v, car, goal)
	v.wait(0.8)
	check(v.p.cash == had and v.p.haul == h and runs.holds(car), "by car one delivers nothing")
	_set_down(v, car, goal + Vector3(8, 0, 0))
	v.game._leave_car(v.p.body)
	v.wait(0.6)
	v.put(goal)
	v.wait(0.6)
	check(v.p.cash == had and v.p.haul == h, "nor with empty hands")
	v.put(CarMotor.trunk(car.st))
	runs.take(v.p)
	check(v.p.cargo != null and v.p.cargo_until == due, "out of the trunk")
	v.put(goal + Vector3(Runs.DOOR + 0.9, 0, 0))
	v.wait(0.6)
	check(v.p.cargo != null and v.p.cash == had, "a few steps off is not there")
	v.put(goal + Vector3(Runs.DOOR - 0.4, 0, 0))
	v.wait(0.2)
	check(v.p.cargo == null and v.p.haul == null and v.p.cash >= had + 400, "and there it pays: %d" % (v.p.cash - had))
	check(runs.brought.size() == 1 and runs.brought[0].pos.distance_to(goal) < Runs.DOOR + 1.0 and v.game.ents.has(runs.brought[0].eid), "it stands there")
	v.tap(InputCmd.TAKE)
	check(v.p.cargo == null, "but not for taking")
	v.game.tick += Runs.STANDS
	v.wait(0.6)
	check(runs.brought.is_empty(), "and not for ever")
	_over(v)


## What becomes of it with the car.
func test_a_case_goes_with_the_car() -> void:
	var v := _visit(true)
	v.p.protect_until = 1 << 40
	var runs := v.game.runs
	var from := _road()
	var thief := _another(v, 12, from + Vector3(40, 0, 0))
	thief.protect_until = 1 << 40
	var packed := func() -> Car: # a car with their cargo in it
		v.p.cargo = null
		if v.p.haul != null:
			v.game.hauls.end(v.p.haul)
		if v.p.body.car != null:
			v.game._leave_car(v.p.body)
		var c := runs._leave(from, false)
		c.goal = _near_spot(from, 900.0)
		v.p.body.st.busy = 0.0
		v.put(from)
		var car := _give_car(v, CarDB.HERON)
		_set_down(v, car, from + Vector3(6, 0, 0))
		runs.hand(v.p, c)
		runs.stow(v.p, car)
		return car
	# Somebody drives away with it, and takes it out.
	var car: Car = packed.call()
	var h := v.p.haul
	_bring(thief, _door(car, 0))
	v.game._use(thief)
	check(thief.body.car == car and runs.holds(car) and v.p.haul == h and not v.game.hauls.led(h), "another one has the car, and they are still after it")
	_set_down(v, car, from + Vector3(120, 0, 0))
	v.wait(0.6)
	check(h.crate.pos.distance_to(car.pos) < 1.0 and h.crate.by == thief.body, "it goes where the car goes")
	v.game._leave_car(thief.body)
	v.wait(1.0)
	_bring(thief, CarMotor.trunk(car.st))
	thief.body.st.busy = 0.0
	runs.take(thief)
	check(thief.cargo != null and v.p.haul == null and thief.haul != null, "whoever takes it out has it")
	runs.drop(thief)
	# It is not for the garage.
	car = packed.call()
	check(v.game.fleet._bars(v.p, null, car).contains("cargo") or v.p.level() > 0, "a car with cargo in it is not put away: %s" % v.game.fleet._bars(v.p, null, car))
	# It burns.
	car.st.dead = true
	v.wait(0.6)
	check(not runs.holds(car) and v.p.haul == null and not runs.crates.any(func(c: Crate) -> bool: return c.car != null), "it burns with the car")
	# Somebody clears the car away.
	car = packed.call()
	v.game.remove(car)
	v.game.loose.erase(car)
	v.wait(0.6)
	check(v.p.haul != null and v.p.haul.crate != null and v.p.haul.crate.car == null and v.game.ents.has(v.p.haul.crate.eid), "without the car it stands there")
	# It is too late for it.
	car = packed.call()
	v.p.haul.due = v.game.tick + 10
	v.wait(1.2)
	check(v.p.haul == null and not runs.holds(car), "nobody drives about with it for ever")
	# Cars that somebody has cargo in are not cleared away while nobody is near.
	car = packed.call()
	car.left_at = v.game.tick - 1000000
	_bring(v.p, from + Vector3(2500, 0, 0))
	_bring(thief, from + Vector3(2500, 0, 20))
	v.game._clear_wrecks()
	check(not car.gone and runs.holds(car), "it is not cleared away")
	# They are arrested, and it is with the police.
	car = packed.call()
	v.p.drove = car
	v.p.body.st.busy = 0.0
	v.p.protect_until = 0
	v.game.arrest(v.p)
	check(v.p.job is Jail and v.p.haul == null and not runs.holds(car) and runs.crates.any(func(c: Crate) -> bool: return c.yard >= 0 and c.lost_by == v.p), "when they are arrested it goes to the station with the car")
	_over(v)


## Every car has room for it, and what has a lid opens it.
func test_every_car_has_a_trunk() -> void:
	for m in CarDB.COUNT:
		var boot := CarShape.boot_of(m)
		var lip := CarShape.lip_of(m)
		var back := CarDB.HALF_LONG[m]
		check(boot.z > 0.4 and boot.z < back - 0.1 and absf(boot.x) < 0.6 and boot.y > 0.2 and boot.y < 1.7 and lip >= boot.y - 0.05 and lip < 1.7, "%s: the case stands at %s, and goes over %.2f" % [CarDB.NAMES[m], boot, lip])
		var a: Array = CarKit.read().cars[m].near[0]
		var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
		var uv2: PackedVector2Array = a[Mesh.ARRAY_TEX_UV2]
		var n := 0
		var hinged := true
		for i in uv.size():
			if uv[i].y > 5.5 and uv[i].y < 10.5:
				n += 1
				hinged = hinged and uv[i].y < 9.5 and uv2[i].length() < back + 2.0
		check((n > 50) == CarDB.has_lid(m) and hinged, "%s: %d corners move with the lid" % [CarDB.NAMES[m], n])


## A taxi to a town, from wherever one stands, for money.
func test_taxis_take_one_there() -> void:
	var stops := TaxiStops.all(_plan)
	check(stops.size() == TaxiStops.WHERE.size() and stops.size() == 16, "%d stops" % stops.size())
	var bad := PackedStringArray()
	for s in stops:
		var mid := Vector2.INF
		for n: Array in _plan.names:
			if n[0] == s.name:
				mid = Vector2(n[1], n[2])
		var g := _plan.ground(s.at.x, s.at.z, s.at.y + 1.0)
		if not mid.is_finite() or mid.distance_to(Vector2(s.at.x, s.at.z)) > (1000.0 if s.name.ends_with("Airport") else 420.0):
			bad.append("%s is far from it: %s" % [s.name, s.at])
		elif g.y == Island.WATER or absf(g.x - s.at.y) > 0.05 or _plan.push_out(s.at.x, s.at.z, 0.5, s.at.y + 0.3, s.at.y + 1.8).distance_to(Vector2(s.at.x, s.at.z)) > 0.05:
			bad.append("%s is no place to stand: %s" % [s.name, s.at])
		elif _plan.road_room(s.at.x, s.at.z) < -1.6 or _plan.room_at(s.at) >= 0:
			bad.append("%s is in the road or in a house: %s" % [s.name, s.at])
		elif not s.name.ends_with("Airport") and _plan.road_room(s.at.x, s.at.z) > 0.8:
			bad.append("%s is off the road: %s" % [s.name, s.at])
	check(bad.is_empty(), "each is where one can stand: %s" % ", ".join(bad))
	var v := _visit()
	var all := range(stops.size())
	v.put(_plan.clinics[1])
	v.p.body.st.grounded = true
	v.p.cash = 5000
	var cost := TaxiStops.price(v.p.body.pos, stops[9])
	check(cost > 80 and cost < 1000, "a ride to %s is %d" % [stops[9].name, cost])
	for k: int in all: # to each of them in turn, and there one stands and does not fall
		var had := v.p.cash
		var due := TaxiStops.price(v.p.body.pos, stops[k])
		v.p.last_hurt = -10000
		v.p.cash = 5000
		v.game._ride_taxi(v.p, k)
		if v.p.cash != 5000 - due:
			bad.append("no ride to %s" % stops[k].name)
			continue
		v.wait(0.4)
		if v.p.body.pos.distance_to(stops[k].at) > 1.5 or not v.p.body.st.grounded or v.p.body.st.health < 100:
			bad.append("%s: they are at %s" % [stops[k].name, v.p.body.pos])
		had = v.p.cash
	check(bad.is_empty(), "one gets to each of them: %s" % ", ".join(bad))
	# When there is none.
	var at := v.p.body.pos
	var st := v.p.body.st
	var no := func(what: String) -> void:
		var had := v.p.cash
		v.game._ride_taxi(v.p, 0)
		check(v.p.cash == had and v.p.body.pos.distance_to(stops[0].at) > 50.0, "no taxi %s" % what)
	v.game._ride_taxi(v.p, 200)
	v.p.cash = 30
	no.call("without money")
	v.p.cash = 5000
	v.p.heat = ServerPlayer.STARS[0] + 5.0
	no.call("while the police are after one")
	v.p.heat = 0.0
	v.p.last_hurt = v.game.tick
	no.call("in the middle of a fight")
	v.p.last_hurt = -10000
	st.grounded = false
	no.call("in midair")
	st.grounded = true
	v.p.cargo = Crate.new()
	v.p.haul = Haul.new()
	v.p.haul.by = v.p
	v.p.haul.who.append(v.p)
	no.call("with cargo")
	v.p.cargo = null
	var car := _aboard(v, v.p, CarDB.HERON, at)
	no.call("out of a car")
	v.game._leave_car(v.p.body)
	st.grounded = true
	st.car = 0
	v.game._ride_taxi(v.p, 0)
	check(v.p.body.pos.distance_to(stops[0].at) < 1.5 and car != null, "and with nothing in the way there is one")
	_over(v)


## Cargo that several take there together: who is in on it, who can go on with it, and who is paid.
func test_cargo_together() -> void:
	var v := _visit()
	var crate: Crate = v.game.runs.crates[0]
	var jobs := v.game.jobs
	var near := _another(v, 12, crate.pos + Vector3(4, 0, 0))
	var far := _another(v, 13, crate.pos + Vector3(900, 0, 0))
	var other := _another(v, 14, crate.pos + Vector3(-600, 0, 0))
	var thief := _another(v, 15, crate.pos + Vector3(-700, 0, 0))
	for q: ServerPlayer in v.game.players.values():
		q.protect_until = 1 << 40
	jobs._one_crew(near, v.p)
	jobs._one_crew(far, v.p)
	v.put(crate.pos)
	v.tap(InputCmd.TAKE)
	var h := v.p.haul
	check(h != null and h.who == [v.p, near] and near.cargo == null, "whoever of the crew is there is in on it")
	check(far.haul == null and far.asked.get(v.p.body.eid) == h and other.asked.is_empty(), "the others of the crew are invited, and nobody else")
	jobs.asks(far, Jobs.JOIN, v.p.body.eid)
	check(far.haul == h and far.asked.is_empty(), "they say yes")
	jobs.asks(near, Jobs.ASK, other.body.eid)
	check(other.asked.get(near.body.eid) == h, "anybody can be invited, by any of them")
	jobs.asks(other, Jobs.JOIN, near.body.eid)
	check(other.haul == h and h.who.size() == 4, "and comes along")
	check(jobs._bars(other, _offer(v, "dive_farm")) != "", "nothing else can be begun meanwhile")
	# One puts it down, and another one goes on with it. The clock does not stop for that.
	v.p.cargo_until -= 20 * GameServer.RATE
	var due := v.p.cargo_until
	v.tap(InputCmd.TAKE)
	check(v.p.cargo == null and v.p.haul == h and h.by == null and h.crate != null and h.due == due, "it lies there, and is still theirs")
	_bring(near, h.crate.pos)
	v.game.runs.take(near)
	check(near.cargo != null and near.cargo_until == due and h.by == near and h.who.size() == 4, "another one of them picks it up")
	near.protect_until = 0
	v.game.hurt(near.body, 500.0, null, near.body.pos)
	v.wait(0.6)
	check(near.cargo == null and near.haul == h and h.by == null, "and loses it as they die")
	var lies := h.crate.pos
	v.put(lies)
	v.game.runs.take(v.p)
	check(v.p.cargo != null and h.by == v.p, "the first one has it again")
	# One leaves, and there they are.
	jobs.asks(far, Jobs.QUIT, 0)
	check(far.haul == null and h.who.size() == 3, "one can leave them")
	jobs.asks(v.p, Jobs.ASK, far.body.eid)
	jobs.asks(far, Jobs.JOIN, v.p.body.eid)
	var goal := v.p.cargo.goal
	var pay := v.p.cargo.pay
	var had := [v.p.cash, far.cash, other.cash]
	_bring(other, goal + Vector3(60, 0, 0))
	_bring(far, goal + Vector3(900, 0, 0))
	v.put(goal)
	v.wait(0.7)
	check(v.p.cash >= had[0] + pay and other.cash - had[2] == v.p.cash - had[0], "whoever is there is paid in full: %d and %d" % [v.p.cash - had[0], other.cash - had[2]])
	check(far.cash == had[1], "and nobody else")
	check([v.p, near, far, other].all(func(q: ServerPlayer) -> bool: return q.haul == null) and v.game.hauls.all.is_empty(), "then it is over for all of them")
	# Somebody else gets it.
	crate = v.game.runs._leave(_plan.spots[7], false)
	v.put(crate.pos)
	_bring(other, crate.pos + Vector3(2, 0, 0))
	_bring(thief, crate.pos + Vector3(-2, 0, 0))
	v.game.runs.take(v.p)
	jobs.asks(v.p, Jobs.ASK, other.body.eid)
	jobs.asks(other, Jobs.JOIN, v.p.body.eid)
	jobs.asks(v.p, Jobs.ASK, thief.body.eid)
	h = v.p.haul
	check(h != null and h.who.has(other) and thief.asked.size() == 1, "once more, and a third one only thinks about it")
	v.game.runs.drop(v.p)
	v.game.runs.take(thief)
	check(thief.cargo != null and thief.haul != h and v.p.haul == null and other.haul == null and thief.asked.is_empty(), "whoever is not in on it takes it away from them")
	thief.cargo_until = v.game.tick
	v.wait(0.7)
	check(thief.cargo == null and thief.haul == null, "too late is too late: %s %s %s %s" % [thief.cargo, thief.haul, thief.body.st.alive, thief.cargo_until - v.game.tick])
	# What one is told.
	crate = v.game.runs._leave(_plan.spots[9], false)
	v.put(crate.pos)
	v.game.runs.take(v.p)
	jobs.asks(v.p, Jobs.ASK, other.body.eid)
	jobs.asks(other, Jobs.JOIN, v.p.body.eid)
	v.game._on_gone(other.peer)
	check(v.p.haul != null and v.p.haul.who == [v.p] and v.p.cargo != null, "one of them has left the server, and the first goes on alone")
	v.game.runs.drop(v.p)
	check(v.p.haul == null, "and alone it is over once it is put down")
	_over(v)


static func _bring(q: ServerPlayer, at: Vector3) -> void:
	q.body.pos = at
	q.body.st.pos = at


## And somebody who rides with them.
func test_a_passenger_together() -> void:
	var v := _visit()
	v.p.protect_until = 1 << 40
	var f: Fare = null
	for at in _plan.spots:
		if f == null and not v.game.fares.curb(at).is_empty():
			f = _hail(v, at)
	var car := v.p.body.car
	var jobs := v.game.jobs
	v.tap(InputCmd.TAKE)
	v.wait(10.0)
	check(f.state == Fare.RIDES and v.p.haul != null, "somebody rides with them")
	var h := v.p.haul
	var q := _another(v, 12, car.pos + Vector3(300, 0, 0))
	jobs.asks(v.p, Jobs.ASK, q.body.eid)
	jobs.asks(q, Jobs.JOIN, v.p.body.eid)
	check(q.haul == h and q.fare == null, "another one comes along")
	# They take the wheel, and nothing is taken from anybody.
	_bring(q, car.pos + Vector3(3, 0, 0))
	car.riders[0] = null
	v.p.body.car = null
	v.p.body.st.car = 0
	_take_wheel(v, q, car)
	v.wait(0.3)
	check(v.p.fare == f and f.by == v.p and q.haul == h and q.fare == null, "they can drive, and it stays the same ride")
	# Whoever had them is far away, or dead. The other one goes on.
	v.put(car.pos + Vector3(200, 0, 0))
	v.wait(0.2)
	check(f.state == Fare.RIDES and q.fare == f and v.p.fare == null and h.by == q and v.p.haul == h, "one stays behind, and the other one looks after them")
	var had := [v.p.cash, q.cash]
	_bring(v.p, f.goal + Vector3(20, 0, 0))
	_set_down(v, car, f.goal, car.yaw)
	v.wait(0.2)
	check(v.p.cash - had[0] >= f.pay and q.cash - had[1] == v.p.cash - had[0], "both are paid in full: %d and %d of %d" % [v.p.cash - had[0], q.cash - had[1], f.pay])
	check(v.p.haul == null and q.haul == null and v.game.fares.all.is_empty(), "and it is over")
	_over(v)


func test_cargo_comes_and_goes() -> void:
	var v := _visit()
	var runs := v.game.runs
	for k in 2:
		v.friends.append(_greet(v.game, 12 + k, "Friend %d" % k))
	v.friends[0].body.pos = _plan.quay_spots[0]
	var came := {} # number -> [when it turned up, until when it was to stay]
	var gone: Array[float] = []
	var most := 0
	var few := 0
	var tides := 0
	var people := 0
	var crowded := 0
	var wrong := ""
	var minutes := 180
	for t in minutes * 120: # as often as the game looks after it
		v.game.tick += NetConfig.TICK_RATE / 2
		runs.step()
		v.game.fares.step(0.0)
		var there := {}
		for f in v.game.fares.all:
			there[f.a.p.eid] = true
			if not came.has(f.a.p.eid):
				came[f.a.p.eid] = [v.game.tick, f.until]
				people += 1
		for c in runs.crates:
			there[c.eid] = true
			if not came.has(c.eid):
				came[c.eid] = [v.game.tick, c.until]
				tides += int(c.tide)
				if c.until - v.game.tick < 10 * 60 * NetConfig.TICK_RATE:
					wrong = "one stays for only %.1f minutes" % ((c.until - v.game.tick) / 3600.0)
		for eid: int in came.keys():
			if not there.has(eid):
				if absi(v.game.tick - came[eid][1]) > NetConfig.TICK_RATE:
					wrong = "one was gone %d s off its time" % ((v.game.tick - came[eid][1]) / 60)
				gone.append((v.game.tick - came[eid][0]) / 3600.0)
				came.erase(eid)
		var about := runs.crates.size() + v.game.fares.all.size()
		most = maxi(most, about)
		crowded = maxi(crowded, v.game.fares.all.size())
		few += int(about < 3)
	check(most == Runs.MOST, "never more than %d at once: %d" % [Runs.MOST, most])
	check(wrong == "", "each is there as long as it says: %s" % wrong)
	check(gone.size() > 30 and gone.max() < 15.1, "and then it is gone: %d of them, after %.1f to %.1f minutes" % [gone.size(), gone.min(), gone.max()])
	check(few < minutes * 120 / 10, "there is nearly always some about: too little for %d of %d minutes" % [few / 120, minutes])
	check(tides >= 9, "and the tide brings some: %d times" % tides)
	check(crowded == Fares.MOST and people > 10 and people < gone.size() * 0.6, "some of it are people: %d, never more than %d at once" % [people, crowded])
	# What somebody has in their hands counts too.
	while runs.crates.size() + v.game.fares.many() < Runs.MOST:
		v.game.tick += NetConfig.TICK_RATE / 2
		runs.step()
		v.game.fares.step(0.0)
	var c: Crate = runs.crates[0]
	var until := c.until
	c.goal = v.p.body.pos + Vector3(900, 0, 0) # now and then it was wanted right where they stand
	runs.hand(v.p, c)
	v.p.cargo_until = 1 << 40
	for t in 20 * 120:
		v.game.tick += NetConfig.TICK_RATE / 2
		runs.step()
		v.game.fares.step(0.0)
		most = maxi(most, runs.crates.size() + v.game.fares.many() + 1)
	check(most == Runs.MOST, "nor with what somebody carries: %d" % most)
	runs.drop(v.p)
	c = runs.crates[-1]
	check(until < v.game.tick and c.until == v.game.tick + Runs.DROPPED_STAYS, "what is put down stays for a while")
	runs.hand(v.p, c)
	c.until = v.game.tick + 9 * 3600
	runs.drop(v.p)
	check(runs.crates[-1].until == v.game.tick + 9 * 3600, "and no shorter than it would have")
	# And everybody is told how long.
	var r := StreamPeerBuffer.new()
	r.data_array = v.game._drops_packet()
	r.get_u8()
	check(r.get_u8() == runs.crates.size() + v.game.fares.all.size(), "all of them are told of")
	for f in v.game.fares.all:
		check(r.get_u16() == f.a.p.eid and Protocol.get_v3(r).distance_to(f.a.p.pos) < 0.1 and r.get_u16() == f.pay and r.get_u8() == Protocol.RIDER, "people with where they stand and what they pay")
		r.get_u16()
	for k in runs.crates:
		r.get_u16()
		Protocol.get_v3(r)
		r.get_u16()
		r.get_u8()
		check(absi(r.get_u16() - (k.until - v.game.tick) / 60) <= 1, "and how long they stay")
	check(Hud.lasts(12.4 * 3600) == "13 min" and Hud.lasts(85 * 60) == "1:25" and Hud.lasts(-5) == "0:00", "which is said in plain words")
	_over(v)


## Somebody who waits near there, and whoever plays in a car that has stopped next to them.
func _hail(v: Visit, near: Vector3, model := CarDB.SKIFF) -> Fare:
	for other in v.game.fares.all.duplicate():
		v.game.remove(other.a.p)
	v.game.fares.all.clear()
	var out: Array = v.game.fares.curb(near)
	if out.is_empty() or not v.game.fares.turns_up(near):
		return null
	var f: Fare = v.game.fares.all[0]
	if v.p.body.car == null:
		_aboard(v, v.p, model, out[2])
	v.p.body.car.st.vel = Vector3.ZERO
	_set_down(v, v.p.body.car, out[2], _graph.closest_lane(out[2]).heading(_graph.lane_s(_graph.closest_lane(out[2]), _graph.road_near(out[2])[1])))
	return f


func test_somebody_needs_a_ride() -> void:
	var v := _visit()
	v.p.protect_until = 1 << 40
	v.game.traffic.allowed = 0 # nobody runs into a car that is put down in the middle of the road
	for c in v.game.traffic.cars.duplicate():
		v.game.remove(c)
	# Where they stand: at the curb, next to a road that a car can stop on.
	var places: Array[Vector3] = []
	var bad := ""
	for at in _plan.spots:
		var c := v.game.fares.curb(at)
		if c.is_empty():
			continue
		places.append(at)
		var room := _plan.road_room(c[0].x, c[0].z)
		if room > -0.5 or room < -3.5 or Job.flat(c[0], c[2]) > 9.0:
			bad = "%s stands %.1f m from where the sidewalk ends, %.1f m from the lane" % [c[0], room, Job.flat(c[0], c[2])]
		if _plan.push_out(c[0].x, c[0].z, 0.4, c[0].y + 0.3, c[0].y + 1.8).distance_to(Vector2(c[0].x, c[0].z)) > 0.05:
			bad = "%s is inside something" % c[0]
	check(places.size() > _plan.spots.size() / 3 and bad == "", "there are %d places at a curb: %s" % [places.size(), bad])
	# They get in, wherever that is.
	var slow := 0.0
	var many := 0
	var stuck := PackedStringArray()
	for k in 30:
		var f := _hail(v, places[k * places.size() / 30])
		if f == null:
			continue
		many += 1
		v.tap(InputCmd.TAKE)
		var t := 0.0
		while f.state == Fare.COMES and t < 30.0 and v.game.fares.all.has(f):
			v.wait(0.1)
			t += 0.1
		if f.state == Fare.COMES and not v.game.fares.all.has(f): # cars have crashed right there, and they ran
			many -= 1
			v.p.fare = null
			continue
		slow = maxf(slow, t)
		if f.state != Fare.RIDES:
			stuck.append(str(f.a.p.pos.round()))
		else:
			v.p.body.car.riders[f.a.p.st.seat] = null
			f.a.p.car = null
		v.p.fare = null
	check(many >= 20 and stuck.is_empty() and slow < 12.0, "%d of them get in, after %.1f s at most%s" % [many, slow, ", but not at " + ", ".join(stuck) if not stuck.is_empty() else ""])
	# And want to be somewhere, in time and in one piece.
	var f := _hail(v, places[5])
	var car := v.p.body.car
	check(v.game.fares.hails(v.p) == f, "one that stops next to them can take them")
	car.st.vel = car.st.forward() * 8.0
	check(v.game.fares.hails(v.p) == null, "one that drives past cannot")
	car.st.vel = Vector3.ZERO
	v.tap(InputCmd.TAKE)
	check(v.p.fare == f and f.state == Fare.COMES, "E, and they come")
	v.wait(10.0)
	check(f.state == Fare.RIDES and f.a.p.car == car and f.a.p.st.seat == 1, "they sit beside whoever drives")
	check(v.game.jobs._bars(v.p, _offer(v, "dive_farm")) != "", "nothing else can be begun meanwhile")
	var had := v.p.cash
	car.st.vel = car.st.forward() * 12.0
	v.game.crash.jolt(car, car.st.vel + car.st.forward() * 9.0)
	v.wait(0.1)
	check(f.state == Fare.RIDES and f.shaken == (f.a.p.st.health < 100), "a bump is not the end of it: %d" % f.a.p.st.health)
	f.shaken = false
	f.a.p.st.health = 100
	car.st.vel = Vector3.ZERO
	_set_down(v, car, f.goal, car.yaw)
	v.wait(0.2)
	check(v.p.fare == null and f.a.p.car == null and v.p.cash > had + f.pay, "there they pay %s, and something extra: %d" % [f.pay, v.p.cash - had - f.pay])
	check(v.game.crowd.walkers.has(f.a.p) and not v.game.fares.all.has(f), "and go their own way")
	# Hurt on the way.
	f = _hail(v, places[9])
	v.tap(InputCmd.TAKE)
	v.wait(10.0)
	check(f.state == Fare.RIDES, "the next one is in")
	had = v.p.cash
	v.game.crash.jolt(car, car.st.vel + car.st.forward() * 17.0)
	v.wait(0.2)
	check(v.p.fare == null and v.p.cash == had and f.a.p.st.alive and f.a.p.car == null, "whoever is hurt gets out, and pays nothing: %d" % f.a.p.st.health)
	# Too late, and set down on the way.
	f = _hail(v, places[14])
	v.tap(InputCmd.TAKE)
	v.wait(10.0)
	v.tap(InputCmd.TAKE)
	check(v.p.fare == null and f.state == Fare.WAITS and f.a.p.car == null and v.game.fares.waiting() == [f], "E lets them out, and they wait again")
	v.wait(6.0)
	v.tap(InputCmd.TAKE)
	v.wait(10.0)
	check(f.state == Fare.RIDES, "for whoever comes next")
	f.due = v.game.tick
	v.wait(0.2)
	check(v.p.fare == null and v.p.cash == had and not v.game.fares.all.has(f), "too late pays nothing: %d" % (v.p.cash - had))
	# Somebody else takes the car with them in it.
	f = _hail(v, places[20])
	v.tap(InputCmd.TAKE)
	v.wait(10.0)
	var q := _another(v, 12, car.pos + Vector3(3, 0, 0))
	car.riders[0] = null
	v.p.body.car = null
	v.p.body.st.car = 0
	_take_wheel(v, q, car)
	v.wait(0.2)
	check(v.p.fare == null and q.fare == f, "whoever drives off with them has them")
	v.game.hurt(q.body, 500.0, null, q.body.pos)
	v.wait(0.5)
	check(q.fare == null and f.a.p.car == null, "and if they die, nobody has")
	# Shots nearby are not what one waits next to.
	f = _hail(v, places[25])
	v.game.crowd.scare(f.a.p.pos + Vector3(8, 0, 0), 45.0)
	check(not v.game.fares.all.has(f), "they run from shots")
	_over(v)


## People of a mission and passengers do not walk through what is parked in their way.
func test_people_walk_round_parked_cars() -> void:
	var v := _visit()
	var l := _city_lane(400)
	var from := l.place(l.length * 0.3)
	var to := l.place(l.length * 0.3 + 14.0)
	var way := (to - from).normalized()
	var side := Vector3(-way.z, 0, way.x)
	v.put(from + side * 5.0)
	for c in v.game.traffic.cars.duplicate():
		v.game.remove(c)
	for model: int in [CarDB.HERON, CarDB.BARROW]:
		for turned: float in [0.0, PI / 2.0]:
			var row: Array[Car] = []
			for k in range(-1, 2 if turned == 0.0 else 1): # that way three would shut the street
				var apart := (CarDB.HALF_WIDE[model] if turned == 0.0 else CarDB.HALF_LONG[model]) * 2.0 + 0.3
				row.append(v.game.put_car(model, 1, from.lerp(to, 0.5) + side * apart * k, atan2(-way.x, -way.z) + turned))
			var went := _walks(v, from, to, row)
			check(went[0] < 12.0, "round a row of the %s, %s, after %.1f s" % [CarDB.NAMES[model], "side by side" if turned == 0.0 else "one behind the other", went[0]])
			check(went[1] > -0.05, "and not through them: %.2f m" % went[1])
			for c in row:
				v.game.remove(c)
	_over(v)


## Sends somebody of a mission there on foot: the seconds that takes, 20 if they never get
## there, and how deep they have been in one of those cars.
func _walks(v: Visit, from: Vector3, to: Vector3, cars: Array[Car]) -> Array[float]:
	var p := Person.new()
	p.role = Person.WALKER
	p.st.pos = from
	p.st.grounded = true
	p.pos = from
	v.game.add(p)
	var a := Actor.new(v.game, p)
	a.goal = to
	var inside := 0.0
	var t := 0.0
	while not a.there() and t < 20.0:
		v.wait(0.05)
		a.step(0.05)
		t += 0.05
		for c in cars:
			inside = minf(inside, CarMotor.off_from(c.st, p.pos) - FootMotor.RADIUS)
	v.game.remove(p)
	return [t, inside]


## Two ways between parked cars are as good as equal, and from either of them one sees what
## is in the way there, and not any more what is in the other. Nobody walks to and fro
## between them for ever.
func test_nobody_walks_to_and_fro() -> void:
	var v := _visit()
	var strip: Array = _plan.runways[0]
	var mid := Vector3(strip[1], _plan.ground_y(strip[1], strip[2]), strip[2])
	v.put(mid + Vector3(12, 0, 0))
	# Two rows of parked cars along a street, and between them a truck that stands askew.
	var row: Array[Car] = []
	for c: Array in [[CarDB.ARMORED, 0.0, 0.0, 0.0, -1.0], [6, -3.93, 3.07, -0.374, 0.927], [7, 1.47, 6.51, 0.374, -0.927], [13, 7.46, -18.44, -0.375, 0.927], [10, 4.66, -11.55, -0.375, 0.927]]:
		row.append(v.game.put_car(c[0], 1, mid + Vector3(c[1], 0, c[2]), atan2(-c[3], -c[4])))
	var slowest := 0.0
	var stuck := 0
	for k in 24:
		var car := v.game.put_car(6, 1, mid + Vector3(0.9 + 0.25 * (k % 6), 0, -5.6 + 0.25 * (k / 6)), atan2(0.375, -0.927))
		var t := _walks(v, mid + Vector3(1.0, 0, -7.9), mid + Vector3(0, 0, 3.99), row)[0]
		stuck += int(t >= 20.0)
		slowest = maxf(slowest, t)
		v.game.remove(car)
	check(stuck == 0, "%d of 24 never get to the back of the truck" % stuck)
	check(slowest < 9.0, "the slowest take %.1f s" % slowest)
	_over(v)


func test_stores() -> void:
	var v := _visit()
	v.p.cash = 1000
	v.put(_plan.spots[0])
	v.game._buy(v.p, Stores.code(Rooms.GUNS, 5))
	check(v.p.cash == 1000, "nothing is sold out in the street")
	v.at_till(Rooms.PETROL)
	v.game._buy(v.p, Stores.code(Rooms.GUNS, 5))
	check(v.p.cash == 1000 and v.p.body.st.owned & (1 << WeaponDB.SMG) == 0, "nor guns at a gas station")
	v.game._buy(v.p, Stores.code(Rooms.PETROL, 2))
	check(v.p.cash == 1000, "nor bandages to those who are well")
	v.p.body.st.health = 20
	v.game._buy(v.p, Stores.code(Rooms.PETROL, 2))
	var little := v.p.body.st.health
	check(little > 20 and little < 60 and v.p.cash < 1000, "bandages help a little: %d" % little)
	v.at_till(Rooms.DINER)
	v.game._buy(v.p, Stores.code(Rooms.DINER, 2))
	check(v.p.body.st.health == ActorState.MAX_HEALTH, "a steak helps a lot")
	v.p.cash = 1000
	v.p.body.st.owned = 1
	v.at_till(Rooms.GUNS)
	v.game._buy(v.p, Stores.code(Rooms.GUNS, 0))
	check(v.p.cash == 1000, "no ammunition for fists")
	v.game._buy(v.p, Stores.code(Rooms.GUNS, 5))
	check(v.p.cash == 100 and v.p.body.st.owned & (1 << WeaponDB.SMG) != 0, "a gun for its price")
	v.game._buy(v.p, Stores.code(Rooms.GUNS, 6))
	check(v.p.cash == 100 and v.p.body.st.owned & (1 << WeaponDB.SHOTGUN) == 0, "no money, no gun")
	v.game._buy(v.p, 255)
	check(v.p.cash == 100, "nonsense buys nothing")
	v.p.body.st.health = 10
	v.p.last_hurt = v.game.tick - 9 * GameServer.RATE
	v.wait(15.0)
	check(v.p.body.st.health == GameServer.HEALS_TO, "wounds heal by themselves, but only half: %d" % v.p.body.st.health)
	_over(v)


## In every store somebody stands behind the counter, with room to stand there, and near
## enough to whoever pays.
func test_every_store_has_a_clerk() -> void:
	var odd := PackedStringArray()
	var kinds := {}
	for r in _plan.room_ob.size():
		var style := _plan.ob_look[_plan.room_ob[r]] & 15
		kinds[style] = kinds.get(style, 0) + 1
		var a := _plan.posts[r * 3]
		var b := _plan.posts[r * 3 + 1]
		var out := _plan.posts[r * 3 + 2]
		if a.distance_to(b) < 0.8 or a.distance_to(b) > 40.0:
			odd.append("%s %d: %.1f m to go" % [Stores.NAMES[style], r, a.distance_to(b)])
		for k in 9:
			var at := a.lerp(b, k / 8.0)
			if _plan.push_out(at.x, at.z, 0.3, at.y + 0.3, at.y + 1.7).distance_to(Vector2(at.x, at.z)) > 0.02:
				odd.append("%s %d: no room to stand" % [Stores.NAMES[style], r])
				break
		var till := Vector3.INF
		for q: Vector3 in _plan.tills[style]:
			if q.distance_squared_to(a) < till.distance_squared_to(a):
				till = q
		var there := Geometry3D.get_closest_point_to_segment(till, a, b)
		if style in Stores.AT_COUNTER and (there.distance_to(till) > Stores.REACH - 0.5 or (till - there).dot(out) < 1.0 or not _plan.clear(there + Vector3(0, 1.5, 0), till + Vector3(0, 1.5, 0))):
			odd.append("%s %d: %.1f m from the till" % [Stores.NAMES[style], r, there.distance_to(till)])
	check(odd.is_empty() and kinds.size() == Stores.KINDS.size(), "room behind every counter: %s %s" % [kinds, odd])

	var v := _visit()
	for kind: int in Stores.KINDS:
		v.at_till(kind)
		v.wait(0.3)
		var room := _plan.room_at(v.p.body.pos)
		var who: Person = v.game.crowd.clerks.get(room)
		check(who != null and who.st.alive and who.role == Person.CLERK and Outfit.store_of(who.look) == kind, "somebody works in the %s" % Stores.NAMES[kind].to_lower())
		if who == null:
			continue
		var told := Remote.new()
		told.read_fixed(Protocol.reader(who.fixed), Protocol.PERSON)
		var o := Outfit.of(told.role, told.look, told.chosen)
		var wears: int = Outfit.AT_WORK[kind][0]
		check(o.above == (wears if o.sex == Outfit.MAN else Outfit.HERS.get(wears, wears)) and o.coat_colour() == Outfit.of(Person.CLERK, who.look).coat_colour(), "and wears what one wears there")
		v.wait(3.0)
		var d := v.p.body.pos - who.pos
		check(absf(wrapf(atan2(-d.x, -d.z) - who.yaw, -PI, PI)) < 0.25, "and looks at the customer")
	# One buys from them, and not from the other end of the store.
	v.at_till(Rooms.PETROL)
	var room := _plan.room_at(v.p.body.pos)
	var clerk: Person = v.game.crowd.clerks[room]
	v.p.cash = 100
	v.p.body.st.health = 20
	var till := v.p.body.pos
	v.put(_plan.room_door(room)[0])
	v.game._buy(v.p, Stores.code(Rooms.PETROL, 0))
	check(v.p.cash == 100, "one has to go up to them, %.1f m is too far" % v.p.body.pos.distance_to(clerk.pos))
	v.put(till)
	v.wait(1.0)
	v.game._buy(v.p, Stores.code(Rooms.PETROL, 0))
	check(v.p.cash == 97, "at the counter they sell")
	v.game.crowd.scare(v.p.body.pos, 45.0)
	v.wait(0.1)
	v.game._buy(v.p, Stores.code(Rooms.PETROL, 0))
	var w := StreamPeerBuffer.new()
	clerk.pack(w)
	w.seek(0)
	check(v.p.cash == 97 and Remote.Sample.read(w, 1).flags & Protocol.P_AIMS != 0, "frightened they have their hands up and sell nothing")
	v.wait(11.5)
	v.game._buy(v.p, Stores.code(Rooms.PETROL, 0))
	check(v.p.cash == 94, "until they have calmed down")
	# Thrown over the counter they come back behind it.
	clerk.shove(v.game.tick, _plan.posts[room * 3 + 2] * 5.0 + Vector3(0, 4.0, 0), 0.3)
	clerk.st.vel = clerk.shoved
	CarMotor.fall_over(clerk.st)
	var far := 0.0
	for k in 60:
		v.wait(0.2)
		far = maxf(far, (clerk.pos - _plan.posts[room * 3]).dot(_plan.posts[room * 3 + 2]))
	check((clerk.pos - _plan.posts[room * 3]).dot(_plan.posts[room * 3 + 2]) < 0.45 and clerk.st.alive, "thrown %.1f m they come back behind the counter" % far)
	v.game.hurt(clerk, 500.0, v.p, v.p.body.pos)
	v.game._buy(v.p, Stores.code(Rooms.PETROL, 0))
	v.wait(17.0)
	check(v.p.cash == 94 and not v.game.crowd.clerks.has(room), "nobody buys from the dead, and they do not lie there for ever")
	v.game.tick += Crowd.HIRE_TICKS
	v.wait(1.0)
	check(not v.game.crowd.clerks.has(room), "nobody takes over while one looks on")
	v.put(till + _plan.posts[room * 3 + 2] * 40.0)
	v.wait(1.0)
	check(v.game.crowd.clerks.has(room), "but soon there is somebody again")
	v.put(Vector3(0, 60, -4000))
	v.wait(1.5)
	check(v.game.crowd.clerks.values().all(func(p: Person) -> bool: return p.pos.distance_to(v.p.body.pos) < 180.0), "and none where nobody is")
	_over(v)


## Clothes and haircuts: paid for in the right store, seen by the others, and kept.
func test_new_looks() -> void:
	var word := "a word for the wardrobe"
	var v := _visit(false, word)
	v.p.cash = 1000
	var b := v.p.body
	var was := Outfit.of(Person.PLAYER, b.look)
	var suit := Outfit.of(Person.PLAYER, b.look)
	suit.above = Outfit.SUIT if was.above != Outfit.SUIT else Outfit.HOODIE
	suit.coat = 3
	var costs := suit.price(was, Rooms.CLOTHES)
	v.put(_plan.spots[0])
	v.game._wear(v.p, suit.pack())
	check(b.chosen == 0 and v.p.cash == 1000, "nobody changes in the street")
	v.put(_plan.tills[Rooms.HAIR][0])
	v.game._wear(v.p, suit.pack())
	check(b.chosen == 0 and v.p.cash == 1000, "nor at the hairdresser's")
	v.put(_plan.tills[Rooms.CLOTHES][0])
	v.p.cash = costs - 1
	v.game._wear(v.p, suit.pack())
	check(b.chosen == 0 and v.p.cash == costs - 1, "nor without the money")
	v.p.cash = 1000
	v.game._wear(v.p, suit.pack())
	check(b.chosen == suit.pack() and v.p.cash == 1000 - costs, "a new outfit for %d" % costs)
	v.wait(0.5)
	v.game._wear(v.p, suit.pack())
	check(v.p.cash == 1000 - costs, "which one does not pay for twice")
	var told := Remote.new()
	told.read_fixed(Protocol.reader(b.fixed), Protocol.PERSON)
	check(told.chosen == suit.pack(), "whoever meets them sees it")
	var hat := Outfit.of(Person.PLAYER, b.look, b.chosen)
	hat.hat = Outfit.CAP
	v.p.cash = 1000
	v.game._wear(v.p, hat.pack())
	v.wait(0.5)
	var left := v.p.cash
	hat.hat = Outfit.NO_HAT
	v.game._wear(v.p, hat.pack())
	check(left == (975 if suit.hat != Outfit.CAP else 1000) and v.p.cash == left and b.chosen == hat.pack(), "a hat costs something to put on and nothing to take off: %d, %d" % [left, v.p.cash])
	v.wait(0.5)
	v.put(_plan.tills[Rooms.HAIR][0])
	v.wait(0.5)
	var cut := Outfit.of(Person.PLAYER, b.look, b.chosen)
	cut.hair = Outfit.MOHAWK
	cut.hair_tint = 8
	v.p.cash = 1000
	v.game._wear(v.p, cut.pack())
	check(b.chosen == cut.pack() and v.p.cash < 1000 and v.p.cash > 850, "and a haircut: %d left" % v.p.cash)
	v.game._on_gone(11)
	v.game.ledger.save()
	v.game.queue_free()
	v = _visit(false, word)
	check(v.p.body.chosen == cut.pack(), "the next day one still has it")
	_over(v)


## One eats in the city, and there are clothes and haircuts to be had there.
func test_stores_are_where_people_are() -> void:
	var at_a_house := {}
	var outside := {}
	for r in _plan.room_ob.size():
		var look := _plan.ob_look[_plan.room_ob[r]]
		var by := at_a_house if Rooms.in_town(look) else outside
		by[look & 15] = by.get(look & 15, 0) + 1
	var food: int = at_a_house.get(Rooms.DINER, 0) + at_a_house.get(Rooms.BURGERS, 0)
	var far: int = outside.get(Rooms.DINER, 0) + outside.get(Rooms.BURGERS, 0)
	check(food >= 14 and far >= 4 and food > far, "%d places to eat in the city, %d outside" % [food, far])
	check(at_a_house.get(Rooms.CLOTHES, 0) >= 5 and at_a_house.get(Rooms.HAIR, 0) >= 6, "and clothes and hair: %s in the city, %s outside" % [at_a_house, outside])


## Of all the ways to a gun store none is short, but each part of the island has one.
func test_gun_stores_are_far_apart() -> void:
	var list: PackedVector3Array = _plan.tills[Rooms.GUNS]
	var least := 1e9
	for a in list.size():
		for b in a:
			least = minf(least, list[a].distance_to(list[b]))
	check(least > 1300.0, "%.0f m between the two nearest of %d" % [least, list.size()])


func test_windows_break() -> void:
	var v := _visit()
	v.p.protect_until = 0
	var r := 0
	while _plan.ob_look[_plan.room_ob[r]] & 15 != Rooms.PETROL:
		r += 1
	var first := _plan.room_panes[r]
	var pane := _plan.room_plan(r).panes[0]
	var mid := _plan.in_room(r, pane.at)
	var out := (_plan.in_room(r, pane.at + Vector3(pane.out.x, 0, pane.out.y)) - mid).normalized()
	check(_plan.pane_whole(first), "whole at first")
	var through := mid + out * 0.7
	v.put(Vector3(through.x, _plan.room_y[r], through.z))
	check(_plan.push_out(mid.x, mid.z, 0.3, _plan.room_y[r] + 0.6, _plan.room_y[r] + 1.7).distance_to(Vector2(mid.x, mid.z)) > 0.1, "nobody walks through it")
	v.p.body.st.yaw = atan2(out.x, out.z)
	var eye := PlayerSim.eye(v.p.body.st, null)
	v.game.fire(v.p.body, v.p, WeaponDB.FISTS, eye, [-out], -1.0, 1.0)
	check(not _plan.pane_whole(first) and v.game.panes.size() == 1, "a fist breaks the one in front of it and no other")
	check(_plan.push_out(mid.x, mid.z, 0.3, _plan.room_y[r] + 0.6, _plan.room_y[r] + 1.7).distance_to(Vector2(mid.x, mid.z)) < 0.1, "then one can climb through")
	var from := mid + out * 20.0
	v.game.fire(v.p.body, v.p, WeaponDB.PISTOL, from, [(_plan.in_room(r, _plan.room_plan(r).panes[1].at) - from).normalized()], -1.0, 1.0)
	check(not _plan.pane_whole(first + 1), "a bullet from afar too")
	v.game._break_panes(_plan.panes_near(mid, 13.0))
	check(v.game.panes.size() > 6, "and a blast all of them: %d" % v.game.panes.size())
	v.game._mend_panes()
	check(not _plan.pane_whole(first), "nobody mends it at once")
	v.game.tick += GameServer.PANE_TICKS + 1
	v.game._mend_panes()
	check(not _plan.pane_whole(first), "nor while somebody looks")
	v.put(_road() + Vector3(0, 0, 0))
	if v.p.body.pos.distance_to(mid) > 200.0:
		v.game._mend_panes()
		check(_plan.pane_whole(first) and v.game.panes.is_empty(), "but later")
	# Cars: a shot through a side window, and a fist.
	var car := _give_car(v)
	var s := Vector4(car.st.pos.x, car.st.pos.y, car.st.pos.z, car.yaw)
	var right := Vector3(cos(car.yaw), 0, -sin(car.yaw))
	var side: PackedVector3Array = CarGlass.panes(car.st.model)[2]
	var at := car.st.pos + ((side[0] + side[2]) * 0.5).rotated(Vector3.UP, car.yaw)
	var health := car.health
	v.game._hit_car(car, null, WeaponDB.PISTOL, at + right * 6.0, -right, 20.0)
	check(car.glass & 4 != 0 and car.health > health - 5.0, "a bullet breaks the window it goes through, not the car: %d" % car.glass)
	car.glass = 0
	v.game._hit_car(car, null, WeaponDB.PISTOL, car.st.pos + right * 6.0 + Vector3(0, -0.1, 0), -right, 20.0)
	check(car.glass == 0 and car.health < health - 5.0, "one into the door breaks none")
	v.game._hit_car(car, null, WeaponDB.FISTS, at + right * 0.9 + Vector3(0, 0.4, 0), -right, 10.0)
	check(car.glass & 4 != 0, "a fist does it as well: %d" % car.glass)
	check(s.w == car.yaw, "and the car stands where it stood")
	_over(v)


## Four people, four doors, and one car that only the first of them drives.
## Doors as wide as real ones, a seat within reach of each, and room for a head over it; and the
## wheel is where the hands of whoever drives are.
func test_doors_and_seats_fit() -> void:
	for m in CarDB.COUNT:
		var doors := CarShape.seams_of(m)
		var axles := CarShape.axles(m)
		check(doors.size() == (3 if CarDB.SEATS[m] == 4 and m != CarDB.FELL else 2), "%s has a door for every seat, the Fell one for two" % CarDB.NAMES[m])
		if not CarShape.has_box(m):
			check(doors[0] > axles.x + CarShape.wheel_r(m) * 0.8 and doors[-1] < axles.y + 0.1, "they are between the wheels: %.2f to %.2f of %.2f to %.2f" % [doors[0], doors[-1], axles.x, axles.y])
		for k in doors.size() - 1:
			var wide: float = doors[k + 1] - doors[k]
			check(wide > 0.78 and wide < 1.5, "door %d is %.2f m wide" % [k, wide])
		for seat in CarDB.SEATS[m]:
			var at := CarShape.seat_at(m, seat)
			var door := CarShape.door_of(m, seat)
			check(at.z > door.x + 0.3 and at.z < door.y + (0.2 if m != CarDB.FELL or seat < 2 else 0.8), "seat %d is behind its door: %.2f, that ends at %.2f" % [seat, at.z, door.y])
			var room := 9.0
			for v: Vector3 in BodyKit.seated(Outfit.like(0), m, seat)[Mesh.ARRAY_VERTEX]:
				if v.y > at.y + 0.5:
					room = minf(room, CarShape.top_at(m, (v.z / CarDB.HALF_LONG[m] + 1.0) * 0.5) - v.y)
			check(room > 0.02 or CarShape.is_open(m), "over the head on seat %d there is room: %.2f m" % [seat, room])
		var sits := BodyMoves.sitting(m, 0)
		for hand: Vector3 in [sits.hand_l, sits.hand_r]:
			var wheel := CarShape.steering(m)
			var shoulder := sits.at + Basis(Vector3.RIGHT, -sits.chest.x) * Vector3(signf(hand.x - wheel.x) * 0.185, 0.48, 0)
			check(hand.distance_to(wheel) < 0.25 and shoulder.distance_to(hand) < 0.56, "the hands are at the wheel, %.2f m from its middle, and that is not too far for an arm: %.2f m" % [hand.distance_to(wheel), shoulder.distance_to(hand)])


## The models and what the game reckons with are of one size, whichever level is drawn; and the same
## people do not get bent twice.
func test_the_vehicles_are_what_they_are_said_to_be() -> void:
	check(CarKit.read().cars.size() == CarDB.COUNT and CarShapes.ALL.size() == CarDB.COUNT, "there is a model for each")
	for m in CarDB.COUNT:
		var of: Dictionary = CarShapes.ALL[m]
		var half := Vector3(CarDB.HALF_WIDE[m], CarDB.HIGH[m], CarDB.HALF_LONG[m])
		check(half.distance_to(of.size) < 0.03 and absf(CarDB.BASE[m] - of.base) < 0.02 and absf(CarDB.TRACK[m] - of.track) < 0.02, "%s is as large as its model: %s and %s" % [CarDB.NAMES[m], half, of.size])
		var corners: Array[int] = []
		for level in 3:
			var mesh := CarKit.mesh(m, level)
			var box := mesh.get_aabb()
			corners.append(mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX].size() / 3)
			check(absf(box.position.z + half.z) < 0.16 and absf(box.end.z - half.z) < 0.16 and box.end.x > half.x - 0.06 and box.end.x < half.x + 0.3 and box.end.y > half.y - 0.06 and box.end.y < half.y + 0.2 and absf(box.position.y) < 0.06, "at level %d it fills %s to %s, but for mirrors and sirens" % [level, box.position, box.end])
		check(corners[0] < 20000 and corners[1] < 4000 and corners[2] < 420, "with %s triangles" % [corners])
		check(CarKit.toy(m)[Mesh.ARRAY_INDEX].size() / 3 < 160, "and %d as one of many" % (CarKit.toy(m)[Mesh.ARRAY_INDEX].size() / 3))
		check(CarGlass.panes(m).size() == CarGlass.MOST and not CarGlass.panes(m)[CarGlass.WINDSHIELD].is_empty() and CarAim.own_pane(m, 0) >= 0 and CarAim.own_pane(m, 1) >= 0, "it has a windshield and windows in front")
	var first := BodyKit.seated(Outfit.like(1), CarDB.PLOVER, 0)
	BodyKit.seated(Outfit.like(1), CarDB.HERON, 0)
	check(first[Mesh.ARRAY_VERTEX] == BodyKit.seated(Outfit.like(1), CarDB.PLOVER, 0)[Mesh.ARRAY_VERTEX], "whoever sits in one car after another looks the same")
	check(CarKit.level_at(5.0, 0) == (CarKit.NEAR if Settings.real_cars else CarKit.MID) and CarKit.level_at(40.0, 0) == CarKit.MID and CarKit.level_at(200.0, 0) == CarKit.FAR, "further off, a plainer one does")
	check(CarKit.level_at(CarKit.FROM[1] - 1.0, CarKit.FAR) == CarKit.FAR and CarKit.level_at(CarKit.FROM[1] - 1.0, CarKit.MID) == CarKit.MID, "and at the edge it stays what it was")


## Two ways to go, and nobody is ever between them for long.
func test_walking_is_not_running() -> void:
	check(FootMotor.WALK < Remote.WALKS_AT and FootMotor.AIMING < FootMotor.WALK, "who walks is not shown running")
	check(FootMotor.SPRINT > Remote.RUNS_AT and Crowd.HURRY > Remote.RUNS_AT, "and who runs is")
	var r := Remote.new()
	r.kind = Protocol.PERSON
	r.node = MeshInstance3D.new()
	for k in 60:
		r._walk(DT, FootMotor.WALK)
	check(r._run == 0.0, "a walk is all walk")
	for k in 15:
		r._walk(DT, FootMotor.SPRINT)
	check(r._run == 1.0, "a quarter of a second later it is all run")
	for k in 15:
		r._walk(DT, FootMotor.WALK)
	check(r._run == 0.0, "and back")
	r.node.free()


## On the recordings of how people walk and run: a foot on the ground stays where it is, at every speed, and
## no leg is too short for it.
func test_recorded_feet_stay_where_they_are() -> void:
	var img := Recorded.image()
	check(img.get_size() == Vector2i(Recorded.WIDTH, Recorded.CLIPS * 2 * Recorded.LINES), "nine recordings each of men and women: %s" % img.get_size())
	var odd := 0
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			c.a = 0.0 if y % Recorded.LINES in [5, 6] else c.a # (there it says how long it is)
			odd += int(not (is_finite(c.r) and is_finite(c.g) and is_finite(c.b) and is_finite(c.a)) or maxf(maxf(absf(c.r), absf(c.g)), maxf(absf(c.b), absf(c.a))) > 2.5)
	check(odd == 0, "%d numbers in them are nothing a body does" % odd)
	var slides := 0.0
	var short := 0.0
	var least := 1.0
	for sex in 2:
		for own: float in [0.1, 0.3, 0.6, 0.9]:
			for v: float in [0.6, 1.0, 1.3, 1.6, 2.2, 2.8, 4.0, 5.5, 7.4]:
				var run := 1.0 if v > 3.4 else 0.0
				var stride := Remote.stride_at(v, run)
				var much := Recorded.large(stride, run)
				for side in 2:
					var was := Vector4.ZERO
					var slid := 0.0
					var on := 0
					for i in 129:
						var foot := Recorded.going(sex == 1, own, 3 + side, i / 128.0, stride, run)
						var hips := Recorded.going(sex == 1, own, 0, i / 128.0, stride, run)
						if foot.y * much < 0.008:
							if i > 0 and was.y * much < 0.008:
								slid += absf((foot.z - was.z) * stride + stride / 128.0)
								on += 1
							var ankle := Recorded.rolled(foot.w * much) + Vector2(foot.z * stride, foot.y * much)
							short = maxf(short, ankle.distance_to(Vector2(-hips.z * much, 0.93 + hips.y * much - Recorded.sinks(stride, run))) - 0.8375)
						was = foot
					slides = maxf(slides, slid)
					least = minf(least, on / 128.0)
	check(slides < 0.11 and least > 0.12, "in a step a foot slides %.1f cm at most, and is down for %.0f%% of a stride at least" % [slides * 100.0, least * 100.0])
	check(short < 0.045, "the longest step is %.1f cm longer than the leg" % (short * 100.0))
	for run: float in [0.0, 1.0]:
		var at := Recorded.body(false, 0.3, 0.2, 1.4 + run, run)
		check(at.size() == 14 and at[5].y > 1.45 and at[5].y < 1.75 and absf(at[5].x) < 0.1, "and who falls while they go begins as they were: the head is at %s" % at[5])


## Bent down one is slow and hardly noticed, and lower; it ends with a jump, or by running.
func test_sneaking() -> void:
	var v := _visit()
	v.put(_road())
	for k in 60:
		v.step(InputCmd.SNEAK, 127)
	var st := v.p.body.st
	check(st.sneaks and absf(Vector2(st.vel.x, st.vel.z).length() - FootMotor.SNEAK) < 0.1, "one goes %.1f m/s" % st.vel.length())
	check(FootMotor.eyes(st) < FootMotor.EYE - 0.3 and v.p.body.brow().y < st.pos.y + 1.0 and v.p.body.stands_out() < 0.6, "lower than usual, and half as easy to see")
	check(Garrison.heard(v.p.body) < Garrison.HEARS[0] * 0.3, "and makes almost no noise")
	# It gets to the others.
	var w := StreamPeerBuffer.new()
	v.p.body.pack(w)
	w.seek(0)
	var told := Remote.Sample.read(w, v.game.tick)
	check(told.sneaks and told.car == 0 and told.flags & Protocol.P_SWIMS == 0 and told.pos.distance_to(v.p.body.pos) < 0.3, "everybody sees it")
	for k in 30:
		v.step(InputCmd.SNEAK | InputCmd.SPRINT, 127)
	check(not st.sneaks and st.vel.length() > FootMotor.WALK, "who runs does not sneak")
	v.step(InputCmd.SNEAK | InputCmd.JUMP)
	v.step(InputCmd.SNEAK)
	v.step(InputCmd.SNEAK)
	check(not st.sneaks, "nor who jumps")
	v.wait(1.0)
	check(not st.sneaks and v.p.body.stands_out() == 1.0, "and without the key one stands up")
	# A shot goes over somebody who is down there.
	var body := BodyMoves.new()
	body.on_foot(DT, 1.0, false, false)
	body.sneak(1.0, 1.0, 0.0)
	check(body.hips.y < -0.2 and body.chest.x > 0.2, "they are drawn bent down: %.2f m lower" % -body.hips.y)
	_over(v)


## Behind the back of a soldier one gets by if one sneaks, and not if one walks.
func test_soldiers_hardly_hear_who_sneaks() -> void:
	var v := _visit(true)
	var g := v.game.garrison
	v.put(Vector3(Fort.GATE.x + 40.0, _plan.ground(Fort.GATE.x + 40.0, 214.0).x, 214.0))
	v.wait(0.5)
	check(g.all.size() > 5, "they are there")
	var s: Garrison.Soldier = null
	for one in g.all:
		if s == null and one.does != Garrison.WATCHES and one.does != Garrison.WALKS:
			s = one
	g.all.assign([s]) # nobody else looks on
	var ahead := Vector3(-sin(s.p.st.yaw), 0, -cos(s.p.st.yaw))
	var heard := []
	for how: int in [InputCmd.SNEAK, 0]:
		for k in 90:
			v.p.body.st.pos = s.p.pos - ahead * 4.0
			v.step(how)
		heard.append(g.alarm())
	check(heard == [false, true], "4 m behind one of them: %s" % [heard])
	_over(v)


func test_every_door_has_its_seat() -> void:
	var v := _visit()
	v.put(_road())
	var car := _give_car(v, CarDB.HERON)
	var along := _city_lane(400).pts[4] - _road()
	car.st.face(atan2(-along.x, -along.z))
	v.wait(0.1)
	v.put(_road() + Vector3(0, 0, 14.0))
	var all: Array[ServerPlayer] = []
	for seat: int in [3, 1, 2, 0]:
		var p := v.p if seat == 0 else _another(v, 20 + seat, _door(car, seat))
		if seat == 0:
			v.put(_door(car, 0))
		v.game._use(p)
		check(p.body.car == car and p.body.st.seat == seat, "the door of seat %d leads to seat %d" % [seat, p.body.st.seat])
		all.append(p)
	var late := _another(v, 30, _door(car, 1))
	v.game._use(late)
	check(late.body.car == null, "a full car takes nobody")
	var from := car.pos
	v.wait(2.0)
	check(car.pos.distance_to(from) < 0.1, "nobody drives off yet")
	for k in 120:
		v.step(0, 127)
	check(car.pos.distance_to(from) > 8.0, "but whoever has the wheel does: %.1f m" % car.pos.distance_to(from))
	for p in all:
		check(p.body.car == car and p.body.pos.distance_to(car.pos) < 0.1, "with all of them in it")
	for k in 120:
		v.step(InputCmd.JUMP)
	v.tap(InputCmd.USE)
	check(v.p.body.car == null and all[1].body.car == car, "one may leave, and the others stay")
	v.game._move_over(all[1])
	check(all[1].body.st.seat == 0 and car.riders[0] == all[1].body and car.riders[1] == null, "and another takes the wheel")
	v.game._move_over(all[0])
	check(all[0].body.st.seat == 3, "of which there is only one")
	v.wait(1.0)
	var left := all[0].body
	v.game._use(all[0])
	check(left.car == null and left.st.pos.distance_to(_door(car, 3)) < 1.2, "who sat in the back gets out there: %.1f m off" % left.st.pos.distance_to(_door(car, 3)))
	# Ahead of a car it is the wheel one is after.
	check(CarMotor.seat_from(car.st, car.st.pos + car.st.forward() * (CarDB.HALF_LONG[car.st.model] + 0.6), 15) == 0, "from the front one gets the wheel")
	check(CarMotor.seat_from(car.st, _door(car, 0), 14) == 2, "and with that taken the door behind it")
	_over(v)


## Weapons one strikes with, throws, and those that send something off.
func test_weapons() -> void:
	for list: Array in [WeaponDB.NAMES, WeaponDB.HOW, WeaponDB.DAMAGE, WeaponDB.PELLETS, WeaponDB.WAIT, WeaponDB.WIND, WeaponDB.SPREAD, WeaponDB.REACH, WeaponDB.MAGAZINE, WeaponDB.RELOAD,
			WeaponDB.SINGLY, WeaponDB.HOLDS, WeaponDB.AMMO_PACK, WeaponDB.KICK, WeaponDB.STRENGTH, Sfx.SHOTS, GunKit.LEAN, GunKit.HELP, GunKit.FRONT, GunKit.MUZZLE, GunKit.PORT, GunKit.GRAB, GunKit.TRAVEL, GunHold.STOCK]:
		check(list.size() == WeaponDB.COUNT, "every weapon has its column: %d" % list.size())
	var found := {}
	for k in WeaponDB.KINDS.size():
		for w: int in WeaponDB.OF_KIND[k]:
			found[w] = true
			check(WeaponDB.kind_of(w) == k, "%s are found in the wheel" % WeaponDB.NAMES[w])
	check(found.size() == WeaponDB.COUNT and WeaponDB.KINDS.size() == 8, "eight kinds hold all of them")
	check(WeaponWheel.kind_at(Vector2(0, -1)) == 0 and WeaponWheel.kind_at(Vector2(1, 0)) == 2 and WeaponWheel.kind_at(Vector2(0, 1)) == 4 and WeaponWheel.kind_at(Vector2(-1, -1)) == 7, "clockwise from the top")
	var owned := 1 | 1 << WeaponDB.PISTOL | 1 << WeaponDB.REVOLVER | 1 << WeaponDB.BAT
	check(WeaponDB.beside(owned, WeaponDB.FISTS, 1) == WeaponDB.BAT and WeaponDB.beside(owned, WeaponDB.PISTOL, 1) == WeaponDB.REVOLVER and WeaponDB.beside(owned, WeaponDB.FISTS, -1) == WeaponDB.REVOLVER, "the next one goes by the wheel")

	# Loading, one tick after the other.
	var st := ActorState.new()
	st.grounded = true
	st.owned = (1 << WeaponDB.COUNT) - 1
	for w in WeaponDB.COUNT:
		st.spare[w] = 7 if WeaponDB.eats(w) else 0
	var shots := {}
	var give := func(w: int, buttons: int, ticks: int) -> void:
		for t in ticks:
			var c := InputCmd.new()
			c.buttons = (InputCmd.PICK * (w + 1) if t == 0 else 0) | buttons
			var s := PlayerSim._weapon(st, c, NetConfig.TICK_DT)
			st.held = c.buttons
			if s != null:
				shots[s.weapon] = shots.get(s.weapon, 0) + 1
	give.call(WeaponDB.SHOTGUN, 0, 150)
	check(st.mag[WeaponDB.SHOTGUN] == 3, "shells go in one by one: %d" % st.mag[WeaponDB.SHOTGUN])
	give.call(WeaponDB.SHOTGUN, InputCmd.FIRE, 1)
	give.call(WeaponDB.SHOTGUN, 0, 20)
	give.call(WeaponDB.SHOTGUN, InputCmd.FIRE, 1)
	check(shots.get(WeaponDB.SHOTGUN, 0) == 1 and st.reload_left == 0.0, "and one may fire before all are in")
	give.call(WeaponDB.CARBINE, 0, 200)
	check(st.mag[WeaponDB.CARBINE] == 7 and st.spare[WeaponDB.CARBINE] == 0, "an empty magazine is changed without being told")
	give.call(WeaponDB.CARBINE, InputCmd.FIRE, 120)
	check(shots[WeaponDB.CARBINE] == 7, "a rifle fires on until that is empty: %d" % shots[WeaponDB.CARBINE])
	give.call(WeaponDB.BAT, 0, 40)
	give.call(WeaponDB.BAT, InputCmd.FIRE, 1)
	give.call(WeaponDB.BAT, 0, 8)
	check(not shots.has(WeaponDB.BAT) and st.wind > 0.0, "a bat takes a moment")
	give.call(WeaponDB.BAT, 0, 20)
	check(shots.get(WeaponDB.BAT, 0) == 1, "and then it strikes")
	st.spare[WeaponDB.GRENADE] = 2
	st.mag[WeaponDB.GRENADE] = 0
	for k in 4:
		give.call(WeaponDB.GRENADE, 0, 60)
		give.call(WeaponDB.GRENADE, InputCmd.FIRE, 1)
	give.call(-1, 0, 60)
	check(shots.get(WeaponDB.GRENADE, 0) == 2 and st.owned & (1 << WeaponDB.GRENADE) == 0 and st.slot == WeaponDB.FISTS, "two grenades are two throws, and then there are none: %d" % shots.get(WeaponDB.GRENADE, 0))

	# Over the wire and back.
	var w := StreamPeerBuffer.new()
	st.snap()
	st.write(w)
	w.seek(0)
	var again := ActorState.read(w)
	for k in WeaponDB.COUNT:
		if st.owned & (1 << k) and WeaponDB.eats(k):
			check(again.mag[k] == st.mag[k] and again.spare[k] == st.spare[k], "%s arrives" % WeaponDB.NAMES[k])
	check(not again.differs(st) or st.owned & (1 << WeaponDB.GRENADE) == 0 and again.owned == st.owned, "and so does the rest")


func test_grenades_and_rockets() -> void:
	var v := _visit()
	v.p.protect_until = 0
	v.put(_road())
	var along := (_city_lane(400).pts[4] - _road()).normalized()
	var far := _another(v, 40, _road() + along * 13.0)
	var close := _another(v, 41, _road() + along * 40.0)
	var f := Flyer.start(WeaponDB.GRENADE, PlayerSim.eye(v.p.body.st, null), atan2(-along.x, -along.z), 0.0, Vector3.ZERO, _plan)
	var twin := Flyer.start(WeaponDB.GRENADE, PlayerSim.eye(v.p.body.st, null), atan2(-along.x, -along.z), 0.0, Vector3.ZERO, _plan)
	var ticks := 0
	var bounces := 0
	while not f.step(_plan, NetConfig.TICK_DT) and ticks < 400:
		twin.step(_plan, NetConfig.TICK_DT)
		ticks += 1
		bounces += int(f.hit)
	check(absf(ticks * NetConfig.TICK_DT - Flyer.FUSE) < 0.1, "a grenade goes off after its time: %.1f s" % (ticks * NetConfig.TICK_DT))
	check(bounces >= 2 and absf(f.pos.y - _plan.ground(f.pos.x, f.pos.z, f.pos.y + 1.0).x) < 0.3, "it bounces %d times and lies on the ground" % bounces)
	var went := Vector2(f.pos.x - v.p.body.pos.x, f.pos.z - v.p.body.pos.z).length()
	check(went > 12.0 and went < 45.0, "%.0f m away" % went)
	check(twin.pos.distance_to(f.pos) < 0.5, "everybody works out the same way for it")
	var r := Flyer.start(WeaponDB.ROCKET, PlayerSim.eye(v.p.body.st, null), atan2(-along.x, -along.z), 0.0, Vector3.ZERO, _plan)
	r.num = 1
	r.who = v.p.body.eid
	v.game.flyers.append(r)
	v.wait(0.6)
	check(v.game.flyers.is_empty() and not far.body.st.alive, "a rocket meets who is in its way")
	check(close.body.st.alive and close.body.st.health > 60 and v.p.body.st.alive, "and nobody far from there")
	# A blast by itself: near, further, and behind a wall.
	var car := _give_car(v)
	v.put(_road() - along * 60.0)
	v.wait(0.2)
	var hp := car.health
	v.game._blast(car.pos + along * 3.0, Flyer.SMALL, 0, null)
	check(car.health < hp and car.st.vel.length() > 0.5, "a blast dents a car and pushes it: %.0f of %.0f, %.1f m/s" % [car.health, hp, car.st.vel.length()])
	_over(v)


# ------------------------------------------------------------ shooting out of cars

const Clip := preload("res://tools/car_clip.gd")


## A player on that seat of a car that stands by itself, with one of each weapon.
func _seated(v: Visit, model: int, seat: int) -> Car:
	v.p.protect_until = 0
	v.put(_road())
	var car := _give_car(v, model)
	var along := _city_lane(400).pts[4] - _road()
	car.st.face(atan2(-along.x, -along.z))
	car.yaw = car.st.yaw
	v.wait(0.6)
	var b := v.p.body
	v.put(_door(car, seat))
	v.tap(InputCmd.USE)
	v.wait(1.5)
	b.st.owned = (1 << WeaponDB.COUNT) - 1
	for w in WeaponDB.COUNT:
		b.st.mag[w] = WeaponDB.MAGAZINE[w]
		b.st.spare[w] = 5 if WeaponDB.eats(w) else 0
	b.st.slot = WeaponDB.PISTOL
	b.st.cooldown = 0.0
	check(b.car == car and b.st.seat == seat, "sits on seat %d" % seat)
	return car


## Holds the buttons for so long. `off` is where to, clockwise from the nose of the car.
func _hold(v: Visit, car: Car, buttons: int, off: float, seconds: float, up := 0.0, speed := 0.0) -> void:
	for k in roundi(seconds * NetConfig.TICK_RATE):
		if speed > 0.0:
			car.st.vel = car.st.forward() * speed
		var c := InputCmd.new()
		v.seq += 1
		c.seq = v.seq
		c.buttons = buttons
		c.yaw = car.st.yaw - deg_to_rad(off)
		c.pitch = up
		c.render_tick = v.game.tick - 6
		c.quantize()
		v.p.inputs.append(c)
		v.game.step()


func test_shooting_at_the_wheel() -> void:
	var v := _visit()
	var car := _seated(v, CarDB.HERON, 0)
	var st := v.p.body.st
	var full := st.mag[WeaponDB.PISTOL]
	_hold(v, car, InputCmd.FIRE, 0.0, 1.0)
	check(st.mag[WeaponDB.PISTOL] == full and st.out == 0.0 and car.glass == 0, "without aiming, nothing happens")
	_hold(v, car, InputCmd.AIM, 0.0, 1.0)
	check(st.out == 1.0 and car.glass == 0, "to aim ahead breaks nothing: %d" % car.glass)
	_hold(v, car, InputCmd.AIM | InputCmd.FIRE, 0.0, 0.1)
	check(st.mag[WeaponDB.PISTOL] == full - 1 and car.glass == 1 << CarGlass.WINDSHIELD, "the shot goes through the windshield: %d" % car.glass)
	_hold(v, car, 0, 0.0, 0.5)
	check(st.out == 0.0, "and the hand goes back to the wheel")
	_hold(v, car, InputCmd.AIM, -90.0, 0.6)
	check(car.glass == 1 << CarGlass.WINDSHIELD | 1 << 3, "to aim to the left puts the arm through one's own window: %d" % car.glass)
	_hold(v, car, InputCmd.AIM, 90.0, 0.6)
	_hold(v, car, InputCmd.AIM | InputCmd.FIRE, 90.0, 0.1)
	check(car.glass & 4 != 0, "to the right it goes across the car and out over there: %d" % car.glass)
	_hold(v, car, InputCmd.AIM, 180.0, 0.6)
	_hold(v, car, InputCmd.AIM | InputCmd.FIRE, 180.0, 0.1)
	check(car.glass & 1 << CarGlass.REAR != 0, "and back through the rear window: %d" % car.glass)
	var health := car.health
	check(car.health > health - 1.0 and v.p.body.st.health > 99.0, "nobody shoots themselves")

	# Nothing that takes both hands.
	_hold(v, car, InputCmd.PICK * (WeaponDB.CARBINE + 1), 0.0, 0.1)
	check(st.slot == WeaponDB.PISTOL, "a rifle is not to be had there")
	st.slot = WeaponDB.CARBINE
	_hold(v, car, InputCmd.FIRE, 0.0, 0.3)
	check(st.slot == WeaponDB.CARBINE and st.mag[WeaponDB.CARBINE] == WeaponDB.MAGAZINE[WeaponDB.CARBINE], "one from before does not shoot")
	_hold(v, car, InputCmd.AIM, 0.0, 0.6)
	check(st.slot == WeaponDB.PISTOL and st.out == 1.0, "and gives way to a pistol as soon as one aims: %d" % st.slot)
	st.owned = 1 | 1 << WeaponDB.SHOTGUN | 1 << WeaponDB.BAT
	st.slot = WeaponDB.SHOTGUN
	_hold(v, car, InputCmd.AIM | InputCmd.FIRE, 0.0, 0.6)
	check(st.out == 0.0 and st.mag[WeaponDB.SHOTGUN] == WeaponDB.MAGAZINE[WeaponDB.SHOTGUN], "without any for one hand there is nothing to aim")

	# A grenade and a car at speed.
	st.owned |= 1 << WeaponDB.GRENADE
	st.slot = WeaponDB.GRENADE
	st.cooldown = 0.0
	_hold(v, car, InputCmd.AIM, -60.0, 0.5)
	health = car.health
	for k in 40:
		car.st.vel = car.st.forward() * 20.0
		v.step(InputCmd.AIM | InputCmd.FIRE, 127, 0, car.st.yaw)
	check(v.game.flyers.size() == 1, "one throws from the wheel: %d" % v.game.flyers.size())
	if v.game.flyers.size() == 1:
		var f := v.game.flyers[0]
		check(f.vel.dot(car.st.forward()) > 20.0, "as fast as the car, and then some: %.0f m/s" % f.vel.dot(car.st.forward()))
	check(car.health == health and v.p.body.st.alive, "and does not hit it")
	_over(v)


func test_shooting_as_a_passenger() -> void:
	var v := _visit()
	var car := _seated(v, CarDB.HERON, 1)
	var b := v.p.body
	var st := b.st
	_hold(v, car, InputCmd.FIRE, 0.0, 0.6)
	check(st.mag[WeaponDB.PISTOL] < WeaponDB.MAGAZINE[WeaponDB.PISTOL] and car.glass & 1 != 0, "a passenger can just shoot: %d" % car.glass)
	check(not CarAim.is_out(st), "and does so from the seat with a pistol")
	_hold(v, car, 0, 0.0, 1.0)
	car.glass = 0
	_hold(v, car, InputCmd.PICK * (WeaponDB.CARBINE + 1), 0.0, 0.1)
	_hold(v, car, 0, 0.0, 0.5)
	var full := st.mag[WeaponDB.CARBINE]
	_hold(v, car, InputCmd.FIRE, 0.0, 0.3)
	check(car.glass == 4 and st.mag[WeaponDB.CARBINE] == full, "with a rifle one breaks the own window first, and climbs through: %d" % car.glass)
	_hold(v, car, InputCmd.FIRE, 0.0, 1.0)
	check(CarAim.is_out(st) and st.mag[WeaponDB.CARBINE] < full - 3 and car.glass == 4, "and shoots over the windshield, not through it: %d" % car.glass)

	# Out there one can be hit, and only there.
	var side := car.st.rot * Vector3.RIGHT
	var chest := CarAim.to_world(car.st, CarAim.body_out(CarDB.HERON, 1, st.slot, CarAim.to_car(car.st, st.yaw, st.pitch)) * Vector3(0, 1.35, 0))
	var other := _another(v, 40, car.pos + side * 12.0)
	_hold(v, car, InputCmd.AIM, 0.0, 0.3)
	var from := chest + side * 9.0
	var health := st.health
	v.game.fire(other.body, other, WeaponDB.PISTOL, from, [-side], -1.0, 1.0)
	check(st.health < health - 5.0, "whoever leans out is hit: %.0f of %.0f" % [st.health, health])
	st.health = 100.0
	_hold(v, car, 0, 0.0, 1.5)
	check(st.out == 0.0 and not CarAim.is_out(st), "then they are in again")
	health = st.health
	v.game.fire(other.body, other, WeaponDB.PISTOL, chest + side * 9.0 + Vector3(0, 0.3, 0), [-side], -1.0, 1.0)
	check(st.health > health - 1.0, "and a shot over the roof meets nobody: %.0f" % st.health)

	# The roof is in the way of what goes down behind it.
	v.game.tick += 60
	full = st.mag[WeaponDB.CARBINE]
	_hold(v, car, InputCmd.AIM | InputCmd.FIRE, -90.0, 1.5, -0.6)
	check(st.mag[WeaponDB.CARBINE] == full and st.out == 1.0, "one's own car is not shot at: %d of %d" % [st.mag[WeaponDB.CARBINE], full])
	health = car.health

	# A rocket at speed.
	_hold(v, car, 0, 0.0, 1.2)
	st.slot = WeaponDB.ROCKET
	st.cooldown = 0.0
	var ahead := 0.0
	_hold(v, car, InputCmd.AIM, 0.0, 0.8, 0.15, 25.0)
	for k in 30:
		_hold(v, car, InputCmd.AIM | InputCmd.FIRE, 0.0, 0.02, 0.15, 25.0)
		for f in v.game.flyers:
			ahead = maxf(ahead, (f.pos - car.pos).dot(car.st.forward()))
	check(st.mag[WeaponDB.ROCKET] == 0 and ahead > 8.0, "a rocket flies on ahead of the car: %.0f m" % ahead)
	check(car.health == health and st.alive, "and not into it")
	_over(v)


func test_aim_in_cars_goes_over_the_wire() -> void:
	var st := ActorState.new()
	st.out = 0.4
	var w := StreamPeerBuffer.new()
	st.write(w)
	w.seek(0)
	check(absf(ActorState.read(w).out - 0.4) < 0.001, "how far one is out of the window")
	var v := _visit()
	var car := _seated(v, CarDB.HERON, 1)
	v.p.body.st.slot = WeaponDB.CARBINE
	_hold(v, car, InputCmd.AIM, 70.0, 1.0)
	w = StreamPeerBuffer.new()
	v.p.body.pack(w)
	w.seek(0)
	var s := Remote.Sample.read(w, v.game.tick)
	check(s.car == car.eid and s.seat == 1 and s.flags & Protocol.P_AIMS != 0 and absf(angle_difference(s.yaw, car.st.yaw - deg_to_rad(70.0))) < 0.03, "and where to: %.2f" % s.yaw)
	check(w.get_position() == w.get_size(), "with nothing left over")
	_over(v)
	var had := 1 | 1 << WeaponDB.PISTOL | 1 << WeaponDB.CARBINE | 1 << WeaponDB.KNIFE
	check(CarAim.choice(had, 0) == had & ~(1 << WeaponDB.CARBINE) and CarAim.choice(had, 3) == had, "the wheel has only what one can use")


## From every seat of every car one can shoot nearly everywhere, and always ahead.
func test_a_way_out_of_every_car() -> void:
	for m in CarDB.COUNT:
		for seat in CarDB.SEATS[m]:
			for w: int in [WeaponDB.PISTOL, WeaponDB.CARBINE]:
				if CarAim.leans(w, 1) and seat == 0:
					continue
				var free := 0
				var ahead := 0
				for k in 72:
					var a := k * TAU / 72.0
					var way := CarAim.way(m, seat, w, Vector3(sin(a), 0.06, -cos(a)).normalized())
					free += int(not way.blocked)
					ahead += int(not way.blocked and (k < 3 or k > 69))
				check(ahead == 5 and free >= 40, "%s, seat %d, %s: %d of 5 ahead, %d of 72 all around" % [CarDB.NAMES[m], seat, WeaponDB.NAMES[w], ahead, free])


## Whoever shoots out of a car goes through its windows and not through its metal, and no
## further out than it takes. See tools/lean_table.gd if that is no longer so.
func test_nobody_goes_through_door_or_roof() -> void:
	for m in CarDB.COUNT:
		for seat in CarDB.SEATS[m]:
			var side := 1.0 if seat % 2 == 1 else -1.0
			var sits := BodyMoves.new()
			var it := Remote.new()
			it.model = m
			sits.sit(it, seat)
			check(not sits.settled(), "whoever is first seen in a car is told how they sit")
			sits.with_car(0.1, Vector3.ZERO, 0.0, 1.0)
			check(sits.settled(), "and only once")
			var worst := Clip.worst(m, side, Clip.rods(sits))
			check(worst[0] < 0.01, "%s, seat %d: whoever just sits there is %.1f cm in it with their %s" % [CarDB.NAMES[m], seat, worst[0] * 100.0, worst[1]])
			for w: int in [WeaponDB.PISTOL, WeaponDB.CARBINE]:
				if CarAim.leans(w, 1) and seat == 0:
					continue
				var b := Clip.posed(m, seat, w, Vector3.FORWARD)
				worst = [0.0, ""]
				var where := 0
				var far := 0.0
				var ahead := 0.0
				var glass: PackedVector3Array = CarGlass.panes(m)[CarGlass.WINDSHIELD]
				for k in 24:
					var dir := Vector3.FORWARD.rotated(Vector3.UP, k * TAU / 24.0)
					for again in 3:
						b.with_car(0.4, Vector3.ZERO, 0.0, 1.0)
						b.shoot(0.4, w, true, dir, -1.0, false, 1.0)
					var rods := Clip.rods(b)
					var q := Clip.worst(m, side, rods)
					if q[0] > worst[0]:
						worst = q
						where = k * 15
					var top: Vector3 = rods[-1][2]
					far = maxf(far, top.x * side - CarDB.HALF_WIDE[m])
					if w == WeaponDB.PISTOL and not glass.is_empty() and top.y < glass[2].y + 0.05 and not CarShape.is_open(m):
						ahead = maxf(ahead, (top - glass[0]).dot((glass[1] - glass[0]).cross(glass[3] - glass[0]).normalized()) + 0.10)
				# A sleeve gives way on the edge of a door, and hair under the roof.
				check(worst[0] < (0.04 if worst[1] == "head" else 0.055), "%s, seat %d, %s: %.1f cm into it with the %s at %d degrees" % [CarDB.NAMES[m], seat, WeaponDB.NAMES[w], worst[0] * 100.0, worst[1], where])
				check(far < 0.55, "and with the head %.2f m beside it" % far)
				check(ahead < 0.04, "and %.1f cm through the windshield" % (ahead * 100.0))
				b.car = null
			sits.car = null


## Players and what drives into them.
func test_cars_run_people_over() -> void:
	var v := _visit()
	v.p.protect_until = 0
	v.put(_road())
	var car := _give_car(v)
	var along := (_city_lane(400).pts[4] - _road()).normalized()
	for how: float in [2.0, 9.0, 31.0]:
		v.p.body.st.health = 100
		v.p.body.run_over = -100
		car.st.pos = _road() - along * 20.0
		car.st.vel = Vector3.ZERO
		car.pos = car.st.pos
		v.wait(0.3)
		v.put(_road())
		car.st.pos = _road() - along * (CarDB.HALF_LONG[car.st.model] + 0.5 + how * 0.3)
		car.st.face(atan2(-along.x, -along.z))
		car.st.vel = along * how
		car.st.turn = Vector3.ZERO
		car.pos = car.st.pos
		v.game._stir(car)
		var most := 0.0
		for k in 45:
			v.step()
			most = maxf(most, v.p.body.st.vel.length())
		var st := v.p.body.st
		var inside := CarMotor.off_from(car.st, st.pos)
		if how < CarMotor.KNOCK:
			check(st.health == 100 and most > 0.5, "one that creeps up only pushes: %.1f m/s" % most)
			check(inside > 0.0, "and nobody ends up in it: %.2f m" % inside)
		elif how < 12.0:
			check(st.alive and st.health < 90 and most > how * 0.6, "a faster one throws one down the road: %d health, %.1f m/s" % [st.health, most])
			check(st.down > 0.0, "off their feet: %.1f s to go" % st.down)
			var lay := st.pos
			for k in 12:
				v.step(0, 127)
			check(Remote.Sample.read(Protocol.reader(v.p.body.blob), 0).down and Vector2(st.vel.x, st.vel.z).normalized().dot(Vector2(along.x, along.z)) > 0.9, "where nobody walks, and everybody is told")
			car.st.vel = Vector3.ZERO
			v.wait(FootMotor.DOWN + 0.5)
			check(st.down == 0.0 and st.pos.distance_to(lay) > 0.2, "and up again")
		else:
			check(not st.alive, "and at 69 mph it is over: %d" % st.health)
	_over(v)


## A body nobody holds up falls down, keeps its bones, and lies still in the end.
func test_ragdoll() -> void:
	var plan := Island.get_it()
	var up := Vector3(0, 0.02, 0)
	for how: float in [1.5, 6.0, 20.0]:
		var at := _road() + up
		var d := Ragdoll.new(Transform3D(Basis(Vector3.UP, how), at), 1.0, Vector3.ZERO)
		check(Ragdoll.awake == 1, "one moves")
		d.push(Vector3(how, 1.0, 0.0), 0.7)
		var t := 0.0
		while not d.rests and t < 9.5:
			d.step(plan, 1.0 / 60.0)
			t += 1.0 / 60.0
		var worst := 0.0
		for tie in Ragdoll.TIES:
			if tie[2] == tie[3]:
				worst = maxf(worst, absf(d._p[tie[0]].distance_to(d._p[tie[1]]) / tie[2] - 1.0))
		var high := d.middle.y - plan.ground(d.middle.x, d.middle.z, d.middle.y + 0.5).x
		check(d.rests and t < 6.0, "it comes to rest after %.1f s" % t)
		check(high < 0.35 and high > 0.05, "lying on the ground: %.2f m" % high)
		check(worst < 0.06, "in one piece: %.0f %%" % (worst * 100.0))
		var off := Vector2(d.middle.x - at.x, d.middle.z - at.z).length()
		check(off > how * 0.2 and off < how * 2.5 + 1.0, "and not just anywhere: %.1f m" % off)
		check(Ragdoll.awake == 0, "then nobody has to look after it")
		d.get_up(Transform3D(Basis.IDENTITY, at), 1.0)
		check(d.node_at.origin.distance_to(at) < 0.01, "who gets up stands where the server has them")
		d.let_go()
	# What the shader makes of the last number of a hand is what went into it.
	var a := Vector3(0.1, 1.4, 0)
	var b := Vector3(0.3, 1.0, -0.2)
	var o := Vector3(0.2, -0.1, 0.4)
	var limb := Ragdoll.with_angle(a, b, o, Vector3.BACK)
	var dir := (b - a).normalized()
	var u := (Vector3.BACK - dir * dir.z).normalized()
	var back := u * cos(limb.w) + dir.cross(u) * sin(limb.w)
	check(back.angle_to(o - dir * o.dot(dir)) < 0.001, "elbows point where they should")


## Whoever is hit falls properly, however many there are.
func test_everybody_who_is_hit_falls() -> void:
	var most: int = Ragdoll.MOST[Settings.detail]
	var all: Array[Ragdoll] = []
	var at := _road() + Vector3(0, 0.02, 0)
	for k in most * 2:
		check(Ragdoll.room(), "there is room for another one after %d" % k)
		all.append(Ragdoll.new(Transform3D(Basis(Vector3.UP, k), at + Vector3(k * 0.7, 0, 0)), 1.0, Vector3.ZERO))
	check(not Ragdoll.room(), "but there is an end to it")
	for t in 66:
		for d in all:
			d.step(_plan, 1.0 / 60.0)
	check(Ragdoll.room() and all.any(func(d: Ragdoll) -> bool: return d.rests), "until the first of them have lain for a while")
	for d in all:
		d.let_go()
	check(Ragdoll.awake == 0 and Ragdoll._moving.is_empty(), "and nobody is forgotten: %d" % Ragdoll.awake)


## Cars that stand still are left out of nearly everything. Nobody may notice.
func test_resting_cars_still_tell() -> void:
	var v := _visit()
	v.put(_road())
	var car := _give_car(v)
	v.wait(1.0)
	var rested := 0
	for turn in 16:
		rested += int(car.rests(turn))
	check(rested == 15, "a parked car is packed once in 16 snapshots: rested %d" % rested)
	check(not v.game._moving.has(car), "and does not drive")
	var stood := car.pos
	var seen := car.seen_at(v.game.tick - 9.5)
	check(Vector3(seen.x, seen.y, seen.z).distance_to(stood) < 0.01, "shots still find it where it stood")
	var before := car.version
	car.glass = 4
	v.wait(0.1)
	check(car.version == before + 1 and car.blob[4] == 4, "a broken window is told at once")
	v.wait(0.5)
	before = car.version
	v.game.damage_car(car, 30.0, null)
	v.wait(0.1)
	check(car.version == before + 1 and car.blob[3] < 100, "so is a dent")
	v.wait(0.5)
	# Another car runs into it.
	var along := (_city_lane(400).pts[4] - _road()).normalized()
	v.put(stood + along * 7.0 - Vector3(2.0, 0.0, 0.0))
	var other := _give_car(v)
	v.wait(0.5)
	check(car.pos.distance_to(stood) < 0.01, "not disturbed so far")
	other.st.vel = along * -20.0
	v.game._stir(other)
	v.wait(1.2)
	check(car.pos.distance_to(stood) > 0.3, "a knock moves it: %.2f m" % car.pos.distance_to(stood))
	v.wait(6.0)
	check(not car.awake() and not v.game._moving.has(car), "until it stands again")
	v.p.body.st.pos = _door(car, 0)
	v.tap(InputCmd.USE)
	check(v.p.body.car != null and v.game._moving.has(v.p.body.car), "and whoever gets in can drive off")
	_over(v)


func test_what_is_near_is_told_at_once() -> void:
	var v := _visit()
	v.put(_road())
	var car := _give_car(v)
	v.wait(0.5)
	check(v.p.knows.has(car.eid) and v.p.near.has(car), "the car beside them")
	var q := _greet(v.game, 12, "Friend")
	v.wait(0.1)
	check(not q.near.is_empty(), "a new one sees something in a tenth of a second: %d" % q.near.size())
	# Far away in one go, as after a night in the hospital.
	var far := _near_spot(car.pos, 2000.0)
	v.p.body.st.pos = far
	v.p.body.pos = far
	v.wait(0.5)
	check(not v.p.knows.has(car.eid) and not v.p.near.has(car), "what they left behind is forgotten")
	for e in v.p.near:
		if e.pos.distance_to(far) > (NetConfig.SEE_CRAFT if e is Car and CarDB.is_craft(e.st.model) else NetConfig.SEE_CARS) + NetConfig.HYSTERESIS + 40.0:
			check(false, "still told of something %.0f m away" % e.pos.distance_to(far))
			break
	_over(v)


func test_headlights() -> void:
	var v := _visit()
	v.put(_road())
	var car := _give_car(v)
	v.tap(InputCmd.USE)
	Car.dark = 0.0
	check(not car.lit(), "off by day")
	v.tap(InputCmd.LIGHTS)
	check(car.lit(), "a key turns them on")
	v.tap(InputCmd.LIGHTS)
	check(not car.lit(), "and off")
	Car.dark = 1.0
	check(not car.lit(), "also at night, if one wants that")
	v.tap(InputCmd.LIGHTS)
	v.tap(InputCmd.USE)
	Car.dark = 1.0
	var other := Car.new()
	other.mode = Car.LANE
	check(other.lit(), "all traffic has them on at night")
	other.mode = Car.LOOSE
	check(not other.lit(), "a parked car does not")
	Car.dark = 0.0
	_over(v)


## How far the light gets, as the shaders look it up, is how far it is to the first house.
func test_houses_stop_headlights() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var out := PackedFloat32Array()
	out.resize(LightWalls.RAYS)
	var blocked := 0
	var wrong := 0
	for n in 60:
		var l := _city_lane(n * 9)
		var s := rng.randf_range(0.0, l.length)
		var at := l.place(s) + Vector3(0, 0.7, 0)
		var way := Vector2.from_angle(rng.randf() * TAU)
		LightWalls.trace(_plan, LightWalls.near(_plan, at), at, way, out, 0)
		for k in LightWalls.RAYS:
			var side := ((k + 0.5) / LightWalls.RAYS * 2.0 - 1.0) * LightWalls.SPREAD
			var dir := Vector3(way.x - way.y * side, 0.0, way.y + way.x * side)
			var far := dir.length()
			var is_ := _plan.wall_ahead(at, dir / far, 90.0) / far
			var says := minf(1.0 / out[k], 90.0 / far)
			blocked += int(is_ < 80.0 / far)
			wrong += int(absf(is_ - says) > 0.1)
	check(blocked > 400 and wrong < 4, "%d of %d directions are blocked, %d of all are not what a ray finds" % [blocked, 60 * LightWalls.RAYS, wrong])


## Cars drive past a camera at night: their light neither comes nor goes from one frame to
## the next, those that are out of the picture light what is in it, and no more beams are
## thrown than the settings allow.
func test_headlights_do_not_pop() -> void:
	WorldView.prepare()
	var kept := Settings.headlights
	Settings.headlights = 1
	var lights := CarLights.new()
	root.add_child(lights)
	var cam := Camera3D.new()
	root.add_child(cam)
	var from := _city_lane(40)
	cam.global_transform = Transform3D(Basis(Vector3.UP, from.heading(4.0)), from.place(4.0) + Vector3(0, 3, 0))
	var cars: Array[Remote] = []
	var ways: Array = []
	for n in 400:
		var l := _city_lane(n)
		if cars.size() < 45 and l.place(0.0).distance_to(cam.global_position) < 260.0:
			var r := Remote.new()
			r.kind = Protocol.CAR
			r.eid = n + 1
			r.model = n % CarDB.COUNT
			r.last = Remote.Sample.new()
			r.last.flags = Protocol.CAR | Protocol.V_LIT
			cars.append(r)
			ways.append(l)
	var steps := 0
	var most := 0
	var pops := 0
	for f in 240:
		var had := {}
		for r in cars:
			if r.lamps != null and r.lamps.worth > 0.0:
				had[r] = Vector2(r.lamps.on * r.lamps.beam, r.lamps.on * (1.0 - r.lamps.beam))
		for k in cars.size():
			var l: RoadGraph.Lane = ways[k]
			var s := fmod(f * 0.4 + k * 11.0, l.length)
			cars[k].pos = l.place(s)
			cars[k].shown_basis = Basis(Vector3.UP, l.heading(s))
		lights.follow(cars, null, cam, 1.0, DT)
		await process_frame
		var beams := 0
		for r in cars:
			if r.lamps == null:
				continue
			beams += int(r.lamps.beam > 0.0)
			if had.has(r) and r.lamps.worth > 0.0 and not r.lamps.fresh and had[r].x > 0.0:
				steps += 1
				pops += int(absf(had[r].x - r.lamps.on * r.lamps.beam) > DT / CarLights.SWAPS + DT / CarLights.COMES + 0.001)
		most = maxi(most, beams)
	check(cars.size() > 20 and steps > 500 and pops == 0, "%d cars, %d times a light changed at once" % [cars.size(), pops])
	check(most > 3 and most <= CarLights.SHARE[1], "%d beams at most" % most)
	# One behind the camera lights the street before it, unless it goes the other way.
	for back in 2:
		cars[0].pos = cam.global_position + cam.global_basis.z * 14.0 - Vector3(0, 3, 0)
		cars[0].shown_basis = cam.global_basis.rotated(Vector3.UP, PI * back)
		for f in 60:
			lights.follow(cars, null, cam, 1.0, DT)
			await process_frame
		check(is_equal_approx(cars[0].lamps.beam, 1.0 - back) and cars[0].lamps.worth > 0.0 == (back == 0), "a car behind the camera, %s: a beam of %.1f" % ["facing away" if back else "facing the same way", cars[0].lamps.beam])
	for r in cars:
		r.last.flags = Protocol.CAR
	for f in 60:
		lights.follow(cars, null, cam, 1.0, DT)
	check(cars.all(func(r: Remote) -> bool: return r.lamps == null) and lights._walls._free.size() == LightWalls.ROWS, "and all of it is given back when they are out")
	lights.queue_free()
	cam.queue_free()
	Settings.headlights = kept
	await process_frame


## Nobody sees a car come into being, or not nearer than one would notice.
func test_traffic_comes_from_afar() -> void:
	var v := _visit()
	v.put(_road())
	v.wait(1.0)
	var known := {}
	for car in v.game.traffic.cars:
		known[car.eid] = true
	var fresh := 0
	var seen := 0
	for k in 60 * 25:
		if k % 90 == 0: # along the street
			v.p.body.st.pos = _city_lane(400 + k / 90).pts[2] + Vector3(0, 0.1, 0)
			v.p.body.pos = v.p.body.st.pos
		var stood := v.p.body.pos
		v.step()
		for car in v.game.traffic.cars:
			if not known.has(car.eid):
				known[car.eid] = true
				fresh += 1
				seen += int(car.pos.distance_to(stood) < GameServer.WATCHED - 40.0 and _plan.clear(stood + Vector3(0, 2.6, 0), car.pos + Vector3(0, 1.3, 0)))
	check(fresh > 10 and seen <= fresh / 20, "%d cars came into being, %d of them where one could watch" % [fresh, seen])
	var ghosts := 0
	for l in v.game.graph._made:
		for car: Car in l.cars:
			ghosts += int(car.gone or not v.game.traffic.cars.has(car))
	check(ghosts == 0, "nobody waits for cars that are no longer there: %d" % ghosts)
	_over(v)


## Somewhere in the city where many roads cross, with as many cars as there are.
func test_traffic_gives_way_to_itself() -> void:
	var v := _visit()
	v.p.protect_until = 1 << 40
	v.put(Vector3(560, _plan.ground(560, 2530).x, 2530))
	v.wait(12.0) # those who are there from the beginning may stand anywhere
	var shared := 0
	var through := 0
	var went := 0.0
	var looks := 0
	for t in 60 * 60:
		v.step()
		if t % 6 != 0:
			continue
		looks += 1
		for l in v.game.graph._made:
			if not l.claims.is_empty():
				for f in l.foes:
					shared += int(f.claims.any(func(c: Car) -> bool: return not l.claims.has(c)))
		var there := v.game.traffic.cars.filter(func(c: Car) -> bool: return c.mode == Car.LANE)
		for c: Car in there:
			went += c.speed / there.size()
		for i in there.size():
			for k in range(i):
				if there[i].pos.distance_squared_to(there[k].pos) < 100.0 and CarMotor.may_touch(there[i].st, there[k].st) and CarMotor.overlap(there[i].st, there[k].st) > 0.1:
					through += 1
	check(shared == 0, "nobody goes onto a crossing where somebody else is in their way: %d" % shared)
	check(through == 0, "no car drives through another one: %d" % through)
	check(went / looks > 4.0, "and they get along: %.1f m/s" % (went / looks))
	_over(v)


## Two cars of the traffic that run into each other all the same crash like any others.
func test_traffic_crashes() -> void:
	var v := _visit()
	v.p.protect_until = 1 << 40
	v.put(_road())
	v.wait(0.5)
	var tried := 0
	for n in range(0, _plan.edge_a.size(), 97):
		var from := _graph.lanes_of(n)
		if from.is_empty() or _plan.edge_cls[n] != Island.STREET or tried >= 5:
			continue
		var g := v.game.graph
		for w in g.next_of(g.lanes_of(n)[0]):
			if w.turn != 0 or w.foes.is_empty() or w.length < 8.0:
				continue
			# Where the two ways cross.
			var f := w.foes[0]
			var best := [INF, 0.0, 0.0]
			for i in 24:
				for k in 24:
					var d := w.place(w.length * i / 23.0).distance_to(f.place(f.length * k / 23.0))
					if d < best[0]:
						best = [d, w.length * i / 23.0, f.length * k / 23.0]
			if best[0] > 1.0 or best[1] < 3.0:
				continue
			tried += 1
			v.put(w.place(best[1]) + Vector3(30, 0.2, 0))
			for c in v.game.traffic.cars.duplicate():
				v.game.remove(c)
			var two: Array[Car] = []
			for k in 2:
				var car := Car.new()
				car.mode = Car.LANE
				car.lane = [w, f][k]
				car.s = best[1 + k] - 1.0
				car.speed = 8.0
				car.st.model = [CarDB.HERON, CarDB.PLOVER][k]
				car.lane.cars.append(car)
				v.game.traffic._place(car)
				v.game.traffic.cars.append(car)
				v.game.add(car)
				car.folk = 1
				two.append(car)
			v.wait(0.2)
			check(two[0].mode == Car.LOOSE and two[1].mode == Car.LOOSE, "they are no longer traffic")
			v.wait(1.8)
			var in_it := CarMotor.overlap(two[0].st, two[1].st)
			check(in_it < 0.12, "and do not end up in each other: %.2f m" % in_it)
			break
	check(tried == 5, "on %d crossings" % tried)
	_over(v)


## Somebody who steps in front of a car of the traffic is hit by it, and everybody hears that.
func test_traffic_hits_people() -> void:
	var v := _visit()
	v.p.protect_until = 1 << 40
	v.put(_road() + Vector3(0, 0, 40.0))
	var car := _with_two(v)
	var fwd := car.st.forward()
	car.speed = 9.0
	v.game.traffic._place(car)
	var at := car.pos + fwd * 5.0
	at.y = _plan.ground(at.x, at.z, at.y + 1.0).x
	var who := v.game.crowd.spawn(at, 5)
	who.way = Person.AWAY
	who.a = Vector3.ZERO
	who.scared = 9.0
	v.game.transport.sim_lag_ms = 5000.0
	v.game.transport._delayed.clear()
	v.wait(1.0)
	check(who.run_over > 0 and who.st.health < 100, "that hurts: %d" % who.st.health)
	check(who.st.down > 0.0 or not who.st.alive, "and they lie there")
	var told := v.game.transport._delayed.filter(func(d: Array) -> bool: return d[2][0] == Protocol.S_THUMP)
	var falls := v.game.transport._delayed.filter(func(d: Array) -> bool: return d[2][0] == Protocol.S_FALL)
	check(told.size() == 1 and falls.size() >= 1, "everybody near is told of the hit and of the fall: %d, %d" % [told.size(), falls.size()])
	if not told.is_empty():
		var r := Protocol.reader(told[0][2])
		r.get_u8()
		check(r.get_u16() == who.eid and r.get_u16() == car.eid and r.get_u8() > 24, "who, by what, and how hard")
	_over(v)


## Nobody has to drive through a parked car.
func test_parked_cars_stand_beside_the_lanes() -> void:
	var g := RoadGraph.new(_plan)
	var many := 0
	var bad := PackedStringArray()
	var one := CarState.new()
	var other := CarState.new()
	for k in range(0, _plan.spots.size(), 3):
		var c := Vector2i(floori(_plan.spots[k].x / 64.0), floori(_plan.spots[k].z / 64.0))
		for s: Array in g.parking_in(c):
			many += 1
			one.model = CarDB.parked(int(s[2]) >> 8)
			one.pos = s[0]
			one.face(s[1])
			for l: RoadGraph.Lane in g.near(s[0]):
				for w: RoadGraph.Lane in [l] + g.next_of(l):
					other.model = CarDB.BARROW # the longest, and its corners swing out in a bend
					for i in int(w.length) + 1:
						other.pos = w.place(i)
						if other.pos.distance_squared_to(s[0]) < 50.0:
							other.face(w.heading(i))
							if CarMotor.overlap(one, other) > 0.05:
								bad.append("%s %.2f" % [one.pos.round(), CarMotor.overlap(one, other)])
	check(many > 250 and bad.is_empty(), "%d parked cars, in the way: %s" % [many, ", ".join(bad.slice(0, 5))])
	g.forget()


## Along a very sharp turn the one ahead is nearer than the way there is long.
func test_traffic_keeps_apart_in_sharp_turns() -> void:
	var v := _visit()
	for c in v.game.traffic.cars.duplicate(): # nobody else moves here, so they would only stand in the way
		v.game.remove(c)
	v.game._blockers.clear()
	var g := v.game.graph
	var tried := 0
	for n in g._at_node.size():
		for w: RoadGraph.Lane in g.across(n):
			if tried >= 10 or w.turn != 1 or RoadGraph.folds(w) or w.source.length < 20.0 or absf(angle_difference(w.heading(0.0), w.heading(w.length))) < 1.8:
				continue
			tried += 1
			var two: Array[Car] = []
			for k in 2:
				var car := Car.new()
				car.st.model = CarDB.MORAINE
				car.wanted = true
				car.temper = [0.35, 1.2][k] # the second one is in a hurry
				car.picks = func(l: RoadGraph.Lane) -> RoadGraph.Lane: return w if l == w.source else null
				v.game.traffic.join(car, w.source, w.source.length - 2.0 - k * 9.0)
				two.append(car)
			var deepest := 0.0
			for k in 60 * 20:
				v.game.tick += 3
				for car in two:
					if not car.gone and car.mode == Car.LANE:
						v.game.traffic._step_car(car, NetConfig.SLOW_DT)
				if not two[0].gone and CarMotor.may_touch(two[0].st, two[1].st):
					deepest = maxf(deepest, CarMotor.overlap(two[0].st, two[1].st))
				if two[1].lane == w.next[0] and two[1].s > 6.0:
					break
			check(two[1].lane == w.next[0], "both get round it")
			check(deepest < 0.05, "and do not touch: %.2f m at %s" % [deepest, w.pts[0].round()])
			for car in two:
				v.game.remove(car)
	check(tried == 10, "there are sharp turns: %d" % tried)
	_over(v)


func test_trucks_get_round_corners() -> void:
	var v := _visit()
	for c in v.game.traffic.cars.duplicate(): # nobody else moves here, so they would only stand in the way
		v.game.remove(c)
	v.game._blockers.clear()
	var g := v.game.graph
	var tried := 0
	for n in 900:
		var all := g.lanes_of(n * 37 % _plan.edge_a.size())
		if all.is_empty() or _plan.edge_cls[all[-1].edge] not in [Island.STREET, Island.AVENUE]:
			continue
		var l := all[-1]
		for w in g.next_of(l):
			if w.turn != 1 or w.length > 9.6 or tried >= 12:
				continue
			tried += 1
			var truck := Car.new()
			truck.st.model = CarDB.BARROW
			truck.wanted = true
			truck.picks = func(_l: RoadGraph.Lane) -> RoadGraph.Lane: return w
			v.game.traffic.join(truck, l, l.length - 1.0)
			truck.speed = 1.0
			for k in 60 * 40:
				v.game.tick += 3
				v.game.traffic._step_car(truck, NetConfig.SLOW_DT)
				if truck.lane == w.next[0]:
					break
			check(truck.lane == w.next[0], "a long car gets round a corner of %.1f m" % w.length)
			v.game.remove(truck)
	check(tried == 12, "there are tight corners: %d" % tried)
	_over(v)


func test_sounds_are_there() -> void:
	for file: String in Sfx.HORNS + Sfx.SIRENS + Sfx.TYRES + Sfx.CRASHES + Sfx.HOODS + Sfx.doors_of(CarDB.HERON)[0] + Sfx.doors_of(CarDB.HERON)[1] + Sfx.doors_of(CarDB.BARROW)[0] + Sfx.doors_of(CarDB.BARROW)[1] + (["siren_yelp"] as Array[String]):
		check(ResourceLoader.exists("res://client/sounds/%s.wav" % file), "%s is there" % file)
	# The menus have the mix first, then every recording by itself.
	check(Sfx.HORN_NAMES.size() == Sfx.HORNS.size() + 1 and Sfx.HORN_NOTE.size() == Sfx.HORNS.size(), "a name and a note for each horn")
	for kind in Sfx.STEPS:
		check(Sfx.steps_of(kind).size() >= 3, "%d recordings of %s" % [Sfx.steps_of(kind).size(), kind])
	check(Sfx.SIREN_NAMES.size() == Sfx.SIRENS.size() + 1 and Sfx.TYRE_NAMES.size() == Sfx.TYRES.size() + 1, "and names for the others")
	for m in range(CarDB.COUNT, AirDB.FIRST):
		check(ResourceLoader.exists("res://client/sounds/%s.wav" % Sfx.BOATS[m - CarDB.COUNT][0]) and ResourceLoader.exists("res://client/sounds/%s.wav" % Sfx.horn_file(m, 2)), "the %s has an engine and a horn" % CarDB.NAMES[m])
	for k in Sfx.HORNS.size():
		check(Sfx.horn_file(CarDB.HERON, k + 1) == Sfx.HORNS[k], "horn %d can be chosen" % k)


func test_steps_and_crashes_by_ear() -> void:
	var kinds := {Island.ROAD: "asphalt", Island.LOT: "asphalt", Island.PAVING: "concrete", Island.GRASS: "grass", Island.DIRT: "grass", Island.SAND: "grass"}
	for ground: int in kinds:
		check(Sfx.step_kind(ground) == "step_" + kinds[ground] and Sfx.STEPS.has(Sfx.step_kind(ground)), "%s is heard on ground %d" % [kinds[ground], ground])
	# On the real island: the middle of a street, the sidewalk beside it, and a meadow.
	var isl := Island.get_it()
	for e in isl.edge_a.size():
		if isl.edge_cls[e] == Island.STREET and isl.edge_first[e + 1] - isl.edge_first[e] > 4:
			var p := isl.edge_first[e] + 2
			check(Sfx.step_kind(int(isl.look(isl.pt_x[p], isl.pt_z[p], isl.pt_y[p] + 1.0).y)) == "step_asphalt", "a street is asphalt")
			break
	check(Sfx.crash_file(3.6) == "crash_1" and Sfx.crash_file(7.9) == "crash_1", "a light knock")
	check(Sfx.crash_file(8.0) == "crash_2" and Sfx.crash_file(14.0) == "crash_2", "a crash in town")
	check(Sfx.crash_file(15.0) == "crash_3" and Sfx.crash_file(31.0) == "crash_3", "and one at full speed")


func test_cars_differ_by_ear() -> void:
	var sfx := Sfx.new()
	check(sfx.siren_file(7, 0) != sfx.siren_file(12, 0), "two police cars have two sirens")
	check(sfx.siren_file(7, 0) == sfx.siren_file(31, 0) and sfx.siren_file(12, 0) == Sfx.SIRENS[1], "and keep them when a third one comes")
	check(sfx.siren_file(7, 2) == Sfx.SIRENS[1] and Sfx.tyres_file(CarDB.HERON, 3) == Sfx.TYRES[2], "unless the player wants one for all")
	sfx.free()
	# Big ones sound lower, whichever recording it is.
	var by_weight := range(CarDB.COUNT)
	by_weight.sort_custom(func(a: int, b: int) -> bool: return CarDB.MASS[a] < CarDB.MASS[b])
	for choice in Sfx.HORN_NAMES.size():
		var before := 1000.0
		for m: int in by_weight:
			var note: float = Sfx.HORN_NOTE[Sfx.HORNS.find(Sfx.horn_file(m, choice))] * Sfx.horn_pitch(m, choice)
			check(note <= before + 0.01 and note > 200.0 and note < 520.0, "%s honks at %.0f Hz" % [CarDB.NAMES[m], note])
			before = note
	var horns := {}
	var squeals := {}
	var fast := 9.0
	for m: int in by_weight:
		horns[Sfx.horn_file(m, 0)] = true
		squeals[Sfx.tyres_file(m, 0)] = true
		check(Sfx.tyres_pitch(m) <= fast, "%s squeals no higher than a lighter one" % CarDB.NAMES[m])
		fast = Sfx.tyres_pitch(m)
	check(horns.size() == 2 and squeals.size() == 2, "both horns and both squeals are in the mix")
	check(Sfx.tyres_file(CarDB.WREN, 0) == Sfx.TYRES[0] and Sfx.tyres_file(CarDB.BARROW, 0) == Sfx.TYRES[1], "the lower squeal is for the big ones")
	check(Sfx.horn_note(CarDB.WREN) > Sfx.horn_note(CarDB.BARROW) * 1.8, "from a city car to a truck it is nearly an octave")


# ------------------------------------------------------------ boats and docks

## Water that comes into the land has walls and docks, with room for a boat at each of them.
func test_docks_have_room_for_boats() -> void:
	check(_plan.berths.size() > 200 and _plan.berths.size() == _plan.berth_long.size(), "%d berths" % _plan.berths.size())
	var walls := 0
	var docks := 0
	for o in _plan.ob_kind.size():
		walls += int(_plan.ob_kind[o] == Island.OB_QUAY)
		docks += int(_plan.ob_kind[o] == Island.OB_DOCK)
	check(walls > 300 and docks > 300, "%d pieces of wall and %d of docks" % [walls, docks])
	var dry := 0
	var far := 0
	var moves := 0
	var kinds := {}
	for k in _plan.berths.size():
		var b := _plan.berths[k]
		var c := CarState.new()
		c.model = CraftDB.moored(_plan.berth_long[k], k)
		kinds[c.model] = true
		BoatMotor.put(c, _plan, Vector3(b.x, Island.WATER_Y, b.y), b.z)
		for f: float in [-0.8, 0.0, 0.8]:
			var p := c.pos + c.forward() * f * CarDB.HALF_LONG[c.model]
			dry += int(_plan.look(p.x, p.z, p.y + 0.5, true).x > Island.WATER_Y - CraftDB.DRAFT[c.model - CraftDB.FIRST])
		var on := BoatMotor.ashore(c, _plan, 0)
		far += int(on.y < Island.WATER_Y or CarMotor.off_from(c, on) > CarMotor.GET_IN)
		var was := c.pos
		var idle := InputCmd.new()
		for t in 30:
			CarMotor.step(c, idle, _plan, DT)
		moves += int(c.pos.distance_to(was) > 0.05)
	check(dry == 0, "%d boats lie on the ground" % dry)
	check(far == 0, "%d of them cannot be got into from their dock" % far)
	check(moves == 0, "%d do not lie still" % moves)
	check(kinds.size() == AirDB.FIRST - CarDB.COUNT, "%d kinds of boats" % kinds.size())


func test_boats_go() -> void:
	var open := Vector3(-4900, Island.WATER_Y, 0)
	check(_plan.look(open.x, open.z).x < Island.WATER_Y - 3.0, "there is deep water in the west")
	var cmd := InputCmd.new()
	for m in range(CraftDB.FIRST, AirDB.FIRST):
		var c := CarState.new()
		c.model = m
		c.pos = open
		cmd.move_y = 127
		cmd.move_x = 0
		var worst := 0.0
		for t in 30 * 60:
			if absf(c.pos.z - open.z) > 400.0:
				c.pos = open
			CarMotor.step(c, cmd, _plan, DT)
			c.snap()
			worst = maxf(worst, absf(c.pos.y - Island.WATER_Y))
		var speed := c.vel.length()
		check(speed > CarDB.TOP[m] * 0.9 and speed < CarDB.TOP[m] * 1.06 and worst < 1.2, "%s makes %.1f m/s of %.1f, at most %.2f m up or down" % [CarDB.NAMES[m], speed, CarDB.TOP[m], worst])
		var yaw := c.yaw
		cmd.move_x = 127
		var round_ := 0.0
		for t in 180:
			CarMotor.step(c, cmd, _plan, DT)
			round_ += angle_difference(yaw, c.yaw)
			yaw = c.yaw
		check(round_ < -0.15 and absf(c.right_up()) < 0.6, "%s turns right by %.2f in three seconds and leans by %.2f" % [CarDB.NAMES[m], -round_, c.right_up()])
		cmd.move_x = 0
		cmd.move_y = 0
		cmd.buttons = InputCmd.JUMP
		var t := 0
		while c.vel != Vector3.ZERO and t < 9000:
			CarMotor.step(c, cmd, _plan, DT)
			t += 1
		cmd.buttons = 0
		check(c.vel == Vector3.ZERO and absf(c.pos.y - Island.WATER_Y) < 0.1, "%s comes to rest after %.0f s, %.2f m from where it should float" % [CarDB.NAMES[m], t / 60.0, c.pos.y - Island.WATER_Y])


## Somebody walks along a dock, takes a boat, drives it and gets off again.
func test_boats_can_be_taken() -> void:
	var v := _visit()
	var boat: Car = null
	for k in range(0, _plan.berths.size(), 7):
		var b := _plan.berths[k]
		v.put(Vector3(b.x, 4.0, b.y))
		for c in v.game.loose:
			if c.berth >= 0 and c.st.model == CarDB.MARLIN and boat == null:
				boat = c
		if boat != null:
			break
	check(boat != null, "a boat lies there")
	v.put(BoatMotor.ashore(boat.st, _plan, 0))
	check(CarMotor.off_from(boat.st, v.p.body.pos) < CarMotor.GET_IN, "%.2f m from it" % CarMotor.off_from(boat.st, v.p.body.pos))
	v.tap(InputCmd.USE)
	check(v.p.body.car == boat and v.p.body.st.seat == 0, "F gets one in")
	var from := boat.st.pos
	for k in 360:
		v.step(InputCmd.FIRE, 127, 20 if k < 200 else 0)
	check(boat.st.pos.distance_to(from) > 8.0 and v.p.body.pos.distance_to(boat.st.pos) < CarDB.HALF_LONG[boat.st.model] + 1.0, "it takes one along: %.0f m" % boat.st.pos.distance_to(from))
	check(v.p.body.st.alive and boat.health > 20.0, "and stays whole: %.0f" % boat.health)
	for k in 600:
		v.step(InputCmd.JUMP)
	v.tap(InputCmd.USE)
	v.wait(1.0)
	check(v.p.body.car == null and v.p.body.st.alive, "F gets one out")
	check(CarMotor.off_from(boat.st, v.p.body.pos) < CarMotor.GET_IN + 1.0, "next to it, %.1f m off" % CarMotor.off_from(boat.st, v.p.body.pos))
	v.wait(2.5) # one is off it first
	v.tap(InputCmd.USE)
	check(v.p.body.car == boat, "and in again, be it out of the water")
	_over(v)


# ------------------------------------------------------------ gas

func test_every_tank_has_a_size() -> void:
	for a: Array in [Fuel.TANK, Fuel.MPG, Fuel.TAKES]:
		check(a.size() == CarDB.ALL, "one of each for every vehicle: %d of %d" % [a.size(), CarDB.ALL])
	var odd := PackedStringArray()
	for m in CarDB.ALL:
		var c := CarState.new()
		c.model = m
		c.grounded = CarDB.KIND[m] == CarDB.ROAD
		c.vel = Vector3(0, 0, -CarDB.TOP[m] * 0.6)
		c.power = 0.7
		var cmd := InputCmd.new()
		cmd.move_y = 90
		var lasts := 0.0 ## minutes
		if m == CarDB.HALYARD:
			c.power = -0.7 # with its engine, not under sail
		while c.fuel > 0.0 and lasts < 1500.0:
			Fuel.burn(c, cmd, 1.0)
			lasts += 1.0 / 60.0
		if lasts < 9.0 or lasts > (150.0 if Fuel.TANK[m] < 1000.0 and m != CarDB.HALYARD and m != CarDB.HADDOCK else 1500.0): # ships go round the world with theirs
			odd.append("%s: %.0f min" % [CarDB.NAMES[m], lasts])
		for luck: float in [0.0, 0.3, 1.0]:
			if Fuel.found(m, luck) < 0.25 or Fuel.found(m, luck) > 1.0:
				odd.append("%s is found with %.2f" % [CarDB.NAMES[m], Fuel.found(m, luck)])
	check(odd.is_empty(), "a full tank lasts a good while, and is empty some day: %s" % ", ".join(odd))
	var at_ease := CarState.new()
	var in_haste := CarState.new()
	var stands := CarState.new()
	at_ease.vel = Vector3(0, 0, -15)
	in_haste.vel = Vector3(0, 0, -CarDB.TOP[0])
	var some := InputCmd.new()
	some.move_y = 40
	var all_of_it := InputCmd.new()
	all_of_it.move_y = 127
	for k in 600:
		Fuel.burn(at_ease, some, 1.0)
		Fuel.burn(in_haste, all_of_it, 1.0)
		Fuel.burn(stands, InputCmd.new(), 1.0)
	check(stands.fuel > at_ease.fuel and at_ease.fuel > in_haste.fuel, "the harder one drives, the more it takes: %.2f, %.2f, %.2f left" % [stands.fuel, at_ease.fuel, in_haste.fuel])
	check(stands.fuel < 1.0, "and an engine that only runs takes some, too")


func test_without_gas_nothing_drives() -> void:
	var c := _on_plain(CarDB.HERON, 20.0)
	c.fuel = 0.0
	_drive(c, 3.0, 0.0, 1.0)
	check(c.vel.length() < 19.0 and c.vel.length() > 5.0, "a car rolls on: %.1f m/s" % c.vel.length())
	_drive(c, 1.0, 1.0)
	check(absf(c.yaw) > 0.05, "one can still steer it")
	_drive(c, 40.0, 0.0, 1.0)
	check(c.vel.length() < 0.3, "until it stands, whatever one does: %.1f m/s" % c.vel.length())
	_drive(c, 2.0, 0.0, -1.0)
	check(c.vel.length() < 0.3, "nor backward")
	c.fuel = 0.5
	_drive(c, 3.0, 0.0, 1.0)
	check(c.vel.length() > 5.0, "and with some gas it goes again")
	# The brakes do not need any.
	c = _on_plain(CarDB.HERON, 25.0)
	c.fuel = 0.0
	_drive(c, 4.0, 0.0, -1.0)
	check(c.vel.length() < 1.0, "it brakes without gas: %.1f m/s" % c.vel.length())
	# A boat drifts, but the wind still blows.
	for m: int in [CarDB.COUNT, CarDB.HALYARD]:
		var far: Array[float] = []
		for full: bool in [false, true]:
			var b := CarState.new()
			b.model = m
			b.pos = Vector3(-4900, Island.WATER_Y, 0)
			b.fuel = 1.0 if full else 0.0
			for k in 900:
				var cmd := _stick(1.0)
				Fuel.burn(b, cmd, DT)
				CarMotor.step(b, cmd, _plan, DT)
			far.append(Vector2(b.pos.x + 4900, b.pos.z).length())
		if m == CarDB.HALYARD:
			check(far[0] > 10.0 and absf(far[0] - far[1]) < 1.0, "a sailboat sails without any: %.0f m, %.0f with" % [far[0], far[1]])
		else:
			check(far[0] < 15.0 and far[1] > 80.0, "%s stays where it is: %.0f m, %.0f with" % [CarDB.NAMES[m], far[0], far[1]])
	# A plane glides, a helicopter sinks softly enough to live.
	for m in range(AirDB.FIRST, CarDB.ALL):
		var flies := AirDB.wings(m)
		var a := _plane(m, Vector3(-4500, 420, 3900 if flies else 1200), 0.0, CarDB.TOP[m] * 0.7 if flies else 10.0)
		a.power = 0.8 if flies else 1.0
		a.fuel = 0.0
		var high := a.pos.y
		var hard := 0.0
		var most := 0.0
		var t := 0
		while t < 120 * 60 and not a.grounded and not a.dead and (not flies or a.pos.y > high - 60.0):
			CarMotor.step(a, _stick(1.0), _plan, DT)
			if not a.grounded:
				hard = -a.vel.y
				most = maxf(most, hard)
			t += 1
		if flies:
			check(a.pos.y < high - 50.0 and a.vel.length() > 12.0 and most < 25.0, "%s glides down without gas: %.0f m in %.0f s, %.0f m/s" % [CarDB.NAMES[m], high - a.pos.y, t / 60.0, a.vel.length()])
			check(a.power < 0.05, "its engine is off")
		else:
			check(a.grounded and most < 11.0 and hard < 4.0 and not a.dead, "%s comes down without gas, at %.1f m/s, and sets itself down at %.1f after %.0f s" % [CarDB.NAMES[m], most, hard, t / 60.0])
			var low := a.pos.y
			for k in 300:
				CarMotor.step(a, _stick(1.0), _plan, DT)
			check(a.pos.y < low + 0.3, "and does not go up again")


func test_gas_stations_have_pumps_and_a_price() -> void:
	var all := Pumps.all(_plan)
	check(all.size() == _plan.tills[Rooms.PETROL].size() and all.size() > 10, "every till has its pumps: %d" % all.size())
	var odd := PackedStringArray()
	var prices := {}
	for s in all:
		var say := func(what: String) -> void: odd.append("%s: %s" % [s.at.round(), what])
		if s.pumps.size() < 6:
			say.call("%d pumps" % (s.pumps.size() / 3))
		if s.sign == Vector3.ZERO or s.sign.y - _plan.ground(s.sign.x, s.sign.z).x < 4.0:
			say.call("no sign one could read")
		prices[Fuel.price(s.at, Fuel.STATION, 0, Fuel.REGULAR)] = true
		for day in 40:
			for what: int in [Fuel.REGULAR, Fuel.DIESEL]:
				var it := Fuel.price(s.at, Fuel.STATION, day, what)
				if it < 3200 or it > 4999 or it % 10 != 9:
					say.call("%s costs %s" % [Fuel.NAMES[what], Fuel.price_text(it)])
			if Fuel.price(s.at, Fuel.STATION, day, Fuel.REGULAR) >= Fuel.price(s.at, Fuel.STATION, day, Fuel.DIESEL):
				say.call("diesel is not the dearer one")
			if absi(Fuel.price(s.at, Fuel.STATION, day, Fuel.REGULAR) - Fuel.price(s.at, Fuel.STATION, day + 1, Fuel.REGULAR)) > 250:
				say.call("a jump overnight on day %d" % day)
		# A car can stand beside a pump, for each kind of pump island on one side at least.
		for k in range(1, s.pumps.size(), 3):
			var p := s.pumps[k]
			var way := Vector3(s.way.x, 0, s.way.y)
			var out := Vector3(-way.z, 0, way.x)
			var fits := 0
			for side: float in [1.0, -1.0]:
				var c := CarState.new()
				c.model = CarDB.BARROW if side > 0.0 else CarDB.HERON
				var at := p + out * side * (CarDB.HALF_WIDE[c.model] + 1.0)
				at.y = _plan.ground(at.x, at.z, p.y + 1.0).x
				CarMotor.put(c, _plan, at, atan2(-way.x, -way.z))
				var was := c.pos
				for t in 30:
					CarMotor.step(c, InputCmd.new(), _plan, DT)
				if Vector2(c.pos.x - was.x, c.pos.z - was.z).length() < 0.2 and absf(c.pos.y - p.y) < 1.5 and Pumps.near(_plan, c) == s:
					fits += 1
			if fits == 0:
				say.call("no car reaches the pump at %s" % p.round())
	check(odd.is_empty(), "all stations are as they should be: %s" % "; ".join(odd))
	check(prices.size() > 5, "not all of them ask the same: %d prices" % prices.size())
	check(Fuel.price_text(3799) == "$3.79" and Fuel.price_text(4059) == "$4.05", "as people say it")
	var days := {}
	for day in 16:
		days[Fuel.price(all[0].at, Fuel.STATION, day, Fuel.REGULAR)] = true
	check(days.size() > 7, "and it is another price every few days: %d in 16" % days.size())
	check(Day.day_at(0.0) == 0 and Day.day_at(14.4 * 3600.0) == 0 and Day.day_at(14.6 * 3600.0) == 1, "a new one at midnight")


func test_digits_of_seven_bars() -> void:
	for n in 10:
		var lit := 0
		for bar: Array in Digits.bars(str(n)):
			lit += int(bar[1])
			var q: PackedVector2Array = bar[0]
			var area := 0.0
			for k in q.size():
				area += q[k].cross(q[(k + 1) % q.size()])
				if q[k].x < -0.01 or q[k].x > Digits.WIDE + 0.01 or q[k].y < -0.01 or q[k].y > 1.01:
					check(false, "a bar of the %d sticks out at %s" % [n, q[k]])
			if area <= 0.0:
				check(false, "a bar of the %d faces away" % n)
		check(lit == [6, 2, 5, 5, 4, 5, 6, 3, 7, 6][n], "a %d has %d bars" % [n, lit])
	check(absf(Digits.wide("8.88") - (Digits.STEP * 2.0 + Digits.DOT + Digits.WIDE)) < 0.001, "a point takes less room")


## Puts a car of theirs at a pump, with so much gas in it.
func _at_pump(v: Visit, model: int, fuel: float, which := 1) -> Car:
	var s := Pumps.all(_plan)[which]
	var way := Vector3(s.way.x, 0, s.way.y)
	var at := s.pumps[1] + Vector3(-way.z, 0, way.x) * (CarDB.HALF_WIDE[model] + 1.0)
	v.put(at + way * 6.0)
	var car := _give_car(v, model)
	CarMotor.put(car.st, _plan, at, atan2(-way.x, -way.z))
	car.pos = car.st.pos
	car.st.fuel = fuel
	v.game.seat(v.p, car)
	v.wait(0.2)
	return car


func test_a_pump_fills_it_up() -> void:
	var v := _visit()
	var car := _at_pump(v, CarDB.HERON, 0.25)
	check(v.p.body.car == car and Pumps.near(_plan, car.st) != null, "a car at a pump")
	v.p.cash = 200
	var price := Pumps.price_at(_plan, car.st, v.game.tick)
	var had := car.st.fuel
	v.tap(InputCmd.TAKE)
	check(car.st.fills, "one press, and it runs")
	v.wait(1.0)
	check(car.st.fuel > had + 0.05 and v.p.cash < 200, "it goes in, and the money goes: %.2f, $%d" % [car.st.fuel, v.p.cash])
	v.wait(9.0)
	check(car.st.fuel > 0.999 and not car.st.fills, "until it is full: %.3f" % car.st.fuel)
	var due := ceili((1.0 - had) * Fuel.TANK[CarDB.HERON] * price / 1000.0)
	check(absi(200 - v.p.cash - due) <= 1, "that was $%d for %.1f gallons, and $%d is right" % [200 - v.p.cash, (1.0 - had) * Fuel.TANK[CarDB.HERON], due])
	var left := v.p.cash
	v.tap(InputCmd.TAKE)
	v.wait(0.5)
	check(v.p.cash == left and not car.st.fills, "nothing goes into a full one")
	# Pressed again it stops, and so it does when one drives off.
	car.st.fuel = 0.3
	v.tap(InputCmd.TAKE)
	v.wait(1.0)
	v.tap(InputCmd.TAKE)
	var then := car.st.fuel
	left = v.p.cash
	v.wait(1.0)
	check(not car.st.fills and then < 0.6 and car.st.fuel <= then and v.p.cash == left, "a second press ends it: %.2f" % then)
	v.tap(InputCmd.TAKE)
	v.wait(0.5)
	check(car.st.fills, "it runs once more")
	for k in 40:
		v.step(0, 127)
	check(not car.st.fills, "whoever drives off is done")
	left = v.p.cash
	v.wait(1.0)
	check(v.p.cash == left, "and pays no more")
	# As much as one has money for.
	car = _at_pump(v, CarDB.HERON, 0.25)
	v.p.cash = 10
	v.tap(InputCmd.TAKE)
	v.wait(9.0)
	check(v.p.cash == 0 and not car.st.fills and absf((car.st.fuel - 0.25) * Fuel.TANK[CarDB.HERON] - 10000.0 / price) < 0.15, "ten dollars buy %.2f gallons" % ((car.st.fuel - 0.25) * Fuel.TANK[CarDB.HERON]))
	then = car.st.fuel
	v.tap(InputCmd.TAKE)
	v.wait(0.5)
	check(car.st.fuel <= then, "and no money buys none")
	# Nobody fills up from the next seat, and nowhere but there.
	v.p.cash = 100
	var friend := _another(v, 12, v.p.body.pos)
	friend.cash = 50
	car.riders[1] = friend.body
	friend.body.car = car
	friend.body.st.car = car.eid
	friend.body.st.seat = 1
	check(not v.game.refuel.press(friend) and friend.cash == 50, "only whoever drives pays")
	v.tap(InputCmd.TAKE)
	v.wait(0.3)
	check(car.st.fills, "it runs")
	v.game._leave_car(v.p.body)
	v.wait(0.3)
	check(not car.st.fills, "and ends when they get out")
	v.game.seat(v.p, car)
	v.tap(InputCmd.TAKE)
	v.wait(0.2)
	v.game._on_gone(11)
	v.wait(0.3)
	check(v.game.refuel.at_it.is_empty(), "or leave altogether")
	_over(v)


func test_gas_for_boats_and_planes() -> void:
	var v := _visit()
	for q: Array in [[Desks.DOCK, CarDB.COUNT + 3], [Desks.APRON, CarDB.FINCH], [Desks.APRON, CarDB.MAYFLY]]:
		var spot := _spot(q[0])
		v.put(spot.at)
		v.wait(0.4)
		var k := Fleet.Kept.new()
		k.model = q[1]
		k.fuel = 0.1
		v.p.fleet = [k]
		v.p.places = 7
		v.p.cash = 1000
		v.game.menus.pick(v.p, Fleet.TAKE)
		v.wait(0.5)
		var car := v.p.body.car
		if car == null:
			check(false, "%s comes out" % CarDB.NAMES[q[1]])
			continue
		check(absf(car.st.fuel - Fuel.LEAST) < 0.02, "out of its place nothing comes with less than a quarter: %.2f" % car.st.fuel)
		var m := v.game.fleet.menu(v.p, v.game.menus.spot(v.p))
		var row: Array = m.rows.filter(func(r: DeskMenu.Row) -> bool: return r.code == Fleet.FILL)
		check(row.size() == 1 and row[0].on and row[0].says.contains("gallons at $"), "there is gas for %s: %s" % [CarDB.NAMES[q[1]], row[0].says if not row.is_empty() else ""])
		v.game.menus.pick(v.p, Fleet.FILL)
		v.wait(9.0)
		check(car.st.fuel > 0.99 and v.p.cash < 1000, "it is full, for $%d" % (1000 - v.p.cash))
		v.game.fleet.put_away(v.p, car)
		v.wait(0.1)
		check(k.fuel > 0.97, "and stays so while it is away: %.2f" % k.fuel)
		check(Fuel.price(spot.at, Fuel.MARINA, 3, Fuel.REGULAR) > Fuel.price(spot.at, Fuel.STATION, 3, Fuel.REGULAR), "on the water it costs more")
	# What a tank had in it is kept with the vehicle, and what was saved before there was gas is full.
	v.p.fleet[0].fuel = 0.42
	var rows := Fleet.to_row(v.p)
	v.p.fleet = []
	Fleet.from_row(v.p, JSON.parse_string(JSON.stringify(rows)))
	check(v.p.fleet.size() == 1 and absf(v.p.fleet[0].fuel - 0.42) < 0.001, "it is written down")
	v.p.fleet = []
	Fleet.from_row(v.p, [[3, 7, 0]])
	check(v.p.fleet.size() == 1 and v.p.fleet[0].fuel == 1.0 and v.p.fleet[0].paint == 7, "and one from before is full")
	_over(v)


func test_nothing_is_found_empty() -> void:
	var v := _visit()
	var least := 1.0
	var most := 0.0
	var all := 0
	for p: Vector3 in [_road(), _spot(Desks.DOCK).at, _spot(Desks.APRON).at, Vector3(560, 10, 2530)]:
		v.put(p)
		v.wait(2.0)
		for e: Ent in v.game.ents.values():
			if e is Car and not e.touched:
				all += 1
				least = minf(least, e.st.fuel)
				most = maxf(most, e.st.fuel)
	check(all > 20 and least >= 0.24 and most > least + 0.3, "%d cars, boats and planes have between %.2f and %.2f" % [all, least, most])
	# It gets less on the way, and stays with the car when one gets out.
	v.put(_road())
	var car := _give_car(v, CarDB.HERON)
	car.st.fuel = 0.5
	v.game.seat(v.p, car)
	for k in 300:
		v.step(0, 127)
	var left := car.st.fuel
	check(left < 0.5 and left > 0.45, "five seconds take a little: %.4f" % left)
	v.game._leave_car(v.p.body)
	v.wait(1.0)
	check(car.st.fuel == left, "with nobody in it, it keeps what it has")
	# And it goes over the wire.
	var w := StreamPeerBuffer.new()
	car.st.fills = true
	car.st.write(w)
	w.seek(0)
	var back := CarState.read(w)
	check(back.fuel == car.st.fuel and back.fills, "the client knows it to the bit")
	_over(v)


# ------------------------------------------------------------ planes and helicopters

func _stick(gas := 0.0, pull := 0.0, roll := 0.0, rudder := 0.0, buttons := 0) -> InputCmd:
	var c := InputCmd.new()
	c.move_y = roundi(clampf(gas, -1.0, 1.0) * 127)
	c.move_x = roundi(clampf(rudder, -1.0, 1.0) * 127)
	c.lean = roundi(clampf(pull, -1.0, 1.0) * -127)
	c.roll = roundi(clampf(roll, -1.0, 1.0) * 127)
	c.buttons = buttons
	return c


func _plane(m: int, at: Vector3, yaw := 0.0, speed := 0.0) -> CarState:
	var c := CarState.new()
	c.model = m
	c.pos = at
	c.face(yaw)
	c.vel = c.forward() * speed
	c.grounded = false
	return c


## Every plane stands on its wheels where it belongs, clear of everything, and one can walk up to it.
func test_planes_stand_where_they_should() -> void:
	check(_plan.runways.size() == 6 and _plan.runways[0][5] and _plan.runways[5][0] == Fort.NAME, "an airport, four strips and the base: %d" % _plan.runways.size())
	check(_plan.stands.size() > 30 and _plan.stands.size() == _plan.stand_kind.size(), "%d places for planes" % _plan.stands.size())
	var kinds := {}
	var north := 0
	for r: Array in _plan.runways:
		north += int(not r[5] and r[2] < -1000.0)
	check(north == 4, "%d strips in the north" % north)
	for k in _plan.stands.size():
		var s := _plan.stands[k]
		var c := CarState.new()
		c.model = AirDB.parks(_plan.stand_kind[k], k)
		kinds[c.model] = true
		if CarDB.is_craft(c.model):
			AirMotor.put(c, _plan, Vector2(s.x, s.y), s.z)
		else:
			CarMotor.put(c, _plan, Vector3(s.x, _plan.ground(s.x, s.y).x, s.y), s.z)
		var was := c.pos
		var bump := 0.0
		for t in 120:
			CarMotor.step(c, InputCmd.new(), _plan, DT)
			bump = maxf(bump, c.bump)
		var n: String = CarDB.NAMES[c.model]
		check(c.pos.distance_to(was) < 0.12 and c.grounded and bump == 0.0, "stand %d: the %s stands still, %.2f m, %.1f" % [k, n, c.pos.distance_to(was), bump])
		if not CarDB.is_craft(c.model):
			continue
		var door := AirMotor.outside(c, _plan, 0)
		check(CarMotor.off_from(c, door) < CarMotor.GET_IN and door.y > Island.WATER_Y, "stand %d: one gets into the %s from where one gets out, %.1f m" % [k, n, CarMotor.off_from(c, door)])
	check(kinds.size() == CarDB.ALL - AirDB.FIRST + 2, "all that flies, a jeep and a truck: %d kinds" % kinds.size())


## Each plane takes off, flies on by itself, turns, and lands again without a scratch.
func test_planes_fly() -> void:
	for m in range(AirDB.FIRST, AirDB.FIRST + AirDB.PLANES):
		var n: String = CarDB.NAMES[m]
		var stall := AirDB.STALL[m - AirDB.FIRST]
		var wet := AirDB.floats(m)
		var y0 := Island.WATER_Y if wet else 3.4
		var c := CarState.new()
		c.model = m
		AirMotor.put(c, _plan, Vector2(-5000, 2150) if wet else Vector2(-4616, 2150), 0.0)
		var from := c.pos
		var t := 0
		while c.grounded and t < 60 * 40 or t < 30:
			CarMotor.step(c, _stick(1.0, 1.0 if c.vel.length() > stall * 1.1 else 0.0), _plan, DT)
			c.snap()
			t += 1
		var ran := c.pos.distance_to(from)
		check(ran < (900.0 if m == CarDB.CONDOR else 420.0) and not c.grounded, "the %s is off the ground after %.0f m" % [n, ran])
		var low := 1e9
		for k in 60 * 12: # and with the stick held back it climbs, and does not fall out of the sky
			CarMotor.step(c, _stick(1.0, 1.0), _plan, DT)
			c.snap()
			low = minf(low, c.vel.length())
		check(c.pos.y - y0 > 45.0 and low > stall * 0.95, "the %s climbs to %.0f m and is never slower than %.2f of its stall" % [n, c.pos.y - y0, low / stall])
		# By itself, high up.
		c = _plane(m, Vector3(-4000, 500, 3000), 0.0, CarDB.TOP[m] * 0.75)
		c.power = 0.8
		for k in 60 * 20:
			CarMotor.step(c, _stick(), _plan, DT)
		check(absf(c.pos.y - 500.0) < 45.0 and absf(AirMotor.bank_of(Basis(c.rot))) < 0.05, "let go, the %s stays at its height: %.0f m" % [n, c.pos.y - 500.0])
		for k in 50:
			CarMotor.step(c, _stick(0, 0, 1.0), _plan, DT)
		var yaw := c.yaw
		for k in 60 * 4:
			CarMotor.step(c, _stick(0, 0.3), _plan, DT)
		check(angle_difference(yaw, c.yaw) < -0.25, "banked to the right, it turns right: %.2f" % angle_difference(yaw, c.yaw))
		# Down again.
		c = _plane(m, Vector3(-5000 if wet else -4616, y0 + 60.0, 2208 + 640), 0.0, stall * 1.35)
		c.vel.y = -stall * 0.08
		c.power = 0.3
		var bump := 0.0
		t = 0
		while t < 60 * 120 and (not c.grounded or c.vel.length() > 0.5):
			var h := c.pos.y - y0
			CarMotor.step(c, _stick(clampf((stall * 1.3 - c.vel.length()) * 0.4, -1, 1) if h > 12.0 else -1.0, clampf((-0.06 * c.vel.length() - c.vel.y) * 0.25, -0.5, 0.5) if h > 8.0 and not c.grounded else 0.0), _plan, DT)
			c.snap()
			bump = maxf(bump, c.bump)
			t += 1
		check(c.grounded and bump == 0.0 and c.pos.z > 400.0, "the %s lands: bump %.1f, stands at %.0f" % [n, bump, c.pos.z])


## On the ground it stands on tires: they turn it, on the spot too, and they stop it.
func test_planes_roll_on_tires() -> void:
	for m in range(AirDB.FIRST, AirDB.FIRST + AirDB.PLANES):
		if AirDB.floats(m):
			continue
		var n: String = CarDB.NAMES[m]
		var large := CarDB.MASS[m] > 20.0
		var put := func(speed: float, power: float) -> CarState:
			var c := CarState.new()
			c.model = m
			AirMotor.put(c, _plan, Vector2(-4616, 2150), 0.0)
			c.vel = c.forward() * speed
			c.power = power
			return c
		var run := func(c: CarState, seconds: float, gas: float, rudder: float, hand := false) -> void:
			var cmd := _stick(gas)
			cmd.move_x = roundi(rudder * 127.0)
			cmd.buttons = InputCmd.JUMP if hand else 0
			for k in roundi(seconds * 60.0):
				CarMotor.step(c, cmd, _plan, DT)
				c.snap()
		var c: CarState = put.call(0.0, 0.0)
		run.call(c, 2.0, 1.0, 0.0)
		check(c.vel.length() > 4.0, "%s: full throttle gets it rolling: %.1f m/s after two seconds" % [n, c.vel.length()])
		c = put.call(0.0, 0.2)
		var from := c.yaw
		run.call(c, 3.0, 0.0, 1.0)
		check(angle_difference(from, c.yaw) < (-0.4 if large else -1.0), "%s turns to the right where it stands: %.0f degrees" % [n, rad_to_deg(-angle_difference(from, c.yaw))])
		c = put.call(6.0, 0.2)
		run.call(c, 1.0, 0.0, -1.0)
		check(c.vel.length() / maxf(c.turn.y, 0.01) < (15.0 if large else 8.0), "%s goes round in %.0f m" % [n, c.vel.length() / maxf(c.turn.y, 0.01)])
		for hand: bool in [false, true]: # the engines still at half their power
			var fast := AirDB.STALL[m - AirDB.FIRST]
			c = put.call(fast, 0.5)
			var at := c.pos
			var t := 0
			while c.vel.length() > 0.5 and t < 60 * 30:
				run.call(c, DT, 0.0 if hand else -1.0, 0.0, hand)
				t += 1
			check(c.pos.distance_to(at) < fast * fast / (5.0 if large else 6.0), "%s stops from %.0f mph with %s in %.0f m" % [n, fast * 2.237, "the brake" if hand else "the throttle back", c.pos.distance_to(at)])


func test_helicopters_fly() -> void:
	for m in range(AirDB.FIRST + AirDB.PLANES, CarDB.ALL):
		var n: String = CarDB.NAMES[m]
		var c := CarState.new()
		c.model = m
		AirMotor.put(c, _plan, Vector2(-4504, 700), 0.0)
		for k in 60 * 10:
			CarMotor.step(c, _stick(1.0), _plan, DT)
			c.snap()
		check(c.pos.y > 25.0, "the %s goes up: %.0f m" % [n, c.pos.y])
		for k in 60 * 4:
			CarMotor.step(c, _stick(), _plan, DT)
		var at := c.pos
		for k in 60 * 5:
			CarMotor.step(c, _stick(), _plan, DT)
		check(c.pos.distance_to(at) < 0.5, "and hovers: %.2f m" % c.pos.distance_to(at))
		for k in 60 * 8:
			CarMotor.step(c, _stick(0, -1.0), _plan, DT)
		check(at.z - c.pos.z > 100.0 and absf(c.pos.y - at.y) < 6.0, "forward %.0f m, up or down %.1f" % [at.z - c.pos.z, c.pos.y - at.y])
		for k in 60 * 25:
			CarMotor.step(c, _stick(0, 0.4 if c.vel.z < -4.0 else 0.0), _plan, DT)
		check(Vector2(c.vel.x, c.vel.z).length() < 1.0, "and stands again: %.1f m/s" % c.vel.length())
		var yaw := c.yaw
		for k in 60:
			CarMotor.step(c, _stick(0, 0, 0, 1.0), _plan, DT)
		check(angle_difference(yaw, c.yaw) < -0.5, "it turns on the spot: %.1f" % angle_difference(yaw, c.yaw))
		c.pos.x = -4504.0
		c.pos.z = 700.0
		var bump := 0.0
		for k in 60 * 25:
			CarMotor.step(c, _stick(-1.0), _plan, DT)
			c.snap()
			bump = maxf(bump, c.bump)
		check(c.grounded and bump == 0.0, "and sets itself down softly: %.1f" % bump)


## Nobody flies away for good, and what comes down hard breaks.
func test_planes_turn_round_and_crash() -> void:
	for m: int in [CarDB.PEREGRINE, CarDB.FINCH]:
		var c := _plane(m, Vector3(0, 400, 6000), PI, CarDB.TOP[m] * 0.9)
		c.power = 1.0
		var far := 0.0
		for k in 60 * 90:
			CarMotor.step(c, _stick(), _plan, DT)
			far = maxf(far, c.pos.z)
			if far > 6200.0 and c.pos.z < 5900.0:
				break
		check(c.pos.z < 5900.0 and far < 8100.0, "the %s comes back from %.0f m out" % [CarDB.NAMES[m], far])
	var c := _plane(CarDB.FINCH, Vector3(-4616, 60, 1000), 0.0, 50.0)
	c.power = 1.0
	var bump := 0.0
	for k in 60 * 8:
		CarMotor.step(c, _stick(1.0, -1.0), _plan, DT)
		bump = maxf(bump, c.bump)
	check(bump > 15.0, "a dive into the ground is a crash: %.0f m/s" % bump)
	for m: int in [CarDB.FINCH, CarDB.CONDOR]:
		c = _plane(m, Vector3(-4616, 40, 900), 0.0, 30.0)
		for k in 60 * 40:
			CarMotor.step(c, _stick(0, 0, 0, 0, InputCmd.NOBODY), _plan, DT)
		check(c.vel == Vector3.ZERO, "without an engine the %s comes down and to rest" % CarDB.NAMES[m])


## Somebody walks up to a plane, flies it with a passenger, and gets out when it stands again.
func test_planes_can_be_taken() -> void:
	var v := _visit()
	v.put(Vector3(-4460, 4.0, 560))
	var plane: Car = null
	var heli: Car = null
	for car in v.game.loose:
		if car.berth >= 0 and car.st.model == CarDB.FINCH and plane == null:
			plane = car
		elif car.berth >= 0 and AirDB.is_air(car.st.model) and not AirDB.wings(car.st.model) and heli == null:
			heli = car
	check(plane != null and heli != null, "planes and helicopters stand there")
	v.put(AirMotor.outside(plane.st, _plan, 0))
	v.tap(InputCmd.USE)
	check(v.p.body.car == plane and v.p.body.st.seat == 0, "F gets one in")
	var friend := _another(v, 12, AirMotor.outside(plane.st, _plan, 1))
	v.wait(1.2)
	friend.body.st.pos = AirMotor.outside(plane.st, _plan, 1)
	friend.body.pos = friend.body.st.pos
	v.game._use(friend)
	v.wait(1.2)
	check(friend.body.car == plane and friend.body.st.seat == 1, "and a friend beside one")
	plane.st.pos = Vector3(-4616, 160, 1500)
	plane.st.vel = Vector3(0, 0, -45)
	plane.st.face(0.0)
	plane.st.power = 1.0
	plane.st.grounded = false
	for k in 120:
		v.step(0, 127)
	check(AirDB.aloft(plane.st) and plane.st.pos.y > 120.0 and friend.body.pos.distance_to(plane.st.pos) < 6.0, "they fly at %.0f m" % plane.st.pos.y)
	AirMotor.put(plane.st, _plan, Vector2(-4616, 1300), 0.0)
	plane.st.vel = Vector3.ZERO
	plane.st.turn = Vector3.ZERO
	plane.st.power = 0.0
	v.wait(1.0)
	v.tap(InputCmd.USE)
	v.wait(1.2)
	check(v.p.body.car == null and v.p.body.st.alive and v.p.body.pos.distance_to(plane.st.pos) < 6.0, "on the ground F gets one out, %.1f m from it" % v.p.body.pos.distance_to(plane.st.pos))
	check(plane.health > 99.0, "and it is whole")
	_over(v)


## From how high up one falls without harm, and from where on one does not live.
func test_falls_hurt() -> void:
	var v := _visit()
	var flat := Vector3(-4460, 0, 700)
	flat.y = _plan.ground(flat.x, flat.z).x
	var b := v.p.body
	var row := {}
	for high: float in [0.6, 1.5, 2.6, 4.0, 6.5, 12.0, 60.0]:
		b.st.health = 100
		b.st.down = 0.0
		b.st.pos = flat + Vector3(0, high, 0)
		b.st.vel = Vector3.ZERO
		b.st.grounded = false
		b.pos = b.st.pos
		v.p.protect_until = 0
		var tumbled := false
		for k in 60 * 6:
			v.step()
			tumbled = tumbled or b.st.down > 0.0
			if b.st.grounded and b.st.down <= 0.0:
				break
		row[high] = [b.st.health, tumbled, b.st.alive]
		if not b.st.alive:
			check(v.p.respawn_tick > v.game.tick, "the hospital takes them")
			v.wait(5.0)
			check(b.st.alive, "and they are on their feet again")
			v.p.protect_until = 0
	check(row[0.6][0] == 100 and row[1.5][0] == 100 and row[2.6][0] == 100 and not row[2.6][1], "a porch or a low wall does no harm")
	check(row[4.0][0] < 95 and row[4.0][0] > 60 and not row[4.0][1], "one story hurts: %d left" % row[4.0][0])
	check(row[6.5][0] < 65 and row[6.5][0] > 15 and row[6.5][1], "two hurt a lot, and one falls over: %d left" % row[6.5][0])
	check(not row[12.0][2] and not row[60.0][2], "nobody lives through a fall from the third floor and higher")
	# And it is the same for whoever else is knocked off something.
	var who: Person = v.game.crowd.spawn(flat + Vector3(8, 0, 0), 77)
	who.st.pos = flat + Vector3(8, 14, 0)
	who.st.grounded = false
	CarMotor.fall_over(who.st)
	for k in 60 * 4:
		if who.st.alive:
			v.game.tumble(who, DT)
	check(not who.st.alive, "a passer-by does not live through it either")
	# Into deep water one can dive from a house, but not from a plane.
	var deep := Vector3(-3000, 0, -5400)
	for x in range(-5000, 5000, 100):
		if _plan.ground(x, 5060).x < Island.WATER_Y - 3.0:
			deep = Vector3(x, Island.WATER_Y, 5060)
			break
	for high: float in [11.0, 160.0]:
		b.st.health = 100
		b.st.pos = deep + Vector3(0, high, 0)
		b.st.vel = Vector3.ZERO
		b.st.grounded = false
		b.st.swims = false
		b.pos = b.st.pos
		v.p.protect_until = 0
		for k in 60 * 9:
			v.step()
			if b.st.swims or not b.st.alive:
				break
		check(b.st.health == 100 and b.st.swims if high < 50.0 else not b.st.alive, "%.0f m into the water: %d left" % [high, b.st.health])
	_over(v)


func _falls_from(high: float, packed := true) -> ActorState:
	var st := ActorState.new()
	var at := Vector3(-4616, 0, 1200)
	at.y = _plan.ground(at.x, at.z).x + high
	st.pos = at
	st.packed = packed
	return st


## It opens, slows them down, goes where they want and sets them down on their feet.
func test_a_parachute_carries_them_down() -> void:
	var st := _falls_from(420.0)
	var most := 0.0
	for k in 60 * 7:
		PlayerSim.step(st, null, _stick(1.0), _plan, DT)
		most = maxf(most, -st.vel.y)
	check(most > 45.0 and most < 54.5, "nobody falls faster than 120 mph: %.0f" % (most * 2.237))
	var along := Vector2(st.vel.x, st.vel.z).length()
	check(along > 11.0 and along < 26.0 and st.vel.z < 0.0, "they steer their fall: %.0f m/s ahead" % along)
	var cmd := _stick()
	cmd.buttons = InputCmd.JUMP
	var from := st.pos.y
	PlayerSim.step(st, null, cmd, _plan, DT)
	check(st.open > 0.0 and not st.packed, "Space opens it")
	var took := 0
	while -st.vel.y > 7.0 and took < 600:
		PlayerSim.step(st, null, _stick(), _plan, DT)
		took += 1
	check(from - st.pos.y < 65.0 and took < 150, "and they hang under it after %.0f m and %.1f s" % [from - st.pos.y, took * DT])
	var kinds := {}
	for how: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(-1, 0)]:
		for k in 120:
			PlayerSim.step(st, null, _stick(how.x), _plan, DT)
		kinds[how.x] = Vector2(Vector2(st.vel.x, st.vel.z).length(), -st.vel.y)
	check(kinds[1.0].x > kinds[0.0].x + 3.0 and kinds[1.0].y > kinds[0.0].y + 1.0 and kinds[-1.0].x < kinds[0.0].x - 3.0 and kinds[-1.0].y < kinds[0.0].y, "ahead it is quicker, back it is softer: %s" % kinds)
	var yaw := st.yaw
	for k in 60:
		PlayerSim.step(st, null, _stick(0, 0, 0, 1.0), _plan, DT)
	check(absf(angle_difference(yaw, st.yaw) + FootMotor.TURNS) < 0.1, "to the right it turns right")
	var shot := PlayerSim.step(st, null, _stick(0, 0, 0, 0, InputCmd.FIRE), _plan, DT)
	check(shot == null, "with both hands full")
	var hard := 0.0
	var time := 0
	while not st.grounded and time < 60 * 200:
		PlayerSim.step(st, null, _stick(1.0), _plan, DT)
		hard = maxf(hard, st.landed)
		time += 1
	check(st.grounded and hard > 0.0 and FootMotor.harm_of(hard, false) == 0.0 and st.down <= 0.0 and st.open == 0.0, "even at its quickest it sets them down unhurt, at %.1f m/s" % hard)
	# How late is too late?
	var saved := 0.0
	for high: float in [30.0, 40.0, 50.0, 60.0, 70.0, 80.0]:
		st = _falls_from(high)
		st.vel.y = -54.0
		cmd.buttons = InputCmd.JUMP
		hard = 0.0
		for k in 60 * 30:
			PlayerSim.step(st, null, cmd if k == 0 else _stick(), _plan, DT)
			hard = maxf(hard, st.landed)
			if st.grounded:
				break
		if FootMotor.harm_of(hard, false) == 0.0 and saved == 0.0:
			saved = high
	check(saved > 30.0 and saved <= 70.0, "from full speed it takes %.0f m" % saved)
	# Off a roof as well, but not off a chair, and not without one.
	st = _falls_from(3.0)
	PlayerSim.step(st, null, cmd, _plan, DT)
	check(st.open == 0.0 and st.packed, "too low for it")
	st = _falls_from(20.0, false)
	PlayerSim.step(st, null, cmd, _plan, DT)
	check(st.open == 0.0, "who has none has none")


func test_a_parachute_goes_over_the_wire() -> void:
	var st := ActorState.new()
	st.packed = true
	for open: float in [0.0, 0.62]:
		st.open = open
		var w := StreamPeerBuffer.new()
		st.write(w)
		w.seek(0)
		var back := ActorState.read(w)
		check(back.packed and absf(back.open - open) < 0.001 and w.get_available_bytes() == 0 and not back.differs(st), "all of it arrives")
	var who := Person.new()
	who.st.pos = Vector3(100, 500, -200)
	for how in 5:
		who.st.packed = how in [1, 2]
		who.st.open = 0.5 if how == 3 else 0.0
		who.st.vel.y = -40.0 if how in [2, 4] else 0.0
		who.st.pitch = -1.5 if how == 0 else 1.5
		var w := StreamPeerBuffer.new()
		who.pack(w)
		w.seek(0)
		var s := Remote.Sample.read(w, 1)
		check((s.flags & (Protocol.P_AIMS | Protocol.P_LOADS)) == 0, "nobody leans who does not steer")
		check((s.flags & Protocol.P_PACKED != 0) == (how in [1, 2, 3]) and s.hangs == (how == 3) and s.dives == (how in [2, 4]) and not s.down and absf(s.pitch) <= 1.51 and (s.pitch == 0.0) == (how >= 2), "everybody sees it, %d" % how)


## Who steers forward or back in the air leans that way, and everybody sees it.
func test_a_skydiver_leans_where_they_steer() -> void:
	for open: float in [0.0, 1.0]:
		for push: int in [127, 0, -127]:
			var who := Person.new()
			who.st.pos = Vector3(-300, 900, 2600)
			who.st.vel = Vector3(0, -40.0 if open == 0.0 else -5.0, 0)
			who.st.packed = open == 0.0
			who.st.open = open
			who.st.grounded = false
			var cmd := InputCmd.new()
			cmd.move_y = push
			for k in 30:
				PlayerSim.step(who.st, null, cmd, _plan, DT)
			check(signf(who.st.tips.y) == signf(push) and absf(who.st.tips.x) < 0.1, "steering %d they lean %s" % [push, who.st.tips])
			var w := StreamPeerBuffer.new()
			who.pack(w)
			w.seek(0)
			var s := Remote.Sample.read(w, 1)
			check((s.flags & Protocol.P_TIPS_AHEAD != 0) == (push > 0) and (s.flags & Protocol.P_TIPS_BACK != 0) == (push < 0), "and others are told")


## No height is forbidden: a plane climbs until the air is too thin for its engines.
func test_planes_climb_until_the_air_is_thin() -> void:
	for m in range(AirDB.FIRST, CarDB.ALL):
		var i := m - AirDB.FIRST
		var most := AirDB.CEILING[i]
		var gains := []
		for part: float in [0.2, 0.7, 1.08]:
			var c := _plane(m, Vector3(-3000, most * part, 3000), 0.0, AirDB.STALL[i] * 1.6)
			c.power = 1.0
			var from := 0.0
			for k in 60 * 40:
				CarMotor.step(c, _stick(1.0, clampf((c.vel.length() - AirDB.STALL[i] * 1.6) * 0.12, -0.5, 0.5) if AirDB.wings(m) else 0.0), _plan, DT)
				c.pos.x = -3000.0
				c.pos.z = 3000.0
				if k == 60 * 20:
					from = c.pos.y
			gains.append((c.pos.y - from) / 20.0)
		check(gains[0] > 2.0 and gains[1] > 0.3 and gains[1] < gains[0] and gains[2] < 0.0, "the %s climbs with %.1f m/s, high up with %.1f, and above %.0f ft it sinks with %.1f" % [CarDB.NAMES[m], gains[0], gains[1], most * 3.28, gains[2]])


## Somebody jumps out of a plane: with its speed, not into its tail. The friend beside them
## takes over, and when they have jumped as well it veers off, crashes, burns, and is gone.
func test_planes_without_a_pilot_crash() -> void:
	var v := _visit()
	v.put(Vector3(-4460, 4.0, 560))
	for heli: bool in [false, true]:
		var plane: Car = null
		for car in v.game.loose:
			if car.berth >= 0 and AirDB.is_air(car.st.model) and AirDB.wings(car.st.model) != heli and (heli or car.st.model == CarDB.FINCH) and not car.touched:
				plane = car
				break
		if plane == null:
			check(false, "there is one to take")
			continue
		var called: String = CarDB.NAMES[plane.st.model]
		var friend: ServerPlayer = v.friends[0] if not v.friends.is_empty() else null
		v.put(AirMotor.outside(plane.st, _plan, 0))
		v.tap(InputCmd.USE)
		if friend == null:
			friend = _another(v, 12, AirMotor.outside(plane.st, _plan, 1))
		v.wait(1.2)
		friend.body.st.pos = AirMotor.outside(plane.st, _plan, 1)
		friend.body.pos = friend.body.st.pos
		v.game._use(friend)
		v.wait(1.2)
		check(v.p.body.car == plane and friend.body.car == plane, "both are in the %s" % called)
		plane.st.pos = Vector3(-4616, 260, 1500)
		plane.st.vel = Vector3(0, 0, -45.0 if not heli else -20.0)
		plane.st.face(0.0)
		plane.st.power = 1.0
		plane.st.grounded = false
		for k in 60:
			v.step(0, 0)
		var b := v.p.body
		var went := plane.st.vel
		v.p.protect_until = 0
		friend.protect_until = 0
		v.step(InputCmd.USE)
		check(b.car == null and b.st.alive and b.st.vel.distance_to(went) < 3.0 and b.st.packed, "one gets out of the %s in the air, as fast as it goes" % called)
		var hit := false
		for k in 90:
			v.step(0, 0)
			hit = hit or b.st.bump > 0.0 or b.st.down > 0.0
		check(not hit and b.st.health == 100 and b.st.pos.y < plane.st.pos.y - 8.0, "clear of it: %.0f m under it" % (plane.st.pos.y - b.st.pos.y))
		check(plane.astray != 0 and not plane.st.dead, "nobody flies it now")
		v.game._move_over(friend)
		for k in 60:
			v.step(0, 0)
		check(friend.body.st.seat == 0 and plane.astray == 0 and not plane.st.dead, "the friend takes over")
		v.step(InputCmd.JUMP)
		v.step()
		check(b.st.open > 0.0, "Space opens the parachute")
		v.game._use(friend)
		check(friend.body.car == null and friend.body.st.packed, "and the friend jumps as well")
		var most := 0.0
		var took := 0
		var berth := plane.berth
		while not plane.st.dead and took < 60 * 60:
			v.step()
			took += 1
			most = maxf(most, absf(AirMotor.bank_of(Basis(plane.st.rot))))
			if took == 200:
				friend.body.st.packed = false # that one is not to be watched
		check(plane.st.dead and took > 60 * 4 and took < 60 * 50 and most > 0.35, "the %s veers off and blows up after %.0f s" % [called, took * DT])
		var stays := 0
		while not plane.gone and stays < 60 * 60:
			v.step()
			stays += 1
		check(plane.gone and stays > 60 * 5 and stays < 60 * 20, "what is left of it is gone after %.0f s" % (stays * DT))
		check(v.game.harbors._taken.get(berth) != plane, "and its place is free for another")
		var time := 0
		while not b.st.grounded and not b.st.swims and time < 60 * 120:
			v.step()
			time += 1
		check(b.st.alive and b.st.health == 100 and time > 60, "whoever has a parachute lands unhurt")
		v.wait(6.0)
		if not friend.body.st.alive:
			v.wait(5.0)
		friend.body.st.pos = v.p.body.st.pos + Vector3(3, 0, 0)
		v.put(Vector3(-4460, 4.0, 560))
	_over(v)


## What has blown up in the air falls down there, and does not glide on for a mile.
func test_wrecks_do_not_fly() -> void:
	for m in range(AirDB.FIRST, CarDB.ALL):
		var c := CarState.new()
		c.model = m
		c.pos = Vector3(-4616, 160, 1500)
		c.face(0.0)
		c.vel = c.forward() * CarDB.TOP[m] * 0.8
		c.power = 1.0
		c.grounded = false
		c.dead = true
		var nothing := InputCmd.new()
		nothing.buttons = InputCmd.NOBODY
		var took := 0
		while not c.grounded and took < 60 * 30:
			AirMotor.step(c, nothing, _plan, DT)
			took += 1
		var went := Vector2(c.pos.x + 4616, c.pos.z - 1500).length()
		check(c.grounded and took < 60 * 9 and went < 340.0, "the wreck of the %s drops %.0f m on, after %.1f s" % [CarDB.NAMES[m], went, took * DT])
		for k in 60 * 12:
			AirMotor.step(c, nothing, _plan, DT)
		check(c.vel.length() < 0.5, "and stays there")


## Wherever one looks at a car from, one sees the outside of something and not through it, and the paint
## is as smooth to the light as it is to the hand.
func test_cars_have_no_holes() -> void:
	var rng := RandomNumberGenerator.new()
	for m in CarDB.COUNT:
		rng.seed = 7
		for level in [CarKit.NEAR, CarKit.MID]:
			var a: Array = CarKit.read().cars[m][["near", "mid"][level]][0]
			var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
			var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
			var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
			var all := PackedVector3Array()
			var paint := 0.0
			var rough := 0.0
			for i in range(0, idx.size(), 3):
				var p := v[idx[i]] * 100.0 # the rays miss triangles that are very small
				var q := v[idx[i + 1]] * 100.0
				var r := v[idx[i + 2]] * 100.0
				all.append_array([p, q, r])
				if int(uv[idx[i]].x + 0.5) == CarKit.PAINT:
					var out := (r - p).cross(q - p)
					paint += out.length()
					if out.dot(n[idx[i]]) < 0.8 * out.length() or out.dot(n[idx[i + 1]]) < 0.8 * out.length() or out.dot(n[idx[i + 2]]) < 0.8 * out.length():
						rough += out.length()
			var faces := TriangleMesh.new()
			faces.create_from_faces(all)
			var seen := 0
			var through := 0
			for k in 3000:
				var to := Vector3(rng.randf_range(-0.9, 0.9), rng.randf_range(0.3, 1.5), rng.randf_range(-0.9, 0.9) * CarDB.HALF_LONG[m]) * 100.0
				var from := to + Vector3(rng.randfn(), absf(rng.randfn()) * 0.7 + 0.02, rng.randfn()).normalized() * 800.0
				var hit := faces.intersect_ray(from, (to - from).normalized())
				if hit.is_empty():
					continue
				seen += 1
				var f: int = hit.face_index * 3
				through += int((all[f + 1] - all[f]).cross(all[f + 2] - all[f]).dot(to - from) < 0.0)
			check(seen > 2000 and through * 100 < seen * [1, 3][level], "%s: %d of %d looks go through a hole" % [CarDB.NAMES[m], through, seen])
			check(level == CarKit.MID or rough < paint * 0.04, "%s: %.1f %% of the paint has light on it that does not belong there" % [CarDB.NAMES[m], 100.0 * rough / maxf(paint, 0.001)])


## Pilots sit inside, have their hands on something, and there is a sound for every engine.
func test_planes_are_drawn_whole() -> void:
	for m in range(AirDB.FIRST, CarDB.ALL):
		var n: String = CarDB.NAMES[m]
		var i := m - AirDB.FIRST
		for seat: Vector3 in AirDB.SEATS[i]:
			check(absf(seat.x) + 0.15 < CarDB.HALF_WIDE[m] and seat.y > AirDB.BELLY[i] - 0.1 and seat.y + 0.9 < AirDB.ROOF[i] + 0.35 and absf(seat.z) < CarDB.HALF_LONG[m], "%s: a seat at %s is inside" % [n, seat])
		var near := AirKit.near(m)
		var far := AirKit.far(m)
		var count := func(mesh: Mesh) -> int:
			var sum := 0
			for s in mesh.get_surface_count():
				var a := mesh.surface_get_arrays(s)
				sum += (a[Mesh.ARRAY_INDEX].size() if a[Mesh.ARRAY_INDEX] != null else a[Mesh.ARRAY_VERTEX].size()) / 3
			return sum
		check(count.call(near) > 1000 and count.call(near) < 6000 and count.call(far) < count.call(near) * 0.6, "%s: %d triangles near by and %d far off" % [n, count.call(near), count.call(far)])
		var box := near.get_aabb()
		var half := AirDB.WINGS[i][1] as float if i < AirDB.PLANES else AirDB.ROTOR[i].y
		check(absf(box.size.z - CarDB.HALF_LONG[m] * 2.0) < 1.5 or i >= AirDB.PLANES, "%s: as long as it says, %.1f and %.1f m" % [n, box.size.z, CarDB.HALF_LONG[m] * 2.0])
		check(absf(box.end.x - half) < 0.6, "%s: as wide as it says, %.1f and %.1f m" % [n, box.end.x, half])
		check(ResourceLoader.exists("res://client/sounds/%s.wav" % Sfx.AIRCRAFT[i][0]), "%s: there is a sound for it" % n)


func test_ladders_lead_out_of_the_water() -> void:
	check(_plan.ladders.size() > 150, "%d ladders" % _plan.ladders.size())
	var stuck := 0
	var tried := 0
	for k in range(0, _plan.ladders.size(), 5):
		var l := _plan.ladders[k]
		var st := ActorState.new()
		var out := Vector3(cos(l.w), 0, sin(l.w))
		st.pos = Vector3(l.x, Island.WATER_Y - 1.0, l.z) + out * 0.7
		if _plan.look(st.pos.x, st.pos.z, 0.5, true).x > Island.WATER_Y - 1.2 or _plan.push_out(st.pos.x, st.pos.z, 0.3, -1.0, 0.4).distance_to(Vector2(st.pos.x, st.pos.z)) > 0.1:
			continue
		tried += 1
		var c := InputCmd.new()
		c.yaw = atan2(out.x, out.z)
		c.move_y = 127
		c.buttons = InputCmd.JUMP
		for t in 300:
			FootMotor.step(st, c, _plan, DT)
			if st.grounded and st.pos.y > l.y - 0.1:
				break
		if not (st.grounded and st.pos.y > l.y - 0.1):
			stuck += 1
			if stuck < 4:
				print("        ladder %d at (%.0f, %.0f), top %.1f: got to %s" % [k, l.x, l.z, l.y, st.pos])
	check(tried > 30 and stuck == 0, "%d of %d lead nowhere" % [stuck, tried])


func test_streets_end_before_the_water() -> void:
	var wet := 0
	var g := RoadGraph.new(_plan)
	for n in _plan.node_x.size():
		if g.ways_at(n) == 1 and g.edges_at(n).size() == 1 and _plan.edge_cls[g.edges_at(n)[0]] != Island.PIER:
			wet += int(_plan.land_y(_plan.node_x[n], _plan.node_z[n]) < Island.WATER_Y + 0.5)
	check(wet == 0, "%d streets end in the water" % wet)


func test_water_ends_a_car() -> void:
	var v := _visit()
	v.put(_road())
	var car := _give_car(v)
	v.tap(InputCmd.USE)
	var sea := Vector3(-300, Island.WATER_Y, 4900)
	check(_plan.ground(sea.x, sea.z).y == Island.WATER, "there is sea to the south")
	car.st.pos = sea
	v.wait(3.0)
	check(car.st.dead, "the car is done for")
	v.tap(InputCmd.USE)
	v.wait(1.0)
	check(v.p.body.car == null and v.p.body.st.alive and v.p.body.st.swims, "its driver swims")
	_over(v)


func test_dying_costs_money() -> void:
	var v := _visit()
	v.p.cash = 1000
	v.game.hurt(v.p.body, 500.0, null, Vector3.ZERO)
	check(not v.p.body.st.alive and v.p.cash == 900, "the hospital takes its share")
	v.wait(5.0)
	check(v.p.body.st.alive and v.p.body.st.health == ActorState.MAX_HEALTH, "and sends one back out")
	v.game.hurt(v.p.body, 50.0, null, Vector3.ZERO)
	check(v.p.body.st.health == ActorState.MAX_HEALTH, "with a moment's grace")
	_over(v)


func test_police_arrest_whoever_stands_still() -> void:
	var v := _visit(true)
	v.put(_road())
	v.p.cash = 600
	v.p.heat = 20.0
	v.p.seen_tick = v.game.tick
	check(v.p.level() == 1, "a little heat is the first level")
	var came := false
	for k in 60:
		v.wait(1.0)
		came = came or not v.game.police.cars.is_empty()
		if v.p.heat == 0.0:
			break
		if v.game.police.officers.is_empty():
			v.p.heat = 20.0 # however long the way here takes them
	check(came, "a car comes")
	check(v.p.cash == 500 and v.p.heat == 0.0, "they are arrested and fined, now %s and heat %.0f" % [Money.text(v.p.cash), v.p.heat])
	_over(v)


func test_police_shoot_at_the_worst() -> void:
	var v := _visit(true)
	v.put(_road())
	v.p.heat = 100.0
	v.p.seen_tick = v.game.tick
	var hurt := false
	for k in 70:
		v.wait(1.0)
		v.p.heat = maxf(v.p.heat, 80.0) if v.p.body.st.alive and not hurt else v.p.heat
		if v.p.body.st.health < ActorState.MAX_HEALTH or not v.p.body.st.alive:
			hurt = true
			break
	check(hurt, "standing still at level four hurts")
	_over(v)


func test_police_lose_sight() -> void:
	var v := _visit(true)
	v.p.heat = 20.0
	v.p.seen_tick = v.game.tick
	v.game.police.cars.clear()
	v.put(Vector3(-300, Island.WATER_Y, 4900)) # out at sea nobody looks
	v.wait(16.0)
	check(v.p.level() == 0, "heat goes down out of sight, now %.0f" % v.p.heat)
	_over(v)


func test_crime_needs_a_witness() -> void:
	var v := _visit(true)
	v.put(Vector3(-300, Island.WATER_Y, 4900))
	v.game.police.report(v.p, 20.0, v.p.body.pos, 40.0, 4)
	check(v.p.heat == 0.0, "nobody saw it")
	_over(v)


func test_stars_come_slowly() -> void:
	var v := _visit(true)
	v.put(_road())
	v.p.heat = 10.0 # so that they know one already
	v.p.seen_tick = v.game.tick
	for k in 200:
		v.game.police.report(v.p, 2.0, v.p.body.pos, 40.0, 1)
	check(v.p.level() == 1, "however many dents one makes, it is one star")
	v.p.heat = 10.0
	var kills := 0
	while v.p.level() < 3 and kills < 50:
		var who := Person.new()
		who.role = Person.WALKER
		who.st.pos = v.p.body.pos + Vector3(2, 0, 0)
		v.game.add(who)
		for shot in 4:
			v.game.hurt(who, 27.0, v.p, v.p.body.pos)
		kills += 1
		if kills == 1:
			check(v.p.level() == 1, "nor does one walker lead to a second one")
	check(kills >= 4, "three take a good deal: %d" % kills)
	for k in 50:
		v.game.police.report(v.p, 12.0, v.p.body.pos, 40.0, 3)
	check(v.p.level() == 3, "and the fourth is for those who fight the police")
	v.game.police.report(v.p, 30.0, v.p.body.pos, 40.0, 4)
	check(v.p.level() == 4, "who do get it")
	_over(v)


func test_what_one_earns_is_kept() -> void:
	var word := "a word nobody could guess"
	var v := _visit(false, word)
	check(v.p.cash == GameServer.START_CASH, "everybody starts alike")
	v.p.cash = 777
	v.p.body.st.owned |= 1 << WeaponDB.SMG
	v.game._on_gone(11)
	v.game.ledger.save()
	v.game.queue_free()
	v = _visit(false, word)
	check(v.p.cash == 777 and v.p.body.st.owned & (1 << WeaponDB.SMG) != 0, "and gets back what they had")
	var other := _greet(v.game, 13, "Thief", "another word entirely")
	check(other.cash == GameServer.START_CASH, "nobody else does")
	check(not FileAccess.get_file_as_string(Ledger.path).contains(word), "the word itself is not in the file")
	v.p.cash = 1234
	v.wait(3.1)
	var row: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Ledger.path))[v.p.token]
	check(int(row.cash) == 1234, "and it is on the disk soon, for a server that is switched off: %d" % row.cash)
	_over(v)


# ------------------------------------------------------------ police stations, and what one keeps

func test_stations_and_garages_are_sound() -> void:
	var odd := PackedStringArray()
	for r in _plan.rooms_of(Rooms.POLICE):
		var p := _plan.room_plan(r)
		var say := func(what: String) -> void: odd.append("station %d at %s: %s" % [r, _plan.in_room(r, Vector3.ZERO).round(), what])
		var there := func(q: Vector2) -> Vector3: return _plan.in_room(r, Vector3(q.x, 0.05, q.y))
		for q: Vector2 in p.cells + ([p.evidence, p.power, p.shelf, p.till] as Array[Vector2]):
			var at: Vector3 = there.call(q)
			if _plan.push_out(at.x, at.z, 0.34, at.y + 0.5, at.y + 1.7).distance_to(Vector2(at.x, at.z)) > 0.02:
				say.call("no room to stand at %s" % q)
		# Out of a cell nobody gets by walking and jumping about.
		for k in 2:
			for way in 8:
				var st := ActorState.new()
				st.pos = there.call(p.cells[k])
				var cmd := InputCmd.new()
				cmd.yaw = way * TAU / 8.0
				cmd.move_y = 127
				cmd.buttons = InputCmd.SPRINT
				for t in 150:
					cmd.buttons ^= InputCmd.JUMP if t % 20 == 0 else 0
					cmd.quantize()
					FootMotor.step(st, cmd, _plan, DT)
				var q := _plan.to_room(r, st.pos)
				if Vector2(q.x, q.z).distance_to(p.cells[k]) > Jail.INSIDE:
					say.call("out of cell %d towards %d: %s" % [k, way, q])
		# Nor into the yard, but over its wall one can.
		var before: Vector3 = _plan.in_room(r, Vector3(signf(p.shelf.x) * 10.0, 0.1, -_plan.ob_hz[_plan.room_ob[r]] - 4.0))
		for jumps: bool in [false, true]:
			var st := ActorState.new()
			st.pos = before
			var cmd := InputCmd.new()
			cmd.yaw = _plan.room_yaw(r, PI)
			cmd.move_y = 127
			for t in 240:
				cmd.buttons = InputCmd.JUMP if jumps and t % 30 < 15 else 0
				cmd.quantize()
				FootMotor.step(st, cmd, _plan, DT)
			var q := _plan.to_room(r, st.pos)
			if (q.z > -_plan.ob_hz[_plan.room_ob[r]] + 0.3) != jumps:
				say.call("%s over the gate: %s" % ["not" if jumps else "walked", q])
		# A car gets out by the gate and onto the road, once that is open.
		var gate := -1
		for n in range(_plan.room_panes[r], _plan.room_panes[r + 1]):
			if _plan.pane_kind(n) == Rooms.GATE:
				gate = n
		_plan.break_pane(gate, true)
		for bay in p.bays:
			var c := CarState.new()
			c.model = CarDB.HERON
			CarMotor.put(c, _plan, there.call(bay), _plan.room_yaw(r))
			var cmd := InputCmd.new()
			cmd.move_y = 90
			var gate_x := signf(p.shelf.x) * 10.0
			for t in 260:
				var q := _plan.to_room(r, c.pos)
				var to := Vector2(gate_x - q.x, -_plan.ob_hz[_plan.room_ob[r]] - 3.0 - q.z)
				if q.z < -_plan.ob_hz[_plan.room_ob[r]] - 1.0:
					break
				var goal := _plan.room_yaw(r, atan2(-to.x, -to.y))
				cmd.move_x = clampi(int(-angle_difference(c.yaw, goal) * 260.0), -127, 127)
				cmd.quantize()
				CarMotor.step(c, cmd, _plan, DT)
			if _plan.to_room(r, c.pos).z > -_plan.ob_hz[_plan.room_ob[r]] - 0.8:
				say.call("a car does not get out of the bay at %s: %s" % [bay, _plan.to_room(r, c.pos)])
		_plan.break_pane(gate, false)
	var kinds := {}
	for s in Desks.all(_plan):
		kinds[s.kind] = kinds.get(s.kind, 0) + 1
		var g := _plan.ground(s.at.x, s.at.z, s.at.y + 1.0)
		if absf(g.x - s.at.y) > 0.15 or g.y == Island.WATER or _plan.push_out(s.at.x, s.at.z, 0.34, s.at.y + 0.5, s.at.y + 1.7).distance_to(Vector2(s.at.x, s.at.z)) > 0.02:
			odd.append("nobody can stand at %s, %s" % [s.at, s.name])
		if s.kind == Desks.RING: # room for the largest car, and from there straight onto the street
			var fwd := Vector3(-sin(s.out), 0, -cos(s.out))
			var c := CarState.new()
			c.model = CarDB.BARROW
			CarMotor.put(c, _plan, s.at, s.out)
			var cmd := InputCmd.new()
			cmd.move_y = 127
			for t in 200:
				CarMotor.step(c, cmd, _plan, DT)
				if (c.pos - s.at).dot(fwd) > 6.0:
					break
			if (c.pos - s.at).dot(fwd) < 6.0:
				odd.append("a truck does not get away from the garage at %s" % s.at)
	check(odd.is_empty(), "stations and garages: %s" % ["; ".join(odd)])
	check(kinds.get(Desks.FRONT, 0) >= 9 and kinds.get(Desks.RING, 0) >= 7 and kinds.get(Desks.BAY, 0) >= 8 and kinds.get(Desks.PAINTERS, 0) == kinds.get(Desks.BAY, 0) and kinds.get(Desks.DOCK, 0) == 6 and kinds.get(Desks.APRON, 0) == 5, "enough of each: %s" % kinds)


func test_an_arrest_leads_to_a_cell() -> void:
	var v := _visit(true)
	v.put(_plan.room_door(_plan.rooms_of(Rooms.POLICE)[2])[0] + Vector3(60, 0, 60))
	v.put(_plan.clinics[3])
	v.p.cash = 1000
	v.p.body.st.owned = 0b1111
	var car := _give_car(v, CarDB.HERON)
	v.tap(InputCmd.USE)
	v.wait(1.5)
	v.tap(InputCmd.USE)
	v.wait(1.2)
	check(v.p.body.car == null and v.p.drove == car, "they came by car")
	v.p.cargo = Crate.new()
	v.p.cargo.pay = 400
	v.p.cargo.goal = _plan.spots[0]
	v.p.heat = 40.0
	v.game.arrest(v.p)
	var s := v.game.custody.nearest(v.p.body.pos)
	var r := v.game.custody.rooms[s]
	check(v.p.job is Jail and v.p.cash == 1000 - 1000 / 6 and v.p.heat == 0.0, "arrested, and fined")
	check(v.p.body.st.owned == 1 and v.p.owned() == 0b1111, "without weapons, which are theirs all the same")
	check(_plan.room_at(v.p.body.pos) == r and v.p.cargo == null, "in the station")
	check(car.yard == s and absf(_plan.to_room(r, car.pos).z - 2.2) < 0.3, "the car stands in the yard: %s" % _plan.to_room(r, car.pos))
	check(v.game.runs.crates.any(func(c: Crate) -> bool: return c.yard == s and c.pay == 400), "and the cargo lies there")
	var t := v.p.job.task(v.p)
	check(t.clock == JobTask.DOWN and t.key.contains("$300"), "the clock runs, and bail is known: %s" % t.key)
	v.wait(5.0)
	check(v.p.job is Jail, "nobody gets out by waiting a little")
	v.game.jobs.asks(v.p, Jobs.QUIT, 0)
	check(v.p.job is Jail, "nor by giving up")
	v.wait(56.0)
	check(v.p.job == null and v.p.body.st.owned == 0b1111 and v.p.body.pos.distance_to(v.game.custody.door(s)) < 3.0, "after a minute they are before the door, with what is theirs")
	# At the counter one gets both back.
	v.game.crowd._open_stores(v.p.body.pos)
	var spot: Desks.Spot = null
	for q in Desks.all(_plan):
		if q.kind == Desks.FRONT and q.room == r:
			spot = q
	v.put(spot.at)
	for k in 40:
		if v.game.menus.spot(v.p) == spot:
			break
		v.wait(0.25)
	check(v.game.menus.spot(v.p) == spot, "the officer comes to the counter")
	var m := v.game.custody.menu(v.p, spot)
	check(m.rows.size() == 3 and m.rows[0].right == "$100" and m.rows[1].right == "$250", "cargo and car can be had back: %s" % [m.rows.map(func(q: DeskMenu.Row) -> String: return q.says + " " + q.right)])
	var cash := v.p.cash
	v.game.menus.pick(v.p, Custody.CAR + car.bay)
	check(car.paid and v.p.cash == cash - 250 and v.game.panes.size() == 1, "the gate is open")
	v.game.menus.pick(v.p, Custody.CARGO)
	check(v.p.cargo != null and v.p.cargo.pay == 400 and v.p.cash == cash - 350, "and the cargo is theirs again")
	v.p.heat = 0.0
	v.put(car.pos + Basis(Vector3.UP, car.yaw) * Vector3(-1.6, 0.2, 0.0))
	v.tap(InputCmd.USE)
	check(v.p.body.car == car and v.p.heat == 0.0 and car.yard == -1, "one's own car is no theft")
	_over(v)


func test_friends_get_one_out() -> void:
	var v := _visit(true)
	v.put(_plan.clinics[2])
	v.p.body.st.owned = 0b11
	v.game.arrest(v.p)
	var job: Jail = v.p.job
	var r := v.game.custody.rooms[job.station]
	var q := _plan.room_plan(r).cells[job.cell]
	var friend := _another(v, 12, _plan.in_room(r, Vector3(q.x, 0.05, q.y - 3.4)))
	friend.body.st.owned = 0b11
	v.wait(0.2)
	var eye := friend.body.pos + Vector3(0, 1.5, 0)
	var lock := _plan.in_room(r, Vector3(q.x, 1.1, 3.6))
	v.game.fire(friend.body, friend, WeaponDB.FISTS, eye, [(lock - eye).normalized()], -1.0, 1.0)
	check(_plan.pane_whole(job.pane), "a fist does nothing to the bars")
	for k in GameServer.LOCKS[Rooms.CELL]:
		check(_plan.pane_whole(job.pane), "bullet %d does not do it" % k)
		v.game.fire(friend.body, friend, WeaponDB.PISTOL, eye, [(lock - eye).normalized()], -1.0, 0.0)
	v.wait(0.2)
	check(not _plan.pane_whole(job.pane) and v.p.job == null and v.p.body.st.owned == 0b11, "but a few bullets open the door")
	check(v.p.level() == 2, "and then one is wanted: %.0f" % v.p.heat)
	var st := v.p.body.st
	for k in 90:
		v.step(InputCmd.SPRINT, 127, 0, _plan.room_yaw(r))
	check(_plan.to_room(r, st.pos).z < 3.4, "the way out is free: %s" % _plan.to_room(r, st.pos))
	# Whoever is arrested next finds the door mended.
	v.p.protect_until = 0
	v.game.arrest(v.p)
	check(v.p.job is Jail and _plan.pane_whole((v.p.job as Jail).pane), "the door is mended for the next one")
	v.p.cash = 500
	v.p.job.press(v.p)
	check(v.p.job == null and v.p.cash == 200, "with bail one leaves at once: %d" % v.p.cash)
	_over(v)


func test_front_desk_and_power() -> void:
	var v := _visit(true)
	var spot := Desks.all(_plan)[0]
	var box := Desks.all(_plan)[1]
	check(spot.kind == Desks.FRONT and box.kind == Desks.POWER, "the first station")
	v.put(spot.at)
	for k in 40:
		if v.game.menus.spot(v.p) == spot:
			break
		v.wait(0.25)
	v.p.cash = 1000
	v.p.heat = 40.0
	v.game.menus.pick(v.p, Custody.CLEAR)
	check(v.p.heat == 0.0 and v.p.cash == 700, "two stars cost $300")
	v.p.heat = 70.0
	check(v.game.custody.menu(v.p, spot).rows.is_empty(), "three cannot be paid for")
	var room := spot.room
	var officer: Person = v.game.crowd.clerks[room]
	v.p.protect_until = 0
	var health := v.p.body.st.health
	for k in 80: # until the first one hits, for the rest of them might kill
		if v.p.body.st.health < health:
			break
		v.wait(0.1)
	check(officer.st.held & InputCmd.AIM != 0 and officer.st.slot == WeaponDB.PISTOL and v.p.body.st.health < health, "and the officer shoots: %d" % v.p.body.st.health)
	v.p.body.st.health = 100
	v.p.heat = 0.0
	v.game.police.cars.clear()
	# The power.
	v.put(box.at)
	v.tap(InputCmd.TAKE)
	check(v.game.works.busy(v.p), "one is busy with the switches")
	v.wait(3.0)
	check(v.game.custody.dark.is_empty(), "for a while")
	v.put(box.at + Vector3(0, 0, 0) + (box.at - _plan.in_room(room, Vector3.ZERO)).normalized() * 6.0)
	v.wait(4.0)
	check(v.game.custody.dark.is_empty() and not v.game.works.busy(v.p), "whoever goes away has to begin again")
	v.put(box.at)
	v.tap(InputCmd.TAKE)
	v.wait(6.4)
	check(v.game.custody.dark.has(0), "then it is dark")
	var with := clampf(v.game.custody.door(0).distance_to(v.p.body.pos) / 55.0, 2.0, 20.0)
	check(v.game.custody.response(v.p.body.pos) > with + 10.0, "and they come from further off: %.0f s" % v.game.custody.response(v.p.body.pos))
	v.p.heat = 0.0
	v.game.crowd.clerks.values().map(func(q: Person) -> void: v.game.remove(q))
	v.game.crowd.walkers.map(func(q: Person) -> void: v.game.remove(q))
	v.wait(0.1)
	v.game.crowd.walkers.clear()
	v.game.crowd.clerks.clear()
	v.game.custody.seen(v.p, 0, 36.0, 2)
	check(v.p.heat == 0.0, "its cameras see nothing")
	v.game.custody.dark.clear()
	v.game.custody.seen(v.p, 0, 36.0, 2)
	check(v.p.level() == 2, "with power they do")
	_over(v)


func _spot(kind: int, which := 0) -> Desks.Spot:
	return Desks.all(_plan).filter(func(s: Desks.Spot) -> bool: return s.kind == kind)[which]


func test_garages_keep_cars() -> void:
	var word := "somebody with a garage"
	var v := _visit(true, word)
	var ring := _spot(Desks.RING, 1)
	v.put(ring.at)
	check(v.game.menus.spot(v.p) == ring, "on foot one is there")
	v.p.cash = 2000
	v.game.menus.pick(v.p, Fleet.BUY)
	check(v.p.places == 0 and v.p.cash == 2000, "a garage is not for nothing")
	v.p.cash = 3000
	v.game.menus.pick(v.p, Fleet.BUY)
	check(v.p.places == 1 and v.p.cash == 500, "but one has it for good")
	var car := _give_car(v, CarDB.SKIFF)
	car.paint = 7
	car.health = 40.0
	v.tap(InputCmd.USE)
	v.wait(1.5)
	check(v.p.body.car == car and v.game.menus.spot(v.p) == ring, "with a car, too")
	var m := v.game.fleet.menu(v.p, ring)
	check(m.rows[0].code == Fleet.AWAY and m.rows[0].on, "it can be put away: %s" % m.rows[0].right)
	v.p.heat = 20.0
	check(not v.game.fleet.menu(v.p, ring).rows[0].on, "but not with the police behind one")
	v.p.heat = 0.0
	v.game.menus.pick(v.p, Fleet.AWAY)
	v.wait(0.1)
	check(v.p.body.car == null and car.gone and v.p.fleet.size() == 1, "then it is gone, and theirs")
	# Another garage.
	var other := _spot(Desks.RING, 4)
	v.put(other.at)
	v.game.menus.pick(v.p, Fleet.TAKE)
	v.wait(0.1)
	var out := v.p.body.car
	check(out != null and out.st.model == CarDB.SKIFF and out.paint == 7 and out.health == 100.0 and v.p.body.st.seat == 0, "at any other it comes out again, repaired")
	check(out != null and out.pos.distance_to(other.at) < 1.0 and absf(angle_difference(out.yaw, other.out)) < 0.05, "in the ring, and it faces the street")
	v.game.menus.pick(v.p, Fleet.TAKE)
	check(v.p.body.car == out, "it is not there twice")
	# Wrecked it costs something, lost it does not.
	v.put(other.at + Vector3(0, 0, 0))
	v.game._leave_car(v.p.body)
	v.put(other.at + Vector3(30, 0, 30))
	v.game._explode(out)
	v.put(other.at)
	v.p.cash = 5000
	var pays := Fleet.repair(CarDB.SKIFF)
	v.game.menus.pick(v.p, Fleet.PAY_FOR)
	check(v.p.cash == 5000 - pays and v.p.fleet[0].state == Fleet.IN, "a wreck is repaired for %d" % pays)
	v.game.make_room(other.at, 6.0)
	v.game.remove(out)
	v.game.menus.pick(v.p, Fleet.TAKE)
	out = v.p.body.car
	check(out != null, "and drives again")
	v.game._leave_car(v.p.body)
	v.put(Vector3(0, 60, -4000))
	v.wait(1.0)
	check(out.gone and v.game.fleet.look(v.p.fleet[0]) == Fleet.IN, "what was left somewhere comes home")
	# From one visit to the next.
	v.game._on_gone(11)
	v.game.ledger.save()
	v.game.queue_free()
	v = _visit(false, word)
	check(v.p.places == 1 and v.p.fleet.size() == 1 and v.p.fleet[0].model == CarDB.SKIFF and v.p.fleet[0].paint == 7, "and is there another day")
	# Full is full, and one can give something up.
	while v.p.fleet.size() < Fleet.ROOM[0]:
		var k := Fleet.Kept.new()
		k.model = CarDB.WREN
		v.p.fleet.append(k)
	v.put(ring.at)
	_give_car(v, CarDB.TERN)
	v.tap(InputCmd.USE)
	v.wait(1.5)
	check(not v.game.fleet.menu(v.p, ring).rows[0].on, "six are enough")
	v.game.menus.pick(v.p, Fleet.GIVE_UP)
	v.game.menus.pick(v.p, Fleet.LET_GO)
	check(v.p.fleet.size() == 5 and v.game.fleet.menu(v.p, ring).rows[0].on, "but one of them can go")
	# Nobody puts away what somebody else keeps.
	v.game.menus.pick(v.p, Fleet.AWAY)
	v.game.menus.pick(v.p, Fleet.TAKE + 5)
	var mine := v.p.body.car
	var thief := _another(v, 12, ring.at)
	thief.places = 7
	v.game._leave_car(v.p.body)
	v.game.seat(thief, mine)
	check(not v.game.fleet.menu(thief, ring).rows[0].on, "that is somebody else's: %s" % v.game.fleet.menu(thief, ring).rows[0].right)
	_over(v)


## Everything with wheels gets in from the street and onto the marks, stands on the floor there,
## touches nothing, and gets out backwards again.
func test_every_car_fits_into_the_mod_shops() -> void:
	var odd := PackedStringArray()
	var shops := _plan.rooms_of(Rooms.MODS)
	for n in shops.size():
		var r := shops[n]
		var o := _plan.room_ob[r]
		var lot: CarPark = _plan.lots.filter(func(l: CarPark) -> bool: return l.ob == o)[0]
		var by := _plan.room_plan(r)
		var gate := lot.gates[0]
		for k in lot.gates.size():
			if absf(lot.gates[k].x - by.bay.x) < absf(gate.x - by.bay.x):
				gate = lot.gates[k]
		for m in CarDB.COUNT:
			if (m + n) % 3 != 0 and m not in [CarDB.BARROW, CarDB.AMBULANCE]: # enough to see it
				continue
			var say := func(what: String) -> void: odd.append("shop %d, %s: %s" % [n, CarDB.NAMES[m], what])
			var c := CarState.new()
			c.model = m
			CarMotor.put(c, _plan, _plan.in_room(r, Vector3(gate.x, 0.0, gate.z - 1.5)), _plan.room_yaw(r, PI))
			var cmd := InputCmd.new()
			var was := 0.0
			var t := 0
			var bump := 0.0
			while t < 900 and _plan.to_room(r, c.pos).z < by.bay.y - 1.5:
				var q := _plan.to_room(r, c.pos)
				var goal := _plan.room_yaw(r, atan2(-(by.bay.x - q.x), -4.0)) # towards a point ahead of it in the line of the marks
				cmd.move_x = clampi(int(-angle_difference(c.yaw, goal) * 260.0), -127, 127)
				cmd.move_y = 80 if c.vel.length() < 3.5 else 0
				cmd.quantize()
				CarMotor.step(c, cmd, _plan, DT)
				bump = maxf(bump, was - c.vel.length())
				was = c.vel.length()
				t += 1
			if t >= 900:
				say.call("gets no further than %s" % _plan.to_room(r, c.pos))
				continue
			if bump > 1.2:
				say.call("hits something, %.1f m/s lost at once" % bump)
			cmd.move_x = 0
			cmd.move_y = 0
			cmd.buttons = InputCmd.JUMP
			for k in 90:
				CarMotor.step(c, cmd, _plan, DT)
			var q := _plan.to_room(r, c.pos)
			var foot := CarMotor.foot(c).y - _plan.room_y[r]
			if Vector2(q.x - by.bay.x, q.z - by.bay.y).length() > 1.0 or absf(c.right_up()) > 0.03 or absf(foot) > 0.04:
				say.call("stands at %s, %.2f m over the floor, leaning %.3f" % [q, foot, c.right_up()])
			cmd.buttons = 0
			cmd.move_y = -90
			for k in 420:
				var goal := _plan.room_yaw(r, PI)
				cmd.move_x = clampi(int(angle_difference(c.yaw, goal) * 260.0), -127, 127)
				cmd.quantize()
				CarMotor.step(c, cmd, _plan, DT)
				if _plan.to_room(r, c.pos).z < gate.y:
					break
			if _plan.to_room(r, c.pos).z > gate.y + 0.5:
				say.call("does not get out: %s" % _plan.to_room(r, c.pos))
	check(odd.is_empty(), "every car gets into the mod shops: %d do not: %s" % [odd.size(), "; ".join(odd.slice(0, 8))])


func test_cars_get_paint_and_tint() -> void:
	# A color that somebody has mixed goes through as it was, near enough.
	var far := 0.0
	for c in Mods.COLORS:
		var back := Mods.unmixed(Mods.mixed(c[1]))
		far = maxf(far, maxf(absf(back.r - c[1].r), maxf(absf(back.g - c[1].g), absf(back.b - c[1].b))))
		check(Mods.named(back) == c[0], "%s is still called that" % c[0])
	check(far < 0.02, "and hardly anything is lost: %.3f" % far)
	var word := "somebody who likes blue"
	var v := _visit(true, word)
	var blue := Mods.mixed(Color("1a54b8"))
	var bay := _spot(Desks.BAY, 2)
	v.put(bay.at)
	v.p.cash = 1000
	v.game.paint.pick(v.p, blue, 3)
	check(v.game.paint.car_of(v.p) == null and v.p.cash == 1000, "on foot there is nothing to paint")
	var car := _give_car(v, CarDB.HERON)
	car.paint = 3
	CarMotor.put(car.st, _plan, bay.at, bay.out)
	car.pos = car.st.pos
	v.game.seat(v.p, car)
	v.wait(0.5)
	check(v.p.body.car == car and v.game.menus.spot(v.p) == bay and v.game.paint.car_of(v.p) == car, "on the marks they take a look at it")
	check(v.game.paint.press(v.p), "and ask what it is to be")
	v.p.heat = 20.0
	v.game.paint.pick(v.p, blue, 3)
	check(car.paint == 3 and v.p.cash == 1000, "not with the police behind one")
	v.p.heat = 0.0
	car.wanted = true
	v.game.paint.pick(v.p, blue, 3)
	check(car.paint == 3 and v.p.cash == 1000, "nor what somebody waits for as it is")
	car.wanted = false
	v.game.paint.pick(v.p, blue, 9)
	v.game.paint.pick(v.p, 5, 0)
	check(car.paint == 3 and car.tint == 0 and v.p.cash == 1000, "nonsense buys nothing")
	v.p.cash = 499
	v.game.paint.pick(v.p, blue, 3)
	check(car.paint == 3 and car.tint == 0 and v.p.cash == 499, "nor does too little money")
	v.p.cash = 1000
	v.game.paint.pick(v.p, blue, 3)
	check(car.paint == blue and car.tint == 3 and v.p.cash == 500, "paint and dark windows for %d" % (1000 - v.p.cash))
	v.game.paint.pick(v.p, blue, 3)
	check(v.p.cash == 500, "what it has already costs nothing")
	v.game.paint.pick(v.p, blue, 0)
	check(car.tint == 0 and v.p.cash == 450, "the film comes off again")
	v.game.paint.pick(v.p, blue, 4)
	var friend := _another(v, 12, bay.at + Vector3(20, 0, 20))
	v.game.paint.pick(friend, 0, 0)
	check(car.paint == blue and friend.body.car == null, "only whoever sits in it has a say")
	# Whoever comes later sees it like that, too.
	var told := Remote.new()
	told.read_fixed(Protocol.reader(car.fixed), Protocol.CAR)
	check(told.paint == blue and told.tint == 4, "and everybody is told: %x, %d" % [told.paint, told.tint])
	check(CarDB.coat(CarDB.HERON, blue).b > 0.6, "it is blue")
	check(SpecialOrder.color_of(car) == "blue", "and is called so")
	# It stays so in a garage, and from one visit to the next.
	v.p.places = 1
	var ring := _spot(Desks.RING, 1)
	CarMotor.put(car.st, _plan, ring.at, ring.out)
	car.pos = car.st.pos
	v.wait(0.3)
	v.game.menus.pick(v.p, Fleet.AWAY)
	v.wait(0.1)
	check(v.p.fleet.size() == 1 and car.gone, "it is put away")
	v.game._on_gone(11)
	v.game.ledger.save()
	v.game.queue_free()
	v = _visit(false, word)
	v.put(ring.at)
	v.game.menus.pick(v.p, Fleet.TAKE)
	var out := v.p.body.car
	check(out != null and out.paint == blue and out.tint == 4, "and comes out again another day as it was")
	# What is kept is painted for good, without having to be put away.
	if out != null:
		CarMotor.put(out.st, _plan, bay.at, bay.out)
		out.pos = out.st.pos
		v.wait(0.3)
		v.p.cash = 1000
		v.game.paint.pick(v.p, Mods.mixed(Color.RED), 1)
		check(v.p.fleet[0].paint == out.paint and v.p.fleet[0].tint == 1 and out.paint == Mods.mixed(Color.RED), "what one keeps stays as it was painted last")
	_over(v)


func test_slips_and_hangars() -> void:
	var v := _visit()
	v.p.places = 7
	for model in range(CarDB.COUNT, CarDB.ALL):
		if model != CarDB.CONDOR:
			var k := Fleet.Kept.new()
			k.model = model
			k.paint = 3
			v.p.fleet.append(k)
	for s in Desks.all(_plan):
		if s.kind not in [Desks.DOCK, Desks.APRON]:
			continue
		var mine := Fleet.of(v.p, s.keeps)
		for n in mine.size():
			v.game._leave_car(v.p.body)
			v.put(s.at)
			v.wait(0.4) # all that lies and stands there is there
			var it: Fleet.Kept = mine[n]
			var called := "%s at %s %s" % [CarDB.NAMES[it.model], s.name, s.at.round()]
			var may := true
			if it.model == CarDB.PELICAN:
				may = not s.floats.is_empty()
			elif it.model == CarDB.MERIDIAN:
				may = Array(s.slots).any(func(q: int) -> bool: return _plan.berth_long[q] > 20.0)
			v.game.menus.pick(v.p, Fleet.TAKE + n)
			var car := v.p.body.car
			check((car != null) == may, "%s comes out: %s" % [called, car != null])
			if car == null:
				continue
			v.wait(1.0)
			check(not car.st.dead and car.health > 99.0 and car.st.vel.length() < 0.5 and absf(car.pos.y - car.st.pos.y) < 2.0, "%s lies there quietly: %.0f, %.1f m/s" % [called, car.health, car.st.vel.length()])
			var near: Array = v.game.loose.filter(func(c: Car) -> bool: return c != car and not c.gone and Vector2(c.pos.x - car.pos.x, c.pos.z - car.pos.z).length() < minf(CarDB.HALF_LONG[c.st.model], CarDB.HALF_LONG[car.st.model]) * 0.6)
			check(near.is_empty(), "%s is alone in its place" % called)
			if car.pos.distance_to(s.at) < 60.0:
				check(v.game.menus.spot(v.p) == s, "%s can go back in from there" % called)
				v.game.menus.pick(v.p, Fleet.AWAY)
			else: # it stands at the end of the runway
				v.game.fleet.put_away(v.p, car)
			v.wait(0.1)
			check(car.gone and it.state == Fleet.IN and v.p.body.car == null, "%s is back in" % called)
			check(v.p.body.st.pos.y > Island.WATER_Y - 2.0 and v.p.body.st.alive, "and whoever was in it is fine")
	# An airliner is too much.
	var strip := _spot(Desks.APRON)
	v.put(strip.at)
	var big := v.game.harbors.berth_for(CarDB.FINCH, 0, strip)
	big.st.model = CarDB.CONDOR
	check(v.game.fleet._bars(v.p, strip, big) != "", "no hangar holds an airliner")
	_over(v)


func test_stores_can_be_robbed() -> void:
	var v := _visit(true)
	v.at_till(Rooms.PETROL)
	v.wait(1.0)
	var room := _plan.room_at(v.p.body.pos)
	var clerk: Person = v.game.crowd.clerks[room]
	v.p.cash = 100
	v.p.body.st.owned = 0b11
	v.p.body.st.mag[WeaponDB.PISTOL] = 12
	v.p.body.st.slot = WeaponDB.PISTOL
	var aim := func(seconds: float) -> void:
		for k in int(seconds * 60.0):
			var d := clerk.pos - v.p.body.pos
			v.step(InputCmd.AIM, 0, 0, atan2(-d.x, -d.z))
	aim.call(3.0)
	check(clerk.scared > 0.0 and v.p.cash == 100, "they put their hands up and fill the bag")
	v.wait(2.0)
	aim.call(6.0)
	check(v.p.cash == 100, "whoever lets go has to begin again")
	aim.call(2.6)
	check(v.p.cash >= 350 and v.p.cash <= 500, "eight seconds and it is theirs: %d" % v.p.cash)
	check(v.p.level() == 2, "and the police know: %.0f" % v.p.heat)
	var had := v.p.cash
	v.p.heat = 0.0
	aim.call(10.0)
	check(v.p.cash == had, "there is nothing more")
	v.game.tick += Holdups.AGAIN
	# Nobody there: one helps oneself, and a friend of the crew has the same.
	v.game.hurt(clerk, 500.0, null, v.p.body.pos)
	var friend := _another(v, 12, v.p.body.pos + Vector3(0.5, 0, 0.5))
	v.p.crew.append(friend)
	friend.crew = v.p.crew
	friend.cash = 0
	v.wait(0.1)
	v.tap(InputCmd.TAKE)
	check(v.game.works.busy(v.p), "with nobody behind the counter one empties it oneself")
	v.wait(5.4)
	check(v.p.cash > had and friend.cash == v.p.cash - had, "each of the crew gets %d" % friend.cash)
	# Everybody else behind a counter has a register.
	for kind: int in Stores.KINDS:
		check(Holdups.PAYS.has(kind) == (kind != Rooms.POLICE), "%s: %s" % [Stores.NAMES[kind], "there is money in it" if kind != Rooms.POLICE else "there is none in it"])
	# The officer at a counter is no clerk.
	v.at_till(Rooms.POLICE)
	clerk = v.game.crowd.clerks[_plan.room_at(v.p.body.pos)]
	v.p.heat = 0.0
	aim.call(1.0)
	check(clerk.scared <= 0.0 and not v.game.holdups.under.has(v.p), "an officer does not put their hands up")
	_over(v)


func test_police_come_from_their_station() -> void:
	var v := _visit(true)
	var c := v.game.custody
	var near := c.door(3) + Vector3(40, 0, 40)
	check(c.response(near) < 4.0 and c.nearest(near) == 3, "next to a station they are there at once: %.0f s" % c.response(near))
	var far := Vector3.ZERO
	var most := 0.0
	for p in _plan.spots:
		var d := c.door(c.nearest(p)).distance_to(p)
		if d > most:
			most = d
			far = p
	check(c.response(far) > 12.0 and c.response(far) <= 20.0, "far from all of them it takes them a while: %.0f s for %.0f m" % [c.response(far), most])
	v.put(far)
	v.p.heat = 20.0
	v.p.seen_tick = v.game.tick
	var took := 0.0
	while took < 60.0 and v.game.police.cars.is_empty():
		v.wait(0.5)
		took += 0.5
		v.p.heat = 20.0
	check(took >= c.response(far) - 1.0 and took < 45.0, "the first car is there after %.0f s" % took)
	_over(v)


func test_menus_go_over_the_wire() -> void:
	var m := DeskMenu.new()
	m.title = "Garage, Orchard Park"
	m.note = "Room for 6, 2 taken."
	m.row(Fleet.TAKE + 3, "Take out the Skiff")
	m.row(Fleet.PAY_FOR + 1, "Repair the Wren", "$210", false)
	var w := StreamPeerBuffer.new()
	m.write(w)
	w.seek(0)
	var n := DeskMenu.read(w)
	check(n.title == m.title and n.note == m.note and n.rows.size() == 2 and n.rows[1].code == Fleet.PAY_FOR + 1 and n.rows[1].right == "$210" and not n.rows[1].on and n.rows[0].on, "all of it arrives")
	check(DeskMenu.read(Protocol.reader(PackedByteArray([DeskMenu.CLOSED]))) == null, "and so does that there is none")


# ------------------------------------------------------------ cheats and rubbish

func test_more_commands_do_not_make_faster() -> void:
	var v := _visit()
	v.put(_road())
	var honest := 0.0
	for flood in [1, 6]:
		v.put(_road())
		v.p.owed = 0.0
		var way := 0.0
		for k in 180:
			for n in flood:
				v.seq += 1
				var c := InputCmd.new()
				c.seq = v.seq
				c.move_y = 127
				c.move_x = 127 if (k / 20) % 2 == 0 else -127
				if v.p.inputs.size() < 20:
					v.p.inputs.append(c)
			var was := v.p.body.st.pos
			v.game.step()
			way += was.distance_to(v.p.body.st.pos)
		if flood == 1:
			honest = way
		else:
			check(way < honest * 1.1, "six times the commands: %.1f m instead of %.1f" % [way, honest])
	_over(v)


func test_text_survives_the_wire() -> void:
	for text: String in ["", "Ann", "Þórður á Húsavík", "漢字 🚗", "x".repeat(300)]:
		var w := StreamPeerBuffer.new()
		w.put_utf8_string(text)
		check(Protocol.get_text(Protocol.reader(w.data_array)) == text, "it comes out as it went in: " + text.left(20))
	for bad: Array in [[200, 65], [255], [0], [0xC0, 0x80], [0xED, 0xA0, 0x80], [0xF4, 0x90, 0x80, 0x80], [65, 0xE2, 0x82]]:
		var w := StreamPeerBuffer.new()
		w.put_u32(bad.size())
		w.put_data(PackedByteArray(bad))
		check(Protocol.get_text(Protocol.reader(w.data_array)) == "", "no text at all: %s" % [bad])
	check(Protocol.get_text(Protocol.reader(PackedByteArray([255, 255, 255, 255, 65]))) == "", "shorter than it says")


func test_rubbish_does_no_harm() -> void:
	var v := _visit()
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	for k in 4000:
		var data := PackedByteArray()
		data.resize(rng.randi_range(1, 60))
		for n in data.size():
			data[n] = rng.randi() & 255
		data[0] = rng.randi_range(0, 5) if k % 2 == 0 else data[0]
		if data[0] == Protocol.C_LEAVE:
			continue
		v.game._on_packet(11, data)
		if k % 20 == 0:
			v.game.step()
	var st := v.p.body.st
	check(v.game.players.has(11) and is_finite(st.pos.x) and is_finite(st.yaw), "the player is still somewhere: %s" % st.pos)
	_over(v)


# ------------------------------------------------------------ things to do

func _offer(v: Visit, key: String) -> Offer:
	return v.game.jobs.by_key(key)


## In the middle of its ring, with what it takes to begin.
func _begin(v: Visit, key: String, model := -1) -> Job:
	var o := _offer(v, key)
	if v.p.body.car != null:
		v.p.body.car.riders[v.p.body.st.seat] = null
		v.p.body.car = null
		v.p.body.st.car = 0
	v.put(o.place)
	if model >= 0:
		_aboard(v, v.p, model, o.place)
	v.tap(InputCmd.TAKE)
	return v.p.job


## Sits at the wheel of a new one, right there.
func _aboard(v: Visit, p: ServerPlayer, model: int, at: Vector3) -> Car:
	if p.body.car != null:
		p.body.car.riders[p.body.st.seat] = null
	var car := Car.new()
	car.touched = true
	car.st.model = model
	car.st.pos = at
	car.pos = at
	car.left_at = v.game.tick
	v.game.loose.append(car)
	v.game.add(car)
	car.riders[0] = p.body
	p.body.car = car
	p.body.st.car = car.eid
	p.body.st.seat = 0
	p.body.st.busy = 0.0
	p.body.st.pos = at
	p.body.pos = at
	v.wait(0.1)
	return car


## Moves a player and what they sit in, and lets the jobs look.
func _carry(v: Visit, p: ServerPlayer, at: Vector3) -> void:
	if p.body.car != null:
		p.body.car.st.pos = at
		p.body.car.st.vel = Vector3.ZERO
		p.body.car.pos = at
	p.body.st.pos = at
	p.body.pos = at
	v.game.jobs.step(NetConfig.SLOW_DT)


## The same all the way there, for nobody passes a gate who has just appeared behind it.
func _go(v: Visit, p: ServerPlayer, to: Vector3) -> void:
	var from := p.body.pos
	var n := ceili(from.distance_to(to) / 90.0)
	for k in n:
		_carry(v, p, from.lerp(to, (k + 1.0) / n))


func test_jobs_go_over_the_wire() -> void:
	var v := _visit()
	check(v.game.jobs.offers.size() >= 15, "%d things to do" % v.game.jobs.offers.size())
	var keys := {}
	for o in v.game.jobs.offers:
		keys[o.key] = true
		o.medal = 2
		o.done = 3
		var w := StreamPeerBuffer.new()
		o.write(w)
		w.seek(0)
		var got := JobOffer.read(w)
		check(got.id == o.id and got.title == o.title and got.about == o.about and got.place.distance_to(o.place) < 0.01 and got.goals == o.goals and got.always == o.always and got.anywhere == o.anywhere and got.medal == 2 and got.done == 3 and got.wants == o.wants, "%s arrives as it is" % o.title)
		check(w.get_available_bytes() == 0, "and nothing is left over")
		check(o.always or o.make.is_valid(), "it can be begun, or need not be")
		check(o.about.length() < 260 and not o.about.ends_with(" "), "what it is about can be read: %d letters" % o.about.length())
	check(keys.size() == v.game.jobs.offers.size(), "each has its own key")
	var t := JobTask.new()
	t.offer = 7
	t.title = "Something"
	t.text = "Go there."
	t.key = "do it"
	t.clock = JobTask.DOWN
	t.tick = 123456
	t.done = 2
	t.of = 9
	t.pay = 1500
	t.place = 2
	t.among = 5
	var m := t.mark(JobTask.HOOP, Vector3(10, 20, -30), 26.0, "Here")
	m.dir = Vector3(0, 0, -1)
	m.faint = true
	t.mark(JobTask.FOE, Vector3(1, 2, 3))
	var w := StreamPeerBuffer.new()
	t.write(w)
	w.seek(0)
	var got := JobTask.read(w)
	check(got.title == t.title and got.text == t.text and got.key == t.key and got.clock == t.clock and got.tick == t.tick and got.done == 2 and got.of == 9 and got.pay == 1500 and got.place == 2 and got.among == 5, "so does a task")
	check(got.marks.size() == 2 and got.marks[0].kind == JobTask.HOOP and got.marks[0].faint and got.marks[0].reach == 26.0 and got.marks[0].says == "Here" and got.marks[0].dir.distance_to(m.dir) < 0.05 and not got.marks[1].faint, "with its marks")
	check(w.get_available_bytes() == 0, "and nothing is left over")
	_over(v)


func test_medals() -> void:
	var o := Offer.new("x", JobOffer.RACE, "X", "").scored(JobOffer.TIME, 90000, 75000, 60000, 600)
	check(o.less() and o.medal_for(95000) == 0 and o.medal_for(90000) == 1 and o.medal_for(74000) == 2 and o.medal_for(59000) == 3, "less time is better")
	check(o.worth(1) == 210 and o.worth(2) == 360 and o.worth(3) == 600, "what they are worth: %d, %d, %d" % [o.worth(1), o.worth(2), o.worth(3)])
	check(o.says(61230) == "1:01.23", "times read like times: %s" % o.says(61230))
	o = Offer.new("x", JobOffer.CHALLENGE, "X", "").scored(JobOffer.POINTS, 500, 750, 950, 500)
	check(not o.less() and o.medal_for(499) == 0 and o.medal_for(760) == 2 and o.medal_for(1000) == 3, "more points are")
	o = Offer.new("x", JobOffer.CHALLENGE, "X", "").scored(JobOffer.TIME, 120000, 240000, 420000, 500)
	check(not o.less() and o.medal_for(100000) == 0 and o.medal_for(250000) == 2, "and to last longer is better than less long")


func test_every_race_can_be_driven() -> void:
	var v := _visit()
	var races := 0
	for o in v.game.jobs.offers:
		if o.group != JobOffer.RACE:
			continue
		races += 1
		var r: Race = o.make.call(v.game.jobs, o, [] as Array[ServerPlayer])
		var last := o.place
		var long := 0.0
		var bad := ""
		check(r.gates.size() >= 8 and r.gates.size() < 40, "%s has %d gates" % [o.title, r.gates.size()])
		for k in r.gates.size():
			var g := r.gates[k]
			long += g.at.distance_to(last)
			match o.wants:
				JobOffer.CAR:
					if _plan.road_at(g.at.x, g.at.z) < 0:
						bad = "gate %d is not on a road" % k
					if absf(_plan.ground(g.at.x, g.at.z, g.at.y + 2.0).x - g.at.y) > 1.5:
						bad = "gate %d hangs in the air" % k
				JobOffer.BOAT:
					if _plan.look(g.at.x, g.at.z, 1e9, true).x > Island.WATER_Y - 2.0:
						bad = "at gate %d the water is shallow" % k
				_:
					var under := maxf(_plan.crest(g.at.x, g.at.z), _plan.land_y(g.at.x, g.at.z))
					if g.at.y - under < 12.0 and o.wants == JobOffer.PLANE:
						bad = "hoop %d is %.0f m over what is under it" % [k, g.at.y - under]
					if _plan.push_out(g.at.x, g.at.z, 9.0, g.at.y - 4.0, g.at.y + 4.0).distance_to(Vector2(g.at.x, g.at.z)) > 0.01:
						bad = "something stands in hoop %d" % k
			if k < r.gates.size() - 1 and g.at.distance_to(r.gates[k + 1].at) < g.reach:
				bad = "gates %d and %d are one" % [k, k + 1]
			last = g.at
		check(bad == "", "%s: %s" % [o.title, bad if bad != "" else "all are fine"])
		var fast := long / (o.goals[2] / 1000.0)
		check(fast < (50.0 if o.wants == JobOffer.CAR else 95.0) and fast > 14.0, "gold takes %.0f mph on average over %.1f miles" % [fast * 2.237, long / 1609.0])
		check(o.goals[0] > o.goals[1] and o.goals[1] > o.goals[2], "and each medal is harder than the one before")
	check(races == 10, "%d races" % races)
	_over(v)


func test_a_race_alone() -> void:
	var v := _visit()
	var o := _offer(v, "race_beach")
	v.put(o.place)
	v.tap(InputCmd.TAKE)
	check(v.p.job == null, "one needs a car for it")
	_aboard(v, v.p, CarDB.SKIFF, o.place)
	var had := v.p.cash
	v.tap(InputCmd.TAKE)
	var r := v.p.job as Race
	check(r != null and v.p.job.task(v.p).clock == JobTask.COUNT, "with one, the key begins it, and it counts down")
	v.game.runs.take(v.p)
	v.wait(Race.ALONE + 0.2)
	check(r.task(v.p).clock == JobTask.UP and r.task(v.p).marks.size() == 2, "then the clock runs, and one sees the next two gates")
	_carry(v, v.p, r.gates[3].at)
	check(r.task(v.p).done == 0, "one cannot leave gates out")
	for k in r.gates.size() - 1:
		_go(v, v.p, r.gates[k].at + Vector3(1, 0.3, 1))
	check(r.task(v.p).done == r.gates.size() - 1 and r.task(v.p).marks[0].says == "Finish", "one gate after the other")
	_go(v, v.p, r.gates[-1].at)
	check(v.p.job == null and v.game.jobs.running.is_empty() and v.p.medals.get(o.key) == 3, "and then it is over")
	check(v.p.cash == had + 600, "gold pays: %d" % (v.p.cash - had))
	check(o.best.size() == 1 and o.best[0][0] == "Tester", "and it is the best on this server")
	# Once more, a little slower.
	_begin(v, "race_beach", CarDB.SKIFF)
	r = v.p.job as Race
	v.wait(Race.ALONE + 3.0)
	for g in r.gates:
		_go(v, v.p, g.at)
	check(v.p.cash == had + 600 and o.best.size() == 1, "nobody is paid for the same medal twice, nor stands there twice")
	# Out of the car one is out of the race.
	_begin(v, "race_beach", CarDB.SKIFF)
	v.wait(Race.ALONE + 0.2)
	v.p.body.car.riders[0] = null
	v.p.body.car = null
	v.p.body.st.car = 0
	v.wait(Race.OUT - 3.0)
	check(v.p.job != null, "without a car there is time to get another one")
	v.wait(4.0)
	check(v.p.job == null, "but not for ever")
	# Whoever drives off before it starts is not in it.
	_begin(v, "race_beach", CarDB.SKIFF)
	_carry(v, v.p, o.place + Vector3(60, 0, 0))
	v.wait(Race.ALONE + 0.5)
	check(v.p.job == null, "nor does anybody get a flying start")
	_over(v)


func test_a_race_against_others() -> void:
	var v := _visit()
	var o := _offer(v, "race_canal")
	var q := _another(v, 12, o.place + Vector3(60, 0, 0))
	_begin(v, "race_canal", CarDB.BARRACUDA)
	var r := v.p.job as Race
	check(r != null and r.go - v.game.tick > 9 * NetConfig.TICK_RATE, "with somebody near by it waits for them")
	_aboard(v, q, CarDB.MARLIN, o.place + Vector3(0, 0, 8))
	check(v.game.jobs.press(q) and q.job == r, "who gets into the ring comes along")
	v.wait(Race.WITH_OTHERS + 0.2)
	check(v.p.job == r and q.job == r, "both are off")
	_go(v, v.p, r.gates[0].at)
	check(r.task(v.p).place == 1 and r.task(q).place == 2 and r.task(q).among == 2, "who is ahead is first")
	var had := v.p.cash
	for g in r.gates.slice(1):
		_go(v, v.p, g.at)
	check(v.p.job == null and v.p.cash == had + 600 + Race.WINS, "the first is paid for the second one, too: %d" % (v.p.cash - had))
	check(q.job == r, "who still goes on")
	for g in r.gates:
		_go(v, q, g.at)
	check(q.job == null and o.best.size() == 2, "and both have a place in the table")
	_over(v)


func test_skydives() -> void:
	for row in Skydive.PLACES:
		var at: Vector2 = row[3]
		var y := _plan.ground(at.x, at.y).x
		check(_plan.push_out(at.x, at.y, 14.0, y + 0.8, 1e4).distance_to(at) < 0.01 and _plan.push_out(at.x + 7.0, at.y + 7.0, 1.0, y + 0.3, y + 2.0).distance_to(at + Vector2(7, 7)) < 0.01, "there is room to land at %s, and to begin" % row[1])
	var v := _visit()
	var o := _offer(v, "dive_farm")
	var d := _begin(v, "dive_farm") as Skydive
	check(d != null and v.p.body.st.pos.y > d.target.y + Skydive.UP - 30.0 and v.p.body.st.packed, "one is high up, with a parachute on")
	var st := v.p.body.st
	var yaw := st.yaw
	var tick := 0
	while d.divers[0].next < Skydive.RINGS and tick < 60 * 60:
		v.step(0, 90 if tick < 300 else 50, roundi(sin(tick / 60.0 * 0.62) * 120.0), yaw)
		tick += 1
	check(d.divers[0].hit >= Skydive.RINGS - 1, "all rings can be reached: %d" % d.divers[0].hit)
	check(st.alive and FootMotor.height(st, _plan) > 200.0, "with %.0f m left for the parachute" % FootMotor.height(st, _plan))
	while FootMotor.height(st, _plan) > 230.0:
		v.step(0, 0, 0, yaw)
	v.tap(InputCmd.JUMP)
	var had := v.p.cash
	for k in 60 * 120: # round and round over the target, and into the middle
		if v.p.job == null:
			break
		var to := d.target - st.pos
		var off := wrapf(atan2(-to.x, -to.z) - st.yaw, -PI, PI)
		v.step(0, 0, clampi(roundi(-off * 200.0), -127, 127) if Vector2(to.x, to.z).length() > 5.0 or st.pos.y - d.target.y < 25.0 else 90, st.yaw)
	check(v.p.job == null and st.alive and o.best.size() == 1, "one lands, and it counts")
	check(o.best.size() == 1 and o.best[0][1] >= 500 and v.p.cash > had, "%s, %s" % [o.says(o.best[0][1]) if not o.best.is_empty() else "nothing", Money.text(v.p.cash - had)])
	# Without a parachute it ends badly, and so does the job.
	_begin(v, "dive_farm")
	for k in 60 * 60:
		v.step(0, 0, 0, yaw)
		if not v.p.body.st.alive:
			break
	check(not v.p.body.st.alive and v.p.job == null and o.best.size() == 1, "who does not open it has no points")
	_over(v)


func test_ramps_throw_cars() -> void:
	check(_plan.ramps.size() == 16, "%d ramps" % _plan.ramps.size())
	for k in _plan.ramps.size():
		var end := Stunts.lip(_plan, k)
		var fwd: Vector3 = end[1]
		var says := "ramp %d at %s: " % [k, end[0].round()]
		var from := Stunts.run_up(_plan, k)
		check(_plan.look(from.x, from.z).y != Island.WATER, says + "there is a run-up")
		var last := -1.0
		var smooth := true
		for step in 60: # from its foot to the lip it goes up without a step in it
			var q: Vector3 = end[0] - fwd * (13.7 - step * 0.23)
			var y := _plan.ground(q.x, q.z, q.y + 0.6).x
			smooth = smooth and (last < 0.0 or absf(y - last) < 0.12)
			last = y
		check(smooth and absf(last - end[0].y) < 0.12, says + "it rises evenly up to its end: %.2f" % (last - end[0].y))
		var c := CarState.new()
		c.model = CarDB.SKIFF
		var foot: Vector3 = end[0] - fwd * 38.0
		foot.y = _plan.ground(foot.x, foot.z).x
		CarMotor.put(c, _plan, foot, atan2(-fwd.x, -fwd.z))
		c.vel = fwd * 33.0
		var cmd := InputCmd.new()
		cmd.move_y = 100
		var hit := 0.0
		var flew := Vector3.INF
		var down := Vector3.INF
		for t in 60 * 6:
			CarMotor.step(c, cmd, _plan, DT)
			if flew == Vector3.INF:
				hit = maxf(hit, c.bump)
				if not c.grounded and (c.pos - end[0]).dot(fwd) > 0.0:
					flew = c.pos
			elif c.grounded:
				down = c.pos
				break
		check(hit < 1.0, says + "nothing bumps on the way up: %.1f" % hit)
		check(down != Vector3.INF and down.distance_to(flew) > 25.0 and _plan.look(down.x, down.z).y != Island.WATER, says + "and at 74 mph it throws a car %.0f m far" % (down.distance_to(flew) if down != Vector3.INF else 0.0))
		# From the other side it is a wall.
		c = CarState.new()
		CarMotor.put(c, _plan, end[0] + fwd * 9.0 - Vector3(0, 1.2, 0), atan2(fwd.x, fwd.z))
		c.vel = -fwd * 10.0
		for t in 90:
			CarMotor.step(c, InputCmd.new(), _plan, DT)
		check((c.pos - end[0]).dot(fwd) > 1.0, says + "nobody drives through its end")


func test_stunts_count_by_themselves() -> void:
	var v := _visit()
	var end := Stunts.lip(_plan, 9)
	var fwd: Vector3 = end[1]
	var from: Vector3 = end[0] - fwd * 38.0
	from.y = _plan.ground(from.x, from.z).x
	for time in 2:
		v.put(from)
		var car := _aboard(v, v.p, CarDB.SKIFF, from)
		CarMotor.put(car.st, _plan, from, atan2(-fwd.x, -fwd.z))
		car.st.vel = fwd * 30.0
		var had := v.p.cash
		for k in 60 * 7:
			v.step(0, 100 if k < 150 else -60)
		check(v.p.cash == had + (Stunts.JUMP_PAYS if time == 0 else 0), "a jump %s: %d" % ["pays" if time == 0 else "pays once", v.p.cash - had])
	var o := _offer(v, "jumps")
	check(v.p.jumps == 1 << 9 and o.best.size() == 1 and o.best[0][1] > 80, "its length stands in the table: %s" % [o.best])
	v.game.jobs.stunts.count(v.p, o)
	check(o.done == 1 and o.of == 16 and o.place.distance_to(Stunts.run_up(_plan, 9)) > 1.0, "and the way leads to another one")
	# Under a bridge.
	var s := v.game.jobs.stunts
	check(s.bridges.size() >= 8, "%d bridges" % s.bridges.size())
	for k in s.bridges.size():
		var line: PackedVector3Array = s.bridges[k][0]
		var i := line.size() / 2
		var mid := line[i]
		var along := line[i] - line[i - 1]
		var across := Vector3(-along.z, 0, along.x).normalized() * 9.0
		var low := maxf(_plan.look(mid.x, mid.z, mid.y - 3.0, true).x, Island.WATER_Y)
		var under := Vector3(0, (low + mid.y) * 0.5 - mid.y, 0)
		check(s.under(mid + under - across, mid + under + across) == k, "one is under bridge %d there" % k)
		check(s.under(mid + Vector3(0, 6, 0) - across, mid + Vector3(0, 6, 0) + across) < 0, "and over it one is not")
	_over(v)


func test_four_stars() -> void:
	var v := _visit(true)
	v.put(_road())
	var o := _offer(v, "survive")
	check(v.game.jobs.start(v.p, o), "it begins anywhere")
	var had := v.p.cash
	v.p.protect_until = 1 << 40
	for k in 63:
		v.p.body.st.health = 100
		v.p.seen_tick = v.game.tick
		v.wait(1.0)
	check(v.p.level() == 4 and v.p.cash == had + Survive.FIRST, "a minute with four stars pays: %d" % (v.p.cash - had))
	v.p.seen_tick = v.game.tick - 60 * 60
	check((v.p.job as Survive).task(v.p).clock == JobTask.NO_CLOCK, "out of their sight the clock stands")
	v.p.job.died(v.p)
	check(v.p.job == null and o.best.size() == 1 and o.best[0][1] > 60000, "and the end counts: %s" % [o.best])
	_over(v)


func test_crews() -> void:
	var v := _visit()
	var q := _another(v, 12, v.p.body.pos)
	var r := _another(v, 13, v.p.body.pos)
	var jobs := v.game.jobs
	jobs.asks(q, Jobs.JOIN, v.p.body.eid)
	check(q.crew.size() == 1, "nobody joins who was not asked")
	jobs.asks(v.p, Jobs.ASK, q.body.eid)
	jobs.asks(v.p, Jobs.ASK, r.body.eid)
	jobs.asks(q, Jobs.JOIN, v.p.body.eid)
	check(v.p.crew == q.crew and v.p.crew.size() == 2, "two make a crew")
	jobs.asks(r, Jobs.REFUSE, v.p.body.eid)
	check(r.crew.size() == 1 and r.asked.is_empty(), "one can say no")
	jobs.asks(q, Jobs.ASK, r.body.eid)
	jobs.asks(r, Jobs.JOIN, q.body.eid)
	check(v.p.crew.size() == 3 and r.crew == v.p.crew, "anybody in it may ask others")
	# Together at a start they are in it together.
	var o := _offer(v, "dive_farm")
	for p: ServerPlayer in [v.p, q, r]:
		p.body.st.pos = o.place
		p.body.pos = o.place
	v.wait(0.1)
	v.tap(InputCmd.TAKE)
	check(v.p.job != null and q.job == v.p.job and r.job == v.p.job, "who is there comes along")
	jobs.asks(q, Jobs.QUIT, 0)
	check(q.job == null and v.p.job != null, "one can give up without the others")
	v.game._on_gone(13)
	check(v.p.crew.size() == 2 and not v.p.crew.has(r) and (v.p.job as Skydive).who.size() == 1, "who leaves the island leaves the crew and the job")
	v.friends.erase(r)
	jobs.asks(v.p, Jobs.PART, 0)
	check(v.p.crew.size() == 1 and q.crew.size() == 1, "and it can be left at any time")
	_over(v)


func test_one_thing_at_a_time() -> void:
	var v := _visit()
	var crate: Crate = v.game.runs.crates[0]
	v.put(crate.pos)
	v.tap(InputCmd.TAKE)
	check(v.p.cargo == crate, "with cargo")
	var o := _offer(v, "dive_farm")
	v.put(o.place)
	check(not v.game.jobs.start(v.p, o), "one does not begin anything else")
	v.game.runs.drop(v.p)
	v.p.cargo = null
	_begin(v, "dive_farm")
	check(v.p.job != null, "without, one does")
	v.put(v.game.runs._leave(_plan.spots[7], false).pos)
	var had := v.p.cargo
	v.game.jobs.press(v.p)
	check(v.p.cargo == had, "and then cargo has to wait")
	v.game.jobs.asks(v.p, Jobs.QUIT, 0)
	v.wait(0.1)
	check(v.p.job == null and v.game.jobs.running.is_empty(), "until one gives up")
	_over(v)


## Sits down at the wheel of something that is there already.
func _take_wheel(v: Visit, p: ServerPlayer, car: Car) -> void:
	if p.body.car != null:
		p.body.car.riders[p.body.st.seat] = null
	car.riders[0] = p.body
	car.touched = true
	p.body.car = car
	p.body.st.car = car.eid
	p.body.st.seat = 0
	p.body.st.busy = 0.0
	p.body.st.pos = car.pos
	p.body.pos = car.pos
	v.wait(0.1)


## Puts a car somewhere, and lets it stand.
func _set_down(v: Visit, car: Car, at: Vector3, yaw := 0.0) -> void:
	CarMotor.put(car.st, _plan, at, yaw)
	car.pos = car.st.pos
	for r in car.riders:
		if r != null:
			r.st.pos = car.pos
			r.pos = car.pos
	v.wait(0.1)


func test_rings_have_room() -> void:
	var v := _visit()
	var at := {}
	for o in v.game.jobs.offers:
		if o.anywhere or o.always:
			continue
		at[o.title] = [o.place, o.reach]
		check(o.place.is_finite() and _plan.ground(o.place.x, o.place.z).y != Island.WATER or o.wants == JobOffer.BOAT, "%s begins on dry land: %s" % [o.title, o.place])
		if o.group == JobOffer.MISSION or o.group == JobOffer.HEIST:
			check(absf(_plan.ground(o.place.x, o.place.z, o.place.y + 0.5).x - o.place.y) < 0.3, "%s begins on the ground" % o.title)
			check(_plan.push_out(o.place.x, o.place.z, 0.5, o.place.y + 0.4, o.place.y + 1.8).distance_to(Vector2(o.place.x, o.place.z)) < 0.1, "with nothing in the way")
	for s in Desks.all(_plan):
		at["%s %d" % [s.name, s.at.x]] = [s.at, s.reach]
	var names := at.keys()
	for a in names.size():
		for b in a:
			var gap := Job.flat(at[names[a]][0], at[names[b]][0])
			check(gap > at[names[a]][1] + at[names[b]][1] or absf(at[names[a]][0].y - at[names[b]][0].y) > 10.0, "%s and %s are %.0f m apart" % [names[a], names[b], gap])
	_over(v)


func test_a_getaway() -> void:
	var v := _visit(true)
	var o := _offer(v, "getaway")
	var j := _begin(v, "getaway", CarDB.PLOVER) as Getaway
	check(j != null and v.p.job == j, "it begins with a car")
	var had := v.p.cash
	var car := v.p.body.car
	_set_down(v, car, j.stop + Vector3(0, 0.3, 0), 0.0)
	v.wait(0.5)
	check(j.cast.size() == 2 and j.stage != Getaway.DRIVE, "two of them come running: %d, %d" % [j.cast.size(), j.stage])
	check(v.p.level() == 3, "and so do the police: %d" % v.p.level())
	var t := 0.0
	while j.stage == Getaway.BOARD and t < 38.0:
		v.p.body.st.health = 100
		car.health = 100.0
		v.wait(0.5)
		t += 0.5
	check(j.stage == Getaway.RUN and car.riders[1] != null or car.riders[2] != null, "both are in the car after %.1f s" % t)
	check(j.home == Vector3.INF, "nobody says where home is while the police are around")
	v.p.heat = 0.0
	v.wait(0.2)
	check(j.home.is_finite() and j.task(v.p).goal() != null, "then they do")
	_set_down(v, car, j.home + Vector3(0, 0.3, 0))
	v.wait(0.3)
	check(v.p.job == null and v.p.cash == had + 2 * Getaway.PAYS, "both home safe: %d" % (v.p.cash - had))
	check(o.bars.call(v.p) == "", "and once more")
	# One of them dies.
	v.p.protect_until = 1 << 40
	_carry(v, v.p, o.place)
	v.wait(0.2)
	v.p.heat = 0.0
	v.tap(InputCmd.TAKE)
	j = v.p.job as Getaway
	_set_down(v, car, j.stop + Vector3(0, 0.3, 0))
	v.wait(1.0)
	v.game.hurt(j.cast[0].p, 999.0, null, car.pos)
	v.wait(0.2)
	check(j._left().size() == 1 and not j.over, "with one dead there is still the other")
	v.game.hurt(j.cast[1].p, 999.0, null, car.pos)
	v.wait(0.2)
	check(v.p.job == null and v.p.cash == had + 2 * Getaway.PAYS, "without either of them it is over")
	_over(v)


func test_a_special_order() -> void:
	var v := _visit(true)
	for k in 3:
		v.p.heat = 0.0
		var had := v.p.cash
		var j := _begin(v, "order") as SpecialOrder
		check(j != null and j.car != null and not j.car.gone and Job.flat(j.car.pos, j.circle) < SpecialOrder.AROUND, "a car stands somewhere in the circle: %s, %.0f m" % [j.what(), Job.flat(j.car.pos, j.offer.place)])
		check(j.task(v.p).marks[0].kind == JobTask.AREA, "one has to look for it")
		v.put(j.car.pos + Vector3(4, 0.2, 0))
		v.wait(1.0)
		_take_wheel(v, v.p, j.car)
		check(j.stage == 1 and v.p.level() == 1, "it has an alarm: %d" % v.p.level())
		if k == 1:
			j.car.health = 60.0
			j.car.glass = 3
		_set_down(v, j.car, j.to.at + Vector3(0, 0.3, 0))
		check(v.p.job == j, "nobody opens with the police around")
		v.p.heat = 0.0
		var health := j.car.health
		v.wait(0.2)
		var sum := v.p.cash - had
		check(v.p.job == null and j.car.gone and v.p.body.car == null, "it is delivered")
		check(absi(sum - j.worth) <= 10 if k != 1 else absi(sum - roundi(j.worth * (health / 100.0 - 0.06))) <= 20, "%d of %d for it" % [sum, j.worth])
		v.wait(0.5)
	_over(v)


## Above it and on the way there, so that whatever goes out now falls on it.
func _over_it(car: Car, target: Vector3, high: float, speed: float) -> void:
	car.st.grounded = false
	car.st.lie(Quaternion.IDENTITY)
	car.st.vel = Vector3(0, 0, -speed)
	car.st.pos = target + Vector3(0, high, 0)
	var off := Parcels.aims(_plan, car.st) - target
	car.st.pos -= Vector3(off.x, 0, off.z)
	car.pos = car.st.pos


func test_a_night_drop() -> void:
	var v := _visit()
	while Day.dark_at(v.game.tick) < 0.95:
		v.game.tick += 3600
	var j := _begin(v, "night_drop") as NightDrop
	check(j != null and j.boats.size() == 3, "three boats wait")
	check(j._dark() and j.limit() == NightDrop.LOW, "at night")
	for b in j.boats:
		check(b.car.riders[0] != null and _plan.ground(b.car.pos.x, b.car.pos.z).y == Island.WATER, "somebody is on each")
	var had := v.p.cash
	_take_wheel(v, v.p, j.plane)
	for k in 3:
		var b := j.boats[k]
		_over_it(j.plane, b.car.pos, 90.0, 45.0)
		v.step()
		v.tap(InputCmd.TAKE)
		check(j.left == 2 - k, "out it goes: %d left" % j.left)
		for i in 60:
			if j.in_air == 0:
				break
			_over_it(j.plane, b.car.pos, 90.0, 45.0)
			v.wait(0.25)
		check(b.served, "boat %d has it" % k)
	v.wait(0.2)
	check(v.p.job == null and v.p.cash - had >= 3 * NightDrop.PAYS, "three packages: %d" % (v.p.cash - had))
	# Too high, and with the lights on.
	j = _begin(v, "night_drop") as NightDrop
	_take_wheel(v, v.p, j.plane)
	for i in 40:
		_over_it(j.plane, j.boats[0].car.pos, 300.0, 45.0)
		v.wait(0.25)
	check(v.p.job == null, "whoever flies high is seen")
	_over(v)


func test_a_mountain_rescue() -> void:
	var v := _visit()
	for k in _plan.clinics.size():
		var pad := Rescue.pad(_plan, k)
		check(Job.flat(pad, _plan.clinics[k]) < Rescue.DOOR, "one can land near hospital %d: %.0f m" % [k, Job.flat(pad, _plan.clinics[k])])
	var j := _begin(v, "rescue") as Rescue
	check(j != null and j.hurt.size() == 3 and j.sites.size() == 2, "three hikers in two places: %d, %d" % [j.hurt.size(), j.sites.size()])
	check(not j.chopper.gone and j.chopper.pos.distance_to(j.offer.place) < 80.0, "the helicopter stands %.0f m off" % j.chopper.pos.distance_to(j.offer.place))
	var had := v.p.cash
	_take_wheel(v, v.p, j.chopper)
	for s in j.sites:
		check(_graph.road_near(s)[2] > Rescue.FAR_FROM_ROADS, "far from any road: %s" % s.round())
		_set_down(v, j.chopper, s)
		var t := 0.0
		while t < 40.0 and j._waiting().any(func(h: Rescue.Hurt) -> bool: return h.a.p.car == null and Job.flat(h.a.p.pos, s) < 60.0):
			v.wait(0.5)
			t += 0.5
		check(t < 40.0, "they get in after %.0f s" % t)
	check(j._waiting().all(func(h: Rescue.Hurt) -> bool: return h.a.p.car == j.chopper), "all three are in it")
	_set_down(v, j.chopper, Rescue.pad(_plan, 0))
	v.wait(0.5)
	check(v.p.job == null and v.p.cash == had + 3 * Rescue.PAYS, "all are safe: %d" % (v.p.cash - had))
	j = _begin(v, "rescue") as Rescue
	j.until = v.game.tick + 5
	v.wait(0.5)
	check(v.p.job == null and v.p.cash == had + 3 * Rescue.PAYS, "too late is too late")
	_over(v)


func test_the_armored_truck_makes_its_round() -> void:
	var v: Visit
	var j: ArmoredTruck
	var at := 1
	for tries in 3: # once in a long while there is an accident on its way, and it waits behind that
		if v != null:
			_over(v)
		v = _visit()
		j = _begin(v, "truck") as ArmoredTruck
		check(j != null and j.stops.size() == 4, "it has four stops")
		v.p.protect_until = 1 << 40
		v.put(j.offer.place)
		var t := 0
		at = 1
		while v.p.job == j and t < 60 * 60 * 14 and at < 3:
			v.step()
			t += 1
			if j.next != at:
				at = j.next
				check(Job.flat(j.truck.pos, j.doors[at - 1]) < 14.0, "store %d after %.0f s, and it stands %.0f m from the door" % [at, t / 60.0, Job.flat(j.truck.pos, j.doors[at - 1])])
		if at == 3:
			break
	check(at == 3 and j.stage == ArmoredTruck.ROUND, "it gets from store to store: %d" % at)
	_over(v)


func test_an_armored_truck_can_be_robbed() -> void:
	var v: Visit
	var j: ArmoredTruck
	var had := 0
	var from := Vector3.ZERO
	for tries in 4: # a patrol car or a line of cars may be right in its way, and then it gives up
		if v != null:
			_over(v)
		v = _visit(true)
		j = _begin(v, "truck") as ArmoredTruck
		had = v.p.cash
		v.p.protect_until = 1 << 40
		v.put(_door(j.truck, 0))
		v.tap(InputCmd.USE)
		check(v.p.body.car == null and j.stage == ArmoredTruck.ROUND, "its doors are locked")
		v.put(j._back() + Vector3(0, 0.2, 0))
		v.game.damage_car(j.truck, 40.0, v.p)
		v.wait(0.2)
		check(j.stage == ArmoredTruck.FLEES and j.guards.size() == 2 and j.truck.health > 80.0, "shot at, it flees, but it can take a lot: %.0f" % j.truck.health)
		check(v.p.level() == 3, "and the police are called: %d" % v.p.level())
		from = j.truck.pos
		v.wait(25.0)
		if j.truck.pos.distance_to(from) > 60.0:
			break
	check(j.truck.pos.distance_to(from) > 60.0, "it gets away from there: %.0f m" % j.truck.pos.distance_to(from))
	j.truck.health = 40.0
	v.wait(5.0)
	check(j.stage == ArmoredTruck.STANDS_THERE and j.guards.all(func(a: Actor) -> bool: return a.p.car == null), "then it stands, and the guards get out")
	for a in j.guards:
		v.game.hurt(a.p, 999.0, null, j.truck.pos)
	v.put(j._back() + Vector3(0, 0.2, 0))
	check(j.task(v.p).key != "", "one can get at the doors")
	for t in 6: # the police who come may push one away from there, and then one begins again
		v.put(j._back() + Vector3(0, 0.2, 0))
		v.p.heat = 0.0
		v.tap(InputCmd.TAKE)
		for k in 90:
			v.p.body.st.health = 100
			v.wait(0.1)
		if j.holder == v.p:
			break
	check(j.stage == ArmoredTruck.AWAY and j.holder == v.p, "eight seconds and they are open")
	# Whoever dies drops it, and may come back for it.
	v.p.protect_until = 0
	v.game.hurt(v.p.body, 999.0, null, v.p.body.pos)
	check(j.holder == null and j.lies != null and v.p.job == j, "the money lies there")
	v.wait(5.0)
	v.p.heat = 0.0
	v.p.protect_until = 1 << 40
	v.put(j.lies.pos + Vector3(1, 0.2, 0))
	v.tap(InputCmd.TAKE)
	check(j.holder == v.p and j.lies == null, "and can be picked up")
	v.p.heat = 0.0
	had = v.p.cash
	v.put(j.goal)
	v.wait(0.2)
	check(v.p.job == null and v.p.cash == had + ArmoredTruck.PAYS, "they got away with it: %d" % (v.p.cash - had))
	_over(v)


func test_a_night_flight() -> void:
	var v := _visit(true)
	var j := _begin(v, "night_flight") as NightFlight
	check(j != null and j.jet.st.model == CarDB.CONDOR and j.car.st.model == CarDB.FELL, "a jet and a car are there")
	check(Job.flat(j.jet.pos, j.offer.place) < 260.0, "the jet is %.0f m away" % Job.flat(j.jet.pos, j.offer.place))
	v.p.protect_until = 1 << 40
	_take_wheel(v, v.p, j.jet)
	check(j.stage == NightFlight.FLY and v.p.level() >= 2, "the tower calls the police: %d" % v.p.level())
	_over_it(j.jet, j.field, 400.0, 90.0)
	v.step()
	check(j.task(v.p).key != "", "the cargo can go out")
	v.tap(InputCmd.TAKE)
	check(j.stage == NightFlight.FALL and j.box.falls, "out it goes")
	v.tap(InputCmd.USE)
	check(v.p.body.car == null and v.p.body.st.packed, "and one jumps after it, with a parachute")
	for k in 200:
		if not j.box.falls:
			break
		v.wait(0.5)
	check(not j.box.falls and Job.flat(j.box.pos, j.field) < NightFlight.RIGHT, "it lands %.0f m from the middle" % Job.flat(j.box.pos, j.field))
	v.p.body.st.health = 100
	v.p.body.st.alive = true
	v.put(j.box.pos + Vector3(1.6, 0.2, 0))
	check(j.task(v.p).key == "open the box", "it can be opened: %s" % j.task(v.p).text)
	v.tap(InputCmd.TAKE)
	v.wait(5.4)
	check(j.stage == NightFlight.AWAY and j.holder == v.p, "and what is in it taken")
	var had := v.p.cash
	v.p.heat = 0.0
	v.put(j.goal + Vector3(0, 0.2, 0))
	v.wait(0.2)
	check(v.p.job == null and v.p.cash == had + NightFlight.PAYS, "and sold: %d" % (v.p.cash - had))
	_over(v)


func test_the_bank_tower() -> void:
	var v := _visit(true)
	check(BankTower.tower(_plan) >= 0, "there is a tower")
	var j := _begin(v, "bank") as BankTower
	check(j != null and not j.boat.gone and _plan.ground(j.boat.pos.x, j.boat.pos.z).y == Island.WATER, "and a boat")
	v.p.protect_until = 1 << 40
	v.put(j.roof + Vector3(0, 0.2, 3))
	v.wait(0.5)
	check(absf(v.p.body.pos.y - j.roof.y) < 0.6, "one can stand on the roof: %.1f, %.1f" % [v.p.body.pos.y, j.roof.y])
	check(j.guards.size() == 2 and v.p.level() == 2, "two guards call the police: %d" % v.p.level())
	for a in j.guards:
		check(absf(a.p.pos.y - j.roof.y) < 0.6, "they stand up there")
		v.game.hurt(a.p, 999.0, null, j.roof)
	v.put(j.vault + Vector3(0, 0.2, 1.6))
	check(j.task(v.p).key != "", "the vault can be drilled open")
	v.tap(InputCmd.TAKE)
	for k in 150:
		v.p.body.st.health = 100
		v.wait(0.1)
	check(j.stage == BankTower.AWAY and j.holder == v.p and v.p.body.st.packed and v.p.level() == 3, "out comes the money, and there is a parachute")
	var had := v.p.cash
	v.p.heat = 0.0
	_take_wheel(v, v.p, j.boat)
	_carry(v, v.p, Vector3(j.goal.x, Island.WATER_Y, j.goal.z))
	v.wait(0.2)
	check(v.p.job == null and v.p.cash == had + BankTower.PAYS, "and away over the water: %d" % (v.p.cash - had))
	_over(v)


func test_a_crew_shares_a_heist() -> void:
	var v := _visit(true)
	var o := _offer(v, "bank")
	var q := _another(v, 12, o.place)
	v.p.crew.append(q)
	q.crew = v.p.crew
	var j := _begin(v, "bank") as BankTower
	check(j.who.size() == 2 and q.job == j, "both are at it")
	j.stage = BankTower.AWAY
	j.goal = _road()
	j.take(v.p)
	v.p.heat = 0.0
	q.heat = 0.0
	v.put(_road() + Vector3(300, 0, 0))
	q.body.st.pos = v.p.body.pos + Vector3(2, 0, 0)
	q.body.pos = q.body.st.pos
	v.game.hurt(v.p.body, 999.0, null, v.p.body.pos)
	check(j.lies != null and j.who.size() == 2, "nobody is out of it as long as there is something to win")
	check(j.press(q) and j.holder == q, "the other one takes it")
	j.caught(v.p)
	check(j.who.size() == 1 and v.p.job == null and not j.over, "the arrest of somebody without it does no harm")
	j.caught(q)
	v.wait(0.2)
	check(j.over and q.job == null, "whoever is arrested with it has lost it")
	_over(v)


## Whoever is at a mission can ask anybody along, wherever they are and however far it has got,
## and from then on both of them are at one and the same.
func test_anybody_can_be_invited() -> void:
	for row: Array in [["getaway", CarDB.HERON], ["order", -1], ["night_drop", -1], ["rescue", -1], ["truck", -1], ["night_flight", -1], ["bank", -1], ["evidence", -1], ["duty", -1], ["rivals", -2], ["convoy", -2]]:
		var key: String = row[0]
		var v := _visit(true)
		var q := _another(v, 12, _plan.clinics[2])
		var jobs := v.game.jobs
		if row[1] == -2:
			v.put(_road())
		var j: Job = _begin(v, key, row[1]) if row[1] > -2 else _begin_here(v, v.p, key)
		if j == null or not j.shared():
			check(false, "%s can be shared: %s" % [key, j])
			_over(v)
			continue
		v.wait(2.0)
		check(q.job == null and q.asked.is_empty(), "%s: nobody is asked by itself" % key)
		jobs.asks(v.p, Jobs.ASK, q.body.eid)
		check(q.asked.get(v.p.body.eid) == j and q.job == null, "%s: they are asked, and nothing else" % key)
		jobs.asks(q, Jobs.JOIN, v.p.body.eid)
		check(q.job == j and j.who.size() == 2 and q.asked.is_empty() and q.crew == v.p.crew and v.p.crew.size() == 2, "%s: they come along, and are in the crew" % key)
		v.wait(0.5)
		if q.job != null and v.p.job != null:
			var mine := JobTask.read(_after(v.p.told, 2))
			var theirs := JobTask.read(_after(q.told, 2))
			check(mine.title == theirs.title and mine.clock == theirs.clock and mine.tick == theirs.tick and mine.of == theirs.of and mine.with == PackedInt32Array([q.body.eid]) and theirs.with == PackedInt32Array([v.p.body.eid]), "%s: one and the same, and each knows of the other" % key)
			check(mine.goal() != null and theirs.goal() != null and mine.goal().at.distance_to(theirs.goal().at) < 30.0 or key in ["duty", "rivals", "rescue"], "%s: with one place to go to" % key)
		jobs.asks(q, Jobs.QUIT, 0)
		check(q.job == null and v.p.job == j and not j.over, "%s: one of them can leave it" % key)
		jobs.asks(v.p, Jobs.QUIT, 0)
		v.wait(0.2)
		check(v.p.job == null and v.game.jobs.running.is_empty(), "%s: and the last one ends it" % key)
		_over(v)


static func _after(data: PackedByteArray, from: int) -> StreamPeerBuffer:
	var r := StreamPeerBuffer.new()
	r.data_array = data
	r.seek(from)
	return r


## Saying no, being busy, no room, and a crew that is somewhere else.
func test_invitations() -> void:
	var v := _visit()
	var q := _another(v, 12, _plan.clinics[2])
	var r := _another(v, 13, _plan.clinics[3])
	var jobs := v.game.jobs
	var j := _begin(v, "order") as SpecialOrder
	jobs.asks(v.p, Jobs.ASK, q.body.eid)
	jobs.asks(q, Jobs.REFUSE, v.p.body.eid)
	check(q.job == null and q.asked.is_empty(), "no is no")
	jobs.asks(v.p, Jobs.ASK, q.body.eid)
	check(q.asked.is_empty(), "and nobody is asked again right away")
	v.wait(Jobs.ASK_AGAIN + 0.5)
	jobs.asks(v.p, Jobs.ASK, q.body.eid)
	check(q.asked.size() == 1, "later they can be")
	var kept := Crate.new()
	q.cargo = kept
	jobs.asks(q, Jobs.JOIN, v.p.body.eid)
	check(q.job == null and q.asked.size() == 1, "with cargo in the trunk they cannot come yet, but the invitation stays")
	q.cargo = null
	jobs.asks(q, Jobs.JOIN, v.p.body.eid)
	check(q.job == j, "and once that is gone they can")
	# Anybody at it can ask, and who comes late is paid for what comes then.
	j.pays(100, "")
	jobs.asks(q, Jobs.ASK, r.body.eid)
	check(r.asked.get(q.body.eid) == j, "whoever came along can ask others")
	var had := r.cash
	jobs.asks(r, Jobs.JOIN, q.body.eid)
	j.pays(50, "")
	check(r.cash == had + 50 and j._got[v.p] == 150, "they are paid from now on")
	# It is over: nobody can come along any more.
	var s := _another(v, 14, _plan.clinics[1])
	jobs.asks(v.p, Jobs.ASK, s.body.eid)
	check(s.asked.size() == 1, "a fourth is asked")
	j.fails("Over", "")
	v.wait(0.2)
	check(s.asked.is_empty() and v.p.job == null, "but it is over before they have answered")
	jobs.asks(s, Jobs.JOIN, v.p.body.eid)
	check(s.job == null and s.crew.size() == 1, "and so there is nothing to join")
	# The crew is asked wherever they are, and whoever is near is in it at once.
	check(v.p.crew.size() == 3, "they are still one crew")
	q.body.st.pos = _offer(v, "bank").place + Vector3(4, 0, 0)
	q.body.pos = q.body.st.pos
	var b := _begin(v, "bank")
	check(b != null and q.job == b and r.job == null and r.asked.get(v.p.body.eid) == b, "the next one: one is there, and the other is asked")
	jobs.asks(r, Jobs.JOIN, v.p.body.eid)
	jobs.asks(v.p, Jobs.ASK, s.body.eid)
	jobs.asks(s, Jobs.JOIN, v.p.body.eid)
	check(b.who.size() == 4, "four of them")
	var t := _another(v, 15, _plan.clinics[1])
	jobs.asks(v.p, Jobs.ASK, t.body.eid)
	check(t.asked.is_empty(), "and no fifth")
	_over(v)


## Starts something that begins wherever one is.
func _begin_here(v: Visit, p: ServerPlayer, key: String) -> Job:
	v.game.jobs.asks(p, Jobs.START, _offer(v, key).id)
	return p.job


## Holds still there for a while, and nothing can harm them.
func _stands(v: Visit, at: Vector3, seconds: float) -> void:
	for k in int(seconds * 10.0):
		v.p.body.st.health = 100
		v.p.body.st.pos = at
		v.wait(0.1)


func test_a_badge_and_a_uniform() -> void:
	var v := _visit(true)
	var wore := v.p.body.chosen
	var j := _begin(v, "duty") as Duty
	check(j != null, "one can work as police")
	var o := Outfit.of(Person.PLAYER, v.p.body.look, v.p.body.chosen)
	check(o.above == Outfit.UNIFORM and o.hat == Outfit.PEAKED, "in uniform")
	check(v.p.clothes() == wore, "their own clothes are kept")
	check(j.rides.size() == 1 and j.rides[0].st.model == CarDB.POLICE and j.rides[0].pos.distance_to(v.p.body.pos) < 200.0, "a patrol car stands %.0f m away" % j.rides[0].pos.distance_to(v.p.body.pos))
	_take_wheel(v, v.p, j.rides[0])
	check(v.p.level() == 0, "which is theirs to take")
	v.step(InputCmd.HORN)
	v.step(InputCmd.HORN)
	v.step()
	check(j.rides[0].siren and not j.rides[0].horn, "the horn switches the siren on")
	v.tap(InputCmd.HORN)
	check(not j.rides[0].siren, "and off")
	v.game.police.report(v.p, 40.0, v.p.body.pos, 500.0, 4)
	v.game.police.charge(v.p, 40.0, 4)
	check(v.p.level() == 0, "nobody is after the police")
	v.game._leave_car(v.p.body)
	for k in 2:
		var w := v.game.crowd.spawn(v.p.body.pos + Vector3(3, 0.1, 0), 77)
		v.game.hurt(w, 999.0, v.p, v.p.body.pos)
		check((v.p.job == j) == (k == 0), "%d dead" % (k + 1))
	check(v.p.level() == 2 and v.p.body.chosen == wore and v.p.own_clothes < 0, "without the badge one is wanted like anybody else, and wears what one wore")
	_over(v)


func test_a_badge_at_the_counter() -> void:
	var v := _visit(true)
	v.at_till(Rooms.POLICE, 1)
	v.tap(InputCmd.TAKE)
	var s := v.game.menus.spot(v.p)
	check(s != null and v.game.custody.menu(v.p, s).rows.any(func(r: DeskMenu.Row) -> bool: return r.code == Custody.BADGE), "every station has a badge")
	v.game.menus.pick(v.p, Custody.BADGE)
	check(v.p.job is Duty, "one is on duty")
	v.game.menus.pick(v.p, Custody.BADGE)
	check(v.p.job == null and v.p.own_clothes < 0, "and off again")
	v.p.heat = 40.0
	check(not v.game.custody.menu(v.p, s).rows.any(func(r: DeskMenu.Row) -> bool: return r.code == Custody.BADGE), "but not with stars")
	_over(v)


func test_a_player_arrests_another() -> void:
	var v := _visit(true)
	var j := _begin(v, "duty") as Duty
	j.next_call = 1 << 40
	v.p.protect_until = 1 << 40
	var q := _another(v, 12, v.p.body.pos + Vector3(40, 0, 0))
	v.wait(0.2)
	check(j.wanted().is_empty() and j.task(v.p).key == "", "nobody is wanted")
	q.heat = 50.0
	q.seen_tick = v.game.tick
	q.protect_until = 0
	check(j.task(v.p).marks.size() == 1 and j.task(v.p).marks[0].eid == q.body.eid, "somebody with stars is on the map")
	q.body.st.pos = v.p.body.pos + Vector3(1.5, 0, 0)
	q.body.pos = q.body.st.pos
	check(j.task(v.p).key == "arrest %s" % q.name, "and can be arrested")
	var had := v.p.cash
	v.tap(InputCmd.TAKE)
	v.wait(1.7)
	check(q.job is Jail and v.p.cash == had + Duty.BOUNTY[2], "two stars are worth %d" % (v.p.cash - had))
	# A gun is only for the worst of them.
	v.wait(0.1)
	var r := _another(v, 13, v.p.body.pos + Vector3(10, 0, 0))
	r.heat = 40.0
	had = v.p.cash
	v.game.hurt(r.body, 999.0, v.p, v.p.body.pos)
	check(v.p.cash == had and v.p.job == j, "nothing for one with two stars who is dead")
	v.wait(4.5)
	r.protect_until = 0
	r.heat = 70.0
	v.game.hurt(r.body, 999.0, v.p, v.p.body.pos)
	check(v.p.cash == had + Duty.BOUNTY[3] / 2, "half of it for one with three")
	v.game.jobs.asks(v.p, Jobs.QUIT, 0)
	check(v.p.job == null, "one can give it back")
	_over(v)


func test_a_ticket() -> void:
	var v := _visit(true)
	var j := _begin(v, "duty") as Duty
	v.p.protect_until = 1 << 40
	var fled := 0
	var stopped := 0
	for k in 12:
		if j.what != Duty.NOTHING:
			j._lost("")
		j.next_call = 1 << 40
		for tries in 20:
			if j.begin_call(Duty.SPEEDER, v.p):
				break
			v.wait(0.3)
		if j.what != Duty.SPEEDER:
			continue
		check(j.about.mode == Car.LANE and j.about.temper > 1.4, "somebody drives too fast")
		_take_wheel(v, v.p, j.rides[0])
		j.rides[0].siren = true
		for n in 200:
			if j.what != Duty.SPEEDER or j.part != 0:
				break
			_set_down(v, j.rides[0], j.about.pos - j.about.st.forward() * 14.0, j.about.yaw)
		if j.what == Duty.STOLEN:
			fled += 1
			check(j.crooks.size() == 1 and j.about.riders[0] == j.crooks[0].p, "some would rather not stop")
			continue
		check(j.part == 1, "they pull over")
		stopped += 1
		v.wait(6.0)
		check(j.about.speed < 0.3, "and stand: %.1f m/s" % j.about.speed)
		v.game._leave_car(v.p.body)
		v.put(v.game.beside(j.about, -1.0))
		check(j.task(v.p).key == "write the ticket", "one can write the ticket")
		var had := v.p.cash
		v.tap(InputCmd.TAKE)
		v.wait(3.3)
		check(v.p.cash == had + Duty.TICKET and j.what == Duty.NOTHING, "that is %d" % (v.p.cash - had))
		if fled > 0:
			break
	check(stopped > 0, "%d stopped, %d did not" % [stopped, fled])
	_over(v)


func test_a_thief_is_caught() -> void:
	var v: Visit
	var j: Duty
	# Now and then one is stuck in traffic at once, or runs into a wall or a car. The next one
	# is not.
	for tries in 4:
		if v != null:
			_over(v)
		v = _visit(true)
		j = _begin(v, "duty") as Duty
		if _a_thief_runs(v, j, tries == 3):
			break
	v.wait(9.0)
	var a := j.crooks[0]
	check(a.yields and a.p.st.vel.length() < 0.5, "but not for ever")
	v.put(a.p.pos + Vector3(1.0, 0.1, 0))
	check(j.task(v.p).key == "arrest them", "and one can arrest them")
	var had := v.p.cash
	v.tap(InputCmd.TAKE)
	v.wait(1.7)
	check(v.p.cash == had + Duty.THIEF and j.what == Duty.NOTHING, "which is worth %d" % (v.p.cash - had))
	v.put(_road() + Vector3(2000, 0, 0))
	v.wait(1.0)
	check(a.p.gone, "somebody comes for them")
	_over(v)


## A car is stolen and stopped, and whoever sat in it runs. `last`: it has to work this time.
func _a_thief_runs(v: Visit, j: Duty, last: bool) -> bool:
	v.p.protect_until = 1 << 40
	j.next_call = 1 << 40
	for tries in 20:
		if j.begin_call(Duty.STOLEN, v.p):
			break
		v.wait(0.3)
	check(j.what == Duty.STOLEN and j.crooks[0].p.car == j.about, "somebody has stolen a car")
	var from := j.about.pos
	for k in 40: # some have to turn round first
		if j.about.pos.distance_to(from) > 40.0:
			break
		v.wait(0.5)
	var far := j.about.pos.distance_to(from)
	if far <= 40.0 and not last:
		return false
	check(far > 40.0, "and drives off with it: %.0f m" % far)
	j.about.health = 40.0
	for k in 100:
		if j.crooks[0].p.car == null:
			break
		v.wait(0.1)
	check(j.crooks[0].p.car == null, "until it is too much for the car")
	check(j.about.st.vel.length() < 3.0 or j.about.st.dead, "and stands before they jump out, or it would run them over: %.1f m/s" % j.about.st.vel.length())
	v.wait(1.5)
	var runs := j.crooks[0].p.st.vel.length() > 2.0 and not j.crooks[0].yields
	if runs or last:
		check(runs, "then they run")
	return runs


func test_a_robbery_is_stopped() -> void:
	var v := _visit(true)
	var j := _begin(v, "duty") as Duty
	j.next_call = 1 << 40
	check(j.begin_call(Duty.ROBBERY, v.p) and j.crooks.size() == 2, "a store is robbed")
	check(j.task(v.p).goal().at.distance_to(j.scene) < 0.1, "the way there is on the map")
	var a := j.crooks[0]
	var b := j.crooks[1]
	v.p.protect_until = 0
	v.put(j.scene + Vector3(0, 0.2, 0))
	v.p.body.st.health = 100
	for k in 60:
		if v.p.body.st.health < 100:
			break
		v.wait(0.1)
	check(v.p.body.st.health < 100, "they shoot: %d left" % v.p.body.st.health)
	v.p.protect_until = 1 << 40
	v.game.hurt(a.p, 50.0, v.p, v.p.body.pos)
	v.wait(0.2)
	check(a.yields and not b.yields, "whoever is hit hard gives up")
	var had := v.p.cash
	v.game.hurt(b.p, 999.0, v.p, v.p.body.pos)
	v.wait(0.1)
	check(v.p.cash == had + Duty.SHOT and v.p.job == j, "less for one who was shot, and that costs no badge")
	v.put(a.p.pos + Vector3(0.8, 0.1, 0))
	v.tap(InputCmd.TAKE)
	v.wait(1.7)
	check(v.p.cash == had + Duty.SHOT + Duty.ROBBER and j.what == Duty.NOTHING, "that was the last of them")
	_over(v)


func test_the_evidence_room() -> void:
	for dark: bool in [false, true]:
		var v := _visit(true)
		var j := _begin(v, "evidence") as EvidenceRoom
		v.p.protect_until = 1 << 40
		if dark:
			v.game.custody.dark[j.station] = 1 << 40
		check(j.task(v.p).goal().at.distance_to(v.game.custody.door(j.station)) < 0.1, "first to the station")
		var way := (j.door - v.game.plan.in_room(j.room, v.game.plan.to_room(j.room, j.door) + Vector3(0, 0, 1))).normalized()
		v.put(j.door + way * 0.9 + Vector3(0, 0.1, 0))
		if dark:
			v.wait(0.5)
			v.game.crowd.lights_out(j.room)
			v.wait(22.0)
		check(j.task(v.p).key == "pick the lock", "one can pick the lock")
		check(not j._at_bag(v.p) and not j.at_loot(v.p), "but not reach through the wall")
		v.tap(InputCmd.TAKE)
		v.wait(EvidenceRoom.PICKS + 0.3)
		check(not v.game.plan.pane_whole(j.pane), "the door is open")
		check((v.p.level() == 0) == dark, "%s: %d stars" % ["in the dark nobody sees that" if dark else "the cameras see that", v.p.level()])
		v.put(j.bag.pos + way * 0.8 + Vector3(0, 0.1, 0))
		check(j.task(v.p).key == "pack the bag", "there it is")
		v.tap(InputCmd.TAKE)
		v.wait(EvidenceRoom.PACKS + 0.3)
		check(j.stage == EvidenceRoom.AWAY and j.holder == v.p, "one has it")
		check((v.p.level() == 0) == dark, "%d stars with it" % v.p.level())
		if dark:
			v.wait(EvidenceRoom.NOTICED)
			check(v.p.level() == 2, "sooner or later they notice")
		v.p.heat = 0.0
		var had := v.p.cash
		v.put(j.goal)
		v.wait(0.2)
		check(v.p.job == null and v.p.cash == had + EvidenceRoom.PAYS, "away with it")
		_over(v)


func test_the_officer_looks_at_the_box() -> void:
	for at in 11:
		var v := _visit(true)
		var plan := v.game.plan
		var room := v.game.custody.rooms[at]
		var power := Desks.near(plan, plan.in_room(room, Vector3(plan.room_plan(room).power.x, 0, plan.room_plan(room).power.y)), null)
		v.p.protect_until = 1 << 40
		v.put(v.game.custody.door(at) + (v.game.custody.door(at) - plan.room_door(room)[1]).normalized() * 6.0)
		v.wait(1.0)
		var c: Person = v.game.crowd.clerks.get(room)
		if at == 0:
			v.game.custody.cut(v.p, power)
			v.p.protect_until = 1 << 40
			v.game.works.under[v.p].done.call(v.p)
			v.game.works.stop(v.p)
		else:
			v.game.crowd.lights_out(room)
		check(c != null and not v.game.crowd.minded(room), "station %d: the officer goes to see" % at)
		var way := v.game.crowd.errand_way(c)
		for k in way.size() - 1:
			check(plan.clear(way[k] + Vector3(0, 1.3, 0), way[k + 1] + Vector3(0, 1.3, 0)) and plan.clear(way[k] + Vector3(0, 0.7, 0), way[k + 1] + Vector3(0, 0.7, 0)), "station %d: nothing in the way, leg %d" % [at, k])
		var least := INF
		var gone := 0.0
		var steps := 0.0
		var was := c.pos
		for k in 1000:
			v.wait(0.1)
			least = minf(least, Job.flat(c.pos, power.at))
			steps = maxf(steps, c.pos.distance_to(was))
			was = c.pos
			if plan.room_at(c.pos) != room:
				gone += 0.1
			if v.game.crowd.minded(room):
				break
		check(least < 1.5, "station %d: at the box, %.1f m" % [at, least])
		check(gone > 40.0 and gone < 60.0, "station %d: outside for %.0f s" % [at, gone])
		check(steps < 0.4, "station %d: on foot, %.2f m" % [at, steps])
		check(v.game.crowd.minded(room) and v.game.crowd.serves(Rooms.POLICE, c.pos), "station %d: and back" % at)
		_over(v)


func test_the_officer_minds_the_lock() -> void:
	for away: bool in [false, true]:
		var v := _visit(true)
		var j := _begin(v, "evidence") as EvidenceRoom
		v.game.custody.dark[j.station] = 1 << 40
		var way := (j.door - v.game.plan.in_room(j.room, v.game.plan.to_room(j.room, j.door) + Vector3(0, 0, 1))).normalized()
		v.put(j.door + way * 0.9 + Vector3(0, 0.1, 0))
		v.wait(1.0)
		check(v.p.level() == 0 and v.p.body.st.health == 100, "one may stand there")
		if away:
			v.game.crowd.lights_out(j.room)
			v.wait(22.0)
		check(("officer is out" in j.task(v.p).text) == away, j.task(v.p).text)
		v.tap(InputCmd.TAKE)
		v.wait(6.0)
		check((v.p.level() == 0 and v.p.body.st.health == 100) == away, "%s: %d stars, %d health" % ["nobody sees that" if away else "the officer does not look on", v.p.level(), v.p.body.st.health])
		_over(v)


func test_the_most_wanted() -> void:
	var v := _visit(true)
	v.put(_road())
	var q := _another(v, 12, _road() + Vector3(600, 0, 0))
	var j := _begin_here(v, v.p, "wanted") as MostWanted
	check(j != null and _begin_here(v, q, "wanted") == null, "there is only one of them")
	v.p.protect_until = 1 << 40
	v.wait(1.0)
	check(j.lasted > 0.8, "the clock runs")
	v.p.body.st.pos.y += 60.0
	v.p.body.pos = v.p.body.st.pos
	check(not j.in_reach(), "but not up in the air")
	v.put(_road())
	for k in 80:
		if not j.gangs.is_empty():
			break
		v.wait(0.5)
	check(j.gangs.size() == 1, "somebody comes after them")
	var g := j.gangs[0]
	for k in 120:
		if g.at_wheel() == null:
			break
		v.wait(0.5)
	check(g.at_wheel() == null and g.at().distance_to(v.p.body.pos) < 40.0, "and gets out there: %.0f m" % g.at().distance_to(v.p.body.pos))
	v.p.protect_until = 0
	v.p.body.st.health = 100
	for k in 60:
		if v.p.body.st.health < 100:
			break
		v.wait(0.1)
	check(v.p.body.st.health < 100, "and shoots")
	v.p.protect_until = 1 << 40
	v.p.body.st.health = 100
	for a in g.up():
		v.game.hurt(a.p, 999.0, v.p, v.p.body.pos)
	v.wait(0.2)
	check(not j.gangs.has(g) and v.p.level() == 0, "nobody misses them")
	j.lasted = 59.5
	var had := v.p.cash
	v.wait(1.0)
	check(v.p.cash == had + MostWanted.FIRST, "a full minute pays")
	var bounty := j.head()
	had = q.cash
	v.p.protect_until = 0
	v.game.hurt(v.p.body, 999.0, q, q.body.pos)
	v.wait(0.2)
	check(v.p.job == null and q.cash == had + bounty and q.level() == 0, "whoever gets them is paid %d" % (q.cash - had))
	_over(v)


func test_rival_crews_without_a_rival() -> void:
	var v := _visit(true)
	v.put(_road())
	var j := _begin_here(v, v.p, "rivals") as RivalCrews
	v.p.protect_until = 1 << 40
	v.wait(2.5)
	check(j.stage == RivalCrews.RACE and j.gangs.size() == 1, "a truck, and some who want it as well")
	var d0 := Job.flat(v.p.body.pos, j.truck.pos)
	var d1 := Job.flat(j.gangs[0].at(), j.truck.pos)
	check(d0 >= RivalCrews.NEAREST and absf(d0 - d1) < 260.0, "as far from it as they are: %.0f and %.0f m" % [d0, d1])
	for k in 1400: # now and then something is in their way, and they have to walk or find another car
		if j.stage != RivalCrews.RACE or j.over:
			break
		v.wait(0.5)
	check(j.stage == RivalCrews.AWAY and j.carrier != null and j.carriers == j.gangs[0], "if nobody stops them they have the money: stage %d, over %s, %d of them, %.0f m from it at %s, health %.0f, wedged %.0f, truck %.0f" % [j.stage, j.over, j.gangs[0].up().size() if not j.gangs.is_empty() else -1, Job.flat(j.gangs[0].at(), j.truck.pos) if not j.gangs.is_empty() else -1.0, j.gangs[0].at().round() if not j.gangs.is_empty() else Vector3.ZERO, j.gangs[0].car.health if not j.gangs.is_empty() else -1.0, j.gangs[0]._wedged if not j.gangs.is_empty() else -1.0, j.truck.health])
	if j.carrier == null:
		_over(v)
		return
	var from := j.carriers.at()
	for k in 180: # they may have left their car a long way off
		if j.carriers == null or j.carriers.at_wheel() != null and j.carriers.at().distance_to(from) > 60.0:
			break
		v.wait(0.5)
	check(j.carriers != null and j.carriers.at_wheel() != null and j.carriers.at().distance_to(from) > 60.0, "and drive off with it: %.0f m, at the wheel %s, over %s, health %s, wreck %s" % [j.carriers.at().distance_to(from), j.carriers.at_wheel(), j.over, j.carriers.car.health, j.carriers.car.st.dead])
	v.put(j.carriers.at() + Vector3(30, 1, 0))
	v.game.hurt(j.carrier.p, 999.0, v.p, v.p.body.pos)
	v.wait(0.2)
	check(j.lies != null and j.carrier == null, "whoever dies drops it; stage %d, over %s, lies %s, holder %s, carrier %s" % [j.stage, j.over, j.lies, j.holder, j.carrier])
	v.put(j.lies.pos + Vector3(1, 0.2, 0))
	v.tap(InputCmd.TAKE)
	check(j.holder == v.p, "and one can take it from there")
	v.p.heat = 0.0
	var had := v.p.cash
	v.put(j.goals[0])
	v.p.heat = 0.0
	v.wait(0.2)
	check(v.p.job == null and v.p.cash == had + RivalCrews.PAYS, "away with it")
	_over(v)


func test_rivals_drive_off_with_it() -> void:
	var v := _visit(true)
	v.put(_road())
	var j := _begin_here(v, v.p, "rivals") as RivalCrews
	v.p.protect_until = 1 << 40
	v.wait(2.5)
	for k in 1400:
		if j.over:
			break
		v.p.body.st.pos = j.gangs[0].at() + Vector3(0, 60, 0) if not j.gangs.is_empty() else v.p.body.st.pos # somebody watches them
		v.p.body.pos = v.p.body.st.pos
		v.wait(0.5)
	check(j.over and v.p.job == null, "nobody has to win: they were there after %.0f s%s" % [v.game.tick / 60.0, "" if j.over or j.gangs.is_empty() else ". Stage %d, they are at %s, %.0f m from the end of it, and have it: %s" % [j.stage, j.gangs[0].at(), Job.flat(j.gangs[0].at(), j.goals[1]), j.holder == null]])
	_over(v)


func test_two_rival_crews() -> void:
	var v := _visit(true)
	v.put(_road())
	var q := _another(v, 12, _road() + Vector3(400, 0, 0))
	var j := _begin_here(v, v.p, "rivals") as RivalCrews
	check(j.stage == RivalCrews.WAITS, "they wait for another crew")
	check(_begin_here(v, q, "rivals") == j and j.side(q) == 1, "which comes in by the same button")
	var r := _another(v, 13, _road() + Vector3(300, 0, 0))
	r.crew = q.crew
	q.crew.append(r)
	v.wait(5.0)
	check(j.stage == RivalCrews.RACE and j.gangs.is_empty(), "off they go, and nobody else")
	check(_begin_here(v, r, "rivals") == j and j.side(r) == 1, "somebody of the same crew can still come along")
	v.p.protect_until = 1 << 40
	q.protect_until = 1 << 40
	v.put(j.back() + Vector3(0, 0.2, 0))
	check(j.task(v.p).key == "open the doors", "one can open it")
	v.tap(InputCmd.TAKE)
	v.wait(8.3)
	check(j.holder == v.p, "and has the money")
	check(j.task(q).goal().eid == v.p.body.eid, "the others see who")
	v.p.protect_until = 0
	v.game.hurt(v.p.body, 999.0, q, q.body.pos)
	check(j.lies != null and v.p.job == j, "they can take it")
	q.body.st.pos = j.lies.pos + Vector3(1, 0.2, 0)
	q.body.pos = q.body.st.pos
	q.body.st.vel = Vector3.ZERO
	check(j.press(q) and j.holder == q, "and have")
	q.heat = 0.0
	var had := [v.p.cash, q.cash, r.cash]
	q.body.st.pos = j.goals[1]
	q.body.pos = q.body.st.pos
	v.wait(0.2)
	check(v.p.job == null and q.job == null and r.job == null, "that is the end of it for all")
	check(v.p.cash == had[0] and q.cash == had[1] + RivalCrews.PAYS and r.cash == had[2] + RivalCrews.PAYS, "one crew is paid, and the other is not")
	_over(v)


func test_a_convoy() -> void:
	var v := _visit(true)
	v.put(_road())
	var j := _begin_here(v, v.p, "convoy") as Convoy
	v.p.protect_until = 1 << 40
	check(j.truck.pos.distance_to(v.p.body.pos) < 270.0 and not j.truck.locked, "a truck stands %.0f m away" % j.truck.pos.distance_to(v.p.body.pos))
	check(Job.flat(j.truck.pos, j.goals[0]) > 2500.0, "it goes %.0f m" % Job.flat(j.truck.pos, j.goals[0]))
	_take_wheel(v, v.p, j.truck)
	check(j.task(v.p).goal().at.distance_to(j.goals[0]) < 0.1, "the way is on the map")
	_set_down(v, j.truck, Mission.kerb(v.game.graph, j.from + Vector3(250, 0, 0)))
	v.wait(0.2)
	check(j.stage == Convoy.ROLLS, "off it goes")
	j.next = v.game.tick
	for k in 60:
		if not j.gangs.is_empty():
			break
		v.wait(0.5)
	check(j.gangs.size() == 1 and j.waves == 1, "somebody comes after it")
	# One sits there and lets them.
	for k in 400:
		if j.stage == Convoy.AWAY or j.over:
			break
		v.p.body.st.health = 100
		j.truck.health = 100.0
		v.wait(0.5)
	check(j.stage == Convoy.AWAY and j.carrier != null, "who does nothing about it loses the money")
	v.game.jobs.asks(v.p, Jobs.QUIT, 0)
	v.wait(0.2)
	check(j.over and j.cast.is_empty(), "and one can give up")
	# Again, and this time it gets there.
	v.game._leave_car(v.p.body)
	v.put(_road())
	j = _begin_here(v, v.p, "convoy") as Convoy
	_take_wheel(v, v.p, j.truck)
	var had := v.p.cash
	_set_down(v, j.truck, j.goals[0])
	v.wait(0.5)
	check(v.p.job == null and v.p.cash == had + Convoy.PAYS, "it has got there")
	_over(v)


func test_a_convoy_is_raided() -> void:
	var v := _visit(true)
	v.put(_road())
	var q := _another(v, 12, _road() + Vector3(300, 0, 0))
	var j := _begin_here(v, v.p, "convoy") as Convoy
	check(_begin_here(v, q, "convoy") == j and j.side(q) == 1, "another crew is after it")
	v.p.protect_until = 1 << 40
	q.protect_until = 1 << 40
	v.put(j.back() + Vector3(0, 0.2, 0))
	check(j.task(v.p).key == "", "nobody robs their own truck")
	v.put(_road())
	q.body.st.pos = j.back() + Vector3(0, 0.2, 0)
	q.body.pos = q.body.st.pos
	q.body.st.vel = Vector3.ZERO
	check(j.task(q).key == "open the doors" and j.press(q), "but the others do")
	v.wait(8.3)
	check(j.holder == q and j.stage == Convoy.AWAY, "and have it")
	check(j.task(v.p).goal().eid == q.body.eid, "one sees who")
	q.heat = 0.0
	j.caught(q)
	check(j.lies != null and q.job == null, "an arrest does not end it")
	v.put(j.lies.pos + Vector3(1, 0.2, 0))
	v.tap(InputCmd.TAKE)
	var had := v.p.cash
	v.p.heat = 0.0
	v.put(j.goals[0])
	v.p.heat = 0.0
	v.wait(0.2)
	check(v.p.cash == had + Convoy.PAYS and v.p.job == null, "and one can still bring it home")
	_over(v)


func test_one_can_shop_on_a_mission() -> void:
	var v := _visit()
	var j := _begin(v, "order") as SpecialOrder
	check(j.leaves_time(), "a mission leaves time")
	v.at_till(Rooms.PETROL)
	v.p.cash = 500
	v.tap(InputCmd.TAKE)
	check(v.p.job == j, "the key does no harm")
	_over(v)


func test_medals_are_kept() -> void:
	var v := _visit(false, "a word that is long enough")
	v.p.medals["race_beach"] = 2
	v.p.jumps = 5
	v.p.bridges = 9
	v.game.jobs.records.add(_offer(v, "race_beach"), v.p, 81000)
	v.game.ledger.store(v.p)
	v.game.ledger.save()
	_over(v)
	await process_frame
	v = _visit(false, "a word that is long enough")
	check(v.p.medals.get("race_beach") == 2 and v.p.jumps == 5 and v.p.bridges == 9, "medals and what one has found are there the next time")
	check(_offer(v, "race_beach").best.size() > 0, "and so is the table")
	# what was written down before there was a river under a road between two others
	var row: Dictionary = v.game.ledger._rows[v.p.token]
	row.erase("under")
	row["bridges"] = (1 << Ledger.OLD_DECKS.size()) - 1
	v.game.ledger.load_into(v.p)
	var right := 0
	for k in Ledger.decks.size():
		if v.p.bridges >> k & 1:
			right += int(Ledger.OLD_DECKS.any(func(at: Vector2) -> bool: return at.distance_to(Ledger.decks[k]) < 20.0))
	check(Stunts._bits(v.p.bridges) == 13 and right == 13, "and those who had been under all bridges before have only the new ones left: %d, %d" % [Stunts._bits(v.p.bridges), right])
	_over(v)


# ------------------------------------------------------------ a real client, over a bad line

func test_client_sees_what_the_server_has() -> void:
	var game := GameServer.new()
	_port += 1
	game.port = _port
	game.with_police = false
	game.net_loss = 0.15
	game.net_lag_ms = 40.0
	game.net_jitter_ms = 15.0
	game.keeps_ledger = false
	root.add_child(game)
	var client := GameClient.new()
	client.address = "127.0.0.1"
	client.port = game.port
	client.net_loss = 0.15
	client.net_lag_ms = 40.0
	client.autopilot_kind = "run"
	root.add_child(client)
	var most := 0
	var sent_before := 0
	for k in 60 * 14:
		await physics_frame
		for p: ServerPlayer in game.players.values():
			most = maxi(most, p.near.size())
	check(client.in_game, "the client got in")
	if not game.players.is_empty():
		var p: ServerPlayer = game.players.values()[0]
		for k in 60 * 20: # a street can be empty for a moment, and then there is nothing to compare
			if p.near.filter(func(e: Ent) -> bool: return e.pos.distance_to(p.body.pos) < 50.0 and e != p.body and e != p.body.car and client.remotes.has(e.eid)).size() > 3:
				break
			await physics_frame
		var missing := 0
		var off := 0.0
		var seen := 0
		for e in p.near:
			if e.pos.distance_to(p.body.pos) > 60.0 or e == p.body or e == p.body.car:
				continue
			var r: Remote = client.remotes.get(e.eid)
			if r == null:
				missing += 1
				continue
			seen += 1
			off = maxf(off, r.last.pos.distance_to(e.pos) - (4.0 + e.pos.distance_to(r.pos)) * 0.0)
		check(seen > 2, "there is something to compare: %d" % seen) # where it is quiet there are only a few
		check(missing <= 1, "%d of %d near by are missing" % [missing, seen + missing])
		check(off < 12.0, "the worst is %.1f m out of date" % off)
		check(client.state.pos.distance_to(p.body.st.pos) < 8.0, "own place agrees")
		check(client.stat_correction_max < 6.0, "no wild corrections: %.2f m" % client.stat_correction_max)
	client.leave()
	client.queue_free()
	game.queue_free()
	await process_frame


## What one sees of jobs: the page of the menu, the rings, and what one has to do.
func test_jobs_on_the_screen() -> void:
	var game := GameServer.new()
	_port += 1
	game.port = _port
	game.with_police = false
	game.keeps_ledger = false
	root.add_child(game)
	var client := GameClient.new()
	client.address = "127.0.0.1"
	client.port = game.port
	root.add_child(client)
	for k in 600:
		await physics_frame
		if client.in_game and client.offers.size() >= game.jobs.offers.size() and k > 60:
			break
	check(client.offers.size() == game.jobs.offers.size(), "the client knows of all %d" % client.offers.size())
	var p: ServerPlayer = game.players.values()[0]
	var o := game.jobs.by_key("dive_farm")
	p.body.st.pos = o.place
	p.body.pos = o.place
	await _ticks(60)
	check(client.job_marks._starts.has(o.id), "there is a ring where it begins")
	check(client.hud._hint() == ["take", "start: %s" % o.title], "and it says so: %s" % [client.hud._hint()])
	client.hud.set_paused(true)
	client.hud._menu.show_page(PauseMenu.JOBS)
	await _ticks(5)
	var page := client.hud._menu.jobs
	check(page._buttons.size() == client.offers.size(), "each has its button: %d" % page._buttons.size())
	(page._buttons[o.id] as Button).pressed.emit()
	await _ticks(3)
	var begin: Button = null
	for b: Button in page._told.find_children("*", "Button", true, false):
		if b.text == "Start":
			begin = b
	check(begin != null, "where one stands one can begin it from there")
	begin.pressed.emit()
	await _ticks(40)
	check(client.task != null and client.task.title == o.title and not client.paused, "it begins, and the menu is gone")
	check(client.bound and client.state.pos.y > o.place.y + 1000.0, "one is up in the sky")
	check(client.job_marks._starts.is_empty() and client.job_marks._shown.size() == 3, "with two rings and the target: %d" % client.job_marks._shown.size())
	client.ask_job(Jobs.QUIT)
	await _ticks(20)
	check(client.task == null and client.job_marks._shown.is_empty() and p.job == null, "until one gives up")
	client.leave()
	client.queue_free()
	game.queue_free()
	await process_frame


# ------------------------------------------------------------ money

func test_money_is_dollars() -> void:
	check(Money.text(0) == "$0" and Money.text(150) == "$150" and Money.text(2420) == "$2,420" and Money.text(1234567) == "$1,234,567" and Money.text(-50) == "-$50", "sums read like sums: %s" % Money.text(1234567))


# ------------------------------------------------------------ the controller

func test_sticks_and_aim_help() -> void:
	check(Pad.shape(Vector2(0.1, 0.08)) == Vector2.ZERO, "a stick that hangs a little says nothing")
	check(Pad.shape(Vector2(1, 0)).is_equal_approx(Vector2(1, 0)) and Pad.shape(Vector2(0.7, 0.7)).length() > 0.99, "all the way out is all the way, corners too")
	check(Pad.shape(Vector2(0.2, 0)).x < 0.1, "and it starts softly")
	for side: float in [-1.0, 1.0]:
		# Somebody 15 m away and five degrees off, while one raises the gun.
		var help := AimHelp.new()
		var at := Vector3(side * 1.3, 0.4, -15.0)
		var turn := Vector2.ZERO
		help.step(_looking(turn), {7: at}, false, false, 1.0 / 60.0)
		check(turn == Vector2.ZERO, "nothing turns by itself without aiming")
		for k in 16:
			var by := help.step(_looking(turn), {7: at}, true, false, 1.0 / 60.0)
			turn += Vector2(by.x, by.y)
		var off := AimHelp.angles(_looking(turn), at).length()
		check(off < deg_to_rad(0.6), "raising the gun turns to who is nearly there: %.2f degrees off" % rad_to_deg(off))
		# They walk; the stick is held but still behind.
		var still := turn
		for k in 40:
			at.x += side * 1.4 / 60.0
			var by := help.step(_looking(turn), {7: at}, true, true, 1.0 / 60.0)
			turn += Vector2(by.x, by.y)
		var with_help := AimHelp.angles(_looking(turn), at).length()
		var without := AimHelp.angles(_looking(still), at).length()
		check(with_help < without * 0.75 and with_help > without * 0.2, "it goes along some of the way, not all: %.1f of %.1f degrees behind" % [rad_to_deg(with_help), rad_to_deg(without)])
	var far := AimHelp.new().step(_looking(Vector2.ZERO), {7: Vector3(12, 0, -12)}, true, true, 0.016)
	check(far == Vector3(0, 0, 1), "it does not look for people off to the side")


func _looking(turn: Vector2) -> Transform3D:
	return Transform3D(Basis.from_euler(Vector3(turn.y, turn.x, 0)), Vector3.ZERO)


func _press(button: JoyButton, down := true) -> void:
	var event := InputEventJoypadButton.new()
	event.button_index = button
	event.pressed = down
	Input.parse_input_event(event)


func _hold_key(key: Key, down := true) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.pressed = down
	Input.parse_input_event(event)


func _lean(axis: JoyAxis, how: float) -> void:
	var event := InputEventJoypadMotion.new()
	event.axis = axis
	event.axis_value = how
	Input.parse_input_event(event)


## So many ticks, and then to the end of the picture: what is pressed after that is heard before
## the next one begins, also on a machine that has several ticks to make up for at once.
func _ticks(n: int) -> void:
	for k in n:
		await physics_frame
	await process_frame


## A whole short visit to the island with nothing but a controller.
func test_controller_plays() -> void:
	var game := GameServer.new()
	_port += 1
	game.port = _port
	game.with_police = false
	game.keeps_ledger = false
	var beside: Array = [] # a parked car not far from a shop, with a kerb to walk on
	for k in 200:
		var c := Vector2i(floori(_plan.clinics[0].x / RoadGraph.SQUARE) + k % 14 - 7, floori(_plan.clinics[0].z / RoadGraph.SQUARE) + k / 14 - 7)
		for q: Array in _graph.parking_in(c):
			if beside.is_empty() and _plan.road_at(q[0].x, q[0].z) >= 0:
				var level := true # and no hill before it
				for far: float in [-30.0, -15.0, 15.0, 30.0]:
					var ahead := Vector2(q[0].x - sin(q[1]) * far, q[0].z - cos(q[1]) * far)
					level = level and absf(_plan.ground(ahead.x, ahead.y).x - _plan.ground(q[0].x, q[0].z).x) < 0.5
				if level:
					beside = q
	game.start_at = Vector2(beside[0].x + 1.7 * cos(beside[1]), beside[0].z - 1.7 * sin(beside[1]))
	root.add_child(game)
	var pad := Pad.new()
	root.add_child(pad)
	var client := GameClient.new()
	client.address = "127.0.0.1"
	client.port = game.port
	root.add_child(client)
	for k in 600:
		await physics_frame
		if client.in_game and k > 90:
			break
	check(client.in_game and not Pad.menu, "on the island")
	# Newcomers do not all stand on one spot; this one has to reach the car.
	var body: Person = game.players.values()[0].body
	body.st.pos = Vector3(game.start_at.x, body.st.pos.y, game.start_at.y)
	body.pos = body.st.pos
	await _ticks(20)
	_press(JOY_BUTTON_X)
	await _ticks(2)
	_press(JOY_BUTTON_X, false)
	check(Pad.active and Pad.key("use") == "Y", "one touch, and the hints speak of buttons")

	var before := client.look_yaw()
	_lean(JOY_AXIS_RIGHT_X, 0.9)
	await _ticks(20)
	_lean(JOY_AXIS_RIGHT_X, 0.0)
	await _ticks(2)
	check(angle_difference(before, client.look_yaw()) < -0.2, "the right stick to the right looks right")
	_press(JOY_BUTTON_RIGHT_STICK)
	await _ticks(2)
	_press(JOY_BUTTON_RIGHT_STICK, false)
	await _ticks(30)
	check(client.state.sneaks and body.st.sneaks, "pressing it makes one sneak")
	_press(JOY_BUTTON_A)
	await _ticks(3)
	_press(JOY_BUTTON_A, false)
	await _ticks(70)
	check(not client.state.sneaks and not body.st.sneaks and body.st.grounded, "until one jumps")

	_press(JOY_BUTTON_Y)
	await _ticks(2)
	_press(JOY_BUTTON_Y, false)
	await _ticks(100)
	check(client.state.car != 0 and client.state.seat == 1, "Y gets in, by the door one stands at: seat %d" % client.state.seat)
	check(client.me.moves.car == client.my_car and client.me.moves.seat == 1, "and there one sees oneself: seat %d" % client.me.moves.seat)
	_lean(JOY_AXIS_LEFT_Y, -1.0)
	await _ticks(30)
	_lean(JOY_AXIS_LEFT_Y, 0.0)
	check(client.state.seat == 1, "to push forward does not change the seat")
	_press(JOY_BUTTON_A)
	await _ticks(2)
	_press(JOY_BUTTON_A, false)
	await _ticks(60)
	check(client.state.seat == 0, "and A goes over to the wheel")
	var mine: Car = body.car
	var was_lit := mine.lit()
	_press(JOY_BUTTON_DPAD_RIGHT)
	await _ticks(2)
	_press(JOY_BUTTON_DPAD_RIGHT, false)
	await _ticks(20)
	check(mine.lit() != was_lit, "the cross to the right switches the headlights")
	_lean(JOY_AXIS_LEFT_Y, -1.0)
	await _ticks(30)
	check(client.car.vel.length() < 0.5, "the stick is the wheel, not the pedals")
	_lean(JOY_AXIS_LEFT_Y, 0.0)
	_lean(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	await _ticks(90)
	var fast := client.car.vel.length()
	check(fast > 5.0 and client.car.vel.dot(client.car.forward()) > 0.0, "RT drives: %.1f m/s" % fast)
	_lean(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	_lean(JOY_AXIS_TRIGGER_LEFT, 1.0)
	await _ticks(50)
	check(client.car.vel.length() < fast * 0.6, "LT brakes")
	_lean(JOY_AXIS_TRIGGER_LEFT, 0.0)
	_press(JOY_BUTTON_A)
	await _ticks(60)
	_press(JOY_BUTTON_A, false)

	# X is the autopilot, and whoever steers has the wheel again.
	_press(JOY_BUTTON_X)
	await _ticks(2)
	_press(JOY_BUTTON_X, false)
	await _ticks(60)
	check(client.cruise != null and client.car.vel.length() > 1.0, "X switches the autopilot on, and it drives: %.1f m/s" % client.car.vel.length())
	_lean(JOY_AXIS_TRIGGER_LEFT, 1.0)
	await _ticks(5)
	check(client.cruise == null, "until one brakes")
	await _ticks(50)
	_lean(JOY_AXIS_TRIGGER_LEFT, 0.0)
	_press(JOY_BUTTON_A)
	await _ticks(60)
	_press(JOY_BUTTON_A, false)

	# B at a pump fills it up, and B again stops that.
	var was := [mine.st.pos, mine.st.yaw]
	var pump := Pumps.all(_plan)[1]
	var along := Vector3(pump.way.x, 0, pump.way.y)
	CarMotor.put(mine.st, _plan, pump.pumps[1] + Vector3(-along.z, 0, along.x) * 2.0, atan2(-along.x, -along.z))
	mine.st.fuel = 0.3
	var theirs: ServerPlayer = game.players.values()[0]
	var had := theirs.cash
	theirs.cash = 100
	await _ticks(60)
	_press(JOY_BUTTON_B)
	await _ticks(2)
	_press(JOY_BUTTON_B, false)
	await _ticks(90)
	check(client.fills and client.car.fuel > 0.35 and absf(client.car.fuel - mine.st.fuel) < 0.05, "B at a pump fills it up, and one sees it: %.2f, %.2f" % [client.car.fuel, mine.st.fuel])
	_press(JOY_BUTTON_B)
	await _ticks(2)
	_press(JOY_BUTTON_B, false)
	await _ticks(20)
	check(not mine.st.fills and not client.fills and theirs.cash < 100, "B again, and it stops: $%d left" % theirs.cash)
	# In a mod shop B opens what they have, the cross goes from color to color, and A takes one.
	var bay := _spot(Desks.BAY, 1)
	CarMotor.put(mine.st, _plan, bay.at, bay.out)
	theirs.cash = 1000
	await _ticks(60)
	var push := func(button: JoyButton) -> void:
		_press(button)
		await _ticks(3)
		_press(button, false)
		await _ticks(3)
	await push.call(JOY_BUTTON_B)
	await _ticks(20)
	var panel := client.hud.mods
	check(panel.visible and Pad.menu, "B on the marks opens the mod shop")
	await push.call(JOY_BUTTON_DPAD_RIGHT)
	await push.call(JOY_BUTTON_DPAD_DOWN)
	await push.call(JOY_BUTTON_A)
	var red := Mods.mixed(Mods.COLORS[9][1])
	check(panel._paint == red and client.my_car.paint != red, "A takes the color one has gone to: %s" % Mods.named(Mods.unmixed(panel._paint)))
	for k in 5:
		await push.call(JOY_BUTTON_DPAD_DOWN)
	await push.call(JOY_BUTTON_DPAD_RIGHT)
	check(panel._tint == 1, "further down one picks how dark the windows are: %d" % panel._tint)
	await push.call(JOY_BUTTON_DPAD_DOWN)
	await push.call(JOY_BUTTON_A)
	await _ticks(20)
	check(mine.paint == red and mine.tint == 1 and client.my_car.paint == red and client.my_car.tint == 1 and theirs.cash == 600, "and pays: $%d left" % theirs.cash)
	await push.call(JOY_BUTTON_B)
	check(not client.hud.shop_open() and not Pad.menu and client.state.car != 0, "B closes it")
	theirs.cash = had
	CarMotor.put(mine.st, _plan, was[0], was[1])
	await _ticks(30)

	# With LB held, RB no longer brakes: it shoots.
	body.st.owned |= 1 << WeaponDB.PISTOL | 1 << WeaponDB.REVOLVER | 1 << WeaponDB.CARBINE
	body.st.slot = WeaponDB.PISTOL
	for w: int in [WeaponDB.PISTOL, WeaponDB.REVOLVER, WeaponDB.CARBINE]:
		body.st.mag[w] = 6
	await _ticks(20)
	_press(JOY_BUTTON_RIGHT_SHOULDER)
	await _ticks(20)
	check(client.state.held & InputCmd.JUMP != 0 and body.st.mag[WeaponDB.PISTOL] == 6, "RB is the handbrake")
	_press(JOY_BUTTON_RIGHT_SHOULDER, false)
	_press(JOY_BUTTON_LEFT_SHOULDER)
	await _ticks(30)
	client._yaw = client.car.yaw # where it stood before it looked another way, and not every way is free
	client._pitch = 0.0
	await _ticks(3)
	check(client.aims_in_car() and client.state.out == 1.0 and not client.hud.wheel.visible, "LB takes aim at the wheel: %.2f" % client.state.out)
	_press(JOY_BUTTON_RIGHT_SHOULDER)
	await _ticks(4)
	_press(JOY_BUTTON_RIGHT_SHOULDER, false)
	await _ticks(20)
	check(body.st.mag[WeaponDB.PISTOL] == 5 and client.state.held & InputCmd.JUMP == 0, "and RB shoots then: %d left%s" % [body.st.mag[WeaponDB.PISTOL], ", something is in the way" if client.blocked else ""])
	_press(JOY_BUTTON_DPAD_RIGHT)
	await _ticks(2)
	_press(JOY_BUTTON_DPAD_RIGHT, false)
	await _ticks(30)
	check(client.state.slot == WeaponDB.REVOLVER, "and the cross takes the next one for one hand: %d" % client.state.slot)
	_press(JOY_BUTTON_LEFT_SHOULDER, false)
	await _ticks(30)
	check(client.state.out == 0.0 and client.me.moves.raised == 0.0, "and both hands are at the wheel again")
	body.st.slot = WeaponDB.FISTS
	body.st.owned = 1 | 1 << WeaponDB.PISTOL
	await _ticks(20)
	_press(JOY_BUTTON_Y)
	await _ticks(2)
	_press(JOY_BUTTON_Y, false)
	await _ticks(40)
	check(client.state.car == 0, "and out again")

	_press(JOY_BUTTON_RIGHT_SHOULDER)
	await _ticks(2)
	_press(JOY_BUTTON_RIGHT_SHOULDER, false)
	await _ticks(20)
	check(client.state.slot == WeaponDB.PISTOL, "RB takes the next weapon")

	_press(JOY_BUTTON_START)
	await _ticks(3)
	_press(JOY_BUTTON_START, false)
	check(client.paused and Pad.menu, "Menu opens the menu")
	var at := client.state.pos
	_lean(JOY_AXIS_LEFT_Y, 1.0)
	await _ticks(20)
	_lean(JOY_AXIS_LEFT_Y, 0.0)
	await _ticks(2)
	check(client.state.pos.distance_to(at) < 0.1, "in which the stick does not walk")
	_press(JOY_BUTTON_B)
	await _ticks(3)
	_press(JOY_BUTTON_B, false)
	check(not client.paused and not Pad.menu and not client.hud.shop_open(), "and B closes it, and does nothing else")

	_press(JOY_BUTTON_BACK)
	await _ticks(3)
	_press(JOY_BUTTON_BACK, false)
	var map: MapPage = client.hud._menu.map
	check(client.paused and map.inside, "View opens the map and goes right into it")
	var seen := map.view.middle
	var scale := map.view.scale_px
	_lean(JOY_AXIS_LEFT_X, 1.0)
	_lean(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	await _ticks(20)
	_lean(JOY_AXIS_LEFT_X, 0.0)
	_lean(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	await _ticks(3)
	check(map.view.middle.x > seen.x + 10.0 and map.view.scale_px > scale * 1.1, "the stick moves over it and RT goes closer: %.0f m, %.2f times" % [map.view.middle.x - seen.x, map.view.scale_px / scale])
	check(client.state.pos.distance_to(at) < 0.1, "while one stands where one stood")
	_press(JOY_BUTTON_A)
	await _ticks(3)
	_press(JOY_BUTTON_A, false)
	check(client.guide.marked and Vector2(client.guide.mark.x, client.guide.mark.z).distance_to(map.view.middle) < 60.0, "A sets the waypoint where one points")
	await _ticks(100)
	check(client.guide.to_mark.line.size() > 1, "and there is a way to it")
	_press(JOY_BUTTON_A)
	await _ticks(3)
	_press(JOY_BUTTON_A, false)
	check(not client.guide.marked, "A on it takes it away")
	_press(JOY_BUTTON_B)
	await _ticks(3)
	_press(JOY_BUTTON_B, false)
	check(not client.paused, "B leaves the map the way one came")

	# Who one is: two pages on from the map.
	_press(JOY_BUTTON_START)
	await _ticks(3)
	_press(JOY_BUTTON_START, false)
	for k in PauseMenu.CHARACTER:
		_press(JOY_BUTTON_RIGHT_SHOULDER)
		await _ticks(3)
		_press(JOY_BUTTON_RIGHT_SHOULDER, false)
		await _ticks(3)
	var one: int = client.me.outfit.sex
	check(client.hud._menu.page == PauseMenu.CHARACTER, "RB goes on to the page with oneself")
	_lean(JOY_AXIS_LEFT_X, 1.0)
	await _ticks(3)
	_lean(JOY_AXIS_LEFT_X, 0.0)
	await _ticks(60)
	check(client.me.outfit.sex != one and Outfit.of(Person.PLAYER, body.look, body.chosen).sex != one and client.cash == 150, "the stick makes a man a woman or the other way round, for free")
	_press(JOY_BUTTON_START)
	await _ticks(3)
	_press(JOY_BUTTON_START, false)
	check(not client.paused, "and back to the game")

	# A visit to a clothing store.
	var shop: Vector3 = client.plan.tills[Rooms.CLOTHES][0]
	var stood := body.pos
	body.st.pos = shop
	body.pos = shop
	game.players.values()[0].cash = 1000
	await _ticks(30)
	_press(JOY_BUTTON_B)
	await _ticks(3)
	_press(JOY_BUTTON_B, false)
	await _ticks(3)
	check(client.hud.fitting() and Pad.menu, "B at the till of a clothing store opens it")
	var top := client.hud.fits.trial.above
	_lean(JOY_AXIS_LEFT_X, 1.0)
	await _ticks(3)
	_lean(JOY_AXIS_LEFT_X, 0.0)
	await _ticks(3)
	check(client.hud.fits.trial.above != top and client.me.outfit.above == client.hud.fits.trial.above and client.wears & 1 == 0, "the stick to the right tries on the next shirt")
	_lean(JOY_AXIS_LEFT_Y, -1.0)
	await _ticks(3)
	_lean(JOY_AXIS_LEFT_Y, 0.0)
	_press(JOY_BUTTON_B)
	await _ticks(3)
	_press(JOY_BUTTON_B, false)
	await _ticks(3)
	check(not client.hud.fitting() and client.me.outfit.above == top and body.chosen & 1 == 0, "and B puts it back")
	_press(JOY_BUTTON_B)
	await _ticks(3)
	_press(JOY_BUTTON_B, false)
	client.hud.fits._turn("above", 1)
	client.hud.fits._pays.pressed.emit()
	await _ticks(20)
	check(body.chosen & 1 == 1 and client.wears == body.chosen and client.cash < 1000, "or one buys it")
	_press(JOY_BUTTON_B)
	await _ticks(3)
	_press(JOY_BUTTON_B, false)
	check(client.me.outfit.above != top and not Pad.menu, "and walks out in it")
	body.st.pos = stood
	body.pos = stood
	await _ticks(30)

	var shots := client.stat_shots
	_lean(JOY_AXIS_TRIGGER_LEFT, 1.0)
	await _ticks(10)
	_lean(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	await _ticks(10)
	_lean(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	_lean(JOY_AXIS_TRIGGER_LEFT, 0.0)
	await _ticks(3)
	check(client.stat_shots == shots + 1, "LT aims and RT fires")

	# Somebody stands 12 m away, and one looks a little past them.
	var other := _greet(game, 11, "Other")
	await _ticks(260) # until nothing protects them any more
	var here := client.state.pos
	var toward := 0.0
	for k in 32: # an open side of the street, on the level
		toward = k * TAU / 32.0
		var way := Vector3(-sin(toward), 0, -cos(toward))
		var there := here + way * 12.0
		var ground := client.plan.ground(there.x, there.z, here.y + 1.0).x
		if absf(ground - here.y) < 0.4 and client.plan.ray(here + Vector3(0, 1.5, 0), way, 16.0) > 15.0:
			other.body.st.pos = Vector3(there.x, ground, there.z)
			other.body.pos = other.body.st.pos
			break
	# Nobody drives or walks through the line of fire just now.
	var empty_street := func() -> void:
		for e: Ent in game.ents.values():
			var walks: bool = e is Person and (e as Person).role == Person.WALKER
			if (walks or e is Car and (e as Car).mode == Car.LANE) and e.pos.distance_to(here) < AimHelp.REACH + 15.0: # one of them in the middle of the picture would be turned to instead
				game.remove(e)
	empty_street.call()
	await _ticks(30)
	empty_street.call()
	var eid := other.body.eid
	client._yaw = toward - deg_to_rad(5.0)
	client._pitch = 0.0
	await _ticks(20)
	check(client.remotes.has(eid) and client._in_sight().has(eid), "the other one is in sight")
	var hits := client.stat_hits
	_lean(JOY_AXIS_TRIGGER_LEFT, 1.0)
	await _ticks(24)
	var off: float = AimHelp.angles(client.cam.global_transform, client.remotes[eid].pos + Vector3(0, 1.15, 0) - client.cam.global_position).length()
	check(off < deg_to_rad(1.5), "raising the gun turned to them: %.1f degrees off, %d in sight" % [rad_to_deg(off), client._in_sight().size()])
	for k in 3:
		empty_street.call()
		other.body.st.health = 100 # they are needed again
		_lean(JOY_AXIS_TRIGGER_RIGHT, 1.0)
		await _ticks(8)
		_lean(JOY_AXIS_TRIGGER_RIGHT, 0.0)
		await _ticks(12)
	_lean(JOY_AXIS_TRIGGER_LEFT, 0.0)
	await _ticks(20)
	check(client.stat_hits - hits >= 1, "and %d of 3 shots hit" % (client.stat_hits - hits))

	# The other one starts something, and asks one along.
	var mine_: ServerPlayer = game.players.values()[0]
	for k in 30: # a bullet to the head has killed them, which may happen: they come back
		if other.body.st.alive:
			break
		await _ticks(30)
	eid = other.body.eid
	other.body.st.health = 100
	game.jobs.asks(other, Jobs.START, game.jobs.by_key("rivals").id)
	game.jobs.asks(other, Jobs.ASK, mine_.body.eid)
	await _ticks(20)
	check(client.asks_me() == eid and client.asks_what(eid) == "Other invites you: Rival Crews", "one is asked: %s" % client.asks_what(client.asks_me()))
	var zoomed := client._zoom
	_press(JOY_BUTTON_DPAD_UP)
	await _ticks(3)
	_press(JOY_BUTTON_DPAD_UP, false)
	await _ticks(20)
	check(client.task != null and mine_.job == other.job and client.task.with.has(eid) and client.is_mate(eid) and client.asked.is_empty(), "the cross up says yes, and one is in it")
	game.jobs.asks(mine_, Jobs.QUIT, 0)
	game.jobs.asks(other, Jobs.ASK, mine_.body.eid)
	await _ticks(20)
	_press(JOY_BUTTON_DPAD_DOWN)
	await _ticks(3)
	_press(JOY_BUTTON_DPAD_DOWN, false)
	await _ticks(20)
	check(client.task == null and client.asked.is_empty() and mine_.asked.is_empty() and client._zoom == zoomed, "the cross down says no, and does nothing else")

	# A taxi, from the map.
	mine_.cash = 2000
	await _ticks(20)
	var stop := TaxiStops.all(_plan)[1]
	var ask := func() -> void:
		_press(JOY_BUTTON_BACK)
		await _ticks(3)
		_press(JOY_BUTTON_BACK, false)
		map.view.middle = Vector2(stop.at.x, stop.at.z)
		await _ticks(3)
		_press(JOY_BUTTON_A)
		await _ticks(3)
		_press(JOY_BUTTON_A, false)
		await _ticks(3)
	await ask.call()
	check(map._taxi != null and not client.guide.marked and root.gui_get_focus_owner() is Button, "A on a taxi asks whether one wants it")
	_press(JOY_BUTTON_B)
	await _ticks(3)
	_press(JOY_BUTTON_B, false)
	check(map._taxi == null and map.inside and client.paused, "and B leads back to the map")
	_press(JOY_BUTTON_B)
	await _ticks(3)
	_press(JOY_BUTTON_B, false)
	await _ticks(3)
	if mine_.body.car != null:
		game._leave_car(mine_.body)
	mine_.body.st.grounded = true
	mine_.last_hurt = -10000
	mine_.heat = 0.0
	await _ticks(20)
	var fee := TaxiStops.price(client.state.pos, stop)
	await ask.call()
	_press(JOY_BUTTON_A)
	await _ticks(3)
	_press(JOY_BUTTON_A, false)
	await _ticks(40)
	check(not client.paused and client.state.pos.distance_to(stop.at) < 2.0 and absi(mine_.cash - (2000 - fee)) < 20, "A once more, and one is there, for %d: %s, %s" % [fee, client.state.pos, stop.at])

	client.leave()
	client.queue_free()
	game.queue_free()
	pad.queue_free()
	Pad.active = false
	Pad.menu = true
	await process_frame


# ------------------------------------------------------------ the stats bar

func test_stats_bar() -> void:
	var smooth := PackedFloat32Array()
	smooth.resize(500)
	smooth.fill(10.0)
	check(is_equal_approx(StatsBar.one_percent_low(smooth), 100.0), "steady 10 ms frames: the 1%% low is the frame rate (%.1f)" % StatsBar.one_percent_low(smooth))
	for k in 5:
		smooth[k * 90] = 50.0
	check(absf(StatsBar.one_percent_low(smooth) - 20.0) < 0.01, "five hitches of 50 ms in five hundred frames: %.1f" % StatsBar.one_percent_low(smooth))
	check(StatsBar.one_percent_low(PackedFloat32Array()) == 0.0 and StatsBar._last_seconds(smooth, 1.0).size() <= 100 and StatsBar._last_seconds(smooth, 60.0).size() == 500, "it looks back over seconds, not a number of frames")
	var was := Settings.stats_bar
	Settings.stats_bar = false
	var bar := StatsBar.new()
	root.add_child(bar)
	await process_frame
	check(not bar.visible_now() and StatsBar.room() == 0.0, "it is off until asked for")
	Settings.stats_bar = true
	for k in 3:
		await process_frame
	check(bar.visible_now() and StatsBar.room() == StatsBar.HEIGHT, "and then it is there")
	var big := {}
	for item: Array in StatsBar.ITEMS:
		big[item[0]] = 88.8
	big.merge({"fps": 888.0, "low": 888.0, "worst": 888.0, "ping": 888.0, "draws": 8888.0, "triangles": 8880000.0, "memory": 8888.0, "video": 8888.0, "down": 888.0, "fixes": 888.0}, true)
	bar.show_numbers(big)
	var wide := bar._panel.get_combined_minimum_size()
	check(wide.x <= 1280.0 and wide.y <= StatsBar.HEIGHT, "full of big numbers it fits the smallest window (%d x %d)" % [wide.x, wide.y])
	for key: String in StatsBar.NETWORK:
		big.erase(key)
	big.erase("gpu")
	bar.show_numbers(big)
	check(bar._values["gpu"].text == StatsBar.NOT_KNOWN and bar._groups["gpu"].visible and not bar._groups["ping"].visible, "a time the driver will not tell is n/a, and in the menu there is no network part")
	check(StatsBar.color_for("fps", 144.0) == UiKit.PAPER and StatsBar.color_for("fps", 45.0) == UiKit.AMBER and StatsBar.color_for("fps", 25.0) == UiKit.RED, "a frame rate is coloured when it is low")
	check(StatsBar.color_for("ping", 30.0) == UiKit.PAPER and StatsBar.color_for("ping", 120.0) == UiKit.AMBER and StatsBar.color_for("ping", 250.0) == UiKit.RED, "and a ping when it is high")
	var takes := StatsBar.Memory.of(OS.get_name(), OS.get_process_id())
	check(takes > 30.0 and takes < 8000.0, "the system says how much memory this takes: %.0f MB" % takes)
	check(StatsBar.Memory.digits("123.456 K") == 123456.0 and StatsBar.Memory.digits("1,234 K") == 1234.0, "however it writes numbers")
	check(GameClient.missing_share(PackedInt32Array([3, 6, 9, 12])) == 0.0 and is_equal_approx(GameClient.missing_share(PackedInt32Array([3, 6, 12])), 0.25), "one snapshot of four is missing")
	Settings.stats_bar = false
	await process_frame
	check(not bar.visible_now(), "and gone again")
	Settings.stats_bar = was
	bar.queue_free()
	await process_frame


# ------------------------------------------------------------ homes

func test_homes_are_sound() -> void:
	var odd := PackedStringArray()
	var flats := 0
	var garages := 0
	var styles := {}
	Homes.shut_all(_plan)
	for h in _plan.homes:
		flats += int(h.flat)
		garages += int(not h.garage.is_empty())
		if not h.flat:
			styles[h.style] = true
		var called := "%d, %s" % [h.n, h.name]
		if h.price < 3000 or h.price > 250000 or h.name == "" or h.rooms.size() < 18:
			odd.append("%s has %d rooms and costs %d" % [called, h.rooms.size() / 6, h.price])
		if _plan.home_at(h.at(h.bed + Vector3(0, 0.1, 0))) != h or _plan.home_at(h.street) != null:
			odd.append("%s is not where it is" % called)
		if _plan.push_out(h.street.x, h.street.z, 0.35, h.street.y + 0.5, h.street.y + 1.7).distance_to(Vector2(h.street.x, h.street.z)) > 0.05 or _plan.ground(h.street.x, h.street.z, h.street.y + 0.3).y == Island.ROAD:
			odd.append("nobody can stand before %s" % called)
		if h.flat:
			var q := h.at(h.lift)
			if _plan.push_out(q.x, q.z, 0.34, q.y + 0.5, q.y + 1.7).distance_to(Vector2(q.x, q.z)) > 0.05 or absf(_plan.ground(q.x, q.z, q.y + 0.5).x - q.y) > 0.05 and absf(_plan.top_under(q.x, q.z, 0.3, q.y + 0.5) - q.y) > 0.05:
				odd.append("nobody can stand in %s" % called)
			continue
		var s := Vector2(h.sign_at.x, h.sign_at.z)
		if _plan.road_room(s.x, s.y) < 0.5 or absf(_plan.ground(s.x, s.y, h.sign_at.y + 1.0).x - h.sign_at.y) > 0.3 or _plan.push_out(s.x, s.y, 0.2, h.sign_at.y + 0.3, h.sign_at.y + 1.6).distance_to(s) > 0.05:
			odd.append("the sign of %s is in the way" % called)
		# In from outside if the door is open, and not if it is shut.
		for wide_open: bool in [true, false] if h.n % 7 == 0 else [true]:
			Homes.open(_plan, h, Homes.DOOR, wide_open)
			var st := ActorState.new()
			st.pos = h.street + Vector3(0, 0.05, 0)
			st.grounded = true
			var cmd := InputCmd.new()
			cmd.move_y = 127
			for k in 420:
				var q := h.to(st.pos)
				var to := Vector3(h.door.x, 0.0, -h.hz - 0.9) if absf(q.x - h.door.x) > 0.2 and q.z < -h.hz - 0.5 else Vector3(h.door.x, 0.0, -h.hz + 1.0)
				cmd.yaw = h.yaw_of(atan2(-(to.x - q.x), -(to.z - q.z)))
				cmd.quantize()
				FootMotor.step(st, cmd, _plan, DT)
				if h.to(st.pos).z > -h.hz + 0.5:
					break
			if h.holds(st.pos) and h.to(st.pos).z > -h.hz + 0.45 != wide_open:
				odd.append("%s, door %s: they are at %s" % [called, "open" if wide_open else "shut", h.to(st.pos).snappedf(0.1)])
		Homes.open(_plan, h, Homes.DOOR, false)
	check(odd.is_empty(), "%d of %d are not as they should be: %s" % [odd.size(), _plan.homes.size(), "; ".join(odd.slice(0, 12))])
	check(_plan.homes.size() >= 300 and flats >= 50 and garages >= 120 and styles.size() >= 9, "%d homes of %d styles, %d of them apartments, %d with a garage" % [_plan.homes.size(), styles.size(), flats, garages])


## One that somebody can buy, as the test wants it.
func _home(v: Visit, what: Callable) -> Homes.Home:
	for h in _plan.homes:
		if what.call(h):
			v.game.estate.for_sale[h.n] = true
			return h
	return null


func _heard(v: Visit, peer: int, kind: int) -> bool:
	return v.game.transport._delayed.any(func(d: Array) -> bool: return d[1] == peer and d[2][0] == kind)


func test_homes_can_be_bought() -> void:
	var v := _visit()
	var est := v.game.estate
	check(est.for_sale.size() == Estate.STOCK, "%d are for sale" % est.for_sale.size())
	var h := _home(v, func(x: Homes.Home) -> bool: return not x.flat and not x.garage.is_empty())
	v.put(Vector3(h.sign_at.x, h.sign_at.y, h.sign_at.z) + Basis(Vector3.UP, h.sign_at.w) * Vector3(0, 0, -0.8))
	v.p.cash = h.price - 1
	check(est.press(v.p), "at the sign one learns what it costs")
	var m := est.menu(v.p, v.p.at_home)
	check(m.rows[0].code == Estate.BUY and not m.rows[0].on and m.note.contains("garage"), "and that one has too little: %s" % m.note)
	v.game.menus.pick(v.p, Estate.BUY)
	check(v.p.homes.is_empty() and v.p.cash == h.price - 1, "then there is no deal")
	v.p.cash = h.price + 100
	v.game.menus.pick(v.p, Estate.BUY)
	check(v.p.homes.size() == 1 and v.p.cash == 100 and est.is_to(v.p, h.n) == Homes.MINE and not est.for_sale.has(h.n), "with enough there is")
	v.game.menus.pick(v.p, Estate.BUY)
	check(v.p.homes.size() == 1 and v.p.cash == 100, "but only once")
	# In by the front door, which opens by itself, and shuts again.
	var other := _another(v, 12, h.at(Vector3(h.door.x, 0.05, -h.hz - 0.8)))
	v.wait(0.5)
	check(est.is_to(other, h.n) == 0 and not Homes.is_open(_plan, h, Homes.DOOR), "it stays shut for anybody else")
	other.body.st.pos = h.at(Vector3(h.door.x, 0.1, -h.hz + 1.2))
	other.body.pos = other.body.st.pos
	v.wait(0.6)
	check(not h.holds(other.body.pos) and other.body.st.alive, "and whoever got in all the same is outside again: %s" % h.to(other.body.pos).snappedf(0.1))
	other.body.st.pos = h.street + Vector3(40, 0, 0)
	v.put(h.at(Vector3(h.door.x, 0.05, -h.hz - 0.8)))
	v.wait(0.2)
	check(Homes.is_open(_plan, h, Homes.DOOR), "it opens for whoever lives there")
	for k in 40:
		v.step(0, 127, 0, h.yaw_of(PI))
	check(h.holds(v.p.body.pos, -0.3), "and they are in")
	v.put(h.at(h.bed + Vector3(0, 0.05, 0)))
	v.wait(1.5)
	check(not Homes.is_open(_plan, h, Homes.DOOR) and h.holds(v.p.body.pos), "behind them it shuts, and they stay")
	# Rest.
	check(not est.press(v.p), "whoever is well does not go to bed")
	v.p.body.st.health = 20
	v.p.last_hurt = v.game.tick
	est.press(v.p)
	v.wait(0.5)
	check(not v.game.works.busy(v.p), "nobody rests in the middle of a fight")
	v.p.last_hurt = -10000
	v.p.body.st.health = 20
	v.tap(InputCmd.TAKE)
	check(v.game.works.busy(v.p), "but otherwise")
	v.wait(Estate.REST + 0.2)
	check(v.p.body.st.health == ActorState.MAX_HEALTH, "and then is well: %d" % v.p.body.st.health)
	# Somebody is invited.
	v.put(h.at(Vector3(h.door.x, 0.05, -h.hz + 0.8)))
	check(est.press(v.p), "at the door one sees to it")
	v.game.menus.pick(v.p, Estate.GUESTS)
	m = est.menu(v.p, v.p.at_home)
	check(m.rows[0].says == "Friend 12" and m.rows[0].code == Estate.INVITE, "whoever is here can be invited")
	v.game.transport.sim_lag_ms = 1e7
	v.game.menus.pick(v.p, Estate.INVITE)
	check(est.is_to(other, h.n) == Homes.GUEST and _heard(v, 12, Protocol.S_HOMES), "and hears of it")
	v.put(h.street + Vector3(0, 0.05, 30))
	v.wait(1.5)
	other.body.st.pos = h.at(Vector3(h.door.x, 0.05, -h.hz - 0.8))
	v.wait(0.3)
	check(Homes.is_open(_plan, h, Homes.DOOR), "the door opens for them, too")
	v.game.transport.sim_lag_ms = 0.0
	for k in 90:
		other.heat = ServerPlayer.STARS[0] + 5.0
		v.step()
	check(not Homes.is_open(_plan, h, Homes.DOOR), "but not with the police behind them")
	other.heat = 0.0
	other.body.st.pos = h.at(h.bed + Vector3(0, 0.05, 0))
	other.body.pos = other.body.st.pos
	v.wait(1.0)
	check(h.holds(other.body.pos), "inside they may stay")
	v.put(h.at(Vector3(h.door.x, 0.05, -h.hz - 0.8)))
	est.press(v.p)
	v.game.menus.pick(v.p, Estate.GUESTS)
	v.game.menus.pick(v.p, Estate.NO_MORE)
	v.wait(0.6)
	check(est.is_to(other, h.n) == 0 and not h.holds(other.body.pos), "until they are not invited any more")
	# Sold again.
	v.game.menus.pick(v.p, Estate.MAIN)
	v.game.menus.pick(v.p, Estate.SURE)
	check(v.p.homes.size() == 1, "nobody sells by mistake")
	v.game.menus.pick(v.p, Estate.SELL)
	v.game.menus.pick(v.p, Estate.SURE)
	check(v.p.homes.is_empty() and v.p.cash == 100 + roundi(h.price * 0.75 / 100.0) * 100 and est.for_sale.has(h.n), "three quarters come back: %d" % v.p.cash)
	_over(v)


func test_apartments_are_up_the_elevator() -> void:
	var v := _visit()
	var est := v.game.estate
	var h := _home(v, func(x: Homes.Home) -> bool: return x.flat and x.level >= 2)
	var odd := PackedStringArray()
	for x in _plan.homes: # up to each of them and down again
		if not x.flat:
			continue
		est.for_sale[x.n] = true
		v.put(x.street + Vector3(0, 0.05, 0))
		est.press(v.p)
		v.game.menus.pick(v.p, Estate.GO)
		v.wait(0.4)
		var up := v.p.body.pos
		if not x.holds(up, -0.2) or absf(up.y - x.y) > 0.1:
			odd.append("%s: %s" % [x.name, x.to(up).snappedf(0.1)])
			continue
		est.press(v.p)
		v.game.menus.pick(v.p, Estate.GO)
		v.wait(0.4)
		if v.p.body.pos.distance_to(x.street) > 1.0 or v.p.body.st.health < 100:
			odd.append("%s: down they are at %s" % [x.name, v.p.body.pos])
	check(odd.is_empty(), "one gets into each, and out again: %s" % "; ".join(odd))
	v.put(h.street + Vector3(0, 0.05, 0))
	v.p.cash = h.price
	est.press(v.p)
	v.game.menus.pick(v.p, Estate.BUY)
	check(v.p.homes.size() == 1, "one buys it down in the street")
	var friend := _another(v, 12, h.street + Vector3(0.3, 0.05, 0))
	check(not est.press(friend), "there is nothing there for anybody else")
	v.p.homes[0].guests[Estate._key(friend)] = friend.name
	check(est.press(friend) and h.holds(friend.body.pos), "whoever is invited goes straight up")
	v.p.heat = ServerPlayer.STARS[0] + 5.0
	est.press(v.p)
	v.game.menus.pick(v.p, Estate.GO)
	check(not h.holds(v.p.body.pos), "nobody gets away from the police up there")
	_over(v)


func test_garages_at_home_keep_cars() -> void:
	var word := "somebody with a house of their own"
	var v := _visit(false, word)
	var est := v.game.estate
	var h := _home(v, func(x: Homes.Home) -> bool: return not x.garage.is_empty() and x.garage[1] - x.garage[0] > 5.5)
	v.p.cash = h.price
	v.put(h.at(Vector3(h.door.x, 0.05, -h.hz - 0.8)))
	est.press(v.p)
	v.game.menus.pick(v.p, Estate.BUY)
	var out := h.at(Vector3(h.roll.x, h.garage[4], h.garage[2] - 9.0))
	out.y = _plan.ground(out.x, out.z, h.y + 3.0).x
	v.put(out + Vector3(0, 0.1, 0))
	var car := v.game.put_car(CarDB.SKIFF, 9, out, h.yaw_of(PI))
	car.touched = true
	car.tint = 2
	v.game.seat(v.p, car)
	v.wait(0.3)
	check(Homes.is_open(_plan, h, Homes.GARAGE), "the garage opens for its owner's car")
	var mid := h.garage_middle()
	for k in 900:
		var q := h.to(car.pos)
		v.step(InputCmd.JUMP if q.z > mid.z and car.st.vel.length() < 1.0 else 0, 0 if q.z > mid.z - 0.3 else 70 if car.st.vel.length() < 2.6 else 0, 0, h.yaw_of(PI))
		if q.z > mid.z - 0.4 and car.st.vel.length() < 0.05:
			break
	check(h.in_garage(car.pos) and car.health > 99.0, "it is in there: %s" % h.to(car.pos).snappedf(0.1))
	check(v.p.homes[0].cars.is_empty(), "as long as somebody is in it, it is not put away")
	v.tap(InputCmd.USE)
	v.wait(2.5)
	check(v.p.homes[0].cars.size() == 1 and car.kept != null and h.in_garage(v.p.body.pos), "one gets out, and it is kept")
	var stood := car.pos
	v.put(h.street + Vector3(0, 0.05, 0))
	v.wait(1.5)
	check(not Homes.is_open(_plan, h, Homes.GARAGE), "the door shuts behind one")
	# Another one may have it if they can get at it, and it comes back.
	v.put(_plan.clinics[3] + Vector3(0, 0.1, 0))
	v.wait(1.5)
	check(car.gone and v.game.fleet.look(v.p.homes[0].cars[0]) == Fleet.IN, "from far away there is nothing to see")
	v.put(h.street + Vector3(0, 0.05, 0))
	v.wait(1.5)
	var again := v.game.fleet.car_of(v.p.homes[0].cars[0])
	check(again != null and again.pos.distance_to(stood) < 0.3 and again.paint == 9 and again.tint == 2 and absf(angle_difference(again.yaw, car.yaw)) < 0.05, "back home it stands where it stood")
	# A second one beside it, which was in a public garage until now.
	var k := Fleet.Kept.new()
	k.model = CarDB.WREN
	v.p.fleet.append(k)
	var side := -1.45 if h.to(stood).x > mid.x - 0.1 else 1.45
	var wren := v.game.put_car(CarDB.WREN, 3, h.at(Vector3(mid.x + side * (1.0 if absf(h.to(stood).x - mid.x) < 0.6 else 1.0), h.garage[4], h.garage[2] + 2.6)), h.yaw_of(0.0))
	wren.kept = k
	k.state = Fleet.OUT
	k.eid = wren.eid
	v.wait(1.2)
	check(v.p.fleet.is_empty() and v.p.homes[0].cars.has(k), "what comes from a public garage is kept here from then on")
	# From one visit to the next.
	v.p.homes[0].guests["ab".repeat(32)] = "Somebody"
	v.game._on_gone(11)
	check(est.deeds.has(h.n) and not est.for_sale.has(h.n), "it stays theirs while they are away")
	v.game.ledger.save()
	_over(v)
	v = _visit(false, word)
	est = v.game.estate
	check(v.p.homes.size() == 1 and v.p.homes[0].home == h and v.p.homes[0].paid == h.price and v.p.homes[0].guests.size() == 1 and not est.for_sale.has(h.n), "and another day it is there")
	check(v.p.homes[0].cars.size() == 2 and v.p.homes[0].cars[0].model == CarDB.SKIFF and v.p.homes[0].cars[0].tint == 2, "with both cars")
	v.put(h.street + Vector3(0, 0.05, 0))
	v.wait(2.2)
	var back: Array = v.p.homes[0].cars.map(func(c: Fleet.Kept) -> Car: return v.game.fleet.car_of(c))
	check(back[0] != null and back[0].pos.distance_to(stood) < 0.3 and back[1] != null and h.in_garage(back[1].pos), "in the garage again")
	# A wreck costs something.
	v.game._explode(back[0])
	v.p.cash = 9000
	v.put(h.at(Vector3(h.door.x, 0.05, -h.hz - 0.8)))
	v.p.body.st.health = 100
	est.press(v.p)
	v.game.menus.pick(v.p, Estate.GARAGE)
	v.game.menus.pick(v.p, Estate.PAY_FOR)
	check(v.p.cash == 9000 - Fleet.repair(CarDB.SKIFF) and v.p.homes[0].cars[0].state == Fleet.IN, "a wreck is repaired: %d" % v.p.cash)
	v.game.menus.pick(v.p, Estate.LET_GO + 1)
	check(v.p.homes[0].cars.size() == 1, "and one can give a car up")
	# A home that is not on the island any more is paid back.
	var token := v.p.token
	v.game._on_gone(11)
	v.game.ledger._rows[token].homes[0].at[0] += 30
	v.game.ledger._dirty = true
	v.game.ledger.save()
	_over(v)
	v = _visit(false, word)
	check(v.p.homes.is_empty() and v.p.cash >= h.price, "if it had to go, its money is back: %d" % v.p.cash)
	_over(v)


func test_homes_for_sale_change() -> void:
	var v := _visit()
	var est := v.game.estate
	var soon := (est.shifts_at - v.game.tick) / 60.0 / GameServer.RATE
	check(soon > 29.0 and soon < 60.1, "in %.0f minutes" % soon)
	var here := est.for_sale.keys()[0] as int
	v.put(_plan.homes[here].street + Vector3(0, 0.05, 0))
	var shares: Array = []
	for k in 6:
		var was := est.for_sale.duplicate()
		est.shifts_at = v.game.tick
		v.wait(1.1)
		var stays := est.for_sale.keys().filter(func(n: int) -> bool: return was.has(n)).size()
		shares.append(1.0 - stays / float(was.size()))
		check(est.for_sale.size() == Estate.STOCK and est.for_sale.has(here), "as many as before, and not the one somebody looks at")
	check(shares.min() > 0.15 and shares.max() < 0.4, "a part of them is another: %s" % [shares])
	check(est.shifts_at > v.game.tick + 29 * 60 * GameServer.RATE, "and then that lasts again")
	_over(v)


# ------------------------------------------------------------ the Hideout and what stands in it

## Does `stick` of a jump and a second press in the air, and says how high it was, how it lay at the worst, and how it came down.
func _leaps(speed: float, x: int, lean: int, gas: int, again := 0.6) -> Dictionary:
	var c := _on_plain(CarDB.FIRETAIL, speed)
	var cmd := InputCmd.new()
	var out := {"high": 0.0, "least": 1.0, "after": 0.0, "car": c, "tricks": {}}
	for k in 240:
		var t := k * DT
		cmd.buttons = InputCmd.LEAP if t < 0.05 or again > 0.0 and t > again and t < again + 0.05 else 0
		var tells := again > 0.0 and t > again - 0.05 and t < again + 0.1
		cmd.move_x = x if tells else 0
		cmd.lean = lean if tells else 0
		cmd.move_y = gas
		CarMotor.step(c, cmd, _plain, DT)
		c.snap()
		out.high = maxf(out.high, c.pos.y - 5.0)
		out.tricks[c.trick] = true
		if not c.grounded:
			out.least = minf(out.least, (c.rot * Vector3.UP).y)
			out.after = t
	return out


func test_rocket_jets() -> void:
	var sixty := func(model: int, buttons: int) -> float:
		var c := _on_plain(model)
		var cmd := InputCmd.new()
		cmd.move_y = 127
		cmd.buttons = buttons
		for k in 1200:
			CarMotor.step(c, cmd, _plain, DT)
			c.snap()
			if c.vel.length() * 2.23694 >= 60.0:
				return k * DT
		return 20.0
	var top := func(model: int) -> float:
		var c := _on_plain(model, 30.0)
		_drive(c, 40.0, 0.0, 1.0)
		return c.vel.length() * 2.23694
	var bend := func(model: int) -> float: # how hard it turns at 45 mph, in g
		var c := _on_plain(model, 20.0)
		_drive(c, 0.6, 1.0, 0.25)
		var was := c.vel
		_drive(c, 0.5, 1.0, 0.25)
		return absf(was.signed_angle_to(c.vel, Vector3.UP)) / 0.5 * (was.length() + c.vel.length()) * 0.5 / CarMotor.GRAVITY
	var best := [99.0, 0.0, 0.0]
	for m in CarDB.COUNT:
		if m != CarDB.FIRETAIL:
			best = [minf(best[0], sixty.call(m, 0)), maxf(best[1], top.call(m)), maxf(best[2], bend.call(m))]
	var mine := [sixty.call(CarDB.FIRETAIL, 0), top.call(CarDB.FIRETAIL), bend.call(CarDB.FIRETAIL), sixty.call(CarDB.FIRETAIL, InputCmd.SPRINT)]
	check(mine[0] < best[0] * 0.85 and mine[0] < 2.1, "60 mph in %.2f s, the best of all others in %.2f" % [mine[0], best[0]])
	check(mine[3] < 1.1, "and in %.2f with the jets" % mine[3])
	check(mine[1] > best[1] * 1.3, "%.0f mph at the most, the others %.0f" % [mine[1], best[1]])
	check(mine[2] > best[2] * 1.1, "it turns with %.2f g, the best of the others with %.2f" % [mine[2], best[2]])
	# The gas.
	var c := _on_plain(CarDB.FIRETAIL)
	var cmd := InputCmd.new()
	cmd.buttons = InputCmd.SPRINT
	var lasted := 0.0
	for k in 600:
		CarMotor.step(c, cmd, _plain, DT)
		lasted += DT * float(c.boosts)
	check(absf(lasted - JetDrive.LASTS) < 0.1 and c.spent and not c.boosts, "a tank lasts for %.1f s, and then one has to let go" % lasted)
	cmd.buttons = 0
	for k in roundi(JetDrive.FILLS * 60.0) + 10:
		CarMotor.step(c, cmd, _plain, DT)
	check(c.power == 0.0 and not c.spent, "after %.0f s it is full again" % JetDrive.FILLS)
	# A jump, and a flip each way.
	var one := _leaps(0.0, 0, 0, 0, 0.0)
	check((one.car as CarState).pos.y < 5.1 and one.high > 3.0 and one.high < 6.0 and one.least > 0.95 and one.after > 1.4, "it jumps %.1f m high, stays level and is in the air for %.1f s" % [one.high, one.after])
	for way: Array in [[0, 127, 0, JetDrive.AHEAD], [0, -127, 0, JetDrive.BACK], [-127, 0, 0, JetDrive.LEFT], [127, 0, 0, JetDrive.RIGHT], [0, 0, 127, JetDrive.AHEAD], [0, 0, 0, JetDrive.BACK]]:
		for speed: float in [0.0, 30.0]:
			var f := _leaps(speed, way[0], way[1], way[2])
			var car: CarState = f.car
			check(f.tricks.has(way[3]) and f.least < -0.9 and car.grounded and (car.rot * Vector3.UP).y > 0.99 and car.bump < 3.0, "a flip, way %d at %.0f m/s: all the way over (%.2f), and on its wheels again (%.2f)" % [way[3], speed, f.least, (car.rot * Vector3.UP).y])
	# From its roof it gets up by itself.
	c = _on_plain(CarDB.FIRETAIL)
	c.pos.y += 1.0
	c.lie(Quaternion(Vector3(0, 0, 1), PI))
	_drive(c, 2.0)
	check((c.rot * Vector3.UP).y < -0.9, "on its roof")
	cmd.buttons = InputCmd.LEAP
	CarMotor.step(c, cmd, _plain, DT)
	_drive(c, 3.0)
	check(c.grounded and (c.rot * Vector3.UP).y > 0.95, "one jump, and it is on its wheels: %.2f" % (c.rot * Vector3.UP).y)
	# What goes over the wire is all there is to it: whoever goes on from there gets the same.
	c = _on_plain(CarDB.FIRETAIL, 20.0)
	var odd := 0
	for k in 200:
		cmd.buttons = (InputCmd.LEAP if k % 45 < 3 else 0) | (InputCmd.SPRINT if k % 80 > 50 else 0)
		cmd.move_x = 127 if k > 90 else 0
		if k % 7 == 0:
			var w := StreamPeerBuffer.new()
			c.write(w)
			w.seek(0)
			var d := CarState.read(w)
			odd += int(w.get_available_bytes() > 0)
			var e := CarState.new()
			e.copy_from(c)
			for m in 9:
				CarMotor.step(d, cmd, _plain, DT)
				d.snap()
				CarMotor.step(e, cmd, _plain, DT)
				e.snap()
			odd += int(d.differs(e) or d.spin != e.spin or d.held != e.held or d.spent != e.spent)
		CarMotor.step(c, cmd, _plain, DT)
		c.snap()
	check(odd == 0, "%d times it went on in another way" % odd)
	# No other car has any of that.
	c = _on_plain(CarDB.SKIFF)
	cmd = InputCmd.new()
	cmd.buttons = InputCmd.LEAP | InputCmd.SPRINT
	for k in 60:
		CarMotor.step(c, cmd, _plain, DT)
	check(c.vel.length() < 0.2 and c.pos.y < 5.5 and c.power == 0.0, "a Skiff does nothing of the kind")


func test_the_hideout_stands_free() -> void:
	Hideout.open(_plan, false)
	var odd := PackedStringArray()
	for x in range(-7, 8):
		for z in range(-18, 9):
			var p := Hideout.at(Vector3(x, 0, z))
			var g := _plan.ground(p.x, p.z, Hideout.PLACE.y + 0.3)
			if absf(g.x - Hideout.PLACE.y) > 0.16:
				odd.append("at %d, %d it is %.2f m high" % [x, z, g.x - Hideout.PLACE.y])
	for k in _plan.tree_x.size():
		if Hideout.keeps_clear(_plan.tree_x[k], _plan.tree_z[k], 0.5):
			odd.append("a tree at %s" % Hideout.to(Vector3(_plan.tree_x[k], 0, _plan.tree_z[k])).snappedf(0.1))
	check(odd.is_empty(), "; ".join(odd.slice(0, 8)))
	# From the road up to the door, in, and out again.
	var walk := func(from: Vector3, to: Vector3) -> Vector3:
		var st := ActorState.new()
		st.pos = Hideout.at(from)
		st.pos.y = _plan.ground(st.pos.x, st.pos.z, Hideout.PLACE.y + 1.0).x + 0.05
		st.grounded = true
		var cmd := InputCmd.new()
		cmd.move_y = 127
		var goal := Hideout.at(to)
		for k in 600:
			cmd.yaw = atan2(st.pos.x - goal.x, st.pos.z - goal.z)
			cmd.quantize()
			FootMotor.step(st, cmd, _plan, DT)
			if Vector2(st.pos.x - goal.x, st.pos.z - goal.z).length() < 0.3:
				break
		return Hideout.to(st.pos)
	var at: Vector3 = walk.call(Vector3(0.5, 0, -18.5), Vector3(0.5, 0, -4))
	check(at.z < -Hideout.HALF.y and at.z > -Hideout.HALF.y - 0.6, "a shut door stops one: %s" % at.snappedf(0.1))
	Hideout.open(_plan, true)
	at = walk.call(Vector3(1.8, 0, -18.5), Vector3(1.8, 0, 0.0))
	check(at.z > -0.5 and absf(at.y) < 0.1, "an open one does not: %s" % at.snappedf(0.1))
	for way: Vector2 in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0.8, 1), Vector2(-0.8, 1)]:
		at = walk.call(Vector3(way.x * 2.5, 0, 3.5 if way.y > 0.0 else 0.7), Vector3(way.x * 14.0, 0, way.y * 14.0 + (0.0 if way.y > 0.0 else 0.7)))
		if absf(at.x) > Hideout.HALF.x - Hideout.WALL or at.z > Hideout.HALF.y - Hideout.WALL:
			odd.append("out through the wall: %s" % at.snappedf(0.1))
	check(odd.is_empty(), "; ".join(odd))
	# The car fits through its door, and out onto the road.
	var c := CarState.new()
	c.model = CarDB.FIRETAIL
	CarMotor.put(c, _plan, Hideout.at(Hideout.CAR), Hideout.yaw())
	check(Hideout.to(c.pos + c.forward()).z < Hideout.CAR.z - 0.9, "its nose looks at the door")
	var cmd := InputCmd.new()
	var bump := 0.0
	for k in 240:
		cmd.move_y = 60 if c.vel.length() < 6.0 else 0
		CarMotor.step(c, cmd, _plan, DT)
		c.snap()
		bump = maxf(bump, c.bump)
		if Hideout.to(c.pos).z < -Hideout.HALF.y - Hideout.DRIVE:
			break
	check(bump == 0.0 and _plan.ground(c.pos.x, c.pos.z, c.pos.y + 0.5).y == Island.ROAD, "it drives out to the road: %s, bump %.1f" % [Hideout.to(c.pos).snappedf(0.1), bump])
	Hideout.open(_plan, false)


func test_the_secret_garage() -> void:
	var word := "somebody who has done it all"
	var v := _visit(false, word)
	var s := v.game.secret
	var before := Hideout.at(Vector3(0.5, 0.05, -Hideout.HALF.y - 1.4))
	v.put(before)
	v.wait(1.5)
	var n := s.lamps(v.p)
	check(n.x == 0 and n.y >= 18 and not v.p.secret and not Hideout.is_open(_plan), "%d of %d lamps are lit, and it is shut" % [n.x, n.y])
	var car_in := func() -> Car:
		for c in v.game.cars_around(Hideout.PLACE):
			if Hideout.holds(c.pos, 0.5):
				return c
		return null
	check(car_in.call() == null, "nobody has a reason to look for a car yet")
	# All but one, whichever that is.
	var all := v.game.jobs.offers.filter(func(o: Offer) -> bool: return o.group == JobOffer.RACE or o.group == JobOffer.CHALLENGE)
	for o: Offer in all:
		if o.of == 0:
			v.p.medals[o.key] = 1
	v.p.jumps = (1 << 50) - 1
	v.p.bridges = (1 << 50) - 1
	v.wait(1.0)
	check(v.p.secret, "with all of them one has it")
	var o := all.filter(func(q: Offer) -> bool: return q.of == 0)[0] as Offer
	v.p.secret = false
	v.p.medals.erase(o.key)
	v.wait(1.0)
	check(not v.p.secret and s.lamps(v.p) == Vector2i(n.y - 1, n.y), "without %s not" % o.title)
	v.p.medals[o.key] = 1
	v.p.bridges = 0
	v.wait(1.0)
	check(not v.p.secret and s.lamps(v.p) == Vector2i(n.y - 1, n.y), "nor without the bridges")
	v.p.bridges = (1 << 50) - 1
	v.put(_road())
	v.game.transport.sim_lag_ms = 1e7
	v.wait(1.0)
	check(v.p.secret and _heard(v, 11, Protocol.S_SECRET), "the last one does it, and one is told")
	v.game.transport.sim_lag_ms = 0.0
	v.wait(Secret.LATER + 1.0)
	check(s._tell_at.is_empty(), "in so many words, too")
	# The door and the car.
	v.put(Hideout.at(Vector3(6.0, 0.05, -14.0)))
	v.wait(1.2)
	var car: Car = car_in.call()
	check(car != null and car.st.model == CarDB.FIRETAIL and car.st.fuel == 1.0 and not Hideout.is_open(_plan), "there is one behind the door")
	var friend := _another(v, 12, before)
	v.wait(0.6)
	check(not Hideout.is_open(_plan), "it does not open for anybody else")
	friend.body.st.pos = Hideout.at(Vector3(9.0, 0.05, -14.0))
	v.put(before)
	v.wait(0.2)
	check(Hideout.is_open(_plan), "but for whoever has done it all")
	v.p.heat = ServerPlayer.STARS[0] + 5.0
	for k in 120:
		v.p.heat = ServerPlayer.STARS[0] + 5.0
		v.step()
	check(not Hideout.is_open(_plan), "not with the police behind them")
	v.p.heat = 0.0
	v.put(Hideout.at(Vector3(1.9, 0.05, -2.0)))
	v.wait(0.5)
	v.game.seat(v.p, car)
	v.wait(0.5)
	for k in 420:
		v.step(0, 50 if car.st.vel.length() < 5.0 else 0)
		if Hideout.to(car.pos).z < -Hideout.HALF.y - 8.0:
			break
	check(Hideout.to(car.pos).z < -Hideout.HALF.y - 7.5 and car.health > 99.0, "one drives it out: %s, %.0f" % [Hideout.to(car.pos).snappedf(0.1), car.health])
	for k in 240:
		v.step(InputCmd.JUMP if car.st.vel.length() < 1.0 else 0, 60 if car.pos.distance_to(Hideout.PLACE) < 60.0 else 0, 60)
	v.wait(2.5)
	var next: Car = car_in.call()
	check(not Hideout.is_open(_plan) and next != null and next != car, "behind it the door shuts, and another one stands there")
	# It may be kept, but only by those who have it from there.
	check(Secret.bars(v.p, CarDB.FIRETAIL) == "" and Secret.bars(friend, CarDB.FIRETAIL) != "" and Secret.bars(friend, CarDB.SKIFF) == "", "nobody else can keep one")
	# From one visit to the next.
	v.game._on_gone(11)
	v.game.ledger.save()
	_over(v)
	v = _visit(false, word)
	check(v.p.secret, "and another day one still has it")
	_over(v)


## What one sees of it, and that the buttons do what the hints say.
func test_rocket_jets_on_the_screen() -> void:
	var game := GameServer.new()
	_port += 1
	game.port = _port
	game.with_police = false
	game.keeps_ledger = false
	var at := Hideout.at(Vector3(0, 0, -Hideout.HALF.y - 1.5))
	game.start_at = Vector2(at.x, at.z)
	root.add_child(game)
	var pad := Pad.new()
	root.add_child(pad)
	var client := GameClient.new()
	client.address = "127.0.0.1"
	client.port = game.port
	root.add_child(client)
	for k in 600:
		await physics_frame
		if client.in_game and client.offers.size() >= game.jobs.offers.size() and k > 90:
			break
	var p: ServerPlayer = game.players.values()[0]
	p.body.st.pos = Vector3(at.x, Hideout.PLACE.y + 0.05, at.z)
	p.medals[game.jobs.offers.filter(func(o: Offer) -> bool: return o.group == JobOffer.RACE)[0].key] = 2
	game.jobs.show(p, game.jobs.offers)
	await _ticks(60)
	var view := client.hideout
	check(view._shell != null and view._inside != null and view._panels.size() == HideoutView.PANELS and view._burn.size() == game.secret.lamps(p).y, "the garage is there, with %d lamps" % view._burn.size())
	check(client.hud._hint()[0] == "" and client.hud._hint()[1].contains("lamps"), "at its door one reads: %s" % [client.hud._hint()])
	check(view._burn.count(true) == 1, "and %d of them burns" % view._burn.count(true))
	game.secret.unlock(p)
	await _ticks(90)
	check(client.secret and Hideout.is_open(_plan) and view._all and view._burn.count(false) == 0 and view._ajar > 0.3, "then it opens, and all of them are lit")
	# Out with it, and onto a level place.
	var r: Array = _plan.runways[0]
	for q: Array in _plan.runways:
		if maxf(q[3], q[4]) > maxf(r[3], r[4]):
			r = q
	var long: bool = r[3] > r[4]
	var from := Vector3(r[1] - (r[3] * 0.7 if long else 0.0), 0, r[2] - (0.0 if long else r[4] * 0.7))
	from.y = _plan.ground(from.x, from.z).x
	var car := game.put_car(CarDB.FIRETAIL, 0, from, -PI * 0.5 if long else PI)
	car.touched = true
	p.body.st.pos = from + Vector3(2.5, 0.1, 0)
	await _ticks(60)
	game.seat(p, car)
	await _ticks(60)
	client.stat_correction_max = 0.0
	check(client.has_jets() and client.jets._rigs.size() >= 1, "at the wheel of a Firetail")
	_lean(JOY_AXIS_RIGHT_X, 0.5) # so that it speaks of buttons
	await _ticks(2)
	_lean(JOY_AXIS_RIGHT_X, 0.0)
	await _ticks(2)
	check(client.hud._hint() == ["jets", "hold for the rocket jets"] and Pad.key("jets") == "B", "one is told how: %s" % [client.hud._hint()])
	_press(JOY_BUTTON_B)
	await _ticks(50)
	check(client.car.boosts and car.st.boosts and client.car.vel.length() > 8.0 and client.my_car.last.jets & 1 == 1, "B held is the jets: %.1f m/s" % client.car.vel.length())
	check(client.jets._rigs.values().any(func(g: JetView.Rig) -> bool: return g.gas[0].visible), "one sees them, too")
	await _ticks(50)
	_press(JOY_BUTTON_B, false)
	await _ticks(10)
	check(not client.car.boosts and not client.hud.shop_open(), "and let go they are off")
	_lean(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	_press(JOY_BUTTON_A)
	await _ticks(4)
	_press(JOY_BUTTON_A, false)
	await _ticks(20)
	check(not client.car.grounded and client.car.pos.y > from.y + 0.8, "A jumps: %.1f m" % (client.car.pos.y - from.y))
	_lean(JOY_AXIS_LEFT_X, 1.0)
	await _ticks(2)
	_press(JOY_BUTTON_A)
	await _ticks(4)
	_press(JOY_BUTTON_A, false)
	var trick := client.car.trick
	_lean(JOY_AXIS_LEFT_X, 0.0)
	var least := 1.0
	for k in 70:
		await physics_frame
		least = minf(least, (client.car.rot * Vector3.UP).y)
	check(trick == JetDrive.RIGHT and least < -0.8, "and A again turns it over, the way the stick says: %d, %.2f" % [trick, least])
	await _ticks(60)
	check(client.car.grounded and (client.car.rot * Vector3.UP).y > 0.95 and client.stat_correction_max < 6.0, "down on its wheels: %.2f, and here as there (%.2f m)" % [(client.car.rot * Vector3.UP).y, client.stat_correction_max])
	_lean(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	# The same on the keyboard.
	await _ticks(240)
	_hold_key(KEY_SHIFT)
	await _ticks(10)
	check(client.car.boosts, "Shift is the jets")
	_hold_key(KEY_SHIFT, false)
	await _ticks(5)
	_hold_key(KEY_Q)
	await _ticks(20)
	_hold_key(KEY_Q, false)
	check(not client.car.grounded, "and Q jumps")
	await _ticks(120)
	check(["jets", "jets_puff", "motor_electric"].all(func(s: String) -> bool: return Sfx.recorded(s) != null), "all that can be heard")
	client.leave()
	client.queue_free()
	game.queue_free()
	pad.queue_free()
	Hideout.open(_plan, false)
	await process_frame


# ------------------------------------------------------------ versions, and the downloads

func test_version_has_a_fingerprint() -> void:
	var id := BuildInfo.id()
	var mark := BuildInfo.fingerprint()
	check(mark.length() == 8 and mark.is_valid_hex_number() and BuildInfo.fingerprint() == mark, "eight hex digits, the same every time: %s" % mark)
	check(id == "%s-%s" % [ProjectSettings.get_setting("application/config/version"), mark], "behind the version number: %s" % id)
	var files := BuildInfo.files()
	for path: String in ["res://main.gd", "res://shared/sim/car_motor.gd", "res://server/game_server.gd", "res://client/game_client.gd", "res://client/shaders/car.gdshader", "res://world/island.bin", "res://world/homes.bin"]:
		check(files.has(path), "it covers %s" % path)
	for path in files:
		check(not path.begins_with("res://tests/") and not path.begins_with("res://tools/") and not path.begins_with("res://boot/"), "but not %s" % path)
	check(BuildInfo.refusal("0.10.1-3fa91c07", "0.9.4-0badc0de").contains("Yours is older") and BuildInfo.refusal("0.10.1-3fa91c07", "1.0-0badc0de").contains("Yours is newer")
			and BuildInfo.refusal("0.10.1-3fa91c07", "0.10.1-0badc0de").contains("not the same files"), "whoever is turned away reads who is behind")
	check(BuildInfo.tidy("0.1.0-ab12\n[b]x[/b] ") == "0.1.0-ab12bxb" and BuildInfo.tidy("") == "unknown" and BuildInfo.tidy("x".repeat(500)).length() == 40, "a version from a stranger is stripped to plain characters")


func test_only_the_same_version_gets_in() -> void:
	var game := _server()
	check(_greet(game, 21, "Same") != null, "the same version gets in")
	check(_greet(game, 22, "Older", "", "0.1.0-00000000") == null, "another does not")
	check(_greet(game, 23, "Other", "", BuildInfo.version() + "-00000000") == null, "not even with the same number")
	check(_greet(game, 24, "None", "", " ") == null, "or without one")
	game.queue_free()
	await process_frame


# --------------------------------------------------------------- the military base

## Everything one can drive has a row in every table, and a garage that was written down before
## the army came still holds what it held.
func test_every_vehicle_has_its_rows() -> void:
	for table: Array in [CarDB.KIND, CarDB.NAMES, CarDB.ABOUT, CarDB.TOP, CarDB.MASS, CarDB.CENTRE, CarDB.AHEAD, CarDB.HALF_LONG, CarDB.HALF_WIDE, CarDB.HIGH, CarDB.BASE, CarDB.SEATS, CarDB.TOUGH, Fleet.WORTH]:
		check(table.size() == CarDB.ALL, "%d rows for %d" % [table.size(), CarDB.ALL])
	for table: Array in [CarDB.PULL, CarDB.FRONT, CarDB.GRIP, CarDB.TAIL, CarDB.CALM, CarDB.SPRING, CarDB.TRACK]:
		check(table.size() == CarDB.COUNT, "%d rows for %d cars" % [table.size(), CarDB.COUNT])
	var names := {}
	for m in CarDB.ALL:
		names[CarDB.NAMES[m]] = true
		check(Fleet._model(CarDB.NAMES[m]) == m and Fleet.WORTH[m] > 0, "the %s is found by its name" % CarDB.NAMES[m])
	check(names.size() == CarDB.ALL, "and no two are called the same")
	# As 0.30 and before wrote it: by numbers, without the army's.
	for q: Array in [[0, CarDB.PLOVER], [16, CarDB.ARMORED], [17, CarDB.COUNT], [25, AirDB.FIRST - 1], [26, CarDB.FINCH], [32, CarDB.CONDOR], [33, CarDB.MAYFLY], [35, CarDB.BUMBLEBEE]]:
		check(Fleet._model(float(q[0])) == q[1], "number %d was a %s" % [q[0], CarDB.NAMES[q[1]]])
	var p := ServerPlayer.new()
	Fleet.from_row(p, [["Gyrfalcon", 1, 0, 50], ["Nothing like it", 1, 0, 50], [99, 1, 0], [26.0, 2, 0]])
	check(p.fleet.size() == 2 and p.fleet[0].model == CarDB.GYRFALCON and p.fleet[1].model == CarDB.FINCH, "what nobody knows is left out: %d" % p.fleet.size())
	var q2 := ServerPlayer.new()
	Fleet.from_row(q2, JSON.parse_string(JSON.stringify(Fleet.to_row(p))))
	check(q2.fleet.size() == 2 and q2.fleet[0].model == CarDB.GYRFALCON and is_equal_approx(q2.fleet[0].fuel, 0.5), "and it comes back as it was")


## Far from the city and from every beach, on level ground, with a fence that is open at the gate only.
func test_the_base_lies_apart() -> void:
	var beach := INF
	var city := INF
	var mid := Vector2(Fort.middle().x, Fort.middle().z)
	for j in range(0, Island.M, 2):
		for i in range(0, Island.M, 2):
			var use := _plan.use[j * Island.M + i]
			if use in [Island.BEACH, Island.SEA, Island.CITY, Island.PLAZA]:
				var at := Vector2(i + 0.5, j + 0.5) * Island.STEP - Vector2.ONE * Island.HALF
				var off := Garrison.far_off(Vector3(at.x, 0, at.y))
				if use in [Island.BEACH, Island.SEA]:
					beach = minf(beach, off)
				elif at.distance_to(Vector2(2950, -520)) > 1000.0: # that is Fallow, a small town
					city = minf(city, off)
	check(beach > 1400.0 and city > 1000.0, "%.0f m to the sea and %.0f m to the city" % [beach, city])
	var worst := 0.0
	for x in range(int(Fort.FENCE.position.x), int(Fort.FENCE.end.x) + 1, 16):
		for z in range(int(Fort.FENCE.position.y), int(Fort.FENCE.end.y) + 1, 16):
			worst = maxf(worst, absf(_plan.look(x, z).x - Fort.LEVEL))
	check(worst < 0.3, "it is level: %.2f m" % worst)
	# Somebody who walks along outside and tries to get in.
	var open := 0
	var shut := 0
	var f := Fort.FENCE
	for side in 4:
		var long := f.size.x if side < 2 else f.size.y
		for k in range(1, int(long)):
			var at := Vector2(f.position.x + k, f.position.y if side == 0 else f.end.y) if side < 2 else Vector2(f.position.x if side == 2 else f.end.x, f.position.y + k)
			var y := _plan.land_y(at.x, at.y)
			var through := _plan.push_out(at.x, at.y, FootMotor.RADIUS, y + 0.5, y + FootMotor.HEIGHT).distance_to(at) < 0.05
			if side == 3 and absf(at.y - Fort.GATE.y) < Fort.GATE_HALF:
				open += int(through)
			else:
				shut += int(through)
	check(open > 8 and shut == 0, "the gate is open for %d m, the fence nowhere: %d" % [open, shut])
	var into := Vector3(f.position.x + 12.0, Fort.LEVEL + 1.5, 200.0)
	var out := Vector3(f.position.x - 12.0, _plan.land_y(f.position.x - 12.0, 200.0) + 1.5, 200.0)
	check(_plan.clear(out, into), "one sees through it")
	# Nothing stands in something else.
	var all: Array[PackedVector3Array] = []
	for k in _plan.stands.size():
		var s := _plan.stands[k]
		if not Fort.inside(Vector3(s.x, 0, s.y)):
			continue
		var c := CarState.new()
		c.model = AirDB.parks(_plan.stand_kind[k], k)
		check(CarDB.is_army(c.model), "a %s stands at the base" % CarDB.NAMES[c.model])
		if CarDB.is_craft(c.model):
			AirMotor.put(c, _plan, Vector2(s.x, s.y), s.z)
		else:
			CarMotor.put(c, _plan, Vector3(s.x, Fort.LEVEL, s.y), s.z)
		var fwd := c.forward()
		var rings := PackedVector3Array()
		for r in CarMotor.rings(c.model):
			rings.append(Vector3(c.pos.x + fwd.x * r.x - fwd.z * r.y, c.pos.z + fwd.z * r.x + fwd.x * r.y, r.z))
		for other in all:
			for a in rings:
				for b in other:
					if Vector2(a.x, a.y).distance_to(Vector2(b.x, b.y)) < a.z + b.z + 0.2:
						check(false, "stand %d is too close to another one" % k)
		all.append(rings)
	check(all.size() > 25, "%d vehicles have a place there" % all.size())


## They are there when somebody comes near, leave alone who stays outside, and shoot at who goes in.
func test_soldiers_guard_the_base() -> void:
	var v := _visit(true)
	var g := v.game.garrison
	check(g.all.is_empty(), "nobody is there while nobody is near")
	v.put(Vector3(Fort.GATE.x + 40.0, _plan.ground(Fort.GATE.x + 40.0, 214.0).x, 214.0))
	v.wait(0.5)
	check(g.all.size() == Garrison.posts(), "%d soldiers" % g.all.size())
	var heavy := 0
	var high := 0
	var men := {}
	for s in g.all:
		heavy += int(s.weapon in [WeaponDB.MACHINE_GUN, WeaponDB.ROCKET])
		high += int(s.p.pos.y > Fort.LEVEL + Fort.TOWER_HIGH - 0.5)
		check(s.p.role == Person.SOLDIER and Fort.inside(s.p.pos), "one of them is inside, with a %s" % WeaponDB.NAMES[s.weapon])
		var looks := Outfit.of(Person.SOLDIER, s.p.look)
		men[looks.sex] = true
	check(heavy >= 5 and high == Fort.TOWERS.size() and men.size() == 2, "%d with heavy weapons, %d up in the towers, men and women" % [heavy, high])
	var before := {}
	for s in g.all:
		before[s] = s.p.pos
	v.wait(12.0)
	var moved := 0
	for s in g.all:
		moved += int(s.p.pos.distance_to(before[s]) > 5.0)
		if s.does != Garrison.WALKS:
			check(s.p.pos.distance_to(before[s]) < 0.5, "who stands guard stays there")
	check(moved >= 5, "%d walk their rounds" % moved)
	check(not g.alarm() and v.p.body.st.health == 100, "nobody minds who stays outside")
	# In through the gate.
	v.put(Vector3(Fort.GATE.x - 40.0, Fort.LEVEL + 0.1, 200.0))
	var t := 0.0
	while v.p.body.st.health == 100 and t < 15.0:
		v.wait(0.25)
		t += 0.25
	check(g.alarm() and v.p.body.st.health < 100, "whoever goes in is shot at, after %.1f s" % t)
	while v.p.body.st.alive and t < 40.0:
		v.wait(0.25)
		t += 0.25
	check(not v.p.body.st.alive, "until they are dead, %.1f s" % t)
	check(v.p.heat == 0.0, "but the police have nothing to do with it")
	v.wait(0.5)
	check(not g.alarm(), "then it is over")
	# Far off they are gone again.
	v.p.body.st.alive = true
	v.put(Vector3(Fort.GATE.x + Garrison.GOES + 60.0, _plan.ground(Fort.GATE.x + Garrison.GOES + 60.0, 200.0).x, 200.0))
	v.wait(0.5)
	check(g.all.is_empty(), "and they go when nobody is near")
	_over(v)


## Vest and helmet keep most of it off, those who fall are replaced, and no star comes of it.
func test_soldiers_wear_armor() -> void:
	var v := _visit(true)
	var g := v.game.garrison
	v.put(Vector3(Fort.GATE.x + 40.0, _plan.ground(Fort.GATE.x + 40.0, 214.0).x, 214.0))
	v.wait(0.5)
	var s := g.all[0]
	var clerk := Person.new()
	clerk.role = Person.WALKER
	clerk.st.pos = s.p.pos + Vector3(6, 0.0, 3)
	clerk.pos = clerk.st.pos
	v.game.add(clerk)
	var took: Array[int] = []
	for q: Person in [s.p, clerk]:
		v.wait(0.1)
		var from := q.pos + Vector3(3.0, 1.1, 0)
		var was := q.st.health
		v.game.fire(v.p.body, v.p, WeaponDB.CARBINE, from, [(q.pos + Vector3(0, 1.1, 0) - from).normalized()], -1.0, 1.0)
		took.append(was - q.st.health)
	check(took[0] > 0 and took[1] > took[0] * 1.7, "a shot takes %d from a soldier and %d from others" % took)
	check(g.alarm(), "and now all of them know who it was")
	var hot := v.p.heat # that is for the other one
	v.p.protect_until = 1 << 40
	v.game.hurt(s.p, 500, v.p, v.p.body.pos)
	v.wait(0.2)
	check(not s.alive() and v.p.heat <= hot, "one falls, and the police do not come for it")
	check(g._empty.size() == 1, "their post is empty")
	_over(v)


## Somebody on the pavement, and a car that stands across it, or on it.
func test_nobody_walks_through_a_parked_car() -> void:
	var v := _visit()
	var game := v.game
	var crowd := game.crowd
	var rng := RandomNumberGenerator.new()
	rng.seed = 5 if not OS.has_environment("SEED") else int(OS.get_environment("SEED"))
	var least := 1e9
	var slowest := 0.0
	var came := 0
	var all := 0
	for tries in 7:
		var e := -1
		while e < 0 or not crowd.graph.has_pavement(e) or absf(crowd.graph.end_s(e * 4) - crowd.graph.end_s(e * 4 + 2)) < 30.0 or absf(crowd.graph.end_s(e * 4) - crowd.graph.end_s(e * 4 + 2)) > 50.0:
			e = rng.randi() % _plan.edge_a.size()
		var from := e * 4 + rng.randi_range(0, 3)
		v.put(crowd.graph.pavement(e, 0, crowd.graph.end_s(e * 4)) + Vector3(0, 30.0, 0)) # out of their way
		for w in crowd.walkers.duplicate():
			game.remove(w)
		for c: Car in game.loose.duplicate():
			if c != v.p.body.car:
				game.remove(c)
		crowd.walkers.clear()
		var a := crowd.graph.end_s(from)
		var b := crowd.graph.end_s(from ^ 2)
		var mid := crowd.graph.pavement(e, from & 1, lerpf(a, b, 0.5))
		var ahead := crowd.graph.pavement(e, from & 1, lerpf(a, b, 0.55)) - mid
		var car := Car.new()
		car.mode = Car.LOOSE
		car.touched = true
		car.st.model = [CarDB.PLOVER, CarDB.HERON, CarDB.TILLER, CarDB.DRAY][tries % 4]
		CarMotor.put(car.st, _plan, mid, atan2(-ahead.x, -ahead.z) + [0.0, 0.5, PI * 0.5, 2.4][tries / 4 % 4])
		car.pos = car.st.pos
		car.left_at = game.tick
		game.loose.append(car)
		game.add(car)
		var who := crowd.spawn(crowd.graph.corner_pos(from), rng.randi())
		crowd._go(who, from, from ^ 2)
		who.pace = 1.5
		all += 1
		var until := game.tick + int((absf(a - b) / 1.5 + 12.0) * NetConfig.TICK_RATE)
		var was := who.pos
		while game.tick < until and who.to_corner == from ^ 2 and who.from_corner == from:
			v.p.body.st.pos = mid + Vector3(0, 30.0, 0)
			v.p.body.st.vel = Vector3.ZERO
			v.step()
			if who.gone:
				break
			slowest = maxf(slowest, who.pos.distance_to(was))
			was = who.pos
			var box := WayRound.boxes_near(game, who.pos)
			if not box.is_empty():
				var d := Vector2(who.pos.x, who.pos.z) - (box[0][0] as Vector2)
				least = minf(least, maxf(absf(d.dot(box[0][1])) - box[0][3].x, absf(d.dot(box[0][2])) - box[0][3].y))
		came += int(who.to_corner != from ^ 2 and who.from_corner == from ^ 2)
	check(least > 0.2, "they keep %.2f m clear of it" % least)
	check(slowest < 0.35, "and never jump: %.2f m at once at the most" % slowest)
	check(came >= all - 3, "%d of %d get past it, the others turn back" % [came, all])
	_over(v)


## There is a way from the dock and out of the water to each seat of each boat, and off it
## again, and what one sees of it lasts as long as the server says.
func test_ways_aboard_every_boat() -> void:
	var plan := Island.get_it()
	for m in range(CarDB.SPRAT, AirDB.FIRST):
		for row: Array in Boarding.EDGE[m - CraftDB.FIRST]:
			var high := 0.0
			var wide := 0.0
			var ribs := CraftKit.RIBS[m - CraftDB.FIRST]
			for i in range(1, ribs.size()):
				if row[0] >= ribs[i - 1][0] and row[0] <= ribs[i][0]:
					var t: float = (row[0] - ribs[i - 1][0]) / (ribs[i][0] - ribs[i - 1][0])
					high = lerpf(ribs[i - 1][2], ribs[i][2], t)
					wide = lerpf(ribs[i - 1][1], ribs[i][1], t)
			if m != CarDB.SPRAT and m != CarDB.HERRING and wide > 0.0: # those have a footwell and a tube instead
				check(absf(row[2] - high) < 0.04 and row[1] < wide and row[1] > wide - 0.25, "the edge of the %s is where it is drawn: %.2f and %.2f, %.2f and %.2f" % [CarDB.NAMES[m], row[2], high, row[1], wide])
		var cs := CarState.new()
		cs.model = m
		for k in plan.berths.size():
			if plan.berth_long[k] * 0.5 >= minf(CarDB.HALF_LONG[m], 11.0):
				BoatMotor.put(cs, plan, Vector3(plan.berths[k].x, Island.WATER_Y, plan.berths[k].y), plan.berths[k].z)
				if BoatMotor.ashore(cs, plan, 0).y > cs.pos.y:
					break
		var b := Basis(Vector3.UP, cs.yaw)
		for seat in CarDB.SEATS[m]:
			var dock := BoatMotor.ashore(cs, plan, seat)
			check(dock.y > cs.pos.y, "the %s lies at a dock" % CarDB.NAMES[m])
			for where in 3:
				for off in 2:
					var from := dock
					if where > 0: # swims, on either side
						var s := 1.0 if where == 1 else -1.0
						from = cs.pos + b * Vector3((CarDB.HALF_WIDE[m] + 0.7) * s, -FootMotor.FLOAT, Boarding.leaves(m, seat, s) if off else CarDB.HALF_LONG[m] * 0.3)
					var legs := Boarding.off(cs, plan, seat, from) if off else Boarding.way(cs, plan, seat, from)
					var what := "%s, seat %d, %s %s" % [CarDB.NAMES[m], seat, "off it" if off else "aboard", ["at the dock", "on the right", "on the left"][where]]
					var ends := b.transposed() * (from - cs.pos)
					check((legs[-1] if off else legs[0]).at.distance_to(ends) < 0.1, "%s: where they stand or swim" % what)
					var near := (legs[0] if off else legs[-1]).at - CraftDB.seat(m, seat)
					check(Vector2(near.x, near.z).length() < 0.95, "%s: and the seat, %.2f m from it" % [what, Vector2(near.x, near.z).length()])
					for i in range(1, legs.size()):
						var d := legs[i].at - legs[i - 1].at
						var flat := Vector2(d.x, d.z).length()
						match legs[i].how:
							Boarding.WALK: check(absf(d.y) < maxf(flat * 0.35, 0.12) or legs[i].at.y < Boarding.WET, "%s: no wall to walk up, %.2f in %.2f m" % [what, d.y, flat])
							Boarding.STEP, Boarding.RIM: check(absf(d.y) < 0.9 and flat < 1.45, "%s: one step, %.2f up and %.2f far" % [what, d.y, flat])
							Boarding.CLIMB: check(d.y < 2.5 and flat < 1.3, "%s: one climb, %.2f up and %.2f far" % [what, d.y, flat])
							Boarding.DROP: check(d.y < 0.0 and flat < 2.2, "%s: one jump, %.2f down and %.2f far" % [what, d.y, flat])
					var long := Boarding.seconds(legs, m, seat)
					check(long < (9.0 if m == CarDB.MERIDIAN else 5.5) and long > 0.9, "%s: takes %.1f seconds" % [what, long])
					var boat := Remote.new()
					boat.model = m
					boat.cs = cs
					boat.node = MeshInstance3D.new()
					boat.node.transform = Transform3D(b, cs.pos)
					root.add_child(boat.node)
					var moves := BodyMoves.new()
					if off:
						moves.get_out(boat, seat, 1.0, ends, false)
					else:
						var p := BodyMoves.Pose.new()
						p.at = ends + Vector3(0, BodyMoves.HIPS, 0)
						moves.get_in(boat, seat, p, false, false)
					check(absf(moves._times[-1] - long) < 0.02, "%s: and that is how long one sees it, %.2f and %.2f" % [what, moves._times[-1], long])
					var was := Vector3.INF
					var most := 0.0
					var hid := false
					while moves.with_car(0.02, from, cs.yaw, 1.0) and (off or moves._t < moves._times[-1]):
						var hips := moves.place.origin + Vector3(0, moves.hips.y + BodyMoves.HIPS, 0)
						if was != Vector3.INF and not moves.hidden and not hid:
							most = maxf(most, was.distance_to(hips) / 0.02)
						was = hips
						hid = moves.hidden
					check(most < 8.5, "%s: nobody is thrown about, %.1f m/s" % [what, most])
					boat.node.free()


## A bullet to the head kills, one that flies by next to it hits nobody.
func test_shots_to_the_head() -> void:
	var v := _visit()
	var game := v.game
	v.put(Vector3(Fort.GATE.x + 80.0, _plan.ground(Fort.GATE.x + 80.0, 214.0).x, 214.0))
	var shoots := func(role: int, weapon: int, high: float, beside: float) -> int:
		var who := Person.new()
		who.role = role
		who.look = 4
		who.st.pos = v.p.body.pos + Vector3(12, 0, 3)
		who.pos = who.st.pos
		game.add(who)
		v.wait(0.3)
		var to := who.pos + Vector3(0, high * who.tall(), beside)
		var from := to + Vector3(-6.0, 0, 0)
		game.fire(v.p.body, v.p, weapon, from, [Vector3.RIGHT], -1.0, 1.0)
		var left := who.st.health
		game.remove(who)
		return left
	for w: int in [WeaponDB.PISTOL, WeaponDB.SMG, WeaponDB.REVOLVER, WeaponDB.CARBINE, WeaponDB.HUNTING, WeaponDB.MACHINE_GUN]:
		check(shoots.call(Person.WALKER, w, 1.66, 0.0) == 0, "one shot to the head with a %s is enough" % WeaponDB.NAMES[w].to_lower())
	check(shoots.call(Person.WALKER, WeaponDB.PISTOL, 1.2, 0.0) == ActorState.MAX_HEALTH - WeaponDB.DAMAGE[WeaponDB.PISTOL], "to the chest it is not")
	check(shoots.call(Person.WALKER, WeaponDB.PISTOL, 1.66, 0.22) == ActorState.MAX_HEALTH, "and past the ear it hits nobody")
	check(shoots.call(Person.WALKER, WeaponDB.PISTOL, 1.2, 0.22) < ActorState.MAX_HEALTH, "but an arm further down")
	var through: int = shoots.call(Person.SOLDIER, WeaponDB.PISTOL, 1.66, 0.0)
	check(through > 0 and through < 50, "a helmet stops one of them, and not two: %d left" % through)
	# Somebody at the wheel, through the glass beside them.
	var car := _give_car(v, CarDB.HERON)
	var drives := _another(v, 23, _door(car, 0))
	drives.body.car = car
	drives.body.st.car = car.eid
	drives.body.st.seat = 0
	car.riders[0] = drives.body
	v.wait(0.1)
	var s := CarShape.seat_at(CarDB.HERON, 0) + Vector3(0, 0.79, sin(CarShape.lean_of(CarDB.HERON, 0)) * 0.44)
	var head := car.st.pos + car.st.rot * s
	var out := car.st.rot * Vector3.LEFT
	drives.protect_until = 0
	game.fire(v.p.body, v.p, WeaponDB.PISTOL, head + out * 5.0, [-out], -1.0, 1.0)
	check(not drives.body.st.alive, "the same through the window of a car")
	_over(v)


## They do not blow up their own jets to stop a thief, but shoot down what has taken off.
func test_soldiers_spare_their_own() -> void:
	var car := Car.new()
	for q: Array in [[CarDB.GYRFALCON, Fort.LEVEL, true], [CarDB.GYRFALCON, Fort.LEVEL + 20.0, false], [CarDB.PLOVER, Fort.LEVEL, false], [CarDB.DROVER, Fort.LEVEL, true]]:
		car.st.model = q[0]
		car.pos = Vector3(2000, q[1], 250)
		check(Garrison.is_theirs(car) == q[2], "a %s at %.0f m" % [CarDB.NAMES[q[0]], q[1]])
	car.st.model = CarDB.DROVER
	car.pos = Vector3(2500, Fort.LEVEL, 200)
	check(not Garrison.is_theirs(car), "outside the gate it is fair game")
	check(Fort.trespasses(Fort.middle()) and Fort.trespasses(Fort.middle() + Vector3(0, 60, 0)) and not Fort.trespasses(Fort.middle() + Vector3(0, 200, 0)) and not Fort.trespasses(Vector3(Fort.GATE.x + 2.0, Fort.LEVEL, Fort.GATE.y)), "low over it counts, high up does not")
	# Round the headquarters they find a way, and never through the fence.
	var v := _visit()
	var g := v.game.garrison
	for q: Array in [[Vector3(2052, 20, 150), Vector3(2052, 20, 200)], [Vector3(1950, 20, 130), Vector3(2000, 20, 260)], [Vector3(2300, 20, 90), Vector3(2420, 20, 90)]]:
		var way := g.way(q[0], q[1])
		var at := Vector2(q[0].x, q[0].z)
		var bad := 0
		for next: Vector2 in way:
			for k in 20:
				var w := at.lerp(next, k / 19.0)
				var y := _plan.ground(w.x, w.y, 24.0).x
				bad += int(_plan.push_out(w.x, w.y, 0.3, y + 0.5, y + 1.7).distance_to(w) > 0.3)
			at = next
		check(bad == 0 and way.size() > 0 and at.distance_to(Vector2(q[1].x, q[1].z)) < 8.0, "a way of %d corners from %s, in something %d times" % [way.size(), q[0], bad])
	_over(v)


func test_downloads_update_themselves() -> void:
	var starter: Script = load("res://boot/starter.gd")
	check(starter.HOME == Updates.HOME and starter.UPDATE == Updates.UPDATE, "starter and game agree on where versions are and how a server asks for one")
	for id: String in ["0.54.0-3fa91c07", "1.0-00000000", BuildInfo.id(), "", "0.54.0", "0-unstamped", "../0.54.0-3fa91c07", "0.54.0-3fa91c07/..", "0.54.0-3FA91C07", "0.54.0-3fa91c07\n"]:
		check(starter.is_id(id) == Updates.is_id(id), "and on whether '%s' is a version" % id)
	check(Updates.is_id(BuildInfo.id()) and not Updates.is_id("../0.54.0-3fa91c07") and not Updates.is_id("0.54.0-3fa91c07/.."), "which cannot lead anywhere else on the disk")
	var good := {"id": "0.54.0-3fa91c07", "made": 1.0, "starter": 1.0, "size": 10.0, "sha256": "ab".repeat(32)}
	check(starter.check(good) == good and starter.check(null).is_empty() and starter.check([1]).is_empty() and starter.check({}).is_empty(), "it takes what an update.json should be and nothing else")
	for change: Array in [["id", "../x"], ["id", 5.0], ["made", "x"], ["size", 0.0], ["sha256", "zz".repeat(32)], ["sha256", "ab"], ["starter", null]]:
		var bad := good.duplicate()
		bad[change[0]] = change[1]
		check(starter.check(bad).is_empty(), "not with %s = %s" % change)
	var args := Updates.rejoin_args("0.54.0-3fa91c07", "10.0.0.5:27665", PackedStringArray(["--name=Ann", "--connect=other", "--play", "--build=0.53.3-63d31aa5", "--no-update"]), false)
	check(args == PackedStringArray(["--", "--name=Ann", "--build=0.54.0-3fa91c07", "--connect=10.0.0.5:27665"]), "whoever joins a server with another version starts again with that one: %s" % " ".join(args))
	check(not Updates.packaged() and Updates.missing() == "", "a copy from the project's files does none of this")
	# What is in the download and not in new versions.
	var settings: PackedStringArray = []
	for line in FileAccess.get_file_as_string("res://project.godot").replace("\r", "").split("\n"):
		if not line.begins_with("config/version="):
			settings.append(line)
	for line in FileAccess.get_file_as_string("res://.github/workflows/release.yml").replace("\r", "").split("\n"):
		if line.contains("GODOT_VERSION:"):
			settings.append(line.strip_edges())
	var mark := "\n".join(settings).sha256_text().left(8)
	check(starter.SETTINGS == mark, "the starter goes with these project settings and this Godot. If not, see NUMBER and NEEDED in boot/starter.gd, then set SETTINGS to %s" % mark)
	check(starter.NEEDED <= starter.NUMBER, "and is not older than the game needs")


func test_help_lists_every_option() -> void:
	var main: String = FileAccess.get_file_as_string("res://main.gd")
	var serve := main.get_slice("func _serve() -> void:", 1).get_slice("\nfunc ", 0).get_slice("\nstatic func ", 0)
	var help: String = load("res://main.gd").server_help()
	var found := 0
	for hit in RegEx.create_from_string("CmdArgs\\.[a-z_]+\\(\"([a-z-]+)\"").search_all(serve):
		found += 1
		check(help.contains("--" + hit.get_string(1)), "--%s is in the help" % hit.get_string(1))
	check(found > 12, "%d options" % found)


# ------------------------------------------------------------ rivers, shores and beaches

## Every river begins as a thin brook up in the hills, runs downhill all the way, gets wider and
## ends in the sea or in another one.
func test_rivers_run_down_to_the_sea() -> void:
	var up := 0
	var lost := PackedStringArray()
	var thin := 0
	var high := 0
	var long := 0.0
	var many := _plan.river_first.size() - 1
	for n in many:
		var a := _plan.river_first[n]
		var b := _plan.river_first[n + 1] - 1
		for p in range(a, b):
			up += int(_plan.river_y[p + 1] > _plan.river_y[p] + 0.001)
			long += Vector2(_plan.river_x[p + 1] - _plan.river_x[p], _plan.river_z[p + 1] - _plan.river_z[p]).length()
		var end := Vector2(_plan.river_x[b], _plan.river_z[b])
		var joins := _plan.coast_at(end.x, end.y) < 12.0 and _plan.river_y[b] < Island.WATER_Y + 1.0
		for other in many:
			for p in range(_plan.river_first[other], _plan.river_first[other + 1]):
				joins = joins or other != n and Vector2(_plan.river_x[p], _plan.river_z[p]).distance_to(end) < _plan.river_half[p] + 9.0
		if not joins:
			lost.append("%s" % end)
		thin += int(_plan.river_half[a] < 0.8)
		high += int(_plan.river_y[a] > 40.0)
	check(many >= 25 and long > 35000.0, "%d rivers and brooks, %.1f km" % [many, long / 1000.0])
	check(up == 0, "and none runs uphill: %d places" % up)
	check(lost.is_empty(), "each ends in the sea or in another one, but for %s" % ", ".join(lost))
	check(thin >= many - 1 and high >= many / 2, "%d begin as thin brooks, %d of them high up" % [thin, high])


## A road goes over them on a bridge, or they go through a pipe below it, and no house stands in one.
func test_roads_and_houses_make_way_for_rivers() -> void:
	var low := PackedStringArray()
	var bridges := 0
	var piped := 0
	for e in _plan.edge_a.size():
		for q in range(_plan.edge_first[e], _plan.edge_first[e + 1] - 1):
			var a := Vector2(_plan.pt_x[q], _plan.pt_z[q])
			var b := Vector2(_plan.pt_x[q + 1], _plan.pt_z[q + 1])
			var near := {}
			for t: float in [0.0, 0.5, 1.0]:
				var m := a.lerp(b, t)
				for p: int in _plan._rivers.get(Island._square_of(m.x, m.y), PackedInt32Array()):
					near[p] = true
			for p: int in near:
				var x: Variant = Geometry2D.segment_intersects_segment(a, b, Vector2(_plan.river_x[p], _plan.river_z[p]), Vector2(_plan.river_x[p + 1], _plan.river_z[p + 1]))
				if x == null:
					continue
				var at: Vector2 = x
				var over := lerpf(_plan.pt_y[q], _plan.pt_y[q + 1], a.distance_to(at) / maxf(a.distance_to(b), 0.01)) - _plan.river_y[p]
				var pipe := false
				for k in range(0, _plan.pipes.size(), 5):
					pipe = pipe or Vector2(_plan.pipes[k], _plan.pipes[k + 1]).distance_to(at) < 45.0
				bridges += _plan.pt_deck[q]
				piped += int(_plan.pt_deck[q] == 0)
				if over < (1.6 if _plan.pt_deck[q] == 1 else 0.8) or _plan.pt_deck[q] == 0 and not pipe:
					low.append("%.1f m at %s" % [over, at])
	check(bridges >= 40 and piped >= 20 and low.is_empty(), "%d bridges and %d pipes, all high enough: %s" % [bridges, piped, ", ".join(low)])
	var wet := PackedStringArray()
	for p in _plan.river_x.size():
		for o in _plan.cells[Island._cell(_plan.river_x[p], _plan.river_z[p])]:
			if _plan.ob_kind[o] in [Island.OB_RAIL, Island.OB_LEG, Island.OB_WALL, Island.OB_QUAY, Island.OB_BANK, Island.OB_DOCK, Island.OB_CUSHION] or _plan.ob_y0[o] > _plan.river_y[p] + 2.0:
				continue
			var d := Vector2(_plan.river_x[p] - _plan.ob_x[o], _plan.river_z[p] - _plan.ob_z[o])
			if absf(d.x * _plan.ob_c[o] + d.y * _plan.ob_s[o]) < _plan.ob_hx[o] and absf(d.y * _plan.ob_c[o] - d.x * _plan.ob_s[o]) < _plan.ob_hz[o] and _plan.ob_y1[o] > _plan.river_y[p]:
				wet.append("kind %d at %.0f, %.0f" % [_plan.ob_kind[o], _plan.river_x[p], _plan.river_z[p]])
	check(wet.is_empty(), "nothing stands in the water: %s" % ", ".join(wet))
	var drowned := 0
	for t in _plan.tree_x.size():
		drowned += int(_plan.tree_kind[t] != Island.T_BOULDER and _plan.by_river(_plan.tree_x[t], _plan.tree_z[t], 0.3))
	check(drowned == 0, "and no tree: %d" % drowned)


## One wades through a river, slower than on dry land, and a car gets through as well.
func test_one_wades_through_a_river() -> void:
	var at := Vector3.ZERO
	var way := Vector3.ZERO
	for p in range(1, _plan.river_x.size() - 6):
		var q := Vector3(_plan.river_x[p], 0.0, _plan.river_z[p])
		var next := Vector3(_plan.river_x[p + 4], 0.0, _plan.river_z[p + 4])
		q.y = _plan.ground(q.x, q.z).x
		next.y = _plan.ground(next.x, next.z).x
		if _plan.river_half[p] > 3.0 and q.distance_to(next) < 36.0 and q.distance_to(next) > 24.0 and _plan.deep_at(q.x, q.z, q.y) > 0.5 and _plan.deep_at(next.x, next.z, next.y) > 0.5 and _plan.road_room(q.x, q.z) > 6.0:
			at = q
			way = (next - q).normalized()
			break
	check(at != Vector3.ZERO, "there is one deep enough at %s" % at)
	check(_plan.ground(at.x, at.z).y == Island.WATER and absf(_plan.rests_at(at.x, at.z) - at.y - _plan.wades(at.x, at.z, at.y)) < 0.01, "what falls into it floats")
	var st := ActorState.new()
	st.pos = at
	var went := 0.0
	for k in 60 * 2:
		var c := InputCmd.new()
		c.move_y = 127
		c.yaw = atan2(-way.x, -way.z)
		c.quantize()
		var was := st.pos
		FootMotor.step(st, c, _plan, DT)
		if k >= 60:
			went += Vector2(st.pos.x - was.x, st.pos.z - was.z).length()
	check(not st.swims and went > FootMotor.WALK * 0.35 and went < FootMotor.WALK * 0.85, "one walks in it, %.1f m in a second instead of %.1f" % [went, FootMotor.WALK])
	var car := CarState.new()
	car.model = CarDB.HERON
	CarMotor.put(car, _plan, at, atan2(-way.x, -way.z))
	var c := InputCmd.new()
	c.move_y = 127
	c.quantize()
	for k in 60 * 3:
		CarMotor.step(car, c, _plan, DT)
	check(car.pos.distance_to(at) > 8.0 and not car.dead, "and a car drives through it: %.0f m in three seconds" % car.pos.distance_to(at))


## The edge of the sea is a smooth line, drawn in pieces of four metres.
func test_shores_are_smooth() -> void:
	var rough := 0
	var many := 0
	var fine := {}
	for c in _plan.fine_cell:
		fine[c] = true
	for j in range(4, Island.M - 4):
		for i in range(4, Island.M - 4):
			var c := j * Island.M + i
			var wet := 0
			for d: int in [0, 1]:
				for e: int in [0, 1]:
					wet += int(_plan.h[(j + d) * Island.N + i + e] < Island.WATER_Y)
			if wet > 0 and wet < 4:
				many += 1
				rough += int(not fine.has(c))
	check(many > 1500 and rough < many * 0.03, "%d of %d squares at the water are drawn roughly" % [rough, many])
	var sharp := 0
	var steps := 0
	for b: Array in _plan.beaches:
		var line: PackedFloat32Array = b[5]
		for k in range(2, line.size() / 5):
			var p := Vector2(line[k * 5 - 10], line[k * 5 - 9])
			var q := Vector2(line[k * 5 - 5], line[k * 5 - 4])
			var r := Vector2(line[k * 5], line[k * 5 + 1])
			if p.distance_to(q) < 6.0 and q.distance_to(r) < 6.0:
				steps += 1
				sharp += int(absf((q - p).angle_to(r - q)) > deg_to_rad(20.0))
	check(steps > 400 and sharp == 0, "%d corners along %d pieces of beach" % [sharp, steps])


## A public beach has all that belongs to one, and everything is where it should be.
func test_public_beaches() -> void:
	check(_plan.beaches.size() >= 5 and _plan.beaches.size() <= 9, "%d public beaches" % _plan.beaches.size())
	for n in _plan.beaches.size():
		var b: Array = _plan.beaches[n]
		var park := CarPark.of(_plan, b[4])
		check(park != null and park.bays.size() >= 8, "%s has a parking lot: %d places" % [b[0], park.bays.size() if park != null else 0])
		var has := {}
		for o in _plan.ob_kind.size():
			if _plan.ob_kind[o] == Island.OB_BEACH and Vector2(_plan.ob_x[o] - b[1], _plan.ob_z[o] - b[2]).length() < b[3] + 60.0:
				has[_plan.ob_look[o] & 15] = has.get(_plan.ob_look[o] & 15, 0) + 1
		check(has.get(Sands.CABIN, 0) >= 1 and has.get(Sands.RESTROOMS, 0) == 1 and has.get(Sands.SIGN, 0) >= 1 and has.get(Sands.POST, 0) >= 2, "and towers for lifeguards, a net, restrooms and a sign: %s" % has)
		var lies := {}
		var wrong := PackedStringArray()
		for row in Sands.many(_plan):
			var at := Sands.at(_plan, row)
			if Sands.beach_at(_plan, at.x, at.y, 60.0) != n:
				continue
			var what := int(_plan.sands[row * Sands.EACH])
			lies[what] = lies.get(what, 0) + 1
			var g := _plan.ground(at.x, at.y)
			if what == Sands.SWIMMER:
				if g.x > Island.WATER_Y - 1.0:
					wrong.append("a swimmer where it is %.1f m deep" % (Island.WATER_Y - g.x))
			elif what != Sands.GUARD and what != Sands.WADER:
				if g.y == Island.WATER or g.y == Island.ROAD or what != Sands.NET and _plan.in_something(at.x, at.y, 0.25):
					wrong.append("%d at %s" % [what, at])
		check(lies.get(Sands.UMBRELLA, 0) >= 8 and lies.get(Sands.TOWEL, 0) >= 20 and lies.get(Sands.CHAIR, 0) >= 4 and lies.get(Sands.SWIMMER, 0) >= 2 and lies.get(Sands.GUARD, 0) >= 1, "there are umbrellas, towels, chairs, swimmers and lifeguards: %s" % lies)
		check(wrong.is_empty(), "each in its place: %s" % ", ".join(wrong))


## By day people are there, in swimwear, each doing what belongs to where they are.
func test_people_at_the_beach() -> void:
	var v := _visit()
	v.p.protect_until = 1 << 40
	var b: Array = _plan.beaches[0]
	while Day.dark_at(v.game.tick) > 0.0 or Day.dark_at(v.game.tick + 6000) > 0.0:
		v.game.tick += 1800
	var sand := Vector3(b[1], _plan.ground(b[1], b[2]).x, b[2])
	v.put(sand)
	v.wait(2.0)
	var does := {}
	var dressed := true
	for n: int in v.game.bathers.people:
		var p: Person = v.game.bathers.people[n]
		does[p.rest] = does.get(p.rest, 0) + 1
		var o := Outfit.of(p.role, p.look)
		dressed = dressed and (o.above == Outfit.SWIM or p.role == Person.LIFEGUARD) and (o.below == Outfit.BOARD or o.below == Outfit.BARE)
	check(v.game.bathers.people.size() > 40 and does.size() >= 5, "%d people: %s" % [v.game.bathers.people.size(), does])
	check(dressed, "all of them in swimwear")
	var resting: Person = null
	for n: int in v.game.bathers.people:
		var p: Person = v.game.bathers.people[n]
		if p.rest == Protocol.BASKS and _plan.clear(p.pos + Vector3(0, 0.5, 0), p.pos + Vector3(0, 1.5, 0) + Vector3(-sin(p.yaw), 0, -cos(p.yaw)) * 5.0):
			resting = p
			break
	check(resting != null, "somebody lies in the sun")
	# One who lies there is hit where they lie, and not where somebody would stand.
	var eye := resting.pos + Vector3(-sin(resting.yaw), 0.0, -cos(resting.yaw)) * 5.0 + Vector3(0, 1.5, 0)
	var over := Bathers.ray(eye, (resting.pos + Vector3(0, 1.2, 0) - eye).normalized(), resting)
	var on := Bathers.ray(eye, (resting.pos + Vector3(0, 0.15, 0) - eye).normalized(), resting)
	check(over.x > 1e8 and on.x < 6.0, "a bullet goes over them, or hits them at %.1f m" % on.x)
	var before: int = v.game.bathers.people.size()
	var health := resting.st.health
	v.game.fire(v.p.body, v.p, WeaponDB.PISTOL, eye, [(resting.pos + Vector3(0, 0.15, 0) - eye).normalized()], -1.0, 1.0)
	v.game.crowd.scare(eye, 45.0)
	v.wait(1.0)
	check(resting.st.health < health or not resting.st.alive, "it hurts them")
	check(v.game.bathers.people.size() < before - 3 and resting.rest == 0, "and the others run: %d of %d are left" % [v.game.bathers.people.size(), before])
	_over(v)


## Nobody lies in the sun at night, and whoever drives across the sand soon has it for themselves.
func test_the_beach_empties() -> void:
	var v := _visit()
	v.p.protect_until = 1 << 40
	var b: Array = _plan.beaches[1]
	while Day.dark_at(v.game.tick) > 0.0 or Day.dark_at(v.game.tick + 6000) > 0.0:
		v.game.tick += 1800
	v.put(Vector3(b[1], _plan.ground(b[1], b[2]).x, b[2]))
	v.wait(1.5)
	var before: int = v.game.bathers.people.size()
	check(before > 20, "%d people" % before)
	var who: Person = null
	for p: Person in v.game.bathers.people.values():
		if p.rest == Protocol.BASKS or p.rest == Protocol.SITS or p.rest == Protocol.PRONE:
			who = p
			break
	var car := _give_car(v, 1)
	car.st.pos = who.pos + Vector3(9.0, 0.3, 0.0)
	car.st.vel = Vector3(-8.0, 0.0, 0.0)
	car.pos = car.st.pos
	v.game.seat(v.p, car)
	car.st.vel = Vector3(-8.0, 0.0, 0.0)
	v.wait(0.2)
	check(who.rest == 0, "a car comes, and who lies there gets up")
	while Day.dark_at(v.game.tick) < 0.95:
		v.game.tick += 600
	v.wait(4.0)
	check(v.game.bathers.people.is_empty(), "at night nobody is there: %d" % v.game.bathers.people.size())
	_over(v)


## The surf is heard on the sand, and neither in the city nor before a wall.
func test_one_hears_the_water() -> void:
	for file: String in ["surf", "river"]:
		var sound := Sfx.recorded(file) as AudioStreamWAV
		check(sound != null and sound.loop_mode == AudioStreamWAV.LOOP_FORWARD and sound.get_length() > 5.0, "%s goes on and on" % file)
	for b: Array in _plan.beaches:
		var line: PackedFloat32Array = b[5]
		var k := line.size() / 10 * 5
		var at := Vector3(line[k] + line[k + 2] * 20.0, 3.5, line[k + 1] + line[k + 3] * 20.0)
		var near := WaterSounds.surf_near(_plan, at)
		check(near.w > 10.0 and near.w < 30.0 and Vector2(near.x, near.z).distance_to(Vector2(line[k], line[k + 1])) < 8.0, "%s: the waves are %.0f m away, in front of it" % [b[0], near.w])
	check(WaterSounds.surf_near(_plan, Vector3(300, 8, 2600)).w > 1e8, "not in the city")
	var walls := 0
	var loud := 0
	for q in _plan.ob_kind.size():
		if _plan.ob_kind[q] == Island.OB_QUAY and q % 5 == 0:
			walls += 1
			loud += int(WaterSounds.surf_near(_plan, Vector3(_plan.ob_x[q], 3.0, _plan.ob_z[q])).w < 30.0)
	check(walls > 50 and loud < walls / 8, "and rarely at a wall: %d of %d" % [loud, walls])
