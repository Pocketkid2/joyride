class_name CarState
extends RefCounted
## Everything about a car, or another craft, that the simulation reads or changes.

var model := 0
var pos := Vector3.ZERO ## the middle between the wheels, level with the road under them
var vel := Vector3.ZERO ## of its middle of weight
var rot := Quaternion.IDENTITY
var turn := Vector3.ZERO ## how fast that turns, about which way
var steer := 0.0 ## where the front wheels point: -1 all the way left .. 1 right
var power := 0.0 ## what a boat's engines or those of a plane give, of all they can: -1 astern .. 1 ahead. Of a helicopter, how fast its rotor turns. Of a car with jets, how much of the gas for them is gone
var grounded := true
var slides := false ## some tyre has let go, or a plane is about to stall
var brakes := false
var dead := false ## burnt out or drowned: it rolls, but nothing drives it
var fuel := 1.0 ## share of its tank that is full, see Fuel
var fills := false ## it is being filled up. Only the server changes that

# --- of a car with jets, see JetDrive
var boosts := false ## they push it along
var trick := 0 ## what those under it do
var spin := 0.0 ## and how much of that is done
var held := false ## the button for that was down before
var spent := false ## the gas has run out, and the button for the jets has not been let go since

## Where it heads, seen from above. Follows from `rot`; change both with `face`.
var yaw := 0.0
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
	rot = o.rot
	turn = o.turn
	yaw = o.yaw
	steer = o.steer
	power = o.power
	grounded = o.grounded
	slides = o.slides
	brakes = o.brakes
	dead = o.dead
	fuel = o.fuel
	fills = o.fills
	boosts = o.boosts
	trick = o.trick
	spin = o.spin
	held = o.held
	spent = o.spent


## Places and turns are kept in 32 bits as it is, which is what goes over the wire.
func snap() -> void:
	var f := PackedFloat32Array([steer, power, fuel, spin])
	steer = f[0]
	power = f[1]
	fuel = f[2]
	spin = f[3]


## Level, and heading that way.
func face(p_yaw: float) -> void:
	yaw = p_yaw
	rot = Quaternion(Vector3.UP, p_yaw)


func lie(p_rot: Quaternion) -> void:
	rot = p_rot
	var back := rot * Vector3.BACK
	yaw = atan2(back.x, back.z)


func forward() -> Vector3:
	return Vector3(-sin(yaw), 0.0, -cos(yaw))


## On its side or its roof, or nearly and not on the way back.
func tipped() -> bool:
	# How far the car's own up points up, and its right.
	return 1.0 - 2.0 * (rot.x * rot.x + rot.z * rot.z) < 0.45 or absf(right_up()) > 0.5 and vel.length_squared() < 12.0


## How far its right side is higher than its left: 1 when it lies on that.
func right_up() -> float:
	return 2.0 * (rot.x * rot.y + rot.w * rot.z)


func write(w: StreamPeerBuffer) -> void:
	w.put_u8(model)
	w.put_u8(int(grounded) | int(slides) << 1 | int(brakes) << 2 | int(dead) << 3 | int(fills) << 4)
	Protocol.put_v3(w, pos)
	Protocol.put_v3(w, vel)
	w.put_float(rot.x)
	w.put_float(rot.y)
	w.put_float(rot.z)
	w.put_float(rot.w)
	Protocol.put_v3(w, turn)
	w.put_float(steer)
	w.put_float(power)
	w.put_float(fuel)
	if model == CarDB.FIRETAIL:
		w.put_u8(trick | int(boosts) << 3 | int(held) << 4 | int(spent) << 5)
		w.put_float(spin)


static func read(r: StreamPeerBuffer) -> CarState:
	var s := CarState.new()
	s.model = mini(r.get_u8(), CarDB.ALL - 1)
	var b := r.get_u8()
	s.grounded = b & 1 != 0
	s.slides = b & 2 != 0
	s.brakes = b & 4 != 0
	s.dead = b & 8 != 0
	s.fills = b & 16 != 0
	s.pos = Protocol.get_v3(r)
	s.vel = Protocol.get_v3(r)
	var x := r.get_float()
	var y := r.get_float()
	var z := r.get_float()
	s.lie(Quaternion(x, y, z, r.get_float()))
	s.turn = Protocol.get_v3(r)
	s.steer = r.get_float()
	s.power = r.get_float()
	s.fuel = r.get_float()
	if s.model == CarDB.FIRETAIL:
		b = r.get_u8()
		s.trick = mini(b & 7, JetDrive.RIGHT)
		s.boosts = b & 8 != 0
		s.held = b & 16 != 0
		s.spent = b & 32 != 0
		s.spin = r.get_float()
	return s


func differs(o: CarState) -> bool:
	return pos.distance_squared_to(o.pos) > 0.0004 or absf(rot.dot(o.rot)) < 0.999998 \
			or vel.distance_squared_to(o.vel) > 0.01 or turn.distance_squared_to(o.turn) > 0.004 or dead != o.dead \
			or trick != o.trick or boosts != o.boosts or model == CarDB.FIRETAIL and absf(power - o.power) > 0.02
