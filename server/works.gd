class_name Works
extends RefCounted
## Things that take somebody a moment: they press the key once and stay where they are until
## it is done. Whoever goes away, falls or gets into a car has to begin again.

class Work:
	var says := ""
	var at := Vector3.ZERO
	var reach := 2.5
	var begun := 0
	var until := 0
	var done: Callable ## called with the player
	var goes_on: Callable ## and this now and then: false if it has come to nothing


var game: GameServer
var under := {} ## player -> Work


func _init(p_game: GameServer) -> void:
	game = p_game


func begin(p: ServerPlayer, says: String, seconds: float, at: Vector3, reach: float, done: Callable, goes_on := Callable()) -> void:
	if under.has(p):
		return
	var w := Work.new()
	w.says = says
	w.at = at
	w.reach = reach
	w.begun = game.tick
	w.until = game.tick + int(seconds * GameServer.RATE)
	w.done = done
	w.goes_on = goes_on
	under[p] = w
	tell(p, seconds, says)


## Whether somebody is busy with something.
func busy(p: ServerPlayer) -> bool:
	return under.has(p)


func stop(p: ServerPlayer) -> void:
	if under.erase(p):
		tell(p, 0.0, "")


## Twenty times a second.
func step() -> void:
	for p: ServerPlayer in under.keys():
		var w: Work = under[p]
		var st := p.body.st
		if not game.players.has(p.peer):
			under.erase(p)
		elif not st.alive or st.down > 0.0 or p.body.car != null or st.pos.distance_to(w.at) > w.reach or w.goes_on.is_valid() and not w.goes_on.call(p):
			stop(p)
		elif game.tick >= w.until:
			stop(p)
			w.done.call(p)


## The bar they see while it takes.
func tell(p: ServerPlayer, seconds: float, says: String) -> void:
	var w := Protocol.writer(Protocol.S_WORK)
	w.put_u16(clampi(roundi(seconds * 1000.0), 0, 65535))
	w.put_utf8_string(says)
	game.transport.send(p.peer, w.data_array, true)
