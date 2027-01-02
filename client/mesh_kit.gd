class_name MeshKit
extends RefCounted
## Builds low-poly meshes in code. Works on plain arrays, so a worker thread may
## do all of it but the last step.
##
## Corners are given anticlockwise as seen from outside.

var v := PackedVector3Array()
var n := PackedVector3Array()
var c := PackedColorArray()
var uv := PackedVector2Array()
var uv2 := PackedVector2Array()
var glow := PackedFloat32Array() ## lamplight, one per corner; only for the ground
var idx := PackedInt32Array()

## What the next faces get as their second pair of numbers, and as the first one
## where a function does not say otherwise.
var tag := Vector2.ZERO
var tag1 := Vector2.ZERO


func quad(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, col: Color, t0 := tag1, t1 := tag1, t2 := tag1, t3 := tag1) -> void:
	var k := v.size()
	var nrm := (p1 - p0).cross(p2 - p0)
	if nrm.length_squared() < 1e-12:
		nrm = (p2 - p0).cross(p3 - p0)
	nrm = nrm.normalized()
	v.append(p0)
	v.append(p1)
	v.append(p2)
	v.append(p3)
	for m in 4:
		n.append(nrm)
		c.append(col)
		uv2.append(tag)
	uv.append(t0)
	uv.append(t1)
	uv.append(t2)
	uv.append(t3)
	idx.append_array(PackedInt32Array([k, k + 2, k + 1, k, k + 3, k + 2]))


func tri(p0: Vector3, p1: Vector3, p2: Vector3, col: Color) -> void:
	var k := v.size()
	var nrm := (p1 - p0).cross(p2 - p0).normalized()
	v.append(p0)
	v.append(p1)
	v.append(p2)
	for m in 3:
		n.append(nrm)
		c.append(col)
		uv.append(tag1)
		uv2.append(tag)
	idx.append_array(PackedInt32Array([k, k + 2, k + 1]))


## A box; `top` makes its upper face narrower or wider than the lower one.
func box(xf: Transform3D, half: Vector3, col: Color, top := Vector2.ONE, bottom := true) -> void:
	var b: Array[Vector3] = []
	for y: float in [-1.0, 1.0]:
		var s := Vector2.ONE if y < 0.0 else top
		for q: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			b.append(xf * Vector3(q.x * half.x * s.x, y * half.y, q.y * half.z * s.y))
	quad(b[7], b[6], b[5], b[4], col)
	if bottom:
		quad(b[0], b[1], b[2], b[3], col)
	quad(b[1], b[0], b[4], b[5], col)
	quad(b[2], b[1], b[5], b[6], col)
	quad(b[3], b[2], b[6], b[7], col)
	quad(b[0], b[3], b[7], b[4], col)


func at_box(centre: Vector3, half: Vector3, col: Color, top := Vector2.ONE) -> void:
	box(Transform3D(Basis.IDENTITY, centre), half, col, top)


## A round column, or a cone, standing on `xf`.
func column(xf: Transform3D, r0: float, r1: float, high: float, sides: int, col: Color, cap := true) -> void:
	for k in sides:
		var a := TAU * k / sides
		var b := TAU * (k + 1) / sides
		var da := Vector3(cos(a), 0, -sin(a))
		var db := Vector3(cos(b), 0, -sin(b))
		var up := Vector3(0, high, 0)
		if r1 > 0.001:
			quad(xf * (da * r0), xf * (db * r0), xf * (db * r1 + up), xf * (da * r1 + up), col)
			if cap:
				tri(xf * up, xf * (da * r1 + up), xf * (db * r1 + up), col)
		else:
			tri(xf * (da * r0), xf * (db * r0), xf * up, col)


## Takes away whatever of the faces from `first` on lies below a height, and cuts those that
## reach through it. Corners that are not needed any more go as well.
func cut_below(y: float, first := 0) -> void:
	var any := false
	for p in v:
		if p.y < y:
			any = true
			break
	if not any:
		return
	var cuts := {} ## two corners -> the new one between them
	var out := idx.slice(0, first)
	for t in range(first, idx.size(), 3):
		var a := idx[t]
		var b := idx[t + 1]
		var d := idx[t + 2]
		var wet := int(v[a].y < y) + int(v[b].y < y) + int(v[d].y < y)
		if wet == 0:
			out.append_array(PackedInt32Array([a, b, d]))
		if wet == 0 or wet == 3:
			continue
		while (v[a].y < y) != (wet == 1): # the one that is alone on its side comes first
			var q := a
			a = b
			b = d
			d = q
		var ab := _between(a, b, y, cuts)
		var ad := _between(a, d, y, cuts)
		if wet == 1:
			out.append_array(PackedInt32Array([ab, b, d, ab, d, ad]))
		else:
			out.append_array(PackedInt32Array([a, ab, ad]))
	var goes_to := PackedInt32Array()
	goes_to.resize(v.size())
	goes_to.fill(-1)
	var stays := PackedInt32Array()
	for t in out.size():
		var q := out[t]
		if goes_to[q] < 0:
			goes_to[q] = stays.size()
			stays.append(q)
		out[t] = goes_to[q]
	idx = out
	var was := [v, n, c, uv, uv2, glow]
	v = PackedVector3Array()
	n = PackedVector3Array()
	c = PackedColorArray()
	uv = PackedVector2Array()
	uv2 = PackedVector2Array()
	glow = PackedFloat32Array()
	var now := [v, n, c, uv, uv2, glow]
	for m in now.size():
		if not was[m].is_empty():
			now[m].resize(stays.size())
			for q in stays.size():
				now[m][q] = was[m][stays[q]]
	v = now[0]
	n = now[1]
	c = now[2]
	uv = now[3]
	uv2 = now[4]
	glow = now[5]


