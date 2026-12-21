extends "res://tests/sandboxed_test.gd"
## Exercises the portable schema, content safety, stable encoding, catalog
## checks, chunk integrity, transforms, and signed 64 m grid math.
##
## godot --headless --path . --script res://tests/run_all.gd -- --only addons/sh_world_format/tests/test_world_format.gd

const Format = preload("res://addons/sh_world_format/world_format.gd")
const ROUTE_KIND := "station.balance_rope_route"
const ROUTE_CATALOG_MINOR := 2
const LEVEL_ID := "00000000-0000-4000-8000-000000000001"
const REVISION_ID := "00000000-0000-4000-8000-000000000002"
const PLACEMENT_ID := "00000000-0000-4000-8000-000000000003"
const LETTER_UUID := "abcdefab-cdef-4abc-8def-abcdefabcdef"
const RENAMED_ASSET_ID := "scenery.fungusblock"
const LEGACY_SAMPLE_CHUNK_SHA256 := "09547e04fc74f29fbf5edf58ff3ba51fe94fbf38a2948c093fc4b9b7468a1942"

var _failed := false
var _checks := 0
var _read_count := 0
var _chunk_files: Dictionary = {}


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_grid_math()
	_identifier_helpers()
	var sample := _sample_revision()
	_schema_and_codec(sample)
	_validation_and_catalog(sample)
	_integrity_and_stability(sample)
	_v2_feature_data_codec(sample)
	_generic_ordered_refs_portability(sample)
	_v3_water_volume_codec(sample)
	print("=== SH_WORLD_FORMAT: %d checks, %s ===" % [_checks, "FAILED" if _failed else "passed"])
	quit(1 if _failed else 0)


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failed = true
		printerr("FAIL: " + message)


func _grid_math() -> void:
	_check(Format.cell_for_position(Vector3(0.0, 8.0, 0.0)) == Vector2i(0, 0), "Origin belongs to cell [0, 0]")
	_check(Format.cell_for_position(Vector3(63.999, 8.0, 63.999)) == Vector2i(0, 0), "Positions just below 64 m stay in cell zero")
	_check(Format.cell_for_position(Vector3(64.0, 8.0, 64.0)) == Vector2i(1, 1), "Exact positive 64 m boundaries advance to cell one")
	_check(Format.cell_for_position(Vector3(-64.0, 8.0, -64.0)) == Vector2i(-1, -1), "Exact negative 64 m boundaries belong to cell minus one")
	_check(Format.cell_for_position(Vector3(-64.001, 8.0, -0.001)) == Vector2i(-2, -1), "Floor division handles positions below negative boundaries")
	var boundary_cell := Format.cell_for_position(Vector3(-64.0, -12.5, 64.0))
	var boundary_local := Format.local_for_position(Vector3(-64.0, -12.5, 64.0))
	_check(boundary_cell == Vector2i(-1, 1) and boundary_local == Vector3(0.0, -12.5, 0.0),
		"Local coordinates preserve world Y and map exact signed boundaries to zero")
	_check(Format.world_for_position(boundary_cell, boundary_local) == Vector3(-64.0, -12.5, 64.0),
		"World conversion reverses an exact cell/local pair")
	var near_negative_boundary := Format.local_for_position(Vector3(-0.000001, 5.0, -0.000001))
	_check(near_negative_boundary.x >= 0.0 and near_negative_boundary.x < 64.0
		and near_negative_boundary.z >= 0.0 and near_negative_boundary.z < 64.0,
		"Float32 local conversion remains in range just below zero")
	_check(near_negative_boundary.x == Format.MAX_LOCAL_COORDINATE_M,
		"Boundary rounding clamps to the largest float32 below 64 m")
	_check(Format.cell_for_position(Format.world_for_position(Vector2i(-1, -1), near_negative_boundary)) == Vector2i(-1, -1),
		"Clamped boundary local coordinates reconstruct inside their signed owner cell")


func _identifier_helpers() -> void:
	_check(Format.is_canonical_uuid(LEVEL_ID), "Canonical lowercase UUID is accepted")
	_check(not Format.is_canonical_uuid(LETTER_UUID.to_upper()), "Uppercase UUID is rejected")
	_check(not Format.is_canonical_uuid("../../escape"), "A path is not an identity")
	_check(Format.is_sha256_hex("0".repeat(64)), "Lowercase SHA-256 spelling is accepted")
	_check(not Format.is_sha256_hex("A".repeat(64)), "Uppercase digest is rejected")
	_check(not Format.is_sha256_hex("../chunk.json"), "A path is not a digest")
	_check(Format.sha256_hex("abc".to_utf8_buffer()) == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad",
		"SHA-256 helper hashes exact raw bytes")


