class_name BoatMotor
extends RefCounted
## How boats move. The water carries one at four points, more the deeper each is in it, so
## it bobs, digs its nose in and leans as a floating thing does. The propeller pushes from
## behind, the wheel turns it, and the keel keeps it from sliding off sideways: a boat
## goes on for a while the way it went, then follows its nose.
##
## Like CarMotor this knows nothing but the state, the command and the island, so
## that a client can replay it.

const ROUGH := 0.13 ## metres: how high the water is that a fast boat runs over
const RUBS := 0.28 ## of a hull on sand
const DRAGS := 0.65 ## and on dry land
const SHOVE := 7.0 ## m/s²: with the engine on one gets off a beach again, or a little further up
const BOUNCE := 0.2
const SCRAPE := 0.25
const FULL := 2.6 ## how many times its share of the weight one corner is carried with at most


## How high the water is there for a boat that goes over it that fast. One that lies still
## has none of it: how it rocks then is only drawn.
static func waves(x: float, z: float, speed: float, long: float) -> float:
	return (sin(x * 0.35 + z * 0.13) + sin(z * 0.41 - x * 0.22)) * 0.5 * ROUGH * minf(speed / 12.0, 1.0) / (1.0 + long * 0.16)


static func step(c: CarState, cmd: InputCmd, plan: Island, dt: float) -> void:
	var m := c.model
	var i := m - CraftDB.FIRST
	var ease := CarMotor.ease_of(m)
	var b := Basis(c.rot)
	var up := b.y
	var right := b.x
	var fwd := -b.z
	var ahead_flat := Vector3(fwd.x, 0.0, fwd.z).normalized()
	var side_flat := Vector3(-ahead_flat.z, 0.0, ahead_flat.x)
	var gas := cmd.move_y / 127.0
	var hand := cmd.buttons & InputCmd.JUMP != 0
	if c.dead or hand or c.fuel <= 0.0 and (m != CarDB.HALYARD or gas < 0.0): # with a dry tank one can still sail
		gas = 0.0
	var vel := c.vel
	var turn := c.turn
	vel.y -= CarMotor.GRAVITY * dt
	var high := CarDB.CENTRE[m]
	var ahead := CarDB.AHEAD[m]
	var com := c.pos + up * high + fwd * ahead
	var top := CarDB.TOP[m]
	var long := CarDB.HALF_LONG[m]
	var wide := CarDB.HALF_WIDE[m]
	var along := vel.dot(ahead_flat)
	var speed := absf(along)
	var r := clampf(along / top, 0.0, 1.2)
	c.bump = 0.0
	c.brakes = hand or gas < 0.0
	c.power = move_toward(c.power, gas, CraftDB.LAG[i] * dt)
	c.steer = move_toward(c.steer, 0.0 if c.dead else cmd.move_x / 127.0, (3.5 if absf(cmd.move_x) < 8 else 2.5) * dt)

	# --- what carries it
	var soft := CraftDB.SOFT[i]
	var reach := long * 0.6
	var out := wide * 0.75
	var share := 0.5 + ahead / (reach * 2.0)
	var glide := smoothstep(0.18, 0.6, r)
	var rise := CraftDB.RISE[i] * glide
	var trim := CraftDB.TRIM[i] * reach * (smoothstep(0.06, 0.3, r) * (1.0 - 0.55 * smoothstep(0.35, 0.8, r))) * clampf(0.3 + c.power, 0.0, 1.0)
	# Its weight leans over with it, which makes it lean further than the water alone would.
	var lean := CraftDB.BANK[i] * out * (1.0 - high * soft / (out * out)) * c.steer * clampf(r * 1.8, 0.0, 1.0)
	var damp := 1.1 * sqrt(CarMotor.GRAVITY / soft)
	if c.dead: # it goes down slowly
		damp = minf(damp, 1.8)
	var wet := 0.0
	var stern := 0.0
	var push := Vector3.ZERO
	var twist := Vector3.ZERO
	var dry := Island.WATER_Y + 0.6 + rise + trim + absf(lean)
	if com.y - high - long < dry:
		for k in 4:
			var f := 1.0 if k < 2 else -1.0
			var s := 1.0 if k & 1 else -1.0
			var p := c.pos + fwd * f * reach + right * s * out
			var d := Island.WATER_Y + waves(p.x, p.z, speed, long) + rise + trim * f - lean * s - p.y
			var part := (share if k < 2 else 1.0 - share) * 0.5
			var lift := clampf(1.0 + d / soft, 0.0, FULL)
			if lift <= 0.0:
				continue
			var under := minf(lift, 1.0)
			wet += under * 0.25
			if k > 1:
				stern += under * 0.5
			if c.dead: # it has sprung a leak, the bow first
				lift = minf(lift, 1.0) * (0.8 if k < 2 else 0.9)
			var arm := p - com
			var v := vel + turn.cross(arm)
			var force := Vector3(0, part * (CarMotor.GRAVITY * lift - damp * (v.y + CarMotor.GRAVITY * dt) * under), 0) # it has fallen already, but was not moving
			push += force
			twist += arm.cross(force)
	c.grounded = wet > 0.0

	# --- the propeller, the water that is in the way, and the keel
	if stern > 0.05 and not c.dead:
		push += fwd * CraftDB.PUSH[i] * (c.power if c.power > 0.0 else c.power * 0.5) * minf(stern * 1.5, 1.0)
	var slip := vel.dot(side_flat)
	c.slides = wet > 0.3 and absf(slip) > 2.2
	if wet > 0.0:
		var part := minf(wet * 1.4, 1.0)
		var full := CraftDB.PUSH[i] * (1.0 if along >= 0.0 else 0.5)
		var q := speed / (top if along >= 0.0 else CraftDB.BACK[i])
		# Without gas it comes down into the water again, which stops it far sooner.
		var slow := full * (0.15 * q + 0.85 * q * q) * (1.0 + 2.0 * (1.0 - absf(c.power)))
		if hand:
			slow += 1.0 + full * 0.5
		if c.dead:
			slow += speed * 0.8
		slow += 0.03
		push -= ahead_flat * signf(along) * minf(slow * part, speed / dt)
		push -= side_flat * slip * CraftDB.KEEL[i] * part
		# The wheel only turns a boat that moves, or whose propeller does.
		var way := maxf(speed, 2.5 * absf(c.power)) * (1.0 if along > -0.4 else -1.0)
		var rate := -c.steer * signf(way) * minf(absf(way) / CraftDB.TIGHT[i], CraftDB.SIDE[i] / maxf(absf(way), 0.1))
		turn.y += (rate - turn.y) * minf(CraftDB.QUICK[i] * part * dt, 1.0)
		var calm := minf((1.6 + 0.4 * damp) * part * dt, 0.5)
		turn.x -= turn.x * calm
		turn.z -= turn.z * calm
		if up.y < 0.4 and not c.dead: # nobody has to swim home because of a wave
			twist = Vector3.ZERO
			var over := up.cross(Vector3.UP)
			over = over.normalized() if over.length_squared() > 0.01 else fwd
			turn += (over * 2.4 - over * turn.dot(over)) * minf(5.0 * dt, 1.0)
	vel += push * dt
	turn += (right * twist.dot(right) * ease.x + up * twist.dot(up) * ease.y + fwd * twist.dot(fwd) * ease.z) * dt
	turn = turn.limit_length(6.0)
	if c.dead and wet > 0.0:
		vel.y = maxf(vel.y, -1.1)

	# --- where that takes it
	com += vel * dt
	var rot := c.rot
	var rate := turn.length()
	if rate > 0.00001:
		rot = (Quaternion(turn / rate, rate * dt) * rot).normalized()
		b = Basis(rot)
		up = b.y
		right = b.x
		fwd = -b.z

	# --- its keel on the ground
	var draft := CraftDB.DRAFT[i]
	var lies := 0
	var here := com - up * high - fwd * ahead
	if plan.look(here.x, here.z, here.y + 1.5, true).x > here.y - draft - 2.0 - long * 0.12 or up.y < 0.8:
		var flat := Vector3.ZERO
		var deepest := 0.0
		var dug := 0.0
		for k in 7: # the bow, the keel, and the corners of its bottom
			var e := Vector3(0, -draft * 0.25, -long * 0.86)
			if k > 2:
				e = Vector3(wide * (0.85 if k & 1 else -0.85), -draft * 0.5, -long * 0.25 if k < 5 else long * 0.82)
				if up.y < 0.3: # on its side, or upside down
					e.y = CarDB.HIGH[m] * 0.6
			elif k > 0:
				e = Vector3(0, -draft, -long * 0.3 if k == 1 else long * 0.75)
			var arm := b * (e - Vector3(0, high, -ahead))
			var p := com + arm
			var deep := plan.look(p.x, p.z, p.y + 1.2 + draft, true).x - p.y
			if deep > -0.03:
				lies += 1
				dug = maxf(dug, p.y - Island.WATER_Y)
			if deep <= 0.0 or deep > 3.0:
				continue
			if flat == Vector3.ZERO:
				var y := com.y + 1.0
				flat = Vector3(plan.look(p.x - 1.0, p.z, y, true).x - plan.look(p.x + 1.0, p.z, y, true).x, 2.0,
						plan.look(p.x, p.z - 1.0, y, true).x - plan.look(p.x, p.z + 1.0, y, true).x)
				flat.y = maxf(flat.y, (absf(flat.x) + absf(flat.z)) * 0.8)
				flat = flat.normalized()
			deepest = maxf(deepest, deep)
			var v := vel + turn.cross(arm)
			var into := -v.dot(flat)
			if into <= 0.0:
				continue
			var a := arm.cross(flat)
			var j := into / (1.0 + CarMotor.give(a, right, up, fwd, ease))
			if into > 4.0:
				c.bump = maxf(c.bump, j * 0.8)
			var past := v + flat * into
			var drag := past.length()
			var hit := flat * j
			if drag > 0.001:
				past /= drag
				hit -= past * minf((RUBS if p.y < Island.WATER_Y + 0.6 else DRAGS) * j, drag / (1.0 + CarMotor.give(arm.cross(past), right, up, fwd, ease)))
			vel += hit
			a = arm.cross(hit)
			turn += right * a.dot(right) * ease.x + up * a.dot(up) * ease.y + fwd * a.dot(fwd) * ease.z
		if lies > 0:
			com += Vector3.UP * minf(deepest * 0.35, 0.2)
			turn *= 1.0 - 1.2 * dt
			c.grounded = true
			if dug < 0.8 and gas != 0.0 and vel.length_squared() < 1.5:
				vel += ahead_flat * gas * SHOVE * dt

	# --- its sides against docks, walls and piles
	here = com - up * high - fwd * ahead
	var low := here.y - 0.1
	for ring in CarMotor.rings(m):
		var cx := here.x + ahead_flat.x * ring.x + side_flat.x * ring.y
		var cz := here.z + ahead_flat.z * ring.x + side_flat.z * ring.y
		var free := plan.push_out(cx, cz, ring.z, low, low + CraftDB.TALL[i])
		var off := Vector3(free.x - cx, 0.0, free.y - cz)
		var deep := off.length()
		if deep < 0.0005:
			continue
		var n := off / deep
		com += off
		var arm := Vector3(free.x, com.y, free.y) - n * ring.z - com
		var hit := _strike(vel, turn, arm, n, ease.y, c)
		vel += hit
		turn.y += arm.cross(hit).y * ease.y
	# What stands up from it does not go through a bridge.
	if CraftDB.MAST[i] > 0.0:
		var p := com + ahead_flat * long * 0.12
		var over := plan.look(p.x, p.z, com.y + CraftDB.MAST[i], true).x
		if over > com.y + 2.5:
			var way := Vector3(vel.x, 0.0, vel.z)
			if way.length_squared() > 0.04:
				c.bump = maxf(c.bump, way.length())
				com -= way * dt * 1.5
				vel -= way * (1.0 + BOUNCE)
			else:
				com -= ahead_flat * dt

	# What hardly moves lies still, for good: then the server need not look at it.
	if gas == 0.0 and absf(c.power) < 0.01 and (absf(cmd.move_x) < 8 or lies > 1) and vel.length_squared() < 0.0025 and turn.length_squared() < 0.0008:
		if lies > 1 or not c.dead and wet > 0.9 and absf(com.y - up.y * high - Island.WATER_Y) < 0.08 and up.y > 0.99:
			vel = Vector3.ZERO
			turn = Vector3.ZERO
			c.power = 0.0
	c.pos = com - up * high - fwd * ahead
	c.vel = vel
	c.turn = turn
	c.lie(rot)


