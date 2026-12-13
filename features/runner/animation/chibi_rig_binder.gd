class_name ChibiRigBinder
extends Node

const GlideWindWispsScript := preload("res://features/runner/vfx/glide_wind_wisps.gd")
const ChibiScarfTailScript := preload("res://features/runner/gear/chibi_scarf_tail.gd")
const ChibiCarryPresenterScript := preload("res://features/runner/animation/chibi_carry_presenter.gd")
const ChibiCarryPoseModifierScript := preload("res://features/runner/animation/chibi_carry_pose_modifier.gd")
const Wardrobe := preload("res://features/runner/appearance/runner_appearance.gd")
const SCARF_TOSS_GUARD_DURATION := 0.68
const SCARF_TAIL_MIN_STOW_OPEN := 0.72
const SCARF_WIND_FORCE_SCALE := 0.28
const SCARF_WIND_FORCE_MAX := 2.6
const SCARF_WIND_RESPONSE := 8.0
const SCARF_SPRING_CHAINS := [
	["scarf_01", "scarf_05", 0.55, 0.35, 0.45],
	["scarf_b_01", "scarf_b_03", 0.60, 0.38, 0.40],
]
const AHOGE_SPRING_CHAIN := ["ahoge_01", "ahoge_01", 1.20, 0.32, 0.15]
const HAIR_SWAY_SHAPES: Array[StringName] = [
	&"HairSway_PosX",
	&"HairSway_NegX",
	&"HairSway_PosY",
	&"HairSway_NegY",
]
const EXPRESSION_SHAPES: Array[StringName] = [
	&"Blink_L",
	&"Blink_R",
	&"Expr_Happy",
	&"Expr_Focused",
	&"Expr_Effort",
	&"Expr_Surprised",
]
const HAIR_SWAY_RESPONSE := 5.5
const HAIR_MAX_SWAY_WEIGHT := 0.75

## Runtime initializer for ChibiRunner: binds the instanced chibi_runner.glb Skeleton3D,
## MeshInstance3D, AnimationPlayer -> AnimationTree, ChibiPoseModifier, and Godot 4.7's
## native SpringBoneSimulator3D for scarf, ahoge, hood, and cheek secondary motion.

@export var controller: ParkourController
@export var visual_pivot: Node3D
@export var anim_tree: AnimationTree
@export var anim_ctrl: ChibiAnimController
@export var juice: ChibiJuice
@export var appearance_preset := ""

## Set before adding a runner to the scene tree.
var appearance_styles: Dictionary = {}
var appearance_colors: Dictionary = {}
var appearance: Node3D
## Snapshot of the exact wardrobe inputs resolved for this in-level runner.
## Presentation such as the Rooftop map can reuse the same saved look without
## inferring it from the currently selected title-screen character.
var resolved_appearance_record: Dictionary = {}
var character_display_name := "Chibi"

var skeleton: Skeleton3D
var mesh_inst: MeshInstance3D
## Separate mouth mesh with the native Chibi expression morphs.
var expression_mesh: MeshInstance3D
## Hair with directional sway shapes. Kept separate from mesh_inst, which remains the scarf target.
var hair_mesh: MeshInstance3D
var anim_player: AnimationPlayer
var pose_mod: ChibiPoseModifier
var spring_sim: SpringBoneSimulator3D
var scarf_spring_sim: SpringBoneSimulator3D
var scarf_glider: ChibiScarfGlider
var _last_wind_reset_serial := -1
var _previous_scarf_glide_phase: StringName = &"stowed"
var _scarf_toss_guard_remaining := 0.0
var _scarf_stow_was_active := false
var _scarf_wind_force := Vector3.ZERO
var _hair_shape_indices: Dictionary = {}
var _hair_sway_current := Vector2.ZERO
var carry_presenter: ChibiCarryPresenter
var carry_pose_modifier: ChibiCarryPoseModifier


