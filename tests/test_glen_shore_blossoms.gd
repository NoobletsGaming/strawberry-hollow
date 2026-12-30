extends "res://tests/sandboxed_test.gd"
## The bank flowers stay rooted, clear of the mooring and within their budget.

const BLOSSOMS := preload("res://features/hollow/glen/land/shore_blossoms.gd")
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
	var bank := BLOSSOMS.new()
	root.add_child(bank)
	bank.set_season(2)
	bank.setup()
	var count := 0
	var triangles := 0
	var rooted := true
	var clear := true
	for draw: MultiMeshInstance3D in bank._batches:
		var batch := draw.multimesh
		var indices: PackedInt32Array = (batch.mesh as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_INDEX]
		triangles += int(float(indices.size()) / 3.0) * batch.instance_count
		count += batch.instance_count
		var placed: Array = bank.frames[bank._batches.find(draw)]
		_check(batch.instance_count == placed.size(),"Every root gets one instance")
		for i in batch.instance_count:
			var frame: Transform3D = placed[i]
			var gpu: Transform3D = batch.get_instance_transform(i)
			if i == 0:
				print(draw.name," placement=",frame.origin," readback=",gpu.origin," count=",placed.size())
			if DisplayServer.get_name() != "headless":
				_check(frame.is_equal_approx(gpu),"The rendered root matches the placement")
			var p := Vector2(frame.origin.x, frame.origin.z)
			rooted = rooted and frame.origin.is_finite() and absf(frame.origin.y - BLOSSOMS._ground(p) - 0.006) < 0.001
			rooted = rooted and frame.basis.determinant() > 0.0 and frame.basis.y.normalized().dot(Vector3.UP) > 0.95
			clear = clear and BLOSSOMS._clear(p, 0.18 * frame.basis.y.length())
	_check(bank._batches.size() > 0 and bank._batches.size() <= 3 and count >= 6,
		"The far bank has several clusters in at most three draws")
	_check(triangles > 0 and triangles <= BLOSSOMS.LIMIT, "All instances fit the triangle budget")
	_check(rooted,"Roots follow the dressed slope")
	_check(clear,"Leave the mooring and lenses clear")
	print("SITES ",count," TRIS ",triangles)
	_check(BLOSSOMS.replaces(Vector2(84.78, -31.65)) and not BLOSSOMS.replaces(Vector2(82.0, -33.0)),
		"The old scatter replacement is limited to the far shore")
	_check(bank._material.get_shader_parameter(&"season") == 2, "Season set before setup is retained")
	bank.set_season(99)
	_check(bank._material.get_shader_parameter(&"season") == 3, "Season indices stay in range")
	var before := bank.get_child_count()
	bank.setup()
	_check(bank.get_child_count() == before, "Setup does not duplicate the bank")
	bank.free()
	quit(1 if failures else 0)
