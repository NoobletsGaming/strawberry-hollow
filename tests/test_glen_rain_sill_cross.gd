extends "res://tests/test_glen_rain_margin.gd"
## A live, watered margin can be a mother. The first impressions and the
## original flower memory remain receipts, even after a later cross.


func _cross_garden() -> Dictionary:
	var d := _shaped()
	if d.is_empty():
		return {}
	if not _check_step(d,"sill_sow",0,[0,"1111"]) or not _check_step(d,"sill_sow",1,[0,"0000"]) \
			or not _check_step(d,"rain_bowl") or not _check_step(d,"rain_tip",0):
		return {}
	if not G.advance(d,int(d.minute)+S.UNFURL):
		return {}
	if not _check_step(d,"sill_print",0,[1,"hum"]) or not _check_step(d,"sill_print",1,[1,"look"]):
		return {}
	# First earn a different child at home, so its memory predates the rain cross.
	if not _check_step(d,"reed",3) or not _check_step(d,"pollen",3) or not _check_step(d,"cross",0,1):
		return {}
	if not _check_step(d,"sill_pollen",1,[1,"look",""]):
		return {}
	return d


func _add_child(d: Dictionary, mother: String, donor: String, locus: int) -> void:
	var child := G.BOOK.cross(mother,donor,locus)
	if child!="" and not d.lines.has(child):
		d.lines[child] = {"mother":mother,"donor":donor,"locus":locus,"day":G.day(d)}


func _full_book(d: Dictionary) -> void:
	# Original wild lines have no parents. Never make a root its own donor.
	for code: String in G.BOOK.ROOTS:
		if not d.lines.has(code):
			d.lines[code] = {}
	# Build all 6^4 valid lines in parent order without replacing any entry.
	for a in 6:
		for b in 6:
			_add_child(d,G.BOOK.ROOTS[a],G.BOOK.ROOTS[b],1)
	for a in 6:
		for b in 6:
			for c in 6:
				var mother := "%d%d%d%d" % [a,b,a,a]
				_add_child(d,mother,G.BOOK.ROOTS[c],2)
	for a in 6:
		for b in 6:
			for c in 6:
				for e in 6:
					var mother := "%d%d%d%d" % [a,b,c,a]
					_add_child(d,mother,G.BOOK.ROOTS[e],3)


