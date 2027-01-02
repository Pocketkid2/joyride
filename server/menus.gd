class_name Menus
extends RefCounted
## Who stands at which of the Desks, what that shows them, and what they pick. The list a
## client has open is only a picture: everything is looked at again when something is picked.

var game: GameServer


func _init(p_game: GameServer) -> void:
	game = p_game


func spot(p: ServerPlayer) -> Desks.Spot:
	var b := p.body
	if not b.st.alive or b.st.down > 0.0 or b.st.busy > 0.0:
		return null
	if b.car != null:
		return Desks.near(game.plan, b.car.pos, b.car.st) if b.st.seat == 0 else null
	for s in Desks.all(game.plan):
		if s.kind in Desks.COUNTERS and s.at.distance_squared_to(b.pos) < 400.0 and game.crowd.serves({Desks.FRONT: Rooms.POLICE, Desks.OFFICE: Rooms.GARAGE, Desks.PAINTERS: Rooms.MODS}[s.kind], b.pos):
			return s
	return Desks.near(game.plan, b.pos, null)


## The key was pressed. True if that was meant for one of these.
func press(p: ServerPlayer) -> bool:
	if game.estate.press(p):
		return true
	var s := spot(p)
	if s == null:
		return false
	p.giving_up = false
	if s.kind == Desks.POWER:
		game.custody.cut(p, s)
	elif s.kind == Desks.BAY:
		return game.paint.press(p)
	else:
		_show(p, s)
	return true


func pick(p: ServerPlayer, code: int) -> void:
	if p.at_home != null:
		if game.estate.pick(p, code):
			game.estate.show_again(p)
		else:
			_close(p)
		return
	var s := spot(p)
	if s == null or s.kind in [Desks.POWER, Desks.BAY, Desks.PAINTERS] or p.job != null and not p.job.leaves_time():
		_close(p)
	elif game.custody.pick(p, s, code) if s.kind == Desks.FRONT else game.fleet.pick(p, s, code):
		_show(p, s)
	else:
		_close(p)


func _show(p: ServerPlayer, s: Desks.Spot) -> void:
	var w := Protocol.writer(Protocol.S_MENU)
	(game.custody.menu(p, s) if s.kind == Desks.FRONT else game.paint.menu(s) if s.kind == Desks.PAINTERS else game.fleet.menu(p, s)).write(w)
	game.transport.send(p.peer, w.data_array, true)


func _close(p: ServerPlayer) -> void:
	game.transport.send(p.peer, PackedByteArray([Protocol.S_MENU, DeskMenu.CLOSED]), true)
