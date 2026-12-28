extends SceneTree
## Makes client/models/plants.bin out of trees and shrubs from Poly Haven (CC0), which have
## millions of triangles each. Of every tree it takes the trunk and the big limbs, with a few
## hundred triangles; pictures of four sprays of its leaves, for cards that stand where the
## leaves were thickest; scraps inside the crown, which are all that throws a shadow; and
## pictures of the whole tree for further off. All are one metre high.
##
##   tools/models.sh plants FOLDER
##
## It needs a window, for it takes the pictures with the game's own engine. With DIR it leaves
## them there to look at, and ONLY makes only some.

const SPRAY := 256 ## pixels
const FINE := 4 ## times as many are drawn at first
const LAYER := 512
const OUT := "res://client/models/plants.bin"

## What becomes of a plant: where it comes from, how many clouds of leaves it has, triangles
## of its wood, how thick it is by height, and its colours.
class Plant:
	var from := ""
	var stem := "" ## whose wood it has, if not its own
	var part := "" ## the node, if there is more than one plant in the file
	var clouds := 40
	var wood := 320
	var wide := 0.0 ## how far its crown reaches by its height, 0 as it is
	var trunk := 0.0 ## and how thick its trunk is at the height of one's chest
	var leaf := Color.WHITE ## times this
	var gain := Color.WHITE ## of which the pictures have so much
	var violet := 0.0 ## how much of the leaves' colour gives way to `leaf`
	var fill := 1.0 ## how large the cards are
	var airy := 1.0 ## how much of a picture of its leaves should be leaves
	var bare := false

	func _init(d: Dictionary) -> void:
		for key: String in d:
			set(key, d[key])


var folder := ""
var layers: Array[Image] = []
var leafage: Image ## for hedges, see _fill
var layer_of := {} ## what it shows -> its number
var out := {}
var _lids := 0
var _view: SubViewport
var _cam: Camera3D
var _scenes := {}
var _rng := RandomNumberGenerator.new()


func _init() -> void:
	folder = OS.get_environment("FOLDER")
	create_timer(3600.0).timeout.connect(quit)
	_go.call_deferred()


func _go() -> void:
	_view = SubViewport.new()
	_view.own_world_3d = true
	_view.transparent_bg = true
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_view.size = Vector2i(SPRAY * FINE, SPRAY * FINE)
	root.add_child(_view)
	_cam = Camera3D.new()
	_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	_view.add_child(_cam)
	_cam.make_current()
	var list := {
		"broad0": Plant.new({from = "island_tree_02", clouds = 44, wide = 0.4, trunk = 0.036, leaf = Color(1.45, 1.6, 1.7)}),
		"broad1": Plant.new({from = "tree_small_02", clouds = 46, wide = 0.39, trunk = 0.034, leaf = Color(1.45, 1.5, 1.25), fill = 1.1}),
		"oak0": Plant.new({from = "island_tree_01", clouds = 56, wide = 0.53, trunk = 0.05, leaf = Color(1.1, 1.2, 1.35)}),
		"oak1": Plant.new({from = "island_tree_02", clouds = 54, wide = 0.54, trunk = 0.05, leaf = Color(1.15, 1.25, 1.45)}),
		"blossom0": Plant.new({from = "jacaranda_tree", stem = "tree_small_02", clouds = 84, wide = 0.4, trunk = 0.036, leaf = Color(0.56, 0.48, 0.72), violet = 0.8, airy = 0.3, fill = 1.3}),
		"gum0": Plant.new({from = "tree_small_02", clouds = 52, wide = 0.26, trunk = 0.016, leaf = Color(1.5, 1.5, 1.6), fill = 1.05}),
		"pine0": Plant.new({from = "fir_sapling_medium", part = "fir_sapling_medium_a_LOD0", clouds = 30, wood = 120, wide = 0.23, trunk = 0.02, leaf = Color(1.25, 1.4, 1.45)}),
		"pine1": Plant.new({from = "fir_sapling_medium", part = "fir_sapling_medium_b_LOD0", clouds = 30, wood = 120, wide = 0.23, trunk = 0.02, leaf = Color(1.25, 1.4, 1.45)}),
		"dead0": Plant.new({from = "tree_small_02", wood = 520, wide = 0.28, trunk = 0.025, bare = true}),
		"bush0": Plant.new({from = "searsia_lucida", part = "searsia_lucida_a_LOD0", clouds = 20, wood = 0, wide = 0.55, leaf = Color(1.0, 1.0, 1.0), fill = 2.0}),
		"bush1": Plant.new({from = "searsia_burchellii", part = "searsia_burchellii_medium_LOD0", clouds = 20, wood = 0, wide = 0.55, leaf = Color(1.0, 1.05, 1.0), fill = 2.0}),
	}
	# Colours in the corners of a mesh only ever make a picture darker. So pictures are as
	# bright as the brightest plant wants that shares them.
	var most := {}
	for name: String in list:
		var q: Plant = list[name]
		var c: Color = most.get(q.from, Color(0, 0, 0))
		most[q.from] = Color(maxf(c.r, q.leaf.r), maxf(c.g, q.leaf.g), maxf(c.b, q.leaf.b))
	for name: String in list:
		var q: Plant = list[name]
		q.gain = most[q.from]
		q.leaf = Color(q.leaf.r / q.gain.r, q.leaf.g / q.gain.g, q.leaf.b / q.gain.b) if q.violet == 0.0 else q.leaf
	var only := OS.get_environment("ONLY").split(",", false)
	for name: String in list:
		if only.is_empty() or name in only:
			await _plant(name, list[name])
	if only.is_empty() or "palm" in only:
		await _palms()
	if only.is_empty() or "cypress" in only:
		await _cypress()
	if only.is_empty() or "boulder" in only:
		_boulders()
	await _fill()
	_save()
	quit()


# ------------------------------------------------------------ what is in the downloads

## The parts of a model by what they are made of: its name -> arrays, and the picture on it.
func _parts(p: Plant) -> Dictionary:
	var key := p.from + p.part
	if _scenes.has(key):
		return _scenes[key]
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if doc.append_from_file(folder + "/" + p.from + "/m.gltf", state) != OK:
		push_error("No " + p.from)
		return {}
	var top: Node = doc.generate_scene(state)
	var found := {}
	for m: MeshInstance3D in top.find_children("*", "MeshInstance3D", true, false):
		if p.part != "" and m.name != p.part:
			continue
		for s in m.mesh.get_surface_count():
			var mat: BaseMaterial3D = m.mesh.surface_get_material(s)
			found[mat.resource_name] = {arrays = m.mesh.surface_get_arrays(s), look = mat, turn = m.transform.basis}
	top.free()
	_scenes[key] = found
	return found


static func _is_leaf(name: String) -> bool:
	return name.contains("leaves") or name == "fir_sapling_medium_twigs"


static func _is_wood(name: String) -> bool:
	return not _is_leaf(name) and not name.contains("twigs") and not name.ends_with("_dead")


# ------------------------------------------------------------ one plant

func _plant(name: String, p: Plant) -> void:
	var parts := _parts(p)
	if parts.is_empty():
		return
	_rng.seed = hash(name)
	var own := _measure(p, parts)
	var high: float = own.high
	var foot: Vector3 = own.foot
	print("%s: %.1f m high, crown reaches %.2f of that, made %.2f times as wide" % [name, high, own.wide, own.size.x * high])
	var size: Vector3 = own.size
	var leaves: PackedVector3Array = own.leaves
	var puffs := [] if p.bare else _clouds(leaves, p.clouds)
	var arr := {}
	var bark := _bark(p, parts)
	arr.wood = _wood(p, parts, foot, size, p.wood, bark)
	if p.stem != "": # it stands on that of another
		var q := Plant.new({from = p.stem, wide = p.wide * 0.8, trunk = p.trunk})
		var of := _parts(q)
		var its := _measure(q, of)
		arr.wood = _wood(q, of, its.foot, its.size, p.wood, _bark(q, of))
	var spray := await _sprays(p, parts, puffs)
	if p.from.begins_with("fir"):
		arr.cards = _boughs(p, spray, int(name.right(1)))
		arr.hull = _cones(p)
	else:
		arr.cards = _cards(p, puffs, foot, size, spray)
		arr.hull = _hull(p, puffs, foot, size)
	arr.whole = MeshKit.new()
	if name.ends_with("0"):
		arr.whole = await _portrait(name, arr, 0.0 if p.bare else 0.66, Vector3(0, 0.6, 0))
	if name.begins_with("bush"): # the wind moves it less
		for k: MeshKit in [arr.cards, arr.whole]:
			for q in k.uv2.size():
				k.uv2[q].y = 0.32
	arr.puffs = puffs.size()
	out[name] = arr
	print("  wood %d, cards %d, hull %d, far %d triangles" % [arr.wood.idx.size() / 3, arr.cards.idx.size() / 3, arr.hull.idx.size() / 3, arr.whole.idx.size() / 3])


