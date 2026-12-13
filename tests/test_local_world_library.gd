extends "res://tests/sandboxed_test.gd"

const Library := preload("res://features/world_library/local_world_library.gd")
const Format := preload("res://addons/sh_world_format/world_format.gd")
const Template := preload("res://features/world_library/woodland_world_template.gd")
const LOCAL_ROOT := "user://authored_worlds/local"


class FakeSource extends RefCounted:
	var manifest_bytes: PackedByteArray = PackedByteArray()

	func _init(bytes: PackedByteArray) -> void:
		manifest_bytes = bytes.duplicate()


class FakeHead extends RefCounted:
	var level_id: String = ""
	var revision_id: String = ""
	var display_name: String = ""
	var recovered: bool = false

	func _init(world_id: String, revision: String, name: String, is_recovered: bool = false) -> void:
		level_id = world_id
		revision_id = revision
		display_name = name
		recovered = is_recovered


class FakeStoreResult extends RefCounted:
	var ok: bool = false
	var code: StringName = &"invalid"
	var detail: String = ""
	var head: FakeHead
	var source: FakeSource

	static func success(value_head: FakeHead, value_source: FakeSource) -> FakeStoreResult:
		var result := FakeStoreResult.new()
		result.ok = true
		result.code = &"ok"
		result.head = value_head
		result.source = value_source
		return result

	static func failure(error_code: StringName, message: String, value_head: FakeHead = null) -> FakeStoreResult:
		var result := FakeStoreResult.new()
		result.code = error_code
		result.detail = message
		result.head = value_head
		return result


