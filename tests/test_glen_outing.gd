extends "res://tests/sandboxed_test.gd"
## The invitation can be declined, visits can span a reload, and returning
## after an absence never incurs a debt or a forced catch-up.
const REC := preload("res://features/hollow/glen/record.gd")
const G := REC.GARDEN
const W := G.WALK
var failures := 0

func _check(condition: bool, words: String) -> void:
	if condition:
		print("PASS: ",words)
	else:
		failures += 1
		push_error("FAIL: "+words)

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var d := G.new_garden(1860)
	var old := d.duplicate(true)
	old.erase("outing")
	old.erase("labels")
	_check(REC.valid(old),"Earlier v1 garden has no obligation at the table")
	_check(W.calling(d) and G.apply(d,"skip") != "" and not W.calling(d) and G.apply(d,"invite") == "" \
		and not d.seen and REC.valid(d),"Declining breakfast releases the morning")
	G.advance(d,d.minute+G.DAY)
	_check(W.calling(d) and G.apply(d,"invite") != "" and W.gathering(d),"Try another morning")
	d = REC.normalize(JSON.parse_string(JSON.stringify(d)))
	_check(W.gathering(d) and REC.valid(d) and not d.seen,"Keep a place through a reload without discovering the glen")
	_check(G.apply(d,"ramble") == "" and G.apply(d,"eat") != "" and G.apply(d,"ramble") != "" \
		and W.together(d) and G.apply(d,"eat") == "","The meal precedes a choice of outing")
	_check(G.apply(d,"find",-1,"puddle") != "" and G.apply(d,"find",-1,"puddle") == "" \
		and G.apply(d,"find",-1,"invented") == "" and d.outing.stops == ["puddle"],"Only the real first stop remains")
	var bad := d.duplicate(true)
	bad.outing.meal += 1
	_check(not REC.valid(bad),"Refuse an invitation from a different day")
	bad = d.duplicate(true)
	bad.outing.invited -= .25
	_check(not REC.valid(bad),"No fractional dates")
	G.advance(d,d.minute+8*60)
	_check(W.together(d) and not W.time_for_food(d) and G.apply(d,"part") != "" and not W.together(d),"Their walk can continue into the afternoon")
	G.advance(d,1860+G.DAY*360)
	_check(W.calling(d) and not W.together(d) and d.outing.stops == ["puddle"] and REC.valid(d),"After a year a friend still remembers")
	quit(1 if failures else 0)
