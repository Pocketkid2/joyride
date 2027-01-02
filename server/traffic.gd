class_name Traffic
extends RefCounted
## Cars that go about their business. They run along lanes instead of being
## simulated, 20 times a second, which costs a few microseconds each. One that is
## hit hard or stolen becomes an ordinary car from then on.
##
## Before one of them drives onto a crossing it claims its way across, and nobody else can
## have one that touches it until its tail is off there. If two run into each other all the
## same, both are ordinary cars from then on, and it is a crash like any other.

const GAP := 2.6
const CLOSE := 0.8 ## and round a corner, as the crow flies
const PULL := 2.6
const BRAKE := 8.0
const STARTS := 26.0 ## metres before a crossing where a new one can still begin
const SHORT := 30.0 ## metres between two crossings where not many fit in
const AHEAD := 60.0 ## metres along their way that they look for others
const PATIENCE := 14.0 ## seconds that somebody waits for a gap before they make one
const YIELDS := 25.0 ## and that they stand before somebody who stands in their way themselves
const LEAN := 3.6 ## m/s² sideways they are willing to feel in a bend
const PER_PLAYER := 40
const MOST := 400
const PARKED_NEAR := 170.0
const AROUND := 300.0 ## so many cars there are this near
const FURTHER := 24 ## and so many more beyond that, up to here: that is where they come from
const BEYOND := 455.0
## How many cars there should be on each 64 m of road, by class.
const OFTEN: Array[float] = [0.75, 0.0, 0.85, 0.42, 0.13, 0.2, 0.0, 0.0]

var allowed := MOST ## a test may want the streets empty
var game: GameServer
var graph: RoadGraph
var cars: Array[Car] = []
var _streets := {} ## see streets_around
var _spot_taken := {} ## parking space -> the car from it
var _rng := RandomNumberGenerator.new()


func _init(p_game: GameServer) -> void:
	game = p_game
	graph = game.graph
	_rng.randomize()


func step(dt: float) -> void:
	for car in cars:
		if car.mode == Car.LANE and not car.gone: # and has not just been hit: then it goes where that sends it
			_step_car(car, dt)
	_meet()
	for k in range(cars.size() - 1, -1, -1):
		if cars[k].mode != Car.LANE or cars[k].gone:
			cars.remove_at(k)


static func _half(car: Car) -> float:
	return CarDB.HALF_LONG[car.st.model]


