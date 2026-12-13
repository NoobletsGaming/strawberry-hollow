class_name WorldDesignerPlacementTool
extends ShWorldEditorTool

## Chibi pointer policy for portable placement intents. It identifies durable
## placement IDs through a host query and submits all changes via the shell.

signal selection_changed(placement_ids: Array, anchor: Vector3)
signal bubble_hidden

const PreviewScript := preload("res://addons/sh_placement/scripts/sh_placement_preview.gd")
const TransformScript := preload("res://addons/sh_placement/scripts/sh_placement_transform.gd")

var selection := ShPlacementSelection.new()
var selected_asset_id: StringName = &""
var selected_rotation := Quaternion.IDENTITY
var selection_query: Callable
var preview_parent: Node3D
var preview_scene: PackedScene
var snap_step := Vector3(0.5, 0.0, 0.5)
var select_mode := true
var multi_select := false

var _pointer_id := -1
var _pointer_active := false
var _start_screen := Vector2.ZERO
var _start_world := Vector3.ZERO
var _last_anchor := Vector3.ZERO
var _drag_started := false
var _placement_ghost: ShPlacementPreview
var _ghost_scene: PackedScene


func _init() -> void:
	selection.changed.connect(_on_selection_changed)


func set_asset(asset_id: StringName,
		rotation: Quaternion = Quaternion.IDENTITY) -> void:
	selected_asset_id = asset_id
	selected_rotation = rotation.normalized() if rotation.is_finite() \
			and rotation.length_squared() > 0.000001 else Quaternion.IDENTITY
	select_mode = asset_id.is_empty()
	if select_mode:
		selected_rotation = Quaternion.IDENTITY
	selection.clear()
	_clear_placement_ghost()
	bubble_hidden.emit()


func set_select_mode(enabled: bool) -> void:
	select_mode = enabled
	if enabled:
		selected_asset_id = &""
		selected_rotation = Quaternion.IDENTITY
		_clear_placement_ghost()
	selection.clear()
	bubble_hidden.emit()


func set_placement_preview(parent: Node3D, scene: PackedScene) -> void:
	preview_parent = parent
	preview_scene = scene
	_clear_placement_ghost()
	if _pointer_active and not select_mode:
		_update_placement_ghost(_last_anchor)


func set_multi_select(enabled: bool) -> void:
	multi_select = enabled


func submit_intent(intent: ShPlacementOperation, anchor: Vector3) -> bool:
	if intent == null or not anchor.is_finite():
		return false
	_last_anchor = anchor
	return request_operation(ShWorldEditorOperation.preview(intent))


func request_apply() -> void:
	request_operation(ShWorldEditorOperation.apply(_preview_payload))


func request_cancel(reason: StringName = &"placement_cancelled") -> void:
	request_operation(ShWorldEditorOperation.cancel(null, reason))


func selected_ids() -> Array[StringName]:
	return selection.ids()


func context_anchor() -> Vector3:
	return _last_anchor


func _on_pointer_intent(intent: ShWorldEditorPointerIntent) -> void:
	match intent.phase:
		ShWorldEditorPointerIntent.Phase.PRESS:
			_begin_pointer(intent)
		ShWorldEditorPointerIntent.Phase.MOVE:
			_update_pointer(intent)
		ShWorldEditorPointerIntent.Phase.RELEASE:
			_finish_pointer(intent)
		ShWorldEditorPointerIntent.Phase.CANCEL:
			_clear_pointer()


func _begin_pointer(intent: ShWorldEditorPointerIntent) -> void:
	if _pointer_active:
		return
	var focus := _context.focus_at(intent.position)
	var selection_value: Variant = null
	var placement_id: StringName = &""
	if select_mode:
		selection_value = _selection_value_at(intent.position)
		placement_id = _placement_id_from_value(selection_value)
	if focus.status != ShWorldEditorFocusResult.Status.HIT \
			and (not select_mode or placement_id.is_empty()):
		return
	_pointer_id = intent.pointer_id
	_pointer_active = true
	_start_screen = intent.position
	_start_world = focus.world_position if focus.status == ShWorldEditorFocusResult.Status.HIT \
		else _selection_anchor_from_value(selection_value)
	_last_anchor = _start_world
	_drag_started = false
	if select_mode:
		if placement_id.is_empty():
			if not multi_select:
				selection.clear()
			selection_changed.emit(selection.ids(), _start_world)
			return
		if multi_select:
			selection.toggle(placement_id)
		else:
			selection.select(placement_id)
		selection_changed.emit(selection.ids(), _start_world)
	elif not selected_asset_id.is_empty():
		bubble_hidden.emit()
		_update_placement_ghost(_start_world)


