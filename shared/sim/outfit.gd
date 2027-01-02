class_name Outfit
extends RefCounted
## What somebody looks like: their build, their clothes and their hair. Everybody has a
## number that says all of this for them, so nothing has to be sent about passers-by. Who
## buys clothes or has their hair done gets a second number with what they chose. How it is
## all drawn is in BodyKit and Looks.

enum { MAN, WOMAN }
enum { JACKET, TEE, SHIRT, HOODIE, SUIT, UNIFORM, VEST, APRON, ARMY, SWIM } ## above; an apron is worn over a T-shirt, at work, ARMY are soldiers, in armor, and SWIM is a swimsuit, or nothing for men
enum { TROUSERS, SHORTS, BARE, BOARD } ## below; the last two are barefoot: the rest of a swimsuit, and board shorts
enum { SHORT, SHAVED, LONG, TAIL, BUN, CURLS, AFRO, MOHAWK, BOB, BALD } ## hair
enum { NO_HAT, CAP, BEANIE, PEAKED, HELMET }

## Man or woman, how stout, what they wear above and below, hair, a beard, and a hat.
const PEOPLE: Array[Array] = [
	[MAN, 0.0, JACKET, TROUSERS, SHORT, false, NO_HAT],
	[MAN, 0.15, TEE, TROUSERS, SHORT, true, NO_HAT],
	[MAN, 1.0, SHIRT, TROUSERS, SHAVED, true, NO_HAT],
	[MAN, 0.0, HOODIE, TROUSERS, SHORT, false, CAP],
	[MAN, 0.35, TEE, SHORTS, CURLS, false, NO_HAT],
	[MAN, 0.2, SUIT, TROUSERS, SHORT, false, NO_HAT],
	[WOMAN, 0.0, TEE, TROUSERS, LONG, false, NO_HAT],
	[WOMAN, 0.1, JACKET, TROUSERS, TAIL, false, NO_HAT],
	[WOMAN, 0.2, SUIT, TROUSERS, BUN, false, NO_HAT],
	[WOMAN, 0.0, TEE, SHORTS, CURLS, false, NO_HAT],
	[WOMAN, 0.6, HOODIE, TROUSERS, LONG, false, NO_HAT],
	[MAN, 0.1, JACKET, TROUSERS, SHORT, true, BEANIE],
	[MAN, 0.15, UNIFORM, TROUSERS, SHORT, false, PEAKED],
	[WOMAN, 0.05, UNIFORM, TROUSERS, SHORT, false, PEAKED],
]
const OFFICERS := 2 ## the last ones

## What a store has its clerks wear: above, its colour, below, its colour, and a hat of
## the colour of the shirt or none.
const AT_WORK := {
	Rooms.GUNS: [SHIRT, 3, TROUSERS, 7, CAP],
	Rooms.DINER: [APRON, 7, TROUSERS, 2, NO_HAT],
	Rooms.BURGERS: [TEE, 0, TROUSERS, 2, CAP],
	Rooms.PETROL: [TEE, 12, TROUSERS, 3, CAP],
	Rooms.CLOTHES: [SUIT, 1, TROUSERS, 3, NO_HAT],
	Rooms.HAIR: [APRON, 10, TROUSERS, 2, NO_HAT],
	Rooms.POLICE: [UNIFORM, 0, TROUSERS, 0, NO_HAT],
	Rooms.GARAGE: [SHIRT, 1, TROUSERS, 5, CAP],
	Rooms.MODS: [TEE, 11, TROUSERS, 5, BEANIE],
}

## With this bit in what they have chosen, somebody is in uniform: a player who is on duty
## as police. The rest of it is what they wear at home.
const BADGE := 1 << 34
## Above that is who they are, if a player has said so: see body(). It comes from them and not
## from a store, so a server does not keep it.
const BODY := 1 << 35
const BODY_AT := 35

## The color each of the faces has unless somebody has picked another: there are as many men and women.
const SKINS: Array[Color] = [Color("cb917a"), Color("d39a7a"), Color("c98c66"), Color("9a6a49"), Color("6f4834"), Color("d29c78")]
const SEXES: Array[String] = ["Man", "Woman"]
const TONES: Array[Array] = [["Very light", Color("d6a58b")], ["Light", Color("d39a7a")], ["Medium light", Color("c98c66")], ["Medium", Color("b67a55")], ["Medium dark", Color("9a6a49")], ["Brown", Color("7f5439")], ["Dark", Color("684330")], ["Very dark", Color("4a2f22")]]
const UNIFORM_BLUE := Color("263450")

