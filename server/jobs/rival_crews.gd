class_name RivalCrews
extends Contest
## A truck full of money has broken down, and nobody is with it. Two crews hear of it at the
## same time, as far from it as each other.

const PAYS := 3000
const WAITS_FOR := 40.0 ## seconds in which another crew can come in
const NEAREST := 500.0

enum { WAITS, RACE, AWAY }

var _sets_off := 0
var _second := 0 ## the tick at which more of them come


static func fill(office: Jobs) -> void:
	var o := Offer.new("rivals", JobOffer.RIVALS, "Rival Crews", "An armored truck full of money has broken down, and another crew knows. Get there first and bring the money away, or take it from whoever has it. Whoever starts this right after you is the other crew. If no player does, some people from here are.")
	o.anywhere = true
	o.pays = "%s for each of the crew that gets away with it" % Money.text(PAYS)
	o.make = func(j: Jobs, of: Offer, all: Array[ServerPlayer]) -> Job: return RivalCrews.new(j, of, all)
	office.offer(o)


func open() -> bool:
	return stage == WAITS


func start() -> void:
	share = PAYS
	var could := others()
	_sets_off = seconds(WAITS_FOR if not could.is_empty() else 2.0)
	for q in could:
		game.note(q, Protocol.NOTE_GOOD, "%s is after a truck full of money. Want it yourself? Start Rival Crews on the Jobs page within %d seconds." % [who[0].name, int(WAITS_FOR)])


func enters(some: Array[ServerPlayer]) -> void:
	super(some)
	if stage == WAITS and not alone():
		_sets_off = mini(_sets_off, seconds(4.0))


func goes_on(dt: float) -> void:
	match stage:
		WAITS:
			if game.tick >= _sets_off:
				_set_off()
		RACE:
			if truck.gone or truck.st.dead:
				stage = AWAY
				put_down(truck.pos)
				tell(Protocol.NOTE_PLAIN, "The truck blew up. The money lies next to it.")
				return
			for g in gangs:
				var those := g.up()
				if those.is_empty():
					continue
				g.busy = those[-1]
				g.go(back(), 10.0, dt)
				if pries(g, dt):
					break
			thin_out(truck.pos, 2500.0)
		AWAY:
			for g in gangs:
				after_it(g, dt)
			gets_away()
			if not over and alone() and gangs.is_empty() and holder != null and _second > 0 and game.tick > _second:
				if call_gang(3, Job.at(holder)) != null:
					_second = 0
			thin_out(Job.at(holder) if holder != null else lies.pos if lies != null else Vector3.INF, 500.0 if holder != null or lies != null else INF)


func opened() -> void:
	stage = AWAY
	until = 0
	_second = seconds(20.0)


func _set_off() -> void:
	stage = RACE
	var a := Job.at(sides[0][0])
	var b := Job.at(sides[1][0]) if not alone() else a
	var spot := _between(a, b)
	bring_truck(spot[0], spot[1], true)
	truck.health = 45.0
	truck.armor = 0.12
	goals = [somewhere(truck.pos, 1500.0, 2800.0), somewhere(truck.pos, 1500.0, 2800.0)]
	until = seconds(900.0)
	if alone():
		var g := _gang_at(Job.flat(a, truck.pos))
		if g != null:
			g.foes = who
			gangs.append(g)
	tell(Protocol.NOTE_GOOD, "The truck is on your map. Go!")


## A place at the curb as far from the one as from the other, and not too near to either.
func _between(a: Vector3, b: Vector3) -> Array:
	var mid := (a + b) * 0.5
	var far := maxf(Job.flat(a, b) * 0.5, 600.0)
	var best: Array = []
	var least := INF
	for k in 300:
		var at := mid + Vector3.FORWARD.rotated(Vector3.UP, office.rng.randf() * TAU) * office.rng.randf_range(0.0, far + 700.0)
		var spots := game.graph.parking_in(Vector2i(floori(at.x / 64.0), floori(at.z / 64.0)))
		if spots.is_empty():
			continue
		var s: Array = spots[office.rng.randi() % spots.size()]
		var da := Job.flat(s[0], a)
		var db := Job.flat(s[0], b)
		if minf(da, db) < NEAREST or not _is_free(s[0]) or game.nearest_player(s[0]) < 200.0:
			continue
		var how := absf(da - db) + absf(da - 900.0) * 0.35
		if how < least:
			least = how
			best = s
	return [best[0], best[1]] if not best.is_empty() else _roadside(somewhere(mid, 700.0, 1600.0), 0.0)


## The other crew, on a road as far from the truck.
func _gang_at(far: float) -> Gang:
	var best: Array = []
	var least := INF
	for k in 60:
		var at := truck.pos + Vector3.FORWARD.rotated(Vector3.UP, office.rng.randf() * TAU) * far
		var l := game.graph.closest_lane(at)
		if l == null or l.length < 20.0:
			continue
		var s := l.length * 0.5
		var on := l.place(s)
		var how := absf(Job.flat(on, truck.pos) - far)
		if how < least and game.nearest_player(on) > 260.0 and game.car_near(on, 6.0) == null and not game.in_view(on):
			least = how
			best = [on, l.heading(s)]
		if least < 30.0:
			break
	return Gang.new(self, 3, CarDB.MORAINE, best[0], best[1]) if not best.is_empty() else null


func task(p: ServerPlayer) -> JobTask:
	var t := JobTask.new()
	t.offer = offer.id
	t.title = offer.title
	t.pay = PAYS
	match stage:
		WAITS:
			t.text = "Another crew can still come in. Get yourself a car meanwhile."
			t.clock = JobTask.DOWN
			t.tick = _sets_off
		RACE:
			t.text = "Get to the truck before the other crew does, and open the doors at its back."
			t.thing(truck, "Truck")
			_mark_foes(p, t)
			if at_doors(p):
				t.key = "open the doors"
		AWAY:
			away_text(p, t, "the place on the map")
	return t
