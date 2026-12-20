extends SceneTree

var shaun_review := "--shaun-preview" in OS.get_cmdline_user_args() or "--shaun-fit" in OS.get_cmdline_user_args()
var review_dir := OS.get_environment("CHIBI_WARDROBE_REVIEW_DIR") if OS.has_environment("CHIBI_WARDROBE_REVIEW_DIR") else OS.get_temp_dir().path_join("chibi_wardrobe")
var mixed_glb := review_dir.path_join("Shaun fit.glb" if shaun_review else "Mixed fit.glb")
var capture_path := review_dir.path_join("Shaun hang.png" if shaun_review else "Mixed fit Hang side.png")
const SOURCE_MODEL_PATH := "res://assets/characters/chibi_runner.glb"
const REQUIRED_CLIPS := [
	"Anim_Chibi_Idle",
	"Anim_Chibi_Run",
	"Anim_Chibi_Sprint",
	"Anim_Chibi_SlothHang",
]

func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	if not FileAccess.file_exists(mixed_glb):
		_fail("Mixed fit GLB is not available: " + mixed_glb)
		return
	var model := _load_glb(mixed_glb)
	if model == null:
		_fail("Could not import Mixed fit GLB.")
		return

	var source_packed := load(SOURCE_MODEL_PATH) as PackedScene
	if source_packed == null:
		_fail("Could not load the production Chibi GLB.")
		return
	var source_model := source_packed.instantiate() as Node3D
	var source_skeleton := _find_type(source_model, "Skeleton3D") as Skeleton3D
	var source_anim := _find_type(source_model, "AnimationPlayer") as AnimationPlayer
	if source_skeleton == null or source_anim == null:
		_fail("Production GLB has no skeleton or AnimationPlayer.")
		return

	var source_bone_count := source_skeleton.get_bone_count()
	var source_clip_count := source_anim.get_animation_list().size()
	var source_pelvis_index := source_skeleton.find_bone("pelvis")
	var source_pelvis_magnitude := source_skeleton.get_bone_rest(source_pelvis_index).origin.length()
	var source_mesh_height := _subtree_bounds(source_model).size.y
	var mixed_skeleton := _find_type(model, "Skeleton3D") as Skeleton3D
	if mixed_skeleton == null:
		_fail("Mixed fit GLB has no Skeleton3D.")
		return
	if not _rigs_equivalent(source_skeleton, mixed_skeleton):
		source_model.free()
		_fail("Mixed fit Skeleton3D does not match production bone names and parents.")
		return

	var mixed_pelvis_index := mixed_skeleton.find_bone("pelvis")
	var mixed_pelvis_magnitude := mixed_skeleton.get_bone_rest(mixed_pelvis_index).origin.length()
	var mixed_mesh_height := _subtree_bounds(model).size.y
	var mixed_anim := _find_type(model, "AnimationPlayer") as AnimationPlayer
	if mixed_anim == null:
		mixed_anim = AnimationPlayer.new()
		mixed_anim.name = "AnimationPlayer"
		model.add_child(mixed_anim)
	# Production clip tracks share this model-relative root path.
	mixed_anim.root_node = source_anim.root_node
	var native_clip_names := mixed_anim.get_animation_list()
	var native_required: Array[String] = []
	for clip_name in REQUIRED_CLIPS:
		if mixed_anim.has_animation(clip_name):
			var report := _check_clip_targets(mixed_anim, mixed_skeleton, clip_name)
			if int(report["bone_tracks"]) > 0 and int(report["unresolved_bones"]) == 0:
				native_required.append(clip_name)
			else:
				print("Replacing invalid native clip ", clip_name, " from production: ", report)
				mixed_anim.remove_animation(clip_name)

	var fallback_added: Array[String] = []
	for clip_name in source_anim.get_animation_list():
		if mixed_anim.has_animation(clip_name):
			continue
		var add_error := _add_animation_to_player(mixed_anim, clip_name, source_anim.get_animation(clip_name))
		if add_error != OK:
			source_model.free()
			_fail("Could not attach production clip %s (error %d)." % [clip_name, add_error])
			return
		fallback_added.append(clip_name)
	source_model.free()

	print("Production rig bones: ", source_bone_count,
		" | Mixed fit rig bones: ", mixed_skeleton.get_bone_count(),
		" | equivalent bone names/parents: true")
	print("Mixed native animation clip count: ", native_clip_names.size(), " | production source clip count: ", source_clip_count,
		" | native required clips retained: ", native_required)
	print("Production animation clips attached for gameplay: ", fallback_added)
	print("AnimationPlayer root path: ", mixed_anim.root_node)
	print("Pelvis rest translation magnitude: production=%.6f m, mixed=%.6f m, ratio=%.3f" % [
		source_pelvis_magnitude, mixed_pelvis_magnitude,
		mixed_pelvis_magnitude / maxf(source_pelvis_magnitude, 0.000001)
	])
	print("Imported mesh bounds height: production=%.4f m, mixed=%.4f m" % [
		source_mesh_height, mixed_mesh_height
	])
	var pelvis_unit_ratio := mixed_pelvis_magnitude / maxf(source_pelvis_magnitude, 0.000001)
	if pelvis_unit_ratio < 0.5 or pelvis_unit_ratio > 2.0:
		_fail("Mixed GLB rig is not yet in production world units; pelvis rest-translation ratio %.3f." % pelvis_unit_ratio)
		return

	if absf(mixed_pelvis_magnitude - source_pelvis_magnitude) > 0.001 or absf(mixed_mesh_height / source_mesh_height - 1.0) > 0.1:
		_fail("Mixed outfit is outside the production scale.")
		return

	var mixed_meshes := model.find_children("*", "MeshInstance3D", true, false)
	var skinned_mesh_count := 0
	var bound_mesh_count := 0
	for candidate in mixed_meshes:
		var mesh_instance := candidate as MeshInstance3D
		if mesh_instance == null:
			continue
		if mesh_instance == mixed_meshes[0]:
			print("Binder's first mesh: ", mesh_instance.name,
				" | blend shapes: ", mesh_instance.mesh.get_blend_shape_count() if mesh_instance.mesh != null else 0)
			if mesh_instance.mesh != null:
				for surface_index in mesh_instance.mesh.get_surface_count():
					var material := mesh_instance.mesh.surface_get_material(surface_index)
					print("First-mesh surface ", surface_index, ": ",
						material.get_class() if material != null else "null",
						" | resource name: ", material.resource_name if material != null else "null")
		if mesh_instance.skin == null:
			continue
		skinned_mesh_count += 1
		var mesh_skeleton := mesh_instance.get_node_or_null(mesh_instance.skeleton) as Skeleton3D
		if mesh_skeleton == mixed_skeleton:
			bound_mesh_count += 1
	print("Meshes: ", mixed_meshes.size(), " | skinned: ", skinned_mesh_count,
		" | bound to canonical rig: ", bound_mesh_count)
	if mixed_meshes.is_empty() or bound_mesh_count != mixed_meshes.size():
		_fail("One or more outfit meshes are not attached to the fitted Skeleton3D.")
		return

	for clip_name in REQUIRED_CLIPS:
		var track_report := _check_clip_targets(mixed_anim, mixed_skeleton, clip_name)
		print("Fitted-bone track check ", clip_name, ": ", track_report)
		if int(track_report["bone_tracks"]) == 0 or int(track_report["unresolved_bones"]) > 0:
			_fail("Required clip bone tracks do not resolve against fitted bones: " + clip_name)
			return

	# These source-art fixtures target the production GLB rig. Adaptive uses
	# a different skeleton. Live character fitting is tracked under #224.
	print("Wardrobe asset check passed. Live Adaptive fitting is outside this check.")
	if DisplayServer.get_name() == "headless":
		model.free()
		quit()
		return
	var level := Node3D.new()
	root.add_child(level)
	current_scene = level
	level.add_child(model)
	var light := DirectionalLight3D.new()
	level.add_child(light)
	light.rotation_degrees = Vector3(-45, -60, 0)
	mixed_anim.play(&"Anim_Chibi_SlothHang")
	mixed_anim.advance(0.3)
	var bounds := _subtree_bounds(model)
	var review_target := model.to_global(bounds.get_center())
	var review_camera := Camera3D.new()
	review_camera.name = "TemporaryWardrobeSideCamera"
	level.add_child(review_camera)
	review_camera.fov = 40.0
	review_camera.global_position = review_target + Vector3(-1.65, 0.75, -0.95)
	review_camera.look_at(review_target, Vector3.UP)
	review_camera.make_current()
	for _frame in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	print("Capture dimensions: ", root.size, " | renderer: ", ProjectSettings.get_setting("rendering/renderer/rendering_method"))
	var image := root.get_texture().get_image()
	if image == null or image.is_empty():
		_fail("The side-view capture was empty.")
		return
	var folder_error := DirAccess.make_dir_recursive_absolute(capture_path.get_base_dir())
	if folder_error != OK:
		_fail("Could not create the wardrobe image directory.")
		return
	var save_error := image.save_png(capture_path)
	if save_error != OK:
		_fail("Could not save side-view capture (error %d)." % save_error)
		return
	print("Saved side-view capture: ", capture_path)
	print("Captured source rig with merged sloth hang clip.")
	quit()


