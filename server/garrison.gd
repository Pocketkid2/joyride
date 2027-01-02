class_name Garrison
extends RefCounted
## The soldiers of the military base, see Fort. They stand guard, walk their rounds and watch
## from the towers as long as somebody is near enough to see it. Whoever they see inside the
## fence they shoot at, on foot, in a car or low above it, and more of them come out of the
## barracks. Somebody who gets away is left alone once they are far enough off.
##
## All of them wear a vest and a helmet. Most have a rifle; some have a machine gun or a
## rocket launcher.

const COMES := 260.0 ## metres from the fence from which on they are there
const GOES := 330.0 ## and from which on they are not any more
const SPOTS := 95.0 ## metres from which they notice somebody, from a tower 1.4 times that
## Metres from which they hear somebody behind them: who walks, who runs, a car and a plane or
## helicopter with its engine on.
const HEARS: Array[float] = [7.0, 20.0, 50.0, 130.0]
const HARDLY := 1.6 ## and somebody who sneaks
const KNOWS := 18 * 60 ## ticks they go on looking for somebody they do not see any more
const BEYOND := 110.0 ## metres outside the fence to which they go after somebody
const AT_ONCE := 5 ## so many shoot at the same player at a time, for the others have to get closer
const RESERVES := 10 ## so many come out of the barracks, two by two
const EVERY := 6 * 60 ## ticks between those
const CELL := 3.0 ## metres of a square of the map by which they find their way round buildings

const VEST := 0.45 ## how much of a shot gets through it
const HELMET := 0.6
const BLAST := 0.7 ## and of something that goes off

## By weapon: from how far they use it, shots in a row at the least and most, seconds between
## those, seconds of rest at the least and most, and share of its harm.
const RANGE := {WeaponDB.CARBINE: 85.0, WeaponDB.MACHINE_GUN: 95.0, WeaponDB.HUNTING: 140.0, WeaponDB.ROCKET: 120.0, WeaponDB.PISTOL: 30.0}
const SHOTS := {WeaponDB.CARBINE: Vector2i(3, 5), WeaponDB.MACHINE_GUN: Vector2i(8, 14), WeaponDB.HUNTING: Vector2i(1, 1), WeaponDB.ROCKET: Vector2i(1, 1), WeaponDB.PISTOL: Vector2i(1, 2)}
const GAP := {WeaponDB.CARBINE: 0.11, WeaponDB.MACHINE_GUN: 0.1, WeaponDB.HUNTING: 0.5, WeaponDB.ROCKET: 1.0, WeaponDB.PISTOL: 0.3}
const REST := {WeaponDB.CARBINE: Vector2(0.8, 1.5), WeaponDB.MACHINE_GUN: Vector2(1.1, 2.0), WeaponDB.HUNTING: Vector2(2.0, 3.2), WeaponDB.ROCKET: Vector2(5.0, 7.5), WeaponDB.PISTOL: Vector2(0.5, 0.9)}
const HARM := 0.3
const SAFE := 15.0 ## metres to what a rocket is for, and to others near it

enum { STANDS, WALKS, WATCHES } ## WATCHES is from a tower, and they stay up there
const GUN := WeaponDB.CARBINE
const MG := WeaponDB.MACHINE_GUN
const FAR_GUN := WeaponDB.HUNTING
const TUBE := WeaponDB.ROCKET

## Who stands where: what they do, with what, and where, for WALKS from place to place. Those
## who stand look to the last place.
const POSTS: Array[Array] = [
	[STANDS, GUN, Vector2(2354.5, 190.5), Vector2(2420, 196)], [STANDS, GUN, Vector2(2354.5, 209.5), Vector2(2420, 204)], # at the gate
	[STANDS, MG, Vector2(2347, 188), Vector2(2400, 198)],
	[WALKS, GUN, Vector2(2346, 214), Vector2(2346, 270), Vector2(2250, 286), Vector2(2250, 222)],
	[WALKS, GUN, Vector2(2240, 186), Vector2(2240, 104), Vector2(2330, 104), Vector2(2330, 186)], # the motor pool
	[STANDS, TUBE, Vector2(2262, 100), Vector2(2262, 140)],
	[STANDS, GUN, Vector2(2047.5, 184), Vector2(2047.5, 240)], [STANDS, GUN, Vector2(2056.5, 184), Vector2(2056.5, 240)], # before the headquarters
	[STANDS, GUN, Vector2(2176, 262), Vector2(2176, 220)], # where the helicopters are
	[STANDS, TUBE, Vector2(1986, 285), Vector2(1986, 320)], # the runway
	[WALKS, GUN, Vector2(2134, 264), Vector2(1926, 266), Vector2(1926, 228), Vector2(2134, 226)], # and the jets
	[WALKS, GUN, Vector2(1790, 268), Vector2(1906, 268), Vector2(1906, 200), Vector2(1790, 200)],
	[STANDS, MG, Vector2(1937, 192), Vector2(1937, 250)],
	[WALKS, GUN, Vector2(1800, 104), Vector2(2120, 104)], [WALKS, GUN, Vector2(2120, 102), Vector2(1800, 102)], # the barracks
]
const TOWER_GUNS: Array[int] = [FAR_GUN, MG, FAR_GUN, MG, FAR_GUN] ## as in Fort.TOWERS


