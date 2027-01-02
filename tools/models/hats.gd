extends RefCounted
## All that people of the game have on their heads, and what an officer has on the belt. Caps, an
## officer's hat, and a hard hat come from people of the library; the others are made here, each out of
## rings round the head: a brim, and a crown that goes up from it. Of every hat it is measured how
## much room there is in it and where its rim is, so that client/body_kit.gd can lay hair under it.

const People := preload("res://tools/models/people.gd")
const Avatar := preload("res://tools/models/avatar.gd")
const Head := preload("res://tools/models/head.gd")
const Paint := preload("res://tools/models/paint.gd")
const Part := People.Part

# As in client/body_kit.gd.
const CROWN := Vector3(0, 1.70, 0)
const WAYS := 48
const UPS := 36
const FROM_UP := -1.1
const ACROSS := 60 ## so many steps from one side to the other, and from front to back, of so much
const STEP := 0.01
const HER := 0.94 ## how large they are on a woman, whose head is smaller
const HER_AT := Vector3(0, -0.006, 0.004)

const SIZE := People.HAT_SIZE ## pixels of the picture of each: four of them are on one
const MIDDLE := Vector3(0, 0, -0.033) ## heads are longer to the front
const ROUND := [24, 12] ## so many corners go round one that is made here, near by and further off

## Where each is among the pictures: on which sheet, and in which corner.
const PLACES := {cap = [0, 0], beanie = [0, 1], peaked = [0, 2], gear = [0, 3], cowboy = [1, 0], straw = [1, 1], fedora = [1, 2], bandana = [1, 3], trucker = [2, 0], bucket = [2, 1], flat = [2, 2], hard = [2, 3]}
## And whom those that are not made here are from.
const FROM: Array[Array] = [["cap", "Male_Adult_17"], ["peaked", "Security_Male_01"], ["gear", "Security_Male_01"], ["hard", "Construction_Male_08"]]

## Hats with a brim. `rim`: how high they sit in front and at the back. `crown`: rings from below
## to above, each how high and how large compared to the lowest one. `brim`: how wide it is in front,
## at the sides and at the back, and how far its edge goes up there. `crease`: how deep and how wide
## the dent along the top is, and how much the front is pinched. `band`: how high that is, and its color.
const MADE := {
	cowboy = {rim = [1.713, 1.682], crown = [[0.0, 1.0], [0.045, 0.985], [0.085, 0.955], [0.112, 0.90], [0.124, 0.74], [0.122, 0.40], [0.120, 0.0]], brim = [0.082, 0.092, 0.080, -0.016, 0.052, -0.012], crease = [0.030, 0.022, 0.10], band = [0.020, Color("2c1b12")]},
	straw = {rim = [1.713, 1.678], crown = [[0.0, 1.0], [0.045, 0.98], [0.080, 0.93], [0.098, 0.78], [0.106, 0.42], [0.108, 0.0]], brim = [0.085, 0.082, 0.082, -0.016, -0.008, -0.020], crease = [0.0, 0.02, 0.0], band = [0.022, Color("3b2a20")]},
	fedora = {rim = [1.713, 1.680], crown = [[0.0, 1.0], [0.045, 0.975], [0.085, 0.92], [0.106, 0.85], [0.114, 0.68], [0.113, 0.38], [0.112, 0.0]], brim = [0.054, 0.048, 0.046, -0.014, 0.004, 0.010], crease = [0.024, 0.020, 0.13], band = [0.030, Color("17181a")]},
	bucket = {rim = [1.712, 1.672], crown = [[0.0, 1.0], [0.045, 0.965], [0.082, 0.90], [0.094, 0.80], [0.099, 0.42], [0.101, 0.0]], brim = [0.046, 0.046, 0.046, -0.034, -0.036, -0.036], crease = [0.0, 0.02, 0.0], band = [0.0, Color.BLACK]},
	flat = {rim = [1.712, 1.668], crown = [[0.0, 1.0], [0.012, 1.10], [0.038, 1.13], [0.068, 0.99], [0.086, 0.64], [0.093, 0.30], [0.095, 0.0]], brim = [0.040, 0.0, 0.0, -0.016, 0.0, 0.0], crease = [0.0, 0.02, 0.0], band = [0.0, Color.BLACK], ahead = 0.016},
}

var people: People ## who makes all the rest
var _trucker: Image ## its picture, which is made with that of a baseball cap
var skulls: Array[PackedFloat32Array] = [] ## how far out a bald head is in each direction, as a hat has it, for men and women


func _init(p: People) -> void:
	people = p
	for sex in 2:
		skulls.append(_skull_of(sex))


## Where a place on a woman's head is for the hat on it.
static func as_his(p: Vector3, sex: int) -> Vector3:
	return p if sex == 0 else CROWN + (p - CROWN - HER_AT) / HER


