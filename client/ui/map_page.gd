class_name MapPage
extends Control
## The map as a page of the menu. One goes into it, and then it can be moved about,
## looked at from near and far, and marked: the way to the mark then shows on the
## small map while driving.

signal left ## one is out of the map again

var client: GameClient
var view: MapView
var inside := false

var _face: Control
var _drags := false
var _moved := 0.0 ## how far the pointer went with its button down
var _entered_by := false ## that click only went into the map
var _looked_at := 0 ## the player it showed last
var _cross := true ## the middle is what one points at, and not the pointer
var _taxi: Control ## what is asked about a taxi, while it is


func _ready() -> void:
	clip_contents = true
	focus_mode = Control.FOCUS_ALL
	view = MapView.new()
	view.client = client
	view.turns = false
	view.scale_px = 0.26
	view.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(view)
	_face = Control.new()
	_face.set_anchors_preset(Control.PRESET_FULL_RECT)
	_face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_face.draw.connect(_draw_face)
	add_child(_face)


func enter() -> void:
	if inside:
		return
	inside = true
	Pad.moves_map = true
	_cross = Pad.active or not Rect2(Vector2.ZERO, size).has_point(get_local_mouse_position())
	grab_focus()


func leave() -> void:
	_dismiss()
	if inside:
		inside = false
		Pad.moves_map = false
		_drags = false
		left.emit()


## There is a taxi stop under the pointer: what a ride there costs, or why there is none.
func _ask_taxi(which: int) -> void:
	_dismiss()
	var s := TaxiStops.all(client.plan)[which]
	var why := TaxiStops.bars(client.state, s, client.cash, ServerPlayer.stars(client.heat) > 0, client.task != null, client.has_job)
	_taxi = CenterContainer.new() # all over the map, so that a click next to the buttons is none on the map
	_taxi.mouse_filter = Control.MOUSE_FILTER_STOP
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = 330.0
	_taxi.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	panel.add_child(v)
	v.add_child(UiKit.label(s.name, 22, UiKit.AMBER))
	v.add_child(JobsPage._words("A taxi takes you there right away." if why == "" else why, 15, UiKit.PAPER))
	if why == "":
		v.add_child(UiKit.button("Take a taxi, %s" % Money.text(TaxiStops.price(client.state.pos, s)), func() -> void:
			_dismiss()
			client.ask_taxi(which)
			client.hud.set_paused(false)))
	v.add_child(UiKit.button("Set a waypoint", func() -> void:
		_dismiss()
		client.guide.set_mark(s.at.x, s.at.z)))
	v.add_child(UiKit.button("Back to the map", _dismiss))
	add_child(_taxi)
	_taxi.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	Pad.moves_map = false
	UiKit.focus_first(_taxi)


func _dismiss() -> void:
	if _taxi == null:
		return
	_taxi.queue_free()
	_taxi = null
	if inside:
		Pad.moves_map = true
		grab_focus()


## Marks a place, or takes the mark away if it is there already.
func put_mark(at: Vector2) -> void:
	var g := client.guide
	var who := view.player_at(at)
	if who != 0: # the way to them then goes wherever they go
		if g.after == who:
			g.clear_mark()
		else:
			g.go_after(who, view.at_player(who))
	elif view.stop_at(at) >= 0:
		_ask_taxi(view.stop_at(at))
	elif g.marked and view.to_map(Vector2(g.mark.x, g.mark.z)).distance_to(at) < 16.0:
		g.clear_mark()
	else:
		var w := view.to_world(at)
		g.set_mark(clampf(w.x, -Island.HALF, Island.HALF), clampf(w.y, -Island.HALF, Island.HALF))
	client.sfx.flat("click", -6.0)