# What there is, as one reads it in a store. Passers-by wear the first few of each list of
# colours, and nobody but those who bought them the rest.
const TOPS: Array[Array] = [[TEE, "T-shirt", 20], [VEST, "Sleeveless shirt", 18], [SHIRT, "Shirt", 45], [HOODIE, "Hoodie", 55], [JACKET, "Jacket", 120], [SUIT, "Suit", 400]]
const PANTS: Array[Array] = [[TROUSERS, "Pants", 40], [SHORTS, "Shorts", 25]]
const HATS: Array[Array] = [[NO_HAT, "No hat", 0], [CAP, "Baseball cap", 25], [BEANIE, "Beanie", 20]]
const SHOE_PRICE := 60
const CUTS: Array[Array] = [[SHORT, "Short", 25], [SHAVED, "Buzz cut", 15], [BALD, "Shaved head", 15], [CURLS, "Curls", 35], [AFRO, "Afro", 45], [MOHAWK, "Mohawk", 40], [BOB, "Bob", 35], [LONG, "Long", 45], [TAIL, "Ponytail", 35], [BUN, "Bun", 35]]
const DYE_PRICE := 40
const BEARD_PRICE := 15

const CLOTH: Array[Array] = [["Mustard", Color("c9a227")], ["Blue", Color("34506b")], ["Dark red", Color("7a3b36")], ["Green", Color("4a5b4c")], ["Beige", Color("8f8b80")], ["Charcoal", Color("2b2f33")], ["Rust", Color("a4654a")],
	["Teal", Color("5f7f86")], ["Cream", Color("d0c7b4")], ["Plum", Color("6b4a63")], ["White", Color("e6e4de")], ["Black", Color("141517")], ["Red", Color("b5251f")], ["Orange", Color("d2691e")], ["Lime", Color("86a82f")], ["Sky blue", Color("6fa3cf")],
	["Royal blue", Color("23479c")], ["Pink", Color("d27a98")], ["Purple", Color("57348a")]]
const PASSERS_CLOTH := 10
const SUIT_CLOTH: Array[Array] = [["Navy", Color("2a2f3a")], ["Gray", Color("3b3d42")], ["Brown", Color("4a4238")], ["Black", Color("23262b")], ["White", Color("dcd9d0")], ["Light gray", Color("85888c")], ["Burgundy", Color("4f1d24")], ["Royal blue", Color("233a78")]]
const PASSERS_SUITS := 4
## What people wear in the water. On board shorts there is one of so many prints, said by `shoes`, for they have none.
const PRINTS := 4
const SWIM_CLOTH: Array[Array] = [["Red", Color("b5251f")], ["Navy", Color("1f2f52")], ["Teal", Color("1f7f86")], ["Black", Color("17181b")], ["Coral", Color("d8604a")], ["Royal blue", Color("23479c")], ["Yellow", Color("d8a81f")],
	["Sky blue", Color("5a9cd0")], ["Green", Color("2f7a4a")], ["Purple", Color("57348a")], ["Pink", Color("cf5f8a")], ["Orange", Color("d2691e")]]
const LIFEGUARD_RED := 0
const PANTS_CLOTH: Array[Array] = [["Navy", Color("2a3140")], ["Brown", Color("4b4438")], ["Black", Color("23282a")], ["Gray", Color("5d6266")], ["Green", Color("38483f")], ["Denim", Color("3c5578")], ["Light denim", Color("7690ad")], ["Khaki", Color("a08c66")], ["White", Color("d9d6cd")], ["Red", Color("8d2a26")]]
const PASSERS_PANTS := 5
const HAT_CLOTH := CLOTH
const PASSERS_HATS := 4
const SHOES: Array[Array] = [["Black", Color("1c1917")], ["White", Color("d9d6cf")], ["Brown", Color("3a2a1e")], ["Navy", Color("2b2f36")], ["Red", Color("8c2f28")], ["Cream", Color("e4e1da")], ["Gray", Color("4a4d52")]]
const HAIR: Array[Array] = [["Black", Color("1d1714")], ["Dark brown", Color("4b2f1f")], ["Light brown", Color("8a6236")], ["Ash blond", Color("b7a68c")], ["Gray", Color("6d6a66")], ["Auburn", Color("7d3420")], ["Blond", Color("bb9663")], ["Platinum", Color("cfc5ae")],
	["Red", Color("b3261d")], ["Pink", Color("d6618f")], ["Purple", Color("6a3a9c")], ["Blue", Color("2f63b8")], ["Green", Color("3f9250")]]
