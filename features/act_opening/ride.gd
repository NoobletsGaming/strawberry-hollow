extends Node3D
## The camera follows Chibi's attention through the moving cabin and back.

signal finished
class SeatPose extends SkeletonModifier3D:
	var ride: Node

	func _process_modification_with_delta(_delta: float) -> void:
		if is_instance_valid(ride):
			ride.apply_child_pose(get_skeleton())

const DURATION := 50.0
const S := preload("res://features/act_opening/ride_shapes.gd")
const R := preload("res://features/act_opening/ride_path.gd")
const ROUTE := preload("res://levels/act_i/ride_route.gd")
const Sound := preload("res://features/act_opening/ride_sound.gd")
const CHIBI := preload("res://features/character/chibi_visual.tscn")
const SeatedChibi := preload("res://features/act_opening/seated_chibi.gd")
const CHIBI_FIT := preload("res://features/act_opening/ride_chibi_fit.gd")
const MUM := preload("res://features/act_opening/family/mum.gd")
const DAD := preload("res://features/act_opening/family/dad.gd")
const MOTORCAR := preload("res://levels/act_i/sunlit_hollow/motorcar.gd")
const CAR_DETAILS := preload("res://features/act_opening/car_details.gd")
const CABIN_SHELL := preload("res://features/act_opening/cabin_shell.gd")
const CABIN_FINISH := preload("res://features/act_opening/cabin_finish.gd")
const RIDE_EXPRESSION := preload("res://features/character/finishes/ride_expression.gd")
const TRIM := Color("#665c50")
const SEAT := Color("#a87962")
const PAD := Color("#bf9476")
const DARK := Color("#414c49")
const BACK_SEAT_EYE := Vector3(-0.68, 1.18, 0.065)
# The finished hatchback's passenger compartment starts behind the bonnet.
const CABIN_SHIFT := Vector3(0, 0, 0.85)
const CAR_SEAT_HIP := 0.70
const DRIVER_SEAT_SCALE := 0.85
# The cabin's floor is 0.2175 m high. The fitted soles otherwise rest at
# 0.2003 m, slightly inside the carpet.
const DRIVER_SOLE_LIFT := 0.0172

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
var _rim: Node3D
var mother := MUM.new()
var father := DAD.new()
var _sound: Node
var _title: CanvasLayer
var _caption: PanelContainer
var _caption_text: Label
var _shot_fade: ColorRect
var _yaw := 0.0
var _pitch := 0.0
var _dragging := false
var _touches: Dictionary = {}
var _done := false
var _base_basis := Basis.IDENTITY
var _child_point := Vector3.ZERO
var _child_focus := Vector3.ZERO
var _child_lean := 0.0
var _seat_contacts: Array[MeshInstance3D] = []
var _reverse_at := INF

func _ready() -> void:
	_curve = route_curve
	if _curve == null:
		push_error("Ride requires a route curve before entering the tree.")
		return
	_reverse_at = ROUTE.reverse_distance(_curve)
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
	_build_shot_fade()
	_sound = Sound.new()
	_sound.name = "Sound"
	add_child(_sound)
	advance(0.0)

