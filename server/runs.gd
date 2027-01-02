class_name Runs
extends RefCounted
## Cargo runs, which is what one does for a living here.
##
## Briefcases turn up now and then, not far from somebody, and everybody sees them and how long
## they will be there. Whoever takes one is told where it is wanted and has so long to get it
## there. Meanwhile everybody sees who has it: they can help, or take it. From time to time
## the tide washes something far more valuable up on the coast.
##
## One carries it in one's hand. It can go into the trunk of a car, and stays there until somebody
## takes it out again. Where it is wanted one has to walk in with it.

const MOST := 5 ## on the whole island at once, with what somebody has in their hands. One of them is the tide's.
const AT_FIRST := 3 ## when somebody comes to an empty island, and one of them is a person: see Fares
const PEOPLE := 0.4 ## the share of people who want to be taken somewhere among what turns up
const NEAR := 1500.0
const DOOR := 1.6 ## metres from where it is wanted
const REACH := 2.4 ## from how far one picks it up
const STANDS := 60 * 60 ## ticks that it stays where it was delivered
const STAYS: Array[int] = [10 * 60 * 60, 15 * 60 * 60] ## ticks, from and to
const NEXT: Array[int] = [60 * 60, 150 * 60] ## until another one turns up where there is room for it
const TIDE_EVERY := 15 * 60 * 60
const TIDE_STAYS := 12 * 60 * 60
const DROPPED_STAYS := 5 * 60 * 60

var game: GameServer
var crates: Array[Crate] = []
var brought: Array[Crate] = [] ## what stands where it was wanted, for a while
var next_tide := 90 * 60
var _next := 0
var _first := AT_FIRST
var _rng := RandomNumberGenerator.new()


func _init(p_game: GameServer) -> void:
	game = p_game
	_rng.randomize()


func step() -> void: # twice a second
	var changed := _look_after()
	for k in range(crates.size() - 1, -1, -1):
		if crates[k].until > 0 and game.tick > crates[k].until:
			game.remove(crates[k])
			crates.remove_at(k)
			changed = true
	var about := count(false) + game.fares.many()
	if about >= MOST - 1:
		_next = game.tick + _rng.randi_range(NEXT[0], NEXT[1])
	while about < MOST - 1 and (_first > 0 or game.tick >= _next):
		var at := _somewhere()
		if not at.is_finite():
			break
		var person := game.fares.many() < Fares.MOST and (_first == 2 or _first == 0 and _rng.randf() < PEOPLE)
		if not person or not game.fares.turns_up(at):
			_leave(at, false)
		about += 1
		_first = maxi(_first - 1, 0)
		_next = game.tick + _rng.randi_range(NEXT[0], NEXT[1])
		changed = true
	if game.tick > next_tide and count(true) == 0:
		next_tide = game.tick + TIDE_EVERY
		var c := _leave(game.plan.quay_spots[_rng.randi() % game.plan.quay_spots.size()], true)
		var where := game.plan.place_name(c.pos.x, c.pos.z)
		game.note_all(Protocol.NOTE_GOOD, "The tide went out and left something on the shore%s: %s. It will be there for %d minutes." % [" at " + where if where != "" else "", Money.text(c.pay), TIDE_STAYS / 3600])
		changed = true
	if changed:
		game.send_drops()
	for p: ServerPlayer in game.players.values():
		if p.cargo != null and game.tick > p.cargo_until and p.body.st.alive:
			p.cargo = null
			game.hauls.end(p.haul, "Too late. Nobody is waiting for it any more.")
	game.hauls.step()


## What is in a trunk goes where the car goes, and ends with it. True if everybody has to hear
## of it.
func _look_after() -> bool:
	var changed := false
	for k in range(brought.size() - 1, -1, -1):
		if game.tick > brought[k].until:
			game.remove(brought[k])
			brought.remove_at(k)
	for c: Crate in crates.duplicate():
		if c.car == null:
			continue
		var h := game.hauls.whose(c)
		if c.car.st.dead:
			crates.erase(c)
			game.hauls.end(h, "The cargo burned with the %s." % CarDB.NAMES[c.car.st.model])
			changed = true
			continue
		if c.car.gone: # somebody has cleared it away
			_stand(c, c.pos, c.yaw)
			game.hauls.tell_of(h)
			changed = true
			continue
		c.pos = c.car.pos
		c.yaw = c.car.yaw
		var by: Person = c.car.riders[0]
		if by != c.by or c.pos.distance_to(c.told) > (4.0 if by == null else 40.0):
			c.by = by
			c.told = c.pos
			game.hauls.tell_of(h)
			changed = true
	return changed


