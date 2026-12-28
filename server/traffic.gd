class_name Traffic
extends RefCounted
## Cars that go about their business. They run along lanes instead of being
## simulated, 20 times a second, which costs a few microseconds each. One that is
## hit hard or stolen becomes an ordinary car from then on.

const GAP := 2.6
const PULL := 2.6
const BRAKE := 8.0
const LEAN := 3.6 ## m/s² sideways they are willing to feel in a bend
const PER_PLAYER := 40
const MOST := 400
const PARKED_NEAR := 170.0
const AROUND := 300.0 ## so many cars there are this near
const FURTHER := 24 ## and so many more beyond that, up to here: that is where they come from
const BEYOND := 455.0
## How many cars there should be on each 64 m of road, by class.
const OFTEN: Array[float] = [0.75, 0.0, 0.85, 0.42, 0.13, 0.2, 0.0, 0.0]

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
	# Keep a distance to the next one, in this lane or behind the crossing.
	if rank > 0:
		var o: Car = l.cars[rank - 1]
		want = minf(want, _safe(o.s - car.s - _half(o) - _half(car) - GAP, o.speed))
	elif l.turn < 0 and car.turn != null and not car.turn.cars.is_empty(): # on its way across it would find itself
		var o: Car = car.turn.cars[car.turn.cars.size() - 1]
		want = minf(want, _safe(left + o.s - _half(o) - _half(car) - GAP, o.speed))
	else:
		var out: RoadGraph.Lane = l.next[0] if l.turn >= 0 else (car.turn.next[0] if car.turn != null and left < 60.0 else null)
		if out != null and not out.cars.is_empty():
			var o: Car = out.cars[out.cars.size() - 1]
			want = minf(want, _safe(left + (car.turn.length if l.turn < 0 else 0.0) + o.s - _half(o) - _half(car) - GAP, o.speed))
	if l.turn < 0 and car.turn != null:
		want = minf(want, sqrt(car.turn.limit * car.turn.limit + 2.0 * 3.2 * left))
		if left < 12.0 + car.speed * 2.6 and not _may_go(car, left):
			want = minf(want, _safe(left - 0.6, 0.0))
			car.held += dt
		else:
			car.held = 0.0
	if car.halts.is_valid():
		want = minf(want, car.halts.call(car))
	var ahead := game.something_ahead(car, 7.0 + car.speed * 1.6)
	if ahead < 1e8:
		want = minf(want, _safe(ahead - _half(car) - 2.0, 0.0))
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
		if to.turn < 0:
			car.turn = _turn_of(car, to)
	_place(car)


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
		for tries in 3: # nobody turns back or into a track if there is another way
			var w := on[_rng.randi() % on.size()]
			var cls := graph.plan.edge_cls[w.next[0].edge]
			if w.turn != 3 and cls != Island.TRACK and (cls != Island.LANE or _rng.randf() < 0.5):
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


## Whether the crossing ahead can be entered: by its light, by who is on it or about
## to be, and only if there is room behind it.
func _may_go(car: Car, left: float) -> bool:
	var node := car.lane.to_node
	if graph.has_light(node):
		var light := RoadGraph.light(node, car.lane.phase, game.tick)
		if light == 2 or light == 1 and left > car.speed * 0.9:
			return false
	var way := car.turn
	if left < 9.0:
		var out: RoadGraph.Lane = way.next[0]
		if not out.cars.is_empty():
			var last: Car = out.cars[out.cars.size() - 1]
			if last.s < _half(last) + _half(car) * 2.0 + 1.0 and last.speed < 3.0:
				return false
	if left > maxf(7.0, car.speed * car.speed / 9.0):
		return true
	for w in way.foes:
		if not w.cars.is_empty() and (w.source.edge != car.lane.edge or w.next[0] == way.next[0]):
			return false
		if way.gives_way and car.held < 14.0 and not w.gives_way and not w.source.cars.is_empty():
			var first: Car = w.source.cars[0]
			if first.turn == w and first.speed > 1.5 and w.source.length - first.s < first.speed * 3.2 + 4.0:
				if not graph.has_light(node) or RoadGraph.light(node, w.source.phase, game.tick) == 0:
					return false
	return true


## It is an ordinary car from now on.
func let_go(car: Car) -> void:
	if car.mode != Car.LANE:
		return
	car.lane.cars.erase(car)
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
		if wanted <= 0 or cars.size() >= MOST:
			break
		var e := pick(roads, _rng)
		if e < 0:
			break
		var lanes := graph.lanes_of(e)
		var l := lanes[_rng.randi() % lanes.size()]
		if graph.next_of(l).is_empty():
			continue
		var s := _rng.randf_range(4.0, l.length * 0.85)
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
	car.driver_look = _rng.randi() & 0xFFFF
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
	if car.berth >= 0:
		game.harbors.forget(car)
	elif car.parked:
		_spot_taken.erase(car.spot)
