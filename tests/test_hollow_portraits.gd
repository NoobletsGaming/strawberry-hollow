extends "res://tests/sandboxed_test.gd"
## Every slot must fit the original rig. The production runner remains independent.
const CLOTHES := preload("res://features/runner/appearance/runner_appearance.gd")
const THUMB := preload("res://ui/menu/character/chibi_thumbnail.gd")
const EDITOR := preload("res://ui/menu/character/chibi_editor.gd")
const PLAYER := preload("res://assets/characters/chibi_runner.glb")
const FIT := "res://assets/hollow/wardrobe/portrait_rig.glb"
const PICKER := preload("res://ui/menu/atlas/atlas_character_picker.gd")
class CardContext extends Control:
	var story_portraits := false

var faults := 0


func _initialize() -> void:
	call_deferred("_run")


func _expect(ok: bool, why: String) -> void:
	if not ok:
		faults += 1
		push_error("PORTRAITS " + why)


func _rig(model: Node) -> Skeleton3D:
	return model.find_children("*","Skeleton3D",true,false)[0] as Skeleton3D


func _picker(story: bool) -> void:
	var canvas := Control.new()
	root.add_child(canvas)
	var card := CardContext.new()
	card.name = "Postcard"
	card.story_portraits = story
	canvas.add_child(card)
	var flow := Control.new()
	canvas.add_child(flow)
	var picker := PICKER.new()
	picker.configure([])
	flow.add_child(picker)
	await process_frame
	var hint := picker._story_hint
	_expect((hint!=null)==story and not picker._error_label.visible,"Explain only this story's portrait")
	if story and hint:
		_expect(hint.is_visible_in_tree() and "adventure" in hint.text and "Chibi" in hint.text,"Explain separate adventures")
		_expect(hint.position.y+hint.size.y<=picker._card_scroll.position.y,"Cards overlap the help")
		picker.show_error("Choose another name.")
		_expect(not hint.visible and picker._error_label.visible,"Help obscures a failure")
		picker.show_error("")
		_expect(hint.visible and not picker._error_label.visible,"Missing help after error")
	if picker._selection_by_id.has("chibi"):
		var button: Button = picker._selection_by_id["chibi"]
		_expect(("adventure" in button.accessibility_description)==story,"Wrong character description")
	else:
		_expect(false,"First portrait missing")
	canvas.queue_free()
	await canvas.tree_exited


func _run() -> void:
	await _picker(false)
	await _picker(true)
	_expect(EDITOR.Thumbnail == THUMB and THUMB.FITTING_MODEL == FIT \
			and THUMB.FITTING_MODEL != PLAYER.resource_path, "Fitting and runner scenes are crossed")
	var player := PLAYER.instantiate()
	var model := THUMB.fitting_model()
	_expect(model != null and model.scene_file_path == FIT, "The fitting room needs the matching original rig")
	if model == null:
		player.free()
		quit(1)
		return
	var person := _rig(player)
	var rig := _rig(model)
	_expect(person.get_bone_count() == 64 and rig.get_bone_count() == 35, "Check the correct imported skeletons")
	var motion := model.find_children("*","AnimationPlayer",true,false)[0] as AnimationPlayer
	_expect(motion.has_animation("Anim_Chibi_Idle"), "The wardrobe lost its idle pose")
	root.add_child(model)
	var looks := [{"base":"chibi"},{"base":"jade"},{"base":"shaun"},
		{"base":"jade","styles":{"hair":"shaun","face":"chibi"},"colors":{"hair":"#33809b"}}]
	var source := looks.duplicate(true)
	for row: Dictionary in looks:
		var expected := CLOTHES.resolve_look(CLOTHES.load_catalog(),row.base,row.get("styles",{}))
		var fitted := CLOTHES.apply(model,rig,row.base,row.get("styles",{}),row.get("colors",{}))
		_expect(fitted != null,"Bundle did not fit " + str(row))
		if not fitted:
			continue
		var slots := {}
		for part: MeshInstance3D in fitted.get_children():
			var key: String = part.get_meta("wardrobe_slot")
			slots[key] = part.get_meta("wardrobe_style")
			_expect(part.get_node(part.skeleton) == rig and part.skin != null and part.mesh != null, "Unbound part " + key)
			_expect(part.visible == (expected[key] != "hidden"), "Unexpected visibility on " + key)
			for i in part.skin.get_bind_count():
				var bone := part.skin.get_bind_bone(i)
				_expect(bone >= 0 and bone < rig.get_bone_count() and rig.get_bone_name(bone) == part.skin.get_bind_name(i),
					"Unmapped bind in " + key)
		for key: String in CLOTHES.SLOTS:
			_expect(slots.get(key,"none") == expected[key],"Missing or stale " + key)
		await process_frame
	_expect(looks == source, "Rendering edited a saved look")
	player.free()
	model.queue_free()
	await model.tree_exited
	await process_frame
	print("HOLLOW_PORTRAITS ", "FAIL" if faults > 0 else "PASS")
	quit(1 if faults > 0 else 0)
