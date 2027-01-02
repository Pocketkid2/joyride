class_name MapView
extends Control
## A window on the map, with everything that matters marked: the small one turns with
## the player, the large one in the menu keeps north up and can be moved and zoomed.
##
## In a plane the small one is what a pilot has: a compass round the plane, runways with the
## way in to them, a straight line to the goal, and high ground in red. On a boat it is a
## chart, with how deep the water is, the harbors, and the way round the land.

const MOST := 1.6 ## dots a metre
const MARK := Color("b06cff")
const JOB := Color("ff8a52")
const PERSON := Color("ff9ecb") ## somebody who wants to be taken somewhere
const PLAYER := Color("c7e86b")
const MATE := Color("8fe3ff") ## one who is in the crew, or at the same job
const NEW := 20.0 ## seconds in which one is shown that cargo has just turned up

var client: GameClient
var turns := true
var scale_px := 0.6 ## dots a metre
var middle := Vector2.ZERO ## of the large one, in the world
var _near: Array[Array] = [] ## the doors to draw: place, sign, from which scale on
var _near_at := Vector2.INF
var _by := Guide.ROAD ## what the small one is made for right now
var _yaw := 0.0 ## and which way is up on it, in a plane or on a boat
var _paper := Control.new() ## the land, under all the rest
static var _chart: ShaderMaterial
static var _tops: Image ## how high all that stands on the island is, and how much of that is done
static var _topped := 0


func _init() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_paper.set_anchors_preset(Control.PRESET_FULL_RECT)
	_paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_paper.show_behind_parent = true
	_paper.draw.connect(_draw_paper)
	add_child(_paper)


func _process(delta: float) -> void:
	if not visible or client == null or not client.in_game:
		return
	if turns: # further ahead the faster one goes
		var was := _by
		_by = Guide.AIR if client.flies() else (Guide.SEA if client.on_boat() else Guide.ROAD)
		var speed := client.car.vel.length() if client.car != null else 0.0
		var to := lerpf(0.62, 0.26, clampf(speed / 38.0, 0.0, 1.0))
		if _by == Guide.AIR: # as far as one gets in three quarters of a minute
			to = 0.45 if client.car.grounded and speed < 15.0 else _middle().y / maxf(speed * 45.0, 500.0)
		elif _by == Guide.SEA:
			to = _middle().y / maxf(speed * 25.0, 260.0)
		scale_px = to if was != _by else lerpf(scale_px, to, 1.0 - exp(-1.5 * delta))
		if _by != Guide.ROAD:
			_yaw = client.car.yaw if was != _by else lerp_angle(_yaw, client.car.yaw, 1.0 - exp(-6.0 * delta))
			_look_up(client.car.pos.y)
	queue_redraw()
	_paper.queue_redraw()


## Where one is on the small map: a plane and a boat further down, for what lies ahead.
func _middle() -> Vector2:
	return size * (Vector2(0.5, 0.5) if not turns or _by == Guide.ROAD else Vector2(0.5, 0.64))


## What the paper under a chart has to know.
func _look_up(height: float) -> void:
	if _chart == null:
		_chart = ShaderMaterial.new()
		_chart.shader = load("res://client/shaders/chart.gdshader")
		var land := Image.create_from_data(Island.N, Island.N, false, Image.FORMAT_RF, client.plan.h.to_byte_array())
		land.convert(Image.FORMAT_RH)
		_chart.set_shader_parameter("land", ImageTexture.create_from_image(land))
		_tops = Image.create(Island.CELLS, Island.CELLS, false, Image.FORMAT_RH)
		_chart.set_shader_parameter("tops", ImageTexture.create_from_image(_tops))
		_topped = 0
	_chart.set_shader_parameter("afloat", _by == Guide.SEA)
	_chart.set_shader_parameter("sea", Vector3(WorldView.map_sea.r, WorldView.map_sea.g, WorldView.map_sea.b))
	_chart.set_shader_parameter("height", height)
	# Close to the ground nobody has to be told of the ground, but of a hill still.
	var up := AirMotor.above(client.car, client.plan) if _by == Guide.AIR else 0.0
	_chart.set_shader_parameter("room", clampf(up * 0.6, 0.0, 100.0) if up > 8.0 else 0.0)
	if _by == Guide.AIR and _topped < Island.CELLS: # a few rows at a time
		for row in range(_topped, mini(_topped + 8, Island.CELLS)):
			for k in Island.CELLS:
				var top := -9.0
				for o in client.plan.cells[row * Island.CELLS + k]:
					top = maxf(top, client.plan.ob_y1[o])
				_tops.set_pixel(k, row, Color(top, 0, 0))
		_topped += 8
		if _topped >= Island.CELLS:
			_chart.set_shader_parameter("tops", ImageTexture.create_from_image(_tops))


static func forget() -> void:
	_chart = null
	_tops = null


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


## From the world to the map.
func _placed() -> Transform2D:
	var here := Vector2(client.state.pos.x, client.state.pos.z) if turns else middle
	return Transform2D(_angle(), Vector2.ONE * scale_px, 0.0, _middle()) * Transform2D(0.0, -here)


