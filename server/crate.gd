class_name Crate
extends Ent
## Cargo lying about, waiting for whoever takes it first.

var goal := Vector3.ZERO
var pay := 0
var time := 120.0 ## seconds there are to get it there
var tide := false
var until := 0 ## when it is cleared away; 0 for never


func _init() -> void:
	super()
	kind = Protocol.CRATE


func describe() -> void:
	var w := StreamPeerBuffer.new()
	w.put_u8(1 if tide else 0)
	fixed = w.data_array


func pack(w: StreamPeerBuffer) -> void:
	w.put_u16(eid)
	w.put_u8(Protocol.CRATE)
	Protocol.put_pos(w, pos)
