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
static var heard := Callable() ## told of which model a door is opened, where, or shut if the last is true
static var opened := Callable() ## told whose parachute opens
static var splashed := Callable() ## told where something falls into the water, how fast, and whether it is large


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
	var down := false ## knocked over
	var dives := false ## falls so far that they lie on the air
	var hangs := false ## under a parachute
	var sneaks := false
	var rests := 0 ## at the beach, and how: Protocol.BASKS and so on
	var steer := 0.0
	var rot := Quaternion.IDENTITY
	var spin := Vector3.ZERO ## how far it turns in a tick, about which way
	var lies := false ## `rot` says how it lies; otherwise it stands as the road does
	var slot := 0
	var spawns := 0
	var hp := 100
	var slides := false
	var glass := 0
	var jets := 0 ## of a Firetail: 1 if those at the back are on, and 2 if those under it are
	var folk := -1 ## who is in a car, see Car.folks; below 0 it goes as in all traffic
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
				s.sneaks = s.flags & Protocol.P_SNEAKS == Protocol.P_SNEAKS
				if s.sneaks:
					s.flags &= ~Protocol.P_SNEAKS
				if s.flags & Protocol.P_IN_CAR:
					s.car = r.get_u16()
					s.seat = r.get_u8()
					if s.flags & Protocol.P_AIMS:
						s.yaw = r.get_u8() / 256.0 * TAU
						s.pitch = r.get_8() / 80.0
				else:
					s.pos = Protocol.get_pos(r)
					s.yaw = r.get_u8() / 256.0 * TAU
					var up := r.get_8()
					s.down = up == Protocol.LIES
					s.dives = up == Protocol.DIVES
					s.hangs = up == Protocol.HANGS
					s.rests = up if up >= Protocol.PLAYS and up <= Protocol.BASKS else 0
					s.pitch = up / 80.0 if absi(up) <= 120 else 0.0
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
					s.folk = r.get_u8()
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
var tint := 0 ## how dark its windows are, see Mods
var goods := 0 ## what a crate looks like, see Crate
var _faces := 0.0 ## and which way it stands
var chute: MeshInstance3D ## over one that comes down from a plane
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
var chosen := 0 ## what they have picked to wear, see Outfit
var shaped := 0 ## and their build and face, see Outfit.AXIS
var outfit: Outfit
var _dressed := false ## whether the mesh shows all of that
var _tall := 1.0
var _phase := 0.0 ## strides
var _low := 0.0 ## how far they are bent down, sneaking
var _pace := 0.0 ## how fast they walk, as far as one sees it
var _way := 0.0 ## where the legs go, seen from the chest
var _rise := 0.0 ## of the ground ahead
var _was := Vector3.INF
var _aloft := 0.0
var doll: Ragdoll ## while nobody holds them up
var _fallen := 0.0
var _stood_there := false ## and was seen doing so
var _went := Vector3.ZERO ## how fast, before that happened
var _push := Vector3.ZERO ## what knocked them over, how high up, and when one heard of it
var _push_high := 0.5
var _push_at := -10000
var _rises := 0.0
var _doll_of := 0
var _pushed := false
var _thrown := false ## out through a windshield, with the speed in `_push`
var _swims := 0.0
var _left := -10000 ## when the driver of a car lost it
var _in := -1 ## the car they were in when last drawn
var _fell := 0 ## how many steps of theirs on a boat have been counted
var _in_seat := 0
var _came_from := 0 ## and the one they have left last
const RUNS_AT := 3.7 ## m/s from which on somebody runs
const WALKS_AT := 3.1 ## and below which they walk again
var _strides := false ## they run
var _run := 0.0 ## and how far they are with the change from the one to the other
var _doors := Vector4.ZERO ## of a car: how far each is open
var power := 0.0 ## of a boat or a plane: what its engines give, see CarState
var stick := Vector3.ZERO ## of a plane that is flown here: to the right, back, and the rudder
var spins := 0.0 ## how fast its propeller or rotor turns, 0 to 1
var _round := 0.0 ## and how far round it is
var _gear := 0.0 ## how far its wheels are folded away
var _folds := false
var _moves := Vector4.ZERO ## how its rudders are set, as one sees it
var _faced := Basis.IDENTITY
var _bobs := false ## it lies in the water, close enough to be seen rocking
var _sails := false ## and has them up
var _wind := 0.0 ## the side on which they are
var _fell_y := INF ## how high it was in the last picture, and how fast it falls
var _falls := 0.0
var _wet := true
var _rolled := 0.0
var _stood := false
var exact := false ## it is the one that is driven here
var _high := 0.0
var _sits := Vector4.ZERO
var _settles := 0.3
var _plain := false
var _level := 0 ## of a car: how much there is of it to see, see CarKit
var fords := false ## it drives through a stream
var smoke_due := 0.0
var lamps: CarLights.Lamps ## while they burn, see there
var glass := 0 ## the windows that are broken, as far as one has seen it happen
var folk := 0 ## which seats are taken, a bit for each, and four more for those who died there
var loads := -1.0 ## how far they are with loading their weapon, or below 0
var empty := false ## there was nothing left in it when they began
var _shown := 0 ## the weapon in the mesh
var _in_left := false ## in its left hand
var _packed := false ## and a parachute on their back
var canopy: Canopy ## while they hang under one
var opens := -1.0 ## how far that has opened; for others than oneself that is worked out
var carries := 0 ## the briefcase they have: 1 more than what a Crate looks like, or 0
var _case := 0 ## and the one that is in the hand as one sees it
var _case_in := 0 ## and in the mesh
var _at_trunk := 0.0 ## seconds until they are done at the trunk of a car
var _over := 1.0 ## and how high they have to lift something for that
var _dives := 0.0 ## how far they have turned over onto the air
var _hangs := 0.0
var _rest := 0.0 ## how far down they are on their towel
var _rests := 0 ## and how, see Protocol.BASKS
var _slope := Basis.IDENTITY ## the way the sand goes there
var plays := Vector4.ZERO ## what they do with a volleyball, see BodyMoves.play; BeachView knows where it is
var tips := Vector2.ZERO ## where they push themselves in the air: to the right, and ahead, see ActorState.tips
var _tips := Vector2.ZERO ## and as it is drawn
var _leans := 0.0 ## how far they swing out in a bend
var _yaw_was := 0.0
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
			chosen = r.get_u64()
			shaped = r.get_u64() if role == Person.PLAYER else 0
			carries = r.get_u8()
		Protocol.CAR:
			model = r.get_u8()
			paint = r.get_u16()
			tint = r.get_u8()
			cs.model = model
			var who := r.get_u16()
			var driver := Outfit.of(Person.WALKER if not armored() else Person.GUARD, who)
			wears = driver.coat_colour() if model != CarDB.POLICE else Outfit.UNIFORM_BLUE
			skin = driver.skin()
		_:
			goods = r.get_u8()
			_faces = r.get_u8() / 255.0 * TAU


