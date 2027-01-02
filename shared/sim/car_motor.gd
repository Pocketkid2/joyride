class_name CarMotor
extends RefCounted
## How cars drive. Nothing pushes a car but its four tyres.
##
## A car is one stiff body with a weight, a middle of that weight and a resistance to
## being turned. Under each corner a spring stands on a wheel, and the wheel stands on
## the road. Each step asks every wheel three things: how hard the spring presses it
## down, which way the road runs away under it, and how much of what engine, brakes and
## steering ask of it the tyre can give with that weight on it. The four answers move
## the body and turn it, and all the rest follows: the nose dives when it brakes, it
## leans out of a bend, the inside wheels leave the road when it is tall and quick, and
## the tail comes round when the back tyres have been asked for too much.
##
## Forces here are per tonne, that is, as the m/s² they give the car. What it weighs
## counts where two cars meet.
##
## It is not a body of the engine's own physics because a client has to be able to
## replay a dozen steps in one frame, to the same result as the server's.

const GRAVITY := 9.81
const BRAKE := 14.0
const BACK_TOP := 9.0 ## m/s in reverse
const ROLL := 0.35 ## rolling to a stop
const DRAG := 0.0009
const COAST := 1.6 ## the engine holds it back when nobody is on the gas

const LOCK := 0.62 ## radians, the furthest the front wheels turn
const PEAK := 0.085 ## the angle between where a tyre points and where it goes at which it holds best
const PEAK_BACK := 0.075
const USE := 0.12 ## how far the front wheels turn at most from the way they go
const CREEP := 0.5 ## m/s sideways: below 13 mph a tyre holds best at this, whatever the angle
const DAMP := 0.42 ## share of the damping that would stop all bouncing
const TRAVEL := 0.1 ## metres a spring gives beyond where it stands, before it is hard
const WALL := 0.75 ## metres: a step in the ground that no wheel gets over
const LENGTHWAYS := 1.25 ## how much better a tyre holds the way it rolls than sideways

const BOUNCE := 0.2
const SCRAPE := 0.35 ## of metal along a wall
const SKID := 0.55 ## and along the road

const TIP := 2.0 ## radians a second: how quickly the stick turns a car over its nose in the air
const TIP_GAIN := 3.6 ## and how quickly it gets there, per second
const SPIN := 2.6 ## the same about the line from its nose to its tail
const SPIN_GAIN := 5.0

## How well tyres hold on what Island.look says is there: road, paving, yard, grass, water, sand, dirt.
const HOLDS: Array[float] = [1.0, 1.0, 1.0, 0.82, 0.6, 0.74, 0.86]

static var _edges: Array[PackedVector3Array] = [] ## of each model: the corners of its body, from its middle of weight
static var _ease := PackedVector3Array() ## and how easily it turns about its own three axes
static var _rings: Array[PackedVector3Array] = [] ## the circles that stand for its body where it meets others: how far ahead, how far to the right, how wide


## Once, before anything drives.
static func _measure() -> void:
	var ease := PackedVector3Array()
	var edges: Array[PackedVector3Array] = []
	var all: Array[PackedVector3Array] = []
	for m in CarDB.ALL:
		var l := CarDB.HALF_LONG[m] * 2.0
		var w := CarDB.HALF_WIDE[m] * 2.0
		var h := CarDB.HIGH[m]
		if CarDB.KIND[m] >= CarDB.PLANE: # most of its weight is near its middle
			var span := AirDB.reach(m) * (2.0 if AirDB.wings(m) else 0.9)
			ease.append(Vector3(1.0 / (l * l * 0.024), 1.0 / ((l * l + span * span) * 0.0125), 1.0 / (span * span * 0.0096)))
			edges.append(PackedVector3Array())
			all.append(AirMotor.rings(m))
			continue
		ease.append(Vector3(1.0 / ((l * l + h * h) * 0.072), 1.0 / ((l * l + w * w) * 0.075), 1.0 / ((w * w + h * h) * 0.085)))
		var from := Vector3(0, CarDB.CENTRE[m], -CarDB.AHEAD[m])
		var box := CarShape.has_box(m)
		var e := PackedVector3Array()
		for s: float in [-1.0, 1.0]:
			for f: float in [-1.0, 1.0]:
				e.append(Vector3(s * w * 0.5, 0.24, f * l * 0.48) - from)
				e.append(Vector3(s * w * (0.49 if box else 0.4), h, l * (f * 0.42 if box else 0.06 + f * 0.2)) - from)
		edges.append(e)
		all.append(_circles(m))
	_edges = edges
	_rings = all
	_ease = ease


