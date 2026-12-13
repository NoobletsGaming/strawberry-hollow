class_name SHWorldFormat
extends RefCounted
## Read-only codec and validator for portable, data-only world revisions.
## This addon never resolves a resource path or creates a scene.

const FORMAT_NAME := "sh_world"
const LEGACY_SCHEMA_VERSION := 1
const SCHEMA_VERSION_WITH_TERRAIN_CONTROLS := 2
const SCHEMA_VERSION_WITH_PLACEMENT_FEATURE_DATA := 2
const SCHEMA_VERSION_WITH_WATER_VOLUME := 3
const SCHEMA_VERSION := SCHEMA_VERSION_WITH_WATER_VOLUME
const CELL_SIZE_M := 64.0
const MAX_LOCAL_COORDINATE_M := 63.999996185302734
const HEIGHT_SAMPLE_COUNT := 4096
const CONTROL_SAMPLE_COUNT := HEIGHT_SAMPLE_COUNT
const MAX_CONTROL_WORD := 0xFFFFFFFF
const MAX_WATER_VOLUME_PER_SAMPLE_M3 := 10000.0
const CONTROL_FORBIDDEN_LOW_BITS_MASK := 0x00003FFE
const MAX_FEATURE_POLICIES_PER_ASSET := 8
const MAX_FEATURE_REFERENCES := 128
const MAX_FEATURE_TARGET_ASSETS := 16

## Bounds that keep a revision and each eager decode finite on constrained devices.
const MAX_MANIFEST_BYTES := 1_048_576
const MAX_CHUNK_BYTES := 4_194_304
const MAX_TOTAL_INPUT_BYTES := 134_217_728
const MAX_CHUNKS := 4096
const MAX_PLACEMENTS_PER_CHUNK := 10_000
const MAX_TOTAL_PLACEMENTS := 100_000
const MAX_ID_LENGTH := 128
const MAX_DISPLAY_NAME_LENGTH := 96
const MAX_CELL_COORDINATE := 1_000_000
const MAX_POSITION_METERS := 1_000_000.0
const MAX_HEIGHT_METERS := 100_000.0
const MAX_CATALOG_NUMBER := 1_000_000_000.0
const MAX_SCALE := 1000.0
const QUATERNION_LENGTH_TOLERANCE := 0.0001


class Result:
	extends RefCounted

	var ok: bool = false
	var code: StringName = &"invalid"
	var detail: String = ""
	var data: Dictionary = {}

	static func success(value: Dictionary) -> Result:
		var result := Result.new()
		result.ok = true
		result.code = &"ok"
		result.data = value
		return result

	static func failure(error_code: StringName, message: String) -> Result:
		var result := Result.new()
		result.ok = false
		result.code = error_code
		result.detail = message
		return result


## Parses and validates the manifest without accessing any referenced chunk.
## Success data is {"manifest": <normalized manifest Dictionary>}.
static func read_manifest(manifest_bytes: PackedByteArray) -> Result:
	var parsed := _parse_json_bytes(manifest_bytes, MAX_MANIFEST_BYTES, &"manifest")
	if not parsed.ok:
		return parsed
	if not parsed.data.value is Dictionary:
		return Result.failure(&"invalid_manifest", "Manifest root must be a JSON object.")
	return _normalize_manifest(parsed.data.value)


## Validates the manifest and supplied runtime catalog before calling read_chunk.
## read_chunk receives a canonical `chunks/<sha256>.json` path and returns bytes.
## Success data is {"manifest": Dictionary, "chunks": Dictionary[Vector2i, Dictionary]}.
static func read_level(manifest_bytes: PackedByteArray, read_chunk: Callable, catalog: Dictionary) -> Result:
	var manifest_result := read_manifest(manifest_bytes)
	if not manifest_result.ok:
		return manifest_result
	if not read_chunk.is_valid():
		return Result.failure(&"invalid_reader", "A valid chunk reader Callable is required.")
	var manifest: Dictionary = manifest_result.data.manifest
	var catalog_result := _normalize_catalog(catalog)
	if not catalog_result.ok:
		return catalog_result
	var catalog_data: Dictionary = catalog_result.data.catalog
	var catalog_reference: Dictionary = manifest.catalog
	if catalog_data.id != catalog_reference.id \
			or catalog_data.major != catalog_reference.major \
			or catalog_data.minor < catalog_reference.min_minor:
		return Result.failure(&"catalog_incompatible", "Runtime catalog does not satisfy the manifest catalog requirement.")
	if not catalog_data.environments.has(manifest.environment.preset_id):
		return Result.failure(&"missing_environment", "Environment preset is not registered in the runtime catalog.")

	var loaded_chunks: Dictionary = {}
	var placement_ids: Dictionary = {}
	var placement_records: Dictionary = {}
	var placement_total := 0
	var total_input_bytes := manifest_bytes.size()
	for chunk_reference: Dictionary in manifest.chunks:
		var cell_values: Array = chunk_reference.cell
		var expected_cell := Vector2i(int(cell_values[0]), int(cell_values[1]))
		var chunk_path: String = chunk_reference.file
		var chunk_bytes_variant: Variant = read_chunk.call(chunk_path)
		if not chunk_bytes_variant is PackedByteArray:
			return Result.failure(&"chunk_unavailable", "Chunk reader did not return bytes for %s." % chunk_path)
		var chunk_bytes: PackedByteArray = chunk_bytes_variant
		if chunk_bytes.is_empty():
			return Result.failure(&"chunk_unavailable", "Chunk bytes are missing for %s." % chunk_path)
		if chunk_bytes.size() > MAX_CHUNK_BYTES:
			return Result.failure(&"chunk_too_large", "Chunk exceeds the %d byte limit." % MAX_CHUNK_BYTES)
		total_input_bytes += chunk_bytes.size()
		if total_input_bytes > MAX_TOTAL_INPUT_BYTES:
			return Result.failure(&"revision_too_large", "Manifest and chunks exceed the %d byte aggregate limit." % MAX_TOTAL_INPUT_BYTES)
		if sha256_hex(chunk_bytes) != chunk_reference.sha256:
			return Result.failure(&"chunk_hash_mismatch", "Chunk hash does not match its manifest entry.")
		var chunk_parse := _parse_json_bytes(chunk_bytes, MAX_CHUNK_BYTES, &"chunk")
		if not chunk_parse.ok:
			return chunk_parse
		if not chunk_parse.data.value is Dictionary:
			return Result.failure(&"invalid_chunk", "Chunk root must be a JSON object.")
		var normalized_result := _normalize_chunk(chunk_parse.data.value, expected_cell,
			catalog_data.assets, true, int(manifest.schema_version))
		if not normalized_result.ok:
			return normalized_result
		var normalized_chunk: Dictionary = normalized_result.data.chunk
		for placement: Dictionary in normalized_chunk.placements:
			var placement_id: String = placement.placement_id
			if placement_ids.has(placement_id):
				return Result.failure(&"duplicate_placement_id", "Placement ID %s appears more than once in the revision." % placement_id)
			placement_ids[placement_id] = true
			placement_records[placement_id] = placement
			placement_total += 1
			if placement_total > MAX_TOTAL_PLACEMENTS:
				return Result.failure(&"too_many_placements", "Revision exceeds the %d placement limit." % MAX_TOTAL_PLACEMENTS)
		loaded_chunks[expected_cell] = normalized_chunk
	var feature_reference_result := _validate_feature_references(placement_records, manifest.level_id)
	if not feature_reference_result.ok:
		return feature_reference_result
	var required_catalog_minor := _required_catalog_minor_for_chunks(loaded_chunks, catalog_data)
	if int(manifest.catalog.min_minor) < required_catalog_minor:
		return Result.failure(&"catalog_incompatible", "Chunk content requires catalog minor version %d or later." % required_catalog_minor)
	return Result.success({"manifest": manifest, "chunks": loaded_chunks})


