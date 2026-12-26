class_name Sfx
extends Node3D
## Every sound. Most are worked out in code when the game starts; horns, sirens, tyres,
## crashes, steps and glass are recordings of the real thing, all given to the public domain
## (see client/sounds/CREDITS.md).

const RATE := 22050
const SIRENS: Array[String] = ["siren_1", "siren_2"]
const TYRES: Array[String] = ["tyres_1", "tyres_2", "tyres_3"]
const HORNS: Array[String] = ["horn_big", "horn_wide", "horn_plain", "horn_small", "horn_truck"]
const HORN_NOTE: Array[float] = [398.0, 354.0, 396.0, 497.0, 483.0] ## what each was recorded at, in Hz; of two notes the lower
## From this weight on, in tonnes, a car has the horn and the squeal of a big one.
const BIG := 1.6
const CRASHES: Array[String] = ["crash_1", "crash_2", "crash_3"]
const BUMPS: Array[String] = ["bump_1", "bump_2", "bump_3", "bump_4", "bump_5"]
const HARD := 9.0 ## from this many m/s on it is a crash and no bump
const STEPS: Array[String] = ["step_concrete", "step_asphalt", "step_rubber"] ## each has several, numbered
const GRASS := "step_grass"
const STEP_NAMES: Array[String] = ["Concrete", "Asphalt", "Rubber soles"]
const CRASH_NAMES: Array[String] = ["All, by force", "Two cars", "Long smash", "With glass"]
## What the menus call the choices. The first is a mix, and what the game comes with.
const SIREN_NAMES: Array[String] = ["Both, by car", "Wail", "Lower wail"]
const TYRE_NAMES: Array[String] = ["Both, by size", "Long squeal", "Hard squeal", "Burnout"]
const HORN_NAMES: Array[String] = ["Both, by size", "Full", "Bright", "Single", "Short", "Bus"]

var _sounds := {}
var _pool: Array[AudioStreamPlayer3D] = []
var _flat: Array[AudioStreamPlayer] = []
var _next := 0
var _next_flat := 0
var _engines := Voices.new()
var _sirens := Voices.new()
var _skids := Voices.new()
var _horns := Voices.new()
var _quick := {} ## the cars whose siren is the quick one just now
var _siren_of := {} ## car: 0 or 1, which of the two it has
var _last_one := ""
var _crash_when := -9999
var _crash_where := Vector3.ZERO
var _crash_how := 0.0
var _steps := {} ## kind -> its recordings
var _rain: AudioStreamPlayer
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = 3
	_make("tern", 0.32, func(t: float) -> float: return _noise() * exp(-t * 26.0) * 0.9 + sin(TAU * 95.0 * t * exp(-t * 5.0)) * exp(-t * 17.0) * 0.8)
	_make("rook", 0.2, func(t: float) -> float: return _noise() * exp(-t * 38.0) * 0.8 + sin(TAU * 125.0 * t * exp(-t * 6.0)) * exp(-t * 26.0) * 0.6)
	_make("breaker", 0.6, func(t: float) -> float: return _noise() * exp(-t * 11.0) * 0.95 + sin(TAU * 62.0 * t * exp(-t * 4.0)) * exp(-t * 9.0))
	_make("punch", 0.14, func(t: float) -> float: return (_noise() * 0.4 + sin(TAU * 110.0 * t)) * exp(-t * 34.0) * 0.8)
	_make("boom", 2.0, func(t: float) -> float: return _low(0.12) * exp(-t * 2.2) * 2.6 + sin(TAU * 42.0 * t * exp(-t * 0.8)) * exp(-t * 3.0) * 0.8)
	_make("door", 0.2, func(t: float) -> float: return (_noise() * 0.35 + sin(TAU * 88.0 * t)) * exp(-t * 30.0) * 0.8)
	_make("click", 0.05, func(t: float) -> float: return sin(TAU * 1500.0 * t) * exp(-t * 90.0) * 0.5)
	_make("hit", 0.07, func(t: float) -> float: return sin(TAU * 880.0 * t) * exp(-t * 55.0) * 0.5)
	_make("good", 0.7, func(t: float) -> float: return (sin(TAU * 392.0 * t) * exp(-t * 6.0) + (sin(TAU * 587.3 * (t - 0.11)) * exp(-(t - 0.11) * 5.0) if t > 0.11 else 0.0)) * 0.3)
	_make("bad", 0.6, func(t: float) -> float: return (sin(TAU * 220.0 * t) * exp(-t * 6.0) + (sin(TAU * 174.6 * (t - 0.14)) * exp(-(t - 0.14) * 5.0) if t > 0.14 else 0.0)) * 0.32)
	for n: int in [1, 2, 3]:
		_sounds["glass_%d" % n] = recorded("glass_%d" % n)
	for file in CRASHES + BUMPS:
		_sounds[file] = recorded(file)
	for kind: String in STEPS + ([GRASS] as Array[String]):
		_steps[kind] = steps_of(kind)
		for file: String in _steps[kind]:
			_sounds[file] = recorded(file)
	_make("engine", 0.5, func(t: float) -> float:
		var s := 0.0
		for h in range(1, 9):
			s += sin(TAU * 44.0 * h * t + h * h * 0.7) / h * (1.0 if h % 2 == 0 else 0.6)
		return s * 0.4 + _low(0.3) * 0.12, true)
	_make("rain", 1.5, func(_t: float) -> float: return _low(0.5) * 0.35, true)
	for k in 20:
		var p := AudioStreamPlayer3D.new()
		p.unit_size = 9.0
		p.max_distance = 260.0
		add_child(p)
		_pool.append(p)
	for k in 5:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_flat.append(p)
	for k in 6:
		_engines.add(_far_one(5.0, 80.0))
	for k in 3:
		_sirens.add(_far_one(18.0, 420.0))
		_skids.add(_far_one(8.0, 130.0))
		_horns.add(_far_one(10.0, 160.0))
	_rain = AudioStreamPlayer.new()
	_rain.stream = _sounds["rain"]
	_rain.volume_db = -60.0
	add_child(_rain)
	_rain.play()


