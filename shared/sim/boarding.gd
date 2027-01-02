class_name Boarding
extends RefCounted
## The way aboard a boat, from wherever somebody stands or swims to the seat they want, and
## off it again. It is a row of places where they stand for a moment, each with how they get
## there from the one before. The server takes from it how long that lasts, and
## client/body_moves.gd what it looks like.
##
## Places are as the boat has them: to the right of its middle, above the water line, and
## towards its stern.

enum {
	WALK, ## over the ground, the dock or a deck
	STEP, ## up or down, to where both feet fit
	RIM, ## up on the edge of the boat, with one foot first
	CLIMB, ## the same, but pulled up by both hands
	RUNGS, ## up a ladder on its side, from the water
	INSIDE, ## through a door, and out of sight until they are there
	DROP, ## a jump down, from the edge
}

const PACE := 2.7 ## m/s on the way
const HURRY := 4.4 ## and if that is a long one
const CROUCHES := 0.46 ## seconds to get down on one's knees and jump
const LANDS := 0.2 ## and to stand up again down there
const HIGH := 0.62 ## metres: what is higher than that one has to climb
const JUMPS := 3.0 ## m/s: off a boat that is faster one only jumps
const WET := -0.5 ## and below that they swim
const TAKES: Array[float] = [0.0, 0.42, 0.55, 1.2, 1.9, 0.55, 0.5] ## seconds for each but to walk
const SITS: Array[float] = [0.75, 0.3, 0.8] ## and to take one's seat: to sit down, to stand there, to swing a leg over it

## The edge of each boat, where somebody can step on it: how far from the bow's end, how far
## from the middle and how high.
const EDGE: Array[Array] = [
	[[-0.9, 0.36, 0.30], [0.05, 0.42, 0.24], [1.4, 0.42, 0.24]],
	[[-2.1, 0.5, 0.58], [-1.5, 0.66, 0.51], [-0.5, 0.82, 0.46], [2.3, 0.84, 0.47]],
	[[-2.6, 0.4, 0.97], [-2.1, 0.78, 0.80], [-1.2, 0.95, 0.70], [0.0, 0.98, 0.67], [2.8, 0.97, 0.67]],
	[[-3.9, 0.3, 1.4], [-3.2, 0.72, 1.3], [-2.2, 1.04, 1.19], [-1.0, 1.19, 1.09], [1.0, 1.24, 1.0], [3.4, 1.2, 0.97]],
	[[-5.0, 0.28, 1.02], [-3.8, 0.62, 1.02], [-2.2, 0.90, 1.01], [0.0, 1.08, 0.94], [2.5, 1.11, 0.88], [5.0, 1.0, 0.82]],
	[[-4.5, 0.6, 1.72], [-3.4, 1.12, 1.6], [-1.8, 1.47, 1.44], [0.5, 1.6, 1.3], [4.6, 1.5, 1.22]],
	[[-4.9, 0.3, 1.24], [-4.4, 0.5, 1.22], [-2.5, 1.15, 1.14], [0.0, 1.55, 1.08], [2.8, 1.48, 1.06], [5.1, 1.12, 1.07]],
	[[-7.4, 0.9, 3.2], [-5.8, 1.95, 2.8], [-3.0, 2.52, 2.2], [1.5, 2.58, 1.72], [6.0, 2.48, 1.7], [7.9, 2.1, 1.84]],
	[[-12.2, 1.0, 3.92], [-9.5, 2.2, 3.62], [-5.5, 2.9, 3.16], [1.0, 3.02, 2.6], [8.0, 2.95, 2.4], [11.8, 2.8, 2.36]],
]
const LADDER: Array[float] = [1.0, 2.7] ## how far back those of the trawler are, on its right and on its left
const STAIRS := 2.32 ## how far from its middle the yacht has stairs, up from where one swims


class Leg:
	var how: int
	var at: Vector3

	func _init(p_how: int, p_at: Vector3) -> void:
		how = p_how
		at = p_at


## How far from the middle and how high its edge is, so far back.
static func edge(m: int, z: float) -> Vector2:
	var all := EDGE[m - CraftDB.FIRST]
	for i in range(1, all.size()):
		if z < all[i][0] or i == all.size() - 1:
			var t := clampf((z - all[i - 1][0]) / (all[i][0] - all[i - 1][0]), 0.0, 1.0)
			return Vector2(lerpf(all[i - 1][1], all[i][1], t), lerpf(all[i - 1][2], all[i][2], t))
	return Vector2.ZERO


