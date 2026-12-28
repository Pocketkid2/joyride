class_name NightDrop
extends Mission
## Three boats wait out at sea, and a small plane brings each of them a package. Radar sees
## whatever flies high, and at night anything with its lights on. By day the coast guard only
## needs its eyes, so one has to stay lower still.

const RUNWAY := 1 ## Cormorant Strip
const PACKAGES := 3
const LOW := 152.4 ## metres above the water, which is 500 ft
const LOW_BY_DAY := 76.2
const PAYS := 400
const SPLENDID := 150 ## and more if it falls right next to the boat
const NEAR := 48.0
const RIGHT := 16.0
const HIDES := 7.0 ## seconds altogether that one may be seen for
const FEET := 3.28084


class Boat:
	var car: Car
	var served := false


var plane: Car
var boats: Array[Boat] = []
var left := PACKAGES
var in_air := 0
var seen := 0.0
var _good := 0


static func fill(office: Jobs) -> void:
	var plan := office.game.plan
	var r: Array = plan.runways[RUNWAY]
	var o := Offer.new("night_drop", JobOffer.MISSION, "Night Drop", "Three boats wait out at sea for a package each. Fly low, or the radar sees you, and leave the lights off. By day you have to stay even lower. Push each package out a little before you are over the boat.")
	o.at(SpecialOrder.open_ground(plan, Vector2(r[1] - r[3] + 22.0, r[2] + 30.0)), 3.0)
	o.pays = "%s for each package they can reach, %s more if it falls right beside the boat" % [Money.text(PAYS), Money.text(SPLENDID)]
	o.make = func(j: Jobs, of: Offer, all: Array[ServerPlayer]) -> Job: return NightDrop.new(j, of, all)
	office.offer(o)


func start() -> void:
	var r: Array = game.plan.runways[RUNWAY]
	var at := Vector3(r[1] - r[3] + 14.0, 0, r[2])
	at.y = game.plan.ground(at.x, at.z).x
	plane = vehicle(CarDB.FINCH, 5, at, -PI * 0.5)
	plane.lights = Car.OFF
	var from := at
	for k in PACKAGES:
		var spot := _at_sea(from, 1300.0 if k == 0 else 900.0, 3000.0 if k == 0 else 2300.0)
		if spot == Vector3.INF:
			break
		var b := Boat.new()
		b.car = bring(game.put_car(CarDB.HADDOCK, k, spot, office.rng.randf() * TAU))
		var a := somebody(Person.WALKER, spot)
		_at_the_wheel(a, b.car)
		boats.append(b)
		from = spot
	left = boats.size()
	until = seconds(900.0)


static func _at_the_wheel(a: Actor, car: Car) -> void:
	a.sit(car, 0)


## Water all round, and a way off from the other boats.
func _at_sea(from: Vector3, least: float, most: float) -> Vector3:
	var plan := game.plan
	for k in 600:
		var way := office.rng.randf() * TAU
		var at := from + Vector3(cos(way), 0, sin(way)) * office.rng.randf_range(least, most * (1.0 + k / 600.0))
		if absf(at.x) > Island.LIMIT - 250.0 or absf(at.z) > Island.LIMIT - 250.0:
			continue
		if boats.any(func(b: Boat) -> bool: return Job.flat(b.car.pos, at) < 800.0):
			continue
		var wet := true
		for ring: Array in [[0.0, 1], [60.0, 6], [140.0, 10]]:
			for i: int in ring[1]:
				var d: Vector2 = Vector2.from_angle(i * TAU / ring[1]) * ring[0]
				wet = wet and plan.ground(at.x + d.x, at.z + d.y).y == Island.WATER
		if wet:
			return Vector3(at.x, Island.WATER_Y, at.z)
	return Vector3.INF


func _dark() -> bool:
	return Day.dark_at(game.tick) > 0.6


func limit() -> float:
	return LOW if _dark() else LOW_BY_DAY


## Whoever flies: any of them, in whatever plane or helicopter they have.
func _flyer() -> ServerPlayer:
	for p in who:
		if p.body.st.alive and Mission.flies(p):
			return p
	return null


