class_name AuthoredWorldLoader
extends RefCounted
## Reads a complete, data-only revision and hands it to one shared Chibi entry.
## Every source is resolved through a fixed caller-owned root; world bytes can
## name stable catalog IDs but never Godot resources, scripts, or directories.

const BUNDLED_ROOT := "res://authored_worlds"
const LOCAL_ROOT := "user://authored_worlds"
const ROOT_SCRIPT_PATH := "res://features/world_loading/authored_world_root.gd"
const MAX_LOCAL_DIRECTORY_LENGTH := 64
const LOCAL_REVISION_ROOT := "user://authored_worlds/local"

const WorldFormat := preload("res://addons/sh_world_format/world_format.gd")
const WorldCatalog := preload("res://features/world_loading/authored_world_catalog.gd")
const PaintedGrass := preload("res://features/vegetation/painted_grass/painted_grass_runtime.gd")
const WorldRevisionStore := preload("res://features/world_authoring/revisions/world_revision_store.gd")


## Fresh plain-data catalog for sh_world_format consumers such as revision
## composition. It intentionally does not load the catalog's game resources.
static func game_catalog() -> Dictionary:
	return WorldCatalog.format_catalog()


## Resolve the exact trusted bundle root for a curated Atlas pin. Pinned
## resource files are read with FileAccess so the same code works from a PCK.
static func prepare_pinned(pin: Dictionary) -> WorldFormat.Result:
	if not _has_exact_pin_keys(pin):
		return WorldFormat.Result.failure(&"invalid_pin", "Curated pin fields must be source_key, level_id, revision_id, and manifest_sha256.")
	var source_key: String = pin.source_key
	if not _valid_source_key(source_key):
		return WorldFormat.Result.failure(&"invalid_pin", "Curated source key is not a safe bundle identifier.")
	var source_root := BUNDLED_ROOT.path_join(source_key)
	return _prepare_from_root(source_root, &"pinned", pin)


## Opens only user://authored_worlds/<one-directory>. No caller-selected
## absolute paths or additional path components are accepted.
static func prepare_local(root_path: String) -> WorldFormat.Result:
	var normalized := root_path.strip_edges().replace("\\", "/")
	if normalized.ends_with("/"):
		normalized = normalized.trim_suffix("/")
	var matcher := RegEx.new()
	matcher.compile("^user://authored_worlds/([a-z0-9_][a-z0-9_-]{0,%d})$" % (MAX_LOCAL_DIRECTORY_LENGTH - 1))
	var match_result := matcher.search(normalized)
	if match_result == null:
		return WorldFormat.Result.failure(&"source_outside_allowed_root", "Local worlds must be a single directory directly under user://authored_worlds/.")
	var local_problem := _local_source_problem(normalized)
	if local_problem != &"ok":
		if local_problem == &"source_unavailable":
			return WorldFormat.Result.failure(local_problem, "The selected local world or its required chunks directory is unavailable.")
		return WorldFormat.Result.failure(&"linked_source_path", "Local world directories and their manifest/chunk files cannot be symbolic links, junctions, or reparse points.")
	return _prepare_from_root(normalized, &"local", {})


## Compose the game's canonical revision store. The caller supplies the
## session's write authority; the shared loader always supplies format,
## catalog, and containment policy.
static func local_revision_store(authorize_write: Callable = Callable()) -> WorldRevisionStore:
	var write_authority := authorize_write
	if not write_authority.is_valid():
		write_authority = Callable(AuthoredWorldLoader, "_deny_revision_write")
	var codec := {
		&"read_manifest": Callable(WorldFormat, "read_manifest"),
		&"read_level": Callable(WorldFormat, "read_level"),
		&"encode_manifest": Callable(WorldFormat, "encode_manifest"),
		&"encode_chunk": Callable(WorldFormat, "encode_chunk"),
		&"required_catalog_minor_for_chunk": Callable(WorldCatalog,
			"required_catalog_minor_for_chunk"),
		&"required_schema_version_for_chunk": Callable(WorldFormat, "required_schema_version_for_chunk"),
	}
	return WorldRevisionStore.new(codec, WorldCatalog.format_catalog(), write_authority,
		Callable(AuthoredWorldLoader, "_revision_path_guard"), LOCAL_REVISION_ROOT)


