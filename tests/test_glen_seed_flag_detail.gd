extends "res://tests/sandboxed_test.gd"
## Check the visible letter folds, six seals and the two-sided flag shell.

const SEED := preload("res://features/hollow/glen/blooms/river_seed.gd")
const FLAG := preload("res://features/hollow/glen/blooms/river_flag.gd")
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
	var seed := SEED.new()
	var flag := FLAG.new()
	root.add_child(seed)
	root.add_child(flag)
	seed.present("1111", 0.0)
	seed.setup()
	flag.setup()
	var closed: Transform3D = seed._packet.transform
	seed.present("1111", 1.0)
	var opened: Transform3D = seed._packet.transform
	_check(opened.origin.y > closed.origin.y + 0.025 and seed._packet.visible,
		"The packet rises above the shell")
	_check(seed._panels.size() == 2 and seed._stamp_node.mesh != null,
		"The two paper folds and raised seal are mounted")
	var camera: Dictionary = seed.shot()
	var eye: Vector3 = camera.eye
	var aim: Vector3 = camera.aim
	_check((opened.basis * Vector3.UP).dot((eye - opened.origin).normalized()) > 0.55
		and eye.is_finite() and aim.is_finite(), "The close camera sees the face of the seal")
	var seen: Dictionary = {}
	for i in 6:
		seed.present("%d000" % i, 1.0)
		seen[seed._stamp_node.mesh] = true
		_check(seed._surface.get_shader_parameter(&"line_shape") == i, "Seal %d follows the line" % i)
	_check(seen.size() == 6, "Each flower shape has its own stamped geometry")
	seed.present("0000", 0.0)
	_check(not seed._packet.visible, "Closing the seed tucks its letter away")
	flag.present("2024", 0, "lilac")
	var cloth := flag.get_child(1) as MeshInstance3D
	var fabric: Color = flag._cloth.get_shader_parameter(&"fabric")
	_check(cloth.mesh != null and cloth.mesh.get_aabb().size.x > 0.19 and fabric.r > fabric.b,
		"The rolled pennant retains its silhouette and rose fabric")
	seed.free()
	flag.free()
	quit(1 if failures else 0)
