extends "res://tests/sandboxed_test.gd"
## Copies only the declared Chibi preset, its addons and its model into clean
## temporary projects. Imports, runs the demo, proves the missing-dependency
## diagnostic, exports a resource pack, and consumes that pack from a blank
## project with no Strawberry Hollow files.

const MANIFEST_SOURCE := "res://features/character/install_manifest.json"
const PLAYER_CHECK_SOURCE := "res://tests/character_portability/check_portable_demo.gd"
const MISSING_CHECK_SOURCE := "res://tests/character_portability/check_missing_dependency.gd"
const DEMO_SCENE_SOURCE := "res://tests/character_portability/portable_demo.tscn"
const DEMO_SCRIPT_SOURCE := "res://tests/character_portability/portable_demo.gd"
const SANDBOX_SOURCE := "res://tests/sandboxed_test.gd"

const PROJECT_CONTENTS := "config_version=5\n\n[application]\nconfig/name=\"Chibi portable character fixture\"\nrun/main_scene=\"res://tests/character_portability/portable_demo.tscn\"\nconfig/features=PackedStringArray(\"4.7\", \"Mobile\")\n\n[rendering]\nrenderer/rendering_method=\"mobile\"\n"
const CONSUMER_PROJECT_CONTENTS := "config_version=5\n\n[application]\nconfig/name=\"Chibi portable pack consumer\"\nconfig/features=PackedStringArray(\"4.7\", \"Mobile\")\n\n[rendering]\nrenderer/rendering_method=\"mobile\"\n"
const EXPORT_PRESETS := "[preset.0]\nname=\"Portable\"\nplatform=\"Linux\"\nrunnable=false\ndedicated_server=false\ncustom_features=\"\"\nexport_filter=\"all_resources\"\ninclude_filter=\"\"\nexclude_filter=\"\"\nexport_path=\"\"\nencryption_include_filters=\"\"\nencryption_exclude_filters=\"\"\nencrypt_pck=false\nencrypt_directory=false\n\n[preset.0.options]\nexport/export_debug=false\nbinary_format/embed_pck=false\nbinary_format/architecture=\"x86_64\"\n"

