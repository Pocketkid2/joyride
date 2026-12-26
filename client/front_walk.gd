class_name FrontWalk
extends RefCounted
## The way from the front door of a house down, or up, to the street: a landing or a
## porch, stairs as far as the door is above the ground, and slabs laid on the ground,
## with a step here and there where that is steep.
##
## It follows from the house and the ground alone. The world is built with it, so that a
## house stands only where it has such a way and nothing else is put on it, and the
## client draws it. Everything is measured in the house's own directions: x along the
## front, the street towards -z.

enum { PLATE, TREAD, SLAB } ## a landing, a step, and what is laid on the ground

## In the `look` of a house: which way a flight along its front goes, and how many times
## three steps it has. None, and the stairs go straight on to the street.
const TURN := 1 << 27
const FLIGHT := 28

const GAITS: Array[Vector2] = [Vector2(0.17, 0.3), Vector2(0.185, 0.27), Vector2(0.2, 0.25)] ## how high a step is, how deep
const FURTHEST := 48.0 ## metres to the street
const WIDE := 1.1 ## of a flight along the front
const LAID := 0.035 ## how far a slab looks out of the ground

## Sides, for railings.
const LEFT := 1 ## -x
const RIGHT := 2
const AHEAD := 4 ## towards the street
const BEHIND := 8

## One for each: what it is, x0, z0, x1, z1, and then for a landing or a step how high it
## is, how high the lowest ground under it, and at which sides it could have a railing.
## A slab has the heights of its four corners: at z1 left and right, at z0 left and right.
var parts: Array[PackedFloat32Array] = []
var legs: Array[Rect2] = [] ## what has to be free for it

var _isl: Island
var _at := Vector2.ZERO
var _ax := Vector2.ZERO
var _end := INF ## z where the pavement begins, on the way straight to it
var _drawn := {} ## the squares of ground that were asked for, see _low_high
var _edges := {} ## how far the road is, by how far to the side one is


## The one that house or trailer `o` has. Null for what has none.
static func of(isl: Island, o: int) -> FrontWalk:
	var look := isl.ob_look[o]
	return build(isl, o, 1.0 if look & TURN else -1.0, look >> FLIGHT & 7)


## As steep as it must be, and no steeper. Null if it cannot be done that way.
static func build(isl: Island, o: int, way: float, threes: int) -> FrontWalk:
	for gait in GAITS:
		var w := before(isl, o)
		var done := false
		if isl.ob_kind[o] == Island.OB_TRAILER:
			done = w._from_trailer(o, gait)
		elif isl.ob_look[o] & 15 == HouseKit.STILTS:
			done = w._from_deck(o, way, gait)
		else:
			done = w._from_door(o, way, threes, gait)
		if done:
			return w
	return null


## One without a way so far, for whoever only wants to lay something before box `o`.
static func before(isl: Island, o: int) -> FrontWalk:
	var w := FrontWalk.new()
	w._isl = isl
	w._at = Vector2(isl.ob_x[o], isl.ob_z[o])
	w._ax = Vector2(isl.ob_c[o], isl.ob_s[o])
	return w


## From a house's own directions to the island's.
func place(x: float, z: float) -> Vector2:
	return Vector2(_at.x + x * _ax.x - z * _ax.y, _at.y + x * _ax.y + z * _ax.x)


# ------------------------------------------------------------ where it begins

func _from_door(o: int, way: float, threes: int, gait: Vector2) -> bool:
	var hz := _isl.ob_hz[o]
	var look := _isl.ob_look[o]
	var y := HouseKit.floor_at(_isl, o).x
	var front := HouseKit.front_of(look & 15, _isl.ob_hx[o], look >> 16 & 255)
	var x := front.x
	var half := front.w
	var z := -hz - front.y
	var out := x # where a flight along the front leaves
	if front.z > 0.0: # a landing before the door
		var sides := LEFT | RIGHT if threes == 0 else (AHEAD | (LEFT if way > 0.0 else RIGHT))
		if not _plate(x - front.z, z, x + front.z, -hz, y - 0.02, sides):
			return false
		y -= 0.02
		out += way * front.z
	elif threes > 0: # one before the porch
		if not _plate(x - 0.75, z - WIDE, x + 0.75, z, y, AHEAD | (LEFT if way > 0.0 else RIGHT)):
			return false
		z -= WIDE
		out += way * 0.75
	if threes == 0:
		return _down(x, z, y, half, gait)
	var from := out
	for m in threes * 3:
		y -= gait.x
		if not _tread(minf(out, out + way * gait.y), z, maxf(out, out + way * gait.y), z + WIDE, y, AHEAD):
			return false
		out += way * gait.y
	y -= gait.x
	if not _plate(minf(out, out + way * WIDE), z, maxf(out, out + way * WIDE), z + WIDE, y, RIGHT if way > 0.0 else LEFT):
		return false
	legs.append(Rect2(minf(from, out + way * WIDE), z, absf(out + way * WIDE - from), WIDE))
	return _down(out + way * WIDE * 0.5, z, y, WIDE * 0.5, gait)


