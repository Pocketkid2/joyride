class_name JetDrive
extends RefCounted
## What the Firetail has and no other car: jets of cold gas out of one tank. Four at its back push it
## along, on the road as well as in the air. Those under it throw it up, and those at its corners
## turn it over there, all the way round, and hold it level when nobody asks for anything else.
##
## CarState.power says how much of the gas is gone. A compressor fills the tank again by itself.

enum { NONE, LEAPS, AHEAD, BACK, LEFT, RIGHT } ## what those under it are doing: throwing it up, or turning it over that way

const PUSH := 18.0 ## m/s² that the ones at the back give it when it stands
const TOP := 155.0 ## m/s at which that would be nothing any more
const LASTS := 4.0 ## seconds until a full tank is empty
const FILLS := 9.0 ## and until it is full again
const UP := 7.6 ## m/s that it is thrown up with
const RISES := 0.2 ## seconds that this takes
const LEAP_TAKES := 0.22 ## share of a tank
const FLIP_TAKES := 0.14
const ROUND := 0.95 ## seconds for once over
const LEVELS := 5.0 ## radians a second, how fast it comes back to level at the most
const CATCHES := 11.0 ## m/s: as hard as that it comes down without any harm
const SOFT := Vector3(1.2, -4.0, 40.0) ## as close to the ground as that, those under it slow a fall faster than that, with so many m/s²
const QUICK := 50.0 ## m/s from which on a step is taken as two, so that it does not go through a wall


## Before the wheels have their say in a step. `c.held` and the like are in CarState.
static func step(c: CarState, cmd: InputCmd, plan: Island, dt: float) -> void:
	c.boosts = false
	if c.dead:
		c.power = 0.0
		c.trick = NONE
		return
	var b := Basis(c.rot)
	var wants := cmd.buttons & InputCmd.SPRINT != 0
	if not wants:
		c.spent = false
	elif not c.spent and c.power < 1.0:
		c.boosts = true
		var along := -c.vel.dot(b.z)
		c.vel -= b.z * PUSH * maxf(1.0 - maxf(along, 0.0) / TOP, 0.0) * dt
		c.power = minf(c.power + dt / LASTS, 1.0)
		c.spent = c.power >= 1.0
	var fresh := cmd.buttons & InputCmd.LEAP != 0 and not c.held
	c.held = cmd.buttons & InputCmd.LEAP != 0
	if fresh:
		if c.grounded:
			if c.power <= 1.0 - LEAP_TAKES and c.trick == NONE:
				c.trick = LEAPS
				c.spin = 0.0
				c.power += LEAP_TAKES
		elif c.trick <= LEAPS and c.power <= 1.0 - FLIP_TAKES:
			_over(c, cmd, plan)
	if c.trick == LEAPS:
		# Straight up if it stands level or lies on its roof, and off a slope as that looks.
		var up := (b.y * signf(b.y.y) + Vector3.UP * 2.0).normalized()
		c.vel += up * (UP / RISES + CarMotor.GRAVITY) * dt
		c.spin += dt / RISES
		if c.spin >= 1.0:
			c.trick = NONE
	elif c.trick != NONE:
		_turns(c, b, dt)
	elif c.power > 0.0 and not c.boosts:
		c.power = maxf(c.power - dt / FILLS, 0.0)
	if not c.grounded and c.trick <= LEAPS and cmd.move_x == 0 and cmd.lean == 0:
		_level(c, b, dt)
		if c.vel.y < SOFT.y and b.y.y > 0.8 and CarMotor.foot(c).y - plan.ground(c.pos.x, c.pos.z, c.pos.y + 0.5).x < SOFT.x:
			c.vel.y = minf(c.vel.y + SOFT.z * dt, SOFT.y)


## Over it goes, the way the stick says. If that says nothing, ahead with the foot on the gas, or else
## backwards. As high as it has to be for that.
static func _over(c: CarState, cmd: InputCmd, plan: Island) -> void:
	c.trick = BACK
	if absi(cmd.move_x) > absi(cmd.lean):
		c.trick = RIGHT if cmd.move_x > 0 else LEFT
	elif cmd.lean > 0 or cmd.lean == 0 and cmd.move_y > 0:
		c.trick = AHEAD
	c.spin = 0.0
	c.power += FLIP_TAKES
	var high := c.pos.y - plan.ground(c.pos.x, c.pos.z, c.pos.y + 0.5).x
	var reach := CarDB.HALF_LONG[c.model] + 0.3 if c.trick in [AHEAD, BACK] else CarDB.HALF_WIDE[c.model] + 0.4
	var needs := 0.0
	for q: Array in [[0.26, reach], [0.72, reach], [1.0, 0.2]]: # its nose, its tail and its wheels pass under it
		var t: float = q[0] * ROUND
		needs = maxf(needs, ((q[1] as float) - high) / t + CarMotor.GRAVITY * 0.5 * t)
	c.vel.y = maxf(c.vel.y, minf(needs, UP))


static func _turns(c: CarState, b: Basis, dt: float) -> void:
	if c.grounded and c.spin > 0.15: # it has met something
		c.trick = NONE
		return
	var axis := b.x if c.trick in [AHEAD, BACK] else -b.z
	var way := 1.0 if c.trick in [BACK, RIGHT] else -1.0
	c.spin += dt / ROUND
	if c.spin >= 1.0:
		c.turn -= axis * c.turn.dot(axis)
		c.trick = NONE
		return
	# It starts and ends gently, and all in all it comes to once round.
	var s := (c.spin * 2.0 - 1.0) ** 2
	c.turn = axis * way * TAU / ROUND * 1.25 * (1.0 - s * s) + (c.turn - axis * c.turn.dot(axis)) * maxf(1.0 - 6.0 * dt, 0.0)


static func _level(c: CarState, b: Basis, dt: float) -> void:
	var tilt := b.y.cross(Vector3.UP)
	var off := tilt.length()
	var angle := atan2(off, b.y.y)
	tilt = tilt / off if off > 0.01 else -b.z
	var goal := tilt * minf(angle * 6.0, LEVELS) if angle > 0.005 else Vector3.ZERO
	var round_it := Vector3.UP * c.turn.dot(Vector3.UP)
	c.turn = round_it + (c.turn - round_it).lerp(goal, minf(9.0 * dt, 1.0))
