class_name WorldRevisionStore
extends RefCounted
## Local immutable generations for validated authored worlds.
##
## The format parser, catalog, write authority and filesystem policy are
## injected by the game. This class does not load world scenes or parse world
## manifests itself. Every source it returns is suitable for passing to the
## shared world loader after that loader has been wired by the game.

const DEFAULT_LOCAL_ROOT := "user://authored_worlds/local"
const MAX_MANIFEST_BYTES := 1_048_576
const MAX_CHUNK_BYTES := 4_194_304
const MAX_DISPLAY_NAME_LENGTH := 96
const COMMIT_METADATA_VERSION := 1
const GENERATION_WIDTH := 20

enum SaveKind { AUTOSAVE, NAMED }


class Head:
	## A revision identity and optimistic storage stamp.
	var level_id: String
	var revision_id: String
	var parent_revision_id: String
	var generation: int
	var observed_generation: int
	var kind: StringName
	var label: String
	var display_name: String
	var manifest_sha256: String
	var recovered: bool
	var recovery_generation: int
	var recovery_revision_id: String
	var recovery_code: StringName

	func _init(values: Dictionary = {}) -> void:
		level_id = str(values.get("level_id", ""))
		revision_id = str(values.get("revision_id", ""))
		parent_revision_id = str(values.get("parent_revision_id", ""))
		generation = int(values.get("generation", 0))
		observed_generation = int(values.get("observed_generation", generation))
		kind = StringName(values.get("kind", &"seed"))
		label = str(values.get("label", ""))
		display_name = str(values.get("display_name", ""))
		manifest_sha256 = str(values.get("manifest_sha256", ""))
		recovered = bool(values.get("recovered", false))
		recovery_generation = int(values.get("recovery_generation", -1))
		recovery_revision_id = str(values.get("recovery_revision_id", ""))
		recovery_code = StringName(values.get("recovery_code", &""))

	func copy() -> Head:
		return Head.new(to_dictionary())

	func to_dictionary() -> Dictionary:
		return {
			"level_id": level_id,
			"revision_id": revision_id,
			"parent_revision_id": parent_revision_id,
			"generation": generation,
			"observed_generation": observed_generation,
			"kind": kind,
			"label": label,
			"display_name": display_name,
			"manifest_sha256": manifest_sha256,
			"recovered": recovered,
			"recovery_generation": recovery_generation,
			"recovery_revision_id": recovery_revision_id,
			"recovery_code": recovery_code,
		}

	func same_stamp(other: Head) -> bool:
		return other != null \
			and level_id == other.level_id \
			and revision_id == other.revision_id \
			and generation == other.generation \
			and observed_generation == other.observed_generation \
			and manifest_sha256 == other.manifest_sha256 \
			and recovered == other.recovered \
			and recovery_generation == other.recovery_generation \
			and recovery_revision_id == other.recovery_revision_id \
			and recovery_code == other.recovery_code


class Source:
	## Read-only input for the shared #161 format/launch path.
	var _head: Head
	var _manifest_bytes: PackedByteArray
	var _read_chunk: Callable
	var level_id: String:
		get: return _head.level_id if _head != null else ""
	var revision_id: String:
		get: return _head.revision_id if _head != null else ""
	var generation: int:
		get: return _head.generation if _head != null else -1
	var manifest_bytes: PackedByteArray:
		get: return _manifest_bytes.duplicate()
	var read_chunk: Callable:
		get: return _read_chunk
	var head: Head:
		get: return _head.copy() if _head != null else null

	func _init(source_head: Head, source_manifest_bytes: PackedByteArray,
			chunk_reader: Callable) -> void:
		_head = source_head.copy() if source_head != null else null
		_manifest_bytes = source_manifest_bytes.duplicate()
		_read_chunk = chunk_reader

	func update_head(source_head: Head) -> void:
		_head = source_head.copy() if source_head != null else null


class Result:
	## Typed outcome used by the store and by the small world-session bridge.
	var ok: bool
	var code: StringName
	var detail: String
	var head: Head
	var source: Source
	var details: Dictionary

	func _init(success: bool = false, result_code: StringName = &"",
			result_detail: String = "", result_head: Head = null,
			result_source: Source = null, result_details: Dictionary = {}) -> void:
		ok = success
		code = result_code
		detail = result_detail
		head = result_head.copy() if result_head != null else null
		source = result_source
		details = result_details.duplicate(true)


var _codec: Dictionary
var _catalog: Dictionary
var _authorize_write: Callable
var _path_guard: Callable
var _fault_injector: Callable
var _root_path: String
var _recovery_acknowledgements: Dictionary = {}


## `codec` maps those four method names to canonical Callable adapters.
## `catalog` is the exact runtime catalog Dictionary passed to #161.
## `path_guard`
## receives `(root_absolute, candidate_absolute, for_write)` and enforces
## containment and the app's symlink policy. `authorize_write` receives
## `(operation: StringName, level_id: String)` at call entry and again before
## publication. `fault_injector` is optional and returns true at named test
## checkpoints to simulate interruption.
func _init(codec: Dictionary = {}, catalog: Dictionary = {},
		authorize_write: Callable = Callable(), path_guard: Callable = Callable(),
		local_root: String = DEFAULT_LOCAL_ROOT,
		fault_injector: Callable = Callable()) -> void:
	_codec = codec
	_catalog = catalog
	_authorize_write = authorize_write
	_path_guard = path_guard
	_fault_injector = fault_injector
	_root_path = ProjectSettings.globalize_path(local_root).simplify_path()


## Return the effective working head and a validated source adapter. A damaged
## newest generation falls back to the newest complete compatible generation;
## the result marks that recovery and requires explicit acknowledgement before
## a later write. Unsupported format/catalog results never fall back.
func inspect_local(level_id: String) -> Result:
	return _inspect_current(level_id)


## Resolve the working source when `revision_id` is empty. Explicit revisions
## select the seed or a named checkpoint. `expected` always stamps the working
## head, even when resolving an older named checkpoint.
func resolve_local(level_id: String, expected: Head = null,
		revision_id: String = "") -> Result:
	var current := _inspect_current(level_id)
	if not current.ok:
		return current
	if expected != null and not expected.same_stamp(current.head):
		return _failure(&"stale_head", "The local working head changed after inspection.",
			current.head, {"observed_generation": current.head.observed_generation})
	if revision_id.is_empty():
		return current
	var candidate := _find_revision(level_id, revision_id)
	if not candidate.ok:
		return candidate
	var resolved := _load_candidate(level_id, candidate.details.candidate,
		current.head.observed_generation)
	if not resolved.ok:
		return resolved
	if resolved.head.kind != &"named" and resolved.head.kind != &"seed":
		return _failure(&"revision_not_selectable",
			"Only the seed and named revisions can be selected explicitly.", current.head)
	resolved.details["working_head"] = current.head.to_dictionary()
	resolved.details["working_recovered"] = current.head.recovered
	return resolved


