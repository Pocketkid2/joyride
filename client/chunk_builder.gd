class_name ChunkBuilder
extends RefCounted
## Turns one block of the plan into meshes. build() only fills arrays, so it runs on
## worker threads; WorldView makes the meshes of them.

const LINES := CityPlan.LINES
const OUTER := 1040.0 ## the land is drawn out to here

const WALLS: Array[String] = ["9c5b45", "b98a5a", "7d868a", "c9bda3", "5f7772", "a8745c", "8b8171", "6b5f6e", "d3c8b6", "77593f"]
const TOWER_WALLS: Array[String] = ["8c9a9e", "a9a79c", "5d6d74", "b7aa92", "6f7f7a", "49565c"]
const HOUSE_WALLS: Array[String] = ["d8cfbb", "b4553f", "c79a4b", "8ea3a0", "e4ddcf", "6c8791", "a86d52"]
const ROOFS: Array[String] = ["5a4038", "3f474b", "6d4a3c", "4b5350"]
const BOXES: Array[String] = ["b04a35", "2f6f88", "c8902f", "5d7a52", "8a8f91", "7a3f52", "d1c8b2"]


## What a worker hands back.
class Built:
	var i := 0
	var j := 0
	var ground: Array
	var walls: Array
	var trees: Array[Transform3D] = []
	var firs: Array[Transform3D] = []
	var tree_tints := PackedColorArray()
	var fir_tints := PackedColorArray()
	var lamps: Array[Transform3D] = []


static func _pick(list: Array[String], n: int) -> Color:
	return MeshKit.lin(list[posmod(n, list.size())])


static func build(plan: CityPlan, i: int, j: int) -> Built:
	var b := Built.new()
	b.i = i
	b.j = j
	b.ground = _ground(plan, i, j)
	var k := MeshKit.new()
	var chunk := plan.chunk_of(i, j)
	for o in plan.chunk_obs[chunk]:
		if plan.ob_kind[o] == CityPlan.OB_TREE:
			var look := plan.ob_look[o]
			var y := plan.ob_y0[o] + 0.1
			var high := plan.ob_y1[o] - y
			var xf := Transform3D(Basis(Vector3.UP, look % 628 * 0.01).scaled(Vector3(high, high, high)), Vector3(plan.ob_x[o], y, plan.ob_z[o]))
			var tint := Color(0.75 + (look >> 4) % 50 * 0.01, 0.8 + (look >> 9) % 40 * 0.01, 0.7 + (look >> 14) % 40 * 0.01)
			if (look >> 20) % 3 == 0:
				b.firs.append(xf.scaled_local(Vector3(1.0, 1.35, 1.0)))
				b.fir_tints.append(tint)
			else:
				b.trees.append(xf)
				b.tree_tints.append(tint)
		else:
			_solid(k, plan, o)
	_landmarks(k, plan, i, j)
	b.walls = [] if k.is_empty() else k.arrays()
	for n in plan.chunk_lamps[chunk].size():
		var d := plan.chunk_lamp_dirs[chunk][n]
		b.lamps.append(Transform3D(Basis(Vector3.UP, atan2(-d.x, -d.y)), plan.chunk_lamps[chunk][n]))
	return b


# ------------------------------------------------------------ the ground

static func _cuts(line: PackedFloat64Array, half: PackedFloat64Array, i: int) -> PackedFloat64Array:
	var from := line[i] if i >= 0 else -OUTER
	var to := line[i + 1] if i < LINES - 1 else OUTER
	var must := PackedFloat64Array([from])
	if i >= 0:
		must.append(from + half[i])
		must.append(from + half[i] + CityPlan.WALK)
		if i == LINES - 1:
			must.append(from + half[i] + CityPlan.QUAY)
	if i < LINES - 1:
		if i == -1:
			must.append(to - half[i + 1] - CityPlan.QUAY)
		must.append(to - half[i + 1] - CityPlan.WALK)
		must.append(to - half[i + 1])
	must.append(to)
	var step := 8.0 if i >= 0 and i < LINES - 1 else 14.0
	var out := PackedFloat64Array()
	for k in must.size() - 1:
		var n := maxi(ceili((must[k + 1] - must[k]) / step), 1)
		for m in n:
			out.append(lerpf(must[k], must[k + 1], float(m) / n))
	out.append(to)
	return out


