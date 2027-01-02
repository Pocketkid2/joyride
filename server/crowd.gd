class_name Crowd
extends RefCounted
## People on the pavements. They walk from corner to corner, cross when the light
## lets them, run from trouble, and tell the police what they have seen. And whoever works
## in a store stands behind its counter.

const PER_PLAYER := 28
const MOST := 300
const LIE_TICKS := 15 * 60
const HURRY := 5.4 ## m/s, running away
const AT_WORK := 1.2 ## m/s, along the counter
const AT_ONCE := 2.4 ## and if there is a customer
const NOTICES := 14.0 ## metres from which on a customer has a clerk's eye
const HIRE_TICKS := 60 * 60 ## until somebody else takes over from one who died
const OUT := 1.6 ## m/s, from the counter to the power box
const PUZZLES := 48.0 ## metres they could have walked in the time they stand there

var game: GameServer
var graph: RoadGraph
var walkers: Array[Person] = []
var clerks := {} ## room -> who works there
var _vacant := {} ## room -> the tick from which on somebody else will
var _rng := RandomNumberGenerator.new()
var _phases := PackedInt32Array()


func _init(p_game: GameServer) -> void:
	game = p_game
	graph = game.graph
	_rng.randomize()


func step(dt: float) -> void:
	for p in walkers:
		if not p.st.alive or p.gone:
			continue
		if p.st.down > 0.0:
			if game.tumble(p, dt) and p.way != Person.AWAY: # and from wherever that was to the next corner
				_go(p, p.to_corner ^ 3, p.to_corner)
		elif p.st.swims:
			_swim(p, dt)
		else:
			_walk(p, dt)
	for k in range(walkers.size() - 1, -1, -1):
		if walkers[k].gone:
			walkers.remove_at(k)
	for r: int in clerks.keys():
		var p: Person = clerks[r]
		if p.gone:
			clerks.erase(r)
		elif p.st.down > 0.0:
			game.tumble(p, dt)
		elif p.st.alive:
			_tend(p, dt)


# ------------------------------------------------------------ behind the counter

## A clerk goes along the counter to where a customer is and looks at them. With nobody
## there they find something to do, and when they are afraid they put their hands up.
func _tend(p: Person, dt: float) -> void:
	if p.guards():
		p.scared = 0.0
		if _defends(p, dt):
			return
	p.scared = maxf(p.scared - dt, 0.0)
	p.st.held = InputCmd.AIM if p.scared > 0.0 else 0
	if p.errand >= 0.0:
		_errand(p, dt)
		return
	var along := p.b - p.a
	var long := along.length()
	along /= long
	var on := clampf((p.st.pos - p.a).dot(along), 0.0, long)
	var place := p.a + along * on
	if place.distance_squared_to(p.st.pos) > 0.16: # something has thrown them over it, or beside
		var cmd := InputCmd.new()
		cmd.yaw = atan2(p.st.pos.x - place.x, p.st.pos.z - place.z)
		cmd.move_y = 60
		cmd.buttons = InputCmd.JUMP
		cmd.quantize()
		FootMotor.step(p.st, cmd, game.plan, dt)
		p.pos = p.st.pos
		p.yaw = p.st.yaw
		return
	var who := _customer(p)
	var looks := p.faces
	if who != null:
		var d := who.pos - p.st.pos
		looks = atan2(-d.x, -d.z)
		p.s = clampf((who.pos - p.a).dot(along), 0.0, long)
		p.idle = _rng.randf_range(3.0, 6.0)
	else:
		p.idle -= dt
		if p.idle <= 0.0:
			p.idle = _rng.randf_range(6.0, 20.0)
			p.s = _rng.randf() * long
	if p.scared > 0.0:
		p.s = on
	var to := on if absf(p.s - on) < 0.25 and p.st.vel == Vector3.ZERO else move_toward(on, p.s, (AT_WORK if who == null else AT_ONCE) * dt)
	p.st.vel = along * (to - on) / dt
	if who == null and to != on:
		looks = atan2(-p.st.vel.x, -p.st.vel.z)
	p.st.pos = p.a + along * to
	p.st.yaw = rotate_toward(p.st.yaw, looks, 5.0 * dt)
	p.pos = p.st.pos
	p.yaw = p.st.yaw


