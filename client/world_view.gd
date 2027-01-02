class_name WorldView
extends Node3D
## Everything one sees of the island itself: land, streets and buildings, the sky, the
## light and the weather.
##
## The land is cut into squares of 512 m that are always there as far as one can see,
## drawn plainly. Near the camera each gives way to four finer ones, and those again,
## see TileBuilder. A square is only replaced when all four are ready, so there is
## never a hole.

const MOST_AT_ONCE := 6 ## squares being worked on
const WHILE_PLAYING := 2 ## the same while somebody looks, for the pictures need the other cores
const BUDGET := 2500 ## microseconds a frame for handing finished ones to the graphics card
const RUSH := 14000 ## the same while there is a curtain in front of it all
const PICTURE := "res://world/island_picture.bin"
const NEAR_LAYER := 1
const FAR_LAYER := 2


## From here on a tree in a finer square is as plain as one in the next coarser one.
const PLAIN_TREES := 130.0
const CARDS_FROM := 60.0 ## the same for real ones where the details end early: on cards they are no sight close up
const PLAIN_BRUSH := 70.0 ## and bushes
const SEA := 36000.0 ## metres of ocean from one side to the other
const CLOUDS := 1500.0 ## metres above the sea, where the rain comes from
const PEAKS := 420.0 ## metres above the sea, from where on one looks down on everything and sees further
const LOW := 40.0 ## metres above the ground up to which one sees everything as from the ground
const STRIDE := 16.0 ## metres one has to move before the squares are looked over again
## Each time a building that hides others comes or goes, Godot sorts all of them anew on
## every core. While squares are being built as well, that made a picture wait for up to
## 20 ms. So it is done for many at once, when nothing is being built, but at least every
## so many milliseconds. Until then the old ones do: they are the same houses.
const HIDE_SOON := 400
const HIDE_LATEST := 4000


class Tile:
	var node: Node3D
	var far_sun := false ## lit by the sun that throws no shadows
	var plain := false
	var trees := {} ## MultiMeshInstance3D -> kind and shape, of all but the plainest
	var shades: Array[MultiMeshInstance3D] = [] ## what throws their shadow where they do not
	var real := false ## which sort they are, see Settings.real_trees
	var brush: Array[MultiMeshInstance3D] = [] ## bushes, by shape where there are any
	var brush_many: Array[PackedInt32Array] = [] ## how many of them, see TileBuilder.Built
	var brush_plain := false


var isl: Island
var tiles := {} ## Vector3i (column, row, level) -> Tile
var hour := 12.0
var rain := 0.0
var rush := false ## nobody is looking yet
var slowest := 0.0 ## the most any square has taken to build, in ms

var _tasks := {} ## Vector3i -> task
var _ready_ones: Array[TileBuilder.Built] = []
var _lock := Mutex.new()
var _order: Array[Vector3i] = []
var _urgent := {}
var _sun: DirectionalLight3D
## The same sun for all that is further away than shadows reach. This renderer draws
## whatever a light with shadows falls on a second time.
var _far_sun: DirectionalLight3D
var _env: Environment
var _sky: ShaderMaterial
var _sea: MeshInstance3D
var _rain_mesh: MeshInstance3D
var _eye := Vector3.ZERO ## where the camera is
static var _lift := 0.0 ## how high it is above the ground, less LOW
static var _more := 0.0 ## metres further one sees, for being so high up
var _wet := 0.0
var _since := 99
var _thought := Vector2.INF ## where the camera was when the squares were last looked over
var _hides := {} ## square -> OccluderInstance3D, what cannot be seen through there
var _hides_due := false
var _hid_at := 0

## A bot without a window needs no houses to look at. Sixteen of them on one machine
## would otherwise measure how fast it builds those, and not the server.
static var blind := DisplayServer.get_name() == "headless" and CmdArgs.has("autopilot")

static var _kept := {} ## the far squares, which stay from the menu to the game
static var _picture: ImageTexture
static var _map: ImageTexture
static var _rehearsed := false

var _at_once := clampi(OS.get_processor_count() - 2, 2, MOST_AT_ONCE)


func _init() -> void:
	isl = Island.get_it()
	name = "World"
	prepare()


