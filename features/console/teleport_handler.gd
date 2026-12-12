class_name ChibiTeleportHandler
extends RefCounted

## Console-owned teleport parsing, policy and level streaming.

const MAX_STREAM_READY_FRAMES := 240
const AdapterScript := preload("res://features/runner/movement/chibi_runner_teleport_adapter.gd")
const ConsoleResult := preload("res://addons/sh_console/types/sh_console_result.gd")
const ConsolePermissionResult := preload("res://addons/sh_console/types/sh_console_permission_result.gd")

var _level: Node
var _runner_adapter: ChibiRunnerTeleportAdapter
var _developer_mode_provider: Callable
var _solo_session_provider: Callable
var _pending := false
var _bound_level_id := 0
var _bound_adapter_id := 0


func bind(
	level: Node,
	runner: ParkourController,
	developer_mode_provider: Callable = Callable(),
	solo_session_provider: Callable = Callable()
) -> void:
	_level = level
	_runner_adapter = AdapterScript.new()
	_runner_adapter.bind(level, runner)
	_developer_mode_provider = developer_mode_provider
	_solo_session_provider = solo_session_provider
	_bound_level_id = level.get_instance_id() if is_instance_valid(level) else 0
	_bound_adapter_id = _runner_adapter.get_instance_id()


func permission(
	context: Variant,
	_command: StringName,
	_arguments: PackedStringArray
) -> Variant:
	var state := _permission_state(context)
	if not bool(state.get("allowed", false)):
		return ConsolePermissionResult.deny(String(state.get("reason", "Permission denied.")))
	return ConsolePermissionResult.allow()


func execute(context: Variant, arguments: PackedStringArray) -> Variant:
	var gate := _permission_state(context)
	if not bool(gate.get("allowed", false)):
		return ConsoleResult.failure(String(gate.get("reason", "Permission denied.")))
	if _pending:
		return ConsoleResult.failure("A teleport is already waiting for the destination.")
	if not _binding_is_current():
		return ConsoleResult.failure("Teleport is unavailable because this level is closing.")

	var parsed := _parse_coordinates(arguments)
	if not bool(parsed.get("ok", false)):
		return ConsoleResult.failure(String(parsed.get("reason", "Invalid coordinates.")))

	_pending = true
	var request_level_id := _bound_level_id
	var request_adapter_id := _bound_adapter_id
	var requested: Vector3 = parsed.get("position", Vector3.ZERO)
	var exact_destination := bool(parsed.get("exact", false))
	if not requested.is_finite():
		_pending = false
		return ConsoleResult.failure("Coordinates must be finite numbers within the supported range.")
	var stream_scope: Dictionary = {}
	var current_position := _runner_adapter.get_world_position()
	var footprint_radius := _runner_adapter.get_footprint_radius()
	if _level.has_method("is_teleport_destination_available"):
		var availability: Variant = _level.call(
			"is_teleport_destination_available", requested, footprint_radius
		)
		if availability is Dictionary and not bool(availability.get("ok", false)):
			_pending = false
			return ConsoleResult.failure(String(availability.get("reason", "The destination is unavailable.")))
		if availability is bool and not availability:
			_pending = false
			return ConsoleResult.failure("The destination is outside the available level area.")

	if _level.has_method("begin_teleport_destination"):
		stream_scope = _level.call("begin_teleport_destination", requested, footprint_radius)
		if not bool(stream_scope.get("ok", false)):
			_pending = false
			return ConsoleResult.failure(String(stream_scope.get("reason", "The destination is unavailable.")))
		if _level.has_method("wait_for_teleport_destination"):
			var is_ready: bool = await _level.call(
				"wait_for_teleport_destination",
				_stream_cells(stream_scope),
				MAX_STREAM_READY_FRAMES
			)
			if not is_ready:
				_finish_stream_scope(stream_scope, current_position)
				_pending = false
				return ConsoleResult.failure("The destination area did not finish loading.")

	gate = _permission_state(context)
	if not bool(gate.get("allowed", false)):
		_finish_stream_scope(stream_scope, _runner_position_or(current_position))
		_pending = false
		return ConsoleResult.failure(String(gate.get("reason", "Permission denied.")))
	if not _binding_matches(request_level_id, request_adapter_id):
		_finish_stream_scope(stream_scope, _runner_position_or(current_position))
		_pending = false
		return ConsoleResult.failure("Teleport was cancelled because this level changed.")

	var validation := _runner_adapter.validate_exact_destination(requested) \
		if exact_destination else _runner_adapter.find_safe_standing_destination(requested.x, requested.z)
	if not bool(validation.get("ok", false)):
		_finish_stream_scope(stream_scope, _runner_position_or(current_position))
		_pending = false
		return ConsoleResult.failure(String(validation.get("reason", "The destination is not safe.")))

	gate = _permission_state(context)
	if not bool(gate.get("allowed", false)):
		_finish_stream_scope(stream_scope, _runner_position_or(current_position))
		_pending = false
		return ConsoleResult.failure(String(gate.get("reason", "Permission denied.")))
	if not _binding_matches(request_level_id, request_adapter_id):
		_finish_stream_scope(stream_scope, _runner_position_or(current_position))
		_pending = false
		return ConsoleResult.failure("Teleport was cancelled because this level changed.")

	var destination: Vector3 = validation.get("position", requested)
	if not _runner_adapter.commit_destination(destination):
		_finish_stream_scope(stream_scope, _runner_position_or(current_position))
		_pending = false
		return ConsoleResult.failure("Teleport was cancelled because this level changed.")
	_finish_stream_scope(stream_scope, destination)
	_pending = false
	return ConsoleResult.success(
		"Teleported to %.2f, %.2f, %.2f." % [destination.x, destination.y, destination.z]
	)


