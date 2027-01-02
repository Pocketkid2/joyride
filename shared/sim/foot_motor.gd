class_name FootMotor
extends RefCounted
## People on foot: walk, run, jump, climb onto things and swim; and people in the air, who
## fall, steer their fall, and come down on a parachute.
##
## step() depends on nothing but the state, the command and the island.
## The client runs it to predict and to replay, the server for the truth.

const RADIUS := 0.34
const HEIGHT := 1.78
const EYE := 1.6
const WALK := 2.8 ## a brisk one: more than that is no walking any more
const SPRINT := 7.4
const AIMING := 2.2
const SNEAK := 1.5
const SWIM := 2.6
const LOWER := 0.42 ## so much lower are the eyes of somebody who sneaks
const ACCEL := 38.0
const AIR_ACCEL := 9.0
const GRAVITY := 19.0
const JUMP := 6.2
const STEP := 0.5
const CLIMB := 2.35 ## the highest edge one gets up to
const FLOAT := 1.15 ## how deep the feet are when swimming
const RUNGS := 2.1 ## m/s up a ladder
const DOWN := 1.9 ## seconds one lies there after having been knocked over
const GETS_UP := 0.8 ## and how many of them go into getting up
const SLIDES := 8.0 ## how fast somebody who lies on the ground slows down, in m/s each second

# --- falling. With this GRAVITY one story is 11 m/s, two are 15.5 and three 19.
const HURTS := 10.0 ## m/s from which on it hurts to land
const KILLS := 9.0 ## and so much more than that kills
const TUMBLES := 13.0 ## m/s from which on one does not stay on one's feet
const WATER_HURTS := 22.0 ## the same for deep water: from as high up as a house one dives in,
const WATER_KILLS := 23.0 ## and from three hundred feet it is as hard as a road
const WADES := 0.55 ## how much of one's pace the water takes, up to the chest in it
const FASTEST := 54.0 ## m/s, 120 mph: no fall gets any faster than that
const RUSHES := 16.0 ## m/s down from which on one lies on the air, and steers
const DRIFTS := 7.0 ## m/s² one can push oneself sideways with then
const AIR := 12.0 ## m/s from which on the air is felt at all

# --- a parachute
const OPENS := 0.9 ## seconds it takes to fill
const LEAST := 4.0 ## metres above the ground below which nobody pulls the cord any more
const GLIDES := 9.5 ## m/s ahead with hands off
const SINKS := 4.6 ## and down
const TURNS := 1.3 ## radians a second


