class_name PauseMenu
extends Control
## The menu in the game: the map, what there is to do, and next to it, page by page,
## everything one can set. The game goes on behind it, as there are others in it.

signal closed

enum { MAP, JOBS, CHARACTER, GRAPHICS, SOUND, CONTROLS, GAME }
const NAMES: Array[String] = ["Map", "Jobs", "Character", "Graphics", "Sound", "Controls", "Game"]
const TOP := 58.0

var client: GameClient
var map: MapPage
var jobs: JobsPage
var page := MAP

var _tabs: Array[Button] = []
var _pages: Array[Control] = []
var _who: Label
var _straight := false ## opened with the key for the map: the way back leads out of the menu


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_to_group("menu_panel")
	visible = false
	var shade := ColorRect.new()
	shade.color = Color(0.02, 0.05, 0.06, 0.78)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	map = MapPage.new()
	map.client = client
	_pages.append(map)
	jobs = JobsPage.new()
	jobs.client = client
	_pages.append(jobs)
	var character := CharacterPanel.new()
	character.alone = false
	character.client = client
	_pages.append(character)
	var graphics := GraphicsPanel.new()
	graphics.alone = false
	_pages.append(graphics)
	var sound := SoundPanel.new()
	sound.alone = false
	_pages.append(sound)
	var controls := ControlsPanel.new()
	controls.alone = false
	_pages.append(controls)
	var game := PanelContainer.new()
	game.custom_minimum_size = Vector2(420, 0)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 9)
	game.add_child(v)
	v.add_child(UiKit.label("Joyride", 24, UiKit.AMBER))
	v.add_child(UiKit.button("Back to the game", close))
	v.add_child(UiKit.button("Leave the game", func() -> void:
		client.leave()
		client.closed.emit("")))
	_pages.append(game)
	for p in _pages:
		var room := Control.new() if p == map else CenterContainer.new()
		room.set_anchors_preset(Control.PRESET_FULL_RECT)
		room.offset_top = TOP
		room.mouse_filter = Control.MOUSE_FILTER_IGNORE
		p.set_anchors_preset(Control.PRESET_FULL_RECT)
		room.add_child(p)
		add_child(room)
	var head := ColorRect.new()
	head.color = Color(0.04, 0.08, 0.09, 0.96)
	head.set_anchors_preset(Control.PRESET_TOP_WIDE)
	head.offset_bottom = TOP
	add_child(head)
	var h := HBoxContainer.new()
	h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 8)
	h.add_theme_constant_override("separation", 6)
	head.add_child(h)
	for k in NAMES.size():
		var b := UiKit.button(NAMES[k], func() -> void: show_page(k, true))
		b.alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.custom_minimum_size.x = 118.0
		h.add_child(b)
		_tabs.append(b)
	_who = UiKit.label("", 16, UiKit.MUTED)
	_who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_who.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	h.add_child(_who)


func _process(_delta: float) -> void:
	if visible:
		_tabs[JOBS].text = NAMES[JOBS] + (" (%d)" % client.asked.size() if not client.asked.is_empty() else "")
		_who.text = "%s   %s " % [client.names.get(client.my_eid, Settings.player_name), Money.text(client.cash)]


## `into_map` for the key that means the map and nothing else.
func open(into_map := false) -> void:
	visible = true
	_straight = into_map
	map.view.look_at_me()
	show_page(MAP)
	if into_map:
		map.enter()


func close() -> void:
	map.leave()
	visible = false
	Settings.save_settings()
	closed.emit()


## One step back.
func back() -> void:
	if map.inside and not _straight:
		map.leave()
	else:
		close()


func show_page(which: int, enter := false) -> void:
	map.leave()
	page = posmod(which, NAMES.size())
	for k in _pages.size():
		_pages[k].visible = k == page
		_tabs[k].add_theme_stylebox_override("normal", UiKit._box(UiKit.TEAL if k == page else Color("1b3034"), 0))
	if page == MAP:
		map.grab_focus.call_deferred()
		if enter:
			_straight = false
			map.enter()
	else:
		_focus_first.call_deferred(_pages[page])


static func _focus_first(panel: Control) -> void:
	for c: Control in panel.find_children("*", "Control", true, false):
		if c.focus_mode == Control.FOCUS_ALL and c.is_visible_in_tree() and not c.has_meta("not_first"):
			c.grab_focus()
			return


## Keys and buttons that mean something here whatever has the focus.
func press(event: InputEvent) -> bool:
	if not visible:
		return false
	if map.press(event):
		return true
	var pad := event as InputEventJoypadButton
	if pad != null and pad.pressed:
		match pad.button_index:
			JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER:
				show_page(page + (1 if pad.button_index == JOY_BUTTON_RIGHT_SHOULDER else -1))
			JOY_BUTTON_B:
				back()
			JOY_BUTTON_START:
				close()
			JOY_BUTTON_BACK:
				if map.inside:
					close()
				else:
					show_page(MAP, true)
			_:
				return false
		return true
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo:
		match key.physical_keycode:
			KEY_ESCAPE:
				back()
			KEY_M:
				if map.inside:
					close()
				else:
					show_page(MAP, true)
			_:
				return false
		return true
	return false