func _ready() -> void:
	set_process(true)
	if visual_pivot == null:
		return
	skeleton = _find_type(visual_pivot, "Skeleton3D") as Skeleton3D
	var model_root := visual_pivot.get_node_or_null("ChibiModel") as Node3D
	var selected := Wardrobe.selected_preset() if appearance_preset.is_empty() else appearance_preset
	var saved_character := Wardrobe.saved_character(selected)
	var base_preset: String = saved_character.get("base", selected)
	var resolved_styles: Dictionary = saved_character.get("styles", {}).duplicate(true)
	resolved_styles.merge(appearance_styles, true)
	var resolved_colors: Dictionary = saved_character.get("colors", {}).duplicate(true)
	resolved_colors.merge(appearance_colors, true)
	resolved_appearance_record = {
		"base": base_preset,
		"styles": resolved_styles.duplicate(true),
		"colors": resolved_colors.duplicate(true),
	}
	var presets: Dictionary = Wardrobe.load_catalog().get("presets", {})
	var base_definition: Dictionary = presets.get(base_preset, presets.get("chibi", {}))
	character_display_name = str(saved_character.get("name", base_definition.get("label", "Chibi")))
	if model_root != null and skeleton != null and (
		selected != "chibi" or not resolved_styles.is_empty() or not resolved_colors.is_empty()
	):
		appearance = Wardrobe.apply(model_root, skeleton, base_preset, resolved_styles, resolved_colors)
	var visual := appearance if appearance != null else visual_pivot
	mesh_inst = _find_type(visual, "MeshInstance3D") as MeshInstance3D
	expression_mesh = _find_expression_mesh(visual)
	hair_mesh = _find_hair(visual)
	_cache_hair_shapes()
	anim_player = _find_type(visual_pivot, "AnimationPlayer") as AnimationPlayer

	if anim_ctrl != null and anim_player != null and anim_tree != null:
		anim_tree.process_priority = -20
		anim_ctrl.setup(anim_player, anim_tree)

	if juice != null and mesh_inst != null:
		juice.bind_mesh(mesh_inst, expression_mesh)

	if skeleton != null:
		# Ensure Skeleton3D modifiers (ChibiPoseModifier + SpringBoneSimulator3D) ALWAYS run AFTER AnimationTree!
		skeleton.process_priority = 20
		skeleton.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_IDLE
		# Attach ChibiPoseModifier BEFORE SpringBoneSimulator3D so IK drives spring follow-through!
		pose_mod = ChibiPoseModifier.new()
		pose_mod.name = "ChibiPoseModifier"
		pose_mod.runner_body = controller
		skeleton.add_child(pose_mod)
		if controller != null:
			controller.pose_mod = pose_mod
		if model_root == null:
			model_root = visual_pivot
		var scarf_mesh := mesh_inst
		if appearance != null:
			scarf_mesh = appearance.find_child("scarf | *", false, false) as MeshInstance3D
		_bind_scarf(model_root, scarf_mesh)

		_setup_spring_bones(skeleton)
		var scarf_tail := ChibiScarfTailScript.new()
		scarf_tail.name = "ChibiScarfTail"
		scarf_tail.runner_body = controller
		skeleton.add_child(scarf_tail)
		carry_pose_modifier = ChibiCarryPoseModifierScript.new()
		carry_pose_modifier.name = "ChibiCarryPoseModifier"
		carry_pose_modifier.runner_body = controller
		carry_pose_modifier.pose_modifier = pose_mod
		skeleton.add_child(carry_pose_modifier)

		carry_presenter = ChibiCarryPresenterScript.new()
		carry_presenter.name = "ChibiCarryPresenter"
		add_child(carry_presenter)
		carry_presenter.bind(controller, pose_mod, carry_pose_modifier, skeleton)

		var gear := ChibiDiveGear.new()
		if appearance != null:
			gear.use_wardrobe_eyewear(appearance.find_children("eyewear | *", "MeshInstance3D", false, false))
		else:
			var embedded_eyewear := model_root.find_children("eyewear | *", "MeshInstance3D", true, false)
			if not embedded_eyewear.is_empty():
				gear.use_wardrobe_eyewear(embedded_eyewear)
		if gear.attach_to(skeleton):
			pose_mod.dive_gear = gear
			if juice != null:
				juice.dive_gear = gear
		else:
			gear.free()

	if controller != null:
		_last_wind_reset_serial = controller.wind_reset_serial
		var wisps := GlideWindWispsScript.new()
		wisps.name = "GlideWindWisps"
		wisps.bind_controller(controller)
		add_child(wisps)


