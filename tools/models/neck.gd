extends RefCounted
## Where a head ends and the neck that comes with somebody's clothes begins. All heads and all
## necks are cut along the same slanted line, below the jaw in front and below the hair at the
## back, and both end in the same row of corners, which have the same place, the same light and
## the same skin on either side. So whatever somebody wears, no line is seen round their throat.

const People := preload("res://tools/models/people.gd")
const Avatar := preload("res://tools/models/avatar.gd")
const Head := preload("res://tools/models/head.gd")

## How high the line is in front and at the back, for men and women, and how far forward and back that is.
const LINE: Array[Array] = [[1.532, 1.590, -0.085, 0.045], [1.505, 1.565, -0.050, 0.035]]
const GAP := 0.004 ## either side ends so far from it, and the rest goes to the row of corners
const ALL: Array[int] = [24, 12] ## so many there are round it, near by and further off


## How far above that line a place is.
static func over(sex: int, p: Vector3) -> float:
	var l: Array = LINE[sex]
	return p.y - lerpf(l[0], l[1], clampf(inverse_lerp(l[2], l[3], p.z), -0.3, 1.3))


## What is left of a piece above or below that line, cut off straight.
static func cut(p: People.Part, sex: int, above: bool) -> People.Part:
	var side := 1.0 if above else -1.0
	var far := PackedFloat32Array()
	for q in p.v:
		far.append(over(sex, q) * side - GAP)
	var o := People.Part.new()
	var known := {}
	var corner := func(a: int, b: int, t: float) -> int:
		var key := Vector2i(a, b)
		if not known.has(key):
			known[key] = o.v.size()
			o.between(p, a, b, t)
		return known[key]
	for t in range(0, p.idx.size(), 3):
		var ring := PackedInt32Array()
		for k in 3:
			var a := p.idx[t + k]
			var b := p.idx[t + (k + 1) % 3]
			if far[a] >= 0.0:
				ring.append(corner.call(a, a, 0.0))
			if (far[a] >= 0.0) != (far[b] >= 0.0):
				var lo := mini(a, b) # (the same way round for both triangles, or there is a crack)
				var hi := maxi(a, b)
				ring.append(corner.call(lo, hi, far[lo] / (far[lo] - far[hi])))
		for k in range(1, ring.size() - 1):
			if ring[0] != ring[k] and ring[k] != ring[k + 1] and ring[0] != ring[k + 1]:
				o.idx.append_array(PackedInt32Array([ring[0], ring[k], ring[k + 1]]))
	return o


## Whether a place is on the edge that `cut` has left.
static func on_edge(sex: int, p: Vector3, above: bool) -> bool:
	return absf(over(sex, p) * (1.0 if above else -1.0) - GAP) < 0.0002


## The corners they all end in: a piece without triangles, from the seam of the picture at the
## back once round to it again. `bare` is a bald head of theirs.
static func row(bare: People.Part, sex: int, many: int) -> People.Part:
	var far := PackedFloat32Array()
	for q in bare.v:
		far.append(over(sex, q))
	var cuts: Array = [] # between which two corners, and where
	var known := {}
	for t in range(0, bare.idx.size(), 3):
		for k in 3:
			var a := mini(bare.idx[t + k], bare.idx[t + (k + 1) % 3])
			var b := maxi(bare.idx[t + k], bare.idx[t + (k + 1) % 3])
			if (far[a] >= 0.0) != (far[b] >= 0.0) and not known.has(Vector2i(a, b)):
				known[Vector2i(a, b)] = true
				var u := far[a] / (far[a] - far[b])
				cuts.append([lerpf(bare.uv[a].x, bare.uv[b].x, u), a, b, u])
	cuts.sort()
	var line := People.Part.new()
	for c: Array in cuts:
		line.between(bare, c[1], c[2], c[3])
	var at := PackedFloat32Array([0.0])
	for i in range(1, line.v.size()):
		at.append(at[-1] + line.v[i].distance_to(line.v[i - 1]))
	var o := People.Part.new()
	var i := 0
	for k in many + 1:
		var want := at[-1] * k / many
		while i < at.size() - 2 and at[i + 1] < want:
			i += 1
		o.between(line, i, i + 1, (want - at[i]) / maxf(at[i + 1] - at[i], 1e-9))
	o.v[many] = o.v[0]
	o.n[0] = (o.n[0] + o.n[many]).normalized()
	o.n[many] = o.n[0]
	o.goes[many] = o.goes[0]
	return o


## Goes on from the edge that `cut` has left to those corners.
static func sew(p: People.Part, sex: int, above: bool, to: People.Part, what: int, layer: int) -> void:
	var edges: Array = []
	for e in People._rim(p.v, p.idx):
		if on_edge(sex, p.v[e.x], above) and on_edge(sex, p.v[e.y], above):
			edges.append([minf(p.uv[e.x].x, p.uv[e.y].x), e.x if p.uv[e.x].x < p.uv[e.y].x else e.y, e.y if p.uv[e.x].x < p.uv[e.y].x else e.x])
	edges.sort()
	if edges.is_empty():
		return
	var from := p.v.size()
	for i in to.v.size():
		p.between(to, i, i, 0.0)
		p.stuff[-1] = what
		p.layer[-1] = layer
		p.id[-1] = 0
		p.moves[-1] = 0.0
	var last := to.v.size() - 1
	var j := 0
	while j < last and to.uv[j + 1].x <= edges[0][0] + 0.004:
		j += 1
	var tri := func(a: int, b: int, c: int) -> void:
		var side := (p.v[b] - p.v[a]).cross(p.v[c] - p.v[a])
		if side.length_squared() < 1e-16:
			return
		p.idx.append_array(PackedInt32Array([a, c, b] if side.dot(p.n[a] + p.n[b] + p.n[c]) > 0.0 else [a, b, c]))
	for k in edges.size():
		var e: Array = edges[k]
		# Those that are nearer to the first of its corners than to the second belong to the first.
		while j < last and to.uv[j + 1].x < (p.uv[e[1]].x + p.uv[e[2]].x) * 0.5:
			tri.call(e[1], from + j + 1, from + j)
			j += 1
		tri.call(e[1], e[2], from + j)
	var end: int = edges[-1][2]
	while j < last and to.uv[j + 1].x <= p.uv[end].x + 0.03:
		tri.call(end, from + j + 1, from + j)
		j += 1
