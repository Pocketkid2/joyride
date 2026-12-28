class_name Wakes
extends MeshInstance3D
## The white water that boats leave behind them: one mesh for all of them, a band for each
## that widens and fades with time.

const REACH := 280.0 ## metres off
const MOST := 6 ## boats; those further away do without
const KEEPS := 44 ## places of each


## Where one has been.
class Trail:
	var at := PackedVector3Array()
	var side := PackedVector3Array()
	var born := PackedFloat32Array()
	var how := PackedFloat32Array() ## how much foam there is
	var seen := 0


var _of := {} ## number of a boat -> Trail
var _time := 0.0
var _frame := 0
var _mesh := ArrayMesh.new()


func _ready() -> void:
	mesh = _mesh
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3(-400, -20, -400), Vector3(800, 40, 800))


func follow(cars: Array[Remote], eye: Vector3, delta: float) -> void:
	_time += delta
	_frame += 1
	var many := 0
	for r in cars:
		if not CarDB.is_craft(r.model) or CarDB.KIND[r.model] != CarDB.BOAT or r.last == null or r.vel.length_squared() < 1.0:
			continue
		if many >= MOST and not _of.has(r.eid) or r.pos.distance_squared_to(eye) > REACH * REACH or absf(r.pos.y - Island.WATER_Y) > 0.7:
			continue
		many += 1
		if not _of.has(r.eid):
			_of[r.eid] = Trail.new()
		_leave(_of[r.eid], r)
	if _of.is_empty():
		if visible:
			_mesh.clear_surfaces()
			visible = false
		return
	visible = true
	_draw(eye)


func _leave(t: Trail, r: Remote) -> void:
	t.seen = _frame
	var speed := r.vel.length()
	var stern := r.node.transform * Vector3(0, 0, CarDB.HALF_LONG[r.model] * 0.92)
	stern.y = Island.WATER_Y + 0.05
	var n := t.at.size()
	var gap := maxf(0.7, speed * 0.11)
	# The last one goes along with the boat until it is far enough from the one before.
	while n < 2 or t.at[n - 1] != stern and t.at[n - 2].distance_squared_to(stern) > gap * gap:
		t.at.append(stern)
		t.side.append(Vector3.RIGHT)
		t.born.append(_time)
		t.how.append(0.0)
		n += 1
	var way := Vector3(r.vel.x, 0, r.vel.z).normalized()
	t.at[n - 1] = stern
	t.side[n - 1] = Vector3(-way.z, 0, way.x) * CarDB.HALF_WIDE[r.model]
	t.born[n - 1] = _time
	t.how[n - 1] = clampf(speed / 9.0, 0.0, 1.0)
	if n > KEEPS:
		t.at.remove_at(0)
		t.side.remove_at(0)
		t.born.remove_at(0)
		t.how.remove_at(0)


func _draw(eye: Vector3) -> void:
	position = Vector3(snappedf(eye.x, 64.0), 0, snappedf(eye.z, 64.0))
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var idx := PackedInt32Array()
	for eid: int in _of.keys():
		var t: Trail = _of[eid]
		var n := t.at.size()
		if t.seen != _frame and _time - t.born[n - 1] > 6.0:
			_of.erase(eid)
			continue
		var first := v.size()
		for k in n:
			var age := _time - t.born[k]
			var wide := t.side[k].length()
			var span := 3.0 + wide * 1.1
			var grown := t.side[k] * (0.95 + age * (0.35 + 0.9 * t.how[k]) / wide)
			var old := age / span
			v.append(t.at[k] - grown - position)
			v.append(t.at[k] + grown - position)
			uv.append(Vector2(-1, 0))
			uv.append(Vector2(1, 0))
			uv2.append(Vector2(old, t.how[k]))
			uv2.append(Vector2(old, t.how[k]))
			if k > 0 and _time - t.born[k] < span:
				var i := first + k * 2
				idx.append_array([i - 2, i, i - 1, i - 1, i, i + 1])
	_mesh.clear_surfaces()
	if idx.is_empty():
		return
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_TEX_UV2] = uv2
	arrays[Mesh.ARRAY_INDEX] = idx
	_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_mesh.surface_set_material(0, Looks.material("wake"))
