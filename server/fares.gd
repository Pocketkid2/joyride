class_name Fares
extends RefCounted
## People who need a ride, which is the other thing one does for a living here.
##
## They turn up like cargo does, see Runs, and everybody sees where they stand, what they pay
## and how long they will wait. Whoever stops next to them in anything with a free seat, and
## presses the key, has them get in. From then on there is so much time to get them where
## they want to go, in one piece: if they are hurt on the way they get out and pay nothing.

const MOST := 2 ## of what there is at once, see Runs.MOST
const HAILS := 14.0 ## metres from them that a car has to stop
const OFF := 0.75 ## metres from the road that they stand
const DOOR := 9.0 ## and from where they want to go
const STANDS := 1.5 ## m/s below which it counts as standing
const FORGETS := 26.0 ## metres that it may go off again before they stay where they are
const LEFT_ALONE := 80.0 ## and that whoever drives may walk away from the car they sit in
const HURTS := 5 ## of 100: a scratch is not an injury
const KEEPS_WAITING := 5 * 60 * 60 ## ticks at least, once somebody has set them down on the way
const FRIGHT := 25.0 ## metres from shots and crashes at which they would rather walk

var game: GameServer
var all: Array[Fare] = []
var _rng := RandomNumberGenerator.new()


func _init(p_game: GameServer) -> void:
	game = p_game
	_rng.randomize()


func many() -> int:
	return all.filter(func(f: Fare) -> bool: return f.counts()).size()


func clear() -> void:
	all.clear()


## Those who stand there and wait.
func waiting() -> Array[Fare]:
	return all.filter(func(f: Fare) -> bool: return f.state == Fare.WAITS)


# ------------------------------------------------------------ where they stand

## A place at the curb near there: where somebody stands, which way they look, and where in
## the road a car stops for them. Nothing if there is no sidewalk, or no room.
func curb(at: Vector3) -> Array:
	var graph := game.graph
	var near := graph.road_near(at)
	var e: int = near[0]
	if e < 0 or not graph.has_pavement(e):
		return []
	var ends := [graph.end_s(e * 4), graph.end_s(e * 4 + 2)]
	var from: float = minf(ends[0], ends[1]) + 5.0
	var to: float = maxf(ends[0], ends[1]) - 5.0
	if to < from:
		return []
	for off: float in [0.0, 4.0, -4.0, 8.0, -8.0, 13.0, -13.0]:
		var s := clampf(near[1] + off, from, to)
		var side := 0 if graph.pavement(e, 0, s).distance_squared_to(at) < graph.pavement(e, 1, s).distance_squared_to(at) else 1
		var m := graph.middle(e, s)
		var out: Vector2 = Vector2(-m[1].y, m[1].x) * (1.0 if side == 1 else -1.0)
		var cls := game.plan.edge_cls[e]
		var p: Vector2 = m[0] + out * (Island.ROAD_HALF[cls] + OFF)
		var y := game.plan.ground(p.x, p.y, m[2] + 1.0).x
		if game.plan.road_room(p.x, p.y) < OFF - Island.ROAD_WALK[cls] - 0.3 or game.plan.push_out(p.x, p.y, 0.45, y + 0.3, y + 1.8).distance_to(p) > 0.05 or _parked(Vector3(p.x, y, p.y)):
			continue # in another road, or against a lamp or a tree
		var stand := Vector3(p.x, y, p.y)
		var l := graph.closest_lane(stand)
		return [stand, atan2(out.x, out.y), l.place(graph.lane_s(l, s))]
	return []


## Whether cars stand at the curb there.
func _parked(at: Vector3) -> bool:
	var c := Vector2i(floori(at.x / RoadGraph.SQUARE), floori(at.z / RoadGraph.SQUARE))
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			for s: Array in game.graph.parking_in(c + Vector2i(dx, dz)):
				if Job.flat(s[0], at) < 5.0:
					return true
	return false


## Somebody turns up near there. False if nobody can stand there.
func turns_up(at: Vector3) -> bool:
	var here := curb(at)
	if here.is_empty() or game.in_view(here[0]):
		return false
	var there: Array = []
	var spots := game.plan.spots
	for tries in 80:
		var to := spots[_rng.randi() % spots.size()]
		var off := Job.flat(to, at)
		if off > 800.0 and off < (3200.0 if tries < 60 else 6000.0):
			there = curb(to)
			if not there.is_empty():
				break
	if there.is_empty():
		return false
	var p := Person.new()
	p.role = Person.WALKER
	p.look = Outfit.someone(game.plan.folk_at(here[0].x, here[0].z), _rng)
	p.st.pos = here[0]
	p.st.yaw = here[1]
	p.st.grounded = true
	p.pos = here[0]
	p.yaw = here[1]
	p.pace = _rng.randf_range(1.2, 1.7)
	game.add(p)
	var f := Fare.new()
	f.a = Actor.new(game, p)
	f.goal = there[2]
	f.until = game.tick + _rng.randi_range(Runs.STAYS[0], Runs.STAYS[1])
	# Nobody drives as fast with somebody next to them as with a box in the trunk.
	var seconds := game.graph.time_between(here[0], f.goal)
	f.time = clampf(seconds * 0.85 + 45.0, 75.0, 600.0)
	f.pay = roundi((60.0 + minf(seconds, 700.0) * 2.4) * 1.25 / 5.0) * 5
	all.append(f)
	return true


