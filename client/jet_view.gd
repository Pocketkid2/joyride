class_name JetView
extends Node3D
## What one sees of a Firetail besides the car: the gas out of its nozzles, what the jets under it
## throw up, and the wing at its back. That lies flat in the deck, comes up with the speed,
## and stands against the wind when it brakes.

const REACH := 260.0 ## metres from which on there is nothing of it
const NOZZLES: Array[Vector3] = [Vector3(-0.405, 0.385, 2.1), Vector3(-0.135, 0.385, 2.12), Vector3(0.135, 0.385, 2.12), Vector3(0.405, 0.385, 2.1)]
const LONG := 1.9 ## metres of the gas that one sees as such
const DECK := Vector3(0.0, 0.906, 1.71) ## the front edge of the wing when it lies flat
const WING := Vector3(0.80, 0.014, 0.30) ## half as wide as it is, its thickness, and how deep it is
const FAST := Vector2(14.0, 30.0) ## m/s from which on it comes up, and at which it is all the way up


class Rig: # of one car
	var of: Remote
	var wing := MeshInstance3D.new()
	var gas: Array[MeshInstance3D] = []
	var up := 0.0
	var stands := 0.0 ## against the wind
	var blows := 0.0
	var under := false
	var due := 0.0
	var seen := 0


var client: GameClient
var _rigs := {} ## number of a car -> Rig
var _frame := 0
static var _wing: ArrayMesh
static var _gas: ArrayMesh


static func forget() -> void:
	_wing = null
	_gas = null


func _init(p_client: GameClient) -> void:
	client = p_client


func follow(cars: Array[Remote], eye: Vector3, delta: float) -> void:
	_frame += 1
	for r in cars:
		if r.model != CarDB.FIRETAIL or r.node == null or r.last == null or r.pos.distance_squared_to(eye) > REACH * REACH:
			continue
		if not _rigs.has(r.eid) or _rigs[r.eid].of != r:
			_rigs[r.eid] = _make(r)
		_rigs[r.eid].seen = _frame
		_show(_rigs[r.eid], eye, delta)
	for eid: int in _rigs.keys():
		if _rigs[eid].seen != _frame:
			if is_instance_valid(_rigs[eid].wing):
				_rigs[eid].wing.queue_free()
				for g: MeshInstance3D in _rigs[eid].gas:
					g.queue_free()
			_rigs.erase(eid)


func _make(r: Remote) -> Rig:
	var g := Rig.new()
	g.of = r
	g.wing.mesh = wing()
	g.wing.set_instance_shader_parameter("paint", CarDB.coat(r.model, r.paint))
	r.node.add_child(g.wing)
	for at in NOZZLES:
		var n := MeshInstance3D.new()
		n.mesh = gas()
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.position = at
		n.visible = false
		r.node.add_child(n)
		g.gas.append(n)
	return g


func _show(g: Rig, eye: Vector3, delta: float) -> void:
	var r := g.of
	var off := r.pos.distance_to(eye)
	var dead := r.last.flags & Protocol.V_DEAD != 0
	var speed := r.vel.length()
	var pushes := r.last.jets & 1 != 0 and not dead
	# The wing. On the lid of the trunk it goes along with that, see lift in lid.gdshaderinc.
	var ahead := r.vel.dot(-r.shown_basis.z)
	var brakes := r.last.flags & Protocol.V_BRAKES != 0 and ahead > FAST.x
	g.up = move_toward(g.up, 0.0 if dead else maxf(smoothstep(FAST.x, FAST.y, ahead), float(pushes)), delta * 1.6)
	g.stands = move_toward(g.stands, float(brakes) * g.up, delta * 5.0)
	g.wing.visible = off < 120.0
	if g.wing.visible:
		g.wing.layers = r.node.layers
		var tips := lerpf(0.0, 0.13, g.up) + 0.62 * g.stands
		g.wing.transform = Transform3D(Basis(Vector3.RIGHT, -tips), Vector3(DECK.x, DECK.y + 0.155 * g.up + 0.06 * g.stands, DECK.z + 0.10 * g.up))
		g.wing.set_instance_shader_parameter("paint", CarDB.coat(r.model, r.paint))
		g.wing.set_instance_shader_parameter("state", Vector4(float(dead), r.last.hp / 100.0, 0, 0))
		g.wing.set_instance_shader_parameter("lid", r.lid())
	# The gas.
	g.blows = move_toward(g.blows, float(pushes), delta * (9.0 if pushes else 6.0))
	for k in g.gas.size():
		var n := g.gas[k]
		n.visible = g.blows > 0.01
		if n.visible:
			var long := LONG * g.blows * randf_range(0.82, 1.1)
			n.scale = Vector3(1.0, 1.0, long)
			n.set_instance_shader_parameter("how", 0.92 * g.blows)
	g.due -= delta
	var under := r.last.jets & 2 != 0 and not dead
	if under and not g.under:
		_leaves_the_ground(r)
	g.under = under
	if g.due > 0.0:
		return
	g.due = 0.03
	var b := r.shown_basis
	if g.blows > 0.3:
		var back := b.z
		var at := r.node.position + b * Vector3(randf_range(-0.42, 0.42), 0.385, 2.1 + LONG * 0.6)
		client.fx.puff(at, 0.15, Color(0.93, 0.96, 0.98, 0.34), randf_range(0.45, 0.8), 1.5, r.vel * 0.55 + back * 9.0 + Vector3(0, 0.5, 0))
	if under: # small bursts at the corners, where they turn it
		for s: float in [-1.0, 1.0]:
			var end := 1.0 if randf() < 0.5 else -1.0
			var at := r.node.position + b * Vector3(s * 0.8, 0.25, end * 1.7)
			client.fx.puff(at, 0.1, Color(0.95, 0.97, 0.99, 0.5), 0.3, 1.3, r.vel * 0.7 - b.y * 7.0 + b.x * s * 2.0)