func _step_car(car: Car, dt: float) -> void:
	var l := car.lane
	var want := l.limit * car.temper
	var left := l.length - car.s
	var rank := l.cars.find(car)
	# Slower where it bends, a little before that begins.
	for look: float in [0.3, 1.3]:
		var bend := l.bend(car.s + car.speed * look + 2.0)
		if bend > 0.004:
			want = minf(want, maxf(sqrt(LEAN / bend), 2.6))
	# Keep a distance to the next one, in this lane or on the way beyond.
	if rank > 0:
		var o: Car = l.cars[rank - 1]
		want = minf(want, minf(_safe(o.s - car.s - _half(o) - _half(car) - GAP, o.speed), _round_the_corner(car, o)))
	else:
		var on := _after(car, l)
		var far := left
		while on != null and far < AHEAD:
			if not on.cars.is_empty(): # on its way across it would find itself
				var o: Car = on.cars[on.cars.size() - 1]
				want = minf(want, minf(_safe(far + o.s - _half(o) - _half(car) - GAP, o.speed), _round_the_corner(car, o)))
				break
			far += on.length
			on = _after(car, on)
		# Whoever goes another way from the same lane is ahead too, until they are out of it.
		var apart := (l if l.turn < 0 else l.source).parts
		for w: RoadGraph.Lane in (l.source.next if l.turn >= 0 else l.next if left < AHEAD else []):
			if w != l and w != car.turn:
				for o: Car in w.cars:
					var tail := o.s - _half(o)
					if tail < apart and (l.turn < 0 or o.s > car.s):
						want = minf(want, _safe((left if l.turn < 0 else -car.s) + tail - _half(car) - GAP, o.speed))
	if not car.claims.is_empty():
		_leave_behind(car)
	var way := car.turn if l.turn < 0 else _after(car, l.next[0]) if l.next[0].length < AHEAD else null
	if way != null:
		if l.turn < 0:
			want = minf(want, sqrt(way.limit * way.limit + 2.0 * 3.2 * left))
		else:
			left += l.next[0].length
		var look := 12.0 + car.speed * 2.6
		if left < look and not _may_go(car, way, left):
			want = minf(want, _safe(left - _stop(car, way.source), 0.0))
			car.held += dt
		else:
			car.held = 0.0
			if l.turn < 0 and left + way.length + way.next[0].length < look: # one crossing right behind another
				left += way.length + way.next[0].length
				way = _after(car, way.next[0])
				if way != null and not _may_go(car, way, left):
					want = minf(want, _safe(left - _stop(car, way.source), 0.0))
	if car.room < 1e8:
		car.yields += dt
		if car.yields < YIELDS:
			want = minf(want, car.room)
		car.room = INF
	else:
		car.yields = 0.0
	if car.halts.is_valid():
		want = minf(want, car.halts.call(car))
	var ahead := game.something_ahead(car, 7.0 + car.speed * 1.6)
	if ahead < 1e8:
		want = minf(want, _safe(ahead - _half(car) - 2.0, 0.0))
		if ahead < _half(car) + 0.4 + car.speed * dt and car.speed > CarMotor.KNOCK: # too late
			game._mow(car)
			for o in game.cars_around(car.pos):
				if o.mode != Car.LANE and CarMotor.may_touch(car.st, o.st) and CarMotor.overlap(car.st, o.st) > 0.0:
					_crash(car)
					game._stir(o)
					return
		car.waits += dt
		car.horn = car.waits > 2.5 and fmod(car.waits, 5.0) < 0.6
	else:
		car.waits = 0.0
		car.horn = false
	car.st.brakes = want < car.speed - 0.4
	car.speed = maxf(move_toward(car.speed, want, (BRAKE if want < car.speed else PULL) * dt), 0.0)
	car.s += car.speed * dt
	if car.s >= l.length:
		var over := car.s - l.length
		l.cars.erase(car)
		var to: RoadGraph.Lane = l.next[0] if l.turn >= 0 else car.turn
		if to == null:
			game.remove(car)
			return
		to.cars.append(car)
		car.lane = to
		car.s = over
		if to.turn >= 0:
			_claim(car, to)
		else:
			car.turn = car.then if car.then != null and car.then.source == to else _turn_of(car, to)
			car.then = null
	_place(car)


## What comes after a lane or a way across, as they mean to go. Null where nobody knows yet.
func _after(car: Car, l: RoadGraph.Lane) -> RoadGraph.Lane:
	if l.turn >= 0:
		return l.next[0]
	if l == car.lane:
		return car.turn
	if car.then == null and l.source == null and car.turn != null and (l == car.turn.next[0] or car.lane.turn >= 0 and l == car.lane.next[0]):
		car.then = _turn_of(car, l)
	return car.then if car.then != null and car.then.source == l else null


func _turn_of(car: Car, l: RoadGraph.Lane) -> RoadGraph.Lane:
	return car.picks.call(l) if car.picks.is_valid() else _choose(l)


## Which way to go at the next crossing.
func _choose(l: RoadGraph.Lane) -> RoadGraph.Lane:
	var on := graph.next_of(l)
	if on.is_empty():
		return null
	if on.size() > 1:
		if graph.plan.edge_cls[l.edge] == Island.HIGHWAY and _rng.randf() < 0.7: # most stay on it
			for w in on:
				if w.turn == 0 and graph.plan.edge_cls[w.next[0].edge] == Island.HIGHWAY:
					return w
		for tries in 4: # nobody turns back or into a track if there is another way
			var w := on[_rng.randi() % on.size()]
			var cls := graph.plan.edge_cls[w.next[0].edge]
			if w.turn != 3 and not RoadGraph.folds(w) and cls != Island.TRACK and (cls != Island.LANE or _rng.randf() < 0.5):
				return w
	return on[_rng.randi() % on.size()]