## Validates and emits a manifest in fixed field order and cell order.
## Returns empty bytes for invalid input. The caller computes hashes for its
## encoded chunk files and writes the resulting manifest after all chunks exist.
static func encode_manifest(manifest_data: Dictionary) -> PackedByteArray:
	var validation := _normalize_manifest(manifest_data)
	if not validation.ok:
		return PackedByteArray()
	var bytes := _json_bytes(_ordered_manifest(validation.data.manifest))
	return bytes if bytes.size() <= MAX_MANIFEST_BYTES else PackedByteArray()


## Validates and emits a chunk in fixed field order and placement-ID order.
## Asset registration is checked by read_level; this local codec checks the
## data-only shape and transforms. Returns empty bytes for invalid input.
static func encode_chunk(chunk_data: Dictionary, schema_version: int = -1) -> PackedByteArray:
	var cell: Vector2i = Vector2i.ZERO
	if chunk_data.get("cell") is Array and _is_int_pair(chunk_data.cell):
		cell = Vector2i(int(chunk_data.cell[0]), int(chunk_data.cell[1]))
	var resolved_schema := schema_version
	if resolved_schema == -1:
		resolved_schema = required_schema_version_for_chunk(chunk_data)
	var validation := _normalize_chunk(chunk_data, cell, {}, false, resolved_schema)
	if not validation.ok:
		return PackedByteArray()
	var bytes := _json_bytes(_ordered_chunk(validation.data.chunk))
	return bytes if bytes.size() <= MAX_CHUNK_BYTES else PackedByteArray()


## Returns the minimum schema needed to represent fields in one chunk. The
## encoder still performs strict validation; this helper only lets a revision
## store promote its manifest before it writes the payloads.
static func required_schema_version_for_chunk(chunk_data: Dictionary) -> int:
	var required := LEGACY_SCHEMA_VERSION
	if chunk_data.has("control_samples_u32"):
		required = maxi(required, SCHEMA_VERSION_WITH_TERRAIN_CONTROLS)
	if chunk_data.has("water_volume_samples_m3"):
		required = maxi(required, SCHEMA_VERSION_WITH_WATER_VOLUME)
	var placements: Variant = chunk_data.get("placements", [])
	if not placements is Array:
		return required
	for placement_variant: Variant in placements:
		if placement_variant is Dictionary and placement_variant.has("feature_data"):
			required = maxi(required, SCHEMA_VERSION_WITH_PLACEMENT_FEATURE_DATA)
	return required


## Returns the catalog minor required by data stored in one chunk. The revision
## store promotes the manifest requirement when durable feature data is added.
static func required_catalog_minor_for_chunk(chunk_data: Dictionary, catalog: Dictionary = {}) -> int:
	var placements: Variant = chunk_data.get("placements", [])
	var assets: Variant = catalog.get("assets", {})
	if not placements is Array or not assets is Dictionary:
		return 0
	var required := 0
	for placement_variant: Variant in placements:
		if not placement_variant is Dictionary:
			continue
		var asset: Variant = assets.get(placement_variant.get("asset_id", ""), {})
		if not asset is Dictionary:
			continue
		var asset_minor: Variant = asset.get("min_catalog_minor", 0)
		if _is_integral_number(asset_minor, 0, 65535):
			required = maxi(required, int(asset_minor))
		var overrides: Variant = placement_variant.get("overrides", {})
		var override_policies: Variant = asset.get("overrides", {})
		if overrides is Dictionary and override_policies is Dictionary:
			for override_name: Variant in overrides.keys():
				var override_policy: Variant = override_policies.get(override_name, {})
				if override_policy is Dictionary and _is_integral_number(
					override_policy.get("min_catalog_minor", 0), 0, 65535):
					required = maxi(required, int(override_policy.get("min_catalog_minor", 0)))
		if not placement_variant.has("feature_data"):
			continue
		var feature_data: Variant = placement_variant.feature_data
		if not feature_data is Dictionary or typeof(feature_data.get("kind")) != TYPE_STRING:
			continue
		var policies: Variant = asset.get("feature_data", {})
		if not policies is Dictionary:
			continue
		var policy: Variant = policies.get(feature_data.kind, {})
		if policy is Dictionary and _is_integral_number(policy.get("min_catalog_minor"), 0, 65535):
			required = maxi(required, int(policy.min_catalog_minor))
	return required


## SHA-256 of raw bytes as 64 lowercase hexadecimal characters.
static func sha256_hex(bytes: PackedByteArray) -> String:
	var context := HashingContext.new()
	if context.start(HashingContext.HASH_SHA256) != OK:
		return ""
	if context.update(bytes) != OK:
		return ""
	return context.finish().hex_encode()


## Checks the lowercase, hyphenated UUID spelling used by level, revision,
## and placement identities.
static func is_canonical_uuid(value: Variant) -> bool:
	return _is_uuid(value)


## Checks a lowercase SHA-256 digest as used by content-addressed chunk files.
static func is_sha256_hex(value: Variant) -> bool:
	return typeof(value) == TYPE_STRING and _is_sha256(value)


## Returns the signed X/Z 64 m cell containing a world position.
static func cell_for_position(world_position: Vector3) -> Vector2i:
	return Vector2i(floori(world_position.x / CELL_SIZE_M), floori(world_position.z / CELL_SIZE_M))


## Returns chunk-local X/Z and preserves world Y. X/Z are in [0, 64) for
## finite representable inputs, including exact negative cell boundaries.
static func local_for_position(world_position: Vector3) -> Vector3:
	var cell := cell_for_position(world_position)
	var local_x := world_position.x - float(cell.x) * CELL_SIZE_M
	var local_z := world_position.z - float(cell.y) * CELL_SIZE_M
	# Vector3 stores float32 components. A negative value infinitesimally below
	# a cell boundary can round its mathematical local coordinate up to 64.
	# Keep the result inside its owner cell at engine precision.
	local_x = clampf(local_x, 0.0, MAX_LOCAL_COORDINATE_M)
	local_z = clampf(local_z, 0.0, MAX_LOCAL_COORDINATE_M)
	return Vector3(local_x, world_position.y, local_z)


## Converts chunk-local X/Z and world Y back to world metres.
static func world_for_position(cell: Vector2i, local_position: Vector3) -> Vector3:
	return Vector3(float(cell.x) * CELL_SIZE_M + local_position.x,
		local_position.y, float(cell.y) * CELL_SIZE_M + local_position.z)


