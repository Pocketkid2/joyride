extends RefCounted
## Puts everything on the island that stands on it. Each road is walked along on both
## sides, and what is built there depends on the district: towers downtown, narrow old
## houses on the steep streets, all kinds of homes in the suburbs, sheds by the harbour,
## farms in the country.

const Layout := preload("res://tools/world/layout.gd")
const Grade := preload("res://tools/world/grade.gd")
const Rails := preload("res://tools/world/rails.gd")
const Shores := preload("res://tools/world/shores.gd")
const Beds := preload("res://tools/world/beds.gd")
const Beaches := preload("res://tools/world/beaches.gd")
const I := preload("res://shared/world/island.gd")

# Styles of a house. What they look like is in client/house_kit.gd.
enum { RANCH, CRAFTSMAN, COLONIAL, SPANISH, MODERN, VICTORIAN, BUNGALOW, STILTS, FARMHOUSE, MANSION, CABIN }
# Flags in `look`.
const PART := 1 << 24 ## belongs to the box before it
const TURNED := 1 << 25 ## its ridge runs away from the street
const FLIP := 1 << 26

const GUN_STORES := 8
## How far a store is from the next of its kind, in the city and elsewhere, and from the next
## of any kind: enough of them that one is never far off, and so few that the map stays clear.
const APART := {Rooms.DINER: [600.0, 1000.0], Rooms.BURGERS: [600.0, 1000.0], Rooms.PETROL: [450.0, 480.0], Rooms.CLOTHES: [700.0, 1000.0], Rooms.HAIR: [700.0, 1000.0]}
const NEIGHBOURS := [170.0, 200.0]
const EATS := 330.0 ## and from one place to eat to another, whatever they have
const FOOD: Array[int] = [Rooms.DINER, Rooms.BURGERS]
const PARKS: Array[Array] = [ ## x, z, radius
	[330, 1830, 185], [-1020, 1880, 0], [1130, 2700, 95], [-2350, 2130, 105], [2020, 2060, 150], [-150, 3060, 80], [3050, 2080, 130], [-3150, 2130, 120], [1900, 3150, 70], [2600, -350, 80], [560, -3480, 70]]

var isl: I
var shore: RefCounted ## see Shoreline
var _shores: Shores
var lay: Layout
var grade: Grade
var count := {}
var _rng := RandomNumberGenerator.new()
var _wood := FastNoiseLite.new()
var _rooms: Array[Array] = [] ## buildings one can go into: box, height of its floor, lowest ground
var _halls: Array[Array] = [] ## and those of them that were there first: police stations and garages
var _fixed := {} ## corners of the 4 m grid that belong to a house and stay as they are
var _beds := {} ## house -> how high the ground was made for it, whether it was filled up, too, and how wide its slopes are
var _dug := {} ## what _dig has changed last: corner -> how high it was
var _level := {} ## heights that have been made level for one of them, and must stay as they are
var _lines: Rails ## where barriers stand
var _bridge := 1e9 ## how far it is along the road to where the next bridge begins
var _beaches: RefCounted ## and where a public beach has its parking lot
var _open: Array[Array] = [] ## lots behind the houses, for sheds, trees and pools
var _lots: Array[Array] = [] ## homes with their piece of land, see _home
var _ledge := FastNoiseLite.new() ## where the bare rock shows


func _init(p_isl: I, p_grade: Grade, p_shore: RefCounted, p_seed: int) -> void:
	isl = p_isl
	shore = p_shore
	grade = p_grade
	lay = grade.lay
	_rng.seed = p_seed * 31 + 7
	_wood.seed = p_seed + 77
	_wood.frequency = 1.0 / 520.0
	_wood.fractal_octaves = 3
	_ledge.seed = p_seed + 78
	_ledge.frequency = 1.0 / 130.0
	_ledge.fractal_octaves = 2
	_lines = Rails.new(isl)


## The land itself: its walls, shores and river beds, and what it is used for.
func land() -> void:
	_shores = Shores.new(self)
	_shores.walls()
	shore.finely(self)
	Beds.new(self, grade.rivers)
	_use_land()


func all() -> void:
	land()
	lay.land.fields.build(self)
	_rails()
	_beaches = Beaches.new(self)
	_great_halls()
	var order := range(isl.edge_a.size())
	order.sort_custom(func(a: int, b: int) -> bool: return [isl.edge_cls[a], a] < [isl.edge_cls[b], b])
	for e: int in order:
		if isl.edge_cls[e] in [I.AVENUE, I.STREET, I.LANE]:
			_seed(e)
			for side: float in [1.0, -1.0]:
				_along(e, side)
		elif isl.edge_cls[e] == I.RURAL:
			_seed(e)
			for side: float in [1.0, -1.0]:
				_country(e, side)
	_rng.seed = 7
	_harbour()
	_shores.build_docks()
	_stairs()
	_greens()
	_playgrounds()
	_hedges()
	_retain()
	_plant()
	_landmarks()
	_gun_stores()
	_rooms.append_array(_halls)
	_places()
	_clear_ways()
	_open_rooms()
	_jumps()
	for n in isl.fine_cell.size():
		var all := isl.fine_h.slice(n * 25, n * 25 + 25)
		all.sort()
		isl.fine_top.append(all[24])
	print("  ", count)


func f(a: float, b: float) -> float:
	return _rng.randf_range(a, b)


## Along each road the same is built as long as that road is where it is, whatever changes
## elsewhere on the island.
func _seed(e: int) -> void:
	var p: Vector2 = _place(e, _long(e) * 0.5)[0]
	_rng.seed = hash(Vector2i((p / 4.0).round()))


func _in_the_city(p: Vector2) -> bool:
	return zone_at(p.x, p.y) in [Layout.DOWNTOWN, Layout.MIDTOWN, Layout.OLDTOWN, Layout.STEEP]


func zone_at(x: float, z: float) -> int:
	var d := lay.region[lay.cell(Vector2(x, z))]
	if d < 0:
		return Layout.WILD
	return lay.districts[d][3 if d < Layout.DISTRICTS.size() else 4]


# ------------------------------------------------------------ the land

func _use_land() -> void:
	var u := PackedByteArray()
	u.resize(I.M * I.M)
	var near := PackedByteArray() # squares within some 50 m of a street
	near.resize(I.M * I.M)
	for p in isl.pt_x.size():
		var i := int((isl.pt_x[p] + I.HALF) / I.STEP)
		var j := int((isl.pt_z[p] + I.HALF) / I.STEP)
		for a in range(maxi(j - 3, 0), mini(j + 4, I.M)):
			for b in range(maxi(i - 3, 0), mini(i + 4, I.M)):
				near[a * I.M + b] = 1
	for j in I.M:
		for i in I.M:
			var x := (i + 0.5) * I.STEP - I.HALF
			var z := (j + 0.5) * I.STEP - I.HALF
			var y := isl.land_y(x, z)
			var by := lay.land.inland(x, z)
			var steep := _steep(x, z).length()
			var zone := zone_at(x, z)
			var wood := _wood.get_noise_2d(x, z)
			var what: int = I.DRY
			var wall := lay.quays.at(Vector2(x, z))
			if y < I.WATER_Y - 0.1:
				what = I.SEA
			elif wall != Vector3.INF and wall.z > 0.0 and wall.x > -12.0 and (by < 46.0 + wood * 26.0 or wall.x < 18.0):
				# In the port and before the sheds it is paved up to the wall, in the city it is green.
				var channel := lay.land.channel_at(z)
				what = I.YARD if z > 3420.0 or z > 2260.0 and x < channel else (I.PARK if wall.x > 15.0 else I.PLAZA)
			elif by < 46.0 + wood * 26.0 and y < 5.5 and zone != Layout.INDUSTRY and zone != Layout.MIDTOWN and zone != Layout.DOWNTOWN:
				what = I.BEACH
			elif zone in [Layout.DOWNTOWN, Layout.MIDTOWN, Layout.OLDTOWN, Layout.STEEP]:
				what = I.CITY
				if zone >= Layout.OLDTOWN and isl.road_room(x - 8, z - 8) >= 8.9 and isl.road_room(x + 8, z + 8) >= 8.9 and isl.road_room(x + 8, z - 8) >= 8.9 and isl.road_room(x - 8, z + 8) >= 8.9:
					what = I.LAWN # gardens inside the blocks
			elif zone == Layout.INDUSTRY:
				what = I.YARD
			elif zone == Layout.TRAILERS:
				what = I.BARE
			elif zone in [Layout.SUBURB, Layout.BEACH, Layout.TOWN] or zone == Layout.VILLAS and near[j * I.M + i] == 1 and steep < 0.45:
				what = I.LAWN if near[j * I.M + i] == 1 else (I.PARK if wood > 0.0 else I.DRY)
			elif steep < 0.085 and y > 7.0 and y < 95.0 and by > 130.0 and _fields(x, z):
				# Farmland lies in strips and squares of its own direction.
				var turn := Vector2(x, z).rotated(0.21 + 0.5 * roundf(z / 2600.0))
				var plot := Vector2i(floori(turn.x / 210.0), floori(turn.y / 150.0))
				what = [I.FIELD_A, I.FIELD_B, I.FIELD_C, I.DRY, I.FIELD_A, I.FOREST][hash(plot) % 6]
			elif zone == Layout.CABINS:
				what = I.PINES
			else:
				what = _wild(x, z)
			for p in PARKS:
				if Vector2(x - p[0], z - p[1]).length() < p[2] and what != I.SEA:
					what = I.PARK
			if _in_a_loop(Vector2(x, z), 0.0):
				what = I.DRY
			if isl.by_river(x, z, 6.0) and what != I.BEACH and what != I.SEA: # green along the water
				what = I.PARK if what in [I.CITY, I.YARD, I.PLAZA, I.LAWN, I.PARK] else (I.PINES if what == I.PINES else I.FOREST)
			u[j * I.M + i] = what
	isl.use = u


## The ground that a ramp goes round belongs to nobody but a few trees.
func _in_a_loop(p: Vector2, room: float) -> bool:
	for r in lay.rounds:
		if Geometry2D.get_closest_point_to_segment(p, r[0], r[1]).distance_to(p) < r[2] + room:
			return true
	return false


## Which way is up, and how steeply.
func _steep(x: float, z: float) -> Vector2:
	return Vector2(isl.land_y(x + 14, z) - isl.land_y(x - 14, z), isl.land_y(x, z + 14) - isl.land_y(x, z - 14)) / 28.0


## What grows where nobody has done anything, as on the coast of California: live oaks
## where the water gathers in the canyons, thick dark brush on the slopes and above all
## on their shady side, low grey sage where it is drier, golden grass with an oak here
## and there on the sunny backs, and pale rock where it is steep.
func _wild(x: float, z: float) -> int:
	var y := isl.land_y(x, z)
	var up := _steep(x, z)
	var steep := up.length()
	var wood := _wood.get_noise_2d(x, z)
	var hollow := clampf(((isl.land_y(x + 48, z) + isl.land_y(x - 48, z) + isl.land_y(x, z + 48) + isl.land_y(x, z - 48)) * 0.25 - y) / 11.0, -1.0, 1.0)
	if steep > 1.0 or steep > 0.5 and hollow < 0.35 and _ledge.get_noise_2d(x, z) > 0.42 - clampf((y - 200.0) / 1500.0, 0.0, 0.16):
		return I.ROCK
	var shade := up.y / maxf(steep, 0.05) * minf(steep / 0.3, 1.0) # the sun stands in the south
	var damp := hollow * 0.8 + shade * 0.3 + wood * 0.7
	var village := Vector2(x + 620.0, z + 1720.0).length() - wood * 700.0
	if village < 620.0 or village < 1000.0 and damp > 0.1 or y > 330.0 and damp > 0.42: # where it is cool and there is fog
		return I.PINES
	if y > 65.0 or steep > 0.14:
		return I.FOREST if damp > 0.5 else (I.SCRUB if damp > -0.27 else (I.SAGE if damp > -0.52 else I.DRY))
	if wood > 0.22:
		return I.FOREST
	return I.SAGE if wood > 0.08 or lay.land.inland(x, z) < 300.0 + wood * 400.0 else I.DRY


func _fields(x: float, z: float) -> bool:
	return Vector2(x - 2950.0, z + 700.0).length() < 1500.0 or absf(z + 3000.0) < 620.0 and absf(x + 300.0) < 2300.0 or Vector2(x + 3200.0, z - 250.0).length() < 1250.0


# ------------------------------------------------------------ putting up boxes

## The four corners and the middles of the sides of a box, for trying whether it fits.
static func _rim(x: float, z: float, hx: float, hz: float, ax: Vector2) -> PackedVector2Array:
	var out := PackedVector2Array()
	var nx := maxi(ceili(hx / 5.0), 1)
	var nz := maxi(ceili(hz / 5.0), 1)
	for k in range(-nx, nx + 1):
		for s: float in [-hz, hz]:
			var lx := hx * k / nx
			out.append(Vector2(x + lx * ax.x - s * ax.y, z + lx * ax.y + s * ax.x))
	for k in range(-nz + 1, nz):
		for s: float in [-hx, hx]:
			var lz := hz * k / nz
			out.append(Vector2(x + s * ax.x - lz * ax.y, z + s * ax.y + lz * ax.x))
	return out


func fits(x: float, z: float, hx: float, hz: float, ax: Vector2, room: float, off_road := 0.8, but := -1) -> bool:
	if absf(x) > 5000.0 or absf(z) > 5000.0 or _in_a_loop(Vector2(x, z), 3.0) or lay.land.fields.takes(Vector2(x, z), hx + hz):
		return false
	if hx + hz > 4.0 and lay.land.fields.below_planes(Vector2(x, z), hx + hz):
		return false
	for p in _rim(x, z, hx + off_road, hz + off_road, ax):
		if isl.road_room(p.x, p.y) < 0.05 or isl.land_y(p.x, p.y) < I.WATER_Y + 1.1 or isl.by_river(p.x, p.y, 2.5):
			return false
		if lay.land.inland(p.x, p.y) < 30.0 and lay.quays.at(p) == Vector3.INF: # where the waves get to in a storm
			return false
		if _beaches != null and _beaches.in_kept(p, room):
			return false
	var r := Vector2(hx, hz).length() + room
	for cz in range(maxi(int((z - r + I.HALF) / I.CELL), 0), mini(int((z + r + I.HALF) / I.CELL), I.CELLS - 1) + 1):
		for cx in range(maxi(int((x - r + I.HALF) / I.CELL), 0), mini(int((x + r + I.HALF) / I.CELL), I.CELLS - 1) + 1):
			for o in isl.cells[cz * I.CELLS + cx]:
				if o < but or but < 0 or isl.ob_kind[o] == I.OB_STEPS:
					if _meets(o, x, z, hx + room, hz + room, ax):
						return false
	return true


func _meets(o: int, x: float, z: float, hx: float, hz: float, ax: Vector2) -> bool:
	var d := Vector2(isl.ob_x[o] - x, isl.ob_z[o] - z)
	var bx := Vector2(isl.ob_c[o], isl.ob_s[o])
	var c := absf(ax.dot(bx))
	var s := absf(ax.cross(bx))
	var ohx := isl.ob_hx[o]
	var ohz := isl.ob_hz[o]
	return absf(d.dot(ax)) < hx + ohx * c + ohz * s and absf(ax.cross(d)) < hz + ohx * s + ohz * c \
		and absf(d.dot(bx)) < ohx + hx * c + hz * s and absf(bx.cross(d)) < ohz + hx * s + hz * c


func add(kind: int, x: float, z: float, hx: float, hz: float, ax: Vector2, y0: float, y1: float, look := 0) -> int:
	var o := isl.ob_x.size()
	isl.ob_kind.append(kind)
	isl.ob_x.append(roundf(x * 32.0) / 32.0)
	isl.ob_z.append(roundf(z * 32.0) / 32.0)
	isl.ob_hx.append(roundf(hx * 32.0) / 32.0)
	isl.ob_hz.append(roundf(hz * 32.0) / 32.0)
	isl.ob_c.append(roundf(ax.x * 16384.0) / 16384.0)
	isl.ob_s.append(roundf(ax.y * 16384.0) / 16384.0)
	isl.ob_y0.append(roundf(y0 * 16.0) / 16.0)
	isl.ob_y1.append(roundf(y1 * 16.0) / 16.0)
	isl.ob_look.append(look)
	isl._index(o)
	count[kind] = count.get(kind, 0) + 1
	return o


## The lowest and highest ground under a box.
func lie(x: float, z: float, hx: float, hz: float, ax: Vector2) -> Vector2:
	var lo := 1e9
	var hi := -1e9
	for p in _rim(x, z, hx, hz, ax):
		var y := isl.ground(p.x, p.y, -1e9).x
		lo = minf(lo, y)
		hi = maxf(hi, y)
	return Vector2(lo, hi)


