class_name Hud
extends CanvasLayer
## What lies over the picture: map, health, money, the job, how much one is wanted,
## and the menus one opens in the game.

var client: GameClient

var _face: Control ## everything that is drawn by hand
var _map: MapView
var _menu: PauseMenu
var _shop: PanelContainer
var _shop_list: VBoxContainer
var fits: Fitting ## the other kind of store
var mods: ModPanel ## and what is open in a mod shop
var _served := false ## what is open is what the server offers at one of the Desks, and where one was then
var _served_at := Vector3.ZERO
var _served_in := 0
var _line: LineEdit
var wheel: WeaponWheel
var _notes: Array = [] ## [text, colour, seconds left]
var _chat: Array = []
var _hit := 0.0
var _hit_over := false
var _hurts: Array = [] ## [from where, seconds left]
var _red := 0.0
var _over_for := 0.0 ## seconds that one has been dead
var _had := -1 ## the cash of a moment ago
var _change := 0 ## what came or went, shown beside it for a while
var _change_left := 0.0
var _slot := 0 ## what is in hand, and for how long that is still news
var _drawn := 0.0
var _font: Font
var _heavy: FontVariation ## for the one word that says it all
var _curtain: Curtain ## until the server has answered
var _result: Array = [] ## how something went: [title, text, colour, seconds it has been there]
var _black := 0.0 ## from 1 to 0 after one was put somewhere else
var _black_for := 0.0 ## seconds since then
var _rides := "" ## where a taxi takes one
var _rides_left := 0.0 ## seconds in which it may still come
var _counted := -1 ## the last second of a countdown that was heard
var _low_in := 0 ## the car whose tank is all but empty, once one has been told
var _up_taken := false ## the cross is still held up after it has said yes


func _ready() -> void:
	_face = Control.new()
	_face.theme = UiKit.theme()
	_face.set_anchors_preset(Control.PRESET_FULL_RECT)
	_face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_face.draw.connect(_draw_face)
	add_child(_face)
	_curtain = Curtain.new()
	_curtain.says = "Starting a local server …" if client.own_server else "Joining the server at %s …" % client.address
	_curtain.below = "%s to go back" % ("B" if Pad.active else "Esc")
	add_child(_curtain)
	_font = ThemeDB.fallback_font
	_heavy = FontVariation.new()
	_heavy.base_font = _font
	_heavy.variation_embolden = 1.1
	_heavy.spacing_glyph = 6


func start() -> void:
	_curtain.queue_free()
	Pad.menu = false
	_map = MapView.new()
	_map.client = client
	_map.custom_minimum_size = Vector2(230, 190)
	_map.size = Vector2(230, 190)
	_map.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_KEEP_SIZE, 20)
	_face.add_child(_map)
	_menu = PauseMenu.new()
	_menu.client = client
	_menu.closed.connect(func() -> void:
		client.paused = false
		_mouse())
	_menu.theme = UiKit.theme()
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
	wheel = WeaponWheel.new()
	wheel.client = client
	_face.add_child(wheel)
	add_child(_menu) # over everything else


func _make_shop() -> void:
	_shop = PanelContainer.new()
	_shop.custom_minimum_size = Vector2(430, 0)
	_shop_list = VBoxContainer.new()
	_shop_list.add_theme_constant_override("separation", 7)
	_shop.add_child(_shop_list)
	_centre(_shop)
	fits = Fitting.new()
	fits.client = client
	_centre(fits, 0.5)
	mods = ModPanel.new()
	mods.client = client
	_centre(mods, 0.52)


## What this kind of store sells.
func _fill_shop(kind: int) -> void:
	for c in _shop_list.get_children():
		_shop_list.remove_child(c)
		c.queue_free()
	_shop_list.add_child(UiKit.label(Stores.NAMES[kind], 24, UiKit.AMBER))
	var list: Array = Stores.GOODS[kind]
	var into: Container = _shop_list
	if list.size() > 7:
		into = GridContainer.new()
		(into as GridContainer).columns = 2
		into.add_theme_constant_override("h_separation", 7)
		into.add_theme_constant_override("v_separation", 7)
		_shop_list.add_child(into)
	for k in list.size():
		var g: Array = list[k]
		var words := "%s   —   %s" % [g[0], Money.text(g[1])]
		if g[4] > 0:
			words += "   +%d health" % g[4]
		var b := UiKit.button(words, func() -> void: client.buy(Stores.code(kind, k)))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		into.add_child(b)
	_shop_list.add_child(UiKit.button("Done", toggle_shop))


## What the server offers at a counter or in a ring, or null if there is nothing any more.
func serve(m: DeskMenu) -> void:
	if m == null:
		if _served and _shop.visible:
			toggle_shop()
		return
	if _menu.visible or _line.visible or not client.state.alive:
		return
	var had := get_viewport().gui_get_focus_owner()
	var on := had.get_index() if had != null and _served and _shop_list.is_ancestor_of(had) else -1
	for c in _shop_list.get_children():
		_shop_list.remove_child(c)
		c.queue_free()
	_shop_list.add_child(UiKit.label(m.title, 24, UiKit.AMBER))
	if m.note != "":
		var l := UiKit.label(m.note, 15, UiKit.MUTED)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = 440.0
		_shop_list.add_child(l)
	for r in m.rows:
		var b := UiKit.button(r.says + ("   —   " + r.right if r.right != "" else ""), func() -> void: client.pick(r.code))
		b.disabled = not r.on
		b.focus_mode = Control.FOCUS_ALL if r.on else Control.FOCUS_NONE
		_shop_list.add_child(b)
	_shop_list.add_child(UiKit.button("Done", toggle_shop))
	if not _shop.visible or not _served:
		_served_at = client.state.pos
		_served_in = client.state.car
	_served = true
	fits.visible = false
	_shop.visible = true
	if on > 0 and on < _shop_list.get_child_count() and (_shop_list.get_child(on) as Control).focus_mode == Control.FOCUS_ALL:
		(_shop_list.get_child(on) as Control).grab_focus()
	else:
		UiKit.focus_first(_shop)
	_mouse()


## The mod shop is ready for the car one sits in.
func open_mods() -> void:
	if _menu.visible or _line.visible or shop_open() or not client.at_wheel() or client.my_car == null:
		return
	client.face_car()
	mods.open(client.my_car, toggle_shop)
	UiKit.focus_first(mods)
	_mouse()


## One has left whoever had something to offer.
func _walked_off() -> bool:
	if not client.state.alive:
		return true
	if mods.visible:
		return not client.at_wheel() or client.my_car != mods.car or Desks.near(client.plan, client.car.pos, client.car) == null
	if _served and _shop.visible:
		return client.state.car != _served_in or client.state.pos.distance_to(_served_at) > (3.0 if _served_in == 0 else 14.0) or client.occupied()
	return shop_near() < 0


func _centre(panel: Control, from := 0.0) -> void:
	var c := CenterContainer.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.anchor_left = from
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.add_child(panel)
	_face.add_child(c)
	panel.add_to_group("menu_panel")
	panel.visible = false


func set_paused(p: bool, into_map := false) -> void:
	if p:
		if shop_open():
			toggle_shop()
		client.paused = true
		_menu.open(into_map)
		_mouse()
	elif _menu.visible:
		_menu.close()


func wants_mouse() -> bool:
	return _menu != null and _line != null and (_menu.visible or shop_open() or _line.visible)


func shop_open() -> bool:
	return _shop != null and (_shop.visible or fits.visible or mods.visible)


## Whether one tries on clothes or sits at the hairdresser's, and looks at oneself. Or at the car,
## in a mod shop.
func fitting() -> bool:
	return fits != null and (fits.visible or mods.visible)


## The kind of store one can buy something in where one stands, or -1: at the counter from
## whoever stands behind it, or anywhere near where they fit clothes and cut hair.
func shop_near() -> int:
	var at := client.state.pos
	var kind := client.plan.store_at(at, 9.0)
	if kind < 0 or kind not in Stores.AT_COUNTER:
		return client.plan.store_at(at, 4.0)
	var clerk := _clerk_near(at, Stores.REACH)
	return Outfit.store_of(clerk.look) if clerk != null and clerk.serves() else -1


## The nearest clerk within `reach`.
func _clerk_near(at: Vector3, reach: float) -> Remote:
	var best: Remote = null
	for r: Remote in client.remotes.values():
		if r.kind == Protocol.PERSON and r.role == Person.CLERK and r.last != null and r.alive():
			var d := r.last.pos.distance_to(at)
			if d < reach:
				reach = d
				best = r
	return best


func toggle_shop() -> void:
	var kind := shop_near()
	if shop_open():
		if fits.visible: # whoever has not paid gives it back
			client.me.dress(client.wears)
		if mods.visible:
			mods.give_back()
			mods.visible = false
		_served = false
		_shop.visible = false
		fits.visible = false
	elif kind in [Rooms.CLOTHES, Rooms.HAIR]:
		client.face_me(kind)
		fits.open(kind, toggle_shop)
		UiKit.focus_first(fits)
	elif kind >= 0 and kind not in Stores.DESKS:
		_shop.visible = true
		_fill_shop(kind)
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


func _start_typing() -> void:
	_line.visible = true
	client.typing = true
	_mouse()
	_line.grab_focus.call_deferred()


