class_name Looks
extends RefCounted
## Materials, and the meshes of people and small things, each built once. Cars are in
## CarKit, trees in TreeKit, houses in HouseKit.

enum { SKIN, COAT, LEGS, HAIR, OTHER, SHOE, HAT, EYE }

static var _lamps: Array[ArrayMesh] = []
static var _crate: ArrayMesh
static var _mats := {}
static var _beam := Vector4(0, 0, 0x3f78b4, 0xb9d2e0)


static func material(shader: String) -> ShaderMaterial:
	if not _mats.has(shader):
		var m := ShaderMaterial.new()
		m.shader = load("res://client/shaders/%s.gdshader" % shader)
		_mats[shader] = m
	return _mats[shader]


## How many headlights there are to be seen, and how much of them.
static func beams(many: float, strong: float) -> void:
	_beam.x = many
	_beam.y = strong
	RenderingServer.global_shader_parameter_set("beam", _beam)


## The color of the sky above and at the horizon, for what reflects it. Each goes along as
## one number, in what `beam` has to spare: a parameter of its own would be a new project
## setting, and everybody had to download the game again for it.
static func sky(top: Color, low: Color) -> void:
	_beam.z = top.to_rgba32() >> 8
	_beam.w = low.to_rgba32() >> 8
	RenderingServer.global_shader_parameter_set("beam", _beam)


## So that the last picture is gone before the engine is.
static func forget() -> void:
	CarKit.forget()
	CraftKit.forget()
	AirKit.forget()
	BodyKit.forget()
	GunKit.forget()
	Canopy.forget()
	LootKit.forget()
	Flights.forget()
	TreeKit.forget()
	PlantKit.forget()
	BrushKit.forget()
	WorldView.forget()
	MapView.forget()
	SeaWay.forget()
	PriceSigns.forget()
	_mats.clear()
	_lamps.clear()
	_crate = null


# ------------------------------------------------------------ people

## The colours of what somebody wears; its cut is in the mesh.
static func dress(node: MeshInstance3D, o: Outfit) -> void:
	var skin := o.skin()
	node.set_instance_shader_parameter("skin", Color(skin.r, skin.g, skin.b, BodyKit.face(o)))
	node.set_instance_shader_parameter("coat", o.coat_colour())
	node.set_instance_shader_parameter("legs", o.legs_colour())
	node.set_instance_shader_parameter("hair", Outfit.HAIR[o.hair_tint][1])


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
		_crate = MeshKit.to_mesh(k.arrays(), material("prop"))
	return _crate
