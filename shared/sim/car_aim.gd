class_name CarAim
extends RefCounted
## Shooting out of a car: with what from which seat, where the weapon is then, and which
## window it goes through. Client and server find that out by the same rules, and people
## are drawn by them.
##
## Whoever drives has one hand for it. What needs only one is aimed from the seat, through
## the windshield, the rear window or across the car, or with the arm out of one's own
## window. What needs both is for passengers: they put half of their body out of it.
##
## Places are a car's own, as in CarGlass: x to the right, y up, -z ahead.

enum { INSIDE, WINDOW, OUT }

const TAKES: Array[float] = [0.24, 0.7] ## seconds until it is raised: with one hand, and out of the window
const ARM := 0.50 ## from the shoulder to the fist
const BENT := 0.24 ## the same with the elbow bent, so that the weapon stays behind the glass until it shoots
const BARREL := 0.17 ## and from there to where a pistol ends
const RIFLE := 0.62 ## the same from the shoulder for what is held with both hands
const ROOM := 0.16 ## so far back goes who has the windshield right before them
const BENDS := 0.42 ## metres somebody moves in their seat to get a clear line
## What somebody takes in hand who has nothing there that would do.
const FIRST: Array[int] = [WeaponDB.PISTOL, WeaponDB.REVOLVER, WeaponDB.SMG, WeaponDB.CARBINE, WeaponDB.SHOTGUN, WeaponDB.HUNTING, WeaponDB.MACHINE_GUN,
		WeaponDB.GRENADE, WeaponDB.ROCKET, WeaponDB.KNIFE, WeaponDB.BAT]


## How somebody shoots in one direction.
class Way:
	var how := INSIDE
	var pane := -1 ## the window it goes through, or -1 if there is none in the way
	var out := false ## the weapon itself is through it, and not only what it fires
	var hand := Vector3.ZERO ## where the fist is
	var at := Vector3.ZERO ## where shots begin
	var left := false ## it is in the left hand
	var blocked := false ## the car itself is in the way


# ------------------------------------------------------------ who may do what

## Whether that is of any use on that seat.
static func usable(weapon: int, seat: int) -> bool:
	return weapon != WeaponDB.FISTS and (seat != 0 or WeaponDB.ONE_HAND[weapon])


## Whether one has to get out of the window for it.
static func leans(weapon: int, seat: int) -> bool:
	return seat != 0 and not WeaponDB.ONE_HAND[weapon]


## What there is to choose from on a seat, a bit for each. Whoever drives can also have
## nothing in hand.
static func choice(owned: int, seat: int) -> int:
	if seat != 0:
		return owned
	var out := 1
	for w in range(1, WeaponDB.COUNT):
		if owned & (1 << w) and WeaponDB.ONE_HAND[w]:
			out |= 1 << w
	return out


## Whether the buttons ask for it. Whoever drives has to aim; a passenger can also just
## shoot, and aims by that.
static func wants(buttons: int, seat: int) -> bool:
	return buttons & (InputCmd.AIM if seat == 0 else InputCmd.AIM | InputCmd.FIRE) != 0


## The first thing that can be used on that seat, or -1.
static func first(st: ActorState) -> int:
	for w in FIRST:
		if st.owned & (1 << w) and usable(w, st.seat) and (not WeaponDB.eats(w) or st.mag[w] + st.spare[w] > 0):
			return w
	return -1


## Whether half of somebody is out of the window.
static func is_out(st: ActorState) -> bool:
	return st.car != 0 and st.out > 0.6 and leans(st.slot, st.seat)


# ------------------------------------------------------------ where, and through what

static func to_world(car: CarState, at: Vector3) -> Vector3:
	return car.pos + car.rot * at


## A direction as the car has it.
static func to_car(car: CarState, yaw: float, pitch: float) -> Vector3:
	return car.rot.inverse() * Vector3.FORWARD.rotated(Vector3.RIGHT, pitch).rotated(Vector3.UP, yaw)


## The number of the window next to a seat, or -1.
static func own_pane(m: int, seat: int) -> int:
	var all := CarGlass.panes(m)
	var side := 0 if seat % 2 == 1 else 1
	var k := 4 + side if seat >= 2 else 2 + side
	if seat >= 2 and all[k].is_empty():
		k = 2 + side
	return k if not all[k].is_empty() else -1


## Its opening: half the width of the car at its foot, how high that is next to the seat,
## and from where to where it goes.
static func opening(m: int, seat: int) -> Vector4:
	var p: PackedVector3Array = CarGlass.panes(m)[own_pane(m, seat)]
	var a := (p[0].z + p[3].z) * 0.5
	var b := (p[1].z + p[2].z) * 0.5
	var foot := 0.0 # where it goes up to the back, or down, the higher end of what one leans on
	for z: float in [-0.25, 0.1]:
		foot = maxf(foot, lerpf(p[0].y, p[1].y, clampf((CarShape.seat_at(m, seat).z + z - p[0].z) / (p[1].z - p[0].z), 0.0, 1.0)))
	return Vector4(maxf(absf(p[0].x), absf(p[1].x)), foot, minf(a, b), maxf(a, b))


