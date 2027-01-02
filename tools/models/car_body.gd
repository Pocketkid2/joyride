extends RefCounted
## The metal of a car as a formula. Seen from the side it lies between four lines: what it is like
## in front, on top, behind and below. Seen from above there is how wide it is, and how its
## flanks go in and out from the sill to the shoulder. The cabin on it is made the same way. Where
## two of these meet the edge is rounded, more or less, and the cabin melts into the rest.

## A line through a few places, smooth, and quick to look up.
class Bend:
	const STEP := 0.005
	var from := 0.0
	var most := 0.0
	var a := PackedFloat32Array()
	var c := PackedFloat32Array() ## the cosine of how steep it is there

	func _init(of: Array, soft := 0.03) -> void:
		var xs := PackedFloat32Array()
		var ys := PackedFloat32Array()
		for p: Array in of:
			xs.append(p[0])
			ys.append(p[1])
		if xs.size() == 1:
			xs.append(xs[0] + 1.0)
			ys.append(ys[0])
		# Slopes that never go beyond the places themselves (Fritsch and Carlson).
		var m := PackedFloat32Array()
		var k := xs.size()
		for i in k:
			if i == 0 or i == k - 1:
				var j := mini(i, k - 2)
				m.append((ys[j + 1] - ys[j]) / (xs[j + 1] - xs[j]))
				continue
			var h0 := xs[i] - xs[i - 1]
			var h1 := xs[i + 1] - xs[i]
			var d0 := (ys[i] - ys[i - 1]) / h0
			var d1 := (ys[i + 1] - ys[i]) / h1
			m.append(0.0 if d0 * d1 <= 0.0 else 3.0 * (h0 + h1) / ((2.0 * h1 + h0) / d0 + (h1 + 2.0 * h0) / d1))
		var pad := ceili(soft * 3.0 / STEP) + 2
		from = xs[0] - pad * STEP
		var count := ceili((xs[-1] - xs[0]) / STEP) + 2 * pad + 1
		var raw := PackedFloat32Array()
		var at_ := 0
		for i in count:
			var x := from + i * STEP
			if x <= xs[0]:
				raw.append(ys[0] + m[0] * (x - xs[0]))
				continue
			if x >= xs[-1]:
				raw.append(ys[-1] + m[-1] * (x - xs[-1]))
				continue
			while x > xs[at_ + 1]:
				at_ += 1
			var h := xs[at_ + 1] - xs[at_]
			var s := (x - xs[at_]) / h
			raw.append(ys[at_] * (1.0 + 2.0 * s) * (1.0 - s) * (1.0 - s) + m[at_] * h * s * (1.0 - s) * (1.0 - s) \
					+ ys[at_ + 1] * s * s * (3.0 - 2.0 * s) + m[at_ + 1] * h * s * s * (s - 1.0))
		var w := PackedFloat32Array()
		var reach := ceili(soft * 3.0 / STEP)
		for i in range(-reach, reach + 1):
			w.append(exp(-0.5 * pow(i * STEP / maxf(soft, 1e-4), 2.0)))
		for i in count:
			var sum := 0.0
			var all := 0.0
			for j in range(-reach, reach + 1):
				var q := i + j
				if q >= 0 and q < count:
					sum += raw[q] * w[j + reach]
					all += w[j + reach]
			a.append(sum / all if absf(all) > 0.0 else raw[i])
		most = count - 1.001
		for i in count:
			var d := (a[mini(i + 1, count - 1)] - a[maxi(i - 1, 0)]) / (2.0 * STEP)
			c.append(1.0 / sqrt(1.0 + d * d))

	func at(x: float) -> float:
		var s := clampf((x - from) / STEP, 0.0, most)
		var i := int(s)
		return a[i] + (a[i + 1] - a[i]) * (s - i)

	func cos_at(x: float) -> float:
		var s := clampf((x - from) / STEP, 0.0, most)
		var i := int(s)
		return c[i] + (c[i + 1] - c[i]) * (s - i)


var nose: Bend
var tail: Bend
var top: Bend
var low: Bend
var wide: Bend
var flank: Bend
var crown: Bend
var bow := Vector2.ZERO
var half := 0.9
var r_hood := 0.1 ## where the front goes over into the hood
var r_deck := 0.08
var r_edge := 0.07 ## along the hood and the trunk
var r_corner := 0.25 ## round the front corners
var r_back := 0.2
var r_low := 0.05
var lines: Array = [] ## creases along the flank: where, how far out, how wide above and below
var wells: Array = [] ## of each axle: how far back, how high, radius, how much the fender stands out, how wide that is
var hood: Array = [] ## swellings of the hood: [Bend across, from z, to z, how much narrower it gets, and over how many metres it begins and ends]

var has_cabin := false
var c_glass: Bend
var c_roof: Bend
var c_back: Bend
var c_wide: Bend
var c_lean: Bend
var c_belt: Bend
var c_crown := 0.05
var c_bow := Vector2.ZERO
var c_half := 0.7
var r_head := 0.3
var r_rear := 0.2
var r_side := 0.09
var c_foot := 0.5
var melt := 0.03