## Whatever the threads only read has to be there before they start.
static func prepare() -> void:
	Streets.get_it()
	HouseKit.prepare()
	TreeKit.prepare()
	BrushKit.prepare()
	CarKit.prepare()
	BodyKit.prepare()
	if not _rehearsed:
		_rehearsed = true
		var t := Time.get_ticks_msec()
		_rehearse()


## Everything the threads will do, done once by a single one.
##
## The first time Godot runs a line with a division of whole numbers, or with an
## operator on something whose type is only known then, it notes down how to do it
## from then on. It first marks the note as there and then writes it (GDScript's
## OPCODE_OPERATOR, 4.8). A second thread that comes by in between jumps to nowhere
## and the game is gone. Once written, the notes are only read.
static func _rehearse() -> void:
	var on := Island.get_it()
	for level in 3:
		var kit := HouseKit.new(on, level)
		var seen := {}
		for o in on.ob_kind.size():
			# Of every kind, style and number of floors one.
			var sort := on.ob_kind[o] << 12 | on.ob_look[o] & 1023 | (on.ob_look[o] >> 27 & 15) << 20
			if not seen.has(sort):
				seen[sort] = true
				if seen.size() % (level + 1) == 0 or on.ob_kind[o] != Island.OB_BLOCK:
					kit.add(o)
		for h in on.homes if level == 0 else []: # and of the homes
			var sort := h.style | int(h.flat) << 4 | h.floors << 5 | int(h.garage.is_empty()) << 8 | 1 << 21
			if not seen.has(sort):
				seen[sort] = true
				kit.hollow(h.ob)
				for o in Homes.wings(on, h.ob) if not h.flat else PackedInt32Array():
					kit.hollow(o)
		for r in on.room_ob.size():
			var sort := on.ob_look[on.room_ob[r]] & 15 | 1 << 20 | (on.ob_look[on.room_ob[r]] >> 16 & 1) << 8
			if not seen.has(sort):
				seen[sort] = true
				kit.room(r)
	# Of everything that grows some.
	var heaps: Array = [BrushKit.heap(), BrushKit.heap(), BrushKit.heap()]
	var grown := PackedInt32Array()
	grown.resize(LandColours.USE.size())
	for m in range(0, on.use.size(), 7):
		var u := on.use[m]
		if grown[u] < 12:
			grown[u] += 1
			BrushKit.wild(on, Island._cell((m % Island.M + 0.5) * Island.STEP - Island.HALF, (m / Island.M + 0.5) * Island.STEP - Island.HALF), heaps)
	# And of every kind of road one, on the ground and as a bridge.
	var keys := {}
	var roads := {}
	for e in on.edge_a.size():
		for p in range(on.edge_first[e], on.edge_first[e + 1] - 1):
			var sort := on.edge_cls[e] * 2 + on.pt_deck[p]
			if not roads.has(sort):
				roads[sort] = true
				for level in 3:
					keys[_square(on.pt_x[p], on.pt_z[p], level)] = true
	for some: PackedVector3Array in [on.clinics, on.quay_spots, on.cranes, on.lighthouses]:
		if not some.is_empty():
			keys[_square(some[0].x, some[0].z, TileBuilder.NEAR)] = true
	for p in [0, on.river_x.size() / 2]: # and a river
		if p < on.river_x.size():
			for level in 3:
				keys[_square(on.river_x[p], on.river_z[p], level)] = true
	for r in on.runways: # and an airfield
		if r[5]:
			for at: Vector2 in [Vector2(r[1], r[2]), Vector2(r[1] + 200.0, r[2] - 100.0), Vector2(r[1] + 340.0, r[2] - 220.0)]:
				keys[_square(at.x, at.y, TileBuilder.NEAR)] = true
	for key: Vector3i in keys:
		TileBuilder.build(key)


static func _square(x: float, z: float, level: int) -> Vector3i:
	var s := TileBuilder.SIZE[level]
	return Vector3i(int((x + Island.HALF) / s), int((z + Island.HALF) / s), level)


static func forget() -> void:
	_kept.clear()
	_picture = null
	_map = null


## The island from above, 5 m to a dot, for the land far away. How much lamplight
## falls on a place is what is missing from its alpha.
static func picture() -> ImageTexture:
	if _picture == null:
		_picture = _load_picture(false)
	return _picture


