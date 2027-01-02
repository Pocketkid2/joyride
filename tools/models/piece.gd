extends RefCounted
## All corners of a car that belong to the same thing and are drawn in the same way.

var name := ""
var part := 0 ## see client/car_kit.gd
var door := 0
var door_was := 0 ## what it was called while it was made
var pane := -1
var hinge := Vector2.ZERO ## or the axle: how far back, how high
var out := 0.0 ## and how far to the side
var slot := -1 ## which layer of the pictures it is on
var col := Color.WHITE
var gloss := 0.0
var metal := 0.0
var v := PackedVector3Array()
var n := PackedVector3Array()
var uv := PackedVector2Array()
var idx := PackedInt32Array()
var lit := PackedFloat32Array() ## how much light gets to each corner
var box := AABB()


func measure() -> void:
	box = AABB(v[0], Vector3.ZERO) if not v.is_empty() else AABB()
	for q in v:
		box = box.expand(q)
