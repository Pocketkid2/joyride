class_name GameClient
extends Node3D
## One player's view of a server: predicts their own body and car, draws everybody
## else a moment in the past, and turns keys into commands.

signal closed(why: String)
signal ask_for_letters(line: LineEdit) ## there may be no keyboard

const DT := NetConfig.TICK_DT
const RATE := NetConfig.TICK_RATE

# --- set before the node enters the tree
var address := "127.0.0.1"
var port := NetConfig.DEFAULT_PORT
var net_lag_ms := 0.0
var net_jitter_ms := 0.0
var net_loss := 0.0
var autopilot_kind := ""
var hosted := false ## this computer is also the server for friends
var own_server := false ## the server is one that has just been started here, be it for friends or to play alone
var server_build := "" ## the version of a server that turned us away because of ours

# --- the island
var transport: NetTransport
var plan: Island
var graph: RoadGraph
var world: WorldView
var signals: Signals
var price_signs: PriceSigns
var guide: Guide
var fx: Fx
var wakes: Wakes
var job_marks: JobMarks
var sfx: Sfx
var flights: Flights
var hud: Hud
var cam: Camera3D
var things: Node3D
var glazing: RoomGlass
var home_view: HomeView
var beach_view: BeachView
var hideout: HideoutView
var jets: JetView
var water_sounds: WaterSounds
var homes := {} ## the number of a home -> what it is to one, see Homes
var hosts := {} ## and of those one is invited to -> whose it is
var secret := false ## the door of the Hideout opens for me

# --- me
var my_eid := 0
var state := ActorState.new()
var prev := ActorState.new()
var car: CarState = null ## the car I drive or ride in
var prev_car: CarState = null
var me: Remote
var my_car: Remote = null
var autopilot: Autopilot
var cease_fire := false

# --- what the server said
var remotes := {} ## number -> Remote
var _cars: Array[Remote] = [] ## those of them that are cars
var _seats_due := true ## somebody may have got in or out
var _sat := Vector2i(-1, -1) ## in which car I sat when that was last worked out, and where
var _glass_due: Array[Remote] = [] ## cars with a window broken
var names := {}
var board := {} ## number -> {cash, ping, at, level, cargo}
var drops := {} ## number -> {pos, pay, tide, person, trunk: it is in that of the car with this number, driven: somebody is at its wheel, until: the tick it is gone, since: when it turned up, in ms}
var has_job := false
var _cases := {} ## number of a car -> 1 more than what the case in its trunk looks like
var job_kind := Protocol.NOTHING ## CARGO, RIDER for a person, COMING while they walk to the car, DROPPED for cargo that is to be picked up again, or STOWED for what is in a trunk
var job_car := 0 ## the car it is in then, where that was when we last heard of it, and whether one of us drives it
var job_at := Vector3.ZERO
var job_led := false
var job_mine := false ## it is I who has it, and not one of those I work with
var job_with := PackedInt32Array() ## and these are they
var job_goal := Vector3.ZERO
var job_pay := 0
var job_until := 0.0 ## server tick
var offers := {} ## number -> JobOffer, all there is to do
var task: JobTask = null ## what I am at
var crew := PackedInt32Array() ## numbers of who works with me, and I am one of them
var asked := {} ## the number of somebody who asks me along -> that of the JobOffer, or 0 if it is into their crew
var asked_at := 0 ## when the last of them did, in ms
var bound := false ## I am on my way to somewhere, be it with cargo or for a task
var bound_for := Vector3.ZERO
var works := 0.0 ## how much is done of something that takes a moment, 0 to 1, how long all of it takes, and what it is
var works_for := 0.0
var works_at := ""
var dark := 0 ## a bit for each police station that has no power, in the order of Island.rooms_of
var cash := 0
var heat := 0.0
var seen := false ## the police have me in view
var server_time := 0.0 ## our best guess of the server's tick
var _time_off := 0.0 ## and by how much that seems to be off
var in_game := false

# --- numbers for tests and the F3 line
var _frame_ms := PackedFloat32Array()
var _frame_at := 0
var _seen_frames := 0
var stat_corrections := 0
var stat_correction_sum := 0.0
var stat_correction_max := 0.0
var stat_hits := 0
var stat_shots := 0
var stat_snapshots := 0
var stat_delivered := 0
var server_ms := 0.0 ## how long the server works on a tick
var jitter_ms := 0.0
var _heard := PackedInt32Array() ## the ticks of the snapshots of the last seconds
var _heard_at := 0 ## when the last one came, in microseconds
var _traffic := [0, 0, 0] ## [when, bytes in, bytes out] when somebody last asked

var paused := false
var typing := false

var _pending: Array[InputCmd] = []
var _predicted := {} ## seq -> [ActorState, CarState or null]
var _seq := 0
var _newest := 0 ## snapshot tick
var _before := 0 ## which of the 32 snapshots before that have come
var _srv: ActorState = null
var _srv_car: CarState = null
var fuel := 1.0 ## share of its tank that is full of what I sit in, whoever drives it
var fills := false ## and whether it is being filled up
var filled_from := 0.0 ## and how much there was before that
var pays_gas := 0 ## and what a gallon costs there, in tenths of a cent
var _srv_ack := -1
var _early := {} ## number -> Sample, for entities we have not been introduced to
var _yaw := 0.0
var _pitch := -0.12
var _zoom := 1
var _offset := Vector3.ZERO ## what is left of the last correction, to blend it away
var _turn_offset := Quaternion.IDENTITY
var _aim_t := 0.0
var _look_idle := 0.0
var _waiting := 0.0
var _sounds_due := 0.0
var _since_light := 1.0
var _lights: CarLights
var _cam_dist := 4.0
var _cam_long := 0.0 ## how much longer than a car it is what one is in
var _pivot := Vector3.ZERO ## what the camera turns about, and how far that is off just after a change
var _glide := Vector3.ZERO
var _falls_t := 0.0 ## how far it has drawn back from somebody who falls, or glides
var _hangs_t := 0.0
var _left := 0 ## the plane one has jumped out of, and for how long it is still drawn where it was then
var _left_t := 0.0
var _lies_t := 0.0 ## how far it has gone from where I stood to where I lie
var _rode := false
var _steps := 0
var _shake := 0.0
var wears := 0 ## what one has bought to wear, see Outfit
var _body_told := [0, 0] ## who the server thinks one is, and when one last said so
var _body_at := 0.0
var _fit_t := 0.0 ## from looking over one's own shoulder to looking at oneself, while one tries something on
var _fit_yaw := 0.0 ## where one looks from then, and how far one has turned around
var _spun := 0.0
var _mist := 0.0 ## puffs of paint still to come, see _spray()
var _mod_t := 0.0 ## and from driving a car to looking at it in a mod shop
var _presses := 0 ## buttons that went down since the last tick
var _gas := 0.0 ## for the sound of the engine
var _stick := Vector2.ZERO ## of a plane, as far as the arrow keys have got it: right, forward
var _b_takes := false ## that button was pressed for what is offered, and not for the jets
var _runs := false ## the controller's stick was pressed: until one stands
var _sneaks := false ## until the same key is pressed again, or one runs or jumps
var _low_t := 0.0
var _full_tilt := 0.0 ## for how long the right stick has been all the way out
var _help := AimHelp.new()
var _pick := -1 ## the weapon asked for since the last tick
var _last_weapon := 0 ## the one before that in hand
var _wheel_for := -1.0 ## for how long the key of the weapon wheel has been down
var _wheel_pad := false ## and whether that is the controller's
var cruise: Cruise = null ## the autopilot, while it is on
var _let_go := false ## and the keys have been let go since then
var _cruise_told := ""
var _cruise_known := false ## one has been told that there is one
var _after_due := 0.0
var scoped := false ## one looks through the scope
var blocked := false ## one's own car is where one would shoot
var _told_why := -10000 ## when one was last told that what one has takes both hands
var _scope_t := 0.0


func _ready() -> void:
	transport = NetTransport.new()
	add_child(transport)
	transport.sim_lag_ms = net_lag_ms
	transport.sim_jitter_ms = net_jitter_ms
	transport.sim_loss = net_loss
	transport.connected.connect(_say_hello)
	transport.connection_failed.connect(func() -> void: _close("No server answered at %s, port %d." % [address, port]))
	transport.disconnected.connect(func(_silent: float) -> void: _close("The connection to the server was lost."))
	transport.packet.connect(_on_packet)
	var err := transport.join(address, port)
	if err != OK:
		_close("Cannot connect: %s" % error_string(err))
	hud = Hud.new()
	hud.client = self
	add_child(hud)


func _say_hello() -> void:
	var w := Protocol.writer(Protocol.C_HELLO)
	w.put_u16(NetConfig.PROTOCOL_VERSION)
	w.put_utf8_string(BuildInfo.id())
	w.put_utf8_string(CmdArgs.get_string("name", Settings.player_name))
	w.put_utf8_string(Settings.token if not CmdArgs.has("anonymous") else "")
	_body_told = [Settings.body, Settings.shape]
	w.put_u16(Settings.body)
	w.put_u64(Settings.shape)
	transport.send(NetTransport.SERVER_PEER, w.data_array, true)


func _exit_tree() -> void:
	Remote.all = {}
	Remote.heard = Callable()
	Remote.splashed = Callable()
	Remote.opened = Callable()
	if graph != null:
		graph.forget()
	if plan != null:
		plan.mend_all()


func leave() -> void:
	transport.leave(PackedByteArray([Protocol.C_LEAVE]))


func _close(why: String) -> void:
	transport.close()
	in_game = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	closed.emit(why)


# ------------------------------------------------------------ every tick

func _physics_process(delta: float) -> void:
	transport.poll()
	if not in_game:
		_waiting += delta
		if _waiting > 12.0 and transport.is_active():
			_close("No server answered at %s, port %d." % [address, port])
		transport.flush()
		return
	_keep_time()
	_reconcile()
	var cmd := autopilot.command(DT) if autopilot != null else _read_keys()
	if cruise != null:
		_cruise(cmd)
	if my_car != null and at_wheel() and flies():
		my_car.stick = Vector3(cmd.roll, -cmd.lean, cmd.move_x) / 127.0
	cmd.seq = _seq
	cmd.render_tick = server_time - NetConfig.INTERP_TICKS
	cmd.quantize()
	_seq += 1
	prev.copy_from(state)
	if car != null and state.seat == 0:
		prev_car = car.clone()
	var winds := state.wind
	var had := state.slot
	var shot := _step(cmd)
	if state.slot != had:
		_last_weapon = had
	if state.wind > winds:
		me.moves.hold.blow()
		sfx.shot(state.slot, me.pos + Vector3(0, 1.4, 0))
	_feel_the_fall()
	flights.step(DT)
	_pending.append(cmd)
	if _pending.size() > 120:
		_pending.pop_front()
	_predicted[cmd.seq] = [state.clone(), car.clone() if car != null and state.seat == 0 else null]
	if shot != null:
		_my_shot(shot)
	_send_commands()
	transport.flush()


## Follow the server's clock, and so gently that nobody sees it: everything that moves is drawn
## by it. Snapshots come a little sooner or later all the time, and only what is left of that
## on average is made up for, by a hundredth of a tick at a time; more if it is far off.
func _keep_time() -> void:
	var by := clampf(_time_off * 0.02 * clampf(absf(_time_off) - 1.0, 1.0, 5.0), -0.5, 0.5)
	_time_off -= by
	server_time += 1.0 + by


# ------------------------------------------------------------ the autopilot

## On or off, for whoever is at the wheel.
func switch_cruise() -> void:
	if cruise != null:
		cruise = null
		hud.note("Autopilot off.", Protocol.NOTE_PLAIN)
		sfx.flat("click", -6.0)
		return
	if not at_wheel() or car == null or not state.alive or state.busy > 0.0:
		return
	var why := Cruise.bars(car)
	if why != "":
		hud.note(why, Protocol.NOTE_PLAIN)
		sfx.flat("bad", -8.0)
		return
	cruise = Cruise.new(graph)
	cruise.begin(car)
	_let_go = false
	_cruise_told = ""
	hud.note("Autopilot on. %s" % ("Move the controls to take over." if flies() else "Steer or brake to take over."), Protocol.NOTE_PLAIN)
	sfx.flat("click", -6.0)


## What it is on its way to, for the line at the bottom.
func cruises_to() -> String:
	if guide.marked:
		return names.get(guide.after, "the player") if guide.after != 0 else "your waypoint"
	if bound:
		return "your job"
	return ""


## It has the wheel until whoever sits there takes it back. Everything else they still do by
## themselves: look about, shoot, sound the horn.
func _cruise(cmd: InputCmd) -> void:
	if not at_wheel() or car == null or car.dead or not state.alive or car.fuel <= 0.0:
		cruise = null
		return
	var steers := maxi(absi(cmd.move_x), absi(cmd.move_y)) > 40 or cmd.buttons & InputCmd.JUMP != 0 or flies() and maxi(absi(cmd.lean), absi(cmd.roll)) > 40
	if not steers:
		_let_go = true # the keys that were down when it was switched on
	elif _let_go:
		cruise = null
		hud.note("Autopilot off.", Protocol.NOTE_PLAIN)
		return
	var cars: Array[CarState] = []
	var people := PackedVector3Array()
	for r: Remote in remotes.values():
		if r.last == null or r.pos.distance_squared_to(car.pos) > 22500.0:
			continue
		if r.kind == Protocol.CAR and r != my_car:
			cars.append(r.cs)
		elif r.kind == Protocol.PERSON and not r.in_car() and r.alive():
			people.append(r.pos)
	var line := guide.to_mark.line if guide.marked else guide.to_job.line
	var does := cruise.step(car, DT, int(server_time), guide.marked or bound, guide.mark if guide.marked else bound_for, line, guide.marked and guide.after != 0, cars, people)
	cmd.move_x = does.move_x
	cmd.move_y = does.move_y
	cmd.lean = does.lean
	cmd.roll = does.roll
	cmd.buttons = cmd.buttons & ~InputCmd.JUMP | does.buttons
	_gas = maxf(does.move_y / 127.0, 0.0)
	if cruise.over != "" and cruise.over != _cruise_told and (car.vel.length() < 0.6 or flies()):
		_cruise_told = cruise.over
		hud.note(cruise.over, Protocol.NOTE_PLAIN)
		if not flies() or car.grounded: # a helicopter stays where it is until somebody takes over
			cruise = null


