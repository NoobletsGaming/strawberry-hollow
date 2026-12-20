extends "res://tests/sandboxed_test.gd"

const Brush := preload("res://addons/sh_terrain/brush.gd")

var _failed := false
var _checks := 0


func _initialize() -> void:
	_run()


func _run() -> void:
	var baseline := _snapshot()
	var stroke := Brush.build_patch(baseline, baseline, Brush.RAISE,
		[Vector3(-1.0, 0.0, -1.0), Vector3(1.0, 0.0, 1.0)], {
			"radius_m": 2.0,
			"strength": 1.0,
			"height_rate_m_per_m": 0.2,
			"soft_edge": true,
		})
	_check(stroke.ok and stroke.data.changed_chunks.size() == 4,
		"one continuous raise stroke writes all four signed cells around the origin")
	_check(baseline.chunks[Vector2i(-1, -1)].height_samples_m[4095] == 0.0,
		"brush preview leaves the input snapshot untouched")
	var smoothing := _snapshot()
	var raised_center: Dictionary = smoothing.chunks[Vector2i(0, 0)].duplicate(true)
	raised_center.height_samples_m[0] = 9.0
	smoothing.chunks[Vector2i(0, 0)] = raised_center
	var smooth_patch := Brush.build_patch(smoothing, baseline, Brush.SMOOTH,
		[Vector3.ZERO], {"radius_m": 0.5, "strength": 1.0, "soft_edge": false})
	var read_cells: Array = smooth_patch.data.read_cells
	_check(smooth_patch.ok and smooth_patch.data.changed_chunks.has(Vector2i(0, 0))
		and read_cells.has(Vector2i(-1, 0)) and read_cells.has(Vector2i(0, -1)),
		"smooth reads neighbouring samples across signed cell seams")
	var painted := Brush.build_patch(baseline, baseline, Brush.PAINT,
		[Vector3(0.0, 0.0, 0.0)], {
			"radius_m": 2.0,
			"strength": 1.0,
			"soft_edge": false,
			"texture_id": 4,
			"allowed_texture_ids": [0, 1, 2, 3, 4],
		})
	_check(painted.ok and painted.data.changed_chunks.size() == 4,
		"paint crosses the four-cell corner and includes Interactive Meadow slot 4")
	var painted_snapshot := baseline.duplicate(false)
	var painted_chunks: Dictionary = baseline.chunks.duplicate(false)
	for cell: Vector2i in painted.data.changed_chunks:
		painted_chunks[cell] = painted.data.changed_chunks[cell]
	painted_snapshot["chunks"] = painted_chunks
	var material_sample := Brush.sample_control(painted_snapshot, baseline, Vector2.ZERO)
	_check(material_sample.ok and _base_id(int(material_sample.data.control_u32)) == 4,
		"packed material sample reports the selected palette texture")
	var restored_material := Brush.build_patch(painted_snapshot, baseline,
		Brush.RESTORE_MATERIAL, [Vector3.ZERO], {
			"radius_m": 2.0,
			"strength": 1.0,
			"soft_edge": false,
		})
	_check(restored_material.ok and restored_material.data.changed_chunks.size() == 4,
		"material restore returns every touched cell to its independent baseline")
	for cell: Vector2i in restored_material.data.changed_chunks:
		_check(not restored_material.data.changed_chunks[cell].has("control_samples_u32"),
			"baseline-equal control maps use seed inheritance")
	var modified := _snapshot()
	var modified_chunk: Dictionary = modified.chunks[Vector2i(-1, -1)].duplicate(true)
	modified_chunk.height_samples_m[4095] = 6.0
	modified.chunks[Vector2i(-1, -1)] = modified_chunk
	modified_chunk = modified.chunks[Vector2i(-1, -1)].duplicate(true)
	modified_chunk.control_samples_u32 = _controls(0x21000000)
	modified.chunks[Vector2i(-1, -1)] = modified_chunk
	var restore_height := Brush.build_patch(modified, baseline,
		Brush.RESTORE_HEIGHT, [Vector3(-1.0, 0.0, -1.0)], {
			"radius_m": 0.5,
			"strength": 1.0,
			"soft_edge": false,
		})
	var restored_chunk: Dictionary = restore_height.data.changed_chunks.get(Vector2i(-1, -1), {})
	_check(restore_height.ok and restored_chunk.height_samples_m[4095] == 0.0
		and restored_chunk.control_samples_u32[4095] == 0x21000000,
		"height restore leaves authored material paint intact")
	var sample := Brush.sample_height(modified, Vector2(-0.5, -0.5))
	_check(sample.ok and is_equal_approx(float(sample.data.height_m), 1.5),
		"sampled height interpolates over the shared negative-side cell seam")
	var high_word := 0xF8000001
	var mixed := Brush.mix_control_words(high_word, 0x07C00000, 0.5)
	_check((mixed & 0x1) == 1 and _base_id(mixed) == 31,
		"control mixing preserves the high base bits and auto-texture flag")
	var denied_texture := Brush.build_patch(baseline, baseline, Brush.PAINT,
		[Vector3.ZERO], {"radius_m": 2.0, "strength": 1.0, "texture_id": 5,
			"allowed_texture_ids": [0, 1, 2, 3, 4]})
	_check(not denied_texture.ok and denied_texture.code == &"texture_not_allowed",
		"game policy rejects unregistered texture slots before returning a patch")
	var too_wide := Brush.build_patch(baseline, baseline, Brush.PAINT,
		[Vector3.ZERO], {"radius_m": 65.0, "strength": 1.0, "texture_id": 4,
			"allowed_texture_ids": [0, 1, 2, 3, 4]})
	_check(not too_wide.ok and too_wide.code == &"invalid_settings",
		"brush size remains bounded to a reviewable world-space footprint")
	var extreme := Brush.build_patch(baseline, baseline, Brush.RAISE,
		[Vector3(1.0e30, 0.0, -1.0e30)], {"radius_m": 6.0, "strength": 1.0})
	_check(not extreme.ok and extreme.code == &"path_outside_world",
		"extreme finite world coordinates are rejected before integer conversion")
	var long_path: Array[Vector3] = []
	for index in 130:
		long_path.append(Vector3(0.0 if index % 2 == 0 else 63.0, 0.0, 0.0))
	var excessive := Brush.build_patch(baseline, baseline, Brush.RAISE, long_path,
		{"radius_m": 1.0, "strength": 1.0})
	_check(not excessive.ok and excessive.code == &"stroke_too_long",
		"long zigzag paths are rejected before resampling or cell scans")
	print("=== SH_TERRAIN_BRUSH: %d checks, %s ===" % [_checks, "FAILED" if _failed else "passed"])
	quit(1 if _failed else 0)


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failed = true
		printerr("FAIL: " + message)


func _snapshot() -> Dictionary:
	var chunks: Dictionary = {}
	for cell in [Vector2i(-1, -1), Vector2i(-1, 0), Vector2i(0, -1), Vector2i(0, 0)]:
		var heights: Array[float] = []
		heights.resize(4096)
		heights.fill(0.0)
		chunks[cell] = {"cell": [cell.x, cell.y], "height_samples_m": heights, "placements": []}
	return {"manifest": {"bounds_cells": {"min": [-1, -1], "max": [0, 0]}}, "chunks": chunks}


func _controls(value: int) -> Array[int]:
	var controls: Array[int] = []
	controls.resize(4096)
	controls.fill(0)
	controls[4095] = value
	return controls


func _base_id(word: int) -> int:
	return (word >> 27) & 0x1F
