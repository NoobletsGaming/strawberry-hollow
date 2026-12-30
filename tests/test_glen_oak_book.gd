extends "res://tests/test_glen_making.gd"

const OAK := G.OAK

func _run() -> void:
	var first := _fresh()
	var previous := first.duplicate(true)
	previous.erase("hazel")
	_check(_json(previous) and not OAK.parcel(first),"008 and fresh gardens begin without a parcel")
	for action in ["tickle","mend","brush","mend","reach_stream"]:
		_check(G.apply(first,action,6 if action == "tickle" else -1) != "","Reach for %s" % action)
	_check(_reject(first,"meet_hazel",-1) and _reject(first,"untie_oak",-1),"No friend before her clue")
	for who in 2:
		var d := first.duplicate(true)
		if who == 0:
			for count in 2:
				G.advance(d,d.minute+G.DAY*3)
				_check(G.apply(d,"look_again") != "","A morning on the bank")
		else:
			_check(G.apply(d,"meet_cress") != "" and G.apply(d,"river_chat",-1,"whistle") != "","Follow the whistle")
		_check(G.apply(d,"meet_hazel") != "" and _json(d),"Meet her on either path")
		_check(_reject(d,"meet_hazel",-1) and _reject(d,"find_acorn",-1,"") and \
			_reject(d,"invite_hazel",-1) and _reject(d,"untie_oak",-1),"No duplicate or future friendship")
		var line: String = d.selected
		var leaf := OAK.hiding(d)
		_check(G.advance(d,d.minute+G.DAY) and OAK.hiding(d) == leaf and _json(d),"A midnight pause leaves the acorn where I saw it")
		_check(G.apply(d,"find_acorn",-1,leaf) != "" and d.hazel.line == line and _json(d),"She remembers the packet we were carrying")
		_check(OAK.hiding(d) != leaf and _reject(d,"find_acorn",-1,OAK.hiding(d)) and _reject(d,"untie_oak",-1),"Play once per day for a gift")
		_check(G.advance(d,d.minute+110*G.DAY) and OAK.parcel(d) and _json(d),"A package waits through the year")
		_check(G.apply(d,"untie_oak") != "" and not OAK.parcel(d) and _reject(d,"untie_oak",-1) and _json(d),"Exactly one pattern")
		_check(G.apply(d,"invite_hazel") != "" and _reject(d,"invite_hazel",-1) and _json(d),"Invite a friend without moving her home")
		for i in 7:
			G.advance(d,d.minute+G.DAY*G.TERM)
			_check(G.apply(d,"find_acorn",-1,OAK.hiding(d)) != "" and _json(d) and not OAK.parcel(d),
				"Play again with every season")
		_check(d.hazel.visits.size() == 4,"Season marks stay bounded")
		for corrupt: Dictionary in [{"first":-1},{"last":-1},{"met":-1},{"invite":1},{"opened":0},{"visits":{"9":12}},{"line":"9987"},{"leaf":3}]:
			var broken := d.duplicate(true)
			broken.hazel.merge(corrupt,true)
			_check(not R.valid(broken),"Invalid encounter rejected %s" % corrupt)
	quit(1 if failures else 0)
