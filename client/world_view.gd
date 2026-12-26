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
const BUDGET := 2500 ## microseconds a frame for handing finished ones to the graphics card
const RUSH := 14000 ## the same while there is a curtain in front of it all
const PICTURE := "res://world/island_picture.bin"


class Tile:
	var node: Node3D
	var busy := false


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
var _env: Environment
var _sky: ShaderMaterial
var _sea: MeshInstance3D
var _rain_mesh: MeshInstance3D
var _wet := 0.0
var _since := 99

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
	CarKit.prepare()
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
			var sort := on.ob_kind[o] << 12 | on.ob_look[o] & 1023
			if not seen.has(sort):
				seen[sort] = true
				if seen.size() % (level + 1) == 0 or on.ob_kind[o] != Island.OB_BLOCK:
					kit.add(o)
		for r in on.room_ob.size():
			var sort := on.ob_look[on.room_ob[r]] & 15 | 1 << 20 | (on.ob_look[on.room_ob[r]] >> 16 & 1) << 8
			if not seen.has(sort):
				seen[sort] = true
				kit.room(r)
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
	for p: Vector3 in [on.clinics[0], on.quay_spots[0], on.cranes[0], on.lighthouses[0]]:
		keys[_square(p.x, p.z, TileBuilder.NEAR)] = true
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
	Looks.material("land").set_shader_parameter("picture", picture())
	_sun = DirectionalLight3D.new()
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	_sun.shadow_bias = 0.09
	_sun.shadow_normal_bias = 2.6
	_sun.shadow_opacity = 0.88
	add_child(_sun)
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
	plane.size = Vector2(36000, 36000)
	_sea.mesh = plane
	_sea.material_override = Looks.material("water")
	_sea.position.y = Island.WATER_Y
	_sea.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_sea)
	_make_rain()
	apply_settings()


func _exit_tree() -> void:
	for key: Vector3i in _tasks:
		WorkerThreadPool.wait_for_task_completion(_tasks[key])
	_tasks.clear()


func apply_settings() -> void:
	_sun.shadow_enabled = Settings.SHADOW_MAP[Settings.shadows] > 0
	_sun.directional_shadow_max_distance = Settings.SHADOW_REACH[Settings.shadows]
	_sky.set_shader_parameter("clouds", Settings.effects > 0)
	_env.fog_depth_begin = Settings.FOG_FROM[Settings.view]
	_env.fog_depth_end = Settings.VIEW[Settings.view]
	_env.ssao_enabled = Settings.occlusion > 0
	if _env.ssao_enabled:
		RenderingServer.environment_set_ssao_quality([RenderingServer.ENV_SSAO_QUALITY_LOW, RenderingServer.ENV_SSAO_QUALITY_MEDIUM, RenderingServer.ENV_SSAO_QUALITY_HIGH][Settings.occlusion - 1], true, 0.5, 2, 50.0, 300.0)
	_since = 99
	for key: Vector3i in tiles:
		if tiles[key].node != null:
			_thin(tiles[key].node, key.z)


## How far a camera has to see.
static func far() -> float:
	return Settings.VIEW[Settings.view] * 1.02


# ------------------------------------------------------------ squares come and go

static func _off(key: Vector3i, at: Vector2) -> float:
	var s := TileBuilder.SIZE[key.z]
	var x := key.x * s - Island.HALF
	var z := key.y * s - Island.HALF
	return Vector2(maxf(maxf(x - at.x, at.x - x - s), 0.0), maxf(maxf(z - at.y, at.y - z - s), 0.0)).length()


## Where a square gives way to four finer ones.
static func _reach(level: int) -> float:
	return Settings.NEAR[Settings.detail] if level == TileBuilder.MID else Settings.MID[Settings.detail]


