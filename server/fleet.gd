class_name Fleet
extends RefCounted
## What players keep: cars in a garage, boats at a marina, planes and helicopters in a hangar.
##
## One buys the place once, and it is good everywhere: whatever is put away at one garage can
## be taken out at any other. What is out and gets lost comes back by itself, and only what
## was wrecked costs something.

enum { IN, OUT, YARD, WRECK }
const ROOM: Array[int] = [6, 4, 4] ## for how many of each, by Desks' kinds
const COSTS: Array[int] = [2500, 4000, 10000]
const FETCH: Array[int] = [50, 100, 250] ## to have one brought that stands about somewhere
const PLACE: Array[String] = ["garage", "boat slip", "hangar"]
const ABOUT: Array[String] = [
	"Yours once and for all, at every garage on the island. Room for 6 cars. Whatever you put away is repaired, and it is here when you come back another day.",
	"Yours once and for all, at every marina on the island. Room for 4 boats. Whatever you put away is repaired, and it is here when you come back another day.",
	"Yours once and for all, at every airfield on the island. Room for 4 planes and helicopters. Whatever you put away is repaired, and it is here when you come back another day.",
]
## What a car, a boat or a plane is worth, by its model. A new one is never sold here: this is
## for what a wreck costs.
const WORTH: Array[int] = [9000, 14000, 16000, 65000, 22000, 32000, 30000, 17000, 38000, 7000, 13000, 34000, 45000, 42000, 29000, 85000, 120000, 24000, 60000, 240000,
		8000, 9000, 26000, 70000, 160000, 190000, 85000, 420000, 1900000,
		90000, 110000, 240000, 1400000, 4200000, 300000, 30000000, 18000000, 260000, 480000, 2600000, 11000000]

enum { BUY = 1, AWAY = 2, GIVE_UP = 3, FILL = 4, TAKE = 100, FETCH_IT = 200, PAY_FOR = 300, LET_GO = 400 } ## what is picked


class Kept:
	var model := 0
	var paint := 0
	var tint := 0
	var state := IN
	var eid := 0 ## the car it is, while it is out
	var fuel := 1.0 ## and what is in its tank while it is not
	var slot := Vector3.ZERO ## in the garage of a home: where in it, and as y which way it looks, see Estate


var game: GameServer


func _init(p_game: GameServer) -> void:
	game = p_game


static func owns(p: ServerPlayer, kind: int) -> bool:
	return p.places >> kind & 1 == 1


static func of(p: ServerPlayer, kind: int) -> Array:
	return p.fleet.filter(func(k: Kept) -> bool: return Desks.kept(k.model) == kind)


static func repair(model: int) -> int:
	return clampi(roundi(WORTH[model] * 0.03 / 50.0) * 50, 150, 5000)


## The car it is right now, or null.
func car_of(k: Kept) -> Car:
	var car := game.ents.get(k.eid) as Car
	return car if car != null and car.kept == k else null


func look(k: Kept) -> int:
	if k.state == OUT:
		var car := car_of(k)
		if car == null:
			k.state = IN
		elif car.st.dead:
			k.state = WRECK
	return k.state


## A car is about to be gone for good. What was not wrecked finds its own way home.
func lost(car: Car) -> void:
	if car.kept != null:
		var k: Kept = car.kept
		k.state = WRECK if car.st.dead else IN
		k.eid = 0
		k.fuel = car.st.fuel
		car.kept = null


func whose(car: Car) -> ServerPlayer:
	for p: ServerPlayer in game.players.values():
		if car.kept != null and (p.fleet.has(car.kept) or game.estate.owns_car(p, car.kept)):
			return p
	return null


# ------------------------------------------------------------ what it says there

