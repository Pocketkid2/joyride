extends SceneTree
## Makes client/models/cars.bin: all cars and trucks, drawn by car_maker.gd after what
## car_list.gd says about each. Every car becomes one mesh the way car.gdshader wants
## it: each corner knows the part and the door it belongs to, and the hinge or the axle that
## turns about. There are two of them for near by and for a little further off, one for afar,
## which is a plain hull with pictures of the car on it, and one for cars that stand about
## in the distance. What the game has to know of their shape goes to shared/sim/car_shapes.gd.
##
##   tools/models.sh cars
##
## First every car is drawn by a Godot of its own (ONLY=number, without a window), which takes ten seconds or so;
## then one with a window puts them together (FROM=folder) and takes the pictures with the game's own engine.
## With DIR it leaves everything there instead of in the game.

const Maker := preload("res://tools/models/car_maker.gd")
const List := preload("res://tools/models/car_list.gd")
const Signs := preload("res://tools/models/car_signs.gd")
const Piece := preload("res://tools/models/piece.gd")
const OUT := "res://client/models/cars.bin"
const SHAPES := "res://shared/sim/car_shapes.gd"

## As in client/car_kit.gd.
enum { FIXED, PAINT, GLASS, HEAD, TAIL, WHEEL, SIREN_L, SIREN_R, FOLK, LIVERY, PICTURE, PLATE }

const LAYER := 1024
const CELL := 256 ## pixels for the views of one car from afar, of which there are so many in a row
const CELLS := Vector2i(6, 4)


func _init() -> void:
	create_timer(1200.0).timeout.connect(quit)
	_go.call_deferred()


func _go() -> void:
	var dir := OS.get_environment("DIR")
	if OS.get_environment("ONLY") != "":
		var m := OS.get_environment("ONLY").to_int()
		var began := Time.get_ticks_msec()
		var car := _car(m)
		print("%-12s %5d and %5d triangles, %d of 20000 looks found a hole, %.0f s" % [List.ALL[m].name, car.many[0], car.many[1], car.seen, (Time.get_ticks_msec() - began) / 1000.0])
		FileAccess.open(dir.path_join("car_%d.bin" % m), FileAccess.WRITE).store_buffer(var_to_bytes(car))
		quit()
		return
	var out := {cars = []}
	var shapes := PackedStringArray()
	for m in List.ALL.size():
		var car: Dictionary = bytes_to_var(FileAccess.get_file_as_bytes(OS.get_environment("FROM").path_join("car_%d.bin" % m)))
		out.cars.append(car)
		shapes.append(_shape(car, m))
	var signs := await Signs.draw(self)
	await _pictures(out, signs)
	_save(out, signs, shapes)
	quit()


# ------------------------------------------------------------ one car

func _car(m: int) -> Dictionary:
	var of: Dictionary = List.ALL[m]
	var maker := Maker.new(of, true)
	var parts := maker.make()
	if OS.has_environment("HOLES"):
		var holes := maker.see_through()
		holes.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.z < b.z)
		for k in range(0, holes.size(), maxi(holes.size() / 24, 1)):
			print("    ", holes[k])
	var car := {name = of.name, many = [], seen = maker.see_through().size(), steering = of.steering, seams = of.seams, sill = of.sill, floor = of.floor, seats = of.seats.map(func(s: Array) -> Vector4: return Vector4(s[0], s[1], s[2], s[3])), open = of.get("open", false)}
	_measure(parts, of, car)
	car.boot = maker.boot_at()
	_panes(parts, car)
	_lamps(parts, of, car)
	_light(parts)
	car.near = _together(parts, car)
	_contours(parts, car)
	car.far = _hull(parts, car, m, 13, true)
	car.toy = _hull(parts, car, m, 7, false)
	var plain := Maker.new(of, false).make()
	for p in plain:
		if p.part == GLASS and p.pane < 8:
			_across(p, car.panes[p.pane])
	_light(plain)
	car.mid = _together(plain, car, m)
	return car


## What it is made of, without what else its name says.
static func _stuff(p: Piece) -> String:
	return p.name.get_slice("|", 0).get_slice("@", 0)


## What one sees of the car from outside.
static func _outer(p: Piece) -> bool:
	return p.part in [PAINT, LIVERY] and _stuff(p) != "edge" or _stuff(p) in ["black", "trim", "chrome", "steel", "canvas", "cloth"]


func _measure(parts: Array[Piece], of: Dictionary, car: Dictionary) -> void:
	car.axles = []
	for k in 4:
		var s := -1.0 if k % 2 == 0 else 1.0
		var own: Array = of.tires[k >> 1] if of.has("tires") else of.tire
		var mid := Vector3(s * (float(of.track) + of.tire[1] - own[1]), own[0], of.body.wells[k >> 1][0])
		car.axles.append(AABB(mid - Vector3(own[1], own[0], own[0]), Vector3(own[1], own[0], own[0]) * 2.0))
	car.base = of.body.wells[1][0] - of.body.wells[0][0]
	car.wheel = of.tire[0]
	car.long = 0.0
	car.high = 0.0
	car.wide = 0.0
	for p in parts:
		var what := _stuff(p)
		if p.door > 0 or "|" in p.name or what not in ["paint", "white", "canvas", "box", "trim", "chrome", "steel"]:
			continue
		for i in p.idx:
			var q := p.v[i]
			if q.y < 1.3: # with its bumpers, and without what is on the roof
				car.long = maxf(car.long, absf(q.z))
			if what in ["paint", "white", "canvas", "box"]:
				car.high = maxf(car.high, q.y)
				car.wide = maxf(car.wide, absf(q.x))
	print("  %s: half long %.3f wide %.3f high %.3f base %.3f wheel %.3f track %.3f" % [of.name, car.long, car.wide, car.high, car.base, car.wheel, of.track])


