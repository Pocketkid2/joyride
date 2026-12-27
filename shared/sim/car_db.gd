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
const GRIP: Array[float] = [1.4, 1.43, 1.18, 1.76, 1.24, 1.61, 1.28, 1.4, 1.42, 1.32, 1.43, 1.02, 1.16, 1.6, 1.22, 1.5] ## how much of the weight on it a tyre can push sideways
const TAIL: Array[float] = [1.08, 1.08, 1.06, 1.05, 1.02, 1.06, 1.08, 1.08, 1.02, 1.08, 1.08, 1.06, 1.06, 1.03, 1.05, 1.05] ## times that at the back: less than 1 and it likes to come round
const CALM: Array[float] = [8.0, 8.0, 6.0, 5.0, 4.0, 7.0, 7.0, 8.0, 2.0, 7.0, 8.0, 5.0, 6.0, 4.0, 4.0, 8.0] ## how much its electronics do against a spin
const MASS: Array[float] = [1.1, 1.45, 2.2, 1.35, 1.95, 1.7, 2.15, 1.55, 1.65, 0.85, 1.5, 4.6, 2.9, 1.25, 1.7, 1.95] ## tonnes
## How high up the middle of that weight is. Half the width between the wheels divided
## by it is what one can turn at before the wheels on the inside leave the road, in g.
const CENTRE: Array[float] = [0.43, 0.41, 0.64, 0.33, 0.57, 0.43, 0.61, 0.44, 0.43, 0.45, 0.43, 1.0, 0.8, 0.37, 0.58, 0.44]
const AHEAD: Array[float] = [0.2, 0.16, 0.15, -0.12, 0.12, 0.1, 0.1, 0.14, 0.06, 0.12, 0.16, -0.1, 0.0, 0.0, 0.05, 0.04] ## and how far before the middle
const SPRING: Array[float] = [120.0, 115.0, 105.0, 190.0, 110.0, 150.0, 100.0, 115.0, 130.0, 125.0, 110.0, 125.0, 105.0, 165.0, 95.0, 100.0] ## how hard it is sprung

# --- its size
const HALF_LONG: Array[float] = [2.14, 2.44, 2.76, 2.29, 2.76, 2.53, 2.55, 2.41, 2.5, 1.8, 2.62, 3.5, 3.3, 2.15, 2.32, 2.62]
const HALF_WIDE: Array[float] = [0.89, 0.92, 1.02, 0.97, 1.01, 0.95, 1.0, 0.93, 0.96, 0.815, 0.97, 1.14, 1.1, 0.92, 0.94, 0.965]
const HIGH: Array[float] = [1.47, 1.45, 2.2, 1.26, 1.92, 1.48, 1.84, 1.5, 1.42, 1.5, 1.48, 3.2, 2.75, 1.3, 1.87, 1.49]
const BASE: Array[float] = [2.63, 2.83, 3.3, 2.68, 3.2, 3.0, 2.96, 2.84, 2.94, 2.3, 2.95, 4.2, 3.9, 2.5, 2.9, 3.14] ## between the axles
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
