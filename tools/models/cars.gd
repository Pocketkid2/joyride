extends SceneTree
## Makes client/models/cars.bin out of cars by Daniel Zhabotinsky (CC BY 4.0), which have
## about twenty thousand triangles each. Every car becomes one mesh the way car.gdshader wants
## it: each corner knows the part and the door it belongs to, and the hinge or the axle that
## turns about. There are two of them for near by and for a little further off, one for afar,
## which is a plain hull with pictures of the real car on it, and one for cars that stand about
## in the distance. What the game has to know of their shape, it finds in shared/sim/car_shape.gd.
##
##   tools/models.sh cars FOLDER
##
## It needs a window, for it takes the pictures with the game's own engine. With DIR it leaves
## pictures there to look at, and ONLY makes only some.

const Shrink := preload("res://tools/models/shrink.gd")
const OUT := "res://client/models/cars.bin"
const SHAPES := "res://shared/sim/car_shapes.gd"

## In the order of CarDB, and the truck that carries money last. `unit` is how many metres one
## of theirs is, `doors` how many rows of doors open, `cut` are doors that are not parts of
## their own, seen from the side: how far back and how high, all round. `seats` says how far
## back and how high the cushions are, in front and behind, and `wheel` where the steering
## wheel is if that is no part of its own. `engine` is a dark plate below slits that light would
## fall through: from where to where, how high, half as wide.
const CARS: Array[Dictionary] = [
	{from = "ace11", unit = 0.0272, doors = 2, red = true, wheel = [-0.37, 0.98, -0.4], seats = [[0.01, 0.587], [1.01, 0.618]]},
	{from = "kiri10", unit = 0.02667, doors = 2, wheel = [-0.44, 1.0, -0.59], seats = [[-0.12, 0.46], [0.88, 0.5]],
		cut = [[-1.037, 0.984, -1.045, 0.924, -1.025, 0.625, -0.989, 0.274, -0.937, 0.238, -0.399, 0.262, 0.183, 0.282, 0.187, 0.625, 0.199, 1.056, 0.267, 1.466, -0.040, 1.442, -0.319, 1.383, -0.518, 1.291], [0.267, 1.466, 0.199, 1.056, 0.187, 0.625, 0.183, 0.282, 0.797, 0.294, 0.897, 0.346, 0.997, 0.545, 1.176, 0.725, 1.316, 0.896, 1.256, 1.084, 1.216, 1.163, 1.116, 1.323, 0.917, 1.430, 0.518, 1.470]]},
	{from = "shvan92", unit = 1.0, doors = 1, seats = [[-1.07, 0.9]], turn = -PI / 2},
	{from = "saba95", unit = 0.0254, doors = 1, seats = [[-0.25, 0.43]], engine = [0.7, 1.85, 0.8, 0.58]},
	{from = "pickup89", unit = 0.0254, doors = 1, seats = [[-0.26, 0.8]], without = "rollcage"},
	{from = "police80", unit = 1.045, doors = 2, seats = [[0.0, 0.496], [0.784, 0.491]], livery = true, without = "anthena"},
	{from = "urban10", unit = 0.0254, doors = 2, wheel = [-0.41, 1.01, -0.63], seats = [[-0.16, 0.43], [0.8, 0.515]],
		cut = [[-0.876, 1.129, -0.928, 0.773, -0.909, 0.586, -0.861, 0.361, -0.767, 0.324, 0.109, 0.347, 0.109, 0.586, 0.138, 0.923, 0.187, 1.260, 0.221, 1.477, 0.000, 1.465, -0.150, 1.435, -0.299, 1.379, -0.599, 1.248], [0.221, 1.477, 0.187, 1.260, 0.138, 0.923, 0.109, 0.586, 0.109, 0.347, 0.644, 0.354, 0.767, 0.436, 0.823, 0.511, 0.879, 0.661, 0.980, 0.754, 1.141, 0.885, 1.134, 0.941, 1.048, 1.129, 0.891, 1.458, 0.561, 1.480]]},
	{from = "wagon84", unit = 1.04, doors = 2, seats = [[-0.042, 0.5], [0.77, 0.494]], without = "pusher"},
	{from = "phoenix71", unit = 1.0, doors = 1, seats = [[0.29, 0.425]]},
	{from = "compact07", unit = 0.0254, doors = 1, wheel = [-0.32, 0.94, -0.2], seats = [[0.2, 0.49]],
		cut = [[-0.569, 0.976, -0.576, 0.612, -0.556, 0.307, -0.496, 0.281, 0.132, 0.364, 0.265, 0.407, 0.380, 0.529, 0.662, 0.942, 0.668, 1.108, 0.612, 1.306, 0.529, 1.399, 0.397, 1.419, 0.000, 1.396, -0.198, 1.323, -0.397, 1.157]]},
	{from = "taxi75", unit = 0.0254, doors = 2, seats = [[-0.31, 0.7], [0.65, 0.695]], livery = true},
	{from = "lct07", unit = 0.0254, doors = 1, seats = [[-2.09, 0.94]], wheel = [-0.47, 1.36, -2.55], without = "lights_lights_glass",
		cut = [[-2.819, 2.031, -2.879, 1.744, -2.915, 1.206, -2.903, 0.936, -2.772, 0.715, -2.562, 0.637, -2.413, 0.775, -2.084, 0.859, -1.755, 0.817, -1.623, 0.907, -1.623, 2.043]]},
	{from = "ambulance92", unit = 0.0254, doors = 1, seats = [[-1.21, 0.85]], livery = true, turn = -PI / 2},
	{from = "duntov57", unit = 0.0254, doors = 1, seats = [[0.25, 0.435]], without = "rollcage|front_bar|glass_rear|glass_body", open = true},
	{from = "bokaroo67", unit = 0.0254, doors = 1, seats = [[0.05, 0.885], [0.95, 0.935]]},
	{from = "negotiator80", unit = 0.0264, doors = 2, seats = [[-0.042, 0.452], [0.728, 0.484]]},
	{from = "armored84", unit = 0.01, doors = 1, seats = [[-0.65, 1.195]], keep = "hood_inner", narrow = 0.95},
	{from = "eugene65", unit = 0.0254, doors = 1, seats = [[0.33, 0.965], [1.08, 0.925]], livery = true, army = true, without = "numberplate"},
	{from = "lct95", unit = 0.0254, doors = 1, turn = PI / 2, seats = [[-1.63, 1.03]], livery = true, army = true, without = "numberplate|cargo|badge|spare", bed = [-1.0, 3.0, 0.86, 1.06]},
]
## What belongs to the army is this color all over, and so are its wheels; the canvas over the
## bed of a truck is a little different, and there is a star on it.
const OLIVE := Color("5a5d40")
const CANVAS := Color("6a6748")
const STAR := Color("c9c7b4")

## As in client/car_kit.gd.
enum { FIXED, PAINT, GLASS, HEAD, TAIL, WHEEL, SIREN_L, SIREN_R, FOLK, LIVERY, PICTURE, PLATE }

const LAYER := 1024
const NEAR := 7600 ## triangles
const MID := 2300

## All corners that belong to the same thing and are drawn in the same way.
class Piece:
	var name := ""
	var mat := ""
	var part := 0
	var door := 0
	var pane := -1
	var hinge := Vector2.ZERO ## or the axle: how far back, how high
	var out := 0.0 ## and how far to the side
	var slot := Vector4(-1, 0, 0, 1) ## which layer of the pictures it is on, from where, and how large a share of it
	var col := Color.WHITE
	var fine := 1.0 ## how much it may change when it is made simpler, times what others may
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()
	var lit := PackedFloat32Array() ## how much light gets to each corner
	var box := AABB()

	func like() -> Piece:
		var p := Piece.new()
		for key: String in ["name", "mat", "part", "door", "pane", "hinge", "out", "slot", "col", "fine"]:
			p.set(key, get(key))
		return p

	func measure() -> void:
		box = AABB(v[0], Vector3.ZERO) if not v.is_empty() else AABB()
		for q in v:
			box = box.expand(q)

	## The same without corners that no triangle has any more.
	func tidy() -> void:
		var to := {}
		var o := like()
		for i in idx:
			if not to.has(i):
				to[i] = o.v.size()
				o.v.append(v[i])
				o.n.append(n[i])
				o.uv.append(uv[i])
				if not lit.is_empty():
					o.lit.append(lit[i])
			o.idx.append(to[i])
		v = o.v
		n = o.n
		uv = o.uv
		lit = o.lit
		idx = o.idx
		measure()

## What on a picture has no place in this game, and from how far beside it comes what covers
## it: jokes on a door, the badge of a real maker.
const BLOTS := {
	Bodycolor = [Rect2i(426, 510, 78, 26), Vector2i(90, 0), Rect2i(510, 788, 80, 26), Vector2i(-90, 0)],
	Body = [Rect2i(672, 604, 20, 28), Vector2i(-25, 0), Rect2i(692, 604, 20, 28), Vector2i(-45, 0), Rect2i(332, 880, 40, 28), Vector2i(40, 0), Rect2i(180, 810, 44, 28), Vector2i(60, -60), Rect2i(666, 90, 66, 72), Vector2i(-90, 0)],
	Taxi_old_bodycolour = [Rect2i(294, 878, 58, 40), Vector2i(66, 0), Rect2i(434, 882, 46, 24), Vector2i(-56, 0), Rect2i(20, 700, 30, 64), Vector2i(0, -90)],
}
const CELL := 256 ## pixels for the views of one car from afar, of which there are so many in a row
const CELLS := Vector2i(6, 4)

var folder := ""
var layers: Array[Image] = []
var _slots := {} ## what a picture looks like -> where it is
var _quarters := 0


func _init() -> void:
	folder = OS.get_environment("FOLDER")
	create_timer(7200.0).timeout.connect(quit)
	_go.call_deferred()


func _go() -> void:
	var out := {cars = []}
	for m in CARS.size():
		if OS.get_environment("ONLY") != "" and CARS[m].from not in OS.get_environment("ONLY").split(","):
			continue
		var began := Time.get_ticks_msec()
		var car := _car(m)
		out.cars.append(car)
		about_shapes.append(_shape(car, m))
		print("%-12s %5d %5d triangles, %.0f s" % [CARS[m].from, car.many[0], car.many[1], (Time.get_ticks_msec() - began) / 1000.0])
	if DisplayServer.get_name() != "headless":
		await _pictures(out)
	_save(out)
	quit()


# ------------------------------------------------------------ taking it apart

func _car(m: int) -> Dictionary:
	var about: Dictionary = CARS[m]
	var parts := _load(about)
	_stand(parts, about)
	if about.has("bed"):
		parts.append_array(_bed(about.bed))
	var car := {}
	_measure(parts, about, car)
	if about.get("open", false):
		_open_top(parts)
	_behind_the_grille(parts, about, car)
	if about.has("cut"):
		parts = _cut(parts, about, car)
	parts = _doors(parts, about, car)
	parts = _panes(parts, about, car)
	_seats(parts, about, car)
	_light(parts)
	parts = parts.filter(func(p: Piece) -> bool: return not p.idx.is_empty())
	car.many = []
	car.near = _simpler(parts, NEAR, 0.012, car)
	car.mid = _simpler(parts.filter(func(p: Piece) -> bool: return p.part != WHEEL), MID, 0.07, car, m)
	_contours(parts, about, car)
	car.far = _hull(parts, car, m, 13, true)
	car.toy = _hull(parts, car, m, 7, false)
	return car


func _load(about: Dictionary) -> Array[Piece]:
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	if doc.append_from_file(folder.path_join(about.from + ".glb"), st) != OK:
		push_error("No such car: " + about.from)
	var root := doc.generate_scene(st)
	var parts: Array[Piece] = []
	var line: Array = [[root, Transform3D.IDENTITY, ""]]
	while not line.is_empty():
		var e: Array = line.pop_back()
		var node: Node = e[0]
		var xf: Transform3D = e[1]
		if node is Node3D:
			xf = xf * (node as Node3D).transform
		var path: String = e[2] + "/" + str(node.name).to_lower()
		for c in node.get_children():
			line.append([c, xf, path])
		if node is MeshInstance3D:
			var mesh: ArrayMesh = node.mesh
			for s in mesh.get_surface_count():
				var p := _piece(mesh, s, xf, path, about)
				if p != null:
					parts.append(p)
	root.free()
	return parts


