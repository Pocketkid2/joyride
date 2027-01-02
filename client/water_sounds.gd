class_name WaterSounds
extends Node3D
## The surf at the shore and the murmur of the rivers. Each comes from where the nearest water
## is, and gets louder as one comes closer. One looks for it a few times a second only.

const EACH := 0.2 ## seconds
const SURF := 58.0 ## metres from the edge of the sea from which on one hears nothing of it
const RIVER := 26.0
const ALL_ROUND: Array[Vector2] = [Vector2.ZERO, Vector2(15, 0), Vector2(-15, 0), Vector2(0, 15), Vector2(0, -15), Vector2(11, 11), Vector2(-11, 11), Vector2(11, -11), Vector2(-11, -11)]

var plan: Island
var _surf := _one("surf")
var _river := _one("river")
var _due := 0.0
var _surf_to := -60.0
var _river_to := -60.0


func _init(p_plan: Island) -> void:
	plan = p_plan


func _one(file: String) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.stream = Sfx.recorded(file)
	p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED # see _look_for
	p.panning_strength = 0.6
	p.volume_db = -60.0
	add_child(p)
	return p


func follow(ear: Vector3, delta: float) -> void:
	_due -= delta
	if _due <= 0.0:
		_due = EACH
		_look_for(ear)
	_swell(_surf, _surf_to, delta)
	_swell(_river, _river_to, delta)


func _look_for(ear: Vector3) -> void:
	_surf_to = -60.0
	_river_to = -60.0
	var shore := surf_near(plan, ear)
	if shore.w < SURF:
		_surf.position = Vector3(shore.x, shore.y, shore.z)
		_surf_to = lerpf(-5.0, -34.0, pow(clampf((shore.w - 4.0) / (SURF - 4.0), 0.0, 1.0), 0.75))
	var best := RIVER
	for d in ALL_ROUND:
		var at := ear + Vector3(d.x, 0.0, d.y)
		var r := plan.river_at(at.x, at.z)
		if r.y > 100.0:
			continue
		var off := Vector2(d.length() + maxf(r.y - r.z, 0.0) * (1.0 if d == Vector2.ZERO else 0.7), ear.y - 1.5 - r.x).length()
		if off < best:
			best = off
			_river.position = Vector3(at.x, r.x, at.z)
			_river.pitch_scale = lerpf(1.3, 0.95, clampf(r.z / 4.0, 0.0, 1.0)) # a brook sounds higher
			_river_to = lerpf(-9.0, -34.0, pow(off / RIVER, 0.8)) - 7.0 * (1.0 - clampf(r.z / 1.5, 0.0, 1.0))


## The nearest place where waves run up on sand, and how far that is; 1e9 where there is none. Before
## a wall they only lap.
static func surf_near(plan: Island, ear: Vector3) -> Vector4:
	const D := 3.0
	var off := plan.coast_at(ear.x, ear.z)
	if absf(off) > SURF:
		return Vector4(0, 0, 0, 1e9)
	var up := Vector2(plan.coast_at(ear.x + D, ear.z) - plan.coast_at(ear.x - D, ear.z), plan.coast_at(ear.x, ear.z + D) - plan.coast_at(ear.x, ear.z - D)).normalized()
	var at := Vector2(ear.x, ear.z) - up * off
	var sand := at + up * 5.0
	if plan.look(sand.x, sand.y).y != Island.SAND:
		return Vector4(0, 0, 0, 1e9)
	return Vector4(at.x, Island.WATER_Y, at.y, Vector2(off, maxf(ear.y - 4.0, 0.0)).length())


static func _swell(p: AudioStreamPlayer3D, to: float, delta: float) -> void:
	if to <= -60.0 and not p.playing:
		return
	if not p.playing:
		p.volume_db = -45.0
		p.play(randf() * 5.0)
	p.volume_db = move_toward(p.volume_db, to, delta * 24.0)
	if p.volume_db <= -52.0 and to <= -60.0:
		p.stop()
