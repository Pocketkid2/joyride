class_name Runs
extends RefCounted
## Cargo runs, which is what one does for a living here.
##
## Crates turn up now and then, not far from somebody, and everybody sees them and how long
## they will be there. Whoever takes one is told where it is wanted and has so long to get it
## there. Meanwhile everybody sees who has it: they can help, or take it. From time to time
## the tide washes something far more valuable up on the coast.

const MOST := 5 ## on the whole island at once, with what somebody has in their hands. One of them is the tide's.
const AT_FIRST := 3 ## when somebody comes to an empty island, and one of them is a person: see Fares
const PEOPLE := 0.4 ## the share of people who want to be taken somewhere among what turns up
const NEAR := 1500.0
const DOOR := 7.0 ## metres from where it is wanted
const STAYS: Array[int] = [10 * 60 * 60, 15 * 60 * 60] ## ticks, from and to
const NEXT: Array[int] = [60 * 60, 150 * 60] ## until another one turns up where there is room for it
const TIDE_EVERY := 15 * 60 * 60
const TIDE_STAYS := 12 * 60 * 60
const DROPPED_STAYS := 5 * 60 * 60

var game: GameServer
var crates: Array[Crate] = []
var next_tide := 90 * 60
var _next := 0
var _first := AT_FIRST
var _rng := RandomNumberGenerator.new()


func _init(p_game: GameServer) -> void:
	game = p_game
	_rng.randomize()


func step() -> void: # twice a second
	var changed := false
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
		if p.cargo != null:
			_carry(p)
	game.hauls.step()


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
	c.time = clampf(seconds * 0.72 + 35.0, 60.0, 600.0)
	c.pay = roundi((60.0 + minf(seconds, 700.0) * 2.4) * (4.0 if tide else 1.0) / 5.0) * 5
	crates.append(c)
	game.add(c)
	return c


func _carry(p: ServerPlayer) -> void:
	if not p.body.st.alive:
		return
	if game.tick > p.cargo_until:
		p.cargo = null
		game.hauls.end(p.haul, "Too late. Nobody is waiting for it any more.")
		return
	if p.body.pos.distance_to(p.cargo.goal) < DOOR:
		var left := float(p.cargo_until - game.tick) / NetConfig.TICK_RATE
		var extra := roundi(p.cargo.pay * clampf(left / p.cargo.time, 0.0, 0.4) / 5.0) * 5
		var c := p.cargo
		p.cargo = null
		game.hauls.arrives(p, c.goal, c.pay, extra, "Delivered")


## The key was pressed: take what lies here, or put down what one has.
func take(p: ServerPlayer) -> void:
	if p.cargo != null:
		drop(p)
		return
	var h := game.hauls.of(p)
	for c in crates:
		if c.pos.distance_to(p.body.pos) < 4.5:
			if h != null and h.crate != c:
				game.note(p, Protocol.NOTE_BAD, "You are at another delivery. You can give that up on the Jobs page.")
				return
			if c.yard >= 0:
				game.custody.steals(p, c.yard)
				c.yard = -1
			hand(p, c)
			return


## Now they have it, and the clock runs from the beginning. Unless somebody they work with has
## only put it down.
func hand(p: ServerPlayer, c: Crate) -> void:
	crates.erase(c)
	game.remove(c)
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
	c.pos = p.body.pos
	if game.plan.ground(c.pos.x, c.pos.z, c.pos.y + 0.5).y == Island.WATER:
		c.pos.y = Island.WATER_Y
	c.until = maxi(c.until, game.tick + DROPPED_STAYS)
	p.cargo = null
	crates.append(c)
	game.add(c)
	game.hauls.dropped(p, c, p.cargo_until)
	game.send_drops()
