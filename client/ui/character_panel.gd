class_name CharacterPanel
extends PanelContainer
## Who one is: man or woman, how one is built, which face, and the color of the skin. It costs
## nothing and both menus have it, as it is not something one goes to a store for. Clothes and hair are.

signal done

## What there is to pick on each of its two pages. All else there is a slider, see Outfit.AXIS.
const PAGES: Array[Array] = [["Body", [["Gender", "sex"], ["Skin color", "tone"]]], ["Face", [["Face", "face"]]]]
const OF_BODY := Outfit.BUILD + 1 ## so many of the sliders are about that
const SEEN: Array[Array] = [[Vector3(0, 1.00, 4.7), Vector3(0, 0.92, 0)], [Vector3(0, 1.66, 1.15), Vector3(0, 1.645, 0)]] ## where one looks from, and what at
const TURNS := 2.6 ## how fast the stick turns them around, in radians a second

var alone := true ## a window of its own, and not a page of the menu in the game
var client: GameClient ## if there is one

var who: Outfit
var _picks := {} ## by what they are for
var _sliders: Array[HSlider] = []
var _pages: Array[Control] = []
var _tabs: Array[Button] = []
var _page := 0
var _near := 0.0 ## how far the camera has gone from the whole body to the face
var _stale := false ## the doll is not yet what one has picked
var _doll: MeshInstance3D
var _cam: Camera3D
var _yaw := 0.0
var _turned := false ## by hand
var _since := 0.0


func _ready() -> void:
	add_to_group("menu_panel")
	custom_minimum_size = Vector2(800, 0)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 22)
	add_child(h)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(v)
	v.add_child(UiKit.label("Your character", 24, UiKit.AMBER))
	var tabs := HBoxContainer.new()
	v.add_child(tabs)
	for k in PAGES.size():
		var tab := UiKit.button(PAGES[k][0], _turn_to.bind(k))
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab.set_meta("not_first", true) # (a controller begins at what there is to pick)
		tabs.add_child(tab)
		_tabs.append(tab)
		var page := VBoxContainer.new()
		page.add_theme_constant_override("separation", 3)
		page.custom_minimum_size = Vector2(0, 388) # both are as high, so that nothing jumps
		v.add_child(page)
		_pages.append(page)
		for row: Array in PAGES[k][1]:
			var pick := Fitting.Pick.new()
			pick.turned.connect(func(by: int) -> void: _turn(row[1], by))
			page.add_child(UiKit.row(row[0], pick, 92))
			_picks[row[1]] = pick
		for axis in (range(OF_BODY) if k == 0 else range(OF_BODY, Outfit.AXES)):
			page.add_child(_slider(axis))
	var two := HBoxContainer.new()
	v.add_child(two)
	for what: Array in [["Surprise me", _surprise], ["Back to average", _average]]:
		var b := UiKit.button(what[0], what[1])
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		two.add_child(b)
	var about := UiKit.label("Clothes are sold in clothing stores. Hair salons do your hair.", 13, UiKit.MUTED)
	about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	about.custom_minimum_size = Vector2(300, 0)
	v.add_child(about)
	if alone:
		v.add_child(UiKit.button("Back", close))
	h.add_child(_stage())
	_turn_to(0)
	visibility_changed.connect(func() -> void:
		if is_visible_in_tree():
			_look())


## One of them with what it goes from and to.
func _slider(axis: int) -> Control:
	var about: Array = Outfit.AXIS[axis]
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	var s := UiKit.slider(1.0, 15.0, 8.0, func(x: float) -> void: _slide(axis, roundi(x)))
	s.step = 1.0
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var ends: Array[Label] = []
	for k in 2:
		var l := UiKit.label(about[1 + k], 12, UiKit.MUTED)
		l.custom_minimum_size = Vector2(58 if k == 0 else 92, 0)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if k == 0 else HORIZONTAL_ALIGNMENT_LEFT
		ends.append(l)
	h.add_child(ends[0])
	h.add_child(s)
	h.add_child(ends[1])
	_sliders.append(s)
	var row := UiKit.row(about[0], h, 92)
	var title := row.get_child(0) as Label
	s.focus_entered.connect(func() -> void: title.add_theme_color_override("font_color", UiKit.AMBER))
	s.focus_exited.connect(func() -> void: title.add_theme_color_override("font_color", UiKit.MUTED))
	return row


func _turn_to(page: int) -> void:
	_page = page
	for k in _pages.size():
		_pages[k].visible = k == page
		_tabs[k].add_theme_color_override("font_color", UiKit.AMBER if k == page else UiKit.PAPER)