func _skull_of(sex: int) -> PackedFloat32Array:
	var p := people._whole_skull(sex)
	people._close(p)
	var v := PackedVector3Array()
	var idx := PackedInt32Array()
	for q in p.v:
		v.append(as_his(q, sex))
	for t in range(0, p.idx.size(), 3):
		if Head.off_ear(p.uv[p.idx[t]]) > 1.4:
			idx.append_array(p.idx.slice(t, t + 3))
	return _measured(v, idx, true)


## How far out a surface is from CROWN, for WAYS directions round and UPS from below to above, or 0.
static func _measured(v: PackedVector3Array, idx: PackedInt32Array, outside: bool) -> PackedFloat32Array:
	var o := PackedFloat32Array()
	for u in UPS:
		for w in WAYS:
			o.append(_hit(v, idx, _way(w, lerpf(FROM_UP, PI * 0.5, (u + 0.5) / UPS)), outside))
	if outside: # what is not there, below an ear, is like what is beside it
		for again in 6:
			for u in UPS:
				for w in WAYS:
					if o[u * WAYS + w] <= 0.0:
						var sum := 0.0
						var n := 0
						for by: int in [-1, 1]:
							var near := o[u * WAYS + posmod(w + by, WAYS)]
							if near > 0.0:
								sum += near
								n += 1
						if n > 0:
							o[u * WAYS + w] = sum / n
	return o


static func _way(w: float, up: float) -> Vector3:
	return Vector3(cos(TAU * w / WAYS) * cos(up), sin(up), sin(TAU * w / WAYS) * cos(up))


static func _hit(v: PackedVector3Array, idx: PackedInt32Array, to: Vector3, outside: bool) -> float:
	var best := 0.0
	for t in range(0, idx.size(), 3):
		var hit: Variant = Geometry3D.ray_intersects_triangle(CROWN, to, v[idx[t]], v[idx[t + 1]], v[idx[t + 2]])
		if hit != null:
			var far := CROWN.distance_to(hit)
			if best == 0.0 or (far > best) == outside:
				best = far
	return best


## The room in a hat, out of that part of it that is round the head, and where its rim is: for each
## way how far up that is, and then how far out.
func _room(p: Part, covers := 0.03) -> Dictionary:
	var inside := _measured(p.v, p.idx, false)
	var up := PackedFloat32Array()
	var out := PackedFloat32Array()
	for w in WAYS:
		var low := FROM_UP
		var far := 0.0
		while low < 0.9:
			far = _hit(p.v, p.idx, _way(w, low), false)
			if far > 0.0:
				break
			low += 0.01
		up.append(low)
		out.append(far)
	return {inside = inside, rim = up + out, covers = covers}


## How far down a hat comes for each place, by steps of BodyKit.STEP: whatever hangs out below it
## stays below that. 9 where there is no hat.
static func _brim(p: Part) -> PackedFloat32Array:
	var o := PackedFloat32Array()
	o.resize(ACROSS * ACROSS)
	o.fill(9.0)
	for t in range(0, p.idx.size(), 3):
		var q: Array[Vector3] = []
		for k in 3:
			q.append((p.v[p.idx[t + k]] - CROWN) / STEP + Vector3(1, 0, 1) * (ACROSS / 2))
		var all := (q[1].x - q[0].x) * (q[2].z - q[0].z) - (q[2].x - q[0].x) * (q[1].z - q[0].z)
		if absf(all) < 1e-9:
			continue
		for z in range(maxi(ceili(minf(q[0].z, minf(q[1].z, q[2].z))), 0), mini(floori(maxf(q[0].z, maxf(q[1].z, q[2].z))), ACROSS - 1) + 1):
			for x in range(maxi(ceili(minf(q[0].x, minf(q[1].x, q[2].x))), 0), mini(floori(maxf(q[0].x, maxf(q[1].x, q[2].x))), ACROSS - 1) + 1):
				var b := ((x - q[0].x) * (q[2].z - q[0].z) - (q[2].x - q[0].x) * (z - q[0].z)) / all
				var c := ((q[1].x - q[0].x) * (z - q[0].z) - (x - q[0].x) * (q[1].z - q[0].z)) / all
				if b >= 0.0 and c >= 0.0 and b + c <= 1.0:
					o[z * ACROSS + x] = minf(o[z * ACROSS + x], (q[0].y + (q[1].y - q[0].y) * b + (q[2].y - q[0].y) * c) * STEP)
	return o


