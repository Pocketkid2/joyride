class_name BodyMoves
extends RefCounted
## What people do besides walking: punch, jump, get into a car, sit there and get out.
##
## Everything is said as places: where the hips are, and where hands and feet are to be.
## person.gdshader finds out how knees and elbows bend for that, and mixes it with the
## walk it knows by itself. Punches are places as one sees them oneself; whatever has to
## do with a car is said as the car has it, so that nobody is left behind if it rolls.

const HIPS := 0.96 ## how high they are on somebody who stands upright

## How long it takes: to open the door, step up to the seat, set a foot in, sit down,
## pull the other foot in, and close the door. And the same the other way round.
const _IN: Array[float] = [0.20, 0.17, 0.17, 0.16, 0.14, 0.20]
const _OUT: Array[float] = [0.17, 0.16, 0.18, 0.16, 0.20]
const WALK_UP := 0.45 ## at most this long to the door
const DRAG: Array[float] = [0.16, 0.36] ## and that long to take hold of whoever sits there, and to pull them out


## How somebody stands or sits.
class Pose:
	var at := Vector3(0, HIPS, 0) ## the middle of the hips
	var low := 0.0 ## how high whatever carries them is: only on a boat that is not 0
	var yaw := 0.0
	var chest := Vector4.ZERO ## leans forward, turned to the left, to the side, nods
	var foot_l := Vector3(-0.1, 0.09, 0)
	var foot_r := Vector3(0.1, 0.09, 0)
	var hand_l := Vector3(-0.23, 0.92, 0)
	var hand_r := Vector3(0.23, 0.92, 0)
	var feet := 1.0 ## how much of that counts, and not what arms and legs do by themselves
	var left := 0.0
	var right := 0.0
	var fist_l := 0.0
	var fist_r := 0.0
	var door := 0.0
	var gone := false ## out of sight, on the way here


	func to(b: Pose, t: float) -> Pose:
		var p := Pose.new()
		p.at = at.lerp(b.at, t)
		p.low = lerpf(low, b.low, t)
		p.yaw = lerp_angle(yaw, b.yaw, t)
		p.chest = chest.lerp(b.chest, t)
		p.foot_l = _stride(foot_l, b.foot_l, t)
		p.foot_r = _stride(foot_r, b.foot_r, t)
		p.hand_l = hand_l.lerp(b.hand_l, t)
		p.hand_r = hand_r.lerp(b.hand_r, t)
		p.feet = lerpf(feet, b.feet, t)
		p.left = lerpf(left, b.left, t)
		p.right = lerpf(right, b.right, t)
		p.fist_l = lerpf(fist_l, b.fist_l, t)
		p.fist_r = lerpf(fist_r, b.fist_r, t)
		p.door = lerpf(door, b.door, t)
		return p


	## A foot that goes somewhere is lifted on the way.
	static func _stride(a: Vector3, b: Vector3, t: float) -> Vector3:
		return a.lerp(b, t) + Vector3(0, sin(PI * t) * minf(a.distance_to(b) * 0.3, 0.11), 0)


# What the shader is told, see person.gdshader.
var hand_l := Vector4.ZERO
var hand_r := Vector4.ZERO
var foot_l := Vector4.ZERO
var foot_r := Vector4.ZERO
var hips := Vector4.ZERO
var chest := Vector4.ZERO
var fists := Vector2.ZERO
var turn_l := Vector4.ZERO
var turn_r := Vector4.ZERO
var gun := Vector4.ZERO

var hold := GunHold.new()

var car: Remote = null ## the one they sit in, or get in or out of
var seat := 0
var place := Transform3D.IDENTITY ## where to draw them, as long as there is a car
var walks := 0.0 ## how fast, on the way to the door
var size := 1.0 ## how tall they are drawn: nobody reaches further up under a roof than the seats are made for

var _keys: Array[Pose] = []
var _times: Array[float] = []
var _t := 0.0
var _leaves := false
var _dragged := false ## out of the car, by somebody at the same door
var _door := 0
var _side := -1.0
var _boards := false ## it is a boat, and they are on their way aboard or off it
var _leads := 1.0 ## the foot that goes first: 1 is the right one
var _step := 0
var footfalls := 0 ## how many steps they have taken there that one would hear
var hidden := false ## they are behind a door
var raised := 0.0 ## how far a weapon is up in a car, or how far they are out of its window
var lefty := false ## they hold it in the left hand
var head := Vector3.ZERO ## how far that is turned to the left then, and up, and where the knees point
var _is_out := false
var _aims_at := Vector3.FORWARD ## as the car has it
var _shows := Vector3.FORWARD ## where they hold the weapon: there, if the car is not in the way
var _dodges := Vector2.ZERO ## how far beside that and over it they hold the weapon, because their car is in the way
var _wants := Vector2.ZERO
var _looked := 0.0 ## seconds until they look again how far that has to be
var _fist := Vector3.ZERO
var _armed := 0 ## with what
var _slump := 0.0 ## how far they have sunk forward: that is how one sits there dead

var _blow := -1.0 ## seconds since the last punch, below 0 if there is none
var _kind := 0
var _blows := 0
var _air := 0.0
var _landed := 0.0
var _flying := 0.0


# ------------------------------------------------------------ fists, and in the air

func punch() -> void:
	# Left, right, a hook with the left, one from below with the right.
	_kind = _blows % 4 if _blow >= 0.0 and _blow < 1.2 else 0
	if hold.single: # the left hand has something in it
		_kind |= 1
	_blows = _kind + 1
	_blow = 0.0


## Everything done on foot. `guards` if the fists are up, `up` is how fast one flies.
func on_foot(delta: float, stands: float, guards: bool, flies: bool) -> void:
	hand_l = Vector4.ZERO
	hand_r = Vector4.ZERO
	foot_l = Vector4.ZERO
	foot_r = Vector4.ZERO
	hips = Vector4.ZERO
	chest = Vector4.ZERO
	fists = Vector2.ZERO
	turn_l = Vector4.ZERO
	turn_r = Vector4.ZERO
	gun = Vector4.ZERO
	if _blow >= 0.0 or guards or _guard > 0.0:
		_box(delta, stands, guards)
	if flies:
		_flying += delta
	elif _flying > 0.0:
		_landed = clampf(_flying * 0.6, 0.0, 0.5)
		_flying = 0.0
	_air = move_toward(_air, 1.0 if flies and _flying > 0.05 else 0.0, delta * 7.0)
	_landed = maxf(_landed - delta * 1.6, 0.0)
	if _air > 0.0:
		# Off with both legs, one knee up on the way, and down with both again. Whoever ran goes in one long step.
		var high := sin(PI * smoothstep(0.0, 0.62, _flying))
		var leap := 1.0 - stands
		foot_l = Vector4(-0.10, 0.13 + 0.22 * high, lerpf(-0.05 - 0.17 * high, -0.10 - 0.40 * high, leap), maxf(foot_l.w, _air))
		foot_r = Vector4(0.11, 0.12 + lerpf(0.09, 0.27, leap) * high, lerpf(0.05 + 0.11 * high, 0.10 + 0.46 * high, leap), maxf(foot_r.w, _air))
		if hand_l.w == 0.0:
			hand_l = Vector4(-0.44, 1.06 + 0.20 * high, lerpf(-0.10 - 0.10 * high, 0.22 * high, leap), _air * 0.75)
			hand_r = Vector4(0.44, 1.04 + 0.17 * high, lerpf(-0.06 - 0.08 * high, -0.10 - 0.28 * high, leap), _air * 0.75)
		chest.x += _air * 0.12
	if _landed > 0.0:
		hips.y -= _landed * 0.42
		chest.x += _landed * 0.7


var _guard := 0.0
var _up := 0.0 ## how far the hands are


func _box(delta: float, stands: float, guards: bool) -> void:
	if _blow >= 0.0:
		_blow += delta
		if _blow > 1.4:
			_blow = -1.0
	_guard = move_toward(_guard, 1.0 if guards or _blow >= 0.0 and _blow < 1.0 else 0.0, delta * (14.0 if _blow >= 0.0 and _blow < 0.2 else 4.0))
	var g := _guard
	var left := Vector3(-0.10, 1.40, -0.30)
	var right := Vector3(0.12, 1.36, -0.21)
	var twist := -0.25
	var lean := 0.10
	var turn := -0.15
	var ahead := 0.0
	if _blow >= 0.0:
		# Out in a tenth of a second, back in twice that.
		var out := smoothstep(0.0, 0.10, _blow) * (1.0 - smoothstep(0.15, 0.36, _blow))
		match _kind:
			0:
				left = left.lerp(Vector3(-0.02, 1.47, -0.74), out)
				twist = lerpf(twist, -0.62, out)
				ahead = 0.06 * out
			1:
				right = right.lerp(Vector3(0.0, 1.46, -0.80), out)
				twist = lerpf(twist, 0.72, out)
				turn = lerpf(turn, 0.45, out)
				ahead = 0.10 * out
				lean += 0.10 * out
			2: # round from the side
				left = left.lerp(Vector3(-0.42, 1.42, -0.34), smoothstep(0.0, 0.05, _blow) * (1.0 - smoothstep(0.05, 0.11, _blow))).lerp(Vector3(0.10, 1.48, -0.52), smoothstep(0.05, 0.12, _blow) * (1.0 - smoothstep(0.17, 0.38, _blow)))
				twist = lerpf(twist, -0.95, out)
				turn = lerpf(turn, -0.5, out)
			3: # up from below
				right = right.lerp(Vector3(0.16, 1.05, -0.20), smoothstep(0.0, 0.05, _blow) * (1.0 - smoothstep(0.05, 0.11, _blow))).lerp(Vector3(0.02, 1.58, -0.46), smoothstep(0.05, 0.13, _blow) * (1.0 - smoothstep(0.17, 0.38, _blow)))
				twist = lerpf(twist, 0.62, out)
				turn = lerpf(turn, 0.35, out)
				lean -= 0.16 * out
	hand_l = Vector4(left.x, left.y, left.z, g)
	hand_r = Vector4(right.x, right.y, right.z, g)
	fists = Vector2(g, g)
	chest = Vector4(lean, twist, 0.0, 0.05) * g
	hips = Vector4(0.0, -0.045 * g * stands, -ahead * g, turn * g * stands)
	# One foot ahead of the other, as long as one stands.
	var w := g * stands
	foot_l = Vector4(-0.13, 0.09, -0.22, w)
	foot_r = Vector4(0.15, 0.10 + 0.05 * absf(ahead) * 10.0, 0.20, w)