## A little room of its own, with one person in it and light from the side.
func _stage() -> Control:
	var frame := SubViewportContainer.new()
	frame.stretch = true
	frame.custom_minimum_size = Vector2(300, 480)
	frame.gui_input.connect(func(event: InputEvent) -> void:
		var drag := event as InputEventMouseMotion
		if drag != null and drag.button_mask & MOUSE_BUTTON_MASK_LEFT:
			_turned = true
			_yaw += drag.relative.x * 0.012)
	var room := SubViewport.new()
	room.own_world_3d = true
	room.transparent_bg = true
	room.msaa_3d = Viewport.MSAA_4X
	frame.add_child(room)
	var air := WorldEnvironment.new()
	air.environment = Environment.new()
	air.environment.background_mode = Environment.BG_COLOR
	air.environment.background_color = Color(0, 0, 0, 0)
	air.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	air.environment.ambient_light_color = Color("c4d2de")
	air.environment.ambient_light_energy = 0.55
	room.add_child(air)
	var sun := DirectionalLight3D.new()
	sun.light_energy = 0.8
	sun.light_color = Color("fff0da")
	room.add_child(sun)
	sun.look_at_from_position(Vector3.ZERO, Vector3(-0.5, -0.6, -0.8))
	# High above the island: the street lights there do not reach it.
	_doll = MeshInstance3D.new()
	_doll.position = Vector3(0, 5000, 0)
	room.add_child(_doll)
	_cam = Camera3D.new()
	_cam.fov = 24.0
	_cam.near = 0.1
	room.add_child(_cam)
	return frame


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_since += delta
	var stick := Pad.stick(false).x if Pad.active else 0.0
	if absf(stick) > 0.15:
		_turned = true
		_yaw += stick * TURNS * delta
	_doll.rotation.y = PI + (_yaw if _turned else sin(_since * 0.7) * 0.6)
	# For a face one goes up close.
	_near = move_toward(_near, float(_page), delta * 2.5)
	var ease_ := smoothstep(0.0, 1.0, _near)
	var tall := _doll.scale.y
	_cam.look_at_from_position(_doll.position + (SEEN[0][0] as Vector3).lerp(SEEN[1][0] * Vector3(1, tall, 1), ease_), _doll.position + (SEEN[0][1] as Vector3).lerp(SEEN[1][1] * tall, ease_))
	_make()


## As one is now.
func _look() -> void:
	var look := client.me.look if client != null else GameClient.own_look()
	who = Outfit.of(Person.PLAYER, look, Outfit.with_body(client.wears if client != null else 0, Settings.body), Settings.shape)
	_show()


func _turn(what: String, by: int) -> void:
	if who.tone == 0: # from now on it is their own
		who.tone = who.tone_now()
	if Settings.shape == 0: # and so is this, or they would be built like somebody else
		Settings.shape = who.shape
	match what:
		"sex":
			who.sex = 1 - who.sex
		"face":
			who.face = posmod(who.face + by, Outfit.SKINS.size())
		"tone":
			who.tone = posmod(who.tone - 1 + by, Outfit.TONES.size()) + 1
	Settings.body = who.body()
	_look()
	_click()


func _slide(axis: int, n: int) -> void:
	if who == null or who.shape >> axis * 4 & 15 == n:
		return
	who.set_much(axis, n)
	Settings.shape = who.shape
	_show()


## Somebody else altogether, but for who one is at all.
func _surprise() -> void:
	who.face = randi() % Outfit.SKINS.size()
	who.tone = 0
	who.tone = who.tone_now()
	Settings.shape = Outfit.any_shape(randi())
	Settings.body = who.body()
	_look()
	_click()


func _average() -> void:
	Settings.shape = Outfit.USUAL
	_look()
	_click()


func _click() -> void:
	if client != null:
		client.sfx.flat("click", -12.0)


func _show() -> void:
	_picks.sex.text = Outfit.SEXES[who.sex]
	_picks.face.text = "%d of %d" % [who.face + 1, Outfit.SKINS.size()]
	var tone := who.tone_now()
	_picks.tone.text = Outfit.TONES[tone - 1][0]
	_picks.tone.colour = Outfit.TONES[tone - 1][1]
	for what: String in _picks:
		_picks[what].queue_redraw()
	for axis in _sliders.size():
		_sliders[axis].set_value_no_signal(maxi(who.shape >> axis * 4 & 15, 1))
	_stale = true
	if _doll.mesh == null: # the first one is there at once
		BodyKit.mesh_of(who)
	_make()


## Puts the doll there as it is to be, as soon as it is made. That happens on the side, so that
## the slider one pulls does not stick.
func _make() -> void:
	if not _stale or not BodyKit.want(who, false):
		return
	_stale = false
	_doll.mesh = BodyKit.mesh_of(who)
	_doll.scale = Vector3.ONE * who.tall()
	Looks.dress(_doll, who)
	_doll.set_instance_shader_parameter("gait", Vector4.ZERO)
	_doll.set_instance_shader_parameter("pose", Vector4.ZERO)
	_doll.set_instance_shader_parameter("more", Vector4(0, 0, 0, 0.3))


func open() -> void:
	visible = true
	_turn_to(0)
	_picks.sex.grab_focus.call_deferred()


func close() -> void:
	Settings.save_settings()
	visible = false
	done.emit()
