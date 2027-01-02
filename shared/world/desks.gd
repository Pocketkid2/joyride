class_name Desks
extends RefCounted
## Places where one is not sold something from a list, but the server says what can be done
## for one: the counter of a police station, a garage, a marina, an airfield. Also the place in
## a mod shop where a car stands while they paint it, and the box with the switches at the wall
## of a police station.
##
## Where they are follows from the island, so nobody has to be told.

enum { FRONT, OFFICE, RING, DOCK, APRON, POWER, PAINTERS, BAY }
const COUNTERS: Array[int] = [FRONT, OFFICE, PAINTERS] ## there it depends on whoever stands behind it
enum { NOTHING = -1, CAR, BOAT, AIR } ## what is kept there

const MARINA := 6 ## so many boats side by side make a marina, and fewer do not
const NEXT := 90.0 ## metres from one berth of a harbor to another
const SLOW := 4.0 ## m/s, for whoever comes in to put something away


class Spot:
	var kind := RING
	var keeps := NOTHING
	var at := Vector3.ZERO
	var reach := 2.4 ## for somebody on foot
	var room := -1 ## the building it belongs to
	var out := 0.0 ## which way a car looks that is brought out
	var slots := PackedInt32Array() ## its berths or its stands
	var floats := PackedInt32Array() ## and its stands for planes that swim
	var name := ""


static var _made: Array[Spot] = []
static var _of: Island


static func all(plan: Island) -> Array[Spot]:
	if _of != plan:
		_of = plan
		_made = []
		for r in plan.rooms_of(Rooms.POLICE):
			_room(plan, r, FRONT, plan.room_plan(r).till, NOTHING)
			_room(plan, r, POWER, plan.room_plan(r).power, NOTHING).reach = 1.6
		for r in plan.rooms_of(Rooms.GARAGE):
			_room(plan, r, OFFICE, plan.room_plan(r).till, CAR)
			var s := _room(plan, r, RING, plan.room_plan(r).ring, CAR)
			s.reach = 3.2
			s.out = plan.room_yaw(r)
		for r in plan.rooms_of(Rooms.MODS):
			_room(plan, r, PAINTERS, plan.room_plan(r).till, NOTHING)
			_room(plan, r, BAY, plan.room_plan(r).bay, CAR).reach = 2.3
		for group in harbors(plan):
			if group.size() >= MARINA:
				_marina(plan, group)
		for r: Array in plan.runways:
			if r[0] != Fort.NAME: # nobody keeps a plane of their own there
				_airfield(plan, r)
	return _made


static func _room(plan: Island, r: int, kind: int, at: Vector2, keeps: int) -> Spot:
	var s := Spot.new()
	s.kind = kind
	s.keeps = keeps
	s.room = r
	s.at = plan.in_room(r, Vector3(at.x, 0.0, at.y))
	if kind == RING or kind == POWER:
		s.at.y = plan.ground(s.at.x, s.at.z, s.at.y + 1.0).x
	s.name = plan.place_name(s.at.x, s.at.z)
	_made.append(s)
	return s


## Which berths belong together: from each there are less than so many metres to another.
static func harbors(plan: Island) -> Array[PackedInt32Array]:
	var out: Array[PackedInt32Array] = []
	var left := range(plan.berths.size())
	while not left.is_empty():
		var group := PackedInt32Array([left.pop_back()])
		var k := 0
		while k < group.size():
			for m in range(left.size() - 1, -1, -1):
				if _flat(plan.berths[left[m]]).distance_to(_flat(plan.berths[group[k]])) < NEXT:
					group.append(left[m])
					left.remove_at(m)
			k += 1
		out.append(group)
	return out


static func middle(plan: Island, group: PackedInt32Array) -> Vector2:
	var mid := Vector2.ZERO
	for k in group:
		mid += _flat(plan.berths[k]) / group.size()
	return mid


static func _flat(p: Vector3) -> Vector2:
	return Vector2(p.x, p.y)


static func _marina(plan: Island, group: PackedInt32Array) -> void:
	var mid := middle(plan, group)
	var s := Spot.new()
	s.kind = DOCK
	s.keeps = BOAT
	s.slots = group
	for k in plan.stands.size():
		if plan.stand_kind[k] == Island.S_FLOATS and _flat(plan.stands[k]).distance_to(mid) < 150.0:
			s.floats.append(k)
	s.at = _open_ground(plan, mid, 90.0, 0.7, func(_p: Vector2) -> bool: return true)
	s.name = plan.place_name(s.at.x, s.at.z)
	_made.append(s)


