class_name GunHold
extends RefCounted
## How somebody carries a weapon, raises it, loads it, swings it or throws it.
##
## A weapon is put somewhere in front of the body, and the hands go where they belong on
## it: the right one closes round its grip, the left one holds on further ahead or does
## something else for a while. Everything is worked out as seen on somebody who stands
## upright, and then told by the chest, so that hands and weapon stay together however the
## chest is turned: see turn_r in person.gdshader.
##
## Loading follows how far the simulation has got with it, 0 to 1. So a magazine is in when
## its rounds are there.

const WAIST := Vector3(0, 1.05, 0)
const BELT := Vector3(-0.19, 0.99, 0.03) ## where the left hand finds what is loaded
const HIP := Vector3(0.24, 0.94, 0.04) ## and the right one another weapon
const BACK := Vector3(-0.05, 1.35, 0.20)

## How far the shoulder is behind the grip, for what is raised to it, and how high the
## barrel is above that.
const STOCK: Array[float] = [0.0, 0.0, 0.265, 0.305, 0.0, 0.0, 0.0, 0.275, 0.325, 0.0, 0.0, 0.330]
const BORE := 0.056


## Where a weapon is, how the chest is turned for that, and how firmly each hand has it.
class Hold:
	var at := Vector3.ZERO
	var way := Quaternion.IDENTITY
	var chest := Vector4.ZERO
	var right := 1.0
	var left := 1.0


	func to(b: Hold, t: float) -> Hold:
		var h := Hold.new()
		h.at = at.lerp(b.at, t)
		h.way = way.slerp(b.way, t)
		h.chest = chest.lerp(b.chest, t)
		h.right = lerpf(right, b.right, t)
		h.left = lerpf(left, b.left, t)
		return h


var weapon := 0 ## what is in the hand, as far as one sees it
var muzzle := Vector3.ZERO ## where that ends, from the feet
var blade := 0.0 ## how much further than usual the chest is turned away from what they shoot at

var single := false ## the left hand has something else to hold, see BodyMoves.carry

var _next := 0
var _swap := 0.0 ## seconds until the hand is back with another one
var _aim := 0.0
var _kick := 0.0
var _load := -1.0 ## how far with loading, or below 0
var _empty := false ## the last round was fired: then there is a bolt to work
var _pump := -1.0 ## seconds since the pump was last worked
var _blow := -1.0 ## seconds since a blow or a throw began
var _kind := 0
var _said := 0.0
var cues: Array = [] ## what was to be heard since somebody last looked: names of sounds


# ------------------------------------------------------------ what happens

func shot() -> void:
	_kick = 1.0
	if weapon == WeaponDB.SHOTGUN:
		_pump = 0.0


func blow() -> void:
	_kind = 1 - _kind if _blow >= 0.0 and _blow < 1.3 else 0
	_blow = 0.0


## Whether there is anything to draw besides the walk.
func idle() -> bool:
	return weapon == 0 and _next == 0 and _swap <= 0.0


## Whether the weapon has to be taken from the mesh for a moment: a grenade that is on its
## way, or the hand that fetches another one.
func hidden() -> bool:
	return weapon == WeaponDB.GRENADE and (_blow > WeaponDB.WIND[WeaponDB.GRENADE] or _load >= 0.0 and _load < 0.5)


# ------------------------------------------------------------ every frame

## `loads` is how far they are with loading, or -1. `stands` is 1 for somebody who does
## not walk. What on_foot has said about arms and legs stays where no hand is needed.
func step(m: BodyMoves, delta: float, slot: int, aims: bool, pitch: float, loads: float, empty: bool, stands: float, runs: float) -> void:
	if not _goes_on(delta, slot, aims, loads, empty):
		return
	var h := _carried(runs)
	if _aim > 0.0:
		h = h.to(_raised(pitch), smoothstep(0.0, 1.0, _aim))
	h = _show(m, h, empty, func(from: Hold) -> Hold: return _struck(from, pitch), Vector3.ZERO)
	# One foot ahead of the other, as long as one stands.
	var w := _aim * stands
	if w > 0.0:
		var ahead := -1.0 if single and weapon in [WeaponDB.PISTOL, WeaponDB.REVOLVER] else 1.0
		m.foot_l = Vector4(-0.13, 0.09, -0.20 * ahead, w)
		m.foot_r = Vector4(0.15, 0.09, 0.19 * ahead, w)
		m.hips += Vector4(0, -0.03 * w, 0, h.chest.y * 0.45 * w)


