extends "res://tests/sandboxed_test.gd"

const StoreScript := preload("res://features/world_authoring/revisions/world_revision_store.gd")
const FakeCodecScript := preload("res://tests/world_authoring/revisions/fake_world_codec.gd")

const CATALOG := {"id": "fixture.catalog", "major": 1, "minor": 2}
const PLACEMENT_ID := "12345678-1234-4234-8234-123456789abc"
const LEVEL_CELLS: Array[Vector2i] = [
	Vector2i(-1, -1), Vector2i(-1, 0), Vector2i(0, -1), Vector2i(0, 0),
]

var _ok := true
var _checks := 0
var _can_write := true
var _fault_at := &""
var _local_root := "user://authored_worlds/revision_store_test_%d" % OS.get_process_id()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_remove_tree(ProjectSettings.globalize_path(_local_root))
	var codec := FakeCodecScript.new()
	var store := _new_store(codec)
	var seed_chunks := _make_chunks()
	var created: WorldRevisionStore.Result = store.create_local(_seed_metadata(), seed_chunks)
	_check(created.ok, "create a validated four-cell local seed: %s" % created.detail)
	if not created.ok:
		_finish()
		return
	var level_id := created.head.level_id
	_check(_is_lower_uuid(level_id), "store generates a canonical lowercase UUID level ID")
	_check(created.head.generation == 0 and created.head.kind == &"seed",
		"seed is the immutable generation-zero working head")
	_check(created.source.manifest_bytes.size() > 0 and created.source.read_chunk.is_valid(),
		"seed resolution returns immutable manifest bytes and a strict chunk reader")
	var root_manifest_path := _world_path(level_id).path_join("world.json")
	var seed_manifest_bytes := FileAccess.get_file_as_bytes(root_manifest_path)
	var seed_refs := _refs_for(created.details.data.manifest)
	var seed_hashes := _digest_map(seed_refs)
	_check(int(created.details.data.manifest.catalog.min_minor) == 0,
		"a marker-0 seed without newer features keeps its requested catalog marker")
	var promotion_chunks := _make_chunks()
	var promotion_seed := store.create_local(_seed_metadata(), promotion_chunks)
	_check(promotion_seed.ok, "create a second marker-0 seed for catalog promotion coverage")
	if promotion_seed.ok:
		var promotion_seed_bytes: PackedByteArray = promotion_seed.source.manifest_bytes
		var promotion_snapshot := _snapshot(promotion_seed.details.data)
		var promotion_cell := Vector2i(0, 0)
		var promotion_chunk: Dictionary = promotion_snapshot.chunks[promotion_cell].duplicate(true)
		promotion_chunk["required_catalog_minor_for_test"] = 2
		promotion_snapshot.chunks[promotion_cell] = promotion_chunk
		var promoted := store.save_local(promotion_seed.head.level_id, promotion_seed.head,
			promotion_snapshot, [promotion_cell], StoreScript.SaveKind.AUTOSAVE)
		_check(promoted.ok, "save newer chunk content: %s / %s" % [promoted.code, promoted.detail])
		if promoted.ok:
			var promoted_readback := store.inspect_local(promotion_seed.head.level_id)
			_check(promoted_readback.ok
				and int(promoted_readback.details.data.manifest.catalog.min_minor) == 2,
				"saving newer chunk content promotes only the candidate manifest marker")
			var seed_again := store.resolve_local(promotion_seed.head.level_id,
				promoted.head, promotion_seed.head.revision_id)
			_check(seed_again.ok and seed_again.source.manifest_bytes == promotion_seed_bytes
				and int(seed_again.details.data.manifest.catalog.min_minor) == 0,
				"catalog promotion preserves byte-identical legacy seed revisions")
	_check(seed_refs.size() == 4, "the seed indexes all four signed cells")
	_check(created.details.available_revisions.size() == 1
		and created.details.available_revisions[0].revision_id == created.head.revision_id,
		"inspection exposes the selectable seed revision identity")
	var resolved_seed := store.resolve_local(level_id, created.head, created.head.revision_id)
	_check(resolved_seed.ok and resolved_seed.head.revision_id == created.head.revision_id,
		"explicit seed selection resolves through the same validated source contract")
	_check(resolved_seed.source.read_chunk.call("../world.json").is_empty(),
		"source reader refuses a path outside canonical content-addressed chunk names")

	# Move one stable record from the negative-X owner to the positive-X owner.
	var crossing := _snapshot(created.details.data)
	var left: Dictionary = crossing.chunks[Vector2i(-1, 0)]
	var right: Dictionary = crossing.chunks[Vector2i(0, 0)]
	var move: Dictionary = left.placements.pop_back()
	right.placements.append(move)
	crossing.chunks[Vector2i(-1, 0)] = left
	crossing.chunks[Vector2i(0, 0)] = right
	var moved: WorldRevisionStore.Result = store.save_local(level_id, created.head, crossing,
		[Vector2i(-1, 0), Vector2i(0, 0)], StoreScript.SaveKind.AUTOSAVE)
	_check(moved.ok, "publish a cross-origin owner transfer: %s" % moved.detail)
	if not moved.ok:
		_finish()
		return
	_check(moved.details.written_cells.size() == 2 and moved.details.written_payloads.size() == 2,
		"sparse commit writes exactly the two changed owner payloads")
	_check(moved.head.parent_revision_id == created.head.revision_id
		and moved.head.generation == 1 and not moved.head.recovered,
		"the first commit links to the seed and advances the working generation")
	var moved_readback: WorldRevisionStore.Result = store.inspect_local(level_id)
	_check(moved_readback.ok, "inspect reopens the committed working snapshot")
	if not moved_readback.ok:
		_finish()
		return
	var moved_data: Dictionary = moved_readback.details.data
	_check(FileAccess.get_file_as_bytes(root_manifest_path) == seed_manifest_bytes,
		"published seed manifest bytes remain unchanged")
	var moved_refs := _refs_for(moved_data.manifest)
	_check(_digest_map(moved_refs)[Vector2i(-1, -1)] == seed_hashes[Vector2i(-1, -1)]
		and _digest_map(moved_refs)[Vector2i(0, -1)] == seed_hashes[Vector2i(0, -1)],
		"unchanged neighbour cell hashes are reused byte-for-byte")
	_check(_placement_owner_count(moved_data.chunks, PLACEMENT_ID) == 1
		and moved_data.chunks[Vector2i(0, 0)].placements[0].placement_id == PLACEMENT_ID,
		"the moved stable placement appears once in its new owner cell")
	var named_snapshot := _snapshot(moved_data)
	var coalesced := store.save_local(level_id, moved.head, named_snapshot, [],
		StoreScript.SaveKind.AUTOSAVE)
	_check(coalesced.ok and bool(coalesced.details.no_op)
		and coalesced.head.generation == moved.head.generation,
		"a clean autosave coalesces without creating another generation")
	var named := store.save_local(level_id, moved.head, named_snapshot, [],
		StoreScript.SaveKind.NAMED, "Boundary checkpoint")
	_check(named.ok and named.head.kind == &"named" and named.head.generation == 2,
		"a named checkpoint can commit without dirty chunk payloads")
	_check(named.details.written_payloads.is_empty() and named.details.written_cells.is_empty(),
		"metadata-only named save writes zero chunk payloads")
	var named_resolved := store.resolve_local(level_id, named.head, named.head.revision_id)
	_check(named_resolved.ok and named_resolved.head.kind == &"named"
		and named_resolved.details.data.chunks == moved_data.chunks,
		"an explicit named revision resolves to its exact decoded snapshot")
	var renamed := store.rename_local(level_id, named.head, "Revised Garden")
	_check(renamed.ok and renamed.head.display_name == "Revised Garden"
		and renamed.head.parent_revision_id == named.head.revision_id,
		"rename publishes a metadata-only parent-linked revision")
	_check(renamed.details.written_payloads.is_empty(), "rename writes no chunk payloads")
	var renamed_readback: WorldRevisionStore.Result = store.inspect_local(level_id)
	_check(renamed_readback.ok, "renamed revision remains the readable working head")
	if not renamed_readback.ok:
		_finish()
		return

	# Two stores that inspected the same head cannot both publish from it.
	var writer_a := _new_store(codec)
	var writer_b := _new_store(codec)
	var stamp := writer_a.inspect_local(level_id).head
	var race_snapshot := _snapshot(renamed_readback.details.data)
	var winner := writer_a.save_local(level_id, stamp, race_snapshot, [],
		StoreScript.SaveKind.NAMED, "Race winner")
	var loser := writer_b.save_local(level_id, stamp, race_snapshot, [],
		StoreScript.SaveKind.NAMED, "Race loser")
	_check(winner.ok and not loser.ok and loser.code == &"stale_head",
		"a stale concurrent writer is rejected without replacing the winner")
	var after_race := store.inspect_local(level_id)
	_check(after_race.ok and after_race.head.revision_id == winner.head.revision_id,
		"the winning revision remains the working head")

	# Staging faults remain undiscoverable, then the exact snapshot can retry.
	var fault_store := _new_store(codec, Callable(self, "_inject_fault"))
	var before_fault := fault_store.inspect_local(level_id)
	var fault_snapshot := _snapshot(before_fault.details.data)
	var affected := Vector2i(0, 0)
	fault_snapshot.chunks[affected].placements.append(
		{"placement_id": "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa", "asset_id": "fixture.flower"})
	_fault_at = &"after_payload_write"
	var interrupted := fault_store.save_local(level_id, before_fault.head, fault_snapshot,
		[affected], StoreScript.SaveKind.AUTOSAVE)
	_fault_at = &""
	_check(not interrupted.ok and interrupted.code == &"interrupted"
		and DirAccess.dir_exists_absolute(str(interrupted.details.staging_path)),
		"fault after payload staging retains the undiscoverable staging directory")
	var after_fault := fault_store.inspect_local(level_id)
	_check(after_fault.ok and after_fault.head.same_stamp(before_fault.head),
		"interrupted staging does not move the current head or expose a partial revision")
	var retried := fault_store.save_local(level_id, before_fault.head, fault_snapshot,
		[affected], StoreScript.SaveKind.AUTOSAVE)
	_check(retried.ok and retried.head.generation == before_fault.head.generation + 1,
		"the same snapshot can retry successfully after an interrupted stage")

	# A returned post-publication fault is recoverable as the complete new head.
	var commit_fault_store := _new_store(codec, Callable(self, "_inject_fault"))
	var before_commit_fault := commit_fault_store.inspect_local(level_id)
	var committed_snapshot := _snapshot(before_commit_fault.details.data)
	committed_snapshot.chunks[Vector2i(-1, -1)].placements.append(
		{"placement_id": "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb", "asset_id": "fixture.rock"})
	_fault_at = &"after_generation_publish"
	var after_publish_fault := commit_fault_store.save_local(level_id, before_commit_fault.head,
		committed_snapshot, [Vector2i(-1, -1)], StoreScript.SaveKind.AUTOSAVE)
	_fault_at = &""
	_check(not after_publish_fault.ok and after_publish_fault.code == &"committed_unacknowledged",
		"a publication acknowledgement fault is reported distinctly")
	var reopened_commit := commit_fault_store.inspect_local(level_id)
	_check(reopened_commit.ok and reopened_commit.head.revision_id == str(after_publish_fault.details.revision_id),
		"reopen sees a complete generation after a lost commit acknowledgement")

	# Recovery preserves the corrupt generation, requires acknowledgment, and
	# never treats an unsupported newer schema as an older writable head.
	var corrupt_generation := reopened_commit.head.generation
	var corrupt_manifest_path := _generation_path(level_id, corrupt_generation).path_join("world.json")
	_check(_write_bytes(corrupt_manifest_path, "{}".to_utf8_buffer()), "corrupt only the newest commit manifest")
	var recovered := store.inspect_local(level_id)
	_check(recovered.ok and recovered.head.recovered
		and recovered.head.recovery_generation == corrupt_generation
		and recovered.head.observed_generation == corrupt_generation,
		"inspect falls back with explicit recovery provenance and observed generation")
	var recovery_snapshot := _snapshot(recovered.details.data)
	var blocked_save := store.save_local(level_id, recovered.head, recovery_snapshot, [],
		StoreScript.SaveKind.NAMED, "Must acknowledge")
	_check(not blocked_save.ok and blocked_save.code == &"recovery_ack_required",
		"writes cannot silently advance a recovered head")
	var acknowledged := store.acknowledge_recovery(level_id, recovered.head)
	_check(acknowledged.ok and acknowledged.head.same_stamp(recovered.head)
		and acknowledged.details.content_changed == false,
		"recovery acknowledgement is explicit and does not change revision identity")
	var after_recovery := store.save_local(level_id, recovered.head, recovery_snapshot, [],
		StoreScript.SaveKind.NAMED, "Recovered checkpoint")
	_check(after_recovery.ok and after_recovery.head.generation == corrupt_generation + 1
		and after_recovery.head.parent_revision_id == recovered.head.revision_id
		and not after_recovery.head.recovered,
		"acknowledged recovery appends after the corrupt generation without overwriting it")
	_can_write = false
	var denied := store.rename_local(level_id, after_recovery.head, "Denied Rename")
	_check(not denied.ok and denied.code == &"unauthorized",
		"a revoked write capability rejects a later writer call")
	_can_write = true
	var unsupported_manifest_path := _generation_path(level_id, after_recovery.head.generation).path_join("world.json")
	var unsupported_manifest: Dictionary = JSON.parse_string(
		FileAccess.get_file_as_string(unsupported_manifest_path))
	unsupported_manifest["schema_version"] = 2
	var unsupported_bytes := codec.encode_manifest(unsupported_manifest)
	var unsupported_meta_path := _generation_path(level_id, after_recovery.head.generation).path_join("commit.json")
	var unsupported_meta: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(unsupported_meta_path))
	unsupported_meta["manifest_sha256"] = _sha256(unsupported_bytes)
	_check(_write_bytes(unsupported_manifest_path, unsupported_bytes)
		and _write_bytes(unsupported_meta_path, JSON.stringify(unsupported_meta).to_utf8_buffer()),
		"prepare a self-consistent but unsupported latest schema")
	var incompatible := store.inspect_local(level_id)
	_check(not incompatible.ok and incompatible.code == &"unsupported_schema",
		"an incompatible newest schema blocks fallback to older writable revisions")

	# A canonical-looking but uncommitted future folder cannot supply bytes to a
	# valid seed revision selected below it.
	var boundary_world := store.create_local(_seed_metadata(), _make_chunks())
	_check(boundary_world.ok, "create a second world for source-history isolation")
	if boundary_world.ok:
		var incomplete_path := _generation_path(boundary_world.head.level_id, 1)
		_check(DirAccess.make_dir_recursive_absolute(incomplete_path.path_join("chunks")) == OK,
			"prepare a future generation folder with no commit metadata")
		var future_bytes := codec.encode_chunk({"cell": [99, 99], "placements": []})
		var future_digest := _sha256(future_bytes)
		_check(_write_bytes(incomplete_path.path_join("chunks/%s.json" % future_digest), future_bytes),
			"write a unique chunk into the incomplete future folder")
		var isolated_source := store.inspect_local(boundary_world.head.level_id)
		_check(isolated_source.ok and isolated_source.head.recovered
			and isolated_source.head.recovery_generation == 1,
			"inspection falls back to the seed while retaining future-generation provenance")
		if isolated_source.ok:
			_check(isolated_source.source.read_chunk.call("chunks/%s.json" % future_digest).is_empty(),
				"the seed source refuses payloads from an uncommitted future generation")

	_check(FileAccess.get_file_as_bytes(root_manifest_path) == seed_manifest_bytes,
		"seed manifest bytes remain unchanged through saves, recovery and rejection")
	print("World revision store: %d checks, result=%s" % [_checks, "PASS" if _ok else "FAIL"])
	_remove_tree(ProjectSettings.globalize_path(_local_root))
	quit(0 if _ok else 1)