## Resolve a local working head or a selected seed/named revision through the
## same versioned validator and asset preparation used by curated sources.
## Returned revision fields are loader metadata, never additions to the format
## manifest. An empty `revision_id` selects the effective working head.
static func prepare_local_revision(level_id: String,
		expected: WorldRevisionStore.Head = null,
		revision_id: String = "") -> WorldFormat.Result:
	if not WorldFormat.is_canonical_uuid(level_id):
		return WorldFormat.Result.failure(&"invalid_level_id", "Local revision IDs must be canonical UUIDs.")
	var store := local_revision_store()
	var resolved: WorldRevisionStore.Result = store.resolve_local(level_id, expected, revision_id)
	if not resolved.ok:
		return WorldFormat.Result.failure(resolved.code, resolved.detail)
	if resolved.source == null or resolved.head == null:
		return WorldFormat.Result.failure(&"source_unavailable", "The selected local revision has no readable source.")
	var source: WorldRevisionStore.Source = resolved.source
	var logical_root := LOCAL_REVISION_ROOT.path_join(level_id)
	var prepared := _prepare_from_source(source.manifest_bytes, source.read_chunk,
		&"revision", logical_root, {}, [])
	if not prepared.ok:
		return prepared
	var data: Dictionary = prepared.data.duplicate(false)
	var working_head := resolved.head.copy()
	if resolved.details.get("working_head") is Dictionary:
		working_head = WorldRevisionStore.Head.new(resolved.details.working_head)
	var baseline := prepare_local_seed(level_id, working_head)
	if not baseline.ok:
		return baseline
	data["terrain_baseline_snapshot"] = baseline.data.snapshot
	data["terrain_seed_revision_id"] = baseline.data.seed_revision_id
	var selected_kind := &"working" if revision_id.is_empty() else resolved.head.kind
	data["revision_head"] = resolved.head.copy()
	data["revision_recovered"] = resolved.head.recovered
	data["revision_source_kind"] = selected_kind
	data["revision_working_head"] = working_head
	data["revision_working_recovered"] = working_head.recovered
	return WorldFormat.Result.success(data)


## Resolve the immutable generation-zero source by its explicit revision UUID.
## This is a read-only helper; it never makes the current head the baseline.
static func prepare_local_seed(level_id: String,
		expected_working_head: WorldRevisionStore.Head = null) -> WorldFormat.Result:
	if not WorldFormat.is_canonical_uuid(level_id):
		return WorldFormat.Result.failure(&"invalid_level_id", "Local seed lookup requires a canonical level UUID.")
	var store := local_revision_store()
	var inspected: WorldRevisionStore.Result = store.inspect_local(level_id)
	if not inspected.ok or inspected.head == null:
		return WorldFormat.Result.failure(inspected.code, inspected.detail)
	if expected_working_head != null and not expected_working_head.same_stamp(inspected.head):
		return WorldFormat.Result.failure(&"stale_head", "The local world changed before its immutable seed was resolved.")
	var seed_revision_id := ""
	for revision_variant: Variant in inspected.details.get("available_revisions", []):
		if revision_variant is Dictionary and StringName(revision_variant.get("kind", &"")) == &"seed":
			seed_revision_id = str(revision_variant.get("revision_id", ""))
			break
	if not WorldFormat.is_canonical_uuid(seed_revision_id):
		return WorldFormat.Result.failure(&"baseline_unavailable", "The local world has no selectable immutable seed revision.")
	var resolved: WorldRevisionStore.Result = store.resolve_local(level_id,
		inspected.head, seed_revision_id)
	if not resolved.ok:
		return WorldFormat.Result.failure(resolved.code, resolved.detail)
	if resolved.head == null or resolved.head.kind != &"seed" \
			or resolved.head.revision_id != seed_revision_id:
		return WorldFormat.Result.failure(&"baseline_unavailable", "Explicit seed resolution returned a different revision.")
	var source_data: Dictionary = resolved.details.get("data", {})
	if not source_data.get("manifest") is Dictionary or not source_data.get("chunks") is Dictionary:
		return WorldFormat.Result.failure(&"baseline_unavailable", "The immutable seed did not return a validated snapshot.")
	return WorldFormat.Result.success({
		"seed_revision_id": seed_revision_id,
		"snapshot": {
			"manifest": source_data.manifest,
			"chunks": source_data.chunks.duplicate(false),
		},
	})