## Takes away whatever of the faces from `first` on lies inside a box: `to` turns places into
## its own directions, where it goes from `low` to `high`.
func cut_out(to: Transform3D, low: Vector3, high: Vector3, first := 0) -> void:
	var out := idx.slice(0, first)
	var any := false
	for t in range(first, idx.size(), 3):
		var of: Array[int] = [idx[t], idx[t + 1], idx[t + 2]]
		var p: Array[Vector3] = [to * v[of[0]], to * v[of[1]], to * v[of[2]]]
		var least := p[0].min(p[1]).min(p[2])
		var most := p[0].max(p[1]).max(p[2])
		if least.x >= high.x or least.y >= high.y or least.z >= high.z or most.x <= low.x or most.y <= low.y or most.z <= low.z:
			out.append_array(PackedInt32Array(of))
			continue
		any = true
		for side in 6: # what is beyond each side stays, the rest goes on to the next
			var axis := side % 3
			var far: Array[float] = []
			for q in p:
				far.append(q[axis] - high[axis] if side < 3 else low[axis] - q[axis])
			var kept: Array[int] = []
			var rest: Array[int] = []
			var rest_p: Array[Vector3] = []
			for m in of.size():
				var w := (m + 1) % of.size()
				if far[m] >= 0.0:
					kept.append(of[m])
				if far[m] <= 0.0:
					rest.append(of[m])
					rest_p.append(p[m])
				if far[m] * far[w] < 0.0:
					var s := far[m] / (far[m] - far[w])
					var a := _mixed(of[m], of[w], s)
					kept.append(a)
					rest.append(a)
					rest_p.append(p[m].lerp(p[w], s))
			for m in range(2, kept.size()):
				out.append_array(PackedInt32Array([kept[0], kept[m - 1], kept[m]]))
			of = rest
			p = rest_p
			if of.size() < 3:
				break
	if any:
		idx = out


## A new corner between two others.
func _mixed(a: int, b: int, t: float) -> int:
	v.append(v[a].lerp(v[b], t))
	n.append(n[a].lerp(n[b], t).normalized())
	c.append(c[a].lerp(c[b], t))
	uv.append(uv[a].lerp(uv[b], t))
	uv2.append(uv2[a])
	if not glow.is_empty():
		glow.append(lerpf(glow[a], glow[b], t))
	return v.size() - 1


func _between(a: int, b: int, y: float, cuts: Dictionary) -> int:
	var key := Vector2i(mini(a, b), maxi(a, b))
	if cuts.has(key):
		return cuts[key]
	var t := (y - v[a].y) / (v[b].y - v[a].y)
	cuts[key] = v.size()
	v.append(v[a].lerp(v[b], t))
	n.append(n[a].lerp(n[b], t).normalized())
	if not c.is_empty():
		c.append(c[a].lerp(c[b], t))
	if not uv.is_empty():
		uv.append(uv[a].lerp(uv[b], t))
	if not uv2.is_empty():
		uv2.append(uv2[a])
	if not glow.is_empty():
		glow.append(lerpf(glow[a], glow[b], t))
	return cuts[key]


func is_empty() -> bool:
	return v.is_empty()


func arrays() -> Array:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_NORMAL] = n
	a[Mesh.ARRAY_COLOR] = c
	a[Mesh.ARRAY_TEX_UV] = uv
	a[Mesh.ARRAY_TEX_UV2] = uv2
	if not glow.is_empty():
		a[Mesh.ARRAY_CUSTOM0] = glow
	a[Mesh.ARRAY_INDEX] = idx
	return a


## `packed` takes a third less memory on the graphics card: every number becomes one of
## 65,536 steps between the least and the most there is of it in this mesh. So places are
## exact to 2 mm in a square of 128 m, but numbers that are thousands in one corner and
## matter to a centimetre in another do not survive it.
static func to_mesh(a: Array, mat: Material, packed := false) -> ArrayMesh:
	var m := ArrayMesh.new()
	var flags := Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES if packed else 0
	if a[Mesh.ARRAY_CUSTOM0] != null:
		flags |= Mesh.ARRAY_CUSTOM_R_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, flags)
	m.surface_set_material(0, mat)
	return m


## A colour as one picks it. The Compatibility renderer wants it just so from a shader
## and turns it into light by itself.
static func hex(code: String) -> Color:
	return Color(code)