## The lights are out. Whoever works in that room goes to see why.
func lights_out(r: int) -> void:
	var p: Person = clerks.get(r)
	if p != null and p.st.alive and p.errand < 0.0:
		p.errand = 0.0
		p.s = clampf((p.st.pos - p.a).dot((p.b - p.a).normalized()), 0.0, p.a.distance_to(p.b))


## Whether somebody stands behind the counter in there who would mind what one does.
func minded(r: int) -> bool:
	var p: Person = clerks.get(r)
	return p != null and p.st.alive and p.errand < 0.0


## From behind the counter round its far end, through the front door and along the wall to
## the box with the switches.
func errand_way(p: Person) -> PackedVector3Array:
	var plan := game.plan
	var by := plan.room_plan(p.room)
	var side := -signf(by.door)
	var hz := plan.ob_hz[plan.room_ob[p.room]]
	var way := PackedVector3Array([p.a + (p.b - p.a).normalized() * p.s])
	for at: Vector2 in [Vector2(side * -11.3, 0.22), Vector2(side * -11.3, -1.9), Vector2(by.door, -hz + 1.4), Vector2(by.door, -hz - 1.3), by.power + Vector2(0, -0.2)]:
		way.append(plan.in_room(p.room, Vector3(at.x, 0.0, at.y)))
	return way


func _errand(p: Person, dt: float) -> void:
	var way := errand_way(p)
	var long := 0.0
	for k in way.size() - 1:
		long += way[k].distance_to(way[k + 1])
	var last := way.size() - 1
	p.errand += OUT * dt
	var back := p.errand > long + PUZZLES
	var d := minf(p.errand, long) if not back else long * 2.0 + PUZZLES - p.errand
	if d <= 0.0:
		p.errand = -1.0
		return
	var to := way[last]
	var dir := game.plan.in_room(p.room, Vector3(0, 0, 1)) - game.plan.in_room(p.room, Vector3.ZERO) # to the wall
	if d < long:
		for k in last:
			var leg := way[k].distance_to(way[k + 1])
			if d <= leg:
				to = way[k].lerp(way[k + 1], d / leg)
				dir = (way[k + 1] - way[k]) * (-1.0 if back else 1.0)
				break
			d -= leg
	to.y = game.plan.ground(to.x, to.z, to.y + 0.6).x
	if Vector2(to.x - p.st.pos.x, to.z - p.st.pos.z).length() > 0.5: # thrown out of their way
		p.errand -= OUT * dt
		var cmd := InputCmd.new()
		cmd.yaw = atan2(p.st.pos.x - to.x, p.st.pos.z - to.z)
		cmd.move_y = 60
		cmd.quantize()
		FootMotor.step(p.st, cmd, game.plan, dt)
	else:
		p.st.vel = (to - p.st.pos) / dt
		p.st.pos = to
		p.st.yaw = rotate_toward(p.st.yaw, atan2(-dir.x, -dir.z), 6.0 * dt)
	p.pos = p.st.pos
	p.yaw = p.st.yaw


## An officer does not look on while somebody works at the lock of the evidence room, or
## comes out of it.
func _catches(p: Person) -> void:
	var plan := game.plan
	if plan.room_at(p.pos) != p.room:
		return
	for pl: ServerPlayer in game.players.values():
		if pl == p.target or pl.job is Duty or not pl.body.st.alive or pl.body.car != null or plan.room_at(pl.body.pos) != p.room:
			continue
		var at := plan.to_room(p.room, pl.body.pos)
		var at_lock := game.works.busy(pl) and Vector2(at.x, at.z).distance_to(plan.room_plan(p.room).lock) < 1.7
		if (at_lock or plan.behind_lock(p.room, pl.body.pos)) and plan.clear(p.pos + Vector3(0, 1.6, 0), pl.body.brow() + Vector3(0, 0.2, 0)):
			p.target = pl
			game.police.charge(pl, 36.0, 2)


