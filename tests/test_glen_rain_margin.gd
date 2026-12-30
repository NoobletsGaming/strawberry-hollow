extends "res://tests/test_glen_rain_book.gd"
## The shaped margins take only overflow. Prints remember the first flower
## even when the living bed is replanted. All changes use the adventure book.
const S := W.SILL
const POCKETS := preload("res://features/hollow/glen/rain/marks.gd")

func _shaped(partial := false) -> Dictionary:
	var d := _east()
	for side in 3:
		if not _check_step(d,"rain_find",side):
			return {}
	if partial:
		# One margin is a measure short of full, but both rafts can float.
		if not _check_step(d,"rain_turn",-2) or not _check_step(d,"rain_tip",-2) \
				or not _check_step(d,"rain_bowl") or not _check_step(d,"rain_turn",1) \
				or not _check_step(d,"rain_tip",1):
			return {}
	else:
		if not _check_step(d,"rain_tip",0) or not _check_step(d,"rain_bowl") \
				or not _check_step(d,"rain_tip",0):
			return {}
	for side in 2:
		var cast: int = d.minute
		if not _check_step(d,"rain_launch",side,[side,"0000",0,""]):
			return {}
		if not G.advance(d,cast+W.TOW) or not _check_step(d,"rain_greet",side,cast) \
				or not _check_step(d,"rain_bank",side):
			return {}
	return d

