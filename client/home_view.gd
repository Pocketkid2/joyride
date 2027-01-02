class_name HomeView
extends Node3D
## What moves at the homes one can go into, and what changes there: the front door, the door of the garage,
## the sign that says it is for sale, and a lamp for whoever is inside. The rest of them is drawn with
## the other houses, see HouseKit.hollow and HomeKit.

const EVERY := 0.4
const SIGNS := 220.0 ## metres from which on there is a sign
const SWINGS := 0.5 ## seconds that a front door takes
const ROLLS := 1.7 ## and that of a garage
const WIDE_OPEN := 1.5 ## radians
const PANELS := 4 ## that the door of a garage is made of
const BEND := 0.32 ## metres, the curve of the rails it runs in
const RED := Color("b8322b")


class Front: # of one home
	var home: Homes.Home
	var node := Node3D.new()
	var leaves: Array[Node3D] = [] ## they hang on their hinges
	var panels: Array[Node3D] = []
	var board: Node3D
	var ajar := PackedFloat32Array([0.0, 0.0]) ## how far either door is open


var client: GameClient
var plan: Island
var _fronts := {} ## number of a home -> Front
var _moving := {} ## those of which a door moves
var _lamp: OmniLight3D
var _due := 0.0


func _init(p_client: GameClient) -> void:
	client = p_client
	plan = client.plan


func _ready() -> void:
	_lamp = OmniLight3D.new()
	_lamp.light_color = Color("fff1d8")
	_lamp.omni_range = 8.0
	_lamp.light_energy = 0.7
	_lamp.light_specular = 0.0
	_lamp.visible = false
	add_child(_lamp)


func follow(at: Vector3, dark: float, delta: float) -> void:
	for n: int in _moving.keys():
		if not _fronts.has(n) or _move(_fronts[n], delta):
			_moving.erase(n)
	_due -= delta
	if _due > 0.0:
		return
	_due = EVERY
	var reach := Settings.NEAR[Settings.detail] + TileBuilder.SIZE[TileBuilder.NEAR]
	for h in plan.homes:
		var d := Vector2(h.x - at.x, h.z - at.z).length()
		if d < reach:
			if not _fronts.has(h.n):
				_make(h)
			_board(_fronts[h.n], d < SIGNS and client.homes.get(h.n, 0) == Homes.FOR_SALE)
		elif d > reach * 1.2 and _fronts.has(h.n):
			_fronts[h.n].node.queue_free()
			_fronts.erase(h.n)
	_light(dark)


## In the room one is in, where its lamp hangs.
func _light(dark: float) -> void:
	_lamp.visible = false
	if dark < 0.2 or Settings.effects == 0:
		return
	var here := client.state.pos
	var h := plan.home_at(here)
	if h == null:
		return
	if h.in_garage(here):
		_lamp.position = h.at(h.garage_middle() + Vector3(0, h.garage[5] - h.garage[4] - 0.4, 0))
		_lamp.visible = true
		return
	var q := h.to(here)
	for r in range(0, h.rooms.size(), 6):
		if q.x > h.rooms[r + 2] and q.x < h.rooms[r + 3] and q.z > h.rooms[r + 4] and q.z < h.rooms[r + 5] and roundi(q.y / h.each) == int(h.rooms[r + 1]):
			_lamp.position = h.at(Vector3((h.rooms[r + 2] + h.rooms[r + 3]) * 0.5, (h.rooms[r + 1] + 1.0) * h.each - 0.5, (h.rooms[r + 4] + h.rooms[r + 5]) * 0.5))
			_lamp.visible = true
			return


## A door is open from now on, or shut.
func swing(n: int, which: int, wide_open: bool, heard := true) -> void:
	var h := plan.homes[n]
	Homes.open(plan, h, which, wide_open)
	if not _fronts.has(n):
		return
	_moving[n] = true
	if not heard:
		return
	if which == Homes.DOOR:
		client.sfx.at("%s_%d" % ["door_open" if wide_open else "door_shut", randi_range(1, 3)], h.at(Vector3(h.door.x, 1.0, -h.hz)), -4.0, 0.8)
	else:
		client.sfx.at("truck_%s_%d" % ["open" if wide_open else "shut", randi_range(1, 2)], h.at(Vector3(h.roll.x, h.garage[4] + 1.5, h.garage[2])), 0.0, 0.62)


## True once nothing of it moves any more.
func _move(f: Front, delta: float) -> bool:
	var rests := true
	for which in 2:
		var to := 1.0 if Homes.is_open(plan, f.home, which) else 0.0
		if f.ajar[which] != to:
			f.ajar[which] = move_toward(f.ajar[which], to, delta / (SWINGS if which == Homes.DOOR else ROLLS))
			rests = rests and f.ajar[which] == to
			_place(f, which)
	return rests


