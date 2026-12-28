extends Node3D
## The cabin follows the surveyed route while the player observes freely.

signal finished
const DURATION := 50.0
const S := preload("res://features/act_opening/ride_shapes.gd")
const R := preload("res://features/act_opening/ride_path.gd")
const Sound := preload("res://features/act_opening/ride_sound.gd")
const CHIBI := preload("res://features/character/chibi_visual.tscn")
const SeatedChibi := preload("res://features/act_opening/seated_chibi.gd")
const MUM := preload("res://assets/characters/wardrobe/jade.glb")
const SIT := preload("res://assets/characters/animations/clips/Sitting_Idle.res")
const DAD := preload("res://assets/characters/wardrobe/shaun.glb")
const TRIM := Color("#665c50")
const SEAT := Color("#a87962")
const PAD := Color("#bf9476")
const DARK := Color("#414c49")
const BACK_SEAT_EYE := Vector3(-0.68, 1.18, 0.065)

var route_curve: Curve3D
var automatic := true
var elapsed := 0.0
var active_gesture: StringName = &""
var gesture_strength := 0.0
var car_frame := Transform3D.IDENTITY
var _curve: Curve3D
var _world: Node3D
var _cab: Node3D
var _boat: Node3D
var _camera: Camera3D
var _chibi: Node3D
var _seated_chibi := SeatedChibi.new()
var _mum: Node3D
var _dad: Node3D
var _sound: Node
var _title: CanvasLayer
var _yaw := 0.0
var _pitch := 0.0
var _dragging := false
var _touches: Dictionary = {}
var _done := false
var _base_basis := Basis.IDENTITY

func _ready() -> void:
	_curve = route_curve
	if _curve == null:
		push_error("Ride requires a route curve before entering the tree.")
		return
	_world = Node3D.new()
	_world.name = "RideProps"
	add_child(_world)
	_boat = _make_boat()
	_cab = Node3D.new()
	_cab.name = "Vehicle"
	add_child(_cab)
	_build_cabin()
	_camera = Camera3D.new()
	_camera.name = "Camera"
	_cab.add_child(_camera)
	_camera.position = BACK_SEAT_EYE
	_camera.near = 0.045
	_base_basis = Basis.looking_at(Vector3(0.42, 0.97, -0.09) - BACK_SEAT_EYE, Vector3.UP)
	_camera.make_current()
	_build_title()
	_sound = Sound.new()
	_sound.name = "Sound"
	add_child(_sound)
	advance(0.0)

func _build_cabin() -> void:
	var cabin := Node3D.new()
	cabin.name = "Cabin"
	_cab.add_child(cabin)
	S.box(cabin, Vector3(0, 0.10, -0.35), Vector3(2.05, 0.15, 3.1), TRIM)
	S.box(cabin, Vector3(0, 1.91, -0.35), Vector3(2.0, 0.12, 3.1), Color("#d3bc99"))
	# Rear bench and front seats have soft rounded bolsters.
	S.oval(cabin, Vector3(0, 0.47, 0.15), Vector3(1.88, 0.22, 0.50), PAD)
	S.oval(cabin, Vector3(0, 0.91, 0.79), Vector3(1.90, 0.89, 0.19), SEAT)
	for x in [-0.49, 0.49]:
		S.oval(cabin, Vector3(x, 0.48, -1.33), Vector3(0.83, 0.22, 0.78), PAD)
		S.oval(cabin, Vector3(x, 0.85, -1.03), Vector3(0.73, 0.66, 0.16), SEAT)
		S.oval(cabin, Vector3(x, 1.28, -1.03), Vector3(0.34, 0.19, 0.16), PAD)
		for seam_x in [-0.20, 0.20]:
			S.rod(cabin, Vector3(x + seam_x, 0.66, -0.956), Vector3(x + seam_x, 1.07, -0.956), 0.008, PAD)
	S.oval(cabin, Vector3(0, 0.84, -1.67), Vector3(2.04, 0.45, 0.46), TRIM)
	for side in [-1.0, 1.0]:
		var x: float = side * 0.99
		S.box(cabin, Vector3(x, 0.48, -0.34), Vector3(0.09, 0.69, 2.95), SEAT)
		S.rod(cabin, Vector3(x, 0.83, -1.75), Vector3(x, 0.83, 1.07), 0.055, TRIM)
		S.rod(cabin, Vector3(x - side * 0.045, 0.79, -1.68), Vector3(x - side * 0.045, 0.79, 1.02), 0.012, PAD)
		S.rod(cabin, Vector3(x, 1.83, -1.63), Vector3(x, 1.83, 1.07), 0.062, TRIM)
		S.rod(cabin, Vector3(x, 0.83, -1.76), Vector3(x, 1.84, -1.55), 0.075, TRIM)
		S.rod(cabin, Vector3(x, 0.83, -0.58), Vector3(x, 1.84, -0.58), 0.055, TRIM)
		S.rod(cabin, Vector3(x, 0.83, 1.06), Vector3(x, 1.84, 0.98), 0.08, TRIM)
		S.oval(cabin, Vector3(x - side * 0.07, 0.71, -0.05), Vector3(0.09, 0.08, 0.30), Color("#d3b691"))
		# A fine reflection leaves the passing scenery visible.
		var glint := S.rod(cabin, Vector3(x, 1.68, -0.30), Vector3(x, 1.75, 0.35), 0.012, Color("#bdc6b2"))
		glint.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var wheel := TorusMesh.new()
	wheel.inner_radius = 0.15
	wheel.outer_radius = 0.18
	var rim := S.mesh(cabin, wheel, Vector3(-0.49, 0.98, -1.48), DARK)
	rim.rotation.x = PI / 2.7
	# At the front of the curved cushion the seat is about 0.52 m high.
	_chibi = _actor("Chibi", CHIBI, Vector3(0.48, 0.27, -0.025), PI + 0.48, 1.0, true)
	_mum = _actor("Mum", MUM, Vector3(0.49, -0.04, -1.38), PI, 2.0, false)
	_dad = _actor("Dad", DAD, Vector3(-0.49, -0.04, -1.38), PI, 2.0, false)