static func look_of(style: int, storeys: int, palette: int, chance: int) -> int:
	return style | mini(storeys, 63) << 4 | (palette & 63) << 10 | (chance & 255) << 16


## A building with its front to the street. -1 if there is no room.
func put(kind: int, p: Vector2, n: Vector2, hx: float, hz: float, floors: int, tall: float, style: int, room := 2.0, steepest := 5.0, flags := 0, palette := -1) -> int:
	var ax := Vector2(n.y, -n.x)
	if not fits(p.x, p.y, hx, hz, ax, room, 0.8 if room > 0.0 else 0.25):
		return -1
	var l := lie(p.x, p.y, hx, hz, ax)
	if l.y - l.x > steepest:
		return -1
	var look := look_of(style, floors, palette if palette >= 0 else _rng.randi(), _rng.randi()) | flags
	if kind == I.OB_HOUSE:
		return _seat(p, ax, hx, hz, l, floors, look)
	var front := p - n * hz
	var o := add(kind, p.x, p.y, hx, hz, ax, l.x - 0.6, maxf(isl.ground(front.x, front.y, -1e9).x, (l.x + l.y) * 0.5) + 0.12 + tall, look)
	if kind == I.OB_TRAILER:
		if not _bed(o, 0.0, 1.2, l):
			_undo()
			return -1
		isl.ob_y1[o] = roundf((_beds[o].x + 0.12 + tall) * 16.0) / 16.0
		if not _walk(o):
			_undig()
			_undo()
			return -1
	return o


## Something that belongs to box `o`, given in that box's own directions.
func beside(o: int, lx: float, lz: float, hx: float, hz: float, kind: int, top: float, flags := 0) -> int:
	var ax := Vector2(isl.ob_c[o], isl.ob_s[o])
	var p := Vector2(isl.ob_x[o] + lx * ax.x - lz * ax.y, isl.ob_z[o] + lx * ax.y + lz * ax.x)
	if not fits(p.x, p.y, hx, hz, ax, 0.4, 0.5, o):
		return -1
	var l := lie(p.x, p.y, hx, hz, ax)
	if l.y > top - 1.2:
		return -1
	if _beds.has(o): # on the same level ground
		_dug.clear()
		_dig(p, ax, hx, hz, 2.2 if kind == I.OB_GARAGE else 0.0, _beds[o].x, _beds[o].y > 0.0, _beds[o].z, kind == I.OB_GARAGE)
		l = lie(p.x, p.y, hx, hz, ax)
		if kind == I.OB_GARAGE: # nobody parks where the ground before the door leans
			var low := 1e9
			var high := -1e9
			for s: float in [-1.0, -0.5, 0.0, 0.5, 1.0]:
				var q := p + ax * (hx - 0.35) * s + Vector2(ax.y, -ax.x) * (hz + 0.4)
				var y := isl.look(q.x, q.y, -1e9).x
				low = minf(low, y)
				high = maxf(high, y)
			if high - low > 0.4 or low < _beds[o].x - 0.7 or high > _beds[o].x + 0.4:
				_undig()
				return -1
	var by := add(kind, p.x, p.y, hx, hz, ax, l.x - 0.6, top, isl.ob_look[o] & 0xFFFFFF | PART | flags)
	if kind == I.OB_GARAGE:
		_driveway(by, minf(hx - 0.35, 2.7))
	return by


# ------------------------------------------------------------ along a street

func _long(e: int) -> float:
	var l := 0.0
	for p in range(isl.edge_first[e], isl.edge_first[e + 1] - 1):
		l += Vector2(isl.pt_x[p + 1] - isl.pt_x[p], isl.pt_z[p + 1] - isl.pt_z[p]).length()
	return l


## Where one is after so many metres of a road, and which way it goes there.
func _place(e: int, s: float) -> Array:
	var last := isl.edge_first[e + 1] - 2
	for p in range(isl.edge_first[e], last + 1):
		var d := Vector2(isl.pt_x[p + 1] - isl.pt_x[p], isl.pt_z[p + 1] - isl.pt_z[p])
		if s <= d.length() or p == last:
			return [Vector2(isl.pt_x[p], isl.pt_z[p]) + d.normalized() * minf(s, d.length()), d.normalized(), isl.pt_deck[p] == 1]
		s -= d.length()
	return []


func _to_bridge(e: int, s: float) -> float:
	for far in range(2, 27, 2):
		if _place(e, s + far)[2]:
			return far
	return 1e9


func _along(e: int, side: float) -> void:
	var cls := isl.edge_cls[e]
	var l := _long(e)
	var kerb: float = I.ROAD_HALF[cls] + I.ROAD_WALK[cls]
	var s := 9.0
	while s < l - 6.0:
		var at := _place(e, s)
		var p: Vector2 = at[0]
		var t: Vector2 = at[1]
		var n := Vector2(-t.y, t.x) * side
		var edge := p + n * kerb
		if at[2]:
			s += 14.0
			continue
		_bridge = _to_bridge(e, s)
		var inside := edge + n * 14.0
		if isl.use_at(inside.x, inside.y) == I.PARK or isl.use_at(inside.x, inside.y) == I.SEA:
			s += 16.0
			continue
		match zone_at(inside.x, inside.y):
			Layout.DOWNTOWN:
				s += _tower(edge, n, t)
			Layout.MIDTOWN:
				s += _block(edge, n, t, cls)
			Layout.OLDTOWN, Layout.STEEP:
				s += _row(edge, n, t, cls, zone_at(inside.x, inside.y) == Layout.STEEP)
			Layout.INDUSTRY:
				s += _industry(edge, n, t)
			Layout.SUBURB:
				s += _shops(edge, n, t) if cls == I.AVENUE else _home(edge, n, t, [RANCH, CRAFTSMAN, COLONIAL, SPANISH, BUNGALOW, RANCH, COLONIAL], 5.5)
			Layout.VILLAS:
				s += _shops(edge, n, t) if cls == I.AVENUE and _rng.randf() < 0.6 else _home(edge, n, t, [MODERN, SPANISH, MANSION, MODERN, COLONIAL], 9.5)
			Layout.BEACH:
				if cls == I.AVENUE and _rng.randf() < 0.75:
					s += _shops(edge, n, t) if _rng.randf() < 0.4 else _block(edge, n, t, cls)
				else:
					s += _home(edge, n, t, [STILTS, BUNGALOW, MODERN, STILTS, SPANISH], 5.0)
			Layout.TOWN:
				var middle := _town_middle(p)
				if middle < 190.0 and cls != I.LANE:
					s += _row(edge, n, t, cls, false) if _rng.randf() < 0.65 else _shops(edge, n, t)
				else:
					s += _home(edge, n, t, [CRAFTSMAN, BUNGALOW, FARMHOUSE, RANCH, VICTORIAN], 5.5)
			Layout.TRAILERS:
				s += _trailer(edge, n)
			Layout.CABINS:
				s += _home(edge, n, t, [CABIN, CABIN, CABIN, MODERN, CRAFTSMAN], 8.0)
			_:
				s += 24.0


func _town_middle(p: Vector2) -> float:
	var best := 1e9
	for t in Layout.TOWNS:
		best = minf(best, p.distance_to(t[1]))
	return best


func _home(edge: Vector2, n: Vector2, t: Vector2, styles: Array, steepest: float) -> float:
	var style: int = styles[_rng.randi() % styles.size()]
	# Neighbours often come from the same builder.
	if _rng.randf() < 0.35:
		style = styles[hash(Vector2i(edge / 160.0)) % styles.size()]
	var hx := 6.0
	var hz := 5.0
	var floors := 1
	var back := f(4.5, 8.0)
	match style:
		RANCH:
			hx = f(6.5, 8.8)
			hz = f(4.0, 4.9)
		CRAFTSMAN:
			hx = f(4.4, 5.4)
			hz = f(5.6, 7.0)
			floors = 1 if _rng.randf() < 0.6 else 2
		COLONIAL:
			hx = f(5.4, 7.2)
			hz = f(4.4, 5.4)
			floors = 2
		SPANISH:
			hx = f(5.6, 7.6)
			hz = f(4.6, 5.8)
			floors = 1 if _rng.randf() < 0.45 else 2
		MODERN:
			hx = f(5.4, 8.4)
			hz = f(4.6, 6.4)
			floors = 2 if _rng.randf() < 0.75 else 1
			back = f(3.0, 6.0)
		VICTORIAN:
			hx = f(3.6, 4.6)
			hz = f(5.6, 7.0)
			floors = 2
		BUNGALOW:
			hx = f(4.6, 6.2)
			hz = f(4.4, 5.8)
		STILTS:
			hx = f(4.2, 5.4)
			hz = f(4.6, 6.0)
			floors = 2
			back = f(2.5, 5.0)
		FARMHOUSE:
			hx = f(4.8, 6.4)
			hz = f(4.0, 5.0)
			floors = 2
		MANSION:
			hx = f(8.5, 11.5)
			hz = f(5.4, 6.8)
			floors = 2
			back = f(8.0, 13.0)
		CABIN:
			hx = f(3.6, 5.0)
			hz = f(3.4, 4.6)
			back = f(5.0, 14.0)
	var step := hx * 2.0 + f(4.5, 8.0)
	if _rng.randf() < 0.05: # an empty lot
		return step
	if hx * 2.0 > _bridge: # its way would end at a railing
		return 7.0
	var p := edge + t * hx + n * (back + hz)
	var o := put(I.OB_HOUSE, p, n, hx, hz, floors, floors * 2.9 + 0.4, style, 1.6, steepest)
	if o < 0:
		return 7.0
	var top := isl.ob_y1[o]
	var one := top - (floors - 1) * 2.9 # the eaves of the ground floor
	var side := 1.0 if _rng.randf() < 0.5 else -1.0
	if style == RANCH or style == SPANISH: # what stands out to the front does so on the side away from the door
		side = 1.0 if isl.ob_look[o] >> 16 & 16 else -1.0
	var odds := _rng.randf()
	match style:
		RANCH:
			if odds < 0.8: # an L, with the garage towards the street
				step += 1.0
				beside(o, side * (hx - 2.4), -hz - 2.3, 3.1, 2.7, I.OB_GARAGE, top, TURNED)
			elif odds < 0.95:
				beside(o, side * (hx - 3.4), hz + 2.2, 3.4, 2.6, I.OB_HOUSE, top, TURNED)
		CRAFTSMAN, BUNGALOW, VICTORIAN:
			if odds < 0.6: # a garage of its own, further back
				beside(o, side * (hx + 2.6), hz + 1.0, 2.0, 3.0, I.OB_GARAGE, one - 0.2, TURNED)
			if odds > 0.35 and style != VICTORIAN:
				beside(o, -side * (hx * 0.35), hz + 1.7, hx * 0.6, 2.0, I.OB_HOUSE, one)
		COLONIAL, FARMHOUSE:
			if odds < 0.75:
				if beside(o, side * (hx + 3.0), 0.6, 3.1, hz - 1.0, I.OB_GARAGE, one) >= 0:
					step += 6.0
			else:
				beside(o, 0.0, hz + 1.8, hx * 0.55, 2.1, I.OB_HOUSE, one, TURNED)
		SPANISH:
			if odds < 0.7:
				beside(o, side * (hx - 2.6), -hz - 2.0, 2.6, 2.4, I.OB_HOUSE, one, TURNED)
			if odds > 0.4 and beside(o, -side * (hx + 2.9), 0.0, 3.0, hz - 0.8, I.OB_GARAGE, one) >= 0:
				step += 5.6
		MODERN:
			if odds < 0.85 and beside(o, side * (hx + 2.6), f(-1.5, 1.5), 3.2, hz * f(0.6, 0.9), I.OB_GARAGE if odds < 0.5 else I.OB_HOUSE, one) >= 0:
				step += 5.8
			if odds > 0.3:
				beside(o, -side * hx * 0.3, hz + 2.0, hx * 0.6, 2.4, I.OB_HOUSE, one)
		MANSION:
			for s: float in [-1.0, 1.0]:
				if beside(o, s * (hx + 2.8), -1.6, 3.4, hz + 0.6, I.OB_HOUSE if s == side else I.OB_GARAGE, top if odds < 0.4 else one, TURNED) >= 0:
					step += 3.2
		STILTS:
			if odds < 0.5:
				beside(o, 0.0, hz + 1.5, hx * 0.7, 1.7, I.OB_HOUSE, top - 2.9)
		CABIN:
			if odds < 0.4:
				beside(o, side * (hx + 1.9), 0.4, 2.0, hz * 0.7, I.OB_HOUSE, one - 0.5)
	_open.append([p + n * (hz + f(5.0, 9.0)), n, style])
	_lots.append([o, edge, n, t, step, back + hz * 2.0, style])
	return step


func _row(edge: Vector2, n: Vector2, t: Vector2, cls: int, steep: bool) -> float:
	if _rng.randf() < (0.15 if cls == I.AVENUE else 0.045):
		var store := _corner_store(edge, n, t, 3)
		if store > 0.0:
			return store
	var hx := f(3.4, 5.6)
	if cls == I.AVENUE or _rng.randf() < 0.25:
		hx = f(5.5, 9.0)
	var hz := f(7.0, 9.5)
	var odds := _rng.randf()
	var step := hx * 2.0 + (0.25 if odds < 0.85 else f(1.0, 3.5))
	if _rng.randf() < 0.03:
		return step
	var p := edge + t * hx + n * (hz + 0.5)
	if hx < 5.0 and (steep or odds < 0.4):
		var floors := 3 if _rng.randf() < 0.6 else 2
		if put(I.OB_HOUSE, p + n * 1.1, n, hx, hz, floors, floors * 3.1 + 0.8, VICTORIAN, 0.0, 6.5) < 0:
			return 5.0
		return step
	var floors := _rng.randi_range(2, 4) if cls != I.AVENUE else _rng.randi_range(2, 6)
	var style: int = [0, 4, 6, 1, 2, 0][_rng.randi() % 6]
	if put(I.OB_BLOCK, p, n, hx, hz, floors, floors * 3.4 + 0.9, style, 0.0, 6.5) < 0:
		return 5.0
	return step


## A store at the foot of a house in the city, right on the sidewalk. How much of the street
## it takes, or 0 if there is no room for one.
func _corner_store(edge: Vector2, n: Vector2, t: Vector2, tallest: int) -> float:
	var hx := roundf(f(5.0, 7.0) * 4.0) / 4.0
	var odds := _rng.randf()
	var style := FOOD[_rng.randi() % 2] if odds < 0.68 else (Rooms.CLOTHES if odds < 0.84 else Rooms.HAIR)
	if _enough(edge + t * hx, style):
		return 0.0
	var o := _room(edge, n, t, hx + 0.3, 4.9, hx, 4.6, 4.4, style, hx + 0.3, true)
	if o < 0:
		return 0.0
	var floors := _rng.randi_range(1, tallest)
	add(I.OB_BLOCK, isl.ob_x[o], isl.ob_z[o], hx, 4.6, Vector2(isl.ob_c[o], isl.ob_s[o]), isl.ob_y1[o] - 0.1, isl.ob_y1[o] + floors * 3.4 + 1.3, look_of([0, 1, 4, 5][_rng.randi() % 4], floors, _rng.randi(), _rng.randi()) | PART)
	return hx * 2.0 + 0.6


## Whether there are enough stores round here already.
func _enough(p: Vector2, style: int) -> bool:
	var out := 0 if _in_the_city(p) else 1
	for r in _rooms:
		var off := p.distance_to(Vector2(isl.ob_x[r[0]], isl.ob_z[r[0]]))
		var other := isl.ob_look[r[0]] & 15
		if off < NEIGHBOURS[out] or other == style and off < APART[style][out] or other in FOOD and style in FOOD and off < EATS:
			return true
	return false


