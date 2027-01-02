class_name Ledger
extends RefCounted
## What people own, kept between visits. A copy of the game is known by the hash of
## a word it made up for itself, so the file is of no use to whoever reads it.

static var path := "user://ledger.json"

var _rows := {}
var _dirty := false


func _init() -> void:
	if FileAccess.file_exists(path):
		var got: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if got is Dictionary:
			_rows = got


func load_into(p: ServerPlayer) -> bool:
	var row: Variant = _rows.get(p.token)
	if not (row is Dictionary):
		return false
	p.cash = clampi(int(row.get("cash", 0)), 0, 100000000)
	p.body.st.owned = int(row.get("owned", 1)) & (1 << WeaponDB.COUNT) - 1 | 1
	var ammo: Variant = row.get("ammo", [])
	if ammo is Array: # what was stored before there were more weapons is shorter
		for k in mini(ammo.size(), WeaponDB.COUNT):
			if p.body.st.owned & (1 << k) and WeaponDB.eats(k):
				p.body.st.spare[k] = clampi(int(ammo[k]), 0, 999)
	p.body.chosen = clampi(int(row.get("wears", 0)), 0, (1 << 34) - 1)
	var medals: Variant = row.get("medals", {})
	if medals is Dictionary:
		for key: Variant in medals:
			p.medals[str(key)] = clampi(int(medals[key]), 0, 3)
	p.jumps = int(row.get("jumps", 0))
	p.bridges = int(row.get("bridges", 0))
	p.places = int(row.get("places", 0)) & 7
	Fleet.from_row(p, row.get("fleet", []))
	return true


## Whether they have earned, spent or bought something since they were last stored.
func is_news(p: ServerPlayer) -> bool:
	var row: Variant = _rows.get(p.token)
	return p.token != "" and (row == null or int(row.get("cash", 0)) != p.cash or int(row.get("owned", 0)) != p.owned() or int(row.get("wears", 0)) != p.clothes() or int(row.get("places", 0)) != p.places or row.get("fleet", []) != Fleet.to_row(p) or row.get("homes", []) != Estate.to_row(p))


## Calls that with the token, the name and the row of each home that anybody has.
func each_home(what: Callable) -> void:
	for token: String in _rows:
		var row: Variant = _rows[token]
		if row is Dictionary and row.get("homes") is Array:
			for h: Variant in row.homes:
				what.call(token, str(row.get("name", "")).left(20), h)


func store(p: ServerPlayer) -> void:
	if p.token == "":
		return
	var ammo: Array = []
	for k in WeaponDB.COUNT:
		ammo.append(p.body.st.spare[k] + p.body.st.mag[k])
	_rows[p.token] = {"name": p.name, "cash": p.cash, "owned": p.owned(), "ammo": ammo, "wears": p.clothes(),
			"medals": p.medals.duplicate(), "jumps": p.jumps, "bridges": p.bridges, "places": p.places, "fleet": Fleet.to_row(p), "homes": Estate.to_row(p)}
	_dirty = true


## Written beside the old one first, so that a crash never leaves half a file.
func save() -> void:
	if not _dirty:
		return
	_dirty = false
	var f := FileAccess.open(path + ".new", FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify(_rows))
	f.close()
	DirAccess.rename_absolute(path + ".new", path)
