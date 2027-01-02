class_name Duty
extends Mission
## Somebody who works as police: a badge, a uniform and a patrol car. One call after another
## comes in, and players with stars are on the map all the time: whoever arrests one is paid
## by how many. The badge is gone for good behavior that ends, see harms.

const STATION := Vector2(-294, 2541) ## there is a ring before it, but any other will do
const BOUNTY: Array[int] = [0, 150, 400, 900, 2000] ## by the stars of somebody who is arrested
const TICKET := 150
const THIEF := 400
const ROBBER := 300
const SHOT := 100 ## for one who was to be arrested
const CUFFS := 1.4 ## seconds
const REACH := 2.7
const SIGHT := 95.0
const PAUSE := 9.0
const RUNS := 9.0 ## seconds that somebody runs from the police before they give up
const FAR := 750.0 ## metres from which on nobody finds them any more
const ONE_DEATH := 60.0 ## out of 100 that cost the badge

enum { NOTHING, SPEEDER, STOLEN, ROBBERY }

var what := NOTHING ## the call one is at
var part := 0
var about: Car ## the car it is about
var crooks: Array[Actor] = []
var scene := Vector3.ZERO
var says := ""
var worth := 0
var next_call := 0
var harm := {} ## player -> what they have done to people who had done nothing
var _last := NOTHING
var _behind := 0.0
var _held := 0.0
var _runs_until := 0
var _to := Vector3.ZERO
var _taken: Array[Actor] = [] ## who stands there in handcuffs


static func fill(office: Jobs) -> void:
	var o := Offer.new("duty", JobOffer.MISSION, "On Duty", "Work as police, in uniform and with a patrol car. Calls come in, and players with stars are on your map: you are paid for whom you arrest. Harm somebody who has done nothing, and the badge is gone. You can also begin at the counter of any police station.")
	o.at(SpecialOrder.open_ground(office.game.plan, STATION), 2.6)
	o.pays = "%s for a ticket, up to %s for a thief, and up to %s for a player with stars" % [Money.text(TICKET), Money.text(THIEF), Money.text(BOUNTY[4])]
	o.bars = func(p: ServerPlayer) -> String:
		return "There are no police on this server." if not office.game.with_police else "Not while they are looking for you." if p.level() > 0 else ""
	o.make = func(j: Jobs, of: Offer, all: Array[ServerPlayer]) -> Job: return Duty.new(j, of, all)
	office.offer(o)


## Whether a player on duty sees what happens there.
static func watches(on: GameServer, at: Vector3, reach: float) -> bool:
	for p: ServerPlayer in on.players.values():
		if p.job is Duty and p.body.st.alive and Job.at(p).distance_to(at) < reach and on.plan.clear(Job.at(p) + Vector3(0, 1.6, 0), at + Vector3(0, 1.3, 0)):
			return true
	return false


# ------------------------------------------------------------ on duty and off again

func start() -> void:
	for p in who:
		_swear_in(p)
	var spot := curb(Job.at(who[0]), 3.0, 200.0)
	vehicle(CarDB.POLICE, 2, spot[0], spot[1])
	next_call = seconds(PAUSE)
	for q: ServerPlayer in game.players.values():
		if not who.has(q):
			game.note(q, Protocol.NOTE_PLAIN, "%s works as police now." % who[0].name)


func _swear_in(p: ServerPlayer) -> void:
	p.heat = 0.0
	p.own_clothes = p.body.chosen
	_dress(p, Outfit.of(Person.PLAYER, p.body.look, p.body.chosen).pack() | Outfit.BADGE)
	harm[p] = 0.0


func bars(p: ServerPlayer, by: ServerPlayer) -> String:
	return "Not while they are looking for you." if p.level() > 0 else super(p, by)


func joins(p: ServerPlayer, by: ServerPlayer) -> void:
	super(p, by)
	_swear_in(p)


func _dress(p: ServerPlayer, chosen: int) -> void:
	p.body.chosen = chosen
	p.body.describe()
	game._tell_all(game._wears(p), true)