static func _ground(plan: CityPlan, i: int, j: int) -> Array:
	var k := MeshKit.new()
	var us := _cuts(plan.lu, plan.hu, i)
	var vs := _cuts(plan.lv, plan.hv, j)
	var nu := us.size()
	var nv := vs.size()
	var road := MeshKit.lin("5a6063")
	var paving := MeshKit.lin("a3a29a")
	var lot := MeshKit.lin("85847a")
	var grass := MeshKit.lin("64784c")
	var hill := MeshKit.lin("56694a")
	var stone := MeshKit.lin("6d6a62")

	# The lamps whose light may fall on this block.
	var lamps := PackedVector3Array()
	for d: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1)]:
		if i + d.x >= -1 and i + d.x < LINES and j + d.y >= -1 and j + d.y < LINES:
			var c := plan.chunk_of(i + d.x, j + d.y)
			for n in plan.chunk_lamps[c].size():
				var to := plan.chunk_lamp_dirs[c][n] * 1.5
				lamps.append(plan.chunk_lamps[c][n] + Vector3(to.x, 0, to.y))

	var pts := PackedVector3Array()
	var lit := PackedFloat32Array()
	pts.resize(nu * nv)
	lit.resize(nu * nv)
	for b in nv:
		for a in nu:
			var w := plan.to_world(us[a], vs[b])
			var glow := 0.0
			for l in lamps:
				var dx := l.x - w.x
				var dz := l.z - w.y
				var d2 := dx * dx + dz * dz
				if d2 < 300.0:
					glow += 1.0 / (1.0 + d2 * 0.045) - 0.069
			pts[b * nu + a] = Vector3(w.x, plan.base_y(w.x, w.y), w.y)
			lit[b * nu + a] = minf(glow, 1.4)

	var kinds := PackedByteArray()
	kinds.resize((nu - 1) * (nv - 1))
	for b in nv - 1:
		for a in nu - 1:
			kinds[b * (nu - 1) + a] = plan.kind_uv((us[a] + us[a + 1]) * 0.5, (vs[b] + vs[b + 1]) * 0.5)

	var kerb := Vector3(0, CityPlan.KERB, 0)
	for b in nv - 1:
		for a in nu - 1:
			var kind := kinds[b * (nu - 1) + a]
			var q := b * nu + a
			if kind != CityPlan.WATER:
				var up := Vector3.ZERO if kind == CityPlan.ROAD else kerb
				var col := road
				var t: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]
				var ends: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]
				match kind:
					CityPlan.ROAD:
						col.a = 1.0
						_mark(plan, i, j, us[a], us[a + 1], vs[b], vs[b + 1], t, ends)
					CityPlan.PAVING:
						col = paving
						col.a = 0.5
					CityPlan.LOT:
						col = lot
						col.a = 0.5
					_:
						col = grass if i >= 0 and i < LINES - 1 and j >= 0 and j < LINES - 1 else hill
						col.a = 0.0
				var n0 := k.v.size()
				k.quad(pts[q] + up, pts[q + nu] + up, pts[q + nu + 1] + up, pts[q + 1] + up, col, t[0], t[1], t[2], t[3])
				for m in 4:
					k.uv2[n0 + m] = ends[m]
				k.glow.append_array(PackedFloat32Array([lit[q], lit[q + nu], lit[q + nu + 1], lit[q + 1]]))
			# Kerbs and quay walls, wherever the next piece lies lower or higher.
			if a < nu - 2:
				_step(k, plan, kind, kinds[b * (nu - 1) + a + 1], pts[q + nu + 1], pts[q + 1], stone, lit[q + 1])
			if b < nv - 2:
				_step(k, plan, kind, kinds[(b + 1) * (nu - 1) + a], pts[q + nu], pts[q + nu + 1], stone, lit[q + nu])
	return k.arrays()


static func _step(k: MeshKit, _plan: CityPlan, here: int, there: int, p: Vector3, q: Vector3, col: Color, lit: float) -> void:
	if here == there:
		return
	var a := -3.0 if here == CityPlan.WATER else (0.0 if here == CityPlan.ROAD else CityPlan.KERB)
	var b := -3.0 if there == CityPlan.WATER else (0.0 if there == CityPlan.ROAD else CityPlan.KERB)
	if absf(a - b) < 0.01:
		return
	col.a = 0.0
	var y := Vector3.UP
	# The face looks towards the lower side.
	if a > b:
		var low_p := Vector3(p.x, -3.0, p.z) if b < -1.0 else p + y * b
		var low_q := Vector3(q.x, -3.0, q.z) if b < -1.0 else q + y * b
		k.quad(low_p, low_q, q + y * a, p + y * a, col)
	else:
		var low_p := Vector3(p.x, -3.0, p.z) if a < -1.0 else p + y * a
		var low_q := Vector3(q.x, -3.0, q.z) if a < -1.0 else q + y * a
		k.quad(low_q, low_p, p + y * b, q + y * b, col)
	k.glow.append_array(PackedFloat32Array([lit * 0.6, lit * 0.6, lit, lit]))


