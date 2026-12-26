class_name CityPlan
extends RefCounted
## The whole city, worked out from one number.
##
## Client and server build the same plan from the same seed, so no map is ever
## sent and none has to be drawn by hand. The simulation asks the plan directly:
## how high is the ground here, what is it made of, what is in the way. That needs
## no physics engine, so a server can keep players at opposite ends of the city
## without loading anything, and a client can replay any tick.
##
## The streets are a grid in "city space" (u to the east, v to the south). A
## gentle warp bends that grid into the curved streets one sees in the world.

enum { ROAD, PAVING, LOT, GRASS, WATER }
enum { TOWERS, ROWS, HOUSES, DOCKS, PARK, CANAL }
enum { OB_TOWER, OB_ROW, OB_HOUSE, OB_SHED, OB_BOX, OB_TREE, OB_RAIL, OB_LEG }

const LIMIT := 1000.0 ## nobody gets further out than this
const LINES := 17 ## streets each way
const SPAN := 800.0 ## the grid goes from -SPAN to SPAN
const CANAL_COL := 6
const WALK := 3.5 ## width of a pavement
const QUAY := 11.0 ## and of the quays along the sea
const STREET := 5.6 ## half the width of a street: a lane each way and parked cars
const AVENUE := 8.5 ## half of an avenue: two lanes each way
const KERB := 0.14
const WATER_Y := -1.4
const BED_Y := -5.0

const H_STEP := 8.0 ## ground heights are kept this far apart
const H_SIZE := 257
const H_HALF := 1024.0
const CELL := 32.0 ## obstacles are looked up in squares of this size
const CELLS := 64

const BEND_A := 26.0
const BEND_B := 22.0
const BEND_KA := TAU / 760.0
const BEND_KB := TAU / 680.0

var city_seed := 1
var lu := PackedFloat64Array() ## where the streets that run north to south are
var lv := PackedFloat64Array() ## and those that run west to east
var hu := PackedFloat64Array() ## half their widths
var hv := PackedFloat64Array()
var seg_u := PackedByteArray() ## [i * LINES + j]: street i goes on from crossing j to j + 1
var seg_v := PackedByteArray() ## [i * LINES + j]: street j goes on from crossing i to i + 1
var district := PackedByteArray() ## [i * LINES + j] for the block south-east of crossing (i, j)

# Everything solid is an upright box, turned about its middle.
var ob_kind := PackedByteArray()
var ob_x := PackedFloat32Array()
var ob_z := PackedFloat32Array()
var ob_hx := PackedFloat32Array()
var ob_hz := PackedFloat32Array()
var ob_c := PackedFloat32Array()
var ob_s := PackedFloat32Array()
var ob_y0 := PackedFloat32Array()
var ob_y1 := PackedFloat32Array()
var ob_look := PackedInt32Array() ## colour and style for whoever draws it
var cells: Array[PackedInt32Array] = []

## What only has to be drawn, by chunk (see chunk_of).
var chunk_obs: Array[PackedInt32Array] = []
var chunk_lamps: Array[PackedVector3Array] = [] ## foot of the lamp; which way it leans is lamp_dir
var chunk_lamp_dirs: Array[PackedVector2Array] = []

# Places that matter to the rules.
var shops := PackedVector3Array()
var clinics := PackedVector3Array()
var stations := PackedVector3Array()
var spots := PackedVector3Array() ## where cargo is left and wanted
var quay_spots := PackedVector3Array() ## where the tide brings it
var cranes := PackedVector3Array()
var crane_yaws := PackedFloat32Array()
var lighthouse := Vector3.ZERO
var park_pos := PackedVector3Array() ## parked cars
var park_yaw := PackedFloat32Array()

var _pa := 0.0
var _pb := 0.0
var _col := PackedInt32Array()
var _row := PackedInt32Array()
var _h := PackedFloat32Array()
var _rng := RandomNumberGenerator.new()