func _place(car: Car) -> void:
	var yaw := car.lane.heading(car.s)
	car.st.pos = car.lane.place(car.s)
	car.st.steer = clampf(-angle_difference(car.st.yaw, yaw) * 4.0, -1.0, 1.0)
	car.st.face(yaw)
	car.st.turn = Vector3.ZERO
	car.st.vel = Vector3(-sin(yaw), 0.0, -cos(yaw)) * car.speed
	car.pos = car.st.pos
	car.yaw = yaw


## How fast one may go with so much room to somebody who goes that fast.
static func _safe(gap: float, other: float) -> float:
	return sqrt(2.0 * 3.4 * maxf(gap, 0.0) + other * other * 0.8)


## The same for somebody ahead who has turned already. In a sharp turn they are much nearer than
## they are along the way there, and would be touched. Whoever turned back comes past on the
## other side of the road.
static func _round_the_corner(car: Car, o: Car) -> float:
	var turned := absf(angle_difference(car.yaw, o.yaw))
	if turned < 0.6 or turned > 2.5:
		return INF
	return _safe(car.pos.distance_to(o.pos) - _half(o) - _half(car) - CLOSE, 0.0)


func _claim(car: Car, way: RoadGraph.Lane) -> void:
	if not car.claims.has(way):
		car.claims.append(way)
		way.claims.append(car)


func _give_back(car: Car, way: RoadGraph.Lane) -> void:
	car.claims.erase(way)
	way.claims.erase(car)


func _give_all_back(car: Car) -> void:
	for w in car.claims:
		w.claims.erase(car)
	car.claims.clear()


## Once its tail is off a crossing others can have it.
func _leave_behind(car: Car) -> void:
	var l := car.lane
	for k in range(car.claims.size() - 1, -1, -1):
		var w := car.claims[k]
		if w == l or w == car.then or w == car.turn and l.turn < 0:
			continue
		var out: RoadGraph.Lane = w.next[0]
		var since := car.s if out == l else car.s + out.length if l.source == out else INF
		if since > _half(car) + 1.0:
			_give_back(car, w)


## Whether the crossing ahead can be entered, by a certain way: by its light, by who is on it
## or about to be, and only if there is room behind it. If so it is theirs.
func _may_go(car: Car, way: RoadGraph.Lane, left: float) -> bool:
	var from := way.source
	if car.claims.has(way):
		if car.speed > 0.3 or left < from.stop - 0.1:
			return true
		_give_back(car, way) # they stand: that is to be seen again
	var out: RoadGraph.Lane = way.next[0]
	var lit := graph.has_light(from.to_node)
	if lit:
		var light := RoadGraph.light(from.to_node, from.phase, game.tick)
		if light == 2 or light == 1 and left > car.speed * 0.9:
			return false
	if left < 9.0 and not out.cars.is_empty():
		var last: Car = out.cars[out.cars.size() - 1]
		if last.s < _half(last) + _half(car) * 2.0 + 1.0 and last.speed < 3.0:
			return false
	if left > maxf(7.0, car.speed * car.speed / 9.0):
		return true
	# Not before the one in front.
	var rank := from.cars.find(car) if car.lane == from else from.cars.size()
	if rank > 0 and not (from.cars[rank - 1] as Car).claims.any(func(w: RoadGraph.Lane) -> bool: return w.source == from):
		return false
	for o in way.over: # somebody stands in the way who has only just got across themselves
		if not o[0].cars.is_empty():
			var last: Car = o[0].cars[o[0].cars.size() - 1]
			if last.s - _half(last) < o[1]:
				return false
	for w in way.foes:
		if not w.claims.is_empty():
			return false
		if w.source.cars.is_empty():
			continue
		var first: Car = w.source.cars[0]
		if first.turn != w:
			continue
		if way.gives_way and not w.gives_way:
			if car.held < PATIENCE and first.speed > 1.5 and w.source.length - first.s < first.speed * 3.2 + 4.0:
				if not lit or RoadGraph.light(from.to_node, w.source.phase, game.tick) == 0:
					return false
		elif w.gives_way and not way.gives_way and first.held > PATIENCE and first.held < PATIENCE * 2.0 and not lit:
			return false # somebody lets them in
	if out.length < SHORT and not _fits(car, out): # not onto a crossing to stand there: all the way or not at all
		var then := _after(car, out)
		if then != null and then != way:
			if not out.cars.is_empty() or then.foes.any(func(w: RoadGraph.Lane) -> bool: return not w.claims.is_empty() and w.claims != [car]):
				return false
			_claim(car, then)
	_claim(car, way)
	return true


