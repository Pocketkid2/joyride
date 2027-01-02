class_name BrushKit
extends RefCounted
## Bushes, shrubs and tufts of grass: everything that grows low and is no obstacle. Only
## near the camera are they really there. Further off the ground is coloured as if they
## were, see LandColours.COVER and the ground's shader.
##
## What grows depends on the land: thick dark brush on the mountains, grey sage and dry
## golden grass on the hills, dune grass on the beaches, ferns under the oaks, flowers
## and clipped shrubs in the gardens, oleanders along the highway, weeds in the yards.

enum { THICKET, DOME, TUFT, SPIKE, BLOOM, SHAPES }

const MOST := 44 ## places in a square of 32 m where something may grow
const THIRDS := 3
const DEEP := -0.35 ## of its height, how far a leafy bush goes into the ground: it may stand on a slope
const SHARE: Array[float] = [0.33, 0.67, 1.0] ## of them all, by setting
const SHADOW: Array[bool] = [true, true, false, false, true]

## Blossom colours, by the number in the alpha of an instance times 8. As in the shader.
enum { MAGENTA, ROSE, WHITE, CRIMSON, VIOLET, GOLD, ORANGE, BERRY }

static var _near: Array[ArrayMesh] = []
static var _plain: Array[ArrayMesh] = []
static var _real: Array[ArrayMesh] = [] ## the near ones with real leaves on them, see Settings.real_trees
static var _patch: FastNoiseLite
static var _greens := {} ## the lists below, as colours


## Called once before threads start, so that they only read.
static func prepare() -> void:
	if _patch == null:
		var n := FastNoiseLite.new()
		n.seed = 41
		n.frequency = 1.0 / 23.0
		n.fractal_octaves = 2
		for list: Array[String] in [CHAPARRAL, SAGE_GREY, RUST, STRAW, LEAFY, FERN, DUNE, AGAVE, OLEANDER]:
			var cols := PackedColorArray()
			for hex in list:
				cols.append(MeshKit.hex(hex))
			_greens[list] = cols
		_patch = n


## An empty heap for every shape.
static func heap() -> Array[PackedFloat32Array]:
	var out: Array[PackedFloat32Array] = []
	out.resize(SHAPES)
	return out


static func forget() -> void:
	_near.clear()
	_plain.clear()
	_real.clear()


static func near(shape: int) -> ArrayMesh:
	if Settings.real_trees:
		if _real.is_empty():
			for n in SHAPES:
				_real.append(near_simple(n) if n == TUFT or n == SPIKE else _leafy(n))
		return _real[shape]
	return near_simple(shape)


static func near_simple(shape: int) -> ArrayMesh:
	if _near.is_empty():
		for n in SHAPES:
			_near.append(_make(n, false))
	return _near[shape]


static func plain(shape: int) -> ArrayMesh:
	if _plain.is_empty():
		for n in SHAPES:
			_plain.append(_make(n, true))
	return _plain[shape]


# ------------------------------------------------------------ shapes

## Half a ball that sits on the ground, a little lumpy and darker below. Seen from far off
## three rows of corners will do, close up it is rounder and full of dents.
static func _mound(k: MeshKit, at: Vector3, r: Vector3, sides: int, light: float, sd: int, far: bool, deep := -0.06) -> void:
	var outs := PackedFloat32Array([1.0 if deep > -0.1 else 0.78, 0.84]) if far else PackedFloat32Array([0.92, 1.0, 0.66])
	var ups := PackedFloat32Array([deep, 0.6]) if far else PackedFloat32Array([deep, 0.42, 0.84])
	var last := outs.size() - 1
	var rows: Array[PackedVector3Array] = []
	for j in outs.size():
		var row := PackedVector3Array()
		for i in sides:
			var h := hash([sd, i, j])
			var a := TAU * (i + 0.5 * j + (h >> 16 & 15) * 0.02) / sides
			var out := outs[j] * (0.84 + (h & 255) * 0.0012)
			row.append(at + Vector3(cos(a) * out, ups[j] + ((h >> 8) & 255) * (0.0008 if j > 0 else 0.0), -sin(a) * out) * r)
		rows.append(row)
	var tip := at + Vector3(0.05, 1.0, 0.04) * r
	for i in sides:
		var n := (i + 1) % sides
		var from := k.v.size()
		var shades := PackedFloat32Array()
		for j in last:
			for m in 2:
				k.tri(rows[j][i] if m == 0 else rows[j][n], rows[j][n] if m == 0 else rows[j + 1][n], rows[j + 1][i], Color.WHITE)
				shades.append(0.9 + (hash([sd, i, j, m]) & 15) * 0.014)
		k.tri(rows[last][i], rows[last][n], tip, Color.WHITE)
		shades.append(0.95 + (hash([sd, i]) & 15) * 0.012)
		for m in range(from, k.v.size()):
			var up := clampf((k.v[m].y - at.y) / r.y, 0.0, 1.0)
			var c := light * lerpf(0.52, 1.06, up) * shades[(m - from) / 3]
			k.c[m] = Color(c, c, c)
			k.n[m] = k.n[m].lerp(((k.v[m] - at - Vector3(0, 0.1, 0)) / r).normalized(), 0.5).normalized()


