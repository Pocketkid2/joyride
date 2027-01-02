extends SceneTree
## Makes client/models/people.bin out of people of the Microsoft Rocketbox library (MIT License).
## They are taken apart: what they wear above, what they wear below, shoes, necks, faces, hair
## and hats, all of which fit together again in client/body_kit.gd, whoever they came from, for
## all men there have the same bones, and so have all women, and all heads the same place in
## their pictures. The colours are taken out of the pictures, so that everybody can wear
## everything in any colour: what is left is how much lighter or darker a place is than the rest
## of the cloth, and what kind of thing it is.
##
##   tools/models.sh people FOLDER
##
## With DIR it leaves the pictures there to look at. With ONLY as well, which has names of haircuts,
## of people whose clothes or faces they are, or "hats", with commas between them, it makes those
## alone and takes the rest from what it has left there the last time.

const Shrink := preload("res://tools/models/shrink.gd")
const Avatar := preload("res://tools/models/avatar.gd")
const Head := preload("res://tools/models/head.gd")
const Paint := preload("res://tools/models/paint.gd")
const Neck := preload("res://tools/models/neck.gd")
const Hats := preload("res://tools/models/hats.gd")
const Shapes := preload("res://tools/models/shapes.gd")
const OUT := "res://client/models/people.bin"

# As in client/looks.gd: what something is made of.
enum { SKIN, COAT, LEGS, HAIR, OTHER, SHOE, HAT, EYE }
enum { TOP, BELOW, FOOT, GONE = -1 }
enum { NEAR, PLAIN }

const CLOTH := 768 ## pixels of a picture of clothes
const FACE := 512 ## and of one of a face, of which there is only what goes from head to head
const CUT := Head.SIZE ## and of a whole head with its hair
const WISP := 512 ## and of what stands off from that hair by itself
const GAIN := 2.0 ## the pictures say how light something is as half of that
const DYED := 0.66 ## how light hair is in the middle, compared to the color it is dyed in
const HAT_SIZE := CUT / 2 ## four hats are on one picture

## A radio on somebody's sleeve and the cord from there to the chest, which would hang in the air
## whenever the arm swings.
const ON_THE_ARM: Array[Rect2] = [Rect2(0.42, 0.87, 0.18, 0.07), Rect2(0.40, 0.970, 0.175, 0.03), Rect2(0.545, 0.953, 0.04, 0.014)]

## What everybody wears, by the names in BodyKit. `top` is what is taken from them above, `below`
## what they lend their legs from, `dye` the color of what is dyed if it is not plain which that is,
## `own` colors that something keeps, or what they are made into, `keep` where on the picture
## nothing is to be dyed, `lined` from how high up a collar has an inside, `soft` how much of the shading is left (very dark cloth has too much),
## and `even` how much of the shade that lies on large parts of it is taken away.
## `cloth` says where on the picture nothing is skin, however much it looks like it, `own_in` where
## alone something has those colors, `all_own` where all of it has, and `lift` where the shade of long hair is taken away.
## `collar`: from that height on it keeps all its corners, as it stands up.
## `no_neck`: below the hair there is none, so all of it near the head is taken from a bald one.
## `gray`: what is dyed is gray in the picture, so whatever has no color there is that, however dark.
const SLEEVES: Array[Rect2] = [Rect2(0.0, 0.0, 1.0, 0.825)] ## all but a man's hands
const HER_SLEEVES: Array[Rect2] = [Rect2(0.21, 0.0, 0.58, 0.27), Rect2(0.0, 0.27, 1.0, 0.73)] ## and a woman's
const HER_NECK: Array[Rect2] = [Rect2(0.21, 0.0, 0.58, 0.42), Rect2(0.0, 0.27, 0.42, 0.73), Rect2(0.58, 0.27, 0.42, 0.73), Rect2(0.42, 0.56, 0.16, 0.44)] ## with some of her chest
const MEN: Array[Dictionary] = [
	{from = "Male_Adult_16", top = "tee", soft = 0.8},
	{from = "Sports_Male_04", top = "vest", light = 0.45, even = 0.9},
	{from = "Male_Adult_08", top = "shirt", keep = [Rect2(0.42, 0.88, 0.2, 0.12)]},
	{from = "Male_Adult_20", top = "hoodie", soft = 0.75},
	{from = "Male_Adult_10", top = "jacket", cloth = SLEEVES, own = ["e4e2de", "566068"], keep = [Rect2(0.42, 0.87, 0.16, 0.13)]},
	{from = "Business_Male_02", top = "suit", below = "suit", shoes = true, soft = 0.7, own = ["98958e", "a8a39b", "cac6bf", "837c73"], keep = [Rect2(0.33, 0.875, 0.34, 0.125)]},
	{from = "Security_Male_01", top = "uniform", below = "uniform", shoes = true, soft = 0.7, patches = [Vector3(0.154, 0.526, 0.029), Vector3(0.858, 0.526, 0.029)], bar = Rect2(0.53, 0.448, 0.055, 0.024)},
	{from = "Business_Male_07", top = "office", below = "long", soft = 0.8, keep = [Rect2(0.36, 0.84, 0.30, 0.16)]},
	{from = "Male_Adult_01", top = "polo", no_neck = true, below = "short", shoes = true, soft = 0.8, own = ["4a3a30"], own_in = [Rect2(0.30, 0.0, 0.40, 1.0), Rect2(0.0, 0.40, 1.0, 0.25)], cloth = [Rect2(0.0, 0.0, 1.0, 0.24)]},
	{from = "Male_Adult_12", top = "denim", sneakers = true, soft = 0.8, cloth = SLEEVES, keep = [Rect2(0.28, 0.0, 0.42, 0.11)]},
	{from = "Military_Male_01", top = "army", below = "army", shoes = true},
	{from = "Sports_Male_01", top = "swim", below = "swim"},
	{from = "Delivery_Male_01", top = "plaid", below = "boots", shoes = true, dye = "b02426", soft = 0.9, cloth = SLEEVES, keep = [Rect2(0.40, 0.85, 0.20, 0.15)]},
	{from = "Male_Adult_05", top = "padded", dye = "c7a878", own = ["3a4a28", "2c3a1e", "5a4630"], soft = 0.85, cloth = SLEEVES, keep = [Rect2(0.0, 0.42, 0.305, 0.405), Rect2(0.695, 0.42, 0.305, 0.405), Rect2(0.455, 0.50, 0.09, 0.34)]},
	{from = "Male_Adult_02", top = "sweater", no_neck = true, own = ["50301f"], soft = 0.9, cloth = SLEEVES},
	{from = "Male_Adult_07", top = "blazer", dye = "55544f", own = ["8a5a4c", "6e4438"], soft = 0.75, cloth = SLEEVES},
	{from = "Male_Adult_11", top = "short_shirt", soft = 0.75},
	{from = "Wood_Male_01", top = "western", soft = 0.9, cloth = SLEEVES, keep = [Rect2(0.40, 0.72, 0.20, 0.08)]},
	{from = "Construction_Male_04", top = "overalls", below = "overalls", shoes = true, dye = "d6d4cc", own = [["1560b4", "3b5272"], ["0e4a94", "324762"], ["0d3a7c", "2b3e56"]], all_own = [Rect2(0.0, 0.0, 0.302, 0.43), Rect2(0.70, 0.0, 0.3, 0.43), Rect2(0.428, 0.592, 0.036, 0.052), Rect2(0.536, 0.592, 0.036, 0.052)], cloth = [Rect2(0.0, 0.0, 1.0, 0.606), Rect2(0.32, 0.6, 0.36, 0.28)], gray = true, soft = 0.9},
	{from = "Construction_Male_08", top = "hivis", without = ON_THE_ARM, dye = "174a8c", own = ["f0cd28", "c9a91e", "b9b4aa", "8f8a80", "3a3836"], gloves = true, soft = 0.9},
]
const WOMEN: Array[Dictionary] = [
	{from = "Female_Adult_17", top = "tee", own = ["b9b39c"], lined = 1.45},
	{from = "Sports_Female_02", top = "vest", even = 1.0},
	{from = "Female_Adult_15", top = "shirt", soft = 0.85, even = 0.6, cloth = HER_NECK, lift = [Rect2(0.38, 0.26, 0.26, 0.145)]},
	{from = "Female_Adult_15", top = "plaid", soft = 0.85, even = 0.6, cloth = HER_NECK, lift = [Rect2(0.38, 0.26, 0.26, 0.145)], plaid = true},
	{from = "Female_Adult_12", top = "hoodie", below = "short", shoes = true, soft = 0.5, own = ["c9c9c9"]},
	{from = "Female_Adult_04", top = "jacket", soft = 0.6, even = 0.8, keep = [Rect2(0.36, 0.755, 0.28, 0.07), Rect2(0.37, 0.0, 0.26, 0.075)]},
	{from = "Business_Female_01", top = "suit", below = "suit", shoes = true, soft = 0.7, dye = "232328", own = ["c3c4e4", "a9aacb", "dcdcf0"]},
	{from = "Pilot_Female_01", top = "uniform", below = "uniform", shoes = true, cloth = HER_SLEEVES, keep = [Rect2(0.29, 0.69, 0.12, 0.14), Rect2(0.605, 0.69, 0.095, 0.14)]},
	{from = "Female_Adult_08", below = "long", soft = 0.8},
	{from = "Military_Female_01", top = "army", below = "army", shoes = true},
	{from = "Sports_Female_01", top = "swim", below = "swim", without = [Rect2(0.42, 0.845, 0.16, 0.035)], cloth = [Rect2(0.30, 0.785, 0.40, 0.04), Rect2(0.34, 0.85, 0.32, 0.14)]},
	{from = "Female_Adult_01", top = "short_shirt", soft = 0.8, dye = "c4647a"},
	{from = "Female_Adult_07", top = "denim", below = "boots", shoes = true, soft = 0.75, dye = "4a2f26", own = ["b0284e", "8c1c3c"], cloth = HER_NECK},
	{from = "Female_Adult_13", top = "padded", soft = 0.75, dye = "5c5a54", own = ["2c2c2c"], own_in = [Rect2(0.30, 0.26, 0.055, 0.26), Rect2(0.645, 0.26, 0.055, 0.26), Rect2(0.33, 0.705, 0.35, 0.13), Rect2(0.34, 0.0, 0.32, 0.118), Rect2(0.455, 0.40, 0.09, 0.19)]},
	{from = "Female_Adult_14", top = "sweater", collar = 1.53, soft = 0.9, own = ["2e1a14"], cloth = HER_SLEEVES},
	{from = "Female_Adult_05", top = "blazer", soft = 0.9, dye = "e0a4a0", own = ["9db4c8", "b4c8d8"], own_in = [Rect2(0.43, 0.405, 0.13, 0.305), Rect2(0.28, 0.73, 0.44, 0.22)], cloth = HER_SLEEVES},
	{from = "Female_Adult_09", top = "office", soft = 0.85, dye = "6e6250", own = ["a8a8b4", "c4c4cc"], cloth = HER_NECK},
	{from = "Construction_Female_01", top = "hivis", without = ON_THE_ARM, dye = "174a8c", own = ["f0cd28", "c9a91e", "b9b4aa", "8f8a80", "3a3836"], gloves = true, soft = 0.9},
]
## On the beach. She has a swimsuit in one piece here, whatever it was before: where there is
## cloth is worked out from where a place is on the body, see _suit. Over that, and over his
## trunks, both can wear board shorts, which are pushed out from the legs they are on.
const SUIT_LIGHT := 1.0
const SHORTS_FROM := 0.575 ## metres above the ground that they end
const SHORTS_TO := 1.035
const PATTERNS := 4 ## so many there are on their picture, two by two
## What soldiers wear keeps its colours, and is made a little browner, for so is the land here.
## A flag, ranks and names are covered with the cloth beside them: where they are on the
## pictures, and from how far off that comes.
const LAND := Vector3(1.04, 0.95, 0.66)
const SEWN_ON := [Rect2(0.136, 0.520, 0.075, 0.112), Vector2(-0.078, 0.0), Rect2(0.790, 0.520, 0.080, 0.112), Vector2(0.084, 0.0), Rect2(0.545, 0.920, 0.050, 0.040), Vector2(-0.06, -0.02)]
const NAMED := [Rect2(0.600, 0.545, 0.072, 0.050), Vector2(-0.075, 0.018)]
## The same picture has what they carry on the left, above to the right the helmet, and below
## that the goggles on it, which are on that of his head.
const CARRIED := Rect2(0.0, 0.0, 0.5, 1.0)
const ON_HEAD := Rect2(0.5, 0.0, 0.5, 0.5)
const GOGGLES := Rect2(0.5, 0.5, 0.5, 0.5)
const GOGGLES_ON := Rect2(0.15, 0.52, 0.85, 0.48)

## Whose faces there are: one for each skin of Outfit, for men and for women. A beard comes on
## top of it.
const FACES: Array[Array] = [["Male_Adult_20", "Male_Adult_08", "Business_Male_06", "Business_Male_05", "Male_Adult_12", "Business_Male_02", "Male_Adult_11", "Male_Adult_07", "Male_Adult_02", "Male_Adult_03"],
	["Female_Adult_17", "Business_Female_04", "Female_Adult_11", "Female_Party_02", "Business_Female_01", "Sports_Female_02", "Female_Adult_13", "Female_Adult_14", "Female_Adult_01", "Female_Adult_03"]]
const BEARD := "Delivery_Male_01"
const BEARD_ON := Rect2(0.22, 0.28, 0.56, 0.30) ## where on the picture that is
## What there is of a face, and in a corner of that an eye.
const ON := Rect2(0.332, 0.130, 0.336, 0.390)
const EYE_ON := Rect2(0.2075, 0.878, 0.110, 0.110)
const EYE_AT := Rect2(0.004, 0.832, 0.164, 0.164)
## All heads of men are made to fit the first of these, and all of women the second. Their ears
## and necks are everybody's.
const LIKE: Array[String] = ["Business_Male_04", "Female_Adult_11"]
## Some more to tell from what skin is like, on the chest above all.
const MORE: Array[Array] = [["Sports_Male_04", "Male_Adult_10"], ["Female_Adult_15", "Female_Adult_04"]]
## Whose hair it is, by the numbers of Outfit, for men and women. `ear`: where on the picture
## one sees an ear, if it is not where most have it. `rim`: how far in from the rim of the face
## the roots go, if they are too thin to be seen. `bare` and `full`: where there is none or nothing
## else, if its color does not tell, and `wig`: theirs goes onto a bald head even if it would fit, for
## it hangs down over their neck. `pull`: how much nearer what hangs from it has to be to a man's
## head, and `hem`: it stands off over the nape.
const CUTS := {
	short = [{from = "Male_Adult_20", hem = true}, {from = "Female_Adult_13", bare = [Rect2(0.375, 0.20, 0.27, 0.45), Rect2(0.25, 0.44, 0.50, 0.25), Rect2(0.0, 0.452, 1.0, 0.25)], full = [Rect2(0.0, 0.0, 0.05, 0.42), Rect2(0.95, 0.0, 0.05, 0.42)]}],
	shaved = [{from = "Business_Male_05"}, {from = "Business_Male_05"}],
	long = [{from = "Female_Adult_08", ear = Rect2()}, {from = "Female_Adult_08", ear = Rect2()}],
	tail = [{from = "Business_Female_04", pull = Vector3(0, 0, -0.014)}, {from = "Business_Female_04"}],
	bun = [{from = "Female_Adult_17", pull = Vector3(0, 0, -0.008)}, {from = "Female_Adult_17"}],
	curls = [{from = "Male_Adult_02", wig = true}, {from = "Female_Party_01", rim = 22}],
	afro = [{from = "Male_Adult_04"}, {from = "Female_Party_02"}],
	mohawk = [{from = "Male_Adult_08"}, {from = "Male_Adult_08"}],
	bob = [{from = "Male_Adult_01", wig = true, least = 0.035, ear = Rect2(0.242, 0.392, 0.030, 0.040)}, {from = "Female_Adult_05", ear = Rect2()}],
	bald = [{from = "Business_Male_04", bald = true}, {from = "Female_Adult_11"}],
}
const GRID := Head.GRID
const NORMALS := GRID * GRID / 2 ## the numbers of the corners go up to here, and what they look at comes after them
const EYES := NORMALS - 2 ## and these are the left and the right eye

