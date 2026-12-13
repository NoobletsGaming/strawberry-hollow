extends RefCounted

## Bounded `/author` commands for the active authored world. Every write is
## converted to a registered typed intent and committed by WorldDesignerHost.

const ResultScript := preload("res://addons/sh_console/types/sh_console_result.gd")
const PlacementOperation := preload("res://addons/sh_placement/types/sh_placement_operation.gd")
const TerrainStrokeIntent := preload("res://features/terrain/authoring/terrain_stroke_intent.gd")
const TerrainBrush := preload("res://addons/sh_terrain/brush.gd")
const WorldCatalog := preload("res://features/world_loading/authored_world_catalog.gd")
const WorldFormat := preload("res://addons/sh_world_format/world_format.gd")

const MAX_CATALOG_RESULTS := 16
const MAX_CELL_PLACEMENTS := 24
const MAX_FILTER_LENGTH := 40
const MAX_TERRAIN_RADIUS_M := 16.0
const MAX_AFFECTED_CELLS := 16

var _host: Node
var _pending_asset_id := ""
var _pending_existing_ids: Dictionary = {}


func bind(host: Node) -> void:
	_host = host


func execute(arguments: PackedStringArray) -> ShConsoleResult:
	if not is_instance_valid(_host) or arguments.is_empty():
		return ResultScript.failure(_usage())
	var permission: Variant = _host.call("authoring_console_permission", arguments)
	if not permission is ShConsolePermissionResult or not permission.allowed:
		return ResultScript.failure(str(permission.reason) if permission is ShConsolePermissionResult
			else "The authored-world command permission check is unavailable.")
	match arguments[0]:
		"catalog":
			return _catalog(arguments)
		"cell":
			return _cell(arguments)
		"position":
			return _position(arguments)
		"dry-run":
			return await _dry_run(arguments)
		"apply":
			return await _apply(arguments)
		"cancel":
			return _cancel(arguments)
	return ResultScript.failure(_usage())


func _catalog(arguments: PackedStringArray) -> ShConsoleResult:
	if arguments.size() > 2 or (arguments.size() == 2 and arguments[1].length() > MAX_FILTER_LENGTH):
		return ResultScript.failure("Usage: /author catalog [filter up to %d characters]" % MAX_FILTER_LENGTH)
	var filter_text := arguments[1].to_lower() if arguments.size() == 2 else ""
	var matches: Array[String] = []
	var total_matches := 0
	for item: Dictionary in WorldCatalog.placement_items():
		var asset_id := str(item.get("asset_id", ""))
		var display_name := str(item.get("name", ""))
		if not filter_text.is_empty() and not asset_id.to_lower().contains(filter_text) \
				and not display_name.to_lower().contains(filter_text):
			continue
		total_matches += 1
		if matches.size() < MAX_CATALOG_RESULTS:
			matches.append("%s — %s" % [asset_id, display_name])
	if matches.is_empty():
		return ResultScript.success("No catalog entries matched the filter.")
	var suffix := ""
	if total_matches > matches.size():
		suffix = "\nShowing %d of %d. Add a filter to narrow the catalog." % [matches.size(), total_matches]
	return ResultScript.success("Designer catalog:\n%s%s" % ["\n".join(matches), suffix])


func _cell(arguments: PackedStringArray) -> ShConsoleResult:
	if arguments.size() != 3:
		return ResultScript.failure("Usage: /author cell <signed_cell_x> <signed_cell_z>")
	var x := _parse_integer(arguments[1])
	var z := _parse_integer(arguments[2])
	if not x.ok or not z.ok or abs(x.value) > WorldFormat.MAX_CELL_COORDINATE \
			or abs(z.value) > WorldFormat.MAX_CELL_COORDINATE:
		return ResultScript.failure("Cell coordinates must be signed integers within the world limit.")
	return _describe_cell(Vector2i(x.value, z.value))


func _position(arguments: PackedStringArray) -> ShConsoleResult:
	if arguments.size() != 3:
		return ResultScript.failure("Usage: /author position <world_x> <world_z>")
	var x := _parse_number(arguments[1])
	var z := _parse_number(arguments[2])
	if not x.ok or not z.ok or absf(x.value) > WorldFormat.MAX_POSITION_METERS \
			or absf(z.value) > WorldFormat.MAX_POSITION_METERS:
		return ResultScript.failure("Position coordinates must be finite and within the world limit.")
	var world_position := Vector3(x.value, 0.0, z.value)
	var cell := WorldFormat.cell_for_position(world_position)
	var local := WorldFormat.local_for_position(world_position)
	var result := _describe_cell(cell)
	if not result.succeeded:
		return result
	return ResultScript.success("World position (%.2f, %.2f) maps to cell (%d, %d), local (%.2f, %.2f).\n%s" % [
		x.value, z.value, cell.x, cell.y, local.x, local.z, result.message])


