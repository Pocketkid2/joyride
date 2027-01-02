class_name Police
extends RefCounted
## What happens to somebody the police want.
##
## A crime only counts if somebody saw it. Cars then come from out of sight, chase
## and block; when the wanted person is on foot an officer gets out to arrest them,
## and from the third level on they shoot. Out of their sight long enough, the heat
## goes down again.

const UNITS: Array[int] = [0, 1, 2, 4, 6]
const FORGET_AFTER := 12 * 60 ## ticks out of sight before the heat goes down: they need that long to come
const FORGET := 5.0 ## and by how much a second
const SIGHT := 95.0
const GET_BACK_IN := 1.5 ## seconds an officer needs to sit down in the car again
const LOST := 430.0 ## further off a car gives up, and a nearer one comes

var game: GameServer
var cars: Array[Car] = []
var officers: Array[Person] = []
var _rng := RandomNumberGenerator.new()


func _init(p_game: GameServer) -> void:
	game = p_game
	_rng.randomize()


## `seen_from` is how far off the deed could be seen. Deeds of a kind never lead to more
## than `most` stars, however often one does them.
func report(p: ServerPlayer, how_bad: float, at: Vector3, seen_from: float, most: int) -> void:
	if not game.with_police or p.job is Duty:
		return
	var known := p.level() > 0 and game.tick - p.seen_tick < FORGET_AFTER
	if not known and not game.crowd.witness(at, seen_from) and not Duty.watches(game, at, seen_from):
		return
	p.heat = maxf(p.heat, minf(p.heat + how_bad, ServerPlayer.STARS[most] - 1.0 if most < ServerPlayer.STARS.size() else 100.0))
	p.seen_tick = game.tick


## The same if a camera has seen it.
func charge(p: ServerPlayer, how_bad: float, most: int) -> void:
	if not game.with_police or p.job is Duty:
		return
	p.heat = maxf(p.heat, minf(p.heat + how_bad, ServerPlayer.STARS[most] - 1.0 if most < ServerPlayer.STARS.size() else 100.0))
	p.seen_tick = game.tick


## Every tick: the cars.
func drive(dt: float) -> void:
	for car in cars:
		if car.cmd != null and not car.st.dead:
			var was := car.st.vel
			CarMotor.step(car.st, car.cmd, game.plan, dt)
			car.st.snap()
			car.pos = CarMotor.foot(car.st)
			car.yaw = car.st.yaw
			if car.st.bump > 5.0:
				game.damage_car(car, car.st.bump * 0.5, null)
				game.crash.jolt(car, was)


## Twenty times a second: what they are up to.
func step(dt: float) -> void:
	for car in cars:
		if not car.gone:
			_mind(car, dt)
	for o in officers:
		if not o.gone and o.st.alive:
			_officer(o, dt)
	for k in range(cars.size() - 1, -1, -1):
		if cars[k].gone or cars[k].mode != Car.POLICE:
			cars.remove_at(k)
	for k in range(officers.size() - 1, -1, -1):
		if officers[k].gone:
			officers.remove_at(k)


## Nobody is left who could drive it: it stays where it is, and others come.
func lose(car: Car) -> void:
	if car.mode != Car.POLICE:
		return
	car.mode = Car.LOOSE
	car.target = null
	car.cmd = null
	car.left_at = game.tick
	game._let_loose(car)


func _mind(car: Car, dt: float) -> void:
	if car.folk == 0 and car.officer == null:
		lose(car)
		return
	var t := car.target
	if t != null and (not game.players.has(t.peer) or t.level() == 0 or not t.body.st.alive):
		car.target = null
		t = null
	if t == null:
		for p: ServerPlayer in game.players.values(): # somebody else, perhaps
			if p.level() > 0 and p.body.st.alive and p.body.pos.distance_to(car.pos) < 300.0 and _units_on(p) < UNITS[p.level()]:
				car.target = p
				return
		car.cmd = InputCmd.new()
		if game.nearest_player(car.pos) > 190.0 or game.tick - car.left_at > 25 * 60:
			game.remove(car)
		return
	car.left_at = game.tick
	var goal := t.body.pos
	var off := car.pos.distance_to(goal)
	if off > LOST:
		game.remove(car) # a nearer one will come
		return
	if off < SIGHT and (game.tick / 3 + car.eid) % 4 == 0 and game.plan.clear(car.pos + Vector3(0, 1.4, 0), goal + Vector3(0, 1.2, 0)):
		t.seen_tick = game.tick
	if car.officer != null:
		car.cmd = InputCmd.new()
		car.cmd.buttons = InputCmd.JUMP
		return
	# Where they were last seen, not where they are.
	if game.tick - t.seen_tick < 2 * 60:
		car.mind.goal = goal + t.body.st.vel * clampf(off / 40.0, 0.0, 1.2)
	car.mind.hurry = 1.15 + 0.12 * t.level()
	var others: Array[CarState] = []
	for c in game.cars_around(car.pos):
		if c != car and c != t.body.car: # that one is to be run into
			others.append(c.st)
	car.mind.blocked = Driver.in_the_way(car.st, others)
	car.cmd = car.mind.drive(car.st, dt)
	var on_foot := t.body.car == null
	var slow := t.body.st.vel.length() < 2.5
	if off < 17.0 and (on_foot or slow) and not t.body.st.swims:
		car.cmd.move_y = -127 if car.st.vel.dot(car.st.forward()) > 1.0 else 0
		if car.st.vel.length() < 2.5:
			_get_out(car)