## A car is three circles in a row, a boat as many as it takes, smaller towards the bow.
static func _circles(m: int) -> PackedVector3Array:
	var l := CarDB.HALF_LONG[m]
	var w := CarDB.HALF_WIDE[m]
	if not CarDB.is_craft(m):
		return [Vector3(l - w, 0, w), Vector3(0, 0, w), Vector3(w - l, 0, w)]
	var row := PackedVector3Array()
	var at := w - l
	while true:
		var r := CraftDB.wide_at(m, at)
		if at + r >= l:
			row.append(Vector3(l - r, 0, r))
			return row
		row.append(Vector3(at, 0, r))
		at += r * 0.9
	return row


static func rings(m: int) -> PackedVector3Array:
	if _ease.is_empty():
		_measure()
	return _rings[m]


static func ease_of(m: int) -> Vector3:
	if _ease.is_empty():
		_measure()
	return _ease[m]


## The furthest the front wheels turn at a speed, in radians. More would only make
## them slide: this is what the bend needs that the tyres can just hold, and the angle
## at which they hold best.
static func steer_limit(m: int, speed: float) -> float:
	return minf(LOCK, CarDB.BASE[m] * CarDB.GRIP[m] * 0.88 * GRAVITY / maxf(speed * speed, 1.0) + PEAK * 0.4)


static func step(c: CarState, cmd: InputCmd, plan: Island, dt: float) -> void:
	if _ease.is_empty():
		_measure()
	var m := c.model
	if CarDB.is_craft(m):
		if CarDB.KIND[m] == CarDB.BOAT:
			BoatMotor.step(c, cmd, plan, dt)
		else:
			AirMotor.step(c, cmd, plan, dt)
		return
	if m == CarDB.FIRETAIL:
		JetDrive.step(c, cmd, plan, dt)
		if c.vel.length_squared() > JetDrive.QUICK * JetDrive.QUICK:
			_drive(c, cmd, plan, dt * 0.5)
			var hit := c.bump
			_drive(c, cmd, plan, dt * 0.5)
			c.bump = maxf(c.bump, hit)
			return
	_drive(c, cmd, plan, dt)


