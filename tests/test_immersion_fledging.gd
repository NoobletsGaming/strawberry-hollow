extends "res://tests/sandboxed_test.gd"
## Autumn depends on the date attached to the family’s pressed flower,
## never whether the player attended an evening or watched the first flight.
const PLUME := preload("res://features/hollow/immersion/family/down.gd")
const SCRAP := preload("res://features/hollow/immersion/family/remnant.gd")
const BROOD := preload("res://features/hollow/immersion/family/brood.gd")
const YEAR := preload("res://features/hollow/immersion/year.gd")
var checks := 0
var errors := 0


func _initialize() -> void:
	call_deferred("_run")


func _expect(ok: bool, why: String) -> void:
	checks+=1
	if not ok:
		errors+=1
		if errors<6:
			push_error(why)


func _first() -> void:
	var family:=BROOD.new()
	var calendar:=YEAR.new()
	var page := {"id":"glen_kept_flower","day":35,"code":"0100"}
	for date in 252:
		calendar.read(date)
		var day := date%84
		var stage := 3 if day<47 else (2 if day<53 else 1)
		for when: int in [-1,date,date+1,date-day+35,date-day+36,0]:
			var entry := page.duplicate()
			entry.day=float(when)
			var saved := entry.duplicate()
			family.today(calendar,true,{},[entry])
			var expected := day>=42 and day<53 and when>=0 and when<date-day+36
			var on := PLUME.eligible(calendar,stage,family.flower_day)
			_expect(expected==on and entry==saved,"First cross, unmodified and within the season")
			if not on:
				continue
			_expect(family.maturity<.0 and family.flower_day==when,"Autumn follows the independent bird")
			_expect(not PLUME.eligible(calendar,0,when),"No sign after the cradle is gone")
	calendar.read(47)
	for entry: Variant in [null,true,{},[],{"id":"glen_kept_flower","day":NAN,"code":"0000"},
			{"id":"glen_kept_flower","day":10.1,"code":"0000"},
			{"id":"glen_kept_flower","day":9,"code":"bad"},
			{"id":"unrelated","day":2,"code":"0100"}]:
		family.today(calendar,true,{"stool":21},[entry])
		_expect(family.flower_day==-1 and not PLUME.eligible(calendar,2,family.flower_day),
			"Even a garden and an oak cloth do not invent an earlier crossing")


func _plumage() -> void:
	var body := PLUME.form()
	var arrays := body.surface_get_arrays(0)
	var p: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var ids: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var shortest := INF
	var alignment := INF
	for j in p.size():
		_expect(p[j].is_finite() and n[j].is_finite() and absf(n[j].length()-1.)<.0001,
			"Stable points and normals")
	for j in range(0,ids.size(),3):
		var a:=ids[j]
		var b:=ids[j+1]
		var c:=ids[j+2]
		var face:=(p[c]-p[a]).cross(p[b]-p[a])
		shortest=minf(shortest,face.length())
		alignment=minf(alignment,face.normalized().dot((n[a]+n[b]+n[c]).normalized()))
	print("FEATHER triangles ",ids.size()/3.," min area x2 ",shortest," axis ",alignment)
	_expect(shortest>.00000001 and alignment>-.0001,"No collapsed or reversed surfaces")
	_expect(body.get_surface_count()==1 and ids.size()<2100,"A single small surface")
	for t in 81:
		var v := float(t)/80.
		var actual := PLUME._basis()*PLUME._spine(v)
		var expected := Vector3.ZERO.bezier_interpolate(PLUME.FIRST,PLUME.SECOND,PLUME.TIP,v)
		_expect(actual.distance_to(expected)<.000001,"The quill fits its attachment")


func _rim() -> void:
	var rim:=SCRAP.new()
	var plume:=PLUME.new()
	root.add_child(rim)
	root.add_child(plume)
	var narrowest:=INF
	for step in [2,3]:
		plume.seat(rim,step,12)
		var pin:=plume.position
		_expect(plume.source_day==12 and plume.visible and plume.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
			"One visible anchored plume")
		var start:=plume.tip()
		var last:=start
		var peak:=.0
		var speed:=.0
		for i in 360:
			plume.stir(1./30.,.94,1. if i>167 else .0)
			var here:=plume.tip()
			peak=maxf(peak,here.distance_to(start))
			speed=maxf(speed,here.distance_to(last))
			last=here
			_expect(here.is_finite() and plume.position==pin,"Wind and rain leave the shaft anchored")
		print("FEATHER stage ",step," drift ",peak," step ",speed)
		_expect(peak>.014 and peak<.067 and speed<.01 and plume._wet>.99,"Soft, limited drift")
		plume.stir(INF,1.,1.)
		plume.stir(.1,NAN,.2)
		_expect(plume.tip().is_equal_approx(last),"Skip an unusable input")
		plume.lens(plume.position,plume.position+Vector3.LEFT)
		_expect(not plume.visible and plume.source_day==12,"A close lens hides only the detail")
		plume.lens(Vector3.INF,Vector3.INF)
		_expect(plume.visible and plume.tip().is_equal_approx(last),"Restore the same state after a turn")
		for ix in 14:
			for iy in 12:
				var uv:=Vector2(float(ix)/13.,float(iy)/11.)
				var cloth:=rim._cloth_at(uv.x,uv.y,step,.012)
				var petal:=rim._petal_at(uv.x,uv.y,step,"0100")
				for i in 9:
					var at := plume.position-PLUME.MARK+plume.basis*PLUME._spine(float(i)*.125)
					narrowest=minf(narrowest,minf(at.distance_to(cloth),at.distance_to(petal)))
	print("FEATHER gap to the petal or thread ",narrowest)
	_expect(narrowest>.058,"Leave both earlier traces in view")
	plume.empty()
	plume.lens(Vector3.INF,Vector3.INF)
	_expect(not plume.visible and plume.source_day==-1,"A cutaway cannot bring back the old feather")
	rim.free()
	plume.free()


func _run() -> void:
	_first()
	_plumage()
	_rim()
	print("FLEDGING ",checks," checks, ",errors," failures")
	quit(int(errors>0))
