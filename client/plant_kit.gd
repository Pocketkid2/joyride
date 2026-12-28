class_name PlantKit
extends RefCounted
## Trees, bushes and rocks with pictures of real ones on them, made by tools/models/plants.gd
## out of models from Poly Haven. Whoever turned "Real trees" off, or never had them on, sees
## the ones TreeKit builds. All of them share one material, and so they cost little more.
##
## One near by has a trunk and limbs of a few hundred triangles and its leaves on cards. What
## throws its shadow is not that but its shade: solid scraps inside the crown, which look
## the same on the ground and need no picture. Further off it is two cards that cross.

const FILE := "res://client/models/plants.bin"
## By kind, see Island. Each has two shapes near by, or the one twice.
const NAMES: Array[String] = ["broad", "palm", "pine", "cypress", "oak", "blossom", "bush", "dead", "gum", "boulder"]

static var _meshes := {} ## name -> what the file says
static var _pictures: Texture2DArray
static var _leaves: ImageTexture ## leaves without a gap, only how light they are: half on average
static var _layers := {} ## what a picture shows -> its number
static var _near: Array[ArrayMesh] = []
static var _shade: Array[ArrayMesh] = []
static var _mid: Array[ArrayMesh] = []


static func forget() -> void:
	_meshes.clear()
	_pictures = null
	_leaves = null
	_layers.clear()
	_near.clear()
	_shade.clear()
	_mid.clear()


static func near(kind: int, shape: int) -> ArrayMesh:
	_fill()
	return _near[kind * 2 + shape]


static func shade(kind: int, shape: int) -> ArrayMesh:
	_fill()
	return _shade[kind * 2 + shape]


static func mid(kind: int, shape: int) -> ArrayMesh:
	_fill()
	return _mid[kind * 2 + shape]


## The number of a picture of leaves, for others that have some.
static func layer(called: String) -> int:
	read()
	return _layers[called]


## Gives everything green real leaves, or takes them away again.
static func dress() -> void:
	var on := Settings.real_trees
	if on:
		read()
		for shader: String in ["tree", "brush"]:
			Looks.material(shader).set_shader_parameter("pictures", _pictures)
	for shader: String in ["brush", "prop", "building"]:
		Looks.material(shader).set_shader_parameter("real_leaves", 1.0 if on else 0.0)
		if on:
			Looks.material(shader).set_shader_parameter("leaf_picture", _leaves)


## What is in the file: name -> {near, hull, far}, each with its places, corners and so on.
static func read() -> Dictionary:
	if _meshes.is_empty():
		var f := FileAccess.open(FILE, FileAccess.READ)
		var size := f.get_32()
		var all: Dictionary = bytes_to_var(f.get_buffer(f.get_length() - 4).decompress(size, FileAccess.COMPRESSION_ZSTD))
		_meshes = all.meshes
		_layers = all.names
		_leaves = ImageTexture.create_from_image(Image.create_from_data(all.size, all.size, true, Image.FORMAT_RGTC_R, all.leaves))
		var layers: Array[Image] = []
		for bytes: PackedByteArray in all.layers:
			layers.append(Image.create_from_data(all.size, all.size, true, Image.FORMAT_DXT5, bytes))
		_pictures = Texture2DArray.new()
		_pictures.create_from_images(layers)
	return _meshes


static func _fill() -> void:
	if not _near.is_empty():
		return
	read()
	Looks.material("tree").set_shader_parameter("pictures", _pictures)
	for kind in NAMES.size():
		for shape in 2:
			var m: Dictionary = _meshes.get("%s%d" % [NAMES[kind], shape], {})
			if m.is_empty():
				_near.append(_near[-1])
				_shade.append(_shade[-1])
				_mid.append(_mid[-1])
				continue
			_near.append(_mesh(m.near))
			_mid.append(_mesh(m.far) if m.has("far") else _mid[-1])
			_shade.append(_hull(m.hull, 0.32 if kind == Island.T_BUSH else (0.0 if kind == Island.T_BOULDER else 1.0)))


static func _mesh(m: Dictionary) -> ArrayMesh:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = m.v
	a[Mesh.ARRAY_NORMAL] = m.n
	a[Mesh.ARRAY_COLOR] = m.c
	a[Mesh.ARRAY_TEX_UV] = m.uv
	a[Mesh.ARRAY_TEX_UV2] = m.uv2
	a[Mesh.ARRAY_INDEX] = m.idx
	return MeshKit.to_mesh(a, Looks.material("tree"))


static func _hull(m: Dictionary, sway: float) -> ArrayMesh:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = m.v
	var uv := PackedVector2Array()
	uv.resize(m.v.size())
	uv.fill(Vector2(0, sway))
	a[Mesh.ARRAY_TEX_UV] = uv
	a[Mesh.ARRAY_INDEX] = m.idx
	return MeshKit.to_mesh(a, Looks.material("shade"))
