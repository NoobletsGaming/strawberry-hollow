extends "res://tests/test_glen_ink_visit.gd"
## Follow the live compass from the bilberry to the press and all the way
## around it. No staging after the approach to the first bush.

func _walk_to(kind: String) -> bool:
	if not await _follow(CORNER.mark(kind),.27):
		return false
	var hit: Dictionary = glen._at(path.local_feet)
	return _check(hit.place == kind and not glen.entries.is_empty() and player._controls_enabled,
			"Walk right up to %s at %s, found %s" % [kind,path.local_feet,hit.place])

func _visit() -> bool:
	if not await _settle():
		return false
	await _ready_at(glen.LAND.resident(),-PI*.72)
	if not await _walk_to("bilberry"):
		return false
	if not _check(glen._commit("gather_sprig",-1,"bilberry") and glen._commit("meet_cress") \
			and glen._commit("grow_crossing",-1,"1111"),"Carry a sample across the living bridge"):
		return false
	await _wait(.20)
	if not await _walk_to("marigold"):
		return false
	if not _check(glen.record.state.dyes.found < 0 and not glen.pins().any(func(n: Dictionary):return n.id == "glen_dye_press"),
			"The press is still out of sight"):
		return false
	if not await _walk_to("dye_press"):
		return false
	if not _check(glen.record.state.dyes.found >= 0 and glen._current.verb == "dye_ribbon",
			"Walking to the bench offers my sprig"):
		return false
	if not await _wet("bilberry"):
		return false
	if not await _walk_to("lilac") or not await _follow(MAP.plot_pose(1).origin,.36):
		return false
	if not await _walk_to("dye_press") or not await _walk_to("marigold"):
		return false
	return await _walk_to("bilberry")
