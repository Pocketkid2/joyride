extends RefCounted
## Whether somebody in a car goes through its metal. What person.gdshader does to a body is
## worked out here as well, as a few rods with a thickness, and held against the painted
## parts of the car as it is drawn. For the tests, and for tools/lean_table.gd.

const HIP := Vector3(0.092, 0.93, 0.0)
const SHOULDER := Vector3(0.185, 1.44, 0.0)
const PELVIS := Vector3(0.0, 0.96, 0.0)
const WAIST := Vector3(0.0, 1.05, 0.0)

const CELL := 0.12 ## metres: in such cubes the triangles are kept, so that only those near by are looked at

static var _metal := {} ## for every cube the triangles in it
static var _asked := 0


## Somebody who has taken aim from that seat. `dir` is the car's own.
static func posed(m: int, seat: int, weapon: int, dir: Vector3, seconds := 1.6) -> BodyMoves:
	var r := Remote.new()
	r.model = m
	var b := BodyMoves.new()
	b.sit(r, seat)
	for k in ceili(seconds * 30.0):
		b.with_car(1.0 / 30.0, Vector3.ZERO, 0.0, 1.0)
		b.shoot(1.0 / 30.0, weapon, true, dir, -1.0, false, 1.0)
	return b


## The same body, aiming somewhere else at once.
static func turned(b: BodyMoves, dir: Vector3) -> void:
	b.with_car(0.0, Vector3.ZERO, 0.0, 1.0)
	b.shoot(0.0, b.hold.weapon, true, dir, -1.0, false, 1.0)


## The rods, as the car has them: what it is, from where to where, how thick. Belly and legs are a little
## thinner than they are drawn: they lie on the edge of the door and give way.
static func rods(b: BodyMoves, gun := Vector3.ZERO) -> Array:
	var out := []
	var hips := PELVIS + _three(b.hips)
	var low := Basis(Vector3.UP, b.hips.w) * Basis(Vector3.RIGHT, -b.chest.x * 0.45)
	var high := Basis(Vector3.UP, b.chest.y) * Basis(Vector3.RIGHT, -b.chest.x) * Basis(Vector3.BACK, b.chest.z)
	var waist := hips + low * (WAIST - PELVIS)
	for s: float in [-1.0, 1.0]:
		var side := "left " if s < 0.0 else "right "
		out.append(["belly", hips + low * Vector3(s * 0.055, -0.02, 0.01), waist + high * Vector3(s * 0.05, 0.10, 0), 0.092])
		out.append(["chest", waist + high * Vector3(s * 0.05, 0.10, 0), waist + high * Vector3(s * 0.075, 0.32, 0), 0.115])
		var from := hips + low * (Vector3(s * HIP.x, HIP.y, 0) - PELVIS)
		var leg := _reach(from, _three(b.foot_l if s < 0.0 else b.foot_r), Basis(Vector3.UP, b.head.z) * Vector3(s * 0.06, 0.12, -1.0), 0.44, 0.40)
		out.append([side + "thigh", from, leg[0], 0.055])
		out.append([side + "shin", leg[0], leg[1], 0.045])
		from = waist + high * (Vector3(s * SHOULDER.x, SHOULDER.y, 0) - WAIST)
		var to := b.hand_l if s < 0.0 else b.hand_r
		var turn := b.turn_l if s < 0.0 else b.turn_r
		var whole := turn.dot(turn) > 0.25 # then it goes by the chest
		var wrist := (from + high * Vector3(s * 0.045, -0.52, -0.05)).lerp(waist + high * (_three(to) - WAIST) if whole else _three(to), to.w)
		var pole := (high * Vector3(s * 0.45, -0.25, 0.85)).lerp(high * Vector3(s * 0.62, -0.85, 0.18) if whole else Vector3(s * 0.22, -0.75, 0.35), to.w)
		var arm := _reach(from, wrist, pole, 0.285, 0.26)
		out.append([side + "upper arm", from, arm[0], 0.052])
		out.append([side + "forearm", arm[0], arm[1], 0.04])
	var neck := waist + high * (Vector3(0, 1.5, 0) - WAIST)
	out.append(["head", neck + Vector3(0, 0.10, 0), neck + Vector3(0, 0.22, 0), 0.10])
	if gun != Vector3.ZERO and b.hold.weapon != WeaponDB.BAT: # what is held with both hands, from end to end
		var tube := b.hold.weapon == WeaponDB.ROCKET
		var turns := b.place.basis.orthonormalized().transposed()
		out.append(["weapon", b.hold.muzzle, b.hold.muzzle - turns * gun * (1.26 if tube else 0.82), 0.045 if tube else 0.03])
	for q: Array in out:
		q[1] = b.place * (q[1] as Vector3)
		q[2] = b.place * (q[2] as Vector3)
	return out


## How deep the worst of them is in something, in metres, and which one that is. Once that
## is more than `enough`, it does not look any further.
## `on_top` is about what is mounted on the roof instead: lights, racks and signs.
static func worst(m: int, side: float, all: Array, enough := 1e9, on_top := false) -> Array:
	var deep := 0.0
	var which := ""
	var parts := _parts(m, side, on_top)
	if parts.is_empty():
		return [deep, which]
	for q: Array in all:
		var thick: float = q[3]
		var box := AABB(q[1], Vector3.ZERO).expand(q[2]).grow(thick)
		_asked += 1
		var from := Vector3i((box.position / CELL).floor())
		var to := Vector3i((box.end / CELL).floor())
		for x in range(from.x, to.x + 1):
			for y in range(from.y, to.y + 1):
				for z in range(from.z, to.z + 1):
					for t: Array in parts.get(Vector3i(x, y, z), []):
						if t[4] == _asked or not box.intersects(t[3]):
							continue
						t[4] = _asked
						var d := thick - _off(q[1], q[2], t)
						if d > deep:
							deep = d
							which = q[0]
							if deep > enough:
								return [deep, which]
	return [deep, which]