## For whoever drives, a car close by is where it will be when the server gets this
## command, not where it was a moment ago: those are the ones one runs into. From
## there to the edge of `near` it goes over into the past that everything else is
## drawn in.
func _time_for(r: Remote, then: float) -> float:
	if car == null or state.seat != 0 or r.kind != Protocol.CAR:
		return then
	var ping: float = board.get(my_eid, {}).get("ping", 0) * 0.001 * RATE
	var near := smoothstep(34.0, 14.0, r.pos.distance_to(car.pos))
	return then + (NetConfig.INTERP_TICKS + minf(ping, 12.0)) * near


## The jolt of a parachute, and of the ground.
func _feel_the_fall() -> void:
	if state.open > 0.0 and prev.open <= 0.0:
		_shake = maxf(_shake, 0.45)
		Pad.rumble(0.5, 0.8, 0.4)
	if state.landed > 7.0 and not state.swims:
		var how := state.landed
		if how < FootMotor.TUMBLES: # a body that tumbles makes its own noise
			sfx.thud(state.pos, how * 0.45)
		_shake = maxf(_shake, clampf(how / 26.0, 0.0, 0.8))
		Pad.rumble(clampf(how / 18.0, 0.2, 1.0), clampf(how / 14.0, 0.2, 1.0), 0.18)


## The part of a tick that is worked out here and on the server alike. `ago` is how
## many ticks back the command was given.
func _step(cmd: InputCmd, ago := 0) -> PlayerSim.Shot:
	var around: Array[CarState] = []
	var near: Array[Remote] = []
	var flies := car != null and AirDB.is_air(car.model)
	for r: Remote in remotes.values():
		if r.kind != Protocol.CAR or r == my_car or r.pos.distance_squared_to(state.pos) > (900.0 if not flies and r.model < AirDB.FIRST else 2500.0): # no two of them are longer than that
			continue
		if state.car != 0:
			if car != null and CarMotor.may_touch(car, r.cs):
				near.append(r)
		elif CarMotor.near(r.cs, state.pos):
			if r.last.flags & Protocol.V_DRIVEN: # where it was for this command
				r.sample(_time_for(r, server_time - NetConfig.INTERP_TICKS) - ago)
			around.append(r.cs)
	if state.car != 0 and state.seat != 0 and my_car != null:
		car = my_car.cs
	var shot := PlayerSim.step(state, car, cmd, plan, DT, around)
	if state.pierces != 0 and my_car != null:
		_break_mine(state.pierces)
	if car != null and state.seat == 0 and state.alive:
		for r in near:
			r.sample(_time_for(r, server_time - NetConfig.INTERP_TICKS) - ago)
			CarMotor.collide(car, r.cs.clone(), not r.last.lies and (car.vel - r.cs.vel).length() < 4.5)
	return shot


func _send_commands() -> void:
	var w := Protocol.writer(Protocol.C_INPUT)
	w.put_u32(_newest)
	w.put_u32(_before)
	w.put_u32(_pending[-1].seq)
	var n := mini(_pending.size(), NetConfig.INPUT_REDUNDANCY)
	w.put_u8(n)
	for k in n:
		_pending[-1 - k].write(w)
	transport.send(NetTransport.SERVER_PEER, w.data_array, false)


## Compare what the server says with what we had predicted for the same command. If
## it differs, start from the server's state and run the unanswered commands again.
func _reconcile() -> void:
	if _srv == null:
		return
	var srv := _srv
	var srv_car := _srv_car
	_srv = null
	while not _pending.is_empty() and _pending[0].seq <= _srv_ack:
		_pending.pop_front()
	var was: Variant = _predicted.get(_srv_ack)
	for seq: int in _predicted.keys():
		if seq <= _srv_ack:
			_predicted.erase(seq)
	if srv.car != 0 and not srv.alive and not state.alive: # a car goes on without those who died in it
		state = srv
		car = srv_car
		my_car = remotes.get(srv.car)
		prev.copy_from(state)
		prev_car = car.clone()
		return
	if srv.spawns != state.spawns and (srv.pos.distance_to(state.pos) > 60.0 or plan.home_at(srv.pos) != plan.home_at(state.pos)):
		hud.blink()
	if was != null and was[1] != null and srv_car != null and car != null and state.seat == 0 and srv.car == state.car:
		_tank_up(srv_car.fuel - was[1].fuel)
		car.fills = srv_car.fills
	var moved := srv.spawns != state.spawns or srv.alive != state.alive or srv.car != state.car or srv.seat != state.seat
	if was != null and not moved and not was[0].differs(srv) and (srv.seat != 0 or was[1] == null or srv_car == null or not was[1].differs(srv_car)):
		state.health = srv.health
		return
	var old := car.pos if car != null and state.seat == 0 else state.pos
	var old_rot := car.rot if car != null and state.seat == 0 else Quaternion.IDENTITY
	var died := state.alive and not srv.alive
	var entered := srv.car != state.car
	if entered and srv.car == 0 and flies():
		_left = state.car
		_left_t = 1.0
	state = srv
	if srv.car == 0:
		car = null
	elif srv.seat == 0:
		car = srv_car
	my_car = remotes.get(srv.car)
	for k in _pending.size():
		var cmd := _pending[k]
		_step(cmd, _pending.size() - k)
		_predicted[cmd.seq] = [state.clone(), car.clone() if car != null and state.seat == 0 else null]
	if moved or was == null:
		prev.copy_from(state)
		prev_car = car.clone() if car != null else null
		_offset = Vector3.ZERO
		_turn_offset = Quaternion.IDENTITY
		if entered:
			_look_idle = 9.0
		if died:
			sfx.flat("bad")
			_shake = 0.6
			Pad.rumble(1.0, 1.0, 0.6)
		return
	var now := car.pos if car != null and state.seat == 0 else state.pos
	var error := old.distance_to(now)
	if error > 0.005:
		stat_corrections += 1
		if CmdArgs.has("hitch-log"):
			var close := 1e9
			for r: Remote in remotes.values():
				if r.kind == Protocol.CAR and r != my_car:
					close = minf(close, r.pos.distance_to(state.pos))
			print("MISPREDICT ack %d pending %d  off %.3f m  %s  nearest car %.1f m  foot %.3f  %s" % [_srv_ack, _pending.size(), error, "drives" if car != null else "on foot", close, was[0].pos.distance_to(srv.pos),
					"car pos %.4f yaw %.4f vel %.3f" % [was[1].pos.distance_to(srv_car.pos), absf(was[1].yaw - srv_car.yaw), was[1].vel.distance_to(srv_car.vel)] if was[1] != null and srv_car != null else ""])
		stat_correction_sum += error
		stat_correction_max = maxf(stat_correction_max, error)
	if error < 5.0:
		_offset += old - now
		prev.pos += now - old
		if prev_car != null and car != null:
			prev_car.pos += now - old
			var off := (old_rot * car.rot.inverse()).normalized()
			_turn_offset = (_turn_offset * off).normalized()
			prev_car.lie((off.inverse() * prev_car.rot).normalized())
	else:
		prev.copy_from(state)
		prev_car = car.clone() if car != null else null
		_offset = Vector3.ZERO


## What the engine burns both sides work out, but what a pump puts in only the server knows.
func _tank_up(more: float) -> void:
	if absf(more) < 0.0000001:
		return
	car.fuel = clampf(car.fuel + more, 0.0, 1.0)
	for seq: int in _predicted:
		if _predicted[seq][1] != null:
			_predicted[seq][1].fuel = clampf(_predicted[seq][1].fuel + more, 0.0, 1.0)


## How much is in the tank, for whoever sits in it.
func _see_gauge(cs: CarState) -> void:
	var runs := cs != null and cs.fills
	if runs and not fills:
		filled_from = cs.fuel
		pays_gas = Pumps.price_at(plan, cs, server_time)
		sfx.at("fuel_in", cs.pos + Vector3(0, 1, 0), 4.0)
	elif fills and not runs and cs != null:
		sfx.at("fuel_out", cs.pos + Vector3(0, 1, 0), 2.0)
	fills = runs
	fuel = cs.fuel if cs != null else 1.0


# ------------------------------------------------------------ keys

func _unhandled_input(event: InputEvent) -> void:
	if not in_game or paused:
		return
	var motion := event as InputEventMouseMotion
	if motion != null and hud.fitting() and motion.button_mask & MOUSE_BUTTON_MASK_LEFT:
		_spun += motion.relative.x * 0.012
	if motion != null and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		if hud.wheel.visible:
			hud.wheel.point(motion.relative)
			return
		var k := 0.0024 * Settings.sensitivity * lerpf(1.0, 0.6, _aim_t) * (0.3 if scoped else 1.0)
		_yaw = wrapf(_yaw - motion.relative.x * k, -PI, PI)
		_pitch = clampf(_pitch - motion.relative.y * k, -1.25, 1.0)
		_look_idle = 0.0
	var button := event as InputEventMouseButton
	if button != null and button.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not hud.wants_mouse():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		return
	if button != null and button.pressed:
		match button.button_index:
			MOUSE_BUTTON_LEFT:
				if not hud.wheel.visible:
					_presses |= InputCmd.FIRE
			MOUSE_BUTTON_WHEEL_UP:
				_next_weapon(-1)
			MOUSE_BUTTON_WHEEL_DOWN:
				_next_weapon(1)
	var pad := event as InputEventJoypadButton
	if pad != null and pad.pressed and not Pad.menu:
		_pad_button(pad.button_index)
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	match key.physical_keycode:
		KEY_F:
			_presses |= InputCmd.USE
		KEY_P:
			switch_cruise()
		KEY_E:
			_take_or_shop()
		KEY_Q:
			if has_jets():
				_presses |= InputCmd.LEAP
		KEY_C:
			_zoom = (_zoom + 1) % 3
		KEY_CTRL:
			_sneak()
		KEY_L:
			_switch_lights()
		KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8:
			if not hud.shop_open():
				_pick_kind(key.physical_keycode - KEY_1)


func _pad_button(button: JoyButton) -> void:
	match button:
		JOY_BUTTON_Y:
			_presses |= InputCmd.USE
		JOY_BUTTON_X: # at the wheel all that has to do with weapons goes with the left shoulder button
			if at_wheel() and (on_boat() or not Pad.down(JOY_BUTTON_LEFT_SHOULDER)):
				switch_cruise()
			else:
				_presses |= InputCmd.RELOAD
		JOY_BUTTON_A:
			if has_jets():
				_presses |= InputCmd.LEAP
		JOY_BUTTON_B:
			_b_takes = not has_jets() or hud.offers_something()
			if _b_takes:
				_take_or_shop()
		JOY_BUTTON_RIGHT_SHOULDER: # the left one is for the weapon wheel too, see there
			if not at_wheel():
				_next_weapon(1)
			elif Pad.down(JOY_BUTTON_LEFT_SHOULDER):
				_presses |= InputCmd.FIRE
		JOY_BUTTON_LEFT_STICK:
			_runs = not _runs
		JOY_BUTTON_RIGHT_STICK:
			_sneak()
		JOY_BUTTON_DPAD_DOWN:
			_zoom = (_zoom + 1) % 3
		JOY_BUTTON_DPAD_LEFT:
			if hud.wheel.visible:
				hud.wheel.turn(-1)
			elif at_wheel() and Pad.down(JOY_BUTTON_LEFT_SHOULDER):
				_next_weapon(-1)
		JOY_BUTTON_DPAD_RIGHT:
			if hud.wheel.visible:
				hud.wheel.turn(1)
			elif at_wheel() and Pad.down(JOY_BUTTON_LEFT_SHOULDER):
				_next_weapon(1)
			else:
				_switch_lights()


func _sneak() -> void:
	_sneaks = not _sneaks and state.car == 0
	if _sneaks:
		_runs = false


func _switch_lights() -> void:
	if state.car != 0 and state.seat == 0:
		_presses |= InputCmd.LIGHTS
		sfx.flat("click", -6.0)


## What there is to choose from, a bit for each weapon: at the wheel one has only one hand
## for it.
func at_hand() -> int:
	if state.car != 0 and not on_boat():
		return CarAim.choice(state.owned, state.seat)
	if not state.carries:
		return state.owned
	var out := 0
	for w in WeaponDB.COUNT:
		if state.owned & (1 << w) and WeaponDB.ONE_HAND[w]:
			out |= 1 << w
	return out


func at_wheel() -> bool:
	return state.car != 0 and state.seat == 0


## At the wheel of the Firetail, see JetDrive.
func has_jets() -> bool:
	return at_wheel() and car != null and car.model == CarDB.FIRETAIL and not car.dead


## At the wheel of a patrol car, and somebody needs the police.
func on_a_call() -> bool:
	return at_wheel() and car != null and my_car != null and car.model == CarDB.POLICE and board.has(my_eid) and board[my_eid].badge and task != null and not task.marks.is_empty()


## In something that is no car: there one has both hands full, and does not shoot.
func on_boat() -> bool:
	return state.car != 0 and car != null and CarDB.is_craft(car.model)


## Whether that is a plane or a helicopter.
func flies() -> bool:
	return state.car != 0 and car != null and AirDB.is_air(car.model)


## Who is at the same job, or in one's crew: one sees their names from far away.
func is_mate(eid: int) -> bool:
	return crew.has(eid) or job_with.has(eid) or task != null and task.with.has(eid)


## The last one who asks me along, or 0 if nobody does, or has for so long that one will not
## answer any more without opening the menu.
func asks_me() -> int:
	return asked.keys()[-1] if not asked.is_empty() and Time.get_ticks_msec() - asked_at < 40000 else 0


## What it is they ask, in words.
func asks_what(eid: int) -> String:
	var who: String = names.get(eid, "Somebody")
	match asked[eid]:
		Protocol.ASKS_CARGO:
			return "%s has cargo and invites you along" % who
		Protocol.ASKS_RIDER:
			return "%s has a passenger and invites you along" % who
	return "%s invites you: %s" % [who, offers[asked[eid]].title] if offers.has(asked[eid]) else "%s wants you in their crew" % who


## Whether one has cargo, or a passenger to look after. The key is for that then.
func carries() -> bool:
	return has_job and job_mine


## Whether that is the cargo which one of us has lost.
func is_lost(d: Dictionary) -> bool:
	return job_kind == Protocol.DROPPED and not d.is_empty() and not d.person and d.pos.distance_to(job_goal) < 1.0


## Whether the car with the cargo in it is on its way: one sits in it, or one of us drives it.
func with_case() -> bool:
	return job_led or state.car != 0 and state.car == job_car


## Where the car is that has the cargo in its trunk.
func place_of_case() -> Vector3:
	return remotes[job_car].pos if remotes.has(job_car) else job_at


