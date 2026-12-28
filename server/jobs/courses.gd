class_name Courses
extends RefCounted
## The races there are. On the road they follow the lanes from corner to corner, on the
## water the way boats take, and in the air they go from hoop to hoop.

const EVERY := 230.0 ## metres from one gate to the next in town
const FASTER := 420.0 ## and on the freeway
const LOW := 34.0 ## how high over everything a hoop hangs if nothing else is said

## Key, name, what it is about, and the corners it goes round. The first is the start.
const ROADS: Array[Array] = [
	["race_downtown", "Downtown Loop", "Once around the towers of Exchange and Merchant Square, back to where it began.",
			[Vector2(0, 2252), Vector2(1010, 2292), Vector2(1127, 2650), Vector2(1030, 2866), Vector2(80, 2849), Vector2(77, 2672), Vector2(80, 2332)]],
	["race_freeway", "Coast to Coast", "Flat out along the freeway, from the docks to the other side of the city.",
			[Vector2(-2560, 3277), Vector2(-150, 3560), Vector2(2380, 3414), Vector2(3560, 2840)]],
	["race_mountain", "Up to Hollin", "The old road over the mountains, from the edge of the city up to the town in the hills. Mind the edge.",
			[Vector2(-2040, 560), Vector2(-1880, -560), Vector2(-1690, -1640), Vector2(-700, -1700)]],
	["race_desert", "Farm Roads", "Around the fields of Fallow, and once right through the middle of town.",
			[Vector2(2290, -700), Vector2(2690, -1220), Vector2(2736, -1080), Vector2(2740, -500), Vector2(3000, 130), Vector2(3170, 570), Vector2(2700, 340), Vector2(2420, -110), Vector2(2220, -530)]],
	["race_beach", "Palm Row Dash", "Short and quick: along the avenue behind the beaches.",
			[Vector2(-430, 3900), Vector2(500, 4060), Vector2(2000, 3790), Vector2(2480, 3700)]],
]
const WATERS: Array[Array] = [
	["race_canal", "Canal Sprint", "Down the canal through the middle of the city, under every bridge, and out to sea.",
			[Vector2(-804, 1960), Vector2(-1500, 4300)]],
	["race_piers", "Past the Piers", "Along the whole south coast, from the docks to Point Loam.",
			[Vector2(-1500, 4350), Vector2(-150, 4640), Vector2(780, 5150), Vector2(2100, 4500), Vector2(3300, 4250)]],
]
## Here the third number says how high over the ground, or over the roofs, the hoop hangs; under 0
## how high over the water, whatever there is above. After them comes how wide the hoops are.
const SKIES: Array[Array] = [
	["race_skyline", "Skyline", "From the airport over the rooftops of downtown, down to the ocean, and along the coast back to the runway. The faster the plane, the wider its turns.", JobOffer.PLANE, Vector3(-4616, 2150, 0), [
			Vector3(-4616, 900, 45), Vector3(-4000, 250, 90), Vector3(-2900, 1000, 110), Vector3(-1900, 1900, 80), Vector3(-900, 2300, 70), Vector3(100, 2500, 40), Vector3(1000, 2560, 60), Vector3(1700, 3100, 60),
			Vector3(1300, 3900, 60), Vector3(300, 4450, -34), Vector3(-700, 4450, -26), Vector3(-1500, 4250, -26), Vector3(-2500, 4400, -34), Vector3(-3600, 3900, 60), Vector3(-4500, 3100, 60), Vector3(-4616, 2000, 25)], 26.0],
	["race_canyon", "Canyon Run", "From High Mesa down through the canyons of the west, with bridges in the way. Go over them or, if you dare, under them.", JobOffer.PLANE, Vector3(780, -1136, 0), [
			Vector3(150, -1136, 55), Vector3(-500, -1000, 60), Vector3(-1150, -1150, 45), Vector3(-1817, -1612, 120), Vector3(-2400, -1800, 50), Vector3(-3016, -1602, 85), Vector3(-3500, -1200, 65),
			Vector3(-4050, -300, 60), Vector3(-4900, 100, -45), Vector3(-5000, 900, -45), Vector3(-4616, 1500, 20)], 26.0],
	["race_streets", "Between the Towers", "By helicopter through downtown, down one street and up the next, with the towers on both sides.", JobOffer.HELI, Vector3(352, 1928, 0), [
			Vector3(344, 2010, -58), Vector3(420, 2186, -52), Vector3(672, 2207, -54), Vector3(895, 2259, -50), Vector3(1110, 2329, -54), Vector3(1190, 2540, -66), Vector3(1125, 2780, -60), Vector3(1040, 2868, -62),
			Vector3(800, 2838, -68), Vector3(576, 2832, -58), Vector3(339, 2841, -48), Vector3(62, 2852, -54), Vector3(68, 2740, -55), Vector3(100, 2478, -50), Vector3(110, 2345, -50),
			Vector3(52, 2327, -52), Vector3(3, 2250, -58), Vector3(150, 2010, -66), Vector3(340, 1935, -34)], 14.0],
]
## What a gold, a silver and a bronze medal take, in seconds. A good driver of the fastest
## there is needs about a tenth less than for gold, with the road to themselves.
const TIMES := {
	"race_downtown": [130, 160, 210], "race_freeway": [235, 280, 350], "race_mountain": [165, 195, 245], "race_desert": [138, 165, 210], "race_beach": [80, 100, 130],
	"race_canal": [95, 120, 165], "race_piers": [230, 270, 340], "race_skyline": [215, 275, 350], "race_canyon": [130, 165, 210], "race_streets": [150, 190, 250],
}


