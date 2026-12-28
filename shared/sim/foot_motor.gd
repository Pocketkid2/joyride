class_name FootMotor
extends RefCounted
## People on foot: walk, run, jump, climb onto things and swim.
##
## step() depends on nothing but the state, the command and the island.
## The client runs it to predict and to replay, the server for the truth.

const RADIUS := 0.34
const HEIGHT := 1.78
const EYE := 1.6
const WALK := 2.8 ## a brisk one: more than that is no walking any more
const SPRINT := 7.4
const AIMING := 2.2
const SWIM := 2.6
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


static func step(st: ActorState, cmd: InputCmd, plan: Island, dt: float) -> void:
	var wish := Vector3(cmd.move_x, 0.0, -cmd.move_y) / 127.0
	if wish.length_squared() > 1.0:
		wish = wish.normalized()
	wish = wish.rotated(Vector3.UP, cmd.yaw)
	var aims := cmd.buttons & (InputCmd.AIM | InputCmd.FIRE) != 0 or st.wind > 0.0
	var speed := WALK
	if st.swims:
		speed = SWIM
	elif aims:
		speed = AIMING
	elif cmd.buttons & InputCmd.SPRINT and cmd.move_y > -30:
		speed = SPRINT
	var goal := wish * speed
	var flat := Vector3(st.vel.x, 0.0, st.vel.z)
	var gives := ACCEL if st.grounded else AIR_ACCEL
	if st.down > 0.0:
		gives = SLIDES if st.grounded else 0.0
	flat = flat.move_toward(goal, gives * dt)

	st.pitch = cmd.pitch
	if cmd.buttons & InputCmd.JUMP and not st.grounded and st.vel.y < 3.0 and st.down <= 0.0:
		var rung := plan.ladder_at(st.pos)
		if rung >= 0:
			_climb(st, plan.ladders[rung], dt)
			return
	if aims:
		st.yaw = cmd.yaw
	elif wish.length_squared() > 0.01:
		st.yaw = rotate_toward(st.yaw, atan2(-wish.x, -wish.z), 12.0 * dt)

	var vy := st.vel.y - GRAVITY * dt
	var wants_up := cmd.buttons & InputCmd.JUMP != 0
	if wants_up and st.vel.y < 4.0 and wish.length_squared() > 0.1:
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

	var floor_y := maxf(under.x, plan.top_under(out.x, out.y, RADIUS * 0.8, st.pos.y + STEP))
	var y := st.pos.y + vy * dt
	if vy > 0.0: # below a deck one bumps one's head
		var over := plan.bottom_over(out.x, out.y, RADIUS * 0.8, st.pos.y + HEIGHT - 0.05)
		if y + HEIGHT > over - 0.01:
			y = minf(y, over - HEIGHT - 0.01)
			vy = 0.0
	st.swims = under.y == Island.WATER and floor_y < Island.WATER_Y - FLOAT and y < Island.WATER_Y - FLOAT + 0.05
	if st.swims:
		y = move_toward(maxf(y, st.pos.y - 3.0 * dt), Island.WATER_Y - FLOAT, 3.0 * dt)
		vy = 0.0
		st.grounded = false
	elif y <= floor_y or st.grounded and vy <= 0.0 and y < floor_y + 0.35:
		y = floor_y
		vy = 0.0
		st.grounded = true
	else:
		st.grounded = false
	st.pos = Vector3(out.x, y, out.y)
	st.vel = Vector3(flat.x, vy, flat.z)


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
	var p := st.pos + dir * (RADIUS + 0.35)
	var top := maxf(plan.top_under(p.x, p.z, 0.1, st.pos.y + CLIMB), plan.ground(p.x, p.z, st.pos.y + CLIMB).x)
	var up := top - st.pos.y
	if up < STEP or up > CLIMB:
		return 0.0
	# There has to be room to stand up there.
	var room := plan.push_out(p.x, p.z, 0.2, top + 0.1, top + HEIGHT)
	return up if absf(room.x - p.x) + absf(room.y - p.z) < 0.01 else 0.0