const GONE := "engine|suspension|hood_inner|gearknob|badge|exhaust|caliper|brakes_|brake_disk|transfer_case|sidemirror_left_searchlight|front_plate_badge"

func _piece(mesh: ArrayMesh, s: int, xf: Transform3D, path: String, about: Dictionary) -> Piece:
	var gone := RegEx.create_from_string(GONE + ("|" + about.without if about.has("without") else ""))
	if gone.search(path.get_slice("rootnode", 1)) != null and not (about.has("keep") and about.keep in path):
		return null
	var mat := mesh.surface_get_material(s) as BaseMaterial3D
	var a := mesh.surface_get_arrays(s)
	var p := Piece.new()
	p.name = path.get_slice("rootnode", 1)
	p.mat = mat.resource_name
	p.v = xf * (a[Mesh.ARRAY_VERTEX] as PackedVector3Array)
	var turn := Transform3D(xf.basis.orthonormalized(), Vector3.ZERO)
	p.n = turn * (a[Mesh.ARRAY_NORMAL] as PackedVector3Array)
	p.uv = a[Mesh.ARRAY_TEX_UV] if a[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
	p.uv.resize(p.v.size())
	p.idx = a[Mesh.ARRAY_INDEX]
	if xf.basis.determinant() < 0.0:
		for i in range(0, p.idx.size(), 3):
			var b := p.idx[i]
			p.idx[i] = p.idx[i + 1]
			p.idx[i + 1] = b
	p.col = Color(mat.albedo_color, 1.0)
	var low := p.mat.to_lower()
	var file := p.name.get_file()
	if "glass" in low and "light" not in low and "rim" not in low and "secondary" not in low:
		p.part = GLASS
	elif "wheel" in file and "steering" not in file or "wheel" in p.name and "steering" not in p.name:
		p.part = WHEEL
	elif "light" in low:
		p.part = HEAD # which one is found out later
	elif low.contains("bod") and "bottom" not in low or low == "body":
		p.part = LIVERY if about.get("livery", false) else PAINT
	elif "numberplate" in low and not about.get("livery", false):
		p.part = PLATE
	if "light" in file and p.part == GLASS: # what is over a lamp only hides it
		return null
	if "headlight" in file or "stoplight" in file:
		p.part = HEAD
	var sheet := mat.albedo_texture
	var army: bool = about.get("army", false)
	if sheet != null and p.part != GLASS:
		p.slot = _slot(sheet.get_image() if not army or p.part != LIVERY else _olive(sheet.get_image()), mat, p)
	elif p.part == PAINT:
		p.col = Color.WHITE
	elif p.part == FIXED: # nothing is quite black
		p.col = Color(maxf(p.col.r, 0.045), maxf(p.col.g, 0.045), maxf(p.col.b, 0.05))
	if p.part == PAINT and sheet != null:
		p.col = Color(1, 1, 1)
	if army and (p.part == WHEEL or p.part == LIVERY and sheet == null):
		p.col = OLIVE
	if p.slot.x < 0.0:
		p.uv.fill(Vector2.ZERO)
	else:
		_one_colour(p)
	return p


## A picture of a body as the army paints it: what was lighter and darker stays so, and where
## there was rust it is only worn.
func _olive(img: Image) -> Image:
	img = img.duplicate()
	if img.is_compressed():
		img.decompress()
	img.convert(Image.FORMAT_RGBA8)
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			var light := clampf(maxf(c.r, maxf(c.g, c.b)) / 0.80, 0.0, 1.06)
			light = lerpf(light, 1.0, 0.35 * smoothstep(0.3, 0.6, light))
			img.set_pixel(x, y, Color(OLIVE.r * light, OLIVE.g * light, OLIVE.b * light, c.a))
	return img


## Where a picture goes over a panel many times it is only there for its colour.
func _one_colour(p: Piece) -> void:
	for i in range(0, p.idx.size(), 3):
		var a := p.uv[p.idx[i]]
		var b := p.uv[p.idx[i + 1]]
		var c := p.uv[p.idx[i + 2]]
		var over := a.max(b).max(c) - a.min(b).min(c)
		if maxf(over.x, over.y) < 1.3:
			continue
		var best := a
		for q: Vector2 in [b, c]:
			if _seen(p, q).get_luminance() > _seen(p, best).get_luminance():
				best = q
		for k in 3:
			var j := p.idx[i + k]
			p.idx[i + k] = p.v.size()
			p.v.append(p.v[j])
			p.n.append(p.n[j])
			p.uv.append(best.posmod(1.0))


## Where that picture is on the layers. Many cars share one, and some have one that is as good
## as the same.
func _slot(img: Image, mat: BaseMaterial3D, p: Piece) -> Vector4:
	img = img.duplicate()
	if img.is_compressed():
		img.decompress()
	img.convert(Image.FORMAT_RGBA8)
	var tiny: Image = img.duplicate()
	tiny.resize(12, 12, Image.INTERPOLATE_LANCZOS)
	for known: Image in _slots:
		var off := 0.0
		for y in 12:
			for x in 12:
				var c := known.get_pixel(x, y)
				var d := tiny.get_pixel(x, y)
				off += absf(c.r - d.r) + absf(c.g - d.g) + absf(c.b - d.b)
		if off / 432.0 < 0.022:
			return _slots[known]
	# How bright metal is goes where one could see through.
	var metal: Image = null
	if mat.metallic_texture != null:
		metal = mat.metallic_texture.get_image().duplicate()
		if metal.is_compressed():
			metal.decompress()
		metal.convert(Image.FORMAT_RGBA8)
		if metal.get_size() != img.get_size():
			metal.resize(img.get_width(), img.get_height())
	var low := p.mat.to_lower()
	var gain := 2.0 if "interior" in low or "material_31" in low else 1.0
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			var shine := 0.0
			if metal != null:
				var q := metal.get_pixel(x, y)
				shine = q.b * (1.0 - q.g)
			img.set_pixel(x, y, Color(minf(c.r * gain, 1.0), minf(c.g * gain, 1.0), minf(c.b * gain, 1.0), shine))
	var big := img.get_width() >= LAYER and (p.part in [PAINT, LIVERY] or low in ["ucb_bottom", "f700v_bottom"])
	var slot: Vector4
	if big:
		img.resize(LAYER, LAYER, Image.INTERPOLATE_LANCZOS)
		var blots: Array = BLOTS.get(p.mat, [])
		for i in range(0, blots.size(), 2):
			var over: Rect2i = blots[i]
			img.blit_rect(img.get_region(Rect2i(over.position + (blots[i + 1] as Vector2i), over.size)), Rect2i(Vector2i.ZERO, over.size), over.position)
		slot = Vector4(layers.size(), 0, 0, 1)
		layers.append(img)
	else:
		if _quarters % 4 == 0:
			_open = layers.size()
			layers.append(Image.create_empty(LAYER, LAYER, false, Image.FORMAT_RGBA8))
		var half := LAYER / 2
		img.resize(half, half, Image.INTERPOLATE_LANCZOS)
		var at := Vector2i(_quarters % 2, _quarters / 2 % 2)
		layers[_open].blit_rect(img, Rect2i(0, 0, half, half), at * half)
		slot = Vector4(_open, at.x * 0.5, at.y * 0.5, 0.5)
		_quarters += 1
	_slots[tiny] = slot
	print("  picture %d of %s: %s" % [_slots.size(), p.mat, slot])
	return slot

var _open := 0


# ------------------------------------------------------------ standing it on the road

## Its nose to -Z, its wheels on the ground, its middle in the middle, in metres.
func _stand(parts: Array[Piece], about: Dictionary) -> void:
	var all := AABB()
	var nose := Vector3.ZERO
	for p in parts:
		p.measure()
		all = p.box if all == AABB() else all.merge(p.box)
	for p in parts:
		var file := p.name.get_file()
		if nose == Vector3.ZERO and not about.has("turn") and ("headlight" in file or "bumper_front" in file or "light_dust_bottom" in file or "lights_w451_bottom" in file):
			nose = p.box.get_center() - all.get_center()
	var yaw := 0.0
	if absf(nose.x) > absf(nose.z):
		yaw = -PI / 2 if nose.x < 0.0 else PI / 2
	elif nose.z > 0.0:
		yaw = PI
	yaw = about.get("turn", yaw)
	var unit: float = about.unit
	var xf := Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(unit * about.get("narrow", 1.0), unit, unit)), Vector3.ZERO)
	var turn := Transform3D(Basis(Vector3.UP, yaw), Vector3.ZERO)
	var low := INF
	var body := AABB()
	for p in parts:
		p.v = xf * p.v
		p.n = turn * p.n
		p.measure()
		if p.part == WHEEL:
			low = minf(low, p.box.position.y)
		elif p.part in [PAINT, LIVERY] or "bumper" in p.name:
			body = p.box if body == AABB() else body.merge(p.box)
	var wheels := AABB()
	for p in parts:
		if p.part == WHEEL:
			wheels = p.box if wheels == AABB() else wheels.merge(p.box)
	var by := Transform3D(Basis.IDENTITY, Vector3(-wheels.get_center().x, -low, -body.get_center().z))
	for p in parts:
		p.v = by * p.v
		p.measure()


## The bed of an army truck with canvas over it: from where to where it goes, how high its floor
## is, and half as wide. Boards all round it, and five hoops that hold the canvas up.
func _bed(bed: Array) -> Array[Piece]:
	var z0: float = bed[0]
	var z1: float = bed[1]
	var low: float = bed[2]
	var w: float = bed[3]
	var wood := _plain("bed", OLIVE)
	var rope := _plain("bed_straps", CANVAS.darkened(0.35))
	var cloth := _plain("bed_canvas", CANVAS)
	var star := _plain("bed_star", STAR)
	_box(wood, Vector3(0, low - 0.05, (z0 + z1) * 0.5), Vector3(w, 0.05, (z1 - z0) * 0.5))
	for k in 3: # boards with a gap between them
		var y := low + 0.11 + k * 0.17
		for s: float in [-1.0, 1.0]:
			_box(wood, Vector3(s * (w - 0.015), y, (z0 + z1) * 0.5), Vector3(0.015, 0.072, (z1 - z0) * 0.5))
		for z: float in [z0 + 0.015, z1 - 0.015]:
			_box(wood, Vector3(0, y, z), Vector3(w, 0.072, 0.015))
	for k in 6:
		var z := lerpf(z0 + 0.06, z1 - 0.06, k / 5.0)
		for s: float in [-1.0, 1.0]:
			_box(wood, Vector3(s * (w + 0.018), low + 0.24, z), Vector3(0.02, 0.27, 0.035))
	# Across it, from the left up and over to the right, and how much it sags between the hoops.
	var round_: Array[Vector3] = [Vector3(-w - 0.012, 0.42, 0.0), Vector3(-w - 0.005, 0.95, 0.012), Vector3(-w * 0.985, 1.36, 0.016), Vector3(-w * 0.90, 1.58, 0.02), Vector3(-w * 0.66, 1.73, 0.026), Vector3(-w * 0.34, 1.80, 0.03), Vector3(0, 1.82, 0.03)]
	for k in range(5, -1, -1):
		round_.append(Vector3(-round_[k].x, round_[k].y, round_[k].z))
	var rows := 17
	var n := round_.size()
	for i in rows:
		var z := lerpf(z0 - 0.02, z1 + 0.02, i / float(rows - 1))
		var sag := absf(sin(PI * i / 4.0))
		for k in n:
			var q := round_[k]
			var ahead := round_[mini(k + 1, n - 1)] - round_[maxi(k - 1, 0)]
			var out := Vector3(-ahead.y, ahead.x, 0).normalized()
			cloth.v.append(Vector3(q.x, low + q.y, z) - out * q.z * sag)
			cloth.n.append(Vector3(out.x, out.y, 0.10 * cos(PI * i / 4.0) * signf(sin(PI * i / 4.0) + 0.001)).normalized())
			cloth.uv.append(Vector2.ZERO)
	for i in rows - 1:
		for k in n - 1:
			var a := i * n + k
			cloth.idx.append_array(PackedInt32Array([a, a + 1, a + n + 1, a, a + n + 1, a + n]))
	for back: bool in [false, true]: # and its two ends
		var z := z1 + 0.02 if back else z0 - 0.02
		var from := cloth.v.size()
		for k in n:
			cloth.v.append(Vector3(round_[k].x, low + round_[k].y, z))
			cloth.n.append(Vector3(0, 0, 1 if back else -1))
			cloth.uv.append(Vector2.ZERO)
		for k in range(1, n - 1):
			cloth.idx.append_array(PackedInt32Array([from, from + k + 1, from + k] if back else [from, from + k, from + k + 1]))
	var inside := Vector3(w - 0.045, 0.27, (z1 - z0) * 0.5 - 0.045) # it hangs down behind the boards
	for s: float in [-1.0, 1.0]:
		_box(cloth, Vector3(s * inside.x, low + 0.27, (z0 + z1) * 0.5), Vector3(0.006, inside.y, inside.z))
		_box(cloth, Vector3(0, low + 0.27, (z0 + z1) * 0.5 + s * inside.z), Vector3(inside.x, inside.y, 0.006))
	for s: float in [-0.45, 0.45]: # what the flap at the back is tied up with
		_box(rope, Vector3(s, low + 1.02, z1 + 0.028), Vector3(0.018, 0.60, 0.006))
	for s: float in [-1.0, 1.0]:
		var mid := Vector3(s * (w + 0.016), low + 0.86, (z0 + z1) * 0.5)
		star.v.append(mid)
		for k in 10:
			var a := TAU * k / 10.0
			star.v.append(mid + Vector3(0, cos(a), sin(a)) * (0.27 if k % 2 == 0 else 0.103))
		for k in 11:
			star.n.append(Vector3(s, 0, 0))
			star.uv.append(Vector2.ZERO)
		var from := star.v.size() - 11
		for k in 10:
			var b := from + 1 + k
			var c := from + 1 + (k + 1) % 10
			star.idx.append_array(PackedInt32Array([from, c, b] if s > 0.0 else [from, b, c]))
	var out: Array[Piece] = [wood, cloth, rope, star]
	for p in out:
		for i in range(0, p.idx.size(), 3): # Godot has the front of a triangle clockwise
			var turn := (p.v[p.idx[i + 1]] - p.v[p.idx[i]]).cross(p.v[p.idx[i + 2]] - p.v[p.idx[i]])
			if turn.dot(p.n[p.idx[i]] + p.n[p.idx[i + 1]] + p.n[p.idx[i + 2]]) > 0.0:
				var b := p.idx[i + 1]
				p.idx[i + 1] = p.idx[i + 2]
				p.idx[i + 2] = b
		p.measure()
	return out