var _low_was := 0.0


func _noise() -> float:
	return _rng.randf_range(-1.0, 1.0)


## Noise with its edge taken off: less of `share` is duller.
func _low(share: float) -> float:
	_low_was = lerpf(_low_was, _noise(), share)
	return _low_was


func _make(called: String, seconds: float, f: Callable, loops := false) -> void:
	var n := int(seconds * RATE)
	var data := PackedByteArray()
	data.resize(n * 2)
	for k in n:
		var x: float = f.call(float(k) / RATE)
		if not loops:
			x *= minf(1.0, minf(k / 20.0, (n - k) / 200.0))
		data.encode_s16(k * 2, int(clampf(x, -1.0, 1.0) * 32000.0))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = RATE
	s.data = data
	if loops:
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_end = n
	_sounds[called] = s


## `size` metres off it is as loud as it was made, and at `reach` it is gone.
func _far_one(size: float, reach: float) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.unit_size = size
	p.max_distance = reach
	add_child(p)
	return p


func at(called: String, where: Vector3, db := 0.0, pitch := 1.0) -> void:
	var p := _pool[_next]
	_next = (_next + 1) % _pool.size()
	p.stream = _sounds[called]
	p.position = where
	p.volume_db = db
	p.pitch_scale = pitch * randf_range(0.95, 1.05)
	p.play()


## All the recordings there are of one kind of step.
static func steps_of(kind: String) -> Array[String]:
	var out: Array[String] = []
	while ResourceLoader.exists("res://client/sounds/%s_%d.wav" % [kind, out.size() + 1]):
		out.append("%s_%d" % [kind, out.size() + 1])
	return out


## Any of them but the one before: the same twice in a row sounds like a machine.
func _another(of: Array[String]) -> String:
	var k := randi() % of.size()
	if of[k] == _last_one:
		k = (k + 1) % of.size()
	_last_one = of[k]
	return of[k]


## A foot on the ground, which is one of Island's kinds.
func step(where: Vector3, ground: int, fast: bool) -> void:
	var soft := ground in [Island.GRASS, Island.DIRT, Island.SAND]
	at(_another(_steps[GRASS if soft else STEPS[Settings.steps]]), where, (-9.0 if soft else -7.0) + (3.0 if fast else 0.0))