## How far before the end of a lane its middle is when its nose is where one waits.
static func _stop(car: Car, l: RoadGraph.Lane) -> float:
	return l.stop + maxf(_half(car) - RoadGraph.NOSE, 0.0)


## Whether there is room to wait in a short lane between two crossings, behind all who are
## there or on their way there.
func _fits(car: Car, out: RoadGraph.Lane) -> bool:
	var takes := _half(car) * 2.0 + 0.6
	for o: Car in out.cars:
		takes += _half(o) * 2.0 + GAP
	for w in graph.across(out.from_node):
		if w.next[0] == out:
			for o: Car in w.claims:
				if o != car and o.lane != out:
					takes += _half(o) * 2.0 + GAP
	return takes < out.length - _stop(car, out) + 0.6


# ------------------------------------------------------------ when it goes wrong

const BIN := 12.0

## Two that touch, or one that touches what stands or lies there, have had a crash: from now
## on they are ordinary cars, and GameServer sees to what that does to them.
func _meet() -> void:
	var bins := {}
	var crossing: Array[Car] = [] ## nobody comes near anybody else in the middle of a road
	for car in cars:
		if car.mode == Car.LANE and not car.gone:
			var c := Vector2i(floori(car.pos.x / BIN), floori(car.pos.z / BIN))
			if bins.has(c):
				bins[c].append(car)
			else:
				bins[c] = [car]
			if car.lane.turn >= 0 or car.s < BIN:
				crossing.append(car)
	for a in crossing:
		var c := Vector2i(floori(a.pos.x / BIN), floori(a.pos.z / BIN))
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				for b: Car in bins.get(c + Vector2i(dx, dz), []):
					if a.lane != b.lane and b != a and a.pos.distance_squared_to(b.pos) < BIN * BIN:
						if CarMotor.may_touch(a.st, b.st) and CarMotor.overlap(a.st, b.st) > 0.0:
							_crash(a)
							_crash(b)
						else:
							_look_out(a, b)
							if b.lane.turn < 0 and b.s >= BIN:
								_look_out(b, a)


## Where the rules for crossings are not enough, because one is long or a turn is narrow:
## whoever is about to run into somebody from another lane brakes in time.
func _look_out(a: Car, b: Car) -> void:
	var to := b.pos - a.pos
	var ahead := to.dot(a.st.forward())
	if ahead < 0.0 or absf(to.y) > 3.0 or a.speed < 0.1 and b.speed < 0.1 and a.yields == 0.0:
		return
	var here := _further(b, 0.0)
	# Are they in the way as they are now?
	var far := 2.0 + a.speed * 0.2 + a.speed * a.speed / 10.0
	var d := 0.5
	while d < far:
		if _would_touch(a, _further(a, d), b, here):
			a.room = minf(a.room, _safe(d - 1.0, 0.0))
			return
		d += 1.25
	# Or will they be? Then whoever can wait without being in the way themselves does, and if
	# both can, the one who has the other more in front of them.
	if b.speed < 0.5 or a.speed < 0.5:
		return
	for t: float in [0.35, 0.7, 1.05, 1.4]:
		if _would_touch(a, _further(a, a.speed * t), b, _further(b, b.speed * t)):
			var mine := _could_wait(a, b)
			if mine and not _could_wait(b, a) or mine == _could_wait(b, a) and (-to.dot(b.st.forward()) < ahead):
				a.room = 0.0
			return


## Whether somebody who brakes now stands where the other one can still pass.
func _could_wait(car: Car, other: Car) -> bool:
	var there := _further(car, 0.3 + car.speed * car.speed / (2.0 * BRAKE))
	for d: float in [1.5, 3.0, 4.5, 6.0, 8.0]:
		if _would_touch(car, there, other, _further(other, d)):
			return false
	return true


