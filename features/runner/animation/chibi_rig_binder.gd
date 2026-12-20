class_name ChibiRigBinder
extends Node

const Wardrobe := preload("res://features/runner/appearance/runner_appearance.gd")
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
## Appearance binding for wardrobe and expression tools.
@export var visual_pivot: Node3D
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
var _hair_shape_indices: Dictionary = {}
var hair_mesh: MeshInstance3D
var anim_player: AnimationPlayer
func _ready() -> void:
	set_process(false)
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