## What they know of somebody they are after.
class Known:
	var seen := 0 ## the tick at which one of them last had them in sight
	var at := Vector3.ZERO ## and where that was
	var busy := 0 ## how many shoot at them just now


## One of them.
class Soldier:
	extends Actor

	var g: Garrison
	var does := STANDS
	var weapon := GUN
	var post := Vector3.ZERO
	var faces := 0.0
	var beat := PackedVector3Array() ## where they walk, and to which of it now
	var leg := 0
	var foe: ServerPlayer = null ## whom they have in their sights
	var _looks := 0 ## the tick at which they look round again
	var _shots := 0 ## left of those in a row
	var _next := 0.0 ## seconds until the next one
	var _spent := 0
	var _keeps := 20.0 ## metres to which they go up to somebody
	var _way := PackedVector2Array() ## round what stands in between
	var _step := 0
	var _way_to := Vector3.INF
	var _way_at := 0


	func _init(p_g: Garrison, person: Person) -> void:
		super(p_g.game, person)
		g = p_g
		_keeps = g.rng.randf_range(12.0, 26.0)
		_looks = game.tick + person.eid % 15


	func step(dt: float) -> void:
		if not alive():
			return
		_next = maxf(_next - dt, 0.0)
		p.st.reload_left = maxf(p.st.reload_left - dt, 0.0)
		if game.tick >= _looks:
			_looks = game.tick + 12
			_look_round()
		strolls = false
		if p.st.down <= 0.0 and p.car == null:
			var after := g.nearest_known(p.pos)
			if after != null:
				_after(after)
			elif _at_rest():
				return
		super(dt)


	## Whom they see of those who should not be there. That is told to all the others at once.
	func _look_round() -> void:
		var had := foe
		foe = null
		var least := INF
		var eye := p.pos + Vector3(0, FootMotor.EYE, 0)
		for q: ServerPlayer in game.players.values():
			var known: Known = g.known.get(q)
			if not g.minds(q):
				continue
			var at := q.body.pos
			var off := at.distance_to(p.pos)
			var far := SPOTS * (1.4 if does == WATCHES else 1.0) * q.body.stands_out()
			if known == null:
				var ahead := Vector3(-sin(p.st.yaw), 0, -cos(p.st.yaw))
				if off > far or off > Garrison.heard(q.body) and ahead.dot((at - p.pos) / off) < -0.1 and does != WATCHES:
					continue
			elif off > maxf(far, RANGE[weapon]):
				continue
			if not game.plan.clear(eye, q.body.brow()):
				continue
			g.sees(q)
			if off < least and off < RANGE[weapon]:
				least = off
				foe = q
		foes.clear()
		if foe != null:
			foes.append(foe)
			if had == null: # it takes them a moment to raise it
				_next = maxf(_next, g.rng.randf_range(0.5, 1.2) * (1.0 if weapon != TUBE else 2.5))


	## To whom they are after, unless that one is up in the air or has got away too far.
	func _after(known: Known) -> void:
		if does == WATCHES:
			goal = Vector3.INF
			return
		var at := known.at
		if at.y > p.pos.y + 12.0 or not Fort.inside(at, BEYOND):
			goal = post if does != WALKS else Vector3.INF
			if goal.is_finite():
				_go(post, 0.6)
			return
		_go(at, 4.0)


	## Back to what they do all day. True if there is nothing to be done for it just now.
	func _at_rest() -> bool:
		p.st.slot = weapon
		p.st.held = 0
		_shots = 0
		strolls = true
		if does == WALKS:
			if Job.flat(p.pos, beat[leg]) < 1.4:
				leg = (leg + 1) % beat.size()
			_go(beat[leg], 1.0)
			return false
		if Job.flat(p.pos, post) > 0.8:
			_go(post, 0.5)
			return false
		p.st.yaw = rotate_toward(p.st.yaw, faces, 0.08)
		p.yaw = p.st.yaw
		p.st.vel = Vector3.ZERO
		return p.st.grounded


	## Somewhere, straight if nothing is in between and else round it.
	func _go(to: Vector3, close: float) -> void:
		if game.tick >= _way_at or to.distance_to(_way_to) > 8.0:
			_way_at = game.tick + 90 + p.eid % 30
			_way_to = to
			_step = 0
			_way = g.way(p.pos, to)
		while _step < _way.size() and Vector2(p.pos.x, p.pos.z).distance_to(_way[_step]) < 1.3:
			_step += 1
		if _step < _way.size():
			goal = Vector3(_way[_step].x, p.pos.y, _way[_step].y)
			near = 0.5
		else:
			goal = to
			near = close


	## With somebody in sight: aim, a few shots, and closer again in between.
	func _fights(dt: float) -> bool:
		p.st.slot = weapon
		if foe == null or not game.players.has(foe.peer) or not g.known.has(foe) or not foe.body.st.alive:
			return false
		var b := foe.body
		var off := b.pos.distance_to(p.pos)
		var uses := weapon
		if weapon == TUBE and (off < SAFE or b.car == null and off < 30.0 or g.friend_near(b.pos, p) or Garrison.is_theirs(b.car)):
			uses = WeaponDB.PISTOL if off < RANGE[WeaponDB.PISTOL] else weapon
			if uses == weapon: # not with this, and not from here
				return false
		p.st.slot = uses
		if does != WATCHES and _shots == 0 and _next > 0.3 and off > _keeps and b.pos.y < p.pos.y + 12.0:
			return false # on they run while they cannot shoot
		var eye := p.pos + Vector3(0, FootMotor.EYE, 0)
		var at := b.heart()
		if uses == TUBE: # it takes its time to get there, and what misses a foot still hits the ground
			at += b.st.vel * off / 50.0 * 0.9 - Vector3(0, 0.0 if b.car != null else 0.9, 0)
		var d := at - eye
		var cmd := InputCmd.new()
		cmd.yaw = atan2(-d.x, -d.z)
		cmd.pitch = atan2(d.y, Vector2(d.x, d.z).length())
		cmd.buttons = InputCmd.AIM
		if does != WATCHES and off > _keeps:
			cmd.move_y = 100
		cmd.quantize()
		FootMotor.step(p.st, cmd, game.plan, dt)
		WayRound.keep_out(game, p)
		p.st.held = InputCmd.AIM
		p.pos = p.st.pos
		p.yaw = p.st.yaw
		if _next <= 0.0 and p.st.reload_left <= 0.0:
			_shoot(uses, eye, d.normalized(), off, b.st.vel.length())
		return true


	func _shoot(uses: int, eye: Vector3, way: Vector3, off: float, speed: float) -> void:
		var known: Known = g.known[foe]
		if _shots <= 0:
			if known.busy >= AT_ONCE and does != WATCHES:
				_next = 0.25
				return
			var most: Vector2i = SHOTS[uses]
			_shots = g.rng.randi_range(most.x, most.y)
			known.busy += 1
		_shots -= 1
		_spent += 1
		var rest: Vector2 = REST[uses]
		_next = GAP[uses] if _shots > 0 else g.rng.randf_range(rest.x, rest.y)
		if WeaponDB.MAGAZINE[uses] > 1 and _spent >= WeaponDB.MAGAZINE[uses]:
			_spent = 0
			_shots = 0
			p.st.reload_left = WeaponDB.RELOAD[uses]
		p.st.held |= InputCmd.FIRE
		p.fired_until = game.tick + 20
		var spread := 0.012 + off * 0.0005 + speed * 0.005
		if uses == TUBE:
			spread = 0.018 + speed * 0.0016
			if foe.body.car == null: # that is not what it was made for
				spread *= 2.5
				_next *= 1.6
			var shot := PlayerSim.Shot.new()
			shot.weapon = uses
			shot.from = eye
			shot.yaw = atan2(-way.x, -way.z) + g.rng.randfn(0.0, spread)
			shot.pitch = asin(clampf(way.y, -1.0, 1.0)) + g.rng.randfn(0.0, spread * 0.6)
			game._let_fly(p, shot)
			return
		if uses == FAR_GUN:
			spread *= 0.6
		var dir := way + Vector3(g.rng.randfn(0, spread), g.rng.randfn(0, spread * 0.7), g.rng.randfn(0, spread))
		game.fire(p, null, uses, eye, [dir.normalized()], -1.0, HARM)


