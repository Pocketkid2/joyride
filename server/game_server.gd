class_name GameServer
extends Node
## The island as it really is. Owns every player, car and passer-by, decides what
## happens to them, and tells each client the part of it that is near them.
##
## Two speeds: players and the cars they drive move 60 times a second, by the same
## code the client predicts with. Everything else moves 20 times a second, and not all
## of it in the same tick: traffic first, people in the next one, the police in the
## third, right before a snapshot. So no tick has to carry it all.

const DT := NetConfig.TICK_DT
const RATE := NetConfig.TICK_RATE
const RESPAWN_TICKS := 4 * RATE
const PROTECT_TICKS := 3 * RATE
const START_CASH := 150
const CELL := 32.0
const WATCHED := 340.0 ## metres
const WIDE := 128.0 ## squares for finding what a player can see
const PANE_TICKS := 240 * RATE ## until somebody puts new glass into a window
const WRECK_TICKS := 14 * RATE ## until what is left of a plane is gone, watched or not

## Wounds heal by themselves, but only up to here. For the rest one has to eat, or see to them.
const HEALS_TO := 50

# --- set before the node enters the tree
var port := NetConfig.DEFAULT_PORT
var max_players := NetConfig.MAX_PLAYERS
var per_address := 8
var keeps_ledger := true
var quit_when_empty := false
var print_stats := false
var with_police := true ## off, and without spread, for measuring how shots land
var with_spread := true
var lag_compensation := true
var start_at := Vector2.INF ## instead of the first hospital
var net_lag_ms := 0.0
var net_jitter_ms := 0.0
var net_loss := 0.0

# --- state
var transport: NetTransport
var plan: Island
var graph: RoadGraph
var traffic: Traffic
var crowd: Crowd
var police: Police
var crash: Crash
var harbors: Harbors
var runs: Runs
var fares: Fares
var bathers: Bathers
var hauls: Hauls
var works: Works
var holdups: Holdups
var fleet: Fleet
var refuel: Refuel
var garrison: Garrison
var custody: Custody
var menus: Menus
var paint: PaintJobs
var parcels: Parcels
var jobs: Jobs
var estate: Estate
var secret: Secret
var ledger: Ledger
var tick := 0
var ents := {} ## number -> Ent
var players := {} ## ENet peer -> ServerPlayer
var loose: Array[Car] = [] ## every car that is neither in traffic nor the police's
var _moving: Array[Car] = [] ## those of them that do, this tick
var _stirred: Array[Car] = [] ## and those that may in the next one
var bodies: Array[Person] = [] ## officers who fell; walkers look after their own
var runs_done := 0
var panes := {} ## broken window of a building -> tick when it broke
var _dents := {} ## gate or locked door -> how many bullets have hit it

var _greeting := {} ## peer -> tick by which it has to say hello
var _next_eid := 1
var _rng := RandomNumberGenerator.new()
var _dice := RandomNumberGenerator.new() ## where bullets go, and nothing else
var _wide_cells := {}
var _car_cells := {}
var _person_cells := {}
var _blockers := {}
var _aloft: Array[Car] = [] ## planes and helicopters in the air
var _scratch := StreamPeerBuffer.new()
var _idle := InputCmd.new()
var _usec := 0
var _usec_max := 0
var _ticks := 0
var _stats_at := 0
var _empty_for := 0
var _bytes_seen := 0
var _load := 0.0 ## ms that a tick takes at present
var _busy := {} ## what each part of the tick has cost, for --stats


func _ready() -> void:
	_rng.randomize()
	_dice.randomize()
	plan = Island.get_it()
	plan.mend_all()
	graph = RoadGraph.new(plan)
	harbors = Harbors.new(self)
	traffic = Traffic.new(self)
	crowd = Crowd.new(self)
	crash = Crash.new(self)
	police = Police.new(self)
	runs = Runs.new(self)
	fares = Fares.new(self)
	bathers = Bathers.new(self)
	hauls = Hauls.new(self)
	works = Works.new(self)
	holdups = Holdups.new(self)
	fleet = Fleet.new(self)
	refuel = Refuel.new(self)
	garrison = Garrison.new(self)
	custody = Custody.new(self)
	menus = Menus.new(self)
	paint = PaintJobs.new(self)
	parcels = Parcels.new(self)
	jobs = Jobs.new(self)
	if keeps_ledger:
		ledger = Ledger.new()
	estate = Estate.new(self)
	secret = Secret.new(self)
	transport = NetTransport.new()
	add_child(transport)
	transport.sim_lag_ms = net_lag_ms
	transport.sim_jitter_ms = net_jitter_ms
	transport.sim_loss = net_loss
	transport.peer_connected.connect(_on_peer)
	transport.peer_disconnected.connect(_on_gone)
	transport.packet.connect(_on_packet)
	var err := transport.host(port, max_players)
	if err != OK:
		printerr("Cannot listen on UDP port %d: %s" % [port, error_string(err)])
		get_tree().quit(1)
		return
	print("Joyride server on UDP port %d, up to %d players. %s." % [port, max_players, BuildInfo.text()])


func _exit_tree() -> void:
	graph.forget()
	if ledger:
		for p: ServerPlayer in players.values():
			ledger.store(p)
		ledger.save()


func _physics_process(_delta: float) -> void:
	transport.poll()
	if players.is_empty():
		_nobody_here()
		transport.flush()
		return
	_empty_for = 0
	step()
	transport.flush()


func _nobody_here() -> void:
	if not ents.is_empty():
		for e: Ent in ents.values():
			remove(e)
		runs.clear()
		jobs.clear()
		holdups.clear()
		custody.clear()
		refuel.clear()
		garrison.clear()
		bathers.clear()
		estate.clear()
		secret.clear()
		parcels.falling.clear()
		loose.clear()
		_moving.clear()
		_stirred.clear()
		bodies.clear()
		traffic.step(0.0)
		crowd.step(0.0)
		police.step(0.0)
		_mend_panes(true)
	_empty_for += 1
	if quit_when_empty and _empty_for > 20 * RATE:
		get_tree().quit()


func step() -> void:
	var t0 := Time.get_ticks_usec()
	tick += 1
	for p: ServerPlayer in players.values():
		_run_player(p)
	var t1 := _spent("players", t0)
	police.drive(DT)
	# Hundreds stand parked, and few of them ever do anything: only every third tick all
	# of them are asked, in between those that moved or that something happened to.
	var up: Array[Car] = []
	for car: Car in loose if tick % NetConfig.SNAPSHOT_INTERVAL == 1 else _stirred:
		if car.awake() and not car.gone and car.mode == Car.LOOSE:
			up.append(car)
	_moving = up
	_stirred = up.duplicate()
	for car in _moving:
		if car.riders[0] == null or not car.riders[0].st.alive or car.riders[0].owner == null or car.riders[0].owner.starved > 20:
			var was := car.st.vel
			CarMotor.step(car.st, crash.pedals(car), plan, DT)
			car.st.snap()
			car.late = maxf(car.late - 1.0, 0.0)
			_after_car(car, was)
	_collide_cars()
	_run_over()
	_fly()
	t1 = _spent("cars", t1)
	match tick % NetConfig.SNAPSHOT_INTERVAL:
		1:
			_index()
			Car.dark = Day.dark_at(tick)
			traffic.step(NetConfig.SLOW_DT)
			t1 = _spent("traffic", t1)
		2:
			crowd.step(NetConfig.SLOW_DT)
			bathers.step(NetConfig.SLOW_DT)
			crash.step(NetConfig.SLOW_DT)
			t1 = _spent("crowd", t1)
			# Each player has a turn four times a second, and at once who has only just come.
			var turn := tick / NetConfig.SNAPSHOT_INTERVAL
			var n := 0
			for p: ServerPlayer in players.values():
				if (turn + n) % 5 == 0 or p.near.is_empty():
					traffic.populate(p)
					harbors.populate(p.body.pos)
					crowd.populate(p)
					bathers.populate(p)
				n += 1
			t1 = _spent("populate", t1)
			n = 0
			for p: ServerPlayer in players.values():
				if (turn + n) % 4 == 0 or p.near.is_empty():
					_look_around(p)
				n += 1
			t1 = _spent("look", t1)
		0:
			police.step(NetConfig.SLOW_DT)
			works.step()
			refuel.step(NetConfig.SLOW_DT)
			holdups.step(NetConfig.SLOW_DT)
			custody.step()
			estate.step()
			secret.step()
			parcels.step(NetConfig.SLOW_DT)
			runs.watch()
			jobs.step(NetConfig.SLOW_DT)
			garrison.step(NetConfig.SLOW_DT)
			fares.step(NetConfig.SLOW_DT)
			_burn(NetConfig.SLOW_DT)
			t1 = _spent("police", t1)
			var turn := tick / NetConfig.SNAPSHOT_INTERVAL
			for e: Ent in ents.values():
				if not e.rests(turn):
					e.refresh(tick, _scratch)
			t1 = _spent("pack", t1)
			_send_snapshots()
			t1 = _spent("send", t1)
	_clear_wrecks()
	match tick % 15:
		2:
			traffic.tidy()
		5:
			crowd.tidy()
			bathers.tidy()
		7:
			police.populate(0.25)
		10:
			if tick % 30 == 10:
				runs.step()
	t1 = _spent("tidy", t1)
	if tick % RATE == 0:
		_every_second()
	var used := Time.get_ticks_usec() - t0
	_load = lerpf(_load, used * 0.001, 0.03)
	_usec += used
	_usec_max = maxi(_usec_max, used)
	_ticks += 1
	if print_stats and tick % (5 * RATE) == 0:
		_print_stats()


func _spent(what: String, since: int) -> int:
	var now := Time.get_ticks_usec()
	_busy[what] = _busy.get(what, 0) + now - since
	return now


# ------------------------------------------------------------ entities

func add(e: Ent) -> void:
	while ents.has(_next_eid) or _next_eid == 0:
		_next_eid = (_next_eid + 1) & 0xFFFF
	e.eid = _next_eid
	_next_eid = (_next_eid + 1) & 0xFFFF
	ents[e.eid] = e
	if e is Car:
		(e as Car).gas_up(_rng.randf())
	e.describe()
	e.refresh(tick, _scratch)
	_put_wide(e)


func remove(e: Ent) -> void:
	if e.gone:
		return
	e.gone = true
	ents.erase(e.eid)
	for p: ServerPlayer in players.values():
		if p.knows.erase(e.eid):
			p.going.append(e.eid)
	if e is Car:
		var car: Car = e
		for k in 4:
			if car.riders[k] != null:
				_leave_car(car.riders[k])
		fleet.lost(car)
		car.lost_by = null
		traffic.forget(car)
		loose.erase(car)
		if car.officer != null:
			car.officer.beat = null
			car.officer = null


## A car that was traffic or the police's until now.
func _let_loose(car: Car) -> void:
	loose.append(car)
	_stir(car)


## Something happened to a car that may have stood still.
func _stir(car: Car) -> void:
	if not _stirred.has(car):
		_stirred.append(car)


## A car that stands there as if it had always done so, or a boat, or a plane.
func put_car(model: int, paint: int, at: Vector3, yaw: float) -> Car:
	var car := Car.new()
	car.st.model = model
	car.paint = paint
	match CarDB.KIND[model]:
		CarDB.ROAD:
			CarMotor.put(car.st, plan, at, yaw)
		CarDB.BOAT:
			BoatMotor.put(car.st, plan, Vector3(at.x, Island.WATER_Y, at.z), yaw)
		_:
			AirMotor.put(car.st, plan, Vector2(at.x, at.z), yaw)
	car.pos = car.st.pos
	car.yaw = car.st.yaw
	car.left_at = tick
	loose.append(car)
	add(car)
	return car


