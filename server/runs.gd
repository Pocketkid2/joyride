class_name Runs
extends RefCounted
## Cargo runs, which is what one does for a living here.
##
## Crates lie about the city, and everybody sees them. Whoever takes one is told
## where it is wanted and has so long to get it there. Meanwhile everybody sees who
## has it: they can help, or take it. Every few minutes the tide washes something
## far more valuable up on one of the quays.

const LYING := 7
const TIDE_EVERY := 5 * 60 * 60 ## ticks
const TIDE_STAYS := 4 * 60 * 60
const DROPPED_STAYS := 90 * 60

var game: GameServer
var crates: Array[Crate] = []
var next_tide := 90 * 60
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
	var lying := 0
	for c in crates:
		lying += int(c.until == 0)
	while lying < LYING:
		_leave(game.plan.spots[_free_spot()], false)
		lying += 1
		changed = true
	if game.tick > next_tide:
		next_tide = game.tick + TIDE_EVERY
		var c := _leave(game.plan.quay_spots[_rng.randi() % game.plan.quay_spots.size()], true)
		c.until = game.tick + TIDE_STAYS
		game.note_all(Protocol.NOTE_GOOD, "The tide went out and left something on the south quay: %s." % Money.text(c.pay))
		changed = true
	if changed:
		game.send_drops()
	for p: ServerPlayer in game.players.values():
		if p.cargo != null:
			_carry(p)


func _free_spot() -> int:
	for tries in 40:
		var k := _rng.randi() % game.plan.spots.size()
		var free := true
		for c in crates:
			if c.pos.distance_to(game.plan.spots[k]) < 60.0:
				free = false
		if free:
			return k
	return 0


func _leave(at: Vector3, tide: bool) -> Crate:
	var c := Crate.new()
	c.tide = tide
	c.pos = at
	for tries in 30: # somewhere worth driving to
		c.goal = game.plan.spots[_rng.randi() % game.plan.spots.size()]
		if c.goal.distance_to(at) > (750.0 if tide else 350.0):
			break
	c.pay = roundi((60.0 + c.goal.distance_to(at) * 0.32) * (4.0 if tide else 1.0) / 5.0) * 5
	crates.append(c)
	game.add(c)
	return c


func _carry(p: ServerPlayer) -> void:
	if not p.body.st.alive:
		return
	if game.tick > p.cargo_until:
		p.cargo = null
		game.note(p, Protocol.NOTE_BAD, "Too late. Nobody is waiting for it any more.")
		game.send_job(p)
		return
	if p.body.pos.distance_to(p.cargo.goal) < 7.0:
		var left := float(p.cargo_until - game.tick) / NetConfig.TICK_RATE
		var extra := roundi(p.cargo.pay * clampf(left / 200.0, 0.0, 0.4) / 5.0) * 5
		var pay := p.cargo.pay
		p.cash += pay + extra
		p.cargo = null
		game.runs_done += 1
		game.note(p, Protocol.NOTE_GOOD, "Delivered: %s%s." % [Money.text(pay), ", and %s for being quick" % Money.text(extra) if extra > 0 else ""])
		game.send_job(p)


## The key was pressed: take what lies here, or put down what one has.
func take(p: ServerPlayer) -> void:
	if p.cargo != null:
		drop(p)
		return
	for c in crates:
		if c.pos.distance_to(p.body.pos) < 4.5:
			crates.erase(c)
			game.remove(c)
			p.cargo = c
			p.cargo_until = game.tick + int(45.0 + c.goal.distance_to(p.body.pos) / 7.0) * NetConfig.TICK_RATE
			game.note(p, Protocol.NOTE_GOOD, "%s if it gets there in time. Everybody can see that you have it." % Money.text(c.pay))
			game.send_job(p)
			game.send_drops()
			return


func drop(p: ServerPlayer) -> void:
	if p.cargo == null:
		return
	var c := Crate.new()
	c.tide = p.cargo.tide
	c.goal = p.cargo.goal
	c.pay = p.cargo.pay
	c.pos = p.body.pos
	if game.plan.ground(c.pos.x, c.pos.z).y == CityPlan.WATER:
		c.pos.y = CityPlan.WATER_Y
	c.until = game.tick + DROPPED_STAYS
	p.cargo = null
	crates.append(c)
	game.add(c)
	game.send_job(p)
	game.send_drops()