## The number of the car whose trunk one stands at, or 0, see Runs.trunk_at.
func trunk_near() -> int:
	var best := 0
	var least := INF
	if state.car != 0 or not state.alive:
		return 0
	for r: Remote in remotes.values():
		if r.kind != Protocol.CAR or r.last == null or r.locked() or CarDB.is_craft(r.model) or r.pos.distance_squared_to(state.pos) > 64.0 or not CarMotor.at_trunk(r.cs, state.pos):
			continue
		if r.last.flags & Protocol.V_DRIVEN and not remotes.values().any(func(q: Remote) -> bool: return q.in_car() and q.last.car == r.eid and q.last.seat == 0):
			continue # one of those in traffic
		var off := CarMotor.trunk(r.cs).distance_squared_to(state.pos)
		if off < least:
			least = off
			best = r.eid
	return best


## Whether others can come along to what one is at.
func can_invite() -> bool:
	return has_job and task == null or task != null and offers.has(task.offer) and offers[task.offer].group in [JobOffer.MISSION, JobOffer.HEIST, JobOffer.RIVALS] and offers[task.offer].most > 1


## Whether one is about to shoot out of a car.
func aims_in_car() -> bool:
	return state.car != 0 and not on_boat() and state.alive and state.busy <= 0.0 and CarAim.usable(state.slot, state.seat) and CarAim.wants(state.held, state.seat)


## The next one of those one has, round and round. With the weapon wheel open, only of
## the kind it points at.
func _next_weapon(by: int) -> void:
	if hud.wheel.visible:
		hud.wheel.turn(by)
	elif state.alive:
		_pick = WeaponDB.beside(at_hand(), _pick if _pick >= 0 else state.slot, by)


## One of a kind, or the next one of it if such a one is in hand already.
func _pick_kind(kind: int) -> void:
	var had := WeaponDB.had(at_hand(), kind)
	if had.is_empty() and not WeaponDB.had(state.owned, kind).is_empty():
		_needs_both()
	if had.is_empty() or not state.alive:
		return
	_pick = had[(had.find(state.slot) + 1) % had.size()]


## The weapon wheel is there while its key is held. A short press takes the last weapon
## in hand again, or on the controller the one before.
func _hold_wheel(delta: float) -> void:
	var by_key := Input.is_physical_key_pressed(KEY_TAB)
	var by_pad := Pad.down(JOY_BUTTON_LEFT_SHOULDER) and not at_wheel() # there that aims
	if (by_key or by_pad) and state.alive and not paused and not typing and autopilot == null:
		_wheel_for = maxf(_wheel_for, 0.0) + delta
		_wheel_pad = by_pad
		if _wheel_for > 0.16 and not hud.wheel.visible:
			hud.wheel.open()
	elif _wheel_for >= 0.0:
		if hud.wheel.visible:
			if hud.wheel.choice() >= 0 and not paused:
				_pick = hud.wheel.choice()
			hud.wheel.visible = false
		elif state.alive and not paused:
			if _wheel_pad:
				_next_weapon(-1)
			elif at_hand() & (1 << _last_weapon):
				_pick = _last_weapon
		_wheel_for = -1.0


func _needs_both() -> void:
	if Time.get_ticks_msec() - _told_why > 6000:
		_told_why = Time.get_ticks_msec()
		if state.car == 0:
			hud.note("That takes both hands. Put the case down first.", Protocol.NOTE_PLAIN)
			return
		hud.note("At the wheel you have one hand for a weapon: a pistol, a revolver, a knife or grenades.", Protocol.NOTE_PLAIN)


func _take_or_shop() -> void:
	if hud.shop_open() or hud.shop_near() >= 0 and hud.shop_near() not in Stores.DESKS and not carries() and not occupied() and (task == null or task.key == ""):
		hud.toggle_shop()
	else:
		_presses |= InputCmd.TAKE


func _read_keys() -> InputCmd:
	var cmd := InputCmd.new()
	cmd.yaw = _yaw
	cmd.pitch = _pitch
	var pressed := _presses
	_presses = 0
	if _pick >= 0:
		cmd.buttons |= InputCmd.PICK * (_pick + 1)
		_pick = -1
	if paused or typing or hud.fitting():
		if hud.mods.visible: # it stays where it is
			cmd.buttons |= InputCmd.JUMP
		return cmd
	var k := func(code: Key) -> bool: return Input.is_physical_key_pressed(code)
	var move := Vector2(float(k.call(KEY_D)) - float(k.call(KEY_A)), float(k.call(KEY_W)) - float(k.call(KEY_S)))
	var drives := at_wheel()
	var pilots := drives and flies()
	var mouse := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not hud.wheel.visible
	if mouse and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		cmd.buttons |= InputCmd.FIRE
	if mouse and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		cmd.buttons |= InputCmd.AIM
	if k.call(KEY_SPACE):
		cmd.buttons |= InputCmd.JUMP
	if k.call(KEY_SHIFT):
		cmd.buttons |= InputCmd.SPRINT
	if k.call(KEY_R):
		cmd.buttons |= InputCmd.RELOAD
	if k.call(KEY_H):
		cmd.buttons |= InputCmd.HORN
	if drives:
		cmd.lean = roundi((float(k.call(KEY_SHIFT)) - float(k.call(KEY_CTRL))) * 127.0)
	if has_jets(): # there that key is for those
		cmd.lean = roundi((float(k.call(KEY_UP)) - float(k.call(KEY_DOWN) or k.call(KEY_CTRL))) * 127.0)
		if k.call(KEY_Q):
			cmd.buttons |= InputCmd.LEAP
	if pilots:
		cmd.buttons &= ~(InputCmd.FIRE | InputCmd.AIM)
		pressed &= ~InputCmd.FIRE
		_read_stick(cmd, k)
	else:
		_stick = Vector2.ZERO
	if not Pad.menu:
		move += _read_pad(cmd, drives) if not pilots else _pad_flies(cmd)
	cmd.buttons |= pressed
	if _sneaks:
		if state.car != 0 or state.swims or not state.alive or state.down > 0.0 or cmd.buttons & InputCmd.JUMP or cmd.buttons & InputCmd.SPRINT and move.length() > 0.1:
			_sneaks = false
		else:
			cmd.buttons |= InputCmd.SNEAK
	if state.car != 0:
		_aim_from_car(cmd)
	elif cmd.buttons & (InputCmd.AIM | InputCmd.FIRE) or state.wind > 0.0:
		# The crosshair belongs to the camera, the gun to the shoulder: aim the one
		# at what the other points at, and keep walking the way the camera looks.
		var to := _aim_point() - PlayerSim.eye(state, car)
		if to.length() > 1.2:
			cmd.yaw = atan2(-to.x, -to.z)
			cmd.pitch = atan2(to.y, Vector2(to.x, to.z).length())
		move = move.rotated(angle_difference(cmd.yaw, _yaw))
	move = move.limit_length(1.0) if not drives else move.clamp(-Vector2.ONE, Vector2.ONE)
	cmd.move_x = roundi(move.x * 127.0)
	cmd.move_y = roundi(move.y * 127.0)
	_gas = maxf(move.y, 0.0) if drives else 0.0
	return cmd


## The stick of a plane on the keyboard: the arrows, or 8, 4, 5 and 6 of the number pad, down
## to pull its nose up. A key is all or nothing, so it takes a moment to get there.
func _read_stick(cmd: InputCmd, k: Callable) -> void:
	var to := Vector2(float(k.call(KEY_RIGHT) or k.call(KEY_KP_6)) - float(k.call(KEY_LEFT) or k.call(KEY_KP_4)),
			float(k.call(KEY_UP) or k.call(KEY_KP_8) or k.call(KEY_SHIFT)) - float(k.call(KEY_DOWN) or k.call(KEY_KP_5) or k.call(KEY_KP_2) or k.call(KEY_CTRL)))
	_stick.x = move_toward(_stick.x, to.x, DT * (3.5 if to.x != 0.0 else 7.0))
	_stick.y = move_toward(_stick.y, to.y, DT * (3.0 if to.y != 0.0 else 7.0))
	cmd.roll = roundi(_stick.x * 127.0)
	cmd.lean = roundi(_stick.y * 127.0)


## And on the controller. Gives back the rudder and the throttle.
func _pad_flies(cmd: InputCmd) -> Vector2:
	var stick := Pad.stick(true)
	_runs = false
	if Pad.down(JOY_BUTTON_A):
		cmd.buttons |= InputCmd.JUMP
	if Pad.down(JOY_BUTTON_LEFT_STICK):
		cmd.buttons |= InputCmd.HORN
	cmd.roll = clampi(cmd.roll + roundi(signf(stick.x) * pow(absf(stick.x), 1.5) * 127.0), -127, 127)
	cmd.lean = clampi(cmd.lean - roundi(signf(stick.y) * pow(absf(stick.y), 1.5) * 127.0), -127, 127)
	return Vector2(float(Pad.down(JOY_BUTTON_RIGHT_SHOULDER)) - float(Pad.down(JOY_BUTTON_LEFT_SHOULDER)), Pad.trigger(false) - Pad.trigger(true))


## The same out of a car. Where shots begin there goes by where they go, so that is found
## in two steps.
func _aim_from_car(cmd: InputCmd) -> void:
	blocked = false
	if car == null or not state.alive or on_boat() or not CarAim.wants(cmd.buttons, state.seat) and state.wind <= 0.0:
		return
	if not CarAim.usable(state.slot, state.seat) and CarAim.first(state) < 0 and state.owned > 1 and state.seat == 0:
		_needs_both()
	var goal := _aim_point()
	for again in 2:
		var way := CarAim.way(car.model, state.seat, state.slot, CarAim.to_car(car, cmd.yaw, cmd.pitch))
		blocked = way.blocked
		var to := goal - CarAim.to_world(car, way.at)
		if to.length() > 1.5:
			cmd.yaw = atan2(-to.x, -to.z)
			cmd.pitch = clampf(atan2(to.y, Vector2(to.x, to.z).length()), -1.5, 1.5)


## The controller's share of a command. Gives back where to walk, or wheel and pedals.
func _read_pad(cmd: InputCmd, drives: bool) -> Vector2:
	var stick := Pad.stick(true)
	var right := Pad.trigger(false)
	var left := Pad.trigger(true)
	var shoots := drives and Pad.down(JOY_BUTTON_LEFT_SHOULDER)
	if shoots:
		cmd.buttons |= InputCmd.AIM
	if Pad.down(JOY_BUTTON_RIGHT_SHOULDER) and drives:
		cmd.buttons |= InputCmd.FIRE if shoots else InputCmd.JUMP
	if Pad.down(JOY_BUTTON_A):
		cmd.buttons |= InputCmd.JUMP if not has_jets() else InputCmd.LEAP
	if has_jets() and Pad.down(JOY_BUTTON_B) and not _b_takes:
		cmd.buttons |= InputCmd.SPRINT
	if drives:
		_runs = false
		if Pad.down(JOY_BUTTON_LEFT_STICK):
			cmd.buttons |= InputCmd.HORN
		cmd.lean = clampi(cmd.lean - roundi(stick.y * 127.0), -127, 127)
		# Fine near the middle, for a long bend at speed.
		return Vector2(signf(stick.x) * pow(absf(stick.x), 1.5), right - left)
	if hud.wheel.visible:
		return Vector2(stick.x, -stick.y)
	if right > 0.35:
		cmd.buttons |= InputCmd.FIRE
	if left > 0.35:
		cmd.buttons |= InputCmd.AIM
	if stick.length() < 0.4 or left > 0.35:
		_runs = false
	if _runs:
		cmd.buttons |= InputCmd.SPRINT
		stick = stick.normalized()
	return Vector2(stick.x, -stick.y)


## The right stick, every frame and not every tick, so that it turns smoothly.
func _pad_look(delta: float) -> void:
	if not Pad.active or Pad.menu or paused or autopilot != null or not state.alive:
		return
	var stick := Pad.stick(false)
	if hud.wheel.visible:
		hud.wheel.lean(stick)
		return
	var aims := state.held & InputCmd.AIM != 0 and (state.car == 0 or aims_in_car())
	var out := stick.length()
	_full_tilt = _full_tilt + delta if out > 0.95 and not aims else 0.0
	var speed := Vector2(3.0, 2.0) * Settings.stick_speed * lerpf(1.0, 0.5, _aim_t)
	speed.x *= 1.0 + 0.7 * smoothstep(0.25, 0.6, _full_tilt) # all the way round
	var turn := -stick * pow(out, 0.8) * speed * delta * (0.3 if scoped else 1.0)
	if Settings.invert_look:
		turn.y = -turn.y
	if (not at_wheel() or aims) and WeaponDB.HOW[state.slot] == WeaponDB.BULLET and Settings.aim_help:
		var help := _help.step(cam.global_transform, _in_sight(), aims, out > 0.0 or Pad.stick(true) != Vector2.ZERO, delta)
		turn *= help.z
		_help.turned(turn)
		turn += Vector2(help.x, help.y)
	if out > 0.0:
		_look_idle = 0.0
	_yaw = wrapf(_yaw + turn.x, -PI, PI)
	_pitch = clampf(_pitch + turn.y, -1.25, 1.0)


## Whoever stands near the middle of the picture with nothing in between.
func _in_sight() -> Dictionary:
	var found := {}
	var from := cam.global_position
	var ahead := -cam.global_basis.z
	for eid: int in remotes:
		var r: Remote = remotes[eid]
		if r.kind != Protocol.PERSON or not r.alive() or r.in_car():
			continue
		var chest := r.pos + Vector3(0, 1.15, 0)
		var to := chest - from
		var dist := to.length()
		if dist < AimHelp.REACH and dist > 1.0 and to.dot(ahead) > dist * 0.98 and plan.ray(from, to / dist, dist) >= dist - 0.4:
			found[eid] = chest
	return found


## What the middle of the picture shows.
func _aim_point() -> Vector3:
	var from := cam.global_position
	var dir := -cam.global_basis.z
	# Nothing between the camera and the player counts.
	var skip := maxf((PlayerSim.eye(state, car) - from).dot(dir), 0.0)
	from += dir * skip
	var best := plan.ray(from, dir, 150.0)
	for r: Remote in remotes.values():
		var foot := r.pos if r.kind != Protocol.CAR else CarMotor.foot(r.cs)
		var s := Vector4(foot.x, foot.y, foot.z, r.yaw)
		if r.kind == Protocol.PERSON and r.alive() and not r.in_car():
			best = minf(best, GameServer._ray_person(from, dir, s, 0.32))
		elif r.kind == Protocol.CAR and r != my_car:
			best = minf(best, GameServer._ray_car(from, dir, s, r.model))
	return from + dir * best