## Takes away what stands about there. False if somebody sits in it, or it is theirs.
func make_room(at: Vector3, reach: float) -> bool:
	var there: Array[Car] = []
	for car: Car in loose + police.cars + traffic.cars:
		if not car.gone and absf(car.pos.y - at.y) < 6.0 and CarMotor.off_from(car.st, at) < reach:
			if car.driven() or car.riders != [null, null, null, null] or car.mode != Car.LOOSE or car.kept != null or car.wanted or car.yard >= 0:
				return false
			there.append(car)
	for car in there:
		remove(car)
	return true


## At the wheel of it at once. For whoever it happens to that is a cut, as in put_down.
func seat(p: ServerPlayer, car: Car) -> void:
	var b := p.body
	_leave_car(b)
	car.riders[0] = b
	b.car = car
	b.st.car = car.eid
	b.st.seat = 0
	b.st.busy = 0.0
	b.st.down = 0.0
	b.st.packed = false
	b.st.open = 0.0
	b.st.reload_left = 0.0
	b.st.spawns = (b.st.spawns + 1) & 255
	PlayerSim.ride(b.st, car.st)
	b.pos = b.st.pos
	p.near.clear()
	_stir(car)


func nearest_player(at: Vector3) -> float:
	var best := 1e18
	for p: ServerPlayer in players.values():
		best = minf(best, p.body.pos.distance_squared_to(at))
	return sqrt(best)


## Whether a player could watch something appear there, or vanish. A long way off nobody
## notices.
func in_view(at: Vector3) -> bool:
	at.y += 1.3
	for p: ServerPlayer in players.values():
		var eye := p.body.pos + Vector3(0, 2.6, 0)
		if eye.distance_squared_to(at) < WATCHED * WATCHED and plan.clear(eye, at):
			return true
	return false


func _cell(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x / CELL), floori(p.z / CELL))


func _put_wide(e: Ent) -> void:
	var c := Vector2i(floori(e.pos.x / WIDE), floori(e.pos.z / WIDE))
	if not _wide_cells.has(c):
		_wide_cells[c] = []
	_wide_cells[c].append(e)


## Who is in which square, worked out afresh for every snapshot.
func _index() -> void:
	_wide_cells.clear()
	_car_cells.clear()
	_person_cells.clear()
	_blockers.clear()
	_aloft.clear()
	for car in loose:
		if AirDB.aloft(car.st):
			_aloft.append(car)
	for e: Ent in ents.values():
		_put_wide(e)
		if e.kind == Protocol.CRATE:
			continue
		var c := _cell(e.pos)
		if e.kind == Protocol.CAR:
			if not _car_cells.has(c):
				_car_cells[c] = []
			_car_cells[c].append(e)
			var car: Car = e
			if car.mode == Car.LANE or car.parked and not car.touched and not car.awake():
				continue
		else:
			var who: Person = e
			if who.car != null:
				continue
			if not _person_cells.has(c):
				_person_cells[c] = []
			_person_cells[c].append(e)
			if who.bystander() and who.st.alive and not crowd.on_the_road(who):
				continue
		if not _blockers.has(c):
			_blockers[c] = []
		_blockers[c].append(e)


## How far ahead something stands that is not part of the traffic.
func something_ahead(car: Car, reach: float) -> float:
	var fwd := car.st.forward()
	var c := _cell(car.pos)
	var tip := _cell(car.pos + fwd * reach)
	var best := 1e9
	for cx in range(mini(c.x, tip.x), maxi(c.x, tip.x) + 1):
		for cz in range(mini(c.y, tip.y), maxi(c.y, tip.y) + 1):
			for e: Ent in _blockers.get(Vector2i(cx, cz), []):
				var d := e.pos - car.pos
				var along := d.dot(fwd)
				if along < 0.5 or along > reach or absf(d.y) > 3.0:
					continue
				var aside := d.x * fwd.z - d.z * fwd.x
				if e.kind == Protocol.PERSON: # where they are, and where they will be by then
					var vel := (e as Person).st.vel
					var then := aside + (vel.x * fwd.z - vel.z * fwd.x) * minf(along / maxf(car.speed, 3.0), 2.0)
					if minf(absf(aside), absf(then)) < 1.35 or aside * then < 0.0:
						best = minf(best, along)
				else: # as wide and as long as it is from here
					var there := (e as Car).st.forward()
					var turned := absf(there.x * fwd.z - there.z * fwd.x)
					var straight := absf(there.dot(fwd))
					var m := (e as Car).st.model
					if absf(aside) < 1.1 + turned * CarDB.HALF_LONG[m] + straight * CarDB.HALF_WIDE[m]:
						best = minf(best, along - straight * CarDB.HALF_LONG[m] - turned * CarDB.HALF_WIDE[m])
	return best


func cars_around(at: Vector3) -> Array[Car]:
	var out: Array[Car] = []
	var c := _cell(at)
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			for car: Car in _car_cells.get(c + Vector2i(dx, dz), []):
				if not car.gone:
					out.append(car)
	return out


## The nearest car within reach, or the nearest of those that are not locked.
func car_near(at: Vector3, reach: float, unlocked := false) -> Car:
	var best: Car = null
	var least := reach
	for car in cars_around(at):
		var d := CarMotor.off_from(car.st, at)
		if d < least and not (unlocked and car.locked):
			least = d
			best = car
	return best


# ------------------------------------------------------------ players

func _run_player(p: ServerPlayer) -> void:
	var b := p.body
	if not b.st.alive:
		if tick >= p.respawn_tick:
			_leave_car(b)
			_spawn(p, plan.clinics)
		elif b.car != null: # along with it
			PlayerSim.ride(b.st, b.car.st)
			b.pos = b.st.pos
	var wheel: Car = b.car if b.st.seat == 0 and b.st.alive else null
	if wheel != null:
		wheel.late += 1.0 # and one less with each command
	var cmd := p.take_command()
	if cmd == null:
		return
	_run_command(p, cmd)
	while p.inputs.size() > 2 and p.owed >= 1.0:
		p.owed -= 1.0
		_run_command(p, p.inputs.pop_front())
	p.owed = minf(p.owed + 0.02, 30.0) if p.owed < 3.0 else maxf(p.owed - 0.05, 3.0)


func _run_command(p: ServerPlayer, cmd: InputCmd) -> void:
	var st := p.body.st
	var fresh := cmd.buttons & ~st.held
	var around: Array[CarState] = []
	var those: Array[Car] = []
	if st.car == 0 and st.alive:
		var at := clampf(cmd.render_tick, tick - p.rewind, tick) if lag_compensation else -1.0
		for car in cars_around(st.pos):
			if car.pos.distance_squared_to(st.pos) > 1600.0:
				continue
			var seen := car.as_seen(at)
			if CarMotor.near(seen, st.pos):
				around.append(seen)
				those.append(car)
	var car := p.body.car
	var winds := st.wind
	var was := car.st.vel if car != null else Vector3.ZERO
	var drives := car != null and st.seat == 0 and st.alive
	# Whoever is driven by somebody else sees their car where it was a moment ago.
	var ride: CarState = null
	if car != null and st.seat != 0 and (st.out > 0.0 or cmd.buttons & (InputCmd.AIM | InputCmd.FIRE)):
		ride = car.as_seen(clampf(cmd.render_tick, tick - p.rewind, tick) if lag_compensation else -1.0)
	var shot := PlayerSim.step(st, car.st if car != null else null, cmd, plan, DT, around, ride)
	if car != null:
		car.glass |= st.pierces | (1 << shot.pane if shot != null and shot.pane >= 0 else 0)
	p.last_seq = cmd.seq
	p.last_cmd = cmd
	p.body.pos = st.pos
	p.body.yaw = st.yaw
	if drives:
		car.late -= 1.0
		if car.has_siren(): # there the same key is for that
			if fresh & InputCmd.HORN:
				car.siren = not car.siren
		else:
			car.horn = cmd.buttons & InputCmd.HORN != 0 or tick < car.alarm_until and tick / 24 % 2 == 0
		if fresh & InputCmd.LIGHTS:
			car.lights = Car.OFF if car.lit() else Car.ON
		_after_car(car, was)
		if p.body.car != car: # and that was the end of the drive
			return
	if not st.alive:
		return
	if st.landed > 0.0:
		_lands(p.body)
		if not st.alive:
			return
	if st.bump > 0.0 and tick - p.body.run_over > 30:
		for c in those:
			if c.st == st.bump_by or c._seen == st.bump_by:
				_ran_over(p.body, c, st.bump)
		if not st.alive:
			return
	if st.wind > winds: # everybody else sees them swing their arm at once
		var w := Protocol.writer(Protocol.S_SWING)
		w.put_u16(p.body.eid)
		w.put_u8(st.slot)
		_tell_near(st.pos, NetConfig.SEE_PEOPLE, w.data_array, false, p)
	if st.down > 0.0:
		pass # nobody opens a door, or takes anything, while they lie there
	elif fresh & InputCmd.USE:
		_use(p)
	elif car != null and st.seat != 0 and fresh & InputCmd.JUMP:
		_move_over(p)
	if fresh & InputCmd.TAKE and st.down <= 0.0 and not works.busy(p):
		if not jobs.press(p) and not refuel.press(p) and not menus.press(p) and not holdups.press(p) and p.job == null and not fares.press(p):
			runs.take(p)
	if shot != null:
		_shoot(p, shot, cmd)


## A car has moved by itself for a tick. `was` is how fast it went before that.
func _after_car(car: Car, was: Vector3) -> void:
	car.pos = CarMotor.foot(car.st)
	car.yaw = car.st.yaw
	if car.astray != 0 and not car.st.dead and (car.st.grounded or car.st.bump > 0.0): # that is where nobody flew it to
		_explode(car)
		return
	if car.st.bump > 3.5:
		_tell_bump(car, car.st.bump)
		if CarDB.is_craft(car.st.model):
			# What flies is built light, and does not survive much.
			damage_car(car, (car.st.bump - 3.0) * (1.5 if CarDB.KIND[car.st.model] == CarDB.BOAT else 3.5), null)
			crash.jolt(car, was)
			return
		_crack(car, car.st.bump)
		_through_panes(car)
		damage_car(car, (car.st.bump - 3.0) * 1.5, null)
		crash.jolt(car, was)


func _spawn(p: ServerPlayer, at: PackedVector3Array) -> void:
	var st := p.body.st
	var best := at[0]
	for q in at:
		if q.distance_squared_to(st.pos) < best.distance_squared_to(st.pos):
			best = q
	st.pos = best + Vector3(_rng.randf_range(-1.0, 1.0), 0.1, _rng.randf_range(-1.0, 1.0))
	st.vel = Vector3.ZERO
	st.health = ActorState.MAX_HEALTH
	st.alive = true
	st.car = 0
	st.seat = 0
	st.reload_left = 0.0
	st.wind = 0.0
	st.busy = 0.0
	st.down = 0.0
	st.packed = false
	st.open = 0.0
	st.spawns = (st.spawns + 1) & 255
	p.body.pos = st.pos
	p.heat = 0.0
	p.protect_until = tick + PROTECT_TICKS