# ------------------------------------------------------------ windows and lamps

## Gives the glass the measures glass.gdshader wants. What the game keeps of each window are its four
## corners.
func _panes(parts: Array[Piece], car: Dictionary) -> void:
	car.panes = []
	for k in 8:
		var all := PackedVector3Array()
		for p in parts:
			if p.part == GLASS and p.pane == k:
				for i in p.idx:
					all.append(p.v[i])
		car.panes.append(_corners(all, k))
	for p in parts:
		if p.part == GLASS and p.pane < 8:
			_across(p, car.panes[p.pane])


## The four corners of a window, anticlockwise from outside beginning at the lower left.
func _corners(all: PackedVector3Array, k: int) -> PackedVector3Array:
	if all.is_empty():
		return PackedVector3Array()
	var box := AABB(all[0], Vector3.ZERO)
	for q in all:
		box = box.expand(q)
	var right: Vector3 = [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK][k if k < 2 else 2 + k % 2]
	var mid := box.get_center()
	var w := maxf(absf(box.size.dot(right.abs())) * 0.5, 0.01)
	var h := maxf(box.size.y * 0.5, 0.01)
	var out := PackedVector3Array()
	for c: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		var best := all[0]
		var far := -INF
		for q in all:
			var d := (q - mid).dot(right) / w * c.x + (q.y - mid.y) / h * c.y
			if d > far:
				far = d
				best = q
		out.append(best)
	if out[2].distance_to(out[3]) < 0.08: # one that comes to a point
		out[2] += right * 0.04
		out[3] -= right * 0.04
	if out[0].distance_to(out[1]) < 0.08:
		out[1] += right * 0.04
		out[0] -= right * 0.04
	return out


## UV in metres from the middle of the window, UV2 which it is and how large.
func _across(p: Piece, q: PackedVector3Array) -> void:
	var right := (q[1] - q[0] + q[2] - q[3]).normalized()
	var up := (q[3] - q[0] + q[2] - q[1])
	up = (up - right * up.dot(right)).normalized()
	var flat: Array[Vector2] = []
	for c in q:
		flat.append(Vector2((c - q[0]).dot(right), (c - q[0]).dot(up)))
	var w := (flat[1].distance_to(flat[0]) + flat[2].distance_to(flat[3])) * 0.25
	var h := (flat[3].distance_to(flat[0]) + flat[2].distance_to(flat[1])) * 0.25
	for i in p.v.size():
		var at := Vector2((p.v[i] - q[0]).dot(right), (p.v[i] - q[0]).dot(up))
		var s := 0.5
		var t := 0.5
		for again in 12: # where between the four corners that is
			var here := flat[0].lerp(flat[1], s).lerp(flat[3].lerp(flat[2], s), t)
			var ds := (flat[1] - flat[0]).lerp(flat[2] - flat[3], t)
			var dt := (flat[3] - flat[0]).lerp(flat[2] - flat[1], s)
			var det := ds.cross(dt)
			if absf(det) < 1e-7:
				break
			var off := at - here
			s = clampf(s + off.cross(dt) / det, -0.2, 1.2)
			t = clampf(t + ds.cross(off) / det, -0.2, 1.2)
		p.uv[i] = Vector2((clampf(s, 0.0, 1.0) - 0.5) * 2.0 * w, (clampf(t, 0.0, 1.0) - 0.5) * 2.0 * h)
	p.out = h * 0.25 + floorf(w * 100.0)


## Where its lamps are in the middle, on the right.
func _lamps(parts: Array[Piece], of: Dictionary, car: Dictionary) -> void:
	for k in 2:
		var sum := Vector3.ZERO
		var all := 0.0
		for p in parts:
			if p.part == [HEAD, TAIL][k] and "fog" not in p.name:
				for i in range(0, p.idx.size(), 3):
					var a := p.v[p.idx[i]]
					var one := (p.v[p.idx[i + 1]] - a).cross(p.v[p.idx[i + 2]] - a).length()
					var mid := (a + p.v[p.idx[i + 1]] + p.v[p.idx[i + 2]]) / 3.0
					if mid.x > 0.0 and (k == 0) == (mid.z < 0.0):
						sum += mid * one
						all += one
		car[["lamp", "tail"][k]] = sum / maxf(all, 1e-6)


# ------------------------------------------------------------ light

const RAYS := 40

