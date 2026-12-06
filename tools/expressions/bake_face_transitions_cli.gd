extends SceneTree

const BAKER_SCRIPT_PATH := "res://tools/expressions/expression_transition_baker.gd"


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var baker_script := load(BAKER_SCRIPT_PATH) as Script
	if baker_script == null:
		printerr("Could not load the face transition baker.")
		quit(1)
		return
	var baker: Object = baker_script.new()
	var output_path := "res://features/runner/expressions/face/baked_transitions.res"
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--output="):
			output_path = argument.trim_prefix("--output=")
	var error: Error = baker.call("bake", root, output_path)
	if error != OK:
		printerr("Face transition baking failed: %s" % error_string(error))
		quit(1)
		return
	quit(0)