## The same for the map, which does without the lamps.
static var map_sea := Color.BLACK ## the colour of the sea on it, for beyond its edge

static func map_picture() -> ImageTexture:
	if _map == null:
		_map = _load_picture(true)
	return _map


static func _load_picture(plain: bool) -> ImageTexture:
	var img := Image.new()
	if img.load_webp_from_buffer(FileAccess.get_file_as_bytes(PICTURE)) != OK:
		img = Image.create(4, 4, false, Image.FORMAT_RGBA8)
		img.fill(Color("7d7f5a"))
	if plain:
		img.convert(Image.FORMAT_RGB8)
		map_sea = img.get_pixel(1, 1)
		if Settings.detail == 0:
			img.resize(img.get_width() / 2, img.get_height() / 2, Image.INTERPOLATE_BILINEAR)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _ready() -> void:
	add_to_group("world_view")
	for shader: String in ["land", "prop", "tree", "brush", "car", "person", "wisps", "beach"]:
		Looks.material(shader).set_shader_parameter("picture", picture())
	_sun = DirectionalLight3D.new()
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	_sun.shadow_bias = 0.09
	_sun.shadow_normal_bias = 2.6
	_sun.shadow_opacity = 0.88
	add_child(_sun)
	_far_sun = DirectionalLight3D.new()
	_far_sun.light_cull_mask = FAR_LAYER
	_far_sun.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	add_child(_far_sun)
	_env = Environment.new()
	_env.background_mode = Environment.BG_SKY
	_env.sky = Sky.new()
	_env.sky.radiance_size = Sky.RADIANCE_SIZE_32
	_env.sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	_sky = ShaderMaterial.new()
	_sky.shader = load("res://client/shaders/sky.gdshader")
	_env.sky.sky_material = _sky
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	_env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	_env.fog_sky_affect = 0.0
	_env.fog_enabled = true
	_env.fog_mode = Environment.FOG_MODE_DEPTH
	_env.fog_depth_curve = 1.4
	_env.ssao_radius = 2.5 # soft and wide; closer in it looks like a black pen
	_env.ssao_intensity = 9.0
	var world := WorldEnvironment.new()
	world.environment = _env
	add_child(world)
	_sea = MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(SEA, SEA)
	plane.subdivide_width = 35 # a corner every kilometre, for the depth between them is not exact
	plane.subdivide_depth = 35
	_sea.mesh = plane
	_sea.material_override = Looks.material("water")
	var ripples := _ripples()
	Looks.material("water").set_shader_parameter("ripples", ripples)
	if not isl.coast.is_empty():
		Looks.material("water").set_shader_parameter("coast", ImageTexture.create_from_image(Image.create_from_data(Island.N, Island.N, false, Image.FORMAT_L8, isl.coast)))
	Looks.material("river").set_shader_parameter("ripples", ripples)
	_sea.position.y = Island.WATER_Y
	_sea.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sea.layers = FAR_LAYER
	add_child(_sea)
	_make_rain()
	add_child(FieldLights.new())
	apply_settings()


func _exit_tree() -> void:
	for key: Vector3i in _tasks:
		WorkerThreadPool.wait_for_task_completion(_tasks[key])
	_tasks.clear()


func apply_settings() -> void:
	_sun.shadow_enabled = Settings.SHADOW_MAP[Settings.shadows] > 0
	_sun.directional_shadow_max_distance = Settings.SHADOW_REACH[Settings.shadows]
	_sun.light_cull_mask = NEAR_LAYER if _sun.shadow_enabled else NEAR_LAYER | FAR_LAYER
	_far_sun.visible = _sun.shadow_enabled
	_sky.set_shader_parameter("clouds", Settings.effects > 0)
	_look_out()
	_env.ssao_enabled = Settings.occlusion > 0
	if _env.ssao_enabled:
		RenderingServer.environment_set_ssao_quality([RenderingServer.ENV_SSAO_QUALITY_LOW, RenderingServer.ENV_SSAO_QUALITY_MEDIUM, RenderingServer.ENV_SSAO_QUALITY_HIGH][Settings.occlusion - 1], true, 0.5, 2, 50.0, 300.0)
	_since = 99
	for key: Vector3i in tiles:
		if tiles[key].node != null:
			_thin(tiles[key], key.z)
			if tiles[key].real != Settings.real_trees:
				_plant(tiles[key], key.z)
				for shape in tiles[key].brush.size():
					if tiles[key].brush[shape] != null and not tiles[key].brush_plain:
						tiles[key].brush[shape].multimesh.mesh = BrushKit.near(shape)
	var reach := _reach(TileBuilder.MID)
	Looks.material("brush").set_shader_parameter("reach", reach)
	Looks.material("ground").set_shader_parameter("reach", reach)
	PlantKit.dress()
	for shader: String in ["brush", "prop"]:
		Looks.material(shader).set_shader_parameter("leaves", 1.0 if Settings.detail > 0 else 0.0)
	Looks.material("ground").set_shader_parameter("bushes", BrushKit.SHARE[Settings.brush])


