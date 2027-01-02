class_name TileBuilder
extends RefCounted
## Turns one square of the island into meshes, in one of three degrees of detail:
## NEAR 128 m across with kerbs, porches and window frames, MID 256 m with every house
## but plainer, FAR 512 m for what lies on the horizon. It only fills arrays, so it
## runs on worker threads; WorldView makes the meshes of them.
##
## The ground is a grid of 4 m that is cut exactly along the edges of roads and
## pavements, so kerbs are where the wheels feel them. Where two roads meet at a corner the
## squares are cut along the edges of both, see _carve. And at a crossing every road is cut
## off by a straight line, up to which it is painted as itself.

enum { NEAR, MID, FAR }

const SIZE: Array[float] = [128.0, 256.0, 512.0]
const G := 4.0
const LAMP_REACH := 17.0
## Metres that a bridge is drawn onto the solid road at its ends, by class of road.
const DECK_OVER: Array[float] = [6.0, 6.0, 6.0, 6.0, 6.0, 6.0, 6.0, 1.5]
const FAR_STEP := 32.0
const STRIPES := 4.45 ## metres of a road before a crossing that belong to those on foot and the line where one waits
const HIGHWAY_HALF := 5.4
const RAMP_HALF := 3.3


## What a worker hands back.
class Built:
	var key := Vector3i.ZERO ## column, row, level
	var ground: Array
	var far_ground: Array ## coloured by the picture of the island
	var walls: Array
	var water: Array ## of the rivers
	var trees: Array[PackedFloat32Array] = [] ## by kind, ready for a MultiMesh
	var brush: Array[PackedFloat32Array] = [] ## bushes by shape, see BrushKit
	var brush_many: Array[PackedInt32Array] = [] ## how many of each to draw, by setting
	var lamps := PackedFloat32Array()
	var cars: Array ## those parked in the distance
	var solid := PackedVector3Array() ## what hides whatever is behind it
	var solid_idx := PackedInt32Array()
	var ms := 0.0 ## how long it took


var isl: Island
var st: Streets
var level := NEAR
var x0 := 0.0
var z0 := 0.0
var size := 0.0
var k := MeshKit.new()

# The grid, with a border of one all round: heights, how much higher the kerb makes it,
# the normal, how far it is to the edge of the road and of its pavement, which road,
# metres across and along it, light of the lamps.
var _w := 0
var _y := PackedFloat32Array()
var _up := PackedFloat32Array()
var _nrm := PackedVector3Array()
var _d0 := PackedFloat32Array()
var _d1 := PackedFloat32Array()
var _road := PackedInt32Array()
var _at_point := PackedInt32Array() ## and behind which point of it
var _u := PackedFloat32Array()
var _s := PackedFloat32Array()
var _lit := PackedFloat32Array()
var _x := PackedFloat32Array()
var _z := PackedFloat32Array()
var _under := PackedByteArray() ## 2 below a bridge, 1 right beside one
var _made := PackedInt32Array() ## the vertex of the open ground here, or -1
var _made_hard := PackedInt32Array()
var _cover := 0.0
var _use := 0 ## of the square at hand
var _from := {} ## road -> where along it the markings of this square begin to count

# What _probe found.
var p_d0 := 0.0
var p_d1 := 0.0
var p_road := -1
var p_point := -1
var p_u := 0.0
var p_s := 0.0
var p_deck := -1e9
var p_by_deck := 0
var p_sunk := false
var _lamps_on := {} ## road -> Streets.lamps_of
var _spots := PackedVector3Array() ## what the lamps here light the most, under the end of their arm
var _corner_at := {} ## square of the grid -> the corner between two roads in or near it
var _known := {} ## two corners, and whether the kerb is meant -> how far along between them it lies


static func build(key: Vector3i) -> Built:
	var t := Time.get_ticks_usec()
	var b := TileBuilder.new()
	b.isl = Island.get_it()
	b.st = Streets.get_it()
	b.level = key.z
	b.size = SIZE[key.z]
	b.x0 = key.x * b.size - Island.HALF
	b.z0 = key.y * b.size - Island.HALF
	var out := Built.new()
	out.key = key
	if key.z == FAR:
		out.far_ground = b._far_land()
	else:
		b._lattice()
		var edges := b._edges()
		b._lamps(edges, out)
		b._masts()
		b._ground()
		b._banks()
		b._lots()
		b._lines()
		if key.z == NEAR:
			b._tree_pits()
			b._cellars()
	b._bridges()
	if key.z != FAR:
		b._gores()
		b._pipes()
		out.water = b._rivers()
	if not b.k.is_empty():
		out.ground = b.k.arrays()
	var kit := HouseKit.new(b.isl, key.z)
	kit.tile(b.x0, b.z0, b.size)
	if not kit.k.is_empty():
		out.walls = kit.k.arrays()
	out.solid = kit.solid
	out.solid_idx = kit.solid_idx
	b._trees(out)
	if key.z == NEAR:
		b._brush(out, kit.brush)
	if key.z != FAR:
		b._cars(out)
	out.ms = (Time.get_ticks_usec() - t) * 0.001
	return out


# ------------------------------------------------------------ the grid

func _lattice() -> void:
	var n := int(size / G)
	_w = n + 3
	var all := _w * _w
	for a: PackedFloat32Array in [_y, _up, _d0, _d1, _u, _s, _lit, _x, _z]:
		a.resize(all)
	_nrm.resize(all)
	_road.resize(all)
	_at_point.resize(all)
	_under.resize(all)
	_made.resize(all)
	_made.fill(-1)
	_made_hard.resize(all)
	_made_hard.fill(-1)
	_find_corners()
	for j in _w:
		for i in _w:
			var x := x0 + (i - 1) * G
			var z := z0 + (j - 1) * G
			var q := j * _w + i
			_x[q] = x
			_z[q] = z
			var l := isl.look(x, z, -1e9)
			var c := clampi(int((z + Island.HALF) / Island.STEP), 0, Island.M - 1) * Island.M + clampi(int((x + Island.HALF) / Island.STEP), 0, Island.M - 1)
			if isl._first[c] == isl._first[c + 1]:
				_d0[q] = Island.VERGE
				_d1[q] = Island.VERGE
				_road[q] = -1
				_y[q] = l.x
			else:
				_probe(x, z, c, l.x)
				_d0[q] = p_d0
				_d1[q] = p_d1
				_road[q] = p_road
				_at_point[q] = p_point
				_u[q] = p_u
				_s[q] = p_s
				_up[q] = l.z if p_d0 >= 0.0 and level == NEAR else 0.0
				# The land never sticks out of a bridge.
				_y[q] = l.x if p_deck < -1e8 else minf(l.x, p_deck - (0.08 if p_d0 < 0.5 else 0.6))
				if p_sunk: # nor the end of the solid road out of the bridge that lies on it
					_y[q] = minf(_y[q], l.x - 0.06)
				_under[q] = 2 if p_deck > -1e8 else p_by_deck
				if p_deck > -1e8:
					_up[q] = 0.0
	for j in range(1, _w - 1):
		for i in range(1, _w - 1):
			var q := j * _w + i
			_nrm[q] = Vector3(_y[q - 1] - _y[q + 1], 2.0 * G, _y[q - _w] - _y[q + _w]).normalized()


## Which squares of the grid lie near a corner between two roads.
func _find_corners() -> void:
	var nodes := {}
	for e in _edges():
		for n: int in [isl.edge_a[e], isl.edge_b[e]]:
			if absf(isl.node_x[n] - x0 - size * 0.5) < size * 0.5 + 60.0 and absf(isl.node_z[n] - z0 - size * 0.5) < size * 0.5 + 60.0:
				nodes[n] = true
	var least := {}
	for n: int in nodes:
		for c in st.corners_of(n):
			for at: Vector2 in ([c.kerb] if c.kerb == c.far else [c.kerb, c.far]):
				var r := c.around + 2.9
				for j in range(maxi(int((at.y - r - z0) / G), 0), mini(int((at.y + r - z0) / G), _w - 4) + 1):
					for i in range(maxi(int((at.x - r - x0) / G), 0), mini(int((at.x + r - x0) / G), _w - 4) + 1):
						var d := Vector2(x0 + (i + 0.5) * G, z0 + (j + 0.5) * G).distance_to(at)
						var q := (j + 1) * _w + i + 1
						if d < r and d < least.get(q, 1e9):
							least[q] = d
							_corner_at[q] = c


## How far a place is from the nearest road's edge, and where on that road it is. `y` is
## how high the ground is there: a bridge that lies on it, as where one begins, is a road
## of the ground as well, so that no pavement or grass is drawn across it.
func _probe(x: float, z: float, c: int, y: float) -> void:
	p_d0 = Island.VERGE
	p_d1 = Island.VERGE
	p_road = -1
	p_u = 0.0
	p_s = 0.0
	p_deck = -1e9
	p_by_deck = 0
	p_sunk = false
	var over := false ## where a bridge of this road lies on its solid part
	var from := isl._first[c]
	var to := isl._first[c + 1]
	var road := -1
	var best := 1e9
	var seg := -1
	var at := 0.0
	var cross := 0.0
	var beyond := -1e9 ## how far past the end of this road, where another goes on
	for n in range(from, to + 1):
		var s := isl._segs[n] if n < to else -1
		var r := isl._sroad[s] if s >= 0 else -2
		if r != road:
			if seg >= 0:
				var d := sqrt(best)
				var on_it := isl._sdeck[seg] == 0
				if on_it and over:
					p_sunk = true
					p_by_deck = 1
				if not on_it and _past(seg, x, z) < DECK_OVER[isl.edge_cls[isl.seg_edge[seg]]] - 1.0:
					var top := isl._sy[seg] + isl._sdy[seg] * at
					if d < isl._sout[seg] + 0.6:
						p_deck = top if p_deck < -1e8 else minf(p_deck, top) # the lowest of them
					if d < isl._sout[seg] + 6.0:
						p_by_deck = 1
						on_it = top < y + 1.3
				if on_it:
					var d0 := maxf(d - isl._shalf[seg], beyond)
					if d0 < p_d0:
						p_d0 = d0
						var e := isl.seg_edge[seg]
						if road < isl.edge_a.size():
							p_road = e
							var p := seg + e
							p_point = p
							p_u = signf(cross) * d
							p_s = lerpf(st.s_at[p], st.s_at[p + 1], at)
						else: # a place to turn round
							p_road = -2 - e
					p_d1 = minf(p_d1, maxf(d - isl._sout[seg], beyond))
			road = r
			best = 1e9
			seg = -1
			over = false
			if s < 0:
				break
		var px := x - isl._sx[s]
		var pz := z - isl._sz[s]
		var dx := isl._sdx[s]
		var dz := isl._sdz[s]
		var t := clampf((px * dx + pz * dz) * isl._sinv[s], 0.0, 1.0)
		px -= dx * t
		pz -= dz * t
		var q := px * px + pz * pz
		if q < best:
			best = q
			seg = s
			at = t
			cross = dx * pz - dz * px
			beyond = isl.past_end(s, x, z) if isl._sflat[s] != 0 else -1e9
		if isl._sdeck[s] == 1 and (t == 0.0 or t == 1.0) and not over:
			var past := _past(s, x, z)
			var out := isl._sout[s] + 0.6
			over = past < DECK_OVER[isl.edge_cls[isl.seg_edge[s]]] - 1.0 and q - past * past < out * out


## The roads that pass through here.
func _edges() -> PackedInt32Array:
	var seen := {}
	var n := int(size / Island.STEP)
	var i0 := int((x0 + Island.HALF) / Island.STEP)
	var j0 := int((z0 + Island.HALF) / Island.STEP)
	for j in range(maxi(j0 - 1, 0), mini(j0 + n + 1, Island.M)):
		for i in range(maxi(i0 - 1, 0), mini(i0 + n + 1, Island.M)):
			var c := j * Island.M + i
			for m in range(isl._first[c], isl._first[c + 1]):
				seen[isl.seg_edge[isl._segs[m]]] = true
	return PackedInt32Array(seen.keys())


func _lamps(edges: PackedInt32Array, out: Built) -> void:
	for e in edges:
		for l: Array in _lamps_of(e):
			var p: Vector3 = l[0]
			if p.x < x0 - LAMP_REACH or p.z < z0 - LAMP_REACH or p.x > x0 + size + LAMP_REACH or p.z > z0 + size + LAMP_REACH:
				continue
			var d: Vector2 = l[1]
			if p.x >= x0 and p.z >= z0 and p.x < x0 + size and p.z < z0 + size:
				# Its arm reaches over the road, that is where its own -Z points.
				_instance(out.lamps, Basis(Vector3.UP, atan2(-d.x, -d.y)), p, Color.WHITE)
			var x := p.x + d.x * 1.5
			var z := p.z + d.y * 1.5
			_spots.append(Vector3(x, p.y, z))
			for j in range(maxi(ceili((z - LAMP_REACH - z0) / G) + 1, 0), mini(int((z + LAMP_REACH - z0) / G) + 2, _w)):
				for i in range(maxi(ceili((x - LAMP_REACH - x0) / G) + 1, 0), mini(int((x + LAMP_REACH - x0) / G) + 2, _w)):
					var q := j * _w + i
					var dx := _x[q] - x
					var dz := _z[q] - z
					var d2 := dx * dx + dz * dz
					if d2 < LAMP_REACH * LAMP_REACH and absf(_y[q] - p.y) < 6.0:
						_lit[q] = minf(_lit[q] + 1.0 / (1.0 + d2 * 0.045) - 0.0714, 1.4)


func _lamps_of(e: int) -> Array:
	if not _lamps_on.has(e):
		_lamps_on[e] = st.lamps_of(e)
		if level == FAR: # otherwise _lamps has done that
			for l: Array in _lamps_on[e]:
				_spots.append(l[0] + Vector3(l[1].x, 0, l[1].y) * 1.5)
	return _lamps_on[e]


## How much light of the lamps falls on a place that is not on the ground, as on a bridge.
func _lit_on(at: Vector3) -> float:
	var sum := 0.0
	for p in _spots:
		var d2 := (p.x - at.x) * (p.x - at.x) + (p.z - at.z) * (p.z - at.z)
		if d2 < LAMP_REACH * LAMP_REACH and absf(p.y - at.y) < 3.0:
			sum += 1.0 / (1.0 + d2 * 0.045) - 0.0714
	return minf(sum, 1.4)


## High masts light the aprons of the airport.
func _masts() -> void:
	const FAR_OUT := 90.0
	for r in isl.runways:
		if not r[5] or absf(r[1] - x0 - size * 0.5) > size * 0.5 + 400.0 or absf(r[2] - z0 - size * 0.5) > size * 0.5 + 1100.0:
			continue
		for p in st.masts:
			if p.x < x0 - FAR_OUT or p.y < z0 - FAR_OUT or p.x > x0 + size + FAR_OUT or p.y > z0 + size + FAR_OUT:
				continue
			var bright := 1.1 if not Fort.inside(Vector3(p.x, 0, p.y), 20.0) else 0.55 # dry grass shines more than concrete
			for q in _w * _w:
				var d2 := Vector2(_x[q], _z[q]).distance_squared_to(p)
				if d2 < FAR_OUT * FAR_OUT:
					_lit[q] = minf(_lit[q] + bright * (1.0 / (1.0 + d2 * 0.0009) - 0.1206), 1.4)


static func _instance(to: PackedFloat32Array, b: Basis, at: Vector3, col: Color) -> void:
	to.append_array(PackedFloat32Array([b.x.x, b.y.x, b.z.x, at.x, b.x.y, b.y.y, b.z.y, at.y, b.x.z, b.y.z, b.z.z, at.z, col.r, col.g, col.b, col.a]))


