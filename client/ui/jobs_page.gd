class_name JobsPage
extends PanelContainer
## The page of the menu with everything there is to do: races, challenges, missions and
## heists, what each of them pays, the best on this server, and who is in one's crew.

const WIDE := Vector2(1010, 560)
const MEDAL: Array[Color] = [Color("4a5659"), Color("c98a52"), Color("cfd8dc"), Color("ffd23f")]

const ORDER: Array[int] = [JobOffer.MISSION, JobOffer.HEIST, JobOffer.RIVALS, JobOffer.RACE, JobOffer.CHALLENGE]

var client: GameClient

var _list: VBoxContainer
var _buttons := {} ## number of an offer -> its button
var _told: VBoxContainer ## about the one that is picked
var _crew: VBoxContainer
var _picked := 0
var _due := false


func _ready() -> void:
	add_to_group("menu_panel")
	custom_minimum_size = WIDE
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 22)
	add_child(h)
	var scroll := _scroll(350)
	_list = scroll.get_child(0)
	h.add_child(scroll)
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 10)
	h.add_child(right)
	_told = VBoxContainer.new()
	_told.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_told.add_theme_constant_override("separation", 6)
	right.add_child(_told)
	right.add_child(HSeparator.new())
	_crew = VBoxContainer.new()
	_crew.add_theme_constant_override("separation", 6)
	right.add_child(_crew)
	visibility_changed.connect(func() -> void:
		if is_visible_in_tree():
			_fill())


static func _scroll(wide: float) -> ScrollContainer:
	var s := ScrollContainer.new()
	s.custom_minimum_size = Vector2(wide, 0)
	s.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	s.follow_focus = true
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 4)
	s.add_child(v)
	return s


## Something is new: another best, a medal, somebody in the crew.
func changed() -> void:
	_due = true


func _process(_delta: float) -> void:
	if _due and is_visible_in_tree():
		_fill()


# ------------------------------------------------------------ the list

func _fill() -> void:
	_due = false
	var had := get_viewport().gui_get_focus_owner()
	var on := had.get_meta("job", 0) as int if had != null and is_ancestor_of(had) else -1
	for c in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	_buttons.clear()
	var at := client.state.pos
	var first := 0
	for g in ORDER:
		var some: Array = client.offers.values().filter(func(o: JobOffer) -> bool: return o.group == g)
		if some.is_empty():
			continue
		_list.add_child(UiKit.label(JobOffer.GROUPS[g], 17, JobMarks.COLOURS[g]))
		first = some[0].id if first == 0 else first
		for o: JobOffer in some:
			var b := UiKit.button(o.title, func() -> void: _pick(o.id, true))
			b.custom_minimum_size.y = 36.0
			b.clip_text = true
			b.set_meta("job", o.id)
			b.focus_entered.connect(func() -> void: _pick(o.id))
			b.mouse_entered.connect(func() -> void:
				if not Pad.active:
					_pick(o.id))
			b.draw.connect(func() -> void: _draw_row(b, o, at))
			_list.add_child(b)
			_buttons[o.id] = b
	if _picked == 0 or not client.offers.has(_picked):
		_picked = client.task.offer if client.task != null else first
	_show()
	_show_crew()
	if on > 0 and _buttons.has(on):
		_buttons[on].grab_focus()
	elif on == 0:
		UiKit.focus_first(_told)


## The medal one has, how many are found, or how far it is.
func _draw_row(b: Button, o: JobOffer, at: Vector3) -> void:
	var font := b.get_theme_font("font")
	var x := b.size.x - 12.0
	if o.unit != JobOffer.NO_SCORE and o.goals.size() == 3:
		_draw_medal(b, Vector2(x - 8.0, b.size.y * 0.5), o.medal)
		x -= 26.0
	var says := ""
	if o.of > 0:
		says = "%d of %d" % [o.done, o.of]
	elif not o.anywhere:
		says = Hud.miles(Vector2(o.place.x - at.x, o.place.z - at.z).length())
	b.draw_string(font, Vector2(x - 90.0, b.size.y * 0.5 + 5.0), says, HORIZONTAL_ALIGNMENT_RIGHT, 84, 13, Color(UiKit.MUTED, 0.9))


static func _draw_medal(on: CanvasItem, at: Vector2, m: int) -> void:
	if m == 0:
		on.draw_arc(at, 6.5, 0, TAU, 20, MEDAL[0], 1.5, true)
		return
	on.draw_circle(at, 7.5, (MEDAL[m] as Color).darkened(0.35))
	on.draw_circle(at, 5.8, MEDAL[m])


