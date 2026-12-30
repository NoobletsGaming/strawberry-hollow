extends "res://tests/sandboxed_test.gd"
## Geometry and placement checks for the optional rain-bank planting.

const VELVET := preload("res://features/hollow/glen/rain/velvet.gd")
const RILL := preload("res://features/hollow/glen/rain/runnels.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, detail: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: " + detail)

func _run() -> void:
	var rill := RILL.new()
	# The height field only needs its three paths. Avoid building the water,
	# stone and full bark mesh for this planting-only check.
	for side: int in [0, -1, 1]:
		rill._paths.append(rill._path(side))
	root.add_child(rill)
	var velvet := VELVET.new()
	rill.add_child(velvet)
	velvet.setup(rill)
	var stats: Dictionary = velvet.stats()
	print("RAIN MOSS ",stats)
	var sites: Dictionary = velvet.sites()
	_check(int(stats.pads) >= 20, "Moss cushions cover the banks")
	_check(int(stats.plants) >= 30, "The banks have curled shoots and blossoms")
	_check(int(stats.triangles) > 0 and int(stats.triangles) <= VELVET.BUDGET, "The planting stays within its triangle budget")
	_check(int(stats.draws) >= 3 and int(stats.draws) <= 6, "Planting uses at most six shared draws")
	_check(VELVET.water_gap(Vector2(0, -1.72)) < 0.0, "The source remains wet")
	_check(VELVET.water_gap(Vector2(RILL.POOL_X, RILL.POOL_Z)) < 0.0, "The pool remains wet")
	_check(not VELVET.clear_of_actions(Vector2(0, -3.73), 0.0), "The frog's mark stays clear")
	_check(not VELVET.clear_of_actions(Vector2(0, -1.98), 0.0), "The turning stone stays clear")
	var blooms := [0, 0]
	for pad: Dictionary in sites.pads:
		var p: Vector2 = pad.point
		_check(p.is_finite() and VELVET.water_gap(p) >= 0.035, "Cushion roots are dry")
		_check(VELVET.clear_of_actions(p, 0.08), "Cushion roots leave the walk clear")
		_check(float(pad.height) > 0.0 and float(pad.across) > 0.0, "Cushions have rounded volume")
	for plant: Dictionary in sites.plants:
		var p: Vector2 = plant.point
		var kind := int(plant.kind)
		var radius := (0.042 if kind < 2 else 0.105) * float(plant.size)
		var frame: Transform3D = plant.frame
		_check(frame.origin.is_finite() and VELVET.clear_of_actions(p, radius), "Plants leave the walk and gestures clear")
		_check(VELVET.water_gap(p) >= (0.012 if kind < 2 else 0.040), "Plant roots stay out of the water")
		if kind >= 2:
			blooms[0 if p.x < 0.0 else 1] += 1
	_check(blooms[0] >= 1 and blooms[1] >= 1, "Both sides have a flowering colony")
	var children := velvet.get_child_count()
	velvet.set_season(3)
	velvet.setup(rill)
	_check(velvet.get_child_count() == children, "Setup is idempotent")
	rill.free()
	if failures == 0:
		print("PASS: rain velvet placement and budget")
	quit(1 if failures else 0)