func _init(p_seed := 1) -> void:
	city_seed = p_seed
	_rng.seed = 1994158166 + p_seed
	_pa = _rng.randf() * TAU
	_pb = _rng.randf() * TAU
	_lay_streets()
	_shape_ground()
	for i in CELLS * CELLS:
		cells.append(PackedInt32Array())
	for i in (LINES + 1) * (LINES + 1):
		chunk_obs.append(PackedInt32Array())
		chunk_lamps.append(PackedVector3Array())
		chunk_lamp_dirs.append(PackedVector2Array())
	for i in LINES - 1:
		for j in LINES - 1:
			_fill_block(i, j)
	_dress_streets()
	_dress_harbour()
	_choose_places()


## Two plans with the same number are the same plan. Client and server compare it.
func fingerprint() -> int:
	return hash([ob_x, ob_z, ob_y1, _h, seg_u, seg_v, shops, spots]) & 0xFFFFFFFF


# ------------------------------------------------------------ city space

func to_city(x: float, z: float) -> Vector2:
	return Vector2(x + BEND_A * sin(z * BEND_KA + _pa), z + BEND_B * sin(x * BEND_KB + _pb))


func to_world(u: float, v: float) -> Vector2:
	var x := u
	var z := v
	for k in 7: # every round is 20 times closer
		x = u - BEND_A * sin(z * BEND_KA + _pa)
		z = v - BEND_B * sin(x * BEND_KB + _pb)
	return Vector2(x, z)


## A point on the ground, from city space.
func at(u: float, v: float) -> Vector3:
	var p := to_world(u, v)
	return Vector3(p.x, ground(p.x, p.y).x, p.y)


## Which way a street runs here, as a unit vector in the world: 0 for one going
## south, 1 for one going east.
func along(u: float, v: float, axis: int) -> Vector2:
	var d := Vector2(0, 1) if axis == 0 else Vector2(1, 0)
	return (to_world(u + d.x, v + d.y) - to_world(u - d.x, v - d.y)).normalized()


func has_u(i: int, j: int) -> bool:
	return i >= 0 and i < LINES and j >= 0 and j < LINES - 1 and seg_u[i * LINES + j] == 1


func has_v(i: int, j: int) -> bool:
	return i >= 0 and i < LINES - 1 and j >= 0 and j < LINES and seg_v[i * LINES + j] == 1


func column(u: float) -> int:
	return _col[clampi(int(u + 1200.0), 0, 2399)]


func row(v: float) -> int:
	return _row[clampi(int(v + 1200.0), 0, 2399)]


func chunk_of(i: int, j: int) -> int:
	return (i + 1) * (LINES + 1) + j + 1


## What the ground is made of at a point of city space.
func kind_uv(u: float, v: float) -> int:
	var i := column(u)
	var j := row(v)
	# How far outside the edge of the road on each side of here one is.
	var w := u - lu[i] - hu[i] if i >= 0 else 1e9
	var e := lu[i + 1] - u - hu[i + 1] if i < LINES - 1 else 1e9
	var n := v - lv[j] - hv[j] if j >= 0 else 1e9
	var s := lv[j + 1] - v - hv[j + 1] if j < LINES - 1 else 1e9
	var we := minf(w, e)
	var ns := minf(n, s)
	if we < 0.0 and ns < 0.0:
		return ROAD
	if w < WALK and has_u(i, j) or e < WALK and has_u(i + 1, j):
		if we < 0.0:
			return ROAD
		if ns >= 0.0 or not (n < 0.0 and has_v(i, j) or s < 0.0 and has_v(i, j + 1)):
			return PAVING
	if n < WALK and has_v(i, j) or s < WALK and has_v(i, j + 1):
		return ROAD if ns < 0.0 else PAVING
	if we < WALK and ns < WALK:
		return PAVING
	if i < 0:
		return PAVING if e < QUAY else WATER
	if j >= LINES - 1:
		return PAVING if n < QUAY else WATER
	if j < 0 or i >= LINES - 1:
		return GRASS
	var d := district[i * LINES + j]
	if d == CANAL:
		return WATER
	return GRASS if d == HOUSES or d == PARK else LOT


