extends SceneTree
## Isolate the survey and save fixed forms at their original sampling
## density. No player data is read from or transferred to a bake.
const INTRO := preload("res://levels/act_i/opening.tscn")
const WOOD := preload("res://levels/act_i/sunlit_hollow/hollow_woodland.gd")
const MODELS := preload("res://features/hollow/woodland/nursery.gd")
func _initialize() -> void:
	call_deferred("_grow")

func _grow() -> void:
	if DisplayServer.get_name()=="headless" or OS.get_environment("CHIBI_TEST_SANDBOX").is_empty():
		push_error("Use the private launcher and a renderer to prepare woodland geometry.")
		quit(1)
		return
	var err:=DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(MODELS.ROOT))
	if err!=OK:
		quit(err)
		return
	var game:=INTRO.instantiate()
	game.automatic=false
	game.continue_story=false
	root.add_child(game)
	current_scene=game
	game.set_process(false)
	game.trip.disable()
	await process_frame
	game._on_ride_finished()
	await physics_frame
	var wood:=WOOD.new()
	wood.nursery.sculpt=true
	game.add_child(wood)
	var started:=Time.get_ticks_msec()
	await wood.mount(game,true,false)
	var saved:int=wood.nursery.quantities.size()
	var valid:bool=saved==wood.nursery.faults and saved>=28
	print("BAKED ",saved," in ",Time.get_ticks_msec()-started,"ms, complete=",valid)
	game.queue_free()
	await game.tree_exited
	await process_frame
	quit(0 if valid else 1)
