class_name EvidenceRoom
extends Heist
## Everything the police have taken from people lies behind a locked door in the station. The
## cameras look at that door, unless somebody has switched off the power at the box outside.

const PLACE := Vector2(2100, 3050)
const PAYS := 3000
const PICKS := 7.0 ## seconds for the lock
const PACKS := 4.0
const NOTICED := 15.0 ## seconds until they find it empty, if no camera has seen it

enum { IN, AWAY }

var station := 0
var room := 0
var pane := 0 ## the door
var door := Vector3.ZERO
var bag: Crate
var _notice := 0


static func fill(office: Jobs) -> void:
	var o := Offer.new("evidence", JobOffer.HEIST, "Evidence Room", "The money the police have taken lies in their own station, behind a locked door. Switch off the power at the box outside, and the officer comes out to look. Pick the lock before they are back.")
	o.at(SpecialOrder.open_ground(office.game.plan, PLACE), 3.0)
	o.pays = "%s for each of you" % Money.text(PAYS)
	o.bars = func(_p: ServerPlayer) -> String: return "" if office.game.with_police else "There are no police on this server."
	o.make = func(j: Jobs, of: Offer, all: Array[ServerPlayer]) -> Job: return EvidenceRoom.new(j, of, all)
	office.offer(o)


func start() -> void:
	share = PAYS
	loot = "the bag"
	var custody := game.custody
	var some: Array[int] = []
	for s in custody.rooms.size():
		var off := Job.flat(custody.door(s), offer.place)
		if off > 700.0 and off < 4600.0:
			some.append(s)
	station = some[office.rng.randi() % some.size()]
	room = custody.rooms[station]
	var plan := game.plan
	for n in range(plan.room_panes[room], plan.room_panes[room + 1]):
		if plan.pane_kind(n) == Rooms.LOCKED:
			pane = n
	game.mend_pane(pane)
	var o := plan.pane_ob[pane]
	door = Vector3(plan.ob_x[o], custody.door(station).y, plan.ob_z[o])
	var at := plan.room_plan(room).evidence
	bag = Crate.new()
	bag.look = Crate.BAG
	bag.pos = plan.in_room(room, Vector3(at.x, 0.0, at.y))
	game.add(bag)
	until = seconds(1200.0)


func dark() -> bool:
	return game.custody.dark.has(station)


## In the room behind that door.
func _inside(p: ServerPlayer) -> bool:
	return p.body.st.alive and p.body.car == null and game.plan.behind_lock(room, p.body.pos)


func _at_lock(p: ServerPlayer) -> bool:
	return stage == IN and p.body.st.alive and p.body.car == null and game.plan.pane_whole(pane) and p.body.pos.distance_to(door) < 1.7 and not _inside(p)


func _at_bag(p: ServerPlayer) -> bool:
	return stage == IN and _inside(p) and Job.flat(p.body.pos, bag.pos) < 2.0


func press(p: ServerPlayer) -> bool:
	if _at_lock(p):
		game.works.begin(p, "Picking the lock", PICKS, p.body.pos, 1.5, func(_q: ServerPlayer) -> void:
			game.open_pane(pane), _at_lock)
		return true
	if _at_bag(p):
		game.works.begin(p, "Packing the bag", PACKS, p.body.pos, 1.6, _packed, _at_bag)
		return true
	return super(p)


func goes_on(_dt: float) -> void:
	if stage == IN:
		if not dark(): # the cameras
			for p in who:
				if _at_lock(p) and game.works.busy(p) or _inside(p):
					game.police.charge(p, 0.0 if p.level() > 1 else 36.0, 2)
		return
	if _notice > 0 and game.tick > _notice:
		_notice = 0
		alarm(bag.pos, 900.0, 40.0, 2)
		tell(Protocol.NOTE_BAD, "They have found the room empty.")
	gets_away()


func _packed(p: ServerPlayer) -> void:
	if not _at_bag(p) or not who.has(p):
		return
	stage = AWAY
	until = 0
	goal = somewhere(bag.pos, 1500.0, 2800.0)
	var at := bag.pos
	game.remove(bag)
	take(p)
	if dark():
		_notice = seconds(NOTICED)
		tell(Protocol.NOTE_PLAIN, "Nobody has seen you. Walk out.")
	else:
		alarm(at, 60.0, 70.0, 3)


func late() -> void:
	fails("Too late", "They have taken it all to the bank.")


func end() -> void:
	super()
	if not bag.gone:
		game.remove(bag)


func task(p: ServerPlayer) -> JobTask:
	var t := JobTask.new()
	t.offer = offer.id
	t.title = offer.title
	t.pay = PAYS
	if stage == AWAY:
		away_text(p, t, "the place on the map")
		return t
	var custody := game.custody
	if Job.flat(Job.at(p), bag.pos) > 60.0:
		var name := game.plan.place_name(bag.pos.x, bag.pos.z)
		t.text = "Go to the police station%s. The box with its power is outside, next to the gate." % (" in " + name if name != "" else " on the map")
		t.mark(JobTask.GO, custody.door(station), 3.0, "Station")
		return t
	t.text = "Switch off the power at the box outside. Then the officer comes out to look, and no camera sees you at the door behind the counter."
	if dark():
		t.text = "The cameras are off, but there is an officer at the counter. Pick the lock behind it, and be ready." if game.crowd.minded(room) else "The cameras are off, and the officer is out at the power box. Pick the lock behind the counter before they are back."
	if not game.plan.pane_whole(pane):
		t.text = "The door is open. Take what is in there."
	if not dark():
		var box := game.plan.room_plan(room).power
		t.mark(JobTask.FRIEND, game.plan.in_room(room, Vector3(box.x, 0.0, box.y)), 1.0, "Power")
	t.thing(bag, "The bag")
	if _at_lock(p):
		t.key = "pick the lock"
	elif _at_bag(p):
		t.key = "pack the bag"
	return t
