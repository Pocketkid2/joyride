class_name Looks
extends RefCounted
## Materials, and the meshes of people and small things, each built once. Cars are in
## CarKit, trees in TreeKit, houses in HouseKit.

enum { SKIN, COAT, LEGS, HAIR, OTHER }

const SKINS: Array[Color] = [Color("f1c9a5"), Color("d9a47c"), Color("b5784f"), Color("8a5636"), Color("5b3823"), Color("e6b790")]
const COATS: Array[Color] = [Color("c9a227"), Color("34506b"), Color("7a3b36"), Color("4a5b4c"), Color("8f8b80"), Color("2b2f33"), Color("a4654a"), Color("5f7f86"), Color("d0c7b4"), Color("6b4a63")]
const TROUSERS: Array[Color] = [Color("2a3140"), Color("4b4438"), Color("23282a"), Color("5d6266"), Color("38483f")]
const HAIRS: Array[Color] = [Color("1d1714"), Color("4b2f1f"), Color("8a6236"), Color("b7a68c"), Color("6d6a66"), Color("7d3420")]

const UNIFORM := Color("1d5a63")

static var _person: ArrayMesh
static var _lamps: Array[ArrayMesh] = []
static var _crate: ArrayMesh
static var _mats := {}


static func material(shader: String) -> ShaderMaterial:
	if not _mats.has(shader):
		var m := ShaderMaterial.new()
		m.shader = load("res://client/shaders/%s.gdshader" % shader)
		_mats[shader] = m
	return _mats[shader]


## So that the last picture is gone before the engine is.
static func forget() -> void:
	CarKit.forget()
	TreeKit.forget()
	BrushKit.forget()
	WorldView.forget()
	_mats.clear()
	_person = null
	_lamps.clear()
	_crate = null


# ------------------------------------------------------------ people

static func person() -> ArrayMesh:
	if _person == null:
		var k := MeshKit.new()
		var a := Color(1, 1, 1, 1)
		var shade := Color(1, 1, 1, 0.3)
		var part := func(limb: int, lower: int, stuff: int) -> void:
			k.tag1 = Vector2(limb, lower)
			k.tag = Vector2(stuff, 0)
		var pillar := func(x: float, y0: float, y1: float, r0: Vector2, r1: Vector2, z := 0.0, col := a) -> void:
			# Eight-sided, wider than deep.
			var ring := func(y: float, r: Vector2) -> Array:
				var out := []
				for m in 8:
					var t := TAU * (m + 0.5) / 8.0
					out.append(Vector3(x + cos(t) * r.x, y, z - sin(t) * r.y))
				return out
			var lo: Array = ring.call(y0, r0)
			var hi: Array = ring.call(y1, r1)
			for m in 8:
				k.quad(lo[m], lo[(m + 1) % 8], hi[(m + 1) % 8], hi[m], col)
				k.tri(Vector3(x, y1, z), hi[m], hi[(m + 1) % 8], col)
				k.tri(Vector3(x, y0, z), lo[(m + 1) % 8], lo[m], col)
		part.call(0, 0, COAT)
		pillar.call(0.0, 0.86, 1.18, Vector2(0.2, 0.135), Vector2(0.19, 0.125))
		pillar.call(0.0, 1.18, 1.41, Vector2(0.19, 0.125), Vector2(0.22, 0.135))
		pillar.call(0.0, 1.41, 1.5, Vector2(0.22, 0.135), Vector2(0.1, 0.095))
		pillar.call(0.0, 1.46, 1.53, Vector2(0.105, 0.105), Vector2(0.095, 0.1), 0.0, shade)
		part.call(1, 0, SKIN)
		pillar.call(0.0, 1.49, 1.57, Vector2(0.055, 0.06), Vector2(0.06, 0.065))
		pillar.call(0.0, 1.55, 1.63, Vector2(0.07, 0.085), Vector2(0.095, 0.11), -0.01)
		pillar.call(0.0, 1.63, 1.74, Vector2(0.095, 0.11), Vector2(0.088, 0.1), -0.01)
		k.at_box(Vector3(0, 1.635, -0.125), Vector3(0.014, 0.022, 0.02), shade)
		part.call(1, 0, HAIR)
		pillar.call(0.0, 1.71, 1.8, Vector2(0.102, 0.115), Vector2(0.06, 0.07), 0.005)
		k.at_box(Vector3(0, 1.67, 0.085), Vector3(0.09, 0.07, 0.03), a)
		for s: float in [-1.0, 1.0]:
			var arm := 2 if s < 0.0 else 3
			var leg := 4 if s < 0.0 else 5
			part.call(arm, 0, COAT)
			pillar.call(s * 0.243, 1.15, 1.47, Vector2(0.052, 0.058), Vector2(0.066, 0.07))
			part.call(arm, 1, COAT)
			pillar.call(s * 0.25, 0.93, 1.18, Vector2(0.044, 0.048), Vector2(0.052, 0.056))
			part.call(arm, 1, SKIN)
			pillar.call(s * 0.25, 0.84, 0.94, Vector2(0.034, 0.045), Vector2(0.036, 0.045))
			part.call(leg, 0, LEGS)
			pillar.call(s * 0.1, 0.47, 0.92, Vector2(0.07, 0.078), Vector2(0.098, 0.11))
			part.call(leg, 1, LEGS)
			pillar.call(s * 0.1, 0.1, 0.5, Vector2(0.056, 0.062), Vector2(0.07, 0.076))
			part.call(leg, 1, OTHER)
			k.at_box(Vector3(s * 0.1, 0.055, -0.045), Vector3(0.056, 0.055, 0.135), MeshKit.hex("1f1c1a"), Vector2(0.85, 0.8))
		# Something in the right hand. How long it is depends on the weapon in the
		# shader only by whether it is there, so all share one shape.
		part.call(6, 1, OTHER)
		var iron := MeshKit.hex("22262a")
		k.at_box(Vector3(0.25, 0.72, -0.015), Vector3(0.018, 0.13, 0.026), iron)
		k.at_box(Vector3(0.25, 0.85, 0.02), Vector3(0.016, 0.03, 0.055), iron)
		_person = MeshKit.to_mesh(k.arrays(), material("person"))
		_person.custom_aabb = AABB(Vector3(-1.2, -0.3, -1.9), Vector3(2.4, 2.6, 3.8))
	return _person