static func _drive(c: CarState, cmd: InputCmd, plan: Island, dt: float) -> void:
	var m := c.model
	var jets := m == CarDB.FIRETAIL
	var b := Basis(c.rot)
	var up := b.y
	var right := b.x
	var fwd := -b.z
	var gas := cmd.move_y / 127.0
	var hand := cmd.buttons & InputCmd.JUMP != 0
	if c.dead:
		gas = 0.0
	var vel := c.vel
	var turn := c.turn
	vel.y -= GRAVITY * dt
	var high := CarDB.CENTRE[m]
	var ahead := CarDB.AHEAD[m]
	var com := c.pos + up * high + fwd * ahead
	var ease := _ease[m]
	var along := vel.dot(fwd)
	var speed := absf(along)
	c.bump = 0.0
	c.brakes = hand or gas < 0.0 and along > 0.5 or gas > 0.0 and along < -0.5

	# The stick turns the front wheels, and that is all it does. When the tail goes
	# another way than the nose points there is more room to steer into the slide, and
	# the wheels go part of that way by themselves, as they do on a real car.
	var limit := steer_limit(m, speed)
	var off_nose := 0.0
	var drift := 0.0
	var want := cmd.move_x / 127.0 * limit
	if along > 4.0:
		var sideways := vel.dot(right)
		var round_it := -turn.dot(up) * CarDB.BASE[m] * 0.5
		off_nose = atan2(sideways, along)
		drift = atan2(sideways - round_it, along)
		drift -= clampf(drift, -0.06, 0.06)
		want += cmd.move_x / 127.0 * absf(drift) + drift * 0.85
		# They never point much further off than the tyres can use from the way that
		# end of the car goes: beyond that they would only slide, and turn it less.
		var goes := atan2(sideways + round_it, along)
		var use := lerpf(LOCK, USE, clampf(along * 0.5 - 2.0, 0.0, 1.0))
		want = clampf(want, goes - use, goes + use)
	want = clampf(want, -LOCK, LOCK) / LOCK
	var quick := 1.0 + 3.6 * limit / LOCK + absf(drift) * 4.0
	if signf(want) != signf(c.steer) or absf(want) < absf(c.steer):
		quick *= 1.6
	c.steer = move_toward(c.steer, want, quick * dt)

	# --- the four wheels
	var touching := 0
	var rub := false ## some of the body may be on the ground
	var slides := false
	var push := Vector3.ZERO
	var twist := Vector3.ZERO
	if up.y > 0.25:
		var half := CarDB.BASE[m] * 0.5
		var out := CarDB.TRACK[m]
		var fl := c.pos + fwd * half - right * out
		var fr := c.pos + fwd * half + right * out
		var bl := c.pos - fwd * half - right * out
		var br := c.pos - fwd * half + right * out
		var g0 := plan.look(fl.x, fl.z, fl.y + 0.8)
		var g1 := plan.look(fr.x, fr.z, fr.y + 0.8)
		var g2 := plan.look(bl.x, bl.z, bl.y + 0.8)
		var g3 := plan.look(br.x, br.z, br.y + 0.8)
		# How the road lies under them. Kerbs lift a wheel but tilt nothing, and neither
		# does the void beside a bridge, or a wall.
		var y0 := clampf(g0.x, fl.y - 0.5, fl.y + WALL)
		var y1 := clampf(g1.x, fr.y - 0.5, fr.y + WALL)
		var y2 := clampf(g2.x, bl.y - 0.5, bl.y + WALL)
		var y3 := clampf(g3.x, br.y - 0.5, br.y + WALL)
		var run := maxf(half * 4.0 * Vector2(fwd.x, fwd.z).length(), 1.0)
		var rise := clampf((y0 + y1 - y2 - y3) / run, -1.2, 1.2)
		var lean := clampf((y1 + y3 - y0 - y2) / (out * 4.0), -1.2, 1.2)
		var n := Vector3(-fwd.x * rise - right.x * lean, 1.0, -fwd.z * rise - right.z * lean).normalized()

		var spring := CarDB.SPRING[m]
		var sag := GRAVITY / spring
		var damp := DAMP * sqrt(spring) * 0.5
		var grip0 := CarDB.GRIP[m]
		var front := CarDB.FRONT[m]
		var angle := c.steer * LOCK
		# Both front wheels stand at right angles to the line to the middle of the bend,
		# so the inner one is turned further. With both the same they would work against
		# each other, and the car would not go where they point.
		var turned := sin(angle)
		var inner := turned * out / CarDB.BASE[m]
		var aim_l := fwd * (cos(angle) + inner) + right * turned
		var aim_r := fwd * (cos(angle) - inner) + right * turned
		aim_l = (aim_l - n * aim_l.dot(n)).normalized()
		aim_r = (aim_r - n * aim_r.dot(n)).normalized()
		var straight := (fwd - n * fwd.dot(n)).normalized()
		# The electronics keep the engine from asking more of a tyre than it has. Cars
		# with few of them can be brought round with the gas.
		var most_pull := LENGTHWAYS * (1.12 - 0.03 * CarDB.CALM[m])
		# What the pedals ask for, for the whole car.
		var drive := 0.0
		var stop := ROLL
		if gas != 0.0 and signf(gas) != signf(along) and speed > 0.6:
			stop = BRAKE * absf(gas)
		elif gas > 0.0:
			drive = CarDB.PULL[m] * gas * maxf(1.0 - along / CarDB.TOP[m], 0.0) * (1.25 if along < 14.0 else 1.0)
		elif gas < 0.0:
			drive = CarDB.PULL[m] * 0.7 * gas * maxf(1.0 + along / BACK_TOP, 0.0)
		else:
			stop += COAST
			if speed < 1.0: # it is left in gear
				stop += 6.0
		if drive != 0.0 and c.fuel <= 0.0: # nothing left in the tank
			drive = 0.0
			stop += COAST
		for i in 4:
			var p := fl if i == 0 else (fr if i == 1 else (bl if i == 2 else br))
			var g := g0 if i == 0 else (g1 if i == 1 else (g2 if i == 2 else g3))
			var lift := g.x + g.z - p.y
			if lift > WALL + speed * 0.012:
				# A quay or a terrace stops it.
				var off := Vector3(com.x - p.x, 0.0, com.z - p.z).normalized()
				var into := -vel.dot(off)
				if into > 0.0:
					vel += off * into * (1.0 + BOUNCE)
					push -= off * push.dot(off)
					c.bump = maxf(c.bump, into)
				com += off * 0.05
				rub = true
				continue
			var press := sag + lift * n.y
			if press <= 0.0:
				continue
			if press > sag + TRAVEL + 0.06:
				rub = true
			touching += 1
			p.y += lift
			var r := p - com
			var v := vel + turn.cross(r)
			var load := spring * 0.25 * press - damp * (v.dot(n) + GRAVITY * dt)
			if press > sag + TRAVEL:
				if v.dot(n) < (-7.0 if not jets else -JetDrive.CATCHES): # down hard after a jump
					c.bump = maxf(c.bump, v.dot(n) * -0.5)
				load += spring * (press - sag - TRAVEL)
			if load <= 0.0:
				continue
			load = minf(load, 32.0)
			# Twice the weight does not hold twice as well.
			var grip := grip0 * load * clampf(1.1 - 0.1 * load / (GRAVITY * 0.25), 0.72, 1.06) * HOLDS[int(g.y)]
			var dir := aim_l if i == 0 else aim_r
			var peak := PEAK
			if i > 1:
				grip *= CarDB.TAIL[m]
				dir = straight
				peak = PEAK_BACK
			var side := dir.cross(n)
			var vx := v.dot(dir)
			var vy := v.dot(side)
			var fx := 0.0
			var fy := 0.0
			if hand and i > 1:
				# Nearly locked: it rubs, and holds sideways only part of what it could. The
				# quicker the car, the larger that part: in a street the tail comes round, on
				# a highway the handbrake is first of all a brake.
				var rate := sqrt(vx * vx + vy * vy)
				fx = -vx * grip * clampf(0.35 + speed * 0.02, 0.5, 0.95) / (rate + 0.5)
				fy = -clampf(vy / maxf(absf(vx) * peak * 1.6, 1.0), -1.0, 1.0) * grip * clampf(speed * 0.03 + 0.2, 0.45, 1.0)
				if rate > 3.0:
					slides = true
			else:
				var slip := vy / maxf(absf(vx) * peak, CREEP)
				var s := absf(slip)
				fy = -signf(slip) * grip * (s * (1.5 - 0.5 * s * s) if s < 1.0 else maxf(1.0 - 0.035 * (s - 1.0), 0.84))
				if s > (1.7 if speed < 11.0 else 1.3) and speed > 3.0:
					slides = true
				if drive != 0.0:
					fx = drive * 0.5 * (front if i < 2 else 1.0 - front)
					var left := grip * most_pull
					if CarDB.CALM[m] > 5.0: # of what the bend leaves
						left *= sqrt(maxf(1.0 - fy * fy / (grip * grip), 0.09))
					if absf(fx) > left:
						slides = slides or CarDB.PULL[m] > 9.0 and absf(fx) > grip * 1.35 and speed < 9.0
						fx = signf(fx) * left
				fx -= signf(vx) * minf(minf(stop * load / GRAVITY, grip * LENGTHWAYS), absf(vx) / dt * load / GRAVITY)
				# Both together cannot be had: who brakes hard steers less.
				var all := sqrt(fx * fx / (LENGTHWAYS * LENGTHWAYS) + fy * fy)
				if all > grip:
					var k := grip / all
					fx *= k
					fy *= k
			var f := n * load + dir * fx + side * fy
			push += f
			twist += r.cross(f)
	else:
		rub = true
	if touching < 3 or up.y < 0.9:
		rub = true

	# On its side or its roof: whoever sits in it can rock it back over with the stick, once
	# it has come to rest. While it is still falling over nothing helps.
	if cmd.move_x != 0 and not c.dead and c.grounded and touching < 3 and vel.length_squared() < 36.0 and c.tipped():
		var how := cmd.move_x / 127.0
		if turn.dot(fwd) * signf(how) < minf(2.6, 2.0 / high):
			twist += fwd * how * GRAVITY * 1.75 * maxf(maxf(high, CarDB.HALF_WIDE[m]), (CarDB.HIGH[m] - high) * 0.68)
	# In the air the stick tilts it: ahead and back over its nose, to the sides about
	# its length. A hop over a kerb is too low for that, so nothing happens there.
	elif touching == 0 and not c.grounded and not c.dead and c.trick <= JetDrive.LEAPS and (cmd.move_x != 0 or cmd.lean != 0):
		var free := clampf(com.y - high - plan.ground(com.x, com.z, com.y).x - 0.3, 0.0, 1.0) * minf(2.35 / CarDB.HALF_LONG[m], 1.0)
		if cmd.lean != 0:
			turn += right * _tilt(turn.dot(right), cmd.lean / -127.0 * TIP, TIP_GAIN * free * dt)
		if cmd.move_x != 0:
			turn += fwd * _tilt(turn.dot(fwd), cmd.move_x / 127.0 * SPIN, SPIN_GAIN * free * dt)

	vel += push * dt
	vel -= vel * minf(vel.length() * (DRAG if not jets else DRAG * 0.5), 0.5) * dt
	turn += (right * twist.dot(right) * ease.x + up * twist.dot(up) * ease.y + fwd * twist.dot(fwd) * ease.z) * dt
	turn = turn.limit_length(9.0)
	if touching > 2 and not hand:
		# The electronics brake a wheel when it turns quicker than a bend of that speed
		# would turn it. They give up once it goes sideways, and some cars have few.
		var yaw := turn.dot(up)
		var most := CarDB.GRIP[m] * GRAVITY * 1.12 / maxf(speed, 5.0)
		turn -= up * (yaw - clampf(yaw, -most, most)) * maxf(1.0 - absf(drift) * 4.0, 0.0) * CarDB.CALM[m] * dt
	if touching > 2 and absf(off_nose) < 1.4:
		# And they do not let the tail come further round than the driver can catch: at
		# walking pace the handbrake turns a car about, on a highway it only steps out.
		var room := clampf(6.5 / maxf(speed, 1.0), 0.14, 1.0) if hand else clampf(11.0 / maxf(speed, 1.0), 0.4, 0.9)
		var over := off_nose - clampf(off_nose, -room, room)
		if over != 0.0:
			var yaw := turn.dot(up)
			turn -= up * (over * 60.0 + (yaw * 11.0 if yaw * over > 0.0 else 0.0)) * dt
	if touching == 0:
		turn *= 1.0 - 0.25 * dt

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

	# Its corners on the ground.
	var lies := 0
	if rub:
		var flat := Vector3.ZERO
		var deepest := 0.0
		for e in _edges[m]:
			var r := b * e
			var p := com + r
			var deep := plan.ground(p.x, p.z, p.y + 1.0).x - p.y
			if deep > -0.03:
				lies += 1
			if deep <= 0.0 or deep > 2.5:
				continue
			if flat == Vector3.ZERO:
				flat = Vector3(plan.look(com.x - 0.8, com.z, com.y + 0.5).x - plan.look(com.x + 0.8, com.z, com.y + 0.5).x, 1.6,
						plan.look(com.x, com.z - 0.8, com.y + 0.5).x - plan.look(com.x, com.z + 0.8, com.y + 0.5).x).normalized()
			deepest = maxf(deepest, deep)
			var v := vel + turn.cross(r)
			var into := -v.dot(flat)
			if into <= 0.0:
				continue
			var a := r.cross(flat)
			var j := into * (1.15 if into > 2.0 else 1.0) / (1.0 + give(a, right, up, fwd, ease))
			if into > 5.0:
				c.bump = maxf(c.bump, j * 0.8)
			var along_it := v + flat * into
			var drag := along_it.length()
			var hit := flat * j
			if drag > 0.001:
				along_it /= drag
				hit -= along_it * minf(SKID * j, drag / (1.0 + give(r.cross(along_it), right, up, fwd, ease)))
			vel += hit
			a = r.cross(hit)
			turn += right * a.dot(right) * ease.x + up * a.dot(up) * ease.y + fwd * a.dot(fwd) * ease.z
		if lies > 0:
			com += flat * minf(deepest * 0.4, 0.25)
			turn *= 1.0 - 1.2 * dt

	# --- three circles along it against everything solid
	var wide := CarDB.HALF_WIDE[m]
	var reach := CarDB.HALF_LONG[m] - wide
	var low := com.y - (high if up.y > 0.5 else wide)
	for k: float in [1.0, -1.0, 0.0]:
		var cx := com.x + fwd.x * (reach * k - ahead)
		var cz := com.z + fwd.z * (reach * k - ahead)
		var free := plan.push_out(cx, cz, wide, low + 0.45, low + 1.3)
		var off := Vector3(free.x - cx, 0.0, free.y - cz)
		var deep := off.length()
		if deep < 0.0005:
			continue
		var n := off / deep
		com += off
		var r := Vector3(free.x, com.y, free.y) - n * wide - com
		var v := vel + turn.cross(r)
		v.y = 0.0
		var into := -v.dot(n)
		if into <= 0.0:
			continue
		var a := r.cross(n).y
		var j := into * (1.0 + BOUNCE) / (1.0 + a * a * ease.y)
		c.bump = maxf(c.bump, j / (1.0 + BOUNCE))
		var past := v + n * into
		var drag := past.length()
		var hit := n * j
		if drag > 0.001:
			past /= drag
			a = r.cross(past).y
			hit -= past * minf(SCRAPE * j, drag / (1.0 + a * a * ease.y))
		vel += hit
		turn.y += r.cross(hit).y * ease.y

	c.grounded = touching > 0 or lies > 0
	c.slides = slides
	var bottom := com.y - high
	if bottom < Island.WATER_Y - 0.15:
		var deep := Island.WATER_Y - bottom
		var slow := 1.0 - minf(deep, 1.0) * 2.5 * dt
		vel.x *= slow
		vel.z *= slow
		turn *= slow
		if deep > 0.9:
			c.dead = true
			vel.y = maxf(vel.y, -1.4)
	elif touching > 0: # through a stream one can drive, but not fast
		var deep := plan.wades(com.x, com.z, bottom)
		if deep > 0.05:
			var slow := 1.0 - minf(deep, 0.8) * 1.6 * dt
			vel.x *= slow
			vel.z *= slow
	# What hardly moves stands still, for good: then the server need not look at it.
	var hardly := 0.0016 if touching > 1 else (0.06 if lies > 2 else 0.0)
	if gas == 0.0 and vel.length_squared() < hardly and turn.length_squared() < hardly * 1.5 and (cmd.move_x == 0 or touching > 2):
		vel = Vector3.ZERO
		turn = Vector3.ZERO
	c.pos = com - up * high - fwd * ahead
	c.vel = vel
	c.turn = turn
	c.lie(rot)