## Which sun something is lit by that is so far from the camera.
static func layer_at(off: float) -> int:
	return FAR_LAYER if off > Settings.SHADOW_REACH[Settings.shadows] else NEAR_LAYER


## How far a camera has to see.
static func far() -> float:
	return sight() * 1.02


## Where the fog has swallowed everything.
static func sight() -> float:
	return Settings.VIEW[Settings.view] + _more * 3.2


## The higher up, the further away the fog, so that there is always an island down there. It
## costs little: from up there everything is far away, and drawn as plainly.
func _look_out() -> void:
	_more = maxf(_eye.y - PEAKS, 0.0)
	_env.fog_depth_begin = Settings.FOG_FROM[Settings.view] + _more * 1.5
	_env.fog_depth_end = sight()
	var wide := maxf((sight() + Island.HALF * 1.5) / (SEA * 0.5), 1.0)
	_sea.scale = Vector3(wide, 1.0, wide)


# ------------------------------------------------------------ squares come and go

static func _off(key: Vector3i, at: Vector2) -> float:
	var s := TileBuilder.SIZE[key.z]
	var x := key.x * s - Island.HALF
	var z := key.y * s - Island.HALF
	return Vector3(maxf(maxf(x - at.x, at.x - x - s), 0.0), maxf(maxf(z - at.y, at.y - z - s), 0.0), _lift).length()


## How far below the camera the squares are, as seen by `_off`. Nobody makes out a curb from
## a plane 400 m up, and there is no time to build all of them at 300 mph.
func _height_of(at: Vector3) -> float:
	return maxf(at.y - isl.land_y(at.x, at.z) - LOW, 0.0)


## Where a square gives way to four finer ones.
static func _reach(level: int) -> float:
	return Settings.NEAR[Settings.detail] if level == TileBuilder.MID else Settings.MID[Settings.detail]


## Call every frame with where the camera is.
func follow(at: Vector3) -> void:
	if blind:
		return
	var here := Vector2(at.x, at.z)
	_eye = at
	if _more > 0.0 or at.y > PEAKS:
		_look_out()
	Looks.material("brush").set_shader_parameter("eye", here)
	_since += 1
	if _since > 9 and (_since > 90 or here.distance_to(_thought) > STRIDE):
		_since = 0
		_thought = here
		_lift = _height_of(at)
		_think(here)
	while _tasks.size() < (_at_once if rush else mini(_at_once, WHILE_PLAYING)) and not _order.is_empty():
		_start(_order.pop_front())
	var began := Time.get_ticks_usec()
	var any := false
	while Time.get_ticks_usec() - began < (RUSH if rush else BUDGET):
		_lock.lock()
		var built: TileBuilder.Built = _ready_ones.pop_front() if not _ready_ones.is_empty() else null
		_lock.unlock()
		if built == null:
			break
		_place(built)
		any = true
	if any:
		_show(here)
	var since := Time.get_ticks_msec() - _hid_at
	if _hides_due and (since > HIDE_LATEST or since > HIDE_SOON and _tasks.is_empty() and _order.is_empty()):
		_hide_behind()


func _start(key: Vector3i) -> void:
	if _tasks.has(key) or tiles.has(key):
		return
	_tasks[key] = WorkerThreadPool.add_task(_work.bind(key))


func _work(key: Vector3i) -> void:
	var b := TileBuilder.build(key)
	_lock.lock()
	_ready_ones.append(b)
	_lock.unlock()