func push(s: Sample) -> void:
	if last != null and s.tick <= last.tick:
		return
	if model == CarDB.FIRETAIL and kind == Protocol.CAR: # it has few windows, and the rest of that says something else
		s.jets = s.glass >> 6
		s.glass &= 63
	still = 0
	# What flies gets further between two snapshots than anything on the ground is ever put.
	if last != null and (s.spawns != last.spawns or s.car != last.car or s.pos.distance_to(last.pos) > 20.0 + (s.vel + last.vel).length() * 0.75 * (s.tick - last.tick) * NetConfig.TICK_DT):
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
	elif last != null and kind == Protocol.CAR:
		_work_out(s, last)
	_past.append(s)
	if _past.size() > KEEP:
		_past.pop_front()
	last = s


## How fast a car goes up or down is not sent, nor how fast it turns. Both follow from the two
## last snapshots, for when the next one is late.
static func _work_out(s: Sample, was: Sample) -> void:
	var ticks := s.tick - was.tick
	var up := (s.pos.y - was.pos.y) / (ticks * NetConfig.TICK_DT)
	if absf(up) > 1.5: # less than that may be the steps in which heights are sent
		s.vel.y = up
	if s.lies and was.lies:
		var by := (s.rot * was.rot.inverse()).normalized()
		if by.w < 0.0:
			by = -by
		var angle := by.get_angle()
		if angle > 0.002 and angle < 1.2:
			s.spin = by.get_axis() * (angle / ticks)


func alive() -> bool:
	return last != null and last.flags & Protocol.P_ALIVE != 0


func in_car() -> bool:
	return kind == Protocol.PERSON and last != null and last.car != 0


## Whether that is a clerk who sells something just now, and not one with their hands up.
func serves() -> bool:
	return kind == Protocol.PERSON and role == Person.CLERK and last != null and last.flags & Protocol.P_ALIVE and not last.down and last.flags & Protocol.P_AIMS == 0


## Whether this frame can do without it. Most cars stand parked: once one is drawn as it
## stands, it is only looked at again now and then, for the camera may have moved.
func rests(frame: int) -> bool:
	return still > RESTS_AFTER and not _bobs and spins == 0.0 and (frame + eid) % 16 != 0


## Work out where it is at a tick, between the snapshots either side of it.
func sample(at: float) -> void:
	if last == null or in_car():
		return
	if (kind == Protocol.CAR and last.vel == Vector3.ZERO or last.rests > Protocol.PLAYS and _rest == 1.0) and at - last.tick > GUESS:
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
		var late := clampf(at - a.tick, 0.0, GUESS)
		var ahead := late * NetConfig.TICK_DT
		pos = a.pos + a.vel * ahead
		vel = a.vel
		yaw = a.yaw
		pitch = a.pitch
		steer = a.steer
		rot = a.rot
		if a.spin != Vector3.ZERO and late > 0.0:
			rot = (Quaternion(a.spin.normalized(), a.spin.length() * minf(late, 6.0)) * rot).normalized()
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
			_plain = true
			dress(chosen)
		Protocol.CAR:
			var craft := CarDB.is_craft(model)
			_level = CarKit.level_at(0.0, CarKit.NEAR)
			node.mesh = CarKit.mesh(model, _level, folk != 0) if not craft else AirKit.near(model) if AirDB.is_air(model) else CraftKit.near(model)
			node.set_instance_shader_parameter("paint", CarDB.coat(model, paint) if not craft else CraftDB.paint(model, paint))
			if tint > 0:
				node.set_instance_shader_parameter("tint", Mods.dark(tint))
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		_:
			node.mesh = LootKit.of(goods)
			node.rotation.y = _faces
	parent.add_child(node)


## Whether it is the truck that carries money.
func armored() -> bool:
	return kind == Protocol.CAR and model == CarDB.ARMORED


## And whether nobody gets into it.
func locked() -> bool:
	return armored() and paint == ArmoredTruck.PAINT


## Other clothes, another haircut, or somebody else altogether.
func dress(what: int) -> void:
	chosen = what
	outfit = Outfit.of(role, look, chosen, shaped)
	_tall = outfit.tall()
	if node != null:
		node.scale = Vector3.ONE * _tall
		_case_in = _case
		_dressed = false
		_put_on()


## Their mesh, as soon as it is there: everybody has their own, which is made on the side. Until
## then one sees them as they were before, or not yet.
func _put_on() -> void:
	if not BodyKit.want(outfit, _plain):
		return
	_dressed = true
	node.mesh = BodyKit.mesh_of(outfit, _plain, _shown, _in_left, _packed, _case)
	Looks.dress(node, outfit)


## What a car looks like to whoever tries a color on it, until they say so or leave.
func try_on(p_paint: int, p_tint: int) -> void:
	if node != null:
		node.set_instance_shader_parameter("paint", CarDB.coat(model, p_paint))
		node.set_instance_shader_parameter("tint", Mods.dark(p_tint))


const SHAKES := 0.8 ## seconds that they shake the can
const DRIES := 1.4 ## and that it takes to paint one
var _painting := 0.0 ## and what is left of them
var _coat_was := Color.WHITE
var _tint_was := 0.0

## Somebody has had it painted: one sees the new color come over the old.
func repaint(p_paint: int, p_tint: int) -> void:
	_coat_was = CarDB.coat(model, paint)
	_tint_was = Mods.dark(tint)
	paint = p_paint
	tint = p_tint
	_painting = SHAKES + DRIES


func being_painted() -> bool:
	return _painting > 0.0


## Whether the can is open just now.
func being_sprayed() -> bool:
	return _painting > 0.0 and _painting < DRIES


func _dry(delta: float) -> void:
	_painting = maxf(_painting - delta, 0.0)
	var t := smoothstep(0.0, 1.0, 1.0 - minf(_painting / DRIES, 1.0))
	node.set_instance_shader_parameter("paint", _coat_was.lerp(CarDB.coat(model, paint), t))
	node.set_instance_shader_parameter("tint", lerpf(_tint_was, Mods.dark(tint), t))


