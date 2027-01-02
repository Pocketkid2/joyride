extends SceneTree
## How people walk, run and stand, from recordings of real ones: writes client/models/moves.bin.
##
## Microsoft Rocketbox comes with a library of them (MIT license, see CREDITS.md). Each is a skeleton that
## walks along. What the game needs of that is how hips, chest and head are turned at each moment of a
## stride, and where feet and hands are: knees and elbows follow from that, see person.gdshaderinc.
##
## It becomes a picture: across it goes a stride, which begins when the heel of the left foot comes down,
## and each recording has ROWS lines of four numbers, in metres and radians of somebody as tall as in the game
## who looks along -Z:
##   0  how far the hips are to the right, up and back from where they are on somebody who stands; turned to the left
##   1  the hips: lean back, to the side; the chest: leans back, to the side
##   2  the chest: turned to the left; the head: looks up, to the left, to the side
##   3  left foot: to the right, above the ground, ahead as a part of the stride, toes up (see Foot)
##   4  right foot
##   5  left wrist from the shoulder, as the chest has it; the length of the stride in metres, or of the recording in seconds
##   6  right wrist
##   7  which way the left elbow points
##   8  the right one
##
##     tools/models.sh moves FOLDER        FOLDER is where tools/models/get_people.py has put them

const WIDTH := 64
const ROWS := 9
const FINE := 256 ## so often it is looked at

## The same for men and women: four ways to walk, in a hurry, running, running as fast as one can, and two to stand there.
const CLIPS: Array[String] = ["walk_neutral", "walk_neutral_01", "walk_cool_01", "walk_stroll_01", "walk_fast_01", "run_neutral", "run_fast_01", "idle_neutral_01", "idle_breathe_02"]
const STANDS := 7 ## the first of those

const THIGH_SHIN := 0.84 ## as in person.gdshaderinc
const ARM := 0.545
const HIP_Y := 0.93
const ANKLE := 0.09
const HEEL := 0.055 ## so far behind the ankle the foot turns about, if the toes point up
const BALL := 0.125 ## and so far ahead of it, if they point down

var _bind: Array[Dictionary] = []
var _ankle: Array[float] = []


func _init() -> void:
	var folder := OS.get_environment("FOLDER")
	var img := Image.create_empty(WIDTH, CLIPS.size() * 2 * ROWS, false, Image.FORMAT_RGBAH)
	for sex in 2:
		var who: String = ["Male_Adult_01", "Female_Adult_01"][sex]
		var n := _load(folder.path_join("%s/%s.fbx" % [who, who]))
		_bind.append(_bones(n, -1.0))
		n.free()
		for k in CLIPS.size():
			_clip(img, sex, k, folder.path_join("moves/%s_%s.max.fbx" % ["mf"[sex], CLIPS[k]]))
	var f := FileAccess.open("res://client/models/moves.bin", FileAccess.WRITE)
	f.store_buffer(img.get_data().compress(FileAccess.COMPRESSION_ZSTD))
	print("%d x %d, %.0f kB" % [img.get_width(), img.get_height(), f.get_length() / 1e3])
	quit()


func _load(path: String) -> Node:
	var d := FBXDocument.new()
	var s := FBXState.new()
	if d.append_from_file(path, s) != OK:
		push_error("Cannot read " + path)
		return null
	return d.generate_scene(s, 60.0)


## Where all bones are after that many seconds, or before anybody has moved them. As the game has it: they look along -Z.
func _bones(n: Node, t: float) -> Dictionary:
	var sk: Skeleton3D = n.find_children("*", "Skeleton3D", true, false)[0]
	var loc: Array[Transform3D] = []
	for b in sk.get_bone_count():
		loc.append(sk.get_bone_rest(b))
	if t >= 0.0:
		var ap: AnimationPlayer = n.find_children("*", "AnimationPlayer", true, false)[0]
		var an := ap.get_animation(ap.get_animation_list()[0])
		for k in an.get_track_count():
			var b := sk.find_bone(an.track_get_path(k).get_concatenated_subnames())
			if b < 0:
				continue
			match an.track_get_type(k):
				Animation.TYPE_POSITION_3D:
					loc[b].origin = an.position_track_interpolate(k, t)
				Animation.TYPE_ROTATION_3D:
					loc[b].basis = Basis(an.rotation_track_interpolate(k, t))
	var o := {}
	var all: Array[Transform3D] = []
	var round_ := Transform3D(Basis(Vector3.UP, PI))
	for b in sk.get_bone_count():
		var p := sk.get_bone_parent(b)
		all.append(loc[b] if p < 0 else all[p] * loc[b])
		o[sk.get_bone_name(b).replace("Bip01 ", "")] = round_ * all[b]
	return o


## A basis from where things are: across from the left to the right, and up.
func _by(left: Vector3, right: Vector3, up: Vector3) -> Basis:
	var y := up.normalized()
	var x := (right - left)
	x = (x - y * x.dot(y)).normalized()
	return Basis(x, y, x.cross(y))


