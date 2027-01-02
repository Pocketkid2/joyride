class_name Estate
extends RefCounted
## The homes that can be bought: which of them are for sale, whose the others are, whom their owners
## have invited, their doors, and the cars in their garages.
##
## About one house in a hundred has a sign in front of it, and every half hour to an hour
## some of the signs move on to others. Whoever owns a home keeps it between visits,
## with their guests and their cars, see Ledger.

const STOCK := 135 ## so many are for sale at a time
const MOVES_ON := 0.33 ## and that part of them changes
const EVERY := Vector2(30.0, 60.0) ## minutes
const BACK := 0.75 ## of what it has cost, when it is sold again
const REST := 3.0 ## seconds in bed
const CALM := 8.0 ## and so long after having been hurt
const OPENS := 2.3 ## metres from a door at which it opens
const STAYS := 45 ## and ticks that it stays open for
const ROOM := 6 ## cars that are kept in one garage, whether they are there or out

enum { BUY = 1, GO, GUESTS, SELL, MAIN, SURE, GARAGE } ## what is picked
const INVITE := 100
const NO_MORE := 200
const PAY_FOR := 300
const LET_GO := 400


class Deed:
	var home: Homes.Home
	var owner: ServerPlayer = null ## null while they are not here
	var token := ""
	var name := ""
	var paid := 0
	var guests := {} ## who may come in, see _key -> name
	var cars: Array = [] ## Fleet.Kept
	var too_many: Car = null ## the one they have been told about


var game: GameServer
var deeds := {} ## the number of a home -> Deed
var for_sale := {} ## the number of a home -> true
var shifts_at := 0
var _rng := RandomNumberGenerator.new()
var _held := {} ## home * 2 + door -> tick until which it is held open
var _ajar := {} ## and those that are open
var _owed := {} ## token -> what somebody gets back for homes that are no more


func _init(p_game: GameServer) -> void:
	game = p_game
	_rng.randomize()
	Homes.shut_all(game.plan)
	shifts_at = game.tick + _next()
	if game.ledger:
		game.ledger.each_home(_remember)
	_restock()


func _next() -> int:
	return int(_rng.randf_range(EVERY.x, EVERY.y) * 60.0 * GameServer.RATE)


# ------------------------------------------------------------ what is for sale

func _restock() -> void:
	var free: Array = []
	for h in game.plan.homes:
		if not for_sale.has(h.n) and not deeds.has(h.n):
			free.append(h.n)
	while for_sale.size() < STOCK and not free.is_empty():
		var k := _rng.randi() % free.size()
		for_sale[free[k]] = true
		free[k] = free[-1]
		free.pop_back()


## Some signs go, and as many others are put up. Not where somebody is just having a look.
func shift() -> void:
	var gone: Array = for_sale.keys()
	gone.shuffle()
	gone = gone.slice(0, ceili(gone.size() * MOVES_ON)).filter(func(n: int) -> bool: return game.nearest_player(_spot(n)) > 90.0)
	var was := for_sale.size()
	for n: int in gone:
		for_sale.erase(n)
	_restock()
	for n: int in gone: # the same ones do not come back at once, unless there are too few
		if for_sale.has(n) and for_sale.size() > was:
			for_sale.erase(n)
	shifts_at = game.tick + _next()
	tell_all()


func _spot(n: int) -> Vector3:
	return game.plan.homes[n].street


# ------------------------------------------------------------ whose they are

## A name for somebody that is still good tomorrow, if their copy of the game has one.
static func _key(p: ServerPlayer) -> String:
	return p.token if p.token != "" else "#%d" % p.body.eid


func is_to(p: ServerPlayer, n: int) -> int:
	var d: Deed = deeds.get(n)
	if d != null:
		return Homes.MINE if d.owner == p else Homes.GUEST if d.guests.has(_key(p)) else 0
	return Homes.FOR_SALE if for_sale.has(n) else 0


func known(p: ServerPlayer) -> Dictionary:
	var out := {}
	for n: int in for_sale:
		out[n] = Homes.FOR_SALE
	for n: int in deeds:
		var what := is_to(p, n)
		if what != 0:
			out[n] = what
	return out