## How much of the sky each corner sees, the car itself and the road being in the way. What
## nobody ever sees from anywhere goes, even if a door is open.
func _light(parts: Array[Piece]) -> void:
	var all := PackedVector3Array()
	var shut := PackedVector3Array()
	for p in parts:
		if p.part == GLASS:
			continue
		if "mirror" in p.name or p.name.begins_with("siren"): # they would leave stains
			continue
		for i in p.idx:
			shut.append(p.v[i])
			if p.door == 0:
				all.append(p.v[i])
	var closed := TriangleMesh.new()
	closed.create_from_faces(shut)
	var open := TriangleMesh.new()
	open.create_from_faces(all)
	var ways := PackedVector3Array()
	for k in RAYS:
		var y := 1.0 - (k + 0.5) / RAYS
		var r := sqrt(1.0 - y * y)
		ways.append(Vector3(cos(k * 2.39996) * r, y, sin(k * 2.39996) * r))
	for p in parts:
		var coat := _outer(p)
		p.lit.resize(p.v.size())
		var hidden := PackedByteArray()
		hidden.resize(p.v.size())
		if p.part == GLASS:
			p.lit.fill(1.0)
			continue
		for i in p.v.size():
			var out := p.n[i].normalized()
			if out == Vector3.ZERO:
				out = Vector3.UP
			var side := out.cross(Vector3.UP if absf(out.y) < 0.9 else Vector3.RIGHT).normalized()
			var b := Basis(side, out, side.cross(out))
			var from := p.v[i] + out * (0.035 if coat else 0.004) # not what the gap beside a door does
			var into := open if _stuff(p) == "boot" else closed # somebody looks in there only when it is open
			var sky := 0.0
			var whole := 0.0
			var seen := false
			for w in ways:
				var way := b * w
				var to := from + way * 3.0
				if way.y < 0.0:
					to = from + way * minf(3.0, maxf(from.y, 0.0) / -way.y)
				whole += w.y
				if into.intersect_segment(from, to).is_empty():
					sky += w.y * (1.0 if way.y >= 0.0 else 0.45)
					seen = true
				elif not seen and p.door == 0 and open.intersect_segment(from, to).is_empty():
					seen = true
			p.lit[i] = lerpf(0.6 if coat else 0.28, 1.0, clampf(sky / (whole * 0.72), 0.0, 1.0))
			hidden[i] = int(not seen)
			if p.door > 5 and not coat and _stuff(p) in ["boot", "card", "liner"]:
				p.lit[i] = 0.8
		if p.door == 0 and p.part != WHEEL:
			var left := PackedInt32Array()
			for i in range(0, p.idx.size(), 3):
				if not (hidden[p.idx[i]] and hidden[p.idx[i + 1]] and hidden[p.idx[i + 2]]):
					left.append_array(p.idx.slice(i, i + 3))
			p.idx = left


# ------------------------------------------------------------ one mesh

## The whole car as the two surfaces of a mesh. With `plain_wheels` its wheels have few corners.
func _together(parts: Array[Piece], car: Dictionary, plain_wheels := -1) -> Array:
	var o := _Out.new()
	var g := _Out.new()
	for p in parts:
		_put(g if p.part == GLASS else o, p)
	if plain_wheels >= 0:
		_plain_wheels(o, car, plain_wheels)
	(car.many as Array).append((o.idx.size() + g.idx.size()) / 3)
	return [o.arrays(), g.arrays()]


## Wheels with few corners, and on them what they look like from the side.
func _plain_wheels(o: _Out, car: Dictionary, m: int) -> void:
	for k in 4:
		var axle: AABB = car.axles[k]
		var s := -1.0 if k % 2 == 0 else 1.0
		var hub := axle.get_center()
		var out := maxf(absf(axle.position.x), absf(axle.end.x))
		var into := minf(absf(axle.position.x), absf(axle.end.x))
		into = maxf(into, out - 0.26)
		var from := o.v.size()
		for ring in 3: # the face, and the tread from outside to inside
			for i in 12:
				var a := i * TAU / 12.0
				var round_ := Vector3(0, sin(a), cos(a))
				o.v.append(Vector3(s * (out if ring < 2 else into), hub.y, hub.z) + round_ * car.wheel)
				o.n.append(Vector3(s, 0, 0) if ring == 0 else round_)
				o.c.append(Color.WHITE if ring == 0 else Color(0.03, 0.03, 0.032))
				o.uv.append(Vector2(WHEEL, axle.get_center().x * s))
				o.uv2.append(Vector2(hub.z, hub.y))
				var uv := _on_picture(o.v[-1] * Vector3(-1, 1, 1) if s > 0.0 else o.v[-1], 0, car, m)
				o.at.append_array(PackedFloat32Array([uv.x, uv.y, -1.0 if ring == 0 else 0.0]))
		for i in range(1, 11):
			_tri(o, from, from + i, from + i + 1, Vector3(s, 0, 0))
		for i in 12:
			var j := (i + 1) % 12
			var up := o.n[from + 12 + i]
			_tri(o, from + 12 + i, from + 12 + j, from + 24 + i, up)
			_tri(o, from + 24 + i, from + 12 + j, from + 24 + j, up)
			if i > 0 and i < 11: # the side toward the middle, seen under the car
				_tri(o, from + 24, from + 24 + i, from + 25 + i, Vector3(-s, 0, 0))


class _Out:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var at := PackedFloat32Array()
	var idx := PackedInt32Array()

	func arrays() -> Array:
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = v
		a[Mesh.ARRAY_NORMAL] = n
		a[Mesh.ARRAY_COLOR] = c
		a[Mesh.ARRAY_TEX_UV] = uv
		a[Mesh.ARRAY_TEX_UV2] = uv2
		a[Mesh.ARRAY_CUSTOM0] = at
		a[Mesh.ARRAY_INDEX] = idx
		return a


func _put(o: _Out, p: Piece) -> void:
	var known := {}
	for i in range(0, p.idx.size(), 3):
		var flat := (p.v[p.idx[i + 2]] - p.v[p.idx[i]]).cross(p.v[p.idx[i + 1]] - p.v[p.idx[i]]).normalized()
		for k in 3:
			var j := p.idx[i + k]
			if not known.has(j):
				known[j] = o.v.size()
				o.v.append(p.v[j])
				o.n.append(p.n[j].normalized() if p.n[j].length() > 0.1 else flat)
				if p.part == GLASS:
					o.c.append(Color.WHITE)
					o.uv.append(p.uv[j])
					o.uv2.append(Vector2(p.pane, p.out))
					o.at.append_array(PackedFloat32Array([p.door, p.hinge.x, p.hinge.y]))
				else:
					o.c.append(Color(p.col.r * p.lit[j], p.col.g * p.lit[j], p.col.b * p.lit[j]))
					o.uv.append(Vector2(p.part, p.out if p.part == WHEEL else float(p.door)))
					o.uv2.append(p.hinge)
					o.at.append_array(PackedFloat32Array([p.uv[j].x, p.uv[j].y, p.slot + 1.0 + p.gloss * 0.5] if p.slot >= 0 else [p.gloss, p.metal, 0.0]))
			o.idx.append(known[j])


