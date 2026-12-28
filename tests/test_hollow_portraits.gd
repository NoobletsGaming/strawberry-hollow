extends "res://tests/sandboxed_test.gd"
## Every profile uses the shared Rooftop model without modifying its saved data.

const THUMB := preload("res://ui/menu/character/chibi_thumbnail.gd")
const EDITOR := preload("res://ui/menu/character/chibi_editor.gd")
const PICKER := preload("res://ui/menu/atlas/atlas_character_picker.gd")
const VISUAL := preload("res://features/character/chibi_visual.tscn")

class CardContext extends Control:
	var story_portraits := false

var faults := 0


func _initialize() -> void:
	call_deferred("_run")


func _expect(ok: bool, why: String) -> void:
	if not ok:
		faults += 1
		push_error("PORTRAITS " + why)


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
	_expect((hint != null) == story and not picker._error_label.visible, "Explain only this story's Chibi")
	if story and hint:
		_expect(hint.is_visible_in_tree() and "adventure" in hint.text and "Chibi" in hint.text, "Explain separate adventures")
		_expect(hint.position.y + hint.size.y <= picker._card_scroll.position.y, "Cards overlap the help")
		picker.show_error("Choose another name.")
		_expect(not hint.visible and picker._error_label.visible, "Help obscures a failure")
		picker.show_error("")
		_expect(hint.visible and not picker._error_label.visible, "Missing help after error")
	var button := picker.get_character_select_button("chibi")
	_expect(button != null, "Chibi card missing")
	if button != null:
		_expect(("adventure" in button.accessibility_description) == story, "Wrong character description")
		_expect(button.get_child(0).has_meta(THUMB.REQUEST), "Card did not request the shared visual")
	canvas.queue_free()
	await canvas.tree_exited


func _run() -> void:
	await _picker(false)
	await _picker(true)
	_expect(THUMB.VISUAL_SCENE == VISUAL and EDITOR.Thumbnail == THUMB, "Previews use different scenes")
	var model := THUMB.visual_model()
	_expect(model != null and model.scene_file_path == VISUAL.resource_path, "Missing Rooftop visual")
	if model == null:
		quit(1)
		return
	root.add_child(model)
	_expect(not model.find_children("*", "Skeleton3D", true, false).is_empty(), "Missing Rooftop skeleton")
	_expect(model.get_node_or_null("WardrobeAppearance") == null, "Legacy fitting attached")
	var target := TextureRect.new()
	root.add_child(target)
	var looks := [
		{"base": "chibi"},
		{"base": "jade"},
		{"base": "shaun"},
		{"base": "jade", "styles": {"hair": "shaun", "face": "chibi"}, "colors": {"hair": "#33809b"}},
	]
	var original := looks.duplicate(true)
	var request := ""
	for look: Dictionary in looks:
		THUMB.load_into(target, look, true)
		var current := str(target.get_meta(THUMB.REQUEST, ""))
		_expect(not current.is_empty() and VISUAL.resource_path in current, "Missing shared portrait request")
		if request.is_empty():
			request = current
		_expect(current == request, "A legacy look selected a different model")
		await process_frame
	_expect(looks == original, "Rendering edited saved looks")
	for path: String in [
		"res://ui/menu/character/chibi_thumbnail.gd",
		"res://ui/menu/character/chibi_editor.gd",
		"res://features/network/session_lan/lan_avatar.gd",
	]:
		var source := FileAccess.get_file_as_string(path)
		_expect(not source.contains("Wardrobe.apply") and not source.contains("portrait_rig"), "Legacy fitting in " + path)
	target.queue_free()
	model.queue_free()
	await model.tree_exited
	print("HOLLOW_PORTRAITS ", "FAIL" if faults > 0 else "PASS")
	quit(1 if faults > 0 else 0)
