class_name FootprintMaker
extends Node
## Put this on anything that walks to have it leave footprints. Whoever owns
## the feet reports them: `plant()` when a foot lands, `hold()` while a loaded
## foot stands still (moss stays pressed), `release()` when it lifts, and
## `reset()` on a respawn. The level's `FootprintService` finds the maker and
## turns each contact into a print on the `FootprintSurface` under it. A maker
## outside a level with that service, or over a surface that takes no prints,
## leaves nothing.
##
##     var maker := FootprintMaker.new()
##     walker.add_child(maker)
##     maker.plant(&"foot_l", sole, normal, heading, floor_body.get_rid())

const SIDES: Array[StringName] = [&"foot_l", &"foot_r"]

## Print depth relative to the surface's own (a heavier walker sinks deeper).
@export var depth_scale := 1.0

## The level's service, set when it finds this maker; null leaves no prints.
var service: FootprintService

var _held := PackedVector3Array([Vector3.INF, Vector3.INF])


static func side_index(side: StringName) -> int:
	return 0 if side == SIDES[0] else 1


## A foot lands at `position` on the body with `support_rid`.
func plant(side: StringName, position: Vector3, normal: Vector3, forward: Vector3, support_rid: RID) -> void:
	if service != null and is_instance_valid(service):
		service.plant(self, side, position, normal, forward, support_rid)


## A loaded foot stands at `position`. Returns whether the surface there keeps
## a press under it (only moss does); the press lasts until `release()`.
func hold(side: StringName, position: Vector3, forward: Vector3, support_rid: RID) -> bool:
	if service == null or not is_instance_valid(service):
		return false
	return service.hold(self, side, position, forward, support_rid)


func release(side: StringName) -> void:
	if not _held[side_index(side)].is_finite():
		return
	_held[side_index(side)] = Vector3.INF
	if service != null and is_instance_valid(service):
		service.release(self, side)


## Where this foot holds a press, or `Vector3.INF`.
func held_at(side: StringName) -> Vector3:
	return _held[side_index(side)]


## A respawn: every print in the level goes, as today's single runner expects.
func reset() -> void:
	_held.fill(Vector3.INF)
	if service != null and is_instance_valid(service):
		service.clear()


## Called by the service when a surface takes or drops a press.
func set_held(side: StringName, position: Vector3) -> void:
	_held[side_index(side)] = position
