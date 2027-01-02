class_name Car
extends Ent
## A car, whoever or whatever moves it.

enum { LOOSE, LANE, POLICE } ## LOOSE ones are simulated: parked, driven by a player or left behind
enum { AUTO, ON, OFF }

static var dark := 0.0 ## see Day.dark_at

var mode := LOOSE
var st := CarState.new()
var paint := 0
var tint := 0 ## how dark its windows are, see Mods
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
var gassed := false ## how much is in its tank has been settled
var armor := 1.0 ## how much of what hits it does it any harm
var wanted := false ## it belongs to a mission, and cannot be put away anywhere
var yard := -1 ## the police station in whose yard it stands, in which of the two places, until when, who drove it, and whether they have paid
var bay := 0
var yard_until := 0
var lost_by: ServerPlayer = null
var paid := false

# --- how evenly the commands of its driver come, see `evened`
var late := 0.0 ## for how many ticks there has been no command so far, more or less than for others
var _usual := 0.0 ## and for how many on average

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
var room := INF ## how fast it may go so as not to run into somebody from another lane
var yields := 0.0 ## and for how long that has been so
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


## Gas for one that nobody has driven so far. Missions do not hand out a tank that is all but empty.
func gas_up(luck: float) -> void:
	if not gassed:
		gassed = true
		st.fuel = Fuel.found(st.model, luck if not wanted else 1.0 - luck * 0.2)


func describe() -> void:
	var w := StreamPeerBuffer.new()
	w.put_u8(st.model)
	w.put_u16(paint)
	w.put_u8(tint)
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
	_even_out()
	super(tick, scratch)
	var i := (tick / NetConfig.SNAPSHOT_INTERVAL) % PAST
	_past_vel[i] = st.vel
	_past_pos[i] += st.vel * (_early * NetConfig.TICK_DT)


## The commands of a player come in bunches, and their car stands still for a tick or two and
## then makes up for it. At 120 mph that is a jolt of two metres for whoever rides along. What
## others are told is therefore where it would be if each command had come when it was due.
## How long they take on average may change, but only so slowly that nobody sees it.
const MOST_EVENED := 6.0 ## ticks
var _early := 0.0 ## by how many ticks others are told of it ahead of where it is

func _even_out() -> void:
	if riders[0] == null or riders[0].owner == null or not riders[0].st.alive:
		late = 0.0
		_usual = 0.0
		_early = 0.0
		return
	var off := late - _usual
	_usual += clampf(off * 0.05, -0.1, 0.1) if absf(off) < 20.0 else off
	_early = clampf(late - _usual, -MOST_EVENED, MOST_EVENED)


func _shown_pos() -> Vector3:
	return st.pos + st.vel * (_early * NetConfig.TICK_DT)


func _shown_rot() -> Quaternion:
	var by := st.turn * (_early * NetConfig.TICK_DT)
	var far := by.length()
	return (Quaternion(by / far, far) * st.rot).normalized() if far > 0.0001 else st.rot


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
	if seat == 0:
		return driver_look
	var like: int = Outfit.PEOPLE[Outfit.who(Person.WALKER, driver_look)].where
	for k in 30: # people from the same kind of place ride together
		var look := hash(Vector3i(driver_look, seat, k)) & 0xFFFF
		if Outfit.PEOPLE[Outfit.who(Person.WALKER, look)].where & like != 0:
			return look
	return hash(driver_look + seat) & 0xFFFF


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
	w.put_u8(glass & 63 | int(st.boosts) << 6 | int(st.trick != JetDrive.NONE) << 7 if st.model == CarDB.FIRETAIL else glass if not CarDB.is_craft(st.model) else clampi(roundi(st.power * 100.0) + 128, 0, 255)) # a boat or a plane has other things to tell
	Protocol.put_pos(w, _shown_pos())
	# One in traffic stands as the road does, which a client can see for itself.
	var steer := roundi(clampf(st.steer, -1.0, 1.0) * 63.0) + 64
	if mode == LANE:
		w.put_u8(steer)
		w.put_u16(int(wrapf(st.yaw, 0.0, TAU) / TAU * 65536.0) & 0xFFFF)
	else:
		w.put_u8(steer | 128)
		Protocol.put_rot(w, _shown_rot())
		w.put_u8(folks())
	w.put_16(clampi(roundi(st.vel.x * 200.0), -32767, 32767))
	w.put_16(clampi(roundi(st.vel.z * 200.0), -32767, 32767))