## Leaves all round a mound: some cards lie on it, others stick out, so that its outline is ragged.
static func _sprays(k: MeshKit, at: Vector3, r: Vector3, many: int, big: float, light: float, layer: int, rng: RandomNumberGenerator) -> void:
	for m in many:
		var up := -0.3 + 1.28 * (m + 0.5) / many
		var a := m * 2.39996 + rng.randf() * 0.5
		var flat := sqrt(maxf(1.0 - up * up, 0.0))
		var way := Vector3(cos(a) * flat, up, sin(a) * flat)
		var side := way.cross(Vector3.UP if up < 0.9 else Vector3.RIGHT).normalized()
		var over := side.cross(way)
		if m % 2 == 1: # this one sticks out
			var turn := rng.randf_range(-0.6, 0.6)
			side = side * cos(turn) + over * sin(turn)
			over = way
		else:
			over = (over + way * rng.randf_range(-0.5, 0.2)).normalized()
		var mid := at + way * r * (0.78 if m % 2 == 1 else 0.88)
		var size := big * rng.randf_range(0.85, 1.15)
		var corner := Vector2(rng.randi() % 2, rng.randi() % 2) * 0.5
		var from := k.v.size()
		for q in 4:
			var u := [-1.0, 1.0, 1.0, -1.0][q] as float
			var w := [-1.0, -1.0, 1.0, 1.0][q] as float
			var p := mid + (side * u + over * w) * size * Vector3(1.0, r.y / maxf(r.x, 0.01), 1.0)
			p.y = maxf(p.y, DEEP) # further down only where a slope falls away from it
			k.v.append(p)
			k.n.append(((p - at) / r + Vector3(0, 0.25, 0)).normalized())
			k.uv.append(corner + Vector2(u * 0.245 + 0.25, 0.25 - w * 0.245))
			k.uv2.append(Vector2(layer + 1, 0))
			var c := light * lerpf(0.62, 1.12, clampf(p.y / r.y, 0.0, 1.0))
			k.c.append(Color(minf(c, 1.0), minf(c, 1.0), minf(c, 1.0)))
		k.idx.append_array(PackedInt32Array([from, from + 2, from + 1, from, from + 3, from + 2]))


## A bush with real leaves: a dark body that nobody can look through, and leaves around it.
static func _leafy(shape: int) -> ArrayMesh:
	var k := MeshKit.new()
	k.tag1 = Vector2(0, 1)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11 + shape
	var small := PlantKit.layer("spray searsia_burchellii 0.0")
	var large := PlantKit.layer("spray searsia_lucida 0.0")
	match shape:
		THICKET:
			for lump: Array in [[Vector3(-0.3, 0, 0.1), Vector3(0.62, 0.95, 0.6), 15, 1.0], [Vector3(0.42, 0, -0.28), Vector3(0.52, 0.74, 0.5), 11, 0.9], [Vector3(0.24, 0, 0.45), Vector3(0.46, 0.56, 0.44), 8, 1.0]]:
				_mound(k, lump[0], lump[1] * 0.74, 5, 0.6 * lump[3], 1, true, DEEP)
				_sprays(k, lump[0], lump[1], lump[2], 0.36, lump[3], small, rng)
		DOME: # clipped, but leaves they are
			_mound(k, Vector3.ZERO, Vector3(0.93, 0.94, 0.93), 8, 0.92, 4, true, DEEP)
			_sprays(k, Vector3.ZERO, Vector3(0.96, 0.96, 0.96), 16, 0.3, 1.0, small, rng)
		_:
			_mound(k, Vector3(-0.1, 0, 0.05), Vector3(0.64, 0.74, 0.64), 6, 0.6, 7, true, DEEP)
			_sprays(k, Vector3(-0.05, 0, 0.03), Vector3(0.88, 0.95, 0.88), 30, 0.46, 1.0, large, rng)
			_blossoms(k, 44, 0.062)
	return MeshKit.to_mesh(k.arrays(), Looks.material("brush"))