## From the deck of a house on stilts: down beside it, and back past the stairs.
func _from_deck(o: int, way: float, gait: Vector2) -> bool:
	var hx := _isl.ob_hx[o]
	var hz := _isl.ob_hz[o]
	var tall := HouseKit.floor_at(_isl, o)
	var y := tall.x + (tall.y if tall.z > 1.0 else 0.0)
	var z := -hz - HouseKit.DECK
	var outer := RIGHT if way > 0.0 else LEFT
	if not _plate(minf(way * hx, way * (hx + WIDE)), z, maxf(way * hx, way * (hx + WIDE)), z + WIDE, y, AHEAD | outer):
		return false
	z += WIDE
	var x0 := minf(way * hx, way * (hx + WIDE))
	for m in 40:
		var a := row(x0 + WIDE * 0.5, z, WIDE * 0.5)
		var b := row(x0 + WIDE * 0.5, z + gait.y, WIDE * 0.5)
		if y - _most(a, b) <= gait.x + 0.05:
			break
		if m == 39:
			return false
		y -= gait.x
		if not _tread(x0, z, x0 + WIDE, z + gait.y, y, outer):
			return false
		z += gait.y
	var broad := WIDE * 2.0 + 0.15
	x0 = minf(way * hx, way * (hx + broad))
	var ground := _most(row(x0 + broad * 0.5, z, broad * 0.5), row(x0 + broad * 0.5, z + WIDE, broad * 0.5)) + 0.02
	if ground > y + gait.x * 1.25 or not _plate(x0, z, x0 + broad, z + WIDE, ground, 0):
		return false
	legs.append(Rect2(x0, -hz - HouseKit.DECK, broad, z + WIDE + hz + HouseKit.DECK))
	return _down(way * (hx + broad - WIDE * 0.5), z, ground, WIDE * 0.5, gait)


## Trailers have their door in the side.
func _from_trailer(o: int, gait: Vector2) -> bool:
	var hx := _isl.ob_hx[o]
	var way := 1.0 if _isl.ob_look[o] >> 16 & 2 else -1.0
	var z := -_isl.ob_hz[o] * 0.3
	if not _plate(minf(way * hx, way * (hx + 0.95)), z - 0.5, maxf(way * hx, way * (hx + 0.95)), z + 0.5, HouseKit.trailer_floor(_isl, o) - 0.03, 0):
		return false
	legs.append(Rect2(minf(way * hx, way * (hx + 0.95)), z - 0.5, 0.95, 1.0))
	return _down(way * (hx + 0.5), z - 0.5, HouseKit.trailer_floor(_isl, o) - 0.03, 0.43, gait)


# ------------------------------------------------------------ and on to the street

