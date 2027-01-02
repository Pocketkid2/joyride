class_name Sfx
extends Node3D
## Every sound. A few are worked out in code when the game starts; guns, blasts, horns,
## sirens, tyres, crashes, doors, steps and glass are recordings of the real thing, all given to
## the public domain (see client/sounds/CREDITS.md).

const RATE := 22050
const SIRENS: Array[String] = ["siren_1", "siren_2"]
const TYRES: Array[String] = ["tyres_1", "tyres_2", "tyres_3"]
const HORNS: Array[String] = ["horn_big", "horn_wide", "horn_plain", "horn_small", "horn_truck"]
const HORN_NOTE: Array[float] = [398.0, 354.0, 396.0, 497.0, 483.0] ## what each was recorded at, in Hz; of two notes the lower
## From this weight on, in tonnes, a car has the horn and the squeal of a big one.
const BIG := 1.6
## Crashes from light to heavy, and from how many m/s on each is heard: 8, 18 and 34 mph.
const CRASHES: Array[String] = ["crash_1", "crash_2", "crash_3"]
const CRASH_FROM: Array[float] = [3.5, 8.0, 15.0]
## What each weapon sounds like. One of them at a time, never the same twice in a row.
const SHOTS: Array[Array] = [["punch"], ["shot_pistol_1", "shot_pistol_2", "shot_pistol_3"], ["shot_smg_1", "shot_smg_2", "shot_smg_3"], ["shot_shotgun_1", "shot_shotgun_2"],
		["swish"], ["swish"], ["shot_revolver_1", "shot_revolver_2"], ["shot_rifle_1", "shot_rifle_2"], ["shot_hunting_1", "shot_hunting_2"],
		["swish"], ["shot_rocket_1", "shot_rocket_2"], ["shot_machine_1", "shot_machine_2", "shot_machine_3"]]
const BLASTS: Array[String] = ["blast_1", "blast_2", "blast_3"]
const FAR_BLASTS: Array[String] = ["blast_far_1", "blast_far_2"]
const BOUNCES: Array[String] = ["bounce_1", "bounce_2", "bounce_3"]
const THUDS: Array[String] = ["thud_1", "thud_2", "thud_3"] ## a body comes down
const HOODS: Array[String] = ["hood_1", "hood_2", "hood_3", "hood_4"] ## or a car hits one
## Doors being opened and shut: those of cars, and the larger ones of trucks and vans.
const DOORS: Array[Array] = [["door_open_1", "door_open_2", "door_open_3"], ["door_shut_1", "door_shut_2", "door_shut_3"]]
const TRUCK_DOORS: Array[Array] = [["truck_open_1", "truck_open_2"], ["truck_shut_1", "truck_shut_2"]]
const HANDS: Array[String] = ["mag_out", "mag_in", "rack", "pump", "cylinder", "rounds", "shell", "mag_out_heavy", "mag_in_heavy", "bolt_heavy"] ## what loading sounds like
const STEPS: Array[String] = ["step_asphalt", "step_concrete", "step_grass"] ## each has several, numbered
## What the engine of each boat sounds like, how much higher or lower than it was recorded, and
## how loud. A sailing boat has none: there it is the water along its side.
const BOATS: Array[Array] = [["boat_fast", 1.28, -2.0], ["boat_fast", 1.12, -4.0], ["boat_fast", 1.0, 0.0], ["boat_fast", 0.94, 0.0], ["boat_fast", 0.82, 3.0],
		["boat_diesel", 1.25, -1.0], ["boat_water", 1.0, -3.0], ["boat_diesel", 0.8, 2.0], ["boat_diesel", 0.95, 1.0]]
## The same for planes and helicopters. One hears those from a long way off, and higher while
## they come nearer than when they fly away.
const AIRCRAFT: Array[Array] = [["plane_prop", 1.08, -2.0], ["plane_prop", 1.2, -3.0], ["plane_turbine", 0.92, 1.0], ["plane_turbine", 1.0, 1.0], ["plane_jet", 1.12, 1.0],
		["plane_prop", 0.82, 1.0], ["plane_jet", 0.85, 4.0], ["plane_jet", 0.95, 5.0], ["heli_small", 1.1, 0.0], ["heli_small", 0.96, 1.0], ["heli_big", 1.0, 3.0], ["heli_big", 0.9, 4.0]]
