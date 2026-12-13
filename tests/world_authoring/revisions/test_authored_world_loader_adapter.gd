extends "res://tests/sandboxed_test.gd"

const Format := preload("res://addons/sh_world_format/world_format.gd")
const Loader := preload("res://features/world_loading/authored_world_loader.gd")
const StoreScript := preload("res://features/world_authoring/revisions/world_revision_store.gd")

const FIXTURE := "res://tests/fixtures/authored_world"

var _ok := true
var _checks := 0
var _can_write := true
var _level_path := ""
var _linked_path := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var manifest_path := FIXTURE.path_join("world.json")
	var manifest_bytes := FileAccess.get_file_as_bytes(manifest_path)
	var manifest_result: Format.Result = Format.read_manifest(manifest_bytes)
	if not _check(manifest_result.ok, "read the v1 fixture with the real world codec"):
		_finish()
		return
	var read_chunk := func(relative_path: String) -> PackedByteArray:
		return FileAccess.get_file_as_bytes(FIXTURE.path_join(relative_path))
	var snapshot_result: Format.Result = Format.read_level(manifest_bytes,
		read_chunk, Loader.game_catalog())
	if not _check(snapshot_result.ok, "validate all fixture cells against the game catalog"):
		_finish()
		return
	var seed_manifest: Dictionary = snapshot_result.data.manifest.duplicate(true)
	for reserved: String in ["level_id", "revision_id", "parent_revision_id", "chunks"]:
		seed_manifest.erase(reserved)
	var store := Loader.local_revision_store(Callable(self, "_authorize_write"))
	var created: StoreScript.Result = store.create_local(seed_manifest,
		snapshot_result.data.chunks)
	if not _check(created.ok, "create a real-codec local revision: %s" % created.detail):
		_finish()
		return
	_level_path = ProjectSettings.globalize_path("user://authored_worlds/local").path_join(created.head.level_id)

	var opened: Format.Result = Loader.prepare_local_revision(created.head.level_id,
		created.head)
	_check(opened.ok, "prepare a local revision through the shared loader: %s" % opened.detail)
	if not opened.ok:
		_finish()
		return
	var expected_manifest: Dictionary = snapshot_result.data.manifest.duplicate(true)
	expected_manifest.level_id = created.head.level_id
	expected_manifest.revision_id = created.head.revision_id
	expected_manifest.parent_revision_id = null
	expected_manifest.erase("chunks")
	var prepared_manifest: Dictionary = opened.data.manifest.duplicate(true)
	prepared_manifest.erase("chunks")
	_check(prepared_manifest == expected_manifest,
		"the adapter preserves v1 manifest fields while the store regenerates canonical content hashes")
	_check(opened.data.chunks == snapshot_result.data.chunks,
		"the adapter returns the exact validated chunk snapshot without rewriting authored data")
	_check(opened.data.get("source_kind") == &"revision"
		and opened.data.get("revision_source_kind") == &"working"
		and opened.data.revision_head.same_stamp(created.head),
		"the active source exposes typed working-head metadata outside the manifest")
	_check(opened.data.validation_complete and not opened.data.asset_scenes.is_empty()
		and not opened.data.environment_resources.is_empty(),
		"local revisions use the shared asset and environment preparation")
	_check(not opened.data.manifest.has("revision_head")
		and not opened.data.manifest.has("revision_source_kind"),
		"loader source metadata never becomes authored manifest content")

	var named_snapshot := _snapshot(opened.data)
	named_snapshot.manifest.display_name = "Adapter checkpoint"
	var named: StoreScript.Result = store.save_local(created.head.level_id,
		created.head, named_snapshot, [], StoreScript.SaveKind.NAMED, "Adapter checkpoint")
	if not _check(named.ok, "create a metadata-only named revision: %s" % named.detail):
		_finish()
		return
	var stale := Loader.prepare_local_revision(created.head.level_id, created.head)
	_check(not stale.ok and stale.code == &"stale_head",
		"the loader rejects a stale expected working head")
	var selected_seed := Loader.prepare_local_revision(created.head.level_id,
		named.head, created.head.revision_id)
	_check(selected_seed.ok and selected_seed.data.revision_source_kind == &"seed"
		and selected_seed.data.revision_head.revision_id == created.head.revision_id
		and selected_seed.data.revision_working_head.same_stamp(named.head),
		"a named source can open the immutable seed while retaining the current working stamp")
	var selected_named := Loader.prepare_local_revision(created.head.level_id,
		named.head, named.head.revision_id)
	_check(selected_named.ok and selected_named.data.revision_source_kind == &"named"
		and selected_named.data.manifest.revision_id == named.head.revision_id,
		"an explicit named revision returns the same loader-shaped prepared dictionary")

	var generation_dir := _level_path.path_join(".revisions/commits") \
		.path_join(str(named.head.generation).pad_zeros(StoreScript.GENERATION_WIDTH))
	var latest_manifest_path := generation_dir.path_join("world.json")
	_check(_write_bytes(latest_manifest_path, "{bad".to_utf8_buffer()),
		"corrupt the newest manifest to exercise adapter recovery")
	var recovered := Loader.prepare_local_revision(created.head.level_id)
	_check(recovered.ok and recovered.data.revision_recovered
		and recovered.data.revision_head.recovered
		and recovered.data.revision_head.recovery_generation == named.head.generation,
		"the adapter exposes the effective recovered head and provenance")
	var stale_after_recovery := Loader.prepare_local_revision(created.head.level_id, named.head)
	_check(not stale_after_recovery.ok and stale_after_recovery.code == &"stale_head",
		"a pre-recovery head stamp cannot reopen as current after recovery")
	var escaped := Loader.prepare_local_revision("../" + created.head.level_id)
	_check(not escaped.ok and escaped.code == &"invalid_level_id",
		"the adapter rejects non-UUID and path-escaping level identifiers")
	_check(_reject_linked_world(created.head.level_id),
		"the adapter rejects a UUID child that is a symbolic link")

	print("Authored world revision loader adapter: %d checks, result=%s" %
		[_checks, "PASS" if _ok else "FAIL"])
	_finish()


