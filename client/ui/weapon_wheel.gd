class_name WeaponWheel
extends Control
## All one has in hand's reach: eight kinds of weapon in a ring, as long as the key for it
## is held down. Mouse or right stick point at a kind, the mouse wheel or the D-pad go
## through what one has of it, and letting go takes it in hand.

const INNER := 104.0
const OUTER := 262.0
const LEANS := 26.0 ## how far the mouse has to go before it points anywhere
const MOST := 90.0

var client: GameClient
var kind := 0
var _of := PackedInt32Array() ## which one of each kind was in hand last
var _lean := Vector2.ZERO
var _since := 0.0


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	for list: Array in WeaponDB.OF_KIND:
		_of.append(list[0])


func open() -> void:
	kind = WeaponDB.kind_of(client.state.slot)
	_of[kind] = client.state.slot
	_lean = Vector2.ZERO
	_since = 0.0
	visible = true


## The mouse went that way.
func point(by: Vector2) -> void:
	_lean = (_lean + by).limit_length(MOST)
	if _lean.length() > LEANS:
		_look(_lean)


## The stick is held that way.
func lean(to: Vector2) -> void:
	if to.length() > 0.5:
		_look(to)


func _look(to: Vector2) -> void:
	var k := kind_at(to)
	if k != kind and visible:
		kind = k
		client.sfx.flat("click", -16.0)


## The kind in that direction: the first is at the top, the others follow clockwise.
static func kind_at(to: Vector2) -> int:
	var n := WeaponDB.KINDS.size()
	return posmod(roundi((to.angle() + PI * 0.5) / TAU * n), n)


## The next one of that kind.
func turn(by: int) -> void:
	var had := WeaponDB.had(client.at_hand(), kind)
	if had.size() > 1:
		_of[kind] = had[posmod(had.find(_one(kind)) + by, had.size())]
		client.sfx.flat("click", -16.0)


## What one would get of a kind: the one last in hand, if one still has it, or -1.
func _one(k: int) -> int:
	var had := WeaponDB.had(client.at_hand(), k)
	return -1 if had.is_empty() else _of[k] if had.has(_of[k]) else had[0]


## What is pointed at.
func choice() -> int:
	return _one(kind)


func _process(delta: float) -> void:
	if visible:
		_since += delta
		queue_redraw()
	elif client != null and client.in_game: # whatever is in hand is what one gets of its kind
		_of[WeaponDB.kind_of(client.state.slot)] = client.state.slot


static func _slice(mid: Vector2, from: float, to: float, inner: float, outer: float) -> PackedVector2Array:
	var p := PackedVector2Array()
	const STEPS := 14
	# The gap between two slices is as wide inside as outside.
	for k in STEPS + 1:
		p.append(mid + Vector2.from_angle(lerpf(from + 3.0 / outer, to - 3.0 / outer, k / float(STEPS))) * outer)
	for k in STEPS + 1:
		p.append(mid + Vector2.from_angle(lerpf(to - 3.0 / inner, from + 3.0 / inner, k / float(STEPS))) * inner)
	return p


