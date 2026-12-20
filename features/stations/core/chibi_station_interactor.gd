class_name ChibiStationInteractor
extends ParkourStationInteractor

## Chibi's station selection, controls and animation presentation.
enum TrampolinePhase {
	NONE,
	COMPRESSING,
	REBOUND_CANCEL,
	AIRBORNE,
}

enum PerchPhase {
	NONE,
	ATTRACTING,
	PERCHING,
	HOPPING,
}

@export var pose_receiver_owner_path: NodePath

var _trampoline := ParkourTrampolineBehavior.new()
var _perch := ParkourPerchBehavior.new()
var _balance := ParkourBalanceBehavior.new()
var _line := ParkourLineBehavior.new()
var _swing := ParkourSwingBehavior.new()
var _climb := ParkourClimbBehavior.new()
var trampoline_cooldown: float:
	get:
		return _trampoline.cooldown
	set(value):
		_trampoline.cooldown = value
var pole_cooldown: float:
	get: return _perch.cooldown
	set(value): _perch.cooldown = value
var beam_cooldown: float:
	get: return _balance.cooldown
	set(value): _balance.cooldown = value
var balance_progress: float:
	get: return _balance.progress
	set(value): _balance.progress = value
var balance_direction: float:
	get: return _balance.direction
	set(value): _balance.direction = value
var line_cooldown: float:
	get: return _line.cooldown
	set(value): _line.cooldown = value
var line_progress: float:
	get: return _line.progress
	set(value): _line.progress = value
var line_distance: float:
	get: return _line.distance
	set(value): _line.distance = value
var line_length: float:
	get: return _line.length
	set(value): _line.length = value
var zip_speed: float:
	get: return _line.zip_speed
	set(value): _line.zip_speed = value
var zip_swing_amount: float:
	get: return _line.zip_swing_amount
	set(value): _line.zip_swing_amount = value
var swing_cooldown: float:
	get: return _swing.swing_cooldown
	set(value): _swing.swing_cooldown = value
var swing_angle: float:
	get: return _swing.swing_angle
	set(value): _swing.swing_angle = value
var swing_angular_velocity: float:
	get: return _swing.swing_angular_velocity
	set(value): _swing.swing_angular_velocity = value
var swing_backflip_active: bool:
	get: return _swing.swing_backflip_active
var swing_backflip_progress: float:
	get: return _swing.swing_backflip_progress
	set(value): _swing.swing_backflip_progress = value
var last_swing_release_kind: StringName:
	get: return _swing.last_swing_release_kind
	set(value): _swing.last_swing_release_kind = value
var super_bounce_active: bool:
	get:
		return _trampoline.super_bounce_active
	set(value):
		_trampoline.super_bounce_active = value
var super_bounce_grace_timer: float:
	get:
		return _trampoline.super_bounce_grace_timer
	set(value):
		_trampoline.super_bounce_grace_timer = value
var last_trampoline_velocity: float:
	get:
		return _trampoline.last_velocity
	set(value):
		_trampoline.last_velocity = value
var last_trampoline_super_mult: float:
	get:
		return _trampoline.last_super_mult
	set(value):
		_trampoline.last_super_mult = value
var trampoline_phase: TrampolinePhase:
	get:
		return _trampoline.phase() as TrampolinePhase
var trampoline_pump_tier: int:
	get:
		return _trampoline.pump_tier
	set(value):
		_trampoline.pump_tier = value
var trampoline_compression_duration: float:
	get:
		return _trampoline.compression_duration
	set(value):
		_trampoline.compression_duration = value
var trampoline_compression_depth: float:
	get:
		return _trampoline.compression_depth
	set(value):
		_trampoline.compression_depth = value
var trampoline_compression_progress: float:
	get:
		return _trampoline.compression_progress
	set(value):
		_trampoline.compression_progress = value
var perch_phase: PerchPhase:
	get: return _perch.phase as PerchPhase
var perch_hold_time: float:
	get: return _perch.hold_time
var perch_crunch_load: float:
	get: return _perch.crunch_load
var climb_behavior: ParkourClimbBehavior:
	get: return _climb

func _init() -> void:
	register_behavior(ParkourStationOffer.Mode.TRAMPOLINE, _trampoline)
	register_behavior(ParkourStationOffer.Mode.PERCH, _perch)
	register_behavior(ParkourStationOffer.Mode.BALANCE_BEAM, _balance)
	register_behavior(ParkourStationOffer.Mode.BALANCE_ROPE, _balance)
	register_behavior(ParkourStationOffer.Mode.SLOTH_LINE, _line)
	register_behavior(ParkourStationOffer.Mode.ZIP_LINE, _line)
	register_behavior(ParkourStationOffer.Mode.ROPE_SWING, _swing)
	register_behavior(ParkourStationOffer.Mode.CLIMB_WALL, _climb)


