class_name WeaponDB
extends RefCounted
## What people can carry. Everything about a weapon is in its row here.

enum { FISTS, TERN, ROOK, BREAKER }

const NAMES: Array[String] = ["Fists", "Tern", "Rook", "Breaker"]
const KINDS: Array[String] = ["", "pistol", "submachine gun", "shotgun"]
const DAMAGE: Array[int] = [20, 27, 16, 11]
const PELLETS: Array[int] = [1, 1, 1, 8]
const WAIT: Array[float] = [0.45, 0.2, 0.085, 0.85] ## seconds between shots
const SPREAD: Array[float] = [0.0, 0.012, 0.03, 0.05] ## radians; twice that from the hip
const REACH: Array[float] = [1.7, 110.0, 90.0, 38.0]
const MAGAZINE: Array[int] = [0, 12, 32, 6]
const RELOAD: Array[float] = [0.0, 1.2, 1.7, 2.4]
const HOLDS: Array[bool] = [false, false, true, false] ## goes on firing while the button is down
const AMMO_PACK: Array[int] = [0, 36, 96, 18]
const COUNT := 4
