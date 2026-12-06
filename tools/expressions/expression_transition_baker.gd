@tool
class_name ChibiExpressionTransitionBaker
extends RefCounted

## Bakes the production face builders into a preloadable shared Godot Resource.
## Run with tools/expressions/bake_face_transitions_cli.gd or the EditorScript wrapper.

const OUTPUT_PATH := "res://features/runner/expressions/face/baked_transitions.res"
const LIBRARY_SCRIPT_PATH := "res://features/runner/expressions/face/expression_transition_library.gd"
const FACE_SCRIPT_PATH := "res://features/runner/expressions/scripts/expression_face.gd"
const MODEL_SCENE_PATH := "res://assets/characters/chibi_runner.glb"
const RIG_BINDER_SCRIPT_PATH := "res://features/runner/animation/chibi_rig_binder.gd"
const CPU_SURFACE_DATA_META := &"_chibi_expression_cpu_surface_data"

const POSE_INDICES := {
	"neutral": 0,
	"gentle_neutral": 1,
	"bright_smile": 3,
	"delighted": 4,
}
const POSE_SOURCE_NAMES := {
	"neutral": "e01",
	"gentle_neutral": "e02",
	"bright_smile": "e04",
	"delighted": "e05",
}
const POSE_ORDER: Array[String] = ["neutral", "gentle_neutral", "bright_smile", "delighted"]

## Stable endpoints are shared across both presentations. Bake the measured
## neutral/Bright Smile entry and clear path, the existing neutral-to-Gentle
## startup blend, and the Rooftop idle giggle's prepared enter/return pair.
const PAIRS: Array[Array] = [
	["neutral", "bright_smile"],
	["bright_smile", "neutral"],
	["neutral", "gentle_neutral"],
	["gentle_neutral", "neutral"],
	["gentle_neutral", "delighted"],
	["delighted", "gentle_neutral"],
]

const PRESENTATIONS: Array[Dictionary] = [
	{"id": "full_face", "preset": "chibi", "mouth_only": false},
	{"id": "mouth_only", "preset": "jade", "mouth_only": true},
]

const SOURCE_PATHS: Array[String] = [
	"res://assets/characters/chibi_runner.glb",
	"res://assets/characters/chibi_runner.glb.import",
	"res://assets/characters/wardrobe/chibi.glb",
	"res://assets/characters/wardrobe/chibi.glb.import",
	"res://assets/characters/wardrobe/jade.glb",
	"res://assets/characters/wardrobe/jade.glb.import",
	"res://features/runner/expressions/face/ensemble_geometry.json",
	"res://features/runner/expressions/face/moods_geometry.json",
	"res://features/runner/expressions/face/expression_transition_library.gd",
	"res://features/runner/expressions/scripts/expression_face.gd",
	"res://features/runner/animation/chibi_rig_binder.gd",
	"res://features/runner/appearance/runner_appearance.gd",
	"res://config/wardrobe.json",
	"res://tools/expressions/expression_transition_baker.gd",
]


func bake(scene_root: Node, output_path: String = OUTPUT_PATH) -> Error:
	if scene_root == null:
		push_error("Expression transition baking needs a live scene-tree root.")
		return ERR_INVALID_PARAMETER
	if not output_path.begins_with("res://"):
		push_error("Expression transition output must be a project resource path.")
		return ERR_INVALID_PARAMETER

	var library_script := load(LIBRARY_SCRIPT_PATH) as Script
	if library_script == null:
		push_error("Could not load the expression transition library script.")
		return ERR_CANT_OPEN
	var library: Resource = library_script.new()
	library.set("format_version", 1)
	library.set("source_fingerprints", _source_fingerprints())
	var all_poses: Dictionary = {}
	var all_transitions: Dictionary = {}

	for presentation: Dictionary in PRESENTATIONS:
		var baked := _bake_presentation(scene_root, presentation)
		if baked.is_empty():
			return FAILED
		all_poses[String(presentation["id"])] = baked["poses"]
		all_transitions[String(presentation["id"])] = baked["transitions"]

	library.set("poses_by_presentation", all_poses)
	library.set("transitions_by_presentation", all_transitions)
	var seen_meshes: Dictionary = {}
	var payload_before_strip := _mesh_payload_metrics(all_poses, all_transitions)
	_strip_cpu_metadata(all_poses, seen_meshes)
	_strip_cpu_metadata(all_transitions, seen_meshes)
	var save_error := ResourceSaver.save(library, output_path, ResourceSaver.FLAG_COMPRESS)
	if save_error != OK:
		push_error("Could not save baked expression transitions: %s" % error_string(save_error))
		return save_error

	var load_started_usec := Time.get_ticks_usec()
	var reloaded := ResourceLoader.load(
		output_path,
		"",
		ResourceLoader.CACHE_MODE_REPLACE
	) as Resource
	var cold_load_ms := float(Time.get_ticks_usec() - load_started_usec) / 1000.0
	if reloaded == null or int(reloaded.get("format_version")) != 1:
		push_error("The baked expression transition Resource did not reload.")
		return ERR_FILE_CORRUPT
	if not _validate_saved_library(reloaded):
		return ERR_FILE_CORRUPT
	var file_size := FileAccess.get_file_as_bytes(output_path).size()
	print(
		"Baked %d endpoint poses and %d transitions to %s (%d bytes; %.1f ms resource reload)" % [
			POSE_ORDER.size() * PRESENTATIONS.size(), PAIRS.size() * PRESENTATIONS.size(), output_path,
			file_size, cold_load_ms
		]
	)
	print(
		"Unique meshes: %d; packed surface payload estimate: %.2f MB; stripped CPU metadata estimate: %.2f MB" % [
			seen_meshes.size(), float(payload_before_strip["surface_bytes"]) / 1048576.0,
			float(payload_before_strip["metadata_bytes"]) / 1048576.0
		]
	)
	var dependencies := ResourceLoader.get_dependencies(output_path)
	print("External Resource dependencies (%d): %s" % [dependencies.size(), ", ".join(dependencies)])
	return OK


