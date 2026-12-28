extends RefCounted
## Where the water ends at a wall and not at a beach: along the channel through the city,
## round the port at its mouth, and round the airport. Lines that have the water on their right.

const Land := preload("res://tools/world/land.gd")
const Net := preload("res://tools/world/net.gd")

const CANAL := 1.6 ## how high the wall is along the channel, three metres above the water
const PORT := 3.3 ## and in the port, where it is level with the streets
const INTO := 13.0 ## so far into the old water it stands, for there was a beach before
const EASES := 130.0 ## metres along the line from the one height to the other
const WIDE := 12.0 ## how deep the paved edge behind it is
const BEHIND := 47.0 ## no street that ends comes nearer to the wall than this

## The port, from its western end to the mouth of the channel, and on from there.
const WEST: Array[Vector2] = [Vector2(-2536, 3790), Vector2(-2536, 3945), Vector2(-2076, 3945), Vector2(-2076, 3604), Vector2(-1918, 3604), Vector2(-1918, 3768), Vector2(-1572, 3790)]
const EAST: Array[Vector2] = [Vector2(-1322, 3893), Vector2(-1050, 3897), Vector2(-760, 3930), Vector2(-600, 3938), Vector2(-535, 3938), Vector2(-535, 3880)]

## Round the airport, from the beach north of it to the one in the south.
const FIELD: Array[Vector2] = [Vector2(-4330, 336), Vector2(-4424, 336), Vector2(-4720, 336), Vector2(-4720, 976), Vector2(-4720, 1624), Vector2(-4720, 2272), Vector2(-4655, 2272), Vector2(-4590, 2272)]

var line := PackedVector2Array()
var city := 0 ## so many of its pieces belong to the channel and the port
var top := PackedFloat32Array() ## at each of its points
var wet := PackedByteArray() ## whether there is deep water before the piece from there to the next
var _lo := PackedVector2Array() ## what is within reach of eight pieces at a time
var _hi := PackedVector2Array()
const REACH := 140.0


func _init() -> void:
	var middle := Net.smooth(PackedVector2Array(Land.CHANNEL), 24.0)
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	for k in middle.size():
		var t := (middle[mini(k + 1, middle.size() - 1)] - middle[maxi(k - 1, 0)]).normalized()
		var n := Vector2(-t.y, t.x) # going up the channel that is its right side, in the east
		var half := Land.channel_half(middle[k].y) - INTO
		if middle[k].y > 3760.0:
			continue
		left.append(middle[k] - n * half)
		right.append(middle[k] + n * half)
	# It ends square.
	var up := (middle[-1] - middle[-2]).normalized()
	left.append(left[-1] + up * 14.0)
	right.append(right[-1] + up * 14.0)
	right.reverse()
	line = PackedVector2Array(WEST)
	var mouth := line.size() - 1
	line.append_array(left)
	line.append_array(right)
	var out := line.size()
	line.append_array(PackedVector2Array(EAST))
	# How high it is: by how far it is from the mouth, along the line.
	var gone := PackedFloat32Array([0.0])
	for k in range(1, line.size()):
		gone.append(gone[-1] + line[k].distance_to(line[k - 1]))
	for k in line.size():
		var inside := minf(gone[k] - gone[mouth], gone[out] - gone[k])
		top.append(lerpf(PORT, CANAL, clampf(inside / EASES, 0.0, 1.0)))
		wet.append(int(k > 0 and k < line.size() - 3))
	city = line.size() - 1
	line.append_array(PackedVector2Array(FIELD))
	for k in FIELD.size():
		top.append(PORT)
		wet.append(int(k > 0 and k < FIELD.size() - 2))
	for k in range(0, line.size() - 1, 8):
		var lo := line[k]
		var hi := line[k]
		for m in range(k, mini(k + 9, line.size())):
			lo = lo.min(line[m])
			hi = hi.max(line[m])
		_lo.append(lo - Vector2(REACH, REACH))
		_hi.append(hi + Vector2(REACH, REACH))


## How far a place is behind the wall, less than 0 on the water; how high the wall is there,
## and 1 if the water before it is deep. INF further off than REACH.
func at(p: Vector2) -> Vector3:
	var best := REACH * REACH
	var where := -1
	var t := 0.0
	for g in _lo.size():
		if p.x < _lo[g].x or p.y < _lo[g].y or p.x > _hi[g].x or p.y > _hi[g].y:
			continue
		for k in range(g * 8, mini(g * 8 + 8, line.size() - 1)):
			if k == city:
				continue
			var d := line[k + 1] - line[k]
			var u := clampf((p - line[k]).dot(d) / d.length_squared(), 0.0, 1.0)
			var off := p.distance_squared_to(line[k] + d * u)
			if off < best:
				best = off
				where = k
				t = u
	if where < 0:
		return Vector3.INF
	# At a corner both walls have a say in which side that is.
	var n := _out(where)
	if t <= 0.0 and where > 0 and where != city + 1:
		n += _out(where - 1)
	elif t >= 1.0 and where < line.size() - 2 and where != city - 1:
		n += _out(where + 1)
	var from := p - line[where].lerp(line[where + 1], t)
	return Vector3(sqrt(best) * (-1.0 if from.dot(n) > 0.0 else 1.0), lerpf(top[where], top[where + 1], t), wet[where])


## Towards the water.
func _out(k: int) -> Vector2:
	var d := (line[k + 1] - line[k]).normalized()
	return Vector2(-d.y, d.x)