## Create a new UUID child from validated metadata and chunk records.
## The seed directory is published by a same-volume nonempty directory rename.
func create_local(seed_manifest: Dictionary, chunks: Dictionary) -> Result:
	if not _is_configured():
		return _failure(&"not_configured", "The revision store dependencies are not configured.")
	if not _authorize(&"create", ""):
		return _failure(&"unauthorized", "The current session cannot create local worlds.")
	for reserved: String in ["level_id", "revision_id", "parent_revision_id", "chunks"]:
		if seed_manifest.has(reserved):
			return _failure(&"invalid_seed", "Seed metadata must omit '%s'." % reserved)
	if chunks.is_empty():
		return _failure(&"invalid_seed", "A local world needs at least one validated chunk record.")
	for cell: Variant in chunks.keys():
		if not cell is Vector2i or not chunks[cell] is Dictionary:
			return _failure(&"invalid_seed", "Seed chunks must map Vector2i cells to dictionaries.")
	var seed_schema: Variant = seed_manifest.get("schema_version", 1)
	if not _is_schema_version_number(seed_schema):
		return _failure(&"invalid_seed", "Seed manifest schema_version must be a supported whole number.")
	var level_id := _new_uuid()
	var revision_id := _new_uuid()
	var parent := _root_path
	var stage_name := ".staging-create-%s" % _new_uuid()
	var stage_path := parent.path_join(stage_name)
	var target_path := parent.path_join(level_id)
	if not _ensure_directory(parent):
		return _failure(&"io_error", "Could not create the approved local-world root.")
	if not _is_safe_path(parent, true) or not _is_safe_path(stage_path, true) \
			or not _is_safe_path(target_path, true):
		return _failure(&"path_rejected", "The local-world path failed the app containment policy.")
	if DirAccess.dir_exists_absolute(target_path) or FileAccess.file_exists(target_path):
		return _failure(&"id_collision", "The generated local-world identifier already exists.")
	if not _ensure_directory(stage_path) or not _ensure_directory(stage_path.path_join("chunks")):
		return _failure(&"io_error", "Could not create the local seed staging directory.")
	var manifest := seed_manifest.duplicate(true)
	manifest["level_id"] = level_id
	manifest["revision_id"] = revision_id
	manifest["parent_revision_id"] = null
	if not _promote_manifest_catalog_minor(manifest, chunks):
		return _failure(&"invalid_catalog_requirement",
			"The catalog requirement callback returned an invalid minor version.")
	manifest["schema_version"] = maxi(int(seed_schema), _required_schema_version_for_chunks(chunks))
	_promote_catalog_requirement(manifest, chunks)
	var index: Array[Dictionary] = []
	var payloads: Dictionary = {}
	for cell: Vector2i in _sorted_cells(chunks.keys()):
		var bytes := _codec_bytes(&"encode_chunk", [chunks[cell]])
		if bytes.is_empty() or bytes.size() > MAX_CHUNK_BYTES:
			return _failure(&"encode_failed", "A seed chunk could not be encoded within the format limit.")
		var digest := _sha256(bytes)
		var file := "chunks/%s.json" % digest
		var payload_path := stage_path.path_join(file)
		if payloads.has(file):
			if payloads[file] != bytes:
				return _failure(&"digest_collision", "Two seed chunks encoded to the same content path.")
		else:
			if not _write_bytes(payload_path, bytes):
				return _failure(&"io_error", "Could not stage seed chunk %s." % [cell])
			payloads[file] = true
		index.append({"cell": [cell.x, cell.y], "file": file, "sha256": digest})
	manifest["chunks"] = index
	var manifest_bytes := _codec_bytes(&"encode_manifest", [manifest])
	if manifest_bytes.is_empty() or manifest_bytes.size() > MAX_MANIFEST_BYTES:
		return _failure(&"encode_failed", "The seed manifest could not be encoded within the format limit.")
	var manifest_path := stage_path.path_join("world.json")
	if not _write_bytes(manifest_path, manifest_bytes):
		return _failure(&"io_error", "Could not stage the seed manifest.")
	var seed_reader := _make_chunk_reader(stage_path, stage_path, 0)
	var validated: Variant = _codec_result(&"read_level", [manifest_bytes, seed_reader, _catalog])
	if not _result_ok(validated):
		return _failure(_result_code(validated, &"invalid_level"),
			"The local seed did not validate: %s" % _result_detail(validated))
	if not _authorize(&"create", level_id):
		return _failure(&"unauthorized", "Write authority changed before publishing the local seed.")
	if _fault(&"before_seed_publish", {"level_id": level_id, "stage_path": stage_path}):
		return _failure(&"interrupted", "Injected interruption before seed publication.", null,
			{"staging_path": stage_path})
	if DirAccess.dir_exists_absolute(target_path) or FileAccess.file_exists(target_path):
		return _failure(&"id_collision", "The target local-world directory appeared during creation.")
	if not _is_safe_path(target_path, true):
		return _failure(&"path_rejected", "The target local-world path failed the app containment policy.")
	var rename_error := DirAccess.rename_absolute(stage_path, target_path)
	if rename_error != OK:
		return _failure(&"io_error", "Could not atomically publish the local seed (error %d)." % rename_error,
			null, {"staging_path": stage_path})
	if _fault(&"after_seed_publish", {"level_id": level_id, "target_path": target_path}):
		return _failure(&"committed_unacknowledged", "The seed was published before the injected interruption.",
			null, {"level_id": level_id})
	return _inspect_current(level_id)


## Publish a metadata-only parent-linked revision. If the working head was
## recovered, call acknowledge_recovery() first or use save_local's explicit
## acknowledgement flag for a normal save.
func rename_local(level_id: String, expected: Head, display_name: String) -> Result:
	if not _authorize(&"rename", level_id):
		return _failure(&"unauthorized", "The current session cannot rename this local world.")
	if display_name.strip_edges().is_empty() or display_name.length() > MAX_DISPLAY_NAME_LENGTH \
			or _has_control_chars(display_name):
		return _failure(&"invalid_name", "Display names must contain 1–%d printable characters." %
			MAX_DISPLAY_NAME_LENGTH)
	var inspected := _inspect_current(level_id)
	if not inspected.ok:
		return inspected
	if expected == null or not expected.same_stamp(inspected.head):
		return _failure(&"stale_head", "The local working head changed before rename.", inspected.head)
	if not _authorize(&"rename", level_id):
		return _failure(&"unauthorized", "The current session cannot rename this local world.", inspected.head)
	if inspected.head.recovered and not _has_recovery_ack(level_id, inspected.head):
		return _failure(&"recovery_ack_required",
			"A recovered head needs explicit acknowledgement before it can be renamed.", inspected.head)
	if inspected.head.display_name == display_name:
		return _success(inspected.head, inspected.source, {"no_op": true, "written_cells": [],
			"written_payloads": [], "reused_cells": _all_cells(inspected.details.data.chunks)})
	var manifest: Dictionary = inspected.details.data.manifest.duplicate(true)
	manifest["display_name"] = display_name
	var snapshot := {"manifest": manifest, "chunks": inspected.details.data.chunks}
	return _publish_snapshot(level_id, inspected, snapshot, [], &"metadata", "",
		false, &"rename")


## Grant an in-memory acknowledgement for exactly the currently observed
## recovered head. No bytes or revision identities change. A changed head,
## process restart, or successful save invalidates the grant.
func acknowledge_recovery(level_id: String, expected: Head) -> Result:
	if not _authorize(&"acknowledge_recovery", level_id):
		return _failure(&"unauthorized", "The current session cannot acknowledge recovery.")
	var inspected := _inspect_current(level_id)
	if not inspected.ok:
		return inspected
	if expected == null or not expected.same_stamp(inspected.head):
		return _failure(&"stale_head", "The recovered head changed before acknowledgement.", inspected.head)
	if not inspected.head.recovered:
		return _failure(&"not_recovered", "The current working head does not require recovery acknowledgement.",
			inspected.head)
	if not _authorize(&"acknowledge_recovery", level_id):
		return _failure(&"unauthorized", "The current session cannot acknowledge recovery.", inspected.head)
	_recovery_acknowledgements[_ack_key(level_id, inspected.head)] = true
	return _success(inspected.head, inspected.source, {"acknowledged": true,
		"content_changed": false, "revision_changed": false})


