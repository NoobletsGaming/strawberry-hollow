extends "res://tests/test_glen_river_walk.gd"
## The surface for a footstep follows the occupied page even before a mesh
## has been built. No effect should be triggered on a hidden deck.

func _marks(timber: bool,living: bool) -> bool:
	for i in 2:
		var z := float(MAP.BRIDGE_Z[i])
		var x := MAP.stream_x(z)
		var tag: StringName = (&"timber" if timber else &"water") if i == 0 else (&"living" if living else &"water")
		for sign_x in [-1.0,0.0,1.0]:
			if not _check(glen.floor_tag(x+sign_x*.39,z) == tag,"Walk over "+str(tag)):
				return false
		if not _check(glen.floor_tag(x+3.6,z) == (&"soil" if timber or living else &"") \
				and glen.floor_tag(x-3.6,z) == &"soil","Ground ends before the water on both banks"):
			return false
	return true

func _visit() -> bool:
	if not await _settle():
		return false
	var corner = glen.colours.bank
	if not _check(not is_instance_valid(corner.samples) or corner.is_ancestor_of(corner.samples),
			"An unvisited reach leaves no ribbon node without a parent"):
		return false
	if not _check(glen.floor_tag(NAN,-35.4) == &"" and glen.floor_tag(28.1,-36.9) == &"" \
			and glen.floor_tag(39.7,-34.1) == &"soil" and glen.floor_tag(35.6,-35.4) == &"water" \
			and glen.floor_tag(52.05,-35.35) == &"water" and glen.floor_tag(68.3,-35.35) == &"soil","Known garden, puddle, pool, lip and host boundaries"):
		return false
	if not _marks(false,false):
		return false
	path.at_mark(DRIFT.stance().origin,-PI*.55)
	await _wait(.45)
	if not _check(is_instance_valid(corner.samples) and corner.is_ancestor_of(corner.samples),
			"Approaching the Reach installs one owned ribbon rack"):
		return false
	if not _check(glen._commit("lift_board") and glen._commit("build_crossing",-1,"drift"),"Finish only the walk"):
		return false
	if not _marks(true,false):
		return false
	if not _check(glen._commit("meet_cress") and glen._commit("grow_crossing",-1,"1111"),"Grow the planted bank"):
		return false
	if not _marks(true,true) or not glen.flush() or not await _reload():
		return false
	return _marks(true,true)