const CROUCH := 0.27 ## how far down the hips are of somebody who sneaks
const STOOPS := 0.42 ## and how far they lean forward

var stoops := 0.0 ## how far they do just now: what they aim with does not go along with that
var drops := 0.0


## Bent down, after on_foot. `how` goes from 0 to 1, `stands` is 1 for somebody who does not walk, `beat` how far
## they are with a stride.
func sneak(how: float, stands: float, beat: float) -> void:
	var w := smoothstep(0.0, 1.0, how)
	stoops = STOOPS * w
	drops = CROUCH * w
	if w == 0.0:
		return
	hips.y -= drops
	chest.x += stoops
	chest.w -= stoops * 0.35 # and looks ahead all the same
	if foot_l.w == 0.0 and stands > 0.0:
		foot_l = Vector4(-0.14, 0.09, -0.21, w * stands)
		foot_r = Vector4(0.15, 0.10, 0.19, w * stands)
	if hand_l.w > 0.0 or hand_r.w > 0.0: # with their fists up
		hand_l += Vector4(0.0, -drops - 0.08 * w, -0.17 * w, 0.0)
		hand_r += Vector4(0.0, -drops - 0.08 * w, -0.17 * w, 0.0)
		return
	var swing := cos(beat * TAU) * 0.05 * (1.0 - stands)
	hand_l = Vector4(-0.25, 0.93, -0.36 + swing, w * 0.8)
	hand_r = Vector4(0.24, 0.97, -0.40 - swing, w * 0.8)
	fists = Vector2(0.30, 0.30)


var _airs := 0.0 ## for how long they have been falling, or gliding


## Flat on the air, arms and legs apart, after on_foot. The whole of them is turned over by
## Remote; here they still stand upright. `ahead` is where they push themselves: the arms go
## back along the body for ahead, and down against the air for back, below 0.
func dive(delta: float, how: float, ahead := 0.0) -> void:
	if how <= 0.0:
		return
	_airs += delta
	var w := smoothstep(0.0, 1.0, how)
	var a := sin(_airs * 13.0) * 0.022
	var b := sin(_airs * 9.7 + 1.0) * 0.022
	var fore := smoothstep(0.0, 1.0, ahead)
	var back := smoothstep(0.0, 1.0, -ahead)
	var hand := Vector3(0.60, 1.60, 0.13).lerp(Vector3(0.47, 0.93, 0.17), fore).lerp(Vector3(0.62, 1.42, -0.27), back)
	var foot := Vector3(0.27, 0.29, 0.33).lerp(Vector3(0.13, 0.10, 0.10), fore).lerp(Vector3(0.29, 0.20, -0.02), back)
	hand_l = _over(hand_l, Vector3(-hand.x + b, hand.y + a, hand.z + b), w)
	hand_r = _over(hand_r, Vector3(hand.x + a, hand.y + b, hand.z + a), w)
	foot_l = _over(foot_l, Vector3(-foot.x + a, foot.y + b, foot.z + a), w)
	foot_r = _over(foot_r, Vector3(foot.x + b, foot.y + a, foot.z + b), w)
	chest += Vector4(-0.24, 0.0, 0.0, -0.42) * w
	fists = fists.lerp(Vector2(0.05, 0.05), w)


## Under a parachute: they hang from their shoulders, and a hand on each side pulls it down
## where they want to go. `pulls` is how far, left and right; `ahead` as in dive: the legs
## trail behind when it goes fast, and swing out in front when it is slowed down.
func hang(delta: float, how: float, pulls: Vector2, ahead := 0.0) -> void:
	if how <= 0.0:
		return
	_airs += delta
	var w := smoothstep(0.0, 1.0, how)
	var a := sin(_airs * 1.7) * 0.02
	hand_l = _over(hand_l, Vector3(-0.235 - pulls.x * 0.07, 1.865 - pulls.x * 0.42, -0.10 - pulls.x * 0.06), w)
	hand_r = _over(hand_r, Vector3(0.235 + pulls.y * 0.07, 1.865 - pulls.y * 0.42, -0.10 - pulls.y * 0.06), w)
	var swing := 0.20 * maxf(ahead, 0.0) + 0.30 * minf(ahead, 0.0)
	foot_l = _over(foot_l, Vector3(-0.115, 0.15 + absf(swing) * 0.25, 0.07 + a + swing), w)
	foot_r = _over(foot_r, Vector3(0.115, 0.17 + absf(swing) * 0.25, -0.09 - a + swing), w)
	chest += Vector4(-0.05, 0.0, 0.0, 0.10) * w
	fists = fists.lerp(Vector2(0.9, 0.9), w)


static func _over(was: Vector4, to: Vector3, w: float) -> Vector4:
	if was.w == 0.0:
		return Vector4(to.x, to.y, to.z, w)
	return was.lerp(Vector4(to.x, to.y, to.z, 1.0), w)


const AT_SIDE := Vector3(-0.305, 0.845, 0.0) ## the middle of a fist with something heavy in it

## With a briefcase in the left hand, after all the rest. It hangs from that hand and goes along a
## little with each step: `beat` is how far they are with a stride, `pace` how fast they go, and `lean`
## how far that alone makes them lean forward. `trunk` is how far they have reached into one, 0 to 1, and `over`
## how high they lift it for that.
func carry(beat: float, pace: float, run: float, lean: float, trunk: float, over := 0.98) -> void:
	var swing := cos(beat * TAU) * (0.045 + 0.055 * run) * smoothstep(0.2, 1.6, pace)
	var at := (AT_SIDE + Vector3(0, 0.012 * absf(swing) * 10.0, swing)).lerp(Vector3(-0.17, over, -0.80), trunk)
	chest.x += 0.34 * trunk
	hips += Vector4(0, -0.05, 0, 0) * trunk
	chest.z += 0.035 * (1.0 - trunk) # it pulls them over
	var up := Basis(Vector3.UP, chest.y) * Basis(Vector3.RIGHT, -chest.x - lean) * Basis(Vector3.BACK, chest.z)
	var by := up.transposed()
	var fist := GunKit.wrist(Basis(Vector3.RIGHT, -swing * 0.9) * GunKit.hand(Vector3(0, 0, -1), Vector3(0, -1, 0)), at, -1.0)
	var p := GunHold.WAIST + by * (fist.origin - GunHold.WAIST)
	hand_l = Vector4(p.x, p.y, p.z, 1.0)
	turn_l = GunHold._four(by * fist.basis)
	fists.x = 0.95


var toes := Vector2.ZERO ## how far those of each foot point up, left and right, while they rest
var gaze := Vector3.ZERO ## how far the head is turned to the left, and up, and how far it goes to and fro

const LOW := 0.13 ## how high the middle of the hips is above the ground when one lies or sits on it
const SEAT := 0.34 ## and in a low chair

## Lying on a towel, or sitting on it or in a low chair, after on_foot. Whoever lies still stands upright
## here: Remote turns the whole of them over, so that the ground is behind their back, or in front of
## their chest. `who` is any number of theirs, by which they have a way of their own to do it.
func rest(kind: int, who: int, how: float) -> void:
	if how <= 0.0:
		return
	var w := smoothstep(0.0, 1.0, how)
	var own := (who >> 2) % 3
	var l := Vector3(-0.33, 0.88, 0.06) # the hands
	var r := Vector3(0.33, 0.88, 0.06)
	var fl := Vector3(-0.11, 0.10, 0.03)
	var fr := Vector3(0.11, 0.10, 0.03)
	var at := Vector3.ZERO
	var leans := Vector4.ZERO
	toes = Vector2(-0.35, -0.35)
	gaze = Vector3.ZERO
	match kind:
		Protocol.BASKS:
			if own == 0: # the hands behind the head
				l = Vector3(-0.09, 1.63, 0.09)
				r = Vector3(0.09, 1.63, 0.09)
			elif own == 1:
				r = Vector3(0.04, 1.12, -0.15)
			if who & 1: # one knee up
				fr = Vector3(0.13, 0.40, 0.04)
				toes.y = -1.5
			gaze = Vector3(0.25 * (own - 1), 0.12, 0.10)
		Protocol.PRONE:
			if own == 0: # up on their elbows
				leans.x = -0.42
				l = Vector3(-0.10, 1.57, -0.02)
				r = Vector3(0.10, 1.57, -0.02)
				gaze = Vector3(0.0, 0.95, 0.14)
			else:
				l = Vector3(-0.17, 1.66, -0.07)
				r = Vector3(0.17, 1.66, -0.07)
				gaze = Vector3(1.25 if own == 1 else -1.25, 0.0, 0.0)
			toes = Vector2(-1.45, -1.45)
			fl.z = -0.02
			fr.z = -0.02
			if own == 0 and who & 1: # and the shins
				fl = Vector3(-0.07, 0.52, 0.37)
				fr = Vector3(0.06, 0.45, 0.33)
		Protocol.SITS:
			at = Vector3(0, LOW, 0.12)
			if own == 0: # the arms round the knees
				leans.x = 0.46
				fl = Vector3(-0.12, 0.09, -0.40)
				fr = Vector3(0.11, 0.09, -0.37)
				l = Vector3(0.04, 0.34, -0.37)
				r = Vector3(-0.03, 0.29, -0.37)
				toes = Vector2.ZERO
			elif own == 1: # leaning back on their hands, with their legs out
				leans.x = -0.40
				fl = Vector3(-0.10, 0.08, -0.68)
				fr = Vector3(0.12, 0.08, -0.69)
				l = Vector3(-0.27, 0.09, 0.42)
				r = Vector3(0.27, 0.09, 0.42)
				toes = Vector2(1.15, 1.25)
			else:
				leans.x = -0.10
				fl = Vector3(-0.12, 0.08, -0.68)
				fr = Vector3(0.12, 0.09, -0.30)
				l = Vector3(-0.27, 0.09, 0.32)
				r = Vector3(0.15, 0.46, -0.20)
				toes = Vector2(1.2, 0.0)
			gaze = Vector3(0.0, 0.05, 0.35)
		Protocol.LOUNGES:
			at = Vector3(0, SEAT, 0.06)
			leans.x = -0.42
			fl = Vector3(-0.13, 0.09, -0.60)
			fr = Vector3(0.13, 0.09, -0.56 if own > 0 else -0.68)
			l = Vector3(-0.29, 0.50, -0.14)
			r = Vector3(0.29, 0.50, -0.14)
			toes = Vector2(0.25, 0.25 if own > 0 else 0.6)
			gaze = Vector3(0.0, 0.05, 0.30)
	hand_l = _over(hand_l, l, w)
	hand_r = _over(hand_r, r, w)
	foot_l = _over(foot_l, fl, w)
	foot_r = _over(foot_r, fr, w)
	if at != Vector3.ZERO:
		hips += Vector4(at.x, at.y - HIPS, at.z, 0.0) * w
	chest += leans * w
	fists = Vector2(0.15, 0.15)


