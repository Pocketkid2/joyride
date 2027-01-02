class_name Driver
extends RefCounted
## Drives a car along the roads to a place, by pressing the same pedals a player
## has. Used by the police and by the self-playing test client.

const SLOW := 6.0 ## m/s² it counts on when it brakes for a bend

var graph: RoadGraph
var goal := Vector3.ZERO
var hurry := 1.0 ## times the speed that is sensible
## How far ahead something is in the way, for the caller to say. It is gone round.
var blocked := 1e9
var pace := 1.45 ## times the speed limit that it drives at, if the bends allow it
## Somebody who is in no hurry waits behind what is in the way, and does not go round it.
var patient := false
var keeps := false ## they also stay on the road until they are right beside the place, and do not cut across to it
var lead := 0.0 ## how fast that goes the same way, for the patient
var halt := 1e9 ## how far it is to where they have to stop, as at a red light
var _dodge := 0.0
var _way := PackedInt32Array() ## see RoadGraph.way
var _at := 0 ## which step of it one is on
var _s := 0.0 ## and how far along that
var _end := 0.0 ## where on the last one the goal is
var _planned_for := Vector3.INF
var _wait := 0.0 ## until it may look for another way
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


## Takes this way, which somebody else has found, to where it ends.
func take(steps: PackedInt32Array, car: CarState) -> void:
	var l := graph.lane_of(steps[steps.size() - 1])
	goal = l.pts[l.pts.size() - 1]
	_planned_for = goal
	_end = l.length
	if _way.is_empty() or _at >= steps.size() or _way[_at] != steps[_at]:
		_at = 0
		_s = graph.lane_s(graph.lane_of(steps[0]), graph.road_near(car.pos)[1])
	_way = steps


## The step one is on and how far along it, and all the steps there are.
func step_at() -> int:
	return _at


func along() -> float:
	return _s


func steps() -> PackedInt32Array:
	return _way


## As far as the road goes on the way there.
func at_end() -> bool:
	return not _way.is_empty() and _at == _way.size() - 1 and _s >= _end - 6.0


## Go again from where the car is now.
func forget() -> void:
	_way.clear()
	_wait = 0.0


func drive(car: CarState, dt: float) -> InputCmd:
	var cmd := InputCmd.new()
	var speed := car.vel.length()
	_wait -= dt
	if car.tipped(): # rock it back over
		cmd.move_x = 127 if car.right_up() > 0.0 else -127
		forget()
		return cmd
	if _back > 0.0:
		_back -= dt
		cmd.move_y = -120
		cmd.move_x = _back_turn
		return cmd
	var to_goal := car.pos.distance_to(goal)
	_stuck = _stuck + dt if speed < 0.8 and to_goal > 9.0 and not (patient and (blocked < 9.0 or halt < 5.0)) else 0.0
	if _stuck > 1.6:
		# Back, with the nose coming round to where one wants to go. Longer each time.
		var there := _aim - car.pos
		_back_turn = 110 if angle_difference(car.yaw, atan2(-there.x, -there.z)) > 0.0 else -110
		_stuck = 0.0
		_back = 1.2 + _tries * 0.7
		_tries = (_tries + 1) % 4
		forget()
	var aim := goal
	var want := 40.0 * hurry
	if to_goal > (12.0 if keeps else 45.0) or to_goal > 12.0 and not graph.plan.clear(car.pos + Vector3(0, 1.2, 0), goal + Vector3(0, 1.2, 0)):
		if _wait <= 0.0 and (_way.is_empty() or goal.distance_to(_planned_for) > minf(25.0, to_goal * 0.2)):
			_plan(car)
		if not _way.is_empty():
			_keep_track(car)
			if _way.is_empty():
				_plan(car)
			if not _way.is_empty() and (_at < _way.size() - 1 or _s < _end - 6.0):
				aim = _ahead(car, 4.5 + speed * 0.42)
				want = _sensible(car, speed)
	_dodge = move_toward(_dodge, 3.4 if blocked < 8.0 + speed * 0.9 and not patient else 0.0, dt * 5.0)
	if _dodge > 0.0:
		var ahead := (aim - car.pos).normalized()
		aim += Vector3(ahead.z, 0.0, -ahead.x) * _dodge # to the left
	_aim = aim
	if speed > 12.0:
		_tries = 0
	var d := aim - car.pos
	var off := angle_difference(car.yaw, atan2(-d.x, -d.z))
	# The wheels have to point along the arc that leads there, and a little further the
	# harder the tyres work; the stick asks for a share of what they may turn at that speed.
	var far := maxf(Vector2(d.x, d.z).length(), 4.0)
	var arc := 2.0 * sin(clampf(off, -1.4, 1.4)) / far
	var wheels := atan(arc * CarDB.BASE[car.model]) + arc * speed * speed * 0.004
	cmd.move_x = clampi(int(-wheels / CarMotor.steer_limit(car.model, speed) * 127.0), -127, 127)
	want *= clampf(1.25 - absf(off) * 1.1, 0.3, 1.0)
	want = minf(want, sqrt(_hold(car.model) * minf(0.7 * hurry * hurry, 0.92) / maxf(absf(arc), 0.0001)))
	if patient:
		want = minf(want, sqrt(lead * lead + 7.0 * maxf(blocked - 3.0, 0.0)))
		want = minf(want, sqrt(6.0 * maxf(halt - 0.5, 0.0)))
	else:
		want = minf(want, 3.0 + maxf(blocked - 5.0, 0.0) * 1.1)
	if to_goal < 30.0:
		want = minf(want, 3.0 + to_goal * 0.55)
	if absf(off) > 2.3 and speed < 5.0:
		cmd.move_y = -90
		cmd.move_x = -cmd.move_x
	else:
		cmd.move_y = clampi(int((want - speed) * 45.0), -127, 127)
	if not car.grounded: # there the wheel would roll it over
		cmd.move_x = 0
	cmd.quantize()
	return cmd


