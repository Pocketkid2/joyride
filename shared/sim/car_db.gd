class_name CarDB
extends RefCounted
## Everything one can drive: first the 19 cars, then the boats, then what flies. What all of them have, such
## as a size and seats, is in their column here. How a car drives is here too, and how it
## looks is in client/car_kit.gd, and what it is like to sit in or walk round in CarShape; for the boats see CraftDB, and for planes and helicopters AirDB.

enum { PLOVER, HERON, DRAY, SKIFF, TILLER, POLICE, MORAINE, CURLEW, KESTREL, WREN, TAXI, BARROW, AMBULANCE, TERN, FELL, REGENT, ARMORED, PICKET, DROVER,
		SPRAT, MINNOW, HERRING, MARLIN, BARRACUDA, GROUPER, HALYARD, HADDOCK, MERIDIAN,
		FINCH, PTARMIGAN, LOCUST, SHEARWATER, PEREGRINE, PELICAN, CONDOR, GYRFALCON, MAYFLY, CRICKET, BUMBLEBEE, MANTIS }
const COUNT := 19 ## so many of them are cars
const ALL := 40
enum { ROAD, BOAT, PLANE, HELICOPTER }
const KIND: Array[int] = [ROAD, ROAD, ROAD, ROAD, ROAD, ROAD, ROAD, ROAD, ROAD, ROAD, ROAD, ROAD, ROAD, ROAD, ROAD, ROAD, ROAD, ROAD, ROAD, BOAT, BOAT, BOAT, BOAT, BOAT, BOAT, BOAT, BOAT, BOAT,
		PLANE, PLANE, PLANE, PLANE, PLANE, PLANE, PLANE, PLANE, HELICOPTER, HELICOPTER, HELICOPTER, HELICOPTER]

const NAMES: Array[String] = ["Plover", "Heron", "Dray", "Skiff", "Tiller", "Police car", "Moraine", "Curlew",
		"Kestrel", "Wren", "Taxi", "Barrow", "Ambulance", "Tern", "Fell", "Regent", "Armored truck", "Picket", "Drover",
		"Sprat", "Minnow", "Herring", "Marlin", "Barracuda", "Grouper", "Halyard", "Haddock", "Meridian",
		"Finch", "Ptarmigan", "Locust", "Shearwater", "Peregrine", "Pelican", "Condor", "Gyrfalcon", "Mayfly", "Cricket", "Bumblebee", "Mantis"]
const ABOUT: Array[String] = ["hatchback", "sedan", "van", "sports car", "pickup truck", "police car", "SUV", "station wagon",
		"muscle car", "city car", "taxi", "box truck", "ambulance", "convertible", "off-roader", "luxury sedan", "armored truck", "army jeep", "army truck",
		"jet ski", "fishing boat", "inflatable boat", "center console", "speedboat", "cabin cruiser", "sailboat", "trawler", "yacht",
		"light plane", "bush plane", "crop duster", "twin turboprop", "business jet", "floatplane", "airliner", "fighter jet", "small helicopter", "helicopter", "large helicopter", "army helicopter"]

# --- the engine
const TOP: Array[float] = [40.0, 45.0, 36.0, 64.0, 42.0, 56.0, 44.0, 44.0, 56.0, 34.0, 44.0, 31.0, 42.0, 52.0, 38.0, 52.0, 31.0, 38.0, 30.0,
		29.0, 13.5, 21.0, 24.0, 38.0, 15.5, 5.6, 5.8, 11.5,
		64.0, 52.0, 70.0, 115.0, 150.0, 60.0, 130.0, 190.0, 60.0, 64.0, 62.0, 80.0] ## m/s