## Out of a table for directions.
static func _read(table: PackedFloat32Array, d: Vector3) -> float:
	var way := fposmod(atan2(d.z, d.x) / TAU, 1.0) * WAYS
	var up := (asin(d.normalized().y) - FROM_UP) / (PI * 0.5 - FROM_UP) * UPS - 0.5
	var w := int(way) % WAYS
	var u := clampi(floori(up), 0, UPS - 1)
	var u2 := mini(u + 1, UPS - 1)
	var t := way - floorf(way)
	return lerpf(lerpf(table[u * WAYS + w], table[u * WAYS + (w + 1) % WAYS], t), lerpf(table[u2 * WAYS + w], table[u2 * WAYS + (w + 1) % WAYS], t), clampf(up - u, 0.0, 1.0))


func make() -> void:
	var sheets: Array[Image] = []
	for k in 3:
		sheets.append(Image.create_empty(SIZE * 2, SIZE * 2, false, Image.FORMAT_RGBA8))
	var put := func(called: String, img: Image) -> void:
		var at: Array = PLACES[called]
		sheets[at[0]].blit_rect(img, Rect2i(0, 0, SIZE, SIZE), Vector2i(at[1] % 2, at[1] / 2) * SIZE)
	for about in FROM:
		put.call(about[0], _taken(about[0], about[1]))
	put.call("trucker", _trucker)
	put.call("beanie", _knit())
	_keep("beanie", _beanie(24, 5, -0.006), _beanie(12, 2, -0.006), _room(_beanie(24, 5, 0.002), 0.02))
	for called: String in MADE:
		var near := _made(called, 0)
		var plain := _made(called, 1)
		_keep(called, near[0], plain[0], _room(near[1]))
		put.call(called, _drawn(called))
	var tied := _bandana(0)
	_keep("bandana", tied[0], _bandana(1)[0], _room(tied[1], 0.02))
	put.call("bandana", _drawn("bandana"))
	for k in 3:
		people._keep_it("cuts", "hats%d" % k, sheets[k])


func _keep(called: String, near: Part, plain: Part, room: Dictionary) -> void:
	var it := {near = near.arrays(), plain = plain.arrays()}
	it.merge(room)
	it.brim = _brim(near)
	people._keep_part(people.out.hats, called, it)
	print("%-8s %d, %d triangles, its rim is %.3f up in front and %.3f at the back" % [called, near.idx.size() / 3, plain.idx.size() / 3, room.rim[WAYS * 3 / 4], room.rim[WAYS / 4]])


## Puts all of a piece where its picture is.
func _onto(p: Part, called: String) -> void:
	var at: Array = PLACES[called]
	var sheet: int = people.slots.cuts.find("hats%d" % at[0])
	for i in p.v.size():
		p.uv[i] = (p.uv[i].clamp(Vector2.ONE * 0.002, Vector2.ONE * 0.998) + Vector2(at[1] % 2, at[1] / 2)) * 0.5
		p.layer[i] = sheet
		p.limb[i] = Avatar.TORSO if called == "gear" else Avatar.HEAD
		p.goes[i] = Color(0, 1, 0, 0)


# ------------------------------------------------------------ from the library

