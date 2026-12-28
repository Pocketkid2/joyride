extends RefCounted
## Where everything is on the island. The skeleton is drawn by hand: the highway round
## it, the avenues of the city, the towns. The streets in between follow a pattern for
## every district, and the roads over the mountains look for their own way.

const Land := preload("res://tools/world/land.gd")
const Net := preload("res://tools/world/net.gd")
const Quays := preload("res://tools/world/quays.gd")

enum { WILD, DOWNTOWN, MIDTOWN, OLDTOWN, STEEP, SUBURB, VILLAS, INDUSTRY, BEACH, TOWN, FARM, TRAILERS, CABINS, PARK }
enum { GRID, LOOPS, CONTOUR, SPRAWL, NOTHING }

const RING: Array[Vector2] = [
	Vector2(0, 3560), Vector2(-900, 3480), Vector2(-1600, 3390), Vector2(-2500, 3270), Vector2(-3350, 3080), Vector2(-3950, 2500), Vector2(-4080, 1500),
	Vector2(-4020, 300), Vector2(-3960, -700), Vector2(-3700, -1650), Vector2(-3150, -2450), Vector2(-2600, -3150), Vector2(-1750, -3640),
	Vector2(-650, -3760), Vector2(450, -3560), Vector2(1350, -3360), Vector2(2300, -3500), Vector2(3150, -3280), Vector2(3700, -2550),
	Vector2(3680, -1600), Vector2(3820, -650), Vector2(3560, 380), Vector2(3700, 1300), Vector2(3780, 2150), Vector2(3420, 2920), Vector2(2650, 3340), Vector2(1800, 3470), Vector2(900, 3560)]
## Between these, going round, it stands on pillars above the city.
const RAISED: Array[Vector2] = [Vector2(3700, 1330), Vector2(-4070, 1350)]

const AVENUES: Array[Array] = [
	[Vector2(-4300, 1720), Vector2(-3700, 1680), Vector2(-2900, 1560), Vector2(-2050, 1500), Vector2(-1250, 1530), Vector2(-420, 1500), Vector2(300, 1450), Vector2(1000, 1500), Vector2(1750, 1470), Vector2(2550, 1600), Vector2(3250, 1560), Vector2(4060, 1700)],
	[Vector2(-3940, 2260), Vector2(-3350, 2330), Vector2(-2750, 2560), Vector2(-2150, 2560), Vector2(-1550, 2330), Vector2(-700, 2230), Vector2(0, 2200), Vector2(700, 2210), Vector2(1450, 2440), Vector2(2050, 2580), Vector2(2700, 2420), Vector2(3300, 2320), Vector2(4000, 2360)],
	[Vector2(-3560, 2830), Vector2(-2900, 2950), Vector2(-2050, 2930), Vector2(-1300, 2900), Vector2(-500, 2860), Vector2(150, 2850), Vector2(800, 2840), Vector2(1600, 2960), Vector2(2400, 3010), Vector2(3000, 2830), Vector2(3560, 2640)],
	[Vector2(-850, 3830), Vector2(-420, 3960), Vector2(150, 4060), Vector2(800, 4060), Vector2(1500, 3880), Vector2(2200, 3760), Vector2(2780, 3640)],
	[Vector2(-3180, 3560), Vector2(-3060, 3150), Vector2(-2980, 2700), Vector2(-3120, 2100), Vector2(-3020, 1500)],
	[Vector2(-2120, 3560), Vector2(-2060, 3150), Vector2(-2080, 2700), Vector2(-1750, 2150), Vector2(-1820, 1450)],
	[Vector2(-560, 3990), Vector2(-540, 3350), Vector2(-460, 2850), Vector2(-430, 2150), Vector2(-420, 1440)],
	[Vector2(520, 4120), Vector2(520, 3400), Vector2(560, 2850), Vector2(640, 2150), Vector2(650, 1400)],
	[Vector2(1430, 3960), Vector2(1450, 3400), Vector2(1560, 2900), Vector2(1420, 2300), Vector2(1450, 1400)],
	[Vector2(2560, 3740), Vector2(2470, 3250), Vector2(2440, 2850), Vector2(2720, 2300), Vector2(2560, 1500)],
]

## name, where, pattern, zone, angle in degrees, how far apart the streets are both ways
const DISTRICTS: Array[Array] = [
	["Sandling", Vector2(-3500, 1980), LOOPS, SUBURB, 14, 165, 88],
	["Lantern Hill", Vector2(-2350, 2080), GRID, STEEP, 22, 82, 118],
	["Tanner's Reach", Vector2(-1350, 1950), GRID, MIDTOWN, -8, 96, 150],
	["Collegegate", Vector2(120, 1850), SPRAWL, MIDTOWN, 4, 100, 130],
	["Orchard Park", Vector2(1050, 1850), GRID, OLDTOWN, 30, 78, 150],
	["Signal Hill", Vector2(2050, 2000), CONTOUR, VILLAS, 0, 92, 240],
	["Fairmeadow", Vector2(3200, 1980), LOOPS, SUBURB, -20, 170, 84],
	["Wrenfield", Vector2(-3450, 2640), LOOPS, SUBURB, 60, 160, 86],
	["Copper Row", Vector2(-2500, 2760), GRID, OLDTOWN, 38, 76, 128],
	["Ropewalk", Vector2(-1500, 2640), SPRAWL, INDUSTRY, 20, 120, 170],
	["Exchange", Vector2(50, 2530), GRID, DOWNTOWN, 7, 92, 128],
	["Merchant Square", Vector2(1080, 2560), GRID, MIDTOWN, -14, 88, 140],
	["Linden", Vector2(2000, 2790), SPRAWL, SUBURB, 25, 84, 170],
	["Eastlea", Vector2(3150, 2620), LOOPS, SUBURB, 8, 165, 86],
	["Shingle End", Vector2(-3300, 3180), SPRAWL, BEACH, -10, 78, 120],
	["Old Harbour", Vector2(-2500, 3120), SPRAWL, OLDTOWN, 12, 72, 112],
	["Drydock", Vector2(-1650, 3150), GRID, INDUSTRY, -14, 150, 210],
	["Quayside", Vector2(-900, 3150), GRID, MIDTOWN, 12, 92, 130],
	["Tallmast", Vector2(20, 3180), GRID, DOWNTOWN, 7, 90, 126],
	["Glasshouse", Vector2(1000, 3180), GRID, DOWNTOWN, -4, 96, 134],
	["Milliner's", Vector2(1950, 3230), GRID, OLDTOWN, 18, 80, 136],
	["Larkrise", Vector2(2850, 3120), LOOPS, SUBURB, 40, 160, 84],
	["Container Port", Vector2(-2550, 3480), GRID, INDUSTRY, -8, 170, 240],
	["Fishmarket", Vector2(-880, 3680), GRID, INDUSTRY, 4, 110, 170],
	["Promenade", Vector2(0, 3780), GRID, BEACH, 6, 78, 120],
	["Palm Row", Vector2(1000, 3790), GRID, BEACH, -8, 74, 116],
	["Tidewater", Vector2(2000, 3620), SPRAWL, BEACH, -18, 76, 130],
	["Point Loam", Vector2(3000, 3450), SPRAWL, BEACH, -30, 80, 130],
	["Westering Heights", Vector2(-2500, 1150), CONTOUR, VILLAS, 0, 88, 230],
	["Canyon Heights", Vector2(-1300, 1100), CONTOUR, VILLAS, 0, 88, 230],
	["Belvedere", Vector2(100, 1050), CONTOUR, VILLAS, 0, 86, 230],
	["Highgarden", Vector2(1200, 1080), CONTOUR, VILLAS, 0, 88, 230],
	["Upper Lea", Vector2(2350, 1200), CONTOUR, SUBURB, 0, 92, 230],
]

