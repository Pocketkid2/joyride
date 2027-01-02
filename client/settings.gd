class_name Settings
extends RefCounted
## Player preferences, saved to user://settings.cfg.

const PATH := "user://settings.cfg"
const PRESETS: Array[String] = ["Low", "Medium", "High"]

## What low, medium and high stand for: how far one sees, where the fog begins (never
## nearer than a kilometre), how far away houses are still drawn with every detail and
## how far as plain ones, how many of the trees on the horizon, shadow map size (0 for
## none) and reach, antialiasing (which has two more), share of the window's resolution.
const VIEW: Array[float] = [3600.0, 7000.0, 13000.0]
const FOG_FROM: Array[float] = [1000.0, 1600.0, 2600.0]
const NEAR: Array[float] = [150.0, 240.0, 380.0]
const MID: Array[float] = [600.0, 1100.0, 1900.0]
const FAR_TREES: Array[float] = [0.4, 0.7, 1.0]
const SHADOW_MAP: Array[int] = [0, 2048, 4096]
const SHADOW_REACH: Array[float] = [0.0, 80.0, 150.0]
const SMOOTHING: Array[int] = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X, Viewport.MSAA_8X, Viewport.MSAA_DISABLED]
const FXAA := 4 ## that one goes over the finished picture, see fxaa.gdshader
const SCALE: Array[float] = [0.75, 1.0, 1.0]
const SCALES: Array[float] = [0.5, 0.6, 0.67, 0.75, 0.85, 1.0] ## what one can choose
const LIMITS: Array[int] = [0, 30, 40, 50, 60, 75, 90, 120, 144, 165, 240] ## frames a second; 0 is none

static var player_name := "Player"
static var token := "" ## what a server knows this copy of the game by. Keep it secret
static var last_address := "127.0.0.1"
static var body := 0 ## who one is, see Outfit.body, or 0 as long as one has not said so
static var shape := 0 ## and their build and face, see Outfit.AXIS
# Each of these is a number of its own table above; a preset sets them all.
static var view := 1
static var detail := 1
static var trees := 1
static var real_trees := true ## with pictures of real leaves on them, see PlantKit; Low does without
static var real_cars := true ## with everything one could look into, see CarKit; Low does without
static var real_people := true ## with the finer shape close by and sharp pictures, see BodyKit; Low does without
static var brush := 1 ## bushes and tufts of grass near by, see BrushKit.SHARE
static var shadows := 1
static var smoothing := 1
static var effects := 1 ## lamps in rooms, clouds, rain
static var headlights := 1 ## how many cars throw real light, see CarLights.SHARE
static var scale := 1.0
static var occlusion := 0 ## darker corners: 0 is off, and no preset changes it
static var fps_limit := 0
static var sensitivity := 1.0
static var fov := 70.0
static var volume := 0.8
static var siren := 0 ## which recording, see Sfx; 0 is the mix
static var tyres := 0
static var horn := 0
static var vsync := true
static var fullscreen := false
static var stats_bar := false ## frame rate, timings and network numbers along the top
static var stick_speed := 1.0
static var invert_look := false ## the right stick, not the mouse
static var aim_help := true ## with a controller
static var rumble := true
static var _loaded := false
static var _over_it: CanvasLayer


static func use_preset(p: int) -> void:
	view = p
	detail = p
	trees = p
	real_trees = p > 0
	real_cars = p > 0
	real_people = p > 0
	brush = p
	shadows = p
	smoothing = p
	effects = p
	headlights = p
	scale = SCALE[p]


## Which preset it is just now, or one more than the last if it is none of them.
static func preset_now() -> int:
	for p in PRESETS.size():
		if [view, detail, trees, brush, shadows, smoothing, effects, headlights] == [p, p, p, p, p, p, p, p] and real_trees == (p > 0) and real_cars == (p > 0) and real_people == (p > 0) and is_equal_approx(scale, SCALE[p]):
			return p
	return PRESETS.size()


static func nearest(of: Array[float], x: float) -> int:
	var best := 0
	for k in of.size():
		if absf(of[k] - x) < absf(of[best] - x):
			best = k
	return best


static func load_settings() -> void:
	if _loaded:
		return
	_loaded = true
	token = Crypto.new().generate_random_bytes(24).hex_encode()
	# Old Intel graphics start at Low, everything else in the middle.
	if RenderingServer.get_video_adapter_vendor().to_lower().contains("intel"):
		use_preset(0)
	var cfg := ConfigFile.new()
	if cfg.load(PATH) == OK:
		player_name = str(cfg.get_value("player", "name", player_name)).left(20)
		var word := str(cfg.get_value("player", "token", ""))
		if word.length() >= 32:
			token = word
		body = maxi(int(cfg.get_value("player", "body", body)), 0) & 0xFFFF
		shape = Outfit.shape_of(int(cfg.get_value("player", "shape", shape)))
		last_address = str(cfg.get_value("net", "last_address", last_address))
		read_video(cfg)
		fov = clampf(cfg.get_value("video", "fov", fov), 55.0, 100.0)
		fullscreen = bool(cfg.get_value("video", "fullscreen", fullscreen))
		stats_bar = bool(cfg.get_value("video", "stats_bar", stats_bar))
		stick_speed = clampf(cfg.get_value("pad", "speed", stick_speed), 0.1, 5.0)
		invert_look = bool(cfg.get_value("pad", "invert", invert_look))
		aim_help = bool(cfg.get_value("pad", "aim_help", aim_help))
		rumble = bool(cfg.get_value("pad", "rumble", rumble))
		sensitivity = clampf(cfg.get_value("input", "sensitivity", sensitivity), 0.1, 5.0)
		volume = clampf(cfg.get_value("audio", "volume", volume), 0.0, 1.0)
		siren = clampi(cfg.get_value("audio", "siren", siren), 0, Sfx.SIREN_NAMES.size() - 1)
		tyres = clampi(cfg.get_value("audio", "tyres", tyres), 0, Sfx.TYRE_NAMES.size() - 1)
		horn = clampi(cfg.get_value("audio", "horn", horn), 0, Sfx.HORN_NAMES.size() - 1)
	else:
		save_settings()