var folder := ""
var only := PackedStringArray() ## what is made, if it is not everything
var dir := ""
var out := {cloth = [], faces = [], cuts = [], wisps = [], morph = [], bald = [0, 1], tops = [{}, {}], below = [{}, {}], shoes = [{}, {}], heads = [{}, {}], eyes = [null, null], hats = {}, aprons = [{}, {}], skulls = [], hat_moves = [[], []]}
var heads := {} ## a Head by name
var hats: Hats
var shapes: Shapes
var slots := {} ## which picture is at which place among those of its kind, by name
var busy := Mutex.new() ## several pieces are made at once, and only one of them writes
var strong := {} ## to which power the light on it is taken
var usually := {} ## and what it is like in the middle
var tone := PackedVector3Array() ## how light skin is from place to place in the middle of all heads
var common: Array[PackedVector3Array] = [] ## the skin of all men and of all women
var base: Array[PackedVector3Array] = [] ## where each corner of a bald head of theirs is
var base_looks: Array[PackedVector3Array] = []
var ends := [[], []] ## the corners in which all necks and heads end, for men and women, near by and further off
var above: Array[PackedFloat32Array] = [] ## for each place on the picture of a head, how far above that line it is


## A piece of somebody, with all that person.gdshader wants to know of each corner.
class Part:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()
	var limb := PackedInt32Array()
	var goes := PackedColorArray()
	var stuff := PackedInt32Array()
	var layer := PackedInt32Array()
	var id := PackedInt32Array() ## which corner of the head all have it goes with
	var moves := PackedFloat32Array() ## and how much, if that one has another face

	func add(s: Avatar.Layer, i: int, what: int, on: int) -> void:
		v.append(s.v[i])
		n.append(s.n[i])
		uv.append(s.uv[i])
		limb.append(s.limb[i])
		goes.append(s.goes[i])
		stuff.append(what)
		layer.append(on)
		id.append(0)
		moves.append(0.0)

	## Those triangles of it for which `is_in` says yes: it is given their first corner.
	static func of(s: Avatar.Layer, what: int, on: int, is_in: Callable) -> Part:
		var p := Part.new()
		var to := {}
		for t in range(0, s.idx.size(), 3):
			if not is_in.call(t):
				continue
			for k in 3:
				var i := s.idx[t + k]
				if not to.has(i):
					to[i] = p.v.size()
					p.add(s, i, what, on)
				p.idx.append(to[i])
		return p

	## A corner that lies between two of another piece.
	func between(o: Part, a: int, b: int, t: float) -> void:
		v.append(o.v[a].lerp(o.v[b], t))
		n.append(o.n[a].lerp(o.n[b], t).normalized())
		uv.append(o.uv[a].lerp(o.uv[b], t))
		goes.append(o.goes[a].lerp(o.goes[b], t))
		moves.append(lerpf(o.moves[a], o.moves[b], t))
		var near := a if t < 0.5 else b
		limb.append(o.limb[near])
		stuff.append(o.stuff[near])
		layer.append(o.layer[near])
		id.append(o.id[near])

	func join(o: Part) -> void:
		var from := v.size()
		v.append_array(o.v)
		n.append_array(o.n)
		uv.append_array(o.uv)
		limb.append_array(o.limb)
		goes.append_array(o.goes)
		stuff.append_array(o.stuff)
		layer.append_array(o.layer)
		id.append_array(o.id)
		moves.append_array(o.moves)
		for i in o.idx:
			idx.append(i + from)

	## Only what those triangles need.
	func with(those: PackedInt32Array) -> Part:
		var p := Part.new()
		var to := {}
		for i in those:
			if not to.has(i):
				to[i] = p.v.size()
				p.v.append(v[i])
				p.n.append(n[i])
				p.uv.append(uv[i])
				p.limb.append(limb[i])
				p.goes.append(goes[i])
				p.stuff.append(stuff[i])
				p.layer.append(layer[i])
				p.id.append(id[i])
				p.moves.append(moves[i])
			p.idx.append(to[i])
		return p

	## With about so many triangles, and nothing gone where `stays` says so. An edge for which
	## `along` says so stays where it is, with fewer corners on it.
	func simpler(most: int, small := 0.0, stays := Callable(), along := Callable()) -> Part:
		if idx.size() / 3 <= most:
			return self
		var on := uv.duplicate()
		for i in on.size(): # no corner takes the place of one on another picture
			on[i] += Vector2(4, 0) * layer[i]
		var s := Shrink.new(v, n, on, idx)
		if stays.is_valid():
			s.hold(stays)
		if along.is_valid():
			s.keep_edge(along)
		var e := 0.0003
		while s.count > most and e < 0.05:
			s.run(e, most)
			e *= 1.3
		return with(s.done(small))

	## With more corners on small pieces that lie on something else, a tie above all: whoever is heavy
	## has a round belly, and that would come out through anything straight.
	func finer(longest: float) -> Part:
		var at := {} # which corners are at the same place
		var of := PackedInt32Array()
		for i in v.size():
			var key := Vector3i((v[i] * 20000.0).round())
			if not at.has(key):
				at[key] = i
			of.append(at[key])
		for k in idx.size() * 2: # all that hangs together gets the number of its first corner
			var more := false
			for t in range(0, idx.size(), 3):
				var least := mini(of[idx[t]], mini(of[idx[t + 1]], of[idx[t + 2]]))
				for c in 3:
					if of[idx[t + c]] != least:
						of[idx[t + c]] = least
						more = true
			for i in v.size():
				of[i] = mini(of[i], of[at[Vector3i((v[i] * 20000.0).round())]])
				of[at[Vector3i((v[i] * 20000.0).round())]] = of[i]
			if not more:
				break
		var large := {}
		for t in range(0, idx.size(), 3):
			var piece := of[idx[t]]
			large[piece] = large.get(piece, 0.0) + (v[idx[t + 1]] - v[idx[t]]).cross(v[idx[t + 2]] - v[idx[t]]).length() * 0.5
		var p := with(idx)
		var todo := PackedInt32Array()
		p.idx = PackedInt32Array()
		var to := {}
		var next := 0
		for i in idx: # (numbers as with() gives them)
			if not to.has(i):
				to[i] = next
				next += 1
		for t in range(0, idx.size(), 3):
			var small: bool = large[of[idx[t]]] < 0.07 and limb[idx[t]] == Avatar.TORSO and v[idx[t]].y > 0.9 and v[idx[t]].y < 1.5
			for c in 3:
				(todo if small else p.idx).append(to[idx[t + c]])
		while not todo.is_empty():
			var again := PackedInt32Array()
			var half := {} # the middle of an edge
			for t in range(0, todo.size(), 3):
				var m := [-1, -1, -1]
				var many := 0
				for c in 3:
					var a := todo[t + c]
					var b := todo[t + (c + 1) % 3]
					if p.v[a].distance_to(p.v[b]) > longest:
						var key := Vector2i(mini(a, b), maxi(a, b))
						if not half.has(key):
							half[key] = p.v.size()
							p.between(p, key.x, key.y, 0.5)
						m[c] = half[key]
						many += 1
				if many == 0:
					for c in 3:
						p.idx.append(todo[t + c])
					continue
				var s := 0 # from where there is an edge to cut, and none before it if there is one
				while m[s] < 0 or many < 3 and m[(s + 2) % 3] >= 0:
					s += 1
				var a := todo[t + s]
				var b := todo[t + (s + 1) % 3]
				var c := todo[t + (s + 2) % 3]
				var ab: int = m[s]
				var bc: int = m[(s + 1) % 3]
				if many == 1:
					again.append_array([a, ab, c, ab, b, c])
				elif many == 2:
					again.append_array([ab, b, bc, a, ab, bc, a, bc, c])
				else:
					var ca: int = m[(s + 2) % 3]
					again.append_array([a, ab, ca, ab, b, bc, ca, bc, c, ab, bc, ca])
			todo = again
		return p

	func arrays() -> Dictionary:
		var at := PackedFloat32Array()
		var a := PackedVector2Array()
		var b := PackedVector2Array()
		var c := PackedColorArray()
		for i in v.size():
			var g := goes[i]
			var arm := limb[i] == Avatar.ARM_L or limb[i] == Avatar.ARM_R
			a.append(Vector2(limb[i], snappedf(g.g, 1.0 / 256.0)))
			b.append(Vector2(stuff[i], snappedf(g.a if arm else g.b, 1.0 / 256.0)))
			if limb[i] == Avatar.HEAD and stuff[i] in [SKIN, HAIR, EYE]:
				c.append(Color((id[i] & 255) / 255.0, (id[i] >> 8) / 255.0, snappedf(moves[i], 1.0 / 255.0), 1))
			elif stuff[i] == OTHER: # this is painted, and only the last number is free
				c.append(Color(1, 1, 1, snappedf(g.r, 1.0 / 255.0)))
			else:
				c.append(Color(snappedf(g.r if limb[i] > 1 else 0.0, 1.0 / 255.0), snappedf(g.b, 1.0 / 255.0), 0, 1))
			at.append_array(PackedFloat32Array([snappedf(uv[i].x, 1.0 / 4096.0), snappedf(uv[i].y, 1.0 / 4096.0), layer[i]]))
		var vs := v.duplicate()
		var ns := n.duplicate()
		for i in vs.size():
			vs[i] = vs[i].snappedf(1.0 / 4096.0)
			ns[i] = ns[i].snappedf(1.0 / 128.0)
		return {v = vs, n = ns, limb = a, stuff = b, goes = c, at = at, idx = idx}


func _init() -> void:
	folder = OS.get_environment("FOLDER")
	dir = OS.get_environment("DIR")
	_go()
	quit()


func _go() -> void:
	only = OS.get_environment("ONLY").split(",", false)
	var left := dir.path_join("common.bin")
	if only.is_empty():
		_read_all()
		_plan()
		print("Read after %.0f s" % (Time.get_ticks_msec() / 1000.0))
		_bases()
		if dir != "":
			FileAccess.open(left, FileAccess.WRITE).store_var([slots, tone, base, base_looks, common, out.cuts[0], out.cuts[1]], true)
	else:
		var was: Array = FileAccess.open(left, FileAccess.READ).get_var(true)
		slots = was[0]
		tone = was[1]
		base.assign(was[2])
		base_looks.assign(was[3])
		common.assign(was[4])
		for kind: String in slots:
			out[kind].resize(slots[kind].size())
		out.morph.resize(slots.faces.size() - 1)
		_read_all()
		for sex in 2:
			_line(sex)
	print("What they have in common after %.0f s" % (Time.get_ticks_msec() / 1000.0))
	hats = Hats.new(self)
	out.skulls = hats.skulls
	shapes = Shapes.new(folder.path_join("makehuman"), [(_head(LIKE[0]).eye(-1.0) + _head(LIKE[0]).eye(1.0)) * 0.5, (_head(LIKE[1]).eye(-1.0) + _head(LIKE[1]).eye(1.0)) * 0.5] as Array[Vector3])
	for sex in 2:
		shapes.know_the_line(sex, _whole_skull(sex), ends[sex])
		out.hat_moves[sex] = shapes.of_a_hat(sex, _skull(sex))
	print("How MakeHuman moves after %.0f s" % (Time.get_ticks_msec() / 1000.0))
	var all: Array[Callable] = []
	if _wanted("beard"):
		all.append(_beard)
	if _wanted("hats"):
		all.append(hats.make)
	for sex in 2:
		_eyes(sex)
		for about: Dictionary in [MEN, WOMEN][sex]:
			if _wanted(about.from):
				all.append(_body.bind(sex, about))
		for whose: String in FACES[sex]:
			if _wanted(whose):
				all.append(_face.bind(sex, whose))
	for cut: String in CUTS: # (both at once may be of the same person)
		if _wanted(cut):
			all.append(func() -> void:
					_cut(0, cut)
					_cut(1, cut))
	_side_by_side(all)
	print("The pieces after %.0f s" % (Time.get_ticks_msec() / 1000.0))
	for sex in 2:
		if only.is_empty():
			out.aprons[sex] = _apron(sex)
	_save()
	print("All of it after %.0f s" % (Time.get_ticks_msec() / 1000.0))


func _wanted(called: String) -> bool:
	return only.is_empty() or called in only


## A piece as the game has it, with how it goes along if somebody is heavier or has another face.
## `stiff`: as a whole, like an eye.
func _kept(p: Part, sex: int, stiff := false) -> Dictionary:
	var o := p.arrays()
	o.moves = shapes.of(sex, p, stiff)
	return o


## Does all of that, as many at once as there are processors, but for two.
func _side_by_side(all: Array[Callable]) -> void:
	var group := WorkerThreadPool.add_group_task(func(i: int) -> void: all[i].call(), all.size(), maxi(OS.get_processor_count() - 2, 1))
	WorkerThreadPool.wait_for_group_task_completion(group)


## Everybody who is needed for anything.
func _read_all() -> void:
	var who := {}
	for sex in 2:
		for about: Dictionary in [MEN, WOMEN][sex]:
			who[about.from] = {}
		for whose: String in [LIKE[sex], BEARD] + FACES[sex] + MORE[sex]:
			who[whose] = {}
	for about: Array in Hats.FROM:
		who[about[1]] = {}
	for cut: String in CUTS:
		for row: Dictionary in CUTS[cut]:
			who[row.from] = row
	if not only.is_empty():
		for whose: String in who.keys():
			var needed := whose in LIKE or whose in only or "beard" in only and whose == BEARD
			for about: Array in Hats.FROM:
				needed = needed or "hats" in only and about[1] == whose
			for cut: String in CUTS:
				needed = needed or cut in only and (CUTS[cut][0].from == whose or CUTS[cut][1].from == whose)
			if not needed:
				who.erase(whose)
	var names := who.keys()
	var those: Array[Avatar] = []
	for whose: String in names:
		those.append(Avatar.new(folder, whose))
	Paint.light(0, 0, 0)
	var made := []
	made.resize(names.size())
	var all: Array[Callable] = []
	for i in names.size():
		all.append(func() -> void: made[i] = Head.new(those[i], who[names[i]]))
	_side_by_side(all)
	for i in names.size():
		heads[names[i]] = made[i]
		print("%-20s skin %s, hair %s" % [names[i], _hex(made[i].skin), _hex(made[i].hair)])


## What the picture of somebody's clothes is called.
static func _sheet_of(about: Dictionary) -> String:
	return about.from + ("_plaid" if about.has("plaid") else "")


## Where each picture goes, so that it does not matter which is done first.
func _plan() -> void:
	for kind: String in ["cloth", "faces", "cuts", "wisps"]:
		slots[kind] = []
	for sex in 2:
		slots.cuts.append("bald%d" % sex)
		for about: Dictionary in [MEN, WOMEN][sex]:
			slots.cloth.append(_sheet_of(about))
			if about.get("top", "") == "army":
				slots.cloth.append(about.from + "_gear")
		slots.faces.append_array(FACES[sex])
	slots.cloth.append("patterns")
	slots.faces.append("beard")
	for cut: String in CUTS:
		for sex in 2:
			var from: String = CUTS[cut][sex].from
			if cut != "bald":
				slots.cuts.append("%s%d" % [cut, sex])
				if _head(from).a.skins.has("opacity") and not from in slots.wisps:
					slots.wisps.append(from)
	for k in 3:
		slots.cuts.append("hats%d" % k)
	for kind: String in slots:
		out[kind].resize(slots[kind].size())
	out.morph.resize(slots.faces.size() - 1)


## Keeps a picture where it belongs.
func _keep_it(kind: String, called: String, img: Image) -> void:
	var at: int = slots[kind].find(called)
	if dir != "":
		img.save_png("%s/%s_%02d_%s.png" % [dir, kind, at, called])
	busy.lock()
	out[kind][at] = img
	busy.unlock()


func _keep_part(of: Dictionary, called: String, what: Variant) -> void:
	busy.lock()
	of[called] = what
	busy.unlock()


# ------------------------------------------------------------ clothes