## name, middle, radius, pattern, zone, angle, streets apart both ways, the main street
const TOWNS: Array[Array] = [
	["Kelder Point", Vector2(-4330, -420), 520, GRID, BEACH, 84, 80, 128, [Vector2(-3500, -330), Vector2(-3960, -400), Vector2(-4420, -470)]],
	["Hollin", Vector2(-620, -1720), 430, CONTOUR, CABINS, 0, 88, 200, [Vector2(-1000, -1640), Vector2(-620, -1720), Vector2(-250, -1690)]],
	["Cinder Flats", Vector2(-1950, -3250), 430, GRID, TRAILERS, 30, 84, 150, [Vector2(-1700, -3950), Vector2(-1850, -3580), Vector2(-1950, -3250), Vector2(-2050, -2850)]],
	["Gannet Cove", Vector2(520, -3700), 620, SPRAWL, TOWN, 10, 80, 120, [Vector2(520, -4050), Vector2(500, -3560), Vector2(480, -3050)]],
	["Larkhaven", Vector2(2950, -3000), 560, LOOPS, SUBURB, 20, 160, 88, [Vector2(3350, -3650), Vector2(3080, -3300), Vector2(2900, -2950), Vector2(2650, -2550)]],
	["Fallow", Vector2(2950, -520), 480, GRID, TOWN, 6, 90, 140, [Vector2(2200, -560), Vector2(2750, -520), Vector2(3300, -500), Vector2(3850, -430), Vector2(4300, -380)]],
	["Saltpan", Vector2(3750, 760), 480, SPRAWL, TOWN, 0, 82, 130, [Vector2(3180, 620), Vector2(3600, 760), Vector2(4000, 860)]],
]

## Roads that find their own way: from, to, kind.
const ROUTES: Array[Array] = [
	[Vector2(-1820, 1450), Vector2(-1000, -1640), 5], [Vector2(480, -3050), Vector2(-250, -1690), 5],
	[Vector2(1450, 1400), Vector2(2200, -560), 5], [Vector2(-250, -1690), Vector2(2200, -560), 5],
	[Vector2(-3500, -330), Vector2(-1000, -1640), 5], [Vector2(-2050, -2850), Vector2(-1000, -1640), 5],
	[Vector2(2650, -2550), Vector2(2750, -520), 5], [Vector2(480, -3050), Vector2(2650, -2550), 5],
	[Vector2(650, 1400), Vector2(-620, -1720), 5], [Vector2(3180, 620), Vector2(2560, 1500), 5], [Vector2(3180, 620), Vector2(2750, -520), 5],
	[Vector2(-3500, -330), Vector2(-3020, 1500), 5], [Vector2(-3020, 1500), Vector2(-1500, 250), 5], [Vector2(-3500, -330), Vector2(-2050, -2850), 5],
	# Between the farms
	[Vector2(-3500, -330), Vector2(-2700, -900), 5], [Vector2(-2700, -900), Vector2(-3150, -1900), 5], [Vector2(-3500, -330), Vector2(-2450, 300), 5], [Vector2(-3800, 747), Vector2(-2450, 300), 5],
	[Vector2(-3800, 747), Vector2(-4330, -420), 5], [Vector2(-3900, 1699), Vector2(-3800, 747), 5], [Vector2(-2450, 300), Vector2(-1820, 1450), 5],
	[Vector2(-1200, -2900), Vector2(520, -3300), 5], [Vector2(-1200, -2900), Vector2(-1950, -3250), 5], [Vector2(480, -3050), Vector2(1500, -2650), 5], [Vector2(1500, -2650), Vector2(2650, -2550), 5], [Vector2(-1850, -3580), Vector2(500, -3900), 5],
	[Vector2(500, -3900), Vector2(3000, -3650), 5], [Vector2(3000, -3650), Vector2(4150, -2550), 5], [Vector2(4150, -2550), Vector2(4300, -380), 5], [Vector2(4300, -380), Vector2(4000, 860), 5], [Vector2(4150, -2550), Vector2(2900, -2950), 5],
	[Vector2(2750, -520), Vector2(3200, -1700), 5], [Vector2(3200, -1700), Vector2(4200, -1600), 5], [Vector2(2200, -560), Vector2(2150, 500), 5], [Vector2(2150, 500), Vector2(3180, 620), 5], [Vector2(2150, 500), Vector2(1450, 1400), 5], [Vector2(3180, 620), Vector2(3250, 1560), 5],
	[Vector2(-2050, -2850), Vector2(-2750, -2350), 5], [Vector2(-2750, -2350), Vector2(-3150, -1900), 5],
	[Vector2(650, 1400), Vector2(-250, -1690), 5, 2.5], [Vector2(-250, -1690), Vector2(1500, -2650), 5, 2.5],
	[Vector2(1450, 1400), Vector2(900, -900), 6], [Vector2(-2200, -500), Vector2(-2900, 700), 6], [Vector2(1300, -2300), Vector2(900, -900), 6],
	[Vector2(-2800, -1700), Vector2(-1700, -2300), 6], [Vector2(1900, -1500), Vector2(2700, -1500), 6], [Vector2(300, -400), Vector2(900, -900), 6],
]

var land: Land
var net: Net
var quays := Quays.new()
var ring := PackedVector2Array()
var ring_at := PackedFloat64Array() ## metres along it
var ring_long := 0.0
var region := PackedInt32Array() ## 640 x 640: which district a place is in, -1 for none
var districts: Array[Array] = []
var exits: Array[Dictionary] = []
var rounds: Array[Array] = [] ## what the loops of ramps lie round: a line from the first place to the second, and how far beside it they are
var pier_ends: Array[Vector2] = []
var _rng := RandomNumberGenerator.new()
var _bend := FastNoiseLite.new()
const M := 640
const HALF := 5120.0


