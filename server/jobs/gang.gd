class_name Gang
extends RefCounted
## A car full of people who want what the players want, or want the players themselves. They
## drive there, shoot out of the windows on the way, get out once they are close, and get in
## again if it goes on. What they are after is for the job to say that brought them here.

const STUCK := 5.0 ## seconds that they sit in a car that gets nowhere before they walk
const WALKS := 45.0 ## metres that they rather go on foot
const SHOOTS := 34.0 ## metres from which on they shoot out of the car
const BROKEN := 22.0 ## a car with less than this left of it is of no use to anybody
const WAITS := 6.0 ## seconds that whoever drives waits for the others
const SEARCH := 90.0 ## metres within which they look for another car if theirs is broken
const TOO_LONG := 25.0 ## seconds after which they do not get to it on foot any more

var m: Mission
var car: Car
var all: Array[Actor] = []
var foes: Array[ServerPlayer] = [] ## whom they shoot at
var busy: Actor = null ## one who has something else to do than to shoot
var hurry := 1.0
var rams: Car = null ## what they do not drive round
var since := 0 ## the tick at which they came
var _held := 0.0
var _waited := 0.0
var _afoot := 0.0 ## seconds that they have been on the way to their car
var _mark := Vector3.INF ## where they last got anywhere with it
var _wedged := 0.0 ## and how many seconds ago that was
var _looks := 0 ## the tick at which they look for another one again
var _nobody: Array[ServerPlayer] = []


## So many of them in a car that stands or drives there.
func _init(p_m: Mission, many: int, model: int, at: Vector3, yaw: float, speed := 0.0) -> void:
	m = p_m
	since = m.game.tick
	car = m.vehicle(model, 11, at, yaw)
	car.st.vel = car.st.forward() * speed
	for k in many:
		var a := m.somebody(Person.CROOK, at, yaw)
		a.p.st.health = 80
		a.drives = k == 0
		a.sit(car, k)
		all.append(a)


## Out of nowhere, on a road from which they reach that place soon. Null if there is none.
static func from_afar(m: Mission, many: int, to: Vector3) -> Gang:
	var place := m.game.police.from_afar(to)
	if place.is_empty():
		return null
	return Gang.new(m, many, [CarDB.MORAINE, CarDB.HERON, CarDB.FELL][m.office.rng.randi() % 3], place[0], place[1], minf(place[2], 20.0))


func up() -> Array[Actor]:
	return all.filter(func(a: Actor) -> bool: return a.alive())


## Nobody of them is left who could do anything.
func beaten() -> bool:
	return up().is_empty()


## Where they are: their car, as long as one of them is in it.
func at() -> Vector3:
	var those := up()
	for a in those:
		if a.p.car != null:
			return a.p.car.pos
	return those[0].p.pos if not those.is_empty() else car.pos


func rolls() -> bool:
	return not car.gone and not car.st.dead and _wedged < TOO_LONG and car.health > BROKEN and not car.st.tipped() and (car.riders[0] == null or car.riders[0].owner == null)


func at_wheel() -> Actor:
	for a in all:
		if a.alive() and a.p.car == car and a.p.st.seat == 0:
			return a
	return null


## They have nothing to do here any more.
func leave() -> void:
	for a in all:
		m.dismiss(a)
	if not car.gone:
		m.give_up(car)


# ------------------------------------------------------------ what they do

## Twenty times a second: to that place, in the car or on foot. `close` is how near to it
## they get out. `moves` is how fast it moves itself: as long as it does, they stay in.
func go(to: Vector3, close: float, dt: float, moves := 0.0) -> void:
	var those := up()
	if those.is_empty():
		return
	_choose_driver(those)
	if at_wheel() != null:
		_afoot = 0.0
		_drive(those, to, close, dt, moves)
		return
	if not rolls() and Job.flat(those[0].p.pos, to) > WALKS + close and m.game.tick >= _looks:
		_looks = m.game.tick + 3 * GameServer.RATE
		_another_car(those, to)
	_walk(those, to, close, dt, moves)


## Theirs is broken, and it is a long way: they take one that stands by the road. If there
## is none, somebody has left them one round the corner, where no player looks. If the road
## is jammed it has to be one on the far side of that.
func _another_car(those: Array[Actor], to: Vector3) -> void:
	var from := those[0].p.pos
	var jam := car.pos if _wedged >= TOO_LONG else Vector3.INF
	var best: Car = null
	var least := SEARCH
	for c in m.game.loose:
		var off := Job.flat(c.pos, from)
		if off < least and absf(c.pos.y - from.y) < 6.0 and c != car and _of_use(c, those.size()) and (not jam.is_finite() or Job.flat(c.pos, jam) > 45.0 and Job.flat(c.pos, to) < Job.flat(jam, to)):
			least = off
			best = c
	if best == null:
		var spot := m._roadside(from if not jam.is_finite() else jam + (to - jam).limit_length(80.0), 20.0)
		if m.game.in_view(spot[0]) or m.game.car_near(spot[0], 4.0) != null:
			return
		best = m.vehicle(CarDB.HERON, m.office.rng.randi() % 8, spot[0], spot[1])
	else:
		m.bring(best)
	if m.rides.has(car):
		m.give_up(car)
	car = best
	_afoot = 0.0
	_wedged = 0.0


