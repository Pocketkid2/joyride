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
const EACH := 10 ## so many faces there are of men and of women: one for each skin
## What the parts are called in the file, by the numbers of Outfit.
const ABOVE: Array[String] = ["jacket", "tee", "shirt", "hoodie", "suit", "uniform", "vest", "tee", "army", "swim", "plaid", "denim", "padded", "polo", "sweater", "blazer", "office", "hivis", "overalls", "western", "short_shirt"]
const WHOLE: Array[String] = ["suit", "uniform", "army", "overalls"] ## these have pants of their own
const HAIR: Array[String] = ["short", "shaved", "long", "tail", "bun", "curls", "afro", "mohawk", "bob", "bald"]
const HATS: Array[String] = ["", "cap", "beanie", "peaked", "helmet", "cowboy", "straw", "fedora", "bucket", "flat", "bandana", "trucker", "backwards", "hard"]
const NAVY := Color("1b2742")

# As tools/models/people.gd measured them: how far out what they wear above is all round, in
# rows from below to above, with how low it hangs there after them; and how much room is in a hat,
# for WAYS directions round and UPS from below to above, with how far up its rim is after them and
# how far out. The same there is for a bald head.
const ROUND := 24
const ROWS := 9
const LOWEST := 0.78
const EVERY := 0.04
const CROWN := Vector3(0, 1.70, 0) ## it was measured from there
const WAYS := 48
const UPS := 36
const FROM_UP := -1.1 ## radians above level, where the lowest of those rows is
const ACROSS := 60 ## and how far down a hat comes is known for so many steps across, of so much
const STEP := 0.01
# A woman's head is smaller, and so is what she has on it: how large that is, and how much lower it
# sits. Hats know all directions as if they were on a man.
const HER := 0.94
const HER_AT := Vector3(0, -0.006, 0.004)

## A body of somebody's own is made on the side, see want(), and so many are kept.
const MOST := 220

static var _all := {} ## the file
static var _pictures := {} ## the pictures out of it, until the graphics card has them
static var _dressed := -1 ## whether the material has its pictures, and which
static var _bodies := {} ## arrays of those that have been seen, by what they look like, and the one longest ago first
static var _making := {} ## which of them are being made, each with the task and what comes out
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
# How much there is of each of Outfit.moves, and how far that takes each corner and its light.
# All of it is put together on a body in the middle of everything, and only then it goes there.
var much := PackedFloat32Array()
var dv := PackedVector3Array()
var dn := PackedVector3Array()


static func forget() -> void:
	for key: Array in _making:
		WorkerThreadPool.wait_for_task_completion(_making[key][0])
	_making.clear()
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
	var moves := ImageTexture.create_from_image(Recorded.image())
	for shader: String in ["person", "wisps"]:
		Looks.material(shader).set_shader_parameter("moves", moves)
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


## Two numbers for all of it that is in the mesh.
static func key_of(o: Outfit, plain: bool) -> Array:
	var key := o.sex | o.above << 1 | o.below << 6 | o.hair << 9 | o.shoes << 13 | int(plain) << 17 | o.hat << 18 | (o.hat_tint if o.hat != Outfit.NO_HAT else 0) << 22
	return [key | int(o.above == Outfit.APRON and _is_light(o)) << 27, o.shape if o.shape != Outfit.USUAL else 0]


## Whether there is somebody like that yet. If not, they are made on the side, and one asks again.
static func want(o: Outfit, plain: bool) -> bool:
	var key := key_of(o, plain)
	if _bodies.has(key):
		return true
	if not _making.has(key):
		read()
		var about := Outfit.of(0, 0)
		for what: String in ["sex", "above", "coat", "below", "hair", "shoes", "hat", "hat_tint", "shape"]:
			about.set(what, o.get(what))
		var out := []
		_making[key] = [WorkerThreadPool.add_task(func() -> void:
				out.append(BodyKit.new().build(about, plain))
				if not plain:
					out.append_array([_strand_key(about), _stands_off(about)]), false, "Somebody"), out]
	if not WorkerThreadPool.is_task_completed(_making[key][0]):
		return false
	_finish(key)
	return true


