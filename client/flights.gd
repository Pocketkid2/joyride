class_name Flights
extends Node3D
## Grenades and rockets as one sees them. Everybody works out by the same rules where they
## are, see Flyer; the server says where they go off. One's own are there at once, and take
## the server's number when that comes.

const WAITS := 1.5 ## seconds for the server's word, after it is over here


class One:
	var flyer: Flyer
	var node: MeshInstance3D
	var mine := false ## and the server's number for it has not come
	var over := -1.0 ## seconds since it ended here
	var shown := false ## the blast has been seen
	var off := Vector3.ZERO ## what is left of the last correction


signal burst(at: Vector3, size: int)

var plan: Island
var fx: Fx
var sfx: Sfx
var all: Array[One] = []
var _tick := 0


func _add(f: Flyer) -> One:
	var o := One.new()
	o.flyer = f
	o.node = MeshInstance3D.new()
	o.node.mesh = _mesh(f.weapon)
	add_child(o.node)
	all.append(o)
	_show(o, 1.0)
	return o


static var _meshes := {}


static func _mesh(weapon: int) -> Mesh:
	if not _meshes.has(weapon):
		_meshes[weapon] = MeshKit.to_mesh(GunKit.flying(weapon), Looks.material("prop"))
	return _meshes[weapon]


static func forget() -> void:
	_meshes.clear()


## One that has just left one's own hand.
func let_go(f: Flyer) -> void:
	_add(f).mine = true


## The server tells of one. Whether it has just been fired by somebody else.
func told(f: Flyer, my_eid: int) -> bool:
	for o in all:
		if o.flyer.num == f.num:
			o.off = o.node.position - f.pos
			o.flyer = f
			o.over = -1.0
			return false
	if f.who == my_eid:
		for o in all:
			if o.mine and o.flyer.weapon == f.weapon:
				o.mine = false
				o.flyer.num = f.num
				return false
	_add(f)
	return f.who != my_eid


## The server says that one went off. Whether that is news.
func ends(num: int, at: Vector3) -> bool:
	if num == 0:
		return true
	for o in all:
		if o.flyer.num == num or o.mine and o.shown and o.flyer.pos.distance_to(at) < 3.0:
			var news := not o.shown or o.flyer.pos.distance_to(at) > 3.0
			_drop(o)
			return news
	return true


func _drop(o: One) -> void:
	o.node.queue_free()
	all.erase(o)


## Every tick.
func step(dt: float) -> void:
	_tick += 1
	for o: One in all.duplicate():
		if o.over >= 0.0:
			o.over += dt
			if o.over > WAITS:
				_drop(o)
			continue
		var fast := o.flyer.vel.length()
		var over := o.flyer.step(plan, dt)
		if o.flyer.hit:
			sfx.bounce(o.flyer.pos, fast)
		if o.flyer.weapon != WeaponDB.GRENADE and _tick % 2 == 0:
			fx.trail(o.flyer.pos, o.flyer.vel)
		if over:
			o.over = 0.0
			if o.flyer.weapon != WeaponDB.GRENADE:
				o.node.visible = false
				if o.flyer.who == 0 and o.flyer.left > 0.0: # my own
					o.shown = true
					burst.emit(o.flyer.pos, Flyer.ROCKET)


## Every picture.
func follow(f: float, delta: float) -> void:
	for o in all:
		o.off *= exp(-10.0 * delta)
		_show(o, f if o.over < 0.0 else 1.0)


func _show(o: One, f: float) -> void:
	var way := o.flyer.vel
	o.node.position = o.flyer.past.lerp(o.flyer.pos, f) + o.off
	if way.length_squared() < 0.01:
		return
	if o.flyer.weapon == WeaponDB.GRENADE: # it tumbles
		o.node.rotate_object_local(Vector3(0.8, 0.3, 0.52), way.length() * 0.012)
	else:
		o.node.basis = Basis.looking_at(way, Vector3.UP if absf(way.normalized().y) < 0.98 else Vector3.RIGHT)