# ------------------------------------------------------------ from afar

const CUTS := 80

## How the car goes round at so many places along its length, on the right side: where the
## side begins, where it is widest, its shoulder, the edge of the roof, and the middle on top.
func _contours(parts: Array[Piece], car: Dictionary) -> void:
	var all := PackedVector3Array()
	for p in parts:
		if "|" in p.name or p.pane == Maker.LENS or p.part not in [PAINT, LIVERY, GLASS, HEAD, TAIL] and _stuff(p) not in ["canvas", "cloth", "black", "trim", "chrome", "steel", "house", "dark"]:
			continue
		if car.open and p.part == GLASS:
			continue
		for i in p.idx:
			all.append(p.v[i])
	var faces := TriangleMesh.new()
	faces.create_from_faces(all)
	var low: float = minf(car.sill, 0.5)
	car.low = low
	var lines: Array[PackedVector2Array] = []
	for k in CUTS + 1:
		var z := lerpf(-car.long, car.long, k / float(CUTS))
		z = clampf(z, -car.long + 0.03, car.long - 0.03)
		var those := PackedVector2Array()
		var top := 0.0
		for j in 44:
			var y := lerpf(low, car.high + 0.05, j / 43.0)
			var hit := faces.intersect_segment(Vector3(2.0, y, z), Vector3(0.0, y, z))
			if not hit.is_empty():
				those.append(Vector2(hit.position.x, y))
		for i in 14:
			var x: float = 0.02 + i / 13.0 * (car.wide - 0.03)
			var hit := faces.intersect_segment(Vector3(x, 3.4, z), Vector3(x, low, z))
			if not hit.is_empty():
				those.append(Vector2(x, hit.position.y))
				if i == 0:
					top = hit.position.y
		if those.is_empty():
			lines.append(lines[-1] if not lines.is_empty() else PackedVector2Array([Vector2(0.5, low), Vector2(0.5, 0.5), Vector2(0.5, 0.6), Vector2(0.5, 0.6), Vector2(0, 0.6)]))
			continue
		var line := PackedVector2Array([Vector2(0, 9)])
		for d: Vector2 in [Vector2(1.0, 0.0), Vector2.from_angle(0.25), Vector2.from_angle(1.05)]:
			var best := those[0]
			for q in those:
				if q.dot(d) > best.dot(d):
					best = q
			line.append(best)
		line[0] = Vector2(line[1].x * 0.97, low) # past the wheels as well: the picture shows them
		line.append(Vector2(0, maxf(top, low + 0.05)))
		lines.append(line)
	car.lines = lines


## The whole car as a hull with so few cuts through it as possible, and pictures of the car on
## it. `fine` has lamps and round wheels.
func _hull(parts: Array[Piece], car: Dictionary, m: int, cuts: int, fine: bool) -> Array:
	var lines: Array[PackedVector2Array] = car.lines
	var at := PackedInt32Array([0, CUTS])
	while at.size() < cuts:
		var worst := -1
		var off := 0.0
		for i in at.size() - 1:
			for k in range(at[i] + 1, at[i + 1]):
				var e := 0.0
				for j in 5:
					e += lines[k][j].distance_to(lines[at[i]][j].lerp(lines[at[i + 1]][j], (k - at[i]) / float(at[i + 1] - at[i])))
				if e > off:
					off = e
					worst = k
		if worst < 0:
			break
		at.append(worst)
		at.sort()
	var o := _Out.new()
	var use := PackedInt32Array([0, 1, 2, 3, 4]) if fine else PackedInt32Array([0, 2, 3, 4])
	var ring := func(k: int) -> PackedVector3Array:
		var z: float = lerpf(-car.long, car.long, k / float(CUTS))
		var out := PackedVector3Array()
		for j in use:
			out.append(Vector3(lines[k][j].x, lines[k][j].y, z))
		for j in range(use.size() - 2, -1, -1):
			out.append(Vector3(-lines[k][use[j]].x, lines[k][use[j]].y, z))
		return out
	var rings: Array[PackedVector3Array] = []
	for k in at:
		rings.append(ring.call(k))
	var n := rings[0].size()
	for j in n - 1: # a strip along the car at a time, smooth along it and with an edge beside it
		var flat := PackedVector3Array()
		for i in rings.size() - 1:
			var across := rings[i][j + 1] - rings[i][j] + rings[i + 1][j + 1] - rings[i + 1][j]
			var along := rings[i + 1][j] - rings[i][j] + rings[i + 1][j + 1] - rings[i][j + 1]
			flat.append(across.cross(along).normalized())
		for i in rings.size() - 1:
			var q := PackedVector3Array([rings[i][j], rings[i + 1][j], rings[i + 1][j + 1], rings[i][j + 1]])
			if (q[2] - q[0]).cross(q[3] - q[1]).length() < 1e-4:
				continue
			var before := (flat[maxi(i - 1, 0)] + flat[i]).normalized() if flat[maxi(i - 1, 0)].dot(flat[i]) > 0.8 else flat[i]
			var after := (flat[mini(i + 1, flat.size() - 1)] + flat[i]).normalized() if flat[mini(i + 1, flat.size() - 1)].dot(flat[i]) > 0.8 else flat[i]
			_quad(o, q, PackedVector3Array([before, after, after, before]), _view(flat[i]), car, m)
	for end in 2:
		var r := rings[-end]
		var out := Vector3(0, 0, -1.0 if end == 0 else 1.0)
		for j in range(0, n / 2):
			if j + 1 >= n - 2 - j:
				_quad(o, PackedVector3Array([r[j], r[j + 1], r[n - 1 - j], r[n - 1 - j]]), PackedVector3Array([out, out, out, out]), 2 + end, car, m)
				break
			_quad(o, PackedVector3Array([r[j], r[j + 1], r[n - 2 - j], r[n - 1 - j]]), PackedVector3Array([out, out, out, out]), 2 + end, car, m)
	var dark := Color(0.02, 0.02, 0.022)
	if fine: # from below, for one that lies on its roof
		var q := PackedVector3Array([rings[0][0], rings[-1][0], rings[-1][n - 1], rings[0][n - 1]])
		_flat(o, q, Vector3.DOWN, FIXED, dark)
	for k in 4:
		var axle: AABB = car.axles[k]
		var s := -1.0 if k % 2 == 0 else 1.0
		var hub := axle.get_center()
		hub.x = s * minf(maxf(absf(axle.position.x), absf(axle.end.x)), car.wide - 0.02)
		var many := 8 if fine else 5
		var turn := TAU / 8.0 if fine else PI / 4.0
		var rim := PackedVector3Array()
		for i in many:
			var a := i * turn + (PI / 8.0 if fine else PI)
			rim.append(hub + Vector3(0, sin(a), cos(a)) * car.wheel)
		var from := o.v.size()
		for p in rim:
			_corner(o, p, Vector3(s, 0, 0), 0, car, m)
		for i in range(1, many - 1):
			_tri(o, from, from + i, from + i + 1, Vector3(s, 0, 0))
		for i in many if fine else many - 1:
			var a := rim[i]
			var b := rim[(i + 1) % many]
			if fine and (a.y + b.y) * 0.5 > hub.y + 0.1:
				continue
			var in_ := Vector3(-s * 0.2, 0, 0)
			_flat(o, PackedVector3Array([a, b, b + in_, a + in_]), ((a + b) * 0.5 - hub).normalized(), FIXED, dark)
		if fine: # the side toward the middle, seen under the car
			for i in range(1, many - 1):
				var q := o.v.size()
				_flat(o, PackedVector3Array([rim[0], rim[i], rim[i + 1], rim[i + 1]]), Vector3(-s, 0, 0), FIXED, dark)
				for c in range(q, q + 4):
					o.v[c].x -= s * 0.2
	if fine:
		_lights(o, parts, car, m)
	return [o.arrays()]


