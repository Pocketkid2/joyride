class_name Haul
extends RefCounted
## Cargo or a passenger that one or more players take somewhere, see Hauls.

var who: Array[ServerPlayer] = [] ## everybody who is in on it
var by: ServerPlayer = null ## whoever of them has it, or null while the cargo stands somewhere or is in a trunk
var crate: Crate = null ## that cargo
var due := 0 ## and the tick at which it is too late for it


## The others, as somebody who is in on it sees them.
func mates(p: ServerPlayer) -> Array[ServerPlayer]:
	return who.filter(func(q: ServerPlayer) -> bool: return q != p)