var _left_shift_key_down := false
var _gamepad_perch_hold_down := false
var _touch_perch_hold_down := false
var _perch_hold_override := false
var _has_perch_hold_override := false

func _input(event: InputEvent) -> void:
	super._input(event)
	if event is InputEventKey:
		var key_event := event as InputEventKey
		if (key_event.physical_keycode == KEY_SHIFT or key_event.keycode == KEY_SHIFT) \
			and key_event.location == KEY_LOCATION_LEFT:
			_left_shift_key_down = key_event.pressed
	elif event is InputEventJoypadButton:
		var button_event := event as InputEventJoypadButton
		if button_event.button_index == JOY_BUTTON_LEFT_SHOULDER:
			_gamepad_perch_hold_down = button_event.pressed

func _clear_adapter_input() -> void:
	_left_shift_key_down = false
	_gamepad_perch_hold_down = false
	_touch_perch_hold_down = false

func is_perch_hold_pressed() -> bool:
	if _has_perch_hold_override:
		return _perch_hold_override
	return _left_shift_key_down or _gamepad_perch_hold_down or _touch_perch_hold_down

func is_left_shift_pressed() -> bool:
	return _left_shift_key_down

func is_grip_hold_pressed() -> bool:
	return is_perch_hold_pressed() or super.is_grip_hold_pressed()

func set_touch_perch_hold(held: bool) -> void:
	_touch_perch_hold_down = held

func set_perch_hold_override(held: bool) -> void:
	_has_perch_hold_override = true
	_perch_hold_override = held

func clear_perch_hold_override() -> void:
	_has_perch_hold_override = false
	_perch_hold_override = false

func _resolve_character() -> void:
	super._resolve_character()
	if not is_instance_valid(character) and is_instance_valid(get_parent()):
		character = get_parent().get_node_or_null("Chibi") as ShCharacter3D

func _get_presenter() -> Node:
	if not pose_receiver_owner_path.is_empty():
		return get_node_or_null(pose_receiver_owner_path)
	if is_instance_valid(character):
		return character.get_node_or_null("AnimationPresenter")
	return null


func get_pose_receiver() -> ShPoseReceiver:
	if _has_pose_receiver_override:
		return super.get_pose_receiver()
	var presenter := _get_presenter()
	return presenter.get("pose_receiver") as ShPoseReceiver if is_instance_valid(presenter) else null


func set_balance_presentation(active: bool, walk_phase: float = -1.0) -> void:
	var presenter := _get_presenter()
	if is_instance_valid(presenter) and presenter.has_method("set_balance_presentation"):
		presenter.call("set_balance_presentation", active, walk_phase)


func set_hang_presentation(mode: StringName = &"", phase_or_swing: float = 0.0) -> void:
	var clip := mode
	match mode:
		&"zip": clip = &"zip_glide"
		&"sloth": clip = &"sloth_hang"
		&"crawl": clip = &"sloth_crawl"
	var presenter := _get_presenter()
	if is_instance_valid(presenter) and presenter.has_method("set_hang_presentation"):
		presenter.call("set_hang_presentation", clip, phase_or_swing)


func set_swing_presentation(
	mode: StringName = &"", lean_radians: float = 0.0, pump_sample: Vector2 = Vector2.ZERO
) -> void:
	var clip := mode
	match mode:
		&"swing": clip = &"rope_swing"
		&"swing_forward": clip = &"rope_swing_fwd"
		&"swing_back": clip = &"rope_swing_back"
	var presenter := _get_presenter()
	if is_instance_valid(presenter) and presenter.has_method("set_swing_presentation"):
		presenter.call("set_swing_presentation", clip, lean_radians, pump_sample)


func set_aerial_flip_presentation(
	active: bool, pitch_radians: float = 0.0, progress: float = 0.0, pivot_height: float = 0.68
) -> void:
	var presenter := _get_presenter()
	if is_instance_valid(presenter) and presenter.has_method("set_aerial_flip_presentation"):
		presenter.call("set_aerial_flip_presentation", active, pitch_radians, progress, pivot_height)


func set_climb_presentation(
	kind: StringName = &"", progress: float = 0.0, hand_side: float = 0.0,
	shimmy_velocity: float = 0.0, shimmy_phase: float = 0.0, reach: float = 0.0
) -> void:
	var presenter := _get_presenter()
	if is_instance_valid(presenter) and presenter.has_method("set_climb_presentation"):
		presenter.call("set_climb_presentation", kind, progress, hand_side, shimmy_velocity, shimmy_phase, reach)