func _permission_state(context: Variant) -> Dictionary:
	var reason := "Teleport is not permitted in this session."
	if _developer_mode_provider.is_valid() and not bool(_developer_mode_provider.call()):
		reason = "Enable developer mode on the title screen by pressing the strawberry three times."
		if _has_context_method(context, "teleport_denial_reason"):
			var developer_reason: Variant = context.call("teleport_denial_reason")
			if developer_reason is String and not developer_reason.is_empty():
				reason = developer_reason
		return {"allowed": false, "reason": reason}
	if _solo_session_provider.is_valid() and not bool(_solo_session_provider.call()):
		reason = "Teleport is only available in a solo session."
		if _has_context_method(context, "teleport_denial_reason"):
			var solo_reason: Variant = context.call("teleport_denial_reason")
			if solo_reason is String and not solo_reason.is_empty():
				reason = solo_reason
		return {"allowed": false, "reason": reason}
	if _has_context_method(context, "can_run_teleport"):
		if bool(context.call("can_run_teleport")):
			return {"allowed": true, "reason": ""}
	elif not _developer_mode_provider.is_valid() or not _solo_session_provider.is_valid():
		return {"allowed": false, "reason": "Teleport permission is unavailable."}
	if _has_context_method(context, "teleport_denial_reason"):
		var supplied_reason: Variant = context.call("teleport_denial_reason")
		if supplied_reason is String and not supplied_reason.is_empty():
			reason = supplied_reason
	return {"allowed": false, "reason": reason}


func _has_context_method(context: Variant, method: StringName) -> bool:
	return context is Object and is_instance_valid(context) and context.has_method(method)


func _parse_coordinates(arguments: PackedStringArray) -> Dictionary:
	if arguments.size() != 2 and arguments.size() != 3:
		return {
			"ok": false,
			"reason": "Usage: /teleport x z or /teleport x y z.",
		}
	var values: Array[float] = []
	for argument in arguments:
		if not argument.is_valid_float():
			return {"ok": false, "reason": "Coordinates must be finite numbers."}
		var coordinate := argument.to_float()
		if not is_finite(coordinate):
			return {"ok": false, "reason": "Coordinates must be finite numbers."}
		values.append(coordinate)
	if values.size() == 2:
		var position := Vector3(values[0], _runner_adapter.get_world_position().y, values[1])
		if not position.is_finite():
			return {"ok": false, "reason": "Coordinates must be finite numbers within the supported range."}
		return {"ok": true, "exact": false, "position": position}
	var exact_position := Vector3(values[0], values[1], values[2])
	if not exact_position.is_finite():
		return {"ok": false, "reason": "Coordinates must be finite numbers within the supported range."}
	return {"ok": true, "exact": true, "position": exact_position}


func _finish_stream_scope(scope: Dictionary, position: Vector3) -> void:
	if scope.is_empty() or not is_instance_valid(_level) or not _level.has_method("finish_teleport_destination"):
		return
	_level.call("finish_teleport_destination", _stream_cells(scope), position)


func _stream_cells(scope: Dictionary) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var raw_cells: Variant = scope.get("cells", [])
	if raw_cells is Array:
		for cell in raw_cells:
			if cell is Vector2i:
				cells.append(cell)
	return cells


func _runner_position_or(fallback: Vector3) -> Vector3:
	return _runner_adapter.get_world_position() if _runner_adapter.is_available() else fallback


func _binding_is_current() -> bool:
	return _binding_matches(_bound_level_id, _bound_adapter_id)


func _binding_matches(level_id: int, adapter_id: int) -> bool:
	return is_instance_valid(_level) and _level.get_instance_id() == level_id \
		and is_instance_valid(_runner_adapter) \
		and _runner_adapter.is_bound_to(_level, adapter_id)