static func _finish(key: Array) -> void:
	WorkerThreadPool.wait_for_task_completion(_making[key][0])
	var out: Array = _making[key][1]
	_bodies[key] = out[0]
	if out.size() > 1:
		_strands[out[1]] = out[2]
	_making.erase(key)


## Puts that last among what is kept, and drops what nobody has asked for longest.
static func _keep(of: Dictionary, key: Array) -> void:
	var it: Variant = of[key]
	of.erase(key)
	of[key] = it
	while of.size() > MOST:
		of.erase(of.keys()[0])


## `case` is the briefcase in their left hand: 1 more than what a Crate looks like, or 0.
static func mesh_of(o: Outfit, plain := false, weapon := 0, left := false, pack := false, case := 0) -> ArrayMesh:
	if _dressed != int(Settings.real_people):
		_dress()
	var key := key_of(o, plain)
	var armed := [key[0] | weapon << 32 | int(left) << 36 | int(pack) << 37 | case << 38, key[1]]
	if not _meshes.has(armed):
		if _making.has(key):
			_finish(key)
		if not _bodies.has(key):
			_bodies[key] = BodyKit.new().build(o, plain)
		_keep(_bodies, key)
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
	_keep(_meshes, armed)
	return _meshes[armed]


## A body and what it holds as one. The shader finds the way to slide a bolt by how far the
## grip leans, which is said where the shade is.
static func _with(body: Array, thing: Array, lean: float) -> Array:
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	var shades: PackedColorArray = (thing[Mesh.ARRAY_COLOR] as PackedColorArray).duplicate()
	for i in shades.size():
		shades[i].a = lean
	# It goes where the hand does, which hangs further out on somebody heavy, see _hang.
	var which: PackedVector2Array = (thing[Mesh.ARRAY_TEX_UV] as PackedVector2Array).duplicate()
	var wide := _how_wide(body)
	for i in which.size():
		which[i].y = roundf(which[i].y) + (wide if which[i].x > LEG_R + 0.5 else 0.0) * 0.4
	for part: int in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_COLOR, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2]:
		out[part] = body[part].duplicate()
		out[part].append_array(shades if part == Mesh.ARRAY_COLOR else which if part == Mesh.ARRAY_TEX_UV else thing[part])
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
	var key := _strand_key(o)
	if not _strands.has(key):
		_strands[key] = _stands_off(o)
	_keep(_strands, key)
	return _strands[key]


static func _strand_key(o: Outfit) -> Array:
	return [o.sex | o.hair << 1 | o.hat << 6, key_of(o, false)[1]]


## Makes them, on any thread.
static func _stands_off(o: Outfit) -> Array:
	var part: Dictionary = read().heads[o.sex][HAIR[o.hair]].get("wisps", {})
	if part.is_empty():
		return []
	var kit := BodyKit.new()
	kit.much = o.moves()
	kit._add(part)
	if o.hat != Outfit.NO_HAT:
		kit._under(0, o, true)
	kit._go()
	return [] if kit.idx.is_empty() else kit._arrays() # (a hat may cover all of them)


