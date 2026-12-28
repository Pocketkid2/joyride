class_name Records
extends RefCounted
## The best that anybody has done on this server, a few for each challenge, kept on the disk.

static var path := "user://records.json"

var _rows := {} ## the key of an offer -> [[name, how good, whose], ...], the best first
var _keeps := true


func _init(keeps: bool) -> void:
	_keeps = keeps
	if keeps and FileAccess.file_exists(path):
		var got: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if got is Dictionary:
			_rows = got


func fill(o: Offer) -> void:
	o.best.clear()
	var rows: Variant = _rows.get(o.key, [])
	if rows is Array:
		for row: Variant in rows:
			if row is Array and row.size() == 3 and o.best.size() < JobOffer.BEST:
				o.best.append([str(row[0]), maxi(int(row[1]), 0)])


## Each has one row, their best. Gives back which place that is now, 1 for the first, or 0
## if it is not among them or no better than before.
func add(o: Offer, p: ServerPlayer, score: int) -> int:
	var rows: Array = _rows.get(o.key, [])
	var whose := p.token if p.token != "" else p.name
	for k in rows.size():
		if rows[k][2] == whose:
			if not o.beats(score, int(rows[k][1])):
				return 0
			rows.remove_at(k)
			break
	var at := 0
	while at < rows.size() and not o.beats(score, int(rows[at][1])):
		at += 1
	if at >= JobOffer.BEST:
		return 0
	rows.insert(at, [p.name, score, whose])
	rows.resize(mini(rows.size(), JobOffer.BEST))
	_rows[o.key] = rows
	fill(o)
	_save()
	return at + 1


func _save() -> void:
	if not _keeps:
		return
	var f := FileAccess.open(path + ".new", FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify(_rows))
	f.close()
	DirAccess.rename_absolute(path + ".new", path)
