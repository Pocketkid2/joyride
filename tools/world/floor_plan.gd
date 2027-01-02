extends RefCounted
## Divides a house or an apartment into rooms and furnishes them, see homes.gd.
##
## Everything is in the home's own directions: x along the street, -z its front, heights from its
## lowest floor. `side` is 1 or -1: the stairs are on that side, the front door more on the
## other. In here it is always as if it were 1, and what comes out is turned over.

const W := Homes.WALL ## how thick an outer wall is
const I := 0.12 ## and one between two rooms
const HEAD := 2.12 ## how high a doorway is
const WAY := 0.48 ## and half as wide as it is
const STAIRS := 1.0 ## how wide they are
const TREAD := 0.28
const RISE := 0.27 ## no step is higher
const SLAB := 0.2 ## between two floors

enum { FRONT, RIGHT, BACK, LEFT } ## the walls of a house, and of every room


class Room:
	var kind := 0
	var level := 0
	var box := Rect2()
	var taken: Array[Rect2] = [] ## furniture, and where one has to be able to walk
	var clear: Array[Rect2] = [] ## before doors and in front of furniture: nothing stands there
	var panes: Array = [] ## its windows: [wall, from, to, how high they begin]


var hx := 0.0
var hz := 0.0
var each := 2.9
var floors := 1
var side := 1.0
var chance := 0
var parts: Array = [] ## [what, x0, x1, y0, y1, z0, z1, which way]
var rooms: Array[Room] = []
var windows: Array = [] ## [wall, level, from, to, y0, y1], along x or z
var marks := {} ## name -> Vector3, where one stands for something


func box(what: int, x0: float, x1: float, y0: float, y1: float, z0: float, z1: float, way := 0) -> void:
	if x1 - x0 < 0.01 or z1 - z0 < 0.01 or y1 - y0 < 0.01:
		return
	parts.append([what, x0, x1, y0, y1, z0, z1, way])


func room(kind: int, level: int, x0: float, x1: float, z0: float, z1: float) -> Room:
	var r := Room.new()
	r.kind = kind
	r.level = level
	r.box = Rect2(x0, z0, x1 - x0, z1 - z0)
	rooms.append(r)
	return r


## What is under the roof: a slab, four walls and a lid. `door` is where the front door is, in the turned
## directions, `door_half` how wide and `door_high` how high.
func shell(door: float, door_half: float, door_high: float, top: float) -> void:
	box(Rooms.FLOOR, -hx, hx, -0.6, 0.0, -hz, hz)
	box(Rooms.ROOF, -hx, hx, floors * each - SLAB, top, -hz, hz)
	var up := floors * each - SLAB
	box(Rooms.WALL, -hx, -hx + W, 0.0, up, -hz, hz)
	box(Rooms.WALL, hx - W, hx, 0.0, up, -hz, hz)
	box(Rooms.WALL, -hx + W, hx - W, 0.0, up, hz - W, hz)
	if door_half <= 0.0: # an apartment
		box(Rooms.WALL, -hx + W, hx - W, 0.0, up, -hz, -hz + W)
		return
	box(Rooms.WALL, -hx + W, door - door_half, 0.0, up, -hz, -hz + W)
	box(Rooms.WALL, door + door_half, hx - W, 0.0, up, -hz, -hz + W)
	box(Rooms.LINTEL, door - door_half, door + door_half, door_high, up, -hz, -hz + W)


## A wall between rooms along x, with doorways at `doors`, each [where, half as wide].
func wall_x(level: int, x0: float, x1: float, z: float, doors: Array) -> void:
	var y := level * each
	var up := y + each - SLAB
	var at := x0
	doors.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for d: Array in doors:
		box(Homes.INNER, at, d[0] - d[1], y, up, z - I * 0.5, z + I * 0.5)
		box(Homes.OVER, d[0] - d[1], d[0] + d[1], y + HEAD, up, z - I * 0.5, z + I * 0.5)
		at = d[0] + d[1]
	box(Homes.INNER, at, x1, y, up, z - I * 0.5, z + I * 0.5)


func wall_z(level: int, x: float, z0: float, z1: float, doors: Array) -> void:
	var y := level * each
	var up := y + each - SLAB
	var at := z0
	doors.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for d: Array in doors:
		box(Homes.INNER, x - I * 0.5, x + I * 0.5, y, up, at, d[0] - d[1])
		box(Homes.OVER, x - I * 0.5, x + I * 0.5, y + HEAD, up, d[0] - d[1], d[0] + d[1])
		at = d[0] + d[1]
	box(Homes.INNER, x - I * 0.5, x + I * 0.5, y, up, at, z1)


