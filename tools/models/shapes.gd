extends RefCounted
## How the people of the game move with every slider of Outfit: for each corner of what they wear
## and of their heads how far MakeHuman's body moves there. That is all that is taken from it: what
## people look like stays as it is.

const MakeHuman := preload("res://tools/models/makehuman.gd")
const Avatar := preload("res://tools/models/avatar.gd")
const People := preload("res://tools/models/people.gd")

const CELL := 0.05
const SOFT := 0.0012 ## how far round a place it is looked what moves, squared: on a body
const SOFT_FACE := 0.0001 ## and on a head

## What moves, by the numbers of Outfit.MOVES: so much muscle and weight, and so much of each of its
## sliders. The first ones go down and up from what is usual; of the others half a slider does for
## both ways.
const MOVES: Array[Array] = [
	[0.42, 0.08, {}], # thin
	[0.35, 1.0, {"neck/neck-double-incr": 0.5}], # heavy
	[0.12, 0.5, {}], # without muscles
	[1.0, 0.56, {}], # with a lot of them
	[-1.0, -1.0, {"torso/torso-vshape-decr": 0.9, "hip/hip-scale-horiz-incr": 0.5}], # broad hips
	[-1.0, -1.0, {"torso/torso-vshape-incr": 0.9, "torso/torso-scale-horiz-incr": 0.4}], # broad shoulders
	[-1.0, -1.0, {"head/head-round": 0.6, "head/head-oval": -0.4}],
	[-1.0, -1.0, {"chin/chin-width-incr": 0.7, "chin/chin-bones-incr": 0.5, "head/head-square": 0.3}],
	[-1.0, -1.0, {"chin/chin-height-incr": 0.8, "chin/chin-prominent-incr": 0.5}],
	[-1.0, -1.0, {"cheek/l-cheek-bones-incr": 0.9, "cheek/r-cheek-bones-incr": 0.9}],
	[-1.0, -1.0, {"nose/nose-scale-horiz-incr": 0.8, "nose/nose-flaring-incr": 0.4}],
	[-1.0, -1.0, {"nose/nose-scale-vert-incr": 0.8}],
	[-1.0, -1.0, {"nose/nose-scale-depth-incr": 0.8, "nose/nose-hump-incr": 0.4}],
	[-1.0, -1.0, {"mouth/mouth-scale-horiz-incr": 0.8}],
	[-1.0, -1.0, {"mouth/mouth-lowerlip-volume-incr": 0.9, "mouth/mouth-upperlip-volume-incr": 0.9}],
	[-1.0, -1.0, {"ears/l-ear-scale-incr": 0.8, "ears/r-ear-scale-incr": 0.8}],
]
const OF_BODY := 6 ## so many of them move more than a head
const USUAL: Array[float] = [0.5, 0.55] ## how much muscle women and men have if nobody has said so

var _at: Array[PackedVector3Array] = [] ## of men and women, where each place is as usual
var _moves: Array[Array] = [] ## and how far it goes with each of those
var _cells: Array[Dictionary] = []
var _off: Array[Vector3] = [] ## how much higher their eyes are
var _arm: PackedByteArray
var _ends := [[], []] ## see know_the_line


func _init(folder: String, eyes: Array[Vector3]) -> void:
	var human := MakeHuman.new(folder)
	_arm = human.arms()
	for sex in 2:
		var usual := human.shape(sex == 0, USUAL[1 - sex], 0.5)
		var at := human.fitted(usual, usual)
		_at.append(at)
		_off.append(human.eyes(usual) - eyes[sex])
		var all: Array = []
		for m in MOVES:
			var body: bool = m[0] >= 0.0
			var other := human.shape(sex == 0, m[0] if body else USUAL[1 - sex], m[1] if body else 0.5, m[2])
			var to := human.fitted(other, other if body else usual)
			for i in to.size():
				to[i] -= at[i]
			all.append(to)
		_moves.append(all)
		var cells := {}
		for i in at.size():
			var c := Vector3i((at[i] / CELL).floor())
			if not cells.has(c):
				cells[c] = PackedInt32Array()
			cells[c].append(i)
		_cells.append(cells)


