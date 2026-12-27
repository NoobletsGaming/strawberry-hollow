extends SimSystem
## A loaded meadow can owe Chibi a pour before a garden view exists.
## Check only the first tick after decoding that intent. The real queued
## command, when present, always goes first and clears the same marker.
const GARDEN := preload("res://features/hollow/meadow/meadow_sim.gd")
const CARE := preload("res://features/hollow/rounds/care.gd")
var _check_load := false


func keep(entry: Dictionary) -> String:
	var site: Dictionary = entry.components.get(String(GARDEN.SITE), {})
	if site.get("watering") == "chibi":
		_check_load = true
	return ""


func needs() -> Array[StringName]:
	if _check_load:
		return [GARDEN.SITE]
	return []


func phase() -> int:
	return SimScheduler.Phase.ENVIRONMENT


func catch_up_stride() -> int:
	# An older meadow can have a pending pour before its first care row.
	return 1 if _check_load else PlantRules.CATCH_UP_STRIDE


func step(world: SimWorld, _minutes: float, ids: PackedInt64Array) -> void:
	if not _check_load:
		return
	_check_load = false
	var meadows := world.query([GARDEN.MEADOW])
	if meadows.size() != 1 or not world.has_happened(GARDEN.MEADOW) \
			or world.get_field(meadows[0], GARDEN.MEADOW, &"schema") != 1:
		return
	var visits := world.query([CARE.KEY])
	if visits.size() > 1 or (visits.size() == 1) != world.has_happened(CARE.KEY):
		return
	var definition := PlantCatalog.default().find(GARDEN.SPECIES)
	if definition == null:
		return
	for id in ids:
		# Re-read after apply_commands(). Do not resubmit an already
		# consumed intent or turn another actor's marker into a Chibi pour.
		if world.get_field(id, GARDEN.SITE, &"watering", "") != "chibi" \
				or world.get_field(id, PlantRules.IDENTITY, &"def") != GARDEN.SPECIES \
				or not world.has_component(id, PlantRules.GROWTH):
			continue
		var site := StringName(str(world.get_field(id, GARDEN.SITE, &"id", "")))
		if not GARDEN.SITES.has(site) or not world.has_happened(site):
			continue
		var pour := GARDEN.prepare_pour(world, definition, id, "chibi")
		if not pour.check(world).is_empty():
			continue
		# prepare_pour normally runs at contact, one tick before apply.
		# Growth has not stepped yet, so the same prediction is recoverable.
		if pour.opens_at >= 0:
			pour.opens_at -= 1
		pour.apply(world)
