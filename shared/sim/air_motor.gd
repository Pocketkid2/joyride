class_name AirMotor
extends RefCounted
## How planes and helicopters fly.
##
## A plane is carried by its wings: the quicker it goes and the more they are set against
## the air, the more they lift, up to an angle from which on they do not. The stick asks for
## more or less lift, and what the elevator has to do for that is worked out here: with the
## stick let go a plane keeps on along the line it flies, in a bend too, as long as it is
## quick enough. When it is not, its nose sinks until it is.
##
## A helicopter hangs from its rotor. The stick says how far it leans, which is what moves it
## along, and up and down is said by itself; let go, it comes level again and stays at its
## height.
##
## Both stand on wheels, skids or floats, a spring under each. Like CarMotor this knows
## nothing but the state, the command and the island, so that a client can replay it.

const G := CarMotor.GRAVITY
const FLAT := -0.045 ## radians: set at this angle to the air wings do not lift at all
const MOST := 0.26 ## and at this one they lift the most they can
const INDUCED := 0.09 ## what it costs to be carried, at the slowest speed, of its weight
const LEANS := 0.4 ## radians that the rudder banks a plane
const STAYS := 0.9 ## and how far over it stays when nobody touches the stick
const DOWN := 0.42 ## radians a helicopter tips forward at the most, with which it gets as fast as it can
const BACK := 0.36
const OVER := 0.6
const STOPS := 8.5 ## m/s² of the brakes, and of those of an airliner
const STOPS_LARGE := 6.0
const SIDEWAYS := 8.0 ## m/s² that its tires hold in a bend on the ground, less once it is quick
const PIVOTS := 2.4 ## m/s: a plane that stands turns on one wheel as if it rolled this fast
const TAXIS := 3.0 ## m/s² that its wheels help along with from a standstill, until it rolls at a run
const BACK_UP := 3.5 ## m/s backwards on the ground
const EDGE := 6200.0 ## metres from the middle of the island, from where on it is turned round
const BOUNCE := 0.15
const SINKS := 8.5 ## m/s that a helicopter comes down without its engine
const TORN := 0.006 ## what slows a wreck in the air: nothing carries that any more
const SKID := 0.45

static var _hull: Array[PackedVector3Array] = [] ## of each: what touches the ground first if it does not stand on its feet
static var _bars: Array[PackedVector4Array] = [] ## and the round pieces that stand for it against walls: x, y, z and how wide
static var _share: Array[PackedFloat32Array] = [] ## how much of its weight is on each foot
static var _thins: PackedFloat64Array = [] ## how much of its power a plane loses with every metre it climbs


static func _measure() -> void:
	for i in CarDB.ALL - AirDB.FIRST:
		var m := AirDB.FIRST + i
		_thins.append((1.0 - _barely(i)) / AirDB.CEILING[i] if i < AirDB.PLANES else 0.0)
		var l := CarDB.HALF_LONG[m]
		var w := CarDB.HALF_WIDE[m]
		var cg := -CarDB.AHEAD[m]
		var feet: Array = AirDB.FEET[i]
		var share := PackedFloat32Array()
		var front: float = feet[0].z
		var back: float = feet[-1].z
		var on_front := (back - cg) / (back - front)
		if feet.size() == 4:
			share = [on_front * 0.5, on_front * 0.5, (1.0 - on_front) * 0.5, (1.0 - on_front) * 0.5]
		elif AirDB.tail_wheel(m):
			share = [on_front * 0.5, on_front * 0.5, 1.0 - on_front]
		else:
			share = [on_front, (1.0 - on_front) * 0.5, (1.0 - on_front) * 0.5]
		_share.append(share)
		var belly := AirDB.BELLY[i]
		var points := PackedVector3Array([Vector3(0, AirDB.NOSE[i], -l * 0.98), Vector3(0, belly, cg - l * 0.35), Vector3(0, belly, cg + l * 0.3),
				Vector3(0, AirDB.TAIL[i], l * 0.92), Vector3(0, CarDB.HIGH[m], l * 0.86), Vector3(-w * 0.7, AirDB.ROOF[i], cg), Vector3(w * 0.7, AirDB.ROOF[i], cg)])
		var bars := PackedVector4Array()
		var gap := 0.9 if l < 10.0 else 1.5
		var z := -l + w * 0.6
		while z < l - 0.3:
			var r := maxf(AirDB.wide_at(m, -z), 0.25)
			var up := lerpf(AirDB.NOSE[i], (belly + AirDB.ROOF[i]) * 0.5, clampf((z + l) / (l * 0.5), 0.0, 1.0)) if z < 0.0 else lerpf((belly + AirDB.ROOF[i]) * 0.5, AirDB.TAIL[i] + 0.4, z / l)
			bars.append(Vector4(0, up, z, r))
			z += maxf(r * gap * 2.0, 0.8)
		bars.append(Vector4(0, CarDB.HIGH[m] - 0.4, l - 0.6, 0.35))
		var wing: Array = AirDB.WINGS[i]
		if not wing.is_empty():
			for s: float in [-1.0, 1.0]:
				var tip := Vector3(s * wing[1], wing[0] + wing[2], (wing[5] + wing[6]) * 0.5)
				points.append(tip)
				var n := ceili(wing[1] / 2.6)
				for k in range(1, n + 1):
					var t := float(k) / n
					var chord := lerpf(wing[4] - wing[3], wing[6] - wing[5], t)
					bars.append(Vector4(tip.x * t - s * 0.3, wing[0] + wing[2] * t, lerpf((wing[3] + wing[4]) * 0.5, tip.z, t), minf(chord * 0.45, 1.2)))
		if AirDB.floats(m):
			for s: float in [-1.0, 1.0]:
				for q: float in [-3.6, -2.2, -0.8, 0.6, 1.9]:
					bars.append(Vector4(s * 1.4, 0.0, q, 0.36))
		_hull.append(points)
		_bars.append(bars)


