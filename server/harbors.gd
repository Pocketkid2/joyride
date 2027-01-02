class_name Harbors
extends RefCounted
## The boats that lie at docks and piers, the planes and helicopters that stand on the
## airfields, and all that the army has at its base. Like parked cars they are there only while
## somebody is near enough to see them, and one that was taken away leaves its place empty until
## it is gone for good.

const SQUARE := 256.0
const FULL := 0.8 ## share of the berths that have a boat
const READY := 0.88 ## and of the stands that have a plane

var game: GameServer
var _berths := {} ## square -> the numbers of the berths in it, and after all of those the stands
var _taken := {} ## berth -> the boat from it
var _due: Array[int] = [] ## places that are free again, but somebody looks there


func _init(p_game: GameServer) -> void:
	game = p_game
	for k in game.plan.berths.size() + game.plan.stands.size():
		var at := _place(k)
		var c := Vector2i(floori(at.x / SQUARE), floori(at.y / SQUARE))
		if not _berths.has(c):
			_berths[c] = PackedInt32Array()
		_berths[c].append(k)


func _place(k: int) -> Vector3:
	return game.plan.berths[k] if k < game.plan.berths.size() else game.plan.stands[k - game.plan.berths.size()]


func populate(at: Vector3) -> void:
	for i in range(_due.size() - 1, -1, -1):
		if not game.in_view(_seen_at(_due[i])):
			_taken.erase(_due[i])
			_due.remove_at(i)
	var n := int(NetConfig.SEE_CRAFT / SQUARE) + 1
	var c := Vector2i(floori(at.x / SQUARE), floori(at.z / SQUARE))
	for dx in range(-n, n + 1):
		for dz in range(-n, n + 1):
			for k: int in _berths.get(c + Vector2i(dx, dz), PackedInt32Array()):
				if _taken.has(k):
					continue
				var berth := _place(k)
				if Vector2(berth.x - at.x, berth.y - at.z).length_squared() < NetConfig.SEE_CRAFT * NetConfig.SEE_CRAFT:
					_moor(k)


func _moor(k: int) -> void:
	var h := hash(k * 7919 + 13)
	var stand := k - game.plan.berths.size()
	if fposmod(h * 0.000137, 1.0) > (FULL if stand < 0 else READY):
		_taken[k] = null
		return
	var berth := _place(k)
	var boat := Car.new()
	boat.paint = h >> 9 & 0xFFFF
	if stand < 0:
		boat.st.model = CraftDB.moored(game.plan.berth_long[k], h >> 5 & 0xFFFF)
		BoatMotor.put(boat.st, game.plan, Vector3(berth.x, Island.WATER_Y, berth.y), berth.z)
	else:
		boat.st.model = AirDB.parks(game.plan.stand_kind[stand], stand)
		if CarDB.is_craft(boat.st.model):
			AirMotor.put(boat.st, game.plan, Vector2(berth.x, berth.y), berth.z)
		else: # at the military base there are jeeps and trucks as well
			CarMotor.put(boat.st, game.plan, Vector3(berth.x, game.plan.ground(berth.x, berth.y).x, berth.y), berth.z)
	boat.pos = boat.st.pos
	boat.yaw = boat.st.yaw
	boat.parked = true
	boat.berth = k
	boat.left_at = game.tick
	_taken[k] = boat
	game.loose.append(boat)
	game.add(boat)


