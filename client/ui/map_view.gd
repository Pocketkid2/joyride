class_name MapView
extends Control
## A window on the map, with everything that matters marked: the small one turns
## with the player, the large one keeps north up.

var client: GameClient
var picture: Texture2D
var turns := true
var scale_px := 0.75 ## dots a metre
var corner := 16.0


func _process(_delta: float) -> void:
	if visible:
		queue_redraw()


func _outline() -> PackedVector2Array:
	var w := size.x
	var h := size.y
	var c := corner
	return PackedVector2Array([Vector2(c, 0), Vector2(w, 0), Vector2(w, h - c), Vector2(w - c, h), Vector2(0, h), Vector2(0, c)])


func _draw() -> void:
	if client == null or not client.in_game or picture == null:
		return
	var at := client.state.pos if turns else Vector3.ZERO
	var angle := client.look_yaw() if turns else 0.0
	var mid := size * 0.5
	var shape := _outline()
	var uvs := PackedVector2Array()
	for p in shape:
		var w := (p - mid).rotated(-angle) / scale_px + Vector2(at.x, at.z)
		uvs.append((w + Vector2(CityMap.HALF, CityMap.HALF)) / (CityMap.HALF * 2.0))
	draw_colored_polygon(shape, Color.WHITE, uvs, picture)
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
	for list: Array in [[client.plan.shops, "$", Color("8fd0c8")], [client.plan.clinics, "+", Color("e9857a")], [client.plan.stations, "W", Color("7fb4d8")]]:
		for q: Vector3 in list[0]:
			var p: Vector2 = spot.call(q)
			if inside.call(p):
				draw_circle(p, 7.5, Color(0.06, 0.1, 0.11, 0.85))
				draw_string(font, p + Vector2(-8, 4.5), list[1], HORIZONTAL_ALIGNMENT_CENTER, 16, 12, list[2])
	for d: Dictionary in client.drops.values():
		var p: Vector2 = spot.call(d.pos, d.tide)
		if inside.call(p):
			_diamond(p, 7.0 if d.tide else 5.0, Color("ffd36b") if d.tide else Color("f0a848"))
			if not turns:
				draw_string(font, p + Vector2(9, 4), Money.text(d.pay), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("f7dca8"))
	for r: Remote in client.remotes.values():
		if r.kind == Protocol.CAR and r.last != null and r.last.flags & Protocol.V_SIREN or r.kind == Protocol.PERSON and r.role == Person.OFFICER and r.alive():
			var p: Vector2 = spot.call(r.pos)
			if inside.call(p):
				draw_circle(p, 4.0, Color("ffb23e") if Time.get_ticks_msec() / 260 % 2 == 0 else Color("4cc4e6"))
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
	draw_colored_polygon(PackedVector2Array([me + dir * 9.0, me - dir * 6.0 + side * 6.0, me - dir * 2.5, me - dir * 6.0 - side * 6.0]), Color.WHITE)
	var rim := shape.duplicate()
	rim.append(shape[0])
	draw_polyline(rim, Color(0.03, 0.06, 0.07, 0.9), 3.0, true)
	if turns: # where north is
		var n := mid + Vector2(0, -1).rotated(angle) * (mid.x - 12.0)
		draw_string(font, n + Vector2(-8, 5), "N", HORIZONTAL_ALIGNMENT_CENTER, 16, 13, Color("f2ead8"))


func _diamond(p: Vector2, r: float, col: Color) -> void:
	draw_colored_polygon(PackedVector2Array([p + Vector2(0, -r - 1.5), p + Vector2(r + 1.5, 0), p + Vector2(0, r + 1.5), p + Vector2(-r - 1.5, 0)]), Color("1a1408"))
	draw_colored_polygon(PackedVector2Array([p + Vector2(0, -r), p + Vector2(r, 0), p + Vector2(0, r), p + Vector2(-r, 0)]), col)