## A car hits something, or something hits it, at so many m/s.
func crash(where: Vector3, how: float) -> void:
	# Along a wall it is many in a row: only a harder one is heard over the last.
	var now := Time.get_ticks_msec()
	if now - _crash_when < 350 and where.distance_to(_crash_where) < 9.0 and how < _crash_how * 1.4:
		return
	_crash_when = now
	_crash_where = where
	_crash_how = how
	if how < HARD:
		at(_another(BUMPS), where, clampf(how - HARD, -9.0, -1.0))
	else:
		at(_another(CRASHES) if Settings.crash == 0 else CRASHES[Settings.crash - 1], where, clampf(how * 0.4 - 6.0, -2.0, 6.0))


func flat(called: String, db := 0.0) -> void:
	var p := _flat[_next_flat]
	_next_flat = (_next_flat + 1) % _flat.size()
	p.stream = _sounds[called]
	p.volume_db = db
	p.play()


func rain(how: float) -> void:
	_rain.volume_db = linear_to_db(maxf(how * 0.35, 0.0001))


## The two sirens take turns, so that the first two police cars of a chase never sound
## the same, and a car keeps the one it was given.
func siren_file(eid: int, choice := Settings.siren) -> String:
	if not _siren_of.has(eid):
		_siren_of[eid] = _siren_of.size() % 2
	return SIRENS[choice - 1 if choice > 0 else _siren_of[eid]]


## Of the two squeals the second is the lower one.
static func tyres_file(model: int, choice := Settings.tyres) -> String:
	return TYRES[choice - 1 if choice > 0 else 1 if CarDB.MASS[model] >= BIG else 0]


## How fast that has to run: as it is for a saloon, a tenth faster for a city car and a
## fifth slower for a box truck.
static func tyres_pitch(model: int) -> float:
	return pow(CarDB.MASS[CarDB.HERON] / CarDB.MASS[model], 0.2)


static func _horn(model: int, choice: int) -> int:
	return choice - 1 if choice > 0 else 0 if CarDB.MASS[model] >= BIG else 1


static func horn_file(model: int, choice := Settings.horn) -> String:
	return HORNS[_horn(model, choice)]


## The note of a car's horn in Hz: the heavier the car, the lower. A city car has 500, a
## saloon 390, a box truck 230.
static func horn_note(model: int) -> float:
	return 500.0 * pow(CarDB.MASS[CarDB.WREN] / CarDB.MASS[model], 0.46)


## How fast the recording has to run for that.
static func horn_pitch(model: int, choice := Settings.horn) -> float:
	return horn_note(model) / HORN_NOTE[_horn(model, choice)]


static func recorded(file: String) -> AudioStream:
	return load("res://client/sounds/%s.wav" % file)


## Lets the player hear recordings in a menu, where there may be no game: one after the
## other, each given as its file and how fast it runs.
static func try_out(tree: SceneTree, those: Array, db := -6.0) -> void:
	var before := tree.root.get_node_or_null("TryOut")
	if before != null:
		before.name = "Over"
		before.queue_free()
	var p := AudioStreamPlayer.new()
	p.name = "TryOut"
	p.process_mode = Node.PROCESS_MODE_ALWAYS
	tree.root.add_child(p)
	var turn := p.create_tween()
	for one: Array in those:
		var file: String = one[0]
		turn.tween_callback(func() -> void:
			p.stream = recorded(file)
			p.pitch_scale = one[1]
			p.volume_db = db
			p.play())
		turn.tween_interval(0.3 if file.begins_with("step") else 0.5 if file.begins_with("bump") else 0.8 if file.begins_with("horn") else 1.2 if file.begins_with("tyres") else 2.4 if file.begins_with("crash") else 4.0)
		turn.tween_property(p, "volume_db", -50.0, 0.2 if not file.begins_with("step") else 0.1)
	turn.tween_callback(p.queue_free)


