extends "res://tests/sandboxed_test.gd"
## Reach study for the disabled-body working stance. Each sample starts from
## the native rest pose, so the results do not depend on the previous sample.

const VISUAL := preload("res://features/character/chibi_visual.tscn")
const BENCH := preload("res://features/character/finishes/bench_pose.gd")
const WORK := preload("res://features/hollow/workshop/workshop.gd")
const POINTS := preload("res://tests/test_hollow_bench_pose.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var visual := VISUAL.instantiate() as Node3D
	root.add_child(visual)
	var rig := visual.get_node("Armature/Skeleton3D") as Skeleton3D
	var bench := Transform3D(Basis.IDENTITY, Vector3.ZERO)
	var work := WORK.new()
	root.add_child(work)
	work.setup()
	work.transform = bench
	var points := POINTS.sample_points(work)
	var valid := rig != null
	if not valid:
		visual.free()
		work.free()
		quit(1)
		return
	for depth: float in [.46, .48, .52]:
		for follow: float in [0.0, .35, .65]:
			var worst := 0.0
			var sum := 0.0
			var count := 0
			var foot_drift := 0.0
			for sample: Dictionary in points:
				var point: Vector3 = sample.point
				visual.transform = Transform3D(Basis(Vector3.UP, PI), Vector3(point.x * follow, .22, depth))
				rig.reset_bone_poses()
				var result := BENCH.apply(rig, bench, point)
				valid = valid and not result.is_empty()
				if result.is_empty(): continue
				for side in ["_l", "_r"]:
					var error := float(result[side + "_error"])
					valid = valid and is_finite(error)
					worst = maxf(worst, error)
					sum += error
					count += 1
					foot_drift = maxf(foot_drift, float(result[side + "_foot_error"]))
			print("BENCH SWEEP depth=", depth, " follow=", follow, " max=", worst,
				" mean=", sum / maxf(1, count), " foot=", foot_drift)
	visual.free()
	work.free()
	await process_frame
	await process_frame
	print("HOLLOW BENCH SWEEP ", "PASS" if valid else "FAIL")
	quit(0 if valid else 1)