static func step(st: ActorState, cmd: InputCmd, plan: Island, dt: float) -> void:
	var wish := Vector3(cmd.move_x, 0.0, -cmd.move_y) / 127.0
	if wish.length_squared() > 1.0:
		wish = wish.normalized()
	wish = wish.rotated(Vector3.UP, cmd.yaw)
	var aims := cmd.buttons & (InputCmd.AIM | InputCmd.FIRE) != 0 or st.wind > 0.0
	var runs := cmd.buttons & InputCmd.SPRINT != 0 and cmd.move_y > -30 and not aims
	st.sneaks = cmd.buttons & InputCmd.SNEAK != 0 and not runs and st.grounded and not st.swims and st.down <= 0.0 and st.alive
	var speed := WALK
	if st.swims:
		speed = SWIM
	elif st.sneaks:
		speed = SNEAK
	elif aims:
		speed = AIMING
	elif runs:
		speed = SPRINT
	if st.grounded: # wading is slow, and the slower the deeper
		speed *= 1.0 - WADES * smoothstep(0.12, 1.0, plan.deep_at(st.pos.x, st.pos.z, st.pos.y))
	var goal := wish * speed
	var flat := Vector3(st.vel.x, 0.0, st.vel.z)
	var gives := ACCEL if st.grounded else AIR_ACCEL
	if st.down > 0.0:
		gives = SLIDES if st.grounded else 0.0
	var vy := st.vel.y - GRAVITY * dt
	if st.packed and cmd.buttons & InputCmd.JUMP and st.held & InputCmd.JUMP == 0 and may_open(st, plan):
		st.packed = false
		st.open = 0.01
	var rushing := rushes(st)
	st.tips = Vector2.ZERO
	if st.open > 0.0:
		st.tips = Vector2(cmd.move_x, cmd.move_y) / 127.0
		var to := _glide(st, cmd, dt)
		flat = Vector3(to.x, 0.0, to.z)
		vy = to.y
	else:
		if not rushing:
			flat = flat.move_toward(goal, gives * dt)
		if not st.grounded and not st.swims:
			var quick := st.vel.length()
			if quick > AIR:
				var slow := 1.0 - GRAVITY / (FASTEST * FASTEST) * quick * dt
				flat *= slow
				vy *= slow
			if rushing:
				flat += wish * DRIFTS * dt
				var own := wish.rotated(Vector3.UP, -st.yaw)
				st.tips = Vector2(own.x, -own.z)
	if rushing or st.open > 0.0:
		speed = maxf(speed, flat.length())

	st.pitch = cmd.pitch
	if cmd.buttons & InputCmd.JUMP and not st.grounded and st.vel.y < 3.0 and st.vel.y > -HURTS and st.down <= 0.0 and st.open <= 0.0:
		var rung := plan.ladder_at(st.pos)
		if rung >= 0:
			_climb(st, plan.ladders[rung], dt)
			return
	if st.open > 0.0:
		pass # that turns them
	elif aims and not rushing:
		st.yaw = cmd.yaw
	elif wish.length_squared() > 0.01:
		# On the air one keeps looking ahead, and slides back or to the side.
		st.yaw = rotate_toward(st.yaw, atan2(-wish.x, -wish.z) if not rushing else cmd.yaw, (12.0 if not rushing else 2.5) * dt)

	var wants_up := cmd.buttons & InputCmd.JUMP != 0
	if wants_up and st.vel.y < 4.0 and st.vel.y > -HURTS and st.open <= 0.0 and not rushing and wish.length_squared() > 0.1:
		var edge := _edge_ahead(st, wish.normalized(), plan)
		if edge > 0.0:
			vy = sqrt(2.0 * GRAVITY * (edge + 0.25))
			st.grounded = false
	if wants_up and st.grounded and st.held & InputCmd.JUMP == 0:
		vy = JUMP
		st.grounded = false

	# Along the ground, then out of whatever that ran into.
	var x := st.pos.x + flat.x * dt
	var z := st.pos.z + flat.z * dt
	var quick_by := flat.length()
	if quick_by * dt > RADIUS * 0.6: # a wall is not to be jumped over
		var way := flat / quick_by
		var free := plan.ray(st.pos + Vector3(0, 1.0, 0), way, quick_by * dt + RADIUS)
		if free < quick_by * dt + RADIUS * 0.5:
			x = st.pos.x + way.x * maxf(free - RADIUS * 0.5, 0.0)
			z = st.pos.z + way.z * maxf(free - RADIUS * 0.5, 0.0)
	var out := plan.push_out(x, z, RADIUS, st.pos.y + STEP, st.pos.y + HEIGHT)
	var eye := st.pos.y + STEP
	var before := plan.ground(st.pos.x, st.pos.z, eye).x
	var under := plan.ground(out.x, out.y, eye)
	if under.x > st.pos.y + STEP + 0.2 and under.x > before + STEP: # the wall of a quay
		var along_x := plan.ground(out.x, st.pos.z, eye).x
		var along_z := plan.ground(st.pos.x, out.y, eye).x
		if along_x <= st.pos.y + STEP + 0.2:
			out.y = st.pos.z
		elif along_z <= st.pos.y + STEP + 0.2:
			out.x = st.pos.x
		else:
			out = Vector2(st.pos.x, st.pos.z)
		under = plan.ground(out.x, out.y, eye)
	elif st.grounded:
		# The steeper it goes up, the slower.
		var far := Vector2(out.x - st.pos.x, out.y - st.pos.z).length()
		var steep := (under.x - before) / maxf(far, 0.001)
		if steep > 0.45 and under.x - before > 0.012 and under.y != Island.PAVING:
			out = Vector2(st.pos.x, st.pos.z).lerp(out, maxf(0.45 / steep, 0.12))
			under = plan.ground(out.x, out.y, eye)
	if absf(out.x - x) + absf(out.y - z) > 0.001:
		flat = Vector3(out.x - st.pos.x, 0.0, out.y - st.pos.z) / dt
		if flat.length() > speed and st.down <= 0.0:
			flat = flat.normalized() * speed
		if rushing and quick_by - flat.length() > HURTS:
			st.landed = quick_by - flat.length()

	var floor_y := maxf(under.x, plan.top_under(out.x, out.y, RADIUS * 0.8, st.pos.y + STEP))
	var y := st.pos.y + vy * dt
	if vy > 0.0: # below a deck one bumps one's head
		var over := plan.bottom_over(out.x, out.y, RADIUS * 0.8, st.pos.y + HEIGHT - 0.05)
		if y + HEIGHT > over - 0.01:
			y = minf(y, over - HEIGHT - 0.01)
			vy = 0.0
	var was_in := st.swims
	var hard := maxf(-vy, 0.0)
	if st.down <= 0.0: # who is thrown out of a crash has been hurt by that
		hard = sqrt(hard * hard + pow(maxf(flat.length() - 9.0, 0.0) * 0.6, 2.0))
	st.swims = under.y == Island.WATER and floor_y < Island.WATER_Y - FLOAT and y < Island.WATER_Y - FLOAT + 0.05
	if st.swims:
		if not was_in:
			st.landed = maxf(st.landed, hard)
			flat *= minf(6.0 / maxf(flat.length(), 0.1), 1.0)
		st.open = 0.0
		y = move_toward(maxf(y, st.pos.y - 3.0 * dt), Island.WATER_Y - FLOAT, 3.0 * dt)
		vy = 0.0
		st.grounded = false
	elif y <= floor_y or st.grounded and vy <= 0.0 and y < floor_y + 0.35:
		if not st.grounded:
			st.landed = maxf(st.landed, hard)
		y = floor_y
		vy = 0.0
		st.open = 0.0
		st.grounded = true
	else:
		st.grounded = false
	st.pos = Vector3(out.x, y, out.y)
	st.vel = Vector3(flat.x, vy, flat.z)
	if st.landed > TUMBLES and not st.swims and st.alive and st.down <= 0.0:
		st.down = DOWN
		st.reload_left = 0.0
		st.wind = 0.0


