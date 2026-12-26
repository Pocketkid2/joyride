class_name CarMotor
extends RefCounted
## How cars drive: an arcade model with weight, grip and slides, not a rigid body.
##
## A car is a place, a heading and a speed on the ground. How it leans over a hill
## follows from the ground, so it is neither simulated nor sent. That makes a step
## cheap enough to replay a dozen of them in one frame on an old machine, which is
## what lets a client drive its own car without waiting for the server.

const GRAVITY := 16.0
const BRAKE := 15.0
const BACK_TOP := 9.0
const ROLL := 0.35 ## rolling to a stop
const DRAG := 0.0009
const STEER_RATE := 4.2
const STEER_MOST := 0.62 ## radians, standing
const BOUNCE := 0.28


static func step(c: CarState, cmd: InputCmd, plan: CityPlan, dt: float) -> void:
	var m := c.model
	var fwd := c.forward()
	var right := Vector3(-fwd.z, 0.0, fwd.x)
	var along := c.vel.dot(fwd)
	var side := c.vel.dot(right)
	var gas := cmd.move_y / 127.0
	var wheel := cmd.move_x / 127.0
	var hand := cmd.buttons & InputCmd.JUMP != 0
	c.bump = 0.0
	c.steer = move_toward(c.steer, wheel, STEER_RATE * dt * (1.6 if signf(wheel) != signf(c.steer) else 1.0))
	c.brakes = hand or gas < 0.0 and along > 0.5 or gas > 0.0 and along < -0.5
	if c.dead:
		gas = 0.0

	if c.grounded:
		var push := 0.0
		if gas != 0.0 and signf(gas) != signf(along) and absf(along) > 0.6:
			push = signf(gas) * BRAKE * absf(gas)
		elif gas > 0.0:
			push = CarDB.PULL[m] * gas * maxf(1.0 - along / CarDB.TOP[m], 0.0) * (1.25 if along < 14.0 else 1.0)
		elif gas < 0.0:
			push = CarDB.PULL[m] * 0.7 * gas * maxf(1.0 + along / BACK_TOP, 0.0)
		along += push * dt
		along = move_toward(along, 0.0, (ROLL + DRAG * along * along + (7.0 if hand else 0.0) + (1.6 if c.dead or gas == 0.0 else 0.0)) * dt)
		# The slope pulls.
		var p := c.pos
		var rise := (plan.base_y(p.x + fwd.x * 2.0, p.z + fwd.z * 2.0) - plan.base_y(p.x - fwd.x * 2.0, p.z - fwd.z * 2.0)) * 0.25
		if absf(along) > 0.3 or gas != 0.0:
			along -= rise * 9.0 * dt

		# What the front wheels ask for, and what the tyres can give.
		var grip := CarDB.GRIP[m] * (0.42 if hand else 1.0)
		var angle := c.steer * STEER_MOST / (1.0 + absf(along) * 0.055)
		var want := -along * tan(angle) / CarDB.BASE[m]
		if hand:
			want *= 1.7
		var most := (CarDB.GRIP[m] * (1.5 if hand else 1.05)) / maxf(absf(along), 3.0)
		c.spin = lerpf(c.spin, clampf(want, -most, most), 1.0 - exp(-9.0 * dt))
		var hold := grip * dt * (1.0 + 2.0 / (1.0 + absf(side)))
		c.slides = absf(side) > 2.4
		side = move_toward(side, 0.0, hold)
	else:
		c.spin *= 1.0 - 0.6 * dt
		c.slides = false

	c.yaw += c.spin * dt
	var flat := fwd * along + right * side
	var vy := c.vel.y - GRAVITY * dt
	var x := c.pos.x + flat.x * dt
	var z := c.pos.z + flat.z * dt

	# Three circles along the car against everything solid.
	var r := CarDB.HALF_WIDE[m]
	var reach := CarDB.HALF_LONG[m] - r
	fwd = c.forward()
	for k: float in [1.0, -1.0, 0.0]:
		var cx := x + fwd.x * reach * k
		var cz := z + fwd.z * reach * k
		var out := plan.push_out(cx, cz, r, c.pos.y + 0.45, c.pos.y + 1.3)
		var off := Vector3(out.x - cx, 0.0, out.y - cz)
		var deep := off.length()
		if deep < 0.0005:
			# A quay wall stops a car that is down in the water.
			if plan.ground(cx, cz).x > c.pos.y + 0.9:
				off = Vector3(c.pos.x - x, 0.0, c.pos.z - z)
				deep = off.length()
			if deep < 0.0005:
				continue
		var n := off / deep
		x += off.x
		z += off.z
		var into := -flat.dot(n)
		if into > 0.0:
			flat += n * into * (1.0 + BOUNCE)
			flat -= (flat - n * flat.dot(n)) * minf(into * 0.04, 0.25)
			c.bump = maxf(c.bump, into)
			# Hit off the middle, it turns.
			c.spin += (fwd * k).cross(n).y * into * 0.12
	c.spin = clampf(c.spin, -4.0, 4.0)

	var a := plan.ground(x + fwd.x * reach, z + fwd.z * reach).x
	var b := plan.ground(x - fwd.x * reach, z - fwd.z * reach).x
	var mid := plan.ground(x, z).x
	var floor_y := (a + b) * 0.5 if absf(a - b) < 1.5 else mid
	var y := c.pos.y + vy * dt
	if y <= floor_y + (0.12 if c.grounded else 0.0):
		if not c.grounded and vy < -7.0:
			c.bump = maxf(c.bump, -vy * 0.5)
		# Going uphill gives the push to leave the ground on top. Kerbs do not count.
		var was := plan.base_y(c.pos.x, c.pos.z)
		vy = clampf((plan.base_y(x, z) - was) / dt, -12.0, 12.0) if c.grounded else 0.0
		y = floor_y if absf(floor_y - c.pos.y) > 0.6 else lerpf(c.pos.y + vy * dt, floor_y, 0.35)
		c.grounded = true
	else:
		c.grounded = false
	if y < CityPlan.WATER_Y - 0.2 and floor_y < CityPlan.WATER_Y:
		c.dead = true
		vy = maxf(vy, -1.4)
		flat *= 1.0 - 2.5 * dt
	if flat.length_squared() < 0.004 and gas == 0.0:
		flat = Vector3.ZERO
		c.spin = 0.0
	c.pos = Vector3(x, y, z)
	c.vel = Vector3(flat.x, vy, flat.z)