# ------------------------------------------------------------ what becomes of them

func step(dt: float) -> void: # twenty times a second
	for f: Fare in all.duplicate():
		var p := f.a.p
		if p.gone:
			_over(f)
			continue
		if not p.st.alive:
			_tell(f, "They are dead. Nobody pays for that.")
			game.bodies.append(p)
			_over(f)
			continue
		if not p.gets_out(game.tick):
			f.a.step(dt)
		match f.state:
			Fare.WAITS:
				_waits(f)
			Fare.COMES:
				_comes(f, dt)
			Fare.RIDES:
				_rides(f)
			Fare.LEAVES:
				_leaves(f)


func _waits(f: Fare) -> void:
	if f.a.p.st.health < f.well: # somebody has hurt them, and they run
		game.crowd.adopt(f.a.p)
		_over(f)
	elif game.tick > f.until:
		if game.in_view(f.a.p.pos):
			_walks_off(f)
		else:
			game.remove(f.a.p)
		_over(f)


func _comes(f: Fare, dt: float) -> void:
	var p := f.a.p
	var car := f.a.into if p.car == null else p.car
	if p.car != null:
		f.state = Fare.RIDES
		f.well = p.st.health
		f.due = game.tick + int(f.time) * GameServer.RATE
		f.by.body.car.left_at = game.tick
		var where := game.plan.place_name(f.goal.x, f.goal.z)
		_say(f, Protocol.NOTE_GOOD, "\"%s. Take care, and I'll pay you %s.\"" % ["To " + where + ", please" if where != "" else "I'll show you the way", Money.text(f.pay)])
		_show(f)
		return
	f.comes_for += dt
	if car == null or f.by.body.car != car or Job.flat(car.pos, p.pos) > FORGETS or p.st.health < f.well or f.comes_for > 25.0:
		_tell(f, "They did not get in.")
		_waits_here(f, p.pos)


func _rides(f: Fare) -> void:
	var p := f.a.p
	var car := p.car
	if p.st.health <= f.well - HURTS:
		_ends(f, "Your passenger got hurt. No money for that.")
		return
	if car == null or car.gone or car.st.dead or car.health < 18.0:
		_ends(f, "Your passenger does not trust that car any more.")
		return
	if p.st.health < f.well and not f.shaken:
		f.shaken = true
		_say(f, Protocol.NOTE_PLAIN, "\"Hey, careful!\"")
	var drives := car.riders[0].owner if car.riders[0] != null else null
	if drives != null and drives != f.by and drives.job == null and game.hauls.of(drives) == null: # somebody else goes on with it
		var before := f.by
		if game.hauls.crew_of(before.haul, drives):
			game.hauls.join(drives, before.haul)
		else:
			before.fare = null
			game.hauls.end(before.haul, "%s took your passenger along." % drives.name)
			f.by = drives
			drives.fare = f
			game.note(drives, Protocol.NOTE_GOOD, "There is a passenger in it. %s if they get there unharmed." % Money.text(f.pay))
			game.hauls.begin(drives)
	if game.tick > f.due:
		_ends(f, "Too late. They would rather walk the rest.")
	elif f.by.body.pos.distance_to(car.pos) > LEFT_ALONE and not hand_over(f.by):
		_ends(f, "Your passenger did not want to wait for you.")
	elif car.st.vel.length() < STANDS and Job.flat(car.pos, f.goal) < DOOR and absf(car.pos.y - f.goal.y) < 7.0:
		var left := float(f.due - game.tick) / GameServer.RATE
		var extra := 0 if f.shaken else roundi(f.pay * clampf(left / f.time, 0.0, 0.4) / 5.0) * 5
		var p_by := f.by
		_lets_go(f)
		game.hauls.arrives(p_by, f.goal, f.pay, extra, "Delivered, safe and sound")
		_out(f)
		_walks_off(f)
		_over(f)


## They get out as soon as they can.
func _leaves(f: Fare) -> void:
	var car := f.a.p.car
	if car != null and not car.st.dead and car.health >= 18.0 and (car.st.vel.length() > 2.0 or not car.st.grounded and AirDB.is_air(car.st.model)):
		return
	_out(f)
	game.crowd.adopt(f.a.p)
	_over(f)


func _out(f: Fare) -> void:
	var p := f.a.p
	if p.car == null:
		return
	p.out_of = p.car.eid
	p.out_seat = p.st.seat
	p.out_until = game.tick + int(GameServer.GET_OUT * GameServer.RATE)
	f.a.gets_out()
	p.describe()