func _angle() -> float:
	return (client.look_yaw() if _by == Guide.ROAD else _yaw) if turns else 0.0


func _draw_paper() -> void:
	if client == null or not client.in_game:
		return
	var paper := WorldView.map_picture()
	var charts := turns and _by != Guide.ROAD and _chart != null
	_paper.material = _chart if charts else null
	if charts: # far beyond the island there is water, too
		_paper.draw_set_transform_matrix(_placed())
		var far := Island.HALF * 5.0
		_paper.draw_colored_polygon(PackedVector2Array([Vector2(-far, -far), Vector2(far, -far), Vector2(far, far), Vector2(-far, far)]), Color.WHITE,
				PackedVector2Array([Vector2(-2, -2), Vector2(3, -2), Vector2(3, 3), Vector2(-2, 3)]), paper)
		return
	var tone := Color(0.7, 0.74, 0.74)
	_paper.draw_rect(Rect2(Vector2.ZERO, size), WorldView.map_sea * tone)
	_paper.draw_set_transform_matrix(_placed())
	_paper.draw_texture_rect(paper, Rect2(-Island.HALF, -Island.HALF, Island.HALF * 2.0, Island.HALF * 2.0), false, tone)


func _draw() -> void:
	if client == null or not client.in_game:
		return
	var at := client.state.pos if turns else Vector3(middle.x, 0, middle.y)
	var angle := _angle()
	var mid := _middle()
	var charts := turns and _by != Guide.ROAD
	var here := Vector2(at.x, at.z)
	draw_set_transform_matrix(_placed())
	var reach := (size.length() if turns else maxf(size.x, size.y)) * 0.5 / scale_px + RoadMap.SQUARE * 0.6
	var roads := RoadMap.shapes()
	if charts: # only the big ones, to know where one is
		draw_mesh(RoadMap.freeways() if _by == Guide.AIR else RoadMap.main(), null, Transform2D.IDENTITY, Color(1, 1, 1, 0.4) if _by == Guide.AIR else Color(0.55, 0.5, 0.42, 0.5))
	elif scale_px < 0.16:
		draw_mesh(RoadMap.main(), null, Transform2D.IDENTITY, Color(1, 1, 1, 0.9 * smoothstep(0.16, 0.11, scale_px)))
	if scale_px > 0.1 and not charts:
		var from := ((here - Vector2.ONE * reach) / RoadMap.SQUARE).floor()
		var to := ((here + Vector2.ONE * reach) / RoadMap.SQUARE).floor()
		for j in range(int(from.y), int(to.y) + 1):
			for i in range(int(from.x), int(to.x) + 1):
				if roads.has(Vector2i(i, j)):
					draw_mesh(roads[Vector2i(i, j)], null, Transform2D.IDENTITY, Color(1, 1, 1, smoothstep(0.1, 0.16, scale_px)))
	draw_rect(Fort.FENCE, Color(0.86, 0.16, 0.1, 0.24))
	draw_rect(Fort.FENCE, Color(0.95, 0.3, 0.2, 0.8), false, maxf(4.0, 1.5 / scale_px))
	for pair: Array in [[client.guide.to_job, JOB], [client.guide.to_mark, MARK]]:
		var line: PackedVector2Array = pair[0].line
		if line.size() > 1:
			var wide := 0.6 if client.guide.how == Guide.AIR else 1.0
			draw_polyline(line, (pair[1] as Color).darkened(0.6), maxf(9.0, 7.0 / scale_px) * wide)
			draw_polyline(line, pair[1], maxf(7.0, 4.5 / scale_px) * wide)
	draw_set_transform_matrix(Transform2D.IDENTITY)
	var spot := func(w: Vector3, hold := false) -> Vector2:
		var p := (Vector2(w.x - at.x, w.z - at.z) * scale_px).rotated(angle) + mid
		if hold:
			var m := 11.0
			var d := p - mid
			var k := maxf(absf(d.x) / (mid.x - m), d.y / (size.y - mid.y - m) if d.y > 0.0 else -d.y / (mid.y - m))
			if k > 1.0:
				p = mid + d / k
		return p
	var inside := func(p: Vector2) -> bool: return p.x > 6.0 and p.y > 6.0 and p.x < size.x - 6.0 and p.y < size.y - 6.0
	var font := get_theme_default_font()
	if charts and _by == Guide.AIR:
		_draw_runways(spot, font)
	for q: Array in _doors(here):
		if charts and (q[1] != BOATS if _by == Guide.SEA else q[1] != PLANES or scale_px < 0.12):
			continue
		var p: Vector2 = spot.call(q[0])
		if inside.call(p) and (turns or scale_px > q[2]):
			draw_circle(p, 8.5, Color(0.06, 0.1, 0.11, 0.85))
			symbol(self, q[1], p)
	if client.task == null and (turns or scale_px > 0.1): # while one is at something the rest is of no use
		for o: JobOffer in client.offers.values():
			if o.anywhere or o.always or charts and (o.wants != JobOffer.BOAT if _by == Guide.SEA else o.wants not in [JobOffer.PLANE, JobOffer.HELI]):
				continue
			var p: Vector2 = spot.call(o.place)
			if inside.call(p):
				draw_circle(p, 8.5, Color(0.06, 0.1, 0.11, 0.85))
				symbol(self, sign_of(o), p)
	if not charts and client.task == null:
		_draw_homes(spot, inside, font)
	if client.secret and not charts and client.task == null:
		_draw_secret(spot.call(Hideout.doorstep()), inside, font)
	if not turns:
		for n: Array in client.plan.names:
			var p: Vector2 = spot.call(Vector3(n[1], 0, n[2]))
			var town: bool = n[4]
			if inside.call(p) and (town or scale_px > 0.1):
				if n[0] in _airfields() or n[0] == Fort.NAME: # below its sign
					p.y += 17.0
				elif n[0] in TaxiStops.WHERE:
					var at_stop := TaxiStops.all(client.plan)[TaxiStops.WHERE.find(n[0])].at
					p = spot.call(at_stop) + Vector2(0, 17)
				draw_string_outline(font, p + Vector2(-90, 5), n[0], HORIZONTAL_ALIGNMENT_CENTER, 180, 15 if town else 12, 5, Color(0.03, 0.06, 0.07, 0.8))
				draw_string(font, p + Vector2(-90, 5), n[0], HORIZONTAL_ALIGNMENT_CENTER, 180, 15 if town else 12, Color("f7f0dd") if town else Color("d5d9d2"))
	for d: Dictionary in client.drops.values() if client.task == null else []:
		if d.driven: # whoever drives it is there instead
			continue
		var left: float = d.until - client.server_time
		var col := Color("ffd36b") if d.tide else PERSON if d.person else Color("f0a848")
		var age: float = (Time.get_ticks_msec() - d.since) / 1000.0
		var p: Vector2 = spot.call(d.pos, d.tide or age < NEW)
		if left < 60.0 * NetConfig.TICK_RATE and fmod(age, 0.6) < 0.2: # it blinks before it is gone
			continue
		if age < NEW:
			var wave := fmod(age / 1.2, 1.0)
			draw_arc(p, 6.0 + wave * 11.0, 0, TAU, 20, Color(col, 1.0 - wave), 2.0, true)
		if inside.call(p):
			if d.person:
				dot(self, p, col)
			else:
				_diamond(p, 7.0 if d.tide else 5.0, col)
			if not turns:
				var says := "%s  %s" % [Money.text(d.pay), Hud.lasts(left)]
				draw_string_outline(font, p + Vector2(9, 4), says, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, 4, Color(0.03, 0.06, 0.07, 0.8))
				draw_string(font, p + Vector2(9, 4), says, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("ffd6e6") if d.person else Color("f7dca8"))
	for r: Remote in client.remotes.values():
		if r.kind == Protocol.CAR and r.last != null and r.last.flags & Protocol.V_SIREN or r.kind == Protocol.PERSON and r.role == Person.OFFICER and r.alive():
			var p: Vector2 = spot.call(r.pos)
			if inside.call(p):
				draw_circle(p, 4.0, Color("ff4136") if Time.get_ticks_msec() / 260 % 2 == 0 else Color("3f7bff"))
		elif r.kind == Protocol.PERSON and r.role == Person.SOLDIER and r.alive():
			var p: Vector2 = spot.call(r.pos)
			if inside.call(p):
				draw_circle(p, 3.6, Color(0.1, 0.03, 0.02, 0.9))
				draw_circle(p, 2.6, Color("ff5340"))
	for eid: int in client.board:
		if eid == client.my_eid:
			continue
		var row: Dictionary = client.board[eid]
		var w := at_player(eid)
		var p: Vector2 = spot.call(w, row.cargo or row.hunted)
		if row.hunted: # everybody is to find them
			_goal(p, Color("ff5a4a"))
			if not turns:
				draw_string(font, p + Vector2(12, 4), "%s, most wanted" % client.names.get(eid, "?"), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("ffb0a6"))
		elif inside.call(p):
			figure(self, p, Color("ffd36b") if row.cargo else Color("8fbfe6") if row.badge else MATE if client.is_mate(eid) else PLAYER)
			if not turns:
				var called: String = client.names.get(eid, "?")
				draw_string_outline(font, p + Vector2(12, 4), called, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, 4, Color(0.03, 0.06, 0.07, 0.9))
				draw_string(font, p + Vector2(12, 4), called, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, (MATE if client.is_mate(eid) else PLAYER).lightened(0.4))
	if client.task != null:
		_draw_task(spot, font)
	elif client.has_job:
		if client.bound_for != client.job_goal: # first to the car that has it
			_goal(spot.call(client.bound_for, true), Color("ffd36b"))
		_goal(spot.call(client.job_goal, true), Color("ff7f50"))
	if client.guide.marked:
		_pin(spot.call(client.guide.mark, true))
	if charts:
		_draw_compass(mid, font)
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.03, 0.06, 0.07, 0.9), false, 4.0)
		return
	var me: Vector2 = spot.call(client.state.pos, not turns)
	var dir := Vector2(0, -1).rotated(angle - client.state.yaw)
	var side := dir.orthogonal()
	draw_colored_polygon(PackedVector2Array([me + dir * 13.0, me - dir * 9.0 + side * 9.5, me - dir * 4.5, me - dir * 9.0 - side * 9.5]), Color(0.04, 0.08, 0.1))
	draw_colored_polygon(PackedVector2Array([me + dir * 9.0, me - dir * 6.0 + side * 6.0, me - dir * 2.5, me - dir * 6.0 - side * 6.0]), Color.WHITE)
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.03, 0.06, 0.07, 0.9), false, 4.0)
	if turns: # where north is
		var n := mid + Vector2(0, -1).rotated(angle) * (mid.x - 12.0)
		draw_string(font, n + Vector2(-8, 5), "N", HORIZONTAL_ALIGNMENT_CENTER, 16, 13, Color("f2ead8"))