## How much quicker or slower it turns after a step in which the stick asks for `want`.
## Whoever steers against a spin gets out of it quicker than they got in.
static func _tilt(has: float, want: float, most: float) -> float:
	if has * want < 0.0:
		most *= 1.6
	elif absf(has) > absf(want): # the ramp gave it more than that already
		return 0.0
	return clampf(want - has, -most, most)


## How much a push at the end of an arm turns a body rather than moving it.
static func give(a: Vector3, right: Vector3, up: Vector3, fwd: Vector3, ease: Vector3) -> float:
	var x := a.dot(right)
	var y := a.dot(up)
	var z := a.dot(fwd)
	return x * x * ease.x + y * y * ease.y + z * z * ease.z


## How a car that nobody drives stands on the ground.
static func stand(plan: Island, pos: Vector3, yaw: float, model: int) -> Basis:
	var fwd := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var right := Vector3(-fwd.z, 0.0, fwd.x)
	var l := CarDB.BASE[model] * 0.5
	var w := CarDB.HALF_WIDE[model]
	var up := Vector3.UP
	if pos.y > Island.WATER_Y - 1.5:
		var y := pos.y + 1.0
		var f := plan.ground(pos.x + fwd.x * l, pos.z + fwd.z * l, y).x
		var b := plan.ground(pos.x - fwd.x * l, pos.z - fwd.z * l, y).x
		var r := plan.ground(pos.x + right.x * w, pos.z + right.z * w, y).x
		var s := plan.ground(pos.x - right.x * w, pos.z - right.z * w, y).x
		if absf(f - b) < l * 2.2 and absf(r - s) < w * 1.6 and absf((f + b) * 0.5 - pos.y) < 1.0:
			fwd = (fwd * l * 2.0 + Vector3.UP * (f - b)).normalized()
			right = (right * w * 2.0 + Vector3.UP * (r - s)).normalized()
			up = right.cross(fwd).normalized()
	return Basis(fwd.cross(up).normalized(), up, -fwd)


