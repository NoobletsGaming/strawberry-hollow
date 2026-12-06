@tool
extends EditorScript

const BAKER_SCRIPT_PATH := "res://tools/expressions/expression_transition_baker.gd"


func _run() -> void:
	var baker_script := load(BAKER_SCRIPT_PATH) as Script
	if baker_script == null:
		push_error("Could not load the face transition baker.")
		return
	var editor_tree := EditorInterface.get_base_control().get_tree()
	var baker: Object = baker_script.new()
	var error: Error = baker.call("bake", editor_tree.root)
	if error != OK:
		push_error("Face transition baking failed: %s" % error_string(error))
