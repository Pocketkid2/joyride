class_name WayRound
extends RefCounted
## How somebody on foot gets past the vehicles that stand in their way: along the shortest line
## from corner to corner. Everybody the server moves has one of these. What drives does not
## count here, see GameServer._mow for what that does to people.

const LOOKS := 11.0 ## metres ahead that they mind what stands there
const EVERY := 15 ## ticks until they look again
const STANDS := 9.0 ## (m/s)² up to which something stands, or nearly so
const MINDS := 600 ## ticks that they still know about what they do not see any more

var _by := Vector3.INF ## the corner they are on their way to
var _at := 0 ## and the tick at which they look again
var _seen := {} ## the tick at which they last saw each of the cars there, by its number


## Where to walk next in order to get to `to`. `but` is a car they want to get to itself.
func next(game: GameServer, who: Person, to: Vector3, but: Car = null) -> Vector3:
	if game.tick < _at and _by.is_finite() and Job.flat(who.pos, _by) > 0.35:
		return _by
	_at = game.tick + EVERY
	_by = Vector3.INF
	var here := Vector2(who.pos.x, who.pos.z)
	var there := Vector2(to.x, to.z)
	var boxes := _all_known(game, who.pos, but)
	if not boxes.any(func(b: Array) -> bool: return through(b, here, there, 0.4)):
		return to
	# The shortest way from corner to corner until there is nothing more between.
	var points: Array[Vector2] = [here]
	for b in boxes:
		for k in 4:
			var c: Vector2 = b[0] + b[1] * (b[3].x + 0.6) * (1 if k & 1 else -1) + b[2] * (b[3].y + 0.6) * (1 if k & 2 else -1)
			if not boxes.any(func(o: Array) -> bool: return through(o, c, c, 0.35)) and game.plan.push_out(c.x, c.y, 0.34, who.pos.y + 0.5, who.pos.y + 1.7).distance_to(c) < 0.05:
				points.append(c)
	var far := PackedFloat32Array()
	far.resize(points.size())
	far.fill(1e9)
	far[0] = 0.0
	var first := PackedInt32Array() # the corner one goes to first on the way to that one
	first.resize(points.size())
	var done := {}
	for turns in mini(points.size(), 16):
		var at := -1
		for k in points.size():
			if not done.has(k) and far[k] < 1e8 and (at < 0 or far[k] + points[k].distance_to(there) < far[at] + points[at].distance_to(there)):
				at = k
		if at < 0:
			break
		done[at] = true
		var room := 0.2 if at == 0 else 0.35
		if at > 0 and not boxes.any(func(o: Array) -> bool: return through(o, points[at], there, room)):
			_by = Vector3(points[first[at]].x, who.pos.y, points[first[at]].y)
			return _by
		for k in range(1, points.size()):
			var on := far[at] + points[at].distance_to(points[k])
			if not done.has(k) and on < far[k] and not boxes.any(func(o: Array) -> bool: return through(o, points[at], points[k], room)):
				far[k] = on
				first[k] = first[at] if at > 0 else k
	return to


## What they see standing there, and what they have seen on the way. If they forgot that, they
## could walk to and fro between two ways for ever: on either of them they would see what is in
## their way there, and not any more what made them turn round on the other.
func _all_known(game: GameServer, at: Vector3, but: Car) -> Array[Array]:
	for car in _near(game, at):
		_seen[car.eid] = game.tick
	var boxes: Array[Array] = []
	for eid: int in _seen.keys():
		var car: Car = game.ents.get(eid)
		if car == null or game.tick - _seen[eid] > MINDS or not _in_way(car, at):
			_seen.erase(eid)
		elif car != but:
			boxes.append(_box(car))
	return boxes


## What stands around there, each as a box: its middle, the way to its right, the way ahead,
## and how far it reaches those two ways.
static func boxes_near(game: GameServer, at: Vector3, but: Car = null) -> Array[Array]:
	var boxes: Array[Array] = []
	for car in _near(game, at):
		if car != but:
			boxes.append(_box(car))
	return boxes


static func _near(game: GameServer, at: Vector3) -> Array[Car]:
	return game.cars_around(at).filter(func(car: Car) -> bool: return _in_way(car, at) and Job.flat(car.pos, at) <= LOOKS + maxf(CarDB.HALF_LONG[car.st.model] - 3.0, 0.0))


## It stands, and on the ground that they walk on.
static func _in_way(car: Car, at: Vector3) -> bool:
	return car.st.vel.length_squared() < STANDS and absf(CarMotor.foot(car.st).y - at.y) <= 1.6


static func _box(car: Car) -> Array:
	var m := car.st.model
	var fwd := car.st.forward()
	var ahead := Vector2(fwd.x, fwd.z).normalized()
	var half := Vector2(CarMotor.half_wide(car.st), CarDB.HALF_LONG[m])
	if CarDB.is_craft(m): # one can walk below the wings
		half = Vector2.ZERO
		for ring in CarMotor.rings(m):
			half = half.max(Vector2(absf(ring.y) + ring.z, absf(ring.x) + ring.z))
	return [Vector2(car.st.pos.x, car.st.pos.z), Vector2(-ahead.y, ahead.x), ahead, half]


## Whether the straight line from one place to the other leads through that box, made so
## much larger on all sides.
static func through(box: Array, from: Vector2, to: Vector2, more: float) -> bool:
	var half: Vector2 = box[3] + Vector2.ONE * more
	var a := Vector2((from - box[0]).dot(box[1]), (from - box[0]).dot(box[2]))
	var b := Vector2((to - box[0]).dot(box[1]), (to - box[0]).dot(box[2]))
	var enters := 0.0
	var leaves := 1.0
	for k in 2:
		var d := b[k] - a[k]
		if absf(d) < 0.001:
			if absf(a[k]) > half[k]:
				return false
			continue
		var s := (-half[k] - a[k]) / d
		var t := (half[k] - a[k]) / d
		enters = maxf(enters, minf(s, t))
		leaves = minf(leaves, maxf(s, t))
	return enters < leaves


## Nobody stands in a car. Whoever does all the same is next to it after this.
static func keep_out(game: GameServer, who: Person) -> void:
	for car in game.cars_around(who.pos):
		if car.st.vel.length_squared() < STANDS:
			CarMotor.keep_out(who.st, car.st)
