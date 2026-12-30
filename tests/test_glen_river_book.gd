extends "res://tests/test_glen_making.gd"
## Either crossing can be the first. A preview or interrupted job has no
## consequences until there really is a path to the other side.
const BOOK := G.RIVER

func _run() -> void:
	var first := _fresh()
	_check(_reject(first,"reach_stream",-1) and _json(first),"The unopened bank has no scene progress")
	var old := first.duplicate(true)
	old.erase("river")
	_check(_json(old),"No river in an old save")
	for act: String in ["tickle","mend","brush","mend"]:
		_check(G.apply(first,act,6 if act == "tickle" else -1) != "","Restore from real gifts %s" % act)
	_check(_reject(first,"meet_cress",-1) and G.apply(first,"reach_stream") != "" and _json(first),"Find the new stream once")
	_check(_reject(first,"reach_east",-1) and _reject(first,"grow_crossing",-1,"0000") and \
		_reject(first,"build_crossing",-1,"drift") and _reject(first,"build_crossing",-1,"bark"),"No unseen friend or unearned crossing")
	var together := first.duplicate(true)
	_check(G.apply(together,"lift_board") != "" and _reject(together,"lash_together",-1,"drift"),
			"Invite only a friend to help")
	_check(G.apply(together,"meet_cress") != "" and G.apply(together,"lash_together",-1,"drift") != "" and \
			together.river.together and _json(together) and _reject(together,"build_crossing",-1,"drift"),
			"Two friends mend one bridge")
	var visits := first.duplicate(true)
	_check(BOOK.verge(visits) == 0 and _reject(visits,"look_again",-1),"First visit shows washed earth")
	G.advance(visits,visits.minute+G.DAY*9)
	_check(BOOK.new_view(visits) and G.apply(visits,"look_again") != "" and BOOK.verge(visits) == 1 and _json(visits),
		"Even weeks later the second visit gets its dewy clover")
	_check(_reject(visits,"look_again",-1),"Pacing across the same patch cannot skip the morning")
	G.advance(visits,visits.minute+G.DAY)
	_check(G.apply(visits,"look_again") != "" and BOOK.verge(visits) == 2 and _json(visits),"Footprints follow the clover")
	var damaged := visits.duplicate(true)
	damaged.river.dew = damaged.river.tracks
	_check(not R.valid(damaged),"Tracks require an earlier visit")
	for order in 2:
		for stock in 2:
			var d := first.duplicate(true)
			if stock:
				_check(G.apply(d,"gather_patch",1) != "" and d.house.stock[1] == 1,"Bark from the Glen")
			for n in 2:
				var timber := (order+n)%2 == 0
				G.advance(d,d.minute+10)
				if timber:
					if stock:
						_check(G.apply(d,"build_crossing",-1,"bark") != "" and d.house.stock[1] == 0,"Spend one roll of bark")
					else:
						_check(G.apply(d,"lift_board") != "" and BOOK.board_held(d) and _json(d),"Windfall is an alternative to stock")
						_check(_reject(d,"lift_board",-1) and _reject(d,"build_crossing",-1,"bark"),"Only one storm board")
						if order:
							_check(G.apply(d,"rack_board") != "" and not BOOK.board_held(d) and _json(d),"Safe to leave a board ashore")
						_check(G.apply(d,"build_crossing",-1,"drift") != "" and not BOOK.board_held(d),"Lash a board")
					_check(_reject(d,"lift_board",-1) and _reject(d,"build_crossing",-1,"drift"),"There is only one bridge to mend")
				else:
					_check(G.apply(d,"meet_cress") != "" and _reject(d,"meet_cress",-1),"A proper introduction")
					_check(_reject(d,"grow_crossing",-1,"3333") and _reject(d,"grow_crossing",-1,[]) and \
						G.apply(d,"grow_crossing",-1,"1111") != "" and _reject(d,"grow_crossing",-1,"0000"),"Only my own seed can trim the bridge")
					_check(G.apply(d,"river_chat",-1,"umbrella") != "" and _json(d),"Cress remembers our adventure")
				_check(BOOK.can_cross(d) and _json(d),"Independent crossing %s %s" % [order,stock])
				if n == 0:
					_check(G.apply(d,"reach_east") != "" and _reject(d,"reach_east",-1),"The east landing is seen on arrival")
			_check(G.advance(d,2000020) and _json(d),"Both paths survive years away")
			for bad: Dictionary in [{"line":"3333"},{"met":-1},{"east":1},{"living":2.5},{"rack":3200000},{"source":"gift"},{"topic":false},{"together":null}]:
				var edit := d.duplicate(true)
				edit.river.merge(bad,true)
				_check(not R.valid(edit),"Refuse impossible crossing %s" % bad)
	print("GLEN RIVER BOOK ", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)
