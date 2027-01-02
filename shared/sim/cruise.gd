class_name Cruise
extends RefCounted
## The autopilot of whoever is at the wheel, at the helm or at the controls. It presses the
## same keys a player has, so the server need not know of it.
##
## A car follows the roads to the waypoint; without one it goes straight on along the road it
## is on. It keeps to the speed limit, stops at red lights and behind whoever stands in its way.
## A boat follows the way over water. A plane holds its height and flies to the waypoint in a
## straight line, over whatever is high on the way there, and a helicopter stops above it.

const LOOKS := 0.1 ## seconds: that often it looks where others are
const CLEAR := 90.0 ## metres that a plane leaves between itself and what is under it
const SHALLOW := 1.6 ## metres of water under which a boat does not go on

var graph: RoadGraph
var over := "" ## why it has switched itself off, once it has

var _driver: Driver
var _kind := CarDB.ROAD
var _yaw := 0.0 ## which way it goes if it has nowhere to go
var _speed := 0.0
var _high := 0.0
var _least := 0.0 ## and how high it has to be for what lies ahead
var _road := true ## it is on a road, and follows that
var _had := false ## it had somewhere to go
var _last := Vector3.ZERO
var _due := 0.0
var _stands := 0.0 ## for how long it has stood behind something that does not move either
var _waits := 0.0 ## and at a crossing without lights
var _round := 0.0 ## for how long it goes round that now
var _was := 0.0


func _init(p_graph: RoadGraph) -> void:
	graph = p_graph


## Why it cannot be switched on here, or nothing.
static func bars(c: CarState) -> String:
	if c.dead:
		return "There is nothing left to steer here."
	if c.fuel <= 0.0:
		return "The tank is empty."
	if AirDB.is_air(c.model) and c.grounded:
		return "Take off first. The autopilot only flies."
	return ""


func begin(c: CarState) -> void:
	_kind = CarDB.KIND[c.model]
	_yaw = c.yaw
	_speed = c.vel.length()
	_high = c.pos.y
	_was = _speed
	if _kind == CarDB.ROAD:
		_driver = Driver.new(graph)
		_driver.hurry = 0.8
		_driver.pace = 1.3
		_driver.patient = true
		_driver.keeps = true
		_road = graph.road_near(c.pos)[2] < 12.0
	elif _kind == CarDB.PLANE:
		var i := c.model - AirDB.FIRST
		_speed = clampf(_speed, maxf(AirDB.STALL[i] * 1.5, CarDB.TOP[c.model] * 0.6), CarDB.TOP[c.model] * 0.95)


## One tick of it. `line` is the way the navigation has found, `cars` are the others near it
## and `people` whoever is on foot there. `stays` says that what it goes to moves about, so
## that it is never quite there.
func step(c: CarState, dt: float, tick: int, goes: bool, goal: Vector3, line: PackedVector2Array, stays: bool, cars: Array[CarState], people: PackedVector3Array) -> InputCmd:
	if _had and not goes and over == "" and _kind != CarDB.PLANE: # it is there, or nobody wants to go there any more
		over = "You are there." if Vector2(c.pos.x - _last.x, c.pos.z - _last.z).length() < Guide.THERE[Guide.AIR if _kind == CarDB.HELICOPTER else Guide.ROAD] * 1.6 else "The waypoint is gone."
		_high = maxf(_high, _last.y + 12.0)
	_had = goes or over != "" and _had
	if goes:
		_last = goal
	_due -= dt
	var looks := _due <= 0.0
	if looks:
		_due = LOOKS
	var cmd: InputCmd
	match _kind:
		CarDB.ROAD:
			cmd = _drive(c, dt, tick, goes, goal, stays, cars, people, looks)
		CarDB.BOAT:
			cmd = _sail(c, goes, goal, line, stays, cars, looks)
		CarDB.PLANE:
			cmd = _fly(c, dt, goes, goal, looks)
		_:
			cmd = _hover(c, goes, goal, stays, looks)
	cmd.quantize()
	return cmd