## What is needed and what no longer is.
func _think(here: Vector2) -> void:
	_order.clear()
	var due := {}
	var n := int(Island.HALF * 2.0 / TileBuilder.SIZE[TileBuilder.FAR])
	for j in n:
		for i in n:
			var key := Vector3i(i, j, TileBuilder.FAR)
			var d := _off(key, here)
			if d < sight():
				_want(key, d, here, due)
	for key: Vector3i in due:
		if not tiles.has(key) and not _tasks.has(key):
			_order.append(key)
	_order.sort_custom(func(a: Vector3i, b: Vector3i) -> bool: return due[a] < due[b])
	for key: Vector3i in tiles.keys():
		# It goes with the bigger one it is a part of, a good way after it stopped being
		# needed, so that nobody who turns round finds it gone.
		if key.z != TileBuilder.FAR and _off(Vector3i(key.x >> 1, key.y >> 1, key.z + 1), here) > _reach(key.z + 1) * 1.18:
			tiles[key].node.queue_free()
			tiles.erase(key)
	_show(here)


func _want(key: Vector3i, d: float, here: Vector2, due: Dictionary) -> void:
	# The bare land first, everywhere; then what is close.
	due[key] = d - 1200.0 if key.z == TileBuilder.FAR else d
	if key.z == TileBuilder.NEAR or d >= _reach(key.z):
		return
	for c in 4:
		var child := Vector3i(key.x * 2 + (c & 1), key.y * 2 + (c >> 1), key.z - 1)
		_want(child, _off(child, here), here, due)


## Shows every place once, as finely as what is ready allows.
func _show(here: Vector2) -> void:
	_dress(here)
	for key: Vector3i in tiles:
		if key.z == TileBuilder.FAR:
			_reveal(key, here)
	# Those whose big square is not there yet.
	for key: Vector3i in tiles:
		if key.z != TileBuilder.FAR:
			var up := Vector3i(key.x >> (TileBuilder.FAR - key.z), key.y >> (TileBuilder.FAR - key.z), TileBuilder.FAR)
			if not tiles.has(up):
				tiles[key].node.visible = key.z == TileBuilder.NEAR or not _covered(key)
	_hides_due = true


## What is far away gets the plainer light, and plainer trees.
func _dress(here: Vector2) -> void:
	for key: Vector3i in tiles:
		if key.z != TileBuilder.NEAR:
			continue
		var tile: Tile = tiles[key]
		var off := _off(key, here)
		var far_sun := layer_at(off - STRIDE) == FAR_LAYER
		if far_sun != tile.far_sun:
			tile.far_sun = far_sun
			for c in tile.node.get_children():
				if c is GeometryInstance3D:
					(c as GeometryInstance3D).layers = FAR_LAYER if far_sun else NEAR_LAYER
		var plain := off > (PLAIN_TREES if Settings.detail > 0 else CARDS_FROM) - (STRIDE if tile.plain else 0.0) or Settings.detail == 0 and not Settings.real_trees
		if plain != tile.plain:
			tile.plain = plain
			_plant(tile, key.z)
		plain = off > PLAIN_BRUSH - (STRIDE if tile.brush_plain else 0.0) or Settings.detail == 0
		if plain != tile.brush_plain:
			tile.brush_plain = plain
			for shape in tile.brush.size():
				if tile.brush[shape] != null:
					tile.brush[shape].multimesh.mesh = BrushKit.plain(shape) if plain else BrushKit.near(shape)
		var gone := off > _reach(TileBuilder.MID) # they have all shrunk to nothing
		for m in tile.brush:
			if m != null and m.visible == gone:
				m.visible = not gone


## Lets the houses of all squares that are shown hide what is behind them, and no others.
func _hide_behind() -> void:
	_hides_due = false
	_hid_at = Time.get_ticks_msec()
	for key: Vector3i in _hides.keys():
		var hides: OccluderInstance3D = _hides[key]
		if not tiles.has(key):
			hides.queue_free()
			_hides.erase(key)
		elif hides.visible != tiles[key].node.visible:
			hides.visible = not hides.visible


func _covered(key: Vector3i) -> bool:
	if key.z == TileBuilder.NEAR:
		return tiles.has(key)
	for c in 4:
		if not _here(Vector3i(key.x * 2 + (c & 1), key.y * 2 + (c >> 1), key.z - 1)):
			return false
	return true