## Somewhere else at once, on foot, and moving: up in the sky, for one. For whoever it
## happens to that is a cut, see GameClient.
func put_down(p: ServerPlayer, at: Vector3, vel: Vector3, yaw: float, packed: bool) -> void:
	_leave_car(p.body)
	var st := p.body.st
	st.pos = at
	st.vel = vel
	st.yaw = yaw
	st.grounded = false
	st.swims = false
	st.packed = packed
	st.open = 0.0
	st.busy = 0.0
	st.down = 0.0
	st.reload_left = 0.0
	st.spawns = (st.spawns + 1) & 255
	p.body.pos = at
	p.near.clear()


## A taxi takes them there at once, for money.
func _ride_taxi(p: ServerPlayer, which: int) -> void:
	var stops := TaxiStops.all(plan)
	if which >= stops.size():
		return
	var to := stops[which]
	var why := TaxiStops.bars(p.body.st, to, p.cash, p.level() > 0, p.job != null, hauls.of(p) != null)
	if why == "" and tick - p.last_hurt < TaxiStops.CALM * RATE:
		why = "No taxi comes while somebody is after you."
	if why != "":
		note(p, Protocol.NOTE_BAD, why)
		return
	p.cash -= TaxiStops.price(p.body.st.pos, to)
	works.stop(p)
	put_down(p, to.at + Vector3(_rng.randf_range(-0.5, 0.5), 0.05, _rng.randf_range(-0.5, 0.5)), Vector3.ZERO, to.yaw, false)
	p.body.st.grounded = true


# ------------------------------------------------------------ getting in and out

## How long one is busy with a door, in seconds; what one sees of it is in BodyMoves.
const GET_IN := 1.1
const GET_OUT := 0.8
const DRAG := 0.5
const MOVE_OVER := 0.5
const UNDER := 2.2 ## metres below a plane that one is when one has jumped out, clear of its tail


func _use(p: ServerPlayer) -> void:
	var b := p.body
	if b.st.busy > 0.0:
		return
	if b.car != null:
		if AirDB.aloft(b.car.st):
			_jump_out(p)
			return
		var fast := b.car.st.vel.length()
		if fast < 9.0:
			b.car.left_at = tick
			var from := b.car.st
			var seat_ := b.st.seat
			_leave_car(b)
			b.st.busy = 0.35
			if fast < Boarding.JUMPS:
				b.st.busy = Boarding.seconds(Boarding.off(from, plan, seat_, b.st.pos), from.model, seat_) if CraftDB.is_boat(from.model) else GET_OUT
		return
	var car := car_near(b.st.pos, CarMotor.GET_IN, true)
	if car == null or car.st.dead or car.st.vel.length() > 7.0:
		return
	var seat := car.seat_from(b.st.pos)
	if seat < 0:
		return
	var takes := GET_IN
	if car.mode == Car.POLICE:
		if car.officer == null:
			return # somebody is in it
		car.officer.beat = null
		car.officer = null
		car.mode = Car.LOOSE
		car.target = null
		_let_loose(car)
		police.report(p, 36.0, b.st.pos, 60.0, 2)
	elif car.mode == Car.LANE or car.folk != 0:
		if car.folk >> seat & 1:
			takes += DRAG # they have to be pulled out by that door first
		crash.knock_loose(car)
		crowd.bail_out(car, car.folk >> seat & 1 and seat == 0)
		crowd.scare(car.pos, 14.0)
		police.report(p, 10.0, b.st.pos, 45.0, 1)
	elif not car.touched and car.riders[0] == null:
		if AirDB.is_air(car.st.model):
			police.report(p, 10.0, b.st.pos, 60.0, 1)
		else:
			police.report(p, 6.0, b.st.pos, 30.0, 1)
	if car.slain >> seat & 1:
		crash.haul_out(car, seat)
		takes = GET_IN + DRAG
	if CraftDB.is_boat(car.st.model):
		takes = Boarding.seconds(Boarding.way(car.st, plan, seat, b.st.pos), car.st.model, seat)
	car.touched = true
	custody.takes_car(p, car)
	car.riders[seat] = b
	_stir(car)
	b.car = car
	b.st.car = car.eid
	b.st.seat = seat
	b.st.reload_left = 0.0
	b.st.busy = takes
	PlayerSim.ride(b.st, car.st)
	if p.cargo != null and not CarDB.is_craft(car.st.model): # it goes into the trunk, and has to be taken out of there
		runs.stow(p, car)
		note(p, Protocol.NOTE_PLAIN, "Your case is in %s now. Take it out there when you arrive." % CarDB.trunk(car.st.model))


## From a passenger's seat to the wheel, once nobody sits there.
func _move_over(p: ServerPlayer) -> void:
	var b := p.body
	if b.st.busy > 0.0 or b.car.riders[0] != null or b.car.mode != Car.LOOSE:
		return
	b.car.riders[b.st.seat] = null
	b.car.riders[0] = b
	b.car.astray = 0
	b.st.seat = 0
	b.st.busy = MOVE_OVER
	_stir(b.car)


## Out of a plane or a helicopter in the air: under it, and as fast as it goes. Whoever flew
## it is to blame for what it falls on.
func _jump_out(p: ServerPlayer) -> void:
	var b := p.body
	var car := b.car
	var seat := b.st.seat
	car.left_at = tick
	if seat == 0:
		car.last_hit_by = p
	var vel := car.st.vel
	_leave_car(b)
	if AirMotor.above(car.st, plan) > UNDER + 1.0:
		b.st.pos = AirMotor.hatch(car.st, plan, seat, UNDER)
	b.st.vel = vel
	b.st.yaw = car.yaw
	b.st.busy = 0.0
	b.st.grounded = false
	b.pos = b.st.pos
	b.run_over = tick # not by what they come from


func _leave_car(b: Person) -> void:
	var car := b.car
	if car == null:
		return
	car.riders[b.st.seat] = null
	if b.st.seat == 0:
		car.horn = false
		car.siren = false
		car.lights = Car.AUTO
		if b.owner != null:
			b.owner.drove = car
		if car.kept != null:
			car.kept.fuel = car.st.fuel
	b.car = null
	if AirDB.is_air(car.st.model):
		b.st.pos = AirMotor.outside(car.st, plan, b.st.seat)
		b.st.packed = b.st.alive # there is one for everybody on board
	elif CarDB.is_craft(car.st.model):
		b.st.pos = BoatMotor.ashore(car.st, plan, b.st.seat)
	else:
		b.st.pos = beside(car, 1.0 if b.st.seat % 2 == 1 else -1.0, 0.85 if b.st.seat >= 2 else 0.0)
	if b.st.alive:
		b.st.vel = car.st.vel * 0.4
	b.st.car = 0
	b.st.seat = 0
	b.pos = b.st.pos


## Room to stand next to a car, on the side asked for if there is any, and so far back.
func beside(car: Car, side: float, back := 0.0) -> Vector3:
	var fwd := car.st.forward()
	var right := Vector3(-fwd.z, 0.0, fwd.x)
	var off := CarMotor.half_wide(car.st) + 0.6
	var foot := CarMotor.foot(car.st)
	for d: Vector3 in [right * side * off - fwd * back, right * side * off, right * -side * off, fwd * -(CarDB.HALF_LONG[car.st.model] + 0.6), fwd * (CarDB.HALF_LONG[car.st.model] + 0.6)]:
		var at := foot + d
		if plan.push_out(at.x, at.z, 0.34, foot.y + 0.5, foot.y + 1.7).distance_to(Vector2(at.x, at.z)) < 0.05:
			at.y = maxf(plan.ground(at.x, at.z, foot.y + 0.8).x, foot.y if foot.y < Island.WATER_Y else -1e9)
			return at
	return foot + Vector3(0, 1.6, 0)


# ------------------------------------------------------------ cars against things

func _collide_cars() -> void:
	for a: Car in _moving + police.cars:
		if a.gone:
			continue
		for b in cars_around(a.pos):
			if b == a or b.eid < a.eid and b.mode != Car.LANE and b.awake():
				continue
			if not CarMotor.may_touch(a.st, b.st):
				continue
			var hit := (a.st.vel - b.st.vel).length()
			var to := (b.pos - a.pos).normalized()
			var ran_into := a.st.vel.dot(to) >= -b.st.vel.dot(to) # rather than the other way round
			var fixed := b.mode == Car.LANE and hit < 4.5
			var was_a := a.st.vel
			var was_b := b.st.vel
			var into := CarMotor.collide(a.st, b.st, fixed)
			if into <= 0.0:
				continue
			if into > 4.0:
				crash.knock_loose(b)
			a.pos = a.st.pos
			b.pos = b.st.pos
			_stir(b)
			if into < 2.0:
				continue
			_tell_bump(a, into)
			_crack(a, into)
			_crack(b, into)
			var pa := a.riders[0].owner if a.riders[0] != null else null
			var pb := b.riders[0].owner if b.riders[0] != null else null
			damage_car(a, (into - 1.5) * 1.3, pb)
			damage_car(b, (into - 1.5) * 1.8, pa)
			crash.jolt(a, was_a, null if ran_into else pb)
			crash.jolt(b, was_b, pa if ran_into else null)
			for one: Car in [a, b]:
				if one.astray != 0 and not one.st.dead:
					_explode(one)
			if into > 4.0 and (pa != null or pb != null):
				crowd.scare(a.pos, 12.0)
				var by := pa if ran_into else pb
				if by != null:
					var badge := (b if ran_into else a).mode == Car.POLICE
					police.report(by, 5.0 if badge else 2.0, a.pos, 35.0, 2 if badge else 1)


## Walkers and officers that something runs into. Players see to that themselves, where
## they see the car, see _run_command; only for one who sends nothing it is done here.
func _run_over() -> void:
	for car in _moving:
		if not car.gone and car.st.vel.length_squared() > 1.0:
			_mow(car)
	for car in police.cars:
		if car.st.vel.length_squared() > 30.0:
			_mow(car)


func _mow(car: Car) -> void:
	var speed := car.st.vel.length()
	var fwd := car.st.forward()
	var c := _cell(car.pos)
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			for who: Person in _person_cells.get(c + Vector2i(dx, dz), []):
				if who.gone or not who.st.alive or who.car != null or tick - who.run_over < 40 or who.owner != null and who.owner.starved < 10:
					continue
				var d := who.st.pos - car.st.pos
				if absf(d.y) > 1.6 or absf(d.dot(fwd)) > CarDB.HALF_LONG[car.st.model] + 0.35 or absf(d.x * fwd.z - d.z * fwd.x) > CarDB.HALF_WIDE[car.st.model] + 0.3:
					continue
				if car.mode == Car.POLICE and who.role == Person.OFFICER:
					continue
				if speed > CarMotor.KNOCK:
					_ran_over(who, car, speed)
				elif who.strolls(): # one that creeps up makes them step aside
					var side := d.x * fwd.z - d.z * fwd.x
					who.way = Person.AWAY
					who.a = Vector3(fwd.z, 0.0, -fwd.x) * (1.0 if side > 0.0 else -1.0)
					who.scared = maxf(who.scared, 1.6)
					who.scare_from = car.pos


## What it does to somebody on foot whom a car hits at that speed, of 100. In a street where
## one drives slowly they get up again, at 45 mph hardly anybody does. Players stand more.
static func harm_on_foot(how: float, plays: bool) -> float:
	return pow(how / (30.0 if plays else 20.0), 1.5) * 100.0


