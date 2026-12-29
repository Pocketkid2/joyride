class_name Actor
extends RefCounted
## Somebody who belongs to a mission: a passenger, somebody who is hurt, a guard. They walk
## where they are told, get into a car and out of it by its doors, and guards shoot.

const SIGHT := 42.0 ## metres from which on a guard shoots
const LOOKS := 11.0 ## metres ahead that they mind what stands in their way
const LIMP := 46 ## how far the stick is pushed by somebody who is hurt, of 127

var game: GameServer
var p: Person
var goal := Vector3.INF ## where they are to go
var near := 1.0 ## and how close to it
var into: Car = null ## the car they are to get into
var limps := false
var strolls := false ## there is no hurry
var lies := false ## they cannot get up by themselves
var drives := false ## they get behind the wheel, and not next to it
var yields := false ## they have given up, and stand there with their hands in the air
var foes: Array[ServerPlayer] = [] ## whom a guard shoots at
var _strays := 0.0 ## seconds that they have been getting nowhere
var _was := Vector3.ZERO ## where they were a step ago
var _round := Vector3.INF ## where they walk past what stands in their way
var _looks_at := 0 ## and the tick at which they look again


func _init(p_game: GameServer, person: Person) -> void:
	game = p_game
	p = person


func alive() -> bool:
	return not p.gone and p.st.alive


## Twenty times a second.
func step(dt: float) -> void:
	if not alive():
		return
	if p.car != null:
		if p.car.gone:
			p.car = null
			p.st.car = 0
		else:
			PlayerSim.ride(p.st, p.car.st)
			p.pos = p.st.pos
			p.yaw = p.st.yaw
			return
	if lies:
		p.st.down = 5.0
		return
	if p.st.down > 0.0:
		game.tumble(p, dt)
		return
	if not foes.is_empty() and not yields and _fights(dt):
		return
	var cmd := InputCmd.new()
	cmd.yaw = p.st.yaw
	if yields:
		p.st.slot = WeaponDB.FISTS
		FootMotor.step(p.st, cmd, game.plan, dt)
		p.st.held = InputCmd.AIM # with nothing in hand that is what one sees of it
		p.pos = p.st.pos
		p.yaw = p.st.yaw
		return
	if into != null and (into.gone or into.st.dead):
		into = null
	if into != null:
		if CarMotor.off_from(into.st, p.pos) < CarMotor.GET_IN and into.st.vel.length() < 5.0:
			if board(into):
				return
		_walk(cmd, _way_in(into.st), 0.4, dt)
	elif goal.is_finite():
		_walk(cmd, goal, near, dt)
	cmd.quantize()
	FootMotor.step(p.st, cmd, game.plan, dt)
	for car in game.cars_around(p.pos): # what stands there is walked round, and what drives, see GameServer._mow
		if car.st.vel.length_squared() < 9.0:
			CarMotor.keep_out(p.st, car.st)
	p.st.held = 0
	p.pos = p.st.pos
	p.yaw = p.st.yaw


## Where one stands to get into it: anywhere beside a car, but a plane has a certain door.
func _way_in(car: CarState) -> Vector3:
	if not AirDB.is_air(car.model):
		return CarMotor.foot(car)
	var door: Array = AirDB.DOORS[car.model - AirDB.FIRST]
	var fwd := car.forward()
	var right := Vector3(-fwd.z, 0, fwd.x)
	var side := signf(door[0].x)
	if door[1] and (p.pos - car.pos).dot(right) * side < 0.0:
		side = -side
	return car.pos - fwd * door[0].y + right * side * (absf(door[0].x) + 0.5)


func there() -> bool:
	return Job.flat(p.pos, goal) < near + 0.4


func _walk(cmd: InputCmd, to: Vector3, close: float, dt: float) -> void:
	var step := Police.by_the_door(game.plan, p.pos, to)
	if step != to or Job.flat(p.pos, to) > close:
		step = _round_cars(step)
	var d := step - p.pos
	var went := _was.distance_to(p.pos) / dt
	_was = p.pos
	if Vector2(d.x, d.z).length() < (close if step == to else 0.3):
		_strays = 0.0
		return
	cmd.yaw = atan2(-d.x, -d.z)
	if limps:
		cmd.move_y = LIMP
		return
	cmd.move_y = 127
	cmd.buttons = InputCmd.SPRINT if not strolls else 0
	_strays = _strays + dt if went < 1.0 else 0.0
	if _strays > 0.25: # round it, or over it
		cmd.buttons |= InputCmd.JUMP
		cmd.move_x = 90 if int(_strays) % 2 == 0 else -90


