class_name Mission
extends Job
## What missions and heists have in common. They bring people, vehicles and things of their
## own into the world, and take them out again or leave them to it. Everybody at it is paid
## in full, and whoever dies or is arrested is out of it, but the others go on.

var cast: Array[Actor] = []
var rides: Array[Car] = []
var stage := 0
var until := 0 ## tick at which it is too late, 0 for never
var paid := 0 ## what each of them has got so far


func leaves_time() -> bool:
	return true


func step(dt: float) -> void:
	for a in cast:
		a.step(dt)
	if until > 0 and game.tick > until:
		late()
	elif not over:
		goes_on(dt)


## What each mission does twenty times a second.
func goes_on(_dt: float) -> void:
	pass


## The time is up.
func late() -> void:
	fails("Too late", "")


# ------------------------------------------------------------ what it brings along

func somebody(role: int, at: Vector3, yaw := 0.0, look := -1) -> Actor:
	var p := Person.new()
	p.role = role
	p.look = look if look >= 0 else office.rng.randi() & 0xFFFF
	p.st.pos = at
	p.st.yaw = yaw
	p.st.grounded = true
	p.st.owned = 3
	p.pos = at
	p.yaw = yaw
	p.trigger = 0.9
	game.add(p)
	var a := Actor.new(game, p)
	cast.append(a)
	return a


## A car, a boat or a plane, for whoever takes it. Nobody else can put it away in a garage.
func vehicle(model: int, paint: int, at: Vector3, yaw: float) -> Car:
	for car: Car in game.loose + game.traffic.cars:
		if not car.gone and absf(car.pos.y - at.y) < 6.0 and CarMotor.off_from(car.st, at) < CarDB.HALF_LONG[model] + 1.0 and car.riders == [null, null, null, null] and car.kept == null and not car.wanted:
			game.remove(car)
	return bring(game.put_car(model, paint, at, yaw))


func bring(car: Car) -> Car:
	car.wanted = true
	car.touched = true
	rides.append(car)
	return car


## Drives a car of its own there, along the roads. Whoever is at its wheel has to be one of
## the cast.
func steer(car: Car, to: Vector3, hurry: float, dt: float) -> void:
	if car.mind == null:
		car.mind = Driver.new(game.graph)
	car.mind.goal = to
	car.mind.hurry = hurry
	var others: Array[CarState] = []
	for c in game.cars_around(car.pos):
		if c != car:
			others.append(c.st)
	car.mind.blocked = Driver.in_the_way(car.st, others)
	car.cmd = car.mind.drive(car.st, dt)


func end() -> void:
	for a in cast:
		var p := a.p
		if p.gone:
			continue
		a.gets_out()
		p.st.down = minf(p.st.down, 1.0)
		if not p.st.alive:
			game.bodies.append(p)
		elif game.in_view(p.pos):
			game.crowd.adopt(p)
		else:
			game.remove(p)
	for car in rides:
		car.wanted = false
		car.mind = null
		car.cmd = null
		car.armor = 1.0
		car.picks = Callable()
		car.halts = Callable()
		car.left_at = game.tick


# ------------------------------------------------------------ how it goes

func pays(sum: int, why: String) -> void:
	paid += sum
	for p in who:
		office.pay(p, sum)
		if why != "":
			game.note(p, Protocol.NOTE_GOOD, "%s: %s." % [why, Money.text(sum)])


func wins(title: String, text := "") -> void:
	for p in who:
		office.result(p, Protocol.NOTE_GOOD, title, text if text != "" else "+%s%s" % [Money.text(paid), " for each of you" if who.size() > 1 else ""])
	over = true


func fails(title: String, text: String) -> void:
	for p in who:
		office.result(p, Protocol.NOTE_BAD, title, text)
	over = true


func died(p: ServerPlayer) -> void:
	game.note(p, Protocol.NOTE_BAD, "The others go on without you." if who.size() > 1 else offer.title + " is over.")
	leave(p)


func caught(p: ServerPlayer) -> void:
	office.result(p, Protocol.NOTE_BAD, "Arrested", "The others go on without you." if who.size() > 1 else offer.title + " is over.")
	leave(p)


# ------------------------------------------------------------ where everybody is

## Whoever of them is closest.
func closest(to: Vector3) -> ServerPlayer:
	var best: ServerPlayer = null
	var least := INF
	for p in who:
		var d := Job.at(p).distance_squared_to(to)
		if p.body.st.alive and d < least:
			least = d
			best = p
	return best


## How far off the closest one is.
func off(from: Vector3) -> float:
	var p := closest(from)
	return Job.at(p).distance_to(from) if p != null else INF


## Whether the police are after any of them.
func hot() -> bool:
	return who.any(func(p: ServerPlayer) -> bool: return p.level() > 0)


## Everybody of them who is near enough has the police after them.
func alarm(at: Vector3, reach: float, how_bad: float, most: int) -> void:
	for p in who:
		if p.body.st.alive and Job.at(p).distance_to(at) < reach:
			game.police.charge(p, how_bad, most)


## One of them at the wheel of something that stands there, or creeps.
func stops_at(at: Vector3, reach: float, speed := 2.0) -> ServerPlayer:
	for p in who:
		var car := p.body.car
		if p.body.st.alive and car != null and p.body.st.seat == 0 and Job.flat(car.pos, at) < reach and absf(car.pos.y - at.y) < 8.0 and car.st.vel.length() < speed:
			return p
	return null


## Passengers stay with whoever drives them: out of a car that burns, and into the next one.
func tag_along(a: Actor) -> void:
	if not a.alive():
		return
	var car := a.p.car
	if car != null:
		var drives := car.riders[0] != null and car.riders[0].st.alive
		if car.st.dead or car.health < 18.0 and car.st.vel.length() < 6.0 or not drives and car.st.vel.length() < 1.0 and _other_ride(a, car) != null:
			a.gets_out()
		return
	var by := closest(a.p.pos)
	if by == null or Job.at(by).distance_to(a.p.pos) > 70.0:
		a.into = null
		a.goal = Vector3.INF
		return
	var next := _other_ride(a, null)
	a.into = next if next != null and next.st.vel.length() < 5.0 else null
	a.goal = by.body.pos if by.body.car == null else Vector3.INF
	a.near = 2.6


## A car with one of them at the wheel that has a seat left.
func _other_ride(a: Actor, but: Car) -> Car:
	for p in who:
		var car := p.body.car
		if car != null and car != but and p.body.st.seat == 0 and not car.st.dead and car.pos.distance_to(a.p.pos) < 70.0 and Actor.room_in(car) > 0:
			return car
	return null


## A place on the road some way from here, for somewhere to go.
func somewhere(from: Vector3, least: float, most: float) -> Vector3:
	var spots := game.plan.spots
	var best := Vector3.INF
	for k in 60:
		var at := spots[office.rng.randi() % spots.size()]
		var d := Job.flat(at, from)
		if d > least and d < most:
			return by_the_road(at)
		if best == Vector3.INF or absf(d - least) < absf(Job.flat(best, from) - least):
			best = at
	return by_the_road(best)


## Where a car stops for somebody at that place.
func by_the_road(at: Vector3) -> Vector3:
	return kerb(game.graph, at)


static func kerb(graph: RoadGraph, at: Vector3) -> Vector3:
	var l := graph.closest_lane(at)
	return l.place(graph.lane_s(l, graph.road_near(at)[1])) if l != null else at


## Whether that is what somebody sits in who flies it.
static func flies(p: ServerPlayer) -> bool:
	return p.body.car != null and AirDB.is_air(p.body.car.st.model) and AirDB.aloft(p.body.car.st)
