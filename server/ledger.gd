class_name Ledger
extends RefCounted
## What people own, kept between visits. A copy of the game is known by the hash of
## a word it made up for itself, so the file is of no use to whoever reads it.

static var path := "user://ledger.json"

## Where the bridges are that one can fly under, see Stunts. Which one it was is written down as
## a place, since a new map may have more of them in between.
static var decks: PackedVector2Array = []
## And where they were when only their numbers were written down.
const OLD_DECKS: Array[Vector2] = [Vector2(-3095, -1334), Vector2(-3010, -1612), Vector2(347, -370), Vector2(-1216, 3434), Vector2(-3808, 2710),
		Vector2(-3796, -1380), Vector2(-2946, -2731), Vector2(-2355, -3328), Vector2(-1145, 2892), Vector2(-1817, -1612), Vector2(441, -781),
		Vector2(674, -401), Vector2(-934, 2249)]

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
	p.bridges = _bits_of(row)
	p.places = int(row.get("places", 0)) & 7
	p.secret = bool(row.get("secret", false))
	Fleet.from_row(p, row.get("fleet", []))
	return true


static func _bits_of(row: Dictionary) -> int:
	var at: PackedVector2Array = []
	var under: Variant = row.get("under")
	if under is Array:
		for q: Variant in under:
			if q is Array and q.size() == 2:
				at.append(Vector2(float(q[0]), float(q[1])))
	else:
		for k in OLD_DECKS.size():
			if int(row.get("bridges", 0)) >> k & 1:
				at.append(OLD_DECKS[k])
	var bits := 0
	for q in at:
		for k in decks.size():
			if q.distance_to(decks[k]) < 90.0:
				bits |= 1 << k
	return bits


## Whether they have earned, spent or bought something since they were last stored.
func is_news(p: ServerPlayer) -> bool:
	var row: Variant = _rows.get(p.token)
	return p.token != "" and (row == null or int(row.get("cash", 0)) != p.cash or int(row.get("owned", 0)) != p.owned() or int(row.get("wears", 0)) != p.clothes() or int(row.get("places", 0)) != p.places or bool(row.get("secret", false)) != p.secret or row.get("fleet", []) != Fleet.to_row(p) or row.get("homes", []) != Estate.to_row(p))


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
	var under: Array = []
	for k in decks.size():
		if p.bridges >> k & 1:
			under.append([roundi(decks[k].x), roundi(decks[k].y)])
	_rows[p.token] = {"name": p.name, "cash": p.cash, "owned": p.owned(), "ammo": ammo, "wears": p.clothes(),
			"medals": p.medals.duplicate(), "jumps": p.jumps, "under": under, "places": p.places, "secret": p.secret, "fleet": Fleet.to_row(p), "homes": Estate.to_row(p)}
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
