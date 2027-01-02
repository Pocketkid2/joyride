class_name BodyKit
extends RefCounted
## What people look like, see Outfit for who wears what. They are put together from what
## tools/models/people.gd took off the people of the Microsoft Rocketbox library: something
## above, something below, shoes, a head with a haircut, a hat. All of that fits together
## whoever it came from. Its pictures have no colours of their own, those come on top, see
## Looks.dress; and which face somebody has is only said to the shader, so that the same mesh
## does for many. Each is there in two shapes, one for near by and a plain one for further off.
##
## Everybody stands upright in it with their arms held off the body, and person.gdshader
## bends them. All lengths are metres on somebody of 1.78 m, who looks along -Z with the
## feet at 0.

## What part of the body a corner belongs to: the first of its first pair of numbers. The
## second is how much of the lower half of that limb it is, so that knees and elbows are
## bent like cloth and not like a hinge.
enum { TORSO, HEAD, ARM_L, ARM_R, LEG_L, LEG_R, GUN, GUN_L }

# Where the joints are on somebody who stands upright; person.gdshader has the same.
const HIP := Vector3(0.092, 0.93, 0.0)
const SHOULDER := Vector3(0.185, 1.44, 0.0)
const KNEE := 0.49
const ANKLE := 0.09
const UPPER := 0.285
const FORE := 0.26

# The right arm as it is in the mesh: where elbow and wrist are, and what turns its halves
# and the hand as if they hung straight down. The left one is its mirror image. As in the shader.
const ELBOW_AT := Vector3(0.39043, 1.24255, -0.00599)
const WRIST_AT := Vector3(0.55544, 1.06601, -0.10194)
const UNBEND_UPPER := Basis(Vector3(0.68392, -0.72081, 0.11261), Vector3(0.71583, 0.69281, 0.08716), Vector3(-0.14084, 0.02100, 0.98981))
const UNBEND_FORE := Basis(Vector3(0.68392, -0.63466, 0.35980), Vector3(0.71583, 0.67898, -0.16302), Vector3(-0.14084, 0.36905, 0.91868))
const UNBEND_HAND := Basis(Vector3(0.73055, -0.63466, 0.25201), Vector3(0.68286, 0.67898, -0.26961), Vector3(0.00000, 0.36905, 0.92941))

const FILE := "res://client/models/people.bin"
const PICTURES: Array[String] = ["cloth", "faces", "cuts", "wisps", "morph"]
const EACH := 6 ## so many faces there are of men and of women: one for each skin
## What the parts are called in the file, by the numbers of Outfit.
const ABOVE: Array[String] = ["jacket", "tee", "shirt", "hoodie", "suit", "uniform", "vest", "tee", "army", "swim"]
const HAIR: Array[String] = ["short", "shaved", "long", "tail", "bun", "curls", "afro", "mohawk", "bob", "bald"]
const HATS: Array[String] = ["", "cap", "beanie", "peaked", "helmet"]
const NAVY := Color("1b2742")

# As tools/models/people.gd measured them: how far out what they wear above is all round, in
# rows from below to above, with how low it hangs there after them; and how much room is in a hat.
const ROUND := 24
const ROWS := 9
const LOWEST := 0.78
const EVERY := 0.04
const CROWN := Vector3(0, 1.70, 0) ## it was measured from there
const WAYS := 32
const UPS := 16

static var _all := {} ## the file
static var _pictures := {} ## the pictures out of it, until the graphics card has them
static var _dressed := -1 ## whether the material has its pictures, and which
static var _bodies := {} ## arrays of those that have been seen, by what they look like
static var _meshes := {} ## the same with a weapon in their hand
static var _packs := {} ## a parachute on the back, by who carries it
static var _strands := {} ## what stands off from their hair, by haircut
static var _seated := {} ## the arrays of somebody who sits in a car, before they are bent

var v := PackedVector3Array()
var n := PackedVector3Array()
var limb := PackedVector2Array()
var stuff := PackedVector2Array()
var cols := PackedColorArray()
var at := PackedFloat32Array()
var idx := PackedInt32Array()


static func forget() -> void:
	_bodies.clear()
	_meshes.clear()
	_strands.clear()
	_seated.clear()
	_packs.clear()
	_dressed = -1


## Before any thread asks for one.
static func prepare() -> void:
	read()