func _build_cabin() -> void:
	# Use the same finished hatchback as the arrival.
	CAR_DETAILS.fit(_cab)
	CAR_DETAILS.ride_contact(_cab)
	var source := MOTORCAR.new().load_model()
	if source:
		var body := MeshInstance3D.new()
		body.name = "FamilyHatchback"
		body.mesh = CABIN_SHELL.build(source)
		_cab.add_child(body)
		var dash := MeshInstance3D.new()
		var dash_mesh := ArrayMesh.new()
		dash_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, source.surface_get_arrays(14))
		dash_mesh.surface_set_material(0, source.surface_get_material(14))
		dash.name = "Dashboard"
		dash.mesh = dash_mesh
		_cab.add_child(dash)
		var seat := MeshInstance3D.new()
		var seat_mesh := ArrayMesh.new()
		for i in range(15, 17):
			seat_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, source.surface_get_arrays(i))
			seat_mesh.surface_set_material(i - 15, CABIN_FINISH.upholstery(source.surface_get_material(i)))
		seat.name = "Upholstery"
		seat.mesh = seat_mesh
		seat.position.y = -0.34
		_cab.add_child(seat)
	CABIN_SHELL.dress_seat(_cab, true)
	var cabin := Node3D.new()
	cabin.name = "Cabin"
	_cab.add_child(cabin)
	cabin.position = CABIN_SHIFT
	# Keep the floor inside the rocker panels so its edge cannot read as an
	# exposed slab beneath the moving car.
	S.box(cabin, Vector3(0, 0.20, -0.68), Vector3(1.47, 0.035, 2.70), TRIM)
	# Inner door cards close the wheel wells below the windows. The floor and
	# cards are fitted inside the metal sills, so the road cannot show through.
	for side: float in [-1.0, 1.0]:
		S.box(_cab, Vector3(side * 0.735, 0.62, 0.10), Vector3(0.052, 0.80, 2.39), TRIM)
		S.box(_cab, Vector3(side * 0.702, 0.78, 0.69), Vector3(0.027, 0.37, 0.79), SEAT)
		S.rod(_cab, Vector3(side * 0.678, 0.94, 0.48), Vector3(side * 0.678, 0.94, 0.87),
			0.018, DARK)
	var wheel := TorusMesh.new()
	wheel.inner_radius = 0.15
	wheel.outer_radius = 0.18
	var rim := S.mesh(cabin, wheel, Vector3(-0.49, 1.14, -1.39), DARK)
	rim.rotation.x = PI / 2.7
	S.oval(rim, Vector3.ZERO, Vector3(0.10, 0.055, 0.10), TRIM)
	for i in 3:
		var a := TAU * i / 3.0
		S.rod(rim, Vector3.ZERO, Vector3(cos(a), 0, sin(a)) * 0.155, 0.012, TRIM)
	_rim = rim
	# The curved rear cushion supports the travelling passenger.
	# Her pelvis rests just above the rear cushion (top at 0.86 m).
	# The feet tuck onto it instead of hanging in the front footwell.
	_chibi = _make_chibi(Vector3(0.48, 0.59, 0.225) + CABIN_SHIFT, PI - 0.60)
	_seat_contacts = CABIN_FINISH.install(_cab, _chibi)
	_mum = mother.mount(_cab)
	_dad = father.mount(_cab)

func _make_chibi(pos: Vector3, yaw: float) -> Node3D:
	var actor := Node3D.new()
	actor.name = "Chibi"
	_cab.add_child(actor)
	actor.position = pos
	actor.rotation.y = yaw
	var fit := Node3D.new()
	fit.name = "PassengerFit"
	actor.add_child(fit)
	CHIBI_FIT.apply(fit, 1.0)
	var model := CHIBI.instantiate() as Node3D
	fit.add_child(model)
	var skeleton := model.find_children("*", "Skeleton3D", true, false)
	var rig: Skeleton3D
	if not skeleton.is_empty():
		rig = skeleton[0] as Skeleton3D
		actor.set_meta("rig", rig)
	_seated_chibi.setup(actor, model, rig, true)
	if rig:
		# Apply the seat and reach after AnimationPlayer writes the pose.
		var modifier := SeatPose.new()
		modifier.ride = self
		rig.add_child(modifier)
	return actor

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
	# Keep the conversation in a stable lane, away from the window and the
	# touch controls. It remains readable with sound muted.
	var captions := CanvasLayer.new()
	captions.name = "RideCaptions"
	add_child(captions)
	_caption = PanelContainer.new()
	_caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.15, 0.19, 0.15, 0.91)
	style.set_corner_radius_all(10)
	style.content_margin_left = 14
	style.content_margin_right = 14
	style.content_margin_top = 9
	style.content_margin_bottom = 9
	_caption.add_theme_stylebox_override("panel", style)
	captions.add_child(_caption)
	_caption.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_caption.anchor_right = 0.58
	_caption.offset_left = 18
	_caption.offset_right = -8
	_caption.offset_top = -105
	_caption.offset_bottom = -18
	_caption_text = Label.new()
	_caption_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_caption_text.add_theme_font_size_override("font_size", 18)
	_caption.add_child(_caption_text)
	_caption.hide()

func _build_shot_fade() -> void:
	# A short warm dissolve covers the change from the seat to the street.
	# It never intercepts mouse or touch input.
	var layer := CanvasLayer.new()
	layer.name = "ShotTransition"
	layer.layer = 4
	add_child(layer)
	_shot_fade = ColorRect.new()
	_shot_fade.color = Color("#49372c")
	_shot_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_shot_fade)
	_shot_fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_shot_fade.modulate.a = 0.0

