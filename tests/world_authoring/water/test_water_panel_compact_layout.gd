extends "res://tests/sandboxed_test.gd"
## Verifies collapsed Water controls and footer clearance at desktop and touch sizes.

const SessionScene := preload("res://addons/sh_world_editor/sh_world_editor_session.tscn")
const WaterPanelScript := preload("res://features/world_editor/world_designer_water_panel.gd")

var _checks := 0
var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(844, 390)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var editor := SessionScene.instantiate() as ShWorldEditorSession
	viewport.add_child(editor)
	await process_frame

	var panel := WaterPanelScript.new() as WorldDesignerWaterPanel
	panel.call("_build_ui")
	var canvas := editor.get_node("CanvasLayer") as CanvasLayer
	canvas.add_child(panel)
	await process_frame
	await process_frame

	var tray := panel.get_node("WaterToolTray") as PanelContainer
	var controls := panel.find_child("WaterControls", true, false) as HBoxContainer
	var collapse_button := panel.get("_collapse_button") as Button
	var undo_button := editor.toolbar.undo_button as Control
	var exit_button := editor.toolbar.exit_button as Control
	_check(controls != null and collapse_button != null
		and undo_button != null and exit_button != null,
		"the Water tray and shell footer controls are mounted")
	if controls == null or collapse_button == null or undo_button == null \
			or exit_button == null:
		quit(1)
		return

	for size: Vector2i in [Vector2i(1280, 720), Vector2i(844, 390)]:
		viewport.size = size
		await process_frame
		await process_frame
		panel.call("_set_collapsed", true)
		await process_frame
		panel.call("_layout_controls")
		var collapsed_rect := tray.get_global_rect()
		var label := "%d×%d" % [size.x, size.y]
		_check(not controls.visible and not controls.is_visible_in_tree(),
			"%s collapsed Water hides Operation and Level step controls" % label)
		_check(tray.size.y <= 68.0
			and not collapsed_rect.intersects(undo_button.get_global_rect())
			and not collapsed_rect.intersects(exit_button.get_global_rect()),
			"%s measured compact tray clears Undo and Exit (tray %s, undo %s, exit %s)"
			% [label, collapsed_rect, undo_button.get_global_rect(),
				exit_button.get_global_rect()])
		_check(collapse_button.text == "Water ▸",
			"%s collapse button reflects its live state" % label)

		panel.call("_set_collapsed", false)
		await process_frame
		panel.call("_layout_controls")
		var expanded_rect := tray.get_global_rect()
		_check(controls.is_visible_in_tree()
			and not expanded_rect.intersects(undo_button.get_global_rect())
			and not expanded_rect.intersects(exit_button.get_global_rect()),
			"%s expanded Water controls stay above Undo and Exit (tray %s)"
			% [label, expanded_rect])

	panel.queue_free()
	editor.close(&"test_complete")
	viewport.queue_free()
	await process_frame
	print("Water panel compact layout: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures else 0)


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if condition:
		print("[PASS] ", message)
	else:
		_failures += 1
		printerr("[FAIL] ", message)
