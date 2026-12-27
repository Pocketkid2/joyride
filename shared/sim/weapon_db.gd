class_name WeaponDB
extends RefCounted
## What people can carry. Everything about a weapon is in its column here. Their numbers
## stay as they are: they are in what servers keep about people.

enum { FISTS, PISTOL, SMG, SHOTGUN, BAT, KNIFE, REVOLVER, CARBINE, HUNTING, GRENADE, ROCKET, MACHINE_GUN }
const COUNT := 12

const NAMES: Array[String] = ["Fists", "Pistol", "Submachine gun", "Shotgun", "Baseball bat", "Knife", "Revolver", "Assault rifle", "Hunting rifle", "Grenade", "Rocket launcher", "Machine gun"]

## How it does harm: with a blow, with bullets that are there at once, or with something
## that flies and goes off.
enum { BLOW, BULLET, THROWN, LAUNCHED }
const HOW: Array[int] = [BLOW, BULLET, BULLET, BULLET, BLOW, BLOW, BULLET, BULLET, BULLET, THROWN, LAUNCHED, BULLET]

const DAMAGE: Array[int] = [20, 27, 16, 11, 52, 44, 58, 26, 82, 150, 190, 24]
const PELLETS: Array[int] = [1, 1, 1, 8, 1, 1, 1, 1, 1, 1, 1, 1]
const WAIT: Array[float] = [0.45, 0.2, 0.085, 0.85, 0.75, 0.5, 0.5, 0.115, 0.6, 0.8, 1.0, 0.095] ## seconds between shots
const WIND: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.2, 0.1, 0.0, 0.0, 0.0, 0.32, 0.0, 0.0] ## from the button to the blow or the throw
const SPREAD: Array[float] = [0.0, 0.012, 0.03, 0.05, 0.0, 0.0, 0.009, 0.013, 0.002, 0.0, 0.0, 0.03] ## radians; twice that from the hip
const REACH: Array[float] = [1.7, 110.0, 90.0, 38.0, 2.1, 1.8, 120.0, 170.0, 260.0, 0.0, 0.0, 170.0]
const MAGAZINE: Array[int] = [0, 12, 32, 6, 0, 0, 6, 30, 5, 1, 1, 100]
const RELOAD: Array[float] = [0.0, 1.5, 2.0, 0.62, 0.0, 0.0, 2.4, 2.2, 2.3, 0.45, 2.6, 4.2] ## for a shotgun, each shell
const SINGLY: Array[bool] = [false, false, false, true, false, false, false, false, false, false, false, false] ## one goes in after the other
const HOLDS: Array[bool] = [false, false, true, false, false, false, false, true, false, false, false, true] ## goes on firing while the button is down
const ONE_HAND: Array[bool] = [true, true, false, false, false, true, true, false, false, true, false, false] ## what one can use while the other hand is at the wheel
const AMMO_PACK: Array[int] = [0, 36, 96, 18, 0, 0, 24, 90, 20, 0, 0, 100] ## what the ammunition for all one has adds
const KICK: Array[float] = [0.0, 0.012, 0.007, 0.03, 0.0, 0.0, 0.028, 0.008, 0.03, 0.0, 0.03, 0.008] ## radians the look goes up with each shot
const STRENGTH: Array[float] = [2.2, 2.4, 2.2, 1.1, 4.6, 1.6, 3.6, 3.2, 5.0, 0.0, 0.0, 3.2] ## how fast a hit throws a body, in m/s

## The weapon wheel, clockwise from the top; the number keys go by it too.
const KINDS: Array[String] = ["Fists", "Melee", "Pistols", "Submachine guns", "Shotguns", "Rifles", "Grenades", "Heavy"]
const OF_KIND: Array[Array] = [[FISTS], [BAT, KNIFE], [PISTOL, REVOLVER], [SMG], [SHOTGUN], [CARBINE, HUNTING], [GRENADE], [ROCKET, MACHINE_GUN]]


static func kind_of(weapon: int) -> int:
	for k in OF_KIND.size():
		if weapon in OF_KIND[k]:
			return k
	return 0


## Whether it needs ammunition.
static func eats(weapon: int) -> bool:
	return MAGAZINE[weapon] > 0


## Those of one kind somebody has.
static func had(owned: int, kind: int) -> Array[int]:
	var out: Array[int] = []
	for w: int in OF_KIND[kind]:
		if owned & (1 << w):
			out.append(w)
	return out


## The next or last one somebody has, in the order of the wheel.
static func beside(owned: int, weapon: int, by: int) -> int:
	var all: Array[int] = []
	for k in KINDS.size():
		all.append_array(had(owned, k))
	return all[posmod(all.find(weapon) + by, all.size())] if not all.is_empty() else FISTS
