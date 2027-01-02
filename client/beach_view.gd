class_name BeachView
extends Node3D
## What people have brought to the public beaches: umbrellas, towels, low chairs, coolers, bags and
## boards, the nets, and the ball that goes over them. Where all of it is comes with the island, see
## Sands. It is light: whatever drives across the sand takes it along, and once everybody has left
## it is back in its place. Only the eye is told; on the server there is nothing but the people.

const NEAR := 320.0 ## metres from the sand within which one sees the small things
const FAR := 1500.0 ## and the umbrellas and towels
const BACK := 50.0 ## seconds until something is back where it was, and only if nobody is there
const ALONE := 80.0
const PASS := 1.3 ## seconds from one player's hands to the next one's
const FALLS := 9.81
const SMALL: Array[int] = [Sands.COOLER, Sands.BAG, Sands.CASTLE, Sands.NET, Sands.BOARD, Sands.CHAIR]
const LIGHT: Array[int] = [Sands.UMBRELLA, Sands.TOWEL, Sands.CHAIR, Sands.COOLER, Sands.BAG, Sands.BOARD]
const TALL := {Sands.UMBRELLA: 2.0, Sands.TOWEL: 0.1, Sands.CHAIR: 0.5, Sands.COOLER: 0.4, Sands.BAG: 0.4, Sands.BOARD: 1.4, Sands.CASTLE: 0.3}

const DYES: Array[Color] = [
	Color("d8372f"), Color("2463ab"), Color("f2b41f"), Color("1f9a94"), Color("ee7a2b"), Color("3a8a46"), Color("20365f"), Color("e0668c"),
	Color("57b4dc"), Color("7d4fa0"), Color("c22749"), Color("f4d84a"), Color("2f6fd0"), Color("8a5a36"), Color("e9ece8"), Color("3c3f44"),
]


class Court:
	var at := Vector3.ZERO ## the middle of the net
	var spots: Array[Vector3] = [] ## the four, in the order in which they touch the ball
	var who: Array[Remote] = [null, null, null, null]
	var ball: MeshInstance3D


class Beach:
	var n := 0
	var node := Node3D.new()
	var many := {} ## kind -> MultiMeshInstance3D
	var rows := PackedInt32Array() ## what lies there and can be moved: its row in Island.sands,
	var which := PackedInt32Array() ## and its number in its MultiMesh
	var base: Array[Transform3D] = []
	var gone := {} ## index in those -> the second from which on it may be back
	var packed := {} ## and what somebody has taken home with them, for the night
	var courts: Array[Court] = []


## Something on its way through the air.
class Loose:
	var b: Beach
	var k := 0
	var kind := 0
	var at := Transform3D.IDENTITY
	var vel := Vector3.ZERO
	var spin := Vector3.ZERO
	var left := 9.0


static var _meshes := {}
static var _folk: Array[Outfit] = [] ## all the shapes that people at a beach have,
static var _made := 0 ## and how many of them, times two, have been made

var client: GameClient
var plan: Island
var _beaches := {} ## number -> Beach
var _loose: Array[Loose] = []
var _time := 0.0
var _due := 0.0


func _init(p_client: GameClient) -> void:
	client = p_client
	plan = client.plan


func follow(eye: Vector3, now: float, cars: Array[Remote], delta: float) -> void:
	_time += delta
	_due -= delta
	if _due <= 0.0:
		_due = 0.35
		_look_round(eye, Day.dark_at(now))
	if _beaches.is_empty():
		return
	_dress()
	for r in cars:
		_drives(r)
	if client.my_car != null:
		_drives(client.my_car)
	_fly(delta)
	for b: Beach in _beaches.values():
		for c in b.courts:
			_play(c, now, eye)