## Put a car there on its wheels, ready to drive.
static func put(c: CarState, plan: Island, pos: Vector3, yaw: float) -> void:
	c.pos = pos
	c.lie(Quaternion(stand(plan, pos, yaw, c.model)))
	c.turn = Vector3.ZERO


## How far each wheel is up in its arch: front left, front right, back left, back right.
static func wheels(plan: Island, pos: Vector3, b: Basis, model: int) -> Vector4:
	if b.y.y < 0.4:
		return Vector4.ONE * -0.07
	var half := b.z * CarDB.BASE[model] * 0.5
	var out := b.x * CarDB.TRACK[model]
	var y := Vector4.ZERO
	for i in 4:
		var p := pos + (half if i > 1 else -half) + (out if i & 1 else -out)
		var g := plan.ground(p.x, p.z, p.y + 0.8).x - p.y
		y[i] = clampf(g / b.y.y, -0.09, 0.13) if g < WALL else 0.0
	return y


## Where a car's middle is on the ground, however it lies.
static func foot(c: CarState) -> Vector3:
	if CarDB.is_craft(c.model):
		return c.pos
	var up := c.rot * Vector3.UP
	if up.y > 0.9:
		return c.pos
	var half := CarDB.HIGH[c.model] * 0.5
	var mid := c.pos + up * half
	return Vector3(mid.x, mid.y - absf(up.y) * half - absf((c.rot * Vector3.RIGHT).y) * CarDB.HALF_WIDE[c.model], mid.z)