## `hidden`: only what one sees of them through the windows of a car.
func build(o: Outfit, plain: bool, hidden := false) -> Array:
	var all := read()
	var shape := "plain" if plain else "near"
	much = o.moves()
	var above := ABOVE[Outfit.HERS.get(o.above, o.above) if o.sex == Outfit.WOMAN else o.above]
	var top: Dictionary = all.tops[o.sex][above]
	_add(top[shape])
	var of_top := v.size()
	var gear := Vector2i.ZERO
	if o.above == Outfit.APRON and not hidden: # white over whatever is dark, and the other way round
		_paint(_add(all.aprons[o.sex][shape]), Color("4b4d55") if _is_light(o) else Color("e8e6df"))
	if o.above == Outfit.UNIFORM and not hidden:
		var from := _add(all.hats.gear[shape])
		_paint(from, Color.WHITE)
		if o.sex == Outfit.WOMAN:
			for i in range(from, v.size()):
				v[i] *= Vector3(0.93, 1.0, 0.93)
		gear = Vector2i(from, v.size())
	# Below: a suit and uniforms have pants of their own.
	var barefoot := o.below == Outfit.BARE or o.below == Outfit.BOARD
	var below := above if above in WHOLE else "short" if o.below == Outfit.SHORTS else "boots" if o.below == Outfit.BOOTS else "long"
	if barefoot:
		below = "swim" if o.below == Outfit.BARE else "board%d" % (o.shoes % Outfit.PRINTS)
	var from := v.size()
	_add(all.below[o.sex][below][shape], 0.45 if hidden else -1.0)
	if below != above and o.above != Outfit.SWIM:
		_tuck(from, top.round)
		_meet(from, top.round)
		if o.shape != 0 and o.shape != Outfit.USUAL:
			_along(from, of_top, top.round)
	if not hidden and not barefoot:
		var pairs: Dictionary = all.shoes[o.sex]
		_paint(_add((pairs[below] if pairs.has(below) else pairs.get("sneakers", pairs.short))[shape]), Outfit.SHOES[o.shoes][1])
	# The head, and hair that lies flat under a hat.
	from = _add(all.heads[o.sex][HAIR[o.hair]][shape])
	if o.hat != Outfit.NO_HAT:
		_under(from, o, false, plain)
		from = _add(all.hats[HATS[o.hat]][shape])
		for i in range(from, v.size()):
			if o.sex == Outfit.WOMAN:
				v[i] = CROWN + HER_AT + (v[i] - CROWN) * HER
			dv[i] = _with_hat(v[i], o.sex)
		if o.hat != Outfit.HELMET: # that one has its own colours
			_paint(from, NAVY if o.hat == Outfit.PEAKED else Outfit.HAT_CLOTH[o.hat_tint][1])
		if o.hat == Outfit.PEAKED and not plain:
			var k := MeshKit.new()
			k.tag1 = Vector2(HEAD, 1)
			k.tag = Vector2(Looks.OTHER, 0)
			k.at_box(Vector3(0, 1.757, -0.140), Vector3(0.014, 0.017, 0.006), Color("e0b64a"), Vector2(0.7, 1.0))
			_append(k.v, k.n, k.uv, k.uv2, k.c, PackedFloat32Array(), k.idx)
	_add(all.eyes[o.sex][shape])
	_go()
	if gear.y > 0:
		_strap(gear)
	if not hidden:
		_hang()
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
	var from := _append(part.v, part.n, part.limb, part.stuff, part.goes, part.at, corners)
	var moves: Array = part.get("moves", [])
	for m in mini(moves.size(), much.size()):
		if absf(much[m]) < 0.01 or moves[m].is_empty():
			continue
		var far := _unpacked(moves[m][0])
		var turns := _unpacked(moves[m][1])
		var by := much[m]
		for i in far.size():
			dv[from + i] += far[i] * by
			dn[from + i] += turns[i] * by
	return from


## Each of them is kept as three numbers of two bytes.
static func _unpacked(bytes: PackedByteArray) -> PackedVector3Array:
	var img := Image.create_from_data(bytes.size() / 6, 1, false, Image.FORMAT_RGBH, bytes)
	img.convert(Image.FORMAT_RGBF)
	return img.get_data().to_vector3_array()


func _append(v_: PackedVector3Array, n_: PackedVector3Array, limb_: PackedVector2Array, stuff_: PackedVector2Array, cols_: PackedColorArray, at_: PackedFloat32Array, idx_: PackedInt32Array) -> int:
	var from := v.size()
	v.append_array(v_)
	n.append_array(n_)
	limb.append_array(limb_)
	stuff.append_array(stuff_)
	cols.append_array(cols_)
	at.append_array(at_)
	at.resize(v.size() * 3)
	dv.resize(v.size())
	dn.resize(v.size())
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
		dv.append(dv[i].lerp(dv[j], t))
		dn.append(dn[i].lerp(dn[j], t))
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


