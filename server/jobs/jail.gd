class_name Jail
extends Job
## Under arrest. One sits in a cell of the police station for a minute, without weapons, or
## pays to leave at once. Friends can get one out sooner: the lock on the door does not take
## many bullets.

const LASTS := 60.0
const BAIL: Array[int] = [100, 150, 300] ## by the stars one had
const INSIDE := 2.2 ## metres from the middle of the cell that are still in it

var station := 0
var cell := 0
var pane := 0 ## its door
var bail := 0
var until := 0


## In goes whoever was arrested.
static func lock_up(on: GameServer, p: ServerPlayer, s: int, stars: int) -> void:
	var plan := on.plan
	var r := on.custody.rooms[s]
	var doors := PackedInt32Array()
	for n in range(plan.room_panes[r], plan.room_panes[r + 1]):
		if plan.pane_kind(n) == Rooms.CELL:
			doors.append(n)
	var sits: Array[int] = [0, 0]
	for job in on.jobs.running:
		if job is Jail and (job as Jail).station == s:
			sits[(job as Jail).cell] += 1
	var who: Array[ServerPlayer] = [p]
	var j := Jail.new(on.jobs, null, who)
	j.station = s
	j.cell = 0 if sits[0] <= sits[1] else 1
	j.pane = doors[j.cell]
	j.bail = BAIL[clampi(stars, 0, 2)]
	on.mend_pane(j.pane)
	var at := plan.room_plan(r).cells[j.cell]
	var way := plan.room_yaw(r)
	on.put_down(p, plan.in_room(r, Vector3(at.x, 0.05, at.y)), Vector3.ZERO, way, false)
	var st := p.body.st
	st.grounded = true
	st.health = maxi(st.health, 60)
	p.had = st.owned
	st.owned = 1
	st.slot = WeaponDB.FISTS
	p.heat = 0.0
	on.jobs.begin(j)


func start() -> void:
	until = seconds(LASTS)


func step(_dt: float) -> void:
	for p in who.duplicate():
		if not game.plan.pane_whole(pane):
			_give_back(p)
			leave(p)
			game.police.charge(p, 38.0, 2)
			office.result(p, Protocol.NOTE_GOOD, "You are out", "Now get away from here.")
		elif game.tick >= until:
			_let_go(p)


## By the front door.
func _let_go(p: ServerPlayer) -> void:
	_give_back(p)
	leave(p)
	game._spawn(p, PackedVector3Array([game.custody.door(station)]))
	p.body.st.yaw = game.plan.room_yaw(game.custody.rooms[station])
	p.near.clear()


static func _give_back(p: ServerPlayer) -> void:
	if p.had != 0:
		p.body.st.owned |= p.had
		p.had = 0


func press(p: ServerPlayer) -> bool:
	if p.cash < bail:
		game.note(p, Protocol.NOTE_BAD, "That is %s more than you have." % Money.text(bail - p.cash))
		return true
	p.cash -= bail
	_let_go(p)
	return true


func task(p: ServerPlayer) -> JobTask:
	var t := JobTask.new()
	t.title = "Under arrest"
	t.text = "They let you go when the time is up."
	if p.crew.size() > 1 or game.players.size() > 1:
		t.text += " A friend can get you out sooner: the lock on the door does not take many bullets."
	t.clock = JobTask.DOWN
	t.tick = until
	if p.cash >= bail:
		t.key = "pay %s and leave now" % Money.text(bail)
	return t


func died(p: ServerPlayer) -> void:
	_give_back(p)
	leave(p)


## There is no giving up on this.
func quit(p: ServerPlayer) -> void:
	game.note(p, Protocol.NOTE_PLAIN, "Not before the time is up.")


func gone(p: ServerPlayer) -> void:
	_give_back(p)
	leave(p)


func end() -> void:
	for p in who:
		_give_back(p)