## The officer at the counter of a police station helps whoever comes in, but shoots at who
## has attacked them, is at what lies there under lock and key, or has three stars.
func _defends(p: Person, dt: float) -> bool:
	if p.target != null and (not p.target.body.st.alive or p.target.job is Jail or p.target.level() == 0 and p.target.body.pos.distance_to(p.pos) > 60.0):
		p.target = null # that is over
	_catches(p)
	var foe: ServerPlayer = null
	var least := 24.0
	for pl: ServerPlayer in game.players.values():
		var off := pl.body.pos.distance_to(p.pos)
		if off < least and pl.body.st.alive and pl.body.car == null and pl.job is not Jail and (pl == p.target or pl.level() >= 3) and game.plan.clear(p.pos + Vector3(0, 1.6, 0), pl.body.brow()):
			least = off
			foe = pl
	if foe == null:
		p.st.slot = WeaponDB.FISTS
		p.st.pitch = 0.0
		p.trigger = 0.8
		return false
	var d := foe.body.heart() - p.pos - Vector3(0, FootMotor.EYE, 0)
	p.st.slot = WeaponDB.PISTOL
	p.st.vel = Vector3.ZERO
	p.st.pitch = atan2(d.y, Vector2(d.x, d.z).length())
	p.st.yaw = rotate_toward(p.st.yaw, atan2(-d.x, -d.z), 9.0 * dt)
	p.yaw = p.st.yaw
	p.st.held = InputCmd.AIM
	if game.police.shoot(p, foe, least, dt):
		p.st.held |= InputCmd.FIRE
		p.fired_until = game.tick + 20
	return true


## The nearest player in the store.
func _customer(p: Person) -> Person:
	var best: Person = null
	var least := NOTICES
	for pl: ServerPlayer in game.players.values():
		var d := pl.body.pos.distance_to(p.pos)
		if d < least and pl.body.st.alive and pl.body.car == null and game.plan.room_at(pl.body.pos) == p.room:
			least = d
			best = pl.body
	return best


## Whether a clerk in that kind of store sells something to somebody who stands there.
func serves(kind: int, at: Vector3) -> bool:
	for r: int in clerks:
		var p: Person = clerks[r]
		if p.st.alive and p.st.down <= 0.0 and p.scared <= 0.0 and p.st.held & InputCmd.AIM == 0 and p.pos.distance_squared_to(at) < (Stores.REACH + 0.8) * (Stores.REACH + 0.8) and game.plan.ob_look[game.plan.room_ob[r]] & 15 == kind:
			return true
	return false


## Every store near a player has somebody in it. One who died is not replaced at once,
## nor before anybody's eyes.
func _open_stores(at: Vector3) -> void:
	var plan := game.plan
	for r in plan.room_ob.size():
		var from := plan.posts[r * 3]
		if clerks.has(r) or from.distance_squared_to(at) > NetConfig.SEE_PEOPLE * NetConfig.SEE_PEOPLE:
			continue
		if _vacant.has(r) and (game.tick < _vacant[r] or game.nearest_player(from) < 25.0):
			continue
		_vacant.erase(r)
		hire(r)


func hire(r: int) -> Person:
	var plan := game.plan
	var p := Person.new()
	p.role = Person.CLERK
	p.room = r
	p.look = Stores.KINDS.find(plan.ob_look[plan.room_ob[r]] & 15) | (_rng.randi() & 0xFFF) << 4
	p.a = plan.posts[r * 3]
	p.b = plan.posts[r * 3 + 1]
	var out := plan.posts[r * 3 + 2]
	p.faces = atan2(-out.x, -out.z)
	p.s = _rng.randf() * p.a.distance_to(p.b)
	p.st.pos = p.a + (p.b - p.a).normalized() * p.s
	p.st.grounded = true
	p.st.yaw = p.faces
	p.yaw = p.faces
	p.pos = p.st.pos
	clerks[r] = p
	game.add(p)
	return p


# ------------------------------------------------------------ on the pavements

