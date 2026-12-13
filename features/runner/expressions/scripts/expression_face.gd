class_name ChibiExpressionFace
extends Node

const MeshBuilder := preload("res://features/runner/expressions/face/expression_mesh_builder.gd")

## Runtime expression meshes for the twenty approved face studies.
## The body mesh is rebuilt with its original skinning and blend-shape data so
## animation, blink, and dive-bite updates continue to work while a pose is shown.

const POSE_NAMES: Array[String] = [
	"e01", "e02", "e03", "e04", "e05", "e06", "e07", "e08", "e09", "e10",
	"e11", "e12", "e13", "e14", "e15", "sleepy", "scared", "angry", "sad", "crying",
]

const ENSEMBLE_GEOMETRY_PATH := "res://features/runner/expressions/face/ensemble_geometry.json"
const MOODS_GEOMETRY_PATH := "res://features/runner/expressions/face/moods_geometry.json"
const BAKED_TRANSITION_LIBRARY_PATH := "res://features/runner/expressions/face/baked_transitions.res"
const BAKED_POSE_IDS := {
	0: &"neutral",
	1: &"gentle_neutral",
	3: &"bright_smile",
	4: &"delighted",
}
const SHAPE_BLEND_NAMES: Array[StringName] = [
	&"Expr_Happy", &"Expr_Focused", &"Expr_Effort", &"Expr_Surprised",
]
const MAX_CACHED_POSES := 4
const POSE_BLEND_SHAPES := {
	"scared": {"Expr_Surprised": 0.20},
	"angry": {"Expr_Focused": 0.22, "Expr_Effort": 0.18},
}
const BITE_OVERLAY_HIDE_THRESHOLD := 0.01
const GIGGLE_WARMUP_SOURCE_INDEX := 1
const GIGGLE_WARMUP_TARGET_INDEX := 4
const GIGGLE_WARMUP_BLEND_WEIGHT := 0.5
const WARMUP_RENDER_PROPERTIES: Array[StringName] = [
	&"transform", &"top_level", &"skeleton", &"skin", &"layers", &"cast_shadow",
	&"gi_mode", &"lod_bias", &"extra_cull_margin", &"ignore_occlusion_culling",
	&"visibility_range_begin", &"visibility_range_begin_margin", &"visibility_range_end",
	&"visibility_range_end_margin", &"visibility_range_fade_mode", &"material_override",
	&"material_overlay", &"transparency", &"render_priority", &"sorting_offset",
	&"sorting_use_aabb_center", &"visibility_parent",
]

var _player: Node3D
var _face: MeshInstance3D
var _skeleton: Skeleton3D
var _juice: ChibiJuice
var _original_mesh: ArrayMesh
var _mouth_only_mode := false
var _native_mouth_visible := true
var _mouth_overlay_model_offset := Vector3.ZERO
var _original_surface_overrides: Array = []
var _mouth_surface_index := -1
var _pose_mesh: ArrayMesh
var _mouth_overlay: MeshInstance3D
var _brow_overlay: MeshInstance3D
var _face_attachment: BoneAttachment3D
var _transparent_face_material: StandardMaterial3D
var _overlay_material: StandardMaterial3D
var _eye_fade_materials: Dictionary = {}
var _eye_surface_indices: Array[int] = []
var _eye_closed_weight := 0.0
var _ensemble_geometry: Dictionary = {}
var _moods_geometry: Dictionary = {}
var _pose_assets_cache: Dictionary = {}
var _fall_face_transitions: Dictionary = {}
var _prepared_pose_assets: Dictionary = {}
var _prepared_transitions: Dictionary = {}
var _shared_transition_library: Resource
var _shared_transition_library_checked := false
var _shared_transitions_prepared := false
var _shared_bake_compatible := false
var _pose_index := -1
var _setup_complete := false
var _rooftop_transitions_prepared := false
var _bite_overlays_hidden := false
var _blend_active := false
var _blend_target_index := -1
var _blend_source_index := -1
var _blend_source_is_stable := false
var _blend_transition_target_index := -1
var _blend_elapsed := 0.0
var _blend_duration := 0.0
var _blend_shape_elapsed := 0.0
var _blend_shape_duration := 0.0
var _blend_start_eye_closed := 0.0
var _blend_target_eye_closed := 0.0
var _blend_start_shape_values: Dictionary = {}
var _blend_target_shape_values: Dictionary = {}
var _blend_target_uses_shape_fallback := false
var _last_shape_values: Dictionary = {}
var _last_shape_fallbacks: Dictionary = {}
var _blend_target_face_mesh: ArrayMesh
var _blend_target_mouth_mesh: ArrayMesh
var _blend_target_brow_mesh: ArrayMesh
var _blend_source_face_mesh: ArrayMesh
var _blend_source_mouth_mesh: ArrayMesh
var _blend_source_brow_mesh: ArrayMesh
var _blend_transition_target_face_mesh: ArrayMesh
var _blend_transition_target_mouth_mesh: ArrayMesh
var _blend_transition_target_brow_mesh: ArrayMesh
var _blend_mouth_close_mesh: ArrayMesh
var _blend_mouth_open_mesh: ArrayMesh
var _blend_mouth_two_phase := false
var _blend_mouth_path_start := 0.0
var _blend_mouth_path_end := 1.0
var _blend_reversing_to_base := false
var _blend_face_shape_index := -1
var _blend_mouth_shape_index := -1
var _blend_mouth_open_shape_index := -1
var _blend_brow_shape_index := -1
var _blend_face_start_weight := 0.0
var _blend_face_target_weight := 1.0
var _blend_mouth_start_weight := 0.0
var _blend_mouth_target_weight := 1.0
var _blend_brow_start_weight := 0.0
var _blend_brow_target_weight := 1.0
var _giggle_eye_warmup_instance: MeshInstance3D


func setup(player: Node3D) -> void:
	if not is_instance_valid(player):
		push_error("ChibiExpressionFace.setup needs the live player node.")
		return
	if _setup_complete and _player == player:
		return
	_release_setup()
	_player = player
	_juice = _find_juice(player)
	var rig_binder := _find_rig_binder(player)
	if rig_binder != null:
		_skeleton = rig_binder.skeleton
		_face = rig_binder.expression_mesh
		_mouth_only_mode = _face != null and _face.mesh.get_surface_count() == 1
		if _face == null and _juice != null:
			_face = _juice.character_mesh
		if _face == null:
			_face = rig_binder.mesh_inst
	else:
		_face = _find_face_mesh(player)
		if _face == null and _juice != null:
			_face = _juice.character_mesh
	if _skeleton == null:
		_skeleton = _find_skeleton(player)
	if _face == null or _skeleton == null:
		push_error("ChibiExpressionFace could not find Chibi's skinned face mesh and skeleton.")
		return
	_original_mesh = _face.mesh as ArrayMesh
	if _original_mesh == null:
		push_error("ChibiExpressionFace requires the original ArrayMesh face.")
		return
	_shared_bake_compatible = _is_shared_bake_compatible(rig_binder)
	MeshBuilder.cache_surface_data_from_render_server(_original_mesh)
	_original_surface_overrides.clear()
	for surface_index in range(_original_mesh.get_surface_count()):
		_original_surface_overrides.append(_face.get_surface_override_material(surface_index))
		var surface_material := _get_surface_material(_face, surface_index)
		if surface_material != null and surface_material.resource_name in MeshBuilder.EYE_SURFACES:
			_eye_surface_indices.append(surface_index)
			var eye_material := _original_surface_overrides[surface_index] as StandardMaterial3D
			if eye_material == null:
				eye_material = surface_material as StandardMaterial3D
			if eye_material != null:
				var fade_material := eye_material.duplicate() as StandardMaterial3D
				fade_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				_eye_fade_materials[surface_index] = {
					"material": fade_material,
					"base_alpha": eye_material.albedo_color.a,
				}
		if surface_material != null and surface_material.resource_name.contains("M_Chibi_Mouth"):
			_mouth_surface_index = surface_index
	if _mouth_surface_index < 0:
		# Painted static faces have no separate mouth surface for the expression
		# overlay to replace. Leave the authored face untouched and let the
		# director continue with cloud-only expression cues.
		_release_setup()
		return
	_native_mouth_visible = _face.visible

	_transparent_face_material = StandardMaterial3D.new()
	_transparent_face_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_transparent_face_material.albedo_color = Color(0.0, 0.0, 0.0, 0.0)
	_overlay_material = MeshBuilder.create_overlay_material()
	_create_face_overlays()
	if _juice != null:
		_juice.expression_face = self
	_setup_complete = true


