class_name LocalWorldLibrary
extends RefCounted
## Game-side projection and commands for committed local world revisions.
## The revision store owns authored files; the shared loader owns preparation.

const WorldFormat := preload("res://addons/sh_world_format/world_format.gd")
const WorldLoader := preload("res://features/world_loading/authored_world_loader.gd")
const LOCAL_ROOT := WorldLoader.LOCAL_REVISION_ROOT
const WorldCatalog := preload("res://features/world_loading/authored_world_catalog.gd")
const WoodlandTemplate := preload("res://features/world_library/woodland_world_template.gd")


class Entry extends RefCounted:
	## Presentation-only summary. Opaque repository heads remain library-owned.
	var world_id: String = ""
	var display_name: String = ""
	var bounds_text: String = ""
	var environment_text: String = ""
	var status_text: String = ""
	var can_open: bool = false
	var can_rename: bool = false


var _store: RefCounted
var _prepare_local_revision: Callable
var _observed_heads: Dictionary = {}
var _entries_by_id: Dictionary = {}


func _init(store: RefCounted = null, prepare_local_revision: Callable = Callable()) -> void:
	_store = store
	_prepare_local_revision = prepare_local_revision


## Returns the game-owned template choices in the shape consumed by My Worlds.
func template_options() -> Array[Dictionary]:
	return WoodlandTemplate.size_options()


## Discovers canonical UUID directories, then asks the store for each committed
## head. A missing root is an empty library; this method never creates it.
func refresh() -> WorldFormat.Result:
	_observed_heads.clear()
	_entries_by_id.clear()
	if not _store_has_method("inspect_local"):
		return _unavailable_result(&"library_unavailable", "The local revision store is not configured.")
	var scan := _scan_local_directories()
	if not scan.ok:
		return scan
	var entries: Array[Entry] = []
	for directory: Dictionary in scan.data.directories:
		var world_id: String = directory.world_id
		var entry: Entry
		if bool(directory.get("is_link", false)):
			entry = _failed_entry(world_id, &"linked_source_path")
		else:
			var inspected := _inspect_entry(world_id)
			if inspected.ok:
				entry = inspected.data.entry
				_observed_heads[world_id] = inspected.data.head
			else:
				var observed_head: Variant = _store_head(inspected.data.get("store_result", null))
				entry = _failed_entry(
					world_id, inspected.code, observed_head
				)
		if entry == null:
			continue
		entries.append(entry)
		_entries_by_id[world_id] = entry
	entries.sort_custom(_entry_sort_before)
	return WorldFormat.Result.success({"entries": entries})


## Creates an independent Woodland seed. The store assigns IDs, encodes the
## revision and publishes it; a successful store result is read back before the
## caller receives the new UUID.
func create(world_name: String, size_id: int) -> WorldFormat.Result:
	if not _store_has_method("create_local") or not _store_has_method("inspect_local"):
		return _unavailable_result(&"library_unavailable", "The local revision store is not configured.")
	var name_result := _validated_name(world_name)
	if not name_result.ok:
		return name_result
	var snapshot: Dictionary = WoodlandTemplate.build_initial_snapshot(size_id, name_result.data.name)
	if snapshot.is_empty():
		return _unavailable_result(&"invalid_template_size", "Choose one of the available Woodland sizes.")

	var stored: Variant = _store.call("create_local", snapshot.seed_manifest, snapshot.chunks)
	if not _store_result_ok(stored):
		return _operation_failure(stored, &"create_failed")
	var head: Variant = _store_head(stored)
	var world_id := str(_property(head, "level_id", ""))
	if not WorldFormat.is_canonical_uuid(world_id):
		return _unavailable_result(&"invalid_store_result", "The new world did not receive a valid local identity.")

	var readback := _inspect_entry(world_id)
	if not readback.ok:
		return WorldFormat.Result.failure(&"create_readback_failed", "The new world could not be read after it was saved.")
	_observed_heads[world_id] = readback.data.head
	_entries_by_id[world_id] = readback.data.entry
	return WorldFormat.Result.success({"world_id": world_id})