static func _parse_json_bytes(bytes: PackedByteArray, maximum_bytes: int, label: StringName) -> Result:
	if bytes.is_empty():
		return Result.failure(&"empty_%s" % String(label), "%s bytes are empty." % String(label).capitalize())
	if bytes.size() > maximum_bytes:
		return Result.failure(&"%s_too_large" % String(label), "%s exceeds the %d byte limit." % [String(label).capitalize(), maximum_bytes])
	var source := bytes.get_string_from_utf8()
	if source.to_utf8_buffer() != bytes:
		return Result.failure(&"invalid_%s_encoding" % String(label), "%s must be valid UTF-8 without a byte-order mark." % String(label).capitalize())
	var parser := JSON.new()
	var error := parser.parse(source)
	if error != OK:
		return Result.failure(&"invalid_%s_json" % String(label), "%s JSON parse error at line %d: %s" % [String(label).capitalize(), parser.get_error_line(), parser.get_error_message()])
	return Result.success({"value": parser.data})


static func _normalize_manifest(value: Dictionary) -> Result:
	if not value.has("format") or not value.has("schema_version"):
		return Result.failure(&"invalid_manifest", "Manifest must include format and schema_version.")
	if typeof(value.format) != TYPE_STRING or value.format != FORMAT_NAME:
		return Result.failure(&"invalid_manifest", "Manifest format must be %s." % FORMAT_NAME)
	if not _is_integral_number(value.schema_version, 0, 65535):
		return Result.failure(&"invalid_manifest", "schema_version must be a bounded whole number.")
	if int(value.schema_version) < LEGACY_SCHEMA_VERSION \
			or int(value.schema_version) > SCHEMA_VERSION:
		return Result.failure(&"unsupported_version", "Manifest schema version %s is not supported." % str(value.schema_version))
	if not _has_exact_keys(value, ["format", "schema_version", "level_id", "revision_id",
			"parent_revision_id", "display_name", "catalog", "bounds_cells", "spawn",
			"environment", "chunks"]):
		return Result.failure(&"invalid_manifest", "Manifest fields do not match schema version 1.")
	if not _is_uuid(value.level_id) or not _is_uuid(value.revision_id):
		return Result.failure(&"invalid_manifest", "level_id and revision_id must be canonical lowercase UUIDs.")
	if value.parent_revision_id != null:
		if not _is_uuid(value.parent_revision_id):
			return Result.failure(&"invalid_manifest", "parent_revision_id must be null or a canonical lowercase UUID.")
		if value.parent_revision_id == value.revision_id:
			return Result.failure(&"invalid_manifest", "A revision cannot name itself as its parent.")
	if typeof(value.display_name) != TYPE_STRING or value.display_name.strip_edges().is_empty() \
			or value.display_name.length() > MAX_DISPLAY_NAME_LENGTH:
		return Result.failure(&"invalid_manifest", "display_name must contain 1 to %d characters." % MAX_DISPLAY_NAME_LENGTH)
	for character_index in value.display_name.length():
		var character: int = value.display_name.unicode_at(character_index)
		if character < 32 or character == 127:
			return Result.failure(&"invalid_manifest", "display_name cannot contain control characters.")
	if not value.catalog is Dictionary or not value.bounds_cells is Dictionary \
			or not value.spawn is Dictionary or not value.environment is Dictionary \
			or not value.chunks is Array:
		return Result.failure(&"invalid_manifest", "catalog, bounds_cells, spawn, environment, or chunks has the wrong type.")

	var catalog_result := _normalize_catalog_reference(value.catalog)
	if not catalog_result.ok:
		return catalog_result
	var bounds_result := _normalize_bounds(value.bounds_cells)
	if not bounds_result.ok:
		return bounds_result
	var spawn_result := _normalize_spawn(value.spawn, bounds_result.data.bounds_cells)
	if not spawn_result.ok:
		return spawn_result
	var environment_result := _normalize_environment(value.environment)
	if not environment_result.ok:
		return environment_result
	var bounds: Dictionary = bounds_result.data.bounds_cells
	var expected_chunk_count: int = (bounds.max[0] - bounds.min[0] + 1) * (bounds.max[1] - bounds.min[1] + 1)
	if expected_chunk_count > MAX_CHUNKS:
		return Result.failure(&"too_many_chunks", "Dense bounds exceed the %d chunk limit." % MAX_CHUNKS)
	if value.chunks.size() != expected_chunk_count:
		return Result.failure(&"invalid_manifest", "Chunk index must cover the complete inclusive dense bounds rectangle.")
	var chunks: Array[Dictionary] = []
	var seen_cells: Dictionary = {}
	var seen_paths: Dictionary = {}
	for chunk_variant: Variant in value.chunks:
		if not chunk_variant is Dictionary:
			return Result.failure(&"invalid_manifest", "Every chunks entry must be an object.")
		var chunk_reference: Dictionary = chunk_variant
		if not _has_exact_keys(chunk_reference, ["cell", "file", "sha256"]):
			return Result.failure(&"invalid_manifest", "Chunk index entry fields do not match schema version 1.")
		if not _is_int_pair(chunk_reference.cell):
			return Result.failure(&"invalid_manifest", "Chunk cell must be an integer [x, z] pair.")
		var cell_array: Array = [int(chunk_reference.cell[0]), int(chunk_reference.cell[1])]
		if not _cell_is_in_bounds(cell_array, bounds):
			return Result.failure(&"invalid_manifest", "Chunk cell lies outside inclusive bounds.")
		var cell := Vector2i(cell_array[0], cell_array[1])
		if seen_cells.has(cell):
			return Result.failure(&"duplicate_chunk_cell", "Manifest contains duplicate chunk cell %s." % str(cell))
		if typeof(chunk_reference.sha256) != TYPE_STRING or not _is_sha256(chunk_reference.sha256):
			return Result.failure(&"invalid_chunk_path", "Chunk sha256 must be 64 lowercase hexadecimal characters.")
		if typeof(chunk_reference.file) != TYPE_STRING \
				or chunk_reference.file != "chunks/%s.json" % chunk_reference.sha256:
			return Result.failure(&"invalid_chunk_path", "Chunk file must be the canonical chunks/<sha256>.json path.")
		if seen_paths.has(chunk_reference.file):
			return Result.failure(&"invalid_chunk_path", "A chunk path may only appear once in a manifest.")
		seen_cells[cell] = true
		seen_paths[chunk_reference.file] = true
		chunks.append({"cell": cell_array, "file": chunk_reference.file, "sha256": chunk_reference.sha256})
	if seen_cells.size() != expected_chunk_count:
		return Result.failure(&"invalid_manifest", "Chunk index omits one or more cells inside the dense bounds rectangle.")
	chunks.sort_custom(_cell_entry_less)
	var normalized := {
		"format": FORMAT_NAME,
		"schema_version": int(value.schema_version),
		"level_id": value.level_id,
		"revision_id": value.revision_id,
		"parent_revision_id": value.parent_revision_id,
		"display_name": value.display_name,
		"catalog": catalog_result.data.catalog,
		"bounds_cells": bounds,
		"spawn": spawn_result.data.spawn,
		"environment": environment_result.data.environment,
		"chunks": chunks,
	}
	return Result.success({"manifest": normalized})


