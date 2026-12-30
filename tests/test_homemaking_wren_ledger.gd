extends "res://tests/sandboxed_test.gd"
## The optional wren uses the same garden command and save validation as the
## cottage. All fixtures stay in memory, including the failed-write fixture.
const G := preload("res://features/hollow/glen/garden.gd")
const R := preload("res://features/hollow/glen/record.gd")
const W := preload("res://features/hollow/homemaking/wren_ledger.gd")
const M := G.MAKE
const VERB := "set_bark_wren"

class FailedRecord extends "res://features/hollow/glen/record.gd":
	var attempted: Dictionary = {}

	func sync() -> bool:
		return true

	func owns() -> bool:
		return true

	func _secure_time() -> bool:
		_clock_minute = state.minute
		return true

	func save_now() -> bool:
		attempted = state.duplicate(true)
		return false


var failures := 0


func _check(ok: bool, label: String) -> void:
	if ok:
		print("PASS ", label)
	else:
		failures += 1
		push_error(label)


func _arg(perch: String, revision: Variant) -> Dictionary:
	return {"perch":perch,"revision":revision}


func _round_trip(d: Dictionary) -> bool:
	var decoded: Variant = JSON.parse_string(JSON.stringify(d))
	return decoded is Dictionary and R.valid(d) and R.valid(decoded) and R.normalize(decoded) == d


func _reject(d: Dictionary, site: int, arg: Variant) -> bool:
	var original := d.duplicate(true)
	var direct := d.duplicate(true)
	return G.apply(d,VERB,site,arg) == "" and d == original \
		and W.apply(direct,site,arg) == "" and direct == original


