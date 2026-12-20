extends "res://tests/sandboxed_test.gd"
## #270 New Chibi ledge-hang hand grip. Measures, per hand, how far the
## post-IK palm contact sits from the real lip directly under that hand, on a
## flat lip, a laterally sloped lip and a stepped lip, while hanging and while
## shimmying. Also records when each hand locks.
##
## Holding: each palm stays within MAX_GAP_CM of the lip under it, never over
## air, and an uneven lip catches the lower hand first, at least
## MIN_STAGGER_FRAMES ahead. Shimmying: the hands step one at a time, hand over
## hand, every planted palm stays within MAX_GAP_CM of its lip, and a lifted
## hand never passes through the lip.

const GYM := preload("res://levels/rooftop_gym/rooftop_gym_new_chibi.tscn")
const HANDS: Array[StringName] = [
	ShSupportTarget.SLOT_LEFT_HAND, ShSupportTarget.SLOT_RIGHT_HAND
]
const FIXTURE_ORIGIN := Vector3(60.0, 0.0, 2.0)
const LEDGE_SIZE := Vector3(4.5, 1.65, 2.5)
const SLOPE_DEGREES := 15.0
const STEP_HEIGHT := 0.08
const HOLD_FRAMES := 24
const SHIMMY_FRAMES := 90
const MIN_SHIMMY_STEPS := 4
const MIN_SHIMMY_TRAVEL := 0.20
const MAX_GAP_CM := 1.5
const MIN_STAGGER_FRAMES := 3

var _gym: Node3D
var _actor: ShCharacter3D
var _traversal: ShTraversalController
var _receiver: ShPoseReceiver
var _modifier: ShPoseModifier3D
var _failures := 0
var _fixture_root: Node3D
var _collision_layer := 1

## Per-hand trace for the case being measured.
var _phase := ""
var _trace: Dictionary = {}
var _lock_frames: Dictionary = {}
var _hang_frame := -1
var _steps: Array[StringName] = []
var _travel := 0.0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_gym = GYM.instantiate() as Node3D
	root.add_child(_gym)
	await _step(5)
	var player := _gym.get_node_or_null("Player") as ChibiPlayer
	if not _check(player != null, "New Chibi Gym player exists"):
		quit(1)
		return
	player.set_controls_enabled(false)
	_actor = player.chibi
	_traversal = _actor.get_node_or_null("TraversalController") as ShTraversalController
	var presenter := _actor.get_node_or_null("AnimationPresenter") as ChibiAnimationPresenter
	if not _check(_traversal != null and presenter != null, "Live traversal and presenter exist"):
		quit(1)
		return
	_receiver = presenter.pose_receiver
	_modifier = presenter.pose_modifier
	_modifier.use_physics_interpolation = false
	_modifier.modification_processed.connect(_on_pose_processed)

	var flat := _gym.get_node_or_null("Zone2_WallRunAndLedges/LedgeFlat_180") as StaticBody3D
	if _check(flat != null, "LedgeFlat_180 exists"):
		_collision_layer = flat.collision_layer
		await _measure_case("flat", flat)
	_build_fixtures()
	await _step(2)
	await _measure_case("slope15", _fixture_root.get_node("Slope") as Node3D)
	await _measure_case("step8cm", _fixture_root.get_node("StepHigh") as Node3D)

	print("=== #270 LEDGE HANG HAND GRIP BASELINE: %d failures ===" % _failures)
	quit(1 if _failures > 0 else 0)


