extends "res://tests/sandboxed_test.gd"

const Adapter := preload("res://addons/sh_terrain/terrain3d_adapter.gd")

class FakeRegion:
	extends Resource
	var cell := Vector2i.ZERO
	var payload: Dictionary = {}
	var fail_on_add := false


class FakeData:
	extends RefCounted
	var regions: Dictionary = {}
	var remove_count := 0
	var add_count := 0
	var update_count := 0
	var height_range_count := 0

	func get_region(cell: Vector2i) -> Resource:
		return regions.get(cell)

	func remove_regionl(cell: Vector2i, _update: bool = true) -> void:
		remove_count += 1
		regions.erase(cell)

	func add_region(region: FakeRegion, _update: bool = true) -> int:
		add_count += 1
		if region.fail_on_add:
			return ERR_CANT_CREATE
		regions[region.cell] = region
		return OK

	func update_maps() -> void:
		update_count += 1

	func calc_height_range(_recursive: bool = false) -> void:
		height_range_count += 1


class FakeCollision:
	extends RefCounted
	var destroy_count := 0
	var build_count := 0

	func destroy() -> void:
		destroy_count += 1

	func build() -> void:
		build_count += 1


class FakeTerrain:
	extends Node
	var data := FakeData.new()
	var collision := FakeCollision.new()

var _failed := false
var _checks := 0


func _initialize() -> void:
	var samples: Array[int] = []
	samples.resize(4096)
	samples.fill(0)
	samples[0] = 0xF8000001
	samples[1] = 0x07C00000
	samples[2] = 0xAB123456
	var image := Adapter.control_image_from_samples(samples)
	_check(image != null and image.get_format() == Image.FORMAT_RF,
		"control words produce a Terrain3D RF map")
	if image != null:
		var bytes := image.get_data()
		_check(bytes.size() == 4096 * 4 and bytes.decode_u32(0) == 0xF8000001
			and bytes.decode_u32(4) == 0x07C00000 and bytes.decode_u32(8) == 0xAB123456,
			"raw image bytes preserve uint32 texture and blend bits exactly")
		var decoded := Adapter.control_samples_from_image(image)
		_check(decoded == samples, "RF image round trips all packed control words")
	var wrong_count := Adapter.control_image_from_samples([1, 2, 3])
	_check(wrong_count == null, "adapter rejects incomplete 64 by 64 control maps")
	var invalid: Array = []
	invalid.resize(4096)
	invalid.fill(0)
	invalid[2] = 1.5
	_check(Adapter.control_image_from_samples(invalid) == null,
		"adapter rejects fractional control words")
	_check(_stage_is_side_effect_free(), "region staging does not change live terrain or collision")
	_check(_commit_rolls_back_partial_failure(), "failed commit restores exact prior regions")
	print("=== SH_TERRAIN_ADAPTER: %d checks, %s ===" % [_checks, "FAILED" if _failed else "passed"])
	quit(1 if _failed else 0)


func _stage_is_side_effect_free() -> bool:
	var terrain := FakeTerrain.new()
	var cell := Vector2i(-1, 0)
	var original := FakeRegion.new()
	original.cell = cell
	original.payload = {"height": 0.0}
	terrain.data.regions[cell] = original
	var before := {"chunks": {cell: {"cell": [-1, 0]}}}
	var after := {"chunks": {cell: {"cell": [-1, 0], "height": 1.0}}}
	var lease := Adapter.stage_patch(terrain, before, after, [cell],
		Callable(self, "_make_region"))
	var unchanged := not lease.is_empty() and terrain.data.get_region(cell) == original \
		and terrain.data.remove_count == 0 and terrain.data.add_count == 0 \
		and terrain.data.update_count == 0 and terrain.collision.destroy_count == 0 \
		and terrain.collision.build_count == 0
	if lease.is_empty():
		terrain.free()
		return false
	Adapter.rollback_patch(lease)
	terrain.free()
	return unchanged


func _commit_rolls_back_partial_failure() -> bool:
	var terrain := FakeTerrain.new()
	var first := Vector2i(0, 0)
	var second := Vector2i(1, 0)
	var before_first := FakeRegion.new()
	before_first.cell = first
	var before_second := FakeRegion.new()
	before_second.cell = second
	terrain.data.regions[first] = before_first
	terrain.data.regions[second] = before_second
	var before := {"chunks": {first: {"cell": [0, 0]}, second: {"cell": [1, 0]}}}
	var after := {"chunks": {first: {"cell": [0, 0]},
		second: {"cell": [1, 0], "fail_add": true}}}
	var lease := Adapter.stage_patch(terrain, before, after, [second, first],
		Callable(self, "_make_region"))
	if lease.is_empty():
		terrain.free()
		return false
	var committed := Adapter.commit_patch(lease)
	var restored := terrain.data.get_region(first) == before_first \
		and terrain.data.get_region(second) == before_second
	terrain.free()
	return not committed and restored


func _make_region(cell: Vector2i, chunk: Dictionary, _template: Resource) -> Resource:
	var region := FakeRegion.new()
	region.cell = cell
	region.payload = chunk.duplicate(true)
	region.fail_on_add = bool(chunk.get("fail_add", false))
	return region


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failed = true
		printerr("FAIL: " + message)