## `how` is how fast it came at them.
func _ran_over(who: Person, car: Car, how: float) -> void:
	var by := car.riders[0].owner if car.riders[0] != null else null
	who.run_over = tick
	crowd.scare(car.pos, 25.0)
	if by != null and by.body != who and who.role != Person.PLAYER:
		police.report(by, 3.0, car.pos, 45.0, 3)
	var w := Protocol.writer(Protocol.S_THUMP)
	w.put_u16(who.eid)
	w.put_u16(car.eid)
	w.put_u8(clampi(int(how * 8.0), 1, 255))
	_tell_near(who.pos, NetConfig.SEE_PEOPLE, w.data_array, true)
	# Off the ground, and over the hood if that is what comes.
	who.shove(tick, car.st.vel * 0.9 + Vector3(0, 2.0 + minf(how, 25.0) * 0.12, 0), 0.3)
	hurt(who, harm_on_foot(how, who.role == Person.PLAYER), by, car.pos)
	if who.st.alive and (how > CarMotor.TOPPLE or who.role != Person.PLAYER):
		if who.role != Person.PLAYER or who.st.down <= 0.0: # a player's own step has seen to it
			who.st.vel = who.shoved
			CarMotor.fall_over(who.st)
		_tell_fall(who)


## One more tick of somebody of ours who lies there. True once they stand again.
func tumble(who: Person, dt: float) -> bool:
	PlayerSim.step(who.st, null, InputCmd.new(), plan, dt)
	who.pos = who.st.pos
	if who.st.landed > 0.0:
		_lands(who)
	return who.st.down <= 0.0


## Somebody has come down: off a wall, a roof or out of the sky.
func _lands(who: Person) -> void:
	var st := who.st
	var harm := FootMotor.harm_of(st.landed, st.swims)
	if harm > 0.0:
		who.fell = tick
		hurt(who, harm, null, who.pos)
	if st.alive and st.landed > FootMotor.TUMBLES and st.down > 0.0:
		_tell_fall(who)
	if who.owner != null and who.owner.job != null:
		who.owner.job.lands(who.owner, st.landed, st.swims)


## Which way somebody falls is worked out where one sees it, from what hit them last.
func _tell_fall(who: Person) -> void:
	var w := Protocol.writer(Protocol.S_FALL)
	w.put_u16(who.eid)
	var push := who.shoved if tick - who.shoved_at < 3 else Vector3.ZERO
	Protocol.put_dir(w, (push / 40.0).limit_length(1.0))
	w.put_u8(clampi(int(who.shoved_high * 254.0), 0, 254) if who.shoved_high < Person.THROWN else Protocol.THROWN)
	_tell_near(who.pos, NetConfig.SEE_PEOPLE + 30.0, w.data_array, true)


## A hard knock costs a car some of its windows.
func _crack(car: Car, how: float) -> void:
	if CarDB.is_craft(car.st.model):
		return
	if how > 8.0:
		car.glass |= 1 << _rng.randi() % CarGlass.MOST
	if how > 14.0:
		car.glass |= 1 | 1 << _rng.randi() % CarGlass.MOST


func damage_car(car: Car, amount: float, by: ServerPlayer) -> void:
	if car.st.dead or amount <= 0.0:
		return
	car.health -= amount * CarDB.TOUGH[car.st.model] * car.armor
	if by != null:
		car.last_hit_by = by
	if car.health <= 0.0:
		_explode(car)


func _explode(car: Car) -> void:
	car.health = 0.0
	car.st.dead = true
	car.glass = 255
	car.left_at = tick
	var by := car.last_hit_by
	crash.knock_loose(car)
	if car.mode == Car.POLICE:
		police.lose(car)
		if by != null:
			police.report(by, 22.0, car.pos, 120.0, 4)
	var at := car.pos + Vector3(0, 0.8, 0)
	for rider in car.riders.duplicate():
		if rider != null:
			_leave_car(rider)
			rider.shove(tick, Vector3(_rng.randf_range(-3, 3), 6.0, _rng.randf_range(-3, 3)), 1.0)
			hurt(rider, 500.0, by, at)
	crash.burst(car, by)
	if AirDB.is_air(car.st.model): # it goes to pieces, and those do not fly on
		car.st.vel *= 0.5
		car.st.turn += Vector3(_rng.randf_range(-1.2, 1.2), _rng.randf_range(-0.8, 0.8), _rng.randf_range(-1.2, 1.2))
	_blast(at, Flyer.CAR if not AirDB.is_air(car.st.model) else Flyer.PLANE, 0, by, car)
	if CarDB.HALF_LONG[car.st.model] > 9.0: # one that large goes up in more places than one
		for end: float in [-0.5, 0.5]:
			_blast(at + Basis(car.st.rot).z * CarDB.HALF_LONG[car.st.model] * end, Flyer.CAR, 0, by, car)


## Something goes off: a car, a grenade or a rocket. Walls keep most of it out.
func _blast(at: Vector3, size: int, num: int, by: ServerPlayer, but: Car = null) -> void:
	var w := Protocol.writer(Protocol.S_BOOM)
	Protocol.put_v3(w, at)
	w.put_u8(size)
	w.put_u16(num)
	_tell_near(at, 600.0 if size != Flyer.PLANE else NetConfig.SEE_ALOFT, w.data_array, true)
	crowd.scare(at, 70.0)
	_break_panes(plan.panes_near(at, 13.0 if size != Flyer.SMALL else 9.0))
	var from := at + Vector3(0, 0.35, 0)
	for e: Ent in ents.values():
		var to := e.pos + Vector3(0, 0.9, 0)
		var d := minf(e.pos.distance_to(at), to.distance_to(at))
		if d > Flyer.REACH[size] or e == but or e.gone:
			continue
		var share := 1.0 - d / Flyer.REACH[size]
		if not plan.clear(from, to):
			share *= 0.25
		var push := (to - at + Vector3(0, 0.4, 0)).normalized()
		if e is Person and (e as Person).car == null:
			var who: Person = e
			if who.st.alive:
				who.shove(tick, push * (3.0 + 11.0 * share) + Vector3(0, 2.5, 0), 0.9)
				hurt(who, Flyer.HARM[size] * share * (1.0 if who.role != Person.SOLDIER else Garrison.BLAST), by, at)
				if who.st.alive and share > 0.3 and not who.gets_out(tick):
					who.st.vel += push * 10.0 * share + Vector3(0, 1.0 + 3.0 * share, 0)
					CarMotor.fall_over(who.st)
					_tell_fall(who)
		elif e is Car:
			var car: Car = e
			if share > 0.2:
				crash.knock_loose(car)
			if car.mode == Car.LOOSE and share > 0.1:
				var light := share / sqrt(CarDB.MASS[car.st.model])
				car.st.vel += push * 9.0 * light + Vector3(0, 4.5 * light, 0)
				car.st.turn += Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1), _rng.randf_range(-1, 1)) * 3.0 * light
				car.st.grounded = false
				_stir(car)
			damage_car(car, Flyer.HARM_CARS[size] * share, by)


## Cars that are nearly done for burn, and what has sunk is lost.
func _burn(dt: float) -> void:
	for car: Car in loose.duplicate():
		if car.st.dead:
			if car.health > 0.0: # drowned: out one goes
				car.health = 0.0
				car.left_at = tick
				for rider in car.riders.duplicate():
					if rider != null:
						_leave_car(rider)
						rider.st.pos.y = Island.WATER_Y - FootMotor.FLOAT
				crash.sink(car)
		elif car.health < 25.0:
			damage_car(car, 3.5 * dt / CarDB.TOUGH[car.st.model], null)


## Takes away what nobody needs any more. A fifteenth of the cars in each tick.
func _clear_wrecks() -> void:
	for k in range(loose.size() - 1 - tick % 15, -1, -15):
		if k >= loose.size():
			continue # more than one of them went
		var car := loose[k]
		if car.riders != [null, null, null, null] or car.wanted and not car.st.dead or not car.st.dead and runs.holds(car):
			continue
		var far := nearest_player(car.pos)
		var since := tick - car.left_at
		if AirDB.is_air(car.st.model):
			if car.st.dead: # nothing of it stays, even if somebody watches
				if since > WRECK_TICKS and (car.st.vel.length_squared() < 4.0 or since > 2 * WRECK_TICKS):
					remove(car)
				continue
			if car.astray != 0: # it is on its way down
				if far > NetConfig.SEE_ALOFT + NetConfig.HYSTERESIS:
					remove(car)
				continue
		if car.yard >= 0:
			if tick > car.yard_until and far > 60.0:
				remove(car)
		elif car.kept != null and not car.st.dead: # one's own waits longer than what one has picked up somewhere
			if far > NetConfig.SEE_CARS and not (CarDB.is_craft(car.st.model) and far < NetConfig.SEE_CRAFT):
				remove(car)
		elif car.parked and not car.touched and not car.st.dead:
			if far > (Traffic.PARKED_NEAR if car.berth < 0 else NetConfig.SEE_CRAFT) + 45.0:
				remove(car)
		elif far > NetConfig.SEE_CARS and not (AirDB.is_air(car.st.model) and far < NetConfig.SEE_CRAFT) or (far > 60.0 and since > (60 if not AirDB.is_air(car.st.model) else 300) * RATE or car.st.dead and since > 40 * RATE) and not in_view(car.pos):
			remove(car)
	for k in range(bodies.size() - 1, -1, -1):
		if tick - bodies[k].dead_since > Crowd.LIE_TICKS:
			remove(bodies[k])
			bodies.remove_at(k)


# ------------------------------------------------------------ shots and wounds

func _shoot(p: ServerPlayer, shot: PlayerSim.Shot, cmd: InputCmd) -> void:
	var b := p.body
	b.fired_until = tick + 20
	var w := shot.weapon
	var from := shot.from
	if WeaponDB.HOW[w] >= WeaponDB.THROWN:
		_let_fly(b, shot)
		if w == WeaponDB.ROCKET:
			garrison.shots(p)
			crowd.scare(b.pos, 45.0)
			police.report(p, 6.0, b.pos, 90.0, 3)
		return
	var ahead := Vector3.FORWARD.rotated(Vector3.RIGHT, shot.pitch).rotated(Vector3.UP, shot.yaw)
	var spread := (WeaponDB.SPREAD[w] * (1.0 if shot.aimed else 2.0) + (0.02 if b.car != null else 0.0)) * (1.0 if with_spread else 0.0)
	var dirs: Array = []
	for k in WeaponDB.PELLETS[w]:
		dirs.append((ahead + Vector3(_dice.randfn(0, spread), _dice.randfn(0, spread), _dice.randfn(0, spread)) * 0.6).normalized())
	# What they saw, but no further back than their connection explains.
	var at := clampf(cmd.render_tick, tick - p.rewind, tick) if lag_compensation else -1.0
	fire(b, p, w, from, dirs, at, 1.0)
	if WeaponDB.HOW[w] != WeaponDB.BLOW:
		garrison.shots(p)
		crowd.scare(b.pos, 45.0)
		police.report(p, 1.0, b.pos, 60.0, 1)


## Grenades and rockets, which take their time.
var flyers: Array[Flyer] = []
var _next_flyer := 1


func _let_fly(b: Person, shot: PlayerSim.Shot) -> void:
	var f := Flyer.start(shot.weapon, shot.from, shot.yaw, shot.pitch, b.st.vel, plan, shot.in_car)
	f.num = _next_flyer
	_next_flyer = _next_flyer % 60000 + 1
	f.who = b.eid
	flyers.append(f)
	_tell_flyer(f)


func _tell_flyer(f: Flyer) -> void:
	var w := Protocol.writer(Protocol.S_FLY)
	f.write(w)
	_tell_near(f.pos, 500.0, w.data_array, true)