## What share of its power just about keeps a plane up, at the speed that takes the least.
static func _barely(i: int) -> float:
	var stall := AirDB.STALL[i]
	var top := CarDB.TOP[AirDB.FIRST + i]
	var fade := AirDB.FADE[i]
	var least := 1.0
	var v := stall * 1.1
	while v < top:
		var k := v * v / (stall * stall)
		var pulls := AirDB.PUSH[i] * (1.0 - fade * v / top) - (AirDB.PUSH[i] * (1.0 - fade) - G * INDUCED * stall * stall / (top * top)) * v * v / (top * top)
		if pulls > 0.0:
			least = minf(least, G * INDUCED / k / pulls)
		v += 1.0
	return least


static func hull(m: int) -> PackedVector3Array:
	if _hull.is_empty():
		_measure()
	return _hull[m - AirDB.FIRST]


## What stands in the way of people and cars: only what is low enough for them, as seen
## from above. See CarMotor.rings.
static func rings(m: int) -> PackedVector3Array:
	if _bars.is_empty():
		_measure()
	var out := PackedVector3Array()
	for b in _bars[m - AirDB.FIRST]:
		if b.y - (b.w if absf(b.x) < 0.01 else 0.15) < 1.7:
			out.append(Vector3(-b.z, b.x, b.w))
	return out


## How high it is above whatever is under it.
static func above(c: CarState, plan: Island) -> float:
	return c.pos.y - maxf(plan.ground(c.pos.x, c.pos.z, c.pos.y + 1.0).x, Island.WATER_Y)


## How far to the right it is banked, and how far its nose points up, in radians.
static func bank_of(b: Basis) -> float:
	return atan2(-b.x.y, b.y.y)


