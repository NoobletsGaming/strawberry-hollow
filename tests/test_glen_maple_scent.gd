extends "res://tests/sandboxed_test.gd"
## Pure command and save proofs. The host's contact animation is tested apart.
const G := preload("res://features/hollow/glen/garden.gd")
const REC := preload("res://features/hollow/glen/record.gd")
const S := preload("res://features/hollow/glen/copselane/scent.gd")

var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, label: String) -> bool:
	if not ok:
		failures += 1
		push_error(label)
	return ok

func _reject(d: Dictionary, verb: String, lane: int, arg: Variant) -> bool:
	var before := d.duplicate(true)
	return S.apply(d, verb, lane, arg).is_empty() and d == before

func _time(d: Dictionary, minute: int) -> bool:
	return G.advance(d, minute) and int(d.minute) == minute

func _saved(d: Dictionary) -> bool:
	var json: Dictionary = JSON.parse_string(JSON.stringify(d))
	return S.valid(d) and S.valid(json) and REC.valid(d) and REC.valid(json) and REC.normalize(json) == d

func _east(held_board := false, bark_first := false) -> Dictionary:
	var d := G.new_garden(480)
	G.apply(d, "arrive")
	for action: String in ["tickle", "mend", "brush", "mend", "reach_stream"]:
		if not _check(not G.apply(d, action, 6 if action == "tickle" else -1).is_empty(), "Prepare " + action):
			return {}
	if bark_first:
		if not _check(not G.apply(d, "gather_patch", 1).is_empty() \
			and not G.apply(d, "build_crossing", -1, "bark").is_empty() \
			and not G.apply(d, "reach_east").is_empty(), "Cross the bark bridge"):
			return {}
		return d
	if held_board:
		G.apply(d, "lift_board")
	if not _check(not G.apply(d, "meet_cress").is_empty() \
			and not G.apply(d, "grow_crossing", -1, "1111").is_empty() \
			and not G.apply(d, "reach_east").is_empty(), "Cross the living bridge"):
		return {}
	return d