func advance(seconds: float) -> void:
	if _curve == null or _done:
		return
	elapsed = minf(DURATION, elapsed + maxf(0.0, seconds))
	var length := _curve.get_baked_length()
	var distance := R.distance_at(elapsed, length, _reverse_at)
	car_frame = R.frame_at(_curve, distance, _reverse_at)
	# The street is at 0.135 m and the driveway at 0.175 m. The tyre
	# bottoms sit 0.028 m below the chassis origin.
	car_frame.origin.y += 0.163 + 0.04 * smoothstep(length - 20.0, length - 12.0, distance)
	_cab.transform = car_frame
	if _boat != null:
		_boat.rotation.z = sin(elapsed * 2.2) * 0.065
	_apply_camera()
	_update_gesture()
	var label := _title.get_node("Change") as Label
	_title.visible = elapsed >= 7.0 and elapsed <= 13.0
	label.modulate.a = smoothstep(7.0, 8.0, elapsed) * (1.0 - smoothstep(12.0, 13.0, elapsed))
	_update_caption()
	_sound.update_score(elapsed)
	if elapsed >= DURATION:
		_done = true
		_sound.stop_score()
		active_gesture = &""
		gesture_strength = 0.0
		finished.emit()

func _update_caption() -> void:
	_caption.hide()
	for line: Array in Sound.SPEECH:
		if elapsed >= float(line[0]) and elapsed < float(line[1]):
			_caption_text.text = str(line[2])
			_caption.show()
			return

func _update_gesture() -> void:
	var desired: StringName = &""
	var strength := 0.0
	if elapsed >= 1.0 and elapsed <= 5.0:
		desired = &"reach"
		strength = smoothstep(1.0, 2.0, elapsed) * (1.0 - smoothstep(4.1, 5.0, elapsed))
	elif elapsed >= 27.0 and elapsed <= 35.0:
		desired = &"show_boat"
		strength = smoothstep(27.0, 28.7, elapsed) * (1.0 - smoothstep(33.0, 35.0, elapsed))
	active_gesture = desired
	gesture_strength = strength
	var worry := smoothstep(6.5, 8.0, elapsed) * (1.0 - smoothstep(11.0, 13.0, elapsed))
	var turn := smoothstep(30.0, 32.0, elapsed) * (1.0 - smoothstep(35.0, 37.0, elapsed))
	var answer := smoothstep(30.34, 32.05, elapsed) * (1.0 - smoothstep(34.0, 36.0, elapsed))
	# Place the parents at floor level. Their studio rigs solve the seated hips,
	# lap and wheel contacts in metres and keep the driver facing the road.
	mother.place(Vector3(0.49 - turn * 0.108, 0.175, -1.05) + CABIN_SHIFT,
		PI + turn * 0.70, 0, 0, elapsed, 1, 0, CAR_SEAT_HIP)
	# Both turn toward each other, with a little room-side angle so their
	# expressions remain visible through the passenger window.
	mother.back_seat(turn, _cab.to_global(_chibi.position + Vector3(0, 0.72, 0)), elapsed)
	father.place(Vector3(-0.49, 0.175, -1.05) + CABIN_SHIFT, PI, 0, 0, elapsed, 1, 0, CAR_SEAT_HIP)
	# Keep the driver's full silhouette below the curved roof. The fit holds the
	# pelvis and soles in place; the gaze and wheel grips are solved afterward.
	father.fit_car_seat(DRIVER_SEAT_SCALE, DRIVER_SOLE_LIFT)
	father.look(_cab.to_global(Vector3(-0.49, 1.35, -6)), 0.18)
	father.drive(_rim.to_global(Vector3(-0.143, 0, -0.0825)), _rim.to_global(Vector3(0.143, 0, -0.0825)))
	RIDE_EXPRESSION.apply(_seated_chibi.face(), elapsed)
	# Follow the passing detail, then Mum's glance, while the hand stays up.
	var showing := desired == &"show_boat"
	_child_point = Vector3(0.87, 1.35, 0.78) if showing else Vector3(0.87, 1.32, 0.78)
	var glance := smoothstep(30.0, 31.4, elapsed) if showing else 0.0
	var mum_eyes := _cab.to_local(mother.eyes())
	var detail := _child_point.lerp(mum_eyes, glance)
	_child_focus = Vector3(0.84, 1.16 - 0.24 * worry, -0.10).lerp(detail, strength)
	_child_focus = _child_focus.lerp(mum_eyes + Vector3(0.45, 0, 0), answer)
	_child_lean = strength

func apply_child_pose(rig: Skeleton3D) -> void:
	if rig == null or _cab == null:
		return
	_seated_chibi.pose(rig, 1.0, _child_lean)
	_seated_chibi.look_at(rig, _cab.to_global(_child_focus))
	_seated_chibi.reach(rig, "hand_r", _cab.to_global(_child_point), _child_lean)
	CABIN_FINISH.pose_contacts(_cab, rig, _seat_contacts)