func _taken(called: String, whose: String) -> Image:
	var h := people._head(whose)
	var gear := called == "gear"
	var s: Avatar.Layer = h.a.skins.equipment if gear else h.a.skins.helmet if called == "hard" else h.s
	var is_in := func(t: int) -> bool:
		if gear:
			return true
		var q: Dictionary = s.islands[s.island[s.idx[t]]]
		if called == "hard": # without the straps inside
			return q.number < 3
		var mid := (s.v[s.idx[t]] + s.v[s.idx[t + 1]] + s.v[s.idx[t + 2]]) / 3.0
		return q.number != h.main and not h.is_inside(q) and mid.y > 1.63 and q.many != 126 and not (called == "cap" and q.many < 50 and q.box.size.x < 0.03)
	var p := Part.of(s, People.HAT, 0, is_in)
	var dome := Part.of(s, People.HAT, 0, func(t: int) -> bool: # what is round the head, without a visor
			if not is_in.call(t):
				return false
			if called == "cap":
				return s.islands[s.island[s.idx[t]]].many > 200
			if called == "hard":
				return s.island[s.idx[t]] == 0
			return true)
	if called == "cap": # he wears it a little to the side, and high on his forehead
		for q: Part in [p, dome]:
			_turn(q, Basis(Vector3.RIGHT, -0.17) * Basis(Vector3.UP, -0.134))
	var img := Image.load_from_file(h.a.pictures.equipment if gear else h.a.pictures.helmet if called == "hard" else h.a.pictures.head)
	img.convert(Image.FORMAT_RGBA8)
	img.resize(SIZE, SIZE, Image.INTERPOLATE_LANCZOS)
	var px := img.get_data()
	var pieces := PackedInt32Array()
	pieces.resize(SIZE * SIZE)
	pieces.fill(-1)
	var where := PackedVector3Array() # the place on the hat that each of them is
	where.resize(SIZE * SIZE)
	for t in range(0, p.idx.size(), 3):
		var a := p.v[p.idx[t]]
		var b := p.v[p.idx[t + 1]]
		var c := p.v[p.idx[t + 2]]
		Paint.fill(p.uv[p.idx[t]] * SIZE, p.uv[p.idx[t + 1]] * SIZE, p.uv[p.idx[t + 2]] * SIZE, SIZE, func(i: int, w: Vector3) -> void:
				pieces[i] = 0
				where[i] = a * w.x + b * w.y + c * w.z)
	var lights := PackedVector3Array()
	lights.resize(SIZE * SIZE)
	var those := PackedInt32Array()
	for i in SIZE * SIZE:
		if pieces[i] == 0:
			var c := Color8(px[i * 4], px[i * 4 + 1], px[i * 4 + 2]).srgb_to_linear()
			lights[i] = Vector3(c.r, c.g, c.b)
			if called != "peaked" or i / SIZE > SIZE * 0.62 and i % SIZE > SIZE * 0.68:
				those.append(i)
	var middle := Paint.middle(lights, those)
	for i in SIZE * SIZE:
		var c := lights[i] if gear else Vector3.ONE * lights[i].dot(Paint.LUMA) / middle.dot(Paint.LUMA)
		for k in 3:
			px[i * 4 + k] = Paint.byte(c[k] / People.GAIN)
		px[i * 4 + 3] = 255
	if called == "cap":
		_others(p, dome, px, pieces, where)
	Paint.grow(px, SIZE, pieces)
	_onto(p, called)
	var near := p.simpler(700 if gear else 420)
	var plain := p.simpler(120 if gear else 90, 0.02)
	if gear:
		people._keep_part(people.out.hats, called, {near = near.arrays(), plain = plain.arrays()})
	else:
		_keep(called, near, plain, _room(dome))
	return Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_RGBA8, px)


## Somebody wears it another way. A cap gives way to the head in it.
func _turn(p: Part, by: Basis) -> void:
	for i in p.v.size():
		p.v[i] = by * (p.v[i] - CROWN - MIDDLE) + CROWN + MIDDLE
		p.n[i] = by * p.n[i]
		var d := p.v[i] - CROWN
		var least := _read(skulls[0], d) + 0.006
		if d.length() < least:
			p.v[i] = CROWN + d.normalized() * least


## Two more out of a baseball cap: a trucker's, white in front and with a mesh behind, and the same
## cap worn backward, with its back pulled down to the forehead.
func _others(p: Part, dome: Part, px: PackedByteArray, pieces: PackedInt32Array, where: PackedVector3Array) -> void:
	var img := px.duplicate()
	for i in SIZE * SIZE:
		if pieces[i] < 0:
			continue
		var d := where[i] - CROWN
		var on_head := d.length() < _read(skulls[0], d) + 0.030
		var side := absf(wrapf(atan2(d.x, -(d.z + 0.033)), -PI, PI))
		if not on_head:
			continue
		if side < 1.02:
			for k in 3:
				img[i * 4 + k] = Paint.byte(minf(Paint.light(px[i * 4], px[i * 4 + 1], px[i * 4 + 2])[k] * People.GAIN * 0.80, 0.95) / People.GAIN)
			img[i * 4 + 3] = 0
		else: # the holes in the mesh
			var hole := fposmod(side * 0.085 / 0.0042, 1.0) - 0.5
			var hole2 := fposmod(where[i].y / 0.0042 + floorf(side * 0.085 / 0.0042) * 0.5, 1.0) - 0.5
			if Vector2(hole, hole2).length() < 0.30:
				for k in 3:
					img[i * 4 + k] = Paint.byte(Paint.light(px[i * 4], px[i * 4 + 1], px[i * 4 + 2])[k] * 0.35)
	Paint.grow(img, SIZE, pieces)
	var near := p.simpler(420)
	var plain := p.simpler(90, 0.02)
	for q: Part in [near, plain]:
		_onto(q, "trucker")
	_keep("trucker", near, plain, _room(dome))
	_trucker = Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_RGBA8, img)
	var back := p.with(p.idx)
	var back_dome := dome.with(dome.idx)
	for q: Part in [back, back_dome]:
		_turn(q, Basis(Vector3.RIGHT, 0.50) * Basis(Vector3.UP, PI + 0.16))
	near = back.simpler(420)
	plain = back.simpler(90, 0.02)
	for q: Part in [near, plain]:
		_onto(q, "cap")
	_keep("backwards", near, plain, _room(back_dome))


# ------------------------------------------------------------ made here

