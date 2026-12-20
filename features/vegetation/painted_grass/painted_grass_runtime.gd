class_name PaintedGrassRuntime
extends Node3D
## One authored 4 m tile. The record owns coverage and settings; this node is
## a disposable view rebuilt with the same factory for previews and streaming.

const Renderer := preload("res://addons/sh_grass/grass_patch_renderer.gd")
const Settings := preload("res://addons/sh_grass/grass_patch_settings.gd")
const Catalog := preload("res://features/world_loading/authored_world_catalog.gd")
const TILE_SIZE := 4.0
const SUBCELL_SIZE := 0.5
const PATCH_ID := &"tile"

## Shared by all streamed tiles in one world. Sample the runner and breeze
## once per frame even when several cells are loaded.
class Inputs extends RefCounted:
	var impact: RunnerGrassImpact
	var breeze: WoodlandAmbientBreeze
	var _frame := -1
	var _sample: Dictionary = {}
	var wind := Vector2.ZERO
	var strength := 0.0

	func sample() -> Dictionary:
		var frame := Engine.get_process_frames()
		if frame != _frame:
			_frame = frame
			_sample = impact.sample_impact() if is_instance_valid(impact) else {}
			if is_instance_valid(breeze):
				var direction := breeze.get_breeze_vector_world()
				wind = Vector2(direction.x, direction.z)
				strength = breeze.get_effective_strength()
			else:
				wind = Vector2.ZERO
				strength = 0.0
		return _sample

var _renderer: Renderer
var _inputs: Inputs


## Build a cell-local tile. The sampler accepts world XZ and returns height,
## or NAN where there is no terrain. The parent is at the signed cell origin.
static func build_tile(cell: Vector2i, record: Dictionary, sample_height: Callable) -> PaintedGrassRuntime:
	if not valid_record(cell, record) or not sample_height.is_valid():
		return null
	var position_m: Array = record.position_m
	var local := Vector3(float(position_m[0]), float(position_m[1]), float(position_m[2]))
	var world_center := local + Vector3(cell.x * 64.0, 0.0, cell.y * 64.0)
	var tile := PaintedGrassRuntime.new()
	tile.position = local
	tile.set_meta(&"placement_id", str(record.placement_id))
	tile.set_meta(&"asset_id", Catalog.GRASS_PATCH_ID)
	tile._renderer = Renderer.new()
	tile._renderer.name = "Renderer"
	# The renderer's sample grid is in world coordinates, so adjoining tiles
	# share the same seed and grid even across signed cell boundaries.
	tile._renderer.position = -world_center
	tile.add_child(tile._renderer)
	var overrides: Dictionary = record.overrides
	var settings := Settings.new()
	settings.seed = int(overrides.seed)
	settings.density = float(overrides.density)
	settings.responds_to_player_presence = int(overrides.player) == 1
	settings.responds_to_wind = int(overrides.wind) == 1
	settings.blade_scale = 0.90
	var origin := Vector2(world_center.x, world_center.z) - Vector2.ONE * TILE_SIZE * 0.5
	var bounds := Rect2(origin, Vector2.ONE * TILE_SIZE)
	var masks := [int(overrides.mask0), int(overrides.mask1), int(overrides.mask2), int(overrides.mask3)]
	var surface := func(point: Vector2) -> Vector3:
		var subcell := Vector2i(((point - origin) / SUBCELL_SIZE).floor())
		if subcell.x < 0 or subcell.x >= 8 or subcell.y < 0 or subcell.y >= 8:
			return Vector3.INF
		var bit := subcell.y * 8 + subcell.x
		if (int(masks[bit >> 4]) & (1 << (bit & 15))) == 0:
			return Vector3.INF
		var height := float(sample_height.call(point))
		return Vector3(point.x, height, point.y) if is_finite(height) else Vector3.INF
	tile._renderer.configure_patch(PATCH_ID, bounds, settings, surface)
	tile.set_process(false)
	return tile


