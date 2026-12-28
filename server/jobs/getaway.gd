class_name Getaway
extends Mission
## Two people rob a store and need somebody with a car outside. They come running once it
## stands there, and so do the police. When nobody is after the car any more, they say where
## home is, and pay for each of them who gets there alive.

const PLACE := Vector2(-2290, 2880) ## in Copper Row
const PAYS := 500
const LOST := 500.0 ## metres that one may be from the store when it is time
const KNOWN := 22.0 ## seconds during which everybody the car goes past calls the police
const STORES: Array[int] = [Rooms.DINER, Rooms.BURGERS, Rooms.CLOTHES, Rooms.PETROL, Rooms.GUNS]

enum { DRIVE, BOARD, RUN }

var room := 0
var stop := Vector3.ZERO
var home := Vector3.INF
var known := 0
var _lost := 0


static func fill(office: Jobs) -> void:
	var o := Offer.new("getaway", JobOffer.MISSION, "Getaway Driver", "Two people are about to rob a store, and nobody is driving them. Wait outside with room for both, lose the police, and bring them home alive.")
	o.wants = JobOffer.CAR
	o.at(kerb(office.game.graph, Vector3(PLACE.x, office.game.plan.ground(PLACE.x, PLACE.y).x, PLACE.y)), 8.0)
	o.pays = "%s for each of the two who gets home" % Money.text(PAYS)
	o.bars = func(p: ServerPlayer) -> String: return "" if CarDB.SEATS[p.body.car.st.model] > 2 else "They need a car with a back seat."
	o.make = func(j: Jobs, of: Offer, all: Array[ServerPlayer]) -> Job: return Getaway.new(j, of, all)
	office.offer(o)


func start() -> void:
	var plan := game.plan
	var doors: Array[int] = []
	for kind in STORES:
		for r in plan.rooms_of(kind):
			var d := Job.flat(plan.room_door(r)[0], offer.place)
			if d > 500.0 and d < 1900.0:
				doors.append(r)
	room = doors[office.rng.randi() % doors.size()]
	stop = by_the_road(plan.room_door(room)[0])
	until = seconds(game.graph.time_between(offer.place, stop) * 0.75 + 45.0)


func _name() -> String:
	return Stores.NAMES[game.plan.ob_look[game.plan.room_ob[room]] & 15].to_lower()


func goes_on(_dt: float) -> void:
	match stage:
		DRIVE:
			if cast.is_empty() and off(stop) < 130.0:
				_go_in()
			_threaten()
			if stops_at(stop, 13.0) != null and not hot() and not cast.is_empty():
				_run_out()
		BOARD:
			for a in cast:
				tag_along(a)
			if _left().is_empty():
				fails("Nobody left", "Both of them are dead.")
			elif _left().all(func(a: Actor) -> bool: return a.p.car != null):
				stage = RUN
				until = seconds(600.0)
				tell(Protocol.NOTE_PLAIN, "\"Go, go, go!\"")
		RUN:
			_drive_home()
	if stage != DRIVE and not over:
		if game.tick < known: # and until then there is no hiding
			for p in who:
				p.seen_tick = game.tick
		if _left().size() < cast.size() - _lost:
			_lost = cast.size() - _left().size()
			if _left().is_empty():
				fails("Nobody left", "Both of them are dead.")
			else:
				tell(Protocol.NOTE_BAD, "One of the two is dead.")


## They stand before the counter with their guns out by the time somebody gets there.
func _go_in() -> void:
	var plan := game.plan
	var a := plan.posts[room * 3]
	var b := plan.posts[room * 3 + 1]
	var out := plan.posts[room * 3 + 2]
	for k in 2:
		var at := a.lerp(b, 0.35 + 0.3 * k) + out.normalized() * 2.4
		var free := plan.push_out(at.x, at.z, 0.4, at.y + 0.4, at.y + 1.7)
		somebody(Person.WALKER, Vector3(free.x, at.y, free.y), atan2(out.x, out.z))
		cast[k].p.st.health = 180


## Nobody in there does anything while they point at them.
func _threaten() -> void:
	for a in cast:
		if a.alive():
			a.p.st.slot = WeaponDB.PISTOL
			a.p.st.held = InputCmd.AIM
	var c: Person = game.crowd.clerks.get(room)
	if c != null and not cast.is_empty():
		c.scared = 3.0


func _run_out() -> void:
	stage = BOARD
	until = seconds(40.0)
	known = seconds(KNOWN)
	game.holdups.empty[room] = game.tick + Holdups.AGAIN
	for a in cast:
		a.p.st.slot = WeaponDB.FISTS
	alarm(stop, 90.0, 78.0, 3)
	tell(Protocol.NOTE_PLAIN, "The alarm goes off. Here they come.")


func _left() -> Array[Actor]:
	return cast.filter(func(a: Actor) -> bool: return a.alive())


func _drive_home() -> void:
	for a in cast:
		tag_along(a)
	if hot():
		return
	if home == Vector3.INF:
		home = somewhere(stop, 900.0, 2600.0)
		tell(Protocol.NOTE_GOOD, "\"We lost them. Take us home.\"")
	var p := stops_at(home, 13.0)
	if p == null:
		return
	var there := _left().filter(func(a: Actor) -> bool: return a.p.car != null and a.p.car.pos.distance_to(home) < 25.0)
	if there.is_empty():
		return
	pays(PAYS * there.size(), "")
	wins("Home safe" if there.size() == cast.size() else "One of two")


func late() -> void:
	match stage:
		DRIVE:
			fails("Too late", "They had to run for it without you.")
		BOARD:
			fails("Left behind", "They never made it into your car.")
		RUN:
			fails("Too late", "They got out and went their own way.")


func task(p: ServerPlayer) -> JobTask:
	var t := JobTask.new()
	t.offer = offer.id
	t.title = offer.title
	t.pay = PAYS * _left().size() if not cast.is_empty() else PAYS * 2
	if stage != RUN:
		t.clock = JobTask.DOWN
		t.tick = until
	match stage:
		DRIVE:
			t.text = "Stop outside the %s. They come out once you are there." % _name() if p.level() == 0 else "Lose the police first. They will not come out with them around."
			t.mark(JobTask.GO, stop, 11.0)
		BOARD:
			t.text = "Wait for them." if _room_for_all() else "There is no room for both of them. Somebody has to get out."
			for a in _left():
				t.thing(a.p, "", JobTask.FRIEND)
		RUN:
			if _left().any(func(a: Actor) -> bool: return a.p.car == null):
				t.text = "They need another car. Stop next to them."
				for a in _left():
					if a.p.car == null:
						t.thing(a.p)
			elif hot():
				t.text = "Lose the police. Out of sight they give up after a while."
			elif home != Vector3.INF:
				t.text = "Bring them home. Gently."
				t.mark(JobTask.GO, home, 11.0)
	return t


func _room_for_all() -> bool:
	var out := _left().filter(func(a: Actor) -> bool: return a.p.car == null).size()
	for p in who:
		if p.body.car != null and p.body.st.seat == 0 and Job.flat(p.body.car.pos, stop) < 80.0:
			out -= Actor.room_in(p.body.car)
	return out <= 0
