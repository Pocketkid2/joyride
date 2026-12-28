class_name JobOffer
extends RefCounted
## Something one can do for money or for the fun of it, as the list of jobs shows it.

enum { RACE, CHALLENGE, MISSION, HEIST, RIVALS } ## what the list is sorted by
enum { NO_SCORE, TIME, POINTS, FEET } ## what the best of it are measured in: thousandths of a second, or whole numbers
enum { ANY, CAR, BOAT, PLANE, HELI, ON_FOOT }
const GROUPS: Array[String] = ["Races", "Challenges", "Missions", "Heists", "Against each other"]
const MEDALS: Array[String] = ["", "Bronze", "Silver", "Gold"]
const BEST := 5 ## so many are kept for each

var id := 0
var group := CHALLENGE
var wants := ANY ## what one has to sit in to begin
var title := ""
var about := ""
var pays := "" ## in words, for it depends
var place := Vector3.ZERO ## where it begins
var reach := 3.0 ## and how near one has to be
var anywhere := false ## it begins wherever one is
var always := false ## it is never begun: it counts whenever somebody does it
var least := 1 ## players
var most := 4
var unit := NO_SCORE
var goals := PackedInt32Array() ## for a bronze, a silver and a gold medal
var best: Array = [] ## [name, how good], the best first
var medal := 0 ## the best one that whoever reads this has got
var done := 0 ## and how many of `of` things to find they have found
var of := 0


func write(w: StreamPeerBuffer) -> void:
	w.put_u8(id)
	w.put_u8(group)
	w.put_u8(wants)
	w.put_utf8_string(title)
	w.put_utf8_string(about)
	w.put_utf8_string(pays)
	Protocol.put_v3(w, place)
	w.put_float(reach)
	w.put_u8(int(anywhere) | int(always) << 1)
	w.put_u8(least)
	w.put_u8(most)
	w.put_u8(unit)
	w.put_u8(goals.size())
	for g in goals:
		w.put_u32(g)
	w.put_u8(best.size())
	for row: Array in best:
		w.put_utf8_string(row[0])
		w.put_u32(row[1])
	w.put_u8(medal)
	w.put_u8(done)
	w.put_u8(of)


static func read(r: StreamPeerBuffer) -> JobOffer:
	var o := JobOffer.new()
	o.id = r.get_u8()
	o.group = r.get_u8()
	o.wants = r.get_u8()
	o.title = Protocol.get_text(r)
	o.about = Protocol.get_text(r)
	o.pays = Protocol.get_text(r)
	o.place = Protocol.get_v3(r)
	o.reach = r.get_float()
	var how := r.get_u8()
	o.anywhere = how & 1 != 0
	o.always = how & 2 != 0
	o.least = r.get_u8()
	o.most = r.get_u8()
	o.unit = r.get_u8()
	for k in r.get_u8():
		o.goals.append(r.get_u32())
	for k in r.get_u8():
		var who := Protocol.get_text(r)
		o.best.append([who, r.get_u32()])
	o.medal = r.get_u8()
	o.done = r.get_u8()
	o.of = r.get_u8()
	return o


## Whether less of it is better.
func less() -> bool:
	return goals.size() == 3 and goals[2] < goals[0]


func beats(a: int, b: int) -> bool:
	return a < b if less() else a > b


## 0 for none, 3 for gold.
func medal_for(score: int) -> int:
	var got := 0
	for k in goals.size():
		if score == goals[k] or beats(score, goals[k]):
			got = k + 1
	return got


func says(score: int) -> String:
	return text_of(unit, score)


static func text_of(what: int, score: int) -> String:
	match what:
		TIME:
			return "%d:%05.2f" % [score / 60000, (score % 60000) / 1000.0]
		POINTS:
			return "%d points" % score
		FEET:
			return "%d ft" % score
	return ""


## What to sit in, in words.
func needs() -> String:
	return ["", "a car", "a boat", "a plane", "a helicopter", ""][wants]


## Whether somebody can begin with what they sit in; -1 is for nothing.
static func fits(what: int, model: int) -> bool:
	match what:
		CAR:
			return model >= 0 and not CarDB.is_craft(model)
		BOAT:
			return model >= 0 and CarDB.KIND[model] == CarDB.BOAT
		PLANE:
			return model >= 0 and AirDB.wings(model)
		HELI:
			return model >= 0 and AirDB.is_air(model) and not AirDB.wings(model)
		ON_FOOT:
			return model < 0
	return true