func _body(sex: int, about: Dictionary) -> void:
	var began := Time.get_ticks_msec()
	var a := _head(about.from).a
	var s: Avatar.Layer = a.skins.body
	var is_ := PackedInt32Array()
	var barefoot: bool = about.get("top", "") == "swim"
	for q in s.islands:
		is_.append(_what(s, q))
		if barefoot and is_[-1] == FOOT:
			is_[-1] = BELOW
		for r: Rect2 in about.get("without", []):
			if r.encloses(q.on):
				is_[-1] = GONE
	var layer: int = slots.cloth.find(_sheet_of(about))
	var army: bool = about.get("top", "") == "army"
	var img := _as_it_is([[a.pictures.body, Rect2(0, 0, 1, 1), Rect2(0, 0, 1, 1), SEWN_ON]]) if army else _undyed(a, s, is_, about, _seam(s, is_, a, sex) if about.has("top") else [])
	_keep_it("cloth", _sheet_of(about), img)
	var those := func(what: int, stuff: int) -> Part:
		return Part.of(s, stuff, layer, func(t: int) -> bool: return is_[s.island[s.idx[t]]] == what)
	var said := ""
	if about.has("top"):
		var top: Part = those.call(TOP, COAT)
		if army:
			top.join(_carried(a, sex))
		# The neck comes with the clothes, so that it fits into the collar.
		var h := _head(about.from)
		var head := h.s
		var high := PackedFloat32Array() # how far up each piece of it goes
		high.resize(head.islands.size())
		for i in head.v.size():
			high[head.island[i]] = maxf(high[head.island[i]], head.v[i].y)
		var neck := Part.of(head, SKIN, out.bald[sex], func(t: int) -> bool:
				var bare: bool = about.top in ["swim", "vest"]
				if bare and high[head.island[head.idx[t]]] < 1.56: # (some of the shoulders)
					return true
				for k in 3: # (some hair hangs beside it)
					var q := head.v[head.idx[t + k]]
					if bare and Head.read(h.near_hair, head.uv[head.idx[t + k]]) < 0.1:
						continue
					if q.y > 1.50 and Vector2(q.x, q.z - 0.01).length() > 0.100 and (absf(q.x) > 0.045 or q.z > 0.0): # (but not below the chin)
						return false
				var low := minf(Neck.over(sex, head.v[head.idx[t]]), minf(Neck.over(sex, head.v[head.idx[t + 1]]), Neck.over(sex, head.v[head.idx[t + 2]])))
				return head.island[head.idx[t]] == h.main and low < 0.03)
		var was_at := neck.v.duplicate()
		var neck_at := was_at
		var rim := {}
		for e in _rim(neck.v, neck.idx):
			for i: int in [e.x, e.y]:
				if Neck.over(sex, neck.v[i]) < 0.02:
					rim[i] = true
		var gone := PackedVector3Array()
		for i in neck.v.size(): # and ends where every head begins
			var way := smoothstep(-0.055, -0.006, Neck.over(sex, neck.v[i]))
			var to := _on_base(h, sex, neck.uv[i])
			gone.append((to[0] - neck.v[i]) * way)
			# Where there was hair all of it goes there, but not where it goes on below the cloth.
			var hairy := smoothstep(0.1, 0.5, Head.read(h.near_hair, neck.uv[i]))
			if hairy > 0.0:
				var least := 9.0
				for j in rim:
					least = minf(least, neck_at[j].distance_to(neck_at[i]))
				way = maxf(way, hairy * smoothstep(0.0, 0.03, least))
			neck.v[i] += ((to[0] - neck.v[i]) * way).limit_length(0.022)
			neck.n[i] = neck.n[i].lerp(to[1], way).normalized()
		_sew(was_at, neck.v, neck.n)
		var as_cloth := neck.n.duplicate()
		_sew(was_at, gone, as_cloth)
		_with_neck(top, was_at, gone)
		if about.get("no_neck", false):
			var still := PackedInt32Array()
			for t in range(0, neck.idx.size(), 3):
				if maxf(Neck.over(sex, neck.v[neck.idx[t]]), maxf(Neck.over(sex, neck.v[neck.idx[t + 1]]), Neck.over(sex, neck.v[neck.idx[t + 2]]))) < -0.012:
					still.append_array(neck.idx.slice(t, t + 3))
			neck.idx = still
		_fill_neck(neck, sex)
		if not barefoot and not (about.top == "vest" and sex == 1): # (whose neck goes on below without any cloth in between)
			_off_neck(top, neck)
			_even_collar(top)
			_line_collar(top, neck, about.get("lined", 1.40))
		top.join(Neck.cut(neck, sex, false))
		# The collar does not come away from the neck.
		var collar := {}
		for i in was_at.size():
			collar[Vector3i(((was_at[i] + gone[i]) * 50.0).round())] = true
		var high_collar: float = about.get("collar", 9.0)
		var near := top.simpler(3900 if army else 2300, 0.0, func(p: Vector3) -> bool:
				return (p.y > 1.38 and collar.has(Vector3i((p * 50.0).round())) or p.y > high_collar) and not Neck.on_edge(sex, p, false), func(p: Vector3) -> bool: return Neck.on_edge(sex, p, false)).finer(0.05)
		Neck.sew(near, sex, false, ends[sex][0], SKIN, out.bald[sex])
		var plain := top.simpler(760 if army else 480, 0.05, Callable(), func(p: Vector3) -> bool: return Neck.on_edge(sex, p, false)).finer(0.10)
		Neck.sew(plain, sex, false, ends[sex][1], SKIN, out.bald[sex])
		_keep_part(out.tops[sex], about.top, {near = _kept(near, sex), plain = _kept(plain, sex), round = _round_it(top)})
		said += " top %d of %d, %d" % [near.idx.size() / 3, top.idx.size() / 3, plain.idx.size() / 3]
	if about.has("below"):
		var below: Part = those.call(BELOW, LEGS)
		var near := below.simpler(800)
		var plain := below.simpler(220, 0.05)
		if not barefoot and not (about.get("top", "") == about.below):
			_higher(near)
			_higher(plain)
		_keep_part(out.below[sex], about.below, {near = _kept(near, sex), plain = _kept(plain, sex)})
		if barefoot:
			if sex == 0:
				_keep_it("cloth", "patterns", _patterns())
			for k in PATTERNS:
				var shorts := _board_shorts(near, k)
				var plainer := _board_shorts(plain, k)
				shorts.join(near)
				plainer.join(plain)
				_keep_part(out.below[sex], "board%d" % k, {near = _kept(shorts, sex), plain = _kept(plainer, sex)})
		said += " below %d of %d, %d" % [near.idx.size() / 3, below.idx.size() / 3, plain.idx.size() / 3]
	if about.get("shoes", false) or about.get("sneakers", false):
		var foot: Part = those.call(FOOT, SHOE)
		var near := foot.simpler(300)
		var plain := foot.simpler(70)
		_keep_part(out.shoes[sex], "sneakers" if about.get("sneakers", false) else about.below, {near = _kept(near, sex), plain = _kept(plain, sex)})
		said += " shoes %d of %d, %d" % [near.idx.size() / 3, foot.idx.size() / 3, plain.idx.size() / 3]
	print("%-20s%s  %.0f s" % [about.from, said, (Time.get_ticks_msec() - began) / 1000.0])


## What soldiers have on over that: pouches, a bag, a knife in its sheath. He also brings the
## helmet, with all that is on it.
func _carried(a: Avatar, sex: int) -> Part:
	var layer: int = slots.cloth.find(a.called + "_gear")
	var s: Avatar.Layer = a.skins.equipment
	var rows := [[a.pictures.equipment, Rect2(0, 0, 1, 1), CARRIED, []]]
	if sex == 0:
		rows.append_array([[a.pictures.helmet, Rect2(0, 0, 1, 1), ON_HEAD, NAMED], [a.pictures.head, GOGGLES_ON, GOGGLES, []]])
	_keep_it("cloth", a.called + "_gear", _as_it_is(rows))
	var on_body := Part.of(s, COAT, layer, func(t: int) -> bool: return s.limb[s.idx[t]] != Avatar.HEAD)
	_onto(on_body, Rect2(0, 0, 1, 1), CARRIED)
	if sex == 0:
		var shell: Avatar.Layer = a.skins.helmet
		var h := Part.of(shell, COAT, layer, func(t: int) -> bool: return shell.island[shell.idx[t]] == 0)
		var rest := Part.of(shell, COAT, layer, func(t: int) -> bool: return shell.island[shell.idx[t]] != 0)
		_onto(h, Rect2(0, 0, 1, 1), ON_HEAD)
		_onto(rest, Rect2(0, 0, 1, 1), ON_HEAD)
		# (without the microphone, for the wire it is on is too thin to be seen)
		var ears := Part.of(s, COAT, layer, func(t: int) -> bool: return s.limb[s.idx[t]] == Avatar.HEAD and (s.islands[s.island[s.idx[t]]].box as AABB).position.z > -0.09)
		_onto(ears, Rect2(0, 0, 1, 1), CARRIED)
		rest.join(ears)
		var head := _head(a.called)
		var glasses := Part.of(head.s, COAT, layer, func(t: int) -> bool:
				var q: Dictionary = head.s.islands[head.s.island[head.s.idx[t]]]
				return q.number != head.main and not head.is_inside(q) and q.box.position.y > 1.70)
		_onto(glasses, GOGGLES_ON, GOGGLES)
		for p: Part in [h, rest, glasses]:
			for i in p.v.size():
				p.limb[i] = Avatar.HEAD
				p.goes[i] = Color(0, 1, 0, 0)
		# From further off one sees the helmet itself and the goggles.
		var near := h.simpler(260)
		near.join(rest.simpler(620))
		near.join(glasses.simpler(220))
		var plain := h.simpler(110)
		plain.join(glasses.simpler(60))
		hats._keep("helmet", near, plain, hats._room(h))
		print("%-8s %-20s %d of %d, %d" % ["helmet", a.called, near.idx.size() / 3, h.idx.size() / 3, plain.idx.size() / 3])
	return on_body


## Where a piece is on a picture that has been put onto a part of another.
static func _onto(p: Part, was: Rect2, now: Rect2) -> void:
	for i in p.uv.size():
		p.uv[i] = now.position + ((p.uv[i] - was.position) / was.size).clamp(Vector2.ONE * 0.003, Vector2.ONE * 0.997) * now.size


## Pictures with the colours they have, side by side on one: for each where it lies, which part
## of it is wanted, where that goes, and what on it is covered.
func _as_it_is(rows: Array) -> Image:
	var bytes := PackedByteArray()
	bytes.resize(CLOTH * CLOTH * 4)
	for row: Array in rows:
		var on := Rect2i((row[2] as Rect2).position * CLOTH, (row[2] as Rect2).size * CLOTH)
		var img := Image.load_from_file(row[0])
		img.convert(Image.FORMAT_RGB8)
		var size := Vector2(img.get_size())
		img = img.get_region(Rect2i((row[1] as Rect2).position * size, (row[1] as Rect2).size * size))
		img.resize(on.size.x, on.size.y, Image.INTERPOLATE_LANCZOS)
		for k in range(0, row[3].size(), 2):
			var r: Rect2 = row[3][k]
			var those := Rect2i(r.position * Vector2(on.size), r.size * Vector2(on.size))
			img.blit_rect(img.duplicate(), Rect2i(those.position + Vector2i(row[3][k + 1] * Vector2(on.size)), those.size), those.position)
		for y in on.size.y:
			for x in on.size.x:
				var c := img.get_pixel(x, y).srgb_to_linear()
				_keep(bytes, (on.position.y + y) * CLOTH + on.position.x + x, Vector3(c.r, c.g, c.b) * LAND)
	return Image.create_from_data(CLOTH, CLOTH, false, Image.FORMAT_RGBA8, bytes)


## The edges where a surface ends, each as the triangle there has it.
static func _rim(v: PackedVector3Array, idx: PackedInt32Array, is_in := Callable()) -> Array[Vector2i]:
	var those := {}
	var often := {}
	for t in range(0, idx.size(), 3):
		if is_in.is_valid() and not is_in.call(t):
			continue
		for k in 3:
			var a := Vector3i((v[idx[t + k]] * 20000.0).round())
			var b := Vector3i((v[idx[t + (k + 1) % 3]] * 20000.0).round())
			var key := [a, b] if a < b else [b, a]
			often[key] = often.get(key, 0) + 1
			those[key] = Vector2i(idx[t + k], idx[t + (k + 1) % 3])
	var o: Array[Vector2i] = []
	for key: Array in often:
		if often[key] == 1:
			o.append(those[key])
	return o


## The women's heads have a hole on top, where there is a bun on it. It is closed.
func _close(p: Part) -> void:
	var those: Array[Vector2i] = []
	var mid := Vector3.ZERO
	var looks := Vector3.ZERO
	for e in _rim(p.v, p.idx):
		if minf(p.v[e.x].y, p.v[e.y].y) > 1.70:
			those.append(e)
			mid += p.v[e.x]
			looks += p.n[e.x]
	mid /= maxi(those.size(), 1)
	for e in those:
		var from := p.v.size()
		for i: int in [e.y, e.x, e.x]:
			p.v.append(p.v[i])
			p.n.append(p.n[i])
			p.uv.append(p.uv[i])
			p.limb.append(p.limb[i])
			p.goes.append(p.goes[i])
			p.stuff.append(p.stuff[i])
			p.layer.append(p.layer[i])
			p.id.append(p.id[i])
			p.moves.append(p.moves[i])
			p.idx.append(p.v.size() - 1)
		p.v[from + 2] = mid + looks.normalized() * 0.004
		p.n[from + 2] = looks.normalized()
		p.uv[from + 2] = (p.uv[e.x] + p.uv[e.y]) * 0.5


## Many places on a surface: the corners of each triangle, the middle of its edges and its own.
static func _places_on(v: PackedVector3Array, idx: PackedInt32Array, which := Callable()) -> PackedVector3Array:
	var o := PackedVector3Array()
	for t in range(0, idx.size(), 3):
		var a := v[idx[t]]
		var b := v[idx[t + 1]]
		var c := v[idx[t + 2]]
		if not which.is_valid() or which.call((a + b + c) / 3.0):
			o.append_array([a, b, c, (a + b) * 0.5, (b + c) * 0.5, (c + a) * 0.5, (a + b + c) / 3.0])
	return o


## Below hair that hangs far down some have no neck. What is missing of the last bit up to where
## the head begins is taken from a bald one.
func _fill_neck(p: Part, sex: int) -> void:
	var faces := PackedVector3Array()
	for i in p.idx: # (100 times as large: it does not find very small ones)
		faces.append(p.v[i] * 100.0)
	var skin := TriangleMesh.new()
	skin.create_from_faces(faces)
	var on_it := func(at: Vector3, out_: Vector3) -> Vector3: # where it is there, or far away
		var far := lerpf(0.006, 0.03, smoothstep(0.0, -0.05, Neck.over(sex, at))) # (the nearer to the head the more they are alike)
		for side: float in [-1.0, 1.0]: # (from inside first, for hair may hang before it)
			var hit := skin.intersect_segment((at + out_ * far * side) * 100.0, (at - out_ * far * side) * 100.0)
			if not hit.is_empty():
				return hit.position * 0.01
		return Vector3.INF
	var bare := _whole_skull(sex)
	var fills := PackedInt32Array()
	for t in range(0, bare.idx.size(), 3):
		var three := bare.idx.slice(t, t + 3)
		var missing := false
		for k in 15: # many places on it
			var w := Vector3([0, 1, 2, 3, 4, 0, 1, 2, 3, 0, 1, 2, 0, 1, 0][k], [0, 0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 3, 3, 4][k], 0) / 4.0
			w.z = 1.0 - w.x - w.y
			var at := bare.v[three[0]] * w.x + bare.v[three[1]] * w.y + bare.v[three[2]] * w.z
			var out_ := (bare.n[three[0]] * w.x + bare.n[three[1]] * w.y + bare.n[three[2]] * w.z).normalized()
			if Neck.over(sex, at) < 0.0 and Neck.over(sex, at) > -0.02 and on_it.call(at, out_) == Vector3.INF:
				missing = true
				break
		if missing:
			fills.append_array(three)
	if fills.is_empty():
		return
	bare = bare.with(fills)
	for i in bare.v.size():
		bare.stuff[i] = SKIN
		bare.id[i] = 0
		bare.moves[i] = 0.0
		var hit: Vector3 = on_it.call(bare.v[i], bare.n[i])
		if hit != Vector3.INF: # it goes on a little below what there is
			bare.v[i] = hit - bare.n[i] * 0.0012
	p.join(bare)
	print("- %d triangles of a neck filled in" % (fills.size() / 3))


static func _is_near(those: PackedVector3Array, p: Vector3, far: float) -> bool:
	for q in those:
		if q.distance_squared_to(p) < far * far:
			return true
	return false


## A neck that has been moved takes with it what lies round it.
func _with_neck(p: Part, was_at: PackedVector3Array, gone: PackedVector3Array) -> void:
	for i in p.v.size():
		if p.v[i].y < 1.38 or Vector2(p.v[i].x, p.v[i].z).length() > 0.2:
			continue
		var sum := Vector3.ZERO
		var all := 0.0
		var least := 9.0
		for j in was_at.size():
			var d := p.v[i].distance_squared_to(was_at[j])
			if d < 1e-9: # the same place
				sum = gone[j]
				all = 1.0
				least = 0.0
				break
			var w := 1.0 / pow(d + 0.00001, 2.0)
			sum += gone[j] * w
			all += w
			least = minf(least, d)
		p.v[i] += sum / all * smoothstep(0.08, 0.02, sqrt(least))