## Flowers on what is there, coloured by the shader: small stars that look outwards.
static func _blossoms(k: MeshKit, many: int, size: float) -> void:
	var sides := PackedInt32Array() # the faces they can sit on
	for q in range(0, k.idx.size(), 3):
		if k.v[k.idx[q]].y + k.v[k.idx[q + 1]].y + k.v[k.idx[q + 2]].y > 0.75:
			sides.append(q)
	k.tag1 = Vector2(1, 0)
	for m in many:
		var h := hash([m, 77])
		var f := sides[h % sides.size()]
		var u0 := (h >> 8 & 255) / 255.0
		var v0 := (h >> 16 & 255) / 255.0
		if u0 + v0 > 1.0:
			u0 = 1.0 - u0
			v0 = 1.0 - v0
		var a := k.idx[f]
		var b := k.idx[f + 2]
		var c := k.idx[f + 1]
		var p := k.v[a] + (k.v[b] - k.v[a]) * u0 + (k.v[c] - k.v[a]) * v0
		var way := (k.n[a] + k.n[b] + k.n[c]).normalized()
		var u := way.cross(Vector3.UP).normalized() * size
		var v := u.cross(way)
		var at := k.v.size()
		p += way * 0.05
		k.tri(p - u - v * 0.7, p + u - v * 0.7, p + v, Color.WHITE)
		k.tri(p + u + v * 0.6, p - u + v * 0.6, p - v * 1.1, Color(0.9, 0.9, 0.9))
		for q in range(at, k.v.size()):
			k.n[q] = way


## A blade that stands out from the middle, with a fold along it.
static func _blade(k: MeshKit, a: float, from: float, out: float, high: float, wide: float, light: float, droop := 0.0) -> void:
	var d := Vector3(cos(a), 0, -sin(a))
	var side := Vector3(-d.z, 0, d.x) * wide
	var foot := d * from
	var mid := d * lerpf(from, out, 0.55) + Vector3(0, high * (0.62 + droop), 0)
	var tip := d * out + Vector3(0, high * (1.0 - droop), 0)
	var at := k.v.size()
	k.quad(foot - side * 0.6, foot + side * 0.6, mid + side, mid - side, Color.WHITE)
	k.tri(mid - side, mid + side, tip, Color.WHITE)
	for m in range(at, k.v.size()):
		var c := light * lerpf(0.55, 1.1, clampf(k.v[m].y / maxf(high, 0.01), 0.0, 1.0))
		k.c[m] = Color(c, c, c)
		k.n[m] = (Vector3.UP + d * 0.5).normalized()


