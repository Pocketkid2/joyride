class_name Gore
extends RefCounted
## Where a ramp leaves the freeway or joins it, as it is on real ones: one lane more beside
## the others that begins with a taper and runs along with them for a while, separated by
## short dashes; then the painted triangle between the two, the gore; and at its end the
## nose, from where on each has its own barrier.
##
## The maker lays ramps by these measures, puts up barriers and signs by them, and whoever
## paints the road looks up here what lines there are.

const BESIDE := 6.95 ## from the middle of its half of the freeway to that of a ramp that runs along with it
const TAPER := 50.0 ## metres in which that lane opens, or closes
const ALONG := 75.0 ## and in which it is there
const NOSE := 8.95 ## so far apart the two have barriers of their own
const LINE := 4.35 ## from the middle of the freeway's half to the lines at its sides
const RAMP_LINE := 2.6 ## the same for a ramp

var ramp := 0 ## its road
var leaves := true ## or it joins the freeway
var beside := 0 ## the part of the freeway it runs along with
var gore := 0.0 ## where the triangle begins, in metres from the crossing of the two
var nose := 0.0 ## and where it ends
var tip := Vector3.ZERO ## the place of that
var way := Vector2.ZERO ## towards which the triangle opens
var offs := PackedFloat32Array() ## how far apart the two are, every metre from the crossing


## How far beside the freeway's middle a ramp runs, so many metres from their crossing.
static func opens(u: float) -> float:
	return BESIDE * smoothstep(0.0, TAPER, u)


## Slowly away from a straight line and slowly into another, by `t` of the way.
static func eased(t: float) -> float:
	t = clampf(t, 0.0, 1.0)
	return t * t * t * (t * (t * 6.0 - 15.0) + 10.0)


## All there are on the island.
static func all(isl: Island) -> Array[Gore]:
	var out: Array[Gore] = []
	var ways := {}
	for e in isl.edge_a.size():
		if isl.edge_cls[e] == Island.HIGHWAY:
			ways.get_or_add(isl.edge_a[e], {})[true] = e
			ways.get_or_add(isl.edge_b[e], {})[false] = e
	for e in isl.edge_a.size():
		if isl.edge_cls[e] != Island.RAMP:
			continue
		for leaves_: bool in [true, false]:
			var n := isl.edge_a[e] if leaves_ else isl.edge_b[e]
			if not ways.has(n) or not ways[n].has(leaves_):
				continue
			var g := Gore.new()
			g.ramp = e
			g.leaves = leaves_
			g.beside = ways[n][leaves_]
			if g._measure(isl):
				out.append(g)
	return out


## The middle of a road, so far from one of its ends: the place and which way one drives.
static func _on(isl: Island, e: int, s: float, from_start: bool) -> Array:
	var a := isl.edge_first[e]
	var b := isl.edge_first[e + 1] - 1
	var k := a if from_start else b
	var step := 1 if from_start else -1
	while true:
		var p := Vector2(isl.pt_x[k], isl.pt_z[k])
		var q := Vector2(isl.pt_x[k + step], isl.pt_z[k + step])
		var l := p.distance_to(q)
		if s <= l or k + step == a or k + step == b:
			var t := s / maxf(l, 0.001)
			return [p.lerp(q, t), (q - p).normalized() * float(step), lerpf(isl.pt_y[k], isl.pt_y[k + step], clampf(t, 0.0, 1.0))]
		s -= l
		k += step
	return []


func _measure(isl: Island) -> bool:
	gore = 0.0
	nose = 0.0
	for u in 260:
		var r := _on(isl, ramp, u, leaves)
		var h := _on(isl, beside, u, leaves)
		var d: Vector2 = r[0] - h[0]
		var along: Vector2 = h[1]
		# Sideways, whatever the one is ahead of the other by.
		var off := d.dot(Vector2(-along.y, along.x))
		offs.append(off)
		if gore == 0.0 and u > TAPER + 5.0 and off > BESIDE + 0.12:
			gore = u - 1.0
		if off >= NOSE and u > TAPER:
			nose = u
			break
	if nose == 0.0:
		return false
	var at := _on(isl, beside, nose, leaves)
	var side: Vector2 = Vector2(-at[1].y, at[1].x)
	var p: Vector2 = at[0] + side * (LINE + offs[-1] - RAMP_LINE) * 0.5
	tip = Vector3(p.x, at[2], p.y)
	way = at[1] * (1.0 if leaves else -1.0)
	return true


## How far apart the two are, so many metres from the crossing.
func off(u: float) -> float:
	var k := clampi(int(u), 0, offs.size() - 2)
	return lerpf(offs[k], offs[k + 1], clampf(u - k, 0.0, 1.0))
