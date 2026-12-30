extends "res://tests/sandboxed_test.gd"
## Numeric bounds, repeatability, and mounting contract for wood sorrel.

const OXALIS := preload("res://features/hollow/glen/land/oxalis.gd")
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, message: String) -> void:
	if ok:
		print("PASS: ", message)
	else:
		failures += 1
		push_error("FAIL: " + message)


func _run() -> void:
	for kind: String in OXALIS.KINDS:
		for seed in OXALIS.VARIANTS:
			var mesh: ArrayMesh = OXALIS.shared_mesh(kind, seed)
			var box := mesh.get_aabb()
			var label := "%s %d" % [kind, seed]
			_check(mesh.get_surface_count() == 1, label + " uses one surface")
			_check(box.position.is_finite() and box.end.is_finite() and box.size.x <= 0.13 \
				and box.size.z <= 0.13 and box.position.y >= -0.012 and box.end.y <= 0.085,
				label + " stays in its rooted tuft bounds")
			_check(mesh == OXALIS.shared_mesh(kind, seed + OXALIS.VARIANTS), label + " shares its variant")
	_check(OXALIS.shared_mesh("pink", 0) != OXALIS.shared_mesh("white", 0), "Flower colours have distinct meshes")
	_check(OXALIS.shared_mesh("unknown", -1) == OXALIS.shared_mesh("leaves", -1), "Unknown kind uses leaves")
	var tuft := OXALIS.new()
	root.add_child(tuft)
	tuft.setup("pink", 0)
	tuft.setup("white", 1)
	_check(tuft.get_child_count() == 1, "Repeated setup replaces the one mesh instance")
	var instance := tuft.get_child(0) as MeshInstance3D
	_check(instance != null and instance.mesh == OXALIS.shared_mesh("white", 1), "Mounted mesh uses the selected variant")
	_check(instance != null and instance.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
		"Tiny tufts do not add shadow draws")
	tuft.free()
	quit(1 if failures else 0)