func _walk(p: Person, dt: float) -> void:
	if p.gets_out(game.tick):
		p.st.vel = Vector3.ZERO
		return
	p.scared = maxf(p.scared - dt, 0.0)
	var speed := HURRY if p.scared > 0.0 else p.pace
	var to := p.st.pos
	if p.way != Person.AWAY and _past_cars(p, speed, dt):
		return
	match p.way:
		Person.ALONG:
			var was := p.s
			p.s = move_toward(p.s, p.until, speed * dt)
			to = graph.pavement(p.to_corner >> 2, p.to_corner & 1, p.s)
			var gap := to - p.pos
			if gap.length() > speed * dt * 1.5: # where the road bends the pavement is longer, or shorter
				gap = gap.limit_length(speed * dt * 1.2)
				to = Vector3(p.pos.x + gap.x, game.plan.ground(p.pos.x + gap.x, p.pos.z + gap.z, p.pos.y + 0.6).x, p.pos.z + gap.z)
				p.s = was
			if p.s == p.until:
				_choose(p)
		Person.OVER:
			if p.s < 0.3 and p.scared <= 0.0 and p.to_corner ^ p.from_corner == 1 and _wait(p):
				p.idle += dt
				p.st.vel = Vector3.ZERO
				return
			p.idle = 0.0
			p.s += speed * dt
			var flat := p.a.lerp(p.b, minf(p.s / p.until, 1.0))
			to = Vector3(flat.x, game.plan.ground(flat.x, flat.z, maxf(p.a.y, p.b.y) + 1.0).x, flat.z)
			if p.s >= p.until:
				_choose(p)
		Person.AWAY: # there is no pavement out here
			var d := p.a * speed * dt
			var out := game.plan.push_out(p.st.pos.x + d.x, p.st.pos.z + d.z, 0.34, p.st.pos.y + 0.5, p.st.pos.y + 1.7)
			var g := game.plan.ground(out.x, out.y, p.st.pos.y + 0.6)
			if g.y == Island.WATER and g.x < p.st.pos.y - 0.004: # but out of it they go
				p.a = -p.a
				return
			to = Vector3(out.x, g.x, out.y)
			p.st.pos = to
			WayRound.keep_out(game, p)
			if p.st.pos != to: # along whatever stands there
				to = p.st.pos
				p.a = p.a.rotated(Vector3.UP, (0.06 if p.eid % 2 == 0 else -0.06))
			p.st.pos = p.pos
	p.st.vel = (to - p.st.pos) / dt
	p.st.vel.y = 0.0
	p.st.pos = to
	if p.st.vel.length_squared() > 0.01:
		p.st.yaw = atan2(-p.st.vel.x, -p.st.vel.z)
	p.pos = p.st.pos
	p.yaw = p.st.yaw


## Where their way along the pavement or over a road leads, `s` metres from where it begins.
func _way_at(p: Person, at: float) -> Vector3:
	if p.way == Person.ALONG:
		return graph.pavement(p.to_corner >> 2, p.to_corner & 1, at)
	var flat := p.a.lerp(p.b, clampf(at / p.until, 0.0, 1.0))
	return Vector3(flat.x, game.plan.ground(flat.x, flat.z, maxf(p.a.y, p.b.y) + 1.0).x, flat.z)


const SEES := 5.0 ## metres ahead that they see a car in their way
const WAITS := 3.0 ## seconds until they turn back if there is no way past it

