class_name Custody
extends RefCounted
## The police stations: who sits in their cells, what stands in their yards, what the
## officer at the counter can do for one, and whether they have power.

const HELD := 10 * 60 * 60 ## ticks that things stay in the yard
const DARK := 5 * 60 * 60 ## and that it takes them to get the power back
const CUTS := 6.0 ## seconds at the box with the switches
const CLEARS: Array[int] = [0, 100, 300] ## what it costs to have one's stars forgotten
const CAR_BACK := 250
const SHARE := 0.25 ## of what cargo is worth, to get it back

enum { CLEAR = 1, BADGE = 2, CARGO = 10, CAR = 20 } ## what is picked at the counter

var game: GameServer
var rooms: PackedInt32Array ## of the stations, which are numbered in this order
var dark := {} ## station -> tick until which it has no power


func _init(p_game: GameServer) -> void:
	game = p_game
	rooms = game.plan.rooms_of(Rooms.POLICE)


func clear() -> void:
	dark.clear()


## Twenty times a second.
func step() -> void:
	for s: int in dark.keys():
		if game.tick > dark[s]:
			dark.erase(s)
			game._tell_all(dark_packet(), true)


func door(s: int) -> Vector3:
	return game.plan.room_door(rooms[s])[0]


## The nearest station, or the nearest that has power; -1 if none does.
func nearest(at: Vector3, lit := false) -> int:
	var best := -1
	var least := INF
	for s in rooms.size():
		var d := door(s).distance_squared_to(at)
		if d < least and not (lit and dark.has(s)):
			least = d
			best = s
	return best


# ------------------------------------------------------------ cameras, and the power for them

## Something is done to a station. Its cameras see that, unless they have no power.
func seen(p: ServerPlayer, s: int, how_bad: float, most: int) -> void:
	if dark.has(s):
		game.police.report(p, how_bad, p.body.pos, 40.0, most)
	else:
		game.police.charge(p, how_bad, most)


func cut(p: ServerPlayer, s: Desks.Spot) -> void:
	var n := rooms.find(s.room)
	if dark.has(n):
		game.note(p, Protocol.NOTE_PLAIN, "The power is off already.")
		return
	game.works.begin(p, "Switching off the power", CUTS, s.at, s.reach + 0.8, func(who: ServerPlayer) -> void:
		dark[n] = game.tick + DARK
		game.crowd.lights_out(s.room)
		game._tell_all(dark_packet(), true)
		game.note(who, Protocol.NOTE_GOOD, "The power is off for five minutes. Their cameras see nothing, their cars take longer, and the officer comes out to look at the box.")
		game.police.report(who, 12.0, who.body.pos, 40.0, 1))


func dark_packet() -> PackedByteArray:
	var w := Protocol.writer(Protocol.S_DARK)
	var mask := 0
	for s: int in dark:
		mask |= 1 << s
	w.put_u16(mask)
	return w.data_array


## How long it takes until a car is with somebody who is wanted, in seconds.
func response(at: Vector3) -> float:
	var s := nearest(at)
	if s < 0:
		return 3.0
	if not dark.has(s):
		return clampf(door(s).distance_to(at) / 55.0, 2.0, 20.0)
	s = nearest(at, true)
	return clampf(door(s).distance_to(at) / 35.0, 15.0, 45.0) if s >= 0 else 45.0


# ------------------------------------------------------------ an arrest

## Into a cell of the nearest station, and what they had with them into its yard.
func book(p: ServerPlayer, stars: int) -> void:
	var s := nearest(p.body.pos)
	var cargo := p.cargo if p.cargo != null else game.runs.from_trunk(p)
	p.cargo = null
	game.fares.lose(p)
	if cargo != null:
		game.hauls.end(p.haul, "The police have %s and the cargo." % p.name, p)
	game.hauls.leave(p)
	game.send_job(p)
	game.works.stop(p)
	game._leave_car(p.body)
	if s < 0:
		game._spawn(p, game.plan.stations)
		return
	if cargo != null:
		_shelve(cargo, s, p)
	_tow(p, s)
	Jail.lock_up(game, p, s, stars)


func _shelve(c: Crate, s: int, p: ServerPlayer) -> void:
	var plan := game.plan
	var on := plan.room_plan(rooms[s]).shelf
	var n := 0
	for other in game.runs.crates:
		n += int(other.yard == s)
	var into := -1.0 if on.x > 0.0 else 1.0 # away from the house
	c = c.again()
	c.pos = plan.in_room(rooms[s], Vector3(on.x - into * (n % 3) * 0.9, 0.0, on.y - n / 3 * 0.9))
	c.yaw = plan.room_yaw(rooms[s])
	c.yard = s
	c.lost_by = p
	c.until = game.tick + HELD
	game.runs.crates.append(c)
	game.add(c)
	game.send_drops()


