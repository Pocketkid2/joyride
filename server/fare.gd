class_name Fare
extends RefCounted
## Somebody by the road who would pay to be taken somewhere, see Fares.

enum { WAITS, COMES, RIDES, LEAVES } ## COMES: to the car that has stopped for them. LEAVES: once it stands

var a: Actor
var state := WAITS
var goal := Vector3.ZERO ## where a car has to stop for them to get out
var pay := 0
var time := 120.0 ## seconds there are to get them there
var until := 0 ## the tick at which they do not wait any longer
var by: ServerPlayer = null ## who takes them
var due := 0 ## the tick at which that takes too long
var well := 100 ## their health as they got in
var shaken := false ## they have had a knock on the way, and give nothing extra
var comes_for := 0.0 ## seconds that they have been on their way to the car


## Where they are, or will be once they have walked there.
func place() -> Vector3:
	return a.goal if state == WAITS and a.goal.is_finite() else a.p.pos


## Whether they are one of those there can only be so many of.
func counts() -> bool:
	return state != LEAVES