## What one sees of the car from outside: what is painted, and the bed of the truck, which is
## not painted but does not shine either.
static func _skin(p: Piece) -> bool:
	return p.part in [PAINT, LIVERY] or p.name.begins_with("bed")


static func _plain(called: String, col: Color) -> Piece:
	var p := Piece.new()
	p.name = called
	p.part = FIXED
	p.col = col
	return p


static func _box(p: Piece, mid: Vector3, half: Vector3) -> void:
	for axis in 3:
		for s: float in [-1.0, 1.0]:
			var out := Vector3.ZERO
			out[axis] = s
			var a := Vector3.ZERO
			var b := Vector3.ZERO
			a[(axis + 1) % 3] = half[(axis + 1) % 3]
			b[(axis + 2) % 3] = half[(axis + 2) % 3]
			var from := p.v.size()
			for q: Vector3 in [-a - b, a - b, a + b, b - a]:
				p.v.append(mid + out * half[axis] + q)
				p.n.append(out)
				p.uv.append(Vector2.ZERO)
			p.idx.append_array(PackedInt32Array([from, from + 1, from + 2, from, from + 2, from + 3]))


# ------------------------------------------------------------ how large it is

func _measure(parts: Array[Piece], about: Dictionary, car: Dictionary) -> void:
	# The wheels, some of which are one piece all together.
	var round_: Array[AABB] = [AABB(), AABB(), AABB(), AABB()]
	for p in parts:
		if p.part == WHEEL:
			for q in p.v:
				var k := int(q.x > 0.0) + (2 if q.z > 0.0 else 0)
				round_[k] = AABB(q, Vector3.ZERO) if round_[k] == AABB() else round_[k].expand(q)
	var body := AABB()
	for p in parts:
		if _skin(p) and "mirror" not in p.name or "bumper" in p.name:
			body = p.box if body == AABB() else body.merge(p.box)
	car.long = body.size.z * 0.5
	car.high = 0.0
	car.wide = 0.0
	for p in parts:
		if _skin(p) and "mirror" not in p.name:
			car.high = maxf(car.high, p.box.end.y)
			for q in p.v:
				if q.y < 0.8:
					car.wide = maxf(car.wide, absf(q.x))
	car.base = round_[2].get_center().z - round_[0].get_center().z
	car.wheel = round_[0].size.y * 0.5
	car.axles = round_
	print("  %s: half long %.3f wide %.3f high %.3f base %.3f wheel %.3f, axles %.3f %.3f, track %.3f" % [about.from, car.long, car.wide, car.high, car.base, car.wheel, round_[0].get_center().z, round_[2].get_center().z, round_[1].get_center().x])


# ------------------------------------------------------------ doors, windows and lamps

const DOOR := "(?<!trunk)(?<!trunk_)(?<!rear)(?<!rear_)door"

func _doors(parts: Array[Piece], about: Dictionary, car: Dictionary) -> Array[Piece]:
	var is_door := RegEx.create_from_string(DOOR)
	var on_door: Array[Piece] = []
	var spans := {} # the painted side of each: which row and side -> its box
	for p in parts:
		if p.part == WHEEL or "door_rear" in p.name or "trunk" in p.name or "rear_door" in p.name or "reardoor" in p.name:
			continue
		if is_door.search(p.name) == null and "sidemirror" not in p.name:
			continue
		on_door.append(p)
	# Rows of doors, by where the painted sides are.
	var rows: Array[AABB] = []
	for p in on_door:
		if p.part in [PAINT, LIVERY] and "mirror" not in p.name and p.box.get_center().x < 0.0:
			rows.append(p.box)
	rows.sort_custom(func(a: AABB, b: AABB) -> bool: return a.position.z < b.position.z)
	rows.resize(mini(rows.size(), about.doors))
	if about.has("cut"):
		rows = car.rows
	car.rows = rows
	var seams: Array[float] = []
	for r in rows.size():
		seams.append(rows[r].position.z if r == 0 else (rows[r].position.z + rows[r - 1].end.z) * 0.5)
	if not rows.is_empty():
		seams.append(rows[-1].end.z)
	car.seams = seams
	for p in on_door.duplicate(): # frames of the windows on both sides in one, the ones behind the doors too
		if p.box.position.x > -0.3 or p.box.end.x < 0.3 or rows.is_empty() or p.door > 0:
			continue
		on_door.erase(p)
		parts.erase(p)
		for s in 3:
			var o := _some(p, func(a: Vector3, b: Vector3, c: Vector3, _i: int) -> bool:
				var mid := (a + b + c) / 3.0
				return s == (0 if mid.z > seams[-1] - 0.03 else (1 if mid.x < 0.0 else 2)))
			if not o.idx.is_empty():
				parts.append(o)
				if s > 0:
					on_door.append(o)
	for p in on_door:
		var mid := p.box.get_center()
		if p.door > 0:
			continue
		for r in rows.size():
			if mid.z > rows[r].position.z - 0.1 and mid.z < rows[r].end.z + 0.02 and (r == rows.size() - 1 or mid.z < seams[r + 1]):
				p.door = r * 2 + int(mid.x > 0.0) + 1
				p.hinge = Vector2(signf(mid.x) * (car.wide as float) * 0.95, rows[r].position.z + 0.02)
				break
	var out: Array[Piece] = []
	for p in parts:
		if p.part == WHEEL:
			for k in 4:
				var axle: AABB = car.axles[k]
				var w := _some(p, func(a: Vector3, b: Vector3, c: Vector3, _i: int) -> bool:
					var mid := (a + b + c) / 3.0
					return int(mid.x > 0.0) + (2 if mid.z > 0.0 else 0) == k)
				w.hinge = Vector2(axle.get_center().z, axle.get_center().y)
				w.out = absf(axle.get_center().x)
				out.append(w)
		elif p.part == HEAD:
			out.append_array(_lamps(p))
		elif about.has("red") and p.slot.x >= 0.0 and p.box.end.z > car.long * 0.7: # its rear lights are only painted on
			var is_red := func(a: Vector3, b: Vector3, c: Vector3, i: int) -> bool:
				var tint := _seen(p, (p.uv[p.idx[i]] + p.uv[p.idx[i + 1]] + p.uv[p.idx[i + 2]]) / 3.0)
				return (a.z + b.z + c.z) / 3.0 > car.long * 0.6 and tint.r > 0.12 and tint.g < tint.r * 0.45
			var lamp := _some(p, is_red)
			if not lamp.idx.is_empty():
				lamp.part = TAIL
				lamp.name = "taillight"
				out.append(lamp)
			out.append(_some(p, func(a: Vector3, b: Vector3, c: Vector3, i: int) -> bool: return not is_red.call(a, b, c, i)))
		else:
			out.append(p)
	return out


## The triangles of a piece for which that is so.
func _some(p: Piece, which: Callable) -> Piece:
	var o := p.like()
	o.v = p.v
	o.n = p.n
	o.uv = p.uv
	for i in range(0, p.idx.size(), 3):
		if which.call(p.v[p.idx[i]], p.v[p.idx[i + 1]], p.v[p.idx[i + 2]], i):
			o.idx.append_array(p.idx.slice(i, i + 3))
	o.tidy()
	return o


## What a lamp is for one sees by its colour and by where it is.
func _lamps(p: Piece) -> Array[Piece]:
	var kinds := PackedInt32Array()
	for i in range(0, p.idx.size(), 3):
		var mid := (p.v[p.idx[i]] + p.v[p.idx[i + 1]] + p.v[p.idx[i + 2]]) / 3.0
		var c := p.col
		if p.slot.x >= 0.0:
			c = _seen(p, (p.uv[p.idx[i]] + p.uv[p.idx[i + 1]] + p.uv[p.idx[i + 2]]) / 3.0)
		var red := c.r > 0.12 and c.g < c.r * 0.38
		if "lightbar" in p.name:
			kinds.append(SIREN_L if mid.x < 0.0 else SIREN_R)
		elif red and mid.z > 0.0:
			kinds.append(TAIL)
		elif mid.z < 0.0 and c.s < 0.4 and c.v > (0.05 if "headlight" in p.name.get_file() else 0.12):
			kinds.append(HEAD)
		else:
			kinds.append(FIXED)
	var out: Array[Piece] = []
	for kind: int in [FIXED, HEAD, TAIL, SIREN_L, SIREN_R]:
		var q := _some(p, func(_a: Vector3, _b: Vector3, _c: Vector3, i: int) -> bool: return kinds[i / 3] == kind)
		if not q.idx.is_empty():
			q.part = kind
			out.append(q)
	return out


func _seen(p: Piece, uv: Vector2) -> Color:
	var at := Vector2(fposmod(uv.x, 1.0), fposmod(uv.y, 1.0)) * p.slot.w + Vector2(p.slot.y, p.slot.z)
	return layers[int(p.slot.x)].get_pixelv(Vector2i((at * LAYER).clamp(Vector2.ZERO, Vector2.ONE * (LAYER - 1))))


# ------------------------------------------------------------ doors that are no parts of their own

## How far out the car goes at each height and place, on the right.
class Flank:
	var faces := TriangleMesh.new()

	func _init(parts: Array[Piece]) -> void:
		var all := PackedVector3Array()
		for p in parts:
			if p.part != WHEEL and "mirror" not in p.name and "interior" not in p.name and "_void" not in p.name:
				for i in p.idx:
					all.append(p.v[i])
		faces.create_from_faces(all)

	func out(z: float, y: float) -> float:
		var hit := faces.intersect_segment(Vector3(3, y, z), Vector3(0, y, z))
		return hit.position.x if not hit.is_empty() else 0.0