## How a car stands on the ground, for whoever draws it.
static func stand(plan: CityPlan, pos: Vector3, yaw: float, model: int) -> Basis:
	var fwd := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var right := Vector3(-fwd.z, 0.0, fwd.x)
	var l := CarDB.BASE[model] * 0.5
	var w := CarDB.HALF_WIDE[model]
	var up := Vector3.UP
	if pos.y > CityPlan.WATER_Y:
		var f := plan.ground(pos.x + fwd.x * l, pos.z + fwd.z * l).x
		var b := plan.ground(pos.x - fwd.x * l, pos.z - fwd.z * l).x
		var r := plan.ground(pos.x + right.x * w, pos.z + right.z * w).x
		var s := plan.ground(pos.x - right.x * w, pos.z - right.z * w).x
		if absf(f - b) < 1.6 and absf(r - s) < 1.0:
			fwd = (fwd * l * 2.0 + Vector3.UP * (f - b)).normalized()
			right = (right * w * 2.0 + Vector3.UP * (r - s)).normalized()
			up = right.cross(fwd).normalized()
	return Basis(fwd.cross(up).normalized(), up, -fwd)


## Nobody walks through a car. For cars that stand still or nearly.
static func keep_out(st: ActorState, c: CarState) -> void:
	var d := st.pos - c.pos
	if d.x * d.x + d.z * d.z > 12.0 or d.y > 1.2 or d.y < -1.6 or c.vel.length_squared() > 9.0:
		return
	var fwd := c.forward()
	var r := FootMotor.RADIUS
	var a := d.x * fwd.x + d.z * fwd.z
	var b := -d.x * fwd.z + d.z * fwd.x
	var over_a := CarDB.HALF_LONG[c.model] + r - absf(a)
	var over_b := CarDB.HALF_WIDE[c.model] + r - absf(b)
	if over_a <= 0.0 or over_b <= 0.0:
		return
	if over_a < over_b:
		st.pos += fwd * over_a * (1.0 if a >= 0.0 else -1.0)
	else:
		st.pos += Vector3(-fwd.z, 0.0, fwd.x) * over_b * (1.0 if b >= 0.0 else -1.0)


## How far somebody is from a car, measured to the line down its middle. Closer than
## GET_IN they can get in, which both the hint on the screen and the server go by.
const GET_IN := 2.6

static func off_from(c: CarState, at: Vector3) -> float:
	var fwd := c.forward()
	var half := CarDB.HALF_LONG[c.model] - 0.5
	return (at - c.pos - fwd * clampf((at - c.pos).dot(fwd), -half, half)).length()


## Two cars that touch push each other apart. Returns how hard, in m/s. With
## `fixed`, only `a` gives way: that is all a client may decide.
static func collide(a: CarState, b: CarState, fixed := false) -> float:
	var ra := CarDB.HALF_WIDE[a.model]
	var rb := CarDB.HALF_WIDE[b.model]
	var la := CarDB.HALF_LONG[a.model]
	var lb := CarDB.HALF_LONG[b.model]
	var gap := b.pos - a.pos
	if absf(gap.y) > 1.4 or gap.x * gap.x + gap.z * gap.z > (la + lb) * (la + lb):
		return 0.0
	var fa := a.forward()
	var fb := b.forward()
	var deep := 0.0
	var n := Vector3.ZERO
	var arm_a := 0.0
	var arm_b := 0.0
	for i: float in [1.0, 0.0, -1.0]:
		var pa := a.pos + fa * (la - ra) * i
		for k: float in [1.0, 0.0, -1.0]:
			var d := b.pos + fb * (lb - rb) * k - pa
			d.y = 0.0
			var len := d.length()
			var over := ra + rb - len
			if over > deep and len > 0.001:
				deep = over
				n = d / len
				arm_a = i
				arm_b = k
	if deep <= 0.0:
		return 0.0
	var ma := CarDB.MASS[a.model]
	var mb := CarDB.MASS[b.model]
	var share := 1.0 if fixed else mb / (ma + mb)
	a.pos -= n * deep * share
	if not fixed:
		b.pos += n * deep * (1.0 - share)
	var into := (a.vel - b.vel).dot(n)
	if into <= 0.0:
		return 0.0
	var give := into * (1.0 + BOUNCE)
	a.vel -= n * give * share
	a.spin = clampf(a.spin - (fa * arm_a).cross(n).y * into * 0.14 * share, -4.0, 4.0)
	if not fixed:
		b.vel += n * give * (1.0 - share)
		b.spin = clampf(b.spin + (fb * arm_b).cross(n).y * into * 0.14 * (1.0 - share), -4.0, 4.0)
	return into