func _init(of: Dictionary) -> void:
	nose = Bend.new(of.nose, of.get("nose_soft", 0.02))
	tail = Bend.new(of.tail, of.get("tail_soft", 0.02))
	top = Bend.new(of.top, of.get("top_soft", 0.06))
	low = Bend.new(of.low, 0.05)
	wide = Bend.new(of.wide, 0.08)
	flank = Bend.new(of.flank, of.get("flank_soft", 0.02))
	crown = Bend.new(of.get("crown", [[0.0, 0.04]]), 0.05)
	bow = Vector2(of.bow[0], of.bow[1])
	for p: Array in of.wide:
		half = maxf(half, p[1]) if p != of.wide[0] else float(p[1])
	for key: String in ["r_hood", "r_deck", "r_edge", "r_corner", "r_back", "r_low"]:
		set(key, of.get(key, get(key)))
	for l: Dictionary in of.get("lines", []):
		lines.append([Bend.new(l.at, 0.06), Bend.new(l.out, 0.06), l.get("up", 0.1), l.get("down", 0.1), l.get("soft", 0.012)])
	wells = of.get("wells", [])
	for h: Dictionary in of.get("hood", []):
		hood.append([Bend.new(h.out, 0.015), h.from, h.to, h.get("narrow", 0.0), h.get("soft", 0.12), h.get("ends", 0.12)])
	if of.has("cabin"):
		var on: Dictionary = of.cabin
		has_cabin = true
		c_glass = Bend.new(on.glass, 0.05)
		c_roof = Bend.new(on.roof, 0.08)
		c_back = Bend.new(on.back, 0.04)
		c_wide = Bend.new(on.wide, 0.08)
		c_lean = Bend.new(on.lean, 0.03)
		c_belt = Bend.new(on.belt, 0.06)
		c_bow = Vector2(on.bow[0], on.bow[1])
		c_half = 0.0
		for p: Array in on.wide:
			c_half = maxf(c_half, p[1])
		c_crown = on.get("crown", c_crown)
		r_head = on.get("r_head", r_head)
		r_rear = on.get("r_rear", r_rear)
		r_side = on.get("r_side", r_side)
		c_foot = on.get("foot", c_foot)
		melt = on.get("melt", melt)


static func most(a: float, b: float, r: float) -> float:
	if a > -r and b > -r:
		return sqrt((a + r) * (a + r) + (b + r) * (b + r)) - r
	return maxf(a, b)


## The same for two that meet at a flat angle: what is further from the edge than that stays as it is.
static func soft(a: float, b: float, wide_: float) -> float:
	var h := maxf(wide_ - absf(a - b), 0.0) / wide_
	return maxf(a, b) + h * h * h * wide_ / 6.0


static func brick(p: Vector3, half: Vector3, r: float) -> float:
	var q := p.abs() - half + Vector3(r, r, r)
	return Vector3(maxf(q.x, 0), maxf(q.y, 0), maxf(q.z, 0)).length() + minf(maxf(q.x, maxf(q.y, q.z)), 0.0) - r


static func least(a: float, b: float, r: float) -> float:
	if a < r and b < r:
		return r - sqrt((r - a) * (r - a) + (r - b) * (r - b))
	return minf(a, b)


func at(p: Vector3) -> float:
	var d := lower(p)
	return least(d, cabin(p), melt) if has_cabin else d


func top_at(z: float, x := 0.0) -> float:
	var s := absf(x) / half
	return top.at(z) - crown.at(z) * s * s


func wide_at(y: float, z: float) -> float:
	var under := low.at(z)
	return _wide(y, z, (y - under) / maxf(top.at(z) - crown.at(z) - under, 0.05))


func _wide(y: float, z: float, t: float) -> float:
	var w := wide.at(z) + flank.at(t)
	for l: Array in lines:
		var s := y - (l[0] as Bend).at(z)
		var e: float = l[4]
		w += (l[1] as Bend).at(z) * exp((e - sqrt(s * s + e * e)) / (float(l[2]) if s > 0.0 else float(l[3])))
	for f: Array in wells:
		var q: float = sqrt((z - f[0]) * (z - f[0]) + (y - f[1]) * (y - f[1])) - f[2]
		q = maxf(q, 0.0) / f[4]
		if q < 3.0:
			w += f[3] * exp(-q * q)
	return w


func lower(p: Vector3) -> float:
	var x := absf(p.x)
	var y := p.y
	var z := p.z
	var s := x / half
	s *= s
	var up := top.at(z) - crown.at(z) * s
	for h: Array in hood:
		var in_ := smoothstep(h[1], h[1] + h[4], z) * smoothstep(h[2], h[2] - h[5], z)
		if in_ > 0.0:
			up += in_ * (h[0] as Bend).at(x / (1.0 + h[3] * (h[2] - z)))
	var a := (y - up) * top.cos_at(z)
	var b := (nose.at(y) + bow.x * s - z) * nose.cos_at(y)
	var c := (z - tail.at(y) + bow.y * s) * tail.cos_at(y)
	var under := low.at(z)
	var e := under - y
	var d := most(most(a, b, r_hood), c, r_deck)
	d = most(d, e, r_low)
	var g := x - _wide(y, z, (y - under) / maxf(up - under, 0.05))
	var r := r_edge
	r = lerpf(r, r_corner, smoothstep(-0.1, 0.1, b - a))
	r = lerpf(r, r_back, smoothstep(-0.1, 0.1, c - a))
	r = lerpf(r, r_low, smoothstep(-0.1, 0.0, e - maxf(a, maxf(b, c))))
	return most(d, g, r)


func cabin(p: Vector3) -> float:
	var x := absf(p.x)
	var y := p.y
	var z := p.z
	var s := x / c_half
	s *= s
	var a := (y - c_roof.at(z) + c_crown * s) * c_roof.cos_at(z)
	var b := (c_glass.at(y) + c_bow.x * s - z) * c_glass.cos_at(y)
	var c := (z - c_back.at(y) + c_bow.y * s) * c_back.cos_at(y)
	var d := soft(soft(a, b, r_head), c, r_rear)
	var h := y - c_belt.at(z)
	d = most(d, (x - c_wide.at(z) + c_lean.at(h)) * c_lean.cos_at(h), r_side)
	return maxf(d, c_foot - y)