## Makes the people before one gets to where they are, one in each picture: a hundred at once
## would make it stand still for a moment.
func _dress() -> void:
	if _folk.is_empty():
		var seen := {}
		for look in 400:
			for role: int in [Person.BATHER, Person.LIFEGUARD]:
				var o := Outfit.of(role, look)
				if not seen.has(BodyKit.key_of(o, false)):
					seen[BodyKit.key_of(o, false)] = true
					_folk.append(o)
	if _made < _folk.size() * 2:
		BodyKit.mesh_of(_folk[_made >> 1], _made & 1 == 1)
		_made += 1


func _look_round(eye: Vector3, dark: float) -> void:
	for n in plan.beaches.size():
		var far := Vector2(plan.beaches[n][1] - eye.x, plan.beaches[n][2] - eye.z).length() - float(plan.beaches[n][3])
		if far > FAR * 1.1:
			if _beaches.has(n):
				_beaches[n].node.queue_free()
				_loose = _loose.filter(func(l: Loose) -> bool: return l.b != _beaches[n])
				_beaches.erase(n)
			continue
		if not _beaches.has(n):
			if far > FAR:
				continue
			_beaches[n] = _make(n)
		var b: Beach = _beaches[n]
		for kind: int in b.many:
			b.many[kind].visible = far < (NEAR if kind in SMALL else FAR)
		for k: int in b.gone.keys():
			if b.gone[k] < _time and Vector2(b.base[k].origin.x - client.state.pos.x, b.base[k].origin.z - client.state.pos.z).length() > ALONE:
				_put(b, k, b.base[k])
				b.gone.erase(k)
		_pack_up(b, dark)
		for c in b.courts:
			_who_plays(c)


## Towels and umbrellas leave with the people they belong to, and are there again in the morning.
func _pack_up(b: Beach, dark: float) -> void:
	if dark < 0.1 and b.packed.is_empty():
		return
	for k in b.base.size():
		if int(plan.sands[b.rows[k] * Sands.EACH]) == Sands.CASTLE:
			continue
		var at := b.base[k].origin
		var away := dark > Sands.leaves_at(Vector2(at.x, at.z)) + 0.1
		if away and not b.packed.has(k) and not b.gone.has(k):
			b.packed[k] = true
			_put(b, k, Transform3D(Basis.from_scale(Vector3.ONE * 0.001), at - Vector3(0, 2, 0)))
		elif not away and b.packed.has(k):
			b.packed.erase(k)
			_put(b, k, b.base[k])


func _make(n: int) -> Beach:
	var b := Beach.new()
	b.n = n
	add_child(b.node)
	var of := {} # kind -> rows
	var players: Array[Vector3] = []
	for row in Sands.many(plan):
		var at := Sands.at(plan, row)
		if Sands.beach_at(plan, at.x, at.y, 60.0) != n:
			continue
		var kind := int(plan.sands[row * Sands.EACH])
		if kind == Sands.PLAYER:
			players.append(Vector3(at.x, plan.land_y(at.x, at.y), at.y))
		if mesh_of(kind) == null:
			continue
		if not of.has(kind):
			of[kind] = PackedInt32Array()
		of[kind].append(row)
	for kind: int in of:
		var rows: PackedInt32Array = of[kind]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.use_colors = true # without those the corners would have none either
		mm.mesh = mesh_of(kind)
		mm.instance_count = rows.size()
		for i in rows.size():
			var row := rows[i]
			var look := int(plan.sands[row * Sands.EACH + 4])
			var dye := DYES[(look >> 2 if kind == Sands.TOWEL or kind == Sands.CHAIR else look) & 15]
			mm.set_instance_color(i, Color.WHITE)
			mm.set_instance_custom_data(i, Color(dye.r, dye.g, dye.b, float(row * 7 % 5 > 1)))
			var xf := _placed(kind, row)
			mm.set_instance_transform(i, xf)
			if kind == Sands.NET:
				var c := Court.new()
				c.at = xf.origin
				b.courts.append(c)
			else:
				b.rows.append(row)
				b.which.append(i)
				b.base.append(xf)
		var node := MultiMeshInstance3D.new()
		node.multimesh = mm
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if kind == Sands.TOWEL else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		b.node.add_child(node)
		b.many[kind] = node
	for c in b.courts:
		_court(c, players, b)
	return b


