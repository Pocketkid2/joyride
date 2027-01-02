class_name WarmUp
extends CanvasLayer
## The first few pictures of a session show one of everything, close up and under
## every mixture of lights, behind a curtain. The driver compiles a shader when it is
## first drawn, which takes a tenth of a second: better here than on the first shot.
## The curtain stays until the houses round the player stand.

signal gone

const FRAMES := 10
const PATIENCE := 9.0 ## seconds; after that one sees what there is

var cam: Camera3D
var until := func() -> bool: return true ## whether there is something to see
var _things := Node3D.new()
var _bulb := OmniLight3D.new()
var _torch := SpotLight3D.new()
var _frame := 0
var _made := 0
var _waited := 0.0
var _folk: Array[Outfit] = [] ## all the shapes that passers-by have


func _ready() -> void:
	layer = 90
	for who in Outfit.PEOPLE.size():
		for tint in (Outfit.PASSERS_HATS if Outfit.PEOPLE[who][6] in [Outfit.CAP, Outfit.BEANIE] else 1):
			var o := Outfit.like(who)
			o.hat_tint = tint
			_folk.append(o)
	add_child(Curtain.new())
	cam.add_child(_things)
	_things.position = Vector3(0, 0, -9)
	var meshes: Array[Mesh] = [LootKit.of(Crate.BOX), LootKit.of(Crate.TIDE), BodyKit.mesh_of(Outfit.like(0), false, WeaponDB.FISTS, false, false, 1)]
	for weapon in WeaponDB.COUNT:
		meshes.append(BodyKit.mesh(0, false, weapon))
		meshes.append(BodyKit.mesh(0, true, weapon))
		if weapon != WeaponDB.FISTS:
			GunKit.icon(weapon)
	meshes.append(Canopy.in_colour(0))
	meshes.append(LootKit.chute())
	meshes.append(PriceSigns.mesh([3999, 4599]))
	for weapon: int in [WeaponDB.GRENADE, WeaponDB.ROCKET]:
		meshes.append(Flights.mesh(weapon))
	for m in CarDB.COUNT:
		for level: int in [CarKit.NEAR, CarKit.MID, CarKit.FAR]:
			for manned: bool in [false, true]:
				if level != CarKit.FAR and (level != CarKit.NEAR or Settings.real_cars):
					meshes.append(CarKit.mesh(m, level, manned))
		meshes.append(CarKit.far(m))
	for m in range(AirDB.FIRST, CarDB.ALL):
		meshes.append(AirKit.near(m))
		meshes.append(AirKit.far(m))
	for m in range(CraftDB.FIRST, AirDB.FIRST):
		meshes.append(CraftKit.near(m))
		meshes.append(CraftKit.far(m))
		if CraftKit.has_sails(m):
			meshes.append(CraftKit.near(m, true))
			meshes.append(CraftKit.far(m, true))
	for shader: String in ["fx", "water", "ground", "land", "building", "car_many", "signal", "halo", "pool", "wake", "river", "jet"]:
		var box := BoxMesh.new()
		box.material = Looks.material(shader)
		meshes.append(box)
	for k in meshes.size():
		var n := MeshInstance3D.new()
		n.mesh = meshes[k]
		n.position = Vector3(k % 8 - 3.5, k / 8 - 2.5, 0) * 1.2
		n.scale = Vector3.ONE * 0.3
		_things.add_child(n)
	for mesh: Mesh in [TreeKit.near(0, 0), TreeKit.mid(0), PlantKit.near(0, 0), TreeKit.far(0), BrushKit.near(BrushKit.BLOOM), BeachView.mesh_of(Sands.UMBRELLA), Looks.lamp(true), Looks.lamp(false)]:
		var many := MultiMesh.new()
		many.transform_format = MultiMesh.TRANSFORM_3D
		many.use_colors = true
		many.use_custom_data = true
		many.mesh = mesh
		many.instance_count = 1
		many.set_instance_transform(0, Transform3D.IDENTITY)
		many.set_instance_color(0, Color.WHITE)
		var n := MultiMeshInstance3D.new()
		n.multimesh = many
		_things.add_child(n)
	_bulb.omni_range = 40.0
	_torch.spot_range = 40.0
	_torch.spot_angle = 60.0
	cam.add_child(_bulb)
	cam.add_child(_torch)
	_lights()


func _lights() -> void:
	_bulb.visible = _frame & 2 != 0
	_torch.visible = _frame & 4 != 0


func _process(delta: float) -> void:
	_frame += 1
	_waited += delta
	# Everybody one may meet, a few in each picture.
	for k in 2:
		if _made < _folk.size() * 2:
			BodyKit.mesh_of(_folk[_made >> 1], _made & 1 == 1)
			_made += 1
	if _frame < FRAMES:
		_lights()
	elif _frame == FRAMES:
		for n: Node in [_things, _bulb, _torch]:
			n.queue_free()
	elif _made >= _folk.size() * 2 and until.call() or _waited > PATIENCE:
		gone.emit()
		queue_free()