## How high their eyes are above their feet.
static func eyes(st: ActorState) -> float:
	return EYE - (LOWER if st.sneaks else 0.0)


## Out of 100, for somebody who comes down at so many m/s. A low wall does nothing, one story
## hurts, and three are too much.
static func harm_of(hard: float, water: bool) -> float:
	var from := WATER_HURTS if water else HURTS
	if hard <= from:
		return 0.0
	return pow((hard - from) / (WATER_KILLS if water else KILLS), 1.3) * 100.0


## Whether they lie on the air rather than jump: out of a plane, or from something high.
static func rushes(st: ActorState) -> bool:
	return not st.grounded and not st.swims and st.car == 0 and st.open <= 0.0 and st.down <= 0.0 and (st.vel.y < -RUSHES or st.vel.x * st.vel.x + st.vel.z * st.vel.z > AIR * AIR)


## How far below their feet something is to land on.
static func height(st: ActorState, plan: Island) -> float:
	var eye := st.pos.y + STEP
	return st.pos.y - maxf(maxf(plan.ground(st.pos.x, st.pos.z, eye).x, Island.WATER_Y), plan.top_under(st.pos.x, st.pos.z, RADIUS, eye))


## Whether the cord can be pulled just now.
static func may_open(st: ActorState, plan: Island) -> bool:
	return st.packed and st.open <= 0.0 and not st.grounded and not st.swims and st.car == 0 and st.down <= 0.0 and st.vel.y < 3.0 and height(st, plan) > LEAST


## The speed of somebody who hangs under a parachute. To the side turns it, ahead is quicker
## and down sooner, back is slow and soft. It takes a while to fill, and to slow them down.
static func _glide(st: ActorState, cmd: InputCmd, dt: float) -> Vector3:
	st.open = minf(st.open + dt / OPENS, 1.0)
	var ahead := cmd.move_y / 127.0
	var aside := cmd.move_x / 127.0
	st.yaw = wrapf(st.yaw - aside * TURNS * st.open * dt, -PI, PI)
	var fast := GLIDES + ahead * (5.5 if ahead > 0.0 else 5.0)
	var sinks := SINKS + ahead * (3.0 if ahead > 0.0 else 1.4) + absf(aside) * 1.2
	var goal := Vector3(-sin(st.yaw) * fast, -sinks, -cos(st.yaw) * fast)
	return st.vel.lerp(goal, 1.0 - exp(-lerpf(0.5, 3.0, st.open) * dt))


## Up a ladder as long as they hold on, and off it at the top.
static func _climb(st: ActorState, ladder: Vector4, dt: float) -> void:
	var out := Vector3(cos(ladder.w), 0.0, sin(ladder.w))
	st.swims = false
	st.yaw = rotate_toward(st.yaw, atan2(out.x, out.z), 10.0 * dt)
	if st.pos.y < ladder.y + 0.02:
		var to := Vector3(ladder.x, 0.0, ladder.z) + out * (RADIUS + 0.14) - Vector3(st.pos.x, 0.0, st.pos.z)
		st.vel = to.limit_length(1.5 * dt) / dt + Vector3(0, RUNGS, 0)
		st.pos += st.vel * dt
	else:
		st.vel = -out * 3.0 + Vector3(0, 0.4, 0)
		st.pos += st.vel * dt


## How far up the edge is that somebody pushing this way could climb, or 0.
static func _edge_ahead(st: ActorState, dir: Vector3, plan: Island) -> float:
	var near := _edge_at(st, st.pos + dir * (RADIUS + 0.12), plan) # what is thin is over again further on
	return near if near > 0.0 else _edge_at(st, st.pos + dir * (RADIUS + 0.35), plan)


static func _edge_at(st: ActorState, p: Vector3, plan: Island) -> float:
	var top := maxf(plan.top_under(p.x, p.z, 0.1, st.pos.y + CLIMB), plan.ground(p.x, p.z, st.pos.y + CLIMB).x)
	var up := top - st.pos.y
	if up < STEP or up > CLIMB:
		return 0.0
	# There has to be room to stand up there.
	var room := plan.push_out(p.x, p.z, 0.2, top + 0.1, top + HEIGHT)
	return up if absf(room.x - p.x) + absf(room.y - p.z) < 0.01 else 0.0