## What somebody has kept is brought out here: to the nearest place that is free and large
## enough. A plane for which there is none stands at the end of the runway. Null if there
## is nothing at all.
func berth_for(model: int, paint: int, s: Desks.Spot) -> Car:
	var plan := game.plan
	var many := plan.berths.size()
	var fits: Array[Vector2] = [] ## how good it is, and which
	var here := Vector2(s.at.x, s.at.z)
	if CarDB.KIND[model] == CarDB.BOAT:
		for k in s.slots:
			var long := plan.berth_long[k]
			if long >= {CarDB.HADDOCK: 14.0, CarDB.MERIDIAN: 20.0}.get(model, CarDB.HALF_LONG[model] * 2.0 - 0.5) and (long < 20.0 or model == CarDB.MERIDIAN):
				fits.append(Vector2(Vector2(plan.berths[k].x, plan.berths[k].y).distance_to(here), k))
	else:
		for k in s.floats if AirDB.floats(model) else s.slots:
			var kind := plan.stand_kind[k]
			var pad := kind in [Island.S_HELI, Island.S_HELI_BIG]
			if AirDB.floats(model) or pad != AirDB.wings(model) and (pad or model not in [CarDB.SHEARWATER, CarDB.PEREGRINE, CarDB.GYRFALCON] or kind in [Island.S_PROP, Island.S_JET]) and (model != CarDB.MANTIS or kind == Island.S_HELI_BIG):
				fits.append(Vector2(Vector2(plan.stands[k].x, plan.stands[k].y).distance_to(here), many + k))
	fits.sort()
	for f in fits:
		var k := int(f.y)
		var at := _place(k)
		if not _empty_out(k, at, model):
			continue
		var it := _craft(model, paint)
		if k < many:
			BoatMotor.put(it.st, plan, Vector3(at.x, Island.WATER_Y, at.y), at.z)
		else:
			AirMotor.put(it.st, plan, Vector2(at.x, at.y), at.z)
		it.berth = k
		_taken[k] = it
		return _out(it)
	if s.kind != Desks.APRON:
		return null
	for r: Array in plan.runways:
		if r[0] == s.name:
			for end: float in [1.0, -1.0]:
				var way := Vector2(0, end) if r[4] > r[3] else Vector2(end, 0)
				var at := Vector2(r[1], r[2]) + way * (maxf(r[3], r[4]) - 12.0 - CarDB.HALF_LONG[model] * 2.0)
				if not game.make_room(Vector3(at.x, plan.ground(at.x, at.y).x, at.y), CarDB.reach(model) + 6.0):
					continue
				var it := _craft(model, paint)
				AirMotor.put(it.st, plan, at, atan2(way.x, way.y))
				return _out(it)
	return null


## Whether a place is free, once a boat or a plane that nobody has touched is out of the way.
func _empty_out(k: int, at: Vector3, model: int) -> bool:
	var there: Car = _taken.get(k)
	if there != null and not there.gone and there.berth == k and not there.touched and there.riders == [null, null, null, null] and there.kept == null:
		game.remove(there)
	var spot := Vector3(at.x, game.plan.ground(at.x, at.y).x if k >= game.plan.berths.size() else Island.WATER_Y, at.y)
	var need := CarDB.HALF_WIDE[model] + 0.6
	for car: Car in game.loose:
		if car.gone or car.berth >= 0 and car.berth != k and not car.touched: # the neighbors
			continue
		if absf(car.pos.y - spot.y) < 6.0 and CarMotor.off_from(car.st, spot) < need:
			return false
	return true


static func _craft(model: int, paint: int) -> Car:
	var it := Car.new()
	it.st.model = model
	it.paint = paint
	return it


func _out(it: Car) -> Car:
	it.pos = it.st.pos
	it.yaw = it.st.yaw
	it.left_at = game.tick
	game.loose.append(it)
	game.add(it)
	return it


## It is gone for good. Its place is filled again once nobody watches.
func forget(boat: Car) -> void:
	if _taken.get(boat.berth) != boat: # something else lies there by now
		return
	_taken.erase(boat.berth)
	if boat.touched and game.in_view(_seen_at(boat.berth)):
		_taken[boat.berth] = null
		_due.append(boat.berth)


func _seen_at(k: int) -> Vector3:
	var at := _place(k)
	return Vector3(at.x, game.plan.ground(at.x, at.y).x if k >= game.plan.berths.size() else Island.WATER_Y, at.y)
