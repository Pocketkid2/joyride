class_name Car
extends Ent
## A car, whoever or whatever moves it.

enum { LOOSE, LANE, POLICE } ## LOOSE ones are simulated: parked, driven by a player or left behind
enum { AUTO, ON, OFF }

static var dark := 0.0 ## see Day.dark_at

var mode := LOOSE
var st := CarState.new()
var paint := 0
var health := 100.0
var riders: Array[Person] = [null, null, null, null] ## the players in it
var folk := 0 ## seats on which somebody else sits, a bit for each: who drives in traffic, or an officer
var slain := 0 ## and on which somebody sits who died there
var harm := PackedFloat32Array([0, 0, 0, 0]) ## what those have been through; at 100 they are dead
var struck := 0 ## when it was knocked out of the traffic
var horn := false
var siren := false ## of a patrol car or an ambulance with a player at the wheel, who switches it on and off
var alarm_until := 0 ## its own alarm: the horn goes on and off by itself
var lights := AUTO ## headlights: when it is dark, unless somebody wants it otherwise
var glass := 0 ## which windows are broken, see CarGlass
var burns_since := 0
var parked := false ## it began in a parking space, and in which
var spot := Vector3i.ZERO
var berth := -1 ## or where a boat was moored or a plane stood, see Harbors
var left_at := 0 ## when somebody last sat in it
var last_hit_by: ServerPlayer = null
var touched := false ## a player has driven it
var astray := 0 ## since when a plane or helicopter flies with nobody at the controls, see Crash.pedals
var veers := 1.0 ## and to which side
var kept: RefCounted = null ## what it is in somebody's garage, see Fleet.Kept
var locked := false ## nobody gets in
var armor := 1.0 ## how much of what hits it does it any harm
var wanted := false ## it belongs to a mission, and cannot be put away anywhere
var yard := -1 ## the police station in whose yard it stands, in which of the two places, until when, who drove it, and whether they have paid
var bay := 0
var yard_until := 0
var lost_by: ServerPlayer = null
var paid := false

var _was_glass := 0
var _was_folk := 0
var _past_vel := PackedVector3Array() ## see Ent.seen_at
var _seen := CarState.new()
var _was_health := 100.0

# --- in traffic
var lane: RoadGraph.Lane = null
var turn: RoadGraph.Lane = null ## the way it will take across the next crossing
var s := 0.0
var speed := 0.0
var waits := 0.0
var held := 0.0 ## how long it has been waiting at a crossing
var then: RoadGraph.Lane = null ## the one after that, if it is known already
var claims: Array[RoadGraph.Lane] = [] ## the ways across that are theirs now, see Traffic
var temper := 1.0 ## times the speed that is allowed
var driver_look := 0
var picks := Callable() ## (lane) -> the way across the next crossing, for one that has somewhere to go
var halts := Callable() ## (car) -> how fast it may go there

# --- with police in it
var mind: Driver = null
var target: ServerPlayer = null
var officer: Person = null
var cmd: InputCmd = null


func _init() -> void:
	super()
	kind = Protocol.CAR
	_past_vel.resize(PAST)


func describe() -> void:
	var w := StreamPeerBuffer.new()
	w.put_u8(st.model)
	w.put_u16(paint)
	w.put_u16(driver_look)
	fixed = w.data_array


func awake() -> bool:
	return mode != LANE and (riders[0] != null or mode == POLICE or not st.grounded or st.vel != Vector3.ZERO or st.turn != Vector3.ZERO or st.power != 0.0)


## Hundreds stand parked around the players, and packing them again and again to find
## that nothing has changed was a third of the server's work. Now and then it is done
## all the same, should anything ever be missing from this list.
func rests(turn: int) -> bool:
	if mode != LOOSE or horn or siren or st.brakes or glass != _was_glass or folks() != _was_folk or health != _was_health or awake():
		_was_glass = glass
		_was_folk = folks()
		_was_health = health
		same = 0
		return false
	return same > 3 and (turn + eid) % 16 != 0


func refresh(tick: int, scratch: StreamPeerBuffer) -> void:
	super(tick, scratch)
	_past_vel[(tick / NetConfig.SNAPSHOT_INTERVAL) % PAST] = st.vel


