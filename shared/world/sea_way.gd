class_name SeaWay
extends RefCounted
## Finds the way over water, for the navigation on a boat: round capes and piers, up the
## canal, and to where one can land if the goal lies inland. The water is kept as squares of
## all sizes, see tools/world/waters.gd. The first search has to join them up, and a search
## round half the island takes a moment as well, so all of it is done on another thread.

const SIZE := 1280
const STEP := 8.0
const OFF := [28.0, 10.0] ## metres it likes to stay away from land, and does where there is little room

static var _lock := Mutex.new()
static var _net: AStar2D
static var _free := PackedByteArray()
static var _at := {} ## column, row and size of a square -> its number


## The answer to one question: `line` once `done`.
class Search:
	var line := PackedVector2Array()
	var task := -1

	func done() -> bool:
		return task >= 0 and WorkerThreadPool.is_task_completed(task)

	func finish() -> void:
		if task >= 0:
			WorkerThreadPool.wait_for_task_completion(task)
			task = -1


static func search(plan: Island, from: Vector2, to: Vector2) -> Search:
	var s := Search.new()
	s.task = WorkerThreadPool.add_task(func() -> void: s.line = find(plan, from, to))
	return s


## From `from` to the water that is nearest to `to`, or nothing if there is none.
static func find(plan: Island, from: Vector2, to: Vector2) -> PackedVector2Array:
	_lock.lock()
	if _net == null:
		_join(plan.sea)
	_lock.unlock()
	var a := _nearest(plan.sea, from)
	var b := _nearest(plan.sea, to)
	if a < 0 or b < 0:
		return PackedVector2Array()
	var steps := _net.get_id_path(a, b)
	var line := PackedVector2Array([from])
	var start := _into(plan.sea[a], from)
	if start.distance_to(from) > 1.0:
		line.append(start)
	for k in steps.size() - 1: # from the middle of one side to the middle of the next
		line.append(_side(plan.sea[steps[k]], plan.sea[steps[k + 1]]))
	line.append(_into(plan.sea[b], to))
	return _pull(line)


static func _square(n: int) -> Rect2:
	var side := (1 << (n >> 22)) * STEP
	return Rect2((n & 2047) * STEP - Island.HALF, (n >> 11 & 2047) * STEP - Island.HALF, side, side)


static func _into(n: int, p: Vector2) -> Vector2:
	var r := _square(n).grow(-STEP * 0.4)
	return p.clamp(r.position, r.end)


static func _side(a: int, b: int) -> Vector2:
	var both := _square(a).intersection(_square(b).grow(0.01))
	return both.get_center()


static func _nearest(sea: PackedInt32Array, p: Vector2) -> int:
	var best := -1
	var least := INF
	for k in sea.size():
		var off := _into(sea[k], p).distance_squared_to(p)
		if off < least:
			least = off
			best = k
	return best


static func _join(sea: PackedInt32Array) -> void:
	_free.resize(SIZE * SIZE)
	_at.clear()
	var net := AStar2D.new()
	net.reserve_space(maxi(sea.size(), 1))
	for k in sea.size():
		var i := sea[k] & 2047
		var j := sea[k] >> 11 & 2047
		var twice := sea[k] >> 22
		_at[Vector3i(i >> twice, j >> twice, twice)] = k
		# Where they are small there is land close by, and one does not go there without need.
		net.add_point(k, _square(sea[k]).get_center(), [2.6, 1.8, 1.3, 1.1][mini(twice, 3)])
		for y in range(j, j + (1 << twice)):
			for x in range(y * SIZE + i, y * SIZE + i + (1 << twice)):
				_free[x] = 1
	for k in sea.size():
		var i := sea[k] & 2047
		var j := sea[k] >> 11 & 2047
		var side := 1 << (sea[k] >> 22)
		for way in 2: # those to the right of it, and those below
			var along := 0
			while along < side:
				var other := _over(i + side, j + along) if way == 0 else _over(i + along, j + side)
				if other >= 0:
					net.connect_points(k, other)
					var there := (sea[other] >> 11 & 2047) - j if way == 0 else (sea[other] & 2047) - i
					along = there + (1 << (sea[other] >> 22))
				else:
					along += 1
	_net = net


## The square over one of the small ones, or -1.
static func _over(i: int, j: int) -> int:
	if i >= SIZE or j >= SIZE or _free[j * SIZE + i] == 0:
		return -1
	for twice in 7:
		var k: int = _at.get(Vector3i(i >> twice, j >> twice, twice), -1)
		if k >= 0:
			return k
	return -1


## As few turns as it takes.
static func _pull(line: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array([line[0]])
	var k := 0
	while k < line.size() - 1:
		var next := k + 1
		for off: float in OFF:
			for far in range(line.size() - 1, k + 1, -1):
				if _clear(line[k], line[far], off):
					next = far
					break
			if next > k + 1:
				break
		out.append(line[next])
		k = next
	return out


## Whether one can go straight from one to the other with so much room on either side. Close
## to its ends less will do: there are docks.
static func _clear(a: Vector2, b: Vector2, off: float) -> bool:
	var long := a.distance_to(b)
	var n := ceili(long / STEP)
	var way := (b - a) / maxf(long, 0.01)
	var side := way.orthogonal() * off
	for k in n + 1:
		var s := minf(k * STEP, long)
		var p := a + way * s
		if not wet(p) or minf(s, long - s) > off * 1.5 and not (wet(p + side) and wet(p - side)):
			return false
	return true


static func wet(p: Vector2) -> bool:
	var i := int((p.x + Island.HALF) / STEP)
	var j := int((p.y + Island.HALF) / STEP)
	return i >= 0 and j >= 0 and i < SIZE and j < SIZE and _free[j * SIZE + i] == 1


static func forget() -> void:
	_net = null
	_at.clear()
	_free.clear()