## Lets the time go by for whatever the hands do. False if there is nothing in them.
func _goes_on(delta: float, slot: int, aims: bool, loads: float, empty: bool) -> bool:
	if slot != _next:
		_next = slot
		if _swap <= 0.0:
			_swap = 0.3
		_load = -1.0
		_blow = -1.0
		_pump = -1.0
	if _swap > 0.0:
		_swap -= delta
		if _swap < 0.2:
			weapon = _next
	if weapon == WeaponDB.FISTS and _swap <= 0.0:
		return false
	_aim = move_toward(_aim, 1.0 if (aims or _blow >= 0.0) and _swap <= 0.0 else 0.0, delta * (9.0 if _blow < 0.0 else 16.0))
	_kick = move_toward(_kick * exp(-16.0 * delta), 0.0, delta * 0.4)
	if loads >= 0.0 and (_load < 0.0 or loads < _load): # begins
		_said = -1.0
		_empty = empty
	_hear(loads)
	_load = loads
	if _pump >= 0.0:
		var was := _pump
		_pump += delta
		if was < 0.22 and _pump >= 0.22:
			cues.append("pump")
		if _pump > 0.7:
			_pump = -1.0
	if _blow >= 0.0:
		_blow += delta
		if _blow > 1.0:
			_blow = -1.0
	return true


## What comes on top of how it is held: the kick of a shot, loading it, a blow. `off` is
## how far whoever sits loads it from where others do.
func _show(m: BodyMoves, h: Hold, empty: bool, strikes: Callable, off: Vector3) -> Hold:
	if _kick > 0.0 and WeaponDB.HOW[weapon] != WeaponDB.BLOW:
		var hard: float = [0, 1.3, 0.55, 1.5, 0, 0, 2.0, 0.7, 1.5, 0, 1.2, 0.6][weapon]
		h.at += h.way * Vector3(0, 0.006, 0.024) * _kick * hard
		h.way = h.way * Quaternion(Vector3.RIGHT, 0.055 * _kick * hard * (2.0 if GunKit.HELP[weapon] == GunKit.ROUND else 0.7))
		h.chest.x -= 0.05 * _kick * hard
	var gun := Vector4.ZERO
	var left := Transform3D.IDENTITY # from the weapon
	var fist := 0.5 if GunKit.HELP[weapon] == GunKit.UNDER else 0.74
	if weapon != WeaponDB.FISTS:
		left = GunKit.hold_left(weapon)
	if _load >= 0.0 and WeaponDB.eats(weapon):
		var set_ := 1.0 - smoothstep(0.86, 1.0, _load) if not WeaponDB.SINGLY[weapon] else 1.0
		var there := _loading()
		there.at += off
		h = h.to(there, smoothstep(0.0, 0.10, _load) * set_ if not WeaponDB.SINGLY[weapon] else 1.0)
		var got := _by_hand(h)
		left = got[0]
		gun = got[1]
		fist = got[2]
	elif weapon == WeaponDB.SHOTGUN:
		gun.y = -9.0 # no shell in the hand
		if _pump >= 0.0:
			gun.w = GunKit.TRAVEL[weapon] * smoothstep(0.20, 0.32, _pump) * (1.0 - smoothstep(0.38, 0.52, _pump))
			left.origin += Vector3(0, 0, gun.w)
	elif weapon == WeaponDB.ROCKET and _load < 0.0 and empty:
		gun.y = -9.0
	elif weapon == WeaponDB.PISTOL:
		gun.w = GunKit.TRAVEL[weapon] * (1.0 if empty else smoothstep(0.75, 1.0, _kick))
	elif GunKit.TRAVEL[weapon] > 0.0:
		gun.w = GunKit.TRAVEL[weapon] * smoothstep(0.6, 1.0, _kick)
	if single:
		h.left = 0.0
		gun = Vector4(0, gun.y if gun.y < -5.0 else 0.0, 0, gun.w)
	if _blow >= 0.0:
		h = strikes.call(h)
	if _swap > 0.0: # down to the hip, and up again with another one
		var away := smoothstep(0.0, 1.0, minf((0.3 - _swap) / 0.1, _swap / 0.2))
		var low := Hold.new()
		low.at = HIP
		low.way = Quaternion(Vector3.RIGHT, -1.3)
		low.left = 0.0
		h = h.to(low, away)
	_tell(m, h, left, gun, fist)
	return h


