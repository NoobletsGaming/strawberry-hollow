extends "res://tests/sandboxed_test.gd"

## Check the verification guides and their linked fixture command comments.
## Run via tests/run_all.gd with --only test_protected_command_examples.

const GUIDES := [
	"res://docs/references/actor-state-machines.md",
	"res://docs/references/desktop-mobile-verification.md",
	"res://docs/references/sh-fsm-integration.md",
	"res://docs/references/world-authoring-and-editor.md",
	"res://docs/references/world-streaming-and-time.md",
	"res://tests/sh_fsm/test_sh_fsm_portability.gd",
	"res://tests/sh_fsm/examples/timed_gate.gd",
	"res://tests/sh_fsm/examples/two_workers.gd",
	"res://tests/sh_fsm/benchmark_fsm.gd",
	"res://tests/test_world_chunk_streaming.gd",
	"res://tests/test_menu_level_flow.gd",
	"res://tests/test_manual_expressions.gd",
	"res://tests/test_expression_interruptions.gd",
	"res://tools/generate_journal_map.gd",
]


func _initialize() -> void:
	var errors := PackedStringArray()
	for path: String in GUIDES:
		if not FileAccess.file_exists(path):
			errors.append("Missing guide: " + path)
			continue
		var lines := FileAccess.get_file_as_string(path).split("\n")
		for i in lines.size():
			if _unsafe_command(lines[i]):
				errors.append("%s:%d" % [path, i + 1])
	# Exercise the detector using both allowed and rejected commands.
	var prefix := "godot --headless --path . --script "
	if not _unsafe_command(prefix + "res://tests/test_example.gd"):
		errors.append("Direct test command escaped detection")
	if not _unsafe_command('"$GODOT" --headless --path . --script res://tests/test_example.gd'):
		errors.append("Quoted executable escaped detection")
	if _unsafe_command('"$GODOT" --headless --path . --script res://tests/run_all.gd -- --only test_example'):
		errors.append("Quoted runner command rejected")
	if _unsafe_command(prefix + "res://tests/run_all.gd -- --only test_example"):
		errors.append("Runner command rejected")
	if _unsafe_command(prefix + "res://tools/launch.gd -- -- --headless --script res://probe.gd"):
		errors.append("Launcher command rejected")
	print("test_protected_command_examples: %d guides, %d errors" % [GUIDES.size(), errors.size()])
	for error in errors:
		printerr("FAIL: " + error)
	quit(0 if errors.is_empty() else 1)


func _unsafe_command(line: String) -> bool:
	var text := line.to_lower()
	if not text.contains("--script res://"):
		return false
	return not text.contains("--script res://tests/run_all.gd") \
		and not text.contains("--script res://tools/launch.gd")