## Save a full working snapshot while encoding only dirty cells. Untouched
## manifest records keep their exact file and digest, while changed payloads
## and the manifest are published together in a nonempty generation directory.
func save_local(level_id: String, expected: Head, snapshot: Dictionary,
		dirty_cells: Array[Vector2i], kind: SaveKind, label: String = "",
		acknowledge_recovery: bool = false) -> Result:
	var kind_name := &"autosave" if kind == SaveKind.AUTOSAVE else &"named"
	var cleaned_label := label.strip_edges()
	if kind == SaveKind.NAMED and (cleaned_label.is_empty()
			or cleaned_label.length() > MAX_DISPLAY_NAME_LENGTH):
		return _failure(&"invalid_label", "Named revisions require a 1–%d character label." %
			MAX_DISPLAY_NAME_LENGTH)
	if kind == SaveKind.AUTOSAVE and not cleaned_label.is_empty():
		return _failure(&"invalid_label", "Autosaves do not carry a named-revision label.")
	if kind != SaveKind.AUTOSAVE and kind != SaveKind.NAMED:
		return _failure(&"invalid_save_kind", "The requested revision save kind is unknown.")
	if not _authorize(&"save", level_id):
		return _failure(&"unauthorized", "The current session cannot save this local world.")
	var inspected := _inspect_current(level_id)
	if not inspected.ok:
		return inspected
	if expected == null or not expected.same_stamp(inspected.head):
		return _failure(&"stale_head", "The local working head changed before save.", inspected.head)
	return _publish_snapshot(level_id, inspected, snapshot, dirty_cells,
		kind_name, cleaned_label, acknowledge_recovery, &"save")


