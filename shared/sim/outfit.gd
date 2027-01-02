class_name Outfit
extends RefCounted
## What somebody looks like: their build, their clothes and their hair. Everybody has a
## number that says all of this for them, so nothing has to be sent about passers-by. Who
## buys clothes or has their hair done gets a second number with what they chose. How it is
## all drawn is in BodyKit and Looks.

enum { MAN, WOMAN }
## Above. An apron is worn over a T-shirt, at work, ARMY are soldiers, in armor, and SWIM is a swimsuit, or nothing for men.
enum { JACKET, TEE, SHIRT, HOODIE, SUIT, UNIFORM, VEST, APRON, ARMY, SWIM, PLAID, DENIM, PADDED, POLO, SWEATER, BLAZER, OFFICE, HIVIS, OVERALLS, WESTERN, SHORT_SHIRT }
enum { TROUSERS, SHORTS, BARE, BOARD, BOOTS } ## below; BARE and BOARD are barefoot: the rest of a swimsuit, and board shorts
enum { SHORT, SHAVED, LONG, TAIL, BUN, CURLS, AFRO, MOHAWK, BOB, BALD } ## hair
enum { NO_HAT, CAP, BEANIE, PEAKED, HELMET, COWBOY, STRAW, FEDORA, BUCKET, FLAT, BANDANA, TRUCKER, BACKWARDS, HARD }

## Where one meets somebody: in the city, in the suburbs, out in the country, or where people work with
## their hands.
enum { CITY = 1, TOWN = 2, COUNTRY = 4, WORK = 8 }