## Between where, towards the stern, one goes over the edge for a seat, on the side `s`.
static func _gate(m: int, seat: int, s: float) -> Vector2:
	match m:
		CarDB.SPRAT: return Vector2(0.15, 0.75)
		CarDB.MINNOW: return [Vector2(0.8, 1.15), Vector2(-0.6, -0.2), Vector2(-0.6, -0.2), Vector2(-0.7, -0.35)][seat]
		CarDB.HERRING: return Vector2(0.3, 2.0) if seat < 2 else Vector2(-1.3, 0.2)
		CarDB.MARLIN: return Vector2(1.65, 2.6) if seat < 2 else Vector2(-1.8, -1.55) # not under its roof
		CarDB.BARRACUDA: return Vector2(1.0, 1.3) if seat < 2 else Vector2(1.7, 1.9)
		CarDB.GROUPER: return Vector2(1.75, 3.3)
		CarDB.HALYARD: return Vector2(1.85, 2.45)
		CarDB.HADDOCK: return Vector2(0.1, 2.7) if s > 0.0 else Vector2(2.0, 4.4)
	return Vector2(2.0, 9.0)


## From the edge to where one stands before the seat, or on it. `s` is the side they come
## from, and `z` how far back they came over the edge.
static func _inside(m: int, seat: int, s: float, z: float) -> Array[Leg]:
	var at := CraftDB.seat(m, seat)
	var own := signf(at.x)
	var out: Array[Leg] = []
	var go := func(how: int, x: float, y: float, far: float) -> void:
		out.append(Leg.new(how, Vector3(x, y, far)))
	match m:
		CarDB.MINNOW:
			go.call(STEP, s * 0.42, 0.1, z)
			go.call(WALK, at.x, 0.1, [1.14, -0.1, -0.1, -0.74][seat])
		CarDB.HERRING:
			go.call(STEP, s * 0.5, 0.24, z)
			if seat < 2:
				go.call(WALK, s * 0.46, 0.24, at.z + 0.08)
			else:
				go.call(WALK, s * 0.48, 0.24, -0.75)
				go.call(WALK, own * 0.46, 0.24, -0.7)
		CarDB.MARLIN:
			if seat < 2:
				go.call(STEP, s * 0.86, 0.42, z)
				go.call(WALK, s * 0.82, 0.42, 0.46)
				go.call(WALK, at.x, 0.42, at.z)
			else: # onto the cushions
				go.call(STEP, s * 0.55, 0.9, -1.72)
				if s != own:
					go.call(WALK, own * 0.45, 0.9, -1.78)
		CarDB.BARRACUDA:
			if seat < 2: # by way of the seats, as there is no other
				go.call(STEP, s * 0.46, 0.65, 1.14)
				if s != own:
					go.call(WALK, own * 0.44, 0.65, 1.14)
			else:
				go.call(STEP, s * 0.72, 0.24, 1.8)
				go.call(WALK, own * 0.44, 0.24, 1.82)
		CarDB.GROUPER:
			go.call(STEP, s * 1.12, 0.55, z)
			if seat >= 2:
				go.call(WALK, at.x, 0.55, 3.6)
			else:
				go.call(WALK, 0.1, 0.55, 1.68)
				go.call(STEP, 0.05, 0.78, 1.05)
				if seat == 0:
					go.call(WALK, at.x, 0.78, at.z)
				else:
					go.call(WALK, -0.05, 0.78, -0.4)
					go.call(WALK, -0.55, 0.78, -0.66)
		CarDB.HALYARD:
			go.call(STEP, s * 0.92, 0.855, z)
			go.call(STEP, s * 0.34, 0.42, z)
			if seat == 0:
				go.call(WALK, s * 0.5, 0.42, 3.3)
				go.call(WALK, s * 0.78, 0.42, 3.95)
				go.call(WALK, 0.0, 0.42, at.z)
			else:
				go.call(WALK, own * 0.36, 0.42, at.z)
		CarDB.HADDOCK:
			go.call(STEP, s * 2.05, 1.0, z)
			if s < 0.0:
				go.call(WALK, -1.16, 1.0, 2.1 if z < 3.3 else 3.4)
			if seat < 2:
				go.call(WALK, s * 1.14, 1.0, 1.1)
				go.call(WALK, 0.7, 1.0, -0.06)
				go.call(INSIDE, at.x, at.y, at.z)
			elif seat == 2:
				if s < 0.0:
					go.call(WALK, -1.05, 1.0, 1.1)
					go.call(WALK, 0.9, 1.0, 1.1)
				go.call(WALK, at.x, 1.0, at.z)
			else:
				if s > 0.0:
					go.call(WALK, 0.9, 1.0, 1.1)
					go.call(WALK, -1.05, 1.0, 1.1)
				go.call(WALK, at.x, 1.0, at.z)
		CarDB.MERIDIAN:
			if z < 7.9: # along the cabin first
				go.call(WALK, s * 2.78, 2.42, 7.2)
			go.call(STEP, s * 2.45, 1.9, clampf(z, 7.9, 10.3))
			if seat < 2:
				go.call(WALK, s * 1.2, 1.9, 8.4)
				go.call(WALK, 0.0, 1.9, 7.75)
				go.call(INSIDE, at.x, at.y, at.z)
			else:
				if s != own:
					go.call(WALK, s * 1.15, 1.9, 8.8)
					go.call(WALK, own * 1.15, 1.9, 8.8)
				go.call(WALK, at.x, 1.9, 10.5)
	return out


