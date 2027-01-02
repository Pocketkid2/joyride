extends RefCounted
## A closed surface to cut shapes out of. It begins as the skin of a solid that is given by a
## formula: negative inside, positive outside, and about as many metres as one is away from it.
## Every corner lies on that skin, and looks the way the formula says, so that all of it is
## equally smooth however few triangles are left in the end. What is cut is cut through the triangles
## themselves; whatever is taken out gets walls round it. So there is never a hole that
## leads into nothing.

const Shrink := preload("res://tools/models/shrink.gd")
const SAME := 0.00015 ## metres between two corners that are one

var v := PackedVector3Array()
var n := PackedVector3Array()
var idx := PackedInt32Array()
var label := PackedInt32Array() ## of every triangle: what it is made of, see `labels`


## From which side something is seen that is cut out: `a` and `b` say how far to the right
## and how high a place is there, and along `to` nothing changes.
class Sight:
	var a: Vector3
	var b: Vector3
	var to: Vector3
	var off: Vector2

	func _init(p_a: Vector3, p_b: Vector3, p_to: Vector3, p_off := Vector2.ZERO) -> void:
		a = p_a
		b = p_b
		to = p_to.normalized()
		off = p_off

	func of(p: Vector3) -> Vector2:
		return Vector2(p.dot(a) + off.x, p.dot(b) + off.y)


# ------------------------------------------------------------ the skin of a solid

## Sets corners on the skin of `field`, one in every cube of that size it goes through. Only the
## right half is made, for x from 0 on, if it is the same on the left.
static func skin(field: Object, from: Vector3, to: Vector3, step: float, half := true) -> RefCounted:
	var out := (load("res://tools/models/sculpt.gd") as GDScript).new() as RefCounted
	if half:
		from.x = -step * 0.5
	var many := Vector3i(((to - from) / step).ceil()) + Vector3i.ONE
	var rough := 4
	# First in large steps: most cubes are far from the skin.
	var coarse := Vector3i((Vector3(many) / rough).ceil()) + Vector3i.ONE
	var far := PackedVector3Array()
	for i in coarse.x:
		for j in coarse.y:
			for k in coarse.z:
				far.append(from + Vector3(i, j, k) * step * rough)
	var far_d := values(field, far)
	var d := PackedFloat32Array()
	d.resize(many.x * many.y * many.z)
	d.fill(9.0)
	var asks := PackedVector3Array()
	var asked := PackedInt32Array()
	var wide := step * rough * 1.9
	for i in many.x:
		for j in many.y:
			for k in many.z:
				var c := Vector3i(mini((i + rough / 2) / rough, coarse.x - 1), mini((j + rough / 2) / rough, coarse.y - 1), mini((k + rough / 2) / rough, coarse.z - 1))
				var there := far_d[(c.x * coarse.y + c.y) * coarse.z + c.z]
				var at := (i * many.y + j) * many.z + k
				if absf(there) > wide:
					d[at] = there
				else:
					asks.append(from + Vector3(i, j, k) * step)
					asked.append(at)
	var got := values(field, asks)
	for q in asked.size():
		d[asked[q]] = got[q]
	# A corner for every cube with both signs, in the middle of where its edges are cut.
	var number := {}
	var sy := many.z
	var sx := many.y * many.z
	var steps := PackedInt32Array([0, 1, sy, sy + 1, sx, sx + 1, sx + sy, sx + sy + 1])
	var ends := PackedInt32Array([0, 1, 2, 3, 4, 5, 6, 7, 0, 2, 1, 3, 4, 6, 5, 7, 0, 4, 1, 5, 2, 6, 3, 7])
	for i in many.x - 1:
		for j in many.y - 1:
			for k in many.z - 1:
				var at := i * sx + j * sy + k
				var inside := 0
				for c in 8:
					if d[at + steps[c]] < 0.0:
						inside += 1
				if inside == 0 or inside == 8:
					continue
				var sum := Vector3.ZERO
				var cuts := 0
				for e in range(0, 24, 2):
					var da := d[at + steps[ends[e]]]
					var db := d[at + steps[ends[e + 1]]]
					if (da < 0.0) != (db < 0.0):
						var s := da / (da - db)
						var ca := ends[e]
						var cb := ends[e + 1]
						sum += Vector3(ca >> 2 & 1, ca >> 1 & 1, ca & 1).lerp(Vector3(cb >> 2 & 1, cb >> 1 & 1, cb & 1), s)
						cuts += 1
				number[at] = out.v.size()
				var p := from + (Vector3(i, j, k) + sum / cuts) * step
				if half and i == 0:
					p.x = 0.0
				out.v.append(p)
	# And four of them round every edge that is cut.
	for i in range(0 if not half else 1, many.x - 1):
		for j in range(0, many.y - 1):
			for k in range(0, many.z - 1):
				var at := i * sx + j * sy + k
				var in_ := d[at] < 0.0
				if i < many.x - 1 and j > 0 and k > 0 and in_ != (d[at + sx] < 0.0):
					out._four(number, at - sy - 1, at - 1, at, at - sy, in_)
				if i > 0 and k > 0 and in_ != (d[at + sy] < 0.0):
					out._four(number, at - sx - 1, at - sx, at, at - 1, in_)
				if i > 0 and j > 0 and in_ != (d[at + 1] < 0.0):
					out._four(number, at - sx - sy, at - sy, at, at - sx, in_)
	out.settle(field, half)
	for t in out.label.size(): # the front of a triangle goes round clockwise
		var a: int = out.idx[t * 3]
		var b: int = out.idx[t * 3 + 1]
		var c: int = out.idx[t * 3 + 2]
		if (out.v[b] - out.v[a]).cross(out.v[c] - out.v[a]).dot(out.n[a] + out.n[b] + out.n[c]) > 0.0:
			out.idx[t * 3 + 1] = c
			out.idx[t * 3 + 2] = b
	return out