func _publish_snapshot(level_id: String, current: Result, snapshot: Dictionary,
		dirty_cells: Array[Vector2i], kind_name: StringName, label: String,
		acknowledge_recovery: bool, operation: StringName) -> Result:
	var expected := current.head
	if not _authorize(operation, level_id):
		return _failure(&"unauthorized", "Write authority changed before preparing the generation.", expected)
	if not current.ok or expected == null:
		return _failure(&"invalid_workspace", "A validated working head is required before saving.")
	if not expected.same_stamp(current.head):
		return _failure(&"stale_head", "The supplied working head changed before generation preparation.", current.head)
	var is_recovery_acknowledged := acknowledge_recovery \
		or _has_recovery_ack(level_id, current.head)
	if current.head.recovered and not is_recovery_acknowledged:
		return _failure(&"recovery_ack_required",
			"A recovered head needs explicit acknowledgement before another generation can be published.",
			current.head, {"recovery_generation": current.head.recovery_generation,
				"recovery_code": current.head.recovery_code})
	if not snapshot.has("manifest") or not snapshot["manifest"] is Dictionary \
			or not snapshot.has("chunks") or not snapshot["chunks"] is Dictionary:
		return _failure(&"invalid_snapshot", "A snapshot must contain manifest and chunks dictionaries.", current.head)
	var manifest: Dictionary = snapshot["manifest"].duplicate(true)
	var chunks: Dictionary = snapshot["chunks"]
	if str(manifest.get("level_id", "")) != level_id:
		return _failure(&"invalid_snapshot", "The snapshot level ID does not match its local directory.", current.head)
	if not _promote_manifest_catalog_minor(manifest, chunks):
		return _failure(&"invalid_catalog_requirement",
			"The catalog requirement callback returned an invalid minor version.", current.head)
	var previous: Dictionary = current.details.data
	var previous_manifest: Dictionary = previous.manifest
	var previous_chunks: Dictionary = previous.chunks
	var requested_schema: Variant = manifest.get("schema_version", 1)
	var previous_schema: Variant = previous_manifest.get("schema_version", 1)
	if not _is_schema_version_number(requested_schema) or not _is_schema_version_number(previous_schema):
		return _failure(&"invalid_snapshot", "Manifest schema_version must be a supported whole number.", current.head)
	manifest["schema_version"] = maxi(maxi(int(requested_schema), int(previous_schema)),
		_required_schema_version_for_chunks(chunks))
	_promote_catalog_requirement(manifest, chunks)
	var dirty_set: Dictionary = {}
	for cell: Vector2i in dirty_cells:
		dirty_set[cell] = true
	var previous_refs := _chunk_refs(previous_manifest)
	if not previous_refs.ok:
		return _failure(previous_refs.code, previous_refs.detail, current.head)
	var previous_ref_map: Dictionary = previous_refs.details.refs
	for cell_variant: Variant in chunks.keys():
		if not cell_variant is Vector2i or not chunks[cell_variant] is Dictionary:
			return _failure(&"invalid_snapshot", "Snapshot chunks must map Vector2i cells to dictionaries.", current.head)
		var cell: Vector2i = cell_variant
		if not previous_chunks.has(cell) and not dirty_set.has(cell):
			return _failure(&"dirty_set_incomplete", "New chunk %s is missing from dirty_cells." % [cell], current.head)
		if previous_chunks.has(cell) and previous_chunks[cell] != chunks[cell] and not dirty_set.has(cell):
			return _failure(&"dirty_set_incomplete", "Changed chunk %s is missing from dirty_cells." % [cell], current.head)
	for previous_cell_variant: Variant in previous_chunks.keys():
		if not chunks.has(previous_cell_variant) and not dirty_set.has(previous_cell_variant):
			return _failure(&"dirty_set_incomplete",
				"Removed chunk %s is missing from dirty_cells." % [previous_cell_variant], current.head)
	for dirty_cell: Vector2i in dirty_cells:
		if not chunks.has(dirty_cell) and not previous_chunks.has(dirty_cell):
			return _failure(&"invalid_dirty_cell", "Dirty cell %s is not present in either snapshot." % [dirty_cell],
				current.head)

	var changed_payloads: Dictionary = {}
	var written_cells: Array[Vector2i] = []
	var reused_cells: Array[Vector2i] = []
	var new_index: Array[Dictionary] = []
	var all_cells: Array[Vector2i] = []
	for cell_variant: Variant in chunks.keys():
		all_cells.append(cell_variant)
	all_cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return a.x < b.x if a.x != b.x else a.y < b.y)
	for cell: Vector2i in all_cells:
		var previous_ref: Dictionary = previous_ref_map.get(cell, {})
		var must_encode: bool = dirty_set.has(cell) and (not previous_chunks.has(cell)
			or previous_chunks[cell] != chunks[cell])
		if not must_encode:
			if previous_ref.is_empty():
				return _failure(&"invalid_snapshot", "Unchanged chunk %s has no parent payload reference." % [cell],
					current.head)
			var existing := _read_payload_from_source(current.source, str(previous_ref.get("sha256", "")))
			if not existing.ok:
				return _failure(existing.code, "Could not verify reused chunk %s: %s" % [cell, existing.detail],
					current.head)
			new_index.append(previous_ref.duplicate(true))
			reused_cells.append(cell)
			continue
		var encoded := _codec_bytes(&"encode_chunk", [chunks[cell]])
		if encoded.is_empty() or encoded.size() > MAX_CHUNK_BYTES:
			return _failure(&"encode_failed", "Changed chunk %s could not be encoded within the format limit." % [cell],
				current.head)
		var digest := _sha256(encoded)
		var file := "chunks/%s.json" % digest
		var known := _read_payload_from_source(current.source, digest)
		if known.ok:
			if known.details.bytes != encoded:
				return _failure(&"digest_collision", "A content-addressed payload failed byte equality for %s." % digest,
					current.head)
			reused_cells.append(cell)
		else:
			if known.code != &"payload_not_found":
				return _failure(known.code, known.detail, current.head)
			changed_payloads[file] = encoded
			written_cells.append(cell)
		new_index.append({"cell": [cell.x, cell.y], "file": file, "sha256": digest})

	manifest["level_id"] = level_id
	manifest["revision_id"] = _new_uuid()
	manifest["parent_revision_id"] = current.head.revision_id
	manifest["chunks"] = new_index
	if kind_name == &"named":
		label = label.strip_edges()
	var semantic_manifest: Dictionary = manifest.duplicate(true)
	semantic_manifest.erase("revision_id")
	semantic_manifest.erase("parent_revision_id")
	var previous_semantic: Dictionary = previous_manifest.duplicate(true)
	previous_semantic.erase("revision_id")
	previous_semantic.erase("parent_revision_id")
	if kind_name == &"autosave" and semantic_manifest == previous_semantic \
			and written_cells.is_empty():
		return _success(current.head, current.source, {"no_op": true, "written_cells": [],
			"written_payloads": [], "reused_cells": reused_cells,
			"generation": current.head.generation})

	var observed_generation := current.head.observed_generation
	var next_generation := observed_generation + 1
	var next_generation_name := _generation_name(next_generation)
	var stage_root := _world_path(level_id).path_join(".revisions/staging")
	var commits_root := _world_path(level_id).path_join(".revisions/commits")
	if not _ensure_directory(stage_root) or not _ensure_directory(commits_root):
		return _failure(&"io_error", "Could not prepare the local generation directories.", current.head)
	var stage_path := stage_root.path_join(_new_uuid())
	var generation_path := stage_path.path_join("generation")
	var staged_chunks_path := generation_path.path_join("chunks")
	var commit_path := commits_root.path_join(next_generation_name)
	if not _is_safe_path(stage_path, true) or not _is_safe_path(generation_path, true) \
			or not _is_safe_path(commit_path, true):
		return _failure(&"path_rejected", "The generation path failed the app containment policy.", current.head)
	if DirAccess.dir_exists_absolute(commit_path) or FileAccess.file_exists(commit_path):
		return _failure(&"stale_generation", "The next generation directory already exists.", current.head,
			{"generation": next_generation})
	if not _ensure_directory(staged_chunks_path):
		return _failure(&"io_error", "Could not create the generation staging directory.", current.head)
	for file: String in changed_payloads:
		var staged_file := generation_path.path_join(file)
		if not _write_bytes(staged_file, changed_payloads[file]):
			return _failure(&"io_error", "Could not stage changed payload %s." % file, current.head,
				{"staging_path": stage_path})
		var staged_read := _read_bytes(staged_file, MAX_CHUNK_BYTES)
		if not staged_read.ok or _sha256(staged_read.details.bytes) != file.get_file().trim_suffix(".json"):
			return _failure(&"payload_verify_failed", "Staged payload %s failed read-back." % file,
				current.head, {"staging_path": stage_path})
		if _fault(&"after_payload_write", {"level_id": level_id,
			"generation": next_generation, "payload": file, "staging_path": stage_path}):
			return _failure(&"interrupted", "Injected interruption after a changed payload was staged.",
				current.head, {"staging_path": stage_path, "generation": next_generation,
					"payload": file})
	if _fault(&"after_payload_stage", {"level_id": level_id, "generation": next_generation,
		"staging_path": stage_path}):
		return _failure(&"interrupted", "Injected interruption after changed payload staging.", current.head,
			{"staging_path": stage_path, "generation": next_generation})
	var manifest_bytes := _codec_bytes(&"encode_manifest", [manifest])
	if manifest_bytes.is_empty() or manifest_bytes.size() > MAX_MANIFEST_BYTES:
		return _failure(&"encode_failed", "The revision manifest could not be encoded within the format limit.",
			current.head, {"staging_path": stage_path})
	var staged_manifest_path := generation_path.path_join("world.json")
	if not _write_bytes(staged_manifest_path, manifest_bytes):
		return _failure(&"io_error", "Could not stage the revision manifest.", current.head,
			{"staging_path": stage_path})
	var staged_reader := _make_chunk_reader(_world_path(level_id), generation_path,
		current.head.observed_generation)
	var validation: Variant = _codec_result(&"read_level", [manifest_bytes, staged_reader, _catalog])
	if not _result_ok(validation):
		var validation_error := _result_code(validation, &"invalid_manifest")
		if _is_incompatible_code(validation_error):
			return _failure(validation_error, _result_detail(validation), current.head,
				{"staging_path": stage_path})
		return _failure(&"candidate_invalid", "The staged generation did not validate: %s" %
			_result_detail(validation), current.head, {"staging_path": stage_path,
				"codec_code": validation_error})
	var metadata := {
		"metadata_version": COMMIT_METADATA_VERSION,
		"level_id": level_id,
		"generation": next_generation,
		"revision_id": manifest["revision_id"],
		"parent_revision_id": current.head.revision_id,
		"kind": str(kind_name),
		"label": label,
		"display_name": str(manifest.get("display_name", "")),
		"manifest_sha256": _sha256(manifest_bytes),
	}
	var metadata_bytes := JSON.stringify(metadata).to_utf8_buffer()
	if not _write_bytes(generation_path.path_join("commit.json"), metadata_bytes):
		return _failure(&"io_error", "Could not stage generation metadata.", current.head,
			{"staging_path": stage_path})
	if not _verify_staged_generation(generation_path, metadata):
		return _failure(&"generation_verify_failed", "The staged generation failed read-back verification.",
			current.head, {"staging_path": stage_path})
	if _fault(&"before_generation_publish", {"level_id": level_id,
		"generation": next_generation, "staging_path": stage_path}):
		return _failure(&"interrupted", "Injected interruption before generation publication.", current.head,
			{"staging_path": stage_path, "generation": next_generation})
	if not _authorize(operation, level_id):
		return _failure(&"unauthorized", "Write authority changed before generation publication.", current.head,
			{"staging_path": stage_path})
	var latest_stamp := _storage_stamp_matches(expected)
	if not latest_stamp.ok:
		return _failure(latest_stamp.code, latest_stamp.detail, latest_stamp.head,
			{"staging_path": stage_path})
	if DirAccess.dir_exists_absolute(commit_path) or FileAccess.file_exists(commit_path):
		return _failure(&"generation_collision", "Another writer claimed the next generation directory.",
			expected, {"staging_path": stage_path, "generation": next_generation})
	var publish_error := DirAccess.rename_absolute(generation_path, commit_path)
	if publish_error != OK:
		return _failure(&"publish_failed", "The generation directory could not be published (error %d)." %
			publish_error, expected, {"staging_path": stage_path, "generation": next_generation})
	_recovery_acknowledgements.erase(_ack_key(level_id, expected))
	if _fault(&"after_generation_publish", {"level_id": level_id, "generation": next_generation,
		"commit_path": commit_path}):
		return _failure(&"committed_unacknowledged", "The generation was published before the injected interruption.",
			expected, {"generation": next_generation, "commit_path": commit_path,
				"revision_id": manifest["revision_id"]})
	var published := _inspect_current(level_id)
	if not published.ok:
		return _failure(&"readback_failed", "The published generation could not be reopened: %s" %
			published.detail, expected, {"generation": next_generation})
	if published.head.revision_id != str(manifest["revision_id"]) \
			or published.head.generation != next_generation \
			or published.head.manifest_sha256 != _sha256(manifest_bytes):
		return _failure(&"readback_failed", "The published generation did not match its prepared identity.",
			expected, {"generation": next_generation, "published_head": published.head.to_dictionary()})
	_cleanup_empty_staging(stage_path)
	var actual_payloads: Array[String] = []
	for file: String in changed_payloads:
		actual_payloads.append(file.get_basename().get_file())
	actual_payloads.sort()
	return _success(published.head, published.source, {
		"no_op": false,
		"generation": next_generation,
		"written_cells": written_cells,
		"written_payloads": actual_payloads,
		"reused_cells": reused_cells,
		"payload_count": actual_payloads.size(),
		"kind": kind_name,
		"label": label,
		"recovery_acknowledged": current.head.recovered and is_recovery_acknowledged,
	})


