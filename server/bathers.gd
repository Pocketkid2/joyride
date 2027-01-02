class_name Bathers
extends RefCounted
## People at the public beaches: on towels and in low chairs, ankle-deep in the water, swimming,
## at the net, and a lifeguard up in every tower. Where each of them is comes with the island, see
## Sands; here they are there as long as somebody is near enough to see them.
##
## Most of them do nothing at all, and that costs nothing. When there is a shot, or a car comes
## across the sand, they get up and run like anybody else, and belong to the Crowd from then on.

const MOST := 300 ## at once on all beaches together
const COMES := 135.0 ## metres from a player within which they are there
const GOES := 160.0
const BACK := 90 * 60 ## ticks until somebody else has that place, and only if nobody is looking
const UNSEEN := 45.0 ## metres from which on one does not see them turn up
const PADDLES := 0.62 ## m/s, in the shallow water
const SWIMS := 0.85
const STROLL := 7.0 ## metres that they go from their place, in and along the water
const WARY := 11.0 ## metres round a car on the sand in which nobody stays lying

var game: GameServer
var people := {} ## row of Island.sands -> who is there
var _vacant := {} ## and from which tick on there may be somebody again
var _spots: Array[PackedInt32Array] = [] ## for each beach the rows at which somebody is
var _were := {} ## number of a player -> where they were when we last looked
var _rng := RandomNumberGenerator.new()


func _init(p_game: GameServer) -> void:
	game = p_game
	_rng.randomize()
	for b in game.plan.beaches.size():
		_spots.append(PackedInt32Array())
	for n in Sands.many(game.plan):
		if is_taken(game.plan, n):
			var at := Sands.at(game.plan, n)
			var b := Sands.beach_at(game.plan, at.x, at.y, 60.0)
			if b >= 0:
				_spots[b].append(n)


## Whether somebody belongs there.
static func is_taken(plan: Island, n: int) -> bool:
	match int(plan.sands[n * Sands.EACH]):
		Sands.TOWEL, Sands.CHAIR:
			return int(plan.sands[n * Sands.EACH + 4]) & 3 != Sands.NOBODY
		Sands.WADER, Sands.SWIMMER, Sands.PLAYER, Sands.GUARD:
			return true
	return false


func clear() -> void:
	people.clear()
	_vacant.clear()
	_were.clear()


# ------------------------------------------------------------ coming and going

func populate(pl: ServerPlayer) -> void:
	var at := pl.body.pos
	# Nobody is to turn up before one's eyes, but for who has only just got here.
	var fresh: bool = pl.near.is_empty() or at.distance_to(_were.get(pl.peer, Vector3.INF)) > COMES
	_were[pl.peer] = at
	var dark := Day.dark_at(game.tick)
	for b in _spots.size():
		var beach: Array = game.plan.beaches[b]
		if Vector2(beach[1] - at.x, beach[2] - at.z).length() > beach[3] + COMES:
			continue
		for n in _spots[b]:
			if people.size() >= MOST:
				return
			if people.has(n) or game.tick < _vacant.get(n, 0):
				continue
			var p := Sands.at(game.plan, n)
			var far := Vector2(p.x - at.x, p.y - at.z).length()
			if far > COMES or dark > Sands.leaves_at(p) * 0.8 or not fresh and far < UNSEEN:
				continue
			_vacant.erase(n)
			_comes(n)


func _comes(n: int) -> void:
	var plan := game.plan
	var row := n * Sands.EACH
	var what := int(plan.sands[row])
	var look := int(plan.sands[row + 4])
	var at := Sands.at(plan, n)
	var p := Person.new()
	p.role = Person.LIFEGUARD if what == Sands.GUARD else Person.BATHER
	p.look = hash([n, look, game.tick / 72000]) & 0xFFFF # twenty minutes later it is somebody else
	p.st.yaw = plan.sands[row + 3]
	p.faces = p.st.yaw
	p.st.pos = Vector3(at.x, plan.ground(at.x, at.y, plan.land_y(at.x, at.y) + (Sands.DECK_HIGH + 0.8 if what == Sands.GUARD else 0.5)).x, at.y)
	p.a = p.st.pos
	p.b = p.st.pos
	p.idle = _rng.randf() * 9.0
	match what:
		Sands.TOWEL:
			p.rest = [0, Protocol.BASKS, Protocol.PRONE, Protocol.SITS][look & 3]
		Sands.CHAIR:
			p.rest = Protocol.LOUNGES
		Sands.PLAYER:
			p.rest = Protocol.PLAYS
		Sands.SWIMMER:
			p.st.swims = true
			p.st.pos.y = Island.WATER_Y - FootMotor.FLOAT
	p.pos = p.st.pos
	p.yaw = p.st.yaw
	people[n] = p
	game.add(p)