func _four(number: Dictionary, a: int, b: int, c: int, e: int, in_: bool) -> void:
	if not (number.has(a) and number.has(b) and number.has(c) and number.has(e)):
		return
	var q := PackedInt32Array([number[a], number[b], number[c], number[e]])
	if not in_:
		q = PackedInt32Array([q[3], q[2], q[1], q[0]])
	# along the shorter of its two diagonals
	if v[q[0]].distance_squared_to(v[q[2]]) <= v[q[1]].distance_squared_to(v[q[3]]):
		idx.append_array(PackedInt32Array([q[0], q[1], q[2], q[0], q[2], q[3]]))
	else:
		idx.append_array(PackedInt32Array([q[1], q[2], q[3], q[1], q[3], q[0]]))
	label.append_array(PackedInt32Array([0, 0]))


## What the formula says in many places, with all hands at it.
static func values(field: Object, at: PackedVector3Array) -> PackedFloat32Array:
	var parts := ceili(at.size() / 2000.0)
	var got: Array = []
	got.resize(parts)
	var job := func(k: int) -> void:
		var out := PackedFloat32Array()
		for p in at.slice(k * 2000, (k + 1) * 2000):
			out.append(field.at(p))
		got[k] = out
	if parts > 0:
		WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(job, parts, -1, true))
	var all := PackedFloat32Array()
	for a: PackedFloat32Array in got:
		all.append_array(a)
	return all


static func slope(field: Object, p: Vector3, e := 0.004) -> Vector3:
	return Vector3(field.at(p + Vector3(e, 0, 0)) - field.at(p - Vector3(e, 0, 0)),
			field.at(p + Vector3(0, e, 0)) - field.at(p - Vector3(0, e, 0)),
			field.at(p + Vector3(0, 0, e)) - field.at(p - Vector3(0, 0, e))) / (2.0 * e)


