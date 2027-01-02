class_name Hideout
extends RefCounted
## A garage of bare concrete by the lonely road up the northeast coast. It has no windows and no name, and
## above its door there is a small lamp for every race and every challenge on the island. Whoever
## has done them all finds the door open, and the Firetail behind it.
##
## The server says for whom it opens, see Secret. This is where it stands and what is in the way
## there. HideoutView draws it.
##
## In its own directions x runs along the road and -z is its front; heights are from its floor.

const PLACE := Vector3(3929.0, 3.27, -2821.0)
const WAY := Vector2(-0.70711, -0.70711) ## cosine and sine: its front looks at the road, southwest
const HALF := Vector2(6.2, 7.4) ## from the middle to the outside of its walls
const WALL := 0.3
const HIGH := 4.45 ## to the top of its roof
const ROOM := 4.1 ## and to its ceiling
const DOOR := Vector2(2.4, 3.0) ## half as wide as its door, and how high that is
const DRIVE := 10.2 ## metres from the door to the road
const CAR := Vector3(0.0, 0.0, 0.7) ## where the car stands, with its nose to the door
const OPENS_TO := 9.5 ## metres before the door at which it opens for a car
## What stands in it: the middle and half the size of each.
const BENCH: Array[Vector3] = [Vector3(5.45, 0.46, 2.1), Vector3(0.42, 0.46, 1.7)]
const CHESTS: Array[Vector3] = [Vector3(5.5, 0.6, -1.3), Vector3(0.36, 0.6, 1.15)]
const BOTTLES: Array[Vector3] = [Vector3(-5.45, 0.85, 4.3), Vector3(0.4, 0.85, 1.5)]
const TIRES: Array[Vector3] = [Vector3(-5.35, 0.62, -2.6), Vector3(0.42, 0.62, 0.9)]

static func at(p: Vector3) -> Vector3:
	return Vector3(PLACE.x + p.x * WAY.x - p.z * WAY.y, PLACE.y + p.y, PLACE.z + p.x * WAY.y + p.z * WAY.x)


static func to(p: Vector3) -> Vector3:
	var dx := p.x - PLACE.x
	var dz := p.z - PLACE.z
	return Vector3(dx * WAY.x + dz * WAY.y, p.y - PLACE.y, dz * WAY.x - dx * WAY.y)


static func frame() -> Transform3D:
	return Transform3D(Basis(Vector3(WAY.x, 0, WAY.y), Vector3.UP, Vector3(-WAY.y, 0, WAY.x)), PLACE)


## Which way a car looks that stands in it with its nose to the door.
static func yaw() -> float:
	return -atan2(WAY.y, WAY.x)


## Just before its door, where the map shows it.
static func doorstep() -> Vector3:
	return at(Vector3(0.0, 0.0, -HALF.y - 3.0))


static func holds(p: Vector3, more := 0.0) -> bool:
	if absf(p.x - PLACE.x) > 20.0 or absf(p.z - PLACE.z) > 20.0:
		return false
	var q := to(p)
	return absf(q.x) < HALF.x - WALL + more and absf(q.z) < HALF.y - WALL + more and q.y > -0.6 and q.y < ROOM


## Nothing grows there, nor between it and the road.
static func keeps_clear(x: float, z: float, more := 0.0) -> bool:
	if absf(x - PLACE.x) > 30.0 or absf(z - PLACE.z) > 30.0:
		return false
	var q := to(Vector3(x, 0, z))
	return absf(q.x) < HALF.x + 1.0 + more and absf(q.z) < HALF.y + 1.0 + more or absf(q.x) < DOOR.x + 1.5 + more and q.z < 0.0 and q.z > -HALF.y - DRIVE - 1.0


## Whether somebody stands close enough to its door to try it.
static func before_door(p: Vector3) -> bool:
	if absf(p.x - PLACE.x) > 20.0 or absf(p.z - PLACE.z) > 20.0:
		return false
	var q := to(p)
	return absf(q.x) < DOOR.x + 0.5 and q.z < -HALF.y and q.z > -HALF.y - 2.6 and absf(q.y) < 1.6


static func build(plan: Island) -> void:
	var inner := HALF - Vector2(WALL, WALL)
	_box(plan, Vector3(0, -0.4, 0), Vector3(HALF.x, 0.4, HALF.y))
	plan._paves(plan.ob_x.size() - 1, (HALF.x + HALF.y) * 0.7072, (HALF.x + HALF.y) * 0.7072)
	var up := HIGH * 0.5
	_box(plan, Vector3(0, up, HALF.y - WALL * 0.5), Vector3(HALF.x, up, WALL * 0.5))
	var side := (HALF.x - DOOR.x) * 0.5
	for s: float in [-1.0, 1.0]:
		_box(plan, Vector3(s * (HALF.x - WALL * 0.5), up, 0), Vector3(WALL * 0.5, up, inner.y))
		_box(plan, Vector3(s * (DOOR.x + side), up, -HALF.y + WALL * 0.5), Vector3(side, up, WALL * 0.5))
	_box(plan, Vector3(0, (DOOR.y + HIGH) * 0.5, -HALF.y + WALL * 0.5), Vector3(DOOR.x, (HIGH - DOOR.y) * 0.5, WALL * 0.5))
	_box(plan, Vector3(0, (ROOM + HIGH) * 0.5, 0), Vector3(HALF.x, (HIGH - ROOM) * 0.5, HALF.y))
	for it: Array[Vector3] in [BENCH, CHESTS, BOTTLES, TIRES]:
		_box(plan, it[0], it[1])
	plan.hideout_door = plan.ob_x.size()
	_box(plan, Vector3(0, DOOR.y * 0.5, -HALF.y + WALL * 0.5), Vector3(DOOR.x, DOOR.y * 0.5, 0.06))


static func _box(plan: Island, mid: Vector3, half: Vector3) -> void:
	var p := at(mid)
	plan.put_box(Vector2(p.x, p.z), WAY, half.x, half.z, p.y - half.y, p.y + half.y)


static func open(plan: Island, wide_open: bool) -> void:
	var y := PLACE.y - (1000.0 if wide_open else 0.0)
	plan.lift_box(plan.hideout_door, y, y + DOOR.y)


static func is_open(plan: Island) -> bool:
	return plan.ob_y1[plan.hideout_door] < -500.0
