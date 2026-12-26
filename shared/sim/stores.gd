class_name Stores
extends RefCounted
## What one can buy, and where. Every kind of store is a kind of building one can go
## into, see Rooms, and one buys at its till.

const KINDS: Array[int] = [Rooms.GUNS, Rooms.DINER, Rooms.BURGERS, Rooms.PETROL]

const NAMES := {Rooms.GUNS: "Gun store", Rooms.DINER: "Diner", Rooms.BURGERS: "Burger bar", Rooms.PETROL: "Gas station"}
const HINTS := {Rooms.GUNS: "see what the gun store sells", Rooms.DINER: "see the menu", Rooms.BURGERS: "see the menu", Rooms.PETROL: "see what the gas station sells"}

## Name, price, the weapon it is (-1 for none), ammunition, and health it gives back. What
## is no weapon but has ammunition is ammunition for all the weapons one has.
const GOODS := {
	Rooms.GUNS: [
		["Pistol", 200, WeaponDB.PISTOL, 36, 0],
		["Submachine gun", 900, WeaponDB.SMG, 96, 0],
		["Shotgun", 1300, WeaponDB.SHOTGUN, 24, 0],
		["Ammunition for all you have", 90, -1, 1, 0],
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
}


## A store and one of its goods in one number, for the wire.
static func code(kind: int, what: int) -> int:
	return KINDS.find(kind) << 4 | what


## And back: kind and number, or [-1, 0] for nonsense.
static func decode(n: int) -> PackedInt32Array:
	var k := n >> 4
	if k >= KINDS.size() or (n & 15) >= (GOODS[KINDS[k]] as Array).size():
		return PackedInt32Array([-1, 0])
	return PackedInt32Array([KINDS[k], n & 15])