# ------------------------------------------------------------ in a car

## With one hand, from a seat. `goal` is where the fist is once it is up, `dir` where it
## aims, `rest` where the hand comes from and `other` where the other one stays, all as the
## body has it. `up` goes from 0 to 1. For the left hand all of that is a mirror image, and
## so is what comes out.
func from_seat(m: BodyMoves, delta: float, slot: int, aims: bool, up: float, goal: Vector3, dir: Vector3, rest: Vector3, other: Vector3, chest: Vector4, loads: float, empty: bool, mirrored: bool) -> void:
	m.chest = Vector4.ZERO
	m.turn_l = Vector4.ZERO
	m.turn_r = Vector4.ZERO
	if not _goes_on(delta, slot, aims, loads, empty):
		return
	var yaw := around(dir)
	var pitch := asin(clampf(dir.y, -1.0, 1.0))
	var raised := _hold(goal, yaw, pitch, 0.0, chest, 1.0, 0.0)
	if weapon == WeaponDB.KNIFE:
		raised = _stick(goal - dir * 0.10, dir + Vector3(0, 0.5, 0), Vector3(0, -1, 0), chest, 1.0, 0.0)
	elif weapon == WeaponDB.GRENADE:
		raised = _hold(goal + Vector3(0, 0.12, 0.05), yaw - 0.3, 0.7, 0.0, chest, 1.0, 0.0)
	var low := _hold(Vector3(0.17, 1.12, -0.24), 0.15, -0.35, 0.0, Vector4(-0.12, 0, 0, 0), 1.0, 0.0)
	var h := low.to(raised, smoothstep(0.35, 1.0, up))
	h = _show(m, h, empty, func(from: Hold) -> Hold: return _reaches(from, dir), Vector3(-0.03, 0.07, 0.07))
	var by := (Basis(Vector3.UP, h.chest.y) * Basis(Vector3.RIGHT, -h.chest.x) * Basis(Vector3.BACK, h.chest.z)).transposed()
	comes_from(m, by, rest, other, smoothstep(0.0, 0.4, up), h.left)
	if mirrored:
		var l := m.hand_l
		m.hand_l = m.hand_r * Vector4(-1, 1, 1, 1)
		m.hand_r = l * Vector4(-1, 1, 1, 1)
		l = m.turn_l
		m.turn_l = m.turn_r * Vector4(1, -1, -1, 1)
		m.turn_r = l * Vector4(1, -1, -1, 1)
		m.chest *= Vector4(1, -1, -1, 1)
		m.fists = Vector2(m.fists.y, m.fists.x)
		m.gun.x = -m.gun.x
		muzzle.x = -muzzle.x


## Hands that were somewhere else a moment ago, at the wheel or on the knees, are on their
## way from there. `by` turns what the body has into what the chest has.
static func comes_from(m: BodyMoves, by: Basis, rest: Vector3, other: Vector3, right: float, left: float) -> void:
	var r := WAIST + by * (rest - WAIST)
	m.hand_r = Vector4(lerpf(r.x, m.hand_r.x, right), lerpf(r.y, m.hand_r.y, right), lerpf(r.z, m.hand_r.z, right), 1.0)
	if left > 0.01:
		var l := WAIST + by * (other - WAIST)
		m.hand_l = Vector4(lerpf(l.x, m.hand_l.x, left), lerpf(l.y, m.hand_l.y, left), lerpf(l.z, m.hand_l.z, left), 1.0)
	else:
		m.hand_l = Vector4(other.x, other.y, other.z, 1.0)
		m.turn_l = Vector4.ZERO
		m.fists.x = 0.85


## Which way that is for a right arm: from straight behind, round by the right, to the left.
static func around(dir: Vector3) -> float:
	var yaw := atan2(-dir.x, -dir.z)
	return yaw - TAU if yaw > 2.2 else yaw