func _block(edge: Vector2, n: Vector2, t: Vector2, cls: int) -> float:
	if _rng.randf() < 0.13 and _in_the_city(edge):
		var store := _corner_store(edge, n, t, 5)
		if store > 0.0:
			return store
	var hx := f(7.5, 14.0)
	var hz := f(8.0, 12.0)
	var step := hx * 2.0 + (0.3 if _rng.randf() < 0.6 else f(3.0, 7.0))
	if _rng.randf() < 0.05:
		return step
	var tallest := 5
	var by := edge.distance_to(Vector2(150, 2850))
	if by < 1500.0:
		tallest = 8
	if by < 900.0 or cls == I.AVENUE:
		tallest = 11
	var floors := _rng.randi_range(3, tallest)
	var style := _rng.randi_range(0, 7)
	if style == 6: # shops with nothing above
		floors = _rng.randi_range(1, 2)
	if style == 7: # parked cars all the way up
		floors = _rng.randi_range(3, 5)
		hx = f(13.0, 18.0)
		step = hx * 2.0 + 4.0
	var o := put(I.OB_BLOCK, edge + t * hx + n * (hz + 0.6), n, hx, hz, floors, floors * 3.4 + 1.0, style, 0.0, 5.0)
	if o < 0:
		return 7.0
	if floors > 6 and hx > 10.0 and _rng.randf() < 0.5: # its upper floors stand back
		add(I.OB_BLOCK, isl.ob_x[o], isl.ob_z[o], hx * 0.7, hz * 0.7, Vector2(isl.ob_c[o], isl.ob_s[o]), isl.ob_y1[o] - 0.5, isl.ob_y1[o] + 3.4 * _rng.randi_range(2, 4), isl.ob_look[o] | PART)
	return step


func _tower(edge: Vector2, n: Vector2, t: Vector2) -> float:
	if _rng.randf() < 0.16:
		var store := _corner_store(edge, n, t, 6)
		if store > 0.0:
			return store
	var by := minf(edge.distance_to(Vector2(60, 2560)), edge.distance_to(Vector2(260, 3160)) * 1.05)
	var core := clampf(1.15 - by / 780.0, 0.0, 1.0)
	if _rng.randf() > 0.25 + core * 0.7:
		return _block(edge, n, t, I.AVENUE)
	var hx := f(12.0, 18.5)
	var hz := f(12.0, 16.5)
	var step := hx * 2.0 + f(2.0, 8.0)
	if _rng.randf() < 0.05: # a square with benches
		return step
	var tall := f(38.0, 80.0) + 165.0 * core * core * _rng.randf()
	var style := _rng.randi_range(0, 5)
	var p := edge + t * hx + n * (hz + f(1.0, 4.0))
	var chance := _rng.randi()
	if _rng.randf() < 0.55: # it stands on something broader
		var low := _rng.randi_range(2, 5)
		var o := put(I.OB_BLOCK, p, n, hx, hz, low, low * 3.8 + 1.0, [3, 5, 2][style % 3], 0.4, 7.0)
		if o < 0:
			return 8.0
		var ax := Vector2(isl.ob_c[o], isl.ob_s[o])
		var k := f(0.62, 0.84)
		_stack(isl.ob_x[o], isl.ob_z[o], hx * k, hz * k, ax, isl.ob_y1[o] - 0.5, tall, style, chance)
		return step
	var ax := Vector2(n.y, -n.x)
	if not fits(p.x, p.y, hx, hz, ax, 0.4):
		return 8.0
	_stack(p.x, p.y, hx, hz, ax, lie(p.x, p.y, hx, hz, ax).x - 0.6, tall, style, chance)
	return step


func _stack(x: float, z: float, hx: float, hz: float, ax: Vector2, y: float, tall: float, style: int, chance: int) -> void:
	var look := look_of(style, 0, chance >> 8, chance)
	var parts := 1
	if style in [1, 4]:
		parts = 3 if tall > 90.0 else 2
	elif tall > 110.0 and chance & 1:
		parts = 2
	var shares: Array = [[1.0], [0.72, 0.28], [0.55, 0.28, 0.17]][parts - 1]
	for k in parts:
		var high: float = tall * shares[k]
		add(I.OB_TOWER, x, z, hx, hz, ax, y, y + high, look | (PART if k > 0 else 0) | (FLIP if k == parts - 1 else 0))
		y += high - 0.3
		hx *= 0.74
		hz *= 0.74


func _industry(edge: Vector2, n: Vector2, t: Vector2) -> float:
	var odds := _rng.randf()
	if odds < 0.62:
		var hx := f(12.0, 24.0)
		var hz := f(9.0, 17.0)
		var o := put(I.OB_SHED, edge + t * hx + n * (hz + f(4.0, 12.0)), n, hx, hz, 1, f(6.0, 11.0), _rng.randi_range(0, 3), 4.0, 5.0)
		if o < 0:
			return 11.0
		_open.append([edge + t * hx + n * (hz * 2.0 + 26.0), n, -1])
		return hx * 2.0 + f(6.0, 16.0)
	if odds < 0.78: # tanks
		var r := f(5.0, 9.5)
		var got := 0
		for k in 3:
			var p := edge + t * (r + k * (r * 2.0 + 3.0)) + n * (r + 7.0)
			if put(I.OB_TANK, p, n, r, r, 1, f(7.0, 13.0), 0, 2.0, 4.0) >= 0:
				got += 1
		return 10.0 + got * (r * 2.0 + 3.0)
	# A yard full of containers.
	var any := 0
	for i in 3:
		for j in 7:
			if _rng.randf() < 0.72:
				var high := _rng.randi_range(1, 3)
				any += int(put(I.OB_BOX, edge + t * (6.5 + i * 13.6) + n * (8.0 + j * 3.4 + (3.6 if j > 2 else 0.0)), n, 6.1, 1.22, high, 2.6 * high - 0.12, 0, 0.3, 2.5) >= 0)
	return 44.0 if any > 0 else 12.0


func _shops(edge: Vector2, n: Vector2, t: Vector2) -> float:
	var odds := _rng.randf()
	if odds < 0.42: # a row of shops behind its car park
		var hx := f(16.0, 30.0)
		if put(I.OB_SHOP, edge + t * hx + n * 27.0, n, hx, 7.0, 1, 5.2, 0, 3.0, 4.0) >= 0:
			_sign(edge + t * 3.0 + n * 1.6, n, 6.5, 0)
			return hx * 2.0 + 8.0
	elif odds < 0.55: # one very large one
		var hx := f(24.0, 34.0)
		if put(I.OB_SHOP, edge + t * hx + n * 48.0, n, hx, 18.0, 1, 8.5, 2, 3.0, 5.0) >= 0:
			_sign(edge + t * 3.0 + n * 1.6, n, 9.0, 2)
			return hx * 2.0 + 10.0
	elif odds < 0.69: # petrol
		if _petrol(edge, n, t):
			return 42.0
		if zone_at(edge.x, edge.y) != Layout.WILD and _enough(edge + t * 19.0, Rooms.PETROL):
			return _block(edge, n, t, I.STREET)
	elif odds < 0.78: # something to eat, to wear, or a haircut
		var hx := f(6.0, 9.0)
		var style := FOOD[_rng.randi() % 2] if odds < 0.75 else (Rooms.CLOTHES if odds < 0.767 else Rooms.HAIR)
		if _enough(edge + t * hx, style):
			if zone_at(edge.x, edge.y) != Layout.WILD:
				return _block(edge, n, t, I.STREET)
		elif _room(edge, n, t, hx + 5.0, 15.0, roundf(hx * 4.0) / 4.0, 5.0, 4.4, style, hx + 3.0) >= 0:
			_sign(edge + t * 2.0 + n * 1.6, n, 8.0, 1 if style in FOOD else style)
			return hx * 2.0 + 14.0
	elif odds < 0.87: # a motel round its yard
		var o := put(I.OB_SHOP, edge + t * 19.0 + n * 30.0, n, 18.0, 4.0, 2, 6.4, 5, 3.0, 4.0)
		if o >= 0:
			beside(o, -16.0, -13.0, 3.6, 9.0, I.OB_SHOP, isl.ob_y1[o], TURNED)
			_sign(edge + t * 36.0 + n * 1.6, n, 9.0, 5)
			return 46.0
	else:
		return _block(edge, n, t, I.STREET)
	return 12.0


## A building one can go into. The ground is made level first, from the pavement to a
## little behind it. -1 if there is no room, or if that would be too much of a slope.
func _room(edge: Vector2, n: Vector2, t: Vector2, along: float, back: float, hx: float, hz: float, tall: float, style: int, wide: float, in_town := false) -> int:
	var p := edge + t * along + n * back
	var ax := Vector2(n.y, -n.x)
	if not fits(p.x, p.y, hx, hz, ax, 0.05 if in_town else 3.0, 0.25 if in_town else 0.8):
		return -1
	var kerb := edge + t * along
	var y := roundf(isl.look(kerb.x, kerb.y, -1e9).x * 32.0) / 32.0
	if in_town: # its floor goes by the sidewalk, and that must not climb too much
		var walk := isl.ground(kerb.x - n.x * 0.4, kerb.y - n.y * 0.4, -1e9).x
		y = roundf(walk * 32.0) / 32.0
		for s: float in [-0.9, 0.9]:
			if absf(isl.ground(kerb.x + t.x * hx * s - n.x * 0.4, kerb.y + t.y * hx * s - n.y * 0.4, -1e9).x - y) > 0.3:
				return -1
	if style == Rooms.PETROL: # cars turn in all along its front
		for s: float in [-0.9, 0.9]:
			if absf(isl.look(kerb.x + t.x * hx * s, kerb.y + t.y * hx * s, -1e9).x - y) > 0.15:
				return -1
	var deep := (back + hz) * 0.5
	if not _pave(edge + t * along + n * deep, ax, wide, deep, y, 0.8 if in_town else 1.6):
		return -1
	var l := lie(p.x, p.y, hx, hz, ax)
	if l.y > y + 0.09 or l.x < y - 1.5:
		return -1
	var o := add(I.OB_SHOP, p.x, p.y, hx, hz, ax, l.x - 0.6, y + Rooms.STEP_UP + tall, look_of(style, 2 if in_town else 1, _rng.randi(), _rng.randi()))
	_rooms.append([o, y + Rooms.STEP_UP, l.x - 0.6])
	return o


## Levels the ground under a box and a little further. False if that is too much earth.
func _pave(p: Vector2, ax: Vector2, hx: float, hz: float, y: float, most := 1.6) -> bool:
	var change := {}
	var r := Vector2(hx, hz).length() + 14.0
	for j in range(maxi(int((p.y - r + I.HALF) / I.STEP), 0), mini(int((p.y + r + I.HALF) / I.STEP) + 1, I.N - 1) + 1):
		for i in range(maxi(int((p.x - r + I.HALF) / I.STEP), 0), mini(int((p.x + r + I.HALF) / I.STEP) + 1, I.N - 1) + 1):
			var d := Vector2(i * I.STEP - I.HALF, j * I.STEP - I.HALF) - p
			# Every height that has a say in what lies under the box.
			if absf(d.dot(ax)) < hx + 16.0 and absf(ax.cross(d)) < hz + 16.0:
				if absf(isl.h[j * I.N + i] - y) > most:
					return false
				if absf(_level.get(j * I.N + i, y) - y) > 0.1:
					return false # the ground of a neighbour, who lies higher or lower
				if absf(isl.h[j * I.N + i] - y) > 0.03:
					for q: int in [0, -1, -I.M, -I.M - 1]:
						if isl._fine_of[clampi(mini(j, I.M - 1) * I.M + mini(i, I.M - 1) + q, 0, I.M * I.M - 1)] >= 0:
							return false # somebody lives there
				change[j * I.N + i] = true
	for k: int in change:
		if not _level.has(k):
			_level[k] = y
			isl.h[k] = y
	for j in range(maxi(int((p.y - r + I.HALF) / I.STEP), 0), mini(int((p.y + r + I.HALF) / I.STEP), I.M - 1) + 1):
		for i in range(maxi(int((p.x - r + I.HALF) / I.STEP), 0), mini(int((p.x + r + I.HALF) / I.STEP), I.M - 1) + 1):
			var d := Vector2((i + 0.5) * I.STEP - I.HALF, (j + 0.5) * I.STEP - I.HALF) - p
			if absf(d.dot(ax)) < hx + 2.0 and absf(ax.cross(d)) < hz + 2.0:
				isl.use[j * I.M + i] = I.PLAZA
	return true


## Ramps to jump off with a car, each before something worth jumping over: x, z of the high
## end, and which way one leaves it. tools/world/jumps.gd has found them: there is an even
## run-up behind them, and an even piece of land where one comes down.
const JUMPS: Array[Vector3] = [
	Vector3(-4345, 302, 5.57), Vector3(-4001, -3055, 0.15), Vector3(4262, -2722, 5.56), Vector3(-4317, 2448, 3.91), Vector3(927, 4493, 2.33), Vector3(4689, -1610, 5.79),
	Vector3(2437, -3449, 6.07), Vector3(1220, -3326, 6.09), Vector3(3650, -1488, 4.83), Vector3(-3984, 283, 1.74), Vector3(-3884, 783, 5.52), Vector3(2751, 1136, 2.42),
	Vector3(-2914, -661, 2.94), Vector3(1767, -100, 6.08), Vector3(503, -1185, 5.56), Vector3(4250, 1252, 1.49)]
const JUMP_PARTS: Array[Vector2] = [Vector2(4.5, 0.36), Vector2(4.5, 0.82), Vector2(5.0, 1.3)] ## long, and how much higher at its end

func _jumps() -> void:
	var made := 0
	for j in JUMPS:
		var way := Vector2.from_angle(j.z)
		var from := Vector2(j.x, j.y)
		for part in JUMP_PARTS:
			from -= way * part.x
		var y := isl.ground(from.x, from.y).x
		var end := isl.ground(j.x, j.y).x
		var free := true
		for m in 8:
			var p := from + way * m * 2.0
			var g := isl.ground(p.x, p.y)
			free = free and g.y != I.WATER and isl.road_room(p.x, p.y) > 2.7 and isl.push_out(p.x, p.y, 3.0, g.x + 0.4, g.x + 3.5).distance_to(p) < 0.01
		if not free:
			print("  no room for the ramp at %s" % j)
			continue
		var lean := (end - y) / 14.0 # it stands on the ground as that is
		for k in JUMP_PARTS.size():
			var part := JUMP_PARTS[k]
			var up := part.y + lean * part.x
			var mid := from + way * part.x * 0.5
			var low := minf(lie(mid.x, mid.y, part.x * 0.5, 2.7, way).x, y) - 0.5
			_line(I.OB_JUMP, mid, part.x, 2.7, way, y, y + up, 0.0, 0.0, int(k == JUMP_PARTS.size() - 1))
			isl.ob_y0[-1] = low
			if y - low > 0.8: # what is under it is solid
				add(I.OB_JUMP, mid.x, mid.y, part.x * 0.5 - 0.1, 2.6, way, low, y - 0.12, 2)
			from += way * part.x
			y += up
		made += 1
		_clear_flight(Vector2(j.x, j.y), way)
	print("  %d ramps to jump off" % made)


## No tree stands where cars come from and where they fly.
func _clear_flight(lip: Vector2, way: Vector2) -> void:
	for t in range(isl.tree_x.size() - 1, -1, -1):
		var d := Vector2(isl.tree_x[t], isl.tree_z[t]) - lip
		if isl.tree_kind[t] != I.T_BUSH and absf(way.cross(d)) < 4.0 and way.dot(d) > -45.0 and way.dot(d) < 80.0:
			isl.tree_x.remove_at(t)
			isl.tree_z.remove_at(t)
			isl.tree_kind.remove_at(t)


## Where there is to be a police station and where a garage, each somewhere near: they need
## so much room that they come first, and all the houses go round them.
const HALLS: Array[Array] = [
	[Rooms.POLICE, [Vector2(-4328, -642), Vector2(-566, -1690), Vector2(-1796, -3228), Vector2(638, -3758), Vector2(3127, -2871), Vector2(2800, -446), Vector2(3787, 952),
			Vector2(-2926, 2845), Vector2(1213, 3846), Vector2(-285, 2544), Vector2(3421, 3567), Vector2(1745, 2001), Vector2(-1997, 1037)]],
	[Rooms.GARAGE, [Vector2(-2100, 2350), Vector2(760, 1650), Vector2(420, 3620), Vector2(2900, 2450), Vector2(-4180, -560), Vector2(720, -3700), Vector2(2900, -540), Vector2(3700, 760), Vector2(2950, -3050)]],
]

func _great_halls() -> void:
	for kind in HALLS:
		var style: int = kind[0]
		var half := Vector2(14.0, 7.0) if style == Rooms.POLICE else Vector2(9.0, 6.0)
		for want: Vector2 in kind[1]:
			var spots: Array[Array] = [] # how far off, road, how far along it, side
			for e in isl.edge_a.size():
				if isl.edge_cls[e] not in [I.AVENUE, I.STREET, I.LANE] or Vector2(isl.pt_x[isl.edge_first[e]], isl.pt_z[isl.edge_first[e]]).distance_to(want) > 900.0:
					continue
				var s := 10.0
				var l := _long(e) - half.x * 2.0 - 12.0
				while s < l:
					var off := (_place(e, s + half.x)[0] as Vector2).distance_to(want)
					if off < 480.0:
						spots.append([off, e, s, 1.0])
						spots.append([off + 0.1, e, s, -1.0])
					s += 7.0
			spots.sort()
			var done := false
			for q in spots:
				if _hall(style, half, q[1], q[2], q[3]):
					print("  %s at %s, %.0f m from where it was wanted" % [["police station", "garage"][int(style == Rooms.GARAGE)], _halls[-1][3], q[0]])
					done = true
					break
			if not done:
				print("  NO ROOM for a hall of style %d at %s" % [style, want])


