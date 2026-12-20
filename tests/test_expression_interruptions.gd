extends "res://tests/sandboxed_test.gd"
## Expression channels retain independent requests through interruptions.

const GYM := preload("res://levels/rooftop_gym/rooftop_parkour_gym.tscn")
var _failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr("FAIL ", message)

func _run() -> void:
	var gym := GYM.instantiate()
	root.add_child(gym)
	for _tick in 8:
		await physics_frame
	var player := gym.get_node("Player") as ChibiPlayer
	var director = player.chibi.get_node("ExpressionDirector")
	var camera := player.camera
	for index in director.IDS.size():
		var id: StringName = director.IDS[index]
		var face: int = director.request_expression(id, 0.0, 10, &"face")
		_check(face > 0 and director._face_index == index and director._cloud_index == -1,
			"Face-only request selects " + str(id))
		director.release_expression(face)
		var cloud: int = director.request_expression(id, 0.0, 10, &"cloud")
		_check(cloud > 0 and director._face_index == director._automatic_face
			and director._cloud_index == index and director._cloud.visible, "Cloud-only request selects " + str(id))
		director.release_expression(cloud)
	var old: int = director.request_expression(&"sad", 0.0, 10, &"face")
	var repeat: int = director.request_expression(&"sad", 0.0, 10, &"face")
	director.release_expression(old)
	var replacement: int = director.request_expression(&"angry", 0.0, 10, &"face")
	_check(director._face_index == 17, "A newer equal-priority request replaces the face")
	director.release_expression(replacement)
	_check(director._face_index == 18 and director.has_request(repeat), "The previous face returns")
	var timed: int = director.request_expression(&"playful_wink", 0.1, 20, &"face")
	director._process(0.11)
	_check(not director.has_request(timed) and director._face_index == 18, "Timed requests return to the held face")
	director.set_automatic(11)
	_check(director._face_index == 11, "A fall reaction interrupts an ordinary face request")
	var override: int = director.request_expression(&"crying", 0.0, 100, &"both")
	_check(director._face_index == 19 and director._cloud_index == 19, "Picker priority overrides the fall")
	director.release_expression(override)
	_check(director._face_index == 11 and director._cloud_index == -1, "Releasing the picker restores the fall")
	director.set_automatic(-1)
	_check(director._face_index == 18, "The held face returns after the fall")
	director.release_expression(repeat)
	var cloud_handle: int = director.request_expression(&"surprised", 0.0, 10, &"cloud")
	var cloud = director._cloud
	var previous := camera.global_transform
	var yaw: float = cloud._last_valid_global_yaw
	camera.global_basis = Basis(Vector3.RIGHT, Vector3.FORWARD, Vector3.UP).orthonormalized()
	cloud._process(1.0 / 60.0)
	_check(absf(angle_difference(cloud.global_rotation.y, yaw)) < 0.001
		and absf(cloud.global_rotation.x) < 0.001 and absf(cloud.global_rotation.z) < 0.001,
		"The cloud stays upright at a vertical camera angle")
	camera.global_transform = previous
	director.release_expression(cloud_handle)
	_check(director.request_expression(&"missing") == -1, "Invalid expressions are rejected")
	director.request_expression(&"crying")
	gym.get_node("AdaptiveSession").call("reset_player")
	_check(director._requests.is_empty() and director._cloud_index == -1, "Reset clears held expressions")
	director.request_expression(&"angry")
	var error := change_scene_to_packed(GYM)
	_check(error == OK, "Gym reload succeeds")
	await scene_changed
	await physics_frame
	var next = current_scene.get_node("Player/Chibi/ExpressionDirector")
	_check(next._requests.is_empty() and next._cloud_index == -1, "Reload starts with no held expressions")
	print("Expression interruption failures: ", _failures)
	quit(1 if _failures else 0)