## Where on its street each corner of a piece of road is, for the markings.
static func _mark(plan: CityPlan, i: int, j: int, u0: float, u1: float, v0: float, v1: float, t: Array[Vector2], ends: Array[Vector2]) -> void:
	var um := (u0 + u1) * 0.5
	var vm := (v0 + v1) * 0.5
	var li := -1
	var lj := -1
	for m: int in [i, i + 1]:
		if m >= 0 and m < LINES and absf(um - plan.lu[m]) < plan.hu[m]:
			li = m
	for m: int in [j, j + 1]:
		if m >= 0 and m < LINES and absf(vm - plan.lv[m]) < plan.hv[m]:
			lj = m
	if li >= 0 and lj >= 0 or li < 0 and lj < 0:
		return
	var corners: Array[Vector2] = [Vector2(u0, v0), Vector2(u0, v1), Vector2(u1, v1), Vector2(u1, v0)]
	for m in 4:
		var c := corners[m]
		if li >= 0:
			t[m] = Vector2(c.x - plan.lu[li], c.y)
			ends[m] = Vector2(plan.hu[li], minf(c.y - plan.lv[j] - plan.hv[j], plan.lv[j + 1] - plan.hv[j + 1] - c.y))
		else:
			t[m] = Vector2(c.y - plan.lv[lj], c.x)
			ends[m] = Vector2(plan.hv[lj], minf(c.x - plan.lu[i] - plan.hu[i], plan.lu[i + 1] - plan.hu[i + 1] - c.x))


# ------------------------------------------------------------ what stands on it

## Four walls with their measures in metres, so that windows come out evenly.
static func _walls(k: MeshKit, xf: Transform3D, hx: float, hz: float, y0: float, y1: float, foot: float, col: Color, fit := 0.0) -> void:
	var c: Array[Vector3] = [Vector3(-hx, 0, hz), Vector3(hx, 0, hz), Vector3(hx, 0, -hz), Vector3(-hx, 0, -hz)]
	for m in 4:
		var a := c[m]
		var b := c[(m + 1) % 4]
		var w := a.distance_to(b)
		if fit > 0.0: # whole windows only
			w = maxf(roundf(w / fit), 1.0) * fit
		k.quad(xf * (a + Vector3(0, y0, 0)), xf * (b + Vector3(0, y0, 0)), xf * (b + Vector3(0, y1, 0)), xf * (a + Vector3(0, y1, 0)), col,
				Vector2(0, y0 - foot), Vector2(w, y0 - foot), Vector2(w, y1 - foot), Vector2(0, y1 - foot))


static func _flat_roof(k: MeshKit, xf: Transform3D, hx: float, hz: float, y: float, col: Color) -> void:
	k.quad(xf * Vector3(-hx, y, hz), xf * Vector3(hx, y, hz), xf * Vector3(hx, y, -hz), xf * Vector3(-hx, y, -hz), col)