## The car as somebody saw it who was drawing `tick`: for people on foot, who can only get
## out of the way of what they see. The same one is given again and again.
func as_seen(tick: float) -> CarState:
	if tick < 0.0 or st.vel == Vector3.ZERO and same > PAST:
		return st
	var s := seen_at(tick)
	_seen.model = st.model
	_seen.dead = st.dead
	_seen.pos = Vector3(s.x, s.y, s.z)
	if mode == LANE:
		_seen.face(s.w)
	else:
		_seen.lie(st.rot if absf(angle_difference(st.yaw, s.w)) < 0.02 else Quaternion(Vector3.UP, s.w))
	var step := NetConfig.SNAPSHOT_INTERVAL
	var i := int(tick) / step % PAST
	_seen.vel = _past_vel[i].lerp(_past_vel[(i + 1) % PAST], fposmod(tick, step) / step)
	_seen.vel.y = 0.0
	return _seen


## In traffic a car only follows its lane. This sets it on its four wheels, to go on by itself.
func stand_on(plan: Island) -> void:
	st.lie(Quaternion(CarMotor.stand(plan, st.pos, st.yaw, st.model)))


## Whether somebody drives it. An officer who got out does not, nor does anybody dead.
func driven() -> bool:
	return riders[0] != null and riders[0].st.alive or mode == LANE or folk & 1 != 0


func has_siren() -> bool:
	return st.model == CarDB.POLICE or st.model == CarDB.AMBULANCE


## Whether that player sits in it.
func holds(eid_: int) -> bool:
	for who in riders:
		if who != null and who.eid == eid_:
			return true
	return false


## Who is in it besides players: the living in the lower four bits, the dead in the upper.
func folks() -> int:
	return folk | slain << 4


## Not all of them switch their lights on at the same moment.
func lit() -> bool:
	if st.dead or not driven() and slain & 1 == 0 and riders[0] == null: # nobody else switches them off
		return false
	return dark > 0.1 + 0.8 * fmod(eid * 0.618, 1.0) * float(mode == LANE) if lights == AUTO else lights == ON


## What whoever sits there wears, see Person.look.
func look_of(seat: int) -> int:
	return driver_look if seat == 0 else hash(driver_look + seat) & 0xFFFF


## The seat somebody gets who stands there, or -1. Only players keep theirs: whoever else
## sits in it gets out, or is pulled out.
func seat_from(at: Vector3) -> int:
	var free := 0
	for k in 4:
		if riders[k] == null:
			free |= 1 << k
	return CarMotor.seat_from(st, at, free)


func pack(w: StreamPeerBuffer) -> void:
	var flags := Protocol.CAR
	if st.brakes:
		flags |= Protocol.V_BRAKES
	if mode == POLICE and target != null or siren:
		flags |= Protocol.V_SIREN
	if horn:
		flags |= Protocol.V_HORN
	if lit():
		flags |= Protocol.V_LIT
	if st.dead:
		flags |= Protocol.V_DEAD
	if driven():
		flags |= Protocol.V_DRIVEN
	w.put_u16(eid)
	w.put_u8(flags)
	w.put_u8(clampi(ceili(health), 0, 100) | (128 if st.slides else 0))
	w.put_u8(glass if not CarDB.is_craft(st.model) else clampi(roundi(st.power * 100.0) + 128, 0, 255)) # a boat or a plane has other things to tell
	Protocol.put_pos(w, st.pos)
	# One in traffic stands as the road does, which a client can see for itself.
	var steer := roundi(clampf(st.steer, -1.0, 1.0) * 63.0) + 64
	if mode == LANE:
		w.put_u8(steer)
		w.put_u16(int(wrapf(st.yaw, 0.0, TAU) / TAU * 65536.0) & 0xFFFF)
	else:
		w.put_u8(steer | 128)
		Protocol.put_rot(w, st.rot)
		w.put_u8(folks())
	w.put_16(clampi(roundi(st.vel.x * 200.0), -32767, 32767))
	w.put_16(clampi(roundi(st.vel.z * 200.0), -32767, 32767))