## A stab, or a throw, by an arm that is out of the window.
func _reaches(from: Hold, dir: Vector3) -> Hold:
	var t := _blow
	if weapon == WeaponDB.KNIFE:
		var there := _stick(from.at + dir * 0.24, dir, Vector3(0, -1, 0), from.chest, 1.0, 0.0)
		return from.to(there, smoothstep(0.02, 0.11, t) * (1.0 - smoothstep(0.18, 0.42, t)))
	if weapon != WeaponDB.GRENADE:
		return from
	var flat := Vector3(dir.x, 0, dir.z).normalized()
	var back := from.to(from, 0.0)
	back.at += flat * -0.16 + Vector3(0, 0.10, 0)
	back.way = from.way * Quaternion(Vector3.RIGHT, 0.7)
	var lets_go := from.to(from, 0.0)
	lets_go.at += flat * 0.16 + Vector3(0, 0.22, 0)
	lets_go.way = from.way * Quaternion(Vector3.RIGHT, -0.5)
	var after := from.to(from, 0.0)
	after.at += flat * 0.24 + Vector3(0, -0.20, 0)
	after.way = from.way * Quaternion(Vector3.RIGHT, -1.5)
	if t < 0.18:
		return from.to(back, smoothstep(0.0, 0.18, t))
	if t < 0.32:
		return back.to(lets_go, pow((t - 0.18) / 0.14, 1.5))
	if t < 0.48:
		return lets_go.to(after, 1.0 - pow(1.0 - (t - 0.32) / 0.16, 1.6))
	return after.to(from, smoothstep(0.52, 0.9, t))


# ------------------------------------------------------------ what the shader is told


func _tell(m: BodyMoves, h: Hold, left: Transform3D, gun: Vector4, fist: float) -> void:
	var up := Basis(Vector3.UP, h.chest.y) * Basis(Vector3.RIGHT, -h.chest.x - m.stoops) * Basis(Vector3.BACK, h.chest.z)
	var by := up.transposed()
	var g := Transform3D(Basis(h.way), h.at)
	if m.stoops > 0.0: # with the shoulders
		var usual := Basis(Vector3.UP, h.chest.y) * Basis(Vector3.RIGHT, -h.chest.x) * Basis(Vector3.BACK, h.chest.z)
		g.origin += up * Vector3(0, 0.39, 0) - usual * Vector3(0, 0.39, 0)
	var r := g * GunKit.hold_right(weapon) if weapon != WeaponDB.FISTS else Transform3D(g.basis * Basis(Vector3.RIGHT, PI * 0.5), g.origin)
	var p := WAIST + by * (r.origin - WAIST)
	if h.right > 0.01: # otherwise it hangs from the arm as that swings
		m.hand_r = Vector4(p.x, p.y, p.z, h.right)
		m.turn_r = _four(by * r.basis)
	var l := g * left
	p = WAIST + by * (l.origin - WAIST)
	if h.left > 0.01:
		m.hand_l = Vector4(p.x, p.y, p.z, h.left)
		m.turn_l = _four(by * l.basis)
	m.chest += h.chest
	m.fists = Vector2(fist * h.left, 0.95 if weapon in [WeaponDB.KNIFE, WeaponDB.BAT] else 0.74)
	# What slides or is taken out is told as the right hand has it.
	var off := GunKit.hold_right(weapon).basis.transposed() * Vector3(gun.x, gun.y, gun.z) if weapon != WeaponDB.FISTS else Vector3.ZERO
	m.gun = Vector4(off.x, off.y if gun.y > -5.0 else -9.0, off.z, gun.w)
	muzzle = g * GunKit.MUZZLE[weapon] if h.right > 0.6 else Vector3(0.24, 0.9, -0.2)
	muzzle.y -= m.drops


static func _four(b: Basis) -> Vector4:
	var q := b.orthonormalized().get_rotation_quaternion()
	return Vector4(q.x, q.y, q.z, q.w)


static func _hold(at: Vector3, yaw: float, pitch: float, roll: float, chest: Vector4, right := 1.0, left := 1.0) -> Hold:
	var h := Hold.new()
	h.at = at
	h.way = Quaternion(Vector3.UP, yaw) * Quaternion(Vector3.RIGHT, pitch) * Quaternion(Vector3.BACK, roll)
	h.chest = chest
	h.right = right
	h.left = left
	return h