# ------------------------------------------------------------ on the road

func _drive(c: CarState, dt: float, tick: int, goes: bool, goal: Vector3, stays: bool, cars: Array[CarState], people: PackedVector3Array, looks: bool) -> InputCmd:
	var speed := c.vel.length()
	if over != "": # to a stop, in the lane it is in
		var stop := _driver.drive(c, dt) if speed > 3.0 and not _driver.steps().is_empty() else InputCmd.new()
		stop.move_y = -127 if c.vel.dot(c.forward()) > 1.0 else 0
		stop.buttons = InputCmd.JUMP if speed < 2.0 else 0
		return stop
	if goes:
		_driver.goal = goal
		_road = true
	elif _road:
		_straight(c)
	if not _road:
		return _hold(c, speed)
	if looks:
		_look(c, speed, tick, cars, people)
	# What does not move for so long is gone round, as anybody would.
	_stands = _stands + dt if _driver.blocked < 9.0 and _driver.lead < 0.5 and speed < 1.0 and _driver.halt > 40.0 else 0.0
	if _stands > 4.0:
		_stands = 0.0
		_round = 7.0
	_round -= dt
	_driver.patient = _round <= 0.0
	var cmd := _driver.drive(c, dt)
	if goes:
		var off := Vector2(c.pos.x - goal.x, c.pos.z - goal.z).length()
		if stays and off < 14.0: # behind whoever it goes after
			cmd.move_y = -127 if c.vel.dot(c.forward()) > 0.6 else 0
		elif not stays and off < 7.0 or _driver.at_end() and off > 45.0 and not stays:
			over = "You are there." if off < 30.0 else "This is as near as the road gets."
	elif _driver.step_at() >= _driver.steps().size() - 1 and Vector2(c.pos.x - _driver.goal.x, c.pos.z - _driver.goal.z).length() < 9.0 + speed * 0.5:
		over = "The road ends here."
	return cmd


## The road it is on, and always some way ahead.
func _straight(c: CarState) -> void:
	var steps := _driver.steps()
	var at := _driver.step_at()
	if steps.is_empty():
		var l := graph.closest_lane(c.pos, c.yaw)
		if l == null:
			_road = false
			return
		_driver.take(graph.straight_on(l.edge * 2 + int(l.dir < 0), 1200.0), c)
	elif steps.size() - at < 3 and steps.size() < 150:
		var more := graph.straight_on(steps[steps.size() - 1], 1200.0)
		if more.size() > 1:
			_driver.take(steps + more.slice(1), c)
	elif steps.size() >= 150:
		_driver.forget()


## Away from any road it only holds the wheel.
func _hold(c: CarState, speed: float) -> InputCmd:
	var cmd := InputCmd.new()
	var off := angle_difference(c.yaw, _yaw)
	cmd.move_x = clampi(roundi(-off * 1.6 * 127.0), -90, 90)
	cmd.move_y = clampi(roundi((clampf(_speed, 6.0, 16.0) - speed) * 45.0), -127, 127)
	if c.tipped():
		cmd.move_x = 127 if c.right_up() > 0.0 else -127
	return cmd