## Commits a name change against the exact head observed during refresh.
func rename(world_id: String, new_name: String) -> WorldFormat.Result:
	if not _store_has_method("rename_local") or not _store_has_method("inspect_local"):
		return _unavailable_result(&"library_unavailable", "The local revision store is not configured.")
	if not WorldFormat.is_canonical_uuid(world_id) or not _observed_heads.has(world_id):
		return WorldFormat.Result.failure(&"world_not_found", "Refresh the local library before renaming this world.")
	var entry := _entries_by_id.get(world_id) as Entry
	if entry == null:
		return WorldFormat.Result.failure(&"world_not_found", "Refresh the local library before renaming this world.")
	if bool(_property(_observed_heads[world_id], "recovered", false)):
		return WorldFormat.Result.failure(&"recovery_ack_required", "The recovered world must be acknowledged by the store before it can be renamed.")
	if not entry.can_rename:
		return WorldFormat.Result.failure(&"world_unavailable", "This world cannot be renamed in its current state.")
	var name_result := _validated_name(new_name)
	if not name_result.ok:
		return name_result

	var expected_head: Variant = _observed_heads[world_id]
	var stored: Variant = _store.call("rename_local", world_id, expected_head, name_result.data.name)
	if not _store_result_ok(stored):
		return _operation_failure(stored, &"rename_failed")
	var readback := _inspect_entry(world_id)
	if not readback.ok:
		return WorldFormat.Result.failure(&"rename_readback_failed", "The renamed world could not be read after it was saved.")
	_observed_heads[world_id] = readback.data.head
	_entries_by_id[world_id] = readback.data.entry
	return WorldFormat.Result.success({"world_id": world_id})


## Prepares the current local revision through the injected #162/#161 adapter.
## The observed head is passed back so a concurrent change fails as stale.
func prepare_launch(world_id: String) -> WorldFormat.Result:
	if not _store_has_method("inspect_local"):
		return _unavailable_result(&"library_unavailable", "The local revision store is not configured.")
	if not _prepare_local_revision.is_valid():
		return _unavailable_result(&"world_loader_unavailable", "The shared local-world loader is not configured.")
	if not WorldFormat.is_canonical_uuid(world_id) or not _observed_heads.has(world_id):
		return WorldFormat.Result.failure(&"world_not_found", "Refresh the local library and select a world to open.")
	var entry := _entries_by_id.get(world_id) as Entry
	if entry == null or not entry.can_open:
		return WorldFormat.Result.failure(&"world_unavailable", "This world cannot be opened in its current state.")

	var prepared: Variant = _prepare_local_revision.call(world_id, _observed_heads[world_id])
	if not _is_result(prepared):
		return _unavailable_result(&"world_loader_unavailable", "The shared local-world loader returned no preparation result.")
	if not bool(_property(prepared, "ok", false)):
		return WorldFormat.Result.failure(
			StringName(str(_property(prepared, "code", &"world_unavailable"))),
			str(_property(prepared, "detail", "The selected world could not be prepared."))
		)
	var data: Variant = _property(prepared, "data", {})
	if not data is Dictionary or data.is_empty():
		return _unavailable_result(&"world_loader_unavailable", "The shared local-world loader returned an empty preparation.")
	var manifest: Variant = data.get("manifest")
	if not manifest is Dictionary or str(manifest.get("level_id", "")) != world_id:
		return _unavailable_result(&"world_identity_mismatch", "The prepared world did not match the selected local identity.")
	return WorldFormat.Result.success(data.duplicate(false))


## Maps internal and shared diagnostics to short, safe Atlas copy.
func user_message(code: StringName) -> String:
	match code:
		&"library_unavailable":
			return "Your local worlds could not be read. Try again."
		&"invalid_world_name":
			return "Enter a name with 1 to %d characters." % WorldFormat.MAX_DISPLAY_NAME_LENGTH
		&"invalid_template_size":
			return "Choose one of the available Woodland sizes."
		&"world_not_found", &"world_unavailable":
			return "This world is unavailable. Refresh the library and try again."
		&"stale_head":
			return "This world changed. Refresh the library and try again."
		&"create_failed", &"rename_failed", &"create_readback_failed", &"rename_readback_failed":
			return "Saving this world failed. Try again."
		&"unauthorized":
			return "Local worlds can only be changed while playing solo."
		&"invalid_store_result", &"world_loader_unavailable", &"world_identity_mismatch":
			return "This world could not be prepared. Your current world is unchanged. Try again."
		&"recovery_ack_required":
			return "A recovered world must be acknowledged before it can be changed."
		&"recovered_revision":
			return "Recovered the last complete version."
		_:
			return WorldLoader.user_message(code)