## At the hem a shirt and the pants under it are as wide as each other, or the pants stand out below
## it like a shelf: the shirt gets a little wider there, and the pants begin a little narrower.
func _meet(from: int, round_: PackedFloat32Array) -> void:
	var wide := PackedFloat32Array() # how far out the pants are at the hem, all round
	var hem_out := PackedFloat32Array() # and the shirt
	wide.resize(ROUND)
	hem_out.resize(ROUND)
	for i in range(from, v.size()):
		var p := v[i]
		var hem := _hem(p, round_)
		if p.y > hem + 0.001 or p.y < hem - 0.05 or p.y < 0.70:
			continue
		var off := Vector2(p.x, p.z - 0.01)
		var k := roundi(fposmod(atan2(off.y, off.x) / TAU, 1.0) * ROUND) % ROUND
		wide[k] = maxf(wide[k], off.length())
	for i in from:
		if limb[i].x > 0.5 and limb[i].x < 3.5:
			continue
		var p := v[i]
		if p.y < _hem(p, round_) + 0.03:
			var off := Vector2(p.x, p.z - 0.01)
			var k := roundi(fposmod(atan2(off.y, off.x) / TAU, 1.0) * ROUND) % ROUND
			hem_out[k] = maxf(hem_out[k], off.length())
	var more := PackedFloat32Array()
	more.resize(ROUND)
	for k in ROUND: # where there is no corner, as wide as beside it
		for all: PackedFloat32Array in [wide, hem_out]:
			if all[k] == 0.0:
				var a := all[(k + ROUND - 1) % ROUND]
				var b := all[(k + 1) % ROUND]
				all[k] = maxf(a, b) if minf(a, b) == 0.0 else (a + b) * 0.5
		more[k] = clampf(wide[k] + 0.005 - hem_out[k], 0.0, 0.06) if wide[k] > 0.0 and hem_out[k] > 0.0 else 0.0
	for i in v.size():
		if limb[i].x > 0.5 and limb[i].x < 3.5:
			continue
		var p := v[i]
		var up := p.y - _hem(p, round_)
		if up > 0.18 or up < -0.16 or p.y < 0.6:
			continue
		var off := Vector2(p.x, p.z - 0.01)
		var at_ := fposmod(atan2(off.y, off.x) / TAU, 1.0) * ROUND
		var k := int(at_) % ROUND
		var by := lerpf(more[k], more[(k + 1) % ROUND], at_ - floorf(at_))
		if by <= 0.0:
			continue
		var far := off.length()
		if i < from:
			far += by * 0.6 * smoothstep(0.18, 0.0, up)
		elif up <= 0.001:
			var hem_at := lerpf(hem_out[k], hem_out[(k + 1) % ROUND], at_ - floorf(at_)) + by * 0.6
			far = minf(far, hem_at - 0.005 - 0.28 * up)
		off = off.normalized() * far
		v[i] = Vector3(off.x, p.y, off.y + 0.01)


## Pants go the same way as the hem above them for whoever is built in another way, or they would
## come out below it all round.
func _along(from: int, of_top: int, round_: PackedFloat32Array) -> void:
	var hem := PackedInt32Array()
	for i in of_top:
		if v[i].y < 1.14 and (limb[i].x < 1.5 or limb[i].x > 3.5):
			hem.append(i)
	if hem.is_empty():
		return
	for i in range(from, v.size()):
		var much_ := smoothstep(-0.10, 0.0, v[i].y - _hem(v[i], round_))
		if much_ <= 0.0:
			continue
		var best := hem[0]
		for j in hem:
			if v[j].distance_squared_to(v[i]) < v[best].distance_squared_to(v[i]):
				best = j
		dv[i] = dv[i].lerp(dv[best], much_)