func tell(p: ServerPlayer) -> void:
	var w := Protocol.writer(Protocol.S_HOMES)
	w.put_u16(for_sale.size())
	for n: int in for_sale:
		w.put_u16(n)
	var mine := p.homes.slice(0, 255)
	w.put_u8(mine.size())
	for d: Deed in mine:
		w.put_u16(d.home.n)
	var others := deeds.values().filter(func(d: Deed) -> bool: return d.owner != p and d.guests.has(_key(p))).slice(0, 255)
	w.put_u8(others.size())
	for d: Deed in others:
		w.put_u16(d.home.n)
		w.put_utf8_string(d.name)
	game.transport.send(p.peer, w.data_array, true)


func tell_all() -> void:
	for p: ServerPlayer in game.players.values():
		tell(p)


## Somebody has come who may have homes here.
func came(p: ServerPlayer) -> void:
	for d: Deed in deeds.values():
		if p.token != "" and d.token == p.token:
			d.owner = p
			d.name = p.name
			p.homes.append(d)
	if p.token != "" and _owed.has(p.token):
		p.cash += _owed[p.token]
		game.note(p, Protocol.NOTE_GOOD, "A home of yours had to go. You have its %s back." % Money.text(_owed[p.token]))
		_owed.erase(p.token)
	tell(p)
	for key: int in _ajar:
		game.transport.send(p.peer, _door_packet(key), true)


## And goes again. What is in their garages goes with them.
func leaves(p: ServerPlayer) -> void:
	for d: Deed in p.homes:
		_look_in(d)
		for k: Fleet.Kept in d.cars:
			var car := game.fleet.car_of(k)
			if car != null and car.riders == [null, null, null, null] and not car.st.dead:
				game.remove(car)
			else:
				game.fleet.look(k)


func left(p: ServerPlayer) -> void:
	for d: Deed in p.homes:
		d.owner = null
		if d.token == "": # nobody will ever come back for it
			deeds.erase(d.home.n)
	p.homes = []


## Nobody is here any more.
func clear() -> void:
	for key: int in _ajar.keys():
		Homes.open(game.plan, game.plan.homes[key >> 1], key & 1, false)
	_ajar.clear()
	_held.clear()


## Whether somebody may go in there now. Nobody gets away from the police that way, nor from
## those who hunt them.
func lets_in(p: ServerPlayer, n: int) -> bool:
	return is_to(p, n) != 0 and p.level() == 0 and not p.job is MostWanted


# ------------------------------------------------------------ twenty times a second

func step() -> void:
	_doors()
	if game.tick % 30 == 0:
		_guard()
	if game.tick % GameServer.RATE == 0:
		for d: Deed in deeds.values():
			if d.owner != null and not d.home.garage.is_empty() and game.nearest_player(d.home.at(d.home.garage_middle())) < 180.0:
				_look_in(d)
				_bring_back(d)
		if game.tick >= shifts_at:
			shift()


## Doors open by themselves for whoever may come in, and for everybody who wants out.
func _doors() -> void:
	for p: ServerPlayer in game.players.values():
		if not p.body.st.alive:
			continue
		var b := p.body
		for n in game.plan.homes_near(b.pos.x, b.pos.z):
			var h := game.plan.homes[n]
			if h.flat:
				continue
			var q := h.to(b.pos)
			var inside := h.holds(b.pos)
			if b.car == null and absf(q.y) < 1.6 and Vector2(q.x - h.door.x, q.z + h.hz).length() < OPENS and (inside or lets_in(p, n)):
				_held[n * 2 + Homes.DOOR] = game.tick + STAYS
			if inside and b.st.alive and p.level() > 0: # the police do come in after somebody
				var door := h.at(Vector3(h.door.x, 0.0, -h.hz))
				for o in game.police.officers:
					if o.pos.distance_squared_to(door) < OPENS * OPENS * 2.0:
						_held[n * 2 + Homes.DOOR] = game.tick + STAYS
			if h.garage.is_empty():
				continue
			var x := absf(q.x - h.roll.x)
			var z := h.garage[2] - q.z # metres before it
			var in_it := h.in_garage(b.pos)
			var off := absf(q.y - h.garage[4])
			if b.car == null:
				if off < 1.6 and x < h.roll.y + 0.8 and absf(z) < 3.0 and (in_it or lets_in(p, n)):
					_held[n * 2 + Homes.GARAGE] = game.tick + STAYS
			elif b.st.seat == 0 and off < 2.5 and x < h.roll.y + 1.0 and z < 9.5 and b.car.st.vel.length() < 11.0 and (in_it or is_to(p, n) in [Homes.MINE, Homes.GUEST] and lets_in(p, n)):
				_held[n * 2 + Homes.GARAGE] = game.tick + STAYS
	for key: int in _held.keys():
		var h := game.plan.homes[key >> 1]
		if not _ajar.has(key):
			_ajar[key] = true
			_swing(key, true)
		elif game.tick > _held[key] and not _blocked(h, key & 1):
			_held.erase(key)
			_ajar.erase(key)
			_swing(key, false)


