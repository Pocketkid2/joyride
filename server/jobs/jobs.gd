class_name Jobs
extends RefCounted
## Everything one can do here besides driving cargo about: races and other challenges,
## missions and heists. This knows what there is, who is at what, and who works with whom.

enum { START, QUIT, ASK, JOIN, REFUSE, PART } ## what a client may ask for, see Protocol.C_JOB
const CREW := 4
const CLOSE := 60.0 ## metres from which on one's crew comes along
const TELL := 6 ## ticks
const ASK_AGAIN := 20.0 ## seconds after somebody has said no

var game: GameServer
var offers: Array[Offer] = []
var running: Array[Job] = []
var records: Records
var stunts: Stunts
var rng := RandomNumberGenerator.new()


func _init(p_game: GameServer) -> void:
	game = p_game
	rng.randomize()
	records = Records.new(game.keeps_ledger)
	Courses.fill(self)
	Skydive.fill(self)
	stunts = Stunts.new(self)
	stunts.fill()
	Survive.fill(self)
	Getaway.fill(self)
	SpecialOrder.fill(self)
	NightDrop.fill(self)
	Rescue.fill(self)
	game.holdups.fill(self)
	ArmoredTruck.fill(self)
	NightFlight.fill(self)
	BankTower.fill(self)
	EvidenceRoom.fill(self)
	Duty.fill(self)
	RivalCrews.fill(self)
	Convoy.fill(self)
	MostWanted.fill(self)


func offer(o: Offer) -> Offer:
	o.id = offers.size() + 1
	if o.pays == "" and o.prize > 0:
		o.pays = "Up to %s" % Money.text(o.prize)
	records.fill(o)
	offers.append(o)
	return o


func by_key(key: String) -> Offer:
	for o in offers:
		if o.key == key:
			return o
	return null


## Twenty times a second.
func step(dt: float) -> void:
	stunts.step()
	for job in running.duplicate():
		if not job.over:
			job.step(dt)
		if job.over:
			_end(job)
	if game.tick % TELL == 0:
		for p: ServerPlayer in game.players.values():
			_tell(p)


func _end(job: Job) -> void:
	running.erase(job)
	job.over = true
	job.end()
	for p in job.who.duplicate():
		release(p)
	job.who.clear()


## Nobody is left on the island.
func clear() -> void:
	for job in running.duplicate():
		_end(job)


func release(p: ServerPlayer) -> void:
	_drop_asking(p)
	p.job = null
	_tell(p)


## Whoever they have asked along cannot come any more.
func _drop_asking(p: ServerPlayer) -> void:
	forget_asking(func(eid: int, to: Variant) -> bool: return eid == p.body.eid and to is Job)


## Every invitation that this is true of, by who has sent it and to what, is no longer there.
func forget_asking(which: Callable) -> void:
	for q: ServerPlayer in game.players.values():
		var some := q.asked.keys().filter(func(eid: int) -> bool: return which.call(eid, q.asked[eid]))
		for eid: int in some:
			q.asked.erase(eid)
		if not some.is_empty():
			tell_crew(q)


## What they have to do, if that is no longer what they were told.
func _tell(p: ServerPlayer) -> void:
	var w := Protocol.writer(Protocol.S_TASK)
	w.put_u8(int(p.job != null))
	if p.job != null:
		var t := p.job.task(p)
		t.free = p.job.leaves_time()
		for q in p.job.mates(p):
			t.with.append(q.body.eid)
		t.write(w)
	var data := w.data_array
	if data != p.told:
		p.told = data
		game.transport.send(p.peer, data, true)


# ------------------------------------------------------------ beginning

## The key was pressed. True if that was meant for a job.
func press(p: ServerPlayer) -> bool:
	if p.job != null: # cargo can wait
		return p.job.press(p) or not p.job.leaves_time()
	if p.cargo != null or p.fare != null:
		return false
	var h := game.hauls.of(p)
	if h != null and h.by == null and h.crate.pos.distance_to(p.body.pos) < 4.5: # they pick that up
		return false
	for job in running:
		if job is Race and (job as Race).takes(p):
			(job as Race).join(p)
			return true
	for o in offers:
		if not o.anywhere and not o.always and is_at(p, o):
			start(p, o)
			return true
	return false


static func is_at(p: ServerPlayer, o: JobOffer) -> bool:
	var here := Job.at(p)
	return Job.flat(here, o.place) < o.reach + 1.5 and absf(here.y - o.place.y) < 8.0


func start(p: ServerPlayer, o: Offer, here := false) -> bool:
	var why := _bars(p, o, here)
	if why != "":
		game.note(p, Protocol.NOTE_BAD, why)
		return false
	var who: Array[ServerPlayer] = []
	for q in p.crew:
		if who.size() < o.most and (q == p or Job.at(q).distance_to(Job.at(p)) < CLOSE and q.body.st.alive and q.job == null and q.cargo == null and game.hauls.of(q) == null):
			who.append(q)
	for job in running: # another crew has begun it already
		if job is Contest and job.offer == o and not job.over and (job as Contest).takes(who):
			(job as Contest).enters(who)
			_ask_along(p)
			return true
	if who.size() < o.least:
		game.note(p, Protocol.NOTE_BAD, "That takes %d players. Ask somebody on the Jobs page to join your crew, and be here together." % o.least)
		return false
	begin(o.make.call(self, o, who))
	_ask_along(p)
	return true