func _draw() -> void:
	var font := ThemeDB.fallback_font
	var st := client.state
	var show := smoothstep(0.0, 0.10, _since)
	var scale_ := clampf(size.y / 760.0, 0.6, 1.5) * lerpf(0.92, 1.0, show)
	var mid := size * 0.5
	var n := WeaponDB.KINDS.size()
	var inner := INNER * scale_
	var outer := OUTER * scale_
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.04, 0.05, 0.38 * show))
	for k in n:
		var at := -PI * 0.5 + TAU * k / n
		var has := _one(k)
		var on := k == kind
		var p := _slice(mid, at - PI / n, at + PI / n, inner, outer + (9.0 * scale_ if on else 0.0))
		draw_colored_polygon(p, Color(0.14, 0.24, 0.26, 0.93 * show) if on else Color(0.04, 0.08, 0.09, (0.80 if has >= 0 else 0.55) * show))
		if on:
			p.append(p[0])
			draw_polyline(p, Color(UiKit.AMBER, show), 2.5, true)
		var there := mid + Vector2.from_angle(at) * (inner + outer) * 0.5
		if has < 0:
			_word(font, there, WeaponDB.KINDS[k], 13.0 * scale_, Color(UiKit.MUTED, 0.55 * show))
			continue
		if has == WeaponDB.FISTS:
			_fist(there, scale_, Color(0.80, 0.80, 0.76, show))
		else:
			_icon(there, has, Vector2(122, 66) * scale_, Color(1, 1, 1, show))
		var count := _rounds(st, has)
		if count != "":
			_word(font, there + Vector2(0, 43 * scale_), count, 13.0 * scale_, Color(UiKit.PAPER if _some(st, has) else UiKit.RED, show))
		var all := WeaponDB.had(client.at_hand(), k)
		if all.size() > 1:
			for m in all.size():
				draw_circle(there + Vector2((m - (all.size() - 1) * 0.5) * 10.0, -40.0) * scale_, 3.0 * scale_, Color(UiKit.AMBER if all[m] == has else UiKit.MUTED, show))
	draw_circle(mid, inner - 6.0, Color(0.04, 0.08, 0.09, 0.86 * show))
	var got := choice()
	_word(font, mid + Vector2(0, -14 * scale_), WeaponDB.KINDS[kind].to_upper(), 11.0 * scale_, Color(UiKit.MUTED, show))
	_word(font, mid + Vector2(0, 8 * scale_), WeaponDB.NAMES[got] if got >= 0 else "none", 17.0 * scale_, Color(UiKit.PAPER if got >= 0 else UiKit.MUTED, show))
	if got >= 0 and _rounds(st, got) != "":
		_word(font, mid + Vector2(0, 30 * scale_), _rounds(st, got), 15.0 * scale_, Color(UiKit.AMBER, show))
	if WeaponDB.had(client.at_hand(), kind).size() > 1:
		_word(font, mid + Vector2(0, 56 * scale_), "D-pad ‹ ›" if Pad.active else "mouse wheel", 11.0 * scale_, Color(UiKit.MUTED, show))


func _word(font: Font, at: Vector2, text: String, size_: float, col: Color) -> void:
	draw_string_outline(font, at + Vector2(-100, size_ * 0.35), text, HORIZONTAL_ALIGNMENT_CENTER, 200, int(size_), 4, Color(0.02, 0.04, 0.05, 0.7 * col.a))
	draw_string(font, at + Vector2(-100, size_ * 0.35), text, HORIZONTAL_ALIGNMENT_CENTER, 200, int(size_), col)


static func _some(st: ActorState, weapon: int) -> bool:
	return st.mag[weapon] + st.spare[weapon] > 0


## What is left for it, the way the corner of the screen says it too.
static func _rounds(st: ActorState, weapon: int) -> String:
	if not WeaponDB.eats(weapon):
		return ""
	if WeaponDB.HOW[weapon] == WeaponDB.THROWN:
		return "%d" % (st.mag[weapon] + st.spare[weapon])
	return "%d / %d" % [st.mag[weapon], st.spare[weapon]]


## As large as fits into `room`, but a pistol stays smaller than a rifle.
func _icon(at: Vector2, weapon: int, room: Vector2, col: Color) -> void:
	var m := GunKit.icon(weapon)
	var box := m.get_aabb()
	var s := minf(room.x / box.size.x, room.y / box.size.y)
	s *= clampf(sqrt(maxf(box.size.x, box.size.y) / 0.55), 0.62, 1.0)
	var middle := box.position + box.size * 0.5
	draw_mesh(m, null, Transform2D(Vector2(s, 0), Vector2(0, s), at - Vector2(middle.x, middle.y) * s), col)


## A fist from the front: four fingers and a thumb across them.
func _fist(at: Vector2, s: float, col: Color) -> void:
	var dark := Color(col.darkened(0.45), col.a)
	_round(Rect2(at + Vector2(-19, 6) * s, Vector2(38, 22) * s), 7.0 * s, dark)
	for k in 4:
		_round(Rect2(at + Vector2(-23 + k * 11.8, -19 + absf(k - 1.4) * 1.8) * s, Vector2(10.6, 27) * s), 5.0 * s, col)
	_round(Rect2(at + Vector2(-24, 5) * s, Vector2(32, 11.5) * s), 5.5 * s, Color(col.darkened(0.14), col.a))


func _round(r: Rect2, c: float, col: Color) -> void:
	var p := PackedVector2Array()
	for corner in 4:
		var mid := Vector2(r.end.x - c if corner == 0 or corner == 3 else r.position.x + c, r.end.y - c if corner < 2 else r.position.y + c)
		for k in 6:
			p.append(mid + Vector2.from_angle(PI * 0.5 * corner + PI * 0.1 * k) * c)
	draw_colored_polygon(p, col)