func _init(p_land: Land, p_seed: int) -> void:
	land = p_land
	net = Net.new()
	_rng.seed = p_seed
	_bend.seed = p_seed + 5
	_bend.frequency = 1.0 / 620.0
	_bend.fractal_octaves = 2
	ring = Net.smooth(PackedVector2Array(RING), 16.0, true)
	for k in ring.size():
		ring_at.append(ring_long)
		ring_long += ring[k].distance_to(ring[(k + 1) % ring.size()])
	for a in AVENUES:
		var line := Net.smooth(PackedVector2Array(a), 15.0)
		if a == AVENUES[0]: # it comes from the airport
			while line[0].x < land.fields.ROAD[-1].x + 14.0:
				line.remove_at(0)
			line = Net.smooth(PackedVector2Array(land.fields.ROAD), 15.0) + line
		net.lay(line, Net.AVENUE, 60.0, 0.0, net.add_node(line[0]))
	for t in TOWNS:
		net.lay(Net.smooth(PackedVector2Array(t[8]), 15.0), Net.RURAL, 60.0, 0.0, net.add_node(t[8][0]))
	_say("skeleton")
	for r in ROUTES:
		var before := net.edges.size()
		_route(r[0], r[1], r[2], r[3] if r.size() > 3 else 0.72)
		if net.edges.size() == before:
			print("  nothing new from ", r[0], " to ", r[1])
	_ways_to_strips()
	_say("mountain roads")
	_highway()
	_say("highway")
	_find_regions()
	_fill()
	_say("streets")
	_piers()
	net.tidy(42.0)
	net.finish_ends()
	net.mend()
	net.one_kind()
	_keep_dry()
	net.one_kind()
	_say("done")


func _say(what: String) -> void:
	var l := 0.0
	var n := 0
	for e in net.edges:
		if not e.gone:
			l += e.length()
			n += 1
	print("  %s: %d roads, %.0f km" % [what, n, l / 1000.0])


## A track from every airstrip to the road that is nearest, or to one far down below.
func _ways_to_strips() -> void:
	for s in land.fields.strips:
		var gate: Vector2 = land.fields.gate_of(s)
		var near := net.nearest(gate, 340.0)
		if near == Vector2.INF or absf(land.height(near.x, near.y) - s.y) > near.distance_to(gate) * 0.09:
			_route(Vector2(900, -900), gate, Net.TRACK)
			print("  a long way to ", s.name)
			continue
		var way := (near - gate).normalized()
		var pts := PackedVector2Array([gate])
		for k in range(1, 6):
			pts.append(gate.lerp(near, k / 5.0))
		pts.append(near + way * 7.0)
		if net.lay(Net.smooth(pts, 14.0), Net.TRACK, 20.0, 10.0, net.add_node(gate)).is_empty():
			print("  no way to ", s.name, ": ", net.why)


# ------------------------------------------------------------ the highway

func ring_place(s: float) -> Vector2:
	s = fposmod(s, ring_long)
	var k := ring_at.bsearch(s, false) - 1
	var q := ring[(k + 1) % ring.size()]
	return ring[k].lerp(q, (s - ring_at[k]) / ring[k].distance_to(q))


func ring_way(s: float) -> Vector2:
	return (ring_place(s + 6.0) - ring_place(s - 6.0)).normalized()


func ring_near(p: Vector2) -> float:
	var best := 0
	for k in ring.size():
		if ring[k].distance_squared_to(p) < ring[best].distance_squared_to(p):
			best = k
	var out := ring_at[best]
	for step: float in [4.0, 1.0, 0.25]:
		for tries in 12:
			if ring_place(out + step).distance_to(p) < ring_place(out).distance_to(p):
				out += step
			elif ring_place(out - step).distance_to(p) < ring_place(out).distance_to(p):
				out -= step
	return fposmod(out, ring_long)


## 0 on the ground .. 1 on pillars.
func raised(s: float) -> float:
	var from := ring_near(RAISED[0])
	var to := ring_near(RAISED[1])
	var a := fposmod(s - from, ring_long)
	var most := fposmod(to - from, ring_long)
	if a > most:
		return smoothstep(-260.0, 0.0, -minf(a - most, ring_long - a))
	return 1.0


## To the right of a way, seen from above with the south at the bottom.
static func right(t: Vector2) -> Vector2:
	return Vector2(-t.y, t.x)


func _side(s: float, off: float) -> Vector2:
	return ring_place(s) + right(ring_way(s)) * off


func _highway() -> void:
	# Every avenue or country road that crosses it gets an exit, if there is room.
	var found: Array[Dictionary] = []
	for e: Net.Edge in net.edges.duplicate():
		if e.gone or e.cls not in [Net.AVENUE, Net.RURAL]:
			continue
		for k in ring.size():
			for m in e.pts.size() - 1:
				var x: Variant = Geometry2D.segment_intersects_segment(ring[k], ring[(k + 1) % ring.size()], e.pts[m], e.pts[m + 1])
				if x != null and absf((e.pts[m + 1] - e.pts[m]).normalized().dot(ring_way(ring_at[k]))) < 0.75:
					found.append({"s": ring_at[k] + ring[k].distance_to(x), "at": x, "wide": e.cls == Net.AVENUE})
	found.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.s < b.s)
	for f in found:
		if exits.is_empty() or f.s - exits[-1].s > 700.0 and f.s - exits[0].s < ring_long - 700.0:
			exits.append(f)
	print("  %d roads cross the highway, %d have an exit" % [found.size(), exits.size()])
	var cuts := [[], []] # metres along the ring and the node, for each way round
	var loops := 0
	for x in exits:
		# Where land is dear both ramps of a side share one of its two corners, one of them in
		# a loop, and houses can stand right beside the freeway in the other.
		x.loops = x.wide and raised(x.s) == 1.0 and Land.city(x.at.x, x.at.y) == 1.0 and absf(x.at.x) < 3300.0
		loops += int(x.loops)
		for way: int in [0, 1]:
			var sign := 1.0 if way == 0 else -1.0
			if x.loops:
				_with_loop(x, sign, cuts[way])
			else:
				_plain_exit(x, sign, cuts[way])
	print("  %d of them with loops" % loops)
	for way: int in [0, 1]:
		var sign := 1.0 if way == 0 else -1.0
		# It also changes from the ground to pillars at a node.
		for q in RAISED:
			for more: float in [-265.0, 265.0]:
				var s := fposmod(ring_near(q) + more, ring_long)
				var free := true
				for c: Array in cuts[way]:
					free = free and absf(c[0] - s) > 60.0
				if free and raised(s) < 0.01:
					cuts[way].append([s, net.add_node(_side(s, sign * 8.0))])
		cuts[way].sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
		var n: int = cuts[way].size()
		for k in n:
			var a: Array = cuts[way][k]
			var b: Array = cuts[way][(k + 1) % n]
			var long := fposmod(b[0] - a[0], ring_long)
			var pts := PackedVector2Array()
			var many := maxi(roundi(long / 14.0), 2)
			for m in many + 1:
				pts.append(_side(a[0] + long * m / many, sign * 8.0))
			if way == 1:
				pts.reverse()
			net.add_edge(a[1] if way == 0 else b[1], b[1] if way == 0 else a[1], Net.HIGHWAY, pts, raised(a[0] + long * 0.5) > 0.5)


const STRAIGHT := 30.0 ## metres a ramp runs straight before it meets a street
const CURL := 25.0 ## the radius of a loop
const ENDS := 7.5 ## and so far further out than the lane beside the highway it ends

