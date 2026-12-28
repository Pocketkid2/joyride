class_name RoadMap
extends RefCounted
## The roads of the island as flat shapes, for the maps. The picture of the island
## under them is coarse, 5 m to a dot; these stay sharp however near one looks.

const SQUARE := 512.0
## What a road looks like, by class.
const COLOURS: Array[Color] = [Color("f0b558"), Color("e3b87a"), Color("f4efe2"), Color("d9d8d0"), Color("c9cac4"), Color("ece2c4"), Color("b39a72"), Color("b7a888")]
const RUNWAY := Color("6f777c")
const AIRSTRIP := Color("dcc79c")
const ORDER: Array[int] = [6, 7, 4, 3, 5, 2, 1, 0] ## the big ones on top

## Those that are still drawn with the whole island on the screen, and how wide.
const MAIN := {Island.RURAL: 15.0, Island.AVENUE: 13.0, Island.HIGHWAY: 25.0}

static var _shapes := {} ## square -> ArrayMesh, in metres
static var _main: ArrayMesh
static var _freeways: ArrayMesh


static func forget() -> void:
	_shapes.clear()
	_main = null
	_freeways = null


## All of it, made the first time somebody asks.
static func shapes() -> Dictionary:
	if _shapes.is_empty():
		var at := _trace(ORDER, {}, SQUARE, 0.7)
		for key: Vector2i in at:
			_shapes[key] = _mesh(at[key])
	return _shapes


## The main roads alone, wide and in one piece.
static func main() -> ArrayMesh:
	if _main == null:
		_main = _mesh(_trace(MAIN.keys(), MAIN, 1e6, 5.0).values().reduce(func(a: Array, b: Array) -> Array:
			a[0].append_array(b[0])
			a[1].append_array(b[1])
			return a))
	return _main


## What a pilot can make out of them.
static func freeways() -> ArrayMesh:
	if _freeways == null:
		_freeways = _mesh(_trace([Island.HIGHWAY], {Island.HIGHWAY: 34.0}, 1e6, 5.0).values()[0])
	return _freeways


static func _mesh(from: Array) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = from[0]
	arrays[Mesh.ARRAY_COLOR] = from[1]
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return m


## Square -> [points, colours]. `off` is how many metres a line may be beside the road.
static func _trace(classes: Array, widths: Dictionary, square: float, off: float) -> Dictionary:
	var isl := Island.get_it()
	var at := {}
	for r: Array in isl.runways: # they come first, so that no road is hidden by one
		var half := Vector2(r[3], r[4])
		var long := Vector2(half.x, 0) if half.x > half.y else Vector2(0, half.y)
		var across := half - long
		var pieces := maxi(ceili(long.length() * 2.0 / 256.0), 1)
		for k in pieces:
			var a := Vector2(r[1], r[2]) + long * (2.0 * k / pieces - 1.0)
			var b := a + long * 2.0 / pieces
			_piece(at, square, a, b, across, RUNWAY if r[5] else AIRSTRIP)
	for cls: int in classes:
		var half: float = widths.get(cls, Island.ROAD_HALF[cls] + 0.8)
		for e in isl.edge_a.size():
			if isl.edge_cls[e] != cls:
				continue
			var p := isl.edge_first[e]
			var end := isl.edge_first[e + 1] - 1
			var a := Vector2(isl.pt_x[p], isl.pt_z[p])
			while p < end:
				# As far as it goes nearly straight.
				var q := p + 1
				var dir := (Vector2(isl.pt_x[q], isl.pt_z[q]) - a).normalized()
				while q < end:
					var n := Vector2(isl.pt_x[q + 1], isl.pt_z[q + 1])
					if absf(dir.cross(n - a)) > off or a.distance_to(n) > 260.0:
						break
					q += 1
				var b := Vector2(isl.pt_x[q], isl.pt_z[q])
				var d := (b - a).normalized()
				var side := d.orthogonal() * half
				_piece(at, square, a - d * half * 0.35, b + d * half * 0.35, side, COLOURS[cls])
				a = b
				p = q
	return at


static func _piece(at: Dictionary, square: float, a: Vector2, b: Vector2, side: Vector2, col: Color) -> void:
	var key := Vector2i(floori((a.x + b.x) * 0.5 / square), floori((a.y + b.y) * 0.5 / square))
	if not at.has(key):
		at[key] = [PackedVector2Array(), PackedColorArray()]
	at[key][0].append_array(PackedVector2Array([a - side, a + side, b + side, a - side, b + side, b - side]))
	for k in 6:
		at[key][1].append(col)
