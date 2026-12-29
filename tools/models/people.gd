extends SceneTree
## Makes client/models/people.bin out of people of the Microsoft Rocketbox library (MIT License).
## They are taken apart: what they wear above, what they wear below, shoes, necks, faces, hair
## and hats, all of which fit together again in client/body_kit.gd, whoever they came from, for
## all men there have the same bones, and so have all women, and all heads the same place in
## their pictures. The colours are taken out of the pictures, so that everybody can wear
## everything in any colour: what is left is how much lighter or darker a place is than the rest
## of the cloth, and what kind of thing it is.
##
##   tools/models.sh people FOLDER
##
## With DIR it leaves the pictures there to look at.

const Shrink := preload("res://tools/models/shrink.gd")
const Avatar := preload("res://tools/models/avatar.gd")
const Head := preload("res://tools/models/head.gd")
const Paint := preload("res://tools/models/paint.gd")
const OUT := "res://client/models/people.bin"

# As in client/looks.gd: what something is made of.
enum { SKIN, COAT, LEGS, HAIR, OTHER, SHOE, HAT }
enum { TOP, BELOW, FOOT, GONE = -1 }
enum { NEAR, PLAIN }

const CLOTH := 768 ## pixels of a picture of clothes
const FACE := Head.FACE
const GAIN := 2.0 ## the pictures say how light something is as half of that
const RING := 1.522 ## below that a neck belongs to what they wear, for it has to fit into the collar

## What everybody wears, by the numbers of Outfit. `top` is what is taken from them above, `below`
## what they lend their legs from, `keep` where on the picture something has a colour of its own
## that nothing is to dye, `soft` how much of the shading is left (very dark cloth has too much).
const MEN: Array[Dictionary] = [
	{from = "Male_Adult_16", top = "tee", soft = 0.8},
	{from = "Sports_Male_04", top = "vest", light = 0.45},
	{from = "Male_Adult_08", top = "shirt", keep = [Rect2(0.42, 0.88, 0.2, 0.12)]},
	{from = "Male_Adult_20", top = "hoodie", soft = 0.75},
	{from = "Male_Adult_10", top = "jacket", own = ["e4e2de", "566068"], keep = [Rect2(0.42, 0.87, 0.16, 0.13)]},
	{from = "Business_Male_02", top = "suit", below = "suit", shoes = true, soft = 0.7, own = ["98958e", "a8a39b", "cac6bf", "837c73"], keep = [Rect2(0.33, 0.875, 0.34, 0.125)]},
	{from = "Security_Male_01", top = "uniform", below = "uniform", shoes = true, soft = 0.7, patches = [Vector3(0.154, 0.526, 0.029), Vector3(0.858, 0.526, 0.029)], bar = Rect2(0.53, 0.448, 0.055, 0.024)},
	{from = "Business_Male_07", below = "long", soft = 0.8},
	{from = "Male_Adult_01", below = "short", shoes = true, soft = 0.8, cloth = [Rect2(0.0, 0.0, 1.0, 0.24)]},
	{from = "Male_Adult_12", sneakers = true},
]
const WOMEN: Array[Dictionary] = [
	{from = "Female_Adult_17", top = "tee", own = ["b9b39c"]},
	{from = "Sports_Female_02", top = "vest"},
	{from = "Female_Adult_15", top = "shirt", soft = 0.85},
	{from = "Female_Adult_12", top = "hoodie", below = "short", shoes = true, soft = 0.5, own = ["c9c9c9"]},
	{from = "Female_Adult_04", top = "jacket", soft = 0.75, keep = [Rect2(0.36, 0.755, 0.28, 0.07), Rect2(0.37, 0.0, 0.26, 0.075)]},
	{from = "Business_Female_02", top = "suit", below = "suit", shoes = true, soft = 0.7},
	{from = "Pilot_Female_01", top = "uniform", below = "uniform", shoes = true},
	{from = "Female_Adult_08", below = "long", soft = 0.8},
]

## Whose faces there are. Men have each of them a second time with a beard; which one somebody
## gets goes by their skin, see BodyKit.FACES.
const MEN_FACES: Array[String] = ["Male_Adult_20", "Male_Adult_08", "Business_Male_06", "Male_Adult_12", "Business_Male_02"]
const WOMEN_FACES: Array[String] = ["Female_Adult_08", "Business_Female_04", "Female_Adult_11", "Business_Female_01", "Sports_Female_02"]
const BEARD := "Delivery_Male_01"
## All heads are made to fit these two, and a face says how far it is from there.
const LIKE: Array[String] = ["Business_Male_04", "Female_Adult_11"]
const BALD := "Business_Male_04" ## has a whole scalp
const CHESTS: Array[String] = ["Business_Male_04", "Female_Adult_05"] ## show the most skin below the neck
## Whose hair it is, by the numbers of Outfit, for men and women. `ears`: one sees them.
const CUTS := {
	short = [{from = "Male_Adult_20", ears = true}],
	shaved = [{from = "Business_Male_05", ears = true, thin = true}],
	long = [{from = "Female_Adult_08"}],
	tail = [{from = "Business_Female_04", ears = true}],
	bun = [{from = "Female_Adult_17", ears = true}],
	curls = [{from = "Male_Adult_04", ears = true}, {from = "Female_Party_01", line = 1.703}],
	afro = [{from = "Female_Party_02", rough = 0.006}],
	mohawk = [{from = "Male_Adult_08", ears = true}],
	bob = [{from = "Female_Adult_05"}],
	bald = [{from = BALD, ears = true}],
}
const GRID := Head.GRID

var folder := ""
var dir := ""
var out := {cloth = [], faces = [], cuts = [], morph = [], tops = [{}, {}], below = [{}, {}], shoes = [{}, {}], heads = [{}, {}], eyes = [], hats = {}, aprons = [{}, {}]}
var heads := {} ## a Head by name
var layers := {} ## where among the pictures their hair is