func leave(p: ServerPlayer) -> void:
	if p.own_clothes >= 0:
		_dress(p, p.own_clothes)
		p.own_clothes = -1
	super(p)


## An officer who wakes up in the hospital is still one.
func died(p: ServerPlayer) -> void:
	game.note(p, Protocol.NOTE_PLAIN, "You are still on duty.")


## One of them has hurt somebody.
func harms(by: ServerPlayer, victim: Person, amount: float, dead: bool) -> void:
	if victim.role == Person.CROOK:
		return
	var q := victim.owner
	if q != null and q.job is MostWanted:
		return
	if q != null and q.level() > 0:
		if dead and q.level() >= 3:
			pays(BOUNTY[q.level()] / 2, "%s, dead" % q.name)
		elif dead:
			game.note(by, Protocol.NOTE_BAD, "%s was to be arrested. There is nothing for that." % q.name)
		return
	var had: float = harm.get(by, 0.0)
	harm[by] = had + (ONE_DEATH if dead else amount * 0.4)
	if harm[by] >= 100.0:
		office.result(by, Protocol.NOTE_BAD, "Your badge is gone", "You have harmed people who had done nothing.")
		leave(by)
		game.police.charge(by, 38.0, 2)
	elif dead or had < 25.0 and harm[by] >= 25.0:
		game.note(by, Protocol.NOTE_BAD, "Careful! Harm one more who has done nothing, and your badge is gone.")


# ------------------------------------------------------------ somebody to arrest

## Players with stars, the worst first.
func wanted() -> Array[ServerPlayer]:
	var out: Array[ServerPlayer] = []
	for q: ServerPlayer in game.players.values():
		if q.level() > 0 and q.body.st.alive and not who.has(q) and q.job is not Jail:
			out.append(q)
	out.sort_custom(func(a: ServerPlayer, b: ServerPlayer) -> bool: return a.level() > b.level() if a.level() != b.level() else a.body.eid < b.body.eid)
	return out


## Whom an officer who stands there could arrest right now: a player, or one of the crooks.
func _in_reach(p: ServerPlayer) -> Object:
	if p.body.car != null or not p.body.st.alive or p.body.st.down > 0.0:
		return null
	for q in wanted():
		if _can_arrest(p, q):
			return q
	for a in crooks:
		if _can_cuff(p, a):
			return a
	return null


func _can_arrest(p: ServerPlayer, q: ServerPlayer, reach := REACH) -> bool:
	return game.players.has(q.peer) and q.level() > 0 and q.body.st.alive and q.job is not Jail and Job.at(q).distance_to(p.body.pos) < reach + (0.6 if q.body.car != null else 0.0) and q.body.st.vel.length() < 5.5


func _can_cuff(p: ServerPlayer, a: Actor, reach := REACH) -> bool:
	return a.alive() and (a.yields or a.p.st.down > 0.0) and a.p.pos.distance_to(p.body.pos) < reach


func press(p: ServerPlayer) -> bool:
	if _can_ticket(p):
		game.works.begin(p, "Writing the ticket", 3.0, p.body.pos, 1.6, _ticket, _can_ticket)
		return true
	var one := _in_reach(p)
	if one is ServerPlayer:
		var q: ServerPlayer = one
		game.works.begin(p, "Arresting %s" % q.name, CUFFS, p.body.pos, INF, func(by: ServerPlayer) -> void:
			if _can_arrest(by, q, REACH + 0.8):
				_arrest(by, q), func(by: ServerPlayer) -> bool: return _can_arrest(by, q, REACH + 0.8))
		return true
	if one is Actor:
		var a: Actor = one
		game.works.begin(p, "Handcuffs", CUFFS, p.body.pos, INF, func(by: ServerPlayer) -> void: _cuff(by, a), func(by: ServerPlayer) -> bool: return _can_cuff(by, a, REACH + 0.6))
		return true
	return false


func _arrest(by: ServerPlayer, q: ServerPlayer) -> void:
	pays(BOUNTY[q.level()], "%s, %d star%s" % [q.name, q.level(), "" if q.level() == 1 else "s"])
	game.note(q, Protocol.NOTE_BAD, "%s has arrested you." % by.name)
	game.arrest(q, by)