## How far out from the middle of the head its skin is there, level.
func _level(out: Vector3, y: float) -> float:
	var far := 0.05
	for again in 24: # from direction to direction until it is as high as that
		var p := Vector3(0, y, 0) + MIDDLE + out * far
		var d := p - CROWN
		far += (_read(skulls[0], d) - d.length()) * 0.6
	return far


## One with a brim: the whole of it, and the crown alone. Which way it goes round begins at the back.
func _made(called: String, level: int) -> Array:
	var about: Dictionary = MADE[called]
	var round_: int = ROUND[level]
	var rings: Array = about.crown
	if level == 1:
		rings = [rings[0], rings[2], rings[rings.size() - 3], rings[-1]]
	var high: float = about.crown[-1][0]
	var base := PackedVector3Array()
	var outs := PackedVector3Array()
	for k in round_ + 1:
		var a := TAU * (k % round_) / round_ + PI * 0.5
		var out := Vector3(cos(a), 0, sin(a))
		var y := lerpf(about.rim[0], about.rim[1], smoothstep(-1.0, 1.0, out.z))
		outs.append(out)
		base.append(Vector3(0, y, 0) + MIDDLE + out * (_level(out, y) + 0.0045) / (cos(PI / round_) if level == 1 else 1.0))
	var was := base.duplicate()
	for k in round_ + 1: # a hat is even, whatever is in it
		base[k] = was[k].lerp((was[posmod(k - 1, round_)] + was[(k + 1) % round_]) * 0.5, 0.4)
	var crown: Array[PackedVector3Array] = []
	var mean: float = (about.rim[0] + about.rim[1]) * 0.5
	for ring: Array in rings:
		var row := PackedVector3Array()
		for k in round_ + 1:
			var t := clampf(ring[0] / high, 0.0, 1.0)
			var mid := Vector3(0, mean, 0) + MIDDLE
			var flat_ := (base[k] - mid) * Vector3(1, 0, 1)
			var pinch: float = about.crease[2] * smoothstep(0.55, 0.95, t) * exp(-pow((absf(atan2(outs[k].x, -outs[k].z)) - 0.62) / 0.30, 2.0))
			var p: Vector3 = mid + flat_ * ring[1] * (1.0 - pinch) + Vector3(0, lerpf(base[k].y - mean, 0.0, t) + ring[0], 0)
			p.y -= about.crease[0] * exp(-pow(p.x / about.crease[1], 2.0)) * smoothstep(0.97, 0.80, ring[1])
			if about.has("ahead"): # a flat cap leans over to the front
				p.z -= about.ahead * sin(PI * minf(t, 0.5))
				p.y -= 0.030 * maxf(-outs[k].z, 0.0) * smoothstep(0.1, 0.5, t) * ring[1]
			row.append(p)
		crown.append(row)
	var vs := PackedFloat32Array()
	for ring: Array in rings:
		vs.append(lerpf(0.36, 0.74, ring[0] / high) if ring[1] > 0.8 or ring[0] < high * 0.6 else lerpf(0.99, 0.76, ring[1] / 0.8))
	var dome := Part.new()
	_strip(dome, crown, vs)
	var all := Part.new()
	_strip(all, crown, vs)
	var wide: Array = about.brim
	var top: Array[PackedVector3Array] = []
	for f: float in ([0.0, 0.5, 1.0] if level == 0 else [0.0, 1.0]):
		var row := PackedVector3Array()
		for k in round_ + 1:
			var ahead := maxf(-outs[k].z, 0.0) * maxf(-outs[k].z, 0.0)
			var back := maxf(outs[k].z, 0.0) * maxf(outs[k].z, 0.0)
			var side := 1.0 - ahead - back
			if called == "flat":
				ahead = smoothstep(0.35, 0.95, -outs[k].z)
			var w: float = ahead * wide[0] + side * wide[1] + back * wide[2]
			var up: float = ahead * wide[3] + side * wide[4] + back * wide[5]
			if called == "straw":
				up += 0.005 * sin(TAU * k / round_ * 3.0 + 0.7)
			row.append(base[k] + outs[k] * w * f + Vector3(0, up * pow(f, 1.7 if called == "cowboy" else 1.1), 0))
		top.append(row)
	_strip(all, top, PackedFloat32Array([0.34, 0.25, 0.16]) if level == 0 else PackedFloat32Array([0.34, 0.16]), true)
	var under: Array[PackedVector3Array] = [top[-1]]
	for f in range(top.size() - 1, -1, -1):
		var row := PackedVector3Array()
		for k in round_ + 1:
			row.append(top[f][k] - Vector3(0, 0.0025, 0) * (1.0 if f > 0 or about.brim[1] > 0.0 else 0.0))
		under.append(row)
	_strip(all, under, PackedFloat32Array([0.16, 0.14, 0.08, 0.01]) if level == 0 else PackedFloat32Array([0.16, 0.14, 0.01]), true)
	for p: Part in [all]:
		_onto(p, called)
	return [all, dome]


