extends RefCounted
## The head of somebody of the Microsoft Rocketbox library, and what is where on its picture. All
## men there have the same mesh for a face and the same place on the picture for each corner of it,
## and so have all women: that is what lets a face go with somebody else's hair.

const Avatar := preload("res://tools/models/avatar.gd")
const Paint := preload("res://tools/models/paint.gd")
const Head := preload("res://tools/models/head.gd")

const SIZE := 1024 ## pixels of its picture here, a side
const GRID := 64 ## how finely it is measured how light the skin is from place to place
## Where on the picture the face is that goes from one head to the other, and half of how wide
## and high that is.
const MIDDLE := Vector2(0.5, 0.325)
const HALF := Vector2(0.155, 0.182)
const EAR := Rect2(0.242, 0.352, 0.034, 0.066) ## and an ear: the other one is the same mirrored

var a: Avatar
var s: Avatar.Layer
var main := 0 ## the piece with the face
var lin := PackedVector3Array() ## the picture
var at := PackedVector3Array() ## where on the head each place of it is, or far below
var skin := Vector3.ONE ## the cheeks
var hair := Vector3.ONE
var raw := PackedFloat32Array() ## how much like hair each place is
var hairy := PackedFloat32Array() ## how much hair of the head there is, without brows and beards
var near_hair := PackedFloat32Array() ## the same, spread out a little
var by_hair := PackedFloat32Array() ## and further
var tone := PackedVector3Array() ## for GRID places a side, how light the skin is compared to the cheeks
var sure := PackedFloat32Array() ## and how much skin there is to tell it from
## Each corner of that piece once: where it is on the picture and on the head.
var uvs := PackedVector2Array()
var places := PackedVector3Array()
var looks := PackedVector3Array()
var _which := PackedInt32Array() ## for each corner of the mesh its number among those
var _tri := PackedInt32Array() ## which triangle is where on the picture


## `about` is a row of CUTS in people.gd: whose hair it is and what to know about it.
func _init(whose: Avatar, about := {}) -> void:
	a = whose
	s = a.skins.head
	for q in s.islands:
		if q.many > s.islands[main].many:
			main = q.number
	var known := {}
	_which.resize(s.v.size())
	for i in s.v.size():
		if s.island[i] == main:
			var key := Vector2i((s.uv[i] * 8192.0).round())
			if not known.has(key):
				known[key] = uvs.size()
				uvs.append(s.uv[i])
				places.append(s.v[i])
				looks.append(s.n[i])
			_which[i] = known[key]
	var img := Image.load_from_file(a.pictures.head)
	img.convert(Image.FORMAT_RGB8)
	img.resize(SIZE, SIZE, Image.INTERPOLATE_LANCZOS)
	var px := img.get_data()
	at.resize(SIZE * SIZE)
	at.fill(Vector3(0, -9, 0))
	_tri.resize(SIZE * SIZE)
	_tri.fill(-1)
	lin.resize(SIZE * SIZE)
	for i in SIZE * SIZE:
		lin[i] = Paint.light(px[i * 3], px[i * 3 + 1], px[i * 3 + 2])
	for t in range(0, s.idx.size(), 3):
		if s.island[s.idx[t]] == main:
			var p := s.v[s.idx[t]]
			var q := s.v[s.idx[t + 1]]
			var r := s.v[s.idx[t + 2]]
			Paint.fill(s.uv[s.idx[t]] * SIZE, s.uv[s.idx[t + 1]] * SIZE, s.uv[s.idx[t + 2]] * SIZE, SIZE, func(i: int, w: Vector3) -> void:
					at[i] = p * w.x + q * w.y + r * w.z
					_tri[i] = t)
	_find_hair(about)
	near_hair = _round(9)
	by_hair = _round(22)
	for i in SIZE * SIZE: # ears are everybody's
		by_hair[i] *= smoothstep(1.0, 1.35, off_ear((Vector2(i % SIZE, i / SIZE) + Vector2(0.5, 0.5)) / SIZE))
	_find_tone()


## How far a place on the picture is from the middle of the face, 1 where that ends.
static func off(uv: Vector2) -> float:
	return ((uv - MIDDLE) / HALF).length()


## And the same for an ear.
static func off_ear(uv: Vector2, ear := EAR) -> float:
	return ((Vector2(minf(uv.x, 1.0 - uv.x), uv.y) - ear.position) / ear.size).length()


