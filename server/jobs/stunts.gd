class_name Stunts
extends RefCounted
## What one can do at any time, without beginning it: jump off the ramps that stand about,
## fly under bridges, and land in as little space as one can. Whoever does it is told.

const JUMP_PAYS := 250
const BRIDGE_PAYS := 200
const LEAST := 50.0 ## feet that a jump has to be
const SETTLES := 8 ## steps that a car has to stay on its wheels after it
const FEET := 3.28084


class Trial:
	var from := Vector3.ZERO ## where the car left the ramp, or the plane met the ground
	var to := Vector3.INF
	var which := -1
	var for_steps := 0
	var up := 0 ## how many steps a plane has been in the air


var office: Jobs
var game: GameServer
var bridges: Array = [] ## each some decks that lie side by side, as lines of points
var _boxes: Array[Rect2] = []
var _was := {} ## player -> where they were one step ago
var _jumps := {} ## player -> Trial
var _landings := {}
var _unders := {} ## player -> [bridge, the tick from which on it counts]
var _jump: Offer
var _under: Offer
var _short: Offer


func _init(p_office: Jobs) -> void:
	office = p_office
	game = office.game
	bridges = find_bridges(game.plan)
	Ledger.decks.clear()
	for b: Array in bridges:
		var box := Rect2(b[0][0].x, b[0][0].z, 0, 0)
		for line: PackedVector3Array in b:
			for q in line:
				box = box.expand(Vector2(q.x, q.z))
		_boxes.append(box.grow(80.0))
		var mid: Vector3 = b[0][b[0].size() / 2]
		Ledger.decks.append(Vector2(mid.x, mid.z))


func fill() -> void:
	if not game.plan.ramps.is_empty():
		_jump = Offer.new("jumps", JobOffer.CHALLENGE, "Stunt Jumps", "Ramps stand about the island, each with something worth jumping over. Take a fast car, and land on your wheels. Every ramp pays once.")
		_jump.unit = JobOffer.FEET
		_jump.pays = "%s for each ramp" % Money.text(JUMP_PAYS)
		_jump.of = game.plan.ramps.size()
		_jump.always = true
		office.offer(_jump)
	_under = Offer.new("bridges", JobOffer.CHALLENGE, "Under the Bridges", "Fly a plane or a helicopter under every large bridge of the island, and out on the other side. Each one pays once.")
	_under.pays = "%s for each bridge" % Money.text(BRIDGE_PAYS)
	_under.of = bridges.size()
	_under.always = true
	office.offer(_under)
	for r: Array in game.plan.runways:
		if r[0] == "High Mesa":
			_short = Offer.new("landing", JobOffer.CHALLENGE, "Short Landing", "Land a plane on High Mesa and stop in as little space as you can. It counts from where the wheels first stay on the ground.")
			_short.scored(JobOffer.FEET, 600, 350, 200, 500)
			_short.always = true
			_short.at(Vector3(r[1], game.plan.ground(r[1], r[2]).x, r[2]))
			office.offer(_short)


## How many of them somebody has found, and where the next one is. Asked before they are told.
func count(p: ServerPlayer, o: Offer) -> void:
	if o == _jump:
		o.done = _bits(p.jumps)
		var left: Array = []
		for k in game.plan.ramps.size():
			if p.jumps >> k & 1 == 0:
				left.append(run_up(game.plan, k))
		o.place = _nearest(p, left, o.place)
	elif o == _under:
		o.done = _bits(p.bridges)
		var left: Array = []
		for k in bridges.size():
			if p.bridges >> k & 1 == 0:
				var line: PackedVector3Array = bridges[k][0]
				left.append(line[line.size() / 2])
		o.place = _nearest(p, left, o.place)


## Whether that one is through with it.
func all_found(p: ServerPlayer, o: Offer) -> bool:
	return _bits(p.jumps if o == _jump else p.bridges) >= o.of