# ------------------------------------------------------------ the ground

func _ground() -> void:
	var per := int(Island.STEP / G)
	var n := int(size / Island.STEP)
	var i0 := int((x0 + Island.HALF) / Island.STEP)
	var j0 := int((z0 + Island.HALF) / Island.STEP)
	var wide := 2 if level == NEAR else 4 # cells taken together in the open
	var first := k.idx.size()
	for j in n:
		for i in n:
			var c := (j0 + j) * Island.M + i0 + i
			var use := isl.use[c]
			_use = use
			var hard := LandColours.HARD[use] > 0.5
			var a := (j * per + 1) * _w + i * per + 1
			if isl._first[c] == isl._first[c + 1]:
				if use == Island.SEA and isl._top[c] < Island.WATER_Y - 6.0:
					continue
				var steps := wide if isl._fine_of[c] < 0 else 1
				if LandColours.is_tarmac(use):
					_tarmac(a, per, steps)
					continue
				for v in range(0, per, steps):
					for u in range(0, per, steps):
						_open(a + v * _w + u, steps, hard)
			else:
				for v in per:
					for u in per:
						_cell(a + v * _w + u, hard)
	# Nobody sees the bottom of the sea. Where the land goes under is cut exactly, for from high
	# up the depth of a picture is much too coarse to tell which of the two is on top.
	k.cut_below(Island.WATER_Y, first)


## No lawn comes up through the floor of a house one can go into.
func _cellars() -> void:
	var seen := {}
	var n := int(size / Island.CELL)
	for j in n:
		for i in n:
			for m in isl.homes_near(x0 + (i + 0.5) * Island.CELL, z0 + (j + 0.5) * Island.CELL):
				var h := isl.homes[m]
				if h.flat or seen.has(m):
					continue
				seen[m] = true
				var to := h.frame().affine_inverse()
				k.cut_out(to, Vector3(-h.hx + 0.02, -0.5, -h.hz + 0.02), Vector3(h.hx - 0.02, 1.0, h.hz - 0.02))
				if not h.garage.is_empty():
					var g := h.garage
					k.cut_out(to, Vector3(g[0] - 0.08, g[4] - 0.5, g[2] - 0.08), Vector3(g[1] + 0.08, g[4] + 1.0, g[3] + 0.08))
	var half := Hideout.HALF - Vector2(0.05, 0.05)
	if Rect2(x0, z0, size, size).grow(12.0).has_point(Vector2(Hideout.PLACE.x, Hideout.PLACE.z)):
		k.cut_out(Hideout.frame().affine_inverse(), Vector3(-half.x, -1.0, -half.y), Vector3(half.x, 1.0, half.y))


## A square of open ground. Its corners are shared with its neighbours.
func _open(q: int, wide: int, hard: bool) -> void:
	var a := _vertex(q, hard)
	var b := _vertex(q + wide * _w, hard)
	var c := _vertex(q + wide * _w + wide, hard)
	var d := _vertex(q + wide, hard)
	# Split along the diagonal that bends less.
	if absf(_y[q] - _y[q + wide * _w + wide]) < absf(_y[q + wide * _w] - _y[q + wide]):
		k.idx.append_array(PackedInt32Array([a, c, b, a, d, c]))
	else:
		k.idx.append_array(PackedInt32Array([a, d, b, b, d, c]))


func _vertex(q: int, hard: bool) -> int:
	var have := _made_hard[q] if hard else _made[q]
	if have >= 0:
		return have
	have = k.v.size()
	if hard:
		_made_hard[q] = have
	else:
		_made[q] = have
	k.v.append(Vector3(_x[q], _y[q] + _up[q], _z[q]))
	k.n.append(_nrm[q])
	k.c.append(_nature(_x[q], _z[q], _nrm[q].y, _d0[q], _road[q], hard))
	k.uv.append(Vector2(_cover, 0))
	k.uv2.append(Vector2.ZERO)
	k.glow.append(_lit[q])
	return have


## A square of a runway, a taxiway or an apron. It has corners of its own, for it ends
## where the grass begins and does not flow into it.
func _tarmac(q: int, per: int, wide: int) -> void:
	var from := k.v.size()
	var n := per / wide
	var col := Color(LandColours.tarmac(_use), 0.5)
	for v in n + 1:
		for u in n + 1:
			var p := q + v * wide * _w + u * wide
			k.v.append(Vector3(_x[p], _y[p], _z[p]))
			k.n.append(_nrm[p])
			k.c.append(col)
			k.uv.append(Vector2.ZERO)
			k.uv2.append(Vector2(20.0 + _use - Island.RUNWAY, 0))
			k.glow.append(_lit[p])
	for v in n:
		for u in n:
			var a := from + v * (n + 1) + u
			k.idx.append_array(PackedInt32Array([a, a + n + 2, a + n + 1, a, a + 1, a + n + 2]))


## What is painted on it: strips a little wider than the lines, the rest of which looks like
## the ground below them. The shader draws them nearer than they are, so that they lie on top.
func _lines() -> void:
	var from := st.paint_first
	if from.is_empty():
		return
	var i0 := int((x0 + Island.HALF) / 128.0)
	var j0 := int((z0 + Island.HALF) / 128.0)
	var pad := 0.25 if level == NEAR else 0.7
	for j in range(j0, j0 + int(size / 128.0)):
		for i in range(i0, i0 + int(size / 128.0)):
			for n in range(from[j * 80 + i], from[j * 80 + i + 1]):
				var m := st.paint_of[n] * 6
				var a := Vector2(isl.paint[m + 1], isl.paint[m + 2])
				var b := Vector2(isl.paint[m + 3], isl.paint[m + 4])
				var half := isl.paint[m + 5] * 0.5
				if level != NEAR and half < 0.2:
					continue
				var t := (b - a).normalized()
				var side := Vector2(-t.y, t.x) * (half + pad)
				var mid := (a + b) * 0.5
				var use := isl.use_at(mid.x, mid.y)
				if not LandColours.is_tarmac(use):
					continue
				var q: Array[Vector3] = []
				for p: Vector2 in [a - side, a + side, b + side, b - side]:
					q.append(Vector3(p.x, isl.land_y(p.x, p.y) + 0.015, p.y))
				k.tag = Vector2(9.0 + isl.paint[m], use - Island.RUNWAY)
				var u := half + pad
				k.quad(q[0], q[1], q[2], q[3], Color(LandColours.tarmac(use), 0.5), Vector2(-u, half), Vector2(u, half), Vector2(u, half), Vector2(-u, half))
				for p in q:
					k.glow.append(_lit[clampi(roundi((p.z - z0) / G) + 1, 0, _w - 1) * _w + clampi(roundi((p.x - x0) / G) + 1, 0, _w - 1)])


## Parking lots: the ground there is cut along their edges and those of their rows, and gets
## another colour. So they lie exactly as the ground does, however coarse that is.
func _lots() -> void:
	var seen := {}
	for j in range(int((z0 + Island.HALF) / Island.STEP), int((z0 + size + Island.HALF) / Island.STEP)):
		for i in range(int((x0 + Island.HALF) / Island.STEP), int((x0 + size + Island.HALF) / Island.STEP)):
			var c := j * Island.M + i
			if isl._has_lot[c] == 1:
				for n: int in isl._lots[c]:
					seen[n] = true
	for n: int in seen:
		_stamp(isl.lots[n])


func _stamp(lot: CarPark) -> void:
	var box := lot.bounds()
	var keep := PackedInt32Array()
	var mine: Array[PackedInt32Array] = []
	var from := 0 # what lies before and between those is taken over in one go
	for t in range(0, k.idx.size(), 3):
		var a := k.v[k.idx[t]]
		if a.x < box.position.x - G * 2.0 or a.x > box.end.x + G * 2.0 or a.z < box.position.y - G * 2.0 or a.z > box.end.y + G * 2.0:
			continue
		if k.uv2[k.idx[t]] != Vector2.ZERO or k.c[k.idx[t]].a > 0.6:
			continue
		var b := k.v[k.idx[t + 1]]
		var c := k.v[k.idx[t + 2]]
		if maxf(maxf(a.x, b.x), c.x) < box.position.x or minf(minf(a.x, b.x), c.x) > box.end.x \
				or maxf(maxf(a.z, b.z), c.z) < box.position.y or minf(minf(a.z, b.z), c.z) > box.end.y:
			continue
		mine.append(k.idx.slice(t, t + 3))
		if t > from:
			keep.append_array(k.idx.slice(from, t))
		from = t + 3
	if mine.is_empty():
		return
	keep.append_array(k.idx.slice(from))
	k.idx = keep
	# What it is cut into: the rows, and the ways in beyond them.
	for tri in mine:
		var rest: Array[PackedInt32Array] = [tri]
		var a := lot.local(k.v[tri[0]].x, k.v[tri[0]].z)
		var b := lot.local(k.v[tri[1]].x, k.v[tri[1]].z)
		var c := lot.local(k.v[tri[2]].x, k.v[tri[2]].z)
		var lo := a.min(b).min(c)
		var hi := a.max(b).max(c)
		for part in lot.parts:
			if hi.x <= part[1] or lo.x >= part[2] or hi.y <= part[4] or lo.y >= part[3]:
				continue
			var next: Array[PackedInt32Array] = []
			for ring in rest:
				var piece := ring
				for side in 4:
					if piece.size() < 3:
						break
					var cut := _halves(lot, piece, side & 1, [part[1], part[4], part[2], part[3]][side], side < 2)
					if cut[1].size() > 2:
						next.append(cut[1])
					piece = cut[0]
				if piece.size() > 2:
					_lay(lot, piece, part)
			rest = next
		for ring in rest:
			for m in range(1, ring.size() - 1):
				k.idx.append_array(PackedInt32Array([ring[0], ring[m], ring[m + 1]]))


## Cuts a piece of the mesh along a straight line in the directions of a lot: `axis` 0 for a
## certain x, 1 for a certain z. First what lies beyond that (or, if not `above`, before it),
## then the rest. All of it on one side is not cut.
func _halves(lot: CarPark, ring: PackedInt32Array, axis: int, at: float, above: bool) -> Array[PackedInt32Array]:
	var off := PackedFloat32Array()
	var some := false
	var others := false
	for q in ring:
		var d := lot.local(k.v[q].x, k.v[q].z)[axis] - at
		d = d if above else -d
		if absf(d) < 0.003:
			d = 0.0
		off.append(d)
		some = some or d > 0.0
		others = others or d < 0.0
	if not others:
		return [ring, PackedInt32Array()]
	if not some:
		return [PackedInt32Array(), ring]
	var one := PackedInt32Array()
	var two := PackedInt32Array()
	for m in ring.size():
		var n := (m + 1) % ring.size()
		if off[m] >= 0.0:
			one.append(ring[m])
		if off[m] <= 0.0:
			two.append(ring[m])
		if off[m] * off[n] < 0.0:
			var a := ring[m]
			var b := ring[n]
			var t := off[m] / (off[m] - off[n])
			one.append(k.v.size())
			two.append(k.v.size())
			k.v.append(k.v[a].lerp(k.v[b], t))
			k.n.append(k.n[a].lerp(k.n[b], t).normalized())
			k.c.append(k.c[a].lerp(k.c[b], t))
			k.uv.append(k.uv[a].lerp(k.uv[b], t))
			k.uv2.append(Vector2.ZERO)
			k.glow.append(lerpf(k.glow[a], k.glow[b], t))
	return [one, two]


## One piece of a parking lot, see ground.gdshader.
func _lay(lot: CarPark, ring: PackedInt32Array, part: Array) -> void:
	var from := k.v.size()
	var kind: int = part[0]
	var col := MeshKit.hex("6d6f72" if kind == CarPark.ASPHALT or kind == CarPark.BAYS else "a3a097")
	col.a = 0.5
	for q in ring:
		var p := lot.local(k.v[q].x, k.v[q].z)
		k.v.append(k.v[q])
		k.n.append(k.n[q])
		k.c.append(col)
		var off := lot.near - p.y # the lamps under the roof before the shops
		k.glow.append(maxf(k.glow[q], 0.55 / (1.0 + off * off * 0.035)))
		if kind == CarPark.BAYS: # which bay, and how far from the end where one drives in
			k.uv.append(Vector2((p.x - part[1]) / CarPark.BAY, p.y - part[4] if part[5] == -1 else part[3] - p.y))
		else:
			k.uv.append(p)
		k.uv2.append(Vector2(30.0 + kind, 0))
	for m in range(1, ring.size() - 1):
		k.idx.append_array(PackedInt32Array([from, from + m, from + m + 1]))


## The earth behind the walls that hold back a hillside, level at first and then curving up
## into it, see Island.bank_top and HouseKit._bank. It lies on top of the ground there.
func _banks() -> void:
	for j in range(int((z0 + Island.HALF) / Island.CELL), int((z0 + size + Island.HALF) / Island.CELL)):
		for i in range(int((x0 + Island.HALF) / Island.CELL), int((x0 + size + Island.HALF) / Island.CELL)):
			for o in isl.cells[j * Island.CELLS + i]:
				if isl.ob_kind[o] != Island.OB_BANK or Island._cell(isl.ob_x[o], isl.ob_z[o]) != j * Island.CELLS + i or isl.ob_y1[o] < -500.0:
					continue
				var line := isl.line_of(o)
				var hx := isl.ob_hx[o]
				var hz := isl.ob_hz[o]
				var ax := Vector2(isl.ob_c[o], isl.ob_s[o])
				var out := Vector2(-ax.y, ax.x) # away from the road
				var hard := LandColours.HARD[isl.use_at(isl.ob_x[o], isl.ob_z[o])] > 0.5
				var n := maxi(ceili(hx * (0.5 if level == NEAR else 0.25)), 1)
				var deep := hz * 2.0 + Island.BEHIND - 0.15
				var rows := maxi(ceili(deep / (1.1 if level == NEAR else 2.6)), 2)
				var from := k.v.size()
				var at := PackedVector3Array()
				for a in n + 1:
					for b in rows + 1:
						var lx := hx * (a * 2.0 / n - 1.0)
						var p := Vector2(isl.ob_x[o], isl.ob_z[o]) + ax * lx + out * (0.1 - hz + deep * b / rows)
						var y := line.x + line.y * lx / (hx * 2.0)
						if b > 0:
							var hill := isl.look(p.x, p.y, -1e9).x
							y = maxf(isl.bank_top(p.x, p.y, hill), hill)
						at.append(Vector3(p.x, y, p.y))
				for a in n + 1:
					for b in rows + 1:
						var m := a * (rows + 1) + b
						var p := at[m]
						var across := at[mini(a + 1, n) * (rows + 1) + b] - at[maxi(a - 1, 0) * (rows + 1) + b]
						var back := at[m + int(b < rows)] - at[m - int(b > 0)]
						var up := back.cross(across).normalized()
						up = up if up.y > 0.0 else -up
						# Its far edge dips under the ground, so that nobody sees where it ends.
						k.v.append(p + Vector3(0, 0.02 if b < rows else -0.12, 0))
						k.n.append(up)
						k.c.append(_nature(p.x, p.z, up.y, 3.0, -1, hard))
						k.uv.append(Vector2(_cover, 0))
						k.uv2.append(Vector2.ZERO)
						k.glow.append(_lit[clampi(roundi((p.z - z0) / G) + 1, 0, _w - 1) * _w + clampi(roundi((p.x - x0) / G) + 1, 0, _w - 1)])
				for a in n:
					for b in rows:
						var q := from + a * (rows + 1) + b
						var s := q + rows + 1
						k.idx.append_array(PackedInt32Array([q, s, s + 1, q, s + 1, q + 1]))