## Nobody walks through a car that stands on the pavement, or on a crossing: they leave their
## way, go round it and come back to it behind it. True as long as they are busy with that.
func _past_cars(p: Person, speed: float, dt: float) -> bool:
	var ends := p.until
	if p.beyond < 0.0:
		if game.tick < p.looks_at:
			return false
		p.looks_at = game.tick + WayRound.EVERY + p.eid % 3
		var boxes := WayRound.boxes_near(game, p.pos)
		if boxes.is_empty():
			return false
		var here := Vector2(p.pos.x, p.pos.z)
		var inside := func(at: Vector3, more: float) -> bool:
			return boxes.any(func(b: Array) -> bool: return WayRound.through(b, Vector2(at.x, at.z), Vector2(at.x, at.z), more))
		var ahead := _way_at(p, move_toward(p.s, ends, SEES))
		if not boxes.any(func(b: Array) -> bool: return WayRound.through(b, here, Vector2(ahead.x, ahead.z), 0.3)):
			return false
		# The first place on their way behind it.
		var at := p.s
		var was := false
		while absf(at - p.s) < absf(ends - p.s):
			at = move_toward(at, ends, 0.5)
			var blocked: bool = inside.call(_way_at(p, at), 0.45)
			if was and not blocked:
				break
			was = was or blocked
		p.stuck = 0.0
		if inside.call(_way_at(p, at), 0.3): # it stands right where they were going
			_turn_back(p)
			return false
		p.beyond = at
	var goal := _way_at(p, p.beyond)
	var step := p.round_it.next(game, p, goal)
	var d := Vector3(step.x - p.pos.x, 0.0, step.z - p.pos.z)
	var left := Vector2(goal.x - p.pos.x, goal.z - p.pos.z).length()
	if left < maxf(speed * dt, 0.1):
		p.s = p.beyond
		p.beyond = -1.0
		return false
	var flat := p.pos + d.limit_length(speed * dt)
	var out := game.plan.push_out(flat.x, flat.z, 0.3, p.pos.y + 0.5, p.pos.y + 1.7)
	p.st.pos = Vector3(out.x, game.plan.ground(out.x, out.y, p.pos.y + 0.6).x, out.y)
	WayRound.keep_out(game, p)
	var went := Vector3(p.st.pos.x - p.pos.x, 0.0, p.st.pos.z - p.pos.z)
	p.stuck = p.stuck + dt if went.length() < speed * dt * 0.3 else maxf(p.stuck - dt, 0.0)
	if p.stuck > WAITS: # back where they have come from, which is always free
		p.stuck = 0.0
		_turn_back(p)
		return true
	p.st.vel = went / dt
	if went.length_squared() > 1e-5:
		p.st.yaw = atan2(-went.x, -went.z)
	p.pos = p.st.pos
	p.yaw = p.st.yaw
	return true


func _turn_back(p: Person) -> void:
	var at := p.s
	if p.way == Person.ALONG:
		_go(p, p.to_corner, p.from_corner)
	else:
		var a := p.a
		p.a = p.b
		p.b = a
		at = p.until - p.s
		var from := p.from_corner
		p.from_corner = p.to_corner
		p.to_corner = from
	p.s = at
	p.beyond = at
	p.looks_at = game.tick + 90


## Whoever has ended up in the water makes for the nearest land.
func _swim(p: Person, dt: float) -> void:
	p.scared = maxf(p.scared - dt, 0.0)
	p.idle -= dt
	if p.idle <= 0.0:
		p.idle = 2.0
		p.a = _shore(p.st.pos)
	var cmd := InputCmd.new()
	cmd.yaw = atan2(-p.a.x, -p.a.z)
	cmd.move_y = 127
	cmd.buttons = InputCmd.JUMP
	cmd.quantize()
	FootMotor.step(p.st, cmd, game.plan, dt)
	p.pos = p.st.pos
	p.yaw = p.st.yaw
	if not p.st.swims and p.st.grounded:
		p.idle = 0.0
		make_off(p)


func _shore(at: Vector3) -> Vector3:
	for off: float in [4.0, 8.0, 15.0, 30.0, 60.0, 120.0]:
		for k in 16:
			var way := Vector3.RIGHT.rotated(Vector3.UP, k * TAU / 16.0)
			if game.plan.ground(at.x + way.x * off, at.z + way.z * off, at.y + 2.0).y != Island.WATER:
				return way
	return Vector3.RIGHT


## Whether somebody is where cars go, or may be at any moment. Those on the pavement are not,
## nor those who stand at the corner until it is their turn.
func on_the_road(p: Person) -> bool:
	if p.role == Person.CLERK:
		return p.st.down > 0.0
	return p.st.down > 0.0 or p.way == Person.AWAY or p.beyond >= 0.0 or p.way == Person.OVER and (p.s >= 0.3 or p.scared > 0.0)


## Before stepping into a road: is it not yet time?
func _wait(p: Person) -> bool:
	var e := p.to_corner >> 2
	var node := game.plan.edge_b[e] if p.to_corner & 2 else game.plan.edge_a[e]
	if graph.has_light(node):
		return RoadGraph.light(node, graph.phase_of(node, e), game.tick) != 2
	if p.idle > 9.0:
		return false
	for l in graph.lanes_of(e):
		for c: Car in l.cars:
			if c.speed > 1.0 and c.pos.distance_squared_to(p.pos) < 900.0:
				return true
	return false