## Twenty times a second, for where it is wanted is only a few steps across: whoever walks in there
## with it.
func watch() -> void:
	for p: ServerPlayer in game.players.values():
		game._tell_case(p)
		if p.cargo == null or not p.body.st.alive or p.body.car != null or game.tick > p.cargo_until:
			continue
		var off := p.body.st.pos - p.cargo.goal
		if Vector2(off.x, off.z).length() < DOOR and absf(off.y) < 2.5:
			_delivers(p)


## How much there is of one sort, lying about, with the police, or on its way.
func count(tide: bool) -> int:
	var n := 0
	for c in crates:
		n += int(c.tide == tide)
	for p: ServerPlayer in game.players.values():
		n += int(p.cargo != null and p.cargo.tide == tide)
	return n


## Nobody is on the island any more. Whoever comes next finds it as it was at first.
func clear() -> void:
	crates.clear()
	brought.clear()
	game.fares.clear()
	game.hauls.clear()
	_first = AT_FIRST


## Where the next one turns up: near whoever has the fewest of them around.
func _somewhere() -> Vector3:
	var whom: ServerPlayer = null
	var least := 1e9
	for p: ServerPlayer in game.players.values():
		var n := _rng.randf() * 0.5 # any of them, if they are equal
		for at in _places():
			n += float(at.distance_squared_to(p.body.pos) < NEAR * NEAR)
		if n < least:
			least = n
			whom = p
	if whom == null:
		return Vector3.INF
	for reach: float in [NEAR, NEAR * 2.0, 1e5]: # out at sea there is nothing near
		var places: Array[Vector3] = []
		for at in game.plan.spots:
			var off := at.distance_squared_to(whom.body.pos)
			if off > 120.0 * 120.0 and off < reach * reach and _is_free(at):
				places.append(at)
		if not places.is_empty():
			return places[_rng.randi() % places.size()]
	return Vector3.INF


func _is_free(at: Vector3) -> bool:
	for other in _places():
		if other.distance_to(at) < 90.0:
			return false
	return true


## Where something lies or somebody waits already.
func _places() -> PackedVector3Array:
	var out := PackedVector3Array()
	for c in crates:
		out.append(c.pos)
	for f in game.fares.waiting():
		out.append(f.place())
	return out


func _leave(at: Vector3, tide: bool) -> Crate:
	var c := Crate.new()
	c.tide = tide
	c.pos = at
	c.until = game.tick + (TIDE_STAYS if tide else _rng.randi_range(STAYS[0], STAYS[1]))
	for tries in 60: # somewhere worth driving to, but not on the other side of the island
		c.goal = game.plan.spots[_rng.randi() % game.plan.spots.size()]
		var off := c.goal.distance_to(at)
		if off > (1500.0 if tide else 600.0) and off < (6000.0 if tide else 2600.0):
			break
	# By the rules of the road. Somebody in a hurry takes half of that, so this leaves
	# time for a wrong turn, and not for much more.
	var seconds := game.graph.time_between(at, c.goal)
	c.time = clampf(seconds * 0.72 + 55.0, 80.0, 620.0)
	c.pay = roundi((60.0 + minf(seconds, 700.0) * 2.4) * (4.0 if tide else 1.0) / 5.0) * 5
	crates.append(c)
	game.add(c)
	return c


func _delivers(p: ServerPlayer) -> void:
	var left := float(p.cargo_until - game.tick) / NetConfig.TICK_RATE
	var extra := roundi(p.cargo.pay * clampf(left / p.cargo.time, 0.0, 0.4) / 5.0) * 5
	var c := p.cargo
	p.cargo = null
	var stays := c.again()
	stays.pos = beside(p)
	stays.yaw = p.body.st.yaw
	stays.until = game.tick + STANDS
	brought.append(stays)
	game.add(stays)
	game.hauls.arrives(p, c.goal, c.pay, extra, "Delivered")


## The key was pressed: take what stands here or is in the trunk here, put what one has in there,
## or put it down.
func take(p: ServerPlayer) -> void:
	if p.body.st.busy > 0.0 or p.body.car != null:
		return
	var car := trunk_at(p)
	if p.cargo != null:
		if car != null:
			p.body.st.busy = TAKES
			game.tell_trunk(car, p, p.cargo.looks(), true)
			stow(p, car)
		else:
			drop(p)
		return
	var h := game.hauls.of(p)
	var c := _to_take(p, car)
	if c == null:
		return
	if h != null and h.crate != c:
		game.note(p, Protocol.NOTE_BAD, "You are at another delivery. You can give that up on the Jobs page.")
		return
	if c.yard >= 0:
		game.custody.steals(p, c.yard)
		c.yard = -1
	if c.car != null:
		p.body.st.busy = TAKES
		game.tell_trunk(c.car, p, c.looks(), false)
	hand(p, c)


