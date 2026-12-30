extends "res://tests/test_glen_cottage_walk.gd"
## Keep the first location as a real album page. Move the bed and switch
## twice between the two versions, with the same roof, patch stocks and dye.
const WHERE := preload("res://features/hollow/album/place.gd")
var by_wheel := Vector3.ZERO
var _ready_at_wheel := false

func _snap(label: String) -> void:
	if label=="finished":
		by_wheel=path.local_feet
		_ready_at_wheel=scene.album.slots.manual(1,"Where the wheel turns")
		if not _ready_at_wheel: print("NOTE ",scene.album.slots.problem)

func _visit() -> bool:
	if not await super._visit(): return false
	if not _check(_ready_at_wheel,"First page kept while the house was beside the wheel"): return false
	var original: Dictionary = S.M.choice(glen.record.state)
	var roots: Vector3 = path.local_feet
	var album = scene.album.slots
	var destination: Vector3 = S.PLOTS[0]
	# Simulate an older checkpoint at the foot of the newly placed wall.
	# The safe point is on the same plane, just outside the threshold.
	var best: Vector3=glen.safe_point(destination)
	if not _check(not WHERE.usable(destination,best) and WHERE.usable(best,glen.safe_point(best)),
			"The threshold wins even on level grass"): return false
	if not _check(album.manual(2,"Where the roots curl"),"Keep the new location and pocket seam"):
		print("NOTE ",album.problem)
		return false
	var first := FileAccess.get_file_as_string(album.path(1))
	var second := FileAccess.get_file_as_string(album.path(2))
	if not _check(album.activate(1),"Go back to the first cottage") or not await _reload(): return false
	if not _check(path.local_feet.distance_to(by_wheel)<.19 and glen.record.state.house.site==1 \
			and glen.record.state.house.pockets==0 and S.M.choice(glen.record.state)==original \
			and glen.cottage.solid.position.is_equal_approx(S.PLOTS[1]),"Return to the fitted house before sewing"):
		print(path.local_feet,by_wheel,glen.record.state.house)
		return false
	if not _check(scene.album.slots.activate(2),"Go back to the second cottage") or not await _reload(): return false
	if not _check(path.local_feet.distance_to(roots)<.19 and glen.record.state.house.site==0 \
			and path.local_feet.distance_to(destination)>.84 and glen.record.state.house.pockets==1 \
			and S.M.choice(glen.record.state)==original and glen.cottage.solid.position.is_equal_approx(destination),
			"The pocket seam, new doorway and route survive reopening"):
		print(path.local_feet,roots,glen.record.state.house)
		return false
	return _check(first==FileAccess.get_file_as_string(scene.album.slots.path(1)) \
		and second==FileAccess.get_file_as_string(scene.album.slots.path(2)),"Reading a page never rewrites its story")