func _get_out(car: Car) -> void:
	var o := officer_of(car, game.beside(car, -1.0), true)
	o.out_until = game.tick + int(GameServer.GET_OUT * GameServer.RATE)
	o.st.health = maxi(ActorState.MAX_HEALTH - int(car.harm[0]), 1)
	car.folk = 0


## Whoever has sat in a patrol car until now.
func officer_of(car: Car, at: Vector3, lives: bool) -> Person:
	var o := Person.new()
	o.role = Person.OFFICER
	o.look = 7
	o.st.owned = 3
	o.st.pos = at
	o.st.yaw = car.yaw
	o.pos = at
	o.yaw = o.st.yaw
	o.out_of = car.eid
	o.trigger = 1.0
	if lives:
		o.beat = car
		o.target = car.target
		car.officer = o
		officers.append(o)
	else:
		game.bodies.append(o)
	game.add(o)
	return o


func _officer(o: Person, dt: float) -> void:
	if o.st.down > 0.0 and o.car == null:
		game.tumble(o, dt)
		return
	if o.gets_out(game.tick):
		return
	if o.car != null: # gets in again
		if game.tick >= o.out_until or o.car.gone or o.car.mode != Car.POLICE:
			if o.car.officer == o:
				o.car.officer = null
				o.car.folk = 1
				o.car.harm[0] = ActorState.MAX_HEALTH - o.st.health
			game.remove(o)
		return
	var t := o.target
	var over := t == null or not game.players.has(t.peer) or t.level() == 0 or not t.body.st.alive
	var goal := o.beat.pos if o.beat != null and not o.beat.gone else o.pos
	var cmd := InputCmd.new()
	if not over:
		var off := o.pos.distance_to(t.body.pos)
		var fled := off > 45.0 or t.body.car != null and t.body.st.vel.length() > 6.0 and off > 10.0
		if fled:
			over = true
		else:
			goal = t.body.pos
			if t.body.car != null and not CarDB.is_craft(t.body.car.st.model): # to the door, whichever side is nearer
				var fwd := t.body.car.st.forward()
				var right := Vector3(-fwd.z, 0.0, fwd.x)
				goal += right * signf((o.pos - goal).dot(right) + 0.001) * (CarMotor.half_wide(t.body.car.st) + 0.7)
			var sees := game.plan.clear(o.pos + Vector3(0, 1.6, 0), goal + Vector3(0, 1.2, 0))
			if sees:
				t.seen_tick = game.tick
			_act(o, t, off, sees, cmd, dt)
	if over and o.beat != null and not o.beat.gone and o.pos.distance_to(goal) < 3.2 or over and (o.beat == null or o.beat.gone or o.beat.mode != Car.POLICE):
		if o.beat != null and not o.beat.gone and o.beat.mode == Car.POLICE and not o.beat.st.dead:
			o.car = o.beat
			o.st.car = o.beat.eid
			o.st.seat = 0
			o.st.vel = Vector3.ZERO
			o.out_until = game.tick + int(GET_BACK_IN * GameServer.RATE)
			return
		if o.beat != null:
			o.beat.officer = null
		if o.beat != null and o.beat.mode == Car.POLICE or game.nearest_player(o.pos) > 60.0:
			game.remove(o)
		return
	var d := goal - o.pos
	var near := 1.0 if not over else 2.0
	if cmd.buttons & InputCmd.AIM == 0:
		var step := by_the_door(game.plan, o.pos, goal)
		if Vector2(d.x, d.z).length() > near:
			step = o.round_it.next(game, o, step, o.beat if over else null)
		if step != goal:
			d = step - o.pos
			near = 0.3
	cmd.yaw = atan2(-d.x, -d.z)
	if Vector2(d.x, d.z).length() > near and cmd.buttons & InputCmd.AIM == 0:
		cmd.move_y = 127
		cmd.buttons |= InputCmd.SPRINT
		if o.st.vel.length() < 1.0:
			cmd.buttons |= InputCmd.JUMP
			cmd.move_x = 70 if o.eid % 2 == 0 else -70
	cmd.quantize()
	FootMotor.step(o.st, cmd, game.plan, dt)
	WayRound.keep_out(game, o)
	o.st.held = cmd.buttons
	o.pos = o.st.pos
	o.yaw = o.st.yaw