func look_by(delta: Vector2) -> void:
	# There is more room to look across the cabin while seated.
	var yaw_limit := 2.0 if elapsed < CABIN_CUT else 0.28
	var pitch_limit := 0.32 if elapsed < CABIN_CUT else 0.18
	_yaw = clampf(_yaw + delta.x, -yaw_limit, yaw_limit)
	_pitch = clampf(_pitch + delta.y, -pitch_limit, pitch_limit)
	if _camera != null:
		_apply_camera()
		_update_gesture()

const CABIN_CUT := 5.2
const CABIN_MARKS := [
	# Inboard and behind the front seatback, clear of the window pillar.
	# The opened passenger well leaves the lap and both feet visible.
	[0.0, Vector3(0.445, 1.49, 0.222), Vector3(0.41, 1.265, 1.045), 90.0],
	[2.6, Vector3(0.468, 1.49, 0.235), Vector3(0.41, 1.265, 1.045), 89.0],
	[5.2, Vector3(0.485, 1.49, 0.254), Vector3(0.41, 1.275, 1.045), 88.5],
]
const CAMERA_MARKS := [
	# Lens and focus are in chassis space, including the registered cabin offset.
	# Pass Chibi's window, arc around the rear, and keep the car in the lake view.
	[0.0, Vector3(2.80, 1.51, 0.53), Vector3(0.48, 1.05, 0.825), 52.0],
	[4.4, Vector3(2.65, 1.48, 0.57), Vector3(0.48, 1.08, 0.825), 52.0],
	[6.4, Vector3(2.05, 1.50, 0.25), Vector3(0.48, 1.38, 1.04), 70.0],
	[8.8, Vector3(2.15, 1.62, 0.50), Vector3(0.35, 1.38, 1.04), 70.0],
	[10.8, Vector3(1.55, 2.70, 3.40), Vector3(0.0, 1.04, 0.10), 64.0],
	[13.5, Vector3(-3.65, 2.12, 3.30), Vector3(0.0, 1.00, -0.25), 60.0],
	[18.0, Vector3(-4.20, 1.92, 2.65), Vector3(0.25, 1.02, -0.45), 60.0],
	[21.0, Vector3(-3.70, 2.20, 3.20), Vector3(0.12, 1.02, -0.38), 60.0],
	[23.0, Vector3(-3.70, 1.85, 1.65), Vector3(0.0, 1.02, -0.35), 60.0],
	[24.1, Vector3(-1.75, 2.80, 3.85), Vector3(0.0, 1.04, 0.10), 60.0],
	[25.0, Vector3(1.60, 2.68, 3.25), Vector3(0.25, 1.05, 0.35), 57.0],
	[26.3, Vector3(2.85, 2.04, 1.75), Vector3(0.35, 1.08, 0.70), 55.0],
	[27.5, Vector3(2.65, 1.54, 0.95), Vector3(0.38, 1.32, 1.04), 53.0],
	[30.5, Vector3(2.05, 1.52, 0.16), Vector3(0.43, 1.18, 0.18), 68.0],
	[35.5, Vector3(2.05, 1.56, 0.08), Vector3(0.43, 1.18, 0.10), 68.0],
	[38.0, Vector3(2.95, 1.68, 0.72), Vector3(0.22, 1.05, 0.20), 60.0],
	[41.0, Vector3(4.30, 2.10, 2.80), Vector3(-0.15, 1.00, -0.40), 62.0],
	[46.0, Vector3(4.30, 2.00, 3.70), Vector3(-0.25, 0.96, -0.55), 58.0],
	[50.0, Vector3(4.30, 2.00, 3.70), Vector3(-0.25, 0.96, -0.55), 58.0],
]

func _camera_point(index: int, column: int, t: float) -> Vector3:
	# Time-aware Hermite interpolation keeps the orbit smooth with uneven marks.
	var prev := maxi(0, index - 1)
	var next := mini(CAMERA_MARKS.size() - 1, index + 2)
	var a: Vector3 = CAMERA_MARKS[index][column]
	var b: Vector3 = CAMERA_MARKS[index + 1][column]
	var span: float = CAMERA_MARKS[index + 1][0] - CAMERA_MARKS[index][0]
	var va: Vector3 = (b - Vector3(CAMERA_MARKS[prev][column])) \
		* span / (float(CAMERA_MARKS[index + 1][0]) - float(CAMERA_MARKS[prev][0]))
	var vb: Vector3 = (Vector3(CAMERA_MARKS[next][column]) - a) \
		* span / (float(CAMERA_MARKS[next][0]) - float(CAMERA_MARKS[index][0]))
	var t2 := t * t
	var t3 := t2 * t
	return (2.0 * t3 - 3.0 * t2 + 1.0) * a + (t3 - 2.0 * t2 + t) * va \
		+ (-2.0 * t3 + 3.0 * t2) * b + (t3 - t2) * vb