## What a wall gives back to a hull that runs into it.
static func _strike(vel: Vector3, turn: Vector3, arm: Vector3, n: Vector3, ease: float, c: CarState) -> Vector3:
	var v := vel + turn.cross(arm)
	v.y = 0.0
	var into := -v.dot(n)
	if into <= 0.0:
		return Vector3.ZERO
	var a := arm.cross(n).y
	var j := into * (1.0 + BOUNCE) / (1.0 + a * a * ease)
	c.bump = maxf(c.bump, j / (1.0 + BOUNCE))
	var past := v + n * into
	var drag := past.length()
	var hit := n * j
	if drag > 0.001:
		past /= drag
		a = arm.cross(past).y
		hit -= past * minf(SCRAPE * j, drag / (1.0 + a * a * ease))
	return hit


## Lies there, clear of the dock, but next to it: a narrow one in a wide berth is moved over.
static func put(c: CarState, plan: Island, pos: Vector3, yaw: float) -> void:
	for over: float in [0.0, 0.4, -0.4, 0.8, -0.8, 1.2, -1.2, 1.6, -1.6]:
		c.pos = pos
		c.face(yaw)
		c.turn = Vector3.ZERO
		c.vel = Vector3.ZERO
		var fwd := c.forward()
		var right := Vector3(-fwd.z, 0.0, fwd.x)
		c.pos += right * over
		_clear(c, plan, fwd, right)
		if ashore(c, plan, 0).y > Island.WATER_Y:
			return
	c.pos = pos
	_clear(c, plan, c.forward(), c.forward().cross(Vector3.UP))


