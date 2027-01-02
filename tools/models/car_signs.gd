extends RefCounted
## What is written on cars: license plates, no two in a street the same, the lettering of the police,
## of taxis, ambulances and movers, and what one sees on a dashboard. All of it goes on one picture.

const SIZE := 1024
const PLATES := Vector2i(6, 6) ## so many of them beside and above each other, see car.gdshader
const OWN := Vector2(128, 64) ## pixels for one

const PLACES := {
	plates = Rect2(0, 0, 128, 64), # the first of them: the shader finds the others
	gauges = Rect2(768, 0, 256, 96),
	screen = Rect2(768, 96, 256, 144),
	taxi_sign = Rect2(768, 240, 256, 80),
	taxi_light = Rect2(768, 320, 128, 64),
	police = Rect2(0, 384, 512, 128),
	police_rear = Rect2(512, 384, 256, 64),
	police_number = Rect2(512, 448, 256, 64),
	police_star = Rect2(768, 384, 128, 128),
	taxi = Rect2(0, 512, 512, 128),
	checker = Rect2(512, 512, 512, 32),
	life = Rect2(512, 544, 96, 96),
	ambulance = Rect2(0, 640, 512, 80),
	ambulance_front = Rect2(512, 640, 512, 80), # mirrored, for whoever sees it in a mirror
	emergency = Rect2(0, 720, 512, 64),
	secure = Rect2(512, 720, 512, 104),
	movers = Rect2(0, 832, 1024, 192),
}


## Where a place is on the picture, `share` going from its upper left corner to the lower right one.
static func at(what: String, share: Vector2) -> Vector2:
	var r: Rect2 = PLACES[what]
	return (r.position + share.clamp(Vector2(0.006, 0.01), Vector2(0.994, 0.99)) * r.size) / SIZE


static func draw(tree: SceneTree) -> Image:
	var port := SubViewport.new()
	port.size = Vector2i(SIZE, SIZE)
	port.transparent_bg = false
	port.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	tree.root.add_child(port)
	var sheet := Board.new()
	sheet.size = Vector2(SIZE, SIZE)
	port.add_child(sheet)
	for again in 4:
		await tree.process_frame
	RenderingServer.force_draw()
	var img := port.get_texture().get_image()
	img.convert(Image.FORMAT_RGBA8)
	for y in SIZE: # what one could see through says how much of it is metal
		for x in SIZE:
			var c := img.get_pixel(x, y)
			img.set_pixel(x, y, Color(c.r, c.g, c.b, 0.0))
	port.queue_free()
	return img


