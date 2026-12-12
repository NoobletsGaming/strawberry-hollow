extends SceneTree
## Guards the typed runner read view outside features/runner. Existing work
## that still needs commands, presentation, components or hierarchy is listed
## by exact file and member below; new direct reads must move to get_read_view().

const SOURCE_ROOTS := ["res://features/", "res://levels/", "res://ui/", "res://settings/"]
const RUNNER_ROOT := "res://features/runner/"
const CONTROLLER_SCRIPT := "res://features/runner/movement/parkour_controller.gd"
const WORLD_SKY_SCRIPT := "res://features/sky/world_sky.gd"
const READ_VIEW_MEMBERS := [
	"is_available", "get_world_position", "get_capsule_center_world",
	"is_grounded", "get_planar_speed", "get_movement_mode", "has_active_water",
]
const ALLOWED_CONTROLLER_REFERENCES := {
	"ui/menu/scripts/main_menu.gd": [CONTROLLER_SCRIPT],
	"levels/rooftop_gym/rooftop_parkour_gym.tscn": [CONTROLLER_SCRIPT],
}
const LEVEL_BINDING_ALIASES := {
	"levels/first_steps/scripts/first_steps_valley_controller.gd": "_runner",
	"levels/intro_home/intro_home.gd": "runner",
	"levels/nature_obstacle_course/nature_obstacle_course.gd": "runner",
	"levels/rooftop_gym/scripts/rooftop_gym_controller.gd": "_player",
}

## Keep exceptions scoped to a single source file and member. An entry remains
## optional: when its reader migrates, it can stay here without requiring that
## the old use still exists. Do not add whole-file or wildcard exceptions.
const LEGACY_ALLOWLIST := {
	"features/building/arrange_sign/arrange_sign.gd": ["global_position"],
	"features/building/view/build_view.gd": ["touch_hud"],
	"features/network/session_lan/lan_region_session.gd": [
		"camera_ctrl", "chibi_input", "get_map_character_marker", "global_transform",
		"hotbar", "inventory", "parent", "reset_for_respawn",
		"reset_physics_interpolation", "touch_hud",
	],
	"features/sky/debug/sky_preview.gd": ["chibi_input", "touch_hud"],
	"features/sky/world_sky.gd": ["camera_ctrl", "group:player"],
	"features/stations/balance_beam/scripts/parkour_balance_beam.gd": ["config", "try_enter_balance_beam"],
	"features/stations/balance_rope/scripts/balance_rope.gd": ["config", "try_enter_balance_rope"],
	"features/stations/line/scripts/parkour_line.gd": ["try_enter_parkour_line"],
	"features/stations/pole/scripts/parkour_pole.gd": ["config", "try_enter_pole_perch"],
	"features/stations/rope_swing/scripts/parkour_rope_swing.gd": ["try_enter_rope_swing"],
	"features/stations/trampoline/scripts/parkour_trampoline.gd": ["config", "trigger_trampoline_bounce"],
	"features/vegetation/plant_response/plant_proximity_response.gd": ["config", "global_basis", "wind_field"],
	"features/vegetation/reactive_grass/reactive_grass_interaction.gd": ["add_child", "get_global_transform_interpolated"],
	"levels/first_steps/course/scripts/wind_overlook_controller.gd": ["wind_field"],
	"levels/first_steps/environment/scripts/ambient_breeze_modifier.gd": ["global_basis", "scarf_glide_phase", "wind_velocity"],
	"levels/first_steps/environment/scripts/boulder_moss_response.gd": [
		"get_rid", "get_slide_collision", "get_slide_collision_count", "global_basis", "pose_mod",
	],
	"levels/first_steps/environment/scripts/creek_vegetation.gd": [
		"get_real_velocity", "parent", "pose_mod", "wind_field",
	],
	"levels/first_steps/environment/scripts/root_bark_relief.gd": ["global_position", "group:player"],
	"levels/first_steps/scripts/first_steps_valley_controller.gd": [
		"camera_ctrl", "chibi_input", "expression_director", "get_map_character_marker", "global_rotation",
		"reset_for_respawn", "reset_physics_interpolation", "touch_hud",
	],
	"levels/first_steps/scripts/grove_opening_framing.gd": ["camera_ctrl", "chibi_input"],
	"levels/first_steps/terrain/valley_footsteps.gd": [
		"config", "get_rid", "ground_footstep_planted", "ground_footsteps_reset", "pose_mod", "visual_pivot",
	],
	"levels/intro_home/intro_home.gd": [
		"camera_ctrl", "chibi_input", "collision_mask", "global_position", "reset_physics_interpolation", "rotation", "velocity",
	],
	"levels/nature_obstacle_course/controls/course_controls.gd": ["touch_hud"],
	"levels/nature_obstacle_course/fixtures/placement_spot.gd": ["inventory", "is_inside_tree"],
	"levels/nature_obstacle_course/nature_obstacle_course.gd": [
		"adaptive_grounded_movement", "anim_ctrl", "camera_ctrl", "chibi_input",
		"child:ChibiRigBinder/ChibiCarryPresenter", "collision_shape", "expression_director",
		"global_rotation", "inventory", "reset_for_respawn", "touch_hud", "wind_field",
	],
	"levels/rooftop_gym/scripts/rooftop_gym_controller.gd": [
		"camera_ctrl", "chibi_input", "expression_director", "get_map_character_marker", "get_rid",
		"global_transform", "ground_footstep_planted", "ground_footsteps_reset", "juice",
		"reset_for_respawn", "touch_hud", "wind_field",
	],
	"levels/rooftop_gym/scripts/tower_fall_meter.gd": ["chibi_input"],
	"settings/debug_bug_diagnostics.gd": [
		"dynamic:camera_ctrl", "dynamic:chibi_input", "dynamic:current_anim_label",
		"dynamic:flow_level", "dynamic:touch_hud", "group:player", "is_in_group",
		"child:ChibiCarryPresenter", "velocity",
	],
	"ui/emoji_picker.gd": ["child:ChibiInput", "child:ExpressionDirector", "child:TouchControlsHUD"],
	"ui/hud/touch_controls.gd": ["dynamic:get_map_character_marker", "parent"],
	"ui/menu/scripts/main_menu.gd": ["expression_director"],
}

