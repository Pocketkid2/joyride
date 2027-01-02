class_name CarDB
extends RefCounted
## Everything one can drive: first the 20 cars, then the boats, then what flies. What all of them have, such
## as a size and seats, is in their column here. How a car drives is here too, and how it
## looks is in client/car_kit.gd, and what it is like to sit in or walk round in CarShape; for the boats see CraftDB, and for planes and helicopters AirDB.

enum { PLOVER, HERON, DRAY, SKIFF, TILLER, POLICE, MORAINE, CURLEW, KESTREL, WREN, TAXI, BARROW, AMBULANCE, TERN, FELL, REGENT, ARMORED, PICKET, DROVER, FIRETAIL,
		SPRAT, MINNOW, HERRING, MARLIN, BARRACUDA, GROUPER, HALYARD, HADDOCK, MERIDIAN,
		FINCH, PTARMIGAN, LOCUST, SHEARWATER, PEREGRINE, PELICAN, CONDOR, GYRFALCON, MAYFLY, CRICKET, BUMBLEBEE, MANTIS }
const COUNT := 20 ## so many of them are cars
const ALL := 41
enum { ROAD, BOAT, PLANE, HELICOPTER }
const KIND: Array[int] = [ROAD, ROAD, ROAD, ROAD, ROAD, ROAD, ROAD, ROAD, ROAD, ROAD, ROAD, ROAD, ROAD, ROAD, ROAD, ROAD, ROAD, ROAD, ROAD, ROAD, BOAT, BOAT, BOAT, BOAT, BOAT, BOAT, BOAT, BOAT, BOAT,
		PLANE, PLANE, PLANE, PLANE, PLANE, PLANE, PLANE, PLANE, HELICOPTER, HELICOPTER, HELICOPTER, HELICOPTER]

const NAMES: Array[String] = ["Plover", "Heron", "Dray", "Skiff", "Tiller", "Police car", "Moraine", "Curlew",
		"Kestrel", "Wren", "Taxi", "Barrow", "Ambulance", "Tern", "Fell", "Regent", "Armored truck", "Picket", "Drover", "Firetail",
		"Sprat", "Minnow", "Herring", "Marlin", "Barracuda", "Grouper", "Halyard", "Haddock", "Meridian",
		"Finch", "Ptarmigan", "Locust", "Shearwater", "Peregrine", "Pelican", "Condor", "Gyrfalcon", "Mayfly", "Cricket", "Bumblebee", "Mantis"]
const ABOUT: Array[String] = ["hatchback", "sedan", "van", "sports car", "pickup truck", "police car", "SUV", "station wagon",
		"muscle car", "city car", "taxi", "box truck", "ambulance", "convertible", "off-roader", "luxury sedan", "armored truck", "army jeep", "army truck", "rocket car",
		"jet ski", "fishing boat", "inflatable boat", "center console", "speedboat", "cabin cruiser", "sailboat", "trawler", "yacht",
		"light plane", "bush plane", "crop duster", "twin turboprop", "business jet", "floatplane", "airliner", "fighter jet", "small helicopter", "helicopter", "large helicopter", "army helicopter"]

# --- the engine
const TOP: Array[float] = [40.0, 45.0, 36.0, 64.0, 42.0, 56.0, 44.0, 44.0, 56.0, 34.0, 44.0, 31.0, 42.0, 52.0, 38.0, 52.0, 31.0, 38.0, 30.0, 117.0,
		29.0, 13.5, 21.0, 24.0, 38.0, 15.5, 5.6, 5.8, 11.5,
		64.0, 52.0, 70.0, 115.0, 150.0, 60.0, 130.0, 190.0, 60.0, 64.0, 62.0, 80.0] ## m/s
const PULL: Array[float] = [6.8, 7.4, 5.2, 11.8, 7.0, 9.8, 7.2, 7.0, 10.6, 6.2, 7.4, 4.2, 6.6, 9.4, 8.0, 8.6, 4.0, 7.0, 4.3, 15.0] ## m/s²
## How much of it goes to the front wheels: 1 pulls, 0 pushes, in between is all four.
const FRONT: Array[float] = [1.0, 1.0, 1.0, 0.0, 0.0, 0.35, 0.45, 1.0, 0.0, 1.0, 1.0, 0.0, 0.0, 0.0, 0.5, 0.0, 0.0, 0.5, 0.5, 0.42]