func tidy() -> void:
	var dark := Day.dark_at(game.tick)
	for n: int in people.keys():
		var p: Person = people[n]
		if p.gone or game.nearest_player(p.pos) > GOES or not p.st.alive and game.tick - p.dead_since > Crowd.LIE_TICKS:
			if not p.st.alive:
				_vacant[n] = game.tick + BACK
			if not p.gone:
				game.remove(p)
			people.erase(n)
		elif p.st.alive and p.st.down <= 0.0 and dark > Sands.leaves_at(Sands.at(game.plan, n)):
			_runs(n, p, p.pos)
			p.scared = 0.0 # they take their time


# ------------------------------------------------------------ what they do

func step(dt: float) -> void:
	_cars()
	for n: int in people.keys():
		var p: Person = people[n]
		if p.gone:
			people.erase(n)
		elif p.st.down > 0.0:
			p.rest = 0
			if game.tumble(p, dt):
				_runs(n, p, p.scare_from if p.scared > 0.0 else p.pos)
		elif not p.st.alive:
			pass
		elif p.scared > 0.0:
			_runs(n, p, p.scare_from)
		else:
			match int(game.plan.sands[n * Sands.EACH]):
				Sands.WADER:
					_wades(p, dt)
				Sands.SWIMMER:
					_swims(p, dt)
				Sands.GUARD:
					_watches(p, dt)


## To and fro at the edge of the water, with long stops.
func _wades(p: Person, dt: float) -> void:
	p.idle -= dt
	p.st.vel = Vector3.ZERO
	var d := Vector2(p.b.x - p.st.pos.x, p.b.z - p.st.pos.z)
	if d.length() < 0.08:
		if p.idle <= 0.0:
			p.idle = _rng.randf_range(7.0, 26.0)
			for tries in 6:
				var q := Vector2(p.a.x, p.a.z) + Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(1.5, STROLL)
				var off := game.plan.coast_at(q.x, q.y)
				if off > -8.0 and off < 3.5 and not game.plan.in_something(q.x, q.y, 0.6):
					p.b = Vector3(q.x, 0.0, q.y)
					break
		return
	var go := d.limit_length(PADDLES * dt)
	var x := p.st.pos.x + go.x
	var z := p.st.pos.z + go.y
	p.st.pos = Vector3(x, game.plan.ground(x, z, p.st.pos.y + 0.6).x, z)
	p.st.vel = Vector3(go.x, 0.0, go.y) / dt
	p.st.yaw = rotate_toward(p.st.yaw, atan2(-d.x, -d.y), 3.0 * dt)
	p.pos = p.st.pos
	p.yaw = p.st.yaw


## Round and round in front of the beach.
func _swims(p: Person, dt: float) -> void:
	p.st.yaw = wrapf(p.st.yaw + dt * SWIMS / STROLL * (1.0 if p.look & 1 else -1.0), -PI, PI)
	p.st.vel = Vector3(-sin(p.st.yaw), 0.0, -cos(p.st.yaw)) * SWIMS
	var to := p.st.pos + p.st.vel * dt
	to.y = Island.WATER_Y - FootMotor.FLOAT
	p.st.pos = to
	p.pos = to
	p.yaw = p.st.yaw