## With a volleyball, after on_foot: on bent knees until it comes, then both arms under it, or over their
## head. `ball` is how near in time they touch it, from 0 to 1, whether that is above their head, and where
## they see it: how far to the left, and how far up.
func play(ball: Vector4) -> void:
	var near := smoothstep(0.0, 1.0, ball.x)
	var high := ball.y
	var hands := Vector3(0.17, 1.06, -0.33).lerp(Vector3(0.035, 0.90, -0.50).lerp(Vector3(0.12, 1.96, -0.19), high), near)
	hand_l = Vector4(-hands.x, hands.y, hands.z, 1.0)
	hand_r = Vector4(hands.x, hands.y, hands.z, 1.0)
	foot_l = Vector4(-0.21, 0.09, -0.10, 1.0)
	foot_r = Vector4(0.21, 0.09, 0.10, 1.0)
	hips.y -= 0.11 * (1.0 - near * 0.8)
	chest += Vector4(0.22 * (1.0 - near * high), ball.z * 0.6 * (1.0 - near), 0.0, -ball.w * 0.8)
	fists = Vector2(0.1, 0.1).lerp(Vector2(0.5, 0.5), near * (1.0 - high))


## Whether whoever rests like that lies there.
static func lies_down(kind: int) -> bool:
	return kind == Protocol.BASKS or kind == Protocol.PRONE


## Where the whole of somebody is drawn who rests at a place: on their back or on their front, and the
## way the ground goes there. `how` is how far they are down.
static func laid(kind: int, at: Vector3, yaw: float, tall: float, slope: Basis, how: float) -> Transform3D:
	var w := smoothstep(0.0, 1.0, how)
	var b := Basis(Vector3.UP, yaw)
	if not lies_down(kind):
		return Transform3D((Basis.IDENTITY.slerp(slope, w) * b).scaled_local(Vector3.ONE * tall), at)
	var over := b * Basis(Vector3.RIGHT, PI * 0.5)
	if kind == Protocol.PRONE:
		over = over * Basis(Vector3.UP, PI)
	over = b.slerp(slope * over, w)
	var middle := Vector3(0, HIPS * tall, 0)
	var on := at + slope * (b * Vector3(0, LOW * tall, 0.06 * tall))
	return Transform3D(over.scaled_local(Vector3.ONE * tall), (at + middle).lerp(on, w) - over * middle)


## Both hands up, for as long as somebody is told to or is afraid.
func surrender(delta: float, on: bool) -> void:
	_up = move_toward(_up, 1.0 if on else 0.0, delta * 4.0)
	if _up == 0.0:
		return
	var w := smoothstep(0.0, 1.0, _up)
	hand_l = Vector4(-0.34, 1.76, -0.14, w)
	hand_r = Vector4(0.34, 1.74, -0.14, w)
	chest.x -= 0.05 * w
	foot_l = Vector4(-0.13, 0.09, 0.02, w)
	foot_r = Vector4(0.13, 0.09, 0.02, w)


func idle() -> bool:
	return _guard == 0.0 and _up == 0.0 and _blow < 0.0 and _air == 0.0 and _landed == 0.0 and _flying == 0.0 and car == null


# ------------------------------------------------------------ aboard a boat, and off it

## Upright with both feet at a place on deck or ashore.
static func _stands(at: Vector3, yaw: float) -> Pose:
	var p := Pose.new()
	var right := Basis(Vector3.UP, yaw) * Vector3.RIGHT
	p.at = at + Vector3(0, HIPS - 0.015, 0)
	p.low = at.y
	p.yaw = yaw
	p.foot_l = at + Vector3(0, 0.09, 0) - right * 0.1
	p.foot_r = at + Vector3(0, 0.09, 0) + right * 0.1
	_hangs(p, right)
	return p


## Arms down, wherever the hips are.
static func _hangs(p: Pose, right: Vector3) -> void:
	p.hand_l = p.at - right * 0.25 + Vector3(0, -0.04, 0)
	p.hand_r = p.at + right * 0.25 + Vector3(0, -0.04, 0)
	p.left = 0.0
	p.right = 0.0
	p.fist_l = 0.0
	p.fist_r = 0.0


## Arms out a little, so as not to fall.
static func _balances(p: Pose, right: Vector3, ahead: Vector3, how: float) -> void:
	p.hand_l = p.at - right * 0.48 + ahead * 0.16 + Vector3(0, 0.16, 0)
	p.hand_r = p.at + right * 0.48 + ahead * 0.16 + Vector3(0, 0.16, 0)
	p.left = how
	p.right = how


func _lead_foot(p: Pose, at: Vector3) -> void:
	if _leads > 0.0:
		p.foot_r = at
	else:
		p.foot_l = at


func _other_foot(p: Pose, at: Vector3) -> void:
	if _leads > 0.0:
		p.foot_l = at
	else:
		p.foot_r = at


func _aboard_by(legs: Array[Boarding.Leg], on: Pose) -> void:
	_boards = true
	for k in range(1, legs.size()):
		_leg(legs, k)
	var m := car.model
	var pose := CraftDB.pose(m, seat)
	var long := Boarding.SITS[pose]
	if pose == CraftDB.RIDES:
		_go(_swings(on, legs[-1].at), long * 0.5)
		_go(on, long * 0.5)
	elif pose == CraftDB.SITS:
		_go(_stands(legs[-1].at, on.yaw), long * 0.3)
		_go(_sinks(on, legs[-1].at), long * 0.35)
		_go(on, long * 0.35)
	else:
		_go(on, long)


func _off_by(legs: Array[Boarding.Leg]) -> void:
	_boards = true
	var on := _keys[0]
	var pose := CraftDB.pose(car.model, seat)
	var long := Boarding.SITS[pose]
	if pose == CraftDB.RIDES:
		_go(_swings(on, legs[0].at), long * 0.5)
		_go(_stands(legs[0].at, on.yaw), long * 0.5)
	elif pose == CraftDB.SITS:
		_go(_sinks(on, legs[0].at), long * 0.45)
		_go(_stands(legs[0].at, on.yaw), long * 0.55)
	else:
		_go(_stands(legs[0].at, on.yaw), long)
	for k in range(1, legs.size()):
		_leg(legs, k)
	_keys[-1].feet = 0.0


## Astride already, with the far leg still in the air behind them, and standing on the near one.
func _swings(on: Pose, from: Vector3) -> Pose:
	var p := _copy(on)
	var s := 1.0 if from.x > 0.0 else -1.0
	p.at = on.at + Vector3(s * 0.20, 0.24, 0.10)
	p.low = p.at.y - HIPS
	p.chest = Vector4(0.42, 0.0, s * 0.12, -0.1)
	var near := Vector3(from.x, from.y + 0.09, from.z)
	var far := on.at + Vector3(-s * 0.02, 0.16, 0.56)
	p.foot_l = near if s < 0.0 else far
	p.foot_r = far if s < 0.0 else near
	p.feet = 1.0
	return p


## Halfway between standing in front of a seat and sitting on it.
func _sinks(on: Pose, from: Vector3) -> Pose:
	var p := _stands(from, on.yaw)
	p.at = (from + Vector3(0, HIPS, 0)).lerp(on.at, 0.55)
	p.low = p.at.y - HIPS
	p.chest = Vector4(0.45, 0.0, 0.0, 0.05)
	p.foot_l = _stands(from, on.yaw).foot_l.lerp(on.foot_l, 0.5)
	p.foot_r = _stands(from, on.yaw).foot_r.lerp(on.foot_r, 0.5)
	p.hand_l = p.at.lerp(on.hand_l, 0.7)
	p.hand_r = p.at.lerp(on.hand_r, 0.7)
	p.left = on.left * 0.6
	p.right = on.right * 0.6
	return p


