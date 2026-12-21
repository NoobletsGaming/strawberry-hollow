extends "res://tests/sandboxed_test.gd"
## Host loot policy, timed resources, catch-up and the real journal control.
## Use --capture-dir <absolute path> with the launcher for rendered evidence.

const BERRY := preload("res://features/items/inventory/strawberry.tres")
const INTRO := preload("res://levels/intro_home/intro_home.tscn")

var _failures: Array[String] = []
var _capture_dir := ""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var index := args.find("--capture-dir")
	if index >= 0 and index + 1 < args.size():
		_capture_dir = args[index + 1]
		DirAccess.make_dir_recursive_absolute(_capture_dir)
	call_deferred("_run")


func _run() -> void:
	var path := "user://loot_policy_%d" % OS.get_process_id()
	var scope := SaveScope.new(path)
	var record := AdventureInventoryRecord.new()
	_check(scope.register(record), "Open isolated adventure")
	var clock := root.get_node("WorldClock")
	clock.set("running", false)
	clock.set("world_minutes", 1000.0)
	var players: Array[String] = ["rosie", "clover"]
	_check(record.loot_mode() == &"shared", "Shared is the default")
	_check(record.claim_loot("rosie", "shared-chest", BERRY, 2, players) == 2
		and record.claim_loot("clover", "shared-chest", BERRY, 2, players) == 0,
		"Shared treasure has one group allocation")
	_check(record.set_loot_mode(&"instanced"), "Host switches to Instanced")
	_check(record.claim_loot("clover", "shared-chest", BERRY, 2, players) == 0,
		"Switching to Instanced cannot reopen a shared claim")
	_check(record.claim_loot("rosie", "personal-chest", BERRY, 2, players) == 2,
		"First eligible Chibi claims an instanced chest")
	_check(record.set_loot_mode(&"shared")
		and record.claim_loot("rosie", "personal-chest", BERRY, 2, players) == 0
		and record.claim_loot("clover", "personal-chest", BERRY, 2, players) == 2,
		"Switching to Shared preserves the outstanding personal claim")
	_check(record.create_reward_loot("story", BERRY, 1, players)
		and record.set_loot_mode(&"instanced")
		and record.claim_loot("rosie", "story", BERRY, 1, players) == 1
		and record.claim_loot("clover", "story", BERRY, 1, players) == 0,
		"Story loot keeps the mode at reward creation")
	_check(record.claim_loot("clover", "new-chest", BERRY, 1, players) == 1
		and record.set_loot_mode(&"shared")
		and record.claim_loot("rosie", "new-chest", BERRY, 1, players) == 1,
		"New treasure uses the mode at first claim")
	var first_token := record.pickup_token("intro", "berry-patch")
	_check(record.claim_for_player("rosie", "intro", "berry-patch", BERRY, 1, 1, 1, 30.0) == 1
		and record.claim_for_player("clover", "intro", "berry-patch", BERRY, 1, 1, 1, 30.0) == 0
		and record.pickup_growth_stage("intro", "berry-patch") == &"harvested",
		"Natural resources are shared in both modes")
	clock.set("world_minutes", 1010.0)
	_check(record.pickup_growth_stage("intro", "berry-patch") == &"growing"
		and record.pickup_remaining("intro", "berry-patch", BERRY, 1, 30.0) == 0,
		"World time advances the growing stage")
	scope.close()
	scope = SaveScope.new(path)
	record = AdventureInventoryRecord.new()
	_check(scope.register(record) and record.pickup_growth_stage("intro", "berry-patch") == &"growing"
		and record.pickup_remaining("intro", "berry-patch", BERRY, 1, 30.0) == 0,
		"Travel and reload preserve the growing stage")
	clock.set("world_minutes", 1030.0)
	_check(record.pickup_remaining("intro", "berry-patch", BERRY, 1, 30.0) == 1
		and record.pickup_token("intro", "berry-patch") != first_token,
		"Regrowth restores availability with a new token")
	_check(not record.record_reward("bad", players, [&"unknown"], [], []), "Reject unknown equipment")
	var essential: Array[StringName] = [PlayerEquipment.SCARF]
	var optional: Array[StringName] = [PlayerEquipment.SNORKEL, PlayerEquipment.LANTERN]
	var introductions: Array[StringName] = [PlayerEquipment.LANTERN]
	_check(record.record_reward("quest", players, essential, optional, introductions)
		and record.apply_catch_up("rosie") and record.apply_catch_up("clover"),
		"Eligible Chibis receive simple entitlements on joining")
	var rosie := record.private_snapshot("rosie")
	var clover := record.private_snapshot("clover")
	_check(rosie.equipment.owned.has("equipment.scarf")
		and record.has_equipment_access("clover", PlayerEquipment.SNORKEL)
		and not clover.equipment.owned.has("equipment.snorkel")
		and record.pending_introductions("clover").has("equipment.lantern"),
		"Essential ownership, optional access and pending introductions stay separate")
	scope.close()
	scope = SaveScope.new(path)
	record = AdventureInventoryRecord.new()
	_check(scope.register(record) and record.pending_introductions("clover").has("equipment.lantern"),
		"An interrupted introduction remains pending after reload")
	_check(record.complete_introduction("clover", PlayerEquipment.LANTERN)
		and record.complete_introduction("clover", PlayerEquipment.LANTERN)
		and record.has_equipment_access("clover", PlayerEquipment.LANTERN)
		and record.pending_introductions("clover").is_empty(),
		"Personal introduction completes once without granting optional equipment")
	_check(record.obtain_equipment("clover", PlayerEquipment.LANTERN)
		and record.private_snapshot("clover").equipment.owned.has(PlayerEquipment.LANTERN)
		and not record.obtain_equipment("rosie", PlayerEquipment.LANTERN),
		"Optional equipment requires access and a separate acquisition")
	scope.close()
	scope = SaveScope.new(path)
	record = AdventureInventoryRecord.new()
	_check(scope.register(record) and record.loot_mode() == &"shared"
		and record.pickup_remaining("intro", "berry-patch", BERRY, 1, 30.0) == 1
		and record.claim_loot("clover", "personal-chest", BERRY, 2, players) == 0
		and record.apply_catch_up("clover") and record.pending_introductions("clover").is_empty(),
		"Reload retains mode, claim history, growth and completed introductions")
	scope.close()
	_check_future_entrants(path + "/future")
	await _check_journal()
	for failure in _failures:
		printerr("[FAIL] ", failure)
	print("Loot policy: %d failures" % _failures.size())
	quit(0 if _failures.is_empty() else 1)