func _describe_cell(cell: Vector2i) -> ShConsoleResult:
	var snapshot: Dictionary = _host.call("authoring_console_snapshot")
	var chunks: Variant = snapshot.get("chunks", {})
	if not chunks is Dictionary or not chunks.has(cell):
		return ResultScript.success("Cell (%d, %d) is outside this authored world's indexed area." % [cell.x, cell.y])
	var chunk: Variant = chunks[cell]
	if not chunk is Dictionary:
		return ResultScript.failure("The indexed cell record is unavailable.")
	var placements: Variant = chunk.get("placements", [])
	if not placements is Array:
		return ResultScript.failure("The indexed placement records are unavailable.")
	var lines: Array[String] = []
	var total: int = placements.size()
	for index in mini(total, MAX_CELL_PLACEMENTS):
		var placement: Variant = placements[index]
		if not placement is Dictionary:
			continue
		var position: Array = placement.get("position_m", [])
		var world_position := Vector3.ZERO
		if position.size() == 3:
			world_position = WorldFormat.world_for_position(cell, Vector3(
				float(position[0]), float(position[1]), float(position[2])))
		lines.append("%s %s at (%.2f, %.2f, %.2f)" % [
			str(placement.get("placement_id", "")),
			str(placement.get("asset_id", "")),
			world_position.x, world_position.y, world_position.z])
	var terrain_flags: Array[String] = []
	if chunk.has("height_samples_m"):
		terrain_flags.append("height")
	if chunk.has("control_samples_u32"):
		terrain_flags.append("material")
	if chunk.has("water_volume_samples_m3"):
		terrain_flags.append("water")
	var summary := "Cell (%d, %d): %d placement(s), terrain layers: %s" % [
		cell.x, cell.y, total, ", ".join(terrain_flags) if not terrain_flags.is_empty() else "none"]
	if lines.is_empty():
		return ResultScript.success(summary)
	var truncated := "\nShowing %d of %d placements." % [lines.size(), total] if total > lines.size() else ""
	return ResultScript.success("%s\n%s%s" % [summary, "\n".join(lines), truncated])


func _dry_run(arguments: PackedStringArray) -> ShConsoleResult:
	if arguments.size() < 2:
		return ResultScript.failure(_usage())
	var intent: Variant
	var footprint_detail := ""
	var asset_id := ""
	match arguments[1]:
		"place":
			var parsed := _placement_intent(arguments)
			if not parsed.ok:
				return ResultScript.failure(parsed.error)
			intent = parsed.intent
			asset_id = str(parsed.asset_id)
			footprint_detail = str(parsed.footprint)
		"terrain":
			var parsed := _terrain_intent(arguments)
			if not parsed.ok:
				return ResultScript.failure(parsed.error)
			intent = parsed.intent
			footprint_detail = str(parsed.footprint)
		_:
			return ResultScript.failure(_usage())
	var before: Dictionary = _host.call("authoring_console_snapshot")
	var before_ids: Dictionary = _placement_ids(before)
	var prepared: Variant = await _host.call("prepare_authoring_command", intent)
	if not prepared is WorldDesignerEditResult or not prepared.succeeded:
		return ResultScript.failure(_result_message(prepared))
	if prepared.affected_cells.size() > MAX_AFFECTED_CELLS:
		_host.call("cancel_authoring_command", prepared.token)
		return ResultScript.failure("The edit exceeds the %d-cell command footprint limit." % MAX_AFFECTED_CELLS)
	_pending_asset_id = asset_id
	_pending_existing_ids = before_ids
	var affected := _format_cells(prepared.affected_cells)
	return ResultScript.success("Dry run token=%d; %s; writes cells %s." % [
		prepared.token, footprint_detail, affected])


func _apply(arguments: PackedStringArray) -> ShConsoleResult:
	if arguments.size() != 2:
		return ResultScript.failure("Usage: /author apply <preview_token>")
	var token := _parse_integer(arguments[1])
	if not token.ok or token.value < 0:
		return ResultScript.failure("Preview token must be a non-negative integer.")
	var applied: Variant = await _host.call("apply_authoring_command", token.value)
	if not applied is WorldDesignerEditResult or not applied.succeeded:
		_clear_pending_identity()
		return ResultScript.failure(_result_message(applied))
	var message := "Applied receipt %d; changed cells %s." % [
		applied.receipt_id, _format_cells(applied.affected_cells)]
	if not _pending_asset_id.is_empty():
		var after: Dictionary = _host.call("authoring_console_snapshot")
		var placement_id := _new_placement_id(after, _pending_asset_id, _pending_existing_ids)
		if not placement_id.is_empty():
			message += " Placement ID %s." % placement_id
	_clear_pending_identity()
	return ResultScript.success(message)