## Keeps the space on both sides of a doorway free.
func way(level: int, at: Vector2, half: float, along_x: bool) -> void:
	var r := Rect2(at.x - half - 0.1, at.y - 0.95, half * 2.0 + 0.2, 1.9) if along_x else Rect2(at.x - 0.95, at.y - half - 0.1, 1.9, half * 2.0 + 0.2)
	for q in rooms:
		if q.level == level and q.box.grow(I).intersects(r):
			q.clear.append(r)


# ------------------------------------------------------------ how they are divided

## One floor: living and cooking in front, sleeping and washing behind.
func bungalow(door: float) -> void:
	var ax := hx - W
	var az := hz - W
	var deep := az * 2.0
	var back := clampf(deep * 0.42, 2.5, 3.9)
	var z := az - back
	var front := room(Homes.LIVING, 0, -ax, ax, -az, z - I * 0.5)
	var bath := clampf(ax * 2.0 * 0.24, 1.8, 2.5)
	var two := ax * 2.0 > 10.2 # a second bedroom beyond it
	var b1 := ax - bath if not two else 0.4 + bath * 0.5
	var b0 := b1 - bath if two else b1
	var bed: Room
	var wash: Room
	var spare: Room = null
	if two:
		bed = room(Homes.BEDROOM, 0, -ax, b0 - I * 0.5, z + I * 0.5, az)
		wash = room(Homes.BATH, 0, b0 + I * 0.5, b1 - I * 0.5, z + I * 0.5, az)
		spare = room(Homes.STUDY, 0, b1 + I * 0.5, ax, z + I * 0.5, az)
		wall_z(0, b0, z, az, [])
		wall_z(0, b1, z, az, [])
	else:
		bed = room(Homes.BEDROOM, 0, -ax, b1 - I * 0.5, z + I * 0.5, az)
		wash = room(Homes.BATH, 0, b1 + I * 0.5, ax, z + I * 0.5, az)
		wall_z(0, b1, z, az, [])
	var ways := [[bed.box.end.x - 0.7, WAY], [wash.box.get_center().x, 0.42]]
	if spare != null:
		ways.append([spare.box.position.x + 0.7, WAY])
	wall_x(0, -ax, ax, z, ways)
	way(0, Vector2(door, -az), 0.6, true)
	for w: Array in ways:
		way(0, Vector2(w[0], z), w[1], true)
	_see(door)
	_sleep(bed, true)
	_wash(wash)
	if spare != null:
		_study(spare)
	_live(front, door, true)