class FakeStore extends RefCounted:
	const FormatCodec := preload("res://addons/sh_world_format/world_format.gd")

	var worlds: Dictionary = {}
	var inspection_failures: Dictionary = {}
	var create_inputs: Array[Dictionary] = []
	var rename_heads: Array[FakeHead] = []
	var inspect_calls: Array[String] = []
	var created_ids: Array[String] = []
	var next_ids: Array[String] = []
	var next_revisions: Array[String] = []
	var fail_create := false
	var fail_rename := false

	func inspect_local(level_id: String) -> FakeStoreResult:
		inspect_calls.append(level_id)
		if inspection_failures.has(level_id):
			var failed_head: FakeHead = worlds[level_id].head if worlds.has(level_id) else null
			var failure: Dictionary = inspection_failures[level_id]
			return FakeStoreResult.failure(failure.code, failure.detail, failed_head)
		if not worlds.has(level_id):
			return FakeStoreResult.failure(&"source_unavailable", "No committed local head exists.")
		var stored_record: Variant = worlds[level_id]
		if stored_record is FakeStoreResult:
			return stored_record
		if not stored_record is Dictionary:
			return FakeStoreResult.failure(&"store_unavailable", "The fake store record is malformed.")
		var record: Dictionary = stored_record
		return FakeStoreResult.success(record.head, FakeSource.new(record.manifest_bytes))

	func create_local(seed_manifest: Dictionary, chunks: Dictionary) -> FakeStoreResult:
		create_inputs.append({"seed_manifest": seed_manifest.duplicate(true), "chunks": chunks.duplicate(true)})
		if fail_create:
			return FakeStoreResult.failure(&"io_error", "The test write failed.")
		if next_ids.is_empty() or next_revisions.is_empty():
			return FakeStoreResult.failure(&"store_unavailable", "The fake has no identity queued.")
		var world_id: String = next_ids.pop_front()
		var revision_id: String = next_revisions.pop_front()
		if worlds.has(world_id) or not _make_world_directory(world_id):
			return FakeStoreResult.failure(&"world_exists", "The target UUID already exists.")
		var manifest := _complete_manifest(seed_manifest, chunks, world_id, revision_id, null)
		var head := FakeHead.new(world_id, revision_id, str(manifest.display_name))
		worlds[world_id] = {"head": head, "manifest": manifest, "manifest_bytes": FormatCodec.encode_manifest(manifest), "chunks": chunks.duplicate(true)}
		created_ids.append(world_id)
		return FakeStoreResult.success(head, FakeSource.new(worlds[world_id].manifest_bytes))

	func rename_local(level_id: String, expected_head: FakeHead, display_name: String) -> FakeStoreResult:
		if not worlds.has(level_id):
			return FakeStoreResult.failure(&"source_unavailable", "The world is missing.")
		var record: Dictionary = worlds[level_id]
		rename_heads.append(expected_head)
		if fail_rename:
			return FakeStoreResult.failure(&"io_error", "The test write failed.")
		if record.head != expected_head:
			return FakeStoreResult.failure(&"stale_head", "The local head changed.")
		if next_revisions.is_empty():
			return FakeStoreResult.failure(&"store_unavailable", "The fake has no revision queued.")
		var previous_head: FakeHead = record.head
		var revision_id: String = next_revisions.pop_front()
		var manifest: Dictionary = record.manifest.duplicate(true)
		manifest["revision_id"] = revision_id
		manifest["parent_revision_id"] = previous_head.revision_id
		manifest["display_name"] = display_name
		var bytes: PackedByteArray = FormatCodec.encode_manifest(manifest)
		var head := FakeHead.new(level_id, revision_id, display_name, previous_head.recovered)
		worlds[level_id] = {
			"head": head,
			"manifest": manifest,
			"manifest_bytes": bytes,
			"chunks": record.chunks.duplicate(true),
		}
		return FakeStoreResult.success(head, FakeSource.new(bytes))

	func prepare_revision(level_id: String, expected_head: FakeHead) -> Format.Result:
		if not worlds.has(level_id) or worlds[level_id].head != expected_head:
			return Format.Result.failure(&"stale_head", "The selected repository head changed.")
		var parsed := FormatCodec.read_manifest(expected_head_source(level_id).manifest_bytes)
		if not parsed.ok:
			return parsed
		var record: Dictionary = worlds[level_id]
		return FormatCodec.Result.success({
			"manifest": parsed.data.manifest,
			"chunks": record.chunks.duplicate(true),
			"asset_scenes": {},
			"environment_resources": {},
		})

	func expected_head_source(level_id: String) -> FakeSource:
		return FakeSource.new(worlds[level_id].manifest_bytes)

	func _make_world_directory(world_id: String) -> bool:
		var absolute_root := ProjectSettings.globalize_path(LOCAL_ROOT)
		var absolute_world := absolute_root.path_join(world_id)
		if DirAccess.dir_exists_absolute(absolute_world) or FileAccess.file_exists(absolute_world):
			return false
		return DirAccess.make_dir_recursive_absolute(absolute_world) == OK

	func _complete_manifest(seed: Dictionary, chunks: Dictionary, world_id: String,
			revision_id: String, parent_revision_id: Variant) -> Dictionary:
		var manifest: Dictionary = seed.duplicate(true)
		manifest["level_id"] = world_id
		manifest["revision_id"] = revision_id
		manifest["parent_revision_id"] = parent_revision_id
		manifest["chunks"] = []
		var cells: Array[Vector2i] = []
		for key: Variant in chunks.keys():
			cells.append(key as Vector2i)
		cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
			return a.x < b.x if a.x != b.x else a.y < b.y
		)
		for cell: Vector2i in cells:
			var encoded: PackedByteArray = FormatCodec.encode_chunk(chunks[cell])
			var digest: String = FormatCodec.sha256_hex(encoded)
			manifest.chunks.append({
				"cell": [cell.x, cell.y],
				"file": "chunks/%s.json" % digest,
				"sha256": digest,
			})
		return manifest