func _scan_local_directories() -> WorldFormat.Result:
	var user_directory := DirAccess.open("user://")
	if user_directory == null:
		return _unavailable_result(&"source_unavailable", "The local data directory is unavailable.")
	if user_directory.is_link("authored_worlds"):
		return WorldFormat.Result.failure(&"linked_source_path", "The local worlds root cannot be a symbolic link or junction.")

	var worlds_directory := DirAccess.open("user://authored_worlds")
	if worlds_directory == null:
		if _path_exists("user://authored_worlds"):
			return _unavailable_result(&"source_unavailable", "The local worlds root could not be opened.")
		return WorldFormat.Result.success({"directories": []})
	if worlds_directory.is_link("local"):
		return WorldFormat.Result.failure(&"linked_source_path", "The local library root cannot be a symbolic link or junction.")

	var local_directory := DirAccess.open(LOCAL_ROOT)
	if local_directory == null:
		if worlds_directory.dir_exists("local") or worlds_directory.file_exists("local"):
			return _unavailable_result(&"source_unavailable", "The local library root could not be opened.")
		return WorldFormat.Result.success({"directories": []})

	var directories: Array[Dictionary] = []
	for directory_name: String in local_directory.get_directories():
		if not WorldFormat.is_canonical_uuid(directory_name):
			continue
		directories.append({"world_id": directory_name, "is_link": local_directory.is_link(directory_name)})
	directories.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return str(a.world_id) < str(b.world_id)
	)
	return WorldFormat.Result.success({"directories": directories})


func _inspect_entry(world_id: String) -> WorldFormat.Result:
	var store_result: Variant = _store.call("inspect_local", world_id)
	if not _is_result(store_result):
		return WorldFormat.Result.failure(&"store_unavailable", "The local revision store returned no inspection result.")
	if not bool(_property(store_result, "ok", false)):
		var failure := _failure_from_store(store_result, &"source_unavailable")
		failure.data["store_result"] = store_result
		return failure

	var head: Variant = _store_head(store_result)
	if head == null or str(_property(head, "level_id", "")) != world_id:
		return WorldFormat.Result.failure(&"world_identity_mismatch", "The inspected head did not match its UUID directory.")
	var source: Variant = _property(store_result, "source", null)
	var manifest_bytes: Variant = _property(source, "manifest_bytes", PackedByteArray())
	if not manifest_bytes is PackedByteArray or manifest_bytes.is_empty():
		var source_failure := WorldFormat.Result.failure(&"manifest_unavailable", "The inspected revision has no readable manifest snapshot.")
		source_failure.data["store_result"] = store_result
		return source_failure
	var parsed := WorldFormat.read_manifest(manifest_bytes)
	if not parsed.ok:
		var parse_failure := WorldFormat.Result.failure(parsed.code, parsed.detail)
		parse_failure.data["store_result"] = store_result
		return parse_failure
	var manifest: Dictionary = parsed.data.manifest
	if manifest.level_id != world_id:
		var identity_failure := WorldFormat.Result.failure(&"world_identity_mismatch", "The manifest identity did not match its UUID directory.")
		identity_failure.data["store_result"] = store_result
		return identity_failure
	var head_name := str(_property(head, "display_name", ""))
	if head_name.strip_edges().is_empty() or head_name != manifest.display_name:
		var name_failure := WorldFormat.Result.failure(&"world_identity_mismatch", "The inspected head and manifest name did not match.")
		name_failure.data["store_result"] = store_result
		return name_failure

	var environment_id: String = str(manifest.environment.preset_id)
	var recovered := bool(_property(head, "recovered", false))
	var entry := Entry.new()
	entry.world_id = world_id
	entry.display_name = manifest.display_name
	entry.bounds_text = _bounds_text(manifest.bounds_cells)
	entry.environment_text = "Woodland" if WorldCatalog.has_environment(environment_id) else "Unknown environment"
	entry.can_open = true
	entry.can_rename = not recovered
	if recovered:
		entry.status_text = user_message(&"recovered_revision")
	return WorldFormat.Result.success({"entry": entry, "head": head})