func _hall(style: int, half: Vector2, e: int, s: float, side: float) -> bool:
	var at := _place(e, s)
	var end := _place(e, s + half.x * 2.0)
	var t: Vector2 = at[1]
	if at[2] or end[2] or t.dot(end[1]) < 0.9995:
		return false
	var n := Vector2(-t.y, t.x) * side
	var edge: Vector2 = at[0] + n * (I.ROAD_HALF[isl.edge_cls[e]] + I.ROAD_WALK[isl.edge_cls[e]])
	for off: float in [0.0, half.x, half.x * 2.0]:
		var inside := edge + t * off + n * half.y
		if isl.use_at(inside.x, inside.y) in [I.PARK, I.SEA] or zone_at(inside.x, inside.y) == Layout.WILD:
			return false
	for h in _halls:
		if isl.ob_look[h[0]] & 15 == style and (h[3] as Vector2).distance_to(edge) < 900.0:
			return false
	var before := _rooms.size()
	_rng.seed = hash([style, roundi(edge.x), roundi(edge.y)])
	var o := _room(edge, n, t, half.x + 0.3, half.y + (0.35 if style == Rooms.POLICE else 10.0), half.x, half.y, 4.4, style, half.x + 0.6, style == Rooms.POLICE)
	if o < 0:
		return false
	_halls.append(_rooms.pop_back() + [edge + t * half.x])
	assert(_rooms.size() == before)
	return true


## So far each of them was a solid box, which kept everything else away. Now that is
## put under the ground, and Rooms says what stands there instead.
func _open_rooms() -> void:
	for r in _rooms:
		var o: int = r[0]
		isl.room_ob.append(o)
		isl.room_y.append(r[1])
		isl.room_low.append(roundf(r[2] * 16.0) / 16.0)
		isl.room_top.append(isl.ob_y1[o])
		isl.ob_y1[o] = isl.ob_y0[o] - 60.0
		isl.ob_y0[o] = isl.ob_y1[o] - 1.0
	print("  %d buildings to go into" % _rooms.size())


func _petrol(edge: Vector2, n: Vector2, t: Vector2) -> bool:
	if _enough(edge + t * 19.0, Rooms.PETROL) or _room(edge, n, t, 19.0, 27.0, 8.0, 4.5, 4.2, Rooms.PETROL, 18.0) < 0:
		return false
	var o := isl.ob_x.size() - 1
	var p := edge + t * 19.0 + n * 11.0
	var ax := Vector2(n.y, -n.x)
	if fits(p.x, p.y, 8.0, 4.6, ax, 1.0):
		var y := lie(p.x, p.y, 8.0, 4.6, ax).y
		add(I.OB_CANOPY, p.x, p.y, 8.5, 4.8, ax, y + 4.6, y + 5.5, isl.ob_look[o])
		for s: float in [-5.0, 5.0]:
			add(I.OB_LEG, p.x + ax.x * s, p.y + ax.y * s, 0.9, 0.35, ax, y - 0.5, y + 4.6, 1)
	_sign(edge + t * 2.0 + n * 1.6, n, 8.0, 4)
	return true


func _sign(p: Vector2, n: Vector2, tall: float, what: int) -> void:
	if fits(p.x, p.y, 0.3, 0.3, Vector2(1, 0), 0.6, 0.2):
		var y := isl.ground(p.x, p.y, -1e9).x
		add(I.OB_SIGN, p.x, p.y, 0.22, 0.22, Vector2(n.y, -n.x), y - 0.4, y + tall, look_of(what, 0, _rng.randi(), _rng.randi()))


func _trailer(edge: Vector2, n: Vector2) -> float:
	var hx := f(2.0, 2.3)
	var hz := f(5.0, 7.5)
	var t := Vector2(n.y, -n.x)
	# They stand end on to the road, a little askew.
	var m := n.rotated(f(-0.25, 0.25))
	if _bridge < 6.0:
		return 6.0
	if _rng.randf() < 0.88 and put(I.OB_TRAILER, edge + n * (hz + f(3.0, 6.0)), m, hx, hz, 1, 2.9, _rng.randi_range(0, 3), 1.8, 3.0) < 0:
		return 6.0
	_open.append([edge + n * 24.0 + t * 5.0, n, -2])
	return f(10.0, 15.0)


# ------------------------------------------------------------ out in the country

func _country(e: int, side: float) -> void:
	var l := _long(e)
	var s := f(30.0, 200.0)
	while s < l - 25.0:
		var at := _place(e, s)
		var t: Vector2 = at[1]
		var n := Vector2(-t.y, t.x) * side
		var edge: Vector2 = at[0] + n * 4.3
		var there := edge + n * 45.0
		if at[2] or zone_at(there.x, there.y) != Layout.WILD:
			if zone_at(edge.x + n.x * 14.0, edge.y + n.y * 14.0) == Layout.TOWN:
				s += _row(edge + n * 3.0, n, t, I.STREET, false) if _rng.randf() < 0.6 else _shops(edge, n, t)
			elif zone_at(edge.x + n.x * 14.0, edge.y + n.y * 14.0) in [Layout.BEACH, Layout.SUBURB, Layout.VILLAS]:
				_bridge = _to_bridge(e, s)
				s += _home(edge, n, t, [BUNGALOW, RANCH, SPANISH, CRAFTSMAN], 7.0)
			else:
				s += 30.0
			continue
		_bridge = _to_bridge(e, s)
		var u := isl.use_at(there.x, there.y)
		var odds := _rng.randf()
		if u in [I.FIELD_A, I.FIELD_B, I.FIELD_C, I.FOREST] and odds < 0.75:
			_farm(edge, n, t)
			s += f(130.0, 330.0)
		elif odds < 0.1:
			_petrol(edge, n, t)
			s += f(300.0, 600.0)
		elif odds < 0.22:
			_shops(edge, n, t)
			s += f(200.0, 400.0)
		elif odds < 0.6:
			_home(edge + n * f(4.0, 18.0), n, t, [CABIN, CABIN, FARMHOUSE, RANCH, MODERN] if u == I.FOREST else ([STILTS, BUNGALOW, MODERN] if u == I.BEACH else [RANCH, FARMHOUSE, CABIN, SPANISH]), 7.0)
			s += f(90.0, 260.0)
		elif odds < 0.75:
			_billboard(edge + n * 5.0, t)
			s += f(120.0, 300.0)
		else:
			s += f(80.0, 200.0)


func _farm(edge: Vector2, n: Vector2, t: Vector2) -> void:
	_home(edge + n * f(8.0, 16.0), n, t, [FARMHOUSE], 5.0)
	var o := put(I.OB_BARN, edge + t * f(24.0, 32.0) + n * f(24.0, 34.0), n if _rng.randf() < 0.5 else t, f(6.0, 8.0), f(9.0, 13.0), 1, f(5.5, 7.5), _rng.randi_range(0, 2), 4.0, 4.0)
	if o < 0:
		return
	for k in _rng.randi_range(0, 3):
		var p := Vector2(isl.ob_x[o], isl.ob_z[o]) + n * (18.0 + k * 1.5) + t * (k * 7.6 - 6.0)
		put(I.OB_SILO, p, n, 2.9, 2.9, 1, f(11.0, 17.0), 0, 0.6, 3.0)
	if _rng.randf() < 0.6:
		put(I.OB_SHED, edge + t * 60.0 + n * f(20.0, 30.0), n, f(8.0, 13.0), f(5.0, 7.0), 1, 5.0, 1, 4.0, 4.0)


func _billboard(p: Vector2, t: Vector2) -> void:
	if fits(p.x, p.y, 0.4, 0.4, t, 3.0):
		var y := isl.ground(p.x, p.y, -1e9).x
		add(I.OB_SIGN, p.x, p.y, 0.35, 0.35, t, y - 0.5, y + 10.5, look_of(8, 0, _rng.randi(), _rng.randi()))


# ------------------------------------------------------------ bridges, harbour, landmarks

func _rails() -> void:
	var gores := Gore.all(isl)
	for e in isl.edge_a.size():
		var cls := isl.edge_cls[e]
		for run: Array in _lines.of(e):
			var from: Vector3 = run[0]
			var to: Vector3 = run[1]
			var r0 := Vector2(from.x, from.z)
			var r1 := Vector2(to.x, to.z)
			var t := (r1 - r0).normalized()
			var n := Vector2(-t.y, t.x) * (run[2] as float)
			# Short where it is steep, for what one runs into is level.
			var parts := maxi(ceili(absf(to.y - from.y) / 0.4), 1)
			var y0 := from.y
			for q in parts:
				var r := r0.lerp(r1, (q + 1.0) / parts)
				var y1 := _lines.beside(r - n * 0.5, lerpf(from.y, to.y, (q + 1.0) / parts)) if q < parts - 1 else to.y
				_line(I.OB_RAIL, r0.lerp(r1, (q + 0.5) / parts), r0.distance_to(r1) / parts, 0.14, t, y0, y1, 1.0, 0.95, cls)
				y0 = y1
		var since := 0.0
		var done := 0.0
		for p in range(isl.edge_first[e], isl.edge_first[e + 1] - 1):
			var a := Vector2(isl.pt_x[p], isl.pt_z[p])
			var b := Vector2(isl.pt_x[p + 1], isl.pt_z[p + 1])
			var yb := isl.pt_y[p + 1]
			var t := (b - a).normalized()
			var long := a.distance_to(b)
			done += long
			if isl.pt_deck[p] == 0:
				continue
			since += long
			var ground := isl.land_y(b.x, b.y)
			if since > 31.0 and yb - ground > 3.6 and not (cls == I.RAMP and _beside_freeway(e, done, gores)):
				var thick := 1.1 if cls == I.HIGHWAY else 0.8
				if isl.road_room(b.x, b.y) < 9.0 and _under_free(b, thick + 0.8, yb):
					add(I.OB_LEG, b.x, b.y, thick, thick, t, ground - 3.0, yb - 1.1, 0)
					since = 0.0
	_noses(gores)
	_median()


## The wall between the two halves of the highway. Where these are bridges each has a
## barrier of its own on that side, and the wall parts into the two.
func _median() -> void:
	var many := int(lay.ring_long / 14.0)
	var each := lay.ring_long / many
	var there: Array[bool] = []
	for m in many:
		var p := lay.ring_place((m + 0.5) * each)
		var room := isl.land_y(p.x, p.y) > 0.0
		for d: float in [-0.5, 0.0, 0.5, 1.0, 1.5]: # also some way before and after it, to part in
			room = room and _inner((m + d) * each, 1.0) == Vector3.INF and _inner((m + d) * each, -1.0) == Vector3.INF
		there.append(room)
	var parted := 0
	for m in many:
		if not there[m]:
			continue
		var from := _median_at(m * each)
		var to := _median_at((m + 1) * each)
		var low := minf(isl.land_y(from.x, from.z), isl.land_y(to.x, to.z))
		_line(I.OB_WALL, Vector2(from.x + to.x, from.z + to.z) * 0.5, Vector2(from.x - to.x, from.z - to.z).length(), 0.25, Vector2(to.x - from.x, to.z - from.z).normalized(), from.y, to.y, clampf(minf(from.y, to.y) - low + 0.6, 1.5, 6.0), 0.95, 0)
		for way: int in [-1, 1]:
			if there[posmod(m + way, many)]:
				continue
			var at := from if way < 0 else to
			var s := (m if way < 0 else m + 1) * each
			for side: float in [-1.0, 1.0]:
				for d in range(12, 160):
					var on := _inner(s + way * d * 0.5, side)
					if on != Vector3.INF:
						for back in 9: # to where it begins
							var before := _inner(s + way * (d * 0.5 - back * 0.06), side)
							on = before if before != Vector3.INF else on
						var v := Vector2(on.x - at.x, on.z - at.z)
						_line(I.OB_WALL, Vector2(at.x + on.x, at.z + on.z) * 0.5, v.length(), 0.2, v.normalized(), at.y, on.y, 3.5, 0.95, 0)
						parted += 1
						break
	# Where there is no room for that between two bridges, the barriers simply run on.
	var filled := 0
	for side: float in [-1.0, 1.0]:
		var last := -1.0
		var s := 0.0
		while s < lay.ring_long:
			if there[mini(int(s / each), many - 1)]:
				last = -1.0
			elif _inner(s, side) != Vector3.INF:
				if last >= 0.0 and s - last > 1.2:
					filled += 1
					var before := _inner(last, side)
					var n := ceili((s - last) / 12.0)
					for q in n:
						var at := lerpf(last, s, (q + 1.0) / n)
						var p := lay.ring_place(at)
						var way := lay.ring_way(at)
						var right := Vector2(-way.y, way.x) * side
						var next := _inner(s, side) if q == n - 1 else Vector3(p.x + right.x * 2.42, _lines.beside(p + right * 3.0, grade.ring_height(p)), p.y + right.y * 2.42)
						var v := Vector2(next.x - before.x, next.z - before.z)
						_line(I.OB_WALL, Vector2(before.x + next.x, before.z + next.z) * 0.5, v.length(), 0.14, v.normalized(), before.y, next.y, 2.5, 0.95, 0)
						before = next
				last = s
			s += 0.5
	print("  the wall between the lanes parts at %d places, and %d gaps are closed" % [parted, filled])


func _median_at(s: float) -> Vector3:
	var p := lay.ring_place(s)
	return Vector3(p.x, _between(p, lay.ring_way(s)), p.y)


## The barrier on the inner side of one half of the highway, as high as the road is there, or
## INF where there is none.
func _inner(s: float, side: float) -> Vector3:
	var p := lay.ring_place(s)
	var way := lay.ring_way(s)
	var y := grade.ring_height(p)
	for off: float in [2.42, 2.1, 2.75]:
		var q := p + Vector2(-way.y, way.x) * side * off
		for o in isl.cells[I._cell(q.x, q.y)]:
			if isl.ob_kind[o] != I.OB_RAIL or absf(isl.ob_y1[o] - y) > 3.0:
				continue
			var ax := Vector2(isl.ob_c[o], isl.ob_s[o])
			var d := q - Vector2(isl.ob_x[o], isl.ob_z[o])
			if absf(d.dot(ax)) < isl.ob_hx[o] and absf(d.cross(ax)) < 0.25:
				var on := Vector2(isl.ob_x[o], isl.ob_z[o]) + ax * d.dot(ax)
				return Vector3(on.x, _lines.beside(on + Vector2(-way.y, way.x) * side * 0.6, y), on.y)
	return Vector3.INF


## Whether a ramp still lies on the freeway there, which has pillars of its own.
func _beside_freeway(e: int, s: float, gores: Array[Gore]) -> bool:
	for g in gores:
		if g.ramp == e:
			var long := 0.0
			for p in range(isl.edge_first[e], isl.edge_first[e + 1] - 1):
				long += Vector2(isl.pt_x[p + 1] - isl.pt_x[p], isl.pt_z[p + 1] - isl.pt_z[p]).length()
			if (s if g.leaves else long - s) < Gore.TAPER:
				return true
	return false


## Where a ramp has left the freeway: a cushion before the end of the two barriers, for
## those who cannot make up their minds, and behind it the sign that says EXIT.
func _noses(gores: Array[Gore]) -> void:
	for g in gores:
		if not g.leaves:
			continue
		var side := Vector2(-g.way.y, g.way.x)
		var p := Vector2(g.tip.x, g.tip.z)
		var deck := false
		for o in isl.cells[I._cell(p.x, p.y)]:
			deck = deck or isl.ob_kind[o] == I.OB_RAIL and Vector2(isl.ob_x[o] - p.x, isl.ob_z[o] - p.y).length() < 9.0
		if deck:
			var at := p - g.way * 1.6
			add(I.OB_CUSHION, at.x, at.y, 1.75, 0.45, g.way, g.tip.y - 0.4, g.tip.y + 0.95)
		var far := p + g.way * 9.0
		var y := g.tip.y if deck else isl.ground(far.x, far.y, g.tip.y + 1.0).x
		far += side * (g.off(g.nose) - Gore.NOSE + 0.6)
		add(I.OB_SIGN, far.x, far.y, 0.12, 0.7, g.way, y - 1.0, y + 3.7, look_of(15, 0, 0, 0))