static func step(c: CarState, cmd: InputCmd, plan: Island, dt: float) -> void:
	if _hull.is_empty():
		_measure()
	var m := c.model
	var i := m - AirDB.FIRST
	var plane := i < AirDB.PLANES
	var ease := CarMotor.ease_of(m)
	var b := Basis(c.rot)
	var up := b.y
	var right := b.x
	var fwd := -b.z
	var off := c.dead or cmd.buttons & InputCmd.NOBODY != 0
	var gas := 0.0 if off else cmd.move_y / 127.0
	var dry := c.fuel <= 0.0 ## a plane glides then, and the air keeps a rotor turning that sinks
	var hand := cmd.buttons & InputCmd.JUMP != 0
	var pull := cmd.lean / -127.0
	var bank := cmd.roll / 127.0
	var rudder := cmd.move_x / 127.0
	if off:
		pull = 0.0
		bank = 0.0
		rudder = 0.0
	var vel := c.vel
	var turn := c.turn
	var high := CarDB.CENTRE[m]
	var ahead := CarDB.AHEAD[m]
	var com := c.pos + up * high + fwd * ahead
	var top := CarDB.TOP[m]
	var was_down := c.grounded
	var speed := vel.length()
	c.bump = 0.0
	c.slides = false
	c.steer = move_toward(c.steer, rudder, 3.0 * dt)

	# --- what the air does
	var push := Vector3(0, -G, 0)
	var out := maxf(absf(com.x), absf(com.z)) - EDGE
	if out > 0.0: # nothing but ocean out there
		var home := Vector3(-com.x, 0.0, -com.z).normalized()
		var goes := Vector3(vel.x, 0.0, vel.z)
		if goes.dot(home) < goes.length() * 0.8:
			var round_it := goes.cross(Vector3.UP)
			push += round_it * (0.3 if round_it.dot(home) >= 0.0 else -0.3) * minf(out * 0.01, 1.0)
		push += home * minf(out * 0.01, 3.0)
	var under := maxf(plan.look(com.x, com.z, com.y + 0.5).x, Island.WATER_Y)
	if c.dead: # it has blown up, and what is left of it drops
		c.power = move_toward(c.power, 0.0, 0.5 * dt)
		if not was_down:
			push -= vel * minf(speed * TORN, 1.0 / dt)
	elif plane:
		var opens := AirDB.OPENS[i] * dt
		if off or dry:
			c.power = move_toward(c.power, 0.0, 0.5 * dt)
		else:
			c.power = clampf(c.power + gas * opens * (1.0 if gas > 0.0 else 1.7 if not was_down else 6.0), 0.0, 1.0)
			if was_down and hand and gas <= 0.0: # whoever brakes does not want to go on
				c.power = move_toward(c.power, 0.0, 0.8 * dt)
		var stall := AirDB.STALL[i]
		var k := speed * speed / (stall * stall)
		var fade := AirDB.FADE[i]
		# The higher up, the thinner the air: engines have less of it to push, and it slows less.
		# At its ceiling there is just enough of it left to stay up there.
		var air_here := clampf(1.0 - com.y * _thins[i], 0.0, 1.0)
		var thrust := AirDB.PUSH[i] * c.power * (1.0 - fade * minf(speed / top, 1.5)) * air_here
		push += fwd * thrust
		if speed > 1.0:
			var going := vel / speed
			var lift_way := up - going * up.dot(going)
			lift_way = lift_way.normalized() if lift_way.length_squared() > 0.0001 else up
			var side_way := going.cross(lift_way)
			var along := vel.dot(fwd)
			var alpha := atan2(-vel.dot(up), along) if speed > 3.0 else 0.0
			var beta := atan2(vel.dot(right), maxf(absf(along), 3.0))
			var part := (alpha - FLAT) / (MOST - FLAT)
			if part > 1.0:
				part = maxf(1.0 - (part - 1.0) * 0.8, 0.4)
			part = maxf(part, -0.8)
			# Close above the ground the air under its wings has nowhere to go.
			var cushion := clampf(1.0 - (com.y - high - under) / (AirDB.WINGS[i][1] * 1.2), 0.0, 1.0) if not was_down else 0.0
			var lift := minf(G * k * part * (1.0 + 0.12 * cushion), G * (AirDB.PULLS[i] + 0.4))
			var carries := lift / G
			var slow := (AirDB.PUSH[i] * (1.0 - fade) - G * INDUCED * stall * stall / (top * top)) / (top * top) * speed * speed * air_here
			if (hand or gas < 0.0 and c.power <= 0.0) and not was_down:
				slow = slow * 2.2 + 0.7
			if c.power < 0.2 and not was_down: # it lets its flaps down
				slow += 0.35 * (1.0 - c.power * 5.0) * smoothstep(5.0, 2.5, k)
			slow += G * INDUCED * carries * carries / maxf(k, 0.3)
			if absf(alpha) > MOST + 0.05:
				slow += G * k * sin(alpha) * sin(alpha) * 0.8
			var aside := -beta * G * k * 0.3
			aside = clampf(aside, -G * 1.2, G * 1.2)
			var air := lift_way * lift + side_way * aside
			var bends := vel.cross(air + push) / maxf(speed * speed, 80.0) # how the line it flies along turns
			push += air - going * minf(slow, speed / dt)

			# What the stick asks for, as the angle its wings are to have to the air.
			var wants := 0.0
			var ways := AirDB.NIMBLE[i]
			var how := clampf(k, 0.05, 1.15) # with little air over them the rudders do little
			if was_down:
				var fast := speed / stall
				bends = Vector3.ZERO
				if AirDB.tail_wheel(m):
					wants = lerpf(AirDB.rests(m), 0.03, smoothstep(0.55, 0.9, fast))
				if pull > 0.0:
					wants = lerpf(wants, maxf(0.19, AirDB.rests(m)), sqrt(pull) * smoothstep(0.75, 0.98, fast))
				elif pull == 0.0 and c.power > 0.5: # quick enough, it goes up by itself
					wants = maxf(wants, 0.07 * smoothstep(1.2, 1.5, fast))
				elif pull < 0.0:
					wants = lerpf(wants, -0.02, -pull)
				how *= smoothstep(0.3, 0.7, fast)
			else:
				var level := Vector3.UP - going * going.y # at right angles to where it goes
				var steep := level.length()
				var stands := lift_way.dot(level / steep) if steep > 0.05 else 0.0
				var needs := steep * (1.0 / maxf(stands, 0.5) if stands > 0.5 else lerpf(0.3, 2.0, clampf(stands * 2.0, 0.0, 1.0)))
				var could := maxf(k, 0.05)
				if pull > 0.0:
					needs += pull * minf(AirDB.PULLS[i] - 1.0, maxf(k - 1.0, 0.0) * 0.7 + 0.04) # slow as it is, it may not be asked for much
					# It climbs no more steeply than its engine can carry it.
					needs -= clampf((1.5 - k) * 1.6, 0.0, 0.6) * clampf(going.y * 4.0, 0.0, 1.0)
				elif pull < 0.0:
					needs += pull * (needs + 1.0)
				else:
					if absf(going.y) < 0.025: # as good as level: it comes level
						needs -= going.y * 2.0
					elif going.y < -0.12: # and it gets itself out of a dive
						needs += minf(-going.y - 0.12, 0.7) * 0.9 * clampf(stands, 0.0, 1.0)
					elif going.y > 0.4:
						needs -= (going.y - 0.4) * 0.8
					needs *= minf(k / 1.3, 1.0)
					if cushion > 0.0 and going.y < 0.0: # and it sets itself down softly
						needs += clampf((-vel.y - 1.2) * 0.14, 0.0, 0.5) * cushion
				var share := clampf(needs / could, -0.6, 1.0 if pull > 0.0 else 0.9)
				wants = FLAT + (MOST - FLAT) * share
				c.slides = k < 1.0 or share > 0.95 and k < 1.6
			var rate := bends + right * ways * clampf(wants - alpha, -0.5, 0.5) - up * 2.4 * (beta + 0.15 * rudder)
			# To the sides it stays as it is, and close to level comes level.
			var banked := bank_of(b)
			var rolls := bank * AirDB.ROLL[i]
			if bank == 0.0:
				if rudder != 0.0:
					if absf(banked) < LEANS + 0.1:
						rolls = clampf((rudder * LEANS - banked) * 1.5, -0.6, 0.6)
				elif absf(banked) < 0.16:
					rolls = -banked * 1.2
				else: # nor does it stay further over than it can fly level
					var stays := minf(STAYS, maxf(acos(clampf(1.05 / maxf(k, 0.1), 0.0, 1.0)), 0.15))
					if absf(banked) > stays and (pull == 0.0 or k < 1.8 and absf(banked) < 1.4):
						rolls = clampf((signf(banked) * stays - banked) * 1.5, -0.7, 0.7)
			if was_down:
				rolls = -banked if absf(banked) < 0.5 else 0.0
			rate += fwd * rolls
			turn += (rate - turn) * minf(ways * 2.6 * how * dt, 1.0)
	else:
		if off:
			c.power = move_toward(c.power, 0.0, (0.1 if not was_down else 0.16) * dt)
		elif dry and was_down:
			c.power = move_toward(c.power, 0.0, 0.16 * dt)
		elif not dry:
			c.power = move_toward(c.power, 1.0, 0.2 * dt)
		var turns := smoothstep(0.55, 0.98, c.power)
		var flat := Vector3(vel.x, 0.0, vel.z)
		var quick := flat.length()
		var ahead_flat := Vector3(fwd.x, 0.0, fwd.z).normalized() if absf(fwd.y) < 0.99 else Vector3.FORWARD
		var side_flat := Vector3(-ahead_flat.z, 0.0, ahead_flat.x)
		var lift := 0.0
		if off: # it still turns for a while, and is a parachute of sorts
			lift = clampf(-vel.y * 0.55, 0.0, G * 0.95) * clampf(c.power * 1.6, 0.0, 1.0)
		elif not was_down or gas > 0.05 and not dry:
			var to := gas * AirDB.CLIMBS[i] * (1.0 if gas > 0.0 else 0.95)
			if dry:
				to = minf(to * 0.3, 0.0) - SINKS
			to = minf(to, AirDB.CLIMBS[i] * (1.0 - com.y / AirDB.CEILING[i]) * 1.25)
			to = maxf(to, -1.2 - maxf(com.y - high - under, 0.0) * 0.55) # and it sets itself down softly
			lift = (G + clampf((to - vel.y) * 1.7, -5.0, 5.0)) / maxf(up.y, 0.5) * turns
			lift = clampf(lift, 0.0, G * 1.6)
		push += up * lift
		var holds := minf(lift / G, 1.0)
		var q := quick / top
		var most := G * tan(DOWN)
		if quick > 0.01:
			var slow := most * (0.25 * q + 0.75 * q * q)
			if not off and not was_down and pull == 0.0 and bank == 0.0:
				slow += 0.35 * quick * (1.0 - smoothstep(9.0, 22.0, quick))
			push -= flat / quick * minf(slow, quick / dt)
			push -= side_flat * flat.dot(side_flat) * 0.4 * holds
		push.y -= vel.y * 0.04
		if holds > 0.05:
			var nose := asin(clampf(fwd.y, -1.0, 1.0))
			var banked := bank_of(b)
			var tips := pull * (BACK if pull > 0.0 else DOWN)
			var leans := clampf(bank * OVER + rudder * 0.3 * smoothstep(6.0, 25.0, quick), -OVER, OVER)
			var going := flat.dot(ahead_flat)
			var round_it := -rudder * 1.25 * (1.0 - 0.6 * minf(quick / 40.0, 1.0)) - G * tan(clampf(banked, -0.8, 0.8)) / maxf(going, 14.0) * smoothstep(7.0, 18.0, going)
			round_it -= atan2(flat.dot(side_flat), maxf(going, 4.0)) * 1.2 * smoothstep(8.0, 25.0, quick)
			var ways := AirDB.NIMBLE[i]
			var rate := right * ways * clampf(tips - nose, -0.5, 0.5) + fwd * ways * 1.2 * clampf(leans - banked, -0.6, 0.6) + Vector3.UP * round_it
			if off:
				rate = Vector3(0, turn.y, 0)
			turn += (rate - turn) * minf(5.0 * holds * dt, 1.0)

	# --- its feet
	var reach := AirDB.reach(m)
	var near := com.y - under < reach * 1.8 + 8.0
	var held := 0.0 ## share of its weight that is on them
	var wet := 0.0
	var soil := Island.ROAD
	if near and up.y > 0.5:
		var feet: Array = AirDB.FEET[i]
		var shares := _share[i]
		var soft := AirDB.SOFT[i]
		var floats := AirDB.floats(m)
		var glide := smoothstep(5.0, 18.0, speed) * 0.24 if floats else 0.0
		var damp := sqrt(G / soft)
		var twist := Vector3.ZERO
		for n in feet.size():
			var foot: Vector3 = feet[n]
			var arm := b * (foot - Vector3(0, high, -ahead))
			var p := com + arm
			var g := plan.look(p.x, p.z, p.y + 0.9, floats)
			var floor_y := g.x + g.z
			var swims := floats and g.x < Island.WATER_Y + foot.y
			if swims:
				floor_y = Island.WATER_Y + foot.y + glide + BoatMotor.waves(p.x, p.z, speed, 5.0)
			elif g.y == Island.WATER and g.x < Island.WATER_Y:
				continue # it has no floats; but a stream is only so deep
			var press := soft + floor_y - p.y
			if press <= 0.0 or press > 4.0:
				continue
			var v := vel + turn.cross(arm)
			var load := shares[n] * (G / soft * press - damp * v.y)
			if press > soft * 2.4: # as far down as it goes
				load += shares[n] * G / soft * 4.0 * (press - soft * 2.4)
				if v.y < -3.4:
					c.bump = maxf(c.bump, v.y * -1.15)
			if load <= 0.0:
				continue
			load = minf(load, G * 3.0 * maxf(shares[n], 0.25))
			var force := Vector3(0, load, 0)
			push += force
			twist += arm.cross(force)
			held += minf(load / G, shares[n] * 1.5)
			if swims:
				wet += shares[n]
			else:
				soil = int(g.y)
		turn += (right * twist.dot(right) * ease.x + up * twist.dot(up) * ease.y + fwd * twist.dot(fwd) * ease.z) * dt
	vel += push * dt
	c.brakes = false
	if held > 0.0:
		held = minf(held, 1.0)
		var ahead_flat := Vector3(fwd.x, 0.0, fwd.z).normalized()
		var side_flat := Vector3(-ahead_flat.z, 0.0, ahead_flat.x)
		var along := vel.dot(ahead_flat)
		var slip := vel.dot(side_flat)
		var stop := 0.0
		if not plane: # skids
			stop = 6.0
			vel -= side_flat * clampf(slip, -6.0 * held * dt, 6.0 * held * dt)
		elif wet > 0.5:
			var v := absf(along)
			stop = 1.7 * v / 9.0 if v < 9.0 else lerpf(1.7, 0.6, minf((v - 9.0) / 12.0, 1.0))
			if c.power < 0.05:
				stop *= 1.8
			if gas < 0.0 and c.power <= 0.0 and along < 2.0:
				vel -= ahead_flat * 1.1 * maxf(1.0 + along / BACK_UP, 0.0) * dt
			vel -= side_flat * slip * minf(2.2 * dt, 1.0)
		else:
			c.brakes = hand or gas < 0.0 and along > 0.6
			stop = 0.25 if soil <= Island.LOT else 0.55
			if AirDB.floats(m):
				stop = 2.7
			if c.brakes:
				stop += STOPS if CarDB.MASS[m] < 20.0 else STOPS_LARGE
			elif gas < 0.0 and c.power <= 0.0: # somebody pushes it back
				stop = 0.1
				vel -= ahead_flat * 1.4 * maxf(1.0 + along / BACK_UP, 0.0) * dt
			elif c.power <= 0.0:
				stop += 0.6
			elif gas > 0.0 and not AirDB.floats(m):
				vel -= ahead_flat * -TAXIS * clampf(1.0 - along / 9.0, 0.0, 1.0) * held * dt
			vel -= side_flat * clampf(slip, -12.0 * held * dt, 12.0 * held * dt)
		if c.dead: # those wheels do not roll far
			stop = maxf(stop, 6.0)
		along = vel.dot(ahead_flat)
		vel -= ahead_flat * clampf(along, -stop * held * dt, stop * held * dt)
		if plane:
			var v := absf(along)
			if wet < 0.5 and not off and not c.brakes: # one wheel held, and it goes round on that
				v = maxf(v, PIVOTS * minf(c.power * 8.0, 1.0))
			var holds := lerpf(SIDEWAYS, 3.0, smoothstep(14.0, 45.0, v)) if wet < 0.5 else 3.6
			var round_it := -c.steer * (-1.0 if along < -0.3 else 1.0) * minf(v / AirDB.TIGHT[i], holds / maxf(v, 0.5))
			turn.y += (round_it - turn.y) * minf((8.0 if wet < 0.5 else 4.0) * held * dt, 1.0)
	turn = turn.limit_length(6.0)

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

	# --- the rest of it on the ground
	var lies := 0
	if near:
		var flat := Vector3.ZERO
		var deepest := 0.0
		for e in _hull[i]:
			var arm := b * (e - Vector3(0, high, -ahead))
			var p := com + arm
			var g := plan.look(p.x, p.z, p.y + 1.5)
			var deep := g.x - p.y
			if g.x < Island.WATER_Y and p.y > g.x:
				if p.y < Island.WATER_Y and vel.y < -7.0 or p.y < Island.WATER_Y and speed > 30.0 and e.y > 0.0:
					c.bump = maxf(c.bump, maxf(-vel.y, speed * 0.4))
				continue
			if deep > -0.03:
				lies += 1
			if deep <= 0.0 or deep > 12.0:
				continue
			if flat == Vector3.ZERO:
				flat = Vector3(plan.look(p.x - 1.5, p.z, p.y + 3.0).x - plan.look(p.x + 1.5, p.z, p.y + 3.0).x, 3.0,
						plan.look(p.x, p.z - 1.5, p.y + 3.0).x - plan.look(p.x, p.z + 1.5, p.y + 3.0).x).normalized()
			deepest = maxf(deepest, deep)
			var v := vel + turn.cross(arm)
			var into := -v.dot(flat)
			if into <= 0.0:
				continue
			if into > 3.0:
				c.bump = maxf(c.bump, into)
			var a := arm.cross(flat)
			var j := into * (1.0 + BOUNCE) / (1.0 + CarMotor.give(a, right, up, fwd, ease))
			var past := v + flat * into
			var drag := past.length()
			var hit := flat * j
			if drag > 0.001:
				past /= drag
				hit -= past * minf(SKID * j, drag / (1.0 + CarMotor.give(arm.cross(past), right, up, fwd, ease)))
			vel += hit
			a = arm.cross(hit)
			turn += right * a.dot(right) * ease.x + up * a.dot(up) * ease.y + fwd * a.dot(fwd) * ease.z
		if lies > 0:
			com += flat * minf(deepest * 0.5, 1.5)
			var slow := minf((3.5 if not c.dead else 7.0) * dt, vel.length())
			if vel.length_squared() > 0.0001:
				vel -= vel.normalized() * slow
			turn *= 1.0 - (1.5 if not c.dead else 5.0) * dt

	# --- and against walls, trees and whatever else stands there
	var lowest := com.y - high - reach * 0.6
	var crest := maxf(plan.crest(com.x, com.z), plan.crest(com.x + fwd.x * reach, com.z + fwd.z * reach))
	crest = maxf(crest, plan.crest(com.x - fwd.x * reach, com.z - fwd.z * reach))
	crest = maxf(crest, maxf(plan.crest(com.x + right.x * reach, com.z + right.z * reach), plan.crest(com.x - right.x * reach, com.z - right.z * reach)))
	c.vel = vel
	c.turn = turn
	if crest > lowest:
		for bar in _bars[i]:
			var p := com + b * (Vector3(bar.x, bar.y - high, bar.z + ahead))
			var tall := bar.w * 0.8 if bar.x == 0.0 else 0.2
			if p.y - tall < crest:
				com += _against(c, plan, p, bar.w, tall, com, ease.y)
		if not plane and c.power > 0.3 and up.y > 0.4:
			var hub := com + b * Vector3(0, AirDB.ROTOR[i].x - high, 0)
			if hub.y - 0.2 < crest:
				var off_it := _against(c, plan, hub, AirDB.ROTOR[i].y * 0.92, 0.15, com, 0.0)
				com += off_it
				if off_it != Vector3.ZERO: # that does a rotor no good
					c.vel += off_it.normalized() * 1.5
					c.bump = maxf(c.bump, 6.0)
	vel = c.vel
	turn = c.turn

	# --- water
	var bottom := com.y - high + AirDB.BELLY[i]
	if bottom < Island.WATER_Y and not AirDB.floats(m) or bottom < Island.WATER_Y - 0.6:
		if plan.look(com.x, com.z, com.y, true).x < Island.WATER_Y:
			var deep := Island.WATER_Y - bottom
			var slow := 1.0 - minf(minf(deep, 1.0) * 3.0 * dt, 0.5)
			vel.x *= slow
			vel.z *= slow
			vel.y += G * 0.9 * minf(deep, 1.0) * dt
			turn *= slow
			c.grounded = true
			if deep > 0.7:
				c.dead = true
				vel.y = maxf(vel.y, -1.3)
	c.grounded = held > 0.0 or lies > 0 or c.dead and com.y < Island.WATER_Y

	# What hardly moves stands still, for good: then the server need not look at it.
	if c.grounded and gas == 0.0 and (not plane or c.power <= 0.0) and vel.length_squared() < 0.004 and turn.length_squared() < 0.002 and (held > 0.8 or lies > 2):
		vel = Vector3.ZERO
		turn = Vector3.ZERO
	elif c.dead and lies > 0 and com.y < Island.WATER_Y - 1.0:
		vel = Vector3.ZERO
		turn = Vector3.ZERO
	c.pos = com - up * high - fwd * ahead
	c.vel = vel
	c.turn = turn
	c.lie(rot)