func _inspect_current(level_id: String) -> Result:
	if not _is_configured():
		return _failure(&"not_configured", "The revision store dependencies are not configured.")
	if not _is_uuid(level_id):
		return _failure(&"invalid_level_id", "Local world IDs must be UUIDs.")
	var world_path := _world_path(level_id)
	if not _is_safe_path(world_path, false):
		return _failure(&"path_rejected", "The local world path failed the app containment policy.")
	if not DirAccess.dir_exists_absolute(world_path):
		return _failure(&"not_found", "No local world exists for this ID.")
	var candidates := _list_candidates(level_id)
	if not candidates.ok:
		return candidates
	var candidate_list: Array = candidates.details.candidates
	var observed_generation := int(candidates.details.observed_generation)
	var failed_newer: Dictionary = {}
	var failures: Array[Dictionary] = []
	for candidate_variant: Variant in candidate_list:
		var candidate: Dictionary = candidate_variant
		var loaded := _load_candidate(level_id, candidate, observed_generation)
		if loaded.ok:
			if not failures.is_empty():
				loaded.head.recovered = true
				loaded.head.recovery_generation = int(failed_newer.get("generation", -1))
				loaded.head.recovery_revision_id = str(failed_newer.get("revision_id", ""))
				loaded.head.recovery_code = StringName(failed_newer.get("code", &"corrupt_generation"))
				loaded.source.update_head(loaded.head)
				loaded.details["recovery"] = {
					"from_generation": loaded.head.recovery_generation,
					"from_revision_id": loaded.head.recovery_revision_id,
					"code": loaded.head.recovery_code,
					"failures": failures.duplicate(true),
				}
			loaded.head.observed_generation = observed_generation
			loaded.source.update_head(loaded.head)
			loaded.details["observed_generation"] = observed_generation
			loaded.details["available_revisions"] = _available_revisions(candidates.details.candidates)
			return loaded
		if _is_incompatible_code(loaded.code):
			return loaded
		if failed_newer.is_empty():
			failed_newer = {"generation": int(candidate.get("generation", -1)),
				"revision_id": str(candidate.get("revision_id", "")), "code": loaded.code}
		failures.append({"generation": int(candidate.get("generation", -1)),
			"revision_id": str(candidate.get("revision_id", "")), "code": loaded.code,
			"detail": loaded.detail})
	return _failure(&"no_valid_revision", "No complete compatible local revision could be opened.", null,
		{"observed_generation": observed_generation, "failures": failures})


## A cheap compare-and-swap check used immediately before publication. Normal
## heads only reread their immutable manifest and commit stamp. A recovered
## head repeats full selection so it cannot advance past a newly readable or
## incompatible generation.
func _storage_stamp_matches(expected: Head) -> Result:
	if expected == null:
		return _failure(&"invalid_workspace", "A working head stamp is required.")
	if expected.recovered:
		var current := _inspect_current(expected.level_id)
		if not current.ok:
			return current
		if not expected.same_stamp(current.head):
			return _failure(&"stale_head", "The recovered head changed during generation preparation.",
				current.head)
		return _success(current.head, current.source)
	var listed := _list_candidates(expected.level_id)
	if not listed.ok:
		return listed
	var observed := int(listed.details.observed_generation)
	if observed != expected.observed_generation:
		return _failure(&"stale_head", "A competing or incomplete generation appeared during preparation.",
			expected, {"expected_generation": expected.observed_generation,
				"observed_generation": observed})
	var manifest_path := _world_path(expected.level_id).path_join("world.json")
	if expected.generation > 0:
		var generation_path := _generation_path(expected.level_id, expected.generation)
		var metadata_result := _read_json(generation_path.path_join("commit.json"), 65_536)
		if not metadata_result.ok or not metadata_result.details.value is Dictionary:
			return _failure(&"stale_head", "The expected generation metadata changed during preparation.", expected)
		var metadata: Dictionary = metadata_result.details.value
		if not _valid_commit_metadata(expected.level_id, expected.generation, metadata) \
				or str(metadata.get("revision_id", "")) != expected.revision_id:
			return _failure(&"stale_head", "The expected generation identity changed during preparation.", expected)
		manifest_path = generation_path.path_join("world.json")
	var manifest_result := _read_bytes(manifest_path, MAX_MANIFEST_BYTES)
	if not manifest_result.ok or _sha256(manifest_result.details.bytes) != expected.manifest_sha256:
		return _failure(&"stale_head", "The expected manifest bytes changed during preparation.", expected)
	return _success(expected, null)


func _list_candidates(level_id: String) -> Result:
	var root := _world_path(level_id)
	var commits_root := root.path_join(".revisions/commits")
	var observed_generation := 0
	var candidates: Array[Dictionary] = []
	if DirAccess.dir_exists_absolute(commits_root):
		if not _is_safe_path(commits_root, false):
			return _failure(&"path_rejected", "The committed revision directory failed the path policy.")
		var names := DirAccess.get_directories_at(commits_root)
		names.sort()
		for name: String in names:
			if not _is_generation_name(name):
				continue
			var generation := int(name)
			observed_generation = maxi(observed_generation, generation)
			var candidate_path := commits_root.path_join(name)
			if not _is_safe_path(candidate_path, false):
				candidates.append({"generation": generation, "path": candidate_path,
					"metadata_error": &"path_rejected", "revision_id": ""})
				continue
			var metadata_path := candidate_path.path_join("commit.json")
			var metadata_read := _read_json(metadata_path, 65_536)
			if not metadata_read.ok or not metadata_read.details.value is Dictionary:
				candidates.append({"generation": generation, "path": candidate_path,
					"metadata_error": &"corrupt_metadata", "revision_id": ""})
				continue
			var metadata: Dictionary = metadata_read.details.value
			if metadata.has("metadata_version") \
					and int(metadata.get("metadata_version", -1)) != COMMIT_METADATA_VERSION:
				candidates.append({"generation": generation, "path": candidate_path,
					"metadata_error": &"unsupported_revision_metadata",
					"revision_id": str(metadata.get("revision_id", ""))})
				continue
			if not _valid_commit_metadata(level_id, generation, metadata):
				candidates.append({"generation": generation, "path": candidate_path,
					"metadata_error": &"corrupt_metadata", "revision_id": str(metadata.get("revision_id", ""))})
				continue
			metadata["path"] = candidate_path
			candidates.append(metadata)
	var seed := {"generation": 0, "path": root, "kind": &"seed", "label": "Seed",
		"revision_id": "", "parent_revision_id": "", "display_name": "", "manifest_sha256": "",
		"metadata_error": &""}
	var seed_bytes := _read_bytes(root.path_join("world.json"), MAX_MANIFEST_BYTES)
	if not seed_bytes.ok:
		seed["metadata_error"] = &"corrupt_seed"
	else:
		var seed_result: Variant = _codec_result(&"read_manifest", [seed_bytes.details.bytes])
		if not _result_ok(seed_result):
			seed["metadata_error"] = _result_code(seed_result, &"corrupt_seed")
		else:
			var seed_data: Dictionary = _result_data(seed_result)
			var seed_manifest: Dictionary = seed_data.get("manifest", {})
			seed["revision_id"] = str(seed_manifest.get("revision_id", ""))
			seed["display_name"] = str(seed_manifest.get("display_name", ""))
			seed["manifest_sha256"] = _sha256(seed_bytes.details.bytes)
	candidates.append(seed)
	# Numeric directory names sort lexically because they are zero-padded.
	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.get("generation", 0)) > int(b.get("generation", 0)))
	return _success(null, null, {"candidates": candidates,
		"observed_generation": observed_generation})