## Two floors: living in front, cooking behind, and everybody sleeps upstairs.
func house(door: float) -> void:
	var ax := hx - W
	var az := hz - W
	var steps := ceili(each / RISE)
	var z0 := -az + 1.0
	var z1 := z0 + steps * TREAD
	var x0 := ax - STAIRS
	# The stairs, each step a box down to the floor.
	for k in steps - 1:
		box(Homes.STEP, x0, ax, 0.0, each * (k + 1) / steps, z0 + k * TREAD, z0 + (k + 1) * TREAD)
	box(Homes.STEP, x0, ax, 0.0, each - 0.02, z1 - TREAD, z1)
	# The floor above, with a hole over them.
	var low := each - SLAB
	box(Homes.SLAB, -hx + W, x0 - 0.06, low, each, -az, az)
	box(Homes.SLAB, x0 - 0.06, ax, low, each, -az, z0 - 0.05)
	box(Homes.SLAB, x0 - 0.06, ax, low, each, z1 - 0.02, az)
	box(Homes.RAIL, x0 - 0.06, x0, each, each + 0.95, z0 - 0.05, z1 - 0.05, 1)
	box(Homes.RAIL, x0, ax, each, each + 0.95, z0 - 0.1, z0 - 0.05)
	# Below.
	var wide := ax * 2.0 > 13.0 # with a room of its own for whoever works at home
	var left := -ax
	var ground: Array = []
	var parted := az * 2.0 > 9.4
	var zk := clampf(0.15 * az, z1 - 2.6, az - 3.1)
	var zs := zk - 1.7 if parted else 0.9 ## the way into that
	if wide:
		left = -ax + clampf(ax * 0.62, 4.6, 6.4)
		wall_z(0, left, -az, az, [[zs, 0.7]])
		ground.append(room(Homes.STUDY, 0, -ax, left - I * 0.5, -az, az))
		left += I * 0.5
	var live: Room
	var cook: Room = null
	if parted:
		live = room(Homes.LIVING, 0, left, ax, -az, zk - I * 0.5)
		cook = room(Homes.KITCHEN, 0, left, ax, zk + I * 0.5, az)
		var mid := clampf((left + x0) * 0.5, left + 1.3, x0 - 1.3)
		wall_x(0, left, x0 if zk < z1 else ax, zk, [[mid, 0.95]])
		way(0, Vector2(mid, zk), 0.95, true)
	else:
		live = room(Homes.LIVING, 0, left, ax, -az, az)
	if wide:
		way(0, Vector2(left, zs), 0.7, false)
	for r in rooms:
		if r.level == 0: # the foot of the stairs, and they themselves
			r.clear.append(Rect2(x0 - 0.95, z0 - 1.0, STAIRS + 1.0, 1.0))
			r.taken.append(Rect2(x0 - 0.06, z0, STAIRS + 0.06, z1 - z0))
	way(0, Vector2(door, -az), 0.6, true)
	# Above: a strip along the stairs, with the bath at its end.
	var x := ax - STAIRS - 1.12
	var zb := maxf(z1 + 1.1, az - 2.8)
	var hall := room(Homes.HALL, 1, x + I * 0.5, ax, -az, zb - I * 0.5)
	hall.taken.append(Rect2(x0 - 0.1, z0 - 0.15, STAIRS + 0.1, z1 - z0 + 0.15))
	var land := z1 + 0.52
	var wash := room(Homes.BATH, 1, x + I * 0.5, ax, zb + I * 0.5, az)
	wall_x(1, x, ax, zb, [[x + 0.62, 0.42]])
	way(1, Vector2(x + 0.62, zb), 0.42, true)
	if x + ax > 8.6: # a corridor, and two rooms on each side of it
		var c0 := land - 0.62
		var c1 := land + 0.62
		var xe := -ax + 1.6
		var xm := (-ax + x) * 0.5
		hall = room(Homes.HALL, 1, xe, x + I * 0.5, c0, c1)
		var far := room(Homes.BEDROOM, 1, -ax, xm - I * 0.5, -az, c0 - I * 0.5)
		var near := room(Homes.STUDY, 1, xm + I * 0.5, x - I * 0.5, -az, c0 - I * 0.5)
		var back := room(Homes.BEDROOM, 1, xm + I * 0.5, x - I * 0.5, c1 + I * 0.5, az)
		var last := room(Homes.BEDROOM, 1, -ax, xm - I * 0.5, c1 + I * 0.5, az)
		wall_x(1, -ax, x, c0, [[xm - 0.8, WAY], [xm + 0.8, WAY]])
		wall_x(1, -ax, x, c1, [[xm - 0.8, WAY], [xm + 0.8, WAY]])
		for s: float in [-0.8, 0.8]:
			way(1, Vector2(xm + s, c0), WAY, true)
			way(1, Vector2(xm + s, c1), WAY, true)
		wall_z(1, xm, -az, c0, [])
		wall_z(1, xm, c1, az, [])
		wall_z(1, xe - I * 0.5, c0, c1, [])
		box(Homes.INNER, -ax, xe - I, each, each * 2.0 - SLAB, c0, c1)
		wall_z(1, x, -az, az, [[land, 0.55]])
		_see(door)
		_sleep(far, true)
		_study(near)
		_sleep(back, false)
		_sleep(last, false)
	else:
		var zm := clampf(land - 1.1, -az + 3.0, az - 3.0)
		var first := room(Homes.BEDROOM, 1, -ax, x - I * 0.5, -az, zm - I * 0.5)
		var second := room(Homes.BEDROOM, 1, -ax, x - I * 0.5, zm + I * 0.5, az)
		var d0 := minf(zm - 0.75, z0 + 1.2)
		var d1 := maxf(land, zm + 0.62)
		wall_x(1, -ax, x, zm, [])
		var doors := [[d0, WAY], [d1, WAY]]
		var third: Room = null
		var z2 := (zm + az) * 0.5
		if az - zm > 7.4 and z2 + 1.3 < zb: # a long house has one more
			second.box.size.y = z2 - I * 0.5 - second.box.position.y
			third = room(Homes.STUDY, 1, -ax, x - I * 0.5, z2 + I * 0.5, az)
			wall_x(1, -ax, x, z2, [])
			doors.append([z2 + 0.7, WAY])
		wall_z(1, x, -az, az, doors)
		for d: Array in doors:
			way(1, Vector2(x, d[0]), WAY, false)
		_see(door)
		_sleep(first, true)
		if third != null:
			_sleep(second, false)
			_study(third)
		elif second.box.size.y > 3.3 and chance & 1:
			_sleep(second, false)
		else:
			_study(second)
	_wash(wash)
	if cook != null:
		_cook(cook)
		_live(live, door, false)
	else:
		_live(live, door, true)
	for r: Room in ground:
		_study(r)