var game: GameServer
var rng := RandomNumberGenerator.new()
var all: Array[Soldier] = []
var known := {} ## player -> Known: those they are after
var _told := {} ## player -> whether they have been told what this is
var _empty := PackedInt32Array() ## posts whose soldier has fallen, by their numbers in all of them
var _holds := {} ## soldier -> the number of their post, if they have one
var _reserves := 0
var _next_out := 0
var _calm_since := 0
var _map: AStarGrid2D


func _init(p_game: GameServer) -> void:
	game = p_game
	rng.randomize()


func clear() -> void:
	all.clear()
	known.clear()
	_told.clear()
	_empty.clear()
	_holds.clear()


## Whether anybody is after somebody.
func alarm() -> bool:
	return not known.is_empty()


# ------------------------------------------------------------ twenty times a second

func step(dt: float) -> void:
	var off := INF
	for p: ServerPlayer in game.players.values():
		off = minf(off, far_off(p.body.pos))
		_warn(p)
	if all.is_empty() and _empty.is_empty():
		if off < COMES:
			_fall_in()
		return
	if off > GOES:
		for s in all:
			game.remove(s.p)
		clear()
		return
	for p: ServerPlayer in known.keys():
		var k: Known = known[p]
		if not game.players.has(p.peer) or not p.body.st.alive or game.tick - k.seen > KNOWS or far_off(p.body.pos) > BEYOND * 2.0:
			known.erase(p)
			continue
		k.busy = 0
	for s in all:
		if s._shots > 0 and s.foe != null and known.has(s.foe):
			known[s.foe].busy += 1
	for s in all:
		s.step(dt)
	for k in range(all.size() - 1, -1, -1):
		if not all[k].alive():
			if _holds.has(all[k]):
				_empty.append(_holds[all[k]])
				_holds.erase(all[k])
			all.remove_at(k)
	if alarm():
		_calm_since = game.tick
		if _reserves > 0 and game.tick >= _next_out:
			_next_out = game.tick + EVERY
			for k in 2:
				_out_of_bed(k)
	elif game.tick - _calm_since > 60 * 60:
		_reserves = RESERVES
		_relieve()