func _trunk(p: Dictionary) -> Basis:
	return _by(p["L UpperArm"].origin, p["R UpperArm"].origin, (p["L UpperArm"].origin + p["R UpperArm"].origin) * 0.5 - p["Spine"].origin)


func _pelvis(p: Dictionary) -> Basis:
	return p["Pelvis"].basis.orthonormalized()


## How it is turned as the game says it: to the left, back, to the side, one after the other.
func _angles(b: Basis) -> Vector3:
	var e := b.get_euler(EULER_ORDER_YXZ)
	return Vector3(e.y, e.x, e.z)


## Where the ankle is from where it would be if the foot were flat: behind and above, see BALL.
func _rolled(up: float) -> Vector2:
	if up >= 0.0:
		return Vector2(-HEEL + HEEL * cos(up) - ANKLE * sin(up), HEEL * sin(up) + ANKLE * cos(up))
	return Vector2(BALL - BALL * cos(up) + ANKLE * sin(-up), BALL * sin(-up) + ANKLE * cos(up))


func _clip(img: Image, sex: int, k: int, path: String) -> void:
	var n := _load(path)
	var ap: AnimationPlayer = n.find_children("*", "AnimationPlayer", true, false)[0]
	var long := ap.get_animation(ap.get_animation_list()[0]).length
	var b := _bind[sex]
	var legs: float = THIGH_SHIN / (b["L Thigh"].origin.distance_to(b["L Calf"].origin) + b["L Calf"].origin.distance_to(b["L Foot"].origin))
	var arms: float = ARM / (b["L UpperArm"].origin.distance_to(b["L Forearm"].origin) + b["L Forearm"].origin.distance_to(b["L Hand"].origin))
	var flat: float = b["L Foot"].origin.y
	var p: Array[Dictionary] = []
	for i in FINE + 1:
		p.append(_bones(n, long * i / FINE))
	n.free()
	var goes: Vector3 = (p[FINE]["L Foot"].origin - p[0]["L Foot"].origin + p[FINE]["R Foot"].origin - p[0]["R Foot"].origin) * 0.5
	var stride := -goes.z * legs
	var stands := k >= STANDS
	if stands:
		goes = Vector3.ZERO
	# Hips and feet go along with somebody who goes at the same speed all the time.
	var middle := Vector3.ZERO
	for i in FINE:
		middle += ((p[i]["L Thigh"].origin + p[i]["R Thigh"].origin) * 0.5 - goes * i / FINE) / FINE
	var feet: Array[PackedVector4Array] = []
	var ahead_at: Array[float] = [] ## when each foot is as far ahead as it gets, as a part of it all
	for side in 2:
		var name_: String = ["L Foot", "R Foot"][side]
		var was: Basis = b[name_].basis.orthonormalized()
		var f := PackedVector4Array()
		for i in FINE:
			var at: Vector3 = (p[i][name_].origin - goes * i / FINE - middle) * legs
			var ahead: Vector3 = p[i][name_].basis.orthonormalized() * was.transposed() * Vector3(0, 0, -1)
			var up := asin(clampf(ahead.y, -1.0, 1.0))
			var y: float = (p[i][name_].origin.y - flat) * legs + ANKLE
			var off := _rolled(up)
			f.append(Vector4(at.x, y - off.y, -at.z - off.x, up))
		feet.append(f)
	for side in 2:
		if not stands:
			_plant(feet[side], stride, "%s_%s %s" % ["mf"[sex], CLIPS[k], "LR"[side]])
		var far := 0
		for i in FINE:
			if feet[side][i].z > feet[side][far].z:
				far = i
		ahead_at.append(float(far) / FINE)
	# A stride begins with the left foot. Nobody walks quite evenly, so the right one has a say as well.
	var first := 0 if stands else posmod(roundi((ahead_at[0] + wrapf(ahead_at[1] - 0.5 - ahead_at[0], -0.5, 0.5) * 0.5 + 0.03) * FINE), FINE)
	var chest0 := _trunk(b)
	var hips0 := _pelvis(b)
	var head0: Basis = b["Head"].basis.orthonormalized()
	var rows: Array[PackedVector4Array] = []
	for r in ROWS:
		rows.append(PackedVector4Array())
	for i in FINE:
		var q := p[i]
		var mid: Vector3 = (q["L Thigh"].origin + q["R Thigh"].origin) * 0.5
		var at: Vector3 = (mid - goes * i / FINE - middle) * legs
		var hips := _angles(_pelvis(q) * hips0.transposed())
		var high := _trunk(q) * chest0.transposed()
		var chest := _angles(high)
		var head := _angles(q["Head"].basis.orthonormalized() * head0.transposed())
		rows[0].append(Vector4(at.x, (mid.y - flat) * legs + ANKLE - HIP_Y, at.z, hips.x))
		rows[1].append(Vector4(hips.y, hips.z, chest.y, chest.z))
		rows[2].append(Vector4(chest.x, head.y, head.x, head.z))
		for side in 2:
			var s := "LR"[side]
			var f := feet[side][i]
			if not stands:
				f.z /= stride
			rows[3 + side].append(f)
			var from: Vector3 = q[s + " UpperArm"].origin
			var hand: Vector3 = high.transposed() * (q[s + " Hand"].origin - from) * arms
			var elbow: Vector3 = high.transposed() * (q[s + " Forearm"].origin - from) * arms
			rows[5 + side].append(Vector4(hand.x, hand.y, hand.z, long if stands else stride))
			var d := hand.normalized()
			var out := elbow - d * elbow.dot(d)
			var usual := Vector3(0.45 * (side * 2 - 1), -0.25, 0.85)
			usual = (usual - d * usual.dot(d)).normalized()
			out = out + usual * maxf(0.03 - out.length(), 0.0) # (as good as straight, it could be any way)
			out = out.normalized()
			rows[7 + side].append(Vector4(out.x, out.y, out.z, 0.0))
	# Nobody goes on looking aside, or sits crooked on their own hips.
	for what: Vector2i in [Vector2i(0, 0), Vector2i(0, 3), Vector2i(1, 0), Vector2i(1, 1), Vector2i(1, 3), Vector2i(2, 0), Vector2i(2, 1), Vector2i(2, 2), Vector2i(2, 3)]:
		var mean := 0.0
		for v in rows[what.x]:
			mean += v[what.y] / FINE
		for i in FINE:
			rows[what.x][i][what.y] -= mean
	# How the hips are turned without moving says nothing about ours, so they go along with the chest.
	var leans := 0.0
	for v in rows[1]:
		leans += v.z / FINE
	for i in FINE:
		rows[1][i].x += leans * 0.45
	var line := (sex * CLIPS.size() + k) * ROWS
	for r in ROWS:
		for x in WIDTH:
			var v := rows[r][(first + x * FINE / WIDTH) % FINE]
			img.set_pixel(x, line + r, Color(v.x, v.y, v.z, v.w))
	_tell("%s_%s" % ["mf"[sex], CLIPS[k]], rows, long, stride, fposmod(ahead_at[1] - ahead_at[0], 1.0))