## Past the corner of whatever stands in the way there. That is looked for four times a second.
func _round_cars(to: Vector3) -> Vector3:
	if game.tick < _looks_at and _round.is_finite() and Job.flat(p.pos, _round) > 0.35:
		return _round
	_looks_at = game.tick + 15
	_round = Vector3.INF
	var here := Vector2(p.pos.x, p.pos.z)
	var there := Vector2(to.x, to.z)
	var boxes: Array[Array] = [] # the middle, to the right, ahead, and how far it reaches those ways
	var free := true
	for car in game.cars_around(p.pos):
		if car == into or CarDB.is_craft(car.st.model) or car.st.vel.length_squared() >= 9.0 or absf(CarMotor.foot(car.st).y - p.pos.y) > 1.6 or Job.flat(car.pos, p.pos) > LOOKS:
			continue
		var fwd := car.st.forward()
		var ahead := Vector2(fwd.x, fwd.z).normalized()
		boxes.append([Vector2(car.st.pos.x, car.st.pos.z), Vector2(-ahead.y, ahead.x), ahead, Vector2(CarMotor.half_wide(car.st), CarDB.HALF_LONG[car.st.model])])
		free = free and not _through(boxes[-1], here, there, 0.4)
	if free:
		return to
	# The shortest way from corner to corner until there is nothing more between.
	var points: Array[Vector2] = [here]
	for b in boxes:
		for k in 4:
			var c: Vector2 = b[0] + b[1] * (b[3].x + 0.6) * (1 if k & 1 else -1) + b[2] * (b[3].y + 0.6) * (1 if k & 2 else -1)
			if not boxes.any(func(o: Array) -> bool: return _through(o, c, c, 0.35)) and game.plan.push_out(c.x, c.y, 0.34, p.pos.y + 0.5, p.pos.y + 1.7).distance_to(c) < 0.05:
				points.append(c)
	var far := PackedFloat32Array()
	far.resize(points.size())
	far.fill(1e9)
	far[0] = 0.0
	var first := PackedInt32Array() # the corner one goes to first on the way to that one
	first.resize(points.size())
	var done := {}
	for turns in mini(points.size(), 16):
		var at := -1
		for k in points.size():
			if not done.has(k) and far[k] < 1e8 and (at < 0 or far[k] + points[k].distance_to(there) < far[at] + points[at].distance_to(there)):
				at = k
		if at < 0:
			break
		done[at] = true
		var room := 0.2 if at == 0 else 0.35
		if at > 0 and not boxes.any(func(o: Array) -> bool: return _through(o, points[at], there, room)):
			_round = Vector3(points[first[at]].x, p.pos.y, points[first[at]].y)
			return _round
		for k in range(1, points.size()):
			var on := far[at] + points[at].distance_to(points[k])
			if not done.has(k) and on < far[k] and not boxes.any(func(o: Array) -> bool: return _through(o, points[at], points[k], room)):
				far[k] = on
				first[k] = first[at] if at > 0 else k
	return to


## Whether the straight line from one place to the other leads through that box, made so
## much larger on all sides.
static func _through(box: Array, from: Vector2, to: Vector2, more: float) -> bool:
	var half: Vector2 = box[3] + Vector2.ONE * more
	var a := Vector2((from - box[0]).dot(box[1]), (from - box[0]).dot(box[2]))
	var b := Vector2((to - box[0]).dot(box[1]), (to - box[0]).dot(box[2]))
	var enters := 0.0
	var leaves := 1.0
	for k in 2:
		var d := b[k] - a[k]
		if absf(d) < 0.001:
			if absf(a[k]) > half[k]:
				return false
			continue
		var s := (-half[k] - a[k]) / d
		var t := (half[k] - a[k]) / d
		enters = maxf(enters, minf(s, t))
		leaves = minf(leaves, maxf(s, t))
	return enters < leaves


## Into the nearest seat that is free, and only behind the wheel if that is their place.
func board(car: Car) -> bool:
	var free := 0
	for k in ([0] if drives else [1, 2, 3]):
		if car.riders[k] == null and car.folks() >> k & 17 == 0:
			free |= 1 << k
	var seat := CarMotor.seat_from(car.st, p.pos, free)
	if seat < 0 or not game.plan.clear(p.pos + Vector3(0, 1.2, 0), CarMotor.foot(car.st) + Vector3(0, 1.2, 0)):
		return false
	sit(car, seat)
	return true


func sit(car: Car, seat: int) -> void:
	car.riders[seat] = p
	p.car = car
	p.st.car = car.eid
	p.st.seat = seat
	p.st.held = 0
	into = null
	game._stir(car)
	PlayerSim.ride(p.st, car.st)
	p.pos = p.st.pos


func gets_out() -> void:
	if p.car != null:
		game._leave_car(p)
		p.st.packed = false
		p.st.vel = Vector3.ZERO
		p.run_over = game.tick # not by the car they come from


## Free seats beside the one at the wheel.
static func room_in(car: Car) -> int:
	var n := 0
	for k in range(1, CarDB.SEATS[car.st.model]):
		n += int(car.riders[k] == null and car.folks() >> k & 17 == 0)
	return n


## A guard with somebody in sight. Whoever sits in a car is as good as anybody else.
func _fights(dt: float) -> bool:
	var foe: ServerPlayer = null
	var least := SIGHT
	for q in foes:
		var off := q.body.pos.distance_to(p.pos)
		if off < least and q.body.st.alive and game.tick >= q.protect_until and game.plan.clear(p.pos + Vector3(0, 1.6, 0), q.body.pos + Vector3(0, 1.2, 0)):
			least = off
			foe = q
	if foe == null:
		p.st.slot = WeaponDB.FISTS
		return false
	var d := foe.body.pos + Vector3(0, 1.1, 0) - p.pos - Vector3(0, FootMotor.EYE, 0)
	var cmd := InputCmd.new()
	p.st.slot = WeaponDB.PISTOL
	cmd.yaw = atan2(-d.x, -d.z)
	cmd.pitch = atan2(d.y, Vector2(d.x, d.z).length())
	cmd.buttons = InputCmd.AIM
	cmd.quantize()
	FootMotor.step(p.st, cmd, game.plan, dt)
	p.st.held = InputCmd.AIM
	p.pos = p.st.pos
	p.yaw = p.st.yaw
	if game.police.shoot(p, foe, least, dt):
		p.st.held |= InputCmd.FIRE
		p.fired_until = game.tick + 20
	return true