## The colour of open ground. How much of it is hidden by bushes is left in `_cover`.
func _nature(x: float, z: float, up: float, d0: float, road: int, hard: bool) -> Color:
	var col := LandColours.at(isl, x, z, up)
	if hard and LandColours.is_tarmac(_use):
		col = LandColours.tarmac(_use)
	_cover = 0.0 if hard else col.a * clampf(d0 * 0.4 - 0.2, 0.0, 1.0)
	if d0 < 2.4 and road >= 0 and not hard: # the shoulder of a country road
		var cls := isl.edge_cls[road]
		if cls == Island.HIGHWAY or cls == Island.RURAL or cls == Island.RAMP or cls == Island.TRACK:
			col = col.lerp(LandColours.of(Island.BARE), clampf(1.1 - d0 / 2.4, 0.0, 0.8))
	col.a = 0.5 if hard else 0.0
	if not hard:
		var river := isl.river_at(x, z)
		if river.y < 1e8: # stones along the water, and green where the ground is damp
			var off := river.y - Island.bed_half(river.z)
			var stones := (1.0 - smoothstep(0.3, 0.75, isl.land_y(x, z) - river.x)) * (1.0 - smoothstep(7.0, 10.0, off))
			col = Color(col.lerp(LandColours.damp(), 0.4 * (1.0 - smoothstep(2.0, 11.0, off))).lerp(LandColours.stones(), 0.9 * stones), col.a)
			_cover *= 1.0 - stones
		var u := isl.use_at(x, z)
		if u >= Island.FIELD_A and u <= Island.FIELD_C:
			col.a = 0.2
	return col


## A square with a road or its pavement in it.
func _cell(q: int, hard: bool) -> void:
	var b := q + _w
	var c := b + 1
	var d := q + 1
	var most0 := maxf(maxf(_d0[q], _d0[b]), maxf(_d0[c], _d0[d]))
	var least0 := minf(minf(_d0[q], _d0[b]), minf(_d0[c], _d0[d]))
	var least1 := minf(minf(_d1[q], _d1[b]), minf(_d1[c], _d1[d]))
	var level_ground := _under[q] + _under[b] + _under[c] + _under[d] == 0
	# No edge of anything can reach in here from outside; and in the distance none is missed.
	var whole := most0 < (-2.0 if level == NEAR else 0.0) or minf(least0, least1) > (2.0 if level == NEAR else 0.0)
	if level_ground and not whole and _corner_at.has(q):
		if _carve(q, _corner_at[q], hard):
			return
		if level == NEAR:
			_finely(q, hard)
			return
	if least1 >= 0.0 and least0 >= 0.0:
		_open(q, 1, hard)
		return
	if level != FAR and level_ground and _two_roads(q, b, c, d):
		_finely(q, hard)
		return
	if level == NEAR and level_ground and not whole and not (_past_a_crossing(q) and _past_a_crossing(c) and _past_a_crossing(b) and _past_a_crossing(d)):
		# If the edges in it are straight its middle is as far from them as its corners are.
		var x := _x[q] + G * 0.5
		var z := _z[q] + G * 0.5
		_probe(x, z, _square_at(x, z), _y[q])
		var off0 := absf(p_d0 - (_d0[q] + _d0[b] + _d0[c] + _d0[d]) * 0.25)
		var off1 := absf(p_d1 - (_d1[q] + _d1[b] + _d1[c] + _d1[d]) * 0.25)
		if off0 > 0.15 and absf(p_d0) < 3.0 or off1 > 0.15 and absf(p_d1) < 3.0 \
				or _notched(q, d) or _notched(b, c) or _notched(q, b) or _notched(d, c):
			_finely(q, hard)
			return
	_piece(PackedInt32Array([q, b, c, d]), hard)


## Whether the kerb looks in over the side of a square and goes out again between two of its
## corners, as it does where a street opens into the circle at its end. The square on the other
## side of that line finds the same, so that both are cut finely and no gap is left.
func _notched(a: int, b: int) -> bool:
	if (_d0[a] < 0.0) != (_d0[b] < 0.0) or absf(_d0[a]) + absf(_d0[b]) > G:
		return false
	for m in range(1, 4):
		var x := lerpf(_x[a], _x[b], m * 0.25)
		var z := lerpf(_z[a], _z[b], m * 0.25)
		_probe(x, z, _square_at(x, z), _y[a])
		if (p_d0 < 0.0) != (_d0[a] < 0.0):
			return true
	return false


## Whether corners of a square lie on two roads (or their pavements) that run beside each
## other here, so that what is between them would be lost: an exit and its freeway, say. Where
## they meet all of it is road.
func _two_roads(q: int, b: int, c: int, d: int) -> bool:
	var one := -1
	for p: int in [q, b, c, d]:
		if minf(_d0[p], _d1[p]) >= 0.0 or _road[p] < 0:
			continue
		if one < 0:
			one = _road[p]
		elif _road[p] != one:
			var x := _x[q] + G * 0.5
			var z := _z[q] + G * 0.5
			_probe(x, z, _square_at(x, z), _y[q])
			return p_d0 > -1.6
	return false


## Any piece of ground, cut along the edges of the road and of its pavement.
func _piece(ring: PackedInt32Array, hard: bool) -> void:
	var most0 := -1e9
	var least0 := 1e9
	var least1 := 1e9
	for q in ring:
		most0 = maxf(most0, _d0[q])
		least0 = minf(least0, _d0[q])
		least1 = minf(least1, _d1[q])
	if most0 < 0.0:
		_face(ring, 0, hard)
		return
	if least0 < 0.0:
		var halves := _apart(ring, _d0, true)
		if not halves.is_empty():
			_piece(halves[0], hard)
			_piece(halves[1], hard)
			return
	var out := ring
	if least0 < 0.0:
		var parts := _cut(ring, _d0, true)
		_face(parts[0], 0, hard)
		out = parts[1]
	if out.size() < 3:
		return
	if least1 < 0.0 and _walks(out):
		_beside(out, hard)
	elif out.size() > 2:
		_face(out, 2, hard)


## A piece beside the road, cut along the far side of the pavement.
func _beside(ring: PackedInt32Array, hard: bool) -> void:
	var halves := _apart(ring, _d1, false)
	if not halves.is_empty():
		_beside(halves[0], hard)
		_beside(halves[1], hard)
		return
	var parts := _cut(ring, _d1, false)
	_face(parts[0], 1, hard)
	if parts[1].size() > 2:
		_face(parts[1], 2, hard)


## Where two roads run beside each other, opposite corners of a piece may lie on one each
## and the ground between them on the other two. One cut would lay a strip of asphalt from
## road to road there, so it is halved first, the way that keeps apart what is apart. Empty
## if one cut is enough.
func _apart(ring: PackedInt32Array, by: PackedFloat32Array, kerb: bool) -> Array[PackedInt32Array]:
	var n := ring.size()
	var starts := PackedInt32Array() # where each run of corners on the same side begins
	for m in n:
		if (by[ring[m]] < 0.0) != (by[ring[(m + n - 1) % n]] < 0.0):
			starts.append(m)
	if starts.size() < 4:
		return []
	var x := 0.0
	var z := 0.0
	for q in ring:
		x += _x[q] / n
		z += _z[q] / n
	_probe(x, z, _square_at(x, z), _y[ring[0]])
	var first := 0 if (by[ring[starts[0]]] < 0.0) == ((p_d0 if kerb else p_d1) < 0.0) else 1
	var a := mini(starts[first], starts[first + 2])
	var b := maxi(starts[first], starts[first + 2])
	return [ring.slice(a, b + 1), ring.slice(b) + ring.slice(0, a + 1)]


## The side of a square from one corner to the next, as a square that is not cut finely has
## it: it bends at the kerb and at the far side of the pavement. How far along, how high the
## ground is, and what the kerb adds to that. All squares keep to it, however they are cut, or
## there would be gaps between them.
func _rim(a: int, b: int) -> PackedVector3Array:
	var out := PackedVector3Array([Vector3(0.0, _y[a], _up[a]), Vector3(1.0, _y[b], _up[b])])
	if _road[a] == -1 and _road[b] == -1 or _under[a] + _under[b] > 0: # below -1 it is a place to turn round
		return out
	var from := a
	var to := b
	var t0 := 0.0
	var t1 := 1.0
	if (_d0[a] < 0.0) != (_d0[b] < 0.0):
		if _d0[a] == 0.0 or _d0[b] == 0.0:
			return out
		var t := _where(a, b, _d0[a], _d0[b], true)
		var p := _between(a, b, t, true)
		if _d0[a] < 0.0:
			out.insert(1, Vector3(t, _y[p], _up[p]))
			from = p
			t0 = t
		else:
			out.insert(1, Vector3(t, _y[p], _up[p]))
			to = p
			t1 = t
	elif _d0[a] < 0.0:
		return out
	if (_d1[from] < 0.0) != (_d1[to] < 0.0) and _d1[from] != 0.0 and _d1[to] != 0.0:
		var t := _where(from, to, _d1[from], _d1[to], false)
		var p := _between(from, to, t, false)
		out.insert(1 if t0 == 0.0 else 2, Vector3(lerpf(t0, t1, t), _y[p], _up[p]))
	return out


## What lies there on such a side: road (0), pavement (1) or neither (2).
func _rim_is(rim: PackedVector3Array, a: int, b: int, t: float) -> int:
	var from := 0
	var to := rim.size() - 1
	if (_d0[a] < 0.0) != (_d0[b] < 0.0):
		if to == 1: # one of them stands on the kerb itself
			if minf(_d0[a], _d0[b]) < 0.0:
				return 0
		elif _d0[a] < 0.0:
			if t < rim[1].x:
				return 0
			from = 1
		else:
			if t > rim[to - 1].x:
				return 0
			to -= 1
	elif _d0[a] < 0.0:
		return 0
	if to - from > 1: # the pavement ends on the way
		return 1 if (t < rim[from + 1].x) == (_d1[a] < 0.0 if from == 0 else _d1[b] >= 0.0) else 2
	if from == 1: # from the kerb on
		return 1 if _d1[b] < 0.0 else 2
	if to < rim.size() - 1:
		return 1 if _d1[a] < 0.0 else 2
	return 1 if minf(_d1[a], _d1[b]) < 0.0 else 2


static func _on_rim(rim: PackedVector3Array, t: float) -> Vector2:
	for m in range(1, rim.size()):
		if t <= rim[m].x or m == rim.size() - 1:
			var u := clampf((t - rim[m - 1].x) / maxf(rim[m].x - rim[m - 1].x, 0.0001), 0.0, 1.0)
			return Vector2(lerpf(rim[m - 1].y, rim[m].y, u), lerpf(rim[m - 1].z, rim[m].z, u))
	return Vector2.ZERO


## A square with more in it than two roads that go straight on: looked at every metre.
func _finely(q: int, hard: bool) -> void:
	var ring: Array[int] = [q, q + 1, q + _w, q + _w + 1]
	var rims: Array[PackedVector3Array] = [_rim(q, q + 1), _rim(q + _w, q + _w + 1), _rim(q, q + _w), _rim(q + 1, q + _w + 1)]
	var all := PackedInt32Array()
	for j in 5:
		for i in 5:
			if i % 4 == 0 and j % 4 == 0:
				all.append(ring[i / 4 + j / 2])
				continue
			var p := _new_point(_x[q] + i * G * 0.25, _z[q] + j * G * 0.25)
			var u := i * 0.25
			var v := j * 0.25
			if j % 4 == 0: # as the squares beside it have it
				_on_side(p, ring[j / 2], ring[j / 2 + 1], rims[j / 4], u)
			elif i % 4 == 0:
				_on_side(p, ring[i / 4], ring[i / 4 + 2], rims[2 + i / 4], v)
			_nrm[p] = _nrm[ring[0]].lerp(_nrm[ring[1]], u).lerp(_nrm[ring[2]].lerp(_nrm[ring[3]], u), v).normalized()
			_lit[p] = lerpf(lerpf(_lit[ring[0]], _lit[ring[1]], u), lerpf(_lit[ring[2]], _lit[ring[3]], u), v)
			all.append(p)
	for side in 4:
		var a := ring[[0, 2, 0, 1][side]]
		var b := ring[[1, 3, 2, 3][side]]
		var first: int = [0, 20, 0, 4][side]
		var step := 1 if side < 2 else 5
		if _open_side(a, b):
			var notched := false
			for m in range(1, 4):
				notched = notched or (_d0[all[first + m * step]] < 0.0) != (_d0[a] < 0.0)
			if notched: # the square on the other side is cut finely as well
				continue
		for m in range(1, 4):
			var p := all[first + m * step]
			var what := _rim_is(rims[side], a, b, m * 0.25)
			_d0[p] = minf(_d0[p], -0.004) if what == 0 else maxf(_d0[p], 0.004)
			if what == 1:
				_d1[p] = minf(_d1[p], -0.004)
				_up[p] = Island.KERB if level == NEAR else 0.0
			elif what == 2:
				_d1[p] = maxf(_d1[p], 0.004)
				_up[p] = _on_rim(rims[side], m * 0.25).y
		# and the edges cross it at the same places
		for m in range(1, rims[side].size() - 1):
			var t := rims[side][m].x * 4.0
			var part := clampi(int(t), 0, 3)
			var kerb := (_d0[a] < 0.0) != (_d0[b] < 0.0) and m == (1 if _d0[a] < 0.0 else rims[side].size() - 2)
			_known[Vector3i(all[first + part * step], all[first + (part + 1) * step], int(kerb))] = clampf(t - part, 0.0025, 0.9975)
	for j in 4:
		for i in 4:
			var a := j * 5 + i
			_piece(PackedInt32Array([all[a], all[a + 5], all[a + 6], all[a + 1]]), hard)
	_known.clear()


## A corner of the fine grid.
func _new_point(x: float, z: float) -> int:
	var p := _on_line(0, 0, 0.0)
	var l := isl.look(x, z, -1e9)
	_probe(x, z, _square_at(x, z), l.x)
	_x[p] = x
	_z[p] = z
	_y[p] = l.x
	_under[p] = 0
	_d0[p] = p_d0
	_d1[p] = p_d1
	_road[p] = p_road
	_at_point[p] = p_point
	_u[p] = p_u
	_s[p] = p_s
	_up[p] = l.z if p_d0 >= 0.0 and level == NEAR else 0.0
	return p


## One that lies on the side of a big square: as high as the squares beside it have it.
func _on_side(p: int, a: int, b: int, rim: PackedVector3Array, t: float) -> void:
	var on := _on_rim(rim, t)
	_y[p] = on.x
	_nrm[p] = _nrm[a].lerp(_nrm[b], t).normalized()
	if _d0[p] >= 0.0 and _d1[p] >= 0.0:
		_up[p] = on.y