## How high a plant is, where its foot stands, how far its crown reaches by its height, what
## makes it a metre high and as wide as wanted, and where its leaves are.
func _measure(p: Plant, parts: Dictionary) -> Dictionary:
	var high := 0.0
	var foot := Vector3.ZERO
	var feet := 0
	var leaves := PackedVector3Array()
	for m: String in parts:
		var v: PackedVector3Array = parts[m].arrays[Mesh.ARRAY_VERTEX]
		var step := maxi(v.size() / 60000, 1)
		for k in range(0, v.size(), step):
			high = maxf(high, v[k].y)
			if _is_leaf(m):
				leaves.append(v[k])
	for m: String in parts:
		if _is_wood(m):
			var v: PackedVector3Array = parts[m].arrays[Mesh.ARRAY_VERTEX]
			for k in range(0, v.size(), 3):
				if v[k].y > high * 0.03 and v[k].y < high * 0.08:
					foot += v[k]
					feet += 1
	foot /= maxi(feet, 1)
	foot.y = 0.0
	var reach := PackedFloat32Array()
	for v in leaves:
		reach.append(Vector2(v.x - foot.x, v.z - foot.z).length())
	reach.sort()
	var own_wide := reach[reach.size() * 95 / 100] / high if not reach.is_empty() else 0.3
	var wide := (p.wide if p.wide > 0.0 else own_wide) / own_wide
	return {high = high, foot = foot, wide = own_wide, size = Vector3(wide / high, 1.0 / high, wide / high), leaves = leaves}


## Where the leaves are: places as far apart as possible that share them evenly, each with how
## far its leaves reach and how many it has.
func _clouds(leaves: PackedVector3Array, many: int) -> Array:
	var pts := PackedVector3Array()
	for k in 14000:
		pts.append(leaves[_rng.randi() % leaves.size()])
	var at := PackedVector3Array([pts[0]])
	var far := PackedFloat32Array()
	far.resize(pts.size())
	far.fill(1e9)
	while at.size() < many:
		var best := 0
		for k in pts.size():
			far[k] = minf(far[k], pts[k].distance_squared_to(at[-1]))
			if far[k] > far[best]:
				best = k
		at.append(pts[best])
	var whose := PackedInt32Array()
	whose.resize(pts.size())
	for turn in 12:
		var sum := PackedVector3Array()
		sum.resize(many)
		var n := PackedInt32Array()
		n.resize(many)
		for k in pts.size():
			var b := 0
			var d := 1e9
			for q in many:
				var e := pts[k].distance_squared_to(at[q])
				if e < d:
					d = e
					b = q
			whose[k] = b
			sum[b] += pts[k]
			n[b] += 1
		for q in many:
			if n[q] > 0:
				at[q] = sum[q] / n[q]
	var out_ := []
	for q in many:
		var r := 0.0
		var n := 0
		for k in pts.size():
			if whose[k] == q:
				r += pts[k].distance_squared_to(at[q])
				n += 1
		if n > pts.size() / many * 0.3: # not a few leaves by themselves
			out_.append({at = at[q], r = sqrt(r / n) * 1.45, n = n})
	out_.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.n > b.n)
	return out_.filter(func(a: Dictionary) -> bool: # nor what hangs in the air
		return out_.any(func(b: Dictionary) -> bool: return a != b and a.at.distance_to(b.at) < (a.r + b.r) * 1.05))


# ------------------------------------------------------------ wood

## The picture on the wood of its branches, which goes on and on.
func _bark(p: Plant, parts: Dictionary) -> int:
	for m: String in parts:
		if _is_wood(m) and m.contains("branches"):
			var key := "bark " + p.from
			if not layer_of.has(key):
				var i: Image = parts[m].look.albedo_texture.get_image().duplicate()
				i.resize(LAYER, LAYER, Image.INTERPOLATE_LANCZOS)
				i.convert(Image.FORMAT_RGBA8)
				_layer(key, i)
			return layer_of[key]
	return 0


## The trunk and what is thick enough of the limbs, with about so many triangles.
func _wood(p: Plant, parts: Dictionary, foot: Vector3, size: Vector3, most: int, layer: int) -> MeshKit:
	var k := MeshKit.new()
	if most == 0:
		return k
	for m: String in parts:
		var twigs := m.contains("branches") and m != "fir_sapling_medium_branches"
		if not _is_wood(m) or twigs and not p.bare:
			continue
		var idx: PackedInt32Array = parts[m].arrays[Mesh.ARRAY_INDEX]
		var small := _simpler(parts[m].arrays[Mesh.ARRAY_VERTEX], idx, most, foot, 1.0 / size.y, 0.0 if not twigs else 0.02)
		print("  %s: %d triangles became %d" % [m, idx.size() / 3, small[2].size() / 3])
		# As thick at the foot as wanted, whatever is done to the crown.
		var thick := _thickness(small[0], foot, 1.0 / size.y)
		var slim := (p.trunk / (thick * size.x)) if p.trunk > 0.0 and thick > 0.0 else 1.0
		var at := PackedVector3Array()
		var nrm := PackedVector3Array()
		for q in small[0].size():
			var v: Vector3 = (small[0][q] - foot) * size
			var s := lerpf(1.0, slim, 1.0 - smoothstep(0.1, 0.45, v.y))
			at.append(Vector3(v.x * s, v.y if v.y > 0.02 else v.y - 0.04, v.z * s))
			nrm.append((small[1][q] / size).normalized())
		# The bark is laid on from eight sides, so that it is nowhere stretched.
		var made := {}
		for t in range(0, small[2].size(), 3):
			var face := (at[small[2][t + 2]] - at[small[2][t]]).cross(at[small[2][t + 1]] - at[small[2][t]]).normalized()
			var side := posmod(roundi(atan2(face.z, face.x) / TAU * 8.0), 8) if absf(face.y) < 0.8 else 8
			var a := side * TAU / 8.0
			for q in 3:
				var c: int = small[2][t + q]
				var key := Vector2i(c, side)
				if not made.has(key):
					made[key] = k.v.size()
					var v := at[c]
					k.v.append(v)
					k.n.append(nrm[c])
					k.uv.append((Vector2(v.z * cos(a) - v.x * sin(a), -v.y) if side < 8 else Vector2(v.x, v.z)) * 5.0 + Vector2(0.37, 0.0) * side)
					k.uv2.append(Vector2(layer, 0.8))
					var dark := lerpf(1.0, 0.62, smoothstep(0.3, 0.75, v.y)) * lerpf(0.7, 1.0, smoothstep(0.0, 0.06, v.y))
					if p.bare:
						dark = 1.0
					k.c.append(Color(dark, dark, dark))
				k.idx.append(made[key])
	return k


## How far the bark is from the middle of the trunk at a sixth of the height.
func _thickness(v: PackedVector3Array, foot: Vector3, high: float) -> float:
	var mid := Vector3.ZERO
	var n := 0
	for q in v:
		if q.y > high * 0.06 and q.y < high * 0.2 and Vector2(q.x - foot.x, q.z - foot.z).length() < high * 0.15:
			mid += q
			n += 1
	if n == 0:
		return 0.0
	mid /= n
	var r := 0.0
	for q in v:
		if q.y > high * 0.06 and q.y < high * 0.2 and Vector2(q.x - foot.x, q.z - foot.z).length() < high * 0.15:
			r += Vector2(q.x - mid.x, q.z - mid.z).length()
	return r / n


