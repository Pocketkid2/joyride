class_name MostWanted
extends Mission
## Everybody on the server sees where one is, and whoever gets one is paid for it. So are
## some people who live on the island, and they come in cars, more of them with every minute.
## Every full minute pays more than the one before. The clock only runs where they can get
## at one: on land, and not on a roof.

const FIRST := 250
const MORE := 100 ## for each further minute
const HEAD := 200 ## what whoever gets them is paid, and that much more for each minute
const HEAD_START := 12.0
const PAUSE := 16.0 ## seconds until the next car comes for one that is beaten
const GANGS: Array[int] = [1, 1, 2, 2, 3] ## so many at once, by the minute
const LOST := 420.0 ## metres from which on they have lost one, and others come

var lasted := 0.0
var gangs: Array[Gang] = []
var next := 0
var _heard := 0


static func fill(office: Jobs) -> void:
	var o := Offer.new("wanted", JobOffer.RIVALS, "Most Wanted", "There is a price on your head, and everybody on the server sees on the map where you are. Hunters who live here come after you as well, more of them every minute. Each full minute you last pays more than the one before.")
	o.anywhere = true
	o.most = 1
	o.scored(JobOffer.TIME, 120000, 240000, 420000, 800)
	o.pays = "%s for the first minute, %s more for each one after that, and medals up to %s" % [Money.text(FIRST), Money.text(MORE), Money.text(o.prize)]
	o.bars = func(_p: ServerPlayer) -> String:
		var other := running(office)
		return "%s is the most wanted already. Go and get them!" % other.who[0].name if other != null else ""
	o.make = func(j: Jobs, of: Offer, all: Array[ServerPlayer]) -> Job: return MostWanted.new(j, of, all)
	office.offer(o)


static func running(office: Jobs) -> MostWanted:
	for job in office.running:
		if job is MostWanted and not job.over:
			return job
	return null


func leaves_time() -> bool:
	return false


func head() -> int:
	return HEAD * (1 + int(lasted / 60.0))


func start() -> void:
	next = seconds(HEAD_START)
	_spread("%s is the most wanted on the island. %s to whoever gets them, and more every minute." % [who[0].name, Money.text(HEAD)])


## Everybody else hears of it.
func _spread(text: String) -> void:
	for q: ServerPlayer in game.players.values():
		if not who.has(q):
			game.note(q, Protocol.NOTE_GOOD, text)


## Whether anybody could get at them.
func in_reach() -> bool:
	var p := who[0]
	var here := Job.at(p)
	if not p.body.st.alive or p.body.st.swims or p.body.car != null and CarDB.is_craft(p.body.car.st.model):
		return false
	return p.body.st.open <= 0.0 and here.y < game.plan.land_y(here.x, here.z) + 9.0


func goes_on(dt: float) -> void:
	var p := who[0]
	if in_reach():
		var was := int(lasted / 60.0)
		lasted += dt
		var now := int(lasted / 60.0)
		if now > was:
			var sum := FIRST + MORE * was
			pays(sum, "%d minute%s" % [now, "" if now == 1 else "s"])
			if now % 2 == 0:
				_spread("%s is still the most wanted. It is %s by now." % [p.name, Money.text(head())])
	for g in gangs.duplicate():
		g.rams = p.body.car
		g.go(Job.at(p) + _lead(p, g), 13.0, dt, p.body.st.vel.length() if p.body.car != null else 0.0)
		if g.beaten() or g.at().distance_to(Job.at(p)) > LOST:
			gangs.erase(g)
			g.leave()
			next = maxi(next, seconds(PAUSE))
	if game.tick >= next and gangs.size() < GANGS[mini(int(lasted / 60.0), GANGS.size() - 1)] and in_reach():
		next = seconds(4.0)
		var g := Gang.from_afar(self, 2 if lasted < 120.0 else 3, Job.at(p))
		if g != null:
			g.foes = who
			g.hurry = 1.05
			gangs.append(g)
			next = seconds(PAUSE)


## They drive to where somebody will be, not to where they are.
func _lead(p: ServerPlayer, g: Gang) -> Vector3:
	return p.body.st.vel * clampf(g.at().distance_to(Job.at(p)) / 45.0, 0.0, 1.2)


func died(p: ServerPlayer) -> void:
	var by := p.killer
	var says := ""
	if by != null and not p.crew.has(by):
		office.pay(by, head())
		office.result(by, Protocol.NOTE_GOOD, "You got them", "+%s for %s" % [Money.text(head()), p.name])
		says = "%s got you" % by.name
		for q: ServerPlayer in game.players.values():
			if q != by and q != p:
				game.note(q, Protocol.NOTE_PLAIN, "%s got %s, and %s for it." % [by.name, p.name, Money.text(head())])
	_ends(p, says)


func caught(p: ServerPlayer) -> void:
	if p.killer != null:
		died(p)
	else:
		_ends(p, "The police got you first")


## What it was worth in the end.
func _ends(p: ServerPlayer, says: String) -> void:
	var ms := int(lasted * 1000.0)
	var got := office.score(p, offer, ms) if lasted >= 10.0 else ""
	var all := PackedStringArray()
	for part: String in [says, "+%s" % Money.text(paid) if paid > 0 else "", got]:
		if part != "":
			all.append(part)
	office.result(p, Protocol.NOTE_PLAIN, offer.says(ms), " · ".join(all) if not all.is_empty() else "No longer the most wanted")
	leave(p)


func quit(p: ServerPlayer) -> void:
	if game.players.has(p.peer):
		_ends(p, "")
	else:
		leave(p)


func gone(p: ServerPlayer) -> void:
	leave(p)


func task(p: ServerPlayer) -> JobTask:
	var t := JobTask.new()
	t.offer = offer.id
	t.title = offer.title
	t.pay = FIRST + MORE * int(lasted / 60.0)
	if in_reach():
		t.clock = JobTask.UP
		t.tick = game.tick - int(lasted * GameServer.RATE)
		t.tick -= t.tick % 6
		t.text = "Stay alive. The next full minute pays. Whoever gets you is paid %s." % Money.text(head())
	else:
		t.text = "The clock stands at %s. It only runs where they can get at you: on land, and not on a roof." % JobOffer.text_of(JobOffer.TIME, int(lasted * 1000.0)).get_slice(".", 0)
	for g in gangs:
		if not g.beaten() and g.at().distance_to(Job.at(p)) < 250.0:
			if g.at_wheel() != null:
				t.thing(g.car, "", JobTask.FOE)
			else:
				for a in g.up():
					t.thing(a.p, "", JobTask.FOE)
	return t
