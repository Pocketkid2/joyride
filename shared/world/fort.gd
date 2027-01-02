class_name Fort
extends RefCounted
## Fort Tamarack, the military base: a level piece of land in the hills west of Fallow, a mile
## from the sea and as far from the city, with a fence round it, a runway, hangars, barracks and
## a motor pool. tools/world/base.gd has put it on the island; Garrison sees to who is there.
##
## Whoever goes in is shot at. Nobody is told off first: the signs at the gate say so.

const NAME := "Fort Tamarack"
const LEVEL := 20.0 ## how high all of it lies
const GROUND := Rect2(1712, 48, 656, 304) ## what is level
const FENCE := Rect2(1720, 56, 640, 288)
const WIRE := 3.5 ## metres that the fence is high: too high to get over by climbing
const GATE := Vector2(2360, 200) ## the gatehouse, with a lane on either side of it
const GATE_HALF := 9.0
const RUNWAY := Rect2(1776, 304, 544, 32)
const ROAD_END := 2528.0 ## the way in begins there, at the country road
const TOWER_HIGH := 7.0 ## metres up to where the guard in a watchtower stands
const WARNS := 60.0 ## metres round the fence in which one is told what it is
const ROOF := 130.0 ## metres above it below which whoever flies over it is in it too

## Where the watchtowers are, and the one at the gate.
const TOWERS: Array[Vector2] = [Vector2(1732, 68), Vector2(1732, 284), Vector2(2348, 284), Vector2(2348, 68), Vector2(2346, 176)]


static func middle() -> Vector3:
	return Vector3(FENCE.get_center().x, LEVEL, FENCE.get_center().y)


## Whether a place is inside the fence, or no further than `more` outside.
static func inside(p: Vector3, more := 0.0) -> bool:
	return FENCE.grow(more).has_point(Vector2(p.x, p.z))


## Whether somebody there is where they may not be, on the ground or low above it.
static func trespasses(p: Vector3) -> bool:
	return inside(p, -0.5) and p.y < LEVEL + ROOF