## Moves corners onto the skin, each straight toward it or along `to`, and turns them the way it
## faces there.
func settle(field: Object, half := true, which := PackedInt32Array(), to := Vector3.ZERO) -> void:
	if which.is_empty():
		for i in v.size():
			which.append(i)
	n.resize(v.size())
	var each := 300
	var parts := ceili(which.size() / float(each))
	var got: Array = []
	got.resize(parts)
	var job := func(k: int) -> void:
		var out := PackedVector3Array()
		for i in which.slice(k * each, (k + 1) * each):
			var p := v[i]
			var middle := half and p.x == 0.0
			var g := Vector3.ZERO
			for again in 6:
				var d: float = field.at(p)
				if absf(d) < 0.00002 and again > 0:
					break
				g = slope(field, p)
				if middle:
					g.x = 0.0
				if to != Vector3.ZERO and absf(g.dot(to)) > 0.3 * g.length():
					var go := to if not middle else Vector3(0, to.y, to.z)
					p -= go * clampf(d / g.dot(go), -0.03, 0.03)
				else:
					p -= g * clampf(d / maxf(g.length_squared(), 0.05), -0.03, 0.03)
				if half:
					p.x = maxf(p.x, 0.0) if not middle else 0.0
			g = slope(field, p)
			if middle:
				g.x = 0.0
			out.append(p)
			out.append(g.normalized())
		got[k] = out
	if parts > 0:
		WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(job, parts, -1, true))
	var q := 0
	for a: PackedVector3Array in got:
		for i in range(0, a.size(), 2):
			v[which[q]] = a[i]
			n[which[q]] = a[i + 1]
			q += 1


# ------------------------------------------------------------ cutting

var _near := {} ## corners by where they are, in steps of SAME


func _corner(p: Vector3, like: Vector3, old: PackedInt32Array) -> int:
	for i in old:
		if v[i].distance_squared_to(p) < SAME * SAME:
			return i
	var c := Vector3i((p / SAME).round())
	for dx in range(-1, 2):
		for dy in range(-1, 2):
			for dz in range(-1, 2):
				var key := c + Vector3i(dx, dy, dz)
				if _near.has(key) and v[_near[key]].distance_squared_to(p) < SAME * SAME * 2.0:
					return _near[key]
	_near[c] = v.size()
	v.append(p)
	n.append(like)
	return v.size() - 1


