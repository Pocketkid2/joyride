class_name HideoutView
extends Node3D
## The garage on the northeast coast as one sees it: a block of concrete with a steel door, and above
## that a lamp for every race and every challenge, which burns once one has done it. What is
## behind the door is only there for whoever comes near.

const SEEN := 1400.0 ## metres from which on there is nothing to be seen of it
const NEAR := 90.0 ## and from which on one can look inside
const EVERY := 0.3
const ROLLS := 2.2 ## seconds that the door takes
const PANELS := 5
const LAMPS := 0.235 ## metres from one lamp to the next
const STEEL := Color("565d60")
const RED := Color("a8281f")
const LIT := Color("a24d08") ## what glows does so at night with almost three times its color
const ALL_LIT := Color("1c9648")
const OUT := Color("23282a")

var client: GameClient
var plan: Island
var _shell: MeshInstance3D
var _inside: MeshInstance3D
var _row: MeshInstance3D
var _door := Node3D.new()
var _panels: Array[Node3D] = []
var _light: OmniLight3D
var _ajar := 0.0
var _wide := false
var _due := 0.0
var _burn: Array[bool] = [] ## as the lamps are drawn
var _all := false


func _init(p_client: GameClient) -> void:
	client = p_client
	plan = client.plan
	Hideout.open(plan, false)


func _ready() -> void:
	transform = Hideout.frame()
	_light = OmniLight3D.new()
	_light.light_color = Color("eef4ff")
	_light.omni_range = 11.0
	_light.light_energy = 1.1
	_light.light_specular = 0.6
	_light.position = Vector3(0, Hideout.ROOM - 0.5, 0.3)
	_light.visible = false
	add_child(_light)
	add_child(_door)


func follow(at: Vector3, delta: float) -> void:
	var to := float(Hideout.is_open(plan))
	if _ajar != to:
		_ajar = move_toward(_ajar, to, delta / ROLLS)
		_place()
	_due -= delta
	if _due > 0.0:
		return
	_due = EVERY
	var off := Vector2(at.x - Hideout.PLACE.x, at.z - Hideout.PLACE.z).length()
	if off > SEEN:
		if _shell != null:
			for n: Node in [_shell, _row]:
				n.queue_free()
			_shell = null
			_row = null
			_burn = []
		return
	if _shell == null:
		_shell = _hang(_outside())
	_lamps()
	var near := off < NEAR * (1.15 if _inside != null else 1.0)
	if near and _inside == null:
		_inside = _hang(_room())
		for k in PANELS:
			var kit := _kit()
			HomeView._panel(kit, Hideout.DOOR.x + 0.03, Hideout.DOOR.y / PANELS, k, STEEL)
			var p := _hang(kit, _door)
			_panels.append(p)
		_place()
	elif not near and _inside != null:
		_inside.queue_free()
		_inside = null
		for p in _panels:
			p.queue_free()
		_panels.clear()
	_light.visible = near and (_ajar > 0.0 or Hideout.holds(at, 0.3) or Hideout.holds(client.state.pos))
	var layer := WorldView.layer_at(off - 15.0)
	for n: MeshInstance3D in [_shell, _row]:
		n.layers = layer


## The server has opened it, or shut it.
func swing(wide_open: bool) -> void:
	Hideout.open(plan, wide_open)
	if wide_open == _wide: # where the server is part of the same game it has moved the door already
		return
	_wide = wide_open
	client.sfx.at("truck_%s_%d" % ["open" if wide_open else "shut", randi_range(1, 2)], Hideout.at(Vector3(0, 1.5, -Hideout.HALF.y)), 2.0, 0.5)


## Of each race and challenge whether I have done it, in the order in which there are lamps for them.
static func done(offers: Dictionary) -> Array[bool]:
	var out: Array[bool] = []
	var ids := offers.keys()
	ids.sort()
	for id: int in ids:
		var o: JobOffer = offers[id]
		if o.group == JobOffer.RACE or o.group == JobOffer.CHALLENGE:
			out.append(o.done >= o.of if o.of > 0 else o.medal > 0)
	return out


func _place() -> void:
	if _panels.is_empty():
		return
	var each := Hideout.DOOR.y / PANELS
	var up := smoothstep(0.0, 1.0, _ajar) * (Hideout.DOOR.y + 0.06)
	var top := minf(Hideout.DOOR.y + 0.2, Hideout.ROOM - 0.06)
	for k in PANELS:
		var low := HomeView._rail(k * each + up, top)
		var high := HomeView._rail((k + 1) * each + up, top)
		var along := (high - low).normalized()
		var mid := (low + high) * 0.5
		_panels[k].transform = Transform3D(Basis(Vector3.RIGHT, Vector3(0, along.y, along.x), Vector3(0, -along.x, along.y)), Vector3(0, mid.y, -Hideout.HALF.y + Hideout.WALL * 0.5 + mid.x))


