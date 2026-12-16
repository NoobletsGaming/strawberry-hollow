class_name ChibiWindAdapter
extends Node
## Game-side wind-field adapter for ShCharacter3D and ChibiAnimationPresenter.
## Samples an injected RunnerWindField3D, forwards visual wind_velocity, and
## applies bounded horizontal drift through ShCharacter3D.set_external_drift_velocity().

const DEFAULT_GROUND_DRIFT_SPEED := 1.45
const DEFAULT_SLIDE_DRIFT_SPEED := 2.40

@export var max_ground_drift_speed := DEFAULT_GROUND_DRIFT_SPEED
@export var max_slide_drift_speed := DEFAULT_SLIDE_DRIFT_SPEED

var _character: ShCharacter3D
var _presenter: ChibiAnimationPresenter
var _wind_field: RunnerWindField3D
var _inside_field := false
var _last_flow := Vector3.ZERO
var _bound := false


func _init() -> void:
	# Run before ShCharacter3D so drift velocity applies on the same physics tick.
	process_physics_priority = -1


func bind(
	character: ShCharacter3D,
	presenter: ChibiAnimationPresenter = null,
	wind_field: RunnerWindField3D = null
) -> bool:
	unbind()
	if not is_instance_valid(character):
		return false
	_character = character
	_presenter = presenter
	_wind_field = wind_field
	_bound = true
	set_physics_process(true)
	return true


func set_wind_field(wind_field: RunnerWindField3D) -> void:
	if _wind_field == wind_field:
		return
	_wind_field = wind_field
	if not is_instance_valid(_wind_field):
		_clear_applied_wind()


func unbind() -> void:
	_clear_applied_wind()
	_character = null
	_presenter = null
	_wind_field = null
	_bound = false
	set_physics_process(false)


func reset() -> void:
	_clear_applied_wind()


func is_bound() -> bool:
	return _bound and is_instance_valid(_character)


func is_inside_wind_field() -> bool:
	return _inside_field


func get_last_flow_velocity() -> Vector3:
	return _last_flow


func _ready() -> void:
	set_physics_process(_bound)


func _exit_tree() -> void:
	unbind()


func _physics_process(_delta: float) -> void:
	if not _bound or not is_instance_valid(_character):
		return
	if not is_instance_valid(_wind_field) or _character.is_external_control_active():
		_clear_applied_wind()
		return
	var sample_point := _character.get_capsule_center_world()
	if not _wind_field.contains_point(sample_point):
		_clear_applied_wind()
		return
	var flow := _wind_field.flow_velocity_at(sample_point)
	if not flow.is_finite():
		_clear_applied_wind()
		return
	_inside_field = true
	_last_flow = flow
	if is_instance_valid(_presenter):
		_presenter.wind_velocity = flow
	var planar_flow := Vector3(flow.x, 0.0, flow.z)
	var reference_speed := maxf(_wind_field.get_reference_speed(), 0.001)
	var gust_weight := clampf(planar_flow.length() / reference_speed, 0.0, 1.0)
	var state_key := _character.get_locomotion_state_key()
	var drift := Vector3.ZERO
	if state_key == ShCharacter3D.AIRBORNE_KEY:
		drift = planar_flow * clampf(_wind_field.airborne_drift_fraction, 0.0, 1.0)
	elif not planar_flow.is_zero_approx():
		var direction := planar_flow.normalized()
		var cap := max_slide_drift_speed if state_key == ShCharacter3D.SLIDING_KEY else max_ground_drift_speed
		drift = direction * (cap * gust_weight)
	_character.set_external_drift_velocity(drift)


func _clear_applied_wind() -> void:
	var had_wind := _inside_field or not _last_flow.is_zero_approx()
	_inside_field = false
	_last_flow = Vector3.ZERO
	if had_wind:
		if is_instance_valid(_character):
			_character.clear_external_drift_velocity()
		if is_instance_valid(_presenter):
			_presenter.wind_velocity = Vector3.ZERO