func menu(p: ServerPlayer, s: Desks.Spot) -> DeskMenu:
	var m := DeskMenu.new()
	var kind := s.keeps
	m.title = [Stores.NAMES[Rooms.GARAGE], "Marina", "Airfield"][kind]
	if s.name != "":
		m.title = s.name if kind == Desks.AIR else "%s, %s" % [m.title, s.name]
	if not owns(p, kind):
		m.note = ABOUT[kind]
		_gas(p, m)
		m.row(BUY, "Buy a %s" % PLACE[kind], Money.text(COSTS[kind]), p.cash >= COSTS[kind])
		return m
	var mine := of(p, kind)
	if p.giving_up:
		m.note = "Which one do you give up for good?"
		for k in mine.size():
			m.row(LET_GO + k, CarDB.NAMES[mine[k].model])
		m.row(GIVE_UP, "None of them")
		return m
	var car := p.body.car if p.body.st.seat == 0 else null
	if car != null:
		var why := _bars(p, s, car)
		m.row(AWAY, "Put the %s away" % CarDB.NAMES[car.st.model], why, why == "")
		_gas(p, m)
	for k in mine.size():
		var it: Kept = mine[k]
		var called: String = CarDB.NAMES[it.model]
		match look(it):
			IN:
				m.row(TAKE + k, "Take out the %s" % called)
			OUT:
				var there := car_of(it)
				var by: Person = there.riders[0]
				if by == p.body:
					continue
				m.row(FETCH_IT + k, "Have the %s brought here" % called, Money.text(FETCH[kind]) if by == null else "somebody is in it", by == null and p.cash >= FETCH[kind])
			YARD:
				m.row(TAKE + k, "The %s" % called, "in the police yard", false)
			WRECK:
				m.row(PAY_FOR + k, "Repair the %s" % called, Money.text(repair(it.model)), p.cash >= repair(it.model))
	if mine.is_empty() and car == null:
		m.note = ["Drive a car into the ring outside, and you can put it away here.", "Come in to one of the berths with a boat, and you can put it away here.", "Land, roll up to where the planes stand, and you can put it away here."][kind]
	elif not mine.is_empty():
		m.note = "Room for %d, %d taken." % [ROOM[kind], mine.size()]
		m.row(GIVE_UP, "Give one up")
	return m


## Gas for the boat or plane they have come in, and what it costs to have it filled up.
func _gas(p: ServerPlayer, m: DeskMenu) -> void:
	var car := p.body.car if p.body.st.seat == 0 else null
	if car == null or not CarDB.is_craft(car.st.model) or car.st.fuel > 0.995:
		return
	var price := Pumps.price_at(game.plan, car.st, game.tick)
	if price > 0:
		var room := Fuel.room(car.st)
		m.row(FILL, "Fill it up: %s at %s" % [Fuel.much_text(car.st.model, room), Fuel.price_text(price)], Money.text(ceili(room * price / 1000.0)), p.cash > 0)


## Why this cannot be put away, or nothing.
func _bars(p: ServerPlayer, s: Desks.Spot, car: Car) -> String:
	if car.st.model == CarDB.CONDOR:
		return "too large for a hangar"
	if Secret.bars(p, car.st.model) != "":
		return Secret.bars(p, car.st.model)
	if car.wanted:
		return "somebody waits for it"
	if p.level() > 0:
		return "lose the police first"
	if game.runs.holds(car):
		return "there is cargo in the trunk"
	if car.kept != null:
		var by := whose(car)
		if by != p:
			return "that is %s's" % by.name if by != null else "somebody else's"
		if p.fleet.has(car.kept):
			return ""
	if of(p, s.keeps).size() >= ROOM[s.keeps]:
		return "no room left"
	return ""


# ------------------------------------------------------------ what is done about it

## True if the list is to be shown again.
func pick(p: ServerPlayer, s: Desks.Spot, code: int) -> bool:
	var kind := s.keeps
	if code == FILL:
		game.refuel.begin(p)
		return false
	if not owns(p, kind):
		if code != BUY:
			return true
		if p.cash < COSTS[kind]:
			game.note(p, Protocol.NOTE_BAD, "That is %s more than you have." % Money.text(COSTS[kind] - p.cash))
			return true
		p.cash -= COSTS[kind]
		p.places |= 1 << kind
		game.note(p, Protocol.NOTE_GOOD, "You have a %s now: %s." % [PLACE[kind], Money.text(COSTS[kind])])
		return true
	if code == GIVE_UP:
		p.giving_up = not p.giving_up
		return true
	if code == AWAY:
		var car := p.body.car
		if car != null and p.body.st.seat == 0 and _bars(p, s, car) == "":
			put_away(p, car)
		return false
	var mine := of(p, kind)
	var n := code % 100
	if n >= mine.size():
		return true
	var it: Kept = mine[n]
	var state := look(it)
	match code / 100 * 100:
		LET_GO:
			p.giving_up = false
			if state == OUT:
				car_of(it).kept = null
			elif state == YARD and car_of(it) != null:
				car_of(it).kept = null
			p.fleet.erase(it)
			game.note(p, Protocol.NOTE_PLAIN, "The %s is not yours any more." % CarDB.NAMES[it.model])
			return true
		TAKE:
			if state != IN:
				return true
		FETCH_IT:
			if state != OUT or car_of(it).riders[0] != null or not _pays(p, FETCH[kind]):
				return true
			game.remove(car_of(it))
		PAY_FOR:
			if state != WRECK or not _pays(p, repair(it.model)):
				return true
			var wreck := car_of(it)
			if wreck != null: # what is left of it stays where it is
				wreck.kept = null
			it.state = IN
			it.eid = 0
			game.note(p, Protocol.NOTE_GOOD, "The %s is as good as new." % CarDB.NAMES[it.model])
			return true
		_:
			return true
	return not bring(p, s, it)


