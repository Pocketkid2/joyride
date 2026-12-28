class_name Job
extends RefCounted
## One job that is under way, and who is at it. What a kind of job does is in its own file.

var office: Jobs
var game: GameServer
var offer: Offer
var who: Array[ServerPlayer] = []
var over := false


func _init(p_office: Jobs, p_offer: Offer, p_who: Array[ServerPlayer]) -> void:
	office = p_office
	game = p_office.game
	offer = p_offer
	who = p_who


## Once everybody is told that they are at it.
func start() -> void:
	pass


## Twenty times a second.
func step(_dt: float) -> void:
	pass


## Somebody at it pressed the key that takes and drops things. True if that did something.
func press(_p: ServerPlayer) -> bool:
	return false


## Whether one can see to other things meanwhile: stores, one's cars, the power of a police
## station.
func leaves_time() -> bool:
	return false


## What they are to do now.
func task(_p: ServerPlayer) -> JobTask:
	return JobTask.new()


func died(p: ServerPlayer) -> void:
	leave(p)


func caught(p: ServerPlayer) -> void:
	leave(p)


## They gave up, or left the island.
func quit(p: ServerPlayer) -> void:
	leave(p)


## They have left the island.
func gone(p: ServerPlayer) -> void:
	quit(p)


## Somebody is no longer at it. The last one ends it.
func leave(p: ServerPlayer) -> void:
	if who.has(p):
		who.erase(p)
		office.release(p)
	if who.is_empty():
		over = true


## It is over: whatever it has put into the world goes.
func end() -> void:
	pass


func seconds(n: float) -> int:
	return game.tick + int(n * GameServer.RATE)


func tell(tone: int, text: String) -> void:
	for p in who:
		game.note(p, tone, text)


## Where somebody is. In a car that is where the car is.
static func at(p: ServerPlayer) -> Vector3:
	return p.body.car.pos if p.body.car != null else p.body.pos


static func flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## Somebody at it has come down from somewhere, at so many m/s, in water or not.
func lands(_p: ServerPlayer, _how: float, _wet: bool) -> void:
	pass