func is_setup_complete() -> bool:
	return _setup_complete


func _is_shared_bake_compatible(rig_binder: ChibiRigBinder) -> bool:
	if _original_mesh == null:
		return false
	var source_path := _original_mesh.resource_path
	if _mouth_only_mode:
		return source_path.begins_with("res://assets/characters/wardrobe/jade.glb::") \
			or source_path.begins_with("res://assets/characters/wardrobe/shaun.glb::")
	if rig_binder == null or rig_binder.appearance != null:
		return false
	return source_path.begins_with("res://assets/characters/chibi_runner.glb::")


func show_pose(index: int) -> void:
	if not _setup_complete:
		push_warning("Call setup(player) before showing a Chibi face pose.")
		return
	if index < 0 or index >= POSE_NAMES.size():
		push_warning("Chibi face pose index is outside the approved 0–19 order.")
		return
	var interrupted_blend := _blend_active
	_clear_blend_state()
	if _pose_index == index and not interrupted_blend:
		_update_mouth_overlay_for_bite()
		return
	if _mouth_only_mode:
		var mouth_only_mesh := _get_pose_assets(index).get("mouth") as ArrayMesh
		if mouth_only_mesh == null:
			push_error("ChibiExpressionFace could not build mouth pose '%s'." % POSE_NAMES[index])
			return
		_pose_index = index
		_pose_mesh = null
		_mouth_overlay.mesh = mouth_only_mesh
		_mouth_overlay.show()
		_update_mouth_overlay_for_bite()
		return

	var pose_name: String = POSE_NAMES[index]
	var pose_assets := _get_pose_assets(index)
	var pose_mesh := pose_assets.get("face") as ArrayMesh
	var mouth_mesh := pose_assets.get("mouth") as ArrayMesh
	var brow_mesh := pose_assets.get("brow") as ArrayMesh
	if pose_mesh == null or mouth_mesh == null or brow_mesh == null:
		push_error("ChibiExpressionFace could not build pose '%s' from its preview geometry." % pose_name)
		return

	_pose_index = index
	_pose_mesh = pose_mesh
	_face.mesh = _pose_mesh
	_face.set_surface_override_material(_mouth_surface_index, _transparent_face_material)
	_mouth_overlay.mesh = mouth_mesh
	_brow_overlay.mesh = brow_mesh
	_mouth_overlay.show()
	_brow_overlay.show()
	_bite_overlays_hidden = false
	_set_eye_closed_weight(1.0 if _eyes_are_closed(pose_name) else 0.0)
	_update_mouth_overlay_for_bite()


## Smoothly blends to an approved pose, or back to the unposed face with -1.
## A new request starts from the face currently on screen, even during a blend.
func blend_to_pose(index: int, seconds: float) -> void:
	if not _setup_complete:
		push_warning("Call setup(player) before blending a Chibi face pose.")
		return
	if index < -1 or index >= POSE_NAMES.size():
		push_warning("Chibi face pose index must be -1 or inside the approved 0–19 order.")
		return
	if _blend_active and index == _blend_target_index:
		return
	if not _blend_active and index == _pose_index:
		_update_mouth_overlay_for_bite()
		return

	var blend_duration := maxf(seconds, 0.0) if is_finite(seconds) else 0.0
	if blend_duration <= 0.0001:
		if index < 0:
			clear_pose()
		else:
			show_pose(index)
		return
	var requested_target_index := 0 if index < 0 else index
	if _blend_active and requested_target_index == maxi(0, _blend_target_index):
		_retarget_same_geometry(index)
		return
	if _blend_active and _blend_reversing_to_base \
		and requested_target_index == _blend_transition_target_index \
		and _can_resume_active_transition_target():
		_resume_active_transition_target(index, blend_duration)
		return
	if _blend_active and requested_target_index == _blend_source_index \
		and _can_reverse_active_blend_to_source():
		_reverse_active_blend_to_source(index, blend_duration)
		return
	if _mouth_only_mode:
		_blend_to_mouth_pose(index, blend_duration)
		return

	var interrupted_blend := _blend_active
	var source_index := maxi(0, _pose_index)
	var original_shape_values := _capture_original_shape_values()
	var start_shape_values: Dictionary = {}
	for shape_name in SHAPE_BLEND_NAMES:
		start_shape_values[shape_name] = _current_shape_value(shape_name)

	# A cleared face and the neutral e01 study share the same art direction. Enter
	# the neutral study as the transition's source so its mouth and brows remain
	# single meshes instead of overlapping the original face surfaces.
	if _pose_mesh == null:
		source_index = 0
		var neutral_assets := _get_pose_assets(0)
		_pose_mesh = neutral_assets.get("face") as ArrayMesh
		_face.mesh = _pose_mesh
		_mouth_overlay.mesh = neutral_assets.get("mouth") as ArrayMesh
		_brow_overlay.mesh = neutral_assets.get("brow") as ArrayMesh
		_mouth_overlay.show()
		_brow_overlay.show()
		_face.set_surface_override_material(_mouth_surface_index, _transparent_face_material)
		_set_eye_closed_weight(0.0)
		_apply_original_shape_values(original_shape_values)
		_bite_overlays_hidden = false
		_update_mouth_overlay_for_bite()

	var source_face := _face.mesh as ArrayMesh
	var source_mouth := _mouth_overlay.mesh as ArrayMesh
	var source_brow := _brow_overlay.mesh as ArrayMesh
	var target_index := requested_target_index
	var target_assets := _get_pose_assets(target_index)
	var target_face := target_assets.get("face") as ArrayMesh
	var target_mouth := target_assets.get("mouth") as ArrayMesh
	var target_brow := target_assets.get("brow") as ArrayMesh
	if source_face == null or target_face == null or target_mouth == null or target_brow == null:
		push_error("ChibiExpressionFace could not build the requested blend endpoints.")
		return

	var prepared_transition: Dictionary = {}
	if not interrupted_blend:
		prepared_transition = _get_shared_transition_bundle(source_index, target_index)
		if prepared_transition.is_empty():
			prepared_transition = _prepared_transitions.get(Vector2i(source_index, target_index), {})
	var transition_face := prepared_transition.get("face") as ArrayMesh
	if transition_face == null and not _blend_active:
		transition_face = _fall_face_transitions.get(Vector2i(maxi(0, _pose_index), target_index))
	if transition_face == null:
		transition_face = _build_transition_face_mesh(source_face, target_face, _face)
	var transition_mouth: ArrayMesh
	var transition_mouth_open: ArrayMesh
	var mouth_two_phase := bool(prepared_transition.get("mouth_two_phase", false))
	if not prepared_transition.is_empty():
		transition_mouth = prepared_transition.get("mouth") as ArrayMesh
		transition_mouth_open = prepared_transition.get("mouth_open") as ArrayMesh
	else:
		var neutral_mouth := _get_pose_assets(0).get("mouth") as ArrayMesh
		mouth_two_phase = not _overlay_topology_matches(_mouth_overlay.mesh as ArrayMesh, target_mouth) \
			and _should_close_mouth_in_two_phases(_mouth_overlay, neutral_mouth, index)
		if mouth_two_phase:
			transition_mouth = _build_mouth_close_transition(_mouth_overlay, neutral_mouth)
			transition_mouth_open = _build_mouth_open_transition(target_mouth, neutral_mouth)
		else:
			transition_mouth = _build_transition_overlay_mesh(_mouth_overlay, target_mouth)
	var transition_brow := prepared_transition.get("brow") as ArrayMesh
	if transition_brow == null:
		transition_brow = _build_transition_overlay_mesh(_brow_overlay, target_brow)
	if transition_face == null or transition_mouth == null or transition_brow == null \
		or (mouth_two_phase and transition_mouth_open == null):
		push_error("ChibiExpressionFace could not build the requested transition meshes.")
		return

	var current_eye_closed := _eye_closed_weight
	var target_eye_closed := 0.0
	if index >= 0 and _eyes_are_closed(POSE_NAMES[index]):
		target_eye_closed = 1.0
	_clear_blend_state()
	_blend_active = true
	_blend_target_index = index
	_blend_source_index = source_index if not interrupted_blend else -1
	_blend_source_is_stable = not interrupted_blend
	_blend_transition_target_index = target_index
	_blend_elapsed = 0.0
	_blend_duration = blend_duration
	_blend_shape_elapsed = 0.0
	_blend_shape_duration = blend_duration
	_blend_start_eye_closed = current_eye_closed
	_blend_target_eye_closed = target_eye_closed
	_blend_start_shape_values = start_shape_values
	_blend_target_shape_values = _shape_values_for_pose(index)
	_blend_target_uses_shape_fallback = index < 0
	_blend_target_face_mesh = target_face
	_blend_target_mouth_mesh = target_mouth
	_blend_target_brow_mesh = target_brow
	_blend_transition_target_face_mesh = target_face
	_blend_transition_target_mouth_mesh = target_mouth
	_blend_transition_target_brow_mesh = target_brow
	_blend_source_face_mesh = source_face if not interrupted_blend else null
	_blend_source_mouth_mesh = source_mouth if not interrupted_blend else null
	_blend_source_brow_mesh = source_brow if not interrupted_blend else null
	_blend_mouth_close_mesh = transition_mouth
	_blend_mouth_open_mesh = transition_mouth_open
	_blend_mouth_two_phase = mouth_two_phase
	_blend_reversing_to_base = false
	_blend_face_start_weight = 0.0
	_blend_face_target_weight = 1.0
	_blend_mouth_start_weight = 0.0
	_blend_mouth_target_weight = 1.0
	_blend_brow_start_weight = 0.0
	_blend_brow_target_weight = 1.0
	_face.mesh = transition_face
	_pose_mesh = transition_face
	_mouth_overlay.mesh = transition_mouth
	_brow_overlay.mesh = transition_brow
	_pose_index = index
	_mouth_overlay.show()
	_brow_overlay.show()
	_apply_original_shape_values(original_shape_values)
	_blend_face_shape_index = MeshBuilder.find_mesh_blend_shape(transition_face, MeshBuilder.TRANSITION_BLEND_SHAPE)
	_blend_mouth_shape_index = MeshBuilder.find_mesh_blend_shape(transition_mouth, MeshBuilder.TRANSITION_BLEND_SHAPE)
	_blend_mouth_open_shape_index = MeshBuilder.find_mesh_blend_shape(transition_mouth_open, MeshBuilder.TRANSITION_BLEND_SHAPE)
	_blend_brow_shape_index = MeshBuilder.find_mesh_blend_shape(transition_brow, MeshBuilder.TRANSITION_BLEND_SHAPE)
	_set_transition_weights(0.0)
	_bite_overlays_hidden = false
	_set_eye_closed_weight(current_eye_closed)
	_update_mouth_overlay_for_bite()