# ------------------------------------------------------------ the ground

## The lie of the land, without kerbs or water.
func base_y(x: float, z: float) -> float:
	var gx := clampf((x + H_HALF) / H_STEP, 0.0, H_SIZE - 1.001)
	var gz := clampf((z + H_HALF) / H_STEP, 0.0, H_SIZE - 1.001)
	var ix := int(gx)
	var iz := int(gz)
	var fx := gx - ix
	var k := iz * H_SIZE + ix
	return lerpf(lerpf(_h[k], _h[k + 1], fx), lerpf(_h[k + H_SIZE], _h[k + H_SIZE + 1], fx), gz - iz)


## x is how high the ground is, y what it is made of.
func ground(x: float, z: float) -> Vector2:
	var c := to_city(x, z)
	var kind := kind_uv(c.x, c.y)
	if kind == WATER:
		return Vector2(BED_Y, kind)
	return Vector2(base_y(x, z) + (0.0 if kind == ROAD else KERB), kind)


func _shape_ground() -> void:
	_h.resize(H_SIZE * H_SIZE)
	for iz in H_SIZE:
		for ix in H_SIZE:
			var x := ix * H_STEP - H_HALF
			var z := iz * H_STEP - H_HALF
			var c := to_city(x, z)
			var canal := maxf(maxf(lu[CANAL_COL] - c.x, c.x - lu[CANAL_COL + 1]), 0.0)
			var rise := smoothstep(30.0, 380.0, canal) * smoothstep(40.0, 520.0, lv[LINES - 1] - c.y) * smoothstep(20.0, 260.0, c.x - lu[0])
			var h := 25.0 * rise * (0.7 + 0.3 * sin(x / 170.0 + _pa) * cos(z / 210.0 + _pb))
			var out := maxf(c.x - lu[LINES - 1], lv[0] - c.y) - 22.0
			h += 60.0 * smoothstep(0.0, 210.0, out) * (0.8 + 0.2 * sin(x / 61.0) * sin(z / 47.0))
			_h[iz * H_SIZE + ix] = roundf(h * 256.0) / 256.0


# ------------------------------------------------------------ what is in the way

## Move an upright cylinder out of everything solid between two heights.
func push_out(x: float, z: float, r: float, y_lo: float, y_hi: float) -> Vector2:
	x = clampf(x, -LIMIT, LIMIT)
	z = clampf(z, -LIMIT, LIMIT)
	var x1 := int((x + r + H_HALF) / CELL)
	var z1 := int((z + r + H_HALF) / CELL)
	for cz in range(int((z - r + H_HALF) / CELL), z1 + 1):
		for cx in range(int((x - r + H_HALF) / CELL), x1 + 1):
			for o in cells[cz * CELLS + cx]:
				if ob_y1[o] <= y_lo or ob_y0[o] >= y_hi:
					continue
				var dx := x - ob_x[o]
				var dz := z - ob_z[o]
				var c := ob_c[o]
				var s := ob_s[o]
				var lx := dx * c + dz * s
				var lz := dz * c - dx * s
				var hx := ob_hx[o]
				var hz := ob_hz[o]
				if absf(lx) >= hx + r or absf(lz) >= hz + r:
					continue
				var qx := clampf(lx, -hx, hx)
				var qz := clampf(lz, -hz, hz)
				var ox := lx - qx
				var oz := lz - qz
				var d2 := ox * ox + oz * oz
				if d2 > 0.0:
					if d2 >= r * r:
						continue
					var k := r / sqrt(d2)
					lx = qx + ox * k
					lz = qz + oz * k
				elif hx - absf(lx) < hz - absf(lz):
					lx = (hx + r) * (1.0 if lx >= 0.0 else -1.0)
				else:
					lz = (hz + r) * (1.0 if lz >= 0.0 else -1.0)
				x = ob_x[o] + lx * c - lz * s
				z = ob_z[o] + lx * s + lz * c
	return Vector2(x, z)


