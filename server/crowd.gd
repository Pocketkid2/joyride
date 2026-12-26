class_name Crowd
extends RefCounted
## People on the pavements. They walk from corner to corner, cross when the light
## lets them, run from trouble, and tell the police what they have seen.

const PER_PLAYER := 24
const MOST := 260
const LIE_TICKS := 15 * 60

var game: GameServer
var walkers: Array[Person] = []
var _rng := RandomNumberGenerator.new()
var _axes := PackedInt32Array()


func _init(p_game: GameServer) -> void:
	game = p_game
	_rng.randomize()


func step(dt: float) -> void:
	for p in walkers:
		if p.st.alive and not p.gone:
			_walk(p, dt)
	for k in range(walkers.size() - 1, -1, -1):
		if walkers[k].gone:
			walkers.remove_at(k)


func _walk(p: Person, dt: float) -> void:
	var goal := game.graph.corner_uv(p.to_corner)
	var way := goal - p.uv
	var left := way.length()
	p.scared = maxf(p.scared - dt, 0.0)
	var speed := 5.4 if p.scared > 0.0 else p.pace
	if left < speed * dt + 0.05:
		p.uv = goal
		_choose(p)
		return
	# Before stepping into a road, wait for its light. Nobody waits while running.
	if p.scared <= 0.0 and p.to_corner >> 2 == p.from_corner >> 2 and p.uv.distance_to(game.graph.corner_uv(p.from_corner)) < 0.3:
		var axis := 0 if (p.to_corner ^ p.from_corner) & 1 else 1
		var node := p.to_corner >> 2
		if game.graph.has_light(node) and RoadGraph.light(node, axis, game.tick) != 2:
			p.st.vel = Vector3.ZERO
			return
	var before := p.st.pos
	p.uv += way / left * speed * dt
	var w := game.plan.to_world(p.uv.x, p.uv.y)
	p.st.pos = Vector3(w.x, game.plan.ground(w.x, w.y).x, w.y)
	p.st.vel = (p.st.pos - before) / dt
	p.st.vel.y = 0.0
	p.st.yaw = atan2(-p.st.vel.x, -p.st.vel.z)
	p.pos = p.st.pos
	p.yaw = p.st.yaw


func _choose(p: Person) -> void:
	var on := game.graph.walks(p.to_corner, _axes)
	var best := -1
	var most := -1e9
	for k in on.size():
		if on[k] == p.from_corner and on.size() > 1:
			continue
		var score := _rng.randf() - (0.45 if _axes[k] >= 0 else 0.0)
		if p.scared > 0.0:
			var c := game.graph.corner_uv(on[k])
			score = c.distance_to(game.plan.to_city(p.scare_from.x, p.scare_from.z)) * 0.01 + _rng.randf() * 0.1
		if score > most:
			most = score
			best = on[k]
	p.from_corner = p.to_corner
	p.to_corner = best if best >= 0 else p.from_corner


## Something frightening happened. Whoever is near runs.
func scare(at: Vector3, reach: float) -> void:
	for p in walkers:
		if p.st.alive and p.pos.distance_squared_to(at) < reach * reach:
			if p.scared <= 0.0 and p.to_corner >> 2 != p.from_corner >> 2:
				var c := game.plan.to_city(at.x, at.z)
				if game.graph.corner_uv(p.to_corner).distance_to(c) < game.graph.corner_uv(p.from_corner).distance_to(c):
					var t := p.to_corner
					p.to_corner = p.from_corner
					p.from_corner = t
			p.scared = _rng.randf_range(6.0, 11.0)
			p.scare_from = at


## Whether anybody alive could have seen that.
func witness(at: Vector3, reach: float) -> bool:
	for p in walkers:
		if p.st.alive and p.pos.distance_squared_to(at) < reach * reach and game.plan.clear(p.pos + Vector3(0, 1.6, 0), at + Vector3(0, 1.3, 0)):
			return true
	return false


func populate() -> void:
	for p in walkers:
		var far := game.nearest_player(p.pos)
		if far > NetConfig.SEE_PEOPLE + 25.0 or not p.st.alive and game.tick - p.dead_since > LIE_TICKS:
			game.remove(p)
	for pl: ServerPlayer in game.players.values():
		var around := 0
		for p in walkers:
			if p.pos.distance_squared_to(pl.body.pos) < 19600.0:
				around += 1
		for tries in 4:
			if around >= PER_PLAYER or walkers.size() >= MOST:
				break
			var fresh := pl.near.is_empty()
			var a := _rng.randf() * TAU
			var r := _rng.randf_range(14.0 if fresh else 70.0, 125.0)
			if _spawn_near(pl.body.pos + Vector3(cos(a) * r, 0, sin(a) * r), 10.0 if fresh else 62.0):
				around += 1


func _spawn_near(at: Vector3, least: float) -> bool:
	var node := game.graph.closest_node(at)
	var from := node * 4 + _rng.randi_range(0, 3)
	var on := game.graph.walks(from, _axes)
	var k := _rng.randi() % on.size()
	if _axes[k] >= 0:
		return false
	var uv := game.graph.corner_uv(from).lerp(game.graph.corner_uv(on[k]), _rng.randf())
	var p := game.plan.at(uv.x, uv.y)
	if game.nearest_player(p) < least:
		return false
	var who := spawn(uv, from, on[k], _rng.randi())
	who.st.pos = p
	who.pos = p
	return true


func spawn(uv: Vector2, from: int, to: int, look: int) -> Person:
	var p := Person.new()
	p.role = Person.WALKER
	p.look = look
	p.uv = uv
	p.from_corner = from
	p.to_corner = to
	p.pace = _rng.randf_range(1.15, 1.75)
	var at := game.plan.at(uv.x, uv.y)
	p.st.pos = at
	p.pos = at
	walkers.append(p)
	game.add(p)
	return p


## A driver who has lost their car runs for the nearest pavement.
func bail_out(at: Vector3, look: int) -> Person:
	var c := game.plan.to_city(at.x, at.z)
	var node := game.graph.closest_node(at)
	var best := node * 4
	for k in 4:
		if game.graph.corner_uv(node * 4 + k).distance_to(c) < game.graph.corner_uv(best).distance_to(c):
			best = node * 4 + k
	var p := spawn(c, best ^ 3, best, look)
	p.scared = 9.0
	p.scare_from = at
	return p
