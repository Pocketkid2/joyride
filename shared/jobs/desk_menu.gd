class_name DeskMenu
extends RefCounted
## What the server offers somebody at one of the Desks: a title, a line of text and a row
## for each thing that can be done. One is picked by its number.

const CLOSED := 255 ## in place of how many rows there are: whatever is open is to be closed


class Row:
	var code := 0
	var says := ""
	var right := "" ## what it costs, or why it cannot be had
	var on := true


var title := ""
var note := ""
var rows: Array[Row] = []


func row(code: int, says: String, right := "", on := true) -> void:
	var r := Row.new()
	r.code = code
	r.says = says
	r.right = right
	r.on = on
	rows.append(r)


func write(w: StreamPeerBuffer) -> void:
	w.put_u8(rows.size())
	w.put_utf8_string(title)
	w.put_utf8_string(note)
	for r in rows:
		w.put_u16(r.code)
		w.put_u8(int(r.on))
		w.put_utf8_string(r.says)
		w.put_utf8_string(r.right)


## Null if there is none any more.
static func read(r: StreamPeerBuffer) -> DeskMenu:
	var n := r.get_u8()
	if n == CLOSED:
		return null
	var m := DeskMenu.new()
	m.title = Protocol.get_text(r)
	m.note = Protocol.get_text(r)
	for k in n:
		var code := r.get_u16()
		var on := r.get_u8() == 1
		var says := Protocol.get_text(r)
		m.row(code, says, Protocol.get_text(r), on)
	return m
