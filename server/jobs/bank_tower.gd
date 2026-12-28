class_name BankTower
extends Heist
## The vault of the bank is under the roof of its tower, and nobody has thought of somebody
## coming from above. Down one goes with a parachute, and away by boat: the police have none.

const PLACE := Vector2(-4440, 900)
const TOWER := Vector2(-180, 3469)
const VAULT := Vector3(8, 0, -6) ## from the middle of the roof, where a mast stands
const BOAT := Vector2(-680, 3940) ## at the mouth of the channel
const PAYS := 5000
const DRILLS := 14.0
const GUARDS := 2

enum { UP, AWAY }

var roof := Vector3.ZERO
var vault := Vector3.ZERO
var safe: Crate
var boat: Car
var guards: Array[Actor] = []
var _woke := false


static func fill(office: Jobs) -> void:
	var o := Offer.new("bank", JobOffer.HEIST, "Bank Tower", "The vault is right under the roof. Land up there, by parachute or by helicopter, see to the two guards and drill it open. Jump off with the money: a boat waits by the channel, and the police have none.")
	o.at(SpecialOrder.open_ground(office.game.plan, PLACE), 3.0)
	o.pays = "%s for each of you" % Money.text(PAYS)
	o.make = func(j: Jobs, of: Offer, all: Array[ServerPlayer]) -> Job: return BankTower.new(j, of, all)
	office.offer(o)


## The roof of the bank: its box in the island.
static func tower(plan: Island) -> int:
	var best := -1
	for o in plan.cells[Island._cell(TOWER.x, TOWER.y)]:
		if plan.ob_kind[o] == Island.OB_TOWER and absf(plan.ob_x[o] - TOWER.x) < 10.0 and absf(plan.ob_z[o] - TOWER.y) < 10.0 and (best < 0 or plan.ob_y1[o] > plan.ob_y1[best]):
			best = o
	return best


func start() -> void:
	share = PAYS
	var plan := game.plan
	var o := tower(plan)
	roof = Vector3(plan.ob_x[o], plan.ob_y1[o], plan.ob_z[o])
	safe = Crate.new()
	safe.look = Crate.SAFE
	vault = roof + VAULT
	safe.pos = vault
	game.add(safe)
	var best := -1
	for k in plan.berths.size():
		if plan.berth_long[k] > 12.0 and (best < 0 or Vector2(plan.berths[k].x, plan.berths[k].y).distance_to(BOAT) < Vector2(plan.berths[best].x, plan.berths[best].y).distance_to(BOAT)):
			best = k
	var b := plan.berths[best]
	game.harbors._empty_out(best, b, CarDB.BARRACUDA)
	boat = vehicle(CarDB.BARRACUDA, 2, Vector3(b.x, Island.WATER_Y, b.y), b.z)
	game.harbors._taken[best] = boat
	boat.berth = best
	until = seconds(1500.0)


func goes_on(_dt: float) -> void:
	if stage == UP:
		if guards.is_empty() and off(roof) < 420.0:
			for k in GUARDS:
				var a := somebody(Person.GUARD, roof + [Vector3(2, 0, 4), Vector3(12, 0, 3)][k], office.rng.randf() * TAU)
				a.goal = a.p.pos
				guards.append(a)
		for a in guards:
			if a.alive():
				a.foes = who
		if not _woke and who.any(_up_there):
			_woke = true
			alarm(roof, 40.0, 40.0, 2)
		return
	gets_away()


func _up_there(p: ServerPlayer) -> bool:
	return p.body.st.alive and absf(Job.at(p).y - roof.y) < 6.0 and Job.flat(Job.at(p), roof) < 24.0


func _at_safe(p: ServerPlayer) -> bool:
	return stage == UP and p.body.car == null and p.body.st.alive and p.body.pos.distance_to(vault) < 2.6


func press(p: ServerPlayer) -> bool:
	if _at_safe(p):
		game.works.begin(p, "Drilling into the vault", DRILLS, p.body.pos, 2.0, _opened, _at_safe)
		return true
	return super(p)


func _opened(p: ServerPlayer) -> void:
	if stage != UP or not who.has(p):
		return
	stage = AWAY
	until = 0
	var marina: Desks.Spot = null
	for s in Desks.all(game.plan):
		if s.kind == Desks.DOCK and (marina == null or absf(Job.flat(s.at, boat.pos) - 3200.0) < absf(Job.flat(marina.at, boat.pos) - 3200.0)):
			marina = s
	goal = marina.at
	reach = 38.0
	for q in who:
		if _up_there(q) and q.body.car == null:
			q.body.st.packed = true
	alarm(roof, 40.0, 80.0, 3)
	take(p)
	tell(Protocol.NOTE_PLAIN, "The alarm goes off. Put on a parachute and jump!")


## One can try again as long as nobody has been at the vault.
func died(p: ServerPlayer) -> void:
	super(p)


func late() -> void:
	fails("Too late", "The bank has moved the money.")


func end() -> void:
	super()
	if not safe.gone:
		game.remove(safe)


func task(p: ServerPlayer) -> JobTask:
	var t := JobTask.new()
	t.offer = offer.id
	t.title = offer.title
	t.pay = PAYS
	if stage == UP:
		if _up_there(p):
			var left := guards.filter(func(a: Actor) -> bool: return a.alive())
			t.text = "Drill the vault open." if left.is_empty() else "The guards shoot. See to them, and to the vault."
			for a: Actor in left:
				t.thing(a.p, "", JobTask.FOE)
			t.mark(JobTask.GO, vault, 2.4)
			if _at_safe(p):
				t.key = "drill the vault open"
		else:
			t.text = "Take a plane or a helicopter, and get onto the roof of the bank tower. Whoever jumps out of a plane has a parachute."
			t.mark(JobTask.TARGET, roof, 9.0, "Bank")
		return t
	away_text(p, t, "the marina on the map")
	if holder == p and p.body.car == null and not boat.gone and not boat.st.dead:
		t.text = "Jump, and get to the boat by the channel." if _up_there(p) else "Get to the boat by the channel, or take another."
		t.marks.clear()
		t.thing(boat, "Boat")
		t.mark(JobTask.BUYER, goal, reach, "Marina")
	return t