func _swing(key: int, wide_open: bool) -> void:
	Homes.open(game.plan, game.plan.homes[key >> 1], key & 1, wide_open)
	game._tell_all(_door_packet(key), true)


func _door_packet(key: int) -> PackedByteArray:
	var w := Protocol.writer(Protocol.S_HOME_DOOR)
	w.put_u16(key)
	w.put_u8(int(_ajar.has(key)))
	return w.data_array


## Whether somebody or something is in a doorway.
func _blocked(h: Homes.Home, which: int) -> bool:
	var at := Vector2(h.door.x, -h.hz) if which == Homes.DOOR else Vector2(h.roll.x, h.garage[2])
	var half := h.door.y if which == Homes.DOOR else h.roll.y
	var here := h.at(Vector3(at.x, 0.0, at.y))
	for e: Ent in game.ents.values():
		if absf(e.pos.x - here.x) > 8.0 or absf(e.pos.z - here.z) > 8.0:
			continue
		var q := h.to(e.pos)
		if absf(q.y) > 2.5:
			continue
		var long := 0.5
		if e is Car:
			long = CarDB.HALF_LONG[(e as Car).st.model] + 0.1
		elif not e is Person or (e as Person).car != null:
			continue
		if absf(q.x - at.x) < half + 0.5 and absf(q.z - at.y) < long:
			return true
	return false


## Whoever is in somebody's home and has not been invited finds themselves outside.
func _guard() -> void:
	for p: ServerPlayer in game.players.values():
		if not p.body.st.alive or p.body.car != null:
			continue
		var h := game.plan.home_at(p.body.pos)
		if h == null or is_to(p, h.n) != 0 and not p.job is MostWanted:
			continue
		game.works.stop(p)
		_outside(p, h)
		var d: Deed = deeds.get(h.n)
		if p.job is MostWanted:
			game.note(p, Protocol.NOTE_BAD, "Nobody hides at home while everybody hunts them.")
		elif d != null:
			game.note(p, Protocol.NOTE_BAD, "This is %s's home. Only people they invite may come in." % d.name)
		else:
			game.note(p, Protocol.NOTE_PLAIN, "That home is not for sale any more.")


func _outside(p: ServerPlayer, h: Homes.Home) -> void:
	var yaw := h.sign_at.w if h.flat else h.yaw_of(0.0) # away from the door, whichever way the apartment looks
	game.put_down(p, h.street + Vector3(0, 0.05, 0), Vector3.ZERO, yaw, false)
	p.body.st.grounded = true


# ------------------------------------------------------------ the garage

func _slot(h: Homes.Home, car: Car) -> Vector3:
	var q := h.to(car.pos)
	return Vector3(snappedf(q.x, 0.05), snappedf(wrapf(car.yaw - h.yaw_of(0.0), -PI, PI), 0.01), snappedf(q.z, 0.05))


