class_name PlantNectarSystem
extends SimSystem

## Nectar. Reads `identity.def`, `growth.stage`, `moisture.level`; writes
## `nectar.amount`. Runs first of the plant rules, every `PlantRules.EVERY_TICKS`.
## A plant in its last stage fills during the step's moist minutes, up to its
## definition's capacity. Bees take nectar (#11). Reports through the change
## list only.

var _catalog: PlantCatalog
var _every := 1


func _init(catalog: PlantCatalog, every := PlantRules.EVERY_TICKS) -> void:
	_catalog = catalog
	_every = every


func needs() -> Array[StringName]:
	return [PlantRules.IDENTITY, PlantRules.GROWTH, PlantRules.MOISTURE, PlantRules.NECTAR]


func phase() -> int:
	return SimScheduler.Phase.PLANTS


func every_ticks() -> int:
	return _every


## Step-size independent (see `PlantRules`): catch-up may step a game hour.
func catch_up_stride() -> int:
	return PlantRules.stride_for(_every)


func step(world: SimWorld, elapsed_minutes: float, ids: PackedInt64Array) -> void:
	var identity := world.columns(PlantRules.IDENTITY)
	var growth := world.columns(PlantRules.GROWTH)
	var moisture := world.columns(PlantRules.MOISTURE)
	var nectar := world.columns(PlantRules.NECTAR)
	if identity == null or growth == null or moisture == null or nectar == null:
		return
	var defs := identity.names(&"def")
	var stages := growth.ints(&"stage")
	var levels := moisture.floats(&"level")
	var amounts := nectar.floats(&"amount")
	var at_def := identity.indices(ids)
	var at_growth := growth.indices(ids)
	var at_moisture := moisture.indices(ids)
	var at_nectar := nectar.indices(ids)
	# Neighbouring plants are mostly the same kind, so look a definition up
	# only when the name changes.
	# Its numbers are copied into locals, which GDScript reads far faster than
	# a resource's properties.
	var def_name := &""
	var def: PlantDef = null
	var last := 0
	var capacity := 0.0
	var per_minute := 0.0
	var thirsty := 0.0
	var minutes_per_level := 0.0
	for i in ids.size():
		var name := defs[at_def[i]]
		if name != def_name or def == null:
			def_name = name
			def = _catalog.find(name)
			if def != null:
				last = def.last_stage()
				capacity = def.nectar_capacity
				per_minute = def.nectar_per_hour / 60.0
				thirsty = def.thirsty_below
				minutes_per_level = 60.0 / def.dry_per_hour if def.dry_per_hour > 0.0 else INF
		if def == null or capacity <= 0.0 or stages[at_growth[i]] < last:
			continue
		var slot := at_nectar[i]
		var amount := amounts[slot]
		if amount >= capacity:
			if amount > capacity:
				amounts[slot] = capacity
			continue
		# PlantDef.moist_minutes, written out.
		var level := levels[at_moisture[i]]
		if level < thirsty:
			continue
		var moist := minf(elapsed_minutes, (level - thirsty) * minutes_per_level)
		amounts[slot] = minf(capacity, amount + per_minute * moist)
	world.write_floats(PlantRules.NECTAR, &"amount", amounts)