## Straight on from there. False if it would have to end in the air, or be a ladder.
func _down(x: float, z: float, y: float, half: float, gait: Vector2) -> bool:
	var far := reach(x, z)
	if far < 0.0:
		return false
	legs.append(Rect2(x - half, z - far, half * 2.0, far))
	var s := 0.0
	var here := row(x, z, half)
	while s < far - 0.03:
		var t := minf(gait.y, far - s)
		var next := row(x, z - s - t, half)
		if y - _most(here, next) > gait.x + 0.05: # still above the ground
			y -= gait.x
			_step(x, z - s, t, half, y)
			s += t
			here = next
			continue
		var long := minf(1.2, far - s)
		if far - s - long < 0.4:
			long = far - s
		var end := row(x, z - s - long, half)
		var slope := (end.y - here.y) / long
		var level := absf(slope) < 0.13 and maxf(absf(here.x - here.z), absf(end.x - end.z)) < half * 0.28
		if level: # and nothing looks out of it on the way
			for m in 3:
				var over := row(x, z - s - long * (m + 1) * 0.25, half) - here.lerp(end, (m + 1) * 0.25)
				level = level and maxf(maxf(over.x, over.y), over.z) < LAID - 0.02 and over.y > -0.1
		if level and maxf(absf(here.x + LAID - y), absf(here.z + LAID - y)) < gait.x + 0.06:
			parts.append(PackedFloat32Array([SLAB, x - half, z - s - long, x + half, z - s, here.x + LAID, here.z + LAID, end.x + LAID, end.z + LAID]))
			y = end.y + LAID
			s += long
			here = end
			continue
		# Steps along the ground, the closer together the steeper it is.
		t = minf(clampf(0.15 / maxf(absf(slope), 0.01), gait.y, 1.0), far - s)
		next = row(x, z - s - t, half)
		var up := maxf(_most(here, next), _most(here, row(x, z - s - t * 0.5, half))) + 0.03
		if up > y + gait.x * 1.25:
			return false
		y = maxf(up, y - gait.x)
		_step(x, z - s, t, half, y)
		s += t
		here = next
	_end = INF
	var end := place(x, z - far - 0.05)
	if absf(_isl.ground(end.x, end.y, y + 1.0).x - y) > 0.33: # below the side of a bridge
		return false
	return absf(y - here.y) < 0.24


func _step(x: float, z: float, deep: float, half: float, y: float) -> void:
	parts.append(PackedFloat32Array([TREAD, x - half, z - deep, x + half, z, y, minf(_least(x, z, half), _least(x, z - deep, half)), LEFT | RIGHT]))


## False if the ground looks out of it.
func _tread(x0: float, z0: float, x1: float, z1: float, y: float, sides: int, kind := TREAD) -> bool:
	var x := (x0 + x1) * 0.5
	var half := (x1 - x0) * 0.5
	parts.append(PackedFloat32Array([kind, x0, z0, x1, z1, y, minf(_least(x, z0, half), _least(x, z1, half)), sides]))
	return _most(row(x, z0, half), row(x, z1, half)) < y + 0.01


func _plate(x0: float, z0: float, x1: float, z1: float, y: float, sides: int) -> bool:
	return _tread(x0, z0, x1, z1, y, sides, PLATE)


# ------------------------------------------------------------ the ground

## How high the ground is on the left, in the middle and on the right: what one walks on,
## or what one sees if that is higher.
func row(x: float, z: float, half: float) -> Vector3:
	return Vector3(_low_high(x - half, z).y, _low_high(x, z).y, _low_high(x + half, z).y)


## Something wide laid on the ground, from `z` on for `far` metres: how high it is at five
## points across, for each of `n` + 1 rows. Nowhere does the ground look out of it, unless
## it is only seen from afar: then there are just the edges and the middle.
func sheet(half: float, z: float, far: float, n: int, afar := false) -> PackedFloat32Array:
	var y := PackedFloat32Array()
	for m in n + 1:
		for c in 5:
			y.append(0.0 if afar and c % 2 == 1 else _low_high(half * (c - 2) * 0.5, z - far * m / n).y + LAID)
	if afar:
		return y
	var up := PackedFloat32Array()
	up.resize(y.size())
	for m in n:
		for c in 4:
			var q := m * 5 + c
			var bent := false # else the ground is flat here, and lies as its corners do
			for p: int in [q, q + 1, q + 5, q + 6]:
				bent = bent or p % 5 in [1, 2, 3] and absf(y[p - 1] + y[p + 1] - y[p] * 2.0) > 0.03 \
					or p >= 5 and p < n * 5 and absf(y[p - 5] + y[p + 5] - y[p] * 2.0) > 0.03
			if not bent:
				continue
			var over := 0.0
			for s: Vector2 in [Vector2(0.5, 0.5), Vector2(0.5, 0), Vector2(0, 0.5), Vector2(0.5, 1), Vector2(1, 0.5)]:
				var g := _low_high(half * (c + s.x - 2.0) * 0.5, z - far * (m + s.y) / n).y
				over = maxf(over, g + LAID - lerpf(lerpf(y[q], y[q + 1], s.x), lerpf(y[q + 5], y[q + 6], s.x), s.y))
			for p: int in [q, q + 1, q + 5, q + 6]:
				up[p] = maxf(up[p], over)
	for p in y.size():
		y[p] += up[p]
	return y


