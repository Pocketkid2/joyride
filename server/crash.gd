class_name Crash
extends RefCounted
## What a crash does to the people in the cars.
##
## How badly they are hurt goes by how much the speed of their car changes at one blow,
## and from where: whoever is pressed into the seat stands more than whoever hangs in the
## belt, and from the side it is worst. Those who die stay where they sit. If a car is
## stopped hard enough, whoever sits in front goes on without it, through the windshield.
##
## People in traffic are only bits in their car until they get out, see Car.folk. That
## keeps hundreds of cars cheap.

const STARTS := 6.5 ## m/s lost or gained at once, from which on it hurts
const KILLS := 19.0 ## and so much more than that kills
const PLAYERS := 28.5 ## for a player and whoever they take along it is this much, and what is less than that hurts them far less
const LOOSE := 14.0 ## m/s straight ahead at which whoever wears no belt flies out, and those who do
const BELTED := 28.0
const UNBELTED := 0.4 ## share of the people in traffic who wear none
const HELD_PLAYER := 24.0
const GLASS := 20.0 ## what the way through the windshield does on top
const GLASS_PLAYER := 8.0
const GOES_ON := 0.6 ## how much of their speed that leaves them
const DAZED := 45 ## ticks before anybody thinks of getting out
const REACTS := 20 ## and before whoever drives steps on the brakes
const BRAKES := 60 ## how hard, of 127
const ALOFT := 3.0 ## metres above the ground from which on a plane or helicopter without a pilot goes astray
const STALLS := 6.0 ## seconds that the engine of such a helicopter goes on
const QUICK := 15.0 ## m/s, and a plane lower down if it is as fast as that

var game: GameServer
var shaken: Array[Car] = [] ## no longer traffic, but somebody still sits in them
var flung: Array[Person] = [] ## the dead who have not come to rest yet
var _pedals := InputCmd.new()
var _nothing := InputCmd.new()
var _dead_now := 0
var _rng := RandomNumberGenerator.new()


func _init(p_game: GameServer) -> void:
	game = p_game
	_rng.randomize()


## Out of 100, for somebody in a car whose speed changes by `hard` at once. `ahead` is how
## much of that throws them forward; below 0 it presses them into the seat.
static func harm_of(hard: float, ahead: float, plays := false) -> float:
	if hard <= STARTS:
		return 0.0
	var how := (pow((hard - STARTS) / PLAYERS, 2.0) if plays else pow((hard - STARTS) / KILLS, 1.5)) * 100.0
	if ahead < hard * -0.6:
		return how * 0.9
	return how * (1.3 if absf(ahead) < hard * 0.5 else 1.0)


## A car had the speed `was` until something stopped it, or hit it. `by` is who is to blame.
func jolt(car: Car, was: Vector3, by: ServerPlayer = null) -> void:
	var on := was - car.st.vel # how the people in it go on, seen from the car
	var hard := on.length()
	if hard <= STARTS or car.st.dead:
		return
	var ahead := on.dot(-Basis(car.st.rot).z)
	var much := harm_of(hard, ahead)
	var much_plays := harm_of(hard, ahead, true)
	_dead_now = 0
	for seat in 4:
		var who := car.riders[seat]
		var bit := 1 << seat
		if who == null and car.folks() >> seat & 17 == 0:
			continue
		if who != null and (not who.st.alive or who.owner != null and game.tick < who.owner.protect_until):
			continue
		var luck := fposmod(car.eid * 0.618 + seat * 0.382, 1.0)
		var holds := HELD_PLAYER if who != null else (LOOSE if fposmod(luck * 7.3, 1.0) < UNBELTED else BELTED) + 5.0 * luck
		var gets := much_plays if who != null else much * (1.15 - 0.3 * luck)
		if CarDB.is_craft(car.st.model):
			holds = CraftDB.HOLDS[car.st.model - CraftDB.FIRST] if car.st.model < AirDB.FIRST else AirDB.HOLDS
		if (seat < 2 or CarDB.is_craft(car.st.model)) and ahead > holds and ahead > hard * 0.8:
			_throw(car, seat, on, gets, by)
		elif who != null:
			game.hurt(who, gets, by, car.pos + on)
		elif car.folk & bit:
			car.harm[seat] += gets
			if car.harm[seat] >= 100.0:
				car.folk &= ~bit
				car.slain |= bit
				_killed(by, car)
	if car.mode == Car.POLICE and car.folk == 0 and car.officer == null:
		game.police.lose(car)