## A piece of somebody, with all that person.gdshader wants to know of each corner.
class Part:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()
	var limb := PackedInt32Array()
	var goes := PackedColorArray()
	var stuff := PackedInt32Array()
	var layer := PackedInt32Array()
	var hang := PackedVector2Array() ## see Head

	func add(s: Avatar.Layer, i: int, what: int, on: int) -> void:
		v.append(s.v[i])
		n.append(s.n[i])
		uv.append(s.uv[i])
		limb.append(s.limb[i])
		goes.append(s.goes[i])
		stuff.append(what)
		layer.append(on)
		hang.append(s.uv[i])

	## Those triangles of it for which `is_in` says yes: it is given their first corner.
	static func of(s: Avatar.Layer, what: int, on: int, is_in: Callable) -> Part:
		var p := Part.new()
		var to := {}
		for t in range(0, s.idx.size(), 3):
			if not is_in.call(t):
				continue
			for k in 3:
				var i := s.idx[t + k]
				if not to.has(i):
					to[i] = p.v.size()
					p.add(s, i, what, on)
				p.idx.append(to[i])
		return p

	func join(o: Part) -> void:
		var from := v.size()
		v.append_array(o.v)
		n.append_array(o.n)
		uv.append_array(o.uv)
		limb.append_array(o.limb)
		goes.append_array(o.goes)
		stuff.append_array(o.stuff)
		layer.append_array(o.layer)
		hang.append_array(o.hang)
		for i in o.idx:
			idx.append(i + from)

	## Only what those triangles need.
	func with(those: PackedInt32Array) -> Part:
		var p := Part.new()
		var to := {}
		for i in those:
			if not to.has(i):
				to[i] = p.v.size()
				p.v.append(v[i])
				p.n.append(n[i])
				p.uv.append(uv[i])
				p.limb.append(limb[i])
				p.goes.append(goes[i])
				p.stuff.append(stuff[i])
				p.layer.append(layer[i])
				p.hang.append(hang[i])
			p.idx.append(to[i])
		return p

	## With about so many triangles.
	func simpler(most: int, small := 0.0) -> Part:
		if idx.size() / 3 <= most:
			return self
		var s := Shrink.new(v, n, uv, idx)
		var e := 0.0003
		while s.count > most and e < 0.05:
			s.run(e, most)
			e *= 1.3
		return with(s.done(small))

	func arrays() -> Dictionary:
		var at := PackedFloat32Array()
		var a := PackedVector2Array()
		var b := PackedVector2Array()
		var c := PackedColorArray()
		for i in v.size():
			var g := goes[i]
			var arm := limb[i] == Avatar.ARM_L or limb[i] == Avatar.ARM_R
			a.append(Vector2(limb[i], snappedf(g.g, 1.0 / 256.0)))
			b.append(Vector2(stuff[i], snappedf(g.a if arm else g.b, 1.0 / 256.0)))
			if limb[i] == Avatar.HEAD and stuff[i] in [SKIN, HAIR]:
				c.append(Color(snappedf(hang[i].x, 1.0 / 255.0), snappedf(hang[i].y, 1.0 / 255.0), 0, 1))
			elif stuff[i] == OTHER: # this is painted, and only the last number is free
				c.append(Color(1, 1, 1, snappedf(g.r, 1.0 / 255.0)))
			else:
				c.append(Color(snappedf(g.r if limb[i] > 1 else 0.0, 1.0 / 255.0), snappedf(g.b, 1.0 / 255.0), 0, 1))
			at.append_array(PackedFloat32Array([snappedf(uv[i].x, 1.0 / 4096.0), snappedf(uv[i].y, 1.0 / 4096.0), layer[i]]))
		var vs := v.duplicate()
		var ns := n.duplicate()
		for i in vs.size():
			vs[i] = vs[i].snappedf(1.0 / 4096.0)
			ns[i] = ns[i].snappedf(1.0 / 128.0)
		return {v = vs, n = ns, limb = a, stuff = b, goes = c, at = at, idx = idx}


func _init() -> void:
	folder = OS.get_environment("FOLDER")
	dir = OS.get_environment("DIR")
	_go()
	quit()


func _go() -> void:
	for sex in 2:
		var eyes := Part.of(_head(LIKE[sex]).s, SKIN, 0, _head(LIKE[sex]).of_an_eye)
		out.eyes.append({near = eyes.simpler(90).arrays(), plain = eyes.simpler(16).arrays()})
	_faces()
	for sex in 2:
		for cut: String in CUTS:
			_cut(sex, cut)
	_hats()
	for sex in 2:
		for about: Dictionary in [MEN, WOMEN][sex]:
			_body(sex, about)
		out.aprons[sex] = _apron(sex)
	_save()


# ------------------------------------------------------------ clothes

func _body(sex: int, about: Dictionary) -> void:
	var began := Time.get_ticks_msec()
	var a := Avatar.new(folder, about.from)
	var s: Avatar.Layer = a.skins.body
	var is_ := PackedInt32Array()
	for q in s.islands:
		is_.append(_what(s, q))
	var layer: int = out.cloth.size()
	var img := _undyed(a, s, is_, about)
	out.cloth.append(img)
	if dir != "":
		img.save_png("%s/cloth_%02d_%s.png" % [dir, layer, about.from])
	var those := func(what: int, stuff: int) -> Part:
		return Part.of(s, stuff, layer, func(t: int) -> bool: return is_[s.island[s.idx[t]]] == what)
	var said := ""
	if about.has("top"):
		var top: Part = those.call(TOP, COAT)
		# The neck comes with the clothes, so that it fits. It has the picture of the face.
		var h := Head.new(a)
		var head := h.s
		var neck := Part.of(head, SKIN, 0, func(t: int) -> bool:
				return head.island[head.idx[t]] == h.main and minf(head.v[head.idx[t]].y, minf(head.v[head.idx[t + 1]].y, head.v[head.idx[t + 2]].y)) < RING)
		var to_all := h.apart(_head(LIKE[sex]))
		neck.hang = h.hang(neck.v)
		for i in neck.v.size(): # and ends where every head begins
			neck.v[i] += Head.look_up(to_all, neck.hang[i]) * smoothstep(1.475, 1.525, neck.v[i].y)
		var near := top.simpler(1900)
		near.join(neck.simpler(140))
		var plain := top.simpler(460, 0.05)
		plain.join(neck.simpler(40))
		out.tops[sex][about.top] = {near = near.arrays(), plain = plain.arrays(), round = _round_it(top)}
		said += " top %d of %d, %d" % [near.idx.size() / 3, (top.idx.size() + neck.idx.size()) / 3, plain.idx.size() / 3]
	if about.has("below"):
		var below: Part = those.call(BELOW, LEGS)
		var near := below.simpler(800)
		var plain := below.simpler(220, 0.05)
		out.below[sex][about.below] = {near = near.arrays(), plain = plain.arrays()}
		said += " below %d of %d, %d" % [near.idx.size() / 3, below.idx.size() / 3, plain.idx.size() / 3]
	if about.get("shoes", false) or about.get("sneakers", false):
		var foot: Part = those.call(FOOT, SHOE)
		var near := foot.simpler(300)
		var plain := foot.simpler(70)
		out.shoes[sex]["sneakers" if about.get("sneakers", false) else about.below] = {near = near.arrays(), plain = plain.arrays()}
		said += " shoes %d of %d, %d" % [near.idx.size() / 3, foot.idx.size() / 3, plain.idx.size() / 3]
	print("%-20s%s  %.0f s" % [about.from, said, (Time.get_ticks_msec() - began) / 1000.0])