func _pad(event: InputEventJoypadButton) -> void:
	if wheel.visible:
		return
	if _menu.visible:
		if _menu.press(event):
			get_viewport().set_input_as_handled()
		return
	match event.button_index:
		JOY_BUTTON_START:
			set_paused(true)
		JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN:
			if Pad.menu or not _answer(event.button_index == JOY_BUTTON_DPAD_UP):
				return
			_up_taken = true
		JOY_BUTTON_BACK:
			if Pad.menu:
				return
			set_paused(true, true)
		JOY_BUTTON_B:
			# Only if there was something to close: otherwise it is for the game.
			if not shop_open():
				return
			toggle_shop()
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
		_pad(pad)


func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo and (_menu == null or not _menu.visible) or client == null or not client.in_game or _line == null:
		return
	if _line.visible:
		if key.keycode == KEY_ESCAPE:
			_stop_typing()
		return
	if _menu.visible:
		Pad.keys_touched()
		if _menu.press(key):
			get_viewport().set_input_as_handled()
		return
	match key.physical_keycode:
		KEY_ESCAPE:
			if shop_open():
				toggle_shop()
			else:
				set_paused(true)
			get_viewport().set_input_as_handled()
		KEY_M:
			set_paused(true, true)
			get_viewport().set_input_as_handled()
		KEY_T:
			if not client.paused:
				_start_typing()
				get_viewport().set_input_as_handled()
		KEY_Y, KEY_N:
			if _answer(key.physical_keycode == KEY_Y):
				get_viewport().set_input_as_handled()
		KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9:
			var k := key.physical_keycode - KEY_1
			if _shop.visible and shop_near() >= 0 and k < Stores.GOODS[shop_near()].size():
				client.buy(Stores.code(shop_near(), k))


## Yes or no to whoever asks one along. False if nobody does.
func _answer(yes: bool) -> bool:
	var by := client.asks_me()
	if by == 0 or client.paused or shop_open():
		return false
	client.ask_job(Jobs.JOIN if yes else Jobs.REFUSE, by)
	client.sfx.flat("click", -6.0)
	return true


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


## Across the picture, for a few seconds.
func result(title: String, text: String, tone: int) -> void:
	_result = [title, text, [UiKit.PAPER, Color("ffc94d"), Color("ff8a70")][tone], 0.0]


## One is somewhere else now: that is a cut, and not a flight.
func blink() -> void:
	_black = 1.0
	_black_for = 0.0
	if _rides_left <= 0.0:
		_rides = ""


## A taxi has been called. The picture then stays dark until there is something to see there.
func rides_to(where: String) -> void:
	_rides = where
	_rides_left = 2.0


## There is something new on the page of jobs.
func jobs_changed() -> void:
	if _menu != null:
		_menu.jobs.changed()


func hit(over: bool) -> void:
	_hit = 0.22
	_hit_over = over


func hurt(from: Vector3, harm: int) -> void:
	_red = minf(_red + harm / 70.0, 0.8)
	_hurts.append([from, 1.0])


func _process(delta: float) -> void:
	_hit = maxf(_hit - delta, 0.0)
	_red = maxf(_red - delta * 0.7, 0.0)
	_over_for = _over_for + delta if client != null and client.in_game and not client.state.alive else 0.0
	_change_left = maxf(_change_left - delta, 0.0)
	_rides_left -= delta
	_black_for += delta
	if _black == 1.0 and _rides != "" and _black_for < 5.0 and (_black_for < 1.1 or client.world != null and not client.world.ready_near(client.state.pos, 90.0)):
		client.world.rush = true
	elif _black > 0.0:
		_black = maxf(_black - delta * 1.6, 0.0)
		if _rides != "":
			client.world.rush = false
			_rides = "" if _black == 0.0 else _rides
	if not _result.is_empty():
		_result[3] += delta
		if _result[3] > RESULT_FOR:
			_result.clear()
	_count_down()
	_watch_gas()
	if client != null and client.in_game:
		_drawn = maxf(_drawn - delta, 0.0) if client.state.slot == _slot else 2.5
		_slot = client.state.slot
	if client != null and client.in_game and client.stat_snapshots > 0 and client.cash != _had:
		if _had >= 0:
			_change = client.cash - _had + (_change if _change_left > 0.0 else 0)
			_change_left = 4.0
		_had = client.cash
	for list: Array in [_notes, _chat, _hurts]:
		for k in range(list.size() - 1, -1, -1):
			list[k][-1] -= delta
			if list[k][-1] <= 0.0:
				list.remove_at(k)
	if shop_open() and _walked_off():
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
		return
	var st := client.state
	var mid := size * 0.5
	_map.visible = not client.scoped and not fitting() and not (_rides != "" and _black > 0.6)
	if client.scoped:
		_draw_scope(size, mid)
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
	var armed := not client.at_wheel() or client.aims_in_car() or st.reload_left > 0.0 or _drawn > 0.0 # at the wheel it only says so then
	_text(Vector2(32, y + 24), WeaponDB.NAMES[st.slot] if armed else CarDB.NAMES[client.car.model] if client.car != null else "", 18, UiKit.PAPER)
	if WeaponDB.eats(st.slot) and armed:
		var ammo := "reloading" if st.reload_left > 0.0 and not WeaponDB.SINGLY[st.slot] and st.slot != WeaponDB.GRENADE else WeaponWheel._rounds(st, st.slot)
		_text(Vector2(32, y + 24), ammo, 18, UiKit.AMBER, HORIZONTAL_ALIGNMENT_RIGHT, 246)

	# The job. All that stands at the top makes room for the stats bar.
	var top := StatsBar.room()
	if client.task != null:
		_draw_task(top + 20.0)
	elif client.has_job:
		var mates := Array(client.job_with).map(func(eid: int) -> String: return client.names.get(eid, "?"))
		_panel(Rect2(20, top + 20, 270, 58 if mates.is_empty() else 80))
		if not mates.is_empty():
			_text(Vector2(34, top + 89), "With %s" % ", ".join(mates), 14, Color("8fe3ff"), HORIZONTAL_ALIGNMENT_LEFT, 242)
		var person := client.job_kind in [Protocol.RIDER, Protocol.COMING]
		_text(Vector2(34, top + 45), ("Passenger, %s" if person else "Deliver for %s") % Money.text(client.job_pay), 16, UiKit.AMBER)
		if client.job_kind == Protocol.COMING:
			_text(Vector2(34, top + 67), "Wait until they are in", 14, UiKit.MUTED)
		else:
			var left := maxi(int((client.job_until - client.server_time) / 60.0), 0)
			_text(Vector2(34, top + 45), "%d:%02d" % [left / 60, left % 60], 16, UiKit.RED if left < 20 else UiKit.PAPER, HORIZONTAL_ALIGNMENT_RIGHT, 242)
			var off := client.job_goal.distance_to(st.pos)
			_text(Vector2(34, top + 67), _what_now(off), 14, UiKit.MUTED)

	# How much the police want one, and the money. The stars say it all: they are there
	# while one is wanted, and blink while the police do not know where one is.
	var y2 := top + 22.0
	var lit := ServerPlayer.stars(client.heat)
	if lit > 0:
		var on := client.seen or Time.get_ticks_msec() / 350 % 2 == 0
		for k in STARS:
			_star(Vector2(size.x - 38.0 - (STARS - 1 - k) * 36.0, y2 + 15.0), 16.0, k < lit, on)
		y2 += 38.0
	_text(Vector2(size.x - 320, y2 + 21.0), Money.text(client.cash), 25, Color("a9dba0"), HORIZONTAL_ALIGNMENT_RIGHT, 300)
	if _change_left > 0.0 and _change != 0:
		_text(Vector2(size.x - 320, y2 + 47.0), ("+" if _change > 0 else "−") + Money.text(absi(_change)), 18, Color(Color("a9dba0") if _change > 0 else UiKit.RED, minf(_change_left, 1.0)), HORIZONTAL_ALIGNMENT_RIGHT, 300)

	# The crosshair.
	if not client.scoped and (st.car == 0 or client.aims_in_car()) and st.alive and st.open <= 0.0 and not FootMotor.rushes(st) and WeaponDB.HOW[st.slot] != WeaponDB.BLOW and not wheel.visible and not fitting():
		_draw_cross(mid, st)
	if _hit > 0.0:
		for d: Vector2 in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
			_face.draw_line(mid + d * 9.0, mid + d * 17.0, UiKit.RED if _hit_over else Color.WHITE, 2.5)

	# Speed.
	if client.car != null and not fitting():
		_text(Vector2(size.x - 250, size.y - 222), "%d" % int(Vector2(client.car.vel.x, client.car.vel.z).length() * 2.23694), 34, UiKit.PAPER, HORIZONTAL_ALIGNMENT_RIGHT, 168)
		_text(Vector2(size.x - 58, size.y - 222), "mph", 14, UiKit.MUTED)
		if client.flies():
			_draw_flight(size)
		_draw_gauge(size)
	elif client.car == null and st.alive and (st.open > 0.0 or FootMotor.rushes(st)):
		_draw_fall(size)
	if st.packed and st.alive:
		_draw_pack(Vector2(312, y + 27))

	_draw_bend(size)
	_draw_cruise(size)
	if not fitting():
		_draw_marks()
	_draw_words(size, mid)
	_draw_asking(top)
	var hint := _hint()
	if not hint.is_empty():
		if hint[0] == "":
			_text(Vector2(0, size.y - 110), hint[1], 18, UiKit.PAPER, HORIZONTAL_ALIGNMENT_CENTER, size.x)
		else:
			_draw_hint(Vector2(mid.x, size.y - 110), Pad.key(hint[0]), hint[1])
	_draw_count(size, mid)
	_draw_work(size, mid)
	if not st.alive:
		_draw_wasted(size, mid)
	_draw_result(size)
	if _black > 0.0:
		_face.draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, smoothstep(0.0, 0.7, _black)))
		if _rides != "":
			_text(Vector2(0, size.y * 0.5), _rides, 30, Color(UiKit.PAPER, smoothstep(0.3, 0.9, _black)), HORIZONTAL_ALIGNMENT_CENTER, size.x)
	_up_taken = _up_taken and Pad.down(JOY_BUTTON_DPAD_UP)
	if (Input.is_physical_key_pressed(KEY_Z) or Pad.down(JOY_BUTTON_DPAD_UP) and not _up_taken) and not client.typing and not client.paused:
		_draw_board(mid)