static func _normalize_catalog_reference(value: Dictionary) -> Result:
	if not _has_exact_keys(value, ["id", "major", "min_minor"]):
		return Result.failure(&"invalid_manifest", "Manifest catalog fields must be id, major, and min_minor.")
	if typeof(value.id) != TYPE_STRING or not _is_dotted_id(value.id) \
			or not _is_integral_number(value.major, 1, 65535) \
			or not _is_integral_number(value.min_minor, 0, 65535):
		return Result.failure(&"invalid_manifest", "Manifest catalog reference contains invalid IDs or versions.")
	return Result.success({"catalog": {
		"id": value.id,
		"major": int(value.major),
		"min_minor": int(value.min_minor),
	}})


static func _normalize_bounds(value: Dictionary) -> Result:
	if not _has_exact_keys(value, ["min", "max"]) or not _is_int_pair(value.min) or not _is_int_pair(value.max):
		return Result.failure(&"invalid_manifest", "bounds_cells must contain integer min and max [x, z] pairs.")
	var minimum: Array = [int(value.min[0]), int(value.min[1])]
	var maximum: Array = [int(value.max[0]), int(value.max[1])]
	for axis in 2:
		if abs(minimum[axis]) > MAX_CELL_COORDINATE or abs(maximum[axis]) > MAX_CELL_COORDINATE:
			return Result.failure(&"invalid_manifest", "Cell coordinates exceed the signed coordinate limit.")
		if minimum[axis] > maximum[axis]:
			return Result.failure(&"invalid_manifest", "bounds_cells min must not exceed max on either axis.")
		if maximum[axis] - minimum[axis] + 1 > MAX_CHUNKS:
			return Result.failure(&"too_many_chunks", "A bounds dimension exceeds the %d cell limit." % MAX_CHUNKS)
	return Result.success({"bounds_cells": {"min": minimum, "max": maximum}})


static func _normalize_spawn(value: Dictionary, bounds: Dictionary) -> Result:
	if not _has_exact_keys(value, ["position_m", "yaw_deg"]) \
			or not _is_numeric_array(value.position_m, 3) or not _is_number(value.yaw_deg):
		return Result.failure(&"invalid_manifest", "spawn must contain position_m [x, y, z] and numeric yaw_deg.")
	var position: Array = _normalized_float_array(value.position_m)
	for coordinate: float in position:
		if absf(coordinate) > MAX_POSITION_METERS:
			return Result.failure(&"invalid_manifest", "Spawn coordinates exceed the position limit.")
	var spawn_cell := Vector2i(floori(position[0] / CELL_SIZE_M), floori(position[2] / CELL_SIZE_M))
	if spawn_cell.x < bounds.min[0] or spawn_cell.x > bounds.max[0] \
			or spawn_cell.y < bounds.min[1] or spawn_cell.y > bounds.max[1]:
		return Result.failure(&"invalid_manifest", "Spawn position lies outside the level bounds.")
	var yaw := float(value.yaw_deg)
	if not is_finite(yaw) or absf(yaw) > MAX_POSITION_METERS:
		return Result.failure(&"invalid_manifest", "spawn yaw_deg is not finite or exceeds the supported range.")
	return Result.success({"spawn": {"position_m": position, "yaw_deg": yaw}})


static func _normalize_environment(value: Dictionary) -> Result:
	if not _has_exact_keys(value, ["preset_id"]) or typeof(value.preset_id) != TYPE_STRING \
			or not _is_dotted_id(value.preset_id):
		return Result.failure(&"invalid_manifest", "environment.preset_id must be a lowercase dotted ID.")
	return Result.success({"environment": {"preset_id": value.preset_id}})


static func _normalize_catalog(value: Dictionary) -> Result:
	if not _has_exact_keys(value, ["id", "major", "minor", "environments", "assets"]):
		return Result.failure(&"invalid_catalog", "Runtime catalog fields must be id, major, minor, environments, and assets.")
	if typeof(value.id) != TYPE_STRING or not _is_dotted_id(value.id) \
			or not _is_integral_number(value.major, 1, 65535) \
			or not _is_integral_number(value.minor, 0, 65535) \
			or not value.environments is Dictionary or not value.assets is Dictionary:
		return Result.failure(&"invalid_catalog", "Runtime catalog contains invalid IDs, versions, or collections.")
	var environments: Dictionary = {}
	for key_variant: Variant in value.environments.keys():
		var environment_id := String(key_variant)
		if not _is_dotted_id(environment_id):
			return Result.failure(&"invalid_catalog", "Environment catalog keys must be lowercase dotted IDs.")
		environments[environment_id] = value.environments[key_variant]
	var assets: Dictionary = {}
	var required_catalog_minor := 0
	for key_variant: Variant in value.assets.keys():
		var asset_id := String(key_variant)
		if not _is_dotted_id(asset_id):
			return Result.failure(&"invalid_catalog", "Asset catalog keys must be lowercase dotted IDs.")
		var asset_variant: Variant = value.assets[key_variant]
		if not asset_variant is Dictionary:
			return Result.failure(&"invalid_catalog", "Each asset definition must be an object.")
		var asset_result := _normalize_asset_definition(asset_variant)
		if not asset_result.ok:
			return asset_result
		assets[asset_id] = asset_result.data.asset
		required_catalog_minor = maxi(required_catalog_minor,
			int(asset_result.data.asset.min_catalog_minor))
		for override_policy: Dictionary in asset_result.data.asset.overrides.values():
			required_catalog_minor = maxi(required_catalog_minor,
				int(override_policy.min_catalog_minor))
		for policy: Dictionary in asset_result.data.asset.feature_data.values():
			required_catalog_minor = maxi(required_catalog_minor, int(policy.min_catalog_minor))
	if int(value.minor) < required_catalog_minor:
		return Result.failure(&"invalid_catalog", "Catalog policy requires minor version %d or later." % required_catalog_minor)
	return Result.success({"catalog": {
		"id": value.id,
		"major": int(value.major),
		"minor": int(value.minor),
		"environments": environments,
		"assets": assets,
	}})