func _cancel(arguments: PackedStringArray) -> ShConsoleResult:
	if arguments.size() != 2:
		return ResultScript.failure("Usage: /author cancel <preview_token>")
	var token := _parse_integer(arguments[1])
	if not token.ok or token.value < 0:
		return ResultScript.failure("Preview token must be a non-negative integer.")
	var result: Variant = _host.call("cancel_authoring_command", token.value)
	if not result is WorldDesignerEditResult or not result.succeeded:
		return ResultScript.failure(_result_message(result))
	_clear_pending_identity()
	return ResultScript.success("Cancelled authoring preview %d." % token.value)


func _placement_intent(arguments: PackedStringArray) -> Dictionary:
	if arguments.size() not in [6, 7]:
		return {"ok": false, "error": "Usage: /author dry-run place <asset_id> <x> <y> <z> [yaw_degrees]"}
	var asset_id := arguments[2]
	var definition := WorldCatalog.asset_definition(asset_id)
	var catalog_entry_exists := false
	for item: Dictionary in WorldCatalog.placement_items():
		if str(item.get("asset_id", "")) == asset_id:
			catalog_entry_exists = true
			break
	if definition.is_empty() or not catalog_entry_exists:
		return {"ok": false, "error": "Asset is not in the trusted Designer placement catalog."}
	var x := _parse_number(arguments[3])
	var y := _parse_number(arguments[4])
	var z := _parse_number(arguments[5])
	var yaw := _parse_number(arguments[6]) if arguments.size() == 7 else {"ok": true, "value": 0.0}
	if not x.ok or not y.ok or not z.ok or not yaw.ok:
		return {"ok": false, "error": "Placement coordinates and yaw must be finite numbers."}
	if absf(x.value) > WorldFormat.MAX_POSITION_METERS \
			or absf(y.value) > WorldFormat.MAX_POSITION_METERS \
			or absf(z.value) > WorldFormat.MAX_POSITION_METERS \
			or absf(yaw.value) > 36000.0:
		return {"ok": false, "error": "Placement coordinates or yaw exceed the command limit."}
	var rotation := Quaternion(Vector3.UP, deg_to_rad(yaw.value))
	var position := Vector3(x.value, y.value, z.value)
	var intent := PlacementOperation.place(StringName(asset_id), position, rotation)
	var footprint := WorldCatalog.footprint_local_bounds({"asset_id": asset_id, "overrides": {}})
	if not footprint.size.is_finite() or footprint.size.x <= 0.0 \
			or footprint.size.y <= 0.0 or footprint.size.z <= 0.0:
		return {"ok": false, "error": "The trusted asset footprint is unavailable."}
	var bounds := _rotated_xz_bounds(footprint, position, rotation)
	var cells := _cells_for_bounds(bounds)
	if cells.size() > MAX_AFFECTED_CELLS:
		return {"ok": false, "error": "The trusted asset footprint exceeds the %d-cell command limit." % MAX_AFFECTED_CELLS}
	return {"ok": true, "intent": intent, "asset_id": asset_id,
		"footprint": "asset=%s footprint=%.2f×%.2f×%.2fm bounds_xz=(%.2f, %.2f)-(%.2f, %.2f)m cells=%s" % [
		asset_id, footprint.size.x, footprint.size.y, footprint.size.z,
		bounds.position.x, bounds.position.z, bounds.end.x, bounds.end.z, _format_cells(cells)]}


func _terrain_intent(arguments: PackedStringArray) -> Dictionary:
	if arguments.size() != 7:
		return {"ok": false, "error": "Usage: /author dry-run terrain <raise|lower|smooth> <x> <z> <radius_m> <strength>"}
	var operation := StringName(arguments[2])
	if operation not in [TerrainBrush.RAISE, TerrainBrush.LOWER, TerrainBrush.SMOOTH]:
		return {"ok": false, "error": "Terrain command supports raise, lower, or smooth."}
	var x := _parse_number(arguments[3])
	var z := _parse_number(arguments[4])
	var radius := _parse_number(arguments[5])
	var strength := _parse_number(arguments[6])
	if not x.ok or not z.ok or not radius.ok or not strength.ok:
		return {"ok": false, "error": "Terrain coordinates, radius and strength must be finite numbers."}
	if absf(x.value) > WorldFormat.MAX_POSITION_METERS \
			or absf(z.value) > WorldFormat.MAX_POSITION_METERS \
			or radius.value < 1.0 or radius.value > MAX_TERRAIN_RADIUS_M \
			or strength.value < 0.05 or strength.value > 1.0:
		return {"ok": false, "error": "Terrain radius must be 1–%.0f m and strength 0.05–1." % MAX_TERRAIN_RADIUS_M}
	var settings := {"radius_m": radius.value, "strength": strength.value,
		"soft_edge": true, "height_rate_m_per_m": 0.2}
	var intent := TerrainStrokeIntent.new(operation,
		[Vector3(x.value, 0.0, z.value)], settings)
	var bounds := AABB(Vector3(x.value - radius.value, 0.0, z.value - radius.value),
		Vector3(radius.value * 2.0, 0.0, radius.value * 2.0))
	var cells := _cells_for_bounds(bounds)
	if cells.size() > MAX_AFFECTED_CELLS:
		return {"ok": false, "error": "The terrain brush exceeds the %d-cell command limit." % MAX_AFFECTED_CELLS}
	return {"ok": true, "intent": intent, "footprint": "%s brush at (%.2f, %.2f), radius %.2f m, strength %.2f, candidate cells=%s" % [
		String(operation), x.value, z.value, radius.value, strength.value, _format_cells(cells)]}


