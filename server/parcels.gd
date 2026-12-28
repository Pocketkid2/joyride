class_name Parcels
extends RefCounted
## What is pushed out of a plane: it falls, then a parachute opens and carries it down.

const OPENS := 0.8 ## seconds until that has happened
const G := 9.8
const SINKS := 9.0 ## m/s, under it
const DRAGS := 0.12 ## share of its speed over the ground that the air takes in a second, before that and after
const DRAGS_OPEN := 1.1


class Falling:
	var crate: Crate
	var pos := Vector3.ZERO
	var vel := Vector3.ZERO
	var t := 0.0
	var done := Callable() ## (crate, whether it fell into the water)


	## True once it is down.
	func step(plan: Island, dt: float) -> bool:
		t += dt
		var slows := exp(-(DRAGS if t < OPENS else DRAGS_OPEN) * dt)
		vel.x *= slows
		vel.z *= slows
		vel.y = vel.y - G * dt if t < OPENS else lerpf(vel.y, -SINKS, 1.0 - exp(-3.0 * dt))
		pos += vel * dt
		var g := plan.ground(pos.x, pos.z, pos.y + 1.0)
		var low := maxf(g.x if g.y != Island.WATER else Island.WATER_Y, plan.top_under(pos.x, pos.z, 0.5, pos.y + 1.0))
		if pos.y > low:
			return false
		pos.y = low
		return true


var game: GameServer
var falling: Array[Falling] = []


func _init(p_game: GameServer) -> void:
	game = p_game


## Out it goes, from under a plane and as fast as that.
func drop(car: Car, look: int, done: Callable) -> Crate:
	var c := Crate.new()
	c.look = look
	c.falls = true
	var f := _begin(car.st)
	f.crate = c
	f.done = done
	c.pos = f.pos
	falling.append(f)
	game.add(c)
	return c


static func _begin(car: CarState) -> Falling:
	var f := Falling.new()
	f.pos = car.pos - Basis(car.rot).y * 1.2
	f.vel = car.vel
	return f


## Where it would come down if it went out now.
static func aims(plan: Island, car: CarState) -> Vector3:
	var f := _begin(car)
	for k in 1200:
		if f.step(plan, 0.1):
			break
	return f.pos


## Twenty times a second.
func step(dt: float) -> void:
	for k in range(falling.size() - 1, -1, -1):
		var f := falling[k]
		if f.crate.gone:
			falling.remove_at(k)
			continue
		var down := f.step(game.plan, dt)
		f.crate.pos = f.pos
		if down:
			falling.remove_at(k)
			f.crate.falls = false
			f.done.call(f.crate, game.plan.ground(f.pos.x, f.pos.z, f.pos.y + 0.5).y == Island.WATER and f.pos.y <= Island.WATER_Y + 0.1)