static func read() -> Dictionary:
	if _all.is_empty():
		_all = _open()
		for what in PICTURES:
			_pictures[what] = _all[what]
			_all.erase(what)
	return _all


static func _open() -> Dictionary:
	var f := FileAccess.open(FILE, FileAccess.READ)
	var size := f.get_32()
	return bytes_to_var(f.get_buffer(f.get_length() - 4).decompress(size, FileAccess.COMPRESSION_ZSTD))


## Gives the materials their pictures. Simple people have some of half the size.
static func _dress() -> void:
	_dressed = int(Settings.real_people)
	var all := read()
	if _pictures.is_empty(): # they were given away already, and somebody has changed the setting
		_pictures = _open()
	for what: String in ["cloth", "faces", "cuts", "wisps"]:
		var size: int = all[{cloth = "cloth_size", faces = "face_size", cuts = "cut_size", wisps = "wisp_size"}[what]]
		var from := 0
		if not Settings.real_people: # the first of them is the full one, and the rest get smaller and smaller
			from = size * size
			size /= 2
		var layers: Array[Image] = []
		for bytes: PackedByteArray in _pictures[what]:
			layers.append(Image.create_from_data(size, size, true, Image.FORMAT_DXT5, bytes.slice(from)))
		_hand_out(what, layers)
	var far: Array[Image] = []
	for bytes: PackedByteArray in _pictures.morph:
		far.append(Image.create_from_data(all.grid, all.grid, false, Image.FORMAT_RGBAH, bytes))
	_hand_out("morph", far)
	_pictures = {}


static func _hand_out(what: String, layers: Array[Image]) -> void:
	var sheets := Texture2DArray.new()
	sheets.create_from_images(layers)
	for shader: String in {cloth = ["person", "car"], faces = ["person", "car"], cuts = ["person", "car"], wisps = ["wisps"], morph = ["person", "wisps"]}[what]:
		Looks.material(shader).set_shader_parameter(what, sheets)


## The number of the face somebody has. They are counted like this: the men, the same men with a
## beard, the women.
static func face(o: Outfit) -> int:
	return o.face + (2 * EACH if o.sex == Outfit.WOMAN else EACH if o.beard else 0)


## Somebody with that in their hand, see WeaponDB. Each is made when first seen.
static func mesh(who: int, plain := false, weapon := 0) -> ArrayMesh:
	return mesh_of(Outfit.like(who), plain, weapon)


## A number for all of it that is in the mesh.
static func key_of(o: Outfit, plain: bool) -> int:
	var key := o.sex | roundi(o.stout * 20.0) << 1 | (o.above & 7) << 6 | o.below << 9 | o.hair << 11 | o.shoes << 16 | int(plain) << 20 | (o.hat & 3) << 21 | (o.above >> 3) << 34 | (o.hat >> 2) << 35 | (o.hat_tint if o.hat != Outfit.NO_HAT else 0) << 23
	return key | int(o.above == Outfit.APRON and _is_light(o)) << 15


## `case` is the briefcase in their left hand: 1 more than what a Crate looks like, or 0.
static func mesh_of(o: Outfit, plain := false, weapon := 0, left := false, pack := false, case := 0) -> ArrayMesh:
	if _dressed != int(Settings.real_people):
		_dress()
	var key := key_of(o, plain)
	var armed := key | weapon << 28 | int(left) << 32 | int(pack) << 33 | case << 36
	if not _meshes.has(armed):
		if not _bodies.has(key):
			_bodies[key] = BodyKit.new().build(o, plain)
		var a: Array = _bodies[key]
		if weapon != WeaponDB.FISTS:
			a = _with(a, GunKit.in_hand(weapon, left), GunKit.LEAN[weapon])
		if pack:
			a = _with(a, _pack(o), 1.0)
		if case > 0:
			a = _with(a, LootKit.in_hand(case - 1), 1.0)
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
		m.surface_set_material(0, Looks.material("person"))
		if not plain:
			var w := _wisps(o)
			if not w.is_empty():
				m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, w, [], {}, Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
				m.surface_set_material(1, Looks.material("wisps"))
		# As far as a stretched arm or somebody who lies there can get.
		m.custom_aabb = AABB(Vector3(-1.4, -0.5, -2.1), Vector3(2.8, 2.9, 4.2))
		_meshes[armed] = m
	return _meshes[armed]


