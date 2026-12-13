class_name AuthoredTerrainWaterRuntime
extends Node3D
## Owns the persistent authored-water view and its transaction-safe staging.

const WaterModelScript := preload("res://addons/sh_water/water_model.gd")
const WaterBodyScript := preload("res://features/water/authoring/authored_terrain_water_body.gd")

var _body: AuthoredTerrainWaterBody3D
var _surface_map: Dictionary = {"cells": {}, "sample_count": 0}


func _ready() -> void:
	_body = WaterBodyScript.new() as AuthoredTerrainWaterBody3D
	if _body == null:
		return
	_body.name = "WaterBody3D"
	add_child(_body)


func body() -> AuthoredTerrainWaterBody3D:
	return _body


func configure_snapshot(snapshot: Dictionary) -> bool:
	var built := WaterModelScript.build_surface_map(snapshot)
	if not built.ok or not is_instance_valid(_body):
		return false
	if not _body.set_surface_map(built.data.surface_map):
		return false
	_surface_map = built.data.surface_map
	return true


func sample_surface(world_xz: Vector2) -> WaterModelScript.Result:
	return WaterModelScript.sample_surface_from_map(_surface_map, world_xz)


func surface_map() -> Dictionary:
	return _surface_map


## Stage only changed cell views. No live body or mesh child is modified until
## commit_patch runs inside AuthoredWorldRoot's synchronous handoff.
func stage_patch(snapshot: Dictionary,
		changed_cells: Array[Vector2i]) -> Dictionary:
	if not is_instance_valid(_body):
		return {}
	var updated := WaterModelScript.update_surface_map(_surface_map,
		snapshot, changed_cells)
	if not updated.ok:
		return {}
	var body_lease := _body.stage_surface_map(updated.data.surface_map,
		changed_cells)
	if body_lease.is_empty():
		return {}
	return {"before_map": _surface_map,
		"after_map": updated.data.surface_map,
		"body_lease": body_lease, "committed": false, "closed": false}


func commit_patch(lease: Dictionary) -> bool:
	if lease.is_empty() or bool(lease.get("closed", false)) \
			or bool(lease.get("committed", false)) or not is_instance_valid(_body):
		return false
	var body_lease: Dictionary = lease.get("body_lease", {})
	if not _body.commit_surface_map(body_lease):
		return false
	_surface_map = lease.after_map
	lease["committed"] = true
	return true


func rollback_patch(lease: Dictionary) -> bool:
	if lease.is_empty() or bool(lease.get("closed", false)) \
			or not is_instance_valid(_body):
		return false
	var rolled_back := true
	if bool(lease.get("committed", false)):
		rolled_back = _body.rollback_surface_map(lease.body_lease)
		if rolled_back:
			_surface_map = lease.before_map
	else:
		rolled_back = _body.rollback_surface_map(lease.body_lease)
	if rolled_back:
		lease["committed"] = false
		lease["closed"] = true
	return rolled_back


func finalize_patch(lease: Dictionary) -> bool:
	if lease.is_empty() or bool(lease.get("closed", false)) \
			or not bool(lease.get("committed", false)) or not is_instance_valid(_body):
		return false
	if not _body.finalize_surface_map(lease.body_lease):
		return false
	lease["closed"] = true
	lease.erase("before_map")
	lease.erase("after_map")
	lease.erase("body_lease")
	return true