## Whatever stands in there now is kept, and where it stands.
func _look_in(d: Deed) -> void:
	var h := d.home
	if h.garage.is_empty() or d.owner == null:
		return
	for car in game.cars_around(h.at(h.garage_middle())):
		if car.st.dead or car.mode != Car.LOOSE or CarDB.is_craft(car.st.model) or not h.in_garage(car.pos) or car.riders != [null, null, null, null]:
			continue
		if car.wanted or car.yard >= 0 or game.runs.holds(car):
			continue
		var k: Fleet.Kept = car.kept
		if Secret.bars(d.owner, car.st.model) != "":
			if d.too_many != car:
				d.too_many = car
				game.note(d.owner, Protocol.NOTE_BAD, "The %s will not stay: %s." % [CarDB.NAMES[car.st.model], Secret.bars(d.owner, car.st.model)])
			continue
		if k == null and d.cars.size() >= ROOM:
			if d.too_many != car:
				d.too_many = car
				game.note(d.owner, Protocol.NOTE_BAD, "You keep %d cars here already. The %s will not stay unless you give one up." % [ROOM, CarDB.NAMES[car.st.model]])
			continue
		if k == null:
			k = Fleet.Kept.new()
			k.model = car.st.model
			d.cars.append(k)
			car.kept = k
			car.touched = true
			game.note(d.owner, Protocol.NOTE_GOOD, "The %s is safe in your garage at home." % CarDB.NAMES[k.model])
		elif not d.cars.has(k):
			if not _mine(d.owner, k): # it is somebody else's
				continue
			_forget(d.owner, k)
			d.cars.append(k)
		k.paint = car.paint
		k.tint = car.tint
		k.fuel = car.st.fuel
		k.state = Fleet.OUT
		k.eid = car.eid
		var slot := _slot(h, car)
		if k.slot.distance_to(slot) > 0.06: # and not every time it settles on its springs
			k.slot = slot


func _mine(p: ServerPlayer, k: Fleet.Kept) -> bool:
	return p.fleet.has(k) or p.homes.any(func(d: Deed) -> bool: return d.cars.has(k))


## Out of wherever it was kept.
func _forget(p: ServerPlayer, k: Fleet.Kept) -> void:
	p.fleet.erase(k)
	for d: Deed in p.homes:
		d.cars.erase(k)


## It is kept in a public garage from now on.
func moves_out(p: ServerPlayer, k: Fleet.Kept) -> void:
	for d: Deed in p.homes:
		d.cars.erase(k)


func owns_car(p: ServerPlayer, k: Fleet.Kept) -> bool:
	return p.homes.any(func(d: Deed) -> bool: return d.cars.has(k))


## And what is not there but should be comes back, as soon as there is room for it and nobody is in
## there who would see it happen.
func _bring_back(d: Deed) -> void:
	var h := d.home
	for p: ServerPlayer in game.players.values():
		if h.in_garage(p.body.pos, 0.5):
			return
	if _ajar.has(h.n * 2 + Homes.GARAGE):
		return
	for k: Fleet.Kept in d.cars:
		if game.fleet.look(k) != Fleet.IN:
			continue
		for at: Vector3 in _places_for(h, k):
			if not _free(h, at, k.model):
				continue
			var car := game.put_car(k.model, k.paint, h.at(Vector3(at.x, h.garage[4], at.z)), wrapf(h.yaw_of(0.0) + at.y, -PI, PI))
			car.tint = k.tint
			car.kept = k
			car.gassed = true
			car.st.fuel = maxf(k.fuel, Fuel.LEAST)
			car.touched = true
			car.left_at = game.tick
			k.state = Fleet.OUT
			k.eid = car.eid
			break


## Where it stood, and where else it might.
func _places_for(h: Homes.Home, k: Fleet.Kept) -> Array[Vector3]:
	var out: Array[Vector3] = []
	if k.slot != Vector3.ZERO:
		out.append(k.slot)
	var mid := (h.garage[0] + h.garage[1]) * 0.5
	var aside := (h.garage[1] - h.garage[0]) * 0.5 - CarDB.HALF_WIDE[k.model] - 0.35
	var z := h.garage[3] - CarDB.HALF_LONG[k.model] - 0.3
	while z - CarDB.HALF_LONG[k.model] > h.garage[2]: # with its nose to the door, at the back first
		for s: float in [-1.0, 1.0] if aside > CarDB.HALF_WIDE[k.model] * 0.9 else [0.0]:
			out.append(Vector3(mid + s * aside * absf(s), 0.0, z))
		z -= CarDB.HALF_LONG[k.model] * 2.0 + 0.4
	return out