func _fly() -> void:
	for f: Flyer in flyers.duplicate():
		var ends := f.step(plan, DT)
		var way := f.pos - f.past
		var far := way.length()
		if far > 0.001:
			_break_panes(PackedInt32Array(plan.panes_on(f.past, way / far, far).map(func(q: Array) -> int: return q[0])))
			ends = _meets(f, way / far, far) or ends
		if not ends:
			continue
		flyers.erase(f)
		var by: ServerPlayer = null
		for p: ServerPlayer in players.values():
			if p.body.eid == f.who:
				by = p
		if by != null:
			police.report(by, 10.0, f.pos, 120.0, 3)
		_blast(f.pos, Flyer.SMALL if f.weapon == WeaponDB.GRENADE else Flyer.ROCKET, f.num, by)


## Whether a rocket meets somebody or something that moves. A grenade bounces off that.
func _meets(f: Flyer, dir: Vector3, far: float) -> bool:
	var rocket := f.weapon != WeaponDB.GRENADE
	for car in cars_around(f.pos):
		var foot := CarMotor.foot(car.st)
		if absf(foot.y - f.pos.y) > 4.0 or foot.distance_squared_to(f.pos) > 64.0 or f.who != 0 and f.left > (Flyer.FAR if rocket else Flyer.FUSE) - 0.4 and car.holds(f.who): # it has just left that one
			continue
		var d := _ray_car(f.past, dir, Vector4(foot.x, foot.y, foot.z, car.st.yaw), car.st.model)
		if d >= far:
			continue
		if rocket:
			f.pos = f.past + dir * d
			return true
		if d > 0.0:
			f.pos = f.past + dir * maxf(d - 0.05, 0.0)
			f.vel = f.vel * -0.25 + car.st.vel
			f.vel.y = maxf(f.vel.y, 0.5)
			_tell_flyer(f)
			return false
	if rocket or f.vel.length() > 4.0:
		var c := _cell(f.pos)
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				for who: Person in _person_cells.get(c + Vector2i(dx, dz), []):
					if who.gone or not who.st.alive or who.car != null or who.eid == f.who:
						continue
					var d := _ray_person(f.past, dir, Vector4(who.pos.x, who.pos.y, who.pos.z, 0), 0.35) if not who.lies_low() else Bathers.ray(f.past, dir, who).x
					if d < far:
						f.pos = f.past + dir * d
						if rocket:
							return true
						f.vel = Vector3(-f.vel.x * 0.15, 0.0, -f.vel.z * 0.15)
						_tell_flyer(f)
						return false
	return false


## Bullets fly at once here. `at` is the tick at which others are looked for, -1
## for now.
func fire(who: Person, by: ServerPlayer, weapon: int, from: Vector3, dirs: Array, at: float, scale: float) -> void:
	var targets: Array[Ent] = []
	if by != null:
		targets.append_array(by.near)
	else:
		for p: ServerPlayer in players.values():
			targets.append(p.body)
			if p.body.car != null:
				targets.append(p.body.car)
	var w := Protocol.writer(Protocol.S_SHOT)
	w.put_u16(who.eid)
	w.put_u8(weapon)
	Protocol.put_v3(w, from)
	w.put_u8(dirs.size())
	var reach := WeaponDB.REACH[weapon]
	var blow := WeaponDB.HOW[weapon] == WeaponDB.BLOW
	for dir: Vector3 in dirs:
		var best := plan.ray(from, dir, reach)
		var hit: Ent = null
		var head := false
		for e in targets:
			if e == who or e.gone or e == who.car:
				continue
			if e.kind == Protocol.PERSON:
				var person: Person = e
				if not person.st.alive or person.car != null and CarDB.is_craft(person.car.st.model):
					continue
				var s: Vector4
				var low := -1e9
				if person.car != null: # only the half of them that is out of the window
					if person.car == who.car or not CarAim.is_out(person.st):
						continue
					var there := person.car.as_seen(at)
					var waist := CarAim.to_world(there, CarAim.sill(there.model, person.st.seat))
					var top := CarAim.to_world(there, CarAim.body_out(there.model, person.st.seat, person.st.slot, CarAim.to_car(there, person.st.yaw, person.st.pitch)) * Vector3(0, 1.72, 0))
					s = Vector4((waist.x + top.x) * 0.5, top.y - 1.8, (waist.z + top.z) * 0.5, 0.0)
					low = waist.y
				else:
					s = person.seen_at(at) if at >= 0.0 else Vector4(e.pos.x, e.pos.y, e.pos.z, e.yaw)
					if person.st.sneaks: # all of them is lower, and the head further ahead
						s.y -= FootMotor.LOWER
						low = s.y + FootMotor.LOWER
						if not blow:
							s.x -= sin(s.w) * 0.2
							s.z -= cos(s.w) * 0.2
				var d := _ray_person(from, dir, s, 0.75 if blow else 0.32)
				var on_head := not blow and from.y + dir.y * d > s.y + 1.48
				if person.lies_low() and not blow:
					var there := Bathers.ray(from, dir, person)
					d = there.x
					on_head = there.y > 0.0
				elif by != null and not blow: # of those who are not players nobody aims that well
					var at_head := _ray_head(from, dir, s, person.st.vel if person.car == null else Vector3.ZERO, person.tall() if person.car == null else 1.0)
					on_head = at_head < 1e9
					d = at_head if on_head else d if from.y + dir.y * d < s.y + SHOULDERS * (person.tall() if person.car == null else 1.0) else 1e9
				if d < best and from.y + dir.y * d > low:
					best = d
					hit = e
					head = on_head
			elif e.kind == Protocol.CAR:
				var s := e.seen_at(at) if at >= 0.0 else Vector4(e.pos.x, e.pos.y, e.pos.z, e.yaw)
				var d := _ray_car(from, dir, s, (e as Car).st.model)
				if d < best:
					best = d
					hit = e
					head = false
		if blow and hit == null: # that need not be aimed at a car
			for e in targets:
				if e.kind == Protocol.CAR and e != who.car and not e.gone and CarMotor.off_from((e as Car).st, from + Vector3(dir.x * 0.7, -1.4, dir.z * 0.7)) < CarMotor.half_wide((e as Car).st) + 0.35:
					hit = e
		Protocol.put_dir(w, dir)
		w.put_u8(clampi(int(best / 2.0), 0, 255))
		_shatter(from, dir, best, weapon, by if hit == null else null)
		if hit == null:
			continue
		var harm := WeaponDB.DAMAGE[weapon] * scale * (1.0 if best < reach * 0.5 else 0.7)
		if hit is Person:
			(hit as Person).shove(tick, dir * WeaponDB.STRENGTH[weapon] + Vector3(0, 0.7 if blow else 0.3, 0), clampf((from.y + dir.y * best - hit.pos.y) / 1.78, 0.1, 1.0) if not blow else 0.8)
			hurt(hit, harm_to(hit, weapon, harm, head, by != null), by, from)
		else:
			_hit_car(hit, by, weapon, from, dir, harm)
	_tell_near(from, 260.0, w.data_array, false, by)


# ------------------------------------------------------------ windows of buildings

## Bullets go through every pane on their way. A fist breaks the one in front of it.
func _shatter(from: Vector3, dir: Vector3, far: float, weapon: int, by: ServerPlayer) -> void:
	var which := PackedInt32Array()
	var blow := WeaponDB.HOW[weapon] == WeaponDB.BLOW
	if blow:
		if by == null:
			return # it has met somebody
		var least := 1e9
		for q in plan.panes_on(from, dir, minf(far, WeaponDB.REACH[weapon])):
			if q[1] < least:
				least = q[1]
				which = PackedInt32Array([q[0]])
		if which.is_empty():
			which = plan.panes_near(from + Vector3(dir.x, -0.3, dir.z) * 0.9, 0.35).slice(0, 1)
	else:
		for q in plan.panes_on(from, dir, far):
			if plan.pane_kind(q[0]) == Rooms.GLASS or _dent(q[0]):
				which.append(q[0])
	which = PackedInt32Array(Array(which).filter(func(n: int) -> bool: return not blow or plan.pane_kind(n) == Rooms.GLASS))
	if _break_panes(which) and by != null and blow:
		crowd.scare(from, 14.0)
		police.report(by, 3.0, from, 40.0, 1)


const LOCKS: Array[int] = [1, 7, 4, 4] ## how many bullets a pane of each kind takes, see Rooms


## Bullets on something that is not glass. True for the one that does it.
func _dent(n: int) -> bool:
	var had: int = _dents.get(n, 0) + 1
	_dents[n] = had
	if had < LOCKS[plan.pane_kind(n)]:
		return false
	_dents.erase(n)
	return true


## A car that has run into a building takes the windows there with it.
func _through_panes(car: Car) -> void:
	var fwd := car.st.forward()
	for along: float in [-1.0, 0.0, 1.0]:
		_break_panes(plan.panes_near(car.pos + fwd * along * CarDB.HALF_LONG[car.st.model] + Vector3(0, 0.9, 0), CarDB.HALF_WIDE[car.st.model] + 0.35))


func _break_panes(which: PackedInt32Array) -> bool:
	var fresh := PackedInt32Array()
	for n in which:
		if plan.pane_whole(n):
			plan.break_pane(n, true)
			panes[n] = tick
			fresh.append(n)
	if not fresh.is_empty():
		_tell_all(_panes_packet(1, fresh), true)
	return not fresh.is_empty()


## A gate that is opened for somebody: the same as one that is broken, but for the noise.
func open_pane(n: int) -> void:
	if plan.pane_whole(n):
		plan.break_pane(n, true)
		panes[n] = tick
		_tell_all(_panes_packet(2, PackedInt32Array([n])), true)


func mend_pane(n: int) -> void:
	_dents.erase(n)
	if not plan.pane_whole(n):
		plan.break_pane(n, false)
		panes.erase(n)
		_tell_all(_panes_packet(0, PackedInt32Array([n])), true)


## New ones, some minutes later and when nobody is there to see it.
func _mend_panes(all := false) -> void:
	var done := PackedInt32Array()
	for n: int in panes:
		var o := plan.pane_ob[n]
		if all or tick - panes[n] > PANE_TICKS and nearest_player(Vector3(plan.ob_x[o], plan.room_y[plan.pane_room[n]], plan.ob_z[o])) > 150.0:
			done.append(n)
	for n in done:
		plan.break_pane(n, false)
		panes.erase(n)
		_dents.erase(n)
	if not done.is_empty():
		_tell_all(_panes_packet(0, done), true)


static func _panes_packet(what: int, which: PackedInt32Array) -> PackedByteArray:
	var w := Protocol.writer(Protocol.S_PANES)
	w.put_u8(what)
	for n in which:
		w.put_u16(n)
	return w.data_array


# ------------------------------------------------------------ cars and people that are hit

