class_name CarShape
extends RefCounted
## What the cars are like to sit in, to walk round and to fall on: tools/models/cars.gd has measured that on their
## models and written it to CarShapes. Their windows are in CarGlass.
##
## Places here are a car's own: x to the right, y up, -z ahead.

## So many pieces there are along a car, with a height where each of them ends.
const CUTS := 40


## From the middle of a wheel to the road.
static func wheel_r(m: int) -> float:
	return CarShapes.ALL[m].wheel


## Where the axles are: x the one in front, y the one at the back.
static func axles(m: int) -> Vector2:
	var of: Dictionary = CarShapes.ALL[m]
	return Vector2(of.shift - of.base * 0.5, of.shift + of.base * 0.5)


# ------------------------------------------------------------ seats

## Where somebody sits: a hand below their hips.
static func seat_at(m: int, seat: int) -> Vector3:
	var s := _seat(m, seat)
	return Vector3(s.x if seat % 2 == 1 else -s.x, s.y, s.z)


## How far they lean back there, in radians.
static func lean_of(m: int, seat: int) -> float:
	return _seat(m, seat).w


static func _seat(m: int, seat: int) -> Vector4:
	var all: Array = CarShapes.ALL[m].seats
	return all[mini(seat >> 1, all.size() - 1)]


## The middle of the steering wheel.
static func steering(m: int) -> Vector3:
	return CarShapes.ALL[m].steering


static func floor_of(m: int) -> float:
	return CarShapes.ALL[m].floor


## Where a case stands that somebody has put into the trunk, and how high they have to lift it for that.
static func boot_of(m: int) -> Vector3:
	return CarShapes.ALL[m].boot


static func lip_of(m: int) -> float:
	return CarShapes.ALL[m].lip


# ------------------------------------------------------------ doors

## Where the gaps before, between and behind the doors are.
static func seams_of(m: int) -> Array:
	return CarShapes.ALL[m].seams


## Between where and where the door for a seat is: x is its hinge, y the end with the handle.
static func door_of(m: int, seat: int) -> Vector2:
	var seams := seams_of(m)
	var k := 1 if seat >= 2 and seams.size() > 2 else 0
	return Vector2(seams[k], seams[k + 1])


## How high the lower edge of a door is, and the upper one of its metal.
static func sill_of(m: int) -> float:
	return CarShapes.ALL[m].sill


static func belt_of(m: int) -> float:
	return CarAim.opening(m, 1).y


# ------------------------------------------------------------ its outside

## How high a car is, so far along it: 0 the front bumper, 1 the back.
static func top_at(m: int, t: float) -> float:
	return _along(CarShapes.ALL[m].top, t) if not is_open(m) else body_at(m, t)


## The same for its metal below the windows.
static func body_at(m: int, t: float) -> float:
	var cab := cab_of(m)
	var z := (t * 2.0 - 1.0) * CarDB.HALF_LONG[m]
	var top := _along(CarShapes.ALL[m].top, t)
	if z < cab.x or z > cab.y and not has_box(m):
		return top
	var pane: PackedVector3Array = CarGlass.panes(m)[2]
	return minf(top, lerpf(pane[1].y, pane[0].y, clampf((z - pane[1].z) / (pane[0].z - pane[1].z), 0.0, 1.0)))


static func _along(all: Array, t: float) -> float:
	var at := clampf(t, 0.0, 1.0) * CUTS
	var k := mini(int(at), CUTS - 1)
	return lerpf(all[k], all[k + 1], at - k)


## From where to where its windows go: the foot of the windshield, and that of the rear window. A
## truck has none there, and its cab ends behind the doors.
static func cab_of(m: int) -> Vector2:
	var all := CarGlass.panes(m)
	var rear: PackedVector3Array = all[CarGlass.REAR]
	return Vector2((all[CarGlass.WINDSHIELD] as PackedVector3Array)[0].z, rear[0].z if not rear.is_empty() and not has_box(m) else seams_of(m)[-1])


## Whether nothing is over the heads of those in it.
static func is_open(m: int) -> bool:
	return m == CarDB.TERN


## Whether there is a box with walls behind the doors.
static func has_box(m: int) -> bool:
	return m in [CarDB.DRAY, CarDB.BARROW, CarDB.AMBULANCE, CarDB.ARMORED, CarDB.DROVER]


## How high the roof is over those in front.
static func roof_of(m: int) -> float:
	return _along(CarShapes.ALL[m].top, seat_at(m, 0).z / CarDB.HALF_LONG[m] * 0.5 + 0.5)


# ------------------------------------------------------------ its lamps

## The middle of the headlight on the right, and of the rear light there.
static func lamp_at(m: int) -> Vector3:
	return CarShapes.ALL[m].lamp


static func tail_at(m: int) -> Vector3:
	return CarShapes.ALL[m].tail
