class_name Holdups
extends RefCounted
## Robbing a store, the smallest heist there is. One aims a gun at whoever stands behind the
## counter until they have filled the bag. With nobody there one helps oneself.

const TAKES := 8.0 ## seconds
const ALARM := 4.0 ## and after so many they have called the police
const HELPS := 5.0
const AGAIN := 10 * 60 * 60 ## ticks until there is something in the register again
const LETS := 1.2 ## seconds one may look elsewhere
const REACH := 8.0
const PAYS := {Rooms.GUNS: Vector2i(400, 600), Rooms.CLOTHES: Vector2i(300, 500), Rooms.PETROL: Vector2i(250, 400),
		Rooms.DINER: Vector2i(150, 300), Rooms.BURGERS: Vector2i(150, 300), Rooms.HAIR: Vector2i(150, 250), Rooms.GARAGE: Vector2i(250, 450),
		Rooms.MODS: Vector2i(300, 500)}


class Hold:
	var room := 0
	var t := 0.0
	var lost := 0.0
	var called := false


var game: GameServer
var offer: Offer
var empty := {} ## room -> tick from which on there is money again
var under := {} ## player -> Hold


func _init(p_game: GameServer) -> void:
	game = p_game


func fill(office: Jobs) -> void:
	offer = Offer.new("holdup", JobOffer.HEIST, "Store Robbery", "Any store will do. Aim a gun at whoever is behind the counter until the bag is full. They call the police while they fill it, so have a car outside. After that the register is empty for ten minutes.")
	offer.always = true
	offer.pays = "%s to %s, to each of your crew who is there" % [Money.text(150), Money.text(600)]
	office.offer(offer)


func clear() -> void:
	empty.clear()
	under.clear()


## Twenty times a second.
func step(dt: float) -> void:
	for p: ServerPlayer in under.keys():
		if not game.players.has(p.peer):
			under.erase(p)
	for p: ServerPlayer in game.players.values():
		var c := _at_gunpoint(p)
		var h: Hold = under.get(p)
		if c != null:
			c.scared = maxf(c.scared, 2.5)
			if h == null:
				_begins(p, c)
			elif h.room == c.room:
				h.lost = 0.0
				_goes_on(p, h, c, dt)
				continue
		if h != null:
			h.lost += dt
			if h.lost > LETS or not p.body.st.alive:
				_ends(p)


## The clerk somebody has their gun on.
func _at_gunpoint(p: ServerPlayer) -> Person:
	var st := p.body.st
	if not st.alive or p.job is Duty or p.body.car != null or st.down > 0.0 or st.held & InputCmd.AIM == 0 or WeaponDB.HOW[st.slot] not in [WeaponDB.BULLET, WeaponDB.LAUNCHED]:
		return null
	var from := st.pos + Vector3(0, FootMotor.EYE, 0)
	var ahead := Vector3.FORWARD.rotated(Vector3.RIGHT, st.pitch).rotated(Vector3.UP, st.yaw)
	for r: int in game.crowd.clerks:
		var c: Person = game.crowd.clerks[r]
		if not c.st.alive or c.st.down > 0.0 or c.guards() or c.pos.distance_squared_to(st.pos) > REACH * REACH:
			continue
		var to := c.pos + Vector3(0, 1.2, 0) - from
		if to.normalized().dot(ahead) > 0.955 and game.plan.clear(from, c.pos + Vector3(0, 1.45, 0)):
			return c
	return null


func _begins(p: ServerPlayer, c: Person) -> void:
	if game.works.busy(p):
		return
	if is_empty(c.room):
		if game.tick - p.told_empty > 10 * GameServer.RATE:
			p.told_empty = game.tick
			game.note(p, Protocol.NOTE_PLAIN, "There is nothing left in the register.")
		return
	for h: Hold in under.values():
		if h.room == c.room:
			return # somebody else is at that
	var h := Hold.new()
	h.room = c.room
	under[p] = h
	game.works.tell(p, TAKES, "Filling the bag")


func _goes_on(p: ServerPlayer, h: Hold, c: Person, dt: float) -> void:
	h.t += dt
	if h.t > ALARM and not h.called:
		h.called = true
		game.police.report(p, 14.0, c.pos, 30.0, 2)
	if h.t >= TAKES:
		_ends(p)
		_pay(p, h.room)


func _ends(p: ServerPlayer) -> void:
	under.erase(p)
	game.works.tell(p, 0.0, "")


func is_empty(room: int) -> bool:
	return empty.get(room, 0) > game.tick


## With nobody behind the counter. True if the key was meant for that.
func press(p: ServerPlayer) -> bool:
	var r := at_register(p)
	if r < 0:
		return false
	if is_empty(r):
		game.note(p, Protocol.NOTE_PLAIN, "There is nothing left in the register.")
		return true
	game.works.begin(p, "Emptying the register", HELPS, p.body.pos, 1.6, func(who: ServerPlayer) -> void:
		if not is_empty(r):
			_pay(who, r))
	return true


## The room whose register is within reach, with nobody alive behind the counter, or -1.
func at_register(p: ServerPlayer) -> int:
	if p.body.car != null or not p.body.st.alive:
		return -1
	var plan := game.plan
	var r := plan.room_at(p.body.pos)
	if r < 0 or not PAYS.has(plan.ob_look[plan.room_ob[r]] & 15):
		return -1
	var c: Person = game.crowd.clerks.get(r)
	if c != null and c.st.alive:
		return -1
	return r if Stores.by_counter(plan, r, p.body.pos) else -1


func _pay(p: ServerPlayer, r: int) -> void:
	var kind := game.plan.ob_look[game.plan.room_ob[r]] & 15
	var from: Vector2i = PAYS[kind]
	var sum := game.jobs.rng.randi_range(from.x / 10, from.y / 10) * 10
	empty[r] = game.tick + AGAIN
	for q in p.crew:
		if q == p or q.body.st.alive and Job.at(q).distance_to(p.body.pos) < Jobs.CLOSE:
			game.jobs.pay(q, sum)
			game.note(q, Protocol.NOTE_GOOD, "%s: %s." % [Stores.NAMES[kind], Money.text(sum)])
	game.police.report(p, 27.0, p.body.pos, 45.0, 2)
