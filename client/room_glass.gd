class_name RoomGlass
extends Node3D
## The windows of the buildings one can go into, as far as they can be told from
## painted ones, and a lamp in the nearest of them at night.

const EVERY := 0.4
const LAMPS := 2

var plan: Island
var _nodes := {} ## room -> its glass
var _doors := {} ## pane that is a gate or a locked door -> that
var unlit := {} ## room -> whether it has no power
var _lamps: Array[OmniLight3D] = []
var _due := 0.0


func _init(p_plan: Island) -> void:
	plan = p_plan


func _ready() -> void:
	for k in LAMPS:
		var l := OmniLight3D.new()
		l.light_color = Color("fff1d8")
		l.omni_range = 9.0
		l.light_energy = 0.7
		l.light_specular = 0.0
		l.visible = false
		add_child(l)
		_lamps.append(l)


func follow(at: Vector3, dark: float, delta: float) -> void:
	_due -= delta
	if _due > 0.0:
		return
	_due = EVERY
	var reach := Settings.NEAR[Settings.detail] + TileBuilder.SIZE[TileBuilder.NEAR]
	var near: Array[Vector2] = []
	for r in plan.room_ob.size():
		var o := plan.room_ob[r]
		var d := Vector2(plan.ob_x[o] - at.x, plan.ob_z[o] - at.z).length()
		if d < reach:
			if not unlit.get(r, false):
				near.append(Vector2(d, r))
			if not _nodes.has(r):
				_make(r)
		elif d > reach * 1.2 and _nodes.has(r):
			_nodes[r].queue_free()
			_nodes.erase(r)
			for n in range(plan.room_panes[r], plan.room_panes[r + 1]):
				_doors.erase(n) # they hang on it
	near.sort()
	for k in LAMPS:
		var on := dark > 0.2 and Settings.effects > 0 and k < near.size() and near[k].x < 60.0
		_lamps[k].visible = on
		if on:
			var r := int(near[k].y)
			var mid := plan.room_middle(r)
			_lamps[k].position = plan.in_room(r, Vector3(mid.x, 2.6, mid.y))


func _make(r: int) -> void:
	var o := plan.room_ob[r]
	var k := MeshKit.new()
	var panes := plan.room_plan(r).panes
	for n in panes.size():
		var p := panes[n]
		if p.kind != Rooms.GLASS:
			continue
		var t := Vector3(-p.out.y, 0, p.out.x)
		var u := Vector3.UP * p.high
		var w := t * p.wide
		k.tag = Vector2(n, floorf(p.wide * 100.0) + p.high * 0.25)
		k.quad(p.at - w - u, p.at + w - u, p.at + w + u, p.at - w + u, Color.WHITE, Vector2(-p.wide, -p.high), Vector2(p.wide, -p.high), Vector2(p.wide, p.high), Vector2(-p.wide, p.high))
	var node := MeshInstance3D.new()
	node.mesh = MeshKit.to_mesh(k.arrays(), Looks.material("glass"))
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.transform = Transform3D(Basis(Vector3(plan.ob_c[o], 0, plan.ob_s[o]), Vector3.UP, Vector3(-plan.ob_s[o], 0, plan.ob_c[o])), Vector3(plan.ob_x[o], plan.room_y[r], plan.ob_z[o]))
	add_child(node)
	_nodes[r] = node
	for n in panes.size():
		if panes[n].kind != Rooms.GLASS:
			var kit := HouseKit.new(plan, 0)
			kit.gate(panes[n])
			var door := MeshInstance3D.new()
			door.mesh = MeshKit.to_mesh(kit.k.arrays(), Looks.material("building"))
			node.add_child(door)
			_doors[plan.room_panes[r] + n] = door
	show_state(r)


## Which of its panes are broken.
func show_state(r: int) -> void:
	if not _nodes.has(r):
		return
	var mask := 0
	for n in range(plan.room_panes[r], plan.room_panes[r + 1]):
		if not plan.pane_whole(n):
			mask |= 1 << (n - plan.room_panes[r])
		if _doors.has(n):
			_doors[n].visible = plan.pane_whole(n)
	_nodes[r].set_instance_shader_parameter("state", Vector4(0, 100, 0, mask))


## The corners of a pane, where it is.
static func corners(plan_: Island, n: int) -> PackedVector3Array:
	var r := plan_.pane_room[n]
	var p := plan_.room_plan(r).panes[n - plan_.room_panes[r]]
	var w := Vector3(-p.out.y, 0, p.out.x) * p.wide
	var u := Vector3.UP * p.high
	return PackedVector3Array([plan_.in_room(r, p.at - w - u), plan_.in_room(r, p.at + w - u), plan_.in_room(r, p.at + w + u), plan_.in_room(r, p.at - w + u)])