func _load_candidate(level_id: String, candidate: Dictionary,
		observed_generation: int) -> Result:
	var candidate_path := str(candidate.get("path", ""))
	var generation := int(candidate.get("generation", 0))
	if not StringName(candidate.get("metadata_error", &"")).is_empty():
		return _failure(StringName(candidate.get("metadata_error")),
			"Committed generation metadata is missing or invalid.", null, {"generation": generation})
	var is_seed := generation == 0
	var manifest_path := candidate_path.path_join("world.json")
	var manifest_read := _read_bytes(manifest_path, MAX_MANIFEST_BYTES)
	if not manifest_read.ok:
		return _failure(&"corrupt_manifest", "Could not read revision manifest: %s" % manifest_read.detail,
			null, {"generation": generation})
	var manifest_bytes: PackedByteArray = manifest_read.details.bytes
	var actual_digest := _sha256(manifest_bytes)
	if not is_seed and actual_digest != str(candidate.get("manifest_sha256", "")):
		return _failure(&"manifest_digest_mismatch", "Committed manifest digest does not match its metadata.",
			null, {"generation": generation, "expected": candidate.get("manifest_sha256", ""),
			"actual": actual_digest})
	var manifest_result: Variant = _codec_result(&"read_manifest", [manifest_bytes])
	if not _result_ok(manifest_result):
		var manifest_code := _result_code(manifest_result, &"invalid_manifest")
		return _failure(manifest_code, _result_detail(manifest_result), null,
			{"generation": generation})
	var manifest_data: Dictionary = _result_data(manifest_result)
	var manifest: Dictionary = manifest_data.get("manifest", {})
	if manifest.is_empty() or str(manifest.get("level_id", "")) != level_id:
		return _failure(&"corrupt_manifest", "The manifest level ID does not match its directory.", null,
			{"generation": generation})
	var revision_id := str(manifest.get("revision_id", ""))
	if is_seed:
		if not _is_uuid(revision_id) or manifest.get("parent_revision_id") != null:
			return _failure(&"corrupt_seed", "The seed revision identity or parent is invalid.", null)
	else:
		if revision_id != str(candidate.get("revision_id", "")):
			return _failure(&"corrupt_manifest", "The manifest revision ID does not match its commit metadata.",
				null, {"generation": generation})
		if str(manifest.get("parent_revision_id", "")) != str(candidate.get("parent_revision_id", "")):
			return _failure(&"corrupt_manifest", "The manifest parent does not match its commit metadata.",
				null, {"generation": generation})
	var chunk_reader := _make_chunk_reader(_world_path(level_id),
		candidate_path if not is_seed else "", generation)
	var full_result: Variant = _codec_result(&"read_level", [manifest_bytes, chunk_reader, _catalog])
	if not _result_ok(full_result):
		var full_code := _result_code(full_result, &"invalid_level")
		return _failure(full_code, _result_detail(full_result), null,
			{"generation": generation})
	var decoded: Dictionary = _result_data(full_result)
	if not decoded.has("manifest") or not decoded.has("chunks") \
			or not decoded["manifest"] is Dictionary or not decoded["chunks"] is Dictionary:
		return _failure(&"codec_contract", "The injected codec returned an unexpected read_level result.",
			null, {"generation": generation})
	manifest = decoded["manifest"]
	if str(manifest.get("revision_id", "")) != revision_id:
		return _failure(&"corrupt_manifest", "The validated manifest revision identity changed.", null,
			{"generation": generation})
	var metadata_kind := StringName(candidate.get("kind", &"seed"))
	var head := Head.new({
		"level_id": level_id,
		"revision_id": revision_id,
		"parent_revision_id": "" if is_seed else str(candidate.get("parent_revision_id", "")),
		"generation": generation,
		"observed_generation": observed_generation,
		"kind": metadata_kind,
		"label": "Seed" if is_seed else str(candidate.get("label", "")),
		"display_name": str(manifest.get("display_name", "")),
		"manifest_sha256": actual_digest,
	})
	var source := Source.new(head, manifest_bytes, chunk_reader)
	return _success(head, source, {"data": decoded, "candidate": candidate.duplicate(true),
		"manifest_sha256": actual_digest, "seed": is_seed})


func _find_revision(level_id: String, revision_id: String) -> Result:
	if not _is_uuid(revision_id):
		return _failure(&"invalid_revision_id", "Revision selection must be a UUID.")
	var candidates_result := _list_candidates(level_id)
	if not candidates_result.ok:
		return candidates_result
	for candidate_variant: Variant in candidates_result.details.candidates:
		var candidate: Dictionary = candidate_variant
		if StringName(candidate.get("metadata_error", &"")).is_empty() \
				and str(candidate.get("revision_id", "")) == revision_id:
			return _success(null, null, {"candidate": candidate.duplicate(true)})
		if int(candidate.get("generation", -1)) == 0:
			var seed_bytes := _read_bytes(_world_path(level_id).path_join("world.json"), MAX_MANIFEST_BYTES)
			if seed_bytes.ok:
				var parsed: Variant = _codec_result(&"read_manifest", [seed_bytes.details.bytes])
				if _result_ok(parsed):
					var data: Dictionary = _result_data(parsed)
					var seed_manifest: Dictionary = data.get("manifest", {})
					if str(seed_manifest.get("revision_id", "")) == revision_id:
						return _success(null, null, {"candidate": candidate.duplicate(true)})
	return _failure(&"revision_not_found", "The selected seed or named revision is unavailable.")


func _chunk_refs(manifest: Dictionary) -> Result:
	var raw: Variant = manifest.get("chunks", null)
	if not raw is Array:
		return _failure(&"corrupt_manifest", "The validated manifest has no chunk index array.")
	var refs: Dictionary = {}
	for record_variant: Variant in raw:
		if not record_variant is Dictionary:
			return _failure(&"corrupt_manifest", "A chunk index record is not a dictionary.")
		var record: Dictionary = record_variant
		var cell_data: Variant = record.get("cell", null)
		if not cell_data is Array or cell_data.size() != 2:
			return _failure(&"corrupt_manifest", "A chunk index record has no two-axis cell.")
		var cell := Vector2i(int(cell_data[0]), int(cell_data[1]))
		if refs.has(cell):
			return _failure(&"corrupt_manifest", "The manifest contains duplicate cell %s." % [cell])
		refs[cell] = record.duplicate(true)
	return _success(null, null, {"refs": refs})


func _make_chunk_reader(root_path: String, preferred_generation_path: String,
		max_generation: int) -> Callable:
	var locations: Array[String] = []
	if not preferred_generation_path.is_empty():
		locations.append(preferred_generation_path)
	var commits_root := root_path.path_join(".revisions/commits")
	if DirAccess.dir_exists_absolute(commits_root):
		var generations := DirAccess.get_directories_at(commits_root)
		generations.sort()
		generations.reverse()
		for generation_name: String in generations:
			if not _is_generation_name(generation_name):
				continue
			var generation := int(generation_name)
			if generation > max_generation:
				continue
			var generation_path := commits_root.path_join(generation_name)
			var metadata_result := _read_json(generation_path.path_join("commit.json"), 65_536)
			if not metadata_result.ok or not metadata_result.details.value is Dictionary \
					or not _valid_commit_metadata(root_path.get_file(), generation,
						metadata_result.details.value):
				continue
			if not locations.has(generation_path):
				locations.append(generation_path)
	if not locations.has(root_path):
		locations.append(root_path)
	var cache: Dictionary = {}
	return Callable(self, "_read_chunk_from_locations").bind(locations, cache)


func _read_chunk_from_locations(relative_path: String, locations: Array[String],
		cache: Dictionary) -> PackedByteArray:
	if not _is_chunk_relative_path(relative_path):
		return PackedByteArray()
	var digest := relative_path.get_file().trim_suffix(".json")
	if cache.has(digest):
		return cache[digest].duplicate()
	for directory: String in locations:
		var candidate_path := directory.path_join(relative_path)
		if not FileAccess.file_exists(candidate_path):
			continue
		if not _is_safe_path(candidate_path, false):
			return PackedByteArray()
		var content := _read_bytes(candidate_path, MAX_CHUNK_BYTES)
		if not content.ok:
			continue
		var bytes: PackedByteArray = content.details.bytes
		if _sha256(bytes) == digest:
			cache[digest] = bytes.duplicate()
			return bytes
	return PackedByteArray()