## The crew is asked along wherever they are, and nobody else is without a word.
func _ask_along(p: ServerPlayer) -> void:
	if p.job == null or not p.job.shared():
		return
	for q in p.crew:
		if not p.job.who.has(q):
			invite(p, q)
	mention_inviting(p, p.job.who.size())


## Once in a while it helps to know that, if there is anybody else.
func mention_inviting(p: ServerPlayer, are: int) -> void:
	if not p.knows_asking and game.players.size() > are:
		p.knows_asking = true
		game.note(p, Protocol.NOTE_PLAIN, "Others can come along at any time. Invite them on the Jobs page of the menu.")


func begin(job: Job) -> void:
	running.append(job)
	for q in job.who:
		q.job = job
	job.start()
	for q in job.who:
		_tell(q)


## Why they cannot begin that now, or nothing. `here` is for one that begins in several places.
func _bars(p: ServerPlayer, o: Offer, here := false) -> String:
	if not p.body.st.alive or o.always:
		return "Not now."
	if p.job != null:
		return "You are at something already. Finish it or give it up first."
	if p.cargo != null:
		return "Get rid of your cargo first."
	if p.fare != null:
		return "Take your passenger there first."
	if game.hauls.of(p) != null:
		return "You are at something already. Finish it or give it up first."
	if not o.anywhere and not here and not is_at(p, o):
		return "That begins somewhere else. The Jobs page shows you the way."
	if not JobOffer.fits(o.wants, p.body.car.st.model if p.body.car != null and p.body.st.seat == 0 else -1):
		return "You need %s for that." % o.needs() if o.wants != JobOffer.ON_FOOT else "Get out first."
	return o.bars.call(p) if o.bars.is_valid() else ""


# ------------------------------------------------------------ what comes of it

func pay(p: ServerPlayer, sum: int) -> void:
	p.cash += sum


## A score for something that has medals and a table of the best. Gives back what to say.
func score(p: ServerPlayer, o: Offer, got: int) -> String:
	var says := PackedStringArray()
	var m := o.medal_for(got)
	var had: int = p.medals.get(o.key, 0)
	if m > 0:
		says.append("%s medal" % JobOffer.MEDALS[m])
	if m > had:
		var sum := o.worth(m) - o.worth(had)
		p.medals[o.key] = m
		pay(p, sum)
		says.append("+%s" % Money.text(sum))
	var place := records.add(o, p, got)
	if place == 1:
		says.append("the best on this server")
		for q: ServerPlayer in game.players.values():
			if q != p:
				game.note(q, Protocol.NOTE_PLAIN, "%s has the best of %s now: %s." % [p.name, o.title, o.says(got)])
	elif place > 1:
		says.append("number %d on this server" % place)
	if place > 0:
		for q: ServerPlayer in game.players.values():
			show(q, [o])
	elif m > had:
		show(p, [o])
	return " · ".join(says)


## Across the picture.
func result(p: ServerPlayer, tone: int, title: String, text: String) -> void:
	var w := Protocol.writer(Protocol.S_RESULT)
	w.put_u8(tone)
	w.put_utf8_string(title)
	w.put_utf8_string(text)
	game.transport.send(p.peer, w.data_array, true)


## What there is to do, as far as `some` of it goes. Each is told of their own medals.
func show(p: ServerPlayer, some: Array) -> void:
	var from := 0
	while from < some.size():
		var w := Protocol.writer(Protocol.S_OFFERS)
		w.put_u8(0)
		var n := 0
		while from < some.size() and w.get_size() < 6000:
			var o: Offer = some[from]
			o.medal = p.medals.get(o.key, 0)
			stunts.count(p, o)
			o.write(w)
			n += 1
			from += 1
		var data := w.data_array
		data[1] = n
		game.transport.send(p.peer, data, true)


# ------------------------------------------------------------ crews

## What a client asked for, by a button in the menu.
func asks(p: ServerPlayer, what: int, which: int) -> void:
	match what:
		START:
			for o in offers:
				if o.id == which and start(p, o):
					return
		QUIT:
			if p.job != null:
				p.job.quit(p)
			else:
				game.hauls.quit(p)
		ASK:
			var q := _player(which)
			if q == null or q == p:
				return
			invite(p, q)
		JOIN:
			var q := _player(which)
			if q == null or not p.asked.has(which):
				return
			if p.asked[which] != null:
				_come_along(p, q)
				return
			p.asked.erase(which)
			if p.crew.size() + q.crew.size() > CREW:
				game.note(p, Protocol.NOTE_BAD, "That crew is full.")
			else:
				_one_crew(p, q)
				for r in q.crew:
					game.note(r, Protocol.NOTE_GOOD, "%s: that is your crew now." % ", ".join(q.crew.map(func(s: ServerPlayer) -> String: return s.name)))
			tell_crew(p)
		REFUSE:
			if p.asked.has(which):
				p.asked.erase(which)
				p.no_to[which] = game.tick + int(ASK_AGAIN * GameServer.RATE)
				tell_crew(p)
				var q := _player(which)
				if q != null:
					game.note(q, Protocol.NOTE_PLAIN, "%s says no." % p.name)
		PART:
			part(p)