## A collar lies round the neck, and not in it.
func _off_neck(p: Part, neck: Part) -> void:
	var was := p.v.duplicate()
	var goes := PackedVector3Array()
	goes.resize(p.v.size())
	for i in p.v.size():
		if p.v[i].y < 1.485 or p.stuff[i] != COAT or Vector2(p.v[i].x, p.v[i].z).length() > 0.13:
			continue
		var best := 0
		for j in neck.v.size():
			if neck.v[j].distance_squared_to(p.v[i]) < neck.v[best].distance_squared_to(p.v[i]):
				best = j
		var off := p.v[i] - neck.v[best]
		var deep := off.dot(neck.n[best])
		var least := 0.0060 if p.n[i].dot(neck.n[best]) > 0.0 else 0.0030
		if off.length() < 0.035 and deep < least:
			goes[i] = neck.n[best] * minf(least - deep, 0.015) * smoothstep(1.485, 1.515, p.v[i].y)
	_sew(was, goes, p.n.duplicate())
	# What is next to that goes along, or the collar would have teeth.
	for again in 3:
		var sum := PackedVector3Array()
		var all := PackedFloat32Array()
		sum.resize(goes.size())
		all.resize(goes.size())
		for t in range(0, p.idx.size(), 3):
			for k in 3:
				var a := p.idx[t + k]
				for b: int in [p.idx[t + (k + 1) % 3], p.idx[t + (k + 2) % 3]]:
					sum[a] += goes[b]
					all[a] += 1.0
		for i in goes.size():
			if all[i] > 0.0 and p.v[i].y > 1.47 and p.stuff[i] == COAT:
				var next := sum[i] / all[i]
				if next.length() > goes[i].length():
					goes[i] = goes[i].lerp(next, 0.7)
		_sew(was, goes, p.n.duplicate())
	for i in goes.size():
		p.v[i] += goes[i]


## Pants go on a little further up below whatever is worn over them, or one would see in under a
## hem that sits higher than they do.
func _higher(p: Part) -> void:
	var above := {}
	var end := func(i: int) -> int:
		if not above.has(i):
			above[i] = p.v.size()
			p.between(p, i, i, 0.0)
			p.v[-1] = Vector3(p.v[i].x * 0.96, p.v[i].y + 0.07, (p.v[i].z - 0.01) * 0.96 + 0.01)
		return above[i]
	for e in _rim(p.v, p.idx):
		if minf(p.v[e.x].y, p.v[e.y].y) > 0.86:
			var c: int = end.call(e.x)
			var d: int = end.call(e.y)
			p.idx.append_array(PackedInt32Array([e.y, e.x, c, e.y, c, d]))


## The edge of a collar runs evenly round the back of the neck, without teeth.
func _even_collar(p: Part) -> void:
	var at := func(i: int) -> Vector3i: return Vector3i((p.v[i] * 20000.0).round())
	var next := {} # for each place on that edge those beside it
	for e in _rim(p.v, p.idx):
		if minf(p.v[e.x].y, p.v[e.y].y) > 1.47 and p.stuff[e.x] == COAT and maxf(Vector2(p.v[e.x].x, p.v[e.x].z).length(), Vector2(p.v[e.y].x, p.v[e.y].z).length()) < 0.14:
			for q: Array in [[e.x, e.y], [e.y, e.x]]:
				var key: Vector3i = at.call(q[0])
				if not next.has(key):
					next[key] = []
				(next[key] as Array).append(at.call(q[1]))
	var was := {}
	for key: Vector3i in next:
		was[key] = Vector3(key) / 20000.0
	var now := was.duplicate()
	for again in 4:
		var then := now.duplicate()
		for key: Vector3i in next:
			if (next[key] as Array).size() == 2 and next[key][0] != next[key][1]:
				var middle: Vector3 = (now[next[key][0]] + now[next[key][1]]) * 0.5
				then[key] = (now[key] as Vector3).lerp(middle, 0.5 * smoothstep(-0.01, 0.02, (was[key] as Vector3).z))
		now = then
	for i in p.v.size():
		var key: Vector3i = at.call(i)
		if now.has(key):
			p.v[i] += now[key] - was[key]


## Where a collar stands away from the neck one would see through between them, as all of this has
## only an outside. So it gets a lining, which goes from its edge down to the neck.
func _line_collar(p: Part, neck: Part, from: float) -> void:
	var near := PackedVector3Array() # many places on the neck
	var looks := PackedVector3Array()
	for t in range(0, neck.idx.size(), 3):
		var a := neck.idx[t]
		var b := neck.idx[t + 1]
		var c := neck.idx[t + 2]
		for w: Vector3 in [Vector3(1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, 1), Vector3(0.5, 0.5, 0), Vector3(0, 0.5, 0.5), Vector3(0.5, 0, 0.5), Vector3.ONE / 3.0]:
			near.append(neck.v[a] * w.x + neck.v[b] * w.y + neck.v[c] * w.z)
			looks.append((neck.n[a] * w.x + neck.n[b] * w.y + neck.n[c] * w.z).normalized())
	var ends := {} # for each corner of the edge the one on the neck
	var end := func(i: int) -> int:
		if ends.has(i):
			return ends[i]
		var aim := p.v[i] + Vector3(0, -0.012, 0)
		var best := -1
		for j in near.size():
			if near[j].y < p.v[i].y - 0.004 and (best < 0 or near[j].distance_squared_to(aim) < near[best].distance_squared_to(aim)):
				best = j
		if best < 0 or near[best].distance_to(p.v[i]) > 0.07:
			ends[i] = -1
			return -1
		var at := p.v.size()
		p.between(p, i, i, 0.0)
		p.v[at] = near[best] - looks[best] * 0.003
		p.n[at] = -looks[best].lerp(Vector3.DOWN, 0.5).normalized()
		ends[i] = at
		return at
	var made := 0
	for e in _rim(p.v, p.idx):
		var far := 9.0
		for i: int in [e.x, e.y]:
			if p.v[i].y < from or p.stuff[i] != COAT or Vector2(p.v[i].x, p.v[i].z).length() > 0.16:
				far = -1.0
		if far < 0.0:
			continue
		var c: int = end.call(e.x)
		var d: int = end.call(e.y)
		if c < 0 or d < 0 or minf(p.v[e.x].distance_to(p.v[c]), p.v[e.y].distance_to(p.v[d])) < 0.003:
			continue
		# (an edge runs the other way round for the triangle on its other side)
		p.idx.append_array(PackedInt32Array([e.y, e.x, c, e.y, c, d]))
		made += 1
	print("- %d edges of a collar lined" % made)


## Where the skin of a body and that of its neck meet: the place, where that is on the picture of
## the body, and how light the neck is there.
func _seam(s: Avatar.Layer, is_: PackedInt32Array, a: Avatar, sex: int) -> Array:
	var h := _head(a.called)
	var known := {}
	for i in h.places.size():
		known[Vector3i((h.places[i] * 500.0).round())] = i
	var o := []
	for i in s.v.size():
		if is_[s.island[i]] != TOP:
			continue
		var key := Vector3i((s.v[i] * 500.0).round())
		if known.has(key):
			var uv := h.uvs[known[key]]
			var sum := Vector3.ZERO
			for dy in range(-5, 6):
				for dx in range(-5, 6):
					sum += common[sex][clampi(int(uv.y * CUT) + dy, 0, CUT - 1) * CUT + clampi(int(uv.x * CUT) + dx, 0, CUT - 1)]
			o.append([s.v[i], s.uv[i], sum / 121.0])
	return o


## What a piece of the picture is on: something above, something below, a shoe, or a watch,
## which nobody needs.
func _what(s: Avatar.Layer, q: Dictionary) -> int:
	var box: AABB = q.box
	var limbs := [0, 0, 0, 0, 0, 0]
	var foot := 0.0
	var many := 0
	for i in s.v.size():
		if s.island[i] == q.number:
			limbs[s.limb[i]] += 1
			foot += s.goes[i].b
			many += 1
	var leg: int = limbs[Avatar.LEG_L] + limbs[Avatar.LEG_R]
	var arm: int = limbs[Avatar.ARM_L] + limbs[Avatar.ARM_R]
	if box.position.y > 1.5 and box.end.y > 1.60 and box.size.x < 0.01: # earrings
		return GONE
	if leg > many / 2 and foot > many * 0.7 and box.end.y < 0.4:
		return FOOT
	if leg > many / 2 and box.position.y < 0.85 or box.end.y < 1.04 and box.position.y < 0.7:
		return BELOW
	if arm == many and q.many < 160 and minf(absf(box.position.x), absf(box.end.x)) > 0.42:
		return GONE
	return TOP


## How far out it is all round between the hem and the waist: trousers go under it. A row for
## each height, and the last one says how low it hangs there.
const ROUND := 24
const ROWS := 9
func _round_it(p: Part) -> PackedFloat32Array:
	var o := PackedFloat32Array()
	o.resize(ROUND * (ROWS + 1))
	for k in ROUND:
		o[ROUND * ROWS + k] = 9.0
	for t in range(0, p.idx.size(), 3):
		if p.limb[p.idx[t]] in [Avatar.ARM_L, Avatar.ARM_R, Avatar.HEAD]:
			continue
		var a := p.v[p.idx[t]]
		var b := p.v[p.idx[t + 1]]
		var c := p.v[p.idx[t + 2]]
		var low := minf(a.y, minf(b.y, c.y))
		if low > 1.12:
			continue
		for k in ROUND:
			var to := Vector3(cos(TAU * k / ROUND), 0, sin(TAU * k / ROUND))
			for row in ROWS:
				var y := 0.78 + row * 0.04
				var hit: Variant = Geometry3D.segment_intersects_triangle(Vector3(0, y, 0.01), Vector3(0, y, 0.01) + to * 0.5, a, b, c)
				if hit != null:
					var far := Vector2(hit.x, hit.z - 0.01).length()
					o[row * ROUND + k] = maxf(o[row * ROUND + k], far)
			var from := maxf(low - 0.005, 0.7)
			while from < minf(o[ROUND * ROWS + k], 1.12): # and down to where it ends
				if Geometry3D.segment_intersects_triangle(Vector3(0, from, 0.01), Vector3(0, from, 0.01) + to * 0.5, a, b, c) != null:
					o[ROUND * ROWS + k] = from
				from += 0.01
	return o


# ------------------------------------------------------------ heads

func _head(whose: String) -> Head:
	return heads[whose]


static func _hex(c: Vector3) -> String:
	return Color(c.x, c.y, c.z).linear_to_srgb().to_html(false)


## What all have in common: the shape of a bald head, how light skin is from place to place, and
## a picture of all the skin that is not the face.
func _bases() -> void:
	var sum := PackedVector3Array()
	var all := PackedFloat32Array()
	sum.resize(GRID * GRID)
	all.resize(GRID * GRID)
	var those := {}
	for sex in 2:
		those[LIKE[sex]] = true
		for whose: String in FACES[sex]:
			those[whose] = true
		for whose: String in MORE[sex]:
			those[whose] = true
		for cut: String in CUTS:
			those[CUTS[cut][sex].from] = true
	for whose: String in those:
		var h := _head(whose)
		for g in GRID * GRID:
			if h.sure[g] > 0.05:
				var t := h.tone[g]
				sum[g] += Vector3(log(t.x), log(t.y), log(t.z)) * h.sure[g]
				all[g] += h.sure[g]
	for g in GRID * GRID:
		var t := sum[g] / maxf(all[g], 0.0001)
		sum[g] = Vector3(exp(t.x), exp(t.y), exp(t.z))
	tone = Head.even(sum, all, 1)
	for g in GRID * GRID: # and a scalp is hardly lighter than a face
		var high := _head(LIKE[0]).place_of((Vector2(g % GRID, g / GRID) + Vector2(0.5, 0.5)) / GRID)
		tone[g] = tone[g].lerp(Vector3.ONE * 0.96, 0.85 * smoothstep(1.66, 1.70, high.y))
	var man := _head(LIKE[0])
	var woman := _head(LIKE[1])
	base.append(man.places)
	base_looks.append(man.looks)
	# Hers has hair on it: there it gets the shape of his, and goes on from where hers ends.
	base.append(woman.places.duplicate())
	base_looks.append(woman.looks.duplicate())
	var over := _over(man, 1)
	var far := Paint.softer(woman.hairy, 45, CUT)
	var his := PackedVector3Array()
	var bare := PackedFloat32Array()
	for i in woman.uvs.size():
		his.append(over * man.place_of(woman.uvs[i]))
		bare.append(maxf(smoothstep(0.05, 0.5, Head.read(woman.near_hair, woman.uvs[i])), smoothstep(0.02, 0.32, Head.read(far, woman.uvs[i])) * smoothstep(1.0, 1.6, Head.off_ear(woman.uvs[i]))))
	for i in woman.uvs.size():
		if bare[i] <= 0.0:
			continue
		var gone := Vector3.ZERO
		var much := 0.0
		for j in woman.uvs.size():
			if bare[j] < 0.5 and Head.read(woman.near_hair, woman.uvs[j]) < 0.02 and Head.off_ear(woman.uvs[j]) > 1.3 and woman.places[j].y > 1.58:
				var w := 1.0 / pow(his[i].distance_squared_to(his[j]) + 0.0001, 1.5)
				gone += (woman.places[j] - his[j]) * w
				much += w
		base[1][i] = woman.places[i].lerp(his[i] + gone / much, bare[i])
		base_looks[1][i] = woman.looks[i].lerp(man.on(woman.uvs[i], man.looks), bare[i]).normalized()
	_sew(woman.places, base[1], base_looks[1])
	common.resize(2)
	var both: Array[Callable] = []
	for sex in 2:
		both.append(func() -> void: common[sex] = _common(sex))
	_side_by_side(both)
	for sex in 2:
		_line(sex)
		var bytes := PackedByteArray()
		bytes.resize(CUT * CUT * 4)
		for i in CUT * CUT:
			for k in 3:
				bytes[i * 4 + k] = Paint.byte(common[sex][i][k] / GAIN)
		_keep_it("cuts", "bald%d" % sex, Image.create_from_data(CUT, CUT, false, Image.FORMAT_RGBA8, bytes))


## Where the line is along which all heads and necks are cut, and what that is on the picture.
func _line(sex: int) -> void:
	var like := _head(LIKE[sex])
	var bare := _whole_skull(sex)
	for many in Neck.ALL:
		ends[sex].append(Neck.row(bare, sex, many))
	var far := PackedFloat32Array()
	far.resize(CUT * CUT)
	far.fill(1.0)
	for t in range(0, bare.idx.size(), 3):
		var a := Neck.over(sex, bare.v[bare.idx[t]])
		var b := Neck.over(sex, bare.v[bare.idx[t + 1]])
		var c := Neck.over(sex, bare.v[bare.idx[t + 2]])
		Paint.fill(bare.uv[bare.idx[t]] * CUT, bare.uv[bare.idx[t + 1]] * CUT, bare.uv[bare.idx[t + 2]] * CUT, CUT, func(i: int, w: Vector3) -> void: far[i] = a * w.x + b * w.y + c * w.z)
	above.append(far)
	print("The line round the neck of a %s: %d corners of the picture from %.3f to %.3f" % [["man", "woman"][sex], like.uvs.size(), ends[sex][0].uv[0].x, ends[sex][0].uv[-1].x])


## Where that place on the picture of a head of theirs is on the one all have, and what it looks at.
func _on_base(h: Head, sex: int, uv: Vector2) -> Array:
	var like := _head(LIKE[sex])
	if like.covers(uv):
		return [like.on(uv, base[sex]), like.on(uv, base_looks[sex]).normalized()]
	var k := int(like.nearest(uv).x) # that one's neck ends before: it goes on as it was
	return [h.place_of(uv) + base[sex][k] - h.place_of(like.uvs[k]), h.on(uv, h.looks)]


## Where the picture of a head is cut up, down the middle of its back, what was at one place is
## at one place again.
static func _sew(was: PackedVector3Array, v: PackedVector3Array, n: PackedVector3Array) -> void:
	var those := {}
	for i in was.size():
		var key := Vector3i((was[i] * 20000.0).round())
		if not those.has(key):
			those[key] = PackedInt32Array()
		those[key].append(i)
	for key: Vector3i in those:
		var all: PackedInt32Array = those[key]
		if all.size() > 1:
			var place := Vector3.ZERO
			var looks := Vector3.ZERO
			for i in all:
				place += v[i] / all.size()
				looks += n[i]
			for i in all:
				v[i] = place
				n[i] = looks.normalized()