# --- the tyres and the weight on them
const GRIP: Array[float] = [1.85, 1.89, 1.56, 2.32, 1.64, 2.13, 1.69, 1.85, 1.87, 1.74, 1.89, 1.24, 1.47, 2.11, 1.61, 1.98, 1.27, 1.61, 1.25, 2.62] ## how much of the weight on it a tyre can push sideways
const TAIL: Array[float] = [1.08, 1.08, 1.06, 1.05, 1.02, 1.06, 1.08, 1.08, 1.02, 1.08, 1.08, 1.06, 1.06, 1.03, 1.05, 1.05, 1.06, 1.08, 1.1, 1.06] ## times that at the back: less than 1 and it likes to come round
const CALM: Array[float] = [8.0, 8.0, 6.0, 5.0, 4.0, 7.0, 7.0, 8.0, 2.0, 7.0, 8.0, 5.0, 6.0, 4.0, 4.0, 8.0, 5.0, 7.0, 7.0, 8.0] ## how much its electronics do against a spin
const MASS: Array[float] = [1.1, 1.45, 2.2, 1.35, 1.95, 1.7, 2.15, 1.55, 1.65, 0.85, 1.5, 4.6, 2.9, 1.25, 1.7, 1.95, 6.8, 1.9, 5.6, 1.85,
		0.5, 0.7, 1.5, 3.2, 4.5, 6.5, 6.5, 45.0, 95.0,
		1.1, 0.8, 3.2, 5.2, 5.9, 2.2, 60.0, 7.0, 1.05, 1.4, 4.6, 7.6] ## tonnes
## How high up the middle of that weight is. Half the width between the wheels (TRACK) divided
## by it is what one can turn at before the wheels on the inside leave the road, in g.
const CENTRE: Array[float] = [0.328, 0.296, 0.456, 0.24, 0.368, 0.312, 0.4, 0.328, 0.344, 0.312, 0.328, 0.7, 0.51, 0.28, 0.432, 0.328, 0.69, 0.376, 0.67, 0.22,
		0.18, 0.3, 0.4, 0.55, 0.45, 0.8, 0.3, 1.3, 2.0,
		1.25, 1.35, 1.6, 1.75, 1.6, 1.9, 2.9, 1.5, 1.5, 1.45, 1.75, 1.9]
const AHEAD: Array[float] = [0.2, 0.16, 0.15, -0.12, 0.12, 0.1, 0.1, 0.14, 0.06, 0.12, 0.16, -0.1, 0.0, 0.0, 0.05, 0.04, -0.1, 0.02, -0.05, -0.04,
		-0.15, -0.3, -0.45, -0.5, -0.8, -0.5, -0.1, -0.4, -0.8,
		1.72, 1.4, 1.75, 0.25, 0.1, 1.25, 1.3, -0.3, 2.1, 2.0, 2.45, 2.3] ## and how far before the middle
const SPRING: Array[float] = [120.0, 115.0, 105.0, 190.0, 110.0, 150.0, 100.0, 115.0, 130.0, 125.0, 110.0, 125.0, 105.0, 165.0, 95.0, 100.0, 125.0, 115.0, 135.0, 200.0] ## how hard it is sprung

# --- its size: that of the cars follows from their models, see CarShapes
const HALF_LONG: Array[float] = [2.158, 2.4, 2.475, 2.338, 2.813, 2.634, 2.433, 2.429, 2.451, 1.388, 2.612, 3.211, 3.106, 2.228, 2.247, 2.606, 3.286, 2.365, 3.119, 2.217,
		1.55, 2.45, 3.15, 4.2, 5.8, 5.1, 5.4, 8.2, 13.5,
		4.14, 3.44, 5.0, 6.68, 7.8, 5.0, 19.75, 7.4, 4.5, 4.75, 6.46, 7.7]
const HALF_WIDE: Array[float] = [0.913, 0.935, 0.983, 1.003, 1.02, 0.979, 0.985, 0.943, 0.991, 0.851, 0.988, 1.1, 1.08, 0.941, 0.9, 0.971, 1.135, 1.045, 1.13, 1.009,
		0.59, 0.95, 1.25, 1.35, 1.25, 1.7, 1.75, 2.7, 3.15,
		0.56, 0.4, 0.58, 0.76, 0.8, 0.68, 1.88, 0.9, 0.66, 0.62, 1.3, 1.18]
