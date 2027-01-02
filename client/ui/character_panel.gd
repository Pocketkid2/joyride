class_name CharacterPanel
extends PanelContainer
## Who one is: man or woman, which face, and the color of the skin. It costs nothing and both
## menus have it, as it is not something one goes to a store for. Clothes and hair are.

signal done

const ROWS: Array[Array] = [["Gender", "sex"], ["Face", "face"], ["Skin color", "tone"]]
const TURNS := 2.6 ## how fast the stick turns them around, in radians a second

var alone := true ## a window of its own, and not a page of the menu in the game
var client: GameClient ## if there is one

var who: Outfit
var _picks: Array[Fitting.Pick] = []
var _doll: MeshInstance3D
var _yaw := 0.0
var _turned := false ## by hand
var _since := 0.0


func _ready() -> void:
	add_to_group("menu_panel")
	custom_minimum_size = Vector2(680, 0)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 22)
	add_child(h)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 9)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(v)
	v.add_child(UiKit.label("Your character", 24, UiKit.AMBER))
	for row in ROWS:
		var pick := Fitting.Pick.new()
		pick.turned.connect(func(by: int) -> void: _turn(row[1], by))
		v.add_child(UiKit.row(row[0], pick, 92))
		_picks.append(pick)
	var about := UiKit.label("Everybody else sees you like this, in every game you join. Clothing stores sell what you wear, and hair salons do your hair.", 13, UiKit.MUTED)
	about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	about.custom_minimum_size = Vector2(300, 0)
	v.add_child(about)
	if alone:
		v.add_child(UiKit.button("Back", close))
	h.add_child(_stage())
	visibility_changed.connect(func() -> void:
		if is_visible_in_tree():
			_look())


## A little room of its own, with one person in it and light from the side.
func _stage() -> Control:
	var frame := SubViewportContainer.new()
	frame.stretch = true
	frame.custom_minimum_size = Vector2(290, 420)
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
	var cam := Camera3D.new()
	cam.fov = 24.0
	room.add_child(cam)
	cam.look_at_from_position(_doll.position + Vector3(0, 1.32, 2.9), _doll.position + Vector3(0, 1.22, 0))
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


## As one is now.
func _look() -> void:
	var look := client.me.look if client != null else GameClient.own_look()
	who = Outfit.of(Person.PLAYER, look, Outfit.with_body(client.wears if client != null else 0, Settings.body))
	_show()


func _turn(what: String, by: int) -> void:
	if who.tone == 0: # from now on it is their own
		who.tone = who.tone_now()
	match what:
		"sex":
			who.sex = 1 - who.sex
		"face":
			who.face = posmod(who.face + by, Outfit.SKINS.size())
		"tone":
			who.tone = posmod(who.tone - 1 + by, Outfit.TONES.size()) + 1
	Settings.body = who.body()
	_look()
	if client != null:
		client.sfx.flat("click", -12.0)


func _show() -> void:
	_picks[0].text = Outfit.SEXES[who.sex]
	_picks[1].text = "%d of %d" % [who.face + 1, Outfit.SKINS.size()]
	var tone := who.tone_now()
	_picks[2].text = Outfit.TONES[tone - 1][0]
	_picks[2].colour = Outfit.TONES[tone - 1][1]
	for pick in _picks:
		pick.queue_redraw()
	_doll.mesh = BodyKit.mesh_of(who)
	_doll.scale = Vector3.ONE * (0.94 if who.sex == Outfit.WOMAN else 1.0)
	Looks.dress(_doll, who)
	_doll.set_instance_shader_parameter("gait", Vector4.ZERO)
	_doll.set_instance_shader_parameter("pose", Vector4.ZERO)
	_doll.set_instance_shader_parameter("more", Vector4(0, 0, 0, 0.3))


func open() -> void:
	visible = true
	_picks[0].grab_focus.call_deferred()


func close() -> void:
	Settings.save_settings()
	visible = false
	done.emit()