const AIR_REACH := 1500.0 ## metres
const SOUND := 340.0 ## m/s, how fast it is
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
var _jets := Voices.new()
var _quick := {} ## the cars whose siren is the quick one just now
var _siren_of := {} ## car: 0 or 1, which of the two it has
var _last_one := ""
var _crash_when := -9999
var _crash_where := Vector3.ZERO
var _crash_how := 0.0
var _steps := {} ## kind -> its recordings
var _rain: AudioStreamPlayer
var _wind: AudioStreamPlayer ## past the ears of somebody who falls
var _cloth: AudioStreamPlayer ## and over them, under a parachute
var _hose: AudioStreamPlayer ## gas that runs into one's own tank
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = 3
	_make("swish", 0.24, func(t: float) -> float: return _low(0.10 + 0.5 * sin(PI * t / 0.24)) * pow(sin(PI * t / 0.24), 2.0) * 0.8)
	_make("shells", 0.5, func(t: float) -> float:
		var s := 0.0
		for k in 6: # brass on the ground
			var from := 0.02 + k * 0.045 + (k % 3) * 0.017
			if t > from:
				s += sin(TAU * (3900.0 + 640.0 * (k * 7 % 5)) * (t - from)) * exp(-(t - from) * 60.0) * 0.22
		return s)
	_make("empty", 0.05, func(t: float) -> float: return (_noise() * 0.3 + sin(TAU * 2100.0 * t)) * exp(-t * 130.0) * 0.5)
	_make("punch", 0.14, func(t: float) -> float: return (_noise() * 0.4 + sin(TAU * 110.0 * t)) * exp(-t * 34.0) * 0.8)
	_make("click", 0.05, func(t: float) -> float: return sin(TAU * 1500.0 * t) * exp(-t * 90.0) * 0.5)
	_make("hit", 0.07, func(t: float) -> float: return sin(TAU * 880.0 * t) * exp(-t * 55.0) * 0.5)
	_make("gate", 0.35, func(t: float) -> float: return (sin(TAU * 659.3 * t) + 0.5 * sin(TAU * 988.0 * t)) * exp(-t * 14.0) * 0.32)
	_make("count", 0.22, func(t: float) -> float: return sin(TAU * 523.3 * t) * exp(-t * 16.0) * 0.45)
	_make("go", 0.6, func(t: float) -> float: return (sin(TAU * 1046.5 * t) + 0.4 * sin(TAU * 1568.0 * t)) * exp(-t * 7.0) * 0.34)
	_make("good", 0.7, func(t: float) -> float: return (sin(TAU * 392.0 * t) * exp(-t * 6.0) + (sin(TAU * 587.3 * (t - 0.11)) * exp(-(t - 0.11) * 5.0) if t > 0.11 else 0.0)) * 0.3)
	_make("bad", 0.6, func(t: float) -> float: return (sin(TAU * 220.0 * t) * exp(-t * 6.0) + (sin(TAU * 174.6 * (t - 0.14)) * exp(-(t - 0.14) * 5.0) if t > 0.14 else 0.0)) * 0.32)
	for n: int in [1, 2, 3]:
		_sounds["glass_%d" % n] = recorded("glass_%d" % n)
	for file: String in ["splash_1", "splash_2", "chute_open", "fuel_in", "fuel_out", "spray", "jets_puff"]:
		_sounds[file] = recorded(file)
	for list: Array in SHOTS + DOORS + TRUCK_DOORS + [CRASHES, BLASTS, FAR_BLASTS, BOUNCES, THUDS, HOODS, HANDS]:
		for file: String in list:
			if not _sounds.has(file):
				_sounds[file] = recorded(file)
	for kind in STEPS:
		_steps[kind] = steps_of(kind)
		for file: String in _steps[kind]:
			_sounds[file] = recorded(file)
	_make("engine", 0.5, func(t: float) -> float:
		var s := 0.0
		for h in range(1, 9):
			s += sin(TAU * 44.0 * h * t + h * h * 0.7) / h * (1.0 if h % 2 == 0 else 0.6)
		return s * 0.4 + _low(0.3) * 0.12, true)
	_make("rain", 1.5, func(_t: float) -> float: return _low(0.5) * 0.35, true)
	for k in 32:
		var p := AudioStreamPlayer3D.new()
		p.unit_size = 9.0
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
		_jets.add(_far_one(11.0, 260.0))
	_rain = AudioStreamPlayer.new()
	_rain.stream = _sounds["rain"]
	_rain.volume_db = -60.0
	add_child(_rain)
	_rain.play()
	_wind = _quiet_one("wind_fall")
	_cloth = _quiet_one("canopy")
	_hose = _quiet_one("fuel_runs")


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