## Cuts along the rim of `shape`, as seen from there. What lies within it and is `of` gets the label
## that `to` makes out of the one it has. Gives the corners that are new.
func cut(shape: PackedVector2Array, sight: Sight, of: Callable, to: Callable, field: Object = null, within := AABB(Vector3(-9, -9, -9), Vector3(18, 18, 18)), least := 0.05) -> void:
	if shape.size() < 3:
		return
	_near.clear()
	var box := Rect2(shape[0], Vector2.ZERO)
	for q in shape:
		box = box.expand(q)
	var old := v.size()
	var count := label.size()
	var gone := PackedByteArray()
	gone.resize(count)
	var line: Array[PackedInt32Array] = []
	for t in count:
		line.append(PackedInt32Array([idx[t * 3], idx[t * 3 + 1], idx[t * 3 + 2], label[t], t]))
	var i := 0
	while i < line.size():
		var t := line[i]
		i += 1
		if not of.call(t[3]) or not within.has_point((v[t[0]] + v[t[1]] + v[t[2]]) / 3.0):
			if t[4] < 0:
				_add(t[0], t[1], t[2], t[3])
			continue
		if (n[t[0]] + n[t[1]] + n[t[2]]).dot(sight.to) < least * 3.0:
			if t[4] < 0:
				_add(t[0], t[1], t[2], t[3])
			continue
		var a := sight.of(v[t[0]])
		var b := sight.of(v[t[1]])
		var c := sight.of(v[t[2]])
		var own := Rect2(a, Vector2.ZERO).expand(b).expand(c)
		if not box.intersects(own, true):
			if t[4] < 0:
				_add(t[0], t[1], t[2], t[3])
			continue
		var crossed := false
		for k in shape.size():
			var p := shape[k]
			var q := shape[(k + 1) % shape.size()]
			if maxf(p.x, q.x) < own.position.x or minf(p.x, q.x) > own.end.x or maxf(p.y, q.y) < own.position.y or minf(p.y, q.y) > own.end.y:
				continue
			if Geometry2D.point_is_inside_triangle(p, a, b, c) or Geometry2D.segment_intersects_segment(p, q, a, b) != null \
					or Geometry2D.segment_intersects_segment(p, q, b, c) != null or Geometry2D.segment_intersects_segment(p, q, c, a) != null:
				crossed = true
				break
		if not crossed:
			if Geometry2D.is_point_in_polygon((a + b + c) / 3.0, shape):
				if t[4] >= 0:
					label[t[4]] = to.call(t[3])
				else:
					_add(t[0], t[1], t[2], to.call(t[3]))
			elif t[4] < 0:
				_add(t[0], t[1], t[2], t[3])
			continue
		if t[4] >= 0:
			gone[t[4]] = 1
		var tri := PackedVector2Array([a, b, c])
		var turns := (b - a).cross(c - a)
		if absf(turns) < 1e-10:
			_add(t[0], t[1], t[2], t[3])
			continue
		var rest := Geometry2D.clip_polygons(tri, shape)
		var holed := false
		for r: PackedVector2Array in rest:
			holed = holed or Geometry2D.is_polygon_clockwise(r) and rest.size() > 1 and _holds(tri, shape)
		if holed: # the shape lies within one triangle: four smaller ones will do
			var m := PackedInt32Array()
			for k in 3:
				var e := t[k]
				var f := t[(k + 1) % 3]
				m.append(_corner((v[e] + v[f]) * 0.5, (n[e] + n[f]).normalized(), PackedInt32Array()))
			for k: PackedInt32Array in [PackedInt32Array([t[0], m[0], m[2]]), PackedInt32Array([m[0], t[1], m[1]]), PackedInt32Array([m[2], m[1], t[2]]), m]:
				line.append(PackedInt32Array([k[0], k[1], k[2], t[3], -1]))
			continue
		var three := PackedInt32Array([t[0], t[1], t[2]])
		var those: Array = [rest, Geometry2D.intersect_polygons(tri, shape)]
		var sum := 0.0
		for side: Array in those:
			for q: PackedVector2Array in side:
				sum += _area(q)
		if absf(sum * 2.0 / absf(turns) - 1.0) > 0.02: # seen from the edge: nothing can be cut there
			_add(t[0], t[1], t[2], to.call(t[3]) if Geometry2D.is_point_in_polygon((a + b + c) / 3.0, shape) else t[3])
			continue
		for into in 2:
			for part: PackedVector2Array in those[into]:
				var ids := PackedInt32Array()
				var flat := PackedVector2Array()
				for q in part:
					var w := _share(q, a, b, c)
					var id := _corner(v[t[0]] * w.x + v[t[1]] * w.y + v[t[2]] * w.z, (n[t[0]] * w.x + n[t[1]] * w.y + n[t[2]] * w.z).normalized(), three)
					if ids.is_empty() or id != ids[-1] and id != ids[0]:
						ids.append(id)
						flat.append(q)
				if ids.size() < 3:
					continue
				var tris := Geometry2D.triangulate_polygon(flat)
				if tris.is_empty():
					for k in range(1, ids.size() - 1):
						tris.append_array(PackedInt32Array([0, k, k + 1]))
				for k in range(0, tris.size(), 3):
					var e := tris[k]
					var f := tris[k + 1]
					var g := tris[k + 2]
					if (flat[f] - flat[e]).cross(flat[g] - flat[e]) * turns < 0.0:
						var s := f
						f = g
						g = s
					_add(ids[e], ids[f], ids[g], to.call(t[3]) if into == 1 else t[3])
	_drop(gone)
	if field != null and v.size() > old:
		settle(field, true, PackedInt32Array(range(old, v.size())), sight.to)