## Tells the shader something about this one only if it is news.
func _tell(what: StringName, value: Variant) -> void:
	if _told.get(what) != value:
		_told[what] = value
		node.set_instance_shader_parameter(what, value)


func free_node() -> void:
	_no_doll()
	if canopy != null:
		canopy.queue_free()
		canopy = null
	if chute != null:
		chute.queue_free()
		chute = null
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
		heard.call(model, pos, how == 0.0)
	_doors[which] = how
	still = 0
	if node != null:
		_tell(&"doors", _doors)


var _trunk_for := 0.0 ## seconds until somebody shuts it again
var _lid := 0.0 ## how far it is open
const SEES_IN := 40.0 ## metres
var _loaded := 0 ## what stands in there: 1 more than what the Crate looks like, or 0
var _loads := 0 ## and what will from the moment on that the one at it lets go of it, or has it in their hand
var _case_node: MeshInstance3D
var _sinks := 0.0 ## how far the case still is above the floor, as a share of the way
const OPENS := 0.28 ## seconds until it is open
const STAYS_OPEN := 1.0

## Somebody is at the trunk and puts this in, or takes it out.
func open_trunk(what: int, goes_in: bool) -> void:
	if _trunk_for <= 0.0 and heard.is_valid() and CarDB.has_lid(model):
		heard.call(model, pos, false)
	_trunk_for = STAYS_OPEN
	_loaded = 0 if goes_in else what + 1
	_loads = what + 1 if goes_in else 0
	_sinks = 0.0
	still = 0


func lid() -> float:
	return _lid


## What everybody knows to be in there. One sees it only if that is open at the back.
func has_in_trunk(what: int) -> void:
	if _trunk_for > 0.0 or _lid > 0.0 or what == _loaded:
		return
	_loaded = what
	_loads = what
	_show_case()


func _swing_trunk(delta: float) -> void:
	still = 0
	var before := _trunk_for
	_trunk_for = maxf(_trunk_for - delta, 0.0)
	if before > STAYS_OPEN - LETS_GO and _trunk_for <= STAYS_OPEN - LETS_GO and _loaded != _loads:
		_sinks = 1.0 if _loads > 0 else 0.0
		_loaded = _loads
	_sinks = move_toward(_sinks, 0.0, delta / 0.16)
	var was := _lid
	_lid = move_toward(_lid, 1.0 if _trunk_for > 0.0 else 0.0, delta / OPENS)
	if was > 0.06 and _lid <= 0.06 and heard.is_valid() and CarDB.has_lid(model):
		heard.call(model, pos, true)
	_tell(&"lid", smoothstep(0.0, 1.0, _lid))
	_show_case()


func _show_case() -> void:
	var seen := _loaded > 0 and node != null and (_lid > 0.0 or not CarDB.has_lid(model))
	if not seen:
		if _case_node != null:
			_case_node.queue_free()
			_case_node = null
		return
	if _case_node == null or not is_instance_valid(_case_node):
		_case_node = MeshInstance3D.new()
		_case_node.rotation.y = PI * 0.5
		node.add_child(_case_node)
	_case_node.mesh = LootKit.of(_loaded - 1)
	_case_node.layers = node.layers
	var from := CarShape.boot_of(model)
	from.y = lifts_to(model) - LootKit.HANDLE
	_case_node.position = CarShape.boot_of(model).lerp(from, _sinks * _sinks)


## How high the fist with a case is over the rim of a trunk.
static func lifts_to(m: int) -> float:
	return clampf(CarShape.lip_of(m) + 0.46, 0.98, 1.62)


func draw(plan: Island, delta: float, from: Vector3) -> void:
	if node == null or last == null:
		return
	_frame += 1
	var far_sun := WorldView.layer_at(pos.distance_to(from) - 8.0) == WorldView.FAR_LAYER
	if far_sun != _far_sun:
		_far_sun = far_sun
		node.layers = WorldView.FAR_LAYER if far_sun else WorldView.NEAR_LAYER
		if _case_node != null:
			_case_node.layers = node.layers
	match kind:
		Protocol.PERSON:
			_draw_person(plan, delta, from)
		Protocol.CAR:
			if AirDB.is_air(model):
				_draw_aircraft(plan, delta, from)
			elif CarDB.is_craft(model):
				_draw_craft(plan, delta, from)
			else:
				_draw_car(plan, delta, from)
		_:
			_draw_crate(delta)


const AT_TRUNK := 0.9 ## seconds that one is busy there
const LETS_GO := 0.45 ## and until it is out of the hand, or in it

## They put a briefcase into a trunk, or take one out.
func at_trunk(m: int) -> void:
	_at_trunk = AT_TRUNK
	_over = lifts_to(m)


## It lies there. Or it comes down under a parachute, which falls in once it has landed.
func _draw_crate(delta: float) -> void:
	node.position = pos
	if goods != Crate.PALLET and goods != Crate.PARCEL:
		return
	_falls = lerpf(_falls, (_fell_y - pos.y) / maxf(delta, 0.001) if _fell_y != INF else 0.0, 0.25)
	_fell_y = pos.y
	if _falls > 2.0:
		_rises = 0.0
		opens = clampf(maxf(opens, 0.0) + delta / 0.9, 0.0, 1.0)
	elif chute != null:
		_rises += delta
	if opens > 0.0 and chute == null and _rises == 0.0:
		chute = MeshInstance3D.new()
		chute.mesh = LootKit.chute()
		node.get_parent().add_child(chute)
	if chute == null:
		return
	var size := LootKit.chute_size(goods)
	var lies := smoothstep(0.0, 2.2, _rises)
	var swings := sin(Time.get_ticks_msec() * 0.0011 + eid) * 0.07 * (1.0 - lies)
	var tips := Basis(Vector3.BACK, swings) * Basis(Vector3.RIGHT, 1.35 * lies)
	var wide := lerpf(0.15, 1.0, opens) * size
	chute.transform = Transform3D(tips.scaled_local(Vector3(wide, size * lerpf(1.0, 0.3, lies), wide)), pos + Vector3(0, 0.5, 0) + tips * Vector3(0, LootKit.CHUTE_HIGH * size, 0) * lerpf(1.0, 0.7, lies) + Vector3(0, lies * 0.4, 0))
	chute.set_instance_shader_parameter("flaps", 1.0 + 2.0 * (1.0 - opens))
	if _rises > 7.0:
		chute.queue_free()
		chute = null


## What has knocked them over, dead or alive.
func fell(how: Vector3, high: float) -> void:
	_push = how
	_push_high = minf(high, 1.0)
	_push_at = Time.get_ticks_msec()
	_thrown = high > 1.0
	if doll != null and doll.age < 0.3 and not _pushed:
		_pushed = true
		doll.push(how, high)