var _checks := 0
var _failures := 0
var _world_a := ""
var _world_b := ""
var _world_c := ""
var _world_d := ""
var _world_e := ""
var _world_link := ""
var _created_a := ""
var _created_b := ""
var _root_was_present := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_root_was_present = DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(LOCAL_ROOT))
	_world_a = _uuid()
	_world_b = _uuid()
	_world_c = _uuid()
	_world_d = _uuid()
	_world_e = _uuid()
	_world_link = _uuid()
	_created_a = _uuid()
	_created_b = _uuid()
	var staging_name := "staging-%s" % _uuid().left(8)

	var unconfigured := Library.new()
	var unavailable := unconfigured.refresh()
	_check(not unavailable.ok and unavailable.code == &"library_unavailable",
		"An unconfigured library should return an explicit unavailable result.")
	_check(DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(LOCAL_ROOT)) == _root_was_present,
		"An unconfigured refresh should not create or remove the local library root.")

	var store := FakeStore.new()
	_active_store = store
	store.worlds[_world_a] = _valid_record(_world_a, "Willow Bend", false)
	store.worlds[_world_b] = FakeStoreResult.failure(&"chunk_unavailable", "A payload is missing.")
	store.worlds[_world_c] = _valid_record(_world_c, "Unsupported Meadow", false, "environment.unknown")
	store.worlds[_world_d] = _valid_record(_world_d, "Amber Grove", true)
	store.worlds[_world_e] = _valid_record(_world_e, "Broken Manifest", false)
	store.worlds[_world_e].manifest_bytes = "{".to_utf8_buffer()
	store.inspection_failures[_world_c] = {"code": &"missing_environment", "detail": "No compatible environment preset exists."}
	store.next_ids = [_created_a, _created_b]
	store.next_revisions = [_uuid(), _uuid(), _uuid()]
	if not _make_directory(_world_a) or not _make_directory(_world_b) \
			or not _make_directory(_world_c) or not _make_directory(_world_d) \
			or not _make_directory(_world_e):
		_check(false, "Create unique direct UUID directories for the scratch library.")
		_finish()
		return
	var local_absolute := ProjectSettings.globalize_path(LOCAL_ROOT)
	var local_directory := DirAccess.open(LOCAL_ROOT)
	var link_error := local_directory.create_link(
		local_absolute.path_join(_world_a), local_absolute.path_join(_world_link)
	)
	if not _check(link_error == OK, "Create a linked UUID child pointing at a neighboring valid world."):
		_finish()
		return
	var staging_error := DirAccess.make_dir_recursive_absolute(local_absolute.path_join(staging_name))
	if not _check(staging_error == OK, "Create an uncommitted non-UUID staging directory."):
		_finish()
		return

	var library := Library.new(store, Callable(self, "_prepare_local_revision"))
	_check(library.template_options().size() == 2,
		"The library should expose the two approved Woodland sizes.")
	var refreshed := library.refresh()
	if not _check(refreshed.ok, "Refresh should discover local directories: %s" % refreshed.detail):
		_finish()
		return
	var entries: Array[Library.Entry] = refreshed.data.entries
	_check(entries.size() == 6, "Only five worlds and the linked UUID child should be visible; staging is ignored.")
	_check(entries[0].world_id == _world_d and entries[0].display_name == "Amber Grove",
		"Readable entries should sort by display name.")
	var valid := _find_entry(entries, _world_a)
	_check(valid != null and valid.can_open and valid.can_rename and valid.bounds_text == "128 × 128 m"
		and valid.environment_text == "Woodland" and valid.status_text.is_empty(),
		"A compatible four-cell head should expose its validated summary.")
	var recovered := _find_entry(entries, _world_d)
	_check(recovered != null and recovered.can_open and recovered.status_text.contains("Recovered"),
		"A recovered head should be readable without acknowledging or mutating recovery state.")
	_check(recovered != null and not recovered.can_rename,
		"A recovered head should block writes until the store's explicit acknowledgement flow exists.")
	var recovery_write := library.rename(_world_d, "Recovered Rename")
	_check(not recovery_write.ok and recovery_write.code == &"recovery_ack_required",
		"The library should not acknowledge recovery implicitly through rename.")
	var incompatible := _find_entry(entries, _world_c)
	_check(incompatible != null and not incompatible.can_open and not incompatible.can_rename
		and incompatible.display_name == "Unsupported Meadow" and incompatible.status_text.contains("content"),
		"A failed inspection should retain its safe name and disable both actions.")
	var missing := _find_entry(entries, _world_b)
	_check(missing != null and not missing.can_open and not missing.can_rename
		and missing.display_name.begins_with("Unavailable world"),
		"A missing committed head should get a safe fallback row without blocking its neighbours.")
	var corrupt := _find_entry(entries, _world_e)
	_check(corrupt != null and not corrupt.can_open and not corrupt.can_rename
		and corrupt.display_name == "Broken Manifest",
		"A corrupt manifest should remain visible with its safe head name and both actions disabled.")
	var linked := _find_entry(entries, _world_link)
	_check(linked != null and not linked.can_open and not linked.can_rename
		and linked.status_text.contains("inside your authored worlds folder"),
		"A linked UUID directory should be shown as unavailable.")
	_check(not store.inspect_calls.has(_world_link),
		"Discovery must not follow or inspect a linked UUID directory.")
	_check(not store.inspect_calls.has(staging_name),
		"Discovery must ignore unpublished staging directories.")
	var blocked_rename := library.rename(_world_c, "Unsupported Rename")
	_check(not blocked_rename.ok and blocked_rename.code == &"world_not_found" and store.rename_heads.is_empty(),
		"A failed-inspection row should not retain an observed head or reach the rename store call.")
	var blocked_corrupt_rename := library.rename(_world_e, "Corrupt Rename")
	_check(not blocked_corrupt_rename.ok and blocked_corrupt_rename.code == &"world_not_found"
		and store.rename_heads.is_empty(),
		"A corrupt-inspection row should not retain an observed head or reach the rename store call.")
	_check(library.user_message(&"stale_head") == "This world changed. Refresh the library and try again.",
		"Stale heads should have a concise refresh message.")
	_check(library.user_message(&"create_failed").contains("Saving")
		and library.user_message(&"rename_failed").contains("Saving")
		and not library.user_message(&"create_failed").contains("open"),
		"Create and rename failures should describe saving, not opening.")

	var prepared := library.prepare_launch(_world_a)
	_check(prepared.ok and prepared.data.manifest.level_id == _world_a,
		"Play should pass the selected UUID and observed head to the injected shared adapter.")
	_check(_prepared_world_ids == [_world_a], "The shared adapter should prepare only the selected world.")
	var rejected := library.prepare_launch(_world_c)
	_check(not rejected.ok and _prepared_world_ids == [_world_a],
		"An incompatible entry should not invoke the shared preparation adapter.")

	var old_head: FakeHead = store.worlds[_world_a].head
	store.worlds[_world_a].head = FakeHead.new(_world_a, _uuid(), "A concurrent name")
	var stale_launch := library.prepare_launch(_world_a)
	_check(not stale_launch.ok and stale_launch.code == &"stale_head",
		"A head change after inspection should fail launch preparation as stale.")
	var stale_rename := library.rename(_world_a, "Stale Rename")
	_check(not stale_rename.ok and stale_rename.code == &"stale_head" and store.worlds[_world_a].head.display_name == "A concurrent name",
		"A stale rename should leave the newer store head untouched.")
	_check(library.user_message(stale_rename.code) == "This world changed. Refresh the library and try again.",
		"A stale rename should show the refresh guidance.")
	store.worlds[_world_a].head = old_head
	_check(library.refresh().ok, "Refresh should replace the observed heads after a stale request.")
	store.fail_create = true
	var failed_create := library.create("Unwritten World", Template.Size.SMALL)
	_check(not failed_create.ok and failed_create.code == &"create_failed"
		and library.user_message(failed_create.code).contains("Saving"),
		"A store create error should use save-oriented failure copy.")
	store.fail_create = false
	store.fail_rename = true
	var failed_rename := library.rename(_world_a, "Unwritten Rename")
	_check(not failed_rename.ok and failed_rename.code == &"rename_failed"
		and library.user_message(failed_rename.code).contains("Saving"),
		"A store rename error should use save-oriented failure copy.")
	store.fail_rename = false

	var created := library.create("  New Woodland  ", Template.Size.SMALL)
	_check(created.ok and created.data.world_id == _created_a,
		"Create should trim the name and return the store-assigned UUID after readback.")
	if created.ok:
		var created_record: Dictionary = store.worlds[_created_a]
		_check(created_record.manifest.display_name == "New Woodland"
			and created_record.chunks.size() == 1
			and not store.create_inputs[0].seed_manifest.has("level_id")
			and not store.create_inputs[0].seed_manifest.has("revision_id"),
			"Create should supply independent template input and leave identity/index ownership with the store.")
		var renamed := library.rename(_created_a, "Willow Corner")
		_check(renamed.ok and renamed.data.world_id == _created_a,
			"Rename should preserve the stable UUID and report successful readback.")
		var renamed_record: Dictionary = store.worlds[_created_a]
		_check(renamed_record.head.display_name == "Willow Corner"
			and renamed_record.manifest.parent_revision_id != null
			and renamed_record.manifest.revision_id != renamed_record.manifest.parent_revision_id,
			"Rename should pass the observed head and expose the committed metadata revision.")
		var created_again := library.create("Standard Woodland", Template.Size.STANDARD)
		_check(created_again.ok and created_again.data.world_id == _created_b,
			"A second create should receive an independent local identity.")
		if created_again.ok:
			_check(store.worlds[_created_b].chunks.size() == 4
				and store.worlds[_created_a].chunks.size() == 1
				and _created_a != _created_b,
				"Two worlds from one template should retain separate cell snapshots and IDs.")
	var offline_reopen := Library.new(store, Callable(self, "_prepare_local_revision"))
	var reopened := offline_reopen.refresh()
	_check(reopened.ok and _find_entry(reopened.data.entries, _created_a) != null
		and _find_entry(reopened.data.entries, _created_b) != null,
		"A fresh library instance should rediscover committed worlds offline.")

	_finish()