## Call every frame with where the camera is.
func follow(at: Vector3) -> void:
	if blind:
		return
	var here := Vector2(at.x, at.z)
	_since += 1
	if _since > 9:
		_since = 0
		_think(here, at.y)
	while _tasks.size() < _at_once and not _order.is_empty():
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
func _think(here: Vector2, _high: float) -> void:
	_order.clear()
	var due := {}
	var n := int(Island.HALF * 2.0 / TileBuilder.SIZE[TileBuilder.FAR])
	for j in n:
		for i in n:
			var key := Vector3i(i, j, TileBuilder.FAR)
			var d := _off(key, here)
			if d < Settings.VIEW[Settings.view]:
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
	for key: Vector3i in tiles:
		if key.z == TileBuilder.FAR:
			_reveal(key, here)
	# Those whose big square is not there yet.
	for key: Vector3i in tiles:
		if key.z != TileBuilder.FAR:
			var up := Vector3i(key.x >> (TileBuilder.FAR - key.z), key.y >> (TileBuilder.FAR - key.z), TileBuilder.FAR)
			if not tiles.has(up):
				tiles[key].node.visible = key.z == TileBuilder.NEAR or not _covered(key)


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
	for j in range(int((at.z - reach + Island.HALF) / s), int((at.z + reach + Island.HALF) / s) + 1):
		for i in range(int((at.x - reach + Island.HALF) / s), int((at.x + reach + Island.HALF) / s) + 1):
			var key := Vector3i(i, j, TileBuilder.NEAR)
			if _off(key, here) < reach and not tiles.has(key):
				return false
	return true


## How much of what one should see from here is there, 0 to 1.
func complete(at: Vector3) -> float:
	var due := {}
	var here := Vector2(at.x, at.z)
	var n := int(Island.HALF * 2.0 / TileBuilder.SIZE[TileBuilder.FAR])
	for j in n:
		for i in n:
			var key := Vector3i(i, j, TileBuilder.FAR)
			var d := _off(key, here)
			if d < Settings.VIEW[Settings.view]:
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
			tile.node.add_child(m)
		else:
			var m := MeshInstance3D.new()
			m.mesh = p[0]
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if near and p[1] else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			tile.node.add_child(m)
	tile.node.visible = false
	add_child(tile.node)
	tiles[key] = tile
	_thin(tile.node, key.z)


## The meshes of a square: [mesh, whether it throws a shadow] each.
func _meshes(b: TileBuilder.Built) -> Array:
	if _kept.has(b.key):
		return _kept[b.key]
	var out := []
	if not b.ground.is_empty():
		out.append([MeshKit.to_mesh(b.ground, Looks.material("ground")), false])
	if not b.far_ground.is_empty():
		out.append([MeshKit.to_mesh(b.far_ground, Looks.material("land")), false])
	if not b.walls.is_empty():
		out.append([MeshKit.to_mesh(b.walls, Looks.material("building")), true])
	if not b.cars.is_empty():
		out.append([MeshKit.to_mesh(b.cars, Looks.material("car_many")), false])
	for q in b.trees.size():
		if b.trees[q].is_empty():
			continue
		var mesh: Mesh
		match b.key.z:
			TileBuilder.NEAR:
				mesh = TreeKit.near(q >> 1, q & 1) if Settings.detail > 0 else TreeKit.mid(q >> 1)
			TileBuilder.MID:
				mesh = TreeKit.mid(q)
			_:
				mesh = TreeKit.far(q)
		out.append([_many(mesh, b.trees[q]), true])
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


## Far woods are drawn in part only where the graphics card has less to spare.
func _thin(node: Node3D, level: int) -> void:
	if level != TileBuilder.FAR:
		return
	for c in node.get_children():
		if c is MultiMeshInstance3D:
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
	_sun.light_energy = lerpf(0.03 if twice else 0.1, lerpf(0.5, 0.05, grey) if twice else lerpf(0.92, 0.22, grey), day)
	var top := Color("0c1424").lerp(Color("3f78b4").lerp(Color("7d8c93"), grey), day)
	var low := Color("1b2533").lerp(Color("b9d2e0").lerp(Color("a3adaf"), grey), day).lerp(Color("e39a68"), dusk * (1.0 - grey) * 0.75)
	_sky.set_shader_parameter("top", top)
	_sky.set_shader_parameter("low", low)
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
	_rain_mesh.visible = rain > 0.05
	(_rain_mesh.material_override as ShaderMaterial).set_shader_parameter("strength", rain * (0.45 if Settings.effects == 0 else 1.0))


func start_wet(tick: float) -> void:
	_wet = 1.0 if Day.rain_at(tick) > 0.1 else 0.0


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
	_rain_mesh.custom_aabb = AABB(Vector3(-9000, -500, -9000), Vector3(18000, 2000, 18000))
	_rain_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_rain_mesh)
