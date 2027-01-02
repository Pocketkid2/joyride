class_name Protocol
extends RefCounted
## Wire format. Every packet starts with one byte naming its type; all numbers are
## little-endian. docs/NETCODE.md has the reasons.

# --- client to server
const C_HELLO := 1 ## u16 protocol (stays first for ever), string name, string token of this copy of the game, u16 who one is, see Outfit.body, or 0, u64 their build and face, see Outfit.AXIS, or 0
const C_INPUT := 2 ## u32 newest snapshot received, u32 newest seq, u8 count, then commands, newest first
const C_BUY := 3 ## u8 store and thing, see Stores.code
const C_CHAT := 4 ## string
const C_LEAVE := 5
const C_JOB := 7 ## u8 what, u16 which: begin or give up a job, or who is in one's crew, see Jobs
const C_PICK := 8 ## u16 which row of the DeskMenu that is open
const C_WEAR := 6 ## u64 what one would like to look like, see Outfit: bought at the store one stands in
const C_BODY := 9 ## u16 who one is from now on, see Outfit.body, u64 their build and face: that is free
const C_TAXI := 11 ## u8 which of the TaxiStops one wants to be taken to
const C_MODS := 10 ## u16 the paint and u8 the tint that one's car is to have, see Mods

# --- server to client
const S_WELCOME := 16 ## u16 own entity, u32 the fingerprint of the island, u32 tick
const S_REJECT := 17 ## string why
const S_SNAPSHOT := 18 ## see GameServer._snapshot_for
const S_ENTER := 19 ## u32 tick, u8 n, n x (what never changes, what does): now you see them
const S_GONE := 20 ## u32 tick, u8 n, n x u16: and now you do not
const S_ROSTER := 21 ## u8 n, n x (u16 entity, string name): everybody who is playing
const S_BOARD := 22 ## u8 how long the server works on a tick in tenths of a ms, u8 n, n x (u16 entity, u32 cash, u16 ping, i16 x, i16 z, u8 heat level | 8 if they have cargo)
const S_SHOT := 23 ## u16 who, u8 weapon, v3 from, u8 n, n x (direction, u8 metres / 2)
const S_HIT := 24 ## to the shooter: u16 whom, u8 damage, u8 1 if that was the end
const S_HURT := 25 ## u8 damage, v3 from where
const S_BOOM := 26 ## v3, u8 how big, see Flyer, u16 the grenade or rocket that was, or 0
const S_NOTE := 27 ## u8 tone, string
const S_CHAT := 28 ## string who, string what
const S_DROPS := 29 ## u8 n, n x (u16 id, v3, u16 pay, u8 CARGO, TIDE or RIDER, u16 seconds it stays). With IN_TRUNK the id is that of the car it is in, with DRIVEN too somebody sits at its wheel
const S_JOB := 30 ## u8 what you have to take somewhere: NOTHING, CARGO, RIDER, COMING, DROPPED or STOWED, v3 where to, u16 seconds, u16 pay, u8 1 if it is you who has it, u8 n, n x u16 who else is in on it. If STOWED, u16 the car, v3 where that is, u8 1 if one of you drives it
const S_BUMP := 31 ## u16 car, u8 how hard: eighths of a m/s
const S_PANES := 32 ## u8 1 if they break now, 2 if they were broken before, 0 if there are new ones, then a u16 for each: windows of buildings
const S_FLY := 33 ## a grenade or a rocket, at its start or knocked off its way, see Flyer
const S_SWING := 34 ## u16 who, u8 weapon: begins to strike or to throw
const S_WEARS := 36 ## u16 who, u64 what they have bought to wear, see Outfit, u64 their build and face
const S_FALL := 35 ## u16 who has died or been knocked over, direction and strength of what hit them, u8 how high up of 254, or THROWN
const S_OFFERS := 37 ## u8 n, n x JobOffer: what there is to do, and the best of it. Each replaces the one with its number
const S_TASK := 38 ## u8 1 if one is at a job, then its JobTask
const S_CREW := 39 ## u8 n, n x u16 who is in one's crew, u8 m, m x (u16 who asks one along, u8 the number of the JobOffer, ASKS_CARGO, ASKS_RIDER, or 0 if it is into their crew)
const S_WORK := 40 ## u16 thousandths of a second that something takes one is doing, or 0 for no longer, string what
const S_RESULT := 41 ## u8 tone, string, string: how something went, in large letters
const S_MENU := 42 ## a DeskMenu, or one byte 255: there is none any more
const S_DARK := 43 ## u16 a bit for each police station that has no power
const S_MODS := 45 ## u16 a car, and what it has got in a mod shop: u16 its paint, u8 its tint. With nothing behind it: pick something for the one you sit in
const S_HOLDS := 46 ## u16 who, u8 the briefcase they carry from now on: 1 more than what a Crate looks like, or 0
const S_TRUNK := 47 ## u16 a car whose trunk somebody opens, to put something in or to take it out, u16 who, u8 twice what the Crate looks like, and 1 more if it goes in
const S_HOMES := 48 ## u16 n, n x u16: the homes that are for sale, u8 m, m x u16: one's own, u8 k, k x (u16, string whose it is): those one is invited to
const S_HOME_DOOR := 49 ## u16 twice the number of a home, and 1 more if it is its garage, u8 1 if that is open from now on
const S_SECRET := 50 ## u8 1 if the door of the Hideout opens for them, and 2 if it is open right now
const S_THUMP := 44 ## u16 whom a car has hit, u16 the car, u8 how hard
enum { NOTHING, CARGO, TIDE, RIDER, COMING, DROPPED, STOWED } ## what there is to deliver. RIDER is a person, COMING one who still walks to the car, DROPPED is cargo that one of you has to pick up again, and STOWED is in the trunk of a car
const IN_TRUNK := 16
const DRIVEN := 32
const ASKS_CARGO := 255 ## in place of the number of a JobOffer: to help with their cargo
const ASKS_RIDER := 254 ## or with their passenger
const THROWN := 255 ## in place of how high up: out of their car through the windshield, and this fast
const LIES := -128 ## sent as how far somebody looks up who lies on the ground, but will get up again
const HANGS := 127 ## and the same for who hangs under a parachute
const DIVES := 126 ## or falls so far that they lie on the air
const BASKS := 125 ## and for the people at the beach, see Bathers: on their back,
const PRONE := 124 ## on their front,
const SITS := 123 ## on a towel,
const LOUNGES := 122 ## in a low chair,
const PLAYS := 121 ## or on their feet with a volleyball

