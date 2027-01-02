class_name Fx
extends Node3D
## Tracers, flashes, smoke and blasts: a fixed number of simple shapes that are
## used over and over, so that a big fight costs no more than a small one.

const MOST := 150

var _nodes: Array[MeshInstance3D] = []
var _life := PackedFloat32Array()
var _span := PackedFloat32Array()
var _grow := PackedFloat32Array()
var _vel := PackedVector3Array()
var _col := PackedColorArray()
var _fall := PackedFloat32Array()
var _shard: ArrayMesh
var _next := 0
var _ball: ArrayMesh
var _beam: BoxMesh
var _brass: BoxMesh
var _flash: OmniLight3D


func _ready() -> void:
	var k := MeshKit.new()
	k.tag1 = Vector2(1, 0)
	for band in 5: # a rough ball
		var a := PI * band / 5.0
		var b := PI * (band + 1) / 5.0
		k.column(Transform3D(Basis.IDENTITY, Vector3(0, -cos(a), 0)), maxf(sin(a), 0.02), maxf(sin(b), 0.02), cos(a) - cos(b), 9, Color.WHITE, false)
	_ball = MeshKit.to_mesh(k.arrays(), Looks.material("fx"))
	k = MeshKit.new()
	k.tri(Vector3(-0.5, -0.4, 0), Vector3(0.5, -0.2, 0), Vector3(0.1, 0.6, 0), Color.WHITE)
	k.tri(Vector3(0.5, -0.2, 0), Vector3(-0.5, -0.4, 0), Vector3(0.1, 0.6, 0), Color.WHITE)
	_shard = MeshKit.to_mesh(k.arrays(), Looks.material("fx"))
	_beam = BoxMesh.new()
	_beam.size = Vector3(0.03, 0.03, 1.0)
	_beam.material = Looks.material("fx")
	_brass = BoxMesh.new()
	_brass.size = Vector3(0.012, 0.028, 0.012)
	_brass.material = Looks.material("fx")
	for m in MOST:
		var n := MeshInstance3D.new()
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.visible = false
		add_child(n)
		_nodes.append(n)
	_life.resize(MOST)
	_span.resize(MOST)
	_grow.resize(MOST)
	_vel.resize(MOST)
	_col.resize(MOST)
	_fall.resize(MOST)
	_flash = OmniLight3D.new()
	_flash.visible = false
	_flash.omni_range = 14.0
	_flash.light_color = Color("ffb060")
	add_child(_flash)


func _put(mesh: Mesh, xf: Transform3D, col: Color, span: float, grow := 0.0, vel := Vector3.ZERO, fall := 0.0) -> void:
	var k := _next
	_next = (_next + 1) % MOST
	_nodes[k].mesh = mesh
	_nodes[k].transform = xf
	_nodes[k].visible = true
	_nodes[k].set_instance_shader_parameter("colour", col)
	_life[k] = span
	_span[k] = span
	_grow[k] = grow
	_vel[k] = vel
	_col[k] = col
	_fall[k] = fall


func _process(delta: float) -> void:
	_flash.light_energy = move_toward(_flash.light_energy, 0.0, delta * 30.0)
	_flash.visible = _flash.light_energy > 0.0
	for k in MOST:
		if _life[k] <= 0.0:
			continue
		_life[k] -= delta
		var n := _nodes[k]
		if _life[k] <= 0.0:
			n.visible = false
			continue
		n.position += _vel[k] * delta
		if _fall[k] != 0.0:
			_vel[k].y -= _fall[k] * delta
			n.rotate_object_local(Vector3(0.6, 0.64, 0.48), _fall[k] * delta)
		if _grow[k] != 0.0:
			n.scale += Vector3.ONE * _grow[k] * delta
		var c := _col[k]
		c.a *= _life[k] / _span[k]
		n.set_instance_shader_parameter("colour", c)


func puff(at: Vector3, size: float, col: Color, span: float, grow: float, vel := Vector3.ZERO) -> void:
	_put(_ball, Transform3D(Basis(Vector3(randf(), randf(), randf()).normalized(), randf() * TAU).scaled(Vector3.ONE * size * 1.25), at), col, span, grow * 1.25, vel)


## Water that is thrown up and comes down again.
func shower(at: Vector3, size: float, vel: Vector3) -> void:
	_put(_ball, Transform3D(Basis(Vector3(randf(), randf(), randf()).normalized(), randf() * TAU).scaled(Vector3.ONE * size), at), Color(0.9, 0.95, 0.97, 0.62), 0.65, 0.9, vel, 9.8)


func tracer(from: Vector3, to: Vector3) -> void:
	var d := to - from
	var len := d.length()
	if len > 1.5:
		var b := Basis.looking_at(d / len, Vector3.UP if absf(d.y) < len * 0.98 else Vector3.RIGHT)
		_put(_beam, Transform3D(b.scaled_local(Vector3(1, 1, len)), (from + to) * 0.5), Color(1.0, 0.86, 0.55, 0.5), 0.07)


func shot(from: Vector3, light := true, size := 1.0) -> void:
	puff(from, 0.10 * size, Color(1.0, 0.85, 0.5, 1.0), 0.05, 1.6 * size)
	puff(from, 0.06 * size, Color(0.75, 0.75, 0.74, 0.34), 0.5, 0.4 * size, Vector3(0, 0.5, 0))
	if light:
		_flash.position = from
		_flash.light_energy = 2.4