# ------------------------------------------------------------ every frame

func _process(delta: float) -> void:
	if not in_game:
		return
	_keep_body(delta)
	_time_frame()
	var f := Engine.get_physics_interpolation_fraction()
	var now := server_time + f
	var then := now - NetConfig.INTERP_TICKS
	_offset *= exp(-10.0 * delta)
	_turn_offset = _turn_offset.slerp(Quaternion.IDENTITY, 1.0 - exp(-10.0 * delta)).normalized()
	var drives := car != null and state.seat == 0 and state.alive
	if _seats_due or _sat != Vector2i(state.car, state.seat):
		_who_sits_where()
	for r in _glass_due:
		_watch_glass(r)
	_glass_due.clear()
	_left_t = maxf(_left_t - delta * 0.4, 0.0)
	var riders: Array[Remote] = [] # whoever is in a car is drawn once that has its place
	for r: Remote in remotes.values():
		if r == my_car and drives or r.rests(_seen_frames):
			continue
		if r.rides():
			riders.append(r)
			continue
		r.exact = false
		r.sample(_time_for(r, then) if r.eid != _left or _left_t <= 0.0 else _past_of(r, then))
		r.draw(plan, delta, cam.global_position)
	if drives and my_car != null and prev_car != null:
		my_car.pos = prev_car.pos.lerp(car.pos, f) + _offset
		my_car.rot = _turn_offset * prev_car.rot.slerp(car.rot, f)
		my_car.lies = true
		my_car.vel = car.vel
		my_car.steer = car.steer
		my_car.power = car.power
		my_car.cs.copy_from(car)
		my_car.cs.pos = my_car.pos
		my_car.cs.lie(my_car.rot)
		my_car.exact = true
		my_car.yaw = my_car.cs.yaw
		if my_car.last != null:
			my_car.last.flags = my_car.last.flags & ~Protocol.V_BRAKES | (Protocol.V_BRAKES if car.brakes else 0)
			my_car.last.slides = car.slides
			my_car.last.jets = int(car.boosts) | int(car.trick != JetDrive.NONE) << 1
		my_car.draw(plan, delta, cam.global_position)
	for r in riders:
		r.sample(then)
		r.draw(plan, delta, cam.global_position)
	_draw_me(delta, f)
	flights.follow(f, delta)
	_hands()
	_hold_wheel(delta)
	_pad_look(delta)
	_place_camera(delta, f)
	world.follow(cam.global_position)
	# Near here the server says which cars are parked; further off they are painted in.
	Looks.material("car_many").set_shader_parameter("me_at", Vector2(state.pos.x, state.pos.z))
	# The sun does not move that fast.
	_since_light += delta
	if _since_light > 0.06:
		world.set_time(now, _since_light)
		_since_light = 0.0
	_lights.follow(_cars, my_car, cam, Day.dark_at(now), delta)
	signals.follow(cam.global_position, now, delta)
	price_signs.follow(cam.global_position, now, delta)
	glazing.follow(cam.global_position, Day.dark_at(now), delta)
	home_view.follow(cam.global_position, Day.dark_at(now), delta)
	beach_view.follow(cam.global_position, now, _cars, delta)
	hideout.follow(cam.global_position, delta)
	jets.follow(_cars, cam.global_position, delta)
	water_sounds.follow(cam.global_position, delta)
	_smoke(delta)
	wakes.follow(_cars, cam.global_position, delta)
	_sounds(delta)
	_find_goal()
	works = minf(works + delta / works_for, 1.0) if works_for > 0.0 else 0.0
	var by := Guide.ROAD
	if flies() or state.car == 0 and state.alive and (FootMotor.rushes(state) or state.open > 0.0):
		by = Guide.AIR
	elif on_boat():
		by = Guide.SEA
	_go_after(delta)
	if guide.marked and not _cruise_known and not paused and at_wheel() and state.busy <= 0.0 and cruise == null and autopilot == null:
		_cruise_known = true
		hud.note("%s switches on the autopilot, which takes you to your waypoint." % Pad.key("cruise"), Protocol.NOTE_PLAIN)
	if guide.follow(state.pos, car.yaw if car != null else INF, bound, bound_for, delta, by):
		sfx.flat("good", -8.0)


## Whether I am at something that leaves no time for stores and garages.
func occupied() -> bool:
	return task != null and not task.free


## Where what I am at leads. A task goes before cargo.
func _find_goal() -> void:
	bound = has_job
	bound_for = job_goal if job_kind != Protocol.STOWED or with_case() else place_of_case()
	if task != null:
		var m := task.goal()
		bound = m != null
		if bound:
			bound_for = place_of(m)


## Where a mark is by now: with what it moves along with, if that is near enough to see.
func place_of(m: JobTask.Mark) -> Vector3:
	if m.eid != 0:
		if remotes.has(m.eid):
			var r: Remote = remotes[m.eid]
			return remotes[r.last.car].pos if r.in_car() and remotes.has(r.last.car) else r.pos
		if board.has(m.eid):
			var at: Vector3 = board[m.eid].at
			return Vector3(at.x, plan.ground(at.x, at.z).x, at.z)
	return m.at


## Where another player is: exactly if they are near enough to be seen, and otherwise where
## they were at the last full second.
func place_of_player(eid: int) -> Vector3:
	var m := JobTask.Mark.new()
	m.eid = eid
	return place_of(m)


## The waypoint is a player and moves with them. Once a second is often enough for that.
func _go_after(delta: float) -> void:
	_after_due -= delta
	if guide.after == 0 or _after_due > 0.0:
		return
	_after_due = 1.0
	if board.has(guide.after):
		guide.moved(place_of_player(guide.after))
	elif not board.is_empty():
		guide.clear_mark()
		hud.note("The player your waypoint followed has left.", Protocol.NOTE_PLAIN)


## Somebody who waits may still be walking to where they will stand.
func place_of_drop(eid: int) -> Vector3:
	return remotes[eid].pos if (drops[eid].person or drops[eid].trunk) and remotes.has(eid) else drops[eid].pos


## Seats next to and behind one at the wheel in which nobody sits.
func free_seats() -> int:
	var n: int = CarDB.SEATS[car.model] - 1 if car != null else 0
	for r: Remote in remotes.values():
		if r.kind == Protocol.PERSON and r.in_car() and r.last.car == state.car:
			n -= 1
	return n


## The plane one has just jumped out of goes over from where it was for its pilot into the
## past in which one sees everything else, and does not jump back there.
func _past_of(r: Remote, then: float) -> float:
	var ping: float = board.get(my_eid, {}).get("ping", 0) * 0.001 * RATE
	return then + (NetConfig.INTERP_TICKS + minf(ping, 12.0)) * smoothstep(0.0, 1.0, _left_t)


## Puts the players into the cars they are in.
func _who_sits_where() -> void:
	_seats_due = false
	_sat = Vector2i(state.car, state.seat)
	var seats := {}
	_cars.clear()
	for r: Remote in remotes.values():
		if r.kind == Protocol.CAR:
			_cars.append(r)
		elif r.in_car():
			seats.get_or_add(r.last.car, []).append([r.last.seat, r.look])
	if state.car != 0:
		seats.get_or_add(state.car, []).append([state.seat, me.look])
	for r in _cars:
		r.seat(seats.get(r.eid, []))


## Windows of the car one is in break here at once, and not only when the server says so.
func _break_mine(which: int) -> void:
	if my_car.last != null and which & ~my_car.glass:
		my_car.last.glass |= my_car.glass | which
		_glass_due.append(my_car)


## Windows that were whole a moment ago burst.
func _watch_glass(r: Remote) -> void:
	if r.last == null or CarDB.is_craft(r.model) or r.last.glass & ~r.glass == 0:
		return
	var fresh := r.last.glass & ~r.glass
	r.glass |= r.last.glass
	if r.node == null or r.pos.distance_squared_to(cam.global_position) > 6400.0:
		return
	var panes := CarGlass.panes(r.model)
	for k in CarGlass.MOST:
		if fresh & (1 << k) and not panes[k].is_empty():
			var p: PackedVector3Array = r.node.transform * (panes[k] as PackedVector3Array)
			fx.glass(p, r.vel)
			sfx.at("glass_%d" % randi_range(1, 3), (p[0] + p[2]) * 0.5, 9.0, randf_range(0.94, 1.1))


func _draw_me(delta: float, f: float) -> void:
	me.last.flags = Protocol.PERSON | (Protocol.P_ALIVE if state.alive else 0) | (Protocol.P_SWIMS if state.swims else 0)
	if aims_in_car() if state.car != 0 else state.held & (InputCmd.AIM | InputCmd.FIRE) != 0 or state.wind > 0.0:
		me.last.flags |= Protocol.P_AIMS
	me.last.slot = state.slot if not hud.fitting() else WeaponDB.FISTS
	var takes := WeaponDB.RELOAD[state.slot]
	if state.reload_left <= 0.0 or takes == 0.0:
		me.loads = -1.0
		me.empty = WeaponDB.eats(state.slot) and state.mag[state.slot] == 0
	else:
		me.loads = clampf(1.0 - state.reload_left / takes, 0.0, 0.999)
	me.last.car = state.car
	me.last.seat = state.seat
	me.last.down = state.alive and state.down > FootMotor.GETS_UP
	me.last.sneaks = state.sneaks
	me.last.dives = state.alive and FootMotor.rushes(state)
	me.last.hangs = state.alive and state.open > 0.0
	me.opens = state.open
	me.tips = state.tips
	if state.packed or state.open > 0.0:
		me.last.flags |= Protocol.P_PACKED
	me.last.spawns = state.spawns
	me.pos = prev.pos.lerp(state.pos, f) + _offset
	me.vel = state.vel
	me.yaw = lerp_angle(prev.yaw, state.yaw, f)
	me.pitch = lerpf(state.pitch, 0.0, _fit_t)
	if _fit_t > 0.0: # they look at whoever looks at them
		me.yaw = lerp_angle(me.yaw, _fit_yaw + PI + _spun, smoothstep(0.0, 1.0, _fit_t))
	me.flies = state.alive and state.car == 0 and not state.grounded and not state.swims
	me.draw(plan, delta, cam.global_position)