## All are one metre high and about two wide: whoever plants one scales it.
static func _make(shape: int, far: bool) -> ArrayMesh:
	var k := MeshKit.new()
	k.tag1 = Vector2(0, 1)
	match shape:
		THICKET:
			if far:
				_mound(k, Vector3(-0.3, 0, 0.1), Vector3(0.72, 1.0, 0.7), 5, 1.0, 1, true)
				_mound(k, Vector3(0.45, 0, -0.2), Vector3(0.58, 0.72, 0.62), 4, 0.9, 2, true)
			else:
				_mound(k, Vector3(-0.32, 0, 0.1), Vector3(0.6, 1.0, 0.58), 7, 1.0, 1, false)
				_mound(k, Vector3(0.42, 0, -0.3), Vector3(0.54, 0.8, 0.5), 6, 0.9, 2, false)
				_mound(k, Vector3(0.3, 0, 0.42), Vector3(0.5, 0.62, 0.46), 6, 1.08, 3, false)
				_mound(k, Vector3(-0.3, 0, -0.55), Vector3(0.44, 0.52, 0.4), 5, 0.95, 9, false)
		DOME:
			if far:
				_mound(k, Vector3.ZERO, Vector3(1.0, 1.0, 1.0), 6, 1.0, 4, true)
			else:
				TreeKit._puff(k, Vector3(0, 0.46, 0), Vector3(1.0, 0.56, 1.0), 9, 5, Color(1.0, 1.0, 1.0), 12)
		TUFT:
			k.tag1.y = 0.5
			var n := 7 if far else 15
			for m in n:
				var h := hash([m, 5])
				_blade(k, TAU * m / n + (h & 15) * 0.02, 0.08, 0.45 + (h >> 4 & 15) * 0.036, 0.62 + (h >> 8 & 15) * 0.026, 0.085 if far else 0.05, 0.85 + (h >> 12 & 15) * 0.02, 0.06)
		SPIKE:
			k.tag1.y = 0.5
			var n := 6 if far else 11
			for m in n:
				_blade(k, TAU * m / n, 0.05, 1.0, 0.5, 0.16, 0.92)
			for m in (3 if far else 7):
				_blade(k, TAU * (m + 0.5) / (3.0 if far else 7.0), 0.04, 0.55, 0.92, 0.12, 1.08)
		BLOOM:
			if far:
				_mound(k, Vector3.ZERO, Vector3(1.0, 1.0, 1.0), 5, 1.0, 6, true)
			else:
				_mound(k, Vector3(-0.22, 0, 0.0), Vector3(0.78, 1.0, 0.82), 7, 1.0, 7, false)
				_mound(k, Vector3(0.42, 0, 0.16), Vector3(0.58, 0.74, 0.6), 6, 0.94, 8, false)
			_blossoms(k, 9 if far else 34, 0.19 if far else 0.085)
	return MeshKit.to_mesh(k.arrays(), Looks.material("brush"))


# ------------------------------------------------------------ what grows where

## Puts one down: how wide (from the middle) and how high it is, and its colour.
static func plant(out: Array[PackedFloat32Array], shape: int, at: Vector3, wide: float, high: float, turn: float, col: Color, blossom := 0) -> void:
	var c := cos(turn)
	var s := sin(turn)
	out[shape].append_array(PackedFloat32Array([c * wide, 0.0, s * wide, at.x, 0.0, high, 0.0, at.y, -s * wide, 0.0, c * wide, at.z, col.r, col.g, col.b, (blossom + 0.5) / 8.0]))


## Everything that grows by itself in a square of 32 m, dealt out evenly into THIRDS
## heaps, so that whoever draws only some of them has all of the square a little barer.
## Always the same, and pure, so that threads can ask for several at once.
static func wild(isl: Island, c: int, heaps: Array) -> void:
	var cx := (c % Island.CELLS) * Island.CELL - Island.HALF
	var cz := (c / Island.CELLS) * Island.CELL - Island.HALF
	for q in MOST:
		var out: Array[PackedFloat32Array] = heaps[q % THIRDS]
		var r := hash(c * MOST + q + 77001)
		var x := cx + (r & 0x3FF) * Island.CELL / 1024.0
		var z := cz + ((r >> 10) & 0x3FF) * Island.CELL / 1024.0
		var k := clampi(int((z + Island.HALF) / Island.STEP), 0, Island.M - 1) * Island.M + clampi(int((x + Island.HALF) / Island.STEP), 0, Island.M - 1)
		var u := isl.use[k]
		var thick := GROWTH[u]
		var by_road := isl._first[k] != isl._first[k + 1]
		if thick == 0.0:
			continue
		if by_road and thick < 0.3 and u != Island.LAWN:
			thick = 0.3 # weeds on the verge
		if q >= thick * MOST:
			continue
		var clump := _patch.get_noise_2d(x, z) # they stand together, with open ground between
		if clump < CLUMPS[u]:
			continue
		if isl.lot_at(x, z, 1.0) != null or Hideout.keeps_clear(x, z, 0.3):
			continue
		var room := isl.road_room(x, z) if by_road else 99.0
		if room < 1.3:
			continue
		var l := hash(r)
		if by_road and room < 6.5 and u != Island.LAWN and u != Island.CITY and l & 3 == 0:
			var e := isl.road_at(x, z)
			if isl.edge_cls[e] == Island.HIGHWAY and room > 2.4: # oleanders along the highway
				if not isl.in_something(x, z, 1.4):
					plant(out, BLOOM, Vector3(x, isl.ground(x, z, -1e9).x - 0.06, z), 1.3 + (l >> 4 & 7) * 0.09, 1.7 + (l >> 7 & 7) * 0.12, l & 63, tint(OLEANDER, l), [WHITE, ROSE, ROSE, WHITE][int(x / 60.0) & 3])
				continue
		var y := isl.bank_top(x, z, isl.look(x, z, -1e9).x) if by_road else -1e9
		if y < -1e8: # and not on the level ground behind a wall
			if isl.in_something(x, z, 0.9):
				continue
			y = isl.ground(x, z, -1e9).x if by_road else isl.land_y(x, z)
		if y < Island.WATER_Y + 1.5:
			continue
		if isl._has_river[k] == 1 and isl.by_river(x, z, 0.6):
			continue
		_grow(out, u, Vector3(x, y - 0.05, z), l, room)


