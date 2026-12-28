extends RefCounted
## The water a boat gets to from the harbors, as few and as large squares as it takes:
## what the navigation on a boat looks for its way in, see SeaWay. Lakes are not in it.

const I := preload("res://shared/world/island.gd")

const SIZE := 1280 ## squares of 8 m from one side to the other
const STEP := 8.0
const LARGEST := 6 ## the largest square is two to the power of this many of them wide
const ROOM := 3.0 ## metres to the next wall that a boat needs
const DEEP := 0.7 ## metres of water under it


## Each in one number: column, row, and how often it was doubled, see SeaWay.
static func squares(isl: I) -> PackedInt32Array:
	var free := _connected(_free(isl))
	var out := PackedInt32Array()
	var side := 1 << LARGEST
	for j in range(0, SIZE, side):
		for i in range(0, SIZE, side):
			_split(free, i, j, LARGEST, out)
	return out


static func _free(isl: I) -> PackedByteArray:
	var free := PackedByteArray()
	free.resize(SIZE * SIZE)
	for j in SIZE:
		for i in SIZE:
			var x := (i + 0.5) * STEP - I.HALF
			var z := (j + 0.5) * STEP - I.HALF
			var deep := true
			for q: Vector2 in [Vector2.ZERO, Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
				deep = deep and isl.land_y(x + q.x * ROOM, z + q.y * ROOM) < I.WATER_Y - DEEP
			if deep and isl.push_out(x, z, ROOM, I.WATER_Y - 0.3, I.WATER_Y + 1.5).distance_to(Vector2(x, z)) < 0.05:
				free[j * SIZE + i] = 1
	return free


## Only what hangs together with the ocean, which is in the corner.
static func _connected(free: PackedByteArray) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(SIZE * SIZE)
	var first := free.find(1)
	var todo := PackedInt32Array([first])
	out[first] = 1
	while not todo.is_empty():
		var c := todo[-1]
		todo.remove_at(todo.size() - 1)
		var x := c % SIZE
		var y := c / SIZE
		for q: Vector2i in [Vector2i(x - 1, y), Vector2i(x + 1, y), Vector2i(x, y - 1), Vector2i(x, y + 1)]:
			if q.x >= 0 and q.y >= 0 and q.x < SIZE and q.y < SIZE:
				var n := q.y * SIZE + q.x
				if free[n] == 1 and out[n] == 0:
					out[n] = 1
					todo.append(n)
	return out


static func _split(free: PackedByteArray, i: int, j: int, twice: int, out: PackedInt32Array) -> void:
	var side := 1 << twice
	var many := 0
	for y in range(j, j + side):
		many += free.slice(y * SIZE + i, y * SIZE + i + side).count(1)
	if many == side * side:
		out.append(i | j << 11 | twice << 22)
	elif many > 0:
		for q in 4:
			_split(free, i + (q & 1) * side / 2, j + (q >> 1) * side / 2, twice - 1, out)
