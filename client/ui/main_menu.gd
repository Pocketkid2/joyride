class_name MainMenu
extends CanvasLayer
## The first thing one sees, in front of a slow flight over the island.

signal play(host: bool)
signal join(address: String)

var message := ""
var _name: LineEdit
var _address: LineEdit
var _said: Label
var _beside: Array[Control] = [] ## the pages that open in place of the menu


func _ready() -> void:
	Pad.menu = true
	Pad.show_pointer()
	var root := Control.new()
	root.theme = UiKit.theme()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(root)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(430, 0)
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT, Control.PRESET_MODE_MINSIZE, 60)
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	root.add_child(panel)
	panel.add_to_group("menu_panel")
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 9)
	panel.add_child(v)
	var title := TextureRect.new()
	title.texture = load("res://assets/logo/title.png")
	title.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	title.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT
	title.custom_minimum_size = Vector2(0, 62)
	v.add_child(title)
	v.add_child(UiKit.label("Cargo, tides and other people's cars.", 15, UiKit.MUTED))
	_name = LineEdit.new()
	_name.text = Settings.player_name
	_name.max_length = 20
	v.add_child(UiKit.row("Your name", _name))
	v.add_child(UiKit.button("Play alone", func() -> void:
		_keep()
		play.emit(false)))
	v.add_child(UiKit.button("Host a game for friends", func() -> void:
		_keep()
		play.emit(true)))
	var h := HBoxContainer.new()
	_address = LineEdit.new()
	_address.text = Settings.last_address
	_address.placeholder_text = "address or address:port"
	_address.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(_address)
	var go := func() -> void:
		_keep()
		join.emit(_address.text.strip_edges())
	h.add_child(UiKit.button("Join", go))
	_address.text_submitted.connect(func(_t: String) -> void: go.call())
	v.add_child(h)
	v.add_child(HSeparator.new())
	var beside := CenterContainer.new()
	beside.set_anchors_preset(Control.PRESET_FULL_RECT)
	beside.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(beside)
	var ends := GridContainer.new()
	ends.columns = 2
	for page: Array in [["Your character", CharacterPanel.new()], ["Graphics", GraphicsPanel.new()], ["Sound", SoundPanel.new()], ["Controls", ControlsPanel.new()]]:
		var what: Control = page[1]
		what.visible = false
		beside.add_child(what)
		_beside.append(what)
		var there := UiKit.button(page[0], func() -> void:
			_keep()
			panel.visible = false
			what.call("open"))
		what.connect("done", func() -> void:
			panel.visible = true
			there.grab_focus.call_deferred())
		there.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ends.add_child(there)
	var out := UiKit.button("Quit", func() -> void:
		_keep()
		get_tree().quit())
	out.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ends.add_child(out)
	v.add_child(ends)
	_said = UiKit.label(message, 15, Color("ff9c7a"))
	_said.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_said.custom_minimum_size = Vector2(380, 0)
	v.add_child(_said)
	UiKit.focus_first(v)
	var version := UiKit.label(BuildInfo.text(), 13, UiKit.MUTED)
	version.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 14)
	version.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	version.grow_vertical = Control.GROW_DIRECTION_BEGIN
	root.add_child(version)
	var thanks := UiKit.label("Cars by Daniel Zhabotinsky (CC BY 4.0). People from Microsoft Rocketbox, (c) 2020 Microsoft (MIT). Trees from Poly Haven.", 13, UiKit.MUTED)
	thanks.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 14)
	thanks.grow_vertical = Control.GROW_DIRECTION_BEGIN
	root.add_child(thanks)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		for page in _beside:
			if page.visible:
				page.call("close")


func _keep() -> void:
	Settings.player_name = _name.text.strip_edges() if _name.text.strip_edges() != "" else "Player"
	Settings.last_address = _address.text.strip_edges()
	Settings.save_settings()