## An apartment: windows only in front, and the way in at the back.
func flat() -> void:
	var ax := hx - W
	var az := hz - W
	var x := hx * 0.2 - 0.1 # between the two windows
	var z := az - 2.3
	var live := room(Homes.LIVING, 0, -ax, x - I * 0.5, -az, az)
	var bed := room(Homes.BEDROOM, 0, x + I * 0.5, ax, -az, z - I * 0.5)
	var wash := room(Homes.BATH, 0, x + I * 0.5, ax, z + I * 0.5, az)
	var d0 := z - 0.75
	var d1 := z + 0.75
	wall_z(0, x, -az, az, [[d0, WAY], [d1, 0.42]])
	wall_x(0, x, ax, z, [])
	way(0, Vector2(x, d0), WAY, false)
	way(0, Vector2(x, d1), 0.42, false)
	var door := x - 1.0
	marks["lift"] = Vector3(door, 0.0, az - 0.55)
	live.clear.append(Rect2(door - 0.7, az - 1.4, 1.4, 1.4))
	_see(INF, [FRONT])
	_sleep(bed, true)
	_wash(wash)
	_live(live, INF, true)


# ------------------------------------------------------------ windows

var cell := Vector2(3.1, 2.9) ## how wide and high the square is that a window stands in
var inset := Vector4(0.3, 0.3, 0.7, 0.8) ## and how much of it is glass
var blind: Callable = func(_wall: int, _at: float, _y: float) -> bool: return false ## whether something stands right outside


## Where there is a window in the picture on the outside there is one in here, unless a wall or the stairs
## are in the way.
func _see(door: float, walls: Array = [FRONT, RIGHT, BACK, LEFT]) -> void:
	for wall: int in walls:
		var half := hx if wall == FRONT or wall == BACK else hz
		var n := maxi(roundi(half * 2.0 / cell.x), 1)
		var wide := half * 2.0 / n
		for level in floors:
			for m in n:
				var a := -half + (m + inset.x) * wide
				var b := -half + (m + inset.z) * wide
				var y0 := level * cell.y + inset.y * cell.y
				var y1 := level * cell.y + inset.w * cell.y
				if wall == FRONT and level == 0 and a < door + 0.8 and b > door - 0.8:
					continue
				var mid := (a + b) * 0.5
				if blind.call(wall, mid, (y0 + y1) * 0.5):
					continue
				var r := _room_behind(wall, a, b, level)
				if r == null:
					continue
				windows.append([wall, level, a, b, y0, minf(y1, (level + 1) * each - SLAB - 0.05)])
				r.panes.append([wall, a, b, y0 - level * each])


## The room that has all of this stretch of an outer wall, or null.
func _room_behind(wall: int, a: float, b: float, level: int) -> Room:
	for r in rooms:
		if r.level != level:
			continue
		var q := r.box
		if wall == FRONT and q.position.y < -hz + W + 0.01 or wall == BACK and q.end.y > hz - W - 0.01:
			if a > q.position.x + 0.03 and b < q.end.x - 0.03:
				return r
		elif wall == LEFT and q.position.x < -hx + W + 0.01 or wall == RIGHT and q.end.x > hx - W - 0.01:
			if a > q.position.y + 0.03 and b < q.end.y - 0.03:
				return r
	return null


# ------------------------------------------------------------ furniture

## Puts something against one of the walls of a room: `wide` along it and `deep` into the room, with
## `free` metres before it. `near` says where along the wall: 0 in the middle, -1 and 1 in the
## corners. `hides` is how high it covers a window behind it, if not by its whole height. Null if
## there is no room for it.
func put(r: Room, what: int, wide: float, deep: float, high: float, walls: Array, near := 0.0, free := 0.7, hides := -1.0) -> Variant:
	for wall: int in walls:
		var along := r.box.size.x if wall == FRONT or wall == BACK else r.box.size.y
		if wide > along - 0.02:
			continue
		var tries: Array = []
		var at := 0.0
		while at <= along - wide + 0.001:
			tries.append(at)
			at += 0.1
		var want := (near + 1.0) * 0.5 * (along - wide)
		tries.sort_custom(func(a: float, b: float) -> bool: return absf(a - want) < absf(b - want) or absf(a - want) == absf(b - want) and a < b)
		for t: float in tries:
			var q := Rect2()
			var before := Rect2()
			var b := r.box
			match wall:
				FRONT:
					q = Rect2(b.position.x + t, b.position.y, wide, deep)
					before = Rect2(q.position.x, q.end.y, wide, free)
				BACK:
					q = Rect2(b.position.x + t, b.end.y - deep, wide, deep)
					before = Rect2(q.position.x, q.position.y - free, wide, free)
				LEFT:
					q = Rect2(b.position.x, b.position.y + t, deep, wide)
					before = Rect2(q.end.x, q.position.y, free, wide)
				RIGHT:
					q = Rect2(b.end.x - deep, b.position.y + t, deep, wide)
					before = Rect2(q.position.x - free, q.position.y, free, wide)
			if _before_glass(r, wall, t + (b.position.x if wall == FRONT or wall == BACK else b.position.y), wide, high if hides < 0.0 else hides):
				continue
			if not _fits(r, q, before):
				continue
			r.taken.append(q.grow(-0.01))
			if free > 0.0:
				r.clear.append(before.grow(-0.01))
			var y := r.level * each
			box(what, q.position.x, q.end.x, y, y + high, q.position.y, q.end.y, wall)
			return q
	return null


