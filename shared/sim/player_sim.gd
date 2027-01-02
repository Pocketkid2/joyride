class_name PlayerSim
extends RefCounted
## One tick of one player, on foot or at the wheel. Both sides run exactly this.


const FINDS := 20.0 ## m/s down


## A shot that this tick fired: the server finds out what it hits, the client
## only draws it.
class Shot:
	var weapon := 0
	var from := Vector3.ZERO ## where it begins
	var yaw := 0.0
	var pitch := 0.0
	var aimed := false
	var in_car := false
	var pane := -1 ## the window of one's own car that it goes through


## `cars` are those near enough to walk into, or to be run over by, where whoever gave the
## command saw them. `seen` is the same for the car they ride in, if somebody else drives it.
static func step(st: ActorState, car: CarState, cmd: InputCmd, plan: Island, dt: float, cars: Array[CarState] = [], seen: CarState = null) -> Shot:
	var shot: Shot = null
	st.bump = 0.0
	st.landed = 0.0
	st.pierces = 0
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
		elif st.vel.y < -FINDS: # so long a fall gives one time to find one's balance
			st.down = 0.0
		cmd = cmd.idle(false)
		cmd.buttons = 0
	if st.car != 0:
		if car != null:
			if st.seat == 0:
				Fuel.burn(car, cmd, dt)
				CarMotor.step(car, cmd, plan, dt)
				car.snap()
			ride(st, car)
		st.pitch = cmd.pitch
		if st.seat != 0 or cmd.buttons & InputCmd.AIM:
			st.yaw = cmd.yaw
	else:
		st.out = 0.0
		FootMotor.step(st, cmd, plan, dt)
		# Between two cars it matters which pushes last, so both sides take them in one order.
		cars.sort_custom(func(a: CarState, b: CarState) -> bool: return a.pos.x + a.pos.z * 0.37 < b.pos.x + b.pos.z * 0.37)
		for c in cars:
			CarMotor.keep_out(st, c)
	if not st.swims and st.down <= 0.0 and (st.car == 0 or car != null):
		if car != null and CarDB.is_craft(car.model) or st.open > 0.0 or FootMotor.rushes(st):
			_hands_full(st, cmd, dt)
		else:
			shot = _weapon(st, cmd, dt, plan, (seen if seen != null else car) if st.car != 0 else null)
	st.held = pressed
	st.snap()
	return shot


static func ride(st: ActorState, car: CarState) -> void:
	st.pos = car.pos
	st.vel = car.vel
	st.grounded = true
	st.swims = false
	st.sneaks = false
	if st.seat == 0:
		st.yaw = car.yaw


## Where the eyes are, which is also where shots start.
static func eye(st: ActorState, car: CarState) -> Vector3:
	if st.car == 0 or car == null:
		return st.pos + Vector3(0, FootMotor.eyes(st), 0)
	if CarDB.is_craft(car.model):
		return CarMotor.chest(car, st.seat) + Vector3(0, 0.3, 0)
	return CarMotor.foot(car) + seat_offset(car, st.seat) + Vector3(0, CarDB.HIGH[car.model] * 0.75, 0)


static func seat_offset(car: CarState, seat: int) -> Vector3:
	var fwd := car.forward()
	var right := Vector3(-fwd.z, 0.0, fwd.x)
	return right * (0.4 if seat % 2 == 1 else -0.4) * CarDB.HALF_WIDE[car.model] * 2.0 + fwd * (-0.7 if seat >= 2 else 0.1)


## In a boat nobody shoots, nor on the way down out of a plane; one can only choose what to
## have in hand after it.
static func _hands_full(st: ActorState, cmd: InputCmd, dt: float) -> void:
	st.cooldown = maxf(st.cooldown - dt, 0.0)
	st.out = 0.0
	st.wind = 0.0
	st.reload_left = 0.0
	var pick := cmd.pick()
	if pick >= 0 and pick < WeaponDB.COUNT and st.owned & (1 << pick):
		st.slot = pick