## A square at the corner between two roads, cut along the edges of both, where the grid by
## itself would leave out the corner. False if something else is there as well.
func _carve(q: int, c: Streets.Nook, hard: bool) -> bool:
	var x := _x[q] + G * 0.5
	var z := _z[q] + G * 0.5
	var ring := PackedInt32Array([q, q + _w, q + _w + 1, q + 1])
	var lines: Array[Vector2] = [] # of each road: a place on its kerb, the way out, a place on the far side of its pavement
	var walks := PackedFloat32Array()
	var roads: Array[int] = [c.a, c.b]
	for m in 2:
		var on := st.along(roads[m], x, z)
		if on.is_empty():
			return false
		var way := Vector2(-on[5], on[4])
		if way.dot(c.from_a if m == 0 else c.from_b) < 0.0:
			way = -way
		var mid := Vector2(on[2], on[3])
		var cls := isl.edge_cls[roads[m]]
		lines.append(mid + way * Island.ROAD_HALF[cls])
		lines.append(way)
		lines.append(mid + way * (Island.ROAD_HALF[cls] + Island.ROAD_WALK[cls]))
		walks.append(Island.ROAD_WALK[cls])
	var on_kerb: Array[Dictionary] = [{}, {}] # the corners of pieces that stand on each of the two kerbs
	var first := _split_true(ring, lines[0], lines[1], 1, on_kerb, 0)
	var second := _split_true(first[0], lines[3], lines[4], 1, on_kerb, 1)
	var road: Array[PackedInt32Array] = [first[1], second[1]]
	var paved: Array[PackedInt32Array] = []
	var rest := second[0]
	for m in 2:
		if walks[m] > 0.0:
			var parts := _split_true(rest, lines[m * 3 + 2], lines[m * 3 + 1], 2, on_kerb, -1)
			rest = parts[0]
			paved.append(parts[1])
	# Is it all as it should be there?
	for piece in road:
		if _area(piece) > 0.1 and not _is(piece, 0):
			return false
	for piece in paved:
		if _area(piece) > 0.1 and not _is(piece, 1):
			return false
	if _area(rest) > 0.1 and not _is(rest, 2):
		return false
	var pieces: Array[PackedInt32Array] = road + paved
	pieces.append(rest)
	_join(pieces, on_kerb)
	road = pieces.slice(0, 2)
	paved = pieces.slice(2, -1)
	rest = pieces[-1]
	for piece in road:
		if _area(piece) > 0.0004:
			_face(piece, 0, hard)
	if level == NEAR: # beside the end of a pavement the ground comes down to the road
		for m in rest.size():
			var a := rest[m]
			var b := rest[(m + 1) % rest.size()]
			for on in on_kerb:
				if on.has(a) and on.has(b) and _up[a] + _up[b] > 0.01:
					_kerb(b, a)
	for piece in paved:
		if _area(piece) <= 0.0004:
			continue
		_face(piece, 1, hard)
		if level != NEAR:
			continue
		for m in piece.size():
			var a := piece[m]
			var b := piece[(m + 1) % piece.size()]
			for on in on_kerb:
				if on.has(a) and on.has(b):
					_kerb(b, a, Island.KERB, Island.KERB)
	if _area(rest) > 0.0004:
		_face(rest, 2, hard)
	_close_sides(q, pieces)
	return true


## Gives every piece the corners that others have on its edges: they are as high as the ground
## is there, and the straight edge beside them is not.
func _join(pieces: Array[PackedInt32Array], on_kerb: Array[Dictionary]) -> void:
	var all := {}
	for ring in pieces:
		for p in ring:
			all[p] = true
	for n in pieces.size():
		var ring := pieces[n]
		if ring.size() < 3:
			continue
		for p: int in all:
			if ring.has(p):
				continue
			for m in ring.size():
				var a := ring[m]
				var b := ring[(m + 1) % ring.size()]
				var way := Vector2(_x[b] - _x[a], _z[b] - _z[a])
				var to := Vector2(_x[p] - _x[a], _z[p] - _z[a])
				var long := way.length()
				if long < 0.01 or absf(way.cross(to)) > 0.002 * long or way.dot(to) < 0.005 * long or way.dot(to) > (long - 0.005) * long:
					continue
				ring.insert(m + 1, p)
				for on in on_kerb:
					if on.has(a) and on.has(b):
						on[p] = true
				break
		pieces[n] = ring


## Closes the sides of a square that was cut at a corner where they are higher or lower than
## those of the squares beside it.
func _close_sides(q: int, pieces: Array[PackedInt32Array]) -> void:
	for side in 4:
		var a: int = [q, q + _w, q, q + 1][side]
		var b: int = [q + 1, q + _w + 1, q + _w, q + _w + 1][side]
		var rim := _rim(a, b)
		if not _open_side(a, b) or not _notched(a, b):
			_close_side(side, a, b, a, b, rim, pieces)
			continue
		# The square on the other side is cut finely there.
		var last := a
		for m in range(1, 5):
			var p := b
			if m < 4:
				p = _new_point(lerpf(_x[a], _x[b], m * 0.25), lerpf(_z[a], _z[b], m * 0.25))
				_on_side(p, a, b, rim, m * 0.25)
			_close_side(side, a, b, last, p, _rim(last, p), pieces)
			last = p


## The same for a part of a side: from one corner to another on the side from `a` to `b`.
func _close_side(side: int, a: int, b: int, from: int, to: int, rim: PackedVector3Array, pieces: Array[PackedInt32Array]) -> void:
	var kerb: float = Island.KERB if level == NEAR else 0.0
	var along := _x if side < 2 else _z
	var across := _z if side < 2 else _x
	var start := along[from]
	var long := along[to] - start
	for n in pieces.size():
		var ring := pieces[n]
		var what := 0 if n < 2 else (1 if n < pieces.size() - 1 else 2)
		if _area(ring) <= 0.0004:
			continue
		for m in ring.size():
			var c := ring[m]
			var d := ring[(m + 1) % ring.size()]
			if absf(across[c] - across[a]) > 0.002 or absf(across[d] - across[a]) > 0.002:
				continue
			var tc := (along[c] - start) / long
			var td := (along[d] - start) / long
			for s in range(1, rim.size()):
				var t0 := maxf(rim[s - 1].x, minf(tc, td))
				var t1 := minf(rim[s].x, maxf(tc, td))
				if (t1 - t0) * long < 0.008:
					continue
				var there := _rim_is(rim, from, to, (t0 + t1) * 0.5)
				var ends := PackedVector3Array()
				var off := 0.0
				for t: float in [t0, t1]:
					var on := _on_rim(rim, t)
					var u := (t - tc) / (td - tc)
					var other := on.x + (0.0 if there == 0 else (kerb if there == 1 else on.y))
					var mine := lerpf(_y[c], _y[d], u) + (0.0 if what == 0 else (kerb if what == 1 else lerpf(_up[c], _up[d], u)))
					off += mine - other
					var x := start + t * long if side < 2 else across[a]
					var z := across[a] if side < 2 else start + t * long
					ends.append(Vector3(x, minf(mine, other), z))
					ends.append(Vector3(x, maxf(mine, other), z))
				if absf(off) < 0.003:
					continue
				var step := absf(off) > 0.1 # a kerb; else it is only to close a crack, and looks like what lies beside it
				var top := there if step and off < 0.0 else what
				var col := MeshKit.hex("a9a79d" if step else STONE)
				col.a = 0.45 if step else 0.5
				if top == 0:
					col = _asphalt(isl.edge_cls[maxi(_road[a], 0)])
				elif top == 2:
					col = _nature(ends[0].x, ends[0].z, _nrm[a].y, _d0[a], _road[a], false)
				# It is seen from where the ground is lower.
				if (off > 0.0) == (side == 0 or side == 3):
					k.quad(ends[0], ends[1], ends[3], ends[2], col)
				else:
					k.quad(ends[0], ends[2], ends[3], ends[1], col)
				k.glow.append_array(PackedFloat32Array([_lit[a], _lit[a], _lit[a], _lit[a]]))
				if top != 1 or not step:
					for v in range(k.n.size() - 4, k.n.size()):
						k.n[v] = _nrm[a]


## Whether both squares beside a side look for a kerb that comes in over it and goes out again,
## or for a strip of land between two roads that run beside each other (_cell and _two_roads).
func _open_side(a: int, b: int) -> bool:
	if (_d0[a] < 0.0) != (_d0[b] < 0.0) or absf(_d0[a]) + absf(_d0[b]) > G:
		return false
	if not (_past_a_crossing(a) and _past_a_crossing(b)):
		return true
	if _d0[a] >= 0.0 or _road[a] == _road[b]:
		return false
	var x := (_x[a] + _x[b]) * 0.5
	var z := (_z[a] + _z[b]) * 0.5
	var out := Vector2(0.0, G * 0.5) if _z[a] == _z[b] else Vector2(G * 0.5, 0.0)
	for way: float in [-1.0, 1.0]:
		var mid := Vector2(x, z) + out * way
		_probe(mid.x, mid.y, _square_at(mid.x, mid.y), _y[a])
		if p_d0 <= -1.6:
			return false
	return true


## Cuts a square at a corner along a straight line, as _split does. But on the sides of the
## square the cut goes where the square next to it has it: in a bend the straight line is a
## little off there, and the kerb would gape. Remembers which corners stand on which kerb.
func _split_true(ring: PackedInt32Array, at: Vector2, way: Vector2, what: int, on_kerb: Array[Dictionary], mine: int) -> Array[PackedInt32Array]:
	var known := _x.size()
	var parts := _split(ring, at, way, what)
	for m in parts[0].size():
		var p := parts[0][m]
		if mine >= 0 and absf((_x[p] - at.x) * way.x + (_z[p] - at.y) * way.y) < 0.006:
			on_kerb[mine][p] = true
		if p < known:
			continue
		# Between which corners it was made.
		var n := ring.size()
		for r in n:
			var a := ring[r]
			var b := ring[(r + 1) % n]
			var long := Vector2(_x[b] - _x[a], _z[b] - _z[a])
			var to := Vector2(_x[p] - _x[a], _z[p] - _z[a])
			if absf(long.cross(to)) > 0.0005 * long.length() or to.dot(long) < 0.0 or to.length_squared() > long.length_squared():
				continue
			for on in on_kerb:
				if on.has(a) and on.has(b):
					on[p] = true
			_to_side(p, a, b, what == 1)
			break
	return parts


## Moves a new corner on the side of a square to where the kerb (or the far side of the
## pavement) really crosses that side.
func _to_side(p: int, a: int, b: int, kerb: bool) -> void:
	var along_x := absf(_z[a] - _z[b]) < 0.0001
	if not along_x and absf(_x[a] - _x[b]) > 0.0001:
		return
	var i := (_x[p] - x0) / G + 1.0
	var j := (_z[p] - z0) / G + 1.0
	if absf((j if along_x else i) - roundf(j if along_x else i)) > 0.0001:
		return
	var from := int(floorf(i)) + roundi(j) * _w if along_x else roundi(i) + int(floorf(j)) * _w
	var to := from + (1 if along_x else _w)
	var by := _d0 if kerb else _d1
	if (by[from] < 0.0) == (by[to] < 0.0) or by[from] == 0.0 or by[to] == 0.0:
		return
	var t := _where(from, to, by[from], by[to], kerb)
	var x := lerpf(_x[from], _x[to], t)
	var z := lerpf(_z[from], _z[to], t)
	var off := absf(x - _x[p]) + absf(z - _z[p])
	var low := minf(_x[a], _x[b]) if along_x else minf(_z[a], _z[b])
	var high := maxf(_x[a], _x[b]) if along_x else maxf(_z[a], _z[b])
	if off < 0.0005 or off > 0.6 or (x if along_x else z) < low + 0.002 or (x if along_x else z) > high - 0.002:
		return
	_x[p] = x
	_z[p] = z
	_y[p] = isl.look(x, z, -1e9).x
	if kerb:
		_kerb_at(p)


## Whether a piece is all road (0), pavement (1) or neither (2): its corners and its middle.
func _is(piece: PackedInt32Array, what: int) -> bool:
	var x := 0.0
	var z := 0.0
	for q in piece:
		x += _x[q]
		z += _z[q]
		if not _so(_d0[q], _d1[q], what):
			return false
	x /= piece.size()
	z /= piece.size()
	_probe(x, z, _square_at(x, z), _y[piece[0]])
	return _so(p_d0, p_d1, what)


static func _so(d0: float, d1: float, what: int) -> bool:
	return d0 < 0.12 if what == 0 else (d0 > -0.12 and d1 < 0.12 if what == 1 else d0 > -0.12 and d1 > -0.12)


## Whether any of it lies between the kerb and the end of a pavement.
func _walks(ring: PackedInt32Array) -> bool:
	for q in ring:
		if _d1[q] < _d0[q] - 0.25 and _d1[q] < 0.0:
			return true
	return false


## Cuts a polygon where a number is 0. Gives back what lies below and what above.
func _cut(ring: PackedInt32Array, by: PackedFloat32Array, kerb: bool) -> Array[PackedInt32Array]:
	var low := PackedInt32Array()
	var high := PackedInt32Array()
	var ends := PackedInt32Array()
	var n := ring.size()
	for m in n:
		var a := ring[m]
		var b := ring[(m + 1) % n]
		var da := by[a]
		var db := by[b]
		if da < 0.0:
			low.append(a)
		else:
			high.append(a)
		if (da < 0.0) != (db < 0.0):
			if da == 0.0 or db == 0.0: # a corner of the grid that stands on it
				var on := a if da == 0.0 else b
				if low.is_empty() or low[-1] != on:
					low.append(on)
				if ends.is_empty() or ends[-1] != on:
					ends.append(on)
				continue
			var p := _between(a, b, _where(a, b, da, db, kerb), kerb)
			low.append(p)
			high.append(p)
			ends.append(p)
	if kerb and level == NEAR and ends.size() == 2 and (_up[ends[0]] > 0.01 or _up[ends[1]] > 0.01):
		# The kerb: `ends` run along it the way the low part goes round.
		var first_out := by[ring[0]] < 0.0
		var a := ends[0] if first_out else ends[1]
		var b := ends[1] if first_out else ends[0]
		if (_d1[a] < 0.0) != (_d1[b] < 0.0): # the pavement ends on the way
			var stop := _between(a, b, _part(_d1[a], _d1[b]), false)
			_kerb(a, stop)
			_kerb(stop, b)
		else:
			_kerb(a, b)
	return [low, high]


## How far along from one corner to another the edge of the road lies, or that of its
## pavement. Where they belong to different roads it has to be looked for.
func _where(a: int, b: int, da: float, db: float, kerb: bool) -> float:
	if not _known.is_empty():
		if _known.has(Vector3i(a, b, int(kerb))):
			return _known[Vector3i(a, b, int(kerb))]
		if _known.has(Vector3i(b, a, int(kerb))):
			return 1.0 - _known[Vector3i(b, a, int(kerb))]
	var least := 0.01 / maxf(absf(_x[a] - _x[b]) + absf(_z[a] - _z[b]), 0.1) # as near to a corner in a big square as in a small one
	if _road[a] == _road[b] and (level == MID or _on_the_straight(a, b)):
		return clampf(da / (da - db), least, 1.0 - least)
	if _x[a] > _x[b] or _x[a] == _x[b] and _z[a] > _z[b]: # the same from both sides
		return 1.0 - _where(b, a, db, da, kerb)
	var t0 := 0.0
	var t1 := 1.0
	var t := 0.5
	for turn in (7 if level == NEAR else 2):
		t = clampf(t0 + (t1 - t0) * da / (da - db), t0 + (t1 - t0) * 0.005, t1 - (t1 - t0) * 0.005)
		var x := lerpf(_x[a], _x[b], t)
		var z := lerpf(_z[a], _z[b], t)
		_probe(x, z, _square_at(x, z), lerpf(_y[a], _y[b], t))
		var d := p_d0 if kerb else p_d1
		if absf(d) < 0.004:
			break
		if (d < 0.0) == (da < 0.0):
			t0 = t
			da = d
			db *= 0.6 # so that both ends come nearer
		else:
			t1 = t
			db = d
			da *= 0.6
	return clampf(t, least, 1.0 - least)