## By where a bat or a knife points, which is +Y of it, and where its edge does.
static func _stick(at: Vector3, points: Vector3, edge: Vector3, chest: Vector4, right := 1.0, left := 1.0) -> Hold:
	var h := Hold.new()
	h.at = at
	var y := points.normalized()
	var z := -(edge - y * edge.dot(y)).normalized()
	h.way = Basis(y.cross(z), y, z).get_rotation_quaternion()
	h.chest = chest
	h.right = right
	h.left = left
	return h


# ------------------------------------------------------------ how it is held

## While nobody is aimed at. `runs` goes from 0 to 1.
func _carried(runs: float) -> Hold:
	match weapon:
		WeaponDB.SMG, WeaponDB.SHOTGUN, WeaponDB.CARBINE, WeaponDB.HUNTING:
			# Across the body, the muzzle down and to the left; higher when running.
			return _hold(Vector3(0.155, 1.13 + 0.06 * runs, -0.20), 0.80, lerpf(-0.60, 0.25, runs), 0.12, Vector4(0.03, -0.12, 0, 0))
		WeaponDB.MACHINE_GUN:
			return _hold(Vector3(0.200, 1.00 + 0.06 * runs, -0.12), 0.62, lerpf(-0.22, 0.20, runs), 0.10, Vector4(-0.02, -0.15, 0, 0))
		WeaponDB.ROCKET:
			return _hold(Vector3(0.200, 1.450, -0.280), 0.0, 0.16, 0.0, Vector4(0.02, -0.05, 0, 0), 1.0, 0.0)
		WeaponDB.BAT: # over the shoulder
			return _stick(Vector3(0.215, 1.225, -0.205), Vector3(0.02, 0.70, 0.62), Vector3(0.1, 0.8, -0.8), Vector4(0.02, 0, 0, 0), 1.0, 0.0)
	return _hold(Vector3(0.25, 0.86, -0.02), 0.0, -1.2, 0.0, Vector4.ZERO, 0.0, 0.0)


## Aimed, or ready to strike or to throw.
func _raised(pitch: float) -> Hold:
	var up := clampf(pitch, -1.2, 1.2)
	match weapon:
		WeaponDB.PISTOL, WeaponDB.REVOLVER:
			var b := Quaternion(Vector3.RIGHT, up)
			if single: # the right shoulder ahead, and the arm straight
				return _hold(Vector3(0.050, 1.590, 0.0) + b * Vector3(0, -BORE, -0.620), 0.0, up, 0.0, Vector4(0.03 - up * 0.30, 0.62, 0, -0.02), 1.0, 0.0)
			var h := _hold(Vector3(0.030, 1.600, 0.02) + b * Vector3(0, -BORE, -0.500), 0.0, up, 0.0, Vector4(0.07 - up * 0.30, -0.10, 0, 0.10))
			return h
		WeaponDB.ROCKET:
			var b := Quaternion(Vector3.RIGHT, up)
			return _hold(Vector3(0.190, 1.555, 0.0) + b * Vector3(0, -0.100, -0.290), 0.0, up, 0.0, Vector4(0.05 - up * 0.35, -0.42, 0.0, 0.0))
		WeaponDB.BAT:
			return _stick(Vector3(0.10, 1.33, -0.24), Vector3(0.42, 0.82, 0.40), Vector3(0.5, 0.2, -1.0), Vector4(0.10, -0.62, 0, 0))
		WeaponDB.KNIFE:
			return _stick(Vector3(0.16, 1.20, -0.36), Vector3(-0.15, 0.55, -0.85), Vector3(0, -0.6, -0.4), Vector4(0.16, 0.25, 0, 0.05), 1.0, 0.0)
		WeaponDB.GRENADE:
			return _hold(Vector3(0.30, 1.52, 0.02), -0.3, 0.7, 0.0, Vector4(-0.02 - up * 0.2, -0.55, 0, 0), 1.0, 0.0)
	# To the shoulder: one stands sideways to it, the cheek on the stock.
	var b := Quaternion(Vector3.RIGHT, up)
	return _hold(Vector3(0.106, 1.552, -0.005) + b * Vector3(0, -BORE, -STOCK[weapon]), 0.0, up, 0.0, Vector4(0.10 - up * 0.32, -0.52 - blade, 0.10, 0.24))