## Where something stands or lies, before anybody has run into it.
func _placed(kind: int, row: int) -> Transform3D:
	var at := Sands.at(plan, row)
	var yaw := plan.sands[row * Sands.EACH + 3]
	var p := Vector3(at.x, plan.land_y(at.x, at.y), at.y)
	var turn := Basis(Vector3.UP, yaw)
	match kind:
		Sands.NET: # level, whatever the sand does there
			p.y = Sands.net_y(plan, p, turn.x)
			return Transform3D(turn, p)
		Sands.UMBRELLA:
			return Transform3D(turn * Basis(Vector3.RIGHT, -0.06 - (row * 13 % 7) * 0.02), p)
		Sands.BOARD:
			return Transform3D(turn * Basis(Vector3.RIGHT, 0.14), p)
	return Transform3D(Sands.slope(plan, p) * turn, p)


static func _put(b: Beach, k: int, xf: Transform3D) -> void:
	var kind := int(Island.get_it().sands[b.rows[k] * Sands.EACH])
	(b.many[kind] as MultiMeshInstance3D).multimesh.set_instance_transform(b.which[k], xf)


# ------------------------------------------------------------ whatever comes across

func _drives(r: Remote) -> void:
	if r.vel.length_squared() < 2.0 or r.node == null:
		return
	var n := Sands.beach_at(plan, r.pos.x, r.pos.z, 10.0)
	if n < 0 or not _beaches.has(n):
		return
	var b: Beach = _beaches[n]
	var to_car := r.node.transform.affine_inverse()
	var wide: float = CarDB.HALF_WIDE[r.model] + 0.25
	var long: float = CarDB.HALF_LONG[r.model] + 0.25
	for k in b.base.size():
		if b.gone.has(k) or b.packed.has(k) or b.base[k].origin.distance_squared_to(r.pos) > 90.0:
			continue
		var q := to_car * b.base[k].origin
		if absf(q.x) > wide or absf(q.z) > long or q.y < -1.5 or q.y > 1.5:
			continue
		var speed := r.vel.length()
		_toss(b, k, r.vel * randf_range(0.55, 0.95) + Vector3(0, minf(speed * randf_range(0.12, 0.3), 5.0), 0) + r.node.basis.x * signf(q.x) * minf(speed * 0.18, 3.0), speed)


func blast(at: Vector3, reach: float) -> void:
	var n := Sands.beach_at(plan, at.x, at.z, 20.0)
	if n < 0 or not _beaches.has(n):
		return
	var b: Beach = _beaches[n]
	for k in b.base.size():
		var d := b.base[k].origin - at
		if not b.gone.has(k) and not b.packed.has(k) and d.length() < reach:
			var how := 1.0 - d.length() / reach
			_toss(b, k, (d.normalized() + Vector3(0, 0.9, 0)) * (3.0 + 9.0 * how), 9.0)


func _toss(b: Beach, k: int, vel: Vector3, how: float) -> void:
	var kind := int(plan.sands[b.rows[k] * Sands.EACH])
	b.gone[k] = _time + BACK
	var at := b.base[k].origin + Vector3(0, TALL[kind] * 0.5, 0)
	if kind == Sands.CASTLE:
		_put(b, k, b.base[k] * Transform3D(Basis.from_scale(Vector3(1.15, 0.28, 1.15)), Vector3.ZERO))
		client.fx.puff(at, 0.5, Color("c9ae7c"), 0.9, 1.6, vel * 0.1)
		return
	var l := Loose.new()
	l.b = b
	l.k = k
	l.kind = kind
	l.at = b.base[k]
	l.vel = vel * (0.7 if kind == Sands.TOWEL else 1.0)
	l.spin = Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * minf(how * 0.7, 8.0)
	_loose.append(l)
	if kind != Sands.TOWEL and kind != Sands.BAG:
		client.sfx.bounce(at, minf(how, 9.0))


