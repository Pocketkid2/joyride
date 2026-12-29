class_name CarLights
extends Node3D
## The lights of cars at night. Some of them throw real beams, which every shader of the
## island works out for itself, see beams.gdshaderinc. The others get a patch of light on
## the road before them, and all of them a glare for whoever looks into their lamps.
##
## Which ones get a beam goes by where the light falls and not by where the car is: one
## behind the camera, or round a corner, lights the street in front of it all the same.
## Nothing here is switched on or off at once while somebody can see it.

const REACH := NetConfig.SEE_CARS
const MOST := 160
const BEAMS := 16 ## as in beams.gdshaderinc
const SHARE: Array[int] = [5, 10, BEAMS] ## how many there are, by the setting
const LIT: Array[String] = ["ground", "building", "car", "person", "wisps", "prop", "brush", "signal"]
const LONG := 95.0 ## metres: as far as a beam gets
const COMES := 0.7 ## seconds until lamps burn that have just been switched on, or come into sight
const SWAPS := 0.45 ## and for the change between a beam and a patch
## Places along the light, how wide it is there and how strong: what is looked at to find
## out how much of the picture it fills.
const ALONG: Array[float] = [2.0, 8.0, 20.0, 42.0, 70.0]
const WIDE: Array[float] = [2.0, 3.5, 7.5, 15.0, 24.0]
const STRONG: Array[float] = [1.5, 1.08, 0.68, 0.38, 0.17]
const ROWS: Array[float] = [12.0, 32.0, 70.0] ## metres ahead: where the patch follows the ground
const HIDDEN := 0.12 ## what light counts that only falls behind houses

## What is known of the lamps of one car.
class Lamps:
	var on := 0.0 ## how bright they burn
	var beam := 0.0 ## how much of their light is a beam; the rest is the patch
	var worth := 0.0 ## how much of the picture it falls on, 0 if one sees nothing of it
	var clear := true ## nothing stands between it and the camera
	var walls: LightWalls.Row ## what stands in its way
	var fresh := true ## none of it has been in the picture so far
	var due := false ## it should have a beam
	var frame := 0 ## when it was last looked at

var _halos: MultiMesh
var _pools: MultiMesh
var _at: PackedVector4Array
var _to: PackedVector4Array
var _from: PackedVector4Array
var _walls := LightWalls.new()
var _frame := 0
var _before: Array[Remote] = [] ## those that were lit in the last frame
var _asks := 0
var _order := PackedVector2Array()


func _ready() -> void:
	_at.resize(BEAMS)
	_to.resize(BEAMS)
	_from.resize(BEAMS)
	var quad := QuadMesh.new()
	quad.size = Vector2(1, 1)
	quad.material = Looks.material("halo")
	_halos = _many(quad, MOST * 2)
	_pools = _many(_patch(), MOST, true)


func _many(mesh: Mesh, most: int, more := false) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = more
	mm.mesh = mesh
	mm.instance_count = most
	mm.visible_instance_count = 0
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.custom_aabb = AABB(Vector3(-9000, -500, -9000), Vector3(18000, 2000, 18000))
	add_child(node)
	return mm