## [places, normals, corners] with about `most` triangles: twigs go first, as does the ground
## some of the trees stand on.
func _simpler(v: PackedVector3Array, idx: PackedInt32Array, most: int, foot: Vector3, high: float, thin: float) -> Array:
	var at := {}
	var pts := PackedVector3Array()
	var to := PackedInt32Array()
	to.resize(v.size())
	for q in v.size():
		var key := Vector3i((v[q] * 4000.0 / high).round())
		if not at.has(key):
			at[key] = pts.size()
			pts.append(v[q])
		to[q] = at[key]
	# Which corners hang together.
	var head := PackedInt32Array()
	head.resize(pts.size())
	for q in pts.size():
		head[q] = q
	var find := func(q: int) -> int:
		while head[q] != q:
			head[q] = head[head[q]]
			q = head[q]
		return q
	for t in range(0, idx.size(), 3):
		var a: int = find.call(to[idx[t]])
		for q in 2:
			var b: int = find.call(to[idx[t + 1 + q]])
			if a != b:
				head[b] = a
	var area := {}
	for t in range(0, idx.size(), 3):
		var a: int = find.call(to[idx[t]])
		area[a] = area.get(a, 0.0) + (v[idx[t + 1]] - v[idx[t]]).cross(v[idx[t + 2]] - v[idx[t]]).length()
	var sizes: Array = area.values()
	sizes.sort()
	sizes.reverse()
	var least: float = sizes[mini(sizes.size() - 1, maxi(most / 26, 1))]
	print("  %d pieces, the largest %.2f, the least that stays %.3f" % [sizes.size(), sizes[0], least])
	var keep := PackedInt32Array()
	for t in range(0, idx.size(), 3):
		if area[find.call(to[idx[t]])] < least:
			continue
		var c := PackedInt32Array([to[idx[t]], to[idx[t + 1]], to[idx[t + 2]]])
		if c[0] == c[1] or c[1] == c[2] or c[0] == c[2]:
			continue
		var low := true
		for q in 3:
			low = low and pts[c[q]].y < high * 0.015
		if not low:
			keep.append_array(c)
	var nrm := _round_normals(pts, keep)
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = pts
	a[Mesh.ARRAY_NORMAL] = nrm
	a[Mesh.ARRAY_INDEX] = keep
	var im := ImporterMesh.new()
	im.add_surface(Mesh.PRIMITIVE_TRIANGLES, a)
	im.generate_lods(180.0, 180.0, [])
	var best := keep
	for l in im.get_surface_lod_count(0):
		var i := im.get_surface_lod_indices(0, l)
		if absi(i.size() / 3 - most) < absi(best.size() / 3 - most):
			best = i
	best = _whole_ones(pts, best, high * 0.12)
	var goes := {}
	var sv := PackedVector3Array()
	var si := PackedInt32Array()
	for q in best:
		if not goes.has(q):
			goes[q] = sv.size()
			sv.append(pts[q])
		si.append(goes[q])
	return [sv, _round_normals(sv, si), si]


## Without the crumbs that are left of thin twigs: pieces that reach nowhere as far as `least`.
static func _whole_ones(v: PackedVector3Array, idx: PackedInt32Array, least: float) -> PackedInt32Array:
	var head := {}
	var find := func(q: int) -> int:
		while head.get(q, q) != q:
			q = head[q]
		return q
	for t in range(0, idx.size(), 3):
		var a: int = find.call(idx[t])
		for q in 2:
			var b: int = find.call(idx[t + 1 + q])
			if a != b:
				head[b] = a
	var box := {}
	for q in idx:
		var a: int = find.call(q)
		box[a] = (box[a] as AABB).expand(v[q]) if box.has(a) else AABB(v[q], Vector3.ZERO)
	var out_ := PackedInt32Array()
	for t in range(0, idx.size(), 3):
		if box[find.call(idx[t])].size.length() > least:
			out_.append_array(idx.slice(t, t + 3))
	return out_


static func _round_normals(v: PackedVector3Array, idx: PackedInt32Array) -> PackedVector3Array:
	var n := PackedVector3Array()
	n.resize(v.size())
	for t in range(0, idx.size(), 3):
		var c := (v[idx[t + 2]] - v[idx[t]]).cross(v[idx[t + 1]] - v[idx[t]])
		for q in 3:
			n[idx[t + q]] += c
	for q in n.size():
		n[q] = n[q].normalized()
	return n


# ------------------------------------------------------------ leaves

## Pictures of the four thickest clouds of leaves, on one layer.
func _sprays(p: Plant, parts: Dictionary, puffs: Array) -> int:
	if p.bare:
		return 0
	var key := "spray %s %s" % [p.from, p.violet]
	if layer_of.has(key):
		return layer_of[key]
	var sheet := Image.create_empty(LAYER, LAYER, false, Image.FORMAT_RGBA8)
	var mid := Vector3.ZERO
	for c in puffs:
		mid += c.at / puffs.size()
	var tried := []
	for q in mini(puffs.size(), 14):
		var c: Dictionary = puffs[q]
		var out_: Vector3 = (c.at - mid).normalized()
		var up := Vector3.UP if absf(out_.y) < 0.9 else Vector3.FORWARD
		if p.from.begins_with("fir"): # boughs seen from above, their tips at the upper edge
			up = Vector3(c.at.x, 0, c.at.z).normalized()
			out_ = Vector3.UP
		var i := await _picture(p, parts, c.at, out_, up, Vector2.ONE * c.r * 2.1, c.r, Vector2i(SPRAY, SPRAY))
		var full := 0
		for y in range(0, SPRAY, 4):
			for x in range(0, SPRAY, 4):
				full += int(i.get_pixel(x, y).a > 0.5)
		tried.append([absf(full * 16.0 / (SPRAY * SPRAY) - p.airy), i])
	tried.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for q in 4:
		sheet.blit_rect(tried[mini(q, tried.size() - 1)][1], Rect2i(0, 0, SPRAY, SPRAY), Vector2i(q % 2, q / 2) * SPRAY)
	_layer(key, sheet)
	return layer_of[key]


## A picture of part of a plant, seen from far out along `way`: what lies within `r` of a
## place.
func _picture(p: Plant, parts: Dictionary, at: Vector3, way: Vector3, up: Vector3, size: Vector2, r: float, px: Vector2i) -> Image:
	var kids: Array[Node] = []
	for m: String in parts:
		var node := MeshInstance3D.new()
		var a := ArrayMesh.new()
		a.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, parts[m].arrays)
		node.mesh = a
		var mat := ShaderMaterial.new()
		mat.shader = _shader()
		var look: BaseMaterial3D = parts[m].look
		mat.set_shader_parameter("picture", look.albedo_texture)
		mat.set_shader_parameter("two", look.uv1_scale != Vector3.ONE)
		mat.set_shader_parameter("uv_scale", Vector2(look.uv1_scale.x, look.uv1_scale.y))
		var mask := folder + "/" + p.from + "/alpha.png"
		var leafy := _is_leaf(m) or m.contains("twigs")
		if leafy and FileAccess.file_exists(mask) and not p.from.begins_with("fir"):
			mat.set_shader_parameter("mask", ImageTexture.create_from_image(Image.load_from_file(mask)))
			mat.set_shader_parameter("masked", true)
		mat.set_shader_parameter("mid", at)
		mat.set_shader_parameter("r", r)
		mat.set_shader_parameter("way", way)
		mat.set_shader_parameter("deep", maxf(r, size.x * 0.5))
		mat.set_shader_parameter("violet", p.violet if _is_leaf(m) else 0.0)
		mat.set_shader_parameter("hue", p.leaf)
		mat.set_shader_parameter("gain", p.gain if p.violet == 0.0 else Color.WHITE)
		node.material_override = mat
		if not leafy and not m.contains("branches"):
			node.visible = false
		_view.add_child(node)
		kids.append(node)
	_view.size = px * FINE
	_cam.size = size.y
	_cam.keep_aspect = Camera3D.KEEP_HEIGHT
	_cam.near = 0.01
	_cam.far = 200.0
	_cam.look_at_from_position(at + way * 90.0, at, up)
	for k in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	var big := _view.get_texture().get_image()
	for n in kids:
		n.queue_free()
	await process_frame
	return _shrink(big, px)


var _made: Shader

func _shader() -> Shader:
	if _made == null:
		_made = Shader.new()
		_made.code = """
shader_type spatial;
render_mode unshaded, cull_disabled;
uniform sampler2D picture : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D mask : filter_linear_mipmap_anisotropic;
uniform bool masked = false;
uniform bool two = false;
uniform vec2 uv_scale = vec2(1.0);
uniform vec3 mid;
uniform vec3 way;
uniform float r = 0.0;
uniform float deep = 1.0;
uniform float violet = 0.0;
uniform vec3 hue;
uniform vec3 gain;
varying vec3 at;
void vertex() { at = VERTEX; }
float rnd(vec3 p) { return fract(sin(dot(p, vec3(12.9, 78.2, 37.7))) * 43758.5); }
void fragment() {
	vec2 uv = two ? UV2 * uv_scale : UV;
	if (masked && texture(mask, uv).r < 0.5) discard;
	vec3 off = at - mid;
	if (length(off) > r * (0.64 + 0.42 * rnd(floor(at * 13.0 / r)))) discard; // not a ball
	vec3 col = texture(picture, uv).rgb;
	float light = dot(col, vec3(0.3, 0.6, 0.1));
	col = mix(col * gain, hue * (0.2 + light * 2.9), violet);
	// What lies deeper is darker, as it is among leaves.
	float d = dot(off, way) / deep;
	col *= mix(0.42, 1.08, smoothstep(-0.9, 0.75, d));
	ALBEDO = col;
}
"""
	return _made