## One of the people in a car has died of what somebody did to it. A car full of them
## counts little more than one.
func _killed(by: ServerPlayer, car: Car) -> void:
	_dead_now += 1
	if by != null:
		var officer := car.st.model == CarDB.POLICE
		game.police.report(by, (18.0 if officer else 12.0) if _dead_now == 1 else 3.0, car.pos, 100.0 if officer else 50.0, 4 if officer else 3)


## Out through the windshield, with most of the speed the car has lost.
func _throw(car: Car, seat: int, on: Vector3, gets: float, by: ServerPlayer) -> void:
	var m := car.st.model
	var boat := CarDB.is_craft(m)
	var at := CarMotor.chest(car.st, seat) + Vector3(0, 0.3, 0) if boat else car.st.pos + Basis(car.st.rot) * Vector3(CarShape.seat_at(m, seat).x, 1.0, CarShape.cab_of(m).x)
	at.y = maxf(car.pos.y + 1.25, game.plan.ground(at.x, at.z, car.pos.y + 1.0).x) # over the hood
	var free := game.plan.push_out(at.x, at.z, FootMotor.RADIUS, at.y + FootMotor.STEP, at.y + FootMotor.HEIGHT)
	at = Vector3(free.x, at.y, free.y)
	var who := car.riders[seat]
	var plays := who != null
	if plays:
		game._leave_car(who)
	else:
		who = _somebody(car, seat, at)
	var st := who.st
	st.pos = at
	st.vel = car.st.vel + on * GOES_ON + Vector3(0, 1.5 + minf(on.length(), 30.0) * 0.06, 0)
	st.yaw = car.yaw
	st.busy = 0.0
	st.reload_left = 0.0
	st.wind = 0.0
	who.pos = at
	who.yaw = car.yaw
	who.run_over = game.tick # not by the car they come from
	who.shove(game.tick, st.vel, Person.THROWN)
	CarMotor.fall_over(st)
	if not boat:
		car.glass |= 1 << CarGlass.WINDSHIELD
	var lived := st.alive
	_show(who)
	if lived:
		game.hurt(who, gets + (0.0 if boat else GLASS_PLAYER if plays else GLASS), by if plays else null, car.pos)
	if st.alive:
		game._tell_fall(who)
		return
	if lived and not plays:
		_killed(by, car)
	elif not lived:
		game._tell_fall(who)
	_fling(who)


## Whoever sits there in traffic, or is an officer, becomes somebody of their own.
func _somebody(car: Car, seat: int, at: Vector3) -> Person:
	var bit := 1 << seat
	var lives := car.folk & bit != 0
	var who: Person
	if car.st.model == CarDB.POLICE:
		who = game.police.officer_of(car, at, lives)
	else:
		who = game.crowd.spawn(at, car.look_of(seat), car, seat)
	who.out_until = game.tick
	who.st.health = maxi(ActorState.MAX_HEALTH - int(car.harm[seat]), 1)
	if not lives:
		who.st.alive = false
		who.st.health = 0
		who.dead_since = game.tick
	elif who.role == Person.WALKER:
		game.crowd.make_off(who)
	car.folk &= ~bit
	car.slain &= ~bit
	car.harm[seat] = 0.0
	return who


## They are there from this moment on: nobody is to see them only half a second later.
func _show(who: Person) -> void:
	who.describe()
	who.refresh(game.tick, game._scratch)
	for p: ServerPlayer in game.players.values():
		if p.body != who and not p.knows.has(who.eid) and p.body.pos.distance_squared_to(who.pos) < NetConfig.SEE_PEOPLE * NetConfig.SEE_PEOPLE:
			game._look_around(p)


func _fling(who: Person) -> void:
	if not flung.has(who):
		flung.append(who)


## Somebody dead is pulled out of the seat that is wanted.
func haul_out(car: Car, seat: int) -> void:
	var side := 1.0 if seat % 2 == 1 else -1.0
	var who := _somebody(car, seat, game.beside(car, side, 0.85 if seat >= 2 else 0.0))
	_drop(who, (who.pos - car.pos).slide(Vector3.UP).normalized() * 1.5)


func _drop(who: Person, vel: Vector3) -> void:
	who.st.vel = vel
	who.shove(game.tick, vel, 0.8)
	_show(who)
	if who.st.alive:
		game.hurt(who, 500.0, null, who.pos)
	else:
		game._tell_fall(who)
	_fling(who)


## The car has blown up with them in it.
func burst(car: Car, by: ServerPlayer) -> void:
	_dead_now = 0
	for seat in 4:
		if car.folks() >> seat & 17 == 0:
			continue
		if car.folk >> seat & 1:
			_killed(by if car.st.model != CarDB.POLICE else null, car) # a patrol car counts as such
		var who := _somebody(car, seat, game.beside(car, 1.0 if seat % 2 == 1 else -1.0, 0.85 if seat >= 2 else 0.0))
		_drop(who, Vector3(_rng.randf_range(-3, 3), 6.0, _rng.randf_range(-3, 3)))