func _schema_and_codec(sample: Dictionary) -> void:
	var bytes: PackedByteArray = Format.encode_manifest(sample.manifest)
	_check(not bytes.is_empty(), "A valid manifest encodes")
	var parsed := Format.read_manifest(bytes)
	_check(parsed.ok and parsed.data.manifest.level_id == LEVEL_ID, "Encoded manifest reads with stable level identity")
	_check(parsed.ok and parsed.data.manifest.chunks.size() == 4, "Dense bounds around the origin contain exactly four cells")
	if parsed.ok:
		var cells: Array = []
		for entry: Dictionary in parsed.data.manifest.chunks:
			cells.append(entry.cell)
		_check(cells == [[-1, -1], [-1, 0], [0, -1], [0, 0]], "Manifest chunk order is deterministic by X then Z")
		var renamed: Dictionary = parsed.data.manifest.duplicate(true)
		renamed.display_name = "Rose Garden"
		var renamed_again := Format.read_manifest(Format.encode_manifest(renamed))
		_check(renamed_again.ok and renamed_again.data.manifest.display_name == "Rose Garden"
			and renamed_again.data.manifest.level_id == LEVEL_ID,
			"Renaming the display label round-trips while preserving level identity")
		var renamed_level := Format.read_level(Format.encode_manifest(renamed),
			Callable(self, "_read_chunk"), _catalog(true, true))
		_check(renamed_level.ok and renamed_level.data.manifest.level_id == LEVEL_ID
			and renamed_level.data.chunks[Vector2i(-1, -1)].placements[0].placement_id == PLACEMENT_ID,
			"Level and placement IDs survive a renamed-label full revision read")
		var round_trip_level := Format.read_level(bytes, Callable(self, "_read_chunk"), _catalog(true, true))
		if not round_trip_level.ok:
			printerr("Round trip read failed: %s %s" % [round_trip_level.code, round_trip_level.detail])
		_check(round_trip_level.ok, "Four content-addressed chunks load with the compatible runtime catalog")
		if round_trip_level.ok:
			var round_trip_chunk: Dictionary = round_trip_level.data.chunks[Vector2i(-1, -1)]
			var found_id: String = round_trip_chunk.placements[0].placement_id
			var reencoded_chunk := Format.encode_chunk(round_trip_chunk)
			var encoded_chunk_again := Format.encode_chunk(round_trip_chunk)
			_check(not reencoded_chunk.is_empty() and reencoded_chunk == encoded_chunk_again,
				"Chunk encoding is deterministic")
			_check(found_id == PLACEMENT_ID and round_trip_chunk.placements[0].placement_id == found_id,
				"Placement identity survives decode and encode unchanged")
			var raw_again: Variant = Format.read_level(bytes, Callable(self, "_read_chunk"), _catalog(true, true))
			_check(raw_again.ok and raw_again.data.chunks[Vector2i(-1, -1)].placements[0].placement_id == found_id,
				"Placement UUID remains stable after a full content-addressed reread")
	_check(Format.encode_manifest(sample.manifest) == Format.encode_manifest(sample.manifest), "Manifest encoding is byte-for-byte repeatable")
	var legacy_chunk: Dictionary = sample.chunks["chunks_by_cell"][Vector2i(-1, -1)]
	var legacy_chunk_bytes := Format.encode_chunk(legacy_chunk, Format.LEGACY_SCHEMA_VERSION)
	_check(Format.sha256_hex(legacy_chunk_bytes) == LEGACY_SAMPLE_CHUNK_SHA256,
		"Version 1 chunk bytes and content digest remain exact")
	var wrong_root := {"manifest": sample.manifest, "unexpected": true}
	_check(Format.encode_manifest(wrong_root).is_empty(), "Encoder rejects a wrapper with unknown fields")
	var unsupported: Dictionary = sample.manifest.duplicate(true)
	unsupported.schema_version = 4
	unsupported.future_field = "v2 payload"
	var unsupported_result := Format.read_manifest(_json_bytes(unsupported))
	_check(not unsupported_result.ok and unsupported_result.code == &"unsupported_version",
		"Future schema versions are rejected before checking version-specific fields")
	var wrong_version_type: Dictionary = sample.manifest.duplicate(true)
	wrong_version_type.schema_version = "1"
	_check(not Format.read_manifest(_json_bytes(wrong_version_type)).ok, "A string schema version is rejected")
	var fractional_version: Dictionary = sample.manifest.duplicate(true)
	fractional_version.schema_version = 1.5
	_check(not Format.read_manifest(_json_bytes(fractional_version)).ok, "A fractional schema version is rejected")
	var unknown_field: Dictionary = sample.manifest.duplicate(true)
	unknown_field.untrusted_path = "res://levels/anything.tscn"
	_check(not Format.read_manifest(_json_bytes(unknown_field)).ok, "Unknown fields and embedded resource paths are rejected")
	var invalid_parent: Dictionary = sample.manifest.duplicate(true)
	invalid_parent.parent_revision_id = REVISION_ID
	_check(not Format.read_manifest(_json_bytes(invalid_parent)).ok, "A revision cannot be its own parent")
	var oversized := PackedByteArray()
	oversized.resize(Format.MAX_MANIFEST_BYTES + 1)
	_check(not Format.read_manifest(oversized).ok, "Manifest byte limit is enforced before parsing")
	_v2_material_codec(sample)


func _v2_material_codec(sample: Dictionary) -> void:
	var chunk: Dictionary = sample.chunks["chunks_by_cell"][Vector2i(-1, -1)].duplicate(true)
	var high_bit_words: Array[int] = []
	high_bit_words.resize(Format.CONTROL_SAMPLE_COUNT)
	high_bit_words.fill(0)
	high_bit_words[0] = 0xF8000001
	high_bit_words[1] = 0x07C00000
	chunk.control_samples_u32 = high_bit_words
	var encoded := Format.encode_chunk(chunk, Format.SCHEMA_VERSION_WITH_TERRAIN_CONTROLS)
	_check(not encoded.is_empty(), "Version 2 accepts exact packed unsigned control words")
	var digest := Format.sha256_hex(encoded)
	var path := "chunks/%s.json" % digest
	var manifest: Dictionary = sample.manifest.duplicate(true)
	manifest.schema_version = Format.SCHEMA_VERSION_WITH_TERRAIN_CONTROLS
	for entry: Dictionary in manifest.chunks:
		if entry.cell == [-1, -1]:
			entry.sha256 = digest
			entry.file = path
	var files: Dictionary = _chunk_files.duplicate()
	files[path] = encoded
	var old_files := _chunk_files
	_chunk_files = files
	var decoded := Format.read_level(Format.encode_manifest(manifest), Callable(self, "_read_chunk"), _catalog(true, true))
	var round_trip_controls: Array = []
	if decoded.ok:
		round_trip_controls = decoded.data.chunks[Vector2i(-1, -1)].control_samples_u32
	_check(decoded.ok and round_trip_controls.size() == Format.CONTROL_SAMPLE_COUNT
		and round_trip_controls[0] == 0xF8000001 and round_trip_controls[1] == 0x07C00000,
		"Manifest, digest, and read_level preserve high control bits exactly")
	_chunk_files = old_files
	var float_word: Dictionary = chunk.duplicate(true)
	var fractional_controls: Array = []
	fractional_controls.assign(chunk.control_samples_u32)
	fractional_controls[0] = 0xF8000001 + 0.5
	float_word.control_samples_u32 = fractional_controls
	_check(Format.encode_chunk(float_word, Format.SCHEMA_VERSION_WITH_TERRAIN_CONTROLS).is_empty(),
		"Control samples reject fractional values")
	var short_controls: Dictionary = chunk.duplicate(true)
	short_controls.control_samples_u32.remove_at(0)
	_check(Format.encode_chunk(short_controls, Format.SCHEMA_VERSION_WITH_TERRAIN_CONTROLS).is_empty(),
		"Control sample map requires all 4,096 values")
	for forbidden: int in [0x2, 0x4, 0x8]:
		var flagged: Dictionary = chunk.duplicate(true)
		flagged.control_samples_u32[0] = forbidden
		_check(Format.encode_chunk(flagged, Format.SCHEMA_VERSION_WITH_TERRAIN_CONTROLS).is_empty(),
			"Navigation, hole, and reserved control flags are rejected")
	_check(Format.encode_chunk(chunk, Format.LEGACY_SCHEMA_VERSION).is_empty(),
		"Version 1 rejects the version 2 material field")
	var version_two_manifest: Dictionary = sample.manifest.duplicate(true)
	version_two_manifest.schema_version = Format.SCHEMA_VERSION_WITH_TERRAIN_CONTROLS
	var manifest_bytes := Format.encode_manifest(version_two_manifest)
	var parsed_manifest := Format.read_manifest(manifest_bytes)
	_check(not manifest_bytes.is_empty() and parsed_manifest.ok
		and parsed_manifest.data.manifest.schema_version == Format.SCHEMA_VERSION_WITH_TERRAIN_CONTROLS,
		"Version 2 manifest retains the strict version 1 envelope")