static func far_off(p: Vector3) -> float:
	var f := Fort.FENCE
	return Vector2(maxf(maxf(f.position.x - p.x, p.x - f.end.x), 0.0), maxf(maxf(f.position.y - p.z, p.z - f.end.y), 0.0)).length()


## Once for everybody who comes near.
func _warn(p: ServerPlayer) -> void:
	var off := far_off(p.body.pos)
	if off > 250.0:
		_told.erase(p)
	elif off < Fort.WARNS and not _told.has(p) and p.body.st.alive and p.body.pos.y < Fort.LEVEL + Fort.ROOF:
		_told[p] = true
		game.note(p, Protocol.NOTE_BAD, "%s is a military base. Soldiers shoot at anybody who goes in." % Fort.NAME)


## Whether somebody is where they may not be, or has done something to one of them.
func minds(p: ServerPlayer) -> bool:
	return p.body.st.alive and game.tick >= p.protect_until and (known.has(p) or Fort.trespasses(p.body.pos))


static func heard(b: Person) -> float:
	if b.car != null:
		return HEARS[3] if AirDB.is_air(b.car.st.model) else HEARS[2]
	if b.st.sneaks:
		return HARDLY
	return HEARS[1] if b.st.vel.length() > FootMotor.WALK + 0.5 else HEARS[0]


## Somebody shoots close by, whatever at.
func shots(p: ServerPlayer) -> void:
	if not all.is_empty() and far_off(p.body.pos) < Fort.WARNS:
		sees(p)


