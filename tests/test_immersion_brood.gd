extends "res://tests/sandboxed_test.gd"
const B := preload("res://features/hollow/immersion/family/brood.gd")
const YEAR := preload("res://features/hollow/immersion/year.gd")
var errors := 0
var cases := 0

func _expect(ok: bool, detail: String) -> void:
	cases += 1
	if not ok:
		errors += 1
		if errors<8:
			push_error(detail)


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var year := YEAR.new()
	var view := B.new()
	var made := {"rack":20,"stool":5}
	var pages := [{"id":"glen_kept_oak","day":1,"code":"hazel:w"},
		{"id":"glen_kept_flower","day":10,"code":"5055"}]
	var copy := pages.duplicate(true)
	for d in 84*5:
		year.read(d)
		view.today(year,false,{},[])
		_expect(view.maturity<0. and not view.settled and not view.visiting(7.)
				and view.flower=="" and view.cloth==-1,"An empty adventure %s"%d)
		view.today(year,true,made,[])
		var annual := d%84
		var exists := annual>=19 and annual<=41 and (annual<36 or d%3!=1)
		_expect(view.visiting(7.26)==exists and view.visiting(17.)==exists,
				"Seasons and visits on day %s"%d)
		_expect(view.visiting(14.)==(exists and annual<36) and not view.visiting(NAN),
				"Independent return on day %s"%d)
		_expect(view.maturity<=1. and (not view.visiting(8.) or not year.nesting()),
				"An empty cradle during construction")
		view.today(year,false,made,pages)
		_expect(view.flower==("5055" if d>10 else "") and view.cloth==20 and view.settled==(d>10),
				"Only a real earlier page can leave a petal")
	_expect(pages==copy and made=={"rack":20,"stool":5},"Pages and workshop intact")
	for code in 24:
		view.today(year,false,{"stool": float(code),"rack":-1},[])
		_expect(view.cloth==code,"Old codes and JSON numbers")
	for bad in [-2,24,45,INF,NAN,20.25,null,false,"7",{},[]]:
		view.today(year,false,{"rack":bad,"stool":bad},[bad,{"id":"glen_kept_flower","day":bad,"code":bad}])
		_expect(view.cloth==-1 and view.flower=="" and not view.settled,"Invalid signs are absent")
	year.read(28)
	view.today(year,false,{"rack":3},[])
	_expect(view.cloth==3 and view.maturity<0.,"A stool alone never makes the garden bloom")
	print("Brood ",cases," checks, ",errors," failures.")
	quit(int(errors>0))