## A place beside one half of the highway: `u` metres on in the direction one drives there,
## and `off` to the right of its middle.
func _by(s: float, sign: float, u: float, off: float) -> Vector2:
	return _side(s + sign * u, sign * (8.0 + off))


## Off before the street, and on again behind it. Both ramps meet it in one crossing.
func _plain_exit(x: Dictionary, sign: float, cuts: Array) -> void:
	var j := _crossing_beside(x.s, sign * 45.0)
	if j < 0:
		return
	var mid := ring_near(net.nodes[j]) # not quite the crossing if that is a slanting one
	var far := 330.0
	var off := (net.nodes[j] - ring_place(mid)).dot(right(ring_way(mid))) * sign - 8.0
	for part: float in [-1.0, 1.0]:
		_lay_ramp(mid, sign, part, far, off, j, cuts)


## A ramp between the highway, `far` metres before (part -1) or behind (1) the crossing `j`
## with a street, and that crossing.
func _lay_ramp(mid: float, sign: float, part: float, far: float, off: float, j: int, cuts: Array) -> void:
	var pts := PackedVector2Array()
	var veers := Gore.TAPER + Gore.ALONG
	var u := 0.0
	while u < far - 2.0:
		var o := Gore.opens(u) + (off - Gore.BESIDE) * Gore.eased((u - veers) / (far - STRAIGHT - veers))
		pts.append(_by(mid, sign, part * (far - u), o))
		u += 5.0
	var n := net.add_node(_by(mid, sign, part * far, 0.0))
	pts.append(net.nodes[j])
	cuts.append([fposmod(mid + sign * part * far, ring_long), n])
	if part > 0.0:
		pts.reverse()
	net.add_edge(n if part < 0.0 else j, j if part < 0.0 else n, Net.RAMP, pts)


## Half a clover leaf: both ramps lie before the street. The one that leaves goes round the
## outside, and the one that joins turns about in a loop and passes over the street.
func _with_loop(x: Dictionary, sign: float, cuts: Array) -> void:
	var inner := Gore.BESIDE + ENDS + CURL * 2.0
	var a := _crossing_beside(x.s, sign * (8.0 + inner))
	var b := _crossing_beside(x.s, sign * (8.0 + inner + 30.0))
	if a < 0 or b < 0 or a == b:
		_plain_exit(x, sign, cuts)
		return
	var mid := ring_near(net.nodes[b])
	_lay_ramp(mid, sign, -1.0, 365.0, (net.nodes[b] - ring_place(mid)).dot(right(ring_way(mid))) * sign - 8.0, b, cuts)
	mid = ring_near(net.nodes[a])
	var off := (net.nodes[a] - ring_place(mid)).dot(right(ring_way(mid))) * sign - 8.0
	var curl := (off - Gore.BESIDE - ENDS) * 0.5
	var pts := PackedVector2Array([net.nodes[a]])
	rounds.append([_by(mid, sign, -STRAIGHT - 4.0, off - curl), _by(mid, sign, -6.0, off - curl), curl])
	var u := -8.0
	while u > -STRAIGHT - 4.0:
		pts.append(_by(mid, sign, u, off))
		u -= 5.0
	for k in range(1, 21): # round to the right
		var t := PI * k / 20.0
		pts.append(_by(mid, sign, -STRAIGHT - 4.0 - curl * sin(t), off - curl + curl * cos(t)))
	u = 5.0
	const MEETS := 62.0
	var far := MEETS + Gore.ALONG + Gore.TAPER
	while u < far - 2.0:
		var o := Gore.opens(far - u) + ENDS * (1.0 - Gore.eased(u / MEETS))
		pts.append(_by(mid, sign, -STRAIGHT - 4.0 + u, o))
		u += 5.0
	var n := net.add_node(_by(mid, sign, -STRAIGHT - 4.0 + far, 0.0))
	pts.append(net.nodes[n])
	cuts.append([fposmod(mid + sign * (far - STRAIGHT - 4.0), ring_long), n])
	net.add_edge(a, n, Net.RAMP, pts)
	# In the other corner a street along the freeway, across from the loop.
	pts = PackedVector2Array([net.nodes[a]])
	for k in range(1, 28):
		pts.append(_by(mid, sign, k * 14.0, off))
	net.lay(pts, Net.STREET, 90.0, 30.0, a)


## The crossing on the road that passes the highway, so far to its side.
func _crossing_beside(s: float, off: float) -> int:
	var best := -1
	var p := _side(s, off)
	var a := _side(s - 60.0, off)
	var b := _side(s + 60.0, off)
	var least := 1e9
	var hit: Net.Edge = null
	var seg := 0
	var at := Vector2.ZERO
	for e in net.edges:
		if e.gone or e.cls not in [Net.AVENUE, Net.RURAL]:
			continue
		for k in e.pts.size() - 1:
			var x: Variant = Geometry2D.segment_intersects_segment(a, b, e.pts[k], e.pts[k + 1])
			if x != null and p.distance_to(x) < least:
				least = p.distance_to(x)
				hit = e
				seg = k
				at = x
	if hit == null:
		return -1
	best = net.near_node(at, 20.0)
	if best >= 0 and (hit.a == best or hit.b == best) and net.at_node[best].size() <= 2:
		return best
	return net.split(hit, seg, at)


# ------------------------------------------------------------ over the mountains

const G := 320 ## squares of 32 m
var _steps := PackedInt32Array()
var _step_long := PackedFloat32Array()
var _tall := PackedFloat32Array()
var _rough := PackedFloat32Array() ## what makes it harder to build there; below 0 it is impossible