## The patch: as wide as the light is, in three pieces one behind the other. UV.x says
## which of its bends a corner follows.
static func _patch() -> ArrayMesh:
	var pts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var idx := PackedInt32Array()
	for n in ROWS.size() + 1:
		var far := 0.0 if n == 0 else ROWS[n - 1]
		for s: float in [-1.0, 1.0]:
			pts.append(Vector3(s * (1.2 + far * 0.52), 0.0, -far))
			uvs.append(Vector2(n, 0.0))
		if n > 0:
			var k := n * 2
			idx.append_array([k - 2, k, k - 1, k - 1, k, k + 1])
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = pts
	a[Mesh.ARRAY_TEX_UV] = uvs
	a[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	mesh.surface_set_material(0, Looks.material("pool"))
	return mesh


func _exit_tree() -> void:
	_walls.finish()
	RenderingServer.global_shader_parameter_set("beam", Vector4.ZERO)


## Every frame. `dark` is how dark it is, 0 to 1.
func follow(cars: Array[Remote], mine: Remote, cam: Camera3D, dark: float, delta: float) -> void:
	_frame += 1
	var from := cam.global_position
	var size := cam.get_viewport().get_visible_rect().size
	var tall := tan(deg_to_rad(cam.fov) * 0.5)
	var wide := tall * size.x / maxf(size.y, 1.0)
	var see := cam.global_transform.affine_inverse()
	var most: int = SHARE[Settings.headlights]
	var lit: Array[Remote] = []
	var many := 0
	_order.clear()
	_walls.fetch()
	for r in cars:
		if r.last == null or CarDB.is_craft(r.model): # those have no beams
			continue
		var l := r.lamps
		var off := r.pos.distance_to(from)
		var burns := r.last.flags & Protocol.V_LIT != 0 and r.last.flags & Protocol.V_DEAD == 0 and off < REACH
		if l == null:
			if not burns:
				continue
			l = Lamps.new()
			r.lamps = l
		l.frame = _frame
		l.on = move_toward(l.on, float(burns), delta / (COMES if burns or off > REACH else 0.15))
		if l.on <= 0.0:
			drop(r)
			continue
		if off < 150.0 or l.fresh or (_frame + r.eid) % 3 == 0:
			l.worth = _worth(see * _middle(r), see.basis * -r.shown_basis.z, wide, tall)
		if r == mine:
			many += 1 if most <= SHARE[0] else 2
		elif l.worth > 0.0:
			var much := l.worth * (1.0 if l.clear else HIDDEN) * l.on
			# Whoever has one keeps it, unless another is worth clearly more.
			_order.append(Vector2(-much * (1.4 if l.beam > 0.0 else 1.0), lit.size()))
		if l.walls == null and (l.worth > 0.0 or r == mine):
			l.walls = _walls.take()
		elif l.walls != null and l.worth <= 0.0 and r != mine:
			_walls.give_back(l.walls)
			l.walls = null
		l.due = r == mine
		lit.append(r)
	for r in _before: # the car itself is gone
		if r.lamps != null and r.lamps.frame != _frame:
			drop(r)
	_before = lit
	_order.sort()
	if _order.size() > most - many: # not all of them can have one
		_look_about(lit, from)
	for k in mini(most - many, _order.size()):
		lit[int(_order[k].y)].lamps.due = true
	for r in lit:
		var l := r.lamps
		if r == mine:
			l.beam = 1.0
		elif l.worth <= 0.0:
			l.beam = 0.0 # nobody sees it go
		elif l.beam > 0.0:
			many += 1
			l.beam = move_toward(l.beam, float(l.due), delta / SWAPS)
	var strong := 0.12 + 0.88 * dark
	var beams := 0
	var halos := 0
	var pools := 0
	var own_waits := mine != null and mine.lamps != null # its two have to fit in as well
	var ask: Array[LightWalls.Row] = []
	var asks := _walls.idle()
	for r in lit:
		var l := r.lamps
		if l.walls != null and asks and (l.beam > 0.0 or l.due or not l.walls.ready or (_frame + r.eid) % 3 == 0):
			_ask(l.walls, r)
			ask.append(l.walls)
		var ready := l.walls != null and l.walls.ready
		if not ready:
			l.beam = 0.0
		elif l.due and l.beam <= 0.0 and many < most:
			many += 1
			# At once if none of it was in the picture until now.
			l.beam = 1.0 if l.fresh else minf(delta / SWAPS, 1.0)
		l.fresh = l.worth <= 0.0 or not ready
		var off := r.pos.distance_to(from)
		var b := r.shown_basis
		var at := _middle(r)
		var lamp := CarShape.lamp_at(r.model)
		# Nothing begins or ends where cars do: at that distance they do not shine yet.
		var shines := l.on * (1.0 - smoothstep(REACH * 0.8, REACH * 0.98, off))
		if l.beam > 0.0 and beams < BEAMS - (2 if own_waits and r != mine else 0):
			var down := (b * Vector3(0, -0.035, -1)).normalized()
			# One's own car has two, for the others one that is as wide does.
			own_waits = own_waits and r != mine
			if r == mine and most > SHARE[0]:
				for s: float in [-1.0, 1.0]:
					var p := at + b * (lamp * Vector3(s, 1, 1))
					var out := (down + b.x * s * 0.035).normalized()
					_at[beams] = Vector4(p.x, p.y, p.z, 0.22 + l.walls.row * 4.0)
					_to[beams] = Vector4(out.x, out.y, out.z, 2.4 * l.on)
					_from[beams] = l.walls.from
					beams += 1
			else:
				var p := at + b * (lamp * Vector3(0, 1, 1))
				_at[beams] = Vector4(p.x, p.y, p.z, CarDB.HALF_WIDE[r.model] + l.walls.row * 4.0)
				_to[beams] = Vector4(down.x, down.y, down.z, 3.4 * l.beam * shines)
				_from[beams] = l.walls.from
				beams += 1
		if ready and l.beam < 1.0 and l.worth > 0.0 and dark > 0.02 and b.y.y > 0.7 and pools < MOST:
			var flat := Vector3(-b.z.x, 0.0, -b.z.z).normalized()
			var p := at + b * Vector3(0, 0, -CarDB.HALF_LONG[r.model])
			_pools.set_instance_transform(pools, Transform3D(Basis(Vector3(-flat.z, 0, flat.x), Vector3.UP, -flat), p))
			_pools.set_instance_color(pools, Color(l.walls.bends.x, l.walls.bends.y, l.walls.bends.z, strong * dark * shines * (1.0 - l.beam)))
			# Where it was when its walls were worked out, seen from here.
			var was := l.walls.from
			var back := Vector2(was.x - p.x, was.y - p.z)
			var turned := atan2(was.z * -flat.z + was.w * flat.x, was.z * flat.x + was.w * flat.z)
			_pools.set_instance_custom_data(pools, Color(back.x * -flat.z + back.y * flat.x, back.x * flat.x + back.y * flat.z, turned, l.walls.row))
			pools += 1
		# The glare: the more one looks into the lamps the stronger, and never too small to
		# be seen from afar.
		for back: float in [1.0, -1.0]:
			var one := CarShape.lamp_at(r.model) if back > 0.0 else CarShape.tail_at(r.model)
			var towards := (from - at).normalized().dot(-b.z) * back
			if towards < 0.03 or r == mine and back < 0.0 or halos + 2 > MOST * 2:
				continue
			var big := (0.3 if back > 0.0 else 0.2) + off * (0.0105 if back > 0.0 else 0.0055)
			var how := strong * shines * smoothstep(0.03, 0.2, towards) * (pow(towards, 1.5) * 0.85 if back > 0.0 else 0.4 * towards)
			for s: float in [-1.0, 1.0]:
				_halos.set_instance_transform(halos, Transform3D(Basis.from_scale(Vector3.ONE * big), at + b * (one * Vector3(s, 1, 1))))
				_halos.set_instance_color(halos, Color(1.0, 0.93, 0.8, how) if back > 0.0 else Color(1.0, 0.08, 0.04, how))
				halos += 1
	if asks and not ask.is_empty():
		_walls.work_out(ask)
	_halos.visible_instance_count = halos
	_pools.visible_instance_count = pools
	RenderingServer.global_shader_parameter_set("beam", Vector4(beams, strong, 0, 0))
	if beams > 0:
		for called in LIT:
			var m := Looks.material(called)
			m.set_shader_parameter("beam_at", _at)
			m.set_shader_parameter("beam_to", _to)
			m.set_shader_parameter("beam_from", _from)
			m.set_shader_parameter("light_walls", _walls.tex)


## Its lamps are out, or it has gone.
func drop(r: Remote) -> void:
	if r.lamps != null and r.lamps.walls != null:
		_walls.give_back(r.lamps.walls)
	r.lamps = null


## What stands in the way of the light of this one from where it is now?
static func _ask(w: LightWalls.Row, r: Remote) -> void:
	var b := r.shown_basis
	var at := _middle(r)
	w.at = at + b * (CarShape.lamp_at(r.model) * Vector3(0, 1, 1))
	w.low = at.y
	var ahead := Vector2(-b.z.x, -b.z.z)
	w.way = ahead.normalized() if ahead.length_squared() > 0.0001 else Vector2(0.0, -1.0)


static func _middle(r: Remote) -> Vector3:
	return Vector3(r.pos.x, r.node.position.y if r.node != null else r.pos.y, r.pos.z)


## How much of the picture the light of a car falls on, and how brightly. `at` and `ahead`
## are where the car is and points, as the camera sees it; `wide` and `tall` how far the
## picture reaches to the side and up, a metre away.
static func _worth(at: Vector3, ahead: Vector3, wide: float, tall: float) -> float:
	var sum := 0.0
	var slant_x := sqrt(1.0 + wide * wide)
	var slant_y := sqrt(1.0 + tall * tall)
	for k in ALONG.size():
		var p := at + ahead * ALONG[k]
		var r := WIDE[k]
		if p.z < r and absf(p.x) + p.z * wide < r * slant_x and absf(p.y) + p.z * tall < r * slant_y:
			sum += STRONG[k] * minf(r * r / maxf(p.length_squared(), 0.01), 1.0)
	return sum


## Whether houses or hills hide the light of a car. One car has its turn each frame.
func _look_about(lit: Array[Remote], from: Vector3) -> void:
	for k in lit.size():
		_asks = (_asks + 1) % lit.size()
		var r := lit[_asks]
		if r.lamps.worth <= 0.0:
			continue
		var plan := Island.get_it()
		var at := r.pos + Vector3(0, 1.3, 0)
		r.lamps.clear = r.pos.distance_squared_to(from) < 900.0 or plan.clear(from, at) or plan.clear(from, at - r.shown_basis.z * 12.0)
		break

