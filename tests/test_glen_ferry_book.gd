extends "res://tests/test_glen_making.gd"
## Travel and planting are pure WorldClock operations. Inspect their exact
## save representation during a crossing, not only after returning to bed.
const F := G.FERRY

func _deliver(d: Dictionary, code: String) -> bool:
	if not _check_step(d,"find_cups") or not _check_step(d,"find_post",0):
		return false
	if not _check_step(d,"pinch_shoot",0,code) or not _check_step(d,"lift_shoot",0):
		return false
	if not _check_step(d,"lift_shoot",1) or not _check_step(d,"put_aboard",0):
		return false
	return _check_step(d,"cast_off",0)

func _check_step(d: Dictionary, action: String, slot := -1, value: Variant = "") -> bool:
	var text := G.apply(d,action,slot,value)
	var ok := text != "" and _json(d)
	_check(ok,"Save on %s (%s)" % [action,slot])
	if not ok:
		print("FERRY ",d.ferry)
	return ok

func _run() -> void:
	var d := _fresh()
	var old := d.duplicate(true)
	old.erase("ferry")
	_check(_json(old) and _json(d),"Clean 009 readers and empty new book")
	for name in F.NAMES:
		_check(_reject(d,name,0,"0000"),"Cannot send flowers from the village before a crossing")
	for action: String in ["tickle","mend","brush","mend","reach_stream","meet_cress","grow_crossing","reach_east"]:
		var arg := "1111" if action == "grow_crossing" else ""
		if not _check_step(d,action,6 if action == "tickle" else -1,arg):
			quit(1)
			return
	var start := d.duplicate(true)
	_check(_reject(d,"lift_shoot",0) and _reject(d,"pinch_shoot",0,"0000") and _reject(d,"cast_off",0),"No transfer before seeing the hollow")
	for name in ["find_cups","find_post"]:
		if not _check_step(d,name,0):
			quit(1)
			return
	_check(_reject(d,"pinch_shoot",1,"1111") and _reject(d,"pinch_shoot",0,"2222") and _reject(d,"lift_shoot",-1) \
			and _reject(d,"return_shoot",0) and _reject(d,"cast_off",1),"A curled plant and a missing packet both stay safe")
	_check(_reject(d,"mark_bow",0,{"emblem":0,"pigment":"lilac"}) and _reject(d,"mark_bow",0,{"emblem":.1,"pigment":""}),"A clue is not dye")
	_check_step(d,"pinch_shoot",2,"0000")
	_check_step(d,"lift_shoot",2)
	var tag: int = d.ferry.tray[0].tag
	_check(_reject(d,"gather_patch",2) and _reject(d,"lift_board",-1),"No other load in occupied arms")
	_check_step(d,"return_shoot",0)
	_check(d.ferry.cups[0].tag == tag,"Move a cutting without copying")
	_check_step(d,"lift_shoot",0)
	_check_step(d,"lift_shoot",1)
	_check_step(d,"pinch_shoot",0,"1111")
	_check(_reject(d,"lift_shoot",0) and _reject(d,"plant_out",0) and _reject(d,"plant_out",6),"No third pot and no overwrite, even at the wild flower")
	_check_step(d,"put_aboard",0)
	_check_step(d,"lift_shoot",0)
	_check(_reject(d,"put_aboard",0) and _reject(d,"take_ashore",0),"The stack stays safely where it is on overflow")
	_check_step(d,"return_shoot",2)
	_check_step(d,"mark_bow",0,{"emblem":2,"pigment":""})
	_check_step(d,"cast_off",0)
	var cast: int = d.minute
	_check(F.moving(d) and F.position(d,cast+.7) == 0 and F.waiting(d) == "","A whole launch beat and no premature gift")
	_check_step(d,"find_post",1)
	for verb in ["cast_off","take_ashore","mark_bow","put_aboard","river_seed","touch_guide"]:
		_check(_reject(d,verb,1,"0001"),"Nothing can be transferred while drifting")
	var old_state := d.duplicate(true)
	var halfway := cast+4
	_check(G.advance(d,halfway) and F.moving(d) and _json(d) and F.position(d,halfway) > .05 and F.position(d,halfway)<.95,"Save halfway across")
	d = R.normalize(JSON.parse_string(JSON.stringify(d)))
	for i in F.DRIFT:
		G.advance(old_state,cast+i+1)
	_check(G.advance(d,cast+F.DRIFT) and not F.moving(d) and F.at(d,F.WEST) and d == old_state,"Whole trip equals small ticks across a reload")
	_check(F.waiting(d) == "0001" and _reject(d,"cast_off",0) and _reject(d,"river_seed",1,"0100"),"The embroidered flower chooses marks, not opening")
	_check_step(d,"mark_bow",1,{"emblem":1,"pigment":""})
	_check(F.waiting(d) == "0001","Repainting after arrival cannot alter the seed")
	_check_step(d,"river_seed",1,"0001")
	_check(d.selected == "0001" and _reject(d,"river_seed",1,"0001") and d.lines["0001"].donor == "1111","One new seed with both parents")
	var hands := d.duplicate(true)
	_check_step(hands,"take_ashore",1)
	_check(_reject(hands,"touch_guide",1) and hands.ferry.flight < 0,"Keep both hands on the pot when the guide comes near")
	_check_step(d,"touch_guide",1)
	_check(_reject(d,"touch_guide",1),"The first visit is kept once")
	var picture: Array = d.ferry.sketch.duplicate()
	_check_step(d,"mark_bow",1,{"emblem":2,"pigment":""})
	_check(d.ferry.sketch == picture and d.ferry.sketch == [1,1,""],"Changing the pennant does not repaint a memory")
	_check_step(d,"take_ashore",1)
	var waiting: Dictionary = d.duplicate(true)
	_check(_reject(d,"plant_out",1,tag+1) and _reject(d,"plant_out",1,[tag]),"No stale or malformed pot selection")
	_check(_reject(d,"gather_patch",2) and _reject(d,"carry_again",0) and _reject(d,"lift_board",-1),
		"No second armful while carrying cuttings")
	_check_step(d,"plant_out",1)
	_check(d.beds[1].tag == tag and d.beds[1].age == F.DRIFT and _reject(d,"plant_out",1),"The same tag and clock reach the bed once")
	_check_step(d,"plant_out",2)
	_check(G.mature(d.beds[2]) and d.beds[2].charge > 0 and d.ferry.tray.is_empty() and _reject(d,"plant_out",4),"A mature bell arrives ready to feed visitors")
	_check(G.advance(waiting,waiting.minute+2*G.H.YEAR) and _json(waiting) and F.age(waiting.ferry.tray[0],waiting.minute)==G.bloom_age(),"No withering on a different outing")
	for patch in [{"found":-1},{"tray":[waiting.ferry.tray[1],waiting.ferry.tray[1]]},{"posts":[1]},
			{"cups":["",{},{ }]},{"cast":waiting.minute+1},{"side":2},{"aboard":[{}]},{"pigment":"warm"},
			{"pair":[[],1,3]},{"pair":["0000","1111",3]},{"thread":"?"},{"first":-1},{"home":.1},{"sketch":[]},{"sketch":[0,1,"indigo"]},{"sketch":[2,1,""]}]:
		var broken := waiting.duplicate(true)
		broken.ferry.merge(patch,true)
		_check(not R.valid(broken),"Malformed ferry stays out "+str(patch))
	var empty := start.duplicate(true)
	_check_step(empty,"find_post",0)
	_check_step(empty,"cast_off",0)
	G.advance(empty,empty.minute+F.DRIFT)
	_check_step(empty,"cast_off",0)
	_check(empty.ferry.first == -1 and empty.ferry.gift == "" and F.waiting(empty) == "","Calling an empty boat cannot grant anything")
	if _deliver(start,"0000"):
		G.advance(start,start.minute+390)
		_check(F.waiting(start) == "0100" and F.at(start,F.WEST),"A wave brings home the opening habit")
	quit(1 if failures else 0)
