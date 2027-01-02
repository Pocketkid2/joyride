class_name Pumps
extends RefCounted
## Where one can fill up a car: the pumps of the gas stations, and the signs with their prices.
## Boats and planes get theirs at marinas and airfields, see Desks. All of it follows from the
## island, so nobody has to be told.

const REACH := 1.9 ## metres from a pump to the side of a car, as far as the hose goes
const SLOW := 1.0 ## m/s


class Station:
	var at := Vector3.ZERO ## the till, which its price hangs on
	var sign := Vector3.ZERO ## the top of its sign
	var way := Vector2.RIGHT ## along the road
	var pumps := PackedVector3Array() ## three places along each island with pumps


static var _made: Array[Station] = []
static var _of: Island


static func all(plan: Island) -> Array[Station]:
	if _of != plan:
		_of = plan
		_made = []
		for at: Vector3 in plan.tills.get(Rooms.PETROL, PackedVector3Array()):
			var s := Station.new()
			s.at = at
			_made.append(s)
		for o in plan.ob_kind.size():
			var kind := plan.ob_kind[o]
			if kind != Island.OB_LEG and kind != Island.OB_SIGN:
				continue
			var style := plan.ob_look[o] & 15
			if style != (1 if kind == Island.OB_LEG else Rooms.PETROL):
				continue
			var p := Vector3(plan.ob_x[o], plan.ob_y1[o], plan.ob_z[o])
			var s := _nearest(p)
			if s == null:
				continue
			var way := Vector2(plan.ob_c[o], plan.ob_s[o])
			if kind == Island.OB_SIGN:
				s.sign = p
				s.way = way
			else:
				for k: float in [-1.1, 0.0, 1.1]:
					s.pumps.append(Vector3(p.x + way.x * k, plan.ground(p.x, p.z, p.y).x, p.z + way.y * k))
	return _made


static func _nearest(p: Vector3) -> Station:
	var best: Station = null
	var least := 50.0
	for s in _made:
		var off := Vector2(s.at.x - p.x, s.at.z - p.z).length()
		if off < least:
			least = off
			best = s
	return best


## The station at one of whose pumps a car stands, or null.
static func near(plan: Island, car: CarState) -> Station:
	if car.dead or CarDB.is_craft(car.model):
		return null
	for s in all(plan):
		if absf(s.at.x - car.pos.x) > 45.0 or absf(s.at.z - car.pos.z) > 45.0:
			continue
		for p in s.pumps:
			if absf(p.y - car.pos.y) < 3.0 and CarMotor.off_from(car, p) < CarDB.HALF_WIDE[car.model] + REACH:
				return s
	return null


## What a gallon costs for that, where somebody is who could fill it up there, in tenths of a
## cent, or 0 if one cannot. `tick` says which day it is.
static func price_at(plan: Island, car: CarState, tick: float) -> int:
	if car.dead:
		return 0
	var day := Day.day_at(tick)
	var what := Fuel.TAKES[car.model]
	if not CarDB.is_craft(car.model):
		var s := near(plan, car)
		return Fuel.price(s.at, Fuel.STATION, day, what) if s != null else 0
	var d := Desks.near(plan, car.pos, car)
	return Fuel.price(d.at, Fuel.MARINA if d.kind == Desks.DOCK else Fuel.AIRFIELD, day, what) if d != null else 0