var _checks := 0
var _failures := 0
var _temp_root := ""


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_temp_root = OS.get_temp_dir().path_join("chibi-player-portability-%d-%d" % [
		OS.get_process_id(), Time.get_ticks_usec(),
	])
	if not _check(not DirAccess.dir_exists_absolute(_temp_root), "Temporary root is unique"):
		quit(1)
		return
	_check(DirAccess.make_dir_absolute(_temp_root) == OK, "Create disposable projects")
	var portable_project := _temp_root.path_join("portable")
	var missing_project := _temp_root.path_join("missing_dependency")
	var consumer_project := _temp_root.path_join("pack_consumer")
	if _prepare_project(portable_project):
		_run_portable_project(portable_project, consumer_project)
	if _prepare_project(missing_project, "sh_character"):
		_run_missing_dependency_project(missing_project)
	var cleaned := _remove_tree(_temp_root)
	_check(cleaned and not DirAccess.dir_exists_absolute(_temp_root),
		"Cleanup removes isolated projects, imported model cache, and exported pack")
	print("=== CHIBI PLAYER PORTABILITY: %d checks, %d failures ===" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _prepare_project(project_path: String, missing_dependency: String = "") -> bool:
	if not _check(DirAccess.make_dir_recursive_absolute(project_path) == OK,
		"Create disposable project folder: %s" % project_path):
		return false
	if not _write_text(project_path.path_join("project.godot"), PROJECT_CONTENTS):
		return false
	var manifest_path := ProjectSettings.globalize_path(MANIFEST_SOURCE)
	var manifest: Variant = JSON.parse_string(FileAccess.get_file_as_string(manifest_path))
	if not _check(manifest is Dictionary, "Preset installation manifest parses"):
		return false
	for dependency: Dictionary in manifest.get("dependencies", []):
		if dependency.get("name", "") == missing_dependency:
			continue
		if not _copy_manifest_entry(dependency, project_path):
			return false
	for required_file: Dictionary in manifest.get("files", []):
		if not _copy_manifest_entry(required_file, project_path):
			return false
	for entry: Array in [
		[PLAYER_CHECK_SOURCE, "tests/character_portability/check_portable_demo.gd"],
		[MISSING_CHECK_SOURCE, "tests/character_portability/check_missing_dependency.gd"],
		[DEMO_SCENE_SOURCE, "tests/character_portability/portable_demo.tscn"],
		[DEMO_SCRIPT_SOURCE, "tests/character_portability/portable_demo.gd"],
		[SANDBOX_SOURCE, "tests/sandboxed_test.gd"],
	]:
		if not _copy_file(entry[0], project_path.path_join(entry[1])):
			return false
	return _check(not DirAccess.dir_exists_absolute(project_path.path_join(".godot")),
		"Disposable project starts without a shared import cache")


func _run_portable_project(project_path: String, consumer_project: String) -> void:
	var import_result := _execute(PackedStringArray([
		"--headless", "--editor", "--import", "--path", project_path,
	]))
	_check(import_result.code == 0, "Clean import succeeds: %s" % import_result.output)
	_check(not _has_script_error(import_result.output), "Clean import has no script errors: %s" % import_result.output)
	var cache_path := project_path.path_join(".godot/global_script_class_cache.cfg")
	var class_cache := FileAccess.get_file_as_string(cache_path) if FileAccess.file_exists(cache_path) else ""
	_check(class_cache.contains("ChibiPlayer") and class_cache.contains("ChibiAnimationPresenter")
		and class_cache.contains("ChibiActorReadView") and class_cache.contains("ShCharacter3D") and class_cache.contains("ShFsmMachine"),
		"Clean scan registers Chibi, the read view, and both declared addon classes")
	_check(not DirAccess.dir_exists_absolute(project_path.path_join("levels"))
		and not DirAccess.dir_exists_absolute(project_path.path_join("ui"))
		and not DirAccess.dir_exists_absolute(project_path.path_join("settings"))
		and not FileAccess.get_file_as_string(project_path.path_join("project.godot")).contains("startup_loader"),
		"Copied payload contains no Strawberry Hollow levels, UI, settings, or startup scene")

	var demo_result := _execute(PackedStringArray([
		"--headless", "--path", project_path, "--script",
		"res://tests/character_portability/check_portable_demo.gd",
	]))
	_check(demo_result.code == 0
		and demo_result.output.contains("CHIBI PLAYER PORTABILITY DEMO:")
		and demo_result.output.contains("0 failures"),
		"Standalone portable demo passes movement, animation, input and reset checks: %s" % demo_result.output)
	_check(not _has_script_error(demo_result.output), "Portable demo has no script errors")

	var export_config := _write_text(project_path.path_join("export_presets.cfg"), EXPORT_PRESETS)
	if not export_config:
		return
	var pack_path := _temp_root.path_join("chibi-player-portable.pck")
	var export_result := _execute(PackedStringArray([
		"--headless", "--path", project_path, "--export-pack", "Portable", pack_path,
	]))
	_check(export_result.code == 0 and FileAccess.file_exists(pack_path),
		"Standalone resource pack exports: %s" % export_result.output)
	_check(not _has_script_error(export_result.output), "Standalone export has no script errors")
	if FileAccess.file_exists(pack_path) and _prepare_consumer(consumer_project):
		_run_pack_consumer(consumer_project, pack_path)


func _prepare_consumer(project_path: String) -> bool:
	if not _check(DirAccess.make_dir_recursive_absolute(project_path) == OK,
		"Create blank pack consumer project"):
		return false
	if not _write_text(project_path.path_join("project.godot"), CONSUMER_PROJECT_CONTENTS):
		return false
	return _check(not DirAccess.dir_exists_absolute(project_path.path_join("features"))
		and not DirAccess.dir_exists_absolute(project_path.path_join("addons"))
		and not DirAccess.dir_exists_absolute(project_path.path_join("assets")),
		"Pack consumer has no Chibi or game files on disk")


func _run_pack_consumer(project_path: String, pack_path: String) -> void:
	var result := _execute(PackedStringArray([
		"--headless", "--path", project_path, "--main-pack", pack_path,
		"--script", "res://tests/character_portability/check_portable_demo.gd",
	]))
	_check(result.code == 0
		and result.output.contains("CHIBI PLAYER PORTABILITY DEMO:")
		and result.output.contains("0 failures"),
		"Exported pack loads and runs in a blank project without loose game files: %s" % result.output)
	_check(not _has_script_error(result.output), "Exported pack check has no script errors")


func _run_missing_dependency_project(project_path: String) -> void:
	var import_result := _execute(PackedStringArray([
		"--headless", "--editor", "--import", "--path", project_path,
	]))
	var result := _execute(PackedStringArray([
		"--headless", "--path", project_path, "--script",
		"res://tests/character_portability/check_missing_dependency.gd",
	]))
	var combined_output: String = import_result.output + "\n" + result.output
	var diagnostic_found: bool = combined_output.contains("ShCharacter3D") \
		or combined_output.contains("addons/sh_character")
	_check(diagnostic_found,
		"Missing dependency is named by Godot when the preset loads: %s" % combined_output)
	_check(result.code == 0 and result.output.contains("EXPECTED MISSING DEPENDENCY:")
		and result.output.contains("sh_character 0.6.0"),
		"Preset reports its missing motor dependency clearly: %s" % result.output)


func _copy_manifest_entry(entry: Dictionary, project_path: String) -> bool:
	var source := str(entry.get("source", ""))
	var destination := project_path.path_join(str(entry.get("destination", "")))
	match str(entry.get("kind", "")):
		"directory":
			return _copy_tree("res://" + source, destination)
		"file":
			return _copy_file("res://" + source, destination)
		_:
			return _check(false, "Manifest entry has a supported kind: %s" % entry)


func _execute(args: PackedStringArray) -> Dictionary:
	var output: Array = []
	var code := OS.execute(OS.get_executable_path(), args, output, true)
	var lines := PackedStringArray()
	for line in output:
		lines.append(str(line))
	return {"code": code, "output": "\n".join(lines)}


func _has_script_error(output: String) -> bool:
	var lower := output.to_lower()
	return lower.contains("script error") or lower.contains("parse error") \
		or lower.contains("failed to load script")


func _copy_tree(source_path: String, destination_path: String) -> bool:
	var source_absolute := ProjectSettings.globalize_path(source_path)
	if not DirAccess.dir_exists_absolute(source_absolute):
		return _check(false, "Source directory exists: %s" % source_path)
	if DirAccess.make_dir_recursive_absolute(destination_path) != OK:
		return _check(false, "Create copied directory: %s" % destination_path)
	for file in DirAccess.get_files_at(source_absolute):
		if DirAccess.copy_absolute(source_absolute.path_join(file), destination_path.path_join(file)) != OK:
			return _check(false, "Copy %s/%s" % [source_path, file])
	for subdirectory in DirAccess.get_directories_at(source_absolute):
		if not _copy_tree(source_absolute.path_join(subdirectory), destination_path.path_join(subdirectory)):
			return false
	return true


func _copy_file(source_path: String, destination_path: String) -> bool:
	var source_absolute := ProjectSettings.globalize_path(source_path)
	if not FileAccess.file_exists(source_absolute):
		return _check(false, "Source file exists: %s" % source_path)
	if DirAccess.make_dir_recursive_absolute(destination_path.get_base_dir()) != OK:
		return _check(false, "Create copied file directory: %s" % destination_path.get_base_dir())
	return _check(DirAccess.copy_absolute(source_absolute, destination_path) == OK,
		"Copy %s" % source_path)


func _write_text(path: String, contents: String) -> bool:
	if DirAccess.make_dir_recursive_absolute(path.get_base_dir()) != OK:
		return _check(false, "Create output directory: %s" % path.get_base_dir())
	var file := FileAccess.open(path, FileAccess.WRITE)
	if not _check(file != null, "Open output file: %s" % path):
		return false
	file.store_string(contents)
	return _check(file.get_error() == OK, "Write output file: %s" % path)


func _remove_tree(path: String) -> bool:
	if not DirAccess.dir_exists_absolute(path):
		return true
	var directory := DirAccess.open(path)
	if directory == null:
		return false
	directory.include_hidden = true
	if directory.list_dir_begin() != OK:
		return false
	var clean_ok := true
	var entry := directory.get_next()
	while entry != "":
		if entry != "." and entry != "..":
			var child_path := path.path_join(entry)
			if directory.current_is_dir():
				if not _remove_tree(child_path):
					clean_ok = false
			elif DirAccess.remove_absolute(child_path) != OK:
				clean_ok = false
		entry = directory.get_next()
	directory.list_dir_end()
	directory = null
	return DirAccess.remove_absolute(path) == OK and clean_ok


func _check(condition: bool, message: String) -> bool:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL: " + message)
	return condition