func _no_doll() -> void:
	if doll != null:
		doll.let_go()
		doll = null
		moves.on_foot(0.0, 1.0, false, false)
		moves.sneak(0.0, 1.0, 0.0)
		_tell_moves()


## Draws them as they lie there, or get up again. False if they stand, or are too far off
## for anybody to see how they fall.
func _lies(plan: Island, delta: float, off: float) -> bool:
	var up := alive()
	var is_down := not up or last.down
	if doll != null and (last.spawns != _doll_of or _swims > 0.0 and up):
		_no_doll()
	if is_down and doll == null and _fallen == 0.0 and _stood_there:
		if off > 80.0 or not Ragdoll.room():
			return false
		var now := Time.get_ticks_msec()
		_pushed = now - _push_at < 400
		if _falls > 6.0: # they have come down from somewhere
			_went = Vector3(_went.x, 0, _went.z).limit_length(9.0) + Vector3(0, -minf(_falls, 14.0), 0)
			if up and not _pushed and (eid != 0 or not flies):
				_push = Vector3.ZERO
				_push_high = 0.3
				_pushed = true
		if up and not _pushed: # the same as one sees it
			var thrown := vel if eid == 0 else last.vel + Vector3(0, 2.5, 0)
			_push = thrown - _went
			_push_high = 0.3
			_pushed = true
		var goes := Ragdoll.STANDS_THERE
		if _pace > 0.3:
			var run := smoothstep(0.0, 1.0, _run)
			goes = Recorded.body(outfit.sex == Outfit.WOMAN, _own(), _phase, stride_at(_pace, run) / _tall, run)
		var from: Remote = all.get(_came_from)
		if _thrown and _pushed and from != null and from.node != null:
			doll = Ragdoll.new(_through_the_glass(from), _tall, _push)
			doll.spares = from
			doll.flail(5.0)
		else:
			var lay := Transform3D(Basis(Vector3.UP, yaw), pos)
			if _dives >= 0.4:
				lay = Transform3D(node.basis, node.position + pos - _was)
			elif _rest >= 0.4: # from the towel
				lay = BodyMoves.laid(_rests if BodyMoves.lies_down(_rests) else Protocol.BASKS, pos, yaw, 1.0, _slope, 1.0)
				lay.origin.y += 0.06
			doll = Ragdoll.new(lay, _tall, _went, goes)
			if _low > 0.0:
				doll.bend(_low * BodyMoves.CROUCH)
			if moves.hand_l.w > 0.6:
				doll.put(Ragdoll.HAND_L, node.transform * Vector3(moves.hand_l.x, moves.hand_l.y, moves.hand_l.z))
			if moves.hand_r.w > 0.6:
				doll.put(Ragdoll.HAND_R, node.transform * Vector3(moves.hand_r.x, moves.hand_r.y, moves.hand_r.z))
			if _pushed:
				doll.push(_push, _push_high)
		_thrown = false
		_doll_of = last.spawns
		_rises = 0.0
	if doll == null:
		return false
	_rest = 0.0
	if is_down:
		_rises = 0.0
		doll.step(plan, delta, pos if up else Vector3.INF)
	else:
		_rises += delta / FootMotor.GETS_UP
		if _rises >= 1.0:
			_no_doll()
			_was = Vector3.INF
			return false
		doll.get_up(Transform3D(Basis(Vector3.UP, yaw), pos), _rises)
	_shape(off)
	node.transform = doll.node_at
	_tell(&"pose", Vector4(3.0, 0, 0, 0))
	_tell(&"gait", Vector4(0, 0, 0, float(_case > 0)))
	_tell(&"hips", Vector4.ZERO)
	_tell(&"chest", Vector4.ZERO)
	_tell(&"hand_l", doll.hand_l)
	_tell(&"hand_r", doll.hand_r)
	_tell(&"foot_l", doll.foot_l)
	_tell(&"foot_r", doll.foot_r)
	_tell(&"turn_l", doll.chest)
	_tell(&"turn_r", doll.head)
	return true


## Head first, and the hips where the windshield was.
func _through_the_glass(of: Remote) -> Transform3D:
	if CarDB.is_craft(of.model):
		var over := Basis(Vector3.RIGHT, -0.9)
		return of.node.transform * Transform3D(over, CraftDB.seat(of.model, _in_seat) + Vector3(0, 0.75, -0.2) - over.y * BodyMoves.HIPS * _tall)
	var pane: PackedVector3Array = CarGlass.panes(of.model)[CarGlass.WINDSHIELD]
	var at := (pane[0] + pane[2]) * 0.5 + Vector3((0.4 if _in_seat % 2 == 1 else -0.4) * CarDB.HALF_WIDE[of.model], 0.02, 0.0)
	var lies := Basis(Vector3.RIGHT, -1.42)
	return of.node.transform * Transform3D(lies, at - lies.y * BodyMoves.HIPS * _tall)


