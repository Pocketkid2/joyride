class_name MapView
extends Control
## A window on the map, with everything that matters marked: the small one turns with
## the player, the large one keeps north up and can be zoomed.

const LEAST := 0.055 ## dots a metre: the whole island
const MOST := 0.7

var client: GameClient
var turns := true
var scale_px := 0.6 ## dots a metre
var middle := Vector2.ZERO ## of the large one, in the world

var _way := PackedVector2Array() ## to where the cargo goes
var _way_due := 0.0


func _init() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	if not visible or client == null or not client.in_game:
		return
	if turns: # further ahead the faster one goes
		var speed := client.car.vel.length() if client.car != null else 0.0
		scale_px = lerpf(scale_px, lerpf(0.62, 0.26, clampf(speed / 38.0, 0.0, 1.0)), 1.0 - exp(-1.5 * delta))
	else:
		var here := Vector2(client.state.pos.x, client.state.pos.z)
		var room := Vector2.ONE * (Island.HALF - 100.0) - size * 0.5 / scale_px
		middle = here.clamp(-room.max(Vector2.ZERO), room.max(Vector2.ZERO))
	_way_due -= delta
	if _way_due < 0.0:
		_way_due = 1.5
		_find_way()
	queue_redraw()


## Nearer with a positive number of steps.
func zoom(by: int) -> void:
	scale_px = clampf(scale_px * pow(1.4, by), LEAST, MOST)


func _find_way() -> void:
	_way = PackedVector2Array()
	if not client.has_job:
		return
	var at := client.state.pos
	var yaw := client.car.yaw if client.car != null else INF
	_way = way_line(client.graph, at, yaw, client.job_goal)


## The roads to a place as one line, from beside `at` to beside `goal`.
static func way_line(graph: RoadGraph, at: Vector3, yaw: float, goal: Vector3) -> PackedVector2Array:
	var out := PackedVector2Array()
	var isl := graph.plan
	var steps := graph.way(at, yaw, goal)
	for k in steps.size():
		var e := steps[k] >> 1
		var line := PackedVector2Array()
		for p in range(isl.edge_first[e], isl.edge_first[e + 1]):
			line.append(Vector2(isl.pt_x[p], isl.pt_z[p]))
		if steps[k] & 1:
			line.reverse()
		if k == 0:
			line = line.slice(_nearest(line, Vector2(at.x, at.z)))
		if k == steps.size() - 1:
			line = line.slice(0, _nearest(line, Vector2(goal.x, goal.z)) + 1)
		out.append_array(line)
	return out


static func _nearest(line: PackedVector2Array, to: Vector2) -> int:
	var best := 0
	for k in line.size():
		if line[k].distance_squared_to(to) < line[best].distance_squared_to(to):
			best = k
	return best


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
	var to_map := Transform2D(angle, Vector2.ONE * scale_px, 0.0, mid) * Transform2D(0.0, -here)
	draw_set_transform_matrix(to_map)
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
	if _way.size() > 1:
		draw_polyline(_way, Color("8a2f18"), maxf(9.0, 7.0 / scale_px))
		draw_polyline(_way, Color("ff8a52"), maxf(7.0, 4.5 / scale_px))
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
	for list: Array in [] if not turns and scale_px < 0.085 else [[client.plan.shops, "$", Color("8fd0c8")], [client.plan.clinics, "+", Color("e9857a")], [client.plan.stations, "P", Color("7fb4d8")]]:
		for q: Vector3 in list[0]:
			var p: Vector2 = spot.call(q)
			if inside.call(p):
				draw_circle(p, 7.5, Color(0.06, 0.1, 0.11, 0.85))
				draw_string(font, p + Vector2(-8, 4.5), list[1], HORIZONTAL_ALIGNMENT_CENTER, 16, 12, list[2])
	if not turns:
		for n: Array in client.plan.names:
			var p: Vector2 = spot.call(Vector3(n[1], 0, n[2]))
			var town: bool = n[4]
			if inside.call(p) and (town or scale_px > 0.085):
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
	var me: Vector2 = spot.call(client.state.pos)
	var dir := Vector2(0, -1).rotated(angle - client.state.yaw)
	var side := dir.orthogonal()
	draw_colored_polygon(PackedVector2Array([me + dir * 13.0, me - dir * 9.0 + side * 9.5, me - dir * 4.5, me - dir * 9.0 - side * 9.5]), Color(0.04, 0.08, 0.1))
	draw_colored_polygon(PackedVector2Array([me + dir * 9.0, me - dir * 6.0 + side * 6.0, me - dir * 2.5, me - dir * 6.0 - side * 6.0]), Color.WHITE)
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.03, 0.06, 0.07, 0.9), false, 4.0)
	if turns: # where north is
		var n := mid + Vector2(0, -1).rotated(angle) * (mid.x - 12.0)
		draw_string(font, n + Vector2(-8, 5), "N", HORIZONTAL_ALIGNMENT_CENTER, 16, 13, Color("f2ead8"))


func _diamond(p: Vector2, r: float, col: Color) -> void:
	draw_colored_polygon(PackedVector2Array([p + Vector2(0, -r - 1.5), p + Vector2(r + 1.5, 0), p + Vector2(0, r + 1.5), p + Vector2(-r - 1.5, 0)]), Color("1a1408"))
	draw_colored_polygon(PackedVector2Array([p + Vector2(0, -r), p + Vector2(r, 0), p + Vector2(0, r), p + Vector2(-r, 0)]), col)