# ------------------------------------------------------------ what it is made of

func _kit() -> HouseKit:
	var b := HouseKit.new(plan, 0)
	b._t = Transform3D.IDENTITY
	b._id = 0.37
	return b


func _hang(b: HouseKit, on: Node3D = self) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = MeshKit.to_mesh(b.k.arrays(), Looks.material("building"))
	on.add_child(m)
	return m


## The lamps are a mesh of their own, which is made again whenever one more of them burns.
func _lamps() -> void:
	var burn := done(client.offers)
	if client.secret:
		burn.fill(true)
	if _row != null and burn == _burn and _all == client.secret:
		return
	_burn = burn
	_all = client.secret
	if _row != null:
		_row.queue_free()
	var b := _kit()
	var y := Hideout.DOOR.y + 0.62
	var z := -Hideout.HALF.y - 0.07
	b._mat(HouseKit.PLASTER)
	b.k.tag.y = 0.0
	b._slab(Vector3(0, y, z + 0.03), Vector3(maxf(burn.size(), 1) * LAMPS * 0.5 + 0.12, 0.17, 0.05), Color("2b2f33"))
	for k in burn.size():
		var x := -(k - (burn.size() - 1) * 0.5) * LAMPS # from the left, for whoever stands before it
		var col := (ALL_LIT if _all else LIT) if burn[k] else OUT
		b._mat(HouseKit.PLASTER)
		b.k.tag.y = 0.0
		b.k.column(Transform3D(Basis(Vector3.RIGHT, Vector3.FORWARD, Vector3.UP), Vector3(x, y, z - 0.02)), 0.085, 0.08, 0.02, 12, Color("8b9090"))
		b._mat(HouseKit.GLOW if burn[k] else HouseKit.GLASS)
		b.k.column(Transform3D(Basis(Vector3.RIGHT, Vector3.FORWARD, Vector3.UP), Vector3(x, y, z - 0.035)), 0.066, 0.045, 0.035, 12, col)
	_row = _hang(b)