## One of them has them in sight, and now all know.
func sees(p: ServerPlayer) -> void:
	var k: Known = known.get(p)
	if k == null:
		k = Known.new()
		known[p] = k
		_next_out = maxi(_next_out, game.tick + EVERY / 2)
	k.seen = game.tick
	k.at = p.body.pos


## Somebody has hurt one of them.
func provoked(p: ServerPlayer) -> void:
	if p.body.st.alive and far_off(p.body.pos) < BEYOND * 2.0:
		sees(p)


func nearest_known(at: Vector3) -> Known:
	var best: Known = null
	for p: ServerPlayer in known:
		var k: Known = known[p]
		if best == null or k.at.distance_squared_to(at) < best.at.distance_squared_to(at):
			best = k
	return best


## Whether another of them is too close to where a rocket would go off.
func friend_near(at: Vector3, but: Person) -> bool:
	return all.any(func(s: Soldier) -> bool: return s.p != but and s.alive() and s.p.pos.distance_squared_to(at) < 64.0)


## Whether that is something of their own on the ground: nobody blows that up to stop a thief.
static func is_theirs(car: Car) -> bool:
	return car != null and CarDB.is_army(car.st.model) and Fort.inside(car.pos) and car.pos.y < Fort.LEVEL + 6.0


## How much of a shot, a blow or something that goes off gets to one of them.
static func lets_through(head: bool) -> float:
	return HELMET if head else VEST


# ------------------------------------------------------------ who is there

static func posts() -> int:
	return POSTS.size() + Fort.TOWERS.size()


func _fall_in() -> void:
	_reserves = RESERVES
	_calm_since = game.tick
	for k in posts():
		_post(k)


## Puts somebody at a post.
func _post(k: int) -> void:
	if k >= POSTS.size():
		var t := Fort.TOWERS[k - POSTS.size()]
		var out := t - Fort.FENCE.get_center()
		var s := _soldier(TOWER_GUNS[k - POSTS.size()], Vector3(t.x, Fort.LEVEL + Fort.TOWER_HIGH, t.y), atan2(-out.x, -out.y))
		s.does = WATCHES
		_holds[s] = k
		return
	var row := POSTS[k]
	var at: Vector2 = row[2]
	var to: Vector2 = row[3]
	var s := _soldier(row[1], Vector3(at.x, Fort.LEVEL, at.y), atan2(at.x - to.x, at.y - to.y))
	s.does = row[0]
	if s.does == WALKS:
		for q: Vector2 in row.slice(2):
			s.beat.append(Vector3(q.x, Fort.LEVEL, q.y))
	_holds[s] = k


func _soldier(weapon: int, at: Vector3, yaw: float) -> Soldier:
	var p := Person.new()
	p.role = Person.SOLDIER
	p.look = rng.randi() & 0xFFFF
	p.st.pos = at
	p.st.yaw = yaw
	p.st.grounded = true
	p.st.owned = 1 | 1 << weapon | 1 << WeaponDB.PISTOL
	p.st.slot = weapon
	p.pos = at
	p.yaw = yaw
	game.add(p)
	var s := Soldier.new(self, p)
	s.weapon = weapon
	s.post = at
	s.faces = yaw
	all.append(s)
	return s


## New ones take the places of those who fell, once all is quiet and nobody looks.
func _relieve() -> void:
	for n in range(_empty.size() - 1, -1, -1):
		var k := _empty[n]
		var at: Vector2 = Fort.TOWERS[k - POSTS.size()] if k >= POSTS.size() else POSTS[k][2]
		if not game.in_view(Vector3(at.x, Fort.LEVEL + (Fort.TOWER_HIGH if k >= POSTS.size() else 0.0), at.y)):
			_empty.remove_at(n)
			_post(k)
			return


## Out of one of the barracks, where nobody watches if that can be had.
func _out_of_bed(n: int) -> void:
	if _reserves <= 0:
		return
	var best := Vector3.INF
	var least := INF
	for door in doors():
		var off := game.nearest_player(door)
		if off > 22.0 and off < least and not game.in_view(door):
			least = off
			best = door
	if not best.is_finite():
		for door in doors():
			var off := game.nearest_player(door)
			if off > 45.0 and off < least:
				least = off
				best = door
	if not best.is_finite():
		return
	_reserves -= 1
	var heavy := _reserves % 5 == 2
	var s := _soldier((MG if rng.randf() < 0.5 else TUBE) if heavy else GUN, best + Vector3(n * 1.1, 0, 0), 0.0)
	s.does = STANDS


