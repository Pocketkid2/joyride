extends SceneTree
## Checks the rules of the game and of its network, without a window:
##   godot --headless --path . -s tests/run_tests.gd
##   godot --headless --path . -s tests/run_tests.gd -- --only=police

const DT := NetConfig.TICK_DT

var _failed := 0
var _checks := 0
var _plan: CityPlan
var _graph: RoadGraph
var _port := 28000 + randi() % 1500


func _initialize() -> void:
	Engine.physics_ticks_per_second = NetConfig.TICK_RATE
	_plan = CityPlan.new(1)
	_graph = RoadGraph.new(_plan)
	Ledger.path = "user://test_ledger.json"
	DirAccess.remove_absolute(Ledger.path) # from a run that was cut short
	_all.call_deferred()


func _all() -> void:
	var only := CmdArgs.get_string("only")
	for m in get_method_list():
		var called: String = m.name
		if called.begins_with("test_") and (only == "" or called.contains(only)):
			var before := _failed
			var t := Time.get_ticks_msec()
			await call(called)
			print("%s  %s  (%d ms)" % ["ok    " if _failed == before else "FAILED", called.substr(5).replace("_", " "), Time.get_ticks_msec() - t])
	DirAccess.remove_absolute(Ledger.path)
	print("%d checks, %d failed" % [_checks, _failed])
	quit(1 if _failed > 0 else 0)


func check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		print("        not so: ", what)


# ------------------------------------------------------------ the city

func test_a_seed_makes_one_city() -> void:
	check(CityPlan.new(1).fingerprint() == _plan.fingerprint(), "the same seed gives the same city")
	check(CityPlan.new(2).fingerprint() != _plan.fingerprint(), "another seed gives another")


func test_every_street_leads_everywhere() -> void:
	for sd in [1, 2, 7, 1234]:
		var plan := _plan if sd == 1 else CityPlan.new(sd)
		var graph := _graph if sd == 1 else RoadGraph.new(plan)
		var stuck := 0
		for l in graph.lanes:
			stuck += int(l.next.is_empty())
		check(stuck == 0, "city %d: %d lanes lead nowhere" % [sd, stuck])
		var lost := 0
		for n in CityPlan.LINES * CityPlan.LINES:
			lost += int(graph.route(0, n).is_empty())
		check(lost == 0, "city %d: %d crossings cannot be reached" % [sd, lost])
		check(plan.spots.size() >= 30 and plan.shops.size() >= 3 and plan.clinics.size() >= 2 and plan.stations.size() >= 1, "city %d has all it needs" % sd)
		if plan != _plan:
			graph.forget()


func test_all_places_can_be_walked_to() -> void:
	for list: PackedVector3Array in [_plan.spots, _plan.shops, _plan.clinics, _plan.stations, _plan.quay_spots]:
		for p in list:
			check(_walk_to_road(p), "from %s one gets to a road" % p)


func _walk_to_road(p: Vector3) -> bool:
	var seen := {Vector2i.ZERO: true}
	var edge: Array[Vector2i] = [Vector2i.ZERO]
	var k := 0
	while k < edge.size() and k < 20000:
		var c := edge[k]
		k += 1
		var here := _plan.ground(p.x + c.x * 0.5, p.z + c.y * 0.5)
		if here.y == CityPlan.ROAD:
			return true
		for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n := c + d
			var x := p.x + n.x * 0.5
			var z := p.z + n.y * 0.5
			var g := _plan.ground(x, z)
			if not seen.has(n) and g.y != CityPlan.WATER and absf(g.x - here.x) < 0.6 and _plan.push_out(x, z, 0.34, g.x + 0.5, g.x + 1.78).distance_to(Vector2(x, z)) < 0.05:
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
			check(mid_car.pos == car.pos and mid_car.vel == car.vel and mid_car.yaw == car.yaw, "run %d driving: %s and %s" % [run, car.pos, mid_car.pos])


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
			under += int(st.pos.y < _plan.ground(st.pos.x, st.pos.z).x - 0.8)
	check(inside == 0, "%d ticks inside something" % inside)
	check(under == 0, "%d ticks below the ground" % under)


