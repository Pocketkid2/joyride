class_name Settings
extends RefCounted
## Player preferences, saved to user://settings.cfg.

const PATH := "user://settings.cfg"
const PRESETS: Array[String] = ["Low", "Medium", "High"]

## What each preset stands for: how far one sees, where the fog begins (never nearer
## than a kilometre), how far away houses are still drawn with every detail and how far
## as plain ones, how many of the trees on the horizon, shadow map size (0 for none)
## and reach, smoothing, share of the window's resolution, clouds.
const VIEW: Array[float] = [3600.0, 7000.0, 13000.0]
const FOG_FROM: Array[float] = [1000.0, 1600.0, 2600.0]
const NEAR: Array[float] = [150.0, 240.0, 380.0]
const MID: Array[float] = [600.0, 1100.0, 1900.0]
const FAR_TREES: Array[float] = [0.4, 0.7, 1.0]
const SHADOW_MAP: Array[int] = [0, 2048, 4096]
const SHADOW_REACH: Array[float] = [0.0, 80.0, 150.0]
const SMOOTHING: Array[int] = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X]
const SCALE: Array[float] = [0.75, 1.0, 1.0]

static var player_name := "Player"
static var token := "" ## what a server knows this copy of the game by. Keep it secret
static var last_address := "127.0.0.1"
static var preset := 1
static var sensitivity := 1.0
static var fov := 70.0
static var volume := 0.8
static var vsync := true
static var fullscreen := false
static var stats_bar := false ## frame rate, timings and network numbers along the top
static var stick_speed := 1.0
static var invert_look := false ## the right stick, not the mouse
static var aim_help := true ## with a controller
static var rumble := true
static var _loaded := false


static func load_settings() -> void:
	if _loaded:
		return
	_loaded = true
	token = Crypto.new().generate_random_bytes(24).hex_encode()
	# Old Intel graphics start at Low, everything else in the middle.
	if RenderingServer.get_video_adapter_vendor().to_lower().contains("intel"):
		preset = 0
	var cfg := ConfigFile.new()
	if cfg.load(PATH) == OK:
		player_name = str(cfg.get_value("player", "name", player_name)).left(20)
		var word := str(cfg.get_value("player", "token", ""))
		if word.length() >= 32:
			token = word
		last_address = str(cfg.get_value("net", "last_address", last_address))
		preset = clampi(cfg.get_value("video", "preset", preset), 0, 2)
		fov = clampf(cfg.get_value("video", "fov", fov), 55.0, 100.0)
		vsync = bool(cfg.get_value("video", "vsync", vsync))
		fullscreen = bool(cfg.get_value("video", "fullscreen", fullscreen))
		stats_bar = bool(cfg.get_value("video", "stats_bar", stats_bar))
		stick_speed = clampf(cfg.get_value("pad", "speed", stick_speed), 0.1, 5.0)
		invert_look = bool(cfg.get_value("pad", "invert", invert_look))
		aim_help = bool(cfg.get_value("pad", "aim_help", aim_help))
		rumble = bool(cfg.get_value("pad", "rumble", rumble))
		sensitivity = clampf(cfg.get_value("input", "sensitivity", sensitivity), 0.1, 5.0)
		volume = clampf(cfg.get_value("audio", "volume", volume), 0.0, 1.0)
	else:
		save_settings()


static func save_settings() -> void:
	# Without a screen there is no player, only a test.
	if DisplayServer.get_name() == "headless":
		return
	var cfg := ConfigFile.new()
	cfg.set_value("player", "name", player_name)
	cfg.set_value("player", "token", token)
	cfg.set_value("net", "last_address", last_address)
	cfg.set_value("video", "preset", preset)
	cfg.set_value("video", "fov", fov)
	cfg.set_value("video", "vsync", vsync)
	cfg.set_value("video", "fullscreen", fullscreen)
	cfg.set_value("video", "stats_bar", stats_bar)
	cfg.set_value("pad", "speed", stick_speed)
	cfg.set_value("pad", "invert", invert_look)
	cfg.set_value("pad", "aim_help", aim_help)
	cfg.set_value("pad", "rumble", rumble)
	cfg.set_value("input", "sensitivity", sensitivity)
	cfg.set_value("audio", "volume", volume)
	cfg.save(PATH)


static func apply(tree: SceneTree) -> void:
	tree.root.msaa_3d = SMOOTHING[preset] as Viewport.MSAA
	tree.root.scaling_3d_scale = SCALE[preset]
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED)
	if SHADOW_MAP[preset] > 0:
		RenderingServer.directional_shadow_atlas_set_size(SHADOW_MAP[preset], true)
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(volume, 0.0001)))
	tree.call_group("world_view", "apply_settings")


static func show_fullscreen(yes: bool) -> void:
	fullscreen = yes
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if yes else DisplayServer.WINDOW_MODE_WINDOWED)
