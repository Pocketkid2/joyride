class_name JobTask
extends RefCounted
## What somebody who is at a job has to do next: a line or two of text, a clock, and the
## places that matter. The server makes one for each of them, and sends it when it changes.

enum { NO_CLOCK, DOWN, UP, COUNT } ## the time that is left, the time it has taken, and three, two, one
## GO is a place to get to, GATE one to drive through and HOOP one to fly through. TARGET lies
## on the ground, AREA only on the map. THING moves, FOE is a danger, and BUYER is for whoever
## keeps it all to themselves.
enum { GO, GATE, HOOP, TARGET, AREA, THING, FOE, FRIEND, BUYER }


class Mark:
	var kind := GO
	var at := Vector3.ZERO
	var reach := 4.0
	var eid := 0 ## what it moves along with
	var dir := Vector3.ZERO ## which way one flies through
	var faint := false ## the one after the next
	var says := ""


var offer := 0
var free := false ## one can go shopping meanwhile, or see to one's cars
var title := ""
var text := ""
var key := "" ## what the key that takes and drops things would do right now
var clock := NO_CLOCK
var tick := 0 ## when that ends, or when it began
var done := 0
var of := 0
var pay := 0
var place := 0 ## in a race, and out of how many
var among := 0
var marks: Array[Mark] = []
var with := PackedInt32Array() ## the numbers of those who are at it together with whom this is for


func mark(kind: int, at: Vector3, reach := 4.0, says := "") -> Mark:
	var m := Mark.new()
	m.kind = kind
	m.at = at
	m.reach = reach
	m.says = says
	marks.append(m)
	return m


## With something that moves. Its place is only for whoever is too far off to see it.
func thing(e: Ent, says := "", kind := THING) -> Mark:
	var m := mark(kind, (e.pos / 8.0).round() * 8.0, 3.0, says)
	m.eid = e.eid
	return m


func write(w: StreamPeerBuffer) -> void:
	w.put_u8(offer)
	w.put_u8(int(free))
	w.put_utf8_string(title)
	w.put_utf8_string(text)
	w.put_utf8_string(key)
	w.put_u8(clock)
	w.put_u32(tick)
	w.put_u8(done)
	w.put_u8(of)
	w.put_u32(pay)
	w.put_u8(place)
	w.put_u8(among)
	w.put_u8(with.size())
	for eid in with:
		w.put_u16(eid)
	w.put_u8(marks.size())
	for m in marks:
		w.put_u8(m.kind | (128 if m.faint else 0))
		Protocol.put_v3(w, m.at)
		w.put_float(m.reach)
		w.put_u16(m.eid)
		Protocol.put_dir(w, m.dir)
		w.put_utf8_string(m.says)


static func read(r: StreamPeerBuffer) -> JobTask:
	var t := JobTask.new()
	t.offer = r.get_u8()
	t.free = r.get_u8() == 1
	t.title = Protocol.get_text(r)
	t.text = Protocol.get_text(r)
	t.key = Protocol.get_text(r)
	t.clock = r.get_u8()
	t.tick = r.get_u32()
	t.done = r.get_u8()
	t.of = r.get_u8()
	t.pay = r.get_u32()
	t.place = r.get_u8()
	t.among = r.get_u8()
	for k in r.get_u8():
		t.with.append(r.get_u16())
	for k in r.get_u8():
		var m := Mark.new()
		var what := r.get_u8()
		m.kind = what & 127
		m.faint = what & 128 != 0
		m.at = Protocol.get_v3(r)
		m.reach = r.get_float()
		m.eid = r.get_u16()
		m.dir = Protocol.get_dir(r)
		m.says = Protocol.get_text(r)
		t.marks.append(m)
	return t


## Where the way leads, or null.
func goal() -> Mark:
	for m in marks:
		if m.kind not in [FOE, FRIEND, BUYER]:
			return m
	return null
