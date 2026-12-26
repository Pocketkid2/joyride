class_name Hud
extends CanvasLayer
## What lies over the picture: map, health, money, the job, and the menus one
## opens in the game.

var client: GameClient

var _face: Control ## everything that is drawn by hand
var _map: MapView
var _large: MapView
var _pause: PanelContainer
var _controls: ControlsPanel
var _shop: PanelContainer
var _shop_list: VBoxContainer
var _line: LineEdit
var _notes: Array = [] ## [text, colour, seconds left]
var _chat: Array = []
var _hit := 0.0
var _hit_over := false
var _hurts: Array = [] ## [from where, seconds left]
var _red := 0.0
var _font: Font


func _ready() -> void:
	_face = Control.new()
	_face.theme = UiKit.theme()
	_face.set_anchors_preset(Control.PRESET_FULL_RECT)
	_face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_face.draw.connect(_draw_face)
	add_child(_face)
	_font = ThemeDB.fallback_font


func start() -> void:
	Pad.menu = false
	_map = MapView.new()
	_map.client = client
	_map.custom_minimum_size = Vector2(230, 190)
	_map.size = Vector2(230, 190)
	_map.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_KEEP_SIZE, 20)
	_face.add_child(_map)
	_large = MapView.new()
	_large.client = client
	_large.turns = false
	_large.scale_px = 0.0625
	_large.size = Vector2(1080, 640)
	_large.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_KEEP_SIZE)
	_large.visible = false
	_face.add_child(_large)
	_make_pause()
	_make_shop()
	if client.hosted:
		var homes := PackedStringArray()
		for a in IP.get_local_addresses():
			if a.begins_with("192.168.") or a.begins_with("10."):
				homes.append(a)
		note("Friends on your network join %s. From outside, forward UDP port %d." % [homes[0] if not homes.is_empty() else "this computer", client.port], Protocol.NOTE_PLAIN)
	_line = LineEdit.new()
	_line.placeholder_text = "Say something, Enter to send"
	_line.max_length = 160
	_line.size = Vector2(420, 40)
	_line.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_KEEP_SIZE, 20)
	_line.position.y -= 74
	_line.visible = false
	_line.text_submitted.connect(func(text: String) -> void:
		if text.strip_edges() != "":
			client.say(text)
		_stop_typing())
	_face.add_child(_line)


func _make_pause() -> void:
	_pause = PanelContainer.new()
	_pause.custom_minimum_size = Vector2(420, 0)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 9)
	_pause.add_child(v)
	v.add_child(UiKit.label("Joyride", 26, UiKit.AMBER))
	v.add_child(UiKit.button("Back to the game", func() -> void: set_paused(false)))
	UiKit.options(v, get_tree())
	var how := UiKit.button("Controls", func() -> void:
		_pause.visible = false
		_controls.open())
	v.add_child(how)
	v.add_child(UiKit.button("Leave the game", func() -> void:
		client.leave()
		client.closed.emit("")))
	_centre(_pause)
	_controls = ControlsPanel.new()
	_centre(_controls)
	_controls.done.connect(func() -> void:
		_pause.visible = true
		how.grab_focus.call_deferred())


func _make_shop() -> void:
	_shop = PanelContainer.new()
	_shop.custom_minimum_size = Vector2(430, 0)
	_shop_list = VBoxContainer.new()
	_shop_list.add_theme_constant_override("separation", 7)
	_shop.add_child(_shop_list)
	_shop_list.add_child(UiKit.label("Chandlery", 24, UiKit.AMBER))
	_shop_list.add_child(UiKit.label("Rope, lamp oil, and what is under the counter.", 14, UiKit.MUTED))
	for k in GameServer.GOODS.size():
		var g: Array = GameServer.GOODS[k]
		_shop_list.add_child(UiKit.button("%s   —   %s" % [g[0], Money.text(g[1])], func() -> void: client.buy(k)))
	_shop_list.add_child(UiKit.button("Done", toggle_shop))
	_centre(_shop)


func _centre(panel: Control) -> void:
	var c := CenterContainer.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.add_child(panel)
	_face.add_child(c)
	panel.add_to_group("menu_panel")
	panel.visible = false


func set_paused(p: bool) -> void:
	_pause.visible = p
	client.paused = p
	if p:
		UiKit.focus_first(_pause)
	else:
		_controls.visible = false
		Settings.save_settings()
	_mouse()


func wants_mouse() -> bool:
	return _pause != null and _line != null and (_pause.visible or _controls.visible or _shop.visible or _line.visible)