func test_cars_find_their_way() -> void:
	var late := 0
	for n in 12:
		var from := _graph.lanes[(n * 331 + 17) % _graph.lanes.size()]
		var car := CarState.new()
		car.model = n % CarDB.COUNT
		car.pos = from.pts[2]
		car.yaw = from.heading(8.0)
		var driver := Driver.new(_graph)
		driver.goal = _plan.spots[n * 5]
		var ticks := 0
		while car.pos.distance_to(driver.goal) > 10.0 and ticks < 12000 and not car.dead:
			CarMotor.step(car, driver.drive(car, DT), _plan, DT)
			car.snap()
			ticks += 1
		late += int(ticks >= 12000 or car.dead)
	check(late == 0, "%d of 12 drives did not arrive" % late)


# ------------------------------------------------------------ a server without a network

class Visit:
	## A server and one player in it, who does what a test says.
	var game: GameServer
	var p: ServerPlayer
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


func test_cars_can_be_taken_and_left() -> void:
	var v := _visit()
	v.put(_road())
	var car := _give_car(v)
	v.tap(InputCmd.USE)
	check(v.p.body.car == car and v.p.body.st.seat == 0, "F gets one in")
	var from := car.st.pos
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
	_over(v)


func _road() -> Vector3:
	return _graph.lanes[400].pts[3]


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
	check(v.game.runs.crates.size() >= 7, "there is cargo about")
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
	v.put(v.game.runs.crates[0].pos)
	v.tap(InputCmd.TAKE)
	v.p.cargo_until = v.game.tick
	had = v.p.cash
	v.wait(0.7)
	check(v.p.cargo == null and v.p.cash == had, "too late pays nothing")
	_over(v)


func test_shops() -> void:
	var v := _visit()
	v.p.cash = 1000
	v.put(_plan.spots[0])
	v.game._buy(v.p, 1)
	check(v.p.cash == 1000, "nothing is sold out in the street")
	v.put(_plan.shops[0])
	v.game._buy(v.p, 1)
	check(v.p.cash == 100 and v.p.body.st.owned & (1 << WeaponDB.ROOK) != 0, "a gun for its price")
	v.game._buy(v.p, 2)
	check(v.p.cash == 100 and v.p.body.st.owned & (1 << WeaponDB.BREAKER) == 0, "no money, no gun")
	v.p.body.st.health = 20
	v.game._buy(v.p, 4)
	check(v.p.body.st.health == ActorState.MAX_HEALTH, "bandages help")
	_over(v)


func test_water_ends_a_car() -> void:
	var v := _visit()
	v.put(_road())
	var car := _give_car(v)
	v.tap(InputCmd.USE)
	var sea := Vector3(0, CityPlan.WATER_Y, 900)
	check(_plan.ground(sea.x, sea.z).y == CityPlan.WATER, "there is sea to the south")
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
	check(not v.p.body.st.alive and v.p.cash == 900, "the clinic takes its share")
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
	v.put(Vector3(-600, CityPlan.WATER_Y, 905)) # out at sea nobody looks
	v.wait(16.0)
	check(v.p.level() == 0, "heat goes down out of sight, now %.0f" % v.p.heat)
	_over(v)


func test_crime_needs_a_witness() -> void:
	var v := _visit(true)
	v.put(Vector3(-600, CityPlan.WATER_Y, 905))
	v.game.police.report(v.p, 20.0, v.p.body.pos, 40.0)
	check(v.p.heat == 0.0, "nobody saw it")
	_over(v)


func test_what_one_earns_is_kept() -> void:
	var word := "a word nobody could guess"
	var v := _visit(false, word)
	check(v.p.cash == GameServer.START_CASH, "everybody starts alike")
	v.p.cash = 777
	v.p.body.st.owned |= 1 << WeaponDB.ROOK
	v.game._on_gone(11)
	v.game.ledger.save()
	v.game.queue_free()
	v = _visit(false, word)
	check(v.p.cash == 777 and v.p.body.st.owned & (1 << WeaponDB.ROOK) != 0, "and gets back what they had")
	var other := _greet(v.game, 13, "Thief", "another word entirely")
	check(other.cash == GameServer.START_CASH, "nobody else does")
	check(not FileAccess.get_file_as_string(Ledger.path).contains(word), "the word itself is not in the file")
	v.p.cash = 1234
	v.wait(3.1)
	var row: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Ledger.path))[v.p.token]
	check(int(row.cash) == 1234, "and it is on the disk soon, for a server that is switched off: %d" % row.cash)
	_over(v)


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
		check(seen > 5, "there is something to compare: %d" % seen)
		check(missing <= 1, "%d of %d near by are missing" % [missing, seen + missing])
		check(off < 12.0, "the worst is %.1f m out of date" % off)
		check(client.state.pos.distance_to(p.body.st.pos) < 8.0, "own place agrees")
		check(client.stat_correction_max < 6.0, "no wild corrections: %.2f m" % client.stat_correction_max)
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


