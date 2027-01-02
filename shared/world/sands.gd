class_name Sands
extends RefCounted
## The public beaches, and what lies and stands on them. Not every beach is one: most of the
## coast is left alone. A public beach has a parking lot behind the sand, a house with restrooms,
## lifeguard towers, nets to play volleyball, and people who have brought towels and umbrellas.
##
## Where the lots and the towers are is found out while the island is made, by
## tools/world/beaches.gd; what lies between them comes from tools/world/sands.gd, when everything
## else stands. Both are in the file of the island: Island.beaches and Island.sands.

## What kind of box of an OB_BEACH it is, the lowest four bits of its look. A LOT is only there to say
## where cars park, see CarPark, and nobody runs into it.
enum { LOT, CABIN, LEG, RAILING, RESTROOMS, POST, BARREL, SHOWER, SIGN }
const DECK := 7 ## the same for an OB_DOCK: what the cabin of a lifeguard stands on
const WOODEN := 4 ## a bit in the look of an OB_JUMP: the way up there

## What only lies there, or stands so lightly that a car takes it along: in Island.sands
## there are EACH numbers for every one of them: what it is, x, z, which way it looks, and its look.
enum { UMBRELLA, TOWEL, CHAIR, COOLER, BAG, NET, BOARD, WADER, SWIMMER, CASTLE, PLAYER, GUARD }
const EACH := 5
## On a towel or in a chair somebody may be, and that is how they lie or sit there: in the lowest two
## bits of its look. Above those is which color it has.
enum { NOBODY, ON_BACK, ON_FRONT, SITS }

const DECK_HIGH := 1.95 ## metres from the sand up to where a lifeguard stands
const DECK_HALF := 2.1
const NET_HALF := 4.25 ## half of how long a net is between its posts
const COURT := Vector2(4.0, 8.0) ## half of the court: along the net, and across it


## What all of it is, as rows of EACH numbers.
static func many(plan: Island) -> int:
	return plan.sands.size() / EACH


static func at(plan: Island, n: int) -> Vector2:
	return Vector2(plan.sands[n * EACH + 1], plan.sands[n * EACH + 2])


## At dusk, or when it rains, people pack their things and go, and in the morning there are others: how
## dark it is by then, for whoever is at that place. Those who came together leave together.
static func leaves_at(at: Vector2) -> float:
	return 0.15 + 0.6 * ((hash(Vector2i(floori(at.x / 7.0), floori(at.y / 7.0))) & 255) / 255.0)


## How high the sand is under a net, from which its height is measured: half way between its posts,
## which stand along `along`.
static func net_y(plan: Island, at: Vector3, along: Vector3) -> float:
	return (plan.land_y(at.x - along.x * NET_HALF, at.z - along.z * NET_HALF) + plan.land_y(at.x + along.x * NET_HALF, at.z + along.z * NET_HALF)) * 0.5


## The way the sand goes there, for whatever lies flat on it.
static func slope(plan: Island, at: Vector3) -> Basis:
	var d := 0.7
	var up := Vector3(
		plan.ground(at.x - d, at.z, at.y + 0.8).x - plan.ground(at.x + d, at.z, at.y + 0.8).x, d * 2.0,
		plan.ground(at.x, at.z - d, at.y + 0.8).x - plan.ground(at.x, at.z + d, at.y + 0.8).x).normalized()
	return Basis(Quaternion(Vector3.UP, up))


## The public beach somebody is on, or no further than `more` from: its number, or -1.
static func beach_at(plan: Island, x: float, z: float, more := 0.0) -> int:
	for n in plan.beaches.size():
		var b: Array = plan.beaches[n]
		if absf(b[1] - x) < b[3] + more and absf(b[2] - z) < b[3] + more and Vector2(b[1] - x, b[2] - z).length() < b[3] + more:
			return n
	return -1