## Where to walk next to get from one place to another when one of them is in a store:
## round the house if need be, and in or out by the door.
static func by_the_door(plan: Island, from: Vector3, to: Vector3) -> Vector3:
	var r := plan.room_at(to)
	var s := plan.room_at(from)
	if r == s:
		return to if r >= 0 else _round_houses(plan, from, to)
	var leaves := s >= 0
	var room := s if leaves else r
	var o := plan.room_ob[room]
	var hx := plan.ob_hx[o]
	var hz := plan.ob_hz[o]
	var at := plan.to_room(room, from)
	var door := plan.room_plan(room).door
	var before := absf(at.x - door) < 0.45
	var next: Vector2
	if leaves:
		next = Vector2(door, -hz - 1.6 if before else -hz + 1.1)
	elif before and at.z < -hz + 0.2:
		next = Vector2(door, -hz + 1.1)
	elif at.z < -hz - 0.35:
		next = Vector2(door, -hz - 1.0)
	else: # beside the house or behind it
		return _round_houses(plan, from, plan.in_room(room, Vector3(door, 0.0, -hz - 1.0)))
	return plan.in_room(room, Vector3(next.x, at.y, next.y))


## Past the corner of a store that stands in the way.
static func _round_houses(plan: Island, from: Vector3, to: Vector3) -> Vector3:
	for r in plan.rooms_near(from.x, from.z):
		var half := Vector2(plan.ob_hx[plan.room_ob[r]], plan.ob_hz[plan.room_ob[r]])
		var a3 := plan.to_room(r, from)
		var b3 := plan.to_room(r, to)
		var a := Vector2(a3.x, a3.z)
		var b := Vector2(b3.x, b3.z)
		var box := Rect2(-half, half * 2.0).grow(0.36)
		if a.distance_to(b) > 60.0 or not _cuts(box, a, b):
			continue
		var best := 1e9
		var next := b
		for c: Vector2 in [Vector2(1, 1), Vector2(1, -1), Vector2(-1, -1), Vector2(-1, 1)]:
			c *= half + Vector2(0.9, 0.9)
			var far := a.distance_to(c) + c.distance_to(b) + (40.0 if _cuts(box, c, b) else 0.0)
			if a.distance_to(c) > 0.35 and far < best and not _cuts(box, a, c):
				best = far
				next = c
		return plan.in_room(r, Vector3(next.x, a3.y, next.y))
	return to


static func _cuts(box: Rect2, a: Vector2, b: Vector2) -> bool:
	if box.has_point(a):
		return false # it is close to the wall already: any way out will do
	var p := box.position
	var q := box.end
	return Geometry2D.segment_intersects_segment(a, b, p, q) != null or Geometry2D.segment_intersects_segment(a, b, Vector2(p.x, q.y), Vector2(q.x, p.y)) != null


func _act(o: Person, t: ServerPlayer, off: float, sees: bool, cmd: InputCmd, dt: float) -> void:
	o.st.slot = WeaponDB.PISTOL if t.level() >= 3 else WeaponDB.FISTS
	if t.level() < 3:
		# Hold on to them for a second and they are under arrest.
		o.arrest = o.arrest + dt if off < 2.1 and sees and t.body.st.vel.length() < 5.5 else maxf(o.arrest - dt, 0.0)
		if o.arrest > 1.1:
			game.arrest(t)
		return
	if not sees or off > 34.0:
		return
	cmd.buttons |= InputCmd.AIM
	var d := t.body.pos + Vector3(0, 1.1, 0) - o.pos - Vector3(0, FootMotor.EYE, 0)
	cmd.pitch = atan2(d.y, Vector2(d.x, d.z).length())
	if shoot(o, t, off, dt):
		cmd.buttons |= InputCmd.FIRE