## The car they came in, if it still stands about there.
func _tow(p: ServerPlayer, s: int) -> void:
	var car := p.drove
	p.drove = null
	if car == null or car.gone or car.st.dead or car.mode != Car.LOOSE or CarDB.is_craft(car.st.model) or car.riders != [null, null, null, null] or car.yard >= 0 or car.wanted or car.pos.distance_to(p.body.pos) > 80.0:
		return
	var bays := game.plan.room_plan(rooms[s]).bays
	var there: Array[Car] = [null, null]
	for c in game.loose:
		if c.yard == s and not c.gone:
			there[c.bay] = c
	var bay := 0 if there[0] == null else 1
	if there[bay] != null: # the older of the two goes
		bay = 0 if there[0].yard_until < there[1].yard_until else 1
		game.remove(there[bay])
	var at := game.plan.in_room(rooms[s], Vector3(bays[bay].x, 0.0, bays[bay].y))
	CarMotor.put(car.st, game.plan, at, game.plan.room_yaw(rooms[s]))
	car.st.vel = Vector3.ZERO
	car.st.steer = 0.0
	car.pos = CarMotor.foot(car.st)
	car.yaw = car.st.yaw
	car.health = maxf(car.health, 40.0)
	car.yard = s
	car.bay = bay
	car.yard_until = game.tick + HELD
	car.lost_by = p
	car.left_at = game.tick
	car.touched = true
	if car.kept != null:
		(car.kept as Fleet.Kept).state = Fleet.YARD
	game._stir(car)


## Somebody gets into a car that stands in a yard, or takes cargo from there, and has not
## paid for it.
func steals(p: ServerPlayer, s: int) -> void:
	seen(p, s, 36.0, 2)


func takes_car(p: ServerPlayer, car: Car) -> void:
	if car.yard < 0:
		return
	if not car.paid:
		steals(p, car.yard)
	car.yard = -1
	car.paid = false
	if car.kept != null:
		(car.kept as Fleet.Kept).state = Fleet.OUT


# ------------------------------------------------------------ at the counter

func menu(p: ServerPlayer, s: Desks.Spot) -> DeskMenu:
	var m := DeskMenu.new()
	m.title = Stores.NAMES[Rooms.POLICE] + (", " + s.name if s.name != "" else "")
	var stars := p.level()
	if stars >= CLEARS.size():
		m.note = "With %d stars nobody here can do anything for you." % stars
	elif stars > 0:
		m.row(CLEAR, "Pay the fine for your star" if stars == 1 else "Pay the fine for your two stars", Money.text(CLEARS[stars]), p.cash >= CLEARS[stars])
	var n := rooms.find(s.room)
	var k := 0
	for c in game.runs.crates:
		if c.yard == n and c.lost_by == p and k < 5:
			m.row(CARGO + k, "Get your cargo back", Money.text(price_of(c)), p.cash >= price_of(c))
			k += 1
	for car in _cars_of(p, n):
		m.row(CAR + car.bay, "Get the %s back" % CarDB.NAMES[car.st.model], Money.text(CAR_BACK), p.cash >= CAR_BACK)
	if m.rows.is_empty() and m.note == "":
		m.note = "There is nothing against you, and nothing of yours in the yard."
	elif m.note == "" and stars == 0:
		m.note = "What they took from you is in the yard for ten minutes."
	if p.job is Duty:
		m.row(BADGE, "Give back the badge")
	elif stars == 0 and p.job == null and game.with_police:
		m.row(BADGE, "Work as police")
	return m


static func price_of(c: Crate) -> int:
	return maxi(roundi(c.pay * SHARE / 5.0) * 5, 25)


func _cars_of(p: ServerPlayer, s: int) -> Array[Car]:
	var out: Array[Car] = []
	for c in game.loose:
		if c.yard == s and not c.gone and not c.paid and c.lost_by == p:
			out.append(c)
	return out


func pick(p: ServerPlayer, s: Desks.Spot, code: int) -> bool:
	var n := rooms.find(s.room)
	if code == BADGE:
		if p.job is Duty:
			p.job.quit(p)
		else:
			game.jobs.start(p, game.jobs.by_key("duty"), true)
		return false
	if code == CLEAR:
		var stars := p.level()
		if stars > 0 and stars < CLEARS.size() and p.cash >= CLEARS[stars]:
			p.cash -= CLEARS[stars]
			p.heat = 0.0
			game.note(p, Protocol.NOTE_GOOD, "Paid: %s. Nobody is looking for you any more." % Money.text(CLEARS[stars]))
	elif code >= CAR:
		for car in _cars_of(p, n):
			if car.bay == code - CAR and p.cash >= CAR_BACK:
				p.cash -= CAR_BACK
				car.paid = true
				_open_gate(n)
				game.note(p, Protocol.NOTE_GOOD, "The gate is open. The %s stands in the yard." % CarDB.NAMES[car.st.model])
				break
	elif code >= CARGO:
		var k := CARGO
		for c in game.runs.crates.duplicate():
			if c.yard == n and c.lost_by == p:
				if k == code and p.cash >= price_of(c) and p.cargo == null and game.hauls.of(p) == null:
					p.cash -= price_of(c)
					c.yard = -1
					game.runs.hand(p, c)
					return false
				k += 1
	return true


func _open_gate(s: int) -> void:
	for n in range(game.plan.room_panes[rooms[s]], game.plan.room_panes[rooms[s] + 1]):
		if game.plan.pane_kind(n) == Rooms.GATE:
			game.open_pane(n)
