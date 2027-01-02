class_name Fitting
extends PanelContainer
## What one has open in a clothing store and at the hair salon: a row for everything one
## can change, and oneself to look at, as one would be with it. It costs nothing before
## one says so, and whoever leaves without paying looks as they did.

## Everything there is to choose: its name, what it is in Outfit, and which belong together
## because one pays for them together.
const CLOTHES: Array[Array] = [["Top", "above", 0], ["Color", "coat", 0], ["Pants", "below", 1], ["Color", "legs", 1], ["Shoes", "shoes", 2], ["Hat", "hat", 3], ["Color", "hat_tint", 3]]
const HAIR: Array[Array] = [["Haircut", "hair", 0], ["Color", "hair_tint", 1], ["Beard", "beard", 2]]

var client: GameClient
var kind := -1 ## of store, see Rooms
var trial: Outfit

var _worn: Outfit ## what is paid for
var _rows: Array[Array] ## of the table above, the button and the label for the price of each
var _pays: Button
var _colours := [0, 0] ## the last one of a suit and of anything else, for who goes back and forth


func open(what: int, done: Callable) -> void:
	kind = what
	_worn = client.me.outfit
	trial = Outfit.of(Person.PLAYER, client.me.look, client.me.chosen)
	_colours = [trial.coat, 0] if trial.above != Outfit.SUIT else [0, trial.coat]
	for c in get_children():
		remove_child(c)
		c.queue_free()
	custom_minimum_size = Vector2(400, 0)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 7)
	add_child(list)
	list.add_child(UiKit.label(Stores.NAMES[kind], 24, UiKit.AMBER))
	_rows.clear()
	for row in CLOTHES if kind == Rooms.CLOTHES else HAIR:
		if row[1] == "beard" and trial.sex == Outfit.WOMAN:
			continue
		var pick := Pick.new()
		pick.turned.connect(func(by: int) -> void: _turn(row[1], by))
		var costs := UiKit.label("", 15, UiKit.AMBER)
		costs.custom_minimum_size = Vector2(54, 0)
		costs.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		var line := UiKit.row(row[0], pick, 72)
		line.add_child(costs)
		list.add_child(line)
		_rows.append([row, pick, costs])
	_pays = UiKit.button("", func() -> void: client.wear(trial))
	list.add_child(_pays)
	list.add_child(UiKit.button("Done", done))
	list.add_child(UiKit.label("Turn around with %s" % ("the right stick" if Pad.active else "A and D"), 13, UiKit.MUTED))
	visible = true
	_show()


## The server says what is paid for now.
func bought() -> void:
	_worn = Outfit.of(Person.PLAYER, client.me.look, client.wears)
	if _worn.own:
		trial.be(_worn.body())
	_show()


func _turn(what: String, by: int) -> void:
	var all := _all(what)
	var k := 0
	while k < all.size() and all[k][0] != trial.get(what):
		k += 1
	trial.set(what, all[posmod(k + by, all.size())][0])
	if what == "coat":
		_colours[int(trial.above == Outfit.SUIT)] = trial.coat
	elif what == "above":
		trial.coat = _colours[int(trial.above == Outfit.SUIT)]
	elif what == "hat" and trial.hat == Outfit.NO_HAT:
		trial.hat_tint = _worn.hat_tint # of no hat
	client.sfx.flat("click", -12.0)
	_show()


## Everything one can pick for that: what it is in Outfit, its name, and its colour if it
## is one.
func _all(what: String) -> Array[Array]:
	match what:
		"above": # some of it is only for men, and some has another name for women
			if trial.sex == Outfit.MAN:
				return Outfit.TOPS
			var hers: Array[Array] = []
			for t in Outfit.TOPS:
				if t.size() < 4 or t[3] != "":
					hers.append([t[0], t[3] if t.size() > 3 else t[1]])
			return hers
		"below":
			return Outfit.PANTS
		"hat":
			return Outfit.HATS
		"hair":
			return Outfit.CUTS
		"beard":
			return [[false, "No beard"], [true, "Full beard"]]
	var out: Array[Array] = []
	for c: Array in {"coat": trial.tops_in(), "legs": Outfit.PANTS_CLOTH, "shoes": Outfit.SHOES, "hat_tint": Outfit.HAT_CLOTH, "hair_tint": Outfit.HAIR}[what]:
		out.append([out.size(), c[0], c[1]])
	return out