## The picture goes dark, and across it stands what has become of one.
func _draw_wasted(size: Vector2, mid: Vector2) -> void:
	var dark := smoothstep(0.15, 1.1, _over_for)
	_face.draw_rect(Rect2(Vector2.ZERO, size), Color(0.03, 0.02, 0.02, 0.5 * dark))
	var on := smoothstep(0.55, 0.85, _over_for)
	if on <= 0.0:
		return
	var tall := size.y * 0.15
	var from := mid.y - tall * 0.5
	for k in 2: # a band that fades out to the sides
		var x0 := mid.x if k == 0 else 0.0
		var a := Color(0, 0, 0, 0.62 * on)
		var b := Color(0, 0, 0, 0.0)
		_face.draw_polygon(PackedVector2Array([Vector2(x0, from), Vector2(x0 + mid.x, from), Vector2(x0 + mid.x, from + tall), Vector2(x0, from + tall)]), PackedColorArray([a, b, b, a] if k == 0 else [b, a, a, b]))
	var big := roundi(size.y * 0.098)
	var grows := lerpf(1.35, 1.0, on) + 0.012 * minf(_over_for, 6.0)
	_face.draw_set_transform(mid, 0.0, Vector2.ONE * grows)
	var at := Vector2(-size.x * 0.5, big * 0.355)
	_face.draw_string_outline(_heavy, at, "WASTED", HORIZONTAL_ALIGNMENT_CENTER, size.x, big, roundi(big * 0.16), Color(0.06, 0.0, 0.0, 0.85 * on))
	_face.draw_string(_heavy, at, "WASTED", HORIZONTAL_ALIGNMENT_CENTER, size.x, big, Color(0.80, 0.13, 0.11, on))
	_face.draw_set_transform(Vector2.ZERO)


const RESULT_FOR := 6.5 ## seconds
const PLACES: Array[String] = ["", "1st", "2nd", "3rd"]


static func place_text(n: int) -> String:
	return PLACES[n] if n < PLACES.size() else "%dth" % n


## What one is to do, how far one has got with it, and the clock.
func _draw_task(top: float) -> void:
	var t := client.task
	const WIDE := 300.0
	var inner := WIDE - 28.0
	var tall := 0.0
	if t.text != "":
		tall = _font.get_multiline_string_size(t.text, HORIZONTAL_ALIGNMENT_LEFT, inner, 15).y
	var last := t.of > 0 or t.place > 0 or t.pay > 0
	var mates := Array(t.with).map(func(eid: int) -> String: return client.names.get(eid, "?"))
	_panel(Rect2(20, top, WIDE, 36.0 + (tall + 6.0 if tall > 0.0 else 0.0) + (24.0 if last else 0.0) + (22.0 if not mates.is_empty() else 0.0)))
	var clock := ""
	var col := UiKit.PAPER
	if t.clock == JobTask.DOWN:
		var left := maxi(ceili((t.tick - client.server_time) / 60.0), 0)
		clock = "%d:%02d" % [left / 60, left % 60]
		col = UiKit.RED if left < 20 else UiKit.PAPER
	elif t.clock == JobTask.UP:
		var gone := maxf((client.server_time - t.tick) / 60.0, 0.0)
		clock = "%d:%04.1f" % [int(gone) / 60, fmod(gone, 60.0)]
	_text(Vector2(34, top + 24), t.title, 16, UiKit.AMBER, HORIZONTAL_ALIGNMENT_LEFT, inner - (62.0 if clock != "" else 0.0))
	_text(Vector2(34, top + 24), clock, 16, col, HORIZONTAL_ALIGNMENT_RIGHT, inner)
	var y := top + 34.0
	if tall > 0.0:
		var at := Vector2(34, y + _font.get_ascent(15))
		_face.draw_multiline_string_outline(_font, at, t.text, HORIZONTAL_ALIGNMENT_LEFT, inner, 15, -1, 4, Color(0.02, 0.04, 0.05, 0.6))
		_face.draw_multiline_string(_font, at, t.text, HORIZONTAL_ALIGNMENT_LEFT, inner, 15, -1, UiKit.PAPER)
		y += tall + 6.0
	if last:
		var says := PackedStringArray()
		if t.place > 0:
			says.append("%s of %d" % [place_text(t.place), t.among])
		if t.of > 0:
			says.append("%d / %d" % [t.done, t.of])
		_text(Vector2(34, y + 14.0), "   ".join(says), 15, UiKit.MUTED)
		if t.pay > 0:
			_text(Vector2(34, y + 14.0), Money.text(t.pay), 15, Color("a9dba0"), HORIZONTAL_ALIGNMENT_RIGHT, inner)
		y += 22.0
	if not mates.is_empty():
		_text(Vector2(34, y + 14.0), "With %s" % ", ".join(mates), 14, Color("8fe3ff"), HORIZONTAL_ALIGNMENT_LEFT, inner)


## Somebody asks one along: who, to what, and the two keys that answer.
func _draw_asking(top: float) -> void:
	var by := client.asks_me()
	if by == 0 or client.paused or shop_open() or not _result.is_empty():
		return
	var says := client.asks_what(by)
	var wide := maxf(_font.get_string_size(says, HORIZONTAL_ALIGNMENT_LEFT, -1, 19).x + 44.0, 330.0)
	var x := maxf((_face.size.x - wide) * 0.5, 334.0) # beside what there is to do
	_panel(Rect2(x, top + 14.0, wide, 74.0), Color(0.04, 0.08, 0.09, 0.88))
	_text(Vector2(x, top + 40.0), says, 19, Color("8fe3ff"), HORIZONTAL_ALIGNMENT_CENTER, wide)
	_draw_hint(Vector2(x + wide * 0.5 - 76.0, top + 72.0), Pad.key("yes"), "Join")
	_draw_hint(Vector2(x + wide * 0.5 + 76.0, top + 72.0), Pad.key("no"), "No")


## Three, two, one: heard, and seen in the middle.
func _count_down() -> void:
	if client == null or client.task == null or client.task.clock not in [JobTask.COUNT, JobTask.UP]:
		_counted = -1
		return
	var left := ceili((client.task.tick - client.server_time) / 60.0)
	if client.task.clock == JobTask.COUNT and left in [1, 2, 3] and left != _counted:
		_counted = left
		client.sfx.flat("count", -2.0)
		Pad.rumble(0.0, 0.35, 0.08)
	elif left <= 0 and _counted > 0:
		_counted = 0
		client.sfx.flat("go", -2.0)
		Pad.rumble(0.3, 0.7, 0.2)


func _draw_count(size: Vector2, mid: Vector2) -> void:
	var t := client.task
	if t == null or t.clock != JobTask.COUNT and _counted != 0:
		return
	var left := (t.tick - client.server_time) / 60.0
	var says := ""
	var share := 1.0
	if left > 3.0:
		says = "Starts in %d" % ceili(left)
		_text(Vector2(0, size.y * 0.27), says, 24, UiKit.AMBER, HORIZONTAL_ALIGNMENT_CENTER, size.x)
		return
	if left > 0.0:
		says = str(ceili(left))
		share = fmod(left, 1.0)
	elif left > -1.0:
		says = "GO"
		share = 1.0 + left
	else:
		return
	var big := roundi(size.y * 0.13)
	_face.draw_set_transform(Vector2(mid.x, size.y * 0.32), 0.0, Vector2.ONE * (0.8 + 0.3 * share))
	var at := Vector2(-size.x * 0.5, big * 0.355)
	var a := smoothstep(0.0, 0.3, share)
	_face.draw_string_outline(_heavy, at, says, HORIZONTAL_ALIGNMENT_CENTER, size.x, big, roundi(big * 0.14), Color(0.02, 0.04, 0.05, 0.8 * a))
	_face.draw_string(_heavy, at, says, HORIZONTAL_ALIGNMENT_CENTER, size.x, big, Color(Color("7dff9a") if says == "GO" else UiKit.AMBER, a))
	_face.draw_set_transform(Vector2.ZERO)


## Something that takes a moment, and how much of it is done.
func _draw_work(size: Vector2, mid: Vector2) -> void:
	if client.works_for <= 0.0 or not client.state.alive:
		return
	var box := Rect2(mid.x - 130.0, size.y * 0.64, 260.0, 12.0)
	_face.draw_rect(box.grow(3.0), Color(0.04, 0.08, 0.09, 0.8))
	_face.draw_rect(Rect2(box.position, Vector2(box.size.x * client.works, box.size.y)), UiKit.AMBER)
	_text(box.position + Vector2(0, -10.0), client.works_at, 17, UiKit.PAPER, HORIZONTAL_ALIGNMENT_CENTER, box.size.x)


