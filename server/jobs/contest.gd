class_name Contest
extends Heist
## Two crews want the same truck full of money, and only one of them is paid. The other crew
## are players if any come along. If not, some people who live here take their place.
##
## Whoever has opened the doors at the back has to get the money to a place of their own.
## Until they are there everybody else can still take it from them.

const OPENS := 8.0 ## seconds that the doors take
const OPENS_THEM := 12.0 ## and for those who are not players

var sides: Array = [[], []] ## the players in either crew
var goals: Array[Vector3] = [Vector3.INF, Vector3.INF]
var truck: Car
var gangs: Array[Gang] = []
var carrier: Actor = null ## the one of a gang who has it
var carriers: Gang = null
var _opening := 0.0


func _init(p_office: Jobs, p_offer: Offer, p_who: Array[ServerPlayer]) -> void:
	super(p_office, p_offer, p_who)
	sides[0] = p_who.duplicate()


# ------------------------------------------------------------ who is on which side

func side(p: ServerPlayer) -> int:
	return 1 if sides[1].has(p) else 0


## Nobody but the ones who began: the others are not players.
func alone() -> bool:
	return sides[1].is_empty()


## Whether another crew can still come in.
func open() -> bool:
	return false


## Those of the crew who were not there in the beginning can come along at any time.
func _side_for(some: Array[ServerPlayer]) -> int:
	for s in 2:
		if sides[s].any(func(p: ServerPlayer) -> bool: return p.crew.has(some[0])):
			return s
	return 1 if alone() and open() else -1


func takes(some: Array[ServerPlayer]) -> bool:
	return _side_for(some) >= 0


func enters(some: Array[ServerPlayer]) -> void:
	var s := _side_for(some)
	var fresh := s == 1 and alone()
	for p in some:
		who.append(p)
		sides[s].append(p)
		p.job = self
	for p in who:
		if fresh:
			game.note(p, Protocol.NOTE_BAD, "%s: that is the other crew." % ", ".join(sides[1 - side(p)].map(func(q: ServerPlayer) -> String: return q.name)))
		elif not some.has(p):
			game.note(p, Protocol.NOTE_PLAIN, "%s comes along." % some[0].name)


func mates(p: ServerPlayer) -> Array[ServerPlayer]:
	var out: Array[ServerPlayer] = []
	out.assign(sides[side(p)].filter(func(q: ServerPlayer) -> bool: return q != p))
	return out


func bars(_p: ServerPlayer, by: ServerPlayer) -> String:
	return "There is no room for anybody else there." if sides[side(by)].size() >= offer.most else ""


func joins(p: ServerPlayer, by: ServerPlayer) -> void:
	sides[side(by)].append(p)
	super(p, by)


## All who could come in as the other crew.
func others() -> Array[ServerPlayer]:
	var out: Array[ServerPlayer] = []
	for q: ServerPlayer in game.players.values():
		if q.job == null and not sides[0][0].crew.has(q):
			out.append(q)
	return out


func leave(p: ServerPlayer) -> void:
	super(p)
	for s: Array in sides:
		s.erase(p)


# ------------------------------------------------------------ the truck

func bring_truck(at: Vector3, yaw: float, locked: bool) -> void:
	truck = vehicle(CarDB.ARMORED, ArmoredTruck.PAINT + int(not locked), at, yaw)
	truck.locked = locked
	truck.armor = 0.3


## Where one stands to open it.
func back() -> Vector3:
	return CarMotor.foot(truck.st) - truck.st.forward() * (CarDB.HALF_LONG[CarDB.ARMORED] + 0.7)


## Whether it is still shut, and within reach of somebody who stands there.
func at_doors(p: ServerPlayer) -> bool:
	return not _is_open() and p.body.car == null and p.body.st.alive and p.body.pos.distance_to(back()) < 2.4 and truck.st.vel.length() < 1.0


func _is_open() -> bool:
	return holder != null or lies != null or carrier != null or truck == null or truck.gone or truck.st.dead


func press(p: ServerPlayer) -> bool:
	if may_open(p) and at_doors(p):
		game.works.begin(p, "Opening the doors", OPENS, p.body.pos, 1.8, _opens, at_doors)
		return true
	return super(p)


func _opens(p: ServerPlayer) -> void:
	if at_doors(p) and who.has(p):
		opened()
		alarm(truck.pos, 60.0, 40.0, 2)
		take(p)


func may_open(_p: ServerPlayer) -> bool:
	return true


## Somebody has got at the money.
func opened() -> void:
	pass


## Somebody of a gang stands at the doors. True once they are open.
func pries(g: Gang, dt: float) -> bool:
	var a := g.busy
	var there := a != null and a.alive() and a.p.car == null and Job.flat(a.p.pos, back()) < 2.0 and truck.st.vel.length() < 1.0
	_opening = _opening + dt if there else maxf(_opening - dt, 0.0)
	if _opening < OPENS_THEM:
		return false
	opened()
	grabs(g, a)
	return true


# ------------------------------------------------------------ who has it

func take(p: ServerPlayer) -> void:
	holder = p
	_clear_ground()
	for q in who:
		if q == p:
			game.note(q, Protocol.NOTE_GOOD, "You have %s." % loot)
		elif side(q) == side(p):
			game.note(q, Protocol.NOTE_GOOD, "%s has %s." % [p.name, loot])
		else:
			game.note(q, Protocol.NOTE_BAD, "%s of the other crew has %s." % [p.name, loot])