func _fly(delta: float) -> void:
	for i in range(_loose.size() - 1, -1, -1):
		var l := _loose[i]
		l.left -= delta
		# Cloth and an open umbrella are slowed down by the air.
		var drag := 1.6 if l.kind == Sands.UMBRELLA or l.kind == Sands.TOWEL else 0.25
		l.vel -= l.vel * drag * delta
		l.vel.y -= FALLS * (0.6 if drag > 1.0 else 1.0) * delta
		var mid := l.at * Vector3(0, TALL[l.kind] * 0.5, 0)
		var turn := Basis.IDENTITY
		if l.spin.length_squared() > 0.0001:
			turn = Basis(l.spin.normalized(), l.spin.length() * delta)
		var b := (turn * l.at.basis).orthonormalized()
		mid += l.vel * delta
		# It rests on whichever end of it is the lowest.
		var half: Vector3 = b.y * TALL[l.kind] * 0.5
		var g := plan.ground(mid.x, mid.z, mid.y + 0.8).x + 0.03
		var low := mid.y - absf(half.y) - (0.55 * (1.0 - absf(b.y.y)) if l.kind == Sands.UMBRELLA else 0.14 * (1.0 - absf(b.y.y)))
		if low < g:
			mid.y += g - low
			if l.vel.y < 0.0:
				l.vel.y *= -0.25
			l.vel.x *= exp(-5.0 * delta)
			l.vel.z *= exp(-5.0 * delta)
			l.spin *= exp(-4.0 * delta)
			# What is long lies down.
			if l.kind != Sands.TOWEL and TALL[l.kind] > 0.45:
				var flat := Vector3(b.y.x, 0.0, b.y.z)
				if flat.length_squared() < 0.0001:
					flat = Vector3(0.1, 0, 0)
				var over := b.y.cross(flat.normalized())
				if over.length() > 0.02:
					b = Basis(over.normalized(), minf(over.length() * 4.0 * delta, 0.3)) * b
			elif b.y.y < 0.999:
				var over := b.y.cross(Vector3.UP * (1.0 if b.y.y >= 0.0 else -1.0))
				if over.length() > 0.01:
					b = Basis(over.normalized(), minf(over.length() * 5.0 * delta, 0.3)) * b
		l.at = Transform3D(b, mid - b.y * TALL[l.kind] * 0.5)
		_put(l.b, l.k, l.at)
		if l.left < 0.0 or low < g + 0.02 and l.left < 7.5 and l.vel.length_squared() < 0.02:
			_loose.remove_at(i)


# ------------------------------------------------------------ volleyball

## Whoever plays there touches the ball in turn: one takes it on both arms, and the other plays it
## over the net.
func _court(c: Court, players: Array[Vector3], b: Beach) -> void:
	var near := players.duplicate()
	near.sort_custom(func(p: Vector3, q: Vector3) -> bool: return p.distance_squared_to(c.at) < q.distance_squared_to(c.at))
	near = near.slice(0, 4)
	if near.size() < 4:
		return
	var first: Vector3 = near[0]
	near.sort_custom(func(p: Vector3, q: Vector3) -> bool: return p.distance_squared_to(first) < q.distance_squared_to(first)) # the partner is the nearest one
	c.spots.assign(near)
	var n := MeshInstance3D.new()
	n.mesh = _ball()
	n.visible = false
	b.node.add_child(n)
	c.ball = n


func _who_plays(c: Court) -> void:
	c.who.fill(null)
	if c.spots.is_empty() or c.at.distance_squared_to(client.cam.global_position) > 150.0 * 150.0:
		return
	for r: Remote in client.remotes.values():
		if r.kind == Protocol.PERSON and r.last != null and r.last.rests == Protocol.PLAYS:
			for k in 4:
				if c.spots[k].distance_squared_to(r.pos) < 1.0:
					c.who[k] = r


