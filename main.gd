extends Node
## Entry point. Decides from the command line whether this process is a server, a
## client that joins one, or the main menu.
##
## Options go after a bare "--":
##   godot --path . -- --play
##
##   --server                run a server (use with --headless); --server --help lists
##                           its options, which are in server_help() below
##   --connect=host[:port]   join a server straight away
##   --play                  start a private server and join it
##   --name=Player           instead of the saved name
##   --preset=0              graphics for this run: 0 low, 1 medium, 2 high
##   --net-lag=40 --net-jitter=10 --net-loss=0.02
##                           simulate a bad connection on everything this side sends
##   --build-id              print which build this is and quit. --write-build-id also
##                           saves it to build_id.txt, for the ready-made downloads
##   --no-update --build=ID  for the downloads: see boot/starter.gd
##
## For automated tests:
##   --autopilot             the client plays by itself (--autopilot=shoot stands and shoots)
##   --anonymous             do not say which copy of the game this is
##   --no-police --no-spread server: to measure how shots land
##   --no-lagcomp            server: without lag compensation, to see what it is worth
##   --duration=30           quit after so many seconds and print CLIENT_STATS
##   --hitch-log             print every correction of what the client had predicted
##   --screenshot=a.png --screenshot-at=5,9
##   --keys="2:+W+Shift 5:-W 6:F"  hold W and Shift from 2 s on, let go of W after 5,
##                           tap F after 6. Also LMB, RMB and look:DX,DY for the mouse,
##                           and for a controller Pad_A to Pad_Y, Pad_LB, Pad_RB, Pad_LS,
##                           Pad_RS, Pad_View, Pad_Menu, Pad_Up …, LS:X,Y RS:X,Y LT:N RT:N
##   --start-tick=36000      server: begin at another time of day (an hour is 3600)
##   --start-at=120,-340     server: newcomers begin there

const LOCAL_PORT := 27700
const MENU_TICK := 30000.0 ## a dry early evening

var _client: GameClient
var _menu: MainMenu
var _world: WorldView
var _cam: Camera3D
var _flight := 0.0
var _high := 0.0
var _server_pid := -1
var _pad: Pad
var _stats: StatsBar