static func cabin_lens(time: float) -> Array:
	var i := 0 if time < float(CABIN_MARKS[1][0]) else 1
	var t := smoothstep(float(CABIN_MARKS[i][0]), float(CABIN_MARKS[i + 1][0]), time)
	var eye: Vector3 = Vector3(CABIN_MARKS[i][1]).lerp(Vector3(CABIN_MARKS[i + 1][1]), t)
	var focus: Vector3 = Vector3(CABIN_MARKS[i][2]).lerp(Vector3(CABIN_MARKS[i + 1][2]), t)
	var fov := lerpf(float(CABIN_MARKS[i][3]), float(CABIN_MARKS[i + 1][3]), t)
	return [eye, focus, fov]

static func shot_cover(time: float) -> float:
	return maxf(smoothstep(CABIN_CUT - 0.28, CABIN_CUT, time) \
		* (1.0 - smoothstep(CABIN_CUT, CABIN_CUT + 0.28, time)),
		smoothstep(DURATION - 0.24, DURATION, time))

func _apply_camera() -> void:
	if _shot_fade != null:
		_shot_fade.modulate.a = shot_cover(elapsed)
	if elapsed < CABIN_CUT:
		var lens := cabin_lens(elapsed)
		_camera.global_position = car_frame * Vector3(lens[0])
		_camera.look_at(car_frame * Vector3(lens[1]), Vector3.UP)
		_camera.rotate_object_local(Vector3.UP, -_yaw)
		_camera.rotate_object_local(Vector3.RIGHT, _pitch)
		_camera.fov = float(lens[2])
		return
	# A wide cabin look must not carry into the narrower exterior track.
	_yaw = clampf(_yaw, -0.28, 0.28)
	_pitch = clampf(_pitch, -0.18, 0.18)
	var i := 0
	while i < CAMERA_MARKS.size() - 2 and elapsed > float(CAMERA_MARKS[i + 1][0]):
		i += 1
	var t := clampf((elapsed - float(CAMERA_MARKS[i][0])) / (float(CAMERA_MARKS[i + 1][0]) - float(CAMERA_MARKS[i][0])), 0, 1)
	var local_eye := _camera_point(i, 1, t)
	var target := _camera_point(i, 2, t)
	var eye_world := car_frame * local_eye
	var target_world := car_frame * target
	# Settle at child eye height on the street as the car backs into its drive.
	# The opening scene uses this same lens through the family handoff.
	var settle := smoothstep(40.0, 46.0, elapsed)
	# Follow the car through its turn before holding the final composition.
	var offset := Vector3((car_frame.origin.x + 8.0) * 0.70, 0.0, (car_frame.origin.z - 5.0) * 0.50)
	eye_world = eye_world.lerp(ROUTE.PARK_EYE + offset, settle)
	target_world = target_world.lerp(ROUTE.PARK_FOCUS + offset * 0.5, settle)
	_camera.global_position = eye_world
	_camera.look_at(target_world, Vector3.UP)
	_camera.rotate_object_local(Vector3.UP, -_yaw)
	_camera.rotate_object_local(Vector3.RIGHT, _pitch)
	var fov := lerpf(float(CAMERA_MARKS[i][3]), float(CAMERA_MARKS[i + 1][3]), smoothstep(0, 1, t))
	_camera.fov = lerpf(fov, ROUTE.PARK_FOV, settle)

func _process(delta: float) -> void:
	if automatic:
		# The right stick turns the cabin view at a frame-independent rate.
		var pads := Input.get_connected_joypads()
		if not pads.is_empty():
			var stick := Vector2(Input.get_joy_axis(pads[0], JOY_AXIS_RIGHT_X),
				Input.get_joy_axis(pads[0], JOY_AXIS_RIGHT_Y))
			var strength := inverse_lerp(0.18, 1.0, minf(stick.length(), 1.0))
			if strength > 0.0:
				var direction := stick.normalized() * strength * (1.6 * delta)
				look_by(Vector2(direction.x, -direction.y))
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
		if event.is_action_pressed("move_left"):
			look_by(Vector2(-0.15, 0))
		elif event.is_action_pressed("move_right"):
			look_by(Vector2(0.15, 0))
		elif event.is_action_pressed("move_forward"):
			look_by(Vector2(0, 0.12))
		elif event.is_action_pressed("move_back"):
			look_by(Vector2(0, -0.12))