## Whether the road beside both of two corners runs straight, so that nothing has to be looked for.
func _on_the_straight(a: int, b: int) -> bool:
	var p := _at_point[a]
	if p != _at_point[b] or _road[a] < 0 or _u[a] * _u[b] <= 0.0 or not _past_a_crossing(a) or not _past_a_crossing(b):
		return false
	return minf(_s[a], _s[b]) > st.s_at[p] + 0.1 and maxf(_s[a], _s[b]) < st.s_at[p + 1] - 0.1


func _past_a_crossing(q: int) -> bool:
	var e := _road[q]
	return e == -1 or e >= 0 and _s[q] > st.begins[e] + 5.0 and _s[q] < st.ends[e] - 5.0


static func _square_at(x: float, z: float) -> int:
	return clampi(int((z + Island.HALF) / Island.STEP), 0, Island.M - 1) * Island.M + clampi(int((x + Island.HALF) / Island.STEP), 0, Island.M - 1)


## How far it is from one number to where 0 is on the way to another.
static func _part(from: float, to: float) -> float:
	return clampf(from / (from - to), 0.02, 0.98)


func _kerb(a: int, b: int, high_a := _up[a], high_b := _up[b]) -> void:
	var pa := Vector3(_x[a], _y[a], _z[a])
	var pb := Vector3(_x[b], _y[b], _z[b])
	var col := MeshKit.hex("a9a79d")
	col.a = 0.45
	k.quad(pb, pa, pa + Vector3(0, high_a, 0), pb + Vector3(0, high_b, 0), col)
	k.glow.append_array(PackedFloat32Array([_lit[b] * 0.7, _lit[a] * 0.7, _lit[a], _lit[b]]))


## A new corner on the line between two others.
func _between(a: int, b: int, t: float, kerb: bool) -> int:
	var x := lerpf(_x[a], _x[b], t)
	var z := lerpf(_z[a], _z[b], t)
	_x.append(x)
	_z.append(z)
	var road := _road[a] if absf(_d0[a]) < absf(_d0[b]) else _road[b]
	var point := _at_point[a] if t < 0.5 else _at_point[b]
	var u := lerpf(_u[a], _u[b], t)
	var s := lerpf(_s[a], _s[b], t)
	var out := lerpf(_d1[a], _d1[b], t) if kerb else 0.0
	if _road[a] != _road[b] or kerb and absf(_d1[a] - _d0[a] - _d1[b] + _d0[b]) > 0.1:
		_probe(x, z, _square_at(x, z), lerpf(_y[a], _y[b], t))
		if kerb: # half way between two roads tells nothing about either
			out = p_d1
		if p_road != -1 and _road[a] != _road[b]:
			road = p_road
			point = p_point
			u = p_u
			s = p_s
	# Along the kerb, and along the far side of a pavement: whichever road that belongs to,
	# it is as high there as the pavement is.
	if kerb and absf(out) < 0.25: # less than that is no pavement, but a corner next to the line
		out = 0.004 # just outside, so that where pavement begins is looked for from here
	if out < 0.0 and _road[a] != _road[b] and road >= 0 and Island.ROAD_WALK[isl.edge_cls[road]] == 0.0 and _under[a] + _under[b] > 0:
		out = 0.004 # the pavement of a street that passes below
	var up := Island.KERB if level == NEAR and (out < 0.0 or not kerb) else 0.0
	# On the edge itself, seen from the road.
	var y := isl.look(x, z, -1e9).x
	var by := 1 if _under[a] == 1 or _under[b] == 1 else 0
	if by == 1:
		var deck := _deck_over(x, z, y)
		if deck < 1e8:
			y = minf(y, deck - (0.08 if deck < y else 0.06))
			by = 2
			up = 0.0
	_y.append(y)
	_under.append(by)
	_up.append(up)
	_nrm.append(_nrm[a].lerp(_nrm[b], t).normalized())
	_d0.append(0.0 if kerb else lerpf(_d0[a], _d0[b], t))
	_d1.append(out)
	_road.append(road)
	_at_point.append(point)
	_u.append(u)
	_s.append(s)
	_lit.append(lerpf(_lit[a], _lit[b], t))
	return _x.size() - 1


## How far a place lies beyond the end of a piece of road; less than 0 beside it.
func _past(s: int, x: float, z: float) -> float:
	var long := sqrt(1.0 / isl._sinv[s])
	var along := ((x - isl._sx[s]) * isl._sdx[s] + (z - isl._sz[s]) * isl._sdz[s]) / long
	return maxf(-along, along - long)


## How high the bridge above a place is; large where there is none. `y` is how high the
## ground is there, on which a bridge lies at its ends.
func _deck_over(x: float, z: float, y: float) -> float:
	var c := clampi(int((z + Island.HALF) / Island.STEP), 0, Island.M - 1) * Island.M + clampi(int((x + Island.HALF) / Island.STEP), 0, Island.M - 1)
	var top := 1e9
	for n in range(isl._first[c], isl._first[c + 1]):
		var s := isl._segs[n]
		if isl._sdeck[s] == 0:
			continue
		var px := x - isl._sx[s]
		var pz := z - isl._sz[s]
		var t := clampf((px * isl._sdx[s] + pz * isl._sdz[s]) * isl._sinv[s], 0.0, 1.0)
		px -= isl._sdx[s] * t
		pz -= isl._sdz[s] * t
		var out := isl._sout[s] + 0.3
		var past := _past(s, x, z)
		if px * px + pz * pz - maxf(past, 0.0) ** 2 < out * out and past < DECK_OVER[isl.edge_cls[isl.seg_edge[s]]] - 1.0:
			top = minf(top, isl._sy[s] + isl._sdy[s] * t)
			if past > 0.0:
				top = minf(top, y)
	return top


## One piece of the ground: 0 road, 1 pavement, 2 whatever lies beyond.
func _face(ring: PackedInt32Array, what: int, hard: bool) -> void:
	var n := ring.size()
	if n < 3:
		return
	if what == 0:
		_roadway(ring)
		return
	if what == 1:
		_sidewalk(ring)
		return
	var from := k.v.size()
	for q in ring:
		k.v.append(Vector3(_x[q], _y[q] + _up[q], _z[q]))
		k.n.append(_nrm[q])
		k.glow.append(_lit[q])
		_cover = 0.0
		k.c.append(_nature(_x[q], _z[q], _nrm[q].y, _d0[q], _road[q], hard))
		k.uv.append(Vector2(_cover, 0))
		k.uv2.append(Vector2.ZERO)
	_fan(from, n)


# ------------------------------------------------------------ sidewalks

const STONE := "9a988f"

## A piece of pavement. Its slabs lie square to the kerb of the road it belongs to; where
## those of two roads meet, it is cut along the line between them.
func _sidewalk(ring: PackedInt32Array) -> void:
	var one := _road[ring[0]]
	for q in ring:
		if _road[q] != one:
			one = -1
			break
	if one >= 0:
		_slabs(ring, one)
		return
	var nodes := PackedInt32Array()
	for q in ring:
		var r := _road[q]
		if r == -1:
			continue
		var e := r if r >= 0 else -2 - r
		for n: int in [isl.edge_a[e], isl.edge_b[e]]:
			if not nodes.has(n) and Vector2(isl.node_x[n] - _x[q], isl.node_z[n] - _z[q]).length_squared() < 45.0 * 45.0:
				nodes.append(n)
	var parts: Array[PackedInt32Array] = [ring]
	for n in (nodes if level == NEAR else PackedInt32Array()):
		for seam in st.seams_of(n):
			var next: Array[PackedInt32Array] = []
			for part in parts:
				if _on_seam(part, seam):
					for half in _split(part, Vector2(seam.x, seam.y), Vector2(-seam.w, seam.z), 3):
						if _area(half) > 0.0004:
							next.append(half)
				else:
					next.append(part)
			parts = next
	for part in parts:
		var x := 0.0
		var z := 0.0
		for q in part:
			x += _x[q] / part.size()
			z += _z[q] / part.size()
		_probe(x, z, _square_at(x, z), _y[part[0]])
		var whose := p_road
		if whose >= 0 and Island.ROAD_WALK[isl.edge_cls[whose]] == 0.0: # a freeway exit has none, it belongs to the street it meets
			var best := 1e9
			for n in nodes:
				for e in st._graph.edges_at(n):
					var on := st.along(e, x, z) if Island.ROAD_WALK[isl.edge_cls[e]] > 0.0 else PackedFloat32Array()
					if not on.is_empty() and absf(on[0]) - Island.ROAD_HALF[isl.edge_cls[e]] < best:
						best = absf(on[0]) - Island.ROAD_HALF[isl.edge_cls[e]]
						whose = e
		_slabs(part, whose)


## Whether the line from the corner of a kerb outwards passes through a piece.
func _on_seam(ring: PackedInt32Array, seam: Vector4) -> bool:
	var n := ring.size()
	for m in n:
		var a := Vector2(_x[ring[m]] - seam.x, _z[ring[m]] - seam.y)
		var b := Vector2(_x[ring[(m + 1) % n]] - seam.x, _z[ring[(m + 1) % n]] - seam.y)
		var way := Vector2(seam.z, seam.w)
		var da := way.cross(a)
		var db := way.cross(b)
		if (da > 0.004 and db < -0.004 or da < -0.004 and db > 0.004) and way.dot(a.lerp(b, da / (da - db))) > -0.02:
			return true
	return false


## The part of a pavement that belongs to one road; below -1 to the place at its end where
## one turns round.
func _slabs(ring: PackedInt32Array, r: int) -> void:
	if r == -1 or r < 0 and level != NEAR:
		_stones(ring, PackedVector2Array(), Vector2.ZERO)
		return
	var e := r if r >= 0 else -2 - r
	var walk: float = Island.ROAD_WALK[isl.edge_cls[e]]
	var mx := 0.0
	var mz := 0.0
	for q in ring:
		mx += _x[q] / ring.size()
		mz += _z[q] / ring.size()
	var uv := PackedVector2Array()
	if r < 0: # round and round, counted from where the street does not come in
		var n := isl.edge_a[e]
		if Vector2(isl.node_x[n] - mx, isl.node_z[n] - mz).length() > Vector2(isl.node_x[isl.edge_b[e]] - mx, isl.node_z[isl.edge_b[e]] - mz).length():
			n = isl.edge_b[e]
		var p := isl.edge_first[e] if n == isl.edge_a[e] else isl.edge_first[e + 1] - 1
		var away := Vector2(isl.pt_x[p], isl.pt_z[p])
		p += 1 if n == isl.edge_a[e] else -1
		away = away - Vector2(isl.pt_x[p], isl.pt_z[p])
		# They come out even where the pavement of the street begins.
		var half_way := PI - asin(Island.ROAD_HALF[isl.edge_cls[e]] / Island.BULB)
		var many := roundf(half_way * (Island.BULB + walk * 0.5) / Streets.slab_of(walk))
		var lean := acos(Island.ROAD_HALF[isl.edge_cls[e]] / Island.BULB) * 0.5 # how far the seam between them leans from the way out
		for q in ring:
			var off := Vector2(_x[q] - isl.node_x[n], _z[q] - isl.node_z[n])
			var to_seam := half_way - lean + asin(minf(Island.BULB / off.length(), 1.0) * sin(lean))
			uv.append(Vector2(off.length() - Island.BULB, away.angle_to(off) / to_seam * many + 32.0))
		_stones(ring, uv, Vector2(1.0, walk))
		return
	var known := true # whether all its corners know already where along the road they are
	for q in ring:
		known = known and _road[q] == e and _u[q] != 0.0
	var on := PackedFloat32Array() if known else st.along(e, mx, mz)
	if on.is_empty() and not known or walk == 0.0:
		_stones(ring, PackedVector2Array(), Vector2.ZERO)
		return
	var side := signf(_u[ring[0]] if known else on[0])
	var half: float = Island.ROAD_HALF[isl.edge_cls[e]]
	var lay := st.walk_of(e, side > 0.0)
	if level != NEAR and lay.green.is_empty(): # from there one sees no grooves
		_stones(ring, PackedVector2Array(), Vector2.ZERO)
		return
	# Where grass begins or ends in it, it is cut.
	var parts: Array[PackedInt32Array] = [ring]
	if not lay.green.is_empty():
		var least := 1e9
		var most := -1e9
		for q in ring:
			var s := _on_walk(q, e, side, half, on).y
			least = minf(least, s)
			most = maxf(most, s)
		for g in lay.green:
			for s: float in [g.x, g.y]:
				if s <= least + 0.01 or s >= most - 0.01:
					continue
				if on.is_empty():
					on = st.along(e, mx, mz)
					if on.is_empty():
						continue
				var way := Vector2(on[4], on[5])
				var next: Array[PackedInt32Array] = []
				var at := Vector2(on[2], on[3]) + way * (s - on[1])
				for part in parts:
					for piece in _split(part, at, way, 3):
						if _area(piece) > 0.0004:
							next.append(piece)
				parts = next
	for part in parts:
		uv = PackedVector2Array()
		var mid := 0.0
		for q in part:
			var at := _on_walk(q, e, side, half, on)
			mid += at.y / part.size()
			uv.append(Vector2(at.x, lay.number(at.x, at.y)))
		var green := false
		for g in lay.green:
			green = green or mid > g.x and mid < g.y
		_stones(part, uv, Vector2(2.0 if green else 1.0, walk))


## Where on the pavement of a road a corner lies: metres out from the kerb and along it. `on`
## is what Streets.along knows about a place nearby; a corner that lies on the road's own
## count does without.
func _on_walk(q: int, e: int, side: float, half: float, on: PackedFloat32Array) -> Vector2:
	if _road[q] == e and _u[q] != 0.0:
		return Vector2(absf(_u[q]) - half, st.fanned(e, _at_point[q], _x[q], _z[q]))
	return Vector2(Vector2(on[4], on[5]).cross(Vector2(_x[q] - on[2], _z[q] - on[3])) * side - half, st.fanned(e, int(on[6]), _x[q], _z[q]))


## What the shader needs to draw slabs: UV is metres from the kerb and the number of slabs
## along it, UV2 is 1, or 2 where grass grows by the kerb, and how wide the pavement is. The
## colour is that of the grass.
func _stones(ring: PackedInt32Array, uv: PackedVector2Array, tag: Vector2) -> void:
	var from := k.v.size()
	var col := MeshKit.hex(STONE)
	var nrm := _normal(ring)
	# Small numbers, but the same ones for all squares.
	var base := floorf(uv[0].y / 64.0) * 64.0 if not uv.is_empty() else 0.0
	for m in ring.size():
		var q := ring[m]
		k.v.append(Vector3(_x[q], _y[q] + (Island.KERB if level == NEAR and _under[q] < 2 else 0.0), _z[q]))
		k.n.append(nrm)
		k.glow.append(_lit[q])
		if tag.x > 1.5:
			col = LandColours.at(isl, _x[q], _z[q], 1.0)
		col.a = 0.5
		k.c.append(col)
		k.uv.append(uv[m] - Vector2(0, base) if not uv.is_empty() else Vector2.ZERO)
		k.uv2.append(tag)
	_fan(from, ring.size())