## Reject malformed or misaligned records before constructing runtime views.
static func valid_record(cell: Vector2i, record: Dictionary) -> bool:
	if not Catalog.is_grass_patch(str(record.get("asset_id", ""))) \
			or str(record.get("placement_id", "")).is_empty() \
			or not record.get("position_m") is Array or record.position_m.size() != 3 \
			or not record.get("rotation_xyzw") is Array or record.rotation_xyzw.size() != 4 \
			or not record.get("overrides") is Dictionary or not is_equal_approx(float(record.get("scale", 0)), 1.0):
		return false
	var p: Array = record.position_m
	var q: Array = record.rotation_xyzw
	for value: Variant in p + q:
		if typeof(value) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(value)):
			return false
	if not is_finite(float(p[1])) or not is_equal_approx(float(q[0]), 0.0) \
			or not is_equal_approx(float(q[1]), 0.0) or not is_equal_approx(float(q[2]), 0.0) \
			or not is_equal_approx(float(q[3]), 1.0):
		return false
	var x := float(p[0])
	var z := float(p[2])
	if not is_finite(x) or not is_finite(z) or x < 2.0 or x > 62.0 or z < 2.0 or z > 62.0 \
			or not is_equal_approx(fposmod(x - 2.0, TILE_SIZE), 0.0) \
			or not is_equal_approx(fposmod(z - 2.0, TILE_SIZE), 0.0):
		return false
	var overrides: Dictionary = record.overrides
	var limits := {"mask0": 65535, "mask1": 65535, "mask2": 65535, "mask3": 65535,
		"seed": 999999999, "density": 64, "player": 1, "wind": 1}
	if overrides.size() != limits.size():
		return false
	var mask := 0
	for key: String in limits:
		if not overrides.has(key) or typeof(overrides[key]) not in [TYPE_INT, TYPE_FLOAT]:
			return false
		var value := float(overrides[key])
		if not is_finite(value) or value != floor(value) or value < (1.0 if key in ["density", "seed"] else 0.0) \
				or value > float(limits[key]):
			return false
		if key.begins_with("mask"):
			mask |= int(value)
	return mask != 0


func bind_inputs(inputs: Inputs) -> void:
	_inputs = inputs
	set_process(inputs != null)


func _process(_delta: float) -> void:
	if _inputs == null or not is_instance_valid(_renderer):
		return
	var impact := _inputs.sample()
	if impact.is_empty():
		_renderer.clear_player_position()
	else:
		_renderer.set_impact_sphere(impact.center, impact.radius, impact.strength)
	_renderer.set_wind(_inputs.wind, _inputs.strength)


## Multiple records may occupy a tile when their subcell masks are disjoint.
static func valid_chunk(cell: Vector2i, chunk: Dictionary) -> bool:
	var occupied: Dictionary = {}
	for record: Dictionary in chunk.get("placements", []):
		if not Catalog.is_grass_patch(str(record.get("asset_id", ""))):
			continue
		if not valid_record(cell, record):
			return false
		var p: Array = record.position_m
		var center := Vector2i(int(p[0]), int(p[2]))
		var masks: Array = occupied.get(center, [0, 0, 0, 0])
		for index in 4:
			var mask := int(record.overrides["mask%d" % index])
			if (int(masks[index]) & mask) != 0:
				return false
			masks[index] = int(masks[index]) | mask
		occupied[center] = masks
	return true


## Bilinear sampling of the portable 64 m, 1 m height lattice. Missing
## neighbours at an outer boundary use the nearest sample in the current cell.
static func sample_height(snapshot: Dictionary, point: Vector2) -> float:
	if not point.is_finite():
		return NAN
	var chunks: Dictionary = snapshot.get("chunks", {})
	var x := floori(point.x)
	var z := floori(point.y)
	var cell := Vector2i(floori(float(x) / 64.0), floori(float(z) / 64.0))
	if not chunks.has(cell):
		return NAN
	var base: Array = chunks[cell].get("height_samples_m", [])
	if base.size() != 4096:
		return NAN
	var a := _lattice_height(chunks, x, z, cell, base)
	var b := _lattice_height(chunks, x + 1, z, cell, base)
	var c := _lattice_height(chunks, x, z + 1, cell, base)
	var d := _lattice_height(chunks, x + 1, z + 1, cell, base)
	return lerpf(lerpf(a, b, point.x - x), lerpf(c, d, point.x - x), point.y - z)


static func _lattice_height(chunks: Dictionary, x: int, z: int, fallback_cell: Vector2i,
		fallback: Array) -> float:
	var cell := Vector2i(floori(float(x) / 64.0), floori(float(z) / 64.0))
	if chunks.has(cell):
		var heights: Array = chunks[cell].get("height_samples_m", [])
		if heights.size() == 4096:
			return float(heights[(z - cell.y * 64) * 64 + x - cell.x * 64])
	var local_x := clampi(x - fallback_cell.x * 64, 0, 63)
	var local_z := clampi(z - fallback_cell.y * 64, 0, 63)
	return float(fallback[local_z * 64 + local_x])
