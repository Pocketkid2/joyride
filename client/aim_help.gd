class_name AimHelp
extends RefCounted
## Makes up for a thumb being slower than a wrist. Only for controllers, and only
## the camera: what a shot hits is the server's business as ever.
##
## Three things, each small: the look gets heavier over somebody, it goes along a
## little when they move, and raising the gun turns to whoever is nearly in the
## middle already.

const REACH := 55.0
const BODY := 0.42 ## metres either side of the middle that count as "over somebody"
const SNAP_WITHIN := 0.14 ## radians from the middle
const SNAP_FOR := 0.22 ## seconds
const FOLLOW := 0.5

var _snap := 0.0
var _who := -1
var _was := Vector2.ZERO
var _aimed := false


## `targets` is number -> the middle of a body that can be seen from the camera.
## Gives back how far to turn (yaw, pitch) and what to multiply the stick with.
func step(cam: Transform3D, targets: Dictionary, aims: bool, moves: bool, delta: float) -> Vector3:
	if aims and not _aimed:
		_snap = SNAP_FOR + delta # however long this picture took, or a slow machine would not turn at all
	_aimed = aims
	_snap = maxf(_snap - delta, 0.0)
	var who := -1
	var off := Vector2.ZERO
	var dist := 0.0
	var least := SNAP_WITHIN
	for eid: int in targets:
		var to: Vector3 = targets[eid] - cam.origin
		var d := angles(cam, to)
		if to.length() < REACH and d.length() < least:
			least = d.length()
			who = eid
			off = d
			dist = to.length()
	if who < 0 or not aims and _snap <= 0.0 and dist > REACH * 0.6:
		_who = -1
		return Vector3(0, 0, 1)
	var over := smoothstep(2.4, 1.0, off.length() * dist / BODY)
	var turn := Vector2.ZERO
	if _snap > 0.0 and aims:
		turn = off * (1.0 - exp(-14.0 * delta))
	elif who == _who and aims and moves:
		# As the camera has turned since, what is left is how they and we have moved.
		turn = (off - _was).limit_length(2.0 * delta) * FOLLOW * over
	_who = who
	_was = off - turn
	return Vector3(turn.x, turn.y, lerpf(1.0, 0.5 if aims else 0.7, over))


## What the stick turned the camera by, so that it does not pass for a movement of
## the other.
func turned(by: Vector2) -> void:
	_was -= by


## How far to the left and how far up something is from the middle of the picture.
static func angles(cam: Transform3D, to: Vector3) -> Vector2:
	var ahead := -cam.basis.z
	var yaw := angle_difference(atan2(-ahead.x, -ahead.z), atan2(-to.x, -to.z))
	var pitch := atan2(to.y, Vector2(to.x, to.z).length()) - asin(clampf(ahead.y, -1.0, 1.0))
	return Vector2(yaw, pitch)