func _build_fixtures() -> void:
	_fixture_root = Node3D.new()
	_fixture_root.name = "Issue270Fixtures"
	_gym.add_child(_fixture_root)
	_add_box("Floor", Vector3(30.0, 1.0, 30.0),
		Transform3D(Basis.IDENTITY, FIXTURE_ORIGIN + Vector3(0.0, -0.5, 4.0)))
	# Lip slopes along the hand line (Z); its front face (+X) stays vertical.
	var tilt := Basis(Vector3.RIGHT, deg_to_rad(SLOPE_DEGREES))
	var slope_center_y := LEDGE_SIZE.y - (LEDGE_SIZE.y * 0.5) * cos(deg_to_rad(SLOPE_DEGREES))
	_add_box("Slope", LEDGE_SIZE, Transform3D(tilt, FIXTURE_ORIGIN + Vector3(0.0, slope_center_y, 0.0)))
	# Two flat halves 8 cm apart in height, seam on the hang centre line.
	var half := Vector3(LEDGE_SIZE.x, LEDGE_SIZE.y, LEDGE_SIZE.z * 0.5)
	var step_z := FIXTURE_ORIGIN.z + 8.0
	_add_box("StepLow", half, Transform3D(Basis.IDENTITY,
		Vector3(FIXTURE_ORIGIN.x, half.y * 0.5, step_z + half.z * 0.5)))
	var high := half + Vector3(0.0, STEP_HEIGHT, 0.0)
	_add_box("StepHigh", high, Transform3D(Basis.IDENTITY,
		Vector3(FIXTURE_ORIGIN.x, high.y * 0.5, step_z - half.z * 0.5)))


func _add_box(box_name: String, size: Vector3, xform: Transform3D) -> void:
	var body := StaticBody3D.new()
	body.name = box_name
	body.collision_layer = _collision_layer
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	_fixture_root.add_child(body)
	body.global_transform = xform


func _measure_case(label: String, ledge: Node3D) -> void:
	_phase = ""
	_trace = {}
	_lock_frames = {}
	_hang_frame = -1
	_steps = []
	_travel = 0.0
	# Approach from +X, 2.25 m out, on the hang centre line of the stepped pair.
	var lateral_z := ledge.global_position.z
	if label == "step8cm":
		lateral_z = FIXTURE_ORIGIN.z + 8.0
	# Same run-up as the existing LedgeFlat_180 hang routes.
	var start := Vector3(ledge.global_position.x + 2.25, 0.0, lateral_z)
	_actor.clear_intent()
	_actor.reset_to(Transform3D(Basis.IDENTITY, start))
	await _step(8)

	for frame in 70:
		_actor.set_intent(Vector3.LEFT, frame >= 3 and frame <= 10, false)
		await physics_frame
		_note_locks()
		if _traversal.get_state_key() == ShTraversalController.LEDGE_HANGING_KEY:
			if _hang_frame < 0:
				_hang_frame = Engine.get_physics_frames()
			break
	if not _check(_hang_frame >= 0, label + ": jump toward the lip enters LEDGE_HANG"):
		_actor.clear_intent()
		return
	_actor.clear_intent()
	for _i in 4:
		await physics_frame
		_note_locks()
	_phase = "hold"
	for _i in HOLD_FRAMES:
		await physics_frame
		_note_locks()
	_phase = ""
	# Shimmy toward the lower side of the lip (+Z is lower on the slope; +Z is StepLow).
	_phase = "shimmy"
	var shimmied := 0
	var start_z := _actor.global_position.z
	var last_step: StringName = &""
	for _i in SHIMMY_FRAMES:
		_actor.set_intent(Vector3.BACK, false, false)
		await physics_frame
		if absf(_traversal.get_shimmy_velocity()) > 0.2:
			shimmied += 1
		var stepping := _traversal.get_stepping_hand()
		if stepping != &"" and stepping != last_step:
			_steps.append(stepping)
		last_step = stepping
		if _traversal.get_state_key() != ShTraversalController.LEDGE_HANGING_KEY:
			break
	_travel = _actor.global_position.z - start_z
	_phase = ""
	_actor.clear_intent()
	await _step(4)
	_report(label, shimmied)
	_traversal.cancel_traversal(&"test_reset", true)
	await _step(20)


func _note_locks() -> void:
	for hand in HANDS:
		if _lock_frames.has(hand):
			continue
		var target := _receiver.slot_target(hand)
		if target != null and target.source == ShSupportTarget.Source.TRAVERSAL:
			_lock_frames[hand] = Engine.get_physics_frames()


