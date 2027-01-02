class_name JobMarks
extends Node3D
## What there is to see of jobs in the world: rings of light where one can begin something
## or put a car, a boat or a plane away, the gates of a race, hoops in the air, the target
## of a skydiver on the ground, where cargo is wanted, and round who and what waits.

const SEEN := 320.0 ## metres from which on a ring to begin in is there
const ROUND := 48
const COLOURS: Array[Color] = [Color("ffd23f"), Color("7fd6ff"), Color("ffa04d"), Color("ff6a55"), Color("e08bff")] ## by JobOffer's groups
const KEEPS := Color("d9e4e8") ## where one keeps cars, boats and planes
const NEXT := Color("ffb52e")
const AFTER := Color("cfe9f2")
const FINISH := Color("7dff9a")
const TARGET := Color("ff5a3c")
const WANTED := Color("ff7f50") ## where one takes cargo or somebody, as on the map
const LIES := Color("f0a848")

var client: GameClient

var _starts := {} ## number of an offer, or one of the Desks -> its ring
var _shown: Array = [] ## of the task: [what it was made for, node]
var _drops := {} ## the number of cargo that lies there or of somebody who waits -> [where, its ring]
var _goal: MeshInstance3D ## where one takes what one has
var _goal_at := Vector3.INF
var _due := 0.0
var _of: JobTask
var _done := 0
var _pops: Array = [] ## what one has just gone through: [node, seconds left]


func _process(delta: float) -> void:
	if client == null or not client.in_game:
		return
	if _of != client.task:
		_change(client.task)
	_due -= delta
	if _due <= 0.0:
		_due = 0.4
		_find_starts()
		_find_drops()
	_find_goal()
	for k in range(_pops.size() - 1, -1, -1):
		var pop: Array = _pops[k]
		pop[1] -= delta
		if pop[1] <= 0.0:
			pop[0].queue_free()
			_pops.remove_at(k)
		else:
			pop[0].set_instance_shader_parameter("colour", Color(FINISH, pop[1] * 2.0))


## The rings that are near enough. While one is at something there are none to begin in.
func _find_starts() -> void:
	var here := client.cam.global_position
	for id: Variant in _starts.keys():
		var at := Vector3.INF
		if id is Desks.Spot and not client.occupied():
			at = (id as Desks.Spot).at
		elif id is Homes.Home and client.homes.get(id.n, 0) in [Homes.MINE, Homes.GUEST]:
			at = (id as Homes.Home).street
		elif id is int and client.offers.has(id) and client.task == null:
			at = client.offers[id].place
		if not at.is_finite() or not _near(at, here):
			_starts[id].queue_free()
			_starts.erase(id)
	for n: int in client.homes: # where one gets up to an apartment that one may go into
		var h := client.plan.homes[n]
		if h.flat and client.homes[n] != Homes.FOR_SALE and not _starts.has(h) and _near(h.street, here):
			_starts[h] = _put(wall(client.plan, h.street, 1.0, 1.0), Color(KEEPS, 0.55))
	if client.occupied():
		return
	for o: JobOffer in client.offers.values():
		if client.task == null and not _starts.has(o.id) and not o.anywhere and not o.always and _near(o.place, here):
			_starts[o.id] = _put(wall(client.plan, o.place, o.reach, 1.7 + o.reach * 0.13), Color(COLOURS[o.group], 0.75))
	for s in Desks.all(client.plan):
		if s.kind in [Desks.RING, Desks.DOCK, Desks.APRON] and not _starts.has(s) and _near(s.at, here):
			_starts[s] = _put(wall(client.plan, s.at, s.reach, 1.4), Color(KEEPS, 0.55))


