extends RefCounted
## MakeHuman's body (CC0), of which the game takes nothing but numbers: how far each place of it
## moves if somebody is heavier, stronger, or has a longer nose. tools/models/shapes.gd has the
## people of the game move in the same way. Only the data is used, read by a script of our own.
##
## What comes out of it has the joints where the game has everybody's, in metres, looks along -Z,
## and is always a grown person.

const SKIN := 13380 ## so many corners are of the body itself, and the rest of things to help

var folder := ""
var base := PackedVector3Array()
var joints := {} ## the corners round each joint, by name
var bones := {}
var order: Array[String] = [] ## of the bones, whoever holds another one first
var hangs: Array[Array] = [] ## for each corner on which bones it hangs, and how much

var _targets := {}
var _how: Array[Callable] = [] ## what to do with a place that hangs on a bone


func _init(from: String) -> void:
	folder = from
	var group := ""
	for l in FileAccess.get_file_as_string(folder + "/base.obj").split("\n"):
		if l.begins_with("v "):
			var p := l.split(" ", false)
			base.append(Vector3(float(p[1]), float(p[2]), float(p[3])))
		elif l.begins_with("g "):
			group = l.substr(2).strip_edges()
		elif l.begins_with("f ") and group.begins_with("joint"):
			if not joints.has(group):
				joints[group] = {}
			for c in l.substr(2).split(" ", false):
				joints[group][int(c.get_slice("/", 0)) - 1] = true
	var rig: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(folder + "/rig.game_engine.json"))
	bones = rig.get("bones", rig)
	while order.size() < bones.size():
		for b: String in bones:
			if not b in order and (bones[b].parent == "" or bones[b].parent in order):
				order.append(b)
	hangs.resize(base.size())
	for i in base.size():
		hangs[i] = []
	var weights: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(folder + "/weights.game_engine.json")).weights
	for b: String in weights:
		for p: Array in weights[b]:
			hangs[int(p[0])].append([order.find(b), float(p[1])])


## Which places belong to an arm.
func arms() -> PackedByteArray:
	var o := PackedByteArray()
	o.resize(SKIN)
	for i in SKIN:
		var mine := 0.0
		var all := 0.0
		for w: Array in hangs[i]:
			var called: String = order[w[0]]
			all += w[1]
			if called.contains("arm_") or called.contains("hand") or called.contains("_0") and not called.begins_with("spine") and not called.begins_with("neck"):
				mine += w[1]
		o[i] = int(mine > all * 0.5)
	return o


## The body of a man or a woman with so much muscle and weight, from 0 to 1, and with so much of
## each of MakeHuman's sliders for a face; where it hangs is taken from `like`, if there is one,
## so that nothing but the face is another.
func shape(male: bool, muscle: float, weight: float, face := {}, like := PackedVector3Array()) -> PackedVector3Array:
	var v := base.duplicate()
	var sex := "male" if male else "female"
	_add(v, "macrodetails/caucasian-%s-young" % sex, 1.0)
	for m: Array in _three(muscle):
		for w: Array in _three(weight):
			_add(v, "macrodetails/universal-%s-young-%smuscle-%sweight" % [sex, m[0], w[0]], m[1] * w[1])
	for slider: String in face:
		_add(v, slider, face[slider])
	return v


## The same where the game has its joints.
func fitted(v: PackedVector3Array, like: PackedVector3Array) -> PackedVector3Array:
	_seat(like)
	var o := PackedVector3Array()
	for i in SKIN:
		var sum := Vector3.ZERO
		var all := 0.0
		for w: Array in hangs[i]:
			sum += _how[w[0]].call(v[i]) * w[1]
			all += w[1]
		o.append(_turned(sum / all if all > 0.001 else v[i]))
	return o


## And where the middle between its eyes is then.
func eyes(like: PackedVector3Array) -> Vector3:
	_seat(like)
	return _turned(_how[order.find("head")].call((_mid("joint-l-eye", like) + _mid("joint-r-eye", like)) * 0.5))


static func _turned(p: Vector3) -> Vector3:
	return Vector3(-p.x, p.y, -p.z) * 0.1


static func _three(much: float) -> Array:
	if much < 0.5:
		return [["min", 1.0 - much * 2.0], ["average", much * 2.0]]
	return [["average", 2.0 - much * 2.0], ["max", much * 2.0 - 1.0]]


func _add(v: PackedVector3Array, slider: String, much: float) -> void:
	if absf(much) < 0.002:
		return
	if not _targets.has(slider):
		var which := PackedInt32Array()
		var to := PackedVector3Array()
		for l in FileAccess.get_file_as_bytes(folder + "/" + slider.replace("/", "_") + ".target.gz").decompress_dynamic(-1, FileAccess.COMPRESSION_GZIP).get_string_from_utf8().split("\n"):
			if l != "" and l[0] != "#":
				var p := l.split(" ", false)
				which.append(int(p[0]))
				to.append(Vector3(float(p[1]), float(p[2]), float(p[3])))
		_targets[slider] = [which, to]
	var t: Array = _targets[slider]
	for k in t[0].size():
		v[t[0][k]] += t[1][k] * much