## One round piece of it against everything solid: how far it has to be moved to be clear.
static func _against(c: CarState, plan: Island, p: Vector3, wide: float, tall: float, com: Vector3, ease: float) -> Vector3:
	if absf(p.x) > Island.LIMIT or absf(p.z) > Island.LIMIT:
		return Vector3.ZERO
	var free := plan.push_out(p.x, p.z, wide, p.y - tall, p.y + tall)
	var off := Vector3(free.x - p.x, 0.0, free.y - p.z)
	var deep := off.length()
	if deep < 0.0005:
		return Vector3.ZERO
	var n := off / deep
	var arm := p + off - n * wide - com
	arm.y = 0.0
	var was := c.bump
	var into := -(c.vel + c.turn.cross(arm)).dot(n)
	var hit := BoatMotor._strike(c.vel, c.turn, arm, n, ease, c)
	c.vel += hit
	c.turn.y += arm.cross(hit).y * ease
	c.bump = maxf(was, into * 0.8 if into > 2.0 else 0.0) # a wing that hits a wall is gone, however little the rest feels of it
	return off


## Puts it there on its feet, ready to go. For a plane `at` is where the tip of its nose is,
## for a helicopter the middle of its pad.
static func put(c: CarState, plan: Island, at: Vector2, yaw: float) -> void:
	var m := c.model
	var fwd := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var back := CarDB.HALF_LONG[m] if AirDB.wings(m) else CarDB.AHEAD[m]
	c.pos = Vector3(at.x, 0.0, at.y) - fwd * back
	c.vel = Vector3.ZERO
	c.turn = Vector3.ZERO
	c.power = 0.0
	c.grounded = true
	stand(c, plan, yaw)


