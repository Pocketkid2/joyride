class_name CarKit
extends RefCounted
## The twenty cars as one sees them. tools/models draws them after the measures in car_list.gd there,
## and puts all of them into one file here.
##
## Each is there four times: for close by, with everything one could look into; the same with a third of
## the corners; a hull with pictures of the car on it for further off; and a plainer one of those for
## the cars that stand about in the distance, many of which go into one mesh.
##
## How a car is measured is in CarShape.

## What a face belongs to. FOLK are the people in it: which seat is the second number. LIVERY is
## painted once and for all, PICTURE is a hull with a picture on it, PLATE a license plate.
enum { FIXED, PAINT, GLASS, HEAD, TAIL, WHEEL, SIREN_L, SIREN_R, FOLK, LIVERY, PICTURE, PLATE }
enum { NEAR, MID, FAR }

const FILE := "res://client/models/cars.bin"
const FROM: Array[float] = [22.0, 60.0] ## metres from which the second and the third will do
## Who sits where in cars nobody plays in: whether that is a woman, what they wear above, and their hair.
const FOLK_LOOKS: Array[Array] = [[0, Outfit.TEE, Outfit.SHORT], [1, Outfit.TEE, Outfit.LONG], [0, Outfit.SHIRT, Outfit.SHAVED], [1, Outfit.SHIRT, Outfit.TAIL]]

static var _all := {} ## what is in the file: `cars`, each with near, mid, far and toy as arrays
static var _pictures := {} ## the pictures out of it, until the graphics card has them; not for threads
static var _meshes := {} ## by model, level and whether somebody is in it
static var _dressed := -1 ## for which Settings.real_cars the materials have their pictures


## Everything but what the threads build the streets from goes: the materials are new after that.
static func forget() -> void:
	_meshes.clear()
	_dressed = -1


## One car. Those that somebody sits in have a mesh of their own, as most near by stand parked.
static func mesh(m: int, level: int, manned := false) -> ArrayMesh:
	manned = manned and level != FAR
	if _dressed != int(Settings.real_cars):
		_dress()
	var key := m * 8 + level * 2 + int(manned)
	if not _meshes.has(key):
		var parts: Array = read().cars[m][["near", "mid", "far"][level]]
		var car: Array = parts[0]
		if manned:
			car = car.duplicate()
			for seat in CarDB.SEATS[m]:
				_seat(car, m, seat)
		var made := ArrayMesh.new()
		for s in parts.size():
			var a: Array = car if s == 0 else parts[s]
			if not (a[Mesh.ARRAY_INDEX] as PackedInt32Array).is_empty():
				made.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
				made.surface_set_material(s, Looks.material("car" if s == 0 else "glass"))
		_meshes[key] = made
	return _meshes[key]


static func near(m: int, manned := false) -> ArrayMesh:
	return mesh(m, NEAR, manned)


static func far(m: int) -> ArrayMesh:
	return mesh(m, FAR)


## Which of them it is at a distance. One that is on the edge does not go to and fro.
static func level_at(off: float, was: int) -> int:
	var level := NEAR if Settings.real_cars else MID
	for k in range(level, FAR):
		if off > FROM[k] * (0.92 if was > k else 1.0):
			level = k + 1
	return level


## The plainest one as bare arrays: the cars parked in the distance are put together to one mesh by
## the threads that build the streets.
static func toy(m: int) -> Array:
	return _all.cars[m].toy[0]


## Before any thread asks for one.
static func prepare() -> void:
	read()


static func read() -> Dictionary:
	if _all.is_empty():
		_all = _open()
		_pictures = {layers = _all.layers, afar = _all.afar}
		_all.erase("layers")
		_all.erase("afar")
	return _all


static func _open() -> Dictionary:
	var f := FileAccess.open(FILE, FileAccess.READ)
	var size := f.get_32()
	return bytes_to_var(f.get_buffer(f.get_length() - 4).decompress(size, FileAccess.COMPRESSION_ZSTD))