## Red lights, whoever has the right of way, and what is on the road ahead.
func _look(c: CarState, speed: float, tick: int, cars: Array[CarState], people: PackedVector3Array) -> void:
	_driver.blocked = 1e9
	_driver.lead = 0.0
	_driver.halt = 1e9
	var steps := _driver.steps()
	var half := CarDB.HALF_LONG[c.model]
	var wide := CarDB.HALF_WIDE[c.model]
	var at := _driver.step_at()
	if at < steps.size() - 1:
		var l := graph.lane_of(steps[at])
		var left := l.length - l.stop - _driver.along() - half
		if left > -1.5 and left < speed * speed / 5.0 + 25.0 and graph.ways_at(l.to_node) > 2:
			if _must_wait(c, l, steps[at + 1] >> 1, left, speed, tick, cars):
				_driver.halt = maxf(left, 0.0)
				_waits += LOOKS
			else:
				_waits = maxf(_waits - LOOKS, 0.0)
		elif left > 40.0:
			_waits = 0.0
	var see := speed * speed / 7.0 + 12.0
	var close: Array[CarState] = []
	for o in cars:
		if o.pos.distance_squared_to(c.pos) < (see + 15.0) * (see + 15.0) and absf(o.pos.y - c.pos.y) < 6.0:
			close.append(o)
	var near := PackedVector3Array()
	for p in people:
		if p.distance_squared_to(c.pos) < see * see and absf(p.y - c.pos.y) < 3.0:
			near.append(p)
	if close.is_empty() and near.is_empty() or steps.is_empty():
		return
	var far := half + 1.0
	var before := c.pos + c.forward() * half
	while far < see + half:
		var p := _driver.ahead(c, far)
		if far < 14.0: # it does not get there quicker than it can turn
			p = p.lerp(c.pos + c.forward() * far, 1.0 - far / 14.0)
		for o in close:
			if CarMotor.off_from(o, p) < wide + CarDB.HALF_WIDE[o.model] + 0.15:
				var way := (p - before).normalized()
				_driver.blocked = far - half
				_driver.lead = maxf(o.vel.dot(way), 0.0)
				return
		for q in near:
			if Vector2(q.x - p.x, q.z - p.z).length() < wide + 0.9:
				_driver.blocked = maxf(far - half - 1.0, 0.0)
				return
		before = p
		far += 1.5 if far < 20.0 else 3.0


func _must_wait(c: CarState, l: RoadGraph.Lane, to: int, left: float, speed: float, tick: int, cars: Array[CarState]) -> bool:
	var lit := graph.has_light(l.to_node)
	if lit:
		var light := RoadGraph.light(l.to_node, l.phase, tick)
		if light == 2 or light == 1 and left > speed * 0.9:
			return true
	if left > speed * speed / 9.0 + 8.0 or _waits > 12.0:
		return false
	for way in graph.across(l.to_node):
		if way.source.edge != l.edge or way.next[0].edge != to:
			continue
		for foe in way.foes:
			if foe.source.edge == l.edge:
				continue
			var from := foe.source
			if lit and RoadGraph.light(l.to_node, from.phase, tick) != 0:
				continue
			for o in cars:
				var q := o.pos - from.pts[from.pts.size() - 1]
				if absf(q.y) > 5.0 or q.length_squared() > 3600.0:
					continue
				var s := from.follow(o.pos, from.length - 60.0)
				var on := from.place(s).distance_to(o.pos) < 2.4 and from.length - s > 0.3
				if on and way.gives_way and not foe.gives_way and o.vel.length() > 1.5 and from.length - s < o.vel.length() * 3.2 + 4.0:
					return true
				if not on and foe.place(foe.follow(o.pos, 0.0)).distance_to(o.pos) < 2.2 and o.vel.length() > 0.5: # they are across it just now
					return true
	return false


# ------------------------------------------------------------ on the water