func _gui_input(event: InputEvent) -> void:
	var button := event as InputEventMouseButton
	if button != null:
		_cross = false
		match button.button_index:
			MOUSE_BUTTON_LEFT:
				if button.pressed:
					_entered_by = not inside
					enter()
					_drags = true
					_moved = 0.0
				elif _drags:
					_drags = false
					if _moved < 5.0 and not _entered_by:
						put_mark(button.position)
			MOUSE_BUTTON_RIGHT:
				if button.pressed and inside:
					client.guide.clear_mark()
			MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
				if button.pressed:
					enter()
					_cross = false
					view.zoom_at(button.position, pow(1.18, button.factor if button.factor > 0.0 else 1.0) if button.button_index == MOUSE_BUTTON_WHEEL_UP else pow(1.0 / 1.18, button.factor if button.factor > 0.0 else 1.0))
		accept_event()
		return
	var motion := event as InputEventMouseMotion
	if motion != null:
		if motion.relative.length() > 1.0:
			_cross = false
		if _drags:
			_moved += motion.relative.length()
			if _moved >= 5.0:
				view.shift(-motion.relative)
		return
	var pinch := event as InputEventMagnifyGesture
	if pinch != null:
		enter()
		view.zoom_at(pinch.position, pinch.factor)
	var pan := event as InputEventPanGesture
	if pan != null and inside:
		view.zoom_at(pan.position, pow(1.06, -pan.delta.y))
	if not inside and event.is_action_pressed("ui_accept"):
		enter()
		accept_event()


## Looks at the other players, one after the other.
func next_player() -> void:
	var eids: Array = client.board.keys().filter(func(eid: int) -> bool: return eid != client.my_eid)
	if eids.is_empty():
		return
	eids.sort()
	_looked_at = eids[(eids.find(_looked_at) + 1) % eids.size()]
	var at := view.at_player(_looked_at)
	view.middle = Vector2(at.x, at.z)
	_cross = true


## Keys and buttons while one is in the map. The menu asks for what is left.
func press(event: InputEvent) -> bool:
	if not inside:
		return false
	if _taxi != null: # the buttons are what matters, and the way back leads out of there
		if event is InputEventJoypadButton and event.pressed and event.button_index in [JOY_BUTTON_B, JOY_BUTTON_X, JOY_BUTTON_Y] or event is InputEventKey and event.pressed and event.physical_keycode in [KEY_ESCAPE, KEY_X, KEY_C]:
			_dismiss()
			return true
		return false
	var mid := size * 0.5
	var pad := event as InputEventJoypadButton
	if pad != null:
		if not pad.pressed:
			return false
		_cross = true
		match pad.button_index:
			JOY_BUTTON_A:
				put_mark(mid)
			JOY_BUTTON_X:
				client.guide.clear_mark()
			JOY_BUTTON_Y:
				view.look_at_me()
			JOY_BUTTON_LEFT_STICK, JOY_BUTTON_RIGHT_STICK:
				next_player()
			JOY_BUTTON_LEFT_SHOULDER:
				view.zoom_at(mid, 1.0 / 1.5)
			JOY_BUTTON_RIGHT_SHOULDER:
				view.zoom_at(mid, 1.5)
			_:
				return false
		return true
	var key := event as InputEventKey
	if key == null or not key.pressed:
		return false
	match key.physical_keycode:
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
			put_mark(mid if _cross else get_local_mouse_position())
		KEY_DELETE, KEY_BACKSPACE, KEY_X:
			client.guide.clear_mark()
		KEY_C:
			view.look_at_me()
		KEY_TAB:
			next_player()
		KEY_E, KEY_EQUAL, KEY_KP_ADD:
			view.zoom_at(mid, 1.25)
		KEY_Q, KEY_MINUS, KEY_KP_SUBTRACT:
			view.zoom_at(mid, 0.8)
		KEY_W, KEY_A, KEY_S, KEY_D, KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT:
			pass # those are read below, for as long as they are down
		_:
			return false
	return true


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	view.scale_px = maxf(view.scale_px, view.least())
	if inside and _taxi == null:
		var k := func(a: Key, b: Key) -> float: return float(Input.is_physical_key_pressed(a) or Input.is_physical_key_pressed(b))
		var go := Vector2(k.call(KEY_D, KEY_RIGHT) - k.call(KEY_A, KEY_LEFT), k.call(KEY_S, KEY_DOWN) - k.call(KEY_W, KEY_UP))
		var nearer := 0.0
		if Pad.active:
			var stick := Pad.stick(true)
			go += stick * stick.length()
			for pair: Array in [[JOY_BUTTON_DPAD_UP, Vector2.UP], [JOY_BUTTON_DPAD_DOWN, Vector2.DOWN], [JOY_BUTTON_DPAD_LEFT, Vector2.LEFT], [JOY_BUTTON_DPAD_RIGHT, Vector2.RIGHT]]:
				if Input.is_joy_button_pressed(Pad.device, pair[0]):
					go += pair[1] * 0.6
			nearer = Pad.trigger(false) - Pad.trigger(true) - Pad.stick(false).y
		if go != Vector2.ZERO:
			_cross = true
			view.shift(go.limit_length(1.0) * 900.0 * delta)
		if nearer != 0.0:
			_cross = true
			view.zoom_at(size * 0.5, pow(4.0, clampf(nearer, -1.0, 1.0) * delta))
	_face.queue_redraw()