## How high the highway is where its two halves meet, for each of them leans by itself.
func _between(p: Vector2, way: Vector2) -> float:
	var y := grade.ring_height(p)
	var sum := 0.0
	for side: float in [-4.0, 4.0]:
		sum += _lines.beside(p + Vector2(-way.y, way.x) * side, y)
	return sum * 0.5


## A piece of railing, wall or hedge that runs along with the ground: `ya` is how high that
## is at the end it comes from and `yb` at the other. See Island.line_of.
func _line(kind: int, mid: Vector2, long: float, half: float, t: Vector2, ya: float, yb: float, deep: float, tall: float, look: int) -> int:
	var hx := roundf((long * 0.5 + (0.15 if kind != I.OB_HEDGE else 0.0)) * 32.0) / 32.0
	var up := clampi(roundi((yb - ya) / long * hx * 2.0 * 64.0), -32768, 32767)
	var top := (ya + yb) * 0.5 + absf(up) / 128.0 * (1.0 if kind != I.OB_JUMP else -1.0) + tall
	var y1 := floorf(top * 16.0) / 16.0
	if kind != I.OB_HEDGE:
		look |= clampi(roundi((top - y1) * 1024.0), 0, 63) << 10
	return add(kind, mid.x, mid.y, hx, half, t, minf(ya, yb) - deep, y1 if kind != I.OB_HEDGE else top, look & 0xFFFF | up << 16)


## Where a road is cut into a hillside a wall of brick, block or stone holds back the
## earth here and there, above all in bends. Behind it the ground is level as far as the
## hillside goes on. Most cuts stay as they are.
func _retain() -> void:
	var many := 0
	var long := 0.0
	for e in isl.edge_a.size():
		var cls := isl.edge_cls[e]
		var first := isl.edge_first[e]
		var n := isl.edge_first[e + 1] - first
		if cls == I.PIER or cls == I.TRACK or n < 6:
			continue
		var out: float = I.ROAD_HALF[cls] + I.ROAD_WALK[cls] + (0.2 if I.ROAD_WALK[cls] > 0.0 else 1.1)
		var town := cls == I.AVENUE or cls == I.STREET or cls == I.LANE
		var least := 1.5 if town else 2.4
		for side: float in [-1.0, 1.0]:
			var foot := _lines.line(e, side * out)
			var away := PackedVector2Array() # from the road, at each point
			var high := PackedFloat32Array() # the wall, 0 where there cannot be one
			var deep := PackedFloat32Array() # how far behind it the hillside comes up to its top
			for k in n:
				var p := first + k
				var a := foot[maxi(k - 1, 0)]
				var b := foot[mini(k + 1, n - 1)]
				var way := Vector2(b.x - a.x, b.z - a.z).normalized()
				away.append(Vector2(-way.y, way.x) * side)
				high.append(0.0)
				deep.append(0.0)
				if k < 2 or k > n - 3 or isl.pt_deck[p] == 1 or isl.pt_deck[p - 1] == 1 or isl.pt_deck[p + 1] == 1:
					continue
				var at := Vector2(foot[k].x, foot[k].z)
				var far := at + away[k] * 7.5
				var rise := isl.look(far.x, far.y, -1e9).x - foot[k].y
				if rise < least:
					continue
				var h := clampf(rise * 0.62, 1.2, 2.4 if town else 3.1)
				while h >= 1.1:
					var back := _hill_reaches(at, away[k], foot[k].y + h)
					if back < 5.2:
						high[k] = h
						deep[k] = back
						break
					h -= 0.25
			var k := 0
			while k < n:
				var from := k
				while k < n and high[k] > 0.0:
					k += 1
				if k - from >= 3:
					var turn := 0.0
					for q in range(from + 1, k - 1):
						turn += Vector2(foot[q].x - foot[q - 1].x, foot[q].z - foot[q - 1].z).angle_to(Vector2(foot[q + 1].x - foot[q].x, foot[q + 1].z - foot[q].z))
					var luck := hash([e, from, side]) % 100
					if luck < (62 if absf(turn) > 0.35 else (36 if town else 24)):
						many += 1
						long += _bank(e, foot, away, high, deep, from, mini(k - 1, from + 14), side)
				k = maxi(k, from + 1)
	print("  %d walls hold back a hillside, %.1f km in all" % [many, long / 1000.0])


## How far from the foot of a wall the hillside is as high as its top.
func _hill_reaches(at: Vector2, away: Vector2, top: float) -> float:
	var far := 0.4
	while far < 7.0:
		var p := at + away * far
		if isl.look(p.x, p.y, -1e9).x > top - 0.05:
			return far
		far += 0.3
	return 99.0


## One such wall from point to point of its road. How many metres of it there was room for.
func _bank(e: int, foot: PackedVector3Array, away: PackedVector2Array, high: PackedFloat32Array, deep: PackedFloat32Array, from: int, to: int, side: float) -> float:
	var cls := isl.edge_cls[e]
	var r := hash([e, from, side, 3])
	var stuff: int
	match cls: # 0 brick, 1 blocks, 2 rough stone
		I.HIGHWAY, I.RAMP:
			stuff = 1
		I.RURAL:
			stuff = [1, 2, 0, 1, 2][r % 5]
		_:
			stuff = [0, 1, 0, 2, 0, 1][r % 6]
	var look := stuff | (r >> 8 & 63) << 4
	var done := 0.0
	for k in range(from, to):
		var a := Vector2(foot[k].x, foot[k].z)
		var b := Vector2(foot[k + 1].x, foot[k + 1].z)
		var way := (b - a).normalized()
		var out := Vector2(-way.y, way.x) * side
		# It is lower where it begins and ends.
		var ta := foot[k].y + (minf(high[k], 1.3) if k == from else high[k])
		var tb := foot[k + 1].y + (minf(high[k + 1], 1.3) if k + 1 == to else high[k + 1])
		var back := maxf(deep[k], deep[k + 1])
		for q: float in [0.25, 0.5, 0.75]:
			back = maxf(back, _hill_reaches(a.lerp(b, q), out, lerpf(ta, tb, q)))
		if back > 6.8:
			continue
		var hz := (back + 0.7) * 0.5
		var parts := maxi(ceili(absf(tb - ta) / 0.45), 1)
		for q in parts:
			var from_t := float(q) / parts
			var to_t := (q + 1.0) / parts
			# Round the outside of a bend the pieces would part from each other at their back.
			if q == 0 and k > from:
				from_t -= maxf(-away[k].dot(way) / away[k].dot(out), 0.0) * hz * 2.0 / a.distance_to(b)
			if q == parts - 1 and k + 1 < to:
				to_t += maxf(away[k + 1].dot(way) / away[k + 1].dot(out), 0.0) * hz * 2.0 / a.distance_to(b)
			var pa := a.lerp(b, from_t)
			var pb := a.lerp(b, to_t)
			var long := pa.distance_to(pb)
			var mid := (pa + pb) * 0.5 + out * hz
			var ax := way * side
			var free := isl.land_y(mid.x, mid.y) > I.WATER_Y + 1.0
			for x: float in [0.0, 0.5, 1.0]:
				for z: float in [0.0, 1.0, 2.0]:
					var g := pa.lerp(pb, x) + out * hz * z
					free = free and isl.road_room(g.x, g.y) > 0.1
			if not free or not _nothing_at(mid, long * 0.5 - 0.1, hz, ax, -1, true, I.OB_BANK):
				continue
			var ya := lerpf(ta, tb, from_t)
			var yb := lerpf(ta, tb, to_t)
			var hx := roundf((long * 0.5 + 0.03) * 32.0) / 32.0
			var up := roundi((yb - ya) / long * hx * 2.0 * 64.0 * side)
			var low := (ya + yb) * 0.5 - absf(up) / 128.0
			var y1 := floorf(low * 16.0) / 16.0
			add(I.OB_BANK, mid.x, mid.y, hx, hz, ax, minf(foot[k].y, foot[k + 1].y) - 0.8, y1, look | clampi(roundi((low - y1) * 1024.0), 0, 63) << 10 | up << 16)
			done += long
	return done


## At last every lane is rolled along, and what stands in it goes: railings where a ramp
## leaves a bridge, trees that would poke through one.
func _clear_ways() -> void:
	var graph := RoadGraph.new(isl)
	var bad := {}
	var trees := {}
	var other := 0
	var here := {}
	for t in isl.tree_x.size():
		var c := I._cell(isl.tree_x[t], isl.tree_z[t])
		if not here.has(c):
			here[c] = PackedInt32Array()
		here[c].append(t)
	for e in isl.edge_a.size():
		if isl.edge_cls[e] == I.PIER:
			continue
		var all: Array = graph.lanes_of(e).duplicate()
		all.append_array(graph.next_of(all[0]))
		if all[0].dir != all[-1].dir:
			all.append_array(graph.next_of(all[-1]))
		for l: RoadGraph.Lane in all:
			var y := l.pts[0].y
			var s := 0.0
			while s < l.length:
				var p := l.place(s)
				y = isl.look(p.x, p.z, y + 0.5).x
				for c: Vector2 in [Vector2(p.x, p.z), Vector2(p.x + 1.2, p.z), Vector2(p.x - 1.2, p.z), Vector2(p.x, p.z + 1.2), Vector2(p.x, p.z - 1.2)]:
					for o in isl.cells[I._cell(c.x, c.y)]:
						if isl.ob_y1[o] < y + 0.3 or isl.ob_y0[o] > y + 4.4 or bad.has(o):
							continue
						var dx := p.x - isl.ob_x[o]
						var dz := p.z - isl.ob_z[o]
						if absf(dx * isl.ob_c[o] + dz * isl.ob_s[o]) < isl.ob_hx[o] + 1.15 and absf(dz * isl.ob_c[o] - dx * isl.ob_s[o]) < isl.ob_hz[o] + 1.15:
							bad[o] = true
							other += int(isl.ob_kind[o] != I.OB_RAIL and isl.ob_kind[o] != I.OB_WALL)
					for t: int in here.get(I._cell(c.x, c.y), PackedInt32Array()):
						if Vector2(isl.tree_x[t] - p.x, isl.tree_z[t] - p.z).length_squared() < 4.0:
							trees[t] = true
				s += 1.0
	graph.forget()
	for t: int in trees:
		isl.tree_kind[t] = I.T_BUSH
	print("  in the way: %d railings and walls, %d other things, %d trees" % [bad.size() - other, other, trees.size()])
	for o: int in bad: # sunk out of the way, so that all the others keep their numbers
		isl.ob_y1[o] = isl.ob_y0[o] - 40.0
		isl.ob_y0[o] = isl.ob_y1[o] - 1.0


## Whether a place at the edge of a bridge is on another road at the same height.
func _other_road(e: int, p: Vector2, y: float) -> bool:
	var c := clampi(int((p.y + I.HALF) / I.STEP), 0, I.M - 1) * I.M + clampi(int((p.x + I.HALF) / I.STEP), 0, I.M - 1)
	for n in range(isl._first[c], isl._first[c + 1]):
		var s := isl._segs[n]
		if isl.seg_edge[s] == e:
			continue
		var a := Vector2(isl._sx[s], isl._sz[s])
		var d := Vector2(isl._sdx[s], isl._sdz[s])
		var t := clampf((p - a).dot(d) * isl._sinv[s], 0.0, 1.0)
		if p.distance_to(a + d * t) < isl._sout[s] - 0.05 and absf(isl._sy[s] + isl._sdy[s] * t - y) < 2.5:
			return true
	return false


## No road below, for a pillar.
func _under_free(p: Vector2, r: float, y: float) -> bool:
	for a in 8:
		var q := p + Vector2.from_angle(a * TAU / 8.0) * r
		var g := isl.ground(q.x, q.y, y - 3.5)
		if g.y == I.ROAD or g.y == I.PAVING:
			return false
	return true


func _harbour() -> void:
	# What the yards behind the sheds are full of.
	for l in _open:
		if l[2] == -1:
			for i in 3:
				for j in 5:
					if _rng.randf() < 0.6:
						var high := _rng.randi_range(1, 3)
						var n: Vector2 = l[1]
						put(I.OB_BOX, l[0] + Vector2(n.y, -n.x) * (i * 13.4 - 13.4) + n * (j * 3.2 - 8.0), n, 6.1, 1.22, high, 2.6 * high - 0.12, 0, 0.3, 2.5)
	for e in isl.edge_a.size():
		if isl.edge_cls[e] != I.PIER:
			continue
		var a := Vector2(isl.pt_x[isl.edge_first[e]], isl.pt_z[isl.edge_first[e]])
		var b := Vector2(isl.pt_x[isl.edge_first[e + 1] - 1], isl.pt_z[isl.edge_first[e + 1] - 1])
		var t := (b - a).normalized()
		var n := Vector2(-t.y, t.x)
		var y := isl.pt_y[isl.edge_first[e]]
		var fun := absf(a.x - 780.0) < 200.0 and a.y > 0.0
		var small := a.y < 0.0
		var long := a.distance_to(b)
		var s := 45.0
		# The end of a pier has a railing, too.
		add(I.OB_RAIL, b.x, b.y, 13.0, 0.14, n, y - 1.0, y + 0.95, I.PIER)
		while s < long - 30.0:
			var p := a + t * s
			if fun: # booths and rides on both sides
				for side: float in [-1.0, 1.0]:
					if _rng.randf() < 0.85:
						_on_pier(I.OB_SHOP, p + n * side * 8.6, n * side, f(4.0, 6.5), 2.8, y, f(3.4, 5.0), 6)
				s += 16.0
			elif small:
				if _rng.randf() < 0.6:
					_on_pier(I.OB_SHOP, p + n * 9.0, n, 3.5, 2.4, y, 3.6, 7)
				s += 26.0
			else:
				for lane: float in [-9.6, -6.6, 6.6, 9.6]:
					if _rng.randf() < 0.55:
						var high := _rng.randi_range(1, 3)
						_on_pier(I.OB_BOX, p + n * lane, n, 6.1, 1.22, y, 2.6 * high - 0.12, 0, high)
				s += 13.6
				if int(s / 13.6) % 6 == 3:
					s += 4.0
					p = a + t * s
					isl.cranes.append(Vector3(p.x, y, p.y))
					isl.crane_yaws.append(-atan2(n.y, n.x))
					for c: Vector2 in [Vector2(-11.5, -4), Vector2(11.5, -4), Vector2(11.5, 4), Vector2(-11.5, 4)]:
						var q := p + n * c.x + t * c.y
						add(I.OB_CRANE, q.x, q.y, 0.5, 0.5, n, y - 0.5, y + 24.0, 0)
					s += 12.0


func _on_pier(kind: int, p: Vector2, n: Vector2, hx: float, hz: float, y: float, tall: float, style: int, floors := 1) -> void:
	add(kind, p.x, p.y, hx, hz, Vector2(n.y, -n.x), y - 0.3, y + tall, look_of(style, floors, _rng.randi(), _rng.randi()))


func _landmarks() -> void:
	# Lighthouses on the capes, masts and a dome on the heights.
	for want: Vector2 in [Vector2(-4600, 3000), Vector2(4950, -1700), Vector2(-3300, -4000), Vector2(700, 4700)]:
		var best := Vector2.ZERO
		var least := 1e9
		for k in 6000:
			var p := want + Vector2(f(-900, 900), f(-900, 900))
			var by := lay.land.inland(p.x, p.y)
			var far := p.distance_to(want) + maxf(by - 40.0, 0.0) * 12.0
			if by > 16.0 and by < 120.0 and far < least and fits(p.x, p.y, 3.0, 3.0, Vector2(1, 0), 3.0, 4.0):
				least = far
				best = p
		if least < 1e8:
			var y := isl.land_y(best.x, best.y)
			isl.lighthouses.append(Vector3(best.x, y, best.y))
			add(I.OB_LEG, best.x, best.y, 2.2, 2.2, Vector2(1, 0), y - 1.0, y + 24.0, 2)
	var peaks: Array[Vector2] = []
	for k in 40000:
		var p := Vector2(f(-3200, 3200), f(-3000, 600))
		var y := isl.land_y(p.x, p.y)
		if y < 300.0:
			continue
		var near := false
		for q in peaks:
			near = near or q.distance_to(p) < 900.0
		if near or isl.land_y(p.x + 60, p.y) > y or isl.land_y(p.x - 60, p.y) > y or isl.land_y(p.x, p.y + 60) > y or isl.land_y(p.x, p.y - 60) > y:
			continue
		if peaks.size() < 5 and fits(p.x, p.y, 1.0, 1.0, Vector2(1, 0), 3.0):
			peaks.append(p)
			add(I.OB_LEG, p.x, p.y, 0.8, 0.8, Vector2(1, 0), y - 1.0, y + 46.0, 3)
	for t in Layout.TOWNS: # every town has its tower with water
		for k in 300:
			var p: Vector2 = t[1] + Vector2(f(-260, 260), f(-260, 260))
			if fits(p.x, p.y, 4.0, 4.0, Vector2(1, 0), 2.0, 2.0):
				var y := isl.land_y(p.x, p.y)
				add(I.OB_LEG, p.x, p.y, 1.3, 1.3, Vector2(1, 0), y - 1.0, y + 27.0, 4)
				break
		for k in 300:
			var p: Vector2 = t[1] + Vector2(f(-300, 300), f(-300, 300))
			if put(I.OB_CHURCH, p, Vector2(0, 1), 4.6, 9.5, 1, 6.0, 0, 3.0, 4.0) >= 0:
				break


