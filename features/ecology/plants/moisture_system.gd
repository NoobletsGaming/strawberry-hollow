class_name PlantMoistureSystem
extends SimSystem

## Moisture. Reads `identity.def`; writes `moisture.level`. Runs last of the
## plant rules, every `PlantRules.EVERY_TICKS`. The level falls linearly by the
## definition's `dry_per_hour` and stops at 0. Watering is the `WaterPlant`
## command; rain joins later (#46). Reports through the change list only.

var _catalog: PlantCatalog
var _every := 1


func _init(catalog: PlantCatalog, every := PlantRules.EVERY_TICKS) -> void:
	_catalog = catalog
	_every = every


func needs() -> Array[StringName]:
	return [PlantRules.IDENTITY, PlantRules.MOISTURE]


func phase() -> int:
	return SimScheduler.Phase.PLANTS


func every_ticks() -> int:
	return _every


## Step-size independent (see `PlantRules`): catch-up may step a game hour.
func catch_up_stride() -> int:
	return PlantRules.stride_for(_every)


func step(world: SimWorld, elapsed_minutes: float, ids: PackedInt64Array) -> void:
	var identity := world.columns(PlantRules.IDENTITY)
	var moisture := world.columns(PlantRules.MOISTURE)
	if identity == null or moisture == null:
		return
	var defs := identity.names(&"def")
	var levels := moisture.floats(&"level")
	var at_def := identity.indices(ids)
	var at_moisture := moisture.indices(ids)
	# Neighbouring plants are mostly the same kind, so look a definition up
	# only when the name changes.
	var def_name := &""
	var def: PlantDef = null
	var loss := 0.0
	for i in ids.size():
		var name := defs[at_def[i]]
		if name != def_name or def == null:
			def_name = name
			def = _catalog.find(name)
			if def != null:
				loss = def.dry_per_hour * elapsed_minutes / 60.0
		if def == null:
			continue
		var slot := at_moisture[i]
		var level := levels[slot]
		if level > 0.0:
			levels[slot] = maxf(0.0, level - loss)
	world.write_floats(PlantRules.MOISTURE, &"level", levels)