## With soft edges, and with the colour of the leaves next to it where there is nothing.
func _shrink(big: Image, px: Vector2i) -> Image:
	big.convert(Image.FORMAT_RGBA8)
	var small := Image.create_empty(px.x, px.y, false, Image.FORMAT_RGBA8)
	var data := big.get_data()
	var w := big.get_width()
	for y in px.y:
		for x in px.x:
			var sum := Vector3.ZERO
			var a := 0.0
			for j in FINE:
				for i in FINE:
					var q := ((y * FINE + j) * w + x * FINE + i) * 4
					if data[q + 3] > 127:
						sum += Vector3(data[q], data[q + 1], data[q + 2])
						a += 1.0
			if a > 0.0:
				sum /= a * 255.0
				small.set_pixel(x, y, Color(sum.x, sum.y, sum.z, a / (FINE * FINE)))
	return small


## Two cards that cross for each cloud, turned any way round, brighter the further out.
func _cards(p: Plant, puffs: Array, foot: Vector3, size: Vector3, layer: int) -> MeshKit:
	var k := MeshKit.new()
	var mid := Vector3.ZERO
	var most := 0.0
	for c in puffs:
		mid += (c.at - foot) * size / puffs.size()
	for c in puffs:
		most = maxf(most, ((c.at - foot) * size - mid).length())
	for q in puffs.size():
		var c: Dictionary = puffs[q]
		var at: Vector3 = (c.at - foot) * size
		var r: float = c.r * 1.05 * p.fill * lerpf(size.y, size.x, 0.6)
		var way := (at - mid).normalized()
		way = (way + Vector3(_rng.randf() - 0.5, _rng.randf() - 0.5, _rng.randf() - 0.5) * 0.7).normalized()
		var side := way.cross(Vector3.UP if absf(way.y) < 0.9 else Vector3.RIGHT).normalized()
		var up := side.cross(way)
		var pic := _rng.randi() % 4
		for card in 2:
			var turn := _rng.randf() * TAU
			var a := side * cos(turn) + up * sin(turn)
			var b := up * cos(turn) - side * sin(turn)
			if card == 1:
				b = a
				a = way
			var from := k.v.size()
			var corner := Vector2(pic % 2, pic / 2) * 0.5
			var flip := _rng.randi() % 2 == 1
			for m in 4:
				var u := [-1.0, 1.0, 1.0, -1.0][m] as float
				var w := [-1.0, -1.0, 1.0, 1.0][m] as float
				var v := at + a * u * r + b * w * r
				k.v.append(v)
				# Lit as if it were part of one round crown.
				k.n.append(((v - mid) / Vector3(1.0, 0.8, 1.0) + Vector3(0, 0.12, 0)).normalized())
				k.uv.append(corner + (Vector2((-u if flip else u) * 0.5 + 0.5, 0.5 - w * 0.5) * 0.98 + Vector2(0.01, 0.01)) * 0.5)
				k.uv2.append(Vector2(layer, 1.0))
				var bright := lerpf(0.62, 1.0, smoothstep(0.25, 1.0, (v - mid).length() / most)) * lerpf(0.8, 1.0, clampf((v.y - mid.y) / most * 0.5 + 0.5, 0.0, 1.0))
				var col := (p.leaf if p.violet == 0.0 else Color.WHITE) * bright
				k.c.append(Color(col.r, col.g, col.b))
			k.idx.append_array(PackedInt32Array([from, from + 2, from + 1, from, from + 3, from + 2]))
	return k


## The boughs of a fir, in rings up the trunk, each longer than the one above: a card folded
## along its rib, whose halves hang down.
func _boughs(p: Plant, layer: int, shape: int) -> MeshKit:
	var k := MeshKit.new()
	var rows := 19
	var turn := 0.0
	for j in rows:
		var t := float(j) / (rows - 1)
		var y := lerpf(0.13 + 0.04 * shape, 0.94, pow(t, 0.92))
		var long := p.wide * lerpf(1.0, 0.13, pow(t, 0.85)) * (0.9 if j == 0 else 1.0)
		var many := 7 if j < 7 else (6 if j < 13 else 5)
		turn += PI / many + 0.35
		for m in many:
			var a := TAU * m / many + turn + _rng.randf_range(-0.2, 0.2)
			var out_ := Vector3(cos(a), 0, sin(a))
			var side := Vector3(-out_.z, 0, out_.x)
			var l := long * _rng.randf_range(0.8, 1.12)
			var rise := lerpf(-0.22, 0.75, pow(t, 1.6)) + _rng.randf_range(-0.1, 0.1) # old ones hang
			var way := (out_ + Vector3(0, rise, 0)).normalized()
			var wide := maxf(l * _rng.randf_range(0.46, 0.58), 0.036)
			var corner := Vector2(m % 2, _rng.randi() % 2) * 0.5
			var from := k.v.size()
			for e in 2:
				for s in 3:
					var off := (s - 1) as float
					var at := Vector3(0, y, 0) + way * l * (e * 1.06 - 0.06) + side * off * wide
					at.y -= absf(off) * wide * 0.45 + (0.12 * l if e == 1 else 0.0)
					k.v.append(at)
					k.n.append((out_ * (0.75 if e == 1 else 0.4) + Vector3(0, 0.55, 0) + side * off * 0.4).normalized())
					k.uv.append(corner + Vector2(0.25 + off * 0.24, 0.49 - e * 0.48))
					k.uv2.append(Vector2(layer, 0.97))
					var c := lerpf(0.5, 1.0, float(e)) * lerpf(0.78, 1.0, t)
					k.c.append(Color(p.leaf.r * c, p.leaf.g * c, p.leaf.b * c))
			for s in 2:
				k.idx.append_array(PackedInt32Array([from + s, from + s + 3, from + s + 1, from + s + 1, from + s + 3, from + s + 4]))
	for m in 2: # its top
		var side := Vector3(1 - m, 0, m)
		var from := k.v.size()
		for c in 4:
			var u := [-1.0, 1.0, 1.0, -1.0][c] as float
			var h := [0.0, 0.0, 1.0, 1.0][c] as float
			k.v.append(side * u * 0.02 + Vector3(0, 0.88 + h * 0.12, 0))
			k.n.append((Vector3.UP + side * u).normalized())
			k.uv.append(Vector2(0.25 + u * 0.1, 0.4 - h * 0.39))
			k.uv2.append(Vector2(layer, 1.0))
			k.c.append(p.leaf)
		k.idx.append_array(PackedInt32Array([from, from + 2, from + 1, from, from + 3, from + 2]))
	return k


func _cones(p: Plant) -> MeshKit:
	var k := MeshKit.new()
	k.column(Transform3D(Basis.IDENTITY, Vector3(0, -0.05, 0)), p.trunk, p.trunk, 0.3, 4, Color.WHITE, false)
	for j in 4:
		k.column(Transform3D(Basis(Vector3.UP, j), Vector3(0, 0.12 + j * 0.2, 0)), p.wide * (0.8 - 0.18 * j), 0.0, 0.3, 6, Color.WHITE, true)
	return k


## What throws the shadow: a simple body inside each cloud, and a stick for the trunk.
func _hull(p: Plant, puffs: Array, foot: Vector3, size: Vector3) -> MeshKit:
	var k := MeshKit.new()
	if p.trunk > 0.0:
		k.column(Transform3D(Basis.IDENTITY, Vector3(0, -0.05, 0)), p.trunk * 1.2, p.trunk * 0.5, 0.6 if puffs.size() > 0 else 0.8, 4, Color.WHITE, false)
	for c in puffs:
		var at: Vector3 = (c.at - foot) * size
		var r: float = c.r * p.fill
		for m in (7 if puffs.size() > 25 and puffs.size() < 60 else 4): # scraps of any shape, with gaps between them
			var way := Vector3(_rng.randfn(), _rng.randfn() + 0.6, _rng.randfn()).normalized()
			var side := way.cross(Vector3(0.3, 0.1, 1.0)).normalized()
			var up := side.cross(way)
			var mid := at + Vector3(_rng.randfn(), _rng.randfn(), _rng.randfn()) * 0.46 * r * size
			var ends := PackedVector3Array()
			for q in 4:
				var a := TAU * q / 4.0 + _rng.randf_range(-0.6, 0.6)
				ends.append(mid + (side * cos(a) + up * sin(a)) * _rng.randf_range(0.14, 0.44) * r * size)
			k.quad(ends[0], ends[1], ends[2], ends[3], Color.WHITE)
	return k