static func _normalize_asset_definition(value: Dictionary) -> Result:
	var allowed_keys: Array[String] = ["scale_min", "scale_max", "overrides"]
	if value.has("min_catalog_minor"):
		allowed_keys.append("min_catalog_minor")
	if value.has("feature_data"):
		allowed_keys.append("feature_data")
	if not _has_exact_keys(value, allowed_keys) \
			or not _is_number(value.scale_min) or not _is_number(value.scale_max) \
			or not value.overrides is Dictionary \
			or (value.has("min_catalog_minor") and not _is_integral_number(value.min_catalog_minor, 0, 65535)):
		return Result.failure(&"invalid_catalog", "Asset definition must contain scale bounds, numeric overrides, and valid optional feature-policy fields.")
	var asset_minor := int(value.get("min_catalog_minor", 0))
	var scale_min := float(value.scale_min)
	var scale_max := float(value.scale_max)
	if not is_finite(scale_min) or not is_finite(scale_max) or scale_min <= 0.0 \
			or scale_max < scale_min or scale_max > MAX_SCALE:
		return Result.failure(&"invalid_catalog", "Asset scale bounds must be finite, positive, ordered, and at most %s." % str(MAX_SCALE))
	var overrides: Dictionary = {}
	for key_variant: Variant in value.overrides.keys():
		var override_name := String(key_variant)
		if not _is_override_name(override_name):
			return Result.failure(&"invalid_catalog", "Override names must be lowercase identifiers.")
		var override_variant: Variant = value.overrides[key_variant]
		var override_keys: Array[String] = ["type", "min", "max"]
		if override_variant is Dictionary and override_variant.has("values"):
			override_keys.append("values")
		if override_variant is Dictionary and override_variant.has("min_catalog_minor"):
			override_keys.append("min_catalog_minor")
		if not override_variant is Dictionary or not _has_exact_keys(override_variant, override_keys):
			return Result.failure(&"invalid_catalog", "Each override definition must contain type, numeric bounds, and optional values or catalog minor.")
		if typeof(override_variant.type) != TYPE_STRING or override_variant.type != "number" \
				or not _is_number(override_variant.min) or not _is_number(override_variant.max) \
				or (override_variant.has("min_catalog_minor") \
				and not _is_integral_number(override_variant.min_catalog_minor, 0, 65535)):
			return Result.failure(&"invalid_catalog", "Only numeric override definitions are supported.")
		var lower := float(override_variant.min)
		var upper := float(override_variant.max)
		if not is_finite(lower) or not is_finite(upper) or lower < -MAX_CATALOG_NUMBER \
				or upper > MAX_CATALOG_NUMBER or lower > upper:
			return Result.failure(&"invalid_catalog", "Override numeric ranges must be finite, ordered, and within supported limits.")
		var normalized_override := {
			"type": "number",
			"min": lower,
			"max": upper,
			"min_catalog_minor": int(override_variant.get("min_catalog_minor", 0)),
		}
		if override_variant.has("values"):
			var value_list: Variant = override_variant["values"]
			if not value_list is Array or value_list.is_empty() or value_list.size() > 32:
				return Result.failure(&"invalid_catalog", "Numeric override values must be a nonempty list capped at 32 entries.")
			var allowed_values: Array[float] = []
			for value_variant: Variant in value_list:
				if not _is_number(value_variant):
					return Result.failure(&"invalid_catalog", "Every whitelisted override value must be numeric.")
				var allowed_value := float(value_variant)
				if not is_finite(allowed_value) or allowed_value < lower or allowed_value > upper \
						or allowed_values.has(allowed_value):
					return Result.failure(&"invalid_catalog", "Whitelisted override values must be unique and inside their numeric bounds.")
				allowed_values.append(allowed_value)
			allowed_values.sort()
			normalized_override["values"] = allowed_values
		overrides[override_name] = normalized_override
	var ordered_overrides := _ordered_dictionary(overrides)
	var feature_policies: Dictionary = {}
	if value.has("feature_data"):
		if not value.feature_data is Dictionary or value.feature_data.size() > MAX_FEATURE_POLICIES_PER_ASSET:
			return Result.failure(&"invalid_catalog", "Asset feature_data policies must be a bounded object keyed by feature ID.")
		for feature_kind_variant: Variant in value.feature_data.keys():
			var feature_kind := String(feature_kind_variant)
			if not _is_dotted_id(feature_kind):
				return Result.failure(&"invalid_catalog", "Feature policy keys must be lowercase dotted IDs.")
			var policy_variant: Variant = value.feature_data[feature_kind_variant]
			if not policy_variant is Dictionary:
				return Result.failure(&"invalid_catalog", "Each feature policy must be an object.")
			var policy_result := _normalize_feature_policy(policy_variant)
			if not policy_result.ok:
				return policy_result
			feature_policies[feature_kind] = policy_result.data.policy
	return Result.success({"asset": {
		"scale_min": scale_min,
		"scale_max": scale_max,
		"min_catalog_minor": asset_minor,
		"overrides": ordered_overrides,
		"feature_data": _ordered_dictionary(feature_policies),
	}})


static func _normalize_feature_policy(value: Dictionary) -> Result:
	if not _has_exact_keys(value, ["type", "min_count", "max_count", "target_asset_ids", "min_catalog_minor"]) \
			or typeof(value.type) != TYPE_STRING or value.type != "ordered_refs" \
			or not _is_integral_number(value.min_count, 1, MAX_FEATURE_REFERENCES) \
			or not _is_integral_number(value.max_count, 1, MAX_FEATURE_REFERENCES) \
			or not _is_integral_number(value.min_catalog_minor, 0, 65535) \
			or not value.target_asset_ids is Array \
			or value.target_asset_ids.is_empty() \
			or value.target_asset_ids.size() > MAX_FEATURE_TARGET_ASSETS:
		return Result.failure(&"invalid_catalog", "An ordered_refs policy needs bounded counts, target assets, and a catalog minor.")
	var minimum := int(value.min_count)
	var maximum := int(value.max_count)
	if maximum < minimum:
		return Result.failure(&"invalid_catalog", "Feature policy reference counts must be ordered.")
	var target_asset_ids: Array[String] = []
	for target_variant: Variant in value.target_asset_ids:
		if typeof(target_variant) != TYPE_STRING or not _is_dotted_id(target_variant) \
				or target_asset_ids.has(target_variant):
			return Result.failure(&"invalid_catalog", "Feature policy target assets must be unique lowercase dotted IDs.")
		target_asset_ids.append(target_variant)
	target_asset_ids.sort()
	return Result.success({"policy": {
		"type": "ordered_refs",
		"min_count": minimum,
		"max_count": maximum,
		"target_asset_ids": target_asset_ids,
		"min_catalog_minor": int(value.min_catalog_minor),
	}})