## Whether anybody could just get in and drive off with so many.
func _of_use(c: Car, many: int) -> bool:
	return CarDB.KIND[c.st.model] == CarDB.ROAD and CarDB.SEATS[c.st.model] >= many and c.riders == [null, null, null, null] and c.folks() == 0 and c.kept == null and not c.wanted and not c.locked and not c.gone and not c.st.dead and c.health > 60.0 and not c.st.tipped() and not c.has_siren()


## Whoever drives has fallen: the next one has the wheel.
func _choose_driver(those: Array[Actor]) -> void:
	if not those.any(func(a: Actor) -> bool: return a.drives):
		var a := those[0]
		a.drives = true
		if a.p.car == car and car.riders[0] == null and rolls(): # they move over
			car.riders[a.p.st.seat] = null
			a.sit(car, 0)


func _drive(those: Array[Actor], to: Vector3, close: float, dt: float, moves: float) -> void:
	var off := Job.flat(car.pos, to)
	var speed := car.st.vel.length()
	var outside := those.any(func(a: Actor) -> bool: return a.p.car != car and a.p.st.down <= 0.0 and a.p.pos.distance_to(car.pos) < 40.0)
	_waited = _waited + dt if outside and speed < 2.0 else 0.0
	_held = _held + dt if speed < 1.2 and _waited == 0.0 else 0.0
	_wedged += dt
	if Job.flat(car.pos, _mark) > 20.0 or not _mark.is_finite() or speed > 8.0 or moves > 4.0 or _waited > 0.0:
		_mark = car.pos
		_wedged = 0.0
	_from_windows(dt)
	if not rolls() or off < close and moves < 4.0 or _held > STUCK:
		_brake()
		if speed < 3.0 or not rolls():
			_held = 0.0
			for a in those:
				if a.p.car == car:
					a.gets_out()
		return
	if outside and speed < 2.0 and (_waited < WAITS or busy != null and busy.alive() and busy.p.car != car):
		_brake()
		for a in those:
			a.into = car if a.p.car != car else null
		return
	m.steer(car, to, hurry, dt, rams)


func _brake() -> void:
	car.cmd = InputCmd.new()
	var along := car.st.vel.dot(car.st.forward())
	if absf(along) > 0.8:
		car.cmd.move_y = -110 if along > 0.0 else 110


func _walk(those: Array[Actor], to: Vector3, close: float, dt: float, moves: float) -> void:
	var far := Job.flat(those[0].p.pos, to)
	var rides := rolls() and (far > WALKS + close or moves > 6.0) and Job.flat(those[0].p.pos, car.pos) < far + 25.0
	_afoot = _afoot + dt if rides else 0.0
	if _afoot > TOO_LONG: # something is in their way, and it must not end with that
		if _afoot > TOO_LONG * 2.0 or not m.game.in_view(those[0].p.pos) and not m.game.in_view(car.pos):
			_afoot = 0.0
			for k in those.size():
				if those[k].p.car == null and k < CarDB.SEATS[car.st.model] and car.riders[k] == null:
					those[k].drives = k == 0
					those[k].sit(car, k)
			return
	for k in those.size():
		var a := those[k]
		if a.p.car != null:
			if not rides or a.p.car != car:
				a.gets_out()
			continue
		if rides:
			a.foes = _nobody
			a.into = car
			continue
		a.into = null
		a.goal = to
		a.near = 1.0 if a == busy else 3.5 + k * 2.0
		a.foes = foes if a != busy else _nobody


## Whoever does not drive shoots at what they can see.
func _from_windows(dt: float) -> void:
	for a in all:
		var p := a.p
		if not a.alive() or p.car != car or p.st.seat == 0:
			continue
		var foe: ServerPlayer = null
		var least := SHOOTS
		for q in foes:
			var off := q.body.pos.distance_to(car.pos)
			if off < least and q.body.st.alive and m.game.tick >= q.protect_until and m.game.plan.clear(car.pos + Vector3(0, 1.5, 0), q.body.pos + Vector3(0, 1.2, 0)):
				least = off
				foe = q
		p.st.held = 0
		if foe == null:
			p.st.slot = WeaponDB.FISTS
			continue
		var d := foe.body.pos + Vector3(0, 1.1, 0) - car.pos - Vector3(0, FootMotor.EYE, 0)
		p.st.slot = WeaponDB.PISTOL
		p.st.yaw = atan2(-d.x, -d.z)
		p.st.pitch = atan2(d.y, Vector2(d.x, d.z).length())
		p.st.held = InputCmd.AIM
		if m.game.police.shoot(p, foe, least, dt):
			p.st.held |= InputCmd.FIRE
			p.fired_until = m.game.tick + 20
