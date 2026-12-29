extends RefCounted
## Small things for working on pictures, for tools/models/people.gd.

const LUMA := Vector3(0.2126, 0.7152, 0.0722)


static var _lights := PackedFloat32Array() ## how much light each of the 256 steps of a picture is


static func light(r: int, g: int, b: int) -> Vector3:
	if _lights.is_empty():
		for i in 256:
			_lights.append(Color8(i, i, i).srgb_to_linear().r)
	return Vector3(_lights[r], _lights[g], _lights[b])


static func byte(linear: float) -> int:
	linear = clampf(linear, 0.0, 1.0)
	return roundi((linear * 12.92 if linear < 0.0031308 else 1.055 * pow(linear, 1.0 / 2.4) - 0.055) * 255.0)


## A colour as an eye sees it (Oklab): equal steps look equal.
static func seen(c: Vector3) -> Vector3:
	var l := pow(maxf(0.4122 * c.x + 0.5363 * c.y + 0.0514 * c.z, 0.0), 1.0 / 3.0)
	var m := pow(maxf(0.2119 * c.x + 0.6807 * c.y + 0.1074 * c.z, 0.0), 1.0 / 3.0)
	var s := pow(maxf(0.0883 * c.x + 0.2817 * c.y + 0.6300 * c.z, 0.0), 1.0 / 3.0)
	return Vector3(0.2105 * l + 0.7936 * m - 0.0041 * s, 1.9780 * l - 2.4286 * m + 0.4506 * s, 0.0259 * l + 0.7828 * m - 0.8087 * s)


## How different two of them are. Light and shade count for less than another colour.
static func apart(a: Vector3, b: Vector3) -> float:
	return Vector3((a.x - b.x) * 0.7, (a.y - b.y) * 2.2, (a.z - b.z) * 2.2).length()


## The middle one of many, for each number of its own.
static func middle(of: PackedVector3Array, those: PackedInt32Array) -> Vector3:
	var o := Vector3.ZERO
	for k in 3:
		var all := PackedFloat32Array()
		for i in those:
			all.append(of[i][k])
		all.sort()
		o[k] = maxf(all[all.size() / 2], 0.001) if not all.is_empty() else 0.2
	return o


## Runs all of it into each other, that many pixels wide.
static func softer(a: PackedFloat32Array, by: int, size: int) -> PackedFloat32Array:
	for step: int in [1, size]:
		var across := size if step == 1 else 1
		var o := a.duplicate()
		for y in size:
			var sum := 0.0
			for k in range(-by, by + 1):
				sum += a[y * across + clampi(k, 0, size - 1) * step]
			for x in size:
				o[y * across + x * step] = sum / (by * 2 + 1)
				sum += a[y * across + mini(x + by + 1, size - 1) * step] - a[y * across + maxi(x - by, 0) * step]
		a = o
	return a


## The same as light, with less of its colour.
static func plainer(c: Vector3, colour: float) -> Vector3:
	var light_ := c.dot(LUMA)
	return Vector3(light_, light_, light_).lerp(c, colour)


## Calls for each pixel of a triangle, with how near it is to each corner.
static func fill(a: Vector2, b: Vector2, c: Vector2, size: int, does: Callable) -> void:
	var area := (b - a).cross(c - a)
	if absf(area) < 1e-9:
		return
	for y in range(maxi(int(minf(a.y, minf(b.y, c.y)) - 1.0), 0), mini(int(maxf(a.y, maxf(b.y, c.y)) + 2.0), size)):
		for x in range(maxi(int(minf(a.x, minf(b.x, c.x)) - 1.0), 0), mini(int(maxf(a.x, maxf(b.x, c.x)) + 2.0), size)):
			var p := Vector2(x + 0.5, y + 0.5)
			var u := (c - b).cross(p - b) / area
			var v := (a - c).cross(p - c) / area
			var w := 1.0 - u - v
			if u > -0.02 and v > -0.02 and w > -0.02:
				does.call(y * size + x, Vector3(u, v, w))


## What is beside a piece takes its colour, so that no edge shows from far off.
static func grow(bytes: PackedByteArray, size: int, on: PackedInt32Array) -> void:
	var known := PackedByteArray()
	known.resize(size * size)
	var edge := PackedInt32Array()
	for i in size * size:
		if on[i] >= 0:
			known[i] = 1
	for i in size * size:
		if known[i]:
			var x := i % size
			for j: int in [i - 1 if x > 0 else -1, i + 1 if x < size - 1 else -1, i - size, i + size]:
				if j >= 0 and j < size * size and not known[j]:
					edge.append(i)
					break
	while not edge.is_empty():
		var next := PackedInt32Array()
		for i in edge:
			var x := i % size
			for j: int in [i - 1 if x > 0 else -1, i + 1 if x < size - 1 else -1, i - size, i + size]:
				if j >= 0 and j < size * size and not known[j]:
					known[j] = 1
					for k in 4:
						bytes[j * 4 + k] = bytes[i * 4 + k]
					next.append(j)
		edge = next
