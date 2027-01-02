class_name TaxiStops
extends RefCounted
## Where a taxi takes one at once, for money, from wherever one stands: every town, some
## quarters of the city, and the airport. One picks them on the large map.
##
## Where they are follows from the island, so nobody has to be told.

const WHERE: Array[String] = ["Exchange", "Promenade", "Old Harbour", "Point Loam", "Fairmeadow", "Sandling", "Westering Heights", "Highgarden",
		"Kelder Point", "Hollin", "Cinder Flats", "Gannet Cove", "Larkhaven", "Fallow", "Saltpan", "Westerly Airport"]
const BASE := 40.0 ## dollars
const METRE := 0.04 ## and for each of these, in a straight line
const HERE := 120.0 ## metres from one that count as being there
const CALM := 8.0 ## seconds without being hurt


class Stop:
	var name := ""
	var at := Vector3.ZERO
	var yaw := 0.0 ## looking at the road


static var _made: Array[Stop] = []
static var _of: Island


static func all(plan: Island) -> Array[Stop]:
	if _of == plan:
		return _made
	_of = plan
	_made = []
	# On the sidewalk or right next to it, and not in the road.
	var fits := func(at: Vector2) -> bool:
		var room := plan.road_room(at.x, at.y)
		return room > -1.6 and room < 0.8
	for name in WHERE:
		var s := Stop.new()
		s.name = name
		for n: Array in plan.names:
			if n[0] == name:
				s.at = Vector3(n[1], 0, n[2])
		for d in Desks.all(plan):
			if d.kind == Desks.APRON and d.name == name: # where the planes are
				s.at = Desks.open_ground(plan, Vector2(d.at.x, d.at.z) + Vector2(80, 0), 60.0, 1.2, func(_at: Vector2) -> bool: return true)
				s.yaw = atan2(s.at.x - d.at.x, s.at.z - d.at.z)
				_made.append(s)
				s = null
				break
		if s == null:
			continue
		var mid := Vector2(s.at.x, s.at.z)
		var near := mid
		var least := 1e9
		for q in plan.spots:
			var off := Vector2(q.x, q.z).distance_to(mid)
			if off < least:
				least = off
				near = Vector2(q.x, q.z)
		s.at = Desks.open_ground(plan, near, 90.0, 0.9, fits)
		var best := 1e9
		for k in 16: # the way to where the road is
			var way := Vector2.from_angle(k * TAU / 16.0)
			var room := plan.road_room(s.at.x + way.x * 3.0, s.at.z + way.y * 3.0)
			if room < best:
				best = room
				s.yaw = atan2(-way.x, -way.y)
		_made.append(s)
	return _made


static func price(from: Vector3, to: Stop) -> int:
	return roundi((BASE + Vector2(from.x - to.at.x, from.z - to.at.z).length() * METRE) / 5.0) * 5


## Why one cannot be taken there now, or nothing. What only the server knows it asks itself.
static func bars(st: ActorState, to: Stop, cash: int, wanted: bool, busy: bool, hauls: bool) -> String:
	if not st.alive:
		return "Not now."
	if busy:
		return "Finish what you are at first, or give it up."
	if hauls:
		return "Deliver what you have first."
	if wanted:
		return "No taxi stops for somebody the police are after."
	if st.car != 0:
		return "Get out first. A taxi takes only you."
	if not st.grounded or st.swims or st.down > 0.0:
		return "No taxi gets to where you are."
	if Vector2(st.pos.x - to.at.x, st.pos.z - to.at.z).length() < HERE:
		return "You are there already."
	if cash < price(st.pos, to):
		return "That costs more than you have."
	return ""