func _leg(legs: Array[Boarding.Leg], k: int) -> void:
	var a := legs[k - 1].at
	var b := legs[k].at
	var long := Boarding.takes(legs, k)
	var ahead := Vector3(b.x - a.x, 0, b.z - a.z)
	var yaw := atan2(-ahead.x, -ahead.z) if ahead.length() > 0.08 else _keys[-1].yaw
	ahead = Basis(Vector3.UP, yaw) * Vector3.FORWARD
	var right := Basis(Vector3.UP, yaw) * Vector3.RIGHT
	var then := legs[k + 1].how if k + 1 < legs.size() else -1
	match legs[k].how:
		Boarding.WALK:
			var p := _stands(b, yaw)
			if then == Boarding.WALK:
				p.feet = 0.0
			elif _keys[-1].feet > 0.0 and a.distance_to(b) > 0.5: # planted before and after, and on the way they walk
				var mid := _stands(a.lerp(b, 0.5), yaw)
				mid.feet = 0.0
				_go(mid, long * 0.5)
				long *= 0.5
			_go(p, long)
		Boarding.STEP:
			_steps_to(a, b, yaw, ahead, right, long)
		Boarding.RIM:
			var up := b.y - a.y
			var p := _stands(a, yaw) if _keys[-1].feet == 0.0 else _copy(_keys[-1])
			p.yaw = yaw
			p.feet = 1.0
			_lead_foot(p, b + Vector3(0, 0.09, 0) + right * _leads * 0.06)
			p.at = a.lerp(b, 0.5)
			p.at.y = minf(a.y, b.y) + HIPS - 0.07 + maxf(up, 0.0) * 0.25
			p.low = p.at.y - HIPS
			p.chest = Vector4(0.16 + 0.4 * maxf(up, 0.0), 0, 0, 0.05)
			_balances(p, right, ahead, 0.6)
			_go(p, long * 0.5)
			_on_the_rim(b, yaw, ahead, right, long * 0.5, then)
		Boarding.CLIMB, Boarding.RUNGS:
			_pulls_up(a, b, yaw, ahead, right, long, legs[k].how == Boarding.RUNGS, then)
		Boarding.INSIDE:
			var p := _stands(b, PI if _leaves else CraftDB.turned(car.model, seat))
			p.gone = true
			_go(p, long)
		Boarding.DROP:
			var p := _stands(a, yaw)
			p.at += ahead * 0.1 - Vector3(0, 0.34, 0)
			p.low = p.at.y - HIPS
			p.chest = Vector4(0.55, 0, 0, -0.15)
			p.hand_l = p.at - right * 0.3 - ahead * 0.3
			p.hand_r = p.at + right * 0.3 - ahead * 0.3
			p.left = 0.8
			p.right = 0.8
			_go(p, Boarding.CROUCHES * 0.6)
			var up := _stands(a.lerp(b, 0.35), yaw)
			up.at.y = maxf(a.y, b.y) + HIPS + 0.02
			up.low = up.at.y - HIPS
			up.foot_l = up.at - right * 0.11 + ahead * 0.12 - Vector3(0, 0.62, 0)
			up.foot_r = up.at + right * 0.11 - ahead * 0.1 - Vector3(0, 0.72, 0)
			up.chest = Vector4(0.15, 0, 0, 0.1)
			up.hand_l = up.at - right * 0.5 + Vector3(0, 0.42, 0)
			up.hand_r = up.at + right * 0.5 + Vector3(0, 0.42, 0)
			up.left = 0.7
			up.right = 0.7
			_go(up, Boarding.CROUCHES * 0.4)
			var down := _stands(b, yaw)
			if b.y > Boarding.WET: # with their knees bent
				var lands := _copy(down)
				lands.at.y -= 0.26
				lands.chest = Vector4(0.4, 0, 0, 0)
				_go(lands, Boarding.falls(a.y - b.y))
				_go(down, Boarding.LANDS)
			else:
				_go(down, Boarding.falls(a.y - b.y))


## Up or down, one foot after the other.
func _steps_to(a: Vector3, b: Vector3, yaw: float, ahead: Vector3, right: Vector3, long: float) -> void:
	var up := b.y - a.y
	var goal := _stands(b, yaw)
	var p := _stands(a, yaw) if _keys[-1].feet == 0.0 else _copy(_keys[-1])
	p.feet = 1.0
	p.yaw = yaw
	var there := b + Vector3(0, 0.09, 0) + right * _leads * 0.1
	p.at = a.lerp(b, 0.5)
	if up < -0.35: # down in one, and into the knees
		_lead_foot(p, there + Vector3(0, 0.22, 0))
		p.at.y = a.y + 0.72
		p.chest = Vector4(0.25, 0, 0, 0.1)
	else:
		_lead_foot(p, there)
		p.at.y = a.y + HIPS - 0.05 + (up * 0.3 if up > 0.0 else up * 0.6)
		p.chest = Vector4(0.12 + absf(up) * 0.35, 0, 0, 0.08)
	p.low = p.at.y - HIPS
	_balances(p, right, ahead, 0.5)
	_go(p, long * 0.5)
	if up < -0.35:
		var lands := _copy(goal)
		lands.at.y -= 0.16
		lands.chest = Vector4(0.28, 0, 0, 0.05)
		_balances(lands, right, ahead, 0.4)
		_go(lands, long * 0.3)
		long *= 0.4
	_go(goal, long * 0.5)
	_leads = -_leads


## Upright on the edge of the boat, on one foot, with the other already on its way over it.
func _on_the_rim(b: Vector3, yaw: float, ahead: Vector3, right: Vector3, long: float, then: int) -> void:
	var on := _stands(b, yaw)
	if then != Boarding.WALK and then != -1:
		on.at.y -= 0.08
		on.low = on.at.y - HIPS
		on.chest = Vector4(0.14, 0, 0, 0.12)
		_lead_foot(on, b + Vector3(0, 0.09, 0) + right * _leads * 0.05)
		_other_foot(on, b + Vector3(0, 0.34, 0) + ahead * 0.06 - right * _leads * 0.14)
		_balances(on, right, ahead, 0.7)
	_go(on, long)
	_leads = -_leads


## Both hands on the edge, up on straight arms, a foot next to them, and stand.
func _pulls_up(a: Vector3, b: Vector3, yaw: float, ahead: Vector3, right: Vector3, long: float, rungs: bool, then: int) -> void:
	var wet := a.y < Boarding.WET
	var grips := b + Vector3(0, 0.05, 0)
	var p := _stands(a, yaw)
	var hands := func(q: Pose, l: Vector3, r: Vector3) -> void:
		q.hand_l = l - right * 0.21
		q.hand_r = r + right * 0.21
		q.left = 1.0
		q.right = 1.0
		q.fist_l = 0.45
		q.fist_r = 0.45
	var dangle := func(q: Pose, l: Vector3, r: Vector3) -> void:
		q.low = q.at.y - HIPS
		q.foot_l = q.at - right * 0.1 + l
		q.foot_r = q.at + right * 0.1 + r
	if rungs: # hand over hand, its rungs a foot apart
		const N := 5
		var out := b - ahead * 0.42
		for i in N:
			var q := _stands(a, yaw)
			q.at = Vector3(out.x, lerpf(-0.45, b.y - 0.62, float(i) / (N - 1)), out.z)
			q.chest = Vector4(0.1, 0, 0, -0.2)
			var odd := i % 2 == 1
			dangle.call(q, Vector3(0, -0.46 if odd else -0.76, 0) + ahead * 0.2, Vector3(0, -0.76 if odd else -0.46, 0) + ahead * 0.2)
			var high := Vector3(b.x, q.at.y, b.z) - ahead * 0.1
			hands.call(q, high + Vector3(0, minf(0.85 if odd else 0.55, grips.y - q.at.y), 0), high + Vector3(0, minf(0.55 if odd else 0.85, grips.y - q.at.y), 0))
			_go(q, long * (0.14 if i == 0 else 0.1))
		long *= 0.657
	else:
		p.at = b - ahead * 0.36
		p.at.y = maxf(b.y - 0.88, a.y + HIPS + 0.1) if wet else minf(a.y + HIPS - 0.03, b.y - 0.1)
		p.chest = Vector4(0.12, 0, 0, -0.25)
		if wet or a.y + HIPS - 0.03 > b.y - 0.1:
			dangle.call(p, Vector3(0, -0.72, 0) - ahead * 0.16, Vector3(0, -0.78, 0) - ahead * 0.08)
		else:
			p.low = a.y
			var stood := _stands(Vector3(p.at.x, a.y, p.at.z), yaw)
			p.foot_l = stood.foot_l
			p.foot_r = stood.foot_r
		hands.call(p, grips, grips)
		_go(p, long * 0.3)
	var up := _stands(a, yaw)
	up.at = b - ahead * 0.24 + Vector3(0, 0.14, 0)
	up.chest = Vector4(0.5, 0, 0, -0.1)
	dangle.call(up, Vector3(0, -0.74, 0) - ahead * 0.2, Vector3(0, -0.66, 0) - ahead * 0.28)
	hands.call(up, grips, grips)
	_go(up, long * 0.27)
	var knee := _copy(up)
	knee.at = b - ahead * 0.14 + Vector3(0, 0.50, 0)
	knee.chest = Vector4(0.78, 0, 0, -0.15)
	dangle.call(knee, Vector3(0, -0.78, 0) - ahead * 0.26, Vector3(0, -0.78, 0) - ahead * 0.26)
	_lead_foot(knee, b + Vector3(0, 0.09, 0) + right * _leads * 0.1)
	_go(knee, long * 0.24)
	_on_the_rim(b, yaw, ahead, right, long * 0.19, then)


# ------------------------------------------------------------ in and out of a car

