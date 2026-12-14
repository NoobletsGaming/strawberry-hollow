extends Node3D
## Small input and camera harness for the fresh Chibi character preset.

const WALK_JOG_RATIO := 1.8 / 4.8
const LOOK_SENSITIVITY := 0.0035
const STICK_LOOK_SPEED := 2.5
const CAMERA_ZOOM_MIN := 2.4
const CAMERA_ZOOM_MAX := 9.5
const CAMERA_ZOOM_STEP := 0.65
const PAN_ZOOM_METERS_PER_UNIT := 0.16
const TREE_POSITIONS := [
	Vector3(-16.0, 0.0, -13.0), Vector3(16.0, 0.0, -14.0),
	Vector3(-17.0, 0.0, -2.0), Vector3(17.0, 0.0, -3.0),
	Vector3(-16.0, 0.0, 10.0), Vector3(16.0, 0.0, 11.0),
	Vector3(-9.0, 0.0, -17.0), Vector3(10.0, 0.0, -18.0),
]
const FLOWER_BEDS := [
	Vector3(-10.5, 0.0, 1.5), Vector3(9.0, 0.0, 0.5),
	Vector3(11.0, 0.0, -8.5), Vector3(-10.5, 0.0, -11.5),
]
const MEADOW_PATCHES := [
	Vector3(-11.0, 0.02, -4.0), Vector3(11.5, 0.02, 5.0),
	Vector3(11.0, 0.02, -13.0), Vector3(-12.0, 0.02, 11.0),
]

@onready var chibi: ShCharacter3D = $Chibi
@onready var camera_rig: Node3D = $CameraRig
@onready var camera_arm: SpringArm3D = $CameraRig/SpringArm3D

var _spawn_pose := Transform3D.IDENTITY
var _camera_yaw := 0.0
var _movement_yaw := 0.0
var _camera_pitch := -0.28
var _mouse_look_held := false
var _returning_camera := false
var _alt_pointer_held := false
var _desktop_mouse_supported := false
var _owns_mouse_capture := false
var _original_mouse_mode := Input.MOUSE_MODE_VISIBLE
var _last_gesture_event_id := 0


func _ready() -> void:
	_spawn_pose = chibi.global_transform
	_original_mouse_mode = Input.mouse_mode
	_desktop_mouse_supported = DisplayServer.get_name() != "headless" and not OS.has_feature("mobile")
	camera_arm.add_excluded_object(chibi.get_rid())
	camera_rig.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	get_tree().root.window_input.connect(_on_window_input)
	_capture_mouse()
	_apply_camera_orbit()
	_build_periphery()
	_update_camera(1.0)


func _process(delta: float) -> void:
	if _returning_camera:
		var yaw_delta: float = wrapf(_movement_yaw - _camera_yaw, -PI, PI)
		_camera_yaw = wrapf(_camera_yaw + yaw_delta * (1.0 - exp(-10.0 * delta)), -PI, PI)
		if absf(yaw_delta) < 0.002:
			_camera_yaw = _movement_yaw
			_returning_camera = false
		_apply_camera_orbit()
	_update_camera(1.0 - exp(-14.0 * delta))


func _physics_process(delta: float) -> void:
	_update_gamepad_orbit(delta)
	_send_movement_intent()
	if chibi.global_position.y < -8.0:
		reset_playground()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and not event.echo:
		if event.keycode == KEY_ESCAPE and event.pressed and _owns_mouse_capture:
			_release_mouse_capture()
			get_viewport().set_input_as_handled()
			return
		if event.keycode == KEY_ALT:
			var alt_was_held := _alt_pointer_held
			_alt_pointer_held = event.pressed
			if event.pressed:
				_release_mouse_capture()
			elif alt_was_held:
				_capture_mouse()
			get_viewport().set_input_as_handled()
			return
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_set_camera_zoom(-CAMERA_ZOOM_STEP * _wheel_scroll_factor(event.factor))
			get_viewport().set_input_as_handled()
			return
		if event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_set_camera_zoom(CAMERA_ZOOM_STEP * _wheel_scroll_factor(event.factor))
			get_viewport().set_input_as_handled()
			return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
		if _owns_mouse_capture:
			_mouse_look_held = event.pressed
			_returning_camera = not event.pressed
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseMotion and _owns_mouse_capture:
		var yaw_delta: float = -event.relative.x * LOOK_SENSITIVITY
		_camera_yaw = wrapf(_camera_yaw + yaw_delta, -PI, PI)
		_camera_pitch = clampf(_camera_pitch - event.relative.y * LOOK_SENSITIVITY, -0.82, 0.08)
		if _returning_camera and not _mouse_look_held:
			_movement_yaw = wrapf(_movement_yaw + yaw_delta, -PI, PI)
		elif not _mouse_look_held:
			_movement_yaw = _camera_yaw
			_returning_camera = false
		_apply_camera_orbit()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT \
		and event.pressed and not _owns_mouse_capture:
		_capture_mouse()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo \
		and event.physical_keycode == KEY_R:
		reset_playground()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventJoypadButton and event.pressed \
		and event.button_index in [JOY_BUTTON_BACK, JOY_BUTTON_START]:
		reset_playground()
		get_viewport().set_input_as_handled()