func _read_payload_from_source(source: Source, digest: String) -> Result:
	if source == null or not _is_digest(digest):
		return _failure(&"invalid_digest", "The parent references an invalid chunk digest.")
	var bytes: Variant = source.read_chunk.call("chunks/%s.json" % digest)
	if not bytes is PackedByteArray or bytes.is_empty() or _sha256(bytes) != digest:
		return _failure(&"payload_not_found", "No complete verified payload exists for digest %s." % digest)
	return _success(null, null, {"bytes": bytes.duplicate()})


func _verify_staged_generation(generation_path: String, metadata: Dictionary) -> bool:
	var manifest_result := _read_bytes(generation_path.path_join("world.json"), MAX_MANIFEST_BYTES)
	var metadata_result := _read_json(generation_path.path_join("commit.json"), 65_536)
	if not manifest_result.ok or not metadata_result.ok:
		return false
	if _sha256(manifest_result.details.bytes) != str(metadata.get("manifest_sha256", "")):
		return false
	if not _commit_metadata_equal(metadata_result.details.value, metadata):
		return false
	return true


func _commit_metadata_equal(actual_value: Variant, expected: Dictionary) -> bool:
	if not actual_value is Dictionary:
		return false
	var actual: Dictionary = actual_value
	return int(actual.get("metadata_version", -1)) == int(expected.get("metadata_version", -2)) \
		and str(actual.get("level_id", "")) == str(expected.get("level_id", "")) \
		and int(actual.get("generation", -1)) == int(expected.get("generation", -2)) \
		and str(actual.get("revision_id", "")) == str(expected.get("revision_id", "")) \
		and str(actual.get("parent_revision_id", "")) == str(expected.get("parent_revision_id", "")) \
		and str(actual.get("kind", "")) == str(expected.get("kind", "")) \
		and str(actual.get("label", "")) == str(expected.get("label", "")) \
		and str(actual.get("display_name", "")) == str(expected.get("display_name", "")) \
		and str(actual.get("manifest_sha256", "")) == str(expected.get("manifest_sha256", ""))


func _valid_commit_metadata(level_id: String, generation: int,
		metadata: Dictionary) -> bool:
	return int(metadata.get("metadata_version", -1)) == COMMIT_METADATA_VERSION \
		and str(metadata.get("level_id", "")) == level_id \
		and int(metadata.get("generation", -1)) == generation \
		and _is_uuid(str(metadata.get("revision_id", ""))) \
		and _is_uuid(str(metadata.get("parent_revision_id", ""))) \
		and StringName(metadata.get("kind", &"")) in [&"autosave", &"named", &"metadata"] \
		and _is_digest(str(metadata.get("manifest_sha256", "")))


func _available_revisions(candidates: Array) -> Array[Dictionary]:
	var available: Array[Dictionary] = []
	for candidate_variant: Variant in candidates:
		var candidate: Dictionary = candidate_variant
		if not StringName(candidate.get("metadata_error", &"")).is_empty():
			continue
		var kind := StringName(candidate.get("kind", &"seed"))
		if kind != &"seed" and kind != &"named":
			continue
		available.append({"revision_id": str(candidate.get("revision_id", "")),
			"generation": int(candidate.get("generation", 0)), "kind": kind,
			"label": str(candidate.get("label", "")),
			"display_name": str(candidate.get("display_name", ""))})
	return available


func _read_json(path: String, max_bytes: int) -> Result:
	var read := _read_bytes(path, max_bytes)
	if not read.ok:
		return read
	var text: String = read.details.bytes.get_string_from_utf8()
	var value: Variant = JSON.parse_string(text)
	if value == null:
		return _failure(&"corrupt_metadata", "JSON metadata is malformed.")
	return _success(null, null, {"value": value})


func _read_bytes(path: String, max_bytes: int) -> Result:
	if not _is_safe_path(path, false):
		return _failure(&"path_rejected", "The file path failed the app containment policy.")
	if not FileAccess.file_exists(path):
		return _failure(&"not_found", "File does not exist.")
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return _failure(&"io_error", "Could not open file (error %d)." % FileAccess.get_open_error())
	var length := file.get_length()
	if length < 0 or length > max_bytes:
		file.close()
		return _failure(&"size_limit", "File size %d exceeds the %d-byte limit." % [length, max_bytes])
	var bytes := file.get_buffer(length)
	var error := file.get_error()
	file.close()
	if error != OK and error != ERR_FILE_EOF:
		return _failure(&"io_error", "Could not read file bytes (error %d)." % error)
	if bytes.size() != length:
		return _failure(&"io_error", "File read was incomplete.")
	return _success(null, null, {"bytes": bytes})


func _write_bytes(path: String, bytes: PackedByteArray) -> bool:
	if not _is_safe_path(path, true):
		return false
	if not _ensure_directory(path.get_base_dir()):
		return false
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_buffer(bytes)
	file.flush()
	var error := file.get_error()
	file.close()
	if error != OK:
		return false
	var readback := _read_bytes(path, maxi(bytes.size(), 1))
	return readback.ok and readback.details.bytes == bytes


func _ensure_directory(path: String) -> bool:
	if not _is_safe_path(path, true):
		return false
	if DirAccess.dir_exists_absolute(path):
		return true
	return DirAccess.make_dir_recursive_absolute(path) == OK


func _is_safe_path(path: String, for_write: bool) -> bool:
	if _root_path.is_empty() or path.is_empty():
		return false
	var normalized := path.simplify_path()
	var root := _root_path.trim_suffix("/")
	var is_root := normalized == root
	if not is_root and not normalized.begins_with(root + "/"):
		return false
	if not _path_guard.is_valid():
		return false
	var result: Variant = _path_guard.call(root, normalized, for_write)
	return bool(result)


func _authorize(operation: StringName, level_id: String) -> bool:
	if not _authorize_write.is_valid():
		return false
	return bool(_authorize_write.call(operation, level_id))


func _codec_result(method: StringName, arguments: Array) -> Variant:
	var maybe_callable: Variant = _codec.get(method, Callable())
	if not maybe_callable is Callable or not maybe_callable.is_valid():
		return null
	return maybe_callable.callv(arguments)


func _promote_manifest_catalog_minor(manifest: Dictionary, chunks: Dictionary) -> bool:
	var catalog: Variant = manifest.get("catalog", null)
	if not catalog is Dictionary:
		return true # The format codec will return the appropriate manifest error.
	var required := _required_catalog_minor_for_chunks(chunks)
	if required < 0:
		return false
	var current := int(catalog.get("min_minor", 0))
	if required <= current:
		return true
	var promoted: Dictionary = catalog.duplicate(true)
	promoted["min_minor"] = required
	manifest["catalog"] = promoted
	return true


func _required_catalog_minor_for_chunks(chunks: Dictionary) -> int:
	var callback: Variant = _codec.get(&"required_catalog_minor_for_chunk", Callable())
	if not callback is Callable or not callback.is_valid():
		return 0
	var required := 0
	for chunk_value: Variant in chunks.values():
		if not chunk_value is Dictionary:
			return -1
		var value: Variant = callback.call(chunk_value)
		if not (value is int or value is float) or not is_finite(float(value)) \
				or float(value) < 0.0 or float(value) > 2147483647.0:
			return -1
		required = maxi(required, int(value))
	return required


func _codec_bytes(method: StringName, arguments: Array) -> PackedByteArray:
	var value: Variant = _codec_result(method, arguments)
	return value if value is PackedByteArray else PackedByteArray()


func _result_ok(result: Variant) -> bool:
	if result is Dictionary:
		return bool(result.get("ok", false))
	return result != null and bool(result.get("ok"))