## By use of the land: how many of the places are taken, and how patchy it is.
const GROWTH: Array[float] = [0.0, 0.32, 0.75, 0.12, 0.22, 0.6, 1.0, 0.45, 0.05, 0.05, 0.03, 0.0, 0.14, 0.0, 0.3, 0.85, 0.42, 0.2, 0.0, 0.0, 0.0, 0.0, 0.0]
const CLUMPS: Array[float] = [0.0, 0.05, -0.12, 0.12, 0.05, -0.3, -0.42, -0.1, -0.2, -0.2, -0.2, 0.0, -0.05, 0.0, -0.05, -0.28, -0.12, 0.1, 0.0, 0.0, 0.0, 0.0, 0.0]

const CHAPARRAL: Array[String] = ["5b6638", "515d33", "69713f", "5f6841", "75743f", "4b5731"]
const SAGE_GREY: Array[String] = ["7f8a63", "8c9369", "737f58", "98966a", "828655"]
const RUST: Array[String] = ["8a6242", "7d5a40", "96704a"]
const STRAW: Array[String] = ["c9b377", "bda565", "d3bf88", "b39a5e"]
const LEAFY: Array[String] = ["5d7a3a", "527036", "6a8443", "4b6833", "72894a"]
const FERN: Array[String] = ["5c7440", "4d6437", "6b7f45"]
const DUNE: Array[String] = ["a9ac78", "b9b383", "98a06c"]
const AGAVE: Array[String] = ["7f9a8c", "8ea595", "6f8b78", "93a083"]
const OLEANDER: Array[String] = ["566c42", "4e643c", "607549"]


static func tint(list: Array[String], l: int) -> Color:
	var cols: PackedColorArray = _greens[list]
	var col := cols[(l >> 9) % cols.size()]
	var light := 0.9 + (l >> 13 & 31) * 0.0065
	return Color(col.r * light, col.g * light, col.b * light)


## Plants something, but smaller where it would hang over a road.
static func _put(out: Array[PackedFloat32Array], room: float, shape: int, at: Vector3, wide: float, high: float, turn: float, col: Color, blossom := 0) -> void:
	var fit := clampf((room - 0.3) / (wide * 1.05), 0.3, 1.0)
	plant(out, shape, at, wide * fit, high * lerpf(fit, 1.0, 0.4), turn, col, blossom)


