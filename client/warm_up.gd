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
var _waited := 0.0


func _ready() -> void:
	layer = 90
	var curtain := ColorRect.new()
	curtain.color = Color("0d1517")
	curtain.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(curtain)
	var word := Label.new()
	word.text = "Joyride"
	word.add_theme_font_size_override("font_size", 34)
	word.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	word.grow_horizontal = Control.GROW_DIRECTION_BOTH
	add_child(word)
	cam.add_child(_things)
	_things.position = Vector3(0, 0, -9)
	var meshes: Array[Mesh] = [BodyKit.mesh(0), BodyKit.mesh(0, true), Looks.crate()]
	for m in CarDB.COUNT:
		meshes.append(CarKit.near(m))
		meshes.append(CarKit.far(m))
	for shader: String in ["fx", "water", "ground", "land", "building", "car_many", "signal", "halo", "pool"]:
		var box := BoxMesh.new()
		box.material = Looks.material(shader)
		meshes.append(box)
	for k in meshes.size():
		var n := MeshInstance3D.new()
		n.mesh = meshes[k]
		n.position = Vector3(k % 8 - 3.5, k / 8 - 2.5, 0) * 1.2
		n.scale = Vector3.ONE * 0.3
		_things.add_child(n)
	for mesh: Mesh in [TreeKit.near(0, 0), TreeKit.mid(0), TreeKit.far(0), BrushKit.near(BrushKit.BLOOM), Looks.lamp(true), Looks.lamp(false)]:
		var many := MultiMesh.new()
		many.transform_format = MultiMesh.TRANSFORM_3D
		many.use_colors = true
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
	if _frame < FRAMES:
		_lights()
	elif _frame == FRAMES:
		for n: Node in [_things, _bulb, _torch]:
			n.queue_free()
	elif until.call() or _waited > PATIENCE:
		gone.emit()
		queue_free()
