class_name Convoy
extends Contest
## One crew drives a truck full of money from one end of the island to the other, and the
## other crew wants it. If nobody is there to be the other one, people from here come for it,
## one car after another.

const PAYS := 2500
const FIRST := 25.0 ## seconds on the way until somebody comes for it
const PAUSE := 28.0
const WAVES: Array[int] = [2, 3, 3, 3] ## how many sit in each car

enum { LOADS, ROLLS, AWAY }

var from := Vector3.ZERO
var waves := 0
var next := 0


static func fill(office: Jobs) -> void:
	var o := Offer.new("convoy", JobOffer.RIVALS, "Convoy", "Your crew brings an armored truck full of money to the other side of the island. It stands close to where you are. Another crew that starts this while you are on your way is out to stop it and take the money. If nobody does, others from here will try.")
	o.anywhere = true
	o.pays = "%s for each of the crew that ends up with the money" % Money.text(PAYS)
	o.make = func(j: Jobs, of: Offer, all: Array[ServerPlayer]) -> Job: return Convoy.new(j, of, all)
	office.offer(o)


func open() -> bool:
	return stage != AWAY


func start() -> void:
	share = PAYS
	var spot := curb(Job.at(who[0]), 18.0, 260.0)
	bring_truck(spot[0], spot[1], false)
	from = truck.pos
	goals = [somewhere(from, 3300.0, 5200.0), somewhere(from, 1500.0, 3000.0)]
	until = seconds(1500.0)
	for q in others():
		game.note(q, Protocol.NOTE_GOOD, "%s drives a truck full of money across the island. Want it? Start Convoy on the Jobs page." % who[0].name)


## A player at its wheel, or null.
func driver() -> ServerPlayer:
	return truck.riders[0].owner if not truck.gone and truck.riders[0] != null and truck.riders[0].st.alive else null


func may_open(p: ServerPlayer) -> bool:
	return side(p) == 1


func opened() -> void:
	stage = AWAY
	until = 0


func goes_on(dt: float) -> void:
	if stage == AWAY:
		for g in gangs:
			after_it(g, dt)
		gets_away()
		thin_out(Job.at(holder) if holder != null else lies.pos if lies != null else Vector3.INF, 500.0 if holder != null or lies != null else INF)
		return
	if truck.gone or truck.st.dead:
		opened()
		put_down(truck.pos)
		tell(Protocol.NOTE_BAD, "The truck blew up. The money lies next to it.")
		return
	var by := driver()
	if by != null and who.has(by):
		var to := goals[side(by)]
		if Job.flat(truck.pos, to) < reach and absf(truck.pos.y - to.y) < 8.0 and truck.st.vel.length() < 3.0:
			wins_for(side(by))
			return
	if stage == LOADS:
		if Job.flat(truck.pos, from) > 60.0:
			stage = ROLLS
			next = seconds(FIRST)
		return
	for g in gangs:
		var those := g.up()
		if those.is_empty():
			continue
		g.busy = those[-1]
		g.rams = truck
		var speed := truck.st.vel.length()
		var there := truck.pos + truck.st.vel * clampf(g.at().distance_to(truck.pos) / 45.0, 0.0, 1.2)
		if g.at_wheel() == null and speed < 1.5:
			there = back()
		g.go(there, 12.0, dt, speed)
		if pries(g, dt):
			return
	thin_out(truck.pos, 420.0)
	if gangs.is_empty():
		if next == 0:
			next = seconds(PAUSE)
		elif alone() and game.tick > next and waves < WAVES.size() and Job.flat(truck.pos, goals[0]) > 350.0:
			next = seconds(3.0)
			if call_gang(WAVES[waves], truck.pos) != null:
				waves += 1
				next = 0
				tell(Protocol.NOTE_BAD, "Somebody is after the truck.")


func late() -> void:
	fails("Too late", "Nobody waits for that truck any more.")


func task(p: ServerPlayer) -> JobTask:
	var t := JobTask.new()
	t.offer = offer.id
	t.title = offer.title
	t.pay = PAYS
	if stage == AWAY:
		away_text(p, t, "the place on the map")
		return t
	var mine := side(p)
	var by := driver()
	if by == p:
		t.text = "Bring the truck to the place on the map. Somebody will want it." if mine == 0 else "You have the truck. Bring it to the place on the map."
		t.mark(JobTask.GO, goals[mine], reach)
	elif by != null and side(by) == mine:
		t.text = "%s drives. Stay with the truck, and keep the others away from it." % by.name
		t.thing(truck, "Truck")
		t.mark(JobTask.FRIEND, goals[mine], reach, "There")
	elif mine == 0:
		t.text = "Get into the truck. It goes to the other side of the island." if by == null else "%s has your truck! Get it back." % by.name
		t.thing(truck, "Truck")
	else:
		t.text = "Stop the truck, and open the doors at its back. Or drive it away yourself."
		t.thing(truck, "Truck")
	_mark_foes(p, t)
	if mine == 1 and at_doors(p):
		t.key = "open the doors"
	return t
