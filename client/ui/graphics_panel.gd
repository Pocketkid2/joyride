class_name GraphicsPanel
extends PanelContainer
## How it looks and how much that costs. "Quality" sets everything below it at once, and
## each of those can be changed by itself. Both menus have it.

signal done

var alone := true ## a window of its own, and not a page of the menu in the game

var _shown: Array[Callable] = [] ## each brings a control up to date with the settings


func _ready() -> void:
	add_to_group("menu_panel")
	custom_minimum_size = Vector2(860, 0)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 9)
	add_child(v)
	v.add_child(UiKit.label("Graphics", 24, UiKit.AMBER))
	var two := HBoxContainer.new()
	two.add_theme_constant_override("separation", 26)
	v.add_child(two)
	var left := _column(two)
	var right := _column(two)

	var quality := Settings.PRESETS + (["Custom"] as Array[String])
	_pick(left, "Quality", quality, Settings.preset_now, func(k: int) -> void:
		if k < Settings.PRESETS.size():
			Settings.use_preset(k))
	_pick(left, "View distance", Settings.PRESETS, func() -> int: return Settings.view, func(k: int) -> void: Settings.view = k)
	_pick(left, "Detail distance", Settings.PRESETS, func() -> int: return Settings.detail, func(k: int) -> void: Settings.detail = k)
	_pick(left, "Far trees", Settings.PRESETS, func() -> int: return Settings.trees, func(k: int) -> void: Settings.trees = k)
	_pick(left, "Trees", ["Simple", "Realistic"], func() -> int: return int(Settings.real_trees), func(k: int) -> void: Settings.real_trees = k == 1,
			"Realistic ones have pictures of real leaves and bark. Simple ones are easier on an old graphics card.")
	_pick(left, "Vehicles", ["Simple", "Detailed"], func() -> int: return int(Settings.real_cars), func(k: int) -> void: Settings.real_cars = k == 1,
			"Close by, detailed ones have all of what is inside and three times as many corners. Simple ones are easier on an old graphics card.")
	_pick(left, "People", ["Simple", "Detailed"], func() -> int: return int(Settings.real_people), func(k: int) -> void: Settings.real_people = k == 1,
			"Close by, detailed ones have hands, faces and folds with four times as many corners, and sharper pictures. Simple ones are easier on an old graphics card.")
	_pick(left, "Bushes", Settings.PRESETS, func() -> int: return Settings.brush, func(k: int) -> void: Settings.brush = k,
			"How many bushes and tufts of grass grow near you. Gardens keep theirs.")
	_pick(left, "Shadows", ["Off", "Medium", "High"], func() -> int: return Settings.shadows, func(k: int) -> void: Settings.shadows = k)
	_pick(left, "Lights and sky", Settings.PRESETS, func() -> int: return Settings.effects, func(k: int) -> void: Settings.effects = k)
	_pick(right, "Headlights", ["Few", "Some", "Many"], func() -> int: return Settings.headlights, func(k: int) -> void: Settings.headlights = k,
			"How many cars at night light up the walls, trees and people in front of them. The others only light the road.")
	var ways: Array[int] = [0, Settings.FXAA, 1, 2, 3]
	_pick(right, "Antialiasing", ["Off", "FXAA", "MSAA 2x", "MSAA 4x", "MSAA 8x"], func() -> int: return ways.find(Settings.smoothing), func(k: int) -> void: Settings.smoothing = ways[k],
			"Smooth edges. FXAA goes over the finished picture: cheap, a little softer, and it does leaves and wires too. MSAA is sharper, and the more of it, the more it costs.")
	_pick(right, "Ambient occlusion", ["Off", "Low", "Medium", "High"], func() -> int: return Settings.occlusion, func(k: int) -> void: Settings.occlusion = k,
			"Darker corners and edges where things meet. It costs a good graphics card a little and an old one a lot.")
	var percent: Array[String] = []
	for s in Settings.SCALES:
		percent.append("%d %%" % roundi(s * 100.0))
	_pick(right, "Resolution", percent, func() -> int: return Settings.nearest(Settings.SCALES, Settings.scale), func(k: int) -> void: Settings.scale = Settings.SCALES[k],
			"Of the window's own. Less is faster and softer; the menus stay sharp.")
	var limits: Array[String] = []
	for n in Settings.LIMITS:
		limits.append("None" if n == 0 else "%d fps" % n)
	_pick(right, "Frame rate limit", limits, func() -> int: return maxi(Settings.LIMITS.find(Settings.fps_limit), 0), func(k: int) -> void: Settings.fps_limit = Settings.LIMITS[k])
	_switch(right, "V-sync", func() -> bool: return Settings.vsync, func(on: bool) -> void: Settings.vsync = on,
			"Waits for the screen, so that pictures do not tear. Without it the frame rate is not held to the screen's.")
	_switch(right, "Full screen", func() -> bool: return Settings.fullscreen, Settings.show_fullscreen)
	_switch(right, "Stats bar", func() -> bool: return Settings.stats_bar, func(on: bool) -> void: Settings.stats_bar = on,
			"Frame rate, CPU, GPU, memory and network along the top. F3 does the same.")
	right.add_child(UiKit.row("Field of view", UiKit.slider(55.0, 100.0, Settings.fov, func(x: float) -> void: Settings.fov = x), 150))
	if alone:
		v.add_child(UiKit.button("Back", close))


## F3 may switch the stats bar while this is open.
func _process(_delta: float) -> void:
	if is_visible_in_tree():
		_show()


func _column(into: Container) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 7)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	into.add_child(v)
	return v


func _pick(into: Container, title: String, names: Array[String], now: Callable, chosen: Callable, about := "") -> void:
	var pick := OptionButton.new()
	for n in names:
		pick.add_item(n)
	pick.tooltip_text = about
	pick.selected = now.call()
	pick.item_selected.connect(func(k: int) -> void:
		chosen.call(k)
		_changed())
	_shown.append(func() -> void:
		var k: int = now.call()
		if pick.selected != k:
			pick.selected = k)
	into.add_child(UiKit.row(title, pick, 150))


func _switch(into: Container, title: String, now: Callable, chosen: Callable, about := "") -> void:
	var b := UiKit.toggle(title, now.call(), func(on: bool) -> void:
		if on != now.call():
			chosen.call(on)
			_changed())
	b.tooltip_text = about
	_shown.append(func() -> void:
		if b.button_pressed != now.call():
			b.button_pressed = now.call())
	into.add_child(b)


func _changed() -> void:
	Settings.apply(get_tree())
	Settings.save_settings()
	_show()


func _show() -> void:
	for f in _shown:
		f.call()


func open() -> void:
	visible = true
	UiKit.focus_last(self)


func close() -> void:
	Settings.save_settings()
	visible = false
	done.emit()