## One of them who has somebody in their sights. True when they pull the trigger.
func shoot(o: Person, t: ServerPlayer, off: float, dt: float) -> bool:
	var d := t.body.pos + Vector3(0, 1.1, 0) - o.pos - Vector3(0, FootMotor.EYE, 0)
	o.trigger -= dt
	if o.trigger <= 0.0:
		o.trigger = _rng.randf_range(0.45, 0.95)
		# Worse the faster one moves and the further off one is.
		var spread := 0.02 + off * 0.0012 + t.body.st.vel.length() * 0.007
		var dir := d.normalized() + Vector3(_rng.randfn(0, spread), _rng.randfn(0, spread * 0.7), _rng.randfn(0, spread))
		game.fire(o, null, WeaponDB.PISTOL, o.pos + Vector3(0, FootMotor.EYE, 0), [dir.normalized()], -1.0, 0.45)
		return true
	return false


func _units_on(p: ServerPlayer) -> int:
	var n := 0
	for c in cars:
		if c.target == p:
			n += 1
	return n


## Four times a second: heat goes down, and more of them come.
func populate(dt: float) -> void:
	for p: ServerPlayer in game.players.values():
		if p.level() == 0:
			p.next_unit = -1
		if p.heat <= 0.0:
			continue
		if game.tick - p.seen_tick > FORGET_AFTER:
			p.heat = maxf(p.heat - FORGET * dt, 0.0)
		if not p.body.st.alive or p.level() == 0 or _units_on(p) >= UNITS[p.level()]:
			continue
		# The first one takes as long as it is from the station, and the others are not far behind.
		if p.next_unit < 0:
			p.next_unit = game.tick + int(game.custody.response(p.body.pos) * GameServer.RATE)
		if game.tick >= p.next_unit and _send(p):
			p.next_unit = game.tick + int(game.custody.response(p.body.pos) * 0.2 * GameServer.RATE)


## A place on a road from which somebody could come who is after them, out of their sight and
## with the nose to them: where it is, which way the road goes there, and how fast one drives
## on it. Rather from the side where `home` is, seen from them. Empty if there is none.
func from_afar(at_: Vector3, home := Vector3.ZERO) -> Array:
	# In the country there are few roads, so they come from further off.
	var roads := game.traffic.streets_around(at_, 110.0, 230.0)
	if roads[0].size() < 6:
		roads = game.traffic.streets_around(at_, 110.0, 380.0)
	for tries in 24:
		var e := Traffic.pick(roads, _rng)
		if e < 0:
			break
		var lanes := game.graph.lanes_of(e)
		var l := lanes[_rng.randi() % lanes.size()]
		var s := _rng.randf_range(minf(4.0, l.length * 0.5), maxf(l.length - 4.0, l.length * 0.5))
		var at := l.place(s)
		var off := game.nearest_player(at)
		if off < 85.0 or off > 390.0 or game.car_near(at, 7.0) != null or tries < 18 and game.in_view(at):
			continue
		if tries < 12 and home.length() > 250.0 and (at - at_).dot(home) < 0.0:
			continue
		var ahead := Vector3(-sin(l.heading(s)), 0, -cos(l.heading(s)))
		if ahead.dot((at_ - at).normalized()) < 0.35:
			continue # they were on their way here already
		return [at, l.heading(s), l.limit]
	return []


## From the side where their station is, if there is a road. True if one is on the way.
func _send(p: ServerPlayer) -> bool:
	var from := game.custody.nearest(p.body.pos, true)
	var place := from_afar(p.body.pos, game.custody.door(from) - p.body.pos if from >= 0 else Vector3.ZERO)
	if place.is_empty():
		return false
	var car := Car.new()
	car.mode = Car.POLICE
	car.st.model = CarDB.POLICE
	car.paint = 2
	car.folk = 1
	CarMotor.put(car.st, game.plan, place[0], place[1])
	car.st.vel = Vector3(-sin(place[1]), 0, -cos(place[1])) * minf(place[2] * 1.2, 24.0)
	car.pos = place[0]
	car.yaw = car.st.yaw
	car.target = p
	car.mind = Driver.new(game.graph)
	car.mind.goal = p.body.pos
	car.cmd = InputCmd.new()
	car.left_at = game.tick
	cars.append(car)
	game.add(car)
	return true
