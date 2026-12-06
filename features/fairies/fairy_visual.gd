class_name FairyVisual
extends Node3D
## Shared Pip-derived fairy appearance. This node owns presentation only; callers own
## movement, work state, and the authoritative moment when a cue should play.

const HOVER_CLIP: StringName = &"Anim_Pip_HoverWave"
const CELEBRATE_CLIP: StringName = &"Anim_Pip_Celebrate"
const RUNTIME_LIBRARY: StringName = &"fairy_runtime"
const HOVER_KEY: StringName = &"hover"
const CELEBRATE_KEY: StringName = &"celebrate"

## Optional per-character color treatment. Materials are made private before
## tinting so one fairy scene cannot alter Pip or another visitor.
@export var palette_tint := Color.WHITE

var _animation_player: AnimationPlayer
var _celebrate_active := false


func _ready() -> void:
	if not palette_tint.is_equal_approx(Color.WHITE):
		_apply_palette_tint(self)
	_animation_player = _find_animation_player(self)
	if _animation_player == null:
		push_error("FairyVisual: imported Pip rig has no AnimationPlayer")
		return
	_install_private_animations()
	play_hover()


func play_hover() -> void:
	_celebrate_active = false
	if _animation_player == null or not _animation_player.has_animation(_runtime_clip(HOVER_KEY)):
		return
	_animation_player.play(_runtime_clip(HOVER_KEY))


func play_celebrate() -> void:
	if _animation_player == null or not _animation_player.has_animation(_runtime_clip(CELEBRATE_KEY)):
		return
	_celebrate_active = true
	_animation_player.play(_runtime_clip(CELEBRATE_KEY))


func _install_private_animations() -> void:
	var source := _animation_player.get_animation_library(&"")
	if source == null:
		push_error("FairyVisual: imported Pip animation library is missing")
		return
	var hover_source := _find_clip(source, HOVER_CLIP)
	var celebrate_source := _find_clip(source, CELEBRATE_CLIP)
	if hover_source == null or celebrate_source == null:
		push_error("FairyVisual: expected Pip hover and celebrate clips are missing")
		return
	var private_library := AnimationLibrary.new()
	var hover := hover_source.duplicate(true) as Animation
	hover.loop_mode = Animation.LOOP_LINEAR
	var celebrate := celebrate_source.duplicate(true) as Animation
	celebrate.loop_mode = Animation.LOOP_NONE
	private_library.add_animation(HOVER_KEY, hover)
	private_library.add_animation(CELEBRATE_KEY, celebrate)
	_animation_player.add_animation_library(RUNTIME_LIBRARY, private_library)
	_animation_player.animation_finished.connect(_on_animation_finished)


func _on_animation_finished(animation_name: StringName) -> void:
	if _celebrate_active and animation_name == _runtime_clip(CELEBRATE_KEY):
		play_hover()


func _runtime_clip(key: StringName) -> StringName:
	return StringName("%s/%s" % [RUNTIME_LIBRARY, key])


func _find_clip(library: AnimationLibrary, expected_name: StringName) -> Animation:
	if library.has_animation(expected_name):
		return library.get_animation(expected_name)
	for clip_name: StringName in library.get_animation_list():
		if String(clip_name).ends_with("/" + String(expected_name)):
			return library.get_animation(clip_name)
	return null


func _find_animation_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for child in node.get_children():
		var found := _find_animation_player(child)
		if found != null:
			return found
	return null


func _apply_palette_tint(node: Node) -> void:
	if node is MeshInstance3D:
		var mesh_instance := node as MeshInstance3D
		if mesh_instance.mesh != null:
			for surface in mesh_instance.mesh.get_surface_count():
				var source_material := mesh_instance.get_active_material(surface) as BaseMaterial3D
				if source_material == null:
					continue
				var private_material := source_material.duplicate() as BaseMaterial3D
				private_material.albedo_color *= palette_tint
				mesh_instance.set_surface_override_material(surface, private_material)
	for child in node.get_children():
		_apply_palette_tint(child)
