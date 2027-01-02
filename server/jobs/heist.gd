class_name Heist
extends Mission
## A mission about something that is worth stealing. Somebody has it, or it lies somewhere:
## whoever dies drops it, and any of the crew can pick it up again. It has to get to a certain
## place, and nobody there opens while the police are around.

const LIES_FOR := 240.0 ## seconds until somebody else has found it

var loot := "the money" ## in words
var look := Crate.BAG
var share := 0 ## what everybody at it gets
var holder: ServerPlayer = null
var lies: Crate = null
var goal := Vector3.INF
var reach := 11.0
var lies_until := 0


## Now they have it.
func take(p: ServerPlayer) -> void:
	holder = p
	if lies != null:
		game.remove(lies)
		lies = null
	game.note(p, Protocol.NOTE_GOOD, "You have %s." % loot)
	for q in who:
		if q != p:
			game.note(q, Protocol.NOTE_PLAIN, "%s has %s." % [p.name, loot])


func put_down(at: Vector3) -> void:
	holder = null
	lies = Crate.new()
	lies.look = look
	lies.pos = at
	if game.plan.ground(at.x, at.z, at.y + 0.5).y == Island.WATER:
		lies.pos.y = game.plan.rests_at(at.x, at.z, at.y + 0.5)
	lies_until = seconds(LIES_FOR)
	game.add(lies)


## Within reach of whoever stands there or sits in something that does.
func at_loot(p: ServerPlayer) -> bool:
	return lies != null and not lies.falls and p.body.st.alive and Job.at(p).distance_to(lies.pos) < (4.0 if p.body.car == null else 5.5) and p.body.st.vel.length() < 6.0


func press(p: ServerPlayer) -> bool:
	if at_loot(p):
		take(p)
		return true
	return false


func died(p: ServerPlayer) -> void:
	if holder == p:
		put_down(p.body.pos)
		tell(Protocol.NOTE_BAD, "%s lies where %s fell." % [loot.capitalize().left(1) + loot.substr(1), p.name if who.size() > 1 else "you"])
	if holder == null and lies == null: # nothing is won yet, and nothing lost
		super(p)


## They have it all, and the rest of the crew has nothing to run with any more.
func caught(p: ServerPlayer) -> void:
	if holder == p:
		holder = null
		tell(Protocol.NOTE_BAD, "The police have %s." % loot)
		for q in who.duplicate():
			if q != p:
				office.result(q, Protocol.NOTE_BAD, "It is over", "%s was arrested with %s." % [p.name, loot])
				leave(q)
	super(p)


func leave(p: ServerPlayer) -> void:
	if holder == p and who.size() > 1:
		put_down(p.body.pos)
	super(p)


func end() -> void:
	super()
	if lies != null:
		game.remove(lies)
		lies = null


## The last part of each of them: away with it.
func gets_away() -> void:
	if lies != null and not lies.falls and game.tick > lies_until:
		fails("It is gone", "Somebody else has found %s." % loot)
		return
	if holder == null or holder.level() > 0 or not holder.body.st.alive:
		return
	var at := Job.at(holder)
	if Job.flat(at, goal) < reach and absf(at.y - goal.y) < 8.0 and holder.body.st.vel.length() < 3.0:
		pays(share, "")
		wins("Got away with it")


## And what there is to say about that.
func away_text(p: ServerPlayer, t: JobTask, where: String) -> void:
	if lies != null:
		t.text = "Pick up %s." % loot
		t.mark(JobTask.GO, lies.pos, 2.5)
		if at_loot(p):
			t.key = "take %s" % loot
	elif holder != null:
		var hunted := holder.level() > 0
		if holder == p:
			t.text = ("Lose the police, then bring %s to %s." if hunted else "Bring %s to %s.") % [loot, where]
		else:
			t.text = ("%s has %s. Help them lose the police." if hunted else "%s has %s. Get them there safely.") % [holder.name, loot]
			t.thing(holder.body, holder.name, JobTask.FRIEND)
		t.mark(JobTask.GO, goal, reach)
