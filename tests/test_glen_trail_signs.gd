extends "res://tests/sandboxed_test.gd"
const SEAM := preload("res://features/hollow/glen/land/trail_signs.gd")
const LAND := preload("res://features/hollow/glen/land/clearing.gd")
const WATER := preload("res://features/hollow/glen/land/bank_water.gd")
const GATE := Vector3(31.65,2.2,-35.4)
var failures := 0
var checks := 0

func _check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		push_error(label)
		failures += 1
	return ok

func _walk(a: Vector3, b: Vector3) -> void:
	var p := a
	for i in 256:
		var route := SEAM.points(p,b,2)
		if not _check(not route.is_empty() and route[-1] == b,"Destination lost %s at %s" % [b,p]):
			return
		if SEAM._xz(p).distance_to(SEAM._xz(b)) < .22:
			return
		var dir := route[0]-p
		dir.y = 0
		p += dir.limit_length(.239)
		if not _check(LAND.contains(p,2),"Path left the walk %s to %s at %s near %s" % [a,b,p,route[0]]):
			return
		for prop: Vector3 in [SEAM.PROPS.MILL,SEAM.PROPS.CASE_POS,SEAM.PROPS.TABLE]:
			if prop not in [a,b] and not _check(SEAM._xz(p).distance_to(SEAM._xz(prop)) > .71,"Prop at %s crosses route %s to %s / %s" % [prop,a,b,p]):
				return
	_check(false,"Stuck %s to %s at %s" % [a,b,p])

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var sharp := Vector3(37.5,2.2,-37.8)
	var hill := LAND.resident()
	var tea := SEAM.PROPS.TABLE
	var seat := LAND.field_seat().origin
	var case := SEAM.PROPS.CASE_POS
	var plants := [GATE,tea,case,SEAM.PROPS.MILL,sharp,Vector3(35,2.2,-30),Vector3(47.7,2.2,-30)]
	var pools := [seat,hill,WATER.diverter(),WATER.view(),WATER.moonfern(),LAND.BANK.still_view()]
	_check(SEAM.points(GATE,hill,1).is_empty(),"Cannot cut across the sealed field")
	_check(SEAM.points(Vector3.INF,hill,2).is_empty(),"A non-finite start is unusable")
	_check(SEAM.points(GATE,SEAM.PROPS.MILL,0) == PackedVector3Array([SEAM.PROPS.MILL]),"Direct route to a wheel")
	var all: Array = plants+pools
	var start := Time.get_ticks_usec()
	for a: Vector3 in all:
		for b: Vector3 in all:
			if a != b:
				_walk(a,b)
	print("Trail checks ",checks," in ",(Time.get_ticks_usec()-start)*.001," ms")
	quit(1 if failures else 0)
