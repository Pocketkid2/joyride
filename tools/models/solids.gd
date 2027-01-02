extends RefCounted
## Things in and on a car as formulas, for Sculpt.skin: negative inside, positive outside.

const Body := preload("res://tools/models/car_body.gd")


## As far within the skin of a car as its doors are thick, and above them less: there are only pillars.
class Inside:
	var body: Body
	var thick := 0.045
	var thin := 0.02

	func at(p: Vector3) -> float:
		if not body.has_cabin:
			return body.at(p) + thick
		var belt := body.c_belt.at(p.z)
		return body.at(p) + lerpf(thick, thin, smoothstep(belt - 0.06, belt + 0.01, p.y))


## The room inside a car: between two walls, above a floor, and not where the trunk or a wheel is.
class Room:
	var skin: Inside
	var wells: Array = []
	var deep := 0.4 ## so far from the middle the wheels begin
	var front := -1.0
	var back := 1.5
	var wide := 9.0
	var floor_ := 0.2
	var shelf := Vector2(9, 0) ## from where on the trunk is below it, and how high it is
	var nose := Vector2(-9, 0) ## and the same for what is ahead of the dashboard

	func at(p: Vector3) -> float:
		var d := skin.at(p)
		for w: Array in wells:
			d = Body.most(d, -maxf(Vector2(p.z - w[0], p.y - w[1]).length() - w[2] - 0.03, deep - 0.03 - absf(p.x)), 0.03)
		d = Body.most(d, front - p.z, 0.06)
		d = Body.most(d, p.z - back, 0.06)
		d = Body.most(d, absf(p.x) - wide, 0.03)
		d = Body.most(d, floor_ - p.y, 0.04)
		d = Body.most(d, Body.least(p.z - shelf.x, shelf.y - p.y, 0.03), 0.03)
		return Body.most(d, Body.least(nose.x - p.z, nose.y - p.y, 0.03), 0.03)


## What is left inside a box with walls so thick.
class Shell:
	var of: Object
	var thick := 0.045

	func at(p: Vector3) -> float:
		return of.at(p) + thick


## The room of a trunk, or where a van carries things. Under `under` it begins at `front`, and above that, where
## somebody sits before it, at `deck`.
class Boot:
	var skin: Object
	var wells: Array = []
	var deep := 0.4
	var front := 1.4
	var under := 9.0
	var deck := 9.0
	var floor_ := 0.4
	var wide := 9.0

	func at(p: Vector3) -> float:
		var d: float = skin.at(p)
		for w: Array in wells:
			d = Body.most(d, -maxf(Vector2(p.z - w[0], p.y - w[1]).length() - w[2] - 0.03, deep - 0.03 - absf(p.x)), 0.03)
		d = Body.most(d, floor_ - p.y, 0.03)
		d = Body.most(d, absf(p.x) - wide, 0.03)
		return Body.most(d, Body.least(maxf(front - p.z, p.y - under), deck - p.z, 0.02), 0.03)


## A box with round edges. `arch` is how much higher its top is in the middle, `slope` how much
## further ahead its front is below than above, and with `ribs` it is cloth over bows, so far apart.
class Chest:
	var mid := Vector3.ZERO
	var size := Vector3.ONE ## half of it
	var r := 0.03
	var arch := 0.0
	var ribs := 0.0
	var slope := 0.0

	func at(p: Vector3) -> float:
		var q := p - mid
		if arch > 0.0:
			q.y -= arch * (1.0 - pow(minf(absf(q.x) / size.x, 1.0), 2.5)) * smoothstep(0.0, size.y, q.y)
		if slope != 0.0:
			q.z += slope * q.y / size.y * smoothstep(0.0, -size.z, q.z)
		var d := Body.brick(q, size, r)
		if ribs > 0.0:
			d += 0.016 * pow(sin(q.z / ribs * PI), 2.0) * smoothstep(-size.y, -size.y * 0.4, q.y)
		return d


