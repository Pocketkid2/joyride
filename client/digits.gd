class_name Digits
extends RefCounted
## Numbers out of seven bars each, as on the sign of a gas station and on its pumps: as shapes,
## for whoever draws them. Up is up, and a digit is one high.

const WIDE := 0.56
const STEP := 0.72 ## from one digit to the next
const DOT := 0.24 ## and what a point takes
const THICK := 0.13
const _GAP := 0.018
const _LIT: Array[int] = [0b0111111, 0b0000110, 0b1011011, 0b1001111, 0b1100110, 0b1101101, 0b1111101, 0b0000111, 0b1111111, 0b1101111] ## of each digit: top, right above and below, bottom, left below and above, middle


## The bars of a text of digits and points: for each [the corners, anticlockwise, whether it is
## lit]. `dark` gives those that are not as well.
static func bars(text: String, dark := true) -> Array[Array]:
	var out: Array[Array] = []
	var x := 0.0
	for k in text.length():
		if text[k] == ".":
			out.append([PackedVector2Array([Vector2(x - 0.03, 0), Vector2(x + THICK - 0.03, 0), Vector2(x + THICK - 0.03, THICK), Vector2(x - 0.03, THICK)]), true])
			x += DOT
			continue
		if text[k] != " ":
			var lit := _LIT[text.unicode_at(k) - 48]
			for m in 7:
				if dark or lit >> m & 1:
					out.append([_bar(m, x), lit >> m & 1 == 1])
		x += STEP
	return out


static func wide(text: String) -> float:
	var x := 0.0
	for k in text.length():
		x += DOT if text[k] == "." else STEP
	return x - (STEP - WIDE)


static func _bar(m: int, x: float) -> PackedVector2Array:
	var h := THICK * 0.5
	var l := x + h
	var r := x + WIDE - h
	var from := Vector2(l, h)
	var to := Vector2(r, h)
	match m:
		0:
			from = Vector2(l, 1.0 - h)
			to = Vector2(r, 1.0 - h)
		1:
			from = Vector2(r, 0.5)
			to = Vector2(r, 1.0 - h)
		2:
			from = Vector2(r, h)
			to = Vector2(r, 0.5)
		4:
			from = Vector2(l, h)
			to = Vector2(l, 0.5)
		5:
			from = Vector2(l, 0.5)
			to = Vector2(l, 1.0 - h)
		6:
			from = Vector2(l, 0.5)
			to = Vector2(r, 0.5)
	var on := (to - from).normalized()
	from += on * _GAP
	to -= on * _GAP
	var up := Vector2(-on.y, on.x) * h
	return PackedVector2Array([from, from + on * h - up, to - on * h - up, to, to - on * h + up, from + on * h + up])
