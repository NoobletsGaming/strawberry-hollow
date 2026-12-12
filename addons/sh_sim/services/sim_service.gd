class_name SimService
extends WorldService

## Runs one `SimWorld` inside a `WorldSession`. The world and its scheduler
## exist from `_attach` until the session closes; nothing else holds them, so
## leaving the level frees the simulation. Each physics frame it runs every
## tick the session's `time` has reached, at most `max_ticks_per_frame`.
##
## Rules are added through `scheduler.add_system()` before the session starts.
## Find the service with `SimService.of(session)`.

## The outcomes the rules noted during this frame's ticks, in the order noted
## (`SimWorld.note_outcome`). Emitted once per frame, only when there are some,
## after the ticks have run. Catch-up notes none.
signal outcomes_noted(outcomes: Array[Dictionary])

## Ticks run in one frame at most; the rest wait for the next frames.
var max_ticks_per_frame := 240

var world: SimWorld
var scheduler: SimScheduler
## Which saved entities this build can run: Callables taking an entity entry
## and returning a reason to set it aside (see `SimSave`). Features add theirs
## before the world loads.
var keep_checks: Array[Callable] = []

var _seed := 0


func _init(seed_value := 0) -> void:
	_seed = seed_value


static func of(world_session: WorldSession) -> SimService:
	return world_session.get_service(SimService) as SimService if world_session != null else null


func _attach(world_session: WorldSession) -> void:
	var now := world_session.time.now_minutes() if world_session.time != null else 0.0
	world = SimWorld.new(_seed, now)
	scheduler = SimScheduler.new(world)


## Add a keep-check for the world save. Before the session starts.
func add_keep_check(check: Callable) -> void:
	keep_checks.append(check)


func _physics_step(_delta: float) -> void:
	if session.time != null:
		scheduler.advance_to(session.time.now_minutes(), max_ticks_per_frame)
	if world.pending_outcomes() > 0:
		outcomes_noted.emit(world.take_outcomes())


func _close() -> void:
	scheduler = null
	world = null