## The best way to shoot there from a seat. `dir` is the car's own.
static func way(m: int, seat: int, weapon: int, dir: Vector3) -> Way:
	if leans(weapon, seat):
		return _out(m, seat, weapon, dir)
	var side := 1.0 if seat % 2 == 1 else -1.0
	# Neither through the windshield nor through the rear window.
	var outward := dir.x * side > (dir.z * 0.35 if dir.z > 0.0 else -dir.z * 0.72)
	if WeaponDB.HOW[weapon] != WeaponDB.BULLET: # nobody throws or stabs through the car
		var w := _window(m, seat, dir)
		w.blocked = WeaponDB.HOW[weapon] == WeaponDB.BLOW and w.blocked
		return w
	var w := _window(m, seat, dir) if outward else _inside(m, seat, dir)
	if w.blocked:
		var other := _inside(m, seat, dir) if outward else _window(m, seat, dir)
		if not other.blocked:
			return other
	return w


## Where they hold the weapon as long as that way is blocked: as close to it as it goes
## without putting it through the car.
static func holds(m: int, seat: int, weapon: int, dir: Vector3) -> Vector3:
	var yaw := atan2(-dir.x, -dir.z)
	var pitch := asin(clampf(dir.y, -1.0, 1.0))
	if leans(weapon, seat):
		var free := CarLean.nearest(m, seat, weapon, dir)
		if CarLean.none(m, seat, weapon, dir): # beside it, and up a little
			return free.rotated(free.cross(Vector3.UP).normalized(), 0.35)
		for k in range(1, 13):
			var up := minf(pitch + k * 0.1, 1.2)
			var to := Vector3.FORWARD.rotated(Vector3.RIGHT, up).rotated(Vector3.UP, yaw)
			if not way(m, seat, weapon, to).blocked:
				return to
	for k in range(1, 9):
		for up: float in [pitch + k * 0.1, pitch - k * 0.1]:
			if absf(up) < 1.3:
				var to := Vector3.FORWARD.rotated(Vector3.RIGHT, up).rotated(Vector3.UP, yaw)
				if not way(m, seat, weapon, to).blocked:
					return to
	return Vector3.FORWARD.rotated(Vector3.UP, yaw)


## With the arm out of one's own window.
static func _window(m: int, seat: int, dir: Vector3) -> Way:
	var w := Way.new()
	var o := opening(m, seat)
	var side := 1.0 if seat % 2 == 1 else -1.0
	var flat := Vector2(dir.x, dir.z).normalized()
	w.how = WINDOW
	w.pane = own_pane(m, seat)
	w.out = true
	w.left = side < 0.0
	w.hand = Vector3(side * (o.x + 0.10 + 0.12 * maxf(flat.x * side, 0.0)), o.y + 0.22 + 0.2 * maxf(dir.y, 0.0), clampf(CarShape.seat_at(m, seat).z - 0.16 + 0.22 * flat.y, o.z + 0.14, maxf(o.w - 0.14, o.z + 0.14)))
	w.at = w.hand + dir * BARREL
	w.blocked = _own(m, w.at, dir)
	return w


## From the seat, over the wheel or between the seats. Whoever does not quite see it bends
## a little to one side, up or down.
static func _inside(m: int, seat: int, dir: Vector3) -> Way:
	var w := Way.new()
	var side := 1.0 if seat % 2 == 1 else -1.0
	var from := CarShape.seat_at(m, seat) + Vector3(0, 0.72, -0.08)
	var back := smoothstep(0.2, 0.8, dir.z)
	from.x -= side * 0.24 * back
	var room := ROOM * smoothstep(0.5, 0.9, -dir.z)
	from -= dir * room
	w.left = side > 0.0 and dir.z > -0.8 # the hand next to the middle, but ahead always the right one
	w.blocked = true
	w.hand = from + dir * (BENT + room)
	w.at = w.hand + dir * BARREL
	var all := CarGlass.panes(m)
	var least := BENDS
	for k in CarGlass.MOST:
		var p: PackedVector3Array = all[k]
		if p.is_empty():
			continue
		var n := (p[1] - p[0]).cross(p[3] - p[0]).normalized() # outwards
		var down := dir.dot(n)
		if down < 0.05:
			continue
		var far := (p[0] - from).dot(n) / down
		if far < 0.2:
			continue
		var meets := from + dir * far
		var there := meets
		for again in 2:
			for i in 4:
				var inward := n.cross(p[(i + 1) & 3] - p[i]).normalized()
				there += inward * maxf(0.07 - (there - p[i]).dot(inward), 0.0)
		var off := there - meets
		off -= dir * off.dot(dir)
		if off.length() >= least or _own(m, there + dir * 0.05, dir):
			continue
		least = off.length()
		w.pane = k
		var reach := clampf(far - BARREL - 0.05, BENT, ARM + room)
		w.out = far < reach + BARREL
		w.blocked = false
		w.hand = from + off + dir * reach
		w.at = w.hand + dir * BARREL
	if w.blocked and CarShape.is_open(m): # nothing over one's head there
		for up: float in [0.0, 0.18, 0.36]:
			if not _own(m, from + Vector3(0, up, 0) + dir * (0.3 + room), dir):
				w.hand.y += up
				w.at.y += up
				w.blocked = false
				break
	elif not CarShape.is_open(m): # and a roof everywhere else
		var over := maxf(w.hand.y - CarShape.top_at(m, w.hand.z / CarDB.HALF_LONG[m] * 0.5 + 0.5) + 0.10, 0.0)
		w.hand.y -= over
		w.at.y -= over
	return w