## The highest top of anything solid under a circle, no higher than `below`.
func top_under(x: float, z: float, r: float, below: float) -> float:
	var best := -1e9
	for o in cells[clampi(int((z + H_HALF) / CELL), 0, CELLS - 1) * CELLS + clampi(int((x + H_HALF) / CELL), 0, CELLS - 1)]:
		var top := ob_y1[o]
		if top <= best or top > below:
			continue
		var dx := x - ob_x[o]
		var dz := z - ob_z[o]
		if absf(dx * ob_c[o] + dz * ob_s[o]) < ob_hx[o] + r and absf(dz * ob_c[o] - dx * ob_s[o]) < ob_hz[o] + r:
			best = top
	return best


## How far a straight line gets before it meets the ground or anything solid.
func ray(from: Vector3, dir: Vector3, reach: float) -> float:
	var best := reach
	var step := 3.0
	var t := 0.0
	while t < reach:
		var t1 := minf(t + step, reach)
		var p := from + dir * t1
		if p.y < 62.0 and p.y < ground(p.x, p.z).x:
			var lo := t
			var hi := t1
			for k in 6:
				var mid := (lo + hi) * 0.5
				p = from + dir * mid
				if p.y < ground(p.x, p.z).x:
					hi = mid
				else:
					lo = mid
			best = lo
			break
		t = t1
	# Through the squares the line crosses, one after the other.
	var cx := int((from.x + H_HALF) / CELL)
	var cz := int((from.z + H_HALF) / CELL)
	var sx := 1 if dir.x > 0.0 else -1
	var sz := 1 if dir.z > 0.0 else -1
	var ddx := CELL / absf(dir.x) if absf(dir.x) > 1e-6 else 1e9
	var ddz := CELL / absf(dir.z) if absf(dir.z) > 1e-6 else 1e9
	var tx := ((cx + (1 if sx > 0 else 0)) * CELL - H_HALF - from.x) / dir.x if absf(dir.x) > 1e-6 else 1e9
	var tz := ((cz + (1 if sz > 0 else 0)) * CELL - H_HALF - from.z) / dir.z if absf(dir.z) > 1e-6 else 1e9
	while cx >= 0 and cz >= 0 and cx < CELLS and cz < CELLS:
		for o in cells[cz * CELLS + cx]:
			var d := _ray_box(o, from, dir)
			if d < best:
				best = d
		var leaves := minf(tx, tz)
		if leaves > best:
			break
		if tx < tz:
			tx += ddx
			cx += sx
		else:
			tz += ddz
			cz += sz
	return best


func clear(a: Vector3, b: Vector3) -> bool:
	var d := a.distance_to(b)
	return d < 0.1 or ray(a, (b - a) / d, d) >= d - 0.05


func _ray_box(o: int, from: Vector3, dir: Vector3) -> float:
	var c := ob_c[o]
	var s := ob_s[o]
	var dx := from.x - ob_x[o]
	var dz := from.z - ob_z[o]
	var t0 := 0.0
	var t1 := 1e9
	for a in 3:
		var p: float
		var d: float
		var lo: float
		var hi: float
		if a == 0:
			p = dx * c + dz * s
			d = dir.x * c + dir.z * s
			hi = ob_hx[o]
			lo = -hi
		elif a == 1:
			p = dz * c - dx * s
			d = dir.z * c - dir.x * s
			hi = ob_hz[o]
			lo = -hi
		else:
			p = from.y
			d = dir.y
			lo = ob_y0[o]
			hi = ob_y1[o]
		if absf(d) < 1e-9:
			if p < lo or p > hi:
				return 1e9
			continue
		var a0 := (lo - p) / d
		var a1 := (hi - p) / d
		t0 = maxf(t0, minf(a0, a1))
		t1 = minf(t1, maxf(a0, a1))
		if t0 > t1:
			return 1e9
	return t0 if t0 > 0.0 else 1e9 # what one is inside of does not count