func _outside() -> HouseKit:
	var b := _kit()
	var h := Hideout.HALF
	var high := Hideout.HIGH
	var concrete := HouseKit._c("9a9890")
	var d := Hideout.DOOR
	b._mat(HouseKit.CONCRETE)
	b._ring_with_gap(h.x, h.y, -0.6, high, 0.0, concrete, 0.0, 0.0, d.x, 0.0, d.y)
	# The threshold, and how thick the wall is round the door.
	var back := -h.y + Hideout.WALL
	for s: float in [-1.0, 1.0]:
		var x := s * d.x
		b._quad(Vector3(x, 0, -h.y if s < 0.0 else back), Vector3(x, 0, back if s < 0.0 else -h.y), Vector3(x, d.y, back if s < 0.0 else -h.y), Vector3(x, d.y, -h.y if s < 0.0 else back), concrete.darkened(0.25), Vector2(0, 0), Vector2(0.3, 0), Vector2(0.3, d.y), Vector2(0, d.y))
	b._quad(Vector3(-d.x, d.y, -h.y), Vector3(d.x, d.y, -h.y), Vector3(d.x, d.y, back), Vector3(-d.x, d.y, back), concrete.darkened(0.35))
	# The roof: a slab that reaches out over the door, with what a building has up there.
	var slab := concrete.darkened(0.12)
	b._slab(Vector3(0, high + 0.16, -0.45), Vector3(h.x + 0.25, 0.16, h.y + 0.7), slab)
	b._mat(HouseKit.PLASTER)
	b.k.tag.y = 0.0
	for s: float in [-1.0, 1.0]:
		b._box(Vector3(s * 3.4, high + 0.62, 3.2), Vector3(0.55, 0.3, 0.55), HouseKit._c("8b9090"))
		for m in 4:
			b._slab(Vector3(s * 3.4, high + 0.42 + m * 0.13, 2.63), Vector3(0.47, 0.012, 0.03), HouseKit._c("3d4244"))
	b.k.column(Transform3D(Basis.IDENTITY, Vector3(-4.6, high + 0.3, 5.9)), 0.035, 0.02, 3.4, 6, HouseKit._c("8b9090"))
	# Piers along the sides and the back.
	b._mat(HouseKit.CONCRETE)
	for m in 4:
		var z := lerpf(-h.y + 0.5, h.y - 0.5, m / 3.0)
		for s: float in [-1.0, 1.0]:
			b._box(Vector3(s * (h.x + 0.1), high * 0.5 - 0.2, z), Vector3(0.12, high * 0.5 + 0.2, 0.28), slab)
	for m in 3:
		b._box(Vector3((m - 1) * 4.0, high * 0.5 - 0.2, h.y + 0.1), Vector3(0.28, high * 0.5 + 0.2, 0.12), slab)
	# A frame of steel round the door, and posts that nobody drives through.
	b._mat(HouseKit.PLASTER)
	b.k.tag.y = 0.0
	var iron := HouseKit._c("3d4244")
	for s: float in [-1.0, 1.0]:
		b._box(Vector3(s * (d.x + 0.09), d.y * 0.5, -h.y - 0.03), Vector3(0.09, d.y * 0.5, 0.06), iron)
	b._slab(Vector3(0, d.y + 0.11, -h.y - 0.03), Vector3(d.x + 0.18, 0.11, 0.06), iron)
	# The way to the road.
	b._mat(HouseKit.CONCRETE)
	var n := 14
	var half := d.x + 0.3
	var to := Hideout.frame().affine_inverse()
	var line: Array[PackedVector3Array] = []
	for m in n + 1:
		var z := -h.y - Hideout.DRIVE * m / n
		var row := PackedVector3Array()
		for x: float in [-half, -half * 0.33, half * 0.33, half]:
			var p := Hideout.at(Vector3(x, 0, z))
			p.y = plan.ground(p.x, p.z).x + (0.035 if m < n else -0.02)
			row.append(to * p)
		line.append(row)
	for p in 4:
		line[0][p].y = maxf(line[0][p].y, -0.005)
	var pale := HouseKit._c("a9a79d")
	for m in n:
		for p in 3:
			var q: Array[Vector3] = [line[m][p], line[m][p + 1], line[m + 1][p + 1], line[m + 1][p]]
			b._quad(q[0], q[1], q[2], q[3], pale, Vector2(q[0].x, q[0].z), Vector2(q[1].x, q[1].z), Vector2(q[2].x, q[2].z), Vector2(q[3].x, q[3].z))
	return b


## A wall of the room, seen from in there.
static func _within(b: HouseKit, from: Vector2, to: Vector2, y0: float, y1: float, col: Color) -> void:
	b._wall(to, from, y0, y1, 0.0, col)


func _room() -> HouseKit:
	var b := _kit()
	b._id = HomeKit.LIVED_IN
	var x := Hideout.HALF.x - Hideout.WALL
	var z := Hideout.HALF.y - Hideout.WALL
	var high := Hideout.ROOM
	var d := Hideout.DOOR
	var dark := Color("34393d")
	# The floor is grey resin, with a disc in it on which the car stands.
	b._mat(HouseKit.PLASTER, HouseKit.INDOORS)
	b._flat(x, z + 0.15, 0.004, Color("4a4f52"))
	b._quad(Vector3(-d.x, 0.004, -z), Vector3(d.x, 0.004, -z), Vector3(d.x, 0.004, -Hideout.HALF.y), Vector3(-d.x, 0.004, -Hideout.HALF.y), Color("4a4f52"))
	_disc(b, Hideout.CAR, 2.92, 0.010, Color("25292b"))
	b._mat(HouseKit.GLOW)
	_hoop(b, Hideout.CAR, 2.86, 2.92, 0.016, Color("9c3a0a"))
	# The walls: dark, with a red band, and light along their foot.
	b._mat(HouseKit.PLASTER, HouseKit.INDOORS)
	_within(b, Vector2(-x, z), Vector2(x, z), 0.0, high, dark)
	for s: float in [-1.0, 1.0]:
		_within(b, Vector2(s * x, z * s), Vector2(s * x, -z * s), 0.0, high, dark)
		_within(b, Vector2(x if s > 0.0 else -d.x, -z), Vector2(d.x if s > 0.0 else -x, -z), 0.0, high, dark)
		_within(b, Vector2(s * (x - 0.012), z * s), Vector2(s * (x - 0.012), -z * s), 2.55, 2.75, RED)
	_within(b, Vector2(d.x, -z), Vector2(-d.x, -z), d.y, high, dark)
	_within(b, Vector2(-x, z - 0.012), Vector2(x, z - 0.012), 2.55, 2.75, RED)
	b._quad(Vector3(-x, high, -z), Vector3(x, high, -z), Vector3(x, high, z), Vector3(-x, high, z), Color("1f2325"))
	b._mat(HouseKit.GLOW)
	for s: float in [-1.0, 1.0]:
		b._slab(Vector3(s * (x - 0.03), 0.07, 0), Vector3(0.02, 0.015, z - 0.1), Color("cfe6ff"))
	# Lamps in hexagons under the ceiling.
	var side := 1.05
	for row in 3:
		for m in 3:
			var at := Vector3((row - 1) * side * 1.5, high - 0.12, (m - 1) * side * sqrt(3.0) + (side * sqrt(3.0) * 0.5 if row % 2 == 1 else 0.0) - 0.2)
			if row % 2 == 1 and m == 2:
				continue
			for c in 6:
				var a := Vector2.from_angle(TAU * c / 6.0) * side
				var e := Vector2.from_angle(TAU * (c + 1) / 6.0) * side
				_tube(b, at + Vector3(a.x, 0, a.y), at + Vector3(e.x, 0, e.y), 0.028, Color("f6fbff"))
	# On the wall behind it a bird with a tail of fire, and its name.
	_bird(b, Vector3(0, 2.0, z - 0.03), 1.0)
	FieldKit._words(b, "FIRETAIL", Vector3(0, 0.85, z - 0.03), 0.42, Color("fff3df"))
	_furniture(b)
	return b