## How something went, in large letters.
func _draw_result(size: Vector2) -> void:
	if _result.is_empty():
		return
	var t: float = _result[3]
	var a := smoothstep(0.0, 0.25, t) * smoothstep(RESULT_FOR, RESULT_FOR - 0.8, t)
	var y := size.y * 0.24
	var tall := size.y * 0.13
	for k in 2: # a band that fades out to the sides
		var x0 := size.x * 0.5 * (1 - k)
		var dark := Color(0, 0, 0, 0.5 * a)
		var none := Color(0, 0, 0, 0)
		_face.draw_polygon(PackedVector2Array([Vector2(x0, y - tall * 0.5), Vector2(x0 + size.x * 0.5, y - tall * 0.5), Vector2(x0 + size.x * 0.5, y + tall * 0.5), Vector2(x0, y + tall * 0.5)]), PackedColorArray([dark, none, none, dark] if k == 0 else [none, dark, dark, none]))
	var big := roundi(size.y * 0.062)
	_face.draw_set_transform(Vector2(size.x * 0.5, y - tall * 0.1), 0.0, Vector2.ONE * lerpf(1.25, 1.0, smoothstep(0.0, 0.3, t)))
	var at := Vector2(-size.x * 0.5, big * 0.3)
	_face.draw_string_outline(_heavy, at, _result[0], HORIZONTAL_ALIGNMENT_CENTER, size.x, big, roundi(big * 0.16), Color(0.02, 0.03, 0.04, 0.85 * a))
	_face.draw_string(_heavy, at, _result[0], HORIZONTAL_ALIGNMENT_CENTER, size.x, big, Color(_result[2], a))
	_face.draw_set_transform(Vector2.ZERO)
	_text(Vector2(0, y + tall * 0.5 - 12.0), _result[1], 19, Color(UiKit.PAPER, a), HORIZONTAL_ALIGNMENT_CENTER, size.x)


const FEET := 3.28084 ## in a metre

## Of a plane or a helicopter: how high it is above what lies under it, how its nose points
## and how far over it is, and how much its engines give.
func _draw_flight(size: Vector2) -> void:
	var c := client.car
	var m := c.model
	var up := maxf(AirMotor.above(c, client.plan), 0.0)
	_text(Vector2(size.x - 250, size.y - 254), "%d" % int(up * FEET), 26, UiKit.PAPER, HORIZONTAL_ALIGNMENT_RIGHT, 168)
	_text(Vector2(size.x - 58, size.y - 254), "ft", 14, UiKit.MUTED)
	var b := Basis(c.rot)
	var at := Vector2(size.x - 262.0, size.y - 236.0)
	const R := 27.0
	_face.draw_circle(at, R + 3.0, Color(0.04, 0.08, 0.09, 0.72))
	var bank := AirMotor.bank_of(b)
	var nose := clampf(asin(clampf(-b.z.y, -1.0, 1.0)) * 40.0, -R + 4.0, R - 4.0)
	var line := Vector2(cos(bank), -sin(bank))
	var down := Vector2(sin(bank), cos(bank))
	var middle := at + down * nose
	var half := sqrt(maxf(R * R - nose * nose, 0.0))
	var ground := PackedVector2Array()
	for k in 13: # the ground, below the horizon
		var a := lerpf(-1.0, 1.0, k / 12.0) * acos(clampf(nose / R, -1.0, 1.0))
		ground.append(at + (down * cos(a) + line * sin(a)) * R)
	_face.draw_circle(at, R, Color("4a7f9d"))
	if half > 1.0:
		_face.draw_colored_polygon(ground, Color("8a6a42"))
	_face.draw_line(middle - line * half, middle + line * half, UiKit.PAPER, 1.5)
	for s: float in [-1.0, 1.0]:
		_face.draw_line(at + Vector2(s * 6.0, 0), at + Vector2(s * 16.0, 0), UiKit.AMBER, 3.0)
	_face.draw_circle(at, 2.0, UiKit.AMBER)
	# Its engines.
	var bar := Rect2(size.x - 306.0, size.y - 264.0, 8.0, 56.0)
	_face.draw_rect(bar.grow(2.0), Color(0.04, 0.08, 0.09, 0.72))
	var share := clampf(c.power, 0.0, 1.0)
	_face.draw_rect(Rect2(bar.position + Vector2(0, bar.size.y * (1.0 - share)), Vector2(bar.size.x, bar.size.y * share)), UiKit.AMBER)
	var says := ""
	if not client.at_wheel() or c.dead or client.task != null and client.task.clock == JobTask.COUNT:
		pass # or the count to the start is in the same place
	elif c.slides and not c.grounded:
		says = "Too slow! Nose down and more power"
	elif maxf(absf(c.pos.x), absf(c.pos.z)) > AirMotor.EDGE:
		says = "Nothing but ocean out here. Turning back"
	elif c.pos.y > AirDB.CEILING[m - AirDB.FIRST] * 0.96:
		says = "The air is too thin to climb any higher"
	elif not AirDB.wings(m) and c.grounded and c.power < 0.9:
		says = "The rotor is getting up to speed"
	if says != "":
		_text(Vector2(0, size.y * 0.27), says, 20, UiKit.AMBER, HORIZONTAL_ALIGNMENT_CENTER, size.x)


## How much gas there is, from empty to full, and while it runs in, what the pump says.
func _draw_gauge(size: Vector2) -> void:
	var c := client.car
	if c.dead:
		return
	var left := c.fuel if client.at_wheel() else client.fuel
	var low := left <= Fuel.LOW
	var on := not low or client.fills or Time.get_ticks_msec() / 400 % 2 == 0
	var col := UiKit.PAPER if left > 0.25 else (UiKit.AMBER if not low else UiKit.RED)
	var dark := Color(0.04, 0.08, 0.09, 0.72)
	# Left of the speed, or upright beside the power of an engine in the air.
	var up := client.flies()
	var bar := Rect2(size.x - 332.0, size.y - 264.0, 8.0, 56.0) if up else Rect2(size.x - 226.0, size.y - 238.0, 80.0, 9.0)
	_face.draw_rect(bar.grow(2.0), dark)
	if up:
		_face.draw_rect(Rect2(bar.position.x, bar.end.y - bar.size.y * left, bar.size.x, bar.size.y * left), col)
	else:
		_face.draw_rect(Rect2(bar.position, Vector2(bar.size.x * left, bar.size.y)), col)
	for k in 3:
		var at := bar.position + bar.size * (k + 1) / 4.0
		if up:
			_face.draw_line(Vector2(bar.position.x, at.y), Vector2(bar.end.x, at.y), Color(0.04, 0.08, 0.09, 0.8), 1.5)
		else:
			_face.draw_line(Vector2(at.x, bar.position.y), Vector2(at.x, bar.end.y), Color(0.04, 0.08, 0.09, 0.8), 1.5)
	if on:
		var mid := Vector2(bar.position.x + 3.0, bar.position.y - 14.0) if up else Vector2(bar.position.x - 14.0, bar.position.y + 4.0)
		MapView.pump(_face, mid, 1.15, col)
	if client.has_jets(): # and below it how much gas there is for those
		var gas := 1.0 - c.power
		bar = Rect2(bar.position.x, bar.end.y + 9.0, bar.size.x, 6.0)
		_face.draw_rect(bar.grow(2.0), dark)
		_face.draw_rect(Rect2(bar.position, Vector2(bar.size.x * gas, bar.size.y)), Color("9fe0ff") if not c.spent else UiKit.MUTED)
		_flame(Vector2(bar.position.x - 14.0, bar.position.y + 3.0), Color("9fe0ff") if not c.spent else UiKit.MUTED)
	if client.fills:
		_draw_pump(size)
	elif left <= 0.0 and client.at_wheel() and not (client.task != null and client.task.clock == JobTask.COUNT):
		var says := "Out of gas" if Fuel.TAKES[c.model] != Fuel.CHARGE else "The battery is empty"
		if client.flies() and not c.grounded:
			says += ". Glide down to somewhere level" if AirDB.wings(c.model) else ". The rotor still turns: pick a place and let it sink"
		elif c.model == CarDB.HALYARD:
			says += ". The sails still work"
		_text(Vector2(0, size.y * 0.27), says, 20, UiKit.AMBER, HORIZONTAL_ALIGNMENT_CENTER, size.x)


## The sign of the jets.
func _flame(p: Vector2, col: Color) -> void:
	_face.draw_colored_polygon(PackedVector2Array([p + Vector2(5.5, -3.4), p + Vector2(5.5, 3.4), p + Vector2(0.5, 3.6), p + Vector2(-2.5, 1.6), p + Vector2(-7.0, 0.0), p + Vector2(-2.5, -1.6), p + Vector2(0.5, -3.6)]), col)


