class_name Day
extends RefCounted
## What hour it is and whether it rains. Both follow from the server's tick, so nobody
## has to be told.


## An hour of the day takes a minute.
static func hour_at(tick: float) -> float:
	return fmod(9.5 + tick / 3600.0, 24.0)


## Which day it is since the server began, for what changes overnight.
static func day_at(tick: float) -> int:
	return int((9.5 + tick / 3600.0) / 24.0)


## 0 dry .. 1 pouring.
static func rain_at(tick: float) -> float:
	var t := tick / 3600.0
	return smoothstep(0.35, 1.1, sin(t * 0.83 + 4.2) + 0.6 * sin(t * 0.31 + 1.0))


## How much one needs headlights: 0 in broad daylight, 1 at night or in heavy rain.
static func dark_at(tick: float) -> float:
	var high := sin((hour_at(tick) - 6.0) / 24.0 * TAU)
	return maxf(1.0 - smoothstep(0.02, 0.24, high), smoothstep(0.3, 0.8, rain_at(tick)))
