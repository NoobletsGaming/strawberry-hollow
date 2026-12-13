extends RefCounted
## Minimal codec fixture for the revision-store boundary tests only.

func encode_manifest(record: Dictionary) -> PackedByteArray:
	return JSON.stringify(record).to_utf8_buffer()


func encode_chunk(record: Dictionary) -> PackedByteArray:
	return JSON.stringify(record).to_utf8_buffer()


func read_manifest(bytes: PackedByteArray) -> Dictionary:
	var parsed: Variant = JSON.parse_string(bytes.get_string_from_utf8())
	if not parsed is Dictionary:
		return _failure(&"invalid_manifest", "Manifest JSON is malformed.")
	if int(parsed.get("schema_version", -1)) != 1:
		return _failure(&"unsupported_schema", "Fixture codec supports schema 1 only.")
	return _success({"manifest": parsed})


func read_level(bytes: PackedByteArray, read_chunk: Callable, catalog: Dictionary) -> Dictionary:
	var parsed := read_manifest(bytes)
	if not parsed.ok:
		return parsed
	var manifest: Dictionary = parsed.data.manifest
	var required_catalog: Dictionary = manifest.get("catalog", {})
	if str(required_catalog.get("id", "")) != str(catalog.get("id", "")) \
			or int(required_catalog.get("major", -1)) != int(catalog.get("major", -2)) \
			or int(catalog.get("minor", -1)) < int(required_catalog.get("min_minor", -2)):
		return _failure(&"catalog_incompatible", "Fixture catalog is incompatible.")
	var chunks: Dictionary = {}
	var placement_ids: Dictionary = {}
	for reference: Dictionary in manifest.get("chunks", []):
		var cell_pair: Array = reference.get("cell", [])
		if cell_pair.size() != 2:
			return _failure(&"invalid_manifest", "Chunk cell is malformed.")
		var cell := Vector2i(int(cell_pair[0]), int(cell_pair[1]))
		var chunk_path := str(reference.get("file", ""))
		var chunk_bytes: Variant = read_chunk.call(chunk_path)
		if not chunk_bytes is PackedByteArray or chunk_bytes.is_empty():
			return _failure(&"chunk_unavailable", "Chunk bytes are unavailable.")
		if _sha256(chunk_bytes) != str(reference.get("sha256", "")):
			return _failure(&"chunk_hash_mismatch", "Chunk digest is wrong.")
		var chunk: Variant = JSON.parse_string(chunk_bytes.get_string_from_utf8())
		if not chunk is Dictionary:
			return _failure(&"invalid_chunk", "Chunk record is malformed.")
		var chunk_cell: Variant = chunk.get("cell", [])
		if not chunk_cell is Array or chunk_cell.size() != 2 \
				or int(chunk_cell[0]) != cell.x or int(chunk_cell[1]) != cell.y:
			return _failure(&"invalid_chunk", "Chunk cell does not match its index.")
		for placement: Dictionary in chunk.get("placements", []):
			var placement_id := str(placement.get("placement_id", ""))
			if placement_id.is_empty() or placement_ids.has(placement_id):
				return _failure(&"duplicate_placement_id", "Placement IDs must be unique across cells.")
			placement_ids[placement_id] = true
		chunks[cell] = chunk
	return _success({"manifest": manifest, "chunks": chunks})


func _sha256(bytes: PackedByteArray) -> String:
	var hashing := HashingContext.new()
	hashing.start(HashingContext.HASH_SHA256)
	hashing.update(bytes)
	return hashing.finish().hex_encode()


func _success(data: Dictionary) -> Dictionary:
	return {"ok": true, "code": &"ok", "detail": "", "data": data}


func _failure(code: StringName, detail: String) -> Dictionary:
	return {"ok": false, "code": code, "detail": detail, "data": {}}