## What the nearest cars are doing that makes a noise.
class Heard:
	var eid := 0
	var model := 0
	var at := Vector3.ZERO
	var speed := 0.0
	var gas := 0.0
	var siren := false
	var horn := false
	var slides := 0.0 ## how hard its tyres drag over a road, 0 to 1
	var off := 0.0 ## metres to the ear


## A few players for one kind of loop. Each stays with its car for as long as that
## makes the noise, and fades out after it.
class Voices:
	var players: Array[AudioStreamPlayer3D] = []
	var whose := PackedInt32Array()

	func add(p: AudioStreamPlayer3D) -> void:
		players.append(p)
		whose.append(0)

	## The player for this car: its own, or a free one that `stream` begins on.
	func of(eid: int, stream: AudioStream, from := 0.0) -> AudioStreamPlayer3D:
		var k := whose.find(eid)
		if k < 0:
			k = whose.find(0)
			if k < 0:
				return null
			whose[k] = eid
			players[k].stream = stream
			players[k].volume_db = -30.0
			players[k].play(from)
		return players[k]

	func rest(still: Array[int]) -> void:
		for k in players.size():
			if whose[k] != 0 and not still.has(whose[k]):
				players[k].volume_db -= 9.0
				if players[k].volume_db < -48.0:
					players[k].stop()
					whose[k] = 0


## Engines, tyres, sirens and horns. `cars` has the nearest first; called 20 times a
## second.
func hear(cars: Array[Heard]) -> void:
	var run: Array[int] = []
	var slide: Array[int] = []
	var wail: Array[int] = []
	var honk: Array[int] = []
	for c in cars:
		if run.size() < _engines.players.size():
			run.append(c.eid)
			var p := _engines.of(c.eid, _sounds["engine"], randf() * 0.4)
			if p != null:
				var gear := fmod(c.speed, 13.0) / 13.0
				p.position = c.at
				p.pitch_scale = lerpf(p.pitch_scale, 0.75 + gear * 0.85 + minf(c.speed, 50.0) * 0.012 + c.gas * 0.12, 0.25)
				p.volume_db = lerpf(p.volume_db, -13.0 + c.gas * 5.0 + minf(c.speed, 30.0) * 0.12, 0.5)
		if c.slides > 0.0 and slide.size() < _skids.players.size():
			slide.append(c.eid)
			var p := _skids.of(c.eid, recorded(tyres_file(c.model)), 0.0)
			if p != null:
				p.position = c.at
				# Rubber sings higher the faster it is dragged along.
				p.pitch_scale = lerpf(p.pitch_scale, tyres_pitch(c.model) * (0.86 + minf(c.speed, 35.0) * 0.006 + randf_range(-0.03, 0.03)), 0.3)
				p.volume_db = lerpf(p.volume_db, lerpf(-15.0, -1.0, c.slides), 0.45)
		if c.siren and wail.size() < _sirens.players.size():
			wail.append(c.eid)
			# They change to the quick one when they are about to be there.
			var quick: bool = c.off < 45.0 if not _quick.has(c.eid) else c.off < 75.0
			var p := _sirens.of(c.eid, recorded(siren_file(c.eid)), fmod(c.eid * 0.73, 4.0))
			if p != null:
				if quick != _quick.has(c.eid):
					p.stream = recorded("siren_yelp" if quick else siren_file(c.eid))
					p.play()
					if quick:
						_quick[c.eid] = true
					else:
						_quick.erase(c.eid)
				p.position = c.at
				p.volume_db = lerpf(p.volume_db, -3.0, 0.5)
		if c.horn and honk.size() < _horns.players.size():
			honk.append(c.eid)
			var p := _horns.of(c.eid, recorded(horn_file(c.model)))
			if p != null:
				if p.volume_db < -8.0:
					if p.volume_db < -31.0: # pressed again while the last one fades
						p.play()
					p.volume_db = 0.0
				p.pitch_scale = horn_pitch(c.model)
				p.position = c.at
	for eid: int in _quick.keys():
		if not wail.has(eid):
			_quick.erase(eid)
	_engines.rest(run)
	_skids.rest(slide)
	_sirens.rest(wail)
	_horns.rest(honk)
