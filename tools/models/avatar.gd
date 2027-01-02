extends RefCounted
## One of the people of the Microsoft Rocketbox library, read from its file and put into the
## pose person.gdshader starts from: 1.78 m tall, looking along -Z, straight legs, and the arms
## held off the body the way theirs are. All men of that library have the same bones, and so
## have all women, and their joints end up where the game has everybody's.

enum { TORSO, HEAD, ARM_L, ARM_R, LEG_L, LEG_R }

# Where the game has the joints, see person.gdshader and client/body_kit.gd.
const HIP := Vector3(0.092, 0.93, 0.0)
const SHOULDER := Vector3(0.185, 1.44, 0.0)
const KNEE := 0.49
const ANKLE := 0.09
const NECK := 1.50
const UPPER := 0.285
const FORE := 0.26
## Which way the right arm goes from the shoulder and from the elbow; the left one is its mirror image.
const ALONG_UPPER := Vector3(0.7208, -0.6928, -0.0210)
const ALONG_FORE := Vector3(0.6344, -0.6787, -0.3689)

## The corners of one of the materials it has.
class Layer:
	var name := ""
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()
	var limb := PackedInt32Array()
	## How much of a corner goes with the chest and not with the limb, how much of the rest with
	## its lower half, with the hand or foot, and how far along a finger it is. Of the head it is
	## how much turns with it.
	var goes := PackedColorArray()

	## Which corners hang together in the picture, by number, the largest first.
	var island := PackedInt32Array()
	var islands: Array[Dictionary] = []

	func find_islands() -> void:
		var known := {}
		var up := PackedInt32Array()
		var id := PackedInt32Array()
		id.resize(v.size())
		for i in v.size():
			var key := [Vector3i((v[i] * 20000.0).round()), Vector2i((uv[i] * 8192.0).round())]
			if not known.has(key):
				known[key] = up.size()
				up.append(up.size())
			id[i] = known[key]
		for t in range(0, idx.size(), 3):
			for k in 2:
				var a := id[idx[t]]
				while up[a] != a:
					a = up[a]
				var b := id[idx[t + 1 + k]]
				while up[b] != b:
					up[b] = up[up[b]]
					b = up[b]
				up[b] = a
		var of := {}
		island.resize(v.size())
		for i in v.size():
			var a := id[i]
			while up[a] != a:
				a = up[a]
			if not of.has(a):
				of[a] = islands.size()
				islands.append({many = 0, box = AABB(v[i], Vector3.ZERO), on = Rect2(uv[i], Vector2.ZERO), number = islands.size()})
			island[i] = of[a]
			var q: Dictionary = islands[of[a]]
			q.box = (q.box as AABB).expand(v[i])
			q.on = (q.on as Rect2).expand(uv[i])
		for t in range(0, idx.size(), 3):
			islands[island[idx[t]]].many += 1


var skins := {} ## a Layer by "body", "head", "opacity" and so on
var pictures := {} ## where the picture of each lies
var woman := false
var called := ""

var _joint := {} ## where each bone begins, the way they are


func _init(folder: String, whose: String) -> void:
	called = whose
	woman = "Female" in called
	var at := folder.path_join(called)
	var doc := FBXDocument.new()
	var st := FBXState.new()
	if doc.append_from_file(at.path_join(called + ".fbx"), st) != OK:
		push_error("Nobody called " + called)
		return
	var root := doc.generate_scene(st)
	var bones: Skeleton3D = root.find_children("*", "Skeleton3D", true, false)[0]
	for b in bones.get_bone_count():
		_joint[bones.get_bone_name(b).trim_prefix("Bip01 ").strip_edges()] = _turned(bones.get_bone_global_rest(b).origin)
	for node: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		var binds: Array[Transform3D] = []
		var moves: Array[Transform3D] = []
		var names := PackedStringArray()
		for k in node.skin.get_bind_count():
			var b := node.skin.get_bind_bone(k)
			if b < 0:
				b = bones.find_bone(node.skin.get_bind_name(k))
			binds.append(bones.get_bone_global_rest(b) * node.skin.get_bind_pose(k))
			names.append(bones.get_bone_name(b).trim_prefix("Bip01 ").strip_edges())
			moves.append(_move(names[-1]))
		for s in node.mesh.get_surface_count():
			var mat: String = node.mesh.surface_get_material(s).resource_name
			var skin := _skin(node.mesh.surface_get_arrays(s), binds, moves, names)
			skin.name = mat.get_slice("_", mat.get_slice_count("_") - 1)
			skins[skin.name] = skin
			pictures[skin.name] = at.path_join(mat + "_color.tga")
			if not FileAccess.file_exists(pictures[skin.name]): # what soldiers wear is there in several colours
				pictures[skin.name] = at.path_join(mat + "_color_acu.tga")
	root.free()