## How the head of a man or a woman is made to fit on the ones of the others: moved, and larger
## or smaller, so that their faces are in the same place.
func _over(h: Head, sex: int) -> Transform3D:
	var like := _head(LIKE[sex])
	var from := PackedVector3Array()
	var to := PackedVector3Array()
	for i in like.uvs.size():
		if _moves(like.uvs[i]) > 0.3 and Head.read(h.near_hair, like.uvs[i]) < 0.1 and Head.read(like.near_hair, like.uvs[i]) < 0.1:
			from.append(h.place_of(like.uvs[i]))
			to.append(like.places[i])
	var a := Vector3.ZERO
	var b := Vector3.ZERO
	for i in from.size():
		a += from[i] / from.size()
		b += to[i] / from.size()
	var up := 0.0
	var down := 0.0
	for i in from.size():
		up += (from[i] - a).dot(to[i] - b)
		down += (from[i] - a).length_squared()
	var big := up / down
	print("%s on a %s: %.3f times as large" % [h.a.pictures.head.get_file(), ["man", "woman"][sex], big])
	return Transform3D(Basis.from_scale(Vector3.ONE * big), b - a * big)


## How much a place on the picture goes with the face: all of it as far as the ears and the chin.
static func _moves(uv: Vector2) -> float:
	return 1.0 - smoothstep(0.72, 1.0, ((uv - Head.MIDDLE) / Vector2(0.225, 0.245)).length())


## What one has to divide the picture of somebody by, so that there is left how light skin is on
## everybody: for GRID places a side.
func _bare(h: Head) -> PackedVector3Array:
	var o := PackedVector3Array()
	for g in GRID * GRID:
		o.append(h.skin * h.tone[g] / tone[g])
	return o


## The skin of all of them in one picture, wherever it is skin and no hair or necklace. A scalp
## there is only one.
func _common(sex: int) -> PackedVector3Array:
	var those: Array[Head] = []
	for whose: String in FACES[sex].slice(0, 6) + MORE[sex] + [LIKE[1]]:
		if heads[whose].a.woman == (sex == 1):
			those.append(heads[whose])
	var bald := _head(LIKE[0])
	var sums := PackedVector3Array()
	var all := PackedFloat32Array()
	for again in 2: # the second time without what is unlike the rest
		var was := sums.duplicate()
		sums.fill(Vector3.ZERO)
		sums.resize(CUT * CUT)
		all.fill(0.0)
		all.resize(CUT * CUT)
		for h in those:
			var bare := _bare(h)
			var bad := PackedFloat32Array()
			bad.resize(CUT * CUT)
			for i in CUT * CUT:
				bad[i] = maxf(h.raw[i], h.hairy[i]) if h.at[i].y > 0.0 else 1.0
			bad = Paint.softer(bad, 10, CUT)
			for i in CUT * CUT:
				if h.at[i].y < 0.0:
					continue
				var uv := (Vector2(i % CUT, i / CUT) + Vector2(0.5, 0.5)) / CUT
				var c := h.lin[i] / Head.look_up(bare, uv)
				var w := pow(1.0 - bad[i], 7.0)
				if again == 1:
					w *= exp(-(c - was[i]).length_squared() * 60.0)
				if sex == 0 and h.at[i].y > 1.56: # he has the finer skin
					w *= 0.02
				if sex == 1 and h != heads[LIKE[1]]: # ears are of one of them, for no two lie quite the same
					w *= smoothstep(1.0, 1.3, Head.off_ear(uv))
				sums[i] += c * w
				all[i] += w
		if sex == 0:
			var his := _bare(bald)
			for i in CUT * CUT:
				if bald.at[i].y > 0.0:
					sums[i] += bald.lin[i] / Head.look_up(his, (Vector2(i % CUT, i / CUT) + Vector2(0.5, 0.5)) / CUT) * 3.0
					all[i] += 3.0
		for i in CUT * CUT:
			sums[i] /= maxf(all[i], 0.0001)
	var his_ := _bare(bald)
	for i in CUT * CUT:
		var uv := (Vector2(i % CUT, i / CUT) + Vector2(0.5, 0.5)) / CUT
		# Where nobody has any it is like what is round it.
		var c := Head.look_up(tone, uv)
		if bald.at[i].y > 1.55:
			c = bald.lin[i] / Head.look_up(his_, uv)
		# And where only one or two of the women have none one still sees where it begins.
		var most := 1.2 if sex == 0 else lerpf(1.2, 4.0, smoothstep(1.0, 1.4, Head.off_ear(uv)))
		sums[i] = c.lerp(sums[i], smoothstep(most * 0.125, most, all[i]))
	# The back of a bald head has no creases that one sees as lines.
	var light := PackedFloat32Array()
	light.resize(CUT * CUT)
	for i in CUT * CUT:
		light[i] = sums[i].dot(Paint.LUMA)
	var round_ := Paint.softer(Paint.softer(light, 9, CUT), 9, CUT)
	for i in CUT * CUT:
		var uv := (Vector2(i % CUT, i / CUT) + Vector2(0.5, 0.5)) / CUT
		var much := smoothstep(1.0, 1.15, Head.off(uv)) * smoothstep(1.0, 1.3, Head.off_ear(uv))
		if much > 0.0:
			var t := light[i] / maxf(round_[i], 0.001)
			sums[i] *= lerpf(1.0, clampf(t, 0.975, 1.02) / maxf(t, 0.01), much)
	return sums


## The picture of a face, how far each corner of it is from the head all have, and the eyes.
func _eyes(sex: int) -> void:
	var like := _head(LIKE[sex])
	var p := Part.of(like.s, EYE, 0, like.of_an_eye)
	for i in p.v.size():
		p.id[i] = EYES + int(p.v[i].x > 0.0)
		p.moves[i] = 1.0
		p.uv[i] = EYE_AT.position + ((p.uv[i] - EYE_ON.position) / EYE_ON.size).clamp(Vector2.ONE * 0.02, Vector2.ONE * 0.98) * EYE_AT.size
	out.eyes[sex] = {near = _kept(p.simpler(90), sex, true), plain = _kept(p.simpler(16), sex, true)}


## A piece of somebody's picture, as light.
func _piece(whose: String, on: Rect2, wide: int, high: int) -> PackedVector3Array:
	var img := Image.load_from_file(_head(whose).a.pictures.head)
	img.convert(Image.FORMAT_RGB8)
	var all := img.get_width()
	img = img.get_region(Rect2i((on.position * all).round(), (on.size * all).round()))
	img.resize(wide, high, Image.INTERPOLATE_LANCZOS)
	var px := img.get_data()
	var o := PackedVector3Array()
	for i in wide * high:
		o.append(Paint.light(px[i * 3], px[i * 3 + 1], px[i * 3 + 2]))
	return o


func _face(sex: int, whose: String) -> void:
	var h := _head(whose)
	var like := _head(LIKE[sex])
	var bare := _bare(h)
	var bad := Paint.softer(h.raw, 6, CUT)
	var px := _piece(whose, ON, FACE, FACE)
	var bytes := PackedByteArray()
	bytes.resize(FACE * FACE * 4)
	for i in FACE * FACE:
		var uv := ON.position + (Vector2(i % FACE, i / FACE) + Vector2(0.5, 0.5)) / FACE * ON.size
		var off := Head.off(uv)
		# In the middle it is as it is, and where it ends like everybody's.
		var c := px[i] / Head.look_up(bare, uv).lerp(h.skin, 1.0 - smoothstep(0.35, 0.85, off))
		for k in 3:
			bytes[i * 4 + k] = Paint.byte(c[k] / GAIN)
		var much := (1.0 - smoothstep(0.78, 0.98, off)) * (1.0 - smoothstep(0.10, 0.45, Head.read(h.near_hair, uv)))
		much *= smoothstep(0.006, 0.022, Head.read(above[sex], uv))
		# Neither hair at the side of it, nor a tuft on the chin.
		much *= 1.0 - smoothstep(0.12, 0.40, Head.read(bad, uv)) * maxf(smoothstep(0.60, 0.72, off), smoothstep(0.445, 0.460, uv.y))
		bytes[i * 4 + 3] = roundi(much * 255.0)
	var wide := roundi(EYE_AT.size.x * FACE)
	var eye := _piece(whose, EYE_ON, wide, wide)
	for i in wide * wide:
		var to := (roundi(EYE_AT.position.y * FACE) + i / wide) * FACE + roundi(EYE_AT.position.x * FACE) + i % wide
		for k in 3:
			bytes[to * 4 + k] = Paint.byte(eye[i][k] / GAIN)
		bytes[to * 4 + 3] = 0
	_keep_it("faces", whose, Image.create_from_data(FACE, FACE, false, Image.FORMAT_RGBA8, bytes))
	# How far each corner is from the one of the head all have, and what it looks at.
	var known := PackedInt32Array()
	var not_known := PackedInt32Array()
	var d := PackedVector3Array()
	var n := PackedVector3Array()
	d.resize(like.uvs.size())
	n.resize(like.uvs.size())
	for i in like.uvs.size():
		if _moves(like.uvs[i]) <= 0.0:
			continue
		if Head.read(h.near_hair, like.uvs[i]) > 0.2:
			not_known.append(i)
			continue
		known.append(i)
		d[i] = h.place_of(like.uvs[i]) - base[sex][i]
		n[i] = h.looks[int(h.nearest(like.uvs[i]).x)] - base_looks[sex][i]
	for i in not_known: # under hair it goes on from where there is none
		var sum := Vector3.ZERO
		var all := 0.0
		for j in known:
			var w := 1.0 / pow(like.uvs[i].distance_squared_to(like.uvs[j]) + 0.0001, 3.0)
			sum += d[j] * w
			all += w
		d[i] = sum / all
	var floats := PackedFloat32Array()
	floats.resize(GRID * GRID * 4)
	var put := func(i: int, p: Vector3) -> void:
		for k in 3:
			floats[i * 4 + k] = p[k]
	for i in d.size():
		put.call(i, d[i])
		put.call(NORMALS + i, n[i])
	for side in 2:
		put.call(EYES + side, h.eye(side * 2 - 1) - like.eye(side * 2 - 1))
	var far := Image.create_from_data(GRID, GRID, false, Image.FORMAT_RGBAF, floats.to_byte_array())
	far.convert(Image.FORMAT_RGBAH)
	busy.lock()
	out.morph[slots.faces.find(whose)] = far.get_data()
	busy.unlock()


func _beard() -> void:
	var h := _head(BEARD)
	var those := PackedInt32Array()
	for i in range(0, CUT * CUT, 5):
		var p := h.at[i]
		if p.y < 1.585 and p.y > 1.565 and p.z < -0.09 and absf(p.x) < 0.02:
			those.append(i)
	var beard := Paint.middle(h.lin, those)
	var px := _piece(BEARD, BEARD_ON, FACE, FACE)
	var bytes := PackedByteArray()
	bytes.resize(FACE * FACE * 4)
	var from := Paint.seen(h.skin * 0.85)
	var x := (Paint.seen(beard) - from) * Vector3(1, 0.7, 0.7)
	var much := PackedFloat32Array()
	var edge := PackedInt32Array()
	for i in FACE * FACE:
		var uv := BEARD_ON.position + (Vector2(i % FACE, i / FACE) + Vector2(0.5, 0.5)) / FACE * BEARD_ON.size
		var p := h.at[int(uv.y * CUT) * CUT + int(uv.x * CUT)]
		var a := smoothstep(0.18, 0.75, ((Paint.seen(px[i]) - from) * Vector3(1, 0.7, 0.7)).dot(x) / x.length_squared())
		var up := 1.622 + maxf(absf(p.x) - 0.048, 0.0) * 3.0
		a *= smoothstep(-0.018, -0.030, p.z) * (1.0 - smoothstep(up, up + 0.012, p.y)) * smoothstep(0.008, 0.026, Head.read(above[0], uv)) * smoothstep(1.0, 1.15, Head.off_ear(uv))
		much.append(a)
		if a > 0.5 and p.y < 1.585 and p.y > 1.565 and p.z < -0.09 and absf(p.x) < 0.02:
			edge.append(i)
		var light := minf(pow(px[i].dot(Paint.LUMA) / beard.dot(Paint.LUMA), 0.6), 1.9)
		for k in 3:
			bytes[i * 4 + k] = Paint.byte(light / GAIN)
	# What does not hang together with that on the chin is none of it.
	var there := PackedFloat32Array()
	there.resize(FACE * FACE)
	while not edge.is_empty():
		var next := PackedInt32Array()
		for i in edge:
			for j: int in [i - 1, i + 1, i - FACE, i + FACE]:
				if j >= 0 and j < FACE * FACE and there[j] < 0.5 and much[j] > 0.5:
					there[j] = 1.0
					next.append(j)
		edge = next
	there = Paint.softer(there, 5, FACE)
	for i in FACE * FACE:
		bytes[i * 4 + 3] = roundi(much[i] * smoothstep(0.02, 0.25, there[i]) * 255.0)
	_keep_it("faces", "beard", Image.create_from_data(FACE, FACE, false, Image.FORMAT_RGBA8, bytes))


## A haircut for men or women. Whoever has the same sex as the one it comes from gets that whole
## head; the others get the hair alone, over a bald head of theirs.
func _cut(sex: int, cut: String) -> void:
	var about: Dictionary = CUTS[cut][sex]
	var p: Part
	var said := "a bald head"
	if cut == "bald":
		p = _skull(sex)
		_close(p)
	else:
		var h := _head(about.from)
		var on: int = slots.cuts.find("%s%d" % [cut, sex])
		_keep_it("cuts", "%s%d" % [cut, sex], _hair_of(h, sex))
		said = about.from
		p = _own(h, sex, on, cut) if h.a.woman == (sex == 1) and not about.get("wig", false) else _wig(h, sex, on, about.get("least", 0.012), about.get("pull", Vector3.ZERO))
	var edge := func(q: Vector3) -> bool: return Neck.on_edge(sex, q, true)
	var near := p.simpler(2000, 0.0, Callable(), edge)
	var eyes: Array[Vector3] = [_head(LIKE[sex]).eye(-1.0), _head(LIKE[sex]).eye(1.0)]
	var plain := p.simpler(600, 0.03, func(q: Vector3) -> bool: # its lids stay, or they lie over its eyes, and the mouth
			for eye in eyes:
				if ((q - eye) / Vector3(0.019, 0.010, 0.030)).length() < 1.0:
					return true
			return q.z < -0.09 and ((q - Vector3(0, 1.605, -0.115)) / Vector3(0.030, 0.011, 0.040)).length() < 1.0, edge)
	Neck.sew(near, sex, true, ends[sex][0], HAIR, p.layer[0])
	Neck.sew(plain, sex, true, ends[sex][1], HAIR, p.layer[0])
	_keep_part(out.heads[sex], cut, {near = _kept(near, sex), plain = _kept(plain, sex)})
	if cut != "bald":
		_wisps(sex, cut, _head(about.from), near)
	print("%-8s %-20s %d of %d, %d" % [cut, said, near.idx.size() / 3, p.idx.size() / 3, plain.idx.size() / 3])


## For each corner of a piece of that head the nearest one of its skin.
static func _hang(h: Head, p: Part) -> PackedInt32Array:
	var o := PackedInt32Array()
	for i in p.v.size():
		var k := int(h.nearest(p.uv[i]).x)
		if h.places[k].distance_squared_to(p.v[i]) > 0.000001: # hair, which is a piece of its own
			for j in h.places.size():
				if h.places[j].distance_squared_to(p.v[i]) < h.places[k].distance_squared_to(p.v[i]):
					k = j
		o.append(k)
	return o


## Either the piece with the face, or all the hair that is in pieces of its own.
func _of_head(h: Head, layer: int, face: bool) -> Part:
	return Part.of(h.s, HAIR, layer, func(t: int) -> bool:
			var which := h.s.island[h.s.idx[t]]
			return which == h.main if face else which != h.main and not h.is_inside(h.s.islands[which]))


## The head it is, made to fit the face and the neck all have.
func _own(h: Head, sex: int, on: int, cut: String) -> Part:
	var p := _fit(h, sex, _of_head(h, on, true), true)
	if CUTS[cut][sex].get("hem", false):
		_lift_hem(p, sex)
	p = Neck.cut(p, sex, true)
	p.join(_fit(h, sex, _of_head(h, on, false)))
	return p


