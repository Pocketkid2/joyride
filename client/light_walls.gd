class_name LightWalls
extends RefCounted
## Where houses stand in the way of headlights. For each car there is a row of a small
## picture: how far its light gets, in so many directions from left to right. The shaders
## look it up, see walls.gdshaderinc.
##
## A row is right for the place the car was at when it was worked out, and is looked up
## from there. So the shadow of a corner stays where it belongs however old the row is,
## and all of this can be done beside the game, by whichever core has nothing to do.

const ROWS := 64 ## as many cars at once
const RAYS := 32 ## as in walls.gdshaderinc, both
const SPREAD := 0.66
const LONG := CarLights.LONG
const STRIDE := 6.0 ## metres a car goes before the houses round it are looked up anew

## One car's.
class Row:
	var row := 0
	var at := Vector3.ZERO ## where its lamps are
	var low := 0.0 ## how high the road under them is
	var way := Vector2(0.0, -1.0) ## and which way they point
	var from := Vector4(0.0, 0.0, 0.0, -1.0) ## the same two, on the ground, for what is in the picture
	var ready := false ## something is
	var near := PackedInt32Array() ## the houses that could be in the way
	var near_at := Vector3.INF
	var bends := Vector3.ZERO ## how much higher the road is at each of CarLights.ROWS

var tex: ImageTexture
var _free: Array[int] = []
var _busy: Array[Row] = [] ## those that are being worked out
var _task := -1
var _draft := PackedFloat32Array() ## belongs to the task while that runs


func _init() -> void:
	for k in ROWS:
		_free.append(ROWS - 1 - k)
	_draft.resize(ROWS * RAYS)
	_draft.fill(0.001)
	tex = ImageTexture.create_from_image(Image.create_from_data(RAYS, ROWS, false, Image.FORMAT_RF, _draft.to_byte_array()))


## A row for a car, or null if there is none left.
func take() -> Row:
	if _free.is_empty():
		return null
	var r := Row.new()
	r.row = _free.pop_back()
	return r


func give_back(r: Row) -> void:
	_free.append(r.row)


func idle() -> bool:
	return _task < 0


## Every frame: takes over what has been worked out in the meantime.
func fetch() -> void:
	if _task < 0 or not WorkerThreadPool.is_task_completed(_task):
		return
	WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	tex.update(Image.create_from_data(RAYS, ROWS, false, Image.FORMAT_RF, _draft.to_byte_array()))
	for r in _busy:
		r.from = Vector4(r.at.x, r.at.z, r.way.x, r.way.y)
		r.ready = true


## Work these out next, for where their cars are now.
func work_out(rows: Array[Row]) -> void:
	_busy = rows
	_task = WorkerThreadPool.add_task(_all, true, "headlights")


## Before the island goes.
func finish() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


func _all() -> void:
	var plan := Island.get_it()
	for r in _busy:
		if r.near_at.distance_squared_to(r.at) > STRIDE * STRIDE:
			r.near = near(plan, r.at)
			r.near_at = r.at
		trace(plan, r.near, r.at, r.way, _draft, r.row * RAYS)
		for n in 3:
			var far := CarLights.ROWS[n]
			var up := plan.ground(r.at.x + r.way.x * far, r.at.z + r.way.y * far, r.low + 1.5 + far * 0.12).x - r.low
			r.bends[n] = clampf(up, -far * 0.35, far * 0.35)