static func _holds(tri: PackedVector2Array, shape: PackedVector2Array) -> bool:
	for q in shape:
		if not Geometry2D.point_is_inside_triangle(q, tri[0], tri[1], tri[2]):
			return false
	return true


static func _share(p: Vector2, a: Vector2, b: Vector2, c: Vector2) -> Vector3:
	var all := (b - a).cross(c - a)
	var y := (p - a).cross(c - a) / all
	var z := (b - a).cross(p - a) / all
	return Vector3(1.0 - y - z, y, z)


func _add(a: int, b: int, c: int, what: int) -> void:
	if a == b or b == c or a == c:
		return
	idx.append_array(PackedInt32Array([a, b, c]))
	label.append(what)


func _drop(gone: PackedByteArray) -> void:
	var left := PackedInt32Array()
	var those := PackedInt32Array()
	for t in label.size():
		if t >= gone.size() or not gone[t]:
			left.append_array(PackedInt32Array([idx[t * 3], idx[t * 3 + 1], idx[t * 3 + 2]]))
			those.append(label[t])
	idx = left
	label = those


## Cuts where `g` is zero, whatever way the skin faces there, and gives what lies where it is negative
## another label.
func part(g: Callable, of: Callable, to: Callable, field: Object = null) -> void:
	_near.clear()
	var old := v.size()
	var side := PackedFloat32Array()
	for p in v:
		side.append(g.call(p))
	for i in side.size():
		if absf(side[i]) < 0.0004:
			side[i] = 0.0
	var made := {}
	var count := label.size()
	var gone := PackedByteArray()
	gone.resize(count)
	for t in count:
		if not of.call(label[t]):
			continue
		var c := PackedInt32Array([idx[t * 3], idx[t * 3 + 1], idx[t * 3 + 2]])
		var low := minf(side[c[0]], minf(side[c[1]], side[c[2]]))
		var high := maxf(side[c[0]], maxf(side[c[1]], side[c[2]]))
		if low >= 0.0:
			continue
		if high <= 0.0:
			label[t] = to.call(label[t])
			continue
		gone[t] = 1
		var halves: Array[PackedInt32Array] = [PackedInt32Array(), PackedInt32Array()]
		for k in 3:
			var a := c[k]
			var b := c[(k + 1) % 3]
			if side[a] <= 0.0:
				halves[0].append(a)
			if side[a] >= 0.0:
				halves[1].append(a)
			if side[a] * side[b] < 0.0:
				var key := mini(a, b) << 32 | maxi(a, b)
				if not made.has(key):
					var s := side[a] / (side[a] - side[b])
					for again in 3: # the edge is straight, what one cuts along may not be
						var here: float = g.call(v[a].lerp(v[b], s))
						s = clampf(s + here / maxf(absf(side[a] - side[b]), 1e-6) * signf(side[a]), 0.0, 1.0)
					made[key] = v.size()
					v.append(v[a].lerp(v[b], s))
					n.append(n[a].lerp(n[b], s).normalized())
				halves[0].append(made[key])
				halves[1].append(made[key])
		for h in 2:
			for k in range(1, halves[h].size() - 1):
				_add(halves[h][0], halves[h][k], halves[h][k + 1], to.call(label[t]) if h == 0 else label[t])
	_drop(gone)
	if field != null and v.size() > old:
		settle(field, true, PackedInt32Array(range(old, v.size())))


# ------------------------------------------------------------ taking out

## The edges between what is `of` and what is not: a, b as the one within has them, and the
## triangle on the other side, or -1.
func rim(of: Callable) -> Array[Vector3i]:
	var mine := PackedByteArray()
	for l in label:
		mine.append(int(of.call(l)))
	var beside := {}
	for t in label.size():
		if not mine[t]:
			for k in 3:
				beside[idx[t * 3 + k] << 32 | idx[t * 3 + (k + 1) % 3]] = t
	var within := {}
	for t in label.size():
		if mine[t]:
			for k in 3:
				within[idx[t * 3 + k] << 32 | idx[t * 3 + (k + 1) % 3]] = t
	var out: Array[Vector3i] = []
	for key: int in within:
		var a := key >> 32
		var b := key & 0xffffffff
		var back := b << 32 | a
		if not within.has(back):
			out.append(Vector3i(a, b, beside.get(back, -1)))
	return out