## Somebody is asked to come along to what one is at, or into one's crew if that is nothing that
## others could come along to.
func invite(p: ServerPlayer, q: ServerPlayer) -> void:
	var to: RefCounted = p.job if p.job != null and p.job.shared() else game.hauls.of(p) if p.job == null else null
	if to.who.has(q) if to != null else p.crew.has(q):
		return
	if q.asked.has(p.body.eid) and q.asked[p.body.eid] == to:
		return
	var why := ""
	if q.no_to.get(p.body.eid, 0) > game.tick:
		why = "%s has just said no." % q.name
	elif to is Haul:
		pass
	elif to != null:
		why = to.bars(q, p) if to is not Duty else ""
	elif p.crew.size() + q.crew.size() > CREW:
		why = "A crew is four at most."
	if why != "":
		game.note(p, Protocol.NOTE_BAD, why)
		return
	q.asked[p.body.eid] = to
	game.note(p, Protocol.NOTE_PLAIN, "You have invited %s." % q.name)
	tell_crew(q)


## They have said yes to something that is under way.
func _come_along(p: ServerPlayer, by: ServerPlayer) -> void:
	var to: RefCounted = p.asked[by.body.eid]
	var job := to as Job
	var why := ""
	if not p.body.st.alive:
		why = "Not now."
	elif p.job is Jail:
		why = "You have to get out of here first."
	elif p.job != null:
		why = "You are at something already. Finish it or give it up, then say yes."
	elif p.cargo != null:
		why = "Get rid of your cargo first, then say yes."
	elif p.fare != null:
		why = "Take your passenger there first, then say yes."
	elif game.hauls.of(p) != null:
		why = "You are at something already. Finish it or give it up, then say yes."
	elif job != null:
		why = job.bars(p, by)
	if why != "": # the invitation stays
		game.note(p, Protocol.NOTE_BAD, why)
		return
	for eid: int in p.asked.keys(): # two of them may have asked
		if p.asked[eid] == to:
			p.asked.erase(eid)
	if job != null:
		job.joins(p, by)
		for q in job.mates(p):
			game.note(q, Protocol.NOTE_GOOD, "%s comes along." % p.name)
	else:
		game.hauls.join(p, to)
	if p.crew.size() == 1 and by.crew.size() < CREW: # and to the next one as well
		_one_crew(p, by)
	tell_crew(p)
	result(p, Protocol.NOTE_GOOD, job.offer.title if job != null else "Passenger" if by.fare != null else "Cargo", "With %s" % ", ".join(to.mates(p).map(func(q: ServerPlayer) -> String: return q.name)))
	if job != null:
		for q in job.who:
			_tell(q)


func _one_crew(p: ServerPlayer, q: ServerPlayer) -> void:
	if p.crew == q.crew:
		return
	for r in p.crew.duplicate():
		q.crew.append(r)
		r.crew = q.crew
	for r in q.crew:
		tell_crew(r)


func _player(eid: int) -> ServerPlayer:
	for q: ServerPlayer in game.players.values():
		if q.body.eid == eid:
			return q
	return null


func part(p: ServerPlayer) -> void:
	if p.crew.size() < 2:
		return
	var rest := p.crew
	rest.erase(p)
	p.crew = [p]
	for q in rest:
		game.note(q, Protocol.NOTE_PLAIN, "%s left your crew." % p.name)
		tell_crew(q)
	tell_crew(p)


func tell_crew(p: ServerPlayer) -> void:
	var w := Protocol.writer(Protocol.S_CREW)
	w.put_u8(p.crew.size())
	for q in p.crew:
		w.put_u16(q.body.eid)
	w.put_u8(p.asked.size())
	for eid: int in p.asked:
		var to: RefCounted = p.asked[eid]
		var h := to as Haul
		w.put_u16(eid)
		w.put_u8(0 if to == null else to.offer.id if h == null else Protocol.ASKS_RIDER if h.by != null and h.by.fare != null else Protocol.ASKS_CARGO)
	game.transport.send(p.peer, w.data_array, true)


## They have left the island.
func gone(p: ServerPlayer) -> void:
	if p.job != null:
		p.job.gone(p)
	part(p)
	stunts.forget(p)
	for q: ServerPlayer in game.players.values():
		if q.asked.has(p.body.eid):
			q.asked.erase(p.body.eid)
			tell_crew(q)