static func _solid(k: MeshKit, plan: CityPlan, o: int) -> void:
	var kind := plan.ob_kind[o]
	var hx := plan.ob_hx[o]
	var hz := plan.ob_hz[o]
	var y0 := plan.ob_y0[o]
	var y1 := plan.ob_y1[o]
	var look := plan.ob_look[o]
	var basis := Basis(Vector3(plan.ob_c[o], 0, plan.ob_s[o]), Vector3.UP, Vector3(-plan.ob_s[o], 0, plan.ob_c[o]))
	var xf := Transform3D(basis, Vector3(plan.ob_x[o], 0, plan.ob_z[o]))
	var id := float(look % 997) / 997.0
	var foot := plan.base_y(plan.ob_x[o], plan.ob_z[o]) + CityPlan.KERB
	var dark := MeshKit.lin("3d4244")
	k.tag1 = Vector2.ZERO
	k.tag = Vector2.ZERO
	match kind:
		CityPlan.OB_TOWER, CityPlan.OB_ROW:
			var row := kind == CityPlan.OB_ROW
			var glassy := not row and look % 3 != 0
			var col := _pick(WALLS if row else TOWER_WALLS, look >> 5)
			k.tag = Vector2(2 if glassy else 1, id)
			var from := foot if y0 < foot else y0
			var tall := 3.6 if glassy else 3.3
			var under := from + floorf((y1 - from - 0.2) / tall) * tall # the floors that fit
			# Only what stands in the street has shops: the rest counts from a floor up.
			_walls(k, xf, hx, hz, y0, under, foot if y0 < foot else y0 - tall * 2.0, col, 3.2 if glassy else 2.7)
			k.tag = Vector2.ZERO
			_walls(k, xf, hx, hz, under, y1, foot, col)
			# A rim round the roof, and what stands on it.
			var rim := col.darkened(0.25)
			for e: Array in [[Vector3(0, 0, hz - 0.15), Vector3(hx, 0.35, 0.15)], [Vector3(0, 0, -hz + 0.15), Vector3(hx, 0.35, 0.15)], [Vector3(hx - 0.15, 0, 0), Vector3(0.15, 0.35, hz)], [Vector3(-hx + 0.15, 0, 0), Vector3(0.15, 0.35, hz)]]:
				k.box(xf * Transform3D(Basis.IDENTITY, e[0] + Vector3(0, y1 + 0.3, 0)), e[1], rim)
			_flat_roof(k, xf, hx, hz, y1 + 0.02, dark)
			for m in 1 + (look >> 9) % 3:
				var h := hash(look + m)
				var at := Vector3((h % 100 / 50.0 - 1.0) * hx * 0.6, y1, ((h >> 7) % 100 / 50.0 - 1.0) * hz * 0.6)
				k.box(xf * Transform3D(Basis.IDENTITY, at + Vector3(0, 0.7, 0)), Vector3(1.0 + h % 3 * 0.4, 0.7, 1.1), MeshKit.lin("8b9090"))
			if row and look % 4 == 0: # a water tank on legs
				var at := xf * Transform3D(Basis.IDENTITY, Vector3(hx * 0.4, y1, -hz * 0.3))
				k.column(at, 0.9, 0.9, 1.0, 4, dark, false)
				k.column(at.translated_local(Vector3(0, 1.0, 0)), 1.25, 1.25, 1.9, 9, MeshKit.lin("7a5b41"))
				k.column(at.translated_local(Vector3(0, 2.9, 0)), 1.35, 0.0, 0.7, 9, dark)
			if not row and y1 - foot > 75.0:
				k.column(xf * Transform3D(Basis.IDENTITY, Vector3(0, y1, 0)), 0.3, 0.06, 13.0, 5, dark)
				k.tag = Vector2(6, 0)
				k.at_box(xf * Vector3(0, y1 + 13.2, 0), Vector3(0.28, 0.28, 0.28), MeshKit.lin("ff5a36"))
		CityPlan.OB_HOUSE:
			var col := _pick(HOUSE_WALLS, look >> 5)
			var roof := _pick(ROOFS, look >> 11)
			k.tag = Vector2(4, id)
			var under := foot + floorf((y1 - foot - 0.15) / 2.9) * 2.9 # the floors that fit below the roof
			_walls(k, xf, hx, hz, y0, under, foot, col, 3.1)
			k.tag = Vector2.ZERO
			_walls(k, xf, hx, hz, under, y1, foot, col)
			var top := y1 + hz * 0.72
			var e := 0.45
			var a := xf * Vector3(-hx - e, y1 - 0.25, hz + e)
			var b := xf * Vector3(hx + e, y1 - 0.25, hz + e)
			var c := xf * Vector3(hx + e, y1 - 0.25, -hz - e)
			var d := xf * Vector3(-hx - e, y1 - 0.25, -hz - e)
			var r0 := xf * Vector3(-hx - e, top, 0)
			var r1 := xf * Vector3(hx + e, top, 0)
			k.quad(a, b, r1, r0, roof)
			k.quad(c, d, r0, r1, roof)
			k.quad(d, c, b, a, roof.darkened(0.4))
			k.tri(xf * Vector3(-hx, y1, -hz), xf * Vector3(-hx, y1, hz), xf * Vector3(-hx, top - 0.3, 0), col)
			k.tri(xf * Vector3(hx, y1, hz), xf * Vector3(hx, y1, -hz), xf * Vector3(hx, top - 0.3, 0), col)
			k.box(xf * Transform3D(Basis.IDENTITY, Vector3(hx * 0.55, top - 0.1, hz * 0.25)), Vector3(0.35, 1.0, 0.35), MeshKit.lin("7b4d3d"))
			var side := 1.0 if look % 2 == 0 else -1.0
			var across := maxi(roundi(hx * 2.0 / 3.1), 1)
			var at := (float(across / 2) / across * 2.0 - 1.0) * hx * side # between two windows
			k.box(xf * Transform3D(Basis.IDENTITY, Vector3(at, foot + 1.0, side * (hz + 0.03))), Vector3(0.55, 1.1, 0.05), _pick(BOXES, look >> 3))
		CityPlan.OB_SHED:
			var col := _pick(["8a9696", "a3563e", "6d8288", "b7ab8e", "5f6f5e"], look >> 5)
			k.tag = Vector2(3, id)
			_walls(k, xf, hx, hz, y0, y1, foot, col)
			k.tag = Vector2.ZERO
			var top := y1 + minf(hx, hz) * 0.22
			var roof := col.darkened(0.35)
			if hx >= hz:
				k.quad(xf * Vector3(-hx, y1, hz), xf * Vector3(hx, y1, hz), xf * Vector3(hx, top, 0), xf * Vector3(-hx, top, 0), roof)
				k.quad(xf * Vector3(hx, y1, -hz), xf * Vector3(-hx, y1, -hz), xf * Vector3(-hx, top, 0), xf * Vector3(hx, top, 0), roof)
				k.tri(xf * Vector3(-hx, y1, -hz), xf * Vector3(-hx, y1, hz), xf * Vector3(-hx, top, 0), col)
				k.tri(xf * Vector3(hx, y1, hz), xf * Vector3(hx, y1, -hz), xf * Vector3(hx, top, 0), col)
			else:
				k.quad(xf * Vector3(hx, y1, hz), xf * Vector3(hx, y1, -hz), xf * Vector3(0, top, -hz), xf * Vector3(0, top, hz), roof)
				k.quad(xf * Vector3(-hx, y1, -hz), xf * Vector3(-hx, y1, hz), xf * Vector3(0, top, hz), xf * Vector3(0, top, -hz), roof)
				k.tri(xf * Vector3(-hx, y1, hz), xf * Vector3(hx, y1, hz), xf * Vector3(0, top, hz), col)
				k.tri(xf * Vector3(hx, y1, -hz), xf * Vector3(-hx, y1, -hz), xf * Vector3(0, top, -hz), col)
			var x := -hx + 4.0
			while x < hx - 3.0: # roller doors
				for side: float in [-1.0, 1.0]:
					k.box(xf * Transform3D(Basis.IDENTITY, Vector3(x, foot + 2.0, side * hz)), Vector3(1.9, 2.1, 0.06), MeshKit.lin("4a5558"))
				x += 7.0
		CityPlan.OB_BOX:
			var y := foot
			var m := 0
			while y < y1 - 0.5:
				k.tag = Vector2(5, id)
				var col := _pick(BOXES, hash(look + m))
				_walls(k, xf, hx, hz, y if m > 0 else y0, y + 2.56, foot, col)
				k.tag = Vector2.ZERO
				_flat_roof(k, xf, hx, hz, y + 2.56, col.darkened(0.15))
				y += 2.6
				m += 1
		CityPlan.OB_RAIL:
			var col := MeshKit.lin("40666a")
			k.box(xf * Transform3D(Basis.IDENTITY, Vector3(0, y1 - 0.06, 0)), Vector3(hx, 0.06, 0.08), col)
			k.box(xf * Transform3D(Basis.IDENTITY, Vector3(0, y1 - 0.55, 0)), Vector3(hx, 0.035, 0.04), col)
			for x: float in [-hx, -hx / 3.0, hx / 3.0]:
				k.box(xf * Transform3D(Basis.IDENTITY, Vector3(x, y1 - 0.55, 0)), Vector3(0.05, 0.55, 0.05), col)