## Whether a square can be shown, itself or by its parts.
func _here(key: Vector3i) -> bool:
	return tiles.has(key) or key.z != TileBuilder.NEAR and _covered(key)


func _reveal(key: Vector3i, here: Vector2) -> void:
	var finer := key.z != TileBuilder.NEAR and _off(key, here) < _reach(key.z) * 1.08 and _covered(key)
	if tiles.has(key):
		tiles[key].node.visible = not finer
	elif not finer:
		return
	if key.z == TileBuilder.NEAR:
		return
	for c in 4:
		var child := Vector3i(key.x * 2 + (c & 1), key.y * 2 + (c >> 1), key.z - 1)
		if finer:
			_reveal(child, here)
		else:
			_conceal(child)


func _conceal(key: Vector3i) -> void:
	if tiles.has(key):
		tiles[key].node.visible = false
	if key.z != TileBuilder.NEAR:
		for c in 4:
			_conceal(Vector3i(key.x * 2 + (c & 1), key.y * 2 + (c >> 1), key.z - 1))


## Whether everything within `reach` stands as finely as it should.
func ready_near(at: Vector3, reach: float) -> bool:
	if blind:
		return true
	var here := Vector2(at.x, at.z)
	var s := TileBuilder.SIZE[TileBuilder.NEAR]
	reach = minf(reach, _reach(TileBuilder.MID))
	_lift = _height_of(at)
	for j in range(int((at.z - reach + Island.HALF) / s), int((at.z + reach + Island.HALF) / s) + 1):
		for i in range(int((at.x - reach + Island.HALF) / s), int((at.x + reach + Island.HALF) / s) + 1):
			var key := Vector3i(i, j, TileBuilder.NEAR)
			if _off(key, here) < reach and (not tiles.has(key) or not (tiles[key] as Tile).node.visible): # one is shown only with its neighbours
				return false
	return true


## How much of what one should see from here is there, 0 to 1.
func complete(at: Vector3) -> float:
	var due := {}
	var here := Vector2(at.x, at.z)
	_lift = _height_of(at)
	var n := int(Island.HALF * 2.0 / TileBuilder.SIZE[TileBuilder.FAR])
	for j in n:
		for i in n:
			var key := Vector3i(i, j, TileBuilder.FAR)
			var d := _off(key, here)
			if d < sight():
				_want(key, d, here, due)
	var have := 0
	for key: Vector3i in due:
		have += int(tiles.has(key))
	return float(have) / maxi(due.size(), 1)


func _place(b: TileBuilder.Built) -> void:
	var key := b.key
	if _tasks.has(key):
		WorkerThreadPool.wait_for_task_completion(_tasks[key])
		_tasks.erase(key)
	slowest = maxf(slowest, b.ms)
	if tiles.has(key):
		return
	var tile := Tile.new()
	tile.node = Node3D.new()
	var parts := _meshes(b)
	var near := key.z == TileBuilder.NEAR
	for p: Array in parts:
		if p[0] is MultiMesh:
			var m := MultiMeshInstance3D.new()
			m.multimesh = p[0]
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if near else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			m.layers = NEAR_LAYER if near else FAR_LAYER
			tile.node.add_child(m)
			if p.size() > 2:
				tile.trees[m] = p[2]
		else:
			var m := MeshInstance3D.new()
			m.mesh = p[0]
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if near and p[1] else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			m.layers = NEAR_LAYER if near else FAR_LAYER
			tile.node.add_child(m)
	for shape in b.brush.size():
		if b.brush[shape].is_empty():
			tile.brush.append(null)
			continue
		var m := MultiMeshInstance3D.new()
		m.multimesh = _many(BrushKit.near(shape), b.brush[shape])
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if BrushKit.SHADOW[shape] else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.layers = NEAR_LAYER
		tile.node.add_child(m)
		tile.brush.append(m)
	tile.brush_many = b.brush_many
	if not b.solid.is_empty() and not _hides.has(key):
		var hides := OccluderInstance3D.new()
		var box := ArrayOccluder3D.new()
		box.set_arrays(b.solid, b.solid_idx)
		hides.occluder = box
		hides.visible = false
		add_child(hides)
		_hides[key] = hides
	_plant(tile, key.z)
	tile.node.visible = false
	add_child(tile.node)
	tiles[key] = tile
	_thin(tile, key.z)


