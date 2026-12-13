extends "res://tests/sandboxed_test.gd"
## Exercises the portable schema, content safety, stable encoding, catalog
## checks, chunk integrity, transforms, and signed 64 m grid math.
##
## godot --headless --path . --script res://tests/sh_world_format/test_world_format.gd

const Format = preload("res://addons/sh_world_format/world_format.gd")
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
	unsupported.schema_version = 3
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
	var encoded := Format.encode_chunk(chunk, Format.SCHEMA_VERSION)
	_check(not encoded.is_empty(), "Version 2 accepts exact packed unsigned control words")
	var digest := Format.sha256_hex(encoded)
	var path := "chunks/%s.json" % digest
	var manifest: Dictionary = sample.manifest.duplicate(true)
	manifest.schema_version = Format.SCHEMA_VERSION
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
	_check(Format.encode_chunk(float_word, Format.SCHEMA_VERSION).is_empty(),
		"Control samples reject fractional values")
	var short_controls: Dictionary = chunk.duplicate(true)
	short_controls.control_samples_u32.remove_at(0)
	_check(Format.encode_chunk(short_controls, Format.SCHEMA_VERSION).is_empty(),
		"Control sample map requires all 4,096 values")
	for forbidden: int in [0x2, 0x4, 0x8]:
		var flagged: Dictionary = chunk.duplicate(true)
		flagged.control_samples_u32[0] = forbidden
		_check(Format.encode_chunk(flagged, Format.SCHEMA_VERSION).is_empty(),
			"Navigation, hole, and reserved control flags are rejected")
	_check(Format.encode_chunk(chunk, Format.LEGACY_SCHEMA_VERSION).is_empty(),
		"Version 1 rejects the version 2 material field")
	var version_two_manifest: Dictionary = sample.manifest.duplicate(true)
	version_two_manifest.schema_version = Format.SCHEMA_VERSION
	var manifest_bytes := Format.encode_manifest(version_two_manifest)
	var parsed_manifest := Format.read_manifest(manifest_bytes)
	_check(not manifest_bytes.is_empty() and parsed_manifest.ok
		and parsed_manifest.data.manifest.schema_version == Format.SCHEMA_VERSION,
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
	var lower_minor := _catalog(true, true)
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
			"overrides": {"saturation": {"type": "number", "min": 0.0, "max": 1.0}},
		}
		assets[RENAMED_ASSET_ID] = {
			"scale_min": 0.5,
			"scale_max": 2.0,
			"overrides": {"saturation": {"type": "number", "min": 0.0, "max": 1.0}},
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