## 0 from the side, 1 from above, 2 from the front, 3 from behind.
func _view(n: Vector3) -> int:
	if absf(n.x) * 1.1 >= n.y and absf(n.x) >= absf(n.z) * 0.8:
		return 0
	return 1 if n.y >= absf(n.z) * 0.7 else (2 if n.z < 0.0 else 3)


## Where a view of the car is in its cell: from which pixel on, how many of them, and
## how large the car is there in metres.
func _frame(car: Dictionary, view: int) -> Array:
	var long: float = car.long * 2.0
	var wide: float = car.wide * 2.0
	var high: float = car.high + 0.06
	var s := minf(minf(248.0 / long, 90.0 / high), 90.0 / wide)
	var t := minf(120.0 / wide, 58.0 / high)
	return [[Vector2(4, 3), Vector2(long * s, high * s)], [Vector2(4, 99), Vector2(long * s, wide * s)],
			[Vector2(4, 195), Vector2(wide * t, high * t)], [Vector2(132, 195), Vector2(wide * t, high * t)]][view]


func _on_picture(p: Vector3, view: int, car: Dictionary, m: int) -> Vector2:
	var f := _frame(car, view)
	var share: Vector2
	match view:
		0: share = Vector2(p.z / car.long * 0.5 + 0.5, 1.0 - p.y / (car.high + 0.06))
		1: share = Vector2(p.z / car.long * 0.5 + 0.5, 0.5 - p.x / car.wide * 0.5)
		2: share = Vector2(0.5 - p.x / car.wide * 0.5, 1.0 - p.y / (car.high + 0.06))
		3: share = Vector2(0.5 + p.x / car.wide * 0.5, 1.0 - p.y / (car.high + 0.06))
	var px: Vector2 = (f[0] as Vector2) + share.clamp(Vector2(0.004, 0.004), Vector2(0.996, 0.996)) * (f[1] as Vector2) + Vector2(m % CELLS.x, m / CELLS.x) * CELL
	return px / Vector2(CELLS * CELL)


func _corner(o: _Out, p: Vector3, n: Vector3, view: int, car: Dictionary, m: int) -> void:
	var uv := _on_picture(p, view, car, m)
	o.v.append(p)
	o.n.append(n)
	o.c.append(Color.WHITE)
	o.uv.append(Vector2(PICTURE, 0))
	o.uv2.append(Vector2.ZERO)
	o.at.append_array(PackedFloat32Array([uv.x, uv.y, 0.0]))


## Turned so that its front is on that side.
func _tri(o: _Out, a: int, b: int, c: int, out: Vector3) -> void:
	var is_out := (o.v[b] - o.v[a]).cross(o.v[c] - o.v[a]).dot(out) < 0.0 # clockwise is the front
	o.idx.append_array(PackedInt32Array([a, b, c] if is_out else [a, c, b]))


