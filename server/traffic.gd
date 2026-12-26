class_name Traffic
extends RefCounted
## Cars that go about their business. They run along lanes instead of being
## simulated, 20 times a second, which costs a few microseconds each. One that is
## hit hard or stolen becomes an ordinary car from then on.

const LENGTH := 5.2
const GAP := 3.0
const PULL := 2.6
const BRAKE := 7.0
const PER_PLAYER := 20
const MOST := 220
const PARKED_NEAR := 150.0

var game: GameServer
var graph: RoadGraph
var cars: Array[Car] = []
var _spot_taken := {} ## parking space -> the car from it, or the tick it may be filled again
var _spot_cells := {}
var _rng := RandomNumberGenerator.new()


func _init(p_game: GameServer) -> void:
	game = p_game
	graph = game.graph
	_rng.randomize()
	for k in game.plan.park_pos.size():
		var p := game.plan.park_pos[k]
		var c := Vector2i(floori(p.x / 64.0), floori(p.z / 64.0))
		if not _spot_cells.has(c):
			_spot_cells[c] = PackedInt32Array()
		_spot_cells[c].append(k)


func step(dt: float) -> void:
	for car in cars:
		_step_car(car, dt)
	for k in range(cars.size() - 1, -1, -1):
		if cars[k].mode != Car.LANE or cars[k].gone:
			cars.remove_at(k)


func _step_car(car: Car, dt: float) -> void:
	var l := car.lane
	var want := l.limit
	var left := l.length - car.s
	var rank := l.cars.find(car)
	# Keep a distance to the next one, in this lane or behind the crossing.
	if rank > 0:
		want = minf(want, _safe(l.cars[rank - 1].s - car.s - LENGTH - GAP))
	elif car.turn != null and not car.turn.cars.is_empty():
		var o: Car = car.turn.cars[car.turn.cars.size() - 1]
		want = minf(want, _safe(left + o.s - LENGTH - GAP))
	elif l.turn >= 0 and not l.next[0].cars.is_empty():
		var o: Car = l.next[0].cars[l.next[0].cars.size() - 1]
		want = minf(want, _safe(left + o.s - LENGTH - GAP))
	if l.turn < 0 and car.turn != null:
		want = minf(want, sqrt(car.turn.limit * car.turn.limit + 2.0 * 3.2 * left))
		if left < 45.0 and not _may_go(car, left):
			want = minf(want, _safe(left - 0.8))
	var ahead := game.something_ahead(car, 7.0 + car.speed * 1.1)
	if ahead < 1e8:
		want = minf(want, _safe(ahead - 4.4))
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
			car.turn = to.next[_rng.randi() % to.next.size()] if not to.next.is_empty() else null
		l = to
	_place(car)


func _place(car: Car) -> void:
	var yaw := car.lane.heading(car.s)
	car.st.pos = car.lane.place(car.s)
	car.st.steer = clampf(-angle_difference(car.st.yaw, yaw) * 4.0, -1.0, 1.0)
	car.st.yaw = yaw
	car.st.vel = Vector3(-sin(yaw), 0.0, -cos(yaw)) * car.speed
	car.pos = car.st.pos
	car.yaw = yaw


static func _safe(gap: float) -> float:
	return sqrt(2.0 * 3.4 * maxf(gap, 0.0))


## Whether the crossing ahead can be entered: by its light, by who is on it, and
## only if there is room behind it.
func _may_go(car: Car, left: float) -> bool:
	var node := car.lane.to_node
	if graph.has_light(node):
		var light := RoadGraph.light(node, car.lane.axis, game.tick)
		if light == 2 or light == 1 and left > car.speed * 0.9:
			return false
	if left > 7.0:
		return true
	var out: RoadGraph.Lane = car.turn.next[0]
	if not out.cars.is_empty() and out.cars[out.cars.size() - 1].s < LENGTH + 2.0:
		return false
	for w: RoadGraph.Lane in graph.at_node[node]:
		if w.cars.is_empty() or w == car.turn:
			continue
		if w.axis != car.turn.axis or w.next[0] == out:
			return false
		if w.dir != car.turn.dir and (w.turn == 2) != (car.turn.turn == 2):
			return false
	return true