func _furniture(b: HouseKit) -> void:
	b._chance = 3
	b._mat(HouseKit.PLASTER, HouseKit.INDOORS)
	b._tools(Hideout.BENCH[0], Hideout.BENCH[1], RED)
	# Chests with drawers.
	b._mat(HouseKit.PLASTER, HouseKit.INDOORS)
	var at := Hideout.CHESTS[0]
	var half := Hideout.CHESTS[1]
	for m in 2:
		var mid := at + Vector3(0, 0.04, (m - 0.5) * half.z)
		b._box(mid, Vector3(half.x, half.y - 0.04, half.z * 0.5 - 0.015), RED)
		for q in 6:
			b._slab(mid + Vector3(-half.x - 0.006, -0.46 + q * 0.17, 0), Vector3(0.008, 0.07, half.z * 0.5 - 0.06), RED.darkened(0.2))
			b._slab(mid + Vector3(-half.x - 0.02, -0.41 + q * 0.17, 0), Vector3(0.008, 0.009, half.z * 0.5 - 0.1), HouseKit._c("b0b4b4"))
		for s: float in [-1.0, 1.0]:
			b._box(Vector3(at.x, 0.05, mid.z + s * (half.z * 0.5 - 0.1)), Vector3(half.x - 0.05, 0.05, 0.04), HouseKit._c("1c2022"))
	# Bottles of gas in a rack.
	at = Hideout.BOTTLES[0]
	half = Hideout.BOTTLES[1]
	for m in 6:
		var p := Vector3(at.x - 0.03, 0.0, at.z + (m - 2.5) * 0.47)
		var col := [HouseKit._c("f4f4ee"), HouseKit._c("2f5fb0")][m % 2] as Color
		b.k.column(Transform3D(Basis.IDENTITY, p), 0.19, 0.19, 1.28, 12, col, false)
		b.k.column(Transform3D(Basis.IDENTITY, p + Vector3(0, 1.28, 0)), 0.19, 0.06, 0.16, 12, col, false)
		b.k.column(Transform3D(Basis.IDENTITY, p + Vector3(0, 1.44, 0)), 0.045, 0.045, 0.12, 8, HouseKit._c("9da3a4"))
	for y: float in [0.5, 1.05]:
		b._slab(Vector3(at.x + half.x - 0.19, y, at.z), Vector3(0.012, 0.035, half.z), HouseKit._c("e9b51c"))
	# Tires, two piles of them.
	at = Hideout.TIRES[0]
	for p: float in [-0.45, 0.45]:
		for m in 5:
			var mid := Vector3(at.x + (m % 2) * 0.02, m * 0.25, at.z + p)
			b.k.column(Transform3D(Basis(Vector3.UP, m * 0.7), mid), 0.36, 0.36, 0.235, 14, HouseKit._c("15181a"))
			b.k.column(Transform3D(Basis(Vector3.UP, m * 0.7), mid + Vector3(0, 0.236, 0)), 0.235, 0.22, 0.008, 12, HouseKit._c("9da3a4"))
	# The rails that the door runs in.
	for s: float in [-1.0, 1.0]:
		var rail := Vector3(s * (Hideout.DOOR.x + 0.06), 0, 0)
		b._box(rail + Vector3(0, (Hideout.DOOR.y + 0.1) * 0.5, -Hideout.HALF.y + 0.2), Vector3(0.03, (Hideout.DOOR.y + 0.1) * 0.5, 0.05), HouseKit._c("8b9090"))
		b._slab(rail + Vector3(0, Hideout.DOOR.y + 0.22, -Hideout.HALF.y + 2.1), Vector3(0.03, 0.03, 1.6), HouseKit._c("8b9090"))