## The burst that throws it up, and the dust of the ground all round.
func _leaves_the_ground(r: Remote) -> void:
	var b := r.shown_basis
	var where := r.node.position
	client.sfx.at("jets_puff", where, 2.0 if r == client.my_car else 5.0, 1.0, 1.4)
	var floor_y := client.plan.ground(where.x, where.z, where.y + 0.5).x
	var low := where.y - floor_y < 1.2
	for k in 12:
		var a := TAU * (k + randf() * 0.6) / 12.0
		var out := Vector3(cos(a), 0, sin(a))
		if low:
			client.fx.puff(Vector3(where.x, floor_y + 0.15, where.z) + out * 1.1, 0.22, Color(0.9, 0.91, 0.91, 0.42), randf_range(0.5, 0.9), 2.0, out * randf_range(4.0, 7.0) + r.vel * 0.5 + Vector3(0, 0.4, 0))
		elif k % 3 == 0:
			client.fx.puff(where + b * Vector3(out.x * 0.8, 0.2, out.z * 1.8), 0.14, Color(0.95, 0.97, 0.99, 0.5), 0.35, 1.5, r.vel * 0.7 - b.y * 8.0)


# ------------------------------------------------------------ the shapes

## A blade with two struts under it. At its front edge is its place; it is drawn like any other part of the car.
static func wing() -> ArrayMesh:
	if _wing != null:
		return _wing
	var k := MeshKit.new()
	# Across: thick at the front, and its ends go a little down and back.
	var cut: Array[Vector2] = [Vector2(0.0, 0.0), Vector2(0.05, 0.011), Vector2(0.16, 0.012), Vector2(WING.z, 0.004), Vector2(WING.z, -0.002), Vector2(0.14, -0.008), Vector2(0.03, -0.007)]
	var many := 12
	var at := func(i: int, j: int) -> Vector3:
		var t := i * 2.0 / many - 1.0
		var c := cut[j % cut.size()]
		var end := absf(t) ** 4
		return Vector3(t * WING.x, c.y + 0.006 - 0.012 * t * t, 0.03 * end + c.x * (1.0 - 0.22 * end))
	k.tag1 = Vector2(CarKit.PAINT, 0)
	for i in many:
		for j in cut.size():
			var col := Color.WHITE if j < 4 else Color(0.35, 0.35, 0.35)
			k.quad(at.call(i, j), at.call(i + 1, j), at.call(i + 1, j + 1), at.call(i, j + 1), col)
	for end: int in [0, many]:
		for j in range(1, cut.size() - 1):
			if end == 0:
				k.tri(at.call(end, 0), at.call(end, j), at.call(end, j + 1), Color.WHITE)
			else:
				k.tri(at.call(end, 0), at.call(end, j + 1), at.call(end, j), Color.WHITE)
	k.tag1 = Vector2(CarKit.FIXED, 0)
	for s: float in [-1.0, 1.0]:
		k.at_box(Vector3(s * 0.42, -0.12, 0.13), Vector3(0.011, 0.118, 0.05), Color("2b2d30"))
	var a := k.arrays()
	var shine := PackedFloat32Array()
	for i in k.v.size():
		shine.append_array([0.9, 0.0, 0.0])
	a[Mesh.ARRAY_CUSTOM0] = shine
	_wing = ArrayMesh.new()
	_wing.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	_wing.surface_set_material(0, Looks.material("car"))
	return _wing


## A cone that opens to the back, a metre long.
static func gas() -> ArrayMesh:
	if _gas != null:
		return _gas
	var k := MeshKit.new()
	var cuts: Array[Vector2] = [Vector2(0.0, 0.045), Vector2(0.18, 0.062), Vector2(0.5, 0.105), Vector2(1.0, 0.19)]
	for m in cuts.size() - 1:
		for s in 10:
			var a := TAU * s / 10.0
			var b := TAU * (s + 1) / 10.0
			var p := cuts[m]
			var q := cuts[m + 1]
			k.quad(Vector3(cos(a) * p.y, sin(a) * p.y, p.x), Vector3(cos(b) * p.y, sin(b) * p.y, p.x), Vector3(cos(b) * q.y, sin(b) * q.y, q.x), Vector3(cos(a) * q.y, sin(a) * q.y, q.x), Color.WHITE,
					Vector2(s / 10.0, p.x), Vector2((s + 1) / 10.0, p.x), Vector2((s + 1) / 10.0, q.x), Vector2(s / 10.0, q.x))
	_gas = MeshKit.to_mesh(k.arrays(), Looks.material("jet"))
	return _gas
