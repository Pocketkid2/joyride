class_name Remote
extends RefCounted
## Something the server tells us about: what it is, where it was at the last few
## snapshots, and the one mesh that shows it.

const KEEP := 8
const GUESS := 15.0 ## ticks one goes on by speed alone when nothing newer has come
const FAR_OFF := 90.0 ## metres from which on nobody can see a wheel turn
const RESTS_AFTER := 90 ## frames without anything new, and a parked car is left alone


## What a snapshot says about one entity.
class Sample:
	var tick := 0
	var eid := 0
	var kind := 0
	var flags := 0
	var pos := Vector3.ZERO
	var vel := Vector3.ZERO
	var yaw := 0.0
	var pitch := 0.0
	var steer := 0.0
	var rot := Quaternion.IDENTITY
	var lies := false ## `rot` says how it lies; otherwise it stands as the road does
	var slot := 0
	var spawns := 0
	var hp := 100
	var slides := false
	var glass := 0
	var car := 0
	var seat := 0


	static func read(r: StreamPeerBuffer, p_tick: int) -> Sample:
		var s := Sample.new()
		s.tick = p_tick
		s.eid = r.get_u16()
		s.flags = r.get_u8()
		s.kind = s.flags & 3
		match s.kind:
			Protocol.PERSON:
				var b := r.get_u8()
				s.slot = b & 15
				s.spawns = b >> 4
				if s.flags & Protocol.P_IN_CAR:
					s.car = r.get_u16()
					s.seat = r.get_u8()
				else:
					s.pos = Protocol.get_pos(r)
					s.yaw = r.get_u8() / 256.0 * TAU
					s.pitch = r.get_8() / 80.0
					var vx := r.get_8() / 10.0
					s.vel = Vector3(vx, 0, r.get_8() / 10.0)
			Protocol.CAR:
				var b := r.get_u8()
				s.hp = b & 127
				s.slides = b & 128 != 0
				s.glass = r.get_u8()
				s.pos = Protocol.get_pos(r)
				var b2 := r.get_u8()
				s.steer = ((b2 & 127) - 64) / 63.0
				s.lies = b2 & 128 != 0
				if s.lies:
					s.rot = Protocol.get_rot(r)
					var back := s.rot * Vector3.BACK
					s.yaw = atan2(back.x, back.z)
				else:
					s.yaw = r.get_u16() / 65536.0 * TAU
				var vx := r.get_16() / 200.0
				s.vel = Vector3(vx, 0, r.get_16() / 200.0)
			_:
				s.pos = Protocol.get_pos(r)
		return s


var eid := 0
var kind := 0
var role := 0
var look := 0
var model := 0
var paint := 0
var tide := false
var last: Sample ## the newest there is

# --- as it is drawn now
var pos := Vector3.ZERO
var vel := Vector3.ZERO
var yaw := 0.0
var pitch := 0.0
var steer := 0.0
var rot := Quaternion.IDENTITY
var lies := false
var cs := CarState.new() ## the same as a car the simulation can run into
var node: MeshInstance3D
var shown_basis := Basis.IDENTITY

var _past: Array[Sample] = []
var _phase := 0.0
var _stride := 0.0
var _aims := 0.0
var _fallen := 0.0
var _swims := 0.0
var _rolled := 0.0
var _punch := 0.0
var _stood := false
var exact := false ## it is the one that is driven here
var _high := 0.0
var _sits := Vector4.ZERO
var _settles := 0.3
var _plain := false
var smoke_due := 0.0
var glass := 0 ## the windows that are broken, as far as one has seen it happen
var folk := 0 ## which seats are taken
var wears := Color.WHITE
var skin := Color.WHITE
var step_due := 0.0

var still := 0 ## frames since anything about it has changed
var _frame := 0
var _far_sun := false
var _want := Basis.IDENTITY
var _told := {} ## what the shader was told last, by name


func read_fixed(r: StreamPeerBuffer, p_kind: int) -> void:
	kind = p_kind
	match kind:
		Protocol.PERSON:
			role = r.get_u8()
			look = r.get_u16()
		Protocol.CAR:
			model = r.get_u8()
			paint = r.get_u16()
			cs.model = model
			skin = Looks.SKINS[paint * 5 % Looks.SKINS.size()]
		_:
			tide = r.get_u8() == 1