static func _airfield(plan: Island, runway: Array) -> void:
	var s := Spot.new()
	s.kind = APRON
	s.keeps = AIR
	s.name = runway[0]
	var sum := Vector2.ZERO
	for k in plan.stands.size():
		var p := plan.stands[k]
		if plan.stand_kind[k] in [Island.S_LINER, Island.S_FLOATS] or absf(p.x - runway[1]) > runway[3] + 230.0 or absf(p.y - runway[2]) > runway[4] + 230.0:
			continue
		if not s.slots.is_empty() and _flat(p).distance_to(sum / s.slots.size()) > 400.0:
			continue
		sum += _flat(p)
		s.slots.append(k)
	if s.slots.is_empty():
		return
	# Beside where they stand, and neither before a nose nor under a wing.
	var free := func(at: Vector2) -> bool:
		for k in s.slots:
			var nose := _flat(plan.stands[k])
			var ahead := Vector2(-sin(plan.stands[k].z), -cos(plan.stands[k].z))
			var from := nose + ahead * 9.0
			if Geometry2D.get_closest_point_to_segment(at, from, nose - ahead * 18.0).distance_to(at) < 10.5:
				return false
		return absf(at.x - runway[1]) > runway[3] + 12.0 or absf(at.y - runway[2]) > runway[4] + 12.0
	s.at = _open_ground(plan, sum / s.slots.size(), 90.0, 2.0, free)
	s.reach = 3.2
	_made.append(s)


## The nearest place with nothing on it where one can walk about, level and dry.
static func _open_ground(plan: Island, about: Vector2, far: float, room: float, fits: Callable) -> Vector3:
	var r := 0.0
	while r < far:
		var many := maxi(int(r * TAU / 2.0), 1)
		for k in many:
			var at := about + Vector2.from_angle(k * TAU / many) * r
			var g := plan.ground(at.x, at.y)
			if g.y == Island.WATER or g.x < Island.WATER_Y + 0.2 or not fits.call(at):
				continue
			if plan.push_out(at.x, at.y, room, g.x + 0.4, g.x + 1.8).distance_to(at) > 0.05:
				continue
			var level := true
			for d: Vector2 in [Vector2(room, 0), Vector2(-room, 0), Vector2(0, room), Vector2(0, -room)]:
				var b := plan.ground(at.x + d.x, at.y + d.y, g.x + 1.0)
				level = level and b.y != Island.WATER and absf(b.x - g.x) < 0.2
			if level:
				return Vector3(at.x, g.x, at.y)
		r += 1.5
	return Vector3(about.x, plan.ground(about.x, about.y).x, about.y)


## What kind of place something is kept in. A plane that swims lies at a marina.
static func kept(model: int) -> int:
	if AirDB.is_air(model):
		return AIR if not AirDB.floats(model) else BOAT
	return BOAT if CarDB.is_craft(model) else CAR


## The one that somebody is at who is on foot, or who drives that. The counters are not
## among them.
static func near(plan: Island, at: Vector3, car: CarState) -> Spot:
	if car != null and (car.dead or car.vel.length() > SLOW):
		return null
	var kind := kept(car.model) if car != null else NOTHING
	for s in all(plan):
		if absf(s.at.x - at.x) > 260.0 or absf(s.at.z - at.z) > 260.0 or absf(s.at.y - at.y) > 5.0:
			continue
		if s.kind in COUNTERS:
			continue
		if car == null:
			if Vector2(s.at.x - at.x, s.at.z - at.z).length() < s.reach + 0.6:
				return s
		elif s.keeps == kind and _takes(plan, s, car):
			return s
	return null


## Whether what somebody has come in is far enough in to be put away: in the ring, at a
## berth, or where planes stand.
static func _takes(plan: Island, s: Spot, car: CarState) -> bool:
	var here := Vector2(car.pos.x, car.pos.z)
	if s.kind == RING or s.kind == BAY:
		return here.distance_to(Vector2(s.at.x, s.at.z)) < s.reach + 1.5
	if AirDB.is_air(car.model) and AirDB.aloft(car):
		return false
	if here.distance_to(Vector2(s.at.x, s.at.z)) < 30.0:
		return true
	for k in s.slots:
		if here.distance_to(_flat(plan.berths[k] if s.kind == DOCK else plan.stands[k])) < 18.0:
			return true
	for k in s.floats:
		if here.distance_to(_flat(plan.stands[k])) < 25.0:
			return true
	return false


## The police station whose power box, counter or whatever else is that near, or -1. They are
## numbered as in Island.rooms_of.
static func station_of(plan: Island, room: int) -> int:
	return plan.rooms_of(Rooms.POLICE).find(room)