func _retarget_same_geometry(index: int) -> void:
	var current_shape_values: Dictionary = {}
	for shape_name in SHAPE_BLEND_NAMES:
		current_shape_values[shape_name] = _current_shape_value(shape_name)
	var remaining_shape_time := maxf(_blend_duration - _blend_elapsed, 0.0)
	_blend_start_shape_values = current_shape_values
	_blend_target_shape_values = _shape_values_for_pose(index)
	_blend_target_uses_shape_fallback = index < 0
	_blend_shape_elapsed = 0.0
	_blend_shape_duration = remaining_shape_time
	_blend_target_index = index
	_pose_index = index
	# Clear (-1) and explicit neutral (0) share the same transition geometry,
	# but keep their different completion and live blend-shape semantics.


func _reverse_active_blend_to_source(index: int, blend_duration: float) -> void:
	var mouth_path_position := _current_mouth_path_position()
	var current_shape_values: Dictionary = {}
	for shape_name in SHAPE_BLEND_NAMES:
		current_shape_values[shape_name] = _current_shape_value(shape_name)
	_blend_start_shape_values = current_shape_values
	_blend_target_shape_values = _shape_values_for_pose(index)
	_blend_target_uses_shape_fallback = index < 0
	_blend_shape_elapsed = 0.0
	_blend_shape_duration = blend_duration
	_blend_start_eye_closed = _eye_closed_weight
	_blend_target_eye_closed = 1.0 if index >= 0 and _eyes_are_closed(POSE_NAMES[index]) else 0.0
	_blend_target_face_mesh = _blend_source_face_mesh
	_blend_target_mouth_mesh = _blend_source_mouth_mesh
	_blend_target_brow_mesh = _blend_source_brow_mesh
	_blend_target_index = index
	_pose_index = index
	_blend_elapsed = 0.0
	_blend_duration = blend_duration
	_blend_reversing_to_base = true
	_blend_mouth_two_phase = _blend_mouth_open_mesh != null
	_blend_face_start_weight = _get_instance_blend_shape_value(_face, _blend_face_shape_index)
	_blend_face_target_weight = 0.0
	_blend_mouth_path_start = mouth_path_position
	_blend_mouth_path_end = 0.0
	_blend_mouth_start_weight = _get_instance_blend_shape_value(_mouth_overlay, _blend_mouth_shape_index)
	_blend_mouth_target_weight = 0.0
	_blend_brow_start_weight = _get_instance_blend_shape_value(_brow_overlay, _blend_brow_shape_index)
	_blend_brow_target_weight = 0.0
	_set_transition_weights(0.0)
	_update_mouth_transition_weight()
	_set_eye_closed_weight(_blend_start_eye_closed)
	_update_mouth_overlay_for_bite()


func _can_reverse_active_blend_to_source() -> bool:
	if not _blend_active or not _blend_source_is_stable:
		return false
	# The baked open phase is exactly neutral only for blends whose destination
	# is the neutral pose. Other two-phase retargets keep the exact dynamic path.
	return _blend_mouth_open_mesh == null or maxi(0, _blend_target_index) == 0


func _can_resume_active_transition_target() -> bool:
	if not _blend_source_is_stable or _blend_transition_target_face_mesh == null:
		return false
	return true


func _resume_active_transition_target(index: int, blend_duration: float) -> void:
	var mouth_path_position := _current_mouth_path_position()
	var current_shape_values: Dictionary = {}
	for shape_name in SHAPE_BLEND_NAMES:
		current_shape_values[shape_name] = _current_shape_value(shape_name)
	_blend_start_shape_values = current_shape_values
	_blend_target_shape_values = _shape_values_for_pose(index)
	_blend_target_uses_shape_fallback = index < 0
	_blend_shape_elapsed = 0.0
	_blend_shape_duration = blend_duration
	_blend_start_eye_closed = _eye_closed_weight
	_blend_target_eye_closed = 1.0 if index >= 0 and _eyes_are_closed(POSE_NAMES[index]) else 0.0
	_blend_target_face_mesh = _blend_transition_target_face_mesh
	_blend_target_mouth_mesh = _blend_transition_target_mouth_mesh
	_blend_target_brow_mesh = _blend_transition_target_brow_mesh
	_blend_target_index = index
	_pose_index = index
	_blend_elapsed = 0.0
	_blend_duration = blend_duration
	_blend_reversing_to_base = false
	_blend_mouth_two_phase = _blend_mouth_open_mesh != null
	_blend_mouth_path_start = mouth_path_position
	_blend_mouth_path_end = 1.0
	_blend_face_start_weight = _get_instance_blend_shape_value(_face, _blend_face_shape_index)
	_blend_face_target_weight = 1.0
	_blend_mouth_start_weight = _get_instance_blend_shape_value(_mouth_overlay, _blend_mouth_shape_index)
	_blend_mouth_target_weight = 1.0
	_blend_brow_start_weight = _get_instance_blend_shape_value(_brow_overlay, _blend_brow_shape_index)
	_blend_brow_target_weight = 1.0
	_set_transition_weights(0.0)
	_update_mouth_transition_weight()
	_set_eye_closed_weight(_blend_start_eye_closed)
	_update_mouth_overlay_for_bite()