## The houses that light from here could fall on.
static func near(plan: Island, at: Vector3) -> PackedInt32Array:
	var out := PackedInt32Array()
	var far := LONG + STRIDE
	var i0 := clampi(int((at.x - far + Island.HALF) / Island.CELL), 0, Island.CELLS - 1)
	var i1 := clampi(int((at.x + far + Island.HALF) / Island.CELL), 0, Island.CELLS - 1)
	var j0 := clampi(int((at.z - far + Island.HALF) / Island.CELL), 0, Island.CELLS - 1)
	var j1 := clampi(int((at.z + far + Island.HALF) / Island.CELL), 0, Island.CELLS - 1)
	for j in range(j0, j1 + 1):
		for i in range(i0, i1 + 1):
			for o in plan.cells[j * Island.CELLS + i]:
				if plan.ob_kind[o] < Island.OB_RAIL and plan.ob_y1[o] > at.y + 1.5 and plan.ob_y0[o] < at.y and plan.ob_hx[o] > 1.5 and plan.ob_hz[o] > 1.5 and not out.has(o):
					out.append(o)
	return out


## Writes into `out`, from `first` on, 1 divided by how far ahead the first wall is, for
## each direction. Along a wall that changes evenly from one direction to the next, so
## that what lies between two of them is right as well.
static func trace(plan: Island, houses: PackedInt32Array, at: Vector3, way: Vector2, out: PackedFloat32Array, first: int) -> void:
	for k in RAYS:
		out[first + k] = 0.001
	for o in houses:
		var c := plan.ob_c[o]
		var s := plan.ob_s[o]
		var hx := plan.ob_hx[o]
		var hz := plan.ob_hz[o]
		var dx := at.x - plan.ob_x[o]
		var dz := at.z - plan.ob_z[o]
		# Out of reach, or behind.
		var past := dx * way.x + dz * way.y
		if past > hx + hz or -past > LONG + hx + hz or absf(dz * way.x - dx * way.y) > -past * SPREAD + (hx + hz) * 1.7:
			continue
		# The lamps as the house sees them, ahead (u) and to the right (v).
		var px := dx * c + dz * s
		var pz := dz * c - dx * s
		var ux := way.x * c + way.y * s
		var uz := way.y * c - way.x * s
		if absf(px) > hx:
			_wall(px, pz, ux, uz, hx if px > 0.0 else -hx, hz, 1.0, out, first)
		if absf(pz) > hz:
			_wall(pz, px, uz, ux, hz if pz > 0.0 else -hz, hx, -1.0, out, first)


## One side of a house: a wall at `wall` across the first axis, `half` to either side along
## the second. The lamps are at (p, q) and point along (u, w); `hand` says whether right is
## right in this order of the axes.
static func _wall(p: float, q: float, u: float, w: float, wall: float, half: float, hand: float, out: PackedFloat32Array, first: int) -> void:
	# To the right of (u, w) is (-w, u), or the other way round.
	var vp := -w * hand
	var vq := u * hand
	var off := wall - p
	# Both its ends, ahead and to the right.
	var a0 := off * u + (-half - q) * w
	var b0 := off * vp + (-half - q) * vq
	var a1 := off * u + (half - q) * w
	var b1 := off * vp + (half - q) * vq
	if a0 < 0.05 and a1 < 0.05:
		return
	if a0 < 0.05:
		b0 = lerpf(b0, b1, (0.05 - a0) / (a1 - a0))
		a0 = 0.05
	elif a1 < 0.05:
		b1 = lerpf(b1, b0, (0.05 - a1) / (a0 - a1))
		a1 = 0.05
	var t0 := b0 / a0
	var t1 := b1 / a1
	if t0 > t1:
		var t := t0
		t0 = t1
		t1 = t
	var k0 := maxi(ceili((t0 / SPREAD * 0.5 + 0.5) * RAYS - 0.5), 0)
	var k1 := mini(floori((t1 / SPREAD * 0.5 + 0.5) * RAYS - 0.5), RAYS - 1)
	if k0 > k1:
		return
	var each := SPREAD * 2.0 / RAYS * vp / off
	var near_ := (u + ((k0 + 0.5) / RAYS * 2.0 - 1.0) * SPREAD * vp) / off
	for k in range(first + k0, first + k1 + 1):
		if near_ > out[k]:
			out[k] = near_
		near_ += each
