extends RefCounted
## A quick picture of what has been made so far, for whoever changes the maker.


static func land(l: RefCounted, path: String, net: RefCounted = null) -> void:
	var n: int = l.N
	var img := Image.create_empty(n, n, false, Image.FORMAT_RGB8)
	for j in n:
		for i in n:
			var y: float = l.at(i, j)
			var col := Color("1c4a5a").lerp(Color("0f2c3a"), clampf(-y / 26.0, 0.0, 1.0))
			if y > l.SEA:
				col = Color("d8c89a").lerp(Color("7f9a5c"), clampf((y - 1.0) / 6.0, 0.0, 1.0)).lerp(Color("a89a78"), clampf((y - 60.0) / 180.0, 0.0, 1.0)).lerp(Color("f0ece4"), clampf((y - 260.0) / 240.0, 0.0, 1.0))
				var light: float = clampf(0.85 + (l.at(i + 1, j + 1) - l.at(i - 1, j - 1)) * -0.03, 0.35, 1.3)
				col = Color(col.r * light, col.g * light, col.b * light)
			img.set_pixel(i, j, col)
	img.resize(n * 2, n * 2, Image.INTERPOLATE_BILINEAR)
	if net != null:
		net.paint(img, l.HALF, 2.0 / l.STEP)
	img.save_png(path)


## A part of it, larger: `lo` is the north-west corner, `px` the pixels a metre gets.
static func part(l: RefCounted, path: String, net: RefCounted, lo: Vector2, size: Vector2, px: float, region := PackedInt32Array()) -> void:
	var img := Image.create_empty(int(size.x * px), int(size.y * px), false, Image.FORMAT_RGB8)
	for y in img.get_height():
		for x in img.get_width():
			var p := lo + Vector2(x, y) / px
			var h: float = l.height(p.x, p.y)
			var c := Color(0.12, 0.28, 0.36)
			if h > 0.0:
				var g: Vector2 = l.slope(p.x, p.y, 8.0)
				var light := clampf(0.62 + (g.x + g.y) * 0.9, 0.25, 1.0)
				c = Color(0.33, 0.38, 0.28)
				if not region.is_empty():
					var r := region[clampi(int((p.y + 5120.0) / 16.0), 0, 639) * 640 + clampi(int((p.x + 5120.0) / 16.0), 0, 639)]
					if r >= 0:
						c = Color.from_hsv(fmod(r * 0.381, 1.0), 0.4, 0.42)
				c *= light
			img.set_pixel(x, y, c)
	var cols: Array[Color] = [Color("ff5a3c"), Color("ffa63c"), Color("ffe08a"), Color("f4f4f4"), Color("cfd6e0"), Color("ffd0ff"), Color("b07a48"), Color("60e0ff")]
	for e: RefCounted in net.edges:
		if e.gone:
			continue
		var half: float = net.HALF[e.cls]
		for k in e.pts.size() - 1:
			var d: float = e.pts[k].distance_to(e.pts[k + 1])
			var s := 0.0
			while s < d:
				var q: Vector2 = (e.pts[k].lerp(e.pts[k + 1], s / d) - lo) * px
				var w := maxi(int(half * 2.0 * px), 1)
				var box := Rect2i(Vector2i(q) - Vector2i(w, w) / 2, Vector2i(w, w)).intersection(Rect2i(Vector2i.ZERO, img.get_size()))
				if box.has_area():
					img.fill_rect(box, cols[e.cls])
				s += 1.0 / px
	img.save_png(path)