static func _normalize_chunk(value: Dictionary, expected_cell: Vector2i,
		assets: Dictionary, require_registered_assets: bool,
		schema_version: int = LEGACY_SCHEMA_VERSION) -> Result:
	if schema_version < LEGACY_SCHEMA_VERSION or schema_version > SCHEMA_VERSION:
		return Result.failure(&"unsupported_version", "Chunk schema version %s is not supported." % str(schema_version))
	var has_control_samples := value.has("control_samples_u32")
	var has_water_volume := value.has("water_volume_samples_m3")
	if has_water_volume and schema_version < SCHEMA_VERSION_WITH_WATER_VOLUME:
		return Result.failure(&"unsupported_version", "water_volume_samples_m3 requires schema version 3.")
	var allowed_chunk_keys: Array[String] = ["cell", "height_samples_m", "placements"]
	if has_control_samples and schema_version >= SCHEMA_VERSION_WITH_TERRAIN_CONTROLS:
		allowed_chunk_keys.insert(2, "control_samples_u32")
	if has_water_volume:
		allowed_chunk_keys.insert(allowed_chunk_keys.size() - 1, "water_volume_samples_m3")
	if not _has_exact_keys(value, allowed_chunk_keys) \
			or not _is_int_pair(value.cell) or not value.height_samples_m is Array \
			or not value.placements is Array:
		return Result.failure(&"invalid_chunk", "Chunk fields or types do not match schema version %d." % schema_version)
	var cell: Array = [int(value.cell[0]), int(value.cell[1])]
	if cell[0] < -MAX_CELL_COORDINATE or cell[0] > MAX_CELL_COORDINATE \
			or cell[1] < -MAX_CELL_COORDINATE or cell[1] > MAX_CELL_COORDINATE:
		return Result.failure(&"invalid_chunk", "Chunk cell exceeds the signed coordinate limit.")
	if Vector2i(cell[0], cell[1]) != expected_cell:
		return Result.failure(&"chunk_cell_mismatch", "Chunk cell does not match its manifest index entry.")
	if value.height_samples_m.size() != HEIGHT_SAMPLE_COUNT:
		return Result.failure(&"invalid_chunk", "height_samples_m must contain exactly %d values." % HEIGHT_SAMPLE_COUNT)
	var heights: Array = []
	heights.resize(HEIGHT_SAMPLE_COUNT)
	for index in HEIGHT_SAMPLE_COUNT:
		var height_variant: Variant = value.height_samples_m[index]
		if not _is_number(height_variant):
			return Result.failure(&"invalid_chunk", "Height sample %d must be numeric." % index)
		var height := float(height_variant)
		if not is_finite(height) or absf(height) > MAX_HEIGHT_METERS:
			return Result.failure(&"invalid_chunk", "Height sample %d is not finite or exceeds the supported range." % index)
		heights[index] = height
	var controls: Array[int] = []
	if has_control_samples:
		if schema_version < SCHEMA_VERSION_WITH_TERRAIN_CONTROLS:
			return Result.failure(&"invalid_chunk", "control_samples_u32 requires schema version 2.")
		if not value.control_samples_u32 is Array \
				or value.control_samples_u32.size() != CONTROL_SAMPLE_COUNT:
			return Result.failure(&"invalid_chunk", "control_samples_u32 must contain exactly %d values." % CONTROL_SAMPLE_COUNT)
		controls.resize(CONTROL_SAMPLE_COUNT)
		for index in CONTROL_SAMPLE_COUNT:
			var control_variant: Variant = value.control_samples_u32[index]
			# JSON numbers decode as float64 in Godot. Every uint32 is exactly
			# representable there, so accept only whole values in the uint32 range.
			if not _is_integral_number(control_variant, 0, MAX_CONTROL_WORD):
				return Result.failure(&"invalid_chunk", "Packed sample word %d must be an exact unsigned 32-bit integer." % index)
			var control_word := int(control_variant)
			if control_word & CONTROL_FORBIDDEN_LOW_BITS_MASK:
				return Result.failure(&"invalid_chunk", "Packed sample word %d contains a hole, navigation, or reserved flag." % index)
			controls[index] = control_word
	var water_volumes: Array[float] = []
	if has_water_volume:
		if not value.water_volume_samples_m3 is Array \
				or value.water_volume_samples_m3.size() != HEIGHT_SAMPLE_COUNT:
			return Result.failure(&"invalid_chunk", "water_volume_samples_m3 must contain exactly %d values." % HEIGHT_SAMPLE_COUNT)
		water_volumes.resize(HEIGHT_SAMPLE_COUNT)
		for index in HEIGHT_SAMPLE_COUNT:
			var volume_variant: Variant = value.water_volume_samples_m3[index]
			if not _is_number(volume_variant):
				return Result.failure(&"invalid_chunk", "Water volume sample %d must be numeric." % index)
			var volume := float(volume_variant)
			if not is_finite(volume) or volume < 0.0 \
					or volume > MAX_WATER_VOLUME_PER_SAMPLE_M3:
				return Result.failure(&"invalid_chunk", "Water volume sample %d is outside the supported range." % index)
			water_volumes[index] = volume
	if value.placements.size() > MAX_PLACEMENTS_PER_CHUNK:
		return Result.failure(&"too_many_placements", "Chunk exceeds the %d placement limit." % MAX_PLACEMENTS_PER_CHUNK)
	var placements: Array[Dictionary] = []
	var seen_ids: Dictionary = {}
	for placement_variant: Variant in value.placements:
		if not placement_variant is Dictionary:
			return Result.failure(&"invalid_chunk", "Every placement must be an object.")
		var placement_result := _normalize_placement(placement_variant, Vector2i(cell[0], cell[1]),
			assets, require_registered_assets, schema_version)
		if not placement_result.ok:
			return placement_result
		var placement: Dictionary = placement_result.data.placement
		if seen_ids.has(placement.placement_id):
			return Result.failure(&"duplicate_placement_id", "Chunk contains duplicate placement ID %s." % placement.placement_id)
		seen_ids[placement.placement_id] = true
		placements.append(placement)
	var normalized_chunk := {
		"cell": cell,
		"height_samples_m": heights,
		"placements": placements,
	}
	if has_control_samples:
		normalized_chunk.control_samples_u32 = controls
	if has_water_volume:
		normalized_chunk.water_volume_samples_m3 = water_volumes
	return Result.success({"chunk": normalized_chunk})