func _draw_person(plan: Island, delta: float, from: Vector3) -> void:
	var up := alive()
	var wet := last.flags & Protocol.P_SWIMS != 0 and last.car == 0
	if moves.car == null and last.car == _in:
		_falls_in(delta, wet, false)
	if last.car != _in or last.car != 0 and moves.car == null:
		_change_over(up)
	elif moves.car != null and not moves._leaves and moves.seat != last.seat:
		moves.slide(last.seat)
	_in = last.car
	_in_seat = last.seat
	if moves.car != null:
		if (up or last.car != 0) and moves.car.node != null and not moves.car._plain and _ride(delta, from):
			_stood_there = true
			_went = moves.car.vel if moves.car != null else Vector3.ZERO
			return
		moves.car = null
		if wet and up and not _wet and splashed.is_valid(): # off a boat, and now they are in
			splashed.call(Vector3(pos.x, Island.WATER_Y, pos.z), 4.0, false)
		_wet = wet
		_fell_y = pos.y
	node.visible = last.car == 0
	if not node.visible:
		_no_doll()
		return
	if canopy != null and (not up or not last.hangs):
		canopy.let_go(plan)
		canopy = null
	if _lies(plan, delta, pos.distance_to(from)):
		_stood_there = up
		_dives = 0.0
		_hangs = 0.0
		return
	if up and not last.down:
		_stood_there = true
		_went = vel
	elif not _stood_there: # they have been lying there for a while
		_fallen = 1.0
	up = up and not last.down
	var in_sky := up and (last.dives or last.hangs)
	if eid != 0:
		tips = Vector2(0.0, float(last.flags & Protocol.P_TIPS_AHEAD != 0) - float(last.flags & Protocol.P_TIPS_BACK != 0))
	_tips = _tips.lerp(tips if in_sky else Vector2.ZERO, 1.0 - exp(-4.0 * delta))
	_dives = move_toward(_dives, 1.0 if up and last.dives else 0.0, delta * (1.7 if in_sky else 6.0))
	_hangs = move_toward(_hangs, 1.0 if up and last.hangs else 0.0, delta * (1.9 if in_sky else 6.0))
	if up and last.rests > Protocol.PLAYS: # they have been there before one came, and lie down no second time
		if _rests != last.rests or _rest == 0.0:
			_rests = last.rests
			_slope = Sands.slope(plan, pos)
		_rest = 1.0
	else:
		_rest = move_toward(_rest, 0.0, delta * 2.4)
	if _at_trunk <= AT_TRUNK - LETS_GO:
		_case = carries
	_shape(pos.distance_to(from), moves.hold.weapon if up and _swims < 0.5 and not moves.hold.hidden() else WeaponDB.FISTS)
	var flat := Vector2(vel.x, vel.z)
	var speed := flat.length() if up and not in_sky else 0.0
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
	_fallen = move_toward(_fallen, 0.0 if up else 1.0, delta * (1.9 if not up else 100.0))
	var dry := up and last.flags & Protocol.P_SWIMS == 0 and _swims == 0.0
	var has := last.slot if dry and not in_sky else WeaponDB.FISTS
	var aims := dry and not in_sky and last.flags & Protocol.P_AIMS != 0
	var holds := has != WeaponDB.FISTS or not moves.hold.idle()
	moves.hold.single = _case > 0
	_low = move_toward(_low, float(dry and not in_sky and last.sneaks), delta * 4.5)
	if up and (_low > 0.0 or not moves.idle() or flies or _aloft > 0.0 or aims or holds or _dives + _hangs > 0.0 or _case > 0 or _at_trunk > 0.0 or _rest > 0.0 or last.rests == Protocol.PLAYS):
		var in_air := (flies or _aloft > 0.0 or in_sky) and dry
		var stands := 1.0 - smoothstep(0.3, 1.6, _pace)
		var gives_up := role == Person.CLERK and Outfit.store_of(look) != Rooms.POLICE or role == Person.CROOK and has == WeaponDB.FISTS # the officer at a counter does not
		moves.on_foot(delta, stands, aims and not holds and not gives_up, in_air)
		moves.sneak(_low, stands, _phase)
		if holds and stands < 1.0: # what they aim with does not nod as they walk
			moves.stoops += Recorded.leans(outfit.sex == Outfit.WOMAN, _own(), _phase, _told.get(&"gait", Vector4.ZERO).y, smoothstep(0.0, 1.0, _run)) * smoothstep(0.0, 0.45, _told.get(&"gait", Vector4.ZERO).y)
		if gives_up:
			moves.surrender(delta, aims)
		if holds:
			if eid != 0:
				_guess_loading(delta)
			moves.hold.step(moves, delta, has, aims, pitch, loads if dry else -1.0, empty, 0.0 if in_air else stands, smoothstep(0.0, 1.0, _run))
		moves.dive(delta, _dives, _tips.y)
		moves.hang(delta, _hangs, _pulls(), _tips.y)
		moves.rest(_rests, look, _rest)
		if last.rests == Protocol.PLAYS:
			moves.play(plays)
		_at_trunk = maxf(_at_trunk - delta, 0.0)
		if _case > 0 and _swims == 0.0 or _at_trunk > 0.0:
			var moving := smoothstep(0.0, 0.45, _told.get(&"gait", Vector4.ZERO).y) * (1.0 - maxf(moves.foot_l.w, moves.foot_r.w))
			var runs := smoothstep(0.0, 1.0, _run)
			moves.carry(_phase, _pace, runs, moving * Recorded.leans(outfit.sex == Outfit.WOMAN, _own(), _phase, _told.get(&"gait", Vector4.ZERO).y, runs), sin(PI * _at_trunk / AT_TRUNK) if _at_trunk > 0.0 else 0.0, _over)
		_tell_moves()
	elif moves.hips != Vector4.ZERO or moves.hand_l != Vector4.ZERO or moves.foot_l != Vector4.ZERO or moves.hand_r != Vector4.ZERO:
		moves.on_foot(0.0, 1.0, false, false)
		moves.sneak(0.0, 1.0, 0.0)
		_tell_moves()
	node.position = pos + Vector3(0, _swims * 0.32, 0)
	node.rotation = Vector3(0, yaw, 0)
	if _dives + _hangs > 0.0 or canopy != null:
		_comes_down(delta)
	_yaw_was = yaw
	_walk(delta, _pace, -1.0 if back else 1.0)
	if _rest > 0.0:
		node.transform = BodyMoves.laid(_rests, pos, yaw, _tall, _slope, _rest)
		if _rest > 0.5:
			_tell(&"pose", Vector4(2.1 + moves.gaze.z, moves.gaze.x, moves.gaze.y, moves.toes.y))
			_tell(&"more", Vector4(moves.toes.x, moves.fists.x, moves.fists.y, _own()))
			return
	_tell(&"pose", Vector4(_fallen * (1.0 if (eid + last.spawns) % 3 > 0 else -1.0), _swims, pitch * (1.0 - _dives), _way * (1.0 - maxf(_dives, _hangs))))


## Turned over onto the air, or under a parachute that leans into the bend with them.
func _comes_down(delta: float) -> void:
	var over := smoothstep(0.0, 1.0, _dives)
	if delta > 0.0:
		var turns := angle_difference(_yaw_was, yaw) / delta
		_leans = lerpf(_leans, clampf(turns * 0.36, -0.55, 0.55) if last.hangs else 0.0, 1.0 - exp(-2.6 * delta))
	# Head down to get ahead, and up to get back; under a parachute the cloth goes first.
	var nose := -0.5 * _tips.y * over - (0.34 if _tips.y > 0.0 else 0.30) * _tips.y * _hangs
	var b := Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, _leans * _hangs - 0.45 * _tips.x * over) * Basis(Vector3.RIGHT, -1.42 * over + nose)
	var middle := Vector3(0, BodyMoves.HIPS * _tall, 0)
	node.transform = Transform3D(b.scaled_local(Vector3.ONE * _tall), pos + middle - b * middle)
	if not last.hangs or not alive():
		return
	if canopy == null:
		canopy = Canopy.over(look)
		node.get_parent().add_child(canopy)
		if eid != 0: # one that has been open for long when one comes near
			opens = 0.0 if _dives > 0.0 or _stood_there and _frame > 30 else 1.0
		if opens < 0.5 and opened.is_valid():
			opened.call(self)
	if eid != 0:
		opens = minf(opens + delta / FootMotor.OPENS, 1.0)
	canopy.layers = node.layers
	canopy.follow(node.transform * Vector3(0, Canopy.SHOULDERS, 0.02), yaw, _leans * 1.25, -0.06 - (0.30 if _tips.y > 0.0 else 0.20) * _tips.y * _hangs, opens)