func _place_camera(delta: float, _f: float) -> void:
	var shoots := aims_in_car()
	var aims := state.held & InputCmd.AIM != 0 and state.car == 0 and state.alive or shoots
	if shoots: # it stays where one looks
		_look_idle = 0.0
	_aim_t = move_toward(_aim_t, 1.0 if aims else 0.0, delta * 6.0)
	_look_idle += delta
	var pivot: Vector3
	var dist: float
	var side := 0.0
	_cam_long = 0.0
	if state.car != 0 and my_car != null and AirDB.is_air(my_car.model):
		var m := my_car.model
		var speed := my_car.vel.length()
		var roof := AirDB.ROOF[m - AirDB.FIRST]
		pivot = my_car.pos + my_car.shown_basis.y * roof * 0.6 + Vector3(0, roof * 0.4 + 0.3, 0)
		_cam_long = AirDB.reach(m)
		dist = [3.5, 5.0, 10.0][_zoom] + _cam_long * ([0.95, 1.25, 1.7][_zoom] as float) + speed * 0.04
		if _look_idle > 1.1 or autopilot != null: # along the line it flies, and not where it is rolled to
			var to := my_car.yaw
			var tilt := -0.2 if AirDB.wings(m) else -0.24
			if not my_car.cs.grounded and speed > 6.0:
				var flat := Vector2(my_car.vel.x, my_car.vel.z).length()
				if flat > speed * 0.3:
					to = atan2(-my_car.vel.x, -my_car.vel.z) if AirDB.wings(m) or flat > 15.0 else to
				else: # straight up or down there is no such line
					to = _yaw
				tilt += clampf(atan2(my_car.vel.y, flat) * 0.75, -0.9, 0.7) if AirDB.wings(m) else clampf(my_car.vel.y * 0.02, -0.25, 0.12)
			_yaw = lerp_angle(_yaw, to, 1.0 - exp(-2.6 * delta))
			_pitch = lerpf(_pitch, tilt, 1.0 - exp(-2.2 * delta))
		if my_car.cs.slides and not my_car.cs.grounded: # it is about to stall, and shakes
			_shake = maxf(_shake, 0.3)
	elif state.car != 0 and my_car != null:
		pivot = CarMotor.foot(my_car.cs) + Vector3(0, CarDB.HIGH[my_car.model] + 0.35, 0)
		if CarDB.is_craft(my_car.model):
			_cam_long = maxf(CarDB.HALF_LONG[my_car.model] - 2.5, 0.0)
		elif CarAim.leans(state.slot, state.seat): # over their head
			pivot.y += maxf(CarAim.sill(my_car.model, state.seat).y + 1.15 - CarDB.HIGH[my_car.model] - 0.35, 0.0) * smoothstep(0.0, 1.0, state.out)
		var speed := my_car.vel.length()
		dist = lerpf([5.2, 6.8, 10.0][_zoom] + _cam_long * 1.5 + speed * 0.045, 4.6 + CarDB.HALF_LONG[my_car.model] * 0.4 + speed * 0.02, _aim_t)
		if _look_idle > 1.1 and speed > 1.5 or autopilot != null:
			var to := my_car.yaw + (PI if my_car.vel.dot(my_car.cs.forward()) < -2.0 else 0.0)
			if not my_car.cs.grounded and Vector2(my_car.vel.x, my_car.vel.z).length() > 2.0:
				to = atan2(-my_car.vel.x, -my_car.vel.z) # however it tumbles, look where it flies
			elif not my_car.cs.grounded and my_car.model == CarDB.FIRETAIL: # or if it only goes up, where one looks anyway
				to = _yaw
			_yaw = lerp_angle(_yaw, to, 1.0 - exp(-3.2 * delta))
			_pitch = lerpf(_pitch, -0.16, 1.0 - exp(-2.0 * delta))
		_mod_t = move_toward(_mod_t, 1.0 if hud.mods.visible else 0.0, delta * 2.5)
		if hud.mods.visible:
			_turn_round(delta)
			_yaw = lerp_angle(_yaw, _fit_yaw + _spun, 1.0 - exp(-6.0 * delta))
			_pitch = lerpf(_pitch, -0.14, 1.0 - exp(-6.0 * delta))
		if _mod_t > 0.0: # it goes round the car, and looks past the panel on the right
			var t := smoothstep(0.0, 1.0, _mod_t)
			pivot = pivot.lerp(my_car.pos + Vector3(0, CarDB.HIGH[my_car.model] * 0.5, 0), t)
			dist = lerpf(dist, _off_car().x, t)
			side = lerpf(side, _off_car().y, t)
	else:
		_low_t = move_toward(_low_t, float(state.sneaks), delta * 4.5)
		pivot = me.pos + Vector3(0, 1.62 - 0.36 * smoothstep(0.0, 1.0, _low_t), 0)
		if me.doll != null: # along with the body
			_lies_t = move_toward(_lies_t, 0.0 if state.alive and state.down <= FootMotor.GETS_UP else 1.0, delta * 2.6)
			pivot = pivot.lerp(me.doll.middle + Vector3(0, 0.7, 0), smoothstep(0.0, 1.0, _lies_t))
		else:
			_lies_t = 0.0
		dist = lerpf([2.6, 3.9, 6.0][_zoom], 1.9, _aim_t)
		side = lerpf(0.38, 0.55, _aim_t)
		_falls_t = move_toward(_falls_t, 1.0 if me.last.dives else 0.0, delta * 1.4)
		_hangs_t = move_toward(_hangs_t, 1.0 if me.last.hangs else 0.0, delta * 1.2)
		if _falls_t + _hangs_t > 0.0:
			var f := smoothstep(0.0, 1.0, _falls_t)
			var h := smoothstep(0.0, 1.0, _hangs_t)
			pivot += Vector3(0, -0.5 * f + 1.7 * h, 0)
			dist = maxf(lerpf(dist, [4.2, 5.6, 9.0][_zoom], f), lerpf(dist, [7.5, 10.5, 15.0][_zoom], h))
			side *= 1.0 - maxf(f, h)
			if _look_idle > 1.1 and me.last.hangs:
				_yaw = lerp_angle(_yaw, state.yaw, 1.0 - exp(-2.2 * delta))
				_pitch = lerpf(_pitch, -0.30, 1.0 - exp(-1.6 * delta))
			elif _look_idle > 1.1 and me.last.dives:
				_pitch = lerpf(_pitch, -0.62, 1.0 - exp(-1.6 * delta))
			if me.last.dives:
				_shake = maxf(_shake, 0.22 * clampf(-state.vel.y / FootMotor.FASTEST, 0.0, 1.0))
		if autopilot != null and not hud.fitting():
			_yaw = lerp_angle(_yaw, state.yaw, 1.0 - exp(-3.0 * delta))
		_fit_t = move_toward(_fit_t, 1.0 if hud.fitting() else 0.0, delta * 2.5)
		if hud.fitting():
			_turn_round(delta)
			_yaw = lerp_angle(_yaw, _fit_yaw, 1.0 - exp(-6.0 * delta))
			_pitch = lerpf(_pitch, -0.08, 1.0 - exp(-6.0 * delta))
		if _fit_t > 0.0:
			var t := smoothstep(0.0, 1.0, _fit_t)
			var fit: Vector3 = _FIT[hud.fits.kind]
			pivot = pivot.lerp(me.pos + Vector3(0, fit.x, 0), t)
			dist = lerpf(dist, fit.y, t)
			side = lerpf(side, fit.z, t)
	_scope_t = move_toward(_scope_t, 1.0 if aims and state.slot == WeaponDB.HUNTING and state.reload_left <= 0.0 and me.moves.hold.weapon == WeaponDB.HUNTING and (state.car == 0 or state.out >= 1.0) else 0.0, delta * 5.0)
	scoped = _scope_t >= 1.0 and not hud.wheel.visible
	if scoped:
		pivot = me.pos + Vector3(0, FootMotor.EYE - FootMotor.LOWER * smoothstep(0.0, 1.0, _low_t), 0) if state.car == 0 else me.node.transform * Vector3(0.1, 1.62, 0.05)
		side = 0.0
	var b := Basis.from_euler(Vector3(_pitch, _yaw, 0))
	if at_wheel() and my_car != null and not shoots and not typing and (Pad.down(JOY_BUTTON_RIGHT_STICK) or Input.is_physical_key_pressed(KEY_V)):
		b = Basis.from_euler(Vector3(-0.14, my_car.yaw + PI, 0))
	# Getting in or out, the camera goes along and does not jump.
	if (state.car != 0) != _rode:
		_rode = state.car != 0
		if pivot.distance_squared_to(_pivot) < 100.0:
			_glide = _pivot - pivot
	_glide *= exp(-4.5 * delta)
	pivot += _glide
	_pivot = pivot
	if side > 0.0:
		pivot += b.x * minf(side, maxf(plan.ray(pivot, b.x, side + 0.3) - 0.3, 0.0))
	var room := maxf(plan.ray(pivot, b.z, dist + 0.35) - 0.35, 0.25)
	if state.car == 0:
		room = _short_of_hulls(pivot, b.z, room)
	_cam_dist = minf(room, lerpf(_cam_dist, dist, 1.0 - exp(-8.0 * delta)))
	if state.car == 0 or my_car != null and not CarDB.is_craft(my_car.model):
		_cam_dist = _short_of_cars(pivot, b.z, _cam_dist)
	if scoped:
		_cam_dist = 0.0
	var at := pivot + b.z * _cam_dist
	at.y = maxf(at.y, maxf(plan.ground(at.x, at.z, at.y + 0.5).x, Island.WATER_Y) + 0.3)
	var home := plan.home_at(at)
	if home != null and home.in_garage(at): # below its door, which hangs under the ceiling
		at.y = minf(at.y, home.y + home.garage[4] + home.roll.z - 0.05)
	elif Hideout.holds(at, 0.3):
		at.y = minf(at.y, Hideout.PLACE.y + Hideout.DOOR.y - 0.1)
	_shake = maxf(_shake - delta * 1.6, 0.0)
	at += Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * _shake * _shake * 0.35
	cam.global_transform = Transform3D(b, at)
	# The nearer the first thing it can see, the coarser its sense of what is in front of what
	# far away. High up nothing is near but what one flies.
	var high := smoothstep(30.0, 120.0, at.y - maxf(plan.land_y(at.x, at.z), Island.WATER_Y))
	cam.near = lerpf(0.2, clampf((_cam_dist - _cam_long) * 0.4, 0.2, 2.0), high)
	cam.far = WorldView.far()
	cam.fov = lerpf(Settings.fov, Settings.fov * 0.74, _aim_t) + (minf(my_car.vel.length(), 50.0) * 0.18 if state.car != 0 and my_car != null else minf(state.vel.length(), 60.0) * 0.18 * _falls_t)
	if scoped:
		cam.fov = 13.0
	me.node.visible = me.node.visible and _cam_dist > 0.7


## The camera does not end up inside a van that has stopped behind one: it stays on this side of it.
func _short_of_cars(from: Vector3, way: Vector3, reach: float) -> float:
	for r in _cars:
		if r == my_car or CarDB.is_craft(r.model) or r.pos.distance_squared_to(from) > 400.0:
			continue
		var back := r.cs.rot.inverse()
		var start := back * (from - r.cs.pos)
		var goes := back * way
		if not _in_hull(r.model, start + goes * reach):
			continue
		var into := 0.0
		for k in 24:
			if _in_hull(r.model, start + goes * reach * (k + 1) / 24.0):
				into = reach * k / 24.0
				break
		var inside := into + reach / 24.0
		for k in 5:
			var half := (into + inside) * 0.5
			if _in_hull(r.model, start + goes * half):
				inside = half
			else:
				into = half
		reach = maxf(into, 0.25)
	return reach


## Whether that is in a car of that kind or right beside it, as the car has it.
static func _in_hull(model: int, at: Vector3) -> bool:
	return absf(at.x) < CarDB.HALF_WIDE[model] + 0.2 and absf(at.z) < CarDB.HALF_LONG[model] + 0.2 and at.y > -0.2 and at.y < CarShape.top_at(model, at.z / CarDB.HALF_LONG[model] * 0.5 + 0.5) + 0.2


## So that the camera of somebody on a dock does not end up inside a yacht.
func _short_of_hulls(from: Vector3, way: Vector3, reach: float) -> float:
	for r in _cars:
		if not CarDB.is_craft(r.model) or CarDB.HALF_LONG[r.model] < 3.0 or r.pos.distance_squared_to(from) > 900.0:
			continue
		if AirDB.is_air(r.model) and r.pos.y > from.y: # it is up there, and nobody can be inside
			continue
		var top := r.pos.y + CraftDB.tall(r.model)
		var fwd := r.cs.forward()
		var steep := maxf(way.x * way.x + way.z * way.z, 0.0001)
		for ring in CarMotor.rings(r.model):
			var x := from.x - r.pos.x - fwd.x * ring.x
			var z := from.z - r.pos.z - fwd.z * ring.x
			var half := (x * way.x + z * way.z) / steep
			var c := (x * x + z * z - ring.z * ring.z) / steep
			if c <= 0.0 or half * half < c:
				continue
			var t := -half - sqrt(half * half - c)
			if t > 0.0 and t < reach + 0.3 and from.y + way.y * t < top:
				reach = maxf(t - 0.3, 0.25)
	return reach


func _smoke(delta: float) -> void:
	for r: Remote in remotes.values():
		if r.kind != Protocol.CAR or r.last == null:
			continue
		var off := r.pos.distance_squared_to(cam.global_position)
		if r.being_sprayed() and off < 6400.0:
			_spray(r, delta)
		if off > 14400.0 and (off > 810000.0 or not AirDB.is_air(r.model) or r.last.hp >= 45): # a burning plane is seen from afar
			continue
		r.smoke_due -= delta
		if r.smoke_due > 0.0:
			continue
		if AirDB.is_air(r.model):
			_smoke_of_aircraft(r, sqrt(off))
			continue
		if CarDB.is_craft(r.model):
			_smoke_of_craft(r)
			continue
		var deep := plan.wades(r.pos.x, r.pos.z, r.pos.y)
		if deep > 0.06 and r.vel.length() > 2.5:
			r.smoke_due = 0.06
			_fords(r, deep)
			continue
		r.fords = false
		if r.last.hp < 25 and r.last.flags & Protocol.V_DEAD == 0:
			r.smoke_due = 0.07
			var hood := r.pos + r.cs.forward() * CarDB.HALF_LONG[r.model] * 0.7 + Vector3(0, 0.95, 0)
			fx.puff(hood, 0.22, Color(1.0, 0.5, 0.15, 0.8), 0.3, 0.6, Vector3(0, 1.6, 0))
			fx.puff(hood, 0.25, Color(0.15, 0.15, 0.15, 0.55), 1.3, 0.7, Vector3(0.2, 2.0, 0.1))
		elif r.last.hp < 45 or r.last.flags & Protocol.V_DEAD and r.pos.y > Island.WATER_Y:
			r.smoke_due = 0.22
			fx.puff(r.pos + r.cs.forward() * CarDB.HALF_LONG[r.model] * 0.7 + Vector3(0, 1.0, 0), 0.18, Color(0.4, 0.42, 0.43, 0.4), 1.2, 0.6, Vector3(0.1, 1.5, 0.1))
		elif r.last.slides and r.vel.length() > 5.0:
			r.smoke_due = 0.05
			# Smoke of the tyres on a road, and off it whatever lies there.
			var col := Color(0.78, 0.8, 0.8, 0.3)
			match int(plan.look(r.pos.x, r.pos.z, r.pos.y + 1.0).y):
				Island.GRASS, Island.DIRT:
					col = Color(0.5, 0.42, 0.29, 0.35)
				Island.SAND:
					col = Color(0.76, 0.68, 0.5, 0.4)
			for s: float in [-1.0, 1.0]:
				fx.puff(r.pos + r.shown_basis.z * CarDB.BASE[r.model] * 0.5 + r.shown_basis.x * s * 0.7 + Vector3(0, 0.2, 0), 0.16, col, 0.7, 1.1, Vector3(0, 0.5, 0))


## The water of a stream that the wheels throw up.
func _fords(r: Remote, deep: float) -> void:
	var speed := r.vel.length()
	if not r.fords:
		r.fords = true
		sfx.at("splash_2", r.pos, clampf(remap(speed, 3.0, 25.0, -14.0, 0.0), -14.0, 0.0), 1.15)
	var how := clampf(speed / 16.0, 0.15, 1.0)
	for s: float in [-1.0, 1.0]:
		for end: float in [-1.0, 1.0]: # the front wheels throw up most of it
			var much := how * (1.0 if end < 0.0 else 0.55)
			var at := r.pos + r.shown_basis.z * CarDB.BASE[r.model] * 0.5 * end + r.shown_basis.x * s * CarDB.HALF_WIDE[r.model]
			at.y = r.pos.y + deep + 0.05
			var out := r.shown_basis.x * s * (1.2 + 3.2 * much) * randf_range(0.7, 1.2)
			fx.shower(at, 0.13 + 0.16 * much, r.vel * randf_range(0.35, 0.7) + out + Vector3(0, (1.2 + 3.4 * much) * randf_range(0.7, 1.15), 0))


## From its engine, and the spray at the bow of one that is fast.
func _smoke_of_craft(r: Remote) -> void:
	var m := r.model
	var long := CarDB.HALF_LONG[m]
	var dead := r.last.flags & Protocol.V_DEAD != 0
	var engine := r.node.transform * Vector3(0, CarDB.HIGH[m] * 0.4 + 0.3, long * (0.75 if long < 7.0 else 0.2))
	var big := 1.0 + long * 0.08
	if r.last.hp < 25 and not dead:
		r.smoke_due = 0.07
		fx.puff(engine, 0.22 * big, Color(1.0, 0.5, 0.15, 0.8), 0.3, 0.6, Vector3(0, 1.6, 0))
		fx.puff(engine, 0.25 * big, Color(0.15, 0.15, 0.15, 0.55), 1.3, 0.7, Vector3(0.2, 2.0, 0.1))
	elif r.last.hp < 45 or dead and engine.y > Island.WATER_Y:
		r.smoke_due = 0.22
		fx.puff(engine, 0.2 * big, Color(0.4, 0.42, 0.43, 0.4), 1.2, 0.6, Vector3(0.1, 1.5, 0.1))
	var speed := r.vel.length()
	if speed < 5.0 or r.pos.y > Island.WATER_Y + 1.2:
		return
	r.smoke_due = 0.06
	var how := clampf(speed / 24.0, 0.2, 1.0)
	var ahead := long * lerpf(0.55, 0.1, how) # the faster, the further back the water leaves the hull
	var wide := CraftDB.wide_at(m, ahead)
	for s: float in [-1.0, 1.0]:
		var at := r.node.transform * Vector3(s * wide, 0, -ahead)
		at.y = Island.WATER_Y + 0.12
		fx.puff(at, 0.09 + 0.05 * how * big, Color(0.9, 0.95, 0.96, 0.42), 0.45, 0.9 * how, r.vel * 0.55 + r.shown_basis.x * s * (1.2 + 2.6 * how) + Vector3(0, 0.8 + 1.6 * how, 0))