func _failed_entry(world_id: String, code: StringName, head: Variant = null) -> Entry:
	var entry := Entry.new()
	entry.world_id = world_id
	var stored_name := str(_property(head, "display_name", "")).strip_edges()
	if not _is_safe_display_name(stored_name):
		stored_name = ""
	entry.display_name = stored_name if not stored_name.is_empty() else "Unavailable world %s" % world_id.left(8)
	entry.status_text = user_message(code)
	entry.can_open = false
	entry.can_rename = false
	return entry


func _validated_name(value: String) -> WorldFormat.Result:
	var normalized := value.strip_edges()
	if not _is_safe_display_name(normalized):
		return _unavailable_result(&"invalid_world_name", "World names must contain 1 to %d characters." % WorldFormat.MAX_DISPLAY_NAME_LENGTH)
	return WorldFormat.Result.success({"name": normalized})


func _is_safe_display_name(value: String) -> bool:
	if value.is_empty() or value.length() > WorldFormat.MAX_DISPLAY_NAME_LENGTH:
		return false
	for index in value.length():
		var character := value.unicode_at(index)
		if character < 32 or character == 127:
			return false
	return true


func _bounds_text(bounds: Dictionary) -> String:
	var minimum: Array = bounds.get("min", [0, 0])
	var maximum: Array = bounds.get("max", [0, 0])
	var width_m: int = (int(maximum[0]) - int(minimum[0]) + 1) * int(WorldFormat.CELL_SIZE_M)
	var depth_m: int = (int(maximum[1]) - int(minimum[1]) + 1) * int(WorldFormat.CELL_SIZE_M)
	return "%d × %d m" % [width_m, depth_m]


func _entry_sort_before(a: Entry, b: Entry) -> bool:
	var a_key := a.display_name.to_lower()
	var b_key := b.display_name.to_lower()
	return a.world_id < b.world_id if a_key == b_key else a_key < b_key


func _store_has_method(method_name: StringName) -> bool:
	return _store != null and _store.has_method(method_name)


func _store_head(result: Variant) -> Variant:
	return _property(result, "head", null)


func _store_result_ok(result: Variant) -> bool:
	return _is_result(result) and bool(_property(result, "ok", false))


func _failure_from_store(result: Variant, fallback_code: StringName) -> WorldFormat.Result:
	var code_value: Variant = _property(result, "code", fallback_code)
	var code := StringName(str(code_value))
	var detail := str(_property(result, "detail", "The local world operation did not complete."))
	return WorldFormat.Result.failure(code, detail)


func _operation_failure(result: Variant, operation_code: StringName) -> WorldFormat.Result:
	var failure := _failure_from_store(result, operation_code)
	if failure.code in [&"stale_head", &"recovery_ack_required", &"unauthorized"]:
		return failure
	var wrapped := WorldFormat.Result.failure(operation_code, failure.detail)
	wrapped.data["store_code"] = failure.code
	return wrapped


func _is_result(value: Variant) -> bool:
	return value is Object or value is Dictionary and value.has("ok")


func _property(value: Variant, property_name: String, fallback: Variant) -> Variant:
	if value is Dictionary:
		return value.get(property_name, fallback)
	if value is Object:
		return value.get(property_name)
	return fallback


func _path_exists(path: String) -> bool:
	var absolute_path := ProjectSettings.globalize_path(path)
	return DirAccess.dir_exists_absolute(absolute_path) or FileAccess.file_exists(absolute_path)


func _unavailable_result(code: StringName, detail: String) -> WorldFormat.Result:
	return WorldFormat.Result.failure(code, detail)