func _check_future_entrants(path: String) -> void:
	var scope := SaveScope.new(path)
	var record := AdventureInventoryRecord.new()
	_check(scope.register(record), "Open story milestone fixture")
	var equipment := PlayerEquipment.new()
	_check(record.bind_player("rosie", PlayerInventory.new(), PlayerHotbar.new(), equipment),
		"Bind the active host Chibi")
	var present: Array[String] = ["rosie", "clover"]
	var essential: Array[StringName] = [PlayerEquipment.SCARF]
	var optional: Array[StringName] = [PlayerEquipment.LANTERN]
	var introductions: Array[StringName] = [PlayerEquipment.LANTERN]
	_check(record.record_reward("shared-story", present, essential, optional, introductions, true)
		and equipment.owns(PlayerEquipment.SCARF)
		and record.private_snapshot("clover").equipment.owned.has(PlayerEquipment.SCARF)
		and record.pending_introductions("rosie").has("equipment.lantern"),
		"Active eligible players receive the milestone immediately")
	var restricted: Array[StringName] = [PlayerEquipment.SNORKEL]
	var restricted_players: Array[String] = ["rosie"]
	_check(record.record_reward("restricted", restricted_players, restricted, [], []),
		"Record a restricted reward")
	scope.close()

	scope = SaveScope.new(path)
	record = AdventureInventoryRecord.new()
	_check(scope.register(record), "Restore the host milestone record")
	equipment = PlayerEquipment.new()
	_check(record.bind_player("new-arrival", PlayerInventory.new(), PlayerHotbar.new(), equipment)
		and equipment.owns(PlayerEquipment.SCARF)
		and not equipment.owns(PlayerEquipment.SNORKEL)
		and record.pending_introductions("new-arrival").has("equipment.lantern"),
		"First-time arrivals catch up on shared story while restricted rewards stay private")
	var revision := record.revision()
	_check(record.apply_catch_up("new-arrival") and record.revision() == revision
		and record.complete_introduction("new-arrival", PlayerEquipment.LANTERN)
		and record.has_equipment_access("new-arrival", PlayerEquipment.LANTERN),
		"Catch-up is idempotent and a future entrant can complete their introduction")
	_check(not record.complete_introduction("unlisted", PlayerEquipment.LANTERN),
		"An unbound Chibi cannot complete an unassigned introduction")
	scope.close()
	scope = SaveScope.new(path)
	record = AdventureInventoryRecord.new()
	_check(scope.register(record) and record.apply_catch_up("new-arrival")
		and record.private_snapshot("new-arrival").equipment.owned.has(PlayerEquipment.SCARF)
		and record.has_equipment_access("new-arrival", PlayerEquipment.LANTERN),
		"Future-entrant grants and introductions survive another reload")
	scope.close()


func _check_journal() -> void:
	var identity := root.get_node("AdventureIdentity")
	_check(bool(identity.call("select_character", "loot_policy_fixture")), "Select fixture Chibi")
	var level := INTRO.instantiate() as Node3D
	root.add_child(level)
	await process_frame
	var hud := level.get_node("TouchControlsHUD") as TouchControlsHUD
	hud.set_menu_open(true)
	var journal: Control = hud.get("_journal")
	journal.call("select_page", 4)
	await process_frame
	var button := journal.get("_loot_mode_button") as Button
	_check(button != null and button.is_visible_in_tree() and not button.disabled,
		"Solo host can change the adventure loot mode")
	await _shot("01-host-shared")
	button.pressed.emit()
	await process_frame
	_check(button.text == "Loot: Instanced", "Host journal shows the confirmed setting")
	await _shot("02-host-instanced")
	hud.set_loot_mode(&"instanced", false)
	_check(button.disabled, "Guest can view the setting without changing it")
	level.queue_free()
	await process_frame
	await process_frame
	await create_timer(0.3).timeout


func _shot(name: String) -> void:
	if _capture_dir.is_empty():
		return
	await RenderingServer.frame_post_draw
	_check(root.get_texture().get_image().save_png(_capture_dir.path_join(name + ".png")) == OK,
		"Capture " + name)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)