func _validation_and_catalog(sample: Dictionary) -> void:
	var calls_before := _read_count
	var wrong_catalog_id := Format.read_level(_manifest_bytes(sample.manifest), Callable(self, "_read_chunk"),
		_catalog(false, true))
	if wrong_catalog_id.code != &"catalog_incompatible":
		printerr("Wrong catalog returned: %s %s" % [wrong_catalog_id.code, wrong_catalog_id.detail])
	_check(not wrong_catalog_id.ok and wrong_catalog_id.code == &"catalog_incompatible"
		and _read_count == calls_before, "Catalog incompatibility is detected before any chunk read")
	var missing_environment_catalog := _catalog(true, true)
	missing_environment_catalog.environments = {}
	var missing_environment := Format.read_level(_manifest_bytes(sample.manifest), Callable(self, "_read_chunk"), missing_environment_catalog)
	if missing_environment.code != &"missing_environment":
		printerr("Missing environment returned: %s %s" % [missing_environment.code, missing_environment.detail])
	_check(not missing_environment.ok and missing_environment.code == &"missing_environment"
		and _read_count == calls_before, "Missing environment is detected before any chunk read")
	var lower_minor := _catalog(true, false)
	lower_minor.minor = 1
	var minor_mismatch := Format.read_level(_manifest_bytes(sample.manifest), Callable(self, "_read_chunk"), lower_minor)
	_check(not minor_mismatch.ok and minor_mismatch.code == &"catalog_incompatible",
		"Runtime catalog minor version must satisfy the manifest minimum")
	var future_minor := _catalog(true, true)
	future_minor.minor = 3
	_check(Format.read_level(_manifest_bytes(sample.manifest), Callable(self, "_read_chunk"), future_minor).ok,
		"A newer runtime minor catalog remains compatible")
	var no_asset_catalog := _catalog(true, false)
	var missing_asset := Format.read_level(_manifest_bytes(sample.manifest), Callable(self, "_read_chunk"), no_asset_catalog)
	_check(not missing_asset.ok and missing_asset.code == &"missing_asset",
		"A chunk placement with an unregistered stable asset ID is rejected")

	var escaping: Dictionary = sample.manifest.duplicate(true)
	escaping.chunks[0].file = "../outside.json"
	var escape_calls := _read_count
	var escaping_result := Format.read_level(_manifest_bytes(escaping), Callable(self, "_read_chunk"), _catalog(true, true))
	_check(not escaping_result.ok and escaping_result.code == &"invalid_chunk_path"
		and _read_count == escape_calls, "Escaping chunk path is rejected without invoking the reader")
	var wrong_digest_path: Dictionary = sample.manifest.duplicate(true)
	wrong_digest_path.chunks[0].file = "chunks/" + "A".repeat(64) + ".json"
	_check(not Format.read_manifest(_manifest_bytes(wrong_digest_path)).ok, "Digest path must use canonical lowercase hex")
	var incomplete_dense_index: Dictionary = sample.manifest.duplicate(true)
	incomplete_dense_index.chunks.remove_at(0)
	_check(not Format.read_manifest(_manifest_bytes(incomplete_dense_index)).ok, "Dense rectangle cannot omit a cell")
	var duplicate_cell: Dictionary = sample.manifest.duplicate(true)
	duplicate_cell.chunks[1].cell = duplicate_cell.chunks[0].cell.duplicate()
	_check(not Format.read_manifest(_manifest_bytes(duplicate_cell)).ok, "Duplicate chunk cells are rejected")
	var wrong_integer_cell: Dictionary = sample.manifest.duplicate(true)
	wrong_integer_cell.chunks[0].cell[0] = -1.25
	_check(not Format.read_manifest(_manifest_bytes(wrong_integer_cell)).ok, "Fractional cell coordinates are rejected")
	var out_of_range_cell: Dictionary = sample.manifest.duplicate(true)
	out_of_range_cell.bounds_cells.min[0] = -1_000_001
	_check(not Format.read_manifest(_manifest_bytes(out_of_range_cell)).ok, "Cell coordinates outside the signed limit are rejected")

	var changed_asset_chunk: Dictionary = sample.chunks["chunks_by_cell"][Vector2i(-1, -1)].duplicate(true)
	changed_asset_chunk.placements[0].asset_id = "res://scripts.gd"
	var invalid_chunk_bytes := Format.encode_chunk(changed_asset_chunk)
	_check(invalid_chunk_bytes.is_empty(), "Chunk encoder allows only valid data-only placement records")
	var overrides_chunk: Dictionary = sample.chunks["chunks_by_cell"][Vector2i(-1, -1)].duplicate(true)
	overrides_chunk.placements[0].overrides.inject = "res://features/arbitrary.gd"
	_check(Format.encode_chunk(overrides_chunk).is_empty(), "Nonnumeric placement overrides are rejected")
	var out_of_range_override: Dictionary = sample.chunks["chunks_by_cell"][Vector2i(-1, -1)].duplicate(true)
	out_of_range_override.placements[0].overrides.saturation = 1.5
	var override_bytes := Format.encode_chunk(out_of_range_override)
	var override_hash := Format.sha256_hex(override_bytes)
	var override_path := "chunks/%s.json" % override_hash
	var override_manifest: Dictionary = sample.manifest.duplicate(true)
	for entry: Dictionary in override_manifest.chunks:
		if entry.cell == [-1, -1]:
			entry.sha256 = override_hash
			entry.file = override_path
	var override_files: Dictionary = _chunk_files.duplicate()
	override_files[override_path] = override_bytes
	var prior_files := _chunk_files
	_chunk_files = override_files
	var override_result := Format.read_level(_manifest_bytes(override_manifest), Callable(self, "_read_chunk"), _catalog(true, true))
	_check(not override_result.ok and override_result.code == &"invalid_chunk", "Catalog numeric override ranges are enforced on read")
	_chunk_files = prior_files
	var unknown_placement_field: Dictionary = sample.chunks["chunks_by_cell"][Vector2i(-1, -1)].duplicate(true)
	unknown_placement_field.placements[0].script_path = "res://features/nope.gd"
	_check(Format.encode_chunk(unknown_placement_field).is_empty(), "Unknown placement fields are rejected")
	var bad_quaternion: Dictionary = sample.chunks["chunks_by_cell"][Vector2i(-1, -1)].duplicate(true)
	bad_quaternion.placements[0].rotation_xyzw = [0.0, 0.0, 0.0, 2.0]
	_check(Format.encode_chunk(bad_quaternion).is_empty(), "Non-unit placement quaternions are rejected")
	for local_x: float in [-0.000001, 64.0]:
		var bad_transform: Dictionary = sample.chunks["chunks_by_cell"][Vector2i(-1, -1)].duplicate(true)
		bad_transform.placements[0].position_m[0] = local_x
		_check(Format.encode_chunk(bad_transform).is_empty(), "Raw out-of-cell local X %s is rejected" % str(local_x))
	var rounded_local: Dictionary = sample.chunks["chunks_by_cell"][Vector2i(-1, -1)].duplicate(true)
	rounded_local.placements[0].position_m[0] = 63.9999999
	_check(Format.encode_chunk(rounded_local).is_empty(), "Local X that rounds to 64 in Vector3 precision is rejected")