## The display of the pump: what has gone in so far, and what that costs.
func _draw_pump(size: Vector2) -> void:
	var gallons := maxf(client.fuel - client.filled_from, 0.0) * Fuel.TANK[client.car.model]
	var sale := ceili(gallons * client.pays_gas / 1000.0 - 0.001)
	var box := Rect2(size.x * 0.5 - 150.0, size.y - 300.0, 300.0, 146.0)
	_panel(box, Color(0.04, 0.08, 0.09, 0.9))
	for row in 2:
		var y := box.position.y + 14.0 + row * 50.0
		var dark := Rect2(box.position.x + 126.0, y, 160.0, 44.0)
		_face.draw_rect(dark, Color("0d1210"))
		_text(Vector2(box.position.x + 16.0, y + 28.0), ["This sale $", "kWh" if Fuel.TAKES[client.car.model] == Fuel.CHARGE else "Gallons"][row], 16, UiKit.MUTED)
		var text := str(sale) if row == 0 else ("%.2f" % gallons if gallons < 100.0 else "%.1f" % gallons)
		var high := 29.0
		var at := Vector2(dark.end.x - 12.0 - Digits.wide(text) * high, y + 36.5)
		for bar: Array in Digits.bars(text):
			var p := PackedVector2Array()
			for q: Vector2 in bar[0]:
				p.append(at + Vector2(q.x, -q.y) * high)
			_face.draw_colored_polygon(p, Color("ff5a34") if bar[1] else Color(1, 1, 1, 0.045))
	_text(Vector2(box.position.x, box.end.y - 14.0), "%s, %s a %s" % [Fuel.NAMES[Fuel.TAKES[client.car.model]].capitalize(), Fuel.price_text(client.pays_gas), Fuel.unit(client.car.model)], 15, UiKit.MUTED, HORIZONTAL_ALIGNMENT_CENTER, box.size.x)


## For somebody without a plane: how fast they come down, and how far it still is.
func _draw_fall(size: Vector2) -> void:
	var st := client.state
	_text(Vector2(size.x - 250, size.y - 222), "%d" % int(st.vel.length() * 2.23694), 34, UiKit.PAPER, HORIZONTAL_ALIGNMENT_RIGHT, 168)
	_text(Vector2(size.x - 58, size.y - 222), "mph", 14, UiKit.MUTED)
	_text(Vector2(size.x - 250, size.y - 254), "%d" % int(maxf(FootMotor.height(st, client.plan), 0.0) * FEET), 26, UiKit.PAPER, HORIZONTAL_ALIGNMENT_RIGHT, 168)
	_text(Vector2(size.x - 58, size.y - 254), "ft", 14, UiKit.MUTED)


## A small one, for as long as one has it on.
func _draw_pack(at: Vector2) -> void:
	_face.draw_circle(at, 17.0, Color(0.04, 0.08, 0.09, 0.72))
	var top := PackedVector2Array()
	for k in 13:
		top.append(at + Vector2(0, -1.0) + Vector2.from_angle(-PI + PI * k / 12.0) * Vector2(11.0, 9.5))
	for k in 5: # where its cells meet
		var x := 11.0 - 5.5 * k
		if k in [1, 2, 3]:
			top.append(at + Vector2(x, -3.0))
	_face.draw_colored_polygon(top, UiKit.AMBER)
	for x: float in [-10.5, -4.0, 4.0, 10.5]:
		_face.draw_line(at + Vector2(x, -1.5), at + Vector2(0, 11.0), UiKit.PAPER, 1.2)


## Where shots go. For a grenade it is a ring, for buckshot a wider one. In a car it is
## faint until the weapon is up, and crossed out where the car itself is in the way.
func _draw_cross(mid: Vector2, st: ActorState) -> void:
	var aims := st.held & InputCmd.AIM != 0
	if st.car != 0 and client.blocked:
		for d: Vector2 in [Vector2(1, 1), Vector2(-1, 1)]:
			_face.draw_line(mid - d * 7.0, mid + d * 7.0, Color(0, 0, 0, 0.5), 4.5)
			_face.draw_line(mid - d * 7.0, mid + d * 7.0, UiKit.RED, 2.5)
		return
	if st.car != 0 and st.out < 1.0:
		_face.draw_circle(mid, 2.0, Color(1, 1, 1, 0.7))
		return
	match st.slot:
		WeaponDB.GRENADE, WeaponDB.SHOTGUN:
			var r := 7.0 if st.slot == WeaponDB.GRENADE else 21.0 if aims else 36.0
			_face.draw_arc(mid, r, 0, TAU, 40, Color(0, 0, 0, 0.5), 4.0, true)
			_face.draw_arc(mid, r, 0, TAU, 40, Color(1, 1, 1, 0.9), 2.0, true)
			_face.draw_circle(mid, 1.6, Color(1, 1, 1, 0.9))
			return
		WeaponDB.ROCKET:
			for d: Vector2 in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
				var at := mid + d * 20.0
				for layer in 2:
					var col := Color(0, 0, 0, 0.5) if layer == 0 else Color(1, 1, 1, 0.9)
					_face.draw_polyline(PackedVector2Array([at - Vector2(d.x * 9.0, 0), at, at - Vector2(0, d.y * 9.0)]), col, 4.0 - layer * 2.0)
			_face.draw_circle(mid, 1.8, Color(1, 1, 1, 0.9))
			return
	var gap := 5.0 if aims else 11.0
	for d: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		_face.draw_line(mid + d * gap, mid + d * (gap + 7.0), Color(0, 0, 0, 0.5), 4.0)
		_face.draw_line(mid + d * gap, mid + d * (gap + 7.0), Color(1, 1, 1, 0.9), 2.0)


## Through the scope of a hunting rifle.
func _draw_scope(size: Vector2, mid: Vector2) -> void:
	var r := size.y * 0.44
	var black := Color(0.01, 0.012, 0.014)
	var ring := PackedVector2Array()
	const N := 72
	for half: float in [1.0, -1.0]: # what is round it, one half and the other
		ring.clear()
		for k in N + 1:
			ring.append(mid + Vector2(sin(PI * k / N) * half, -cos(PI * k / N)) * r)
		var x := mid.x + half * size.x
		ring.append_array([Vector2(mid.x, size.y + 9.0), Vector2(x, size.y + 9.0), Vector2(x, -9.0), Vector2(mid.x, -9.0)])
		_face.draw_colored_polygon(ring, black)
	for k in 5:
		_face.draw_arc(mid, r - k * 3.0, 0, TAU, 96, Color(black, 0.5 - k * 0.1), 4.0, true)
	for d: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		_face.draw_line(mid + d * 5.0, mid + d * r, Color(black, 0.9), 1.4, true)
		_face.draw_line(mid + d * r * 0.42, mid + d * r, black, 4.0)


## In a plane: which way the goal lies, how far off it is and how long one takes. Without a
## goal it is the nearest airfield.
func _draw_course(size: Vector2) -> void:
	var g := client.guide
	var at := Vector2(client.state.pos.x, client.state.pos.z)
	var c := client.car
	var to := Vector2.INF
	var col := UiKit.MUTED
	var what := ""
	if g.marked:
		to = Vector2(g.mark.x, g.mark.z)
		col = MapView.MARK.lightened(0.3)
	elif client.bound:
		to = Vector2(client.bound_for.x, client.bound_for.z)
		col = MapView.JOB
	elif c != null and not c.grounded:
		for r: Array in client.plan.runways:
			if r[0] == Fort.NAME:
				continue
			var field := Vector2(r[1], r[2])
			if at.distance_to(field) < at.distance_to(to):
				to = field
				what = r[0]
	if to == Vector2.INF:
		return
	var box := Rect2(size.x - 250, size.y - 324, 230, 40)
	_panel(box)
	var way := to - at
	var yaw := c.yaw if c != null else client.state.yaw
	_arrow(box.position + Vector2(26, 26), Vector2(0, -1).angle_to(way) + yaw, col)
	var says := "%d°" % Guide.degrees(way)
	if what != "":
		_text(box.position + Vector2(50, 26), what, 15, UiKit.PAPER)
		says = miles(way.length())
	else:
		_text(box.position + Vector2(50, 26), miles(way.length()), 18, UiKit.PAPER)
		says += _takes(way.length())
	_text(box.position + Vector2(50, 26), says, 14, UiKit.MUTED, HORIZONTAL_ALIGNMENT_RIGHT, 168)


## On a boat: which way to steer for the next corner of the way over water, how long all of
## it is, and how deep the water is here.
func _draw_waters(size: Vector2) -> void:
	var g := client.guide
	var marks := g.marked and g.to_mark.line.size() > 1
	var way := g.to_mark if marks else g.to_job
	var box := Rect2(size.x - 250, size.y - 296, 230, 40)
	_panel(box)
	var at := client.car.pos
	var deep := maxf(Island.WATER_Y - client.plan.look(at.x, at.z, 1e9, true).x, 0.0) * FEET
	var says := "%d ft deep" % int(deep)
	if way.line.size() > 1:
		_arrow(box.position + Vector2(26, 26), Vector2(0, -1).angle_to(way.line[1] - way.line[0]) + client.car.yaw, MapView.MARK.lightened(0.3) if marks else MapView.JOB)
		_text(box.position + Vector2(50, 26), miles(way.length()), 18, UiKit.PAPER)
		says = _takes(way.length()).trim_prefix("  ")
	else:
		_text(box.position + Vector2(18, 26), "Water", 15, UiKit.MUTED)
	_text(box.position + Vector2(50, 26), says, 14, UiKit.PAPER if way.line.size() < 2 else UiKit.MUTED, HORIZONTAL_ALIGNMENT_RIGHT, 168)


## How long one takes for so many metres, if one is under way.
func _takes(off: float) -> String:
	var speed := Vector2(client.car.vel.x, client.car.vel.z).length() if client.car != null else 0.0
	if speed < 4.0:
		return ""
	var s := off / speed
	return "  %d s" % int(s) if s < 60.0 else "  %d min" % roundi(s / 60.0)


func _arrow(mid: Vector2, round_by: float, col: Color) -> void:
	var to := Vector2(0, -1).rotated(round_by)
	mid -= Vector2(0, 6)
	_face.draw_colored_polygon(PackedVector2Array([mid + to * 14.0, mid - to * 10.0 + to.orthogonal() * 9.0, mid - to * 5.0, mid - to * 10.0 - to.orthogonal() * 9.0]), col)


