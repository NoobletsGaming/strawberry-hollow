extends "res://tests/sandboxed_test.gd"
const REC := preload("res://features/hollow/glen/record.gd")
const G := REC.GARDEN
const B := REC.BOOK
var failed := 0

func _check(ok: bool, words: String) -> void:
	if ok:
		print("PASS: ",words)
	else:
		failed += 1
		push_error("FAIL: "+words)

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var start := 1860
	var d := G.new_garden(start)
	_check(REC.valid(d) and REC.valid(JSON.parse_string(JSON.stringify(d))),"Fresh garden is JSON safe")
	_check(B.cross("0000","1111",1) == "0100" and B.title("0100") == "Bumblecup" \
		and B.cross("1111","0000",1) == "1011" and B.feeds("0100","bee") and not B.feeds("1011","bee"),"Parent direction changes access")
	_check(B.cross("3333","2222",1) == "3233" and B.title("3233") == "Pyjamas" \
		and B.cross("2222","0000",1) == "2022" and B.title("2022") == "Last Light" \
		and B.cross("2022","4444",3) == "2024" and B.title("2024") == "Freckles", "All four star-seam examples")
	var matched := true
	for code in B.ROOTS:
		for donor in B.ROOTS:
			for guest in G.ACTORS:
				matched = matched and B.feeds(code,guest) == B.feeds(B.cross(code,donor,3),guest)
	_check(matched,"Appearance never gates feeding")
	_check(G.apply(d,"arrive") != "" and G.apply(d,"pollen",3) != "" and G.apply(d,"cross",0,1) != "" \
		and G.apply(d,"plant",1,d.selected) != "" and REC.valid(d),"Make a line without consuming either parent")
	var first := d.duplicate(true)
	first.erase("labels")
	_check(REC.valid(first) and G.title(first,"0100") == "Bumblecup","Original books need no written names")
	_check(G.apply(d,"name",-1,{"code":"0100","label":"Honey shoes"}) != "" \
		and G.apply(d,"choose",-1,"0000") != "" and G.apply(d,"choose",-1,"0100") != "" \
		and G.title(d,d.selected) == "Honey shoes" and B.title("0100") == "Bumblecup" \
		and G.title(G.new_garden(start),"0100") == "Bumblecup","A name lives only in this book")
	var damaged := d.duplicate(true)
	damaged.labels["5050"] = "Mystery"
	_check(not REC.valid(damaged),"A name cannot invent a lineage")
	var before := d.duplicate(true)
	_check(G.apply(d,"name",-1,{"code":"0100","label":"x".repeat(19)}) == "" \
		and G.apply(d,"name",-1,{"code":"0100","label":"N\nana"}) == "" \
		and G.apply(d,"name",-1,{"code":"2222","label":"Unknown"}) == "" \
		and G.apply(d,"choose",-1,"x") == "" and d == before,"Malformed labels and unknown seeds do not change a garden")
	_check(G.apply(d,"cross",0,0) == "" and G.apply(d,"plant",1,"2222") == "" \
		and G.apply(d,"paint",-1,[8]) == "" and d == before,"Rejected choices have no effect")
	var stepped := d.duplicate(true)
	for minute in range(start+1,start+2881):
		G.advance(stepped,minute)
	G.advance(d,start+2880)
	_check(d == stepped and G.mature(d.beds[1]) and G.thirsty(d.beds[1]),"Sleep and ordinary minutes agree")
	_check(G.apply(d,"water",1) != "" and G.mature(d.beds[1]) and not G.thirsty(d.beds[1]),"Dry never means lost")
	_check(G.apply(d,"tickle",6) != "" and G.apply(d,"mend") != "" and G.apply(d,"brush") != "" \
		and G.apply(d,"mend") != "" and G.apply(d,"mend") != "" and d.restoration == 3,"Leaf, visitor and breeding restore the rill")
	_check(G.apply(d,"tea") != "" and G.apply(d,"deliver",-1,"0100") != "" and d.shared.has("0100"),"Tea and a cutting for the postman")
	var wing := [7,3,2,2,3,7,7,3,2,2,3,7]
	_check(G.apply(d,"paint",-1,wing) != "" and d.paint == wing and d.friends.butterfly == 1,"Remember the wings")
	G.advance(d,start+90*G.DAY)
	_check(REC.valid(d) and d.beds[3].drink > 0 and d.paint == wing and d.friends.butterfly == 1,"A quiet year leaves no debt")
	var stored: Dictionary = JSON.parse_string(JSON.stringify(d))
	_check(REC.valid(stored) and REC.normalize(stored) == d,"Save round-trip retains ancestry and repair")
	stored.beds[1].age = 24.1
	_check(not REC.valid(stored),"Reject a fractional growth age")
	stored = d.duplicate(true)
	stored.lines["0100"].donor = "0000"
	_check(not REC.valid(stored),"Reject an inconsistent parent line")
	quit(1 if failed else 0)