func _process(delta: float) -> void:
	_update_hair_sway(delta)
	if controller == null or scarf_spring_sim == null:
		return
	if _last_wind_reset_serial != controller.wind_reset_serial:
		_last_wind_reset_serial = controller.wind_reset_serial
		_scarf_wind_force = Vector3.ZERO
		_scarf_toss_guard_remaining = 0.0
		_scarf_stow_was_active = false
		_previous_scarf_glide_phase = controller.scarf_glide_phase
		scarf_spring_sim.external_force = Vector3.ZERO
		scarf_spring_sim.reset()
		if spring_sim != null:
			spring_sim.reset()
		return

	var phase: StringName = controller.scarf_glide_phase
	if phase == &"stow":
		_scarf_stow_was_active = controller.scarf_glide_stow_open >= SCARF_TAIL_MIN_STOW_OPEN
	elif phase == &"stowed" and _previous_scarf_glide_phase == &"stow" and _scarf_stow_was_active:
		_scarf_stow_was_active = false
		_scarf_toss_guard_remaining = SCARF_TOSS_GUARD_DURATION
	elif phase in [&"deploy", &"glide", &"cancel"]:
		_scarf_stow_was_active = false
		_scarf_toss_guard_remaining = 0.0
	_previous_scarf_glide_phase = phase

	_scarf_toss_guard_remaining = maxf(_scarf_toss_guard_remaining - maxf(delta, 0.0), 0.0)
	var scarf_is_stowed := phase == &"stowed" and _scarf_toss_guard_remaining <= 0.0
	var target_force := controller.wind_velocity * SCARF_WIND_FORCE_SCALE if scarf_is_stowed else Vector3.ZERO
	target_force = target_force.limit_length(SCARF_WIND_FORCE_MAX)
	_scarf_wind_force = _scarf_wind_force.lerp(
		target_force,
		1.0 - exp(-SCARF_WIND_RESPONSE * maxf(delta, 0.0))
	)
	scarf_spring_sim.external_force = _scarf_wind_force


func _bind_scarf(model_root: Node3D, scarf_mesh: MeshInstance3D) -> void:
	if scarf_mesh == null or scarf_mesh.mesh == null:
		return
	for surface in scarf_mesh.mesh.get_surface_count():
		var material := scarf_mesh.mesh.surface_get_material(surface)
		if material != null and material.resource_name.contains("M_Chibi_ScarfPeach"):
			scarf_glider = ChibiScarfGlider.new()
			scarf_glider.name = "ChibiScarfGlider"
			add_child(scarf_glider)
			if scarf_glider.attach_to(model_root, skeleton, scarf_mesh):
				pose_mod.scarf_glider = scarf_glider
			else:
				push_warning("Chibi scarf glider could not bind; stowed scarf remains visible.")
				scarf_glider.queue_free()
				scarf_glider = null
			return


func _update_hair_sway(delta: float) -> void:
	if hair_mesh == null or _hair_shape_indices.size() != HAIR_SWAY_SHAPES.size():
		return
	var max_weight := _hair_sway_weight_cap()
	var target := _natural_hair_sway(max_weight)
	var blend := 1.0 - exp(-HAIR_SWAY_RESPONSE * maxf(delta, 0.0))
	_hair_sway_current = _hair_sway_current.lerp(target, blend).limit_length(max_weight)
	_apply_hair_sway(_hair_sway_current, max_weight)


func _hair_sway_weight_cap() -> float:
	if controller == null or controller.config == null:
		return HAIR_MAX_SWAY_WEIGHT
	var sprint_weight := smoothstep(
		controller.config.sprint_anim_threshold,
		controller.config.max_flow_speed,
		controller.resolved_planar_speed
	)
	return lerpf(HAIR_MAX_SWAY_WEIGHT, 0.40, sprint_weight)


func _natural_hair_sway(max_weight: float) -> Vector2:
	if controller == null or hair_mesh == null or controller.wind_velocity.length_squared() <= 0.0001:
		return Vector2.ZERO
	var mesh_local_wind := hair_mesh.global_transform.basis.inverse() * controller.wind_velocity
	# Blender +Y is Godot -Z after the GLB axis conversion.
	var planar_wind := Vector2(mesh_local_wind.x, -mesh_local_wind.z)
	if planar_wind.length_squared() <= 0.0001:
		return Vector2.ZERO
	var reference_speed := 1.0
	if controller.wind_field != null:
		reference_speed = maxf(controller.wind_field.get_reference_speed(), 0.001)
	var strength := clampf(
		planar_wind.length() / reference_speed,
		0.0,
		max_weight
	)
	return planar_wind.normalized() * strength


