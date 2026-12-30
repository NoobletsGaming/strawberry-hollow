extends "res://tests/sandboxed_test.gd"
## The pool flowers use the same six poses as the garden, within a much smaller
## envelope. No renderer, scene state or save data is needed for this test.

const SPRAY := preload("res://features/hollow/glen/rain/spray.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: " + message)

func _run() -> void:
	var left := SPRAY.new()
	var right := SPRAY.new()
	root.add_child(left)
	root.add_child(right)
	left.present("0000", 1.0, 1.0, 0, false)
	_check(left.crown() == Vector3.ZERO, "A pocket can be called before setup")
	left.setup(0)
	right.setup(1)
	left.setup(0)
	_check(left.get_child_count() == 3, "Setup creates only one flower and two shoots")
	for code: String in ["", "0006", "123", "12x4", " 0000"]:
		left.present(code, 1.0, 1.0, 0, false)
		_check(not left._flower.visible and left.crown() == Vector3.ZERO, "Hides invalid " + code)
	var fits := true
	var roots_fit := true
	for species in range(6):
		var line := "%d%d%d%d" % [species, (species + 2) % 6, (species + 4) % 6, 5 - species]
		left.present(line, 0.0, 0.0, 0, true)
		right.present(line, 0.0, 0.0, 0, true)
		_check(left._flower.mesh == right._flower.mesh, "Both pockets share the garden mesh " + line)
		_check(left._growth == 1.0 and left._openness == 1.0 and left._flower.visible,
			"Preview is a full physical flower " + line)
		for pocket in [left, right]:
			for shoot: MeshInstance3D in pocket._sprigs:
				roots_fit = roots_fit and Vector2(shoot.position.x, shoot.position.z).length() < 0.075
				fits = _shoot_fits(shoot) and fits
			fits = _fits(pocket, line) and fits
	_check(roots_fit, "All shoot roots remain within the pocket")
	_check(fits, "All six forms and both sides fit through growth, opening and touch")
	left.present("0000", 1.0, 1.0, 0, false)
	var open_crown: Vector3 = left.crown()
	left.present("0000", 1.0, 0.0, 0, false)
	_check(open_crown.distance_to(left.crown()) < 0.0001, "Closing does not shorten the stem")
	left.present("0000", 0.7, 0.0, 0, false)
	var short_crown: Vector3 = left.crown()
	left.present("0000", 0.9, 0.0, 0, false)
	_check(left.crown().y > short_crown.y, "A closed bud still grows")
	var before: Vector3 = left.crown()
	left.touch()
	left.advance(0.045)
	_check(before.distance_to(left.crown()) > 0.001, "Touch nods the rooted stem")
	for i in range(12):
		left.touch()
		left.advance(0.02)
	_check(left._tilt.length() <= 0.1201, "Repeated touch stays in the motion envelope")
	left.advance(4.0)
	_check(left._tilt.length() < 0.001, "The stem settles after a pause")
	left.present("0000", INF, NAN, 2, false)
	_check(left.crown().is_finite(), "Nonfinite inputs cannot poison the pose")
	left.advance(INF)
	left.free()
	right.free()
	if failures == 0:
		print("PASS: Glen rain spray")
	quit(1 if failures else 0)

func _shoot_fits(shoot: MeshInstance3D) -> bool:
	var mesh := shoot.mesh as ArrayMesh
	if mesh == null:
		return false
	var arrays := mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var flex: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
	for bend: Vector2 in [Vector2(0.112, 0.014), Vector2(-0.112, -0.014), Vector2.ZERO]:
		for i in range(0, points.size(), 7):
			var p := shoot.transform * SPRAY._turn_point(points[i], bend * flex[i].y)
			if not p.is_finite() or p.y > 0.320 or Vector2(p.x, p.z).length() > 0.160:
				return false
	return true

func _fits(pocket, line: String) -> bool:
	var mesh: ArrayMesh = pocket._flower.mesh as ArrayMesh
	if mesh == null or mesh.get_blend_shape_count() != 5:
		return false
	var arrays: Array = mesh.surface_get_arrays(0)
	var shapes: Array = mesh.surface_get_blend_shape_arrays(0)
	var base: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var flex: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
	var lift: Vector3
	for growth: float in [0.0, 0.2, 0.4, 0.6, 0.8, 1.0]:
		for opening: float in [0.0, 0.5, 1.0]:
			pocket.present(line, growth, opening, 0, false)
			var value: float = pocket._pose_value
			var lower := mini(4, floori(value))
			var weight := smoothstep(0.0, 1.0, value - lower)
			var lo: PackedVector3Array = base if lower == 0 else shapes[lower - 1][Mesh.ARRAY_VERTEX]
			var hi: PackedVector3Array = shapes[lower][Mesh.ARRAY_VERTEX]
			lift = pocket._lift
			for bend: Vector2 in [Vector2(0.172, 0.02), Vector2(-0.172, -0.02), Vector2.ZERO]:
				for j in range(0, lo.size(), 29):
					var p := lo[j].lerp(hi[j], weight) + lift * flex[j].y
					p = pocket._flower.transform * SPRAY._turn_point(p, bend * flex[j].y)
					# A small allowance covers the shader's petal flutter.
					if not p.is_finite() or p.y > 0.320 or Vector2(p.x, p.z).length() > 0.160:
						return false
	return true