## And how far that is from its sides: on its side it is as wide as it was high.
static func half_wide(c: CarState) -> float:
	if CarDB.is_craft(c.model):
		return CarDB.HALF_WIDE[c.model]
	var up := c.rot * Vector3.UP
	if up.y > 0.9:
		return CarDB.HALF_WIDE[c.model]
	return lerpf(CarDB.HIGH[c.model] * 0.5, CarDB.HALF_WIDE[c.model], absf(up.y))


## The seat behind the door somebody at `at` stands next to, out of those that are free, a
## bit each; or -1. Ahead of the car or behind it, it is the wheel they are after. In
## anything else one can walk to every seat, so it is always the first that is free.
static func seat_from(c: CarState, at: Vector3, free: int) -> int:
	if CarDB.is_craft(c.model):
		for k in CarDB.SEATS[c.model]:
			if free & (1 << k):
				return k
		return -1
	var here := Basis(Vector3.UP, -c.yaw) * (at - foot(c))
	if free & 1 and absf(here.z) > CarDB.HALF_LONG[c.model] - 0.1 and absf(here.x) < CarDB.HALF_WIDE[c.model] + 0.2:
		return 0
	var best := -1
	var least := 1e9
	for k in CarDB.SEATS[c.model]:
		if free & (1 << k) == 0:
			continue
		var side := 1.0 if k % 2 == 1 else -1.0
		var span := CarShape.door_of(c.model, k)
		var d := Vector2(here.x - side * CarDB.HALF_WIDE[c.model], here.z - (span.x + span.y) * 0.5).length() + k * 0.05
		if d < least:
			least = d
			best = k
	return best


## Nobody walks through a car. One that moves shoves them along, and from KNOCK on, in m/s,
## knocks them off their feet: then `bump` says how hard.
const KNOCK := 3.5
const TOPPLE := 5.0 ## and from here on they do not land on them again