## Smoke from its engine, spray from its floats, and what a rotor blows up from the ground.
func _smoke_of_aircraft(r: Remote, off: float) -> void:
	var m := r.model
	var i := m - AirDB.FIRST
	var dead := r.last.flags & Protocol.V_DEAD != 0
	var wings := AirDB.wings(m)
	var where := Vector3(0, AirDB.NOSE[i] + 0.3, -CarDB.HALF_LONG[m] * 0.75)
	match m:
		CarDB.SHEARWATER: where = Vector3(2.62 if r.eid & 1 else -2.62, 1.8, -2.0)
		CarDB.PEREGRINE: where = Vector3(1.32 if r.eid & 1 else -1.32, 2.4, 3.2)
		CarDB.CONDOR: where = Vector3(4.83 if r.eid & 1 else -4.83, 1.9, -5.0)
		CarDB.GYRFALCON: where = Vector3(0.27 if r.eid & 1 else -0.27, 1.7, 6.0)
	if not wings:
		where = Vector3(0, AirDB.ROOF[i] + 0.2, -CarDB.AHEAD[m] + 1.2)
	var engine := r.node.transform * where
	var big := (1.0 + CarDB.HALF_LONG[m] * 0.08) * clampf(off / 140.0, 1.0, 3.0)
	if r.last.hp < 25 and not dead:
		r.smoke_due = 0.05
		fx.puff(engine, 0.22 * big, Color(1.0, 0.5, 0.15, 0.8), 0.3, 0.6, Vector3(0, 1.0, 0))
		fx.puff(engine, 0.3 * big, Color(0.15, 0.15, 0.15, 0.55), 1.8, 0.8, Vector3(0.2, 1.2, 0.1))
	elif dead: # it burns until nothing is left of it
		if engine.y > Island.WATER_Y:
			r.smoke_due = 0.06 * clampf(off / 140.0, 1.0, 3.0)
			var at := r.node.transform * Vector3(randf_range(-0.6, 0.6), 0.9, randf_range(-0.7, 0.5) * CarDB.HALF_LONG[m])
			fx.puff(at, 0.3 * big, Color(1.0, randf_range(0.42, 0.65), 0.14, 0.85), 0.45, 1.1, Vector3(0, 2.2, 0))
			fx.puff(at + Vector3(0, 0.9, 0), 0.5 * big, Color(0.1, 0.1, 0.1, 0.7), randf_range(3.0, 4.5), 1.1 * sqrt(big), Vector3(randf_range(0.5, 1.0), 4.2, randf_range(-0.2, 0.4)))
	elif r.last.hp < 45:
		r.smoke_due = 0.12
		fx.puff(engine, 0.24 * big, Color(0.3, 0.31, 0.32, 0.45), 1.6, 0.7, Vector3(0.1, 1.2, 0.1))
	var speed := r.vel.length()
	if AirDB.floats(m) and speed > 4.0 and r.pos.y < Island.WATER_Y + 0.7 and r.pos.y > Island.WATER_Y - 1.0:
		r.smoke_due = 0.05
		var how := clampf(speed / 20.0, 0.2, 1.0)
		for s: float in [-1.0, 1.0]:
			var at := r.node.transform * Vector3(s * 1.75, 0, lerpf(-3.4, -0.6, how))
			at.y = Island.WATER_Y + 0.1
			fx.puff(at, 0.1 + 0.05 * how, Color(0.9, 0.95, 0.96, 0.42), 0.5, 1.0 * how, r.vel * 0.5 + r.shown_basis.x * s * (0.8 + 2.0 * how) + Vector3(0, 0.6 + 1.4 * how, 0))
	if m == CarDB.LOCUST and r.last.flags & Protocol.V_HORN and not dead and not r.cs.grounded: # what it is there for
		r.smoke_due = 0.05
		for s: float in [-1.0, 1.0]:
			fx.puff(r.node.transform * Vector3(s * randf_range(1.0, 6.0), 1.0, -0.4), 0.3, Color(0.93, 0.95, 0.94, 0.3), 2.4, 1.3, r.vel * 0.25 + Vector3(0, -2.0, 0))
	if not wings and r.spins > 0.6 and not dead:
		var under := plan.look(r.pos.x, r.pos.z, r.pos.y + 1.0)
		var wet := int(under.y) == Island.WATER or under.x < Island.WATER_Y
		var floor_y := maxf(under.x, Island.WATER_Y)
		var up := r.pos.y - floor_y
		if up < 9.0 and (wet or int(under.y) in [Island.GRASS, Island.DIRT, Island.SAND]):
			r.smoke_due = 0.045
			var a := randf() * TAU
			var out := Vector3(cos(a), 0, sin(a))
			var how := (1.0 - up / 9.0) * smoothstep(0.6, 1.0, r.spins)
			var at := r.pos + out * AirDB.ROTOR[i].y * randf_range(0.5, 0.9)
			at.y = floor_y + 0.2
			fx.puff(at, 0.35, Color(0.9, 0.94, 0.95, 0.3 * how) if wet else Color(0.72, 0.62, 0.45, 0.32 * how), 1.1, 1.2, out * (5.0 + 5.0 * how) + Vector3(0, 0.5, 0))


## What is left of a plane does not just vanish.
func _goes_up_in_smoke(r: Remote) -> void:
	if r.kind != Protocol.CAR or not AirDB.is_air(r.model) or r.last == null or r.last.flags & Protocol.V_DEAD == 0 or r.node == null:
		return
	if r.pos.y < Island.WATER_Y - 2.0 or r.pos.distance_squared_to(cam.global_position) > 250000.0:
		return
	var long := CarDB.HALF_LONG[r.model]
	for k in 9:
		var at := r.node.transform * Vector3(randf_range(-0.5, 0.5) * long * 0.6, randf_range(0.3, 1.6), lerpf(-0.8, 0.8, k / 8.0) * long)
		fx.puff(at, 0.9 + long * 0.09, Color(0.17, 0.17, 0.17, 0.85), randf_range(1.6, 2.6), 0.8, Vector3(randf_range(-0.4, 0.4), 1.5, randf_range(-0.4, 0.4)))


## Everybody who lies about, or is on the way down.
func _dolls() -> Array[Remote]:
	var out: Array[Remote] = []
	for r: Remote in remotes.values():
		if r.doll != null:
			out.append(r)
	if me.doll != null:
		out.append(me)
	return out


## What hands do that load a weapon, as far as it can be heard.
func _hands() -> void:
	for eid: int in names:
		if remotes.has(eid):
			_heard_of(remotes[eid], false)
	_heard_of(me, true)


func _heard_of(r: Remote, mine: bool) -> void:
	var cues := r.moves.hold.cues
	if cues.is_empty():
		return
	if r.pos.distance_squared_to(cam.global_position) < 1600.0:
		for cue: String in cues:
			sfx.handle(cue, r.pos + Vector3(0, 1.2, 0), mine)
	cues.clear()


## Doors of cars, wherever somebody opens or shuts one.
func _door(model: int, at: Vector3, shuts: bool) -> void:
	sfx.door(model, at, shuts)


func _splash(at: Vector3, how: float, large: bool) -> void:
	if at.distance_squared_to(cam.global_position) > 22500.0:
		return
	sfx.at("splash_2" if large else "splash_1", at, clampf(remap(how, 2.0, 14.0, -12.0, 4.0), -12.0, 4.0), 0.85 if large else 1.0)
	fx.splash(at, how, large)


## A parachute opens.
func _opens(whose: Remote) -> void:
	if whose == me or whose.pos.distance_squared_to(cam.global_position) < 90000.0:
		sfx.chute(whose.pos + Vector3(0, 4.0, 0), whose == me)


func _sounds(delta: float) -> void:
	sfx.rain(world.rain_here())
	sfx.pump(fills and not paused, delta)
	sfx.rush(state.vel.length() if me.last.dives and not paused else 0.0, me.last.hangs, delta)
	for r in _dolls():
		for hard in r.doll.thuds:
			sfx.thud(r.doll.middle, hard)
		r.doll.thuds.clear()
	for r: Remote in [me]:
		var speed := Vector2(r.vel.x, r.vel.z).length()
		if r.steps != _steps:
			_steps = r.steps
			if r.moves.on_deck():
				sfx.step(r.node.global_position, Island.PAVING, false)
			elif state.grounded and state.car == 0 and speed > 1.0 and plan.deep_at(r.pos.x, r.pos.z, r.pos.y) > 0.05:
				var top := r.pos + Vector3(0, plan.deep_at(r.pos.x, r.pos.z, r.pos.y), 0)
				sfx.at("splash_1", top, -27.0 if speed < 5.0 else -23.0, 1.7)
				fx.splash(top, speed * 0.3, false)
			elif state.grounded and state.car == 0 and speed > 1.0 and not state.sneaks:
				sfx.step(r.pos, int(plan.look(r.pos.x, r.pos.z, r.pos.y + 1.0).y) if plan.room_at(r.pos) < 0 else Island.PAVING, speed > 5.0)
	_sounds_due -= delta
	if _sounds_due > 0.0:
		return
	_sounds_due = 0.05
	var cars: Array[Sfx.Heard] = []
	for r: Remote in remotes.values():
		if r.kind != Protocol.CAR or r.last == null or r.last.flags & (Protocol.V_DEAD | Protocol.V_DRIVEN) != Protocol.V_DRIVEN:
			continue
		var off := r.pos.distance_to(cam.global_position)
		var air := AirDB.is_air(r.model)
		if off > (420.0 if not air else Sfx.AIR_REACH):
			continue
		var n := Sfx.Heard.new()
		n.eid = r.eid
		n.model = r.model
		n.at = r.pos
		n.off = off
		n.speed = r.vel.length()
		n.gas = _gas if r == my_car else 0.0
		n.still = r == my_car and fuel <= 0.0
		n.siren = r.last.flags & Protocol.V_SIREN != 0
		n.horn = r.last.flags & Protocol.V_HORN != 0
		n.jets = r.last.jets & 1 != 0
		if air:
			n.gas = r.spins
			n.horn = false
			if r != my_car and off > 1.0: # how fast it comes nearer
				n.nears = r.vel.dot(cam.global_position - r.pos) / off
		elif CarDB.is_craft(r.model):
			n.gas = absf(r.power)
		elif r.last.slides and off < 130.0 and (n.speed > 2.5 or n.gas > 0.5) and plan.look(r.pos.x, r.pos.z, r.pos.y + 1.0).y <= Island.LOT:
			var side := absf(r.vel.dot((r.cs.rot * Vector3.RIGHT)))
			var hand := r == my_car and state.held & InputCmd.JUMP != 0
			n.slides = clampf(0.3 + side * 0.07 + (0.3 if hand else 0.0), 0.3, 1.0)
		cars.append(n)
	cars.sort_custom(func(a: Sfx.Heard, b: Sfx.Heard) -> bool: return a.off < b.off)
	sfx.hear(cars)


# ------------------------------------------------------------ packets

