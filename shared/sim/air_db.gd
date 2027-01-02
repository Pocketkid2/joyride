class_name AirDB
extends RefCounted
## What only planes and helicopters have, a column for each, beginning with the first of
## them. What they share with cars and boats, such as their size and seats, is in CarDB.
## How they fly is in AirMotor, and how they look in client/air_kit.gd.
##
## Every one is drawn after one of its kind that exists: its length and its span, where its
## wheels stand, how slow it can fly and how quickly it rolls. A plane's own place is in the
## middle of its length, level with the bottom of its main wheels; that of one on floats is at
## the water line. All of it is in metres: to the right, up, and towards the tail.

const FIRST := CarDB.FINCH
const PLANES := 8 ## so many of them have wings, the rest rotors

# --- how it flies
const STALL: Array[float] = [23.5, 17.0, 27.0, 36.0, 42.0, 24.0, 56.0, 50.0, 0, 0, 0, 0] ## m/s below which its wings do not carry it
const PUSH: Array[float] = [3.3, 4.4, 3.5, 4.0, 4.3, 3.9, 4.3, 7.5, 0, 0, 0, 0] ## m/s² that its engines give it when it stands
const FADE: Array[float] = [0.6, 0.65, 0.6, 0.55, 0.3, 0.6, 0.35, 0.45, 0, 0, 0, 0] ## and how much of that is gone when it is as fast as it can be
const ROLL: Array[float] = [1.25, 1.35, 1.5, 1.15, 1.6, 0.95, 0.62, 2.6, 1.5, 1.4, 1.0, 1.1] ## radians a second
const PULLS: Array[float] = [3.6, 3.8, 3.8, 3.2, 3.6, 3.3, 2.4, 6.5, 0, 0, 0, 0] ## times its weight that its wings may carry
const NIMBLE: Array[float] = [3.0, 3.4, 3.0, 2.3, 2.6, 2.4, 1.4, 3.4, 2.6, 2.4, 1.8, 2.0] ## how soon it follows the stick, per second
const OPENS: Array[float] = [0.5, 0.55, 0.5, 0.4, 0.35, 0.45, 0.3, 0.55, 0, 0, 0, 0] ## share of all its power more or less in a second
const CLIMBS: Array[float] = [0, 0, 0, 0, 0, 0, 0, 0, 7.5, 8.5, 8.0, 9.0] ## m/s up a helicopter goes at the most
## Metres above the sea at which it cannot climb any more, for the air gets thinner and
## thinner: 14,000 feet for a small one, and 49,000 for a jet.
const CEILING: Array[float] = [4270.0, 5800.0, 4600.0, 10670.0, 14900.0, 5490.0, 12500.0, 15700.0, 4270.0, 5000.0, 5500.0, 5800.0]

# --- what it stands on
const FEET: Array[Array] = [
	[Vector3(0, 0, -3.05), Vector3(-1.27, 0, -1.36), Vector3(1.27, 0, -1.36)],
	[Vector3(-0.92, 0, -1.92), Vector3(0.92, 0, -1.92), Vector3(0, 1.1, 3.2)],
	[Vector3(-1.55, 0, -2.4), Vector3(1.55, 0, -2.4), Vector3(0, 1.42, 4.35)],
	[Vector3(0, 0, -4.35), Vector3(-2.62, 0, 0.2), Vector3(2.62, 0, 0.2)],
	[Vector3(0, 0, -5.5), Vector3(-2.35, 0, 0.55), Vector3(2.35, 0, 0.55)],
	[Vector3(-1.4, -0.42, -3.3), Vector3(1.4, -0.42, -3.3), Vector3(-1.4, -0.4, -0.45), Vector3(1.4, -0.4, -0.45)],
	[Vector3(0, 0, -15.75), Vector3(-2.86, 0, -0.15), Vector3(2.86, 0, -0.15)],
	[Vector3(0, 0, -4.3), Vector3(-1.45, 0, 1.1), Vector3(1.45, 0, 1.1)],
	[Vector3(-1.06, 0, -3.3), Vector3(1.06, 0, -3.3), Vector3(-1.06, 0, -0.95), Vector3(1.06, 0, -0.95)],
	[Vector3(-0.97, 0, -3.2), Vector3(0.97, 0, -3.2), Vector3(-0.97, 0, -0.85), Vector3(0.97, 0, -0.85)],
	[Vector3(-1.32, 0, -4.0), Vector3(1.32, 0, -4.0), Vector3(-1.32, 0, -1.05), Vector3(1.32, 0, -1.05)],
	[Vector3(-1.42, 0, -3.95), Vector3(1.42, 0, -3.95), Vector3(0, 0, 4.95)],
]
const SOFT: Array[float] = [0.12, 0.2, 0.16, 0.16, 0.16, 0.42, 0.3, 0.18, 0.07, 0.07, 0.09, 0.2] ## metres it is let down on them by its weight
const TIGHT: Array[float] = [3.4, 3.4, 4.4, 4.8, 5.4, 7.0, 13.0, 5.4, 0, 0, 0, 0] ## metres: the smallest circle it can roll in