func _update_pointer(intent: ShWorldEditorPointerIntent) -> void:
	if not _pointer_active or intent.pointer_id != _pointer_id:
		return
	var moved := intent.position.distance_to(_start_screen)
	if not _drag_started and moved >= 10.0:
		_drag_started = true
		bubble_hidden.emit()
	var focus := _context.focus_at(intent.position)
	if focus.status == ShWorldEditorFocusResult.Status.HIT:
		_last_anchor = focus.world_position
		if not select_mode and not selected_asset_id.is_empty():
			_update_placement_ghost(_last_anchor)


func _finish_pointer(intent: ShWorldEditorPointerIntent) -> void:
	if not _pointer_active or intent.pointer_id != _pointer_id:
		return
	var focus := _context.focus_at(intent.position)
	var moved := intent.position.distance_to(_start_screen) >= 10.0
	var operation: ShPlacementOperation
	if not select_mode and not selected_asset_id.is_empty():
		if focus.status == ShWorldEditorFocusResult.Status.HIT:
			_last_anchor = focus.world_position
			_update_placement_ghost(_last_anchor)
			operation = ShPlacementOperation.place(selected_asset_id,
				focus.world_position, selected_rotation, 100.0, snap_step)
			selected_asset_id = &""
			select_mode = true
	elif moved and not selection.is_empty() and focus.status == ShWorldEditorFocusResult.Status.HIT:
		var offset := focus.world_position - _start_world
		if offset.length() > 0.001:
			operation = ShPlacementOperation.transform_group(selection.ids(),
				offset, 0.0, -1.0, false, snap_step)
	else:
		_last_anchor = _start_world
		selection_changed.emit(selection.ids(), _last_anchor)
	if operation != null:
		_last_anchor = focus.world_position if focus.status == ShWorldEditorFocusResult.Status.HIT \
			else _start_world
		request_operation(ShWorldEditorOperation.preview(operation))
	_clear_placement_ghost()
	_clear_pointer(false)


func _clear_pointer(hide_bubble: bool = true) -> void:
	_pointer_id = -1
	_pointer_active = false
	_drag_started = false
	if hide_bubble:
		bubble_hidden.emit()


func _selection_value_at(screen_position: Vector2) -> Variant:
	if not selection_query.is_valid():
		return null
	return selection_query.call(screen_position)


func _placement_id_from_value(value: Variant) -> StringName:
	if value is StringName:
		return value
	if value is String:
		return StringName(value)
	if value is Dictionary:
		return StringName(str(value.get("placement_id", "")))
	return &""


func _selection_anchor_from_value(value: Variant) -> Vector3:
	if value is Dictionary:
		var anchor: Variant = value.get("world_position")
		if anchor is Vector3 and anchor.is_finite():
			return anchor
	return _last_anchor


func _on_selection_changed(placement_ids: Array) -> void:
	selection_changed.emit(placement_ids.duplicate(), _last_anchor)


func _on_cancel(_reason: StringName) -> void:
	_clear_pointer()
	_clear_placement_ghost()


func _on_deactivate() -> void:
	_clear_pointer()
	_clear_placement_ghost()


func _update_placement_ghost(world_position: Vector3) -> void:
	if selected_asset_id.is_empty() or preview_scene == null \
			or not is_instance_valid(preview_parent) or not world_position.is_finite():
		return
	var snapped := world_position
	if snap_step.x > 0.0 or snap_step.y > 0.0 or snap_step.z > 0.0:
		snapped = TransformScript.snap_position(snapped, snap_step)
	var record := {"asset_id": String(selected_asset_id), "overrides": {}}
	if AuthoredWorldCatalog.is_terrain_attached_asset(String(selected_asset_id)):
		var bounds := AuthoredWorldCatalog.footprint_local_bounds(record)
		if bounds.size.y > 0.0:
			snapped.y -= bounds.position.y
	var world_transform := Transform3D(Basis(selected_rotation), snapped)
	var local_transform := preview_parent.global_transform.affine_inverse() * world_transform
	if not local_transform.is_finite():
		return
	if not is_instance_valid(_placement_ghost) or _ghost_scene != preview_scene \
			or _placement_ghost.get_parent() != preview_parent:
		_clear_placement_ghost()
		_placement_ghost = PreviewScript.new() as ShPlacementPreview
		if _placement_ghost == null:
			return
		preview_parent.add_child(_placement_ghost)
		if not _placement_ghost.show_scene(preview_scene, local_transform):
			_clear_placement_ghost()
			return
		_ghost_scene = preview_scene
	else:
		_placement_ghost.set_preview_transform(local_transform)


func _clear_placement_ghost() -> void:
	if is_instance_valid(_placement_ghost):
		_placement_ghost.queue_free()
	_placement_ghost = null
	_ghost_scene = null
