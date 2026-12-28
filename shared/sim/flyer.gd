class_name Flyer
extends RefCounted
## A grenade or a rocket on its way. Client and server move it by the same rules and from
## the same beginning, so it is told about once, when it starts, and again only if it hits
## something that moves. Only the server says where it goes off.

const GRAVITY := 14.0
const THROW := 17.5 ## m/s
const FUSE := 3.2 ## seconds
const FAST := 62.0 ## m/s of a rocket, after a moment
const LEAVES := 24.0
const FAR := 6.0 ## seconds a rocket has fuel
const R := 0.06

## What it does where it goes off: how far in metres, and how much right there, to people
## and to cars. The last two are a car, and a plane or a helicopter with all its fuel.
enum { SMALL, ROCKET, CAR, PLANE }
const REACH: Array[float] = [7.0, 7.5, 8.0, 12.0]
const HARM: Array[float] = [150.0, 190.0, 150.0, 190.0]
const HARM_CARS: Array[float] = [85.0, 260.0, 75.0, 120.0]

var num := 0
var weapon := 0
var pos := Vector3.ZERO
var vel := Vector3.ZERO
var left := FUSE
var who := 0 ## whose it is
var hit := false ## it touched something in the last step, for the sound
var past := Vector3.ZERO ## where it was before that


## For somebody in a car, `eye` is already where it leaves the hand, and it has all of the
## car's speed.
static func start(weapon_: int, eye: Vector3, yaw: float, pitch: float, along: Vector3, plan: Island, in_car := false) -> Flyer:
	var f := Flyer.new()
	f.weapon = weapon_
	var right := Vector3.RIGHT.rotated(Vector3.UP, yaw)
	if weapon_ == WeaponDB.GRENADE:
		var dir := Vector3.FORWARD.rotated(Vector3.RIGHT, minf(pitch + 0.17, 1.4)).rotated(Vector3.UP, yaw)
		f.pos = eye + _room(plan, eye, right * 0.14 + dir * 0.35 + Vector3(0, 0.12, 0)) if not in_car else eye
		f.vel = dir * THROW + along * (0.7 if not in_car else 1.0)
	else:
		var dir := Vector3.FORWARD.rotated(Vector3.RIGHT, pitch).rotated(Vector3.UP, yaw)
		f.pos = eye + _room(plan, eye, right * 0.19 + dir * 0.9) if not in_car else eye
		f.vel = (eye + dir * 45.0 - f.pos).normalized() * (LEAVES + (maxf(along.dot(dir), 0.0) if in_car else 0.0))
		f.left = FAR
	f.past = f.pos
	return f


## No further than there is room.
static func _room(plan: Island, from: Vector3, by: Vector3) -> Vector3:
	var d := by.length()
	return by / d * maxf(minf(plan.ray(from, by / d, d + 0.15) - 0.15, d), 0.0)


## Whether it goes off now, as far as the island is concerned.
func step(plan: Island, dt: float) -> bool:
	left -= dt
	hit = false
	past = pos
	if weapon != WeaponDB.GRENADE:
		var had := vel.length()
		var speed := maxf(minf(had + 90.0 * dt, FAST), had)
		vel = vel.normalized() * speed
		var way := speed * dt
		var free := plan.ray(pos, vel / speed, way)
		pos += vel / speed * free
		return free < way or left <= 0.0 or pos.y < Island.WATER_Y
	if vel != Vector3.ZERO:
		vel.y -= GRAVITY * dt
		var way := vel.length() * dt
		var dir := vel.normalized()
		var free := plan.ray(pos, dir, way + R)
		if free < way + R:
			pos += dir * maxf(free - R, 0.0)
			var n := _face(plan, dir)
			var into := -vel.dot(n)
			hit = into > 1.0
			# Some of what goes into the ground comes back, and along it it rubs.
			vel += n * into * 1.35
			vel -= (vel - n * vel.dot(n)) * minf(0.22 + 2.0 * dt, 1.0)
			if n.y > 0.7 and vel.length() < 0.6:
				vel = Vector3.ZERO
		else:
			pos += dir * way
		if pos.y < Island.WATER_Y - 0.3: # it sinks slowly
			vel *= exp(-6.0 * dt)
	return left <= 0.0


## Which way that looks which it has just come up against.
func _face(plan: Island, dir: Vector3) -> Vector3:
	var g := plan.ground(pos.x, pos.z, pos.y + 0.5).x
	if pos.y - g < 0.25:
		var e := 0.3
		var n := Vector3(plan.ground(pos.x - e, pos.z, pos.y + 0.6).x - plan.ground(pos.x + e, pos.z, pos.y + 0.6).x, 2.0 * e,
				plan.ground(pos.x, pos.z - e, pos.y + 0.6).x - plan.ground(pos.x, pos.z + e, pos.y + 0.6).x)
		if absf(n.x) < 1.2 and absf(n.z) < 1.2 and n.dot(dir) < 0.0:
			return n.normalized()
	var p := pos + dir * R * 1.5
	var out := plan.push_out(p.x, p.z, R * 1.5, pos.y - 0.02, pos.y + 0.02)
	var side := Vector3(out.x - p.x, 0, out.y - p.z)
	if side.length_squared() > 1e-8 and side.dot(dir) < 0.0:
		return side.normalized()
	return Vector3(0, -signf(dir.y) if dir.y != 0.0 else 1.0, 0)


## Tells it: at its start, or when it was knocked off its way.
func write(w: StreamPeerBuffer) -> void:
	w.put_u16(num)
	w.put_u16(who)
	w.put_u8(weapon)
	Protocol.put_v3(w, pos)
	Protocol.put_v3(w, vel)
	w.put_float(left)


static func read(r: StreamPeerBuffer) -> Flyer:
	var f := Flyer.new()
	f.num = r.get_u16()
	f.who = r.get_u16()
	f.weapon = r.get_u8()
	f.pos = Protocol.get_v3(r)
	f.vel = Protocol.get_v3(r)
	f.left = r.get_float()
	f.past = f.pos
	return f