## The meshes of a square: [mesh, whether it throws a shadow] each, and which trees.
func _meshes(b: TileBuilder.Built) -> Array:
	if _kept.has(b.key):
		return _kept[b.key]
	var out := []
	if not b.ground.is_empty():
		out.append([MeshKit.to_mesh(b.ground, Looks.material("ground"), true), false])
	if not b.far_ground.is_empty():
		out.append([MeshKit.to_mesh(b.far_ground, Looks.material("land"), true), false])
	if not b.walls.is_empty():
		out.append([MeshKit.to_mesh(b.walls, Looks.material("building"), true), true])
	if not b.water.is_empty():
		out.append([MeshKit.to_mesh(b.water, Looks.material("river")), false])
	if not b.cars.is_empty():
		out.append([MeshKit.to_mesh(b.cars, Looks.material("car_many"), true), false])
	for q in b.trees.size():
		if b.trees[q].is_empty():
			continue
		if b.key.z == TileBuilder.FAR:
			out.append([_many(TreeKit.far(q), b.trees[q]), true])
		else:
			out.append([_many(TreeKit.mid(q >> 1, q & 1), b.trees[q]), true, q])
	if not b.lamps.is_empty():
		out.append([_many(Looks.lamp(b.key.z == TileBuilder.NEAR), b.lamps), true])
	if b.key.z == TileBuilder.FAR:
		_kept[b.key] = out
	return out


static func _many(mesh: Mesh, at: PackedFloat32Array) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = at.size() / 16
	mm.buffer = at
	return mm


## Gives the trees of a square the shapes they should have, plain or not and real or not.
func _plant(tile: Tile, level: int) -> void:
	tile.real = Settings.real_trees
	for m in tile.shades:
		m.queue_free()
	tile.shades.clear()
	for m: MultiMeshInstance3D in tile.trees:
		var q: int = tile.trees[m]
		var plain := level != TileBuilder.NEAR or tile.plain
		m.multimesh.mesh = TreeKit.mid(q >> 1, q & 1) if plain else TreeKit.near(q >> 1, q & 1)
		if level != TileBuilder.NEAR:
			continue
		# Real ones have holes in them. What draws the shadows would have to look at every
		# picture for that, so there is something simpler for it that nobody sees.
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if tile.real else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		if tile.real:
			var shade := MultiMeshInstance3D.new()
			shade.multimesh = _many(PlantKit.shade(q >> 1, q & 1), m.multimesh.buffer)
			shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
			shade.layers = m.layers
			tile.node.add_child(shade)
			tile.shades.append(shade)


## Far woods and bushes are drawn in part only where the graphics card has less to spare.
func _thin(tile: Tile, level: int) -> void:
	for shape in tile.brush.size():
		if tile.brush[shape] != null:
			tile.brush[shape].multimesh.visible_instance_count = tile.brush_many[shape][Settings.brush]
	if level != TileBuilder.FAR:
		return
	for c in tile.node.get_children():
		if c is MultiMeshInstance3D and c.multimesh.mesh != Looks.lamp(false):
			var mm: MultiMesh = c.multimesh
			mm.visible_instance_count = int(mm.instance_count * Settings.FAR_TREES[Settings.trees])


# ------------------------------------------------------------ light and weather

