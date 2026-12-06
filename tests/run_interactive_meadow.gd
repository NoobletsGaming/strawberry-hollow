extends "res://tests/run_creek_vegetation.gd"

const STONE := preload("res://assets/environment/woodland/boulder_variants/creek_skimmer.glb")
const PLACE_FRAME := 24
const MOVE_FRAME := 63
const REMOVE_FRAME := 107
const STEADY_FRAMES := 9

var _meadow: Node3D
var _terrain: Terrain3D
var _stone: Node3D
var _first_footprint: Vector3
var _second_footprint: Vector3


func _measure(output: String) -> void:
	_setup_meadow()
	if OS.get_cmdline_user_args().has("--with-stone"):
		_place_stone()
		for tick in range(18):
			await physics_frame
	print("MEADOW_TIMING stone=", is_instance_valid(_stone), " grass=", _meadow.grass_positions.size(),
		" flowers=", _meadow.flower_positions.size())
	await super._measure(output)


func _capture(output: String) -> void:
	_setup_meadow()
	var grass_before: PackedVector3Array = _meadow.grass_positions.duplicate()
	var flowers_before: PackedVector3Array = _meadow.flower_positions.duplicate()
	var control: int = _terrain.data.get_control(_first_footprint)
	var frame := 0
	var data := FileAccess.open(output.path_join("coverage.csv"), FileAccess.WRITE)
	data.store_line("frame,phase,grass,flowers,refresh_ms")
	var phase := "Painted meadow"
	while _route_ticks < 690:
		await RenderingServer.frame_post_draw
		if _route_ticks < frame * 4:
			continue
		match frame:
			PLACE_FRAME:
				_place_stone()
				phase = "Stone placed"
			PLACE_FRAME + STEADY_FRAMES:
				if not _check_cleared(grass_before, flowers_before):
					return
			MOVE_FRAME:
				_move_stone(_second_footprint)
				phase = "Stone moved"
			MOVE_FRAME + STEADY_FRAMES:
				if not _meadow.flower_positions.has(_first_footprint):
					_fail("Moving the stone did not restore the original flower.")
					return
				print("MOVED restored_original_flower=true grass=", _meadow.grass_positions.size(),
					" flowers=", _meadow.flower_positions.size(), " refresh_ms=", _meadow.last_refresh_ms)
			REMOVE_FRAME:
				_stone.queue_free()
				phase = "Stone removed"
			REMOVE_FRAME + STEADY_FRAMES:
				if _meadow.grass_positions != grass_before or _meadow.flower_positions != flowers_before \
						or _terrain.data.get_control(_first_footprint) != control:
					_fail("Removing the stone did not restore the exact scatter and paint.")
					return
				print("RESTORED identical_grass=true identical_flowers=true paint_unchanged=true refresh_ms=", _meadow.last_refresh_ms)
		root.get_texture().get_image().save_png(output.path_join("%04d.png" % frame))
		data.store_line("%d,%s,%d,%d,%.3f" % [frame, phase, _meadow.grass_positions.size(),
			_meadow.flower_positions.size(), _meadow.last_refresh_ms])
		frame += 1


func _setup_meadow() -> void:
	_meadow = _prototype.get_node("InteractiveMeadow")
	_terrain = current_scene.get_node("CreekTerrain") as Terrain3D
	var preferred := Vector3(-19.95, 2.45, -9.0)
	var distance := INF
	for flower: Vector3 in _meadow.flower_positions:
		var candidate := preferred.distance_squared_to(flower)
		if candidate < distance:
			distance = candidate
			_first_footprint = flower
	_second_footprint = Vector3(-22.4, 0.0, -8.9)
	_second_footprint.y = _terrain.data.get_height(_second_footprint)
	print("MEADOW grass=", _meadow.grass_positions.size(), " flowers=", _meadow.flower_positions.size(),
		" first=", _first_footprint, " move_to=", _second_footprint)


func _place_stone() -> void:
	_stone = STONE.instantiate() as Node3D
	_stone.name = "MeadowStone"
	current_scene.add_child(_stone)
	_move_stone(_first_footprint)


func _move_stone(position: Vector3) -> void:
	var normal: Vector3 = _terrain.data.get_normal(position)
	_stone.global_basis = Basis(Quaternion(Vector3.UP, normal)).scaled(Vector3.ONE * 0.98)
	_stone.global_position = position


func _check_cleared(grass_before: PackedVector3Array, flowers_before: PackedVector3Array) -> bool:
	if _meadow.grass_positions.size() >= grass_before.size() or _meadow.flower_positions.size() >= flowers_before.size() \
			or _meadow.flower_positions.has(_first_footprint):
		_fail("The stone did not clear generated grass and flowers.")
		return false
	print("PLACED cleared_grass=", grass_before.size() - _meadow.grass_positions.size(),
		" cleared_flowers=", flowers_before.size() - _meadow.flower_positions.size(),
		" refresh_ms=", _meadow.last_refresh_ms)
	return true