const HEM := 0.012 ## how far above that line such hair is at most moved
## Hair that hangs out over the nape ends above the line where the head is cut off, or one would
## see in where it has been cut through.
func _lift_hem(p: Part, sex: int) -> void:
	var skull := _whole_skull(sex)
	var near := _places_on(skull.v, skull.idx, func(q: Vector3) -> bool: return q.z > -0.02 and absf(Neck.over(sex, q)) < 0.05)
	var those := 0
	for i in p.v.size():
		var far := Neck.over(sex, p.v[i])
		if p.v[i].z < 0.02 or far > HEM or far < -0.03:
			continue
		if not _is_near(near, p.v[i], 0.007):
			p.v[i].y += remap(far, -0.03, HEM, HEM * 0.6, HEM) - far
			those += 1
	if those > 0:
		print("- %d corners of hair over the nape lifted" % those)


func _fit(h: Head, sex: int, p: Part, face := false) -> Part:
	var like := _head(LIKE[sex])
	var hang := _hang(h, p)
	for i in p.v.size():
		var j := hang[i]
		var hit := like.nearest(h.uvs[j])
		if hit.y > 0.012:
			continue
		var k := int(hit.x)
		var free := 1.0 - smoothstep(0.25, 0.7, Head.read(h.near_hair, h.uvs[j]))
		var far := Neck.over(sex, h.places[j])
		var moves := _moves(h.uvs[j]) * free * smoothstep(0.0, 0.025, far)
		var way := maxf(moves, (1.0 - smoothstep(0.006, 0.040, far)) * (1.0 if face else free))
		p.id[i] = k
		p.moves[i] = moves
		p.v[i] += (base[sex][k] - h.place_of(like.uvs[k])) * way
		p.n[i] = (p.n[i] + (base_looks[sex][k] - h.looks[int(h.nearest(like.uvs[k]).x)]) * way).normalized()
		if face:
			if far < 0.045:
				var to := _on_base(h, sex, p.uv[i]) # the nearer to where it ends the more like all others
				var near := 1.0 - smoothstep(0.008, 0.040, far)
				p.v[i] = p.v[i].lerp(to[0], near)
				p.n[i] = p.n[i].lerp(to[1], near).normalized()
				p.goes[i] = p.goes[i].lerp(_goes_at(like, p.uv[i]), near)
				p.moves[i] = moves
			p.v[i] += _over_nape(p.v[i], like.on(h.uvs[j], base[sex]), base_looks[sex][k]) * smoothstep(0.006, 0.030, far)
	return p


## Hair at the nape lies on the neck all have, never in it.
static func _over_nape(at: Vector3, neck: Vector3, looks: Vector3) -> Vector3:
	return looks * maxf(0.0025 - (at - neck).dot(looks), 0.0) * smoothstep(1.64, 1.60, neck.y) * smoothstep(-0.04, -0.02, neck.z)


## How much of a place on the neck turns with the head.
static func _goes_at(h: Head, uv: Vector2) -> Color:
	var best := 0
	for i in h.s.uv.size():
		if h.s.uv[i].distance_squared_to(uv) < h.s.uv[best].distance_squared_to(uv) and h.s.island[i] == h.main:
			best = i
	return h.s.goes[best]


## A bald head of theirs, as far down as its neck goes.
func _whole_skull(sex: int) -> Part:
	var like := _head(LIKE[sex])
	var s := like.s
	var p := Part.of(s, HAIR, out.bald[sex], func(t: int) -> bool: return s.island[s.idx[t]] == like.main)
	for i in p.v.size():
		var k := int(like.nearest(p.uv[i]).x)
		p.id[i] = k
		p.moves[i] = _moves(p.uv[i]) * smoothstep(0.0, 0.025, Neck.over(sex, base[sex][k]))
		p.v[i] = base[sex][k]
		p.n[i] = base_looks[sex][k]
	return p


## And as far as heads go here.
func _skull(sex: int) -> Part:
	return Neck.cut(_whole_skull(sex), sex, true)


## What hangs from the hair of somebody of the other sex.
func _lay(h: Head, sex: int, over: Transform3D, p: Part) -> void:
	var like := _head(LIKE[sex])
	var hang := _hang(h, p)
	for i in p.v.size():
		var j := hang[i]
		var hit := like.nearest(h.uvs[j])
		var hairy := Head.read(h.near_hair, h.uvs[j])
		p.v[i] = over * p.v[i]
		if hit.y > 0.02:
			continue
		var k := int(hit.x)
		p.id[i] = k
		p.moves[i] = _moves(h.uvs[j]) * (1.0 - smoothstep(0.05, 0.6, hairy))


## Somebody else's hair: a bald head of theirs, as far out as that hair is wherever there is any,
## and what of it is in pieces of its own.
func _wig(h: Head, sex: int, on: int, least: float, pull: Vector3) -> Part:
	var over := _over(h, sex)
	var p := _skull(sex)
	var was := p.v.duplicate()
	for i in p.v.size():
		p.layer[i] = on
		var much := smoothstep(0.05, 0.6, Head.read(h.near_hair, p.uv[i])) * smoothstep(0.95, 1.25, Head.off_ear(p.uv[i])) * smoothstep(0.008, 0.040, Neck.over(sex, p.v[i]))
		p.moves[i] *= 1.0 - much
		p.v[i] = p.v[i].lerp(over * h.place_of(p.uv[i]), much)
		p.v[i] += _over_nape(p.v[i], was[i], p.n[i]) * much
		p.n[i] = p.n[i].lerp(h.on(p.uv[i], h.looks), much).normalized()
	_sew(was, p.v, p.n)
	_close(p)
	var more := Part.of(h.s, HAIR, on, func(t: int) -> bool:
			var q: Dictionary = h.s.islands[h.s.island[h.s.idx[t]]]
			return q.number != h.main and not h.is_inside(q))
	_lay(h, sex, over.translated(pull), more)
	if h.a.woman == (sex == 1):
		_shorter(more, sex, least)
	p.join(more)
	return p


## Takes away what hangs down below where a head ends, over the neck of whoever had that hair: on
## another neck it would stand off in the air. What ends less than `least` above that goes.
func _shorter(p: Part, sex: int, least: float) -> void:
	var kept := PackedInt32Array()
	for t in range(0, p.idx.size(), 3):
		if maxf(Neck.over(sex, p.v[p.idx[t]]), maxf(Neck.over(sex, p.v[p.idx[t + 1]]), Neck.over(sex, p.v[p.idx[t + 2]]))) > least:
			kept.append_array(p.idx.slice(t, t + 3))
	p.idx = kept


## What stands off from the hair by itself: strands and curls on a picture one can see through,
## and the lashes, which men have none of. They have the light of whatever they are nearest to.
func _wisps(sex: int, cut: String, h: Head, on: Part) -> void:
	if not h.a.skins.has("opacity"):
		return
	var s: Avatar.Layer = h.a.skins.opacity
	if out.wisps[slots.wisps.find(h.a.called)] == null:
		_keep_wisps(h)
	var own: bool = h.a.woman == (sex == 1) and not CUTS[cut][sex].get("wig", false)
	var p := Part.of(s, HAIR, slots.wisps.find(h.a.called), func(t: int) -> bool:
			var mid := (s.v[s.idx[t]] + s.v[s.idx[t + 1]] + s.v[s.idx[t + 2]]) / 3.0
			if s.islands[s.island[s.idx[t]]].many < 6: # an earring
				return false
			return own or not (mid.y > 1.62 and mid.y < 1.69 and mid.z < -0.07 and absf(mid.x) < 0.065))
	if own:
		_fit(h, sex, p)
	else:
		_lay(h, sex, _over(h, sex).translated(CUTS[cut][sex].get("pull", Vector3.ZERO)), p)
		if h.a.woman == (sex == 1):
			_shorter(p, sex, CUTS[cut][sex].get("least", 0.012))
	for i in p.v.size():
		var best := 0
		for j in on.v.size():
			if on.v[j].distance_squared_to(p.v[i]) < on.v[best].distance_squared_to(p.v[i]):
				best = j
		p.n[i] = on.n[best]
		p.limb[i] = on.limb[best]
		p.goes[i] = on.goes[best]
	out.heads[sex][cut].wisps = _kept(p, sex)
	print("- and %d of wisps" % (p.idx.size() / 3))


func _keep_wisps(h: Head) -> void:
	var img := Image.load_from_file(h.a.pictures.opacity)
	img.convert(Image.FORMAT_RGBA8)
	img.resize(WISP, WISP, Image.INTERPOLATE_LANCZOS)
	var px := img.get_data()
	var on := PackedInt32Array()
	on.resize(WISP * WISP)
	on.fill(-1)
	for i in WISP * WISP:
		if px[i * 4 + 3] < 40:
			continue
		on[i] = 0
		var c := Paint.light(px[i * 4], px[i * 4 + 1], px[i * 4 + 2]) / (usually[h.a.called] as Vector3)
		c = Paint.plainer(c, 0.4) * pow(maxf(c.dot(Paint.LUMA), 0.01), strong[h.a.called] - 1.0) * DYED
		for k in 3:
			px[i * 4 + k] = Paint.byte(c[k] / GAIN)
	var seen := PackedByteArray()
	for i in WISP * WISP:
		seen.append(px[i * 4 + 3])
	Paint.grow(px, WISP, on)
	for i in WISP * WISP:
		px[i * 4 + 3] = seen[i]
	_keep_it("wisps", h.a.called, Image.create_from_data(WISP, WISP, false, Image.FORMAT_RGBA8, px))


## The picture of a head with its hair, for men or women. Red, green and blue say how much lighter
## or darker than skin and hair usually are a place is, and the last number how much of it is hair.
func _hair_of(h: Head, sex: int) -> Image:
	var bytes := PackedByteArray()
	bytes.resize(CUT * CUT * 4)
	var on := PackedInt32Array()
	on.resize(CUT * CUT)
	on.fill(-1)
	var is_ := PackedInt32Array()
	for q in h.s.islands:
		is_.append(-1 if h.is_inside(q) else 1 if q.number != h.main else 0)
	var pieces := _regions(h.s, is_, CUT)
	var bare := _bare(h)
	var ours := common[sex]
	# Near the hair it is their own skin, with the shadow on it, and further off everybody's.
	var hair := h.hair
	var lights := PackedFloat32Array() # how light it is compared to that, and the middle of those
	for i in range(0, CUT * CUT, 7):
		if pieces[i] == 1 or pieces[i] == 0 and h.hairy[i] > 0.9:
			lights.append(h.lin[i].dot(Paint.LUMA) / hair.dot(Paint.LUMA))
	lights.sort()
	var usual := lights[lights.size() / 2]
	hair *= usual
	var most := lights[int(lights.size() * 0.97)] / usual
	var soft := minf(log(1.9) / log(maxf(most, 1.01)), 1.0)
	_keep_part(strong, h.a.called, soft)
	_keep_part(usually, h.a.called, hair)
	print("- hair of %s: usually %.2f, as light as %.2f, taken to the power of %.2f" % [h.a.called, usual, most, soft])
	var much := PackedFloat32Array()
	much.resize(CUT * CUT)
	var what := PackedVector3Array()
	what.resize(CUT * CUT)
	for i in CUT * CUT:
		if pieces[i] < 0 and h.at[i].y < 0.0:
			continue
		on[i] = 0
		var a := 1.0
		var c := Vector3.ONE
		if pieces[i] == 1:
			c = h.lin[i] / hair
		else:
			a = h.hairy[i]
			var uv := (Vector2(i % CUT, i / CUT) + Vector2(0.5, 0.5)) / CUT
			c = h.lin[i] / Head.look_up(bare, uv).lerp(hair, a)
		if a > 0.0:
			c = Paint.plainer(c, 1.0 - 0.6 * a) * pow(maxf(c.dot(Paint.LUMA), 0.01), (soft - 1.0) * a) * lerpf(1.0, DYED, a)
		much[i] = a
		what[i] = c
	_even_hair(h, pieces, much, what)
	for i in CUT * CUT:
		if on[i] < 0:
			continue
		var a := much[i]
		var c := what[i]
		if pieces[i] == 0:
			a *= smoothstep(0.003, 0.010, above[sex][i])
			var mine := maxf(a, smoothstep(0.02, 0.30, h.by_hair[i]) * smoothstep(0.004, 0.026, above[sex][i]))
			if h.a.woman != (sex == 1): # the ear is theirs
				mine *= smoothstep(1.0, 1.25, Head.off_ear((Vector2(i % CUT, i / CUT) + Vector2(0.5, 0.5)) / CUT))
				a = minf(a, mine)
			c = ours[i].lerp(c, mine)
		for k in 3:
			bytes[i * 4 + k] = Paint.byte(c[k] / GAIN)
		bytes[i * 4 + 3] = roundi(a * 255.0)
	Paint.grow(bytes, CUT, on)
	return Image.create_from_data(CUT, CUT, false, Image.FORMAT_RGBA8, bytes)


## Takes out of a picture of hair what would look like a hole or a stain once it has another color:
## what is nearly black between strands, the skin that shines through where the hair begins, and
## dark shadows on the skin beside it.
func _even_hair(h: Head, pieces: PackedInt32Array, much: PackedFloat32Array, what: PackedVector3Array) -> void:
	var light := PackedFloat32Array()
	var there := PackedFloat32Array()
	light.resize(CUT * CUT)
	there.resize(CUT * CUT)
	for i in CUT * CUT:
		if pieces[i] == 1 or pieces[i] == 0 and much[i] > 0.5 and h.by_hair[i] > 0.9: # (well inside)
			light[i] = what[i].dot(Paint.LUMA)
			there[i] = 1.0
	light = Paint.softer(Paint.softer(light, 14, CUT), 14, CUT)
	there = Paint.softer(Paint.softer(there, 14, CUT), 14, CUT)
	for i in CUT * CUT:
		if pieces[i] < 0 and h.at[i].y < 0.0:
			continue
		var l := maxf(what[i].dot(Paint.LUMA), 0.004)
		var usual := (light[i] + 0.02) / (there[i] + 0.02) # what hair is like round here
		var hair := smoothstep(0.3, 0.8, much[i])
		var least := lerpf(0.55, 0.42 * usual, hair)
		var to := maxf(l, lerpf(l, least, 0.8)) if l < least else l
		if pieces[i] == 0:
			var rim := smoothstep(0.02, 0.2, much[i]) * (1.0 - smoothstep(0.88, 1.0, h.by_hair[i]))
			var most := lerpf(1.1, minf(usual, 1.0) * 1.1, hair)
			if l > most:
				to = lerpf(l, most + (l - most) * 0.25, rim)
			what[i] = Paint.plainer(what[i], 1.0 - 0.7 * rim * hair)
		if to > l: # (the darker it was the less one knows about its color)
			what[i] = (what[i] * to / l).lerp(Vector3.ONE * to, 1.0 - l / to)
		else:
			what[i] *= to / l


# ------------------------------------------------------------ an apron