## How much hair there is so far round each place, of what there is of the head.
func _round(by: int) -> PackedFloat32Array:
	var there := PackedFloat32Array()
	there.resize(SIZE * SIZE)
	for i in SIZE * SIZE:
		there[i] = float(at[i].y > 0.0)
	var o := Paint.softer(hairy, by, SIZE)
	there = Paint.softer(there, by, SIZE)
	for i in SIZE * SIZE:
		o[i] = minf(o[i] / maxf(there[i], 0.05), 1.0)
	return o


func _find_hair(about: Dictionary) -> void:
	var cheeks := PackedInt32Array()
	var crown := PackedInt32Array()
	for i in range(0, SIZE * SIZE, 5):
		var p := at[i]
		if p.z < -0.05 and p.y > 1.60 and p.y < 1.64 and absf(p.x) > 0.022 and absf(p.x) < 0.05:
			cheeks.append(i)
		elif p.y > 1.735:
			crown.append(i)
	# Long hair is in pieces of its own.
	var seeds := PackedInt32Array()
	for t in range(0, s.idx.size(), 3):
		var q: Dictionary = s.islands[s.island[s.idx[t]]]
		if q.number != main and q.many > 24 and not is_inside(q):
			var mid := (s.uv[s.idx[t]] + s.uv[s.idx[t + 1]] + s.uv[s.idx[t + 2]]) / 3.0 * SIZE
			for k in 8:
				crown.append(clampi(int(mid.y) + k / 4, 0, SIZE - 1) * SIZE + clampi(int(mid.x) + k % 4, 0, SIZE - 1))
	skin = Paint.middle(lin, cheeks)
	hair = Paint.middle(lin, crown)
	raw.resize(SIZE * SIZE)
	hairy.resize(SIZE * SIZE)
	if about.get("bald", false):
		return
	var skin_seen := Paint.seen(skin)
	var hair_seen := Paint.seen(hair)
	var x := (hair_seen - skin_seen) * Vector3(1, 2, 2)
	var ear: Rect2 = about.get("ear", EAR)
	var allowed := PackedFloat32Array()
	allowed.resize(SIZE * SIZE)
	var highest := 0.0
	for p in places:
		highest = maxf(highest, p.y)
	var much := PackedFloat32Array() # how much of it, as light mixes
	much.resize(SIZE * SIZE)
	for i in SIZE * SIZE:
		var p := at[i]
		if p.y < 0.0:
			continue
		var c := Paint.seen(lin[i])
		raw[i] = smoothstep(0.24, 0.80, ((c - skin_seen) * Vector3(1, 2, 2)).dot(x) / maxf(x.length_squared(), 0.0001))
		much[i] = clampf(((skin - lin[i]).dot(skin - hair) / (skin - hair).length_squared() - 0.10) / 0.78, 0.0, 1.0)
		var ok := smoothstep(1.495, 1.515, p.y)
		if ear.size.x > 0.0: # what is dark in an ear is no hair
			var off_ := off_ear((Vector2(i % SIZE, i / SIZE) + Vector2(0.5, 0.5)) / SIZE, ear)
			ok *= maxf(smoothstep(0.92, 1.08, off_), smoothstep(0.55, 0.80, raw[i]) * smoothstep(0.72, 0.85, off_))
			if i / SIZE > ear.position.y * SIZE: # nor is the shadow round its lobe
				ok *= smoothstep(1.35, 1.55, off_)
		if not a.woman: # only short sideburns
			ok *= 1.0 - smoothstep(1.645, 1.625, p.y) * smoothstep(-0.018, -0.030, p.z)
		var uv := (Vector2(i % SIZE, i / SIZE) + Vector2(0.5, 0.5)) / SIZE
		for r: Rect2 in about.get("bare", []):
			if r.has_point(uv):
				ok = 0.0
		for r: Rect2 in about.get("full", []):
			if r.has_point(uv):
				ok = 1.0
				raw[i] = 1.0
				much[i] = 1.0
		allowed[i] = ok
		if p.y > minf(1.76, highest - 0.012):
			seeds.append(i)
	# Hair is whatever hangs together with the crown: neither brows nor a beard do.
	var there := PackedByteArray()
	there.resize(SIZE * SIZE)
	var edge := PackedInt32Array()
	for i in seeds:
		if raw[i] > 0.45 and not there[i]:
			there[i] = 1
			edge.append(i)
	while not edge.is_empty():
		var next := PackedInt32Array()
		for i in edge:
			for j: int in [i - 1, i + 1, i - SIZE, i + SIZE]:
				if j >= 0 and j < SIZE * SIZE and not there[j] and raw[j] > 0.45 and allowed[j] > 0.5:
					there[j] = 1
					next.append(j)
		edge = next
	# And whatever it goes all round.
	var open := PackedByteArray()
	open.resize(SIZE * SIZE)
	for i: int in [int(MIDDLE.y * SIZE) * SIZE + SIZE / 2, int(0.53 * SIZE) * SIZE + SIZE / 2, int(0.53 * SIZE) * SIZE + 20, int(0.53 * SIZE) * SIZE + SIZE - 20]:
		if at[i].y > 0.0 and not there[i]:
			open[i] = 1
			edge.append(i)
	while not edge.is_empty():
		var next := PackedInt32Array()
		for i in edge:
			for j: int in [i - 1, i + 1, i - SIZE, i + SIZE]:
				if j >= 0 and j < SIZE * SIZE and not open[j] and not there[j] and at[j].y > 0.0:
					open[j] = 1
					next.append(j)
		edge = next
	for i in SIZE * SIZE:
		if at[i].y > 1.55 and not open[i] and not there[i]:
			there[i] = 1
			much[i] = 1.0
	var solid := PackedFloat32Array()
	solid.resize(SIZE * SIZE)
	for i in SIZE * SIZE:
		solid[i] = float(there[i])
	var by := Paint.softer(solid, 4, SIZE)
	var all := Paint.softer(solid, 12, SIZE)
	for i in SIZE * SIZE:
		if at[i].y > 0.0:
			hairy[i] = maxf(much[i] * smoothstep(0.04, 0.35, by[i]), smoothstep(0.72, 0.92, all[i])) * allowed[i]
	if about.has("rim"): # thin roots, out of which there grows what is in pieces of its own
		var out := PackedFloat32Array()
		out.resize(SIZE * SIZE)
		for i in SIZE * SIZE:
			out[i] = float(at[i].y < 0.0)
		out = Paint.softer(out, int(about.rim), SIZE)
		for i in SIZE * SIZE:
			if at[i].y > 0.0:
				hairy[i] = maxf(hairy[i], smoothstep(0.10, 0.36, out[i]) * smoothstep(1.655, 1.675, at[i].y))