## It goes down. Whoever is alive gets out and swims.
func sink(car: Car) -> void:
	car.slain = 0
	for seat in 4:
		if car.folk >> seat & 1:
			var at := game.beside(car, 1.0 if seat % 2 == 1 else -1.0, 0.85 if seat >= 2 else 0.0)
			at.y = maxf(at.y, Island.WATER_Y - FootMotor.FLOAT)
			var who := _somebody(car, seat, at)
			who.st.swims = true
			_show(who)


## Something has knocked a car out of the traffic. Those in it stay there for now.
func knock_loose(car: Car) -> void:
	if car.mode != Car.LANE:
		return
	game.traffic.let_go(car)
	game._let_loose(car)
	car.struck = game.tick
	shaken.append(car)


## What whoever is left at the wheel does: once they have come to, they brake.
func pedals(car: Car) -> InputCmd:
	_pedals.move_x = 0
	_pedals.move_y = 0
	_pedals.lean = 0
	_pedals.roll = 0
	_pedals.buttons = 0
	if car.cmd != null and car.riders[0] != null and car.riders[0].owner == null and car.riders[0].st.alive: # somebody of a mission, see Mission.steer
		return car.cmd
	if AirDB.is_air(car.st.model):
		if car.riders[0] != null and car.riders[0].st.alive: # only their messages do not come
			car.astray = 0
			_pedals.buttons = InputCmd.NOBODY if car.st.grounded else 0
		elif car.st.dead or not _strays(car):
			_pedals.buttons = InputCmd.NOBODY
		return _pedals
	if car.folk & 1 and game.tick - car.struck > REACTS:
		var along := car.st.vel.dot(car.st.forward())
		if absf(along) > 0.7:
			_pedals.move_y = -BRAKES if along > 0.0 else BRAKES
	return _pedals


## A plane or helicopter up there with nobody to fly it leans over to one side, further and
## further, and puts its nose down, until it meets something: see GameServer._after_car.
## False if it is as good as down, and only has to stop.
func _strays(car: Car) -> bool:
	var c := car.st
	if car.astray == 0:
		if c.grounded or AirMotor.above(c, game.plan) < ALOFT and (c.vel.length() < QUICK or not AirDB.wings(c.model)):
			return false
		car.astray = game.tick
		var banked := AirMotor.bank_of(Basis(c.rot))
		car.veers = signf(banked) if absf(banked) > 0.05 else (1.0 if _rng.randf() < 0.5 else -1.0)
	var since := (game.tick - car.astray) * NetConfig.TICK_DT
	var over := AirMotor.bank_of(Basis(c.rot))
	if AirDB.wings(c.model):
		_pedals.roll = _stick((minf(0.25 + since * 0.05, 1.15) * car.veers - over) * 1.4)
		_pedals.lean = _stick(clampf((since - 3.0) * 0.016, 0.0, 0.7))
	elif since < STALLS:
		_pedals.roll = _stick(minf(0.3 + since * 0.15, 1.0) * car.veers)
		_pedals.lean = _stick(minf(0.2 + since * 0.1, 0.8))
		_pedals.move_x = _stick(minf(since * 0.15, 0.8) * car.veers)
		_pedals.move_y = _stick(-minf(since * 0.12, 1.0))
	else: # and then its engine gives up as well
		_pedals.buttons = InputCmd.NOBODY
	return true


static func _stick(how: float) -> int:
	return clampi(roundi(how * 127.0), -127, 127)


## Twenty times a second: the dead come to rest, and once a car stands, whoever can gets out.
func step(dt: float) -> void:
	for k in range(flung.size() - 1, -1, -1):
		var p := flung[k]
		if not p.gone and not p.st.alive:
			p.st.down = 1.0
			FootMotor.step(p.st, _nothing, game.plan, dt)
			p.pos = p.st.pos
			if p.st.vel.length_squared() > 0.05 and game.tick - p.dead_since < 8 * GameServer.RATE:
				continue
			p.st.vel = Vector3.ZERO
			p.st.down = 0.0
			p.out_of = 0
			p.describe()
		flung.remove_at(k)
	for k in range(shaken.size() - 1, -1, -1):
		var car := shaken[k]
		if not car.gone and car.folk != 0 and car.mode == Car.LOOSE:
			if game.tick - car.struck < DAZED or car.st.vel.length_squared() > 1.0 or car.st.dead:
				continue
			game.crowd.bail_out(car)
		shaken.remove_at(k)
