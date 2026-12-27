class_name PlayerSim
extends RefCounted
## One tick of one player, on foot or at the wheel. Both sides run exactly this.


## A shot that this tick fired: the server finds out what it hits, the client
## only draws it.
class Shot:
	var weapon := 0
	var from := Vector3.ZERO
	var yaw := 0.0
	var pitch := 0.0
	var aimed := false


## `cars` are those near enough to walk into, or to be run over by, where whoever gave the
## command saw them.
static func step(st: ActorState, car: CarState, cmd: InputCmd, plan: Island, dt: float, cars: Array[CarState] = []) -> Shot:
	var shot: Shot = null
	st.bump = 0.0
	if not st.alive:
		st.held = cmd.buttons
		return null
	var pressed := cmd.buttons
	if st.busy > 0.0:
		st.busy = maxf(st.busy - dt, 0.0)
		cmd = cmd.idle(st.car != 0 and st.seat == 0)
	if st.down > 0.0:
		if st.swims or st.car != 0:
			st.down = 0.0
		elif st.grounded:
			st.down = maxf(st.down - dt, 0.0)
		cmd = cmd.idle(false)
		cmd.buttons = 0
	if st.car != 0:
		if car != null:
			if st.seat == 0:
				CarMotor.step(car, cmd, plan, dt)
				car.snap()
			ride(st, car)
		st.pitch = cmd.pitch
		if st.seat != 0:
			st.yaw = cmd.yaw
	else:
		FootMotor.step(st, cmd, plan, dt)
		# Between two cars it matters which pushes last, so both sides take them in one order.
		cars.sort_custom(func(a: CarState, b: CarState) -> bool: return a.pos.x + a.pos.z * 0.37 < b.pos.x + b.pos.z * 0.37)
		for c in cars:
			CarMotor.keep_out(st, c)
	if not st.swims and st.down <= 0.0 and (st.car == 0 or st.seat != 0):
		shot = _weapon(st, cmd, dt)
	st.held = pressed
	st.snap()
	return shot


static func ride(st: ActorState, car: CarState) -> void:
	st.pos = car.pos
	st.vel = car.vel
	st.grounded = true
	st.swims = false
	if st.seat == 0:
		st.yaw = car.yaw


## Where the eyes are, which is also where shots start.
static func eye(st: ActorState, car: CarState) -> Vector3:
	if st.car == 0 or car == null:
		return st.pos + Vector3(0, FootMotor.EYE, 0)
	return CarMotor.foot(car) + seat_offset(car, st.seat) + Vector3(0, CarDB.HIGH[car.model] * 0.75, 0)


static func seat_offset(car: CarState, seat: int) -> Vector3:
	var fwd := car.forward()
	var right := Vector3(-fwd.z, 0.0, fwd.x)
	return right * (0.4 if seat % 2 == 1 else -0.4) * CarDB.HALF_WIDE[car.model] * 2.0 + fwd * (-0.7 if seat >= 2 else 0.1)


static func _weapon(st: ActorState, cmd: InputCmd, dt: float) -> Shot:
	st.cooldown = maxf(st.cooldown - dt, 0.0)
	var w := st.slot
	var pressed := cmd.buttons & InputCmd.FIRE != 0 and (WeaponDB.HOLDS[w] or st.held & InputCmd.FIRE == 0)
	if st.reload_left > 0.0:
		if WeaponDB.SINGLY[w] and pressed and st.mag[w] > 0: # what is in will do
			st.reload_left = 0.0
			st.cooldown = 0.2
		else:
			st.reload_left -= dt
			if st.reload_left <= 0.0:
				var n := mini(1 if WeaponDB.SINGLY[w] else WeaponDB.MAGAZINE[w] - st.mag[w], st.spare[w])
				st.mag[w] += n
				st.spare[w] -= n
				st.reload_left = WeaponDB.RELOAD[w] if WeaponDB.SINGLY[w] and st.mag[w] < WeaponDB.MAGAZINE[w] and st.spare[w] > 0 else 0.0
	var pick := cmd.pick()
	if pick >= 0 and pick < WeaponDB.COUNT and pick != w and st.owned & (1 << pick):
		st.slot = pick
		st.reload_left = 0.0
		st.wind = 0.0
		st.cooldown = 0.3
		return null
	if st.wind > 0.0:
		st.wind -= dt
		if st.wind > 0.0:
			return null
		st.wind = 0.0
		return _shot(st, cmd)
	if WeaponDB.eats(w):
		if WeaponDB.HOW[w] == WeaponDB.THROWN and st.mag[w] + st.spare[w] == 0 and st.cooldown <= 0.0: # that was the last one
			st.owned &= ~(1 << w)
			st.slot = WeaponDB.FISTS
			return null
		var wants := cmd.buttons & InputCmd.RELOAD != 0 or st.mag[w] == 0 and st.cooldown <= 0.0
		if wants and st.reload_left <= 0.0 and st.mag[w] < WeaponDB.MAGAZINE[w] and st.spare[w] > 0:
			st.reload_left = WeaponDB.RELOAD[w]
		if st.mag[w] == 0:
			return null
	if not pressed or st.cooldown > 0.0 or st.reload_left > 0.0:
		return null
	st.cooldown = WeaponDB.WAIT[w]
	if WeaponDB.WIND[w] > 0.0: # it takes a moment until that lands, or leaves the hand
		st.wind = WeaponDB.WIND[w]
		return null
	return _shot(st, cmd)


static func _shot(st: ActorState, cmd: InputCmd) -> Shot:
	if WeaponDB.eats(st.slot):
		st.mag[st.slot] -= 1
	var shot := Shot.new()
	shot.weapon = st.slot
	shot.yaw = cmd.yaw
	shot.pitch = cmd.pitch
	shot.aimed = cmd.buttons & InputCmd.AIM != 0
	return shot