static func _normalize_placement(value: Dictionary, expected_cell: Vector2i, assets: Dictionary,
		require_registered_asset: bool, schema_version: int) -> Result:
	var placement_keys: Array[String] = ["placement_id", "asset_id", "position_m", "rotation_xyzw", "scale", "overrides"]
	if value.has("feature_data"):
		if schema_version < SCHEMA_VERSION_WITH_PLACEMENT_FEATURE_DATA:
			return Result.failure(&"invalid_chunk", "Placement feature_data requires schema version 2.")
		placement_keys.append("feature_data")
	if not _has_exact_keys(value, placement_keys):
		return Result.failure(&"invalid_chunk", "Placement fields do not match the selected schema version.")
	if typeof(value.placement_id) != TYPE_STRING or not _is_uuid(value.placement_id) \
			or typeof(value.asset_id) != TYPE_STRING or not _is_dotted_id(value.asset_id):
		return Result.failure(&"invalid_chunk", "placement_id must be a canonical UUID and asset_id a lowercase dotted ID.")
	if not _is_numeric_array(value.position_m, 3) or not _is_numeric_array(value.rotation_xyzw, 4) \
			or not _is_number(value.scale) or not value.overrides is Dictionary:
		return Result.failure(&"invalid_chunk", "Placement transform, scale, or overrides has the wrong type.")
	var asset: Dictionary = {}
	if require_registered_asset:
		if not assets.has(value.asset_id):
			return Result.failure(&"missing_asset", "Asset %s is not registered in the runtime catalog." % value.asset_id)
		asset = assets[value.asset_id]
	var asset_feature_policies: Dictionary = asset.get("feature_data", {})
	if not value.has("feature_data") and not asset_feature_policies.is_empty():
		return Result.failure(&"invalid_chunk", "Asset %s requires a registered feature_data record." % value.asset_id)
	var normalized_feature_data: Dictionary = {}
	if value.has("feature_data"):
		var feature_result := _normalize_feature_data(value.feature_data, value.placement_id,
			asset_feature_policies, require_registered_asset)
		if not feature_result.ok:
			return feature_result
		normalized_feature_data = feature_result.data.feature_data
	var position: Array = _normalized_float_array(value.position_m)
	for coordinate: float in position:
		if absf(coordinate) > MAX_POSITION_METERS:
			return Result.failure(&"invalid_chunk", "Placement position exceeds the supported world position range.")
	var converted_position := Vector3(position[0], position[1], position[2])
	if position[0] < 0.0 or position[0] >= CELL_SIZE_M \
			or position[2] < 0.0 or position[2] >= CELL_SIZE_M \
			or not converted_position.is_finite() or converted_position.x < 0.0 \
			or converted_position.x >= CELL_SIZE_M or converted_position.z < 0.0 \
			or converted_position.z >= CELL_SIZE_M:
		return Result.failure(&"invalid_chunk", "Placement local X and Z must remain in [0, 64) at engine Vector3 precision.")
	var reconstructed_world_position := world_for_position(expected_cell, converted_position)
	if cell_for_position(reconstructed_world_position) != expected_cell:
		return Result.failure(&"invalid_chunk", "Placement local coordinates round into a different cell at engine Vector3 precision.")
	var rotation: Array = _normalized_float_array(value.rotation_xyzw)
	var norm_squared := 0.0
	for component: float in rotation:
		norm_squared += component * component
	if not is_finite(norm_squared) or absf(norm_squared - 1.0) > QUATERNION_LENGTH_TOLERANCE:
		return Result.failure(&"invalid_chunk", "rotation_xyzw must be a unit quaternion within tolerance %s." % str(QUATERNION_LENGTH_TOLERANCE))
	var scale := float(value.scale)
	if not is_finite(scale) or scale <= 0.0 or scale > MAX_SCALE:
		return Result.failure(&"invalid_chunk", "Placement scale must be finite, positive, and at most %s." % str(MAX_SCALE))
	if require_registered_asset:
		if scale < asset.scale_min or scale > asset.scale_max:
			return Result.failure(&"invalid_chunk", "Placement scale falls outside the registered asset range.")
	var overrides: Dictionary = {}
	for key_variant: Variant in value.overrides.keys():
		if typeof(key_variant) != TYPE_STRING or not _is_override_name(key_variant):
			return Result.failure(&"invalid_chunk", "Placement override names must be lowercase identifiers.")
		if require_registered_asset and not asset.overrides.has(key_variant):
			return Result.failure(&"invalid_chunk", "Placement override %s is not allowed for asset %s." % [key_variant, value.asset_id])
		var override_value: Variant = value.overrides[key_variant]
		if not _is_number(override_value):
			return Result.failure(&"invalid_chunk", "Placement overrides can only contain numeric values.")
		var number := float(override_value)
		if not is_finite(number) or absf(number) > MAX_CATALOG_NUMBER:
			return Result.failure(&"invalid_chunk", "Placement override value is not finite or exceeds the supported range.")
		if require_registered_asset:
			var allowed: Dictionary = asset.overrides[key_variant]
			if number < allowed.min or number > allowed.max:
				return Result.failure(&"invalid_chunk", "Placement override %s is outside the registered range." % key_variant)
			if allowed.has("values") and not allowed["values"].has(number):
				return Result.failure(&"invalid_chunk", "Placement override %s is not one of its registered numeric values." % key_variant)
		overrides[key_variant] = number
	var normalized_placement := {
		"placement_id": value.placement_id,
		"asset_id": value.asset_id,
		"position_m": position,
		"rotation_xyzw": rotation,
		"scale": scale,
		"overrides": _ordered_dictionary(overrides),
	}
	if value.has("feature_data"):
		normalized_placement.feature_data = normalized_feature_data
	return Result.success({"placement": normalized_placement})


static func _normalize_feature_data(value: Variant, placement_id: String,
		asset_feature_policies: Dictionary, require_registered_asset: bool) -> Result:
	if not value is Dictionary or not _has_exact_keys(value, ["kind", "ordered_refs"]):
		return Result.failure(&"invalid_chunk", "feature_data must contain only kind and ordered_refs.")
	if typeof(value.kind) != TYPE_STRING or not _is_dotted_id(value.kind):
		return Result.failure(&"invalid_chunk", "feature_data.kind must be a lowercase dotted ID.")
	var policy: Dictionary = asset_feature_policies.get(value.kind, {})
	if require_registered_asset and policy.is_empty():
		return Result.failure(&"invalid_chunk", "The placement asset does not declare this feature_data kind.")
	if not value.ordered_refs is Array or value.ordered_refs.is_empty() \
			or value.ordered_refs.size() > MAX_FEATURE_REFERENCES:
		return Result.failure(&"invalid_chunk", "ordered_refs must contain 1 to %d typed references." % MAX_FEATURE_REFERENCES)
	if not policy.is_empty() and (value.ordered_refs.size() < int(policy.min_count) \
			or value.ordered_refs.size() > int(policy.max_count)):
		return Result.failure(&"invalid_chunk", "ordered_refs is outside the registered feature policy count.")
	var ordered_refs: Array[Dictionary] = []
	var seen_placement_ids: Dictionary = {}
	for reference_variant: Variant in value.ordered_refs:
		if not reference_variant is Dictionary \
				or not _has_exact_keys(reference_variant, ["level_id", "placement_id", "expected_asset_id"]):
			return Result.failure(&"invalid_chunk", "Each ordered reference must contain only its level, placement, and expected asset IDs.")
		var reference: Dictionary = reference_variant
		if typeof(reference.level_id) != TYPE_STRING or not _is_uuid(reference.level_id) \
				or typeof(reference.placement_id) != TYPE_STRING or not _is_uuid(reference.placement_id) \
				or typeof(reference.expected_asset_id) != TYPE_STRING or not _is_dotted_id(reference.expected_asset_id):
			return Result.failure(&"invalid_chunk", "Ordered references need canonical UUIDs and a stable dotted asset ID.")
		if reference.placement_id == placement_id or seen_placement_ids.has(reference.placement_id):
			return Result.failure(&"invalid_chunk", "An ordered reference list cannot contain itself or repeat a placement.")
		if not policy.is_empty() and not policy.target_asset_ids.has(reference.expected_asset_id):
			return Result.failure(&"invalid_chunk", "A referenced asset is outside the registered feature policy.")
		seen_placement_ids[reference.placement_id] = true
		ordered_refs.append({
			"level_id": reference.level_id,
			"placement_id": reference.placement_id,
			"expected_asset_id": reference.expected_asset_id,
		})
	return Result.success({"feature_data": {
		"kind": value.kind,
		"ordered_refs": ordered_refs,
	}})


static func _validate_feature_references(placement_records: Dictionary, level_id: String) -> Result:
	for placement_id_variant: Variant in placement_records.keys():
		var placement: Dictionary = placement_records[placement_id_variant]
		if not placement.has("feature_data"):
			continue
		var feature_data: Dictionary = placement.feature_data
		for reference: Dictionary in feature_data.ordered_refs:
			if reference.level_id != level_id:
				return Result.failure(&"invalid_feature_reference", "Feature references must belong to the same authored level.")
			var target: Dictionary = placement_records.get(reference.placement_id, {})
			if target.is_empty():
				return Result.failure(&"missing_feature_reference", "Referenced placement %s does not exist in the loaded level." % reference.placement_id)
			if target.asset_id != reference.expected_asset_id:
				return Result.failure(&"feature_asset_mismatch", "Referenced placement %s no longer matches its expected asset ID." % reference.placement_id)
	return Result.success({})


