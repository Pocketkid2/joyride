class_name Person
extends Ent
## Somebody: a player, a passer-by or a police officer.

enum { PLAYER, WALKER, OFFICER }

var role := WALKER
var st := ActorState.new()
var look := 0 ## what they wear: a number everybody makes the same clothes of
var fired_until := 0
var car: Car = null
var dead_since := 0
var owner: ServerPlayer = null ## for a player's body
var run_over := -100 ## when a car last hit them

# --- a walker's way along the pavements, see RoadGraph.walks
enum { ALONG, OVER, AWAY }
var way := ALONG
var from_corner := 0
var to_corner := 0
var s := 0.0 ## how far they have got: along the road, or on the straight line from a to b
var until := 0.0
var a := Vector3.ZERO ## for AWAY: the direction
var b := Vector3.ZERO
var idle := 0.0
var pace := 1.4
var scared := 0.0 ## seconds left of running
var scare_from := Vector3.ZERO

# --- an officer's
var beat: Car = null ## the car they came in
var target: ServerPlayer = null
var arrest := 0.0
var trigger := 0.0


func _init() -> void:
	super()
	kind = Protocol.PERSON


func describe() -> void:
	var w := StreamPeerBuffer.new()
	w.put_u8(role)
	w.put_u16(look & 0xFFFF)
	fixed = w.data_array


func pack(w: StreamPeerBuffer) -> void:
	var flags := Protocol.PERSON
	if st.alive:
		flags |= Protocol.P_ALIVE
	if st.held & (InputCmd.AIM | InputCmd.FIRE):
		flags |= Protocol.P_AIMS
	if st.swims:
		flags |= Protocol.P_SWIMS
	if car != null:
		flags |= Protocol.P_IN_CAR
	w.put_u16(eid)
	w.put_u8(flags)
	w.put_u8(st.slot | (st.spawns & 15) << 4)
	if car != null:
		w.put_u16(car.eid)
		w.put_u8(st.seat)
		return
	Protocol.put_pos(w, st.pos)
	w.put_u8(int(wrapf(st.yaw, 0.0, TAU) / TAU * 256.0) & 255)
	w.put_8(clampi(roundi(st.pitch * 80.0), -127, 127))
	w.put_8(clampi(roundi(st.vel.x * 10.0), -127, 127))
	w.put_8(clampi(roundi(st.vel.z * 10.0), -127, 127))