func set_time(tick: float, delta: float) -> void:
	hour = Day.hour_at(tick)
	rain = Day.rain_at(tick)
	# Streets take a while to dry.
	_wet = move_toward(_wet, 1.0 if rain > 0.1 else 0.0, delta * (0.08 if rain > 0.1 else 0.02))
	var a := (hour - 6.0) / 24.0 * TAU
	var high := sin(a)
	var day := smoothstep(-0.08, 0.3, high)
	var dusk := smoothstep(0.42, 0.02, absf(high - 0.04))
	var grey := clampf(rain * 1.2, 0.0, 1.0)
	var sun_dir := Vector3(cos(a), maxf(high, 0.12) if high > -0.05 else 0.6, 0.45).normalized()
	_sun.look_at_from_position(Vector3.ZERO, -sun_dir, Vector3.UP)
	var sun_col := Color("fff0da").lerp(Color("ff9a55"), dusk)
	_sun.light_color = sun_col.lerp(Color("7f9fc8"), 1.0 - day)
	# With shadows this renderer adds the sun as a second picture on top of the first,
	# in the colours of the screen, and that comes out brighter than the same light
	# added up properly. So each case has numbers of its own, to look alike.
	var twice := _sun.shadow_enabled
	_far_sun.transform = _sun.transform
	_far_sun.light_color = _sun.light_color
	_sun.light_energy = lerpf(0.03 if twice else 0.1, lerpf(0.5, 0.05, grey) if twice else lerpf(0.92, 0.22, grey), day)
	# The far sun is added up properly, but over the same sky light as the near one, and
	# nobody must see where one ends and the other begins. These were found by comparing
	# pictures.
	_far_sun.light_energy = lerpf(0.048, lerpf(1.33 + 0.2 * dusk, 0.3, grey), day)
	var top := Color("0c1424").lerp(Color("3f78b4").lerp(Color("7d8c93"), grey), day)
	var low := Color("1b2533").lerp(Color("b9d2e0").lerp(Color("a3adaf"), grey), day).lerp(Color("e39a68"), dusk * (1.0 - grey) * 0.75)
	_sky.set_shader_parameter("top", top)
	_sky.set_shader_parameter("low", low)
	Looks.sky(top, low)
	_sky.set_shader_parameter("sun_colour", sun_col * day)
	_sky.set_shader_parameter("sun_dir", sun_dir)
	_sky.set_shader_parameter("cloudy", lerpf(0.42, 1.0, grey))
	_sky.set_shader_parameter("dark", 1.0 - day)
	_env.ambient_light_color = Color("52677f").lerp(Color("bccfe2").lerp(Color("c9d0d3"), grey), day).lerp(Color("cfa592"), dusk * 0.4)
	_env.ambient_light_energy = lerpf(0.3, lerpf(0.33 if twice else 0.52, 0.66, grey), day)
	_env.fog_light_color = low
	_env.fog_density = 1.0
	RenderingServer.global_shader_parameter_set("night", 1.0 - smoothstep(0.02, 0.3, high))
	RenderingServer.global_shader_parameter_set("wet", _wet)
	var falls := rain_here()
	_rain_mesh.visible = falls > 0.05
	if _rain_mesh.visible:
		var m := _rain_mesh.material_override as ShaderMaterial
		m.set_shader_parameter("strength", falls * (0.45 if Settings.effects == 0 else 1.0))
		var r := isl.room_at(_eye)
		if r >= 0:
			var o := isl.room_ob[r]
			m.set_shader_parameter("dry_at", Vector4(isl.ob_x[o], isl.ob_z[o], isl.ob_c[o], isl.ob_s[o]))
			m.set_shader_parameter("dry", Vector4(isl.ob_hx[o], isl.ob_hz[o], isl.room_y[r] - 1.0, isl.room_y[r] + 30.0))
		else:
			m.set_shader_parameter("dry", Vector4.ZERO)


## How much of the rain reaches the camera: none above the clouds.
func rain_here() -> float:
	return rain * smoothstep(CLOUDS + 400.0, CLOUDS, _eye.y)


func start_wet(tick: float) -> void:
	_wet = 1.0 if Day.rain_at(tick) > 0.1 else 0.0


## Which way the water slopes, for a piece of sea that fits to itself on all sides.
static func _ripples() -> Texture2D:
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.035
	noise.fractal_octaves = 3
	var img := noise.get_seamless_image(256, 256)
	img.convert(Image.FORMAT_RGBA8)
	img.bump_map_to_normal_map(4.0)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _make_rain() -> void:
	var k := MeshKit.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for n in 1600:
		k.tag = Vector2(rng.randf(), rng.randf())
		k.quad(Vector3.ZERO, Vector3.RIGHT, Vector3.ONE, Vector3.UP, Color(rng.randf(), rng.randf(), rng.randf()), Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1))
	_rain_mesh = MeshInstance3D.new()
	_rain_mesh.mesh = MeshKit.to_mesh(k.arrays(), null)
	_rain_mesh.material_override = Looks.material("rain")
	_rain_mesh.custom_aabb = AABB(Vector3(-9000, -500, -9000), Vector3(18000, 2500, 18000))
	_rain_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_rain_mesh)