const PULL: Array[float] = [6.8, 7.4, 5.2, 11.8, 7.0, 9.8, 7.2, 7.0, 10.6, 6.2, 7.4, 4.2, 6.6, 9.4, 8.0, 8.6, 4.0, 7.0, 4.3] ## m/s²
## How much of it goes to the front wheels: 1 pulls, 0 pushes, in between is all four.
const FRONT: Array[float] = [1.0, 1.0, 1.0, 0.0, 0.0, 0.35, 0.45, 1.0, 0.0, 1.0, 1.0, 0.0, 0.0, 0.0, 0.5, 0.0, 0.0, 0.5, 0.5]

# --- the tyres and the weight on them
const GRIP: Array[float] = [1.4, 1.43, 1.18, 1.76, 1.24, 1.61, 1.28, 1.4, 1.42, 1.32, 1.43, 1.02, 1.16, 1.6, 1.22, 1.5, 1.02, 1.22, 1.0] ## how much of the weight on it a tyre can push sideways
const TAIL: Array[float] = [1.08, 1.08, 1.06, 1.05, 1.02, 1.06, 1.08, 1.08, 1.02, 1.08, 1.08, 1.06, 1.06, 1.03, 1.05, 1.05, 1.06, 1.08, 1.1] ## times that at the back: less than 1 and it likes to come round
const CALM: Array[float] = [8.0, 8.0, 6.0, 5.0, 4.0, 7.0, 7.0, 8.0, 2.0, 7.0, 8.0, 5.0, 6.0, 4.0, 4.0, 8.0, 5.0, 7.0, 7.0] ## how much its electronics do against a spin
const MASS: Array[float] = [1.1, 1.45, 2.2, 1.35, 1.95, 1.7, 2.15, 1.55, 1.65, 0.85, 1.5, 4.6, 2.9, 1.25, 1.7, 1.95, 6.8, 1.9, 5.6,
		0.5, 0.7, 1.5, 3.2, 4.5, 6.5, 6.5, 45.0, 95.0,
		1.1, 0.8, 3.2, 5.2, 5.9, 2.2, 60.0, 7.0, 1.05, 1.4, 4.6, 7.6] ## tonnes
## How high up the middle of that weight is. Half the width between the wheels (TRACK) divided
## by it is what one can turn at before the wheels on the inside leave the road, in g.
const CENTRE: Array[float] = [0.41, 0.37, 0.57, 0.3, 0.46, 0.39, 0.5, 0.41, 0.43, 0.39, 0.41, 0.93, 0.66, 0.35, 0.54, 0.41, 0.98, 0.47, 0.82,
		0.18, 0.3, 0.4, 0.55, 0.45, 0.8, 0.3, 1.3, 2.0,
		1.25, 1.35, 1.6, 1.75, 1.6, 1.9, 2.9, 1.5, 1.5, 1.45, 1.75, 1.9]
const AHEAD: Array[float] = [0.2, 0.16, 0.15, -0.12, 0.12, 0.1, 0.1, 0.14, 0.06, 0.12, 0.16, -0.1, 0.0, 0.0, 0.05, 0.04, -0.1, 0.02, -0.05,
		-0.15, -0.3, -0.45, -0.5, -0.8, -0.5, -0.1, -0.4, -0.8,
		1.72, 1.4, 1.75, 0.25, 0.1, 1.25, 1.3, -0.3, 2.1, 2.0, 2.45, 2.3] ## and how far before the middle
const SPRING: Array[float] = [120.0, 115.0, 105.0, 190.0, 110.0, 150.0, 100.0, 115.0, 130.0, 125.0, 110.0, 125.0, 105.0, 165.0, 95.0, 100.0, 125.0, 115.0, 135.0] ## how hard it is sprung

# --- its size: that of the cars follows from their models, see CarShapes
const HALF_LONG: Array[float] = [2.055, 2.284, 2.45, 2.257, 2.607, 2.636, 2.145, 2.581, 2.445, 1.345, 2.652, 3.174, 2.591, 2.272, 2.301, 2.567, 3.165, 2.31, 2.992,
		1.55, 2.45, 3.15, 4.2, 5.8, 5.1, 5.4, 8.2, 13.5,
		4.14, 3.44, 5.0, 6.68, 7.8, 5.0, 19.75, 7.4, 4.5, 4.75, 6.46, 7.7]