## Build a complete inactive candidate inside a private physics/render world.
## A failed stage always removes its host and never creates a WorldSession.
static func stage(prepared: Dictionary, tree: SceneTree) -> WorldFormat.Result:
	if tree == null or tree.root == null:
		return WorldFormat.Result.failure(&"tree_unavailable", "The SceneTree is unavailable.")
	var manifest: Variant = prepared.get("manifest")
	var chunks: Variant = prepared.get("chunks")
	if not manifest is Dictionary or not chunks is Dictionary or chunks.is_empty():
		return WorldFormat.Result.failure(&"invalid_prepared_world", "Stage requires a validated manifest and chunk snapshot.")
	if chunks.size() > 64:
		return WorldFormat.Result.failure(&"world_runtime_limit", "This runtime supports up to 64 resident Terrain3D cells per authored world.")
	if not prepared.get("asset_scenes") is Dictionary or not prepared.get("environment_resources") is Dictionary:
		return WorldFormat.Result.failure(&"invalid_prepared_world", "Stage requires the resources resolved during preparation.")

	var original_scene := tree.current_scene
	var original_mouse_mode := Input.mouse_mode
	var staging_host := SubViewport.new()
	staging_host.name = "AuthoredWorldStagingWorld"
	staging_host.size = Vector2i(64, 64)
	staging_host.own_world_3d = true
	staging_host.render_target_update_mode = SubViewport.UPDATE_DISABLED
	staging_host.process_mode = Node.PROCESS_MODE_ALWAYS
	tree.root.add_child(staging_host)
	var staging_camera := Camera3D.new()
	staging_host.add_child(staging_camera)
	staging_camera.make_current()

	var root_script := load(ROOT_SCRIPT_PATH) as Script
	if root_script == null:
		staging_host.queue_free()
		Input.mouse_mode = original_mouse_mode
		return WorldFormat.Result.failure(&"world_entry_unavailable", "The shared authored-world entry script could not be loaded.")
	var candidate := root_script.new() as AuthoredWorldRoot
	if candidate == null:
		staging_host.queue_free()
		Input.mouse_mode = original_mouse_mode
		return WorldFormat.Result.failure(&"world_entry_unavailable", "The shared authored-world entry could not be instantiated.")
	candidate.name = "AuthoredWorldCandidate"
	candidate.process_mode = Node.PROCESS_MODE_INHERIT
	staging_host.add_child(candidate)
	candidate.configure_candidate(prepared)
	# Preserve the outgoing input mode during the isolated staging step.
	Input.mouse_mode = original_mouse_mode
	var stage_result: WorldFormat.Result = await candidate.stage_world()
	if not stage_result.ok:
		_release_candidate(candidate, staging_host)
		if tree.current_scene == original_scene:
			Input.mouse_mode = original_mouse_mode
		return stage_result
	var stage_data: Dictionary = stage_result.data.duplicate(false)
	stage_data["staging_host"] = staging_host
	stage_data["origin_scene"] = original_scene
	stage_data["origin_tree_id"] = tree.get_instance_id()
	stage_data["original_mouse_mode"] = original_mouse_mode
	stage_data["activated"] = false
	return WorldFormat.Result.success(stage_data)