## What kinds of people there are, and of each what they may have: of every list each of them has one
## thing, and what is in it twice is twice as common. `weight` says how heavy they are on average, from
## -1 to 1, and `beard` how many out of eight men have one.
const PEOPLE: Array[Dictionary] = [
	{sex = MAN, where = CITY | TOWN, weight = 0.0, above = [JACKET, TEE, HOODIE, SWEATER], coat = [0, 1, 2, 3, 4, 5, 6, 7, 8, 9], below = [TROUSERS], legs = [0, 1, 2, 3, 5], shoes = [0, 1, 2, 3, 6], hair = [SHORT, SHORT, SHAVED, CURLS], beard = 2, hat = [NO_HAT, NO_HAT, NO_HAT, CAP, BEANIE], tint = [1, 3, 5, 11, 2]},
	{sex = MAN, where = CITY, weight = 0.0, above = [SUIT], coat = [0, 1, 2, 3, 5], below = [TROUSERS], legs = [0, 2, 3], shoes = [0], hair = [SHORT, SHORT, SHAVED, BALD], beard = 1, hat = [NO_HAT, NO_HAT, NO_HAT, NO_HAT, FEDORA], tint = [5, 11, 19, 21]},
	{sex = MAN, where = CITY, weight = 0.1, above = [OFFICE], coat = [10, 10, 15, 8, 5], below = [TROUSERS], legs = [0, 2, 3, 7], shoes = [0, 2], hair = [SHORT, SHORT, BALD, SHAVED], beard = 2, hat = [NO_HAT], tint = [5]},
	{sex = MAN, where = CITY | TOWN, weight = 0.1, above = [BLAZER, SWEATER, SHIRT], coat = [5, 4, 1, 21, 19, 9], below = [TROUSERS], legs = [5, 0, 7, 2], shoes = [2, 0], hair = [SHORT, CURLS, BOB, BALD], beard = 4, hat = [NO_HAT, NO_HAT, NO_HAT, FLAT, FEDORA], tint = [5, 20, 19, 4]},
	{sex = MAN, where = TOWN, weight = 0.2, above = [TEE, POLO, SHORT_SHIRT, SHIRT], coat = [0, 1, 2, 3, 7, 8, 10, 15, 21], below = [TROUSERS, SHORTS], legs = [5, 6, 7, 0, 3], shoes = [1, 6, 5, 2], hair = [SHORT, SHAVED, CURLS, BALD], beard = 3, hat = [NO_HAT, NO_HAT, NO_HAT, CAP, BACKWARDS, BUCKET], tint = [1, 2, 11, 10, 4, 21]},
	{sex = MAN, where = CITY | TOWN, weight = 0.0, above = [DENIM, PADDED, HOODIE], coat = [1, 5, 3, 2, 23, 11], below = [TROUSERS], legs = [5, 2, 3, 6], shoes = [0, 1, 2], hair = [SHORT, CURLS, SHAVED, TAIL], beard = 3, hat = [NO_HAT, NO_HAT, BEANIE, CAP], tint = [5, 11, 2, 3]},
	{sex = WOMAN, where = CITY | TOWN, weight = 0.0, above = [TEE, SWEATER, JACKET], coat = [0, 1, 2, 3, 4, 7, 8, 9], below = [TROUSERS], legs = [0, 2, 5, 3], shoes = [0, 1, 2, 5], hair = [LONG, TAIL, BOB, CURLS, BUN], beard = 0, hat = [NO_HAT, NO_HAT, NO_HAT, NO_HAT, BEANIE], tint = [9, 5, 8, 2]},
	{sex = WOMAN, where = CITY, weight = 0.0, above = [SUIT, BLAZER, OFFICE], coat = [0, 1, 2, 3], below = [TROUSERS], legs = [0, 2, 3], shoes = [0], hair = [BUN, BOB, LONG, SHORT], beard = 0, hat = [NO_HAT], tint = [5]},
	{sex = WOMAN, where = TOWN, weight = 0.1, above = [TEE, VEST, SHORT_SHIRT], coat = [0, 2, 7, 8, 10, 15, 17, 9], below = [SHORTS, TROUSERS], legs = [5, 6, 7, 0], shoes = [1, 5, 2], hair = [CURLS, TAIL, LONG, BOB], beard = 0, hat = [NO_HAT, NO_HAT, NO_HAT, NO_HAT, STRAW, BUCKET, CAP], tint = [22, 8, 7, 17]},
	{sex = WOMAN, where = CITY | TOWN, weight = 0.0, above = [DENIM, PADDED, HOODIE], coat = [1, 2, 5, 19, 23, 7], below = [TROUSERS, BOOTS], legs = [5, 2, 3], shoes = [2, 0], hair = [LONG, BOB, SHORT, TAIL], beard = 0, hat = [NO_HAT, NO_HAT, NO_HAT, BEANIE, FEDORA], tint = [5, 9, 19, 4]},
	{sex = MAN, where = TOWN | COUNTRY, weight = 0.3, above = [VEST, TEE], coat = [5, 10, 11, 23, 2], below = [SHORTS, TROUSERS], legs = [5, 6, 7, 4], shoes = [1, 0, 2], hair = [LONG, SHAVED, SHORT, MOHAWK], beard = 5, hat = [TRUCKER, TRUCKER, BACKWARDS, BANDANA, NO_HAT], tint = [12, 1, 23, 11, 3]},
	{sex = MAN, where = COUNTRY, weight = 0.1, above = [PLAID, WESTERN, WESTERN], coat = [12, 1, 3, 20, 19, 8, 15], below = [BOOTS], legs = [5, 5, 6, 0], shoes = [2, 2, 0], hair = [SHORT, LONG, SHAVED, CURLS], beard = 4, hat = [COWBOY, COWBOY, COWBOY, COWBOY, NO_HAT], tint = [19, 20, 11, 8, 4]},
	{sex = MAN, where = COUNTRY, weight = 0.5, above = [OVERALLS], coat = [10, 4, 2, 3, 8], below = [TROUSERS], legs = [5], shoes = [2], hair = [SHORT, BALD, SHAVED, LONG], beard = 6, hat = [TRUCKER, STRAW, STRAW, NO_HAT], tint = [22, 22, 3, 12]},
	{sex = MAN, where = COUNTRY, weight = 0.3, above = [PLAID, PADDED, DENIM], coat = [12, 3, 1, 23, 19, 6], below = [BOOTS, TROUSERS], legs = [5, 1, 7, 6], shoes = [2, 0], hair = [SHORT, LONG, BALD], beard = 6, hat = [TRUCKER, TRUCKER, COWBOY, BEANIE, NO_HAT], tint = [23, 12, 3, 19, 11]},
	{sex = WOMAN, where = COUNTRY, weight = 0.1, above = [PLAID, PLAID, DENIM], coat = [12, 1, 3, 17, 15, 19], below = [BOOTS], legs = [5, 6, 0], shoes = [2], hair = [LONG, TAIL, BOB, LONG], beard = 0, hat = [COWBOY, COWBOY, NO_HAT, NO_HAT], tint = [20, 19, 8, 4]},
	{sex = WOMAN, where = COUNTRY, weight = 0.3, above = [TEE, VEST, SHORT_SHIRT], coat = [10, 2, 8, 7, 12], below = [BOOTS, SHORTS], legs = [5, 6, 5], shoes = [2, 1], hair = [TAIL, LONG, BUN, CURLS], beard = 0, hat = [TRUCKER, STRAW, NO_HAT, NO_HAT, BANDANA], tint = [22, 12, 17, 1]},
	{sex = MAN, where = WORK, weight = 0.2, above = [HIVIS, HIVIS, OVERALLS], coat = [1, 5, 21, 3], below = [TROUSERS], legs = [0, 1, 5, 7], shoes = [2, 0], hair = [SHORT, SHAVED, BALD], beard = 4, hat = [HARD, HARD, HARD, CAP], tint = [0, 10, 13, 1]},
	{sex = MAN, where = WORK, weight = 0.3, above = [SHORT_SHIRT, TEE, PLAID], coat = [1, 5, 4, 3, 12], below = [TROUSERS, BOOTS], legs = [5, 1, 7], shoes = [2, 0], hair = [SHORT, SHAVED, CURLS, BALD], beard = 4, hat = [NO_HAT, CAP, TRUCKER, BANDANA], tint = [11, 1, 13, 12]},
	{sex = WOMAN, where = WORK, weight = 0.1, above = [HIVIS], coat = [1, 5, 21], below = [TROUSERS, BOOTS], legs = [0, 5, 1], shoes = [2, 0], hair = [TAIL, BUN, SHORT], beard = 0, hat = [HARD, HARD, NO_HAT], tint = [0, 10, 13]},
	{sex = MAN, where = 0, weight = 0.1, above = [UNIFORM], coat = [0], below = [TROUSERS], legs = [0], shoes = [0], hair = [SHORT, SHAVED], beard = 0, hat = [PEAKED], tint = [0]},
	{sex = WOMAN, where = 0, weight = 0.0, above = [UNIFORM], coat = [0], below = [TROUSERS], legs = [0], shoes = [0], hair = [SHORT, BUN], beard = 0, hat = [PEAKED], tint = [0]},
]
const OFFICERS := 2 ## the last ones