func _on_packet(_peer: int, data: PackedByteArray) -> void:
	if data.is_empty():
		return
	var r := Protocol.reader(data)
	var type := r.get_u8()
	if type == Protocol.S_WELCOME:
		_welcome(r)
		return
	if type == Protocol.S_REJECT:
		var why := Protocol.get_text(r)
		if r.get_available_bytes() > 4:
			server_build = BuildInfo.tidy(Protocol.get_text(r))
		_close(why)
		return
	if not in_game:
		return
	match type:
		Protocol.S_SNAPSHOT:
			_snapshot(r, data.size())
		Protocol.S_ENTER:
			var tick := r.get_u32()
			for k in r.get_u8():
				var e := Remote.new()
				e.read_fixed(r, r.get_u8())
				var s := Remote.Sample.read(r, tick)
				e.eid = s.eid
				if remotes.has(s.eid):
					remotes[s.eid].free_node()
				e.push(s)
				if _early.has(s.eid) and _early[s.eid].kind == s.kind:
					e.push(_early[s.eid])
				_early.erase(s.eid)
				e.glass = e.last.glass if not CarDB.is_craft(e.model) else 255
				e.make_node(things)
				e.sample(server_time)
				remotes[s.eid] = e
				_seats_due = true
				if _cases.has(s.eid):
					e.has_in_trunk(_cases[s.eid])
				if state.car == s.eid:
					my_car = e
		Protocol.S_GONE:
			r.get_u32()
			for k in r.get_u8():
				var eid := r.get_u16()
				if remotes.has(eid):
					_goes_up_in_smoke(remotes[eid])
					remotes[eid].free_node()
					remotes.erase(eid)
					_seats_due = true
				if my_car != null and my_car.eid == eid:
					my_car = null
		Protocol.S_ROSTER:
			names.clear()
			for k in r.get_u8():
				var eid := r.get_u16()
				names[eid] = Protocol.get_text(r)
		Protocol.S_BOARD:
			board.clear()
			server_ms = r.get_u8() * 0.1
			for k in r.get_u8():
				var row := {}
				var eid := r.get_u16()
				row.cash = r.get_u32()
				row.ping = r.get_u16()
				var x := r.get_16()
				row.at = Vector3(x, 0, r.get_16())
				var b := r.get_u8()
				row.level = b & 7
				row.cargo = b & 8 != 0
				row.hunted = b & 16 != 0
				row.badge = b & 32 != 0
				board[eid] = row
		Protocol.S_SHOT:
			_their_shot(r)
		Protocol.S_HIT:
			r.get_u16()
			var _harm := r.get_u8()
			var over := r.get_u8() == 1
			stat_hits += 1
			hud.hit(over)
			sfx.flat("hit", 2.0 if over else -4.0)
		Protocol.S_HURT:
			var harm := r.get_u8()
			hud.hurt(Protocol.get_v3(r), harm)
			_shake = maxf(_shake, clampf(harm / 60.0, 0.15, 0.7))
			Pad.rumble(0.4, clampf(harm / 45.0, 0.3, 1.0), 0.22)
			sfx.flat("punch")
		Protocol.S_BOOM:
			var at := Protocol.get_v3(r)
			var big := r.get_u8()
			if flights.ends(r.get_u16(), at):
				_boom(at, big)
		Protocol.S_FLY:
			var f := Flyer.read(r)
			if flights.told(f, my_eid) and f.weapon != WeaponDB.GRENADE:
				sfx.shot(f.weapon, f.pos)
				fx.shot(f.pos, false, 1.8)
				if remotes.has(f.who):
					remotes[f.who].moves.hold.shot()
		Protocol.S_FALL:
			var who := r.get_u16()
			var how := Protocol.get_dir(r) * 40.0
			var b := r.get_u8()
			var high := b / 254.0 if b != Protocol.THROWN else Person.THROWN
			if who == my_eid:
				me.fell(how, high)
			elif remotes.has(who):
				remotes[who].fell(how, high)
		Protocol.S_WEARS:
			var who := r.get_u16()
			var what := r.get_u64()
			var shaped := r.get_u64()
			if who == my_eid:
				wears = what
				me.shaped = shaped
				if hud.fits.visible:
					hud.fits.bought()
				else:
					me.dress(what)
			elif remotes.has(who):
				remotes[who].shaped = shaped
				remotes[who].dress(what)
		Protocol.S_HOLDS:
			var who := r.get_u16()
			var what := r.get_u8()
			if who == my_eid:
				me.carries = what
			elif remotes.has(who):
				remotes[who].carries = what
		Protocol.S_TRUNK:
			var which := r.get_u16()
			var who := r.get_u16()
			var what := r.get_u8()
			if remotes.has(which):
				remotes[which].open_trunk(what >> 1, what & 1 == 1)
				if who == my_eid:
					me.at_trunk(remotes[which].model)
				elif remotes.has(who):
					remotes[who].at_trunk(remotes[which].model)
		Protocol.S_SWING:
			var who := r.get_u16()
			var weapon := r.get_u8()
			if remotes.has(who):
				remotes[who].moves.hold.blow()
				sfx.shot(weapon % WeaponDB.COUNT, remotes[who].pos + Vector3(0, 1.4, 0), -3.0)
		Protocol.S_NOTE:
			var tone := r.get_u8()
			var text := Protocol.get_text(r)
			if text.begins_with("Delivered"):
				stat_delivered += 1
			hud.note(text, tone)
			if tone != Protocol.NOTE_PLAIN:
				sfx.flat("good" if tone == Protocol.NOTE_GOOD else "bad", -4.0)
		Protocol.S_CHAT:
			var who := Protocol.get_text(r)
			hud.chat(who, Protocol.get_text(r))
		Protocol.S_DROPS:
			var old := drops
			drops = {}
			for k in r.get_u8():
				var eid := r.get_u16()
				var at := Protocol.get_v3(r)
				var pay := r.get_u16()
				var what := r.get_u8()
				drops[eid] = {"pos": at, "pay": pay, "tide": what & 15 == Protocol.TIDE, "person": what == Protocol.RIDER, "trunk": what & Protocol.IN_TRUNK != 0, "driven": what & Protocol.DRIVEN != 0, "until": server_time + r.get_u16() * RATE,
						"since": old[eid].since if old.has(eid) else Time.get_ticks_msec()}
			var were := _cases
			_cases = {}
			for eid: int in drops:
				if drops[eid].trunk:
					_cases[eid] = (Crate.TIDE if drops[eid].tide else Crate.BOX) + 1
			for eid: int in were.merged(_cases):
				if remotes.has(eid):
					remotes[eid].has_in_trunk(_cases.get(eid, 0))
		Protocol.S_JOB:
			job_kind = r.get_u8()
			has_job = job_kind != Protocol.NOTHING
			job_mine = false
			job_with.clear()
			if has_job:
				job_goal = Protocol.get_v3(r)
				job_until = server_time + r.get_u16() * RATE
				job_pay = r.get_u16()
				job_mine = r.get_u8() == 1
				for k in r.get_u8():
					job_with.append(r.get_u16())
				if job_kind == Protocol.STOWED:
					job_car = r.get_u16()
					job_at = Protocol.get_v3(r)
					job_led = r.get_u8() == 1
			hud.jobs_changed()
		Protocol.S_OFFERS:
			for k in r.get_u8():
				var o := JobOffer.read(r)
				offers[o.id] = o
			hud.jobs_changed()
		Protocol.S_TASK:
			var before := task
			task = JobTask.read(r) if r.get_u8() == 1 else null
			if task != null and before != null and task.offer == before.offer and task.done > before.done:
				sfx.flat("gate", -3.0)
			if (task == null) != (before == null):
				hud.jobs_changed()
		Protocol.S_CREW:
			crew.clear()
			var before := asked
			asked = {}
			for k in r.get_u8():
				crew.append(r.get_u16())
			for k in r.get_u8():
				var by := r.get_u16()
				asked[by] = r.get_u8()
				if before.get(by, -1) != asked[by]:
					asked_at = Time.get_ticks_msec()
					sfx.flat("gate", -5.0)
			hud.jobs_changed()
		Protocol.S_WORK:
			works_for = r.get_u16() / 1000.0
			works_at = Protocol.get_text(r)
			works = 0.0
		Protocol.S_MENU:
			hud.serve(DeskMenu.read(r))
		Protocol.S_HOMES:
			homes.clear()
			hosts.clear()
			for k in r.get_u16():
				homes[r.get_u16()] = Homes.FOR_SALE
			for k in r.get_u8():
				homes[r.get_u16()] = Homes.MINE
			for k in r.get_u8():
				var n := r.get_u16()
				homes[n] = Homes.GUEST
				hosts[n] = Protocol.get_text(r)
		Protocol.S_HOME_DOOR:
			var key := r.get_u16()
			home_view.swing(key >> 1, key & 1, r.get_u8() == 1)
		Protocol.S_SECRET:
			var how := r.get_u8()
			secret = how & 1 != 0
			hideout.swing(how & 2 != 0)
		Protocol.S_MODS:
			if r.get_available_bytes() < 5:
				hud.open_mods()
			else:
				_painted(remotes.get(r.get_u16()), r.get_u16(), r.get_u8())
		Protocol.S_DARK:
			var before := dark
			dark = r.get_u16()
			var all := plan.rooms_of(Rooms.POLICE)
			for k in all.size():
				if (dark & ~before) >> k & 1:
					sfx.at("rack", plan.in_room(all[k], Vector3(plan.room_plan(all[k]).power.x, 1.2, plan.room_plan(all[k]).power.y)), 6.0, 0.7)
				glazing.unlit[all[k]] = dark >> k & 1 == 1
		Protocol.S_RESULT:
			var tone := r.get_u8()
			var title := Protocol.get_text(r)
			hud.result(title, Protocol.get_text(r), tone)
			sfx.flat("good" if tone == Protocol.NOTE_GOOD else "bad" if tone == Protocol.NOTE_BAD else "click", -2.0)
		Protocol.S_PANES:
			_panes(r)
		Protocol.S_BUMP:
			var eid := r.get_u16()
			var how := r.get_u8() / 8.0
			if remotes.has(eid):
				var at: Vector3 = remotes[eid].pos
				sfx.crash(at, how)
				fx.hit(at + Vector3(0, 0.7, 0))
				if eid == state.car:
					_shake = maxf(_shake, clampf(how / 16.0, 0.0, 0.7))
					Pad.rumble(clampf(how / 12.0, 0.1, 0.7), clampf(how / 14.0, 0.0, 1.0), clampf(how / 30.0, 0.12, 0.4))
		Protocol.S_THUMP:
			var who := r.get_u16()
			var by := r.get_u16()
			var how := r.get_u8() / 8.0
			if who == my_eid or remotes.has(who):
				sfx.thump((state.pos if who == my_eid else remotes[who].pos) + Vector3(0, 0.8, 0), how)
			if by == state.car and state.car != 0:
				_shake = maxf(_shake, clampf(how / 40.0, 0.1, 0.4))
				Pad.rumble(clampf(how / 25.0, 0.15, 0.6), clampf(how / 25.0, 0.1, 0.7), 0.16)


func _boom(at: Vector3, size: int) -> void:
	fx.boom(at, size == Flyer.SMALL)
	beach_view.blast(at, 9.0 if size != Flyer.SMALL else 7.0)
	if size == Flyer.PLANE:
		fx.fireball(at, at.distance_to(cam.global_position))
	for r in _dolls():
		if r.doll.age > 0.3: # those it kills are thrown anyway
			r.doll.blast(at, 8.0 if size != Flyer.SMALL else 6.0)
	var off := at.distance_to(cam.global_position)
	sfx.blast(at, size != Flyer.SMALL, off)
	var near := clampf(1.0 - at.distance_to(state.pos) / (60.0 if size != Flyer.SMALL else 40.0), 0.0, 1.0)
	_shake = maxf(_shake, near)
	if near > 0.0:
		Pad.rumble(near, near, 0.55)


## Windows of buildings: some broke, or have been mended.
func _panes(r: StreamPeerBuffer) -> void:
	var what := r.get_u8()
	var rooms := {}
	while r.get_available_bytes() >= 2:
		var n := r.get_u16()
		if n >= plan.pane_ob.size():
			continue
		plan.break_pane(n, what != 0)
		rooms[plan.pane_room[n]] = true
		if what != 1:
			continue
		var p := RoomGlass.corners(plan, n)
		var mid := (p[0] + p[2]) * 0.5
		if mid.distance_squared_to(cam.global_position) < 6400.0:
			if plan.pane_kind(n) != Rooms.GLASS: # a gate that gives way, or a lock that has been shot off
				sfx.at("crash_%d" % randi_range(1, 3), mid, 6.0 if plan.pane_kind(n) == Rooms.GATE else 0.0, randf_range(0.9, 1.0) if plan.pane_kind(n) == Rooms.GATE else 1.5)
				fx.hit(mid)
				continue
			fx.glass(p, Vector3.ZERO)
			sfx.at("glass_%d" % randi_range(1, 3), mid, 11.0, randf_range(0.86, 1.0))
	for k: int in rooms:
		glazing.show_state(k)


func _welcome(r: StreamPeerBuffer) -> void:
	my_eid = r.get_u16()
	var print_of_it := r.get_u32()
	server_time = r.get_u32()
	plan = Island.get_it()
	if plan.fingerprint() != print_of_it:
		_close("This server has another version of the island. Whoever is behind has to update.")
		return
	graph = RoadGraph.new(plan)
	guide = Guide.new(graph)
	world = WorldView.new()
	add_child(world)
	signals = Signals.new(graph)
	add_child(signals)
	price_signs = PriceSigns.new(plan)
	add_child(price_signs)
	things = Node3D.new()
	add_child(things)
	glazing = RoomGlass.new(plan)
	add_child(glazing)
	Homes.shut_all(plan)
	home_view = HomeView.new(self)
	add_child(home_view)
	beach_view = BeachView.new(self)
	add_child(beach_view)
	hideout = HideoutView.new(self)
	add_child(hideout)
	jets = JetView.new(self)
	add_child(jets)
	water_sounds = WaterSounds.new(plan)
	add_child(water_sounds)
	fx = Fx.new()
	add_child(fx)
	wakes = Wakes.new()
	add_child(wakes)
	sfx = Sfx.new()
	add_child(sfx)
	job_marks = JobMarks.new()
	job_marks.client = self
	add_child(job_marks)
	cam = Camera3D.new()
	cam.near = 0.2
	cam.far = WorldView.far()
	add_child(cam)
	cam.make_current()
	_lights = CarLights.new()
	add_child(_lights)
	flights = Flights.new()
	flights.plan = plan
	flights.fx = fx
	flights.sfx = sfx
	flights.burst.connect(_boom)
	add_child(flights)
	Remote.all = remotes
	Remote.heard = _door
	Remote.splashed = _splash
	Remote.opened = _opens
	me = Remote.new()
	me.kind = Protocol.PERSON
	me.role = Person.PLAYER
	me.look = own_look()
	me.chosen = Outfit.with_body(0, Settings.body)
	me.shaped = Settings.shape
	me.last = Remote.Sample.new()
	me.make_node(self)
	state.pos = plan.clinics[0]
	prev.copy_from(state)
	world.start_wet(server_time)
	if DisplayServer.get_name() != "headless":
		world.rush = true
		var warm := WarmUp.new()
		warm.cam = cam
		warm.until = func() -> bool: return _srv_ack >= 0 and world.ready_near(cam.global_position, 170.0)
		warm.gone.connect(func() -> void:
			world.rush = false
			hud.note("Take any car, boat or plane with %s. The orange marks are cargo that pays, and each is there for a few minutes." % Pad.key("use"), Protocol.NOTE_PLAIN)
			hud.note("%s, then Jobs, shows what else there is to do, and Controls what every key does." % Pad.key("menu"), Protocol.NOTE_PLAIN))
		add_child(warm)
	if autopilot_kind != "":
		autopilot = Autopilot.new(self, autopilot_kind)
	elif DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	in_game = true
	hud.start()


func _snapshot(r: StreamPeerBuffer, size: int) -> void:
	var tick := r.get_u32()
	var newer := tick > _newest
	if newer:
		var gap := (tick - _newest) / NetConfig.SNAPSHOT_INTERVAL
		_before = ((_before << gap) | (1 << (gap - 1))) & 0xFFFFFFFF if gap < 32 and _newest > 0 else 0
		_newest = tick
	else:
		var back := (_newest - tick) / NetConfig.SNAPSHOT_INTERVAL
		if back >= 1 and back <= 32:
			_before |= 1 << (back - 1)
	stat_snapshots += 1
	_time_snapshot(tick)
	var off := tick - server_time
	if absf(off) > 20.0:
		server_time = float(tick)
		_time_off = 0.0
	else:
		_time_off += (off - _time_off) * 0.1
	var ack := r.get_32()
	var how_hot := r.get_u8() / 2.0
	var in_view := r.get_u8() == 1
	var money := r.get_u32()
	var st := ActorState.read(r)
	var cs: CarState = CarState.read(r) if st.car != 0 else null
	if newer:
		heat = how_hot
		seen = in_view
		cash = money
		_srv = st
		_srv_car = cs
		_see_gauge(cs)
		_srv_ack = ack
	while r.get_position() < size:
		var s := Remote.Sample.read(r, tick)
		if remotes.has(s.eid):
			var e: Remote = remotes[s.eid]
			var was := e.last
			e.push(s)
			if was == null or was.car != s.car or was.seat != s.seat or e.kind == Protocol.CAR and (was.folk != s.folk or (was.flags ^ s.flags) & (Protocol.V_DRIVEN | Protocol.V_DEAD)):
				_seats_due = true
			if s.glass & ~e.glass and e.kind == Protocol.CAR and not CarDB.is_craft(e.model):
				_glass_due.append(e)
		elif not _early.has(s.eid) or _early[s.eid].tick < tick:
			_early[s.eid] = s
	if _early.size() > 200:
		_early.clear()


# ------------------------------------------------------------ shots