static func keep_out(st: ActorState, c: CarState) -> void:
	var d := st.pos - c.pos
	if CarDB.is_craft(c.model):
		var far := CarDB.reach(c.model) + 1.0
		if d.y < CarDB.HIGH[c.model] * 0.8 and d.y > -1.8 and d.x * d.x + d.z * d.z < far * far:
			_out_of_hull(st, c)
		return
	if d.x * d.x + d.z * d.z > 36.0:
		return
	d = st.pos - foot(c)
	if d.y > 1.2 or d.y < -1.6:
		return
	var fwd := c.forward()
	var r := FootMotor.RADIUS
	var a := d.x * fwd.x + d.z * fwd.z
	var b := -d.x * fwd.z + d.z * fwd.x
	var over_a := CarDB.HALF_LONG[c.model] + r - absf(a)
	var over_b := half_wide(c) + r - absf(b)
	if over_a <= 0.0 or over_b <= 0.0:
		return
	var n := fwd * (1.0 if a >= 0.0 else -1.0)
	if over_a < over_b:
		st.pos += n * over_a
	else:
		n = Vector3(-fwd.z, 0.0, fwd.x) * (1.0 if b >= 0.0 else -1.0)
		st.pos += n * over_b
	_shove(st, c, n)


static func _out_of_hull(st: ActorState, c: CarState) -> void:
	var fwd := c.forward()
	var deepest := 0.0
	var way := Vector3.ZERO
	for ring in rings(c.model):
		var d := Vector3(st.pos.x - c.pos.x - fwd.x * ring.x + fwd.z * ring.y, 0.0, st.pos.z - c.pos.z - fwd.z * ring.x - fwd.x * ring.y)
		var far := d.length()
		var over := ring.z + FootMotor.RADIUS - far
		if over > deepest:
			deepest = over
			way = d / far if far > 0.01 else Vector3(-fwd.z, 0.0, fwd.x)
	if deepest > 0.0:
		st.pos += way * deepest
		_shove(st, c, way)


static func _shove(st: ActorState, c: CarState, n: Vector3) -> void:
	var comes := c.vel.x * n.x + c.vel.z * n.z
	if comes <= 0.0:
		return
	var into := comes - st.vel.x * n.x - st.vel.z * n.z
	if comes > KNOCK and into > KNOCK: # off their feet
		st.vel = Vector3(c.vel.x, 0.0, c.vel.z) * 0.95 + n * 0.6 + Vector3(0, 2.2 + minf(into, 20.0) * 0.12, 0)
		st.grounded = false
		if into > TOPPLE:
			fall_over(st)
		if into > st.bump:
			st.bump = into
			st.bump_by = c
	elif into > 0.0: # shoved along
		st.vel += n * into


## Down one goes, and drops what one was about to do.
static func fall_over(st: ActorState) -> void:
	st.down = FootMotor.DOWN
	st.grounded = false
	st.reload_left = 0.0
	st.wind = 0.0


## Close enough to be in each other's way.
static func near(c: CarState, at: Vector3) -> bool:
	var far := maxf(CarDB.reach(c.model) + 1.5, 6.0)
	return c.pos.distance_squared_to(at) < far * far


static func may_touch(a: CarState, b: CarState) -> bool:
	var far := maxf(CarDB.reach(a.model) + CarDB.reach(b.model), 6.5) + 0.5
	return a.pos.distance_squared_to(b.pos) < far * far


## About where the chest is of whoever sits there, or stands.
static func chest(c: CarState, seat: int) -> Vector3:
	return c.pos + c.rot * (CraftDB.seat(c.model, seat) + Vector3(0, 0.45 if CraftDB.pose(c.model, seat) != CraftDB.STANDS else 1.3, 0))


## How far somebody is from a car, measured to the line down its middle. Closer than
## GET_IN they can get in, which both the hint on the screen and the server go by.
const GET_IN := 2.6

static func off_from(c: CarState, at: Vector3) -> float:
	var fwd := c.forward()
	if CarDB.KIND[c.model] >= CarDB.PLANE:
		return AirDB.off_from(c, at)
	if CarDB.is_craft(c.model): # from its side, and one can climb down into it, or out of the water
		at -= c.pos
		var a := at.dot(fwd)
		var b := absf(at.x * fwd.z - at.z * fwd.x) - CraftDB.wide_at(c.model, a)
		return Vector3(maxf(absf(a) - CarDB.HALF_LONG[c.model], 0.0), maxf(absf(at.y) - 1.2, 0.0) * 0.7, maxf(b, 0.0)).length() + GET_IN - CraftDB.CLIMB
	var half := CarDB.HALF_LONG[c.model] - 0.5
	at -= foot(c)
	return (at - fwd * clampf(at.dot(fwd), -half, half)).length()