func _find_tone() -> void:
	tone.resize(GRID * GRID)
	sure.resize(GRID * GRID)
	var each := SIZE / GRID
	for y in GRID:
		for x in GRID:
			var sum := Vector3.ZERO
			var many := 0.0
			for k in each * each:
				var i := (y * each + k / each) * SIZE + x * each + k % each
				if at[i].y > 0.0:
					var w := pow(1.0 - maxf(raw[i], hairy[i]), 3.0)
					sum += lin[i] * w
					many += w
			tone[y * GRID + x] = sum / maxf(many, 0.001) / skin
			sure[y * GRID + x] = many / (each * each)
	tone = even(tone, sure, 2)


## Each of those numbers as that of all round it, those counting more of which more is known.
static func even(of: PackedVector3Array, known: PackedFloat32Array, by: int) -> PackedVector3Array:
	var o := PackedVector3Array()
	o.resize(GRID * GRID)
	var have := PackedByteArray()
	have.resize(GRID * GRID)
	for y in GRID:
		for x in GRID:
			var sum := Vector3.ZERO
			var all := 0.0
			for dy in range(-by, by + 1):
				for dx in range(-by, by + 1):
					var j := clampi(y + dy, 0, GRID - 1) * GRID + clampi(x + dx, 0, GRID - 1)
					var w := known[j] * exp(-float(dx * dx + dy * dy) / (by * by * 0.6))
					sum += of[j] * w
					all += w
			if all > 0.25:
				o[y * GRID + x] = sum / all
				have[y * GRID + x] = 1
	return spread(o, have)


## Whether the triangle is of the front of an eye.
func of_an_eye(t: int) -> bool:
	var q: Dictionary = s.islands[s.island[s.idx[t]]]
	return q.many == 126 and (q.box as AABB).size.y < 0.045 and minf(s.v[s.idx[t]].z, minf(s.v[s.idx[t + 1]].z, s.v[s.idx[t + 2]].z)) < q.box.position.z + 0.010


func eye(side: float) -> Vector3:
	for q in s.islands:
		if q.many == 126 and signf(q.box.get_center().x) == side:
			return q.box.get_center()
	push_error("No eye")
	return Vector3.ZERO