## Atomically publish a candidate already prepared by stage(). The active
## scene identity is checked again because callers may await while covered.
## The candidate opens LivingWorld only after SceneTree accepts the swap.
static func activate(staged: Dictionary, tree: SceneTree) -> Error:
	if tree == null or tree.root == null:
		discard_staged(staged)
		return ERR_UNCONFIGURED
	var candidate := staged.get("root") as AuthoredWorldRoot
	var staging_host := staged.get("staging_host") as SubViewport
	if not is_instance_valid(candidate) or not is_instance_valid(staging_host) \
			or int(staged.get("origin_tree_id", -1)) != tree.get_instance_id():
		discard_staged(staged)
		return ERR_INVALID_PARAMETER
	if tree.current_scene != staged.get("origin_scene"):
		discard_staged(staged)
		return ERR_BUSY
	if staging_host.get_parent() != tree.root or candidate.get_parent() != staging_host \
			or not candidate.is_publication_stage_valid():
		discard_staged(staged)
		return ERR_UNCONFIGURED
	var terrain_collision: Object = candidate.terrain.get("collision") if is_instance_valid(candidate.terrain) else null
	if terrain_collision == null or not terrain_collision.has_method("destroy") \
			or not terrain_collision.has_method("build"):
		discard_staged(staged)
		return ERR_UNCONFIGURED

	candidate.request_publication()
	# Terrain3D owns native PhysicsServer bodies tied to the staged World3D.
	# Destroy those bodies before reparenting the terrain so its native teardown
	# never runs after that physics space has disappeared.
	terrain_collision.call("destroy")
	candidate.retain_staging_world_host(staging_host)
	staging_host.remove_child(candidate)
	var change_error := tree.change_scene_to_node(candidate)
	if change_error != OK:
		discard_staged(staged)
		return change_error
	staged["activated"] = true
	return OK


## Cancel an inactive candidate. This is safe to call more than once and never
## touches an active root, a session, SaveHub, or source files.
static func discard_staged(staged: Dictionary) -> void:
	if bool(staged.get("activated", false)):
		return
	var candidate := staged.get("root") as AuthoredWorldRoot
	var staging_host := staged.get("staging_host") as SubViewport
	_release_candidate(candidate, staging_host)
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and int(staged.get("origin_tree_id", -1)) == tree.get_instance_id() \
			and tree.current_scene == staged.get("origin_scene"):
		Input.mouse_mode = int(staged.get("original_mouse_mode", Input.mouse_mode))


## User-facing text is deliberately generic. Parser and filesystem detail stays
## in the structured Result for logs and tests, not in the Atlas message.
static func user_message(code: StringName) -> String:
	match code:
		&"source_unavailable", &"manifest_unavailable", &"chunk_unavailable":
			return "This world is unavailable. Your current world is unchanged. Try again."
		&"unsupported_version", &"catalog_incompatible", &"missing_asset", &"missing_environment":
			return "This world uses content this version cannot open."
		&"manifest_hash_mismatch", &"pin_identity_mismatch", &"chunk_hash_mismatch":
			return "This world failed its integrity check. Your current world is unchanged."
		&"source_outside_allowed_root", &"linked_source_path":
			return "Choose a world inside your authored worlds folder."
		&"world_runtime_limit":
			return "This world is larger than this version can open."
		_:
			return "This world could not be opened. Your current world is unchanged. Try again."


static func _prepare_from_root(source_root: String, source_kind: StringName,
		pin: Dictionary) -> WorldFormat.Result:
	var manifest_path := source_root.path_join("world.json")
	var manifest_read := _read_bounded_file(manifest_path, WorldFormat.MAX_MANIFEST_BYTES)
	if not bool(manifest_read.ok):
		return WorldFormat.Result.failure(&"source_unavailable", "Could not read the source manifest at %s." % manifest_path)
	var manifest_bytes: PackedByteArray = manifest_read.bytes
	if source_kind == &"pinned":
		var expected_hash: String = pin.manifest_sha256
		if WorldFormat.sha256_hex(manifest_bytes) != expected_hash:
			return WorldFormat.Result.failure(&"manifest_hash_mismatch", "Pinned manifest bytes do not match the trusted SHA-256.")
	var read_errors: Array = []
	var read_chunk := func(relative_path: String) -> PackedByteArray:
		var full_path := source_root.path_join(relative_path)
		if source_kind == &"local" and _local_chunk_is_link(source_root, relative_path):
			read_errors.append(WorldFormat.Result.failure(&"linked_source_path", "A chunk file cannot be a symbolic link, junction, or reparse point."))
			return PackedByteArray()
		var read_result := _read_bounded_file(full_path, WorldFormat.MAX_CHUNK_BYTES)
		if not bool(read_result.ok):
			read_errors.append(WorldFormat.Result.failure(&"chunk_unavailable", "Could not read an indexed chunk under the approved source root."))
			return PackedByteArray()
		return read_result.bytes
	return _prepare_from_source(manifest_bytes, read_chunk, source_kind,
		source_root, pin, read_errors)