# ------------------------------------------------------------ the one that is picked

func _pick(id: int, go := false) -> void:
	if _picked != id:
		_picked = id
		_show()
	if go: # to what can be done about it
		UiKit.focus_first(_told)


func _show() -> void:
	for c in _told.get_children():
		_told.remove_child(c)
		c.queue_free()
	if client.task != null:
		var t := client.task
		_told.add_child(UiKit.label("You are at: %s" % t.title, 20, UiKit.AMBER))
		if t.text != "":
			_told.add_child(_words(t.text, 15, UiKit.PAPER))
		if not t.with.is_empty():
			_told.add_child(_words("With %s." % ", ".join(Array(t.with).map(_name_of)), 15, Color("8fe3ff")))
		if client.can_invite():
			_invites(t.with)
		_act("Give up", func() -> void:
			client.ask_job(Jobs.QUIT))
		_told.add_child(HSeparator.new())
	elif client.has_job:
		var person := client.job_kind in [Protocol.RIDER, Protocol.COMING]
		_told.add_child(UiKit.label("You are at: %s, %s" % ["Passenger" if person else "Cargo", Money.text(client.job_pay)], 20, UiKit.AMBER))
		if client.job_with.is_empty():
			if not _others().is_empty():
				_told.add_child(_words("You can invite any player, at any time. Each of you can drive, and whoever is there when %s paid in full." % ("they arrive is" if person else "it arrives is"), 15, UiKit.PAPER))
		else:
			_told.add_child(_words("With %s. Each of you can drive, and whoever is there when %s paid in full." % [", ".join(Array(client.job_with).map(_name_of)), "they arrive is" if person else "it arrives is"], 15, Color("8fe3ff")))
		_invites(client.job_with)
		_act("Give up", func() -> void:
			client.ask_job(Jobs.QUIT))
		_told.add_child(HSeparator.new())
	var o: JobOffer = client.offers.get(_picked)
	if o == null:
		return
	_told.add_child(UiKit.label(o.title, 22, JobMarks.COLOURS[o.group]))
	_told.add_child(_words(o.about, 15, UiKit.PAPER))
	var facts := PackedStringArray()
	if o.needs() != "":
		facts.append("Needs %s" % o.needs())
	if o.least > 1:
		facts.append("%d to %d players" % [o.least, o.most])
	elif o.group == JobOffer.RIVALS and o.most > 1:
		facts.append("1 to %d players on either side" % o.most)
	elif o.group in [JobOffer.MISSION, JobOffer.HEIST, JobOffer.RIVALS]:
		facts.append("1 to %d players" % o.most if o.most > 1 else "For one player")
	if o.of > 0:
		facts.append("%d of %d done" % [o.done, o.of])
	if not facts.is_empty():
		_told.add_child(_words(". ".join(facts) + ".", 14, UiKit.MUTED))
	if o.pays != "":
		_told.add_child(_words("Pays: %s." % o.pays, 14, Color("a9dba0")))
	if o.unit != JobOffer.NO_SCORE:
		_told.add_child(_scores(o))
	if client.task != null:
		return
	if o.group in [JobOffer.MISSION, JobOffer.HEIST, JobOffer.RIVALS] and o.most > 1 and not _others().is_empty():
		_told.add_child(_words("Once you have started, you can invite any player on this page, at any time. Your crew is invited by itself.", 14, UiKit.MUTED))
	if o.anywhere or not o.always and _is_at(o):
		_act("Start", func() -> void:
			client.ask_job(Jobs.START, o.id)
			client.hud.set_paused(false))
	if not o.anywhere and o.place != Vector3.ZERO:
		var says := "Show me the way" if not o.of > 0 else "Show me the way to the nearest one left"
		_act(says, func() -> void:
			client.guide.set_mark(o.place.x, o.place.z)
			client.hud.set_paused(false))


## A button for everybody who is not in on it yet.
func _invites(but: PackedInt32Array) -> void:
	var flow := _flow(_told)
	for eid in _others():
		if not but.has(eid) and flow.get_child_count() < 15:
			_small(flow, "Invite %s" % _name_of(eid), func() -> void: client.ask_job(Jobs.ASK, eid))
	if flow.get_child_count() == 0:
		flow.queue_free()