## A body and what it holds as one. The shader finds the way to slide a bolt by how far the
## grip leans, which is said where the shade is.
static func _with(body: Array, thing: Array, lean: float) -> Array:
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	var shades: PackedColorArray = (thing[Mesh.ARRAY_COLOR] as PackedColorArray).duplicate()
	for i in shades.size():
		shades[i].a = lean
	for part: int in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_COLOR, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2]:
		out[part] = body[part].duplicate()
		out[part].append_array(shades if part == Mesh.ARRAY_COLOR else thing[part])
	var nowhere := PackedFloat32Array()
	nowhere.resize(shades.size() * 3)
	out[Mesh.ARRAY_CUSTOM0] = body[Mesh.ARRAY_CUSTOM0] + nowhere
	var corners: PackedInt32Array = (thing[Mesh.ARRAY_INDEX] as PackedInt32Array).duplicate()
	var from: int = body[Mesh.ARRAY_VERTEX].size()
	for i in corners.size():
		corners[i] += from
	out[Mesh.ARRAY_INDEX] = body[Mesh.ARRAY_INDEX] + corners
	return out


# ------------------------------------------------------------ putting somebody together

## The strands and curls that stand off from their hair, for one can see through those.
static func _wisps(o: Outfit) -> Array:
	var key := o.sex | o.hair << 1 | o.hat << 6
	if not _strands.has(key):
		var part: Dictionary = read().heads[o.sex][HAIR[o.hair]].get("wisps", {})
		if part.is_empty():
			_strands[key] = []
			return []
		var kit := BodyKit.new()
		kit._add(part)
		if o.hat != Outfit.NO_HAT:
			kit._flatten(0, read().hats[HATS[o.hat]].inside, 0.965 if o.sex == Outfit.WOMAN else 1.0)
		_strands[key] = kit._arrays()
	return _strands[key]


## `hidden`: only what one sees of them through the windows of a car.
func build(o: Outfit, plain: bool, hidden := false) -> Array:
	var all := read()
	var shape := "plain" if plain else "near"
	var above := ABOVE[o.above]
	var top: Dictionary = all.tops[o.sex][above]
	_add(top[shape])
	if o.above == Outfit.APRON and not hidden: # white over whatever is dark, and the other way round
		_paint(_add(all.aprons[o.sex][shape]), Color("4b4d55") if _is_light(o) else Color("e8e6df"))
	if o.above == Outfit.UNIFORM and not hidden:
		var from := _add(all.hats.gear[shape])
		_paint(from, Color.WHITE)
		if o.sex == Outfit.WOMAN:
			for i in range(from, v.size()):
				v[i] *= Vector3(0.93, 1.0, 0.93)
	# Below: a suit and uniforms have pants of their own.
	var below := "short" if o.below == Outfit.SHORTS else above if above in ["suit", "uniform", "army"] else "long"
	var barefoot := o.below >= Outfit.BARE
	if barefoot:
		below = "swim" if o.below == Outfit.BARE else "board%d" % (o.shoes % Outfit.PRINTS)
	var from := v.size()
	_add(all.below[o.sex][below][shape], 0.45 if hidden else -1.0)
	if below != above and o.above != Outfit.SWIM:
		_tuck(from, top.round)
	if not hidden and not barefoot:
		var pairs: Dictionary = all.shoes[o.sex]
		_paint(_add((pairs[below] if pairs.has(below) else pairs.get("sneakers", pairs.short))[shape]), Outfit.SHOES[o.shoes][1])
	_widen(o.stout)
	# The head, and hair that lies flat under a hat.
	from = _add(all.heads[o.sex][HAIR[o.hair]][shape])
	if o.hat != Outfit.NO_HAT:
		var hat: Dictionary = all.hats[HATS[o.hat]]
		var small := 0.965 if o.sex == Outfit.WOMAN else 1.0
		_flatten(from, hat.inside, small * (0.93 if plain else 1.0))
		from = _add(hat[shape])
		for i in range(from, v.size()):
			v[i] = CROWN + (v[i] - CROWN) * small
		if o.hat != Outfit.HELMET: # that one has its own colours
			_paint(from, NAVY if o.hat == Outfit.PEAKED else Outfit.HAT_CLOTH[o.hat_tint][1])
		if o.hat == Outfit.PEAKED and not plain:
			var k := MeshKit.new()
			k.tag1 = Vector2(HEAD, 1)
			k.tag = Vector2(Looks.OTHER, 0)
			k.at_box(Vector3(0, 1.757, -0.140), Vector3(0.014, 0.017, 0.006), Color("e0b64a"), Vector2(0.7, 1.0))
			_append(k.v, k.n, k.uv, k.uv2, k.c, PackedFloat32Array(), k.idx)
	_add(all.eyes[o.sex][shape])
	return _arrays()