## Where somebody in that seat leaves it, if nothing else speaks for another place: how far back.
static func leaves(m: int, seat: int, s: float) -> float:
	var gate := _gate(m, seat, s)
	return clampf(CraftDB.seat(m, seat).z, gate.x, gate.y)


## Somebody at `at` in the world, who wants that seat. `back` if it is for the way off.
static func way(c: CarState, plan: Island, seat: int, at: Vector3, back := false) -> Array[Leg]:
	var m := c.model
	var b := Basis(Vector3.UP, c.yaw)
	var from := b.transposed() * (at - c.pos)
	var s := signf(from.x) if absf(from.x) > 0.25 or CraftDB.seat(m, seat).x == 0.0 else signf(CraftDB.seat(m, seat).x)
	if s == 0.0:
		s = 1.0
	var wet := from.y < WET
	var out: Array[Leg] = [Leg.new(WALK, from)]
	if m == CarDB.MERIDIAN and (wet and not back or from.z > 12.4): # it has stairs at its stern
		_up_the_stairs(out, s, wet)
		var on := _inside(m, seat, s, 10.3)
		on[0].how = WALK
		out.append_array(on)
		return out
	var gate := _gate(m, seat, s)
	if wet and not back and m == CarDB.HADDOCK:
		gate = Vector2.ONE * LADDER[0 if s > 0.0 else 1]
	var z := clampf(from.z, gate.x, gate.y)
	# As far as there is something to walk on beside it. From there on along its edge.
	var here := from
	var off := edge(m, z).x + 0.42
	var ends := false
	for to: Vector3 in [Vector3(s * maxf(absf(from.x), off), from.y, from.z), Vector3(s * maxf(absf(from.x), off), from.y, z), Vector3(s * off, from.y, z)]:
		if wet:
			here = to
		elif not ends:
			var goes := _walks(c, plan, b, here, to)
			ends = goes.distance_to(to) > 0.25 and absf(goes.z - z) > 0.3
			here = goes
		if here.distance_to(out[-1].at) > 0.12 and (absf(here.x - from.x) > 0.1 or absf(here.z - from.z) > 0.1):
			out.append(Leg.new(WALK, here))
	var long := CarDB.HALF_LONG[m]
	var over := clampf(here.z, -long * 0.92, long * 0.92) if ends else z
	var top := edge(m, over)
	var rim := Vector3(s * top.x, top.y, over)
	if ends and absf(here.x) < top.x: # over the bow or the stern
		rim.x = here.x
	var rise := rim.y - here.y
	out.append(Leg.new(RUNGS if wet and not back and m == CarDB.HADDOCK else CLIMB if rise > HIGH else RIM, rim))
	if absf(over - z) > 0.3:
		var there := edge(m, z)
		if absf(over - z) > 2.5:
			var half := edge(m, (over + z) * 0.5)
			out.append(Leg.new(WALK, Vector3(s * half.x, half.y, (over + z) * 0.5)))
		out.append(Leg.new(WALK, Vector3(s * there.x, there.y, z)))
	out.append_array(_inside(m, seat, s, z))
	return out