# ------------------------------------------------------------ building it

func _lay_streets() -> void:
	for pass_no in 2:
		var gaps := PackedFloat64Array()
		var total := 0.0
		for i in LINES - 1:
			var g := _rng.randf_range(84.0, 122.0)
			gaps.append(g)
			total += g
		var line := PackedFloat64Array([-SPAN])
		var half := PackedFloat64Array()
		for i in LINES - 1:
			line.append(roundf(line[i] + gaps[i] * SPAN * 2.0 / total))
		line[LINES - 1] = SPAN
		for i in LINES:
			half.append(AVENUE if i % 4 == 2 or i == LINES - 1 else STREET)
		if pass_no == 0:
			lu = line
			hu = half
		else:
			lv = line
			hv = half
	for k in 2400:
		_col.append(_count(lu, k - 1200) - 1)
		_row.append(_count(lv, k - 1200) - 1)

	seg_u.resize(LINES * LINES)
	seg_v.resize(LINES * LINES)
	district.resize(LINES * LINES)
	for i in LINES:
		for j in LINES:
			seg_u[i * LINES + j] = 1 if j < LINES - 1 else 0
			seg_v[i * LINES + j] = 1 if i < LINES - 1 else 0
	# The canal is crossed on the avenues, the edges and a few streets.
	for j in LINES:
		if hv[j] != AVENUE and j != 0 and j % 4 != 0:
			seg_v[CANAL_COL * LINES + j] = 0
	# Leave out some streets, so that blocks differ, but never make a dead end.
	for k in 90:
		var i := _rng.randi_range(1, LINES - 2)
		var j := _rng.randi_range(1, LINES - 2)
		if _rng.randf() < 0.5:
			if hu[i] == STREET and i != CANAL_COL and i != CANAL_COL + 1 and has_u(i, j) and _ways(i, j) > 2 and _ways(i, j + 1) > 2:
				seg_u[i * LINES + j] = 0
				if not _connected():
					seg_u[i * LINES + j] = 1
		elif hv[j] == STREET and i != CANAL_COL and has_v(i, j) and _ways(i, j) > 2 and _ways(i + 1, j) > 2:
			seg_v[i * LINES + j] = 0
			if not _connected():
				seg_v[i * LINES + j] = 1

	for i in LINES - 1:
		for j in LINES - 1:
			var d := ROWS
			var from_centre := Vector2(i - CANAL_COL - 2.5, (j - 9.0) * 0.8).length()
			if i == CANAL_COL:
				d = CANAL
			elif j >= LINES - 3 or i == 0:
				d = DOCKS
			elif (i == 3 or i == 4) and (j == 7 or j == 8):
				d = PARK
			elif from_centre < 2.4:
				d = TOWERS
			elif j < 5 or i > 12:
				d = HOUSES
			elif _rng.randf() < 0.06:
				d = PARK
			district[i * LINES + j] = d


static func _count(line: PackedFloat64Array, below: float) -> int:
	var n := 0
	for l in line:
		if l <= below:
			n += 1
	return n


## How many streets meet at a crossing.
func _ways(i: int, j: int) -> int:
	return int(has_u(i, j)) + int(has_u(i, j - 1)) + int(has_v(i, j)) + int(has_v(i - 1, j))


func _connected() -> bool:
	var seen := PackedByteArray()
	seen.resize(LINES * LINES)
	seen[0] = 1
	var open := PackedInt32Array([0])
	var n := 0
	while not open.is_empty():
		var k := open[open.size() - 1]
		open.remove_at(open.size() - 1)
		n += 1
		var i := k / LINES
		var j := k % LINES
		for w: Array in [[has_u(i, j), k + 1], [has_u(i, j - 1), k - 1], [has_v(i, j), k + LINES], [has_v(i - 1, j), k - LINES]]:
			if w[0] and seen[w[1]] == 0:
				seen[w[1]] = 1
				open.append(w[1])
	return n == LINES * LINES