func _integrity_and_stability(sample: Dictionary) -> void:
	var valid_bytes := _manifest_bytes(sample.manifest)
	var broken_files := _chunk_files.duplicate()
	var first_path: String = sample.manifest.chunks[0].file
	broken_files[first_path] = "tampered".to_utf8_buffer()
	var original_files := _chunk_files
	_chunk_files = broken_files
	var mismatch := Format.read_level(valid_bytes, Callable(self, "_read_chunk"), _catalog(true, true))
	if mismatch.code != &"chunk_hash_mismatch":
		printerr("Tampered chunk returned: %s %s" % [mismatch.code, mismatch.detail])
	_check(not mismatch.ok and mismatch.code == &"chunk_hash_mismatch", "Raw chunk bytes are checked against SHA-256")
	_chunk_files = {}
	var missing := Format.read_level(valid_bytes, Callable(self, "_read_chunk"), _catalog(true, true))
	_check(not missing.ok and missing.code == &"chunk_unavailable", "Missing chunk bytes fail closed")
	_chunk_files = original_files

	var duplicated: Dictionary = sample.chunks["chunks_by_cell"][Vector2i(-1, -1)].duplicate(true)
	duplicated.placements.append(duplicated.placements[0].duplicate(true))
	var duplicate_bytes := Format.encode_chunk(duplicated)
	_check(duplicate_bytes.is_empty(), "Duplicate placement IDs within one chunk are rejected")
	var cross_chunk: Dictionary = sample.chunks["chunks_by_cell"][Vector2i(-1, -1)].duplicate(true)
	var copied_placement: Dictionary = cross_chunk.placements[0].duplicate(true)
	var other_cell_chunk: Dictionary = sample.chunks["chunks_by_cell"][Vector2i(-1, 0)].duplicate(true)
	other_cell_chunk.placements = [copied_placement]
	var other_bytes := Format.encode_chunk(other_cell_chunk)
	var other_hash := Format.sha256_hex(other_bytes)
	var other_path := "chunks/%s.json" % other_hash
	var cross_manifest: Dictionary = sample.manifest.duplicate(true)
	for entry: Dictionary in cross_manifest.chunks:
		if entry.cell == [-1, 0]:
			entry.sha256 = other_hash
			entry.file = other_path
	var cross_files: Dictionary = _chunk_files.duplicate()
	cross_files[other_path] = other_bytes
	var saved_files := _chunk_files
	_chunk_files = cross_files
	var duplicate_revision := Format.read_level(_manifest_bytes(cross_manifest), Callable(self, "_read_chunk"), _catalog(true, true))
	_check(not duplicate_revision.ok and duplicate_revision.code == &"duplicate_placement_id",
		"Placement UUIDs are unique across the complete revision")
	_chunk_files = saved_files
	var bad_height: Dictionary = sample.chunks["chunks_by_cell"][Vector2i(-1, -1)].duplicate(true)
	bad_height.height_samples_m.remove_at(0)
	_check(Format.encode_chunk(bad_height).is_empty(), "Height field requires all 4,096 samples")
	var nan_height: Dictionary = sample.chunks["chunks_by_cell"][Vector2i(-1, -1)].duplicate(true)
	nan_height.height_samples_m[0] = INF
	_check(Format.encode_chunk(nan_height).is_empty(), "Nonfinite height values are rejected")
	var bad_asset_catalog := _catalog(true, true)
	bad_asset_catalog.assets["scenery.fungus_block"].overrides.saturation.max = NAN
	_check(not Format.read_level(valid_bytes, Callable(self, "_read_chunk"), bad_asset_catalog).ok,
		"Nonfinite catalog ranges are rejected")