const PASSERS_HAIR := 6

var sex := MAN
var stout := 0.0
var face := 0
var tone := 0 ## the color of their skin, counted from 1 in TONES, or 0 for that of the face
var own := false ## these are what a player has picked, and go into the number
var above := TEE
var coat := 0 ## the colour of that, in CLOTH, or in SUIT_CLOTH for a suit
var below := TROUSERS
var legs := 0
var shoes := 0
var hat := NO_HAT
var hat_tint := 0
var hair := SHORT
var hair_tint := 0
var beard := false


## Somebody by their number; `chosen` is what they have picked for themselves, 0 if nothing.
static func of(role: int, look: int, chosen := 0) -> Outfit:
	var h := hash(look * 7 + role)
	var row := who(role, look)
	if chosen & BODY: # somebody else of the same kind, if that is not who they want to be
		while PEOPLE[row][0] != (chosen >> BODY_AT + 1 & 1):
			row = (row + 5) % (PEOPLE.size() - OFFICERS)
	var o := like(row)
	o.face = h % SKINS.size()
	o.legs = (h >> 12) % PASSERS_PANTS
	o.coat = (h >> 8) % (PASSERS_SUITS if o.above == SUIT else PASSERS_CLOTH)
	o.hat_tint = (h >> 6) % PASSERS_HATS
	o.hair_tint = (h >> 4) % PASSERS_HAIR
	if role == Person.CLERK:
		var work: Array = AT_WORK[store_of(look)]
		o.above = work[0]
		o.coat = work[1]
		o.below = work[2]
		o.legs = work[3]
		o.hat = work[4]
		o.hat_tint = work[1]
	if role == Person.GUARD:
		o.above = SHIRT
		o.coat = 5
		o.below = TROUSERS
		o.legs = 2
		o.hat = CAP
		o.hat_tint = 5
		o.shoes = 0
	if role == Person.CROOK: # one is to know them from passers-by
		o.above = HOODIE if h % 3 > 0 else JACKET
		o.coat = 2
		o.below = TROUSERS
		o.legs = 2
		o.hat = BEANIE
		o.hat_tint = 5
	if role == Person.SOLDIER:
		o.sex = WOMAN if h % 5 == 0 else MAN
		o.stout = 0.0
		o.above = ARMY
		o.below = TROUSERS
		o.hat = HELMET
		o.hat_tint = 0
		o.hair = BUN if o.sex == WOMAN else SHAVED if h % 2 == 0 else SHORT
		o.hair_tint = (h >> 4) % 3 # black or brown: below a helmet only the nape is seen, and red or gray looks like something else there
		o.beard = false
		o.shoes = 0
	if role == Person.BATHER or role == Person.LIFEGUARD:
		o.above = SWIM
		o.coat = (h >> 8) % SWIM_CLOTH.size()
		o.below = BOARD if o.sex == MAN or h >> 16 & 3 == 0 else BARE
		o.legs = (h >> 12) % SWIM_CLOTH.size()
		o.shoes = (h >> 18) % PRINTS
		o.hat = CAP if h >> 21 & 7 == 0 else NO_HAT
	if role == Person.LIFEGUARD:
		o.stout = 0.0
		o.below = BOARD
		o.legs = LIFEGUARD_RED
		o.shoes = 0
		o.coat = LIFEGUARD_RED
		if o.sex == MAN:
			o.above = TEE
			o.coat = 10
		o.hat = CAP
		o.hat_tint = 12
	if role != Person.OFFICER and role != Person.SOLDIER:
		if chosen & BODY:
			o.be(chosen >> BODY_AT)
		if chosen & 1:
			o._choose(chosen)
	return o


## One of PEOPLE, in the first of all colours.
## How tall they are, times somebody of 1.78 m. `look` is the number they came with.
func tall(look: int) -> float:
	return (0.94 if sex == WOMAN else 1.0) * (0.975 + (hash(look) >> 9 & 15) / 15.0 * 0.05)


static func like(row: int) -> Outfit:
	var p := PEOPLE[row]
	var o := Outfit.new()
	o.sex = p[0]
	o.stout = p[1]
	o.above = p[2]
	o.below = p[3]
	o.hair = p[4]
	o.beard = p[5]
	o.hat = p[6]
	o.shoes = row % SHOES.size() if o.above != UNIFORM and o.above != SUIT else 0
	return o