# ------------------------------------------------------------ gardens and greens

const HOMES: Array[int] = [I.OB_HOUSE, I.OB_GARAGE, I.OB_SHOP, I.OB_BLOCK, I.OB_TOWER, I.OB_SHED, I.OB_CHURCH, I.OB_CANOPY, I.OB_TRAILER]

## What is further than a garden from any house, in a suburb: on the level that is a
## green for everybody, and on the slopes the hills are as they always were.
func _greens() -> void:
	var home := PackedByteArray()
	home.resize(I.M * I.M)
	for o in isl.ob_x.size():
		if isl.ob_kind[o] not in HOMES:
			continue
		var r := isl.ob_hx[o] + isl.ob_hz[o] + 17.0
		for j in range(maxi(int((isl.ob_z[o] - r + I.HALF) / I.STEP), 0), mini(int((isl.ob_z[o] + r + I.HALF) / I.STEP), I.M - 1) + 1):
			for i in range(maxi(int((isl.ob_x[o] - r + I.HALF) / I.STEP), 0), mini(int((isl.ob_x[o] + r + I.HALF) / I.STEP), I.M - 1) + 1):
				var dx := (i + 0.5) * I.STEP - I.HALF - isl.ob_x[o]
				var dz := (j + 0.5) * I.STEP - I.HALF - isl.ob_z[o]
				var lx := maxf(absf(dx * isl.ob_c[o] + dz * isl.ob_s[o]) - isl.ob_hx[o], 0.0)
				var lz := maxf(absf(dz * isl.ob_c[o] - dx * isl.ob_s[o]) - isl.ob_hz[o], 0.0)
				if lx * lx + lz * lz < 16.0 * 16.0:
					home[j * I.M + i] = 1
	var greens := 0
	var mixed := PackedInt32Array()
	for k in I.M * I.M:
		if isl.use[k] not in [I.LAWN, I.PARK, I.DRY]:
			continue
		var x := (k % I.M + 0.5) * I.STEP - I.HALF
		var z := (k / I.M + 0.5) * I.STEP - I.HALF
		if zone_at(x, z) not in [Layout.SUBURB, Layout.BEACH, Layout.TOWN, Layout.VILLAS]:
			continue
		var in_park := false
		for p in PARKS:
			in_park = in_park or Vector2(x - p[0], z - p[1]).length() < p[2]
		if in_park:
			continue
		if home[k] == 1: # what belongs to a house is watered and mown
			isl.use[k] = I.LAWN
			continue
		isl.use[k] = I.COMMON if _steep(x, z).length() < 0.13 and not _by_the_wild(x, z) else _wild(x, z)
		mixed.append(k)
	# No single square of wild land between lawns, and no single green one on a hill.
	for again in 3:
		var turned := {}
		for k in mixed:
			var green := 0
			for d: int in [-I.M - 1, -I.M, -I.M + 1, -1, 1, I.M - 1, I.M, I.M + 1]:
				green += int(isl.use[k + d] in [I.LAWN, I.COMMON, I.PARK, I.CITY])
			if isl.use[k] == I.COMMON and green <= 3:
				turned[k] = _wild((k % I.M + 0.5) * I.STEP - I.HALF, (k / I.M + 0.5) * I.STEP - I.HALF)
			elif isl.use[k] != I.COMMON and green >= 5:
				turned[k] = I.COMMON
		for k: int in turned:
			isl.use[k] = turned[k]
	for k in mixed:
		greens += int(isl.use[k] == I.COMMON)
	print("  %.2f km2 of open green in the suburbs" % (greens * I.STEP * I.STEP / 1e6))


## At the edge of a suburb, where nobody waters anything. That edge is not a straight one.
func _by_the_wild(x: float, z: float) -> bool:
	var far := 62.0 + 75.0 * _ledge.get_noise_2d(x * 1.8, z * 1.8) + 60.0 * _wood.get_noise_2d(x * 2.0, z * 2.0)
	for a in 8:
		var p := Vector2(x, z) + Vector2.from_angle(a * TAU / 8.0) * maxf(far, 12.0)
		if zone_at(p.x, p.y) in [Layout.WILD, Layout.FARM]:
			return true
	return false


## What has to stay free, from a door or a garage to the street: a box deep below the
## ground, where nobody runs into it, but where nothing is built, planted or grows.
func _keep_free(o: int, r: Rect2) -> void:
	var p := _in_front(o, r.get_center().x, r.get_center().y)
	var y := isl.ground(p.x, p.y, -1e9).x
	var ax := Vector2(isl.ob_c[o], isl.ob_s[o])
	add(I.OB_STEPS, p.x, p.y, maxf(r.size.x * 0.5, 0.05), maxf(r.size.y * 0.5, 0.05), ax, y - 9.0, y - 8.0)
	# And no neighbour digs there.
	for corner in _corners(p, ax, r.size.x * 0.5, r.size.y * 0.5):
		_fixed[corner] = true


## The corners of the 4 m grid that have a say in how the ground under a box lies.
func _corners(p: Vector2, ax: Vector2, hx: float, hz: float) -> Array:
	var all := {}
	var wide := ceili(hx)
	var long := ceili(hz)
	for v in range(-long, long + 1):
		for u in range(-wide, wide + 1):
			var q := p + ax * (hx * u / wide) + Vector2(-ax.y, ax.x) * (hz * v / long)
			var key := int((q.y + I.HALF) / 4.0) * (I.M * 4 + 1) + int((q.x + I.HALF) / 4.0)
			for corner: int in [key, key + 1, key + I.M * 4 + 1, key + I.M * 4 + 2]:
				all[corner] = true
	return all.keys()


## The driveway of a garage, or of a house that stands on one.
func _driveway(o: int, half: float) -> void:
	var hz := isl.ob_hz[o]
	var far := 0.0
	while far < 18.0:
		var p := _in_front(o, 0.0, -hz - far)
		if isl.road_room(p.x, p.y) < 0.05:
			break
		far += 0.5
	_keep_free(o, Rect2(-half, -hz - far, half * 2.0, far))


## From the directions of box `o` to those of the island.
func _in_front(o: int, x: float, z: float) -> Vector2:
	return Vector2(isl.ob_x[o] + x * isl.ob_c[o] - z * isl.ob_s[o], isl.ob_z[o] + x * isl.ob_s[o] + z * isl.ob_c[o])


## The way from the door of `o` to the street, and what it needs free for that. False if
## there is none: then nothing should stand there.
func _walk(o: int) -> bool:
	var ways: Array[Vector2i] = [Vector2i(-1, 0)]
	var style := isl.ob_look[o] & 15
	if isl.ob_kind[o] == I.OB_HOUSE:
		var out := 1 if HouseKit.front_of(style, isl.ob_hx[o], isl.ob_look[o] >> 16 & 255).x > 0.0 else -1
		if style == STILTS:
			ways = [Vector2i(-1, 0), Vector2i(1, 0)]
		else: # stairs along the front, if there is no room for them straight on
			for n in range(1, 8):
				ways.append(Vector2i(out, n))
				if style != VICTORIAN: # there is a bay in the way
					ways.append(Vector2i(-out, n))
	for way in ways:
		var w := FrontWalk.build(isl, o, way.x, way.y)
		if w == null:
			continue
		var free := true
		for r in w.legs:
			var m := r.get_center()
			var p := _in_front(o, m.x, m.y)
			free = free and _nothing_at(p, r.size.x * 0.5 + 0.1, maxf(r.size.y * 0.5 - 0.05, 0.05), Vector2(isl.ob_c[o], isl.ob_s[o]), o, way.y > 0 or style == STILTS)
		if way.y > 0 or style == STILTS: # and not out on the street
			for r in w.legs.slice(0, 1):
				for c: Vector2 in [r.position, r.position + Vector2(r.size.x, 0)]:
					var p := _in_front(o, c.x, c.y)
					free = free and isl.road_room(p.x, p.y) > 0.05
		if not free:
			continue
		if way.x > 0:
			isl.ob_look[o] |= FrontWalk.TURN
		isl.ob_look[o] |= way.y << FrontWalk.FLIGHT
		for r in w.legs:
			_keep_free(o, r)
		return true
	return false


func _nothing_at(p: Vector2, hx: float, hz: float, ax: Vector2, but: int, not_even_ways: bool, or_kind := -1) -> bool:
	var r := Vector2(hx, hz).length()
	for cz in range(int((p.y - r + I.HALF) / I.CELL), int((p.y + r + I.HALF) / I.CELL) + 1):
		for cx in range(int((p.x - r + I.HALF) / I.CELL), int((p.x + r + I.HALF) / I.CELL) + 1):
			for o in isl.cells[cz * I.CELLS + cx]:
				if o != but and isl.ob_kind[o] != or_kind and (not_even_ways or isl.ob_kind[o] != I.OB_STEPS) and _meets(o, p.x, p.y, hx, hz, ax):
					return false
	return true


## Takes away a house, and what was built on to it right after it. Its lot stays free.
func _leave_out(o: int) -> void:
	var q := o
	while q < isl.ob_x.size() and (q == o or isl.ob_kind[q] == I.OB_STEPS or isl.ob_look[q] & PART != 0 and isl.ob_kind[q] in [I.OB_HOUSE, I.OB_GARAGE]):
		var y := isl.land_y(isl.ob_x[q], isl.ob_z[q])
		isl.ob_kind[q] = I.OB_STEPS
		isl.ob_look[q] = 0
		isl.ob_y0[q] = y - 9.0
		isl.ob_y1[q] = y - 8.0
		q += 1


## The last box again, as if it had never been.
func _undo() -> void:
	var o := isl.ob_x.size() - 1
	count[isl.ob_kind[o]] -= 1
	var r := Vector2(isl.ob_hx[o], isl.ob_hz[o]).length()
	for cz in range(maxi(int((isl.ob_z[o] - r + I.HALF) / I.CELL), 0), mini(int((isl.ob_z[o] + r + I.HALF) / I.CELL), I.CELLS - 1) + 1):
		for cx in range(maxi(int((isl.ob_x[o] - r + I.HALF) / I.CELL), 0), mini(int((isl.ob_x[o] + r + I.HALF) / I.CELL), I.CELLS - 1) + 1):
			var here := isl.cells[cz * I.CELLS + cx]
			if here.size() > 0 and here[-1] == o:
				here.resize(here.size() - 1)
				isl.cells[cz * I.CELLS + cx] = here
	for list: String in ["ob_kind", "ob_x", "ob_z", "ob_hx", "ob_hz", "ob_c", "ob_s", "ob_y0", "ob_y1", "ob_look"]:
		var all: Variant = isl.get(list)
		all.resize(o)
		isl.set(list, all)


## A house with its front to the street, as high as the ground wants it: no door lies in
## the earth, and from each there is a way to the street. -1 if there cannot be one.
func _seat(p: Vector2, ax: Vector2, hx: float, hz: float, l: Vector2, floors: int, look: int) -> int:
	var o := add(I.OB_HOUSE, p.x, p.y, hx, hz, ax, l.x - 0.6, l.y + 9.0, look)
	if look & 15 == STILTS:
		if l.y - l.x < 1.5 and _settle(o, l):
			_driveway(o, minf(hx * 0.7, 2.6))
			return o
		_undo()
		return -1
	var front := HouseKit.front_of(look & 15, hx, look >> 16 & 255)
	if _bed(o, front.x, front.y + 0.8, l):
		_ready_yard(o, front.x)
		if _settle(o, l):
			return o
		_undig()
	_undo()
	return -1


## Makes the ground for house `o`. Where it slopes gently it is cut level, and filled up a
## little on its low side. Where it is steep, only what is too high is cut away, and the
## low side of the house stands on a foundation: that may be its back or a side, but not
## where its door is, for nobody climbs a foundation to come home. False if there would be
## too much to dig, or too much to build up. `x` is where the door is, `out` what lies
## before it.
func _bed(o: int, x: float, out: float, l: Vector2) -> bool:
	var hx := isl.ob_hx[o]
	var hz := isl.ob_hz[o]
	var least := 1e9
	for n in 5:
		var q := _in_front(o, hx * (n - 2) * 0.5, -hz - out * 0.5)
		least = minf(least, isl.look(q.x, q.y, -1e9).x)
	var door := _in_front(o, x, -hz - out)
	var yard := isl.look(door.x, door.y, -1e9).x
	var at := Vector2(isl.ob_x[o], isl.ob_z[o])
	var ax := Vector2(isl.ob_c[o], isl.ob_s[o])
	var before := _street(at, ax, hx, hz + out)
	var far := before.w
	var street := lerpf(before.y, before.x if x < 0.0 else before.z, absf(x) / hx) if far >= 0.0 else yard
	var slope := l.y - l.x
	var gentle := slope < GENTLE
	# Mostly cut; further down still where the street lies below.
	var y := l.x + slope * 0.2 - clampf((yard - street - 1.0) * 0.4, 0.0, 1.0)
	y = clampf(y, yard - (0.9 if gentle else 0.35), yard + 0.4)
	y = minf(y, least + (0.8 if gentle else 1.3))
	if y - l.x > 4.5: # the ground falls away behind it: a few steps down to the door
		y = maxf(y - 2.0, l.x + 4.5)
	if l.y - y > DEEPEST: # it rises a lot behind it: a few steps up
		y = minf(l.y - DEEPEST, yard + 1.0)
	if far >= 0.0: # but no ladder
		y = clampf(y, street - far * 0.4, maxf(street + far * 0.45, yard))
	y = roundf(y * 32.0) / 32.0
	if l.y - y > DEEPEST or y - l.x > 6.0:
		return false
	_beds[o] = Vector3(y, 1.0 if gentle else 0.0, clampf((l.y - y) * 2.6, 8.0, 12.0))
	_dug.clear()
	_dig(at, ax, hx, hz, out, y, gentle, _beds[o].z, true)
	var now := lie(at.x, at.y, hx, hz, ax)
	isl.ob_y0[o] = roundf((now.x - 0.6) * 16.0) / 16.0
	if now.y > y + 2.0 or y - now.x > 6.0: # the neighbours need theirs as it is
		_undig()
		return false
	return true


const GENTLE := 2.6 ## metres that the ground may rise under a house to be simply made level
const DEEPEST := 4.6 ## metres that may be cut away for one

## Cuts the ground under a box and `out` metres before it down to `y`, and fills it up to
## that where it is lower if `fill` says so. Round it, it comes back to what it was over
## `skirt` metres. With a `yard`, the ground before it goes evenly to the street, up or
## down. What was made for a neighbour stays.
func _dig(p: Vector2, ax: Vector2, hx: float, hz: float, out: float, y: float, fill: bool, skirt: float, yard: bool) -> void:
	var street := _street(p, ax, hx, hz + out) if yard else Vector4(0, 0, 0, -1)
	var r := Vector2(hx + 1.5, hz + maxf(out, street.w)).length() + skirt
	for j in range(maxi(ceili((p.y - r + I.HALF) / 4.0), 0), mini(int((p.y + r + I.HALF) / 4.0), I.M * 4) + 1):
		for i in range(maxi(ceili((p.x - r + I.HALF) / 4.0), 0), mini(int((p.x + r + I.HALF) / 4.0), I.M * 4) + 1):
			var at := Vector2(i * 4.0 - I.HALF, j * 4.0 - I.HALF)
			var d := at - p
			var lx := d.dot(ax)
			var lz := ax.cross(d)
			var ahead := -hz - out - lz
			var in_yard := ahead > 0.0 and street.w >= 0.0
			if in_yard and ahead > street.w + 4.0: # across the street
				continue
			var off := Vector2(maxf(absf(lx) - hx - 1.5, 0.0), 0.0 if in_yard else maxf(maxf(lz - hz - 0.5, ahead), 0.0)).length()
			var key := j * (I.M * 4 + 1) + i
			if off >= skirt or _fixed.has(key):
				continue
			var room := isl.road_room(at.x, at.y)
			if room < 0.3 or _is_paved(i, j):
				continue
			var goal := y
			var much := 1.0 - smoothstep(0.0, skirt, off)
			if in_yard:
				if room > I.VERGE - 0.1:
					room = maxf(street.w - ahead, room)
				goal = lerpf(y, lerpf(street.y, street.x if lx < 0.0 else street.z, minf(absf(lx) / hx, 1.0)), ahead / (ahead + room))
			elif off > 0.0:
				much *= minf(room * 0.25, 1.0)
			var was := isl.look(at.x, at.y, -1e9).x
			if fill or in_yard or was > goal:
				var now := roundf(lerpf(was, goal, much) * 32.0) / 32.0
				if absf(now - was) > 0.06 or isl._fine_of[mini(j / 4, I.M - 1) * I.M + mini(i / 4, I.M - 1)] >= 0 and absf(now - was) > 0.01:
					_dug[key] = was
					_put_height(i, j, now)
	for key: int in _corners(p, ax, hx + 0.4, hz + 0.4):
		if not _fixed.has(key):
			_fixed[key] = true
			if not _dug.has(key):
				_dug[key] = isl.look(key % (I.M * 4 + 1) * 4.0 - I.HALF, key / (I.M * 4 + 1) * 4.0 - I.HALF, -1e9).x