func _is_at(o: JobOffer) -> bool:
	var at := client.state.pos
	return Vector2(o.place.x - at.x, o.place.z - at.z).length() < o.reach + 1.0 and absf(o.place.y - at.y) < 8.0


func _act(says: String, does: Callable) -> void:
	var b := UiKit.button(says, does)
	b.set_meta("job", 0)
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	b.custom_minimum_size.x = 230.0
	_told.add_child(b)


static func _words(text: String, size: int, col: Color) -> Label:
	var l := UiKit.label(text, size, col)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


## What the medals take, and the best on this server.
func _scores(o: JobOffer) -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 46)
	if o.goals.size() == 3:
		var v := VBoxContainer.new()
		v.add_child(UiKit.label("Medals", 13, UiKit.MUTED))
		for m: int in [3, 2, 1]:
			var line := HBoxContainer.new()
			var dot := Control.new()
			dot.custom_minimum_size = Vector2(22, 20)
			dot.draw.connect(func() -> void: _draw_medal(dot, Vector2(8, 11), m if o.medal >= m else 0))
			line.add_child(dot)
			line.add_child(UiKit.label("%s  %s" % [JobOffer.MEDALS[m], o.says(o.goals[m - 1]).trim_suffix(".00")], 15, MEDAL[m] if o.medal >= m else UiKit.PAPER))
			v.add_child(line)
		h.add_child(v)
	var v := VBoxContainer.new()
	v.add_child(UiKit.label("Best on this server", 13, UiKit.MUTED))
	for k in o.best.size():
		v.add_child(UiKit.label("%d.  %s   %s" % [k + 1, o.says(o.best[k][1]), o.best[k][0]], 15))
	if o.best.is_empty():
		v.add_child(UiKit.label("Nobody yet", 15))
	h.add_child(v)
	return h


# ------------------------------------------------------------ the crew

func _show_crew() -> void:
	for c in _crew.get_children():
		_crew.remove_child(c)
		c.queue_free()
	var others := _others()
	var mates := others.filter(func(eid: int) -> bool: return client.crew.has(eid))
	_crew.add_child(UiKit.label("Your crew", 17, Color("8fe3ff")))
	if others.is_empty():
		_crew.add_child(_words("Whoever joins this server can be in your crew, up to four of you. %s" % _why_a_crew(), 14, UiKit.MUTED))
		return
	_crew.add_child(_words("You and %s." % ", ".join(mates.map(_name_of)) if not mates.is_empty() else "Nobody but you. %s" % _why_a_crew(), 14, UiKit.PAPER if not mates.is_empty() else UiKit.MUTED))
	for eid: int in client.asked:
		_crew.add_child(_words(client.asks_what(eid) + ".", 15, Color("8fe3ff")))
		var answers := _flow(_crew)
		_small(answers, "Join %s" % _name_of(eid), func() -> void: client.ask_job(Jobs.JOIN, eid))
		_small(answers, "No", func() -> void: client.ask_job(Jobs.REFUSE, eid))
	var flow := _flow(_crew)
	if client.crew.size() < Jobs.CREW and not client.can_invite(): # then they are asked along to that, see above
		for eid: int in others:
			if not mates.has(eid) and not client.asked.has(eid) and flow.get_child_count() < 16:
				_small(flow, "Ask %s" % _name_of(eid), func() -> void: client.ask_job(Jobs.ASK, eid))
	if not mates.is_empty():
		_small(flow, "Leave the crew", func() -> void: client.ask_job(Jobs.PART))


func _others() -> Array:
	return client.names.keys().filter(func(eid: int) -> bool: return eid != client.my_eid)


func _name_of(eid: int) -> String:
	return client.names.get(eid, "?")


## A row of small buttons that goes on in the next line.
static func _flow(into: Container) -> HFlowContainer:
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 8)
	flow.add_theme_constant_override("v_separation", 6)
	into.add_child(flow)
	return flow


## What a crew is good for on this server.
func _why_a_crew() -> String:
	for o: JobOffer in client.offers.values():
		if o.group in [JobOffer.MISSION, JobOffer.HEIST]:
			return "A crew is invited to every mission, heist, cargo and passenger that one of you takes on, and each of you is paid in full."
	return "You see each other's names from far away, and nobody has to look for the others."


static func _small(into: Container, says: String, does: Callable) -> void:
	var b := UiKit.button(says, does)
	b.custom_minimum_size.y = 34.0
	b.set_meta("job", 0)
	into.add_child(b)