func _v2_feature_data_codec(sample: Dictionary) -> void:
	var route_id := "40000000-0000-4000-8000-000000000001"
	var post_a_id := "40000000-0000-4000-8000-000000000002"
	var post_b_id := "40000000-0000-4000-8000-000000000003"
	var chunks := _feature_chunks(sample)
	chunks[Vector2i(0, 0)].placements.append({
		"placement_id": route_id,
		"asset_id": "station.balance_rope",
		"position_m": [8.0, 0.0, 8.0],
		"rotation_xyzw": [0.0, 0.0, 0.0, 1.0],
		"scale": 1.0,
		"overrides": {},
		"feature_data": {
			"kind": "station.balance_rope_route",
			"ordered_refs": [
				{"level_id": LEVEL_ID, "placement_id": post_a_id, "expected_asset_id": "station.balance_rope_post"},
				{"level_id": LEVEL_ID, "placement_id": post_b_id, "expected_asset_id": "station.balance_rope_post"},
			],
		},
	})
	chunks[Vector2i(-1, 0)].placements.append(_simple_placement(post_a_id,
		"station.balance_rope_post", [12.0, 0.0, 12.0]))
	chunks[Vector2i(0, -1)].placements.append(_simple_placement(post_b_id,
		"station.balance_rope_post", [12.0, 0.0, 12.0]))
	var revision := _feature_revision(sample, chunks)
	var saved_files := _chunk_files
	_chunk_files = revision.files
	var loaded := Format.read_level(Format.encode_manifest(revision.manifest),
		Callable(self, "_read_chunk"), _catalog(true, true))
	_check(loaded.ok, "Version 2 reads ordered typed route refs across streamed cells")
	if loaded.ok:
		var normalized_route: Dictionary = loaded.data.chunks[Vector2i(0, 0)].placements[0]
		_check(normalized_route.feature_data.kind == "station.balance_rope_route"
			and normalized_route.feature_data.ordered_refs[0].placement_id == post_a_id
			and normalized_route.feature_data.ordered_refs[1].placement_id == post_b_id,
			"Route refs preserve stable IDs and authored order")
	_check(Format.required_schema_version_for_chunk(chunks[Vector2i(0, 0)]) == Format.SCHEMA_VERSION_WITH_PLACEMENT_FEATURE_DATA,
		"A typed feature record promotes its containing chunk to schema v2")
	_check(Format.required_catalog_minor_for_chunk(chunks[Vector2i(0, 0)], _catalog(true, true)) == ROUTE_CATALOG_MINOR,
		"A typed feature record requires its catalog-declared policy minor")
	var route_manifest_without_requirement: Dictionary = revision.manifest.duplicate(true)
	route_manifest_without_requirement.catalog.min_minor = 0
	var no_minor_requirement := Format.read_level(Format.encode_manifest(route_manifest_without_requirement),
		Callable(self, "_read_chunk"), _catalog(true, true))
	_check(not no_minor_requirement.ok and no_minor_requirement.code == &"catalog_incompatible",
		"A world must declare the catalog minor required by its asset feature policy")
	var old_catalog := _catalog(true, true)
	old_catalog.minor = 0
	var policy_catalog := Format.read_level(Format.encode_manifest(revision.manifest),
		Callable(self, "_read_chunk"), old_catalog)
	_check(not policy_catalog.ok and policy_catalog.code == &"invalid_catalog",
		"A catalog cannot advertise feature policy below its required minor version")
	_check(Format.encode_chunk(chunks[Vector2i(0, 0)], Format.LEGACY_SCHEMA_VERSION).is_empty(),
		"Version 1 rejects typed route data while preserving old placement records")
	_chunk_files = saved_files

	var route_without_data_chunks := _feature_chunks(sample)
	route_without_data_chunks[Vector2i(0, 0)].placements.append(
		chunks[Vector2i(0, 0)].placements[-1].duplicate(true))
	route_without_data_chunks[Vector2i(0, 0)].placements[-1].erase("feature_data")
	var route_without_data := _feature_revision(sample, route_without_data_chunks)
	saved_files = _chunk_files
	_chunk_files = route_without_data.files
	var missing_feature_data := Format.read_level(Format.encode_manifest(route_without_data.manifest),
		Callable(self, "_read_chunk"), _catalog(true, true))
	_check(not missing_feature_data.ok and missing_feature_data.code == &"invalid_chunk",
		"An asset that declares a feature policy cannot omit its feature data")
	_chunk_files = saved_files

	var collision_chunks := _feature_chunks(sample)
	var bridge := _simple_placement("40000000-0000-4000-8000-000000000010",
		"scenery.autumn_leaf_bridge", [20.0, 0.0, 20.0])
	bridge.overrides = {"collision_mode": 2}
	collision_chunks[Vector2i(0, 0)].placements.append(bridge)
	var collision_revision := _feature_revision(sample, collision_chunks)
	saved_files = _chunk_files
	_chunk_files = collision_revision.files
	var collision_result := Format.read_level(Format.encode_manifest(collision_revision.manifest),
		Callable(self, "_read_chunk"), _catalog(true, true))
	_check(collision_result.ok, "A registered static bridge accepts a whitelisted generated-collision mode")
	_chunk_files = saved_files

	var fractional_mode_chunks := _feature_chunks(sample)
	var fractional_bridge := _simple_placement("40000000-0000-4000-8000-000000000011",
		"scenery.autumn_leaf_bridge", [21.0, 0.0, 20.0])
	fractional_bridge.overrides = {"collision_mode": 1.5}
	fractional_mode_chunks[Vector2i(0, 0)].placements.append(fractional_bridge)
	var fractional_revision := _feature_revision(sample, fractional_mode_chunks)
	saved_files = _chunk_files
	_chunk_files = fractional_revision.files
	var fractional_result := Format.read_level(Format.encode_manifest(fractional_revision.manifest),
		Callable(self, "_read_chunk"), _catalog(true, true))
	_check(not fractional_result.ok and fractional_result.code == &"invalid_chunk",
		"A collision enum rejects fractional values outside its numeric whitelist")
	_chunk_files = saved_files

	var wrong_asset_collision := _feature_chunks(sample)
	var fungus := _simple_placement("40000000-0000-4000-8000-000000000012",
		"scenery.fungus_block", [22.0, 0.0, 20.0])
	fungus.overrides = {"collision_mode": 2}
	wrong_asset_collision[Vector2i(0, 0)].placements.append(fungus)
	_check(Format.encode_chunk(wrong_asset_collision[Vector2i(0, 0)]).is_empty() == false,
		"Local encoding leaves runtime catalog policy to read_level")
	var wrong_asset_revision := _feature_revision(sample, wrong_asset_collision)
	saved_files = _chunk_files
	_chunk_files = wrong_asset_revision.files
	var wrong_asset_mode := Format.read_level(Format.encode_manifest(wrong_asset_revision.manifest),
		Callable(self, "_read_chunk"), _catalog(true, true))
	_check(not wrong_asset_mode.ok and wrong_asset_mode.code == &"invalid_chunk",
		"Collision mode is not available on assets without an explicit catalog whitelist")
	_chunk_files = saved_files

	var foreign_level_chunks := _feature_chunks(sample)
	foreign_level_chunks[Vector2i(0, 0)].placements.append(chunks[Vector2i(0, 0)].placements[-1].duplicate(true))
	foreign_level_chunks[Vector2i(0, 0)].placements[-1].feature_data.ordered_refs[0].level_id = REVISION_ID
	var foreign_level := _feature_revision(sample, foreign_level_chunks)
	saved_files = _chunk_files
	_chunk_files = foreign_level.files
	var foreign_result := Format.read_level(Format.encode_manifest(foreign_level.manifest),
		Callable(self, "_read_chunk"), _catalog(true, true))
	_check(not foreign_result.ok and foreign_result.code == &"invalid_feature_reference",
		"Route references cannot escape to another level")
	_chunk_files = saved_files

	var missing_post_chunks := _feature_chunks(sample)
	missing_post_chunks[Vector2i(0, 0)].placements.append(chunks[Vector2i(0, 0)].placements[-1].duplicate(true))
	missing_post_chunks[Vector2i(0, -1)].placements.clear()
	var missing_post := _feature_revision(sample, missing_post_chunks)
	saved_files = _chunk_files
	_chunk_files = missing_post.files
	var missing_result := Format.read_level(Format.encode_manifest(missing_post.manifest),
		Callable(self, "_read_chunk"), _catalog(true, true))
	_check(not missing_result.ok and missing_result.code == &"missing_feature_reference",
		"A missing route endpoint is detected after all chunk payloads load")
	_chunk_files = saved_files

	var wrong_asset_chunks := _feature_chunks(sample)
	wrong_asset_chunks[Vector2i(0, 0)].placements.append(chunks[Vector2i(0, 0)].placements[-1].duplicate(true))
	wrong_asset_chunks[Vector2i(-1, 0)].placements.append(_simple_placement(post_a_id,
		"station.balance_rope_post", [12.0, 0.0, 12.0]))
	wrong_asset_chunks[Vector2i(0, -1)].placements.append(_simple_placement(post_b_id,
		"station.balance_beam", [12.0, 0.0, 12.0]))
	var wrong_asset := _feature_revision(sample, wrong_asset_chunks)
	saved_files = _chunk_files
	_chunk_files = wrong_asset.files
	var wrong_asset_result := Format.read_level(Format.encode_manifest(wrong_asset.manifest),
		Callable(self, "_read_chunk"), _catalog(true, true))
	_check(not wrong_asset_result.ok and wrong_asset_result.code == &"feature_asset_mismatch",
		"A route detects when a stable post ID resolves to a different asset")
	_chunk_files = saved_files

	var duplicate_route_chunk: Dictionary = chunks[Vector2i(0, 0)].duplicate(true)
	duplicate_route_chunk.placements[0].feature_data.ordered_refs.append(
		duplicate_route_chunk.placements[0].feature_data.ordered_refs[0].duplicate(true))
	_check(Format.encode_chunk(duplicate_route_chunk).is_empty(),
		"Feature records reject duplicate stable references")
	var untyped_route_chunk: Dictionary = chunks[Vector2i(0, 0)].duplicate(true)
	untyped_route_chunk.placements[0].feature_data = {
		"kind": ROUTE_KIND,
		"post_ids": "%s,%s" % [post_a_id, post_b_id],
	}
	_check(Format.encode_chunk(untyped_route_chunk).is_empty(),
		"Feature records cannot pack stable IDs into an untyped string")

	var new_beam_radius_chunks := _feature_chunks(sample)
	var tuned_beam := _simple_placement("40000000-0000-4000-8000-000000000013",
		"station.balance_beam", [24.0, 0.0, 20.0])
	tuned_beam.overrides = {"beam_radius": 0.12}
	new_beam_radius_chunks[Vector2i(0, 0)].placements.append(tuned_beam)
	_check(Format.required_catalog_minor_for_chunk(
		new_beam_radius_chunks[Vector2i(0, 0)], _catalog(true, true)) == ROUTE_CATALOG_MINOR,
		"A used override policy promotes the required catalog minor")
	var new_beam_radius_revision := _feature_revision(sample, new_beam_radius_chunks)
	new_beam_radius_revision.manifest.catalog.min_minor = 0
	saved_files = _chunk_files
	_chunk_files = new_beam_radius_revision.files
	var missing_beam_minor := Format.read_level(
		Format.encode_manifest(new_beam_radius_revision.manifest),
		Callable(self, "_read_chunk"), _catalog(true, true))
	_check(not missing_beam_minor.ok and missing_beam_minor.code == &"catalog_incompatible",
		"The codec requires the declared minor when a newer override is present")
	_chunk_files = saved_files