## The street before a box: how high it is on the left, in the middle and on the right,
## and how far it is to there from `front` metres before the middle of the box; less than
## 0 if there is none.
func _street(p: Vector2, ax: Vector2, hx: float, front: float) -> Vector4:
	var y := Vector3.ZERO
	var most := -1.0
	for n in 3:
		var from := p + ax * hx * (n - 1) + Vector2(ax.y, -ax.x) * front
		var far := 0.0
		while far < 30.0:
			var q := from + Vector2(ax.y, -ax.x) * far
			var room := isl.road_room(q.x, q.y)
			if room < 0.05:
				break
			far += maxf(room, 0.1)
		if far >= 30.0:
			return Vector4(0, 0, 0, -1)
		var q := from + Vector2(ax.y, -ax.x) * far
		y[n] = isl.look(q.x, q.y, -1e9).x
		if n == 1:
			most = far
	return Vector4(y.x, y.y, y.z, most)


## The last _dig, as if it had never been.
func _undig() -> void:
	for key: int in _dug:
		_put_height(key % (I.M * 4 + 1), key / (I.M * 4 + 1), _dug[key])
		_fixed.erase(key)
	_dug.clear()


## Whether a corner of the 4 m grid lies where the ground was made level for a store.
func _is_paved(i: int, j: int) -> bool:
	for b: int in [j / 4, (j + 3) / 4]:
		for a: int in [i / 4, (i + 3) / 4]:
			if _level.has(b * I.N + a):
				return true
	return false


func _put_height(i: int, j: int, y: float) -> void:
	for b in range(maxi((j - 1) / 4, 0), mini(j / 4, I.M - 1) + 1):
		for a in range(maxi((i - 1) / 4, 0), mini(i / 4, I.M - 1) + 1):
			_make_fine(a, b)
			isl.fine_h[isl._fine_of[b * I.M + a] * 25 + (j - b * 4) * 5 + i - a * 4] = y


## Gives a square of the land its heights on the 4 m grid, as they are.
func _make_fine(a: int, b: int) -> void:
	var c := b * I.M + a
	if isl._fine_of[c] >= 0:
		return
	var all := PackedFloat32Array()
	for v in 5:
		for u in 5:
			all.append(roundf(isl.look((a * 4 + u) * 4.0 - I.HALF, (b * 4 + v) * 4.0 - I.HALF, -1e9).x * 32.0) / 32.0)
	isl._fine_of[c] = isl.fine_cell.size()
	isl.fine_cell.append(c)
	isl.fine_h.append_array(all)


## The way to the street is laid on ground that no neighbour changes any more: what is not
## level there gets its own heights before that.
func _ready_yard(o: int, x: float) -> void:
	var far := 0.0
	while far < 30.0:
		for s: float in [-6.0, -2.0, 2.0, 6.0]:
			var q := _in_front(o, x + s, -isl.ob_hz[o] - far)
			var a := clampi(int((q.x + I.HALF) / I.STEP), 0, I.M - 1)
			var b := clampi(int((q.y + I.HALF) / I.STEP), 0, I.M - 1)
			if isl._fine_of[b * I.M + a] < 0:
				var lies := lie((a + 0.5) * I.STEP - I.HALF, (b + 0.5) * I.STEP - I.HALF, I.STEP * 0.5, I.STEP * 0.5, Vector2(1, 0))
				if lies.y - lies.x > 0.35:
					_make_fine(a, b)
		var p := _in_front(o, x, -isl.ob_hz[o] - far)
		if isl.road_room(p.x, p.y) < 0.05:
			return
		far += 4.0


## Lifts house `o` until its door is free and has a way to the street.
func _settle(o: int, l: Vector2) -> bool:
	var style := isl.ob_look[o] & 15
	var hx := isl.ob_hx[o]
	var hz := isl.ob_hz[o]
	var floors := isl.ob_look[o] >> 4 & 63
	var chance := isl.ob_look[o] >> 16 & 255
	var front := HouseKit.front_of(style, hx, chance)
	var porch := HouseKit.porch_of(style, hx, chance)
	if style == MANSION:
		porch = Vector3(front.x, 3.0, front.y)
	elif front.z > 0.0:
		porch = Vector3(front.x, front.z, front.y)
	var base := -1e9 # what the door and the landing need
	for n in 7:
		for deep: float in [0.0, 0.5, 1.0]:
			var q := _in_front(o, porch.x + porch.y * (n - 3) / 3.0, -hz - porch.z * deep)
			base = maxf(base, isl.ground(q.x, q.y, -1e9).x + 0.12)
	var high := base # and what the windows would like
	for n in 9:
		var q := _in_front(o, hx * (n - 4) / 4.0, -hz - 0.5)
		high = maxf(high, isl.ground(q.x, q.y, -1e9).x)
	var each := HouseKit.storey_of(style, hz, floors, false)
	var tried := {}
	var lift := 0.3 if porch.z > 0.0 else 0.08
	for y: float in ([maxf((l.x + l.y) * 0.5 + 0.12, high - 0.4), maxf(lerpf(l.x, l.y, 0.3) + 0.12, high - 0.7), high - 1.1, base] if style == STILTS else [base + lift, base, base + 0.4, base + 0.8]):
		y = ceilf(clampf(y, base, base + 2.4) * 16.0) / 16.0
		if tried.has(y):
			continue
		tried[y] = true
		isl.ob_y1[o] = y + floors * each.x + each.y
		if _walk(o):
			return true
	return false


## Stairs and porches that are too high to just walk through are something to stand on.
func _stairs() -> void:
	var before := isl.ob_x.size()
	var lost := 0
	for o in before:
		if isl.ob_kind[o] != I.OB_TRAILER and (isl.ob_kind[o] != I.OB_HOUSE or isl.ob_look[o] & PART != 0):
			continue
		var w := FrontWalk.of(isl, o)
		if w == null and isl.ob_kind[o] == I.OB_HOUSE: # the ground was made level for a store since
			if _settle(o, lie(isl.ob_x[o], isl.ob_z[o], isl.ob_hx[o], isl.ob_hz[o], Vector2(isl.ob_c[o], isl.ob_s[o]))):
				w = FrontWalk.of(isl, o)
		if w == null:
			_leave_out(o)
			lost += 1
			continue
		var ax := Vector2(isl.ob_c[o], isl.ob_s[o])
		if isl.ob_kind[o] == I.OB_HOUSE:
			var style := isl.ob_look[o] & 15
			var hx := isl.ob_hx[o]
			var hz := isl.ob_hz[o]
			var porch := HouseKit.porch_of(style, hx, isl.ob_look[o] >> 16 & 255)
			var lies := HouseKit.floor_at(isl, o)
			var y := lies.x
			if style == MANSION:
				porch = Vector3(HouseKit.front_of(style, hx, isl.ob_look[o] >> 16 & 255).x, 3.0, 2.2)
			elif style == STILTS:
				porch = Vector3(0.0, hx, HouseKit.DECK)
				y += lies.y if lies.z > 1.0 else 0.0
			if porch.z > 0.0:
				var q := _in_front(o, porch.x, -hz - porch.z * 0.5)
				var low := lie(q.x, q.y, porch.y, porch.z * 0.5, ax).x
				if y - low > 0.25:
					add(I.OB_STEPS, q.x, q.y, porch.y, porch.z * 0.5, ax, low - 0.4 if style != STILTS else y - 0.2, y)
		var pair := PackedFloat32Array()
		for k in w.parts.size() + 1:
			var part := w.parts[k] if k < w.parts.size() else PackedFloat32Array()
			var solid := not part.is_empty() and int(part[0]) != FrontWalk.SLAB and part[5] - part[6] > 0.28
			if not pair.is_empty(): # two steps make one
				var both := solid and int(part[0]) == FrontWalk.TREAD
				var t := pair
				if both:
					t = PackedFloat32Array([1.0, minf(t[1], part[1]), minf(t[2], part[2]), maxf(t[3], part[3]), maxf(t[4], part[4]), (t[5] + part[5]) * 0.5, minf(t[6], part[6])])
					if t[5] - part[6] > FootMotor.STEP - 0.05 and (k + 1 >= w.parts.size() or w.parts[k + 1][5] - w.parts[k + 1][6] <= 0.28):
						_solid_step(o, pair, ax) # the lowest, and too high for one stride
						t = part
				_solid_step(o, t, ax)
				pair = PackedFloat32Array()
				if both:
					continue
			if solid:
				if int(part[0]) == FrontWalk.TREAD:
					pair = part
				else:
					_solid_step(o, part, ax)
	print("  %d boxes of stairs and porches, %d lots left empty because no way leads to the street" % [isl.ob_x.size() - before, lost])


func _solid_step(o: int, t: PackedFloat32Array, ax: Vector2) -> void:
	var p := _in_front(o, (t[1] + t[3]) * 0.5, (t[2] + t[4]) * 0.5)
	add(I.OB_STEPS, p.x, p.y, (t[3] - t[1]) * 0.5, (t[4] - t[2]) * 0.5, ax, t[6] - 0.4, t[5])


## Clipped hedges round the gardens of the better homes: tall ones that nobody sees or
## walks through, and low ones along the street that are no obstacle.
func _hedges() -> void:
	var before := isl.ob_x.size()
	var wants: Array[Array] = []
	for l in _lots:
		var edge: Vector2 = l[1]
		var zone := zone_at(edge.x + l[2].x * 14.0, edge.y + l[2].y * 14.0)
		var odds := 0.0
		match zone:
			Layout.VILLAS:
				odds = 0.72
			Layout.SUBURB:
				odds = 0.7 if hash(Vector2i((edge / 260.0).floor())) % 100 < 42 else 0.0
		if l[6] == MANSION and odds > 0.0:
			odds = 1.0
		if _rng.randf() < odds:
			# Neighbours do as their neighbours do.
			var tall: bool = hash(Vector2i((edge / 110.0).floor()) + Vector2i(7, 3)) % 100 < (60 if zone == Layout.VILLAS else 12) or l[6] == MANSION
			wants.append([l, tall, _rng.randi()])
	for w in wants: # behind the garden first: two gardens that meet there share it
		var l: Array = w[0]
		var a: Vector2 = l[1] + l[2] * (l[5] + 12.5)
		if w[2] % 5 > 1:
			_hedge(a - l[3] * 2.2, a + l[3] * (l[4] - 2.2), 1.9 + (w[2] >> 4) % 6 * 0.1, 0.45, w[2], 3.0)
	for w in wants: # between the gardens
		var l: Array = w[0]
		for s: float in [-2.2, l[4] - 2.2]:
			var a: Vector2 = l[1] + l[3] * s
			var front: float = 1.7 if w[1] else l[5] * 0.45
			_hedge(a + l[2] * front, a + l[2] * (l[5] + 11.3), 1.75 + (w[2] >> 7) % 5 * 0.1, 0.4, w[2], 0.05)
	for w in wants: # and along the street
		var l: Array = w[0]
		var a: Vector2 = l[1] + l[2] * 0.75
		_hedge(a - l[3] * 1.6, a + l[3] * (l[4] - 2.9), 1.9 + (w[2] >> 10) % 7 * 0.1 if w[1] else 0.65 + (w[2] >> 10) % 4 * 0.08, 0.42 if w[1] else 0.32, w[2], 0.05)
	print("  %d pieces of hedge round %d gardens" % [isl.ob_x.size() - before, wants.size()])


## One hedge from place to place, in as many pieces as the ground needs, with gaps where
## something is in the way.
func _hedge(a: Vector2, b: Vector2, tall: float, half: float, r: int, room: float) -> void:
	var ax := (b - a).normalized()
	var n := maxi(roundi(a.distance_to(b) / 1.0), 1)
	var step := a.distance_to(b) / n
	var from := -1
	var high := PackedFloat32Array() # how high the ground is where a piece can begin or end
	for k in n + 1:
		var p := a + ax * step * k
		high.append(isl.ground(p.x, p.y, -1e9).x)
	for k in n + 1:
		var free := k < n
		if free:
			var p := a + ax * step * (k + 0.5)
			free = isl.use_at(p.x, p.y) == I.LAWN and fits(p.x, p.y, step * 0.5 - 0.1, half, ax, room, 0.25)
			if free:
				var y := lie(p.x, p.y, step * 0.5, half, ax)
				free = y.y - y.x < 0.7
		var ends := from >= 0 and (not free or k - from > 13 or absf(high[k + 1] - high[from]) > 0.7)
		if from >= 0 and not ends: # and it follows the ground
			for q in range(from + 1, k + 1):
				ends = ends or absf(lerpf(high[from], high[k + 1], (q - from) / (k + 1.0 - from)) - high[q]) > 0.12
		if ends:
			if k - from > 1: # a single bush is not a hedge
				var m := a + ax * step * (from + k) * 0.5
				var look := look_of(0 if tall > 1.3 else 1, roundi(tall * 10.0), r, 0)
				if tall > 1.3:
					_line(I.OB_HEDGE, m, step * (k - from), half, ax, high[from], high[k], 0.5, tall, look)
				else: # deep below, where nobody runs into it
					_line(I.OB_HEDGE, m, step * (k - from), half, ax, high[from], high[k], 6.0, -5.0, look)
			from = -1
		if free and from < 0:
			from = k


## What stands on a playground. How it looks is in client/house_kit.gd.
enum { PAD, SWINGS, TOWER, SEESAW, BENCH, TABLE, RIDER, ARCH, SOLID }

## Here and there on the greens a place for children, some 400 m from the next.
func _playgrounds() -> void:
	var where: Array[Vector2] = []
	var order := range(I.M * I.M).filter(func(k: int) -> bool: return isl.use[k] == I.COMMON or isl.use[k] == I.PARK and zone_at((k % I.M + 0.5) * I.STEP - I.HALF, (k / I.M + 0.5) * I.STEP - I.HALF) != Layout.WILD)
	order.sort_custom(func(a: int, b: int) -> bool: return hash([a, 9]) < hash([b, 9]))
	for near: float in [30.0, 75.0]: # rather close to a street
		for k: int in order:
			var p := Vector2((k % I.M + 0.5) * I.STEP - I.HALF, (k / I.M + 0.5) * I.STEP - I.HALF)
			var free := true
			for q in where:
				free = free and q.distance_to(p) > 410.0
			if not free or not fits(p.x, p.y, 9.0, 7.5, Vector2(1, 0), 5.0, 4.0):
				continue
			var t := Vector2.ZERO # along the nearest street
			for a in 16:
				var q := p + Vector2.from_angle(a * TAU / 16.0) * near
				var e := isl.road_at(q.x, q.y)
				if e >= 0:
					var m := _place(e, _long(e) * 0.5)
					t = m[1]
					break
			if t == Vector2.ZERO:
				continue
			var y := lie(p.x, p.y, 8.0, 6.5, t)
			if y.y - y.x > 0.75 or not fits(p.x, p.y, 8.5, 7.0, t, 2.5, 3.0):
				continue
			where.append(p)
			_playground(p, t, y)
	print("  %d playgrounds" % where.size())