## How somebody sits in a car, the hands at the wheel or on their knees.
static func sitting(m: int, seat_: int) -> Pose:
	if CarDB.is_craft(m):
		return _aboard(m, seat_)
	var at := CarShape.seat_at(m, seat_)
	var p := Pose.new()
	p.at = at + Vector3(0, 0.10, 0.02)
	p.chest = Vector4(-CarShape.lean_of(m, seat_), 0.0, 0.0, 0.08)
	var low := CarShape.floor_of(m) + 0.09
	var ahead := at.z - _to_feet(m, seat_, p.at.y + 0.02 - low)
	p.foot_l = Vector3(at.x - 0.11, low, ahead)
	p.foot_r = Vector3(at.x + 0.11, low, ahead)
	p.left = 1.0
	p.right = 1.0
	if seat_ == 0:
		var wheel := CarShape.steering(m)
		p.hand_l = wheel + Vector3(-0.165, 0.02, 0.07)
		p.hand_r = wheel + Vector3(0.165, 0.02, 0.07)
		p.fist_l = 0.85
		p.fist_r = 0.85
	else:
		p.hand_l = Vector3(at.x - 0.13, at.y + 0.27, at.z - 0.27)
		p.hand_r = Vector3(at.x + 0.13, at.y + 0.27, at.z - 0.27)
		p.fist_l = 0.2
		p.fist_r = 0.2
	return p


## How far ahead of their hips the feet are of somebody who sits that high above the floor. The lower
## one sits the more the legs are stretched, so that the knees stay below the steering wheel; but in
## front the wheels of the car are in the way.
static func _to_feet(m: int, seat_: int, high: float) -> float:
	const THIGH := 0.44
	const SHIN := 0.40
	if seat_ >= 2:
		return 0.44
	var most := CarShape.seat_at(m, seat_).z - CarShape.axles(m).x - CarShape.wheel_r(m) - 0.05
	var far := 0.44
	while far < most:
		var d := Vector2(far, high).length()
		if d > (THIGH + SHIN) * 0.985:
			break
		# How high the knee is over the line from the hips to the feet, and so over the hips.
		var c := (THIGH * THIGH + d * d - SHIN * SHIN) / (2.0 * d)
		var knee := sqrt(maxf(THIGH * THIGH - c * c, 0.0)) * far / d - c * high / d
		if knee < 0.24:
			break
		far += 0.03
	return far


## How much higher than usual the feet are on some seats of boats, or they would stand out below.
const FEET_UP := {CarDB.SPRAT: [0.06, 0.02], CarDB.MINNOW: [0.09, 0.09, 0.09, 0.05], CarDB.BARRACUDA: [0.05, 0.05, 0.05, 0.05]}
## The belly of a small plane is flat and comes up to the sides. For the seats in front and behind: how high the
## ankle next to the side is, seen from the seat, how high the other one, and how far ahead both are.
const FEET := {CarDB.FINCH: [Vector3(-0.19, -0.25, -0.62), Vector3(-0.24, -0.30, -0.43)], CarDB.PTARMIGAN: [Vector3(-0.22, -0.22, -0.56), Vector3(-0.25, -0.25, -0.43)],
	CarDB.SHEARWATER: [Vector3(-0.14, -0.28, -0.62), Vector3(-0.17, -0.31, -0.43)], CarDB.PEREGRINE: [Vector3(-0.27, -0.33, -0.55), Vector3(-0.21, -0.33, -0.43)],
	CarDB.GYRFALCON: [Vector3(-0.31, -0.31, -0.50), Vector3(-0.33, -0.33, -0.43)], CarDB.MAYFLY: [Vector3(-0.11, -0.26, -0.56), Vector3(-0.32, -0.33, -0.43)],
	CarDB.CRICKET: [Vector3(-0.12, -0.24, -0.62), Vector3(-0.18, -0.28, -0.43)]}


## On a boat: at the wheel, on a bench or astride of a seat.
static func _aboard(m: int, seat_: int) -> Pose:
	var spot := CraftDB.seat(m, seat_)
	var pose := CraftDB.pose(m, seat_)
	var turned := CraftDB.turned(m, seat_)
	var helm: Vector4 = CraftKit.HELM[m - CraftDB.FIRST] if m < AirDB.FIRST else Vector4.ZERO
	var p := Pose.new()
	p.yaw = turned
	var from := func(x: float, y: float, z: float) -> Vector3:
		return spot + Vector3(x, y, z).rotated(Vector3.UP, turned)
	p.left = 1.0
	p.right = 1.0
	match pose:
		CraftDB.STANDS:
			p.low = spot.y
			p.at = from.call(0, HIPS - 0.03, 0)
			p.foot_l = from.call(-0.15, 0.09, -0.05)
			p.foot_r = from.call(0.15, 0.09, 0.05)
			if seat_ != 0:
				p.left = 0.0
				p.right = 0.0
		CraftDB.RIDES:
			p.low = spot.y - 0.62
			p.at = from.call(0, 0.12, 0)
			p.chest = Vector4(0.24 if seat_ == 0 else 0.12, 0, 0, -0.12)
			p.foot_l = from.call(-0.36, -0.34, -0.12)
			p.foot_r = from.call(0.36, -0.34, -0.12)
			p.hand_l = from.call(-0.2, 0.42, -0.36)
			p.hand_r = from.call(0.2, 0.42, -0.36)
			p.fist_l = 0.6
			p.fist_r = 0.6
		_:
			p.low = spot.y - 0.42
			p.at = from.call(0, 0.12, 0)
			p.chest = Vector4(-0.05, 0, 0, 0.06)
			p.foot_l = from.call(-0.14, -0.33, -0.43)
			p.foot_r = from.call(0.14, -0.33, -0.43)
			p.hand_l = from.call(-0.14, 0.27, -0.29)
			p.hand_r = from.call(0.14, 0.27, -0.29)
			p.fist_l = 0.2
			p.fist_r = 0.2
	var up: Array = FEET_UP.get(m, [])
	if seat_ < up.size():
		p.foot_l.y += up[seat_]
		p.foot_r.y += up[seat_]
	if FEET.has(m):
		var row := 1 if seat_ >= 2 or seat_ == 1 and spot.x == 0.0 else 0
		var feet: Vector3 = FEET[m][row]
		p.foot_l = from.call(-0.09 if spot.x < 0.0 else -0.14, feet.y if spot.x > 0.0 else feet.x, feet.z)
		p.foot_r = from.call(0.09 if spot.x > 0.0 else 0.14, feet.y if spot.x < 0.0 else feet.x, feet.z)
	if seat_ == 0:
		if m >= AirDB.FIRST: # at its wheel, or one hand on the stick and one on the throttle
			var hands := AirKit.hands(m)
			p.hand_l = spot + hands[0]
			p.hand_r = spot + hands[1]
			p.fist_l = 0.85
			p.fist_r = 0.85
			p.chest = Vector4(-0.02, 0, 0, 0.0)
		elif helm.w > 0.0:
			p.hand_l = Vector3(helm.x - helm.w * 0.5, helm.y + 0.03, helm.z + 0.02)
			p.hand_r = Vector3(helm.x + helm.w * 0.5, helm.y + 0.03, helm.z + 0.02)
			p.fist_l = 0.85
			p.fist_r = 0.85
		else: # the tiller of an outboard, behind them
			p.hand_l = Vector3(helm.x, helm.y, helm.z)
			p.fist_l = 0.85
			p.chest = Vector4(0.0, 0.35, 0.05, 0.05)
	return p


## The same without any life in it: over the wheel, or what is in front of them.
static func slumped(m: int, seat_: int) -> Pose:
	var p := sitting(m, seat_)
	var at := p.at
	var side := 1.0 if seat_ % 2 == 1 else -1.0
	p.chest = Vector4(0.62 if seat_ == 0 else 0.85, side * -0.12, side * 0.16, 0.55)
	p.hand_l = at + Vector3(-0.24, -0.16, -0.30)
	p.hand_r = at + Vector3(0.20, -0.10, -0.36)
	p.fist_l = 0.35
	p.fist_r = 0.3
	return p


func sit(in_it: Remote, seat_: int) -> void:
	_slump = 0.0
	_boards = false
	car = in_it
	seat = seat_
	_leaves = false
	_keys = [sitting(in_it.model, seat_)]
	_times = [0.0]
	_t = 0.0 # not settled yet, or nobody would ever tell the body that it sits
	_door = -1


