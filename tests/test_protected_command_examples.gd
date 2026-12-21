extends "res://tests/sandboxed_test.gd"

## Check the verification guides and their linked fixture command comments.
## Run via tests/run_all.gd with --only test_protected_command_examples.

const GUIDES := [
	"res://docs/references/actor-state-machines.md",
	"res://docs/references/desktop-mobile-verification.md",
	"res://docs/references/sh-fsm-integration.md",
	"res://docs/references/world-authoring-and-editor.md",
	"res://docs/references/world-streaming-and-time.md",
	"res://addons/sh_fsm/tests/test_sh_fsm_portability.gd",
	"res://addons/sh_fsm/tests/examples/timed_gate.gd",
	"res://addons/sh_fsm/tests/examples/two_workers.gd",
	"res://addons/sh_fsm/tests/benchmark_fsm.gd",
	"res://tests/test_world_chunk_streaming.gd",
	"res://tests/test_menu_level_flow.gd",
	"res://tests/test_manual_expressions.gd",
	"res://tests/test_expression_interruptions.gd",
	"res://tools/generate_journal_map.gd",
]

const SKILLS_ROOT := "res://.agents/skills"
const ACT_I_GUIDE := "res://docs/references/act-i-production.md"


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
	_check_act_i_guidance(errors)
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


func _check_act_i_guidance(errors: PackedStringArray) -> void:
	var paths := PackedStringArray([ACT_I_GUIDE])
	for directory in DirAccess.get_directories_at(SKILLS_ROOT):
		if directory.begins_with("chibi-"):
			paths.append(SKILLS_ROOT.path_join(directory).path_join("SKILL.md"))
	if paths.size() < 2:
		errors.append("No Chibi skills found")
	for path in paths:
		if not FileAccess.file_exists(path):
			errors.append("Missing guidance: " + path)
			continue
		var contents := FileAccess.get_file_as_string(path)
		for target in _missing_local_links(path, contents):
			errors.append("Broken link in %s: %s" % [path, target])
		if path == ACT_I_GUIDE:
			for error in _height_errors(contents):
				errors.append(error)
	# Verify the checks reject a stale link and an incorrect height.
	if _missing_local_links(ACT_I_GUIDE, "[missing](absent-audit-file.md)").is_empty():
		errors.append("Broken link escaped detection")
	if _height_errors("Pip 5 cm and Chibi 4 cm").is_empty():
		errors.append("Incorrect heights escaped detection")
	if not _height_errors("Pip 4 cm and Chibi 5 cm").is_empty():
		errors.append("Approved heights rejected")


func _missing_local_links(path: String, contents: String) -> PackedStringArray:
	var pattern := RegEx.new()
	pattern.compile("\\]\\(([^)]+)\\)")
	var missing := PackedStringArray()
	for match_result in pattern.search_all(contents):
		var target := match_result.get_string(1).strip_edges()
		if target.contains("://") or target.begins_with("#") or target.begins_with("mailto:"):
			continue
		var relative := target.get_slice("#", 0).get_slice("?", 0).uri_decode()
		var resolved := path.get_base_dir().path_join(relative).simplify_path()
		if not FileAccess.file_exists(resolved) and not DirAccess.dir_exists_absolute(resolved):
			missing.append(target)
	return missing


func _height_errors(contents: String) -> PackedStringArray:
	var errors := PackedStringArray()
	var pattern := RegEx.new()
	pattern.compile("(?i)\\b(Pip|Chibi)\\s+([0-9]+(?:\\.[0-9]+)?)\\s*cm\\b")
	var seen := {}
	for match_result in pattern.search_all(contents):
		var character := match_result.get_string(1).to_lower()
		var height := match_result.get_string(2).to_float()
		var expected := 4.0 if character == "pip" else 5.0
		seen[character] = true
		if not is_equal_approx(height, expected):
			errors.append("Incorrect %s height: %s cm" % [character, height])
	for character in ["pip", "chibi"]:
		if not seen.has(character):
			errors.append("Missing approved height for " + character)
	return errors