func _cuff(_by: ServerPlayer, a: Actor) -> void:
	if not crooks.has(a):
		return
	crooks.erase(a)
	a.yields = true
	a.foes = []
	_taken.append(a)
	pays(worth, "Arrested")
	if crooks.is_empty():
		_done()


# ------------------------------------------------------------ calls

func goes_on(dt: float) -> void:
	for q in wanted(): # they do not get out of sight as long as somebody looks at them
		for p in who:
			if p.body.st.alive and Job.at(p).distance_to(Job.at(q)) < SIGHT * q.body.stands_out() and game.plan.clear(Job.at(p) + Vector3(0, 1.7, 0), q.body.brow() if q.body.car == null else Job.at(q) + Vector3(0, 1.2, 0)):
				q.seen_tick = game.tick
	for a in _taken.duplicate(): # somebody comes for them, once nobody looks
		if a.p.gone or not a.alive() or not game.in_view(a.p.pos):
			_taken.erase(a)
			cast.erase(a)
			if a.alive():
				game.remove(a.p)
	match what:
		NOTHING:
			if game.tick >= next_call:
				_call()
		SPEEDER:
			_speeder(dt)
		STOLEN:
			_stolen(dt)
		ROBBERY:
			_robbery()


## Another one comes in, and never the same twice in a row.
func _call() -> void:
	next_call = seconds(4.0)
	var p := _somebody_up()
	if p == null:
		return
	var some: Array[int] = [SPEEDER, STOLEN, ROBBERY]
	some.erase(_last)
	var kind := some[office.rng.randi() % some.size()]
	if begin_call(kind, p):
		_last = kind
		tell(Protocol.NOTE_GOOD, says.get_slice(". ", 0) + ".")


func _somebody_up() -> ServerPlayer:
	for p in who:
		if p.body.st.alive:
			return p
	return null


func begin_call(kind: int, p: ServerPlayer) -> bool:
	part = 0
	_behind = 0.0
	_held = 0.0
	match kind:
		SPEEDER:
			if not _begin_speeder(p):
				return false
		STOLEN:
			if not _begin_stolen(p):
				return false
		ROBBERY:
			if not _begin_robbery(p):
				return false
	what = kind
	return true


func _done() -> void:
	what = NOTHING
	about = null
	next_call = seconds(PAUSE)


## They are gone, and the next call comes.
func _lost(why: String) -> void:
	tell(Protocol.NOTE_BAD, why)
	for a in crooks:
		dismiss(a)
	crooks.clear()
	if about != null and not about.gone and rides.has(about):
		give_up(about)
	_done()


static func looks(car: Car) -> String:
	return "%s %s" % [SpecialOrder.color_of(car), CarDB.NAMES[car.st.model]]


static func _a(thing: String) -> String:
	return ("an " if thing[0] in "aeiou" else "a ") + thing


func _near(at: Vector3) -> String:
	var name := game.plan.place_name(at.x, at.z)
	return " in " + name if name != "" else ""


# --- somebody who drives too fast

func _begin_speeder(p: ServerPlayer) -> bool:
	var place := game.police.from_afar(Job.at(p))
	if place.is_empty():
		return false
	var l := game.graph.closest_lane(place[0], place[1])
	if l == null or l.turn >= 0 or game.graph.next_of(l).is_empty():
		return false
	about = Car.new()
	about.st.model = [CarDB.HERON, CarDB.SKIFF, CarDB.MORAINE, CarDB.CURLEW, CarDB.PLOVER][office.rng.randi() % 5]
	about.paint = office.rng.randi() % CarDB.PAINTS.size()
	about.driver_look = office.rng.randi() & 0xFFFF
	about.temper = 1.6
	bring(about)
	game.traffic.join(about, l, game.graph.lane_s(l, game.graph.road_near(place[0])[1]))
	about.folk = 1
	worth = TICKET
	says = "Somebody drives much too fast%s: %s. Get close behind them with your siren on" % [_near(about.pos), _a(looks(about))]
	return true