## Somebody at `from`, as the car has it, gets in. `taken` if there is one to be pulled out
## first, and `over` if they may slide across from the other side.
func get_in(in_it: Remote, seat_: int, from: Pose, taken: bool, over: bool) -> void:
	_slump = 0.0
	car = in_it
	seat = seat_
	_leaves = false
	_boards = false
	var m := in_it.model
	if CarDB.is_craft(m):
		_door = -1
		var on := sitting(m, seat_)
		from.feet = 0.0
		from.low = from.at.y - HIPS
		_keys = [from]
		_times = [0.0]
		_t = 0.0
		if m < AirDB.FIRST:
			_aboard_by(Boarding.way(in_it.cs, Island.get_it(), seat_, in_it.cs.pos + Basis(Vector3.UP, in_it.cs.yaw) * (from.at - Vector3(0, HIPS, 0))), on)
			return
		var step := _at_hatch(m, from.at.x)
		_go(step, clampf(from.at.distance_to(step.at) / 5.0, 0.1, 0.8))
		if on.low - step.low > 1.6: # up to a door that is higher than they are
			var above_ := _copy(step)
			above_.at.y = on.low + HIPS
			above_.low = on.low
			_go(above_, 0.5)
		var inside := step.to(on, 0.5)
		inside.at.y = maxf(inside.at.y, on.at.y + 0.1)
		inside.low = on.low
		inside.chest.x = 0.5
		inside.feet = 0.3
		_go(inside, 0.3)
		_go(on, 0.35)
		return
	var own := -1.0 if seat_ % 2 == 0 else 1.0
	_side = signf(from.at.x) if over and seat_ < 2 and absf(from.at.x) > 0.2 else own
	_door = _number(m, seat_, _side)
	var sits := sitting(m, seat_)
	var steps := _steps(m, (seat_ if _side == own else seat_ ^ 1))
	_keys = [from]
	_times = [0.0]
	from.feet = 0.0
	# Round the car if the door is on the other side, then up to the handle.
	var handle := steps[0]
	if signf(from.at.x) != _side:
		var end := -(CarDB.HALF_LONG[m] + 0.45) if from.at.z < 0.6 else CarDB.HALF_LONG[m] + 0.45
		for x: float in [from.at.x, handle.at.x]:
			var corner := _copy(handle)
			corner.feet = 0.0
			corner.left = 0.0
			corner.right = 0.0
			corner.at = Vector3(x, HIPS, end)
			_go(corner, _keys[-1].at.distance_to(corner.at) / 6.5)
	var way := _keys[-1].at.distance_to(handle.at)
	_go(handle, clampf(way / 4.2, 0.1, WALK_UP if _keys.size() == 1 else way / 6.5))
	for i in range(1, steps.size()):
		if taken and i == 2 and _side == own:
			var shoulder := sits.at + Vector3(_side * 0.12, 0.40, 0.0)
			var grabs := _copy(steps[1])
			grabs.at += Vector3(-_side * 0.10, -0.03, -0.05)
			grabs.chest = Vector4(0.38, _side * 0.35, 0.0, 0.1)
			_hold(grabs, _side > 0.0, shoulder, 1.0)
			_go(grabs, DRAG[0])
			var pulls := _copy(steps[1])
			var back := Vector3(_side * 0.12, 0.0, 0.34)
			pulls.at += back
			pulls.foot_l += back
			pulls.foot_r += back
			pulls.chest = Vector4(-0.08, _side * -0.45, 0.0, 0.0)
			_hold(pulls, _side > 0.0, steps[1].at + Vector3(-_side * 0.22, 0.36, 0.12), 1.0)
			_go(pulls, DRAG[1])
		_go(steps[i], _IN[i - 1])
	if _side != own:
		_go(sits, 0.32)
	else:
		_go(sits, _IN[5])
	_t = 0.0


## Upright on the ground at the door of a plane or a helicopter, on the side they are.
static func _at_hatch(m: int, side: float) -> Pose:
	var i := m - AirDB.FIRST
	var door: Vector2 = AirDB.DOORS[i][0]
	var p := Pose.new()
	var x := absf(door.x) + 0.1
	p.at = Vector3(x if side > 0.0 and AirDB.DOORS[i][1] else -x, HIPS, door.y)
	p.low = 0.0
	if AirDB.floats(m): # they stand on the float
		p.low = 0.49
		p.at.y += 0.49
	p.yaw = PI * 0.5 * signf(p.at.x)
	p.left = 0.0
	p.right = 0.0
	p.feet = 0.0
	return p


## Across to another seat of the same car.
func slide(seat_: int) -> void:
	_boards = false
	var from := sitting(car.model, seat)
	var to := sitting(car.model, seat_)
	seat = seat_
	_door = -1
	_keys = [from]
	_times = [0.0]
	var between := from.to(to, 0.5)
	between.at.y += 0.12
	between.chest.x = 0.45
	between.left = 0.4
	between.right = 0.4
	_go(between, 0.24)
	_go(to, 0.26)
	_t = 0.0


## Out of the car again, to wherever they stand: that is told with every step.
## `to` is where that is now, as the car has it, and `jumps` if it goes too fast to take one's time.
func get_out(of: Remote, seat_: int, side: float, to := Vector3.ZERO, jumps := false) -> void:
	_slump = 0.0
	_boards = false
	car = of
	seat = seat_
	_leaves = true
	_dragged = false
	var m := of.model
	_side = side
	if CarDB.is_craft(m):
		_door = -1
		_keys = [sitting(m, seat_)]
		_times = [0.0]
		_t = 0.0
		if m < AirDB.FIRST and not jumps:
			_off_by(Boarding.off(of.cs, Island.get_it(), seat_, of.cs.pos + Basis(Vector3.UP, of.cs.yaw) * to))
			return
		var up := _copy(_keys[0])
		if m >= AirDB.FIRST: # the way they came: bent through the door, and down
			var on := _keys[0]
			var step := _at_hatch(m, side)
			up = step.to(on, 0.55)
			up.at.y = on.at.y + 0.08
			up.low = on.low
			up.chest = Vector4(0.55, 0, 0, 0.1)
			up.left = 0.0
			up.right = 0.0
			up.feet = 0.3
			_go(up, 0.3)
			if on.low - step.low > 1.6:
				up = _copy(step)
				up.at.y = on.low + HIPS
				up.low = on.low
				_go(up, 0.15)
			up = step
			up.feet = 0.2
			_go(up, 0.3)
		else:
			up.at.y = up.low + HIPS + 0.05
			up.left = 0.0
			up.right = 0.0
			up.feet = 0.2
			up.chest = Vector4(0.2, 0, 0, 0)
			_go(up, 0.25)
		var away_ := _copy(up)
		away_.feet = 0.0
		_go(away_, 0.45)
		return
	_door = _number(m, seat_, side)
	var own := -1.0 if seat_ % 2 == 0 else 1.0
	var steps := _steps(m, seat_ if side == own else seat_ ^ 1)
	_keys = [sitting(m, seat_)]
	_times = [0.0]
	if side != own or seat_ >= 2 and CarShape.seams_of(m).size() < 3:
		_go(steps[5], 0.2)
	# The door is pushed open, a foot goes out, up and away.
	var pushes := _copy(steps[5])
	pushes.door = 1.0
	_go(pushes, _OUT[0])
	_go(steps[4], _OUT[1])
	_go(steps[3], _OUT[2])
	_go(steps[2], _OUT[3])
	var away := _copy(steps[2])
	away.feet = 0.0
	away.left = 0.0
	away.right = 0.0
	away.door = 0.0
	_go(away, _OUT[4] + 0.1)
	_t = 0.0
	if _opens() != null:
		_dragged = true
		for i in range(1, _times.size()):
			_times[i] = _times[i - 1] + (0.12 if i < _times.size() - 1 else 0.3)


## Whoever gets in by the same door, and so has it in their hands.
func _opens() -> BodyMoves:
	for r: Remote in Remote.all.values():
		if r.kind == Protocol.PERSON and r.moves != self and r.moves.car == car and r.moves._door == _door and not r.moves._leaves:
			return r.moves
	return null


static func _hold(p: Pose, left_: bool, at: Vector3, how: float) -> void:
	if left_:
		p.hand_l = at
		p.left = how
		p.fist_l = 0.7 * how
	else:
		p.hand_r = at
		p.right = how
		p.fist_r = 0.7 * how


static func _number(m: int, seat_: int, side: float) -> int:
	return (2 if seat_ >= 2 and CarShape.seams_of(m).size() > 2 else 0) + int(side > 0.0)


func _go(p: Pose, long: float) -> void:
	_keys.append(p)
	_times.append(_times[-1] + long)


static func _copy(p: Pose) -> Pose:
	return p.to(p, 0.0)


## The way through a door, from the handle outside to the seat behind it.
static func _steps(m: int, seat_: int) -> Array[Pose]:
	var s := -1.0 if seat_ % 2 == 0 else 1.0
	var span := CarShape.door_of(m, seat_)
	var wide := CarDB.HALF_WIDE[m]
	var chair := CarShape.seat_at(m, seat_)
	var low := CarShape.floor_of(m) + 0.09
	var climbs := maxf(low - 0.55, 0.0)
	var clear := minf(chair.z + 0.06, span.y - 0.27) # of the post behind the door
	var out: Array[Pose] = []
	# The hand and the foot next to the hinge lead, seen from outside.
	var put := func(p: Pose, inner_foot: Vector3, outer_foot: Vector3) -> void:
		p.foot_r = inner_foot if s < 0.0 else outer_foot
		p.foot_l = outer_foot if s < 0.0 else inner_foot
	var hold := func(p: Pose, lead: bool, at: Vector3, how: float) -> void:
		_hold(p, lead == (s < 0.0), at, how)
	var hinge := Vector2(s * wide, span.x)
	var long := span.y - span.x
	var on_door := func(open: float, r: float, y: float, off: float) -> Vector3:
		var a := open * 1.15
		return Vector3(hinge.x + s * (sin(a) * r + cos(a) * off), y, hinge.y + cos(a) * r - sin(a) * off)
	var grip := clampf(CarShape.belt_of(m) - 0.14, 0.7, 1.35) # a truck has its handle further down, or nobody would reach it

	var p := Pose.new() # at the handle
	p.at = Vector3(s * (wide + 0.42), HIPS - 0.02, span.y - 0.02)
	p.yaw = s * PI * 0.5
	p.chest = Vector4(0.12, 0.0, 0.0, 0.2)
	put.call(p, Vector3(p.at.x, 0.09, p.at.z + 0.11), Vector3(p.at.x, 0.09, p.at.z - 0.11))
	hold.call(p, true, on_door.call(0.0, long - 0.12, grip, 0.05), 1.0)
	out.append(p)

	p = Pose.new() # the door is open, and one has stepped back for it
	p.at = Vector3(s * (wide + 0.58), HIPS - 0.02, span.y + 0.06)
	p.yaw = s * 1.15
	p.chest = Vector4(0.05, 0.0, 0.0, 0.1)
	put.call(p, Vector3(p.at.x - s * 0.06, 0.09, p.at.z + 0.11), Vector3(p.at.x + s * 0.05, 0.09, p.at.z - 0.10))
	hold.call(p, true, on_door.call(1.0, long - 0.12, grip, 0.05), 1.0)
	p.door = 1.0
	out.append(p)

	p = Pose.new() # beside the seat, ducking
	p.at = Vector3(s * (wide + 0.24), HIPS - 0.07 + climbs * 0.55, clear)
	p.yaw = s * 0.55
	p.chest = Vector4(0.30, -s * 0.15, -s * 0.10, 0.1)
	put.call(p, Vector3(s * (wide + 0.02), 0.09 + climbs * 0.9, clear - 0.16), Vector3(s * (wide + 0.36), 0.09, clear + 0.02))
	hold.call(p, true, on_door.call(1.0, long * 0.55, grip + 0.12, -0.05), 1.0)
	p.door = 1.0
	out.append(p)

	p = Pose.new() # one foot is in
	p.at = Vector3(s * (wide - 0.13), chair.y + 0.20, clear)
	p.yaw = s * 0.42
	p.chest = Vector4(0.42, 0.0, -s * 0.34, 0.25)
	put.call(p, Vector3(chair.x - s * 0.02, low, chair.z - 0.34), Vector3(s * (wide + 0.22), 0.09 + climbs * 0.9, clear - 0.14))
	hold.call(p, true, on_door.call(1.0, long * 0.5, grip + 0.08, -0.05), 1.0)
	p.door = 1.0
	out.append(p)

	p = Pose.new() # sits, the other foot still outside
	p.at = Vector3(chair.x + s * 0.06, chair.y + 0.12, chair.z + 0.03)
	p.yaw = s * 0.30
	p.chest = Vector4(0.16, 0.0, -s * 0.24, 0.3)
	put.call(p, Vector3(chair.x - s * 0.08, low, chair.z - 0.42), Vector3(s * (wide + 0.10), 0.14 + climbs, chair.z - 0.26))
	hold.call(p, true, on_door.call(0.9, long * 0.62, grip - 0.02, -0.08), 1.0)
	p.door = 0.9
	out.append(p)

	p = sitting(m, seat_) # pulls the door
	hold.call(p, true, on_door.call(0.45, long * 0.66, grip - 0.02, -0.08), 1.0)
	p.chest.z = -s * 0.06
	p.door = 0.45
	out.append(p)
	return out