enum { PERSON, CAR, CRATE } ## kinds of entity: the lowest two bits of their flags
enum { NOTE_PLAIN, NOTE_GOOD, NOTE_BAD }

# Flags of a person
const P_ALIVE := 4
const P_AIMS := 8
const P_IN_CAR := 16
const P_SWIMS := 32
const P_PACKED := 64 ## wears a parachute
const P_LOADS := 128
const P_SNEAKS := P_IN_CAR | P_SWIMS ## nobody does both of that, so together they say something else
# In the air both hands are empty, and two of those say how somebody lies on it
const P_TIPS_AHEAD := P_AIMS
const P_TIPS_BACK := P_LOADS
# and of a car
const V_BRAKES := 4
const V_SIREN := 8
const V_HORN := 16
const V_LIT := 32
const V_DEAD := 64
const V_DRIVEN := 128


static func writer(type: int) -> StreamPeerBuffer:
	var w := StreamPeerBuffer.new()
	w.put_u8(type)
	return w


static func reader(data: PackedByteArray) -> StreamPeerBuffer:
	var r := StreamPeerBuffer.new()
	r.data_array = data
	return r


static func put_v3(w: StreamPeerBuffer, v: Vector3) -> void:
	w.put_float(v.x)
	w.put_float(v.y)
	w.put_float(v.z)


static func get_v3(r: StreamPeerBuffer) -> Vector3:
	var x := r.get_float()
	var y := r.get_float()
	return Vector3(x, y, r.get_float())