## Where a tree stands in pavement a round piece of it is left out, with earth and a ring of
## stone; and where it stands in grass by the kerb there is bare earth round its foot.
func _tree_pits() -> void:
	const SIDES := 14
	var earth := MeshKit.hex("6f5a41")
	earth.a = 0.0
	var stone := MeshKit.hex("85837b")
	stone.a = 0.45
	for j in range(int((z0 + Island.HALF) / Island.CELL), int((z0 + size + Island.HALF) / Island.CELL)):
		for i in range(int((x0 + Island.HALF) / Island.CELL), int((x0 + size + Island.HALF) / Island.CELL)):
			for t in isl._planted[j * Island.CELLS + i]:
				var kind := isl.tree_kind[t]
				if kind == Island.T_BUSH or kind == Island.T_BOULDER:
					continue
				var x := isl.tree_x[t]
				var z := isl.tree_z[t]
				_probe(x, z, _square_at(x, z), isl.look(x, z, -1e9).x)
				var on_walk := p_d0 > 0.0 and p_d1 < 0.0
				var hard: bool = LandColours.HARD[isl.use_at(x, z)] > 0.5 and not LandColours.is_tarmac(isl.use_at(x, z))
				if not on_walk and not (hard and p_d1 >= 0.0) or p_deck > -1e8:
					continue
				var r := 0.8
				var ringed := true
				if on_walk:
					r = clampf(p_d0 - 0.13, 0.3, 0.62)
					if p_road >= 0:
						for g in st.walk_of(p_road, p_u > 0.0).green:
							if p_s > g.x and p_s < g.y:
								ringed = false
								r = minf(r, 0.5)
				var y := isl.ground(x, z, -1e9).x
				var dx := (isl.ground(x + 0.4, z, y + 0.5).x - isl.ground(x - 0.4, z, y + 0.5).x) / 0.8
				var dz := (isl.ground(x, z + 0.4, y + 0.5).x - isl.ground(x, z - 0.4, y + 0.5).x) / 0.8
				if absf(dx) + absf(dz) > 0.6:
					dx = 0.0
					dz = 0.0
				var up := Vector3(-dx, 1.0, -dz).normalized()
				var lit := _lit[clampi(roundi((z - z0) / G) + 1, 0, _w - 1) * _w + clampi(roundi((x - x0) / G) + 1, 0, _w - 1)]
				var from := k.v.size()
				for ring in (4 if ringed else 2):
					for m in SIDES:
						var a := TAU * m / SIDES
						var out: float = [0.0, r, r, r + 0.07][ring] if ringed else [0.0, r * (0.88 + 0.12 * sin(a * 3.0 + t))][ring]
						var ox := cos(a) * out
						var oz := sin(a) * out
						k.v.append(Vector3(x + ox, y + dx * ox + dz * oz + 0.012, z + oz))
						k.n.append(up)
						var c := stone if ring > 1 else (earth if ring == 1 else earth.darkened(0.25))
						c.a = 0.45 if ring > 1 else 0.0
						k.c.append(c)
						k.uv.append(Vector2.ZERO)
						k.uv2.append(Vector2(13.0, 0.0))
						k.glow.append(lit)
				for ring in ([0, 2] if ringed else [0]):
					for m in SIDES:
						var a: int = from + ring * SIDES + m
						var b: int = from + ring * SIDES + (m + 1) % SIDES
						k.idx.append_array(PackedInt32Array([a, a + SIDES, b, b, a + SIDES, b + SIDES]))


func _fan(from: int, n: int) -> void:
	for m in range(1, n - 1):
		k.idx.append(from)
		k.idx.append(from + m + 1)
		k.idx.append(from + m)


## Which way a piece of ground faces.
func _normal(ring: PackedInt32Array) -> Vector3:
	var p := Vector3(_x[ring[0]], _y[ring[0]], _z[ring[0]])
	var sum := Vector3.ZERO
	for m in range(1, ring.size() - 1):
		var a := ring[m]
		var b := ring[m + 1]
		sum += (Vector3(_x[a], _y[a], _z[a]) - p).cross(Vector3(_x[b], _y[b], _z[b]) - p)
	return sum.normalized() if sum.y > 0.0001 else Vector3.UP


## A piece of roadway. Between its crossings it belongs to one road. At a crossing it is cut
## along the straight lines where the roads that meet there begin, and what is left in the
## middle has the asphalt of the greatest of them and nothing painted on it.
func _roadway(ring: PackedInt32Array) -> void:
	var one := _road[ring[0]]
	var plain := one < 0
	for q in ring:
		if _road[q] != one:
			plain = false
			one = -1
			break
		if one >= 0 and (_s[q] <= st.begins[one] + st.bent[one * 2] * 8.0 or _s[q] >= st.ends[one] - st.bent[one * 2 + 1] * 8.0):
			one = -1
			break
	if one >= 0 and isl.edge_cls[one] != Island.PIER:
		if st.ridge[one] < 0.0:
			_paint(ring, one, _asphalt(isl.edge_cls[one]), PackedFloat32Array())
		else:
			_paint_short(ring, one)
		return
	if plain or one >= 0: # where one turns round; and the planks of a pier lie on the street that leads to it
		var e := _road[ring[0]] if one >= 0 else -2 - _road[ring[0]]
		_paint(ring, -1, _asphalt(isl.edge_cls[e] if e >= 0 and isl.edge_cls[e] != Island.PIER else Island.STREET), PackedFloat32Array())
		return
	# All the roads that may have a part of it, and the crossing it belongs to.
	var roads := PackedInt32Array()
	var node := -1
	for q in ring:
		var e := _road[q] if _road[q] >= 0 else -2 - _road[q]
		if e < 0:
			continue
		if not roads.has(e):
			roads.append(e)
		var last := _s[q] > st.long[e] * 0.5 if _road[q] >= 0 else st._graph.ways_at(isl.edge_b[e]) == 1
		if _road[q] >= 0 and _s[q] > st.begins[e] + 8.0 and _s[q] < st.ends[e] - 8.0:
			continue
		var n := isl.edge_b[e] if last else isl.edge_a[e]
		if n != node:
			node = n
			for f in st._graph.edges_at(n):
				if not roads.has(f):
					roads.append(f)
	var by_rank := Array(roads)
	by_rank.sort_custom(func(a: int, b: int) -> bool:
		var ra := RoadGraph.RANK[isl.edge_cls[a]]
		var rb := RoadGraph.RANK[isl.edge_cls[b]]
		return ra > rb if ra != rb else a < b)
	var rest: Array[PackedInt32Array] = [ring]
	for e: int in by_rank:
		if isl.edge_cls[e] == Island.PIER or st.ends[e] - st.begins[e] < 0.5:
			continue
		var next: Array[PackedInt32Array] = []
		for piece in rest:
			_take(piece, e, next)
		rest = next
	var col := _asphalt(st.main[node] if node >= 0 else (isl.edge_cls[by_rank[0]] if not by_rank.is_empty() else Island.STREET))
	var dirt := node >= 0 and st.main[node] == Island.TRACK
	for piece in rest:
		_paint(piece, -1, col, PackedFloat32Array(), dirt)


## Paints the part of a piece of roadway that is this road, and leaves the others to `rest`.
func _take(piece: PackedInt32Array, e: int, rest: Array[PackedInt32Array]) -> void:
	var mx := 0.0
	var mz := 0.0
	for q in piece:
		mx += _x[q]
		mz += _z[q]
	mx /= piece.size()
	mz /= piece.size()
	var on := st.along(e, mx, mz)
	var half: float = Island.ROAD_HALF[isl.edge_cls[e]] + 0.2
	if on.is_empty() or absf(on[0]) > half + 4.5 or on[1] < st.begins[e] - 6.0 or on[1] > st.ends[e] + 6.0:
		rest.append(piece)
		return
	var lines: Array[Vector2] = []
	if on[1] < st.begins[e] + 12.0:
		lines.append(st.cut_at[e * 2])
		lines.append(st.cut_way[e * 2])
	if on[1] > st.ends[e] - 12.0:
		lines.append(st.cut_at[e * 2 + 1])
		lines.append(st.cut_way[e * 2 + 1])
	var right := Vector2(-on[5], on[4])
	var ends := lines.size()
	for side: float in [1.0, -1.0]:
		lines.append(Vector2(on[2], on[3]) + right * side * half)
		lines.append(-right * side)
	var mine := piece
	var others: Array[PackedInt32Array] = []
	for m in range(0, lines.size(), 2):
		var parts := _split(mine, lines[m], lines[m + 1])
		if _area(parts[0]) < 0.0004:
			rest.append(piece)
			return
		var out := _area(parts[1])
		# Beside it there is seldom anything but the bit of a kerb.
		if out < 0.0004 or m >= ends and out < 0.4:
			continue
		mine = parts[0]
		others.append(parts[1])
	rest.append_array(others)
	if st.ridge[e] >= 0.0:
		_paint_short(mine, e)
		return
	var col := _asphalt(isl.edge_cls[e])
	for last in 2:
		var c := e * 2 + last
		if st.bent[c] == 0 or absf(on[1] - (st.ends[e] if last == 1 else st.begins[e])) > 14.0:
			continue
		# The stripes and the line where one waits are straight, however the road goes on.
		var way := st.cut_way[c]
		var parts := _split(mine, st.cut_at[c] + way * STRIPES, -way)
		if parts[0].size() > 2 and _area(parts[0]) > 0.0004:
			var where := PackedFloat32Array()
			var side := Vector2(-way.y, way.x) * (-1.0 if last == 1 else 1.0)
			for q in parts[0]:
				var d := Vector2(_x[q], _z[q]) - st.cut_at[c]
				where.append(d.dot(side))
				where.append(st.ends[e] - d.dot(way) if last == 1 else st.begins[e] + d.dot(way))
			_paint(parts[0], e, col, where)
		mine = parts[1]
		if mine.size() < 3 or _area(mine) <= 0.0004:
			return
	var there := _places(mine, e)
	for m in range(1, there.size(), 2):
		there[m] = clampf(there[m], st.begins[e] + st.bent[e * 2] * STRIPES, st.ends[e] - st.bent[e * 2 + 1] * STRIPES)
	_paint(mine, e, col, there)