func _new_store(codec: RefCounted, fault_injector: Callable = Callable()) -> WorldRevisionStore:
	var adapters := {
		&"read_manifest": Callable(codec, "read_manifest"),
		&"read_level": Callable(codec, "read_level"),
		&"encode_manifest": Callable(codec, "encode_manifest"),
		&"encode_chunk": Callable(codec, "encode_chunk"),
		&"required_catalog_minor_for_chunk": Callable(self,
			"_required_catalog_minor_for_test_chunk"),
	}
	return StoreScript.new(adapters, CATALOG, Callable(self, "_authorize_write"),
		Callable(self, "_path_guard"), _local_root, fault_injector)


func _authorize_write(_operation: StringName, _level_id: String) -> bool:
	return _can_write


func _path_guard(root_path: String, candidate_path: String, _for_write: bool) -> bool:
	return candidate_path == root_path or candidate_path.begins_with(root_path.trim_suffix("/") + "/")


func _inject_fault(point: StringName, _context: Dictionary) -> bool:
	return point == _fault_at


func _required_catalog_minor_for_test_chunk(chunk: Dictionary) -> int:
	return int(chunk.get("required_catalog_minor_for_test", 0))


func _seed_metadata() -> Dictionary:
	return {
		"format": "sh_world",
		"schema_version": 1,
		"display_name": "Origin Fixture",
		"catalog": {"id": CATALOG.id, "major": CATALOG.major, "min_minor": 0},
		"bounds_cells": {"min": [-1, -1], "max": [0, 0]},
		"spawn": {"position_m": [4.0, 1.5, 4.0], "yaw_deg": 0.0},
		"environment": {"preset_id": "environment.fixture"},
	}