func _go(p: Person, from: int, to: int) -> void:
	p.from_corner = from
	p.to_corner = to
	p.beyond = -1.0
	if from ^ to == 2:
		p.way = Person.ALONG
		p.s = graph.end_s(from)
		p.until = graph.end_s(to)
	else:
		p.way = Person.OVER
		p.s = 0.0
		p.a = p.st.pos
		p.b = graph.corner_pos(to)
		p.until = maxf(p.a.distance_to(p.b), 0.1)


func _choose(p: Person) -> void:
	var on := graph.walks(p.to_corner, _phases)
	var best := -1
	var most := -1e9
	for k in on.size():
		if on[k] == p.from_corner and on.size() > 1:
			continue
		var score := _rng.randf() - (0.45 if on[k] ^ p.to_corner == 1 else 0.0)
		if p.scared > 0.0:
			score = graph.corner_pos(on[k]).distance_to(p.scare_from) * 0.01 + _rng.randf() * 0.1
		if score > most:
			most = score
			best = on[k]
	_go(p, p.to_corner, best if best >= 0 else p.from_corner)


## Something frightening happened. Whoever is near runs.
func scare(at: Vector3, reach: float) -> void:
	for p in walkers:
		if p.st.alive and p.pos.distance_squared_to(at) < reach * reach:
			if p.scared <= 0.0 and p.way == Person.ALONG:
				if graph.corner_pos(p.to_corner).distance_to(at) < graph.corner_pos(p.from_corner).distance_to(at):
					var s := p.s
					_go(p, p.to_corner, p.from_corner)
					p.s = s
			elif p.way == Person.AWAY:
				p.a = _flat(p.pos - at)
			p.scared = _rng.randf_range(6.0, 11.0)
			p.scare_from = at
	game.fares.scare(at, reach)
	game.bathers.scare(at, reach)
	reach = minf(reach, 20.0)
	for p: Person in clerks.values():
		if p.st.alive and p.pos.distance_squared_to(at) < reach * reach:
			p.scared = _rng.randf_range(6.0, 11.0)


static func _flat(d: Vector3) -> Vector3:
	return Vector3(d.x, 0.0, d.z).normalized() if absf(d.x) + absf(d.z) > 0.01 else Vector3.RIGHT


## Whether anybody alive could have seen that.
func witness(at: Vector3, reach: float) -> bool:
	for some: Array in [walkers, clerks.values()]:
		for p: Person in some:
			if p.st.alive and p.pos.distance_squared_to(at) < reach * reach and game.plan.clear(p.pos + Vector3(0, 1.6, 0), at + Vector3(0, 1.3, 0)):
				return true
	return game.bathers.witness(at, reach)


## How many people there are about, by what the land is used for.
static func _busy(use: int) -> float:
	match use:
		Island.CITY, Island.PLAZA:
			return 1.0
		Island.BEACH, Island.PARK, Island.COMMON:
			return 0.7
		Island.LAWN, Island.YARD, Island.BARE:
			return 0.4
	return 0.25


## Clear those who are far from everybody.
func tidy() -> void:
	for p in walkers:
		var far := game.nearest_player(p.pos)
		if far > NetConfig.SEE_PEOPLE + 25.0 or not p.st.alive and game.tick - p.dead_since > LIE_TICKS or p.way == Person.AWAY and p.scared <= 0.0 and far > 70.0:
			game.remove(p)
	for r: int in clerks:
		var p: Person = clerks[r]
		if not p.st.alive:
			_vacant[r] = p.dead_since + HIRE_TICKS
		if game.nearest_player(p.pos) > NetConfig.SEE_PEOPLE + 25.0 or not p.st.alive and game.tick - p.dead_since > LIE_TICKS:
			game.remove(p)