func push(s: Sample) -> void:
	if last != null and s.tick <= last.tick:
		return
	still = 0
	if last != null and (s.spawns != last.spawns or s.car != last.car or s.pos.distance_squared_to(last.pos) > 400.0):
		_past.clear()
	elif last != null and s.tick - last.tick > 12:
		# Nothing was sent because nothing changed: it stood there until just now.
		var still := Sample.new()
		still.tick = s.tick - NetConfig.SNAPSHOT_INTERVAL
		still.pos = last.pos
		still.yaw = last.yaw
		still.rot = last.rot
		still.lies = last.lies
		_past.clear()
		_past.append(still)
	_past.append(s)
	if _past.size() > KEEP:
		_past.pop_front()
	last = s


func alive() -> bool:
	return last != null and last.flags & Protocol.P_ALIVE != 0


func in_car() -> bool:
	return kind == Protocol.PERSON and last != null and last.car != 0


## Whether this frame can do without it. Most cars stand parked: once one is drawn as it
## stands, it is only looked at again now and then, for the camera may have moved.
func rests(frame: int) -> bool:
	return still > RESTS_AFTER and (frame + eid) % 16 != 0


## Work out where it is at a tick, between the snapshots either side of it.
func sample(at: float) -> void:
	if last == null or in_car():
		return
	if kind == Protocol.CAR and last.vel == Vector3.ZERO and at - last.tick > GUESS:
		still += 1
	else:
		still = 0
	var a: Sample = null
	var b: Sample = null
	for k in range(_past.size() - 1, -1, -1):
		if _past[k].tick <= at:
			a = _past[k]
			if k + 1 < _past.size():
				b = _past[k + 1]
			break
	if a == null:
		a = _past[0]
	if b == null:
		var ahead := clampf(at - a.tick, 0.0, GUESS) * NetConfig.TICK_DT
		pos = a.pos + a.vel * ahead
		vel = a.vel
		yaw = a.yaw
		pitch = a.pitch
		steer = a.steer
		rot = a.rot
		lies = a.lies
	else:
		var f := (at - a.tick) / (b.tick - a.tick)
		pos = a.pos.lerp(b.pos, f)
		vel = a.vel.lerp(b.vel, f)
		yaw = lerp_angle(a.yaw, b.yaw, f)
		pitch = lerpf(a.pitch, b.pitch, f)
		steer = lerpf(a.steer, b.steer, f)
		lies = b.lies
		if lies:
			rot = a.rot.slerp(b.rot, f) if a.lies else b.rot
	if kind == Protocol.CAR:
		cs.pos = pos
		cs.vel = vel
		if lies:
			cs.lie(rot)
		else:
			cs.face(yaw)
		cs.steer = steer
		cs.dead = last.flags & Protocol.V_DEAD != 0


# ------------------------------------------------------------ the picture

func make_node(parent: Node3D) -> void:
	node = MeshInstance3D.new()
	match kind:
		Protocol.PERSON:
			node.mesh = Looks.person()
			Looks.dress(node, role, look)
		Protocol.CAR:
			node.mesh = CarKit.near(model)
			node.set_instance_shader_parameter("paint", CarDB.PAINTS[paint % CarDB.PAINTS.size()])
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		_:
			node.mesh = Looks.crate()
			if tide:
				node.scale = Vector3.ONE * 1.5
	parent.add_child(node)


## Tells the shader something about this one only if it is news.
func _tell(what: StringName, value: Variant) -> void:
	if _told.get(what) != value:
		_told[what] = value
		node.set_instance_shader_parameter(what, value)


func free_node() -> void:
	if node != null:
		node.queue_free()
		node = null


func punch() -> void:
	_punch = 1.0


func draw(plan: Island, delta: float, from: Vector3) -> void:
	if node == null or last == null:
		return
	_frame += 1
	var far_sun := WorldView.layer_at(pos.distance_to(from) - 8.0) == WorldView.FAR_LAYER
	if far_sun != _far_sun:
		_far_sun = far_sun
		node.layers = WorldView.FAR_LAYER if far_sun else WorldView.NEAR_LAYER
	match kind:
		Protocol.PERSON:
			_draw_person(delta)
		Protocol.CAR:
			_draw_car(plan, delta, from)
		_:
			node.position = last.pos