## A low ring round what lies there to be taken, and round whoever waits for a car.
func _find_drops() -> void:
	var here := client.cam.global_position
	var free := client.task == null and (not client.has_job or client.job_kind == Protocol.DROPPED)
	for eid: int in _drops.keys():
		var d: Dictionary = client.drops.get(eid, {})
		if not free or client.has_job and not client.is_lost(d) or d.is_empty() or d.pos != _drops[eid][0] or not _near(d.pos, here):
			_drops[eid][1].queue_free()
			_drops.erase(eid)
	if not free:
		return
	for eid: int in client.drops:
		var d: Dictionary = client.drops[eid]
		if not _drops.has(eid) and not d.trunk and _near(d.pos, here) and (not client.has_job or client.is_lost(d)):
			_drops[eid] = [d.pos, _put(wall(client.plan, d.pos, 1.5, 0.9) if d.person else spot(client.plan, d.pos, 0.7, 0.45, 5.0), Color(MapView.PERSON if d.person else LIES, 0.7))]


## The ring in which what one has is delivered. It can be seen from as far as one sees.
func _find_goal() -> void:
	var at := client.job_goal if client.has_job and client.job_kind not in [Protocol.COMING, Protocol.DROPPED] and client.task == null else Vector3.INF
	if at == _goal_at:
		return
	_goal_at = at
	if _goal != null:
		_goal.queue_free()
		_goal = null
	if at.is_finite():
		_goal = _put(wall(client.plan, at, Fares.DOOR, 3.0) if client.job_kind == Protocol.RIDER else spot(client.plan, at, Runs.DOOR, 1.1, 45.0), Color(WANTED, 0.9))


static func _near(at: Vector3, here: Vector3) -> bool:
	return Vector2(at.x - here.x, at.z - here.z).length() < SEEN and absf(at.y - here.y) < 220.0


## Something else is to be done now. What stays the same keeps its shape.
func _change(t: JobTask) -> void:
	var before := _shown
	_shown = []
	if t != null:
		var went_on := _of != null and _of.offer == t.offer and t.done > _of.done
		for m in t.marks:
			if m.kind in [JobTask.AREA, JobTask.THING, JobTask.FOE, JobTask.FRIEND, JobTask.BUYER]:
				continue
			var what := [m.kind, m.at, m.reach]
			var node: MeshInstance3D = null
			for old: Array in before:
				if old[0] == what:
					node = old[1]
					before.erase(old)
					break
			if node == null:
				node = _make(m)
			var col := FINISH if m.says == "Finish" else NEXT if m.kind != JobTask.TARGET else TARGET
			node.set_instance_shader_parameter("colour", Color(col, 0.85) if not m.faint else Color(AFTER, 0.3))
			_shown.append([what, node])
		if went_on and not before.is_empty(): # it flares up once more
			_pops.append([before[0][1], 0.45])
			before.remove_at(0)
	for old: Array in before:
		old[1].queue_free()
	_of = t


func _make(m: JobTask.Mark) -> MeshInstance3D:
	match m.kind:
		JobTask.HOOP:
			var n := _put(hoop(m.reach), NEXT)
			n.position = m.at
			var up := Vector3.UP if absf(m.dir.y) < 0.9 else Vector3.FORWARD
			n.basis = Basis.looking_at(m.dir if m.dir != Vector3.ZERO else Vector3.FORWARD, up)
			return n
		JobTask.TARGET:
			return _put(target(client.plan, m.at, m.reach), TARGET)
		JobTask.GATE:
			return _put(wall(client.plan, m.at, m.reach, 7.0), NEXT)
	return _put(wall(client.plan, m.at, m.reach, 2.2 + m.reach * 0.1), NEXT)


func _put(mesh: Mesh, col: Color) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.mesh = mesh
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.set_instance_shader_parameter("colour", col)
	add_child(n)
	return n


# ------------------------------------------------------------ their shapes

## The ground under it, or the deck of a bridge, or the water.
static func _foot(plan: Island, at: Vector3, x: float, z: float) -> float:
	var most := maxf(4.0, Vector2(x - at.x, z - at.z).length() * 0.8) # up a mountain, but not down from a bridge
	return clampf(maxf(plan.ground(x, z, at.y + 3.0).x, Island.WATER_Y + 0.1), at.y - most, at.y + most)