func _route(from: Vector2, to: Vector2, cls: int, again := 0.72) -> void:
	var road := PackedByteArray() # where there is a road already it costs next to nothing
	road.resize(G * G)
	for e in net.edges:
		if not e.gone:
			var l := e.length()
			var s := 0.0
			while s <= l:
				var p := (e.place(s) + Vector2(HALF, HALF)) / 32.0
				road[clampi(int(p.y), 0, G - 1) * G + clampi(int(p.x), 0, G - 1)] = 1
				s += 12.0
	if _tall.is_empty():
		_survey()
	var a := Vector2i((from + Vector2(HALF, HALF)) / 32.0)
	var b := Vector2i((to + Vector2(HALF, HALF)) / 32.0)
	var goal := b.y * G + b.x
	var cost := PackedFloat32Array()
	cost.resize(G * G)
	cost.fill(1e12)
	var came := PackedInt32Array()
	came.resize(G * G)
	came.fill(-1)
	# Squares to look at next, sorted into buckets by what the whole way might cost.
	var queue: Array[PackedInt32Array] = []
	cost[a.y * G + a.x] = 0.0
	queue.append(PackedInt32Array([a.y * G + a.x]))
	var steep := 0.115 if cls == Net.RURAL else 0.2
	var at := 0
	var done := PackedByteArray()
	done.resize(G * G)
	var many := _steps.size()
	while at < queue.size() and done[goal] == 0:
		var now_open := queue[at]
		queue[at] = PackedInt32Array()
		if now_open.is_empty():
			at += 1
			continue
		for k in now_open:
			if done[k] == 1:
				continue
			done[k] = 1
			var y := _tall[k]
			var before := Vector2(k % G - came[k] % G, k / G - came[k] / G).normalized() if came[k] >= 0 else Vector2.ZERO
			var so_far := cost[k]
			for d in many:
				var m := k + _steps[d]
				var rough := _rough[m]
				if done[m] == 1 or rough < 0.0:
					continue
				var long := _step_long[d]
				var each := again
				if road[m] == 0 or road[k] == 0:
					var g := absf(_tall[m] - y) / long / steep
					each = 1.0 + 2.2 * g * g + rough
					if g > 1.0:
						each += 60.0 * (g - 1.0)
				# No turning back on one's heels: a bend in the mountains needs room.
				var bend := before.dot(Vector2(m % G - k % G, m / G - k / G).normalized()) if before != Vector2.ZERO else 1.0
				if bend < -0.1 and road[k] == 0:
					continue
				var now := so_far + long * each + (0.0 if bend > 0.9 else 14.0 * (1.0 - bend))
				if now < cost[m]:
					cost[m] = now
					came[m] = k
					var left := Vector2(m % G - b.x, m / G - b.y).length() * 32.0 * 0.72
					var slot := maxi(int((now + left) / 12.0), at)
					while queue.size() <= slot:
						queue.append(PackedInt32Array())
					queue[slot].append(m)
	var way := PackedInt32Array()
	var k := goal
	while k >= 0:
		way.append(k)
		k = came[k]
	way.reverse()
	if way.size() < 2:
		print("  no way from ", from, " to ", to)
		return
	# Lay only what is not there already, a little into the road at both ends.
	var part := PackedVector2Array()
	for m in way.size():
		var p := Vector2(way[m] % G, way[m] / G) * 32.0 - Vector2(HALF - 16.0, HALF - 16.0)
		if m == 0:
			p = from
		elif m == way.size() - 1:
			p = to
		if road[way[m]] == 1:
			if part.size() > 1:
				_lay_route(part, p, cls)
			part = PackedVector2Array([p])
		else:
			part.append(p)
	if part.size() > 1:
		_lay_route(part, part[-1], cls)


func _lay_route(part: PackedVector2Array, last: Vector2, cls: int) -> void:
	var raw := part.duplicate()
	if raw[-1] != last:
		raw.append(last)
	for tries in 2: # round the corners
		var out := PackedVector2Array([raw[0]])
		for k in raw.size() - 1:
			out.append(raw[k].lerp(raw[k + 1], 0.28))
			out.append(raw[k].lerp(raw[k + 1], 0.72))
		out.append(raw[-1])
		raw = out
	raw = _spread(raw, 34.0 if cls == Net.RURAL else 24.0)
	# Both ends get a proper junction, not just wherever the way happens to end.
	if Net._long(raw) < 170.0:
		return
	var a := net.doorway(raw[0], raw[mini(6, raw.size() - 1)], 190.0)
	var b := net.doorway(raw[-1], raw[maxi(raw.size() - 7, 0)], 190.0)
	if a < 0 and b < 0 or a == b:
		print("  not laid: ", raw[0], " to ", raw[-1])
		return
	if a >= 0:
		while raw.size() > 3 and (raw[0].distance_to(net.nodes[a]) < 60.0 or raw[0].distance_to(raw[2]) > raw[2].distance_to(net.nodes[a])):
			raw.remove_at(0)
		raw.insert(0, net.nodes[a])
	if b >= 0:
		while raw.size() > 3 and (raw[-1].distance_to(net.nodes[b]) < 60.0 or raw[-1].distance_to(raw[-3]) > raw[-3].distance_to(net.nodes[b])):
			raw.remove_at(raw.size() - 1)
		raw.append(net.nodes[b])
		raw.append(net.nodes[b] + (net.nodes[b] - raw[-3]).normalized() * 6.0)
	var made := net.lay(Net.smooth(raw, 14.0), cls, 90.0, 14.0, a if a >= 0 else net.add_node(raw[0]))
	if made.is_empty():
		print("  not laid: ", raw[0], " to ", raw[-1], ", ", raw.size())


## Where a road winds up a mountain it must not come too close to itself: its bends
## are pushed apart until there is room between them.
static func _spread(raw: PackedVector2Array, room: float) -> PackedVector2Array:
	var pts := Net.smooth(raw, 12.0)
	var i := 1
	while i < pts.size() - 6: # knots are cut out
		for j in range(mini(i + 26, pts.size() - 2), i + 4, -1):
			if pts[i].distance_to(pts[j]) < 17.0:
				pts = pts.slice(0, i + 1) + pts.slice(j)
				break
		i += 1
	pts = Net.smooth(pts, 12.0)
	var n := pts.size()
	for tries in 90:
		var push := PackedVector2Array()
		push.resize(n)
		for m in range(2, n - 2):
			for j in range(m + 4, mini(m + 34, n - 2)):
				var d := pts[j] - pts[m]
				var l := d.length()
				# Those only a little further on are a bend, which may be as tight as a
				# half circle with that much room in it.
				var want := minf(room, (j - m) * 12.0 * 0.6)
				if l < want:
					var by := d / maxf(l, 0.5) * (want - l) * 0.22
					push[m] -= by
					push[j] += by
		var most := 0.0
		for m in range(2, n - 2):
			var step := push[m].limit_length(3.0)
			most = maxf(most, step.length())
			pts[m] += step
		for m in range(2, n - 2):
			pts[m] = pts[m].lerp((pts[m - 1] + pts[m + 1]) * 0.5, 0.25 if most > 0.4 else 0.08)
		if most < 0.4:
			break
	return pts


func region_like_city(p: Vector2) -> bool:
	return p.y > 1350.0 and absf(p.x) < 3900.0


func _height(c: Vector2i) -> float:
	return land.h[mini(c.y * 2 + 1, 640) * 641 + mini(c.x * 2 + 1, 640)]


## What every square of 32 m is like, once and for all.
func _survey() -> void:
	for x in range(-3, 4):
		for y in range(-3, 4):
			var n := absi(x) + absi(y)
			if n > 0 and (absi(x) <= 1 and absi(y) <= 1 or n == 3 and x != 0 and y != 0 or n == 5):
				_steps.append(y * G + x)
				_step_long.append(Vector2(x, y).length() * 32.0)
	_tall.resize(G * G)
	_rough.resize(G * G)
	for k in G * G:
		var c := Vector2i(k % G, k / G)
		_tall[k] = _height(c)
		var p := Vector2(c) * 32.0 - Vector2(HALF - 16.0, HALF - 16.0)
		if c.x < 4 or c.y < 4 or c.x >= G - 4 or c.y >= G - 4 or land.inland(p.x, p.y) < 70.0 or land.fields.blocks(p):
			_rough[k] = -1.0
			continue
		var off := 1e9
		for m in range(0, ring.size(), 3):
			off = minf(off, ring[m].distance_squared_to(p))
		# Cutting across a steep hillside means moving a lot of earth.
		_rough[k] = maxf(land.slope(p.x, p.y, 24.0).length() - 0.3, 0.0) * 9.0 + (8.0 if region_like_city(p) else 0.0) + (5.0 if off < 110.0 * 110.0 else 0.0)


