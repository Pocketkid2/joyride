class_name Jobs
extends RefCounted
## Everything one can do here besides driving cargo about: races and other challenges,
## missions and heists. This knows what there is, who is at what, and who works with whom.

enum { START, QUIT, ASK, JOIN, REFUSE, PART } ## what a client may ask for, see Protocol.C_JOB
const CREW := 4
const CLOSE := 60.0 ## metres from which on one's crew comes along
const TELL := 6 ## ticks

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
	p.job = null
	_tell(p)


## What they have to do, if that is no longer what they were told.
func _tell(p: ServerPlayer) -> void:
	var w := Protocol.writer(Protocol.S_TASK)
	w.put_u8(int(p.job != null))
	if p.job != null:
		var t := p.job.task(p)
		t.free = p.job.leaves_time()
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
		if who.size() < o.most and (q == p or Job.at(q).distance_to(Job.at(p)) < CLOSE and q.body.st.alive and q.job == null and q.cargo == null and q.fare == null):
			who.append(q)
	for job in running: # another crew has begun it already
		if job is Contest and job.offer == o and not job.over and (job as Contest).takes(who):
			(job as Contest).enters(who)
			return true
	if who.size() < o.least:
		game.note(p, Protocol.NOTE_BAD, "That takes %d players. Ask somebody on the Jobs page to join your crew, and be here together." % o.least)
		return false
	begin(o.make.call(self, o, who))
	return true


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
		ASK:
			var q := _player(which)
			if q == null or q == p or p.crew.has(q):
				return
			if p.crew.size() + q.crew.size() > CREW:
				game.note(p, Protocol.NOTE_BAD, "A crew is four at most.")
			elif not q.asked.has(p.body.eid):
				q.asked.append(p.body.eid)
				game.note(q, Protocol.NOTE_GOOD, "%s would like you in their crew. Say yes on the Jobs page of the menu." % p.name)
				game.note(p, Protocol.NOTE_PLAIN, "You asked %s." % q.name)
				tell_crew(q)
		JOIN:
			var q := _player(which)
			if q == null or not p.asked.has(which):
				return
			p.asked.erase(which)
			if p.crew.size() + q.crew.size() > CREW:
				game.note(p, Protocol.NOTE_BAD, "That crew is full.")
			else:
				for r in p.crew.duplicate():
					q.crew.append(r)
					r.crew = q.crew
				for r in q.crew:
					game.note(r, Protocol.NOTE_GOOD, "%s: that is your crew now." % ", ".join(q.crew.map(func(s: ServerPlayer) -> String: return s.name)))
					tell_crew(r)
			tell_crew(p)
		REFUSE:
			p.asked.erase(which)
			tell_crew(p)
		PART:
			part(p)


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
	for eid in p.asked:
		w.put_u16(eid)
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