func _draw_face() -> void:
	var font := get_theme_default_font()
	var mid := size * 0.5
	if not inside:
		_face.draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.05, 0.06, 0.35))
		if has_focus():
			_face.draw_rect(Rect2(Vector2.ONE * 2.0, size - Vector2.ONE * 4.0), UiKit.AMBER, false, 3.0)
	elif _cross and _taxi == null:
		for d: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
			_face.draw_line(mid + d * 5.0, mid + d * 19.0, Color(0, 0, 0, 0.7), 5.0)
			_face.draw_line(mid + d * 6.0, mid + d * 18.0, Color.WHITE, 2.0)
	# Whoever one points at is a waypoint as well.
	var who := view.player_at(mid if _cross else get_local_mouse_position()) if inside else 0
	if who != 0:
		var w := view.at_player(who)
		var p := view.to_map(Vector2(w.x, w.z))
		_face.draw_arc(p, 15.0, 0, TAU, 28, MapView.MARK.lightened(0.3), 2.5, true)
		var says := "%s %s" % ["A:" if Pad.active else "Click:", "no longer go after %s" if client.guide.after == who else "go after %s"] % client.names.get(who, "them")
		_face.draw_string_outline(font, p + Vector2(-150, 34), says, HORIZONTAL_ALIGNMENT_CENTER, 300, 14, 5, Color(0.03, 0.06, 0.07, 0.95))
		_face.draw_string(font, p + Vector2(-150, 34), says, HORIZONTAL_ALIGNMENT_CENTER, 300, 14, UiKit.PAPER)
	elif inside and _taxi == null:
		var which := view.stop_at(mid if _cross else get_local_mouse_position())
		if which >= 0:
			var s := TaxiStops.all(client.plan)[which]
			var p := view.to_map(Vector2(s.at.x, s.at.z))
			_face.draw_arc(p, 13.0, 0, TAU, 28, MapView.SIGN_COLOURS[MapView.TAXI], 2.5, true)
			var says := "%s taxi to %s, %s" % ["A:" if Pad.active else "Click:", s.name, Money.text(TaxiStops.price(client.state.pos, s))]
			_face.draw_string_outline(font, p + Vector2(-150, -20), says, HORIZONTAL_ALIGNMENT_CENTER, 300, 14, 5, Color(0.03, 0.06, 0.07, 0.95))
			_face.draw_string(font, p + Vector2(-150, -20), says, HORIZONTAL_ALIGNMENT_CENTER, 300, 14, UiKit.PAPER)
	# What can be done, along the bottom.
	_face.draw_rect(Rect2(0, size.y - 34.0, size.x, 34.0), Color(0.03, 0.06, 0.07, 0.86))
	var words: Array
	var others := client.board.size() > 1
	if not inside:
		words = [["A" if Pad.active else "Enter or click", "look around on the map"], ["LB, RB" if Pad.active else "", "" if not Pad.active else "other pages"]]
	elif Pad.active:
		words = [["LS", "move"], ["RT, LT", "closer, further"], ["A", "waypoint"], ["X", "no waypoint"], ["Y", "where I am"], ["RS (press)" if others else "", "players"], ["B", "back"]]
	else:
		words = [["Drag, WASD", "move"], ["Wheel, Q E", "closer, further"], ["Click", "waypoint"], ["Right click", "no waypoint"], ["C", "where I am"], ["Tab" if others else "", "players"], ["Esc", "back"]]
	var x := 18.0
	for w: Array in words:
		if w[0] == "":
			continue
		_face.draw_string(font, Vector2(x, size.y - 12.0), w[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, UiKit.AMBER)
		x += font.get_string_size(w[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x + 6.0
		_face.draw_string(font, Vector2(x, size.y - 12.0), w[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, UiKit.PAPER)
		x += font.get_string_size(w[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x + 20.0
	var far := ""
	if client.guide.marked and client.guide.to_mark.line.size() > 1:
		far = "%s %s" % [Hud.miles(client.guide.to_mark.length()), ["by road", "in a straight line", "over water"][client.guide.how]]
		_face.draw_string(font, Vector2(size.x - 318.0, size.y - 12.0), far, HORIZONTAL_ALIGNMENT_RIGHT, 300, 14, MapView.MARK.lightened(0.35))
	# And what the signs mean.
	var rows := [[MapView.TAXI, Color.WHITE, "Taxi"], [MapView.GUNS, Color.WHITE, "Gun store"], [MapView.FOOD, Color.WHITE, "Food"], [MapView.GAS, Color.WHITE, "Gas station"], [MapView.SHIRT, Color.WHITE, "Clothing"], [MapView.SCISSORS, Color.WHITE, "Hair salon"], [MapView.HOSPITAL, Color.WHITE, "Hospital"], [MapView.POLICE, Color.WHITE, "Police"], [MapView.GARAGE, Color.WHITE, "Garage"], [MapView.SPRAY, Color.WHITE, "Mod shop"], [MapView.BOATS, Color.WHITE, "Boats"], [MapView.PLANES, Color.WHITE, "Planes"], [MapView.ARMY, Color.WHITE, "Military base"], [MapView.BEACH, Color.WHITE, "Beach"], [MapView.HOME, Color.WHITE, "Home for sale"], [MapView.RACE, Color.WHITE, "Race"], [MapView.CHALLENGE, Color.WHITE, "Skydive"], [MapView.MISSION, Color.WHITE, "Mission"], [MapView.HEIST, Color.WHITE, "Heist"], ["◆", Color("ffd36b"), "Cargo"], ["●", MapView.PERSON, "Passenger"], ["", MapView.PLAYER, "Players"]]
	var y := size.y - 34.0 - rows.size() * 21.0 - 12.0
	_face.draw_rect(Rect2(size.x - 138.0, y - 6.0, 138.0, rows.size() * 21.0 + 12.0), Color(0.03, 0.06, 0.07, 0.72))
	for row: Array in rows:
		y += 21.0
		if row[0] is String and row[0] == "":
			MapView.figure(_face, Vector2(size.x - 119.0, y - 11.0), row[1])
		elif row[0] is int:
			MapView.symbol(_face, row[0], Vector2(size.x - 119.0, y - 11.0))
		else:
			_face.draw_string(font, Vector2(size.x - 128.0, y - 6.0), row[0], HORIZONTAL_ALIGNMENT_CENTER, 18, 14, row[1])
		_face.draw_string(font, Vector2(size.x - 102.0, y - 6.0), row[2], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, UiKit.PAPER)