func _pays(p: ServerPlayer, sum: int) -> bool:
	if p.cash < sum:
		return false
	p.cash -= sum
	return true


func put_away(p: ServerPlayer, car: Car) -> void:
	var it: Kept = car.kept
	if it == null:
		it = Kept.new()
		it.model = car.st.model
		p.fleet.append(it)
	elif not p.fleet.has(it): # until now it was kept in a garage of their own
		game.estate.moves_out(p, it)
		p.fleet.append(it)
	it.paint = car.paint
	it.tint = car.tint
	it.state = IN
	it.eid = 0
	it.fuel = car.st.fuel
	car.kept = null
	for who in car.riders.duplicate():
		if who != null:
			game._leave_car(who)
			who.st.vel = Vector3.ZERO
			if who.st.packed: # nobody needs a parachute on the ground
				who.st.packed = false
	game.remove(car)
	game.note(p, Protocol.NOTE_GOOD, "The %s is in your %s." % [CarDB.NAMES[it.model], PLACE[Desks.kept(it.model)]])


## Out it comes, with its owner at the wheel. False if there is no room for it.
func bring(p: ServerPlayer, s: Desks.Spot, it: Kept) -> bool:
	var car := game.harbors.berth_for(it.model, it.paint, s) if s.keeps != Desks.CAR else _on_ring(it, s)
	if car == null:
		game.note(p, Protocol.NOTE_BAD, "There is no room for it here right now." if s.keeps == Desks.CAR else "There is no free place here that it fits into.")
		return false
	it.state = OUT
	it.eid = car.eid
	car.kept = it
	car.tint = it.tint
	car.gassed = true
	car.st.fuel = maxf(it.fuel, Fuel.LEAST) # enough to get to a pump
	car.touched = true
	car.left_at = game.tick
	game.seat(p, car)
	return true


func _on_ring(it: Kept, s: Desks.Spot) -> Car:
	if not game.make_room(s.at, CarDB.HALF_LONG[it.model] + 1.0):
		return null
	return game.put_car(it.model, it.paint, s.at, s.out)


# ------------------------------------------------------------ kept between visits

static func to_row(p: ServerPlayer) -> Array:
	return p.fleet.map(row_of)


static func row_of(k: Kept) -> Array:
	return [CarDB.NAMES[k.model], k.paint, int(k.state == WRECK), roundi(k.fuel * 100.0), k.tint]


## What is written down is its name. It used to be its number, until the army came in between.
static func _model(what: Variant) -> int:
	if what is String:
		return CarDB.NAMES.find(what)
	var n := int(what)
	return n if n < 17 else n + 3 if n < 33 else n + 4


static func from_row(p: ServerPlayer, rows: Variant) -> void:
	if not rows is Array:
		return
	for row: Variant in rows:
		var k := of_row(row)
		if k != null and p.fleet.size() < 14:
			p.fleet.append(k)


static func of_row(row: Variant) -> Kept:
	if not row is Array or row.size() not in [3, 4, 5]:
		return null
	var k := Kept.new()
	k.model = _model(row[0])
	if k.model < 0 or k.model >= CarDB.ALL:
		return null
	k.paint = int(row[1]) & 0xFFFF
	k.state = WRECK if int(row[2]) == 1 else IN
	k.fuel = clampf(int(row[3]) / 100.0, 0.0, 1.0) if row.size() >= 4 else 1.0 # before there was any gas
	k.tint = clampi(int(row[4]), 0, Mods.TINTS.size() - 1) if row.size() == 5 else 0
	return k