## A foot that is down stays where it is: recordings slide a little.
func _plant(f: PackedVector4Array, stride: float, whose: String) -> void:
	# Where it is on the ground is where the sole is low and goes back as fast as the body goes ahead.
	var on := PackedByteArray()
	var least := INF
	for v in f:
		least = minf(least, v.y)
	for i in FINE:
		var v := (f[(i + 2) % FINE].z - f[posmod(i - 2, FINE)].z) * FINE / 4.0
		on.append(int(absf(v + stride) < stride * 0.45 and f[i].y < least + 0.035))
	var best := 0
	var from := 0
	for i in FINE:
		if on[i] and not on[posmod(i - 1, FINE)]:
			var n := 0
			while n < FINE and on[(i + n) % FINE]:
				n += 1
			if n > best:
				best = n
				from = i
	# There it is to be at one place, and on the ground. In the air it goes from one to the next as it did.
	var at := 0.0
	for j in range(best / 4, best * 3 / 4):
		var i := (from + j) % FINE
		at += (f[i].z + stride * j / FINE) / (best * 3 / 4 - best / 4)
	var off := PackedVector2Array()
	for j in best:
		var v := f[(from + j) % FINE]
		off.append(Vector2(at - stride * j / FINE - v.z, -v.y))
	var most := 0.0
	for j in FINE:
		var i := (from + j) % FINE
		var by: Vector2
		if j < best:
			by = off[j]
		else:
			by = off[best - 1].lerp(off[0], smoothstep(0.0, 1.0, float(j - best + 1) / (FINE - best + 1)))
		most = maxf(most, by.length())
		f[i].z += by.x
		# On its way ahead it scrapes along nowhere.
		f[i].y = maxf(f[i].y + by.y, 0.0 if j < best else 0.030 * sin(PI * float(j - best + 1) / (FINE - best + 1)))
	print("   %s is down from %.2f for %.2f, moved by %.3f at most" % [whose, float(from) / FINE, float(best) / FINE, most])


func _tell(whose: String, rows: Array[PackedVector4Array], long: float, stride: float, after: float) -> void:
	var text := "%-20s %.2f s, %.2f m, right foot after %.2f |" % [whose, long, stride, after]
	for what: Array in [["hips x", 0, 0], ["y", 0, 1], ["z", 0, 2], ["yaw", 0, 3], ["pitch", 1, 0], ["roll", 1, 1], ["chest pitch", 1, 2], ["roll", 1, 3], ["yaw", 2, 0], ["head pitch", 2, 1], ["foot x", 3, 0], ["y", 3, 1], ["z", 3, 2], ["up", 3, 3], ["hand x", 6, 0], ["y", 6, 1], ["z", 6, 2]]:
		var low := INF
		var high := -INF
		for v in rows[what[1]]:
			low = minf(low, v[what[2]])
			high = maxf(high, v[what[2]])
		text += " %s %.2f..%.2f" % [what[0], low, high]
	print(text)