func _speeder(dt: float) -> void:
	if about.gone or about.st.dead or about.folk & 1 == 0:
		_lost("There is nobody left to write a ticket for.")
		return
	if off(about.pos) > FAR:
		_lost("They are gone.")
		return
	if part == 0:
		if about.mode != Car.LANE: # they were hit, and that is no reason to stop
			_bolts()
			return
		var after := who.any(func(p: ServerPlayer) -> bool: return p.body.car != null and p.body.car.siren and p.body.car.pos.distance_to(about.pos) < 26.0)
		_behind = _behind + dt if after else maxf(_behind - dt, 0.0)
		if _behind > 1.6:
			if office.rng.randf() < 0.3:
				_bolts()
				return
			part = 1
			about.halts = func(_c: Car) -> float: return 0.0
			says = "They pull over. Get out, go to their window and write them a ticket"


func _can_ticket(p: ServerPlayer) -> bool:
	return what == SPEEDER and part == 1 and about != null and not about.gone and about.speed < 0.3 and p.body.car == null and p.body.st.alive and CarMotor.off_from(about.st, p.body.pos) < 2.2


func _ticket(p: ServerPlayer) -> void:
	if not _can_ticket(p):
		return
	pays(TICKET, "A ticket")
	about.temper = 0.95
	give_up(about)
	_done()


## They would rather not talk to anybody: from now on it is a chase.
func _bolts() -> void:
	var car := about
	game.crash.knock_loose(car)
	game.crash.shaken.erase(car)
	car.folk = 0
	_behind_wheel(car, car.driver_look)
	what = STOLEN
	says = "They do not stop! The car is stolen. Stop them: get in their way, or push them off the road"
	tell(Protocol.NOTE_BAD, "They do not stop!")


# --- a stolen car

func _begin_stolen(p: ServerPlayer) -> bool:
	var place := game.police.from_afar(Job.at(p))
	if place.is_empty():
		return false
	var model: int = [CarDB.SKIFF, CarDB.HERON, CarDB.MORAINE, CarDB.KESTREL, CarDB.FELL][office.rng.randi() % 5]
	about = vehicle(model, office.rng.randi() % CarDB.PAINTS.size(), place[0], place[1])
	about.st.vel = about.st.forward() * minf(place[2], 16.0)
	_behind_wheel(about, -1)
	says = "Stolen car%s: %s. Stop it: get in its way, or push it off the road. Then arrest whoever gets out" % [_near(about.pos), _a(looks(about))]
	return true


func _behind_wheel(car: Car, look: int) -> void:
	var a := somebody(Person.CROOK, car.pos, car.yaw, look)
	a.drives = true
	a.sit(car, 0)
	crooks = [a]
	worth = THIEF
	part = 0
	_to = somewhere(car.pos, 1500.0, 3000.0, car.st.forward())


func _stolen(dt: float) -> void:
	if not _still_there():
		return
	var a := crooks[0]
	if off(a.p.pos) > FAR:
		_lost("They got away.")
		return
	if a.p.car == null:
		_on_the_run(a)
		return
	var car := about
	if Job.flat(car.pos, _to) < 60.0:
		_to = somewhere(car.pos, 1500.0, 3000.0, car.st.forward())
	_held = _held + dt if car.st.vel.length() < 1.6 else 0.0
	if _held > 2.6 or car.health < 45.0 or car.st.dead or car.st.tipped():
		car.cmd = InputCmd.new()
		if car.st.vel.length() < 2.0 or car.st.dead: # any faster, and it runs them over
			a.gets_out()
			_runs_until = seconds(RUNS)
			says = "They are on foot. Run after them"
		else:
			car.cmd.move_y = -110
		return
	steer(car, _to, 0.8 if off(car.pos) > 90.0 else 1.0, dt)


## Away from whoever is nearest, until they are out of breath or look into a gun.
func _on_the_run(a: Actor) -> void:
	if a.yields:
		return
	var by := closest(a.p.pos)
	if by != null:
		var away := (a.p.pos - by.body.pos).slide(Vector3.UP).normalized()
		a.goal = a.p.pos + away * 30.0
	if game.tick > _runs_until or a.p.st.health < 45 or a.p.st.down > 0.0 or who.any(func(p: ServerPlayer) -> bool: return _has_them(p, a)):
		_yields(a)


