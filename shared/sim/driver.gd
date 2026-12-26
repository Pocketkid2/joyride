class_name Driver
extends RefCounted
## Drives a car along the streets to a place, by pressing the same pedals a player
## has. Used by the police and by the self-playing test client.

var graph: RoadGraph
var goal := Vector3.ZERO
var hurry := 1.0 ## times the speed that is sensible
## How far ahead something is in the way, for the caller to say. It is gone round.
var blocked := 1e9
var _dodge := 0.0
var _path := PackedInt32Array()
var _path_goal := -1
var _last_leg := false ## past the last crossing: straight there
var _leg_goal := Vector3.ZERO
var _stuck := 0.0
var _back := 0.0
var _back_turn := 0
var _tries := 0
var _aim := Vector3.ZERO


func _init(p_graph: RoadGraph) -> void:
	graph = p_graph


## The nearest of some cars that is in the way of this one.
static func in_the_way(car: CarState, others: Array[CarState]) -> float:
	var fwd := car.forward()
	var best := 1e9
	for o in others:
		var d := o.pos - car.pos
		var along := d.x * fwd.x + d.z * fwd.z
		if along > 1.0 and along < best and absf(d.x * fwd.z - d.z * fwd.x) < 2.0 and absf(d.y) < 3.0:
			best = along
	return best


## Go again from where the car is now.
func forget() -> void:
	_path = PackedInt32Array()
	_path_goal = -1


func drive(car: CarState, dt: float) -> InputCmd:
	var cmd := InputCmd.new()
	var speed := car.vel.length()
	if _back > 0.0:
		_back -= dt
		cmd.move_y = -120
		cmd.move_x = _back_turn
		return cmd
	var to_goal := car.pos.distance_to(goal)
	_stuck = _stuck + dt if speed < 0.8 and to_goal > 9.0 else 0.0
	if _stuck > 1.6:
		# Back, with the nose coming round to where one wants to go. Longer each time.
		var there := _aim - car.pos
		_back_turn = 110 if angle_difference(car.yaw, atan2(-there.x, -there.z)) > 0.0 else -110
		_stuck = 0.0
		_back = 1.2 + _tries * 0.7
		_tries = (_tries + 1) % 4
		forget()
	var aim := goal
	var corner := 1e9 ## how far off the next bend is
	if _last_leg and (to_goal > 140.0 or goal.distance_to(_leg_goal) > 25.0):
		_last_leg = false
	if not _last_leg and (to_goal > 45.0 or not graph.plan.clear(car.pos + Vector3(0, 0.9, 0), goal + Vector3(0, 0.9, 0))):
		var target := graph.closest_node(goal)
		if target != _path_goal or _path.is_empty():
			_path_goal = target
			_path = graph.route(_first_node(car), target)
		aim = _follow(car, speed)
		if not _path.is_empty():
			corner = car.pos.distance_to(graph.node_pos(_path[0]))
			if _path.size() == 1 and corner < 17.0:
				_last_leg = true
				_leg_goal = goal
			if _path.size() > 1:
				var a := graph.node_pos(_path[0])
				var bend := (a - car.pos).normalized().dot((graph.node_pos(_path[1]) - a).normalized())
				if bend > 0.8:
					corner = 1e9
	_dodge = move_toward(_dodge, 3.4 if blocked < 8.0 + speed * 0.9 else 0.0, dt * 5.0)
	if _dodge > 0.0:
		var ahead := (aim - car.pos).normalized()
		aim += Vector3(ahead.z, 0.0, -ahead.x) * _dodge # to the left
	_aim = aim
	if speed > 12.0:
		_tries = 0
	var d := aim - car.pos
	var off := angle_difference(car.yaw, atan2(-d.x, -d.z))
	cmd.move_x = clampi(int(-off * 190.0), -127, 127)
	var want := 24.0 * hurry
	want = minf(want, sqrt(maxf(corner - 9.0, 0.0) * 2.0 * 7.0) + 8.5 * hurry)
	want *= clampf(1.25 - absf(off) * 1.1, 0.3, 1.0)
	want = minf(want, 3.0 + maxf(blocked - 5.0, 0.0) * 1.1)
	if to_goal < 30.0:
		want = minf(want, 3.0 + to_goal * 0.55)
	if absf(off) > 2.3 and speed < 5.0:
		cmd.move_y = -90
		cmd.move_x = -cmd.move_x
	else:
		cmd.move_y = clampi(int((want - speed) * 45.0), -127, 127)
	cmd.quantize()
	return cmd


func _first_node(car: CarState) -> int:
	var l := graph.closest_lane(car.pos)
	if l == null:
		return graph.closest_node(car.pos)
	var ahead := l.pts[l.pts.size() - 1] - car.pos
	return l.to_node if ahead.dot(car.forward()) >= 0.0 else l.from_node


## A point ahead on the right-hand side of the street that leads on.
func _follow(car: CarState, speed: float) -> Vector3:
	while _path.size() > 1:
		var to := graph.node_pos(_path[0]) - car.pos
		# Reached, or just missed, in which case one would circle it for ever.
		if to.length() > 9.0 + speed * 0.35 and (to.length() > 19.0 or to.dot(car.forward()) > 0.0):
			break
		_path.remove_at(0)
	if _path.is_empty():
		return goal
	var node := graph.node_pos(_path[0])
	var l := graph.closest_lane(car.pos)
	if l != null:
		var lane := l
		if l.from_node == _path[0]: # on the wrong side of the right street
			lane = graph.between(l.to_node, l.from_node)
		elif l.to_node != _path[0]:
			lane = null
		if lane != null:
			var best := 0
			var least := 1e9
			for k in lane.pts.size():
				var q := lane.pts[k].distance_squared_to(car.pos)
				if q < least:
					least = q
					best = k
			var k := best + int((7.0 + speed * 0.5) / lane.step)
			if k < lane.pts.size():
				return lane.pts[k]
			if _path.size() > 1:
				var on := graph.between(_path[0], _path[1])
				if on != null:
					return on.pts[mini(1, on.pts.size() - 1)]
	return node