## A shot, or a blow. Through a window it breaks that, and does more to whoever sits
## behind it than to the car.
func _hit_car(car: Car, by: ServerPlayer, weapon: int, from: Vector3, dir: Vector3, harm: float) -> void:
	if CarDB.is_craft(car.st.model):
		_hit_craft(car, by, weapon, from, dir, harm)
		return
	var s := Vector4(car.st.pos.x, car.st.pos.y, car.st.pos.z, car.yaw)
	var here := CarGlass.to_car(s, from)
	var way := dir.rotated(Vector3.UP, -car.yaw)
	var broke := CarGlass.through(car.st.model, here, way, 200.0)
	if WeaponDB.HOW[weapon] == WeaponDB.BLOW:
		broke = CarGlass.next_to(car.st.model, here + way * 0.8 + Vector3(0, -0.45, 0), 1.0) & ~car.glass
		if broke == 0 and weapon != WeaponDB.BAT:
			return
		if by != null and not car.touched:
			police.report(by, 3.0, car.pos, 30.0, 1)
	car.glass |= broke
	if weapon == WeaponDB.BAT:
		_tell_bump(car, 3.6)
		damage_car(car, 7.0, by)
	if WeaponDB.HOW[weapon] == WeaponDB.BLOW:
		return
	damage_car(car, harm * (0.32 if broke == 0 else 0.1), by)
	for rider: Person in car.riders:
		if rider == null or CarAim.is_out(rider.st): # those are hit by themselves
			continue
		if broke == 0:
			hurt(rider, harm * 0.3, by, from)
		else:
			var to := CarShape.seat_at(car.st.model, rider.st.seat) + Vector3(0, 0.68, 0) - here
			var past := (to - way * maxf(to.dot(way), 0.0)).length()
			if by != null and _ray_head(here, way, _seated(car.st.model, rider.st.seat), Vector3.ZERO, 1.0) < 1e9:
				hurt(rider, harm_to(rider, weapon, harm, true, true), by, from)
			elif past < 0.5:
				hurt(rider, harm * 0.8, by, from)
	if by != null and car.mode == Car.POLICE:
		police.report(by, 2.0, from, 80.0, 3)


## Where somebody would have to stand for their head to be where it is in that seat.
static func _seated(model: int, seat: int) -> Vector4:
	var at := CarShape.seat_at(model, seat)
	return Vector4(at.x, at.y + 0.79 - 1.65, at.z + sin(CarShape.lean_of(model, seat)) * 0.44, 0.0)


## A boat or a plane has no windows that break. Whoever sits in the line of fire is hit.
func _hit_craft(car: Car, by: ServerPlayer, weapon: int, from: Vector3, dir: Vector3, harm: float) -> void:
	if weapon == WeaponDB.BAT:
		_tell_bump(car, 3.6)
	if WeaponDB.HOW[weapon] == WeaponDB.BLOW:
		damage_car(car, 4.0 if weapon == WeaponDB.BAT else 0.0, by)
		return
	damage_car(car, harm * 0.3, by)
	for rider: Person in car.riders:
		if rider != null:
			var to := CarMotor.chest(car.st, rider.st.seat) - from
			if (to - dir * maxf(to.dot(dir), 0.0)).length() < 0.42:
				hurt(rider, harm * 0.8, by, from)


## What is left of a shot or a blow once it gets to somebody. A bullet to the head kills, as long as
## a player has fired it and no helmet is in the way; of a shotgun it takes three pellets.
static func harm_to(who: Person, weapon: int, harm: float, head: bool, aimed: bool) -> float:
	var soldier := who.role == Person.SOLDIER
	if head:
		harm *= TO_HEAD if aimed else 2.2
		if aimed and not soldier and WeaponDB.PELLETS[weapon] == 1:
			harm = maxf(harm, who.st.health)
	return harm * (Garrison.lets_through(head) if soldier else 1.0)


const SHOULDERS := 1.5 ## metres up: what flies by higher than that hits the head or nothing
const TO_HEAD := 4.0
const HEAD_R := 0.15


## Where a bullet hits the head of somebody who goes that fast: whoever runs holds it lower,
## and ahead of their feet.
static func _ray_head(from: Vector3, dir: Vector3, s: Vector4, vel: Vector3, tall: float) -> float:
	var flat := Vector3(vel.x, 0.0, vel.z)
	var runs := smoothstep(2.0, 4.5, flat.length())
	var to := Vector3(s.x, s.y + (1.65 - 0.10 * runs) * tall, s.z) + flat.normalized() * 0.19 * runs - from
	var along := to.dot(dir)
	var past := HEAD_R * HEAD_R - (to - dir * along).length_squared()
	return along - sqrt(past) if past > 0.0 and along > 0.0 else 1e9


static func _ray_person(from: Vector3, dir: Vector3, s: Vector4, r: float) -> float:
	var dx := from.x - s.x
	var dz := from.z - s.z
	var a := dir.x * dir.x + dir.z * dir.z
	if a < 1e-6:
		return 1e9
	var b := dx * dir.x + dz * dir.z
	var c := dx * dx + dz * dz - r * r
	var disc := b * b - a * c
	if disc < 0.0:
		return 1e9
	var t := maxf((-b - sqrt(disc)) / a, 0.0)
	if (-b + sqrt(disc)) / a < 0.0:
		return 1e9
	var y := from.y + dir.y * t - s.y
	return t if y > 0.0 and y < 1.8 else 1e9


static func _ray_car(from: Vector3, dir: Vector3, s: Vector4, model: int) -> float:
	var f := Vector2(-sin(s.w), -cos(s.w))
	var d := Vector2(from.x - s.x, from.z - s.z)
	var t0 := 0.0
	var t1 := 1e9
	var mid := CarDB.HIGH[model] * 0.5 - (0.2 if CarDB.is_craft(model) else 0.0)
	var tall := CarDB.HIGH[model] * 0.5
	if AirDB.is_air(model): # its body, without the tail that stands up
		mid = (AirDB.BELLY[model - AirDB.FIRST] + AirDB.ROOF[model - AirDB.FIRST]) * 0.5
		tall = AirDB.ROOF[model - AirDB.FIRST] - mid
	for k in 3:
		var p := d.dot(f) if k == 0 else (d.x * -f.y + d.y * f.x if k == 1 else from.y - s.y - mid)
		var v := dir.x * f.x + dir.z * f.y if k == 0 else (dir.x * -f.y + dir.z * f.x if k == 1 else dir.y)
		var h := CarDB.HALF_LONG[model] if k == 0 else (CarDB.HALF_WIDE[model] if k == 1 else tall)
		if absf(v) < 1e-9:
			if absf(p) > h:
				return 1e9
			continue
		var a := (-h - p) / v
		var b := (h - p) / v
		t0 = maxf(t0, minf(a, b))
		t1 = minf(t1, maxf(a, b))
		if t0 > t1:
			return 1e9
	return t0


func hurt(who: Person, amount: float, by: ServerPlayer, from: Vector3) -> void:
	var st := who.st
	if not st.alive or amount < 0.5:
		return
	var p := who.owner
	if p != null:
		if tick < p.protect_until:
			return
		p.last_hurt = tick
		var w := Protocol.writer(Protocol.S_HURT)
		w.put_u8(clampi(int(amount), 1, 255))
		Protocol.put_v3(w, from)
		transport.send(p.peer, w.data_array, true)
	st.health = maxi(st.health - maxi(int(amount), 1), 0)
	var dead := st.health <= 0
	if by != null and by.body != who:
		var w := Protocol.writer(Protocol.S_HIT)
		w.put_u16(who.eid)
		w.put_u8(clampi(int(amount), 1, 255))
		w.put_u8(int(dead))
		transport.send(by.peer, w.data_array, true)
		if who.guards():
			who.target = by
		if by.job is Duty:
			(by.job as Duty).harms(by, who, amount, dead)
		if who.role == Person.SOLDIER: # the army sees to that itself
			garrison.provoked(by)
		elif who.role == Person.OFFICER or who.guards() or who.owner != null and who.owner.job is Duty:
			police.report(by, 18.0 if dead else 6.0, who.pos, 100.0, 4)
		elif who.bystander() or who.role == Person.GUARD:
			police.report(by, 12.0 if dead else 2.0, who.pos, 50.0, 3)
		elif dead and who.owner != null and who.owner.job is not MostWanted: # nor does anybody miss a crook
			police.report(by, 14.0, who.pos, 50.0, 2)
	if who.bystander():
		who.scared = 10.0
		who.scare_from = from
	if dead:
		_die(who, by)


func _die(who: Person, by: ServerPlayer) -> void:
	who.st.alive = false
	who.st.wind = 0.0
	who.dead_since = tick
	who.st.down = 0.0
	who.st.packed = false
	who.st.open = 0.0
	_tell_fall(who)
	if who.car != null and who.owner == null: # a player stays in the seat, until they wake up elsewhere
		_leave_car(who)
	if who.role == Person.OFFICER:
		if who.beat != null:
			who.beat.officer = null
			who.beat.target = null
		bodies.append(who)
		return
	if who.role == Person.SOLDIER:
		bodies.append(who)
		return
	var p := who.owner
	if p == null:
		return
	p.respawn_tick = tick + RESPAWN_TICKS
	p.killer = by if by != p else null
	if p.job != null:
		p.job.died(p)
	runs.drop(p)
	fares.lose(p)
	var fee := mini(p.cash / 10, 250)
	p.cash -= fee
	var how := "%s got you." % by.name if by != null and by != p else "That was a long way down." if who.fell == tick else "That was too much."
	note(p, Protocol.NOTE_BAD, "%s The hospital takes %s." % [how, Money.text(fee)])


## The police have somebody. It costs them some of their money, and the rest is up to Custody.
## `by` is a player who is one of them.
func arrest(p: ServerPlayer, by: ServerPlayer = null) -> void:
	if not p.body.st.alive or tick < p.protect_until:
		return
	var fine := mini(p.cash / 6, 500)
	p.cash -= fine
	var had := p.level()
	p.killer = by
	if p.job != null:
		p.job.caught(p)
	if p.job == null:
		custody.book(p, had)


# ------------------------------------------------------------ now and then

func _every_second() -> void:
	if not panes.is_empty():
		_mend_panes()
	for p: ServerPlayer in players.values():
		transport.ping(p.peer)
		var rtt := transport.round_trip(p.peer)
		p.ping_ms = int(rtt.x)
		p.rewind = minf((rtt.x + rtt.y) * 0.001 * RATE + NetConfig.INTERP_TICKS + NetConfig.REWIND_SLACK, NetConfig.MAX_REWIND_TICKS)
		var st := p.body.st
		if st.alive and st.health < HEALS_TO and tick - p.last_hurt > 8 * RATE:
			st.health = mini(st.health + 4, HEALS_TO)
	for peer: int in _greeting.keys():
		if tick > _greeting[peer]:
			_greeting.erase(peer)
			transport.kick(peer)
	var w := Protocol.writer(Protocol.S_BOARD)
	w.put_u8(clampi(roundi(_load * 10.0), 0, 255))
	w.put_u8(players.size())
	for p: ServerPlayer in players.values():
		w.put_u16(p.body.eid)
		w.put_u32(p.cash)
		w.put_u16(clampi(p.ping_ms, 0, 65535))
		w.put_16(int(p.body.pos.x))
		w.put_16(int(p.body.pos.z))
		w.put_u8(p.level() | (8 if p.cargo != null or p.body.car != null and p.body.st.seat == 0 and runs.holds(p.body.car) else 0) | (16 if p.job is MostWanted else 0) | (32 if p.job is Duty else 0))
	_tell_all(w.data_array, false)
	# A server can end at any moment, and nobody asks it first. So what somebody has
	# earned or bought is on the disk soon, and how many bullets they have left later.
	if ledger and tick % (3 * RATE) == 0:
		for p: ServerPlayer in players.values():
			if tick % (30 * RATE) == 0 or ledger.is_news(p):
				ledger.store(p)
		ledger.save()