## For each of those moves how far each corner of a piece goes along, and how its light changes.
## `stiff`: all of it goes the same way, as an eye does, each side by itself.
func of(sex: int, p: People.Part, stiff := false) -> Array:
	var at := {} # places that several corners are at
	var known := {} # and which those are
	var place := PackedInt32Array()
	var those := PackedInt32Array() # a corner for each
	for i in p.v.size():
		var key := [Vector3i((p.v[i] * 20000.0).round()), _kind(p, i)]
		if not at.has(key):
			at[key] = those.size()
			those.append(i)
			known[key] = []
		place.append(at[key])
		known[key].append(i)
	var go: Array[PackedVector3Array] = []
	for m in MOVES.size():
		var one := PackedVector3Array()
		one.resize(those.size())
		go.append(one)
	for k in those.size():
		_follow(sex, p.v[those[k]], _kind(p, those[k]), go, k)
	if stiff:
		for m in MOVES.size():
			for side: float in [-1.0, 1.0]:
				var sum := Vector3.ZERO
				var many := 0
				for k in those.size():
					if p.v[those[k]].x * side > 0.0:
						sum += go[m][k]
						many += 1
				for k in those.size():
					if p.v[those[k]].x * side > 0.0:
						go[m][k] = sum / many
	# The light goes by how the surface lies now.
	var was := PackedVector3Array()
	was.resize(those.size())
	_looks(p, place, those, PackedVector3Array(), was)
	var o := []
	for m in MOVES.size():
		var now := PackedVector3Array()
		now.resize(those.size())
		_looks(p, place, those, go[m], now)
		var v := PackedVector3Array()
		var n := PackedVector3Array()
		var most := 0.0
		for i in p.v.size():
			var k := place[i]
			most = maxf(most, go[m][k].length_squared())
			v.append(go[m][k].snappedf(1.0 / 4096.0))
			var turn := Vector3.ZERO
			if was[k].length_squared() > 1e-16 and now[k].length_squared() > 1e-16 and was[k].normalized().dot(now[k].normalized()) > 0.0:
				turn = Quaternion(was[k].normalized(), now[k].normalized()) * p.n[i] - p.n[i]
			n.append(turn.snappedf(1.0 / 64.0))
		for i in _ends[sex].size(): # where a head and a neck meet both have the same light
			var q: Array = _ends[sex][i]
			for j: int in known.get(q[0], []):
				n[j] = q[1][m]
		o.append([_small(v), _small(n)] if most > 0.0003 * 0.0003 else [])
	return o


## Three numbers of two bytes each, as BodyKit reads them.
static func _small(v: PackedVector3Array) -> PackedByteArray:
	var img := Image.create_from_data(v.size(), 1, false, Image.FORMAT_RGBF, v.to_byte_array())
	img.convert(Image.FORMAT_RGBH)
	return img.get_data()


## The corners in which all heads and necks end, and how the light on them changes: that is told
## from the whole head, `bare`, for neither of both goes on there.
func know_the_line(sex: int, bare: People.Part, rows: Array) -> void:
	_ends[sex] = []
	var place := PackedInt32Array()
	var those := PackedInt32Array()
	for i in bare.v.size():
		place.append(i)
		those.append(i)
	var at := {} # (the picture is cut up there, and its two edges are one)
	for i in bare.v.size():
		var key := Vector3i((bare.v[i] * 20000.0).round())
		if at.has(key):
			place[i] = at[key]
		else:
			at[key] = i
	var was := PackedVector3Array()
	was.resize(those.size())
	_looks(bare, place, those, PackedVector3Array(), was)
	var go: Array[PackedVector3Array] = []
	for m in MOVES.size():
		var one := PackedVector3Array()
		one.resize(those.size())
		go.append(one)
	for k in those.size():
		_follow(sex, bare.v[k], -1, go, k)
	var now: Array[PackedVector3Array] = []
	for m in MOVES.size():
		var one := PackedVector3Array()
		one.resize(those.size())
		_looks(bare, place, those, go[m], one)
		now.append(one)
	for row: People.Part in rows:
		for i in row.v.size():
			var turns := PackedVector3Array()
			for m in MOVES.size():
				var sum := Vector3.ZERO
				var all := 0.0
				for k in those.size():
					var d := row.v[i].distance_squared_to(bare.v[k])
					if d < 0.0009 and was[place[k]].length_squared() > 1e-16 and now[m][place[k]].length_squared() > 1e-16:
						var w := 1.0 / (d + 0.000004)
						sum += (now[m][place[k]].normalized() - was[place[k]].normalized()) * w
						all += w
				turns.append((sum / maxf(all, 1e-9)).snappedf(1.0 / 64.0))
			_ends[sex].append([[Vector3i((row.v[i] * 20000.0).round()), -1], turns])