static func _grow(out: Array[PackedFloat32Array], u: int, at: Vector3, l: int, room: float) -> void:
	var luck := l & 0xFF
	var some := (l >> 18 & 0xFF) / 255.0
	var turn := (l >> 8 & 63) * 0.1
	match u:
		Island.SCRUB, Island.ROCK:
			if luck < 190: # chamise and scrub oak
				_put(out, room, THICKET, at, 1.5 + some * 1.5, 1.1 + some * 1.2, turn, tint(CHAPARRAL, l))
			elif luck < 208: # toyon with its red berries
				_put(out, room, BLOOM, at, 1.3 + some * 0.7, 1.7 + some * 0.8, turn, tint(CHAPARRAL, l), BERRY)
			elif luck < 232:
				_put(out, room, TUFT, at, 0.7 + some * 0.4, 0.6 + some * 0.4, turn, tint(RUST, l))
			elif luck < 244:
				_put(out, room, SPIKE, at, 0.5 + some * 0.3, 0.6 + some * 0.3, turn, tint(AGAVE, l))
			else:
				_put(out, room, THICKET, at, 1.2 + some, 0.8 + some * 0.6, turn, tint(SAGE_GREY, l))
		Island.SAGE:
			if luck < 150:
				_put(out, room, THICKET, at, 0.8 + some * 0.8, 0.6 + some * 0.6, turn, tint(SAGE_GREY, l))
			elif luck < 185:
				_put(out, room, TUFT, at, 0.7 + some * 0.4, 0.6 + some * 0.4, turn, tint(RUST, l))
			elif luck < 215:
				_put(out, room, TUFT, at, 0.6 + some * 0.3, 0.5 + some * 0.4, turn, tint(STRAW, l))
			elif luck < 238:
				_put(out, room, THICKET, at, 1.2 + some, 1.0 + some * 0.8, turn, tint(CHAPARRAL, l))
			elif luck < 246:
				_put(out, room, SPIKE, at, 0.5 + some * 0.3, 0.6 + some * 0.3, turn, tint(AGAVE, l))
			else:
				_put(out, room, BLOOM, at, 0.7 + some * 0.4, 0.6 + some * 0.3, turn, tint(SAGE_GREY, l), GOLD if l & 512 else VIOLET)
		Island.FOREST:
			if luck < 120:
				_put(out, room, TUFT, at, 0.7 + some * 0.5, 0.5 + some * 0.4, turn, tint(FERN, l))
			elif luck < 215:
				_put(out, room, THICKET, at, 1.0 + some * 0.9, 0.9 + some * 0.9, turn, tint(CHAPARRAL if l & 1024 else FERN, l))
			else:
				_put(out, room, DOME, at, 0.6 + some * 0.5, 0.7 + some * 0.5, turn, tint(FERN, l))
		Island.PINES:
			if luck < 130:
				_put(out, room, TUFT, at, 0.6 + some * 0.4, 0.4 + some * 0.4, turn, tint(FERN, l))
			else:
				_put(out, room, THICKET, at, 0.9 + some * 0.8, 0.7 + some * 0.7, turn, tint(CHAPARRAL, l))
		Island.BEACH:
			if luck < 200:
				_put(out, room, TUFT, at, 0.6 + some * 0.5, 0.6 + some * 0.5, turn, tint(DUNE, l))
			elif luck < 235: # ice plant creeps over the sand
				_put(out, room, BLOOM, at, 1.2 + some, 0.2 + some * 0.1, turn, tint(FERN, l), MAGENTA)
			else:
				_put(out, room, THICKET, at, 0.9 + some * 0.6, 0.6 + some * 0.4, turn, tint(SAGE_GREY, l))
		Island.PARK, Island.COMMON, Island.LAWN:
			if room < 3.0 and u != Island.PARK:
				return
			if luck < 95:
				_put(out, room, DOME, at, 0.6 + some * 0.5, 0.8 + some * 0.6, turn, tint(LEAFY, l))
			elif luck < 175:
				_put(out, room, BLOOM, at, 0.7 + some * 0.4, 0.8 + some * 0.5, turn, tint(LEAFY, l), [WHITE, ROSE, CRIMSON, VIOLET, MAGENTA, GOLD][(l >> 5) % 6])
			elif luck < 215:
				_put(out, room, TUFT, at, 0.6 + some * 0.3, 0.7 + some * 0.4, turn, tint(STRAW if l & 1024 else FERN, l))
			else:
				_put(out, room, THICKET, at, 1.0 + some * 0.6, 0.9 + some * 0.6, turn, tint(LEAFY, l))
		Island.YARD, Island.BARE:
			if luck < 190 or u == Island.YARD: # weeds in the cracks
				_put(out, room, TUFT, at, 0.4 + some * 0.4, 0.3 + some * 0.5, turn, tint(STRAW if l & 1024 else SAGE_GREY, l))
			elif luck < 235:
				_put(out, room, THICKET, at, 0.6 + some * 0.5, 0.5 + some * 0.5, turn, tint(RUST if l & 2048 else SAGE_GREY, l))
			else:
				_put(out, room, SPIKE, at, 0.5 + some * 0.4, 0.6 + some * 0.5, turn, tint(AGAVE, l))
		_: # golden grass, and at the edge of the fields
			if luck < 175:
				_put(out, room, TUFT, at, 0.5 + some * 0.5, 0.4 + some * 0.4, turn, tint(STRAW, l))
			elif luck < 215:
				_put(out, room, THICKET, at, 0.7 + some * 0.7, 0.5 + some * 0.6, turn, tint(SAGE_GREY, l))
			elif luck < 243:
				_put(out, room, THICKET, at, 1.0 + some * 0.9, 0.9 + some * 0.8, turn, tint(CHAPARRAL, l))
			else: # wild mustard
				_put(out, room, BLOOM, at, 0.5 + some * 0.4, 0.6 + some * 0.4, turn, tint(FERN, l), GOLD)