func _quad(o: _Out, q: PackedVector3Array, n: PackedVector3Array, view: int, car: Dictionary, m: int) -> void:
	var from := o.v.size()
	for i in 4:
		_corner(o, q[i], n[i], view, car, m)
	var out := (n[0] + n[1] + n[2] + n[3])
	for t: Array in [[0, 1, 2], [0, 2, 3]]:
		if (q[t[1]] - q[t[0]]).cross(q[t[2]] - q[t[0]]).length() > 1e-5:
			_tri(o, from + t[0], from + t[1], from + t[2], out)


func _flat(o: _Out, q: PackedVector3Array, n: Vector3, part: int, col: Color) -> void:
	var from := o.v.size()
	for i in 4:
		o.v.append(q[i])
		o.n.append(n)
		o.c.append(col)
		o.uv.append(Vector2(part, 0))
		o.uv2.append(Vector2.ZERO)
		o.at.append_array(PackedFloat32Array([0, 0, 0]))
	_tri(o, from, from + 1, from + 2, n)
	_tri(o, from, from + 2, from + 3, n)


## Its lamps, which one sees from far off at night.
func _lights(o: _Out, parts: Array[Piece], car: Dictionary, m: int) -> void:
	var hull := TriangleMesh.new()
	var all := PackedVector3Array()
	for i in o.idx:
		all.append(o.v[i])
	hull.create_from_faces(all)
	var ahead := INF
	for p in parts:
		if p.part in [SIREN_L, SIREN_R]:
			ahead = minf(ahead, p.box.position.z)
	for part: int in [HEAD, TAIL, SIREN_L, SIREN_R]:
		var box := AABB()
		var tint := Vector3.ZERO
		var those := PackedVector3Array()
		for p in parts:
			if p.part != part:
				continue
			for i in range(0, p.idx.size(), 3):
				var mid := (p.v[p.idx[i]] + p.v[p.idx[i + 1]] + p.v[p.idx[i + 2]]) / 3.0
				if part in [HEAD, TAIL] and (mid.x < 0.0 or absf(mid.z) < car.long * 0.55 or part == HEAD and (absf(mid.y - car.lamp.y) > 0.11 or absf(mid.x - car.lamp.x) > 0.25)):
					continue
				if part == TAIL and (absf(mid.y - car.tail.y) > 0.2 or absf(mid.x - car.tail.x) > 0.25):
					continue
				if part in [SIREN_L, SIREN_R] and mid.z > ahead + 0.45:
					continue
				if box == AABB():
					box = AABB(mid, Vector3.ZERO)
				for k in 3:
					box = box.expand(p.v[p.idx[i + k]])
					those.append(p.v[p.idx[i + k]])
				tint += Vector3(p.col.r, p.col.g, p.col.b)
		if box == AABB():
			continue
		if part in [HEAD, TAIL]:
			# lying on the hull, with the picture of the lamp on it for the day
			var out := Vector3(0, 0, -1.0 if part == HEAD else 1.0)
			var last := box.get_center().z
			var grid := PackedVector3Array()
			for i in 4:
				for k in 2:
					var q := Vector3(lerpf(box.position.x, box.end.x, i / 3.0), lerpf(box.position.y, box.end.y, k), 0)
					var hit := hull.intersect_segment(q + out * 4.0, q)
					last = hit.position.z if not hit.is_empty() else last
					grid.append(Vector3(q.x, q.y, last + out.z * 0.02))
			for s: float in [-1.0, 1.0]:
				for i in 3:
					var from := o.v.size()
					for p: Vector3 in [grid[i * 2], grid[i * 2 + 1], grid[i * 2 + 3], grid[i * 2 + 2]]:
						var q := Vector3(p.x * s, p.y, p.z)
						var uv := _on_picture(q, 2 if part == HEAD else 3, car, m)
						o.v.append(q)
						o.n.append(out)
						o.c.append(Color.WHITE)
						o.uv.append(Vector2(part, 0))
						o.uv2.append(Vector2.ZERO)
						o.at.append_array(PackedFloat32Array([uv.x, uv.y, -1.0]))
					_tri(o, from, from + 1, from + 2, out)
					_tri(o, from, from + 2, from + 3, out)
		else:
			tint *= 0.35 / maxf(maxf(tint.x, tint.y), maxf(tint.z, 0.001))
			var c := Color(tint.x, tint.y, tint.z)
			if box.size.y > 0.16:
				box = AABB(Vector3(box.position.x, box.get_center().y - 0.07, box.position.z), Vector3(box.size.x, 0.14, box.size.z))
			var a := box.position
			var b := box.end
			_flat(o, PackedVector3Array([Vector3(a.x, a.y, a.z), Vector3(b.x, a.y, a.z), Vector3(b.x, b.y, a.z), Vector3(a.x, b.y, a.z)]), Vector3.FORWARD, part, c)
			_flat(o, PackedVector3Array([Vector3(a.x, a.y, b.z), Vector3(b.x, a.y, b.z), Vector3(b.x, b.y, b.z), Vector3(a.x, b.y, b.z)]), Vector3.BACK, part, c)
			_flat(o, PackedVector3Array([Vector3(a.x, b.y, a.z), Vector3(b.x, b.y, a.z), Vector3(b.x, b.y, b.z), Vector3(a.x, b.y, b.z)]), Vector3.UP, part, c)
			var x := a.x if part == SIREN_L else b.x
			_flat(o, PackedVector3Array([Vector3(x, a.y, a.z), Vector3(x, a.y, b.z), Vector3(x, b.y, b.z), Vector3(x, b.y, a.z)]), Vector3.LEFT if part == SIREN_L else Vector3.RIGHT, part, c)