func _show() -> void:
	for r in _rows:
		var what: String = r[0][1]
		var pick: Pick = r[1]
		for one in _all(what):
			if one[0] == trial.get(what):
				pick.text = one[1]
				pick.colour = one[2] if one.size() > 2 and one[2] is Color else Color.TRANSPARENT
		pick.disabled = what == "hat_tint" and trial.hat == Outfit.NO_HAT
		pick.focus_mode = Control.FOCUS_NONE if pick.disabled else Control.FOCUS_ALL
		pick.queue_redraw()
		# What this alone would cost, beside the first of those one pays for together.
		var only := Outfit.of(Person.PLAYER, client.me.look, _worn.pack())
		var first := true
		for q in _rows:
			if q[0][2] == r[0][2]:
				only.set(q[0][1], trial.get(q[0][1]))
				first = first and (q[0][1] == what or _rows.find(q) > _rows.find(r))
		var costs := only.price(_worn, kind)
		(r[2] as Label).text = Money.text(costs) if first and costs > 0 else ""
	var all := trial.price(_worn, kind)
	var new := trial.pack() != _worn.pack() # a hat costs nothing to take off
	_pays.text = "Buy   —   %s" % Money.text(all) if all > 0 else "Keep it like this" if new else "This is what you have on" if kind == Rooms.CLOTHES else "This is how you look now"
	_pays.disabled = not new
	_pays.focus_mode = Control.FOCUS_NONE if _pays.disabled else Control.FOCUS_ALL
	if _pays.disabled and _pays.has_focus():
		UiKit.focus_last(self)
	# Nobody keeps a hat on to have their hair cut.
	var shown := Outfit.of(Person.PLAYER, client.me.look, trial.pack())
	if kind == Rooms.HAIR:
		shown.hat = Outfit.NO_HAT
	client.me.dress(shown.pack())


## A button with an arrow at either end that goes through what there is.
class Pick:
	extends Button
	signal turned(by: int)

	var colour := Color.TRANSPARENT
	var _by_mouse := false


	func _init() -> void:
		custom_minimum_size = Vector2(0, 38)
		clip_text = true
		pressed.connect(func() -> void:
			turned.emit(-1 if _by_mouse and get_local_mouse_position().x < size.x * 0.4 else 1))


	func _gui_input(event: InputEvent) -> void:
		_by_mouse = event is InputEventMouse
		for way: Array in [["ui_left", -1], ["ui_right", 1]]:
			if event.is_action_pressed(way[0], true):
				turned.emit(way[1])
				accept_event()
			elif event.is_action_released(way[0]):
				accept_event()


	func _draw() -> void:
		var mid := size.y * 0.5
		var ink := Color(UiKit.PAPER, 0.25 if disabled else 1.0)
		for s: float in [-1.0, 1.0]:
			var tip := Vector2(size.x * 0.5 + s * (size.x * 0.5 - 11.0), mid)
			draw_colored_polygon(PackedVector2Array([tip, tip + Vector2(-s * 8.0, -6.0), tip + Vector2(-s * 8.0, 6.0)]), ink)
		if colour.a > 0.0:
			draw_rect(Rect2(30.0, mid - 9.0, 18.0, 18.0), UiKit.PAPER if not disabled else UiKit.MUTED)
			draw_rect(Rect2(31.5, mid - 7.5, 15.0, 15.0), colour)