func grabs(g: Gang, a: Actor) -> void:
	carrier = a
	carriers = g
	holder = null
	_clear_ground()
	tell(Protocol.NOTE_BAD, "They have %s! Do not let them get away." % loot)


func _clear_ground() -> void:
	if lies != null:
		game.remove(lies)
		lies = null


func put_down(at: Vector3) -> void:
	carrier = null
	carriers = null
	_clear_ground()
	super(at)


## Nobody is out of it because they died: they come back from the hospital.
func died(p: ServerPlayer) -> void:
	if holder == p:
		put_down(p.body.pos)
		tell(Protocol.NOTE_PLAIN, "%s lies where %s fell." % [loot.left(1).to_upper() + loot.substr(1), p.name])


func caught(p: ServerPlayer) -> void:
	if holder == p:
		put_down(p.body.pos)
		tell(Protocol.NOTE_PLAIN, "%s was arrested. %s is still lying there." % [p.name, loot.left(1).to_upper() + loot.substr(1)])
	office.result(p, Protocol.NOTE_BAD, "Arrested", "The others go on without you." if sides[side(p)].size() > 1 else offer.title + " is over.")
	leave(p)


func wins_for(s: int) -> void:
	for p: ServerPlayer in who.duplicate():
		if side(p) == s:
			office.pay(p, share)
			office.result(p, Protocol.NOTE_GOOD, "Got away with it", "+%s%s" % [Money.text(share), " for each of you" if sides[s].size() > 1 else ""])
		else:
			office.result(p, Protocol.NOTE_BAD, "They got away with it", "The other crew has %s." % loot)
	over = true


## Whoever has it is on the way to a safe place.
func gets_away() -> void:
	if lies != null:
		if game.tick > lies_until:
			fails("It is gone", "Somebody else has found %s." % loot)
	elif carrier != null:
		if not carrier.alive():
			put_down(carrier.p.pos)
			tell(Protocol.NOTE_GOOD, "They have dropped it. Take %s!" % loot)
		elif Job.flat(carriers.at(), goals[1]) < 28.0:
			wins_for(1)
	elif holder != null and holder.level() == 0 and holder.body.st.alive:
		var at := Job.at(holder)
		var to := goals[side(holder)]
		if Job.flat(at, to) < reach and absf(at.y - to.y) < 8.0 and holder.body.st.vel.length() < 3.0:
			wins_for(side(holder))


## What a gang does once the truck is open: away with it, or after whoever has it.
func after_it(g: Gang, dt: float) -> void:
	var those := g.up()
	if those.is_empty():
		return
	if carriers == g and carrier != null:
		g.busy = carrier
		g.rams = null
		g.hurry = 1.15
		g.go(goals[1], 18.0, dt)
	elif lies != null:
		g.busy = those[-1]
		g.go(lies.pos, 9.0, dt)
		if g.busy.p.car == null and Job.flat(g.busy.p.pos, lies.pos) < 1.8:
			grabs(g, g.busy)
	elif holder != null:
		var speed := holder.body.st.vel.length() if holder.body.car != null else 0.0
		g.busy = null
		g.rams = holder.body.car
		g.go(Job.at(holder) + holder.body.st.vel * clampf(g.at().distance_to(Job.at(holder)) / 45.0, 0.0, 1.2), 13.0, dt, speed)


## Another car full of them, from where nobody sees them come.
func call_gang(many: int, to: Vector3) -> Gang:
	var g := Gang.from_afar(self, many, to)
	if g != null:
		g.foes = who
		gangs.append(g)
	return g


## Those who are out of it go. `far` is how far off they give up.
func thin_out(from: Vector3, far: float) -> void:
	for g in gangs.duplicate():
		if g.beaten() or g != carriers and g.at().distance_to(from) > far:
			gangs.erase(g)
			g.leave()


func late() -> void:
	fails("Too late", "Others have come for the truck.")


# ------------------------------------------------------------ what there is to say

func away_text(p: ServerPlayer, t: JobTask, where: String) -> void:
	if carrier != null:
		t.text = "They have %s. Stop their car, and take it back!" % loot
		t.thing(carriers.car if carrier.p.car == carriers.car else carrier.p, "The money")
	elif holder != null and side(holder) != side(p):
		t.text = "%s has %s. Stop them, and take it!" % [holder.name, loot]
		t.thing(holder.body, holder.name)
	else:
		goal = goals[side(p)]
		super(p, t, where)
	_mark_foes(p, t)


## Those who shoot, if they are near.
func _mark_foes(p: ServerPlayer, t: JobTask) -> void:
	for g in gangs:
		if g.beaten() or g.at().distance_to(Job.at(p)) > 260.0:
			continue
		if g.at_wheel() != null:
			if carrier == null or g != carriers:
				t.thing(g.car, "", JobTask.FOE)
		else:
			for a in g.up():
				if a != carrier:
					t.thing(a.p, "", JobTask.FOE)
	for q: ServerPlayer in sides[1 - side(p)]:
		if q.body.st.alive and q != holder and Job.at(q).distance_to(Job.at(p)) < 260.0:
			t.thing(q.body, "", JobTask.FOE)
