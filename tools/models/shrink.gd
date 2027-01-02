extends RefCounted
## Takes corners out of a mesh, those first that nobody misses, and leaves the others where
## they are, with their light and their place in the picture. The usual sum of squares says how
## far the surface moves (Garland and Heckbert).

const STIFF := 40.0 ## how much harder the rim of a surface is to move than its middle
const SEAM := 6.0 ## and a place where the picture jumps

var v: PackedVector3Array ## of each corner of the mesh as it came
var n: PackedVector3Array
var uv: PackedVector2Array
var idx: PackedInt32Array ## what is left of it, once `done` has been called
var count := 0 ## triangles
var light := 0.12 ## how much it counts that the light changes

var _at: PackedInt32Array ## which place each corner is at
var _place: PackedVector3Array
var _sum: PackedFloat64Array ## ten numbers for each place, and how large the surfaces round it were
var _tris: Array[PackedInt32Array] = [] ## the triangles round each place
var _dead: PackedByteArray
var _held: PackedByteArray ## those that are to stay
var _edge := {} ## places on the rim of a surface that go nowhere but along it
var _dirty: PackedByteArray
var _best: PackedInt32Array
var _cost: PackedFloat32Array
var _fair := 0.0


## With `fair` how far a rim moves counts as much as it is, and not more the narrower the surface is.
func _init(p_v: PackedVector3Array, p_n: PackedVector3Array, p_uv: PackedVector2Array, p_idx: PackedInt32Array, fair := false) -> void:
	_fair = float(fair)
	v = p_v
	n = p_n
	uv = p_uv
	idx = p_idx.duplicate()
	count = idx.size() / 3
	var known := {}
	_at.resize(v.size())
	for i in v.size():
		var key := Vector3i((v[i] * 20000.0).round())
		if not known.has(key):
			known[key] = _place.size()
			_place.append(v[i])
		_at[i] = known[key]
	_tris.resize(_place.size())
	for p in _place.size():
		_tris[p] = PackedInt32Array()
	_dead.resize(count)
	for t in count:
		var a := _at[idx[t * 3]]
		var b := _at[idx[t * 3 + 1]]
		var c := _at[idx[t * 3 + 2]]
		if a == b or b == c or a == c:
			_dead[t] = 1
			continue
		_tris[a].append(t)
		_tris[b].append(t)
		_tris[c].append(t)
	_measure()
	_dirty.resize(_place.size())
	_dirty.fill(1)
	_best.resize(_place.size())
	_cost.resize(_place.size())


## No corner goes for whose place `stays` says so.
func hold(stays: Callable) -> void:
	_held.resize(_place.size())
	for p in _place.size():
		_held[p] = int(stays.call(_place[p]))


## Where the surface ends and `along` says so for both ends of an edge, its corners go nowhere but
## along that.
func keep_edge(along: Callable) -> void:
	var often := {}
	for t in idx.size() / 3:
		if not _dead[t]:
			for k in 3:
				var a := _at[idx[t * 3 + k]]
				var b := _at[idx[t * 3 + (k + 1) % 3]]
				var key := Vector2i(mini(a, b), maxi(a, b))
				often[key] = often.get(key, 0) + 1
	for key: Vector2i in often:
		if often[key] == 1 and along.call(_place[key.x]) and along.call(_place[key.y]):
			_edge[key.x] = true
			_edge[key.y] = true


func _measure() -> void:
	_sum.resize(_place.size() * 11)
	var edges := {}
	for t in idx.size() / 3:
		if _dead[t]:
			continue
		var p := [_at[idx[t * 3]], _at[idx[t * 3 + 1]], _at[idx[t * 3 + 2]]]
		var cross: Vector3 = (_place[p[1]] - _place[p[0]]).cross(_place[p[2]] - _place[p[0]])
		var area := cross.length() * 0.5
		if area < 1e-12:
			continue
		var out := cross / (area * 2.0)
		for k in 3:
			_add(p[k], out, _place[p[0]], area, area)
			var lo: int = mini(p[k], p[(k + 1) % 3])
			var hi: int = maxi(p[k], p[(k + 1) % 3])
			var key := lo << 32 | hi
			if not edges.has(key):
				edges[key] = []
			(edges[key] as Array).append([t, k, out])
	for key: int in edges:
		var those: Array = edges[key]
		var how := 0.0
		if those.size() == 1:
			how = STIFF
		elif _jumps(those):
			how = SEAM
		else:
			continue
		var a := key >> 32
		var b := key & 0xffffffff
		var along := _place[b] - _place[a]
		var side := along.cross(those[0][2] as Vector3)
		if side.length_squared() < 1e-14:
			continue
		var w := along.length_squared() * how
		_add(a, side.normalized(), _place[a], w, w * _fair)
		_add(b, side.normalized(), _place[a], w, w * _fair)