var _prepared_world_ids: Array[String] = []


func _prepare_local_revision(world_id: String, expected_head: FakeHead) -> Format.Result:
	_prepared_world_ids.append(world_id)
	var store := _active_store
	return store.prepare_revision(world_id, expected_head)


var _active_store: FakeStore


func _valid_record(world_id: String, display_name: String, recovered: bool,
		environment_id: String = "environment.woodland") -> Dictionary:
	var snapshot: Dictionary = Template.build_initial_snapshot(Template.Size.STANDARD, display_name)
	var seed: Dictionary = snapshot.seed_manifest.duplicate(true)
	seed.environment.preset_id = environment_id
	var revision_id := _uuid()
	var manifest := _complete_manifest(seed, snapshot.chunks, world_id, revision_id, null)
	var source_bytes: PackedByteArray = Format.encode_manifest(manifest)
	if source_bytes.is_empty():
		# The shared codec intentionally accepts syntactically valid but unknown
		# environment IDs only as raw input; read_manifest normalizes the manifest.
		source_bytes = JSON.stringify(manifest).to_utf8_buffer()
	return {
		"head": FakeHead.new(world_id, revision_id, display_name, recovered),
		"manifest": manifest,
		"manifest_bytes": source_bytes,
		"chunks": snapshot.chunks.duplicate(true),
	}