## Cuts them out, as they are drawn on the car, and gives them and the holes edges.
func _cut(parts: Array[Piece], about: Dictionary, car: Dictionary) -> Array[Piece]:
	var side := Flank.new(parts)
	var fields: Array[PackedVector2Array] = []
	for field: Array in about.cut:
		var q := PackedVector2Array()
		for i in range(0, field.size(), 2):
			q.append(Vector2(field[i], field[i + 1]))
		if Geometry2D.is_polygon_clockwise(q):
			q.reverse()
		fields.append(q)
	var out: Array[Piece] = []
	for p in parts:
		if p.part == WHEEL or p.box.end.z < fields[0][0].x - 0.5:
			out.append(p)
			continue
		var into: Array[Piece] = [p.like()] # the body, and then the doors, left and right in turn
		for k in fields.size() * 2:
			into.append(p.like())
		for i in range(0, p.idx.size(), 3):
			_share(p, i, fields, side, into)
		for k in into.size():
			if into[k].idx.is_empty():
				continue
			into[k].door = k
			into[k].tidy()
			out.append(into[k])
	var rows: Array[AABB] = []
	for k in fields.size():
		var box := Rect2(fields[k][0], Vector2.ZERO)
		for q in fields[k]:
			box = box.expand(q)
		rows.append(AABB(Vector3(-car.wide, box.position.y, box.position.x), Vector3(0.1, box.size.y, box.size.x)))
		for s: float in [-1.0, 1.0]:
			for door: bool in [false, true]:
				out.append(_edge(fields[k], side, s, door, k * 2 + int(s > 0.0) + 1))
	car.rows = rows
	for p in out:
		if p.door > 0:
			p.hinge = Vector2((-1.0 if p.door % 2 == 1 else 1.0) * (car.wide as float) * 0.95, rows[(p.door - 1) / 2].position.z + 0.02)
	return out


## One triangle, to the body or to a door, or in parts to both.
func _share(p: Piece, i: int, fields: Array[PackedVector2Array], side: Flank, into: Array[Piece]) -> void:
	var at: Array[Vector3] = [p.v[p.idx[i]], p.v[p.idx[i + 1]], p.v[p.idx[i + 2]]]
	var mid := (at[0] + at[1] + at[2]) / 3.0
	var flat := PackedVector2Array([Vector2(at[0].z, at[0].y), Vector2(at[1].z, at[1].y), Vector2(at[2].z, at[2].y)])
	var least := flat[0].min(flat[1]).min(flat[2])
	var most := flat[0].max(flat[1]).max(flat[2])
	var out := side.out(mid.z, mid.y)
	if out > 0.0 and absf(mid.x) > out - 0.17:
		var area := (flat[1] - flat[0]).cross(flat[2] - flat[0])
		for k in fields.size():
			var number := k * 2 + int(mid.x > 0.0) + 1
			if absf(area) < 2e-6: # seen from its edge
				if Geometry2D.is_point_in_polygon(Vector2(mid.z, mid.y), fields[k]):
					_add(into[number], p, i, flat, flat, area)
					return
				continue
			var box := Rect2(fields[k][0], Vector2.ZERO)
			for q in fields[k]:
				box = box.expand(q)
			if most.x < box.position.x or most.y < box.position.y or least.x > box.end.x or least.y > box.end.y:
				continue
			var turned := flat.duplicate()
			var inside := Geometry2D.intersect_polygons(turned, fields[k])
			if inside.is_empty():
				continue
			for q in inside:
				_add(into[number], p, i, flat, q, area)
			var rest := Geometry2D.clip_polygons(turned, fields[k])
			for other in fields.size():
				if other == k:
					continue
				var left: Array[PackedVector2Array] = []
				for q in rest:
					for r in Geometry2D.intersect_polygons(q, fields[other]):
						_add(into[other * 2 + int(mid.x > 0.0) + 1], p, i, flat, r, area)
					left.append_array(Geometry2D.clip_polygons(q, fields[other]))
				rest = left
			for q in rest:
				_add(into[0], p, i, flat, q, area)
			return
	_add(into[0], p, i, flat, flat, 0.0)


## A part of a triangle, seen from the side.
func _add(o: Piece, p: Piece, i: int, flat: PackedVector2Array, what: PackedVector2Array, area: float) -> void:
	if what == flat:
		for k in 3:
			var j := p.idx[i + k]
			o.idx.append(o.v.size())
			o.v.append(p.v[j])
			o.n.append(p.n[j])
			o.uv.append(p.uv[j])
		return
	var from := o.v.size()
	for q in what:
		var b := (q - flat[0]).cross(flat[2] - flat[0]) / area
		var c := (flat[1] - flat[0]).cross(q - flat[0]) / area
		var a := 1.0 - b - c
		o.v.append(p.v[p.idx[i]] * a + p.v[p.idx[i + 1]] * b + p.v[p.idx[i + 2]] * c)
		o.n.append(p.n[p.idx[i]] * a + p.n[p.idx[i + 1]] * b + p.n[p.idx[i + 2]] * c)
		o.uv.append(p.uv[p.idx[i]] * a + p.uv[p.idx[i + 1]] * b + p.uv[p.idx[i + 2]] * c)
	var t := Geometry2D.triangulate_polygon(what)
	for k in range(0, t.size(), 3):
		var turn := (what[t[k + 1]] - what[t[k]]).cross(what[t[k + 2]] - what[t[k]])
		if absf(turn) < 1e-9:
			continue
		if (turn > 0.0) == (area > 0.0):
			o.idx.append_array(PackedInt32Array([from + t[k], from + t[k + 1], from + t[k + 2]]))
		else:
			o.idx.append_array(PackedInt32Array([from + t[k], from + t[k + 2], from + t[k + 1]]))


## The edge all round a door, or that of the hole it leaves.
func _edge(field: PackedVector2Array, side: Flank, s: float, door: bool, number: int) -> Piece:
	var o := Piece.new()
	o.name = "door_edge" if door else "door_frame"
	o.part = PAINT
	o.door = number if door else 0
	var mid := Vector2.ZERO
	for q in field:
		mid += q / field.size()
	var line := PackedVector2Array()
	for k in field.size():
		var a := field[k]
		var b := field[(k + 1) % field.size()]
		var steps := maxi(ceili(a.distance_to(b) / 0.14), 1)
		for i in steps:
			line.append(a.lerp(b, i / float(steps)))
	var wide := PackedFloat32Array()
	for q in line:
		var x := 0.0
		for back: float in [0.015, 0.04, 0.08]:
			var p := q + (mid - q).normalized() * back
			x = side.out(p.x, p.y)
			if x > 0.25:
				break
		wide.append(x)
	for k in line.size():
		if wide[k] < 0.25:
			wide[k] = maxf(wide[(k + 1) % line.size()], wide[k - 1])
	for k in line.size():
		var a := line[k]
		var b := line[(k + 1) % line.size()]
		var xa := wide[k]
		var xb := wide[(k + 1) % line.size()]
		if xa < 0.25 or xb < 0.25:
			continue
		var along := (b - a).normalized()
		var out := Vector2(along.y, -along.x) # they go round to the left, so this is outwards
		var n := Vector3(0, out.y, out.x) * (1.0 if door else -1.0)
		var from := o.v.size()
		var deep := 0.12
		o.v.append_array(PackedVector3Array([Vector3(s * (xa - 0.004), a.y, a.x), Vector3(s * (xb - 0.004), b.y, b.x), Vector3(s * (xb - deep), b.y, b.x), Vector3(s * (xa - deep), a.y, a.x)]))
		for i in 4:
			o.n.append(n)
			o.uv.append(Vector2.ZERO)
		var turn := (o.v[from + 1] - o.v[from]).cross(o.v[from + 2] - o.v[from])
		if turn.dot(n) < 0.0: # Godot has the front of a triangle clockwise
			o.idx.append_array(PackedInt32Array([from, from + 1, from + 2, from, from + 2, from + 3]))
		else:
			o.idx.append_array(PackedInt32Array([from, from + 2, from + 1, from, from + 3, from + 2]))
	o.measure()
	return o


## Something dark behind the grille: there is no engine there.
func _behind_the_grille(parts: Array[Piece], about: Dictionary, car: Dictionary) -> void:
	var o := Piece.new()
	o.name = "radiator"
	o.col = Color(0.02, 0.02, 0.022)
	var z: float = (car.axles[0] as AABB).get_center().z - car.wheel * 0.75
	var x: float = car.wide * 0.62
	var side := Flank.new(parts)
	var top := side.faces.intersect_segment(Vector3(0.1, 3, z), Vector3(0.1, 0, z))
	var y: float = (top.position.y if not top.is_empty() else 0.8) - 0.06
	o.v = PackedVector3Array([Vector3(x, 0.3, z), Vector3(-x, 0.3, z), Vector3(-x * 0.9, y, z), Vector3(x * 0.9, y, z)])
	for i in 4:
		o.n.append(Vector3.FORWARD)
		o.uv.append(Vector2.ZERO)
	o.idx = PackedInt32Array([0, 2, 1, 0, 3, 2])
	if about.has("engine"):
		var e: Array = about.engine
		o.v.append_array(PackedVector3Array([Vector3(-e[3], e[2], e[1]), Vector3(e[3], e[2], e[1]), Vector3(e[3], e[2], e[0]), Vector3(-e[3], e[2], e[0])]))
		for i in 4:
			o.n.append(Vector3.UP)
			o.uv.append(Vector2.ZERO)
		o.idx.append_array(PackedInt32Array([4, 6, 5, 4, 7, 6]))
	o.measure()
	parts.append(o)


## Takes the roof off a convertible, all but the frame of the windshield.
func _open_top(parts: Array[Piece]) -> void:
	var foot := 0.0
	var head := -INF
	for p in parts:
		if p.part == GLASS and "windshield" in p.name:
			foot = p.box.position.y
			head = p.box.end.z
	for p in parts:
		if p.part == WHEEL or p.part == GLASS or "seat" in p.name.get_file():
			continue
		var lined := "interior" in p.name.get_file()
		var above := foot + (0.22 if lined else -0.02)
		var frame := head + 0.06
		var kept := PackedInt32Array()
		for i in range(0, p.idx.size(), 3):
			var low := minf(p.v[p.idx[i]].y, minf(p.v[p.idx[i + 1]].y, p.v[p.idx[i + 2]].y))
			if lined:
				low = maxf(p.v[p.idx[i]].y, maxf(p.v[p.idx[i + 1]].y, p.v[p.idx[i + 2]].y))
			var back := maxf(p.v[p.idx[i]].z, maxf(p.v[p.idx[i + 1]].z, p.v[p.idx[i + 2]].z))
			if low < above or back < frame and (p.part != PAINT or low < foot + 0.2):
				kept.append_array(p.idx.slice(i, i + 3))
		p.idx = kept


# ------------------------------------------------------------ windows