func _plan(car: CarState) -> void:
	_way = graph.way(car.pos, car.yaw, goal)
	_planned_for = goal
	_wait = 0.8
	_at = 0
	if _way.is_empty():
		return
	var at := graph.road_near(car.pos)
	var l := graph.lane_of(_way[0])
	_s = graph.lane_s(l, at[1]) if at[0] == l.edge else 0.0
	l = graph.lane_of(_way[_way.size() - 1])
	_end = graph.lane_s(l, graph.road_near(goal)[1])


func _keep_track(car: CarState) -> void:
	for k in 3:
		var l := graph.lane_of(_way[_at])
		_s = l.follow(car.pos, _s)
		var last := l.pts.size() - 1
		var out := car.pos - l.pts[last]
		# Past its end, and not only past the line across it somewhere on a winding road.
		if _at >= _way.size() - 1 or _s < l.length - 0.5 and (_s < l.length - 30.0 or out.dot(l.pts[last] - l.pts[last - 1]) < 0.0):
			break
		_at += 1
		_s = 0.0
	# An exit is a road of its own only from where its lane has opened, a good way behind the
	# place where it leaves the freeway: until then its beginning lies far ahead.
	if car.pos.distance_to(graph.lane_of(_way[_at]).place(_s)) > (45.0 if _s > 0.0 else 45.0 + Gore.TAPER):
		forget()


## The place so many metres on along the way.
func ahead(car: CarState, far: float) -> Vector3:
	return _ahead(car, far)


func _ahead(car: CarState, far: float) -> Vector3:
	if _way.is_empty():
		return goal
	var at := _at
	var l := graph.lane_of(_way[at])
	var s := _s
	var here := l.place(s)
	far -= maxf(Vector2(here.x - car.pos.x, here.z - car.pos.z).length() - 3.0, 0.0)
	if far <= 0.0:
		return here
	while true:
		if s + far < l.length:
			return l.place(s + far)
		if at == _way.size() - 1:
			return l.pts[l.pts.size() - 1]
		far -= l.length - s
		var from := l.pts[l.pts.size() - 1]
		at += 1
		s = 0.0
		l = graph.lane_of(_way[at])
		var gap := from.distance_to(l.pts[0])
		if far < gap: # across the crossing
			return from.lerp(l.pts[0], far / gap)
		far -= gap
	return goal


## The most a car can turn with, in m/s²: what its tyres hold, or what tips it over if
## that is less.
static func _hold(m: int) -> float:
	return CarMotor.GRAVITY * minf(CarDB.GRIP[m], 0.88 * CarDB.TRACK[m] / CarDB.CENTRE[m])


## How fast one can go here, with what is coming in mind.
func _sensible(car: CarState, speed: float) -> float:
	if _way.is_empty():
		return 10.0
	var grip := _hold(car.model) * minf(0.52 * hurry * hurry, 0.86)
	var see := speed * speed / (2.0 * SLOW) + 12.0
	var at := _at
	var l := graph.lane_of(_way[at])
	var want := l.limit * pace * hurry
	# Along the points of the lane, not from the car: it may be past the next one already.
	var k := int(_s / l.step)
	var before := l.pts[mini(k, l.pts.size() - 1)]
	k += 1
	var here := before
	var far := 0.0
	if k < l.pts.size():
		here = l.pts[k]
		far = k * l.step - _s
		k += 1
	while far < see:
		if k >= l.pts.size():
			if at == _way.size() - 1:
				break
			at += 1
			l = graph.lane_of(_way[at])
			k = 0
		var next := l.pts[k]
		var a := here - before
		var b := next - here
		var step := (a.length() + b.length()) * 0.5
		if b.length_squared() > 1.0 and a.length_squared() > 1.0:
			var bend := absf(Vector2(a.x, a.z).angle_to(Vector2(b.x, b.z))) / step
			if bend > 0.004:
				var v := sqrt(grip / bend)
				want = minf(want, sqrt(v * v + 2.0 * SLOW * maxf(far - 4.0, 0.0)))
			far += b.length()
			before = here
			here = next
		k += 1
	return want