func _arrays() -> Array:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_NORMAL] = n
	a[Mesh.ARRAY_TEX_UV] = limb
	a[Mesh.ARRAY_TEX_UV2] = stuff
	a[Mesh.ARRAY_COLOR] = cols
	a[Mesh.ARRAY_CUSTOM0] = at
	a[Mesh.ARRAY_INDEX] = idx
	return a


static func _is_light(o: Outfit) -> bool:
	return o.coat_colour().get_luminance() > 0.6


## Puts a part to the rest, without what is all below `least`, and says where it begins.
func _add(part: Dictionary, least := -1.0) -> int:
	var corners: PackedInt32Array = part.idx
	if least > 0.0:
		var where: PackedVector3Array = part.v
		var kept := PackedInt32Array()
		for t in range(0, corners.size(), 3):
			if maxf(where[corners[t]].y, maxf(where[corners[t + 1]].y, where[corners[t + 2]].y)) > least:
				kept.append_array(corners.slice(t, t + 3))
		corners = kept
	return _append(part.v, part.n, part.limb, part.stuff, part.goes, part.at, corners)


func _append(v_: PackedVector3Array, n_: PackedVector3Array, limb_: PackedVector2Array, stuff_: PackedVector2Array, cols_: PackedColorArray, at_: PackedFloat32Array, idx_: PackedInt32Array) -> int:
	var from := v.size()
	v.append_array(v_)
	n.append_array(n_)
	limb.append_array(limb_)
	stuff.append_array(stuff_)
	cols.append_array(cols_)
	at.append_array(at_)
	at.resize(v.size() * 3)
	var corners := idx_.duplicate()
	if from > 0:
		for i in corners.size():
			corners[i] += from
	idx.append_array(corners)
	return from


## All from there on has that colour.
func _paint(from: int, col: Color) -> void:
	for i in range(from, v.size()):
		cols[i] = Color(col, cols[i].a)


## How low it hangs where a corner is.
static func _hem(p: Vector3, round_: PackedFloat32Array) -> float:
	var a := int(fposmod(atan2(p.z - 0.01, p.x) / TAU, 1.0) * ROUND) % ROUND
	return maxf(round_[ROUND * ROWS + a], round_[ROUND * ROWS + (a + 1) % ROUND])


## Cuts all pants from there on in two along the hem of what is worn over them. Otherwise a
## triangle that begins under it and ends further down would come out through it.
func _cut_at_hem(from: int, round_: PackedFloat32Array) -> void:
	var over := PackedFloat32Array()
	over.resize(from)
	for i in range(from, v.size()):
		over.append(v[i].y - _hem(v[i], round_) - 0.003 if v[i].y > LOWEST else -1.0)
	var known := {}
	var between := func(i: int, j: int) -> int:
		var key := Vector2i(mini(i, j), maxi(i, j))
		if known.has(key):
			return known[key]
		var t := over[i] / (over[i] - over[j])
		var near := i if t < 0.5 else j
		var with_trunk := func(k: int) -> float: return 1.0 if limb[k].x < 0.5 else cols[k].r
		var leg := i if limb[i].x > 0.5 else j
		v.append(v[i].lerp(v[j], t))
		n.append(n[i].lerp(n[j], t).normalized())
		limb.append(Vector2(limb[leg].x, lerpf(limb[i].y, limb[j].y, t)))
		stuff.append(stuff[near])
		cols.append(Color(lerpf(with_trunk.call(i), with_trunk.call(j), t), cols[near].g, 0, 1))
		at.append_array(PackedFloat32Array([lerpf(at[i * 3], at[j * 3], t), lerpf(at[i * 3 + 1], at[j * 3 + 1], t), at[i * 3 + 2]]))
		known[key] = v.size() - 1
		return known[key]
	var more := PackedInt32Array()
	for t in range(0, idx.size(), 3):
		if idx[t] < from:
			continue
		for k in 3: # the corner that is by itself on its side
			var a := idx[t + k]
			var b := idx[t + (k + 1) % 3]
			var c := idx[t + (k + 2) % 3]
			var up := over[a] > 0.0
			if up != (over[b] > 0.0) and up != (over[c] > 0.0):
				var d: int = between.call(a, b)
				var e: int = between.call(a, c)
				idx[t] = a
				idx[t + 1] = d
				idx[t + 2] = e
				more.append_array(PackedInt32Array([d, b, c, d, c, e]))
				break
	idx.append_array(more)