## What everybody has more or less of. Each goes from 1 to 15 with 8 in the middle, and all of
## them are in one number, four bits each. Of the first one there is how tall somebody is, and
## for the others tools/models/shapes.gd has worked out which way each place on a body goes.
enum { HEIGHT, WEIGHT, MUSCLES, BUILD, HEAD, JAW, CHIN, CHEEKS, NOSE_WIDTH, NOSE_LENGTH, NOSE_SIZE, MOUTH, LIPS, EARS, AXES }
const AXIS: Array[Array] = [["Height", "Short", "Tall"], ["Weight", "Thin", "Heavy"], ["Muscles", "Slack", "Strong"], ["Build", "Wide hips", "Wide shoulders"], ["Head", "Long", "Round"], ["Jaw", "Narrow", "Wide"], ["Chin", "Small", "Large"],
	["Cheekbones", "Flat", "High"], ["Nose width", "Narrow", "Wide"], ["Nose length", "Short", "Long"], ["Nose size", "Small", "Large"], ["Mouth", "Narrow", "Wide"], ["Lips", "Thin", "Full"], ["Ears", "Small", "Large"]]
const USUAL := 0x88888888888888 ## in the middle of everything
const TALLER := 0.055 ## how much the most of that is, compared to somebody of 1.78 m
## And what moves with them, see moves(): up and down by itself for what is there twice.
const MOVES := 16
## How much more than MakeHuman's body does they go there, for one is to see it from across the street.
const MORE: Array[float] = [1.7, 2.1, 1.0, 1.5, 1.4, 1.2, 1.4, 1.5, 1.0, 1.6, 1.6, 1.5, 1.4, 1.5, 1.6, 1.2]