# --- its body
const BELLY: Array[float] = [0.62, 0.68, 0.8, 1.05, 0.72, 1.0, 1.25, 0.93, 0.5, 0.48, 0.55, 0.5] ## how high up the lowest of it is, without wheels
const ROOF: Array[float] = [2.2, 2.2, 3.0, 2.75, 2.65, 3.05, 5.3, 2.55, 2.3, 2.2, 2.85, 3.3] ## and the highest
const NOSE: Array[float] = [1.35, 1.55, 1.85, 1.6, 1.4, 2.05, 2.9, 1.45, 1.2, 1.15, 1.3, 1.2]
const TAIL: Array[float] = [1.15, 1.4, 1.8, 2.0, 2.2, 1.9, 3.5, 1.1, 1.55, 1.6, 2.0, 1.75] ## how high the underside of its tail is

## Its wings: how high they are at the body, half of what they span, how much higher their
## tips are, and where they begin and end at the body and at the tips.
const WINGS: Array[Array] = [
	[2.12, 5.5, 0.17, -2.2, -0.57, -2.1, -0.98],
	[2.12, 5.38, 0.12, -1.95, -0.35, -1.95, -0.35],
	[1.25, 7.75, 0.42, -2.75, -0.9, -2.75, -0.9],
	[1.42, 8.3, 0.75, -1.75, 0.4, -1.15, -0.2],
	[0.98, 8.13, 0.45, -1.35, 1.15, -0.55, 0.45],
	[2.95, 7.32, 0.16, -2.15, -0.55, -2.15, -0.55],
	[1.95, 17.4, 1.75, -6.2, 1.9, 2.35, 4.0], [1.42, 4.3, -0.08, -1.7, 2.6, 1.35, 2.55],
	[], [], [], [],
]
## The rotor of a helicopter: how high its hub is, and how long its blades are. It turns
## where the middle of the weight is, see CarDB.AHEAD.
const ROTOR: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO,
		Vector2(3.12, 5.03), Vector2(2.95, 5.08), Vector2(3.95, 7.31), Vector2(3.95, 8.18)]

## Where one gets in, seen from its middle; on the other side too, if it says so.
const DOORS: Array[Array] = [
	[Vector2(-0.95, -1.2), true], [Vector2(-0.85, -0.6), true], [Vector2(-0.95, 0.2), true], [Vector2(-1.2, 1.7), false], [Vector2(-1.25, -3.6), false],
	[Vector2(-1.75, -1.75), true], [Vector2(-2.3, -15.2), false], [Vector2(-1.15, -2.9), true], [Vector2(-1.1, -2.85), true], [Vector2(-1.05, -2.75), true], [Vector2(-1.6, -3.3), true], [Vector2(-1.75, -4.6), true],
]
const ROOM: Array[float] = [1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 0.7, 1.0, 1.0, 1.0, 1.0, 1.0] ## times how far off that is, for whether somebody is there

## Where people sit in it. The first flies it.
const SEATS: Array[Array] = [
	[Vector3(-0.25, 1.08, -1.32), Vector3(0.25, 1.08, -1.32), Vector3(-0.245, 1.1, -0.45), Vector3(0.245, 1.1, -0.45)],
	[Vector3(0, 1.1, -1.0), Vector3(0, 1.13, -0.2)],
	[Vector3(0, 2.0, 0.3)],
	[Vector3(-0.38, 1.57, -3.55), Vector3(0.38, 1.57, -3.55), Vector3(-0.42, 1.57, -1.9), Vector3(0.42, 1.57, -1.9)],
	[Vector3(-0.38, 1.42, -4.75), Vector3(0.38, 1.42, -4.75), Vector3(-0.45, 1.4, -2.6), Vector3(0.45, 1.4, -2.6)],
	[Vector3(-0.32, 1.88, -2.05), Vector3(0.32, 1.88, -2.05), Vector3(-0.32, 1.88, -1.1), Vector3(0.32, 1.88, -1.1)],
	[Vector3(-0.55, 3.38, -16.95), Vector3(0.55, 3.38, -16.95), Vector3(-0.55, 3.38, -15.9), Vector3(0.55, 3.38, -15.9)],
	[Vector3(0, 1.5, -3.3), Vector3(0, 1.53, -2.12)],
	[Vector3(0.31, 1.02, -3.0), Vector3(-0.31, 1.02, -3.0), Vector3(0.31, 1.1, -2.05), Vector3(-0.31, 1.1, -2.05)],
	[Vector3(0.31, 0.93, -2.95), Vector3(-0.31, 0.93, -2.95), Vector3(0.31, 0.94, -2.0), Vector3(-0.31, 0.94, -2.0)],
	[Vector3(0.6, 1.3, -4.35), Vector3(-0.6, 1.3, -4.35), Vector3(0.6, 1.15, -2.95), Vector3(-0.6, 1.15, -2.95)],
	[Vector3(0.52, 1.2, -5.2), Vector3(-0.52, 1.2, -5.2), Vector3(0.6, 1.1, -2.7), Vector3(-0.6, 1.1, -2.7)],
]

