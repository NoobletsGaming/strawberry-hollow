extends "res://tests/test_glen_ferry_visit.gd"
## Only the approaches are staged. Use the same gifts, knot, roots,
## controls, elapsed minutes and planting contacts as the ordinary visit.
const STOPS := {"glen_reed_cups":"nursery","glen_reed_east":"landing_far","glen_reed_west":"landing_home"}
var halfway := ""
var on_bank := ""
var elapsed_aboard := 0.
var minute_aboard := 0.


func _postcard(_name:String) -> void:
	pass


func _notes(west:bool,met:bool) -> bool:
	var prompt=scene.thoughts
	prompt.refresh()
	var marks: Array=prompt.field.model(prompt.list,prompt.current).marks
	for id:String in STOPS:
		var known:bool=id!="glen_reed_west" or west
		var signs:=marks.filter(func(row):return row.id==id)
		if not _check(signs.size()==int(known) and (not known or
				(signs[0].kind==STOPS[id] and signs[0].stage=="visited")),
				"Only a visited landing gets its own picture at %s"%id):return false
	var memories:Array=prompt.model().memories
	var drawings:=memories.filter(func(entry):return entry.id=="glen_kept_ferry")
	return _check(drawings.size()==int(met) and (not met or drawings[0].code.begins_with("ferry:")),
			"No drawing before the six feet touch, then exactly one")


func _resume_voyage(here:float) -> bool:
	if not _notes(false,false):return false
	elapsed_aboard=here
	minute_aboard=clock.world_minutes
	if not _check(scene.album.slots.manual(1,"Two pots on the water"),"Turn a page in mid-crossing"):return false
	halfway=FileAccess.get_file_as_string(scene.album.slots.path(1))
	if not scene.album.slots.activate(1) or not await _reload():return false
	await _beat(.24)
	if not _drifting():return false
	var sound=day.route.sounds
	if not _check(sound.river_weight<.001,"No echo of the low runnel at the nursery"):return false
	await _postcard("heading-home")
	return true


func _drifting() -> bool:
	if not _check(absf(glen.ferry.t-elapsed_aboard)<.002 and path.local_feet.distance_to(SHORE.mark(0))<.33
			and is_equal_approx(clock.world_minutes,minute_aboard) and _ferry().aboard.size()==2
			and _ferry().aboard[0].tag==first_tag and _ferry().aboard[1].tag==second_tag
			and F.waiting(_garden())=="" and not _garden().lines.has("1101"),
			"Two tagged cuttings on the same ripple and no extra seed"):return false
	return _check(FileAccess.get_file_as_string(scene.album.slots.path(1))==halfway,"Unchanged original page")


func _visit() -> bool:
	if not await super._visit():return false
	if not _notes(true,true) or not _check(scene.album.slots.manual(2,"The new bell"),"Save both beds and the little visitor"):return false
	on_bank=FileAccess.get_file_as_string(scene.album.slots.path(2))
	await _postcard("planted")
	if not scene.album.slots.activate(1) or not await _reload():return false
	await _beat(.25)
	if not _notes(false,false) or not _drifting():return false
	if not _check(_garden().beds[1].is_empty() and _garden().beds[2].is_empty(),"A cutting cannot be in the earth and on the river"):return false
	if not scene.album.slots.activate(2) or not await _reload():return false
	await _beat(.32)
	return _notes(true,true) and _check(FileAccess.get_file_as_string(scene.album.slots.path(2))==on_bank
		and _ferry().aboard.is_empty() and _ferry().tray.is_empty() and _garden().lines.has("1101")
		and _garden().beds[1].tag==first_tag and _garden().beds[2].tag==second_tag
		and player._controls_enabled and day.immersion!=null,"The later page keeps the roots and the pressed flower")
