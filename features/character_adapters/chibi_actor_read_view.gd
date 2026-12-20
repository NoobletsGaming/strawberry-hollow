class_name ChibiActorReadView
extends RefCounted
## Value-only live read view over a generic ShCharacter3D actor for game services.

var _character_ref: WeakRef
var _water_state_provider: Callable = Callable()


func _init(character: ShCharacter3D, water_state_provider: Callable = Callable()) -> void:
	_character_ref = weakref(character) if is_instance_valid(character) else null
	_water_state_provider = water_state_provider


## Attach an optional water-state source without replacing the live view.
func set_water_state_provider(provider: Callable) -> void:
	_water_state_provider = provider


func is_available() -> bool:
	return _live_character() != null


func get_world_position() -> Vector3:
	var character := _live_character()
	return character.global_position if character != null else Vector3.ZERO


func get_interpolated_world_transform() -> Transform3D:
	var character := _live_character()
	return character.get_global_transform_interpolated() if character != null else Transform3D.IDENTITY


func get_standing_height() -> float:
	var character := _live_character()
	return character.get_standing_capsule_height() * character.global_basis.y.length() if character != null else 0.0


func get_capsule_center_world() -> Vector3:
	var character := _live_character()
	return character.get_capsule_center_world() if character != null else Vector3.ZERO


func is_grounded() -> bool:
	var character := _live_character()
	if character == null:
		return false
	return character.snapshot().grounded


func get_planar_speed() -> float:
	var character := _live_character()
	return character.snapshot().speed if character != null else 0.0


func get_movement_mode() -> String:
	var character := _live_character()
	if character == null:
		return ""
	if _water_state_provider.is_valid():
		var water_state: Variant = _water_state_provider.call()
		if water_state is Dictionary and bool((water_state as Dictionary).get("swimming", false)):
			return "PoolSwim"
	return String(character.get_locomotion_state_key())


func has_active_water() -> bool:
	if _live_character() == null or not _water_state_provider.is_valid():
		return false
	var water_state: Variant = _water_state_provider.call()
	if water_state is Dictionary:
		return bool((water_state as Dictionary).get("in_water", false))
	return false


func _live_character() -> ShCharacter3D:
	if _character_ref == null:
		return null
	var candidate: Object = _character_ref.get_ref()
	if not is_instance_valid(candidate) or not candidate is ShCharacter3D:
		return null
	var character := candidate as ShCharacter3D
	return character if character.is_inside_tree() else null