func _feature_chunks(sample: Dictionary) -> Dictionary:
	var chunks: Dictionary = {}
	for cell: Vector2i in sample.chunks.chunks_by_cell.keys():
		chunks[cell] = sample.chunks.chunks_by_cell[cell].duplicate(true)
	return chunks


func _generic_ordered_refs_portability(sample: Dictionary) -> void:
	var generic_kind := "example.ordered_link"
	var owner_id := "60000000-0000-4000-8000-000000000001"
	var target_a_id := "60000000-0000-4000-8000-000000000002"
	var target_b_id := "60000000-0000-4000-8000-000000000003"
	var generic_chunk := {
		"cell": [0, 0],
		"height_samples_m": _flat_heights(0.0),
		"placements": [
			{
				"placement_id": owner_id,
				"asset_id": "example.link_group",
				"position_m": [2.0, 0.0, 2.0],
				"rotation_xyzw": [0.0, 0.0, 0.0, 1.0],
				"scale": 1.0,
				"overrides": {},
				"feature_data": {
					"kind": generic_kind,
					"ordered_refs": [
						{"level_id": LEVEL_ID, "placement_id": target_a_id, "expected_asset_id": "example.anchor"},
						{"level_id": LEVEL_ID, "placement_id": target_b_id, "expected_asset_id": "example.anchor"},
					],
				},
			},
			_simple_placement(target_a_id, "example.anchor", [4.0, 0.0, 4.0]),
			_simple_placement(target_b_id, "example.anchor", [8.0, 0.0, 8.0]),
		],
	}
	var generic_catalog := {
		"id": "example.world_assets",
		"major": 1,
		"minor": 3,
		"environments": {"example.field": true},
		"assets": {
			"example.link_group": {
				"scale_min": 1.0,
				"scale_max": 1.0,
				"overrides": {},
				"feature_data": {
					generic_kind: {
						"type": "ordered_refs",
						"min_count": 1,
						"max_count": 4,
						"target_asset_ids": ["example.anchor"],
						"min_catalog_minor": 3,
					},
				},
			},
			"example.anchor": {
				"scale_min": 1.0,
				"scale_max": 1.0,
				"overrides": {},
			},
		},
	}
	var generic_bytes := Format.encode_chunk(generic_chunk)
	var digest := Format.sha256_hex(generic_bytes)
	var chunk_path := "chunks/%s.json" % digest
	var manifest: Dictionary = sample.manifest.duplicate(true)
	manifest.schema_version = Format.SCHEMA_VERSION_WITH_PLACEMENT_FEATURE_DATA
	manifest.catalog = {"id": generic_catalog.id, "major": 1, "min_minor": 3}
	manifest.environment = {"preset_id": "example.field"}
	manifest.bounds_cells = {"min": [0, 0], "max": [0, 0]}
	manifest.chunks = [{"cell": [0, 0], "file": chunk_path, "sha256": digest}]
	var old_files := _chunk_files
	_chunk_files = {chunk_path: generic_bytes}
	var generic_result := Format.read_level(Format.encode_manifest(manifest),
		Callable(self, "_read_chunk"), generic_catalog)
	_check(generic_result.ok,
		"A non-Chibi catalog can validate a bounded ordered_refs policy: %s" % generic_result.detail)
	_check(Format.required_catalog_minor_for_chunk(generic_chunk, generic_catalog) == 3,
		"The store helper derives the minor requirement from injected catalog policy")
	_chunk_files = old_files