func _playground(p: Vector2, ax: Vector2, y: Vector2) -> void:
	var r := _rng.randi()
	var top := y.y + 0.06
	var pal := r >> 8
	var put_at := func(what: int, lx: float, lz: float, hx: float, hz: float, high: float, turned := false) -> void:
		var q := p + ax * lx + Vector2(-ax.y, ax.x) * lz
		add(I.OB_PLAY, q.x, q.y, hx, hz, ax if not turned else Vector2(-ax.y, ax.x), top - 0.05, top + high, look_of(what, 0, pal, r >> 16))
	var side := 1.0 if r & 1 else -1.0
	put_at.call(TOWER, -3.6 * side, -1.6, 0.9, 0.9, 1.45)
	put_at.call(SOLID, -3.6 * side, 0.9, 0.35, 1.35, 0.55) # the slide
	put_at.call(SWINGS, 3.0 * side - 2.4, 2.4, 0.1, 0.95, 2.35)
	put_at.call(SOLID, 3.0 * side + 2.4, 2.4, 0.1, 0.95, 2.35)
	put_at.call(ARCH if r & 2 else SEESAW, 3.0 * side, -2.6, 1.7 if r & 2 else 0.12, 0.5 if r & 2 else 0.12, 1.9 if r & 2 else 0.55)
	put_at.call(RIDER, -0.2 * side, -4.2, 0.2, 0.45, 0.75)
	put_at.call(RIDER, -1.6 * side, 3.8, 0.2, 0.45, 0.75)
	put_at.call(PAD, 0.0, 0.0, 7.2, 5.7, 0.0)
	isl.ob_y0[-1] = y.x - 0.4
	for q: Array in [[-3.0, 6.9, false], [3.0, 6.9, false], [8.4, 0.0, true]]:
		var at: Vector2 = p + ax * q[0] + Vector2(-ax.y, ax.x) * q[1]
		var g := isl.ground(at.x, at.y, -1e9).x
		var way := (Vector2(-ax.y, ax.x) * -1.0 if q[2] else ax) as Vector2
		if fits(at.x, at.y, 0.9, 0.3, way, 0.2, 1.0):
			add(I.OB_PLAY, at.x, at.y, 0.85, 0.28, way, g - 0.2, g + 0.45, look_of(BENCH, 0, pal, r >> 16))
	for q: Vector2 in [Vector2(-11.5, 3.0), Vector2(-11.5, -2.5)]:
		var at := p + ax * q.x * side + Vector2(-ax.y, ax.x) * q.y
		if fits(at.x, at.y, 1.0, 0.9, ax, 0.6, 1.5):
			var g := isl.ground(at.x, at.y, -1e9).x
			add(I.OB_PLAY, at.x, at.y, 0.95, 0.42, ax, g - 0.2, g + 0.76, look_of(TABLE, 0, pal, r >> 16))


# ------------------------------------------------------------ trees

## Where skydivers come down, see Skydive.PLACES: no tree grows there.
const LANDINGS: Array[Vector2] = [Vector2(912, 4448), Vector2(500, -1136), Vector2(359, 1747), Vector2(2326, -1485)]

func _tree(p: Vector2, kind: int, off := 0.4) -> void:
	if isl.in_something(p.x, p.y, (1.6 if kind == I.T_CYPRESS else 0.9) if kind != I.T_BUSH else 0.3) or isl.land_y(p.x, p.y) < I.WATER_Y + 1.4:
		return
	if off > 0.0 and isl.road_room(p.x, p.y) < off:
		return
	if kind != I.T_BOULDER and isl.by_river(p.x, p.y, 0.6): # only boulders lie in a river
		return
	for at in LANDINGS:
		if p.distance_to(at) < 20.0:
			return
	for h in _halls: # cars come and go before those
		var o: int = h[0]
		var d := p - Vector2(isl.ob_x[o], isl.ob_z[o])
		if absf(d.x * isl.ob_c[o] + d.y * isl.ob_s[o]) < isl.ob_hx[o] + 0.5 and absf(d.y * isl.ob_c[o] - d.x * isl.ob_s[o] + isl.ob_hz[o] + 8.0) < 8.0:
			return
	isl.tree_x.append(roundf(p.x * 8.0) / 8.0)
	isl.tree_z.append(roundf(p.y * 8.0) / 8.0)
	isl.tree_kind.append(kind)


func _plant() -> void:
	for e in isl.edge_a.size():
		var cls := isl.edge_cls[e]
		if cls not in [I.AVENUE, I.STREET, I.LANE]:
			continue
		var l := _long(e)
		var mid := _place(e, l * 0.5)
		var zone := zone_at(mid[0].x, mid[0].y)
		if zone == Layout.INDUSTRY or zone == Layout.TRAILERS or zone == Layout.WILD:
			continue
		# A street has one kind of tree, and many have none.
		var r := hash([e, 7])
		var kind: int = [I.T_BROAD, I.T_PALM, I.T_OAK, I.T_BLOSSOM, I.T_BROAD, I.T_CYPRESS][r % 6]
		var each := 19.0
		if cls == I.AVENUE:
			kind = I.T_PALM if zone in [Layout.BEACH, Layout.VILLAS, Layout.SUBURB] or hash(Vector2i(mid[0] / 1400.0)) % 2 == 0 else I.T_BROAD
		elif zone == Layout.BEACH:
			kind = I.T_PALM
		elif zone == Layout.CABINS:
			kind = I.T_PINE
		elif r % 100 < (45 if zone in [Layout.DOWNTOWN, Layout.MIDTOWN, Layout.OLDTOWN, Layout.STEEP] else 22):
			continue
		var s := 17.0
		while s < l - 15.0:
			var at := _place(e, s)
			if not at[2]:
				var n := Vector2(-at[1].y, at[1].x)
				for side: float in [-1.0, 1.0]:
					if _rng.randf() < 0.9:
						var p: Vector2 = at[0] + n * side * (I.ROAD_HALF[cls] + (0.75 if cls != I.LANE else 2.6))
						if _own_kerb(e, p):
							_tree(p, kind, -1.0)
			s += each
	# Gardens.
	for l in _open:
		if l[2] == -1:
			continue
		var n: Vector2 = l[1]
		for k in _rng.randi_range(2, 5):
			var p: Vector2 = l[0] + n * f(-4.0, 7.0) + Vector2(n.y, -n.x) * f(-9.0, 9.0)
			var luck := _rng.randf()
			var kind := I.T_BROAD if luck < 0.2 else (I.T_OAK if luck < 0.32 else (I.T_PALM if luck < 0.45 else (I.T_BLOSSOM if luck < 0.55 else (I.T_CYPRESS if luck < 0.65 else I.T_BUSH))))
			if l[2] == CABIN:
				kind = I.T_PINE
			elif l[2] == -2:
				kind = I.T_DEAD if luck < 0.3 else I.T_BUSH
			_tree(p, kind, 1.0)
	for l in _lots: # and one in front of the house
		var p: Vector2 = l[1] + l[2] * f(2.6, 4.5) + l[3] * f(0.0, l[4] - 3.0)
		if _rng.randf() < 0.45:
			var luck := _rng.randf()
			_tree(p, I.T_PINE if l[6] == CABIN else (I.T_BROAD if luck < 0.25 else (I.T_PALM if luck < 0.5 else (I.T_BLOSSOM if luck < 0.68 else (I.T_CYPRESS if luck < 0.85 else I.T_OAK)))), 1.6)
	for r in lay.rounds:
		var kind: int = [I.T_PALM, I.T_GUM, I.T_OAK][hash(r[0]) % 3]
		for m in 5:
			_tree((r[0] as Vector2).lerp(r[1], f(0.0, 0.8)) + Vector2.from_angle(f(0.0, TAU)) * f(3.0, r[2] - 8.0), kind if m < 4 else I.T_BUSH, 4.0)
	_by_the_water()
	# Behind the closed rows of houses in the old quarters.
	for k in I.M * I.M:
		var h := hash([k, 21])
		if isl.use[k] == I.LAWN and h % 100 < 45:
			var p := Vector2((k % I.M + (h >> 8 & 255) / 256.0) * I.STEP - I.HALF, (k / I.M + (h >> 16 & 255) / 256.0) * I.STEP - I.HALF)
			if zone_at(p.x, p.y) in [Layout.OLDTOWN, Layout.STEEP] and isl.road_room(p.x, p.y) > 5.0:
				_tree(p, [I.T_BROAD, I.T_BLOSSOM, I.T_OAK, I.T_CYPRESS, I.T_PALM, I.T_GUM][(h >> 5) % 6], 3.0)


## Boulders in the brooks and along them, and sycamores, oaks and gum trees that drink from
## the rivers.
func _by_the_water() -> void:
	for n in isl.river_first.size() - 1:
		for p in range(isl.river_first[n] + 1, isl.river_first[n + 1] - 2):
			var h := hash([p, 31])
			var a := Vector2(isl.river_x[p], isl.river_z[p])
			var b := Vector2(isl.river_x[p + 1], isl.river_z[p + 1])
			var t := (b - a).normalized()
			var side := Vector2(-t.y, t.x) * (1.0 if h & 1 else -1.0)
			var at := a.lerp(b, (h >> 1 & 15) / 16.0)
			var half := isl.river_half[p]
			var steep := (isl.river_y[p] - isl.river_y[p + 1]) / 8.0
			if (h >> 5 & 63) / 64.0 < 0.16 + minf(steep * 3.0, 0.5):
				_tree(at + side * lerpf(half * 0.7, I.bed_half(half) + 0.5, (h >> 11 & 15) / 16.0), I.T_BOULDER, 1.5)
			if (h >> 15 & 63) / 64.0 < 0.3 and isl.river_y[p] < 150.0:
				var kind: int = [I.T_BROAD, I.T_BROAD, I.T_OAK, I.T_GUM, I.T_BROAD, I.T_BUSH][(h >> 21) % 6]
				_tree(at - side * (I.bed_half(half) + 2.0 + (h >> 24 & 31) * 0.2), kind, 3.0)


## Not in the way of another road that joins this one.
func _own_kerb(e: int, p: Vector2) -> bool:
	return not _other_road(e, p, isl.ground(p.x, p.y, -1e9).x)


# ------------------------------------------------------------ places that matter

## Where one pays in one of the buildings one can go into.
func _till(r: Array) -> Vector3:
	var o: int = r[0]
	var till := Rooms.of(isl.ob_look[o] & 15, isl.ob_hx[o], isl.ob_hz[o], (isl.ob_look[o] >> 16) & 255).till
	return Vector3(isl.ob_x[o] + till.x * isl.ob_c[o] - till.y * isl.ob_s[o], r[1], isl.ob_z[o] + till.x * isl.ob_s[o] + till.y * isl.ob_c[o])


## A few of the places to eat are gun stores instead, far enough from each other that a
## trip to one has to be planned.
func _gun_stores() -> void:
	var order := range(_rooms.size()).filter(func(k: int) -> bool: return isl.ob_look[_rooms[k][0]] & 15 in FOOD)
	order.sort_custom(func(a: int, b: int) -> bool: return hash([a, 5]) < hash([b, 5]))
	var list := PackedVector3Array()
	var least := 3400.0
	while list.size() < GUN_STORES and least > 900.0:
		for k: int in order:
			var o: int = _rooms[k][0]
			var p := Vector3(isl.ob_x[o], 0.0, isl.ob_z[o])
			if list.size() < GUN_STORES and _apart(p, [list], least):
				list.append(p)
				isl.ob_look[o] = isl.ob_look[o] & ~15 | Rooms.GUNS
				for q in isl.ob_x.size(): # and so is the board by the road
					if isl.ob_kind[q] == I.OB_SIGN and Vector2(isl.ob_x[q] - p.x, isl.ob_z[q] - p.z).length() < 26.0 and isl.ob_look[q] & 15 == 1:
						isl.ob_look[q] = isl.ob_look[q] & ~15 | Rooms.GUNS
		least -= 250.0
	var by := {}
	for r in _rooms:
		var city := " in the city" if _in_the_city(Vector2(isl.ob_x[r[0]], isl.ob_z[r[0]])) else ""
		city += " at the foot of a house" if Rooms.in_town(isl.ob_look[r[0]]) else ""
		by[str(isl.ob_look[r[0]] & 15) + city] = by.get(str(isl.ob_look[r[0]] & 15) + city, 0) + 1
	print("  %d gun stores, none nearer than %.0f m to the next; by style %s; %s" % [list.size(), least + 250.0, by, list])


func _places() -> void:
	var pavements: Array[Array] = [] # place, zone, district
	for e in isl.edge_a.size():
		var cls := isl.edge_cls[e]
		if cls not in [I.AVENUE, I.STREET, I.LANE, I.RURAL]:
			continue
		var l := _long(e)
		var s := 20.0
		while s < l - 20.0:
			var at := _place(e, s)
			if not at[2]:
				var side := 1.0 if _rng.randf() < 0.5 else -1.0
				var p: Vector2 = at[0] + Vector2(-at[1].y, at[1].x) * side * (I.ROAD_HALF[cls] + (maxf(I.ROAD_WALK[cls], 2.6) * 0.62))
				var g := isl.ground(p.x, p.y, -1e9)
				if g.y != I.ROAD and g.y != I.WATER and isl.push_out(p.x, p.y, 0.8, g.x + 0.3, g.x + 2.0).distance_to(p) < 0.05:
					pavements.append([Vector3(p.x, g.x, p.y), zone_at(p.x, p.y), lay.region[lay.cell(p)], cls])
			s += 45.0
	var order := range(pavements.size())
	# By where they are, so that a new house somewhere does not deal all of them anew.
	var luck := order.map(func(k: int) -> int: return hash([roundi(pavements[k][0].x), roundi(pavements[k][0].z), 3]))
	order.sort_custom(func(a: int, b: int) -> bool: return luck[a] < luck[b])
	# Every town gets one of each, and the city some at a distance from each other.
	var tills := PackedVector3Array()
	for r in _rooms:
		tills.append(_till(r))
	for r in _halls: # in front of the door
		var o: int = r[0]
		if isl.ob_look[o] & 15 == Rooms.POLICE:
			var door := Rooms.of(Rooms.POLICE, isl.ob_hx[o], isl.ob_hz[o], (isl.ob_look[o] >> 16) & 255).door
			var p := Vector2(isl.ob_x[o], isl.ob_z[o]) + Vector2(isl.ob_c[o], isl.ob_s[o]) * door - Vector2(-isl.ob_s[o], isl.ob_c[o]) * (isl.ob_hz[o] + 1.4)
			isl.stations.append(Vector3(p.x, isl.ground(p.x, p.y, -1e9).x, p.y))
	for want: Array in [["clinics", 1650.0]]:
		var list := PackedVector3Array()
		for t in Layout.TOWNS:
			for k: int in order:
				var p: Vector3 = pavements[k][0]
				if Vector2(p.x, p.z).distance_to(t[1]) < 260.0 and pavements[k][3] != I.RURAL and _apart(p, [tills, isl.clinics, isl.stations, list], 45.0):
					list.append(p)
					break
		for k: int in order:
			var p: Vector3 = pavements[k][0]
			if pavements[k][2] >= 0 and pavements[k][2] < Layout.DISTRICTS.size() and pavements[k][3] != I.RURAL and _apart(p, [list], want[1]) and _apart(p, [tills, isl.clinics, isl.stations], 60.0):
				list.append(p)
		isl.set(want[0], list)
	var spots := PackedVector3Array()
	for k: int in order:
		if spots.size() < 400 and _apart(pavements[k][0], [spots], 170.0) and _apart(pavements[k][0], [tills, isl.clinics, isl.stations], 25.0):
			spots.append(pavements[k][0])
	isl.spots = spots
	var quay := PackedVector3Array()
	for k: int in order:
		var p: Vector3 = pavements[k][0]
		if quay.size() < 16 and p.y < 6.0 and lay.land.inland(p.x, p.z) < 110.0 and _apart(p, [quay], 500.0):
			quay.append(p)
	isl.quay_spots = quay
	var starts := PackedVector3Array()
	for k: int in order:
		var p: Vector3 = pavements[k][0]
		if starts.size() < 24 and pavements[k][1] in [Layout.MIDTOWN, Layout.OLDTOWN, Layout.BEACH] and Vector2(p.x, p.z).distance_to(Vector2(200, 2900)) < 1500.0 and _apart(p, [starts], 120.0):
			starts.append(p)
	isl.starts = starts
	for k in lay.districts.size():
		var d: Array = lay.districts[k]
		var town := k >= Layout.DISTRICTS.size()
		isl.names.append([d[0], d[1].x, d[1].y, d[2] if town else 420.0, town])
	for r in isl.runways:
		isl.names.append([r[0], r[1] + (130.0 if r[5] else 0.0), r[2], maxf(r[3], r[4]) + (60.0 if r[5] else 40.0), true])
	print("  %d clinics, %d stations, %d drops, %d at the water, %d starts" % [isl.clinics.size(), isl.stations.size(), isl.spots.size(), isl.quay_spots.size(), isl.starts.size()])


static func _apart(p: Vector3, lists: Array, least: float) -> bool:
	for l: PackedVector3Array in lists:
		for q in l:
			if q.distance_to(p) < least:
				return false
	return true