## Where the ball is when the one with that number has it: on their arms, or above their head.
static func touch(c: Court, k: int) -> Vector3:
	var to := (c.spots[(k + 1) % 4] - c.spots[k]).slide(Vector3.UP).normalized()
	return c.spots[k] + to * (0.42 if k % 2 == 0 else 0.16) + Vector3(0, 0.98 if k % 2 == 0 else 2.08, 0)


static func ball_at(c: Court, seconds: float) -> Vector3:
	var k := int(seconds / PASS) % 4
	var t := fposmod(seconds, PASS)
	var a := touch(c, k)
	var b := touch(c, (k + 1) % 4)
	var p := a.lerp(b, t / PASS)
	p.y = a.y + ((b.y - a.y) / PASS + FALLS * PASS * 0.5) * t - FALLS * 0.5 * t * t
	return p


func _play(c: Court, now: float, _eye: Vector3) -> void:
	if c.ball == null:
		return
	var all := c.who.all(func(r: Remote) -> bool: return r != null and r.last != null and r.last.rests == Protocol.PLAYS and r.alive())
	c.ball.visible = all
	if not all:
		return
	var s := now * NetConfig.TICK_DT
	var at := ball_at(c, s)
	c.ball.position = at
	c.ball.rotation = Vector3(s * 3.0, s * 1.3, 0.0)
	var k := int(s / PASS) % 4
	var t := fposmod(s, PASS)
	for m in 4:
		var r := c.who[m]
		var off := minf(t if m == k else 9.0, PASS - t if m == (k + 1) % 4 else 9.0) # seconds from when they touch it
		var d := at - r.pos - Vector3(0, 1.6, 0)
		var left := clampf(wrapf(atan2(-d.x, -d.z) - r.yaw, -PI, PI), -1.2, 1.2)
		r.plays = Vector4(clampf(1.0 - off / 0.42, 0.0, 1.0), float(m % 2), left, clampf(atan2(d.y, Vector2(d.x, d.z).length()), -0.3, 1.0))


# ------------------------------------------------------------ how all of it looks

static func _ball() -> Mesh:
	if not _meshes.has(&"ball"):
		var k := MeshKit.new()
		for i in 6:
			for j in 10:
				var q := func(a: int, b: int) -> Vector3:
					var up := PI * (a / 6.0 - 0.5)
					var round_ := TAU * b / 10.0
					return Vector3(cos(up) * cos(round_), sin(up), cos(up) * sin(round_)) * 0.106
				k.quad(q.call(i, j + 1), q.call(i, j), q.call(i + 1, j), q.call(i + 1, j + 1), Color("f4f1e6") if (i + j / 2) % 3 != 0 else Color("f0c52e"))
		_meshes[&"ball"] = MeshKit.to_mesh(k.arrays(), Looks.material("prop"))
	return _meshes[&"ball"]


## Null for what is nothing but a place for somebody.
static func mesh_of(kind: int) -> Mesh:
	if _meshes.has(kind):
		return _meshes[kind]
	var k := MeshKit.new()
	match kind:
		Sands.UMBRELLA: _umbrella(k)
		Sands.TOWEL: _towel(k)
		Sands.CHAIR: _chair(k)
		Sands.COOLER: _cooler(k)
		Sands.BAG: _bag(k)
		Sands.BOARD: _board(k)
		Sands.CASTLE: _castle(k)
		Sands.NET: _net(k)
		_: return null
	_meshes[kind] = MeshKit.to_mesh(k.arrays(), Looks.material("beach"))
	return _meshes[kind]


const PLAIN := Color(0.86, 0.86, 0.84, 0.0) ## a corner that keeps its own color: the alpha says so
const CLOTH := Color(1, 1, 1, 1)


