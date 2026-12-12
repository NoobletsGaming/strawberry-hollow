class_name SimRecord
extends SaveParticipant

## A world's simulation as an `sh_save` world record, `sim`
## (`user://worlds/<world_id>/sim.json`). `LivingWorld.open()` registers it in
## the session's world scope once the rules have defined their components, so
## the saved world loads and catches up before the level spawns anything. It
## then saves at every save moment the world scope hears.
##
## Loading:
## - Entities a keep-check refuses (a plant whose definition this build lacks)
##   are set aside, kept verbatim in the record, and taken back by a build
##   that has the definition.
## - The world then catches up on the time its clock moved while it was not
##   loaded, through the same rules, up to `CATCH_UP_CAP_MINUTES`.
##
## Host-only: a LAN guest neither reads nor writes the host's world.

## The most game time a world catches up on when it loads: 7 game days.
## Time beyond it is skipped, as if the world had waited.
const CATCH_UP_CAP_MINUTES := 7.0 * 1440.0

var sim: SimService
## Ticks the last load caught up, for tests and the inspector.
var caught_up := 0


func _init(service: SimService) -> void:
	sim = service
	key = &"sim"
	version = 1
	host_only = true
	compact = true


func _save_data() -> Dictionary:
	return SimSave.encode(sim.world)


func _load_data(data: Variant, loaded: SaveLoad) -> void:
	caught_up = 0
	if data == null:
		return
	if not SimSave.decode(sim.world, data, loaded.previously_set_aside(), loaded.set_aside, sim.keep_checks):
		return
	var time := sim.session.time if sim.session != null else null
	if time != null:
		caught_up = sim.scheduler.catch_up(time.now_minutes(),
				floori(CATCH_UP_CAP_MINUTES / SimWorld.TICK_MINUTES))


func _check(data: Dictionary) -> String:
	return SimSave.problem(data)
