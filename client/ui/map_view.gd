class_name MapView
extends Control
## A window on the map, with everything that matters marked: the small one turns with
## the player, the large one in the menu keeps north up and can be moved and zoomed.

const MOST := 1.6 ## dots a metre
const MARK := Color("b06cff")
const JOB := Color("ff8a52")

var client: GameClient
var turns := true
var scale_px := 0.6 ## dots a metre
var middle := Vector2.ZERO ## of the large one, in the world
var _near: Array[Array] = [] ## the doors to draw: place, sign, from which scale on
var _near_at := Vector2.INF


func _init() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	if not visible or client == null or not client.in_game:
		return
	if turns: # further ahead the faster one goes
		var speed := client.car.vel.length() if client.car != null else 0.0
		scale_px = lerpf(scale_px, lerpf(0.62, 0.26, clampf(speed / 38.0, 0.0, 1.0)), 1.0 - exp(-1.5 * delta))
	queue_redraw()


## Moves the large one by so many dots of the screen.
func shift(by: Vector2) -> void:
	middle += by / scale_px
	_hold()


## Nearer or further, with the place under `about` staying where it is.
func zoom_at(about: Vector2, times: float) -> void:
	var was := to_world(about)
	scale_px = clampf(scale_px * times, least(), MOST)
	middle += was - to_world(about)
	_hold()


## The whole island.
func least() -> float:
	return minf(size.x, size.y) / (Island.HALF * 2.0)


func to_world(p: Vector2) -> Vector2:
	return middle + (p - size * 0.5) / scale_px


func to_map(w: Vector2) -> Vector2:
	return (w - middle) * scale_px + size * 0.5


func look_at_me() -> void:
	middle = Vector2(client.state.pos.x, client.state.pos.z)
	_hold()


func _hold() -> void:
	middle = middle.clamp(Vector2.ONE * -Island.HALF, Vector2.ONE * Island.HALF)