func _sail(c: CarState, goes: bool, goal: Vector3, line: PackedVector2Array, stays: bool, cars: Array[CarState], looks: bool) -> InputCmd:
	var cmd := InputCmd.new()
	var fwd := c.forward()
	var along := c.vel.dot(fwd)
	var top := CarDB.TOP[c.model]
	if over != "":
		cmd.buttons = InputCmd.JUMP
		return cmd
	var here := Vector2(c.pos.x, c.pos.z)
	var want := clampf(_speed, top * 0.5, top)
	var to := _yaw
	# Something it does not know of, or the end of the chart.
	_stands = _stands + NetConfig.TICK_DT if absf(along) < 0.15 and _was > 0.5 and (not goes or line.size() > 1) else 0.0
	_was = want
	if _stands > 10.0:
		over = "Something is in the way."
	if goes and line.size() > 1:
		want = maxf(top * 0.72, minf(_speed, top))
		var far := 22.0 + absf(along) * 1.6
		var aim := line[line.size() - 1]
		var from := here
		for k in range(1, line.size()):
			var piece := from.distance_to(line[k])
			if far < piece:
				aim = from.lerp(line[k], far / piece)
				break
			far -= piece
			from = line[k]
		var left := here.distance_to(line[line.size() - 1])
		if left < 22.0:
			if not stays:
				over = "You are there." if left + Vector2(goal.x, goal.z).distance_to(line[line.size() - 1]) < 90.0 else "This is as near as a boat gets."
			want = 0.0
		want = minf(want, 2.0 + maxf(left - 18.0, 0.0) * 0.16)
		to = atan2(here.x - aim.x, here.y - aim.y)
	elif goes: # the way is not known yet
		want = minf(want, maxf(along, 4.0))
	var off := angle_difference(c.yaw, to)
	want *= clampf(1.3 - absf(off), 0.25, 1.0)
	if looks:
		_least = INF # of the water ahead, how far it goes
		var reach := 20.0 + along * absf(along) * 0.35 + CarDB.HALF_LONG[c.model]
		var d := CarDB.HALF_LONG[c.model]
		while d < reach and not goes:
			d += 6.0
			if graph.plan.ground(c.pos.x + fwd.x * d, c.pos.z + fwd.z * d, c.pos.y + 1.0).x > Island.WATER_Y - SHALLOW:
				_least = d
				break
		for o in cars:
			if o.model != c.model or o.pos != c.pos:
				var q := o.pos - c.pos
				var ahead := q.dot(fwd)
				if ahead > 0.0 and ahead < reach + 15.0 and absf(q.x * fwd.z - q.z * fwd.x) < CarDB.HALF_WIDE[c.model] + CarDB.HALF_LONG[o.model] * 0.6 + 2.0:
					want = minf(want, 3.0)
					_speed = maxf(_speed, 6.0)
	if _least < INF and not goes:
		want = 0.0
		if along < 1.5:
			over = "There is land ahead."
	cmd.move_x = clampi(roundi((-off * 1.5 + c.turn.y * 0.9) * 127.0), -127, 127)
	var share := clampf(want / top, 0.0, 1.0)
	cmd.move_y = clampi(roundi((share * share * 0.9 + share * 0.1 + (want - along) * 0.2) * 127.0), -127, 127)
	return cmd


# ------------------------------------------------------------ in the air

## How high it has to be for what lies ahead in the next `secs`.
func _clears(c: CarState, secs: float, room: float) -> float:
	var out := -INF
	var v := Vector3(c.vel.x, 0, c.vel.z)
	for k in 26:
		var p := c.pos + v * (secs * k / 25.0)
		out = maxf(out, maxf(graph.plan.land_y(p.x, p.z), graph.plan.crest(p.x, p.z)))
	return maxf(out, Island.WATER_Y) + room


func _fly(c: CarState, dt: float, goes: bool, goal: Vector3, looks: bool) -> InputCmd:
	var cmd := InputCmd.new()
	var i := c.model - AirDB.FIRST
	var speed := maxf(c.vel.length(), 1.0)
	if c.grounded:
		over = "You are on the ground."
		return cmd
	if looks:
		_least = _clears(c, 40.0, CLEAR)
	var to := _yaw
	if goes:
		var d := Vector2(goal.x - c.pos.x, goal.z - c.pos.z)
		to = atan2(-d.x, -d.y)
		_yaw = atan2(-c.vel.x, -c.vel.z) # once it is there it flies on like that
		# Too close for the turn it would take: on, and round in a wider one.
		var goes_to := atan2(-c.vel.x, -c.vel.z)
		if absf(angle_difference(goes_to, to)) > 0.7 and d.length() < speed * speed / (CarMotor.GRAVITY * 1.2) * 2.3:
			to = goes_to
	var heads := atan2(-c.vel.x, -c.vel.z)
	var off := angle_difference(heads, to)
	var k := speed / AirDB.STALL[i]
	var steepest := clampf(acos(clampf(1.25 / maxf(k * k, 0.1), 0.0, 1.0)), 0.1, 0.85)
	var bank := clampf(-off * 1.3, -steepest, steepest)
	var b := Basis(c.rot)
	var banked := AirMotor.bank_of(b)
	cmd.roll = clampi(roundi((bank - banked) * 1.9 / AirDB.ROLL[i] * 127.0), -127, 127)
	var high := maxf(_high, _least)
	var climbs := clampf((high - c.pos.y) * 0.18, -speed * 0.12, speed * 0.22)
	var slope := asin(clampf(climbs / speed, -0.9, 0.9)) - asin(clampf(c.vel.y / speed, -1.0, 1.0))
	if absf(slope) > 0.004:
		cmd.lean = clampi(roundi(-slope * 2.6 * 127.0), -80, 60)
	var want := maxf(_speed, AirDB.STALL[i] * 1.5)
	var gains := (speed - _was) / dt
	_was = speed
	cmd.move_y = clampi(roundi(((want - speed) * 0.09 - gains * 0.22) * 127.0), -127, 127)
	if c.power < 0.25 and cmd.move_y < 0: # never all the way back: that puts the flaps down
		cmd.move_y = 0
	return cmd