## Where somebody is that much further along their way: the middle, and the direction.
func _further(car: Car, by: float) -> Array[Vector3]:
	var l := car.lane
	var at := car.s + by
	while at > l.length:
		var on: RoadGraph.Lane = car.turn if l == car.lane and l.turn < 0 else l.next[0] if l.turn >= 0 else null
		if on == null:
			break
		at -= l.length
		l = on
	var yaw := l.heading(at)
	return [l.place(at), Vector3(-sin(yaw), 0.0, -cos(yaw))]


static func _would_touch(a: Car, pa: Array[Vector3], b: Car, pb: Array[Vector3]) -> bool:
	var wa := CarDB.HALF_WIDE[a.st.model]
	var wb := CarDB.HALF_WIDE[b.st.model]
	var la := pa[1] * (_half(a) - wa * 0.7)
	var lb := pb[1] * (_half(b) - wb * 0.7)
	var two := Geometry3D.get_closest_points_between_segments(pa[0] - la, pa[0] + la, pb[0] - lb, pb[0] + lb)
	return Vector2(two[0].x - two[1].x, two[0].z - two[1].z).length() < wa + wb + 0.1


func _crash(car: Car) -> void:
	game.crash.knock_loose(car)
	game._stir(car)


## It is an ordinary car from now on.
func let_go(car: Car) -> void:
	if car.mode != Car.LANE:
		return
	car.lane.cars.erase(car)
	_give_all_back(car)
	car.mode = Car.LOOSE
	car.stand_on(graph.plan)
	car.horn = false
	car.left_at = game.tick


# ------------------------------------------------------------ how many there are

## Clear what is far from everybody.
func tidy() -> void:
	for car in cars:
		if not car.wanted and game.nearest_player(car.pos) > NetConfig.SEE_CARS + 30.0:
			game.remove(car)


## Fill up what is around a player.
func populate(p: ServerPlayer) -> void:
	_park_near(p.body.pos)
	var around := 0
	var beyond := 0
	for car in cars:
		var off := car.pos.distance_squared_to(p.body.pos)
		if off < AROUND * AROUND:
			around += 1
		elif off < BEYOND * BEYOND:
			beyond += 1
	var fresh := p.near.is_empty() # they have only just come: fill the street at once
	var roads := streets_around(p.body.pos, 30.0 if fresh else 110.0, AROUND)
	_fill(p, roads, mini(ceili(roads[2]), PER_PLAYER) - around, 30.0 if fresh else 100.0, AROUND, 24 if fresh else 6, fresh)
	roads = streets_around(p.body.pos, AROUND, BEYOND)
	_fill(p, roads, mini(ceili(roads[2] * 0.7), FURTHER) - beyond, AROUND, BEYOND, 16 if fresh else 5, fresh)


## Put so many more cars on these roads, between so near to the player and so far. None
## comes into being where somebody can watch it do so, unless that is a long way off.
func _fill(p: ServerPlayer, roads: Array, wanted: int, least: float, most: float, tries: int, watched: bool) -> void:
	for k in tries:
		if wanted <= 0 or cars.size() >= allowed:
			break
		var e := pick(roads, _rng)
		if e < 0:
			break
		var lanes := graph.lanes_of(e)
		var l := lanes[_rng.randi() % lanes.size()]
		if graph.next_of(l).is_empty():
			continue
		if l.length < STARTS + 6.0:
			continue
		var s := _rng.randf_range(4.0, l.length - STARTS) # and time to see what is at the next crossing
		var at := l.place(s)
		if at.distance_squared_to(p.body.pos) > most * most or game.nearest_player(at) < least or not _room(l, s):
			continue
		if not watched and game.in_view(at):
			continue
		_spawn(l, s)
		wanted -= 1


