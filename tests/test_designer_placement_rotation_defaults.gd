extends "res://tests/sandboxed_test.gd"

const Catalog := preload("res://features/world_loading/authored_world_catalog.gd")
const PlacementTool := preload("res://features/world_editor/world_designer_placement_tool.gd")
const PlacementAdapter := preload("res://features/world_editor/placement_world_authoring_adapter.gd")
const PlacementPreview := preload("res://addons/sh_placement/scripts/sh_placement_preview.gd")
const Format := preload("res://addons/sh_world_format/world_format.gd")
const ContextScript := preload("res://addons/sh_world_editor/types/sh_world_editor_tool_context.gd")
const FocusResultScript := preload("res://addons/sh_world_editor/types/sh_world_editor_focus_result.gd")
const PointerIntentScript := preload("res://addons/sh_world_editor/types/sh_world_editor_pointer_intent.gd")

const ASSET_ID := "nature.flower.valley_bellflowers"
const LEVEL_ID := "78100000-0000-4000-8000-000000000001"
const REVISION_ID := "78100000-0000-4000-8000-000000000002"

var _checks := 0
var _failures := 0
var _operations: Array[ShWorldEditorOperation] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var world_root := Node3D.new()
	world_root.name = "PlacementRotationFixture"
	root.add_child(world_root)
	var camera := Camera3D.new()
	world_root.add_child(camera)
	var tool := PlacementTool.new() as WorldDesignerPlacementTool
	tool.operation_requested.connect(_on_operation_requested)
	var context := ContextScript.new(camera, root, Callable(self, "_focus_at"))
	_check(tool.activate(context), "placement tool activates for a world-space rotation check")

	var resolved := Catalog.resolve_asset_scenes([ASSET_ID])
	_check(bool(resolved.get("ok", false)), "random-yaw flower resolves through the trusted catalog")
	if not bool(resolved.get("ok", false)):
		_finish(tool, world_root)
		return
	var packed: PackedScene = resolved.assets[ASSET_ID]
	var yaw := Catalog.default_placement_rotation(ASSET_ID, 173)
	tool.set_placement_preview(world_root, packed)
	tool.set_asset(StringName(ASSET_ID), yaw)
	tool.handle_pointer(_intent(ShWorldEditorPointerIntent.Phase.PRESS, Vector2(8.0, 8.0)))
	var ghost_shell := tool.get("_placement_ghost") as ShPlacementPreview
	var ghost_instance: Node3D = ghost_shell.get("_preview_instance") as Node3D \
		if ghost_shell != null else null
	_check(ghost_instance != null, "catalog selection creates a live placement ghost")
	var ghost_rotation := ghost_instance.global_basis.get_rotation_quaternion().normalized() \
		if ghost_instance != null else Quaternion.IDENTITY
	_check(_rotations_match(ghost_rotation, yaw),
		"ghost orientation includes the selected one-time random yaw")
	tool.handle_pointer(_intent(ShWorldEditorPointerIntent.Phase.RELEASE, Vector2(8.0, 8.0)))
	var preview_operation := _last_placement_preview()
	_check(preview_operation != null and preview_operation.kind == ShPlacementOperation.Kind.PLACE,
		"the placement click submits one typed placement operation")
	if preview_operation == null:
		_finish(tool, world_root)
		return
	_check(_rotations_match(preview_operation.rotation, ghost_rotation),
		"the committed placement operation keeps the preview quaternion")
	tool.request_apply()

	var staged := (PlacementAdapter.new() as PlacementWorldAuthoringAdapter)._new_placement(preview_operation)
	_check(not staged.is_empty() and staged.get("record", {}).get("asset_id", "") == ASSET_ID,
		"the authoring adapter writes the selected asset into its placement record")
	if staged.is_empty():
		_finish(tool, world_root)
		return
	var placement_record: Dictionary = staged.record
	_check(_record_rotation_matches(placement_record, ghost_rotation),
		"the placement record stores the ghost quaternion before saving")
	var chunk := {
		"cell": [staged.cell.x, staged.cell.y],
		"height_samples_m": _flat_height_samples(),
		"placements": [placement_record],
	}
	var chunk_bytes := Format.encode_chunk(chunk)
	_check(not chunk_bytes.is_empty(), "the committed placement encodes in the world chunk")
	if chunk_bytes.is_empty():
		_finish(tool, world_root)
		return
	var hash_context := HashingContext.new()
	_check(hash_context.start(HashingContext.HASH_SHA256) == OK
		and hash_context.update(chunk_bytes) == OK,
		"the committed chunk can be hashed for its revision index")
	var digest := hash_context.finish().hex_encode()
	var chunk_path := "chunks/%s.json" % digest
	var manifest := {
		"format": Format.FORMAT_NAME,
		"schema_version": Format.LEGACY_SCHEMA_VERSION,
		"level_id": LEVEL_ID,
		"revision_id": REVISION_ID,
		"parent_revision_id": null,
		"display_name": "Placement Rotation Fixture",
		"catalog": {
			"id": Catalog.CATALOG_ID,
			"major": Catalog.CATALOG_MAJOR,
			"min_minor": Catalog.CATALOG_MINOR,
		},
		"bounds_cells": {"min": [staged.cell.x, staged.cell.y],
			"max": [staged.cell.x, staged.cell.y]},
		"spawn": {"position_m": [8.0, 0.5, 8.0], "yaw_deg": 0.0},
		"environment": {"preset_id": "environment.woodland"},
		"chunks": [{"cell": [staged.cell.x, staged.cell.y],
			"file": chunk_path, "sha256": digest}],
	}
	var manifest_bytes := Format.encode_manifest(manifest)
	_check(not manifest_bytes.is_empty(), "the committed chunk is indexed in a valid revision")
	var chunk_reader := func(path: String) -> PackedByteArray:
		return chunk_bytes if path == chunk_path else PackedByteArray()
	var reopened := Format.read_level(manifest_bytes, chunk_reader, Catalog.format_catalog())
	_check(reopened.ok, "the saved revision reopens through the game catalog: %s" % reopened.detail)
	if reopened.ok:
		var reopened_chunks: Dictionary = reopened.data.chunks
		var reopened_placements: Array = reopened_chunks[staged.cell].placements
		var reopened_record: Dictionary = reopened_placements[0]
		var reopened_instance := packed.instantiate() as Node3D
		reopened_instance.position = Vector3(reopened_record.position_m[0],
			reopened_record.position_m[1], reopened_record.position_m[2])
		reopened_instance.quaternion = _quaternion_from_record(reopened_record)
		reopened_instance.scale = Vector3.ONE * float(reopened_record.scale)
		world_root.add_child(reopened_instance)
		_check(_rotations_match(reopened_instance.global_basis.get_rotation_quaternion(), ghost_rotation),
			"reopened scene orientation matches the original placement ghost")
		reopened_instance.queue_free()
	_check(_rotations_match(Catalog.default_placement_rotation("scenery.autumn_leaf_bridge"),
		Quaternion.IDENTITY)
		and _rotations_match(Catalog.default_placement_rotation("scenery.lotus_step"),
			Quaternion.IDENTITY),
		"fixed bridge and Lotus Step rotations remain authored and explicit")

	_finish(tool, world_root)