func _on_pose_processed() -> void:
	if _phase.is_empty():
		return
	for hand in HANDS:
		var target := _receiver.slot_target(hand)
		if target == null or _receiver.slot_weight(hand) < 0.999:
			continue
		# A hand lifted between grips is measured by its replant; mid-air it
		# only has to stay clear of the lip.
		var phase := _phase
		if _phase == "shimmy" and _traversal.get_stepping_hand() == hand:
			phase = "step"
		var sample := _modifier.measure_slot_contact_world(hand)
		if not sample.get("valid", false):
			continue
		var key := "%s/%s" % [phase, hand]
		if not _trace.has(key):
			_trace[key] = {"n": 0, "air": 0, "gap_sum": 0.0, "gap_min": 99.0, "gap_max": -99.0,
				"tgap_sum": 0.0, "tgap_max": 0.0, "tilt_max": 0.0, "palm_y": 0.0, "lip_y": 0.0}
		var t: Dictionary = _trace[key]
		var contact: Vector3 = sample["position"]
		var target_xf := target.resolve_world_transform(false)
		t.n += 1
		# Surface directly under the achieved palm contact.
		var lip := _surface_under(contact)
		if lip.is_empty():
			t.air += 1
		else:
			var gap_cm := (contact.y - float(lip["position"].y)) * 100.0
			t.gap_sum += gap_cm
			t.gap_min = minf(t.gap_min, gap_cm)
			t.gap_max = maxf(t.gap_max, gap_cm)
			t.palm_y = contact.y
			t.lip_y = float(lip["position"].y)
			var palm_up := target_xf.basis.y.normalized()
			var tilt := rad_to_deg(palm_up.angle_to(lip["normal"] as Vector3))
			t.tilt_max = maxf(t.tilt_max, tilt)
		# Surface directly under the submitted target (placement error, before IK).
		var tlip := _surface_under(target_xf.origin)
		if not tlip.is_empty():
			var tgap_cm := absf(target_xf.origin.y - float(tlip["position"].y)) * 100.0
			t.tgap_sum += tgap_cm
			t.tgap_max = maxf(t.tgap_max, tgap_cm)


func _surface_under(point: Vector3) -> Dictionary:
	var space := _actor.get_world_3d().direct_space_state
	var exclude: Array[RID] = [_actor.get_rid()]
	# Sample 2 cm behind the front face toward the lip so a palm hooked on the
	# edge still reads the top it is gripping.
	var probe := point + Vector3.LEFT * 0.02
	var query := PhysicsRayQueryParameters3D.create(
		probe + Vector3.UP * 0.30, probe + Vector3.DOWN * 0.30, _collision_layer, exclude)
	query.collide_with_areas = false
	return space.intersect_ray(query)


func _report(label: String, shimmied: int) -> void:
	var left_lock: int = _lock_frames.get(ShSupportTarget.SLOT_LEFT_HAND, -1)
	var right_lock: int = _lock_frames.get(ShSupportTarget.SLOT_RIGHT_HAND, -1)
	print("%s | hang frame %d | lock L %d R %d (stagger %d frames)" %
		[label, _hang_frame, left_lock, right_lock, absi(left_lock - right_lock)])
	for phase in ["hold", "shimmy"]:
		for hand in HANDS:
			var key := "%s/%s" % [phase, hand]
			var t: Dictionary = _trace.get(key, {})
			if t.is_empty() or t.n == 0:
				print("%s / %s / %s | no held samples" % [label, phase, hand])
				continue
			var on_lip: int = int(t.n) - int(t.air)
			var mean: float = t.gap_sum / float(maxi(on_lip, 1))
			print("%s / %s / %s | n %d, over air %d | palm-to-lip gap mean %.1f cm, range %.1f..%.1f cm | target-to-lip max %.1f cm | palm tilt vs lip max %.1f deg | last palm y %.3f lip y %.3f" %
				[label, phase, hand, t.n, t.air, mean, t.gap_min, t.gap_max, t.tgap_max, t.tilt_max, t.palm_y, t.lip_y])
	print("%s / shimmy | %d of %d frames moving, %.2f m, steps %s" % [label, shimmied, SHIMMY_FRAMES, _travel, _steps])
	_assert_hold(label, left_lock, right_lock)
	_assert_shimmy(label)


