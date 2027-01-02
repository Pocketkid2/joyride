class_name Guide
extends RefCounted
## Knows the way: to the place one has marked on the map, and to where the cargo has
## to go. The maps draw the lines, and the next bend is shown over the small one.
##
## On the ground that is the way by road. In a plane it is a straight line, and on a boat
## the way over water, see SeaWay.

enum { ROAD, AIR, SEA }
const THERE: Array[float] = [24.0, 150.0, 40.0] ## metres to the mark at which it has done its work
const EVERY := 0.7 ## seconds; one of the two ways is looked for again
const BEND := 0.55 ## a change of heading less than this is just the road


## The roads to a place as one line.
class Way:
	var line := PackedVector2Array()
	var bends := PackedVector2Array() ## where in the line one has to turn, and how far round: more than 0 to the right

	## From place to place without a road.
	static func over(points: PackedVector2Array) -> Way:
		var out := Way.new()
		out.line = points
		return out

	func length(from := 0) -> float:
		var sum := 0.0
		for k in range(from, line.size() - 1):
			sum += line[k].distance_to(line[k + 1])
		return sum

	## The next bend for somebody at `at`: [metres to it, how far round], or nothing.
	func next_bend(at: Vector2) -> Array:
		if line.size() < 2:
			return []
		var here := Guide.nearest(line, at, 60)
		for b in bends:
			if int(b.x) > here:
				var sum := at.distance_to(line[here + 1])
				for k in range(here + 1, int(b.x)):
					sum += line[k].distance_to(line[k + 1])
				return [sum, b.y]
		return []


var graph: RoadGraph
var marked := false
var mark := Vector3.ZERO
var after := 0 ## the number of the player it goes after: then the mark is wherever they are
var to_mark := Way.new()
var to_job := Way.new()
var how := ROAD ## what it was last asked for
var _search: SeaWay.Search
var _search_job := false ## for the cargo, and not for the mark
var _due := 0.0
var _turn := 0


func _init(p_graph: RoadGraph) -> void:
	graph = p_graph


func set_mark(x: float, z: float) -> void:
	after = 0
	marked = true
	mark = Vector3(x, graph.plan.ground(x, z, 1e6).x, z)
	_due = 0.0
	_turn = 0


## The mark goes along with a player. Somebody else has to say where that is, see `moved`.
func go_after(eid: int, at: Vector3) -> void:
	set_mark(at.x, at.z)
	after = eid


func moved(at: Vector3) -> void:
	mark = at


func clear_mark() -> void:
	marked = false
	after = 0
	to_mark = Way.new()


## `yaw` is INF for somebody on foot, who may go either way. True when the mark has
## just been reached.
func follow(at: Vector3, yaw: float, has_job: bool, goal: Vector3, delta: float, by := ROAD) -> bool:
	if by != how: # what helped on the road does not on the water
		how = by
		_due = 0.0
		to_mark = Way.new()
		to_job = Way.new()
	var here := Vector2(at.x, at.z)
	if marked and after == 0 and (here.distance_to(Vector2(mark.x, mark.z)) < THERE[how] or how == SEA and to_mark.line.size() > 1 and here.distance_to(to_mark.line[-1]) < THERE[how]):
		clear_mark()
		return true
	if not has_job and not to_job.line.is_empty():
		to_job = Way.new()
	if how == AIR:
		if marked:
			to_mark = Way.over([here, Vector2(mark.x, mark.z)])
		if has_job:
			to_job = Way.over([here, Vector2(goal.x, goal.z)])
		return false
	if how == SEA:
		_sail(here, has_job, Vector2(goal.x, goal.z), delta)
		return false
	_due -= delta
	if _due > 0.0:
		return false
	_due = EVERY
	_turn = 1 - _turn
	if _turn == 1 and marked or not has_job and marked:
		to_mark = find(graph, at, yaw, mark)
	elif has_job:
		to_job = find(graph, at, yaw, goal)
	return false


## Over water one looks for the way on another thread, for one of the two at a time. In between
## what is behind the boat is taken off the line.
func _sail(here: Vector2, has_job: bool, goal: Vector2, delta: float) -> void:
	for way: Way in [to_mark, to_job]:
		while way.line.size() > 2 and here.distance_to(way.line[1]) < 25.0:
			way.line.remove_at(1)
		if way.line.size() > 1:
			way.line[0] = here
	if _search != null and _search.done():
		_search.finish()
		if _search_job and has_job:
			to_job = Way.over(_search.line)
		elif not _search_job and marked:
			to_mark = Way.over(_search.line)
		_search = null
	_due -= delta
	if _due > 0.0 or _search != null or not marked and not has_job:
		return
	_due = EVERY * 2.0
	_search_job = has_job and (not marked or not _search_job)
	_search = SeaWay.search(graph.plan, here, goal if _search_job else Vector2(mark.x, mark.z))


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _search != null:
		_search.finish()


## From beside `at` to beside `goal`.
static func find(roads: RoadGraph, at: Vector3, yaw: float, goal: Vector3) -> Way:
	var out := Way.new()
	var isl := roads.plan
	var steps := roads.way(at, yaw, goal)
	for k in steps.size():
		var e := steps[k] >> 1
		var line := PackedVector2Array()
		for p in range(isl.edge_first[e], isl.edge_first[e + 1]):
			line.append(Vector2(isl.pt_x[p], isl.pt_z[p]))
		if steps[k] & 1:
			line.reverse()
		if k == 0:
			line = line.slice(nearest(line, Vector2(at.x, at.z)))
		if k == steps.size() - 1:
			line = line.slice(0, nearest(line, Vector2(goal.x, goal.z)) + 1)
		if k > 0:
			var n := roads.node_to(steps[k - 1])
			if roads.ways_at(n) > 2 and steps[k - 1] >> 1 != e:
				var round_by := (-roads.leaves(n, steps[k - 1] >> 1)).angle_to(roads.leaves(n, e))
				if absf(round_by) > BEND:
					out.bends.append(Vector2(out.line.size(), round_by))
		out.line.append_array(line)
	return out


## Which way that is on a compass, 1 to 360.
static func degrees(way: Vector2) -> int:
	return wrapi(roundi(rad_to_deg(atan2(way.x, -way.y))), 1, 361)


## The point of a line that is nearest, out of the first so many.
static func nearest(line: PackedVector2Array, to: Vector2, among := 1 << 30) -> int:
	var best := 0
	for k in mini(line.size(), among):
		if line[k].distance_squared_to(to) < line[best].distance_squared_to(to):
			best = k
	return best
