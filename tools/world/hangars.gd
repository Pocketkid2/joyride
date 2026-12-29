extends SceneTree
## The open hangars of the small airfields are put up before the roads are planned, so that one
## may end up beside a road that takes a corner of it, and bake.gd then leaves out the walls
## that would stand in the way. This moves such a hangar whichever way is shortest,
## until it is clear of the road, and gives it its walls back. Runs after bake.gd.

const CLEAR := 1.6 ## metres it keeps from the edge of a road


func _init() -> void:
	var isl := Island.get_it()
	var moved := 0
	for o in isl.ob_x.size():
		if isl.ob_kind[o] != Island.OB_FIELD or isl.ob_look[o] & 15 != FieldKit.HANGAR or isl.ob_look[o] & HouseKit.FLIP != 0:
			continue
		var gone := false
		for w in range(o - 3, o):
			gone = gone or isl.ob_y1[w] < isl.ob_y0[o] - 1.0
		if not gone:
			continue
		var front := Vector2(isl.ob_s[o], -isl.ob_c[o])
		var side := Vector2(isl.ob_c[o], isl.ob_s[o])
		var by := Vector2.INF
		for a in range(-24, 49):
			for b in range(-24, 25):
				var to := front * a * 0.25 + side * b * 0.25
				if to.length() < by.length() and _clear(isl, o, to):
					by = to
		if by == Vector2.INF:
			print("Hangar at %.0f, %.0f: no better place" % [isl.ob_x[o], isl.ob_z[o]])
			continue
		for w in range(o - 3, o + 1):
			isl.ob_x[w] += by.x
			isl.ob_z[w] += by.y
			if w < o:
				isl.ob_y0[w] = isl.land_y(isl.ob_x[o] + by.x, isl.ob_z[o] + by.y) - 0.6
				isl.ob_y1[w] = isl.ob_y0[o]
		moved += 1
		print("Hangar at %.0f, %.0f: moved by %.2f m" % [isl.ob_x[o], isl.ob_z[o], by.length()])
	if moved > 0:
		var f := FileAccess.open(Island.FILE, FileAccess.READ)
		var size := f.get_32()
		var all: Dictionary = bytes_to_var(f.get_buffer(f.get_length() - 4).decompress(size, FileAccess.COMPRESSION_ZSTD))
		f.close()
		var n: int = all.ob_x.size() # what Island adds to them when it is read stays out
		all.ob_x = isl.ob_x.slice(0, n)
		all.ob_z = isl.ob_z.slice(0, n)
		all.ob_y0 = isl.ob_y0.slice(0, n)
		all.ob_y1 = isl.ob_y1.slice(0, n)
		var raw := var_to_bytes(all)
		f = FileAccess.open(Island.FILE, FileAccess.WRITE)
		f.store_32(raw.size())
		f.store_buffer(raw.compress(FileAccess.COMPRESSION_ZSTD))
		f.close()
	quit()


func _clear(isl: Island, o: int, off: Vector2) -> bool:
	for a in range(-4, 5):
		for b in range(-4, 5):
			var x := a / 4.0 * (isl.ob_hx[o] + CLEAR)
			var z := b / 4.0 * (isl.ob_hz[o] + CLEAR)
			var p := Vector2(isl.ob_x[o] + x * isl.ob_c[o] - z * isl.ob_s[o], isl.ob_z[o] + x * isl.ob_s[o] + z * isl.ob_c[o]) + off
			if isl.road_room(p.x, p.y) < 0.0:
				return false
	return true
