class_name Crate
extends Ent
## Cargo that waits for whoever takes it first: a briefcase. It is always in one place: it
## stands on the ground, somebody has it in their hand, or it is in the trunk of a car. What is
## stolen in a heist is one of these as well.

enum { BOX, TIDE, BAG, PALLET, PARCEL, SAFE }

var goal := Vector3.ZERO
var pay := 0
var time := 120.0 ## seconds there are to get it there
var tide := false
var look := BOX ## what it looks like
var car: Car = null ## whose trunk it is in. Nobody is told of it as something that stands about then
var by: Person = null ## who was at the wheel of that car
var told := Vector3.ZERO ## and where it was, when everybody heard of it last
var falls := false ## out of a plane, see Parcels
var until := 0 ## the tick at which it is cleared away; 0 for never
var yard := -1 ## the police station whose yard it lies in
var lost_by: ServerPlayer = null ## and who had it when they were arrested


func _init() -> void:
	super()
	kind = Protocol.CRATE


## The same goods in another crate, for the one that was carried is gone.
func again() -> Crate:
	var c := Crate.new()
	c.goal = goal
	c.pay = pay
	c.time = time
	c.tide = tide
	c.look = look
	c.until = until
	return c


func describe() -> void:
	var w := StreamPeerBuffer.new()
	w.put_u8(looks())
	w.put_u8(roundi(wrapf(yaw, 0.0, TAU) / TAU * 255.0))
	fixed = w.data_array


func looks() -> int:
	return TIDE if tide else look


func pack(w: StreamPeerBuffer) -> void:
	w.put_u16(eid)
	w.put_u8(Protocol.CRATE)
	Protocol.put_pos(w, pos)