static func _nearest(p: ServerPlayer, places: Array, otherwise: Vector3) -> Vector3:
	var best := otherwise
	var least := INF
	for at: Vector3 in places:
		if at.distance_to(p.body.pos) < least:
			least = at.distance_to(p.body.pos)
			best = at
	return best


static func _bits(n: int) -> int:
	var sum := 0
	while n != 0:
		sum += n & 1
		n >>= 1
	return sum


func step() -> void:
	for p: ServerPlayer in game.players.values():
		var car := p.body.car
		if car == null or p.body.st.seat != 0 or car.st.dead or not p.body.st.alive:
			_was.erase(p)
			_jumps.erase(p)
			_landings.erase(p)
			_unders.erase(p)
			continue
		if AirDB.is_air(car.st.model):
			_flies(p, car)
			if AirDB.wings(car.st.model):
				_comes_down(p, car)
		elif not CarDB.is_craft(car.st.model):
			_jumps_off(p, car)
		_was[p] = car.pos


func forget(p: ServerPlayer) -> void:
	for d: Dictionary in [_was, _jumps, _landings, _unders]:
		d.erase(p)


# ------------------------------------------------------------ ramps

## Where the high end of a ramp is, and which way one leaves it.
static func lip(plan: Island, k: int) -> Array:
	var o := plan.ramps[k]
	var fwd := Vector3(plan.ob_c[o], 0, plan.ob_s[o])
	var line := plan.line_of(o)
	return [Vector3(plan.ob_x[o], line.x + line.y * 0.5, plan.ob_z[o]) + fwd * plan.ob_hx[o], fwd]


## A place some way before it, to be shown the way to.
static func run_up(plan: Island, k: int) -> Vector3:
	var end := lip(plan, k)
	var at: Vector3 = end[0] - end[1] * 45.0
	at.y = plan.ground(at.x, at.z).x
	return at


func _jumps_off(p: ServerPlayer, car: Car) -> void:
	var t: Trial = _jumps.get(p)
	if t == null:
		if car.st.grounded or car.st.vel.length() < 9.0:
			return
		for k in game.plan.ramps.size():
			var end := lip(game.plan, k)
			var off: Vector3 = car.pos - end[0]
			if off.length_squared() < 90.0 and car.st.vel.normalized().dot(end[1]) > 0.8:
				t = Trial.new()
				t.from = end[0]
				t.which = k
				_jumps[p] = t
				return
		return
	if not car.st.grounded:
		if t.to != Vector3.INF and t.for_steps < 3: # that was only a bounce
			t.to = Vector3.INF
		t.for_steps = 0
		return
	if t.to == Vector3.INF:
		t.to = car.pos
	t.for_steps += 1
	if t.for_steps < SETTLES:
		return
	_jumps.erase(p)
	var far := Job.flat(t.from, t.to) * FEET
	if car.st.tipped():
		game.note(p, Protocol.NOTE_BAD, "%d ft, but not on your wheels." % roundi(far))
		return
	if far < LEAST:
		return
	var says := PackedStringArray()
	if p.jumps >> t.which & 1 == 0:
		p.jumps |= 1 << t.which
		office.pay(p, JUMP_PAYS)
		says.append("+%s" % Money.text(JUMP_PAYS))
		says.append("%d of %d ramps" % [_bits(p.jumps), game.plan.ramps.size()])
	var best := office.score(p, _jump, roundi(far))
	if best != "":
		says.append(best)
	office.show(p, [_jump])
	office.result(p, Protocol.NOTE_GOOD, "%d ft" % roundi(far), " · ".join(says) if not says.is_empty() else "Stunt jump")


# ------------------------------------------------------------ bridges