static var _roads := {} ## the key of a race -> its gates, which take a moment to find


static func fill(office: Jobs) -> void:
	var game := office.game
	if _roads.is_empty():
		for row in ROADS:
			_roads[row[0]] = by_road(game.graph, row[3])
		for row in WATERS:
			_roads[row[0]] = by_water(game.plan, row[3])
	for row in ROADS:
		var gates: Array[Race.Gate] = _roads[row[0]]
		if gates.size() > 2:
			_offer(office, row[0], row[1], row[2], JobOffer.CAR, gates)
	for row in WATERS:
		var gates: Array[Race.Gate] = _roads[row[0]]
		if gates.size() > 2:
			_offer(office, row[0], row[1], row[2], JobOffer.BOAT, gates)
	for row in SKIES:
		_offer(office, row[0], row[1], row[2], row[3], through_air(game.plan, row[4], row[5], row[6]))


static func _offer(office: Jobs, key: String, title: String, about: String, wants: int, gates: Array[Race.Gate]) -> void:
	var o := Offer.new(key, JobOffer.RACE, title, about)
	o.wants = wants
	o.at(gates[0].at, 10.0 if wants == JobOffer.CAR else 16.0)
	var takes: Array = TIMES[key]
	o.scored(JobOffer.TIME, takes[2] * 1000, takes[1] * 1000, takes[0] * 1000, 600)
	o.pays = "Medals up to %s, and %s for everybody you beat" % [Money.text(o.prize), Money.text(Race.WINS)]
	var rest := gates.slice(1)
	o.make = func(j: Jobs, of: Offer, who: Array[ServerPlayer]) -> Job:
		var r := Race.new(j, of, who)
		r.gates = rest
		return r
	office.offer(o)


# ------------------------------------------------------------ on the road

## The lanes from corner to corner as one line, and how fast one goes on each piece of it.
static func _lane_line(graph: RoadGraph, corners: Array) -> Array:
	var line := PackedVector3Array()
	var limits := PackedFloat32Array()
	var at := _on_road(graph, corners[0])
	var yaw := INF
	for k in range(1, corners.size()):
		var to := _on_road(graph, corners[k])
		var steps := graph.way(at, yaw, to)
		for i in steps.size():
			var l := graph.lane_of(steps[i])
			var from := 0.0
			var until := l.length
			if i == 0:
				from = graph.lane_s(l, graph.road_near(at)[1]) if graph.road_near(at)[0] == l.edge else 0.0
			if i == steps.size() - 1:
				until = graph.lane_s(l, graph.road_near(to)[1])
			var s := from
			while s <= until:
				line.append(l.place(s))
				limits.append(l.limit)
				s += 8.0
			yaw = l.heading(until)
		at = line[line.size() - 1]
	return [line, limits]