const TAKES := 0.9 ## seconds to open a trunk, and put it in or take it out

## What is in that trunk, or else the nearest that stands about: their own first.
func _to_take(p: ServerPlayer, car: Car) -> Crate:
	var best: Crate = null
	var least := REACH
	for c in crates:
		if c.car != null:
			if c.car == car and (best == null or best.car == null or p.haul != null and p.haul.crate == c):
				best = c
				least = -1.0
		elif c.pos.distance_to(p.body.pos) < least:
			least = c.pos.distance_to(p.body.pos)
			best = c
	return best


## The car whose trunk they stand at, or null.
func trunk_at(p: ServerPlayer) -> Car:
	var best: Car = null
	var least := INF
	for car in game.loose:
		if car.gone or car.mode != Car.LOOSE or car.locked or not CarMotor.at_trunk(car.st, p.body.st.pos):
			continue
		var off := CarMotor.trunk(car.st).distance_squared_to(p.body.st.pos)
		if off < least:
			least = off
			best = car
	return best


## Whether there is a case in that trunk.
func holds(car: Car) -> bool:
	return crates.any(func(c: Crate) -> bool: return c.car == car)


## Into the trunk, by whoever stands there or gets in. The clock goes on.
func stow(p: ServerPlayer, car: Car) -> void:
	var c := p.cargo.again()
	p.cargo = null
	c.car = car
	c.by = car.riders[0]
	c.pos = car.pos
	c.told = car.pos
	car.touched = true
	car.left_at = game.tick
	crates.append(c)
	game.hauls.stowed(p, c, p.cargo_until)
	game.send_drops()


## What somebody who is arrested has in the car they came in.
func from_trunk(p: ServerPlayer) -> Crate:
	var h := p.haul
	if h == null or h.by != null or h.crate == null or h.crate.car == null or h.crate.car != p.body.car and (h.crate.car != p.drove or h.crate.car.pos.distance_to(p.body.pos) > 80.0):
		return null
	crates.erase(h.crate)
	h.crate.car = null
	return h.crate


## Now they have it, and the clock runs from the beginning. Unless somebody they work with has
## only put it down.
func hand(p: ServerPlayer, c: Crate) -> void:
	crates.erase(c)
	if c.car == null:
		game.remove(c)
	c.car = null
	c.lost_by = null
	p.cargo = c
	p.cargo_until = game.tick + int(c.time) * NetConfig.TICK_RATE
	var h := game.hauls.whose(c)
	if h != null and p.haul == null and game.hauls.crew_of(h, p):
		game.hauls.join(p, h)
	if h != null and p.haul == h:
		p.cargo_until = h.due
		game.hauls.say(h, Protocol.NOTE_PLAIN, "%s has the cargo." % p.name, p)
	else:
		game.hauls.end(h, "%s has taken your cargo." % p.name)
		game.note(p, Protocol.NOTE_GOOD, "%s if it gets there in time. Everybody can see that you have it." % Money.text(c.pay))
	game.hauls.begin(p)
	game.send_drops()


func drop(p: ServerPlayer) -> void:
	if p.cargo == null:
		return
	var c := p.cargo.again()
	c.until = maxi(c.until, game.tick + DROPPED_STAYS)
	p.cargo = null
	crates.append(c)
	_stand(c, beside(p), p.body.st.yaw)
	game.hauls.dropped(p, c, p.cargo_until)
	game.send_drops()


## There it is for everybody to see.
func _stand(c: Crate, at: Vector3, yaw: float) -> void:
	c.car = null
	c.by = null
	c.pos = at
	c.yaw = yaw
	var ground := game.plan.ground(at.x, at.z, at.y + 0.5)
	c.pos.y = ground.x if ground.y != Island.WATER else Island.WATER_Y
	c.gone = false
	game.add(c)


## Where somebody puts down what they have in their left hand.
func beside(p: ServerPlayer) -> Vector3:
	var st := p.body.st
	var at := st.pos + Basis(Vector3.UP, st.yaw) * Vector3(-0.42, 0.0, -0.08)
	var free := game.plan.push_out(at.x, at.z, 0.2, st.pos.y + 0.1, st.pos.y + 1.0)
	at.x = free.x
	at.z = free.y
	var ground := game.plan.ground(at.x, at.z, st.pos.y + 0.5).x
	if st.grounded and absf(ground - st.pos.y) < 0.6:
		at.y = ground
	elif st.grounded: # at an edge
		at = st.pos
	return at
