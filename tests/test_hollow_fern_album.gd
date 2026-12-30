extends "res://tests/test_glen_bank_walk.gd"
## Start at the restored wheel, walk both directions and switch between
## two real album pages. The high bank cannot use a meadow floor clamp.
const PLACE := preload("res://features/hollow/album/place.gd")

func _visit() -> bool:
	if not await _settle():
		return false
	if not _check(scene.album.slots.manual(1,"By the wheel"),"Save beneath the hill"):
		return false
	var lower: Vector3 = path.local_feet
	if not await _trail(HILL):
		return false
	var above: Vector3 = path.local_feet
	var view: float = player._camera_yaw
	var slot = scene.album.slots
	if not _check(above.y>4.5 and PLACE.where(PLACE.describe(scene))=="Fern Bank" and slot.manual(2,"Up by the pools"),
			"Name a bookmark on the high bank"):
		print(above, slot.problem, scene.album.problem)
		return false
	var original := FileAccess.get_file_as_string(slot.path(2))
	if not _check(slot.activate(1),"Select lower page") or not await _reload():
		return false
	if not _check(path.local_feet.distance_to(lower)<.17 and glen.record.state.restoration>=2,"Wheel and route are still restored"):
		print("FEET ",path.local_feet," vs ",lower)
		return false
	if not _check(scene.album.slots.activate(2),"Return to the fern shelf") or not await _reload():
		return false
	if not _check(path.local_feet.distance_to(above)<.17 and absf(angle_difference(view,player._camera_yaw))<.02 \
		and FileAccess.get_file_as_string(scene.album.slots.path(2))==original,"Return to the same viewpoint with the original page intact"):
		print("FEET ",path.local_feet," vs ",above," LOOK ",player._camera_yaw," vs ",view)
		return false
	var steps: Array = HILL.duplicate()
	steps.reverse()
	return await _trail(steps)
