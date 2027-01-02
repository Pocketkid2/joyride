class_name Hauls
extends RefCounted
## Players who take cargo or a passenger somewhere together.
##
## Whoever takes something begins a Haul. Those of their crew who stand right there are in on
## it, the others of the crew are invited, and so can be anybody else, on the Jobs page. All of
## them see the same circle, the same way and the same clock. Any of them can drive, or pick up
## cargo that another one has lost, and everybody who is there when it arrives is paid in full.

const THERE := 150.0 ## metres from where it is wanted

var game: GameServer
var all: Array[Haul] = []


func _init(p_game: GameServer) -> void:
	game = p_game


func clear() -> void:
	all.clear()


func step() -> void: # twice a second
	for h: Haul in all.duplicate():
		if not _lasts(h):
			end(h)
		elif h.by == null and game.tick > h.due:
			if h.crate.car != null: # one does not drive about with that for ever
				game.runs.crates.erase(h.crate)
				game.send_drops()
			end(h, "Too late. Nobody is waiting for the cargo any more.")


## What somebody is in on, or null.
func of(p: ServerPlayer) -> Haul:
	if p.haul != null and not _lasts(p.haul):
		end(p.haul)
	return p.haul


func _lasts(h: Haul) -> bool:
	if h.by != null:
		return h.by.cargo != null or h.by.fare != null
	return game.runs.crates.has(h.crate)


## Somebody has taken cargo, or somebody is on their way to the car.
func begin(p: ServerPlayer) -> void:
	if p.haul != null: # one of them has picked it up again
		p.haul.by = p
		p.haul.crate = null
		tell(p.haul)
		return
	var h := Haul.new()
	h.by = p
	all.append(h)
	_add(h, p)
	for q in p.crew:
		if q == p or q.job != null or of(q) != null:
			continue
		if q.body.st.alive and Job.at(q).distance_to(Job.at(p)) < Jobs.CLOSE:
			_add(h, q)
			game.note(q, Protocol.NOTE_GOOD, "%s has %s, and you are in on it." % [p.name, "a passenger" if p.fare != null else "cargo"])
		else:
			game.jobs.invite(p, q)
	game.jobs.mention_inviting(p, h.who.size())
	tell(h)


func _add(h: Haul, p: ServerPlayer) -> void:
	h.who.append(p)
	p.haul = h


## They have said yes, or have sat down at the wheel for one of their crew.
func join(p: ServerPlayer, h: Haul) -> void:
	for q in h.who:
		game.note(q, Protocol.NOTE_GOOD, "%s comes along." % p.name)
	_add(h, p)
	tell(h)


## Each of them is told where it has to go.
func tell(h: Haul) -> void:
	for q in h.who:
		game.send_job(q)


func say(h: Haul, tone: int, text: String, but: ServerPlayer = null) -> void:
	for q in h.who:
		if q != but:
			game.note(q, tone, text)


## It is over, for all of them. What has become of the cargo or the passenger is settled already.
func end(h: Haul, why := "", but: ServerPlayer = null) -> void:
	if h == null:
		return
	if why != "":
		say(h, Protocol.NOTE_BAD, why, but)
	all.erase(h)
	var had := h.who.duplicate()
	h.who.clear()
	h.by = null
	for q: ServerPlayer in had:
		q.haul = null
		game.send_job(q)
	game.jobs.forget_asking(func(_eid: int, to: Variant) -> bool: return to == h)


## Somebody is no longer in on it. Whatever they had is out of their hands already.
func leave(p: ServerPlayer) -> void:
	var h := of(p)
	if h == null:
		return
	if h.by == p or h.who.size() < 2:
		end(h)
		return
	h.who.erase(p)
	p.haul = null
	game.send_job(p)
	game.jobs.forget_asking(func(eid: int, to: Variant) -> bool: return to == h and eid == p.body.eid)
	tell(h)


## By the button on the Jobs page.
func quit(p: ServerPlayer) -> void:
	var h := of(p)
	if h == null:
		return
	if p.cargo != null:
		game.runs.drop(p)
	elif p.fare != null and not game.fares.hand_over(p) and not game.fares.set_down(p):
		return
	if p.haul == h:
		say(h, Protocol.NOTE_PLAIN, "%s is no longer in on it." % p.name, p)
		leave(p)


## Whoever had the cargo has put it down, or died. The others can go on with it.
func dropped(p: ServerPlayer, c: Crate, due: int) -> void:
	var h := p.haul
	if h == null or h.who.size() < 2:
		end(h)
		return
	h.by = null
	h.crate = c
	h.due = due
	c.until = maxi(c.until, due)
	say(h, Protocol.NOTE_BAD, "%s has lost the cargo. Pick it up again." % p.name if not p.body.st.alive else "%s has put the cargo down." % p.name, p)
	tell(h)


## It is in the trunk of a car now, and the clock goes on. That much is theirs, even if they are alone.
func stowed(p: ServerPlayer, c: Crate, due: int) -> void:
	var h := p.haul
	if h == null:
		return
	h.by = null
	h.crate = c
	h.due = due
	c.until = maxi(c.until, due + 60)
	say(h, Protocol.NOTE_PLAIN, "The cargo is in the trunk of the %s." % CarDB.NAMES[c.car.st.model], p)
	tell(h)


func tell_of(h: Haul) -> void:
	if h != null:
		tell(h)


## Whether one of them is at the wheel of the car with the cargo in it.
func led(h: Haul) -> bool:
	var drives: Person = h.crate.car.riders[0] if h.crate != null and h.crate.car != null else null
	return drives != null and drives.owner != null and h.who.has(drives.owner)


## Those whose cargo that is, or null.
func whose(c: Crate) -> Haul:
	for h in all:
		if h.by == null and h.crate == c:
			return h
	return null


## Whether somebody belongs to them without having been asked.
func crew_of(h: Haul, p: ServerPlayer) -> bool:
	return h != null and h.who.any(func(q: ServerPlayer) -> bool: return q.crew.has(p))


## One of the others who is alive and near there, or null.
func near(p: ServerPlayer, at: Vector3, reach: float) -> ServerPlayer:
	var best: ServerPlayer = null
	if p.haul != null:
		for q in p.haul.mates(p):
			var off := Job.at(q).distance_to(at)
			if q.body.st.alive and q.job == null and off < reach:
				reach = off
				best = q
	return best


## It has arrived. Everybody who is there gets all of it, and whoever had it does in any case.
func arrives(p: ServerPlayer, at: Vector3, pay: int, extra: int, says: String) -> void:
	var h := p.haul
	var who: Array[ServerPlayer] = [p]
	if h != null:
		who.append_array(h.mates(p))
	for q in who:
		if q == p or q.body.st.alive and Job.at(q).distance_to(at) < THERE:
			q.cash += pay + extra
			game.note(q, Protocol.NOTE_GOOD, "%s: %s%s." % [says, Money.text(pay), ", and %s for being quick" % Money.text(extra) if extra > 0 else ""])
		else:
			game.note(q, Protocol.NOTE_BAD, "Delivered without you. Only those who are there are paid.")
	game.runs_done += 1
	if h != null:
		end(h)
	else:
		game.send_job(p)
