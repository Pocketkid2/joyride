extends RefCounted
## For small changes to an island that is already built: adds boxes to it, and writes only what
## is new into the file. What Island works out when it reads that stays out of it.

var isl: Island
var all: Dictionary ## what is in the file
var changed := false


func _init(p_isl: Island) -> void:
	isl = p_isl
	var f := FileAccess.open(Island.FILE, FileAccess.READ)
	var size := f.get_32()
	all = bytes_to_var(f.get_buffer(f.get_length() - 4).decompress(size, FileAccess.COMPRESSION_ZSTD))
	f.close()


func save() -> void:
	if not changed:
		return
	var raw := var_to_bytes(all)
	var f := FileAccess.open(Island.FILE, FileAccess.WRITE)
	f.store_32(raw.size())
	f.store_buffer(raw.compress(FileAccess.COMPRESSION_ZSTD))
	f.close()


## The same box in the file and on the island at hand, so that the next one sees it.
func add(kind: int, at: Vector2, hx: float, hz: float, ax: Vector2, y0: float, y1: float, look := 0) -> void:
	changed = true
	var row := {"ob_kind": kind, "ob_x": roundf(at.x * 32.0) / 32.0, "ob_z": roundf(at.y * 32.0) / 32.0, "ob_hx": roundf(hx * 32.0) / 32.0, "ob_hz": roundf(hz * 32.0) / 32.0,
			"ob_c": ax.x, "ob_s": ax.y, "ob_y0": roundf(y0 * 16.0) / 16.0, "ob_y1": roundf(y1 * 16.0) / 16.0, "ob_look": look}
	for key: String in row:
		var list: Variant = all[key] # packed arrays in a dictionary are copies
		list.append(row[key])
		all[key] = list
		var here: Variant = isl.get(key)
		here.append(row[key])
		isl.set(key, here)
	isl._index(isl.ob_x.size() - 1)


## Whether a box stands there on level ground with nothing in its way: no road, not one on a
## bridge either, no building and no tree.
func fits(at: Vector2, hx: float, hz: float, ax: Vector2, room: float, y: float) -> bool:
	var side := Vector2(-ax.y, ax.x)
	for a in range(-4, 5):
		for b in range(-4, 5):
			var p := at + ax * (a / 4.0 * (hx + room)) + side * (b / 4.0 * (hz + room))
			if isl.road_room(p.x, p.y) < 0.05 or absf(isl.ground(p.x, p.y, y + 1.0).x - y) > 0.35:
				return false
	var far := Vector2(hx, hz).length() + room
	for o in isl.ob_x.size():
		if isl.ob_kind[o] == Island.OB_STEPS or isl.ob_y1[o] < y - 1.0:
			continue
		var d := Vector2(isl.ob_x[o], isl.ob_z[o]) - at
		if d.length() > far + isl.ob_hx[o] + isl.ob_hz[o]:
			continue
		var bx := Vector2(isl.ob_c[o], isl.ob_s[o])
		var c := absf(ax.dot(bx))
		var s := absf(ax.cross(bx))
		if absf(d.dot(ax)) < hx + room + isl.ob_hx[o] * c + isl.ob_hz[o] * s and absf(ax.cross(d)) < hz + room + isl.ob_hx[o] * s + isl.ob_hz[o] * c:
			return false
	for t in isl.tree_x.size():
		var d := Vector2(isl.tree_x[t], isl.tree_z[t]) - at
		if absf(d.dot(ax)) < hx + room + 1.0 and absf(ax.cross(d)) < hz + room + 1.0:
			return false
	return true
