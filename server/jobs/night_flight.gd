class_name NightFlight
extends Heist
## A cargo jet stands ready at the airport, with something in it that somebody else would like
## to have. It is too large for any strip out in the country, so the cargo leaves it over the
## fields by parachute, and so does whoever flew it.

const AIRPORT := 0
const PLACE := Vector2(-4560, 640)
const FIELDS := Vector2(2326, -1485) ## Fallow Fields
const PAYS := 4000
const RIGHT := 170.0 ## metres from the middle that are near enough to say so
const LOW := 45.0 ## metres above the ground that a parachute needs
const LIFTS := 5.0 ## seconds to get at what is in the box

enum { BOARD, FLY, FALL, AWAY }

var jet: Car
var car: Car
var field := Vector3.ZERO
var box: Crate = null


static func fill(office: Jobs) -> void:
	var o := Offer.new("night_flight", JobOffer.HEIST, "Night Flight", "Take the cargo jet at the airport. No strip out there is long enough for it, so push the cargo out over the fields, jump after it, and drive off with what is in it. At night fewer people see you leave.")
	o.at(SpecialOrder.open_ground(office.game.plan, PLACE), 3.0)
	o.pays = "%s for each of you" % Money.text(PAYS)
	o.make = func(j: Jobs, of: Offer, all: Array[ServerPlayer]) -> Job: return NightFlight.new(j, of, all)
	office.offer(o)


func start() -> void:
	loot = "the goods"
	look = Crate.BAG
	share = PAYS
	var plan := game.plan
	var r: Array = plan.runways[AIRPORT]
	var at := Vector3(r[1], 0, r[2] - r[4] + 40.0)
	at.y = plan.ground(at.x, at.z).x
	jet = vehicle(CarDB.CONDOR, 3, at, PI)
	field = Vector3(FIELDS.x, plan.ground(FIELDS.x, FIELDS.y).x, FIELDS.y)
	var l := game.graph.closest_lane(field)
	var s := game.graph.lane_s(l, game.graph.road_near(field)[1])
	var side := Vector3(-cos(l.heading(s)), 0, sin(l.heading(s))) * -3.4
	var by := l.place(s) + side
	by.y = plan.ground(by.x, by.z, by.y + 1.0).x
	car = vehicle(CarDB.FELL, 14, by, l.heading(s))
	until = seconds(1200.0)


func _pilot() -> ServerPlayer:
	var p := jet.riders[0].owner if not jet.gone and jet.riders[0] != null else null
	return p if p != null and who.has(p) else null


func goes_on(_dt: float) -> void:
	match stage:
		BOARD:
			if _pilot() != null:
				stage = FLY
				if Day.dark_at(game.tick) > 0.6:
					alarm(jet.pos, 200.0, 42.0, 2)
				else:
					alarm(jet.pos, 200.0, 74.0, 3)
				tell(Protocol.NOTE_PLAIN, "The tower has seen you.")
		FLY:
			if jet.gone or jet.st.dead:
				fails("The jet is lost", "And everything that was in it.")
		AWAY:
			gets_away()


func press(p: ServerPlayer) -> bool:
	if stage == FLY and p.body.car == jet and _high(jet):
		stage = FALL
		box = game.parcels.drop(jet, Crate.PALLET, _down)
		tell(Protocol.NOTE_GOOD, "It is out. Now you.")
		return true
	if stage == FALL and box != null and not box.falls and p.body.car == null and p.body.pos.distance_to(box.pos) < 4.0:
		game.works.begin(p, "Opening the box", LIFTS, p.body.pos, 2.0, _opened)
		return true
	return super(p)


func _high(c: Car) -> bool:
	return AirDB.aloft(c.st) and AirMotor.above(c.st, game.plan) > LOW


func _down(c: Crate, wet: bool) -> void:
	if over:
		game.remove(c)
	elif wet:
		game.remove(c)
		fails("Under water", "The cargo has fallen into the sea.")
	else:
		var gap := Job.flat(c.pos, field)
		tell(Protocol.NOTE_GOOD if gap < RIGHT else Protocol.NOTE_PLAIN, "The cargo is down, right where it should be." if gap < RIGHT else "The cargo is down, %.1f miles from the car." % (gap / 1609.344))


func _opened(p: ServerPlayer) -> void:
	if stage != FALL or not who.has(p):
		return
	stage = AWAY
	until = 0
	game.remove(box)
	box = null
	goal = _buyer(p.body.pos)
	alarm(p.body.pos, 400.0, 46.0, 2)
	take(p)


## A garage some way from here.
func _buyer(from: Vector3) -> Vector3:
	var best := Vector3.INF
	for s in Desks.all(game.plan):
		if s.kind == Desks.RING and Job.flat(s.at, from) > 1500.0 and (best == Vector3.INF or Job.flat(s.at, from) < Job.flat(best, from)):
			best = s.at
	return best


func died(p: ServerPlayer) -> void:
	if stage == FALL and who.size() == 1:
		fails("Nobody is left", "The cargo lies in the fields until somebody finds it.")
		return
	super(p)


func late() -> void:
	fails("Too late", "Nobody waits that long.")


func end() -> void:
	super()
	if box != null and not box.gone:
		game.remove(box)


func task(p: ServerPlayer) -> JobTask:
	var t := JobTask.new()
	t.offer = offer.id
	t.title = offer.title
	t.pay = PAYS
	match stage:
		BOARD:
			t.text = "Get into the cargo jet at the end of the runway."
			t.thing(jet, "Cargo jet")
		FLY:
			if p.body.car == jet:
				var up := _high(jet)
				t.text = "Take off, and fly to the fields in the east." if not up else "Push the cargo out a little before the target, and jump after it. You have a parachute."
				t.mark(JobTask.TARGET, field, 60.0, "Fields")
				if up:
					t.key = "push the cargo out now!" if Job.flat(Parcels.aims(game.plan, jet.st), field) < RIGHT else "push the cargo out"
			else:
				t.text = "Meet the others in the fields." if _pilot() != null else "Get back into the jet."
				if _pilot() == null:
					t.thing(jet, "Cargo jet")
				t.mark(JobTask.TARGET, field, 60.0, "Fields")
		FALL:
			if box == null:
				return t
			if p.body.car == jet:
				t.text = "Jump out!"
			elif box.falls:
				t.text = "Go down after it. Open your parachute in time."
			else:
				t.text = "Open the box."
				if p.body.car == null and p.body.pos.distance_to(box.pos) < 4.0:
					t.key = "open the box"
			t.thing(box, "Cargo")
			t.thing(car, "Car", JobTask.FRIEND)
		AWAY:
			away_text(p, t, "the garage on the map")
			if not car.gone and p.body.car == null:
				t.thing(car, "Car", JobTask.FRIEND)
	return t