func _draw() -> void:
	if client == null or not client.in_game:
		return
	var at := client.state.pos if turns else Vector3(middle.x, 0, middle.y)
	var angle := client.look_yaw() if turns else 0.0
	var mid := size * 0.5
	var paper := WorldView.map_picture()
	var tone := Color(0.7, 0.74, 0.74)
	draw_rect(Rect2(Vector2.ZERO, size), WorldView.map_sea * tone)
	var here := Vector2(at.x, at.z)
	var placed := Transform2D(angle, Vector2.ONE * scale_px, 0.0, mid) * Transform2D(0.0, -here)
	draw_set_transform_matrix(placed)
	draw_texture_rect(paper, Rect2(-Island.HALF, -Island.HALF, Island.HALF * 2.0, Island.HALF * 2.0), false, tone)
	var reach := (size.length() if turns else maxf(size.x, size.y)) * 0.5 / scale_px + RoadMap.SQUARE * 0.6
	var roads := RoadMap.shapes()
	if scale_px < 0.16:
		draw_mesh(RoadMap.main(), null, Transform2D.IDENTITY, Color(1, 1, 1, 0.9 * smoothstep(0.16, 0.11, scale_px)))
	if scale_px > 0.1:
		var from := ((here - Vector2.ONE * reach) / RoadMap.SQUARE).floor()
		var to := ((here + Vector2.ONE * reach) / RoadMap.SQUARE).floor()
		for j in range(int(from.y), int(to.y) + 1):
			for i in range(int(from.x), int(to.x) + 1):
				if roads.has(Vector2i(i, j)):
					draw_mesh(roads[Vector2i(i, j)], null, Transform2D.IDENTITY, Color(1, 1, 1, smoothstep(0.1, 0.16, scale_px)))
	for pair: Array in [[client.guide.to_job, JOB], [client.guide.to_mark, MARK]]:
		var line: PackedVector2Array = pair[0].line
		if line.size() > 1:
			draw_polyline(line, (pair[1] as Color).darkened(0.6), maxf(9.0, 7.0 / scale_px))
			draw_polyline(line, pair[1], maxf(7.0, 4.5 / scale_px))
	draw_set_transform_matrix(Transform2D.IDENTITY)
	var spot := func(w: Vector3, hold := false) -> Vector2:
		var p := (Vector2(w.x - at.x, w.z - at.z) * scale_px).rotated(angle) + mid
		if hold:
			var m := 11.0
			var d := p - mid
			var k := maxf(absf(d.x) / (mid.x - m), absf(d.y) / (mid.y - m))
			if k > 1.0:
				p = mid + d / k
		return p
	var inside := func(p: Vector2) -> bool: return p.x > 6.0 and p.y > 6.0 and p.x < size.x - 6.0 and p.y < size.y - 6.0
	var font := get_theme_default_font()
	for q: Array in _doors(here):
		var p: Vector2 = spot.call(q[0])
		if inside.call(p) and (turns or scale_px > q[2]):
			draw_circle(p, 8.5, Color(0.06, 0.1, 0.11, 0.85))
			symbol(self, q[1], p)
	if not turns:
		for n: Array in client.plan.names:
			var p: Vector2 = spot.call(Vector3(n[1], 0, n[2]))
			var town: bool = n[4]
			if inside.call(p) and (town or scale_px > 0.1):
				if n[0] in _airfields(): # below its sign
					p.y += 17.0
				draw_string_outline(font, p + Vector2(-90, 5), n[0], HORIZONTAL_ALIGNMENT_CENTER, 180, 15 if town else 12, 5, Color(0.03, 0.06, 0.07, 0.8))
				draw_string(font, p + Vector2(-90, 5), n[0], HORIZONTAL_ALIGNMENT_CENTER, 180, 15 if town else 12, Color("f7f0dd") if town else Color("d5d9d2"))
	for d: Dictionary in client.drops.values():
		var p: Vector2 = spot.call(d.pos, d.tide)
		if inside.call(p):
			_diamond(p, 7.0 if d.tide else 5.0, Color("ffd36b") if d.tide else Color("f0a848"))
			if not turns and scale_px > 0.12:
				draw_string(font, p + Vector2(9, 4), Money.text(d.pay), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("f7dca8"))
	for r: Remote in client.remotes.values():
		if r.kind == Protocol.CAR and r.last != null and r.last.flags & Protocol.V_SIREN or r.kind == Protocol.PERSON and r.role == Person.OFFICER and r.alive():
			var p: Vector2 = spot.call(r.pos)
			if inside.call(p):
				draw_circle(p, 4.0, Color("ff4136") if Time.get_ticks_msec() / 260 % 2 == 0 else Color("3f7bff"))
	for eid: int in client.board:
		if eid == client.my_eid:
			continue
		var row: Dictionary = client.board[eid]
		var w: Vector3 = client.remotes[eid].pos if client.remotes.has(eid) and not client.remotes[eid].in_car() else row.at
		var p: Vector2 = spot.call(w, row.cargo)
		if inside.call(p):
			draw_circle(p, 5.0, Color("10181a"))
			draw_circle(p, 3.8, Color("ffd36b") if row.cargo else Color("c7e86b"))
			if not turns:
				draw_string(font, p + Vector2(8, 4), client.names.get(eid, "?"), HORIZONTAL_ALIGNMENT_LEFT, -1, 12)
	if client.has_job:
		var p: Vector2 = spot.call(client.job_goal, true)
		var wave := fmod(Time.get_ticks_msec() / 900.0, 1.0)
		draw_circle(p, 5.0, Color("ff7f50"))
		draw_arc(p, 6.0 + wave * 9.0, 0, TAU, 20, Color(1.0, 0.5, 0.31, 1.0 - wave), 2.0, true)
	if client.guide.marked:
		_pin(spot.call(client.guide.mark, true))
	var me: Vector2 = spot.call(client.state.pos, not turns)
	var dir := Vector2(0, -1).rotated(angle - client.state.yaw)
	var side := dir.orthogonal()
	draw_colored_polygon(PackedVector2Array([me + dir * 13.0, me - dir * 9.0 + side * 9.5, me - dir * 4.5, me - dir * 9.0 - side * 9.5]), Color(0.04, 0.08, 0.1))
	draw_colored_polygon(PackedVector2Array([me + dir * 9.0, me - dir * 6.0 + side * 6.0, me - dir * 2.5, me - dir * 6.0 - side * 6.0]), Color.WHITE)
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.03, 0.06, 0.07, 0.9), false, 4.0)
	if turns: # where north is
		var n := mid + Vector2(0, -1).rotated(angle) * (mid.x - 12.0)
		draw_string(font, n + Vector2(-8, 5), "N", HORIZONTAL_ALIGNMENT_CENTER, 16, 13, Color("f2ead8"))


## The signs of the places that matter, some 13 dots across.
enum { GUNS, FOOD, GAS, HOSPITAL, POLICE, SHIRT, SCISSORS, BOATS, PLANES }
const SIGN_COLOURS: Array[Color] = [Color("ff8d7a"), Color("ffcf70"), Color("8fd0c8"), Color("f4f1e8"), Color("8fbfe6"), Color("b9d98a"), Color("e3a6cf"), Color("9fd8f0"), Color("f1f4f5")]