## How far each hand pulls its side down.
func _pulls() -> Vector2:
	var both := maxf(-_tips.y, 0.0) * 0.9 # that is what slows it down
	return Vector2(clampf(_leans * 2.2 + both, 0.0, 1.0), clampf(-_leans * 2.2 + both, 0.0, 1.0))


## All one is told of others is that they load. How far they are goes by the clock.
func _guess_loading(delta: float) -> void:
	if last.flags & Protocol.P_LOADS == 0 or last.dives or last.hangs or WeaponDB.RELOAD[last.slot] == 0.0:
		loads = -1.0
		return
	loads = maxf(loads, 0.0) + delta / WeaponDB.RELOAD[last.slot]
	loads = fmod(loads, 1.0) if WeaponDB.SINGLY[last.slot] else minf(loads, 0.999)


## Where the barrel of what they hold ends.
func muzzle() -> Vector3:
	if node == null or not node.visible or moves.hold.weapon == WeaponDB.FISTS:
		return pos + Vector3(0, FootMotor.EYE - 0.15, 0) + Vector3.FORWARD.rotated(Vector3.UP, yaw) * 0.6
	return node.transform * moves.hold.muzzle


## The mesh for near by, or the plain one, with what is in their hand.
func _shape(off: float, weapon := WeaponDB.FISTS, left := false) -> void:
	var far: float = PLAIN_FROM[Settings.detail]
	var plain := off > far * (0.9 if _plain else 1.0) or not Settings.real_people
	var pack := last.flags & Protocol.P_PACKED != 0 and last.car == 0
	if last.car != 0:
		_case = 0
	if plain != _plain or weapon != _shown or left != _in_left or pack != _packed or _case != _case_in:
		_case_in = _case
		_packed = pack
		_plain = plain
		_shown = weapon
		_in_left = left
		_dressed = false
	if not _dressed:
		_put_on()


## How far a stride goes at a speed: the faster the longer. `run` is 0 for walking and 1 for running.
static func stride_at(speed: float, run: float, low := 0.0) -> float:
	return lerpf(0.79 + 0.41 * speed, 1.16 + 0.357 * speed, run) * (1.0 - 0.18 * low)


## The foot on the ground stays where it is only if the shader and this agree about how far a stride goes.
func _walk(delta: float, speed: float, sign_ := 1.0) -> void:
	# One either walks or runs; there is nothing in between but the change itself.
	_strides = speed > (RUNS_AT if not _strides else WALKS_AT)
	_run = move_toward(_run, 1.0 if _strides else 0.0, delta * 5.0)
	var stride := stride_at(speed, _run, _low) / _tall if speed > 0.12 else 0.0
	var before := floori(_phase * 2.0)
	if _swims > 0.0:
		_phase += delta * (0.45 + 0.25 * speed)
	elif stride > 0.0:
		_phase += delta * speed / (stride * _tall) * sign_
	if floori(_phase * 2.0) != before and _swims == 0.0:
		steps += 1
	if absf(_phase) > 512.0:
		_phase = fposmod(_phase, 1.0)
	_tell(&"gait", Vector4(fposmod(_phase, 1.0), stride, smoothstep(0.0, 1.0, _run), 1.0 if _shown != WeaponDB.FISTS or _case > 0 else 0.0))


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
	_tell(&"more", Vector4(snappedf(_rise, 0.01), moves.fists.x, moves.fists.y, _own()))


## A number of their own, from 0 to 1: it says for instance which of the ways to walk is theirs.
func _own() -> float:
	return fmod(look * 0.618, 1.0)


func _tell_moves() -> void:
	_tell(&"hand_l", moves.hand_l)
	_tell(&"hand_r", moves.hand_r)
	_tell(&"foot_l", moves.foot_l)
	_tell(&"foot_r", moves.foot_r)
	_tell(&"hips", moves.hips)
	_tell(&"chest", moves.chest)
	_tell(&"turn_l", moves.turn_l)
	_tell(&"turn_r", moves.turn_r)
	_tell(&"gun", moves.gun)
	_tell(&"more", Vector4(snappedf(_rise, 0.01), moves.fists.x, moves.fists.y, _own()))


## They are in another car than a moment ago, or in none any more.
func _change_over(up: bool) -> void:
	var first := _in == -1
	if last.car != 0:
		var to: Remote = all.get(last.car)
		if to == null or to.node == null:
			return
		if moves.car == to and not moves._leaves:
			return
		if not up:
			moves.sit(to, last.seat)
			return
		# Where they were drawn last: by now they are where the car is.
		var stood := node.position
		if first or _in != 0 or to._plain or not to._stood or stood.distance_to(to.pos) > to._reach(8.0) or moves.car != null:
			moves.sit(to, last.seat)
			return
		var start := BodyMoves.Pose.new()
		start.at = to.node.transform.affine_inverse() * stood + Vector3(0, BodyMoves.HIPS, 0)
		start.yaw = node.rotation.y - to.yaw
		# Whoever sat at the wheel a moment ago is dragged out.
		moves.get_in(to, last.seat, start, to.folk >> last.seat & 17 != 0 or last.seat == 0 and Time.get_ticks_msec() - to._left < 700, \
				not _taken(to, last.seat ^ 1) and to.folk >> (last.seat ^ 1) & 17 == 0)
		return
	_came_from = out_of if first else _in
	var of: Remote = all.get(_came_from)
	if of != null and first and (not up or last.down): # whoever falls out of a car was in it until now
		_stood_there = true
	if of != null and of.node != null and not of._plain and up and not last.down and of._stood and not of._up_there() and pos.distance_to(of.pos) < of._reach(7.0):
		var to := of.node.transform.affine_inverse() * pos
		moves.get_out(of, _in_seat, signf(to.x) if to.x != 0.0 else -1.0, to, of.vel.length() > Boarding.JUMPS)
		of.still = 0
	else:
		moves.car = null
	out_of = 0


