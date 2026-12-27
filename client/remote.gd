class_name Remote
extends RefCounted
## Something the server tells us about: what it is, where it was at the last few
## snapshots, and the one mesh that shows it.

const KEEP := 8
const GUESS := 15.0 ## ticks one goes on by speed alone when nothing newer has come
const FAR_OFF := 90.0 ## metres from which on nobody can see a wheel turn
const RESTS_AFTER := 90 ## frames without anything new, and a parked car is left alone
const PLAIN_FROM: Array[float] = [9.0, 15.0, 24.0] ## metres from which the plain shape of a person will do

static var all := {} ## everybody and everything by number: people look for the car they are in
static var heard := Callable() ## told where a door is opened, or shut if the second is true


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

var out_of := 0 ## the car they have just got out of, for those one sees for the first time
var flies := false ## in the air; for others than oneself that is worked out
var steps := 0 ## how often a foot has come down
var moves := BodyMoves.new()

var _past: Array[Sample] = []
var _body := 0 ## which of BodyKit.PEOPLE
var _tall := 1.0
var _phase := 0.0 ## strides
var _pace := 0.0 ## how fast they walk, as far as one sees it
var _way := 0.0 ## where the legs go, seen from the chest
var _rise := 0.0 ## of the ground ahead
var _was := Vector3.INF
var _aloft := 0.0
var _aims := 0.0
var _fallen := 0.0
var _swims := 0.0
var _left := -10000 ## when the driver of a car lost it
var _in := -1 ## the car they were in when last drawn
var _in_seat := 0
var _doors := Vector4.ZERO ## of a car: how far each is open
var _rolled := 0.0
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
			out_of = r.get_u16()
			_in_seat = r.get_u8()
		Protocol.CAR:
			model = r.get_u8()
			paint = r.get_u16()
			cs.model = model
			var who := r.get_u16()
			wears = Looks.coat(Person.WALKER, who) if model != CarDB.POLICE else Looks.UNIFORM
			skin = Looks.SKINS[hash(who * 7 + Person.WALKER) % Looks.SKINS.size()]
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
			_body = BodyKit.who(role, look)
			_tall = (0.94 if BodyKit.PEOPLE[_body][0] == BodyKit.WOMAN else 1.0) * (0.975 + (hash(look) >> 9 & 15) / 15.0 * 0.05)
			_plain = true
			node.mesh = BodyKit.mesh(_body, true)
			node.scale = Vector3.ONE * _tall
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
	moves.punch()


## Whether they have to be drawn after the cars, because they are in one or at its door.
func rides() -> bool:
	return kind == Protocol.PERSON and last != null and (last.car != 0 or moves.car != null or _in == -1 and out_of != 0)


## Which door, 0 to 3, and how far.
func open_door(which: int, how: float) -> void:
	if (how > 0.0) != (_doors[which] > 0.0) and heard.is_valid():
		heard.call(pos, how == 0.0)
	_doors[which] = how
	still = 0
	if node != null:
		_tell(&"doors", _doors)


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
			_draw_person(delta, from)
		Protocol.CAR:
			_draw_car(plan, delta, from)
		_:
			node.position = last.pos