func _before_glass(r: Room, wall: int, from: float, wide: float, high: float) -> bool:
	return high > 0.75 and r.panes.any(func(p: Array) -> bool: return p[0] == wall and p[3] < high - 0.02 and from < p[2] + 0.05 and from + wide > p[1] - 0.05)


func _fits(r: Room, q: Rect2, before: Rect2) -> bool:
	if not r.box.grow(0.005).encloses(q):
		return false
	for t in r.taken:
		if t.intersects(q) or before.has_area() and t.intersects(before):
			return false
	return not r.clear.any(func(c: Rect2) -> bool: return c.intersects(q))


## Something in the middle of a room, before something else.
func stand(r: Room, what: int, q: Rect2, high: float, facing: int, solid := true) -> bool:
	if not r.box.encloses(q) or r.taken.any(func(t: Rect2) -> bool: return t.intersects(q)) or r.clear.any(func(c: Rect2) -> bool: return c.intersects(q)):
		return false
	if solid:
		r.taken.append(q.grow(-0.01))
	var y := r.level * each
	box(what, q.position.x, q.end.x, y, y + high, q.position.y, q.end.y, facing)
	return true


## A place along a wall for something flat on it, like a picture: no window there and nothing tall.
func hang(r: Room, what: int, wide: float, y0: float, y1: float, walls: Array, near := 0.0) -> void:
	for wall: int in walls:
		var b := r.box
		var from := b.position.x if wall == FRONT or wall == BACK else b.position.y
		var along := b.size.x if wall == FRONT or wall == BACK else b.size.y
		if along < wide + 0.3:
			continue
		for s: float in [near, 0.0, -0.5, 0.5, -0.9, 0.9]:
			var t := from + (s + 1.0) * 0.5 * (along - wide)
			var q := Rect2(t, b.position.y, wide, 0.04)
			match wall:
				BACK:
					q = Rect2(t, b.end.y - 0.04, wide, 0.04)
				LEFT:
					q = Rect2(b.position.x, t, 0.04, wide)
				RIGHT:
					q = Rect2(b.end.x - 0.04, t, 0.04, wide)
			if r.panes.any(func(p: Array) -> bool: return p[0] == wall and t < p[2] + 0.1 and t + wide > p[1] - 0.1):
				continue
			if r.clear.any(func(c: Rect2) -> bool: return c.intersects(q)):
				continue
			var y := r.level * each
			if parts.any(func(p: Array) -> bool: return p[3] < y + y1 and p[4] > y + y0 and p[0] != Homes.INNER and p[0] != Rooms.WALL and Rect2(p[1], p[5], p[2] - p[1], p[6] - p[5]).intersects(q.grow(0.02))):
				continue
			box(what, q.position.x, q.end.x, y + y0, y + y1, q.position.y, q.end.y, wall)
			return


const ACROSS: Array[int] = [BACK, LEFT, FRONT, RIGHT] ## the wall over there