## Sorts the glass by which window it is and gives it numbers and measures as
## glass.gdshader wants them. What the game keeps of each window are its four corners.
func _panes(parts: Array[Piece], _about: Dictionary, car: Dictionary) -> Array[Piece]:
	var out: Array[Piece] = []
	var glass: Array[Piece] = []
	for p in parts:
		if p.part != GLASS:
			out.append(p)
		else:
			glass.append_array(_apart(p))
	var front := INF # where the windshield is, and the last one that looks back
	var back := -INF
	for p in glass:
		if p.box.size.x > 0.3 and p.box.size.z < p.box.size.x and p.box.get_center().y > 0.8 and p.box.size.y > 0.12:
			front = minf(front, p.box.get_center().z)
			back = maxf(back, p.box.get_center().z)
	var kept: Array[Piece] = []
	for p in glass:
		var mid := p.box.get_center()
		var n := Vector3.ZERO
		for i in range(0, p.idx.size(), 3):
			var a := p.v[p.idx[i]]
			var one := (p.v[p.idx[i + 1]] - a).cross(p.v[p.idx[i + 2]] - a)
			n += one * signf(one.dot(a - Vector3(0, 0.8, (front + 0.9)))) if one != Vector3.ZERO else Vector3.ZERO
		n = n.normalized()
		var side := int(mid.x < 0.0)
		if p.box.get_longest_axis_size() < 0.42 and (mid.z < front - 0.4 or mid.y < 0.75): # the glass of a lamp
			print("    left out glass at %s, %s" % [mid.snappedf(0.01), p.box.size.snappedf(0.01)])
			continue
		if n.y > 0.9 and p.box.size.y < 0.12: # a window in the roof, which never breaks
			p.part = FIXED
			p.col = Color(0.03, 0.036, 0.04)
			out.append(p)
			continue
		if p.box.size.x > car.wide * 0.9 or absf(n.x) < 0.5:
			p.pane = 0 if mid.z < front + 0.3 else 1
			if p.pane == 1 and mid.z < back - 0.4: # one between the cab and what is behind it
				continue
		elif p.door > 0:
			p.pane = 3 - (p.door - 1) % 2 + (p.door - 1) / 2 * 2
		elif mid.z < car.rows[0].position.z + 0.35:
			p.pane = 2 + side
		else:
			p.pane = (4 if car.rows.size() == 1 else 6) + side
		kept.append(p)
	var had := kept.map(func(p: Piece) -> int: return p.idx.size() / 3)
	_outer_side(kept, front)
	print("    glass: ", range(kept.size()).map(func(i: int) -> String: return "%d: %d of %d" % [kept[i].pane, kept[i].idx.size() / 3, had[i]]))
	car.panes = []
	for k in 8:
		var all := PackedVector3Array()
		for p in kept:
			if p.pane == k:
				for i in p.idx:
					all.append(p.v[i])
		car.panes.append(_corners(all, k))
	for p in kept:
		_across(p, car.panes[p.pane])
	out.append_array(kept)
	print("    windows: ", " ".join(car.panes.map(func(q: PackedVector3Array) -> String: return "-" if q.is_empty() else "%.2f..%.2f/%.2f..%.2f" % [minf(q[0].z, q[1].z), maxf(q[0].z, q[1].z), q[0].y, q[2].y])))
	return out


## Glass with a thickness has two sides, of which one is enough, the one that looks out.
func _outer_side(glass: Array[Piece], front: float) -> void:
	var middle := Vector3(0, 0.9, front + 0.9)
	for k in 8:
		var out := 0.0
		var into := 0.0
		for drop: bool in [false, true]:
			for p in glass:
				if p.pane != k:
					continue
				var kept := PackedInt32Array()
				for i in range(0, p.idx.size(), 3):
					var a := p.v[p.idx[i]]
					var area := (p.v[p.idx[i + 1]] - a).cross(p.v[p.idx[i + 2]] - a).length()
					var looks_out := (p.n[p.idx[i]] + p.n[p.idx[i + 1]] + p.n[p.idx[i + 2]]).dot(a - middle) > 0.0
					if looks_out:
						out += area
					else:
						into += area
					if looks_out == (out > into * 0.6):
						kept.append_array(p.idx.slice(i, i + 3))
				if drop:
					p.idx = kept
			if drop and out <= into * 0.6:
				for p in glass:
					if p.pane == k:
						for i in p.n.size():
							p.n[i] = -p.n[i]


## The pieces of it that hang together.
func _apart(p: Piece) -> Array[Piece]:
	var root := PackedInt32Array()
	var known := {}
	for i in p.v.size():
		var key := Vector3i((p.v[i] * 500.0).round())
		if not known.has(key):
			known[key] = i
		root.append(known[key])
	var find := func(i: int) -> int:
		while root[i] != i:
			i = root[i]
		return i
	for i in range(0, p.idx.size(), 3):
		for k: int in [1, 2]:
			var a: int = find.call(p.idx[i])
			var b: int = find.call(p.idx[i + k])
			root[maxi(a, b)] = mini(a, b)
	var into := {}
	for i in range(0, p.idx.size(), 3):
		var r: int = find.call(p.idx[i])
		if not into.has(r):
			into[r] = PackedInt32Array()
		var line: PackedInt32Array = into[r]
		line.append_array(p.idx.slice(i, i + 3))
		into[r] = line
	var out: Array[Piece] = []
	for r: int in into:
		var o := p.like()
		o.v = p.v
		o.n = p.n
		o.uv = p.uv
		o.idx = into[r]
		o.tidy()
		out.append(o)
	return out


## The four corners of a window, anticlockwise from outside beginning at the lower left.
func _corners(all: PackedVector3Array, k: int) -> PackedVector3Array:
	if all.is_empty():
		return PackedVector3Array()
	var box := AABB(all[0], Vector3.ZERO)
	for q in all:
		box = box.expand(q)
	var right: Vector3 = [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK][k if k < 2 else 2 + k % 2]
	var mid := box.get_center()
	var w := maxf(absf(box.size.dot(right.abs())) * 0.5, 0.01)
	var h := maxf(box.size.y * 0.5, 0.01)
	var out := PackedVector3Array()
	for c: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		var best := all[0]
		var far := -INF
		for q in all:
			var d := (q - mid).dot(right) / w * c.x + (q.y - mid.y) / h * c.y
			if d > far:
				far = d
				best = q
		out.append(best)
	if out[2].distance_to(out[3]) < 0.08: # one that comes to a point
		out[2] += right * 0.04
		out[3] -= right * 0.04
	if out[0].distance_to(out[1]) < 0.08:
		out[1] += right * 0.04
		out[0] -= right * 0.04
	return out


## UV in metres from the middle of the window, UV2 which it is and how large.
func _across(p: Piece, q: PackedVector3Array) -> void:
	var right := (q[1] - q[0] + q[2] - q[3]).normalized()
	var up := (q[3] - q[0] + q[2] - q[1])
	up = (up - right * up.dot(right)).normalized()
	var flat: Array[Vector2] = []
	for c in q:
		flat.append(Vector2((c - q[0]).dot(right), (c - q[0]).dot(up)))
	var w := (flat[1].distance_to(flat[0]) + flat[2].distance_to(flat[3])) * 0.25
	var h := (flat[3].distance_to(flat[0]) + flat[2].distance_to(flat[1])) * 0.25
	for i in p.v.size():
		var at := Vector2((p.v[i] - q[0]).dot(right), (p.v[i] - q[0]).dot(up))
		var s := 0.5
		var t := 0.5
		for again in 12: # where between the four corners that is
			var here := flat[0].lerp(flat[1], s).lerp(flat[3].lerp(flat[2], s), t)
			var ds := (flat[1] - flat[0]).lerp(flat[2] - flat[3], t)
			var dt := (flat[3] - flat[0]).lerp(flat[2] - flat[1], s)
			var det := ds.cross(dt)
			if absf(det) < 1e-7:
				break
			var off := at - here
			s = clampf(s + off.cross(dt) / det, -0.2, 1.2)
			t = clampf(t + ds.cross(off) / det, -0.2, 1.2)
		p.uv[i] = Vector2((clampf(s, 0.0, 1.0) - 0.5) * 2.0 * w, (clampf(t, 0.0, 1.0) - 0.5) * 2.0 * h)
	p.out = h * 0.25 + floorf(w * 100.0)


# ------------------------------------------------------------ where people sit, and how high it is

## What the game has to know of the shape. How somebody sits follows from the cushions: as
## high as one sits on them, but with the head below the roof.
func _seats(parts: Array[Piece], about: Dictionary, car: Dictionary) -> void:
	var inside := PackedVector3Array()
	var lamp := [Vector3.ZERO, 0.0, Vector3.ZERO, 0.0]
	for p in parts:
		var file := p.name.get_file()
		if "steering_wheel" in file:
			car.wheel_at = p.box.get_center()
		if p.part in [HEAD, TAIL]:
			for i in range(0, p.idx.size(), 3):
				var a := p.v[p.idx[i]]
				var one := (p.v[p.idx[i + 1]] - a).cross(p.v[p.idx[i + 2]] - a).length()
				var mid := (a + p.v[p.idx[i + 1]] + p.v[p.idx[i + 2]]) / 3.0
				if mid.x > 0.0:
					var k := 0 if p.part == HEAD else 2
					lamp[k] += mid * one
					lamp[k + 1] += one
		if p.part not in [GLASS, WHEEL] and "steering" not in file and "mirror" not in file:
			for i in p.idx:
				inside.append(p.v[i])
	var upper := 0.0 # not the fog lights below
	for p in parts:
		if p.part == HEAD:
			upper = maxf(upper, p.box.end.y)
	lamp[0] = Vector3.ZERO
	lamp[1] = 0.0
	for p in parts:
		if p.part == HEAD:
			for i in range(0, p.idx.size(), 3):
				var a := p.v[p.idx[i]]
				var one := (p.v[p.idx[i + 1]] - a).cross(p.v[p.idx[i + 2]] - a).length()
				var mid := (a + p.v[p.idx[i + 1]] + p.v[p.idx[i + 2]]) / 3.0
				if mid.x > 0.0 and mid.y > upper - 0.2:
					lamp[0] += mid * one
					lamp[1] += one
	car.lamp = lamp[0] / maxf(lamp[1], 1e-6)
	car.tail = lamp[2] / maxf(lamp[3], 1e-6)
	print("    lamps %.3f m2 at %s, %.3f m2 at %s" % [lamp[1] * 0.5, car.lamp.snappedf(0.01), lamp[3] * 0.5, car.tail.snappedf(0.01)])
	if about.has("wheel"):
		car.wheel_at = Vector3(about.wheel[0], about.wheel[1], about.wheel[2])
	var faces := TriangleMesh.new()
	faces.create_from_faces(inside)
	var x: float = absf(car.wheel_at.x) if car.has("wheel_at") else car.wide * 0.42
	var belt: float = car.panes[2][0].y if not car.panes[2].is_empty() else 0.9
	var line := "    cushions at x %.2f under %.2f:" % [x, belt]
	for k in range(-64, 30):
		var z := k * 0.05
		if z < car.seams[0] - 0.2 or z > car.long - 0.2:
			continue
		var hit := faces.intersect_segment(Vector3(x, belt + 0.1, z), Vector3(x, 0.05, z))
		line += " %.2f:%.2f" % [z, hit.position.y if not hit.is_empty() else 0.0]
	print(line)
	if not car.has("wheel_at"): # a ring in front of the driver
		for p in parts:
			if p.part == FIXED and ("interior" in p.name or "_void" in p.name):
				for q in _apart(p):
					var at := q.box.get_center()
					if at.x < -0.2 and at.x > -0.7 and at.z < 0.0 and at.y > 0.5 and q.box.size.x > 0.12 and q.box.size.x < 0.5 and q.box.size.y > 0.1:
						print("    perhaps a steering wheel at %s, %s" % [at.snappedf(0.01), q.box.size.snappedf(0.01)])
	print("    steering wheel at ", car.get("wheel_at", "?"))
	car.seats = []
	for s: Array in about.get("seats", []):
		var hit := faces.intersect_segment(Vector3(x, s[1] + 0.3, s[0]), Vector3(x, 3.0, s[0]))
		var roof: float = hit.position.y if not hit.is_empty() and not about.get("open", false) else 1.5
		var lean := clampf(remap(roof - s[1], 0.96, 0.82, 0.2, 0.4), 0.2, 0.4) if car.seats.is_empty() else 0.07
		var high := minf(s[1], roof - 0.96 + 0.73 * (0.98 - cos(maxf(lean, 0.2))))
		car.seats.append(Vector4(x, high, s[0], lean))
		print("    seat at %.2f, %.2f high, roof %.2f: hips %.2f lower, leans %.2f" % [s[0], s[1], roof, s[1] - high, lean])
	# The floor before the seat of the driver.
	car.floor = 9.0
	if not car.seats.is_empty():
		var seat: Vector4 = car.seats[0]
		for k in 8:
			var hit := faces.intersect_segment(Vector3(x, seat.y + 0.05, seat.z - 0.36 - k * 0.05), Vector3(x, 0.05, seat.z - 0.36 - k * 0.05))
			if not hit.is_empty():
				car.floor = minf(car.floor, hit.position.y)
	print("    floor %.2f, sill %.2f, seams %s" % [car.floor, car.rows[0].position.y, car.seams])


# ------------------------------------------------------------ light

const RAYS := 40