## Whether the picture jumps from one side of an edge to the other.
func _jumps(those: Array) -> bool:
	var one: Array = those[0]
	for k in range(1, those.size()):
		var two: Array = those[k]
		for e in 2:
			var i := idx[one[0] * 3 + (one[1] + e) % 3]
			for f in 3:
				var j := idx[two[0] * 3 + f]
				if _at[j] == _at[i] and uv[i].distance_squared_to(uv[j]) > 1e-7:
					return true
	return false


func _add(p: int, out: Vector3, on: Vector3, w: float, area: float) -> void:
	var d := -out.dot(on)
	var q := p * 11
	_sum[q] += out.x * out.x * w
	_sum[q + 1] += out.x * out.y * w
	_sum[q + 2] += out.x * out.z * w
	_sum[q + 3] += out.x * d * w
	_sum[q + 4] += out.y * out.y * w
	_sum[q + 5] += out.y * out.z * w
	_sum[q + 6] += out.y * d * w
	_sum[q + 7] += out.z * out.z * w
	_sum[q + 8] += out.z * d * w
	_sum[q + 9] += d * d * w
	_sum[q + 10] += area


## How far off that place is from all surfaces that have come together in two others.
func _off(a: int, b: int, p: Vector3) -> float:
	var q := a * 11
	var r := b * 11
	var e := (_sum[q] + _sum[r]) * p.x * p.x + 2.0 * (_sum[q + 1] + _sum[r + 1]) * p.x * p.y + 2.0 * (_sum[q + 2] + _sum[r + 2]) * p.x * p.z + 2.0 * (_sum[q + 3] + _sum[r + 3]) * p.x \
			+ (_sum[q + 4] + _sum[r + 4]) * p.y * p.y + 2.0 * (_sum[q + 5] + _sum[r + 5]) * p.y * p.z + 2.0 * (_sum[q + 6] + _sum[r + 6]) * p.y \
			+ (_sum[q + 7] + _sum[r + 7]) * p.z * p.z + 2.0 * (_sum[q + 8] + _sum[r + 8]) * p.z + _sum[q + 9] + _sum[r + 9]
	return sqrt(maxf(e, 0.0) / maxf(_sum[q + 10] + _sum[r + 10], 1e-9))


## Goes on until every step would move the surface further than that, or so few are left.
func run(limit: float, least: int) -> void:
	while count > least:
		var line: Array[Vector2] = []
		for p in _place.size():
			if _tris[p].is_empty():
				continue
			if _dirty[p]:
				_look(p)
				_dirty[p] = 0
			if _best[p] >= 0 and _cost[p] <= limit:
				line.append(Vector2(_cost[p], p))
		if line.is_empty():
			return
		line.sort()
		var touched := {}
		var did := 0
		for step in line:
			var p := int(step.y)
			var to := _best[p]
			if touched.has(p) or touched.has(to) or count <= least:
				continue
			for t in _tris[p]:
				for k in 3:
					touched[_at[idx[t * 3 + k]]] = true
			_move(p, to)
			did += 1
		for p: int in touched:
			_dirty[p] = 1
			for t in _tris[p]:
				for k in 3:
					_dirty[_at[idx[t * 3 + k]]] = 1
		if did == 0:
			return


## Where to a corner had best be moved: onto which of its neighbours.
func _look(p: int) -> void:
	_best[p] = -1
	_cost[p] = INF
	if not _held.is_empty() and _held[p]:
		return
	var near := {}
	for t in _tris[p]:
		for k in 3:
			var q := _at[idx[t * 3 + k]]
			if q != p:
				near[q] = true
	for q: int in near:
		if _edge.has(p) and not _edge.has(q):
			continue
		var e := _off(p, q, _place[q])
		if e >= _cost[p]:
			continue
		e += _bends(p, q)
		if e < _cost[p]:
			_cost[p] = e
			_best[p] = q


