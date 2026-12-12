class_name PlantDef
extends Resource

## The fixed numbers for one kind of plant, shared by every plant of that kind.
## A plant entity names its definition in `identity.def`; the plant rules look
## the numbers up in a `PlantCatalog`, so retuning a definition changes every
## plant of that kind, saved ones included.
##
## Times are game minutes of being moist: a thirsty plant's clock stops.

## The stable name entities store. Never rename one that has shipped.
@export var id: StringName
## Stage names, first to last. The last stage is fully grown and holds.
@export var stage_names: PackedStringArray = PackedStringArray(["sprout", "bud", "bloom"])
## Moist minutes to finish each stage before the last: one fewer entry than
## `stage_names`.
@export var stage_minutes: PackedFloat64Array = PackedFloat64Array([360.0, 720.0])
## Moisture a new plant starts with, 0 to 1.
@export_range(0.0, 1.0) var start_moisture := 1.0
## Moisture lost per game hour, as a fraction of full.
@export_range(0.0, 1.0) var dry_per_hour := 0.03125
## Below this moisture the plant is thirsty: it droops and pauses.
@export_range(0.0, 1.0) var thirsty_below := 0.25
## Most nectar a fully grown plant holds. 0 means it makes none.
@export_range(0.0, 10.0) var nectar_capacity := 1.0
## Nectar a fully grown, moist plant makes per game hour.
@export_range(0.0, 10.0) var nectar_per_hour := 0.25


func last_stage() -> int:
	return stage_names.size() - 1


## Why this definition cannot be used, or an empty string if it can.
func problem() -> String:
	if id == &"":
		return "no id"
	if stage_names.is_empty():
		return "no stages"
	if stage_minutes.size() != stage_names.size() - 1:
		return "stage_minutes needs one entry for each stage but the last"
	for minutes in stage_minutes:
		if minutes <= 0.0:
			return "stage_minutes must be positive"
	return ""


## True if a plant at `moisture` is thirsty.
func is_thirsty(moisture: float) -> bool:
	return moisture < thirsty_below


## How many of the next `elapsed` minutes a plant starting at `moisture` stays
## moist, given that it dries linearly and nothing waters it in between. Exact
## for any `elapsed`, which is why a long step matches many short ones.
func moist_minutes(moisture: float, elapsed: float) -> float:
	if moisture < thirsty_below:
		return 0.0
	if dry_per_hour <= 0.0:
		return elapsed
	return minf(elapsed, (moisture - thirsty_below) * 60.0 / dry_per_hour)
