class_name SoundPanel
extends PanelContainer
## How loud it is, and which of the recordings one likes best: horns, sirens and
## tyres sound right or wrong to everybody in their own way. Both menus have it.

signal done

const SIZES: Array[int] = [CarDB.WREN, CarDB.HERON, CarDB.TILLER, CarDB.BARROW] ## what one hears of horns and tyres, small to big

var alone := true ## a window of its own, and not a page of the menu in the game


func _ready() -> void:
	add_to_group("menu_panel")
	custom_minimum_size = Vector2(600, 0)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 9)
	add_child(v)
	v.add_child(UiKit.label("Sound", 24, UiKit.AMBER))
	v.add_child(UiKit.row("Volume", UiKit.slider(0.0, 1.0, Settings.volume, func(x: float) -> void:
		Settings.volume = x
		Settings.apply(get_tree()))))
	_choice(v, "Sirens", Sfx.SIREN_NAMES, Settings.siren, func(k: int) -> void: Settings.siren = k, func() -> Array:
		return [[Sfx.SIRENS[0], 1.0], [Sfx.SIRENS[1], 1.0]] if Settings.siren == 0 else [[Sfx.SIRENS[Settings.siren - 1], 1.0]])
	_choice(v, "Tires", Sfx.TYRE_NAMES, Settings.tyres, func(k: int) -> void: Settings.tyres = k, func() -> Array:
		return SIZES.map(func(m: int) -> Array: return [Sfx.tyres_file(m), Sfx.tyres_pitch(m)]))
	_choice(v, "Horns", Sfx.HORN_NAMES, Settings.horn, func(k: int) -> void: Settings.horn = k, func() -> Array:
		return SIZES.map(func(m: int) -> Array: return [Sfx.horn_file(m), Sfx.horn_pitch(m)]))
	_choice(v, "Crashes", Sfx.CRASH_NAMES, Settings.crash, func(k: int) -> void: Settings.crash = k, func() -> Array:
		return (Sfx.BUMPS.slice(0, 3) + Sfx.CRASHES if Settings.crash == 0 else [Sfx.CRASHES[Settings.crash - 1]]).map(func(f: String) -> Array: return [f, 1.0]))
	_choice(v, "Footsteps", Sfx.STEP_NAMES, Settings.steps, func(k: int) -> void: Settings.steps = k, func() -> Array:
		var those := Sfx.steps_of(Sfx.STEPS[Settings.steps])
		return (those + those).map(func(f: String) -> Array: return [f, 1.0]))
	if alone:
		v.add_child(UiKit.button("Back", close))


## `heard` gives what "Listen" plays, see Sfx.try_out.
func _choice(into: Container, title: String, names: Array[String], now: int, chosen: Callable, heard: Callable) -> void:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	var pick := OptionButton.new()
	for n in names:
		pick.add_item(n)
	pick.selected = now
	pick.item_selected.connect(func(k: int) -> void:
		chosen.call(k)
		Settings.save_settings()
		Sfx.try_out(get_tree(), heard.call()))
	var row := UiKit.row(title, pick)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(row)
	var listen := UiKit.button("Listen", func() -> void: Sfx.try_out(get_tree(), heard.call()))
	listen.custom_minimum_size.x = 90.0
	h.add_child(listen)
	into.add_child(h)


func open() -> void:
	visible = true
	UiKit.focus_last(self)


func close() -> void:
	Settings.save_settings()
	visible = false
	done.emit()