func _free(h: Homes.Home, at: Vector3, model: int) -> bool:
	if absf(at.z - (h.garage[2] + h.garage[3]) * 0.5) + CarDB.HALF_LONG[model] * absf(cos(at.y)) > (h.garage[3] - h.garage[2]) * 0.5 + 0.1:
		return false
	for car in game.cars_around(h.at(h.garage_middle())):
		var q := h.to(car.pos)
		if h.in_garage(car.pos, 2.0) and absf(q.x - at.x) < CarDB.HALF_WIDE[car.st.model] + CarDB.HALF_WIDE[model] + 0.1 and absf(q.z - at.z) < CarDB.HALF_LONG[car.st.model] + CarDB.HALF_LONG[model] + 0.1:
			return false
	return true


# ------------------------------------------------------------ what one can do there

## The key was pressed. True if that was meant for a home.
func press(p: ServerPlayer) -> bool:
	p.at_home = null
	var b := p.body
	if b.car != null or not b.st.alive or b.st.down > 0.0 or b.st.busy > 0.0:
		return false
	var w := Homes.at_hand(game.plan, b.pos, known(p))
	if w == null or not Homes.counts(w, game.hauls.of(p) != null, p.job != null):
		return false
	match w.what:
		Homes.AT_BED:
			if b.st.health >= ActorState.MAX_HEALTH:
				return false
			_rest(p, w)
			return true
		Homes.AT_STREET, Homes.AT_LIFT:
			if w.is_ == Homes.GUEST:
				_travel(p, w)
				return true
	p.home_page = MAIN
	_show(p, w)
	return true


func _rest(p: ServerPlayer, w: Homes.Where) -> void:
	if game.tick - p.last_hurt < CALM * GameServer.RATE or p.level() > 0:
		game.note(p, Protocol.NOTE_BAD, "Nobody gets any rest while somebody is after them.")
		return
	game.works.begin(p, "Resting", REST, w.at, w.reach + 0.5, func(who: ServerPlayer) -> void:
		who.body.st.health = ActorState.MAX_HEALTH
		game.note(who, Protocol.NOTE_GOOD, "You feel like new."))


## Up to an apartment or down from there.
func _travel(p: ServerPlayer, w: Homes.Where) -> void:
	var h := w.home
	if w.what == Homes.AT_LIFT:
		_outside(p, h)
		return
	if not lets_in(p, h.n):
		game.note(p, Protocol.NOTE_BAD, "Not while somebody is after you.")
		return
	game.put_down(p, h.at(h.lift) + Vector3(0, 0.03, 0), Vector3.ZERO, h.yaw_of(0.0), false)
	p.body.st.grounded = true


func _show(p: ServerPlayer, w: Homes.Where) -> void:
	p.at_home = w
	var out := Protocol.writer(Protocol.S_MENU)
	menu(p, w).write(out)
	game.transport.send(p.peer, out.data_array, true)


func show_again(p: ServerPlayer) -> void:
	var w := Homes.at_hand(game.plan, p.body.pos, known(p))
	if w != null:
		_show(p, w)