const EYE := """
shader_type spatial;
render_mode unshaded, cull_disabled;
uniform sampler2DArray sheets : source_color, repeat_disable, filter_linear_mipmap;
uniform bool mask = false;
varying flat int part;
varying vec3 at;
void vertex() {
	part = int(UV.x + 0.5);
	at = CUSTOM0.xyz;
}
void fragment() {
	vec3 col = COLOR.rgb;
	if (at.z > 0.5) {
		col *= texture(sheets, vec3(at.xy, floor(at.z) - 1.0)).rgb;
	}
	ALBEDO = mask ? vec3(part == 1 ? dot(col, vec3(1.0 / 3.0)) : 0.0) : part == 1 ? vec3(0.0) : col;
}
"""

const PANE := """
shader_type spatial;
render_mode unshaded, cull_disabled;
uniform bool mask = false;
varying float high;
void vertex() {
	high = VERTEX.y;
}
void fragment() {
	ALBEDO = mask ? vec3(0.0) : mix(vec3(0.02, 0.026, 0.03), vec3(0.07, 0.085, 0.095), fract(high));
}
"""

## Every car from the side, from above, from the front and from behind: in the fourth channel how
## much paint there is, and in the others what has a colour of its own. So the two may be mixed.
func _pictures(out: Dictionary, signs: Image) -> void:
	var sheets := Texture2DArray.new()
	var copy: Image = signs.duplicate()
	copy.generate_mipmaps()
	var those: Array[Image] = [copy]
	sheets.create_from_images(those)
	var eyes: Array[ShaderMaterial] = []
	for code: String in [EYE, PANE]:
		var mat := ShaderMaterial.new()
		mat.shader = Shader.new()
		mat.shader.code = code
		eyes.append(mat)
	eyes[0].set_shader_parameter("sheets", sheets)
	var port := SubViewport.new()
	port.transparent_bg = true
	port.own_world_3d = true
	port.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(port)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.near = 0.05
	cam.far = 20.0
	port.add_child(cam)
	var all := Image.create_empty(CELLS.x * CELL, CELLS.y * CELL, false, Image.FORMAT_RGBA8)
	for m: int in out.cars.size():
		var car: Dictionary = out.cars[m]
		var mesh := ArrayMesh.new()
		for s in car.near.size():
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, car.near[s], [], {}, Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
			mesh.surface_set_material(s, eyes[s])
		var node := MeshInstance3D.new()
		node.mesh = mesh
		port.add_child(node)
		for view in 4:
			var f := _frame(car, view)
			var px := Vector2i((f[1] as Vector2).ceil())
			port.size = px * 4
			var high: float = car.high + 0.06
			cam.size = [high, car.wide * 2.0, high, high][view]
			match view:
				0: cam.look_at_from_position(Vector3(-8, high * 0.5, 0), Vector3(0, high * 0.5, 0))
				1: cam.look_at_from_position(Vector3(0, 9, 0), Vector3.ZERO, Vector3.RIGHT)
				2: cam.look_at_from_position(Vector3(0, high * 0.5, -9), Vector3(0, high * 0.5, 0))
				3: cam.look_at_from_position(Vector3(0, high * 0.5, 9), Vector3(0, high * 0.5, 0))
			var seen: Array[Image] = []
			for mask: bool in [false, true]:
				for mat in eyes:
					mat.set_shader_parameter("mask", mask)
				for again in 3:
					await process_frame
				RenderingServer.force_draw()
				var img := port.get_texture().get_image()
				img.convert(Image.FORMAT_RGBA8)
				seen.append(img)
			for img in seen:
				_spread(img)
				img.shrink_x2()
				img.shrink_x2()
			var at := Vector2i(f[0]) + Vector2i(m % CELLS.x, m / CELLS.x) * CELL
			for y in range(-3, px.y + 3):
				for x in range(-3, px.x + 3):
					var q := Vector2i(clampi(x, 0, px.x - 1), clampi(y, 0, px.y - 1))
					var c := seen[0].get_pixelv(q)
					var spot := at + Vector2i(x, y)
					if spot.x >= 0 and spot.y >= 0 and spot.x < all.get_width() and spot.y < all.get_height():
						all.set_pixelv(spot, Color(c.r, c.g, c.b, seen[1].get_pixelv(q).srgb_to_linear().r))
		node.queue_free()
	if OS.get_environment("DIR") != "":
		all.save_png(OS.get_environment("DIR").path_join("afar.png"))
	out.afar_size = all.get_size()
	all.generate_mipmaps()
	all.compress_from_channels(Image.COMPRESS_S3TC, Image.USED_CHANNELS_RGBA)
	out.afar = all.get_data()


## Where there is nothing of the car the colour next to it goes on, so that no edge shows.
func _spread(img: Image) -> void:
	var w := img.get_width()
	var h := img.get_height()
	for y in h:
		var last := -1
		for x in w:
			if img.get_pixel(x, y).a > 0.9:
				if last < x - 1:
					var a := img.get_pixel(last, y) if last >= 0 else img.get_pixel(x, y)
					var b := img.get_pixel(x, y)
					for q in range(last + 1, x):
						img.set_pixel(q, y, a if last >= 0 and q - last < x - q else b)
				last = x
		if last >= 0:
			var c := img.get_pixel(last, y)
			for q in range(last + 1, w):
				img.set_pixel(q, y, c)
	for x in w: # and rows with nothing at all take that of the next
		var last := -1
		for y in h:
			if img.get_pixel(x, y).a > 0.9:
				for q in range(last + 1, y):
					if last < 0 or q - last > y - q:
						img.set_pixel(x, q, img.get_pixel(x, y))
					else:
						img.set_pixel(x, q, img.get_pixel(x, last))
				last = y
		if last >= 0:
			for q in range(last + 1, h):
				img.set_pixel(x, q, img.get_pixel(x, last))