func _complete_manifest(seed: Dictionary, chunks: Dictionary, world_id: String,
		revision_id: String, parent_revision_id: Variant) -> Dictionary:
	var manifest: Dictionary = seed.duplicate(true)
	manifest["level_id"] = world_id
	manifest["revision_id"] = revision_id
	manifest["parent_revision_id"] = parent_revision_id
	manifest["chunks"] = []
	var cells: Array[Vector2i] = []
	for key: Variant in chunks.keys():
		cells.append(key as Vector2i)
	cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return a.x < b.x if a.x != b.x else a.y < b.y
	)
	for cell: Vector2i in cells:
		var encoded: PackedByteArray = Format.encode_chunk(chunks[cell])
		var digest: String = Format.sha256_hex(encoded)
		manifest.chunks.append({
			"cell": [cell.x, cell.y],
			"file": "chunks/%s.json" % digest,
			"sha256": digest,
		})
	return manifest


func _find_entry(entries: Array, world_id: String) -> Library.Entry:
	for entry_value: Variant in entries:
		var entry := entry_value as Library.Entry
		if entry != null and entry.world_id == world_id:
			return entry
	return null


func _make_directory(world_id: String) -> bool:
	var absolute_path := ProjectSettings.globalize_path(LOCAL_ROOT).path_join(world_id)
	if DirAccess.dir_exists_absolute(absolute_path) or FileAccess.file_exists(absolute_path):
		return false
	return DirAccess.make_dir_recursive_absolute(absolute_path) == OK


func _uuid() -> String:
	var bytes := Crypto.new().generate_random_bytes(16)
	if bytes.size() != 16:
		return "00000000-0000-4000-8000-%012d" % (Time.get_ticks_usec() % 1000000000000)
	bytes[6] = (bytes[6] & 0x0f) | 0x40
	bytes[8] = (bytes[8] & 0x3f) | 0x80
	var hex := bytes.hex_encode()
	return "%s-%s-%s-%s-%s" % [hex.substr(0, 8), hex.substr(8, 4), hex.substr(12, 4), hex.substr(16, 4), hex.substr(20, 12)]


func _check(condition: bool, message: String) -> bool:
	_checks += 1
	if not condition:
		_failures += 1
		push_error("FAIL: %s" % message)
		return false
	return true


func _finish() -> void:
	print("Local world library: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)