func menu(p: ServerPlayer, w: Homes.Where) -> DeskMenu:
	var m := DeskMenu.new()
	var h := w.home
	m.title = h.name
	if h.flat and p.home_page == MAIN and w.what != Homes.AT_SIGN:
		m.row(GO, "Take the elevator down" if w.what == Homes.AT_LIFT else "Take the elevator up" if w.is_ == Homes.MINE else "Have a look at it")
	if w.is_ == Homes.FOR_SALE:
		m.note = "For sale: %s. Once it is yours you can rest here to heal%s, and only you and those you invite can come in." % [Homes.about(h), "" if h.garage.is_empty() else ", cars you leave in the garage are kept"]
		if not h.flat and w.what == Homes.AT_SIGN:
			m.note += " The door is open if you want to look around first."
		m.row(BUY, "Buy it", Money.text(h.price), p.cash >= h.price)
		return m
	var d: Deed = deeds[h.n]
	match p.home_page:
		GUESTS:
			m.note = "Who may come in, whenever they like, also while you are away."
			p.listed = []
			for q: ServerPlayer in game.players.values():
				if q != p:
					var may := d.guests.has(_key(q))
					m.row((NO_MORE if may else INVITE) + p.listed.size(), q.name, "may come in" if may else "invite")
					p.listed.append([_key(q), q.name])
			for key: String in d.guests:
				if not p.listed.any(func(l: Array) -> bool: return l[0] == key):
					m.row(NO_MORE + p.listed.size(), d.guests[key], "may come in")
					p.listed.append([key, d.guests[key]])
			if p.listed.is_empty():
				m.note = "Nobody else is on the island right now."
			m.row(MAIN, "Back")
		GARAGE:
			m.note = "Cars you leave in the garage are kept there. If you lose one somewhere, it comes back."
			for k in d.cars.size():
				var it: Fleet.Kept = d.cars[k]
				var called: String = CarDB.NAMES[it.model]
				if game.fleet.look(it) == Fleet.WRECK:
					m.row(PAY_FOR + k, "Repair the %s" % called, Money.text(Fleet.repair(it.model)), p.cash >= Fleet.repair(it.model))
				else:
					m.row(LET_GO + k, "Give up the %s for good" % called, "in the garage" if _stands_in(d, it) else "somewhere else")
			m.row(MAIN, "Back")
		SELL:
			m.note = "You get %s for it.%s" % [Money.text(_worth(d)), "" if d.cars.is_empty() else " The cars you keep here go with it. Put them away at a public garage first if you want to have them."]
			m.row(MAIN, "No, keep it")
			m.row(SURE, "Yes, sell it", Money.text(_worth(d)))
		_:
			m.note = "Your home: %s." % Homes.about(h)
			m.row(GUESTS, "Who may come in", "" if d.guests.is_empty() else str(d.guests.size()))
			if not h.garage.is_empty() and not d.cars.is_empty():
				m.row(GARAGE, "The cars in the garage", str(d.cars.size()))
			m.row(SELL, "Sell it", Money.text(_worth(d)))
	return m


func _stands_in(d: Deed, k: Fleet.Kept) -> bool:
	var car := game.fleet.car_of(k)
	return car == null or d.home.in_garage(car.pos)


static func _worth(d: Deed) -> int:
	return roundi(d.paid * BACK / 100.0) * 100


## True if the list is to be shown again.
func pick(p: ServerPlayer, code: int) -> bool:
	var was: Homes.Where = p.at_home
	p.at_home = null
	var w := Homes.at_hand(game.plan, p.body.pos, known(p)) if p.body.st.alive and p.body.car == null else null
	if was == null or w == null or w.home != was.home or w.is_ != was.is_:
		return false
	var h := w.home
	if code == GO and h.flat:
		_travel(p, w)
		return false
	if w.is_ == Homes.FOR_SALE:
		if code == BUY:
			return _buy(p, h)
		return true
	if w.is_ != Homes.MINE:
		return false
	var d: Deed = deeds[h.n]
	p.at_home = w
	match code:
		MAIN, GUESTS, SELL, GARAGE:
			p.home_page = code
		SURE:
			if p.home_page == SELL:
				_sell(p, d)
				return false
	var n := code % 100
	match code / 100 * 100:
		INVITE, NO_MORE:
			if p.home_page == GUESTS and n < p.listed.size():
				_invite(p, d, p.listed[n][0], p.listed[n][1], code < NO_MORE)
		PAY_FOR, LET_GO:
			if p.home_page == GARAGE and n < d.cars.size():
				_car(p, d, d.cars[n], code < LET_GO)
	return true