var _failures: Array[String] = []
var _regex_cache: Dictionary = {}
var _problem_keys: Dictionary = {}
var _current_line_code := ""
var _has_issue_27_bindings := false


func _initialize() -> void:
	_has_issue_27_bindings = FileAccess.get_file_as_string(WORLD_SKY_SCRIPT).contains("func bind_level(") \
			and FileAccess.get_file_as_string("res://levels/first_steps/scripts/first_steps_valley_controller.gd") \
			.contains("world_sky.bind_level(")
	_self_check()
	var files := _source_files()
	if files.is_empty():
		_failures.append("No production .gd or .tscn files were found under features/, levels/ or ui/.")
	for path in files:
		if path.ends_with(".gd"):
			_scan_script(path)
		else:
			_scan_scene(path)
	if _failures.is_empty():
		print("PASS runner read boundary: %d production files scanned" % files.size())
		quit(0)
		return
	for failure in _failures:
		printerr("FAIL " + failure)
	quit(1)


func _source_files() -> PackedStringArray:
	var paths := PackedStringArray()
	for source_root in SOURCE_ROOTS:
		paths.append_array(_files_below(source_root))
	for property in ProjectSettings.get_property_list():
		var key := String(property.name)
		if not key.begins_with("autoload/"):
			continue
		var path := String(ProjectSettings.get_setting(key)).trim_prefix("*")
		if (path.ends_with(".gd") or path.ends_with(".tscn")) and not path.begins_with(RUNNER_ROOT) and not paths.has(path):
			paths.append(path)
	paths.sort()
	return paths