func _run() -> void:
	var d := _cross_garden()
	if d.is_empty():
		quit(1)
		return
	var first: Dictionary = d.memories["flower"].duplicate(true)
	var prints: Array = d[S.KEY].prints.duplicate(true)
	var options := S.crosses(d,0)
	_check(first.line=="0100" and d.brush=="0000" and S.both(d) and options.size()==3 \
		and options[0]=={"code":"1011","locus":1} and options[1]=={"code":"1101","locus":2} \
		and options[2]=={"code":"1110","locus":3} and S.crosses(d,1).is_empty(),
		"Only new children of the live mother and genuine pollen are offered")
	if options.size()!=3:
		quit(1)
		return
	var request := [1,"hum","0000",1,"1011"]
	for bad: Variant in [null,false,{},[],[1],[1,"hum","0000",1], \
			[false,"hum","0000",1,"1011"],[1.0,"hum","0000",1,"1011"], \
			[0,"hum","0000",1,"1011"],[1,"look","0000",1,"1011"], \
			[1,"hum","1111",1,"1011"],[1,"hum","0000",false,"1011"], \
			[1,"hum","0000",1.0,"1011"],[1,"hum","0000",0,"1011"], \
			[1,"hum","0000",2,"1011"],[1,"hum","0000",1,"1111"], \
			[1,"hum","0000",1,"1011",0]]:
		_check(_reject(d,"sill_cross",0,bad),"Invalid cross is inert: %s" % str(bad))
	_check(_reject(d,"sill_cross",-1,request) and _reject(d,"sill_cross",2,request),"Only a real bank can be a mother")

	for option: Dictionary in options:
		var branch := d.duplicate(true)
		var arg := [1,"hum","0000",option.locus,option.code]
		var expected := d.duplicate(true)
		expected.lines[option.code] = {"mother":"1111","donor":"0000","locus":option.locus,"day":G.day(d)}
		expected.selected = option.code
		expected.brush = ""
		_check_step(branch,"sill_cross",0,arg)
		_check(branch==expected and branch.memories["flower"]==first and branch[S.KEY].prints==prints \
			and _reject(branch,"sill_cross",0,arg), "A cross writes only its new line and consumes the brush")
		# Even with real pollen again, a known child cannot overwrite its parents.
		_check_step(branch,"sill_pollen",1,[1,"look",""])
		_check(_reject(branch,"sill_cross",0,arg) and not S.crosses(branch,0).any(
			func(row): return row.code==option.code),"A known child and its original proof stay unchanged")

	var unpaired := d.duplicate(true)
	unpaired[S.KEY].prints[1] = {}
	_check(S.crosses(unpaired,0).is_empty() and _reject(unpaired,"sill_cross",0,request),"Both impressions are required")
	var dry := d.duplicate(true)
	dry[S.KEY].beds[0].wet = -1
	_check(S.crosses(dry,0).is_empty() and _reject(dry,"sill_cross",0,request),"A dry replacement cannot be crossed")
	var replant := d.duplicate(true)
	if not _check_step(replant,"sill_sow",0,[1,"0100"]):
		quit(1)
		return
	_check(S.crosses(replant,0).is_empty() and _reject(replant,"sill_cross",0,request) \
		and replant[S.KEY].prints==prints,"A replant invalidates the old preview without erasing its print")
	# A later, genuinely grown replacement supplies its own traits, never the
	# old impression's. First learn 1110 by crossing the original flower.
	var later := d.duplicate(true)
	if not _check_step(later,"sill_cross",0,[1,"hum","0000",3,"1110"]) \
			or not _check_step(later,"sill_sow",0,[1,"1110"]) \
			or not _check_step(later,"rain_bowl") or not _check_step(later,"rain_tip",0):
		quit(1)
		return
	if not G.advance(later,int(later.minute)+S.UNFURL) or not _check_step(later,"sill_pollen",1,[1,"look",""]):
		quit(1)
		return
	var later_options := S.crosses(later,0)
	_check(later_options.has({"code":"1010","locus":1}) and _reject(later,"sill_cross",0,request),
		"A wet replacement supplies the current mother and rejects the old revision")
	if not _check_step(later,"sill_cross",0,[2,"hum","0000",1,"1010"]):
		quit(1)
		return
	_check(later.lines["1010"].mother=="1110" and later.lines["1010"].donor=="0000" \
		and later[S.KEY].prints==prints and later.memories["flower"]==first,
		"A later cross records the living mother and preserves the first impressions")
	var held := d.duplicate(true)
	if not _check_step(held,"find_cups") or not _check_step(held,"pinch_shoot",0,"0000") \
			or not _check_step(held,"lift_shoot",0):
		quit(1)
		return
	_check(not W.free_hands(held) and _reject(held,"sill_cross",0,request),"The real command path requires free hands")
	var afloat := d.duplicate(true)
	if not _check_step(afloat,"rain_launch",0,[0,"0000",0,""]):
		quit(1)
		return
	_check(S.crosses(afloat,0).is_empty() and _reject(afloat,"sill_cross",0,request),"No crossing during a boat trip")

	var full := d.duplicate(true)
	_full_book(full)
	_check(full.lines.size()==G.BOOK.LIMIT and _json(full) and S.crosses(full,0).is_empty() \
		and _reject(full,"sill_cross",0,request) and full.memories["flower"]==first,
		"A full seed book never replaces a line or first memory")
	print("GLEN RAIN SILL CROSS ","PASS" if failures==0 else "FAIL")
	quit(1 if failures else 0)