static func symbol(on: CanvasItem, what: int, p: Vector2) -> void:
	var col := SIGN_COLOURS[what]
	match what:
		GUNS: # a pistol
			on.draw_rect(Rect2(p + Vector2(-5.5, -3.5), Vector2(11.0, 3.2)), col)
			on.draw_colored_polygon(PackedVector2Array([p + Vector2(-5.0, -1.0), p + Vector2(-1.2, -1.0), p + Vector2(-2.4, 4.6), p + Vector2(-5.6, 4.6)]), col)
			on.draw_polyline(PackedVector2Array([p + Vector2(-2.0, 1.8), p + Vector2(1.2, 1.8), p + Vector2(1.6, -0.6)]), col, 1.1)
		FOOD: # a fork and a knife
			for x: float in [-4.4, -2.9, -1.4]:
				on.draw_line(p + Vector2(x, -5.2), p + Vector2(x, -1.6), col, 1.0)
			on.draw_line(p + Vector2(-4.9, -1.3), p + Vector2(-0.9, -1.3), col, 1.3)
			on.draw_line(p + Vector2(-2.9, -1.3), p + Vector2(-2.9, 5.2), col, 1.5)
			on.draw_colored_polygon(PackedVector2Array([p + Vector2(2.4, -5.2), p + Vector2(4.6, -3.2), p + Vector2(4.6, 0.8), p + Vector2(2.4, 0.8)]), col)
			on.draw_line(p + Vector2(3.1, 0.5), p + Vector2(3.1, 5.2), col, 1.5)
		GAS: # a pump
			on.draw_rect(Rect2(p + Vector2(-4.6, -5.0), Vector2(6.0, 9.6)), col)
			on.draw_rect(Rect2(p + Vector2(-3.4, -3.8), Vector2(3.6, 2.8)), Color(0.06, 0.1, 0.11))
			on.draw_polyline(PackedVector2Array([p + Vector2(1.4, 0.2), p + Vector2(3.0, 0.2), p + Vector2(3.0, 3.4), p + Vector2(4.8, 3.4), p + Vector2(4.8, -2.0), p + Vector2(3.0, -4.2)]), col, 1.2)
		HOSPITAL:
			on.draw_rect(Rect2(p + Vector2(-5.0, -1.7), Vector2(10.0, 3.4)), Color("e8604f"))
			on.draw_rect(Rect2(p + Vector2(-1.7, -5.0), Vector2(3.4, 10.0)), Color("e8604f"))
		POLICE: # a badge
			on.draw_colored_polygon(PackedVector2Array([p + Vector2(0, -5.8), p + Vector2(5.0, -4.0), p + Vector2(4.6, 1.2), p + Vector2(0, 5.8), p + Vector2(-4.6, 1.2), p + Vector2(-5.0, -4.0)]), col)
			var star := PackedVector2Array()
			for k in 10:
				star.append(p + Vector2(0, -0.6) + Vector2(0, -3.2 if k % 2 == 0 else -1.3).rotated(k * TAU / 10.0))
			on.draw_colored_polygon(star, Color(0.06, 0.1, 0.11))


		SHIRT:
			on.draw_colored_polygon(PackedVector2Array([p + Vector2(-1.7, -4.8), p + Vector2(0, -3.4), p + Vector2(1.7, -4.8), p + Vector2(3.4, -4.4), p + Vector2(6.2, -1.6), p + Vector2(4.2, 0.6), p + Vector2(3.2, -0.3), p + Vector2(3.2, 5.0), p + Vector2(-3.2, 5.0), p + Vector2(-3.2, -0.3), p + Vector2(-4.2, 0.6), p + Vector2(-6.2, -1.6), p + Vector2(-3.4, -4.4)]), col)
		SCISSORS:
			for s: float in [-1.0, 1.0]:
				on.draw_line(p + Vector2(s * 2.9, -5.8), p + Vector2(-s * 1.7, 1.9), col, 1.7, true)
				on.draw_arc(p + Vector2(-s * 2.6, 3.6), 1.9, 0.0, TAU, 14, col, 1.4, true)
		BOATS: # a hull with a sail
			on.draw_colored_polygon(PackedVector2Array([p + Vector2(-5.8, 1.8), p + Vector2(5.8, 1.8), p + Vector2(3.8, 5.2), p + Vector2(-4.2, 5.2)]), col)
			on.draw_colored_polygon(PackedVector2Array([p + Vector2(-0.6, -6.0), p + Vector2(-0.6, 0.6), p + Vector2(-5.0, 0.6)]), col)
			on.draw_colored_polygon(PackedVector2Array([p + Vector2(0.8, -4.6), p + Vector2(4.6, 0.6), p + Vector2(0.8, 0.6)]), col)
		PLANES: # one from above
			on.draw_line(p + Vector2(0, -5.6), p + Vector2(0, 5.0), col, 2.2)
			on.draw_colored_polygon(PackedVector2Array([p + Vector2(0, -2.6), p + Vector2(6.0, 1.4), p + Vector2(6.0, 2.8), p + Vector2(0, 1.0), p + Vector2(-6.0, 2.8), p + Vector2(-6.0, 1.4)]), col)
			on.draw_colored_polygon(PackedVector2Array([p + Vector2(0, 2.8), p + Vector2(2.6, 4.8), p + Vector2(2.6, 5.8), p + Vector2(-2.6, 5.8), p + Vector2(-2.6, 4.8)]), col)