func _get_instance_blend_shape_value(instance: MeshInstance3D, shape_index: int) -> float:
	if instance == null or not is_instance_valid(instance) or shape_index < 0:
		return 0.0
	return instance.get_blend_shape_value(shape_index)


func _current_mouth_path_position() -> float:
	if not _blend_mouth_two_phase or _blend_duration <= 0.0:
		return _blend_mouth_path_start
	var blend_weight := clampf(_blend_elapsed / _blend_duration, 0.0, 1.0)
	return lerpf(_blend_mouth_path_start, _blend_mouth_path_end, blend_weight)


func _blend_to_mouth_pose(index: int, blend_duration: float) -> void:
	if _mouth_overlay == null or _face == null:
		push_error("ChibiExpressionFace could not bind Jade's mouth overlay target.")
		return
	var interrupted_blend := _blend_active
	var source_index := maxi(0, _pose_index)
	var start_shape_values: Dictionary = {}
	for shape_name in SHAPE_BLEND_NAMES:
		start_shape_values[shape_name] = _current_shape_value(shape_name)
	if _mouth_overlay.mesh == null:
		source_index = 0
		_mouth_overlay.mesh = _get_pose_assets(0).get("mouth") as ArrayMesh
		_mouth_overlay.show()
		_face.visible = false
	var source_mouth := _mouth_overlay.mesh as ArrayMesh
	var target_index := 0 if index < 0 else index
	var target_mouth := _get_pose_assets(target_index).get("mouth") as ArrayMesh
	var neutral_mouth := _get_pose_assets(0).get("mouth") as ArrayMesh
	if target_mouth == null or neutral_mouth == null:
		push_error("ChibiExpressionFace could not build the requested Jade mouth blend endpoints.")
		return
	var prepared_transition: Dictionary = {}
	if not interrupted_blend:
		prepared_transition = _get_shared_transition_bundle(source_index, target_index)
		if prepared_transition.is_empty():
			prepared_transition = _prepared_transitions.get(Vector2i(source_index, target_index), {})
	var mouth_two_phase := bool(prepared_transition.get("mouth_two_phase", false))
	var transition_mouth: ArrayMesh
	var transition_mouth_open: ArrayMesh
	if not prepared_transition.is_empty():
		transition_mouth = prepared_transition.get("mouth") as ArrayMesh
		transition_mouth_open = prepared_transition.get("mouth_open") as ArrayMesh
	else:
		mouth_two_phase = not _overlay_topology_matches(_mouth_overlay.mesh as ArrayMesh, target_mouth) \
			and _should_close_mouth_in_two_phases(_mouth_overlay, neutral_mouth, index)
		if mouth_two_phase:
			transition_mouth = _build_mouth_close_transition(_mouth_overlay, neutral_mouth)
			transition_mouth_open = _build_mouth_open_transition(target_mouth, neutral_mouth)
		else:
			transition_mouth = _build_transition_overlay_mesh(_mouth_overlay, target_mouth)
	if transition_mouth == null or (mouth_two_phase and transition_mouth_open == null):
		push_error("ChibiExpressionFace could not build the requested Jade mouth transition.")
		return
	_clear_blend_state()
	_blend_active = true
	_blend_target_index = index
	_blend_source_index = source_index if not interrupted_blend else -1
	_blend_source_is_stable = not interrupted_blend
	_blend_transition_target_index = target_index
	_blend_elapsed = 0.0
	_blend_duration = blend_duration
	_blend_shape_elapsed = 0.0
	_blend_shape_duration = blend_duration
	_blend_start_shape_values = start_shape_values
	_blend_target_shape_values = _shape_values_for_pose(index)
	_blend_target_uses_shape_fallback = index < 0
	_blend_target_mouth_mesh = target_mouth
	_blend_transition_target_mouth_mesh = target_mouth
	_blend_source_mouth_mesh = source_mouth if not interrupted_blend else null
	_blend_mouth_close_mesh = transition_mouth
	_blend_mouth_open_mesh = transition_mouth_open
	_blend_mouth_two_phase = mouth_two_phase
	_blend_reversing_to_base = false
	_blend_mouth_start_weight = 0.0
	_blend_mouth_target_weight = 1.0
	_mouth_overlay.mesh = transition_mouth
	_mouth_overlay.show()
	_face.visible = false
	_blend_mouth_shape_index = MeshBuilder.find_mesh_blend_shape(transition_mouth, MeshBuilder.TRANSITION_BLEND_SHAPE)
	_blend_mouth_open_shape_index = MeshBuilder.find_mesh_blend_shape(transition_mouth_open, MeshBuilder.TRANSITION_BLEND_SHAPE)
	_set_transition_weights(0.0)
	_bite_overlays_hidden = false
	_update_mouth_overlay_for_bite()


func clear_pose() -> void:
	_clear_blend_state()
	if _mouth_only_mode:
		if _face != null and is_instance_valid(_face):
			_face.visible = _native_mouth_visible
		if _mouth_overlay != null and is_instance_valid(_mouth_overlay):
			_mouth_overlay.hide()
			_mouth_overlay.mesh = null
		_pose_mesh = null
		_pose_index = -1
		_eye_closed_weight = 0.0
		_bite_overlays_hidden = false
		return
	if _face != null and is_instance_valid(_face) and _original_mesh != null:
		_face.mesh = _original_mesh
		for surface_index in range(_original_surface_overrides.size()):
			_face.set_surface_override_material(surface_index, _original_surface_overrides[surface_index])
	if _mouth_overlay != null and is_instance_valid(_mouth_overlay):
		_mouth_overlay.hide()
		_mouth_overlay.mesh = null
	if _brow_overlay != null and is_instance_valid(_brow_overlay):
		_brow_overlay.hide()
		_brow_overlay.mesh = null
	_pose_mesh = null
	_pose_index = -1
	_eye_closed_weight = 0.0
	_bite_overlays_hidden = false


## ChibiJuice is the only per-frame blend-shape writer. Active poses provide
## their approved baseline weights through this hook; blink and bite stay live.
func get_pose_blend_shape_value(shape_name: StringName, fallback: float) -> float:
	_last_shape_fallbacks[shape_name] = fallback
	var value := fallback
	if _blend_active:
		var start_value := float(_blend_start_shape_values.get(shape_name, fallback))
		var target_value := _blend_target_shape_value(shape_name, fallback)
		value = lerpf(start_value, target_value, _blend_shape_eased_weight())
	elif _pose_index >= 0:
		value = _get_pose_shape_value(_pose_index, shape_name)
	_last_shape_values[shape_name] = value
	return value


func get_pose_name(index: int) -> String:
	if index < 0 or index >= POSE_NAMES.size():
		return ""
	return POSE_NAMES[index]


func _process(_delta: float) -> void:
	if _blend_active:
		_blend_elapsed = minf(_blend_duration, _blend_elapsed + _delta)
		_blend_shape_elapsed = minf(_blend_shape_duration, _blend_shape_elapsed + _delta)
		var blend_weight := _blend_eased_weight()
		_set_transition_weights(blend_weight)
		_update_mouth_transition_weight()
		_set_eye_closed_weight(lerpf(_blend_start_eye_closed, _blend_target_eye_closed, blend_weight))
		_update_mouth_overlay_for_bite()
		if _blend_elapsed >= _blend_duration:
			_finish_blend()
	elif _mouth_only_mode or _pose_mesh != null:
		_update_mouth_overlay_for_bite()