# ------------------------------------------------------------ what the game has to know

## One entry for shared/sim/car_shapes.gd.
func _shape(car: Dictionary, m: int) -> String:
	var v3 := func(q: Vector3) -> String: return "Vector3(%.3f, %.3f, %.3f)" % [q.x, q.y, q.z]
	var lines: Array[PackedVector2Array] = car.lines
	var top := PackedStringArray()
	var body := PackedStringArray()
	for k in range(0, CUTS + 1, 2):
		var high := 0.0
		for q in lines[k]:
			high = maxf(high, q.y)
		top.append("%.2f" % high)
		var low := minf(lines[k][2].y, high)
		for q: PackedVector3Array in car.panes: # the body ends where the glass begins
			if not q.is_empty():
				var z := lerpf(-car.long, car.long, k / float(CUTS))
				var from := minf(minf(q[0].z, q[1].z), minf(q[2].z, q[3].z))
				var to := maxf(maxf(q[0].z, q[1].z), maxf(q[2].z, q[3].z))
				if z > from - 0.16 and z < to + 0.08:
					low = minf(low, lerpf(q[0].y, q[1].y, clampf((z - q[0].z) / (q[1].z - q[0].z), 0.0, 1.0)) if absf(q[1].z - q[0].z) > 0.1 else q[0].y)
		body.append("%.2f" % low)
	var panes := PackedStringArray()
	for q: PackedVector3Array in car.panes:
		var corners := PackedStringArray()
		for c in q:
			corners.append(v3.call(c))
		panes.append("[" + ", ".join(corners) + "]")
	var seams := PackedStringArray()
	for z: float in car.seams:
		seams.append("%.3f" % z)
	var seats := PackedStringArray()
	for s: Vector4 in car.seats:
		seats.append("Vector4(%.3f, %.3f, %.3f, %.2f)" % [s.x, s.y, s.z, s.w])
	return "	{ # %s\n" % List.ALL[m].name \
			+ "		size = %s, base = %.3f, track = %.3f, shift = %.3f, wheel = %.3f,\n" % [v3.call(Vector3(car.wide, car.high, car.long)), car.base, car.axles[1].get_center().x, (car.axles[0].get_center().z + car.axles[2].get_center().z) * 0.5, car.wheel] \
			+ "		seams = [%s], sill = %.3f, floor = %.3f,\n" % [", ".join(seams), car.sill, car.floor] \
			+ "		boot = %s, lip = %.3f,\n" % [v3.call(Vector3(car.boot.x, car.boot.y, car.boot.z)), car.boot.w] \
			+ "		seats = [%s], steering = %s,\n" % [", ".join(seats), v3.call(car.steering)] \
			+ "		lamp = %s, tail = %s,\n" % [v3.call(car.lamp), v3.call(car.tail)] \
			+ "		top = [%s],\n" % ", ".join(top) \
			+ "		body = [%s],\n" % ", ".join(body) \
			+ "		panes = [%s],\n	},\n" % ",\n				".join(panes)


# ------------------------------------------------------------ keeping it

func _save(out: Dictionary, signs: Image, shapes: PackedStringArray) -> void:
	for car: Dictionary in out.cars:
		for key: String in car.keys():
			if key not in ["near", "mid", "far", "toy"]:
				car.erase(key)
			else:
				for a: Array in car[key]:
					_round(a)
	var text := "class_name CarShapes\nextends RefCounted\n## What the cars are like, measured by tools/models/cars.gd, which writes this: see CarShape.\n\nconst ALL: Array[Dictionary] = [\n" + "".join(shapes) + "]\n"
	FileAccess.open(SHAPES if OS.get_environment("DIR") == "" else OS.get_environment("DIR").path_join("car_shapes.gd"), FileAccess.WRITE).store_string(text)
	out.size = LAYER
	signs.generate_mipmaps()
	signs.compress_from_channels(Image.COMPRESS_S3TC, Image.USED_CHANNELS_RGBA)
	out.layers = [signs.get_data()]
	var raw := var_to_bytes(out)
	var f := FileAccess.open(OUT if OS.get_environment("DIR") == "" else OS.get_environment("DIR").path_join("cars.bin"), FileAccess.WRITE)
	f.store_32(raw.size())
	f.store_buffer(raw.compress(FileAccess.COMPRESSION_ZSTD))
	print("%.1f MB, %.1f MB in the file" % [raw.size() / 1e6, f.get_length() / 1e6])


## Numbers no longer than one can see: they pack much better.
func _round(a: Array) -> void:
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var c: PackedColorArray = a[Mesh.ARRAY_COLOR]
	var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
	var uv2: PackedVector2Array = a[Mesh.ARRAY_TEX_UV2]
	var at: PackedFloat32Array = a[Mesh.ARRAY_CUSTOM0]
	for i in v.size():
		v[i] = v[i].snappedf(1.0 / 2048.0)
		n[i] = n[i].snappedf(1.0 / 128.0)
		c[i] = Color(snappedf(c[i].r, 1.0 / 128.0), snappedf(c[i].g, 1.0 / 128.0), snappedf(c[i].b, 1.0 / 128.0))
		uv[i] = uv[i].snappedf(1.0 / 1024.0)
		uv2[i] = uv2[i].snappedf(1.0 / 1024.0)
	for i in at.size():
		at[i] = snappedf(at[i], 1.0 / 4096.0)
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_NORMAL] = n
	a[Mesh.ARRAY_COLOR] = c
	a[Mesh.ARRAY_TEX_UV] = uv
	a[Mesh.ARRAY_TEX_UV2] = uv2
	a[Mesh.ARRAY_CUSTOM0] = at