func _subtree_bounds(root_node: Node3D) -> AABB:
	var combined := AABB()
	var found := false
	for candidate in root_node.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := candidate as MeshInstance3D
		if mesh_instance == null or mesh_instance.mesh == null:
			continue
		var local_mesh_transform := _relative_transform(root_node, mesh_instance)
		var mesh_aabb := mesh_instance.get_aabb()
		var bounds := local_mesh_transform * mesh_aabb
		if not found:
			combined = bounds
			found = true
		else:
			combined = combined.merge(bounds)
	return combined


func _relative_transform(root_node: Node3D, node: Node3D) -> Transform3D:
	var relative := Transform3D.IDENTITY
	var current := node
	while current != root_node:
		relative = current.transform * relative
		current = current.get_parent() as Node3D
		if current == null:
			return Transform3D.IDENTITY
	return relative


func _add_animation_to_player(anim_player: AnimationPlayer, animation_name: String, animation: Animation) -> int:
	var library_name := ""
	var local_name := animation_name
	if animation_name.contains("/"):
		library_name = animation_name.get_slice("/", 0)
		local_name = animation_name.get_slice("/", 1)
	if not anim_player.has_animation_library(library_name):
		var library_error := anim_player.add_animation_library(library_name, AnimationLibrary.new())
		if library_error != OK:
			return library_error
	var library := anim_player.get_animation_library(library_name)
	return library.add_animation(local_name, animation)