## The kind of store a clerk with this number works in.
static func store_of(look: int) -> int:
	return Stores.KINDS[(look & 15) % Stores.KINDS.size()]


## Which of PEOPLE somebody with this number is.
static func who(role: int, look: int) -> int:
	var h := hash(look * 13 + 5)
	if role == Person.OFFICER:
		return PEOPLE.size() - OFFICERS + h % OFFICERS
	return h % (PEOPLE.size() - OFFICERS)


## Who they are, without what they wear: a number that is never 0. Whatever comes over the wire
## in place of one is made into something that exists, see be().
func body() -> int:
	return 1 | sex << 1 | face << 2 | tone << 5


func be(n: int) -> void:
	own = true
	sex = n >> 1 & 1
	face = (n >> 2 & 7) % SKINS.size()
	tone = mini(n >> 5 & 15, TONES.size())


## What somebody has chosen to wear, on that body; 0 for the one they were given.
static func with_body(chosen: int, n: int) -> int:
	var o := Outfit.new()
	o.be(n)
	return chosen & BODY - 1 | (o.body() << BODY_AT if n != 0 else 0)


func skin() -> Color:
	return TONES[tone - 1][1] if tone > 0 else SKINS[face]


## The one of TONES that is nearest to what they have.
func tone_now() -> int:
	var best := 1
	for k in TONES.size():
		if absf(TONES[k][1].get_luminance() - skin().get_luminance()) < absf(TONES[best - 1][1].get_luminance() - skin().get_luminance()):
			best = k + 1
	return best


## All that one can choose, in one number that is never 0.
func pack() -> int:
	return (body() << BODY_AT if own else 0) | 1 | above << 1 | coat << 4 | below << 9 | legs << 10 | shoes << 14 | hat << 18 | hat_tint << 20 | hair << 25 | hair_tint << 29 | int(beard) << 33


func _choose(n: int) -> void:
	above = n >> 1 & 7
	coat = n >> 4 & 31
	below = n >> 9 & 1
	legs = n >> 10 & 15
	shoes = n >> 14 & 15
	hat = n >> 18 & 3
	hat_tint = n >> 20 & 31
	hair = n >> 25 & 15
	hair_tint = n >> 29 & 15
	beard = n >> 33 & 1 == 1
	# Whatever comes over the wire is made into something that exists.
	above = above if TOPS.any(func(t: Array) -> bool: return t[0] == above) else TEE
	hat = mini(hat, BEANIE)
	hair = mini(hair, BALD)
	coat %= tops_in().size()
	legs %= PANTS_CLOTH.size()
	shoes %= SHOES.size()
	hat_tint %= HAT_CLOTH.size()
	hair_tint %= HAIR.size()
	if n & BADGE:
		above = UNIFORM
		below = TROUSERS
		shoes = 0
		hat = PEAKED


## The colours there are of what they wear above.
func tops_in() -> Array[Array]:
	return SUIT_CLOTH if above == SUIT else SWIM_CLOTH if above == SWIM else CLOTH


func coat_colour() -> Color:
	return UNIFORM_BLUE if above == UNIFORM else tops_in()[coat][1]


func legs_colour() -> Color:
	if below >= BARE:
		return SWIM_CLOTH[legs][1] if below == BOARD else coat_colour()
	return UNIFORM_BLUE.darkened(0.25) if above == UNIFORM else PANTS_CLOTH[legs][1]


static func _price(of_: Array[Array], what: int) -> int:
	for row in of_:
		if row[0] == what:
			return row[2]
	return 0


## What it costs to look like this in a store of that kind if one looks like `now`; -1 if
## that is not what they do there. Another colour is another shirt.
func price(now: Outfit, kind: int) -> int:
	var clothes := 0
	var cut := 0
	if above != now.above or coat != now.coat:
		clothes += _price(TOPS, above)
	if below != now.below or legs != now.legs:
		clothes += _price(PANTS, below)
	if shoes != now.shoes:
		clothes += SHOE_PRICE
	if hat != now.hat or hat != NO_HAT and hat_tint != now.hat_tint:
		clothes += _price(HATS, hat)
	if hair != now.hair:
		cut += _price(CUTS, hair)
	if hair_tint != now.hair_tint:
		cut += DYE_PRICE
	if beard != now.beard:
		cut += BEARD_PRICE
	if kind == Rooms.CLOTHES and cut == 0:
		return clothes
	if kind == Rooms.HAIR and clothes == 0 and hat == now.hat:
		return cut
	return -1