## The single trusted parsing, v1 validation, catalog resolution, and runtime
## resource-preparation path for every source backend.
static func _prepare_from_source(manifest_bytes: PackedByteArray,
		read_chunk: Callable, source_kind: StringName, source_root: String,
		pin: Dictionary, read_errors: Array) -> WorldFormat.Result:
	var manifest_result: WorldFormat.Result = WorldFormat.read_manifest(manifest_bytes)
	if not manifest_result.ok:
		return manifest_result
	var manifest: Dictionary = manifest_result.data.manifest
	if source_kind == &"pinned" and (manifest.level_id != pin.level_id or manifest.revision_id != pin.revision_id):
		return WorldFormat.Result.failure(&"pin_identity_mismatch", "Pinned level or revision identity does not match the manifest.")
	if manifest.chunks.size() > 64:
		return WorldFormat.Result.failure(&"world_runtime_limit", "This runtime supports up to 64 resident Terrain3D cells per authored world.")
	var catalog := WorldCatalog.format_catalog()
	var level_result: WorldFormat.Result = WorldFormat.read_level(manifest_bytes, read_chunk, catalog)
	if not read_errors.is_empty():
		return read_errors[0]
	if not level_result.ok:
		return level_result
	if not WorldCatalog.validate_terrain_control_samples(level_result.data.chunks):
		return WorldFormat.Result.failure(&"invalid_chunk",
			"A terrain control sample references a texture slot outside the registered woodland palette.")
	var loaded_manifest: Dictionary = level_result.data.manifest
	var compatibility_error := _catalog_compatibility_error(loaded_manifest,
		level_result.data.chunks)
	if not compatibility_error.is_empty():
		return WorldFormat.Result.failure(&"catalog_incompatible", compatibility_error)
	for cell: Vector2i in level_result.data.chunks:
		if not PaintedGrass.valid_chunk(cell, level_result.data.chunks[cell]):
			return WorldFormat.Result.failure(&"invalid_grass_patch",
				"Grass tiles must have valid settings and non-overlapping coverage in cell %s." % cell)
	var used_asset_ids: Array[String] = []
	for chunk: Dictionary in level_result.data.chunks.values():
		for placement: Dictionary in chunk.placements:
			var asset_id := str(placement.asset_id)
			if not used_asset_ids.has(asset_id):
				used_asset_ids.append(asset_id)
	used_asset_ids.sort()
	var assets_result: Dictionary = WorldCatalog.resolve_asset_scenes(used_asset_ids)
	if not bool(assets_result.get("ok", false)):
		return WorldFormat.Result.failure(StringName(str(assets_result.get("code", &"missing_game_asset"))), str(assets_result.get("detail", "A registered placement asset could not be loaded.")))
	var environment_result: Dictionary = WorldCatalog.resolve_environment(loaded_manifest.environment.preset_id)
	if not bool(environment_result.get("ok", false)):
		return WorldFormat.Result.failure(StringName(str(environment_result.get("code", &"missing_environment_asset"))), str(environment_result.get("detail", "A registered environment asset could not be loaded.")))
	var data: Dictionary = level_result.data.duplicate(false)
	data["source_root"] = source_root
	data["source_kind"] = source_kind
	data["catalog"] = catalog
	data["asset_scenes"] = assets_result.assets
	data["environment_resources"] = environment_result.resources
	data["validation_complete"] = true
	return WorldFormat.Result.success(data)


static func _catalog_compatibility_error(manifest: Dictionary, chunks: Dictionary) -> String:
	var marker: Dictionary = manifest.get("catalog", {})
	var minimum_reader_minor := int(marker.get("min_minor", 0))
	for chunk: Dictionary in chunks.values():
		var required_minor := WorldCatalog.required_catalog_minor_for_chunk(chunk)
		if minimum_reader_minor < required_minor:
			return "A registered world feature requires catalog minor %d, but the world declares minor %d." \
				% [required_minor, minimum_reader_minor]
	return ""


static func _deny_revision_write(_operation: StringName, _level_id: String) -> bool:
	return false