func _make_chunks() -> Dictionary:
	var chunks: Dictionary = {}
	for cell: Vector2i in LEVEL_CELLS:
		chunks[cell] = {"cell": [cell.x, cell.y], "height_samples_m": [0.0], "placements": []}
	chunks[Vector2i(-1, 0)].placements.append({
		"placement_id": PLACEMENT_ID, "asset_id": "fixture.beam"})
	return chunks


func _snapshot(data: Dictionary) -> Dictionary:
	var chunks: Dictionary = {}
	for cell: Variant in data.chunks.keys():
		chunks[cell] = data.chunks[cell].duplicate(true)
	return {"manifest": data.manifest.duplicate(true), "chunks": chunks}


func _refs_for(manifest: Dictionary) -> Dictionary:
	var refs: Dictionary = {}
	for reference: Dictionary in manifest.chunks:
		refs[Vector2i(int(reference.cell[0]), int(reference.cell[1]))] = reference
	return refs


func _digest_map(refs: Dictionary) -> Dictionary:
	var digests: Dictionary = {}
	for cell: Vector2i in refs:
		digests[cell] = refs[cell].sha256
	return digests


func _placement_owner_count(chunks: Dictionary, placement_id: String) -> int:
	var count := 0
	for chunk: Dictionary in chunks.values():
		for placement: Dictionary in chunk.get("placements", []):
			if placement.get("placement_id", "") == placement_id:
				count += 1
	return count


