class_name SpecialOrder
extends Mission
## Somebody wants one certain car. It stands parked somewhere in a circle on the map, and has
## an alarm. Whoever brings it to the garage is paid for it, less for every dent.

const PLACE := Vector2(-1650, 3060) ## in Drydock
const WANTED: Array[Array] = [[CarDB.SKIFF, 1600], [CarDB.REGENT, 1400], [CarDB.KESTREL, 1300], [CarDB.TERN, 1200], [CarDB.FELL, 1000], [CarDB.MORAINE, 900]]
const COLOURS: Array[String] = ["red", "blue", "cream", "dark gray", "yellow", "green", "gray", "purple", "orange", "light blue", "white", "black", "navy blue", "dark red", "olive green", "beige"]
const AROUND := 170.0 ## metres, the circle
const SEEN := 45.0
const PANE := 0.03 ## share of the pay for each broken window
const LEAST := 0.1

var car: Car
var worth := 0
var circle := Vector3.ZERO
var to: Desks.Spot
var found := false


static func fill(office: Jobs) -> void:
	var o := Offer.new("order", JobOffer.MISSION, "Special Order", "Somebody pays well for one certain car. Find it in the streets, take it, lose whoever comes after you, and bring it to the garage they name. Every dent and every broken window lowers the pay.")
	o.at(open_ground(office.game.plan, PLACE), 3.0)
	o.pays = "Up to %s, by the car and how it looks when it gets there" % Money.text(WANTED[0][1])
	o.make = func(j: Jobs, of: Offer, all: Array[ServerPlayer]) -> Job: return SpecialOrder.new(j, of, all)
	office.offer(o)


## The nearest free place for a ring to stand in.
static func open_ground(plan: Island, about: Vector2) -> Vector3:
	return Desks._open_ground(plan, about, 120.0, 2.0, func(p: Vector2) -> bool: return plan.road_room(p.x, p.y) > 2.5 and plan.room_at(Vector3(p.x, plan.ground(p.x, p.y).x, p.y)) < 0)


func start() -> void:
	var rng := office.rng
	var row: Array = WANTED[rng.randi() % WANTED.size()]
	worth = row[1]
	var spot := _parking()
	car = vehicle(row[0], rng.randi() % CarDB.PAINTS.size(), spot[0], spot[1])
	car.touched = false
	var way := rng.randf() * TAU
	circle = car.pos + Vector3(cos(way), 0, sin(way)) * AROUND * rng.randf_range(0.2, 0.8)
	circle.y = game.plan.ground(circle.x, circle.z).x
	var rings := Desks.all(game.plan).filter(func(s: Desks.Spot) -> bool: return s.kind == Desks.RING)
	rings.sort_custom(func(a: Desks.Spot, b: Desks.Spot) -> bool: return a.at.distance_squared_to(car.pos) < b.at.distance_squared_to(car.pos))
	to = rings[rng.randi_range(0, 2)]
	if Job.flat(to.at, car.pos) < 700.0:
		to = rings[3]
	until = seconds(900.0)


## A place at the curb in the city, where nobody sees it appear.
func _parking() -> Array:
	var rng := office.rng
	var last: Array = []
	for k in 300:
		var way := rng.randf() * TAU
		var at := offer.place + Vector3(cos(way), 0, sin(way)) * rng.randf_range(600.0, 2300.0)
		var spots := game.graph.parking_in(Vector2i(floori(at.x / 64.0), floori(at.z / 64.0)))
		if spots.is_empty():
			continue
		var s: Array = spots[rng.randi() % spots.size()]
		if game.plan.road_room(s[0].x, s[0].z) > 1.0: # in front of a store or a garage
			continue
		last = s
		if game.nearest_player(s[0]) > 200.0 and not game.in_view(s[0]):
			break
	return last


func goes_on(_dt: float) -> void:
	if car.gone or car.st.dead:
		fails("The car is gone", "Nobody pays for that.")
		return
	var by := car.riders[0].owner if car.riders[0] != null else null
	if stage == 0:
		found = found or off(car.pos) < SEEN and _sees()
		if by != null and who.has(by):
			stage = 1
			found = true
			until = 0
			game.police.charge(by, 24.0, 1)
			car.alarm_until = seconds(9.0)
			tell(Protocol.NOTE_PLAIN, "The alarm goes off, and somebody calls the police.")
		return
	if Job.flat(car.pos, to.at) < to.reach + 1.5 and absf(car.pos.y - to.at.y) < 4.0 and car.st.vel.length() < 1.5 and by != null and who.has(by) and by.level() == 0:
		_arrives()


func _sees() -> bool:
	return who.any(func(p: ServerPlayer) -> bool: return p.body.st.alive and Job.at(p).distance_to(car.pos) < SEEN and game.plan.clear(Job.at(p) + Vector3(0, 1.7, 0), car.pos + Vector3(0, 1.2, 0)))


func price() -> int:
	var share := car.health / 100.0
	for n in CarGlass.MOST:
		share -= PANE * (car.glass >> n & 1)
	return roundi(worth * maxf(share, LEAST) / 10.0) * 10


func _arrives() -> void:
	var sum := price()
	for r: Person in car.riders.duplicate():
		if r != null:
			game._leave_car(r)
			r.st.vel = Vector3.ZERO
	car.wanted = false
	game.remove(car)
	pays(sum, "")
	wins("Delivered", "+%s%s" % [Money.text(sum), ", not a scratch on it" if sum >= worth * 0.97 else ", out of %s" % Money.text(worth)])


func late() -> void:
	fails("Too late", "Somebody else has found it.")


func what() -> String:
	return "%s %s" % [color_of(car), CarDB.NAMES[car.st.model]]


static func color_of(of: Car) -> String:
	return COLOURS[of.paint % COLOURS.size()] if of.paint & Mods.MIXED == 0 else Mods.named(Mods.unmixed(of.paint)).to_lower()


func task(p: ServerPlayer) -> JobTask:
	var t := JobTask.new()
	t.offer = offer.id
	t.title = offer.title
	if car == null or car.gone:
		return t
	t.pay = price()
	if stage == 0:
		t.clock = JobTask.DOWN
		t.tick = until
		t.text = "Find the %s, a %s. It is parked somewhere in the circle." % [what(), CarDB.ABOUT[car.st.model]] if not found else "There it is. Take the %s." % what()
		if found:
			t.thing(car, "The " + CarDB.NAMES[car.st.model])
		else:
			t.mark(JobTask.AREA, circle, AROUND)
		return t
	if car.riders[0] == null:
		t.text = "Get back into the %s." % CarDB.NAMES[car.st.model]
		t.thing(car, "The " + CarDB.NAMES[car.st.model])
	elif p.level() > 0:
		t.text = "Lose the police before you bring it in. Mind the paint."
	else:
		t.text = "Bring it to the garage%s, in one piece." % (" in " + to.name if to.name != "" else "")
	t.mark(JobTask.GO, to.at, to.reach)
	return t