func _draw_person(delta: float, from: Vector3) -> void:
	var up := alive()
	if last.car != _in or last.car != 0 and moves.car == null:
		_change_over(up)
	_in = last.car
	_in_seat = last.seat
	if moves.car != null:
		if up and moves.car.node != null and not moves.car._plain and _ride(delta, from):
			return
		moves.car = null
	node.visible = last.car == 0
	if not node.visible:
		return
	_shape(pos.distance_to(from))
	var flat := Vector2(vel.x, vel.z)
	var speed := flat.length() if up else 0.0
	_pace = move_toward(_pace, speed, delta * 22.0)
	# Legs go where the body goes, even if the chest looks elsewhere; backwards they go
	# the other way round.
	var way := wrapf(atan2(-vel.x, -vel.z) - yaw, -PI, PI) if speed > 0.5 else 0.0
	var back := absf(way) > 1.9
	if back:
		way = wrapf(way + PI, -PI, PI)
	_way = lerpf(_way, clampf(way, -1.3, 1.3), 1.0 - exp(-12.0 * delta))
	_climb(delta, speed, back)
	_swims = move_toward(_swims, 1.0 if last.flags & Protocol.P_SWIMS else 0.0, delta * 3.0)
	_aims = move_toward(_aims, 1.0 if up and last.flags & Protocol.P_AIMS and last.slot > 0 else 0.0, delta * 8.0)
	_fallen = move_toward(_fallen, 0.0 if up else 1.0, delta * (1.9 if not up else 100.0))
	if up and (not moves.idle() or flies or _aloft > 0.0 or last.flags & Protocol.P_AIMS and last.slot == 0):
		moves.on_foot(delta, 1.0 - smoothstep(0.3, 1.6, _pace), last.slot == 0 and last.flags & Protocol.P_AIMS != 0 and _swims == 0.0, (flies or _aloft > 0.0) and _swims == 0.0)
		_tell_moves()
	elif moves.hips != Vector4.ZERO or moves.hand_l != Vector4.ZERO or moves.foot_l != Vector4.ZERO or moves.hand_r != Vector4.ZERO:
		moves.on_foot(0.0, 1.0, false, false)
		_tell_moves()
	node.position = pos + Vector3(0, _swims * 0.32, 0)
	node.rotation.y = yaw
	_walk(delta, _pace, -1.0 if back else 1.0)
	_tell(&"pose", Vector4(_fallen * (1.0 if (eid + last.spawns) % 3 > 0 else -1.0), _swims, pitch, _way))


## The mesh for near by, or the plain one.
func _shape(off: float) -> void:
	var far: float = PLAIN_FROM[Settings.detail]
	if _plain != (off > far * (0.9 if _plain else 1.0)):
		_plain = not _plain
		node.mesh = BodyKit.mesh(_body, _plain)


## How far a stride goes at a speed: the faster the longer. The foot on the ground stays
## where it is only if the shader and this agree about it.
func _walk(delta: float, speed: float, sign_ := 1.0) -> void:
	var run := smoothstep(2.3, 3.6, speed)
	var stride := lerpf(0.62 + 0.55 * speed, 1.16 + 0.357 * speed, run) / _tall if speed > 0.12 else 0.0
	var before := floori(_phase * 2.0)
	if _swims > 0.0:
		_phase += delta * (0.45 + 0.25 * speed)
	elif stride > 0.0:
		_phase += delta * speed / (stride * _tall) * sign_
	if floori(_phase * 2.0) != before and _swims == 0.0:
		steps += 1
	if absf(_phase) > 512.0:
		_phase = fposmod(_phase, 1.0)
	_tell(&"gait", Vector4(fposmod(_phase, 1.0), stride, run, last.slot + 0.99 * _aims if _fallen == 0.0 and _swims < 0.5 else 0.0))


## How the ground rises, from where they have been; and whether they are in the air.
func _climb(delta: float, speed: float, back: bool) -> void:
	if _was != Vector3.INF and delta > 0.0:
		var d := pos - _was
		var far := Vector2(d.x, d.z).length()
		var fast := absf(d.y) / delta
		if eid != 0: # oneself one knows about
			_aloft = 0.16 if fast > 4.2 and fast < 30.0 else maxf(_aloft - delta, 0.0)
		var rise := clampf(d.y / far, -0.7, 0.7) if far > 0.01 and speed > 0.5 and _aloft == 0.0 and not flies else 0.0
		_rise = lerpf(_rise, -rise if back else rise, 1.0 - exp(-9.0 * delta))
		if absf(_rise) < 0.01:
			_rise = 0.0
	_was = pos
	_tell(&"more", Vector4(snappedf(_rise, 0.01), moves.fists.x, moves.fists.y, fmod(look * 0.618, 1.0)))


