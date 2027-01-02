class_name ControlsPanel
extends PanelContainer
## What every key and button does, and how the controller is set up. Both menus
## open it.

signal done

var alone := true ## a window of its own, and not a page of the menu in the game

const TABLE: Array[Array] = [
	["Walk; steer", "W A S D", "Left stick"],
	["Look around", "Mouse", "Right stick"],
	["Drive, brake and go back", "W, S", "RT, LT"],
	["Handbrake", "Space", "A or RB"],
	["Boat: throttle, wheel, stop", "W, S; A, D; Space", "RT, LT; left stick; A"],
	["Plane: throttle; rudder; brakes", "W, S; A, D; Space", "RT, LT; LB, RB; A"],
	["Plane: nose up or down, roll", "Arrows or number pad", "Left stick"],
	["Helicopter: up, down; turn; tilt", "W, S; A, D; arrows", "RT, LT; LB, RB; left stick"],
	["Jump out of a plane; parachute", "F; Space", "Y; A"],
	["Parachute: steer; faster, slower", "A, D; W, S", "Left stick"],
	["Tilt the car in the air", "A, D, Shift, Ctrl", "Left stick"],
	["One car only: rocket jets; jump, flip", "Shift; Q, Q in the air", "B; A, A in the air"],
	["Get in and out", "F", "Y"],
	["From another seat to the driver's", "Space", "A"],
	["Horn or siren; look behind", "H; V", "Left stick; right stick (press)"],
	["Headlights", "L", "D-pad right"],
	["Autopilot: to the waypoint, or straight on", "P", "X"],
	["Run", "Shift", "Left stick (press)"],
	["Sneak, and stand up again", "Ctrl", "Right stick (press)"],
	["Jump, climb, up a ladder", "Space", "A"],
	["Aim, shoot", "Right, left button", "LT, RT"],
	["The same at the wheel", "Right (hold), left button", "LB (hold), RB"],
	["Next weapon at the wheel", "Wheel; 1 to 8", "LB (hold), D-pad left, right"],
	["Reload; the same at the wheel", "R", "X; LB (hold), X"],
	["Weapon wheel", "Tab (hold)", "LB (hold)"],
	["Next weapon; the last one; one kind", "Wheel; Tab; 1 to 8", "LB, RB"],
	["Case: take, into the trunk, out; passengers; counters; gas; jobs", "E", "B"],
	["At a home: buy it, go up, invite, rest", "E", "B"],
	["Map, waypoint, taxis; who is here", "M; Z", "View; D-pad up"],
	["Somebody invites you: yes; no", "Y; N", "D-pad up; D-pad down"],
	["Camera; chat", "C; T", "D-pad down; D-pad left"],
	["Stats bar", "F3", "in the menu"],
	["Menu", "Esc", "Menu"],
]


func _ready() -> void:
	add_to_group("menu_panel")
	custom_minimum_size = Vector2(640, 0)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	add_child(v)
	v.add_child(UiKit.label("Controls", 24, UiKit.AMBER))
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 26)
	grid.add_theme_constant_override("v_separation", 1)
	v.add_child(grid)
	for head: String in ["", "Keyboard and mouse", "Controller"]:
		grid.add_child(UiKit.label(head, 13, UiKit.MUTED))
	for row in TABLE:
		grid.add_child(UiKit.label(row[0], 14, UiKit.MUTED))
		grid.add_child(UiKit.label(row[1], 14))
		grid.add_child(UiKit.label(row[2], 14))
	v.add_child(HSeparator.new())
	v.add_child(UiKit.row("Mouse", UiKit.slider(0.2, 3.0, Settings.sensitivity, func(x: float) -> void: Settings.sensitivity = x)))
	v.add_child(UiKit.row("Right stick", UiKit.slider(0.3, 2.5, Settings.stick_speed, func(x: float) -> void: Settings.stick_speed = x)))
	var two := HBoxContainer.new()
	two.add_theme_constant_override("separation", 12)
	two.add_child(UiKit.toggle("Up is down", Settings.invert_look, func(on: bool) -> void: Settings.invert_look = on))
	two.add_child(UiKit.toggle("Aim help", Settings.aim_help, func(on: bool) -> void: Settings.aim_help = on))
	two.add_child(UiKit.toggle("Rumble", Settings.rumble, func(on: bool) -> void:
		Settings.rumble = on
		if on:
			Pad.rumble(0.4, 0.6, 0.25)))
	v.add_child(two)
	if alone:
		v.add_child(UiKit.button("Back", close))


func open() -> void:
	visible = true
	UiKit.focus_last(self)


func close() -> void:
	Settings.save_settings()
	visible = false
	done.emit()