static var _fields := {}

## The airfields, and where on each of them stand the planes that one can take.
func _airfields() -> Dictionary:
	if _fields.is_empty():
		var isl := client.plan
		for r: Array in isl.runways:
			var sum := Vector2.ZERO
			var n := 0
			for k in isl.stands.size():
				var s := isl.stands[k]
				if isl.stand_kind[k] != Island.S_LINER and absf(s.x - r[1]) < r[3] + 230.0 and absf(s.y - r[2]) < r[4] + 230.0:
					if n > 0 and Vector2(s.x, s.y).distance_to(sum / n) > 400.0:
						continue
					sum += Vector2(s.x, s.y)
					n += 1
			_fields[r[0]] = Vector3(sum.x / n, 0, sum.y / n) if n > 0 else Vector3(r[1], 0, r[2])
	return _fields


func _floats() -> PackedVector3Array:
	var out := PackedVector3Array()
	for k in client.plan.stands.size():
		if client.plan.stand_kind[k] == Island.S_FLOATS:
			out.append(Vector3(client.plan.stands[k].x, 0, client.plan.stands[k].y))
	return out


## Stores, hospitals and police stations with their sign and from what scale on the large
## map shows them; for the small map only those that can be on it.
func _doors(here: Vector2) -> Array[Array]:
	if _near_at == Vector2.INF or turns and here.distance_to(_near_at) > 100.0:
		_near_at = here
		_near.clear()
		var reach := size.length() * 0.5 / 0.26 + 100.0
		var tills := client.plan.tills
		for list: Array in [[tills[Rooms.PETROL], GAS, 0.19], [tills[Rooms.DINER], FOOD, 0.19], [tills[Rooms.BURGERS], FOOD, 0.19], [tills[Rooms.CLOTHES], SHIRT, 0.19], [tills[Rooms.HAIR], SCISSORS, 0.19], [client.plan.clinics, HOSPITAL, 0.1], [client.plan.stations, POLICE, 0.1], [tills[Rooms.GUNS], GUNS, 0.0], [_airfields().values(), PLANES, 0.0], [_floats(), PLANES, 0.35], [_harbors(true), BOATS, 0.1], [_harbors(false), BOATS, 0.35]]:
			for q: Vector3 in list[0]:
				if not turns or Vector2(q.x, q.z).distance_to(here) < reach:
					_near.append([q, list[1], list[2]])
	return _near


static var _havens: Array[PackedVector3Array] = [] ## the middles of the marinas, and of where only a few boats lie

## Where many boats lie, or few: all berths with less than 90 metres from one to the next
## have one sign.
func _harbors(many: bool) -> PackedVector3Array:
	if _havens.is_empty():
		_havens = [PackedVector3Array(), PackedVector3Array()]
		var left := client.plan.berths.duplicate()
		while not left.is_empty():
			var group := PackedVector3Array([left[-1]])
			left.remove_at(left.size() - 1)
			var k := 0
			while k < group.size():
				for m in range(left.size() - 1, -1, -1):
					if Vector2(left[m].x - group[k].x, left[m].y - group[k].y).length() < 90.0:
						group.append(left[m])
						left.remove_at(m)
				k += 1
			var mid := Vector3.ZERO
			for b in group:
				mid += Vector3(b.x, 0, b.y) / group.size()
			_havens[0 if group.size() >= 6 else 1].append(mid)
	return _havens[0 if many else 1]


## What one has marked. Its point is the place.
func _pin(p: Vector2) -> void:
	for step: Array in [[2.0, Color(0.07, 0.03, 0.12)], [0.0, MARK]]:
		var r: float = 7.5 + step[0]
		draw_colored_polygon(PackedVector2Array([p + Vector2(0, step[0] * 1.5), p + Vector2(-r * 0.86, -12.0), p + Vector2(r * 0.86, -12.0)]), step[1])
		draw_circle(p + Vector2(0, -15.0), r, step[1])
	draw_circle(p + Vector2(0, -15.0), 3.0, Color.WHITE)


func _diamond(p: Vector2, r: float, col: Color) -> void:
	draw_colored_polygon(PackedVector2Array([p + Vector2(0, -r - 1.5), p + Vector2(r + 1.5, 0), p + Vector2(0, r + 1.5), p + Vector2(-r - 1.5, 0)]), Color("1a1408"))
	draw_colored_polygon(PackedVector2Array([p + Vector2(0, -r), p + Vector2(r, 0), p + Vector2(0, r), p + Vector2(-r, 0)]), col)