func shop_open() -> bool:
	return _shop != null and _shop.visible


func shop_near() -> bool:
	for s in client.plan.shops:
		if s.distance_to(client.state.pos) < 6.0:
			return true
	return false


func toggle_shop() -> void:
	_shop.visible = not _shop.visible
	if _shop.visible:
		UiKit.focus_first(_shop)
	_mouse()


func _mouse() -> void:
	Pad.menu = wants_mouse()
	if client.autopilot == null:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if Pad.menu else Input.MOUSE_MODE_CAPTURED
		Pad.show_pointer()


func _stop_typing() -> void:
	_line.visible = false
	_line.text = ""
	client.typing = false
	_mouse()


## One step back out of whatever is open. False if nothing is.
func _back() -> bool:
	if _controls.visible:
		_controls.close()
	elif _pause.visible:
		set_paused(false)
	elif _shop.visible:
		toggle_shop()
	elif _large.visible:
		_large.visible = false
	else:
		return false
	return true


func _start_typing() -> void:
	_line.visible = true
	client.typing = true
	_mouse()
	_line.grab_focus.call_deferred()


func _pad(button: JoyButton) -> void:
	match button:
		JOY_BUTTON_START:
			if _shop.visible:
				toggle_shop()
			else:
				_large.visible = false
				set_paused(not client.paused)
		JOY_BUTTON_B:
			# Only if there was something to close: otherwise it is for the game.
			if not _back():
				return
		JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER:
			if not _large.visible:
				return
			_large.zoom(1 if button == JOY_BUTTON_RIGHT_SHOULDER else -1)
		JOY_BUTTON_BACK:
			if not Pad.menu:
				_large.visible = not _large.visible
		JOY_BUTTON_DPAD_LEFT:
			if Pad.menu:
				return
			_start_typing()
			client.ask_for_letters.emit(_line)
		_:
			return
	get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if client != null and not client.in_game and event.is_action_pressed("ui_cancel"):
		client.leave()
		client.closed.emit("")
		return
	var pad := event as InputEventJoypadButton
	if pad != null and pad.pressed and client != null and client.in_game and _line != null and not _line.visible:
		_pad(pad.button_index)


func _input(event: InputEvent) -> void:
	var button := event as InputEventMouseButton
	if button != null and button.pressed and _large != null and _large.visible and button.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		_large.zoom(1 if button.button_index == MOUSE_BUTTON_WHEEL_UP else -1)
		get_viewport().set_input_as_handled()
		return
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo or client == null or not client.in_game or _line == null:
		return
	if _line.visible:
		if key.keycode == KEY_ESCAPE:
			_stop_typing()
		return
	match key.physical_keycode:
		KEY_ESCAPE:
			if not _back():
				set_paused(true)
			get_viewport().set_input_as_handled()
		KEY_M:
			_large.visible = not _large.visible
		KEY_T:
			if not client.paused:
				_start_typing()
				get_viewport().set_input_as_handled()
		KEY_1, KEY_2, KEY_3, KEY_4, KEY_5:
			if _shop.visible:
				client.buy(key.physical_keycode - KEY_1)


# ------------------------------------------------------------ what the client reports

func note(text: String, tone: int) -> void:
	if not _notes.is_empty() and _notes[-1][0] == text:
		_notes.pop_back()
	_notes.append([text, [UiKit.PAPER, Color("c7e86b"), Color("ff9c7a")][tone], 5.5])
	if _notes.size() > 4:
		_notes.pop_front()


func chat(who: String, what: String) -> void:
	_chat.append(["%s: %s" % [who, what], 12.0])
	if _chat.size() > 6:
		_chat.pop_front()


func hit(over: bool) -> void:
	_hit = 0.22
	_hit_over = over


func hurt(from: Vector3, harm: int) -> void:
	_red = minf(_red + harm / 70.0, 0.8)
	_hurts.append([from, 1.0])


func _process(delta: float) -> void:
	_hit = maxf(_hit - delta, 0.0)
	_red = maxf(_red - delta * 0.7, 0.0)
	for list: Array in [_notes, _chat, _hurts]:
		for k in range(list.size() - 1, -1, -1):
			list[k][-1] -= delta
			if list[k][-1] <= 0.0:
				list.remove_at(k)
	if _shop != null and _shop.visible and not shop_near():
		toggle_shop()
	_face.queue_redraw()


# ------------------------------------------------------------ drawing

