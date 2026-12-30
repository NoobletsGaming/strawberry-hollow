extends "res://tests/sandboxed_test.gd"
## Ownership of the building stays with the same garden and the same mouse.
const G := preload("res://features/hollow/glen/garden.gd")
const R := preload("res://features/hollow/glen/record.gd")
const M := G.MAKE
var failures := 0

func _check(ok: bool, label: String) -> void:
	if ok:
		print("PASS ", label)
	else:
		failures += 1
		push_error(label)

func _fresh() -> Dictionary:
	var d := G.new_garden(60*8)
	G.apply(d,"arrive")
	return d

func _json(d: Dictionary) -> bool:
	var j: Dictionary = JSON.parse_string(JSON.stringify(d))
	return R.valid(d) and R.valid(j) and R.normalize(j) == d

func _reject(d: Dictionary, verb: String, n: int, arg: Variant = "") -> bool:
	var old := d.duplicate(true)
	return G.apply(d,verb,n,arg) == "" and old == d

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var d := _fresh()
	var early := G.new_garden(0)
	_check(_reject(early,"gather_patch",1) and _reject(early,"design",0,M.choice(d)),"An unvisited glen cannot be harvested or planned")
	early.erase("house")
	_check(_json(early),"Saves without a building ledger still open")
	_check(_json(d) and _reject(d,"gather_patch",-1) and _reject(d,"gather_patch",3),"Patches have defined bounds")
	var plan := M.choice(d)
	plan.merge({"roof":2, "moss":0, "turn":-2, "window":false, "line":"1111"},true)
	_check(G.apply(d,"design",0,plan) != "" and M.choice(d) == plan and _json(d),"Full custom plan travels through JSON before supplies")
	for bad in [{"line":"2222"},{"window":0},{"turn":-3},{"roof":.5},{"moss":"1"}]:
		var error := plan.duplicate()
		error.merge(bad,true)
		_check(_reject(d,"design",0,error),"Invalid plan refused %s" % bad)
	_check(_reject(d,"put_down",0) and _reject(d,"start_home",0,"friends"),"A plan costs nothing and grants no free building")
	for i in 3:
		_check(G.apply(d,"gather_patch",i) != "" and _reject(d,"gather_patch",i) and _json(d),"A patch can only be gathered once %s" % i)
	_check(d.house.carry and d.house.stock == [1,1,0] and not M.supplied(d),"Leaves require two hands on the way back")
	var growing := d.duplicate(true)
	G.advance(growing,d.minute+M.GROW[2])
	_check(not M.available(growing,2) and _reject(growing,"gather_patch",2) and _json(growing),"A second large bundle will not replace the first")
	G.apply(d,"put_down",1)
	_check(not d.house.carry and _reject(d,"put_down",1) and M.supplied(d) and _json(d),"The same stack can be used at either clearing")
	var load_again := d.duplicate(true)
	_check(load_again.house.heaps == [0,1] and _reject(load_again,"carry_again",0) and G.apply(load_again,"carry_again",1) != "" and _json(load_again),"Only the actual pile can be picked up again")
	_check(load_again.house.heaps == [0,0] and load_again.house.carry and G.apply(load_again,"put_down",0) != "" and load_again.house.heaps == [1,0] and _json(load_again),"Move a bundle after changing the plan")
	var underway := load_again.duplicate(true)
	G.apply(underway,"start_home",0,"friends")
	G.advance(underway,underway.minute+M.STEP)
	_check(_reject(underway,"fit_home",0,0) and underway.house.help >= 0,"A stale button never takes over the next piece")

	_check(_reject(d,"start_home",1,"friends") and _reject(d,"start_home",0,"me"),"Choose the correct stake and type of help")
	var home := {}
	for method: String in ["friends","together","own"]:
		var h := d.duplicate(true)
		_check(G.apply(h,"start_home",0,method) != "" and h.house.stock == [0,0,0] and _json(h),"Spend once %s" % method)
		_check(_reject(h,"invite_home",0) and _reject(h,"start_home",0,method) and _reject(h,"move_home",1) and _reject(h,"design",1,plan),"No duplication during work")
		var departure := h.duplicate(true)
		G.advance(h,h.minute+M.STEP-1)
		_check(h.house.built == (0 if method == "friends" else 1) and _json(h),"Room to see the neighbours working")
		G.advance(h,h.minute+1)
		if method == "own":
			_check(h.house.built == 1 and G.apply(h,"fit_home",0) != "" and _json(h),"Chibi can work one layer at a time")
			_check(G.apply(h,"finish_home",0) != "" and _json(h),"A player can share the last layer")
			G.apply(departure,"fit_home",0)
			G.apply(departure,"fit_home",0)
			_check(departure.house.built == 3 and _json(departure),"It can all be done in one visit")
		else:
			_check(h.house.built == (1 if method == "friends" else 2) and _json(h),"Shared layers have exact dates")
			_check(G.apply(departure,"fit_home",0) != "" and _json(departure),"Join the others halfway through")
			while departure.house.built < M.STAGES:
				G.apply(departure,"fit_home",0)
			_check(_json(departure) and _reject(departure,"fit_home",0),"The last layer can be fitted by hand")
		var leap := h.duplicate(true)
		G.advance(leap,h.minute+365*G.DAY)
		_check(leap.house.built == M.STAGES and leap.house.finished == h.house.help+(M.STAGES-h.house.from)*M.STEP and _json(leap),"Years away remember the exact day of completion")
		_check(_reject(leap,"invite_home",0) and _reject(leap,"finish_home",0),"A house never manufactures a friend")
		home = leap
	_check(G.apply(home,"plant",2,"0000") != "","Plant the flower that draws a visitor")
	G.apply(home,"share_seed",-1,"0000")
	G.advance(home,home.minute+G.NEST.WAIT)
	G.apply(home,"take_seed")
	_check(G.apply(home,"invite_home",0) != "" and home.house.resident == home.minute and _reject(home,"invite_home",0) and _json(home),"A real exchange can turn into an invitation once")
	_check(G.apply(home,"sew_pocket",0) != "" and G.apply(home,"sew_pocket",0) != "" and _reject(home,"sew_pocket",0) and M.capacity(home,0) == 3 and _json(home),"A home and a guest teach two new seams")
	var guest: int = home.house.resident
	_check(G.apply(home,"move_home",1) != "" and _reject(home,"move_home",1) and home.house.resident == guest and M.choice(home) == plan and _json(home),"Moving preserves guest, roof and plant dye")
	var update := M.choice(home)
	update.roof = 0
	_check(G.apply(home,"design",1,update) != "" and home.house.built == 3 and home.house.resident == guest and _json(home),"Remodel the finished home")
	var now: int = d.minute
	for i in 3:
		var patch := d.duplicate(true)
		G.advance(patch,now+M.GROW[i]-1)
		_check(not M.available(patch,i) and M.grown(patch,i) > .9,"Visible shoots before harvesting")
		while patch.house.stock[i] < M.capacity(patch,i):
			G.advance(patch,patch.minute+M.GROW[i])
			if G.apply(patch,"gather_patch",i) == "":
				break
			if i == 2:
				G.apply(patch,"put_down",0)
		G.advance(patch,patch.minute+2*G.DAY)
		_check(patch.house.stock[i] == M.capacity(patch,i) and _reject(patch,"gather_patch",i) and M.grown(patch,i) == 1.0 and _json(patch),"Never cut a full pocket %s" % i)
	for bad in [{"cut":[-1,0,0]}, {"site":12},{"built":9},{"heaps":[0,1]},{"heaps":[0,1.5]},{"heaps":[0]},{"help":home.minute+50},{"resident":0},{"carry":1},{"stock":[5,0,0]},{"method":"music"},{"window":null},{"turn":2.5}]:
		var wrong := home.duplicate(true)
		wrong.house.merge(bad,true)
		_check(not R.valid(wrong),"Reject corrupt ledger %s" % bad)
	quit(1 if failures else 0)
