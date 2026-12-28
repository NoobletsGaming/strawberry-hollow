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
	for part in parts:
		if is_instance_valid(part) and part is MeshInstance3D:
			var mesh := part as MeshInstance3D
			mesh.layers = 1 if shown else 0
			mesh.visible = shown

static func hide_adventure_gear(model: Node3D) -> void:
	for kind in [TRAINERS, SCARF, GOGGLES]:
		set_parts_visible(parts_for(model, kind), false)