func _apply_hair_sway(sway: Vector2, max_weight: float) -> void:
	if hair_mesh == null:
		return
	hair_mesh.set_blend_shape_value(
		_hair_shape_indices[&"HairSway_PosX"], clampf(sway.x, 0.0, max_weight)
	)
	hair_mesh.set_blend_shape_value(
		_hair_shape_indices[&"HairSway_NegX"], clampf(-sway.x, 0.0, max_weight)
	)
	hair_mesh.set_blend_shape_value(
		_hair_shape_indices[&"HairSway_PosY"], clampf(sway.y, 0.0, max_weight)
	)
	hair_mesh.set_blend_shape_value(
		_hair_shape_indices[&"HairSway_NegY"], clampf(-sway.y, 0.0, max_weight)
	)


func _cache_hair_shapes() -> void:
	_hair_shape_indices.clear()
	if hair_mesh == null:
		return
	for shape_name in HAIR_SWAY_SHAPES:
		var shape_index := hair_mesh.find_blend_shape_by_name(shape_name)
		if shape_index < 0:
			_hair_shape_indices.clear()
			hair_mesh = null
			return
		_hair_shape_indices[shape_name] = shape_index


func _find_hair(node: Node) -> MeshInstance3D:
	if node is MeshInstance3D:
		var instance := node as MeshInstance3D
		var node_name := String(instance.name)
		var fallback_hair_name := node_name.to_lower().contains("hair")
		if fallback_hair_name and _mesh_has_blend_shapes(instance.mesh, HAIR_SWAY_SHAPES):
			return instance
	for child in node.get_children():
		var found := _find_hair(child)
		if found != null:
			return found
	return null


func _find_expression_mesh(node: Node) -> MeshInstance3D:
	if node is MeshInstance3D and _is_expression_mesh(node as MeshInstance3D):
		return node as MeshInstance3D
	for child in node.get_children():
		var found := _find_expression_mesh(child)
		if found != null:
			return found
	return null


func _is_expression_mesh(instance: MeshInstance3D) -> bool:
	if not _mesh_has_blend_shapes(instance.mesh, EXPRESSION_SHAPES):
		return false
	if instance.mesh == null:
		return false
	for surface_index in range(instance.mesh.get_surface_count()):
		var active_material := instance.get_active_material(surface_index)
		if active_material == null:
			continue
		var material_name := String(active_material.resource_name)
		if material_name.contains("M_Chibi_Mouth"):
			return true
	return false


func _mesh_has_blend_shapes(mesh: Mesh, required_shapes: Array[StringName]) -> bool:
	if not mesh is ArrayMesh:
		return false
	var array_mesh := mesh as ArrayMesh
	var present: Dictionary = {}
	for shape_index in range(array_mesh.get_blend_shape_count()):
		present[StringName(array_mesh.get_blend_shape_name(shape_index))] = true
	for required_name in required_shapes:
		if not present.has(required_name):
			return false
	return true


func _setup_spring_bones(skel: Skeleton3D) -> void:
	var other_chains := [
		AHOGE_SPRING_CHAIN,
		["hood_01", "hood_01", 1.40, 0.45, 0.25],
		["cheek_jiggle_l", "cheek_jiggle_l", 2.00, 0.55, 0.05],
		["cheek_jiggle_r", "cheek_jiggle_r", 2.00, 0.55, 0.05],
	]
	spring_sim = create_spring_simulator(skel, "SpringBoneSimulator3D", other_chains)
	scarf_spring_sim = create_spring_simulator(skel, "ScarfSpringBoneSimulator3D", SCARF_SPRING_CHAINS)


static func create_spring_simulator(
	skel: Skeleton3D, simulator_name: String, chains: Array
) -> SpringBoneSimulator3D:
	var simulator := SpringBoneSimulator3D.new()
	simulator.name = simulator_name
	var valid_chains: Array = []
	for ch in chains:
		if skel.find_bone(ch[0]) >= 0 and skel.find_bone(ch[1]) >= 0:
			valid_chains.append(ch)
	simulator.setting_count = valid_chains.size()
	for i in valid_chains.size():
		var ch: Array = valid_chains[i]
		simulator.set_root_bone_name(i, ch[0])
		simulator.set_end_bone_name(i, ch[1])
		simulator.set_extend_end_bone(i, ch[0] == ch[1])
		if ch[0] == ch[1]:
			simulator.set_end_bone_length(i, 0.08)
		simulator.set_stiffness(i, ch[2])
		simulator.set_drag(i, ch[3])
		simulator.set_gravity(i, ch[4])
	skel.add_child(simulator)
	return simulator


func _find_type(n: Node, cls: String) -> Node:
	if n.is_class(cls):
		return n
	for c in n.get_children():
		var r := _find_type(c, cls)
		if r != null:
			return r
	return null
