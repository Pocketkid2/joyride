class_name UiKit
extends RefCounted
## Colours and controls the menus and the display in the game share.

const INK := Color("0d1719")
const PAPER := Color("f2ead8")
const MUTED := Color("a3b1ae")
const AMBER := Color("f0a848")
const TEAL := Color("2f7f86")
const RED := Color("e0604c")

static var _theme: Theme


static func theme() -> Theme:
	if _theme != null:
		return _theme
	var t := Theme.new()
	t.default_font_size = 16
	t.set_color("font_color", "Label", PAPER)
	for kind in ["Button", "OptionButton"]:
		t.set_stylebox("normal", kind, _box(Color("1b3034"), 0))
		t.set_stylebox("hover", kind, _box(TEAL, 0))
		t.set_stylebox("pressed", kind, _box(AMBER, 0))
		t.set_stylebox("focus", kind, _box(Color(0, 0, 0, 0), 2))
		t.set_stylebox("disabled", kind, _box(Color("162023"), 0))
		t.set_color("font_color", kind, PAPER)
		t.set_color("font_hover_color", kind, Color.WHITE)
		t.set_color("font_pressed_color", kind, INK)
	t.set_stylebox("normal", "LineEdit", _box(Color("0a1214"), 0))
	t.set_stylebox("focus", "LineEdit", _box(Color("0a1214"), 2))
	t.set_color("font_color", "LineEdit", PAPER)
	t.set_stylebox("panel", "PanelContainer", _box(Color(0.05, 0.09, 0.1, 0.92), 0, 22))
	_theme = t
	return t


static func _box(col: Color, rim: int, pad := 10) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = col
	s.corner_radius_top_left = 7
	s.corner_radius_bottom_right = 7
	s.set_content_margin_all(pad)
	s.content_margin_left = pad + 4
	s.content_margin_right = pad + 4
	if rim > 0:
		s.set_border_width_all(rim)
		s.border_color = AMBER
	return s


static func button(text: String, done: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 42)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.pressed.connect(done)
	return b


## Start at the first button, for whoever has no mouse in their hand.
static func focus_first(panel: Control) -> void:
	var buttons := _buttons(panel)
	if not buttons.is_empty():
		buttons[0].grab_focus.call_deferred()


static func focus_last(panel: Control) -> void:
	var buttons := _buttons(panel)
	if not buttons.is_empty():
		buttons[-1].grab_focus.call_deferred()


## Those one can go to.
static func _buttons(panel: Control) -> Array[Button]:
	var out: Array[Button] = []
	for b: Button in panel.find_children("*", "Button", true, false):
		if b.focus_mode != Control.FOCUS_NONE:
			out.append(b)
	return out


static func label(text: String, size := 16, col := PAPER) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	return l


static func row(title: String, what: Control, wide := 130) -> HBoxContainer:
	var h := HBoxContainer.new()
	var l := label(title, 15, MUTED)
	l.custom_minimum_size = Vector2(wide, 0)
	h.add_child(l)
	what.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(what)
	what.focus_entered.connect(func() -> void: l.add_theme_color_override("font_color", AMBER))
	what.focus_exited.connect(func() -> void: l.add_theme_color_override("font_color", MUTED))
	return h


## A button that says what it is set to.
static func toggle(title: String, now: bool, changed: Callable) -> Button:
	var b := Button.new()
	b.toggle_mode = true
	b.button_pressed = now
	b.custom_minimum_size = Vector2(0, 38)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.text = "%s: %s" % [title, "on" if now else "off"]
	b.add_theme_stylebox_override("pressed", _box(Color("24565b"), 0))
	b.add_theme_color_override("font_pressed_color", PAPER)
	b.toggled.connect(func(on: bool) -> void:
		b.text = "%s: %s" % [title, "on" if on else "off"]
		changed.call(on))
	return b


static func slider(from: float, to: float, now: float, changed: Callable) -> HSlider:
	var s := HSlider.new()
	s.min_value = from
	s.max_value = to
	s.step = (to - from) / 50.0
	s.value = now
	s.custom_minimum_size = Vector2(0, 28)
	s.value_changed.connect(changed)
	return s