func populate(pl: ServerPlayer) -> void:
	var at := pl.body.pos
	_open_stores(at)
	var around := 0
	for p in walkers:
		if p.pos.distance_squared_to(at) < 22500.0:
			around += 1
	var fresh := pl.near.is_empty()
	var roads := game.traffic.streets_around(at, 0.0, 150.0)
	var room := mini(int(roads[0].size() * 1.3), roundi(PER_PLAYER * _busy(game.plan.use_at(at.x, at.z))))
	for tries in (20 if fresh else 5):
		if around >= room or walkers.size() >= MOST:
			break
		if _spawn_near(roads, 10.0 if fresh else 62.0):
			around += 1


func _spawn_near(roads: Array, least: float) -> bool:
	var e := Traffic.pick(roads, _rng)
	if e < 0 or not graph.has_pavement(e):
		return false
	var from := e * 4 + _rng.randi_range(0, 3)
	var a := graph.end_s(from)
	var b := graph.end_s(from ^ 2)
	var s := _rng.randf_range(minf(a, b), maxf(a, b))
	var p := graph.pavement(e, from & 1, s)
	var far := game.nearest_player(p)
	if far < least or far > 148.0 or WayRound.boxes_near(game, p).any(func(b: Array) -> bool: return WayRound.through(b, Vector2(p.x, p.z), Vector2(p.x, p.z), 0.5)):
		return false
	var who := spawn(p, Outfit.someone(game.plan.folk_at(p.x, p.z), _rng))
	_go(who, from, from ^ 2)
	who.s = s
	return true


func spawn(at: Vector3, look: int, from: Car = null, seat := 0) -> Person:
	var p := Person.new()
	p.role = Person.WALKER
	p.look = look
	if from != null:
		p.out_of = from.eid
		p.out_seat = seat
		p.out_until = game.tick + int(GameServer.GET_OUT * GameServer.RATE)
		p.st.yaw = from.yaw
		p.yaw = from.yaw
	p.pace = _rng.randf_range(1.15, 1.75)
	p.st.pos = at
	p.pos = at
	walkers.append(p)
	game.add(p)
	return p


## Whoever can leaves a car of the traffic and runs for the nearest pavement.
## `dragged` if somebody pulls the driver out, which they do not walk away from as fast.
func bail_out(from: Car, dragged := false) -> void:
	for seat in 4:
		if from.folk >> seat & 1:
			_flee(from, seat, dragged and seat == 0)
	from.folk = 0


func _flee(from: Car, seat: int, dragged: bool) -> void:
	var at := game.beside(from, -1.0 if seat % 2 == 0 else 1.0)
	if seat > 1:
		at += Vector3(sin(from.yaw), 0, cos(from.yaw)) * 0.8
	if dragged:
		var on := at + (at - from.pos).slide(Vector3.UP).normalized() * 0.9
		if game.plan.push_out(on.x, on.z, 0.34, at.y + 0.5, at.y + 1.7).distance_to(Vector2(on.x, on.z)) < 0.05:
			at = Vector3(on.x, maxf(game.plan.ground(on.x, on.z, at.y + 0.6).x, at.y - 0.6), on.z)
	var p := spawn(at, from.look_of(seat), from, seat)
	p.st.health = maxi(ActorState.MAX_HEALTH - int(from.harm[seat]), 1)
	if dragged:
		p.out_until += int(GameServer.DRAG * 0.5 * GameServer.RATE)
	make_off(p)


## Somebody who has belonged to a mission goes their own way from now on.
func adopt(p: Person) -> void:
	walkers.append(p)
	p.st.held = 0
	p.st.slot = WeaponDB.FISTS
	make_off(p)
	p.scared = 1.0


## Frightened, and away from here: to the nearest pavement, if there is one.
func make_off(p: Person) -> void:
	var at := p.st.pos
	p.scared = 9.0
	p.scare_from = at
	var best := -1
	var least := 45.0
	for e in graph.edges_near(at):
		if graph.has_pavement(e):
			for c in range(e * 4, e * 4 + 4):
				var d := graph.corner_pos(c).distance_to(at)
				if d < least:
					least = d
					best = c
	if best >= 0:
		_go(p, best ^ 3, best) # straight there
	else:
		p.way = Person.AWAY
		p.a = Vector3.RIGHT.rotated(Vector3.UP, _rng.randf() * TAU)