## Those with room under them for wings: decks high over water or over a valley. Two that
## run side by side are one.
static func find_bridges(plan: Island) -> Array:
	var out: Array = []
	for e in plan.edge_a.size():
		if plan.edge_cls[e] in [Island.PIER, Island.RAMP]:
			continue
		var k := plan.edge_first[e]
		while k < plan.edge_first[e + 1] - 1:
			if plan.pt_deck[k] == 0:
				k += 1
				continue
			var line := PackedVector3Array()
			var room := 0.0
			while k < plan.edge_first[e + 1]:
				var q := Vector3(plan.pt_x[k], plan.pt_y[k], plan.pt_z[k])
				line.append(q)
				var low := plan.look(q.x, q.z, q.y - 3.0, true).x
				room = maxf(room, q.y - maxf(low, Island.WATER_Y) + (3.0 if low < Island.WATER_Y - 1.0 else 0.0))
				k += 1
				if plan.pt_deck[k - 1] == 0:
					break
			if room < 9.5 or line.size() < 2:
				continue
			var mid := line[line.size() / 2]
			var beside := false
			for b: Array in out:
				for q: Vector3 in b[0]:
					if not beside and Vector2(q.x - mid.x, q.z - mid.z).length() < 70.0:
						beside = true
						b.append(line)
			if not beside:
				out.append([line])
	return out


## Which deck somebody passes under on the way from one place to another, or -1.
func under(from: Vector3, to: Vector3) -> int:
	var a := Vector2(from.x, from.z)
	var b := Vector2(to.x, to.z)
	for k in bridges.size():
		if not _boxes[k].has_point(b):
			continue
		for line: PackedVector3Array in bridges[k]:
			for i in line.size() - 1:
				var c := Vector2(line[i].x, line[i].z)
				var d := Vector2(line[i + 1].x, line[i + 1].z)
				var hit: Variant = Geometry2D.segment_intersects_segment(a, b, c, d)
				if hit == null:
					continue
				var deck := lerpf(line[i].y, line[i + 1].y, c.distance_to(hit) / maxf(c.distance_to(d), 0.01))
				var y := lerpf(from.y, to.y, a.distance_to(hit) / maxf(a.distance_to(b), 0.01))
				if y < deck - 1.0:
					return k
	return -1


func _flies(p: ServerPlayer, car: Car) -> void:
	if _unders.has(p):
		if game.tick >= _unders[p][1]:
			var k: int = _unders[p][0]
			_unders.erase(p)
			if p.bridges >> k & 1 == 0:
				p.bridges |= 1 << k
				office.pay(p, BRIDGE_PAYS)
				office.show(p, [_under])
				office.result(p, Protocol.NOTE_GOOD, "Under the bridge", "+%s · %d of %d" % [Money.text(BRIDGE_PAYS), _bits(p.bridges), bridges.size()])
		return
	if car.st.grounded or not _was.has(p):
		return
	var k := under(_was[p], car.pos)
	if k >= 0 and p.bridges >> k & 1 == 0:
		_unders[p] = [k, game.tick + GameServer.RATE]


# ------------------------------------------------------------ landings

func _comes_down(p: ServerPlayer, car: Car) -> void:
	var t: Trial = _landings.get(p)
	if t == null:
		t = Trial.new()
		_landings[p] = t
	if not car.st.grounded:
		t.up += 1
		if t.to != Vector3.INF and t.up > 6: # it has bounced
			t.to = Vector3.INF
			t.up = 100
		return
	if t.up < 80 and t.to == Vector3.INF: # it has not flown at all
		t.up = 0
		return
	if t.to == Vector3.INF:
		t.to = car.pos
	t.up = 0
	if car.st.vel.length() > 0.8:
		return
	_landings.erase(p)
	for r: Array in game.plan.runways:
		if r[0] == "High Mesa" and _short != null and absf(t.to.x - r[1]) < r[3] + 20.0 and absf(t.to.z - r[2]) < r[4] + 12.0:
			var far := roundi(Job.flat(t.to, car.pos) * FEET)
			var says := office.score(p, _short, maxi(far, 1))
			office.result(p, Protocol.NOTE_GOOD, "Landed in %d ft" % far, says)