func _files_below(dir: String) -> PackedStringArray:
	var paths := PackedStringArray()
	if dir.begins_with(RUNNER_ROOT):
		return paths
	if not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(dir)):
		return paths
	for file in DirAccess.get_files_at(dir):
		if file.ends_with(".gd") or file.ends_with(".tscn"):
			paths.append(dir + file)
	for sub in DirAccess.get_directories_at(dir):
		paths.append_array(_files_below(dir + sub + "/"))
	return paths


func _scan_script(path: String) -> void:
	var lines := FileAccess.get_file_as_string(path).split("\n")
	for problem in _script_problems(path, lines):
		_failures.append(problem)


func _scan_scene(path: String) -> void:
	var lines := FileAccess.get_file_as_string(path).split("\n")
	var problems := PackedStringArray()
	_problem_keys.clear()
	for line_index in lines.size():
		var code := _strip_comment(lines[line_index])
		_current_line_code = code
		for match: RegExMatch in _regex_matches(code,
				"[\\\"'](res://features/runner/movement/parkour_controller\\.gd)[\\\"']"):
			_propose(path, line_index + 1, "controller:" + match.get_string(1), true, problems)
	_failures.append_array(problems)


func _script_problems(path: String, lines: PackedStringArray,
		apply_allowlist := true) -> PackedStringArray:
	var problems := PackedStringArray()
	_problem_keys.clear()
	var aliases := _runner_aliases(path, lines)
	var view_aliases := _read_view_aliases(path, lines, aliases)
	for line_index in lines.size():
		var code := _strip_comment(lines[line_index])
		_current_line_code = code
		if code.is_empty():
			continue
		for match: RegExMatch in _regex_matches(code,
				"[\\\"'](res://features/runner/movement/parkour_controller\\.gd)[\\\"']"):
			_propose(path, line_index + 1, "controller:" + match.get_string(1),
					apply_allowlist, problems)
		for match: RegExMatch in _regex_matches(code,
				"get_(?:first_node|nodes)_in_group\\s*\\(\\s*&?[\\\"']player[\\\"']"):
			_propose(path, line_index + 1, "group:player", apply_allowlist, problems)
		for alias in aliases.keys():
			var member_regex := "\\b" + _escape_regex(str(alias)) \
					+ "\\s*\\.\\s*([A-Za-z_][A-Za-z0-9_]*)"
			for match: RegExMatch in _regex_matches(code, member_regex):
				var member := match.get_string(1)
				if member in ["call", "call_deferred", "get", "set", "has_method",
						"get_node", "get_node_or_null", "find_child", "find_children", "get_parent"]:
					continue
				if member == "get_read_view":
					continue
				_propose(path, line_index + 1, member, apply_allowlist, problems)
			for match: RegExMatch in _regex_matches(code,
					"\\b" + _escape_regex(str(alias))
					+ "\\s*\\.\\s*(?:call|call_deferred|has_method)\\s*\\(\\s*&?[\\\"']([A-Za-z_][A-Za-z0-9_]*)[\\\"']"):
				_propose(path, line_index + 1, "dynamic:" + match.get_string(1),
						apply_allowlist, problems)
			for match: RegExMatch in _regex_matches(code,
					"\\b" + _escape_regex(str(alias))
					+ "\\s*\\.\\s*(?:get|set)\\s*\\(\\s*&?[\\\"']([^\\\"']+)[\\\"']"):
				_propose(path, line_index + 1, "dynamic:" + match.get_string(1),
						apply_allowlist, problems)
			for property_match: RegExMatch in _regex_matches(code,
					"\\b_get_property\\s*\\(\\s*" + _escape_regex(str(alias))
					+ "\\s*,\\s*&?[\\\"']([^\\\"']+)[\\\"']"):
				_propose(path, line_index + 1, "dynamic:" + property_match.get_string(1),
						apply_allowlist, problems)
			for match: RegExMatch in _regex_matches(code,
					"\\b" + _escape_regex(str(alias))
					+ "\\s*\\[\\s*&?[\\\"']([^\\\"']+)[\\\"']\\s*\\]"):
				_propose(path, line_index + 1, "dynamic:" + match.get_string(1),
						apply_allowlist, problems)
			for match: RegExMatch in _regex_matches(code,
					"\\b" + _escape_regex(str(alias))
					+ "\\s*\\.\\s*(?:get_node|get_node_or_null|find_child|find_children)\\s*\\(\\s*\\^?[\\\"']([^\\\"']*)[\\\"']"):
				_propose(path, line_index + 1, "child:" + match.get_string(1),
						apply_allowlist, problems)
			for match: RegExMatch in _regex_matches(code,
					"\\b" + _escape_regex(str(alias))
					+ "\\s*\\.\\s*get_parent\\s*\\("):
				_propose(path, line_index + 1, "parent", apply_allowlist, problems)
			for match: RegExMatch in _regex_matches(code,
					"\\b" + _escape_regex(str(alias))
					+ "\\s*\\.\\s*get_read_view\\s*\\(\\s*\\)\\s*\\.\\s*([A-Za-z_][A-Za-z0-9_]*)"):
				if not match.get_string(1) in READ_VIEW_MEMBERS:
					_propose(path, line_index + 1,
							"read_view:" + match.get_string(1), apply_allowlist, problems)
		for match: RegExMatch in _regex_matches(code,
				"\\b([A-Za-z_][A-Za-z0-9_]*)\\s*\\.\\s*([A-Za-z_][A-Za-z0-9_]*)"):
			var alias := match.get_string(1)
			var member := match.get_string(2)
			if not view_aliases.has(alias) or member in READ_VIEW_MEMBERS:
				continue
			_propose(path, line_index + 1, "read_view:" + member,
						apply_allowlist, problems)
	return problems


