class_name Recorded
extends RefCounted
## How real people walk, run and stand, for person.gdshader: see tools/models/moves.gd, which makes this and
## says what is in it. What few things must be known outside of the shader are worked out here the same way.

const FILE := "res://client/models/moves.bin"
const WIDTH := 64
const LINES := 9
const CLIPS := 9 ## for men, and as many for women
const STYLES := 4 ## so many ways to walk

static var _img: Image


static func image() -> Image:
	if _img == null:
		var f := FileAccess.open(FILE, FileAccess.READ)
		var high := CLIPS * 2 * LINES
		_img = Image.create_from_data(WIDTH, high, false, Image.FORMAT_RGBAH, f.get_buffer(f.get_length()).decompress(WIDTH * high * 8, FileAccess.COMPRESSION_ZSTD))
	return _img


## A line of one of them, `beat` of the way through a stride.
static func line(clip: int, which: int, beat: float) -> Vector4:
	var at := fposmod(beat, 1.0) * WIDTH
	var y := clip * LINES + which
	var a := image().get_pixel(int(at) % WIDTH, y)
	var b := a.lerp(image().get_pixel((int(at) + 1) % WIDTH, y), at - floorf(at))
	return Vector4(b.r, b.g, b.b, b.a)


## The same of somebody whose strides are that long, in metres. `own` is a number of their own from 0 to 1, and
## `run` goes from 0 for walking to 1. Except for the length of a stride all is as the recording has it.
static func going(woman: bool, own: float, which: int, beat: float, stride: float, run: float) -> Vector4:
	var first := CLIPS if woman else 0
	var pace := lerpf(smoothstep(1.25, 1.60, stride), 2.0 + smoothstep(2.7, 3.5, stride), run)
	var slower := mini(int(pace), 2)
	var faster := first + STYLES + slower
	var was := faster - 1 if slower > 0 else first + mini(int(own * STYLES), STYLES - 1)
	return line(was, which, beat).lerp(line(faster, which, beat), pace - slower)


## How much of that they do, for short steps are small ones in every way.
static func large(stride: float, run: float) -> float:
	return clampf(stride / lerpf(1.1, 2.2, run), 0.0, 1.0)


## How much further down the hips are for a long stride than recorded, or the legs would be too short for it.
static func sinks(stride: float, run: float) -> float:
	return lerpf(maxf(stride - 1.15, 0.0) * 0.10, maxf(stride - 3.0, 0.0) * 0.04, run)


const HIP := Vector3(0.092, 0.93, 0.0) ## these are as in person.gdshaderinc
const SHOULDER := Vector3(0.185, 1.44, 0.0)
const PELVIS := Vector3(0.0, 0.96, 0.0)
const WAIST := Vector3(0.0, 1.05, 0.0)
const HEAD := Vector3(0.0, 1.665, 0.0)


## How far the chest leans forward at that moment.
static func leans(woman: bool, own: float, beat: float, stride: float, run: float) -> float:
	return -going(woman, own, 1, beat, stride, run).z * large(stride, run)


## Where the ankle of a foot is that is turned about its heel, or about its ball: ahead, and above the ground.
static func rolled(up: float) -> Vector2:
	var s := sin(up)
	var c := cos(up)
	return Vector2(-0.055 + 0.055 * c - 0.09 * s, 0.055 * s + 0.09 * c) if up > 0.0 else Vector2(0.125 - 0.125 * c - 0.09 * s, -0.125 * s + 0.09 * c)


## Where everything is on somebody who goes like that, in the order Ragdoll has.
static func body(woman: bool, own: float, beat: float, stride: float, run: float) -> PackedVector3Array:
	var much := large(stride, run)
	var sways := going(woman, own, 0, beat, stride, run) * much
	var bends := going(woman, own, 1, beat, stride, run) * much
	var looks := going(woman, own, 2, beat, stride, run) * much
	var hips := PELVIS + Vector3(sways.x, sways.y - sinks(stride, run), sways.z)
	var low := Basis(Vector3.UP, sways.w) * Basis(Vector3.RIGHT, bends.x) * Basis(Vector3.BACK, bends.y)
	var high := Basis(Vector3.UP, looks.x) * Basis(Vector3.RIGHT, bends.z) * Basis(Vector3.BACK, bends.w)
	var waist := hips + low * (WAIST - PELVIS)
	var p := PackedVector3Array()
	p.resize(14)
	p[2] = waist
	p[5] = waist + high * (HEAD - WAIST)
	for k in 2:
		var side := Vector3(k * 2 - 1, 1, 1)
		p[k] = hips + low * (HIP * side - PELVIS)
		p[3 + k] = waist + high * (SHOULDER * side - WAIST)
		var hand := going(woman, own, 5 + k, beat, stride, run)
		var points := going(woman, own, 7 + k, beat, stride, run)
		p[8 + k] = p[3 + k] + high * Vector3(hand.x, hand.y, hand.z)
		p[6 + k] = _between(p[3 + k], p[8 + k], high * Vector3(points.x, points.y, points.z), 0.285, 0.26)
		var foot := going(woman, own, 3 + k, beat, stride, run)
		var on := rolled(foot.w * much) + Vector2(foot.z * stride, foot.y * much)
		p[12 + k] = Vector3(foot.x, on.y, -on.x)
		p[10 + k] = _between(p[k], p[12 + k], Vector3(side.x * 0.06, 0.12, -1.0), 0.44, 0.40)
	return p


## The knee or elbow of two bones that long.
static func _between(from: Vector3, to: Vector3, pole: Vector3, l1: float, l2: float) -> Vector3:
	var d := (to - from).normalized()
	var far := clampf(from.distance_to(to), 0.16, (l1 + l2) * 0.997)
	var c := (l1 * l1 + far * far - l2 * l2) / (2.0 * l1 * far)
	return from + (d * c + (pole - d * pole.dot(d)).normalized() * sqrt(maxf(1.0 - c * c, 0.0))) * l1