## Pants go under what they wear above: whatever would stick out is drawn in, and what nobody
## sees left away.
func _tuck(from: int, round_: PackedFloat32Array) -> void:
	_cut_at_hem(from, round_)
	var under := {}
	for i in range(from, v.size()):
		var p := v[i]
		if p.y < LOWEST:
			continue
		var k := fposmod(atan2(p.z - 0.01, p.x) / TAU, 1.0) * ROUND
		var a := int(k) % ROUND
		var b := (a + 1) % ROUND
		var hem := _hem(p, round_)
		if p.y > hem + 0.05:
			under[i] = true
		if p.y < hem:
			continue
		var row := clampi(int((p.y - LOWEST) / EVERY), 0, ROWS - 2)
		var least := 9.0
		for far: float in [round_[row * ROUND + a], round_[row * ROUND + b], round_[(row + 1) * ROUND + a], round_[(row + 1) * ROUND + b]]:
			if far > 0.0:
				least = minf(least, far)
		var off := Vector2(p.x, p.z - 0.01)
		if off.length() > least - 0.007:
			off = off.normalized() * (least - 0.007)
			v[i] = Vector3(off.x, p.y, off.y + 0.01)
	var kept := PackedInt32Array()
	for t in range(0, idx.size(), 3):
		if not (under.has(idx[t]) and under.has(idx[t + 1]) and under.has(idx[t + 2])):
			kept.append_array(PackedInt32Array([idx[t], idx[t + 1], idx[t + 2]]))
	idx = kept


## Somebody stout: round about the waist, and more so in front.
func _widen(stout: float) -> void:
	if stout <= 0.0:
		return
	for i in v.size():
		var p := v[i]
		if p.y < 0.7 or p.y > 1.42 or absf(p.x) > 0.26:
			continue
		var bell := stout * exp(-pow((p.y - 1.06) / 0.16, 2.0))
		p.x += bell * 0.045 * clampf(p.x / 0.15, -1.0, 1.0)
		p.z += bell * (0.085 * clampf(p.z / 0.11, -1.0, 0.0) + 0.022 * clampf(p.z / 0.11, 0.0, 1.0))
		v[i] = p


## Presses hair in that far that a hat fits over it.
func _flatten(from: int, inside: PackedFloat32Array, small: float) -> void:
	for i in range(from, v.size()):
		var d := v[i] - CROWN
		var far := d.length()
		if far < 0.05 or d.y < -0.08:
			continue
		var up := (asin(d.y / far) + 0.6) / (PI * 0.5 + 0.6) * UPS - 0.5
		var way := fposmod(atan2(d.z, d.x) / TAU, 1.0) * WAYS
		if up < -0.5:
			continue
		var least := 9.0
		for u: int in [clampi(floori(up), 0, UPS - 1), clampi(floori(up) + 1, 0, UPS - 1)]:
			for w: int in [int(way) % WAYS, (int(way) + 1) % WAYS]:
				if inside[u * WAYS + w] > 0.0:
					least = minf(least, inside[u * WAYS + w])
		if far > least * small - 0.004:
			v[i] = CROWN + d / far * (least * small - 0.004)


# ------------------------------------------------------------ a parachute

