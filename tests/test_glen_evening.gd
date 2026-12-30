extends "res://tests/sandboxed_test.gd"
const R := preload("res://features/hollow/glen/record.gd")
const G := R.GARDEN
const E := G.E
var failed := 0

func _check(ok: bool, name: String) -> void:
	if ok:
		print("PASS: ",name)
	else:
		failed += 1
		push_error("FAIL: "+name)

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var d := G.new_garden(1860)
	_check(R.valid(JSON.parse_string(JSON.stringify(d))),"Unvisited river defaults survive JSON")
	var old := d.duplicate(true)
	old.erase("evening")
	_check(R.valid(old) and G.apply(d,"bank") == "" and d.evening == E.fresh(),"An unvisited pool stays out of an old book")
	G.apply(d,"arrive")
	G.apply(d,"tickle",6)
	G.apply(d,"mend")
	G.apply(d,"brush")
	G.apply(d,"mend")
	var none := d.duplicate(true)
	_check(G.apply(d,"witness") == "" and G.apply(d,"slip",-1,"1111") == "" and d == none,"No changes before the climb")
	_check(G.apply(d,"bank") != "" and G.apply(d,"slip",-1,"4444") != "" and G.apply(d,"divert") != "" \
		and G.apply(d,"hood") != "" and not E.safe(d),"A sunny daisy is an honest experiment")
	G.advance(d,G.DAY+1120)
	_check(not E.safe(d) and G.apply(d,"witness") == "" and G.apply(d,"spore") == "", "Even at dusk the wrong shape cannot feed the moths")
	_check(G.apply(d,"slip",-1,E.best(d)) != "" and E.safe(d) and R.valid(d),"A bell and two choices make a quiet place")
	_check(G.apply(d,"hood") != "" and not E.safe(d) and G.apply(d,"witness") == "" and G.apply(d,"hood") != "", "Raising the hood changes the flight")
	_check(G.apply(d,"divert") != "" and not E.safe(d) and G.apply(d,"witness") == "" and G.apply(d,"divert") != "", "A single pool cannot keep its reflection")
	_check(G.apply(d,"witness") != "" and G.apply(d,"witness") == "" and d.lines.has("3333") and G.apply(d,"spore") != "", "A sighting and a moonfern spore happen once")
	G.advance(d,d.minute+E.SPORE_MINUTES-1)
	_check(not E.roost(d),"The new fronds have not uncurled yet")
	G.advance(d,d.minute+1)
	_check(E.roost(d) and R.valid(d),"The roost is ready on the same clock")
	var page: Dictionary = JSON.parse_string(JSON.stringify(d))
	_check(R.valid(page) and R.normalize(page) == d,"The adventure persists both choices and the spore")
	for change: Array in [["pair",-1],["found",-1],["line","Bad seed"],["diverted",1],["shaded",null],["plunge",.5]]:
		var wrong := page.duplicate(true)
		wrong.evening[change[0]] = change[1]
		_check(not R.valid(wrong),"Reject damaged "+str(change[0]))
	quit(1 if failed else 0)