func _runner_aliases(path: String, lines: PackedStringArray) -> Dictionary:
	var aliases: Dictionary = {}
	var source: Array[String] = []
	for line in lines:
		source.append(_strip_comment(line))
	for code in source:
		if path == "res://settings/debug_bug_diagnostics.gd":
			aliases["_observed_runner"] = true
		for match: RegExMatch in _regex_matches(code, "\\b([A-Za-z_][A-Za-z0-9_]*)\\s*:\\s*ParkourController\\b"):
			aliases[match.get_string(1)] = true
		for match: RegExMatch in _regex_matches(code,
				"^\\s*(?:var\\s+)?([A-Za-z_][A-Za-z0-9_]*)\\s*(?::\\s*[A-Za-z_][A-Za-z0-9_]*)?\\s*(?::=|=)\\s*.*\\bas\\s+ParkourController\\b"):
			aliases[match.get_string(1)] = true
		for match: RegExMatch in _regex_matches(code, "\\b([A-Za-z_][A-Za-z0-9_]*)\\s+is\\s+ParkourController\\b"):
			aliases[match.get_string(1)] = true
		for match: RegExMatch in _regex_matches(code,
				"\\b([A-Za-z_][A-Za-z0-9_]*)\\s*:\\s*(?:Node3D|CharacterBody3D|PhysicsBody3D)\\b"):
			if match.get_string(1) in ["runner", "_runner", "runner_body", "_tracked_player"]:
				aliases[match.get_string(1)] = true
			if path == "res://levels/first_steps/environment/scripts/root_bark_relief.gd" \
					and match.get_string(1) == "player":
				aliases["player"] = true
		for match: RegExMatch in _regex_matches(code,
				"(?:var\\s+|@export\\s+var\\s+|@onready\\s+var\\s+)([A-Za-z_][A-Za-z0-9_]*)\\s*(?::[^=]+)?(?::=|=).*get_(?:first_node|nodes)_in_group\\s*\\(\\s*&?[\\\"']player[\\\"']"):
			aliases[match.get_string(1)] = true
		if path == "res://features/building/arrange_sign/arrange_sign.gd" \
				and code.strip_edges().begins_with("var runner:"):
			aliases["runner"] = true
		if path == "res://ui/emoji_picker.gd" and code.contains("func setup(player:"):
			aliases["player"] = true
		if path == "res://ui/hud/touch_controls.gd" \
				and code.strip_edges().begins_with("func try_bind_level_map_from_runner(runner:"):
			aliases["runner"] = true
		if path.begins_with("res://features/stations/") \
				and code.strip_edges().begins_with("func land_on_top(player"):
			aliases["player"] = true
	for _pass in 3:
		for code in source:
			for alias in aliases.keys():
				for match: RegExMatch in _regex_matches(code,
						"^\\s*(?:var\\s+)?([A-Za-z_][A-Za-z0-9_]*)\\s*(?::\\s*[A-Za-z_][A-Za-z0-9_]*)?\\s*(?::=|=)\\s*\\(?\\s*"
						+ _escape_regex(str(alias)) + "\\s*\\)?\\s*$"):
					aliases[match.get_string(1)] = true
	return aliases