## A parachute as it is worn: the bag on the back, and the straps over the shoulders and
## across the chest.
static func _pack(o: Outfit) -> Array:
	var key := o.sex | roundi(o.stout * 20.0) << 1 | o.above << 6
	if _packs.has(key):
		return _packs[key]
	var body := Outfit.new()
	body.sex = o.sex
	body.stout = o.stout
	body.above = o.above
	var a := BodyKit.new().build(body, true)
	var where: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var corners: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var chest := PackedInt32Array()
	for t in range(0, corners.size(), 3):
		var mid := (where[corners[t]] + where[corners[t + 1]] + where[corners[t + 2]]) / 3.0
		if mid.y > 0.95 and mid.y < 1.56 and absf(mid.x) < 0.24:
			chest.append_array(corners.slice(t, t + 3))
	# How far the chest or the back is from the middle there.
	var skin := func(y: float, x: float, front: bool) -> float:
		var to := Vector3(0, 0, -1 if front else 1)
		var far := 0.06
		for t in range(0, chest.size(), 3):
			var hit: Variant = Geometry3D.segment_intersects_triangle(Vector3(x, y, 0), Vector3(x, y, 0) + to * 0.4, where[chest[t]], where[chest[t + 1]], where[chest[t + 2]])
			if hit != null:
				far = maxf(far, absf(hit.z))
		return far + 0.010
	var k := MeshKit.new()
	k.tag1 = Vector2(TORSO, 0)
	k.tag = Vector2(Looks.OTHER, 0)
	var black := Color("1d2024")
	var red := Color("b5342a")
	var back: float = maxf(skin.call(1.38, 0.0, false), skin.call(1.12, 0.0, false)) - 0.012
	k.at_box(Vector3(0, 1.335, back + 0.055), Vector3(0.150, 0.115, 0.055), black, Vector2(0.86, 0.72))
	k.at_box(Vector3(0, 1.140, back + 0.064), Vector3(0.148, 0.095, 0.064), black)
	k.box(Transform3D(Basis(Vector3.RIGHT, 0.10), Vector3(0, 1.335, back + 0.107)), Vector3(0.095, 0.075, 0.006), red)
	k.at_box(Vector3(0, 1.140, back + 0.131), Vector3(0.100, 0.060, 0.005), black.lightened(0.12))
	k.at_box(Vector3(0.165, 1.085, back + 0.045), Vector3(0.018, 0.012, 0.030), Color("d9b13a")) # what one pulls
	for s: float in [-1.0, 1.0]:
		var way := PackedVector3Array()
		for y: float in [1.02, 1.12, 1.22, 1.32, 1.40, 1.445]:
			way.append(Vector3(s * lerpf(0.118, 0.098, (y - 1.02) / 0.42), y, -skin.call(y, 0.11, true) - 0.006))
		way.append(Vector3(s * 0.098, 1.512, -0.015))
		way.append(Vector3(s * 0.098, 1.508, 0.055))
		way.append(Vector3(s * 0.098, 1.440, back + 0.03))
		for i in way.size() - 1:
			var p := way[i]
			var q := way[i + 1]
			var x := Vector3(0.021, 0, 0)
			var out := x.cross(q - p).normalized() * -0.004
			if out.dot((p + q) * 0.5 - Vector3(0, 1.25, 0)) < 0.0:
				out = -out
			if x.cross(q - p).dot(out) > 0.0:
				k.quad(p - x + out, p + x + out, q + x + out, q - x + out, black.lightened(0.06))
			else:
				k.quad(p + x + out, p - x + out, q - x + out, q + x + out, black.lightened(0.06))
	for y: float in [1.03, 1.30]: # round the hips, and across the chest
		var half := 0.118 if y < 1.1 else 0.103
		var z: float = -skin.call(y, 0.03, true) - 0.012
		k.at_box(Vector3(0, y, z), Vector3(half, 0.014, 0.004), black)
		k.at_box(Vector3(0, y, z - 0.005), Vector3(0.024, 0.018, 0.004), Color("8d9094"))
	_packs[key] = k.arrays()
	return _packs[key]


# ------------------------------------------------------------ those in cars nobody plays in

## Somebody who sits in a car: the plain shape without what no window shows, bent once and
## for all.
static func seated(o: Outfit, m: int, seat: int) -> Array:
	if _dressed != int(Settings.real_people):
		_dress()
	var key := key_of(o, true)
	if not _seated.has(key):
		_seated[key] = BodyKit.new().build(o, true, true)
	# (true: with copies of the lists inside, or everybody after the first would be bent twice)
	var a: Array = _seated[key].duplicate(true)
	_bend(a, BodyMoves.sitting(m, seat))
	return a


