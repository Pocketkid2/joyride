class_name Skydive
extends Job
## Out of a plane at five thousand feet, through one ring after another, and down onto a
## target. A pilot takes everybody up: one begins next to the target.

const UP := 1500.0 ## metres above it
const PLANE := 45.0 ## m/s that it goes when one jumps
const RINGS := 6
const FIRST := 230.0 ## metres down to the first
const APART := 165.0
const SHORT := 190.0 ## metres that the last one is before the target
const WIDE := 15.0 ## metres from the middle of a ring that still count
const PER_RING := 100
const LANDS := 400 ## points for the very middle
const SOFT := 100
const OFF := 45.0 ## metres from the middle at which there are none

const PLACES: Array[Array] = [
	["dive_beach", "The Beach", "Down to the wide sand by the ocean, south of Palm Row.", Vector2(912, 4448), 0.5],
	["dive_mesa", "High Mesa", "The strip on top of the mountain is long and narrow, and there is not much around it.", Vector2(500, -1136), 1.2],
	["dive_park", "City Park", "Into the park in the middle of the city. Mind the towers.", Vector2(359, 1747), 2.6],
	["dive_farm", "Fallow Fields", "Open fields as far as one can see. A good one to begin with.", Vector2(2326, -1485), 4.0],
]


class Diver:
	var p: ServerPlayer
	var next := 0
	var hit := 0
	var was := Vector3.ZERO
	var left := 0 ## the tick at which they are on their own


var target := Vector3.ZERO
var way := Vector3.FORWARD
var rings := PackedVector3Array()
var divers: Array[Diver] = []


static func fill(office: Jobs) -> void:
	var plan := office.game.plan
	for row in PLACES:
		var at := Vector3(row[3].x, plan.ground(row[3].x, row[3].y).x, row[3].y)
		var o := Offer.new(row[0], JobOffer.CHALLENGE, "Skydive: " + row[1], row[2] + " A plane takes you up. Go through the rings, open your parachute in time, and land in the middle, softly.")
		o.at(at + Vector3(7, 0, 7), 3.0)
		o.place.y = plan.ground(o.place.x, o.place.z).x
		o.wants = JobOffer.ON_FOOT
		o.scored(JobOffer.POINTS, 500, 750, 950, 500)
		var yaw: float = row[4]
		o.make = func(j: Jobs, of: Offer, who: Array[ServerPlayer]) -> Job:
			var d := Skydive.new(j, of, who)
			d.target = at
			d.way = Vector3(-sin(yaw), 0, -cos(yaw))
			return d
		office.offer(o)


## The rings hang where somebody comes along who leans this way and that, so all of them
## can be reached. First of all it is where one jumps, and then the rings.
static func lay(plan: Island, over: Vector3, ahead: Vector3) -> PackedVector3Array:
	var st := ActorState.new()
	st.pos = over + Vector3(0, UP, 0)
	st.vel = ahead * PLANE
	st.yaw = atan2(-ahead.x, -ahead.z)
	var cmd := InputCmd.new()
	cmd.yaw = st.yaw
	var out := PackedVector3Array([st.pos])
	for tick in 60 * GameServer.RATE:
		cmd.move_y = 90 if tick < 300 else 50
		cmd.move_x = roundi(sin(tick / 60.0 * 0.62) * 120.0)
		FootMotor.step(st, cmd, plan, GameServer.DT)
		if over.y + UP - st.pos.y > FIRST + APART * (out.size() - 1):
			out.append(st.pos)
			if out.size() > RINGS:
				break
	var last := out[out.size() - 1]
	var by := Vector3(over.x - last.x, 0, over.z - last.z) - ahead * SHORT
	for k in out.size():
		out[k] += by
	return out


func start() -> void:
	rings = lay(game.plan, target, way)
	var from := rings[0]
	rings.remove_at(0)
	var aside := Vector3(way.z, 0, -way.x)
	for k in who.size():
		var d := Diver.new()
		d.p = who[k]
		var at := from + aside * 7.0 * (k - (who.size() - 1) * 0.5)
		game.put_down(d.p, at, way * PLANE, atan2(-way.x, -way.z), true)
		d.was = at
		d.left = seconds(1.0)
		divers.append(d)


func _diver(p: ServerPlayer) -> Diver:
	for d in divers:
		if d.p == p:
			return d
	return null


func step(_dt: float) -> void:
	for d in divers:
		if not who.has(d.p):
			continue
		var now := d.p.body.pos
		while d.next < rings.size() and now.y < rings[d.next].y: # just now, or past it
			var fell := maxf(d.was.y - now.y, 0.01)
			var there := now.lerp(d.was, clampf((rings[d.next].y - now.y) / fell, 0.0, 1.0))
			d.hit += int(there.distance_to(rings[d.next]) < WIDE)
			d.next += 1
		d.was = now


func lands(p: ServerPlayer, how: float, wet: bool) -> void:
	var d := _diver(p)
	if d == null or game.tick < d.left or not p.body.st.alive:
		return
	var off := Job.flat(p.body.pos, target)
	var near := roundi(clampf(remap(off, 2.0, OFF, 1.0, 0.0), 0.0, 1.0) * LANDS / 10.0) * 10 if not wet else 0
	var soft := roundi(clampf(remap(how, 3.4, 7.0, 1.0, 0.0), 0.0, 1.0) * SOFT / 10.0) * 10 if near > 0 else 0
	var sum := d.hit * PER_RING + near + soft
	var says := office.score(p, offer, sum) if sum > 0 else ""
	var parts := PackedStringArray(["%d of %d rings" % [d.hit, RINGS]])
	parts.append("%d ft from the middle" % roundi(off * 3.28084) if near > 0 else "a long way from the target" if not wet else "in the water")
	if soft >= SOFT * 0.7:
		parts.append("softly")
	if says != "":
		parts.append(says)
	office.result(p, Protocol.NOTE_GOOD if near > 0 else Protocol.NOTE_PLAIN, "%d points" % sum, " · ".join(parts))
	leave(p)


func task(p: ServerPlayer) -> JobTask:
	var t := JobTask.new()
	t.offer = offer.id
	t.title = offer.title
	var d := _diver(p)
	if d == null:
		return t
	t.done = d.hit
	t.of = rings.size()
	for k in range(d.next, mini(d.next + 2, rings.size())):
		var m := t.mark(JobTask.HOOP, rings[k], WIDE)
		m.dir = Vector3.DOWN
		m.faint = k > d.next
	t.mark(JobTask.TARGET, target, OFF * 0.35)
	t.text = "Lean with the stick or the keys to steer through the rings." if d.next < rings.size() else "Open your parachute and land in the middle. Pull back just before the ground."
	return t


func died(p: ServerPlayer) -> void:
	office.result(p, Protocol.NOTE_BAD, "No points", "One has to survive it.")
	leave(p)