## Where on a road the corners of a piece of it are, for _paint.
func _places(ring: PackedInt32Array, e: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for q in ring:
		var here := st.along(e, _x[q], _z[q])
		out.append(here[0] if here.size() > 0 else _u[q])
		out.append(here[1] if here.size() > 0 else _s[q])
	return out


## A piece of a road so short that the markings of its two crossings meet: they are cut
## apart in the middle, or else they would run into each other.
func _paint_short(ring: PackedInt32Array, e: int) -> void:
	var mid := st.on(e, st.ridge[e])
	for part in _split(ring, Vector2(mid[0].x, mid[0].z), mid[1]):
		if part.size() > 2 and _area(part) > 0.0004:
			_paint(part, e, _asphalt(isl.edge_cls[e]), _places(part, e))


## A piece of roadway with one asphalt. `where` is how far to the right of the road's middle
## and how far along it every corner lies, if the grid does not know that.
func _paint(ring: PackedInt32Array, e: int, col: Color, where: PackedFloat32Array, dirt := false) -> void:
	var n := ring.size()
	if n < 3:
		return
	var from := k.v.size()
	var nrm := _normal(ring)
	var tag := 0.0
	if e >= 0:
		var s := 0.0
		for m in n:
			s += _s[ring[m]] if where.is_empty() else where[m * 2 + 1]
		tag = _tag(e, s / n)
	for m in n:
		var q := ring[m]
		k.v.append(Vector3(_x[q], _y[q], _z[q]))
		k.n.append(nrm)
		k.glow.append(_lit[q])
		k.c.append(col)
		if e >= 0:
			var s := _s[q] if where.is_empty() else where[m * 2 + 1]
			k.uv.append(Vector2(_u[q] if where.is_empty() else where[m * 2], _along(e, s)))
			k.uv2.append(Vector2(tag, _to_crossing(e, s)))
		else:
			# Where tracks meet it is all driven bare, as their ruts are.
			k.uv.append(Vector2(1.15, 0.0) if dirt else Vector2.ZERO)
			k.uv2.append(Vector2(Island.TRACK + 1, 5.0) if dirt else Vector2.ZERO)
	_fan(from, n)


## What the shader is told about a road: its class plus one, and a quarter more where the
## nearer crossing is the one at its end, for there one waits on the other side.
func _tag(e: int, s: float) -> float:
	return isl.edge_cls[e] + 1.0 + (0.25 if st.long[e] - s - st.back_b[e] < s - st.back_a[e] else 0.0)


## Cuts a polygon along a straight line: what lies on the side it points to, and the rest.
## The line is just one on a roadway (0), a kerb (1) or the far side of a pavement (2).
func _split(ring: PackedInt32Array, at: Vector2, way: Vector2, what := 0) -> Array[PackedInt32Array]:
	var mine := PackedInt32Array()
	var rest := PackedInt32Array()
	var n := ring.size()
	for m in n:
		var a := ring[m]
		var b := ring[(m + 1) % n]
		var da := (_x[a] - at.x) * way.x + (_z[a] - at.y) * way.y
		var db := (_x[b] - at.x) * way.x + (_z[b] - at.y) * way.y
		if absf(da) < 0.004:
			mine.append(a)
			rest.append(a)
			continue
		(mine if da > 0.0 else rest).append(a)
		if absf(db) >= 0.004 and (da > 0.0) != (db > 0.0):
			var p := _on_line(a, b, da / (da - db)) if what == 0 else (_on_stone(a, b, da / (da - db)) if what == 3 else _on_edge(a, b, da / (da - db), what))
			mine.append(p)
			rest.append(p)
	return [mine, rest]


## A new corner on the line between two others that are both on the road: exactly as high as
## that line, so that nothing gapes where the square beside it has none.
func _on_line(a: int, b: int, t: float) -> int:
	_x.append(lerpf(_x[a], _x[b], t))
	_z.append(lerpf(_z[a], _z[b], t))
	_y.append(lerpf(_y[a], _y[b], t))
	_lit.append(lerpf(_lit[a], _lit[b], t))
	_up.append(0.0)
	_nrm.append(_nrm[a])
	_d0.append(-1.0)
	_d1.append(-1.0)
	_road.append(_road[a])
	_at_point.append(_at_point[a])
	_u.append(0.0)
	_s.append(0.0)
	_under.append(_under[a])
	return _x.size() - 1


## The same between two corners of a pavement, of which one may lie below a bridge, where no
## kerb is added to the height of the ground.
func _on_stone(a: int, b: int, t: float) -> int:
	var p := _on_line(a, b, t)
	if level == NEAR and (_under[a] > 1) != (_under[b] > 1):
		_under[p] = 1
		_y[p] -= Island.KERB * (1.0 - t if _under[a] > 1 else t)
	return p


## The same on the edge of a road or of its pavement.
func _on_edge(a: int, b: int, t: float, what: int) -> int:
	var p := _between(a, b, t, what == 1)
	_kerb_at(p)
	if what == 2 and level == NEAR:
		_up[p] = Island.KERB
	return p


## Looks up what lies at a new corner on the edge of a road: a kerb only if there is pavement.
func _kerb_at(p: int) -> void:
	_probe(_x[p], _z[p], _square_at(_x[p], _z[p]), _y[p])
	_up[p] = Island.KERB if level == NEAR and p_d1 < minf(p_d0, 0.0) - 0.25 else 0.0
	_d0[p] = p_d0
	_d1[p] = p_d1


func _area(ring: PackedInt32Array) -> float:
	var sum := 0.0
	if ring.size() < 3:
		return sum
	for m in ring.size():
		var a := ring[m]
		var b := ring[(m + 1) % ring.size()]
		sum += (_x[a] - _x[ring[0]]) * (_z[b] - _z[ring[0]]) - (_x[b] - _x[ring[0]]) * (_z[a] - _z[ring[0]])
	return absf(sum) * 0.5


static func _asphalt(cls: int) -> Color:
	var col: Color
	match cls:
		Island.HIGHWAY, Island.RAMP:
			col = MeshKit.hex("73757a")
		Island.TRACK:
			col = MeshKit.hex("96805f")
			col.a = 0.7
			return col
		Island.PIER:
			col = MeshKit.hex("8f8a7e")
		Island.RURAL, Island.LANE:
			col = MeshKit.hex("676b6d")
		_:
			col = MeshKit.hex("5c6164")
	return col


## Metres to where the nearer crossing begins, 40 at most.
func _to_crossing(e: int, s: float) -> float:
	return minf(minf(s - st.back_a[e], st.long[e] - s - st.back_b[e]), st.most[e])


## Metres along a road for its markings, which repeat every 12 m. Counted from near by,
## because the numbers of a square have to stay small, see MeshKit.to_mesh.
func _along(e: int, s: float) -> float:
	if not _from.has(e):
		_from[e] = floorf(s / 12.0) * 12.0
	return s - _from[e]


# ------------------------------------------------------------ bridges

func _bridges() -> void:
	var seen := {}
	var n := int(size / Island.STEP)
	var i0 := int((x0 + Island.HALF) / Island.STEP)
	var j0 := int((z0 + Island.HALF) / Island.STEP)
	for j in range(maxi(j0, 0), mini(j0 + n, Island.M)):
		for i in range(maxi(i0, 0), mini(i0 + n, Island.M)):
			var c := j * Island.M + i
			if isl._has_deck[c] == 0:
				continue
			for m in range(isl._first[c], isl._first[c + 1]):
				var s := isl._segs[m]
				if isl._sdeck[s] == 0 or seen.has(s):
					continue
				seen[s] = true
				var x := isl._sx[s] + isl._sdx[s] * 0.5
				var z := isl._sz[s] + isl._sdz[s] * 0.5
				if x >= x0 and z >= z0 and x < x0 + size and z < z0 + size:
					_deck(s)


## One stretch of a bridge, from one point of its road to the next.
func _deck(s: int) -> void:
	var e := isl.seg_edge[s]
	var p := s + e
	var cls := isl.edge_cls[e]
	var half: float = Island.ROAD_HALF[cls]
	var walk: float = Island.ROAD_WALK[cls]
	var out := half + walk + (0.35 if walk == 0.0 else 0.1)
	var a := Vector2(isl.pt_x[p], isl.pt_z[p])
	var b := Vector2(isl.pt_x[p + 1], isl.pt_z[p + 1])
	var d := (b - a).normalized()
	var na := _across(e, p, d)
	var nb := _across(e, p + 1, d)
	var long := a.distance_to(b)
	var ya := isl.pt_y[p]
	var yb := isl.pt_y[p + 1]
	var sa := st.s_at[p]
	# It reaches a little way onto the solid road, so that nothing gapes.
	var over_a := DECK_OVER[cls] if p == isl.edge_first[e] or isl.pt_deck[p - 1] == 0 else 0.0
	var over_b := DECK_OVER[cls] if p + 1 == isl.edge_first[e + 1] - 1 or isl.pt_deck[p + 1] == 0 else 0.0
	if level == FAR:
		over_a = 0.0
		over_b = 0.0
	var stops := PackedFloat32Array()
	if over_a > 0.0:
		stops.append(-over_a / long)
	var parts := 1 if level == FAR else maxi(ceili(long / (8.0 if level == NEAR else 16.0)), 1)
	for m in parts + 1:
		stops.append(float(m) / parts)
	if over_b > 0.0:
		stops.append(1.0 + over_b / long)
	var lines := PackedFloat32Array([-out, -half, half, out]) if walk > 0.0 else PackedFloat32Array([-out, out])
	# Where other roads meet this one, its pavement gives way to their asphalt.
	var ways: Array[Array] = []
	for n: int in [isl.edge_a[e], isl.edge_b[e]]:
		if (st.s_at[p] < 50.0 if n == isl.edge_a[e] else st.long[e] - st.s_at[p + 1] < 50.0):
			for q: Array in st.decked.get(n, []):
				if q[0] != e and absf(q[5] - ya) < 2.5:
					ways.append(q)
	# At a crossing it is cut off as on the ground; and where the nearer end changes.
	for s_now: float in [st.begins[e], st.ends[e], (st.long[e] + st.back_a[e] - st.back_b[e]) * 0.5]:
		var t := (s_now - sa) / long
		if level != FAR and t > stops[0] + 0.001 and t < stops[-1] - 0.001 and not stops.has(t):
			stops.append(t)
	stops.sort()
	var before := PackedVector3Array()
	var last_t := 0.0
	var top := _asphalt(cls)
	var own := cls == Island.PIER or st.ends[e] - st.begins[e] >= 0.5
	var stone := MeshKit.hex("9a988f")
	stone.a = 0.5
	var side := MeshKit.hex("96948c")
	side.a = 0.45
	var up := Vector3(0, Island.KERB, 0)
	var thick := Vector3(0, -1.15 if cls != Island.PIER else -0.7, 0)
	for l: Array in _lamps_of(e): # so that each lights a place of its own
		if l[2] < sa - LAMP_REACH or l[2] > sa + long + LAMP_REACH:
			continue
		for off: float in ([-LAMP_REACH, -9.0, -4.0, 0.0, 4.0, 9.0, LAMP_REACH] if level != FAR else [-LAMP_REACH, -7.0, 0.0, 7.0, LAMP_REACH]):
			var t: float = (l[2] + off - sa) / long
			if t > 0.001 and t < 0.999:
				stops.append(t)
	stops.sort()
	var lit := PackedFloat32Array()
	var lit_was := PackedFloat32Array()
	var lies := 0.012 + 0.004 * (e & 3) # two that cross do not fight over who is seen
	for t in stops:
		var mid := a.lerp(b, t)
		var n := na.lerp(nb, clampf(t, 0.0, 1.0))
		var y := lerpf(ya, yb, clampf(t, 0.0, 1.0))
		if t < 0.0 and p > isl.edge_first[e]:
			var q := a + (Vector2(isl.pt_x[p - 1], isl.pt_z[p - 1]) - a).normalized() * -t * long
			mid = q
			y = isl.ground(q.x, q.y, ya + 1.0).x
		elif t > 1.0 and p + 2 < isl.edge_first[e + 1]:
			var q := b + (Vector2(isl.pt_x[p + 2], isl.pt_z[p + 2]) - b).normalized() * (t - 1.0) * long
			mid = q
			y = isl.ground(q.x, q.y, yb + 1.0).x
		var row := PackedVector3Array()
		for off in lines:
			var c := mid + n * off
			var h := y
			if level != FAR and cls != Island.PIER:
				var g := isl.look(c.x - n.x * signf(off) * 0.4, c.y - n.y * signf(off) * 0.4, y + 1.0)
				if absf(g.x - y) < 1.2:
					h = g.x
			row.append(Vector3(c.x, h + lies, c.y))
		lit = PackedFloat32Array([_lit_on(row[0]), _lit_on(row[-1])])
		if not before.is_empty():
			var s0 := sa + long * last_t
			var s1 := sa + long * t
			var w := lines.size()
			var s_mid := (s0 + s1) * 0.5
			var inside := own and s_mid > st.begins[e] and s_mid < st.ends[e] or cls == Island.PIER
			var tag := func(s_now: float) -> Vector2: return Vector2(_tag(e, s_mid) if inside else 0.0, _to_crossing(e, s_now) if inside else 0.0)
			top = _asphalt(cls if inside else st.main[isl.edge_a[e] if s_mid < st.long[e] * 0.5 else isl.edge_b[e]])
			var from := k.v.size()
			var l := 0 if walk == 0.0 else 1
			var r := w - 1 - l
			k.quad(row[l], before[l], before[r], row[r], top, Vector2(lines[l], _along(e, s1)), Vector2(lines[l], _along(e, s0)), Vector2(lines[r], _along(e, s0)), Vector2(lines[r], _along(e, s1)))
			for m in 4:
				k.uv2[from + m] = tag.call(s1 if m == 0 or m == 3 else s0)
			k.glow.append_array(PackedFloat32Array([lit[0], lit_was[0], lit_was[1], lit[1]]))
			if walk > 0.0:
				var lit_l := (lit[0] + lit_was[0]) * 0.5
				var lit_r := (lit[1] + lit_was[1]) * 0.5
				for right: bool in [false, true]:
					var lay := st.walk_of(e, right)
					var foot := before[2 if right else 1]
					var goes := row[2 if right else 1] - foot
					var number := fposmod((s0 - lay.from) / lay.each, 64.0)
					var on := [Vector2(foot.x, foot.z), Vector2(goes.x, goes.z).normalized(), number, lay.each, walk]
					if right:
						_pave([row[2] + up, before[2] + up, before[3] + up, row[3] + up], ways, stone, lit_r, on)
					else:
						_pave([row[0] + up, before[0] + up, before[1] + up, row[1] + up], ways, stone, lit_l, on)
				_wall(before[1], row[1], Vector3.ZERO, up, ways, stone, lit_l)
				_wall(row[2], before[2], Vector3.ZERO, up, ways, stone, lit_r)
			var lift := up if walk > 0.0 else Vector3.ZERO
			_wall(row[0], before[0], thick, lift, ways, side, 0.0)
			_wall(before[w - 1], row[w - 1], thick, lift, ways, side, 0.0)
			if level != FAR:
				_strip(before[0] + thick, row[0] + thick, row[w - 1] + thick, before[w - 1] + thick, side.darkened(0.25), 0.0)
		before = row
		lit_was = lit
		last_t = t


func _strip(a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color, lit: float) -> void:
	k.quad(a, b, c, d, col)
	k.glow.append_array(PackedFloat32Array([lit, lit, lit, lit]))


## A piece of pavement without what lies on the roadways of others.
## `on` says where its slabs lie: a place at its kerb, the way along the road, the number of
## the slab there, how long one is, and how wide the pavement.
func _pave(face: Array[Vector3], ways: Array[Array], col: Color, lit: float, on: Array) -> void:
	var pieces: Array[Array] = [face]
	for q in ways:
		var d: Vector2 = q[2]
		var a: Vector2 = q[1]
		var side := Vector2(-d.y, d.x)
		var rest: Array[Array] = []
		for piece in pieces:
			var inside: Array = piece
			# What is outside one of the four edges of the roadway stays; the rest goes on to the next.
			for cut: Array in [[-d, a.dot(-d)], [d, a.dot(d) + q[3]], [side, a.dot(side) + q[4]], [-side, a.dot(-side) + q[4]]]:
				var stays := _half(inside, cut[0], cut[1], 1.0)
				if stays.size() > 2:
					rest.append(stays)
				inside = _half(inside, cut[0], cut[1], -1.0)
				if inside.size() < 3:
					break
		pieces = rest
	for piece in pieces:
		for i in range(1, piece.size() - 1):
			var from := k.v.size()
			k.tri(piece[0], piece[i], piece[i + 1], col)
			k.glow.append_array(PackedFloat32Array([lit, lit, lit]))
			for q in range(from, from + 3):
				var off := Vector2(k.v[q].x, k.v[q].z) - (on[0] as Vector2)
				k.uv[q] = Vector2(absf((on[1] as Vector2).cross(off)), on[2] + (on[1] as Vector2).dot(off) / on[3])
				k.uv2[q] = Vector2(1.0, on[4])


## The part of a flat face on one side of a line.
static func _half(face: Array, way: Vector2, at: float, which: float) -> Array:
	var out := []
	for i in face.size():
		var a: Vector3 = face[i]
		var b: Vector3 = face[(i + 1) % face.size()]
		var da := (a.x * way.x + a.z * way.y - at) * which
		var db := (b.x * way.x + b.z * way.y - at) * which
		if da >= 0.0:
			out.append(a)
		if da > 0.001 and db < -0.001 or da < -0.001 and db > 0.001:
			out.append(a.lerp(b, da / (da - db)))
	return out


## An upright face along a line, open where the roadways of others cross it.
func _wall(a: Vector3, b: Vector3, low: Vector3, high: Vector3, ways: Array[Array], col: Color, lit: float) -> void:
	var open := PackedVector2Array([Vector2(0.0, 1.0)])
	for q in ways:
		var d: Vector2 = q[2]
		var from := Vector2(a.x, a.z) - (q[1] as Vector2)
		var on := Vector2(b.x - a.x, b.z - a.z)
		var t0 := 0.0
		var t1 := 1.0
		for axis: Array in [[from.dot(d), on.dot(d), 0.0, q[3]], [from.dot(Vector2(-d.y, d.x)), on.dot(Vector2(-d.y, d.x)), -q[4], q[4]]]:
			if absf(axis[1]) < 0.0001:
				if axis[0] < axis[2] or axis[0] > axis[3]:
					t1 = -1.0
				continue
			var u: float = (axis[2] - axis[0]) / axis[1]
			var v: float = (axis[3] - axis[0]) / axis[1]
			t0 = maxf(t0, minf(u, v))
			t1 = minf(t1, maxf(u, v))
		if t1 <= t0:
			continue
		var rest := PackedVector2Array()
		for piece in open:
			if t0 > piece.x:
				rest.append(Vector2(piece.x, minf(piece.y, t0)))
			if t1 < piece.y:
				rest.append(Vector2(maxf(piece.x, t1), piece.y))
		open = rest
	for piece in open:
		if piece.y - piece.x > 0.0005:
			var p := a.lerp(b, piece.x)
			var q := a.lerp(b, piece.y)
			_strip(p + low, q + low, q + high, p + high, col, lit)


## To the right of a road at one of its points, square to both pieces that meet there.
func _across(e: int, p: int, d: Vector2) -> Vector2:
	var sum := d
	if p > isl.edge_first[e]:
		sum = Vector2(isl.pt_x[p] - isl.pt_x[p - 1], isl.pt_z[p] - isl.pt_z[p - 1]).normalized()
		if p < isl.edge_first[e + 1] - 1:
			sum += Vector2(isl.pt_x[p + 1] - isl.pt_x[p], isl.pt_z[p + 1] - isl.pt_z[p]).normalized()
	elif p < isl.edge_first[e + 1] - 1:
		sum = Vector2(isl.pt_x[p + 1] - isl.pt_x[p], isl.pt_z[p + 1] - isl.pt_z[p]).normalized()
	sum = sum.normalized()
	return Vector2(-sum.y, sum.x) / maxf(sum.dot(d), 0.7)


# ------------------------------------------------------------ ramps

## Where a ramp runs along with the freeway both are one piece of road, from the place where
## the ramp begins to the nose where their barriers part. It lies on top of the two, and the
## shader draws the lines of both on it: UV2.y is how far apart they are.
func _gores() -> void:
	for g in st.gores:
		if absf(g.tip.x - x0 - size * 0.5) > size * 0.5 + 220.0 or absf(g.tip.z - z0 - size * 0.5) > size * 0.5 + 220.0:
			continue
		var e := g.beside
		var before := PackedVector3Array()
		var last_lit := PackedFloat32Array()
		var last_across := PackedFloat32Array()
		var last_s := 0.0
		var last_off := 0.0
		var n := ceili(g.nose / (4.0 if level == NEAR else 8.0))
		for m in n + 1:
			var u := g.nose * m / n
			var s := u if g.leaves else st.long[e] - u
			var at := st.on(e, s)
			var p := Vector2(at[0].x, at[0].z)
			var d: Vector2 = at[1]
			var right := Vector2(-d.y, d.x)
			var off := g.off(u)
			var across := PackedFloat32Array([-HIGHWAY_HALF, HIGHWAY_HALF, maxf(off + RAMP_HALF, HIGHWAY_HALF)])
			var row := PackedVector3Array()
			for x in across:
				var q := p + right * (x - signf(x) * 0.3)
				var y := isl.look(q.x, q.y, at[0].y + 1.0).x
				q = p + right * x
				row.append(Vector3(q.x, (y if absf(y - at[0].y) < 0.6 else at[0].y) + 0.03, q.y))
			var lit := PackedFloat32Array([_lit_on(row[0]), _lit_on(row[1]), _lit_on(row[2])])
			if not before.is_empty():
				var mid := (before[1] + row[1]) * 0.5
				if mid.x >= x0 and mid.z >= z0 and mid.x < x0 + size and mid.z < z0 + size:
					for c in 2:
						var from := k.v.size()
						# The way one drives is up here, whichever end was measured from.
						var a := before if g.leaves else row
						var b := row if g.leaves else before
						var xa := last_across if g.leaves else across
						var xb := across if g.leaves else last_across
						var sa := _along(e, minf(last_s, s))
						var sb := _along(e, maxf(last_s, s))
						k.quad(a[c], a[c + 1], b[c + 1], b[c], _asphalt(Island.HIGHWAY), Vector2(xa[c], sa), Vector2(xa[c + 1], sa), Vector2(xb[c + 1], sb), Vector2(xb[c], sb))
						for q in 4:
							k.uv2[from + q] = Vector2(9.0, last_off if (q < 2) == g.leaves else off)
						var la := last_lit if g.leaves else lit
						var lb := lit if g.leaves else last_lit
						k.glow.append_array(PackedFloat32Array([la[c], la[c + 1], lb[c + 1], lb[c]]))
			before = row
			last_lit = lit
			last_across = across
			last_s = s
			last_off = off


# ------------------------------------------------------------ rivers

## Their water: strips along the line of each, as high as it stands there. Where the land is
## higher it covers them, and where its bed comes up between two points they lie on that.
func _rivers() -> Array:
	const ACROSS: Array[float] = [-1.0, -0.55, 0.0, 0.55, 1.0]
	var m := MeshKit.new()
	var parts := 2 if level == NEAR else 1
	var i0 := int((x0 + Island.HALF) / Island.STEP)
	var j0 := int((z0 + Island.HALF) / Island.STEP)
	var n := int(size / Island.STEP)
	var seen := {}
	for j in range(j0, j0 + n):
		for i in range(i0, i0 + n):
			for p: int in isl._rivers.get(j * Island.M + i, PackedInt32Array()):
				if seen.has(p) or isl.river_x[p] < x0 or isl.river_x[p] >= x0 + size or isl.river_z[p] < z0 or isl.river_z[p] >= z0 + size:
					continue
				seen[p] = true
				var line := isl.river_first.bsearch(p, false) - 1
				var first := isl.river_first[line]
				var last := isl.river_first[line + 1] - 1
				var from := m.v.size()
				for q in parts + 1:
					var t := q / float(parts)
					var at := Vector2(lerpf(isl.river_x[p], isl.river_x[p + 1], t), lerpf(isl.river_z[p], isl.river_z[p + 1], t))
					var y := lerpf(isl.river_y[p], isl.river_y[p + 1], t)
					var half := lerpf(isl.river_half[p], isl.river_half[p + 1], t)
					var wide := half + 0.3
					var way := _flows(p, first, last).lerp(_flows(p + 1, first, last), t).normalized()
					var side := Vector2(-way.y, way.x)
					var steep := (isl.river_y[maxi(p - 1, first)] - isl.river_y[mini(p + 2, last)]) / (8.0 * (mini(p + 2, last) - maxi(p - 1, first)))
					var gone := p - first + t
					var to_go := last - p - t
					var shown := minf(gone * 0.5, 1.0) * clampf(to_go / 1.5, 0.0, 1.0)
					shown *= smoothstep(Island.WATER_Y, Island.WATER_Y + 0.3, y) # there the sea begins, which is as high
					for c in ACROSS:
						var on := at + side * wide * c
						var top := y
						if absf(c) < 0.9:
							var bed := isl.look(on.x, on.y, -1e9).x + 0.03
							if bed > y and bed < y + 0.45:
								top = bed
						m.v.append(Vector3(on.x, top, on.y))
						m.n.append(Vector3.UP)
						m.c.append(Color(1, 1, 1, shown))
						m.uv.append(Vector2(c, gone * 8.0))
						m.uv2.append(Vector2(wide, maxf(steep, 0.0)))
				for q in parts:
					for c in ACROSS.size() - 1:
						var a := from + q * ACROSS.size() + c
						m.idx.append_array(PackedInt32Array([a, a + 1, a + ACROSS.size(), a + ACROSS.size(), a + 1, a + ACROSS.size() + 1]))
	return [] if m.is_empty() else m.arrays()


## The walls with a dark hole in them where brooks go under roads.
func _pipes() -> void:
	for m in range(0, isl.pipes.size(), 5):
		var at := Vector3(isl.pipes[m], isl.pipes[m + 3], isl.pipes[m + 1])
		if at.x < x0 or at.x >= x0 + size or at.z < z0 or at.z >= z0 + size:
			continue
		var half := isl.pipes[m + 4]
		var out := Vector3(cos(isl.pipes[m + 2]), 0, sin(isl.pipes[m + 2]))
		var xf := Transform3D(Basis(Vector3.UP.cross(out), Vector3.UP, out), at)
		var wide := half + 0.95
		var tall := 1.1 + half * 0.35
		var from := k.v.size()
		k.box(xf * Transform3D(Basis.IDENTITY, Vector3(0, (tall - 0.7) * 0.5, 0)), Vector3(wide, (tall + 0.7) * 0.5, 0.16), Color(MeshKit.hex("918d82"), 0.45))
		# The hole: round on top.
		var dark := Color(0.012, 0.014, 0.013, 0.45)
		var hole := half + 0.3
		var high := tall - 0.32
		var ring := PackedVector3Array([Vector3(-hole, -0.4, 0.175), Vector3(hole, -0.4, 0.175)])
		for q in 7:
			var a := PI * q / 6.0
			ring.append(Vector3(cos(a) * hole, maxf(high - hole * 0.6, 0.1) + sin(a) * minf(hole * 0.6, high - 0.1), 0.175))
		for q in range(2, ring.size()):
			k.tri(xf * ring[0], xf * ring[q - 1], xf * ring[q], dark)
		while k.glow.size() < k.v.size():
			k.glow.append(0.0)


## Which way a river goes at one of its points.
func _flows(p: int, first: int, last: int) -> Vector2:
	var a := maxi(p - 1, first)
	var b := mini(p + 1, last)
	return Vector2(isl.river_x[b] - isl.river_x[a], isl.river_z[b] - isl.river_z[a]).normalized()


# ------------------------------------------------------------ what lies far off

## The bare land in steps of 32 m, and of 8 m where it meets the sea, whose line one sees from
## far off. Its colours come from the picture of the island.
func _far_land() -> Array:
	const PARTS := 4
	var m := MeshKit.new()
	var n := int(size / FAR_STEP)
	var i0 := int((x0 + Island.HALF) / Island.STEP)
	var j0 := int((z0 + Island.HALF) / Island.STEP)
	var per := int(FAR_STEP / Island.STEP)
	var any := false
	for j in n + 1:
		for i in n + 1:
			var gi := i0 + i * per
			var gj := j0 + j * per
			var y := isl.h[gj * Island.N + gi]
			any = any or y > Island.WATER_Y - 3.0
			var x := x0 + i * FAR_STEP
			var z := z0 + j * FAR_STEP
			m.v.append(Vector3(x, y, z))
			m.n.append(Vector3(isl.h[gj * Island.N + maxi(gi - 1, 0)] - isl.h[gj * Island.N + mini(gi + 1, Island.M)], 2.0 * Island.STEP,
					isl.h[maxi(gj - 1, 0) * Island.N + gi] - isl.h[mini(gj + 1, Island.M) * Island.N + gi]).normalized())
	if not any:
		return []
	# Where the water ends.
	var shore := {}
	for j in range(-1, n + 1):
		for i in range(-1, n + 1):
			var lo := 1e9
			var hi := -1e9
			for v in per + 1:
				for u in per + 1:
					var y := isl.h[clampi(j0 + j * per + v, 0, Island.M) * Island.N + clampi(i0 + i * per + u, 0, Island.M)]
					lo = minf(lo, y)
					hi = maxf(hi, y)
			if lo < Island.WATER_Y + 0.1 and hi > Island.WATER_Y - 0.1:
				shore[Vector2i(i, j)] = true
	var w := n + 1
	for j in n:
		for i in n:
			var a := j * w + i
			if shore.has(Vector2i(i, j)):
				var from := m.v.size()
				var corners: Array[float] = [m.v[a].y, m.v[a + 1].y, m.v[a + w].y, m.v[a + w + 1].y]
				for v in PARTS + 1:
					for u in PARTS + 1:
						var x := x0 + (i + u / float(PARTS)) * FAR_STEP
						var z := z0 + (j + v / float(PARTS)) * FAR_STEP
						var y := isl.land_y(x, z)
						# Along a square that has no such points its edge is straight.
						if u == 0 and not shore.has(Vector2i(i - 1, j)) or u == PARTS and not shore.has(Vector2i(i + 1, j)) \
								or v == 0 and not shore.has(Vector2i(i, j - 1)) or v == PARTS and not shore.has(Vector2i(i, j + 1)):
							y = lerpf(lerpf(corners[0], corners[1], u / float(PARTS)), lerpf(corners[2], corners[3], u / float(PARTS)), v / float(PARTS))
						m.v.append(Vector3(x, y, z))
						m.n.append(Vector3(isl.land_y(x - 8.0, z) - isl.land_y(x + 8.0, z), 16.0, isl.land_y(x, z - 8.0) - isl.land_y(x, z + 8.0)).normalized())
				for v in PARTS:
					for u in PARTS:
						var q := from + v * (PARTS + 1) + u
						m.idx.append_array(PackedInt32Array([q, q + 1, q + PARTS + 1, q + PARTS + 1, q + 1, q + PARTS + 2]))
				continue
			if absf(m.v[a].y - m.v[a + w + 1].y) < absf(m.v[a + w].y - m.v[a + 1].y):
				m.idx.append_array(PackedInt32Array([a, a + w + 1, a + w, a, a + 1, a + w + 1]))
			else:
				m.idx.append_array(PackedInt32Array([a, a + 1, a + w, a + w, a + 1, a + w + 1]))
	# Aprons, for where a finer tile next to it is a little lower.
	for side in 4:
		var from := m.v.size()
		for i in n + 1:
			var q: int = [i, n * w + n - i, (n - i) * w, i * w + n][side]
			m.v.append(m.v[q])
			m.n.append(m.n[q])
			m.v.append(m.v[q] - Vector3(0, 14.0, 0))
			m.n.append(m.n[q])
		for i in n:
			var a := from + i * 2
			m.idx.append_array(PackedInt32Array([a, a + 1, a + 2, a + 2, a + 1, a + 3]))
	m.cut_below(Island.WATER_Y)
	if m.idx.is_empty():
		return []
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = m.v
	out[Mesh.ARRAY_NORMAL] = m.n
	out[Mesh.ARRAY_INDEX] = m.idx
	return out


# ------------------------------------------------------------ trees

func _trees(out: Built) -> void:
	var kinds: int = [Island.TREES * 2, Island.TREES * 2, TreeKit.FAR_KINDS][level]
	out.trees.resize(kinds)
	var n := int(size / Island.CELL)
	var i0 := int((x0 + Island.HALF) / Island.CELL)
	var j0 := int((z0 + Island.HALF) / Island.CELL)
	var found: Array[PackedFloat32Array] = []
	var most := 0
	for j in n:
		for i in n:
			var t := isl.trees_in((j0 + j) * Island.CELLS + i0 + i)
			found.append(t)
			most = maxi(most, t.size())
	# One of every square in turn: whoever draws only a part of them thins the wood out
	# evenly.
	for q in range(0, most, 5):
		for t in found:
			if q >= t.size():
				continue
			var kind := int(t[q + 4])
			var tall := t[q + 3]
			var r := hash(Vector2(t[q], t[q + 1]))
			var light := 0.84 + (r & 31) * 0.009
			var warm := (((r >> 5) & 31) - 15) * 0.004
			var tint := Color(light + warm, light, light - warm, ((r >> 15) & 255) / 255.0)
			var to := kind * 2 + (r >> 26 & 1)
			if level == MID and kind != Island.T_PALM: # from there on only these still differ
				to = kind * 2
			if level == FAR:
				if kind == Island.T_BUSH or kind == Island.T_DEAD or kind == Island.T_BOULDER:
					continue
				to = TreeKit.FAR_AS[kind]
				var c := TreeKit.LEAVES[kind]
				tint = Color(tint.r * c.r, tint.g * c.g, tint.b * c.b, tint.a)
			var wide := tall * (0.86 + ((r >> 20) & 31) * 0.009)
			var b := Basis(Vector3.UP, ((r >> 12) & 255) * TAU / 256.0).scaled_local(Vector3(wide, tall, wide))
			_instance(out.trees[to], b, Vector3(t[q], t[q + 2] - 0.05, t[q + 1]), tint)


## What was planted round the houses is always there. Of what grows by itself one may
## leave out a third or two.
func _brush(out: Built, planted: Array[PackedFloat32Array]) -> void:
	var heaps: Array = [planted]
	for m in range(1, BrushKit.THIRDS):
		heaps.append(BrushKit.heap())
	var n := int(size / Island.CELL)
	var i0 := int((x0 + Island.HALF) / Island.CELL)
	var j0 := int((z0 + Island.HALF) / Island.CELL)
	for j in n:
		for i in n:
			BrushKit.wild(isl, (j0 + j) * Island.CELLS + i0 + i, heaps)
	for shape in BrushKit.SHAPES:
		var all := PackedFloat32Array()
		var many := PackedInt32Array()
		for heap: Array[PackedFloat32Array] in heaps:
			all.append_array(heap[shape])
			many.append(all.size() / 16)
		out.brush.append(all)
		out.brush_many.append(many)


# ------------------------------------------------------------ parked cars

## One mesh of all cars that stand about here, each in its plainest shape.
func _cars(out: Built) -> void:
	var n := int(size / RoadGraph.SQUARE)
	var c0 := Vector2i(floori(x0 / RoadGraph.SQUARE), floori(z0 / RoadGraph.SQUARE))
	var m := MeshKit.new()
	for j in n:
		for i in n:
			for spot: Array in st.parking_in(c0 + Vector2i(i, j)):
				var h: int = spot[2]
				var toy := CarKit.toy(CarDB.parked(h >> 8))
				var paint := st.paints[(h >> 16) % st.paints.size()]
				var at: Vector3 = spot[0]
				var xf := Transform3D(CarMotor.stand(isl, at, spot[1], CarDB.parked(h >> 8)), at)
				var from := m.v.size()
				m.v.append_array(xf * (toy[Mesh.ARRAY_VERTEX] as PackedVector3Array))
				m.n.append_array(Transform3D(xf.basis, Vector3.ZERO) * (toy[Mesh.ARRAY_NORMAL] as PackedVector3Array))
				var parts: PackedVector2Array = toy[Mesh.ARRAY_TEX_UV]
				var cols: PackedColorArray = toy[Mesh.ARRAY_COLOR]
				var seen: PackedFloat32Array = toy[Mesh.ARRAY_CUSTOM0]
				for q in parts.size():
					var on := parts[q].x == CarKit.PICTURE
					m.c.append(paint if on else cols[q])
					m.uv.append(Vector2(seen[q * 3], seen[q * 3 + 1]) if on else Vector2(-1, -1))
					m.uv2.append(Vector2(at.x, at.z))
				for q: int in toy[Mesh.ARRAY_INDEX]:
					m.idx.append(from + q)
	if not m.is_empty():
		out.cars = m.arrays()