## A wall of light round a place, standing on the ground however that goes up and down.
static func wall(plan: Island, at: Vector3, reach: float, high: float) -> ArrayMesh:
	var k := MeshKit.new()
	_ring(k, plan, at, reach, high)
	return MeshKit.to_mesh(k.arrays(), Looks.material("beam"))


static func _ring(k: MeshKit, plan: Island, at: Vector3, reach: float, high: float) -> void:
	var ring := PackedVector3Array()
	for i in ROUND + 1:
		var d := Vector2.from_angle(i * TAU / ROUND) * reach
		ring.append(Vector3(at.x + d.x, _foot(plan, at, at.x + d.x, at.z + d.y) - 0.05, at.z + d.y))
	for i in ROUND:
		var up := Vector3(0, high, 0)
		k.quad(ring[i], ring[i + 1], ring[i + 1] + up, ring[i] + up, Color.WHITE, Vector2(0, 1), Vector2(0, 1), Vector2(1, 1), Vector2(1, 1))


## The same for a place of a few steps only, with a thin light over it that one sees from afar.
static func spot(plan: Island, at: Vector3, reach: float, high: float, beam: float) -> ArrayMesh:
	var k := MeshKit.new()
	_ring(k, plan, at, reach, high)
	_light(k, Vector3(at.x, _foot(plan, at, at.x, at.z), at.z), clampf(reach * 0.2, 0.1, 0.3), beam, 0.55)
	return MeshKit.to_mesh(k.arrays(), Looks.material("beam"))


static func _light(k: MeshKit, foot: Vector3, r: float, high: float, much: float) -> void:
	for i in 10:
		var a := Vector2.from_angle(i * TAU / 10.0) * r
		var b := Vector2.from_angle((i + 1) * TAU / 10.0) * r
		k.quad(foot + Vector3(a.x, 0, a.y), foot + Vector3(b.x, 0, b.y), foot + Vector3(b.x, high, b.y), foot + Vector3(a.x, high, a.y), Color(1, 1, 1, much), Vector2(0, 0), Vector2(0, 0), Vector2(1, 0), Vector2(1, 0))


## A hoop to fly through, that way.
static func hoop(reach: float) -> ArrayMesh:
	var k := MeshKit.new()
	var thick := 0.35 + reach * 0.018
	const SIDES := 6
	for i in ROUND:
		var a := i * TAU / ROUND
		var b := (i + 1) * TAU / ROUND
		for s in SIDES:
			var p := s * TAU / SIDES
			var q := (s + 1) * TAU / SIDES
			var at := func(u: float, w: float) -> Vector3:
				var d := Vector3(cos(u), sin(u), 0)
				return d * (reach + cos(w) * thick) + Vector3(0, 0, sin(w) * thick)
			k.quad(at.call(a, p), at.call(b, p), at.call(b, q), at.call(a, q), Color.WHITE)
	return MeshKit.to_mesh(k.arrays(), Looks.material("beam"))


## Rings on the ground, one within the other, that lie on it as it is. And a thin light
## over the middle, to be found from far up.
static func target(plan: Island, at: Vector3, reach: float) -> ArrayMesh:
	var k := MeshKit.new()
	for band: Array in [[0.0, 0.16, 1.0], [0.34, 0.5, 0.8], [0.72, 0.86, 0.7], [1.9, 2.05, 0.55], [2.75, 2.85, 0.45]]:
		for i in ROUND:
			var p: Array[Vector3] = []
			for c: Array in [[i, 0], [i, 1], [i + 1, 1], [i + 1, 0]]:
				var d: Vector2 = Vector2.from_angle(-c[0] * TAU / ROUND) * reach * band[c[1]]
				p.append(Vector3(at.x + d.x, _foot(plan, at, at.x + d.x, at.z + d.y) + 0.12, at.z + d.y))
			k.quad(p[0], p[1], p[2], p[3], Color(1, 1, 1, band[2]))
	k.tag1 = Vector2.ZERO
	_light(k, at, 0.7, 90.0, 0.6)
	return MeshKit.to_mesh(k.arrays(), Looks.material("beam"))
