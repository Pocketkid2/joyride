extends SceneTree
## Paints the island from above, 5 m to a dot, into world/island_picture.bin (a WebP
## under another name, so that the engine leaves it alone). The land on the horizon and
## the map are coloured by it. Run it with tools/world.sh after baking.

const SIZE := 2048

var _isl: Island
var _px := PackedByteArray()
var _glow := PackedFloat32Array()
var _rows: Array[PackedByteArray] = []
var _bush := MeshKit.hex(LandColours.BUSH)


func _init() -> void:
	create_timer(0.01).timeout.connect(quit)
	var t := Time.get_ticks_msec()
	_isl = Island.get_it()
	var st := Streets.get_it()
	_glow.resize(SIZE * SIZE)
	var per := Island.HALF * 2.0 / SIZE
	for e in _isl.edge_a.size():
		for l: Array in st.lamps_of(e):
			var p: Vector3 = l[0]
			var arm: Vector2 = l[1] # it reaches over the road
			var x := (p.x + arm.x * 1.5 + Island.HALF) / per
			var y := (p.z + arm.y * 1.5 + Island.HALF) / per
			for j in range(maxi(int(y) - 6, 0), mini(int(y) + 7, SIZE)):
				for i in range(maxi(int(x) - 6, 0), mini(int(x) + 7, SIZE)):
					var d := Vector2(i + 0.5 - x, j + 0.5 - y).length_squared()
					_glow[j * SIZE + i] += 0.85 * maxf(1.0 / (1.0 + d * per * per * 0.045) - 0.0714, 0.0)
	for p in st.masts: # and on the airport, see TileBuilder._masts
		for j in range(maxi(int((p.y + Island.HALF) / per) - 18, 0), mini(int((p.y + Island.HALF) / per) + 19, SIZE)):
			for i in range(maxi(int((p.x + Island.HALF) / per) - 18, 0), mini(int((p.x + Island.HALF) / per) + 19, SIZE)):
				var d2 := Vector2((i + 0.5) * per - Island.HALF, (j + 0.5) * per - Island.HALF).distance_squared_to(p)
				_glow[j * SIZE + i] += 1.1 * maxf(1.0 / (1.0 + d2 * 0.0009) - 0.1206, 0.0)
	_rows.resize(SIZE)
	var task := WorkerThreadPool.add_group_task(_row, SIZE)
	WorkerThreadPool.wait_for_group_task_completion(task)
	for r in _rows:
		_px.append_array(r)
	var img := Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_RGBA8, _px)
	var f := FileAccess.open("res://world/island_picture.bin", FileAccess.WRITE)
	f.store_buffer(img.save_webp_to_buffer(true, 0.86))
	print("picture of the island: %.1f MB in %.0f s" % [f.get_length() / 1e6, (Time.get_ticks_msec() - t) / 1000.0])
	f.close()
	if OS.has_environment("OUT"):
		img.convert(Image.FORMAT_RGB8)
		img.save_png(OS.get_environment("OUT") + "/picture.png")


## With the bushes on it, as in ground.gdshader.
func _grown(col: Color) -> Color:
	return col.lerp(_bush, col.a)


func _row(j: int) -> void:
	var out := PackedByteArray()
	out.resize(SIZE * 4)
	var per := Island.HALF * 2.0 / SIZE
	var road := MeshKit.hex("6e7174")
	var walk := MeshKit.hex("9a988f")
	var lot := MeshKit.hex("6d6f72")
	var track := MeshKit.hex("a48c66")
	var deep := MeshKit.hex("2f6f7f")
	var shallow := MeshKit.hex("79aca4")
	for i in SIZE:
		var sum := Color(0, 0, 0)
		for q in 4:
			var x := (i + 0.25 + 0.5 * (q & 1)) * per - Island.HALF
			var z := (j + 0.25 + 0.5 * (q >> 1)) * per - Island.HALF
			var g := _isl.ground(x, z)
			var col: Color
			match int(g.y):
				Island.ROAD:
					col = road
				Island.PAVING:
					col = walk
				Island.LOT when LandColours.is_tarmac(_isl.use_at(x, z)):
					col = LandColours.tarmac(_isl.use_at(x, z))
				Island.LOT when _isl.lot_at(x, z) != null:
					col = lot
				Island.WATER:
					col = shallow.lerp(deep, clampf((Island.WATER_Y - g.x) / 14.0, 0.0, 1.0))
				_:
					var e := 6.0
					var up := Vector3(_isl.land_y(x - e, z) - _isl.land_y(x + e, z), 2.0 * e, _isl.land_y(x, z - e) - _isl.land_y(x, z + e)).normalized().y
					col = track if g.y == Island.DIRT and _isl.use_at(x, z) not in [Island.BARE, Island.AIRSTRIP] else _grown(LandColours.at(_isl, x, z, up))
			sum += col * 0.25
		out[i * 4] = clampi(roundi(sum.r * 255.0), 0, 255)
		out[i * 4 + 1] = clampi(roundi(sum.g * 255.0), 0, 255)
		out[i * 4 + 2] = clampi(roundi(sum.b * 255.0), 0, 255)
		out[i * 4 + 3] = 255 - clampi(roundi(minf(_glow[j * SIZE + i], 1.0) * 255.0), 0, 254)
	_rows[j] = out
