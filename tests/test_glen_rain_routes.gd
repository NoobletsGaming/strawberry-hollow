extends "res://tests/test_glen_rain_book.gd"
## Compass, saved feet and collision must agree on the ledges and both
## sides of a pool. Check each segment, not only an attractive endpoint.
const TRAIL := preload("res://features/hollow/glen/land/river_trail.gd")
const MAP := TRAIL.MAP
const S := MAP.RAIN

func _line(d: Dictionary, a: Vector3, b: Vector3) -> bool:
	var marks := TRAIL.points(d,a,b,[],[])
	if marks.is_empty() or marks[-1] != b:
		print("lost ",a," -> ",b,": ",marks)
		return false
	for m: Vector3 in marks:
		var start := Vector2(a.x,a.z)
		var end := Vector2(m.x,m.z)
		if not S.clear_line(start,end) or not TRAIL.ROUTE._travel_line(start,end,d.river.timber>=0,d.river.living>=0):
			print("unclear ",a," -> ",m," route ",marks)
			return false
		var count := maxi(1,ceili(start.distance_to(end)/.1))
		for j in count+1:
			var p := start.lerp(end,float(j)/count)
			if S.gap(p)<.33 or not TRAIL.contains(d,MAP.position_on(p)):
				print("blocked ",p," on ",a," -> ",m)
				return false
		a = m
	return true

func _run() -> void:
	var d := _east()
	var spots := [S.LEAF,S.STONE,S.LAUNCH,S.WATCH,S.LOOK,S.TURN,-S.STONE*Vector2(1,-1)]
	for p: Vector2 in spots:
		var at := S.point(p)
		_check(TRAIL.contains(d,at) and TRAIL.safe(d,at).distance_to(at)<.07,"Point beside the water "+str(p))
	_check(not TRAIL.contains(d,S.ORIGIN) and not TRAIL.contains(d,S.ORIGIN+Vector3(1.1,.28,-5.8)),"No walk through the stem or pools")
	for p: Vector2 in [Vector2.ZERO,Vector2(-1.1,-5.71),Vector2(1.01,-3.25),Vector2(0,-7.11),Vector2(.57,-.8)]:
		var blocked := S.point(p)
		var safe := TRAIL.safe(d,blocked)
		_check(TRAIL.contains(d,safe) and safe.distance_to(blocked)<2.60 and TRAIL.safe(d,safe).distance_to(safe)<.002,"Safe after interruption at "+str(p))
	var began := Time.get_ticks_usec()
	var trials := 0
	for a: Vector2 in spots:
		for b: Vector2 in spots:
			if a != b:
				trials += 1
				_check(_line(d,S.point(a),S.point(b)),"Between stations "+str(a)+" to "+str(b))
	for point: Vector2 in [Vector2(96.7,-33.1),Vector2(100.1,-41.6),Vector2(90.2,-33.4),Vector2(111.17,-36.1)]:
		for loc: Vector2 in [S.LEAF,S.WATCH]:
			trials += 2
			_check(_line(d,MAP.position_on(point),S.point(loc)) and _line(d,S.point(loc),MAP.position_on(point)),"Both ways from "+str(point))
	print("ROUTES ",trials," us/route ",(Time.get_ticks_usec()-began)/maxi(trials,1))
	var west := MAP.position_on(Vector2(78.8,-37.2))
	for only in 2:
		d.river.timber = d.minute if only==0 else -1
		d.river.living = d.minute if only==1 else -1
		_check(_line(d,west,S.point(S.LEAF)) and _line(d,S.point(S.WATCH),west),"Either crossing is sufficient "+str(only))
	d.river.living = -1
	_check(not TRAIL.contains(d,S.point(S.LEAF)) and TRAIL.safe(d,S.point(S.WATCH)).x < 83.0 \
		and TRAIL.points(d,west,S.point(S.LEAF),[],[]).is_empty(),"A rewind cannot strand the player behind a closed bridge")
	quit(1 if failures else 0)