# Godot 4.7 can dispatch one gesture twice. Only the window preserves its original ID.
func _on_window_input(event: InputEvent) -> void:
	if not event is InputEventPanGesture and not event is InputEventMagnifyGesture:
		return
	var event_id := event.get_instance_id()
	if event_id == _last_gesture_event_id:
		return
	_last_gesture_event_id = event_id
	if event is InputEventPanGesture:
		if not is_zero_approx(event.delta.y):
			_set_camera_zoom(event.delta.y * PAN_ZOOM_METERS_PER_UNIT)
		return
	_set_camera_zoom_factor((event as InputEventMagnifyGesture).factor)


func reset_playground() -> void:
	chibi.reset_to(_spawn_pose)
	_mouse_look_held = false
	_returning_camera = true
	_update_camera(1.0)


func _send_movement_intent() -> void:
	var stick := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var yaw_basis := Basis(Vector3.UP, _movement_yaw)
	var local_input := Vector3(stick.x, 0.0, stick.y)
	var direction := yaw_basis * local_input
	if Input.is_key_pressed(KEY_SHIFT):
		direction *= WALK_JOG_RATIO
	chibi.set_intent(direction, Input.is_action_just_pressed("jump"),
		Input.is_action_pressed("slide_roll"))


func _update_gamepad_orbit(delta: float) -> void:
	var devices := Input.get_connected_joypads()
	if devices.is_empty():
		return
	var device := devices[0]
	var look_x := Input.get_joy_axis(device, JOY_AXIS_RIGHT_X)
	var look_y := Input.get_joy_axis(device, JOY_AXIS_RIGHT_Y)
	if Vector2(look_x, look_y).length_squared() < 0.025:
		return
	_camera_yaw = wrapf(_camera_yaw - look_x * STICK_LOOK_SPEED * delta, -PI, PI)
	_camera_pitch = clampf(_camera_pitch - look_y * STICK_LOOK_SPEED * delta, -0.82, 0.08)
	if not _mouse_look_held:
		_movement_yaw = _camera_yaw
		_returning_camera = false
	_apply_camera_orbit()


func _apply_camera_orbit() -> void:
	camera_arm.rotation = Vector3(_camera_pitch, _camera_yaw, 0.0)


func _set_camera_zoom(distance_delta: float) -> void:
	camera_arm.spring_length = clampf(
		camera_arm.spring_length + distance_delta,
		CAMERA_ZOOM_MIN,
		CAMERA_ZOOM_MAX
	)


func _set_camera_zoom_factor(factor: float) -> void:
	if not is_finite(factor) or factor <= 0.0:
		return
	camera_arm.spring_length = clampf(
		camera_arm.spring_length / factor,
		CAMERA_ZOOM_MIN,
		CAMERA_ZOOM_MAX
	)


func _wheel_scroll_factor(factor: float) -> float:
	var amount := absf(factor)
	return amount if amount > 0.0 and is_finite(amount) else 1.0


func _capture_mouse() -> void:
	if not _desktop_mouse_supported or _alt_pointer_held:
		return
	_owns_mouse_capture = true
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _release_mouse_capture() -> void:
	_mouse_look_held = false
	_returning_camera = true
	_owns_mouse_capture = false
	if _desktop_mouse_supported:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_alt_pointer_held = false
		_release_mouse_capture()


func _exit_tree() -> void:
	Input.mouse_mode = _original_mouse_mode


