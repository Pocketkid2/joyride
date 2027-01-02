class_name PaintJobs
extends RefCounted
## What is done in a mod shop, see Mods: whoever has driven onto the marks picks a color and a
## tint and pays for it, and everybody who sees the car is told. It stays that way in the garage.

var game: GameServer


func _init(p_game: GameServer) -> void:
	game = p_game


## What whoever stands at the counter is told.
func menu(s: Desks.Spot) -> DeskMenu:
	var m := DeskMenu.new()
	m.title = Stores.NAMES[Rooms.MODS] + (", " + s.name if s.name != "" else "")
	m.note = "Drive a car in here, onto the marks, and pick what you want while you sit in it. Any color at all, and windows from clear to pitch black. A car you keep in a garage stays that way."
	m.row(0, "New paint", Money.text(Mods.PAINT_COSTS), false)
	m.row(0, "Window tint", "%s to %s" % [Money.text(Mods.TINTS[1][2]), Money.text(Mods.TINTS[-1][2])], false)
	return m


## The car somebody is at the wheel of on the marks, or null.
func car_of(p: ServerPlayer) -> Car:
	var s := game.menus.spot(p)
	return p.body.car if s != null and s.kind == Desks.BAY and p.body.car != null and p.body.st.seat == 0 else null


## The key was pressed. True if it was meant for this.
func press(p: ServerPlayer) -> bool:
	var car := car_of(p)
	if car == null:
		return false
	var why := _bars(p, car)
	if why != "":
		game.note(p, Protocol.NOTE_BAD, why)
		return true
	game.transport.send(p.peer, PackedByteArray([Protocol.S_MODS]), true)
	return true


## Why nobody does anything about that one, or nothing.
func _bars(p: ServerPlayer, car: Car) -> String:
	if p.level() > 0:
		return "Lose the police first. Nobody here wants any trouble."
	if car.wanted:
		return "Somebody waits for this one just as it is."
	return ""


func pick(p: ServerPlayer, paint: int, tint: int) -> void:
	var car := car_of(p)
	if car == null or tint >= Mods.TINTS.size() or paint != car.paint and paint & Mods.MIXED == 0 or _bars(p, car) != "":
		return
	var costs := Mods.price(car.st.model, car.paint, car.tint, paint, tint)
	if costs == 0:
		return
	if p.cash < costs:
		game.note(p, Protocol.NOTE_BAD, "That is %s more than you have." % Money.text(costs - p.cash))
		return
	p.cash -= costs
	var both: bool = car.tint != tint and costs > int(Mods.TINTS[tint][2])
	var what := "New paint and window tint" if both else "New window tint" if car.tint != tint else "New paint"
	car.paint = paint
	car.tint = tint
	car.describe()
	if car.kept != null:
		(car.kept as Fleet.Kept).paint = paint
		(car.kept as Fleet.Kept).tint = tint
	var w := Protocol.writer(Protocol.S_MODS)
	w.put_u16(car.eid)
	w.put_u16(paint)
	w.put_u8(tint)
	game._tell_all(w.data_array, true)
	game.note(p, Protocol.NOTE_GOOD, "%s: %s." % [what, Money.text(costs)])