## It is an ordinary car from now on.
func let_go(car: Car) -> void:
	if car.mode != Car.LANE:
		return
	car.lane.cars.erase(car)
	car.mode = Car.LOOSE
	car.horn = false
	car.left_at = game.tick


# ------------------------------------------------------------ how many there are

## Four times a second: fill up what is around players, clear what is far from all.
func populate() -> void:
	for car in cars:
		if game.nearest_player(car.pos) > NetConfig.SEE_CARS + 30.0:
			game.remove(car)
	for p: ServerPlayer in game.players.values():
		var around := 0
		for car in cars:
			if car.pos.distance_squared_to(p.body.pos) < 62500.0:
				around += 1
		for tries in 5:
			if around >= PER_PLAYER or cars.size() >= MOST:
				break
			var fresh := p.near.is_empty() # they have only just come: fill the street at once
			var a := _rng.randf() * TAU
			var r := _rng.randf_range(45.0 if fresh else 130.0, 215.0)
			var at := p.body.pos + Vector3(cos(a) * r, 0, sin(a) * r)
			var near := graph.near(at)
			if near.is_empty():
				continue
			var l: RoadGraph.Lane = near[_rng.randi() % near.size()]
			if l.next.is_empty():
				continue
			var s := _rng.randf_range(4.0, l.length * 0.7)
			if game.nearest_player(l.place(s)) < (30.0 if fresh else 110.0) or not _room(l, s):
				continue
			_spawn(l, s)
			around += 1
		_park_near(p.body.pos)


func _room(l: RoadGraph.Lane, s: float) -> bool:
	for c: Car in l.cars:
		if absf(c.s - s) < LENGTH + 7.0:
			return false
	return true


func _spawn(l: RoadGraph.Lane, s: float) -> Car:
	var car := Car.new()
	car.st.model = CarDB.common(_rng.randi() & 0xFFFF)
	car.paint = _rng.randi() % CarDB.PAINTS.size()
	car.driver_look = _rng.randi() & 0xFFFF
	car.mode = Car.LANE
	car.lane = l
	car.s = s
	car.speed = l.limit * 0.7
	car.turn = l.next[_rng.randi() % l.next.size()]
	var rank := 0
	while rank < l.cars.size() and l.cars[rank].s > s:
		rank += 1
	l.cars.insert(rank, car)
	car.st.yaw = l.heading(s)
	_place(car)
	cars.append(car)
	game.add(car)
	return car


func _park_near(at: Vector3) -> void:
	var c := Vector2i(floori(at.x / 64.0), floori(at.z / 64.0))
	for dx in range(-3, 4):
		for dz in range(-3, 4):
			for k: int in _spot_cells.get(c + Vector2i(dx, dz), PackedInt32Array()):
				if _spot_taken.has(k) or game.plan.park_pos[k].distance_squared_to(at) > PARKED_NEAR * PARKED_NEAR:
					continue
				var h := hash(k * 31 + game.plan.city_seed)
				var car := Car.new()
				car.st.model = CarDB.common(h)
				car.paint = (h >> 8) % CarDB.PAINTS.size()
				car.st.pos = game.plan.park_pos[k]
				car.st.yaw = game.plan.park_yaw[k]
				car.pos = car.st.pos
				car.yaw = car.st.yaw
				car.spot = k
				car.left_at = game.tick
				_spot_taken[k] = car
				game.loose.append(car)
				game.add(car)


## Called for every car that is taken out of the city.
func forget(car: Car) -> void:
	if car.lane != null:
		car.lane.cars.erase(car)
	if car.spot >= 0:
		_spot_taken.erase(car.spot)