func _print_stats() -> void:
	var now := Time.get_ticks_msec()
	var secs := maxf((now - _stats_at) / 1000.0, 0.001)
	var bytes := transport.bytes_out - _bytes_seen
	var parts := PackedStringArray()
	for k: String in _busy:
		parts.append("%s %.2f" % [k, _busy[k] / 1000.0 / _ticks])
	print("STATS players %d  entities %d (traffic %d, people %d, police %d)  tick %.2f ms avg %.1f max  %.1f KB/s to each  [%s]" % [
			players.size(), ents.size(), traffic.cars.size(), crowd.walkers.size(), police.cars.size(), _usec / 1000.0 / _ticks, _usec_max / 1000.0,
			bytes / 1024.0 / secs / maxi(players.size(), 1), ", ".join(parts)])
	_stats_at = now
	_bytes_seen = transport.bytes_out
	_usec = 0
	_usec_max = 0
	_ticks = 0
	_busy.clear()


# ------------------------------------------------------------ whom to tell what

## Which entities a player is told about, looked over five times a second.
func _look_around(p: ServerPlayer) -> void:
	var at := p.body.pos
	var about: Array = []
	var most := NetConfig.SEE_CRAFT + NetConfig.HYSTERESIS
	for cx in range(floori((at.x - most) / WIDE), floori((at.x + most) / WIDE) + 1):
		for cz in range(floori((at.z - most) / WIDE), floori((at.z + most) / WIDE) + 1):
			about.append_array(_wide_cells.get(Vector2i(cx, cz), []))
	for car in _aloft: # those one sees from further away than anything else
		if absf(car.pos.x - at.x) > most - WIDE or absf(car.pos.z - at.z) > most - WIDE:
			about.append(car)
			for who in car.riders:
				if who != null:
					about.append(who)
	var close: Array[Ent] = []
	var mid: Array[Ent] = []
	var far: Array[Ent] = []
	var fresh: Array[Ent] = []
	var met := {}
	for e: Ent in about:
		if e == p.body or e.gone or met.has(e.eid):
			continue
		met[e.eid] = true
		var d := e.pos.distance_squared_to(at)
		var known := p.knows.has(e.eid)
		var reach := NetConfig.SEE_PEOPLE
		var car: Car = e if e.kind == Protocol.CAR else ((e as Person).car if e.kind == Protocol.PERSON else null)
		if car != null:
			reach = NetConfig.SEE_CARS if not CarDB.is_craft(car.st.model) else (NetConfig.SEE_CRAFT if not AirDB.aloft(car.st) else NetConfig.SEE_ALOFT)
		elif e.kind == Protocol.PERSON and ((e as Person).st.open > 0.0 or FootMotor.rushes((e as Person).st)): # a parachute is large, and up there
			reach = NetConfig.SEE_CRAFT
		elif e.kind == Protocol.CRATE and (e as Crate).falls:
			reach = NetConfig.SEE_CRAFT
		if known:
			reach += NetConfig.HYSTERESIS
		if d > reach * reach:
			if known:
				p.knows.erase(e.eid)
				p.going.append(e.eid)
			continue
		if not known:
			fresh.append(e)
		if d < NetConfig.NEAR * NetConfig.NEAR:
			close.append(e)
		elif d < NetConfig.MID * NetConfig.MID:
			mid.append(e)
		else:
			far.append(e)
	# What is further away still was not even looked at, as after waking up in a hospital.
	for eid: int in p.knows.keys():
		if not met.has(eid):
			p.knows.erase(eid)
			p.going.append(eid)
	p.stride.resize(close.size() + mid.size() + far.size())
	p.stride.fill(4)
	for k in close.size() + mid.size():
		p.stride[k] = 1 if k < close.size() else 2
	close.append_array(mid)
	close.append_array(far)
	p.near = close
	_tell_gone(p)
	var k := 0
	while k < fresh.size():
		var w := Protocol.writer(Protocol.S_ENTER)
		# They are told as they were in the last snapshot.
		w.put_u32(tick / NetConfig.SNAPSHOT_INTERVAL * NetConfig.SNAPSHOT_INTERVAL)
		w.put_u8(0)
		var n := 0
		while k < fresh.size() and n < 255 and w.get_size() < 1100:
			var e := fresh[k]
			w.put_u8(e.kind)
			w.put_data(e.fixed)
			w.put_data(e.blob)
			p.knows[e.eid] = e.version
			n += 1
			k += 1
		var data := w.data_array
		data[5] = n
		transport.send(p.peer, data, true)


func _tell_gone(p: ServerPlayer) -> void:
	var from := 0
	while from < p.going.size():
		var part := p.going.slice(from, from + 250)
		var w := Protocol.writer(Protocol.S_GONE)
		w.put_u32(tick)
		w.put_u8(part.size())
		for eid in part:
			w.put_u16(eid)
		transport.send(p.peer, w.data_array, true)
		from += 250
	p.going.clear()


func _send_snapshots() -> void:
	var turn := tick / NetConfig.SNAPSHOT_INTERVAL
	for p: ServerPlayer in players.values():
		if not p.going.is_empty():
			_tell_gone(p)
		transport.send(p.peer, _snapshot_for(p, turn), false)


## Tick, last command, the player's own state in full, and then whatever has
## changed around them, the nearest first, until the packet is full. What did not
## fit or got lost is still different from what they have, so it comes next time.
func _snapshot_for(p: ServerPlayer, turn: int) -> PackedByteArray:
	var w := Protocol.writer(Protocol.S_SNAPSHOT)
	w.put_u32(tick)
	w.put_32(p.last_seq)
	w.put_u8(int(p.heat * 2.0))
	w.put_u8(1 if p.level() > 0 and tick - p.seen_tick < RATE else 0)
	w.put_u32(p.cash)
	p.body.st.write(w)
	if p.body.car != null:
		p.body.car.st.write(w)
	var room := NetConfig.SNAPSHOT_BYTES - w.get_size()
	var had := PackedInt32Array()
	for k in p.near.size():
		var e := p.near[k]
		if e.gone or p.knows.get(e.eid, -1) == e.version:
			continue
		if p.stride[k] > 1 and (turn + e.eid) % p.stride[k] != 0:
			continue
		room -= e.blob.size()
		if room < 0:
			break
		w.put_data(e.blob)
		had.append(e.eid)
		had.append(e.version)
	p.sent[turn] = had
	p.sent.erase(turn - 40)
	return w.data_array


func _got(p: ServerPlayer, turn: int) -> void:
	var had: Variant = p.sent.get(turn)
	if had == null:
		return
	p.sent.erase(turn)
	for k in range(0, had.size(), 2):
		if p.knows.has(had[k]) and p.knows[had[k]] < had[k + 1]:
			p.knows[had[k]] = had[k + 1]


func _tell_all(data: PackedByteArray, reliable: bool) -> void:
	for peer: int in players:
		transport.send(peer, data, reliable)


func _tell_near(at: Vector3, reach: float, data: PackedByteArray, reliable: bool, but: ServerPlayer = null) -> void:
	for p: ServerPlayer in players.values():
		if p != but and p.body.pos.distance_squared_to(at) < reach * reach:
			transport.send(p.peer, data, reliable)


func _tell_bump(car: Car, how: float) -> void:
	var w := Protocol.writer(Protocol.S_BUMP)
	w.put_u16(car.eid)
	w.put_u8(clampi(int(how * 8.0), 0, 255))
	_tell_near(car.pos, 90.0, w.data_array, false)


func note(p: ServerPlayer, tone: int, text: String) -> void:
	var w := Protocol.writer(Protocol.S_NOTE)
	w.put_u8(tone)
	w.put_utf8_string(text)
	transport.send(p.peer, w.data_array, true)


func note_all(tone: int, text: String) -> void:
	for p: ServerPlayer in players.values():
		note(p, tone, text)


func send_job(p: ServerPlayer) -> void:
	var w := Protocol.writer(Protocol.S_JOB)
	var h := p.haul
	var by := p if h == null or p.cargo != null or p.fare != null else h.by
	if by == null:
		w.put_u8(Protocol.DROPPED if h.crate.car == null else Protocol.STOWED)
		Protocol.put_v3(w, h.crate.pos if h.crate.car == null else h.crate.goal)
		w.put_u16(maxi((h.due - tick) / RATE, 0))
		w.put_u16(h.crate.pay)
	elif by.cargo != null:
		w.put_u8(Protocol.CARGO)
		Protocol.put_v3(w, by.cargo.goal)
		w.put_u16(maxi((by.cargo_until - tick) / RATE, 0))
		w.put_u16(by.cargo.pay)
	elif by.fare != null:
		var rides := by.fare.state == Fare.RIDES
		w.put_u8(Protocol.RIDER if rides else Protocol.COMING)
		Protocol.put_v3(w, by.fare.goal if rides else by.fare.a.p.pos)
		w.put_u16(maxi((by.fare.due - tick) / RATE, 0) if rides else int(by.fare.time))
		w.put_u16(by.fare.pay)
	else:
		w.put_u8(Protocol.NOTHING)
		transport.send(p.peer, w.data_array, true)
		return
	var mates: Array[ServerPlayer] = h.mates(p) if h != null else ([] as Array[ServerPlayer])
	w.put_u8(int(by == p))
	w.put_u8(mates.size())
	for q in mates:
		w.put_u16(q.body.eid)
	if by == null and h.crate.car != null:
		w.put_u16(h.crate.car.eid)
		Protocol.put_v3(w, h.crate.pos)
		w.put_u8(int(hauls.led(h)))
	transport.send(p.peer, w.data_array, true)


## What they have in their hand, for everybody who sees them now or later.
func _tell_case(p: ServerPlayer) -> void:
	var has := p.cargo.looks() + 1 if p.cargo != null else 0
	if has == p.body.holds:
		return
	p.body.holds = has
	p.body.describe()
	var w := Protocol.writer(Protocol.S_HOLDS)
	w.put_u16(p.body.eid)
	w.put_u8(has)
	_tell_all(w.data_array, true)


func tell_trunk(car: Car, by: ServerPlayer, look: int, goes_in: bool) -> void:
	var w := Protocol.writer(Protocol.S_TRUNK)
	w.put_u16(car.eid)
	w.put_u16(by.body.eid)
	w.put_u8(look * 2 + int(goes_in))
	_tell_near(car.pos, NetConfig.SEE_CARS, w.data_array, true)


func _drops_packet() -> PackedByteArray:
	var w := Protocol.writer(Protocol.S_DROPS)
	var people := fares.waiting()
	w.put_u8(mini(runs.crates.size() + people.size(), 255))
	for f in people:
		w.put_u16(f.a.p.eid)
		Protocol.put_v3(w, f.place())
		w.put_u16(f.pay)
		w.put_u8(Protocol.RIDER)
		w.put_u16(clampi((f.until - tick) / RATE, 0, 65535))
	for c in runs.crates.slice(0, 255 - people.size()):
		w.put_u16(c.eid if c.car == null else c.car.eid)
		Protocol.put_v3(w, c.pos)
		w.put_u16(c.pay)
		w.put_u8((Protocol.TIDE if c.tide else Protocol.CARGO) | (0 if c.car == null else Protocol.IN_TRUNK | (Protocol.DRIVEN if c.car.riders[0] != null else 0)))
		w.put_u16(clampi((c.until - tick) / RATE, 0, 65535))
	return w.data_array


func send_drops() -> void:
	_tell_all(_drops_packet(), true)


func _roster() -> PackedByteArray:
	var w := Protocol.writer(Protocol.S_ROSTER)
	w.put_u8(players.size())
	for p: ServerPlayer in players.values():
		w.put_u16(p.body.eid)
		w.put_utf8_string(p.name)
	return w.data_array


# ------------------------------------------------------------ who comes and goes

