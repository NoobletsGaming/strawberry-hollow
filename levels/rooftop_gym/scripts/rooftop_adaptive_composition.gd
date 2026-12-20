extends RefCounted
## Assemble the canonical Gym course and its Chibi player.

const PLAYER := preload("res://features/character/chibi_player.tscn")
const INTERACTOR := preload("res://features/stations/core/chibi_station_interactor.gd")
const TOUCH := preload("res://features/character_practice/practice_touch_controls.gd")
const FOOTPLANT := preload("res://features/footplant_course/footplant_course.tscn")
const LEDGE_LIPS := preload("res://levels/rooftop_gym/ledge_grip_lips.tscn")


static func add_player_and_hud(root: Node3D, scene_owner: Node = null) -> void:
	var player := PLAYER.instantiate() as Node3D
	player.name = "Player"
	player.position = Vector3(0.0, 0.1, 6.0)
	player.process_mode = Node.PROCESS_MODE_PAUSABLE
	root.add_child(player)
	if scene_owner != null:
		player.owner = scene_owner

	var interactor := Node.new()
	interactor.name = "StationInteractor"
	interactor.set_script(INTERACTOR)
	interactor.set("character_path", NodePath("../Chibi"))
	player.add_child(interactor)
	if scene_owner != null:
		interactor.owner = scene_owner

	var meter := Node.new()
	meter.name = "TowerFallMeter"
	meter.set_script(preload("res://levels/rooftop_gym/scripts/tower_fall_meter.gd"))
	meter.set("player_path", NodePath("../Player"))
	meter.set("launch_marker_path", NodePath("../ClimbTower/LaunchMarker"))
	meter.set("drop_water_path", NodePath("../TowerDropCourse/DropWater"))
	root.add_child(meter)
	if scene_owner != null:
		meter.owner = scene_owner

	var hud := CanvasLayer.new()
	hud.name = "PracticeHUD"
	hud.layer = 25
	root.add_child(hud)
	if scene_owner != null:
		hud.owner = scene_owner
	var touch := Control.new()
	touch.name = "TouchControls"
	touch.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	touch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	touch.focus_mode = Control.FOCUS_NONE
	touch.set_script(TOUCH)
	hud.add_child(touch)
	if scene_owner != null:
		touch.owner = scene_owner


static func add_course(root: Node3D, scene_owner: Node = null) -> void:
	var zone := root.get_node("Zone2_WallRunAndLedges")
	var lips := LEDGE_LIPS.instantiate() as Node3D
	lips.name = "LedgeGripLips"
	lips.position = Vector3(7.5, 0.0, 5.0)
	zone.add_child(lips)
	if scene_owner != null:
		lips.owner = scene_owner
	var footplant := FOOTPLANT.instantiate() as Node3D
	footplant.name = "FootplantCourse"
	footplant.position = Vector3(0.0, 0.0, 17.5)
	root.add_child(footplant)
	if scene_owner != null:
		footplant.owner = scene_owner
