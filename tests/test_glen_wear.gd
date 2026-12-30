extends "res://tests/test_glen_walk.gd"
## The gate has no wardrobe change when the host offers a walking window.
## Close the window during other actions without committing a second bundle.

func _snap(_label: String) -> void:
	pass

func _visible() -> bool:
	var c = glen.cottage
	return c.bag.is_visible_in_tree() and c.bundle.is_visible_in_tree() and c.hands.active

func _stowed() -> bool:
	var c = glen.cottage
	return not c.bag.visible and not c.bundle.visible and (c.hands == null or not c.hands.active)

func _visit() -> bool:
	if not _fixture() or not await _reload():
		return false
	path.at_mark(Vector3(35.01,2.24,-35.4),-PI/2.0)
	await _wait(.60)
	if not glen._commit("gather_patch",1) or not glen._commit("gather_patch",2):
		return false
	await _wait(.38)
	if not _check(_visible(),"Arms full near the orchard"):
		return false
	glen.set_wearable_window(true)
	if not await _walk([Vector2(32.08,35.40),Vector2(30.5,35.40),Vector2(29.3,35.40)]):
		return false
	await _snap("village")
	if not _check(_visible() and glen.cottage.hands.grip_distance < .059,"Same leaves on the other side"):
		return false
	var before: Dictionary = glen.record.state.house.duplicate(true)
	glen.set_wearable_window(false)
	if not _check(_stowed(),"Instant release to the host"):
		return false
	# Drive the isolated handoff during the host veto.
	for i in 8:
		glen.advance(.055)
	await _snap("free")
	if not _check(_stowed() and glen.record.state.house == before,"A story can take the hands without taking supplies"):
		return false
	glen.set_wearable_window(true)
	await _wait(.38)
	if not _check(_visible() and glen.flush(),"The walk resumes where it stopped"):
		return false
	if not await _reload():
		return false
	path.at_mark(Vector3(29.3,2.24,-35.4),PI*.5)
	await _wait(.62)
	glen.set_wearable_window(false)
	if not _check(_stowed() and glen.record.state.house == before,"A private reload keeps carry data"):
		return false
	glen.set_wearable_window(true)
	await _wait(.45)
	await _snap("from_home")
	if not _check(_visible(),"Rig and binding restored from the west"):
		return false
	if not await _walk([Vector2(30.65,35.40),Vector2(32.65,35.4),Vector2(34.70,35.4)]):
		return false
	await _snap("return")
	return _check(_visible() and glen.record.state.house == before,"One bundle and one pouch return")
