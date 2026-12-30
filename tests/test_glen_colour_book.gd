extends "res://tests/test_glen_making.gd"

const DYE := G.DYES

func _run() -> void:
	var d := _fresh()
	var previous := d.duplicate(true)
	previous.erase("dyes")
	previous.erase("hazel")
	_check(_json(previous) and _json(d) and DYE.learned(previous).is_empty(),"008 does not owe a colour")
	for action: String in DYE.NAMES:
		_check(_reject(d,action,-1,"bilberry"),"No sprig before reaching the river")
	for action in ["tickle","mend","brush","mend","reach_stream"]:
		_check(G.apply(d,action,6 if action == "tickle" else -1) != "","Reach for %s" % action)
	_check(G.apply(d,"gather_sprig",-1,"bilberry") != "" and _json(d),"The blue berries grow on this side")
	_check(_reject(d,"gather_sprig",-1,"bilberry") and _reject(d,"gather_sprig",-1,"lilac") \
			and _reject(d,"dye_ribbon",-1,"bilberry") and _reject(d,"seek_sprig",-1,"lilac"),"Only one fresh sample. No press before crossing")
	_check(G.apply(d,"meet_cress") != "" and G.apply(d,"grow_crossing",-1,"1111") != "" \
			and G.apply(d,"reach_east") != "" and _json(d),"A green crossing works")
	_check(_reject(d,"dye_ribbon",-1,"bilberry") and _reject(d,"seek_sprig",-1,"marigold") \
			and d.dyes.found < 0,"The far shore alone reveals no press")
	_check(G.apply(d,"notice_press") != "" and d.dyes.found == d.minute and _json(d) \
			and _reject(d,"notice_press",-1,""),"Only the first sighting goes in the book")
	_check(G.apply(d,"seek_sprig",-1,"marigold") != "" and d.dyes.seek == "marigold" and _json(d),"Follow a clue")
	_check(G.apply(d,"seek_sprig",-1,"marigold") != "" and d.dyes.seek == "","Put the clue away")
	_check(G.apply(d,"seek_sprig",-1,"lilac") != "" and G.apply(d,"gather_sprig",-1,"marigold") != "" \
			and d.dyes.seek == "lilac" and _json(d),"Gather something else along the way")
	_check(_reject(d,"dye_ribbon",-1,"lilac") and _reject(d,"seek_sprig",-1,"bilberry") and DYE.learned(d).is_empty(),"No unlock on a hint or a handful")
	_check(G.apply(d,"gather_sprig",-1,"lilac") != "" and d.dyes.seek == "" and _json(d),"A picked sprig replaces the hint")
	var old: int = d.minute
	_check(G.advance(d,d.minute+G.DAY*243) and _json(d),"A sample keeps its colour while away")
	for kind: String in ["lilac","bilberry","marigold"]:
		var before := DYE.learned(d)
		_check(G.apply(d,"dye_ribbon",-1,kind) != "" and _json(d) and kind not in before and kind in DYE.learned(d) \
				and _reject(d,"dye_ribbon",-1,kind) and _reject(d,"gather_sprig",-1,kind),"Permanently remember %s once" % kind)
	var palette := DYE.learned(d)
	_check(palette == DYE.KINDS,"Order is always stable for the loom")
	palette.clear()
	_check(DYE.learned(d) == DYE.KINDS,"Caller cannot mutate a swatch")
	for corrupt: Dictionary in [{"found":-1},{"found":old+.5},{"found":"first"},{"found":d.minute+1},{"seek":"lilac"},{"seek":"gold"},{"picked":[]},{"picked":{"lilac":old}},{"made":{"lilac":-1}},
			{"made":{"lilac":old-.5}},{"made":{"lilac":old-1}},{"made":{"lilac":d.minute+1}},{"made":{"violet":old}},
			{"picked":{"lilac":old,"bilberry":"x","marigold":old}},{"extra":true}]:
		var broken := d.duplicate(true)
		broken.dyes.merge(corrupt,true)
		_check(not R.valid(broken),"Reject an impossible sample "+str(corrupt))
	for verb: String in DYE.NAMES:
		for value in ["",3,"mint",false]:
			_check(_reject(d,verb,-1,value),"No invalid pigments")
	quit(1 if failures else 0)