## The roads around a place: which they are, how much traffic each should have, and
## how much that is together. The same for everywhere in a square of 64 m, and kept,
## because it is asked for many times a second and people do not move that fast.
func streets_around(at: Vector3, least: float, most: float) -> Array:
	var c := Vector2i(floori(at.x / 64.0), floori(at.z / 64.0))
	var key := Vector4i(c.x, c.y, int(least), int(most))
	if _streets.has(key):
		return _streets[key]
	var edges := PackedInt32Array()
	var sums := PackedFloat32Array()
	var sum := 0.0
	var n := int(most / 64.0) + 1
	for dx in range(-n, n + 1):
		for dz in range(-n, n + 1):
			var there: PackedInt32Array = graph.edges_in(c + Vector2i(dx, dz))
			var d := Vector2(dx, dz).length() * 64.0
			if there.is_empty() or d < least or d > most:
				continue
			for e in there:
				var much := OFTEN[graph.plan.edge_cls[e]]
				if much > 0.0:
					sum += much
					edges.append(e)
					sums.append(sum)
	if _streets.size() > 400:
		_streets.clear()
	_streets[key] = [edges, sums, sum]
	return _streets[key]


static func pick(roads: Array, rng: RandomNumberGenerator) -> int:
	if roads[0].is_empty():
		return -1
	return roads[0][mini((roads[1] as PackedFloat32Array).bsearch(rng.randf() * roads[2]), roads[0].size() - 1)]


func _room(l: RoadGraph.Lane, s: float) -> bool:
	for c: Car in l.cars:
		if absf(c.s - s) < 14.0:
			return false
	if s < 14.0: # somebody may be about to drive in there
		for w in graph.across(l.from_node):
			if w.next[0] == l and not w.claims.is_empty():
				return false
	return true


func _spawn(l: RoadGraph.Lane, s: float) -> Car:
	var car := Car.new()
	var look := _rng.randi()
	car.st.model = CarDB.common(look)
	if car.st.model == CarDB.HERON and look >> 12 & 63 == 0:
		car.st.model = CarDB.AMBULANCE
	if graph.plan.edge_cls[l.edge] == Island.LANE and CarDB.HALF_LONG[car.st.model] > 3.0:
		car.st.model = CarDB.DRAY
	car.paint = _rng.randi() % CarDB.PAINTS.size()
	var at := l.place(s)
	car.driver_look = Outfit.someone(graph.plan.folk_at(at.x, at.z), _rng, 25)
	car.temper = _rng.randf_range(0.86, 1.14)
	join(car, l, s)
	return car


## In goes a car, that far along that lane.
func join(car: Car, l: RoadGraph.Lane, s: float) -> void:
	car.mode = Car.LANE
	car.lane = l
	car.s = s
	car.speed = l.limit * 0.7
	car.turn = _turn_of(car, l)
	var rank := 0
	while rank < l.cars.size() and l.cars[rank].s > s:
		rank += 1
	l.cars.insert(rank, car)
	car.st.face(l.heading(s))
	_place(car)
	cars.append(car)
	game.add(car)
	car.folk = CarDB.company(car.eid, car.st.model)


func _park_near(at: Vector3) -> void:
	var c := Vector2i(floori(at.x / 64.0), floori(at.z / 64.0))
	for dx in range(-3, 4):
		for dz in range(-3, 4):
			var q := c + Vector2i(dx, dz)
			var spots := graph.parking_in(q)
			for k in spots.size():
				var place: Vector3 = spots[k][0]
				if place.distance_squared_to(at) > PARKED_NEAR * PARKED_NEAR:
					continue
				var key := Vector3i(q.x, q.y, k)
				if _spot_taken.has(key) or game.car_near(place, 1.5) != null: # or somebody has left theirs there
					continue
				var h: int = spots[k][2]
				var car := Car.new()
				car.st.model = CarDB.parked(h >> 8)
				car.paint = (h >> 16) % CarDB.PAINTS.size()
				CarMotor.put(car.st, graph.plan, place, spots[k][1])
				car.pos = car.st.pos
				car.yaw = car.st.yaw
				car.spot = key
				car.parked = true
				car.left_at = game.tick
				_spot_taken[key] = car
				game.loose.append(car)
				game.add(car)


## Called for every car that is taken off the island.
func forget(car: Car) -> void:
	if car.lane != null:
		car.lane.cars.erase(car)
	_give_all_back(car)
	if car.berth >= 0:
		game.harbors.forget(car)
	elif car.parked:
		_spot_taken.erase(car.spot)