## What a piece of the picture is on: something above, something below, a shoe, or a watch,
## which nobody needs.
func _what(s: Avatar.Layer, q: Dictionary) -> int:
	var box: AABB = q.box
	var limbs := [0, 0, 0, 0, 0, 0]
	var foot := 0.0
	var many := 0
	for i in s.v.size():
		if s.island[i] == q.number:
			limbs[s.limb[i]] += 1
			foot += s.goes[i].b
			many += 1
	var leg: int = limbs[Avatar.LEG_L] + limbs[Avatar.LEG_R]
	var arm: int = limbs[Avatar.ARM_L] + limbs[Avatar.ARM_R]
	if box.position.y > 1.5: # earrings
		return GONE
	if leg > many / 2 and foot > many * 0.7 and box.end.y < 0.4:
		return FOOT
	if leg > many / 2 and box.position.y < 0.85 or box.end.y < 1.04 and box.position.y < 0.7:
		return BELOW
	if arm == many and q.many < 160 and minf(absf(box.position.x), absf(box.end.x)) > 0.42:
		return GONE
	return TOP


## How far out it is all round between the hem and the waist: trousers go under it. A row for
## each height, and the last one says how low it hangs there.
const ROUND := 24
const ROWS := 9
func _round_it(p: Part) -> PackedFloat32Array:
	var o := PackedFloat32Array()
	o.resize(ROUND * (ROWS + 1))
	for k in ROUND:
		o[ROUND * ROWS + k] = 9.0
	for t in range(0, p.idx.size(), 3):
		if p.limb[p.idx[t]] in [Avatar.ARM_L, Avatar.ARM_R, Avatar.HEAD]:
			continue
		var a := p.v[p.idx[t]]
		var b := p.v[p.idx[t + 1]]
		var c := p.v[p.idx[t + 2]]
		var low := minf(a.y, minf(b.y, c.y))
		if low > 1.12:
			continue
		for k in ROUND:
			var to := Vector3(cos(TAU * k / ROUND), 0, sin(TAU * k / ROUND))
			for row in ROWS:
				var y := 0.78 + row * 0.04
				var hit: Variant = Geometry3D.segment_intersects_triangle(Vector3(0, y, 0.01), Vector3(0, y, 0.01) + to * 0.5, a, b, c)
				if hit != null:
					var far := Vector2(hit.x, hit.z - 0.01).length()
					o[row * ROUND + k] = maxf(o[row * ROUND + k], far)
			var from := maxf(low - 0.005, 0.7)
			while from < minf(o[ROUND * ROWS + k], 1.12): # and down to where it ends
				if Geometry3D.segment_intersects_triangle(Vector3(0, from, 0.01), Vector3(0, from, 0.01) + to * 0.5, a, b, c) != null:
					o[ROUND * ROWS + k] = from
				from += 0.01
	return o


# ------------------------------------------------------------ heads

func _head(whose: String) -> Head:
	if not heads.has(whose):
		heads[whose] = Head.new(Avatar.new(folder, whose))
	return heads[whose]


## The pictures of all faces, and how far each of them is from the one of LIKE.
func _faces() -> void:
	for beard: bool in [false, true]:
		for f in MEN_FACES:
			_face(0, f, beard)
	for f in WOMEN_FACES:
		_face(1, f, false)