func _draw_person(delta: float) -> void:
	node.visible = not in_car()
	if not node.visible:
		return
	var up := alive()
	var speed := Vector2(vel.x, vel.z).length() if up else 0.0
	var fwd := Vector3(-sin(yaw), 0, -cos(yaw))
	var gait := speed / 1.7 if speed < 1.7 else 1.0 + clampf((speed - 2.4) / 2.6, 0.0, 1.0)
	_stride = move_toward(_stride, gait, delta * 6.0)
	_phase = fmod(_phase + delta * (speed * 2.6 if speed < 2.4 else 4.2 + speed * 1.35) * (1.0 if vel.dot(fwd) > -0.3 else -1.0), TAU)
	_aims = move_toward(_aims, 1.0 if up and last.flags & Protocol.P_AIMS and last.slot > 0 else 0.0, delta * 8.0)
	_fallen = move_toward(_fallen, 0.0 if up else 1.0, delta * (3.2 if not up else 100.0))
	_swims = move_toward(_swims, 1.0 if last.flags & Protocol.P_SWIMS else 0.0, delta * 3.0)
	if _swims > 0.0:
		_phase += delta * 3.0
	_punch = move_toward(_punch, 0.0, delta * 4.0)
	node.position = pos + Vector3(0, _swims * 0.45, 0)
	node.rotation.y = yaw
	_tell(&"gait", Vector4(_phase, _stride, _aims, last.slot))
	_tell(&"pose", Vector4(_fallen * _fallen, _swims, pitch, _punch))


func _draw_car(plan: Island, delta: float, from: Vector3) -> void:
	# The shape with doors and mirrors for near by; a car on the edge does not flicker
	# from one to the other.
	var off := pos.distance_to(from)
	if _plain != (off > CarKit.FAR_FROM * (0.9 if _plain else 1.0)):
		_plain = not _plain
		node.mesh = CarKit.far(model) if _plain else CarKit.near(model)
	if lies:
		_want = Basis(rot)
	elif not _stood or off < FAR_OFF or (_frame + eid) % 4 == 0:
		_want = CarMotor.stand(plan, pos, yaw, model)
	var want := _want
	if not _stood or exact:
		shown_basis = want
		_high = pos.y
	else: # what comes over the wire is a little coarse, and the road a little rough
		shown_basis = shown_basis.slerp(want, 1.0 - exp(-(22.0 if lies else 14.0) * delta)).orthonormalized()
		_high = lerpf(_high, pos.y, 1.0 - exp(-22.0 * delta)) if absf(_high - pos.y) < 0.4 else pos.y
	_stood = true
	var at := Vector3(pos.x, _high, pos.z)
	node.transform = Transform3D(shown_basis, at)
	# The wheels stay on the road when the body leans over them.
	if off < 60.0 and (vel != Vector3.ZERO or _settles > 0.0):
		_settles = 0.3 if vel != Vector3.ZERO else _settles - delta
		_sits = _sits.lerp(CarMotor.wheels(plan, at, shown_basis, model), 1.0 - exp(-40.0 * delta))
		node.set_instance_shader_parameter("sits", _sits)
	if off < FAR_OFF:
		_rolled = fmod(_rolled + vel.dot(-want.z) * delta, TAU * 60.0 * CarKit.WHEEL_R[model])
	_tell(&"drive", Vector4(_rolled, steer * CarMotor.LOCK, 1.0 if last.flags & Protocol.V_BRAKES else 0.0, 1.0 if last.flags & Protocol.V_SIREN else 0.0))
	_tell(&"state", Vector4(1.0 if last.flags & Protocol.V_DEAD else 0.0, last.hp / 100.0, 1.0 if last.flags & Protocol.V_LIT else 0.0, glass))
	if off < 70.0:
		_tell(&"folk", Vector4(wears.r, wears.g, wears.b, folk))
		_tell(&"folk_skin", Vector4(skin.r, skin.g, skin.b, fmod(eid * 0.382, 1.0)))


## Who can be seen in it: `players` says who of them sits where. In all other cars that
## are driven there is somebody, and in some a passenger.
func seat(players: Array) -> void:
	var before := folk
	_seat(players)
	if folk != before:
		still = 0


func _seat(players: Array) -> void:
	folk = 0
	if last == null or last.flags & Protocol.V_DEAD:
		return
	if players.is_empty() and last.flags & Protocol.V_DRIVEN:
		folk = 1
		wears = Looks.COATS[eid * 7 % Looks.COATS.size()]
		if model == CarDB.POLICE:
			wears = Looks.UNIFORM
		elif eid % 3 == 0:
			folk = 3
		elif eid % 7 == 1 and CarDB.SEATS[model] == 4:
			folk = 13
	for p: Array in players:
		folk |= 1 << (p[0] as int)
		if p[0] == 0:
			var h := hash((p[1] as int) * 7 + Person.PLAYER)
			wears = Looks.COATS[(h >> 8) % Looks.COATS.size()]
			skin = Looks.SKINS[h % Looks.SKINS.size()]