## A piece of what is inside the mouth, an eye or an earring.
func is_inside(q: Dictionary) -> bool:
	var box: AABB = q.box
	var mid := box.get_center()
	if q.number == main:
		return false
	if mid.y > 1.55 and mid.y < 1.63 and absf(mid.x) < 0.03 and mid.z < -0.045 and box.size.x < 0.09:
		return true
	if absf(mid.x) > 0.02 and absf(mid.x) < 0.045 and mid.y > 1.64 and mid.y < 1.69 and mid.z < -0.08:
		return true
	return box.size.length() < 0.09 and maxf(absf(box.position.x), absf(box.end.x)) < 0.09 and absf(mid.x) > 0.055 and mid.y < 1.62


## The corner of the face that has that place on the picture, and how far it is from there.
func nearest(uv: Vector2) -> Vector2:
	var best := 0
	var far := 9.0
	for i in uvs.size():
		var d := uvs[i].distance_squared_to(uv)
		if d < far:
			far = d
			best = i
	return Vector2(best, sqrt(far))


## Where on the head that place of the picture is.
func place_of(uv: Vector2) -> Vector3:
	return on(uv, places)


## Whether there is any of it at that place of the picture.
func covers(uv: Vector2) -> bool:
	return _tri[clampi(int(uv.y * SIZE), 0, SIZE - 1) * SIZE + clampi(int(uv.x * SIZE), 0, SIZE - 1)] >= 0


## What there is at that place of the picture, if `of` says it for each corner.
func on(uv: Vector2, of: PackedVector3Array) -> Vector3:
	var hit := nearest(uv)
	if hit.y < 0.0015:
		return of[int(hit.x)]
	var t := _tri[clampi(int(uv.y * SIZE), 0, SIZE - 1) * SIZE + clampi(int(uv.x * SIZE), 0, SIZE - 1)]
	if t < 0: # beside it: what there is where it ends
		var o := Vector3.ZERO
		var least := 9.0
		for i in range(0, s.idx.size(), 3):
			if s.island[s.idx[i]] == main:
				for k in 3:
					var from := s.uv[s.idx[i + k]]
					var to := s.uv[s.idx[i + (k + 1) % 3]]
					var there := Geometry2D.get_closest_point_to_segment(uv, from, to)
					if there.distance_squared_to(uv) < least:
						least = there.distance_squared_to(uv)
						o = of[_which[s.idx[i + k]]].lerp(of[_which[s.idx[i + (k + 1) % 3]]], from.distance_to(there) / maxf(from.distance_to(to), 0.00001))
		return o
	var a := s.uv[s.idx[t]]
	var b := s.uv[s.idx[t + 1]]
	var c := s.uv[s.idx[t + 2]]
	var all := (b - a).cross(c - a)
	var u := (c - b).cross(uv - b) / all
	var v := (a - c).cross(uv - c) / all
	return of[_which[s.idx[t]]] * u + of[_which[s.idx[t + 1]]] * v + of[_which[s.idx[t + 2]]] * (1.0 - u - v)


static func read(of: PackedFloat32Array, uv: Vector2) -> float:
	return of[clampi(int(uv.y * SIZE), 0, SIZE - 1) * SIZE + clampi(int(uv.x * SIZE), 0, SIZE - 1)]


## Fills what is not known with what is round it.
static func spread(d: PackedVector3Array, have: PackedByteArray) -> PackedVector3Array:
	# First roughly, from the nearest one, then evenly.
	var near := have.duplicate()
	var edge := PackedInt32Array()
	for i in GRID * GRID:
		if near[i]:
			edge.append(i)
	while not edge.is_empty():
		var next := PackedInt32Array()
		for i in edge:
			for j in _beside(i):
				if not near[j]:
					near[j] = 1
					d[j] = d[i]
					next.append(j)
		edge = next
	for k in 150:
		for i in GRID * GRID:
			if not have[i]:
				var sum := Vector3.ZERO
				var all := _beside(i)
				for j in all:
					sum += d[j]
				d[i] = sum / all.size()
	return d


static func _beside(i: int) -> PackedInt32Array:
	var o := PackedInt32Array()
	var x := i % GRID
	if x > 0:
		o.append(i - 1)
	if x < GRID - 1:
		o.append(i + 1)
	if i >= GRID:
		o.append(i - GRID)
	if i < GRID * (GRID - 1):
		o.append(i + GRID)
	return o


static func look_up(of: PackedVector3Array, uv: Vector2) -> Vector3:
	var p := (uv * GRID - Vector2(0.5, 0.5)).clamp(Vector2.ZERO, Vector2.ONE * (GRID - 1.001))
	var i := int(p.y) * GRID + int(p.x)
	var f := p - p.floor()
	return of[i].lerp(of[i + 1], f.x).lerp(of[i + GRID].lerp(of[i + GRID + 1], f.x), f.y)