## A blow with what is in the hand, or a throw.
func _struck(from: Hold, pitch: float) -> Hold:
	var t := _blow
	var up := clampf(pitch, -0.9, 0.9)
	match weapon:
		WeaponDB.BAT:
			# Back, round to the front, on to the other shoulder, and home. The other way
			# round if one strikes again at once.
			var s := 1.0 if _kind == 0 else -1.0
			var back := _stick(Vector3(0.17 * s, 1.36, -0.12), Vector3(0.55 * s, 0.62, 0.55), Vector3(0.7 * s, 0.0, -0.6), Vector4(0.05, -0.80 * s, 0, 0))
			var hits := _stick(Vector3(0.03 * s, 1.24 + 0.25 * up, -0.52), Vector3(0.20 * s, 0.10 + 0.5 * up, -0.98), Vector3(-1.0 * s, 0.1, -0.2), Vector4(0.16, 0.12 * s, 0, 0))
			var past := _stick(Vector3(-0.24 * s, 1.34, -0.28), Vector3(-0.85 * s, 0.35, 0.10), Vector3(-0.2 * s, 0.1, 1.0), Vector4(0.12, 0.80 * s, 0, 0))
			if t < 0.12:
				return from.to(back, smoothstep(0.0, 0.12, t))
			if t < 0.21:
				return back.to(hits, pow((t - 0.12) / 0.09, 1.4))
			if t < 0.33:
				return hits.to(past, 1.0 - pow(1.0 - (t - 0.21) / 0.12, 1.8))
			return past.to(from, smoothstep(0.42, 0.85, t))
		WeaponDB.KNIFE:
			var out := smoothstep(0.02, 0.11, t) * (1.0 - smoothstep(0.18, 0.42, t))
			var there := _stick(Vector3(0.03, 1.30 + 0.4 * up, -0.70), Vector3(-0.05, 0.10 + up, -1.0), Vector3(0, -1, 0), Vector4(0.26, 0.62, 0, 0), 1.0, 0.0)
			if _kind == 1: # across, from the left
				there = _stick(Vector3(0.10, 1.34 + 0.4 * up, -0.60), Vector3(0.30, 0.05 + up, -0.9), Vector3(1, 0, 0), Vector4(0.18, 0.35, 0, 0), 1.0, 0.0)
				var before := _stick(Vector3(-0.22, 1.30, -0.34), Vector3(-0.8, 0.2, -0.5), Vector3(0, 0, -1), Vector4(0.15, 0.75, 0, 0), 1.0, 0.0)
				var turn := smoothstep(0.0, 0.06, t) * (1.0 - smoothstep(0.06, 0.12, t))
				return from.to(there, out).to(before, turn)
			return from.to(there, out)
		WeaponDB.GRENADE:
			# Back behind the head, over it, and after it.
			var back := _hold(Vector3(0.30, 1.60, 0.20), -0.5, 1.3, 0.0, Vector4(-0.14, -0.75, 0, 0), 1.0, 0.0)
			var lets_go := _hold(Vector3(0.14, 1.84, -0.36), 0.0, 0.2, 0.0, Vector4(0.10, 0.18, 0, 0), 1.0, 0.0)
			var after := _hold(Vector3(-0.10, 1.10, -0.44), 0.3, -1.0, 0.0, Vector4(0.34, 0.55, 0, 0), 1.0, 0.0)
			if t < 0.18:
				return from.to(back, smoothstep(0.0, 0.18, t))
			if t < 0.32:
				return back.to(lets_go, pow((t - 0.18) / 0.14, 1.5))
			if t < 0.48:
				return lets_go.to(after, 1.0 - pow(1.0 - (t - 0.32) / 0.16, 1.6))
			return after.to(from, smoothstep(0.52, 0.9, t))
	return from


# ------------------------------------------------------------ loading