static func read_video(cfg: ConfigFile) -> void:
	# Until 0.3 there was only the preset.
	if cfg.has_section_key("video", "preset"):
		use_preset(clampi(cfg.get_value("video", "preset"), 0, 2))
	view = clampi(cfg.get_value("video", "view", view), 0, 2)
	detail = clampi(cfg.get_value("video", "detail", detail), 0, 2)
	trees = clampi(cfg.get_value("video", "trees", trees), 0, 2)
	real_trees = bool(cfg.get_value("video", "real_trees", trees > 0)) # there were none until 0.22
	real_cars = bool(cfg.get_value("video", "real_cars", real_trees)) # nor these until 0.23
	real_people = bool(cfg.get_value("video", "real_people", real_cars)) # nor these until 0.24
	brush = clampi(cfg.get_value("video", "brush", trees), 0, 2) # nor these until 0.5
	shadows = clampi(cfg.get_value("video", "shadows", shadows), 0, 2)
	smoothing = clampi(cfg.get_value("video", "smoothing", smoothing), 0, SMOOTHING.size() - 1)
	effects = clampi(cfg.get_value("video", "effects", effects), 0, 2)
	headlights = clampi(cfg.get_value("video", "headlights", effects), 0, 2) # one with those until 0.8
	scale = SCALES[nearest(SCALES, cfg.get_value("video", "scale", scale))]
	occlusion = clampi(cfg.get_value("video", "occlusion", occlusion), 0, 3)
	vsync = bool(cfg.get_value("video", "vsync", vsync))
	fps_limit = int(cfg.get_value("video", "fps_limit", fps_limit))
	if not LIMITS.has(fps_limit):
		fps_limit = 0


static func write_video(cfg: ConfigFile) -> void:
	cfg.set_value("video", "view", view)
	cfg.set_value("video", "detail", detail)
	cfg.set_value("video", "trees", trees)
	cfg.set_value("video", "real_trees", real_trees)
	cfg.set_value("video", "real_cars", real_cars)
	cfg.set_value("video", "real_people", real_people)
	cfg.set_value("video", "brush", brush)
	cfg.set_value("video", "shadows", shadows)
	cfg.set_value("video", "smoothing", smoothing)
	cfg.set_value("video", "effects", effects)
	cfg.set_value("video", "headlights", headlights)
	cfg.set_value("video", "scale", scale)
	cfg.set_value("video", "occlusion", occlusion)
	cfg.set_value("video", "vsync", vsync)
	cfg.set_value("video", "fps_limit", fps_limit)


static func save_settings() -> void:
	# Without a screen there is no player, only a test.
	if DisplayServer.get_name() == "headless":
		return
	var cfg := ConfigFile.new()
	cfg.set_value("player", "name", player_name)
	cfg.set_value("player", "token", token)
	cfg.set_value("player", "body", body)
	cfg.set_value("player", "shape", shape)
	cfg.set_value("net", "last_address", last_address)
	write_video(cfg)
	cfg.set_value("video", "fov", fov)
	cfg.set_value("video", "fullscreen", fullscreen)
	cfg.set_value("video", "stats_bar", stats_bar)
	cfg.set_value("pad", "speed", stick_speed)
	cfg.set_value("pad", "invert", invert_look)
	cfg.set_value("pad", "aim_help", aim_help)
	cfg.set_value("pad", "rumble", rumble)
	cfg.set_value("input", "sensitivity", sensitivity)
	cfg.set_value("audio", "volume", volume)
	cfg.set_value("audio", "siren", siren)
	cfg.set_value("audio", "tyres", tyres)
	cfg.set_value("audio", "horn", horn)
	cfg.save(PATH)


static func apply(tree: SceneTree) -> void:
	tree.root.msaa_3d = SMOOTHING[smoothing] as Viewport.MSAA
	_go_over_it(tree, smoothing == FXAA)
	tree.root.scaling_3d_scale = scale
	tree.root.use_occlusion_culling = true # what stands behind a building is not drawn
	if DisplayServer.get_name() != "headless":
		Engine.max_fps = fps_limit
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED)
	if SHADOW_MAP[shadows] > 0:
		RenderingServer.directional_shadow_atlas_set_size(SHADOW_MAP[shadows], true)
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(volume, 0.0001)))
	tree.call_group("world_view", "apply_settings")


static func _go_over_it(tree: SceneTree, yes: bool) -> void:
	if yes == (_over_it != null):
		return
	if not yes:
		_over_it.queue_free()
		_over_it = null
		return
	var over := CanvasLayer.new()
	_over_it = over
	over.layer = -100 # under everything that is written on the picture
	var rect := ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.material = ShaderMaterial.new()
	(rect.material as ShaderMaterial).shader = load("res://client/shaders/fxaa.gdshader")
	over.add_child(rect)
	tree.root.add_child.call_deferred(over)


static func show_fullscreen(yes: bool) -> void:
	fullscreen = yes
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if yes else DisplayServer.WINDOW_MODE_WINDOWED)