static func _on_road(graph: RoadGraph, at: Vector2) -> Vector3:
	return Vector3(at.x, graph.plan.ground(at.x, at.y).x, at.y)


static func by_road(graph: RoadGraph, corners: Array) -> Array[Race.Gate]:
	var got := _lane_line(graph, corners)
	var line: PackedVector3Array = got[0]
	var limits: PackedFloat32Array = got[1]
	var out: Array[Race.Gate] = []
	if line.size() < 10:
		return out
	out.append(Race.Gate.new(line[0], 10.0))
	var since := 0.0
	for k in range(1, line.size()):
		since += line[k].distance_to(line[k - 1])
		var fast := limits[k] > 20.0
		if since >= (FASTER if fast else EVERY) and k < line.size() - 8:
			out.append(Race.Gate.new(line[k], 13.0 if fast else 9.0))
			since = 0.0
	out.append(Race.Gate.new(line[line.size() - 1], 11.0))
	return out


# ------------------------------------------------------------ on the water, and over all of it

static func by_water(plan: Island, corners: Array) -> Array[Race.Gate]:
	var line := PackedVector2Array()
	for k in corners.size() - 1:
		var part := SeaWay.find(plan, corners[k], corners[k + 1])
		if part.is_empty():
			part = PackedVector2Array([corners[k], corners[k + 1]])
		line.append_array(part if k == 0 else part.slice(1))
	var out: Array[Race.Gate] = []
	out.append(_buoy(plan, line[0]))
	var since := 0.0
	for k in range(1, line.size()):
		var from := line[k - 1]
		var left := from.distance_to(line[k])
		while since + left >= 260.0:
			from = from.move_toward(line[k], 260.0 - since)
			left = from.distance_to(line[k])
			since = 0.0
			if left > 60.0 or k < line.size() - 1:
				out.append(_buoy(plan, from))
		since += left
	out.append(_buoy(plan, line[line.size() - 1]))
	return out


static func _buoy(plan: Island, at: Vector2) -> Race.Gate:
	# In the canal it is no wider than the water.
	var wide := 22.0
	for k in 12:
		var way := Vector2.from_angle(k * TAU / 12.0)
		while wide > 9.0 and plan.look(at.x + way.x * wide, at.y + way.y * wide, 1e9, true).x > Island.WATER_Y:
			wide -= 1.0
	return Race.Gate.new(Vector3(at.x, Island.WATER_Y, at.y), wide)


static func through_air(plan: Island, from: Vector3, hoops: Array, wide: float) -> Array[Race.Gate]:
	var out: Array[Race.Gate] = [Race.Gate.new(Vector3(from.x, plan.ground(from.x, from.y).x, from.y), 16.0)]
	var places := PackedVector3Array()
	for h: Vector3 in hoops:
		places.append(Vector3(h.x, hangs(plan, h), h.y))
	for k in places.size():
		var before := places[k - 1] if k > 0 else out[0].at
		var after := places[k + 1] if k < places.size() - 1 else places[k] * 2.0 - before
		var dir := ((places[k] - before).normalized() + (after - places[k]).normalized()).normalized()
		dir.y *= 0.5
		out.append(Race.Gate.new(places[k], wide, dir.normalized()))
	return out


## How high up a hoop is: over all that stands within reach of it.
static func hangs(plan: Island, h: Vector3) -> float:
	if h.z < 0.0:
		return Island.WATER_Y - h.z
	var top := Island.WATER_Y
	for dx: float in [-28.0, 0.0, 28.0]:
		for dz: float in [-28.0, 0.0, 28.0]:
			top = maxf(top, maxf(plan.crest(h.x + dx, h.y + dz), plan.land_y(h.x + dx, h.y + dz)))
	return top + maxf(h.z, 0.0) + (14.0 if h.z > 10.0 else 18.0)
