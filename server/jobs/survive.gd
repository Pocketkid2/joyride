class_name Survive
extends Job
## Four stars, and they stay. The police come with all they have, and every minute of it
## pays more than the one before. The clock stands still while they have lost sight of one,
## or a helicopter would do.

const FIRST := 100
const MORE := 50 ## for each further minute
const LOST := 10.0 ## seconds out of their sight after which the clock stops

var lasted := {} ## player -> seconds


static func fill(office: Jobs) -> void:
	var o := Offer.new("survive", JobOffer.CHALLENGE, "Four Stars", "Four stars at once, and they stay for as long as you do. Every full minute pays, each one more than the last. The clock only runs while the police know where you are.")
	o.anywhere = true
	o.scored(JobOffer.TIME, 120000, 240000, 420000, 600)
	o.pays = "%s for the first minute, %s more for each one after that, and medals up to %s" % [Money.text(FIRST), Money.text(MORE), Money.text(o.prize)]
	o.bars = func(_p: ServerPlayer) -> String: return "" if office.game.with_police else "There are no police on this server."
	o.make = func(j: Jobs, of: Offer, who: Array[ServerPlayer]) -> Job: return Survive.new(j, of, who)
	office.offer(o)


func start() -> void:
	for p in who:
		lasted[p] = 0.0
		p.seen_tick = game.tick
	tell(Protocol.NOTE_BAD, "Every officer on the island is on the way.")


func step(dt: float) -> void:
	for p in who:
		p.heat = 100.0
		if not _chased(p):
			continue
		var was: float = lasted[p]
		lasted[p] = was + dt
		if int((was + dt) / 60.0) > int(was / 60.0):
			var sum := FIRST + MORE * int(was / 60.0)
			office.pay(p, sum)
			game.note(p, Protocol.NOTE_GOOD, "%d minute%s: %s." % [int(was / 60.0) + 1, "" if was < 60.0 else "s", Money.text(sum)])


func _chased(p: ServerPlayer) -> bool:
	return p.body.st.alive and game.tick - p.seen_tick < LOST * GameServer.RATE


func task(p: ServerPlayer) -> JobTask:
	var t := JobTask.new()
	t.offer = offer.id
	t.title = offer.title
	t.pay = FIRST + MORE * int(lasted[p] / 60.0)
	if _chased(p):
		t.clock = JobTask.UP
		t.tick = game.tick - int(lasted[p] * GameServer.RATE)
		t.tick -= t.tick % 6 # so that it is not news all the time
		t.text = "Stay alive. The next full minute pays."
	else:
		t.text = "They have lost you, and the clock stands at %s. Let them see you again." % JobOffer.text_of(JobOffer.TIME, int(lasted[p] * 1000.0)).get_slice(".", 0)
	return t


func died(p: ServerPlayer) -> void:
	var says := office.score(p, offer, int(lasted[p] * 1000.0)) if lasted[p] >= 10.0 else ""
	office.result(p, Protocol.NOTE_PLAIN, offer.says(int(lasted[p] * 1000.0)), says if says != "" else "Four stars, and what you made of them.")
	leave(p)