func _actor(actor_name: String, scene: PackedScene, pos: Vector3, yaw: float, factor: float, child: bool) -> Node3D:
	var actor := Node3D.new()
	actor.name = actor_name
	_cab.add_child(actor)
	actor.position = pos
	actor.rotation.y = yaw
	var model := scene.instantiate() as Node3D
	actor.add_child(model)
	model.scale = Vector3.ONE * factor
	var skeleton := model.find_children("*", "Skeleton3D", true, false)
	var rig: Skeleton3D
	if not skeleton.is_empty():
		rig = skeleton[0] as Skeleton3D
		if not child:
			_sit(rig)
		actor.set_meta("rig", rig)
	if child:
		_seated_chibi.setup(actor, model, rig)
	return actor

func _sit(rig: Skeleton3D) -> void:
	for track in SIT.get_track_count():
		if SIT.track_get_type(track) != Animation.TYPE_ROTATION_3D:
			continue
		var path := str(SIT.track_get_path(track))
		var bone := path.get_slice(":", 1)
		var idx := rig.find_bone(bone)
		if idx >= 0:
			rig.set_bone_pose_rotation(idx, SIT.rotation_track_interpolate(track, 0.0))

func _pose(rig: Skeleton3D, bone: String, axis: Vector3, angle: float) -> void:
	var idx := rig.find_bone(bone)
	if idx < 0:
		return
	var base := rig.get_bone_pose_rotation(idx)
	var global_rest := rig.get_bone_global_rest(idx).basis.get_rotation_quaternion()
	var local_axis := global_rest.inverse() * axis
	rig.set_bone_pose_rotation(idx, base * Quaternion(local_axis.normalized(), angle))

func _make_boat() -> Node3D:
	var boat := Node3D.new()
	boat.name = "Boat"
	_world.add_child(boat)
	boat.position = Vector3(-82, -1.05, 23)
	var wood := Color("#a96145")
	S.oval(boat, Vector3.ZERO, Vector3(2.8, 0.65, 1.1), wood)
	S.rod(boat, Vector3(0, 0.1, 0), Vector3(0, 2.2, 0), 0.045, TRIM)
	var sail := S.box(boat, Vector3(0.42, 1.4, 0), Vector3(0.75, 1.35, 0.025), Color("#eee3c9"))
	sail.rotation.z = -0.15
	return boat

func _build_title() -> void:
	_title = CanvasLayer.new()
	_title.name = "Title"
	add_child(_title)
	var label := Label.new()
	label.name = "Change"
	label.text = "Change can be scary..."
	label.add_theme_font_size_override("font_size", 26)
	label.add_theme_color_override("font_color", Color("#fff1d7"))
	label.add_theme_color_override("font_shadow_color", Color("#53473d"))
	label.add_theme_constant_override("shadow_offset_x", 2)
	label.add_theme_constant_override("shadow_offset_y", 2)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title.add_child(label)
	label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	label.offset_bottom = -36
	_title.visible = false

func advance(seconds: float) -> void:
	if _curve == null or _done:
		return
	elapsed = minf(DURATION, elapsed + maxf(0.0, seconds))
	var distance := R.distance_at(elapsed, _curve.get_baked_length())
	car_frame = R.frame_at(_curve, distance)
	_cab.transform = car_frame
	if _boat != null:
		_boat.rotation.z = sin(elapsed * 2.2) * 0.065
	_apply_camera()
	_update_gesture()
	var label := _title.get_node("Change") as Label
	_title.visible = elapsed >= 7.0 and elapsed <= 13.0
	label.modulate.a = smoothstep(7.0, 8.0, elapsed) * (1.0 - smoothstep(12.0, 13.0, elapsed))
	_sound.update_score(elapsed)
	if elapsed >= DURATION:
		_done = true
		_sound.stop_score()
		active_gesture = &""
		gesture_strength = 0.0
		finished.emit()