const HALF_WIDE: Array[float] = [0.874, 0.85, 0.961, 0.994, 0.878, 0.923, 0.867, 0.919, 1.023, 0.764, 0.993, 1.11, 0.966, 0.908, 0.932, 0.939, 1.174, 0.889, 1.086,
		0.59, 0.95, 1.25, 1.35, 1.25, 1.7, 1.75, 2.7, 3.15,
		0.56, 0.4, 0.58, 0.76, 0.8, 0.68, 1.88, 0.9, 0.66, 0.62, 1.3, 1.18]
const HIGH: Array[float] = [1.543, 1.512, 1.988, 1.304, 1.876, 1.412, 1.52, 1.417, 1.331, 1.504, 1.717, 2.84, 2.409, 1.319, 1.909, 1.434, 2.575, 2.035, 2.68,
		1.1, 1.2, 2.0, 2.6, 1.5, 3.2, 2.0, 6.2, 7.2,
		2.72, 2.25, 3.15, 4.52, 4.6, 3.9, 12.5, 4.05, 3.28, 3.1, 4.4, 5.3]
const BASE: Array[float] = [2.585, 2.841, 3.135, 2.748, 3.013, 2.773, 2.665, 2.744, 2.761, 1.855, 3.189, 3.696, 3.396, 2.752, 2.609, 2.752, 3.981, 3.134, 3.333,
		2.0, 3.0, 4.0, 5.0, 7.0, 6.5, 6.5, 10.0, 16.0,
		1.7, 5.1, 6.75, 4.55, 6.05, 4.4, 15.6, 5.4, 2.35, 2.35, 2.95, 8.9] ## between the axles
## From its middle to the middle of the wheels on one side.
const TRACK: Array[float] = [0.754, 0.736, 0.817, 0.768, 0.724, 0.768, 0.736, 0.776, 0.871, 0.617, 0.831, 0.967, 0.82, 0.775, 0.782, 0.798, 1.022, 0.713, 0.907]

const SEATS: Array[int] = [4, 4, 2, 2, 2, 4, 4, 4, 2, 2, 4, 2, 2, 2, 4, 4, 2, 4, 2,
		2, 4, 4, 4, 4, 4, 4, 4, 4,
		4, 2, 1, 4, 4, 4, 4, 2, 4, 4, 4, 4]


## Which seats are taken in a car of the traffic, one bit each: always the driver's, and in
## some there are passengers. It follows from the number of the car, so nobody has to be told.
static func company(eid: int, model: int) -> int:
	if model == POLICE:
		return 1
	if eid % 3 == 0:
		return 3
	return 13 if eid % 7 == 1 and SEATS[model] == 4 else 1
const TOUGH: Array[float] = [1.0, 1.0, 0.7, 1.1, 0.7, 0.6, 0.75, 1.0, 0.95, 1.25, 1.0, 0.5, 0.6, 1.1, 0.8, 0.85, 0.5, 0.55, 0.45,
		1.1, 1.0, 0.9, 0.8, 0.8, 0.6, 0.7, 0.35, 0.3,
		1.2, 1.3, 0.9, 0.8, 0.9, 1.0, 0.3, 0.75, 1.2, 1.1, 0.7, 0.5] ## share of the damage it takes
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


## Whether it is anything but a car.
static func is_craft(model: int) -> bool:
	return model >= COUNT


## The furthest any of it is from its middle.
static func reach(model: int) -> float:
	return HALF_LONG[model] if KIND[model] < PLANE else AirDB.reach(model)


## Whether it belongs to the army: those stand at the military base, and nowhere else.
static func is_army(model: int) -> bool:
	return model in [PICKET, DROVER, GYRFALCON, MANTIS]


static func has_siren(model: int) -> bool:
	return model == POLICE or model == AMBULANCE