## A surface through rings of corners, each of which begins again where it ends.
static func _strip(p: Part, rings: Array[PackedVector3Array], vs: PackedFloat32Array, turned := false) -> void:
	var from := p.v.size()
	var many := rings[0].size()
	var looks := PackedVector3Array()
	looks.resize(many * rings.size())
	for r in rings.size():
		for k in many:
			p.v.append(rings[r][k])
			p.uv.append(Vector2(float(k) / (many - 1), 1.0 - vs[r]))
			p.n.append(Vector3.UP)
			p.limb.append(Avatar.HEAD)
			p.goes.append(Color(0, 1, 0, 0))
			p.stuff.append(People.HAT)
			p.layer.append(0)
			p.id.append(0)
			p.moves.append(0.0)
	for r in rings.size() - 1:
		for k in many - 1:
			var a := r * many + k
			var b := a + many
			for three: Array in [[a, a + 1, b], [a + 1, b + 1, b]]:
				if turned:
					three.reverse()
				var side := (p.v[from + three[1]] - p.v[from + three[0]]).cross(p.v[from + three[2]] - p.v[from + three[0]])
				if side.length_squared() < 1e-15:
					continue
				for i: int in three:
					p.idx.append(from + i)
					looks[i] -= side
	for r in rings.size():
		looks[r * many] += looks[r * many + many - 1]
		looks[r * many + many - 1] = looks[r * many]
		if rings[r][0].distance_to(rings[r][many / 2]) < 0.001: # all of them are the one on top
			var sum := Vector3.ZERO
			for k in many:
				sum += looks[r * many + k]
			for k in many:
				looks[r * many + k] = sum
	for i in looks.size():
		p.n[from + i] = looks[i].normalized() if looks[i].length_squared() > 0.0 else Vector3.UP


## A cloth over the head, tied at the back, with the two ends of it hanging down there.
func _bandana(level: int) -> Array:
	var round_: int = ROUND[level]
	var rings := 6 if level == 0 else 3
	var rows: Array[PackedVector3Array] = []
	var vs := PackedFloat32Array()
	for r in rings:
		var row := PackedVector3Array()
		var t := float(r) / (rings - 1)
		for k in round_ + 1:
			var a := TAU * (k % round_) / round_ + PI * 0.5
			var out := Vector3(cos(a), 0, sin(a))
			var y := lerpf(1.710, 1.648, smoothstep(-0.9, 0.8, out.z))
			var low := (Vector3(0, y, 0) + MIDDLE + out * _level(out, y)) - CROWN
			var from := asin(low.normalized().y)
			var up := lerpf(from, PI * 0.5, t)
			var flat_ := Vector3(low.x, 0, low.z).normalized()
			var to := flat_ * cos(up) + Vector3.UP * sin(up)
			row.append(CROWN + to * (_read(skulls[0], to) + 0.005 + 0.003 * sin(PI * t)) / (cos(PI / round_) if level == 1 and r < rings - 1 else 1.0))
		rows.append(row)
		vs.append(lerpf(0.30, 0.99, t))
	var dome := Part.new()
	_strip(dome, rows, vs)
	var all := Part.new()
	_strip(all, rows, vs)
	var knot := rows[0][0] + Vector3(0, 0.006, 0.006)
	var ball: Array[PackedVector3Array] = []
	for r in 4:
		var row := PackedVector3Array()
		for k in 7:
			var a := TAU * (k % 6) / 6.0
			var b := PI * r / 3.0
			row.append(knot + Vector3(cos(b) * 0.020, sin(b) * cos(a) * 0.011, sin(b) * sin(a) * 0.010))
		ball.append(row)
	if level == 0:
		_strip(all, ball, PackedFloat32Array([0.24, 0.26, 0.28, 0.29]))
	for side: float in [-1.0, 1.0]: # both are seen from both sides
		var a := knot + Vector3(side * 0.006, -0.002, 0.004)
		var b := a + Vector3(side * 0.022, -0.045, 0.016)
		var c := b + Vector3(side * 0.008, -0.050, 0.002)
		var tail: Array[PackedVector3Array] = [PackedVector3Array([a - Vector3(0.006, 0, 0), a + Vector3(0.006, 0, 0)]), PackedVector3Array([b - Vector3(0.016, -0.004, 0), b + Vector3(0.016, 0.004, 0)]), PackedVector3Array([c - Vector3(0.011, 0, 0), c + Vector3(0.011, 0.004, 0)])]
		for turned: bool in [false, true]:
			_strip(all, tail, PackedFloat32Array([0.20, 0.12, 0.02]), turned)
	_onto(all, "bandana")
	return [all, dome]