## How much of the sky each corner sees, the car itself and the road being in the way. What
## nobody ever sees from anywhere goes, even if a door is open.
func _light(parts: Array[Piece]) -> void:
	var all := PackedVector3Array()
	var shut := PackedVector3Array()
	for p in parts:
		if p.part == GLASS:
			continue
		if "mirror" in p.name or "bar" in p.name.get_file() or "rail" in p.name.get_file(): # they would leave stains
			continue
		for i in p.idx:
			shut.append(p.v[i])
			if p.door == 0:
				all.append(p.v[i])
	var closed := TriangleMesh.new()
	closed.create_from_faces(shut)
	var open := TriangleMesh.new()
	open.create_from_faces(all)
	var ways := PackedVector3Array()
	for k in RAYS:
		var y := 1.0 - (k + 0.5) / RAYS
		var r := sqrt(1.0 - y * y)
		ways.append(Vector3(cos(k * 2.39996) * r, y, sin(k * 2.39996) * r))
	for p in parts:
		var coat := _skin(p) and "edge" not in p.name and "frame" not in p.name
		p.lit.resize(p.v.size())
		var hidden := PackedByteArray()
		hidden.resize(p.v.size())
		if p.part == GLASS:
			p.lit.fill(1.0)
			continue
		for i in p.v.size():
			var out := p.n[i].normalized()
			if out == Vector3.ZERO:
				out = Vector3.UP
			var side := out.cross(Vector3.UP if absf(out.y) < 0.9 else Vector3.RIGHT).normalized()
			var b := Basis(side, out, side.cross(out))
			var from := p.v[i] + out * (0.035 if coat else 0.004) # not what the gap beside a door does
			var sky := 0.0
			var whole := 0.0
			var seen := false
			for w in ways:
				var way := b * w
				var to := from + way * 3.0
				if way.y < 0.0:
					to = from + way * minf(3.0, maxf(from.y, 0.0) / -way.y)
				whole += w.y
				if closed.intersect_segment(from, to).is_empty():
					sky += w.y * (1.0 if way.y >= 0.0 else 0.45)
					seen = true
				elif not seen and p.door == 0 and open.intersect_segment(from, to).is_empty():
					seen = true
			p.lit[i] = lerpf(0.6 if coat else 0.28, 1.0, clampf(sky / (whole * 0.72), 0.0, 1.0))
			hidden[i] = int(not seen)
		if p.door == 0 and p.part != WHEEL:
			var left := PackedInt32Array()
			for i in range(0, p.idx.size(), 3):
				if not (hidden[p.idx[i]] and hidden[p.idx[i + 1]] and hidden[p.idx[i + 2]]):
					left.append_array(p.idx.slice(i, i + 3))
			p.idx = left


# ------------------------------------------------------------ simpler

func _fine(p: Piece) -> float:
	var file := p.name.get_file()
	if _skin(p):
		return 1.0
	if p.part in [HEAD, TAIL, SIREN_L, SIREN_R]:
		return 1.0
	if p.part == WHEEL:
		return 1.2
	if "seat" in file or "interior" in file or "dash" in file or "doorcard" in file or "steering" in file or "_void" in file:
		return 4.0
	if "bottom" in file.get_slice("_", 0) or "body_inner" in file:
		return 4.0
	return 1.6


## The whole car with no more triangles than that, as the two surfaces of a mesh.
func _simpler(parts: Array[Piece], most: int, small: float, car: Dictionary, plain_wheels := -1) -> Array:
	var tools: Array = []
	for p in parts:
		tools.append(Shrink.new(p.v, p.n, p.uv, p.idx))
	var e := 0.0004
	while e < (0.03 if most == NEAR else 0.09):
		var sum := 0
		for k in parts.size():
			tools[k].run(e * _fine(parts[k]), 2)
			sum += tools[k].count
		if sum <= most:
			break
		e *= 1.25
	var o: _Out
	while o == null or o.idx.size() / 3 > most and small < 0.5: # without more and more of the smallest things
		if o != null:
			small *= 1.3
		o = _Out.new()
		for k in parts.size():
			if parts[k].part != GLASS:
				_put(o, parts[k], tools[k].done(small if parts[k].part in [FIXED, PAINT, LIVERY] else 0.0))
	if plain_wheels >= 0:
		_plain_wheels(o, car, plain_wheels)
	var g := _Out.new()
	for k in parts.size():
		if parts[k].part == GLASS:
			_put(g, parts[k], tools[k].done(0.0))
	(car.many as Array).append((o.idx.size() + g.idx.size()) / 3)
	if o.idx.size() / 3 > most * 1.1:
		for k in parts.size():
			if tools[k].count > 60:
				print("      %s: %d of %d" % [parts[k].name.get_file(), tools[k].count, parts[k].idx.size() / 3])
	print("    within %.1f mm and without what is less than %.0f mm: %d and %d of glass" % [e * 1000.0, small * 1000.0, o.idx.size() / 3, g.idx.size() / 3])
	return [o.arrays(), g.arrays()]


## Wheels with few corners, and on them what they look like from the side.
func _plain_wheels(o: _Out, car: Dictionary, m: int) -> void:
	for k in 4:
		var axle: AABB = car.axles[k]
		var s := -1.0 if k % 2 == 0 else 1.0
		var hub := axle.get_center()
		var out := maxf(absf(axle.position.x), absf(axle.end.x))
		var into := minf(absf(axle.position.x), absf(axle.end.x))
		into = maxf(into, out - 0.26)
		var from := o.v.size()
		for ring in 3: # the face, and the tread from outside to inside
			for i in 12:
				var a := i * TAU / 12.0
				var round_ := Vector3(0, sin(a), cos(a))
				o.v.append(Vector3(s * (out if ring < 2 else into), hub.y, hub.z) + round_ * car.wheel)
				o.n.append(Vector3(s, 0, 0) if ring == 0 else round_)
				o.c.append(Color.WHITE if ring == 0 else Color(0.03, 0.03, 0.032))
				o.uv.append(Vector2(WHEEL, axle.get_center().x * s))
				o.uv2.append(Vector2(hub.z, hub.y))
				var uv := _on_picture(o.v[-1] * Vector3(-1, 1, 1) if s > 0.0 else o.v[-1], 0, car, m)
				o.at.append_array(PackedFloat32Array([uv.x, uv.y, -1.0 if ring == 0 else 0.0]))
		for i in range(1, 11):
			_tri(o, from, from + i, from + i + 1, Vector3(s, 0, 0))
		for i in 12:
			var j := (i + 1) % 12
			var up := o.n[from + 12 + i]
			_tri(o, from + 12 + i, from + 12 + j, from + 24 + i, up)
			_tri(o, from + 24 + i, from + 12 + j, from + 24 + j, up)
			if i > 0 and i < 11: # the side toward the middle, seen under the car
				_tri(o, from + 24, from + 24 + i, from + 25 + i, Vector3(-s, 0, 0))


class _Out:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var at := PackedFloat32Array()
	var idx := PackedInt32Array()

	func arrays() -> Array:
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = v
		a[Mesh.ARRAY_NORMAL] = n
		a[Mesh.ARRAY_COLOR] = c
		a[Mesh.ARRAY_TEX_UV] = uv
		a[Mesh.ARRAY_TEX_UV2] = uv2
		a[Mesh.ARRAY_CUSTOM0] = at
		a[Mesh.ARRAY_INDEX] = idx
		return a


func _put(o: _Out, p: Piece, idx: PackedInt32Array) -> void:
	var known := {}
	for i in range(0, idx.size(), 3):
		var shift := Vector2.ZERO
		if p.slot.x >= 0.0 and p.part != GLASS: # a picture that goes on over its edge begins anew
			var least := p.uv[idx[i]].min(p.uv[idx[i + 1]]).min(p.uv[idx[i + 2]])
			shift = (least + Vector2.ONE * 0.0005).floor()
		var flat := (p.v[idx[i + 2]] - p.v[idx[i]]).cross(p.v[idx[i + 1]] - p.v[idx[i]])
		var large := flat.length() > (0.006 if p.part == FIXED else 0.0)
		flat = flat.normalized()
		var most := maxf(p.lit[idx[i]], maxf(p.lit[idx[i + 1]], p.lit[idx[i + 2]]))
		for k in 3:
			var j := idx[i + k]
			# Where a panel ends its light can be that of the edge it is folded over.
			var bent := p.part in [FIXED, PAINT, LIVERY] and large and p.n[j].normalized().dot(flat) < 0.75
			var lit := p.lit[j] if not bent else maxf(p.lit[j], most * 0.9)
			var key := Vector4i(j, int(shift.x), int(shift.y), i + 1 if bent else 0)
			if not known.has(key):
				known[key] = o.v.size()
				o.v.append(p.v[j])
				o.n.append(p.n[j].normalized() if not bent else flat)
				o.c.append(Color(p.col.r * lit, p.col.g * lit, p.col.b * lit))
				if p.part == GLASS:
					o.uv.append(p.uv[j])
					o.uv2.append(Vector2(p.pane, p.out))
					o.at.append_array(PackedFloat32Array([p.door, p.hinge.x, p.hinge.y]))
					o.idx.append(known[key])
					continue
				if p.part == WHEEL:
					o.uv.append(Vector2(p.part, p.out))
				else:
					o.uv.append(Vector2(p.part, p.door))
				o.uv2.append(p.hinge)
				var at := (p.uv[j] - shift).clamp(Vector2.ZERO, Vector2.ONE)
				if p.part == PLATE: # the shader says which of them it is
					at = Vector2(fposmod(at.x * 6.0, 1.0) / 6.0, fposmod(at.y * 12.0, 1.0) / 12.0)
				at = at * p.slot.w + Vector2(p.slot.y, p.slot.z)
				o.at.append_array(PackedFloat32Array([at.x, at.y, p.slot.x + 1.0]))
			o.idx.append(known[key])


# ------------------------------------------------------------ from afar

const CUTS := 80
var about_shapes: Array[String] = []

## How the car goes round at so many places along its length, on the right side: where the
## side begins, where it is widest, its shoulder, the edge of the roof, and the middle on top.
func _contours(parts: Array[Piece], about: Dictionary, car: Dictionary) -> void:
	var all := PackedVector3Array()
	for p in parts:
		var file := p.name.get_file()
		if p.part == WHEEL or "mirror" in p.name or "antenna" in file or "rail" in file or "rack" in file and p.part != LIVERY or p.part in [SIREN_L, SIREN_R] or "lightbar" in file or "rooflight" in file:
			continue
		if about.get("open", false) and p.part == GLASS:
			continue
		for i in p.idx:
			all.append(p.v[i])
	var faces := TriangleMesh.new()
	faces.create_from_faces(all)
	var low: float = minf(car.rows[0].position.y, 0.5)
	car.low = low
	var lines: Array[PackedVector2Array] = []
	for k in CUTS + 1:
		var z := lerpf(-car.long, car.long, k / float(CUTS))
		z = clampf(z, -car.long + 0.03, car.long - 0.03)
		var those := PackedVector2Array()
		var top := 0.0
		for j in 44:
			var y := lerpf(low, car.high + 0.05, j / 43.0)
			var hit := faces.intersect_segment(Vector3(2.0, y, z), Vector3(0.0, y, z))
			if not hit.is_empty():
				those.append(Vector2(hit.position.x, y))
		for i in 14:
			var x: float = 0.02 + i / 13.0 * (car.wide - 0.03)
			var hit := faces.intersect_segment(Vector3(x, 3.4, z), Vector3(x, low, z))
			if not hit.is_empty():
				those.append(Vector2(x, hit.position.y))
				if i == 0:
					top = hit.position.y
		if those.is_empty():
			lines.append(lines[-1] if not lines.is_empty() else PackedVector2Array([Vector2(0.5, low), Vector2(0.5, 0.5), Vector2(0.5, 0.6), Vector2(0.5, 0.6), Vector2(0, 0.6)]))
			continue
		var line := PackedVector2Array([Vector2(0, 9)])
		for d: Vector2 in [Vector2(1.0, 0.0), Vector2.from_angle(0.25), Vector2.from_angle(1.05)]:
			var best := those[0]
			for q in those:
				if q.dot(d) > best.dot(d):
					best = q
			line.append(best)
		line[0] = Vector2(line[1].x * 0.97, low) # past the wheels as well: the picture shows them
		line.append(Vector2(0, maxf(top, low + 0.05)))
		lines.append(line)
	car.lines = lines