# ------------------------------------------------------------ from further off

func _crossed(k: MeshKit, layer: int, wide: float, mid: Vector3) -> void:
	for side in 2:
		var across := Vector3.RIGHT if side == 0 else Vector3.FORWARD
		var from := k.v.size()
		for m in 4:
			var u := [-1.0, 1.0, 1.0, -1.0][m] as float
			var y := [0.0, 0.0, 1.0, 1.0][m] as float
			k.v.append(across * u * wide + Vector3(0, y, 0))
			k.n.append((across * u * 0.8 + Vector3(0, (y - mid.y) * 1.6 + 0.25, 0)).normalized())
			k.uv.append(Vector2((side + 0.5 + u * 0.495) * 0.5, 1.0 - y))
			k.uv2.append(Vector2(layer, 0.9))
			k.c.append(Color.WHITE)
		k.idx.append_array(PackedInt32Array([from, from + 2, from + 1, from, from + 3, from + 2]))


func _lid(k: MeshKit, layer: int, high: float, wide: float) -> void:
	var from := k.v.size()
	for m in 4:
		var u := [-1.0, 1.0, 1.0, -1.0][m] as float
		var w := [-1.0, -1.0, 1.0, 1.0][m] as float
		k.v.append(Vector3(u * wide, high, w * wide))
		k.n.append(Vector3(u * 0.3, 1.0, w * 0.3).normalized())
		k.uv.append(Vector2(u * 0.248 + 0.25, w * 0.248 + 0.25))
		k.uv2.append(Vector2(layer, 0.93))
		k.c.append(Color.WHITE)
	k.idx.append_array(PackedInt32Array([from, from + 2, from + 1, from, from + 3, from + 2]))


## Two cards that cross with a picture of the whole of it on them, as it is near by, and a lid
## for whoever flies over it.
func _portrait(name: String, arr: Dictionary, lid: float, mid: Vector3) -> MeshKit:
	var near := MeshKit.new()
	_add(near, arr.wood)
	_add(near, arr.cards)
	var wide := 0.0
	for v in near.v:
		wide = maxf(wide, maxf(absf(v.x), absf(v.z)))
	var pictures := Texture2DArray.new()
	pictures.create_from_images(layers)
	var mat := ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = """
shader_type spatial;
render_mode unshaded, cull_disabled;
uniform sampler2DArray pictures : source_color, filter_linear, repeat_enable;
void fragment() {
	vec4 c = texture(pictures, vec3(UV, floor(UV2.x + 0.5)));
	if (c.a < 0.5) discard;
	ALBEDO = c.rgb * COLOR.rgb;
}
"""
	mat.set_shader_parameter("pictures", pictures)
	var mesh := MeshKit.to_mesh(near.arrays(), mat)
	var sheet := Image.create_empty(LAYER, LAYER, false, Image.FORMAT_RGBA8)
	for side in 2:
		var i := await _seen(mesh, Vector2(0.5, 1.0), Vector2i(256, 512), Vector3.UP, Vector3.BACK if side == 0 else Vector3.RIGHT, Vector3(0, 0.5, 0), Vector3(0.25 / wide, 1, 0.25 / wide))
		sheet.blit_rect(i, Rect2i(0, 0, 256, 512), Vector2i(side * 256, 0))
	var k := MeshKit.new()
	_layer("whole " + name, sheet)
	_crossed(k, layer_of["whole " + name], wide, mid)
	if lid > 0.0:
		if _lids % 4 == 0:
			_layer("lids %d" % (_lids / 4), Image.create_empty(LAYER, LAYER, false, Image.FORMAT_RGBA8))
		var on: int = layer_of["lids %d" % (_lids / 4)]
		var i := await _seen(mesh, Vector2.ONE * wide * 2.0, Vector2i(256, 256), Vector3.FORWARD, Vector3.UP, Vector3.ZERO, Vector3.ONE)
		var at := Vector2i(_lids % 2, _lids / 2 % 2)
		_lids += 1
		layers[on].blit_rect(i, Rect2i(0, 0, 256, 256), at * 256)
		var from := k.uv.size()
		_lid(k, on, lid, wide)
		for q in range(from, k.uv.size()):
			k.uv[q] += Vector2(at) * 0.5
	return k


# ------------------------------------------------------------ what there is no model of

## Draws blades and whatever else has colours in its corners, from straight above.
func _drawn(k: MeshKit, size: Vector2, px: Vector2i) -> Image:
	var mat := ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = "shader_type spatial;\nrender_mode unshaded, cull_disabled;\nvoid fragment() { ALBEDO = COLOR.rgb; }"
	return await _seen(MeshKit.to_mesh(k.arrays(), mat), size, px, Vector3.FORWARD, Vector3.UP, Vector3.ZERO, Vector3.ONE)


func _seen(mesh: Mesh, size: Vector2, px: Vector2i, up: Vector3, way: Vector3, mid: Vector3, stretch: Vector3) -> Image:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.scale = stretch
	_view.add_child(node)
	_view.size = px * FINE
	_cam.size = size.y
	_cam.near = 0.01
	_cam.far = 200.0
	_cam.look_at_from_position(mid + way * 90.0, mid, up)
	for n in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	var big := _view.get_texture().get_image()
	node.queue_free()
	await process_frame
	return _shrink(big, px)


## A narrow leaf, folded along its middle: one half of it catches more light.
func _blade(k: MeshKit, a: Vector3, b: Vector3, wide: float, sag: Vector3, col: Color, tip: Color) -> void:
	var last := PackedVector3Array()
	var way := (b - a).normalized()
	var side := way.cross(Vector3.UP).normalized()
	for m in 6:
		var t := m / 5.0
		var at := a.lerp(b, t) + sag * t * t
		var w := wide * sin(PI * pow(lerpf(0.12, 1.0, t), 0.6)) * (1.0 if t < 0.95 else 0.0)
		var c := col.lerp(tip, t * t)
		if m > 0:
			for s: float in [-1.0, 1.0]:
				var d := c * (1.1 if s > 0.0 else 0.8)
				d.a = 1.0
				k.quad(last[0], at, at + side * w * s, last[1 if s < 0.0 else 2], d)
		last = PackedVector3Array([at, at - side * w, at + side * w])


## Feathers and fans of palms: green, older, and dry.
func _fronds() -> Vector2i:
	var feathers := Image.create_empty(LAYER, LAYER, false, Image.FORMAT_RGBA8)
	var fans := Image.create_empty(LAYER, LAYER, false, Image.FORMAT_RGBA8)
	for q in 4:
		var green: Color = [Color(0.36, 0.45, 0.2), Color(0.42, 0.5, 0.23), Color(0.5, 0.52, 0.24), Color(0.6, 0.48, 0.3)][q]
		var tip: Color = [Color(0.45, 0.52, 0.25), Color(0.52, 0.56, 0.27), Color(0.68, 0.6, 0.3), Color(0.68, 0.56, 0.38)][q]
		var k := MeshKit.new()
		var rib := Color(0.55, 0.55, 0.32) if q < 3 else Color(0.55, 0.42, 0.27)
		for m in 62: # from its foot, at the lower edge, to its tip
			var t := (m + 0.5) / 62.0
			var long := 0.47 * sin(PI * pow(lerpf(0.1, 0.985, t), 0.75)) + 0.03
			for s: float in [-1.0, 1.0]:
				var shade := _rng.randf_range(0.7, 1.12)
				var lean := lerpf(0.35, 1.5, t) + _rng.randf_range(-0.12, 0.12)
				var at := Vector3(0, _rng.randf() * 0.02, 1.96 - t * 3.8)
				var to := at + Vector3(s, 0, -lean).normalized() * long * _rng.randf_range(0.86, 1.04) * 1.12
				to.x = clampf(to.x, -0.49, 0.49)
				_blade(k, at, to, 0.021, Vector3(0, 0, _rng.randf_range(0.0, 0.1)), green * shade, tip * shade)
		k.quad(Vector3(-0.022, 0.05, 2.0), Vector3(0.022, 0.05, 2.0), Vector3(0.004, 0.05, -1.7), Vector3(-0.004, 0.05, -1.7), rib)
		feathers.blit_rect(await _drawn(k, Vector2(1.0, 4.0), Vector2i(128, 512)), Rect2i(0, 0, 128, 512), Vector2i(q * 128, 0))
		k = MeshKit.new()
		k.quad(Vector3(-0.02, 0.05, 1.0), Vector3(0.02, 0.05, 1.0), Vector3(0.016, 0.05, 0.2), Vector3(-0.016, 0.05, 0.2), rib)
		var heart := Vector3(0, 0, 0.2)
		for m in 44:
			var a := lerpf(-2.35, 2.35, (m + 0.5) / 44.0)
			var long := lerpf(1.1, 0.72, pow(absf(a) / 2.35, 1.5)) * _rng.randf_range(0.93, 1.03)
			var shade := (1.1 if m % 2 == 0 else 0.78) * _rng.randf_range(0.92, 1.06)
			var way := Vector3(sin(a), 0, -cos(a))
			_blade(k, heart, heart + way * long, 0.045, Vector3(0, 0, 0.05), green * shade, tip * shade)
			for s: float in [-0.03, 0.03]: # further in they are one leaf
				_blade(k, heart, heart + way.rotated(Vector3.UP, s) * long * 0.66, 0.05, Vector3.ZERO, green * shade * 0.92, green * shade)
		fans.blit_rect(await _drawn(k, Vector2(2.0, 2.0), Vector2i(256, 256)), Rect2i(0, 0, 256, 256), Vector2i(q % 2, q / 2) * 256)
	_layer("palm feathers", feathers)
	_layer("palm fans", fans)
	return Vector2i(layer_of["palm feathers"], layer_of["palm fans"])