func _on_peer(peer: int) -> void:
	var from := transport.address(peer)
	var many := 0
	for other: int in transport.peers():
		if transport.address(other) == from:
			many += 1
	if many > per_address and from != "127.0.0.1" and from != "::1" and from != "0:0:0:0:0:0:0:1":
		transport.kick(peer)
		return
	_greeting[peer] = tick + 5 * RATE


func _on_gone(peer: int) -> void:
	_greeting.erase(peer)
	var p: ServerPlayer = players.get(peer)
	if p == null:
		return
	runs.drop(p)
	fares.lose(p)
	hauls.leave(p)
	jobs.gone(p)
	works.stop(p)
	p.drove = null
	estate.leaves(p)
	if ledger:
		ledger.store(p)
		ledger.save()
	estate.left(p)
	secret.left(p)
	players.erase(peer)
	_leave_car(p.body)
	remove(p.body)
	p.body.owner = null
	print("%s left." % p.name)
	_tell_all(_roster(), true)
	note_all(Protocol.NOTE_PLAIN, "%s left the island." % p.name)


func _on_packet(peer: int, data: PackedByteArray) -> void:
	if data.is_empty():
		return
	var r := Protocol.reader(data)
	var type := r.get_u8()
	var p: ServerPlayer = players.get(peer)
	if p == null:
		if type == Protocol.C_HELLO and _greeting.has(peer) and data.size() < 400:
			_hello(peer, r)
		return
	match type:
		Protocol.C_INPUT:
			_commands(p, r, data.size())
		Protocol.C_BUY:
			if data.size() >= 2:
				_buy(p, r.get_u8())
		Protocol.C_JOB:
			if data.size() >= 4:
				var what := r.get_u8()
				jobs.asks(p, what, r.get_u16())
		Protocol.C_PICK:
			if data.size() >= 3:
				menus.pick(p, r.get_u16())
		Protocol.C_TAXI:
			if data.size() >= 2:
				_ride_taxi(p, r.get_u8())
		Protocol.C_MODS:
			if data.size() >= 4:
				var coat := r.get_u16()
				paint.pick(p, coat, r.get_u8())
		Protocol.C_WEAR:
			if data.size() >= 9:
				_wear(p, r.get_u64())
		Protocol.C_BODY:
			if data.size() >= 11:
				_be(p, r.get_u16(), r.get_u64())
		Protocol.C_CHAT:
			if data.size() < 600 and tick - p.said_at > RATE / 2:
				p.said_at = tick
				var text := _tidy(Protocol.get_text(r), 160)
				if text != "":
					var w := Protocol.writer(Protocol.S_CHAT)
					w.put_utf8_string(p.name)
					w.put_utf8_string(text)
					_tell_all(w.data_array, true)
		Protocol.C_LEAVE:
			_on_gone(peer)
			transport.drop(peer)


static func _tidy(text: String, most: int) -> String:
	var out := ""
	for ch in text:
		if ch.unicode_at(0) >= 32 and ch.unicode_at(0) != 127:
			out += ch
	return out.strip_edges().left(most)


func _hello(peer: int, r: StreamPeerBuffer) -> void:
	# Only an identical copy of the game gets in: the client predicts with its own copy
	# of the rules, and another copy predicts something else. The build comes first
	# whatever the protocol, so that a client can always be told which one it needs.
	var why := ""
	var protocol := r.get_u16()
	var build := BuildInfo.tidy(Protocol.get_text(r))
	var other := protocol != NetConfig.PROTOCOL_VERSION or build != BuildInfo.id()
	if other:
		why = BuildInfo.refusal(BuildInfo.id(), build)
		print(BuildInfo.refusal_note(BuildInfo.id(), build, _tidy(Protocol.get_text(r), 20)))
	elif players.size() >= max_players:
		why = "The server is full."
	if why != "":
		var w := Protocol.writer(Protocol.S_REJECT)
		w.put_utf8_string(why)
		if other:
			w.put_utf8_string(BuildInfo.id())
		transport.send(peer, w.data_array, true)
		_greeting[peer] = tick + RATE # time to read it
		return
	_greeting.erase(peer)
	var p := ServerPlayer.new()
	p.peer = peer
	p.name = _tidy(Protocol.get_text(r), 20)
	if p.name == "":
		p.name = "Stranger"
	var word := Protocol.get_text(r)
	p.token = word.sha256_text() if word.length() >= 16 else ""
	for q: ServerPlayer in players.values():
		if p.token != "" and q.token == p.token:
			p.token = "" # the same copy twice: only the first one keeps what it earns
	p.body = Person.new()
	p.body.role = Person.PLAYER
	p.body.owner = p
	p.body.look = hash(p.name + word) & 0xFFFF
	p.met = tick
	var body := r.get_u16() if r.get_available_bytes() >= 2 else 0
	p.body.shaped = Outfit.shape_of(r.get_u64() if r.get_available_bytes() >= 8 else 0)
	var st := p.body.st
	if not (ledger != null and p.token != "" and ledger.load_into(p)):
		p.cash = START_CASH
		st.owned = 1 << WeaponDB.FISTS | 1 << WeaponDB.PISTOL
		st.spare[WeaponDB.PISTOL] = 36
	p.body.chosen = Outfit.with_body(p.body.chosen, body)
	for k in range(1, WeaponDB.COUNT):
		if st.owned & (1 << k):
			var n := mini(st.spare[k], WeaponDB.MAGAZINE[k])
			st.mag[k] = n
			st.spare[k] -= n
	var start := plan.starts[_rng.randi() % plan.starts.size()]
	if start_at.is_finite():
		start = Vector3(start_at.x, plan.ground(start_at.x, start_at.y).x, start_at.y)
	st.pos = start
	_spawn(p, PackedVector3Array([start]))
	add(p.body)
	players[peer] = p
	print("%s joined." % p.name)
	var w := Protocol.writer(Protocol.S_WELCOME)
	w.put_u16(p.body.eid)
	w.put_u32(plan.fingerprint())
	w.put_u32(tick)
	transport.send(peer, w.data_array, true)
	if p.body.chosen != 0 or p.body.shaped != 0: # everybody else hears of it when they see them
		transport.send(peer, _wears(p), true)
	_tell_all(_roster(), true)
	transport.send(peer, _drops_packet(), true)
	jobs.show(p, jobs.offers)
	jobs.tell_crew(p)
	estate.came(p)
	secret.tell(p)
	if not custody.dark.is_empty():
		transport.send(peer, custody.dark_packet(), true)
	if not panes.is_empty():
		transport.send(peer, _panes_packet(2, PackedInt32Array(panes.keys())), true)
	for q: ServerPlayer in players.values():
		if q != p:
			note(q, Protocol.NOTE_PLAIN, "%s came to the island." % p.name)


func _commands(p: ServerPlayer, r: StreamPeerBuffer, size: int) -> void:
	if size < 14:
		return
	var newest := r.get_u32()
	var before := r.get_u32()
	var turn := newest / NetConfig.SNAPSHOT_INTERVAL
	_got(p, turn)
	for k in 32:
		if before & (1 << k):
			_got(p, turn - 1 - k)
	var seq := r.get_u32()
	var n := r.get_u8()
	if n > 8 or size < 14 + n * InputCmd.WIRE_SIZE or seq > p.newest_seq + 600 and p.newest_seq >= 0:
		return
	var fresh: Array[InputCmd] = []
	for k in n:
		var c := InputCmd.read(r, seq - k)
		if c.seq > p.newest_seq:
			fresh.append(c)
	for k in range(fresh.size() - 1, -1, -1):
		if p.inputs.size() < 20:
			p.inputs.append(fresh[k])
	p.newest_seq = maxi(p.newest_seq, seq)


func _wears(p: ServerPlayer) -> PackedByteArray:
	var w := Protocol.writer(Protocol.S_WEARS)
	w.put_u16(p.body.eid)
	w.put_u64(p.body.chosen)
	w.put_u64(p.body.shaped)
	return w.data_array


## Somebody has said who they are. Whatever they wear stays on, a uniform as well.
func _be(p: ServerPlayer, who: int, shaped: int) -> void:
	if who == 0 and shaped == 0 or tick - p.was_at < RATE / 4:
		return
	p.was_at = tick
	p.body.shaped = Outfit.shape_of(shaped)
	if who != 0:
		p.body.chosen = Outfit.with_body(p.body.chosen, who)
		if p.own_clothes >= 0:
			p.own_clothes = Outfit.with_body(p.own_clothes, who)
	p.body.describe()
	_tell_all(_wears(p), true)


## New clothes or another haircut. One picks all of it at once, and pays for what is new.
func _wear(p: ServerPlayer, what: int) -> void:
	var kind := plan.store_at(p.body.pos, 6.0)
	if not p.body.st.alive or kind not in [Rooms.CLOTHES, Rooms.HAIR] or tick - p.wore_at < RATE / 4:
		return
	if p.own_clothes >= 0:
		note(p, Protocol.NOTE_BAD, "Not in uniform. Give back your badge first.")
		return
	var now := Outfit.of(Person.PLAYER, p.body.look, p.body.chosen)
	var then := Outfit.of(Person.PLAYER, p.body.look, (what | 1) & Outfit.CLOTHES | p.body.chosen & Outfit.WHO)
	var costs := then.price(now, kind)
	if costs < 0 or then.pack() == now.pack():
		return
	if p.cash < costs:
		note(p, Protocol.NOTE_BAD, "That is %s more than you have." % Money.text(costs - p.cash))
		return
	p.wore_at = tick
	p.cash -= costs
	p.body.chosen = then.pack()
	p.body.describe()
	_tell_all(_wears(p), true)
	if costs > 0:
		note(p, Protocol.NOTE_GOOD, "%s: %s." % ["New clothes" if kind == Rooms.CLOTHES else "New haircut", Money.text(costs)])


func _buy(p: ServerPlayer, what: int) -> void:
	var it := Stores.decode(what)
	if it[0] < 0 or not p.body.st.alive or not crowd.serves(it[0], p.body.pos):
		return
	var g: Array = Stores.GOODS[it[0]][it[1]]
	var st := p.body.st
	if p.cash < g[1]:
		note(p, Protocol.NOTE_BAD, "That is %s more than you have." % Money.text(g[1] - p.cash))
		return
	if g[4] > 0 and st.health >= ActorState.MAX_HEALTH:
		note(p, Protocol.NOTE_BAD, "You are in perfect health.")
		return
	if g[2] >= 0:
		if it[0] == Rooms.GUNS and it[1] == Stores.ROCKETS and st.owned & (1 << WeaponDB.ROCKET) == 0:
			note(p, Protocol.NOTE_BAD, "You have nothing to fire them with.")
			return
		if g[3] == 0 and st.owned & (1 << g[2]):
			note(p, Protocol.NOTE_BAD, "You have one already.")
			return
		st.owned |= 1 << g[2]
		if WeaponDB.eats(g[2]):
			st.spare[g[2]] = mini(st.spare[g[2]] + g[3], 999)
	elif g[3] > 0:
		if not range(WeaponDB.COUNT).any(func(k: int) -> bool: return st.owned & (1 << k) != 0 and WeaponDB.AMMO_PACK[k] > 0):
			note(p, Protocol.NOTE_BAD, "You have no gun to load.")
			return
		for k in range(1, WeaponDB.COUNT):
			if st.owned & (1 << k) and WeaponDB.eats(k):
				st.spare[k] = mini(st.spare[k] + WeaponDB.AMMO_PACK[k], 999)
	st.health = mini(st.health + g[4], ActorState.MAX_HEALTH)
	p.cash -= g[1]
	note(p, Protocol.NOTE_GOOD, "%s: %s." % [g[0], Money.text(g[1])])
