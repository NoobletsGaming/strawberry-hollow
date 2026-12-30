extends RefCounted
## The travelling passenger fits under the hatchback's curved roof. Scale only
## the visual, about the cushion contact, so the body and its feet keep their
## original placement and the playable collision shape never changes.

const SEATED_SCALE := 0.705
const CONTACT_ABOVE_ORIGIN := 0.27

static func apply(pivot: Node3D, weight: float) -> void:
	if not is_instance_valid(pivot):
		return
	var size := lerpf(1.0, SEATED_SCALE, clampf(weight, 0.0, 1.0))
	pivot.scale = Vector3.ONE * size
	pivot.position = Vector3.UP * CONTACT_ABOVE_ORIGIN * (1.0 - size)