## Where one stands to put something into its trunk: behind it, in the middle.
static func trunk(c: CarState) -> Vector3:
	return foot(c) - c.forward() * (CarDB.HALF_LONG[c.model] + FootMotor.RADIUS + 0.15)


## Whether somebody stands there, or close enough.
static func at_trunk(c: CarState, at: Vector3) -> bool:
	if CarDB.is_craft(c.model) or c.dead or c.vel.length_squared() > 1.0:
		return false
	var d := at - foot(c)
	if absf(d.y) > 1.5:
		return false
	var fwd := c.forward()
	var behind := -(d.x * fwd.x + d.z * fwd.z) - CarDB.HALF_LONG[c.model]
	return behind > -0.25 and behind < 1.3 and absf(-d.x * fwd.z + d.z * fwd.x) < half_wide(c) + 0.25


## How far one car is inside another, in metres, and 0 if they do not touch.
static func overlap(a: CarState, b: CarState) -> float:
	return _between(a, b).w


## Two cars that touch: the way from one to the other, and how deep. What `_met` is then is
## where they do.
static func _between(a: CarState, b: CarState) -> Vector4:
	var la := CarDB.reach(a.model)
	var lb := CarDB.reach(b.model)
	var gap := b.pos - a.pos
	if absf(gap.y) > 2.6 or gap.x * gap.x + gap.z * gap.z > (la + lb) * (la + lb):
		return Vector4.ZERO
	var pos_a := foot(a)
	var pos_b := foot(b)
	if absf(pos_b.y - pos_a.y) > 1.4:
		return Vector4.ZERO
	var fa := a.forward()
	var fb := b.forward()
	var deep := 0.0
	var n := Vector3.ZERO
	var side_a := Vector3(-fa.z, 0.0, fa.x)
	var side_b := Vector3(-fb.z, 0.0, fb.x)
	for i in rings(a.model):
		var pa := pos_a + fa * i.x + side_a * i.y
		for k in rings(b.model):
			var d := pos_b + fb * k.x + side_b * k.y - pa
			d.y = 0.0
			var len := d.length()
			var over := i.z + k.z - len
			if over > deep and len > 0.001:
				deep = over
				n = d / len
				_met = pa + n * i.z
	_met.y = maxf(pos_a.y, pos_b.y) + 0.5 # where the bumpers are
	return Vector4(n.x, n.y, n.z, deep)


static var _met := Vector3.ZERO


## Two cars that touch push each other apart and share out their speed by weight. A
## hit off the middle turns them, one below the middle of weight tips them. Returns how
## hard, in m/s. With `fixed`, only `a` gives way: that is all a client may decide.
static func collide(a: CarState, b: CarState, fixed := false) -> float:
	var how := _between(a, b)
	var deep := how.w
	if deep <= 0.0:
		return 0.0
	var n := Vector3(how.x, how.y, how.z)
	var at := _met
	var ma := 1.0 / CarDB.MASS[a.model]
	var mb := 0.0 if fixed else 1.0 / CarDB.MASS[b.model]
	var share := ma / (ma + mb)
	a.pos -= n * deep * share
	b.pos += n * deep * (1.0 - share)
	var ba := Basis(a.rot)
	var bb := Basis(b.rot)
	var arm_a := at - (a.pos + ba.y * CarDB.CENTRE[a.model] - ba.z * CarDB.AHEAD[a.model])
	var arm_b := at - (b.pos + bb.y * CarDB.CENTRE[b.model] - bb.z * CarDB.AHEAD[b.model])
	# The water keeps a boat from being tipped over.
	if CarDB.is_craft(a.model):
		arm_a.y *= 0.15
	if CarDB.is_craft(b.model):
		arm_b.y *= 0.15
	var v := a.vel + a.turn.cross(arm_a) - b.vel - b.turn.cross(arm_b)
	var into := v.dot(n)
	if into <= 0.0:
		return 0.0
	var ea := _ease[a.model]
	var eb := _ease[b.model]
	var j := into * (1.0 + BOUNCE) / (ma * (1.0 + give(arm_a.cross(n), ba.x, ba.y, ba.z, ea)) + mb * (1.0 + give(arm_b.cross(n), bb.x, bb.y, bb.z, eb)))
	var hit := n * j
	var past := v - n * into
	past.y = 0.0
	var drag := past.length()
	if drag > 0.01:
		hit += past / drag * minf(SCRAPE * 0.7 * j, drag * 0.4 / (ma + mb))
	_knock(a, arm_a, hit * -ma, ba, ea)
	if not fixed:
		_knock(b, arm_b, hit * mb, bb, eb)
	return into


static func _knock(c: CarState, arm: Vector3, hit: Vector3, b: Basis, ease: Vector3) -> void:
	c.vel += hit
	var a := arm.cross(hit)
	c.turn = (c.turn + b.x * a.dot(b.x) * ease.x + b.y * a.dot(b.y) * ease.y + b.z * a.dot(b.z) * ease.z).limit_length(9.0)
