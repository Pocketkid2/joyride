class_name PriceSigns
extends Node3D
## What gas costs today, in lights on the signs of the gas stations. The board they are on is
## drawn with the houses, see HouseKit: these are only the numbers, for they change every night.

const REACH := 330.0
const RED := Color("ff4a26")
const GREEN := Color("4dff7c")

var plan: Island
var _shown := {} ## station -> [its sign, the day that is on it]
var _next := 0.0
static var _words := {} ## text -> its triangles, 1 high
static var _lit: StandardMaterial3D


func _init(p_plan: Island) -> void:
	plan = p_plan


func follow(at: Vector3, tick: float, delta: float) -> void:
	_next -= delta
	if _next > 0.0:
		return
	_next = 0.5
	var day := Day.day_at(tick)
	for s in Pumps.all(plan):
		if s.sign == Vector3.ZERO:
			continue
		var near := s.sign.distance_squared_to(at) < REACH * REACH
		if _shown.has(s) and (not near or _shown[s][1] != day):
			_shown[s][0].queue_free()
			_shown.erase(s)
		if near and not _shown.has(s):
			var n := MeshInstance3D.new()
			n.mesh = mesh([Fuel.price(s.at, Fuel.STATION, day, Fuel.REGULAR), Fuel.price(s.at, Fuel.STATION, day, Fuel.DIESEL)])
			n.transform = Transform3D(Basis(Vector3.UP, -atan2(s.way.y, s.way.x)), s.sign)
			n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(n)
			_shown[s] = [n, day]


## Both faces of a sign with these two prices, seen from the top of its pole, along the road.
static func mesh(prices: Array[int]) -> ArrayMesh:
	var k := MeshKit.new()
	for side: float in [1.0, -1.0]:
		for row in 2:
			var y := -HouseKit.PRICES_AT - 0.5 - row * 1.02 ## the middle of it
			var col := RED if row == 0 else GREEN
			var cents := prices[row] / 10
			var text := "%d.%02d" % [cents / 100, cents % 100]
			_write(k, side, Vector2(-0.52, y - 0.38), 0.76, text, col)
			_write(k, side, Vector2(1.3, y + 0.04), 0.34, str(prices[row] % 10), col) # and nine tenths of a cent
			_word(k, side, Vector2(-1.58, y - 0.1), 0.235, "Regular" if row == 0 else "Diesel")
	return MeshKit.to_mesh(k.arrays(), _light())


## The bars give their own light, as much by day as by night.
static func _light() -> StandardMaterial3D:
	if _lit == null:
		_lit = StandardMaterial3D.new()
		_lit.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_lit.vertex_color_use_as_albedo = true
		_lit.vertex_color_is_srgb = true
	return _lit


static func _on(side: float, p: Vector2) -> Vector3:
	return Vector3(side * (HouseKit.PRICES_OUT + 0.012), p.y, -side * p.x)


static func _write(k: MeshKit, side: float, at: Vector2, high: float, text: String, col: Color) -> void:
	for bar: Array in Digits.bars(text):
		var c := col if bar[1] else Color("241a18")
		var q: PackedVector2Array = bar[0]
		var p: Array[Vector3] = []
		for corner in q:
			p.append(_on(side, at + corner * high))
		k.quad(p[0], p[1], p[2], p[3], c)
		if p.size() == 6:
			k.quad(p[0], p[3], p[4], p[5], c)


static func _word(k: MeshKit, side: float, at: Vector2, high: float, text: String) -> void:
	var all := letters(text)
	for m in range(0, all.size(), 3):
		k.tri(_on(side, at + all[m] * high), _on(side, at + all[m + 1] * high), _on(side, at + all[m + 2] * high), Color("e9e6da"))


## The triangles of a text that is about 1 high, from left to right.
static func letters(text: String) -> PackedVector2Array:
	if not _words.has(text):
		var t := TextMesh.new()
		t.text = text
		t.font = ThemeDB.fallback_font
		t.font_size = 32
		t.pixel_size = 1.0 / 32.0
		t.depth = 0.0
		t.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		t.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		var a := t.get_mesh_arrays()
		var out := PackedVector2Array()
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		for m in range(0, idx.size(), 3):
			var p := [Vector2(v[idx[m]].x, v[idx[m]].y), Vector2(v[idx[m + 1]].x, v[idx[m + 1]].y), Vector2(v[idx[m + 2]].x, v[idx[m + 2]].y)]
			if (p[1] - p[0]).cross(p[2] - p[0]) < 0.0:
				p.reverse()
			out.append_array(p)
		_words[text] = out
	return _words[text]


static func forget() -> void:
	_words.clear()
	_lit = null