## Homes: one's own and those one is invited to always, and what is for sale from nearer by.
func _draw_homes(spot: Callable, inside: Callable, font: Font) -> void:
	for n: int in client.homes:
		var what: int = client.homes[n]
		if what == Homes.FOR_SALE and not turns and scale_px < 0.19:
			continue
		var h := client.plan.homes[n]
		var p: Vector2 = spot.call(h.street)
		if not inside.call(p):
			continue
		var col := [SIGN_COLOURS[HOME], Color("ffd23f"), MATE][what - 1] as Color
		draw_circle(p, 8.5 if what != Homes.FOR_SALE else 7.5, Color(0.06, 0.1, 0.11, 0.85))
		house(self, p, col, 1.0 if what != Homes.FOR_SALE else 0.8)
		if turns or what == Homes.FOR_SALE and scale_px < 0.3:
			continue
		var says := Money.text(h.price) if what == Homes.FOR_SALE else "Your home" if what == Homes.MINE else "%s's home" % client.hosts.get(n, "?")
		draw_string_outline(font, p + Vector2(11, 4), says, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, 4, Color(0.03, 0.06, 0.07, 0.8))
		draw_string(font, p + Vector2(11, 4), says, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, col.lightened(0.4))


## The garage that is only for whoever has done it all.
func _draw_secret(p: Vector2, inside: Callable, font: Font) -> void:
	if not inside.call(p):
		return
	draw_circle(p, 10.5, Color(0.06, 0.1, 0.11, 0.9))
	draw_arc(p, 10.0, 0.0, TAU, 24, Color("ffd23f"), 1.4, true)
	draw_colored_polygon(star(p + Vector2(0, 0.4), 7.6), Color("ffd23f"))
	if not turns:
		draw_string_outline(font, p + Vector2(14, 4), "Secret garage", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, 4, Color(0.03, 0.06, 0.07, 0.8))
		draw_string(font, p + Vector2(14, 4), "Secret garage", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("ffe79a"))