func _live(r: Room, door: float, cooks: bool) -> void:
	if cooks:
		_cook(r)
	# The television goes where there is a sofa's length of wall, and the sofa across from it.
	var best: Array = []
	for wall: int in [LEFT, BACK, FRONT, RIGHT]:
		var along := r.box.size.x if wall == FRONT or wall == BACK else r.box.size.y
		if along > 2.4:
			best.append(wall)
	var tv: Variant = null
	for wall: int in best:
		for near: float in [0.0, -0.7, 0.7]:
			tv = put(r, Homes.TV, 1.7, 0.42, 0.52, [wall], near, 1.0, 1.3)
			if tv != null:
				if _sofa(r, wall, tv):
					break
				r.taken.pop_back()
				r.clear.pop_back()
				parts.pop_back()
				tv = null
		if tv != null:
			break
	put(r, Homes.SHELF, 1.1, 0.32, 1.95, [LEFT, BACK, FRONT, RIGHT], 0.9, 0.6)
	put(r, Homes.PLANT, 0.42, 0.42, 1.25, [FRONT, LEFT, BACK, RIGHT], -1.0, 0.0)
	put(r, Homes.LAMP, 0.36, 0.36, 1.62, [BACK, FRONT, LEFT, RIGHT], 1.0, 0.0)
	var size := r.box.get_area()
	if size > 24.0:
		put(r, Homes.ARMCHAIR, 0.85, 0.85, 0.44, [FRONT, BACK, RIGHT, LEFT], 0.4, 0.6)
	if size > 32.0: # what else large rooms have
		put(r, Homes.DRAWERS, 1.0, 0.45, 0.82, [BACK, FRONT, LEFT, RIGHT], 0.6, 0.7)
		put(r, Homes.SHELF, 1.5, 0.32, 1.95, [BACK, LEFT, RIGHT, FRONT], 0.3, 0.6)
		put(r, Homes.PLANT, 0.42, 0.42, 1.25, [BACK, RIGHT, FRONT, LEFT], 1.0, 0.0)
	if size > 45.0:
		_corner(r)
		put(r, Homes.DESK, 1.4, 0.65, 0.75, [FRONT, BACK, RIGHT, LEFT], 0.7, 0.85)
	hang(r, Homes.PICTURE, 1.1, 1.25, 1.95, [BACK, LEFT, RIGHT, FRONT])
	hang(r, Homes.PICTURE, 0.6, 1.3, 1.9, [RIGHT, FRONT, LEFT], 0.5)


## Two armchairs that face each other over a small table, somewhere where there is room.
func _corner(r: Room) -> void:
	var size := Vector2(2.9, 1.9)
	var best := Rect2()
	var most := -INF
	for turned: bool in [false, true]:
		var s := size if not turned else Vector2(size.y, size.x)
		var x := r.box.position.x + 0.1
		while x < r.box.end.x - s.x:
			var z := r.box.position.y + 0.1
			while z < r.box.end.y - s.y:
				var q := Rect2(x, z, s.x, s.y)
				if not r.taken.any(func(t: Rect2) -> bool: return t.grow(0.5).intersects(q)) and not r.clear.any(func(c: Rect2) -> bool: return c.intersects(q)):
					var off := INF
					for t in r.taken:
						off = minf(off, t.get_center().distance_to(q.get_center()))
					if off > most:
						most = off
						best = q
				z += 0.3
			x += 0.3
	if not best.has_area():
		return
	var along := best.size.x > best.size.y
	var c := best.get_center()
	var y := r.level * each
	box(Homes.RUG, best.position.x, best.end.x, y, y + 0.012, best.position.y, best.end.y, FRONT if along else LEFT)
	for s: float in [-1.0, 1.0]:
		var at := c + (Vector2(s * 0.98, 0.0) if along else Vector2(0.0, s * 0.98))
		stand(r, Homes.ARMCHAIR, Rect2(at - Vector2(0.425, 0.425), Vector2(0.85, 0.85)), 0.44, (LEFT if s < 0.0 else RIGHT) if along else (FRONT if s < 0.0 else BACK))
	stand(r, Homes.LOW_TABLE, Rect2(c - (Vector2(0.28, 0.45) if along else Vector2(0.45, 0.28)), Vector2(0.56, 0.9) if along else Vector2(0.9, 0.56)), 0.4, LEFT if along else FRONT)


## Across from the television, looking at it, with a low table and a rug between them.
func _sofa(r: Room, wall: int, tv: Rect2) -> bool:
	var mid := tv.get_center()
	for far: float in [2.3, 2.0, 2.7, 1.7]:
		var q := Rect2()
		match wall:
			FRONT:
				q = Rect2(mid.x - 1.05, tv.end.y + far, 2.1, 0.92)
			BACK:
				q = Rect2(mid.x - 1.05, tv.position.y - far - 0.92, 2.1, 0.92)
			LEFT:
				q = Rect2(tv.end.x + far, mid.y - 1.05, 0.92, 2.1)
			RIGHT:
				q = Rect2(tv.position.x - far - 0.92, mid.y - 1.05, 0.92, 2.1)
		if not r.box.grow(0.005).encloses(q) or r.taken.any(func(t: Rect2) -> bool: return t.intersects(q)) or r.clear.any(func(c: Rect2) -> bool: return c.intersects(q)):
			continue
		# Either right at the wall behind it, or with room to walk round.
		var back := 9.0
		match ACROSS[wall]:
			FRONT:
				back = q.position.y - r.box.position.y
			BACK:
				back = r.box.end.y - q.end.y
			LEFT:
				back = q.position.x - r.box.position.x
			RIGHT:
				back = r.box.end.x - q.end.x
		if back > 0.25 and back < 0.85:
			continue
		if not stand(r, Homes.SOFA, q, 0.44, ACROSS[wall]):
			continue
		var between := (tv.get_center() + q.get_center()) * 0.5
		between = between.lerp(q.get_center(), 0.22)
		var t := Rect2(between - Vector2(0.5, 0.28), Vector2(1.0, 0.56)) if wall == FRONT or wall == BACK else Rect2(between - Vector2(0.28, 0.5), Vector2(0.56, 1.0))
		var rug := Rect2(between - Vector2(1.35, 0.85), Vector2(2.7, 1.7)) if wall == FRONT or wall == BACK else Rect2(between - Vector2(0.85, 1.35), Vector2(1.7, 2.7))
		rug = rug.intersection(r.box)
		var y := r.level * each
		box(Homes.RUG, rug.position.x, rug.end.x, y, y + 0.012, rug.position.y, rug.end.y, wall)
		r.clear.pop_back() # the table may stand in what was kept free before the television
		r.clear = r.clear.filter(func(c: Rect2) -> bool: return true)
		stand(r, Homes.LOW_TABLE, t, 0.4, wall)
		return true
	return false