## The trunk of a palm: rings where leaves once grew, and fibres.
func _palm_bark() -> int:
	var i := Image.create_empty(LAYER, LAYER, false, Image.FORMAT_RGBA8)
	var n := FastNoiseLite.new()
	n.seed = 5
	n.frequency = 0.02
	for y in LAYER:
		for x in LAYER:
			var a := x * TAU / LAYER
			var wave := n.get_noise_2d(cos(a) * 60.0, sin(a) * 60.0) * 14.0
			var ring := fposmod(y + wave, 64.0) / 64.0 # 8 on one picture, so that it goes on above
			var fibre := n.get_noise_3d(cos(a) * 900.0, sin(a) * 900.0, sin(y * TAU / LAYER) * 40.0)
			var blot := n.get_noise_3d(cos(a) * 120.0, sin(a) * 120.0 + 300.0, sin(y * TAU / LAYER) * 80.0)
			var c := 0.92 + fibre * 0.3 + blot * 0.35 - 0.36 * exp(-ring * 16.0) + 0.1 * exp(-(1.0 - ring) * 9.0)
			i.set_pixel(x, y, Color(0.52 * c, 0.46 * c, 0.38 * c, 1.0))
	_layer("palm bark", i)
	return layer_of["palm bark"]


func _palms() -> void:
	_rng.seed = 77
	var pics := await _fronds()
	var bark := _palm_bark()
	for shape in 2:
		var arr := {puffs = 0}
		var wood := MeshKit.new()
		var bend := 0.05 if shape == 0 else -0.035
		var tall := 0.86 if shape == 0 else 0.9
		var thick := 0.021 if shape == 0 else 0.016
		var sides := 7
		var rows := 6
		for j in rows + 1:
			var t := float(j) / rows
			var r := thick * (1.45 if j == 0 else lerpf(1.08, 0.72, t))
			for m in sides + 1:
				var a := TAU * m / sides
				wood.v.append(Vector3(bend * t * t + cos(a) * r, tall * t - (0.04 if j == 0 else 0.0), sin(a) * r))
				wood.n.append(Vector3(cos(a), 0.0, sin(a)))
				wood.uv.append(Vector2(float(m) / sides, -t * tall * 5.0))
				wood.uv2.append(Vector2(bark, 0.8))
				var c := lerpf(1.0, 0.82, t) * (0.75 if j == 0 else 1.0)
				wood.c.append(Color(c, c, c))
			if j > 0:
				for m in sides:
					var q := (j - 1) * (sides + 1) + m
					var up := q + sides + 1
					wood.idx.append_array(PackedInt32Array([q, q + 1, up, q + 1, up + 1, up]))
		arr.wood = wood
		var heart := Vector3(bend, tall, 0)
		var cards := MeshKit.new()
		if shape == 0:
			for m in 24:
				var t := m / 23.0 # from the youngest, upright, to the oldest
				var a := m * 2.39996
				_feather(cards, heart, a, lerpf(1.15, -0.55, pow(t, 0.8)) + _rng.randf_range(-0.1, 0.1), lerpf(0.3, 0.37, sin(PI * t)), (3 if m > 21 else (2 if m > 17 else m % 2)), pics.x, lerpf(1.08, 0.72, t))
		else:
			for m in 30:
				var t := m / 29.0
				_fan(cards, heart, m * 2.39996, lerpf(1.2, -0.5, pow(t, 0.8)) + _rng.randf_range(-0.12, 0.12), 0.07, 0.085, (2 if m > 24 else m % 2), pics.y, lerpf(1.08, 0.74, t))
			for m in 12: # dry ones hang down along the trunk
				_fan(cards, heart - Vector3(0, 0.02 + 0.045 * (m % 3), 0), m * 2.39996, -1.2 - 0.05 * (m % 3), 0.035, 0.07, 3, pics.y, 0.85 - 0.1 * (m % 3))
		arr.cards = cards
		var hull := MeshKit.new()
		hull.column(Transform3D(Basis.IDENTITY, Vector3(0, -0.05, 0)), thick * 1.2, thick, 0.9, 4, Color.WHITE, false)
		for v in hull.v.size():
			hull.v[v].x += bend * pow(maxf(hull.v[v].y, 0.0) / tall, 2.0)
		var reach := 0.26 if shape == 0 else 0.12
		var many := 17 if shape == 0 else 15
		for m in many: # slim leaves with room between them
			var a := TAU * m / many + _rng.randf_range(-0.1, 0.1)
			var out_ := Vector3(cos(a), 0, sin(a))
			var side := Vector3(-out_.z, 0, out_.x)
			var end := heart + out_ * reach * _rng.randf_range(0.8, 1.05) + Vector3(0, [-0.1, 0.03, 0.09][m % 3], 0)
			var mid := heart.lerp(end, 0.5) + Vector3(0, 0.05, 0)
			var w := 0.017 if shape == 0 else 0.02
			hull.quad(heart, mid + side * w, end, mid - side * w, Color.WHITE)
		arr.hull = hull
		arr.whole = await _portrait("palm%d" % shape, arr, 0.86, Vector3(0, 0.8, 0))
		out["palm%d" % shape] = arr
		print("palm%d: wood %d, cards %d, hull %d triangles" % [shape, wood.idx.size() / 3, cards.idx.size() / 3, hull.idx.size() / 3])


## One long leaf: up and out, and down again under its own weight.
func _feather(k: MeshKit, at: Vector3, a: float, rise: float, long: float, pic: int, layer: int, bright: float) -> void:
	var out_ := Vector3(cos(a), 0, sin(a))
	var side := Vector3(-out_.z, 0, out_.x)
	var p := at
	var up := rise
	const PARTS := 4
	for m in PARTS + 1:
		var t := float(m) / PARTS
		var droop := lerpf(0.022, 0.05, t) # its halves hang from the rib
		var w := long * 0.155
		for s in 3:
			var off := (s - 1) as float
			k.v.append(p + side * off * w - Vector3(0, absf(off) * droop * (0.6 if rise > 0.7 else 1.0), 0))
			k.n.append((Vector3.UP * 0.8 + out_ * 0.35 + side * off * 0.45).normalized())
			k.uv.append(Vector2((pic + 0.5 + off * 0.48) * 0.25, 1.0 - t * 0.99))
			k.uv2.append(Vector2(layer, 0.97))
			var c := bright * lerpf(0.72, 1.05, t)
			k.c.append(Color(c, c, c))
		if m > 0:
			var q := k.v.size() - 6
			for s in 2:
				k.idx.append_array(PackedInt32Array([q + s, q + s + 3, q + s + 1, q + s + 1, q + s + 3, q + s + 4]))
		p += (out_ * cos(up) + Vector3(0, sin(up), 0)) * long / PARTS
		up -= 0.42 + 0.12 * m


func _fan(k: MeshKit, at: Vector3, a: float, rise: float, stalk: float, r: float, pic: int, layer: int, bright: float) -> void:
	var out_ := Vector3(cos(a), 0, sin(a))
	var way := (out_ * cos(rise) + Vector3(0, sin(rise), 0)).normalized()
	var side := Vector3(-out_.z, 0, out_.x)
	var flat := side.cross(way).normalized() # hangs a little at its end
	if flat.y < 0.0:
		flat = -flat
	var long := stalk + r * 1.5
	var corner := Vector2(pic % 2, pic / 2) * 0.5
	var from := k.v.size()
	for m in 3:
		var t := m * 0.5
		var p := at + way * long * t - Vector3(0, 0.03 * t * t, 0)
		for s in 3:
			var off := (s - 1) as float
			k.v.append(p + side * off * r * 1.15 - flat * absf(off) * r * 0.22)
			k.n.append((Vector3.UP * 0.6 + way * 0.5 + side * off * 0.35).normalized())
			k.uv.append(corner + Vector2(0.25 + off * 0.24, 0.49 - t * 0.48))
			k.uv2.append(Vector2(layer, 0.97))
			var c := bright * lerpf(0.75, 1.04, t)
			k.c.append(Color(c, c, c))
	for m in 2:
		for s in 2:
			var q := from + m * 3 + s
			k.idx.append_array(PackedInt32Array([q, q + 3, q + 1, q + 1, q + 3, q + 4]))