## `far` makes it carry so many times further than what is heard across a street.
func at(called: String, where: Vector3, db := 0.0, pitch := 1.0, far := 1.0) -> void:
	var p := _pool[_next]
	_next = (_next + 1) % _pool.size()
	p.stream = _sounds[called]
	p.position = where
	p.volume_db = db
	p.unit_size = 9.0 * far
	p.max_distance = 260.0 * far
	p.pitch_scale = pitch * randf_range(0.95, 1.05)
	p.play()


## A weapon goes off, or cuts the air.
func shot(weapon: int, where: Vector3, db := 0.0) -> void:
	var how := WeaponDB.HOW[weapon]
	if how == WeaponDB.BULLET or how == WeaponDB.LAUNCHED:
		at(_another(SHOTS[weapon]), where, db - 1.0, 1.0, 1.7)
	else:
		at(SHOTS[weapon][0], where, db - 6.0, 0.8 if weapon == WeaponDB.BAT else 1.2 if weapon == WeaponDB.KNIFE else 1.0)


## Something goes off. From far away one hears a rumble, and later.
func blast(where: Vector3, big: bool, off: float) -> void:
	if off > 140.0:
		get_tree().create_timer(minf(off / 340.0, 2.0)).timeout.connect(func() -> void: at(_another(FAR_BLASTS), where, 2.0, 0.92 if big else 1.0, 5.0))
	else:
		at(_another(BLASTS), where, 7.0 if big else 4.0, 0.88 if big else 1.0, 2.5)


## What is heard of a hand at work, of something that bounces, or of a body that comes down.
func handle(what: String, where: Vector3, mine: bool) -> void:
	at(what, where, -9.0 if mine else -12.0)


func bounce(where: Vector3, how: float) -> void:
	at(_another(BOUNCES), where, clampf(remap(how, 1.0, 12.0, -18.0, -2.0), -18.0, -2.0))


func thud(where: Vector3, how: float) -> void:
	at(_another(THUDS), where, clampf(remap(how, 1.5, 9.0, -16.0, 0.0), -16.0, 0.0))


## Somebody is hit by a car, at so many m/s.
func thump(where: Vector3, how: float) -> void:
	at(_another(HOODS), where, clampf(remap(how, 3.5, 20.0, -7.0, 5.0), -7.0, 5.0), clampf(remap(how, 3.5, 25.0, 1.08, 0.9), 0.9, 1.08))


## A door of a vehicle, as it comes open or as it shuts.
func door(model: int, where: Vector3, shuts: bool) -> void:
	at(_another(doors_of(model)[1 if shuts else 0]), where, -2.0 if shuts else -4.0)


static func doors_of(model: int) -> Array[Array]:
	return TRUCK_DOORS if model in [CarDB.DRAY, CarDB.TILLER, CarDB.BARROW, CarDB.AMBULANCE, CarDB.FELL, CarDB.ARMORED, CarDB.PICKET, CarDB.DROVER] else DOORS


## All the recordings there are of one kind of step.
static func steps_of(kind: String) -> Array[String]:
	var out: Array[String] = []
	while ResourceLoader.exists("res://client/sounds/%s_%d.wav" % [kind, out.size() + 1]):
		out.append("%s_%d" % [kind, out.size() + 1])
	return out


## Any of them but the one before: the same twice in a row sounds like a machine.
func _another(of: Array) -> String:
	var k := randi() % of.size()
	if of[k] == _last_one:
		k = (k + 1) % of.size()
	_last_one = of[k]
	return of[k]


