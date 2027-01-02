class_name ArmoredTruck
extends Heist
## A truck full of money goes from store to store with two guards in it, and then to the bank.
## Its way is on the map from the beginning, so the crew chooses where to stop it. It drives
## with the traffic, and like the traffic it waits if something stands in the way. Once it is
## attacked it makes a run for the nearest police station.

const PLACE := Vector2(1180, 2700) ## by Merchant Square
const PAINT := 1024 ## so much more than a color it is that whoever sees it knows it is locked; one more, and it is not
const PAYS := 2500
const STOPS := 4
const STANDS := 24.0 ## seconds at each
const OPENS := 8.0 ## seconds that the doors at its back take
const ARMOR := 0.22
const HEAD_START := 45.0 ## seconds until it begins its round
const GIVES_UP := 50.0 ## out of 100 that are left of it

enum { ROUND, FLEES, STANDS_THERE, AWAY }

var truck: Car
var stops := PackedVector3Array()
var doors := PackedVector3Array()
var next := 0
var waits_until := 0
var guards: Array[Actor] = []
var courier: Actor = null ## the one who fetches the money from the store
var _turns_back := 0 ## the tick at which they do
var route: LaneRoute
var _held := 0.0


static func fill(office: Jobs) -> void:
	var o := Offer.new("truck", JobOffer.HEIST, "Armored Truck", "It collects the money of four stores, and its way is on your map. Choose where to stop it: block the road, or catch it at a store. Two guards are in it. Once it is attacked, it makes a run for the police.")
	o.at(SpecialOrder.open_ground(office.game.plan, PLACE), 3.0)
	o.pays = "%s for each of you" % Money.text(PAYS)
	o.make = func(j: Jobs, of: Offer, all: Array[ServerPlayer]) -> Job: return ArmoredTruck.new(j, of, all)
	office.offer(o)


func start() -> void:
	share = PAYS
	_plan_round()
	var from := _lane_at(0)
	truck = Car.new()
	truck.st.model = CarDB.ARMORED
	truck.paint = PAINT
	truck.armor = ARMOR
	truck.locked = true
	truck.temper = 0.92
	truck.driver_look = 0 # he and whoever sits beside him look as in CarKit
	bring(truck)
	truck.picks = _turn
	truck.halts = _may_go
	var s := game.graph.lane_s(from, game.graph.road_near(stops[0])[1])
	game.make_room(from.place(s), 6.0)
	game.traffic.join(truck, from, s)
	truck.speed = 0.0
	truck.folk = 3
	next = 1 # at the first store it is already
	waits_until = seconds(HEAD_START)
	_look_ahead()
	_send(0)


## Four stores in the city, each some way from the one before.
func _plan_round() -> void:
	var plan := game.plan
	var rooms: Array[int] = []
	for kind: int in Holdups.PAYS:
		for r in plan.rooms_of(kind):
			var door: Vector3 = plan.room_door(r)[0]
			if Job.flat(door, Vector3(PLACE.x, 0, PLACE.y)) < 1900.0 and _can_stop(door):
				rooms.append(r)
	var at := offer.place
	while stops.size() < STOPS:
		var fits: Array[int] = rooms.filter(func(r: int) -> bool:
			var d := Job.flat(plan.room_door(r)[0], at)
			return d > 350.0 and d < 850.0)
		if fits.is_empty():
			fits = rooms
		var r := fits[office.rng.randi() % fits.size()]
		rooms.erase(r)
		at = plan.room_door(r)[0]
		doors.append(at)
		stops.append(by_the_road(at))


## Whether it can stop right before that door: far enough into the street to brake for it.
func _can_stop(door: Vector3) -> bool:
	var l := game.graph.closest_lane(door)
	var s := game.graph.lane_s(l, game.graph.road_near(door)[1])
	return Job.flat(door, l.place(s)) < 12.0 and s > 24.0 and s < l.length - 7.0


# ------------------------------------------------------------ in the traffic

func _lane_at(k: int) -> RoadGraph.Lane:
	return game.graph.closest_lane(stops[k])


## While it stands at one store, the way to the next is looked for.
func _look_ahead() -> void:
	route = LaneRoute.new(game.graph, truck.lane, _lane_at(next))


## The way across the next crossing that leads to the next store.
func _turn(l: RoadGraph.Lane) -> RoadGraph.Lane:
	var w := route.after(l) if route != null else null
	return w if w != null else game.traffic._choose(l)


## It comes to a stop before the store.
func _may_go(car: Car) -> float:
	if game.tick < waits_until:
		return 0.0
	var gap := _to_stop(car)
	return Traffic._safe(gap, 0.0) + 0.3 if gap < INF else 1e9


## How far it is to the next stop along the lane it is in, or INF.
func _to_stop(car: Car) -> float:
	if next >= stops.size() or car.lane == null or car.lane.turn >= 0:
		return INF
	if car.lane != _lane_at(next):
		return INF
	var gap := game.graph.lane_s(car.lane, game.graph.road_near(stops[next])[1]) - car.s
	return gap if gap > -3.0 else INF


func goes_on(dt: float) -> void:
	if truck.gone or truck.st.dead:
		if stage != AWAY:
			fails("Burned", "The truck blew up, and all of the money with it.")
			return
	match stage:
		ROUND:
			_round()
		FLEES:
			_flees(dt)
		STANDS_THERE:
			_stands_there()
		AWAY:
			gets_away()


## Somebody gets out and walks to the door of the store, if there is anybody to see it.
func _send(k: int) -> void:
	if off(truck.pos) > 300.0:
		return
	courier = somebody(Person.GUARD, _back() + truck.st.forward() * 1.5 + Vector3(-truck.st.forward().z, 0, truck.st.forward().x) * 2.2, truck.yaw, 1)
	courier.p.st.health = 130
	courier.goal = doors[k]
	courier.strolls = true
	_turns_back = 0


