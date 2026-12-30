extends "res://tests/sandboxed_test.gd"
## Geography and geometry checks for the decorative Rainwood rim.

const WOOD := preload("res://features/hollow/glen/land/rain_wood.gd")
const GROWTH := preload("res://features/hollow/glen/land/rain_wood_growth.gd")
const MAP := preload("res://features/hollow/glen/land/reach_map.gd")
const SCULPT := preload("res://features/hollow/glen/land/sculpt.gd")

var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		if failures < 15:
			push_error("FAIL: " + label)

func _run() -> void:
	for path: Array in [MAP.RAIN_NORTH, MAP.RAIN_SOUTH, MAP.RAIN_BYPASS]:
		for j in path.size()-1:
			var a: Vector2 = path[j]
			var b: Vector2 = path[j+1]
			for k in 17:
				var p := a.lerp(b, float(k)/16.0)
				_check(is_zero_approx(GROWTH.ridge_weight(p)), "The wooded rise stays off the walk")
				_check(not WOOD._clear(p, 0.0), "Plants leave the walk clear")
	for view: Vector2 in MAP.RAIN_VIEWS:
		_check(not WOOD._clear(view, 0.0), "Plants leave the camera marks clear")
	for trees: Array in [WOOD.NEAR_TREES, WOOD.MID_TREES, WOOD.FAR_TREES]:
		for p: Vector2 in trees:
			_check(MAP.trail_distance(p) > 2.0, "Tree bases are outside the walk")
			_check(p.distance_to(MAP.RAIN_TREE) > 3.0, "The old tree remains distinct")
			_check(GROWTH.floor_at(p).is_finite(), "Tree footing is finite")
	var open := Vector2(109.0, -37.0)
	var rise := Vector2(126.0, -37.0)
	_check(is_zero_approx(GROWTH.ridge_weight(open)), "The work surface is unchanged")
	_check(GROWTH.ridge_height(rise) > MAP.turf_height(rise)+2.0, "The far rise closes the horizon")
	var s := SCULPT.new()
	GROWTH.tree(s, WOOD.NEAR_TREES[0], 0, true)
	_check(s.wood.count > 100 and s.foliage.count > 100 and s.moss.count > 100, "Near tree has bark, crown and moss")
	_check(s.wood.count+s.foliage.count+s.moss.count < 16000, "One near tree stays within its vertex budget")
	GROWTH.mound(s, Vector2(115.0, -38.0), Vector2(0.9, 1.1), 0.27, 1.2)
	GROWTH.clover(s, GROWTH.floor_at(Vector2(115.0, -38.0), 0.16), 0.65, 1.2, Color.GREEN)
	_check(s.herbs.count > 0, "Clover has a rooted stem")
	print("Rainwood checks ", checks, " failures ", failures)
	quit(1 if failures else 0)