func _least(x: float, z: float, half: float) -> float:
	return minf(_low_high(x - half, z).x, _low_high(x + half, z).x)


## The ground is drawn in flat pieces, see TileBuilder: 4 m wide near a road, 8 m in the
## open. Beside a road, where the land bends to come level with it, these can lie a good
## deal above or below what one walks on.
func _low_high(x: float, z: float) -> Vector2:
	var p := place(x, z)
	var y := _isl.ground(p.x, p.y, -1e9).x
	var c := clampi(int((p.y + Island.HALF) / Island.STEP), 0, Island.M - 1) * Island.M + clampi(int((p.x + Island.HALF) / Island.STEP), 0, Island.M - 1)
	var g := 4.0 if _isl._first[c] != _isl._first[c + 1] or _isl._fine_of[c] >= 0 else 8.0
	var i := floorf((p.x + Island.HALF) / g)
	var j := floorf((p.y + Island.HALF) / g)
	var gx := i * g - Island.HALF
	var gz := j * g - Island.HALF
	var key := Vector3(i, j, g)
	if not _drawn.has(key):
		var on_road := g == 4.0 and minf(minf(_isl.road_room(gx, gz), _isl.road_room(gx + g, gz)), minf(_isl.road_room(gx, gz + g), _isl.road_room(gx + g, gz + g))) < 0.0
		_drawn[key] = Vector4(INF, 0, 0, 0) if on_road else Vector4(_isl.ground(gx, gz, -1e9).x, _isl.ground(gx + g, gz, -1e9).x, _isl.ground(gx, gz + g, -1e9).x, _isl.ground(gx + g, gz + g, -1e9).x)
	var h: Vector4 = _drawn[key]
	var seen := y
	if h.x != INF:
		var u := (p.x - gx) / g
		var v := (p.y - gz) / g
		if absf(h.x - h.w) < absf(h.z - h.y): # split from the first corner to the last
			seen = h.x + (h.y - h.x) * u + (h.w - h.y) * v if u > v else h.x + (h.w - h.z) * u + (h.z - h.x) * v
		else:
			seen = h.x + (h.y - h.x) * u + (h.z - h.x) * v if u + v < 1.0 else h.w + (h.z - h.w) * (1.0 - u) + (h.y - h.w) * (1.0 - v)
	elif _end != INF and z > _edge(x): # cut along the edge of the road: straight on to there
		var way := Vector2(-_ax.y, _ax.x)
		var out := minf((gx + (g if way.x > 0.0 else 0.0) - p.x) / way.x if absf(way.x) > 0.001 else INF, (gz + (g if way.y > 0.0 else 0.0) - p.y) / way.y if absf(way.y) > 0.001 else INF)
		var from := p + way * out
		var to := place(x, _edge(x))
		var a := _isl.ground(from.x, from.y, -1e9).x
		var b := _isl.ground(to.x, to.y, -1e9).x
		var t := out / maxf(out + z - _edge(x), 0.01)
		seen = lerpf(a, b, t) + minf(absf(a - b), 1.5) * 0.4 * t * (1.0 - t) # and a little to spare where it is steep
	return Vector2(minf(y, seen), maxf(y, seen))


## Where the road begins straight ahead of `x`: at a slant that is not where it does in
## the middle of the way.
func _edge(x: float) -> float:
	if _edges.has(x):
		return _edges[x]
	var z := _end + 4.0
	while z > _end - 4.0:
		var p := place(x, z)
		var room := _isl.road_room(p.x, p.y)
		if room < 0.05:
			break
		z -= maxf(room - 0.03, 0.04)
	_edges[x] = z
	return z


static func _most(a: Vector3, b: Vector3) -> float:
	return maxf(maxf(maxf(a.x, a.y), a.z), maxf(maxf(b.x, b.y), b.z))


## Metres straight on to the edge of the pavement, or of a road without one. Less than 0
## if there is none.
func reach(x: float, z: float) -> float:
	var s := 0.0
	while s < FURTHEST:
		var p := place(x, z - s)
		var room := _isl.road_room(p.x, p.y)
		if room < 0.05:
			_end = z - s
			_edges.clear()
			return s
		s += maxf(room - 0.03, 0.04)
	return -1.0