func _exit_tree() -> void:
	_release_setup()


func _release_setup() -> void:
	_clear_giggle_eye_fade_warmup()
	clear_pose()
	if _juice != null and is_instance_valid(_juice) and _juice.expression_face == self:
		_juice.expression_face = null
	if _face_attachment != null and is_instance_valid(_face_attachment):
		_face_attachment.free()
	_player = null
	_face = null
	_skeleton = null
	_juice = null
	_original_mesh = null
	_original_surface_overrides.clear()
	_eye_fade_materials.clear()
	_eye_surface_indices.clear()
	_mouth_surface_index = -1
	_mouth_only_mode = false
	_native_mouth_visible = true
	_mouth_overlay_model_offset = Vector3.ZERO
	_pose_mesh = null
	_face_attachment = null
	_mouth_overlay = null
	_brow_overlay = null
	_transparent_face_material = null
	_overlay_material = null
	_ensemble_geometry.clear()
	_moods_geometry.clear()
	_pose_assets_cache.clear()
	_fall_face_transitions.clear()
	_prepared_pose_assets.clear()
	_prepared_transitions.clear()
	_shared_transitions_prepared = false
	_shared_bake_compatible = false
	_pose_index = -1
	_setup_complete = false
	_rooftop_transitions_prepared = false
	_bite_overlays_hidden = false
	_eye_closed_weight = 0.0
	_last_shape_values.clear()
	_last_shape_fallbacks.clear()


## Build stable rooftop transitions while the scene is loading. Runtime blends
## that interrupt or target another pose use the CPU arrays retained with their
## source meshes, so no live transition needs a GPU buffer readback.
func prepare_rooftop_transitions() -> void:
	if not _setup_complete or _rooftop_transitions_prepared:
		return
	prepare_shared_transitions()
	_rooftop_transitions_prepared = true
	for index in [0, 1, 3, 4, 9, 11, 14]:
		if _prepared_pose_assets.has(index):
			continue
		_prepared_pose_assets[index] = _get_pose_assets(index)
		_pose_assets_cache.erase(index)
	if _mouth_only_mode:
		for pair: Vector2i in [Vector2i(0, 1), Vector2i(1, 4), Vector2i(4, 1)]:
			var mouth_bundle := _build_prepared_mouth_transition(pair.x, pair.y)
			if not mouth_bundle.is_empty():
				_prepared_transitions[pair] = mouth_bundle
		return

	var source := MeshInstance3D.new()
	for pair: Vector2i in [
		Vector2i(0, 11), Vector2i(11, 14), Vector2i(14, 9),
		Vector2i(11, 9), Vector2i(9, 0), Vector2i(14, 0),
		Vector2i(1, 11),
	]:
		source.mesh = _prepared_pose_assets[pair.x].face
		_fall_face_transitions[pair] = _build_transition_face_mesh(
			source.mesh, _prepared_pose_assets[pair.y].face, source
		)
	source.free()

	for pair: Vector2i in [Vector2i(0, 1), Vector2i(1, 4), Vector2i(4, 1)]:
		if _prepared_transitions.has(pair):
			continue
		var bundle := _build_prepared_transition(pair.x, pair.y)
		if not bundle.is_empty():
			_prepared_transitions[pair] = bundle


## Draws the prepared eye-fade midpoint in the runner's live viewport.
## The returned instance ID is the cleanup token; this does not touch the live face.
func begin_giggle_eye_fade_warmup() -> int:
	if is_instance_valid(_giggle_eye_warmup_instance) or not _can_begin_giggle_eye_fade_warmup():
		return -1
	var transition: Dictionary = _prepared_transitions.get(
		Vector2i(GIGGLE_WARMUP_SOURCE_INDEX, GIGGLE_WARMUP_TARGET_INDEX), {}
	)
	var transition_face := transition.get("face") as ArrayMesh
	var host := _face.get_parent()
	if transition_face == null or host == null:
		return -1
	var warmup_face := MeshInstance3D.new()
	warmup_face.name = "GiggleEyeFadeWarmup"
	_copy_warmup_render_properties(_face, warmup_face)
	warmup_face.mesh = transition_face
	_copy_warmup_blend_shapes(_face, warmup_face, transition_face)
	_copy_warmup_surface_overrides(warmup_face, transition_face)
	if not _apply_warmup_eye_fade(warmup_face, transition_face):
		warmup_face.free()
		return -1
	if _mouth_surface_index >= 0:
		warmup_face.set_surface_override_material(_mouth_surface_index, _transparent_face_material)
	host.add_child(warmup_face)
	if warmup_face.top_level:
		warmup_face.global_transform = _face.global_transform
	else:
		warmup_face.transform = _face.transform
	_giggle_eye_warmup_instance = warmup_face
	return warmup_face.get_instance_id()


## Removes the temporary draw node. Safe to call more than once.
func end_giggle_eye_fade_warmup(token: int) -> void:
	if not is_instance_valid(_giggle_eye_warmup_instance):
		_giggle_eye_warmup_instance = null
		return
	if token <= 0 or token != _giggle_eye_warmup_instance.get_instance_id():
		return
	_clear_giggle_eye_fade_warmup()


func _can_begin_giggle_eye_fade_warmup() -> bool:
	if not _setup_complete or _mouth_only_mode or Engine.is_editor_hint():
		return false
	if DisplayServer.get_name() == "headless" or RenderingServer.get_rendering_device() == null:
		return false
	if _face == null or not is_instance_valid(_face) or not _face.is_visible_in_tree():
		return false
	if _face.material_override != null or _face.get_parent() == null:
		return false
	if _eye_surface_indices.size() != MeshBuilder.EYE_SURFACES.size() \
		or _eye_fade_materials.size() != _eye_surface_indices.size():
		return false
	var transition: Dictionary = _prepared_transitions.get(
		Vector2i(GIGGLE_WARMUP_SOURCE_INDEX, GIGGLE_WARMUP_TARGET_INDEX), {}
	)
	return transition.get("face") is ArrayMesh


func _copy_warmup_render_properties(source: MeshInstance3D, target: MeshInstance3D) -> void:
	var target_properties: Dictionary = {}
	for property: Dictionary in target.get_property_list():
		target_properties[StringName(property.get("name", ""))] = true
	for property_name: StringName in WARMUP_RENDER_PROPERTIES:
		if target_properties.has(property_name):
			target.set(property_name, source.get(property_name))
	target.visible = source.visible


func _copy_warmup_blend_shapes(
	source: MeshInstance3D, target: MeshInstance3D, transition_mesh: ArrayMesh
) -> void:
	for shape_index in range(source.get_blend_shape_count()):
		var source_mesh := source.mesh as ArrayMesh
		if source_mesh == null:
			return
		var shape_name := source_mesh.get_blend_shape_name(shape_index)
		var target_shape_index := MeshBuilder.find_mesh_blend_shape(transition_mesh, shape_name)
		if target_shape_index >= 0:
			target.set_blend_shape_value(target_shape_index, source.get_blend_shape_value(shape_index))
	var transition_shape_index := MeshBuilder.find_mesh_blend_shape(transition_mesh, MeshBuilder.TRANSITION_BLEND_SHAPE)
	if transition_shape_index >= 0:
		target.set_blend_shape_value(transition_shape_index, GIGGLE_WARMUP_BLEND_WEIGHT)


func _copy_warmup_surface_overrides(target: MeshInstance3D, transition_mesh: ArrayMesh) -> void:
	var source_surface_count := _face.mesh.get_surface_count() if _face.mesh != null else 0
	for surface_index in range(mini(source_surface_count, transition_mesh.get_surface_count())):
		target.set_surface_override_material(
			surface_index, _face.get_surface_override_material(surface_index)
		)