## An apron over a T-shirt and pants: the bib lies on the chest, and from the belly down it
## hangs, a little before whatever sticks out furthest above.
func _apron(sex: int) -> Dictionary:
	var o := {}
	var body := PackedVector3Array() # three corners each
	for q: Dictionary in [out.tops[sex].tee.near, out.below[sex].long.near]:
		for i: int in q.idx:
			body.append(q.v[i] if int(q.limb[i].x + 0.5) not in [Avatar.ARM_L, Avatar.ARM_R, Avatar.HEAD] else Vector3(9, 9, 9))
	var front := func(x: float, y: float) -> float:
		var z := 0.0
		for t in range(0, body.size(), 3):
			if maxf(body[t].x, maxf(body[t + 1].x, body[t + 2].x)) < 1.0:
				var hit: Variant = Geometry3D.ray_intersects_triangle(Vector3(x, y, -0.6), Vector3(0, 0, 1), body[t], body[t + 1], body[t + 2])
				if hit != null:
					z = minf(z, hit.z)
		return z
	for shape: String in ["near", "plain"]:
		var p := Part.new()
		var wide := 12 if shape == "near" else 6
		var high := 18 if shape == "near" else 8
		var far := PackedFloat32Array()
		for j in high + 1:
			var y := lerpf(1.36, 0.60, float(j) / high)
			var half := lerpf(0.092, 0.172, smoothstep(1.24, 1.08, y))
			var row := PackedFloat32Array()
			for i in wide + 1:
				var x := lerpf(-half, half, float(i) / wide)
				var z := 0.0
				for d: Vector2 in [Vector2.ZERO, Vector2(0.02, 0), Vector2(-0.02, 0), Vector2(0, 0.02), Vector2(0, -0.02)]:
					z = minf(z, front.call(clampf(x + d.x, -half, half) * 0.97, y + d.y))
				if j > 0: # cloth does not go back in under a belly, or only a little
					z = minf(z, far[(j - 1) * (wide + 1) + i] + 0.22 * 0.76 / high)
				row.append(z)
			for again in 2: # and it is stretched from side to side: nothing lies in a hollow
				for i in range(1, wide):
					row[i] = minf(row[i], (row[i - 1] + row[i + 1]) * 0.5)
			far.append_array(row)
		for j in high + 1:
			var y := lerpf(1.36, 0.60, float(j) / high)
			var half := lerpf(0.092, 0.172, smoothstep(1.24, 1.08, y))
			for i in wide + 1:
				var x := lerpf(-half, half, float(i) / wide)
				var k := j * (wide + 1) + i
				p.v.append(Vector3(x, y, far[k] - 0.010))
				var across: float = (far[k + (1 if i < wide else 0)] - far[k - (1 if i > 0 else 0)]) / (2.0 * half / wide * (2 if i > 0 and i < wide else 1))
				var down: float = (far[k + (wide + 1 if j < high else 0)] - far[k - (wide + 1 if j > 0 else 0)]) / (0.76 / high * (2 if j > 0 and j < high else 1))
				p.n.append(Vector3(across, -down, -1).normalized())
				p.uv.append(Vector2.ZERO)
				# Below the hips its sides go with the legs, the middle of it hangs between them.
				var legs := smoothstep(0.98, 0.80, y) * smoothstep(0.0, 0.11, absf(x)) * 0.8
				p.limb.append(Avatar.TORSO if legs <= 0.0 else Avatar.LEG_L if x < 0.0 else Avatar.LEG_R)
				p.goes.append(Color(1.0 - legs, 0, 0, 0))
				p.stuff.append(OTHER)
				p.layer.append(0)
		for j in high:
			for i in wide:
				var a := j * (wide + 1) + i
				p.idx.append_array(PackedInt32Array([a, a + wide + 1, a + 1, a + 1, a + wide + 1, a + wide + 2]))
		o[shape] = _kept(p, sex)
	return o


# ------------------------------------------------------------ pictures without colours

## Its picture as it is before anybody has dyed it. Red, green and blue say how much lighter or
## darker than the rest something is; the last number is what it is: 0 keeps its colour, 0.5 is
## what is dyed, and 1 is skin.
func _undyed(a: Avatar, s: Avatar.Layer, is_: PackedInt32Array, about: Dictionary, seam: Array) -> Image:
	var img := Image.load_from_file(a.pictures.body)
	img.convert(Image.FORMAT_RGB8)
	img.resize(CLOTH, CLOTH, Image.INTERPOLATE_LANCZOS)
	var px := img.get_data()
	var on := _regions(s, is_, CLOTH)
	var many := CLOTH * CLOTH
	# Linear colours, and the same as an eye sees them.
	var lab := PackedVector3Array()
	var lin := PackedVector3Array()
	lab.resize(many)
	lin.resize(many)
	for i in many:
		if on[i] < 0:
			continue
		var c := Color8(px[i * 3], px[i * 3 + 1], px[i * 3 + 2]).srgb_to_linear()
		lin[i] = Vector3(c.r, c.g, c.b)
		lab[i] = Paint.seen(lin[i])
	# Skin is whatever looks like their hands.
	var hands := PackedInt32Array()
	for t in range(0, s.idx.size(), 3):
		if s.goes[s.idx[t]].b > 0.9 and s.limb[s.idx[t]] in [Avatar.ARM_L, Avatar.ARM_R]:
			var q := (s.uv[s.idx[t]] + s.uv[s.idx[t + 1]] + s.uv[s.idx[t + 2]]) / 3.0
			hands.append(int(q.y * CLOTH) * CLOTH + int(q.x * CLOTH))
	var skin := Paint.middle(lin, hands)
	var skin_seen := Paint.seen(skin)
	# The chest is often lighter than the arms, and everybody is to be the same all over.
	var trunk := _regions(s, PackedInt32Array(), CLOTH, func(i: int) -> bool: return s.limb[i] in [Avatar.TORSO, Avatar.HEAD] or s.goes[i].r > 0.6)
	var chest := PackedInt32Array()
	var arms := PackedInt32Array()
	for i in range(0, many, 3):
		if on[i] == TOP and Paint.apart(lab[i], skin_seen) < (0.08 if trunk[i] >= 0 else 0.13):
			if trunk[i] >= 0:
				chest.append(i)
			else:
				arms.append(i)
	var trunk_is := PackedFloat32Array()
	trunk_is.resize(many)
	for i in many:
		trunk_is[i] = float(trunk[i] >= 0)
	trunk_is = Paint.softer(trunk_is, 14, CLOTH)
	var on_arms := Paint.middle(lin, arms)
	var on_chest := Paint.middle(lin, chest) if chest.size() > 600 else on_arms
	var hand := _regions(s, PackedInt32Array(), CLOTH, func(i: int) -> bool: return s.goes[i].b > 0.95 and s.limb[i] in [Avatar.ARM_L, Avatar.ARM_R])
	# And where it goes on from the neck it is as light as that.
	var there := PackedVector3Array()
	var meets: Array = [] # where, and by what one has to divide it there
	for q: Array in seam:
		var sum := Vector3.ZERO
		var n := 0
		for dy in range(-4, 5):
			for dx in range(-4, 5):
				var i := clampi(int(q[1].y * CLOTH) + dy, 0, CLOTH - 1) * CLOTH + clampi(int(q[1].x * CLOTH) + dx, 0, CLOTH - 1)
				if on[i] == TOP and Paint.apart(lab[i], skin_seen) < 0.13:
					sum += lin[i]
					n += 1
		if n > 12:
			meets.append([q[0], sum / n / q[2]])
	if not meets.is_empty():
		there.resize(many)
		there.fill(Vector3(0, -9, 0))
		for t in range(0, s.idx.size(), 3):
			if is_[s.island[s.idx[t]]] == TOP:
				var p := s.v[s.idx[t]]
				var q := s.v[s.idx[t + 1]]
				var r := s.v[s.idx[t + 2]]
				Paint.fill(s.uv[s.idx[t]] * CLOTH, s.uv[s.idx[t + 1]] * CLOTH, s.uv[s.idx[t + 2]] * CLOTH, CLOTH, func(i: int, w: Vector3) -> void: there[i] = p * w.x + q * w.y + r * w.z)
	print("- %d places where skin goes on from the neck" % meets.size())
	var suit := PackedFloat32Array() # how far inside the edge of a swimsuit a place is, in metres
	var worn := PackedByteArray() # and where there was cloth of another one
	if about.get("top", "") == "swim":
		suit.resize(many)
		suit.fill(-9.0)
		worn.resize(many)
		for t in range(0, s.idx.size(), 3):
			if is_[s.island[s.idx[t]]] != GONE and not s.limb[s.idx[t]] in [Avatar.ARM_L, Avatar.ARM_R]:
				var p := s.v[s.idx[t]]
				var q := s.v[s.idx[t + 1]]
				var r := s.v[s.idx[t + 2]]
				var all_of_it: bool = about.get("cloth", []).any(func(to: Rect2) -> bool: return to.encloses(s.islands[s.island[s.idx[t]]].on))
				Paint.fill(s.uv[s.idx[t]] * CLOTH, s.uv[s.idx[t + 1]] * CLOTH, s.uv[s.idx[t + 2]] * CLOTH, CLOTH, func(i: int, w: Vector3) -> void:
						var at := p * w.x + q * w.y + r * w.z
						suit[i] = _suit(at, a.woman) if not all_of_it else 0.03
						worn[i] = int(at.y > 0.77 and at.y < 1.08 or a.woman and at.y > 1.16))
	var own: Array[Vector3] = []
	var own_as: Array[Vector3] = [] # by what one has to multiply that to get what it is made into
	var own_light := PackedFloat32Array()
	for hex: Variant in about.get("own", []):
		var c := Color(hex if hex is String else hex[0]).srgb_to_linear()
		own.append(Paint.seen(Vector3(c.r, c.g, c.b)))
		var to := Color(hex if hex is String else hex[1]).srgb_to_linear()
		own_light.append(Vector3(c.r, c.g, c.b).dot(Paint.LUMA))
		own_as.append(Vector3(to.r, to.g, to.b) / maxf(Vector3(c.r, c.g, c.b).dot(Paint.LUMA), 0.0001) if hex is Array else Vector3.ZERO)
	var kept := PackedByteArray()
	kept.resize(many)
	var sure := PackedByteArray() # there it cannot be skin, however much it looks like it
	sure.resize(many)
	var only := PackedByteArray() # where something may have a color of its own, if it is said
	only.resize(many if about.has("own_in") else 0)
	var lift := PackedByteArray()
	lift.resize(many if about.has("lift") else 0)
	var all_own := PackedByteArray()
	all_own.resize(many)
	for where: Array in [[all_own, "all_own"], [kept, "keep"], [sure, "cloth"], [only, "own_in"], [lift, "lift"]]:
		for r: Rect2 in about.get(where[1], []):
			for y in range(int(r.position.y * CLOTH), mini(int(r.end.y * CLOTH), CLOTH)):
				for x in range(int(r.position.x * CLOTH), mini(int(r.end.x * CLOTH), CLOTH)):
					where[0][y * CLOTH + x] = 1
	# What the cloth is like in the middle, above, below and of the shoes.
	var middle: Array[Vector3] = []
	for what in 3:
		var those := PackedInt32Array()
		for i in range(0, many, 7):
			if on[i] == what and Paint.apart(lab[i], skin_seen) > (0.10 if not sure[i] else 0.0):
				those.append(i)
		middle.append(Paint.middle(lin, those) if those.size() > 20 else Vector3.ONE * 0.2)
	if about.has("dye"):
		var c := Color(about.dye).srgb_to_linear()
		middle[TOP] = Vector3(c.r, c.g, c.b)
	var soft: float = about.get("soft", 0.9)
	# How much of each place is skin, and how much has a color of its own. The edges between
	# them are made even, for a picture has some of both there.
	var is_skin := PackedFloat32Array()
	var is_own := PackedFloat32Array()
	is_skin.resize(many)
	is_own.resize(many)
	var which := PackedInt32Array()
	which.resize(many)
	for i in many:
		var what := on[i]
		if what < 0:
			continue
		var c := lin[i]
		var cloth := Paint.seen(middle[what])
		# The nearer to what a colour is, the more it is that.
		var d_skin := Paint.apart(lab[i], skin_seen)
		var d_cloth := minf(Paint.apart(lab[i], cloth), 0.30)
		if what == TOP and about.get("gray", false):
			d_cloth = minf(d_cloth, Vector2(lab[i].y - cloth.y, lab[i].z - cloth.z).length() * 2.2 + 0.03)
		if what == FOOT:
			d_skin += 0.06
		if sure[i]:
			d_skin = 1.0
		var d_own := 9.0
		for k in (own.size() if only.is_empty() or only[i] else 0):
			var d := Paint.apart(lab[i], own[k])
			if d < d_own:
				d_own = d
				which[i] = k
		if all_own[i]:
			d_skin = 1.0
			d_cloth = 1.0
			d_own = 0.0
		if kept[i]:
			d_own = 0.0
			d_skin = 1.0
			d_cloth = 1.0
		var w_skin := exp(-d_skin * d_skin * 160.0)
		var w_cloth := exp(-d_cloth * d_cloth * 160.0)
		var w_own := exp(-d_own * d_own * 160.0)
		var sum := w_skin + w_cloth + w_own + 1e-12
		w_skin = smoothstep(0.2, 0.8, w_skin / sum)
		w_own = smoothstep(0.2, 0.8, w_own / sum) * (1.0 - w_skin)
		# What is only a little like skin, a white sole or a badge, has a colour of its own.
		var not_quite := w_skin * smoothstep(0.11, 0.16, d_skin)
		w_skin -= not_quite
		w_own += not_quite
		if hand[i] >= 0:
			w_skin = 0.0 if about.get("gloves", false) else 1.0
			w_own = 1.0 - w_skin
		is_skin[i] = w_skin
		is_own[i] = w_own
	var inside := PackedFloat32Array()
	inside.resize(many)
	for i in many:
		inside[i] = float(on[i] >= 0)
	inside = Paint.softer(Paint.softer(inside, 1, CLOTH), 1, CLOTH)
	is_skin = Paint.softer(Paint.softer(is_skin, 1, CLOTH), 1, CLOTH)
	is_own = Paint.softer(Paint.softer(is_own, 1, CLOTH), 1, CLOTH)
	var even := _shade(lin, on, is_skin, is_own, middle, about.get("even", 0.35))
	if not lift.is_empty():
		_lift(lift, lin, on, is_skin, is_own, middle, even)
	var plaid := _plaid(s, is_) if about.has("plaid") else PackedFloat32Array()
	var bytes := PackedByteArray()
	bytes.resize(many * 4)
	for i in many:
		var what := on[i]
		if what < 0:
			continue
		var c := lin[i]
		var w_skin := smoothstep(0.28, 0.72, is_skin[i] / maxf(inside[i], 0.01))
		var w_own := smoothstep(0.28, 0.72, is_own[i] / maxf(inside[i], 0.01)) * (1.0 - w_skin)
		if hand[i] >= 0:
			w_skin = 0.0 if about.get("gloves", false) else 1.0
			w_own = 1.0 - w_skin
		if kept[i]:
			w_skin = 0.0
			w_own = 1.0
		if not suit.is_empty():
			if worn[i] and Paint.apart(lab[i], skin_seen) > 0.12: # printed cloth where there is only skin now, or the other way round
				c = on_arms.lerp(on_chest, trunk_is[i])
			w_skin = smoothstep(0.0015, -0.0015, suit[i])
			w_own = 0.0
		var w_cloth := 1.0 - w_skin - w_own
		var light := pow(c.dot(Paint.LUMA) / maxf(middle[what].dot(Paint.LUMA), 0.001), soft) * float(about.get("light", 1.0) if what == TOP else 1.0) / even[i]
		if not suit.is_empty(): # with a seam along its edge
			light = lerpf(0.72, 1.0, smoothstep(0.006, 0.011, suit[i]) * 0.6 + 0.4)
		if not plaid.is_empty():
			light *= plaid[i]
		var bare := on_arms.lerp(on_chest, trunk_is[i])
		var near := 0.0
		if w_skin > 0.0 and not meets.is_empty() and there[i].y > 1.1:
			var by := Vector3.ZERO
			var all := 0.0
			var least := 9.0
			for q: Array in meets:
				var d: float = there[i].distance_squared_to(q[0])
				by += q[1] / (d + 0.0003)
				all += 1.0 / (d + 0.0003)
				least = minf(least, d)
			near = smoothstep(0.17, 0.02, sqrt(least))
			bare = bare.lerp(by / all, near)
		if w_own > 0.0 and not kept[i] and not own_as.is_empty() and own_as[which[i]] != Vector3.ZERO and hand[i] < 0:
			c = c.lerp(own_as[which[i]] * minf(c.dot(Paint.LUMA), own_light[which[i]] * 1.5), w_own)
		var o := Vector3.ONE * light * w_cloth + Paint.plainer(c / bare, lerpf(0.75, 1.0, near)) * w_skin + c * w_own
		for k in 3:
			bytes[i * 4 + k] = Paint.byte(o[k] / GAIN)
		bytes[i * 4 + 3] = clampi(roundi((w_cloth * 0.5 + w_skin) * 255.0), 0, 255)
	# What it says on a guard's sleeves is painted over, for here the police wear that: a
	# blue ring with a golden edge round the star, and a golden bar for the name.
	for p: Vector3 in about.get("patches", []):
		for y in range(int((p.y - p.z) * CLOTH), int((p.y + p.z) * CLOTH) + 1):
			for x in range(int((p.x - p.z) * CLOTH), int((p.x + p.z) * CLOTH) + 1):
				var far := Vector2((x + 0.5) / CLOTH - p.x, (y + 0.5) / CLOTH - p.y).length() / p.z
				var c := lin[y * CLOTH + x]
				if far > 1.0:
					continue
				var gold := Vector3(0.62, 0.42, 0.10)
				if far > 0.82:
					c = gold
				elif far > 0.50:
					c = Vector3(0.012, 0.022, 0.060)
				else:
					c = gold * clampf(c.dot(Paint.LUMA) * 1.6, 0.15, 1.2)
				_keep(bytes, y * CLOTH + x, c)
	if about.has("bar"):
		var r: Rect2 = about.bar
		for y in range(int(r.position.y * CLOTH), int(r.end.y * CLOTH)):
			for x in range(int(r.position.x * CLOTH), int(r.end.x * CLOTH)):
				if lin[y * CLOTH + x].dot(Paint.LUMA) > middle[TOP].dot(Paint.LUMA) * 1.7 or bytes[(y * CLOTH + x) * 4 + 3] < 60:
					_keep(bytes, y * CLOTH + x, Vector3(0.62, 0.42, 0.10))
	Paint.grow(bytes, CLOTH, on)
	return Image.create_from_data(CLOTH, CLOTH, false, Image.FORMAT_RGBA8, bytes)


