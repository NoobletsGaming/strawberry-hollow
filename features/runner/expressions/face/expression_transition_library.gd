@tool
class_name ChibiExpressionTransitionLibrary
extends Resource

## Immutable shared face-transition meshes baked for the runner's supported face rigs.
## Presentation IDs describe mesh layout, not character identity, so compatible looks
## can share a bundle without adding another runtime branch.

@export var format_version: int = 1
@export var source_fingerprints: Dictionary = {}
@export var poses_by_presentation: Dictionary = {}
@export var transitions_by_presentation: Dictionary = {}


func get_pose(presentation_id: StringName, pose_id: StringName) -> Dictionary:
	var presentation: Variant = poses_by_presentation.get(String(presentation_id), {})
	if not presentation is Dictionary:
		return {}
	var bundle: Variant = (presentation as Dictionary).get(String(pose_id), {})
	return bundle if bundle is Dictionary else {}


func get_transition(
	presentation_id: StringName,
	source_pose: StringName,
	target_pose: StringName
) -> Dictionary:
	var presentation: Variant = transitions_by_presentation.get(String(presentation_id), {})
	if not presentation is Dictionary:
		return {}
	var key := _pair_key(source_pose, target_pose)
	var bundle: Variant = (presentation as Dictionary).get(key, {})
	return bundle if bundle is Dictionary else {}


func has_transition(
	presentation_id: StringName,
	source_pose: StringName,
	target_pose: StringName
) -> bool:
	return not get_transition(presentation_id, source_pose, target_pose).is_empty()


func get_presentation_ids() -> Array[StringName]:
	var result: Array[StringName] = []
	for key: Variant in transitions_by_presentation.keys():
		result.append(StringName(key))
	result.sort()
	return result


static func _pair_key(source_pose: StringName, target_pose: StringName) -> String:
	return "%s>%s" % [String(source_pose), String(target_pose)]
