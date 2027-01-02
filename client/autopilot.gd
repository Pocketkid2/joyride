class_name Autopilot
extends RefCounted
## Plays the game by itself, through the same commands a person gives. "run" does
## cargo runs: walk to a car, drive to a case, take it, get back into the car with it, drive, take it
## out of the trunk, and carry it in. "shoot" stands and fires at whoever walks by, to measure
## how shots land.

var client: GameClient
var kind := "run"
var driver: Driver
var shots := 0
var _press := 0
var _last_use := 0.0
var _clock := 0.0
var _target := Vector3.ZERO
var _nearest := 1e9
var _tries := 0
var _stuck := 0.0
var _goal := Vector3.ZERO


func _init(p_client: GameClient, p_kind: String) -> void:
	client = p_client
	kind = "shoot" if p_kind == "shoot" else "run"
	driver = Driver.new(client.graph)


func command(dt: float) -> InputCmd:
	_clock += dt
	if CmdArgs.has("hitch-log") and int(_clock) != int(_clock - dt):
		var st := client.state
		print("AUTOPILOT %3d s  at %s  car %d  %.1f m/s  job %s  goal %.0f m  blocked %.0f  stuck %.1f" % [_clock, st.pos.round(), st.car,
				client.car.vel.length() if client.car != null else st.vel.length(), client.has_job, st.pos.distance_to(_goal), driver.blocked, _stuck])
	_press ^= 1 # keys that count when they go down are let go every other tick
	return _shoot() if kind == "shoot" else _run(dt)


func _run(dt: float) -> InputCmd:
	var cmd := InputCmd.new()
	var st := client.state
	if not st.alive:
		return cmd
	var goal := client.job_goal
	if not client.has_job:
		var best := 1e9
		for d: Dictionary in client.drops.values():
			if d.pos.distance_to(st.pos) < best and not d.tide and not d.person and not d.trunk:
				best = d.pos.distance_to(st.pos)
				goal = d.pos
		if best > 1e8:
			return cmd
	_goal = goal
	var off := st.pos.distance_to(goal)
	if st.car != 0 and st.seat != 0: # the wrong door
		_use(cmd)
		return cmd
	if st.car != 0 and client.car != null:
		driver.goal = goal
		var others: Array[CarState] = []
		for r: Remote in client.remotes.values():
			if r.kind == Protocol.CAR and r != client.my_car and r.pos.distance_squared_to(client.car.pos) < 1600.0:
				others.append(r.cs)
		driver.blocked = Driver.in_the_way(client.car, others)
		cmd = driver.drive(client.car, dt)
		if off < 11.0:
			cmd.move_y = -127 if client.car.vel.dot(client.car.forward()) > 0.5 else 0
			cmd.move_x = 0
			if client.car.vel.length() < 2.0:
				_use(cmd)
		return cmd
	if off < Runs.REACH - 0.6 and not client.has_job:
		if _clock - _last_use > 0.7: # by then the answer is here
			_last_use = _clock
			cmd.buttons |= InputCmd.TAKE
		return cmd
	var target := goal
	if client.has_job and client.job_kind == Protocol.STOWED and off < 55.0: # it is still in the trunk
		if client.trunk_near() == client.job_car:
			if _clock - _last_use > 0.7:
				_last_use = _clock
				cmd.buttons |= InputCmd.TAKE
			return cmd
		if client.remotes.has(client.job_car):
			target = CarMotor.trunk((client.remotes[client.job_car] as Remote).cs)
	elif off > 55.0:
		var best := 1e9
		var near := 1e9
		for r: Remote in client.remotes.values():
			if r.kind == Protocol.CAR and not CarDB.is_craft(r.model) and r.last.flags & (Protocol.V_DEAD | Protocol.V_DRIVEN) == 0 and r.vel.length() < 4.0 and r.last.flags & Protocol.V_SIREN == 0:
				var d := r.pos.distance_to(st.pos)
				if d < best:
					best = d
					target = _wheel_door(r.cs)
					near = CarMotor.off_from(r.cs, st.pos) if CarMotor.seat_from(r.cs, st.pos, 15) == 0 else 1e9
		if near < CarMotor.GET_IN - 0.2:
			_use(cmd)
			return cmd
	var d := target - st.pos
	cmd.yaw = atan2(-d.x, -d.z)
	cmd.move_y = 127
	cmd.buttons |= InputCmd.SPRINT
	# No nearer for a while: round it, first one way, then the other, further each time.
	if d.length() < _nearest - 0.4 or target.distance_to(_target) > 3.0:
		if target.distance_to(_target) > 3.0:
			_tries = 0
		_nearest = d.length()
		_target = target
		_stuck = 0.0
	_stuck += dt
	if _stuck > 0.6:
		cmd.move_x = 127 if _tries % 2 == 0 else -127
		cmd.move_y = -20 if _tries % 4 < 2 else -127
		if _stuck > 1.1 + _tries * 0.35:
			_stuck = 0.0
			_nearest = 1e9
			_tries += 1
	return cmd


## Where one stands to get in at the wheel.
static func _wheel_door(c: CarState) -> Vector3:
	var span := CarShape.door_of(c.model, 0)
	return CarMotor.foot(c) + Basis(Vector3.UP, c.yaw) * Vector3(-CarDB.HALF_WIDE[c.model] - 0.6, 0.0, (span.x + span.y) * 0.5)


func _use(cmd: InputCmd) -> void:
	if _clock - _last_use > 0.7:
		_last_use = _clock
		driver.forget()
		cmd.buttons |= InputCmd.USE


func _shoot() -> InputCmd:
	var cmd := InputCmd.new()
	var st := client.state
	cmd.buttons = InputCmd.PICK * (WeaponDB.PISTOL + 1)
	if st.spare[WeaponDB.PISTOL] == 0 and st.mag[WeaponDB.PISTOL] == 0:
		return cmd
	var eye := PlayerSim.eye(st, null)
	var best: Remote = null
	var least := 45.0
	for r: Remote in client.remotes.values():
		if r.kind != Protocol.PERSON or not r.alive() or r.in_car() or r.role == Person.PLAYER:
			continue
		var d := r.pos.distance_to(st.pos)
		if d < least and d > 2.0 and r.vel.length() > 1.0 and client.plan.clear(eye, r.pos + Vector3(0, 1.0, 0)):
			least = d
			best = r
	if best == null:
		# Nobody about: stroll on to the next corner.
		cmd.move_y = 127
		cmd.yaw = _clock * 0.05
		if fmod(_clock, 3.0) < 0.1:
			cmd.buttons |= InputCmd.JUMP
		return cmd
	var to := best.pos + Vector3(0, 1.05, 0) - eye
	cmd.yaw = atan2(-to.x, -to.z)
	cmd.pitch = atan2(to.y, Vector2(to.x, to.z).length())
	cmd.buttons |= InputCmd.AIM
	if fmod(_clock, 0.3) < dt_half() and st.reload_left <= 0.0 and not client.cease_fire:
		cmd.buttons |= InputCmd.FIRE
	return cmd


func dt_half() -> float:
	return NetConfig.TICK_DT * 1.5