func _buy(p: ServerPlayer, h: Homes.Home) -> bool:
	if p.cash < h.price:
		game.note(p, Protocol.NOTE_BAD, "That is %s more than you have." % Money.text(h.price - p.cash))
		return true
	p.cash -= h.price
	var d := Deed.new()
	d.home = h
	d.owner = p
	d.token = p.token
	d.name = p.name
	d.paid = h.price
	deeds[h.n] = d
	p.homes.append(d)
	for_sale.erase(h.n)
	tell_all()
	game.jobs.result(p, Protocol.NOTE_GOOD, "Welcome home", h.name)
	game.note(p, Protocol.NOTE_PLAIN, "Your home is on the map now. Its %s is where you invite others." % ("front door" if not h.flat else "entrance"))
	return false


func _sell(p: ServerPlayer, d: Deed) -> void:
	p.cash += _worth(d)
	for k: Fleet.Kept in d.cars:
		var car := game.fleet.car_of(k)
		if car != null:
			car.kept = null
	p.homes.erase(d)
	deeds.erase(d.home.n)
	for_sale[d.home.n] = true
	tell_all()
	game.note(p, Protocol.NOTE_GOOD, "Sold for %s." % Money.text(_worth(d)))


func _invite(p: ServerPlayer, d: Deed, key: String, called: String, may: bool) -> void:
	if may:
		d.guests[key] = called
	else:
		d.guests.erase(key)
	for q: ServerPlayer in game.players.values():
		if _key(q) == key:
			tell(q)
			if may:
				game.note(q, Protocol.NOTE_GOOD, "%s has invited you to their home: %s. It is on your map." % [p.name, d.home.name])
			else:
				game.note(q, Protocol.NOTE_PLAIN, "You are not invited to %s's home any more." % p.name)


func _car(p: ServerPlayer, d: Deed, k: Fleet.Kept, repair: bool) -> void:
	var car := game.fleet.car_of(k)
	if repair:
		if game.fleet.look(k) != Fleet.WRECK or not game.fleet._pays(p, Fleet.repair(k.model)):
			return
		if car != null:
			car.kept = null
		k.state = Fleet.IN
		k.eid = 0
		game.note(p, Protocol.NOTE_GOOD, "The %s is as good as new. It will be back in the garage." % CarDB.NAMES[k.model])
		return
	if car != null:
		car.kept = null
	d.cars.erase(k)
	game.note(p, Protocol.NOTE_PLAIN, "The %s is not yours any more." % CarDB.NAMES[k.model])


# ------------------------------------------------------------ kept between visits

static func to_row(p: ServerPlayer) -> Array:
	return p.homes.map(func(d: Deed) -> Dictionary:
		return {"at": [roundi(d.home.x), roundi(d.home.z), d.home.level], "paid": d.paid, "guests": d.guests.duplicate(),
				"cars": d.cars.map(func(k: Fleet.Kept) -> Array: return Fleet.row_of(k) + [[k.slot.x, k.slot.y, k.slot.z]])})


## Out of the file, before anybody is here.
func _remember(token: String, called: String, row: Variant) -> void:
	if not row is Dictionary or not row.get("at") is Array or row.at.size() != 3:
		return
	var paid := clampi(int(row.get("paid", 0)), 0, 10000000)
	var home: Homes.Home = null
	for h in game.plan.homes:
		if absf(h.x - int(row.at[0])) < 2.0 and absf(h.z - int(row.at[1])) < 2.0 and h.level == int(row.at[2]) and not deeds.has(h.n):
			home = h
	if home == null: # the island has changed, and there is no such home any more
		_owed[token] = _owed.get(token, 0) + paid
		return
	var d := Deed.new()
	d.home = home
	d.token = token
	d.name = called
	d.paid = paid
	var guests: Variant = row.get("guests")
	if guests is Dictionary:
		for key: Variant in guests:
			if str(key).length() == 64:
				d.guests[str(key)] = str(guests[key]).left(20)
	var cars: Variant = row.get("cars")
	if cars is Array:
		for c: Variant in cars:
			if not c is Array or c.size() != 6 or d.cars.size() >= 8:
				continue
			var k := Fleet.of_row(c.slice(0, 5))
			if k != null and not CarDB.is_craft(k.model):
				if c[5] is Array and c[5].size() == 3:
					k.slot = Vector3(float(c[5][0]), float(c[5][1]), float(c[5][2]))
				d.cars.append(k)
	deeds[home.n] = d
