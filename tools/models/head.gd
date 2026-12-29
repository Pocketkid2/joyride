extends RefCounted
## The head of somebody of the Microsoft Rocketbox library, and what is where on its picture:
## all of them have the same place there for the same part of a face.

const Avatar := preload("res://tools/models/avatar.gd")
const Paint := preload("res://tools/models/paint.gd")
const Head := preload("res://tools/models/head.gd")

const FACE := 512 ## pixels of a picture of one
const GRID := 64 ## how finely a face is measured

var a: Avatar
var s: Avatar.Layer
var main := 0 ## the piece with the face
var lin := PackedVector3Array() ## the picture
var at := PackedVector3Array() ## where on the head each place of it is, or far below
var skin := Vector3.ONE
var hair := Vector3.ONE
var is_hair := PackedFloat32Array()
var chart := PackedVector3Array() ## the same as `at` for GRID places a side
var known := PackedByteArray() ## for which of them it is skin that can be compared


func _init(whose: Avatar) -> void:
	a = whose
	s = a.skins.head
	for q in s.islands:
		if q.many > s.islands[main].many:
			main = q.number
	var img := Image.load_from_file(a.pictures.head)
	img.convert(Image.FORMAT_RGB8)
	img.resize(FACE, FACE, Image.INTERPOLATE_LANCZOS)
	var px := img.get_data()
	at.resize(FACE * FACE)
	at.fill(Vector3(0, -9, 0))
	lin.resize(FACE * FACE)
	for i in FACE * FACE:
		var c := Color8(px[i * 3], px[i * 3 + 1], px[i * 3 + 2]).srgb_to_linear()
		lin[i] = Vector3(c.r, c.g, c.b)
	for t in range(0, s.idx.size(), 3):
		if s.island[s.idx[t]] == main:
			var p := s.v[s.idx[t]]
			var q := s.v[s.idx[t + 1]]
			var r := s.v[s.idx[t + 2]]
			Paint.fill(s.uv[s.idx[t]] * FACE, s.uv[s.idx[t + 1]] * FACE, s.uv[s.idx[t + 2]] * FACE, FACE, func(i: int, w: Vector3) -> void: at[i] = p * w.x + q * w.y + r * w.z)
	var cheeks := PackedInt32Array()
	var crown := PackedInt32Array()
	for i in range(0, FACE * FACE, 3):
		var p := at[i]
		if p.z < -0.05 and p.y > 1.60 and p.y < 1.64 and absf(p.x) > 0.022 and absf(p.x) < 0.05:
			cheeks.append(i)
		elif p.y > 1.735:
			crown.append(i)
	# Long hair is in pieces of its own.
	for t in range(0, s.idx.size(), 3):
		var q: Dictionary = s.islands[s.island[s.idx[t]]]
		if q.number != main and q.many > 24 and not is_inside(q):
			var mid := (s.uv[s.idx[t]] + s.uv[s.idx[t + 1]] + s.uv[s.idx[t + 2]]) / 3.0 * FACE
			for k in 8:
				crown.append(clampi(int(mid.y) + k / 4, 0, FACE - 1) * FACE + clampi(int(mid.x) + k % 4, 0, FACE - 1))
	skin = Paint.middle(lin, cheeks)
	hair = Paint.middle(lin, crown)
	var skin_seen := Paint.seen(skin)
	var hair_seen := Paint.seen(hair)
	is_hair.resize(FACE * FACE)
	for i in FACE * FACE:
		if at[i].y < 0.0:
			is_hair[i] = 0.0
			continue
		var c := Paint.seen(lin[i])
		var x := (hair_seen - skin_seen) * Vector3(1, 2, 2)
		is_hair[i] = smoothstep(0.25, 0.75, ((c - skin_seen) * Vector3(1, 2, 2)).dot(x) / maxf(x.length_squared(), 0.0001))
		if at[i].y > 1.69: # dark roots of light hair
			is_hair[i] = maxf(is_hair[i], smoothstep(0.5, 0.3, lin[i].dot(Paint.LUMA) / skin.dot(Paint.LUMA)))
	chart.resize(GRID * GRID)
	known.resize(GRID * GRID)
	var each := FACE / GRID
	for y in GRID:
		for x in GRID:
			var sum := Vector3.ZERO
			var many := 0
			var hairy := 0.0
			for k in each * each:
				var i := (y * each + k / each) * FACE + x * each + k % each
				if at[i].y > 0.0:
					sum += at[i]
					many += 1
					hairy += is_hair[i]
			if many * 2 < each * each:
				continue
			var p := sum / many
			chart[y * GRID + x] = p
			var face := p.z < -0.01 and p.y < 1.705 and p.y > 1.52 and absf(p.x) < 0.064
			var neck := p.y < 1.555
			if (face or neck) and hairy < many * 0.3 and many == each * each:
				known[y * GRID + x] = 1


## Whether the triangle is of the front of an eye.
func of_an_eye(t: int) -> bool:
	var q: Dictionary = s.islands[s.island[s.idx[t]]]
	return q.many == 126 and (q.box as AABB).size.y < 0.045 and minf(s.v[s.idx[t]].z, minf(s.v[s.idx[t + 1]].z, s.v[s.idx[t + 2]].z)) < q.box.position.z + 0.010


## A piece of what is inside the mouth, an eye or an earring.
func is_inside(q: Dictionary) -> bool:
	var box: AABB = q.box
	var mid := box.get_center()
	if q.number == main:
		return false
	if mid.y > 1.57 and mid.y < 1.62 and absf(mid.x) < 0.022 and mid.z < -0.06 and box.size.x < 0.09:
		return true
	if absf(mid.x) > 0.02 and absf(mid.x) < 0.045 and mid.y > 1.64 and mid.y < 1.69 and mid.z < -0.09:
		return true
	return box.size.length() < 0.09 and maxf(absf(box.position.x), absf(box.end.x)) < 0.08 and absf(mid.x) > 0.055 and mid.y < 1.62


## For each of those places on the head the one on its picture that says how far it moves with
## another face. Where two edges of the picture meet at the back of the head it is the same
## for both, and hair that is no part of the skin goes with the nearest skin.
func hang(of: PackedVector3Array) -> PackedVector2Array:
	var known_ := {}
	var skin_at := PackedVector3Array()
	var skin_uv := PackedVector2Array()
	for i in s.v.size():
		if s.island[i] != main:
			continue
		var key := Vector3i((s.v[i] * 4000.0).round())
		if known_.has(key):
			var k: int = known_[key]
			if s.uv[i].x < skin_uv[k].x:
				skin_uv[k] = s.uv[i]
		else:
			known_[key] = skin_at.size()
			skin_at.append(s.v[i])
			skin_uv.append(s.uv[i])
	var o := PackedVector2Array()
	for p in of:
		var key := Vector3i((p * 4000.0).round())
		if not known_.has(key):
			var best := 0
			for k in skin_at.size():
				if skin_at[k].distance_squared_to(p) < skin_at[best].distance_squared_to(p):
					best = k
			known_[key] = best
		o.append(skin_uv[known_[key]])
	return o


## How far each place of the other's head is from the same one of this, spread out over
## whatever they do not have in common.
func apart(o: Head) -> PackedVector3Array:
	var both := PackedByteArray()
	both.resize(GRID * GRID)
	var d := PackedVector3Array()
	d.resize(GRID * GRID)
	for i in GRID * GRID:
		if known[i] and o.known[i]:
			both[i] = 1
			d[i] = o.chart[i] - chart[i]
	return spread(d, both)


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
