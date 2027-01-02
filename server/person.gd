class_name Person
extends Ent
## Somebody: a player, a passer-by, a police officer or a clerk in a store.

enum { PLAYER, WALKER, OFFICER, CLERK, GUARD, CROOK, SOLDIER, BATHER, LIFEGUARD } ## GUARD looks after money, CROOK would like to have it, see Gang, a SOLDIER is at the military base, see Garrison, and the last two are at the beach, see Bathers
const THROWN := 2.0 ## in place of how high up something hit them: out through a windshield

var role := WALKER
var st := ActorState.new()
var look := 0 ## what they wear: a number everybody makes the same clothes of, see Outfit
var chosen := 0 ## and what they have bought instead
var shaped := 0 ## the build and the face a player has given themselves, see Outfit.AXIS
var holds := 0 ## the briefcase in their hand: 1 more than what it looks like, see Crate, or 0
var fired_until := 0
var car: Car = null
var dead_since := 0
var owner: ServerPlayer = null ## for a player's body
var run_over := -100 ## when a car last hit them
var out_of := 0 ## the car they have just got out of, and until when they are busy with that
var out_until := 0
var out_seat := 0
var fell := -100 ## when they last came down hard from somewhere
var shoved := Vector3.ZERO ## what hit them last: how fast that throws a body, how high up it hit, and when
var shoved_high := 0.5
var shoved_at := -100

# --- a walker's way along the pavements, see RoadGraph.walks
enum { ALONG, OVER, AWAY }
var way := ALONG
var from_corner := 0
var to_corner := 0
var s := 0.0 ## how far they have got: along the road, or on the straight line from a to b
var until := 0.0
var a := Vector3.ZERO ## for AWAY: the direction
var b := Vector3.ZERO
var idle := 0.0
var pace := 1.4
var scared := 0.0 ## seconds left of running
var scare_from := Vector3.ZERO
var round_it := WayRound.new() ## how they get past what stands in their way
var beyond := -1.0 ## and if something does, how far along their way they are once they are past it
var stuck := 0.0 ## seconds that they have not got any further
var looks_at := 0 ## the tick at which they look again whether the way is free

# --- a clerk's: behind the counter from a to b
var room := -1 ## where they work, see Island.posts
var faces := 0.0 ## towards the customers
var errand := -1.0 ## of an officer: how far they are on their way out to the power box and back, or -1

# --- at the beach
var rest := 0 ## how they lie or sit there: Protocol.BASKS and so on, or 0

# --- an officer's
var beat: Car = null ## the car they came in
var target: ServerPlayer = null
var arrest := 0.0
var trigger := 0.0


func _init() -> void:
	super()
	kind = Protocol.PERSON


## Neither a player nor the police.
func bystander() -> bool:
	return strolls() or role == CLERK and not guards()


## Whether they are out for themselves, and can be made to go anywhere else.
func strolls() -> bool:
	return role == WALKER or role == BATHER or role == LIFEGUARD


## Whether they lie or sit on the ground, where a bullet that is meant for somebody upright does not hit them.
func lies_low() -> bool:
	return rest != 0 and rest != Protocol.PLAYS and st.down <= 0.0 and car == null


## Whether it is the officer at the counter of a police station.
func guards() -> bool:
	return role == CLERK and Outfit.store_of(look) == Rooms.POLICE


## Times somebody of 1.78 m.
func tall() -> float:
	var key := [role, look, chosen, shaped]
	if key != _tall_of:
		_tall_of = key
		_tall = Outfit.of(role, look, chosen, shaped).tall()
	return _tall

var _tall := 1.0
var _tall_of := []


## Several pellets in one tick add up.
func shove(tick: int, how: Vector3, high: float) -> void:
	shoved = shoved + how if tick == shoved_at else how
	shoved_high = high
	shoved_at = tick


func describe() -> void:
	var w := StreamPeerBuffer.new()
	w.put_u8(role)
	w.put_u16(look & 0xFFFF)
	w.put_u16(out_of)
	w.put_u8(out_seat)
	w.put_u64(chosen)
	if role == PLAYER:
		w.put_u64(shaped)
	w.put_u8(holds)
	fixed = w.data_array


## Where one aims who means to hit them.
func heart() -> Vector3:
	return pos + Vector3(0, 1.1 if not st.sneaks else 0.78, 0)


## What one has to see of them to know that they are there.
func brow() -> Vector3:
	return pos + Vector3(0, 1.2 if not st.sneaks else 0.88, 0)


## How much of the usual distance they are noticed from. Who sneaks is easily missed.
func stands_out() -> float:
	return 0.5 if st.sneaks else 1.0


## Whether they are still busy getting out of a car at that tick.
func gets_out(tick: int) -> bool:
	if out_of == 0:
		return false
	if tick < out_until:
		return true
	out_of = 0
	describe()
	return false


func pack(w: StreamPeerBuffer) -> void:
	var flags := Protocol.PERSON
	if st.alive:
		flags |= Protocol.P_ALIVE
	var aims := st.held & (InputCmd.AIM | InputCmd.FIRE) != 0 or st.wind > 0.0
	if car != null:
		aims = st.alive and not CarDB.is_craft(car.st.model) and CarAim.usable(st.slot, st.seat) and (CarAim.wants(st.held, st.seat) or st.wind > 0.0)
	var in_sky := car == null and (st.open > 0.0 or FootMotor.rushes(st))
	if aims and not in_sky or in_sky and st.tips.y > 0.3:
		flags |= Protocol.P_AIMS
	if st.swims:
		flags |= Protocol.P_SWIMS
	if car != null:
		flags |= Protocol.P_IN_CAR
	elif st.sneaks:
		flags |= Protocol.P_SNEAKS
	if st.reload_left > 0.0 and not in_sky or in_sky and st.tips.y < -0.3:
		flags |= Protocol.P_LOADS
	if st.packed or st.open > 0.0:
		flags |= Protocol.P_PACKED
	w.put_u16(eid)
	w.put_u8(flags)
	w.put_u8(st.slot | (st.spawns & 15) << 4)
	if car != null:
		w.put_u16(car.eid)
		w.put_u8(st.seat)
		if aims:
			w.put_u8(int(wrapf(st.yaw, 0.0, TAU) / TAU * 256.0) & 255)
			w.put_8(clampi(roundi(st.pitch * 80.0), -127, 127))
		return
	Protocol.put_pos(w, st.pos)
	w.put_u8(int(wrapf(st.yaw, 0.0, TAU) / TAU * 256.0) & 255)
	var up := clampi(roundi(st.pitch * 80.0), -120, 120)
	if st.down > FootMotor.GETS_UP:
		up = Protocol.LIES
	elif st.open > 0.0:
		up = Protocol.HANGS
	elif FootMotor.rushes(st) and st.alive:
		up = Protocol.DIVES
	elif rest != 0 and st.alive:
		up = rest
	w.put_8(up)
	w.put_8(clampi(roundi(st.vel.x * 10.0), -127, 127))
	w.put_8(clampi(roundi(st.vel.z * 10.0), -127, 127))