## Whether that is really out of the window, head first, and nothing is through another one.
static func is_out(m: int, seat: int, all: Array) -> bool:
	var own := CarAim.own_pane(m, seat)
	if own < 0:
		return true
	var side := 1.0 if seat % 2 == 1 else -1.0
	var panes := CarGlass.panes(m)
	var foot: Vector3 = (panes[own][0] + panes[own][1]) * 0.5
	var top: Vector3 = (panes[own][2] + panes[own][3]) * 0.5
	for q: Array in all:
		if q[0] == "head":
			var at: Vector3 = (q[1] + q[2]) * 0.5
			if at.x * side < lerpf(absf(foot.x), absf(top.x), clampf((at.y - foot.y) / (top.y - foot.y), 0.0, 1.0)) + 0.04:
				return false
		if q[0] in ["belly", "left thigh", "right thigh", "left shin", "right shin"]:
			continue
		for k in panes.size():
			var p: PackedVector3Array = panes[k]
			if k != own and not p.is_empty() and (Geometry3D.segment_intersects_triangle(q[1], q[2], p[0], p[1], p[2]) != null or Geometry3D.segment_intersects_triangle(q[1], q[2], p[0], p[2], p[3]) != null):
				return false
	return true


## The painted triangles of one side, and the black posts between its windows: not the seats, which
## one sits on, nor the lining. Or whatever is on the roof, but for the antenna, which bends.
static func _parts(m: int, side: float, on_top := false) -> Dictionary:
	var key := m * 4 + int(side > 0.0) + 2 * int(on_top)
	if _metal.has(key):
		return _metal[key]
	var out := {}
	var a: Array = CarKit.read().cars[m].near[0]
	var own: PackedVector3Array = CarGlass.panes(m)[2]
	var foot := (own[0] + own[1]) * 0.5
	var top := (own[2] + own[3]) * 0.5
	var from := INF # nobody gets any further along the car than that
	var to := -INF
	for seat in range(1, CarDB.SEATS[m]):
		var o := CarAim.opening(m, seat)
		from = minf(from, o.z - 0.9)
		to = maxf(to, o.w + 0.9)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	for i in range(0, idx.size(), 3):
		var p := v[idx[i]]
		var q := v[idx[i + 1]]
		var r := v[idx[i + 2]]
		if (q - p).cross(r - p).length() < 1e-6:
			continue
		var box := AABB(p, Vector3.ZERO).expand(q).expand(r)
		var part := int(uv[idx[i]].x + 0.5)
		var paint := part == CarKit.PAINT or part == CarKit.LIVERY
		var least := minf(box.position.x * side, box.end.x * side)
		if on_top:
			if paint or box.position.y < CarShape.roof_of(m) - 0.03 or maxf(box.size.x, box.size.z) < 0.03:
				continue
		elif maxf(box.position.x * side, box.end.x * side) < 0.0 or box.end.y < 0.45 or box.end.z < from or box.position.z > to:
			continue
		elif not paint and (part != CarKit.FIXED or box.position.y < foot.y + 0.08 or box.end.y > top.y + 0.1 or least < lerpf(foot.x, top.x, clampf((box.get_center().y - foot.y) / (top.y - foot.y), 0.0, 1.0)) - 0.06):
			continue
		var it := [p, q, r, box, 0]
		var low := Vector3i((box.position / CELL).floor())
		var high := Vector3i((box.end / CELL).floor())
		for x in range(low.x, high.x + 1):
			for y in range(low.y, high.y + 1):
				for z in range(low.z, high.z + 1):
					var at := Vector3i(x, y, z)
					if not out.has(at):
						out[at] = []
					out[at].append(it)
	_metal[key] = out
	return out


## From a rod to a triangle.
static func _off(a: Vector3, b: Vector3, t: Array) -> float:
	if Geometry3D.segment_intersects_triangle(a, b, t[0], t[1], t[2]) != null:
		return 0.0
	var best := 1e9
	for k in 3:
		var c := Geometry3D.get_closest_points_between_segments(a, b, t[k], t[(k + 1) % 3])
		best = minf(best, c[0].distance_to(c[1]))
	var n := ((t[1] as Vector3) - (t[0] as Vector3)).cross((t[2] as Vector3) - (t[0] as Vector3)).normalized()
	for p: Vector3 in [a, b]:
		var d := (p - (t[0] as Vector3)).dot(n)
		if absf(d) < best and Geometry3D.segment_intersects_triangle(p + n * signf(d) * 0.001, p - n * (d + signf(d) * 0.001), t[0], t[1], t[2]) != null:
			best = absf(d)
	return best


static func _three(v: Vector4) -> Vector3:
	return Vector3(v.x, v.y, v.z)


## Where the joint between two bones is, and where they end, as in the shader.
static func _reach(from: Vector3, to: Vector3, pole: Vector3, l1: float, l2: float) -> Array[Vector3]:
	var d := to - from
	var far := clampf(d.length(), 0.16, (l1 + l2) * 0.997)
	d = d.normalized()
	var c := (l1 * l1 + far * far - l2 * l2) / (2.0 * l1 * far)
	var o := (pole - d * pole.dot(d)).normalized()
	return [from + (d * c + o * sqrt(maxf(1.0 - c * c, 0.0))) * l1, from + d * far]