func _authorize_write(_operation: StringName, _level_id: String) -> bool:
	return _can_write


func _reject_linked_world(valid_level_id: String) -> bool:
	if OS.get_name() not in ["macOS", "Linux", "FreeBSD"]:
		return true
	var local_root := DirAccess.open("user://authored_worlds/local")
	if local_root == null:
		return false
	var linked_id := "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa"
	if linked_id == valid_level_id:
		linked_id = "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb"
	var error := local_root.create_link(_level_path, linked_id)
	if error != OK:
		return false
	_linked_path = ProjectSettings.globalize_path("user://authored_worlds/local").path_join(linked_id)
	var result := Loader.prepare_local_revision(linked_id)
	var rejected := not result.ok and result.code == &"path_rejected"
	local_root.remove(linked_id)
	_linked_path = ""
	return rejected


func _snapshot(data: Dictionary) -> Dictionary:
	var chunks: Dictionary = {}
	for cell: Variant in data.chunks:
		chunks[cell] = data.chunks[cell].duplicate(true)
	return {"manifest": data.manifest.duplicate(true), "chunks": chunks}


func _write_bytes(path: String, bytes: PackedByteArray) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_buffer(bytes)
	file.flush()
	var error := file.get_error()
	file.close()
	return error == OK


func _remove_tree(path: String) -> void:
	if not DirAccess.dir_exists_absolute(path):
		return
	for file: String in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(file))
	for directory: String in DirAccess.get_directories_at(path):
		_remove_tree(path.path_join(directory))
	DirAccess.remove_absolute(path)


func _check(condition: bool, message: String) -> bool:
	_checks += 1
	if not condition:
		_ok = false
		push_error("FAIL: " + message)
	else:
		print("PASS: " + message)
	return condition


func _finish() -> void:
	if not _linked_path.is_empty():
		DirAccess.remove_absolute(_linked_path)
	if not _level_path.is_empty():
		_remove_tree(_level_path)
	quit(0 if _ok else 1)