class Board extends Control:
	var bold: FontVariation
	var wide: FontVariation
	var _turned := Transform2D.IDENTITY

	func _draw() -> void:
		bold = FontVariation.new()
		bold.base_font = ThemeDB.fallback_font
		bold.variation_embolden = 1.1
		wide = FontVariation.new()
		wide.base_font = ThemeDB.fallback_font
		wide.variation_embolden = 1.5
		wide.spacing_glyph = 3
		draw_rect(Rect2(0, 0, SIZE, SIZE), Color("808080"))
		_plates()
		_gauges()
		_screen()
		var ink := Color("15161a")
		_say("taxi_sign", "TAXI", Color("15161a"), Color("ffe9a0"), 66, wide)
		_say("taxi_light", "TAXI", Color("15161a"), Color("fff2c0"), 40, wide)
		_say("police", "POLICE", Color("10264e"), Color.WHITE, 104, wide)
		_say("police_rear", "POLICE", Color("e9ecef"), Color("15161a"), 46, wide)
		_say("police_number", "417", Color("10264e"), Color.WHITE, 50, wide)
		_shield(PLACES.police_star)
		_say("taxi", "TAXI", ink, Color.WHITE, 92, wide, Rect2(0, 0, 300, 128))
		_write("555-0147", ink, 40, bold, Rect2(300, 512 + 20, 200, 50))
		_write("$3.50 START  $2.75 / MI", ink, 15, bold, Rect2(300, 512 + 70, 200, 30))
		_checker(PLACES.checker)
		_star_of_life(PLACES.life)
		_say("ambulance", "AMBULANCE", Color("b01217"), Color.WHITE, 66, wide)
		_turned = Transform2D(Vector2(-1, 0), Vector2(0, 1), Vector2(1536, 0))
		draw_set_transform_matrix(_turned)
		_say("ambulance_front", "AMBULANCE", Color("b01217"), Color.WHITE, 66, wide)
		_turned = Transform2D.IDENTITY
		draw_set_transform_matrix(_turned)
		_say("emergency", "ISLAND EMERGENCY SERVICE", Color("123a86"), Color.WHITE, 30, bold)
		_say("secure", "GRANITE SECURITY", Color("23313a"), Color.WHITE, 46, bold)
		_movers(PLACES.movers)

	func _say(where: String, text: String, ink: Color, ground: Color, size_: int, font: Font, part := Rect2()) -> void:
		var r: Rect2 = PLACES[where]
		draw_rect(r, ground)
		_write(text, ink, size_, font, r if part == Rect2() else Rect2(r.position + part.position, part.size))

	func _write(text: String, ink: Color, size_: int, font: Font, r: Rect2) -> void:
		var broad := 1.2 if font == wide else 1.0
		var long := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_) * Vector2(broad, 1)
		while long.x > r.size.x * 0.97 and size_ > 6:
			size_ -= 1
			long = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_) * Vector2(broad, 1)
		var up := font.get_ascent(size_)
		var down := font.get_descent(size_)
		draw_set_transform_matrix(_turned * Transform2D(Vector2(broad, 0), Vector2(0, 1), r.position + Vector2((r.size.x - long.x) * 0.5, (r.size.y + up - down) * 0.5 - size_ * 0.02)))
		draw_string(font, Vector2.ZERO, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_, ink)
		draw_set_transform_matrix(_turned)

	func _plates() -> void:
		var rng := RandomNumberGenerator.new()
		rng.seed = 20
		const LETTERS := "ABCDEFGHJKLMNPRSTUVWXYZ"
		for k in PLATES.x * PLATES.y:
			var r := Rect2(Vector2(k % PLATES.x, k / PLATES.x) * OWN, OWN)
			draw_rect(r, Color("f4f3ec"))
			var tone := Color("24407e") if k % 5 != 2 else Color("8b2a22")
			draw_rect(Rect2(r.position, Vector2(OWN.x, 13)), Color("d5dfea") if k % 5 != 2 else Color("efdcb8"))
			_write("THE ISLAND", tone, 10, bold, Rect2(r.position, Vector2(OWN.x, 14)))
			var text := str(rng.randi_range(1, 9))
			for i in 3:
				text += LETTERS[rng.randi_range(0, LETTERS.length() - 1)]
			text += "%03d" % rng.randi_range(100, 999)
			_write(text, tone, 30, bold, Rect2(r.position + Vector2(3, 12), OWN - Vector2(6, 18)))
			draw_rect(r.grow(-1.0), Color("b9bbb8"), false, 2.0)
			for x: float in [18.0, OWN.x - 18.0]:
				draw_circle(r.position + Vector2(x, 6), 2.0, Color("70757a"))

	func _gauges() -> void:
		var r: Rect2 = PLACES.gauges
		draw_rect(r, Color("07090b"))
		for k in 2:
			var mid := r.position + Vector2(62 + k * 132, 50)
			draw_arc(mid, 38, PI * 0.78, PI * 2.22, 40, Color("8fa4b2"), 2.0, true)
			for i in 9:
				var d := Vector2.from_angle(lerpf(PI * 0.78, PI * 2.22, i / 8.0))
				draw_line(mid + d * 31, mid + d * 37, Color("e6edf2"), 2.0, true)
			draw_line(mid, mid + Vector2.from_angle(PI * (0.8 if k == 0 else 0.95)) * 30, Color("e0482c"), 3.0, true)
			draw_circle(mid, 5, Color("3a4046"))
		_write("72°", Color("9fc3d6"), 16, bold, Rect2(r.position + Vector2(100, 12), Vector2(56, 22)))
		_write("P", Color("dfe8ee"), 24, bold, Rect2(r.position + Vector2(100, 40), Vector2(56, 30)))

	func _screen() -> void:
		var r: Rect2 = PLACES.screen
		draw_rect(r, Color("18222b"))
		for k in 5:
			draw_line(r.position + Vector2(0, 20 + k * 27), r.position + Vector2(r.size.x, 8 + k * 31), Color("2d3e4c"), 4.0, true)
		for k in 6:
			draw_line(r.position + Vector2(18 + k * 42, 0), r.position + Vector2(30 + k * 40, r.size.y), Color("2d3e4c"), 4.0, true)
		draw_polyline(PackedVector2Array([r.position + Vector2(60, 143), r.position + Vector2(68, 82), r.position + Vector2(150, 76), r.position + Vector2(158, 2)]), Color("3f8fd8"), 6.0, true)
		draw_circle(r.position + Vector2(66, 100), 7, Color("f2f6f8"))
		draw_rect(Rect2(r.position + Vector2(0, 122), Vector2(256, 22)), Color("0c1115"))
		for k in 5:
			draw_circle(r.position + Vector2(28 + k * 50, 133), 6, [Color("57a86b"), Color("c8574a"), Color("d3a13d"), Color("4f86c0"), Color("9aa4ab")][k])

	func _shield(r: Rect2) -> void:
		draw_rect(r, Color.WHITE)
		var mid := r.get_center()
		var p := PackedVector2Array()
		for k in 14:
			p.append(mid + Vector2.from_angle(k * TAU / 14 - PI / 2) * (58 if k % 2 == 0 else 38))
		draw_colored_polygon(p, Color("c49a35"))
		draw_circle(mid, 30, Color("10264e"))
		draw_arc(mid, 30, 0, TAU, 40, Color("f0e2b4"), 2.0, true)
		_write("IPD", Color("f0e2b4"), 24, bold, Rect2(mid - Vector2(28, 14), Vector2(56, 28)))

	func _checker(r: Rect2) -> void:
		draw_rect(r, Color.WHITE)
		for k in 32:
			draw_rect(Rect2(r.position + Vector2(k * 16, 0 if k % 2 == 0 else 16), Vector2(16, 16)), Color("15161a"))

	func _star_of_life(r: Rect2) -> void:
		draw_rect(r, Color.WHITE)
		for k in 3:
			draw_set_transform(r.get_center(), k * PI / 3.0)
			draw_rect(Rect2(-9, -42, 18, 84), Color("123a86"))
		draw_set_transform(Vector2.ZERO)

	func _movers(r: Rect2) -> void:
		draw_rect(r, Color.WHITE)
		draw_rect(Rect2(r.position + Vector2(0, 150), Vector2(r.size.x, 14)), Color("1f6f8b"))
		draw_rect(Rect2(r.position + Vector2(0, 170), Vector2(r.size.x, 7)), Color("d9822b"))
		_write("SANDPIPER", Color("1f6f8b"), 104, wide, Rect2(r.position + Vector2(20, 0), Vector2(r.size.x - 40, 104)))
		_write("MOVING & STORAGE    555-0182", Color("33393b"), 38, bold, Rect2(r.position + Vector2(20, 98), Vector2(r.size.x - 40, 46)))