func _face(sex: int, whose: String, beard: bool) -> void:
	var h := _head(whose)
	var bald := _head(BALD)
	var chest := _head(CHESTS[sex])
	var bearded := _head(BEARD)
	var like := _head(LIKE[sex])
	# How much of each place is the scalp or the neck of somebody else.
	var not_theirs := PackedFloat32Array()
	not_theirs.resize(FACE * FACE)
	var beard_is := _middle_where(bearded, func(p: Vector3) -> bool: return p.y < 1.585 and p.y > 1.565 and p.z < -0.09 and absf(p.x) < 0.02)
	for i in FACE * FACE:
		var p := h.at[i]
		if p.y < 0.0:
			not_theirs[i] = 1.0
			continue
		var y := p.y
		var scalp := maxf(smoothstep(1.70, 1.725, y), smoothstep(-0.045, -0.02, p.z) * smoothstep(1.535, 1.555, y))
		scalp = maxf(scalp, h.is_hair[i] * float(p.z > -0.05 or y > 1.688 or absf(p.x) > 0.053 and y > 1.60))
		not_theirs[i] = scalp
	not_theirs = _softer(not_theirs, 5, FACE)
	for i in FACE * FACE:
		not_theirs[i] = smoothstep(0.03, 0.35, not_theirs[i])
	var soft := 0.8 if h.skin.dot(Paint.LUMA) < 0.1 else 1.0
	# What the others lend is made as light as this one is where they meet: above and at the sides.
	var meets: Array[Vector3] = [Vector3.ONE * 0.001, Vector3.ONE * 0.001]
	var theirs: Array[Vector3] = [Vector3.ONE * 0.001, Vector3.ONE * 0.001]
	for i in FACE * FACE:
		if not_theirs[i] < 0.9 and h.at[i].z < -0.02 and h.at[i].z > -0.09 and h.is_hair[i] < 0.03 and absf(h.at[i].x) > 0.045 and h.at[i].y > 1.57 and bald.at[i].y > 0.0:
			var k := int(h.at[i].y < 1.68)
			meets[k] += h.lin[i] / h.skin
			theirs[k] += bald.lin[i] / bald.skin
	var above := meets[0] / theirs[0]
	var beside := meets[1] / theirs[1]
	print("%-20s skin %s, as light as %.2f above and %.2f beside" % [whose, Color(h.skin.x, h.skin.y, h.skin.z).linear_to_srgb().to_html(false), above.dot(Paint.LUMA), beside.dot(Paint.LUMA)])
	var chest_is := _middle_where(chest, func(p: Vector3) -> bool: return p.y < 1.465 and p.y > 1.41 and p.z < 0.0)
	var under := func(p: Vector3) -> bool: return p.y < 1.56 and p.y > 1.54 and p.z < 0.0
	var chin_is := _middle_where(chest, under) / (_middle_where(h, under) / h.skin)
	var bytes := PackedByteArray()
	bytes.resize(FACE * FACE * 4)
	var on := PackedInt32Array()
	on.resize(FACE * FACE)
	on.fill(-1)
	for i in FACE * FACE:
		var p := h.at[i]
		var uv := Vector2(i % FACE, i / FACE) / FACE
		var eye := uv.x > 0.195 and uv.x < 0.335 and uv.y > 0.855
		if eye:
			on[i] = 0
			for k in 3:
				bytes[i * 4 + k] = Paint.byte(h.lin[i][k] / GAIN)
			continue
		if p.y < 0.0 and bald.at[i].y < 0.0 and chest.at[i].y < 0.0:
			continue
		on[i] = 0
		var other := Vector3.ONE
		var low := p.y if p.y > 0.0 else bald.at[i].y if bald.at[i].y > 0.0 else 1.0
		var by_chest := 1.0 - smoothstep(1.53, 1.56, low)
		var neck := chest.lin[i] / chest_is.lerp(chin_is, smoothstep(1.465, 1.545, chest.at[i].y))
		var scalp := bald.lin[i] / bald.skin * beside.lerp(above, smoothstep(1.64, 1.71, low))
		if bald.at[i].y > 0.0 and chest.at[i].y > 0.0:
			other = scalp.lerp(neck, by_chest)
		elif bald.at[i].y > 0.0:
			other = scalp
		elif chest.at[i].y > 0.0:
			other = neck
		var c := h.lin[i] / h.skin
		c = c * pow(maxf(c.dot(Paint.LUMA), 0.001), soft - 1.0)
		c = _plainer(c.lerp(other, maxf(not_theirs[i], by_chest)), lerpf(0.8, 0.45, by_chest))
		var hairy := 0.0
		if beard and bearded.at[i].y > 0.0:
			var q := bearded.at[i]
			var up := 1.622 + maxf(absf(q.x) - 0.048, 0.0) * 3.0
			hairy = bearded.is_hair[i] * smoothstep(-0.018, -0.030, q.z) * (1.0 - smoothstep(up, up + 0.012, q.y)) * smoothstep(1.525, 1.545, q.y)
			c = c.lerp(Vector3.ONE * minf(pow(bearded.lin[i].dot(Paint.LUMA) / beard_is.dot(Paint.LUMA), 0.6), 1.6), hairy)
		for k in 3:
			bytes[i * 4 + k] = Paint.byte(c[k] / GAIN)
		bytes[i * 4 + 3] = roundi((0.5 + 0.5 * hairy) * 255.0)
	Paint.grow(bytes, FACE, on)
	var img := Image.create_from_data(FACE, FACE, false, Image.FORMAT_RGBA8, bytes)
	if dir != "":
		img.save_png("%s/face_%02d_%s.png" % [dir, out.faces.size(), whose])
	out.faces.append(img)
	# How far it is from the others.
	var d := like.apart(h)
	var high := PackedVector3Array()
	high.resize(GRID * GRID)
	var have := PackedByteArray()
	have.resize(GRID * GRID)
	for i in GRID * GRID:
		if like.chart[i].y > 0.0:
			high[i] = like.chart[i]
			have[i] = 1
	high = Head.spread(high, have)
	var eye := (_eye(h, 1.0) - _eye(like, 1.0) + (_eye(h, -1.0) - _eye(like, -1.0)) * Vector3(-1, 1, 1)) * 0.5
	var floats := PackedFloat32Array()
	for i in GRID * GRID:
		var uv := (Vector2(i % GRID, i / GRID) + Vector2(0.5, 0.5)) / GRID
		var q := d[i] * smoothstep(1.50, 1.545, high[i].y)
		if uv.x > 0.17 and uv.x < 0.36 and uv.y > 0.83:
			q = eye
		floats.append_array(PackedFloat32Array([q.x, q.y, q.z, 0.0]))
	var far := Image.create_from_data(GRID, GRID, false, Image.FORMAT_RGBAF, floats.to_byte_array())
	far.convert(Image.FORMAT_RGBAH)
	out.morph.append(far.get_data())


func _eye(h: Head, side: float) -> Vector3:
	for q in h.s.islands:
		if q.many == 126 and signf(q.box.get_center().x) == side:
			return q.box.get_center()
	push_error("No eye")
	return Vector3.ZERO


static func _middle_where(h: Head, where: Callable) -> Vector3:
	var those := PackedInt32Array()
	for i in range(0, FACE * FACE, 3):
		if where.call(h.at[i]):
			those.append(i)
	return Paint.middle(h.lin, those)