func _text(at: Vector2, text: String, size: int, col: Color, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0) -> void:
	_face.draw_string_outline(_font, at, text, align, width, size, 5, Color(0.02, 0.04, 0.05, 0.75 * col.a))
	_face.draw_string(_font, at, text, align, width, size, col)


func _panel(r: Rect2, col := Color(0.04, 0.08, 0.09, 0.72), c := 9.0) -> void:
	_face.draw_colored_polygon(PackedVector2Array([r.position + Vector2(c, 0), Vector2(r.end.x, r.position.y), r.end - Vector2(0, c), r.end - Vector2(c, 0), Vector2(r.position.x, r.end.y), r.position + Vector2(0, c)]), col)


func _draw_face() -> void:
	var size := _face.size
	if not client.in_game:
		_face.draw_rect(Rect2(Vector2.ZERO, size), UiKit.INK)
		_text(Vector2(0, size.y * 0.5), "Looking for the island …", 24, UiKit.PAPER, HORIZONTAL_ALIGNMENT_CENTER, size.x)
		_text(Vector2(0, size.y * 0.5 + 34.0), "%s to go back" % ("B" if Pad.active else "Esc"), 15, UiKit.MUTED, HORIZONTAL_ALIGNMENT_CENTER, size.x)
		return
	var st := client.state
	var mid := size * 0.5
	if _red > 0.0:
		for k in 5:
			_face.draw_rect(Rect2(Vector2.ONE * k * 14.0, size - Vector2.ONE * k * 28.0), Color(0.75, 0.12, 0.08, _red * (0.4 - k * 0.07)), false, 14.0)
	for h: Array in _hurts:
		var d: Vector3 = h[0] - st.pos
		var a := atan2(-d.x, -d.z) - client.look_yaw()
		var dir := Vector2(0, -1).rotated(-a)
		var side := dir.orthogonal()
		_face.draw_colored_polygon(PackedVector2Array([mid + dir * 104.0, mid + dir * 84.0 + side * 24.0, mid + dir * 90.0, mid + dir * 84.0 - side * 24.0]), Color(1.0, 0.35, 0.25, h[1] * 0.85))

	# Health and what is in hand.
	var y := size.y - 74.0
	_panel(Rect2(20, y, 270, 54))
	_face.draw_rect(Rect2(32, y + 34, 246, 9), Color(1, 1, 1, 0.13))
	var share := st.health / 100.0
	_face.draw_rect(Rect2(32, y + 34, 246 * share, 9), Color("7fc4a4") if share > 0.35 else UiKit.RED)
	_text(Vector2(32, y + 24), WeaponDB.NAMES[st.slot] if st.car == 0 or st.seat != 0 else CarDB.NAMES[client.car.model] if client.car != null else "", 18, UiKit.PAPER)
	if st.slot != WeaponDB.FISTS and (st.car == 0 or st.seat != 0):
		var ammo := "reloading" if st.reload_left > 0.0 else "%d / %d" % [st.mag[st.slot], st.spare[st.slot]]
		_text(Vector2(32, y + 24), ammo, 18, UiKit.AMBER, HORIZONTAL_ALIGNMENT_RIGHT, 246)

	# Money and the job. All that stands at the top makes room for the stats bar.
	var top := StatsBar.room()
	_panel(Rect2(20, top + 20, 270, 84 if client.has_job else 40))
	_text(Vector2(34, top + 47), Money.text(client.cash), 20, UiKit.PAPER)
	if client.has_job:
		var left := maxi(int((client.job_until - client.server_time) / 60.0), 0)
		_text(Vector2(34, top + 72), "Deliver for %s" % Money.text(client.job_pay), 16, UiKit.AMBER)
		_text(Vector2(34, top + 72), "%d:%02d" % [left / 60, left % 60], 16, UiKit.RED if left < 20 else UiKit.PAPER, HORIZONTAL_ALIGNMENT_RIGHT, 242)
		_text(Vector2(34, top + 93), "%s to go" % miles(client.job_goal.distance_to(st.pos)), 14, UiKit.MUTED)

	# How much the police want one: lamps that light one after the other.
	if client.heat > 0.0:
		_panel(Rect2(mid.x - 112, top + 18, 224, 34))
		var blink := client.seen and Time.get_ticks_msec() / 240 % 2 == 0
		for k in 4:
			var fill := clampf(client.heat / 25.0 - k, 0.0, 1.0)
			var r := Rect2(mid.x - 100 + k * 51.0, top + 28, 46, 13)
			_face.draw_rect(r, Color(1, 1, 1, 0.12))
			_face.draw_rect(Rect2(r.position, Vector2(46.0 * fill, 13)), (Color("ff4136") if k % 2 == 0 else Color("3f7bff")) if blink else UiKit.AMBER)
		_text(Vector2(mid.x - 150, top + 70), "The police see you" if client.seen else "Stay out of sight", 14, UiKit.PAPER if client.seen else UiKit.MUTED, HORIZONTAL_ALIGNMENT_CENTER, 300)

	# The crosshair.
	if (st.car == 0 or st.seat != 0) and st.alive and st.slot != WeaponDB.FISTS:
		var gap := 5.0 if st.held & InputCmd.AIM else 11.0
		for d: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
			_face.draw_line(mid + d * gap, mid + d * (gap + 7.0), Color(0, 0, 0, 0.5), 4.0)
			_face.draw_line(mid + d * gap, mid + d * (gap + 7.0), Color(1, 1, 1, 0.9), 2.0)
	if _hit > 0.0:
		for d: Vector2 in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
			_face.draw_line(mid + d * 9.0, mid + d * 17.0, UiKit.RED if _hit_over else Color.WHITE, 2.5)

	# Speed.
	if client.car != null:
		_text(Vector2(size.x - 250, size.y - 222), "%d" % int(Vector2(client.car.vel.x, client.car.vel.z).length() * 2.23694), 34, UiKit.PAPER, HORIZONTAL_ALIGNMENT_RIGHT, 168)
		_text(Vector2(size.x - 58, size.y - 222), "mph", 14, UiKit.MUTED)

	_draw_marks()
	_draw_words(size, mid)
	var hint := _hint()
	if not hint.is_empty():
		_draw_hint(Vector2(mid.x, size.y - 110), Pad.key(hint[0]), hint[1])
	if not st.alive:
		_text(Vector2(0, mid.y - 20), "Somebody fetches you from the hospital …", 28, UiKit.PAPER, HORIZONTAL_ALIGNMENT_CENTER, size.x)
	if (Input.is_physical_key_pressed(KEY_TAB) or Pad.down(JOY_BUTTON_DPAD_UP)) and not client.typing:
		_draw_board(mid)
	if _large.visible:
		_text(Vector2(0, size.y - 14), "%s: closer and further" % ("LB, RB" if Pad.active else "Mouse wheel"), 14, UiKit.PAPER, HORIZONTAL_ALIGNMENT_CENTER, size.x)