func hit(at: Vector3) -> void:
	puff(at, 0.07, Color(0.72, 0.7, 0.65, 0.75), 0.35, 0.6, Vector3(0, 0.7, 0))


## The empty case of a round, thrown out to the side.
func case(at: Vector3, vel: Vector3, red := false) -> void:
	_put(_brass, Transform3D(Basis(Vector3(randf(), randf(), randf()).normalized(), randf() * TAU).scaled_local(Vector3(1, 1, 1) * (1.7 if red else 1.0)), at), Color(0.55, 0.1, 0.08) if red else Color(0.80, 0.62, 0.28), 0.8, 0.0, vel, 9.8)


## What a rocket leaves behind it.
func trail(at: Vector3, vel: Vector3) -> void:
	puff(at, 0.11, Color(1.0, 0.72, 0.3, 0.9), 0.07, 0.6)
	puff(at, 0.16, Color(0.8, 0.8, 0.79, 0.6), 1.1, 0.6, vel * -0.02 + Vector3(randfn(0, 0.2), 0.25, randfn(0, 0.2)))


## Water that something has fallen into.
func splash(at: Vector3, how: float, large: bool) -> void:
	var size := clampf(how / 9.0, 0.35, 1.4) * (2.0 if large else 1.0)
	for k in 14 if large else 8:
		var way := Vector2.from_angle(randf() * TAU) * randf_range(0.3, 1.0)
		_put(_ball, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * randf_range(0.12, 0.3) * size), at + Vector3(way.x, 0.1, way.y) * 0.4 * size), Color(0.88, 0.94, 0.95, 0.6),
				randf_range(0.5, 0.9), 0.35 * size, Vector3(way.x * 1.6 * size, randf_range(2.0, 4.6) * sqrt(size), way.y * 1.6 * size), 9.0)


## A window that bursts: `p` are its four corners.
func glass(p: PackedVector3Array, vel := Vector3.ZERO) -> void:
	var out := (p[1] - p[0]).cross(p[3] - p[0]).normalized()
	var wide := (p[1] - p[0]).length() * (p[3] - p[0]).length()
	for k in clampi(int(wide * 14.0), 8, 26):
		var u := randf()
		var at := p[0].lerp(p[1], u).lerp(p[3].lerp(p[2], u), randf())
		var size := randf_range(0.05, 0.13)
		var b := Basis(Vector3(randfn(0, 1), randfn(0, 1), randfn(0, 1)).normalized(), randf() * TAU).scaled_local(Vector3.ONE * size)
		_put(_shard, Transform3D(b, at), Color(0.75, 0.88, 0.92, 0.75), randf_range(0.5, 0.95), 0.0, vel * 0.7 + out * randf_range(-1.6, 1.6) + Vector3(randfn(0, 0.5), randf_range(-0.3, 1.2), randfn(0, 0.5)), 9.8)


## All the fuel of a plane. One sees it from a long way off, so there it is made of fewer
## and bigger pieces that last longer.
func fireball(at: Vector3, off: float) -> void:
	var big := clampf(off / 260.0, 1.0, 3.2)
	for k in 8:
		var d := Vector3(randf_range(-1, 1), randf_range(0.2, 1.3), randf_range(-1, 1))
		puff(at + d * 2.0 * big, randf_range(1.4, 2.4) * big, Color(1.0, randf_range(0.45, 0.72), 0.16, 0.95), randf_range(0.5, 1.0), 6.0 * big, d * 6.0 * big)
	for k in 12:
		var d := Vector3(randf_range(-0.6, 0.6), 0.6 + k * 0.16, randf_range(-0.6, 0.6))
		puff(at + d * 2.5 * big, randf_range(1.6, 2.8) * big, Color(0.10, 0.10, 0.10, 0.85), randf_range(3.0, 6.0), 1.5 * big, Vector3(d.x + 0.6, 2.0 + k * 0.45, d.z) * sqrt(big))


func boom(at: Vector3, small := false) -> void:
	_flash.position = at + Vector3(0, 1, 0)
	_flash.light_energy = 11.0
	if small: # earth and stones fly
		for k in 12:
			var d := Vector3(randf_range(-1, 1), randf_range(0.6, 1.6), randf_range(-1, 1))
			_put(_shard, Transform3D(Basis(Vector3.UP, randf() * TAU).scaled_local(Vector3.ONE * randf_range(0.05, 0.12)), at + d * 0.2), Color(0.16, 0.14, 0.12, 0.95), randf_range(0.7, 1.2), 0.0, d * randf_range(3.0, 7.0), 9.8)
	for k in 3:
		puff(at + Vector3(randf_range(-0.4, 0.4), 0.4 + k * 0.3, randf_range(-0.4, 0.4)), 1.0, Color(1.0, 0.93, 0.62, 1.0), randf_range(0.16, 0.3), 6.0)
	for k in 9 if not small else 6:
		var d := Vector3(randf_range(-1, 1), randf_range(0.1, 1.2), randf_range(-1, 1))
		puff(at + d * 0.6, randf_range(0.6, 1.1), Color(1.0, randf_range(0.42, 0.75), 0.18, 0.95), randf_range(0.3, 0.6), 4.5, d * 4.0)
	for k in 10 if not small else 7:
		var d := Vector3(randf_range(-1, 1), randf_range(0.4, 1.4), randf_range(-1, 1))
		puff(at + d, randf_range(0.7, 1.3), Color(0.12, 0.12, 0.12, 0.7), randf_range(1.2, 2.6), 1.6, d * 2.2)