## Walls from the rim inward, as deep as that. They face what was taken out. `what` says which
## label they get from the one of their neighbour.
func _walls(line: Array[Vector3i], deep: float, what: Callable, along := Vector3.ZERO, lower := {}, field: Object = null) -> void:
	# At every corner of the rim a wall faces to the middle of the two beside it, unless it is a sharp one.
	var faces := {}
	var outs: Array[Vector3] = []
	for e in line:
		var a := v[e.x]
		var b := v[e.y]
		var up := (n[e.x] + n[e.y]).normalized() if along == Vector3.ZERO else -along
		var out := (b - a).cross(up).normalized() # away from the rim, over what is within
		outs.append(out)
		for i: int in [e.x, e.y]:
			if not faces.has(i):
				faces[i] = []
			(faces[i] as Array).append(out)
	for k in line.size():
		var e := line[k]
		if v[e.x].x == 0.0 and v[e.y].x == 0.0 and e.z < 0: # where the other half goes on
			continue
		var to := PackedInt32Array()
		for i: int in [e.x, e.y]:
			var out := Vector3.ZERO
			for o: Vector3 in faces[i]:
				if o.dot(outs[k]) > 0.6:
					out += o
			out = out.normalized()
			if not lower.has(i):
				lower[i] = v[i] + (-n[i] if along == Vector3.ZERO else along) * deep if field == null else down(field, v[i], -n[i] if along == Vector3.ZERO else along, deep)
			var low: Vector3 = lower[i]
			for p: Vector3 in [v[i], low]:
				to.append(v.size())
				v.append(p)
				n.append(out)
		var l: int = what.call(label[e.z] if e.z >= 0 else -1)
		if l < 0:
			continue
		_facing(to[0], to[2], to[1], l)
		_facing(to[2], to[3], to[1], l)


## A triangle with its front on the side its corners look to; the front of one goes round clockwise.
func _facing(a: int, b: int, c: int, what: int) -> void:
	if (v[b] - v[a]).cross(v[c] - v[a]).dot(n[a] + n[b] + n[c]) < 0.0:
		_add(a, b, c, what)
	else:
		_add(a, c, b, what)


## Takes out what is `of`, and puts walls round the hole.
func open(of: Callable, deep: float, what: Callable, along := Vector3.ZERO, field: Object = null) -> void:
	var line := rim(of)
	var gone := PackedByteArray()
	for l in label:
		gone.append(int(of.call(l)))
	if deep > 0.0:
		_walls(line, deep, what, along, {}, field)
	_drop(gone)


## Where one is that deep below the skin when one goes from there that way.
static func down(field: Object, p: Vector3, along: Vector3, deep: float) -> Vector3:
	var far := 0.0
	for again in 8:
		var q := p + along * far
		var d: float = field.at(q) + deep
		if absf(d) < 0.0002:
			break
		var steep := minf(slope(field, q).dot(along), -0.2)
		far = clampf(far - d / steep, 0.0, 0.25)
	return p + along * (far if far < 0.12 else 0.045) # at a thin edge there is no such place


## Lowers what is `of`, and puts walls round it. What lies there then gets another label.
func sink(of: Callable, deep: float, walls: Callable, floor_: Callable, along := Vector3.ZERO) -> void:
	var line := rim(of)
	var twin := {}
	var lower := {}
	var many := label.size()
	for t in many:
		if not of.call(label[t]):
			continue
		for k in 3:
			var i := idx[t * 3 + k]
			if not twin.has(i):
				twin[i] = v.size()
				lower[i] = v[i] + (-n[i] if along == Vector3.ZERO else along) * deep
				v.append(lower[i])
				n.append(n[i])
	_walls(line, deep, walls, along, lower)
	for t in many:
		if of.call(label[t]):
			for k in 3:
				idx[t * 3 + k] = twin[idx[t * 3 + k]]
			label[t] = floor_.call(label[t])


