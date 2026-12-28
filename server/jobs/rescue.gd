class_name Rescue
extends Mission
## Hikers who are hurt lie somewhere in the mountains, far from any road. A helicopter gets
## there, and whoever flies it brings them to a hospital, gently.

const HOME := 4 ## High Mesa
const PAYS := 350
const HANGS_ON := 540.0 ## seconds
const NEAR := 26.0 ## metres from them that one has to land
const DOOR := 65.0 ## and from a hospital
const FAR_FROM_ROADS := 90.0
const OPEN: Array[int] = [Island.DRY, Island.ROCK, Island.BARE]


class Hurt:
	var a: Actor
	var saved := false


var chopper: Car
var hurt: Array[Hurt] = []
var sites := PackedVector3Array()


static func fill(office: Jobs) -> void:
	var plan := office.game.plan
	var o := Offer.new("rescue", JobOffer.MISSION, "Mountain Rescue", "Hikers are hurt somewhere in the mountains, and no road leads there. Take the helicopter, land close to them, and fly them to a hospital before it is too late. They feel every bump.")
	o.at(SpecialOrder.open_ground(plan, Vector2(676, -1100)), 3.0)
	o.pays = "%s for everybody you bring in alive" % Money.text(PAYS)
	o.most = 3
	o.make = func(j: Jobs, of: Offer, all: Array[ServerPlayer]) -> Job: return Rescue.new(j, of, all)
	office.offer(o)


func start() -> void:
	var at := offer.place + Vector3(0, 0, 0)
	var pad := _pad_near(game.plan, at)
	chopper = vehicle(CarDB.BUMBLEBEE, 1, pad, 0.0)
	var many := clampi(4 - who.size(), 1, 3)
	while hurt.size() < many:
		var spot := _wild()
		if spot == Vector3.INF:
			break
		sites.append(spot)
		for k in mini(2 if hurt.is_empty() and many > 1 else 1, many - hurt.size()):
			var h := Hurt.new()
			var by := spot + Vector3(1.6 * k + 7.5, 0, 0.7 * k)
			by.y = game.plan.ground(by.x, by.z).x
			h.a = somebody(Person.WALKER, by, office.rng.randf() * TAU)
			h.a.lies = true
			h.a.limps = true
			h.a.p.st.down = 5.0
			hurt.append(h)
	until = seconds(HANGS_ON)


## Level ground large enough for a rotor, as near as possible.
static func _pad_near(plan: Island, at: Vector3) -> Vector3:
	for r in range(12, 80, 3):
		for k in 24:
			var p := at + Vector3(cos(k * TAU / 24.0), 0, sin(k * TAU / 24.0)) * r
			p.y = plan.ground(p.x, p.z).x
			if _room(plan, p, 9.0, 0.35) and plan.runways.all(func(w: Array) -> bool: return absf(p.x - w[1]) > w[3] + 9.0 or absf(p.z - w[2]) > w[4] + 9.0):
				return p
	return at


## Whether something that wide can stand there: nothing in the way, and nearly level.
static func _room(plan: Island, at: Vector3, wide: float, slope: float) -> bool:
	if plan.ground(at.x, at.z).y == Island.WATER or plan.push_out(at.x, at.z, wide, at.y + 0.8, at.y + 5.0).distance_to(Vector2(at.x, at.z)) > 0.05:
		return false
	for k in 8:
		var d := Vector2.from_angle(k * TAU / 8.0) * wide * 0.55
		if absf(plan.ground(at.x + d.x, at.z + d.y).x - at.y) > slope:
			return false
	var trees := plan.trees_in(Island._cell(at.x, at.z))
	return trees.is_empty() or _no_tree(plan, at, wide)


static func _no_tree(plan: Island, at: Vector3, wide: float) -> bool:
	for dx: float in [-wide, 0.0, wide]:
		for dz: float in [-wide, 0.0, wide]:
			if plan.top_under(at.x + dx, at.z + dz, 1.0, at.y + 30.0) > at.y + 1.0:
				return false
	return true


## Somewhere up there where only a helicopter gets to.
func _wild() -> Vector3:
	var plan := game.plan
	for k in 2500:
		var way := office.rng.randf() * TAU
		var at := offer.place + Vector3(cos(way), 0, sin(way)) * office.rng.randf_range(700.0, 2300.0)
		at.y = plan.ground(at.x, at.z).x
		if at.y < 120.0 or sites.has(at) or Array(sites).any(func(s: Vector3) -> bool: return Job.flat(s, at) < 500.0):
			continue
		if k < 1800 and plan.use_at(at.x, at.z) not in OPEN or k < 1800 and plan.use_at(at.x + 8.0, at.z) not in OPEN:
			continue # where one can be seen from the air
		if _room(plan, at, 8.5, 1.0) and game.graph.road_near(at)[2] > FAR_FROM_ROADS:
			return at
	return Vector3.INF


func _waiting() -> Array[Hurt]:
	return hurt.filter(func(h: Hurt) -> bool: return not h.saved and h.a.alive())


func _stands(car: Car) -> bool:
	return car.st.grounded and car.st.vel.length() < 1.0


