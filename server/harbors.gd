class_name Harbors
extends RefCounted
## The boats that lie at docks and piers, and the planes and helicopters that stand on the
## airfields. Like parked cars they are there only while somebody is near enough to see
## them, and one that was taken away leaves its place empty until it is gone for good.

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
		AirMotor.put(boat.st, game.plan, Vector2(berth.x, berth.y), berth.z)
	boat.pos = boat.st.pos
	boat.yaw = boat.st.yaw
	boat.parked = true
	boat.berth = k
	boat.left_at = game.tick
	_taken[k] = boat
	game.loose.append(boat)
	game.add(boat)


## It is gone for good. Its place is filled again once nobody watches.
func forget(boat: Car) -> void:
	_taken.erase(boat.berth)
	if boat.touched and game.in_view(_seen_at(boat.berth)):
		_taken[boat.berth] = null
		_due.append(boat.berth)


func _seen_at(k: int) -> Vector3:
	var at := _place(k)
	return Vector3(at.x, game.plan.ground(at.x, at.y).x if k >= game.plan.berths.size() else Island.WATER_Y, at.y)