## A plane or a helicopter that has left the ground: out of that one jumps.
func _up_there() -> bool:
	return AirDB.is_air(model) and AirMotor.above(cs, Island.get_it()) > 1.2


## So far from its middle whoever stands next to it can be.
func _reach(least: float) -> float:
	return maxf(CarDB.reach(model) + 4.0, least)


## Whether a player sits there.
static func _taken(in_it: Remote, seat_: int) -> bool:
	for r: Remote in all.values():
		if r.kind == Protocol.PERSON and r.last != null and r.last.car == in_it.eid and r.last.seat == seat_:
			return true
	return false


func _ride(delta: float, from: Vector3) -> bool:
	var c := moves.car
	if not alive():
		moves.slump(delta)
	var aims := alive() and last.flags & Protocol.P_AIMS != 0 and last.slot != WeaponDB.FISTS and moves.inside()
	var up := aims or moves.raised > 0.0
	if up or not moves.settled():
		if not moves.with_car(delta, pos, yaw, _tall):
			return false
		if up:
			_shoots(delta, aims)
		_tell_moves()
	node.visible = not moves.hidden
	node.transform = c.node.transform * moves.place
	if moves.footfalls != _fell:
		_fell = moves.footfalls
		steps += 1
	var shows := moves.raised > (0.28 if CarAim.leans(moves.hold.weapon, last.seat) else 0.33) and not moves.hold.hidden()
	_shape(node.position.distance_to(from), moves.hold.weapon if shows else WeaponDB.FISTS, moves.lefty)
	_pace = moves.walks
	_was = Vector3.INF
	_rise = 0.0
	_way = 0.0
	_swims = 0.0
	_walk(delta, moves.walks)
	_tell(&"pose", Vector4(2.0, moves.head.x, moves.head.y, moves.head.z) if moves.raised > 0.0 else Vector4.ZERO)
	return true


## Out of the car they sit in.
func _shoots(delta: float, aims: bool) -> void:
	if eid != 0:
		_guess_loading(delta)
		var f := 1.0 - exp(-14.0 * delta) if moves.raised > 0.0 else 1.0
		if aims:
			yaw = lerp_angle(yaw, last.yaw, f)
			pitch = lerpf(pitch, last.pitch, f)
	var to := Vector3.FORWARD.rotated(Vector3.RIGHT, pitch).rotated(Vector3.UP, yaw)
	moves.shoot(delta, last.slot, aims, moves.car.node.transform.basis.orthonormalized().transposed() * to, loads, empty, _tall)
	if moves.raised == 0.0:
		moves.with_car(0.0, pos, yaw, _tall)


## Whoever gets into the water slowly makes no splash.
func _falls_in(delta: float, wet: bool, large: bool) -> void:
	if delta > 0.0 and _fell_y != INF:
		_falls = lerpf(_falls, clampf((_fell_y - pos.y) / delta, 0.0, 30.0), 0.4)
	_fell_y = pos.y
	if wet and not _wet and _falls > 2.2 and splashed.is_valid():
		splashed.call(Vector3(pos.x, Island.WATER_Y, pos.z), _falls, large)
	_wet = wet


func _draw_car(plan: Island, delta: float, from: Vector3) -> void:
	if exact or lies:
		_falls_in(delta, pos.y < Island.WATER_Y - 0.1, true)
	var off := pos.distance_to(from)
	var level := CarKit.level_at(off, _level)
	if level == CarKit.MID and off < SEES_IN and (_trunk_for > 0.0 or _lid > 0.0) and CarDB.has_lid(model):
		level = CarKit.NEAR # the plainer one has no trunk to look into
	if level != _level:
		_level = level
		_plain = level == CarKit.FAR
		node.mesh = CarKit.mesh(model, level, folk != 0)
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
		_rolled = fmod(_rolled + vel.dot(-want.z) * delta, TAU * 60.0 * CarShape.wheel_r(model))
	if _painting > 0.0:
		_dry(delta)
	if _trunk_for > 0.0 or _lid > 0.0:
		_swing_trunk(delta)
	_tell(&"drive", Vector4(_rolled, steer * CarMotor.LOCK, 1.0 if last.flags & Protocol.V_BRAKES else 0.0, 1.0 if last.flags & Protocol.V_SIREN else 0.0))
	_tell(&"state", Vector4(1.0 if last.flags & Protocol.V_DEAD else 0.0, last.hp / 100.0, 1.0 if last.flags & Protocol.V_LIT else 0.0, glass))
	if off < 70.0:
		_tell(&"folk", Vector4(wears.r, wears.g, wears.b, folk))
		_tell(&"folk_skin", Vector4(skin.r, skin.g, skin.b, fmod(eid * 0.382, 1.0)))


## Of boats. Those that lie still rock a little all the same, the small ones more.
const WIND := Vector3(0.94, 0, 0.34) ## it always blows that way
const ROCKS_TO := 130.0 ## metres off

func _draw_craft(plan: Island, delta: float, from: Vector3) -> void:
	var off := pos.distance_to(from)
	var dead := last.flags & Protocol.V_DEAD != 0
	var sails := last.flags & Protocol.V_DRIVEN != 0 and not dead and CraftKit.has_sails(model)
	var far := off > (CraftKit.FAR_FROM + CarDB.HALF_LONG[model] * 6.0) * (0.9 if _plain else 1.0)
	if far != _plain or sails != _sails:
		_plain = far
		_sails = sails
		node.mesh = CraftKit.far(model, sails) if far else CraftKit.near(model, sails)
	_settle(plan, delta, off, sails)
	node.transform = _rocks(off)
	_tell(&"drive", Vector4(0.0, snappedf(steer, 0.01), snappedf(power, 0.01), snappedf(_wind, 0.01)))
	_tell(&"state", Vector4(1.0 if dead else 0.0, last.hp / 100.0, 1.0 if last.flags & Protocol.V_LIT else 0.0, 0.0))