static func _clear(c: CarState, plan: Island, fwd: Vector3, right: Vector3) -> void:
	for tries in 4:
		var moved := 0.0
		for ring in CarMotor.rings(c.model):
			var x := c.pos.x + fwd.x * ring.x + right.x * ring.y
			var z := c.pos.z + fwd.z * ring.x + right.z * ring.y
			var free := plan.push_out(x, z, ring.z + 0.12, c.pos.y - 0.1, c.pos.y + CraftDB.TALL[c.model - CraftDB.FIRST])
			c.pos += Vector3(free.x - x, 0.0, free.y - z)
			moved += absf(free.x - x) + absf(free.y - z)
		if moved < 0.002:
			return


## Where somebody gets who leaves it from that seat: onto a dock beside it if there is one,
## or a beach, and else into the water.
static func ashore(c: CarState, plan: Island, seat: int) -> Vector3:
	var fwd := c.forward()
	var right := Vector3(-fwd.z, 0.0, fwd.x)
	var sits := CraftDB.seat(c.model, seat)
	var long := CarDB.HALF_LONG[c.model]
	var best := Vector3.INF
	var least := 1e9
	for k in range(-8, 9):
		var along := long * k / 8.0
		for side: float in [-1.0, 1.0]:
			var off := CraftDB.wide_at(c.model, along) + 0.75
			var at := c.pos + fwd * along + right * side * off
			var top := maxf(plan.ground(at.x, at.z, c.pos.y + 2.4).x, plan.top_under(at.x, at.z, 0.25, c.pos.y + 2.4))
			var dry := top > Island.WATER_Y - 0.4
			at.y = top if dry else maxf(top, Island.WATER_Y - FootMotor.FLOAT)
			if plan.push_out(at.x, at.z, 0.3, at.y + 0.5, at.y + 1.7).distance_to(Vector2(at.x, at.z)) > 0.05:
				continue
			var far := Vector2(-Boarding.leaves(c.model, seat, side) - along, side * off - sits.x).length() + (0.0 if dry else 100.0) + maxf(at.y - c.pos.y - 0.8, 0.0) * 3.0
			if far < least:
				least = far
				best = at
	return best if best != Vector3.INF else c.pos + Vector3(0, CarDB.HIGH[c.model] * 0.5, 0)