func _update_gesture() -> void:
	var towards := (_chibi.position + Vector3.UP * 0.70 - _camera.position).normalized()
	var forward := -_camera.basis.z
	var near_child := forward.dot(towards) > 0.65
	var desired: StringName = &""
	var strength := 0.0
	if near_child and elapsed >= 13.0 and elapsed <= 19.0:
		desired = &"reach"
		strength = smoothstep(13.0, 14.5, elapsed) * (1.0 - smoothstep(17.5, 19.0, elapsed))
	elif near_child and elapsed >= 23.0 and elapsed <= 32.0:
		desired = &"show_boat"
		strength = smoothstep(23.0, 25.0, elapsed) * (1.0 - smoothstep(30.0, 32.0, elapsed))
	active_gesture = desired
	gesture_strength = strength
	var worry := smoothstep(6.5, 8.0, elapsed) * (1.0 - smoothstep(11.0, 13.0, elapsed))
	_seated_chibi.update_face(strength * 0.72, worry * 0.55, elapsed)
	var rig: Skeleton3D = _chibi.get_meta("rig", null)
	if rig != null:
		_seated_chibi.pose(rig, 1.0, strength)
		# Turn to the passing detail, then look back towards the front seat
		# while the hand is still up. All targets travel with the car.
		var showing := desired == &"show_boat"
		var point := Vector3(0.66, 1.04, -0.64) if showing else Vector3(0.42, 1.01, -0.61)
		var glance := smoothstep(27.0, 28.4, elapsed) if showing else 0.0
		var detail := point.lerp(_mum.position + Vector3.UP * 1.15, glance)
		var focus := Vector3(-0.56, 1.04 - 0.24 * worry, -0.18).lerp(detail, strength)
		_seated_chibi.look_at(rig, _cab.to_global(focus))
		_seated_chibi.reach(rig, "hand_r", _cab.to_global(point), strength)
	var mum_rig: Skeleton3D = _mum.get_meta("rig", null)
	if mum_rig != null:
		_sit(mum_rig)
		var turn := smoothstep(33.0, 35.0, elapsed) * (1.0 - smoothstep(38.0, 40.0, elapsed))
		_pose(mum_rig, "head", Vector3.UP, turn * 0.9)


func look_by(delta: Vector2) -> void:
	_yaw = clampf(_yaw + delta.x, -PI, PI)
	_pitch = clampf(_pitch + delta.y, -1.25, 1.25)
	if _camera != null:
		_apply_camera()
		_update_gesture()

func _apply_camera() -> void:
	# Lean toward the side glass as the viewer looks past the child.
	var lean := smoothstep(0.20, 0.58, _yaw)
	_camera.position = BACK_SEAT_EYE.lerp(Vector3(0.86, 1.45, -0.74), lean)
	_camera.position.y += sin(PI * lean) * 0.50
	var down := smoothstep(0.15, 0.55, -_pitch)
	_camera.position = _camera.position.lerp(Vector3(-0.19, 1.09, -0.24), down)
	var front := smoothstep(0.55, 1.15, -_yaw)
	_camera.fov = lerpf(64.0, 88.0, maxf(lean, maxf(down, front)))
	_camera.position = _camera.position.lerp(Vector3(0.0, 1.42, -1.88), front)
	_camera.position.y += sin(PI * front) * 0.48
	# Once the lens passes the front occupants, their meshes are behind it.
	_mum.visible = front < 0.8
	_dad.visible = front < 0.8
	_camera.basis = Basis(Vector3.UP, -_yaw) * _base_basis * Basis(Vector3.RIGHT, _pitch)

func _process(delta: float) -> void:
	if automatic:
		advance(delta)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_dragging = event.pressed
	elif event is InputEventMouseMotion and _dragging:
		look_by(Vector2(event.relative.x, -event.relative.y) * 0.004)
	elif event is InputEventScreenTouch:
		if event.pressed:
			_touches[event.index] = true
		else:
			_touches.erase(event.index)
	elif event is InputEventScreenDrag and _touches.has(event.index):
		look_by(Vector2(event.relative.x, -event.relative.y) * 0.004)
	elif event is InputEventKey and event.pressed:
		match event.keycode:
			KEY_LEFT, KEY_A: look_by(Vector2(-0.15, 0))
			KEY_RIGHT, KEY_D: look_by(Vector2(0.15, 0))
			KEY_UP, KEY_W: look_by(Vector2(0, 0.12))
			KEY_DOWN, KEY_S: look_by(Vector2(0, -0.12))