func _apply_warmup_eye_fade(target: MeshInstance3D, transition_mesh: ArrayMesh) -> bool:
	for surface_index in _eye_surface_indices:
		if surface_index >= transition_mesh.get_surface_count() or not _eye_fade_materials.has(surface_index):
			return false
		var fade: Dictionary = _eye_fade_materials[surface_index]
		var base_material := fade.get("material") as StandardMaterial3D
		if base_material == null:
			return false
		var warmup_material := base_material.duplicate() as StandardMaterial3D
		if warmup_material == null:
			return false
		var color := warmup_material.albedo_color
		color.a = float(fade.get("base_alpha", color.a)) * (1.0 - GIGGLE_WARMUP_BLEND_WEIGHT)
		warmup_material.albedo_color = color
		target.set_surface_override_material(surface_index, warmup_material)
	return true


func _clear_giggle_eye_fade_warmup() -> void:
	if not is_instance_valid(_giggle_eye_warmup_instance):
		_giggle_eye_warmup_instance = null
		return
	_giggle_eye_warmup_instance.hide()
	_giggle_eye_warmup_instance.queue_free()
	_giggle_eye_warmup_instance = null


## Loads shared baked expression data and caches references without copying CPU
## surface arrays. Levels can call this during covered loading; dynamic fallbacks
## populate CPU arrays only if a non-baked transition later needs them.
func prepare_shared_transitions() -> void:
	if not _setup_complete or _shared_transitions_prepared:
		return
	_shared_transitions_prepared = true
	if not _shared_bake_compatible:
		return
	_get_shared_transition_library()
	for index in [0, 1, 3, 4]:
		_prepared_pose_assets[index] = _get_pose_assets(index)
		_pose_assets_cache.erase(index)
	for pair: Vector2i in [
		Vector2i(0, 1), Vector2i(1, 0),
		Vector2i(0, 3), Vector2i(3, 0),
		Vector2i(1, 3), Vector2i(3, 1),
		Vector2i(1, 4), Vector2i(4, 1),
	]:
		var bundle := _get_shared_transition_bundle(pair.x, pair.y)
		if not bundle.is_empty():
			_prepared_transitions[pair] = bundle


func _get_shared_transition_library() -> Resource:
	if _shared_transition_library_checked:
		return _shared_transition_library
	_shared_transition_library_checked = true
	if not ResourceLoader.exists(BAKED_TRANSITION_LIBRARY_PATH):
		return null
	var loaded := ResourceLoader.load(BAKED_TRANSITION_LIBRARY_PATH)
	if loaded is Resource and loaded.has_method("get_pose") and loaded.has_method("get_transition"):
		_shared_transition_library = loaded
	else:
		push_warning("Chibi shared expression resource is missing its pose or transition lookup API.")
	return _shared_transition_library


func _get_shared_transition_bundle(source_index: int, target_index: int) -> Dictionary:
	if not _shared_bake_compatible:
		return {}
	var source_id: StringName = BAKED_POSE_IDS.get(source_index, &"")
	var target_id: StringName = BAKED_POSE_IDS.get(target_index, &"")
	if source_id == &"" or target_id == &"":
		return {}
	var library := _get_shared_transition_library()
	if library == null:
		return {}
	var presentation: StringName = &"mouth_only" if _mouth_only_mode else &"full_face"
	var bundle: Variant = library.call("get_transition", presentation, source_id, target_id)
	return bundle if bundle is Dictionary else {}


func _build_prepared_transition(source_index: int, target_index: int) -> Dictionary:
	return _build_prepared_transition_bundle(source_index, target_index, false)


func _build_prepared_mouth_transition(source_index: int, target_index: int) -> Dictionary:
	return _build_prepared_transition_bundle(source_index, target_index, true)


func _build_prepared_transition_bundle(
	source_index: int,
	target_index: int,
	mouth_only: bool
) -> Dictionary:
	var source_assets: Dictionary = _prepared_pose_assets.get(source_index, {})
	var target_assets: Dictionary = _prepared_pose_assets.get(target_index, {})
	var neutral_assets: Dictionary = _prepared_pose_assets.get(0, {})
	return MeshBuilder.build_transition_bundle(
		source_assets, target_assets, neutral_assets, target_index, _overlay_material, mouth_only
	)


func _get_pose_assets(index: int) -> Dictionary:
	if _prepared_pose_assets.has(index):
		return _prepared_pose_assets[index]
	if _pose_assets_cache.has(index):
		return _pose_assets_cache[index]
	var baked_assets := _get_shared_pose_assets(index)
	if not baked_assets.is_empty():
		if _pose_assets_cache.size() >= MAX_CACHED_POSES:
			_pose_assets_cache.erase(_pose_assets_cache.keys()[0])
		_pose_assets_cache[index] = baked_assets
		return baked_assets
	var pose_name: String = POSE_NAMES[index]
	var mood_pose := index >= 15
	var assets := MeshBuilder.build_pose_assets(
		_original_mesh, _get_geometry_library(mood_pose), _overlay_material,
		pose_name, mood_pose, _mouth_only_mode
	)
	if _pose_assets_cache.size() >= MAX_CACHED_POSES:
		_pose_assets_cache.erase(_pose_assets_cache.keys()[0])
	_pose_assets_cache[index] = assets
	return assets


func _get_shared_pose_assets(index: int) -> Dictionary:
	if not _shared_bake_compatible:
		return {}
	var pose_id: StringName = BAKED_POSE_IDS.get(index, &"")
	if pose_id == &"":
		return {}
	var library := _get_shared_transition_library()
	if library == null:
		return {}
	var presentation: StringName = &"mouth_only" if _mouth_only_mode else &"full_face"
	var assets: Variant = library.call("get_pose", presentation, pose_id)
	return assets if assets is Dictionary else {}


func _get_effective_surface_arrays_for_instance(mesh_instance: MeshInstance3D) -> Array[Array]:
	var result: Array[Array] = []
	if mesh_instance == null or not is_instance_valid(mesh_instance):
		return result
	var mesh := mesh_instance.mesh as ArrayMesh
	if mesh == null:
		return result
	var shape_index := MeshBuilder.find_mesh_blend_shape(mesh, MeshBuilder.TRANSITION_BLEND_SHAPE)
	var weight := mesh_instance.get_blend_shape_value(shape_index) if shape_index >= 0 else 0.0
	for surface_index in range(mesh.get_surface_count()):
		result.append(MeshBuilder.effective_surface_arrays(mesh, surface_index, weight))
	return result


func _build_transition_face_mesh(
	source_mesh: ArrayMesh,
	target_mesh: ArrayMesh,
	source_instance: MeshInstance3D
) -> ArrayMesh:
	if source_instance == null or source_instance.mesh != source_mesh:
		return null
	return MeshBuilder.build_transition_face_mesh(
		source_mesh, target_mesh, _get_effective_surface_arrays_for_instance(source_instance)
	)


func _build_transition_overlay_mesh(source_instance: MeshInstance3D, target_mesh: ArrayMesh) -> ArrayMesh:
	if source_instance == null:
		return null
	var source_mesh := source_instance.mesh as ArrayMesh
	return MeshBuilder.build_transition_overlay_mesh(
		source_mesh, target_mesh, _get_effective_surface_arrays_for_instance(source_instance), _overlay_material
	)


func _overlay_topology_matches(source_mesh: ArrayMesh, target_mesh: ArrayMesh) -> bool:
	return MeshBuilder.overlay_topology_matches(source_mesh, target_mesh)


func _should_close_mouth_in_two_phases(
	source_instance: MeshInstance3D,
	neutral_mesh: ArrayMesh,
	target_index: int
) -> bool:
	if source_instance == null:
		return false
	return MeshBuilder.should_close_mouth_in_two_phases(
		_get_effective_surface_arrays_for_instance(source_instance), neutral_mesh, target_index
	)


func _build_mouth_close_transition(source_instance: MeshInstance3D, neutral_mesh: ArrayMesh) -> ArrayMesh:
	if source_instance == null:
		return null
	var source_mesh := source_instance.mesh as ArrayMesh
	return MeshBuilder.build_mouth_close_transition(
		source_mesh,
		_get_effective_surface_arrays_for_instance(source_instance),
		neutral_mesh,
		_overlay_material
	)