## Where it is and how it lies, a little smoother than it comes over the wire.
func _settle(plan: Island, delta: float, off: float, sails: bool) -> void:
	if still < RESTS_AFTER or not _stood or (_frame + eid) % 64 == 0:
		_want = Basis(rot) if lies else Basis(Vector3.UP, yaw)
		if not _stood or exact:
			shown_basis = _want
			_high = pos.y
		else:
			shown_basis = shown_basis.slerp(_want, 1.0 - exp(-20.0 * delta)).orthonormalized()
			_high = lerpf(_high, pos.y, 1.0 - exp(-20.0 * delta)) if absf(_high - pos.y) < 0.6 else pos.y
		_stood = true
		if still != 0 or (_frame + eid) % 8 == 0:
			_bobs = off < ROCKS_TO and _floats(plan)
		if not exact:
			power = lerpf(power, (last.glass - 128) / 100.0, 1.0 - exp(-10.0 * delta))
		_wind = lerpf(_wind, clampf(shown_basis.x.dot(WIND) * 2.2, -1.0, 1.0), 1.0 - exp(-3.0 * delta)) if sails else 0.0
	elif off >= ROCKS_TO:
		_bobs = false
	elif not _bobs and (_frame + eid) % 4 == 0:
		_bobs = _floats(plan)


## Rocking on the waves, if it lies there close enough for that to be seen.
func _rocks(off: float) -> Transform3D:
	var place := Transform3D(shown_basis, Vector3(pos.x, _high, pos.z))
	if _bobs:
		var speed := vel.length()
		var how := (1.0 - 0.8 * smoothstep(1.5, 9.0, speed)) * (1.0 - smoothstep(ROCKS_TO * 0.7, ROCKS_TO, off))
		var t := Time.get_ticks_msec() * 0.001
		var wide := CarDB.HALF_WIDE[model]
		var pace := 2.0 / sqrt(wide)
		var n := eid * 1.7
		place.basis = place.basis * Basis(Vector3.BACK, sin(t * pace + n) * 0.034 / wide * how) * Basis(Vector3.RIGHT, sin(t * pace * 0.77 + n * 2.0) * 0.032 / CarDB.HALF_LONG[model] * how)
		place.origin.y += (sin(t * 1.1 + n * 3.0) + sin(t * 0.7 + n)) * 0.028 / (1.0 + wide * 0.25) * how
	return place


const FOLDS_AT := 22.0 ## metres up on the way up, from where its wheels go in
const LETS_DOWN := 70.0 ## and on the way down out again

## Of planes and helicopters. What turns and what is set by the stick is all in the shader:
## of others one only sees how they turn, and what they do for that follows from it.
func _draw_aircraft(plan: Island, delta: float, from: Vector3) -> void:
	var off := pos.distance_to(from)
	var dead := last.flags & Protocol.V_DEAD != 0
	var runs := last.flags & Protocol.V_DRIVEN != 0 and not dead
	var far := off > (AirKit.FAR_FROM + CarDB.HALF_LONG[model] * 6.0) * (0.9 if _plain else 1.0)
	if far != _plain:
		_plain = far
		node.mesh = AirKit.far(model) if far else AirKit.near(model)
	_settle(plan, delta, off, false)
	node.transform = _rocks(off)
	if AirDB.wings(model):
		spins = move_toward(spins, 0.36 + 0.64 * power if runs else 0.0, delta * (0.7 if runs else 0.22))
	else:
		spins = clampf(power, 0.0, 1.0)
	_round = fmod(_round + spins * (38.0 if AirDB.wings(model) else 26.0) * delta, TAU * 100.0)
	var up := maxf(pos.y - plan.ground(pos.x, pos.z, pos.y + 1.0).x, 0.0) if exact or (_frame + eid) % 6 == 0 else -1.0
	if delta > 0.0 and _fell_y != INF:
		_falls = lerpf(_falls, (_fell_y - pos.y) / delta, 1.0 - exp(-4.0 * delta))
	_fell_y = pos.y
	if up >= 0.0 and AirKit.folds(model):
		if not _folds:
			_folds = up > FOLDS_AT and _falls < -0.8 and not dead
		elif up < 8.0 or up < LETS_DOWN and _falls > 1.0:
			_folds = false
	_gear = move_toward(_gear, 1.0 if _folds else 0.0, delta * 0.4)
	_tell(&"drive", Vector4(_round if spins > 0.0 else snappedf(_round, 0.01), 0.0, spins, _gear))
	_tell(&"state", Vector4(1.0 if dead else 0.0, last.hp / 100.0, 1.0 if last.flags & Protocol.V_LIT else 0.0, 0.0))
	if off > 260.0 or delta <= 0.0:
		_faced = shown_basis
		return
	var does := Vector3.ZERO
	if exact:
		does = stick
	elif runs and spins > 0.0:
		var turn := (shown_basis * _faced.transposed()).get_rotation_quaternion()
		var rate := Vector3(turn.x, turn.y, turn.z) * 2.0 / delta
		does = Vector3(rate.dot(-shown_basis.z) * 1.4, rate.dot(shown_basis.x) * 2.0, -rate.dot(shown_basis.y) * 1.2).clamp(-Vector3.ONE, Vector3.ONE)
	_faced = shown_basis
	var flaps := 1.0 if AirDB.wings(model) and runs and power < 0.25 and vel.length() < AirDB.STALL[model - AirDB.FIRST] * 1.7 else 0.0
	var f := 1.0 - exp(-9.0 * delta)
	_moves = Vector4(lerpf(_moves.x, does.x, f), lerpf(_moves.y, does.y, f), lerpf(_moves.z, does.z, f), move_toward(_moves.w, flaps, delta * 0.5))
	_tell(&"stick", _moves.snappedf(0.01))


## Whether there is water under it, and it lies in that as it should.
func _floats(plan: Island) -> bool:
	if AirDB.is_air(model) and not AirDB.floats(model):
		return false
	var deep := CraftDB.DRAFT[model - CraftDB.FIRST] if model < AirDB.FIRST else 0.42
	return absf(pos.y - Island.WATER_Y) < 0.5 and shown_basis.y.y > 0.9 and plan.look(pos.x, pos.z, pos.y - 0.2, true).x < Island.WATER_Y - deep * 0.8


## Who can be seen in it besides `players`, which says who of them sits where. In traffic
## there is somebody in every car, and in some a passenger.
func seat(players: Array) -> void:
	if CarDB.is_craft(model):
		still = 0
		return
	var before := folk
	_seat(players)
	if folk != before:
		if before & 17 and folk & 17 == 0:
			_left = Time.get_ticks_msec()
		still = 0
		if node != null and not _plain:
			node.mesh = CarKit.mesh(model, _level, folk != 0)


func _seat(players: Array) -> void:
	folk = 0
	if last == null or last.flags & Protocol.V_DEAD:
		return
	if last.folk >= 0:
		folk = last.folk
	elif players.is_empty() and last.flags & Protocol.V_DRIVEN:
		folk = CarDB.company(eid, model)
	# Players are drawn as themselves.