## Goes on with that. `at` and `yaw` say where whoever gets out will stand. False if there
## is nothing more to show of it.
func with_car(delta: float, at: Vector3, yaw: float, tall: float) -> bool:
	var opens := _opens() if _dragged else null
	if opens != null and opens._t < opens._times[-6]: # until they have the door open and take hold
		delta = minf(delta, 0.0)
	_t += delta
	var last := _times[-1]
	hidden = false
	if _leaves and _t >= last:
		if _door >= 0 and opens == null:
			car.open_door(_door, 0.0)
		car = null
		_boards = false
		return false
	var k := 0
	while k < _times.size() - 2 and _t >= _times[k + 1]:
		k += 1
	var p := _keys[k]
	if _keys.size() > 1:
		var to := _keys[k + 1]
		if _leaves and k == _keys.size() - 2: # to where they really are
			to = _copy(to)
			var there := car.node.global_transform.affine_inverse() * at
			to.at = there + Vector3(0, HIPS, 0)
			to.low = there.y if CarDB.is_craft(car.model) else 0.0
			to.yaw = yaw - car.yaw
		var t := clampf((_t - _times[k]) / maxf(_times[k + 1] - _times[k], 0.001), 0.0, 1.0)
		walks = _keys[k].at.distance_to(to.at) / maxf(_times[k + 1] - _times[k], 0.001) if to.feet < 1.0 or p.feet < 1.0 else 0.0
		var way := to.at - p.at
		if _boards:
			hidden = to.gone
			if minf(to.feet, p.feet) > 0.0: # from one foot to the other, and not at a walk
				walks = 0.0
				if k > _step:
					footfalls += 1
			_step = k
		if way.length() < 1.6:
			walks = minf(walks, 2.3) # a quick step or two, not a run
		var before := p
		p = p.to(to, t if walks > 0.0 else smoothstep(0.0, 1.0, t))
		if walks > 0.0: # one walks as ever until just before the door, and reaches for it
			var near := smoothstep(0.65, 1.0, t) if to.feet > before.feet else smoothstep(0.0, 0.6, t)
			p.feet = lerpf(before.feet, to.feet, near)
			p.left = lerpf(before.left, to.left, near)
			p.right = lerpf(before.right, to.right, near)
			p.foot_l = to.foot_l if to.feet > before.feet else before.foot_l
			p.foot_r = to.foot_r if to.feet > before.feet else before.foot_r
			p.hand_l = to.hand_l if to.left > before.left else before.hand_l
			p.hand_r = to.hand_r if to.right > before.right else before.hand_r
			p.chest = before.chest.lerp(to.chest, near)
			if _leaves: # shut behind them, once they are out of its way
				p.door = lerpf(before.door, to.door, smoothstep(0.45, 1.0, t))
				if before.left > to.left or before.right > to.right:
					p.left = before.left * (1.0 - smoothstep(0.0, 0.35, t))
					p.right = before.right * (1.0 - smoothstep(0.0, 0.35, t))
		if _boards:
			if walks > 0.0: # first round, and then there
				p.yaw = lerp_angle(before.yaw, to.yaw, smoothstep(0.0, minf(0.25 / maxf(_times[k + 1] - _times[k], 0.01), 1.0), t))
		elif walks > 2.0 and not _leaves and k + 2 < _keys.size() and way.length() > 0.5: # looks where they go
			p.yaw = lerp_angle(atan2(-way.x, -way.z), p.yaw, smoothstep(0.55, 1.0, t))
	else:
		walks = 0.0
	if _door >= 0:
		if opens == null:
			car.open_door(_door, p.door)
		if _t >= last:
			_door = -1
	if _slump > 0.0:
		p = p.to(slumped(car.model, seat), smoothstep(0.0, 1.0, _slump))
	var root := Vector3(p.at.x, p.low, p.at.z)
	if tall > 1.0 and _roofed(car.model):
		tall = lerpf(1.0, tall, smoothstep(0.15, 0.75, p.at.distance_to(sitting(car.model, seat).at)))
	size = tall
	place = Transform3D(Basis(Vector3.UP, p.yaw).scaled(Vector3.ONE * tall), root)
	var back := Basis(Vector3.UP, -p.yaw)
	var mine := func(q: Vector3, w: float) -> Vector4:
		var o := back * (q - root) / tall
		return Vector4(o.x, o.y, o.z, w)
	hand_l = mine.call(p.hand_l, p.left)
	hand_r = mine.call(p.hand_r, p.right)
	foot_l = mine.call(p.foot_l, p.feet)
	foot_r = mine.call(p.foot_r, p.feet)
	hips = Vector4(0.0, (p.at.y - p.low) / tall - HIPS, 0.0, 0.0)
	chest = p.chest
	fists = Vector2(p.fist_l, p.fist_r)
	return true


## Whether there is something over the heads of those in it.
static func _roofed(m: int) -> bool:
	return AirDB.is_air(m) if CarDB.is_craft(m) else not CarShape.is_open(m)


## Shoots out of the car: after with_car, for as long as something is raised. `dir` is where
## to, as the car has it. See CarAim for where hand and body are.
func shoot(delta: float, slot: int, aims: bool, dir: Vector3, loads: float, empty: bool, tall: float) -> void:
	var m := car.model
	tall = minf(tall, size)
	if aims:
		_aims_at = dir
		if raised == 0.0:
			_armed = slot
			_is_out = CarAim.leans(slot, seat)
	var way := CarAim.way(m, seat, _armed, _aims_at)
	_looked -= delta
	if not way.blocked:
		_wants = Vector2.ZERO
	elif _looked <= 0.0 or _wants == Vector2.ZERO:
		_looked = 0.1
		var at := CarAim.holds(m, seat, _armed, _aims_at)
		_wants = Vector2(wrapf(atan2(-at.x, -at.z) - atan2(-_aims_at.x, -_aims_at.z), -PI, PI), asin(clampf(at.y, -1.0, 1.0)) - asin(clampf(_aims_at.y, -1.0, 1.0)))
	_dodges = _dodges.lerp(_wants, 1.0 - exp(-14.0 * delta)) if raised > 0.0 else _wants
	_shows = _aims_at
	if _dodges.length() > 0.01:
		_shows = Vector3.FORWARD.rotated(Vector3.RIGHT, asin(clampf(_aims_at.y, -1.0, 1.0)) + _dodges.y).rotated(Vector3.UP, atan2(-_aims_at.x, -_aims_at.z) + _dodges.x)
		way = CarAim.way(m, seat, _armed, _shows)
	if CarAim.leans(_armed, seat): # over door and roof they do not get it any lower: then the elbows are in the way
		_shows.y = maxf(_shows.y, -0.30 * smoothstep(0.15, 0.35, _shows.x * (1.0 if seat % 2 == 1 else -1.0)))
	if raised == 0.0:
		lefty = way.left
		_fist = way.hand
	var to := 1.0 if aims else 0.0
	if aims and slot != _armed:
		if CarAim.leans(slot, seat) == _is_out:
			_armed = slot
		else: # in again first
			to = 0.0
	if not _is_out and way.left != lefty: # over to the other hand
		to = minf(to, 0.3)
		if raised <= 0.31:
			lefty = way.left
			_fist = way.hand
	raised = move_toward(raised, to, delta / CarAim.TAKES[int(_is_out)] * (1.0 if to > raised else 1.8))
	_fist = _fist.lerp(way.hand, 1.0 - exp(-16.0 * delta))
	var sits := sitting(m, seat)
	hips = Vector4.ZERO
	if _is_out:
		_lean_out(delta, aims and to > 0.0, sits, loads, empty, tall)
	else:
		_reach_out(delta, aims, sits, loads, empty, tall)


