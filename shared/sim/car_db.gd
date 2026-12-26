class_name CarDB
extends RefCounted
## The cars. Everything about how one looks and drives is in its row.

enum { PLOVER, HERON, DRAY, SKIFF, TILLER, WARDEN }

const NAMES: Array[String] = ["Plover", "Heron", "Dray", "Skiff", "Tiller", "Warden"]
const ABOUT: Array[String] = ["hatchback", "saloon", "van", "sports car", "pickup", "police car"]
const TOP: Array[float] = [36.0, 41.0, 31.0, 56.0, 36.0, 49.0] ## m/s
const PULL: Array[float] = [6.6, 7.4, 5.0, 11.5, 6.6, 9.6] ## m/s²
const GRIP: Array[float] = [10.5, 11.0, 8.5, 14.0, 9.0, 13.0] ## m/s² sideways before it slides
const MASS: Array[float] = [1.0, 1.3, 2.1, 1.2, 1.7, 1.5]
const HALF_LONG: Array[float] = [1.95, 2.3, 2.6, 2.15, 2.55, 2.35]
const HALF_WIDE: Array[float] = [0.86, 0.92, 1.0, 0.95, 0.98, 0.94]
const HIGH: Array[float] = [1.48, 1.42, 2.25, 1.2, 1.75, 1.5]
const BASE: Array[float] = [2.4, 2.75, 3.1, 2.6, 3.1, 2.8] ## between the axles
const SEATS: Array[int] = [4, 4, 2, 2, 2, 4]
const TOUGH: Array[float] = [1.0, 1.0, 0.7, 1.1, 0.75, 0.6] ## share of the damage it takes
const COUNT := 6

const PAINTS: Array[Color] = [Color("b23a32"), Color("2d5f8a"), Color("d9d4c5"), Color("38423f"), Color("cf9a34"),
		Color("4f8272"), Color("84888c"), Color("6c3f55"), Color("c56a3a"), Color("a9c0c4")]


## One of those anybody may have parked.
static func common(n: int) -> int:
	return [PLOVER, PLOVER, PLOVER, HERON, HERON, HERON, DRAY, TILLER, TILLER, SKIFF][n % 10]