func _bake_presentation(scene_root: Node, presentation: Dictionary) -> Dictionary:
	var model_scene := load(MODEL_SCENE_PATH) as PackedScene
	var binder_script := load(RIG_BINDER_SCRIPT_PATH) as Script
	if model_scene == null or binder_script == null:
		push_error("Could not load the production runner model and rig binder for face baking.")
		return {}
	var runner := Node3D.new()
	var visual_pivot := Node3D.new()
	visual_pivot.name = "VisualPivot"
	runner.add_child(visual_pivot)
	var model := model_scene.instantiate() as Node3D
	model.name = "ChibiModel"
	visual_pivot.add_child(model)
	var rig_binder: Node = binder_script.new()
	rig_binder.set("visual_pivot", visual_pivot)
	rig_binder.set("appearance_preset", String(presentation["preset"]))
	rig_binder.name = "ChibiRigBinder"
	runner.add_child(rig_binder)
	runner.name = "_ExpressionTransitionBake_%s" % String(presentation["id"])
	scene_root.add_child(runner)

	var face_script := load(FACE_SCRIPT_PATH) as Script
	if face_script == null:
		push_error("Could not load the production expression face builder.")
		_cleanup_runner(scene_root, runner)
		return {}
	var face := face_script.new() as Node
	face.name = "_ExpressionTransitionBakeFace"
	runner.add_child(face)
	face.call("setup", runner)
	if not bool(face.get("_setup_complete")):
		push_error("The production face builder could not bind presentation '%s'." % String(presentation["id"]))
		_cleanup_runner(scene_root, runner)
		return {}
	if bool(face.get("_mouth_only_mode")) != bool(presentation["mouth_only"]):
		push_error(
			"Presentation '%s' resolved to an unexpected face layout." % String(presentation["id"])
		)
		_cleanup_runner(scene_root, runner)
		return {}

	# Build fresh endpoint meshes directly from the production geometry builders.
	# This bypasses any shared baked data already loaded by runtime integration, so
	# regenerating from CLI cannot accidentally package the previous output.
	var prepared_assets: Dictionary = {}
	var pose_bundles: Dictionary = {}
	for pose_id: String in POSE_ORDER:
		var pose_index: int = POSE_INDICES[pose_id]
		var pose_assets := _build_pose_assets(face, pose_id, bool(presentation["mouth_only"]))
		if pose_assets.is_empty() or pose_assets.get("mouth") == null:
			push_error("Could not build endpoint pose '%s' for '%s'." % [pose_id, String(presentation["id"])])
			_cleanup_runner(scene_root, runner)
			return {}
		prepared_assets[pose_index] = pose_assets
		pose_bundles[pose_id] = pose_assets.duplicate()
	face.set("_prepared_pose_assets", prepared_assets)

	var result: Dictionary = {}
	for pair_names: Array in PAIRS:
		var source_name := StringName(pair_names[0])
		var target_name := StringName(pair_names[1])
		var source_index: int = POSE_INDICES[String(source_name)]
		var target_index: int = POSE_INDICES[String(target_name)]
		var bundle: Dictionary
		if bool(presentation["mouth_only"]):
			bundle = face.call("_build_prepared_mouth_transition", source_index, target_index)
		else:
			bundle = face.call("_build_prepared_transition", source_index, target_index)
		if bundle.is_empty():
			push_error(
				"Could not build %s→%s for presentation '%s'." % [
					String(source_name), String(target_name), String(presentation["id"])
				]
			)
			_cleanup_runner(scene_root, runner)
			return {}
		bundle = bundle.duplicate()
		# Normalize the serialized dictionary shape across both mesh layouts. In the
		# mouth-only layout these are null because that rig keeps the native face visible.
		for key: String in ["face", "brow", "mouth", "mouth_open"]:
			if not bundle.has(key):
				bundle[key] = null
		if not bundle.has("mouth_two_phase"):
			bundle["mouth_two_phase"] = false
		if bundle["mouth"] == null or (bool(presentation["mouth_only"]) and bundle["face"] != null):
			push_error("The baked bundle has invalid mesh entries for '%s'." % String(presentation["id"]))
			_cleanup_runner(scene_root, runner)
			return {}
		result["%s>%s" % [String(source_name), String(target_name)]] = bundle

	_cleanup_runner(scene_root, runner)
	return {"poses": pose_bundles, "transitions": result}


