class_name Secret
extends RefCounted
## The garage on the northeast coast, see Hideout: for whom its door opens, and the Firetail in it.
##
## It is for whoever has a medal in every race and every challenge, has jumped off every ramp
## and flown under every bridge. That stays so when more of them are added one day. As soon as
## one Firetail has been driven away and the door is shut again, there is another one.

const STAYS := 60 ## ticks that the door stays open for
const SEEN := 170.0 ## metres from which on there has to be a car in it
const LATER := 5 ## seconds after the last medal that they hear of it

var game: GameServer
var _open_until := 0
var _tell_at := {} ## player -> tick


func _init(p_game: GameServer) -> void:
	game = p_game
	Hideout.open(game.plan, false)


## How many of the races and challenges somebody has done, and how many there are.
func lamps(p: ServerPlayer) -> Vector2i:
	var n := Vector2i.ZERO
	for o in game.jobs.offers:
		if o.group == JobOffer.RACE or o.group == JobOffer.CHALLENGE:
			n += Vector2i(int(p.medals.get(o.key, 0) > 0 if o.of == 0 else game.jobs.stunts.all_found(p, o)), 1)
	return n


func step() -> void:
	if game.tick % 30 == 0:
		for p: ServerPlayer in game.players.values():
			if not p.secret:
				var n := lamps(p)
				if n.x >= n.y and n.y > 0:
					unlock(p)
			elif _tell_at.has(p) and game.tick >= _tell_at[p] and p.job == null:
				_tell_at.erase(p)
				_announce(p)
	_door()
	if game.tick % GameServer.RATE == 0:
		_car()


func unlock(p: ServerPlayer) -> void:
	p.secret = true
	_tell_at[p] = game.tick + LATER * GameServer.RATE
	tell(p)


func _announce(p: ServerPlayer) -> void:
	game.jobs.result(p, Protocol.NOTE_GOOD, "Every race, every challenge", "On the northeast coast a door opens for you now")
	game.note(p, Protocol.NOTE_GOOD, "There is a gold star on your map.")
	for q: ServerPlayer in game.players.values():
		if q != p:
			game.note(q, Protocol.NOTE_PLAIN, "%s has done every race and every challenge there is." % p.name)


func tell(p: ServerPlayer) -> void:
	game.transport.send(p.peer, PackedByteArray([Protocol.S_SECRET, int(p.secret) | int(Hideout.is_open(game.plan)) << 1]), true)


func left(p: ServerPlayer) -> void:
	_tell_at.erase(p)


## Nobody is here any more.
func clear() -> void:
	_tell_at.clear()
	Hideout.open(game.plan, false)


# ------------------------------------------------------------ the door

func _wants_through(p: ServerPlayer) -> bool:
	var b := p.body
	if not b.st.alive:
		return false
	var inside := Hideout.holds(b.pos)
	if not inside and (not p.secret or p.level() > 0 or p.job is MostWanted):
		return false
	var q := Hideout.to(b.pos)
	if absf(q.y) > 2.5 or absf(q.x) > Hideout.DOOR.x + 1.5:
		return false
	var off := -Hideout.HALF.y - q.z # metres before it
	if b.car == null:
		return absf(off) < 3.2
	return b.st.seat == 0 and off < Hideout.OPENS_TO and b.car.st.vel.length() < 14.0


func _door() -> void:
	for p: ServerPlayer in game.players.values():
		if absf(p.body.pos.x - Hideout.PLACE.x) > 30.0 or absf(p.body.pos.z - Hideout.PLACE.z) > 30.0:
			continue
		if _wants_through(p):
			_open_until = game.tick + STAYS
		elif p.level() > 0 and Hideout.holds(p.body.pos): # the police do come in after somebody
			for o in game.police.officers:
				if o.pos.distance_squared_to(Hideout.doorstep()) < 25.0:
					_open_until = game.tick + STAYS
	var is_open := Hideout.is_open(game.plan)
	if is_open and game.tick > _open_until and not _blocked():
		_swing(false)
	elif not is_open and game.tick <= _open_until:
		_swing(true)


func _swing(wide_open: bool) -> void:
	Hideout.open(game.plan, wide_open)
	for p: ServerPlayer in game.players.values():
		tell(p)


## Whether somebody or something is in the doorway.
func _blocked() -> bool:
	for e: Ent in game.ents.values():
		if absf(e.pos.x - Hideout.PLACE.x) > 20.0 or absf(e.pos.z - Hideout.PLACE.z) > 20.0:
			continue
		var long := 0.5
		if e is Car:
			long = CarDB.HALF_LONG[(e as Car).st.model] + 0.1
		elif not e is Person or (e as Person).car != null:
			continue
		var q := Hideout.to(e.pos)
		if absf(q.x) < Hideout.DOOR.x + 0.5 and absf(q.z + Hideout.HALF.y) < long and absf(q.y) < 2.5:
			return true
	return false


# ------------------------------------------------------------ the car

## There is one in it whenever somebody comes by for whom the door opens. One that is brought back is as
## good as new once the door is shut.
func _car() -> void:
	if Hideout.is_open(game.plan):
		return
	var due := false
	for p: ServerPlayer in game.players.values():
		if Hideout.holds(p.body.pos, 0.3):
			return
		due = due or p.secret and p.body.pos.distance_squared_to(Hideout.PLACE) < SEEN * SEEN
	if not due:
		return
	for car in game.cars_around(Hideout.PLACE):
		if not Hideout.holds(car.pos, 1.0) or car.riders != [null, null, null, null]:
			continue
		if car.st.dead and car.kept == null:
			game.remove(car)
			continue
		car.left_at = game.tick # it is not in anybody's way in there
		if car.st.model == CarDB.FIRETAIL:
			car.health = 100.0
			car.glass = 0
			car.st.fuel = 1.0
		return
	var car := game.put_car(CarDB.FIRETAIL, 0, Hideout.at(Hideout.CAR), Hideout.yaw())
	car.gassed = true
	car.st.fuel = 1.0
	car.touched = true # it belongs to whoever gets in there
	car.left_at = game.tick


## Why somebody cannot keep this one in a garage, or nothing.
static func bars(p: ServerPlayer, model: int) -> String:
	return "its computer does not know you" if model == CarDB.FIRETAIL and not p.secret else ""
