class_name Looks
extends RefCounted
## Materials, and the meshes of people and small things, each built once. Cars are in
## CarKit, trees in TreeKit, houses in HouseKit.

enum { SKIN, COAT, LEGS, HAIR, OTHER, SHOE, HAT }

const SKINS: Array[Color] = [Color("f1c9a5"), Color("d9a47c"), Color("b5784f"), Color("8a5636"), Color("5b3823"), Color("e6b790")]
const COATS: Array[Color] = [Color("c9a227"), Color("34506b"), Color("7a3b36"), Color("4a5b4c"), Color("8f8b80"), Color("2b2f33"), Color("a4654a"), Color("5f7f86"), Color("d0c7b4"), Color("6b4a63")]
const SUITS: Array[Color] = [Color("2a2f3a"), Color("3b3d42"), Color("4a4238"), Color("23262b")]
const TROUSERS: Array[Color] = [Color("2a3140"), Color("4b4438"), Color("23282a"), Color("5d6266"), Color("38483f")]
const HAIRS: Array[Color] = [Color("1d1714"), Color("4b2f1f"), Color("8a6236"), Color("b7a68c"), Color("6d6a66"), Color("7d3420")]

const UNIFORM := Color("263450")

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
	BodyKit.forget()
	GunKit.forget()
	Flights.forget()
	TreeKit.forget()
	BrushKit.forget()
	WorldView.forget()
	_mats.clear()
	_lamps.clear()
	_crate = null


# ------------------------------------------------------------ people

## Dress somebody by a number: the same one looks the same for everybody.
static func dress(node: MeshInstance3D, role: int, look: int) -> void:
	var h := hash(look * 7 + role)
	var who := BodyKit.PEOPLE[BodyKit.who(role, look)]
	node.set_instance_shader_parameter("skin", SKINS[h % SKINS.size()])
	node.set_instance_shader_parameter("coat", coat(role, look))
	node.set_instance_shader_parameter("legs", UNIFORM.darkened(0.25) if role == Person.OFFICER else TROUSERS[(h >> 12) % TROUSERS.size()])
	node.set_instance_shader_parameter("hair", COATS[(h >> 6) % COATS.size()] if who[4] in [BodyKit.CAP, BodyKit.BEANIE] else HAIRS[(h >> 4) % HAIRS.size()])


## What somebody wears above, which is what one sees of them in a car.
static func coat(role: int, look: int) -> Color:
	if role == Person.OFFICER:
		return UNIFORM
	var h := hash(look * 7 + role)
	if BodyKit.PEOPLE[BodyKit.who(role, look)][2] == BodyKit.SUIT:
		return SUITS[(h >> 8) % SUITS.size()]
	return COATS[(h >> 8) % COATS.size()]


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
