class_name CarLights
extends Node3D
## The lights of cars at night. The nearest few throw real beams, which every shader of
## the island works out for itself, see beams.gdshaderinc. Those further off get a patch
## of light on the road before them, and all of them a glare for whoever looks into
## their lamps.

const REACH := 330.0
const MOST := 160
const BEAMS := 8 ## as in beams.gdshaderinc
const LIT: Array[String] = ["ground", "building", "car", "person", "prop", "brush", "signal"]
const AWAY: Array[float] = [-1.0, -0.333, 0.333, 1.0] ## where walls are looked for, see beams.gdshaderinc
const WALLS := 60.0 ## metres

var _halos: MultiMesh
var _pools: MultiMesh
var _at: PackedVector4Array
var _to: PackedVector4Array
var _ends: PackedVector4Array


func _ready() -> void:
	_at.resize(BEAMS)
	_to.resize(BEAMS)
	_ends.resize(BEAMS)
	var quad := QuadMesh.new()
	quad.size = Vector2(1, 1)
	quad.material = Looks.material("halo")
	_halos = _many(quad, MOST * 2)
	var patch := PlaneMesh.new()
	patch.size = Vector2(1, 1)
	patch.center_offset = Vector3(0, 0, -0.5)
	patch.material = Looks.material("pool")
	_pools = _many(patch, MOST)


func _many(mesh: Mesh, most: int) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = most
	mm.visible_instance_count = 0
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.custom_aabb = AABB(Vector3(-9000, -500, -9000), Vector3(18000, 2000, 18000))
	add_child(node)
	return mm


func _exit_tree() -> void:
	RenderingServer.global_shader_parameter_set("beam", Vector4.ZERO)


## Every frame. `dark` is how dark it is, 0 to 1.
func follow(cars: Array[Remote], mine: Remote, cam: Camera3D, dark: float) -> void:
	var from := cam.global_position
	var ahead := -cam.global_basis.z
	var lit: Array[Array] = []
	for r in cars:
		if r.last == null or r.last.flags & Protocol.V_LIT == 0 or r.last.flags & Protocol.V_DEAD:
			continue
		var to := r.pos - from
		var off := to.length()
		if off > REACH:
			continue
		# What lies behind the camera shines past it, but not from far.
		var due := off + (0.0 if to.dot(ahead) > -12.0 else 70.0)
		lit.append([-1.0 if r == mine else due, r, off])
	lit.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var most: int = [3, 6, BEAMS][Settings.effects]
	var beams := 0
	var halos := 0
	var pools := 0
	var strong := 0.12 + 0.88 * dark
	for l in lit:
		if halos + 4 > MOST * 2 or pools >= MOST:
			break
		var r: Remote = l[1]
		var off: float = l[2]
		var b := r.shown_basis
		var at := Vector3(r.pos.x, r.node.position.y if r.node != null else r.pos.y, r.pos.z)
		var lamp := CarKit.lamp_at(r.model)
		var down := (b * Vector3(0, -0.035, -1)).normalized()
		if beams < most and l[0] < 130.0:
			var ends := _walls(at + b * (lamp * Vector3(0, 1, 1)), b)
			# One's own car has two, for the others one that is as wide does.
			if r == mine and Settings.effects > 0:
				for s: float in [-1.0, 1.0]:
					var p := at + b * (lamp * Vector3(s, 1, 1))
					var out := (down + b.x * s * 0.035).normalized()
					_at[beams] = Vector4(p.x, p.y, p.z, 0.22)
					_to[beams] = Vector4(out.x, out.y, out.z, 2.4)
					_ends[beams] = ends
					beams += 1
			else:
				var p := at + b * (lamp * Vector3(0, 1, 1))
				_at[beams] = Vector4(p.x, p.y, p.z, CarDB.HALF_WIDE[r.model])
				_to[beams] = Vector4(down.x, down.y, down.z, 3.4)
				_ends[beams] = ends
				beams += 1
		elif dark > 0.05 and b.y.y > 0.7:
			var p := at + b * Vector3(0, 0.14, -CarDB.HALF_LONG[r.model])
			_pools.set_instance_transform(pools, Transform3D(b.scaled_local(Vector3(8.5, 1.0, 21.0)), p))
			var fade := 1.0 - smoothstep(REACH * 0.7, REACH, off)
			_pools.set_instance_color(pools, Color(0.3, 0.28, 0.23, dark * fade))
			pools += 1
		# The glare: the more one looks into the lamps the stronger, and never too small to
		# be seen from afar.
		for back: float in [1.0, -1.0]:
			var one := CarKit.lamp_at(r.model) if back > 0.0 else CarKit.tail_at(r.model)
			var towards := (from - at).normalized().dot(-b.z) * back
			if towards < 0.08 or r == mine and back < 0.0:
				continue
			var size := (0.3 if back > 0.0 else 0.2) + off * (0.0105 if back > 0.0 else 0.0055)
			var how := strong * (pow(towards, 1.5) * 0.85 if back > 0.0 else 0.4 * towards)
			for s: float in [-1.0, 1.0]:
				_halos.set_instance_transform(halos, Transform3D(Basis.from_scale(Vector3.ONE * size), at + b * (one * Vector3(s, 1, 1))))
				_halos.set_instance_color(halos, Color(1.0, 0.93, 0.8, how) if back > 0.0 else Color(1.0, 0.08, 0.04, how))
				halos += 1
	_halos.visible_instance_count = halos
	_pools.visible_instance_count = pools
	RenderingServer.global_shader_parameter_set("beam", Vector4(beams, strong, 0, 0))
	if beams > 0:
		for called in LIT:
			var m := Looks.material(called)
			m.set_shader_parameter("beam_at", _at)
			m.set_shader_parameter("beam_to", _to)
			m.set_shader_parameter("beam_ends", _ends)


## How far the light of a car gets at four places from left to right.
func _walls(from: Vector3, b: Basis) -> Vector4:
	var ahead := Vector3(-b.z.x, 0, -b.z.z).normalized()
	var ends := Vector4()
	for n in 4:
		var way := (ahead + Vector3(-ahead.z, 0, ahead.x) * AWAY[n] * 0.5).normalized()
		ends[n] = Island.get_it().wall_ahead(from, way, WALLS) * way.dot(ahead)
		if ends[n] > WALLS * 0.86:
			ends[n] = 999.0
	return ends