func _ready() -> void:
	Engine.physics_ticks_per_second = NetConfig.TICK_RATE
	if CmdArgs.has("build-id") or CmdArgs.has("write-build-id"):
		if CmdArgs.has("write-build-id"):
			print("build_id.txt: ", error_string(BuildInfo.write_stamp()))
		print("BUILD ", BuildInfo.id())
		get_tree().quit()
		return
	if CmdArgs.has("server"):
		if CmdArgs.has("help"):
			print(server_help())
			get_tree().quit()
		else:
			_serve()
		return
	Settings.load_settings()
	if CmdArgs.has("preset"):
		Settings.use_preset(clampi(CmdArgs.get_int("preset", 1), 0, 2))
	Settings.apply(get_tree())
	if WorldView.blind:
		Engine.max_fps = 60
	get_tree().set_auto_accept_quit(false)
	if Settings.fullscreen and not CmdArgs.has("duration"):
		Settings.show_fullscreen(true)
	if OS.has_feature("macos"):
		add_child(MacMouse.new())
	if Updates.packaged():
		add_child(Updates.new())
	_stats = StatsBar.new()
	add_child(_stats)
	_pad = Pad.new()
	_pad.lost.connect(func() -> void:
		if _client and _client.in_game:
			_client.hud.set_paused(true)
			_client.hud.note("The controller is gone.", Protocol.NOTE_BAD))
	add_child(_pad)
	var duration := CmdArgs.get_float("duration")
	if duration > 0.0:
		get_tree().create_timer(maxf(duration - 1.5, 0.0)).timeout.connect(func() -> void:
			if _client:
				_client.cease_fire = true)
		get_tree().create_timer(duration).timeout.connect(func() -> void:
			if _client and not _client.in_game:
				print("CLIENT_ERROR never got onto the island")
			elif _client:
				print("CLIENT_STATS ", _client.stats_line(), "  fps ", Engine.get_frames_per_second(),
						"  draws ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
			_quit())
	var shot := CmdArgs.get_string("screenshot")
	if shot != "":
		var times := CmdArgs.get_string("screenshot-at", "4").split(",", false)
		for k in times.size():
			var path := shot if times.size() == 1 else "%s_%d.png" % [shot.get_basename(), k + 1]
			get_tree().create_timer(float(times[k])).timeout.connect(func() -> void:
				await RenderingServer.frame_post_draw
				get_viewport().get_texture().get_image().save_png(path))
	for step in CmdArgs.get_string("keys").split(" ", false):
		var at := step.get_slice(":", 0)
		get_tree().create_timer(float(at)).timeout.connect(_type.bind(step.substr(at.length() + 1)))
	if CmdArgs.has("connect"):
		_join(CmdArgs.get_string("connect", "127.0.0.1"))
	elif CmdArgs.has("play"):
		_play(false)
	else:
		_show_menu("")


## One step of --keys: "F" taps, "+W+Shift" holds down, "-W" lets go.
func _type(what: String) -> void:
	if what.begins_with("look:"):
		var by := InputEventMouseMotion.new()
		by.relative = Vector2(float(what.get_slice(":", 1).get_slice(",", 0)), float(what.get_slice(",", 1)))
		by.screen_relative = by.relative
		Input.parse_input_event(by)
		return
	var axes: Array = {"LS": [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y], "RS": [JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y], "LT": [JOY_AXIS_TRIGGER_LEFT], "RT": [JOY_AXIS_TRIGGER_RIGHT]}.get(what.get_slice(":", 0), [])
	for k in axes.size():
		var lean := InputEventJoypadMotion.new()
		lean.axis = axes[k]
		lean.axis_value = float(what.get_slice(":", 1).get_slice(",", k))
		Input.parse_input_event(lean)
	if not axes.is_empty():
		return
	var up := what.begins_with("-")
	var hold := what.begins_with("+")
	for name in what.trim_prefix("-").split("+", false):
		var event: InputEvent
		if name in ["LMB", "RMB"]:
			event = InputEventMouseButton.new()
			event.button_index = MOUSE_BUTTON_LEFT if name == "LMB" else MOUSE_BUTTON_RIGHT
			event.position = get_viewport().get_mouse_position()
		elif name.begins_with("Pad_"):
			event = InputEventJoypadButton.new()
			event.button_index = {"A": JOY_BUTTON_A, "B": JOY_BUTTON_B, "X": JOY_BUTTON_X, "Y": JOY_BUTTON_Y, "LB": JOY_BUTTON_LEFT_SHOULDER, "RB": JOY_BUTTON_RIGHT_SHOULDER,
					"LS": JOY_BUTTON_LEFT_STICK, "RS": JOY_BUTTON_RIGHT_STICK, "View": JOY_BUTTON_BACK, "Menu": JOY_BUTTON_START, "Up": JOY_BUTTON_DPAD_UP,
					"Down": JOY_BUTTON_DPAD_DOWN, "Left": JOY_BUTTON_DPAD_LEFT, "Right": JOY_BUTTON_DPAD_RIGHT}[name.trim_prefix("Pad_")]
		else:
			event = InputEventKey.new()
			event.keycode = OS.find_keycode_from_string(name)
			event.physical_keycode = event.keycode
		event.pressed = not up
		Input.parse_input_event(event)
		if not up and not hold:
			var release := event.duplicate()
			release.pressed = false
			get_tree().create_timer(0.08).timeout.connect(func() -> void: Input.parse_input_event(release))


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		_quit()


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key and key.pressed and not key.echo and key.keycode == KEY_F11:
		Settings.show_fullscreen(get_window().mode != Window.MODE_FULLSCREEN)
		Settings.save_settings()


func _serve() -> void:
	Engine.max_fps = 240
	var s := GameServer.new()
	s.name = "Server"
	s.port = CmdArgs.get_int("port", NetConfig.DEFAULT_PORT)
	s.max_players = clampi(CmdArgs.get_int("max-players", NetConfig.MAX_PLAYERS), 1, NetConfig.MAX_PLAYERS)
	s.per_address = maxi(CmdArgs.get_int("per-address", s.per_address), 1)
	s.keeps_ledger = not CmdArgs.has("no-ledger")
	s.quit_when_empty = CmdArgs.has("quit-when-empty")
	s.print_stats = CmdArgs.has("stats")
	s.with_police = not CmdArgs.has("no-police")
	s.with_spread = not CmdArgs.has("no-spread")
	s.lag_compensation = not CmdArgs.has("no-lagcomp")
	s.tick = maxi(CmdArgs.get_int("start-tick", 0), 0)
	if CmdArgs.has("start-at"):
		var xz := CmdArgs.get_string("start-at").split_floats(",")
		if xz.size() == 2:
			s.start_at = Vector2(xz[0], xz[1])
	s.net_lag_ms = CmdArgs.get_float("net-lag")
	s.net_jitter_ms = CmdArgs.get_float("net-jitter")
	s.net_loss = CmdArgs.get_float("net-loss")
	add_child(s)
	if Updates.packaged():
		var updates := Updates.new()
		updates.server = s
		add_child(updates)
	var duration := CmdArgs.get_float("duration")
	if duration > 0.0:
		get_tree().create_timer(duration).timeout.connect(get_tree().quit)


## Every option a server takes. A test checks that none is missing.
static func server_help() -> String:
	var row := func(option: String, fallback: String, meaning: String) -> String:
		return "  %-22s%-9s%s" % [option, fallback, meaning]
	return "\n".join(PackedStringArray([
		"Joyride dedicated server. %s" % BuildInfo.text(),
		"",
		"  host-a-server.sh [options]     beside the download, which updates itself. On",
		"                                 Windows and Mac it is called Host a server",
		"  tools/server.sh [options]      from the project's files",
		"",
		row.call("Option", "Default", "Meaning"),
		"",
		row.call("--port=N", str(NetConfig.DEFAULT_PORT), "UDP port. Open or forward it for players outside your network"),
		row.call("--max-players=N", str(NetConfig.MAX_PLAYERS), "Most people let in, 1 to %d" % NetConfig.MAX_PLAYERS),
		row.call("--per-address=N", "8", "Most people let in from one internet address"),
		row.call("--no-police", "off", "Nobody minds what people do"),
		row.call("--no-ledger", "off", "Forget what people own when they leave. Otherwise it is in"),
		row.call("", "", ProjectSettings.globalize_path(Ledger.path)),
		row.call("--no-update", "off", "Stay with this version. Otherwise the download gets new ones"),
		row.call("", "", "by itself when nobody is there"),
		row.call("--quit-when-empty", "off", "Stop when the last one has left"),
		row.call("--stats", "off", "Print a line about load and traffic every 5 seconds"),
		row.call("--duration=SECONDS", "off", "Stop after this long"),
		row.call("--start-tick=N", "0", "Begin at another time of day; an hour is 3600"),
		row.call("--start-at=X,Z", "", "Where newcomers begin, instead of the hospital"),
		row.call("--build-id", "", "Print this copy's build and quit. Players need the same one"),
		"",
		"For tests:",
		row.call("--net-lag=MS", "0", "Delay everything the server sends"),
		row.call("--net-jitter=MS", "0", "Vary that by up to this much"),
		row.call("--net-loss=X", "0", "Lose this share of it, 0 to 1"),
		row.call("--no-lagcomp", "off", "Shots hit where people are now, not where they were seen"),
		row.call("--no-spread", "off", "Shots go exactly where one aims"),
	]))


## The same server as anybody else's, in a process of its own: playing alone and
## playing together are one and the same.
func _play(host: bool) -> void:
	var port := NetConfig.DEFAULT_PORT if host else LOCAL_PORT + randi() % 200
	var args := PackedStringArray(["--headless"])
	if not OS.has_feature("template"):
		args.append_array(["--path", ProjectSettings.globalize_path("res://")])
	args.append_array(["--", "--server", "--quit-when-empty", "--port=%d" % port])
	if Updates.packaged(): # the same version as this one, whatever is out by now
		args.append("--build=" + BuildInfo.id())
	for name: String in ["start-tick", "start-at", "no-ledger", "no-police", "net-lag", "net-jitter", "net-loss"]:
		if CmdArgs.has(name):
			args.append("--%s=%s" % [name, CmdArgs.get_string(name)])
	_server_pid = OS.create_process(OS.get_executable_path(), args)
	if _server_pid <= 0:
		_show_menu("The server would not start.")
		return
	_join("127.0.0.1:%d" % port, true, host)


## `ours` if it is the server that _play has started, and `hosted` if friends may come.
func _join(to: String, ours := false, hosted := false) -> void:
	_drop_menu()
	var address := to
	var port := NetConfig.DEFAULT_PORT
	var colon := to.rfind(":")
	if colon > 0 and to.count(":") == 1 and to.substr(colon + 1).is_valid_int():
		address = to.left(colon)
		port = int(to.substr(colon + 1))
	_client = GameClient.new()
	_client.own_server = ours
	_client.hosted = hosted
	_client.address = address
	_client.port = port
	_client.net_lag_ms = CmdArgs.get_float("net-lag")
	_client.net_jitter_ms = CmdArgs.get_float("net-jitter")
	_client.net_loss = CmdArgs.get_float("net-loss")
	if CmdArgs.has("autopilot"):
		_client.autopilot_kind = CmdArgs.get_string("autopilot", "run")
	_client.ask_for_letters.connect(_pad.type_into.bind(true))
	_client.closed.connect(func(why: String) -> void:
		var theirs := _client.server_build
		if Updates.packaged() and theirs != "":
			if Updates.is_id(theirs) and Updates.missing() == "":
				_follow(theirs)
				return
			why = Updates.sorry(theirs)
		if CmdArgs.has("duration"):
			print("CLIENT_ERROR ", why)
			_quit.call_deferred()
			return
		_show_menu.call_deferred(why)
		_let_server_save())
	add_child(_client)
	_stats.client = _client


## Start again with the version that the server we were joining has.
func _follow(build: String) -> void:
	print("The server has version %s. Starting again with that." % build)
	OS.set_restart_on_exit(true, Updates.rejoin_args(build, "%s:%d" % [_client.address, _client.port], OS.get_cmdline_user_args(), DisplayServer.get_name() == "headless"))
	_quit()


func _drop_menu() -> void:
	for n: Node in [_menu, _world, _cam]:
		if n:
			n.queue_free()
	_menu = null
	_world = null
	_cam = null


func _show_menu(why: String) -> void:
	if _client:
		_client.queue_free()
		_client = null
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Input.stop_joy_vibration(Pad.device)
	_drop_menu()
	_menu = MainMenu.new()
	_menu.message = why
	_menu.play.connect(_play)
	_menu.join.connect(_join)
	add_child(_menu)
	_world = WorldView.new()
	_world.rush = true
	get_tree().create_timer(2.0).timeout.connect(func() -> void:
		if is_instance_valid(_world):
			_world.rush = false)
	add_child(_world)
	# There is no server here to park real cars near by.
	Looks.material("car_many").set_shader_parameter("me_at", Vector2(99999, 99999))
	_cam = Camera3D.new()
	_cam.near = 0.5
	_cam.far = WorldView.far()
	_cam.fov = 62.0
	add_child(_cam)
	_cam.make_current()
	_world.start_wet(MENU_TICK)
	_high = 170.0


func _process(delta: float) -> void:
	if _world:
		# Round the city: over the harbour, along the hills and out across the bay.
		_flight += delta * 0.011
		var a := _flight + 2.35
		var x := cos(a) * 2100.0 + 100.0
		var z := sin(a) * 1500.0 + 2700.0
		_high = lerpf(_high, maxf(_world.isl.land_y(x, z), 0.0) + 150.0, 1.0 - exp(-0.5 * delta))
		_cam.position = Vector3(x, _high, z)
		_cam.look_at(Vector3(200.0, 60.0, 2800.0) + Vector3(-sin(a), 0, cos(a)) * 500.0)
		_cam.far = WorldView.far()
		_world.follow(_cam.position)
		_world.set_time(MENU_TICK + _flight * 1500.0, delta)


## It saves what people own when the last of them leaves; give it a moment.
func _let_server_save() -> void:
	var pid := _server_pid
	_server_pid = -1
	if pid > 0:
		await get_tree().create_timer(0.4).timeout
		OS.kill(pid)


func _stop_server() -> void:
	if _server_pid > 0:
		OS.kill(_server_pid)
		_server_pid = -1


func _quit() -> void:
	if _client:
		_client.leave()
	# It saves what people own when the last of them leaves; give it a moment.
	if _server_pid > 0:
		await get_tree().create_timer(0.25).timeout
	_stop_server()
	Looks.forget()
	get_tree().quit()