static func _required_catalog_minor_for_chunks(chunks: Dictionary, catalog: Dictionary) -> int:
	var required := 0
	for chunk_variant: Variant in chunks.values():
		if chunk_variant is Dictionary:
			required = maxi(required, required_catalog_minor_for_chunk(chunk_variant, catalog))
	return required


static func _ordered_manifest(value: Dictionary) -> Dictionary:
	var chunks: Array[Dictionary] = []
	for chunk: Dictionary in value.chunks:
		chunks.append({"cell": [int(chunk.cell[0]), int(chunk.cell[1])], "file": chunk.file, "sha256": chunk.sha256})
	chunks.sort_custom(_cell_entry_less)
	return {
		"format": value.format,
		"schema_version": int(value.schema_version),
		"level_id": value.level_id,
		"revision_id": value.revision_id,
		"parent_revision_id": value.parent_revision_id,
		"display_name": value.display_name,
		"catalog": {
			"id": value.catalog.id,
			"major": int(value.catalog.major),
			"min_minor": int(value.catalog.min_minor),
		},
		"bounds_cells": {"min": value.bounds_cells.min.duplicate(), "max": value.bounds_cells.max.duplicate()},
		"spawn": {"position_m": value.spawn.position_m.duplicate(), "yaw_deg": float(value.spawn.yaw_deg)},
		"environment": {"preset_id": value.environment.preset_id},
		"chunks": chunks,
	}


static func _ordered_chunk(value: Dictionary) -> Dictionary:
	var placements: Array[Dictionary] = []
	for placement: Dictionary in value.placements:
		var ordered_placement := {
			"placement_id": placement.placement_id,
			"asset_id": placement.asset_id,
			"position_m": placement.position_m.duplicate(),
			"rotation_xyzw": placement.rotation_xyzw.duplicate(),
			"scale": float(placement.scale),
			"overrides": _ordered_dictionary(placement.overrides),
		}
		if placement.has("feature_data"):
			ordered_placement["feature_data"] = {
				"kind": placement.feature_data.kind,
				"ordered_refs": placement.feature_data.ordered_refs.duplicate(true),
			}
		placements.append(ordered_placement)
	placements.sort_custom(func(left: Dictionary, right: Dictionary) -> bool:
		return String(left.placement_id) < String(right.placement_id)
	)
	var heights: Array = []
	heights.assign(value.height_samples_m)
	var ordered := {
		"cell": [int(value.cell[0]), int(value.cell[1])],
		"height_samples_m": heights,
	}
	if value.has("control_samples_u32"):
		var controls: Array = []
		controls.assign(value.control_samples_u32)
		ordered["control_samples_u32"] = controls
	if value.has("water_volume_samples_m3"):
		var water_volumes: Array = []
		water_volumes.assign(value.water_volume_samples_m3)
		ordered["water_volume_samples_m3"] = water_volumes
	ordered["placements"] = placements
	return ordered


static func _json_bytes(value: Variant) -> PackedByteArray:
	return JSON.stringify(value, "", false, true).to_utf8_buffer()


static func _ordered_dictionary(value: Dictionary) -> Dictionary:
	var keys: Array[String] = []
	for key_variant: Variant in value.keys():
		keys.append(String(key_variant))
	keys.sort()
	var ordered: Dictionary = {}
	for key in keys:
		ordered[key] = value[key]
	return ordered


static func _cell_entry_less(left: Dictionary, right: Dictionary) -> bool:
	if int(left.cell[0]) == int(right.cell[0]):
		return int(left.cell[1]) < int(right.cell[1])
	return int(left.cell[0]) < int(right.cell[0])


static func _cell_is_in_bounds(cell: Array, bounds: Dictionary) -> bool:
	return cell[0] >= bounds.min[0] and cell[0] <= bounds.max[0] \
		and cell[1] >= bounds.min[1] and cell[1] <= bounds.max[1]


static func _has_exact_keys(value: Dictionary, expected: Array[String]) -> bool:
	if value.size() != expected.size():
		return false
	for key in expected:
		if not value.has(key):
			return false
	return true


static func _is_int_pair(value: Variant) -> bool:
	return value is Array and value.size() == 2 \
		and _is_integral_number(value[0], -MAX_CELL_COORDINATE, MAX_CELL_COORDINATE) \
		and _is_integral_number(value[1], -MAX_CELL_COORDINATE, MAX_CELL_COORDINATE)


static func _is_numeric_array(value: Variant, expected_size: int) -> bool:
	if not value is Array or value.size() != expected_size:
		return false
	for element: Variant in value:
		if not _is_number(element) or not is_finite(float(element)):
			return false
	return true


static func _normalized_float_array(value: Array) -> Array:
	var normalized: Array = []
	for element: Variant in value:
		normalized.append(float(element))
	return normalized


static func _is_number(value: Variant) -> bool:
	return typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT


static func _is_integral_number(value: Variant, minimum: int, maximum: int) -> bool:
	if not _is_number(value):
		return false
	var number := float(value)
	return is_finite(number) and number >= float(minimum) and number <= float(maximum) \
		and floorf(number) == number


static func _is_uuid(value: Variant) -> bool:
	if typeof(value) != TYPE_STRING or value.length() != 36:
		return false
	for index in value.length():
		var code: int = value.unicode_at(index)
		if index in [8, 13, 18, 23]:
			if code != 45:
				return false
		elif not ((code >= 48 and code <= 57) or (code >= 97 and code <= 102)):
			return false
	return true


static func _is_sha256(value: String) -> bool:
	if value.length() != 64:
		return false
	for index in value.length():
		var code: int = value.unicode_at(index)
		if not ((code >= 48 and code <= 57) or (code >= 97 and code <= 102)):
			return false
	return true


static func _is_dotted_id(value: Variant) -> bool:
	if typeof(value) != TYPE_STRING or value.is_empty() or value.length() > MAX_ID_LENGTH:
		return false
	var segment_length := 0
	var separator_pending := false
	for index in value.length():
		var code: int = value.unicode_at(index)
		if code == 46:
			if segment_length == 0 or separator_pending:
				return false
			segment_length = 0
			separator_pending = false
		elif (code >= 48 and code <= 57) or (code >= 97 and code <= 122):
			segment_length += 1
			separator_pending = false
		elif code == 45 or code == 95:
			if segment_length == 0 or separator_pending:
				return false
			separator_pending = true
		else:
			return false
	return segment_length > 0 and not separator_pending


static func _is_override_name(value: String) -> bool:
	if value.is_empty() or value.length() > 64:
		return false
	for index in value.length():
		var code := value.unicode_at(index)
		if index == 0:
			if code < 97 or code > 122:
				return false
		elif not ((code >= 48 and code <= 57) or (code >= 97 and code <= 122) or code == 95):
			return false
	return true