## What one has to divide the light on cloth by to take away the shade that lies on large parts of
## it, of long hair above all: `much` of it.
static func _shade(lin: PackedVector3Array, on: PackedInt32Array, is_skin: PackedFloat32Array, is_own: PackedFloat32Array, middle: Array[Vector3], much: float) -> PackedFloat32Array:
	var sum := PackedFloat32Array()
	var all := PackedFloat32Array()
	sum.resize(on.size())
	all.resize(on.size())
	for i in on.size():
		if on[i] >= 0:
			var w := maxf(1.0 - is_skin[i] - is_own[i], 0.0)
			sum[i] = clampf(lin[i].dot(Paint.LUMA) / maxf(middle[on[i]].dot(Paint.LUMA), 0.001), 0.05, 3.0) * w
			all[i] = w
	for again in 2:
		sum = Paint.softer(sum, 22, CLOTH)
		all = Paint.softer(all, 22, CLOTH)
	for i in on.size():
		sum[i] = pow(clampf(sum[i] / maxf(all[i], 0.02), 0.2, 2.5), much) if all[i] > 0.02 else 1.0
	return sum


## Takes away all shade in a place on the picture that is larger than a fold, where long hair lay.
static func _lift(those: PackedByteArray, lin: PackedVector3Array, on: PackedInt32Array, is_skin: PackedFloat32Array, is_own: PackedFloat32Array, middle: Array[Vector3], even: PackedFloat32Array) -> void:
	var sum := PackedFloat32Array()
	var all := PackedFloat32Array()
	var here := PackedFloat32Array()
	sum.resize(on.size())
	all.resize(on.size())
	here.resize(on.size())
	for i in on.size():
		here[i] = float(those[i])
		if on[i] == TOP:
			var w := maxf(1.0 - is_skin[i] - is_own[i], 0.0)
			sum[i] = clampf(lin[i].dot(Paint.LUMA) / maxf(middle[TOP].dot(Paint.LUMA), 0.001), 0.05, 3.0) * w
			all[i] = w
	for again in 2:
		sum = Paint.softer(sum, 5, CLOTH)
		all = Paint.softer(all, 5, CLOTH)
	here = Paint.softer(here, 8, CLOTH)
	for i in on.size():
		if here[i] > 0.0 and all[i] > 0.05:
			even[i] = lerpf(even[i], clampf(sum[i] / all[i], 0.1, 1.0), smoothstep(0.2, 0.8, here[i]))


## A plaid pattern, by where on somebody's body or arm each place on the picture is: broad dark bands
## that cross, with a thin light line between them.
static func _plaid(s: Avatar.Layer, is_: PackedInt32Array) -> PackedFloat32Array:
	var o := PackedFloat32Array()
	o.resize(CLOTH * CLOTH)
	o.fill(1.0)
	var band := func(x: float) -> float:
		var t := fposmod(x / 0.062, 1.0)
		return (1.0 - 0.45 * smoothstep(0.02, 0.0, absf(t - 0.25) - 0.13)) * (1.0 - 0.35 * smoothstep(0.02, 0.0, absf(t - 0.62) - 0.025)) * (1.0 + 0.5 * smoothstep(0.015, 0.0, absf(t - 0.80) - 0.012))
	for t in range(0, s.idx.size(), 3):
		if is_[s.island[s.idx[t]]] != TOP:
			continue
		var at: Array[Vector2] = []
		for k in 3:
			var p := s.v[s.idx[t + k]]
			if s.limb[s.idx[t]] in [Avatar.ARM_L, Avatar.ARM_R]: # along the arm, and round it
				var side := signf(p.x)
				var d := (p - Avatar.SHOULDER * Vector3(side, 1, 1)) * Vector3(side, 1, 1)
				at.append(Vector2(d.dot(Avatar.ALONG_UPPER), atan2(d.z, d.dot(Vector3(-0.6930, -0.7210, 0.0))) * 0.055))
			else:
				at.append(Vector2(p.y, atan2(p.x, -p.z if p.z < 0.0 else p.z) * 0.145))
		if maxf(absf(at[0].y - at[1].y), absf(at[1].y - at[2].y)) > 0.1:
			at[1].y = at[0].y
			at[2].y = at[0].y
		Paint.fill(s.uv[s.idx[t]] * CLOTH, s.uv[s.idx[t + 1]] * CLOTH, s.uv[s.idx[t + 2]] * CLOTH, CLOTH, func(i: int, w: Vector3) -> void:
				var q := at[0] * w.x + at[1] * w.y + at[2] * w.z
				o[i] = band.call(q.x) * band.call(q.y))
	return o


static func _keep(bytes: PackedByteArray, i: int, c: Vector3) -> void:
	for k in 3:
		bytes[i * 4 + k] = Paint.byte(c[k] / GAIN)
	bytes[i * 4 + 3] = 0


## How far inside the edge of what somebody wears in the water a place on them is, in metres:
## below 0 there is skin. Trunks for him, and for her a swimsuit in one piece.
static func _suit(p: Vector3, woman: bool) -> float:
	var x := absf(p.x)
	if not woman:
		return minf(1.030 - p.y, p.y - 0.80)
	var front := p.z < 0.012
	# Round the legs.
	var leg := lerpf(0.845, 0.955, smoothstep(0.03, 0.165, x)) if front else lerpf(0.835, 0.925, smoothstep(0.05, 0.165, x))
	# Out to the arms, and above the chest only what goes on into the strap round the neck.
	var side := lerpf(lerpf(0.30, 0.120, smoothstep(1.285, 1.375, p.y)), 0.085, smoothstep(1.375, 1.46, p.y))
	var neck := 1.380 + 0.30 * smoothstep(0.055, 0.100, x) if front else 1.285
	return minf(minf(p.y - leg, side - x), neck - p.y)


## Board shorts for a pair of legs, as far as they cover them: the same surface again, cut off
## straight below and above and pushed out, the further down the more.
func _board_shorts(legs: Part, pattern: int) -> Part:
	var p := Part.new()
	var known := {}
	var corner := func(a: int, b: int, t: float, u: float) -> int: # between two corners of theirs, with how far round the leg that is
		var key := [mini(a, b), maxi(a, b), snappedf(t if a < b else 1.0 - t, 0.001), floorf(u + 0.25)]
		if known.has(key):
			return known[key]
		known[key] = p.v.size()
		var at := legs.v[a].lerp(legs.v[b], t)
		var n := legs.n[a].lerp(legs.n[b], t).normalized()
		var flat := Vector3(n.x, 0, n.z).normalized()
		var down := inverse_lerp(SHORTS_TO, SHORTS_FROM, at.y)
		p.v.append(at + flat * lerpf(0.005, 0.030, smoothstep(0.0, 0.75, down)))
		p.n.append(Vector3(n.x, n.y * 0.4, n.z).normalized())
		p.uv.append((Vector2(pattern % 2, pattern / 2) + Vector2(clampf(u, 0.01, 0.99), clampf(down, 0.01, 0.99))) * 0.5)
		var near_ := a if t < 0.5 else b
		p.limb.append(legs.limb[near_] if legs.limb[near_] != Avatar.TORSO else legs.limb[b if near_ == a else a])
		p.goes.append(legs.goes[a].lerp(legs.goes[b], t))
		p.stuff.append(LEGS)
		p.layer.append(slots.cloth.find("patterns"))
		p.id.append(0)
		p.moves.append(0.0)
		return known[key]
	for t in range(0, legs.idx.size(), 3):
		# Cut off above and below, as a row of corners: between which two of the old ones each is.
		var ring: Array = []
		for k in 3:
			ring.append([legs.idx[t + k], legs.idx[t + k], 0.0])
		for side: Array in [[SHORTS_FROM, 1.0], [SHORTS_TO, -1.0]]:
			var next: Array = []
			for k in ring.size():
				var q: Array = ring[k]
				var r: Array = ring[(k + 1) % ring.size()]
				var yq: float = (lerpf(legs.v[q[0]].y, legs.v[q[1]].y, q[2]) - side[0]) * side[1]
				var yr: float = (lerpf(legs.v[r[0]].y, legs.v[r[1]].y, r[2]) - side[0]) * side[1]
				if yq >= 0.0:
					next.append(q)
				if (yq >= 0.0) != (yr >= 0.0):
					# (an edge that is cut twice begins anew at the first cut; that is near enough)
					var from: int = q[0] if q[2] < 0.5 else q[1]
					var to: int = r[1] if r[2] > 0.5 else r[0]
					if from == to:
						from = q[0]
						to = q[1] if q[0] != q[1] else r[1]
					var ya := legs.v[from].y
					var yb := legs.v[to].y
					next.append([from, to, clampf((side[0] - ya) / (yb - ya), 0.0, 1.0) if absf(yb - ya) > 0.0001 else 0.5])
			ring = next
		if ring.size() < 3:
			continue
		var round_: Array[float] = []
		for q: Array in ring:
			var at := legs.v[q[0]].lerp(legs.v[q[1]], q[2])
			var leg := 0.085 if at.x + legs.v[ring[0][0]].x > 0.0 else -0.085
			# 0 and 1 are on the inside of the leg, a half outside.
			round_.append(atan2(at.z - 0.01, (at.x - leg) * -signf(leg)) / TAU + (1.0 if at.z < 0.01 else 0.0))
		var lowest: float = round_.min()
		var highest: float = round_.max()
		if highest - lowest > 0.5:
			for k in round_.size():
				if round_[k] < 0.5:
					round_[k] += 1.0
			for k in round_.size(): # the seam is there: it is not seen between the legs
				round_[k] = minf(round_[k], 1.0) if highest > 0.75 else round_[k]
		var those := PackedInt32Array()
		for k in ring.size():
			those.append(corner.call(ring[k][0], ring[k][1], ring[k][2], round_[k]))
		for k in range(1, those.size() - 1):
			p.idx.append_array(PackedInt32Array([those[0], those[k], those[k + 1]]))
	return p


## What is printed on board shorts: nothing but a stripe down the side, flowers, wide stripes
## across, and waves. As in _undyed: what has alpha 0 keeps its colour.
func _patterns() -> Image:
	var bytes := PackedByteArray()
	bytes.resize(CLOTH * CLOTH * 4)
	var half := CLOTH / 2
	var fold := FastNoiseLite.new()
	fold.seed = 5
	fold.frequency = 0.011
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var flowers: Array[Vector3] = [] # where, and how they are turned
	for k in 400:
		var q := Vector3(rng.randf() * half, rng.randf() * half, rng.randf() * TAU)
		if flowers.all(func(o: Vector3) -> bool: return Vector2(wrapf(o.x - q.x, -half * 0.5, half * 0.5), o.y - q.y).length() > 74.0):
			flowers.append(q)
	for y in CLOTH:
		for x in CLOTH:
			var which := x / half + y / half * 2
			var px := x % half
			var py := y % half
			var u := float(px) / half # 0 and 1 inside, 0.25 behind, 0.5 outside, 0.75 in front
			var v := float(py) / half
			var light := 1.0 + fold.get_noise_2d(px * 1.6, py * 0.5) * 0.22
			light *= 1.0 - 0.25 * smoothstep(0.965, 0.975, v) * smoothstep(0.99, 0.98, v) # the hem
			if v < 0.085: # and the waistband
				light *= 0.86 + 0.06 * sin(px * 1.3)
			var white := 0.0
			match which:
				0:
					white = smoothstep(0.030, 0.026, absf(u - 0.5)) - smoothstep(0.012, 0.008, absf(u - 0.5))
				1:
					for q in flowers:
						var d := Vector2(wrapf(px - q.x, -half * 0.5, half * 0.5), py - q.y)
						var a := d.angle() + q.z
						var far := d.length()
						if far < 40.0:
							var petal := 21.0 + 13.0 * absf(cos(a * 2.5))
							white = maxf(white, smoothstep(petal + 1.0, petal - 1.0, far) * (0.86 - 0.55 * smoothstep(9.0, 5.0, far) - 0.22 * smoothstep(0.985, 1.0, absf(cos(a * 2.5))) * smoothstep(6.0, 20.0, far)))
				2:
					white = smoothstep(0.30, 0.31, v) * smoothstep(0.42, 0.41, v) + smoothstep(0.72, 0.73, v) * smoothstep(0.78, 0.77, v)
					light *= 1.0 - 0.45 * smoothstep(0.42, 0.43, v) * smoothstep(0.72, 0.71, v)
				3:
					var wave := v * 7.0 + 0.45 * absf(sin(u * TAU * 2.0))
					light *= 1.0 - 0.38 * smoothstep(0.42, 0.50, fposmod(wave, 1.0)) * smoothstep(1.0, 0.94, fposmod(wave, 1.0))
			if v < 0.085:
				white = 0.0
			var i := (y * CLOTH + x) * 4
			var col := Vector3.ONE * light * (1.0 - white) + Vector3(0.78, 0.76, 0.70) * light * white
			for k in 3:
				bytes[i + k] = Paint.byte(col[k] / GAIN)
			bytes[i + 3] = roundi(0.5 * (1.0 - white) * 255.0)
	return Image.create_from_data(CLOTH, CLOTH, false, Image.FORMAT_RGBA8, bytes)


## For each place in the picture which kind of piece is there, or -1.
static func _regions(s: Avatar.Layer, is_: PackedInt32Array, size: int, only := Callable()) -> PackedInt32Array:
	var on := PackedInt32Array()
	on.resize(size * size)
	on.fill(-1)
	for t in range(0, s.idx.size(), 3):
		var what := is_[s.island[s.idx[t]]] if not only.is_valid() else 0 if only.call(s.idx[t]) and only.call(s.idx[t + 1]) and only.call(s.idx[t + 2]) else -1
		if what >= 0:
			Paint.fill(s.uv[s.idx[t]] * size, s.uv[s.idx[t + 1]] * size, s.uv[s.idx[t + 2]] * size, size, func(i: int, _w: Vector3) -> void:
					if what != BELOW or on[i] != TOP: # (sleeves lie over the hems of pants there)
						on[i] = what)
	return on


# ------------------------------------------------------------ keeping it

func _save() -> void:
	out.cloth_size = CLOTH
	out.face_size = FACE
	out.cut_size = CUT
	out.wisp_size = WISP
	out.grid = GRID
	var all: Array[Callable] = []
	for key: String in ["cloth", "faces", "cuts", "wisps"]:
		for i in out[key].size():
			all.append(func() -> void:
					var img: Image = out[key][i]
					if img != null:
						img.generate_mipmaps()
						img.compress_from_channels(Image.COMPRESS_S3TC, Image.USED_CHANNELS_RGBA)
						var bytes := img.get_data()
						busy.lock()
						out[key][i] = bytes
						busy.unlock())
	_side_by_side(all)
	if not only.is_empty():
		_put_to_the_rest()
	var raw := var_to_bytes(out)
	var f := FileAccess.open(OUT if dir == "" else dir.path_join("people.bin"), FileAccess.WRITE)
	f.store_32(raw.size())
	f.store_buffer(raw.compress(FileAccess.COMPRESSION_ZSTD))
	print("%d pictures of clothes, %d faces, %d of hair and hats, %.1f MB, %.1f MB in the file" % [out.cloth.size(), out.faces.size(), out.cuts.size(), raw.size() / 1e6, f.get_length() / 1e6])


## What has been made alone takes its place among what there was.
func _put_to_the_rest() -> void:
	var f := FileAccess.open(dir.path_join("people.bin"), FileAccess.READ)
	var size := f.get_32()
	var was: Dictionary = bytes_to_var(f.get_buffer(f.get_length() - 4).decompress(size, FileAccess.COMPRESSION_ZSTD))
	for key: String in ["cloth", "faces", "cuts", "wisps", "morph"]:
		for i in out[key].size():
			if out[key][i] != null:
				was[key][i] = out[key][i]
	for key: String in ["tops", "below", "shoes", "heads"]:
		for sex in 2:
			was[key][sex].merge(out[key][sex], true)
	was.hats.merge(out.hats, true)
	for key: String in ["eyes", "skulls", "hat_moves", "bald"]:
		was[key] = out[key]
	out = was
