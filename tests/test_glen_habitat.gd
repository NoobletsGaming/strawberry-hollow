extends "res://tests/sandboxed_test.gd"
## A player's choice of position is the important variable, not the packet ink.
const REC := preload("res://features/hollow/glen/record.gd")
const G := REC.GARDEN
const H := G.H
const B := G.BOOK
const START := 1860
var failed := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, words: String) -> void:
	if ok:
		print("PASS: ",words)
	else:
		failed += 1
		push_error("FAIL: "+words)

func _new(minute := START) -> Dictionary:
	var d := G.new_garden(minute)
	G.apply(d,"arrive")
	return d

func _run() -> void:
	var d := _new()
	var a := d.duplicate(true)
	a.erase("habitat")
	for p: Dictionary in a.beds:
		p.erase("breath")
		p.erase("charge")
	_check(REC.valid(a),"An early book is still accepted")
	H.upgrade(a)
	_check(a == d,"A legacy book gets both mature cups back without pretending to know the tin")
	var old := d.duplicate(true)
	_check(G.apply(d,"gather",0) == "" and G.apply(d,"gather",H.BERRY) == "" and old == d,"Only a pollinated strawberry can make a berry")
	_check(B.notices("1111","bee") and not B.reaches("1111","bee") and B.reaches("1111","moth"),"Attracted to a bell, too heavy to feed")
	_check(G.visits(d).bee == 0 and G.visits(d).moth == 3 and G.awake(d,3),"One bee wakes a nearby bell for the moth")
	G.advance(d,START+10)
	_check(d.habitat.carry == "0000" and d.beds[0].charge == H.capacity()-H.sip()+H.per_minute() and G.visits(d).bee == H.RAIL,"A real sip and a turn at the rail")
	G.advance(d,START+20)
	_check(d.habitat.blocked >= 0 and d.habitat.berry.fed < 0 and REC.valid(d),"A low strawberry keeps flowering")
	var low := d.duplicate(true)
	G.apply(d,"prop",H.BERRY)
	G.advance(d,START+55)
	G.advance(low,START+55)
	_check(d.habitat.berry.fed >= START+20 and d.habitat.berry.line == "0000" and low.habitat.berry.fed < 0,"The tin opens a path on the next flight")
	var fed: int = d.habitat.berry.fed
	G.advance(d,fed+H.RIPEN-1)
	_check(not H.ripe(d),"The flower sets before it turns red")
	G.advance(d,fed+H.RIPEN)
	_check(H.ripe(d) and G.apply(d,"gather",H.BERRY) != "" and G.apply(d,"gather",H.BERRY) == "" \
		and d.fruit == 1 and G.apply(d,"picnic") != "" and d.lines.has("5555"),"One real fruit, one bun, a seed in the paper")
	var unpicked := _new()
	G.apply(unpicked,"prop",H.BERRY)
	G.advance(unpicked,START+2*G.DAY)
	_check(H.ripe(unpicked) and unpicked.habitat.berry.drink == 0 and G.apply(unpicked,"gather",H.BERRY) != "", "Fruit waits through a dry spell")
	var empty := _new()
	G.apply(empty,"lift",0)
	G.apply(empty,"prop",H.BERRY)
	G.advance(empty,START+150)
	_check(empty.habitat.berry.fed == -1 and empty.beds[3].charge == H.capacity() and not G.awake(empty,3),"A bell scent alone cannot pollinate")
	_check(G.apply(empty,"pollen",3) == "" and G.apply(empty,"reed",3) != "" and G.apply(empty,"pollen",3) != "", "A tuned reed opens the bell")
	var p := _new(12*60)
	G.apply(p,"greet",-1,"snail")
	p.beds[1] = G._plant("2222",4,true)
	p.last_tag = 4
	_check(not G.awake(p,1) and G.apply(p,"shade",1) != "" and G.awake(p,1),"One patch of shade opens a Creek bell")
	var stored: Dictionary = p.beds[1].duplicate(true)
	_check(G.apply(p,"move",1) != "" and G.apply(p,"place",2) != "" and p.beds[2] == stored and not G.awake(p,2) \
		and p.habitat.shade == 1 and p.beds[1].is_empty(),"A pot carries age and nectar, leaving shade where it was")
	_check(G.apply(p,"move",0) != "" and G.apply(p,"place",2) != "" and p.beds[0] == stored and p.beds[2].tag == 1 and REC.valid(p),"Two grown plants can trade places")
	_check(G.apply(p,"move",0) != "" and G.apply(p,"lift",0) != "" and p.habitat.moving == -1,"Taking a cutting unties the loop")
	var winter := _new(63*G.DAY+6*60)
	winter.lines["5555"] = {}
	winter.beds[2] = G._plant("5555",4,true)
	winter.last_tag = 4
	_check(not G.awake(winter,0) and not G.awake(winter,2) and G.apply(winter,"breathe",2) != "" \
		and G.awake(winter,2),"My breath opens a Snow cup before the low sun reaches the Dawn cup")
	G.advance(winter,winter.minute+H.BREATH)
	_check(not G.awake(winter,2) and G.awake(winter,0),"Breath subsides as daylight reaches the first cup")
	var new_book: Dictionary = JSON.parse_string(JSON.stringify(winter))
	_check(REC.valid(new_book) and REC.normalize(new_book)==winter,"Pollen and temperature survive a JSON round trip")
	for pair: Array in [["moving",5],["carry","1111"],["shade",-2],["reed",.5],["blocked",G.FOREVER+1]]:
		var fault := new_book.duplicate(true)
		fault.habitat[pair[0]] = pair[1]
		_check(not REC.valid(fault),"Reject invalid "+pair[0])
	var bad := winter.duplicate(true)
	bad.beds[0].charge = H.capacity()+1
	_check(not REC.valid(bad),"Reject excess nectar")
	var stepped := _new()
	G.apply(stepped,"prop",H.BERRY)
	var jump := stepped.duplicate(true)
	for minute in range(START+1,START+G.DAY*3+1):
		G.advance(stepped,minute)
	G.advance(jump,START+3*G.DAY)
	_check(jump == stepped and REC.valid(jump),"Sleep, pollination, thirst and waiting fruit agree exactly")
	var far := _new()
	far.restoration = 3
	G.apply(far,"prop",H.BERRY)
	var forward := far.duplicate(true)
	G.advance(far,START+4*H.YEAR+812)
	for i in 4:
		G.advance(forward,forward.minute+H.YEAR)
	G.advance(forward,forward.minute+812)
	_check(far == forward and REC.valid(far),"Four-year rewind and forward preserve every flight and every root")
	quit(1 if failed else 0)
