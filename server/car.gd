class_name Car
extends Ent
## A car, whoever or whatever moves it.

enum { LOOSE, LANE, POLICE } ## LOOSE ones are simulated: parked, driven by a player or left behind

var mode := LOOSE
var st := CarState.new()
var paint := 0
var health := 100.0
var riders: Array[Person] = [null, null, null, null]
var horn := false
var burns_since := 0
var spot := -1 ## the parking space it stood in
var left_at := 0 ## when somebody last sat in it
var last_hit_by: ServerPlayer = null
var touched := false ## a player has driven it

# --- in traffic
var lane: RoadGraph.Lane = null
var turn: RoadGraph.Lane = null ## the way it will take across the next crossing
var s := 0.0
var speed := 0.0
var waits := 0.0
var driver_look := 0

# --- with police in it
var mind: Driver = null
var target: ServerPlayer = null
var officer: Person = null
var cmd: InputCmd = null


func _init() -> void:
	super()
	kind = Protocol.CAR


func describe() -> void:
	var w := StreamPeerBuffer.new()
	w.put_u8(st.model)
	w.put_u16(paint)
	fixed = w.data_array


func awake() -> bool:
	return mode != LANE and (riders[0] != null or mode == POLICE or not st.grounded or st.vel.length_squared() > 0.01)


func free_seat() -> int:
	for k in CarDB.SEATS[st.model]:
		if riders[k] == null:
			return k
	return -1


func pack(w: StreamPeerBuffer) -> void:
	var flags := Protocol.CAR
	if st.brakes:
		flags |= Protocol.V_BRAKES
	if mode == POLICE and target != null:
		flags |= Protocol.V_SIREN
	if horn:
		flags |= Protocol.V_HORN
	if health < 25.0 and not st.dead:
		flags |= Protocol.V_BURNS
	if st.dead:
		flags |= Protocol.V_DEAD
	if riders[0] != null or mode != LOOSE:
		flags |= Protocol.V_DRIVEN
	w.put_u16(eid)
	w.put_u8(flags)
	w.put_u8(clampi(ceili(health), 0, 100) | (128 if st.slides else 0))
	Protocol.put_pos(w, st.pos)
	w.put_u16(int(wrapf(st.yaw, 0.0, TAU) / TAU * 65536.0) & 0xFFFF)
	w.put_16(clampi(roundi(st.vel.x * 200.0), -32767, 32767))
	w.put_16(clampi(roundi(st.vel.z * 200.0), -32767, 32767))
	w.put_8(roundi(st.steer * 127.0))