## While the autopilot is on, and whom the waypoint follows.
func _draw_cruise(size: Vector2) -> void:
	if client.cruise != null:
		var to := client.cruises_to()
		var says := "Autopilot" + (" to %s" % to if to != "" else ", straight on")
		var wide := _font.get_string_size(says, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x + 52.0
		var box := Rect2(size.x * 0.5 - wide * 0.5, size.y - 62.0, wide, 34.0)
		_panel(box)
		var hub := box.position + Vector2(21, 17)
		_face.draw_arc(hub, 8.5, 0, TAU, 24, UiKit.AMBER, 2.2, true)
		for a: float in [PI / 2.0, PI * 1.1, -PI * 0.1]:
			_face.draw_line(hub, hub + Vector2.from_angle(a) * 8.0, UiKit.AMBER, 2.0, true)
		_text(box.position + Vector2(38, 23), says, 16, UiKit.PAPER)
	var g := client.guide
	if g.marked and g.after != 0 and not client.scoped:
		_text(Vector2(size.x - 250, size.y - (332.0 if g.how == Guide.AIR else 304.0)), "To %s" % client.names.get(g.after, "?"), 15, MapView.MARK.lightened(0.45), HORIZONTAL_ALIGNMENT_RIGHT, 230)


## The next bend of the way one is shown, over the small map.
func _draw_bend(size: Vector2) -> void:
	var g := client.guide
	if g.how == Guide.AIR:
		_draw_course(size)
		return
	if g.how == Guide.SEA:
		if client.car != null:
			_draw_waters(size)
		return
	var marks := g.marked and g.to_mark.line.size() > 1
	var way := g.to_mark if marks else g.to_job
	if way.line.size() < 2:
		return
	var at := Vector2(client.state.pos.x, client.state.pos.z)
	var bend := way.next_bend(at)
	var col := MapView.MARK.lightened(0.3) if marks else MapView.JOB
	var box := Rect2(size.x - 250, size.y - 296, 230, 40)
	_panel(box)
	var mid := box.position + Vector2(26, 20)
	var round_by: float = clampf(bend[1], -2.4, 2.4) if not bend.is_empty() else 0.0
	# An arrow that comes from below and goes off that way.
	var to := Vector2(0, -1).rotated(round_by)
	_face.draw_polyline(PackedVector2Array([mid + Vector2(0, 13), mid, mid + to * 9.0]), col, 4.5, true)
	var tip := mid + to * 15.0
	_face.draw_colored_polygon(PackedVector2Array([tip, tip - to * 9.0 + to.orthogonal() * 7.0, tip - to * 9.0 - to.orthogonal() * 7.0]), col)
	var left: float = bend[0] if not bend.is_empty() else way.length(Guide.nearest(way.line, at, 60))
	_text(box.position + Vector2(50, 26), miles(left), 18, UiKit.PAPER)
	_text(box.position + Vector2(50, 26), "" if not bend.is_empty() else "straight on", 14, UiKit.MUTED, HORIZONTAL_ALIGNMENT_RIGHT, 168)


const STARS := 4


func _star(at: Vector2, r: float, lit: bool, on: bool) -> void:
	for layer in 2:
		var points := PackedVector2Array()
		var far := r + (3.0 if layer == 0 else 0.0)
		for k in 10:
			points.append(at + Vector2(0, -far * (1.0 if k % 2 == 0 else 0.46)).rotated(k * TAU / 10.0))
		var col := Color(0.02, 0.04, 0.05, 0.75)
		if layer == 1:
			col = UiKit.PAPER if lit and on else Color(0.75, 0.8, 0.8, 0.28 if lit else 0.12)
		_face.draw_colored_polygon(points, col)


## A distance the way road signs give it.
static func miles(m: float) -> String:
	return "%d ft" % (roundi(m * 0.328084) * 10) if m < 300.0 else "%.1f mi" % (m / 1609.344)


## What there is to do with what one takes somewhere. `off` is how far it still has to go.
func _what_now(off: float) -> String:
	match client.job_kind:
		Protocol.RIDER:
			return "Stop in the circle to let them out" if off < 45.0 else "%s to go, unharmed" % miles(off)
		Protocol.DROPPED:
			return "Pick the cargo up again, %s" % miles(off)
		Protocol.STOWED:
			if not client.with_case():
				var of := client.place_of_case().distance_to(client.state.pos)
				var car: Remote = client.remotes.get(client.job_car)
				return "It is in %s, %s" % [CarDB.trunk(car.model) if car != null else "your car", miles(of)] if of > 12.0 else "Take the case out at the back"
			return "%s to go" % miles(off) if off > 45.0 else "Park here and take the case out" if client.state.car == client.job_car else "Help them carry it in"
	if client.job_mine and off < 45.0 and client.state.car == 0:
		return "Carry the case into the light"
	return "%s to go" % miles(off)


## How long something will still be there: "12 min", and towards the end "1:25".
static func lasts(ticks: float) -> String:
	var s := maxi(ceili(ticks / NetConfig.TICK_RATE), 0)
	return "%d min" % ceili(s / 60.0) if s >= 100 else "%d:%02d" % [s / 60, s % 60]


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
		var mate := client.is_mate(eid)
		var row: Dictionary = client.board.get(eid, {})
		var hunted: bool = row.get("hunted", false)
		if at.distance_to(cam.global_position) < (1500.0 if mate else 400.0 if hunted else 90.0) and not cam.is_position_behind(at):
			var cargo: bool = row.get("cargo", false)
			_text(cam.unproject_position(at + Vector3(0, 2.25, 0)) - Vector2(80, 0), client.names[eid] + ("  ◆" if cargo else ""), 14, Color("ff8d7a") if hunted else UiKit.AMBER if cargo else Color("8fe3ff") if mate else Color("d5efb0"), HORIZONTAL_ALIGNMENT_CENTER, 160)
	var marks: Array = []
	if client.task != null:
		_draw_task_marks(cam)
	elif client.has_job:
		marks.append([client.bound_for, Color("ff7f50"), ""])
	else:
		for eid: int in client.drops:
			var d: Dictionary = client.drops[eid]
			if not d.driven and d.pos.distance_to(client.state.pos) < (2500.0 if d.tide else 260.0):
				var left: float = d.until - client.server_time
				marks.append([client.place_of_drop(eid), Color("ffd36b") if d.tide else MapView.PERSON if d.person else UiKit.AMBER, Money.text(d.pay) + ("  " + lasts(left) if left < 120.0 * NetConfig.TICK_RATE else "")])
	if client.guide.marked:
		marks.append([client.guide.mark, MapView.MARK.lightened(0.25), ""])
	for m: Array in marks:
		var at: Vector3 = m[0] + Vector3(0, 2.4, 0)
		if cam.is_position_behind(at):
			continue
		var p := cam.unproject_position(at)
		if not Rect2(Vector2.ZERO, _face.size).grow(60.0).has_point(p):
			continue
		_face.draw_colored_polygon(PackedVector2Array([p + Vector2(-8, -12), p + Vector2(8, -12), p + Vector2(0, 0)]), m[1])
		_text(p + Vector2(-90, -18), "%s%s" % [m[2] + "  " if m[2] != "" else "", miles(at.distance_to(client.state.pos))], 13, m[1], HORIZONTAL_ALIGNMENT_CENTER, 180)


const MARKS: Array[Color] = [Color("ffb52e"), Color("ffb52e"), Color("ffb52e"), Color("ff7a55"), Color("ffb52e"), Color("ffb52e"), Color("ff5a4a"), Color("8fe3ff"), Color("e08bff")] ## by JobTask's kinds


## Those of what one is at. If the next one is not in the picture, an arrow says which way
## to turn.
func _draw_task_marks(cam: Camera3D) -> void:
	var size := _face.size
	var goal := client.task.goal()
	for m in client.task.marks:
		if m.faint or m.kind == JobTask.AREA:
			continue
		var place := client.place_of(m)
		var up := 0.0 if m.kind == JobTask.HOOP else 4.5 if m.kind == JobTask.GATE else 2.6
		var at := place + Vector3(0, up, 0)
		var col := MARKS[m.kind]
		var p := cam.unproject_position(at)
		var off := at.distance_to(client.state.pos)
		if cam.is_position_behind(at) or not Rect2(Vector2.ZERO, size).grow(-30.0).has_point(p):
			if m == goal and (m.kind in [JobTask.GATE, JobTask.HOOP, JobTask.TARGET] or off < 400.0):
				var seen := cam.global_transform.affine_inverse() * at
				var way := Vector2(seen.x, -seen.y)
				if seen.z > 0.0 and absf(way.x) < absf(seen.z) * 0.1:
					way.x = signf(way.x + 0.001) * absf(seen.z) # right behind one: round it, and not over the top
				way = way.normalized()
				_arrow(size * 0.5 + way * Vector2(size.x * 0.36, size.y * 0.33) + Vector2(0, 6), Vector2(0, -1).angle_to(way), col)
			continue
		if m.kind != JobTask.HOOP:
			_face.draw_colored_polygon(PackedVector2Array([p + Vector2(-8, -12), p + Vector2(8, -12), p + Vector2(0, 0)]), col)
		if m.kind == JobTask.FOE and m.says == "": # one sees well enough how far off they are
			continue
		_text(p + Vector2(-90, -18 if m.kind != JobTask.HOOP else 5), "%s%s" % [m.says + "  " if m.says != "" else "", miles(off)], 13, col, HORIZONTAL_ALIGNMENT_CENTER, 180)


func _draw_words(size: Vector2, _mid: Vector2) -> void:
	var y := 96.0 + StatsBar.room() + (22.0 if client.asks_me() != 0 else 0.0)
	for n: Array in _notes:
		var col: Color = n[1]
		col.a = clampf(n[2], 0.0, 1.0)
		var margin := (size.x - _font.get_string_size(n[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x) * 0.5
		var beside := maxf(334.0 - margin, 0.0) if client.task != null else 0.0 # and not over what there is to do
		_text(Vector2(beside, y), n[0], 20, col, HORIZONTAL_ALIGNMENT_CENTER, size.x)
		y += 27.0
	y = size.y - 98.0 - (50.0 if _line != null and _line.visible else 0.0) - _chat.size() * 20.0
	for c: Array in _chat:
		_text(Vector2(22, y), c[0], 15, Color(UiKit.PAPER, clampf(c[1], 0.0, 1.0)))
		y += 20.0


const _FACE := {"A": Color("5fa83c"), "B": Color("cc4035"), "X": Color("3474c8"), "Y": Color("dba32a")}


## A key as it looks on the keyboard, or a button in its colour, and what it does.
func _draw_hint(at: Vector2, key: String, text: String) -> void:
	var wide := _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
	# The cap of a key is as wide as what is written on it.
	var round_one := Pad.active and _FACE.has(key) # there is a Y on a keyboard too
	var half := maxf(12.5, _font.get_string_size(key, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x * 0.5 + 6.0) if not round_one else 12.5
	var x := at.x - (wide + half * 2.0 + 13.0) * 0.5
	var mid := Vector2(x + half + 0.5, at.y - 6.0)
	if round_one:
		_face.draw_circle(mid, 15.0, Color(0.02, 0.04, 0.05, 0.75))
		_face.draw_circle(mid, 13.0, _FACE[key])
	else:
		_face.draw_rect(Rect2(mid - Vector2(half + 2.5, 15), Vector2(half * 2.0 + 5.0, 30)), Color(0.02, 0.04, 0.05, 0.75))
		_face.draw_rect(Rect2(mid - Vector2(half, 12.5), Vector2(half * 2.0, 25)), Color("d8d2c2"))
	_face.draw_string(_font, mid + Vector2(-half - 2.5, 6), key, HORIZONTAL_ALIGNMENT_CENTER, half * 2.0 + 5.0, 17, Color.WHITE if round_one else UiKit.INK)
	_text(Vector2(x + half * 2.0 + 13.0, at.y), text, 18, UiKit.PAPER)


## Whether there is something to be had with the button for taking things.
func offers_something() -> bool:
	var hint := _hint()
	return not hint.is_empty() and hint[0] == "take"


## The action that would do something here, and what that is.
func _hint() -> Array:
	var st := client.state
	if not st.alive or client.paused or st.busy > 0.0 or st.down > 0.0:
		return []
	var aboard := client.car != null and not client.car.dead and client.my_car != null and client.my_car.last.hp >= 25
	if aboard and client.task != null and client.task.key != "": # before one jumps out
		return ["take", client.task.key]
	var falls := _falling_hint()
	if not falls.is_empty():
		return falls
	if client.works_for > 0.0 or shop_open():
		return []
	if client.task != null and client.task.key != "":
		return ["take", client.task.key]
	var begins := _starting_hint()
	if not begins.is_empty():
		return begins
	var gas := _gas_hint()
	if not gas.is_empty():
		return gas
	if st.car == 0:
		var home := _home_hint()
		if not home.is_empty():
			return home
		if not client.secret and Hideout.before_door(st.pos) and not Hideout.is_open(client.plan):
			var lamps := HideoutView.done(client.offers)
			return ["", "The door has no handle. %d of the %d lamps above it are lit" % [lamps.count(true), lamps.size()]]
	if not client.occupied() and not shop_open() and (st.car == 0 or client.at_wheel()):
		var desk := Desks.near(client.plan, st.pos if client.car == null else client.car.pos, client.car)
		if desk != null:
			return _desk_hint(desk)
	if st.car != 0:
		var rides := _rides_hint()
		if not rides.is_empty():
			return rides
		var afloat := client.on_boat()
		if client.flies() and client.at_wheel():
			return _flying_hint()
		if st.seat == 0 and not afloat and client.car != null and client.car.tipped() and not client.car.dead and not (client.has_jets() and not client.car.grounded):
			return ["steer", "steer left or right to roll it back over"]
		if st.seat == 0 and client.on_a_call() and client.my_car.last.flags & Protocol.V_SIREN == 0:
			return ["horn", "switch on the siren"]
		if st.seat != 0 and client.my_car != null and client.my_car.last.flags & (Protocol.V_DRIVEN | Protocol.V_DEAD) == 0:
			return ["wheel", "move over to the driver's seat" if not afloat else "take the wheel" if not client.flies() else "take the controls"] if not client.aims_in_car() else []
		return _jets_hint()
	if not st.grounded and client.plan.ladder_at(st.pos) >= 0:
		return ["climb", "climb the ladder"]
	var case := _case_hint()
	if not case.is_empty():
		return case
	if not client.carries() and not client.occupied():
		if client.task == null:
			for d: Dictionary in client.drops.values():
				if client.has_job and not client.is_lost(d): # one thing at a time
					continue
				if d.person and d.pos.distance_to(st.pos) < 4.0:
					return ["", "They need a ride and pay %s. Come back in a car" % Money.text(d.pay)]
				if not d.person and not d.trunk and d.pos.distance_to(st.pos) < Runs.REACH:
					return ["take", "take the case, %s" % Money.text(d.pay)]
		var store := shop_near()
		if store >= 0 and not shop_open():
			return ["take", Stores.HINTS[store]]
		if store < 0 and client.plan.store_at(st.pos, 2.0) in Stores.AT_COUNTER:
			var clerk := _clerk_near(st.pos, 8.0)
			if clerk == null:
				var room := client.plan.room_at(st.pos)
				var kind := client.plan.store_at(st.pos, 2.0)
				if room >= 0 and kind != Rooms.POLICE and Stores.by_counter(client.plan, room, st.pos):
					return ["take", "empty the register"]
				return ["", "There is nobody behind the counter"]
			elif not clerk.serves() and kind_sells(clerk):
				return ["", "They are too scared to sell anything"]
	var best: Remote = null
	var least := CarMotor.GET_IN
	for r: Remote in client.remotes.values():
		if r.kind == Protocol.CAR and r.last != null and not r.locked():
			var off := CarMotor.off_from(r.cs, st.pos)
			if off < least:
				least = off
				best = r
	if best == null or best.last.flags & (Protocol.V_DEAD | Protocol.V_SIREN) != 0 or best.vel.length() > 6.0:
		return []
	var free := 15
	for r: Remote in client.remotes.values(): # players keep their seats, all others get out
		if r.in_car() and r.last.car == best.eid:
			free &= ~(1 << r.last.seat)
	var seat := CarMotor.seat_from(best.cs, st.pos, free)
	if seat < 0:
		return []
	if AirDB.is_air(best.model):
		var about: String = CarDB.ABOUT[best.model]
		return ["use", "%s the %s, %s %s" % ["fly" if seat == 0 else "get in", CarDB.NAMES[best.model], "an" if about[0] in "aeiou" else "a", about]]
	if CarDB.is_craft(best.model):
		return ["use", "%s the %s, a %s" % [ABOARD.get(best.model, "drive") if seat == 0 else "get on", CarDB.NAMES[best.model], CarDB.ABOUT[best.model]]]
	if seat != 0:
		return ["use", "%s of the %s" % [SEATS[seat], CarDB.NAMES[best.model]]]
	return ["use", "%s the %s" % ["take" if best.last.flags & Protocol.V_DRIVEN else "drive", CarDB.NAMES[best.model]]]


var _jetted := 0.0 ## seconds that one has used the jets of the Firetail for
var _leapt := 0
var _flipped := 0
var _was := JetDrive.NONE ## what those under it were doing just now

## What the Firetail can do, one thing after the other, until one has done it.
func _jets_hint() -> Array:
	if not client.has_jets() or Hideout.holds(client.car.pos, 1.5):
		_was = JetDrive.NONE
		return []
	var c := client.car
	if c.boosts:
		_jetted += get_process_delta_time()
	if c.trick != _was:
		_leapt += int(c.trick == JetDrive.LEAPS)
		_flipped += int(c.trick > JetDrive.LEAPS)
		_was = c.trick
	if _flipped < 2 and not c.grounded and c.trick <= JetDrive.LEAPS and _leapt > 0:
		return ["leap", "again in the air: flip over, the way you %s" % ("push the stick" if Pad.active else "steer, or with ↑ ↓")]
	if not c.grounded:
		return []
	if _jetted < 1.5:
		return ["jets", "hold for the rocket jets"]
	return ["leap", "jump"] if _leapt < 2 else []


var _had_it := 0.0 ## seconds that one has carried the case one has now

## With a case in one's hand, or at the back of a car with one in it.
func _case_hint() -> Array:
	var st := client.state
	_had_it = _had_it + get_process_delta_time() if st.carries else 0.0
	if client.occupied() or client.task != null:
		return []
	var back := client.trunk_near()
	if back != 0:
		var at := CarDB.trunk(client.remotes[back].model)
		if st.carries:
			return ["take", "put the case in %s" % at]
		var d: Dictionary = client.drops.get(back, {})
		if not d.is_empty() and d.trunk:
			if client.has_job and client.job_car == back and client.job_kind == Protocol.STOWED:
				return ["take", "take the case out of %s" % at]
			if not client.has_job:
				return ["take", "take the case out of %s, %s" % [at, Money.text(d.pay)]]
	return ["take", "put the case down"] if st.carries and _had_it < 5.0 else []


## At the wheel, next to a pump.
func _gas_hint() -> Array:
	if not client.at_wheel() or client.car == null or client.car.dead:
		return []
	if client.fills:
		return ["take", "stop"]
	if client.car.fuel > 0.995:
		return []
	var s := Pumps.near(client.plan, client.car)
	if s == null:
		return []
	if client.car.vel.length() > Pumps.SLOW:
		return ["", "Stop here to %s" % ("fill up" if Fuel.TAKES[client.car.model] != Fuel.CHARGE else "charge it")] if client.car.vel.length() < 9.0 and client.car.fuel < 0.9 else []
	return ["take", "%s, %s a %s" % ["charge" if Fuel.TAKES[client.car.model] == Fuel.CHARGE else "fill up", Fuel.price_text(Pumps.price_at(client.plan, client.car, client.server_time)), Fuel.unit(client.car.model)]]


## Once, when there is not much left, and where to get more.
func _watch_gas() -> void:
	var in_it := client.state.car if client.at_wheel() and client.car != null and not client.car.dead else 0
	var low := in_it != 0 and client.car.fuel <= Fuel.LOW and client.car.fuel > 0.0
	if not low or _low_in == in_it:
		if in_it == 0 or not low and _low_in == in_it:
			_low_in = 0
		return
	_low_in = in_it
	if Fuel.TAKES[client.car.model] == Fuel.CHARGE:
		note("The battery is low. Gas stations charge it too.", Protocol.NOTE_BAD)
		return
	note("Low on gas. %s" % ["Gas stations have a pump on the map.", "Marinas have gas.", "Airfields have gas.", "Airfields have gas."][CarDB.KIND[client.car.model] if client.car.model != CarDB.PELICAN else 1], Protocol.NOTE_BAD)


## At the wheel, next to somebody who wants to be taken somewhere.
func _rides_hint() -> Array:
	if client.has_job or client.occupied() or client.task != null or not client.at_wheel() or client.car == null or client.car.dead:
		return []
	var st := client.state
	for d: Dictionary in client.drops.values():
		if not d.person or absf(d.pos.y - st.pos.y) > 4.0:
			continue
		var off := Vector2(d.pos.x - st.pos.x, d.pos.z - st.pos.z).length()
		if off > Fares.HAILS + 12.0 or client.car.vel.length() > 14.0:
			continue
		if off > Fares.HAILS or client.car.vel.length() > Fares.STANDS:
			return ["", "Stop next to them to pick them up, %s" % Money.text(d.pay)]
		return ["take", "pick them up, %s" % Money.text(d.pay)] if client.free_seats() > 0 else ["", "There is no free seat for them"]
	return []


static func kind_sells(clerk: Remote) -> bool:
	return Outfit.store_of(clerk.look) not in Stores.DESKS


## At a garage, a marina, an airfield, or before the power box of a police station.
func _desk_hint(s: Desks.Spot) -> Array:
	if s.kind == Desks.POWER:
		if client.dark >> Desks.station_of(client.plan, s.room) & 1 == 1:
			return ["", "The power is off"]
		return ["take", "switch off their power"]
	if s.kind == Desks.BAY:
		return ["", "Drive a car in here for new paint or window tint"] if client.car == null else ["take", "paint the %s or tint its windows" % CarDB.NAMES[client.car.model]]
	if client.car != null:
		return ["take", "put the %s away" % CarDB.NAMES[client.car.model]]
	return ["take", ["see your cars", "see your boats", "see your planes and helicopters"][s.keeps]]


## At the sign, the door, the elevator or the bed of a home.
func _home_hint() -> Array:
	var st := client.state
	var w := Homes.at_hand(client.plan, st.pos, client.homes)
	if w == null or not Homes.counts(w, st.carries, client.occupied()):
		return []
	var h := w.home
	match w.what:
		Homes.AT_BED:
			return ["take", "lie down and rest until you are well"] if st.health < ActorState.MAX_HEALTH else []
		Homes.AT_LIFT:
			return ["take", "take the elevator down"] if w.is_ == Homes.GUEST else ["take", "take the elevator down, or %s" % ("buy this apartment" if w.is_ == Homes.FOR_SALE else "see to your home")]
		Homes.AT_STREET:
			match w.is_:
				Homes.GUEST:
					return ["take", "go up to %s's apartment" % client.hosts.get(h.n, "?")]
				Homes.MINE:
					return ["take", "go up to your apartment, or see to it"]
			return ["take", "see the apartment that is for sale here, %s" % Money.text(h.price)]
	if w.is_ == Homes.MINE:
		return ["take", "see to your home: invite others%s, or sell it" % ("" if h.garage.is_empty() else ", your cars")]
	return ["take", "buy this home, %s" % Money.text(h.price)]


## In the ring where something begins.
func _starting_hint() -> Array:
	var st := client.state
	if client.task != null or client.has_job or st.seat != 0 and st.car != 0:
		return []
	for o: JobOffer in client.offers.values():
		if o.anywhere or o.always or Vector2(o.place.x - st.pos.x, o.place.z - st.pos.z).length() > o.reach + 1.0 or absf(o.place.y - st.pos.y) > 8.0:
			continue
		if JobOffer.fits(o.wants, client.car.model if client.car != null else -1):
			return ["take", "start: %s" % o.title]
		return ["", "%s: %s" % [o.title, "come back in %s" % o.needs() if o.wants != JobOffer.ON_FOOT else "get out to begin"]]
	return []


var _glides_for := 0.0 ## seconds that one has ever hung under a parachute, for how to steer it
var _up_for := 0.0 ## and that one has been high up in a plane

## On the way down, or about to jump.
func _falling_hint() -> Array:
	var st := client.state
	var dt := get_process_delta_time()
	if st.open > 0.0:
		_glides_for += dt
		return ["glide", "steer, go faster or slow down"] if _glides_for < 9.0 else []
	if st.car == 0:
		if st.vel.y > -8.0 and not FootMotor.rushes(st) or not FootMotor.may_open(st, client.plan):
			return []
		var high := FootMotor.height(st, client.plan)
		return ["chute", "open the parachute" if high > maxf(-st.vel.y, 8.0) * 2.4 else "open the parachute now!"]
	if not client.flies() or client.car.grounded or client.my_car == null:
		return []
	var up := AirMotor.above(client.car, client.plan)
	if up < 12.0:
		return []
	if client.car.dead or client.my_car.last.hp < 25:
		return ["use", "jump out"]
	if up > 60.0 and _up_for < 7.0:
		_up_for += dt
		return ["use", "jump out with a parachute"]
	return []


const BACKS := 6.0 ## m/s

## Whether there is a building right in front of a plane, as at the gates.
func _blocked(c: CarState) -> bool:
	var fwd := c.forward()
	var nose := c.pos + fwd * CarDB.HALF_LONG[c.model] + Vector3(0, 1.2, 0)
	return client.plan.ray(nose, fwd, 45.0) < 45.0


## How it goes up, for whoever has just sat down in one.
func _flying_hint() -> Array:
	var c := client.car
	if c.dead or not c.grounded or c.fuel <= 0.0:
		return []
	if not AirDB.wings(c.model):
		return ["throttle", "hold to go up"] if c.power >= 0.9 else []
	var speed := c.vel.length()
	if speed < BACKS and c.power < 0.3 and _blocked(c):
		return ["brake", "hold to back up"]
	var needs := AirDB.STALL[c.model - AirDB.FIRST] * 1.08
	if c.power < 0.95 and speed < needs:
		return ["throttle", "hold for full power"]
	return ["pull", "pull the nose up"] if speed > needs * 0.92 else []


## What one does with a boat, if that is not to drive it.
const ABOARD := {CarDB.SPRAT: "ride", CarDB.HALYARD: "sail"}
## What gets one into each of them.
const SEATS: Array[String] = ["", "ride in the front", "ride in the back", "ride in the back"]


func _draw_board(mid: Vector2) -> void:
	var eids: Array = client.board.keys()
	eids.sort_custom(func(a: int, b: int) -> bool: return client.board[a].cash > client.board[b].cash)
	var r := Rect2(mid.x - 230, 130 + StatsBar.room(), 460, 46 + eids.size() * 26)
	_panel(r, Color(0.04, 0.08, 0.09, 0.9))
	_text(r.position + Vector2(18, 30), "On the island", 18, UiKit.AMBER)
	var y := r.position.y + 58.0
	for eid: int in eids:
		var row: Dictionary = client.board[eid]
		_text(Vector2(r.position.x + 18, y), client.names.get(eid, "?") + ("  ◆" if row.cargo else "") + (", most wanted" if row.hunted else ", police" if row.badge else ""), 16, UiKit.PAPER if eid != client.my_eid else Color("c7e86b"))
		_text(Vector2(r.position.x + 200, y), Money.text(row.cash), 16, UiKit.PAPER, HORIZONTAL_ALIGNMENT_RIGHT, 130)
		_text(Vector2(r.position.x + 340, y), "%d ms" % row.ping, 16, UiKit.MUTED, HORIZONTAL_ALIGNMENT_RIGHT, 100)
		y += 26.0
