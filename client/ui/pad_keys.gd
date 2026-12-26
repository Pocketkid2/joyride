class_name PadKeys
extends CanvasLayer
## A keyboard on the screen, for a line of text when all one has is a controller.

const ROWS: Array[String] = ["1234567890", "qwertyuiop", "asdfghjkl-", "zxcvbnm.:'", "!?,_/()&+#"]

var line: LineEdit
var sends := false ## a line that is sent off when done, not one that stays

var _shown: Label
var _letters: Array[Button] = []
var _large := false


func _ready() -> void:
	layer = 100
	var root := Control.new()
	root.theme = UiKit.theme()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(root)
	var shade := ColorRect.new()
	shade.color = Color(0.02, 0.04, 0.05, 0.6)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(shade)
	var centre := CenterContainer.new()
	centre.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(centre)
	var panel := PanelContainer.new()
	centre.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 7)
	panel.add_child(v)
	_shown = UiKit.label("", 22, UiKit.AMBER)
	_shown.custom_minimum_size = Vector2(560, 34)
	_shown.clip_text = true
	v.add_child(_shown)
	var grid := GridContainer.new()
	grid.columns = 10
	v.add_child(grid)
	for row in ROWS:
		for letter in row:
			var b := UiKit.button(letter, func() -> void: _put(letter))
			b.alignment = HORIZONTAL_ALIGNMENT_CENTER
			b.custom_minimum_size = Vector2(52, 42)
			b.action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS
			grid.add_child(b)
			_letters.append(b)
	v.add_child(UiKit.label("A  take it     X  delete     Y  space     LB  capitals     Menu  %s     B  %s" % (["send", "never mind"] if sends else ["done", "done"]), 14, UiKit.MUTED))
	line.caret_column = line.text.length()
	_letters[10].grab_focus.call_deferred()
	_show()


func _put(letter: String) -> void:
	line.insert_text_at_caret(letter.to_upper() if _large else letter)
	if _large and line.text.length() == 1: # a name or a sentence: only the first one
		_capitals(false)
	_show()


func _show() -> void:
	_shown.text = line.text + "_"


func _capitals(yes: bool) -> void:
	_large = yes
	for b in _letters:
		b.text = b.text.to_upper() if yes else b.text.to_lower()


func _input(event: InputEvent) -> void:
	var button := event as InputEventJoypadButton
	var key := event as InputEventKey
	if key != null and key.pressed: # a keyboard is there after all
		_done(false)
		return
	if button == null or button.button_index in [JOY_BUTTON_A, JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT]:
		return
	get_viewport().set_input_as_handled()
	if not button.pressed:
		return
	match button.button_index:
		JOY_BUTTON_X:
			line.delete_char_at_caret()
			_show()
		JOY_BUTTON_Y:
			line.insert_text_at_caret(" ")
			_show()
		JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_LEFT_STICK:
			_capitals(not _large)
		JOY_BUTTON_START:
			_done(sends)
		JOY_BUTTON_B:
			if sends:
				line.text = ""
			_done(sends)


func _done(send: bool) -> void:
	if is_instance_valid(line) and line.is_visible_in_tree():
		if send:
			line.text_submitted.emit(line.text)
		else:
			line.grab_focus.call_deferred()
	queue_free()