## Tufts that stand upright and close together, round a dark body.
func _cypress() -> void:
	_rng.seed = 31
	var tufts := Image.create_empty(LAYER, LAYER, false, Image.FORMAT_RGBA8)
	for q in 2:
		var k := MeshKit.new()
		for m in 5200:
			var y := _rng.randf()
			var wide := 0.4 * pow(sin(PI * pow(lerpf(0.1, 0.96, y), 0.75)), 0.8)
			var x := (_rng.randf() + _rng.randf() - 1.0) * wide
			var deep := _rng.randf()
			var at := Vector3(x, deep * 0.2, 0.98 - y * 1.8)
			var way := Vector3(x * 1.7 + _rng.randf_range(-0.25, 0.25), 0, -1.0).normalized()
			var c := Color(0.2, 0.27, 0.13).lerp(Color(0.36, 0.44, 0.22), deep * deep) * _rng.randf_range(0.75, 1.15)
			_blade(k, at, at + way * _rng.randf_range(0.05, 0.13), 0.008, Vector3.ZERO, c, c * 1.25)
		tufts.blit_rect(await _drawn(k, Vector2(1.0, 2.0), Vector2i(256, 512)), Rect2i(0, 0, 256, 512), Vector2i(q * 256, 0))
	_layer("cypress", tufts)
	var layer: int = layer_of["cypress"]
	for shape in 2:
		var cards := MeshKit.new()
		var rows := 5
		for j in rows:
			var y := 0.03 + 0.72 * j / (rows - 1)
			var n := 7 if j < 3 else (5 if j == 3 else 3)
			for m in n:
				var a := TAU * (m + 0.5 * (j % 2)) / n + shape
				var out_ := Vector3(cos(a), 0, sin(a))
				var side := Vector3(-out_.z, 0, out_.x)
				var r: float = [0.062, 0.072, 0.066, 0.046, 0.012][j]
				var high: float = [0.34, 0.34, 0.33, 0.3, 0.27][j]
				var w := high * 0.3
				var from := cards.v.size()
				for c in 4:
					var u := [-1.0, 1.0, 1.0, -1.0][c] as float
					var t := [0.0, 0.0, 1.0, 1.0][c] as float
					cards.v.append(out_ * r * (1.12 if t == 0.0 else 0.55) + side * u * w + Vector3(0, y + high * t, 0))
					cards.n.append((out_ + side * u * 0.7 + Vector3(0, 0.15, 0)).normalized())
					cards.uv.append(Vector2((m % 2 + 0.5 + u * 0.48) * 0.5, 0.995 - t * 0.99))
					cards.uv2.append(Vector2(layer, 0.97))
					var b := lerpf(0.72, 1.06, clampf(y + high * t, 0.0, 1.0))
					cards.c.append(Color(b, b, b))
				cards.idx.append_array(PackedInt32Array([from, from + 2, from + 1, from, from + 3, from + 2]))
		var hull := MeshKit.new()
		var wood := MeshKit.new()
		for k: MeshKit in [hull, wood]: # what one sees between the tufts, and what throws the shadow
			var shape_: Array[float] = [-0.02, 0.02, 0.05, 0.05, 0.3, 0.068, 0.6, 0.045, 0.84, 0.003]
			for j in 4:
				for m in 6:
					var p := PackedVector3Array()
					for c: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]:
						var a := TAU * (m + c.x) / 6.0
						p.append(Vector3(cos(a) * shape_[(j + c.y) * 2 + 1], shape_[(j + c.y) * 2], -sin(a) * shape_[(j + c.y) * 2 + 1]))
					var from := k.v.size()
					k.quad(p[0], p[1], p[2], p[3], Color(0.42, 0.42, 0.42))
					for c in 4:
						k.uv[from + c] = Vector2(0.25 + 0.05 * (c % 2), 0.55 - 0.1 * (c / 2)) # in the thick of a tuft
						k.uv2[from + c] = Vector2(layer, 0.8)
		var arr := {wood = wood, cards = cards, hull = hull, whole = MeshKit.new(), puffs = 0}
		if shape == 0:
			arr.whole = await _portrait("cypress0", arr, 0.0, Vector3(0, 0.4, 0))
		out["cypress%d" % shape] = arr
		print("cypress%d: wood %d, cards %d, hull %d triangles" % [shape, wood.idx.size() / 3, cards.idx.size() / 3, hull.idx.size() / 3])


## Sandstone, half in the ground.
func _boulders() -> void:
	var i := Image.load_from_file(folder + "/rock.jpg")
	i.convert(Image.FORMAT_RGBA8)
	i.resize(LAYER, LAYER, Image.INTERPOLATE_LANCZOS)
	_layer("rock", i)
	var none := MeshKit.new()
	for shape in 2:
		var k := _boulder(shape, 170)
		out["boulder%d" % shape] = {wood = k, cards = none, hull = k, whole = _lump(k) if shape == 0 else none, puffs = 0}
		print("boulder%d: %d triangles" % [shape, k.idx.size() / 3])


## The same with a few corners for further off, each as far out as the rock is that way.
func _lump(of: MeshKit) -> MeshKit:
	var k := MeshKit.new()
	var ways: Array[PackedVector3Array] = []
	for j in 3:
		var row := PackedVector3Array()
		for m in 6:
			var a := TAU * (m + 0.5 * j) / 6.0
			var up: float = [-0.1, 0.35, 0.8][j]
			row.append(Vector3(cos(a), up, -sin(a)).normalized())
		ways.append(row)
	ways.append(PackedVector3Array([Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP]))
	for row in ways:
		for m in 6:
			var out_ := 0.0
			var way := row[m]
			for v in of.v:
				if v.normalized().dot(way) > 0.93:
					out_ = maxf(out_, v.dot(way))
			row[m] = way * out_ - Vector3(0, 0.4 if way.y < 0.0 else 0.0, 0)
	for j in 3:
		for m in 6:
			var a := ways[j][m]
			var b := ways[j][(m + 1) % 6]
			var c := ways[j + 1][m]
			var d := ways[j + 1][(m + 1) % 6]
			for t: Array in ([[a, b, c], [b, d, c]] if j < 2 else [[a, b, c]]):
				var from := k.v.size()
				k.tri(t[0], t[1], t[2], Color.WHITE)
				for q in range(from, k.v.size()):
					k.n[q] = k.v[q].normalized()
					k.uv[q] = Vector2(atan2(k.v[q].z, k.v[q].x), -k.v[q].y) * 0.5
					k.uv2[q] = Vector2(layer_of["rock"], 0.0)
					var l := lerpf(0.72, 1.0, smoothstep(-0.05, 0.5, k.v[q].y))
					k.c[q] = Color(l, l * 0.92, l * 0.8)
	return k


func _boulder(shape: int, most: int) -> MeshKit:
	var p := Plant.new({from = ["namaqualand_boulder_04", "boulder_01"][shape]})
	var parts := _parts(p)
	var a: Array = parts.values()[0].arrays
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var box := AABB(v[0], Vector3.ZERO)
	for q in v:
		box = box.expand(q)
	var small := _simpler(v, a[Mesh.ARRAY_INDEX], most, Vector3.ZERO, box.size.y, 0.0)
	var size := Vector3(1.75 / box.size.x, 1.12 / box.size.y, 1.75 / box.size.z)
	var foot := box.get_center() - Vector3(0, box.size.y * 0.42, 0)
	var k := MeshKit.new()
	for t in range(0, small[2].size(), 3):
		var c: Array[Vector3] = []
		for q in 3:
			var one: Vector3 = (small[0][small[2][t + q]] - foot) * size
			c.append(one if one.y > 0.12 else one - Vector3(0, 0.5, 0)) # deep enough for a slope
		var n := (c[2] - c[0]).cross(c[1] - c[0]).abs()
		for q in 3:
			k.idx.append(k.v.size())
			k.v.append(c[q])
			k.n.append((small[1][small[2][t + q]] / size).normalized())
			k.uv.append((Vector2(c[q].z, -c[q].y) if n.x > n.y and n.x > n.z else (Vector2(c[q].x, c[q].z) if n.y > n.z else Vector2(c[q].x, -c[q].y))) * 0.7)
			k.uv2.append(Vector2(layer_of["rock"], 0.0))
			var d := lerpf(0.72, 1.08, smoothstep(-0.05, 0.5, c[q].y))
			k.c.append(Color(minf(d, 1.0), minf(d * 0.92, 1.0), minf(d * 0.8, 1.0)))
	return k