func _hover(c: CarState, goes: bool, goal: Vector3, stays: bool, looks: bool) -> InputCmd:
	var cmd := InputCmd.new()
	var i := c.model - AirDB.FIRST
	if c.grounded and over == "":
		over = "You are on the ground."
	var fwd := c.forward()
	var side := Vector3(-fwd.z, 0.0, fwd.x)
	var going := c.vel.dot(fwd)
	if looks:
		_least = _clears(c, 14.0, 25.0)
		for far: float in [15.0, 35.0, 60.0]: # the slope it stands in front of
			var p := c.pos + fwd * far
			_least = maxf(_least, maxf(graph.plan.land_y(p.x, p.z), graph.plan.crest(p.x, p.z)) + 20.0)
	var to := _yaw
	var over_it := false
	var aside := Vector2.ZERO
	var want := _speed if _speed > 8.0 else 0.0
	if goes or over != "" and _had:
		var d := Vector2(_last.x - c.pos.x, _last.z - c.pos.z)
		var left := d.length()
		want = minf(CarDB.TOP[c.model] * 0.8, sqrt(3.0 * maxf(left - (30.0 if stays else 2.0), 0.0)))
		if left > 30.0 or stays and goes:
			if left > 12.0:
				to = atan2(-d.x, -d.y)
			_yaw = to
		else: # from here on without turning: forward, backward or sideways, until it stands over it
			over_it = true
			aside = d * (minf(sqrt(3.0 * left), left * 0.4) / maxf(left, 0.01))
			want = Vector3(aside.x, 0.0, aside.y).dot(fwd)
	var off := angle_difference(c.yaw, to)
	want *= clampf(1.4 - absf(off) * 1.2, 0.0, 1.0) if not over_it else 1.0
	want *= clampf(1.0 - (_least - 6.0 - c.pos.y) / 25.0, 0.0, 1.0) # first up, and then across
	var q := clampf(want / CarDB.TOP[c.model], 0.0, 1.0)
	cmd.lean = clampi(roundi((0.25 * q + 0.75 * q * q + (want - going) * 0.07) * 127.0), -100, 120)
	var fast := smoothstep(12.0, 22.0, going)
	cmd.roll = clampi(roundi((-off * 1.4 * fast + (Vector3(aside.x, 0.0, aside.y) - c.vel).dot(side) * 0.05 * (1.0 - fast)) * 127.0), -90, 90)
	cmd.move_x = clampi(roundi((-off * 1.3 + c.turn.y * 0.25) * (1.0 - fast * 0.7) * 127.0), -127, 127)
	var high := maxf(_high, _least)
	cmd.move_y = clampi(roundi(clampf((high - c.pos.y) * 0.35, -4.0, AirDB.CLIMBS[i]) / AirDB.CLIMBS[i] * 127.0), -127, 127)
	return cmd