## What each of those is made of: how light it is from place to place, and where it is not dyed.
## It goes round from left to right, and from the edge of the brim below to the top above.
func _drawn(called: String) -> Image:
	var bytes := PackedByteArray()
	var rough := FastNoiseLite.new()
	rough.seed = hash(called)
	rough.frequency = 0.02
	rough.fractal_octaves = 4
	var fine := FastNoiseLite.new()
	fine.seed = hash(called) + 1
	fine.frequency = 0.35
	var about: Dictionary = MADE.get(called, {})
	var high: float = about.crown[-1][0] if not about.is_empty() else 0.1
	var band: float = lerpf(0.36, 0.74, about.band[0] / high) if not about.is_empty() and about.band[0] > 0.0 else 0.0
	for y in SIZE:
		var v := 1.0 - (y + 0.5) / SIZE
		for x in SIZE:
			var u := (x + 0.5) / SIZE
			var light := 1.0 + 0.06 * rough.get_noise_2d(x, y) + 0.05 * fine.get_noise_2d(x, y)
			var dyed := 1.0
			var own := Color.BLACK
			match called:
				"straw":
					var row := fposmod(v * 52.0, 1.0)
					var lean := 1.0 if int(v * 52.0) % 2 == 0 else -1.0
					var strand := fposmod(u * 110.0 + lean * row * 0.9, 1.0)
					light *= lerpf(0.62, 1.12, pow(sin(PI * row), 0.6)) * lerpf(0.80, 1.06, sin(PI * strand))
				"flat":
					var bone := fposmod(u * 64.0 + absf(fposmod(v * 40.0, 2.0) - 1.0) * 1.0, 1.0)
					light *= 0.82 + 0.30 * smoothstep(0.35, 0.65, bone) + 0.10 * fine.get_noise_2d(x * 0.7, y * 0.7)
					var check := minf(absf(fposmod(u * 9.0, 1.0) - 0.5), absf(fposmod(v * 7.0, 1.0) - 0.5))
					light *= 0.84 if check < 0.03 else 1.0
				"bucket":
					light *= 0.95 + 0.07 * sin(TAU * u * 150.0) * sin(TAU * v * 120.0)
					for seam: float in [0.18, 0.205, 0.23, 0.255, 0.28, 0.305, 0.36, 0.735]:
						light *= 1.0 - 0.28 * smoothstep(0.0035, 0.001, absf(v - seam))
				"bandana":
					light *= 0.97 + 0.05 * sin(TAU * u * 170.0) * sin(TAU * v * 150.0)
					var cell := Vector2(u * 15.0, v * 11.0)
					cell.x += 0.5 * (int(cell.y) % 2)
					var d := Vector2(fposmod(cell.x, 1.0) - 0.5, fposmod(cell.y, 1.0) - 0.5)
					var bow := d.rotated(0.7)
					var drop := Vector2(bow.x * (1.5 + bow.y * 1.6), bow.y).length()
					if drop < 0.30 and drop > 0.22 or drop < 0.11 or v > 0.325 and v < 0.337 or v > 0.35 and v < 0.356:
						dyed = 0.0
						own = Color("dcd8cf")
				_: # felt
					light *= 1.0 + 0.05 * rough.get_noise_2d(x * 2.0, y * 0.5)
			if band > 0.0 and v > 0.353 and v < band:
				dyed = 0.0
				own = about.band[1]
				light = 1.0 + 0.10 * sin(TAU * v * 120.0) if called != "cowboy" else 1.0 + 0.12 * fine.get_noise_2d(x, y)
				light *= 0.72 if v < 0.357 or v > band - 0.005 else 1.0
			if not about.is_empty():
				# Darker in the corner where brim and crown meet, and where the brim is seen from below.
				light *= 1.0 - 0.30 * smoothstep(0.022, 0.0, absf(v - 0.35)) - (0.25 if v < 0.15 else 0.0)
			var c := Vector3.ONE * light
			if dyed < 0.5:
				var l := own.srgb_to_linear()
				c = Vector3(l.r, l.g, l.b) * light
			for k in 3:
				bytes.append(Paint.byte(c[k] / People.GAIN))
			bytes.append(roundi(dyed * 255.0))
	return Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_RGBA8, bytes)