## Gives the materials their pictures. With simple vehicles those have half the size.
static func _dress() -> void:
	_dressed = int(Settings.real_cars)
	var all := read()
	if _pictures.is_empty(): # they were given away already, and somebody has changed the setting
		_pictures = _open()
	var size: int = all.size
	var from := 0
	if not Settings.real_cars: # the first of them is the full one, and the rest get smaller and smaller
		from = size * size
		size /= 2
	var layers: Array[Image] = []
	for bytes: PackedByteArray in _pictures.layers:
		layers.append(_picture(size, size, bytes.slice(from)))
	var sheets := Texture2DArray.new()
	sheets.create_from_images(layers)
	Looks.material("car").set_shader_parameter("sheets", sheets)
	var afar := ImageTexture.create_from_image(_picture(all.afar_size.x, all.afar_size.y, _pictures.afar))
	for shader: String in ["car", "car_many"]:
		Looks.material(shader).set_shader_parameter("afar", afar)
	_pictures = {}


static func _picture(wide: int, high: int, bytes: PackedByteArray) -> Image:
	return Image.create_from_data(wide, high, true, Image.FORMAT_DXT5, bytes)


## Puts somebody on that seat. The shader only shows those who are there, and says what face and
## which colours they have. In cars that somebody plays in they are drawn as themselves, see BodyMoves.
static func _seat(car: Array, m: int, seat: int) -> void:
	var at := CarShape.seat_at(m, seat)
	var o := Outfit.new()
	o.sex = FOLK_LOOKS[seat][0]
	o.above = FOLK_LOOKS[seat][1]
	o.hair = FOLK_LOOKS[seat][2]
	var at_work := m == CarDB.POLICE or m == CarDB.ARMORED
	if m == CarDB.POLICE:
		o = Outfit.like(Outfit.PEOPLE.size() - Outfit.OFFICERS + seat % 2)
	elif m == CarDB.ARMORED:
		o = Outfit.of(Person.GUARD, seat)
	var a := BodyKit.seated(o, m, seat)
	var from: int = car[Mesh.ARRAY_VERTEX].size()
	var many: int = a[Mesh.ARRAY_VERTEX].size()
	car[Mesh.ARRAY_VERTEX] = car[Mesh.ARRAY_VERTEX] + a[Mesh.ARRAY_VERTEX]
	car[Mesh.ARRAY_NORMAL] = car[Mesh.ARRAY_NORMAL] + a[Mesh.ARRAY_NORMAL]
	var cols: PackedColorArray = a[Mesh.ARRAY_COLOR].duplicate()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	uv.resize(many)
	uv.fill(Vector2(FOLK, seat))
	for i in many:
		var stuff: Vector2 = a[Mesh.ARRAY_TEX_UV2][i]
		if stuff.x < 3.5: # below that, how it is bent is said here, which is done
			cols[i] = Color(2 * BodyKit.EACH / 255.0 if o.sex == Outfit.WOMAN else 0.0, float(at_work), 0)
		cols[i].a = (at.y + 0.1) * 0.5 # where their hips are, for car.gdshader to bend them there
		uv2.append(Vector2(stuff.x, at.z + 0.02))
	car[Mesh.ARRAY_COLOR] = car[Mesh.ARRAY_COLOR] + cols
	car[Mesh.ARRAY_TEX_UV] = car[Mesh.ARRAY_TEX_UV] + uv
	car[Mesh.ARRAY_TEX_UV2] = car[Mesh.ARRAY_TEX_UV2] + uv2
	car[Mesh.ARRAY_CUSTOM0] = car[Mesh.ARRAY_CUSTOM0] + a[Mesh.ARRAY_CUSTOM0]
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX].duplicate()
	for i in idx.size():
		idx[i] += from
	car[Mesh.ARRAY_INDEX] = car[Mesh.ARRAY_INDEX] + idx
