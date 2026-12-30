extends RefCounted
## Visibility rules for the native Rooftop Chibi equipment meshes.

const TRAINERS := &"trainers"
const SCARF := &"scarf"
const GOGGLES := &"goggles"

static func part_kind(label: String) -> StringName:
	var lower := label.to_lower()
	if ("everyday sneaker" in lower or "everyday soles" in lower
			or "everyday laces" in lower or "crossed lace" in lower
			or "sneaker stripe" in lower):
		return TRAINERS
	if "scarf" in lower:
		return SCARF
	if (lower.begins_with("eyewear |") or "goggle band" in lower
			or "goggle strap" in lower):
		return GOGGLES
	return &""

static func parts_for(model: Node3D, kind: StringName) -> Array[Node]:
	var parts: Array[Node] = []
	if model == null:
		return parts
	for part in model.find_children("*", "MeshInstance3D", true, false):
		if part_kind(str(part.name)) == kind:
			parts.append(part)
	return parts

## Set both flags because the adaptive dive controller can change visibility.
static func set_parts_visible(parts: Array[Node], shown: bool) -> void:
	var trainer_rig: Node
	for part in parts:
		if is_instance_valid(part) and part is MeshInstance3D:
			var mesh := part as MeshInstance3D
			if trainer_rig == null and part_kind(str(mesh.name)) == TRAINERS:
				trainer_rig = mesh.get_node_or_null(mesh.skeleton)
			mesh.layers = 1 if shown else 0
			mesh.visible = shown
	# The sewn details are rigid foot-bone attachments, separate from the
	# imported skinned trainer meshes. They share the same dressing state.
	if trainer_rig != null:
		for joint in trainer_rig.get_children():
			if not joint.has_meta("outfit_trainer_detail"): continue
			for child in joint.get_children():
				if child is MeshInstance3D:
					child.layers = 1 if shown else 0
					child.visible = shown

static func hide_adventure_gear(model: Node3D) -> void:
	for kind in [TRAINERS, SCARF, GOGGLES]:
		set_parts_visible(parts_for(model, kind), false)
