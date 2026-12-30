extends "res://tests/test_glen_reach_signs.gd"
## Moving compass and saved poses have the same table as the real walk.
const BANK := preload("res://features/hollow/glen/land/workbank.gd")
const FOOT := BANK.SHAPE
const TRAIL := preload("res://features/hollow/glen/land/river_trail.gd")

func _run() -> void:
	var front := BANK.player_mount().origin
	var other := MAP.position_on(FOOT.to_route(Vector2(.1,-2.4)))
	var tray := BANK.press_mount().origin
	var d := {"restoration":2,"river":{"timber":1,"living":-1}}
	_check(FOOT.gap(_xz(front))>.34 and TRAIL.contains(d,front),"Feet clear the front edge")
	for mark: Vector2 in [Vector2.ZERO,Vector2(.04,.1),FOOT.SEATS[0],FOOT.SEATS[1],Vector2(1.15,-.72),Vector2(-1.15,-1.3)]:
		var where := MAP.position_on(FOOT.to_route(mark))
		var safe := TRAIL.safe(d,where)
		_check(not TRAIL.contains(d,where) and TRAIL.contains(d,safe) and FOOT.gap(_xz(safe)) > .347 and safe.distance_to(where) < 1.35,
			"Old positions clear the workbench and stay on its bank "+str(mark))
	_check(not FOOT.clear_line(_xz(other),_xz(front)) and not TRAIL.contains(d,tray),"The table blocks a straight shortcut")
	for point: Vector3 in [other,_at(94.68,-37.1),_at(93.8,-43.2),_at(90.5,-33.0),_at(91.5,-43.0)]:
		for direction in 2:
			_walk(front if direction else point,point if direction else front,true,false)
	_walk(_at(90.5,-33.0),_at(92,-43),false,true)
	for north in 2:
		var across := MAP.bridge_ends(north)[0]
		_walk(across,front,north == 0,north == 1)
	print("Dye press route checks ",checks," failures ",failures)
	quit(1 if failures else 0)