func _check_clip_targets(anim_player: AnimationPlayer, skeleton: Skeleton3D, clip_name: String) -> Dictionary:
	var result := {
		"tracks": 0,
		"resolved_nodes": 0,
		"bone_tracks": 0,
		"unresolved_bones": 0,
		"unresolved_other_nodes": 0,
	}
	if not anim_player.has_animation(clip_name):
		result["unresolved_bones"] = 1
		return result
	var animation := anim_player.get_animation(clip_name)
	var animation_root := anim_player.get_node_or_null(anim_player.root_node)
	if animation_root == null:
		result["unresolved_bones"] = animation.get_track_count()
		return result
	for track_index in animation.get_track_count():
		result["tracks"] = int(result["tracks"]) + 1
		var track_path := animation.track_get_path(track_index)
		var target_node := animation_root.get_node_or_null(NodePath(track_path.get_concatenated_names()))
		if target_node == null:
			result["unresolved_other_nodes"] = int(result["unresolved_other_nodes"]) + 1
			if track_path.get_concatenated_names().contains("Skeleton"):
				result["unresolved_bones"] = int(result["unresolved_bones"]) + 1
			continue
		result["resolved_nodes"] = int(result["resolved_nodes"]) + 1
		if target_node == skeleton:
			var subname_count := track_path.get_subname_count()
			if subname_count > 0 and skeleton.find_bone(str(track_path.get_subname(0))) >= 0:
				result["bone_tracks"] = int(result["bone_tracks"]) + 1
			elif animation.track_get_type(track_index) in [
				Animation.TYPE_POSITION_3D, Animation.TYPE_ROTATION_3D, Animation.TYPE_SCALE_3D
			]:
				result["unresolved_bones"] = int(result["unresolved_bones"]) + 1
	return result


func _rigs_equivalent(source: Skeleton3D, target: Skeleton3D) -> bool:
	if source.get_bone_count() != target.get_bone_count():
		return false
	for source_index in source.get_bone_count():
		var bone_name := source.get_bone_name(source_index)
		var target_index := target.find_bone(bone_name)
		if target_index < 0:
			return false
		var source_parent := source.get_bone_parent(source_index)
		var target_parent := target.get_bone_parent(target_index)
		var source_parent_name := source.get_bone_name(source_parent) if source_parent >= 0 else ""
		var target_parent_name := target.get_bone_name(target_parent) if target_parent >= 0 else ""
		if source_parent_name != target_parent_name:
			return false
	return true


func _find_type(root_node: Node, type_name: String) -> Node:
	if root_node.is_class(type_name):
		return root_node
	for child in root_node.get_children():
		var found := _find_type(child, type_name)
		if found != null:
			return found
	return null


func _load_glb(path: String) -> Node3D:
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	var error := document.append_from_file(path, state)
	if error != OK:
		push_error("GLTFDocument failed to load %s (error %d)." % [path, error])
		return null
	return document.generate_scene(state) as Node3D


func _fail(message: String) -> void:
	push_error("WARDROBE REVIEW FAIL: " + message)
	quit(1)