## In no hurry, along the sidewalk.
func _walks_off(f: Fare) -> void:
	game.crowd.adopt(f.a.p)
	f.a.p.scared = 0.0


func _tell(f: Fare, why: String) -> void:
	_say(f, Protocol.NOTE_BAD, why)


## To everybody who takes them there.
func _say(f: Fare, tone: int, text: String, but: ServerPlayer = null) -> void:
	if f.by != null and f.by.haul != null:
		game.hauls.say(f.by.haul, tone, text, but)


func _show(f: Fare) -> void:
	if f.by.haul != null:
		game.hauls.tell(f.by.haul)


func _lets_go(f: Fare) -> void:
	f.by.fare = null
	f.by = null


## Nobody has to look after them any more.
func _free(f: Fare) -> void:
	if f.by == null:
		return
	var h := f.by.haul
	_lets_go(f)
	game.hauls.end(h)


## Another one of those who take them there looks after them from now on, if one is near the
## car. False if nobody is.
func hand_over(p: ServerPlayer) -> bool:
	var f := p.fare
	if f == null or f.state != Fare.RIDES or f.a.p.car == null:
		return false
	var q := game.hauls.near(p, f.a.p.car.pos, LEFT_ALONE)
	if q == null:
		return false
	p.fare = null
	q.fare = f
	f.by = q
	q.haul.by = q
	_show(f)
	return true


## That was that, and as soon as the car stands they are gone.
func _ends(f: Fare, why: String) -> void:
	_tell(f, why)
	_free(f)
	f.state = Fare.LEAVES


func _over(f: Fare) -> void:
	_free(f)
	all.erase(f)
	game.send_drops()


## They wait there for somebody else, at the curb if there is one.
func _waits_here(f: Fare, at: Vector3) -> void:
	_free(f)
	f.state = Fare.WAITS
	f.a.into = null
	f.comes_for = 0.0
	f.well = f.a.p.st.health
	f.until = maxi(f.until, game.tick + KEEPS_WAITING)
	var stand := curb(at)
	f.a.goal = stand[0] if not stand.is_empty() and Job.flat(stand[0], at) < 30.0 else Vector3.INF
	f.a.near = 0.6
	f.a.strolls = true
	game.send_drops()


# ------------------------------------------------------------ whoever takes them

## The one that whoever sits at that wheel could take along, or null.
func hails(p: ServerPlayer) -> Fare:
	var car := p.body.car
	if car == null or p.body.st.seat != 0 or car.st.dead or car.st.vel.length() > STANDS:
		return null
	var best: Fare = null
	var least := HAILS
	for f in waiting():
		var off := Job.flat(f.a.p.pos, car.pos)
		if off < least and absf(f.a.p.pos.y - car.pos.y) < 4.0:
			least = off
			best = f
	return best


## The key was pressed. True if that was meant for one of them.
func press(p: ServerPlayer) -> bool:
	if p.fare != null:
		set_down(p)
		return true
	if p.cargo != null or game.hauls.of(p) != null:
		return false
	var f := hails(p)
	if f == null:
		return false
	if Actor.room_in(p.body.car) == 0:
		game.note(p, Protocol.NOTE_BAD, "There is no free seat for them.")
		return true
	f.state = Fare.COMES
	f.by = p
	f.well = f.a.p.st.health
	f.shaken = false
	f.comes_for = 0.0
	f.a.into = p.body.car
	f.a.goal = Vector3.INF
	f.a.strolls = false
	p.fare = f
	game.hauls.begin(p)
	game.send_drops()
	return true


## They get out here. False if they cannot.
func set_down(p: ServerPlayer) -> bool:
	var f := p.fare
	var car := f.a.p.car
	if car != null and (car.st.vel.length() > STANDS or AirDB.aloft(car.st)):
		game.note(p, Protocol.NOTE_BAD, "They can only get out where you stop.")
		return false
	_out(f)
	_say(f, Protocol.NOTE_BAD, "%s has let your passenger out." % p.name, p)
	game.note(p, Protocol.NOTE_PLAIN, "They wait here for somebody else.")
	_waits_here(f, f.a.p.pos)
	return true


## Whoever took them has died, was arrested, or has left the island.
func lose(p: ServerPlayer) -> void:
	var f := p.fare
	if f == null or hand_over(p):
		return
	_say(f, Protocol.NOTE_BAD, "%s cannot take your passenger any further." % p.name, p)
	if f.state == Fare.COMES:
		_waits_here(f, f.a.p.pos)
	else:
		_free(f)
		f.state = Fare.LEAVES


## Shots, or a crash. They do not wait next to that.
func scare(at: Vector3, reach: float) -> void:
	reach = minf(reach, FRIGHT)
	for f: Fare in all.duplicate():
		if f.state in [Fare.WAITS, Fare.COMES] and f.a.p.car == null and f.a.p.st.alive and f.a.p.pos.distance_squared_to(at) < reach * reach:
			_tell(f, "They ran away.")
			game.crowd.adopt(f.a.p)
			_over(f)