func _read_view_aliases(path: String, lines: PackedStringArray, aliases: Dictionary) -> Dictionary:
	var view_aliases: Dictionary = {}
	var source: Array[String] = []
	for line in lines:
		source.append(_strip_comment(line))
	for code in source:
		for match: RegExMatch in _regex_matches(code,
				"\\b([A-Za-z_][A-Za-z0-9_]*)\\s*:\\s*ChibiRunnerReadView\\b"):
			view_aliases[match.get_string(1)] = true
		for match: RegExMatch in _regex_matches(code,
				"^\\s*(?:var\\s+|@export\\s+var\\s+|@onready\\s+var\\s+)([A-Za-z_][A-Za-z0-9_]*)\\s*(?::\\s*ChibiRunnerReadView)?\\s*(?::=|=)\\s*[A-Za-z_][A-Za-z0-9_]*\\s*\\.\\s*get_read_view\\s*\\(\\s*\\)\\s*$"):
			view_aliases[match.get_string(1)] = true
	for _pass in 3:
		for code in source:
			for alias in view_aliases.keys():
				for match: RegExMatch in _regex_matches(code,
						"^\\s*(?:var\\s+)?([A-Za-z_][A-Za-z0-9_]*)\\s*(?::\\s*[A-Za-z_][A-Za-z0-9_]*)?\\s*(?::=|=)\\s*\\(?\\s*"
						+ _escape_regex(str(alias)) + "\\s*\\)?\\s*$"):
					view_aliases[match.get_string(1)] = true
	return view_aliases


func _propose(path: String, line: int, member: String, apply_allowlist: bool,
		problems: PackedStringArray) -> void:
	if apply_allowlist and _is_allowlisted(path, member):
		return
	var key := path + "#" + member
	if _problem_keys.has(key):
		return
	_problem_keys[key] = true
	problems.append("%s:%d: runner member `%s` is outside the read view; review `%s#%s` or migrate this use." \
			% [path, line, member, path.trim_prefix("res://"), member])


func _is_allowlisted(path: String, member: String) -> bool:
	var relative_path := path.trim_prefix("res://")
	if _has_issue_27_bindings:
		if member in ["camera_ctrl", "touch_hud", "dynamic:camera_ctrl", "dynamic:touch_hud"]:
			if member.begins_with("dynamic:"):
				return false
			return _is_level_binding_assignment(relative_path, member, _current_line_code)
		if member == "chibi_input" and relative_path in [
				"levels/first_steps/scripts/first_steps_valley_controller.gd",
				"levels/intro_home/intro_home.gd",
		]:
			return _is_world_sky_input_binding(relative_path, _current_line_code)
		if member == "child:TouchControlsHUD":
			return false
		if relative_path == "features/sky/debug/sky_preview.gd" and member == "chibi_input":
			return false
		if relative_path == "features/sky/world_sky.gd" and member == "group:player":
			return false
	if member.begins_with("controller:"):
		var allowed_refs: Array = ALLOWED_CONTROLLER_REFERENCES.get(relative_path, [])
		return member.trim_prefix("controller:") in allowed_refs
	if relative_path == "levels/intro_home/intro_home.gd" \
			and member in ["collision_mask", "global_position", "rotation", "velocity"]:
		return _line_writes_runner_property(member, _current_line_code)
	var members: Array = LEGACY_ALLOWLIST.get(relative_path, [])
	return member in members