## The whole car as a hull with so few cuts through it as possible, and pictures of the car on
## it. `fine` has lamps and round wheels.
func _hull(parts: Array[Piece], car: Dictionary, m: int, cuts: int, fine: bool) -> Array:
	var lines: Array[PackedVector2Array] = car.lines
	var at := PackedInt32Array([0, CUTS])
	while at.size() < cuts:
		var worst := -1
		var off := 0.0
		for i in at.size() - 1:
			for k in range(at[i] + 1, at[i + 1]):
				var e := 0.0
				for j in 5:
					e += lines[k][j].distance_to(lines[at[i]][j].lerp(lines[at[i + 1]][j], (k - at[i]) / float(at[i + 1] - at[i])))
				if e > off:
					off = e
					worst = k
		if worst < 0:
			break
		at.append(worst)
		at.sort()
	var o := _Out.new()
	var use := PackedInt32Array([0, 1, 2, 3, 4]) if fine else PackedInt32Array([0, 2, 3, 4])
	var ring := func(k: int) -> PackedVector3Array:
		var z: float = lerpf(-car.long, car.long, k / float(CUTS))
		var out := PackedVector3Array()
		for j in use:
			out.append(Vector3(lines[k][j].x, lines[k][j].y, z))
		for j in range(use.size() - 2, -1, -1):
			out.append(Vector3(-lines[k][use[j]].x, lines[k][use[j]].y, z))
		return out
	var rings: Array[PackedVector3Array] = []
	for k in at:
		rings.append(ring.call(k))
	var n := rings[0].size()
	for j in n - 1: # a strip along the car at a time, smooth along it and with an edge beside it
		var flat := PackedVector3Array()
		for i in rings.size() - 1:
			var across := rings[i][j + 1] - rings[i][j] + rings[i + 1][j + 1] - rings[i + 1][j]
			var along := rings[i + 1][j] - rings[i][j] + rings[i + 1][j + 1] - rings[i][j + 1]
			flat.append(across.cross(along).normalized())
		for i in rings.size() - 1:
			var q := PackedVector3Array([rings[i][j], rings[i + 1][j], rings[i + 1][j + 1], rings[i][j + 1]])
			if (q[2] - q[0]).cross(q[3] - q[1]).length() < 1e-4:
				continue
			var before := (flat[maxi(i - 1, 0)] + flat[i]).normalized() if flat[maxi(i - 1, 0)].dot(flat[i]) > 0.8 else flat[i]
			var after := (flat[mini(i + 1, flat.size() - 1)] + flat[i]).normalized() if flat[mini(i + 1, flat.size() - 1)].dot(flat[i]) > 0.8 else flat[i]
			_quad(o, q, PackedVector3Array([before, after, after, before]), _view(flat[i]), car, m)
	for end in 2:
		var r := rings[-end]
		var out := Vector3(0, 0, -1.0 if end == 0 else 1.0)
		for j in range(0, n / 2):
			if j + 1 >= n - 2 - j:
				_quad(o, PackedVector3Array([r[j], r[j + 1], r[n - 1 - j], r[n - 1 - j]]), PackedVector3Array([out, out, out, out]), 2 + end, car, m)
				break
			_quad(o, PackedVector3Array([r[j], r[j + 1], r[n - 2 - j], r[n - 1 - j]]), PackedVector3Array([out, out, out, out]), 2 + end, car, m)
	var dark := Color(0.02, 0.02, 0.022)
	if fine: # from below, for one that lies on its roof
		var q := PackedVector3Array([rings[0][0], rings[-1][0], rings[-1][n - 1], rings[0][n - 1]])
		_flat(o, q, Vector3.DOWN, FIXED, dark)
	for k in 4:
		var axle: AABB = car.axles[k]
		var s := -1.0 if k % 2 == 0 else 1.0
		var hub := axle.get_center()
		hub.x = s * minf(maxf(absf(axle.position.x), absf(axle.end.x)), car.wide - 0.02)
		var many := 8 if fine else 5
		var turn := TAU / 8.0 if fine else PI / 4.0
		var rim := PackedVector3Array()
		for i in many:
			var a := i * turn + (PI / 8.0 if fine else PI)
			rim.append(hub + Vector3(0, sin(a), cos(a)) * car.wheel)
		var from := o.v.size()
		for p in rim:
			_corner(o, p, Vector3(s, 0, 0), 0, car, m)
		for i in range(1, many - 1):
			_tri(o, from, from + i, from + i + 1, Vector3(s, 0, 0))
		for i in many if fine else many - 1:
			var a := rim[i]
			var b := rim[(i + 1) % many]
			if fine and (a.y + b.y) * 0.5 > hub.y + 0.1:
				continue
			var in_ := Vector3(-s * 0.2, 0, 0)
			_flat(o, PackedVector3Array([a, b, b + in_, a + in_]), ((a + b) * 0.5 - hub).normalized(), FIXED, dark)
		if fine: # the side toward the middle, seen under the car
			for i in range(1, many - 1):
				var q := o.v.size()
				_flat(o, PackedVector3Array([rim[0], rim[i], rim[i + 1], rim[i + 1]]), Vector3(-s, 0, 0), FIXED, dark)
				for c in range(q, q + 4):
					o.v[c].x -= s * 0.2
	if fine:
		_lights(o, parts, car, m)
	return [o.arrays()]


## 0 from the side, 1 from above, 2 from the front, 3 from behind.
func _view(n: Vector3) -> int:
	if absf(n.x) * 1.1 >= n.y and absf(n.x) >= absf(n.z) * 0.8:
		return 0
	return 1 if n.y >= absf(n.z) * 0.7 else (2 if n.z < 0.0 else 3)


## Where a view of the car is in its cell: from which pixel on, how many of them, and
## how large the car is there in metres.
func _frame(car: Dictionary, view: int) -> Array:
	var long: float = car.long * 2.0
	var wide: float = car.wide * 2.0
	var high: float = car.high + 0.06
	var s := minf(minf(248.0 / long, 90.0 / high), 90.0 / wide)
	var t := minf(120.0 / wide, 58.0 / high)
	return [[Vector2(4, 3), Vector2(long * s, high * s)], [Vector2(4, 99), Vector2(long * s, wide * s)],
			[Vector2(4, 195), Vector2(wide * t, high * t)], [Vector2(132, 195), Vector2(wide * t, high * t)]][view]


func _on_picture(p: Vector3, view: int, car: Dictionary, m: int) -> Vector2:
	var f := _frame(car, view)
	var share: Vector2
	match view:
		0: share = Vector2(p.z / car.long * 0.5 + 0.5, 1.0 - p.y / (car.high + 0.06))
		1: share = Vector2(p.z / car.long * 0.5 + 0.5, 0.5 - p.x / car.wide * 0.5)
		2: share = Vector2(0.5 - p.x / car.wide * 0.5, 1.0 - p.y / (car.high + 0.06))
		3: share = Vector2(0.5 + p.x / car.wide * 0.5, 1.0 - p.y / (car.high + 0.06))
	var px: Vector2 = (f[0] as Vector2) + share.clamp(Vector2(0.004, 0.004), Vector2(0.996, 0.996)) * (f[1] as Vector2) + Vector2(m % CELLS.x, m / CELLS.x) * CELL
	return px / Vector2(CELLS * CELL)


func _corner(o: _Out, p: Vector3, n: Vector3, view: int, car: Dictionary, m: int) -> void:
	var uv := _on_picture(p, view, car, m)
	o.v.append(p)
	o.n.append(n)
	o.c.append(Color.WHITE)
	o.uv.append(Vector2(PICTURE, 0))
	o.uv2.append(Vector2.ZERO)
	o.at.append_array(PackedFloat32Array([uv.x, uv.y, 0.0]))


## Turned so that its front is on that side.
func _tri(o: _Out, a: int, b: int, c: int, out: Vector3) -> void:
	var is_out := (o.v[b] - o.v[a]).cross(o.v[c] - o.v[a]).dot(out) < 0.0 # clockwise is the front
	o.idx.append_array(PackedInt32Array([a, b, c] if is_out else [a, c, b]))


func _quad(o: _Out, q: PackedVector3Array, n: PackedVector3Array, view: int, car: Dictionary, m: int) -> void:
	var from := o.v.size()
	for i in 4:
		_corner(o, q[i], n[i], view, car, m)
	var out := (n[0] + n[1] + n[2] + n[3])
	for t: Array in [[0, 1, 2], [0, 2, 3]]:
		if (q[t[1]] - q[t[0]]).cross(q[t[2]] - q[t[0]]).length() > 1e-5:
			_tri(o, from + t[0], from + t[1], from + t[2], out)


func _flat(o: _Out, q: PackedVector3Array, n: Vector3, part: int, col: Color) -> void:
	var from := o.v.size()
	for i in 4:
		o.v.append(q[i])
		o.n.append(n)
		o.c.append(col)
		o.uv.append(Vector2(part, 0))
		o.uv2.append(Vector2.ZERO)
		o.at.append_array(PackedFloat32Array([0, 0, 0]))
	_tri(o, from, from + 1, from + 2, n)
	_tri(o, from, from + 2, from + 3, n)


## Its lamps, which one sees from far off at night.
func _lights(o: _Out, parts: Array[Piece], car: Dictionary, m: int) -> void:
	var hull := TriangleMesh.new()
	var all := PackedVector3Array()
	for i in o.idx:
		all.append(o.v[i])
	hull.create_from_faces(all)
	var ahead := INF
	for p in parts:
		if p.part in [SIREN_L, SIREN_R]:
			ahead = minf(ahead, p.box.position.z)
	for part: int in [HEAD, TAIL, SIREN_L, SIREN_R]:
		var box := AABB()
		var tint := Vector3.ZERO
		var those := PackedVector3Array()
		for p in parts:
			if p.part != part:
				continue
			for i in range(0, p.idx.size(), 3):
				var mid := (p.v[p.idx[i]] + p.v[p.idx[i + 1]] + p.v[p.idx[i + 2]]) / 3.0
				if part in [HEAD, TAIL] and (mid.x < 0.0 or absf(mid.z) < car.long * 0.55 or part == HEAD and (absf(mid.y - car.lamp.y) > 0.11 or absf(mid.x - car.lamp.x) > 0.25)):
					continue
				if part == TAIL and (absf(mid.y - car.tail.y) > 0.2 or absf(mid.x - car.tail.x) > 0.25):
					continue
				if part in [SIREN_L, SIREN_R] and mid.z > ahead + 0.45:
					continue
				if box == AABB():
					box = AABB(mid, Vector3.ZERO)
				for k in 3:
					box = box.expand(p.v[p.idx[i + k]])
					those.append(p.v[p.idx[i + k]])
				if p.slot.x >= 0.0:
					var c := _seen(p, (p.uv[p.idx[i]] + p.uv[p.idx[i + 1]] + p.uv[p.idx[i + 2]]) / 3.0).srgb_to_linear()
					tint += Vector3(c.r, c.g, c.b)
		if box == AABB():
			continue
		if part in [HEAD, TAIL]:
			# lying on the hull, with the picture of the lamp on it for the day
			var out := Vector3(0, 0, -1.0 if part == HEAD else 1.0)
			var last := box.get_center().z
			var grid := PackedVector3Array()
			for i in 4:
				for k in 2:
					var q := Vector3(lerpf(box.position.x, box.end.x, i / 3.0), lerpf(box.position.y, box.end.y, k), 0)
					var hit := hull.intersect_segment(q + out * 4.0, q)
					last = hit.position.z if not hit.is_empty() else last
					grid.append(Vector3(q.x, q.y, last + out.z * 0.02))
			for s: float in [-1.0, 1.0]:
				for i in 3:
					var from := o.v.size()
					for p: Vector3 in [grid[i * 2], grid[i * 2 + 1], grid[i * 2 + 3], grid[i * 2 + 2]]:
						var q := Vector3(p.x * s, p.y, p.z)
						var uv := _on_picture(q, 2 if part == HEAD else 3, car, m)
						o.v.append(q)
						o.n.append(out)
						o.c.append(Color.WHITE)
						o.uv.append(Vector2(part, 0))
						o.uv2.append(Vector2.ZERO)
						o.at.append_array(PackedFloat32Array([uv.x, uv.y, -1.0]))
					_tri(o, from, from + 1, from + 2, out)
					_tri(o, from, from + 2, from + 3, out)
		else:
			tint *= 0.35 / maxf(maxf(tint.x, tint.y), maxf(tint.z, 0.001))
			var c := Color(tint.x, tint.y, tint.z)
			if box.size.y > 0.16:
				box = AABB(Vector3(box.position.x, box.get_center().y - 0.07, box.position.z), Vector3(box.size.x, 0.14, box.size.z))
			var a := box.position
			var b := box.end
			_flat(o, PackedVector3Array([Vector3(a.x, a.y, a.z), Vector3(b.x, a.y, a.z), Vector3(b.x, b.y, a.z), Vector3(a.x, b.y, a.z)]), Vector3.FORWARD, part, c)
			_flat(o, PackedVector3Array([Vector3(a.x, a.y, b.z), Vector3(b.x, a.y, b.z), Vector3(b.x, b.y, b.z), Vector3(a.x, b.y, b.z)]), Vector3.BACK, part, c)
			_flat(o, PackedVector3Array([Vector3(a.x, b.y, a.z), Vector3(b.x, b.y, a.z), Vector3(b.x, b.y, b.z), Vector3(a.x, b.y, b.z)]), Vector3.UP, part, c)
			var x := a.x if part == SIREN_L else b.x
			_flat(o, PackedVector3Array([Vector3(x, a.y, a.z), Vector3(x, a.y, b.z), Vector3(x, b.y, b.z), Vector3(x, b.y, a.z)]), Vector3.LEFT if part == SIREN_L else Vector3.RIGHT, part, c)