func _place(f: Front, which: int) -> void:
	var a := f.ajar[which]
	if which == Homes.DOOR:
		for k in f.leaves.size():
			f.leaves[k].rotation.y = smoothstep(0.0, 1.0, a) * WIDE_OPEN * (-1.0 if k == 0 else 1.0)
		return
	var h := f.home
	var each := h.roll.z / PANELS
	var up := smoothstep(0.0, 1.0, a) * (h.roll.z + 0.06)
	var top := minf(h.roll.z + 0.16, h.garage[5] - h.garage[4] - 0.06)
	for k in f.panels.size():
		var low := _rail(k * each + up, top)
		var high := _rail((k + 1) * each + up, top)
		var along := (high - low).normalized()
		var mid := (low + high) * 0.5
		f.panels[k].transform = Transform3D(Basis(Vector3.RIGHT, Vector3(0, along.y, along.x), Vector3(0, -along.x, along.y)), Vector3(h.roll.x, h.garage[4] + mid.y, h.garage[2] + 0.04 + mid.x))


## Where that much of the rail from the ground on is: inwards and up.
static func _rail(s: float, top: float) -> Vector2:
	var straight := top - BEND
	if s < straight:
		return Vector2(0, s)
	var a := (s - straight) / BEND
	if a < PI / 2:
		return Vector2(BEND * (1.0 - cos(a)), straight + BEND * sin(a))
	return Vector2(BEND + (a - PI / 2) * BEND, top)


# ------------------------------------------------------------ what it is made of

func _make(h: Homes.Home) -> void:
	var f := Front.new()
	f.home = h
	f.node.transform = h.frame()
	add_child(f.node)
	_fronts[h.n] = f
	if h.flat:
		return
	var kit := HouseKit.new(plan, 0)
	kit._begin(h.ob)
	var col := HouseKit.front_door(kit._style, kit._pal)
	var double := h.door.y > 0.7
	for k in 2 if double else 1:
		var wide := h.door.y * (1.0 if double else 2.0)
		kit.k = MeshKit.new()
		_leaf(kit, wide, h.door.z, col, HouseKit.glass_door(kit._style, kit._chance), k == 1)
		f.leaves.append(_hang(f.node, kit.k))
		f.leaves[k].position = Vector3(h.door.x - h.door.y * (1.0 if k == 0 else -1.0), 0.0, -h.hz + 0.03)
	if not h.garage.is_empty():
		var g: int = Homes.wings(plan, h.ob)[-1]
		for o in Homes.wings(plan, h.ob):
			if plan.ob_kind[o] == Island.OB_GARAGE:
				g = o
		kit._begin(g)
		for k in PANELS:
			kit.k = MeshKit.new()
			_panel(kit, h.roll.y + 0.04, h.roll.z / PANELS, k, HouseKit.roll_door(kit._chance))
			f.panels.append(_hang(f.node, kit.k))
	for which in 2:
		f.ajar[which] = 1.0 if Homes.is_open(plan, h, which) else 0.0
		if which == Homes.DOOR or not f.panels.is_empty():
			_place(f, which)


static func _hang(on: Node3D, k: MeshKit) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = MeshKit.to_mesh(k.arrays(), Looks.material("building"))
	on.add_child(m)
	return m


## A leaf of the front door, from its hinge along x, or the other way if it is the second of two.
static func _leaf(b: HouseKit, wide: float, high: float, col: Color, glass: bool, other: bool) -> void:
	var s := -1.0 if other else 1.0
	b._t = Transform3D.IDENTITY
	for side: float in [-1.0, 1.0]: # outside, and the side one sees from in there
		var z := 0.03 + side * 0.012
		if side > 0.0:
			b._id = HomeKit.LIVED_IN
		var lit := HouseKit.NONE if side < 0.0 else HouseKit.INDOORS
		b._mat(HouseKit.PLASTER, lit)
		b._box(Vector3(s * wide * 0.5, high * 0.5, z), Vector3(wide * 0.5 - 0.004, high * 0.5 - 0.006, 0.014), col)
		for p: float in [0.28, 0.72] if wide > 0.7 else [0.5]:
			var half := wide * (0.16 if wide > 0.7 else 0.34)
			b._mat(HouseKit.PLASTER, lit)
			b._box(Vector3(s * wide * p, high * 0.27, z + side * 0.018), Vector3(half, high * 0.17, 0.008), col.darkened(0.14))
			if glass:
				b._mat(HouseKit.GLASS if side < 0.0 else HouseKit.PLASTER, lit)
			b._box(Vector3(s * wide * p, high * 0.7, z + side * 0.018), Vector3(half, high * 0.2, 0.008), HouseKit._c("2a2d2f") if glass and side < 0.0 else Color("b9c6c8") if glass else col.darkened(0.14))
		b._mat(HouseKit.PLASTER, lit)
		b._box(Vector3(s * (wide - 0.07), 1.0, z + side * 0.05), Vector3(0.025, 0.025, 0.036), Color("c9c4b6"))