## They look along +Z, and here everybody looks along -Z.
static func _turned(p: Vector3) -> Vector3:
	return Vector3(-p.x, p.y, -p.z)


func _skin(a: Array, binds: Array[Transform3D], moves: Array[Transform3D], names: PackedStringArray) -> Layer:
	var o := Layer.new()
	o.v = a[Mesh.ARRAY_VERTEX]
	o.n = a[Mesh.ARRAY_NORMAL]
	o.uv = a[Mesh.ARRAY_TEX_UV]
	o.idx = a[Mesh.ARRAY_INDEX]
	var bones: PackedInt32Array = a[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
	var each := bones.size() / o.v.size()
	for i in o.v.size():
		var p := Vector3.ZERO
		var n := Vector3.ZERO
		var share := PackedFloat32Array([0, 0, 0, 0, 0, 0])
		var low := 0.0
		var end := 0.0
		var curl := 0.0
		var all := 0.0
		for k in each:
			var w := weights[i * each + k]
			if w <= 0.0:
				continue
			var b := bones[i * each + k]
			var here := _turned(binds[b] * o.v[i])
			p += moves[b] * here * w
			var out := binds[b].basis * o.n[i]
			n += moves[b].basis.orthonormalized() * _turned(out) * w
			all += w
			var q := _part(names[b])
			share[int(q.x)] += w
			low += w * q.y
			end += w * q.z
			curl += w * q.w
		o.v[i] = p / all
		o.n[i] = n.normalized()
		var limb := TORSO
		for k in range(1, 6):
			if share[k] > maxf(share[limb] if limb != TORSO else 0.0, 0.01 * all):
				limb = k
		o.limb.append(limb)
		if limb == HEAD: # the neck goes half the way
			o.goes.append(Color(0, minf(low / all, 1.0), 0, 0))
		elif limb == TORSO:
			o.goes.append(Color(1, 0, 0, 0))
		else:
			var mine := share[limb]
			var upper := maxf(mine - low - end, 0.0)
			o.goes.append(Color(clampf(1.0 - mine / all, 0.0, 1.0), low / maxf(low + upper, 0.0001), end / mine, curl / maxf(end, 0.0001) if end > 0.0 else 0.0))
	o.find_islands()
	return o


## The limb a bone belongs to, and if it is its lower half, its end, and how far along a finger.
static func _part(bone: String) -> Vector4:
	if bone == "Neck":
		return Vector4(HEAD, 0.45, 0, 0)
	var side := bone.left(2)
	var what := bone.substr(2)
	if side in ["L ", "R "]:
		var left := side == "L "
		if what == "UpperArm":
			return Vector4(ARM_L if left else ARM_R, 0, 0, 0)
		if what == "Forearm":
			return Vector4(ARM_L if left else ARM_R, 1, 0, 0)
		if what == "Hand" or what.begins_with("Finger"):
			var curl := 0.0
			if what.length() > 6: # and the thumb counts down, for it goes its own way
				curl = 0.4 if what.length() == 7 else 0.75 if what[7] == "1" else 1.0
				curl *= -1.0 if what[6] == "0" else 1.0
			return Vector4(ARM_L if left else ARM_R, 0, 1, curl)
		if what == "Thigh":
			return Vector4(LEG_L if left else LEG_R, 0, 0, 0)
		if what == "Calf":
			return Vector4(LEG_L if left else LEG_R, 1, 0, 0)
		if what.begins_with("Foot") or what.begins_with("Toe"):
			return Vector4(LEG_L if left else LEG_R, 0, 1, 0)
	if bone in ["Pelvis", "Spine", "Spine1", "Spine2", "L Clavicle", "R Clavicle", ""] or bone == "Bip01":
		return Vector4(TORSO, 0, 0, 0)
	return Vector4(HEAD, 1, 0, 0) # the head and all that moves in a face


## Where everything goes that hangs on a bone.
func _move(bone: String) -> Transform3D:
	var left := bone.begins_with("L ")
	var side := "L " if left else "R "
	var over := Vector3(-1.0 if left else 1.0, 1, 1)
	var what := bone.substr(2) if bone.left(2) in ["L ", "R "] else ""
	var shoulder: Vector3 = _joint[side + "UpperArm"]
	var elbow: Vector3 = _joint[side + "Forearm"]
	var wrist: Vector3 = _joint[side + "Hand"]
	var hip: Vector3 = _joint[side + "Thigh"]
	var knee: Vector3 = _joint[side + "Calf"]
	var ankle: Vector3 = _joint[side + "Foot"]
	if what in ["UpperArm", "Forearm", "Hand"] or what.begins_with("Finger"):
		var to := SHOULDER * over
		var u := ALONG_UPPER.normalized() * over
		var f := ALONG_FORE.normalized() * over
		var hinge := u.cross(f).normalized()
		var was := (elbow - shoulder).cross(wrist - elbow).normalized()
		if what == "UpperArm":
			return _bone(shoulder, elbow, was, to, to + u * UPPER, hinge)
		to += u * UPPER
		if what == "Forearm":
			return _bone(elbow, wrist, was, to, to + f * FORE, hinge)
		to += f * FORE
		# The hand is straight on from the arm, the thumb in front and the palm to the thigh.
		var middle: Vector3 = _joint[side + "Finger2"]
		var along := (middle - wrist).normalized()
		var over_it: Vector3 = _joint[side + "Finger1"] - _joint[side + "Finger4"]
		var ahead := Vector3(0, 0, -1)
		return _bone(wrist, middle, over_it - along * over_it.dot(along), to, to + f * 0.095, ahead - f * ahead.dot(f))
	if what == "Thigh":
		return _straight(hip, knee, HIP * over, Vector3(HIP.x * over.x, KNEE, 0))
	if what == "Calf":
		return _straight(knee, ankle, Vector3(HIP.x * over.x, KNEE, 0), Vector3(HIP.x * over.x, ANKLE, 0))
	if what == "Foot" or what.begins_with("Toe"):
		var toe: Vector3 = _joint[side + "Toe0"]
		var turn := Basis(Vector3.UP, -atan2(-(toe.x - ankle.x), -(toe.z - ankle.z)))
		var flat := Basis.from_scale(Vector3(1, ANKLE / ankle.y, 1))
		return Transform3D(flat * turn, Vector3(HIP.x * over.x, ANKLE, 0) - flat * turn * ankle)
	# The trunk is made as high as the game has it, brought upright and a little narrower or wider.
	var pelvis: Vector3 = _joint["Pelvis"]
	var neck: Vector3 = _joint["Neck"]
	var up := func(y: float) -> float:
		if y < shoulder.y:
			return remap(y, pelvis.y, shoulder.y, HIP.y, SHOULDER.y)
		return remap(y, shoulder.y, neck.y, SHOULDER.y, NECK)
	var back := func(y: float) -> float:
		if y < pelvis.y:
			return 0.0
		if y < shoulder.y:
			return remap(y, pelvis.y, shoulder.y, 0.0, -shoulder.z)
		return remap(y, shoulder.y, neck.y, -shoulder.z, -neck.z)
	if bone in ["Neck", "Head"] or _part(bone).x == HEAD:
		return Transform3D(Basis.IDENTITY, Vector3(0, NECK - neck.y, -neck.z))
	var here: Vector3 = _joint.get(bone, pelvis)
	var wide := 1.0
	var k := SHOULDER.x / absf(shoulder.x)
	if what == "Clavicle":
		wide = k
		here.y = shoulder.y
	elif bone == "Spine2":
		wide = lerpf(1.0, k, 0.55)
	elif bone == "Spine1":
		wide = lerpf(1.0, k, 0.25)
	return Transform3D(Basis.from_scale(Vector3(wide, 1, 1)), Vector3(0, up.call(here.y) - here.y, back.call(here.y)))


## From one bone to another, with what is across it, as long as that one is.
static func _bone(a: Vector3, b: Vector3, across: Vector3, to_a: Vector3, to_b: Vector3, to_across: Vector3) -> Transform3D:
	var from := _frame(b - a, across)
	var to := _frame(to_b - to_a, to_across)
	var long := to_a.distance_to(to_b) / a.distance_to(b)
	var basis := to * Basis.from_scale(Vector3(1, long, 1)) * from.transposed()
	return Transform3D(basis, to_a - basis * a)


static func _frame(along: Vector3, across: Vector3) -> Basis:
	var y := along.normalized()
	var x := (across - y * across.dot(y)).normalized()
	return Basis(x, y, x.cross(y))


## The shortest way to turn it.
static func _straight(a: Vector3, b: Vector3, to_a: Vector3, to_b: Vector3) -> Transform3D:
	var turn := Basis(Quaternion((b - a).normalized(), (to_b - to_a).normalized()))
	var y := (to_b - to_a).normalized()
	var long := to_a.distance_to(to_b) / a.distance_to(b) - 1.0
	var stretch := Basis(Vector3.RIGHT + y * y.x * long, Vector3.UP + y * y.y * long, Vector3.BACK + y * y.z * long)
	return Transform3D(stretch * turn, to_a - stretch * turn * a)
