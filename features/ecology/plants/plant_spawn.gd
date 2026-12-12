class_name PlantSpawn
extends RefCounted

## The starting components of a new plant, for `SimWorld.spawn`.


## `{component: row}` for a fresh plant of `def`: a first-stage plant at its
## starting moisture with no nectar. A plant that makes no nectar gets no
## `nectar` component.
static func components(def: PlantDef) -> Dictionary:
	var parts := {
		PlantRules.IDENTITY: {&"def": def.id},
		PlantRules.MOISTURE: {&"level": def.start_moisture},
		PlantRules.GROWTH: {&"stage": 0, &"progress": 0.0},
	}
	if def.nectar_capacity > 0.0:
		parts[PlantRules.NECTAR] = {&"amount": 0.0}
	return parts
