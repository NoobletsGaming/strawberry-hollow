extends "res://tests/sandboxed_test.gd"
## Gear is a read-only story leaf. The portrait uses the actual outfit parts
## and the page remains navigable on both book layouts.

const MODEL := preload("res://features/hollow/book/wardrobe/model.gd")
const PAGE := preload("res://features/hollow/book/wardrobe/page.gd")
const OUTFIT := preload("res://features/act_opening/chibi_outfit.gd")
var failures := 0

class Gear extends RefCounted:
	var goggles_worn := true
	var _travel_shoes := []
	func has_item(id: StringName) -> bool:
		return id in [&"trainers", &"scarf"]

class Opening extends Node:
	var gear := Gear.new()
	var map_taken := true
	var hollow: Node

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, detail: String) -> void:
	if ok:
		print("PASS: ", detail)
	else:
		failures += 1
		printerr("FAIL: ", detail)

func _run() -> void:
	var opening := Opening.new()
	root.add_child(opening)
	var basic := MODEL.capture(opening)
	_check(basic.wear.trainers and basic.wear.scarf and basic.wear.goggles,
		"Capture reads the actual dressing state")
	_check(basic.entries.size() == 7 and basic.entries[-1].id == &"map",
		"The folded map appears only when taken")
	opening.map_taken = false
	_check(MODEL.capture(opening).entries.size() == 6, "An untaken map is absent")
	var model := MODEL.build({"trainers": true, "scarf": true, "goggles": true, "map": true,
		"seeds": 3, "reeds": 1, "held": &"can"})
	_check(model.entries.size() == 10 and model.entries[-3].id == &"seeds" and model.entries[-3].count == 3,
		"Carried quantities and the current tool have separate entries")
	var early := MODEL.build({"travel_shoes": true})
	_check(early.entries.size() == 4 and early.entries[-1].id == &"travel_shoes"
		and not early.wear.scarf and not early.wear.goggles, "Undressed Chibi does not receive adventure gear")
	var host := Control.new()
	root.add_child(host)
	var tab := Button.new()
	var next := Button.new()
	var resume := Button.new()
	for button in [tab, next, resume]:
		host.add_child(button)
	var page := PAGE.new()
	page.size = Vector2(1280, 720)
	host.add_child(page)
	page.present(model)
	page.wire_bookmarks(tab, next, resume)
	await process_frame
	_check(page._portrait.visible and page._rows[5].visible and page._turn.visible,
		"Wearing shows all six pieces on the native portrait")
	_check(not page._portrait._parts[OUTFIT.TRAINERS].is_empty() and not page._portrait._parts[OUTFIT.SCARF].is_empty()
		and not page._portrait._parts[OUTFIT.GOGGLES].is_empty(), "The portrait uses native outfit meshes")
	_check(tab.get_node_or_null(tab.focus_neighbor_bottom) == page._tabs[0], "Gear receives focus from the book tab")
	page._rows[4].pressed.emit()
	_check(page._detail.text == "Peach scarf", "Selecting a garment opens its description")
	page._turn.pressed.emit()
	_check(page._back and page._turn.text == "Face front", "The portrait can be turned without changing equipment")
	page._tabs[1].pressed.emit()
	_check(not page._portrait.visible and page._study.visible and page._detail.text == "Mum’s folded map",
		"Carried things show a pencil study")
	page._rows[1].pressed.emit()
	_check(page._study.item == &"seeds" and page._rows[1].text.contains("3"), "Seed count is shown on the selected entry")
	page._tabs[2].pressed.emit()
	_check(page._detail.text == "Watering can" and page._study.item == &"can", "The current hand tool is shown")
	page.present(MODEL.build({}))
	_check(page._empty.visible and not page._study.visible, "Empty hands have an explanation")
	page.size = Vector2(923, 426)
	page._tabs[0].pressed.emit()
	await process_frame
	_check(page._rows[0].visible and page._turn.visible and page._turn.position.y < 300,
		"The compact book keeps its portrait and controls on the page")
	host.queue_free()
	opening.queue_free()
	await process_frame
	print("HOLLOW WARDROBE ", "PASS" if failures == 0 else "FAIL", " failures=", failures)
	quit(0 if failures == 0 else 1)