func _world_path(level_id: String) -> String:
	return ProjectSettings.globalize_path(_local_root).path_join(level_id)


func _generation_path(level_id: String, generation: int) -> String:
	return _world_path(level_id).path_join(".revisions/commits").path_join(str(generation).pad_zeros(20))


func _is_lower_uuid(value: String) -> bool:
	return value == value.to_lower() and value.length() == 36


func _sha256(bytes: PackedByteArray) -> String:
	var hashing := HashingContext.new()
	hashing.start(HashingContext.HASH_SHA256)
	hashing.update(bytes)
	return hashing.finish().hex_encode()


func _write_bytes(path: String, bytes: PackedByteArray) -> bool:
	if not DirAccess.dir_exists_absolute(path.get_base_dir()):
		if DirAccess.make_dir_recursive_absolute(path.get_base_dir()) != OK:
			return false
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_buffer(bytes)
	file.flush()
	file.close()
	return FileAccess.get_file_as_bytes(path) == bytes


func _remove_tree(path: String) -> void:
	if not DirAccess.dir_exists_absolute(path):
		return
	for child: String in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(child))
	for child: String in DirAccess.get_directories_at(path):
		_remove_tree(path.path_join(child))
	DirAccess.remove_absolute(path)


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_ok = false
		push_error("FAILED: " + message)


func _finish() -> void:
	print("World revision store: %d checks, result=%s" % [_checks, "PASS" if _ok else "FAIL"])
	quit(0 if _ok else 1)