const EYE := """
shader_type spatial;
render_mode unshaded, cull_disabled;
uniform sampler2DArray sheets : source_color, repeat_disable, filter_linear_mipmap;
uniform bool mask = false;
varying flat int part;
varying vec3 at;
void vertex() {
	part = int(UV.x + 0.5);
	at = CUSTOM0.xyz;
}
void fragment() {
	vec3 col = COLOR.rgb;
	if (at.z > 0.5) {
		vec4 seen = texture(sheets, vec3(at.xy, at.z - 1.0));
		col = col * seen.rgb + vec3(0.12) * seen.a;
	}
	ALBEDO = mask ? vec3(part == 1 ? 1.0 : 0.0) : col;
}
"""

const PANE := """
shader_type spatial;
render_mode unshaded, cull_disabled;
uniform bool mask = false;
varying float high;
void vertex() {
	high = VERTEX.y;
}
void fragment() {
	ALBEDO = mask ? vec3(0.0) : mix(vec3(0.02, 0.026, 0.03), vec3(0.07, 0.085, 0.095), fract(high));
}
"""

## Every car from the side, from above, from the front and from behind.
func _pictures(out: Dictionary) -> void:
	var sheets := Texture2DArray.new()
	var those: Array[Image] = []
	for img in layers:
		var copy: Image = img.duplicate()
		copy.generate_mipmaps()
		those.append(copy)
	sheets.create_from_images(those)
	var eyes: Array[ShaderMaterial] = []
	for code: String in [EYE, PANE]:
		var mat := ShaderMaterial.new()
		mat.shader = Shader.new()
		mat.shader.code = code
		eyes.append(mat)
	eyes[0].set_shader_parameter("sheets", sheets)
	var port := SubViewport.new()
	port.transparent_bg = true
	port.own_world_3d = true
	port.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(port)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.near = 0.05
	cam.far = 20.0
	port.add_child(cam)
	var all := Image.create_empty(CELLS.x * CELL, CELLS.y * CELL, false, Image.FORMAT_RGBA8)
	for m: int in out.cars.size():
		var car: Dictionary = out.cars[m]
		var mesh := ArrayMesh.new()
		for s in car.near.size():
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, car.near[s], [], {}, Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
			mesh.surface_set_material(s, eyes[s])
		var node := MeshInstance3D.new()
		node.mesh = mesh
		port.add_child(node)
		for view in 4:
			var f := _frame(car, view)
			var px := Vector2i((f[1] as Vector2).ceil())
			port.size = px * 4
			var high: float = car.high + 0.06
			cam.size = [high, car.wide * 2.0, high, high][view]
			match view:
				0: cam.look_at_from_position(Vector3(-8, high * 0.5, 0), Vector3(0, high * 0.5, 0))
				1: cam.look_at_from_position(Vector3(0, 9, 0), Vector3.ZERO, Vector3.RIGHT)
				2: cam.look_at_from_position(Vector3(0, high * 0.5, -9), Vector3(0, high * 0.5, 0))
				3: cam.look_at_from_position(Vector3(0, high * 0.5, 9), Vector3(0, high * 0.5, 0))
			var seen: Array[Image] = []
			for mask: bool in [false, true]:
				for mat in eyes:
					mat.set_shader_parameter("mask", mask)
				for again in 3:
					await process_frame
				RenderingServer.force_draw()
				var img := port.get_texture().get_image()
				img.convert(Image.FORMAT_RGBA8)
				seen.append(img)
			_spread(seen[0])
			for img in seen:
				img.resize(px.x, px.y, Image.INTERPOLATE_LANCZOS)
			var at := Vector2i(f[0]) + Vector2i(m % CELLS.x, m / CELLS.x) * CELL
			for y in range(-3, px.y + 3):
				for x in range(-3, px.x + 3):
					var q := Vector2i(clampi(x, 0, px.x - 1), clampi(y, 0, px.y - 1))
					var c := seen[0].get_pixelv(q)
					var spot := at + Vector2i(x, y)
					if spot.x >= 0 and spot.y >= 0 and spot.x < all.get_width() and spot.y < all.get_height():
						all.set_pixelv(spot, Color(c.r, c.g, c.b, seen[1].get_pixelv(q).r))
		node.queue_free()
	if OS.get_environment("DIR") != "":
		all.save_png(OS.get_environment("DIR").path_join("afar.png"))
	out.afar_size = all.get_size()
	all.generate_mipmaps()
	all.compress_from_channels(Image.COMPRESS_S3TC, Image.USED_CHANNELS_RGBA)
	out.afar = all.get_data()


## Where there is nothing of the car the colour next to it goes on, so that no edge shows.
func _spread(img: Image) -> void:
	var w := img.get_width()
	var h := img.get_height()
	for y in h:
		var last := -1
		for x in w:
			if img.get_pixel(x, y).a > 0.9:
				if last < x - 1:
					var a := img.get_pixel(last, y) if last >= 0 else img.get_pixel(x, y)
					var b := img.get_pixel(x, y)
					for q in range(last + 1, x):
						img.set_pixel(q, y, a if last >= 0 and q - last < x - q else b)
				last = x
		if last >= 0:
			var c := img.get_pixel(last, y)
			for q in range(last + 1, w):
				img.set_pixel(q, y, c)
	for x in w: # and rows with nothing at all take that of the next
		var last := -1
		for y in h:
			if img.get_pixel(x, y).a > 0.9:
				for q in range(last + 1, y):
					if last < 0 or q - last > y - q:
						img.set_pixel(x, q, img.get_pixel(x, y))
					else:
						img.set_pixel(x, q, img.get_pixel(x, last))
				last = y
		if last >= 0:
			for q in range(last + 1, h):
				img.set_pixel(x, q, img.get_pixel(x, last))


# ------------------------------------------------------------ what the game has to know

## One entry for shared/sim/car_shapes.gd.
func _shape(car: Dictionary, m: int) -> String:
	var v3 := func(q: Vector3) -> String: return "Vector3(%.3f, %.3f, %.3f)" % [q.x, q.y, q.z]
	var lines: Array[PackedVector2Array] = car.lines
	var top := PackedStringArray()
	var body := PackedStringArray()
	for k in range(0, CUTS + 1, 2):
		var high := 0.0
		for q in lines[k]:
			high = maxf(high, q.y)
		top.append("%.2f" % high)
		body.append("%.2f" % minf(lines[k][2].y, high))
	var panes := PackedStringArray()
	for q: PackedVector3Array in car.panes:
		var corners := PackedStringArray()
		for c in q:
			corners.append(v3.call(c))
		panes.append("[" + ", ".join(corners) + "]")
	var seams := PackedStringArray()
	for z: float in car.seams:
		seams.append("%.3f" % z)
	var seats := PackedStringArray()
	for s: Vector4 in car.seats:
		seats.append("Vector4(%.3f, %.3f, %.3f, %.2f)" % [s.x, s.y, s.z, s.w])
	return "	{ # %s\n" % CARS[m].from \
			+ "		size = %s, base = %.3f, track = %.3f, shift = %.3f, wheel = %.3f,\n" % [v3.call(Vector3(car.wide, car.high, car.long)), car.base, car.axles[1].get_center().x, (car.axles[0].get_center().z + car.axles[2].get_center().z) * 0.5, car.wheel] \
			+ "		seams = [%s], sill = %.3f, floor = %.3f,\n" % [", ".join(seams), car.rows[0].position.y, car.floor] \
			+ "		seats = [%s], steering = %s,\n" % [", ".join(seats), v3.call(car.get("wheel_at", Vector3.ZERO))] \
			+ "		lamp = %s, tail = %s,\n" % [v3.call(car.lamp), v3.call(car.tail)] \
			+ "		top = [%s],\n" % ", ".join(top) \
			+ "		body = [%s],\n" % ", ".join(body) \
			+ "		panes = [%s],\n	},\n" % ",\n				".join(panes)


# ------------------------------------------------------------ keeping it

func _save(out: Dictionary) -> void:
	for car: Dictionary in out.cars:
		for key: String in car.keys():
			if key not in ["near", "mid", "far", "toy"]:
				car.erase(key)
			else:
				for a: Array in car[key]:
					_round(a)
	var text := "class_name CarShapes\nextends RefCounted\n## What the cars are like, measured by tools/models/cars.gd, which writes this: see CarShape.\n\nconst ALL: Array[Dictionary] = [\n" + "".join(about_shapes) + "]\n"
	FileAccess.open(SHAPES if OS.get_environment("DIR") == "" else OS.get_environment("DIR").path_join("car_shapes.gd"), FileAccess.WRITE).store_string(text)
	out.size = LAYER
	out.layers = []
	for img in layers:
		img.generate_mipmaps()
		img.compress_from_channels(Image.COMPRESS_S3TC, Image.USED_CHANNELS_RGBA)
		out.layers.append(img.get_data())
	var raw := var_to_bytes(out)
	var f := FileAccess.open(OUT if OS.get_environment("DIR") == "" else OS.get_environment("DIR").path_join("cars.bin"), FileAccess.WRITE)
	f.store_32(raw.size())
	f.store_buffer(raw.compress(FileAccess.COMPRESSION_ZSTD))
	print("%d layers, %.1f MB, %.1f MB in the file" % [layers.size(), raw.size() / 1e6, f.get_length() / 1e6])


## Numbers no longer than one can see: they pack much better.
func _round(a: Array) -> void:
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var c: PackedColorArray = a[Mesh.ARRAY_COLOR]
	var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
	var uv2: PackedVector2Array = a[Mesh.ARRAY_TEX_UV2]
	var at: PackedFloat32Array = a[Mesh.ARRAY_CUSTOM0]
	for i in v.size():
		v[i] = v[i].snappedf(1.0 / 2048.0)
		n[i] = n[i].snappedf(1.0 / 128.0)
		c[i] = Color(snappedf(c[i].r, 1.0 / 128.0), snappedf(c[i].g, 1.0 / 128.0), snappedf(c[i].b, 1.0 / 128.0))
		uv[i] = uv[i].snappedf(1.0 / 1024.0)
		uv2[i] = uv2[i].snappedf(1.0 / 1024.0)
	for i in at.size():
		at[i] = snappedf(at[i], 1.0 / 4096.0)
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_NORMAL] = n
	a[Mesh.ARRAY_COLOR] = c
	a[Mesh.ARRAY_TEX_UV] = uv
	a[Mesh.ARRAY_TEX_UV2] = uv2
	a[Mesh.ARRAY_CUSTOM0] = at