func _add(kind: int, chunk: int, x: float, z: float, hx: float, hz: float, dir: Vector2, y0: float, y1: float, look := 0) -> int:
	var o := ob_x.size()
	ob_kind.append(kind)
	ob_x.append(x)
	ob_z.append(z)
	ob_hx.append(hx)
	ob_hz.append(hz)
	ob_c.append(dir.x)
	ob_s.append(dir.y)
	ob_y0.append(y0)
	ob_y1.append(y1)
	ob_look.append(look)
	var ex := absf(dir.x) * hx + absf(dir.y) * hz
	var ez := absf(dir.y) * hx + absf(dir.x) * hz
	for cz in range(maxi(int((z - ez + H_HALF) / CELL), 0), mini(int((z + ez + H_HALF) / CELL), CELLS - 1) + 1):
		for cx in range(maxi(int((x - ex + H_HALF) / CELL), 0), mini(int((x + ex + H_HALF) / CELL), CELLS - 1) + 1):
			cells[cz * CELLS + cx].append(o)
	chunk_obs[chunk].append(o)
	return o


## A building, given in city space. The bend in the streets may push a corner of it
## over the pavement; then it is made a little smaller until it fits.
func _build(kind: int, chunk: int, u: float, v: float, wide: float, deep: float, high: float) -> int:
	var p := to_world(u, v)
	var dir := along(u, v, 1)
	var hx := wide * 0.5
	var hz := deep * 0.5
	for k in 14:
		var fits := true
		for c: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1), Vector2(0, 1), Vector2(0, -1), Vector2(1, 0), Vector2(-1, 0)]:
			var lx := c.x * (hx + 0.4)
			var lz := c.y * (hz + 0.4)
			var q := to_city(p.x + lx * dir.x - lz * dir.y, p.y + lx * dir.y + lz * dir.x)
			var on := kind_uv(q.x, q.y)
			if on != LOT and on != GRASS:
				fits = false
				break
		if fits:
			break
		hx *= 0.93
		hz *= 0.93
	if hx < 2.0 or hz < 1.0:
		return -1
	var low := 1e9
	var top := -1e9
	for c: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		var h := base_y(p.x + c.x * hx * dir.x - c.y * hz * dir.y, p.y + c.x * hx * dir.y + c.y * hz * dir.x)
		low = minf(low, h)
		top = maxf(top, h)
	return _add(kind, chunk, p.x, p.y, hx, hz, dir, low - 0.5, top + high, _rng.randi() & 0x7FFFFFFF)


func _tree(chunk: int, u: float, v: float) -> void:
	var p := at(u, v)
	if ground(p.x, p.z).y != WATER:
		_add(OB_TREE, chunk, p.x, p.z, 0.2, 0.2, Vector2(1, 0), p.y - 0.2, p.y + _rng.randf_range(4.5, 8.0), _rng.randi() & 0x7FFFFFFF)


