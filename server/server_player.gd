class_name ServerPlayer
extends RefCounted
## A connected player as the server sees them.

var peer := 0
var name := ""
var token := "" ## hash of what their copy of the game calls itself
var body: Person
var inputs: Array[InputCmd] = []
var last_seq := -1 ## last command simulated
var newest_seq := -1 ## last command received
var last_cmd := InputCmd.new()
var starved := 0
var owed := 3.0 ## ticks they may still make up for, by moving two commands in one
var ping_ms := 0
var rewind := NetConfig.MAX_REWIND_TICKS

var cash := 0
var respawn_tick := 0
var protect_until := 0
var last_hurt := -10000

## From how much heat on one has so many stars. The first deeds count for little, and
## the last star takes a small war.
const STARS: Array[float] = [10.0, 35.0, 65.0, 92.0]

## How badly they are wanted, 0 to 100, and when police last had them in view.
var heat := 0.0
var seen_tick := 0

var next_unit := -1 ## and the tick at which another car gets to where they are

## The cargo they have in their hand. The other one is free, so there is nothing in it then that
## takes both.
var cargo: Crate = null:
	set(c):
		if (c != null) != (cargo != null):
			_takes_hold(c != null)
		cargo = c
var _put_by := -1 ## the weapon they have put away for that
var cargo_until := 0
var fare: Fare = null ## or whom they take somewhere, see Fares
var haul: Haul = null ## and with whom, see Hauls. They may be in on it without having either
var wore_at := -1000 ## when they last bought something to wear
var was_at := -1000 ## and when they last became somebody else
var said_at := 0 ## when they last wrote something

# --- what is theirs, see Fleet
var places := 0 ## a bit for a garage, for a boat slip and for a hangar
var fleet: Array = [] ## Fleet.Kept
var giving_up := false ## they are looking for something to give up
var homes: Array = [] ## Estate.Deed
var at_home: Homes.Where = null ## what the list they have open is about, if it is a home
var home_page := 0 ## which page of it
var listed: Array = [] ## and who is on that
var killer: ServerPlayer = null ## who got them last, if that was a player
var own_clothes := -1 ## what they had chosen to wear before they put on a uniform, or -1
var drove: Car = null ## the car they sat at the wheel of last
var had := 0 ## the weapons that were taken from them while they sit in a cell
var told_empty := -10000 ## when they last heard that there is nothing left in a register

# --- what they are at, see Jobs
var job: Job = null
var told := PackedByteArray([0, 0]) ## and what they know of it
var crew: Array[ServerPlayer] = [self] ## the same list for all who are in it
var asked := {} ## the entity of somebody who asks them -> the Job or the Haul they are to come along to, or null for the crew
var no_to := {} ## and of those they have said no to -> until when these cannot ask again
var knows_asking := false ## they have been told once that one can ask others along
var medals := {} ## the key of a challenge -> 1 to 3
var jumps := 0 ## a bit for each ramp they have jumped off
var bridges := 0 ## and for each bridge they have flown under
var secret := false ## they have once done every race and every challenge, see Secret

# --- whom they are told about
var knows := {} ## entity number -> version they are known to have
var sent := {} ## snapshot tick -> what was in it: numbers and versions, in turn
var near: Array[Ent] = [] ## the nearest first
var stride := PackedByteArray()
var going := PackedInt32Array() ## what they have to be told is gone
var met := 0 ## when they joined


## The weapons that are theirs, even if somebody else has them right now.
func owned() -> int:
	return body.st.owned | had


func level() -> int:
	return stars(heat)


func _takes_hold(of_it: bool) -> void:
	var st := body.st
	st.carries = of_it
	if of_it and not WeaponDB.ONE_HAND[st.slot]:
		_put_by = st.slot
		st.slot = WeaponDB.FISTS
		st.reload_left = 0.0
		st.wind = 0.0
	elif not of_it:
		if _put_by >= 0 and st.slot == WeaponDB.FISTS and st.owned & (1 << _put_by):
			st.slot = _put_by
		_put_by = -1


## What they have chosen to wear when they are not on duty.
func clothes() -> int:
	var now := own_clothes if own_clothes >= 0 else body.chosen
	return now & Outfit.BADGE - 1 if now & 1 else 0


static func stars(how_hot: float) -> int:
	var n := 0
	while n < STARS.size() and how_hot >= STARS[n]:
		n += 1
	return n


## Commands wait here for their tick. Whoever sends more of them than there are
## ticks gains nothing: what is too much is thrown away.
func take_command() -> InputCmd:
	if inputs.is_empty():
		starved += 1
		owed = minf(owed + 1.0, 30.0)
		return null
	starved = 0
	return inputs.pop_front()