func _mid(group: String, v: PackedVector3Array) -> Vector3:
	var sum := Vector3.ZERO
	for i: int in joints[group]:
		sum += v[i]
	return sum / joints[group].size()


func _joint(bone: String, v: PackedVector3Array) -> Vector3:
	var h: Dictionary = bones[bone].head
	match h.strategy:
		"CUBE":
			return _mid(h.cube_name, v)
		"MEAN":
			var sum := Vector3.ZERO
			for i: float in h.vertex_indices:
				sum += v[int(i)]
			return sum / h.vertex_indices.size()
	return v[int(h.vertex_index)]


## How each bone is to be moved so that somebody has the joints of the game. In tenths of metres, and
## x is to their left and z ahead.
func _seat(v: PackedVector3Array) -> void:
	_how.clear()
	var shoulders := (_joint("upperarm_l", v) + _joint("upperarm_r", v)) * 0.5
	var hips := (_joint("thigh_l", v) + _joint("thigh_r", v)) * 0.5
	var high := (14.4 - 9.3) / (shoulders.y - hips.y)
	var crown := -1e9
	for i in SKIN:
		crown = maxf(crown, v[i].y)
	var sole := 1e9
	for i: int in joints["joint-ground"]:
		sole = minf(sole, v[i].y)
	var s := 17.75 / (crown - sole)
	var trunk := func(p: Vector3) -> Vector3:
		var up := (p.y - hips.y) / (shoulders.y - hips.y)
		return Vector3(p.x * s, 9.3 + (p.y - hips.y) * high, (p.z - lerpf(hips.z, shoulders.z, clampf(up, 0.0, 1.0))) * s)
	var head := func(p: Vector3) -> Vector3: return Vector3(p.x * s, 17.75 + (p.y - crown) * s, (p.z - shoulders.z) * s - 0.12)
	var from := _joint("neck_01", v).y - 0.2
	var to := _joint("head", v).y
	var neck := func(p: Vector3) -> Vector3: return (trunk.call(p) as Vector3).lerp(head.call(p), smoothstep(from, to, p.y))
	for bone in order:
		if bone == "head":
			_how.append(head)
		elif bone == "neck_01":
			_how.append(neck)
		elif bone.ends_with("_l") or bone.ends_with("_r"):
			_how.append(_limb(bone, v, s, trunk))
		else:
			_how.append(trunk)


func _limb(bone: String, v: PackedVector3Array, s: float, trunk: Callable) -> Callable:
	var side := bone.right(2)
	var m := 1.0 if side == "_l" else -1.0
	var arm: Array[Vector3] = [_joint("upperarm" + side, v), _joint("lowerarm" + side, v), _joint("hand" + side, v)]
	var arm_to: Array[Vector3] = [Vector3(1.85 * m, 14.4, 0), Vector3(3.9043 * m, 12.4255, 0.0599), Vector3(5.5544 * m, 10.6601, 1.0194)]
	var leg: Array[Vector3] = [_joint("thigh" + side, v), _joint("calf" + side, v), _joint("foot" + side, v)]
	var leg_to: Array[Vector3] = [Vector3(0.92 * m, 9.3, 0), Vector3(0.92 * m, 4.9, 0), Vector3(0.92 * m, 0.9, 0)]
	if bone.begins_with("upperarm"):
		return _bone(arm[0], arm[1], arm_to[0], arm_to[1], s)
	if bone.begins_with("lowerarm"):
		return _bone(arm[1], arm[2], arm_to[1], arm_to[2], s)
	if bone.begins_with("thigh"):
		return _bone(leg[0], leg[1], leg_to[0], leg_to[1], s)
	if bone.begins_with("calf"):
		return _bone(leg[1], leg[2], leg_to[1], leg_to[2], s)
	if bone.begins_with("foot") or bone.begins_with("ball"):
		return func(p: Vector3) -> Vector3: return leg_to[2] + (p - leg[2]) * s
	if bone.begins_with("hand") or bone.contains("_0"):
		var turn := Quaternion((arm[2] - arm[1]).normalized(), (arm_to[2] - arm_to[1]).normalized())
		return func(p: Vector3) -> Vector3: return arm_to[2] + turn * ((p - arm[2]) * s)
	return trunk


static func _bone(a: Vector3, b: Vector3, to_a: Vector3, to_b: Vector3, s: float) -> Callable:
	var along := (b - a).normalized()
	var turn := Quaternion(along, (to_b - to_a).normalized())
	var longer := to_a.distance_to(to_b) / (a.distance_to(b) * s) - 1.0
	return func(p: Vector3) -> Vector3:
		var q := (p - a) * s
		return to_a + turn * (q + along * along.dot(q) * longer)