## Everything goes where it is on somebody with that build and that face.
func _go() -> void:
	for i in v.size():
		v[i] += dv[i]
		n[i] = (n[i] + dn[i]).normalized()
	dv.fill(Vector3.ZERO)
	dn.fill(Vector3.ZERO)


## What is on a belt lies against the hips, however wide those are: each thing by itself.
func _strap(those: Vector2i) -> void:
	var belongs := PackedInt32Array() # which thing each corner is of, by its first one
	for i in range(those.x, those.y):
		belongs.append(i)
	var first := func(i: int) -> int:
		while belongs[i - those.x] != i:
			i = belongs[i - those.x]
		return i
	var places := {}
	for i in range(those.x, those.y): # (corners at one place are one)
		var key := Vector3i((v[i] * 2000.0).round())
		if places.has(key):
			belongs[first.call(i) - those.x] = first.call(places[key])
		else:
			places[key] = i
	for t in range(0, idx.size(), 3):
		if idx[t] >= those.x and idx[t] < those.y:
			for k in 2:
				var a: int = first.call(idx[t + k])
				var b: int = first.call(idx[t + k + 1])
				belongs[maxi(a, b) - those.x] = mini(a, b)
	var things := {}
	for i in range(those.x, those.y):
		var f: int = first.call(i)
		if not things.has(f):
			things[f] = PackedInt32Array()
		things[f].append(i)
	for f: int in things:
		var all: PackedInt32Array = things[f]
		var box := AABB(v[all[0]], Vector3.ZERO)
		for i in all:
			box = box.expand(v[i])
		var mid := box.get_center()
		var out := Vector2(mid.x, mid.z - 0.01).normalized()
		var inner := 9.0
		for i in all:
			inner = minf(inner, Vector2(v[i].x, v[i].z - 0.01).dot(out))
		var hips := 0.0
		for i in v.size():
			if i >= those.x and i < those.y or limb[i].x > 0.5 and limb[i].x < 3.5 or v[i].y < maxf(box.position.y, 0.82) - 0.02 or v[i].y > box.end.y + 0.02:
				continue
			var off := Vector2(v[i].x, v[i].z - 0.01)
			if absf(off.cross(out)) < 0.045:
				hips = maxf(hips, off.dot(out))
		if hips > 0.0:
			var by := hips - 0.006 - inner
			for i in all:
				v[i] += Vector3(out.x, 0, out.y) * by


## Says at the arms how far out they have to hang so that neither a hand nor an elbow is in the
## body they belong to. person.gdshader has where they would hang otherwise.
func _hang() -> void:
	var hips := 0.0
	var waist := 0.0
	for i in v.size():
		var p := v[i]
		if p.y < 0.70 or p.y > 1.16 or p.z < -0.14 or p.z > 0.08 or limb[i].x > 0.5 and limb[i].x < 3.5 or limb[i].x > 5.5:
			continue
		if p.y < 0.96:
			hips = maxf(hips, absf(p.x))
		else: # so much further out is the arm there already
			waist = maxf(waist, absf(p.x) - (1.44 - p.y) * 0.086)
	var out := clampf(maxf(hips + 0.030 - 0.230, (waist + 0.034 - 0.185) * 1.35) / WIDE, 0.0, 1.0)
	for i in v.size():
		if (limb[i].x > 1.5 and limb[i].x < 3.5) and stuff[i].x < 4.5 and stuff[i].x != OTHER:
			cols[i].b = out


const WIDE := 0.25 ## metres that is, if it is 1; as in person.gdshader
const OTHER := 4 ## as in Looks


## The same of a body that is finished.
static func _how_wide(body: Array) -> float:
	var part: PackedVector2Array = body[Mesh.ARRAY_TEX_UV]
	var made_of: PackedVector2Array = body[Mesh.ARRAY_TEX_UV2]
	for i in part.size():
		if part[i].x > 1.5 and part[i].x < 3.5 and made_of[i].x != OTHER and made_of[i].x < 4.5:
			return body[Mesh.ARRAY_COLOR][i].b
	return 0.0