static func _own(c: Color) -> Color:
	return Color(c, 0.0)


static func _both(k: MeshKit, a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color, under := 1.0) -> void:
	k.quad(a, b, c, d, col)
	k.quad(d, c, b, a, Color(col.r * under, col.g * under, col.b * under, col.a))


static func _rod(k: MeshKit, a: Vector3, b: Vector3, r: float, col: Color, sides := 5) -> void:
	var y := (b - a).normalized()
	var x := y.cross(Vector3.RIGHT if absf(y.x) < 0.8 else Vector3.UP).normalized()
	k.column(Transform3D(Basis(x, y, x.cross(y)), a), r, r, a.distance_to(b), sides, col)


static func _umbrella(k: MeshKit) -> void:
	_rod(k, Vector3(0, -0.2, 0), Vector3(0, 2.12, 0), 0.019, _own(Color("dcd9d0")), 6)
	var rings: Array[Vector2] = [Vector2(0.03, 2.13), Vector2(0.55, 1.985), Vector2(1.02, 1.72)] # how far out, how high
	for i in 8:
		k.tag1 = Vector2(i % 2, 0)
		var a := Vector3(cos(TAU * i / 8.0), 0, sin(TAU * i / 8.0))
		var b := Vector3(cos(TAU * (i + 1) / 8.0), 0, sin(TAU * (i + 1) / 8.0))
		for m in 2:
			var p := rings[m]
			var q := rings[m + 1]
			_both(k, b * p.x + Vector3(0, p.y, 0), a * p.x + Vector3(0, p.y, 0), a * q.x + Vector3(0, q.y, 0), b * q.x + Vector3(0, q.y, 0), CLOTH, 0.62)
		# The edge hangs down a little.
		var e := rings[2]
		var mid := (a + b) * 0.5 * e.x + Vector3(0, e.y - 0.13, 0)
		_both(k, b * e.x + Vector3(0, e.y, 0), a * e.x + Vector3(0, e.y, 0), a * e.x * 1.005 + Vector3(0, e.y - 0.09, 0), mid, CLOTH, 0.7)
		_both(k, b * e.x + Vector3(0, e.y, 0), mid, b * e.x * 1.005 + Vector3(0, e.y - 0.09, 0), b * e.x + Vector3(0, e.y, 0), CLOTH, 0.7)
	k.tag1 = Vector2.ZERO


static func _towel(k: MeshKit) -> void:
	var at := PackedFloat32Array([-0.90, -0.74, -0.66, -0.60, -0.52, 0.52, 0.60, 0.66, 0.74, 0.90])
	for i in at.size() - 1:
		k.tag1 = Vector2(i % 2, 0)
		var wave := func(m: int) -> float: return 0.018 + 0.010 * (m % 2)
		k.quad(Vector3(-0.46, wave.call(i + 1), at[i + 1]), Vector3(0.46, wave.call(i + 1), at[i + 1]), Vector3(0.46, wave.call(i), at[i]), Vector3(-0.46, wave.call(i), at[i]), CLOTH)
	k.tag1 = Vector2.ZERO
	for side: float in [-1.0, 1.0]: # down to the sand all round
		var a := Vector3(0.46 * side, 0.026, 0.90 * side)
		var b := Vector3(0.46 * side, 0.026, -0.90 * side)
		k.quad(Vector3(a.x, -0.02, a.z), Vector3(b.x, -0.02, b.z), b, a, Color(0.8, 0.8, 0.8, 1))
		a = Vector3(-0.46 * side, 0.026, 0.90 * side)
		b = Vector3(0.46 * side, 0.026, 0.90 * side)
		k.quad(Vector3(a.x, -0.02, a.z), Vector3(b.x, -0.02, b.z), b, a, Color(0.8, 0.8, 0.8, 1))