func _home(with_supplies: bool) -> Dictionary:
	var d := G.new_garden(60*8)
	G.apply(d,"arrive")
	G.apply(d,"design",0,M.choice(d))
	for i in 3:
		G.apply(d,"gather_patch",i)
	G.apply(d,"put_down",0)
	G.apply(d,"start_home",0,"own")
	G.apply(d,"fit_home",0,1)
	G.apply(d,"fit_home",0,2)
	if with_supplies:
		G.advance(d,d.minute+maxi(M.GROW[0],M.GROW[1]))
		G.apply(d,"gather_patch",0)
		G.apply(d,"gather_patch",1)
	return d


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var early := G.new_garden(60*8)
	_check(_round_trip(early) and W.valid(early.house) and W.perch(early.house) == "" \
		and W.revision(early.house) == 0, "An unmade legacy cottage needs no wren entry")
	_check(_reject(early,0,_arg("left",0)), "An unvisited, unbuilt garden cannot place a wren")
	var legacy := early.duplicate(true)
	legacy.erase("house")
	_check(_round_trip(legacy), "A save from before the cottage still validates")

	var empty := _home(false)
	_check(empty.house.built == M.STAGES and _round_trip(empty), "Build the cottage through the garden commands")
	_check(_reject(empty,0,_arg("left",0)), "No materials means no placement or debit")
	var d := _home(true)
	_check(d.house.stock == [1,1,0] and W.supplied(d.house) and _round_trip(d), "One moss and one bark are ready")
	for i in 2:
		var missing := d.duplicate(true)
		missing.house.stock[i] = 0
		_check(not W.supplied(missing.house) and _reject(missing,0,_arg("right",0)), "Require each material %s" % i)
	var unfinished := d.duplicate(true)
	unfinished.house.built = 2
	_check(_reject(unfinished,0,_arg("left",0)), "The cottage must be finished")
	_check(_reject(d,-1,_arg("left",0)) and _reject(d,1,_arg("left",0)) \
		and _reject(d,2,_arg("left",0)), "Only the current cottage site can accept a choice")
	_check(_reject(d,0,_arg("packed",0)), "An unmade bird cannot be packed")

	for bad: Variant in [null,"left",[],{}, {"perch":"left"}, {"revision":0}, \
			{"perch":"left","revision":0,"extra":true}, _arg("middle",0), \
			{"perch":false,"revision":0}, _arg("left",false), _arg("left","0"), \
			_arg("left",0.5), _arg("left",-1), _arg("left",1), _arg("left",INF), _arg("left",NAN)]:
		_check(_reject(d,0,bad), "Malformed or stale request is refused %s" % [bad])

	var occupied := []
	var bundle := d.duplicate(true)
	bundle.house.carry = true
	occupied.append(bundle)
	var pot := d.duplicate(true)
	pot.habitat.moving = 0
	occupied.append(pot)
	var tray := d.duplicate(true)
	tray.ferry.tray.append({"tag":9})
	occupied.append(tray)
	var board := d.duplicate(true)
	board.river.board = 0
	occupied.append(board)
	for i in occupied.size():
		_check(not W.hands_free(occupied[i]) and _reject(occupied[i],0,_arg("left",0)), "Occupied hands %s" % i)
	var pollen := d.duplicate(true)
	pollen.habitat.carry = "0000"
	_check(W.hands_free(pollen), "Pollen is not a carried object")

	# A direct call and the real garden route produce the same candidate.
	var expected := d.duplicate(true)
	expected.house.stock = [0,0,0]
	expected.house.bark_wren = _arg("left",1)
	var direct := d.duplicate(true)
	var direct_line := W.apply(direct,0,_arg("left",0.0))
	var line := G.apply(d,VERB,0,_arg("left",0.0))
	_check(not line.is_empty() and line == direct_line and d == expected and direct == expected, \
		"First placement bills exactly once and changes no other field")
	_check(W.perch(d.house) == "left" and W.revision(d.house) == 1 and _round_trip(d), \
		"The first perch survives JSON and the real record validator")
	_check(_reject(d,0,_arg("left",0)) and _reject(d,0,_arg("left",1)) \
		and _reject(d,0,_arg("right",0)), "Repeated, same-perch and stale requests are refused")

	var after_make := d.duplicate(true)
	var failed := FailedRecord.new()
	failed.state = d.duplicate(true)
	_check(failed.commit(VERB,0,_arg("right",1)) == "" and failed.state == after_make \
		and failed.attempted.house.bark_wren == _arg("right",2), \
		"A failed record write restores the last committed state")
	var failed_first := FailedRecord.new()
	failed_first.state = _home(true)
	var before_failed := failed_first.state.duplicate(true)
	_check(failed_first.commit(VERB,0,_arg("right",0)) == "" and failed_first.state == before_failed \
		and failed_first.attempted.house.stock == [0,0,0], "A failed first write restores the materials")

	_check(not G.apply(d,"move_home",1).is_empty() and d.house.site == 1 \
		and d.house.bark_wren == _arg("left",1) and _round_trip(d), "The wren travels with the cottage")
	_check(_reject(d,0,_arg("right",1)), "A choice from the old site cannot move the bird")
	var plan := M.choice(d)
	plan.turn = -2
	plan.roof = 2
	_check(not G.apply(d,"design",1,plan).is_empty() and d.house.bark_wren == _arg("left",1) \
		and _round_trip(d), "Remodelling keeps the same wren and revision")
	for step: Dictionary in [_arg("right",1),_arg("packed",2),_arg("left",3)]:
		var before := d.duplicate(true)
		var changed := G.apply(d,VERB,1,step)
		before.house.bark_wren = _arg(step.perch,int(step.revision)+1)
		_check(not changed.is_empty() and d == before and _round_trip(d), \
			"Move, pack and set out without another bill %s" % step.perch)
		_check(_reject(d,1,step), "A repeated request cannot change the next revision %s" % step.perch)
		var decoded: Dictionary = JSON.parse_string(JSON.stringify(d))
		d = R.normalize(decoded)
	_check(d.house.stock == [0,0,0] and W.revision(d.house) == 4, "The bill remains paid once after reloads")

	for bad: Variant in [null,{},"left", {"perch":"left"}, {"perch":"other","revision":1}, \
			_arg("left",0),_arg("left",-1),_arg("left",true),_arg("left","1"), \
			_arg("left",1.5),_arg("packed",1),_arg("left",W.MAX_REV+1), \
			{"perch":"left","revision":1,"extra":0}]:
		var corrupt := d.duplicate(true)
		corrupt.house.bark_wren = bad
		_check(not W.valid(corrupt.house) and not R.valid(corrupt) \
			and _reject(corrupt,1,_arg("right",4)), "Corrupt wren saves are refused %s" % [bad])
	var unbuilt: Dictionary = d.house.duplicate(true)
	unbuilt.built = 2
	_check(not W.valid(unbuilt), "A saved wren cannot precede cottage completion")
	var maximum := d.duplicate(true)
	maximum.house.bark_wren.revision = W.MAX_REV
	_check(W.valid(maximum.house) and _reject(maximum,1,_arg("right",W.MAX_REV)), \
		"A revision cannot overflow the JSON safe integer range")
	quit(1 if failures else 0)