## How it is held for that: where one can see what one does.
func _loading() -> Hold:
	match weapon:
		WeaponDB.PISTOL:
			return _hold(Vector3(0.090, 1.320, -0.330), 0.30, 0.42, 0.42, Vector4(0.10, -0.10, 0, 0.30))
		WeaponDB.REVOLVER:
			return _hold(Vector3(0.080, 1.300, -0.320), 0.35, 0.25 + 0.95 * smoothstep(0.18, 0.24, _load) * (1.0 - smoothstep(0.32, 0.40, _load)) - 0.55 * smoothstep(0.36, 0.44, _load) * (1.0 - smoothstep(0.66, 0.76, _load)), 0.25, Vector4(0.10, -0.10, 0, 0.30))
		WeaponDB.SHOTGUN:
			return _hold(Vector3(0.150, 1.240, -0.200), 0.50, 0.16, 0.42, Vector4(0.08, -0.25, 0, 0.26))
		WeaponDB.ROCKET:
			return _hold(Vector3(0.180, 1.120, -0.060), 0.28, 0.34, 0.0, Vector4(0.10, -0.15, 0, 0.20))
		WeaponDB.MACHINE_GUN:
			return _hold(Vector3(0.180, 1.120, -0.180), 0.42, 0.10, 0.25, Vector4(0.12, -0.20, 0, 0.30))
		WeaponDB.GRENADE:
			var there := smoothstep(0.0, 0.45, _load) * (1.0 - smoothstep(0.55, 1.0, _load))
			return _hold(Vector3(0.25, 0.86, -0.02).lerp(HIP + Vector3(-0.02, 0.06, 0.05), there), 0.0, -1.2, 0.0, Vector4.ZERO, there, 0.0)
	return _hold(Vector3(0.130, 1.270, -0.230), 0.42, 0.24, 0.34, Vector4(0.08, -0.22, 0, 0.26))


## Where the left hand is, from the weapon, where what it loads is, and how far it is
## closed.
func _by_hand(h: Hold) -> Array:
	var p := _load
	var back := Transform3D(Basis(h.way), h.at).affine_inverse()
	var rest := GunKit.hold_left(weapon)
	var grab := GunKit.GRAB[weapon]
	var lean := -0.15
	var takes := GunKit.round_it(grab, lean)
	var gun := Vector4.ZERO
	if weapon == WeaponDB.GRENADE:
		return [rest, gun, 0.3]
	if weapon == WeaponDB.SHOTGUN:
		# From the belt to the opening underneath, and pushed in.
		takes = GunKit.under(grab + Vector3(0, -0.012, 0.0))
		var belt := _at_belt(back, BELT)
		var below := _moved(takes, Vector3(-0.015, -0.055, 0.030))
		var hand := _way(p, [[0.0, takes if _said_shell else rest], [0.34, belt], [0.44, belt], [0.72, below], [0.88, takes], [1.0, takes]])
		var shell := hand * takes.affine_inverse() * grab - grab
		gun = Vector4(shell.x, shell.y, shell.z, 0.0) if p > 0.36 and p < 0.90 else Vector4(0, -9, 0, 0)
		return [hand, gun, 0.75]
	if weapon == WeaponDB.REVOLVER:
		var out := smoothstep(0.08, 0.16, p) * (1.0 - smoothstep(0.78, 0.86, p))
		gun = Vector4(-0.036 * out, -0.012 * out, 0, 0)
		var at_it := _moved(takes, Vector3(-0.036 * out, -0.012 * out, 0.02))
		var behind := _moved(GunKit.round_it(Vector3(-0.036, 0.045, 0.035), -0.9), Vector3.ZERO)
		var belt := _at_belt(back, BELT)
		return [_way(p, [[0.0, rest], [0.08, at_it], [0.30, at_it], [0.44, belt], [0.50, belt], [0.60, behind], [0.68, behind], [0.76, at_it], [0.86, at_it], [1.0, rest]]), gun, 0.6]
	if weapon == WeaponDB.ROCKET:
		takes = GunKit.under(grab + Vector3(0, -0.030, 0.0))
		var behind := _at_belt(back, BACK + Vector3(-0.12, -0.10, 0.0))
		var before := _moved(takes, Vector3(-0.02, 0.0, -0.300))
		var hand := _way(p, [[0.0, rest], [0.24, behind], [0.32, behind], [0.56, before], [0.62, before], [0.76, takes], [0.82, takes], [1.0, rest]])
		var off := hand * takes.affine_inverse() * grab - grab
		gun = Vector4(off.x, off.y, off.z, 0) if p > 0.28 else Vector4(0, -9, 0, 0)
		if p > 0.78:
			gun = Vector4.ZERO
		return [hand, gun, 0.7]
	# A magazine: out, away, another one up and in. From empty the bolt is worked after that.
	var drops := _moved(takes, Vector3(-0.02, -0.16, 0.05))
	var belt := _at_belt(back, BELT)
	var works := _empty and weapon != WeaponDB.PISTOL
	var bolt := GunKit.round_it(Vector3(-0.030, 0.062, -0.060 if weapon != WeaponDB.SMG else -0.200), 0.4)
	var pulled := _moved(bolt, Vector3(0, 0, GunKit.TRAVEL[weapon]))
	var keys: Array = [[0.0, rest], [0.12, takes], [0.17, takes], [0.27, drops], [0.36, belt], [0.42, belt], [0.55, drops], [0.63, takes], [0.68, takes]]
	keys.append_array([[0.77, bolt], [0.83, pulled], [0.87, _moved(pulled, Vector3(-0.03, 0.01, 0.01))], [1.0, rest]] if works else [[0.72, takes], [0.90, rest], [1.0, rest]])
	var hand := _way(p, keys)
	if p > 0.17 and p < 0.63:
		var off := hand * takes.affine_inverse() * grab - grab
		gun = Vector4(off.x, off.y, off.z, 0) if p < 0.35 or p > 0.42 else Vector4(0, -9, 0, 0)
	var travel := GunKit.TRAVEL[weapon]
	if weapon == WeaponDB.PISTOL: # its slide has stayed open since the last round
		gun.w = travel * (1.0 - smoothstep(0.80, 0.83, p)) if _empty else 0.0
	elif works:
		gun.w = travel * smoothstep(0.77, 0.83, p) * (1.0 - smoothstep(0.86, 0.88, p))
	return [hand, gun, 0.72]