# ------------------------------------------------------------ hats

## How far a hat goes with the shape of a head: as a whole, for a hat does not get an ear or a dent.
func _with_hat(p: Vector3, sex: int) -> Vector3:
	var all: Array = read().get("hat_moves", [[], []])[sex]
	var sum := Vector3.ZERO
	for m in all.size():
		if absf(much[m]) > 0.01:
			sum += ((p - CROWN) * all[m][0] + all[m][1]) * much[m]
	return sum


## Out of a table for directions, what there is between four of them.
static func _out_of(table: PackedFloat32Array, way: float, up: float) -> float:
	var w := int(way) % WAYS
	var w2 := (w + 1) % WAYS
	var u := clampi(floori(up), 0, UPS - 1)
	var u2 := mini(u + 1, UPS - 1)
	var t := way - floorf(way)
	return lerpf(lerpf(table[u * WAYS + w], table[u * WAYS + w2], t), lerpf(table[u2 * WAYS + w], table[u2 * WAYS + w2], t), clampf(up - u, 0.0, 1.0))


## Hair from there on, and the head it is on, is under a hat: what is inside lies flat, what comes
## out below the rim is pressed to the head there and gets back to where it was further down, and
## what nobody sees is left away.
func _under(from: int, o: Outfit, strands := false, plain := false) -> void:
	var all := read()
	var hat: Dictionary = all.hats[HATS[o.hat]]
	var inside: PackedFloat32Array = hat.inside
	var rim: PackedFloat32Array = hat.rim # for each way how far up it is, and after those how far out
	var skull: PackedFloat32Array = all.skulls[o.sex]
	var small := HER if o.sex == Outfit.WOMAN else 1.0
	var begins := CROWN + (HER_AT if o.sex == Outfit.WOMAN else Vector3.ZERO)
	var above := PackedFloat32Array() # how far above the rim each corner is
	above.resize(from)
	for i in range(from, v.size()):
		var d := (v[i] - begins) / small
		var way := fposmod(atan2(d.z, d.x) / TAU, 1.0) * WAYS
		var a := int(way) % WAYS
		var rim_up := lerpf(rim[a], rim[(a + 1) % WAYS], way - floorf(way))
		var rim_out := lerpf(rim[WAYS + a], rim[WAYS + (a + 1) % WAYS], way - floorf(way))
		var up := asin(clampf(d.y / maxf(d.length(), 0.001), -1.0, 1.0))
		above.append((up - rim_up) * rim_out if up > rim_up else d.y - sin(rim_up) * rim_out)
	_cut_at_rim(from, above)
	for i in range(from, v.size()):
		var d := (v[i] - begins) / small
		var far := maxf(d.length(), 0.001)
		var up := asin(clampf(d.y / far, -1.0, 1.0))
		var way := fposmod(atan2(d.z, d.x) / TAU, 1.0) * WAYS
		var a := int(way) % WAYS
		var b := (a + 1) % WAYS
		var rim_up := lerpf(rim[a], rim[b], way - floorf(way))
		var rim_out := lerpf(rim[WAYS + a], rim[WAYS + b], way - floorf(way))
		var off := above[i]
		if off < -0.075:
			continue
		if stuff[i].x == 3.0: # below a hat all faces are alike
			cols[i].b *= smoothstep(-0.004, -0.030, off)
		dv[i] = dv[i].lerp(_with_hat(v[i], o.sex), smoothstep(-0.03, 0.0, off))
		if not strands and off <= 0.0 and _is_ear(i):
			continue
		var row := (up - FROM_UP) / (PI * 0.5 - FROM_UP) * UPS - 0.5
		var least := _out_of(skull, way, row) + 0.0005
		var most := 0.0
		if off > 0.0:
			most = _out_of(inside, way, maxf(row, (rim_up - FROM_UP) / (PI * 0.5 - FROM_UP) * UPS + 0.5)) - 0.0035
		else: # level from the middle of the head, for further down that is what counts
			most = (cos(rim_up) * rim_out - 0.0015 - 0.45 * off + 4.0 * off * off) / maxf(cos(up), 0.2)
			most = maxf(most, lerpf(most, least, smoothstep(0.0, -0.03, off)))
		if far > most:
			d *= lerpf(most, far, smoothstep(-0.035, -0.075, off)) / far
		if off <= 0.0: # and below the brim
			d.y = minf(d.y, _lowest(hat.brim, d) - 0.003)
		v[i] = begins + d * small
	# From far away nobody looks into a hat, and with so few corners hair would come out through it.
	var covers: float = -0.002 if plain else hat.covers
	var kept := PackedInt32Array()
	for t in range(0, idx.size(), 3):
		if idx[t] < from or minf(above[idx[t]], minf(above[idx[t + 1]], above[idx[t + 2]])) < covers:
			kept.append_array(PackedInt32Array([idx[t], idx[t + 1], idx[t + 2]]))
	idx = kept