func _tell_moves() -> void:
	_tell(&"hand_l", moves.hand_l)
	_tell(&"hand_r", moves.hand_r)
	_tell(&"foot_l", moves.foot_l)
	_tell(&"foot_r", moves.foot_r)
	_tell(&"hips", moves.hips)
	_tell(&"chest", moves.chest)
	_tell(&"more", Vector4(snappedf(_rise, 0.01), moves.fists.x, moves.fists.y, fmod(look * 0.618, 1.0)))


## They are in another car than a moment ago, or in none any more.
func _change_over(up: bool) -> void:
	var first := _in == -1
	if last.car != 0:
		var to: Remote = all.get(last.car)
		if to == null or to.node == null or not up:
			return
		if moves.car == to and not moves._leaves:
			return
		# Where they were drawn last: by now they are where the car is.
		var stood := node.position
		if first or _in != 0 or to._plain or not to._stood or stood.distance_squared_to(to.pos) > 64.0 or moves.car != null:
			moves.sit(to, last.seat)
			return
		var start := BodyMoves.Pose.new()
		start.at = to.node.transform.affine_inverse() * stood + Vector3(0, BodyMoves.HIPS, 0)
		start.yaw = node.rotation.y - to.yaw
		# Whoever sat at the wheel a moment ago is dragged out.
		moves.get_in(to, last.seat, start, last.seat == 0 and (to.folk & 1 != 0 or Time.get_ticks_msec() - to._left < 700), not _taken(to, last.seat ^ 1))
		return
	var of: Remote = all.get(out_of if first else _in)
	if of != null and of.node != null and not of._plain and up and of._stood and pos.distance_squared_to(of.pos) < 49.0:
		var side := signf((of.node.transform.affine_inverse() * pos).x)
		moves.get_out(of, _in_seat, side if side != 0.0 else -1.0)
		of.still = 0
	else:
		moves.car = null
	out_of = 0


## Whether a player sits there.
static func _taken(in_it: Remote, seat_: int) -> bool:
	for r: Remote in all.values():
		if r.kind == Protocol.PERSON and r.last != null and r.last.car == in_it.eid and r.last.seat == seat_:
			return true
	return false


func _ride(delta: float, from: Vector3) -> bool:
	var c := moves.car
	if not moves.settled():
		if not moves.with_car(delta, pos, yaw, _tall):
			return false
		_tell_moves()
	node.visible = true
	node.transform = c.node.transform * moves.place
	_shape(node.position.distance_to(from))
	_pace = moves.walks
	_was = Vector3.INF
	_rise = 0.0
	_way = 0.0
	_aims = 0.0
	_swims = 0.0
	var slot := last.slot
	last.slot = 0
	_walk(delta, moves.walks)
	last.slot = slot
	_tell(&"pose", Vector4.ZERO)
	return true


func _draw_car(plan: Island, delta: float, from: Vector3) -> void:
	# The shape with doors and mirrors for near by; a car on the edge does not flicker
	# from one to the other.
	var off := pos.distance_to(from)
	if _plain != (off > CarKit.FAR_FROM * (0.9 if _plain else 1.0)):
		_plain = not _plain
		node.mesh = CarKit.far(model) if _plain else CarKit.near(model, folk != 0)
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
		if before & 1 and folk & 1 == 0:
			_left = Time.get_ticks_msec()
		still = 0
		if node != null and not _plain:
			node.mesh = CarKit.near(model, folk != 0)


func _seat(players: Array) -> void:
	folk = 0
	if last == null or last.flags & Protocol.V_DEAD:
		return
	if players.is_empty() and last.flags & Protocol.V_DRIVEN:
		folk = CarDB.company(eid, model)
	# Players are drawn as themselves.