## What a foot sounds like on one of Island's kinds of ground.
static func step_kind(ground: int) -> String:
	match ground:
		Island.ROAD, Island.LOT:
			return "step_asphalt"
		Island.PAVING:
			return "step_concrete"
	return "step_grass"


func step(where: Vector3, ground: int, fast: bool) -> void:
	var kind := step_kind(ground)
	at(_another(_steps[kind]), where, (-28.0 if kind == "step_grass" else -20.0) + (3.0 if fast else 0.0))


## The faster the impact, the heavier the crash.
static func crash_file(how: float) -> String:
	return CRASHES[2 if how >= CRASH_FROM[2] else 1 if how >= CRASH_FROM[1] else 0]


## A car hits something, or something hits it, at so many m/s.
func crash(where: Vector3, how: float) -> void:
	# Along a wall it is many in a row: only a harder one is heard over the last.
	var now := Time.get_ticks_msec()
	if now - _crash_when < 350 and where.distance_to(_crash_where) < 9.0 and how < _crash_how * 1.4:
		return
	_crash_when = now
	_crash_where = where
	_crash_how = how
	at(crash_file(how), where, clampf(remap(how, CRASH_FROM[0], 22.0, -8.0, 5.0), -8.0, 5.0))


func flat(called: String, db := 0.0) -> void:
	var p := _flat[_next_flat]
	_next_flat = (_next_flat + 1) % _flat.size()
	p.stream = _sounds[called]
	p.volume_db = db
	p.play()


func rain(how: float) -> void:
	_rain.volume_db = linear_to_db(maxf(how * 0.35, 0.0001))


