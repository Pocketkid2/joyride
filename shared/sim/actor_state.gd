class_name ActorState
extends RefCounted
## Everything about a person that the simulation reads or changes. The client gets
## its own from the server and replays its unanswered commands on top.

const MAX_HEALTH := 100

var pos := Vector3.ZERO ## the feet
var vel := Vector3.ZERO
var yaw := 0.0 ## which way the body faces
var pitch := 0.0
var grounded := false
var swims := false
var sneaks := false ## bent down, slow, and hardly heard
var alive := true
var health := MAX_HEALTH
var spawns := 0 ## goes up with every spawn, so nobody blends across one
var slot := 0
var owned := 1 ## a bit for each weapon
var mag := PackedInt32Array()
var spare := PackedInt32Array()
var cooldown := 0.0
var wind := 0.0 ## seconds until the blow or the throw that has begun
var reload_left := 0.0
var out := 0.0 ## how far the weapon is raised in a car, or how far one is out of its window, up to 1
var busy := 0.0 ## seconds left of getting in or out of a car, while one can do nothing else
var down := 0.0 ## seconds until they are on their feet again, knocked over; it only counts on the ground
var packed := false ## wears a parachute
var open := 0.0 ## how far it has opened, up to 1
var carries := false ## a briefcase, and has only the other hand for a weapon
var held := 0 ## buttons of the last command
var car := 0 ## entity number of the car they are in
var seat := 0 ## 0 drives

var pierces := 0 ## the window of their car they reach through, as its bit. Not sent.

## Set by a step in which a car ran into them: how hard, in m/s, and which. Not sent.
var bump := 0.0
var bump_by: CarState = null
var landed := 0.0 ## and by one that ended a fall: how fast they were, see FootMotor.harm_of. Not sent.
var tips := Vector2.ZERO ## falling or under a parachute, where they push themselves: to the right, and ahead, -1 to 1. Not sent.


func _init() -> void:
	mag.resize(WeaponDB.COUNT)
	spare.resize(WeaponDB.COUNT)


func clone() -> ActorState:
	var s := ActorState.new()
	s.copy_from(self)
	return s


func copy_from(o: ActorState) -> void:
	pos = o.pos
	vel = o.vel
	yaw = o.yaw
	pitch = o.pitch
	grounded = o.grounded
	swims = o.swims
	sneaks = o.sneaks
	alive = o.alive
	health = o.health
	spawns = o.spawns
	slot = o.slot
	owned = o.owned
	mag = o.mag.duplicate()
	spare = o.spare.duplicate()
	cooldown = o.cooldown
	wind = o.wind
	reload_left = o.reload_left
	out = o.out
	busy = o.busy
	down = o.down
	packed = o.packed
	open = o.open
	carries = o.carries
	held = o.held
	car = o.car
	seat = o.seat
	tips = o.tips


## Round everything to what survives the wire, on both sides after every tick.
func snap() -> void:
	var f := PackedFloat32Array([yaw, pitch, cooldown, reload_left, busy, wind, down, out, open])
	yaw = f[0]
	pitch = f[1]
	cooldown = f[2]
	reload_left = f[3]
	busy = f[4]
	wind = f[5]
	down = f[6]
	out = f[7]
	open = f[8]


func write(w: StreamPeerBuffer) -> void:
	Protocol.put_v3(w, pos)
	Protocol.put_v3(w, vel)
	w.put_float(yaw)
	w.put_float(pitch)
	w.put_u8(int(grounded) | int(swims) << 1 | int(alive) << 2 | int(packed) << 3 | int(open > 0.0) << 4 | int(carries) << 5 | int(sneaks) << 6)
	w.put_u8(clampi(health, 0, 255))
	w.put_u8(spawns & 255)
	w.put_u8(slot)
	w.put_u16(owned)
	for k in range(1, WeaponDB.COUNT):
		if owned & (1 << k) and WeaponDB.eats(k):
			w.put_u8(mag[k])
			w.put_u16(spare[k])
	w.put_float(cooldown)
	w.put_float(reload_left)
	w.put_float(busy)
	w.put_float(wind)
	w.put_float(down)
	w.put_float(out)
	if open > 0.0:
		w.put_float(open)
	w.put_u16(held)
	w.put_u16(car)
	w.put_u8(seat)


static func read(r: StreamPeerBuffer) -> ActorState:
	var s := ActorState.new()
	s.pos = Protocol.get_v3(r)
	s.vel = Protocol.get_v3(r)
	s.yaw = r.get_float()
	s.pitch = r.get_float()
	var flags := r.get_u8()
	s.grounded = flags & 1 != 0
	s.swims = flags & 2 != 0
	s.alive = flags & 4 != 0
	s.packed = flags & 8 != 0
	s.carries = flags & 32 != 0
	s.sneaks = flags & 64 != 0
	s.health = r.get_u8()
	s.spawns = r.get_u8()
	s.slot = r.get_u8()
	s.owned = r.get_u16()
	for k in range(1, WeaponDB.COUNT):
		if s.owned & (1 << k) and WeaponDB.eats(k):
			s.mag[k] = r.get_u8()
			s.spare[k] = r.get_u16()
	s.cooldown = r.get_float()
	s.reload_left = r.get_float()
	s.busy = r.get_float()
	s.wind = r.get_float()
	s.down = r.get_float()
	s.out = r.get_float()
	if flags & 16:
		s.open = r.get_float()
	s.held = r.get_u16()
	s.car = r.get_u16()
	s.seat = r.get_u8()
	return s


## Whether `o` is somewhere the client did not expect to be.
func differs(o: ActorState) -> bool:
	# In a car one is where the car is, which is compared by itself.
	return car == 0 and (pos.distance_squared_to(o.pos) > 0.0001 or vel.distance_squared_to(o.vel) > 0.01) or car != o.car or seat != o.seat \
			or slot != o.slot or mag != o.mag or spare != o.spare or owned != o.owned or absf(reload_left - o.reload_left) > 0.01 or absf(busy - o.busy) > 0.01 or absf(wind - o.wind) > 0.01 or absf(down - o.down) > 0.01 or absf(out - o.out) > 0.01 or packed != o.packed or carries != o.carries or absf(open - o.open) > 0.01