func _fill_block(i: int, j: int) -> void:
	var chunk := chunk_of(i, j)
	var u0 := lu[i] + hu[i] + WALK
	var u1 := lu[i + 1] - hu[i + 1] - WALK
	var v0 := lv[j] + hv[j] + WALK
	var v1 := lv[j + 1] - hv[j + 1] - WALK
	var w := u1 - u0
	var d := v1 - v0
	var um := (u0 + u1) * 0.5
	var vm := (v0 + v1) * 0.5
	match district[i * LINES + j]:
		TOWERS:
			var centre := 1.0 - Vector2(i - CANAL_COL - 2.5, (j - 9.0) * 0.8).length() / 3.2
			for a in 2:
				for b in 2:
					if _rng.randf() < 0.14:
						_tree(chunk, u0 + w * (0.25 + 0.5 * a), v0 + d * (0.25 + 0.5 * b))
						continue
					var high := _rng.randf_range(22.0, 46.0) + 95.0 * centre * _rng.randf()
					var o := _build(OB_TOWER, chunk, u0 + w * (0.25 + 0.5 * a), v0 + d * (0.25 + 0.5 * b), w * 0.5 - 7.0, d * 0.5 - 7.0, high)
					if o >= 0 and high > 55.0: # the upper part stands back
						_add(OB_TOWER, chunk, ob_x[o], ob_z[o], ob_hx[o] * 0.68, ob_hz[o] * 0.68, Vector2(ob_c[o], ob_s[o]), ob_y1[o], ob_y1[o] + high * 0.32, ob_look[o])
		ROWS:
			for side in 2:
				var v := v0 + 11.0 if side == 0 else v1 - 11.0
				var u := u0 + 2.0
				while u < u1 - 10.0:
					var wide := minf(_rng.randf_range(13.0, 23.0), u1 - 2.0 - u)
					if wide > 8.0 and _rng.randf() < 0.93:
						_build(OB_ROW, chunk, u + wide * 0.5, v, wide - 0.6, 17.0, 3.3 * _rng.randi_range(3, 7) + 1.0)
					u += wide
			for k in 4:
				_tree(chunk, _rng.randf_range(u0 + 6.0, u1 - 6.0), vm + _rng.randf_range(-3.0, 3.0))
		HOUSES:
			for side in 2:
				var v := v0 + 11.0 if side == 0 else v1 - 11.0
				var u := u0 + 9.0
				while u < u1 - 7.0:
					if _rng.randf() < 0.9:
						_build(OB_HOUSE, chunk, u, v, _rng.randf_range(9.0, 12.0), _rng.randf_range(8.0, 10.0), _rng.randf_range(4.0, 6.8))
					u += _rng.randf_range(16.0, 20.0)
			for k in 9:
				_tree(chunk, _rng.randf_range(u0 + 2.0, u1 - 2.0), vm + _rng.randf_range(-d * 0.16, d * 0.16))
		DOCKS:
			_build(OB_SHED, chunk, um - w * 0.2, v0 + 15.0, w * 0.5, 22.0, _rng.randf_range(7.0, 10.0))
			if _rng.randf() < 0.5:
				_build(OB_SHED, chunk, u1 - 13.0, vm + 4.0, 20.0, d * 0.5, _rng.randf_range(6.0, 9.0))
			var v := v0 + 34.0
			while v < v1 - 3.0:
				var u := u0 + 8.0
				while u < u1 - 28.0:
					if _rng.randf() < 0.66:
						_build(OB_BOX, chunk, u, v, 12.2, 2.44, 2.6 * _rng.randi_range(1, 3))
					u += 14.5
				v += 6.5
		PARK:
			for k in 26:
				_tree(chunk, _rng.randf_range(u0 + 2.0, u1 - 2.0), _rng.randf_range(v0 + 2.0, v1 - 2.0))


## Lamps, trees along the avenues, railings on the bridges and cars at the kerb.
func _dress_streets() -> void:
	for axis in 2:
		for i in LINES:
			for j in LINES - 1:
				# Street i of this axis, from crossing j to the next.
				if not (has_u(i, j) if axis == 0 else has_v(j, i)):
					continue
				var mid := lu[i] if axis == 0 else lv[i]
				var half := hu[i] if axis == 0 else hv[i]
				var cross := lv if axis == 0 else lu
				var cross_half := hv if axis == 0 else hu
				var from := cross[j] + cross_half[j] + 7.0
				var to := cross[j + 1] - cross_half[j + 1] - 7.0
				var chunk := chunk_of(mini(i, LINES - 2), j) if axis == 0 else chunk_of(j, mini(i, LINES - 2))
				var bridge := axis == 1 and j == CANAL_COL
				var n := 0
				var a := from + 4.0
				while a < to:
					for side: float in [-1.0, 1.0]:
						var off := mid + side * (half + 0.55)
						var u := off if axis == 0 else a
						var v := a if axis == 0 else off
						if (n % 2 == 0) == (side > 0.0):
							var inward := to_world(mid if axis == 0 else u, v if axis == 0 else mid) - to_world(u, v)
							chunk_lamps[chunk].append(at(u, v))
							chunk_lamp_dirs[chunk].append(inward.normalized())
						elif half == AVENUE and not bridge:
							_tree(chunk, u, v)
					a += 17.0
					n += 1
				if bridge:
					for side: float in [-1.0, 1.0]:
						var v := mid + side * (half + WALK - 0.2)
						var u := lu[j] + hu[j] + WALK
						while u < lu[j + 1] - hu[j + 1] - WALK - 1.0:
							var p := to_world(u + 3.0, v)
							_add(OB_RAIL, chunk, p.x, p.y, 3.05, 0.12, along(u + 3.0, v, 1), BED_Y, base_y(p.x, p.y) + 1.15)
							u += 6.0
				elif half == STREET:
					a = from + 3.0
					while a < to - 3.0:
						for side: float in [-1.0, 1.0]:
							if _rng.randf() < 0.2:
								var off := mid + side * 4.4
								var u := off if axis == 0 else a
								var v := a if axis == 0 else off
								# Traffic keeps right, and so do parked cars.
								var dir := along(u, v, axis) * ((-side) if axis == 0 else side)
								park_pos.append(at(u, v))
								park_yaw.append(atan2(-dir.x, -dir.y))
						a += 7.0


