class_name Signals
extends MultiMeshInstance3D
## The traffic lights near the camera. What they show follows from the tick.

const MOST := 72
const REACH := 230.0
const ARM := 4.6 ## metres that the arm reaches over the road
const TALL := 6.0

var graph: RoadGraph
var _nodes := PackedInt32Array() ## for each light its crossing
var _phases := PackedByteArray() ## and which half of the lights it belongs to
var _lit := PackedInt32Array() ## and what it showed last
var _next := 0.0
var _look := 0.0
var _cells := {} ## square of 256 m -> the crossings with lights in it


func _init(p_graph: RoadGraph) -> void:
	graph = p_graph
	var k := MeshKit.new()
	k.column(Transform3D.IDENTITY, 0.12, 0.08, 6.0, 7, Color.WHITE)
	k.column(Transform3D.IDENTITY, 0.2, 0.16, 0.5, 7, Color.WHITE)
	# The arm goes to the light's left, over the lanes, and a second head hangs from it.
	k.box(Transform3D(Basis(Vector3.BACK, 0.03), Vector3(-ARM * 0.5, 5.75, 0)), Vector3(ARM * 0.5, 0.05, 0.05), Color.WHITE)
	for head: Vector3 in [Vector3(0, 3.0, -0.2), Vector3(-ARM + 0.2, 5.2, -0.06)]:
		k.tag1 = Vector2.ZERO
		k.at_box(head, Vector3(0.19, 0.52, 0.13), Color.WHITE)
		k.at_box(head + Vector3(0, 0, 0.02), Vector3(0.3, 0.64, 0.015), Color.WHITE)
		for m in 3:
			k.tag1 = Vector2(m + 1, 0)
			k.at_box(head + Vector3(0, 0.32 - m * 0.32, -0.14), Vector3(0.11, 0.11, 0.02), Color.WHITE)
			k.tag1 = Vector2.ZERO # a hood over each
			k.at_box(head + Vector3(0, 0.45 - m * 0.32, -0.2), Vector3(0.13, 0.012, 0.09), Color.WHITE)
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = MeshKit.to_mesh(k.arrays(), Looks.material("signal"))
	multimesh.instance_count = MOST
	multimesh.visible_instance_count = 0
	custom_aabb = AABB(Vector3(-6000, -100, -6000), Vector3(12000, 1500, 12000))
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for n in graph.plan.node_x.size():
		if graph.has_light(n):
			var c := _cell(graph.plan.node_x[n], graph.plan.node_z[n])
			if not _cells.has(c):
				_cells[c] = PackedInt32Array()
			_cells[c].append(n)


static func _cell(x: float, z: float) -> Vector2i:
	return Vector2i(floori(x / 256.0), floori(z / 256.0))


func follow(at: Vector3, tick: float, delta: float) -> void:
	_next -= delta
	if _next <= 0.0:
		_next = 0.6
		_gather(at)
	_look -= delta
	if _look > 0.0:
		return
	_look = 0.05
	for k in _nodes.size():
		var light := RoadGraph.light(_nodes[k], _phases[k], int(tick))
		if light != _lit[k]:
			_lit[k] = light
			multimesh.set_instance_color(k, Color(1.0 if light == 2 else 0.0, 1.0 if light == 1 else 0.0, 1.0 if light == 0 else 0.0))


func _gather(at: Vector3) -> void:
	var plan := graph.plan
	var here := Vector2(at.x, at.z)
	var near: Array[int] = []
	var off := {}
	var c := _cell(at.x, at.z)
	for j in range(c.y - 1, c.y + 2):
		for i in range(c.x - 1, c.x + 2):
			for n: int in _cells.get(Vector2i(i, j), []):
				var d := here.distance_to(Vector2(plan.node_x[n], plan.node_z[n]))
				if d < REACH:
					off[n] = d
					near.append(n)
	near.sort_custom(func(a: int, b: int) -> bool: return off[a] < off[b])
	_nodes.clear()
	_phases.clear()
	_lit.clear()
	for n in near:
		for e in graph.edges_at(n):
			var cls := plan.edge_cls[e]
			if _nodes.size() >= MOST or RoadGraph.ONE_WAY[cls] and plan.edge_b[e] != n or cls == Island.TRACK:
				continue
			multimesh.set_instance_transform(_nodes.size(), stand(graph, n, e))
			_nodes.append(n)
			_phases.append(graph.phase_of(n, e))
			_lit.append(-1)
	multimesh.visible_instance_count = _nodes.size()


## At the right-hand kerb, where whoever comes along this road has to stop, and
## looking at them. Where another road runs there or a bridge is in the way, a few steps
## further off.
static func stand(g: RoadGraph, n: int, e: int) -> Transform3D:
	var last := g.plan.edge_b[e] == n
	var back := g._setback(n, e) + 0.9
	var m := g.middle(e, g._long[e] - back if last else back)
	var dir: Vector2 = m[1] if last else -m[1] # the way they drive
	var cls := g.plan.edge_cls[e]
	var right := Vector2(-dir.y, dir.x)
	var p: Vector2 = m[0] + right * (Island.ROAD_HALF[cls] + (0.55 if Island.ROAD_WALK[cls] > 0.0 else 0.9))
	var foot := Vector3(p.x, g.plan.ground(p.x, p.y, m[2] + 1.0).x, p.y)
	if g.plan.post_blocked(-1, foot, -right, TALL, ARM):
		var least := 1e9
		for out in 9:
			for k in range(-4, 9):
				var q := p + right * out * 0.5 - dir * k
				var cost := out * 0.5 + absf(k)
				if cost >= least:
					continue
				var to := Vector3(q.x, g.plan.ground(q.x, q.y, m[2] + 1.0).x, q.y)
				if absf(to.y - m[2]) < 1.0 and not g.plan.post_blocked(-1, to, -right, TALL, ARM) and not g.plan.in_something(q.x, q.y, 0.3):
					least = cost
					foot = to
	return Transform3D(Basis(Vector3.UP, atan2(dir.x, dir.y)), foot)