## Runs whatever is on or off into each other, that many pixels wide.
static func _softer(a: PackedFloat32Array, by: int, size: int) -> PackedFloat32Array:
	for step: int in [1, size]:
		var across := size if step == 1 else 1
		var o := a.duplicate()
		for y in size:
			var sum := 0.0
			for k in range(-by, by + 1):
				sum += a[y * across + clampi(k, 0, size - 1) * step]
			for x in size:
				o[y * across + x * step] = sum / (by * 2 + 1)
				sum += a[y * across + mini(x + by + 1, size - 1) * step] - a[y * across + maxi(x - by, 0) * step]
		a = o
	return a


## The same as light, with less of its colour.
static func _plainer(c: Vector3, colour: float) -> Vector3:
	var light := c.dot(Paint.LUMA)
	return Vector3(light, light, light).lerp(c, colour)


## A haircut for men or women: the whole head as it is under it, made to fit the face all of
## them have, and a picture that says where the hair is.
func _cut(sex: int, cut: String) -> void:
	var all: Array = CUTS[cut]
	var about: Dictionary = all[mini(sex, all.size() - 1)]
	var h := _head(about.from)
	if not layers.has(about.from):
		layers[about.from] = -1 if cut == "bald" else out.cuts.size()
		if cut != "bald":
			out.cuts.append(_hair_of(h, about, cut))
	var to_all := h.apart(_head(LIKE[sex]))
	var p := Part.of(h.s, HAIR, layers[about.from], func(t: int) -> bool:
			if h.s.island[h.s.idx[t]] == h.main:
				return maxf(h.s.v[h.s.idx[t]].y, maxf(h.s.v[h.s.idx[t + 1]].y, h.s.v[h.s.idx[t + 2]].y)) > RING
			return not h.is_inside(h.s.islands[h.s.island[h.s.idx[t]]]))
	p.hang = h.hang(p.v)
	for i in p.v.size():
		p.v[i] += Head.look_up(to_all, p.hang[i])
	if about.has("rough"): # curls do not make a ball
		for i in p.v.size():
			var out_ := (p.v[i] - Vector3(0, 1.68, 0.01))
			if out_.length() > 0.13 and (p.v[i].z > -0.06 or p.v[i].y > 1.75):
				p.v[i] += out_.normalized() * float(about.rough) * (sin(p.v[i].x * 190.0) + sin(p.v[i].y * 230.0 + 1.0) + sin(p.v[i].z * 210.0 + 2.0))
	var near := p.simpler(1250)
	var plain := p.simpler(260, 0.03)
	out.heads[sex][cut] = {near = near.arrays(), plain = plain.arrays()}
	print("%-8s %-20s %d of %d, %d" % [cut, about.from, near.idx.size() / 3, p.idx.size() / 3, plain.idx.size() / 3])


func _hair_of(h: Head, about: Dictionary, cut: String) -> Image:
	var bytes := PackedByteArray()
	bytes.resize(FACE * FACE * 4)
	var on := PackedInt32Array()
	on.resize(FACE * FACE)
	on.fill(-1)
	# All that is not the face is hair, but for what is in the mouth.
	var is_ := PackedInt32Array()
	for q in h.s.islands:
		is_.append(-1 if h.is_inside(q) else 1 if q.number != h.main else 0)
	var pieces := _regions(h.s, is_, FACE)
	var light := h.hair.dot(Paint.LUMA)
	for i in FACE * FACE:
		if pieces[i] < 0:
			continue
		on[i] = 0
		var p := h.at[i]
		var a := 1.0
		if pieces[i] == 0:
			a = h.is_hair[i]
			# No brows, no beard, no nostrils.
			var front := smoothstep(-0.035, -0.050, p.z)
			a *= 1.0 - front * maxf(1.0 - smoothstep(1.688, 1.70, p.y), 0.0) * (1.0 - smoothstep(0.052, 0.062, absf(p.x)))
			a *= smoothstep(1.535, 1.555, p.y)
			if about.has("ears"):
				var off := (Vector2(minf(i % FACE, FACE - 1 - i % FACE), i / FACE) / FACE - Vector2(0.242, 0.352)) / Vector2(0.030, 0.064)
				a *= smoothstep(0.85, 1.05, off.length())
				a *= 1.0 - smoothstep(1.645, 1.635, p.y) * smoothstep(-0.018, -0.026, p.z) # and only short sideburns
			if not about.has("thin"):
				a = maxf(a, maxf(smoothstep(1.735, 1.745, p.y), smoothstep(0.02, 0.035, p.z) * smoothstep(1.63, 1.65, p.y)))
				if about.has("line"):
					a = maxf(a, smoothstep(about.line, about.line + 0.006, p.y))
		var c := pow(h.lin[i].dot(Paint.LUMA) / light, 0.85)
		if pieces[i] == 0:
			c = minf(c, 1.7)
		for k in 3:
			bytes[i * 4 + k] = Paint.byte(c / GAIN)
		bytes[i * 4 + 3] = roundi(a * 255.0)
	Paint.grow(bytes, FACE, on)
	var img := Image.create_from_data(FACE, FACE, false, Image.FORMAT_RGBA8, bytes)
	if dir != "":
		img.save_png("%s/cut_%02d_%s.png" % [dir, out.cuts.size(), cut])
	return img


# ------------------------------------------------------------ hats and what officers carry

