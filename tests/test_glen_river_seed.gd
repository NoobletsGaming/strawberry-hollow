extends "res://tests/sandboxed_test.gd"
## The ferry seed is a visual prop, with a reversible pose and no saved state.

const SEED := preload("res://features/hollow/glen/blooms/river_seed.gd")
const ART := preload("res://features/hollow/glen/blooms/raft_craft.gd")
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
	for pots: int in [1, 2]:
		var frame := SEED.mount(pots)
		_check(frame.origin.is_finite() and absf(frame.basis.determinant() - 1.0) < 0.001,
			"The %d-pot cradle has a finite, unmirrored hull frame" % pots)
		_check((frame.basis * Vector3.BACK).dot(Vector3.BACK) > 0.65,
			"The %d-pot cradle points toward the bow" % pots)
		for i in pots:
			var pot: Transform3D = ART.mount(pots, i)
			var d := Vector2(frame.origin.x - pot.origin.x, frame.origin.z - pot.origin.z).length()
			_check(d > 0.35, "The %d-pot cradle clears pot %d" % [pots, i])
	var a := SEED.new()
	var b := SEED.new()
	root.add_child(a)
	root.add_child(b)
	a.present("2024", 0.0)
	a.setup()
	b.setup()
	_check(a.get_child_count() == 4 and b.get_child_count() == 4, "The cradle has four batched pieces")
	for i in 4:
		_check((a.get_child(i) as MeshInstance3D).mesh == (b.get_child(i) as MeshInstance3D).mesh,
			"Piece %d shares its mesh" % i)
	_check(not a._packet.visible and a._surface.get_shader_parameter(&"line_shape") == 2
		and a._surface.get_shader_parameter(&"line_pattern") == 1, "The closed seed retains its inherited line")
	var closed: Vector3 = a.grain_point()
	a.present("1111", 1.0)
	var opened: Vector3 = a.grain_point()
	var right: MeshInstance3D = a._halves[1]
	var actual: Vector3 = right.transform * SEED._shell_point(1, 0.55, 0.97, false)
	_check(opened.is_finite() and opened.distance_to(actual) < 0.00001
		and opened.x > closed.x and opened.y < closed.y and a._packet.visible,
		"The contact follows the opening shell and exposes the packet")
	_check(a._surface.get_shader_parameter(&"line_shape") == 1
		and a._surface.get_shader_parameter(&"line_pattern") == 2, "The preview uses the new line's marks")
	a.advance(0.5, 12.0)
	var phase: float = a._phase
	a.advance(INF, 3.0)
	_check(is_finite(phase) and a._phase == phase, "Non-finite time does not corrupt the pose")
	a.present("bad", INF)
	_check(a._line == "0000" and a._unfold == 0.0 and not a._packet.visible,
		"Invalid input returns to the closed Dawn seed")
	var shot: Dictionary = a.shot()
	var eye: Vector3 = shot.eye
	var aim: Vector3 = shot.aim
	_check(eye.is_finite() and aim.is_finite() and eye != aim and float(shot.fov) > 0.0,
		"The close camera has finite distinct marks")
	a.setup()
	_check(a.get_child_count() == 4, "Setup is idempotent")
	a.free()
	b.free()
	quit(1 if failures else 0)