## Low and folding, leaning back as whoever sits there does, see BodyMoves.rest.
static func _chair(k: MeshKit) -> void:
	var metal := _own(Color("c9ccce"))
	var seat: Array[Vector2] = [Vector2(-0.27, 0.275), Vector2(-0.05, 0.215), Vector2(0.17, 0.185)] # z, y
	var back: Array[Vector2] = [Vector2(0.17, 0.185), Vector2(0.34, 0.52), Vector2(0.50, 0.86)]
	for line: Array[Vector2] in [seat, back]:
		for i in 2:
			k.tag1 = Vector2(float(line == back and i == 1), 0)
			var p := line[i]
			var q := line[i + 1]
			_both(k, Vector3(-0.25, q.y, q.x), Vector3(0.25, q.y, q.x), Vector3(0.25, p.y, p.x), Vector3(-0.25, p.y, p.x), CLOTH, 0.7)
	k.tag1 = Vector2.ZERO
	for x: float in [-0.265, 0.265]:
		for line: Array[Vector2] in [seat, back]:
			for i in 2:
				_rod(k, Vector3(x, line[i].y, line[i].x), Vector3(x, line[i + 1].y, line[i + 1].x), 0.012, metal)
		_rod(k, Vector3(x, 0.0, -0.24), Vector3(x, 0.43, -0.20), 0.012, metal)
		_rod(k, Vector3(x, 0.0, 0.34), Vector3(x, 0.25, -0.22), 0.012, metal)
		_rod(k, Vector3(x, 0.43, -0.20), Vector3(x, 0.45, 0.30), 0.012, metal)
		k.at_box(Vector3(x * 1.06, 0.455, 0.03), Vector3(0.025, 0.012, 0.23), _own(Color("a8763f")))
	for z: float in [-0.24, 0.34]:
		_rod(k, Vector3(-0.265, 0.012, z), Vector3(0.265, 0.012, z), 0.012, metal)


static func _cooler(k: MeshKit) -> void:
	k.at_box(Vector3(0, 0.155, 0), Vector3(0.27, 0.155, 0.165), CLOTH, Vector2(1.06, 1.08))
	k.at_box(Vector3(0, 0.345, 0), Vector3(0.295, 0.035, 0.185), PLAIN, Vector2(0.95, 0.93))
	_rod(k, Vector3(-0.305, 0.20, 0), Vector3(-0.305, 0.43, 0), 0.010, PLAIN, 4)
	_rod(k, Vector3(0.305, 0.20, 0), Vector3(0.305, 0.43, 0), 0.010, PLAIN, 4)
	_rod(k, Vector3(-0.305, 0.43, 0), Vector3(0.305, 0.43, 0), 0.012, PLAIN, 4)


static func _bag(k: MeshKit) -> void:
	k.at_box(Vector3(0, 0.07, 0), Vector3(0.19, 0.07, 0.08), CLOTH, Vector2(1.04, 1.08))
	k.tag1 = Vector2(1, 0)
	k.at_box(Vector3(0, 0.175, 0), Vector3(0.20, 0.035, 0.088), CLOTH, Vector2(1.01, 1.0))
	k.tag1 = Vector2.ZERO
	k.at_box(Vector3(0, 0.265, 0), Vector3(0.203, 0.055, 0.088), CLOTH, Vector2(1.05, 0.55))
	for z: float in [-0.045, 0.045]:
		for side: float in [-1.0, 1.0]:
			_rod(k, Vector3(0.10 * side, 0.30, z), Vector3(0.05 * side, 0.46, z * 1.4), 0.009, _own(Color("d9c7a2")), 4)
		_rod(k, Vector3(-0.05, 0.46, z * 1.4), Vector3(0.05, 0.46, z * 1.4), 0.009, _own(Color("d9c7a2")), 4)