## What a store has its clerks wear: above, its colour, below, its colour, and a hat of
## the colour of the shirt or none.
const AT_WORK := {
	Rooms.GUNS: [PLAID, 3, TROUSERS, 7, TRUCKER],
	Rooms.DINER: [APRON, 7, TROUSERS, 2, NO_HAT],
	Rooms.BURGERS: [TEE, 0, TROUSERS, 2, CAP],
	Rooms.PETROL: [POLO, 12, TROUSERS, 3, CAP],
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
const WHO := 1023 << BODY_AT ## all of that
const HIGH := 63 << 45 ## what there is no room for below, of what they wear above, below and on their head
const CLOTHES := BADGE - 1 | HIGH ## and what a store sells

## The color each of the faces has unless somebody has picked another: there are as many men and women.
const SKINS: Array[Color] = [Color("cb917a"), Color("d39a7a"), Color("c98c66"), Color("9a6a49"), Color("6f4834"), Color("d29c78"), Color("d6a58b"), Color("c98c66"), Color("d39a7a"), Color("d09676")]
const DARK: Array[int] = [3, 4] ## those whose hair is black or brown, and often in curls
const SEXES: Array[String] = ["Man", "Woman"]
const TONES: Array[Array] = [["Very light", Color("d6a58b")], ["Light", Color("d39a7a")], ["Medium light", Color("c98c66")], ["Medium", Color("b67a55")], ["Medium dark", Color("9a6a49")], ["Brown", Color("7f5439")], ["Dark", Color("684330")], ["Very dark", Color("4a2f22")]]
const UNIFORM_BLUE := Color("263450")

# What there is, as one reads it in a store. Passers-by wear the first few of each list of
# colours, and nobody but those who bought them the rest.
# What women have under another name has that at the end, and what there is only for men nothing.
const TOPS: Array[Array] = [[TEE, "T-shirt", 20], [VEST, "Sleeveless shirt", 18], [POLO, "Striped polo", 35, ""], [SHORT_SHIRT, "Short-sleeved shirt", 35, "Blouse"], [SHIRT, "Shirt", 45], [PLAID, "Plaid shirt", 45], [WESTERN, "Western shirt", 60, ""],
	[OFFICE, "Shirt and tie", 80, "Long cardigan"], [SWEATER, "Sweater", 60], [HOODIE, "Hoodie", 55], [OVERALLS, "Overalls", 75, ""], [HIVIS, "Work vest", 40], [PADDED, "Vest and shirt", 90], [JACKET, "Jacket", 120], [DENIM, "Denim jacket", 110, "Belted jacket"], [BLAZER, "Blazer", 220], [SUIT, "Suit", 400]]
const HERS := {POLO: SHORT_SHIRT, WESTERN: PLAID, OVERALLS: DENIM} ## what a woman wears instead of what is only for men
const PANTS: Array[Array] = [[TROUSERS, "Pants", 40], [BOOTS, "Jeans and boots", 90], [SHORTS, "Shorts", 25]]
const HATS: Array[Array] = [[NO_HAT, "No hat", 0], [CAP, "Baseball cap", 25], [BACKWARDS, "Cap worn backward", 25], [TRUCKER, "Trucker cap", 20], [BEANIE, "Beanie", 20], [BUCKET, "Bucket hat", 30], [BANDANA, "Bandana", 15],
	[FLAT, "Flat cap", 45], [FEDORA, "Fedora", 70], [COWBOY, "Cowboy hat", 95], [STRAW, "Straw hat", 35], [HARD, "Hard hat", 40]]
const SHOE_PRICE := 60
const CUTS: Array[Array] = [[SHORT, "Short", 25], [SHAVED, "Buzz cut", 15], [BALD, "Shaved head", 15], [CURLS, "Curls", 35], [AFRO, "Afro", 45], [MOHAWK, "Mohawk", 40], [BOB, "Bob", 35], [LONG, "Long", 45], [TAIL, "Ponytail", 35], [BUN, "Bun", 35]]
const DYE_PRICE := 40
const BEARD_PRICE := 15

const CLOTH: Array[Array] = [["Mustard", Color("c9a227")], ["Blue", Color("34506b")], ["Dark red", Color("7a3b36")], ["Green", Color("4a5b4c")], ["Beige", Color("8f8b80")], ["Charcoal", Color("2b2f33")], ["Rust", Color("a4654a")],
	["Teal", Color("5f7f86")], ["Cream", Color("d0c7b4")], ["Plum", Color("6b4a63")], ["White", Color("e6e4de")], ["Black", Color("141517")], ["Red", Color("b5251f")], ["Orange", Color("d2691e")], ["Lime", Color("86a82f")], ["Sky blue", Color("6fa3cf")],
	["Royal blue", Color("23479c")], ["Pink", Color("d27a98")], ["Purple", Color("57348a")], ["Brown", Color("5a3d28")], ["Tan", Color("a8865a")], ["Dark blue", Color("1f2a44")], ["Straw", Color("b39c72")], ["Olive", Color("5b5a36")]]
const SUIT_CLOTH: Array[Array] = [["Navy", Color("2a2f3a")], ["Gray", Color("3b3d42")], ["Brown", Color("4a4238")], ["Black", Color("23262b")], ["White", Color("dcd9d0")], ["Light gray", Color("85888c")], ["Burgundy", Color("4f1d24")], ["Royal blue", Color("233a78")]]
## What people wear in the water. On board shorts there is one of so many prints, said by `shoes`, for they have none.
const PRINTS := 4
const SWIM_CLOTH: Array[Array] = [["Red", Color("b5251f")], ["Navy", Color("1f2f52")], ["Teal", Color("1f7f86")], ["Black", Color("17181b")], ["Coral", Color("d8604a")], ["Royal blue", Color("23479c")], ["Yellow", Color("d8a81f")],
	["Sky blue", Color("5a9cd0")], ["Green", Color("2f7a4a")], ["Purple", Color("57348a")], ["Pink", Color("cf5f8a")], ["Orange", Color("d2691e")]]
const LIFEGUARD_RED := 0
const PANTS_CLOTH: Array[Array] = [["Navy", Color("2a3140")], ["Brown", Color("4b4438")], ["Black", Color("23282a")], ["Gray", Color("5d6266")], ["Green", Color("38483f")], ["Denim", Color("3c5578")], ["Light denim", Color("7690ad")], ["Khaki", Color("a08c66")], ["White", Color("d9d6cd")], ["Red", Color("8d2a26")]]
const HAT_CLOTH := CLOTH
const SHOES: Array[Array] = [["Black", Color("1c1917")], ["White", Color("d9d6cf")], ["Brown", Color("3a2a1e")], ["Navy", Color("2b2f36")], ["Red", Color("8c2f28")], ["Cream", Color("e4e1da")], ["Gray", Color("4a4d52")]]
const HAIR: Array[Array] = [["Black", Color("1d1714")], ["Dark brown", Color("4b2f1f")], ["Light brown", Color("8a6236")], ["Ash blond", Color("b7a68c")], ["Gray", Color("6d6a66")], ["Auburn", Color("7d3420")], ["Blond", Color("bb9663")], ["Platinum", Color("cfc5ae")],
	["Red", Color("b3261d")], ["Pink", Color("d6618f")], ["Purple", Color("6a3a9c")], ["Blue", Color("2f63b8")], ["Green", Color("3f9250")]]
const HAIR_OF: Array[int] = [0, 1, 1, 1, 2, 2, 3, 6, 5, 4] ## what passers-by have
const HAIR_OF_DARK: Array[int] = [0, 0, 0, 0, 1, 1, 4]

var sex := MAN
var shape := 0 ## how much they have of everything in AXIS, or 0 if that is in the middle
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


## Somebody by their number; `chosen` is what they have picked for themselves, 0 if nothing, and
## so is `shaped`, see AXIS.
static func of(role: int, look: int, chosen := 0, shaped := 0) -> Outfit:
	var h := hash(look * 7 + role)
	var row := who(role, look)
	if chosen & BODY: # somebody else of the same kind, if that is not who they want to be
		while PEOPLE[row].sex != (chosen >> BODY_AT + 1 & 1) or PEOPLE[row].where & (CITY | TOWN) == 0:
			row = (row + 1) % (PEOPLE.size() - OFFICERS)
	var p := PEOPLE[row]
	var o := Outfit.new()
	o.sex = p.sex
	o.face = h % SKINS.size()
	o.above = one_of(p.above, look, 1)
	o.coat = one_of(p.coat, look, 2) % o.tops_in().size()
	o.below = one_of(p.below, look, 3)
	o.legs = one_of(p.legs, look, 4)
	o.shoes = one_of(p.shoes, look, 5)
	o.hat = one_of(p.hat, look, 6)
	o.hat_tint = one_of(p.tint, look, 7)
	if o.hat == STRAW:
		o.hat_tint = 22 if h >> 9 & 3 > 0 else 20
	o.hair = one_of(p.hair, look, 8)
	o.beard = (h >> 20 & 7) < p.beard
	o.hair_tint = one_of(HAIR_OF, look, 9)
	if o.face in DARK:
		o.hair_tint = one_of(HAIR_OF_DARK, look, 9)
		if p.where != 0: # (but those in uniform have it short or tied up)
			o.hair = one_of([SHAVED, SHAVED, AFRO, CURLS, BALD] if o.sex == MAN else [CURLS, AFRO, BUN, TAIL], look, 8)
	o.shape = _shape(look, p.weight)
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
		o.above = ARMY
		o.below = TROUSERS
		o.hat = HELMET
		o.hat_tint = 0
		o.hair = BUN if o.sex == WOMAN else SHAVED if h % 2 == 0 else SHORT
		o.hair_tint = (h >> 4) % 3 # black or brown: below a helmet only the nape is seen, and red or gray looks like something else there
		o.beard = false
		o.shoes = 0
		o.shape = _shape(look, -0.1, 0.35, 0.3)
	if role == Person.BATHER or role == Person.LIFEGUARD:
		o.above = SWIM
		o.coat = (h >> 8) % SWIM_CLOTH.size()
		o.below = BOARD if o.sex == MAN or h >> 16 & 3 == 0 else BARE
		o.legs = (h >> 12) % SWIM_CLOTH.size()
		o.shoes = (h >> 18) % PRINTS
		o.hat = [CAP, STRAW, BUCKET, BACKWARDS][h >> 24 & 3] if h >> 21 & 3 == 0 else NO_HAT
		o.hat_tint = [10, 22, 15, 1][h >> 24 & 3]
	if role == Person.LIFEGUARD:
		o.shape = _shape(look, -0.15, 0.5, 0.2)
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
	if o.sex == WOMAN:
		o.above = HERS.get(o.above, o.above)
	if shaped != 0:
		o.shape = shaped
	return o


## The thing somebody with that number has out of a list, whatever they have out of the others.
static func one_of(list: Array, look: int, which: int) -> int:
	return list[(hash(Vector2i(look, which)) >> 3) % list.size()]


## Somebody's build and face: few have much or little of anything, most are in the middle.
static func _shape(look: int, weight: float, muscles := 0.0, spread := 1.0) -> int:
	var o := 0
	for axis in AXES:
		var h := hash(Vector2i(look, 100 + axis))
		var much := (h & 255) / 255.0 + (h >> 8 & 255) / 255.0 - 1.0
		match axis:
			WEIGHT:
				much = much * 1.1 * spread + weight
			MUSCLES:
				much = much * 0.9 * spread + muscles
			BUILD:
				much *= 0.9
			EARS, MOUTH, LIPS:
				much *= 1.1
			HEIGHT:
				much *= 1.2
			_:
				much *= 1.3
		o |= clampi(roundi(8.0 + much * 7.0), 1, 15) << axis * 4
	return o


## Any build and face there is among passers-by.
static func any_shape(n: int) -> int:
	return _shape(n, 0.05)


## One number of AXIS from -1 to 1.
func much(axis: int) -> float:
	var n := shape >> axis * 4 & 15
	return (n - 8) / 7.0 if n > 0 else 0.0


## Gives them so much of it, from 1 to 15.
func set_much(axis: int, n: int) -> void:
	if shape == 0:
		shape = USUAL
	shape = shape & ~(15 << axis * 4) | clampi(n, 1, 15) << axis * 4


## Whatever comes over the wire, as a shape that somebody can have; 0 for none.
static func shape_of(n: int) -> int:
	if n == 0:
		return 0
	var o := 0
	for axis in AXES:
		o |= maxi(n >> axis * 4 & 15, 1) << axis * 4
	return o


## How far everything in the parts moves for that, by the numbers tools/models/shapes.gd has: thin,
## heavy, slack, strong, wide hips, wide shoulders, and then the face.
func moves() -> PackedFloat32Array:
	var o := PackedFloat32Array()
	for axis: int in [WEIGHT, MUSCLES, BUILD]:
		o.append(maxf(-much(axis), 0.0))
		o.append(maxf(much(axis), 0.0))
	for axis in range(HEAD, AXES):
		o.append(much(axis))
	for m in MOVES:
		o[m] *= MORE[m]
	return o


## How tall they are, times somebody of 1.78 m.
func tall() -> float:
	return (0.94 if sex == WOMAN else 1.0) * (1.0 + TALLER * much(HEIGHT))


## One of PEOPLE, in the first of all there is, and in the middle of everything.
static func like(row: int) -> Outfit:
	var p := PEOPLE[row]
	var o := Outfit.new()
	o.sex = p.sex
	o.above = p.above[0]
	o.coat = p.coat[0]
	o.below = p.below[0]
	o.legs = p.legs[0]
	o.shoes = p.shoes[0]
	o.hair = p.hair[0]
	o.beard = p.beard > 4
	o.hat = p.hat[0]
	o.hat_tint = p.tint[0]
	return o


## The kind of store a clerk with this number works in.
static func store_of(look: int) -> int:
	return Stores.KINDS[(look & 15) % Stores.KINDS.size()]


## Which of PEOPLE somebody with this number is.
static func who(role: int, look: int) -> int:
	var h := hash(look * 13 + 5)
	if role == Person.OFFICER:
		return PEOPLE.size() - OFFICERS + h % OFFICERS
	var row := h % (PEOPLE.size() - OFFICERS)
	while role == Person.PLAYER and PEOPLE[row].where & (CITY | TOWN) == 0:
		row = (row + 1) % (PEOPLE.size() - OFFICERS)
	return row


## Somebody one meets there, with a number out of `rng`. In `but` of a hundred cases it is anybody.
static func someone(where: int, rng: RandomNumberGenerator, but := 8) -> int:
	var anybody := rng.randi_range(0, 99) < but
	if where == WORK and rng.randi_range(0, 99) < 45: # not everybody there works there
		where = CITY | TOWN
	for tries in 60:
		var look := rng.randi() & 0xFFFF
		if anybody or PEOPLE[who(Person.WALKER, look)].where & where != 0:
			return look
	return rng.randi() & 0xFFFF


## Who they are, without what they wear: a number that is never 0. Whatever comes over the wire
## in place of one is made into something that exists, see be().
func body() -> int:
	return 1 | sex << 1 | (face & 7) << 2 | tone << 5 | face >> 3 << 9


func be(n: int) -> void:
	own = true
	sex = n >> 1 & 1
	face = (n >> 2 & 7 | (n >> 9 & 1) << 3) % SKINS.size()
	tone = mini(n >> 5 & 15, TONES.size())


## What somebody has chosen to wear, on that body; 0 for the one they were given.
static func with_body(chosen: int, n: int) -> int:
	var o := Outfit.new()
	o.be(n)
	return chosen & (CLOTHES | BADGE) | (o.body() << BODY_AT if n != 0 else 0)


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
	return (body() << BODY_AT if own else 0) | 1 | (above & 7) << 1 | coat << 4 | (below & 1) << 9 | legs << 10 | shoes << 14 | (hat & 3) << 18 | above >> 3 << 45 | below >> 1 << 47 | hat >> 2 << 49 | hat_tint << 20 | hair << 25 | hair_tint << 29 | int(beard) << 33


func _choose(n: int) -> void:
	above = n >> 1 & 7 | (n >> 45 & 3) << 3
	coat = n >> 4 & 31
	below = n >> 9 & 1 | (n >> 47 & 3) << 1
	legs = n >> 10 & 15
	shoes = n >> 14 & 15
	hat = n >> 18 & 3 | (n >> 49 & 3) << 2
	hat_tint = n >> 20 & 31
	hair = n >> 25 & 15
	hair_tint = n >> 29 & 15
	beard = n >> 33 & 1 == 1
	# Whatever comes over the wire is made into something that exists.
	above = above if TOPS.any(func(t: Array) -> bool: return t[0] == above) else TEE
	below = below if PANTS.any(func(t: Array) -> bool: return t[0] == below) else TROUSERS
	hat = hat if HATS.any(func(t: Array) -> bool: return t[0] == hat) else NO_HAT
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
	if below == BARE or below == BOARD:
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