## Something round: a box whose corners are rounder the smaller `power` is, 2 being an egg.
class Egg:
	var mid := Vector3.ZERO
	var size := Vector3.ONE
	var power := 2.0
	var turn := Basis.IDENTITY
	var flat := Plane(Vector3.UP, 99.0) ## what lies above that is cut off
	var edge := 0.006

	func _init(p_mid: Vector3, p_size: Vector3, p_power := 2.5, p_turn := Basis.IDENTITY) -> void:
		mid = p_mid
		size = p_size
		power = p_power
		turn = p_turn.inverse()

	func at(p: Vector3) -> float:
		var q := (turn * (p - mid)).abs() / size
		var s := pow(pow(q.x, power) + pow(q.y, power) + pow(q.z, power), 1.0 / power)
		return Body.most((s - 1.0) * minf(size.x, minf(size.y, size.z)), flat.distance_to(p), edge)


## A seat, or half a bench if `wide` is that of one. The middle of the hips of whoever sits on it is
## a little above `hips`.
class Seat:
	var hips := Vector3.ZERO
	var lean := 0.2
	var wide := 0.25 ## from the middle to the side
	var high := 0.60 ## of the back
	var long := 0.50 ## of the cushion
	var thick := 0.15
	var puff := 0.035 ## how far the sides stand out
	var head := true
	var bench := 0.0 ## so far to the middle of a car goes the bench it is part of
	var low := 0.2 ## what it stands on

	func at(p: Vector3) -> float:
		var q := p - hips
		var x := absf(q.x)
		var side := wide
		if bench > 0.0 and q.x < 0.0:
			side = bench
		var swell := puff * smoothstep(0.13, 0.22, x) * (1.0 if bench == 0.0 or q.x > 0.0 else 0.3)
		# the cushion, higher in front than behind
		var c := Vector3(x, q.y + thick * 0.5 - 0.10 * (-q.z - 0.1) - swell, q.z + long * 0.5 - 0.16)
		var d := Body.brick(c, Vector3(side, thick * 0.5, long * 0.5), 0.05)
		# what it stands on
		d = Body.least(d, Body.brick(Vector3(x, q.y + thick * 0.5 + (hips.y - low) * 0.5, q.z + long * 0.5 - 0.15), Vector3(side - 0.05, (hips.y - low) * 0.5, long * 0.5 - 0.06), 0.02), 0.01)
		# the back, leaning
		var s := sin(lean)
		var t := cos(lean)
		var b := Vector3(x, q.y * t + (q.z - 0.13) * s, (q.z - 0.13) * t - q.y * s)
		var narrow := 1.0 - 0.12 * smoothstep(0.35, high, b.y)
		var back := Body.brick(Vector3(x / narrow, b.y - high * 0.5 + 0.04, b.z - 0.05 + swell * 0.9 * smoothstep(high, high * 0.6, b.y) + 0.02 * cos(b.y * 7.0)), Vector3(side, high * 0.5 + 0.04, 0.055), 0.045)
		d = Body.least(d, back, 0.03)
		if head:
			d = Body.least(d, Body.brick(Vector3(x, b.y - high - 0.085, b.z - 0.045), Vector3(0.125, 0.09, 0.045), 0.04), 0.03)
		return d


## The dashboard, with a hood over the instruments, and what is between the front seats.
class Dash:
	var body: Body
	var top := 0.9
	var face := -0.7 ## where it ends toward the seats
	var front := -1.2
	var wheel := Vector3.ZERO
	var side := 0.7
	var low := 0.25
	var console := Vector3(0.1, 0.5, 0.1) ## half as wide, how high, how far back; none if it is 0

	func at(p: Vector3) -> float:
		var x := absf(p.x)
		var over := p.x - wheel.x
		var hood := 0.055 * exp(-pow(over / 0.19, 4.0)) * smoothstep(face - 0.3, face - 0.08, p.z)
		var d := Body.most(p.y - top - hood + 0.02 * smoothstep(face - 0.12, face, p.z), p.z - face - hood * 0.5 + 0.20 * smoothstep(top - 0.14, top - 0.42, p.y) + 0.02 * cos((p.y - top) * 14.0), 0.05)
		d = Body.most(d, top - 0.5 - p.y, 0.05)
		d = maxf(d, front - p.z)
		if console.x > 0.0:
			var c := Body.brick(Vector3(x, p.y - (console.y + low) * 0.5 - 0.10 * smoothstep(face + 0.25, face - 0.05, p.z), p.z - (console.z + front) * 0.5), Vector3(console.x, (console.y - low) * 0.5, (console.z - front) * 0.5), 0.03)
			d = Body.least(d, c, 0.06)
		d = Body.most(d, body.at(p) + 0.05, 0.02)
		return maxf(d, x - side)
