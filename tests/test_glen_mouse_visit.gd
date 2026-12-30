extends "res://tests/test_glen_walk.gd"
## Use the actual leaf, hands, buttons and world clock, including a
## cancellation during each direction of the exchange.
const N := preload("res://features/hollow/glen/nest.gd")

func _snap(_label: String) -> void:
	pass

func _step(count: int) -> void:
	for i in count:
		scene.advance(.05)
	await process_frame

func _front() -> bool:
	path.at_mark(Vector3(42.15,2.24,-39.92),0)
	await _wait(.53)
	return _check(glen.zone == "mouse-" and glen.hedge.visible,"She is really here")

func _watch() -> bool:
	if not await _choose("mouse"):
		return false
	await _step(23)
	return _check(glen.mode == "mouse" and glen.record.state.nest.met >= 0 and glen.card.armed,"We stayed still together")

func _visit() -> bool:
	if not _fixture() or not await _reload():
		return false
	glen.use_shared_sky(true)
	if not _check(not glen.land.get_node("SkyBeyondTheGrove").visible,"Only the shared sky is visible"):
		return false
	glen.use_shared_sky(false)
	if not _check(glen.land.get_node("SkyBeyondTheGrove").visible,"An independent adventure can keep its local sky"):
		return false
	path.at_mark(Vector3(39.7,2.24,-34.2),.1)
	await _wait(.51)
	if not _check(not glen.hedge.visible and not glen.hedge._loaded,"Leave room for a new arrival"):
		return false
	if not glen._commit("plant",2,"0000") or not await _front():
		return false
	await _snap("first")
	if not _check(glen.record.state.nest.met < 0 and glen.keepsakes().is_empty(),"Passing nearby does not record a meeting") or not await _watch():
		return false
	await _snap("hello")
	_tap(KEY_E)
	await _step(13)
	await _snap("offer")
	_tap(KEY_Q)
	await _wait(.47)
	if not _check(not glen.busy() and not N.pending(glen.record.state),"Walking away before contact leaves the seed on my side"):
		return false
	if not await _watch():
		return false
	_tap(KEY_E)
	await _step(15)
	await _snap("take")
	await _step(21)
	await _snap("paws")
	if not _check(N.pending(glen.record.state) and glen.hedge.mouse.has_seed(),"A complete reaching gesture transferred a real seed"):
		return false
	var line: String = glen.record.state.nest.gift
	_tap(KEY_Q)
	await _wait(.38)
	if not glen.flush() or not await _reload():
		return false
	clock.advance_minutes(N.WAIT+glen.G.DAY)
	if not await _front() or not _check(N.ready(glen.record.state) and glen.keepsakes().is_empty(),"A parcel waits through a missed day"):
		return false
	if not await _watch():
		return false
	await _snap("folded")
	_tap(KEY_E)
	await _step(14)
	await _snap("open")
	_tap(KEY_Q)
	await _wait(.40)
	if not _check(N.ready(glen.record.state) and glen.keepsakes().is_empty(),"An interrupted offer can be received later"):
		return false
	if not await _watch():
		return false
	_tap(KEY_E)
	await _step(20)
	await _snap("share")
	await _step(16)
	await _snap("gift")
	var album: Array = glen.keepsakes()
	if not _check(album.size() == 1 and album[0].code == "mouse:"+line and glen.record.state.selected == line \
			and not N.pending(glen.record.state) and glen.record.state.lines.has(line), "One seed to sow and one keepsake"):
		return false
	_tap(KEY_Q)
	await _wait(.45)
	if not glen.flush() or not await _reload() or not await _front():
		return false
	if not _check(glen.keepsakes() == album and not N.pending(glen.record.state) \
			and glen.record.state.nest.visits == 1 and player._controls_enabled,"Same friend, same packet, no duplicate parcel after reload"):
		return false
	path.at_mark(Vector3(40.40,2.24,-39.77),0)
	await _wait(.53)
	if not await _choose("case"):
		return false
	await _wait(.49)
	await _snap("case")
	if not _check(glen.hedge._keepsake.is_visible_in_tree() and glen.page.code == line,"Her keepsake is inside the lid with the right packet selected"):
		return false
	_tap(KEY_Q)
	await _wait(.69)
	return _check(not glen.hedge._keepsake.visible and not glen.busy(),"The lid closes with the keepsake tucked inside")