func _build_mouth_open_transition(target_mesh: ArrayMesh, neutral_mesh: ArrayMesh) -> ArrayMesh:
	return MeshBuilder.build_mouth_open_transition(target_mesh, neutral_mesh, _overlay_material)


func _set_transition_weights(weight: float) -> void:
	if _face != null and _blend_face_shape_index >= 0:
		_face.set_blend_shape_value(
			_blend_face_shape_index,
			lerpf(_blend_face_start_weight, _blend_face_target_weight, weight)
		)
	if not _blend_mouth_two_phase and _mouth_overlay != null and _blend_mouth_shape_index >= 0:
		_mouth_overlay.set_blend_shape_value(
			_blend_mouth_shape_index,
			lerpf(_blend_mouth_start_weight, _blend_mouth_target_weight, weight)
		)
	if _brow_overlay != null and _blend_brow_shape_index >= 0:
		_brow_overlay.set_blend_shape_value(
			_blend_brow_shape_index,
			lerpf(_blend_brow_start_weight, _blend_brow_target_weight, weight)
		)


func _update_mouth_transition_weight() -> void:
	if _mouth_overlay == null or not _blend_active:
		return
	var weight := _blend_eased_weight()
	if not _blend_mouth_two_phase:
		if _blend_mouth_shape_index >= 0:
			_mouth_overlay.set_blend_shape_value(
				_blend_mouth_shape_index,
				lerpf(_blend_mouth_start_weight, _blend_mouth_target_weight, weight)
			)
		return
	var linear_weight := _current_mouth_path_position()
	if linear_weight <= 0.5:
		if _mouth_overlay.mesh != _blend_mouth_close_mesh:
			_mouth_overlay.mesh = _blend_mouth_close_mesh
			_blend_mouth_shape_index = MeshBuilder.find_mesh_blend_shape(_blend_mouth_close_mesh, MeshBuilder.TRANSITION_BLEND_SHAPE)
			if _blend_mouth_shape_index >= 0:
				_mouth_overlay.set_blend_shape_value(_blend_mouth_shape_index, 0.0)
		var phase_weight := linear_weight * 2.0
		phase_weight = phase_weight * phase_weight * (3.0 - 2.0 * phase_weight)
		if _blend_mouth_shape_index >= 0:
			_mouth_overlay.set_blend_shape_value(_blend_mouth_shape_index, phase_weight)
	else:
		if _mouth_overlay.mesh != _blend_mouth_open_mesh:
			_mouth_overlay.mesh = _blend_mouth_open_mesh
			_blend_mouth_shape_index = _blend_mouth_open_shape_index
			if _blend_mouth_shape_index >= 0:
				_mouth_overlay.set_blend_shape_value(_blend_mouth_shape_index, 0.0)
		var phase_weight := (linear_weight - 0.5) * 2.0
		phase_weight = phase_weight * phase_weight * (3.0 - 2.0 * phase_weight)
		if _blend_mouth_shape_index >= 0:
			_mouth_overlay.set_blend_shape_value(_blend_mouth_shape_index, phase_weight)


func _finish_blend() -> void:
	var target_index := _blend_target_index
	var target_face := _blend_target_face_mesh
	var target_mouth := _blend_target_mouth_mesh
	var target_brow := _blend_target_brow_mesh
	var target_closed_weight := _blend_target_eye_closed
	if _mouth_only_mode:
		_clear_blend_state()
		_pose_mesh = null
		_pose_index = target_index
		if target_index < 0:
			_face.visible = _native_mouth_visible
			_mouth_overlay.hide()
			_mouth_overlay.mesh = null
		else:
			_mouth_overlay.mesh = target_mouth
			_mouth_overlay.show()
			_face.visible = false
		_update_mouth_overlay_for_bite()
		return
	var original_shape_values := _capture_original_shape_values()
	_clear_blend_state()
	if target_index < 0:
		clear_pose()
		return
	_face.mesh = target_face
	_pose_mesh = target_face
	_pose_index = target_index
	_mouth_overlay.mesh = target_mouth
	_brow_overlay.mesh = target_brow
	_mouth_overlay.show()
	_brow_overlay.show()
	_face.set_surface_override_material(_mouth_surface_index, _transparent_face_material)
	_apply_original_shape_values(original_shape_values)
	_set_eye_closed_weight(target_closed_weight)
	_bite_overlays_hidden = false
	_update_mouth_overlay_for_bite()


func _clear_blend_state() -> void:
	_blend_active = false
	_blend_target_index = -1
	_blend_source_index = -1
	_blend_source_is_stable = false
	_blend_transition_target_index = -1
	_blend_elapsed = 0.0
	_blend_duration = 0.0
	_blend_shape_elapsed = 0.0
	_blend_shape_duration = 0.0
	_blend_start_eye_closed = 0.0
	_blend_target_eye_closed = 0.0
	_blend_start_shape_values.clear()
	_blend_target_shape_values.clear()
	_blend_target_uses_shape_fallback = false
	_blend_target_face_mesh = null
	_blend_target_mouth_mesh = null
	_blend_target_brow_mesh = null
	_blend_source_face_mesh = null
	_blend_source_mouth_mesh = null
	_blend_source_brow_mesh = null
	_blend_transition_target_face_mesh = null
	_blend_transition_target_mouth_mesh = null
	_blend_transition_target_brow_mesh = null
	_blend_mouth_close_mesh = null
	_blend_mouth_open_mesh = null
	_blend_mouth_two_phase = false
	_blend_mouth_path_start = 0.0
	_blend_mouth_path_end = 1.0
	_blend_reversing_to_base = false
	_blend_face_shape_index = -1
	_blend_mouth_shape_index = -1
	_blend_mouth_open_shape_index = -1
	_blend_brow_shape_index = -1
	_blend_face_start_weight = 0.0
	_blend_face_target_weight = 1.0
	_blend_mouth_start_weight = 0.0
	_blend_mouth_target_weight = 1.0
	_blend_brow_start_weight = 0.0
	_blend_brow_target_weight = 1.0


func _blend_eased_weight() -> float:
	if _blend_duration <= 0.0:
		return 1.0
	var weight := clampf(_blend_elapsed / _blend_duration, 0.0, 1.0)
	return weight * weight * (3.0 - 2.0 * weight)


func _blend_shape_eased_weight() -> float:
	if _blend_shape_duration <= 0.0:
		return 1.0
	var weight := clampf(_blend_shape_elapsed / _blend_shape_duration, 0.0, 1.0)
	return weight * weight * (3.0 - 2.0 * weight)


func _capture_original_shape_values() -> Dictionary:
	var values: Dictionary = {}
	if _face == null or not is_instance_valid(_face) or _original_mesh == null:
		return values
	for blend_shape_index in range(_original_mesh.get_blend_shape_count()):
		var shape_name := _original_mesh.get_blend_shape_name(blend_shape_index)
		if blend_shape_index < _face.get_blend_shape_count():
			values[shape_name] = _face.get_blend_shape_value(blend_shape_index)
	return values


func _apply_original_shape_values(values: Dictionary) -> void:
	if _face == null or not is_instance_valid(_face):
		return
	for shape_name in values:
		var shape_index := _face.find_blend_shape_by_name(shape_name)
		if shape_index >= 0:
			_face.set_blend_shape_value(shape_index, float(values[shape_name]))


func _current_shape_value(shape_name: StringName) -> float:
	var fallback := float(_last_shape_fallbacks.get(shape_name, _juice_shape_fallback(shape_name)))
	if _blend_active:
		var start_value := float(_blend_start_shape_values.get(shape_name, fallback))
		var target_value := _blend_target_shape_value(shape_name, fallback)
		return lerpf(start_value, target_value, _blend_shape_eased_weight())
	if _pose_index < 0:
		return fallback
	return _get_pose_shape_value(_pose_index, shape_name)


