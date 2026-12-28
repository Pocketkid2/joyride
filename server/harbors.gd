class_name Harbors
extends RefCounted
## The boats that lie at docks and piers. Like parked cars they are there only while
## somebody is near enough to see them, and one that was taken away leaves its berth empty
## until it is gone for good.

const SQUARE := 256.0
const FULL := 0.8 ## share of the berths that have a boat

var game: GameServer
var _berths := {} ## square -> the numbers of the berths in it
var _taken := {} ## berth -> the boat from it


func _init(p_game: GameServer) -> void:
	game = p_game
	for k in game.plan.berths.size():
		var at := game.plan.berths[k]
		var c := Vector2i(floori(at.x / SQUARE), floori(at.y / SQUARE))
		if not _berths.has(c):
			_berths[c] = PackedInt32Array()
		_berths[c].append(k)


func populate(at: Vector3) -> void:
	var n := int(NetConfig.SEE_CRAFT / SQUARE) + 1
	var c := Vector2i(floori(at.x / SQUARE), floori(at.z / SQUARE))
	for dx in range(-n, n + 1):
		for dz in range(-n, n + 1):
			for k: int in _berths.get(c + Vector2i(dx, dz), PackedInt32Array()):
				if _taken.has(k):
					continue
				var berth := game.plan.berths[k]
				if Vector2(berth.x - at.x, berth.y - at.z).length_squared() < NetConfig.SEE_CRAFT * NetConfig.SEE_CRAFT:
					_moor(k)


func _moor(k: int) -> void:
	var h := hash(k * 7919 + 13)
	if fposmod(h * 0.000137, 1.0) > FULL:
		_taken[k] = null
		return
	var berth := game.plan.berths[k]
	var boat := Car.new()
	boat.st.model = CraftDB.moored(game.plan.berth_long[k], h >> 5 & 0xFFFF)
	boat.paint = h >> 9 & 0xFFFF
	BoatMotor.put(boat.st, game.plan, Vector3(berth.x, Island.WATER_Y, berth.y), berth.z)
	boat.pos = boat.st.pos
	boat.yaw = boat.st.yaw
	boat.parked = true
	boat.berth = k
	boat.left_at = game.tick
	_taken[k] = boat
	game.loose.append(boat)
	game.add(boat)


func forget(boat: Car) -> void:
	_taken.erase(boat.berth)