static func star(p: Vector2, r: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for k in 10:
		out.append(p + Vector2.from_angle(-PI / 2 + k * PI / 5) * (r if k % 2 == 0 else r * 0.41))
	return out


static func house(on: CanvasItem, p: Vector2, col: Color, big: float) -> void:
	on.draw_colored_polygon(PackedVector2Array([p + Vector2(0, -6.2) * big, p + Vector2(6.6, -0.4) * big, p + Vector2(-6.6, -0.4) * big]), col)
	on.draw_rect(Rect2(p + Vector2(-4.6, -0.6) * big, Vector2(9.2, 6.0) * big), col)
	on.draw_rect(Rect2(p + Vector2(-1.4, 1.2) * big, Vector2(2.8, 4.2) * big), Color(0.06, 0.1, 0.11))


## Somebody who wants to be taken somewhere.
static func dot(on: CanvasItem, p: Vector2, col: Color) -> void:
	on.draw_circle(p, 5.0, Color(0.04, 0.08, 0.1, 0.9))
	on.draw_circle(p, 3.8, col)


## Another player: the largest sign there is, as nothing else on the map matters as much.
static func figure(on: CanvasItem, p: Vector2, col: Color) -> void:
	for rim: float in [1.8, 0.0]:
		var c := col if rim == 0.0 else Color(0.04, 0.08, 0.1, 0.9)
		on.draw_circle(p + Vector2(0, -6.4), 4.2 + rim, c)
		var body := PackedVector2Array()
		for k in 9:
			body.append(p + Vector2(0, 6.6) + Vector2.from_angle(PI + k * PI / 8.0) * Vector2(7.0 + rim, 8.2 + rim))
		if rim > 0.0:
			body.append(p + Vector2(7.0 + rim, 6.6 + rim))
			body.append(p + Vector2(-7.0 - rim, 6.6 + rim))
		on.draw_colored_polygon(body, c)


## A dot from which rings go out.
func _goal(p: Vector2, col: Color) -> void:
	var wave := fmod(Time.get_ticks_msec() / 900.0, 1.0)
	draw_circle(p, 5.0, col)
	draw_arc(p, 6.0 + wave * 9.0, 0, TAU, 20, Color(col, 1.0 - wave), 2.0, true)


## The places that matter for what one is at.
func _draw_task(spot: Callable, font: Font) -> void:
	var goal := client.task.goal()
	for m in client.task.marks:
		var col := Hud.MARKS[m.kind]
		var p: Vector2 = spot.call(client.place_of(m), m == goal and m.kind != JobTask.AREA)
		if m.kind == JobTask.AREA:
			draw_circle(p, m.reach * scale_px, Color(col, 0.2))
			draw_arc(p, m.reach * scale_px, 0, TAU, 48, Color(col, 0.8), 2.0, true)
		elif m == goal:
			_goal(p, col)
		else:
			draw_circle(p, 5.5, Color(0.04, 0.08, 0.1, 0.9))
			draw_circle(p, 4.0, Color(col, 0.6) if m.faint else col)
		if m.says != "" and not turns:
			draw_string_outline(font, p + Vector2(10, 4), m.says, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, 4, Color(0.03, 0.06, 0.07, 0.9))
			draw_string(font, p + Vector2(10, 4), m.says, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, col)


static func sign_of(o: JobOffer) -> int:
	return [RACE, CHALLENGE, MISSION, HEIST, HEIST][o.group]


## Runways at their true length, and the line on which one comes in to land on them.
func _draw_runways(spot: Callable, font: Font) -> void:
	for r: Array in client.plan.runways:
		var way := Vector3(0, 0, r[4]) if r[4] > r[3] else Vector3(r[3], 0, 0)
		var mid := Vector3(r[1], 0, r[2])
		var a: Vector2 = spot.call(mid - way)
		var b: Vector2 = spot.call(mid + way)
		var on := (b - a).normalized()
		var out := 2400.0 * scale_px
		draw_dashed_line(a - on * 3.0, a - on * out, Color(0.62, 0.86, 1.0, 0.55), 1.5, 7.0)
		draw_dashed_line(b + on * 3.0, b + on * out, Color(0.62, 0.86, 1.0, 0.55), 1.5, 7.0)
		var wide := maxf(minf(r[3], r[4]) * 2.0 * scale_px, 4.0)
		draw_line(a - on, b + on, Color(0.04, 0.08, 0.1), wide + 3.0)
		draw_line(a, b, Color("f1f4f5") if r[5] else Color("dcc79c"), wide)
		if scale_px < 0.3:
			var p := (a + b) * 0.5 + Vector2(0, maxf(absf(b.y - a.y) * 0.5, 4.0) + 13.0)
			draw_string_outline(font, p - Vector2(70, 0), r[0], HORIZONTAL_ALIGNMENT_CENTER, 140, 11, 4, Color(0.03, 0.06, 0.07, 0.9))
			draw_string(font, p - Vector2(70, 0), r[0], HORIZONTAL_ALIGNMENT_CENTER, 140, 11, Color("bfe4f5"))


## The compass round a plane or a boat, how far off its inner ring is, which way one is
## headed, and where on it the goal lies.
func _draw_compass(mid: Vector2, font: Font) -> void:
	var air := _by == Guide.AIR
	var ink := Color(0.86, 0.94, 0.97) if air else Color(0.07, 0.17, 0.25)
	var r := mid.y - 13.0
	draw_arc(mid, r, 0, TAU, 72, Color(ink, 0.6), 1.5, true)
	draw_arc(mid, r * 0.5, 0, TAU, 48, Color(ink, 0.35), 1.0, true)
	for k in 36:
		var d := Vector2(0, -1).rotated(k * TAU / 36.0 + _yaw)
		if d.y > 0.72:
			continue
		draw_line(mid + d * r, mid + d * (r - (8.0 if k % 3 == 0 else 4.0)), Color(ink, 0.85), 1.5 if k % 3 == 0 else 1.0, true)
		if k % 3 == 0:
			var says: String = {0: "N", 9: "E", 18: "S", 27: "W"}.get(k, str(k))
			var p := mid + d * (r - 16.0)
			draw_string(font, p + Vector2(-12, 4), says, HORIZONTAL_ALIGNMENT_CENTER, 24, 12 if says in ["N", "E", "S", "W"] else 10, ink)
	var off := Hud.miles(r * 0.5 / scale_px)
	draw_string_outline(font, mid + Vector2(r * 0.5 * 0.72 + 3.0, r * 0.5 * 0.72 + 7.0), off, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, 3, Color(0.03, 0.06, 0.07, 0.8) if air else Color(0.85, 0.93, 0.96, 0.8))
	draw_string(font, mid + Vector2(r * 0.5 * 0.72 + 3.0, r * 0.5 * 0.72 + 7.0), off, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, ink)
	var g := client.guide
	for goal: Array in [[client.bound, client.bound_for, JOB], [g.marked, g.mark, MARK]]:
		if goal[0]:
			var d := Vector2(goal[1].x - client.state.pos.x, goal[1].z - client.state.pos.z).normalized().rotated(_yaw)
			var tip := mid + d * (r - 1.0)
			var side := d.orthogonal() * 6.0
			draw_colored_polygon(PackedVector2Array([tip, tip + d * 10.0 + side, tip + d * 10.0 - side]), goal[2])
	# The line ahead, and what one sits in.
	draw_line(mid - Vector2(0, 12), mid - Vector2(0, r - 20.0), Color(ink, 0.7), 1.0)
	var c := client.car
	draw_set_transform(mid, _yaw - c.yaw, Vector2.ONE * (1.7 if air else 1.0))
	if air:
		for step: Array in [[2.4, Color(0.04, 0.08, 0.1)], [0.0, Color.WHITE]]:
			draw_line(Vector2(0, -6.2 - step[0] * 0.3), Vector2(0, 5.2 + step[0] * 0.3), step[1], 2.0 + step[0])
			draw_line(Vector2(-6.6 - step[0] * 0.3, 0.2), Vector2(6.6 + step[0] * 0.3, 0.2), step[1], 2.0 + step[0])
			draw_line(Vector2(-2.8, 4.8), Vector2(2.8, 4.8), step[1], 1.4 + step[0])
	else:
		for step: Array in [[2.0, Color(0.05, 0.1, 0.14)], [0.0, Color("e2502f")]]:
			var o: float = step[0]
			draw_colored_polygon(PackedVector2Array([Vector2(0, -11.0 - o * 1.4), Vector2(4.6 + o, -3.0), Vector2(4.6 + o, 8.0 + o), Vector2(-4.6 - o, 8.0 + o), Vector2(-4.6 - o, -3.0)]), step[1])
	draw_set_transform_matrix(Transform2D.IDENTITY)
	# In numbers.
	var says := "%d°" % Guide.degrees(Vector2(-sin(c.yaw), -cos(c.yaw)))
	draw_rect(Rect2(mid.x - 22.0, 3.0, 44.0, 19.0), Color(0.03, 0.06, 0.07, 0.92))
	draw_string(font, Vector2(mid.x - 21.0, 17.5), says, HORIZONTAL_ALIGNMENT_CENTER, 44, 14, Color("f2ead8"))


## The signs of the places that matter, some 13 dots across.
enum { GUNS, FOOD, GAS, HOSPITAL, POLICE, SHIRT, SCISSORS, BOATS, PLANES, RACE, CHALLENGE, MISSION, HEIST, GARAGE, ARMY, SPRAY, TAXI, HOME, BEACH }
const SIGN_COLOURS: Array[Color] = [Color("ff8d7a"), Color("ffcf70"), Color("8fd0c8"), Color("f4f1e8"), Color("8fbfe6"), Color("b9d98a"), Color("e3a6cf"), Color("9fd8f0"), Color("f1f4f5"), Color("ffd23f"), Color("7fd6ff"), Color("ffa04d"), Color("7ddc8c"), Color("d9e4e8"), Color("ff7f6a"), Color("ff86d0"), Color("ffe14a"), Color("8be08b"), Color("ffc98a")]


## A gas pump: the sign of gas stations, and that of the gauge.
static func pump(on: CanvasItem, p: Vector2, big: float, col: Color) -> void:
	on.draw_rect(Rect2(p + Vector2(-4.6, -5.0) * big, Vector2(6.0, 9.6) * big), col)
	on.draw_rect(Rect2(p + Vector2(-3.4, -3.8) * big, Vector2(3.6, 2.8) * big), Color(0.06, 0.1, 0.11))
	var hose := PackedVector2Array()
	for q: Vector2 in [Vector2(1.4, 0.2), Vector2(3.0, 0.2), Vector2(3.0, 3.4), Vector2(4.8, 3.4), Vector2(4.8, -2.0), Vector2(3.0, -4.2)]:
		hose.append(p + q * big)
	on.draw_polyline(hose, col, 1.2 * big)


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
		GAS:
			pump(on, p, 1.0, col)
		HOSPITAL:
			on.draw_rect(Rect2(p + Vector2(-5.0, -1.7), Vector2(10.0, 3.4)), Color("e8604f"))
			on.draw_rect(Rect2(p + Vector2(-1.7, -5.0), Vector2(3.4, 10.0)), Color("e8604f"))
		POLICE: # a badge
			on.draw_colored_polygon(PackedVector2Array([p + Vector2(0, -5.8), p + Vector2(5.0, -4.0), p + Vector2(4.6, 1.2), p + Vector2(0, 5.8), p + Vector2(-4.6, 1.2), p + Vector2(-5.0, -4.0)]), col)
			on.draw_colored_polygon(star(p + Vector2(0, -0.6), 3.2), Color(0.06, 0.1, 0.11))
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
		RACE: # a checkered flag
			on.draw_line(p + Vector2(-4.6, -5.4), p + Vector2(-4.6, 5.8), col, 1.4)
			for j in 3:
				for i in 4:
					if (i + j) % 2 == 0:
						on.draw_rect(Rect2(p + Vector2(-3.8 + i * 2.3, -5.2 + j * 2.3), Vector2(2.3, 2.3)), col)
			on.draw_rect(Rect2(p + Vector2(-3.8, -5.2), Vector2(9.2, 6.9)), Color(col, 0.7), false, 0.8)
		CHALLENGE: # a parachute
			var top := PackedVector2Array()
			for k in 9:
				top.append(p + Vector2(0, -0.6) + Vector2.from_angle(-PI + PI * k / 8.0) * Vector2(6.0, 5.0))
			on.draw_colored_polygon(top, col)
			for x: float in [-5.6, -2.0, 2.0, 5.6]:
				on.draw_line(p + Vector2(x, -0.6), p + Vector2(0, 5.6), col, 0.9)
		MISSION: # a case to carry
			on.draw_rect(Rect2(p + Vector2(-5.4, -2.2), Vector2(10.8, 7.2)), col)
			on.draw_polyline(PackedVector2Array([p + Vector2(-2.2, -2.4), p + Vector2(-2.2, -4.8), p + Vector2(2.2, -4.8), p + Vector2(2.2, -2.4)]), col, 1.5)
			on.draw_line(p + Vector2(-5.4, 0.8), p + Vector2(5.4, 0.8), Color(0.06, 0.1, 0.11), 1.0)
		GARAGE: # a roof over a door that rolls up
			on.draw_colored_polygon(PackedVector2Array([p + Vector2(0, -5.8), p + Vector2(6.2, -2.0), p + Vector2(6.2, 5.2), p + Vector2(-6.2, 5.2), p + Vector2(-6.2, -2.0)]), col)
			on.draw_rect(Rect2(p + Vector2(-4.0, -0.8), Vector2(8.0, 6.0)), Color(0.06, 0.1, 0.11))
			for k in 3:
				on.draw_line(p + Vector2(-3.4, 0.6 + k * 1.7), p + Vector2(3.4, 0.6 + k * 1.7), col, 0.9)
		SPRAY: # a can of spray paint that is used
			on.draw_rect(Rect2(p + Vector2(-1.4, -1.4), Vector2(6.4, 7.4)), col)
			on.draw_colored_polygon(PackedVector2Array([p + Vector2(-1.4, -1.9), p + Vector2(0.0, -3.5), p + Vector2(3.6, -3.5), p + Vector2(5.0, -1.9)]), col)
			on.draw_rect(Rect2(p + Vector2(0.6, -6.0), Vector2(2.4, 2.1)), col)
			on.draw_rect(Rect2(p + Vector2(-1.4, 1.1), Vector2(6.4, 2.2)), Color(0.06, 0.1, 0.11))
			for q: Vector2 in [Vector2(-1.6, -5.0), Vector2(-3.8, -6.3), Vector2(-3.8, -4.9), Vector2(-3.8, -3.5), Vector2(-6.0, -7.0), Vector2(-6.0, -4.9), Vector2(-6.0, -2.8)]:
				on.draw_circle(p + q, 0.85, col)
		HOME:
			house(on, p, col, 1.0)
		BEACH: # an umbrella in the sand
			var top := PackedVector2Array()
			for k in 9:
				top.append(p + (Vector2.from_angle(-PI + PI * k / 8.0) * Vector2(6.4, 5.2)).rotated(0.28) + Vector2(0.4, -0.8))
			on.draw_colored_polygon(top, col)
			on.draw_line(p + Vector2(0.4, -0.8), p + Vector2(-1.4, 5.4), col, 1.5)
			on.draw_line(p + Vector2(-6.0, 5.6), p + Vector2(6.0, 5.6), col, 1.4)
		TAXI: # a car with a light on its roof and a band of checks
			on.draw_rect(Rect2(p + Vector2(-1.5, -5.8), Vector2(3.0, 1.7)), col)
			on.draw_colored_polygon(PackedVector2Array([p + Vector2(-2.9, -3.6), p + Vector2(2.4, -3.6), p + Vector2(4.2, -0.6), p + Vector2(6.4, 0.0), p + Vector2(6.4, 3.4), p + Vector2(-6.4, 3.4), p + Vector2(-6.4, -0.6), p + Vector2(-4.4, -0.6)]), col)
			var ink := Color(0.06, 0.1, 0.11)
			for k in 5:
				on.draw_rect(Rect2(p + Vector2(-5.4 + k * 2.3, 0.5 if k % 2 == 0 else 1.5), Vector2(1.3, 1.0)), ink)
			for x: float in [-3.6, 3.6]:
				on.draw_circle(p + Vector2(x, 3.6), 1.9, ink)
				on.draw_circle(p + Vector2(x, 3.6), 1.2, col)
		HEIST: # a bag of money, tied at the top
			var bag := PackedVector2Array([p + Vector2(-3.4, -6.2), p + Vector2(-1.1, -5.3), p + Vector2(1.1, -6.2), p + Vector2(3.4, -5.3), p + Vector2(1.9, -3.0)])
			for k in 11:
				bag.append(p + Vector2(0, 1.4) + Vector2.from_angle(-0.9 + k * (PI + 1.8) / 10.0) * Vector2(5.7, 4.7))
			bag.append(p + Vector2(-1.9, -3.0))
			on.draw_colored_polygon(bag, col)
			var ink := Color(0.06, 0.1, 0.11)
			on.draw_line(p + Vector2(-2.6, -2.9), p + Vector2(2.6, -2.9), ink, 0.9)
			on.draw_polyline(PackedVector2Array([p + Vector2(1.9, 0.1), p + Vector2(0.9, -0.7), p + Vector2(-0.9, -0.7), p + Vector2(-1.8, 0.2), p + Vector2(-0.9, 1.1), p + Vector2(0.9, 1.7), p + Vector2(1.8, 2.6), p + Vector2(0.9, 3.5), p + Vector2(-0.9, 3.5), p + Vector2(-1.9, 2.7)]), ink, 1.1)
			on.draw_line(p + Vector2(0, -1.7), p + Vector2(0, 4.5), ink, 0.9)
		ARMY: # a star
			on.draw_colored_polygon(star(p + Vector2(0, 0.4), 6.8), col)
		PLANES: # one from above
			on.draw_line(p + Vector2(0, -5.6), p + Vector2(0, 5.0), col, 2.2)
			on.draw_colored_polygon(PackedVector2Array([p + Vector2(0, -2.6), p + Vector2(6.0, 1.4), p + Vector2(6.0, 2.8), p + Vector2(0, 1.0), p + Vector2(-6.0, 2.8), p + Vector2(-6.0, 1.4)]), col)
			on.draw_colored_polygon(PackedVector2Array([p + Vector2(0, 2.8), p + Vector2(2.6, 4.8), p + Vector2(2.6, 5.8), p + Vector2(-2.6, 5.8), p + Vector2(-2.6, 4.8)]), col)


static var _chart_doors: Array[Array] = []
static var _fields := {}

## The airfields, and where on each of them stand the planes that one can take.
func _airfields() -> Dictionary:
	if _fields.is_empty():
		var isl := client.plan
		for r: Array in isl.runways:
			if r[0] == Fort.NAME: # that has a sign of its own, and its planes are not for everybody
				continue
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
	if turns and _by != Guide.ROAD: # all of a few kinds
		if _chart_doors.is_empty():
			for list: Array in [[_airfields().values(), PLANES], [_floats(), PLANES], [_harbors(true), BOATS], [_harbors(false), BOATS]]:
				for q: Vector3 in list[0]:
					_chart_doors.append([q, list[1], 0.0])
		return _chart_doors
	if _near_at == Vector2.INF or turns and here.distance_to(_near_at) > 100.0:
		_near_at = here
		_near.clear()
		var reach := size.length() / 0.26 + 100.0
		var tills := client.plan.tills
		for list: Array in [[tills[Rooms.PETROL], GAS, 0.19], [tills[Rooms.DINER], FOOD, 0.19], [tills[Rooms.BURGERS], FOOD, 0.19], [tills[Rooms.CLOTHES], SHIRT, 0.19], [tills[Rooms.HAIR], SCISSORS, 0.19], [client.plan.clinics, HOSPITAL, 0.1], [client.plan.stations, POLICE, 0.1], [tills[Rooms.GUNS], GUNS, 0.0], [tills[Rooms.GARAGE], GARAGE, 0.1], [tills[Rooms.MODS], SPRAY, 0.1], [_airfields().values(), PLANES, 0.0], [_floats(), PLANES, 0.35], [_harbors(true), BOATS, 0.1], [_harbors(false), BOATS, 0.35], [[Fort.middle()], ARMY, 0.0], [client.plan.beaches.map(func(b: Array) -> Vector3: return Vector3(b[1], 0.0, b[2])), BEACH, 0.0]]:
			for q: Vector3 in list[0]:
				if not turns or Vector2(q.x, q.z).distance_to(here) < reach:
					_near.append([q, list[1], list[2]])
		if not turns:
			for s in TaxiStops.all(client.plan):
				_near.append([s.at, TAXI, 0.0])
	return _near


static var _havens: Array[PackedVector3Array] = [] ## the middles of the marinas, and of where only a few boats lie

## Where many boats lie, or few: all berths with less than 90 metres from one to the next
## have one sign.
func _harbors(many: bool) -> PackedVector3Array:
	if _havens.is_empty():
		_havens = [PackedVector3Array(), PackedVector3Array()]
		for group in Desks.harbors(client.plan):
			var mid := Desks.middle(client.plan, group)
			_havens[0 if group.size() >= Desks.MARINA else 1].append(Vector3(mid.x, 0, mid.y))
	return _havens[0 if many else 1]


## Where a player is by now, as far as one knows.
func at_player(eid: int) -> Vector3:
	return client.place_of_player(eid)


## The taxi stop whose sign on the large map is under a place on it, or -1.
func stop_at(p: Vector2) -> int:
	var best := -1
	var least := 13.0
	var stops := TaxiStops.all(client.plan)
	for k in stops.size():
		var off := to_map(Vector2(stops[k].at.x, stops[k].at.z)).distance_to(p)
		if off < least:
			least = off
			best = k
	return best


## The player whose sign on the large map is under a place on it, or 0.
func player_at(p: Vector2) -> int:
	var best := 0
	var least := 15.0
	for eid: int in client.board:
		if eid != client.my_eid:
			var at := at_player(eid)
			var off := to_map(Vector2(at.x, at.z)).distance_to(p)
			if off < least:
				least = off
				best = eid
	return best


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