func _assert_shimmy(label: String) -> void:
	_check(_travel >= MIN_SHIMMY_TRAVEL, "%s: shimmy travels %.2f m along the lip" % [label, _travel])
	_check(_steps.size() >= MIN_SHIMMY_STEPS, "%s: hands take %d steps while shimmying" % [label, _steps.size()])
	# Hand over hand: both hands keep stepping, and neither steps three times
	# running (one extra re-grip is allowed where a lip step moves a grip).
	var run := 1
	var longest := 1 if not _steps.is_empty() else 0
	var counts := {}
	for i in _steps.size():
		counts[_steps[i]] = int(counts.get(_steps[i], 0)) + 1
		if i > 0:
			run = run + 1 if _steps[i] == _steps[i - 1] else 1
			longest = maxi(longest, run)
	_check(longest <= 2 and int(counts.get(ShSupportTarget.SLOT_LEFT_HAND, 0)) >= 2
		and int(counts.get(ShSupportTarget.SLOT_RIGHT_HAND, 0)) >= 2,
		"%s: hands step hand-over-hand (longest same-hand run %d)" % [label, longest])
	for hand in HANDS:
		var t: Dictionary = _trace.get("shimmy/%s" % hand, {})
		if not _check(not t.is_empty() and int(t.n) > 0, "%s: %s has planted shimmy samples" % [label, hand]):
			continue
		_check(int(t.air) == 0, "%s: %s never plants over air while shimmying" % [label, hand])
		_check(absf(t.gap_min) <= MAX_GAP_CM and absf(t.gap_max) <= MAX_GAP_CM,
			"%s: planted %s within %.1f cm of its lip while shimmying (%.1f..%.1f cm)" % [label, hand, MAX_GAP_CM, t.gap_min, t.gap_max])
		var lifted: Dictionary = _trace.get("step/%s" % hand, {})
		if not lifted.is_empty():
			print("%s / step / %s | n %d, palm above lip %.1f..%.1f cm" % [label, hand, lifted.n, lifted.gap_min, lifted.gap_max])
			_check(float(lifted.gap_min) >= -MAX_GAP_CM,
				"%s: lifted %s stays clear of the lip mid-step (lowest %.1f cm)" % [label, hand, lifted.gap_min])


func _assert_hold(label: String, left_lock: int, right_lock: int) -> void:
	for hand in HANDS:
		var t: Dictionary = _trace.get("hold/%s" % hand, {})
		if not _check(not t.is_empty() and int(t.n) >= HOLD_FRAMES, "%s: %s has held samples" % [label, hand]):
			continue
		_check(int(t.air) == 0, "%s: %s never grips over air" % [label, hand])
		_check(absf(t.gap_min) <= MAX_GAP_CM and absf(t.gap_max) <= MAX_GAP_CM,
			"%s: %s palm within %.1f cm of its lip (%.1f..%.1f cm)" % [label, hand, MAX_GAP_CM, t.gap_min, t.gap_max])
	if not _check(left_lock >= 0 and right_lock >= 0, label + ": both hands lock"):
		return
	if label == "flat":
		_check(left_lock == right_lock, "flat: both hands catch together")
	else:
		# The left hand grips the lower lip on both uneven fixtures.
		_check(right_lock - left_lock >= MIN_STAGGER_FRAMES,
			"%s: lower (left) hand catches first, right %d frames later" % [label, right_lock - left_lock])


func _step(count: int) -> void:
	for _i in count:
		await physics_frame


func _check(condition: bool, message: String) -> bool:
	if condition:
		print("PASS: %s" % message)
	else:
		_failures += 1
		printerr("FAIL: %s" % message)
	return condition