# ------------------------------------------------------------ districts

func cell(p: Vector2) -> int:
	return clampi(int((p.y + HALF) / 16.0), 0, M - 1) * M + clampi(int((p.x + HALF) / 16.0), 0, M - 1)


func district_at(p: Vector2) -> int:
	return region[cell(p)]


func in_city(p: Vector2) -> bool:
	if absf(p.x) > 4050.0 or land.inland(p.x, p.y) < 38.0 or land.fields.takes(p, 20.0):
		return false
	return p.y > 1500.0 - 760.0 * (1.0 - smoothstep(2300.0, 2900.0, absf(p.x + 100.0)))


## The avenues cut the city into pieces, and every piece goes to the district whose
## name lies nearest.
func _find_regions() -> void:
	districts = DISTRICTS.duplicate()
	region.resize(M * M)
	region.fill(-1)
	var wall := PackedByteArray()
	wall.resize(M * M)
	for e in net.edges:
		if e.gone or e.cls != Net.AVENUE:
			continue
		var l := e.length()
		var s := 0.0
		while s < l:
			var c := cell(e.place(s))
			wall[c] = 1
			wall[c + 1] = 1
			s += 6.0
	var done := PackedByteArray()
	done.resize(M * M)
	for start in M * M:
		var p := Vector2(start % M, start / M) * 16.0 - Vector2(HALF - 8.0, HALF - 8.0)
		if done[start] == 1 or wall[start] == 1 or not in_city(p):
			continue
		var all := PackedInt32Array()
		var open := PackedInt32Array([start])
		done[start] = 1
		var mid := Vector2.ZERO
		while not open.is_empty():
			var k := open[open.size() - 1]
			open.remove_at(open.size() - 1)
			all.append(k)
			mid += Vector2(k % M, k / M) * 16.0 - Vector2(HALF - 8.0, HALF - 8.0)
			for q: int in [k - 1, k + 1, k - M, k + M]:
				if q >= 0 and q < M * M and done[q] == 0 and wall[q] == 0 and in_city(Vector2(q % M, q / M) * 16.0 - Vector2(HALF - 8.0, HALF - 8.0)):
					done[q] = 1
					open.append(q)
		mid /= all.size()
		if all.size() < 60:
			continue
		# A piece with several names in it is shared out among them.
		var here := PackedInt32Array()
		var mine := {}
		for k in all:
			mine[k] = true
		for d in DISTRICTS.size():
			if mine.has(cell(DISTRICTS[d][1])):
				here.append(d)
		for k in all:
			var at := Vector2(k % M, k / M) * 16.0 - Vector2(HALF - 8.0, HALF - 8.0)
			var from := at if here.size() > 0 else mid
			var best := -1
			for d in (here if here.size() > 0 else PackedInt32Array(range(DISTRICTS.size()))):
				if best < 0 or DISTRICTS[d][1].distance_squared_to(from) < DISTRICTS[best][1].distance_squared_to(from):
					best = d
			region[k] = best
	for t in TOWNS:
		districts.append(t)
		var c := districts.size() - 1
		for k in M * M:
			var p := Vector2(k % M, k / M) * 16.0 - Vector2(HALF - 8.0, HALF - 8.0)
			if region[k] < 0 and p.distance_to(t[1]) < t[2] * (1.0 + 0.3 * _bend.get_noise_2d(p.x * 2.0, p.y * 2.0)) and land.inland(p.x, p.y) > 38.0:
				region[k] = c


func _fill() -> void:
	_shore()
	_say("shore")
	for d in districts.size():
		var town := d >= DISTRICTS.size()
		var spec := districts[d]
		var shift := 1 if town else 0
		var pattern: int = spec[2 + shift]
		var angle := deg_to_rad(spec[4 + shift])
		var a: float = spec[5 + shift]
		var b: float = spec[6 + shift]
		var lo := Vector2(1e9, 1e9)
		var hi := -lo
		for k in M * M:
			if region[k] == d:
				var p := Vector2(k % M, k / M) * 16.0 - Vector2(HALF - 8.0, HALF - 8.0)
				lo = lo.min(p)
				hi = hi.max(p)
		if lo.x > hi.x:
			print("  nothing left for ", spec[0])
			continue
		net.why = {}
		_rng.seed = hash(spec[0]) # what is changed in one of them leaves the others as they are
		var had := net.edges.size()
		var cls: int = Net.STREET if spec[3 + shift] in [DOWNTOWN, MIDTOWN, OLDTOWN, STEEP, INDUSTRY, BEACH, TOWN] else Net.LANE
		match pattern:
			GRID:
				_lattice(d, lo, hi, angle, a, b, cls, 0.0, 60.0)
			SPRAWL:
				_lattice(d, lo, hi, angle, a, b, cls, 58.0, 60.0)
			LOOPS:
				var wind := func(p: Vector2) -> Vector2: return Vector2.from_angle(angle + 1.5 * _bend.get_noise_2d(p.x * 1.15, p.y * 1.15))
				_streams(d, lo, hi, wind, a, cls)
				_branches(d, cls, b, 0.26)
				_streams(d, lo, hi, wind, a * 0.66, cls) # what is still empty
				_streams(d, lo, hi, func(p: Vector2) -> Vector2: return right(wind.call(p)), a * 0.6, cls)
			CONTOUR:
				_climbers(d, 250.0, cls)
				_streams(d, lo, hi, _level.bind(angle), a, cls)
				_branches(d, cls, b, 0.65)
				_streams(d, lo, hi, func(p: Vector2) -> Vector2: return right(_level(p, 0.0)), a * 1.05, cls)
		var new := 0.0
		for k in range(had, net.edges.size()):
			if not net.edges[k].gone and net.edges[k].region == d:
				new += net.edges[k].length()
		var area := region.count(d) * 256.0 / 1e6
		print("  %-18s %.2f km2  %4.1f km  %4.1f per km2  %s" % [spec[0], area, new / 1000.0, new / 1000.0 / area, net.why])


## Along the hillside; where it is flat, wherever the wind blows.
func _level(p: Vector2, _angle: float) -> Vector2:
	var up := land.slope(p.x, p.y, 70.0)
	var t := right(up) if up.length() > 0.0001 else Vector2.RIGHT
	var free := Vector2.from_angle(1.8 * _bend.get_noise_2d(p.x, p.y))
	if t.dot(free) < 0.0:
		t = -t
	return (t.normalized() * clampf(up.length() / 0.06, 0.0, 1.0) + free * 0.35).normalized()


func _inside(d: int, p: Vector2) -> bool:
	return region[cell(p)] == d


func _bent(p: Vector2, much: float) -> Vector2:
	return p if much == 0.0 else p + Vector2(_bend.get_noise_2d(p.x * 1.6, p.y * 1.6), _bend.get_noise_2d(p.x * 1.6 + 5000.0, p.y * 1.6)) * much