## There, and back with the money. The truck waits for them.
func _fetch() -> void:
	if _turns_back == 0 and courier.there(): # it is handed over there
		_turns_back = seconds(5.0)
	elif _turns_back == 0 and waits_until - game.tick < 6 * GameServer.RATE: # nobody comes
		_turns_back = game.tick
	var returns := _turns_back > 0 and game.tick >= _turns_back
	if returns:
		courier.goal = _back()
	if returns and Job.flat(courier.p.pos, _back()) < 1.6:
		cast.erase(courier)
		game.remove(courier.p)
		courier = null
	else:
		waits_until = maxi(waits_until, game.tick + 30)


func _round() -> void:
	if truck.mode != Car.LANE or truck.health < 99.0 or _threatened() or courier != null and (not courier.alive() or courier.p.st.health < 130):
		_attacked()
		return
	if courier != null:
		_fetch()
	if game.tick >= waits_until and _to_stop(truck) < 1.6 and truck.speed < 0.5:
		waits_until = seconds(STANDS)
		next += 1
		if next == stops.size():
			fails("Too late", "The truck has done its round, and the money is in the bank.")
			return
		_look_ahead()
		_send(next - 1)
	if not route.done and route.look():
		truck.turn = _turn(truck.lane)
		truck.then = null


## Whether somebody points a gun at it, or is at its doors.
func _threatened() -> bool:
	return who.any(func(p: ServerPlayer) -> bool: return game.works.busy(p) and p.body.pos.distance_to(truck.pos) < 8.0)


## The two in it become people of their own, and call the police.
func _attacked() -> void:
	stage = FLEES
	game.crash.knock_loose(truck)
	truck.folk = 0
	game.crash.shaken.erase(truck)
	if courier != null: # caught in the open
		courier.strolls = false
		guards.append(courier)
		courier.foes = who
	for seat in (2 if courier == null else 1):
		var a := somebody(Person.GUARD, truck.pos, truck.yaw, seat)
		a.p.st.health = 130
		a.sit(truck, seat)
		guards.append(a)
	alarm(truck.pos, 140.0, 70.0, 3)
	tell(Protocol.NOTE_BAD, "They have called the police.")


func _flees(dt: float) -> void:
	var s := game.custody.nearest(truck.pos)
	var to := by_the_road(game.custody.door(s))
	if truck.pos.distance_to(to) < 26.0:
		fails("Too late", "The truck has made it to the police.")
		return
	steer(truck, to, 1.0, dt)
	_held = _held + dt if truck.st.vel.length() < 1.6 else 0.0
	var by := truck.riders[0]
	if _held > 3.2 or truck.health < GIVES_UP or by == null or not by.st.alive or truck.st.tipped():
		stage = STANDS_THERE
		tell(Protocol.NOTE_GOOD, "It stands. Mind the guards, and open the doors at the back.")


func _stands_there() -> void:
	truck.cmd = InputCmd.new()
	if truck.st.vel.length() > 2.0:
		truck.cmd.move_y = -90 if truck.st.vel.dot(truck.st.forward()) > 0.0 else 90
		return
	for a in guards:
		if a.p.car != null and a.alive():
			a.gets_out()
		a.foes = who
		a.goal = _back() + Vector3(1.5, 0, 0)
		a.near = 4.0
	if off(truck.pos) > 450.0:
		fails("Too late", "Others have come for the truck.")


## Where one stands to open it.
func _back() -> Vector3:
	return CarMotor.foot(truck.st) - truck.st.forward() * (CarDB.HALF_LONG[CarDB.ARMORED] + 0.7)


func _at_doors(p: ServerPlayer) -> bool:
	return stage in [ROUND, FLEES, STANDS_THERE] and p.body.car == null and p.body.st.alive and p.body.pos.distance_to(_back()) < 2.4 and truck.st.vel.length() < 1.0


func press(p: ServerPlayer) -> bool:
	if _at_doors(p):
		game.works.begin(p, "Opening the doors", OPENS, p.body.pos, 1.8, _opened, func(q: ServerPlayer) -> bool: return stage != AWAY and _at_doors(q))
		return true
	return super(p)


func _opened(p: ServerPlayer) -> void:
	if stage == AWAY or not who.has(p):
		return
	stage = AWAY
	truck.cmd = InputCmd.new()
	goal = somewhere(truck.pos, 1500.0, 3200.0)
	alarm(truck.pos, 140.0, 40.0, 3)
	take(p)


func task(p: ServerPlayer) -> JobTask:
	var t := JobTask.new()
	t.offer = offer.id
	t.title = offer.title
	t.pay = PAYS
	match stage:
		ROUND:
			t.thing(truck, "Truck")
			t.done = next
			t.of = STOPS
			t.text = "Stop the truck. Block its way, or wait for it at one of the stores: it stands there for %d seconds." % int(STANDS)
			for k in range(next, stops.size()):
				t.mark(JobTask.FRIEND, stops[k].round(), 6.0, "Stop %d" % (k + 1))
		FLEES:
			t.thing(truck, "Truck")
			t.text = "It makes a run for the police. Stop it! Do not blow it up."
			var s := game.custody.nearest(truck.pos)
			t.mark(JobTask.FOE, game.custody.door(s), 6.0, "Police")
		STANDS_THERE:
			t.thing(truck, "Truck")
			t.text = "Open the doors at the back. The guards shoot."
			for a in guards:
				if a.alive():
					t.thing(a.p, "", JobTask.FOE)
		AWAY:
			away_text(p, t, "the place on the map")
	if stage != AWAY and _at_doors(p):
		t.key = "open the doors"
	return t