## `car` is the one they sit in, as they see it.
static func _weapon(st: ActorState, cmd: InputCmd, dt: float, plan: Island = null, car: CarState = null) -> Shot:
	st.cooldown = maxf(st.cooldown - dt, 0.0)
	var way: CarAim.Way = null
	var just := false
	if car != null:
		var was := st.out
		way = _raise(st, cmd, dt, car)
		just = was < 1.0 and st.out >= 1.0
	if st.carries and not WeaponDB.ONE_HAND[st.slot]:
		st.slot = WeaponDB.FISTS
		st.reload_left = 0.0
		st.wind = 0.0
	var w := st.slot
	var pressed := cmd.buttons & InputCmd.FIRE != 0 and (WeaponDB.HOLDS[w] or just or st.held & InputCmd.FIRE == 0)
	if car != null and (way == null or way.blocked):
		pressed = false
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
	if pick >= 0 and pick < WeaponDB.COUNT and pick != w and st.owned & (1 << pick) and (WeaponDB.ONE_HAND[pick] or not st.carries) and (car == null or CarAim.choice(st.owned, st.seat) & (1 << pick)):
		if car != null and CarAim.leans(pick, st.seat) != CarAim.leans(w, st.seat):
			st.out = 0.0
		st.slot = pick
		st.reload_left = 0.0
		st.wind = 0.0
		st.cooldown = 0.3
		return null
	if car != null and not CarAim.usable(w, st.seat):
		return null
	if st.wind > 0.0:
		st.wind -= dt
		if st.wind > 0.0:
			return null
		st.wind = 0.0
		return _shot(st, cmd, plan, car, way)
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
	return _shot(st, cmd, plan, car, way)


## Raises what is in hand to shoot out of the car with it, or puts it down again. Says
## where it points once it is up.
static func _raise(st: ActorState, cmd: InputCmd, dt: float, car: CarState) -> CarAim.Way:
	if cmd.buttons & InputCmd.AIM and not CarAim.usable(st.slot, st.seat) and st.wind <= 0.0:
		var other := CarAim.first(st)
		if other >= 0:
			st.slot = other
			st.reload_left = 0.0
			st.cooldown = 0.3
			st.out = 0.0
	var can := CarAim.usable(st.slot, st.seat)
	var leans := CarAim.leans(st.slot, st.seat)
	st.out = move_toward(st.out, 1.0 if can and (CarAim.wants(cmd.buttons, st.seat) or st.wind > 0.0) else 0.0, dt / CarAim.TAKES[int(leans)])
	if not can or st.out < (0.2 if leans else 0.6): # by then the elbow is at the glass
		return null
	var way := CarAim.way(car.model, st.seat, st.slot, CarAim.to_car(car, cmd.yaw, cmd.pitch))
	if way.out and way.pane >= 0 and (leans or not way.blocked):
		st.pierces = 1 << way.pane
	return way if st.out >= 1.0 else null


static func _shot(st: ActorState, cmd: InputCmd, plan: Island, car: CarState, way: CarAim.Way) -> Shot:
	if WeaponDB.eats(st.slot):
		st.mag[st.slot] -= 1
	var shot := Shot.new()
	shot.weapon = st.slot
	shot.yaw = cmd.yaw
	shot.pitch = cmd.pitch
	shot.aimed = cmd.buttons & InputCmd.AIM != 0
	shot.from = eye(st, car)
	if car == null:
		return shot
	shot.in_car = true
	if way == null: # it has left the hand all the same
		way = CarAim.way(car.model, st.seat, st.slot, CarAim.to_car(car, cmd.yaw, cmd.pitch))
	shot.pane = way.pane
	var to := CarAim.to_world(car, way.at) - shot.from # no further than up to a wall
	var far := to.length()
	shot.from += to / far * minf(far, maxf(plan.ray(shot.from, to / far, far + 0.1) - 0.1, 0.0))
	return shot
