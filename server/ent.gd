class_name Ent
extends RefCounted
## Anything on the island that a client may be told about.
##
## What an entity looks like to others is packed once per snapshot, for everybody.
## Its version goes up only when those bytes change, so a parked car costs nothing
## once a client has it. Where it was at each of the last snapshots is kept, which
## is exactly what clients draw between: that is what shots are judged by.

const PAST := 16

var eid := 0
var kind := Protocol.CAR
var pos := Vector3.ZERO
var yaw := 0.0
var version := 0
var blob := PackedByteArray()
var fixed := PackedByteArray() ## what never changes, sent once
var cell := Vector2i(1 << 20, 0)
var gone := false
var same := 0 ## snapshots since its bytes last changed

var _past_pos := PackedVector3Array()
var _past_yaw := PackedFloat32Array()
var _past_tick := PackedInt32Array()
var _refreshed := -1


func _init() -> void:
	_past_pos.resize(PAST)
	_past_yaw.resize(PAST)
	_past_tick.resize(PAST)
	_past_tick.fill(-1)


func describe() -> void:
	pass


func pack(_w: StreamPeerBuffer) -> void:
	pass


## Whether a snapshot can do without looking at it again.
func rests(_turn: int) -> bool:
	return false


## Once per snapshot, unless it rests. `scratch` saves making a buffer for each of
## hundreds.
func refresh(tick: int, scratch: StreamPeerBuffer) -> void:
	var step := NetConfig.SNAPSHOT_INTERVAL
	var i := (tick / step) % PAST
	if _refreshed >= 0:
		# It was where it was last seen for as long as it rested.
		var was := (_refreshed / step) % PAST
		for t in range(maxi(_refreshed / step + 1, tick / step - PAST + 2), tick / step):
			_past_pos[t % PAST] = _past_pos[was]
			_past_yaw[t % PAST] = _past_yaw[was]
			_past_tick[t % PAST] = t * step
	_refreshed = tick
	_past_pos[i] = pos
	_past_yaw[i] = yaw
	_past_tick[i] = tick
	scratch.clear()
	pack(scratch)
	var now := scratch.data_array
	if now != blob:
		blob = now
		version += 1
		same = 0
	else:
		same += 1


## Where a client that was drawing `tick` saw it. The yaw is in w.
func seen_at(tick: float) -> Vector4:
	var step := NetConfig.SNAPSHOT_INTERVAL
	var t0 := int(tick) / step * step
	var i := (t0 / step) % PAST
	var k := (i + 1) % PAST
	if tick < 0.0 or _past_tick[i] != t0:
		return Vector4(pos.x, pos.y, pos.z, yaw)
	if _past_tick[k] != t0 + step or _past_pos[i].distance_squared_to(_past_pos[k]) > 36.0:
		return Vector4(_past_pos[i].x, _past_pos[i].y, _past_pos[i].z, _past_yaw[i])
	var f := (tick - t0) / step
	var p := _past_pos[i].lerp(_past_pos[k], f)
	return Vector4(p.x, p.y, p.z, lerp_angle(_past_yaw[i], _past_yaw[k], f))
