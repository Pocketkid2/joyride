class_name Offer
extends JobOffer
## A job as the server knows it: how it is begun, and what it is worth.

var key := "" ## under which its records are kept
var make: Callable ## (office, offer, who) -> Job
var bars := Callable() ## (player) -> why they cannot begin it now, or nothing
var prize := 0 ## for a gold medal


func _init(p_key: String, p_group: int, p_title: String, p_about: String) -> void:
	key = p_key
	group = p_group
	title = p_title
	about = p_about


func at(where: Vector3, how_near := 3.0) -> Offer:
	place = where
	reach = how_near
	return self


func scored(p_unit: int, bronze: int, silver: int, gold: int, p_prize: int) -> Offer:
	unit = p_unit
	goals = PackedInt32Array([bronze, silver, gold])
	prize = p_prize
	return self


## What a medal is worth, 1 to 3. Whoever has a lesser one already gets the rest.
func worth(m: int) -> int:
	return roundi(prize * [0.0, 0.35, 0.6, 1.0][m] / 10.0) * 10