func _quiet_one(file: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = recorded(file)
	p.volume_db = -60.0
	add_child(p)
	return p


## What somebody hears who falls at so many m/s, or hangs under a parachute.
func rush(speed: float, under: bool, delta: float) -> void:
	var how := clampf((speed - FootMotor.AIR) / (FootMotor.FASTEST - FootMotor.AIR), 0.0, 1.0)
	_swell(_wind, lerpf(-26.0, -3.0, sqrt(how)) if how > 0.0 else -19.0 if under else -60.0, delta)
	_wind.pitch_scale = lerpf(0.72, 1.06, how)
	_swell(_cloth, -9.0 if under else -60.0, delta)


## Whether gas is running into what one sits in.
func pump(on: bool, delta: float) -> void:
	_swell(_hose, -11.0 if on else -60.0, delta)


static func _swell(p: AudioStreamPlayer, to: float, delta: float) -> void:
	if to <= -60.0 and not p.playing:
		return
	if not p.playing:
		p.volume_db = -36.0
		p.play(randf() * 4.0)
	p.volume_db = move_toward(p.volume_db, to, delta * (60.0 if to > p.volume_db else 90.0))
	if p.volume_db <= -59.0:
		p.stop()


## A parachute fills with a crack.
func chute(where: Vector3, mine: bool) -> void:
	if mine:
		flat("chute_open", -2.0)
	else:
		at("chute_open", where, 3.0, 1.0, 3.0)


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


## Boats have their own, and a ship an even deeper one.
static func _is_ship(model: int) -> bool:
	return CarDB.MASS[model] > 20.0


static func _horn(model: int, choice: int) -> int:
	return choice - 1 if choice > 0 else 0 if CarDB.MASS[model] >= BIG else 1


static func horn_file(model: int, choice := Settings.horn) -> String:
	if CarDB.is_craft(model):
		return "horn_ship" if _is_ship(model) else "horn_boat"
	return HORNS[_horn(model, choice)]


## The note of a car's horn in Hz: the heavier the car, the lower. A city car has 500, a
## saloon 390, a box truck 230.
static func horn_note(model: int) -> float:
	if CarDB.is_craft(model):
		return 132.0 * pow(45.0 / CarDB.MASS[model], 0.3) if _is_ship(model) else 215.0 * pow(6.5 / CarDB.MASS[model], 0.2)
	return maxf(500.0 * pow(CarDB.MASS[CarDB.WREN] / CarDB.MASS[model], 0.46), 205.0)


## How fast the recording has to run for that.
static func horn_pitch(model: int, choice := Settings.horn) -> float:
	if CarDB.is_craft(model):
		return horn_note(model) / (132.0 if _is_ship(model) else 215.0)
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
		turn.tween_interval(0.8 if file.begins_with("horn") else 1.2 if file.begins_with("tyres") else 4.0)
		turn.tween_property(p, "volume_db", -50.0, 0.2)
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
	var nears := 0.0 ## m/s at which it comes nearer
	var still := false ## its tank is empty
	var jets := false ## those at its back are on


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


## `gas` is how fast its propeller or rotor turns. An airliner is heard three times as far.
func _hear_aircraft(c: Heard) -> void:
	var kind: Array = AIRCRAFT[c.model - AirDB.FIRST]
	var p := _engines.of(c.eid, recorded(kind[0]), randf() * 2.0)
	if p == null:
		return
	p.unit_size = 26.0 if CarDB.MASS[c.model] < 10.0 else 60.0
	p.max_distance = AIR_REACH
	p.position = c.at
	var rotor := not AirDB.wings(c.model)
	var turns := clampf(c.gas, 0.0, 1.0)
	var pitch: float = kind[1] * (0.35 + 0.65 * turns if rotor else 0.72 + 0.32 * turns)
	if rotor: # it beats harder when it is quick
		pitch *= 1.0 + 0.05 * minf(c.speed / CarDB.TOP[c.model], 1.0)
	pitch *= SOUND / (SOUND - clampf(c.nears, -150.0, 150.0))
	p.pitch_scale = lerpf(p.pitch_scale, pitch, 0.3)
	p.volume_db = lerpf(p.volume_db, kind[2] + (lerpf(-26.0, 0.0, sqrt(turns)) if rotor else lerpf(-15.0, 0.0, turns)), 0.4)


## Engines, tyres, sirens and horns. `cars` has the nearest first; called 20 times a
## second.
func hear(cars: Array[Heard]) -> void:
	var run: Array[int] = []
	var slide: Array[int] = []
	var wail: Array[int] = []
	var honk: Array[int] = []
	var rush_: Array[int] = []
	for c in cars:
		if run.size() < _engines.players.size() and not c.still:
			run.append(c.eid)
			if AirDB.is_air(c.model):
				_hear_aircraft(c)
				continue
			var boat: Array = BOATS[c.model - CraftDB.FIRST] if CarDB.is_craft(c.model) else []
			var electric := c.model == CarDB.FIRETAIL
			var p := _engines.of(c.eid, recorded("motor_electric") if electric else _sounds["engine"] if boat.is_empty() else recorded(boat[0]), randf() * 0.4)
			if p != null:
				p.unit_size = 5.0 if boat.is_empty() else 9.0
				p.max_distance = 80.0 if boat.is_empty() else 220.0
			if p != null and not boat.is_empty():
				var fast := minf(c.speed / CarDB.TOP[c.model], 1.0)
				var works := c.gas * 0.6 + fast * 0.4 if boat[0] != "boat_water" else fast
				p.position = c.at
				p.pitch_scale = lerpf(p.pitch_scale, boat[1] * (0.42 + 0.62 * works if boat[0] == "boat_fast" else 0.62 + 0.5 * works), 0.25)
				p.volume_db = lerpf(p.volume_db, boat[2] + lerpf(-13.0 if boat[0] != "boat_water" else -30.0, -2.0, works), 0.4)
			elif p != null and electric: # it has no gears: the faster, the higher
				p.position = c.at
				p.pitch_scale = lerpf(p.pitch_scale, 0.34 + minf(c.speed, 90.0) * 0.021, 0.3)
				p.volume_db = lerpf(p.volume_db, -24.0 + minf(c.speed, 25.0) * 0.45 + c.gas * 5.0, 0.4)
			elif p != null:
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
		if c.jets and rush_.size() < _jets.players.size():
			rush_.append(c.eid)
			var p := _jets.of(c.eid, recorded("jets"), randf() * 2.0)
			if p != null:
				p.position = c.at
				p.pitch_scale = 0.92
				p.volume_db = lerpf(p.volume_db, -2.0, 0.5)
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
	_jets.rest(rush_)