func _cook(r: Room) -> void:
	# As long a row as there is a wall for, the refrigerator at one end.
	for long: float in [3.6, 3.0, 2.4, 1.8]:
		var q: Variant = put(r, Homes.KITCHEN_ROW, long, 0.62, 0.92, [RIGHT, BACK, LEFT, FRONT] if r.kind == Homes.LIVING else [BACK, RIGHT, LEFT], 1.0 if r.kind == Homes.LIVING else -0.6, 0.95, 0.6)
		if q != null:
			marks["kitchen"] = Vector3((q as Rect2).get_center().x, r.level * each, (q as Rect2).get_center().y)
			break
	put(r, Homes.FRIDGE, 0.78, 0.7, 1.85, [RIGHT, BACK, LEFT, FRONT], 1.0, 0.8)
	_eat(r)
	if r.kind == Homes.KITCHEN and r.box.get_area() > 18.0:
		put(r, Homes.DRAWERS, 1.3, 0.45, 0.82, [FRONT, LEFT, RIGHT, BACK], 0.5, 0.7)
		put(r, Homes.SHELF, 1.1, 0.32, 1.95, [FRONT, LEFT, RIGHT, BACK], -0.5, 0.6)
		put(r, Homes.PLANT, 0.42, 0.42, 1.25, [BACK, LEFT, RIGHT, FRONT], 1.0, 0.0)
		hang(r, Homes.PICTURE, 0.9, 1.3, 1.9, [FRONT, LEFT, RIGHT, BACK], 0.5)


## A table with chairs, wherever it fits.
func _eat(r: Room) -> void:
	var b := r.box
	var best := Rect2()
	var least := INF
	for turned: bool in [false, true]:
		var size := Vector2(1.5, 0.85) if not turned else Vector2(0.85, 1.5)
		var room_for := size + (Vector2(0.3, 1.5) if not turned else Vector2(1.5, 0.3))
		var x := b.position.x + room_for.x * 0.5
		while x <= b.end.x - room_for.x * 0.5:
			var z := b.position.y + room_for.y * 0.5
			while z <= b.end.y - room_for.y * 0.5:
				var q := Rect2(Vector2(x, z) - room_for * 0.5, room_for)
				if not r.taken.any(func(t: Rect2) -> bool: return t.intersects(q)) and not r.clear.any(func(c: Rect2) -> bool: return c.intersects(q)):
					# Near the kitchen, and not in the middle of everything.
					var to: Vector3 = marks.get("kitchen", Vector3(b.get_center().x, 0, b.get_center().y))
					var off := Vector2(x, z).distance_to(Vector2(to.x, to.z))
					if off < least:
						least = off
						best = Rect2(Vector2(x, z) - size * 0.5, size)
				z += 0.2
			x += 0.2
	if not best.has_area():
		return
	var along := best.size.x > best.size.y
	stand(r, Homes.TABLE, best, 0.75, FRONT if along else LEFT)
	for k in 4:
		var s := -1.0 if k % 2 == 0 else 1.0
		var t := -1.0 if k < 2 else 1.0
		var at := best.get_center() + (Vector2(t * 0.38, s * 0.62) if along else Vector2(s * 0.62, t * 0.38))
		stand(r, Homes.CHAIR, Rect2(at - Vector2(0.2, 0.2), Vector2(0.4, 0.4)), 0.46, (FRONT if s < 0.0 else BACK) if along else (LEFT if s < 0.0 else RIGHT))