## How a hat goes along: for each move by how much it gets larger from the middle of the head, and how
## far it goes as a whole. Both are told from the head in it.
func of_a_hat(sex: int, skull: People.Part) -> Array:
	var those := PackedVector3Array()
	for q in skull.v:
		if q.y > 1.69:
			those.append(q)
	var go: Array[PackedVector3Array] = []
	for m in MOVES.size():
		var one := PackedVector3Array()
		one.resize(those.size())
		go.append(one)
	for k in those.size():
		_follow(sex, those[k], -1, go, k)
	var o := []
	for m in MOVES.size():
		var by := Vector3.ZERO
		var off := Vector3.ZERO
		for axis in 3:
			var n := float(those.size())
			var x := 0.0
			var y := 0.0
			var xx := 0.0
			var xy := 0.0
			for k in those.size():
				var a := (those[k] - Vector3(0, 1.70, 0))[axis]
				var b := go[m][k][axis]
				x += a
				y += b
				xx += a * a
				xy += a * b
			by[axis] = (n * xy - x * y) / maxf(n * xx - x * x, 1e-9)
			off[axis] = (y - by[axis] * x) / n
		o.append([by, off])
	return o


## What a corner is of: -1 a head or a neck, 0 the trunk or a leg, 1 an arm, 2 cloth that hangs down.
static func _kind(p: People.Part, i: int) -> int:
	if p.limb[i] == Avatar.HEAD or p.v[i].y > 1.47:
		return -1
	if p.v[i].y > 1.25:
		return 3 if not p.limb[i] in [Avatar.ARM_L, Avatar.ARM_R] else 4
	if p.limb[i] in [Avatar.ARM_L, Avatar.ARM_R]:
		return 1
	return 2 if p.stuff[i] in [People.COAT, People.OTHER] and p.v[i].y < 1.12 else 0


func _follow(sex: int, p: Vector3, kind: int, go: Array[PackedVector3Array], k: int) -> void:
	var head := smoothstep(1.47, 1.56, p.y) if kind == -1 else 0.0
	var found := _near(sex, p + _off[sex] * head, 1 if kind == 1 else 0 if kind in [0, 2] else -1, lerpf(SOFT, SOFT_FACE, head))
	for m in (MOVES.size() if kind == -1 else OF_BODY):
		go[m][k] = _mean(_moves[sex][m], found)
	if kind != 2:
		return
	# Cloth hangs down from where somebody is widest.
	var out := Vector3(p.x, 0, p.z).normalized()
	for up: float in [0.04, 0.08, 0.12]:
		var higher := _near(sex, p + Vector3(0, up, 0), 0, SOFT)
		for m in OF_BODY:
			var by := _mean(_moves[sex][m], higher)
			if by.dot(out) > go[m][k].dot(out):
				go[m][k] = Vector3(by.x, go[m][k].y, by.z)


## The places of MakeHuman's body round one, and how much each counts.
func _near(sex: int, p: Vector3, arm: int, soft: float) -> Array:
	var c := Vector3i((p / CELL).floor())
	var which := PackedInt32Array()
	var far := PackedFloat32Array()
	var least := 9.0
	var at := _at[sex]
	var cells := _cells[sex]
	for r in range(1, 4): # (a shirt may stand off further than one step)
		for x in range(-r, r + 1):
			for y in range(-r, r + 1):
				for z in range(-r, r + 1):
					var cell := c + Vector3i(x, y, z)
					if maxi(absi(x), maxi(absi(y), absi(z))) < r and r > 1 or not cells.has(cell):
						continue
					for j: int in cells[cell]:
						if arm >= 0 and _arm[j] != arm:
							continue
						var d := p.distance_squared_to(at[j])
						if d < least + 6.0 * soft:
							which.append(j)
							far.append(d)
							least = minf(least, d)
		if least <= (r * CELL) * (r * CELL):
			break
	var much := PackedFloat32Array()
	var all := 0.0
	for d in far: # (what is far from all of it goes with what is nearest)
		var e := exp(-(d - least) / soft)
		much.append(e)
		all += e
	return [which, much, all]


static func _mean(of_: PackedVector3Array, found: Array) -> Vector3:
	if found[2] < 1e-8:
		return Vector3.ZERO
	var sum := Vector3.ZERO
	var which: PackedInt32Array = found[0]
	var much: PackedFloat32Array = found[1]
	for k in which.size():
		sum += of_[which[k]] * much[k]
	return sum / found[2]


static func _looks(p: People.Part, place: PackedInt32Array, those: PackedInt32Array, go: PackedVector3Array, into: PackedVector3Array) -> void:
	for t in range(0, p.idx.size(), 3):
		var a := place[p.idx[t]]
		var b := place[p.idx[t + 1]]
		var c := place[p.idx[t + 2]]
		var pa := p.v[those[a]]
		var pb := p.v[those[b]]
		var pc := p.v[those[c]]
		if not go.is_empty():
			pa += go[a]
			pb += go[b]
			pc += go[c]
		var side := (pc - pa).cross(pb - pa)
		into[a] += side
		into[b] += side
		into[c] += side