## Stuck in the sand on its tail.
static func _board(k: MeshKit) -> void:
	var half := PackedFloat32Array([0.11, 0.19, 0.235, 0.255, 0.26, 0.25, 0.215, 0.15, 0.07, 0.0])
	for i in half.size() - 1:
		var y0 := -0.22 + 2.05 * i / (half.size() - 1)
		var y1 := -0.22 + 2.05 * (i + 1) / (half.size() - 1)
		var a := half[i]
		var b := half[i + 1]
		var bend := func(y: float) -> float: return -0.07 * pow(maxf(y - 1.1, 0.0), 2.0)
		k.tag1 = Vector2(float(i not in [2, 3, 6]), 0)
		for side: float in [-1.0, 1.0]:
			var z0: float = bend.call(y0)
			var z1: float = bend.call(y1)
			var thick := 0.032
			if side > 0.0:
				k.quad(Vector3(-a, y0, z0), Vector3(0, y0, z0 + thick), Vector3(0, y1, z1 + thick), Vector3(-b, y1, z1), CLOTH)
				k.quad(Vector3(0, y0, z0 + thick), Vector3(a, y0, z0), Vector3(b, y1, z1), Vector3(0, y1, z1 + thick), CLOTH)
			else:
				k.quad(Vector3(0, y0, z0 - thick), Vector3(-a, y0, z0), Vector3(-b, y1, z1), Vector3(0, y1, z1 - thick), CLOTH)
				k.quad(Vector3(a, y0, z0), Vector3(0, y0, z0 - thick), Vector3(0, y1, z1 - thick), Vector3(b, y1, z1), CLOTH)
	k.tag1 = Vector2.ZERO


static func _castle(k: MeshKit) -> void:
	var sand := _own(Color("b99b6a"))
	var dark := _own(Color("a58657"))
	k.column(Transform3D(Basis.IDENTITY, Vector3(0, -0.06, 0)), 0.72, 0.50, 0.16, 10, sand)
	k.at_box(Vector3(0, 0.17, 0), Vector3(0.28, 0.08, 0.28), dark)
	for x: float in [-0.28, 0.28]:
		for z: float in [-0.28, 0.28]:
			k.column(Transform3D(Basis.IDENTITY, Vector3(x, 0.08, z)), 0.10, 0.085, 0.26, 7, sand)
			k.column(Transform3D(Basis.IDENTITY, Vector3(x, 0.34, z)), 0.10, 0.01, 0.12, 7, dark, false)
	k.column(Transform3D(Basis.IDENTITY, Vector3(0, 0.22, 0)), 0.15, 0.13, 0.27, 8, sand)
	k.column(Transform3D(Basis.IDENTITY, Vector3(0, 0.49, 0)), 0.155, 0.01, 0.17, 8, dark, false)
	_rod(k, Vector3(0, 0.60, 0), Vector3(0, 0.86, 0), 0.005, PLAIN, 4)
	_both(k, Vector3(0, 0.76, 0), Vector3(0.13, 0.80, 0), Vector3(0.13, 0.80, 0), Vector3(0, 0.85, 0), CLOTH)


## 2.43 m high at the top, between two posts.
static func _net(k: MeshKit) -> void:
	var w := Sands.NET_HALF
	var string := _own(Color("2b2d30"))
	for y: float in [2.40, 1.46]:
		_both(k, Vector3(-w, y - 0.035, 0), Vector3(w, y - 0.035, 0), Vector3(w, y + 0.035, 0), Vector3(-w, y + 0.035, 0), CLOTH, 0.9)
	var r := 0.006
	var x := -w
	while x <= w + 0.01:
		_both(k, Vector3(x - r, 1.48, 0), Vector3(x + r, 1.48, 0), Vector3(x + r, 2.38, 0), Vector3(x - r, 2.38, 0), string)
		x += 0.17
	for m in range(1, 6):
		var y := 1.46 + m * 0.157
		_both(k, Vector3(-w, y - r, 0), Vector3(w, y - r, 0), Vector3(w, y + r, 0), Vector3(-w, y + r, 0), string)
