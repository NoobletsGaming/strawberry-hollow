extends "res://tests/test_hollow_rain_album.gd"
## From a paper boat on the stream to the two prints. The old page is
## compared byte for byte, including after changing flowers on the new one.
const PRINT_CODE := "rain:garden:1111:0000"


func _printed(want: bool) -> bool:
	scene.thoughts.refresh()
	var cards: Array = scene.thoughts.model().memories.filter(
		func(row): return row.id == "glen_kept_rain_garden")
	return _check(cards.size() == int(want) and (not want or cards[0].code == PRINT_CODE),
		"Only the first pair makes a page, present = %s" % want)


func _visit() -> bool:
	if not await super._visit() or not _printed(false):
		return false
	if not _check(not _garden().has("rain_garden") and _rain().wet == [6,6] and _rain().turn == 0,
			"The old home has water in both channels and no invented flowers"):
		return false
	for side in 2:
		var code := "1111" if side == 0 else "0000"
		if not _check(glen._commit("sill_sow",side,[0,code]), "Tuck %s into the bank" % code):
			return false
	if not _rain().full and not _check(glen._commit("rain_bowl",0), "Fill the leaf"):
		return false
	if not _check(glen._commit("rain_tip",0) and _rain().wet == [6,6], "The overflow waters both plants"):
		return false
	var dawn := int(clock.day) * 1440 + 6 * 60
	if clock.world_minutes + 8. >= dawn + 9 * 60:
		dawn += 1440
	clock.advance_minutes(maxf(8., dawn + 10. - clock.world_minutes))
	await _beat(.35)
	if not _check(glen._commit("sill_print",0,[1,"hum"]), "First print") or not _printed(false):
		return false
	if not _check(scene.album.slots.manual(3,"One flower"), "Save before the second print"):
		return false
	if not _check(glen._commit("sill_print",1,[1,"look"]), "Second print") or not _printed(true):
		return false
	if _garden().brush == "1111" and not _check(glen._commit("sill_pollen",1,[1,"look","1111"])
			and _garden().brush == "0000", "Change an already full brush on the opposite bank"):
		return false
	if not _check(glen._commit("sill_pollen",0,[1,"hum",_garden().brush]) and _garden().brush == "1111",
			"Take one bank's pollen for the garden"):
		return false
	if not _check(scene.album.slots.manual(4,"Both banks"), "Save the complete pair with pollen"):
		return false
	for index in [3,2,4]:
		if not scene.album.slots.activate(index) or not await _reload() or not _printed(index == 4):
			return false
		if not _check(_garden().has("rain_garden") == (index != 2) and _drawings(3,true),
				"The original drawing and known places remain on page %d" % index):
			return false
	return _check(_garden().brush == "1111" and player._controls_enabled and not glen.busy()
		and FileAccess.get_file_as_string(scene.album.slots.path(1)) == during
		and FileAccess.get_file_as_string(scene.album.slots.path(2)) == at_home,
		"The new page can supply the original garden without rewriting the two early saves")