## The doors of the barracks, as tools/world/base.gd has built them.
static func doors() -> PackedVector3Array:
	var out := PackedVector3Array()
	for k in 6:
		for s: float in [-8.7, 8.7]:
			out.append(Vector3(1812.0 + k * 38.0 + s, Fort.LEVEL, 91.4))
			out.append(Vector3(1812.0 + k * 38.0 + s, Fort.LEVEL, 116.6))
	return out


# ------------------------------------------------------------ round buildings

## The corners on the way there, or nothing if one can walk straight.
func way(from: Vector3, to: Vector3) -> PackedVector2Array:
	if from.distance_to(to) < 70.0 and game.plan.clear(from + Vector3(0, 0.75, 0), to + Vector3(0, 0.75, 0)) and not _wire_between(from, to):
		return PackedVector2Array()
	if _map == null:
		_survey()
	var a := _free(from)
	var b := _free(to)
	var path := _map.get_point_path(a, b, true)
	# Only where it turns.
	var out := PackedVector2Array()
	for k in range(1, path.size()):
		if k == path.size() - 1 or not (path[k + 1] - path[k]).is_equal_approx(path[k] - path[k - 1]):
			out.append(path[k])
	return out


## One sees through the fence, but does not walk through it.
static func _wire_between(a: Vector3, b: Vector3) -> bool:
	var p := Vector2(a.x, a.z)
	var q := Vector2(b.x, b.z)
	var f := Fort.FENCE
	if f.has_point(p) and f.has_point(q):
		return false
	var hit: Variant = Geometry2D.segment_intersects_segment(p, q, Vector2(f.end.x, f.position.y), f.end)
	if hit != null:
		return absf((hit as Vector2).y - Fort.GATE.y) > Fort.GATE_HALF - 1.0
	return Geometry2D.segment_intersects_segment(p, q, f.position, Vector2(f.end.x, f.position.y)) != null \
			or Geometry2D.segment_intersects_segment(p, q, f.position, Vector2(f.position.x, f.end.y)) != null \
			or Geometry2D.segment_intersects_segment(p, q, f.end, Vector2(f.position.x, f.end.y)) != null


## The nearest square to a place in which one can stand.
func _free(p: Vector3) -> Vector2i:
	var r := _map.region
	var c := Vector2i(((Vector2(p.x, p.z) - _map.offset) / CELL).round()).clamp(r.position, r.end - Vector2i.ONE)
	for ring in 5:
		for dx in range(-ring, ring + 1):
			for dz in range(-ring, ring + 1):
				var q := c + Vector2i(dx, dz)
				if maxi(absi(dx), absi(dz)) == ring and r.has_point(q) and not _map.is_point_solid(q):
					return q
	return c


func _survey() -> void:
	var area := Fort.GROUND.grow(60.0)
	_map = AStarGrid2D.new()
	_map.region = Rect2i(Vector2i.ZERO, Vector2i(area.size / CELL))
	_map.cell_size = Vector2.ONE * CELL
	_map.offset = area.position
	_map.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_map.update()
	var plan := game.plan
	for o in plan.ob_x.size():
		var at := Vector2(plan.ob_x[o], plan.ob_z[o])
		if not area.grow(30.0).has_point(at) or plan.ob_y0[o] > Fort.LEVEL + 1.8 or plan.ob_y1[o] < Fort.LEVEL + 0.5:
			continue
		var half := Vector2(plan.ob_hx[o], plan.ob_hz[o]) + Vector2.ONE * 0.8
		var far := half.length()
		var ax := Vector2(plan.ob_c[o], plan.ob_s[o])
		for j in range(floori((at.y - far - area.position.y) / CELL), ceili((at.y + far - area.position.y) / CELL) + 1):
			for i in range(floori((at.x - far - area.position.x) / CELL), ceili((at.x + far - area.position.x) / CELL) + 1):
				var c := Vector2i(i, j)
				if not _map.region.has_point(c):
					continue
				var d := area.position + Vector2(c) * CELL - at
				# What is thinner than a square is not to fall between two of them.
				if absf(d.dot(ax)) < maxf(half.x, CELL * 0.52) and absf(ax.cross(d)) < maxf(half.y, CELL * 0.52):
					_map.set_point_solid(c)
