class_name Refuel
extends RefCounted
## Whoever fills up what they drive: at a pump, in a marina or on an airfield. One presses the key
## once; it runs until the tank is full, the money is gone, they drive on, or they press it again.
## Each gallon is paid for as it goes in, in whole dollars, and what is begun counts in full.

const MOVES := 1.5 ## m/s: then the hose is off


class Hose:
	var p: ServerPlayer
	var price := 0 ## tenths of a cent a gallon
	var gallons := 0.0
	var paid := 0
	var broke := false ## there was no more money


var game: GameServer
var at_it := {} ## car -> Hose


func _init(p_game: GameServer) -> void:
	game = p_game


## The key was pressed. True if that was meant for a pump.
func press(p: ServerPlayer) -> bool:
	var car := p.body.car
	if car == null or p.body.st.seat != 0 or p.body.st.busy > 0.0:
		return false
	if at_it.has(car):
		_stop(car)
		return true
	if CarDB.is_craft(car.st.model) or Pumps.near(game.plan, car.st) == null or car.st.vel.length() > Pumps.SLOW: # for the others there is a list, see Fleet
		return false
	if car.st.fuel > 0.995:
		game.note(p, Protocol.NOTE_PLAIN, "The tank is full." if Fuel.TAKES[car.st.model] != Fuel.CHARGE else "The battery is full.")
		return true
	begin(p)
	return true


func begin(p: ServerPlayer) -> void:
	var car := p.body.car
	if car == null or at_it.has(car) or p.body.st.seat != 0:
		return
	var h := Hose.new()
	h.p = p
	h.price = Pumps.price_at(game.plan, car.st, game.tick)
	if h.price <= 0:
		return
	if p.cash < 1:
		game.note(p, Protocol.NOTE_BAD, "You have no money for that.")
		return
	at_it[car] = h
	car.st.fills = true


func step(dt: float) -> void:
	for car: Car in at_it.keys():
		var h: Hose = at_it[car]
		var b := h.p.body
		if car.gone or car.st.dead or b.car != car or b.st.seat != 0 or not b.st.alive or car.st.vel.length() > MOVES or car.st.bump > 2.0 or not CarDB.is_craft(car.st.model) and absi(h.p.last_cmd.move_y) > 40:
			_stop(car)
			continue
		var tank := Fuel.TANK[car.st.model]
		var pays := (h.paid + h.p.cash) * 1000.0 / h.price - h.gallons ## gallons there still is money for
		var more := clampf(tank * dt / Fuel.FILLS, 0.0, minf(Fuel.room(car.st), pays))
		var due := clampi(ceili((h.gallons + more) * h.price / 1000.0 - 0.001), h.paid, h.paid + h.p.cash)
		h.gallons += more
		h.p.cash -= due - h.paid
		h.paid = due
		car.st.fuel = minf(car.st.fuel + more / tank, 1.0)
		if car.st.fuel > 0.9995:
			car.st.fuel = 1.0
			_stop(car)
		elif pays - more < 0.0001:
			h.broke = true
			_stop(car)


func _stop(car: Car) -> void:
	var h: Hose = at_it[car]
	at_it.erase(car)
	car.st.fills = false
	if h.paid <= 0 or not game.players.values().has(h.p):
		return
	var says := "%s, %s" % [Fuel.much_text(car.st.model, h.gallons), Money.text(h.paid)]
	if car.st.fuel >= 1.0:
		game.note(h.p, Protocol.NOTE_GOOD, "Full: %s." % says)
	elif h.broke:
		game.note(h.p, Protocol.NOTE_BAD, "That was all your money: %s." % says)
	else:
		game.note(h.p, Protocol.NOTE_GOOD, "%s." % says)


func clear() -> void:
	at_it.clear()