## Each with how much room there is in it, for hair has to go under it.
func _hats() -> void:
	for about: Array in [["cap", "Male_Adult_17"], ["beanie", "Delivery_Male_01"], ["peaked", "Security_Male_01"], ["gear", "Security_Male_01"]]:
		var h := _head(about[1])
		var s := h.s
		if about[0] == "gear":
			s = h.a.skins.equipment
		var is_ := func(t: int) -> bool:
			if about[0] == "gear":
				return true
			var q: Dictionary = s.islands[s.island[s.idx[t]]]
			var mid := (s.v[s.idx[t]] + s.v[s.idx[t + 1]] + s.v[s.idx[t + 2]]) / 3.0
			if about[0] == "beanie":
				return q.number == h.main and _is_beanie(h, s, t)
			return q.number != h.main and not h.is_inside(q) and mid.y > 1.63 and q.many != 126 and not (about[0] == "cap" and q.many < 50 and q.box.size.x < 0.03)
		var p := Part.of(s, HAT, out.cuts.size(), is_)
		for i in p.v.size():
			p.limb[i] = Avatar.TORSO if about[0] == "gear" else Avatar.HEAD
			p.goes[i] = Color(0, 1, 0, 0)
			if about[0] == "cap": # he wears it a little to the side
				p.v[i] = Basis(Vector3.UP, -0.134) * p.v[i]
				p.n[i] = Basis(Vector3.UP, -0.134) * p.n[i]
		var img := Image.load_from_file(h.a.pictures.equipment if about[0] == "gear" else h.a.pictures.head)
		img.convert(Image.FORMAT_RGBA8)
		img.resize(FACE, FACE, Image.INTERPOLATE_LANCZOS)
		var px := img.get_data()
		var pieces := PackedInt32Array()
		pieces.resize(FACE * FACE)
		pieces.fill(-1)
		for t in range(0, p.idx.size(), 3):
			Paint.fill(p.uv[p.idx[t]] * FACE, p.uv[p.idx[t + 1]] * FACE, p.uv[p.idx[t + 2]] * FACE, FACE, func(i: int, _w: Vector3) -> void: pieces[i] = 0)
		var lights := PackedVector3Array()
		lights.resize(FACE * FACE)
		var those := PackedInt32Array()
		for i in FACE * FACE:
			if pieces[i] == 0:
				var c := Color8(px[i * 4], px[i * 4 + 1], px[i * 4 + 2]).srgb_to_linear()
				lights[i] = Vector3(c.r, c.g, c.b)
				if about[0] != "peaked" or i / FACE > FACE * 0.62 and i % FACE > FACE * 0.68:
					those.append(i)
		var middle := Paint.middle(lights, those)
		for i in FACE * FACE:
			var c := lights[i] if about[0] == "gear" else Vector3.ONE * lights[i].dot(Paint.LUMA) / middle.dot(Paint.LUMA)
			for k in 3:
				px[i * 4 + k] = Paint.byte(c[k] / GAIN)
			px[i * 4 + 3] = 255
		Paint.grow(px, FACE, pieces)
		img = Image.create_from_data(FACE, FACE, false, Image.FORMAT_RGBA8, px)
		if dir != "":
			img.save_png("%s/cut_%02d_%s.png" % [dir, out.cuts.size(), about[0]])
		out.cuts.append(img)
		var near := p.simpler(700 if about[0] == "gear" else 420)
		var plain := p.simpler(120 if about[0] == "gear" else 90, 0.02)
		out.hats[about[0]] = {near = near.arrays(), plain = plain.arrays()}
		if about[0] != "gear":
			out.hats[about[0]].inside = _inside(p)
		print("%-8s %-20s %d of %d, %d" % [about[0], about[1], near.idx.size() / 3, p.idx.size() / 3, plain.idx.size() / 3])


func _is_beanie(h: Head, s: Avatar.Layer, t: int) -> bool:
	for k in 3:
		var p := s.v[s.idx[t + k]]
		if p.y < lerpf(1.700, 1.625, smoothstep(-0.11, 0.0, p.z)):
			return false
	return true


## How far out the inside of a hat is, for WAYS directions round and UPS from below to above.
const WAYS := 32
const UPS := 16
func _inside(p: Part) -> PackedFloat32Array:
	var o := PackedFloat32Array()
	o.resize(WAYS * UPS)
	var from := Vector3(0, 1.70, 0.0)
	for u in UPS:
		for w in WAYS:
			var up := lerpf(-0.6, PI * 0.5, (u + 0.5) / UPS)
			var to := Vector3(cos(TAU * w / WAYS) * cos(up), sin(up), sin(TAU * w / WAYS) * cos(up))
			var best := 9.0
			for t in range(0, p.idx.size(), 3):
				var hit: Variant = Geometry3D.ray_intersects_triangle(from, to, p.v[p.idx[t]], p.v[p.idx[t + 1]], p.v[p.idx[t + 2]])
				if hit != null:
					best = minf(best, from.distance_to(hit))
			o[u * WAYS + w] = best if best < 9.0 else 0.0
	return o