## Dress somebody by a number: the same one looks the same for everybody.
static func dress(node: MeshInstance3D, role: int, look: int) -> void:
	var h := hash(look * 7 + role)
	node.set_instance_shader_parameter("skin", SKINS[h % SKINS.size()])
	node.set_instance_shader_parameter("hair", HAIRS[(h >> 4) % HAIRS.size()])
	if role == Person.OFFICER:
		node.set_instance_shader_parameter("coat", UNIFORM)
		node.set_instance_shader_parameter("legs", Color("1b2226"))
		node.set_instance_shader_parameter("hair", Color("d8a13a"))
	else:
		node.set_instance_shader_parameter("coat", COATS[(h >> 8) % COATS.size()])
		node.set_instance_shader_parameter("legs", TROUSERS[(h >> 12) % TROUSERS.size()])


# ------------------------------------------------------------ the rest

## Stands at the kerb and leans over the road, towards its own -Z.
static func lamp(near := true) -> ArrayMesh:
	if _lamps.is_empty():
		for plain in 2:
			var k := MeshKit.new()
			var iron := MeshKit.hex("4a5659")
			var sides := 8 if plain == 0 else 3
			k.column(Transform3D.IDENTITY, 0.1, 0.06, 7.4, sides, iron, false)
			if plain == 0:
				k.column(Transform3D.IDENTITY, 0.17, 0.13, 0.7, 8, iron)
				k.box(Transform3D(Basis(Vector3.RIGHT, 0.16), Vector3(0, 7.5, -0.85)), Vector3(0.035, 0.035, 0.95), iron)
				k.at_box(Vector3(0, 0.45, 0.13), Vector3(0.05, 0.14, 0.02), iron.darkened(0.3))
			else:
				k.at_box(Vector3(0, 7.45, -0.8), Vector3(0.04, 0.04, 0.9), iron)
			k.at_box(Vector3(0, 7.62, -1.85), Vector3(0.15, 0.06, 0.36), iron)
			k.tag1 = Vector2(1, 0)
			k.at_box(Vector3(0, 7.55, -1.85), Vector3(0.12, 0.03, 0.3), MeshKit.hex("e9dcc0"))
			_lamps.append(MeshKit.to_mesh(k.arrays(), material("prop")))
	return _lamps[0 if near else 1]


static func crate() -> ArrayMesh:
	if _crate == null:
		var k := MeshKit.new()
		var wood := MeshKit.hex("a9793f")
		var strap := MeshKit.hex("2f6d74")
		k.at_box(Vector3(0, 0.32, 0), Vector3(0.42, 0.3, 0.32), wood)
		k.at_box(Vector3(0.2, 0.32, 0), Vector3(0.04, 0.31, 0.33), strap)
		k.at_box(Vector3(-0.2, 0.32, 0), Vector3(0.04, 0.31, 0.33), strap)
		var mat := StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		_crate = MeshKit.to_mesh(k.arrays(), mat)
	return _crate
