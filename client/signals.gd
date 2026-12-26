class_name Signals
extends MultiMeshInstance3D
## The traffic lights near the camera. What they show follows from the tick.

const MOST := 72

var graph: RoadGraph
var _nodes := PackedInt32Array()
var _axes := PackedByteArray()
var _next := 0.0


func _init(p_graph: RoadGraph) -> void:
	graph = p_graph
	var k := MeshKit.new()
	k.column(Transform3D.IDENTITY, 0.07, 0.06, 3.5, 6, Color.WHITE)
	k.at_box(Vector3(0, 3.25, -0.12), Vector3(0.17, 0.5, 0.13), Color.WHITE)
	for m in 3:
		k.tag1 = Vector2(m + 1, 0)
		k.at_box(Vector3(0, 3.56 - m * 0.31, -0.26), Vector3(0.1, 0.1, 0.02), Color.WHITE)
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = MeshKit.to_mesh(k.arrays(), Looks.material("signal"))
	multimesh.instance_count = MOST
	multimesh.visible_instance_count = 0
	custom_aabb = AABB(Vector3(-2000, -50, -2000), Vector3(4000, 300, 4000))
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func follow(at: Vector3, tick: float, delta: float) -> void:
	_next -= delta
	if _next <= 0.0:
		_next = 0.6
		_gather(at)
	for k in _nodes.size():
		var light := RoadGraph.light(_nodes[k], _axes[k], int(tick))
		multimesh.set_instance_color(k, Color(1.0 if light == 2 else 0.0, 1.0 if light == 1 else 0.0, 1.0 if light == 0 else 0.0))


func _gather(at: Vector3) -> void:
	_nodes.clear()
	_axes.clear()
	var plan := graph.plan
	var c := plan.to_city(at.x, at.z)
	var near: Array[int] = []
	for i in RoadGraph.N:
		for j in RoadGraph.N:
			if Vector2(plan.lu[i], plan.lv[j]).distance_squared_to(c) < 48400.0 and graph.has_light(i * RoadGraph.N + j):
				near.append(i * RoadGraph.N + j)
	near.sort_custom(func(a: int, b: int) -> bool:
		return Vector2(plan.lu[a / RoadGraph.N], plan.lv[a % RoadGraph.N]).distance_squared_to(c) < Vector2(plan.lu[b / RoadGraph.N], plan.lv[b % RoadGraph.N]).distance_squared_to(c))
	for n in near:
		var i := n / RoadGraph.N
		var j := n % RoadGraph.N
		var a := plan.hu[i] + 0.7
		var b := plan.hv[j] + 0.7
		for w: Array in [[plan.has_u(i, j - 1), 0, 1, -a, -b - 0.5], [plan.has_u(i, j), 0, -1, a, b + 0.5], [plan.has_v(i - 1, j), 1, 1, -a - 0.5, b], [plan.has_v(i, j), 1, -1, a + 0.5, -b]]:
			if not w[0] or _nodes.size() >= MOST:
				continue
			var u: float = plan.lu[i] + w[3]
			var v: float = plan.lv[j] + w[4]
			var d := plan.along(u, v, w[1]) * float(w[2])
			# It looks at whoever comes along.
			multimesh.set_instance_transform(_nodes.size(), Transform3D(Basis(Vector3.UP, atan2(d.x, d.y)), plan.at(u, v)))
			_nodes.append(n)
			_axes.append(w[1])
	multimesh.visible_instance_count = _nodes.size()