static func _panel(b: HouseKit, half: float, high: float, k: int, col: Color) -> void:
	b._t = Transform3D.IDENTITY
	var id := b._id
	var y := high * 0.5
	b._mat(HouseKit.GARAGE_DOOR)
	b._quad(Vector3(half, -y, -0.02), Vector3(-half, -y, -0.02), Vector3(-half, y, -0.02), Vector3(half, y, -0.02), col,
			Vector2(0, k * high), Vector2(half * 2.0, k * high), Vector2(half * 2.0, (k + 1) * high), Vector2(0, (k + 1) * high))
	b._id = HomeKit.LIVED_IN
	b._mat(HouseKit.PLASTER, HouseKit.INDOORS)
	var back := Color("c9c8c2")
	b._quad(Vector3(-half, -y, 0.02), Vector3(half, -y, 0.02), Vector3(half, y, 0.02), Vector3(-half, y, 0.02), back)
	for x in 5: # what makes it stiff
		b._box(Vector3(lerpf(-half + 0.06, half - 0.06, x / 4.0), 0, 0.03), Vector3(0.03, y - 0.01, 0.012), back.darkened(0.16))
	for s: float in [-1.0, 1.0]:
		b._quad(Vector3(-half * s, s * y, 0.02), Vector3(half * s, s * y, 0.02), Vector3(half * s, s * y, -0.02), Vector3(-half * s, s * y, -0.02), back.darkened(0.3))
	b._id = id


func _board(f: Front, there: bool) -> void:
	if not there and f.board != null:
		f.board.queue_free()
		f.board = null
	elif there and f.board == null:
		f.board = MeshInstance3D.new()
		(f.board as MeshInstance3D).mesh = sign_mesh(f.home)
		f.board.top_level = true
		f.board.transform = Transform3D(Basis(Vector3.UP, f.home.sign_at.w), Vector3(f.home.sign_at.x, f.home.sign_at.y, f.home.sign_at.z))
		f.node.add_child(f.board)


## What stands on the lawn of a house, or hangs beside the entrance to a block. It faces -z.
static func sign_mesh(h: Homes.Home) -> ArrayMesh:
	var k := MeshKit.new()
	k.tag = Vector2(HouseKit.PLASTER + HouseKit.NONE * 16, 0.5)
	var white := Color("f4f1e8")
	var mid := Vector3(-0.08, 1.02, 0.0)
	if h.flat:
		mid = Vector3.ZERO
	else: # a post with an arm that the board hangs on
		k.at_box(Vector3(-0.52, 0.7, 0), Vector3(0.045, 1.0, 0.045), white)
		k.at_box(Vector3(-0.02, 1.5, 0), Vector3(0.58, 0.035, 0.035), white)
		k.column(Transform3D(Basis.IDENTITY, Vector3(-0.52, 1.7, 0)), 0.06, 0.0, 0.07, 4, white)
		for x: float in [-0.3, 0.3]:
			k.at_box(mid + Vector3(x, 0.38, 0), Vector3(0.008, 0.07, 0.008), Color("5a5f61"))
	var half := Vector3(0.42, 0.31, 0.016)
	k.at_box(mid, half, white)
	for side: float in [-1.0] if h.flat else [-1.0, 1.0]:
		var z := side * 0.02
		_stripe(k, mid + Vector3(0, 0.14, z), Vector2(half.x - 0.02, 0.15), side, RED)
		_write(k, mid + Vector3(0, 0.155, z * 1.4), 0.15, "FOR SALE", side, white)
		_write(k, mid + Vector3(0, -0.11, z * 1.4), 0.17, Money.text(h.price), side, Color("22302f"))
		_write(k, mid + Vector3(0, -0.25, z * 1.4), 0.055, "apartment, floor %d" % (h.level + 1) if h.flat else "come in and look around", side, Color("4a5654"))
	return MeshKit.to_mesh(k.arrays(), Looks.material("building"))


static func _stripe(k: MeshKit, at: Vector3, half: Vector2, side: float, col: Color) -> void:
	var x := Vector3(half.x * side, 0, 0)
	var y := Vector3(0, half.y, 0)
	k.quad(at - x - y, at + x - y, at + x + y, at - x + y, col)


## In the middle of that place, `high` tall. `side` is 1 if it is read from where z is larger.
static func _write(k: MeshKit, at: Vector3, high: float, text: String, side: float, col: Color) -> void:
	var all := PriceSigns.letters(text)
	var wide := 0.0
	var tall := 0.0
	for p in all:
		wide = maxf(wide, p.x)
		tall = maxf(tall, p.y)
	var big := minf(high, 0.76 / maxf(wide, 0.01))
	for m in range(0, all.size(), 3):
		var c: Array[Vector3] = []
		for q in 3:
			var p := all[m + q]
			c.append(at + Vector3((p.x - wide * 0.5) * big * side, (p.y - tall * 0.5) * big, 0))
		k.tri(c[0], c[1], c[2], col)