## As it stands by itself where `c.pos` is.
static func stand(c: CarState, plan: Island, yaw: float) -> void:
	var m := c.model
	var fwd := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var right := Vector3(-fwd.z, 0.0, fwd.x)
	var feet: Array = AirDB.FEET[m - AirDB.FIRST]
	if AirDB.floats(m) and plan.look(c.pos.x, c.pos.z, 1e9, true).x < Island.WATER_Y - 0.4:
		c.pos.y = Island.WATER_Y
		c.face(yaw)
		return
	var front := Vector3.ZERO ## where the front ones stand, and the back ones
	var rear := Vector3.ZERO
	var half: float = feet[-1].z * 0.5 + feet[0].z * 0.5
	var n := 0
	var sides := Vector2.ZERO ## how high the ground is on the left, and on the right
	for f: Vector3 in feet:
		var p := c.pos - fwd * f.z + right * f.x
		p.y = plan.ground(p.x, p.z, c.pos.y + 1e4).x
		if f.x < 0.0:
			sides.x = p.y
		elif f.x > 0.0:
			sides.y = p.y
		p -= Vector3(0, f.y, 0)
		if f.z < half:
			front += p
			n += 1
		else:
			rear += p
	front /= n
	rear /= feet.size() - n
	var out: float = absf(feet[1].x if absf(feet[1].x) > 0.0 else feet[0].x) * 2.0
	var ahead := (front - rear).normalized()
	var over := (right * out + Vector3.UP * (sides.y - sides.x)).normalized()
	var up := over.cross(ahead).normalized()
	c.lie(Quaternion(Basis(ahead.cross(up).normalized(), up, -ahead)))
	c.pos.y = front.y + (front - c.pos).dot(fwd) * -(ahead.y / maxf(Vector2(ahead.x, ahead.z).length(), 0.1))


