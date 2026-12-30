extends "res://tests/sandboxed_test.gd"
## Screen selection and reach remain separate. Aiming never changes the
## behaviour of soil, pods, the stump or the creek.

const AIM := preload("res://features/hollow/meadow/focus/aim.gd")
const CUE := preload("res://features/hollow/meadow/focus/cue.gd")
const GLADE := preload("res://features/hollow/meadow/glade.gd")
const FLOWER := preload("res://features/hollow/flowers/flower_view.gd")
const PLOT := preload("res://features/hollow/meadow/sites.gd")

class Bank extends Node3D:
	var gameplay_camera := Camera3D.new()
	var traversal := {"grounded": true}
	var rounds := {}

var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, detail: String) -> void:
	if ok:
		print("PASS: ", detail)
	else:
		failures += 1
		printerr("FAIL: ", detail)

func _sample(id: int, offset: Vector2, distance: float) -> Dictionary:
	return {"id": id, "offset": offset, "distance": distance}

func _run() -> void:
	_check(AIM.choose([_sample(0, Vector2(0.10, 0.12), 1.5), _sample(1, Vector2(0.25, 0.0), 1.0)]) == 0,
		"The closest crown to the centre wins")
	_check(AIM.choose([_sample(0, Vector2(0.14, 0.0), 1.0), _sample(1, Vector2(0.10, 0.0), 1.0)], 0) == 0,
		"Small camera movements do not flicker between flowers")
	_check(AIM.choose([_sample(0, Vector2(0.37, 0.0), 1.0), _sample(1, Vector2(0.04, 0.0), 1.0)], 0) == 1,
		"Turning to the next crown changes focus")
	_check(AIM.choose([_sample(0, Vector2(0.0, 0.70), 1.0)], 0) == 0
		and AIM.choose([_sample(0, Vector2(0.0, 0.70), 1.0)]) == -1,
		"The wider exit cone holds a low shoot in view")
	_check(AIM.choose([_sample(0, Vector2.ZERO, AIM.RANGE + 0.01), _sample(1, Vector2.INF, 1.0)]) == -1,
		"Out-of-range and hidden flowers cannot be focused")
	var view := SubViewport.new()
	view.size = Vector2i(960, 540)
	view.own_world_3d = true
	root.add_child(view)
	var bank := Bank.new()
	view.add_child(bank)
	bank.add_child(bank.gameplay_camera)
	bank.gameplay_camera.make_current()
	var garden := GLADE.new()
	view.add_child(garden)
	garden.route = bank
	garden._wake = bank
	garden._opening = bank
	garden.terrain = PLOT.new()
	garden.add_child(garden.terrain)
	for i in 3:
		var pot := Node3D.new()
		garden.terrain.add_child(pot)
		pot.position = PLOT.PLACES[i]
		garden.terrain.pots.append(pot)
	garden.terrain.reed_bank = Node3D.new()
	garden.terrain.add_child(garden.terrain.reed_bank)
	garden.terrain.reed_bank.position = PLOT.SHELTER
	for i in 2:
		var bloom := FLOWER.new()
		garden.add_child(bloom)
		bloom.position = PLOT.PLACES[i] + Vector3.UP * PLOT.DIRT
		bloom.setup(11 + i)
		garden.flowers[i] = bloom
		garden._plants[i] = {"id": 11 + i}
	var feet: Vector3 = PLOT.PLACES[0].lerp(PLOT.PLACES[1], 0.45)
	bank.gameplay_camera.position = Vector3(29.5, 3.8, -39.0)
	bank.gameplay_camera.look_at(garden.flowers[0].crown_global())
	bank.gameplay_camera.force_update_transform()
	await process_frame
	_check(garden._aimed_flower(feet) == 0, "The camera selects the first live crown")
	bank.gameplay_camera.look_at(garden.flowers[1].crown_global())
	bank.gameplay_camera.force_update_transform()
	await process_frame
	_check(garden._aimed_flower(feet) == 1, "The camera can select the other overlapping flower")
	_check(garden._interaction_site(feet, 1) == 1 and garden._reachable(1, feet),
		"The selected flower can be used even if the other is slightly nearer")
	_check(garden._interaction_site(feet, -1) == 0, "Walking alone still selects the nearest mark")
	var cue := CUE.new()
	garden.add_child(cue)
	cue.point(garden.flowers[0], 0.2, "E · Water")
	_check(garden.flowers[0].flower.material_overlay != null and cue._label.visible,
		"The selected live mesh receives the light and near prompt")
	cue.point(garden.flowers[1], 0.2, "")
	_check(garden.flowers[0].flower.material_overlay == null and garden.flowers[1].flower.material_overlay != null
		and not cue._label.visible, "Only one flower is lit and a distant flower has no prompt")
	cue.clear()
	_check(garden.flowers[1].flower.material_overlay == null, "Clearing restores the native material")
	garden.flowers.erase(0)
	_check(garden._interaction_site(feet, 1) == 0 and not garden._reachable(1, feet),
		"An empty bed keeps its normal distance-based interaction")
	bank.traversal.grounded = false
	_check(garden._aimed_flower(feet) == -1 and garden._interaction_site(feet, 1) == -1,
		"Airborne movement cannot activate a flower")
	view.queue_free()
	await process_frame
	print("HOLLOW FOCUS ", "PASS" if failures == 0 else "FAIL", " failures=", failures)
	quit(0 if failures == 0 else 1)