func _run() -> void:
	var early := _east()
	_check(_json(early) and not early.has(S.KEY),"No new page before a seed is planted")
	_check(_reject(early,"sill_sow",0,[0,"1111"]), "No unshaped margin")
	_check_step(early,"rain_find",0)
	_check(_reject(early,"sill_sow",0,[0,"1111"]) and _reject(early,"sill_print",0,[0,"hum"]), \
		"Finding the leaf does not shape a bank")

	var d := _shaped()
	if d.is_empty():
		quit(1)
		return
	_check(d.rain.wet == [6,6] and d.rain.bank[0]>=0 and d.rain.bank[1]>=0 and _json(d), \
		"Both visits and banks are real, saved progress")
	var back := POCKETS.entries(d,"rain_end")
	_check(back[0].verb=="tend_sill" and back[0].site==0
		and POCKETS.entries(d,"rain_pool")[0].verb=="fold_skiff"
		and POCKETS.entries(d,"rain_flow")[0].verb=="fold_skiff",
		"The back step offers planting and the landings keep the paper first")
	var flight := d.duplicate(true)
	if not _check_step(flight,"rain_launch",0,[0,"0000",0,""]):
		quit(1)
		return
	_check(POCKETS.entries(flight,"rain_end")[0].verb=="read_wake" and
		G.advance(flight,flight.minute+W.TOW) and POCKETS.entries(flight,"rain_end")[0].verb=="welcome_skiff",
		"The moving and returning skiff take priority over both pockets")
	var old := d.duplicate(true)
	_check(_json(old) and not old.has(S.KEY), "Old completed watercourse has no extra page")
	for bad: Variant in [null,false,{},[],[0],[0,"2222"],[0,1],["0","1111"],[.5,"1111"],[-1,"1111"],[0,"1111",0]]:
		_check(_reject(d,"sill_sow",0,bad),"Invalid seed selection leaves the page intact")
	_check(_reject(d,"sill_sow",2,[0,"1111"]) and _reject(d,"sill_print",0,[0,"hum"]), \
		"No off-bank planting or empty print")
	var hands := d.duplicate(true)
	if not _check_step(hands,"find_cups") or not _check_step(hands,"pinch_shoot",0,"0000") \
			or not _check_step(hands,"lift_shoot",0):
		quit(1)
		return
	_check(not W.free_hands(hands) and _reject(hands,"sill_sow",0,[0,"1111"]), \
		"Carrying a cutting blocks the margin")
	var load := d.duplicate(true)
	if not _check_step(load,"gather_patch",2):
		quit(1)
		return
	_check(load.house.carry and _reject(load,"sill_sow",0,[0,"1111"]), \
		"A held bundle leaves the seed untouched")
	var board := d.duplicate(true)
	if not _check_step(board,"lift_board"):
		quit(1)
		return
	_check(not W.free_hands(board) and _reject(board,"sill_sow",0,[0,"1111"]), \
		"A held bridge board leaves the seed untouched")
	var assets := [d.last_tag,d.beds.duplicate(true),d.ferry.duplicate(true),d.lines.duplicate(true)]
	if not _check_step(d,"sill_sow",0,[0,"1111"]) or not _check_step(d,"sill_sow",1,[0,"0000"]):
		quit(1)
		return
	_check(assets==[d.last_tag,d.beds,d.ferry,d.lines], "Sowing preserves stock, pots and the seed book")
	_check(S.at(d,0).rev==1 and S.at(d,1).rev==1 and S.at(d,0).wet==-1 \
		and S.at(d,1).wet==-1 and not S.both(d), "Two independent dry seeds")
	_check(not S.ready(d,0) and _reject(d,"sill_print",0,[1,"hum"]) \
		and _reject(d,"sill_sow",0,[0,"0000"]) and _reject(d,"sill_sow",0,[1,"1111"]), \
		"No print before rain, no stale or identical replacement")

	# An ordinary pour only waters the receiving margin. Test both detents
	# and the moss bridge from the same saved state.
	var directed := d.duplicate(true)
	if not _check_step(directed,"rain_turn",-2) or not _check_step(directed,"rain_bowl") \
			or not _check_step(directed,"rain_tip",-2):
		quit(1)
		return
	_check(S.at(directed,0).wet==directed.minute and S.at(directed,1).wet==-1 \
		and directed.rain.wet==[6,6], "Left overflow only, no new water or extra pot")
	var bridged := d.duplicate(true)
	if not _check_step(bridged,"rain_moss") or not _check_step(bridged,"rain_turn",-2) \
			or not _check_step(bridged,"rain_bowl"):
		quit(1)
		return
	var snapshot := bridged.duplicate(true)
	_check(S.spills(bridged,W.split(-2,true),W.DEEP)==[5,1] and bridged==snapshot, \
		"Preview sees the moss spill without changing the ledger")
	var candidate := bridged.duplicate(true)
	_check(S.water(candidate,W.split(-2,true),W.DEEP)==3 and not R.valid(candidate) \
		and bridged==snapshot and _json(bridged), "Discard an uncommitted spill without changing the saved page")
	if not _check_step(bridged,"rain_tip",-2):
		quit(1)
		return
	_check(S.at(bridged,0).wet==bridged.minute and S.at(bridged,1).wet==bridged.minute \
		and _reject(bridged,"rain_tip",-2), "The ridge waters both once")
	var reversed := d.duplicate(true)
	if not _check_step(reversed,"rain_moss") or not _check_step(reversed,"rain_turn",2) \
			or not _check_step(reversed,"rain_bowl") or not _check_step(reversed,"rain_tip",2):
		quit(1)
		return
	_check(S.at(reversed,0).wet==reversed.minute and S.at(reversed,1).wet==reversed.minute, \
		"The opposite detent carries water across the ridge too")
	var partial := _shaped(true)
	if partial.is_empty():
		quit(1)
		return
	_check(partial.rain.wet==[6,5], "A real crossing can leave one measure of room")
	if not _check_step(partial,"sill_sow",0,[0,"1111"]) or not _check_step(partial,"sill_sow",1,[0,"0000"]) \
			or not _check_step(partial,"rain_bowl") or not _check_step(partial,"rain_turn",-1):
		quit(1)
		return
	_check(S.spills(partial,W.split(-1,false),W.DEEP)==[5,0], "Filling the last measure is not overflow")
	if not _check_step(partial,"rain_tip",-1):
		quit(1)
		return
	_check(S.at(partial,0).wet==partial.minute and S.at(partial,1).wet==-1 \
		and partial.rain.wet==[6,6], "The second bed waits for actual overflow")
	if not _check_step(partial,"rain_bowl") or not _check_step(partial,"rain_turn",2) \
			or not _check_step(partial,"rain_tip",2):
		quit(1)
		return
	_check(S.at(partial,1).wet==partial.minute, "A later pour reaches the other bed")

	var wet: int = bridged.minute
	_check(G.advance(bridged,wet+S.UNFURL-1) and not S.ready(bridged,0) \
		and _reject(bridged,"sill_print",0,[1,"hum"]), "Unfurling takes world minutes")
	_check(G.advance(bridged,wet+S.UNFURL) and S.ready(bridged,0) and S.ready(bridged,1) \
		and _json(bridged), "The hum and morning flower open after rain")
	_check(_reject(bridged,"sill_print",0,[1,"look"]) and _reject(bridged,"sill_print",0,[0,"hum"]) \
		and _reject(bridged,"sill_pollen",0,[1,"hum","1111"]), \
		"Wrong gesture, old revision and wrong brush do not change the bed")
	for bad: Variant in [null,{},[],[1],[1,null],[1,[]],[false,"hum"],[1.5,"hum"],[1,"hum",0]]:
		_check(_reject(bridged,"sill_print",0,bad), "Malformed print request is inert")
	var occupied := bridged.duplicate(true)
	if not _check_step(occupied,"find_cups") or not _check_step(occupied,"pinch_shoot",0,"0000") \
			or not _check_step(occupied,"lift_shoot",0):
		quit(1)
		return
	_check(_reject(occupied,"sill_print",0,[1,"hum"]) and _reject(occupied,"sill_pollen",0,[1,"hum",""]) \
		and _reject(occupied,"rain_bowl",-1), "A ready flower still needs both hands free")
	if not _check_step(bridged,"sill_print",0,[1,"hum"]) \
			or not _check_step(bridged,"sill_print",1,[1,"look"]):
		quit(1)
		return
	_check(POCKETS.entries(bridged,"rain_end")[0].verb=="fold_skiff","The book remembers both flowers without a repeated task")
	var prints: Array = bridged[S.KEY].prints.duplicate(true)
	_check(S.both(bridged) and _reject(bridged,"sill_print",0,[1,"hum"]) \
		and _reject(bridged,"sill_print",1,[1,"look"]), "The first paired prints are unique")
	# Take pollen from a known home flower, then from the margin, and cross
	# it with the home flower. The ordinary cross records both parents.
	if not _check_step(bridged,"pollen",0):
		quit(1)
		return
	_check(bridged.brush=="0000", "The brush holds the home line")
	if not _check_step(bridged,"sill_pollen",0,[1,"hum","0000"]):
		quit(1)
		return
	_check(bridged.brush=="1111" and _reject(bridged,"sill_pollen",0,[1,"hum","0000"]), \
		"A stale brush cannot take pollen again")
	if not _check_step(bridged,"cross",0,1):
		quit(1)
		return
	_check(bridged.lines.has("0100") and bridged.lines["0100"].mother=="0000" \
		and bridged.lines["0100"].donor=="1111" and bridged.brush=="", \
		"Home cross uses the margin's known line without minting a plant")
	# The warm-breath line is earned through the ordinary restoration.
	# Its gesture is distinct from humming and does not rewrite the first print.
	var warm := bridged.duplicate(true)
	if not _check_step(warm,"mend") or not _check_step(warm,"sill_sow",1,[1,"5555"]) \
			or not _check_step(warm,"rain_bowl") or not _check_step(warm,"rain_tip",-2):
		quit(1)
		return
	var warm_wet: int = warm.minute
	_check(G.advance(warm,warm_wet+S.UNFURL) and S.ready(warm,1) \
		and _reject(warm,"sill_pollen",1,[2,"hum",""]), "Warm breath is its own gesture")
	_check_step(warm,"sill_pollen",1,[2,"breath",""])
	_check(warm.brush=="5555" and warm[S.KEY].prints==prints and _json(warm), \
		"Warm pollen and the first paired prints survive replanting")
	_check_step(bridged,"sill_sow",0,[1,"0100"])
	_check(bridged[S.KEY].prints==prints and S.at(bridged,0).rev==2 and S.at(bridged,0).wet==-1 \
		and _reject(bridged,"sill_sow",0,[1,"0000"]) and _reject(bridged,"sill_print",0,[1,"hum"]), \
		"Replanting preserves the original receipt and invalidates old choices")
	var replant_min: int = bridged.minute
	_check_step(bridged,"rain_bowl")
	_check_step(bridged,"rain_tip",-2)
	_check(G.advance(bridged,replant_min+S.UNFURL) and S.ready(bridged,0) \
		and _reject(bridged,"sill_print",0,[2,"hum"]) and bridged[S.KEY].prints==prints \
		and _json(bridged), "A later bloom cannot replace the first print")

	# Validate the complete saved graph before normalization. Never index
	# malformed arrays or use malformed timestamps as arithmetic operands.
	for bad: Variant in [null,false,[],{},{"beds":[],"prints":[]},{"beds":[{},{}],"prints":[{},{}]}, \
			{"beds":[false,{}],"prints":[{},{}]},{"beds":[{},{}],"prints":[null,{}]}]:
		var broken := bridged.duplicate(true)
		broken[S.KEY] = bad
		_check(not R.valid(broken), "Reject malformed margin page")
	for patch: Dictionary in [{"rev":0},{"rev":1.5},{"rev":"2"},{"set":-1},{"set":bridged.minute+1}, \
			{"wet":"0"},{"wet":bridged.minute+1},{"line":"2222"},{"line":[]},{"extra":true}]:
		var broken := bridged.duplicate(true)
		broken[S.KEY].beds[0].merge(patch,true)
		_check(not R.valid(broken), "Reject malformed bed "+str(patch))
	for patch: Dictionary in [{"rev":3},{"rev":1.5},{"at":-1},{"at":.5},{"at":bridged.minute+1}, \
			{"at":prints[0].wet+S.UNFURL-1}, \
			{"wet":-1},{"wet":"0"},{"line":null},{"set":bridged.minute+1},{"extra":true}]:
		var broken := bridged.duplicate(true)
		broken[S.KEY].prints[0].merge(patch,true)
		_check(not R.valid(broken), "Reject malformed print "+str(patch))

	# Keep a receipt tied to the original flower's actual hours. A dry
	# surface or an unseen pool cannot authorize a wet print in a later book.
	var old_only := bridged.duplicate(true)
	old_only.erase("rain")
	_check(not R.valid(old_only), "No bed in a book without the course")
	var missing := bridged.duplicate(true)
	missing.rain.sight = 3
	_check(not R.valid(missing), "Neither seed nor print gives a free discovery")
	var after_dark := bridged.duplicate(true)
	_check(G.advance(after_dark,19*60) and _json(after_dark), "The morning print may sleep through evening")
	after_dark[S.KEY].prints[1].at = after_dark.minute
	_check(not R.valid(after_dark), "The morning cup cannot be printed at night")
	var wrong_soil := bridged.duplicate(true)
	wrong_soil[S.KEY].beds[1].wet = -1
	_check(not R.valid(wrong_soil), "A matching revision cannot be dry behind a print")
	var spoof := bridged.duplicate(true)
	spoof[S.KEY].beds[0]["set"] = prints[0].at-1
	_check(not R.valid(spoof), "A new planting cannot predate the first impression")
	var invented := bridged.duplicate(true)
	invented[S.KEY].beds[0].line = "2222"
	if not invented.lines.has("2222"):
		_check(not R.valid(invented), "No unlearned seed line")
	var decoded: Dictionary = R.normalize(JSON.parse_string(JSON.stringify(bridged)))
	_check(_json(bridged) and decoded==bridged and S.both(decoded), "True JSON round trip retains both prints")
	_check(_reject(decoded,"sill_print",0,[2,"hum"]), "A reloaded page keeps its first print")
	_check_step(decoded,"rain_bowl")
	print("GLEN RAIN MARGIN ", "PASS" if failures==0 else "FAIL")
	quit(1 if failures else 0)