## An apron over a T-shirt and pants: the bib lies on the chest, and from the belly down it
## hangs, a little before whatever sticks out furthest above.
func _apron(sex: int) -> Dictionary:
	var o := {}
	var body := PackedVector3Array() # three corners each
	for q: Dictionary in [out.tops[sex].tee.near, out.below[sex].long.near]:
		for i: int in q.idx:
			body.append(q.v[i] if int(q.limb[i].x + 0.5) not in [Avatar.ARM_L, Avatar.ARM_R, Avatar.HEAD] else Vector3(9, 9, 9))
	var front := func(x: float, y: float) -> float:
		var z := 0.0
		for t in range(0, body.size(), 3):
			if maxf(body[t].x, maxf(body[t + 1].x, body[t + 2].x)) < 1.0:
				var hit: Variant = Geometry3D.ray_intersects_triangle(Vector3(x, y, -0.6), Vector3(0, 0, 1), body[t], body[t + 1], body[t + 2])
				if hit != null:
					z = minf(z, hit.z)
		return z
	for shape: String in ["near", "plain"]:
		var p := Part.new()
		var wide := 12 if shape == "near" else 6
		var high := 18 if shape == "near" else 8
		var far := PackedFloat32Array()
		for j in high + 1:
			var y := lerpf(1.36, 0.60, float(j) / high)
			var half := lerpf(0.092, 0.172, smoothstep(1.24, 1.08, y))
			var row := PackedFloat32Array()
			for i in wide + 1:
				var x := lerpf(-half, half, float(i) / wide)
				var z := 0.0
				for d: Vector2 in [Vector2.ZERO, Vector2(0.02, 0), Vector2(-0.02, 0), Vector2(0, 0.02), Vector2(0, -0.02)]:
					z = minf(z, front.call(clampf(x + d.x, -half, half) * 0.97, y + d.y))
				if j > 0: # cloth does not go back in under a belly, or only a little
					z = minf(z, far[(j - 1) * (wide + 1) + i] + 0.22 * 0.76 / high)
				row.append(z)
			for again in 2: # and it is stretched from side to side: nothing lies in a hollow
				for i in range(1, wide):
					row[i] = minf(row[i], (row[i - 1] + row[i + 1]) * 0.5)
			far.append_array(row)
		for j in high + 1:
			var y := lerpf(1.36, 0.60, float(j) / high)
			var half := lerpf(0.092, 0.172, smoothstep(1.24, 1.08, y))
			for i in wide + 1:
				var x := lerpf(-half, half, float(i) / wide)
				var k := j * (wide + 1) + i
				p.v.append(Vector3(x, y, far[k] - 0.010))
				var across: float = (far[k + (1 if i < wide else 0)] - far[k - (1 if i > 0 else 0)]) / (2.0 * half / wide * (2 if i > 0 and i < wide else 1))
				var down: float = (far[k + (wide + 1 if j < high else 0)] - far[k - (wide + 1 if j > 0 else 0)]) / (0.76 / high * (2 if j > 0 and j < high else 1))
				p.n.append(Vector3(across, -down, -1).normalized())
				p.uv.append(Vector2.ZERO)
				# Below the hips its sides go with the legs, the middle of it hangs between them.
				var legs := smoothstep(0.98, 0.80, y) * smoothstep(0.0, 0.11, absf(x)) * 0.8
				p.limb.append(Avatar.TORSO if legs <= 0.0 else Avatar.LEG_L if x < 0.0 else Avatar.LEG_R)
				p.goes.append(Color(1.0 - legs, 0, 0, 0))
				p.stuff.append(OTHER)
				p.layer.append(0)
		for j in high:
			for i in wide:
				var a := j * (wide + 1) + i
				p.idx.append_array(PackedInt32Array([a, a + wide + 1, a + 1, a + 1, a + wide + 1, a + wide + 2]))
		o[shape] = p.arrays()
	return o


# ------------------------------------------------------------ pictures without colours