func _v3_water_volume_codec(sample: Dictionary) -> void:
	var chunk: Dictionary = sample.chunks.chunks_by_cell[Vector2i(-1, -1)].duplicate(true)
	var water: Array[float] = []
	water.resize(Format.HEIGHT_SAMPLE_COUNT)
	water.fill(0.0)
	water[0] = 0.125
	water[1] = 1234.567
	water[4095] = Format.MAX_WATER_VOLUME_PER_SAMPLE_M3
	chunk["water_volume_samples_m3"] = water
	var encoded := Format.encode_chunk(chunk)
	_check(not encoded.is_empty()
		and Format.required_schema_version_for_chunk(chunk) == Format.SCHEMA_VERSION_WITH_WATER_VOLUME,
		"Water samples require the named schema version 3 threshold")
	if encoded.is_empty():
		return
	var digest := Format.sha256_hex(encoded)
	var path := "chunks/%s.json" % digest
	var manifest: Dictionary = sample.manifest.duplicate(true)
	manifest.schema_version = Format.SCHEMA_VERSION_WITH_WATER_VOLUME
	for entry: Dictionary in manifest.chunks:
		if entry.cell == [-1, -1]:
			entry.file = path
			entry.sha256 = digest
	var saved_files: Dictionary = _chunk_files.duplicate()
	_chunk_files[path] = encoded
	var loaded := Format.read_level(Format.encode_manifest(manifest),
		Callable(self, "_read_chunk"), _catalog(true, true))
	var decoded_chunk: Dictionary = {}
	if loaded.ok:
		decoded_chunk = loaded.data.chunks[Vector2i(-1, -1)]
	var decoded_water: Array = decoded_chunk.get("water_volume_samples_m3", [])
	_check(loaded.ok and decoded_water.size() == Format.HEIGHT_SAMPLE_COUNT
		and is_equal_approx(float(decoded_water[0]), 0.125)
		and is_equal_approx(float(decoded_water[1]), 1234.567)
		and float(decoded_water[4095]) == Format.MAX_WATER_VOLUME_PER_SAMPLE_M3,
		"Manifest, digest, and read_level preserve bounded water volumes")
	_check(loaded.ok and Format.encode_chunk(decoded_chunk) == encoded,
		"Version 3 water chunk encoding remains canonical after a full revision read")
	var old_manifest: Dictionary = manifest.duplicate(true)
	old_manifest.schema_version = Format.SCHEMA_VERSION_WITH_PLACEMENT_FEATURE_DATA
	var old_reader := Format.read_level(Format.encode_manifest(old_manifest),
		Callable(self, "_read_chunk"), _catalog(true, true))
	_check(not old_reader.ok and old_reader.code == &"unsupported_version",
		"Version 2 readers fail closed when a chunk contains version 3 water")
	_chunk_files = saved_files

	var short_water: Dictionary = chunk.duplicate(true)
	short_water.water_volume_samples_m3.remove_at(0)
	_check(Format.encode_chunk(short_water).is_empty(),
		"Water volume maps require all 4,096 samples")
	for invalid_value: float in [-0.01, NAN, INF,
		Format.MAX_WATER_VOLUME_PER_SAMPLE_M3 + 0.01]:
		var invalid: Dictionary = chunk.duplicate(true)
		invalid.water_volume_samples_m3[0] = invalid_value
		_check(Format.encode_chunk(invalid).is_empty(),
			"Water volumes reject negative, non-finite, and over-limit samples")
	var legacy_chunk: Dictionary = sample.chunks.chunks_by_cell[Vector2i(-1, -1)]
	_check(Format.required_schema_version_for_chunk(legacy_chunk) == Format.LEGACY_SCHEMA_VERSION,
		"Chunks without optional controls, fixture refs, or water remain schema v1")


