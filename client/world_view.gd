class_name WorldView
extends Node3D
## Everything one sees of the city itself: streets and buildings near the camera,
## the sky, the light and the weather.

const LINES := CityPlan.LINES
const AT_ONCE := 6 ## chunks being worked on

var plan: CityPlan
var chunks := {} ## Vector2i -> Node3D
var hour := 12.0
var rain := 0.0

var _busy := {} ## Vector2i -> task
var _ready_ones: Array[ChunkBuilder.Built] = []
var _lock := Mutex.new()
var _order: Array[Vector2i] = []
var _centres := {}
var _sun: DirectionalLight3D
var _env: Environment
var _sky: ShaderMaterial
var _rain_mesh: MeshInstance3D
var _wet := 0.0


func _init(p_plan: CityPlan) -> void:
	plan = p_plan
	name = "World"


func _ready() -> void:
	add_to_group("world_view")
	for i in range(-1, LINES):
		for j in range(-1, LINES):
			var u := (plan.lu[i] if i >= 0 else -960.0) * 0.5 + (plan.lu[i + 1] if i < LINES - 1 else 960.0) * 0.5
			var v := (plan.lv[j] if j >= 0 else -960.0) * 0.5 + (plan.lv[j + 1] if j < LINES - 1 else 960.0) * 0.5
			_centres[Vector2i(i, j)] = plan.to_world(u, v)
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
	_env.fog_depth_curve = 1.6
	var world := WorldEnvironment.new()
	world.environment = _env
	add_child(world)
	var sea := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(5200, 5200)
	sea.mesh = plane
	sea.material_override = Looks.material("water")
	sea.position.y = CityPlan.WATER_Y
	sea.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(sea)
	_make_rain()
	apply_settings()


func _exit_tree() -> void:
	for key: Vector2i in _busy:
		WorkerThreadPool.wait_for_task_completion(_busy[key])
	_busy.clear()


func apply_settings() -> void:
	var p := Settings.preset
	_sun.shadow_enabled = Settings.SHADOW_MAP[p] > 0
	_sun.directional_shadow_max_distance = Settings.SHADOW_REACH[p]
	_sky.set_shader_parameter("clouds", p > 0)
	_env.fog_depth_begin = Settings.VIEW[p] * 0.25
	_env.fog_depth_end = Settings.VIEW[p] * 1.02
	for c: Node3D in chunks.values():
		_set_detail(c)


# ------------------------------------------------------------ blocks come and go

## Call every frame with where the camera is.
func follow(at: Vector3) -> void:
	var reach := Settings.VIEW[Settings.preset]
	var here := Vector2(at.x, at.z)
	if Engine.get_process_frames() % 12 == 0 or chunks.is_empty():
		_order.clear()
		for key: Vector2i in _centres:
			var d := here.distance_to(_centres[key])
			if d < reach + 60.0 and not chunks.has(key) and not _busy.has(key):
				_order.append(key)
			elif d > reach + 150.0 and chunks.has(key):
				chunks[key].queue_free()
				chunks.erase(key)
		_order.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return here.distance_squared_to(_centres[a]) < here.distance_squared_to(_centres[b]))
	while _busy.size() < AT_ONCE and not _order.is_empty():
		var key: Vector2i = _order.pop_front()
		_busy[key] = WorkerThreadPool.add_task(_work.bind(key))
	_lock.lock()
	var built: ChunkBuilder.Built = _ready_ones.pop_front() if not _ready_ones.is_empty() else null
	_lock.unlock()
	if built != null:
		_place(built)


func _work(key: Vector2i) -> void:
	var b := ChunkBuilder.build(plan, key.x, key.y)
	_lock.lock()
	_ready_ones.append(b)
	_lock.unlock()


## Build what is close before anybody looks.
func hurry(at: Vector3, reach: float) -> void:
	for key: Vector2i in _centres:
		if Vector2(at.x, at.z).distance_to(_centres[key]) < reach and not chunks.has(key) and not _busy.has(key):
			_place(ChunkBuilder.build(plan, key.x, key.y))


