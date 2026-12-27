class_name CarDB
extends RefCounted
## The cars. Everything about how one drives is in its column, how it looks is in
## client/car_kit.gd. No more than 16: that is what fits into the packets.

enum { PLOVER, HERON, DRAY, SKIFF, TILLER, POLICE, MORAINE, CURLEW, KESTREL, WREN, TAXI, BARROW, AMBULANCE, TERN, FELL, REGENT }

const NAMES: Array[String] = ["Plover", "Heron", "Dray", "Skiff", "Tiller", "Police car", "Moraine", "Curlew",
		"Kestrel", "Wren", "Taxi", "Barrow", "Ambulance", "Tern", "Fell", "Regent"]
const ABOUT: Array[String] = ["hatchback", "sedan", "van", "sports car", "pickup truck", "police car", "SUV", "station wagon",
		"muscle car", "city car", "taxi", "box truck", "ambulance", "convertible", "off-roader", "luxury sedan"]

# --- the engine
const TOP: Array[float] = [40.0, 45.0, 36.0, 64.0, 42.0, 56.0, 44.0, 44.0, 56.0, 34.0, 44.0, 31.0, 42.0, 52.0, 38.0, 52.0] ## m/s
const PULL: Array[float] = [6.8, 7.4, 5.2, 11.8, 7.0, 9.8, 7.2, 7.0, 10.6, 6.2, 7.4, 4.2, 6.6, 9.4, 8.0, 8.6] ## m/s²
## How much of it goes to the front wheels: 1 pulls, 0 pushes, in between is all four.
const FRONT: Array[float] = [1.0, 1.0, 1.0, 0.0, 0.0, 0.35, 0.45, 1.0, 0.0, 1.0, 1.0, 0.0, 0.0, 0.0, 0.5, 0.0]

# --- the tyres and the weight on them
const GRIP: Array[float] = [1.15, 1.18, 0.97, 1.48, 1.02, 1.34, 1.05, 1.15, 1.2, 1.08, 1.18, 0.85, 0.96, 1.34, 1.0, 1.24] ## how much of the weight on it a tyre can push sideways
const TAIL: Array[float] = [1.08, 1.08, 1.06, 1.05, 1.02, 1.06, 1.08, 1.08, 1.02, 1.08, 1.08, 1.06, 1.06, 1.03, 1.05, 1.05] ## times that at the back: less than 1 and it likes to come round
const CALM: Array[float] = [8.0, 8.0, 6.0, 5.0, 4.0, 7.0, 7.0, 8.0, 2.0, 7.0, 8.0, 5.0, 6.0, 4.0, 4.0, 8.0] ## how much its electronics do against a spin
const MASS: Array[float] = [1.1, 1.45, 2.2, 1.35, 1.95, 1.7, 2.15, 1.55, 1.65, 0.85, 1.5, 4.6, 2.9, 1.25, 1.7, 1.95] ## tonnes
## How high up the middle of that weight is. Half the width between the wheels divided
## by it is what one can turn at before the wheels on the inside leave the road, in g.
const CENTRE: Array[float] = [0.52, 0.5, 0.86, 0.4, 0.69, 0.52, 0.74, 0.54, 0.48, 0.55, 0.52, 1.22, 0.95, 0.44, 0.765, 0.53]
const AHEAD: Array[float] = [0.2, 0.16, 0.15, -0.12, 0.12, 0.1, 0.1, 0.14, 0.06, 0.12, 0.16, -0.1, 0.0, 0.0, 0.05, 0.04] ## and how far before the middle
const SPRING: Array[float] = [120.0, 115.0, 105.0, 190.0, 110.0, 150.0, 100.0, 115.0, 130.0, 125.0, 110.0, 125.0, 105.0, 165.0, 95.0, 100.0] ## how hard it is sprung

# --- its size
const HALF_LONG: Array[float] = [1.95, 2.3, 2.6, 2.15, 2.7, 2.35, 2.4, 2.35, 2.35, 1.6, 2.3, 3.4, 2.8, 2.1, 2.0, 2.55]
const HALF_WIDE: Array[float] = [0.86, 0.92, 1.0, 0.95, 1.0, 0.94, 0.98, 0.91, 0.95, 0.78, 0.92, 1.12, 1.04, 0.9, 0.93, 0.96]
const HIGH: Array[float] = [1.48, 1.42, 2.25, 1.25, 1.8, 1.5, 1.78, 1.48, 1.34, 1.5, 1.48, 2.95, 2.5, 1.28, 1.84, 1.46]
const BASE: Array[float] = [2.4, 2.75, 3.1, 2.6, 3.3, 2.8, 2.85, 2.75, 2.8, 2.0, 2.75, 4.0, 3.3, 2.5, 2.4, 3.1] ## between the axles
const RIM := 0.1 ## the wheels stand this far inside its sides

const SEATS: Array[int] = [4, 4, 2, 2, 2, 4, 4, 4, 2, 2, 4, 2, 2, 2, 4, 4]


## Which seats are taken in a car of the traffic, one bit each: always the driver's, and in
## some there are passengers. It follows from the number of the car, so nobody has to be told.
static func company(eid: int, model: int) -> int:
	if model == POLICE:
		return 1
	if eid % 3 == 0:
		return 3
	return 13 if eid % 7 == 1 and SEATS[model] == 4 else 1
const TOUGH: Array[float] = [1.0, 1.0, 0.7, 1.1, 0.7, 0.6, 0.75, 1.0, 0.95, 1.25, 1.0, 0.5, 0.6, 1.1, 0.8, 0.85] ## share of the damage it takes
const COUNT := 16

const PAINTS: Array[Color] = [Color("a8322a"), Color("2d5f8a"), Color("d9d6cc"), Color("33393b"), Color("c8932f"),
		Color("4f8272"), Color("84888c"), Color("6c3f55"), Color("bd6233"), Color("a9c0c4"), Color("f0eee6"), Color("1c1f24"),
		Color("243c5c"), Color("5d1f24"), Color("6b6f58"), Color("b9b2a0")]

## Out of 32 cars in the street, or by the kerb.
const _DRIVEN: Array[int] = [PLOVER, PLOVER, PLOVER, PLOVER, HERON, HERON, HERON, HERON, HERON, CURLEW, CURLEW, CURLEW, MORAINE, MORAINE, MORAINE, MORAINE,
		TILLER, TILLER, TILLER, DRAY, DRAY, WREN, WREN, TAXI, TAXI, BARROW, BARROW, KESTREL, TERN, FELL, REGENT, SKIFF]
const _PARKED: Array[int] = [PLOVER, PLOVER, PLOVER, PLOVER, HERON, HERON, HERON, HERON, HERON, CURLEW, CURLEW, CURLEW, MORAINE, MORAINE, MORAINE, MORAINE,
		TILLER, TILLER, TILLER, TILLER, DRAY, DRAY, WREN, WREN, WREN, KESTREL, KESTREL, TERN, FELL, FELL, REGENT, SKIFF]


## One of those that drive about.
static func common(n: int) -> int:
	return _DRIVEN[n & 31]


## And one of those that stand about.
static func parked(n: int) -> int:
	return _PARKED[n & 31]


static func has_siren(model: int) -> bool:
	return model == POLICE or model == AMBULANCE