## How bright the flash is that each weapon makes.
const _FLASH: Array[float] = [0, 1.0, 0.8, 1.7, 0, 0, 1.3, 1.1, 1.4, 0, 1.8, 1.2]


func _my_shot(shot: PlayerSim.Shot) -> void:
	stat_shots += 1
	var eye := shot.from
	if shot.pane >= 0 and my_car != null:
		_break_mine(1 << shot.pane)
	var dir := Vector3.FORWARD.rotated(Vector3.RIGHT, shot.pitch).rotated(Vector3.UP, shot.yaw)
	if WeaponDB.HOW[shot.weapon] == WeaponDB.BLOW:
		if shot.weapon == WeaponDB.FISTS:
			sfx.shot(shot.weapon, eye, 6.0)
			me.punch()
		elif plan.ray(eye, dir, WeaponDB.REACH[shot.weapon]) < WeaponDB.REACH[shot.weapon]:
			sfx.bounce(eye + dir, 9.0 if shot.weapon == WeaponDB.BAT else 5.0)
			_shake = maxf(_shake, 0.15)
			Pad.rumble(0.3, 0.4, 0.1)
		return
	if WeaponDB.HOW[shot.weapon] == WeaponDB.THROWN:
		flights.let_go(Flyer.start(shot.weapon, eye, shot.yaw, shot.pitch, state.vel, plan, shot.in_car))
		return
	sfx.shot(shot.weapon, eye)
	var right := dir.cross(Vector3.UP).normalized()
	var muzzle := eye + dir * 0.75 + right * 0.18 - Vector3(0, 0.16, 0)
	if scoped:
		muzzle = eye + dir * 16.0 - Vector3(0, 0.3, 0)
	elif me.node.visible and me.moves.hold.weapon == shot.weapon:
		muzzle = me.muzzle()
	elif shot.in_car:
		muzzle = eye
	if not scoped:
		fx.shot(muzzle, true, _FLASH[shot.weapon])
		_case(me, shot.weapon)
	me.moves.hold.shot()
	var kick := WeaponDB.KICK[shot.weapon] * (0.5 if scoped else 1.0)
	_pitch = minf(_pitch + kick, 1.0)
	_yaw = wrapf(_yaw + randfn(0, kick * 0.2), -PI, PI)
	_help.turned(Vector2(0, kick))
	var hard := clampf(WeaponDB.KICK[shot.weapon] * 28.0, 0.25, 0.9)
	Pad.rumble(hard, hard * 0.8, 0.07 + hard * 0.12)
	_shake = maxf(_shake, 0.10 + hard * 0.08)
	if WeaponDB.HOW[shot.weapon] == WeaponDB.LAUNCHED:
		flights.let_go(Flyer.start(shot.weapon, eye, shot.yaw, shot.pitch, state.vel, plan, shot.in_car))
		return
	for k in WeaponDB.PELLETS[shot.weapon]:
		var spread := WeaponDB.SPREAD[shot.weapon] * (1.0 if shot.aimed else 2.0) * 0.6
		var d := (dir + Vector3(randfn(0, spread), randfn(0, spread), randfn(0, spread))).normalized()
		var far := plan.ray(eye, d, WeaponDB.REACH[shot.weapon])
		fx.tracer(muzzle, eye + d * far)
		if far < WeaponDB.REACH[shot.weapon] - 0.1:
			fx.hit(eye + d * far)


## What is left of a round flies out of the weapon to the right.
func _case(r: Remote, weapon: int) -> void:
	if GunKit.PORT[weapon] == Vector3.INF or r.node == null or not r.node.visible or r.pos.distance_squared_to(cam.global_position) > 900.0:
		return
	var b := r.node.transform.basis
	fx.case(r.muzzle() - b * Vector3(0, 0, -0.35 if weapon != WeaponDB.PISTOL else -0.12), b * Vector3(randf_range(1.6, 2.6), randf_range(1.2, 2.2), randf_range(-0.2, 0.7)) + r.vel, weapon == WeaponDB.SHOTGUN)


func _their_shot(r: StreamPeerBuffer) -> void:
	var eid := r.get_u16()
	var weapon := r.get_u8() % WeaponDB.COUNT
	var from := Protocol.get_v3(r)
	var n := r.get_u8()
	var them: Remote = remotes.get(eid)
	if WeaponDB.HOW[weapon] == WeaponDB.BLOW:
		if weapon == WeaponDB.FISTS:
			sfx.shot(weapon, from, 2.0)
			if them != null:
				them.punch()
		return
	sfx.shot(weapon, from)
	var muzzle := Vector3.INF
	if them != null:
		them.moves.hold.shot()
		if them.moves.hold.weapon == weapon and them.node != null and them.node.visible:
			muzzle = them.muzzle()
			_case(them, weapon)
	for k in n:
		var d := Protocol.get_dir(r).normalized()
		var far := r.get_u8() * 2.0
		var begins := muzzle if muzzle != Vector3.INF else from + d * 0.8 - Vector3(0, 0.15, 0)
		if k == 0:
			fx.shot(begins, false, _FLASH[weapon])
		fx.tracer(begins, from + d * far)
		fx.hit(from + d * far)


# ------------------------------------------------------------ what the interface asks

func buy(what: int) -> void:
	transport.send(NetTransport.SERVER_PEER, PackedByteArray([Protocol.C_BUY, what]), true)


## A row of what is offered at one of the Desks.
func pick(code: int) -> void:
	var w := Protocol.writer(Protocol.C_PICK)
	w.put_u16(code)
	transport.send(NetTransport.SERVER_PEER, w.data_array, true)


## See Jobs: `what` is one of its START, QUIT and so on, and `which` an offer or a player.
## A taxi to one of the TaxiStops.
func ask_taxi(which: int) -> void:
	var w := Protocol.writer(Protocol.C_TAXI)
	w.put_u8(which)
	transport.send(NetTransport.SERVER_PEER, w.data_array, true)
	hud.rides_to(TaxiStops.all(plan)[which].name)


func ask_job(what: int, which := 0) -> void:
	var w := Protocol.writer(Protocol.C_JOB)
	w.put_u8(what)
	w.put_u16(which)
	transport.send(NetTransport.SERVER_PEER, w.data_array, true)


## The number everything about oneself follows from that one has not chosen: the server makes
## the same one.
static func own_look() -> int:
	return hash(CmdArgs.get_string("name", Settings.player_name) + (Settings.token if not CmdArgs.has("anonymous") else "")) & 0xFFFF


## Tells the server who one is now, but not each of the faces one tries on the way there.
func _keep_body(delta: float) -> void:
	_body_at += delta
	if _body_told != [Settings.body, Settings.shape] and _body_at > 0.5:
		_body_at = 0.0
		_body_told = [Settings.body, Settings.shape]
		var w := Protocol.writer(Protocol.C_BODY)
		w.put_u16(Settings.body)
		w.put_u64(Settings.shape)
		transport.send(NetTransport.SERVER_PEER, w.data_array, true)


func wear(o: Outfit) -> void:
	var w := Protocol.writer(Protocol.C_WEAR)
	w.put_u64(o.pack())
	transport.send(NetTransport.SERVER_PEER, w.data_array, true)


## Has the car one sits in painted, see Mods.
func mod(paint: int, tint: int) -> void:
	var w := Protocol.writer(Protocol.C_MODS)
	w.put_u16(paint)
	w.put_u8(tint)
	transport.send(NetTransport.SERVER_PEER, w.data_array, true)


## Somebody has had a car painted.
func _painted(it: Remote, paint: int, tint: int) -> void:
	if it == null or it.node == null:
		return
	it.repaint(paint, tint)
	sfx.at("spray", it.pos + Vector3(0, 1, 0), 3.0)
	if hud.mods.visible and hud.mods.car == it:
		hud.mods.bought()


## The mist while they do it, all round the car.
func _spray(it: Remote, delta: float) -> void:
	_mist += delta * 70.0
	while _mist >= 1.0:
		_mist -= 1.0
		_cloud(it)


func _cloud(it: Remote) -> void:
	var c := CarDB.coat(it.model, it.paint).lightened(0.15)
	c.a = 0.26
	var side := 1.0 if randf() < 0.5 else -1.0
	var b := it.shown_basis
	var at := it.pos + b.x * side * (CarDB.HALF_WIDE[it.model] + 0.3) + b.z * randf_range(-1.0, 1.0) * CarDB.HALF_LONG[it.model] + Vector3(0, randf_range(0.4, CarDB.HIGH[it.model]), 0)
	fx.puff(at, 0.16, c, 1.0, 0.9, -b.x * side * 0.5 + Vector3(0, 0.15, 0))


func say(text: String) -> void:
	var w := Protocol.writer(Protocol.C_CHAT)
	w.put_utf8_string(text)
	transport.send(NetTransport.SERVER_PEER, w.data_array, true)


## How high above the floor the camera looks at whoever tries something on, from how far,
## and how far to their left it stands, for the panel is on the right.
const _FIT := {Rooms.CLOTHES: Vector3(0.98, 2.75, 0.85), Rooms.HAIR: Vector3(1.58, 1.1, 0.36)}


## From before it and a little to one side, the one with more room.
func face_car() -> void:
	_spun = 0.0
	var from := my_car.pos + Vector3(0, CarDB.HIGH[my_car.model] * 0.5 + 0.4, 0)
	var far := _off_car()
	var most := -INF
	for k in range(-7, 8):
		var off := k * 0.12
		var yaw := my_car.yaw + PI + off
		var right := Vector3(cos(yaw), 0.0, -sin(yaw))
		var aside := clampf(plan.ray(from, right, far.y + 0.3) - 0.3, 0.0, far.y)
		var room := minf(plan.ray(from + right * aside, Vector3(sin(yaw), 0.15, cos(yaw)).normalized(), far.x + 0.35), far.x) + aside * 0.5 - absf(absf(off) - 0.6) * 1.2
		if room > most:
			most = room
			_fit_yaw = yaw


## How far behind and how far beside the middle of the car one looks at it from in a mod shop.
func _off_car() -> Vector2:
	return Vector2(3.4 + CarDB.HALF_LONG[my_car.model], 1.5)


func _turn_round(delta: float) -> void:
	_spun += (float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)) + Pad.stick(false).x) * delta * 2.6


## From where one sees most of oneself in the store: the way that has the most room.
func face_me(kind: int) -> void:
	_spun = 0.0
	var fit: Vector3 = _FIT[kind]
	var from := me.pos + Vector3(0, fit.x, 0)
	var most := -INF
	for k in 32:
		var yaw := _yaw + k * TAU / 32.0
		var back := Vector3(sin(yaw), 0.0, cos(yaw))
		var right := Vector3(cos(yaw), 0.0, -sin(yaw))
		var aside := clampf(plan.ray(from, right, fit.z + 0.3) - 0.3, 0.0, fit.z)
		var far := minf(plan.ray(from + right * aside, back, fit.y + 0.35) - 0.35, fit.y)
		var room := far + aside * 2.0 - 0.1 * absf(angle_difference(yaw, _yaw))
		for wide: float in [-0.35, 0.0, 0.35]: # nothing may stand between the two either
			var to := right * (aside - wide) + back * far
			room -= 1.5 * float(plan.ray(from + right * wide, to.normalized(), to.length()) < to.length() - 0.05)
		if room > most:
			most = room
			_fit_yaw = yaw


func look_yaw() -> float:
	return _yaw


func _time_frame() -> void:
	var us := Time.get_ticks_usec()
	_seen_frames += 1
	if _seen_frames > 120: # after the first pictures, for which everything is built
		_frame_ms.append((us - _frame_at) * 0.001)
		if CmdArgs.has("hitch-log") and us - _frame_at > 25000:
			print("HITCH %.1f ms  squares %d  frame %d" % [(us - _frame_at) * 0.001, world.tiles.size(), _seen_frames])
	_frame_at = us


## How evenly snapshots come, and how many do not.
func _time_snapshot(tick: int) -> void:
	var now := Time.get_ticks_usec()
	if not _heard.is_empty() and tick > _heard[-1]:
		var due := (tick - _heard[-1]) * 1000.0 / RATE
		jitter_ms += (absf((now - _heard_at) * 0.001 - due) - jitter_ms) / 16.0
	if _heard.is_empty() or tick > _heard[-1]:
		_heard_at = now
	_heard.append(tick)
	if _heard.size() > 5 * RATE / NetConfig.SNAPSHOT_INTERVAL:
		_heard.remove_at(0)


## The share of the server's snapshots that never came, out of those there must have
## been between the first and the last of `ticks`.
static func missing_share(ticks: PackedInt32Array) -> float:
	if ticks.size() < 2:
		return 0.0
	var from := ticks[0]
	var to := ticks[0]
	for t in ticks:
		from = mini(from, t)
		to = maxi(to, t)
	return clampf(1.0 - ticks.size() / ((to - from) / float(NetConfig.SNAPSHOT_INTERVAL) + 1.0), 0.0, 1.0)


## For the bar along the top.
func connection_stats() -> Dictionary:
	var now := Time.get_ticks_usec()
	var secs := maxf((now - int(_traffic[0])) / 1000000.0, 0.001)
	var span := (_heard[-1] - _heard[0]) / float(RATE) if _heard.size() > 1 else 0.0
	var out := {
		"ping": float(board.get(my_eid, {}).get("ping", 0)),
		"jitter": jitter_ms,
		"loss": missing_share(_heard) * 100.0,
		"down": (transport.bytes_in - int(_traffic[1])) / 1024.0 / secs,
		"up": (transport.bytes_out - int(_traffic[2])) / 1024.0 / secs,
		"updates": (_heard.size() - 1) / span if span > 0.0 else 0.0,
		"fixes": float(stat_corrections),
		"server": server_ms,
	}
	_traffic = [now, transport.bytes_in, transport.bytes_out]
	return out


## Typical, one in a hundred, and the worst.
func _frame_line() -> String:
	if _frame_ms.is_empty():
		return ""
	_frame_ms.sort()
	var n := _frame_ms.size()
	return "  frames %.1f / %.1f / %.1f ms" % [_frame_ms[n / 2], _frame_ms[n * 99 / 100], _frame_ms[n - 1]]


func stats_line() -> String:
	var per := stat_correction_sum / maxi(stat_corrections, 1)
	return "shots %d hits %d  corrections %d (avg %.3f m, max %.2f m)  snapshots %d  in %.1f KB  delivered %d  cash %d" % [
			stat_shots, stat_hits, stat_corrections, per, stat_correction_max, stat_snapshots, transport.bytes_in / 1024.0, stat_delivered, cash] + _frame_line()