func _rotated_xz_bounds(local_bounds: AABB, anchor: Vector3, rotation: Quaternion) -> AABB:
	var minimum := Vector3(INF, INF, INF)
	var maximum := Vector3(-INF, -INF, -INF)
	for x_sign in [0.0, 1.0]:
		for y_sign in [0.0, 1.0]:
			for z_sign in [0.0, 1.0]:
				var corner := local_bounds.position + Vector3(
					local_bounds.size.x * x_sign,
					local_bounds.size.y * y_sign,
					local_bounds.size.z * z_sign)
				var point := anchor + rotation * corner
				minimum = minimum.min(point)
				maximum = maximum.max(point)
	return AABB(minimum, maximum - minimum)


func _cells_for_bounds(bounds: AABB) -> Array[Vector2i]:
	var minimum := WorldFormat.cell_for_position(bounds.position)
	var maximum := WorldFormat.cell_for_position(Vector3(
		bounds.end.x - 0.000001, 0.0, bounds.end.z - 0.000001))
	var result: Array[Vector2i] = []
	for z in range(minimum.y, maximum.y + 1):
		for x in range(minimum.x, maximum.x + 1):
			result.append(Vector2i(x, z))
	return result


func _format_cells(cells: Array) -> String:
	var formatted: Array[String] = []
	for cell_value: Variant in cells:
		if cell_value is Vector2i:
			formatted.append("(%d,%d)" % [cell_value.x, cell_value.y])
	return "[" + ", ".join(formatted) + "]"


func _placement_ids(snapshot: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	var chunks: Variant = snapshot.get("chunks", {})
	if not chunks is Dictionary:
		return result
	for chunk_value: Variant in chunks.values():
		if not chunk_value is Dictionary:
			continue
		for placement_value: Variant in chunk_value.get("placements", []):
			if placement_value is Dictionary:
				result[str(placement_value.get("placement_id", ""))] = true
	return result


func _new_placement_id(snapshot: Dictionary, asset_id: String, existing_ids: Dictionary) -> String:
	var chunks: Variant = snapshot.get("chunks", {})
	if not chunks is Dictionary:
		return ""
	var candidates: Array[String] = []
	for chunk_value: Variant in chunks.values():
		if not chunk_value is Dictionary:
			continue
		for placement_value: Variant in chunk_value.get("placements", []):
			if not placement_value is Dictionary:
				continue
			var placement: Dictionary = placement_value
			var placement_id := str(placement.get("placement_id", ""))
			if str(placement.get("asset_id", "")) == asset_id and not existing_ids.has(placement_id):
				candidates.append(placement_id)
	candidates.sort()
	return candidates[0] if not candidates.is_empty() else ""


func _parse_integer(value: String) -> Dictionary:
	if not value.is_valid_int():
		return {"ok": false}
	return {"ok": true, "value": int(value)}


func _parse_number(value: String) -> Dictionary:
	if not value.is_valid_float():
		return {"ok": false}
	var number := float(value)
	return {"ok": is_finite(number), "value": number}


func _result_message(result: Variant) -> String:
	if result is WorldDesignerEditResult:
		return result.message if not result.message.is_empty() else "Authoring command failed: %s." % result.code
	return "The authoring command returned an invalid result."


func _clear_pending_identity() -> void:
	_pending_asset_id = ""
	_pending_existing_ids.clear()


func _usage() -> String:
	return "Usage: /author catalog [filter] | cell <signed_x> <signed_z> | position <world_x> <world_z> | dry-run place <asset_id> <x> <y> <z> [yaw] | dry-run terrain <raise|lower|smooth> <x> <z> <radius> <strength> | apply <token> | cancel <token>"
