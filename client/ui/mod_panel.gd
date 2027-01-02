class_name ModPanel
extends PanelContainer
## What one has open in a mod shop: the colors on their wall, three sliders to mix one's own, and
## how dark the windows are. The car shows all of it at once, and nothing costs anything before one
## says so. Whoever leaves without paying drives off as they came.

const SWATCH := Vector2(44, 34)

var client: GameClient
var car: Remote

var _paint := 0
var _tint := 0
var _swatches: Array[Swatch] = []
var _mix: Array[HSlider] = [] ## hue, strength and brightness
var _name: Label
var _costs: Label
var _dark: Fitting.Pick
var _dark_costs: Label
var _pays: Button
var _sets := false ## the sliders are only put where the color is


func open(p_car: Remote, done: Callable) -> void:
	car = p_car
	_paint = car.paint
	_tint = car.tint
	for c in get_children():
		remove_child(c)
		c.queue_free()
	_swatches.clear()
	_mix.clear()
	custom_minimum_size = Vector2(420, 0)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 7)
	add_child(list)
	list.add_child(UiKit.label(Stores.NAMES[Rooms.MODS], 24, UiKit.AMBER))
	var line := HBoxContainer.new()
	_name = UiKit.label("", 16)
	_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(_name)
	_costs = UiKit.label("", 15, UiKit.AMBER)
	line.add_child(_costs)
	list.add_child(line)
	var wall := GridContainer.new()
	wall.columns = 8
	wall.add_theme_constant_override("h_separation", 6)
	wall.add_theme_constant_override("v_separation", 6)
	for c in Mods.COLORS:
		var s := Swatch.new()
		s.colour = c[1]
		s.tooltip_text = c[0]
		s.pressed.connect(func() -> void: _take(Mods.mixed(c[1])))
		wall.add_child(s)
		_swatches.append(s)
	list.add_child(wall)
	for what: String in ["Hue", "Strength", "Brightness"]:
		var s := UiKit.slider(0.0, 1.0, 0.0, func(_x: float) -> void: _mixes())
		s.step = 1.0 / 72.0 if what == "Hue" else 1.0 / 32.0
		_mix.append(s)
		list.add_child(UiKit.row(what, s, 90))
	_dark = Fitting.Pick.new()
	_dark.turned.connect(_darker)
	_dark_costs = UiKit.label("", 15, UiKit.AMBER)
	_dark_costs.custom_minimum_size = Vector2(54, 0)
	_dark_costs.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var tint := UiKit.row("Windows", _dark, 90)
	tint.add_child(_dark_costs)
	list.add_child(tint)
	_pays = UiKit.button("", func() -> void: client.mod(_paint, _tint))
	list.add_child(_pays)
	list.add_child(UiKit.button("Done", done))
	list.add_child(UiKit.label("Walk around it with %s" % ("the right stick" if Pad.active else "A and D, or hold the mouse button"), 13, UiKit.MUTED))
	visible = true
	_to_sliders()
	_show()


## The server says what is paid for now.
func bought() -> void:
	_show()


## As it was when one came in.
func give_back() -> void:
	if car != null and not car.being_painted():
		car.try_on(car.paint, car.tint)


func _take(paint: int) -> void:
	_paint = paint
	client.sfx.flat("click", -12.0)
	_to_sliders()
	_show()


func _darker(by: int) -> void:
	_tint = posmod(_tint + by, Mods.TINTS.size())
	client.sfx.flat("click", -12.0)
	_show()


func _mixes() -> void:
	if _sets:
		return
	_paint = Mods.mixed(Color.from_hsv(_mix[0].value, _mix[1].value, _mix[2].value))
	_show()


func _to_sliders() -> void:
	_sets = true
	var c := CarDB.coat(car.model, _paint)
	for k in 3:
		_mix[k].value = [c.h, c.s, c.v][k]
	_sets = false


func _show() -> void:
	var c := CarDB.coat(car.model, _paint)
	var on := false
	for k in _swatches.size():
		var it := Mods.mixed(_swatches[k].colour) == _paint
		on = on or it
		_swatches[k].chosen = it
		_swatches[k].queue_redraw()
	var new := c != CarDB.coat(car.model, car.paint)
	_name.text = "Paint: %s" % (Mods.named(c) if on else "as it is now" if not new else "your own %s" % Mods.named(c).to_lower())
	_costs.text = Money.text(Mods.PAINT_COSTS) if new else ""
	_dark.text = Mods.TINTS[_tint][0]
	_dark_costs.text = Money.text(Mods.TINTS[_tint][2]) if _tint != car.tint else ""
	var all := Mods.price(car.model, car.paint, car.tint, _paint, _tint)
	_pays.text = "Buy   —   %s" % Money.text(all) if all > 0 else "This is how it looks now"
	_pays.disabled = all == 0
	_pays.focus_mode = Control.FOCUS_NONE if _pays.disabled else Control.FOCUS_ALL
	if _pays.disabled and _pays.has_focus():
		UiKit.focus_last(self)
	if not car.being_painted():
		car.try_on(_paint, _tint)


## One of the colors on the wall.
class Swatch:
	extends Button

	var colour := Color.WHITE
	var chosen := false


	func _init() -> void:
		custom_minimum_size = SWATCH


	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		draw_rect(r, UiKit.AMBER if has_focus() or is_hovered() else UiKit.PAPER if chosen else UiKit.INK)
		draw_rect(r.grow(-3.0), UiKit.INK)
		draw_rect(r.grow(-4.0), colour)
		if chosen:
			var ink := Color.BLACK if colour.get_luminance() > 0.35 else Color.WHITE
			var m := size * 0.5
			draw_polyline(PackedVector2Array([m + Vector2(-7, 0), m + Vector2(-2, 5), m + Vector2(8, -6)]), ink, 2.5, true)