var _said_shell := false ## this is not the first shell


static func _moved(t: Transform3D, by: Vector3) -> Transform3D:
	return Transform3D(t.basis, t.origin + by)


## A hand at the belt, as the weapon has it.
static func _at_belt(back: Transform3D, where: Vector3) -> Transform3D:
	return back * GunKit.wrist(GunKit.hand(Vector3(0.3, 0.2, -1.0), Vector3(0.1, -1.0, 0.1)), where, -1.0)


## From one place to the next, slowing down at each.
static func _way(p: float, keys: Array) -> Transform3D:
	for k in range(keys.size() - 1, -1, -1):
		if p >= keys[k][0]:
			if k == keys.size() - 1:
				return keys[k][1]
			var a: Transform3D = keys[k][1]
			var b: Transform3D = keys[k + 1][1]
			return a.interpolate_with(b, smoothstep(0.0, 1.0, (p - keys[k][0]) / maxf(keys[k + 1][0] - keys[k][0], 0.001)))
	return keys[0][1]


## What is heard while loading: from when on, and what.
static func heard(weapon_: int, empty: bool) -> Array:
	match weapon_:
		WeaponDB.PISTOL:
			return [[0.15, "mag_out"], [0.62, "mag_in"]] + ([[0.80, "rack"]] if empty else [])
		WeaponDB.REVOLVER:
			return [[0.09, "cylinder"], [0.24, "shells"], [0.60, "rounds"], [0.82, "cylinder"]]
		WeaponDB.SHOTGUN:
			return [[0.10, "shell"]]
		WeaponDB.ROCKET:
			return [[0.60, "mag_out_heavy"], [0.75, "mag_in_heavy"]]
		WeaponDB.MACHINE_GUN:
			return [[0.13, "mag_out_heavy"], [0.61, "mag_in_heavy"]] + ([[0.77, "bolt_heavy"]] if empty else [])
		WeaponDB.HUNTING:
			return [[0.15, "mag_out"], [0.62, "mag_in"]] + ([[0.77, "bolt_heavy"]] if empty else [])
		WeaponDB.SMG, WeaponDB.CARBINE:
			return [[0.15, "mag_out"], [0.62, "mag_in"]] + ([[0.77, "rack"]] if empty else [])
	return []


func _hear(p: float) -> void:
	if weapon == WeaponDB.SHOTGUN and _load >= 0.0 and (p < 0.0 or p < _load):
		if p < 0.0:
			_said_shell = false
			if _empty: # the first one of them has to go up into the barrel
				_pump = 0.05
		else:
			_said_shell = true
	if p < 0.0:
		_said = -1.0
		return
	for c: Array in heard(weapon, _empty):
		if p >= c[0] and _said < c[0]:
			cues.append(c[1])
	_said = p