## Half of the body out of the window.
static func _out(m: int, seat: int, weapon: int, dir: Vector3) -> Way:
	var w := Way.new()
	w.how = OUT
	w.pane = own_pane(m, seat)
	w.out = true
	w.hand = body_out(m, seat, weapon, dir) * Vector3(0.106, 1.50, 0.0)
	w.at = w.hand + dir * RIFLE
	w.blocked = CarLean.none(m, seat, weapon, dir) or _own(m, w.at, dir)
	return w


## Where the hips are of somebody who leans out of the window, before CarLean has its say:
## right over the edge of the door.
static func sill(m: int, seat: int) -> Vector3:
	var o := opening(m, seat)
	var room := minf(0.27, (o.w - o.z) * 0.5)
	return Vector3(o.x * (1.0 if seat % 2 == 1 else -1.0), o.y + 0.11, clampf(CarShape.seat_at(m, seat).z - 0.05, o.z + room, o.w - room))


## How somebody is placed and turned who leans out of the window and aims there, feet at 0:
## away from the car, and their front to where they shoot.
static func body_out(m: int, seat: int, weapon: int, dir: Vector3) -> Transform3D:
	var how := CarLean.of(m, seat, weapon, dir)
	var side := 1.0 if seat % 2 == 1 else -1.0
	var b := Basis(Vector3.BACK, -how.z * side) * Basis(Vector3.UP, turn_out(seat, dir, how.z))
	return Transform3D(b, sill(m, seat) + Vector3(how.x * side, how.y, 0) - b.y * BodyMoves.HIPS)


## Which way they face then, about their own upright, if they lean out that far.
static func turn_out(seat: int, dir: Vector3, tilt: float) -> float:
	var side := 1.0 if seat % 2 == 1 else -1.0
	var d := Basis(Vector3.BACK, tilt * side) * dir
	var to := -PI * 0.5 * side # it goes round by the outside
	return to + wrapf(atan2(-d.x, -d.z) - to, -PI, PI)


# ------------------------------------------------------------ the car in the way

const _CUTS := 40
static var _shapes := {} ## of each model how high it is along its length: the body, and with the cabin


static func _shape(m: int) -> Array:
	if not _shapes.has(m):
		var low := PackedFloat32Array()
		var high := PackedFloat32Array()
		for k in _CUTS + 1:
			var t := k / float(_CUTS)
			low.append(CarShape.body_at(m, t))
			high.append(CarShape.top_at(m, t))
		_shapes[m] = [low, high]
	return _shapes[m]


## Whether a shot from there hits the car it comes from.
static func _own(m: int, from: Vector3, dir: Vector3) -> bool:
	var shape := _shape(m)
	var side: PackedVector3Array = CarGlass.panes(m)[2]
	var foot := (side[0] + side[1]) * 0.5
	var top := (side[2] + side[3]) * 0.5
	var long := CarDB.HALF_LONG[m]
	var wide := CarDB.HALF_WIDE[m]
	var behind := CarShape.cab_of(m).y if CarShape.has_box(m) else INF # there the box begins
	var p := from
	for k in 90:
		p += dir * 0.09
		if p.y > CarDB.HIGH[m] and dir.y >= 0.0 or p.y < 0.25 or absf(p.x) > wide and p.x * dir.x >= 0.0 or absf(p.z) > long and p.z * dir.z >= 0.0:
			return false
		if absf(p.z) >= long or absf(p.x) >= wide - 0.03:
			continue
		var at := clampi(roundi((p.z / long * 0.5 + 0.5) * _CUTS), 0, _CUTS)
		if p.y < shape[0][at] - 0.05 or p.z > behind and p.y < shape[1][at]:
			return true
		if p.y < shape[1][at] - 0.05 and absf(p.x) < lerpf(foot.x, top.x, clampf((p.y - foot.y) / (top.y - foot.y), 0.0, 1.0)) - 0.04:
			return true
	return false