## Its picture as it is before anybody has dyed it. Red, green and blue say how much lighter or
## darker than the rest something is; the last number is what it is: 0 keeps its colour, 0.5 is
## what is dyed, and 1 is skin.
func _undyed(a: Avatar, s: Avatar.Layer, is_: PackedInt32Array, about: Dictionary) -> Image:
	var img := Image.load_from_file(a.pictures.body)
	img.convert(Image.FORMAT_RGB8)
	img.resize(CLOTH, CLOTH, Image.INTERPOLATE_LANCZOS)
	var px := img.get_data()
	var on := _regions(s, is_, CLOTH)
	var many := CLOTH * CLOTH
	# Linear colours, and the same as an eye sees them.
	var lab := PackedVector3Array()
	var lin := PackedVector3Array()
	lab.resize(many)
	lin.resize(many)
	for i in many:
		if on[i] < 0:
			continue
		var c := Color8(px[i * 3], px[i * 3 + 1], px[i * 3 + 2]).srgb_to_linear()
		lin[i] = Vector3(c.r, c.g, c.b)
		lab[i] = Paint.seen(lin[i])
	# Skin is whatever looks like their hands.
	var hands := PackedInt32Array()
	for t in range(0, s.idx.size(), 3):
		if s.goes[s.idx[t]].b > 0.9 and s.limb[s.idx[t]] in [Avatar.ARM_L, Avatar.ARM_R]:
			var q := (s.uv[s.idx[t]] + s.uv[s.idx[t + 1]] + s.uv[s.idx[t + 2]]) / 3.0
			hands.append(int(q.y * CLOTH) * CLOTH + int(q.x * CLOTH))
	var skin := Paint.middle(lin, hands)
	var skin_seen := Paint.seen(skin)
	# The chest is often lighter than the arms, and everybody is to be the same all over.
	var trunk := _regions(s, PackedInt32Array(), CLOTH, func(i: int) -> bool: return s.limb[i] in [Avatar.TORSO, Avatar.HEAD] or s.goes[i].r > 0.6)
	var chest := PackedInt32Array()
	var arms := PackedInt32Array()
	for i in range(0, many, 3):
		if on[i] == TOP and Paint.apart(lab[i], skin_seen) < (0.08 if trunk[i] >= 0 else 0.13):
			if trunk[i] >= 0:
				chest.append(i)
			else:
				arms.append(i)
	var trunk_is := PackedFloat32Array()
	trunk_is.resize(many)
	for i in many:
		trunk_is[i] = float(trunk[i] >= 0)
	trunk_is = _softer(trunk_is, 14, CLOTH)
	var on_arms := Paint.middle(lin, arms)
	var on_chest := Paint.middle(lin, chest) if chest.size() > 600 else on_arms
	var hand := _regions(s, PackedInt32Array(), CLOTH, func(i: int) -> bool: return s.goes[i].b > 0.95 and s.limb[i] in [Avatar.ARM_L, Avatar.ARM_R])
	var own: Array[Vector3] = []
	for hex: String in about.get("own", []):
		var c := Color(hex).srgb_to_linear()
		own.append(Paint.seen(Vector3(c.r, c.g, c.b)))
	var kept := PackedByteArray()
	kept.resize(many)
	var sure := PackedByteArray() # there it cannot be skin, however much it looks like it
	sure.resize(many)
	for where: Array in [[kept, "keep"], [sure, "cloth"]]:
		for r: Rect2 in about.get(where[1], []):
			for y in range(int(r.position.y * CLOTH), mini(int(r.end.y * CLOTH), CLOTH)):
				for x in range(int(r.position.x * CLOTH), mini(int(r.end.x * CLOTH), CLOTH)):
					where[0][y * CLOTH + x] = 1
	# What the cloth is like in the middle, above, below and of the shoes.
	var middle: Array[Vector3] = []
	for what in 3:
		var those := PackedInt32Array()
		for i in range(0, many, 7):
			if on[i] == what and Paint.apart(lab[i], skin_seen) > (0.10 if not sure[i] else 0.0):
				those.append(i)
		middle.append(Paint.middle(lin, those) if those.size() > 20 else Vector3.ONE * 0.2)
	var soft: float = about.get("soft", 0.9)
	var bytes := PackedByteArray()
	bytes.resize(many * 4)
	for i in many:
		var what := on[i]
		if what < 0:
			continue
		var c := lin[i]
		var cloth := Paint.seen(middle[what])
		# The nearer to what a colour is, the more it is that.
		var d_skin := Paint.apart(lab[i], skin_seen)
		var d_cloth := minf(Paint.apart(lab[i], cloth), 0.30)
		if what == FOOT:
			d_skin += 0.06
		if sure[i]:
			d_skin = 1.0
		var d_own := 9.0
		for q in own:
			d_own = minf(d_own, Paint.apart(lab[i], q))
		if kept[i]:
			d_own = 0.0
			d_skin = 1.0
			d_cloth = 1.0
		var w_skin := exp(-d_skin * d_skin * 160.0)
		var w_cloth := exp(-d_cloth * d_cloth * 160.0)
		var w_own := exp(-d_own * d_own * 160.0)
		var sum := w_skin + w_cloth + w_own + 1e-12
		w_skin = smoothstep(0.2, 0.8, w_skin / sum)
		w_own = smoothstep(0.2, 0.8, w_own / sum) * (1.0 - w_skin)
		# What is only a little like skin, a white sole or a badge, has a colour of its own.
		var not_quite := w_skin * smoothstep(0.11, 0.16, d_skin)
		w_skin -= not_quite
		w_own += not_quite
		if hand[i] >= 0:
			w_skin = 1.0
			w_own = 0.0
		w_cloth = 1.0 - w_skin - w_own
		var light := pow(c.dot(Paint.LUMA) / maxf(middle[what].dot(Paint.LUMA), 0.001), soft) * float(about.get("light", 1.0) if what == TOP else 1.0)
		var o := Vector3.ONE * light * w_cloth + _plainer(c / on_arms.lerp(on_chest, trunk_is[i]), 0.45) * w_skin + c * w_own
		for k in 3:
			bytes[i * 4 + k] = Paint.byte(o[k] / GAIN)
		bytes[i * 4 + 3] = clampi(roundi((w_cloth * 0.5 + w_skin) * 255.0), 0, 255)
	# What it says on a guard's sleeves is painted over, for here the police wear that: a
	# blue ring with a golden edge round the star, and a golden bar for the name.
	for p: Vector3 in about.get("patches", []):
		for y in range(int((p.y - p.z) * CLOTH), int((p.y + p.z) * CLOTH) + 1):
			for x in range(int((p.x - p.z) * CLOTH), int((p.x + p.z) * CLOTH) + 1):
				var far := Vector2((x + 0.5) / CLOTH - p.x, (y + 0.5) / CLOTH - p.y).length() / p.z
				var c := lin[y * CLOTH + x]
				if far > 1.0:
					continue
				var gold := Vector3(0.62, 0.42, 0.10)
				if far > 0.82:
					c = gold
				elif far > 0.50:
					c = Vector3(0.012, 0.022, 0.060)
				else:
					c = gold * clampf(c.dot(Paint.LUMA) * 1.6, 0.15, 1.2)
				_keep(bytes, y * CLOTH + x, c)
	if about.has("bar"):
		var r: Rect2 = about.bar
		for y in range(int(r.position.y * CLOTH), int(r.end.y * CLOTH)):
			for x in range(int(r.position.x * CLOTH), int(r.end.x * CLOTH)):
				if lin[y * CLOTH + x].dot(Paint.LUMA) > middle[TOP].dot(Paint.LUMA) * 1.7 or bytes[(y * CLOTH + x) * 4 + 3] < 60:
					_keep(bytes, y * CLOTH + x, Vector3(0.62, 0.42, 0.10))
	Paint.grow(bytes, CLOTH, on)
	return Image.create_from_data(CLOTH, CLOTH, false, Image.FORMAT_RGBA8, bytes)


static func _keep(bytes: PackedByteArray, i: int, c: Vector3) -> void:
	for k in 3:
		bytes[i * 4 + k] = Paint.byte(c[k] / GAIN)
	bytes[i * 4 + 3] = 0


## For each place in the picture which kind of piece is there, or -1.
static func _regions(s: Avatar.Layer, is_: PackedInt32Array, size: int, only := Callable()) -> PackedInt32Array:
	var on := PackedInt32Array()
	on.resize(size * size)
	on.fill(-1)
	for t in range(0, s.idx.size(), 3):
		var what := is_[s.island[s.idx[t]]] if not only.is_valid() else 0 if only.call(s.idx[t]) and only.call(s.idx[t + 1]) and only.call(s.idx[t + 2]) else -1
		if what >= 0:
			Paint.fill(s.uv[s.idx[t]] * size, s.uv[s.idx[t + 1]] * size, s.uv[s.idx[t + 2]] * size, size, func(i: int, _w: Vector3) -> void: on[i] = what)
	return on


# ------------------------------------------------------------ keeping it

func _save() -> void:
	out.cloth_size = CLOTH
	out.face_size = FACE
	out.grid = GRID
	for key: String in ["cloth", "faces", "cuts"]:
		var those := []
		for img: Image in out[key]:
			img.generate_mipmaps()
			img.compress_from_channels(Image.COMPRESS_S3TC, Image.USED_CHANNELS_RGBA)
			those.append(img.get_data())
		out[key] = those
	var raw := var_to_bytes(out)
	var f := FileAccess.open(OUT if dir == "" else dir.path_join("people.bin"), FileAccess.WRITE)
	f.store_32(raw.size())
	f.store_buffer(raw.compress(FileAccess.COMPRESSION_ZSTD))
	print("%d pictures of clothes, %d faces, %d of hair and hats, %.1f MB, %.1f MB in the file" % [out.cloth.size(), out.faces.size(), out.cuts.size(), raw.size() / 1e6, f.get_length() / 1e6])