## Text that somebody sent, or nothing if it is no text. The engine's own way of
## reading it writes an error to the log for that, as often as somebody likes.
static func get_text(r: StreamPeerBuffer) -> String:
	if r.get_available_bytes() < 4:
		return ""
	var n := r.get_u32()
	if n > r.get_available_bytes():
		return ""
	var data: PackedByteArray = r.get_data(n)[1]
	var k := 0
	while k < n:
		var b := data[k]
		var more := 0 if b < 0x80 else (1 if b >> 5 == 6 else (2 if b >> 4 == 14 else (3 if b >> 3 == 30 else -1)))
		if b == 0 or more < 0 or k + more >= n:
			return ""
		var code := b if more == 0 else b & (0x3F >> more)
		for m in more:
			k += 1
			if data[k] >> 6 != 2:
				return ""
			code = code << 6 | data[k] & 0x3F
		if code < [0, 0x80, 0x800, 0x10000][more] or code > 0x10FFFF or code >= 0xD800 and code < 0xE000:
			return ""
		k += 1
	return data.get_string_from_utf8()


const STEPS: Array[float] = [1.0 / 64.0, 1.0 / 32.0, 1.0 / 16.0, 1.0 / 8.0] ## metres up and down that a place is good to
const FLOORS: Array[float] = [-200.0, 824.0, 2872.0, 6968.0, 15160.0] ## from where on each of them holds, and where the last ends


## A place in 8 bytes: two millimetres sideways, up to 8 km from the middle; and up and down
## 16 mm where people live, and coarser the higher up, where there is nothing to stand on.
static func put_pos(w: StreamPeerBuffer, p: Vector3) -> void:
	var x := clampi(roundi((p.x + 8192.0) * 512.0), 0, 0x7FFFFF)
	var z := clampi(roundi((p.z + 8192.0) * 512.0), 0, 0x7FFFFF)
	var k := 0
	while k < 3 and p.y >= FLOORS[k + 1]:
		k += 1
	w.put_u16(x & 0xFFFF)
	w.put_u16(z & 0xFFFF)
	w.put_u16((x >> 16) | (z >> 16) << 7 | k << 14)
	w.put_u16(clampi(roundi((p.y - FLOORS[k]) / STEPS[k]), 0, 0xFFFF))


static func get_pos(r: StreamPeerBuffer) -> Vector3:
	var x := r.get_u16()
	var z := r.get_u16()
	var high := r.get_u16()
	x |= (high & 127) << 16
	z |= (high >> 7 & 127) << 16
	var k := high >> 14
	return Vector3(x / 512.0 - 8192.0, r.get_u16() * STEPS[k] + FLOORS[k], z / 512.0 - 8192.0)


## Which way something lies, in 4 bytes: the largest of the four numbers follows from
## the others, so it is only said which one it is. Good to a tenth of a degree.
static func put_rot(w: StreamPeerBuffer, q: Quaternion) -> void:
	var v := [q.x, q.y, q.z, q.w]
	var top := 0
	for k in 4:
		if absf(v[k]) > absf(v[top]):
			top = k
	var bits := top
	for k in 4:
		if k != top:
			var x: float = v[k] if v[top] >= 0.0 else -v[k]
			bits = bits << 10 | clampi(roundi(x * 723.0) + 512, 0, 1023)
	w.put_u32(bits)


static func get_rot(r: StreamPeerBuffer) -> Quaternion:
	var bits := r.get_u32()
	var top := bits >> 30
	var v := [0.0, 0.0, 0.0, 0.0]
	var sum := 0.0
	for k in [3, 2, 1, 0]:
		if k != top:
			v[k] = ((bits & 1023) - 512) / 723.0
			sum += v[k] * v[k]
			bits >>= 10
	v[top] = sqrt(maxf(1.0 - sum, 0.0))
	return Quaternion(v[0], v[1], v[2], v[3]).normalized()



static func put_dir(w: StreamPeerBuffer, d: Vector3) -> void:
	w.put_16(clampi(roundi(d.x * 32767.0), -32767, 32767))
	w.put_16(clampi(roundi(d.y * 32767.0), -32767, 32767))
	w.put_16(clampi(roundi(d.z * 32767.0), -32767, 32767))


static func get_dir(r: StreamPeerBuffer) -> Vector3:
	var x := r.get_16()
	var y := r.get_16()
	return Vector3(x, y, r.get_16()) / 32767.0