## A knitted hat, by hand: a cuff all round, down to the ears and lower at the back, and above it
## a dome that sits a little loose. `round_` corners go round it, `high` from the cuff to the top,
## and its rim ends that far out from the skin.
func _beanie(round_: int, high: int, rim: float) -> Part:
	var skull := people._skull(0)
	var from := Vector3(0, 1.70, 0)
	var far := func(to: Vector3) -> float: # the head there, without its ears
		var best := 0.0
		for t in range(0, skull.idx.size(), 3):
			if Head.off_ear(skull.uv[skull.idx[t]]) > 1.4:
				var hit: Variant = Geometry3D.ray_intersects_triangle(from, to, skull.v[skull.idx[t]], skull.v[skull.idx[t + 1]], skull.v[skull.idx[t + 2]])
				if hit != null:
					best = maxf(best, from.distance_to(hit))
		return best
	var p := Part.new()
	var cuff := 0.034
	var rows := 5 + high
	var all := PackedVector3Array()
	for k in round_ + 1:
		var way := TAU * (k % round_) / round_
		var out_ := Vector3(cos(way), 0, sin(way))
		var low := -0.7
		var r := 0.0
		while low < 0.6: # where its rim is
			var hit: float = far.call(out_ * cos(low) + Vector3.UP * sin(low))
			if hit > 0.0:
				r = hit
				if from.y + sin(low) * r > lerpf(1.708, 1.628, smoothstep(-0.10, 0.06, out_.z * cos(low) * r)):
					break
			low += 0.02
		var top := low + cuff / r
		for row in rows:
			var up := top
			var off := 0.006
			var v := 0.30
			match row:
				0:
					up = low
					off = rim
					v = 0.01
				1:
					up = low - 0.02
					off = 0.0085
					v = 0.03
				2:
					up = (low + top) * 0.5
					off = 0.011
					v = 0.15
				3:
					off = 0.010
					v = 0.27
				_:
					var f := float(row - 4) / high
					up = lerpf(top + 0.02, PI * 0.5, f)
					off = 0.0055 + 0.012 * f
					v = lerpf(0.30, 0.99, f)
			var to := out_ * cos(up) + Vector3.UP * sin(up)
			var hit: float = far.call(to)
			r = hit if hit > 0.0 else r
			# (With few corners it is wider, for it is nearer in the middle between two of them.)
			all.append(from + to * (r + off) / (cos(PI / round_) if row > 0 else 1.0) + Vector3(0, 0, 0.012) * maxf(sin(up), 0.0))
			p.uv.append(Vector2(float(k) / round_, 1.0 - v))
	for again in 2: # it lies smoothly, whatever is under it
		var was := all.duplicate()
		for k in round_ + 1:
			for row in range(1, rows - 1):
				var before := was[posmod(k - 1, round_) * rows + row]
				var after := was[posmod(k + 1, round_) * rows + row]
				all[k * rows + row] = was[k * rows + row].lerp((before + after) * 0.5, 0.35)
	p.v = all
	var looks := PackedVector3Array()
	looks.resize(all.size())
	for k in round_:
		for row in rows - 1:
			var a := k * rows + row
			var b := a + rows
			for three: Array in [[a, b, a + 1], [b, b + 1, a + 1]]:
				var side: Vector3 = (all[three[1]] - all[three[0]]).cross(all[three[2]] - all[three[0]])
				if side.length_squared() < 1e-14:
					continue
				p.idx.append_array(PackedInt32Array(three))
				for i: int in three:
					looks[i] -= side
	for row in rows: # and goes on where it began
		looks[row] += looks[round_ * rows + row]
		looks[round_ * rows + row] = looks[row]
	var up_ := Vector3.ZERO
	for k in round_ + 1:
		up_ += looks[k * rows + rows - 1]
	for i in all.size():
		p.n.append((up_ if i % rows == rows - 1 else looks[i]).normalized())
		p.limb.append(Avatar.HEAD)
		p.goes.append(Color(0, 1, 0, 0))
		p.stuff.append(People.HAT)
		p.layer.append(0)
		p.id.append(0)
		p.moves.append(0.0)
	_onto(p, "beanie")
	return p


## What it is knitted like: ribs from below to above, each a row of stitches.
func _knit() -> Image:
	var bytes := PackedByteArray()
	for y in SIZE:
		var v := 1.0 - (y + 0.5) / SIZE
		for x in SIZE:
			var rib := fposmod((x + 0.5) / SIZE * 44.0, 1.0)
			var light := lerpf(0.50, 1.10, pow(sin(PI * rib), 0.7))
			light *= 1.0 + 0.16 * sin(TAU * (v * 46.0 + absf(rib - 0.5)))
			light *= 1.0 - 0.45 * smoothstep(0.02, 0.0, absf(v - 0.29) - 0.008) - 0.3 * smoothstep(0.05, 0.0, v)
			for k in 3:
				bytes.append(Paint.byte(light / People.GAIN))
			bytes.append(255)
	return Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_RGBA8, bytes)