## Where somebody is who has just jumped out of it in the air: so far under where they sat.
static func hatch(c: CarState, plan: Island, seat: int, under: float) -> Vector3:
	var i := c.model - AirDB.FIRST
	var spot: Vector3 = AirDB.SEATS[i][mini(seat, AirDB.SEATS[i].size() - 1)]
	var at := c.pos + Basis(c.rot) * Vector3(spot.x, 0.0, spot.z)
	at.y = minf(at.y, c.pos.y) - under
	var free := plan.push_out(at.x, at.z, FootMotor.RADIUS, at.y + FootMotor.STEP, at.y + FootMotor.HEIGHT)
	return Vector3(free.x, maxf(at.y, plan.ground(free.x, free.y, c.pos.y).x + 0.1), free.y)


## Where somebody gets who leaves it: beside its door, or on a dock if it floats at one.
static func outside(c: CarState, plan: Island, seat: int) -> Vector3:
	var i := c.model - AirDB.FIRST
	var fwd := c.forward()
	var right := Vector3(-fwd.z, 0.0, fwd.x)
	var door: Vector2 = AirDB.DOORS[i][0]
	if AirDB.floats(c.model) and c.pos.y < Island.WATER_Y + 0.6 and plan.look(c.pos.x, c.pos.z, 1e9, true).x < Island.WATER_Y - 0.2:
		for more: float in [0.9, 1.4, 1.9, 2.4]: # a step from the float onto a dock, if there is one
			for along: float in [0.0, 0.8, -0.8, 1.6, -1.6]:
				for side: float in [-1.0, 1.0]:
					var at := c.pos - fwd * (door.y + along) + right * side * (absf(door.x) + more)
					at.y = plan.ground(at.x, at.z, c.pos.y + 2.4).x
					if at.y > Island.WATER_Y + 0.1 and plan.push_out(at.x, at.z, 0.34, at.y + 0.5, at.y + 1.7).distance_to(Vector2(at.x, at.z)) < 0.05:
						return at
		return BoatMotor.ashore(c, plan, seat)
	var first := 1.0 if not AirDB.DOORS[i][1] or signf(AirDB.SEATS[i][seat].x) == signf(door.x) or AirDB.SEATS[i][seat].x == 0.0 else -1.0
	for side: float in [first, -first]:
		for more: float in [0.0, 0.8, 1.6]:
			var at := c.pos - fwd * door.y + right * (door.x + signf(door.x) * more) * side
			at.y = plan.ground(at.x, at.z, c.pos.y + 2.0).x
			if plan.push_out(at.x, at.z, 0.34, at.y + 0.5, at.y + 1.7).distance_to(Vector2(at.x, at.z)) < 0.05:
				at.y = maxf(at.y, c.pos.y - 0.2 if not c.grounded else at.y)
				return at
	return c.pos + right * 2.0 + Vector3(0, 0.5, 0)