static func _disc(b: HouseKit, at: Vector3, r: float, y: float, col: Color) -> void:
	for m in 40:
		var a := Vector2.from_angle(TAU * m / 40.0) * r
		var e := Vector2.from_angle(TAU * (m + 1) / 40.0) * r
		b.k.tri(Vector3(at.x, y, at.z), Vector3(at.x + e.x, y, at.z + e.y), Vector3(at.x + a.x, y, at.z + a.y), col)


static func _hoop(b: HouseKit, at: Vector3, r0: float, r1: float, y: float, col: Color) -> void:
	for m in 48:
		var a := Vector2.from_angle(TAU * m / 48.0)
		var e := Vector2.from_angle(TAU * (m + 1) / 48.0)
		b.k.quad(Vector3(at.x + a.x * r0, y, at.z + a.y * r0), Vector3(at.x + e.x * r0, y, at.z + e.y * r0), Vector3(at.x + e.x * r1, y, at.z + e.y * r1), Vector3(at.x + a.x * r1, y, at.z + a.y * r1), col)
		b.k.quad(Vector3(at.x + a.x * r1, y, at.z + a.y * r1), Vector3(at.x + e.x * r1, y, at.z + e.y * r1), Vector3(at.x + e.x * r0, y, at.z + e.y * r0), Vector3(at.x + a.x * r0, y, at.z + a.y * r0), col)


static func _tube(b: HouseKit, from: Vector3, to: Vector3, r: float, col: Color) -> void:
	var way := (to - from).normalized()
	b.k.box(Transform3D(Basis(way, Vector3.UP, way.cross(Vector3.UP)), (from + to) * 0.5), Vector3(from.distance_to(to) * 0.5, r, r), col)


## A small bird that flies up to the left, with the long red tail it is called after.
static func _bird(b: HouseKit, at: Vector3, big: float) -> void:
	var shape := func(p: PackedVector2Array, col: Color, z: float) -> void:
		for t in Geometry2D.triangulate_polygon(p).size() / 3:
			var i := Geometry2D.triangulate_polygon(p)
			var q: Array[Vector3] = []
			for m in 3: # it is looked at from where z is less, so that left is where x is more
				var c := p[i[t * 3 + m]]
				q.append(at + Vector3(-c.x * big, c.y * big, -z))
			if (q[1] - q[0]).cross(q[2] - q[0]).z > 0.0:
				q.reverse()
			b.k.tri(q[0], q[1], q[2], col)
	b._mat(HouseKit.GLOW)
	shape.call(PackedVector2Array([Vector2(0.10, -0.10), Vector2(0.55, -0.30), Vector2(1.25, -0.70), Vector2(0.95, -0.62), Vector2(1.05, -0.78), Vector2(0.72, -0.60), Vector2(0.70, -0.74), Vector2(0.35, -0.42), Vector2(0.0, -0.20)]), Color("9c2008"), 0.0)
	shape.call(PackedVector2Array([Vector2(0.10, -0.12), Vector2(0.50, -0.32), Vector2(0.92, -0.56), Vector2(0.40, -0.38), Vector2(0.03, -0.18)]), Color("a8500a"), 0.004)
	shape.call(PackedVector2Array([Vector2(-0.98, 0.34), Vector2(-0.78, 0.36), Vector2(-0.66, 0.44), Vector2(-0.50, 0.42), Vector2(-0.38, 0.30), Vector2(-0.10, 0.16), Vector2(0.16, -0.02), Vector2(0.12, -0.14), Vector2(-0.05, -0.20), Vector2(-0.34, -0.12), Vector2(-0.56, 0.06), Vector2(-0.68, 0.24), Vector2(-0.80, 0.29)]), Color("e9eef2"), 0.008)
	shape.call(PackedVector2Array([Vector2(-0.30, 0.22), Vector2(0.02, 0.62), Vector2(0.52, 0.92), Vector2(0.44, 0.70), Vector2(0.60, 0.70), Vector2(0.44, 0.50), Vector2(0.50, 0.44), Vector2(0.30, 0.28), Vector2(0.06, 0.08)]), Color("b9c6cf"), 0.012)