## Whether that officer has a gun on them, and not from afar.
func _has_them(p: ServerPlayer, a: Actor) -> bool:
	var st := p.body.st
	if not st.alive or p.body.car != null or st.held & InputCmd.AIM == 0 or st.slot == WeaponDB.FISTS or st.pos.distance_to(a.p.pos) > 18.0:
		return false
	var to := (a.p.pos - st.pos).normalized()
	return to.dot(Vector3(-sin(st.yaw), 0, -cos(st.yaw))) > 0.94


func _yields(a: Actor) -> void:
	if a.yields:
		return
	a.yields = true
	a.foes = []
	a.goal = Vector3.INF
	says = "They give up. Arrest them"


## Whoever has died is not to be arrested any more. False if that was the last one.
func _still_there() -> bool:
	for a in crooks.duplicate():
		if not a.alive():
			crooks.erase(a)
			pays(SHOT, "Shot, and not arrested")
	if crooks.is_empty():
		_done()
		return false
	return true


# --- a robbery

func _begin_robbery(p: ServerPlayer) -> bool:
	var plan := game.plan
	var some: Array[int] = []
	for kind: int in Holdups.PAYS:
		for r in plan.rooms_of(kind):
			var d := Job.flat(plan.room_door(r)[0], Job.at(p))
			if d > 170.0 and d < 1500.0 and not game.in_view(plan.room_door(r)[0]):
				some.append(r)
	if some.is_empty():
		return false
	var r := some[office.rng.randi() % some.size()]
	var kind := plan.ob_look[plan.room_ob[r]] & 15
	scene = plan.room_door(r)[0]
	crooks = []
	for k in 2:
		var a := somebody(Person.CROOK, scene + Vector3(k * 1.6 - 0.8, 0.1, 0).rotated(Vector3.UP, plan.room_yaw(r)), plan.room_yaw(r) + PI)
		a.p.st.health = 80
		a.goal = a.p.pos
		a.foes = who
		crooks.append(a)
	worth = ROBBER
	says = "Armed robbery%s: %s. There are two of them, and they shoot. Whoever is hit hard enough gives up" % [_near(scene), Stores.NAMES[kind]]
	return true


func _robbery() -> void:
	if not _still_there():
		return
	for a in crooks:
		if a.p.st.health < 45:
			_yields(a)
	if crooks.all(func(a: Actor) -> bool: return a.yields):
		says = "They give up. Arrest them"
	if off(scene) > 2200.0:
		_lost("They got away.")


# ------------------------------------------------------------ what there is to say

func task(p: ServerPlayer) -> JobTask:
	var t := JobTask.new()
	t.offer = offer.id
	t.title = offer.title
	var one := _in_reach(p)
	var those := wanted()
	var lines := PackedStringArray()
	if not those.is_empty():
		var q := those[0]
		lines.append("%s has %d star%s. Get close to them and arrest them." % [q.name, q.level(), "" if q.level() == 1 else "s"])
		t.pay = BOUNTY[q.level()]
	for q in those:
		t.thing(q.body, q.name)
	if what != NOTHING:
		lines.append(says + ".")
		if t.pay == 0:
			t.pay = worth
		if what == ROBBERY and off(scene) > 60.0:
			t.mark(JobTask.GO, scene, 5.0, "Robbery")
		elif what == SPEEDER or crooks.size() == 1 and crooks[0].p.car != null:
			t.thing(about, "Speeder" if what == SPEEDER else "Thief")
		else:
			for a in crooks:
				t.thing(a.p, "", JobTask.THING if a.yields or what == STOLEN else JobTask.FOE)
	if lines.is_empty():
		lines.append("Drive around in your patrol car. The next call comes soon.")
	t.text = " ".join(lines)
	if _can_ticket(p):
		t.key = "write the ticket"
	elif one != null:
		t.key = "arrest %s" % ((one as ServerPlayer).name if one is ServerPlayer else "them")
	return t