## How far down a hat comes there, or next to it.
static func _lowest(brim: PackedFloat32Array, d: Vector3) -> float:
	var x := clampi(floori(d.x / STEP) + ACROSS / 2, 0, ACROSS - 2)
	var z := clampi(floori(d.z / STEP) + ACROSS / 2, 0, ACROSS - 2)
	var i := z * ACROSS + x
	return minf(minf(brim[i], brim[i + 1]), minf(brim[i + ACROSS], brim[i + ACROSS + 1]))


## Cuts all triangles from there on in two along the rim of a hat, or one that goes from inside it to
## outside would come out through it.
func _cut_at_rim(from: int, above: PackedFloat32Array) -> void:
	var known := {}
	var between := func(i: int, j: int) -> int:
		var key := Vector2i(mini(i, j), maxi(i, j))
		if known.has(key):
			return known[key]
		var t := (above[i] + 0.001) / (above[i] - above[j])
		var near := i if t < 0.5 else j
		v.append(v[i].lerp(v[j], t))
		n.append(n[i].lerp(n[j], t).normalized())
		dv.append(dv[i].lerp(dv[j], t))
		dn.append(dn[i].lerp(dn[j], t))
		limb.append(limb[i].lerp(limb[j], t))
		stuff.append(stuff[near])
		cols.append(cols[near])
		at.append_array(PackedFloat32Array([lerpf(at[i * 3], at[j * 3], t), lerpf(at[i * 3 + 1], at[j * 3 + 1], t), at[i * 3 + 2]]))
		above.append(-0.001)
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
			var up := above[a] > -0.001
			if up != (above[b] > -0.001) and up != (above[c] > -0.001):
				var d: int = between.call(a, b)
				var e: int = between.call(a, c)
				idx[t] = a
				idx[t + 1] = d
				idx[t + 2] = e
				more.append_array(PackedInt32Array([d, b, c, d, c, e]))
				break
	idx.append_array(more)


## Whether that is on an ear, by where it is on the picture of a head. As in tools/models/head.gd.
func _is_ear(i: int) -> bool:
	if stuff[i].x != 3.0:
		return false
	var x := at[i * 3]
	return Vector2((minf(x, 1.0 - x) - 0.242) / 0.034, (at[i * 3 + 1] - 0.352) / 0.066).length() < 1.15


# ------------------------------------------------------------ a parachute

## A parachute as it is worn: the bag on the back, and the straps over the shoulders and
## across the chest.
static func _pack(o: Outfit) -> Array:
	var key := [o.sex | o.above << 1, key_of(o, true)[1]]
	if _packs.has(key):
		return _packs[key]
	var body := Outfit.new()
	body.sex = o.sex
	body.shape = o.shape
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
			bones[which] = _reach(from, p.hand_l if s < 0.0 else p.hand_r, Vector3(s * 0.22, -0.75, 0.35), UPPER, FORE, -1.0)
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