## A copy of what is `of`, moved inward by so much.
func copy(of: Callable, deep := 0.0, flip := false, within := AABB(Vector3(-9, -9, -9), Vector3(18, 18, 18))) -> RefCounted:
	var out := (get_script() as GDScript).new() as RefCounted
	var to := {}
	for t in label.size():
		if not of.call(label[t]) or not within.has_point((v[idx[t * 3]] + v[idx[t * 3 + 1]] + v[idx[t * 3 + 2]]) / 3.0):
			continue
		for k in 3:
			var i := idx[t * 3 + (k if not flip else 2 - k)]
			if not to.has(i):
				to[i] = out.v.size()
				out.v.append(v[i] - n[i] * deep)
				out.n.append(n[i] if not flip else -n[i])
			out.idx.append(to[i])
		out.label.append(label[t])
	return out


func add(o: RefCounted) -> void:
	var from := v.size()
	v.append_array(o.v)
	n.append_array(o.n)
	for i: int in o.idx:
		idx.append(i + from)
	label.append_array(o.label)


## The other half of it. `to` says what a label is called there.
func mirror(to: Callable) -> void:
	var from := v.size()
	var many := label.size()
	for i in from:
		v.append(v[i] * Vector3(-1, 1, 1))
		n.append(n[i] * Vector3(-1, 1, 1))
	for t in many:
		idx.append_array(PackedInt32Array([idx[t * 3] + from, idx[t * 3 + 2] + from, idx[t * 3 + 1] + from]))
		label.append(to.call(label[t]))


# ------------------------------------------------------------ fewer corners

## Leaves out corners as long as no place of the surface moves further than that. Where one label ends and
## another begins nothing opens up, for they go together.
func simpler(off: float, light := 0.12, least := 4) -> void:
	# A corner for each label it belongs to: Shrink tells them apart by a number in `uv`.
	var nv := PackedVector3Array()
	var nn := PackedVector3Array()
	var uv := PackedVector2Array()
	var ni := PackedInt32Array()
	var of := PackedInt32Array()
	var known := {}
	for t in label.size():
		for k in 3:
			var key := idx[t * 3 + k] << 20 | label[t]
			if not known.has(key):
				known[key] = nv.size()
				nv.append(v[idx[t * 3 + k]])
				nn.append(n[idx[t * 3 + k]])
				uv.append(Vector2(label[t] * 5.0, 0))
				of.append(label[t])
			ni.append(known[key])
	var tool := Shrink.new(nv, nn, uv, ni, true)
	tool.light = light
	tool.run(off, least)
	var left := tool.done()
	v = nv
	n = nn
	idx = left
	label = PackedInt32Array()
	for t in idx.size() / 3:
		label.append(of[idx[t * 3]])
	tidy()


## Without corners that no triangle has.
func tidy() -> void:
	var to := PackedInt32Array()
	to.resize(v.size())
	to.fill(-1)
	var nv := PackedVector3Array()
	var nn := PackedVector3Array()
	for k in idx.size():
		var i := idx[k]
		if to[i] < 0:
			to[i] = nv.size()
			nv.append(v[i])
			nn.append(n[i])
		idx[k] = to[i]
	v = nv
	n = nn