func _place(b: ChunkBuilder.Built) -> void:
	var key := Vector2i(b.i, b.j)
	if _busy.has(key):
		WorkerThreadPool.wait_for_task_completion(_busy[key])
		_busy.erase(key)
	if chunks.has(key):
		return
	var node := Node3D.new()
	var ground := MeshInstance3D.new()
	ground.mesh = MeshKit.to_mesh(b.ground, Looks.material("ground"))
	ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(ground)
	if not b.walls.is_empty():
		var walls := MeshInstance3D.new()
		walls.mesh = MeshKit.to_mesh(b.walls, Looks.material("building"))
		node.add_child(walls)
	_many(node, Looks.tree(), b.trees, b.tree_tints)
	_many(node, Looks.fir(), b.firs, b.fir_tints)
	_many(node, Looks.lamp(), b.lamps, PackedColorArray())
	add_child(node)
	chunks[key] = node
	_set_detail(node)


func _many(parent: Node3D, mesh: Mesh, at: Array[Transform3D], tints: PackedColorArray) -> void:
	if at.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = at.size()
	for k in at.size():
		mm.set_instance_transform(k, at[k])
		mm.set_instance_color(k, tints[k] if k < tints.size() else Color.WHITE)
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	node.add_to_group("small_things")
	parent.add_child(node)


func _set_detail(chunk: Node3D) -> void:
	for c in chunk.get_children():
		if c is MultiMeshInstance3D:
			c.visibility_range_end = Settings.DETAIL[Settings.preset] + 60.0


# ------------------------------------------------------------ light and weather

## An hour of the day takes a minute. Everybody works it out from the tick.
static func hour_at(tick: float) -> float:
	return fmod(9.5 + tick / 3600.0, 24.0)


## 0 dry .. 1 pouring, likewise.
static func rain_at(tick: float) -> float:
	var t := tick / 3600.0
	return smoothstep(0.35, 1.1, sin(t * 0.83 + 4.2) + 0.6 * sin(t * 0.31 + 1.0))


func set_time(tick: float, delta: float) -> void:
	hour = hour_at(tick)
	rain = rain_at(tick)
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
	_sun.light_energy = lerpf(0.16, lerpf(1.12, 0.4, grey), day)
	var top := Color("101a2a").lerp(Color("4f86ab").lerp(Color("7d8c93"), grey), day)
	var low := Color("1c2733").lerp(Color("c3d3d6").lerp(Color("a3adaf"), grey), day).lerp(Color("e39a68"), dusk * (1.0 - grey) * 0.75)
	_sky.set_shader_parameter("top", top)
	_sky.set_shader_parameter("low", low)
	_sky.set_shader_parameter("sun_colour", sun_col * day)
	_sky.set_shader_parameter("sun_dir", sun_dir)
	_sky.set_shader_parameter("cloudy", lerpf(0.42, 1.0, grey))
	_sky.set_shader_parameter("dark", 1.0 - day)
	_env.ambient_light_color = Color("52677f").lerp(Color("c3d0d6"), day).lerp(Color("cfa592"), dusk * 0.4)
	_env.ambient_light_energy = lerpf(0.62, lerpf(0.92, 1.05, grey), day)
	_env.fog_light_color = low
	_env.fog_density = 1.0
	RenderingServer.global_shader_parameter_set("night", 1.0 - smoothstep(0.02, 0.3, high))
	RenderingServer.global_shader_parameter_set("wet", _wet)
	_rain_mesh.visible = rain > 0.05
	(_rain_mesh.material_override as ShaderMaterial).set_shader_parameter("strength", rain * (0.45 if Settings.preset == 0 else 1.0))


func start_wet(tick: float) -> void:
	_wet = 1.0 if rain_at(tick) > 0.1 else 0.0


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
	_rain_mesh.custom_aabb = AABB(Vector3(-4000, -100, -4000), Vector3(8000, 400, 8000))
	_rain_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_rain_mesh)