## A lifeguard looks along the beach, first to one side and then to the other.
func _watches(p: Person, dt: float) -> void:
	p.idle -= dt
	if p.idle <= 0.0:
		p.idle = _rng.randf_range(3.0, 9.0)
		p.s = _rng.randf_range(-0.9, 0.9)
	var to := p.faces + p.s
	if absf(angle_difference(p.st.yaw, to)) > 0.01:
		p.st.yaw = rotate_toward(p.st.yaw, to, 0.9 * dt)
		p.yaw = p.st.yaw


# ------------------------------------------------------------ trouble

## Whoever drives across the sand has it for themselves.
func _cars() -> void:
	if people.is_empty():
		return
	for pl: ServerPlayer in game.players.values():
		var c: Car = pl.body.car
		if c == null or c.st.vel.length_squared() < 6.0 or c.pos.y > 12.0 or Sands.beach_at(game.plan, c.pos.x, c.pos.z, 30.0) < 0:
			continue
		scare(c.pos + c.st.vel * 0.45, WARY)


## Something frightening happened: whoever is near gets up and runs. A lifeguard stays longer than others.
func scare(at: Vector3, reach: float) -> void:
	for p: Person in people.values():
		if p.st.alive and p.scared <= 0.0 and p.pos.distance_squared_to(at) < reach * reach * (1.0 if p.role == Person.BATHER else 0.2):
			p.scared = _rng.randf_range(6.0, 11.0)
			p.scare_from = at


func witness(at: Vector3, reach: float) -> bool:
	for p: Person in people.values():
		if p.st.alive and p.pos.distance_squared_to(at) < reach * reach and game.plan.clear(p.pos + Vector3(0, 1.0 if p.rest != 0 else 1.6, 0), at + Vector3(0, 1.3, 0)):
			return true
	return false


## From here on they are one of the crowd, on the way to somewhere else.
func _runs(n: int, p: Person, from: Vector3) -> void:
	people.erase(n)
	_vacant[n] = game.tick + BACK
	p.rest = 0
	if p.st.swims:
		p.idle = 0.0
		game.crowd.walkers.append(p)
		return
	game.crowd.walkers.append(p)
	game.crowd.make_off(p)
	if p.way == Person.AWAY:
		p.a = Crowd._flat(p.pos - from)
	p.scare_from = from


# ------------------------------------------------------------ where a bullet hits them

## How far on a bullet hits somebody who lies or sits there, and whether that is their head: 1 if it is.
static func ray(from: Vector3, dir: Vector3, p: Person) -> Vector2:
	var ahead := Vector3(-sin(p.st.yaw), 0.0, -cos(p.st.yaw))
	var at := p.st.pos
	var tall := p.tall()
	var head: Vector3
	var low: Vector3
	var high: Vector3
	if p.rest == Protocol.BASKS or p.rest == Protocol.PRONE:
		head = at - ahead * 0.70 * tall + Vector3(0, 0.16, 0)
		low = at + ahead * 0.85 * tall + Vector3(0, 0.12, 0)
		high = at - ahead * 0.50 * tall + Vector3(0, 0.15, 0)
	else:
		var seat := 0.14 if p.rest == Protocol.SITS else 0.30
		head = at - ahead * 0.24 + Vector3(0, seat + 0.64 * tall, 0)
		low = at + ahead * 0.5 + Vector3(0, seat + 0.05, 0)
		high = at - ahead * 0.14 + Vector3(0, seat + 0.42, 0)
	var hit := _ball(from, dir, head, GameServer.HEAD_R)
	if hit < 1e9:
		return Vector2(hit, 1.0)
	var best := 1e9
	for k in 6:
		best = minf(best, _ball(from, dir, low.lerp(high, k / 5.0), 0.21))
	if p.rest == Protocol.SITS or p.rest == Protocol.LOUNGES: # and the trunk
		for k in 3:
			best = minf(best, _ball(from, dir, high.lerp(at - ahead * 0.04 + Vector3(0, 0.25, 0), k / 2.0), 0.22))
	return Vector2(best, 0.0)


static func _ball(from: Vector3, dir: Vector3, at: Vector3, r: float) -> float:
	var to := at - from
	var along := to.dot(dir)
	var past := r * r - (to - dir * along).length_squared()
	return along - sqrt(past) if past > 0.0 and along > 0.0 else 1e9