## What it costs besides: INF if a triangle would turn over or the picture would not fit, more
## the more the light changes.
func _bends(p: int, q: int) -> float:
	var here := _place[p]
	var there := _place[q]
	var swap := _swaps(p, q)
	if swap.is_empty():
		return INF
	var worst := 0.0
	for i: int in swap:
		if swap[i] < 0:
			return INF
		worst = maxf(worst, 1.0 - n[i].dot(n[swap[i]]))
	for t in _tris[p]:
		var a := _at[idx[t * 3]]
		var b := _at[idx[t * 3 + 1]]
		var c := _at[idx[t * 3 + 2]]
		if a == q or b == q or c == q:
			continue
		var was := (_place[b] - _place[a]).cross(_place[c] - _place[a])
		var pa := there if a == p else _place[a]
		var pb := there if b == p else _place[b]
		var pc := there if c == p else _place[c]
		var is_ := (pb - pa).cross(pc - pa)
		if is_.length_squared() < 1e-14 or was.normalized().dot(is_.normalized()) < 0.35:
			return INF
	return worst * here.distance_to(there) * light


## For each corner of the mesh at the one place, which corner at the other takes over from
## it: the one it shares a triangle with that goes, or the one most like it.
func _swaps(p: int, q: int) -> Dictionary:
	var out := {}
	var there := {}
	for t in _tris[q]:
		for k in 3:
			var i := idx[t * 3 + k]
			if _at[i] == q:
				there[i] = true
	for t in _tris[p]:
		var mine := -1
		var its := -1
		for k in 3:
			var i := idx[t * 3 + k]
			if _at[i] == p:
				mine = i
			elif _at[i] == q:
				its = i
		if its >= 0:
			out[mine] = its
		elif not out.has(mine):
			out[mine] = -1
	var far := _place[p].distance_to(_place[q])
	for i: int in out:
		if out[i] >= 0:
			continue
		var least := INF
		for j: int in there:
			var jump := uv[i].distance_to(uv[j])
			if jump > maxf(far * 1.5, 0.002) or n[i].dot(n[j]) < 0.5:
				continue
			var how := jump + 1.0 - n[i].dot(n[j])
			if how < least:
				least = how
				out[i] = j
	return out


func _move(p: int, q: int) -> void:
	var swap := _swaps(p, q)
	for k in 11:
		_sum[q * 11 + k] += _sum[p * 11 + k]
	for t in _tris[p]:
		var goes := false
		for k in 3:
			goes = goes or _at[idx[t * 3 + k]] == q
		if goes:
			_dead[t] = 1
			count -= 1
			for k in 3:
				var r := _at[idx[t * 3 + k]]
				if r != p:
					var left := _tris[r]
					left.remove_at(left.find(t))
					_tris[r] = left
		else:
			for k in 3:
				if _at[idx[t * 3 + k]] == p:
					idx[t * 3 + k] = swap[idx[t * 3 + k]]
			_tris[q].append(t)
	_tris[p] = PackedInt32Array()


## What is left, three numbers for each triangle, without those that hang together and are
## smaller than that.
func done(small := 0.0) -> PackedInt32Array:
	var out := PackedInt32Array()
	var root := PackedInt32Array()
	if small > 0.0:
		root = _together(small)
	for t in idx.size() / 3:
		if not _dead[t] and (small <= 0.0 or root[_at[idx[t * 3]]] == 1):
			out.append_array(PackedInt32Array([idx[t * 3], idx[t * 3 + 1], idx[t * 3 + 2]]))
	return out


## For each place, whether the piece it belongs to is as large as that.
func _together(small: float) -> PackedInt32Array:
	var large := PackedInt32Array()
	large.resize(_place.size())
	large.fill(-1)
	for p in _place.size():
		if large[p] >= 0 or _tris[p].is_empty():
			continue
		var those := PackedInt32Array([p])
		large[p] = 0
		var box := AABB(_place[p], Vector3.ZERO)
		var i := 0
		while i < those.size():
			for t in _tris[those[i]]:
				for k in 3:
					var q := _at[idx[t * 3 + k]]
					if large[q] < 0:
						large[q] = 0
						those.append(q)
						box = box.expand(_place[q])
			i += 1
		if box.size.length() >= small:
			for q in those:
				large[q] = 1
	return large