## A distance the way road signs give it.
static func miles(m: float) -> String:
	return "%d ft" % (roundi(m * 0.328084) * 10) if m < 300.0 else "%.1f mi" % (m / 1609.344)


## The names of others, crates and the place to go, where they are in the picture.
func _draw_marks() -> void:
	var cam := client.cam
	for eid: int in client.names:
		if eid == client.my_eid or not client.remotes.has(eid):
			continue
		var r: Remote = client.remotes[eid]
		var at := r.pos
		if r.in_car() and client.remotes.has(r.last.car):
			at = client.remotes[r.last.car].pos
		if at.distance_to(cam.global_position) < 90.0 and not cam.is_position_behind(at):
			var cargo: bool = client.board.get(eid, {}).get("cargo", false)
			_text(cam.unproject_position(at + Vector3(0, 2.25, 0)) - Vector2(80, 0), client.names[eid] + ("  ◆" if cargo else ""), 14, UiKit.AMBER if cargo else Color("d5efb0"), HORIZONTAL_ALIGNMENT_CENTER, 160)
	var marks: Array = []
	if client.has_job:
		marks.append([client.job_goal, Color("ff7f50"), ""])
	else:
		for d: Dictionary in client.drops.values():
			if d.pos.distance_to(client.state.pos) < (2500.0 if d.tide else 260.0):
				marks.append([d.pos, Color("ffd36b") if d.tide else UiKit.AMBER, Money.text(d.pay)])
	for m: Array in marks:
		var at: Vector3 = m[0] + Vector3(0, 2.4, 0)
		if cam.is_position_behind(at):
			continue
		var p := cam.unproject_position(at)
		if not Rect2(Vector2.ZERO, _face.size).grow(60.0).has_point(p):
			continue
		_face.draw_colored_polygon(PackedVector2Array([p + Vector2(-8, -12), p + Vector2(8, -12), p + Vector2(0, 0)]), m[1])
		_text(p + Vector2(-60, -18), "%s%s" % [m[2] + "  " if m[2] != "" else "", miles(at.distance_to(client.state.pos))], 13, m[1], HORIZONTAL_ALIGNMENT_CENTER, 120)


