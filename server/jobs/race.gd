class_name Race
extends Job
## Through one gate after another against the clock, and against whoever else is there. The
## same for cars on the road, boats on the water and whatever flies.

const ALONE := 3.0 ## seconds until it begins
const WITH_OTHERS := 12.0 ## and if somebody else is near enough to come along
const NEAR := 180.0
const OUT := 20.0 ## seconds one may be out of one's car
const LAST := 90.0 ## seconds that the others have once the first is there
const WINS := 150 ## for each one has beaten


## One of the places on the way.
class Gate:
	var at := Vector3.ZERO
	var reach := 9.0
	var dir := Vector3.ZERO ## only in the air: which way one flies through

	func _init(p_at: Vector3, p_reach: float, p_dir := Vector3.ZERO) -> void:
		at = p_at
		reach = p_reach
		dir = p_dir


class Racer:
	var p: ServerPlayer
	var next := 0
	var was := Vector3.ZERO
	var took := 0 ## thousandths of a second, once they are there
	var out := 0.0


var gates: Array[Gate] = []
var racers: Array[Racer] = []
var go := 0
var ends := 0
var _there := 0


func start() -> void:
	var alone := true
	for q: ServerPlayer in game.players.values():
		if not who.has(q) and q.job == null and Job.at(q).distance_to(offer.place) < NEAR:
			alone = false
			game.note(q, Protocol.NOTE_GOOD, "%s starts a race, %s. Get into the ring with %s and press the key to come along." % [who[0].name, offer.title, offer.needs()])
	go = seconds(ALONE if alone and who.size() == 1 else WITH_OTHERS)
	for p in who:
		_add(p)


func _add(p: ServerPlayer) -> void:
	var r := Racer.new()
	r.p = p
	r.was = Job.at(p)
	racers.append(r)


## Whether somebody who is not in it yet could be.
func takes(p: ServerPlayer) -> bool:
	return game.tick < go and Jobs.is_at(p, offer) and p.job == null and p.body.st.alive and JobOffer.fits(offer.wants, p.body.car.st.model if p.body.car != null and p.body.st.seat == 0 else -1)


func join(p: ServerPlayer) -> void:
	tell(Protocol.NOTE_PLAIN, "%s comes along." % p.name)
	who.append(p)
	p.job = self
	_add(p)


func _racer(p: ServerPlayer) -> Racer:
	for r in racers:
		if r.p == p:
			return r
	return null


func step(dt: float) -> void:
	if game.tick < go:
		return
	if game.tick - go < NetConfig.SNAPSHOT_INTERVAL:
		for r in racers.duplicate():
			if not is_near_start(r.p):
				game.note(r.p, Protocol.NOTE_BAD, "You were not at the start.")
				leave(r.p)
	if ends > 0 and game.tick > ends:
		for p in who.duplicate():
			office.result(p, Protocol.NOTE_BAD, "Too late", "The others have been there for a while.")
			leave(p)
		return
	for r in racers.duplicate():
		if r.took > 0 or over:
			continue
		var fits := r.p.body.car != null and JobOffer.fits(offer.wants, r.p.body.car.st.model)
		r.out = 0.0 if fits else r.out + dt
		if r.out > OUT:
			game.note(r.p, Protocol.NOTE_BAD, "You are out of the race.")
			leave(r.p)
			continue
		var now := Job.at(r.p)
		var share := passes(gates[r.next], r.was, now)
		if share >= 0.0 and fits:
			r.next += 1
			if r.next == gates.size():
				_arrives(r, maxi(roundi((game.tick - go - (1.0 - share) * NetConfig.SNAPSHOT_INTERVAL) * 1000.0 / GameServer.RATE), 1))
		r.was = now


func is_near_start(p: ServerPlayer) -> bool:
	return Job.flat(Job.at(p), offer.place) < offer.reach + 5.0


## How much of the way from one place to the other lies before the gate, or -1.
static func passes(g: Gate, from: Vector3, to: Vector3) -> float:
	var way := to - from
	if way.length_squared() > 40000.0: # that was not driven
		return -1.0
	var off := g.at - from
	if g.dir == Vector3.ZERO: # how high up does not matter, as long as it is not on another road
		if absf(off.y) > 14.0:
			return -1.0
		off.y = 0.0
		way.y = 0.0
	var t := clampf(off.dot(way) / maxf(way.length_squared(), 1e-6), 0.0, 1.0)
	return t if (off - way * t).length() < g.reach else -1.0


func _arrives(r: Racer, took: int) -> void:
	r.took = took
	_there += 1
	var p := r.p
	var place := _there
	if place == 1:
		ends = seconds(LAST)
	var beaten := racers.size() - place
	var sum := WINS * beaten
	office.pay(p, sum)
	var says := office.score(p, offer, took)
	if racers.size() > 1:
		office.result(p, Protocol.NOTE_GOOD, ["", "1st", "2nd", "3rd"][place] + " place" if place < 4 else "%dth place" % place,
				" · ".join([offer.says(took), "+%s" % Money.text(sum) if sum > 0 else "", says].filter(func(t: String) -> bool: return t != "")))
	else:
		office.result(p, Protocol.NOTE_GOOD, offer.says(took), says if says != "" else "Your best is %s." % _best_of(p))
	who.erase(p)
	office.release(p)
	if who.is_empty():
		over = true


func _best_of(p: ServerPlayer) -> String:
	for row: Array in offer.best:
		if row[0] == p.name:
			return offer.says(row[1])
	return "better"


## 1 for the first: by gates, and by how far it still is to the next one.
func place_of(r: Racer) -> int:
	var place := 1
	for q in racers:
		if q == r:
			continue
		if q.took > 0 or q.next > r.next or q.next == r.next and Job.at(q.p).distance_to(gates[r.next].at) < Job.at(r.p).distance_to(gates[r.next].at):
			place += 1
	return place


func task(p: ServerPlayer) -> JobTask:
	var t := JobTask.new()
	var r := _racer(p)
	t.offer = offer.id
	t.title = offer.title
	t.tick = go
	t.of = gates.size()
	if game.tick < go:
		t.clock = JobTask.COUNT
		t.text = "Wait in the ring for the start." if is_near_start(p) else "Back into the ring!"
	else:
		t.clock = JobTask.UP
		t.done = r.next
		if r.out > 0.0:
			t.text = "Back into %s! %d seconds." % [offer.needs(), int(OUT - r.out) + 1]
	if racers.size() > 1 and game.tick >= go:
		t.place = place_of(r)
		t.among = racers.size()
	for k in range(r.next, mini(r.next + 2, gates.size())):
		var g := gates[k]
		var m := t.mark(JobTask.HOOP if g.dir != Vector3.ZERO else JobTask.GATE, g.at, g.reach)
		m.dir = g.dir
		m.faint = k > r.next
		if k == gates.size() - 1:
			m.says = "Finish"
	return t


func leave(p: ServerPlayer) -> void:
	var r := _racer(p)
	if r != null and r.took == 0:
		racers.erase(r)
	super(p)