func _lattice(d: int, lo: Vector2, hi: Vector2, angle: float, a: float, b: float, cls: int, much: float, dead: float) -> void:
	var mid := (lo + hi) * 0.5
	var reach := (hi - lo).length() * 0.5 + 60.0
	for family in 2:
		var t := Vector2.from_angle(angle + PI * 0.5 * family)
		var n := right(t)
		var sep := a if family == 0 else b
		var off := -floorf(reach / sep) * sep
		while off < reach:
			var run := PackedVector2Array()
			var s := -reach
			while s < reach:
				var p := _bent(mid + n * off + t * s, much)
				if _inside(d, p):
					if run.is_empty(): # from beyond the road that bounds it
						for back: float in [44.0, 30.0, 15.0]:
							run.append(_bent(mid + n * off + t * (s - back), much))
					run.append(p)
				elif not run.is_empty():
					for on: float in [0.0, 14.0, 28.0]:
						run.append(_bent(mid + n * off + t * (s + on), much))
					if run.size() > 8:
						net.lay(run, cls, dead, 36.0, -1, d)
					run = PackedVector2Array()
				s += 14.0
			off += sep * (_rng.randf_range(0.86, 1.16) if much > 0.0 else _rng.randf_range(0.95, 1.05))


## Streets that follow a field of directions, evenly apart.
func _streams(d: int, lo: Vector2, hi: Vector2, field: Callable, sep: float, cls: int) -> void:
	var taken := {} # square of `sep` / 2 -> points of the streets so far
	var put := func(p: Vector2, id: int) -> void:
		var c := Vector2i((p / 60.0).floor())
		if not taken.has(c):
			taken[c] = []
		taken[c].append([p, id])
	var off := func(p: Vector2, id: int, most: float) -> float:
		var best := most
		var r := ceili(most / 60.0)
		var c := Vector2i((p / 60.0).floor())
		for x in range(-r, r + 1):
			for y in range(-r, r + 1):
				for q: Array in taken.get(c + Vector2i(x, y), []):
					if q[1] != id:
						best = minf(best, p.distance_to(q[0]))
		return best
	var starts: Array[Vector2] = []
	var y := lo.y
	while y < hi.y:
		var x := lo.x
		while x < hi.x:
			starts.append(Vector2(x, y) + Vector2(_rng.randf_range(-20, 20), _rng.randf_range(-20, 20)))
			x += 46.0
		y += 46.0
	starts.sort_custom(func(p: Vector2, q: Vector2) -> bool: return hash(p) < hash(q))
	var id := 0
	for p0 in starts:
		if not _inside(d, p0) or off.call(p0, -1, sep) < sep * 0.96 or net.off_road(p0, sep * 0.6) < sep * 0.6:
			continue
		id += 1
		var both: Array[PackedVector2Array] = []
		for way: float in [1.0, -1.0]:
			var line := PackedVector2Array()
			var p := p0
			var t: Vector2 = field.call(p0) * way
			var joins := _rng.randf() < 0.75
			for step in 170:
				var near := net.nearest(p, sep * 0.55)
				if near != Vector2.INF:
					if not joins and line.size() > 8:
						break
					# Turn towards it, to meet it squarely.
					var to := near - p
					if to.length() < 13.0:
						line.append(near)
						line.append(near + (near - (line[-3] if line.size() > 2 else p0)).normalized() * 6.0)
						break
					t = (t * 0.6 + to.normalized() * 0.5).normalized()
				else:
					var u: Vector2 = field.call(p)
					t = (t * 0.6 + (u if u.dot(t) >= 0.0 else -u) * 0.4).normalized()
				p += t * 12.0
				if not _inside(d, p) and net.off_road(p, 40.0) >= 40.0 and (step > 3 or land.inland(p.x, p.y) < 40.0):
					break
				if line.size() > 14 and p.distance_to(p0) < 40.0: # not round onto itself
					break
				line.append(p)
			both.append(line)
		both[1].reverse()
		var path := both[1].duplicate()
		path.append(p0)
		path.append_array(both[0])
		for p in path:
			put.call(p, id)
		if path.size() > 7:
			net.lay(path, cls, 70.0, sep * 0.36, net.add_node(path[0]) if both[1].size() < 2 or net.off_road(path[0], 20.0) >= 20.0 else -1, d)


## Streets that lead up the hill from an avenue, slantwise where it is steep, for the
## level ones to branch off from.
func _climbers(d: int, each: float, cls: int) -> void:
	for e: Net.Edge in net.edges.duplicate():
		if e.gone or e.free or e.cls != Net.AVENUE and e.cls != Net.RURAL:
			continue
		var l := e.length()
		var s := each * _rng.randf_range(0.3, 0.7)
		while s < l - 30.0:
			var p := e.place(s)
			var n := right(e.heading(s))
			for way: float in [1.0, -1.0]:
				if not _inside(d, p + n * way * 44.0) or net.near_node(p, 40.0) >= 0:
					continue
				var path := PackedVector2Array([p - n * way * 5.0])
				var t := n * way
				var q := p
				var lean := 1.0 if _rng.randf() < 0.5 else -1.0
				for step in 80:
					q += t * 12.0
					if not _inside(d, q) or land.inland(q.x, q.y) < 40.0:
						break
					path.append(q)
					if step > 4 and net.off_road(q, 30.0) < 30.0:
						path.append(net.nearest(q, 31.0) + t * 5.0)
						break
					var up := land.slope(q.x, q.y, 40.0)
					var want := up.normalized() if up.length() > 0.02 else t
					if want.dot(n * way) < 0.0: # it goes down here: over the hill
						want = -want
					var turn := acos(clampf(0.13 / maxf(up.length(), 0.13), 0.0, 1.0))
					want = want.rotated(turn * lean)
					if step % 22 == 21:
						lean = -lean
					t = (t * 0.72 + want * 0.22 + n * way * 0.06).normalized()
				if path.size() > 8:
					net.lay(path, cls, 110.0, 60.0, -1, d)
			s += each * _rng.randf_range(0.8, 1.2)


## A road along the water, wherever the city lies by it.
func _shore() -> void:
	for spec: Array in [[Vector2(-4180, 1720), -1.0, Net.STREET], [Vector2(-1650, 3520), 1.0, Net.STREET], [Vector2(-1000, 2250), -1.0, Net.STREET],
			[Vector2(-1500, 2300), 1.0, Net.STREET], [Vector2(2780, 3640), -1.0, Net.STREET], [Vector2(4060, 1700), 1.0, Net.STREET], [Vector2(-1000, 1560), -1.0, Net.STREET], [Vector2(-1000, 1560), 1.0, Net.STREET]]:
		var p: Vector2 = spec[0]
		var line := PackedVector2Array()
		var t := Vector2.ZERO
		for step in 420:
			var e := 24.0
			var g := Vector2(land.inland(p.x + e, p.y) - land.inland(p.x - e, p.y), land.inland(p.x, p.y + e) - land.inland(p.x, p.y - e)) / (2.0 * e)
			if g.length() < 0.05:
				g = Vector2.UP
			g = g.normalized()
			var along: Vector2 = right(g) * float(spec[1])
			var off := clampf((66.0 - land.inland(p.x, p.y)) / 70.0, -0.9, 0.9)
			var want := (along + g * off).normalized()
			t = want if t == Vector2.ZERO else (t * 0.75 + want * 0.25).normalized()
			p += t * 12.0
			if p.y < 1480.0 or absf(p.x) > 4500.0:
				break
			if land.inland(p.x, p.y) < 28.0:
				if line.size() > 12:
					net.lay(line, spec[2], 80.0, 30.0)
				line = PackedVector2Array()
				p += g * 30.0
				continue
			line.append(p)
		if line.size() > 12:
			net.lay(line, spec[2], 80.0, 30.0)