func _too_high(car: Car) -> bool:
	return AirMotor.above(car.st, game.plan) > limit()


func goes_on(dt: float) -> void:
	if plane.gone or plane.st.dead:
		if _flyer() == null:
			fails("The plane is lost", "And the packages with it." if _good == 0 else "The rest of the packages went down with it. You have %s." % Money.text(paid))
			return
	var p := _flyer()
	if p != null:
		var car := p.body.car
		if _too_high(car) or car.lit() and _dark():
			seen += dt
			if seen > HIDES:
				fails("Seen", "The coast guard is on the way, and the boats have left.%s" % (" You have %s." % Money.text(paid) if paid > 0 else ""))
				return
	if left == 0 and in_air == 0:
		if _good == 0:
			fails("All of it is lost", "Not one package came down near a boat.")
		else:
			wins("%d of %d" % [_good, boats.size()])


## Out goes a package.
func press(p: ServerPlayer) -> bool:
	if left == 0 or not Mission.flies(p) or p.body.st.busy > 0.0:
		return false
	left -= 1
	in_air += 1
	game.parcels.drop(p.body.car, Crate.PARCEL, _down)
	return true


func _down(c: Crate, wet: bool) -> void:
	in_air -= 1
	var best: Boat = null
	var least := INF
	for b in boats:
		var d := CarMotor.off_from(b.car.st, Vector3(c.pos.x, b.car.pos.y, c.pos.z))
		if not b.served and d < least:
			least = d
			best = b
	if wet and best != null and least < NEAR and not over:
		best.served = true
		_good += 1
		var sum := PAYS + (SPLENDID if least < RIGHT else 0)
		pays(sum, "Right beside them" if least < RIGHT else "They can reach it")
	elif not over:
		tell(Protocol.NOTE_BAD, "That one is lost." if best == null or least > 400.0 or not wet else "That one is lost, %d ft from the boat." % roundi(least * FEET))
	if over or not wet or least > NEAR:
		game.remove(c)
	else: # they fish it out
		c.pos.y = Island.WATER_Y
		_hauled.append([c, seconds(6.0)])


var _hauled: Array = []


func step(dt: float) -> void:
	super(dt)
	for h: Array in _hauled.duplicate():
		if game.tick > h[1]:
			game.remove(h[0])
			_hauled.erase(h)


func end() -> void:
	super()
	for h: Array in _hauled:
		game.remove(h[0])
	for b in boats: # they are off as soon as nobody looks
		b.car.touched = false


func task(p: ServerPlayer) -> JobTask:
	var t := JobTask.new()
	t.offer = offer.id
	t.title = offer.title
	t.of = boats.size()
	t.done = _good
	t.clock = JobTask.DOWN
	t.tick = until
	if p.body.car == null or not AirDB.is_air(p.body.car.st.model):
		t.text = "Get into the plane. The packages are on board."
		if not plane.gone:
			t.thing(plane, "Plane")
		return t
	var car := p.body.car
	var feet := roundi(limit() * FEET / 50.0) * 50
	if Mission.flies(p) and _too_high(car):
		t.text = "Too high! They can see you. Get below %d ft, now." % feet
	elif car.lit() and _dark():
		t.text = "Your lights are on! Switch them off."
	elif left == 0:
		t.text = "Wait until it is down."
	else:
		t.text = "Stay below %d ft. Fly at a boat and push the package out about 300 ft before it." % feet
	for b in _nearest_first(car.pos):
		t.mark(JobTask.TARGET, b.car.pos.round(), 26.0, "Boat")
	if left > 0 and Mission.flies(p):
		var on := Parcels.aims(game.plan, car.st)
		var hits := boats.any(func(b: Boat) -> bool: return not b.served and Job.flat(on, b.car.pos) < NEAR * 0.7)
		t.key = "push it out now!" if hits else "push a package out"
	return t


func _nearest_first(from: Vector3) -> Array[Boat]:
	var out: Array[Boat] = boats.filter(func(b: Boat) -> bool: return not b.served and not b.car.gone)
	out.sort_custom(func(a: Boat, b: Boat) -> bool: return a.car.pos.distance_squared_to(from) < b.car.pos.distance_squared_to(from))
	return out