func _reach_out(delta: float, aims: bool, sits: Pose, loads: float, empty: bool, tall: float) -> void:
	var over := Vector3(-1.0 if lefty else 1.0, 1, 1)
	var dir := _shows * over
	var yaw := GunHold.around(dir)
	var up := smoothstep(0.35, 1.0, raised)
	var twist := clampf(0.10 + yaw * (0.46 if yaw < 0.0 else 0.7), -1.35, 0.6)
	# As far as the arm is too short, the body goes along.
	var turned := Basis(Vector3.UP, twist)
	var from := sits.at * over + Vector3(0, 0.09, 0) * tall + turned * Vector3(0.185, 0.39, 0) * tall
	# Out of the window the elbow goes over the edge of the door, as far as the roof lets them
	# sit up, and the arm is nearly straight.
	var lift := 0.0
	var least := 0.0
	var on := 0.0
	var window := CarAim.opening(car.model, seat)
	var out := smoothstep(window.x - 0.22, window.x - 0.06, _fist.x * (1.0 if seat % 2 == 1 else -1.0))
	if out > 0.0:
		var roof := CarShape.top_at(car.model, sits.at.z / CarDB.HALF_LONG[car.model] * 0.5 + 0.5)
		lift = clampf(minf(window.y + 0.16, roof - 0.41) - from.y, 0.0, 0.16) * up * out
		least = -0.10 * out
		on = clampf(clampf(from.z, window.z + 0.08, maxf(window.w - 0.08, window.z + 0.08)) - from.z, -0.17, 0.10) * up * out # past the post beside them
	from += Vector3(0, lift, on)
	var way := _fist * over - dir * 0.06 - from
	var short := way.normalized() * clampf(way.length() - 0.50 * tall, least, 0.30)
	var at := sits.at + (Vector3(short.x * 0.45, maxf(short.y, 0.0) * 0.3, short.z * 0.4) * over + Vector3(0, 0, -0.03)) * up + Vector3(0, lift, on)
	var side := 0.22 * up * out - clampf(short.x * 1.3, -0.35, 0.35) # the head to where the roof is higher, and the shoulder up
	var bent := clampf(-short.z * 1.2 - short.y * 0.5, -0.10, 0.45)
	var lies := CarShape.lean_of(car.model, seat)
	var back := clampf((lies - 0.25) * 1.4, 0.0, 0.26) # whoever lies in a low car cannot sit up in it
	back = maxf(back, minf((0.34 - absf(_fist.z - sits.at.z)) * 1.7, lies + 0.03) * smoothstep(0.5, 0.9, -dir.z) * (1.0 - out)) * up # nor lean over what they hold right before them
	# And the head stays behind the windshield.
	var glass: PackedVector3Array = CarGlass.panes(car.model)[CarGlass.WINDSHIELD]
	if seat < 2 and not glass.is_empty():
		var n := (glass[1] - glass[0]).cross(glass[3] - glass[0]).normalized()
		var top := at + (Basis(Vector3.UP, twist) * Basis(Vector3.RIGHT, back * cos(twist) - 0.02 - bent) * Basis(Vector3.BACK, side + back * sin(twist)) * Vector3(0, 0.50, 0) + Vector3(0, 0.22, 0)) * tall
		back += clampf(((top - glass[0]).dot(n) + 0.12) / (0.5 * maxf(-n.z, 0.3)), 0.0, 0.4) * up
	place = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * tall), at - Vector3(0, HIPS, 0) * tall)
	_legs(sits, at, tall)
	var mine := place.affine_inverse()
	hold.from_seat(self, delta, _armed, aims, raised, (mine * _fist) * over, dir, (mine * (sits.hand_l if lefty else sits.hand_r)) * over, (mine * (sits.hand_r if lefty else sits.hand_l)) * over,
			Vector4(0.02 + bent - back * cos(twist), twist, side + back * sin(twist), 0.0), loads, empty, lefty)
	head = Vector3(clampf(atan2(-_shows.x, -_shows.z), -1.9, 1.9) * up, clampf(asin(_shows.y), -0.7, 0.7) * up, 0.0)


## Out of the window with head and shoulders first, until they sit in it. On the way they
## turn to the window and lie flat, so that they fit between the door and the roof.
func _lean_out(delta: float, aims: bool, sits: Pose, loads: float, empty: bool, tall: float) -> void:
	var m := car.model
	var s := 1.0 if seat % 2 == 1 else -1.0
	var k := smoothstep(0.0, 1.0, raised)
	var how := CarLean.of(m, seat, _armed, _shows)
	var end := CarAim.sill(m, seat) + Vector3(how.x * s, how.y, 0)
	var turn := CarAim.turn_out(seat, _shows, how.z)
	var pane := CarAim.own_pane(m, seat)
	var at := sits.at.lerp(end, k)
	var tilt := how.z * k
	if pane >= 0 and raised < 1.0:
		var p: PackedVector3Array = CarGlass.panes(m)[pane]
		var mid := Vector3(lerpf(p[0].x, p[2].x, 0.4), lerpf(p[0].y, p[2].y, 0.5), end.z) # of the window
		var a := Vector4(sits.at.x, sits.at.y, sits.at.z, 0.0)
		var first := _lies(mid, s, 1.20, 0.60 * tall) # head and shoulders are there
		var then := _lies(mid, s, 0.9, 0.10 * tall) # and the belly
		first.z = lerpf(sits.at.z, end.z, 0.7)
		var now := _along(a, first, then, Vector4(end.x, end.y, end.z, how.z), raised)
		at = Vector3(now.x, now.y, now.z)
		at.y -= 0.09 * sin(PI * minf(raised / 0.42, 1.0)) # the head goes down before they get up
		at.y += 0.07 * sin(PI * clampf((raised - 0.62) / 0.38, 0.0, 1.0)) # and the legs up over the door
		tilt = now.w
		var out := -PI * 0.5 * s
		turn = _along(Vector4.ZERO, Vector4(out, 0, 0, 0), Vector4(lerpf(out, turn, 0.12), 0, 0, 0), Vector4(turn, 0, 0, 0), raised).x
	else:
		turn *= smoothstep(0.35, 1.0, k)
	var b := Basis(Vector3.BACK, -s * tilt) * Basis(Vector3.UP, turn)
	place = Transform3D(b.scaled_local(Vector3.ONE * tall), at - b.y * HIPS * tall)
	_legs(sits, at, tall)
	chest = Vector4.ZERO
	turn_l = Vector4.ZERO
	turn_r = Vector4.ZERO
	hand_l = Vector4.ZERO
	hand_r = Vector4.ZERO
	gun = Vector4.ZERO
	lefty = false
	var pitch := asin(clampf((b.transposed() * _shows).y, -1.0, 1.0))
	hold.blade = 0.45 * absf(cos(turn)) # past the post before or behind them it goes sideways
	hold.step(self, delta, _armed, aims and raised > 0.6, pitch, loads, empty, 0.0, 0.0)
	hold.blade = 0.0
	var by := (Basis(Vector3.UP, chest.y) * Basis(Vector3.RIGHT, -chest.x) * Basis(Vector3.BACK, chest.z)).transposed()
	var mine := place.affine_inverse()
	var takes := smoothstep(0.0, 0.35, raised)
	GunHold.comes_from(self, by, mine * sits.hand_r, mine * sits.hand_l, takes * hand_r.w, takes * hand_l.w)
	hips.w = -s * 0.7 * cos(turn) * k # their front or their back to the door, so that the legs have room
	head = Vector3(chest.y * 0.35, (pitch * 0.55 - chest.x * 0.35 - chest.w) * k, s * maxf(sin(turn) * s, 0.0) - turn) # knees ahead, or under the roof


## The hips of somebody who lies in the window at that angle, that far behind it.
static func _lies(mid: Vector3, side: float, tilt: float, far: float) -> Vector4:
	return Vector4(mid.x - sin(tilt) * side * far, mid.y - cos(tilt) * far, mid.z, tilt)


## Smoothly from a by b and c to d.
static func _along(a: Vector4, b: Vector4, c: Vector4, d: Vector4, t: float) -> Vector4:
	const AT_B := 0.42
	const AT_C := 0.68
	var by_b := (c - a) / AT_C # how fast it goes there
	var by_c := (d - b) / (1.0 - AT_B)
	if t < AT_B:
		return _bend(a, Vector4.ZERO, b, by_b * AT_B, t / AT_B)
	if t < AT_C:
		return _bend(b, by_b * (AT_C - AT_B), c, by_c * (AT_C - AT_B), (t - AT_B) / (AT_C - AT_B))
	return _bend(c, by_c * (1.0 - AT_C), d, Vector4.ZERO, (t - AT_C) / (1.0 - AT_C))


static func _bend(a: Vector4, from: Vector4, b: Vector4, to: Vector4, t: float) -> Vector4:
	var u := t * t
	var v := u * t
	return a * (2.0 * v - 3.0 * u + 1.0) + from * (v - 2.0 * u + t) + b * (3.0 * u - 2.0 * v) + to * (v - u)


## Feet stay in the car, as far as the legs reach.
func _legs(sits: Pose, at: Vector3, tall: float) -> void:
	var mine := place.affine_inverse()
	var l := mine * (at + (sits.foot_l - at).limit_length(0.80 * tall))
	var r := mine * (at + (sits.foot_r - at).limit_length(0.80 * tall))
	foot_l = Vector4(l.x, l.y, l.z, 1.0)
	foot_r = Vector4(r.x, r.y, r.z, 1.0)


## They have died in their seat.
func slump(delta: float) -> void:
	_slump = _slump + delta * 3.0 if _slump < 1.0 else 2.0 # once more as it stays, and that was it


## Whether they sit still, so that nothing has to be worked out.
func settled() -> bool:
	return car != null and not _leaves and _t >= _times[-1] + 0.05 and (_slump == 0.0 or _slump >= 2.0)


## Whether they are on their way aboard a boat, or off it.
func on_deck() -> bool:
	return car != null and _boards and _t < _times[-1]


## Sits already, or is at least behind the door.
func inside() -> bool:
	return car != null and not _leaves and _t >= _times[-1] - 0.2


## Where the weapon points in a car, as that has it.
func shows() -> Vector3:
	return _shows
