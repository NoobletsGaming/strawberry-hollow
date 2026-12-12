class_name PlantRules
extends RefCounted

## Installs the plant rules on a world: the plant components as packed columns
## and the three systems, in the order that keeps them exact.
##
## Order: Nectar, then Growth, then Moisture, all in `Phase.PLANTS` and all at
## the same rate. Each reads its inputs as they were at the start of the step,
## before the later rule changes them: Growth and Nectar take the moisture
## before it dries, and Nectar takes the stage before the plant grows. Because
## drying is linear, the moist part of any step is exact, so one long step
## gives the same growth and moisture as many short ones. Nectar starts on the
## step after a plant reaches its last stage, so it can trail by up to one
## step's worth there. Anything that steps plants at another rate (#31) must
## step all three rules for an entity together.

const IDENTITY := &"identity"
const MOISTURE := &"moisture"
const GROWTH := &"growth"
const NECTAR := &"nectar"
## The outcome `GrowthSystem` notes when a plant reaches its last stage, with
## detail `{def}`. Published as `WorldEvents.plant_bloomed`.
const BLOOMED := &"bloomed"

## The components' fields and defaults.
const COLUMNS := {
	IDENTITY: {&"def": &""},
	MOISTURE: {&"level": 0.0},
	GROWTH: {&"stage": 0, &"progress": 0.0},
	NECTAR: {&"amount": 0.0},
}

## Ticks between plant steps.
const EVERY_TICKS := 1
## Ticks one catch-up step may cover: a game hour. Growth and moisture match
## ticking within rounding; nectar may trail by up to one stride at bloom.
const CATCH_UP_STRIDE := 60


## Store the plant components as columns. Call before spawning or loading
## plants. Returns false if one was already defined with other fields.
static func define_components(world: SimWorld) -> bool:
	var ok := true
	for component: StringName in COLUMNS:
		ok = world.define_columns(component, COLUMNS[component]) and ok
	return ok


## Define the components and add the three rules to `scheduler`. Returns
## false, adding nothing, if the rules are already installed there.
static func install(scheduler: SimScheduler, catalog: PlantCatalog = null, every := EVERY_TICKS) -> bool:
	for system in scheduler.systems():
		if system is PlantGrowthSystem:
			return false
	if catalog == null:
		catalog = PlantCatalog.default()
	if not define_components(scheduler.world):
		return false
	var ok := scheduler.add_system(PlantNectarSystem.new(catalog, every))
	ok = scheduler.add_system(PlantGrowthSystem.new(catalog, every)) and ok
	ok = scheduler.add_system(PlantMoistureSystem.new(catalog, every)) and ok
	return ok


## The catch-up stride for rules stepping every `every` ticks: the largest
## multiple of `every` up to `CATCH_UP_STRIDE`, and at least `every`.
static func stride_for(every: int) -> int:
	return maxi(every, CATCH_UP_STRIDE - CATCH_UP_STRIDE % maxi(1, every))


## A keep-check for the world save: an entity whose `identity.def` is not in
## `catalog` is set aside, kept as it was, until a build has that definition.
## Entities without `identity` pass.
static func keep_check(catalog: PlantCatalog) -> Callable:
	return func(entry: Dictionary) -> String:
		var parts: Variant = entry.get("components")
		if not parts is Dictionary or not (parts as Dictionary).has(String(IDENTITY)):
			return ""
		var identity: Variant = parts[String(IDENTITY)]
		var def_id := StringName(str(identity.get("def", ""))) if identity is Dictionary else &""
		return "" if catalog.find(def_id) != null else "no plant definition %s" % def_id
