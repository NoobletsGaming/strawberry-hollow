extends "res://tests/sandboxed_test.gd"
const R := preload("res://features/hollow/glen/record.gd")
const G := R.GARDEN
const N := G.NEST
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, detail: String) -> void:
	if ok:
		print("PASS: ",detail)
	else:
		push_error("FAIL: "+detail)
		failures += 1

func _run() -> void:
	var d := G.new_garden(1860)
	_check(R.valid(d) and not N.eligible(d) and G.apply(d,"met_mouse") == "", "Undiscovered gardens have no implied meeting")
	G.apply(d,"arrive")
	var old := d.duplicate(true)
	old.erase("memories")
	old.erase("nest")
	_check(R.valid(old),"An old seed case needs no extra data")
	G.KEPT.upgrade(old)
	_check(old.memories.is_empty(),"Nothing is retroactively awarded")
	_check(G.apply(d,"share_seed",-1,"1111") == "" and G.apply(d,"plant",2,"0000") != "" and N.eligible(d),"A new pot invites a wild neighbour")
	var before := d.duplicate(true)
	_check(G.apply(d,"share_seed",-1,"2222") == "" and before == d,"Sharing uses a real known packet")
	_check(G.apply(d,"met_mouse") != "" and G.apply(d,"met_mouse") == "" and N.shareable(d),"Recognition has no score")
	_check(G.apply(d,"share_seed",-1,"1111") != "" and N.pending(d) and not N.ready(d),"A real seed has changed paws")
	var note: String = d.nest.gift
	_check(note != "" and d.lines.has("1111") and not d.lines.has(note) and R.valid(d),"No packet consumed and no hidden reward in the book")
	var json_copy: Dictionary = JSON.parse_string(JSON.stringify(d))
	_check(R.valid(json_copy),"A sealed parcel survives the save format")
	var stepped: Dictionary = R.normalize(json_copy)
	_check(d == stepped,"The packed state is exact including the donor")
	var future := d.duplicate(true)
	G.advance(d,d.minute + N.WAIT - 1)
	var copy := d.duplicate(true)
	_check(G.apply(d,"take_seed") == "" and G.apply(d,"share_seed",-1,"0000") == "" and copy == d,"No early arrival or overwritten gift")
	G.advance(d,d.minute+1)
	for i in N.WAIT:
		G.advance(stepped,stepped.minute+1)
	_check(d == stepped and N.ready(d),"One jump behaves like ordinary time")
	G.advance(future,future.minute + 4*G.H.YEAR+13*G.DAY)
	_check(N.ready(future) and future.nest.gift == note and not future.memories.has("mouse"),"A missed year cannot lose or claim a parcel")
	_check(G.apply(d,"take_seed") != "" and G.apply(d,"take_seed") == "" and R.valid(d) and not N.shareable(d),"Once by hand, never twice")
	_check(d.selected == note and d.memories.mouse.line == note and d.lines[note].mother == "1111","Her seed can be planted and has real ancestry")
	G.apply(d,"pollen",3)
	G.apply(d,"cross",0,1)
	G.apply(d,"picnic")
	var legacy := d.duplicate(true)
	legacy.erase("memories")
	G.KEPT.upgrade(legacy)
	_check(R.valid(legacy) and not legacy.memories.has("jam") and legacy.memories.has("flower"),"Preserve known dates without inventing a shared bun")
	var first: Dictionary = d.memories.mouse.duplicate(true)
	var days_ok := true
	for i in 18:
		G.advance(d,d.minute+G.DAY)
		var sent := G.apply(d,"share_seed",-1,d.selected)
		G.advance(d,d.minute+N.WAIT)
		days_ok = days_ok and sent != "" and R.valid(d) and G.apply(d,"take_seed") != "" and R.valid(d)
	_check(days_ok and d.memories.mouse == first,"New seasonal crossings do not replace the first keepsake")
	for item in [{"gift":"ZZZZ","trait":1},{"met":-2},{"offered":d.minute+1},{"collected":10.5},{"visits":0}]:
		var bad := d.duplicate(true)
		bad.nest.merge(item,true)
		_check(not R.valid(bad),"Reject inconsistent cache "+str(item))
	for item in [null,{"wing":{}},{"flower":{"day":0,"line":"0000"}},{"mouse":{"day":22,"line":"0000"}}]:
		var bad := d.duplicate(true)
		bad.memories = item
		_check(not R.valid(bad),"Reject a false memory")
	quit(1 if failures else 0)