func goes_on(_dt: float) -> void:
	for h in _waiting():
		var a := h.a
		var car := a.p.car
		if car != null:
			if car.st.dead or car.health < 15.0:
				a.gets_out()
			elif _stands(car) and _hospital(car.pos) >= 0:
				a.gets_out()
				h.saved = true
				a.limps = true
				a.goal = game.plan.clinics[_hospital(a.p.pos)]
				a.near = 2.0
				pays(PAYS, "Safe in the hospital")
			continue
		var next := _ride(a.p.pos)
		if next == null:
			a.into = null
			a.goal = Vector3.INF
		else:
			if a.lies:
				a.lies = false
				a.p.st.down = 0.4
				tell(Protocol.NOTE_PLAIN, "\"Over here! Wait for me!\"")
			a.into = next
	if _waiting().is_empty():
		_ends()


## Something with one of them in it that stands near enough, and has room.
func _ride(at: Vector3) -> Car:
	for p in who:
		var car := p.body.car
		if car != null and _stands(car) and not car.st.dead and Job.flat(car.pos, at) < NEAR + CarDB.HALF_LONG[car.st.model] and absf(car.pos.y - at.y) < 9.0 and Actor.room_in(car) > 0:
			return car
	return null


## The hospital that is close enough, or -1.
func _hospital(at: Vector3) -> int:
	for k in game.plan.clinics.size():
		if Job.flat(game.plan.clinics[k], at) < DOOR:
			return k
	return -1


func _ends() -> void:
	var saved := hurt.filter(func(h: Hurt) -> bool: return h.saved).size()
	if saved == 0:
		fails("Nobody made it", "")
	elif saved == hurt.size():
		wins("All of them safe" if saved > 1 else "Safe")
	else:
		wins("%d of %d saved" % [saved, hurt.size()])


func late() -> void:
	for h in _waiting():
		h.a.p.st.health = 0
		game._die(h.a.p, null)
	tell(Protocol.NOTE_BAD, "It took too long.")
	_ends()


func died(p: ServerPlayer) -> void:
	super(p)


func task(p: ServerPlayer) -> JobTask:
	var t := JobTask.new()
	t.offer = offer.id
	t.title = offer.title
	t.clock = JobTask.DOWN
	t.tick = until
	t.of = hurt.size()
	t.done = hurt.filter(func(h: Hurt) -> bool: return h.saved).size()
	var here := Job.at(p)
	var aboard := _waiting().filter(func(h: Hurt) -> bool: return h.a.p.car != null)
	var out := _waiting().filter(func(h: Hurt) -> bool: return h.a.p.car == null)
	if (p.body.car == null or not AirDB.is_air(p.body.car.st.model)) and aboard.is_empty() and not chopper.gone and not chopper.st.dead and chopper.pos.distance_to(here) < 400.0:
		t.text = "Get into the helicopter."
		t.thing(chopper, "Helicopter")
		return t
	var room := p.body.car != null and Actor.room_in(p.body.car) > 0
	if not out.is_empty() and (room or aboard.is_empty()):
		out.sort_custom(func(a: Hurt, b: Hurt) -> bool: return a.a.p.pos.distance_squared_to(here) < b.a.p.pos.distance_squared_to(here))
		var near := Job.flat(out[0].a.p.pos, here) < NEAR + 8.0 and p.body.car != null and _stands(p.body.car)
		t.text = "Wait until they are in." if near else "Land close to them, but not on top of them."
		for s in _sites_of(out):
			t.mark(JobTask.TARGET, s, 9.0, "Hurt")
		return t
	var best := 0
	for k in game.plan.clinics.size():
		if game.plan.clinics[k].distance_squared_to(here) < game.plan.clinics[best].distance_squared_to(here):
			best = k
	t.text = "Fly them to the hospital and land next to it, softly." if not aboard.is_empty() else "On to the hospital."
	t.mark(JobTask.TARGET, pad(game.plan, best), 14.0, "Hospital")
	return t


## Where one lies, still to be landed at: the nearest first.
func _sites_of(some: Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	for h: Hurt in some:
		for s in sites:
			if Job.flat(s, h.a.p.pos) < 45.0 and not out.has(s):
				out.append(s)
	return out


static var _pads := {}


## The best place to land near a hospital.
static func pad(plan: Island, k: int) -> Vector3:
	if not _pads.has(k):
		var c := plan.clinics[k]
		_pads[k] = c
		for wide: float in [9.0, 7.0, -8.0, -6.5]: # in a street only if there is nothing else
			for r in range(10, int(DOOR) - 14, 3):
				for i in 24:
					var at := c + Vector3(cos(i * TAU / 24.0), 0, sin(i * TAU / 24.0)) * r
					at.y = plan.ground(at.x, at.z, c.y + 5.0).x
					if _pads[k] == c and absf(at.y - c.y) < 4.0 and _room(plan, at, absf(wide), 0.4) and (wide < 0.0 or plan.road_room(at.x, at.z) > 7.0):
						_pads[k] = at
	return _pads[k]