func _is_level_binding_assignment(path: String, member: String, code: String) -> bool:
	if not LEVEL_BINDING_ALIASES.has(path):
		return false
	var local_name := "_camera_ctrl" if member == "camera_ctrl" else "_touch_hud"
	var alias := str(LEVEL_BINDING_ALIASES[path])
	var pattern := "^\\s*" + local_name + "\\s*=\\s*" \
			+ _escape_regex(alias) + "\\s*\\.\\s*" + _escape_regex(member) + "\\s*$"
	return not _regex_matches(code, pattern).is_empty()


func _is_world_sky_input_binding(path: String, code: String) -> bool:
	if not code.contains("world_sky.bind_level("):
		return false
	if not LEVEL_BINDING_ALIASES.has(path):
		return false
	return _regex_matches(code,
			"\\b" + _escape_regex(str(LEVEL_BINDING_ALIASES[path]))
			+ "\\s*\\.\\s*chibi_input\\b").size() == 1


func _line_writes_runner_property(member: String, code: String) -> bool:
	var pattern := "\\b(?:runner|_runner)\\s*\\.\\s*" + _escape_regex(member) \
			+ "(?:\\s*\\.\\s*[A-Za-z_][A-Za-z0-9_]*)?\\s*(?:\\|=|&=|\\+=|-=|\\*=|/=|%=|(?<![=!<>])=(?!=))"
	return not _regex_matches(code, pattern).is_empty()


func _regex_matches(text: String, pattern: String) -> Array[RegExMatch]:
	var matches: Array[RegExMatch] = []
	var regex: RegEx = _regex_cache.get(pattern)
	if regex == null:
		regex = RegEx.new()
		if regex.compile(pattern) != OK:
			return matches
		_regex_cache[pattern] = regex
	if regex == null:
		return matches
	for match: RegExMatch in regex.search_all(text):
		matches.append(match)
	return matches


func _escape_regex(value: String) -> String:
	var escaped := ""
	for index in value.length():
		var character := value[index]
		if character in ["\\", ".", "^", "$", "|", "?", "*", "+", "(", ")", "[", "]", "{", "}"]:
			escaped += "\\"
		escaped += character
	return escaped


func _strip_comment(line: String) -> String:
	var quote := ""
	for index in line.length():
		var character := line[index]
		if quote != "":
			if character == quote and (index == 0 or line[index - 1] != "\\"):
				quote = ""
		elif character in ["\"", "'"]:
			quote = character
		elif character == "#":
			return line.substr(0, index)
	return line