func _finish(tool: WorldDesignerPlacementTool, world_root: Node3D) -> void:
	tool.deactivate()
	world_root.queue_free()
	await process_frame
	print("Designer placement rotation defaults: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _intent(phase: int, position: Vector2) -> ShWorldEditorPointerIntent:
	return PointerIntentScript.new(phase, ShWorldEditorPointerIntent.Source.MOUSE, -1, position)


func _focus_at(_position: Vector2) -> ShWorldEditorFocusResult:
	return FocusResultScript.hit(Vector3(8.0, 0.0, 8.0))


func _last_placement_preview() -> ShPlacementOperation:
	for index in range(_operations.size() - 1, -1, -1):
		var editor_operation := _operations[index]
		if editor_operation.kind == ShWorldEditorOperation.Kind.PREVIEW \
				and editor_operation.payload is ShPlacementOperation:
			return editor_operation.payload as ShPlacementOperation
	return null


func _flat_height_samples() -> Array[float]:
	var samples: Array[float] = []
	samples.resize(Format.HEIGHT_SAMPLE_COUNT)
	samples.fill(0.0)
	return samples


func _record_rotation_matches(record: Dictionary, rotation: Quaternion) -> bool:
	return _rotations_match(_quaternion_from_record(record), rotation)


func _quaternion_from_record(record: Dictionary) -> Quaternion:
	var values: Array = record.get("rotation_xyzw", [])
	if values.size() != 4:
		return Quaternion.IDENTITY
	return Quaternion(float(values[0]), float(values[1]), float(values[2]),
		float(values[3])).normalized()


func _rotations_match(left: Quaternion, right: Quaternion) -> bool:
	return absf(absf(left.normalized().dot(right.normalized())) - 1.0) < 0.00001


func _on_operation_requested(operation: ShWorldEditorOperation) -> void:
	_operations.append(operation)


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if condition:
		print("[PASS] ", message)
	else:
		_failures += 1
		printerr("[FAIL] ", message)