func _run() -> void:
	var d := _east()
	if d.is_empty():
		quit(1)
		return
	var legacy := d.duplicate(true)
	legacy.erase("rain")
	_check(S.valid(legacy) and not S.seen(legacy) and not S.today(legacy) \
		and S.first(legacy).is_empty() and S.current(legacy).is_empty(), "Old saves need no rain or maple record")
	_check(not S.seen(d) and not S.awake(d) and not S.eligible(d, "0000") \
		and not d.has(S.KEY), "Walking east alone creates nothing")
	_check(_reject(d, "maple_scent", 0, "0000") and _reject(d, "maple_look", 0, "") \
		and _reject(d, "maple_look", -1, false), "No premature scent or malformed look")
	var before := d.duplicate(true)
	_check(not S.apply(d, "maple_look", -1, "").is_empty() and S.seen(d) and _saved(d), "A real look makes one record")
	var without := d.duplicate(true)
	without.erase(S.KEY)
	_check(without == before and S.first(d).is_empty() and not S.today(d), "Looking changes only the optional record")
	_check(_reject(d, "maple_look", -1, ""), "A second look grants nothing")
	_check(_time(d, 18*60-1) and not S.awake(d) and _reject(d, "maple_scent", S.side(d), "0000"), "17:59 is too early")
	_check(_time(d, 18*60) and S.awake(d) and S.eligible(d, "0000"), "18:00 opens the evening")
	var home := S.side(d)
	_check(home == 1 and S.side(JSON.parse_string(JSON.stringify(d))) == home,
		"The first evening has one stable leaf, including after JSON reload")
	_check(_reject(d, "maple_scent", 1-home, "0000"), "The other leaf cannot receive a scent")
	var bad_side := d.duplicate(true)
	bad_side.river.east = int(d.minute) + 1
	_check(S.side(bad_side) == -1, "A future arrival has no valid leaf")
	bad_side.river.east = false
	_check(S.side(bad_side) == -1, "A malformed arrival has no valid leaf")
	for bad: Variant in [null, false, 1111, "", "9999", "2222", ["0000"], {"code":"0000"}]:
		_check(_reject(d, "maple_scent", home, bad), "Reject an unowned or malformed packet " + str(bad))
	_check(_reject(d, "maple_scent", -1, "0000") and _reject(d, "maple_scent", 2, "0000"), "Only two leaf edges")
	var direct := d.duplicate(true)
	direct.erase(S.KEY)
	_check(_reject(direct, "maple_look", -1, ""), "Dusk cannot make a daylight discovery")
	var false_track := direct.duplicate(true)
	false_track[S.KEY] = {"look":direct.minute,"first":{},"current":{}}
	_check(not S.valid(false_track) and not S.seen(false_track), "Reject a forged daylight pin at night")
	_check(not S.apply(direct, "maple_scent", S.side(direct), "1111").is_empty() and S.seen(direct) \
		and direct[S.KEY].look == -1 and _saved(direct), "A first dusk sniff needs no earlier look")
	_check(_reject(direct, "maple_look", -1, ""), "A first sniff already witnessed the leaves")
	# A later bark bridge and a subsequent regrowth harvest must not rewrite
	# the route or invalidate a memory made on the original living bridge.
	var regrown := direct.duplicate(true)
	var old_nose := S.first(regrown)
	_check(_time(regrown, 2*1440) and not G.apply(regrown, "gather_patch", 1).is_empty() \
		and not G.apply(regrown, "build_crossing", -1, "bark").is_empty(), "Build the other crossing after the first sniff")
	_check(_time(regrown, int(regrown.minute) + G.MAKE.GROW[1]) \
		and not G.apply(regrown, "gather_patch", 1).is_empty(), "Harvest the regrown bark again")
	_check(regrown.house.cut[1] > regrown.river.timber and regrown.river.timber > old_nose.minute \
		and S.first(regrown) == old_nose and _saved(regrown), "The latest harvest cannot invalidate the earlier scent")
	var future_cut := regrown.duplicate(true)
	future_cut.house.cut[1] = future_cut.minute + 1
	_check(not S.valid(future_cut), "A future harvest is still invalid")
	var bark := _east(false, true)
	if not bark.is_empty():
		_check(_time(bark, 1080) and not S.apply(bark, "maple_scent", S.side(bark), "0000").is_empty(),
			"Smell a flower after the first bark crossing")
		var bark_nose := S.first(bark)
		_check(_time(bark, 480 + G.MAKE.GROW[1]) and not G.apply(bark, "gather_patch", 1).is_empty() \
			and bark.house.cut[1] > bark_nose.minute and S.first(bark) == bark_nose and _saved(bark),
			"A regrown first-crossing bark patch retains the old nose record")
	var contact_at: int = d.minute
	before = d.duplicate(true)
	_check(not S.apply(d, "maple_scent", home, "0000").is_empty() and S.today(d) and _saved(d), "Commit on nose contact")
	without = d.duplicate(true)
	without.erase(S.KEY)
	before.erase(S.KEY)
	_check(without == before, "No inventory, line, plant or clock changes")
	var first: Dictionary = S.first(d)
	_check(first == {"code":"0000", "minute":contact_at} and S.current(d) == first, "First and current agree")
	var copy := S.first(d)
	copy.code = "1111"
	_check(S.first(d) == first and _reject(d, "maple_scent", 1, "1111"), "No alias or second contact today")
	_check(_time(d, 1439) and S.awake(d) and S.today(d), "23:59 still belongs to this evening")
	_check(_time(d, 1440) and not S.awake(d) and not S.today(d) and _reject(d, "maple_scent", 1, "1111"),
		"Midnight starts a new day without waking the visitor")
	_check(_time(d, 1440+18*60) and S.eligible(d, "1111"), "A later evening permits a different scent")
	_check(S.side(d) == 0 and _reject(d, "maple_scent", 1-S.side(d), "1111"),
		"The next day's other leaf rejects contact")
	_check(not S.apply(d, "maple_scent", S.side(d), "1111").is_empty() and S.first(d) == first \
		and S.current(d) == {"code":"1111", "minute":1440+18*60} and _saved(d), "First remains unchanged after a new day")
	_check(_reject(d, "maple_scent", 0, "0000"), "A second contact on the new day is refused")
	var invalid: Array = [null, false, {}, {"look":true,"first":{},"current":{}},
		{"look":-2,"first":{},"current":{}}, {"look":.5,"first":{},"current":{}},
		{"look":int(d.minute)+1,"first":{},"current":{}}, {"look":-1,"first":{},"current":{}},
		{"look":-1,"first":{"code":"0000","minute":false},"current":{}},
		{"look":-1,"first":{"code":"0000","minute":1079},"current":{"code":"0000","minute":1079}},
		{"look":-1,"first":{"code":"2222","minute":1080},"current":{"code":"2222","minute":1080}},
		{"look":-1,"first":{"code":"0000","minute":1080},"current":{"code":"1111","minute":1080}},
		{"look":-1,"first":{"code":"0000","minute":1080},"current":{"code":"0000","minute":1081}},
		{"look":-1,"first":{"code":"0000","minute":1080},"current":{"code":"0000","minute":1079}},
		{"look":-1,"first":{"code":"0000","minute":1080},"current":{"code":"0000","minute":2521}},
		{"look":1081,"first":{"code":"0000","minute":1080},"current":{"code":"0000","minute":1080}}]
	for bad: Variant in invalid:
		var broken := d.duplicate(true)
		broken[S.KEY] = bad
		_check(not S.valid(broken) and _reject(broken, "maple_scent", 0, "0000"), "Reject damaged proof " + str(bad))
	var held := _east(true)
	if not held.is_empty():
		_time(held, 1080)
		_check(_reject(held, "maple_look", -1, "") and _reject(held, "maple_scent", S.side(held), "0000"), "A bridge board occupies both hands")
		G.apply(held, "rack_board")
		_check(S.eligible(held, "0000"), "Putting the board down frees the hands")
	for item: String in ["house", "ferry", "river"]:
		var blocked := direct.duplicate(true)
		blocked.erase(S.KEY)
		if item == "house":
			blocked.house.carry = true
		elif item == "ferry":
			blocked.ferry.tray = [{}]
		else:
			blocked.river.living = -1
			blocked.river.line = ""
		_check(_reject(blocked, "maple_scent", S.side(blocked), "0000") and _reject(blocked, "maple_look", -1, ""),
			"No contact with occupied hands or a broken crossing " + item)
	var crossed := d.duplicate(true)
	crossed.lines["0100"] = {"mother":"0000", "donor":"1111", "locus":1, "day":3}
	_check(not S.eligible(crossed, "0100"), "A future cross is not available")
	var forged := crossed.duplicate(true)
	forged[S.KEY].current = {"code":"0100", "minute":2520}
	_check(not S.valid(forged), "A proof cannot borrow a future cross")
	_check(_time(crossed, 3*1440+1080) and S.eligible(crossed, "0100") \
		and not S.apply(crossed, "maple_scent", S.side(crossed), "0100").is_empty() and _saved(crossed), "A real later cross can be shared")
	for patch: Dictionary in [{"day":true}, {"day":-1}, {"day":.5}, {"mother":"0100"}, {"donor":"9999"}, {"locus":true}]:
		var damaged := crossed.duplicate(true)
		damaged.lines["0100"].merge(patch, true)
		_check(not S.valid(damaged), "Reject malformed ancestry " + str(patch))
	print("MAPLE SCENT ", "PASS" if failures == 0 else "FAIL")
	quit(1 if failures else 0)