## Edges with a triangle on one side only, but for those in the middle of a half.
func holes(half := true) -> int:
	var place := {}
	var at := PackedInt32Array()
	for p in v:
		var key := Vector3i((p / 0.0002).round())
		if not place.has(key):
			place[key] = place.size()
		at.append(place[key])
	var edges := {}
	for t in label.size():
		for k in 3:
			var a := at[idx[t * 3 + k]]
			var b := at[idx[t * 3 + (k + 1) % 3]]
			if a != b and not (half and v[idx[t * 3 + k]].x < 0.0002 and v[idx[t * 3 + (k + 1) % 3]].x < 0.0002):
				var key := mini(a, b) << 32 | maxi(a, b)
				edges[key] = int(edges.get(key, 0)) + (1 if a < b else -1)
	var out := 0
	for key: int in edges:
		out += int(edges[key] != 0)
	return out


# ------------------------------------------------------------ outlines

## A closed line through places with round corners: every one is [across, up, how far from it
## the corner begins], and that may be more than there is, which makes a curve of it all.
static func shape(of: Array, round_ := 0.03, fine := 0.03) -> PackedVector2Array:
	var out := PackedVector2Array()
	var many := of.size()
	for k in many:
		var p := Vector2(of[k][0], of[k][1])
		var a := Vector2(of[(k + many - 1) % many][0], of[(k + many - 1) % many][1])
		var b := Vector2(of[(k + 1) % many][0], of[(k + 1) % many][1])
		var r: float = of[k][2] if of[k].size() > 2 else round_
		_bend(out, p, p + (a - p).limit_length(minf(r, p.distance_to(a) * 0.5)), p + (b - p).limit_length(minf(r, p.distance_to(b) * 0.5)), r, fine)
	return out


## The same for a line with two ends.
static func line(of: Array, round_ := 0.03, fine := 0.03) -> PackedVector2Array:
	var out := PackedVector2Array([Vector2(of[0][0], of[0][1])])
	for k in range(1, of.size() - 1):
		var p := Vector2(of[k][0], of[k][1])
		var a := Vector2(of[k - 1][0], of[k - 1][1])
		var b := Vector2(of[k + 1][0], of[k + 1][1])
		var r: float = of[k][2] if of[k].size() > 2 else round_
		_bend(out, p, p + (a - p).limit_length(minf(r, p.distance_to(a) * 0.5)), p + (b - p).limit_length(minf(r, p.distance_to(b) * 0.5)), r, fine)
	out.append(Vector2(of[-1][0], of[-1][1]))
	return out


static func _bend(out: PackedVector2Array, p: Vector2, from: Vector2, to: Vector2, r: float, fine: float) -> void:
	if r <= 0.0:
		out.append(p)
		return
	var turn := absf((p - from).angle_to(to - p))
	var many := clampi(ceili(maxf(turn / 0.3, from.distance_to(to) * turn / fine * 0.8)), 1, 14)
	for i in many + 1:
		var s := i / float(many)
		var q := from.lerp(p, s).lerp(p.lerp(to, s), s)
		if out.is_empty() or out[-1].distance_to(q) > 0.0015:
			out.append(q)


## A line so wide, as the shape of what it covers.
static func stroke(of: PackedVector2Array, wide: float) -> PackedVector2Array:
	var all := Geometry2D.offset_polyline(of, wide * 0.5, Geometry2D.JOIN_MITER, Geometry2D.END_BUTT)
	return all[0] if not all.is_empty() else PackedVector2Array()


## That shape, larger or smaller by so much all round.
static func grown(of: PackedVector2Array, by: float) -> PackedVector2Array:
	var all := Geometry2D.offset_polygon(of, by, Geometry2D.JOIN_MITER)
	var best := PackedVector2Array()
	for a in all:
		if best.is_empty() or _area(a) > _area(best):
			best = a
	return best


static func _area(of: PackedVector2Array) -> float:
	var sum := 0.0
	for k in of.size():
		sum += of[k].cross(of[(k + 1) % of.size()])
	return absf(sum) * 0.5


## What two shapes have in common.
static func both(a: PackedVector2Array, b: PackedVector2Array) -> PackedVector2Array:
	var all := Geometry2D.intersect_polygons(a, b)
	var best := PackedVector2Array()
	for q in all:
		if best.is_empty() or _area(q) > _area(best):
			best = q
	return best
