class_name Fuel
extends RefCounted
## Gas: how much of it goes into every tank, how far each vehicle gets with it, and what it
## costs that day.
##
## Tanks and mileage are those of real ones of the same size and kind: a compact car, a
## Bell 206, an Air Tractor. But with these one would drive right round the island fifty times
## before the needle moves, so a tank here is empty FASTER times as soon.

enum { REGULAR, DIESEL, AVGAS, JET, CHARGE } ## what goes into it
const NAMES: Array[String] = ["regular", "diesel", "aviation gas", "jet fuel", "electricity"]

const FASTER := 8.0
const LEAST := 0.25 ## share of its tank that is in it at the least, whatever one gets into
const LOW := 0.125 ## from here on the gauge blinks
const FILLS := 10.0 ## seconds until an empty tank is full

## Gallons, or for what has a battery kWh.
const TANK: Array[float] = [13.2, 15.8, 25.0, 16.9, 23.0, 18.5, 18.0, 14.5, 16.0, 7.7, 19.0, 30.0, 24.5, 13.7, 21.5, 20.1, 40.0, 16.5, 56.0, 200.0,
		18.5, 12.0, 40.0, 180.0, 240.0, 200.0, 30.0, 1200.0, 3000.0,
		53.0, 36.0, 170.0, 384.0, 703.0, 95.0, 6875.0, 677.0, 46.5, 91.0, 220.0, 360.0]
## Miles a gallon, or a kWh, at the speed it usually goes.
const MPG: Array[float] = [32.0, 32.0, 17.0, 21.0, 20.0, 19.0, 24.0, 28.0, 18.0, 36.0, 19.0, 13.0, 14.0, 27.0, 19.0, 23.0, 9.0, 14.0, 7.0, 3.1,
		5.5, 8.0, 3.5, 2.2, 1.2, 1.1, 9.5, 1.2, 0.2,
		15.0, 12.5, 3.5, 3.5, 2.9, 5.0, 0.55, 1.3, 8.7, 5.0, 1.45, 1.0]
const TAKES: Array[int] = [REGULAR, REGULAR, REGULAR, REGULAR, REGULAR, REGULAR, REGULAR, REGULAR, REGULAR, REGULAR, REGULAR, DIESEL, DIESEL, REGULAR, REGULAR, REGULAR, DIESEL, REGULAR, DIESEL, CHARGE,
		REGULAR, REGULAR, REGULAR, REGULAR, REGULAR, REGULAR, DIESEL, DIESEL, DIESEL,
		AVGAS, AVGAS, JET, JET, JET, AVGAS, JET, JET, AVGAS, JET, JET, JET]

const MPH := 2.23694 ## of a meter a second
const IDLES := 8.0 ## an engine that only runs burns as much as if it went so many miles an hour


## What a tick at its controls takes out of the tank. Client and server both work it out.
static func burn(c: CarState, cmd: InputCmd, dt: float) -> void:
	if c.dead or c.fuel <= 0.0:
		return
	c.fuel = maxf(c.fuel - effort(c, cmd) * FASTER * dt / 3600.0 / (MPG[c.model] * TANK[c.model]), 0.0)


## How hard its engine works, as the miles an hour for which it would need that much gas.
static func effort(c: CarState, cmd: InputCmd) -> float:
	var top := CarDB.TOP[c.model] * MPH
	var gas := absf(cmd.move_y) / 127.0
	match CarDB.KIND[c.model]:
		CarDB.ROAD:
			var share := minf(c.vel.length() / CarDB.TOP[c.model], 1.0)
			return IDLES + share * top * (0.15 + gas * (0.6 + 0.5 * share * share))
		CarDB.BOAT:
			if c.model == CarDB.HALYARD and c.power >= 0.0: # the wind costs nothing
				return 0.0
			var works := absf(c.power)
			return top * (0.03 + 0.5 * works + 0.8 * works * works)
		CarDB.PLANE:
			return top * (0.06 + c.power)
	var quick := minf(c.vel.length() / CarDB.TOP[c.model], 1.0)
	return top * c.power * ((0.7 + 0.2 * gas + 0.2 * quick * quick) if not c.grounded else 0.4)


## Whether its engine has nothing left to run on. A sailboat does not mind.
static func is_dry(c: CarState) -> bool:
	return c.fuel <= 0.0


## How much is in one that somebody comes across: anything from a quarter up. What stands at
## a dock or on an airfield is looked after, and has at least half.
static func found(model: int, luck: float) -> float:
	return lerpf(LEAST if not CarDB.is_craft(model) else 0.5, 1.0, luck)


# ------------------------------------------------------------ what it costs

enum { STATION, MARINA, AIRFIELD }
const _USUAL: Array[int] = [374, 419, 629, 548, 47] ## cents a gallon, or a kWh
const _TREND: Array[int] = [0, 4, 9, 15, 18, 16, 21, 17, 9, 3, -4, -11, -14, -9, -12, -5] ## of the whole island, day after day


## Tenths of a cent a gallon: $3.799 is 3799, and it always ends with that 9. Each place has its own
## price, and that changes every night. Whole numbers only, for everybody has to come to
## the same one.
static func price(at: Vector3, place: int, day: int, what: int) -> int:
	var own := absi(int(at.x) * 7919 + int(at.z) * 104729)
	if what == CHARGE: # by the kWh, and that does not go up and down with the oil
		return (_USUAL[what] + own % 13 - 6) * 10 + 9
	var cents := _USUAL[what] + own % 37 - 14 + _TREND[posmod(day, _TREND.size())] + (own / 37 + day * 5) % 7 - 3
	if place == MARINA: # out on the dock they know that one cannot go anywhere else
		cents += 72
	return cents * 10 + 9


## "$3.79", as people say it.
static func price_text(tenths: int) -> String:
	return "$%d.%02d" % [tenths / 1000, tenths / 10 % 100]


## What is missing until it is full, in gallons.
static func room(c: CarState) -> float:
	return TANK[c.model] * (1.0 - c.fuel)


## What it is sold by.
static func unit(model: int) -> String:
	return "kWh" if TAKES[model] == CHARGE else "gallon"


## Gallons, as precisely as anybody wants to know.
static func much_text(model: int, g: float) -> String:
	if TAKES[model] == CHARGE:
		return "%d kWh" % roundi(g)
	return Money.text(roundi(g)).trim_prefix("$") + " gallons" if g >= 99.5 else "%.1f gallons" % g