func _sleep(r: Room, mine: bool) -> void:
	var size := Vector2(1.6, 2.05) if mine or r.box.get_area() > 12.0 else Vector2(1.0, 2.0)
	var q: Variant = put(r, Homes.BED, size.x + 0.55, size.y, 0.52, [BACK, LEFT, RIGHT, FRONT], 0.0, 0.5)
	if q == null:
		q = put(r, Homes.BED, size.x, size.y, 0.52, [BACK, LEFT, RIGHT, FRONT], 1.0, 0.45)
	if q == null:
		q = put(r, Homes.BED, 1.0, 1.95, 0.52, [BACK, LEFT, RIGHT, FRONT], 1.0, 0.4)
	if q != null and (mine or not marks.has("bed")):
		var b: Rect2 = q
		marks["bed"] = Vector3(b.get_center().x, r.level * each, b.get_center().y)
	put(r, Homes.WARDROBE, 1.5, 0.6, 2.05, [FRONT, RIGHT, LEFT, BACK], 0.9, 0.75)
	put(r, Homes.DRAWERS, 1.0, 0.45, 0.82, [RIGHT, LEFT, FRONT, BACK], -0.8, 0.6)
	if r.box.get_area() > 17.0:
		put(r, Homes.DESK, 1.3, 0.62, 0.75, [FRONT, LEFT, RIGHT, BACK], -0.5, 0.8)
		put(r, Homes.ARMCHAIR, 0.85, 0.85, 0.44, [LEFT, RIGHT, FRONT, BACK], 0.9, 0.5)
		put(r, Homes.PLANT, 0.42, 0.42, 1.25, [FRONT, RIGHT, LEFT, BACK], -1.0, 0.0)
	hang(r, Homes.PICTURE, 0.8, 1.3, 1.9, [LEFT, RIGHT, BACK, FRONT])


func _study(r: Room) -> void:
	put(r, Homes.DESK, 1.4, 0.65, 0.75, [BACK, FRONT, LEFT, RIGHT], 0.0, 0.85)
	put(r, Homes.SHELF, 1.5, 0.32, 1.95, [LEFT, RIGHT, FRONT, BACK], 0.0, 0.6)
	if r.box.get_area() > 9.0:
		put(r, Homes.SHELF, 1.1, 0.32, 1.95, [RIGHT, LEFT, FRONT, BACK], 0.5, 0.6)
	if r.box.get_area() > 14.0:
		put(r, Homes.ARMCHAIR, 0.85, 0.85, 0.44, [RIGHT, FRONT, LEFT, BACK], -0.9, 0.5)
		put(r, Homes.LAMP, 0.36, 0.36, 1.62, [RIGHT, FRONT, LEFT, BACK], -1.0, 0.0)
	put(r, Homes.PLANT, 0.42, 0.42, 1.25, [FRONT, BACK, LEFT, RIGHT], 1.0, 0.0)
	if r.box.get_area() > 20.0:
		_corner(r)
		put(r, Homes.SHELF, 1.5, 0.32, 1.95, [BACK, FRONT, LEFT, RIGHT], -0.8, 0.6)
		put(r, Homes.DRAWERS, 1.0, 0.45, 0.82, [LEFT, RIGHT, BACK, FRONT], 0.8, 0.6)
	hang(r, Homes.PICTURE, 1.0, 1.25, 1.95, [BACK, RIGHT, LEFT, FRONT])


func _wash(r: Room) -> void:
	if put(r, Homes.TUB, 1.65, 0.75, 0.55, [BACK, RIGHT, LEFT, FRONT], 1.0, 0.45) == null:
		put(r, Homes.SHOWER, 0.9, 0.9, 2.0, [BACK, RIGHT, LEFT, FRONT], 1.0, 0.4)
	put(r, Homes.BASIN, 0.8, 0.5, 0.86, [LEFT, RIGHT, BACK, FRONT], 0.6, 0.55)
	put(r, Homes.TOILET, 0.46, 0.7, 0.42, [LEFT, RIGHT, BACK, FRONT], -0.6, 0.4)


# ------------------------------------------------------------ done

## All of it in the directions of the house as it stands there.
func turned() -> void:
	if side > 0.0:
		return
	for p: Array in parts:
		var a: float = p[1]
		p[1] = -p[2]
		p[2] = -a
		if p[7] == LEFT or p[7] == RIGHT:
			p[7] = LEFT + RIGHT - p[7]
	for w: Array in windows:
		if w[0] == LEFT or w[0] == RIGHT:
			w[0] = LEFT + RIGHT - w[0]
		else:
			var a: float = w[2]
			w[2] = -w[3]
			w[3] = -a
	for r in rooms:
		r.box = Rect2(-r.box.end.x, r.box.position.y, r.box.size.x, r.box.size.y)
	for key: String in marks:
		marks[key].x *= -1.0