## What colours each is painted in: the stripes, or all of it.
const PAINTS: Array[Array] = [
	["1f4f8c", "a3282a", "2f6b4a", "c8872b", "3a3f45"], ["e3b51c", "d9682a", "2e6b47", "b53227"], ["e8b81e", "f0ede2", "2d6aa0"],
	["1d3557", "7c2a26", "3c4a4f", "2c5f5a"], ["23456e", "8c2f2b", "4b5257", "b08a3c"], ["c8342a", "e0a81f", "1f5f8f", "2f6f56"],
	["1c4f82", "b3372c", "1f6f6a", "d0752a"], ["7c868c"],
	["a8322a", "1f4f8c", "e9e7df", "2b2f33", "d6a024"], ["2f6f56", "c23b2c", "1d3557", "e2b02a"], ["c8342a", "d9d6cc", "23456e", "e07b1f"], ["4a4d38"],
]

const HOLDS := 24.0 ## m/s lost at once that throw people out through the front


static func wings(model: int) -> bool:
	return model >= FIRST and model < FIRST + PLANES


static func is_air(model: int) -> bool:
	return model >= FIRST


## Whether its small wheel is at the back, so that its nose points up on the ground.
static func tail_wheel(model: int) -> bool:
	return model in [CarDB.PTARMIGAN, CarDB.LOCUST, CarDB.MANTIS]


static func floats(model: int) -> bool:
	return model == CarDB.PELICAN


## How far its nose points up when it stands, in radians.
static func rests(model: int) -> float:
	if not tail_wheel(model):
		return 0.0
	var feet: Array = FEET[model - FIRST]
	return atan2(feet[2].y - feet[0].y, feet[2].z - feet[0].z)


static func paint(model: int, number: int) -> Color:
	var all := PAINTS[model - FIRST]
	return Color(all[number % all.size()])


## How wide its body is so far ahead of its middle.
static func wide_at(model: int, ahead: float) -> float:
	var t := ahead / CarDB.HALF_LONG[model]
	var w := CarDB.HALF_WIDE[model]
	if t > 0.45:
		return w * lerpf(1.0, 0.45, (t - 0.45) / 0.55)
	if t < (-0.25 if model < FIRST + PLANES else 0.05): # its tail
		return w * lerpf(1.0, 0.2, minf(((-0.25 if model < FIRST + PLANES else 0.05) - t) / 0.6, 1.0))
	return w


## The furthest any of it is from its middle, seen from above.
static func reach(model: int) -> float:
	var i := model - FIRST
	return maxf(CarDB.HALF_LONG[model], WINGS[i][1] if i < PLANES else CarDB.AHEAD[model] + ROTOR[i].y)


## How far somebody is from its nearest door.
static func off_from(c: CarState, at: Vector3) -> float:
	var i := c.model - FIRST
	var fwd := c.forward()
	at -= c.pos
	var x := -at.x * fwd.z + at.z * fwd.x
	var z := -at.x * fwd.x - at.z * fwd.z
	var door: Vector2 = DOORS[i][0]
	var side := absf(x - door.x)
	if DOORS[i][1]:
		side = minf(side, absf(x + door.x))
	return Vector3(side, maxf(absf(at.y) - 1.5, 0.0), z - door.y).length() * ROOM[i]


## Whether it flies, rather than stands or lies on something.
static func aloft(c: CarState) -> bool:
	return is_air(c.model) and not c.grounded


## One of those that would stand in such a place, see Island.stand_kind.
static func parks(kind: int, n: int) -> int:
	match kind:
		Island.S_SMALL:
			return CarDB.FINCH
		Island.S_BUSH:
			return CarDB.PTARMIGAN
		Island.S_FARM:
			return CarDB.LOCUST
		Island.S_PROP:
			return CarDB.SHEARWATER
		Island.S_JET:
			return CarDB.PEREGRINE
		Island.S_LINER:
			return CarDB.CONDOR
		Island.S_FLOATS:
			return CarDB.PELICAN
		Island.S_HELI:
			return CarDB.MAYFLY if n & 1 else CarDB.CRICKET
		Island.S_FIGHTER:
			return CarDB.GYRFALCON
		Island.S_ARMY_HELI:
			return CarDB.MANTIS
		Island.S_JEEP:
			return CarDB.PICKET
		Island.S_TRUCK:
			return CarDB.DROVER
	return CarDB.BUMBLEBEE