func _draw_words(size: Vector2, _mid: Vector2) -> void:
	var y := 118.0 + StatsBar.room()
	for n: Array in _notes:
		var col: Color = n[1]
		col.a = clampf(n[2], 0.0, 1.0)
		_text(Vector2(0, y), n[0], 20, col, HORIZONTAL_ALIGNMENT_CENTER, size.x)
		y += 27.0
	y = size.y - 98.0 - (50.0 if _line != null and _line.visible else 0.0) - _chat.size() * 20.0
	for c: Array in _chat:
		_text(Vector2(22, y), c[0], 15, Color(UiKit.PAPER, clampf(c[1], 0.0, 1.0)))
		y += 20.0


const _FACE := {"A": Color("5fa83c"), "B": Color("cc4035"), "X": Color("3474c8"), "Y": Color("dba32a")}


## A key as it looks on the keyboard, or a button in its colour, and what it does.
func _draw_hint(at: Vector2, key: String, text: String) -> void:
	var wide := _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
	var x := at.x - (wide + 38.0) * 0.5
	var mid := Vector2(x + 13.0, at.y - 6.0)
	if _FACE.has(key):
		_face.draw_circle(mid, 15.0, Color(0.02, 0.04, 0.05, 0.75))
		_face.draw_circle(mid, 13.0, _FACE[key])
	else:
		_face.draw_rect(Rect2(mid - Vector2(15, 15), Vector2(30, 30)), Color(0.02, 0.04, 0.05, 0.75))
		_face.draw_rect(Rect2(mid - Vector2(12.5, 12.5), Vector2(25, 25)), Color("d8d2c2"))
	_face.draw_string(_font, mid + Vector2(-15, 6), key, HORIZONTAL_ALIGNMENT_CENTER, 30, 17, Color.WHITE if _FACE.has(key) else UiKit.INK)
	_text(Vector2(x + 38.0, at.y), text, 18, UiKit.PAPER)


## The action that would do something here, and what that is.
func _hint() -> Array:
	var st := client.state
	if not st.alive or client.paused:
		return []
	if st.car != 0:
		if st.seat == 0 and client.car != null and client.car.tipped() and not client.car.dead:
			return ["steer", "steer left or right to roll it back over"]
		return []
	if client.has_job:
		pass
	else:
		for d: Dictionary in client.drops.values():
			if d.pos.distance_to(st.pos) < 4.0:
				return ["take", "take the cargo, %s" % Money.text(d.pay)]
		if shop_near() and not _shop.visible:
			return ["take", "see what the chandler has"]
	var best: Remote = null
	var least := CarMotor.GET_IN
	for r: Remote in client.remotes.values():
		if r.kind == Protocol.CAR and r.last != null:
			var off := CarMotor.off_from(r.cs, st.pos)
			if off < least:
				least = off
				best = r
	if best == null or best.last.flags & (Protocol.V_DEAD | Protocol.V_SIREN) != 0 or best.vel.length() > 6.0:
		return []
	return ["use", "%s the %s" % ["take" if best.last.flags & Protocol.V_DRIVEN else "get into", CarDB.NAMES[best.model]]]


func _draw_board(mid: Vector2) -> void:
	var eids: Array = client.board.keys()
	eids.sort_custom(func(a: int, b: int) -> bool: return client.board[a].cash > client.board[b].cash)
	var r := Rect2(mid.x - 230, 130 + StatsBar.room(), 460, 46 + eids.size() * 26)
	_panel(r, Color(0.04, 0.08, 0.09, 0.9))
	_text(r.position + Vector2(18, 30), "On the island", 18, UiKit.AMBER)
	var y := r.position.y + 58.0
	for eid: int in eids:
		var row: Dictionary = client.board[eid]
		_text(Vector2(r.position.x + 18, y), client.names.get(eid, "?") + ("  ◆" if row.cargo else ""), 16, UiKit.PAPER if eid != client.my_eid else Color("c7e86b"))
		_text(Vector2(r.position.x + 200, y), Money.text(row.cash), 16, UiKit.PAPER, HORIZONTAL_ALIGNMENT_RIGHT, 130)
		_text(Vector2(r.position.x + 340, y), "%d ms" % row.ping, 16, UiKit.MUTED, HORIZONTAL_ALIGNMENT_RIGHT, 100)
		y += 26.0
