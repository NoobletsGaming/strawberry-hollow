extends "res://tests/sandboxed_test.gd"
## The sample cloth stays on the workbank rail and records only known dyes.

const RACK := preload("res://features/hollow/glen/blooms/sample_ribbons.gd")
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
	var rack := RACK.new()
	rack.show_samples(["lilac", "bilberry", "lilac", "unknown"])
	root.add_child(rack)
	rack.setup()
	rack.setup()
	_check(rack.get_child_count() == 3, "Setup creates one strip per pigment")
	var shared: Mesh
	for i in 3:
		var ribbon := rack.get_child(i) as MeshInstance3D
		var mat := ribbon.material_override as ShaderMaterial
		_check(is_equal_approx(ribbon.position.x, (float(i) - 1.0) * RACK.SPACING),
			"Sample %d aligns with the existing spool" % i)
		_check(bool(mat.get_shader_parameter("dyed")) == (i != 1), "Sample %d restores its colour" % i)
		var bounds := ribbon.mesh.get_aabb()
		_check(bounds.position.z < -0.97 and bounds.end.z > -0.73 and bounds.end.y > 0.84
			and bounds.position.y < 0.35, "Sample %d drapes over the rail" % i)
		if shared == null:
			shared = ribbon.mesh
		else:
			_check(ribbon.mesh == shared, "All samples share one cloth mesh")
	rack.show_samples(["marigold"])
	for i in 3:
		var mat := (rack.get_child(i) as MeshInstance3D).material_override as ShaderMaterial
		_check(bool(mat.get_shader_parameter("dyed")) == (i == 1), "Sample %d follows the current list" % i)
	rack.free()
	quit(1 if failures else 0)