func _dress_harbour() -> void:
	var v := lv[LINES - 1] + hv[LINES - 1] + QUAY - 5.0
	for i: int in [1, 3, 8, 11, 14]:
		var u := (lu[i] + lu[i + 1]) * 0.5
		var p := at(u, v)
		var dir := along(u, v, 1)
		cranes.append(p)
		crane_yaws.append(-atan2(dir.y, dir.x))
		for c: Vector2 in [Vector2(-6, -3), Vector2(6, -3), Vector2(6, 3), Vector2(-6, 3)]:
			_add(OB_LEG, chunk_of(i, LINES - 1), p.x + c.x * dir.x - c.y * dir.y, p.z + c.x * dir.y + c.y * dir.x, 0.45, 0.45, dir, p.y - 0.5, p.y + 22.0)
	lighthouse = at(lu[0] - hu[0] - 6.0, lv[LINES - 1] + hv[LINES - 1] + 5.0)
	_add(OB_LEG, chunk_of(-1, LINES - 1), lighthouse.x, lighthouse.z, 2.2, 2.2, Vector2(1, 0), lighthouse.y - 0.5, lighthouse.y + 24.0)


## Shops, clinics and drops are places on the pavement, spread over the city.
func _choose_places() -> void:
	var pick := RandomNumberGenerator.new()
	pick.seed = city_seed * 7919 + 13
	for want: Array in [[shops, 7, 330.0], [clinics, 5, 420.0], [stations, 3, 600.0], [spots, 60, 90.0]]:
		var list: PackedVector3Array = want[0]
		for tries in 4000:
			if list.size() >= want[1]:
				break
			var i := pick.randi_range(0, LINES - 2)
			var j := pick.randi_range(0, LINES - 1)
			if not has_v(i, j) or i == CANAL_COL:
				continue
			var side := 1.0 if j == 0 else (-1.0 if j == LINES - 1 else (1.0 if pick.randf() < 0.5 else -1.0))
			var p := at(pick.randf_range(lu[i] + 25.0, lu[i + 1] - 25.0), lv[j] + side * (hv[j] + 2.4))
			var free := push_out(p.x, p.z, 0.8, p.y, p.y + 2.0).distance_to(Vector2(p.x, p.z)) < 0.05
			for q in list:
				if q.distance_to(p) < want[2]:
					free = false
			if free:
				list.append(p)
		match want[1]:
			7: shops = list
			5: clinics = list
			3: stations = list
			60: spots = list
	for i: int in [2, 5, 9, 12, 15]:
		quay_spots.append(at((lu[i] + lu[i + 1]) * 0.5 if i < LINES - 1 else lu[i], lv[LINES - 1] + hv[LINES - 1] + 5.0))