## Refuse all paths outside the fixed local revision root and reject links in
## every existing component from user:// through the candidate file/directory.
## This supplements the store's lexical containment with the same app-root and
## reparse/link protection used for direct-child local sources.
static func _revision_path_guard(root_absolute: String, candidate_absolute: String,
		_for_write: bool) -> bool:
	var expected_root := ProjectSettings.globalize_path(LOCAL_REVISION_ROOT).simplify_path()
	var root := root_absolute.simplify_path()
	var candidate := candidate_absolute.simplify_path()
	if root != expected_root or (candidate != root
			and not candidate.begins_with(root.trim_suffix("/") + "/")):
		return false
	var user_directory := DirAccess.open("user://")
	if user_directory == null or user_directory.is_link("authored_worlds"):
		return false
	var worlds_directory := DirAccess.open("user://authored_worlds")
	if worlds_directory != null and worlds_directory.is_link("local"):
		return false
	var local_directory := DirAccess.open(LOCAL_REVISION_ROOT)
	if local_directory == null:
		return true
	if candidate == root:
		return true
	var relative := candidate.trim_prefix(root.trim_suffix("/") + "/")
	var current := local_directory
	var current_path := LOCAL_REVISION_ROOT
	for component: String in relative.split("/", false):
		if current.is_link(component):
			return false
		current_path = current_path.path_join(component)
		current = DirAccess.open(current_path)
		if current == null:
			break
	return true


static func _has_exact_pin_keys(pin: Dictionary) -> bool:
	if pin.size() != 4:
		return false
	for key in ["source_key", "level_id", "revision_id", "manifest_sha256"]:
		if not pin.has(key) or typeof(pin[key]) != TYPE_STRING:
			return false
	return _valid_source_key(pin.source_key) \
		and WorldFormat.is_canonical_uuid(pin.level_id) \
		and WorldFormat.is_canonical_uuid(pin.revision_id) \
		and WorldFormat.is_sha256_hex(pin.manifest_sha256)


static func _valid_source_key(value: String) -> bool:
	if value.is_empty() or value.length() > 64 or not value.is_valid_ascii_identifier():
		return false
	return value == value.to_snake_case()


static func _local_source_problem(source_root: String) -> StringName:
	var user_directory := DirAccess.open("user://")
	if user_directory == null:
		return &"source_unavailable"
	if user_directory.is_link("authored_worlds"):
		return &"linked_source_path"
	var worlds_directory := DirAccess.open(LOCAL_ROOT)
	if worlds_directory == null:
		return &"source_unavailable"
	var directory_name := source_root.get_file()
	if worlds_directory.is_link(directory_name):
		return &"linked_source_path"
	var source_directory := DirAccess.open(source_root)
	if source_directory == null:
		return &"source_unavailable"
	if source_directory.is_link("world.json") or source_directory.is_link("chunks"):
		return &"linked_source_path"
	if not source_directory.file_exists("world.json") or not source_directory.dir_exists("chunks"):
		return &"source_unavailable"
	return &"ok"


static func _local_chunk_is_link(source_root: String, relative_path: String) -> bool:
	var chunks_directory := DirAccess.open(source_root.path_join("chunks"))
	return chunks_directory == null or chunks_directory.is_link(relative_path.get_file())


static func _read_bounded_file(path: String, maximum_bytes: int) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {"ok": false, "bytes": PackedByteArray()}
	var byte_count := file.get_length()
	if byte_count <= 0 or byte_count > maximum_bytes:
		file.close()
		return {"ok": false, "bytes": PackedByteArray()}
	var bytes := file.get_buffer(byte_count)
	file.close()
	if bytes.size() != byte_count:
		return {"ok": false, "bytes": PackedByteArray()}
	return {"ok": true, "bytes": bytes}


static func _release_candidate(candidate: AuthoredWorldRoot, staging_host: SubViewport) -> void:
	if is_instance_valid(candidate) and candidate.get_parent() == staging_host:
		staging_host.remove_child(candidate)
	if is_instance_valid(candidate) and not candidate.is_inside_tree():
		candidate.free()
	if is_instance_valid(staging_host):
		if staging_host.is_inside_tree():
			staging_host.queue_free()
		else:
			staging_host.free()
