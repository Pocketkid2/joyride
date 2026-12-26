class_name Sfx
extends Node3D
## Every sound, worked out in code when the game starts. There is nothing to
## download, and nothing whose licence anybody has to look up.

const RATE := 22050

var _sounds := {}
var _pool: Array[AudioStreamPlayer3D] = []
var _flat: Array[AudioStreamPlayer] = []
var _next := 0
var _next_flat := 0
var _engines: Array[AudioStreamPlayer3D] = []
var _sirens: Array[AudioStreamPlayer3D] = []
var _skids: Array[AudioStreamPlayer3D] = []
var _rain: AudioStreamPlayer
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = 3
	_make("tern", 0.32, func(t: float) -> float: return _noise() * exp(-t * 26.0) * 0.9 + sin(TAU * 95.0 * t * exp(-t * 5.0)) * exp(-t * 17.0) * 0.8)
	_make("rook", 0.2, func(t: float) -> float: return _noise() * exp(-t * 38.0) * 0.8 + sin(TAU * 125.0 * t * exp(-t * 6.0)) * exp(-t * 26.0) * 0.6)
	_make("breaker", 0.6, func(t: float) -> float: return _noise() * exp(-t * 11.0) * 0.95 + sin(TAU * 62.0 * t * exp(-t * 4.0)) * exp(-t * 9.0))
	_make("punch", 0.14, func(t: float) -> float: return (_noise() * 0.4 + sin(TAU * 110.0 * t)) * exp(-t * 34.0) * 0.8)
	_make("step", 0.08, func(t: float) -> float: return (_noise() * 0.5 + sin(TAU * 140.0 * t) * 0.5) * exp(-t * 60.0) * 0.4)
	_make("crash", 0.5, func(t: float) -> float: return _noise() * exp(-t * 12.0) * 0.8 + sin(TAU * 410.0 * t) * sin(TAU * 633.0 * t) * exp(-t * 15.0) * 0.4 + sin(TAU * 70.0 * t) * exp(-t * 14.0) * 0.7)
	_make("boom", 2.0, func(t: float) -> float: return _low(0.12) * exp(-t * 2.2) * 2.6 + sin(TAU * 42.0 * t * exp(-t * 0.8)) * exp(-t * 3.0) * 0.8)
	_make("door", 0.2, func(t: float) -> float: return (_noise() * 0.35 + sin(TAU * 88.0 * t)) * exp(-t * 30.0) * 0.8)
	_make("click", 0.05, func(t: float) -> float: return sin(TAU * 1500.0 * t) * exp(-t * 90.0) * 0.5)
	_make("hit", 0.07, func(t: float) -> float: return sin(TAU * 880.0 * t) * exp(-t * 55.0) * 0.5)
	_make("good", 0.7, func(t: float) -> float: return (sin(TAU * 392.0 * t) * exp(-t * 6.0) + (sin(TAU * 587.3 * (t - 0.11)) * exp(-(t - 0.11) * 5.0) if t > 0.11 else 0.0)) * 0.3)
	_make("bad", 0.6, func(t: float) -> float: return (sin(TAU * 220.0 * t) * exp(-t * 6.0) + (sin(TAU * 174.6 * (t - 0.14)) * exp(-(t - 0.14) * 5.0) if t > 0.14 else 0.0)) * 0.32)
	_make("engine", 0.5, func(t: float) -> float:
		var s := 0.0
		for h in range(1, 9):
			s += sin(TAU * 44.0 * h * t + h * h * 0.7) / h * (1.0 if h % 2 == 0 else 0.6)
		return s * 0.4 + _low(0.3) * 0.12, true)
	_make("horn", 0.5, func(t: float) -> float: return clampf((sin(TAU * 370.0 * t) + sin(TAU * 466.0 * t)) * 1.6, -1.0, 1.0) * 0.3, true)
	# Two notes that swing into one another.
	_make("siren", 2.0, func(t: float) -> float: return sin(TAU * 620.0 * t - 80.0 * cos(TAU * 0.5 * t) / 0.5) * 0.3 + sin(TAU * 930.0 * t - 120.0 * cos(TAU * 0.5 * t) / 0.5) * 0.1, true)
	# Rubber that lets go: a few notes that tremble, on top of a hiss.
	_make("skid", 1.0, func(t: float) -> float:
		var shake := 2.2 * sin(TAU * 31.0 * t) + 1.3 * sin(TAU * 47.0 * t)
		return (sin(TAU * 742.0 * t + shake) + 0.7 * sin(TAU * 988.0 * t + shake * 1.4) + 0.4 * sin(TAU * 1467.0 * t - shake)) * 0.14 + _low(0.6) * 0.16, true)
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
		_engines.append(_loop("engine", 5.0, 80.0))
	for k in 2:
		_sirens.append(_loop("siren", 16.0, 300.0))
		_skids.append(_loop("skid", 6.0, 110.0))
	_sirens.append(_loop("horn", 10.0, 120.0))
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


func _loop(called: String, size: float, reach: float) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.stream = _sounds[called]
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


func flat(called: String, db := 0.0) -> void:
	var p := _flat[_next_flat]
	_next_flat = (_next_flat + 1) % _flat.size()
	p.stream = _sounds[called]
	p.volume_db = db
	p.play()


func rain(how: float) -> void:
	_rain.volume_db = linear_to_db(maxf(how * 0.35, 0.0001))


## Engines, tyres, sirens and horns of the nearest cars. `cars` has the nearest first:
## [place, speed, gas, siren, horn, how far off, whether it skids].
func hear(cars: Array) -> void:
	for k in _engines.size():
		var p := _engines[k]
		if k >= cars.size():
			p.stop()
			continue
		var speed: float = cars[k][1]
		var gear := fmod(speed, 13.0) / 13.0
		p.position = cars[k][0]
		p.pitch_scale = lerpf(p.pitch_scale, 0.75 + gear * 0.85 + minf(speed, 50.0) * 0.012 + cars[k][2] * 0.12, 0.25)
		p.volume_db = -13.0 + cars[k][2] * 5.0 + minf(speed, 30.0) * 0.12
		if not p.playing:
			p.play(randf() * 0.4)
	var skid := 0
	for c: Array in cars:
		if c[6] and skid < _skids.size():
			var p := _skids[skid]
			p.position = c[0]
			p.pitch_scale = 0.8 + minf(c[1], 30.0) * 0.012
			p.volume_db = lerpf(p.volume_db, -14.0 + minf(c[1], 25.0) * 0.4, 0.5)
			if not p.playing:
				p.volume_db = -30.0
				p.play(randf())
			skid += 1
	for k in range(skid, _skids.size()):
		if _skids[k].playing:
			_skids[k].volume_db -= 8.0
			if _skids[k].volume_db < -45.0:
				_skids[k].stop()
	var many := 0
	var horn: Variant = null
	for c: Array in cars:
		if c[3] and many < 2:
			_sirens[many].position = c[0]
			if not _sirens[many].playing:
				_sirens[many].play(many * 0.7)
			many += 1
		if c[4] and horn == null:
			horn = c[0]
	for k in range(many, 2):
		_sirens[k].stop()
	if horn != null:
		_sirens[2].position = horn
		if not _sirens[2].playing:
			_sirens[2].play()
	else:
		_sirens[2].stop()
