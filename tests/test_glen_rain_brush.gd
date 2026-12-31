extends "res://tests/sandboxed_test.gd"
## Rehearse both hand approaches, the visible pollen and the cleanup.
const GRAIN := preload("res://features/hollow/glen/rain/grain.gd")
const CASE := preload("res://features/hollow/glen/blooms/seed_case.gd")
var count := 0
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, detail: String) -> void:
	count += 1
	if not ok:
		failures += 1
		if failures<=4:
			push_error("FAIL: "+detail)

func _pose(g: GRAIN, side: int, size_y: float, season: int) -> void:
	var s := -1. if side==0 else 1.
	var soil := Vector3(s*1.7,.24,-4.55)
	var head := soil+Vector3(.009,size_y,-.008)
	var grip := GRAIN.cross_grip(head,soil+Vector3(.215*s,.53,-.244))
	var tube := g._motes.multimesh
	for step in 125:
		var t := step*.01
		var effort := smoothstep(.0,.52,t)*(1.-smoothstep(.68,1.18,t))
		var hand := (soil+Vector3(0.,.19,-.12)).lerp(grip,effort)
		g.show_at("cross","2134",t,hand,head,season)
		var tip: Vector3 = g._brush.transform*CASE.brush_tip()
		_check(g._brush.visible and not g._seed.visible and g._brush.position.is_equal_approx(hand),
				"Only the brush is held")
		_check(tip.is_finite() and absf(hand.distance_to(tip)-GRAIN.BRUSH_REACH)<.00001,
				"A fixed length, even at the edge of the stroke")
		if step<=12 or step>=112:
			_check(tip.y>head.y and tip.distance_to(head)>.075,"Tip lifted during approach")
		if step>=54 and step<=66:
			_check(tip.distance_to(head)<.0001,"Bristles against the real crown")
		if step<=58 or step>=98:
			_check(tube.visible_instance_count==0,"No pollen before contact or after it settles")
		elif step>=69 and step<=86:
			_check(tube.visible_instance_count==GRAIN.COUNT,"Seven grains pass together")
		for i in tube.visible_instance_count:
			_check(g.poses[i].origin.distance_to(head)<.052,"Released pollen stays with the flower")
	var old := g._brush
	g.show_at("sow","1111",.11,head,soil,season)
	_check(not old.visible and g._seed.visible,"Return the brush for an ordinary planting")
	g.show_at("cross","2134",.6,grip,head,season)
	_check(g._brush==old and old.visible,"Reuse the same brush")
	g.show_at("cross","2134",.6,Vector3.INF,head,season)
	_check(not g.visible and not old.visible and tube.visible_instance_count==0,"Withdraw on a missing hand")

func _run() -> void:
	var g := GRAIN.new()
	root.add_child(g)
	g.setup()
	for side in 2:
		for height in [.102,.147,.18,.215,.24]:
			for season in 4:
				_pose(g,side,height,season)
	g.free()
	print("Bank brush checks ",count," failures ",failures)
	quit(1 if failures>0 else 0)