static func _landmarks(k: MeshKit, plan: CityPlan, i: int, j: int) -> void:
	k.tag = Vector2.ZERO
	k.tag1 = Vector2.ZERO
	# Arches over the avenues that cross the canal.
	if i == CityPlan.CANAL_COL and j >= 0 and plan.has_v(i, j) and plan.hv[j] == CityPlan.AVENUE:
		var u0 := plan.lu[i] + plan.hu[i] + CityPlan.WALK
		var u1 := plan.lu[i + 1] - plan.hu[i + 1] - CityPlan.WALK
		var iron := MeshKit.lin("3f7f82")
		for s: float in [-1.0, 1.0]:
			var v := plan.lv[j] + s * (plan.hv[j] + CityPlan.WALK + 0.2)
			var before := Vector3.ZERO
			for n in 15:
				var t := n / 14.0
				var p := plan.at(lerpf(u0, u1, t), v)
				p.y = 0.2 + 13.0 * (1.0 - pow(2.0 * t - 1.0, 2.0))
				if n > 0:
					var d := p - before
					var mid := (p + before) * 0.5
					k.box(Transform3D(Basis.looking_at(d.normalized(), Vector3.UP), mid), Vector3(0.28, 0.45, d.length() * 0.52), iron)
					if n < 14:
						k.box(Transform3D(Basis.IDENTITY, Vector3(p.x, p.y * 0.5, p.z)), Vector3(0.06, p.y * 0.5, 0.06), iron)
				before = p
	# Harbour cranes, reaching out over the water.
	if j == LINES - 1:
		for n in plan.cranes.size():
			if plan.column(plan.to_city(plan.cranes[n].x, plan.cranes[n].z).x) != i:
				continue
			var xf := Transform3D(Basis(Vector3.UP, plan.crane_yaws[n]), plan.cranes[n])
			var col := MeshKit.lin("c9622f") if n % 2 == 0 else MeshKit.lin("2f7f86")
			for c: Vector2 in [Vector2(-6, -3), Vector2(6, -3), Vector2(6, 3), Vector2(-6, 3)]:
				k.box(xf * Transform3D(Basis.IDENTITY, Vector3(c.x, 11.0, c.y)), Vector3(0.45, 11.2, 0.45), col)
			for z: float in [-3.0, 3.0]:
				k.box(xf * Transform3D(Basis.IDENTITY, Vector3(0, 9.0, z)), Vector3(6.0, 0.35, 0.35), col)
				k.box(xf * Transform3D(Basis.IDENTITY, Vector3(0, 21.8, z)), Vector3(6.4, 0.5, 0.4), col)
			for x: float in [-2.2, 2.2]:
				k.box(xf * Transform3D(Basis.IDENTITY, Vector3(x, 23.2, 8.0)), Vector3(0.4, 0.8, 24.0), col)
			k.box(xf * Transform3D(Basis.IDENTITY, Vector3(0, 25.6, -4.0)), Vector3(3.0, 1.8, 4.0), MeshKit.lin("d7d0bf"))
			k.box(xf * Transform3D(Basis.IDENTITY, Vector3(0, 33.0, 2.0)), Vector3(0.35, 9.0, 0.35), col)
			k.box(xf * Transform3D(Basis(Vector3.RIGHT, 0.42), Vector3(0, 33.0, 16.5)), Vector3(0.12, 0.12, 16.5), col)
			k.tag = Vector2(6, 0)
			k.at_box(xf * Vector3(0, 42.4, 2.0), Vector3(0.3, 0.3, 0.3), MeshKit.lin("ff5a36"))
			k.tag = Vector2.ZERO
	if i == -1 and j == LINES - 1:
		var xf := Transform3D(Basis.IDENTITY, plan.lighthouse)
		var white := MeshKit.lin("dcd6c6")
		var band := MeshKit.lin("1f6d74")
		for n in 5:
			k.column(xf.translated(Vector3(0, n * 4.6, 0)), 2.5 - n * 0.24, 2.26 - n * 0.24, 4.6, 12, white if n % 2 == 0 else band, false)
		k.column(xf.translated(Vector3(0, 23.0, 0)), 2.0, 2.0, 0.4, 12, MeshKit.lin("2c3436"))
		k.tag = Vector2(6, 0)
		k.column(xf.translated(Vector3(0, 23.4, 0)), 0.9, 0.9, 1.9, 10, MeshKit.lin("ffe2a0"))
		k.tag = Vector2.ZERO
		k.column(xf.translated(Vector3(0, 25.3, 0)), 1.5, 0.0, 1.4, 12, MeshKit.lin("2c3436"))