const HIGH: Array[float] = [1.474, 1.456, 1.989, 1.228, 1.853, 1.473, 1.773, 1.474, 1.355, 1.554, 1.495, 2.85, 2.56, 1.296, 1.885, 1.484, 2.56, 1.844, 2.72, 1.153,
		1.1, 1.2, 2.0, 2.6, 1.5, 3.2, 2.0, 6.2, 7.2,
		2.72, 2.25, 3.15, 4.52, 4.6, 3.9, 12.5, 4.05, 3.28, 3.1, 4.4, 5.3]
const BASE: Array[float] = [2.63, 2.8, 3, 2.65, 3.22, 3.05, 2.88, 2.85, 2.74, 1.84, 2.92, 3.7, 3.6, 2.6, 2.58, 3.1, 3.9, 3.3, 3.55, 2.825,
		2.0, 3.0, 4.0, 5.0, 7.0, 6.5, 6.5, 10.0, 16.0,
		1.7, 5.1, 6.75, 4.55, 6.05, 4.4, 15.6, 5.4, 2.35, 2.35, 2.95, 8.9] ## between the axles
## From its middle to the middle of the wheels on one side.
const TRACK: Array[float] = [0.77, 0.79, 0.82, 0.805, 0.84, 0.81, 0.82, 0.8, 0.805, 0.71, 0.82, 0.9, 0.84, 0.77, 0.775, 0.81, 0.93, 0.865, 0.9, 0.82]

const SEATS: Array[int] = [4, 4, 2, 2, 2, 4, 4, 4, 2, 2, 4, 2, 2, 2, 4, 4, 2, 4, 2, 2,
		2, 4, 4, 4, 4, 4, 4, 4, 4,
		4, 2, 1, 4, 4, 4, 4, 2, 4, 4, 4, 4]


## The color of one that has that number for its paint.
static func coat(model: int, paint: int) -> Color:
	if paint & Mods.MIXED: # somebody has had it painted
		return Mods.unmixed(paint)
	return OWN[model] if OWN.has(model) else PAINTS[paint % PAINTS.size()]


## Which seats are taken in a car of the traffic, one bit each: always the driver's, and in
## some there are passengers. It follows from the number of the car, so nobody has to be told.
static func company(eid: int, model: int) -> int:
	if model == POLICE:
		return 1
	if eid % 3 == 0:
		return 3
	return 13 if eid % 7 == 1 and SEATS[model] == 4 else 1
const TOUGH: Array[float] = [1.0, 1.0, 0.7, 1.1, 0.7, 0.6, 0.75, 1.0, 0.95, 1.25, 1.0, 0.5, 0.6, 1.1, 0.8, 0.85, 0.5, 0.55, 0.45, 0.75,
		1.1, 1.0, 0.9, 0.8, 0.8, 0.6, 0.7, 0.35, 0.3,
		1.2, 1.3, 0.9, 0.8, 0.9, 1.0, 0.3, 0.75, 1.2, 1.1, 0.7, 0.5] ## share of the damage it takes
const PAINTS: Array[Color] = [Color("a8322a"), Color("2d5f8a"), Color("d9d6cc"), Color("33393b"), Color("c8932f"),
		Color("4f8272"), Color("84888c"), Color("6c3f55"), Color("bd6233"), Color("a9c0c4"), Color("f0eee6"), Color("1c1f24"),
		Color("243c5c"), Color("5d1f24"), Color("6b6f58"), Color("b9b2a0")]
## What comes in a color of its own.
const OWN := {POLICE: Color("131417"), TAXI: Color("e9ac12"), AMBULANCE: Color("eceae3"), ARMORED: Color("868e90"), PICKET: Color("666a48"), DROVER: Color("666a48"), FIRETAIL: Color("dcdcd8")}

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


## Where something goes that one puts into it, in words.
static func trunk(model: int) -> String:
	return ("the back of the %s" if model in [DRAY, TILLER, BARROW, AMBULANCE, ARMORED, PICKET, DROVER, FELL] else "the trunk of the %s") % NAMES[model]


## Whether there is something to open at the back. A pickup and the army's big truck are open there.
static func has_lid(model: int) -> bool:
	return model < COUNT and model != TILLER and model != DROVER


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