func _result_code(result: Variant, fallback: StringName) -> StringName:
	var value: Variant = result.get("code", fallback) if result is Dictionary else \
		(result.get("code") if result != null else fallback)
	return StringName(value) if value != null and not str(value).is_empty() else fallback


func _result_detail(result: Variant) -> String:
	var value: Variant = result.get("detail", "") if result is Dictionary else \
		(result.get("detail") if result != null else "")
	return str(value)


func _result_data(result: Variant) -> Dictionary:
	var value: Variant = result.get("data", {}) if result is Dictionary else \
		(result.get("data") if result != null else {})
	return value if value is Dictionary else {}


func _is_incompatible_code(code: StringName) -> bool:
	return code in [&"unsupported_schema", &"catalog_incompatible", &"unsupported_format",
		&"unsupported_version", &"incompatible_schema", &"incompatible_catalog",
		&"missing_environment", &"missing_asset", &"invalid_catalog",
		&"unsupported_revision_metadata", &"path_rejected"]


func _is_configured() -> bool:
	if not _authorize_write.is_valid() or not _path_guard.is_valid() or _root_path.is_empty():
		return false
	for method: StringName in [&"read_manifest", &"read_level", &"encode_manifest", &"encode_chunk"]:
		var codec_callable: Variant = _codec.get(method, Callable())
		if not codec_callable is Callable or not codec_callable.is_valid():
			return false
	return true


func _required_schema_version_for_chunks(chunks: Dictionary) -> int:
	var required := 1
	var helper_variant: Variant = _codec.get(&"required_schema_version_for_chunk", Callable())
	var helper := Callable()
	if helper_variant is Callable:
		helper = helper_variant
	for chunk_variant: Variant in chunks.values():
		if not chunk_variant is Dictionary:
			continue
		var chunk: Dictionary = chunk_variant
		var version := 1
		if helper.is_valid():
			var helper_result: Variant = helper.call(chunk)
			if _is_schema_version_number(helper_result):
				version = int(helper_result)
		required = maxi(required, version)
	return required


func _promote_catalog_requirement(manifest: Dictionary, chunks: Dictionary) -> void:
	var catalog_value: Variant = manifest.get("catalog")
	if not catalog_value is Dictionary:
		return
	var current_minor: Variant = catalog_value.get("min_minor")
	if not _is_catalog_minor_number(current_minor):
		return
	var helper_variant: Variant = _codec.get(&"required_catalog_minor_for_chunk", Callable())
	if not helper_variant is Callable or not helper_variant.is_valid():
		return
	var required_minor := 0
	for chunk_variant: Variant in chunks.values():
		if not chunk_variant is Dictionary:
			continue
		var helper_result: Variant = helper_variant.call(chunk_variant)
		if _is_catalog_minor_number(helper_result):
			required_minor = maxi(required_minor, int(helper_result))
	catalog_value["min_minor"] = maxi(int(current_minor), required_minor)
	manifest["catalog"] = catalog_value


func _is_catalog_minor_number(value: Variant) -> bool:
	if typeof(value) != TYPE_INT and typeof(value) != TYPE_FLOAT:
		return false
	var numeric := float(value)
	return is_finite(numeric) and floorf(numeric) == numeric \
		and numeric >= 0.0 and numeric <= 65535.0


func _is_schema_version_number(value: Variant) -> bool:
	if typeof(value) != TYPE_INT and typeof(value) != TYPE_FLOAT:
		return false
	var numeric := float(value)
	return is_finite(numeric) and floorf(numeric) == numeric \
		and numeric >= 1.0 and numeric <= 65535.0


func _world_path(level_id: String) -> String:
	return _root_path.path_join(level_id)


func _generation_path(level_id: String, generation: int) -> String:
	return _world_path(level_id).path_join(".revisions/commits").path_join(_generation_name(generation))


func _generation_name(generation: int) -> String:
	return str(generation).pad_zeros(GENERATION_WIDTH)


func _is_generation_name(name: String) -> bool:
	if name.length() != GENERATION_WIDTH:
		return false
	for character: String in name:
		if not "0123456789".contains(character):
			return false
	var digits := name
	while digits.begins_with("0"):
		digits = digits.substr(1)
	if digits.is_empty() or digits.length() > 19:
		return false
	if digits.length() == 19 and digits > "9223372036854775807":
		return false
	var value := int(name)
	return value > 0 and _generation_name(value) == name


func _is_chunk_relative_path(path: String) -> bool:
	return path.begins_with("chunks/") and path.count("/") == 1 \
		and _is_digest(path.get_file().trim_suffix(".json")) \
		and path.get_file().ends_with(".json")


func _is_digest(value: String) -> bool:
	if value.length() != 64:
		return false
	for character: String in value:
		if not "0123456789abcdef".contains(character):
			return false
	return true


func _is_uuid(value: String) -> bool:
	if value.length() != 36 or value != value.to_lower():
		return false
	for index: int in [8, 13, 18, 23]:
		if value[index] != "-":
			return false
	for index: int in range(value.length()):
		if index in [8, 13, 18, 23]:
			continue
		if not "0123456789abcdef".contains(value[index]):
			return false
	return true


func _new_uuid() -> String:
	var bytes := Crypto.new().generate_random_bytes(16)
	if bytes.size() != 16:
		bytes = (str(Time.get_unix_time_from_system()) + str(randi())).sha256_buffer().slice(0, 16)
	bytes[6] = (bytes[6] & 0x0f) | 0x40
	bytes[8] = (bytes[8] & 0x3f) | 0x80
	var hex := bytes.hex_encode()
	return "%s-%s-%s-%s-%s" % [hex.substr(0, 8), hex.substr(8, 4), hex.substr(12, 4),
		hex.substr(16, 4), hex.substr(20, 12)]


func _sha256(bytes: PackedByteArray) -> String:
	var hashing := HashingContext.new()
	if hashing.start(HashingContext.HASH_SHA256) != OK:
		return ""
	if hashing.update(bytes) != OK:
		return ""
	return hashing.finish().hex_encode()


func _sorted_cells(values: Array) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for value: Variant in values:
		if value is Vector2i:
			cells.append(value)
	cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return a.x < b.x if a.x != b.x else a.y < b.y)
	return cells


func _all_cells(chunks: Dictionary) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for cell: Variant in chunks.keys():
		if cell is Vector2i:
			result.append(cell)
	result.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return a.x < b.x if a.x != b.x else a.y < b.y)
	return result


func _has_recovery_ack(level_id: String, head: Head) -> bool:
	return _recovery_acknowledgements.has(_ack_key(level_id, head))


func _ack_key(level_id: String, head: Head) -> String:
	return "%s|%d|%d|%s|%s|%d|%s|%s" % [level_id, head.generation,
		head.observed_generation, head.revision_id, head.manifest_sha256,
		head.recovery_generation, head.recovery_revision_id, head.recovery_code]


func _has_control_chars(value: String) -> bool:
	for index: int in range(value.length()):
		var codepoint := value.unicode_at(index)
		if codepoint < 32 or codepoint == 127:
			return true
	return false


func _fault(point: StringName, context: Dictionary) -> bool:
	if not _fault_injector.is_valid():
		return false
	return bool(_fault_injector.call(point, context.duplicate(true)))


func _cleanup_empty_staging(path: String) -> void:
	var generation_path := path.path_join("generation")
	if DirAccess.dir_exists_absolute(generation_path):
		DirAccess.remove_absolute(generation_path)
	if DirAccess.dir_exists_absolute(path):
		DirAccess.remove_absolute(path)


func _success(head: Head, source: Source, details: Dictionary = {}) -> Result:
	return Result.new(true, &"ok", "", head, source, details)


func _failure(code: StringName, detail: String, head: Head = null,
		details: Dictionary = {}) -> Result:
	return Result.new(false, code, detail, head, null, details)
