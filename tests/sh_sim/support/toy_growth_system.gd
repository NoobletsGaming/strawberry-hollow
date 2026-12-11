extends SimSystem

## A stand-in growth rule for the core's tests; real plant rules belong to
## features/ecology. Reads and writes `growth.progress`. Every tick, plus a
## small seeded wobble so the tests also prove the generator is deterministic.
## Knows nothing about what an entity is: anything with `growth` grows.

const RATE_PER_MINUTE := 0.01


func needs() -> Array[StringName]:
	return [&"growth"]


func phase() -> int:
	return SimScheduler.Phase.PLANTS


func step(world: SimWorld, elapsed_minutes: float, ids: PackedInt64Array) -> void:
	for id in ids:
		var progress: float = world.get_field(id, &"growth", &"progress", 0.0)
		var wobble := world.rng().randf_range(0.0, 0.001)
		world.set_field(id, &"growth", &"progress", progress + RATE_PER_MINUTE * elapsed_minutes + wobble)