func _feature_revision(sample: Dictionary, chunks: Dictionary) -> Dictionary:
	var manifest: Dictionary = sample.manifest.duplicate(true)
	manifest.schema_version = Format.SCHEMA_VERSION_WITH_PLACEMENT_FEATURE_DATA
	manifest.catalog.min_minor = ROUTE_CATALOG_MINOR
	var files: Dictionary = {}
	for cell: Vector2i in chunks.keys():
		var bytes := Format.encode_chunk(chunks[cell])
		if bytes.is_empty():
			return {"manifest": {}, "files": {}}
		var digest := Format.sha256_hex(bytes)
		var path := "chunks/%s.json" % digest
		files[path] = bytes
		for entry: Dictionary in manifest.chunks:
			if entry.cell == [cell.x, cell.y]:
				entry.file = path
				entry.sha256 = digest
	return {"manifest": manifest, "files": files}


func _simple_placement(placement_id: String, asset_id: String, position: Array) -> Dictionary:
	return {
		"placement_id": placement_id,
		"asset_id": asset_id,
		"position_m": position,
		"rotation_xyzw": [0.0, 0.0, 0.0, 1.0],
		"scale": 1.0,
		"overrides": {},
	}


func _sample_revision() -> Dictionary:
	var cells: Array[Vector2i] = [Vector2i(0, 0), Vector2i(-1, 0), Vector2i(0, -1), Vector2i(-1, -1)]
	var chunks_by_cell: Dictionary = {}
	var manifest_chunks: Array[Dictionary] = []
	_chunk_files.clear()
	for cell in cells:
		var chunk := {
			"cell": [cell.x, cell.y],
			"height_samples_m": _flat_heights(0.0),
			"placements": [],
		}
		if cell == Vector2i(-1, -1):
			chunk.placements = [{
				"placement_id": PLACEMENT_ID,
				"asset_id": "scenery.fungus_block",
				"position_m": [12.0, 3.5, 6.0],
				"rotation_xyzw": [0.0, 0.0, 0.0, 1.0],
				"scale": 1.0,
				"overrides": {"saturation": 0.6},
			}]
		var chunk_bytes: PackedByteArray = Format.encode_chunk(chunk)
		var digest := Format.sha256_hex(chunk_bytes)
		var path := "chunks/%s.json" % digest
		_chunk_files[path] = chunk_bytes
		manifest_chunks.append({"cell": [cell.x, cell.y], "file": path, "sha256": digest})
		chunks_by_cell[cell] = chunk
	var manifest := {
		"format": "sh_world",
		"schema_version": 1,
		"level_id": LEVEL_ID,
		"revision_id": REVISION_ID,
		"parent_revision_id": null,
		"display_name": "Portable Rose Garden",
		"catalog": {"id": "strawberryhollow.worldassets", "major": 1, "min_minor": 2},
		"bounds_cells": {"min": [-1, -1], "max": [0, 0]},
		"spawn": {"position_m": [0.0, 1.0, 0.0], "yaw_deg": 0.0},
		"environment": {"preset_id": "woodland.spring"},
		"chunks": manifest_chunks,
	}
	return {"manifest": manifest, "chunks": {"chunks_by_cell": chunks_by_cell}}


func _catalog(with_correct_id: bool, with_asset: bool) -> Dictionary:
	var assets := {}
	if with_asset:
		assets["scenery.fungus_block"] = {
			"scale_min": 0.5,
			"scale_max": 2.0,
			"overrides": {"saturation": {"type": "number", "min": 0.0, "max": 1.0}},
		}
		assets["station.balance_beam"] = {
			"scale_min": 0.5,
			"scale_max": 2.0,
			"overrides": {
				"saturation": {"type": "number", "min": 0.0, "max": 1.0},
				"beam_radius": {"type": "number", "min": 0.05, "max": 1.0, "min_catalog_minor": 2},
			},
		}
		assets[RENAMED_ASSET_ID] = {
			"scale_min": 0.5,
			"scale_max": 2.0,
			"overrides": {"saturation": {"type": "number", "min": 0.0, "max": 1.0}},
		}
		assets["scenery.autumn_leaf_bridge"] = {
			"scale_min": 0.5,
			"scale_max": 2.0,
			"min_catalog_minor": 2,
			"overrides": {"collision_mode": {
				"type": "number", "min": 0.0, "max": 2.0, "values": [0, 1, 2], "min_catalog_minor": 2,
			}},
		}
		assets["station.balance_rope"] = {
			"scale_min": 1.0,
			"scale_max": 1.0,
			"min_catalog_minor": 2,
			"overrides": {},
			"feature_data": {
				ROUTE_KIND: {
					"type": "ordered_refs",
					"min_count": 2,
					"max_count": 32,
					"target_asset_ids": ["station.balance_rope_post"],
					"min_catalog_minor": ROUTE_CATALOG_MINOR,
				},
			},
		}
		assets["station.balance_rope_post"] = {
			"scale_min": 0.5,
			"scale_max": 2.0,
			"min_catalog_minor": 2,
			"overrides": {},
		}
	return {
		"id": "strawberryhollow.worldassets" if with_correct_id else "othergame.worldassets",
		"major": 1,
		"minor": 2,
		"environments": {"woodland.spring": true},
		"assets": assets,
	}


func _flat_heights(value: float) -> Array:
	var heights: Array = []
	heights.resize(Format.HEIGHT_SAMPLE_COUNT)
	heights.fill(value)
	return heights


func _manifest_bytes(manifest: Dictionary) -> PackedByteArray:
	return _json_bytes(manifest)


func _json_bytes(value: Variant) -> PackedByteArray:
	return JSON.stringify(value, "", false, true).to_utf8_buffer()


func _read_chunk(relative_path: String) -> PackedByteArray:
	_read_count += 1
	var value: Variant = _chunk_files.get(relative_path, PackedByteArray())
	return value as PackedByteArray
