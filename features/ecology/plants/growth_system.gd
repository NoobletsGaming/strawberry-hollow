class_name PlantGrowthSystem
extends SimSystem

## Growth. Reads `identity.def`, `moisture.level`; writes `growth.stage` and
## `growth.progress`. Runs after Nectar and before Moisture, every
## `PlantRules.EVERY_TICKS`. Progress advances by the step's moist minutes;
## minutes left over at the end of a stage carry into the next, so a long step
## can pass several stages. The last stage holds with progress 0. A thirsty
## plant does not grow, and nothing here ever removes a plant. Reports through
## the change list, and notes the outcome `PlantRules.BLOOMED` for a plant that
## reaches its last stage in this step (none during catch-up).

## A stage this close to finished (as a fraction of its length) counts as done.
const STAGE_EPSILON := 1e-9

var _catalog: PlantCatalog
var _every := 1


func _init(catalog: PlantCatalog, every := PlantRules.EVERY_TICKS) -> void:
	_catalog = catalog
	_every = every


func needs() -> Array[StringName]:
	return [PlantRules.IDENTITY, PlantRules.GROWTH, PlantRules.MOISTURE]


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
	if identity == null or growth == null or moisture == null:
		return
	var defs := identity.names(&"def")
	var stages := growth.ints(&"stage")
	var progresses := growth.floats(&"progress")
	var levels := moisture.floats(&"level")
	var at_def := identity.indices(ids)
	var at_growth := growth.indices(ids)
	var at_moisture := moisture.indices(ids)
	# Neighbouring plants are mostly the same kind, so look a definition up
	# only when the name changes.
	# Its numbers are copied into locals, which GDScript reads far faster than
	# a resource's properties.
	var def_name := &""
	var def: PlantDef = null
	var last := 0
	var lengths := PackedFloat64Array()
	var thirsty := 0.0
	var minutes_per_level := 0.0
	for i in ids.size():
		var name := defs[at_def[i]]
		if name != def_name or def == null:
			def_name = name
			def = _catalog.find(name)
			if def != null:
				last = def.last_stage()
				lengths = def.stage_minutes
				thirsty = def.thirsty_below
				minutes_per_level = 60.0 / def.dry_per_hour if def.dry_per_hour > 0.0 else INF
		if def == null:
			continue
		var slot := at_growth[i]
		var stage := stages[slot]
		if stage >= last:
			if stage > last or progresses[slot] != 0.0:
				stages[slot] = last
				progresses[slot] = 0.0
			continue
		stage = maxi(stage, 0)
		# PlantDef.moist_minutes, written out.
		var level := levels[at_moisture[i]]
		if level < thirsty:
			continue
		var minutes := minf(elapsed_minutes, (level - thirsty) * minutes_per_level)
		var progress := progresses[slot]
		while minutes > 0.0 and stage < last:
			var length := lengths[stage]
			var needed := length * (1.0 - progress)
			# Within rounding of the end, the stage is finished: many short steps
			# add up to a hair under the length one long step would reach.
			if minutes < needed - length * STAGE_EPSILON:
				progress += minutes / length
				minutes = 0.0
			else:
				minutes -= needed
				stage += 1
				progress = 0.0
		if stage >= last:
			world.note_outcome(PlantRules.BLOOMED, ids[i], {"def": def_name})
		stages[slot] = stage
		progresses[slot] = progress
	world.write_ints(PlantRules.GROWTH, &"stage", stages)
	world.write_floats(PlantRules.GROWTH, &"progress", progresses)