func _blend_target_shape_value(shape_name: StringName, fallback: float) -> float:
	if _blend_target_uses_shape_fallback:
		return fallback
	return float(_blend_target_shape_values.get(shape_name, fallback))


func _shape_values_for_pose(index: int) -> Dictionary:
	var values: Dictionary = {}
	if index < 0:
		return values
	for shape_name in SHAPE_BLEND_NAMES:
		values[shape_name] = _get_pose_shape_value(index, shape_name)
	return values


func _juice_shape_fallback(shape_name: StringName) -> float:
	if _juice == null or not is_instance_valid(_juice):
		return 0.0
	match shape_name:
		&"Expr_Happy": return _juice.morph_happy
		&"Expr_Focused": return _juice.morph_focused
		&"Expr_Effort": return _juice.morph_effort
		&"Expr_Surprised": return _juice.morph_surprised
	return 0.0


func _get_pose_shape_value(index: int, shape_name: StringName) -> float:
	var pose_name: String = POSE_NAMES[index]
	var overrides: Dictionary = POSE_BLEND_SHAPES.get(pose_name, {})
	return float(overrides.get(String(shape_name), 0.0))


func _set_eye_closed_weight(weight: float) -> void:
	_eye_closed_weight = clampf(weight, 0.0, 1.0)
	if _face == null or not is_instance_valid(_face):
		return
	for surface_index in _eye_surface_indices:
		if _eye_closed_weight <= 0.001:
			_face.set_surface_override_material(surface_index, _original_surface_overrides[surface_index])
		elif _eye_closed_weight >= 0.999:
			_face.set_surface_override_material(surface_index, _transparent_face_material)
		elif _eye_fade_materials.has(surface_index):
			var fade: Dictionary = _eye_fade_materials[surface_index]
			var material := fade.material as StandardMaterial3D
			var color := material.albedo_color
			color.a = float(fade.base_alpha) * (1.0 - _eye_closed_weight)
			material.albedo_color = color
			_face.set_surface_override_material(surface_index, material)
		else:
			_face.set_surface_override_material(
				surface_index,
				_transparent_face_material if _eye_closed_weight >= 0.5 else _original_surface_overrides[surface_index]
			)


func _create_face_overlays() -> void:
	var head_bone := _skeleton.find_bone("head")
	if head_bone < 0:
		push_error("ChibiExpressionFace could not locate the head bone.")
		return
	_face_attachment = BoneAttachment3D.new()
	_face_attachment.name = "ExpressionFaceAttachment"
	_face_attachment.bone_name = &"head"
	_skeleton.add_child(_face_attachment)
	var overlay_transform := _skeleton.get_bone_global_rest(head_bone).affine_inverse()
	if _mouth_only_mode:
		var neutral_mouth := _build_overlay_mesh(POSE_NAMES[0], false)
		if neutral_mouth != null:
			var overlay_bounds := neutral_mouth.get_aabb()
			var native_bounds := _face.get_aabb()
			_mouth_overlay_model_offset = Vector3(
				native_bounds.get_center().x - overlay_bounds.get_center().x,
				native_bounds.get_center().y - overlay_bounds.get_center().y,
				0.008
			)
			overlay_transform = overlay_transform * Transform3D(Basis.IDENTITY, _mouth_overlay_model_offset)
	_mouth_overlay = MeshInstance3D.new()
	_mouth_overlay.name = "ExpressionMouth"
	_mouth_overlay.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mouth_overlay.transform = overlay_transform
	_face_attachment.add_child(_mouth_overlay)
	if _mouth_only_mode:
		return
	_brow_overlay = MeshInstance3D.new()
	_brow_overlay.name = "ExpressionBrows"
	_brow_overlay.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_brow_overlay.transform = overlay_transform
	_face_attachment.add_child(_brow_overlay)


func _update_mouth_overlay_for_bite() -> void:
	if _mouth_only_mode:
		if _mouth_overlay == null or _face == null:
			return
		var bite_weight := 0.0
		if _juice != null and is_instance_valid(_juice) and _juice.dive_gear != null:
			bite_weight = _juice.dive_gear.mouthpiece_weight
		var has_pose := _pose_index >= 0 or _blend_active
		var bite_covers_mouth := bite_weight >= BITE_OVERLAY_HIDE_THRESHOLD
		_face.visible = _native_mouth_visible and (not has_pose or bite_covers_mouth)
		_mouth_overlay.visible = has_pose and not bite_covers_mouth and _mouth_overlay.mesh != null
		_bite_overlays_hidden = has_pose and bite_covers_mouth
		return
	if _mouth_overlay == null or _face == null or _pose_mesh == null:
		return
	var bite_weight := 0.0
	if _juice != null and is_instance_valid(_juice) and _juice.dive_gear != null:
		bite_weight = _juice.dive_gear.mouthpiece_weight
	var hide_mouth := bite_weight >= BITE_OVERLAY_HIDE_THRESHOLD
	if hide_mouth == _bite_overlays_hidden:
		return
	_bite_overlays_hidden = hide_mouth
	if hide_mouth:
		_mouth_overlay.hide()
		_face.set_surface_override_material(
			_mouth_surface_index,
			_original_surface_overrides[_mouth_surface_index]
		)
	else:
		_face.set_surface_override_material(_mouth_surface_index, _transparent_face_material)
		_mouth_overlay.show()


func _eyes_are_closed(pose_name: String) -> bool:
	return pose_name == "e05" or pose_name == "crying"


func _build_overlay_mesh(shape_name: String, mood_pose: bool) -> ArrayMesh:
	return MeshBuilder.build_overlay_mesh(
		_get_geometry_library(mood_pose), shape_name, _overlay_material
	)


func _get_geometry_library(mood_pose: bool) -> Dictionary:
	if mood_pose:
		if _moods_geometry.is_empty():
			_moods_geometry = _load_geometry(MOODS_GEOMETRY_PATH)
		return _moods_geometry
	if _ensemble_geometry.is_empty():
		_ensemble_geometry = _load_geometry(ENSEMBLE_GEOMETRY_PATH)
	return _ensemble_geometry


func _load_geometry(path: String) -> Dictionary:
	return MeshBuilder.load_geometry(path)


func _get_surface_material(mesh_instance: MeshInstance3D, surface_index: int) -> Material:
	# Read the immutable mesh material first. Surface overrides change during pose
	# swaps (closed eyes use a transparent override) and must not affect classification.
	var material: Material
	if mesh_instance.mesh != null:
		material = mesh_instance.mesh.surface_get_material(surface_index)
	if material == null:
		material = mesh_instance.get_surface_override_material(surface_index)
	return material


func _find_face_mesh(node: Node) -> MeshInstance3D:
	if node is MeshInstance3D:
		var mesh_instance := node as MeshInstance3D
		if mesh_instance.mesh is ArrayMesh:
			var has_eyes := false
			var has_mouth := false
			for surface_index in range(mesh_instance.mesh.get_surface_count()):
				var material := _get_surface_material(mesh_instance, surface_index)
				if material == null:
					continue
				has_eyes = has_eyes or material.resource_name in MeshBuilder.EYE_SURFACES
				has_mouth = has_mouth or material.resource_name.contains("M_Chibi_Mouth")
			if has_eyes and has_mouth:
				return mesh_instance
	for child in node.get_children():
		var result := _find_face_mesh(child)
		if result != null:
			return result
	return null


func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for child in node.get_children():
		var result := _find_skeleton(child)
		if result != null:
			return result
	return null


func _find_juice(node: Node) -> ChibiJuice:
	if node is ChibiJuice:
		return node as ChibiJuice
	for child in node.get_children():
		var result := _find_juice(child)
		if result != null:
			return result
	return null


func _find_rig_binder(node: Node) -> ChibiRigBinder:
	if node is ChibiRigBinder:
		return node as ChibiRigBinder
	for child in node.get_children():
		var result := _find_rig_binder(child)
		if result != null:
			return result
	return null