## What person.gdshader does to somebody who does not move, for good.
static func _bend(a: Array, p: BodyMoves.Pose) -> void:
	var where: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var looks: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var part: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
	var made_of: PackedVector2Array = a[Mesh.ARRAY_TEX_UV2]
	var goes: PackedColorArray = a[Mesh.ARRAY_COLOR]
	var pelvis := Vector3(0, BodyMoves.HIPS, 0)
	var waist := Vector3(0, 1.05, 0)
	var neck := Vector3(0, 1.50, 0)
	var low := Basis(Vector3.RIGHT, -p.chest.x * 0.45)
	var high := Basis(Vector3.RIGHT, -p.chest.x)
	var look := Basis(Vector3.RIGHT, -p.chest.x * 0.35 - p.chest.w)
	var at_waist := p.at + low * (waist - pelvis)
	var bones := {}
	for which: int in [ARM_L, ARM_R, LEG_L, LEG_R]:
		var s := -1.0 if which in [ARM_L, LEG_L] else 1.0
		if which in [ARM_L, ARM_R]:
			var from := at_waist + high * (Vector3(s * SHOULDER.x, SHOULDER.y, 0) - waist)
			bones[which] = _reach(from, p.hand_l if s < 0.0 else p.hand_r, Vector3(s * 0.55, -0.75, 0.35), UPPER, FORE, -1.0)
		else:
			var from := p.at + low * (Vector3(s * HIP.x, HIP.y, 0) - pelvis)
			bones[which] = _reach(from, p.foot_l if s < 0.0 else p.foot_r, Vector3(s * 0.06, 0.12, -1.0), HIP.y - KNEE, KNEE - ANKLE, 1.0)
	for i in where.size():
		var which := int(part[i].x + 0.5)
		var w := part[i].y
		# With the trunk.
		var up := 1.0 if which == HEAD else smoothstep(0.97, 1.24, where[i].y)
		var q := (p.at + low * (where[i] - pelvis)).lerp(at_waist + high * (where[i] - waist), up)
		var m := (low * looks[i]).lerp(high * looks[i], up)
		if which == HEAD:
			q = q.lerp(at_waist + high * (neck - waist) + look * (where[i] - neck), w)
			m = m.lerp(look * looks[i], w)
		elif which in bones:
			var b: Array = bones[which]
			var one: Basis = b[1]
			var two: Basis = b[2]
			var s := -1.0 if which in [ARM_L, LEG_L] else 1.0
			var mine: Vector3
			var turned: Vector3
			if which in [ARM_L, ARM_R]:
				var over := Vector3(s, 1, 1)
				var r := where[i] * over
				var rn := looks[i] * over
				mine = (one * (UNBEND_UPPER * (r - SHOULDER) * over) + b[0]).lerp(two * (UNBEND_FORE * (r - ELBOW_AT) * over) + b[3], w)
				mine = mine.lerp(two * (UNBEND_HAND * (r - WRIST_AT) * over - Vector3(0, FORE, 0)) + b[3], goes[i].g)
				turned = (one * (UNBEND_UPPER * rn * over)).lerp(two * (UNBEND_FORE * rn * over), maxf(w, goes[i].g))
			else:
				mine = (one * (where[i] - Vector3(s * HIP.x, HIP.y, 0)) + b[0]).lerp(two * (where[i] - Vector3(s * HIP.x, KNEE, 0)) + b[3], w)
				turned = (one * looks[i]).lerp(two * looks[i], w)
			var trunk := goes[i].r if made_of[i].x < 3.5 else goes[i].a if made_of[i].x < 4.5 else 0.0
			q = mine.lerp(q, trunk)
			m = turned.lerp(m, trunk)
		where[i] = q
		looks[i] = m.normalized()
	a[Mesh.ARRAY_VERTEX] = where
	a[Mesh.ARRAY_NORMAL] = looks


## Two bones that reach for a place: where they begin, how each is turned, and the joint
## between them.
static func _reach(from: Vector3, to: Vector3, pole: Vector3, l1: float, l2: float, sign_: float) -> Array:
	var d := to - from
	var far := clampf(d.length(), 0.16, (l1 + l2) * 0.997)
	d = d.normalized()
	to = from + d * far
	var c := (l1 * l1 + far * far - l2 * l2) / (2.0 * l1 * far)
	var o := (pole - d * d.dot(pole)).normalized()
	var mid := from + (d * c + o * sqrt(maxf(1.0 - c * c, 0.0))) * l1
	var x := d.cross(o) * sign_
	var y1 := (from - mid) / l1
	var y2 := (mid - to) / l2
	return [from, Basis(x, y1, x.cross(y1)), Basis(x, y2, x.cross(y2)), mid]