## The finished thing from above, with all that stands on it.
static func from_above(isl: RefCounted, path: String, mid: Vector2, size: Vector2i, px: float) -> void:
	var img := Image.create_empty(size.x, size.y, false, Image.FORMAT_RGB8)
	var kinds: Array[Color] = [Color("4a4e52"), Color("b9b5a8"), Color("a09c90"), Color("7d8f55"), Color("2f5d70"), Color("dcc995"), Color("9a7c55")]
	var uses := {5: Color("4d6b3a"), 6: Color("6d7040"), 7: Color("d8c8a8"), 8: Color("b8a555"), 9: Color("8fa04c"), 10: Color("a5803f"), 3: Color("79a052"), 4: Color("6a9a4a"), 2: Color("c2aa62"), 15: Color("9a9a78"), 16: Color("3f6048"), 17: Color("86b85a"), 18: Color("a59566"), 19: Color("3c4044"), 20: Color("565a5c"), 21: Color("a9a69c"), 22: Color("c2a67c")}
	var lo := mid - Vector2(size) / px * 0.5
	for y in size.y:
		for x in size.x:
			var p := lo + Vector2(x, y) / px
			var g: Vector2 = isl.ground(p.x, p.y)
			var c: Color = kinds[int(g.y)]
			if g.y == 3.0 or isl.use_at(p.x, p.y) in [19, 20, 21, 22]:
				c = uses.get(isl.use_at(p.x, p.y), c)
			var g2: float = isl.land_y(p.x + 6.0, p.y + 6.0) - isl.land_y(p.x - 6.0, p.y - 6.0)
			if g.y != 4.0:
				c *= clampf(0.95 + g2 * 0.05, 0.45, 1.3)
			img.set_pixel(x, y, c)
	var obs: Array[Color] = [Color("e8ecf2"), Color("d8b08a"), Color("c8553d"), Color("8a4a3c"), Color("e0c040"), Color("8898a8"), Color("3f7fbf"), Color("a02c20"), Color("d0d0d0"), Color("e8e8e8"), Color("d8e0d0"), Color("ffffff"), Color("f0f0ff"), Color("ff3020"), Color("ffff60"), Color("202020"), Color("ff40ff"), Color("ff8000"), Color("c0c0c0"), Color("80c0ff"), Color("1f4a1a"), Color("ff50a0"), Color("6080ff"), Color("b04a30"), Color("ffcc00"), Color("8f98a0"), Color("e8b070"), Color("d06030")]
	for o: int in isl.ob_x.size():
		var at := Vector2(isl.ob_x[o], isl.ob_z[o])
		var r := Vector2(isl.ob_hx[o], isl.ob_hz[o]).length()
		if at.x + r < lo.x or at.y + r < lo.y or at.x - r > lo.x + size.x / px or at.y - r > lo.y + size.y / px:
			continue
		var c := Vector2(isl.ob_c[o], isl.ob_s[o])
		for y in range(maxi(int((at.y - r - lo.y) * px), 0), mini(int((at.y + r - lo.y) * px) + 1, size.y)):
			for x in range(maxi(int((at.x - r - lo.x) * px), 0), mini(int((at.x + r - lo.x) * px) + 1, size.x)):
				var d := lo + Vector2(x, y) / px - at
				var lx := d.dot(c)
				var lz := c.cross(d)
				if absf(lx) <= isl.ob_hx[o] and absf(lz) <= isl.ob_hz[o]:
					var edge: bool = minf(isl.ob_hx[o] - absf(lx), isl.ob_hz[o] - absf(lz)) < 0.8 and isl.ob_hz[o] > 1.5
					img.set_pixel(x, y, obs[isl.ob_kind[o]] * (0.7 if edge else 1.0))
	for cz in range(int((lo.y + 5120.0) / 32.0), int((lo.y + size.y / px + 5120.0) / 32.0) + 1):
		for cx in range(int((lo.x + 5120.0) / 32.0), int((lo.x + size.x / px + 5120.0) / 32.0) + 1):
			var t: PackedFloat32Array = isl.trees_in(cz * 320 + cx)
			for q in range(0, t.size(), 5):
				var p := (Vector2(t[q], t[q + 1]) - lo) * px
				var r := maxi(int((1.0 if t[q + 4] == 6.0 else 2.2) * px), 1)
				for y in range(-r, r + 1):
					for x in range(-r, r + 1):
						var a := Vector2i(p) + Vector2i(x, y)
						if x * x + y * y <= r * r and a.x >= 0 and a.y >= 0 and a.x < size.x and a.y < size.y:
							img.set_pixelv(a, Color("2f5a2a") if t[q + 4] != 6.0 else Color("55702f"))
	# Airfields: the lines on the ground, and which way planes and parked cars look.
	var box := Rect2(Vector2.ZERO, size)
	var draw := func(from: Vector2, to: Vector2, col: Color) -> void:
		var many := maxi(int(from.distance_to(to) * px * 1.5), 1)
		for k in many + 1:
			var q := (from.lerp(to, float(k) / many) - lo) * px
			if box.has_point(q):
				img.set_pixelv(Vector2i(q), col)
	for k in range(0, isl.paint.size(), 6):
		draw.call(Vector2(isl.paint[k + 1], isl.paint[k + 2]), Vector2(isl.paint[k + 3], isl.paint[k + 4]), [Color.YELLOW, Color.WHITE, Color.RED][int(isl.paint[k])])
	for s: Vector3 in isl.stands:
		var on := Vector2(-sin(s.z), -cos(s.z))
		draw.call(Vector2(s.x, s.y) - on * 5.0, Vector2(s.x, s.y) + on * 5.0, Color.MAGENTA)
		draw.call(Vector2(s.x, s.y) - on.orthogonal() * 5.0, Vector2(s.x, s.y) + on.orthogonal() * 5.0, Color.MAGENTA)
	img.save_png(path)