## Side streets off those: mostly dead ends, now and then one that goes through.
func _branches(d: int, cls: int, each: float, through: float) -> void:
	for e: Net.Edge in net.edges.duplicate():
		if e.gone or e.free or e.region != d and e.cls != Net.AVENUE:
			continue
		var l := e.length()
		var s := each * _rng.randf_range(0.5, 0.8)
		var side := 1.0 if _rng.randf() < 0.5 else -1.0
		while s < l - 30.0:
			for way: float in ([side] if e.region == d else [1.0, -1.0]):
				var p := e.place(s)
				var t := e.heading(s)
				var n := right(t) * way
				if _inside(d, p + n * 40.0):
					_side_street(d, p, n, cls, _rng.randf() < through)
			side = -side
			s += each * _rng.randf_range(0.55, 0.85)


func _side_street(d: int, p: Vector2, n: Vector2, cls: int, goes_through: bool) -> void:
	if net.near_node(p, 34.0) >= 0:
		return
	var path := PackedVector2Array([p - n * 5.0])
	var turn := _rng.randf_range(-0.05, 0.05)
	var q := p
	var most := _rng.randf_range(95.0, 190.0) if not goes_through else 420.0
	var gone := 0.0
	while gone < most:
		q += n * 11.0
		gone += 11.0
		n = n.rotated(turn if gone > 30.0 else 0.0)
		path.append(q)
		if not _inside(d, q) and gone > 60.0 and not goes_through:
			break
		if land.inland(q.x, q.y) < 40.0:
			break
		if absf(land.slope(q.x, q.y, 14.0).dot(n)) > 0.24:
			break
	net.lay(path, cls, 62.0 if not goes_through else 85.0, 36.0, -1, d)


## Whether a street may end there: not in the surf, and not right at a wall by the water.
func _dry(p: Vector2) -> bool:
	var q := quays.at(p)
	if q != Vector3.INF and q.x < 130.0:
		return q.x > Quays.BEHIND
	return land.inland(p.x, p.y) > 30.0


## Streets were laid until they met the water. One that ends there is taken back until there
## is room between it and the shore, and for a dock at its end.
func _keep_dry() -> void:
	var back := 0
	var cut := 0
	for n in net.nodes.size():
		if net.at_node[n].size() != 1 or _dry(net.nodes[n]):
			continue
		var e := net.edges[net.at_node[n][0]]
		if e.gone or e.free or e.cls not in [Net.STREET, Net.LANE, Net.RURAL]:
			continue
		var pts := e.pts.duplicate()
		if e.a == n:
			pts.reverse()
		var last := pts[-1]
		while pts.size() > 1 and not _dry(pts[-1]):
			last = pts[-1]
			pts.resize(pts.size() - 1)
		var lo := 0.0 # as near as it may be
		var hi := 1.0
		for k in 6:
			var t := (lo + hi) * 0.5
			if _dry(pts[-1].lerp(last, t)):
				lo = t
			else:
				hi = t
		pts.append(pts[-1].lerp(last, lo))
		if pts.size() < 2 or Net._long(pts) < 40.0:
			net.remove(e)
			cut += 1
			continue
		if pts.size() > 2 and pts[-1].distance_to(pts[-2]) < 4.0:
			pts.remove_at(pts.size() - 2)
		net.nodes[n] = pts[-1]
		if e.a == n:
			pts.reverse()
		e.pts = pts
		back += 1
	print("  %d streets end short of the water now, %d were nothing but that" % [back, cut])


## Out over the water, for ships, and one for fun.
func _piers() -> void:
	for spec: Array in [[Vector2(-2350, 3560), Vector2(-0.12, 1), 330.0], [Vector2(-2720, 3580), Vector2(-0.12, 1), 300.0], [Vector2(-1000, 3850), Vector2(0.0, 1), 300.0], [Vector2(-740, 3880), Vector2(0.0, 1), 300.0],
			[Vector2(780, 4060), Vector2(0.05, 1), 520.0], [Vector2(620, -3950), Vector2(0.1, -1), 260.0], [Vector2(330, -3950), Vector2(-0.1, -1), 220.0]]:
		var t: Vector2 = spec[1].normalized()
		# From the last road before the sea, or on from the end of one that leads there.
		var p: Vector2 = spec[0]
		while land.inland(p.x, p.y) > 12.0 and p.distance_to(spec[0]) < 600.0:
			p += t * 8.0
		var hit: Net.Hit = null
		var end_of := -1
		for q in net.nodes.size():
			if net.at_node[q].size() == 1 and net.nodes[q].distance_to(p) < 90.0 and net.edges[net.at_node[q][0]].cls in [Net.STREET, Net.LANE, Net.RURAL] and net.leaves(q, net.edges[net.at_node[q][0]]).dot(t) < -0.8:
				end_of = q
		if end_of >= 0:
			var known := net.edges[net.at_node[end_of][0]]
			hit = Net.Hit.new()
			hit.edge = known
			hit.at = net.nodes[end_of]
		for back in (75 if end_of < 0 else 0):
			var from := p - t * back * 12.0
			hit = net.first_hit(from, from - t * 12.0)
			if hit != null and hit.edge.cls <= Net.RAMP: # it passes under the freeway
				hit = null
			if hit != null:
				break
		if hit == null or hit.edge.cls <= Net.RAMP:
			print("  no road for the pier at ", p)
			continue
		var n := net.near_node(hit.at, 24.0) if end_of < 0 else end_of
		if n < 0 or net.at_node[n].size() >= 4:
			n = net.split(hit.edge, hit.seg, hit.at)
		var start := net.nodes[n]
		var shore := 0.0
		while land.inland(start.x + t.x * shore, start.y + t.y * shore) > 4.0 and shore < 600.0:
			shore += 8.0
		var foot := start + t * maxf(shore - 34.0, 40.0 if end_of < 0 else 8.0)
		var end: Vector2 = start + t * (shore + spec[2])
		var pts := PackedVector2Array()
		for k in maxi(int(start.distance_to(foot) / 12.0), 1) + 1:
			pts.append(start.lerp(foot, float(k) / maxi(int(start.distance_to(foot) / 12.0), 1)))
		var m := net.add_node(foot)
		net.add_edge(n, m, Net.STREET, pts)
		pts = PackedVector2Array()
		for k in 25:
			pts.append(foot.lerp(end, k / 24.0))
		net.add_edge(m, net.add_node(end), Net.PIER, pts)
		pier_ends.append(end)
