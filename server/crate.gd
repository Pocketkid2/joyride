class_name Crate
extends Ent
## Cargo lying about, waiting for whoever takes it first. Or what is stolen in a heist.

enum { BOX, TIDE, BAG, PALLET, PARCEL, SAFE }

var goal := Vector3.ZERO
var pay := 0
var time := 120.0 ## seconds there are to get it there
var tide := false
var look := BOX ## what it looks like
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
	w.put_u8(TIDE if tide else look)
	fixed = w.data_array


func pack(w: StreamPeerBuffer) -> void:
	w.put_u16(eid)
	w.put_u8(Protocol.CRATE)
	Protocol.put_pos(w, pos)