func _lean(axis: JoyAxis, how: float) -> void:
	var event := InputEventJoypadMotion.new()
	event.axis = axis
	event.axis_value = how
	Input.parse_input_event(event)


func _ticks(n: int) -> void:
	for k in n:
		await physics_frame


## A whole short visit to the city with nothing but a controller.
func test_controller_plays() -> void:
	var game := GameServer.new()
	_port += 1
	game.port = _port
	game.with_police = false
	game.keeps_ledger = false
	var plan := CityPlan.new(1)
	var spot := 0
	for k in plan.park_pos.size(): # beside the car that is parked nearest to a shop
		if plan.park_pos[k].distance_to(plan.shops[0]) < plan.park_pos[spot].distance_to(plan.shops[0]):
			spot = k
	var yaw := plan.park_yaw[spot]
	game.start_at = Vector2(plan.park_pos[spot].x + 1.7 * cos(yaw), plan.park_pos[spot].z - 1.7 * sin(yaw))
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
	check(client.in_game and not Pad.menu, "in the city")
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

	_press(JOY_BUTTON_Y)
	await _ticks(2)
	_press(JOY_BUTTON_Y, false)
	await _ticks(40)
	check(client.state.car != 0 and client.state.seat == 0, "Y gets in")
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
	_press(JOY_BUTTON_Y)
	await _ticks(2)
	_press(JOY_BUTTON_Y, false)
	await _ticks(40)
	check(client.state.car == 0, "and out again")

	_press(JOY_BUTTON_RIGHT_SHOULDER)
	await _ticks(2)
	_press(JOY_BUTTON_RIGHT_SHOULDER, false)
	await _ticks(20)
	check(client.state.slot == WeaponDB.TERN, "RB takes the next weapon")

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
		var ground := client.plan.ground(there.x, there.z).x
		if absf(ground - here.y) < 0.4 and client.plan.ray(here + Vector3(0, 1.5, 0), way, 16.0) > 15.0:
			other.body.st.pos = Vector3(there.x, ground, there.z)
			other.body.pos = other.body.st.pos
			break
	await _ticks(30)
	var eid := other.body.eid
	client._yaw = toward - deg_to_rad(5.0)
	client._pitch = 0.0
	await _ticks(20)
	check(client.remotes.has(eid) and client._in_sight().has(eid), "the other one is in sight")
	var hits := client.stat_hits
	_lean(JOY_AXIS_TRIGGER_LEFT, 1.0)
	await _ticks(24)
	var off: float = AimHelp.angles(client.cam.global_transform, client.remotes[eid].pos + Vector3(0, 1.15, 0) - client.cam.global_position).length()
	check(off < deg_to_rad(1.5), "raising the gun turned to them: %.1f degrees off" % rad_to_deg(off))
	for k in 3:
		_lean(JOY_AXIS_TRIGGER_RIGHT, 1.0)
		await _ticks(8)
		_lean(JOY_AXIS_TRIGGER_RIGHT, 0.0)
		await _ticks(12)
	_lean(JOY_AXIS_TRIGGER_LEFT, 0.0)
	await _ticks(20)
	check(client.stat_hits - hits >= 1, "and %d of 3 shots hit" % (client.stat_hits - hits))

	client.leave()
	client.queue_free()
	game.queue_free()
	pad.queue_free()
	Pad.active = false
	Pad.menu = true
	await process_frame


# ------------------------------------------------------------ versions, and the downloads

func test_version_has_a_fingerprint() -> void:
	var id := BuildInfo.id()
	var mark := BuildInfo.fingerprint()
	check(mark.length() == 8 and mark.is_valid_hex_number() and BuildInfo.fingerprint() == mark, "eight hex digits, the same every time: %s" % mark)
	check(id == "%s-%s" % [ProjectSettings.get_setting("application/config/version"), mark], "behind the version number: %s" % id)
	var files := BuildInfo.files()
	for path: String in ["res://main.gd", "res://shared/sim/car_motor.gd", "res://server/game_server.gd", "res://client/game_client.gd", "res://client/shaders/car.gdshader"]:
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
