class_name Pad
extends Node
## The controller: which one is in use, what its sticks say, and how it shakes.
##
## Buttons go by their names on an Xbox controller. Godot puts the buttons of every
## other make in the same places, so what is "A" here is always the lowest one.

signal lost ## the one in use was unplugged, or its battery is empty

const AXIS_FREE := 0.14 ## how far a stick may hang to one side without meaning it
const NAV_FIRST := 0.38 ## seconds until a direction held down in a menu repeats
const NAV_NEXT := 0.11

## What each action is on the keyboard and on the controller, for hints and notes.
const KEYS := {
	"use": ["F", "Y"],
	"take": ["E", "B"],
	"menu": ["Esc", "Menu"],
	"horn": ["H", "LS (press)"],
	"steer": ["A D", "LS"],
	"wheel": ["Space", "A"],
	"climb": ["Space", "A"],
	"throttle": ["W", "RT"],
	"brake": ["S", "LT"],
	"pull": ["↓", "LS ↓"],
	"chute": ["Space", "A"],
	"cruise": ["P", "X"],
	"yes": ["Y", "D-pad ↑"],
	"no": ["N", "D-pad ↓"],
	"glide": ["W A S D", "LS"],
	"jets": ["Shift", "B"],
	"leap": ["Q", "A"],
}

static var device := 0
static var active := false ## the last thing touched was a controller
static var menu := true ## something is open that the controller moves through
static var moves_map := false ## the sticks move the map, and not from button to button
static var _held := {} ## buttons that went down while playing and are still down
static var _shakes_until := 0
static var _shakes := 0.0

var _keys: PadKeys = null
var _nav := ""
var _nav_due := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Input.ignore_joypad_on_unfocused_application = true
	# Godot has no button for "yes" and "back", and does not repeat directions.
	for pair: Array in [["ui_accept", JOY_BUTTON_A], ["ui_cancel", JOY_BUTTON_B]]:
		var press := InputEventJoypadButton.new()
		press.device = -1
		press.button_index = pair[1]
		if not InputMap.action_has_event(pair[0], press):
			InputMap.action_add_event(pair[0], press)
	for action: String in ["ui_up", "ui_down", "ui_left", "ui_right", "ui_select"]:
		for event in InputMap.action_get_events(action):
			if event is InputEventJoypadButton or event is InputEventJoypadMotion:
				InputMap.action_erase_event(action, event)
	Input.joy_connection_changed.connect(func(which: int, there: bool) -> void:
		if not there and which == device and active:
			active = false
			_held.clear()
			show_pointer()
			lost.emit())


# ------------------------------------------------------------ what it says

## A stick, with the slack in the middle and the unreachable corners taken out.
static func stick(left: bool) -> Vector2:
	var raw := Vector2(Input.get_joy_axis(device, JOY_AXIS_LEFT_X if left else JOY_AXIS_RIGHT_X), Input.get_joy_axis(device, JOY_AXIS_LEFT_Y if left else JOY_AXIS_RIGHT_Y))
	return shape(raw)


static func shape(raw: Vector2) -> Vector2:
	var far := raw.length()
	if far <= AXIS_FREE:
		return Vector2.ZERO
	return raw / far * minf((far - AXIS_FREE) / (0.94 - AXIS_FREE), 1.0)


static func trigger(left: bool) -> float:
	var raw := Input.get_joy_axis(device, JOY_AXIS_TRIGGER_LEFT if left else JOY_AXIS_TRIGGER_RIGHT)
	return clampf((raw - 0.06) / 0.9, 0.0, 1.0)


## Whether a button is down that was meant for the game and not for a menu.
static func down(button: JoyButton) -> bool:
	return _held.has(button)


## The word for an action, for whoever has what in their hands.
static func key(action: String) -> String:
	return KEYS[action][1 if active else 0]


# ------------------------------------------------------------ what it feels like

## A weaker shake does not cut a stronger one short.
static func rumble(weak: float, strong: float, seconds: float) -> void:
	var how := weak * 0.5 + strong
	var now := Time.get_ticks_msec()
	if not active or not Settings.rumble or now < _shakes_until and how < _shakes:
		return
	_shakes = how
	_shakes_until = now + int(seconds * 1000.0)
	Input.start_joy_vibration(device, clampf(weak, 0.0, 1.0), clampf(strong, 0.0, 1.0), seconds)


# ------------------------------------------------------------ menus

## The pointer is in the way of whoever does not use it.
static func show_pointer() -> void:
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_HIDDEN if active else Input.MOUSE_MODE_VISIBLE


## A key that somebody else took before it came here.
static func keys_touched() -> void:
	if active:
		active = false
		show_pointer()


func _touch(which: int) -> void:
	device = which
	if not active:
		active = true
		show_pointer()


func _input(event: InputEvent) -> void:
	var button := event as InputEventJoypadButton
	if button != null:
		_touch(button.device)
		if not button.pressed:
			_held.erase(button.button_index)
		elif button.button_index == JOY_BUTTON_A and menu and not is_instance_valid(_keys):
			var line := get_viewport().gui_get_focus_owner() as LineEdit
			if line != null and line.editable:
				type_into(line)
				get_viewport().set_input_as_handled()
		return
	var motion := event as InputEventJoypadMotion
	if motion != null:
		if absf(motion.axis_value) > 0.4:
			_touch(motion.device)
		return
	var mouse := event as InputEventMouseMotion
	if active and (event is InputEventKey or event is InputEventMouseButton or mouse != null and mouse.relative.length() > 3.0):
		active = false
		show_pointer()


func _unhandled_input(event: InputEvent) -> void:
	var button := event as InputEventJoypadButton
	if button != null and button.pressed and not menu:
		_held[button.button_index] = true


## Letters to pick from, for a line of text.
func type_into(line: LineEdit, sends := false) -> void:
	_keys = PadKeys.new()
	_keys.line = line
	_keys.sends = sends
	add_child(_keys)


func _process(delta: float) -> void:
	var to := ""
	if menu and not moves_map:
		var lean := stick(true)
		if absf(lean.x) > absf(lean.y) and absf(lean.x) > 0.5:
			to = "ui_right" if lean.x > 0.0 else "ui_left"
		elif absf(lean.y) > 0.5:
			to = "ui_down" if lean.y > 0.0 else "ui_up"
		for pair: Array in [[JOY_BUTTON_DPAD_UP, "ui_up"], [JOY_BUTTON_DPAD_DOWN, "ui_down"], [JOY_BUTTON_DPAD_LEFT, "ui_left"], [JOY_BUTTON_DPAD_RIGHT, "ui_right"]]:
			if Input.is_joy_button_pressed(device, pair[0]):
				to = pair[1]
	if to != _nav:
		_nav = to
		_nav_due = 0.0
		if to != "":
			_go(to)
			_nav_due = NAV_FIRST
	elif to != "":
		_nav_due -= delta
		if _nav_due <= 0.0:
			_go(to)
			_nav_due = NAV_NEXT


func _go(action: String) -> void:
	if get_viewport().gui_get_focus_owner() == null:
		# Something else took the focus away: begin again at the top of what is open.
		for panel: Control in get_tree().get_nodes_in_group("menu_panel"):
			if panel.is_visible_in_tree():
				UiKit.focus_first(panel)
	for pressed: bool in [true, false]:
		var event := InputEventAction.new()
		event.action = action
		event.pressed = pressed
		Input.parse_input_event(event)