static func _up_the_stairs(out: Array[Leg], s: float, wet: bool) -> void:
	if wet:
		var from := out[0].at
		var x := clampf(absf(from.x), 1.2, 2.2)
		if from.z < 13.9:
			out.append(Leg.new(WALK, Vector3(s * 3.5, from.y, 13.3)))
			x = 2.3
			out.append(Leg.new(CLIMB, Vector3(s * x, 0.5, 13.2)))
		else:
			out.append(Leg.new(WALK, Vector3(s * x, from.y, 13.95)))
			out.append(Leg.new(CLIMB, Vector3(s * x, 0.5, 13.3)))
	else:
		out.append(Leg.new(CLIMB if out[0].at.y < 0.5 - HIGH else STEP, Vector3(s * clampf(absf(out[0].at.x), 0.0, 2.2), 0.5, 13.2)))
	out.append(Leg.new(WALK, Vector3(s * STAIRS, 0.5, 13.12)))
	for k in 4:
		out.append(Leg.new(STEP, Vector3(s * STAIRS, 0.96 + 0.46 * k, 12.9 - 0.26 * k)))
	out.append(Leg.new(STEP, Vector3(s * 2.42, 1.9, 11.5)))


## How far one gets on foot from `from` to `to` without falling into the water or walking
## into a wall.
static func _walks(c: CarState, plan: Island, b: Basis, from: Vector3, to: Vector3) -> Vector3:
	var far := Vector2(to.x - from.x, to.z - from.z).length()
	var many := ceili(far / 0.2)
	var good := from
	for i in range(1, many + 1):
		var p := from.lerp(to, float(i) / many)
		var w := c.pos + b * p
		var top := maxf(plan.ground(w.x, w.z, c.pos.y + good.y + 0.6).x, plan.top_under(w.x, w.z, 0.15, c.pos.y + good.y + 0.6)) - c.pos.y
		if absf(top - good.y) > 0.5:
			break
		good = Vector3(p.x, top, p.z)
	return good


## The same the other way: from that seat to `at`, where they will stand, or swim. The first
## place is the one before the seat, and every one has how they come there.
static func off(c: CarState, plan: Island, seat: int, at: Vector3) -> Array[Leg]:
	var there := way(c, plan, seat, at, true)
	var out: Array[Leg] = [Leg.new(WALK, there[-1].at)]
	if there[-1].how == INSIDE: # out of its door
		out[0].at = CraftDB.seat(c.model, seat)
	for i in range(there.size() - 1, 0, -1):
		var how := there[i].how
		var to := there[i - 1].at
		if how == RIM or how == CLIMB or how == RUNGS:
			if to.y < WET: # straight into the water, and not first to where they would have climbed up
				out.append(Leg.new(DROP, there[0].at))
				return out
			how = DROP if there[i].at.y - to.y > 0.45 or how != RIM else STEP
		elif how == STEP and i < there.size() - 1 and there[i].at.y - to.y < -0.1 and _is_edge(there[i - 1]):
			how = RIM
		out.append(Leg.new(how, to))
	return out


static func _is_edge(leg: Leg) -> bool:
	return leg.how == RIM or leg.how == CLIMB or leg.how == RUNGS


## How long each of them takes, from the second on.
static func takes(legs: Array[Leg], k: int) -> float:
	var far := legs[k].at.distance_to(legs[k - 1].at)
	match legs[k].how:
		WALK: return clampf(far / lerpf(PACE, HURRY, smoothstep(1.5, 4.5, far)), 0.12, 2.4)
		DROP: return CROUCHES + falls(legs[k - 1].at.y - legs[k].at.y) + (0.0 if legs[k].at.y < WET else LANDS)
		STEP: return TAKES[STEP] + maxf(absf(legs[k].at.y - legs[k - 1].at.y) - 0.5, 0.0) * 0.5
	return TAKES[legs[k].how]


## How long one falls that deep.
static func falls(deep: float) -> float:
	return sqrt(maxf(deep, 0.25) * 2.0 / 9.8)


## And all of it, with sitting down or getting up.
static func seconds(legs: Array[Leg], m: int, seat: int) -> float:
	var all: float = SITS[CraftDB.pose(m, seat)]
	for k in range(1, legs.size()):
		all += takes(legs, k)
	return all
