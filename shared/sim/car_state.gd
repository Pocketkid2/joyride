class_name CarState
extends RefCounted
## Everything about a car that the simulation reads or changes.

var model := 0
var pos := Vector3.ZERO ## the middle, on the ground
var vel := Vector3.ZERO
var yaw := 0.0
var spin := 0.0 ## how fast that turns
var steer := 0.0 ## -1 left .. 1 right
var grounded := true
var slides := false
var brakes := false
var dead := false ## burnt out or drowned: it rolls, but nothing drives it
## Set by a step that ran into something: how hard, in m/s. Not sent.
var bump := 0.0


func clone() -> CarState:
	var s := CarState.new()
	s.copy_from(self)
	return s


func copy_from(o: CarState) -> void:
	model = o.model
	pos = o.pos
	vel = o.vel
	yaw = o.yaw
	spin = o.spin
	steer = o.steer
	grounded = o.grounded
	slides = o.slides
	brakes = o.brakes
	dead = o.dead


func snap() -> void:
	var f := PackedFloat32Array([wrapf(yaw, -PI, PI), spin, steer])
	yaw = f[0]
	spin = f[1]
	steer = f[2]


func forward() -> Vector3:
	return Vector3(-sin(yaw), 0.0, -cos(yaw))


func write(w: StreamPeerBuffer) -> void:
	w.put_u8(model | int(grounded) << 4 | int(slides) << 5 | int(brakes) << 6 | int(dead) << 7)
	Protocol.put_v3(w, pos)
	Protocol.put_v3(w, vel)
	w.put_float(yaw)
	w.put_float(spin)
	w.put_float(steer)


static func read(r: StreamPeerBuffer) -> CarState:
	var s := CarState.new()
	var b := r.get_u8()
	s.model = b & 15
	s.grounded = b & 16 != 0
	s.slides = b & 32 != 0
	s.brakes = b & 64 != 0
	s.dead = b & 128 != 0
	s.pos = Protocol.get_v3(r)
	s.vel = Protocol.get_v3(r)
	s.yaw = r.get_float()
	s.spin = r.get_float()
	s.steer = r.get_float()
	return s


func differs(o: CarState) -> bool:
	return pos.distance_squared_to(o.pos) > 0.0004 or absf(angle_difference(yaw, o.yaw)) > 0.002 or vel.distance_squared_to(o.vel) > 0.01 or dead != o.dead