## Leaves without a gap between them, that go on and on: for hedges and bushes. Only how light
## they are, half on average, for these have colours of their own.
func _fill() -> void:
	var p := Plant.new({from = "searsia_lucida", part = "searsia_lucida_a_LOD0"})
	var parts := _parts(p)
	var sheet := Image.create_empty(LAYER, LAYER, false, Image.FORMAT_RGBA8)
	sheet.fill(Color(0.1, 0.13, 0.06))
	var all := PackedVector3Array()
	for m: String in parts:
		if _is_leaf(m):
			all = parts[m].arrays[Mesh.ARRAY_VERTEX]
	_rng.seed = 3
	var puffs := _clouds(all, 12)
	for turn in 90: # one over the other, darker below, round the edges of the picture
		var c: Dictionary = puffs[turn % puffs.size()]
		var i := await _picture(p, parts, c.at, Vector3(_rng.randf() - 0.5, 0.6, _rng.randf() - 0.5).normalized(), Vector3.UP, Vector2.ONE * c.r * 2.1, c.r, Vector2i(256, 256))
		var dark := lerpf(0.4, 1.0, turn / 89.0)
		var at := Vector2i(_rng.randi() % LAYER, _rng.randi() % LAYER)
		for y in 256:
			for x in 256:
				var d := i.get_pixel(x, y)
				if d.a > 0.5:
					sheet.set_pixel((at.x + x) % LAYER, (at.y + y) % LAYER, Color(d.r * dark, d.g * dark, d.b * dark))
	var sum := 0.0
	for y in LAYER:
		for x in LAYER:
			sum += sheet.get_pixel(x, y).get_luminance()
	sum /= LAYER * LAYER
	for y in LAYER:
		for x in LAYER:
			var l := minf(sheet.get_pixel(x, y).get_luminance() / sum * 0.5, 1.0)
			sheet.set_pixel(x, y, Color(l, l, l))
	sheet.generate_mipmaps()
	leafage = sheet


# ------------------------------------------------------------ pictures

func _layer(key: String, i: Image) -> void:
	layer_of[key] = layers.size()
	layers.append(i)


## Gives what cannot be seen the colour of what is next to it, or else everything would have a
## dark rim from afar.
static func _spread(i: Image) -> Image:
	var w := i.get_width()
	var small: Array[Image] = [i]
	while small[-1].get_width() > 1:
		var from: Image = small[-1]
		var n := from.get_width() / 2
		var to := Image.create_empty(n, n, false, Image.FORMAT_RGBAF if false else Image.FORMAT_RGBA8)
		for y in n:
			for x in n:
				var sum := Vector3.ZERO
				var a := 0.0
				for q in 4:
					var c := from.get_pixel(x * 2 + q % 2, y * 2 + q / 2)
					sum += Vector3(c.r, c.g, c.b) * c.a
					a += c.a
				if a > 0.0:
					sum /= a
				to.set_pixel(x, y, Color(sum.x, sum.y, sum.z, minf(a, 1.0)))
		small.append(to)
	for l in range(small.size() - 2, -1, -1):
		var to := small[l]
		var from := small[l + 1]
		for y in to.get_height():
			for x in to.get_width():
				var c := to.get_pixel(x, y)
				if c.a < 0.99:
					var d := from.get_pixel(x / 2, y / 2)
					var m := c.lerp(d, 1.0 - c.a)
					to.set_pixel(x, y, Color(m.r, m.g, m.b, c.a if l == 0 else 1.0))
	return small[0]


## Its smaller versions, in each of which as much can be seen as in the first: leaves would
## thin out with distance otherwise.
static func _smaller(i: Image) -> Array[Image]:
	var out_: Array[Image] = [i]
	var data := i.get_data()
	var seen := 0
	for q in range(3, data.size(), 4):
		seen += int(data[q] > 127)
	var share := seen / float(data.size() / 4)
	while out_[-1].get_width() > 4:
		var from: Image = out_[-1]
		var n := from.get_width() / 2
		var to: Image = from.duplicate()
		to.resize(n, n, Image.INTERPOLATE_BILINEAR)
		out_.append(to)
	for l in range(1, out_.size()):
		if share > 0.98 or share < 0.01:
			break
		var bytes := out_[l].get_data()
		var all := PackedByteArray()
		for q in range(3, bytes.size(), 4):
			all.append(bytes[q])
		all.sort()
		var at: int = all[clampi(int(all.size() * (1.0 - share)), 0, all.size() - 1)]
		var by := 128.0 / maxf(at, 12.0)
		for q in range(3, bytes.size(), 4):
			bytes[q] = clampi(int(bytes[q] * by), 0, 255)
		out_[l] = Image.create_from_data(out_[l].get_width(), out_[l].get_height(), false, Image.FORMAT_RGBA8, bytes)
	return out_


func _save() -> void:
	var dir := OS.get_environment("DIR")
	if dir != "":
		DirAccess.make_dir_recursive_absolute(dir)
	_tell_colours()
	var all := []
	for key: String in layer_of:
		var i := layers[layer_of[key]]
		if dir != "":
			i.save_png("%s/%02d %s.png" % [dir, layer_of[key], key])
		var bytes := PackedByteArray()
		for m in _smaller(_spread(i)):
			m.compress_from_channels(Image.COMPRESS_S3TC, Image.USED_CHANNELS_RGBA)
			if m.get_format() != Image.FORMAT_DXT5: # all layers have to be alike
				push_error("%s is %d" % [key, m.get_format()])
			bytes.append_array(m.get_data())
		for m in 2: # that of 2 pixels and that of one take a whole block as well
			bytes.append_array(bytes.slice(bytes.size() - 16))
		all.append(bytes)
	var meshes := {}
	for name: String in out:
		var arr: Dictionary = out[name]
		var near := MeshKit.new()
		for k: MeshKit in [arr.wood, arr.cards]:
			_add(near, k)
		meshes[name] = {near = _lean(near), hull = _lean(arr.hull, true)}
		if not arr.whole.is_empty():
			meshes[name].far = _lean(arr.whole)
	if dir != "":
		leafage.save_png(dir + "/leaves.png")
	leafage.compress_from_channels(Image.COMPRESS_S3TC, Image.USED_CHANNELS_R)
	if leafage.get_format() != Image.FORMAT_RGTC_R:
		push_error("The leaves are %d" % leafage.get_format())
	var raw := var_to_bytes({leaves = leafage.get_data(), size = LAYER, layers = all, names = layer_of, meshes = meshes})
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://client/models"))
	var f := FileAccess.open(OUT, FileAccess.WRITE)
	f.store_32(raw.size())
	f.store_buffer(raw.compress(FileAccess.COMPRESSION_ZSTD))
	f.close()
	print("%d layers, %.1f MB, %.1f MB packed" % [all.size(), raw.size() / 1e6, FileAccess.get_file_as_bytes(OUT).size() / 1e6])


## What colour each of them is on the whole, for TreeKit.LEAF, by which the horizon is painted.
func _tell_colours() -> void:
	for name: String in out:
		var k: MeshKit = out[name].whole
		if k.is_empty() or not layer_of.has("whole " + name):
			continue
		var i := layers[layer_of["whole " + name]]
		var sum := Color(0, 0, 0)
		var n := 0
		for y in range(0, LAYER, 3):
			for x in range(0, LAYER, 3):
				var c := i.get_pixel(x, y)
				if c.a > 0.5:
					sum += c
					n += 1
		print("%s looks %s" % [name, Color(sum.r / n, sum.g / n, sum.b / n).to_html(false)])


static func _add(to: MeshKit, k: MeshKit) -> void:
	var from := to.v.size()
	to.v.append_array(k.v)
	to.n.append_array(k.n)
	to.c.append_array(k.c)
	to.uv.append_array(k.uv)
	to.uv2.append_array(k.uv2)
	for q in k.idx:
		to.idx.append(q + from)


## A mesh as the game wants it. A hull has only places.
static func _lean(k: MeshKit, bare := false) -> Dictionary:
	return {v = k.v, idx = k.idx} if bare else {v = k.v, n = k.n, c = k.c, uv = k.uv, uv2 = k.uv2, idx = k.idx}
