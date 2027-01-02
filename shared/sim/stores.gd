class_name Stores
extends RefCounted
## What one can buy, and where. Every kind of store is a kind of building one can go
## into, see Rooms, and one buys at its till.

const KINDS: Array[int] = [Rooms.GUNS, Rooms.DINER, Rooms.BURGERS, Rooms.PETROL, Rooms.CLOTHES, Rooms.HAIR, Rooms.POLICE, Rooms.GARAGE, Rooms.MODS]

const NAMES := {Rooms.GUNS: "Gun store", Rooms.DINER: "Diner", Rooms.BURGERS: "Burger bar", Rooms.PETROL: "Gas station", Rooms.CLOTHES: "Clothing store", Rooms.HAIR: "Hair salon", Rooms.POLICE: "Police station", Rooms.GARAGE: "Garage", Rooms.MODS: "Mod shop"}
const HINTS := {Rooms.GUNS: "see what the gun store sells", Rooms.DINER: "see the menu", Rooms.BURGERS: "see the menu", Rooms.PETROL: "see what the gas station sells", Rooms.CLOTHES: "try on some clothes", Rooms.HAIR: "get a haircut", Rooms.POLICE: "talk to the officer", Rooms.GARAGE: "talk about your cars", Rooms.MODS: "ask about paint and tint"}

## Here one goes up to whoever stands behind the counter. For clothes and haircuts it is
## enough to be in the store.
const AT_COUNTER: Array[int] = [Rooms.GUNS, Rooms.DINER, Rooms.BURGERS, Rooms.PETROL, Rooms.POLICE, Rooms.GARAGE, Rooms.MODS]
const REACH := 2.8 ## metres between the two
## And here nothing is for sale from a list: the server says what they can do for one, see Desks.
const DESKS: Array[int] = [Rooms.POLICE, Rooms.GARAGE, Rooms.MODS]

## Name, price, the weapon it is (-1 for none), ammunition, and health it gives back. What
## is no weapon but has ammunition is ammunition for all the weapons one has, but for
## grenades and rockets.
const GOODS := {
	Rooms.GUNS: [
		["Ammunition for all you have", 90, -1, 1, 0],
		["Baseball bat", 40, WeaponDB.BAT, 0, 0],
		["Knife", 30, WeaponDB.KNIFE, 0, 0],
		["Pistol", 200, WeaponDB.PISTOL, 36, 0],
		["Revolver", 450, WeaponDB.REVOLVER, 24, 0],
		["Submachine gun", 900, WeaponDB.SMG, 96, 0],
		["Shotgun", 1300, WeaponDB.SHOTGUN, 24, 0],
		["Assault rifle", 2200, WeaponDB.CARBINE, 90, 0],
		["Hunting rifle", 2600, WeaponDB.HUNTING, 20, 0],
		["3 grenades", 180, WeaponDB.GRENADE, 3, 0],
		["Rocket launcher, 2 rockets", 7500, WeaponDB.ROCKET, 2, 0],
		["2 rockets", 900, WeaponDB.ROCKET, 2, 0],
		["Machine gun", 5000, WeaponDB.MACHINE_GUN, 200, 0],
	],
	Rooms.DINER: [
		["Coffee and pie", 8, -1, 0, 25],
		["Pancakes and eggs", 14, -1, 0, 45],
		["Steak dinner", 28, -1, 0, 90],
	],
	Rooms.BURGERS: [
		["French fries", 5, -1, 0, 15],
		["Burger", 11, -1, 0, 35],
		["Burger, fries and a shake", 19, -1, 0, 60],
	],
	Rooms.PETROL: [
		["Candy bar", 3, -1, 0, 5],
		["Chips and a soda", 6, -1, 0, 10],
		["Bandages", 15, -1, 0, 20],
	],
	Rooms.CLOTHES: [], # what one wears is not picked from a list, see Outfit
	Rooms.HAIR: [],
	Rooms.POLICE: [],
	Rooms.GARAGE: [],
	Rooms.MODS: [],
}


## Whether somebody stands at the counter of that store, on whichever side of it.
static func by_counter(plan: Island, r: int, at: Vector3) -> bool:
	return Geometry3D.get_closest_point_to_segment(at, plan.posts[r * 3], plan.posts[r * 3 + 1]).distance_to(at) < 2.3


## Rockets alone are only for those who can fire them.
const ROCKETS := 11


## A store and one of its goods in one number, for the wire.
static func code(kind: int, what: int) -> int:
	return KINDS.find(kind) << 4 | what


## And back: kind and number, or [-1, 0] for nonsense.
static func decode(n: int) -> PackedInt32Array:
	var k := n >> 4
	if k >= KINDS.size() or (n & 15) >= (GOODS[KINDS[k]] as Array).size():
		return PackedInt32Array([-1, 0])
	return PackedInt32Array([KINDS[k], n & 15])
