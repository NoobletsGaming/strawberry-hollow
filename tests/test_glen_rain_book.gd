extends "res://tests/test_glen_ferry_book.gd"
## Detents conserve the water in one leaf. Two routes and a single return.
const W := G.RAIN

func _east() -> Dictionary:
	var d := _fresh()
	for action: String in ["tickle","mend","brush","mend","reach_stream","meet_cress","grow_crossing","reach_east"]:
		var arg := "1111" if action == "grow_crossing" else ""
		_check_step(d,action,6 if action == "tickle" else -1,arg)
	return d

func _run() -> void:
	var untouched := G.new_garden(0)
	_check(_json(untouched),"The first empty page accepts JSON whole numbers")
	for bad in [{"wet":[.25,0]},{"visits":[-1,0]},{"bank":["-1",-1]},{"mark":[0]},{"look":1},{"sight":4},{"full":false}]:
		var prior := untouched.duplicate(true)
		prior.rain.merge(bad,true)
		_check(not R.valid(prior),"Reject a changed blank page "+str(bad))
	var early := _fresh()
	for name in W.NAMES:
		_check(_reject(early,name,0),"A closed crossing keeps the water quiet.")
	var d := _east()
	var old := d.duplicate(true)
	old.erase("rain")
	_check(_json(old) and _json(d),"The old adventure and the new one both open")
	for name in W.NAMES:
		if name != "rain_find":
			_check(_reject(d,name,0),"No activity before finding the leaf")
	_check_step(d,"rain_find")
	_check(_reject(d,"rain_find",-1) and _reject(d,"rain_turn",3) and _reject(d,"rain_turn",-3) \
		and _reject(d,"rain_turn",0) and _reject(d,"rain_bowl",-1),"One discovery and five detents without overfilling")
	for turn in range(-2,3):
		for moss in [false,true]:
			var branch := d.duplicate(true)
			if moss:
				_check_step(branch,"rain_moss")
			if turn:
				_check_step(branch,"rain_turn",turn)
			var flow := W.split(turn,moss)
			_check(flow[0]+flow[1] == 6 and flow == W.preview(branch.rain),"The predicted split conserves a whole leafful")
			_check_step(branch,"rain_tip",turn)
			_check(branch.rain.wet == flow and _reject(branch,"rain_tip",turn),"Only a charged leaf can tip")
	_check_step(d,"rain_look")
	_check_step(d,"rain_tip",0)
	_check(d.rain.wet == [3,3] and _reject(d,"rain_launch",0,[0,"0000",1,""]),"A divided trickle wets both banks without launching")
	_check_step(d,"rain_bowl")
	_check_step(d,"rain_moss")
	_check_step(d,"rain_turn",-1)
	_check(_reject(d,"rain_tip",0) and _reject(d,"rain_moss",0),"The previous branch cannot take the next pour")
	_check_step(d,"rain_tip",-1)
	_check(d.rain.wet == [6,5] and d.rain.lift == [d.minute,d.minute],"The wick can float both landings")
	for mark in [[0,"1111",0,"bilberry"],[0,"2222",0,""],[1,"0000",0,""],[0,"0000",3,""],[],false,null]:
		_check(_reject(d,"rain_launch",0,mark),"No accidental switch of branch, packet or colour")
	_check_step(d,"find_cups")
	_check_step(d,"pinch_shoot",0,"0000")
	_check_step(d,"lift_shoot",0)
	_check(_reject(d,"rain_launch",0,[0,"1111",0,""]) and _reject(d,"rain_bowl",-1),"No launch or lifting water while carrying plants")
	_check_step(d,"return_shoot",0)
	var tag: int = d.ferry.cups[0].tag
	var stamp := [0,"0000",1,""]
	var launch: int = d.minute
	_check_step(d,"rain_launch",0,stamp)
	stamp[1] = "1111"
	_check(d.rain.mark[1] == "0000" and W.phase(d,launch+.931) == 0.0,"Keep the chosen mark through the launch beat")
	_check(G.advance(d,launch+3) and W.under_way(d) and not W.waiting(d) and W.phase(d) > .1 and W.phase(d) < .8,"A trip underway before leaving")
	var retry: Dictionary = R.normalize(JSON.parse_string(JSON.stringify(d)))
	for minute in range(launch+4,launch+W.TOW+1):
		_check(_reject(d,"rain_greet",0,launch) and _reject(d,"rain_launch",1,[1,"1111",1,""]),"No early landing or second boat")
		G.advance(d,minute)
	_check(G.advance(retry,launch+W.TOW) and d == retry and W.waiting(d),"Reloading across the trip uses the same world clock")
	_check(_reject(d,"rain_greet",1,launch) and _reject(d,"rain_greet",0,launch+1),"A stale return has no effect")
	_check_step(d,"rain_greet",0,launch)
	_check(_reject(d,"rain_greet",0,launch) and _reject(d,"rain_bank",1),"One visit on the branch she took")
	var first: Array = d.rain.sketch.duplicate()
	_check_step(d,"rain_bank",0)
	for i in 10:
		var side := 1-i%2
		var started: int = d.minute
		_check_step(d,"rain_launch",side,[side,"1111",i%3,""])
		_check(G.advance(d,d.minute+W.TOW+(G.TERM*G.DAY if i in [1,7] else 0)) and W.waiting(d) and _json(d),"Season changes never claim the return for Chibi")
		_check_step(d,"rain_greet",side,started)
	_check(d.rain.sketch == first and first == [0,"0000",1,""],"The tenth crossing cannot repaint the first memory")
	_check_step(d,"rain_bank",1)
	_check(_reject(d,"rain_bank",0) and _reject(d,"rain_bank",1),"A second bank invitation cannot duplicate the beach or outlet")
	_check(d.ferry.cups[0].tag == tag and d.ferry.cups[0].start == 0,"No retroactive root boost")
	_check_step(d,"pinch_shoot",2,"1111")
	_check(d.ferry.cups[2].start == W.head_start(),"A new cutting in the moving water starts at bud")
	_check_step(d,"lift_shoot",2)
	_check_step(d,"return_shoot",2)
	_check(F.age(d.ferry.cups[2],d.minute) == W.head_start(),"Lifting and returning retain the exact age")
	for bad in [{"wet":[-1,5]},{"wet":[6,7]},{"wet":[3.5,4]},{"pour":-1},{"lift":[0,0]},{"cast":d.minute},
			{"bank":[d.minute+1,1]},{"bank":{}},{"sketch":[]},{"sketch":[1,"1111",0,""]},{"visits":[-1,-1]},{"mark":[1,"1111",1,""]},
			{"full":1},{"moss":"0"},{"turn":9223372036854775807},{"bank":[-1,-1]},{"look":0},{"found":-1}]:
		var broken := d.duplicate(true)
		broken.rain.merge(bad,true)
		_check(not R.valid(broken),"Reject inconsistent water data "+str(bad))
	quit(1 if failures else 0)