func _self_check() -> void:
	var bad_cases := [
		["var runner: ParkourController\nvar feet := runner.get_capsule_center()", "get_capsule_center"],
		["var runner: ParkourController\nvar speed := runner.velocity", "velocity"],
		["var runner: ParkourController\nvar state := runner.call(\"current_state\")", "dynamic:current_state"],
		["var runner: ParkourController\nvar state := _get_property(runner, &\"current_state\", \"\")", "dynamic:current_state"],
		["var runner: ParkourController\nvar input := runner.get_node_or_null(\"ChibiInput\")", "child:ChibiInput"],
		["var runner: ParkourController\nvar input := runner.get_node_or_null(^\"ChibiInput\")", "child:ChibiInput"],
		["var avatar := source as ParkourController\nvar speed := avatar.velocity", "velocity"],
		["func try_bind_level_map_from_runner(runner: Node) -> void:\n\tvar marker := runner.get_map_character_marker()", "get_map_character_marker"],
		["var player := get_tree().get_first_node_in_group(&\"player\") as Node3D\nvar pos := player.global_position", "global_position"],
		["var runner: ParkourController\nvar pos := runner.get(&\"global_position\")", "dynamic:global_position"],
		["var runner: ParkourController\nvar pos := runner[&\"global_position\"]", "dynamic:global_position"],
		["var runner: ParkourController\nvar camera := runner.camera_ctrl", "camera_ctrl"],
		["var runner: ParkourController\nvar hud := runner.touch_hud", "touch_hud"],
	]
	for test_case: Array in bad_cases:
		var self_check_path := "res://ui/hud/touch_controls.gd" \
				if str(test_case[1]) == "get_map_character_marker" else "tests/self_check.gd"
		var problems := _script_problems(self_check_path,
				String(test_case[0]).split("\n"), false)
		if not _contains_member_problem(problems, str(test_case[1])):
			_failures.append("self-check: expected scanner to reject `%s` in `%s`; got %s." \
					% [str(test_case[1]), str(test_case[0]), str(problems)])
	for source in [
		"var runner: ParkourController\nvar pos := runner.get_read_view().get_capsule_center_world()",
		"var runner: ParkourController\nvar view: ChibiRunnerReadView = runner.get_read_view()\nvar pos := view.get_capsule_center_world()",
		"var other: Node3D\nvar pos := other.global_position",
	]:
		if not _script_problems("tests/self_check.gd", source.split("\n"), false).is_empty():
			_failures.append("self-check: allowed read-view or unrelated Node3D expression was flagged: %s" % source)
	var ordinary_sign := "var runner: Node3D\nvar pos := runner.global_position"
	if not _script_problems("res://features/building/arrange_sign/arrange_sign.gd",
			ordinary_sign.split("\n"), true).is_empty():
		_failures.append("self-check: ArrangeSign's documented ordinary Node3D fallback was flagged.")
	var ordinary_bark := "var player := get_tree().get_first_node_in_group(&\"player\") as Node3D\nvar pos := player.global_position"
	if not _script_problems("res://levels/first_steps/environment/scripts/root_bark_relief.gd",
			ordinary_bark.split("\n"), true).is_empty():
		_failures.append("self-check: root bark relief's documented ordinary Node3D fallback was flagged.")
	var prior_27_signature := _has_issue_27_bindings
	_has_issue_27_bindings = true
	_current_line_code = "_camera_ctrl = runner.camera_ctrl"
	if not _is_allowlisted("res://levels/intro_home/intro_home.gd", "camera_ctrl"):
		_failures.append("self-check: an exact level camera binding was not allowed after #27.")
	_current_line_code = "var camera := runner.camera_ctrl"
	if _is_allowlisted("res://levels/intro_home/intro_home.gd", "camera_ctrl"):
		_failures.append("self-check: an extra post-#27 runner camera hop was allowed.")
	if _is_allowlisted("res://levels/intro_home/intro_home.gd", "dynamic:touch_hud"):
		_failures.append("self-check: a post-#27 dynamic HUD lookup was allowed.")
	_has_issue_27_bindings = prior_27_signature
	if not _script_problems("res://levels/intro_home/intro_home.gd",
			PackedStringArray(["var runner: ParkourController", "runner.global_position = Vector3.ZERO"]), true).is_empty():
		_failures.append("self-check: Intro Home's spawn position assignment was not allowed.")
	if not _contains_member_problem(_script_problems("res://levels/intro_home/intro_home.gd",
			PackedStringArray(["var runner: ParkourController", "var position := runner.global_position"]), true),
			"global_position"):
		_failures.append("self-check: an Intro Home runner position read was allowed.")


func _contains_member_problem(problems: PackedStringArray, member: String) -> bool:
	for problem in problems:
		if ("`" + member + "`") in problem:
			return true
	return false