func _build_pose_assets(face: Node, pose_id: String, mouth_only: bool) -> Dictionary:
	var source_name: String = POSE_SOURCE_NAMES[pose_id]
	var assets := {"face": null, "mouth": null, "brow": null}
	if mouth_only:
		assets["mouth"] = face.call("_build_overlay_mesh", source_name, false)
		return assets
	assets["face"] = face.call("_build_pose_mesh", source_name, false)
	assets["mouth"] = face.call("_build_overlay_mesh", source_name, false)
	assets["brow"] = face.call("_build_overlay_mesh", "brow-" + source_name, false)
	return assets


func _cleanup_runner(scene_root: Node, runner: Node) -> void:
	if is_instance_valid(runner):
		if runner.get_parent() == scene_root:
			scene_root.remove_child(runner)
		runner.free()


func _source_fingerprints() -> Dictionary:
	var hashes: Dictionary = {}
	hashes["godot_version"] = str(Engine.get_version_info().get("string", "unknown"))
	for path: String in SOURCE_PATHS:
		var absolute := ProjectSettings.globalize_path(path)
		if FileAccess.file_exists(path):
			hashes[path] = FileAccess.get_sha256(absolute)
		else:
			hashes[path] = "missing"
	return hashes


func _strip_cpu_metadata(value: Variant, seen_meshes: Dictionary) -> void:
	if value is ArrayMesh:
		var mesh := value as ArrayMesh
		var mesh_id := mesh.get_instance_id()
		if seen_meshes.has(mesh_id):
			return
		seen_meshes[mesh_id] = true
		if mesh.has_meta(CPU_SURFACE_DATA_META):
			mesh.remove_meta(CPU_SURFACE_DATA_META)
		return
	if value is Dictionary:
		for key: Variant in value:
			_strip_cpu_metadata(value[key], seen_meshes)
	elif value is Array:
		for item: Variant in value:
			_strip_cpu_metadata(item, seen_meshes)


func _mesh_payload_metrics(poses: Dictionary, transitions: Dictionary) -> Dictionary:
	var unique_meshes: Dictionary = {}
	_collect_meshes(poses, unique_meshes)
	_collect_meshes(transitions, unique_meshes)
	var surface_bytes := 0
	var metadata_bytes := 0
	for mesh_value: Variant in unique_meshes.values():
		var mesh := mesh_value as ArrayMesh
		for surface_index: int in range(mesh.get_surface_count()):
			surface_bytes += _packed_payload_bytes(mesh.surface_get_arrays(surface_index))
			for shape_arrays: Array in mesh.surface_get_blend_shape_arrays(surface_index):
				surface_bytes += _packed_payload_bytes(shape_arrays)
		if mesh.has_meta(CPU_SURFACE_DATA_META):
			metadata_bytes += _packed_payload_bytes(mesh.get_meta(CPU_SURFACE_DATA_META))
	return {"surface_bytes": surface_bytes, "metadata_bytes": metadata_bytes}


func _collect_meshes(value: Variant, meshes: Dictionary) -> void:
	if value is ArrayMesh:
		var mesh := value as ArrayMesh
		meshes[mesh.get_instance_id()] = mesh
	elif value is Dictionary:
		for key: Variant in value:
			_collect_meshes(value[key], meshes)
	elif value is Array:
		for item: Variant in value:
			_collect_meshes(item, meshes)