func _update_camera(weight: float) -> void:
	var target := chibi.global_position + Vector3.UP * 0.85
	camera_rig.global_position = camera_rig.global_position.lerp(target, clampf(weight, 0.0, 1.0))


func _build_periphery() -> void:
	var trunk_material := _mat(Color("#9a654b"))
	var leaf_materials := [_mat(Color("#76b77e")), _mat(Color("#92c985")), _mat(Color("#6eae7a"))]
	for index in TREE_POSITIONS.size():
		_add_tree(TREE_POSITIONS[index], trunk_material, leaf_materials[index % leaf_materials.size()])
	_add_backdrop_hills()
	var patch_materials := [_mat(Color("#78985d")), _mat(Color("#87a66a"))]
	for index in MEADOW_PATCHES.size():
		var patch := SphereMesh.new()
		patch.radial_segments = 12
		patch.rings = 6
		_add_mesh("MeadowPatch", patch, patch_materials[index % patch_materials.size()],
			MEADOW_PATCHES[index], Vector3(1.6, 0.06, 0.9))
	var flower_colors := [Color("#ffde8a"), Color("#ffd1d8"), Color("#fff3b5")]
	for bed_index in FLOWER_BEDS.size():
		var center: Vector3 = FLOWER_BEDS[bed_index]
		for bloom_index in 3:
			var offset := Vector3(float(bloom_index - 1) * 0.45, 0.0,
				0.28 if bloom_index == 1 else -0.22)
			_add_flower(center + offset, _mat(flower_colors[
				(bed_index + bloom_index) % flower_colors.size()]))


func _add_tree(at: Vector3, trunk_material: StandardMaterial3D, leaf_material: StandardMaterial3D) -> void:
	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.21
	trunk.bottom_radius = 0.29
	trunk.height = 1.8
	trunk.radial_segments = 8
	_add_mesh("TreeTrunk", trunk, trunk_material, at + Vector3.UP * 0.9)
	for layer in 3:
		var crown := CylinderMesh.new()
		crown.top_radius = 0.0
		crown.bottom_radius = [1.2, 0.94, 0.66][layer]
		crown.height = [1.65, 1.42, 1.18][layer]
		crown.radial_segments = 8
		var crown_y: float = [1.9, 2.75, 3.5][layer]
		_add_mesh("TreeCrown", crown, leaf_material, at + Vector3.UP * crown_y)


func _add_flower(at: Vector3, material: StandardMaterial3D) -> void:
	var stem_material := _mat(Color("#639567"))
	var stem_mesh := CylinderMesh.new()
	stem_mesh.top_radius = 0.025
	stem_mesh.bottom_radius = 0.04
	stem_mesh.height = 0.36
	_add_mesh("FlowerStem", stem_mesh, stem_material, at + Vector3.UP * 0.18)
	var bloom := SphereMesh.new()
	bloom.radius = 0.15
	bloom.height = 0.3
	_add_mesh("FlowerBloom", bloom, material, at + Vector3.UP * 0.44)


func _add_backdrop_hills() -> void:
	var hillside_materials := [_mat(Color("#88ad8c")), _mat(Color("#9abc99")), _mat(Color("#a4c49d"))]
	var placements := [
		[Vector3(-17.0, -1.0, -22.0), Vector3(10.0, 2.7, 5.0)],
		[Vector3(-3.0, -1.2, -26.0), Vector3(12.0, 3.1, 6.0)],
		[Vector3(13.0, -1.0, -23.0), Vector3(10.0, 2.7, 5.0)],
		[Vector3(21.0, -1.0, -11.0), Vector3(7.0, 2.3, 6.0)],
	]
	for index in placements.size():
		var hill := SphereMesh.new()
		hill.radial_segments = 16
		hill.rings = 8
		_add_mesh("BackdropHill", hill, hillside_materials[index % hillside_materials.size()],
			placements[index][0], placements[index][1])


func _add_mesh(label: String, mesh: Mesh, material: Material, at: Vector3,
		mesh_scale: Vector3 = Vector3.ONE) -> void:
	var instance := MeshInstance3D.new()
	instance.name = label
	instance.mesh = mesh
	instance.material_override = material
	instance.position = at
	instance.scale = mesh_scale
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(instance)


func _mat(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.85
	return material