func _packed_payload_bytes(value: Variant) -> int:
	if value is PackedByteArray:
		return (value as PackedByteArray).size()
	if value is PackedInt32Array or value is PackedFloat32Array:
		return value.size() * 4
	if value is PackedInt64Array or value is PackedFloat64Array:
		return value.size() * 8
	if value is PackedVector2Array:
		return (value as PackedVector2Array).size() * 8
	if value is PackedVector3Array:
		return (value as PackedVector3Array).size() * 12
	if value is PackedVector4Array or value is PackedColorArray:
		return value.size() * 16
	var byte_count := 0
	if value is Array:
		for item: Variant in value:
			byte_count += _packed_payload_bytes(item)
	elif value is Dictionary:
		for key: Variant in value:
			byte_count += _packed_payload_bytes(value[key])
	return byte_count


func _validate_saved_library(library: Resource) -> bool:
	var poses: Variant = library.get("poses_by_presentation")
	var transitions: Variant = library.get("transitions_by_presentation")
	if not poses is Dictionary or not transitions is Dictionary:
		push_error("Baked transition Resource has no pose or transition map.")
		return false
	for presentation: Dictionary in PRESENTATIONS:
		var presentation_id := String(presentation["id"])
		var presentation_poses: Variant = (poses as Dictionary).get(presentation_id, {})
		var bundles: Variant = (transitions as Dictionary).get(presentation_id, {})
		if not presentation_poses is Dictionary or (presentation_poses as Dictionary).size() != POSE_ORDER.size():
			push_error("Baked pose Resource is incomplete for '%s'." % presentation_id)
			return false
		if not bundles is Dictionary or (bundles as Dictionary).size() != PAIRS.size():
			push_error("Baked transition Resource is incomplete for '%s'." % presentation_id)
			return false
		for pose_id: String in POSE_ORDER:
			var pose: Variant = (presentation_poses as Dictionary).get(pose_id, {})
			if not pose is Dictionary or not pose.get("mouth") is ArrayMesh:
				push_error("Baked pose '%s' failed resource reload validation." % pose_id)
				return false
			if not bool(presentation["mouth_only"]) and (
				not pose.get("face") is ArrayMesh or not pose.get("brow") is ArrayMesh
			):
				push_error("Full-face pose '%s' is missing a mesh." % pose_id)
				return false
		for pair_names: Array in PAIRS:
			var key := "%s>%s" % [String(pair_names[0]), String(pair_names[1])]
			var bundle: Variant = (bundles as Dictionary).get(key, {})
			if not bundle is Dictionary or not bundle.get("mouth") is ArrayMesh:
				push_error("Baked transition '%s' failed resource reload validation." % key)
				return false
			if not bool(presentation["mouth_only"]) and (
				not bundle.get("face") is ArrayMesh or not bundle.get("brow") is ArrayMesh
			):
				push_error("Full-face transition '%s' is missing a mesh." % key)
				return false
		if not library.has_method("get_pose") or not library.has_method("get_transition"):
			push_error("Baked library Resource is missing its stable lookup API.")
			return false
		var lookup_pose: Variant = library.call("get_pose", StringName(presentation_id), &"bright_smile")
		var lookup_transition: Variant = library.call(
			"get_transition", StringName(presentation_id), &"neutral", &"bright_smile"
		)
		if not lookup_pose is Dictionary or not lookup_transition is Dictionary:
			push_error("Baked library lookup failed for '%s'." % presentation_id)
			return false
		if not (lookup_pose as Dictionary).get("mouth") is ArrayMesh \
			or not (lookup_transition as Dictionary).get("mouth") is ArrayMesh:
			push_error("Baked library lookups returned incomplete meshes for '%s'." % presentation_id)
			return false
	var loaded_meshes: Dictionary = {}
	_collect_meshes(poses, loaded_meshes)
	_collect_meshes(transitions, loaded_meshes)
	for mesh_value: Variant in loaded_meshes.values():
		var mesh := mesh_value as ArrayMesh
		if mesh.has_meta(CPU_SURFACE_DATA_META):
			push_error("A baked mesh unexpectedly retained the duplicate CPU cache metadata.")
			return false
		for surface_index: int in range(mesh.get_surface_count()):
			if mesh.surface_get_arrays(surface_index).is_empty():
				push_error("A baked mesh's serialized surface arrays are unavailable after reload.")
				return false
	return true
