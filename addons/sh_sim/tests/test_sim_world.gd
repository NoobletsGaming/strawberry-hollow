extends "res://tests/sandboxed_test.gd"
## SimWorld: IDs, components, queries, commands, the change list and saving.


## Sets a field on a target, refusing when the target is not alive.
class SetHp extends SimCommand:
	var target := 0
	var value := 0

	func _init(target_id: int, new_value: int, who := "tester") -> void:
		target = target_id
		value = new_value
		actor = who

	func check(world: SimWorld) -> String:
		if not world.is_alive(target):
			return "target is gone"
		return ""

	func apply(world: SimWorld) -> void:
		world.set_field(target, &"health", &"hp", value)

	func describe() -> String:
		return "set_hp"


## Appends its label to a log; always allowed.
class Note extends SimCommand:
	var log: Array
	var label := ""

	func _init(into: Array, text: String) -> void:
		log = into
		label = text

	func apply(_world: SimWorld) -> void:
		log.append(label)


var _failures: Array[String] = []


func _initialize() -> void:
	_test_ids()
	_test_spawn_despawn()
	_test_components()
	_test_query()
	_test_commands()
	_test_changes()
	_test_load_rejects()
	if _failures.is_empty():
		print("PASS sim world")
		quit(0)
		return
	for failure in _failures:
		printerr("FAIL " + failure)
	quit(1)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


func _names(items: Array) -> Array[StringName]:
	var out: Array[StringName] = []
	for item: Variant in items:
		out.append(StringName(item))
	return out


func _q(world: SimWorld, items: Array) -> Array:
	return Array(world.query(_names(items)))


func _test_ids() -> void:
	var world := SimWorld.new()
	var a := world.spawn()
	var b := world.spawn()
	var c := world.spawn()
	_expect(a == 1 and b == 2 and c == 3, "ids should start at 1 and rise, got %d %d %d" % [a, b, c])
	world.despawn(c)
	var d := world.spawn()
	_expect(d == 4, "a despawned id must not be reused, got %d" % d)
	_expect(world.next_id() == 5, "next_id should be 5, got %d" % world.next_id())
	world.despawn(d)
	var copy := SimWorld.new()
	_expect(copy.load_data(world.to_data()), "load_data should accept to_data")
	var e := copy.spawn()
	_expect(e == 5, "after load, spawn should continue from the saved counter, got %d" % e)
	_expect(not copy.is_alive(4) and not copy.is_alive(3), "despawned ids stay dead after load")


func _test_spawn_despawn() -> void:
	var world := SimWorld.new()
	var row := {"hp": 5}
	var id := world.spawn({&"health": row, &"tag": {}})
	row["hp"] = 99
	_expect(world.get_field(id, &"health", &"hp") == 5, "spawn must copy rows")
	_expect(world.is_alive(id), "spawned entity should be alive")
	_expect(world.entity_count() == 1, "entity_count should be 1")
	var other := world.spawn({&"health": {"hp": 1}})
	_expect(world.despawn(id), "first despawn should return true")
	_expect(not world.despawn(id), "second despawn should return false")
	_expect(not world.is_alive(id), "despawned entity is not alive")
	_expect(not world.has_component(id, &"health") and not world.has_component(id, &"tag"),
			"despawn must remove all components")
	_expect(world.components_of(id).is_empty(), "despawned entity has no components")
	_expect(world.entity_count() == 1 and world.is_alive(other), "other entity unaffected")
	_expect(world.last_updated(id) == -1, "last_updated of a dead entity is -1")


func _test_components() -> void:
	var world := SimWorld.new()
	var id := world.spawn()
	_expect(world.add_component(id, &"zeta", {"v": 1}), "add_component on living entity")
	_expect(not world.add_component(id, &"zeta", {"v": 2}), "add_component twice is false")
	_expect(world.get_field(id, &"zeta", &"v") == 1, "second add must not overwrite")
	_expect(world.add_component(id, &"alpha"), "add_component with default row")
	_expect(not world.add_component(999, &"alpha"), "add_component on unknown entity is false")
	var dead := world.spawn()
	world.despawn(dead)
	_expect(not world.add_component(dead, &"alpha"), "add_component on dead entity is false")
	_expect(world.has_component(id, &"zeta") and not world.has_component(id, &"nope"), "has_component")
	_expect(world.components_of(id) == _names([&"alpha", &"zeta"]),
			"components_of sorted, got %s" % [world.components_of(id)])
	var got := world.get_component(id, &"zeta")
	got["v"] = 50
	_expect(world.get_field(id, &"zeta", &"v") == 1, "get_component must return a copy")
	_expect(world.get_component(id, &"nope").is_empty(), "missing component gives empty dict")
	_expect(world.get_field(id, &"nope", &"v", 7) == 7, "get_field fallback on missing component")
	_expect(world.get_field(id, &"zeta", &"missing", 8) == 8, "get_field fallback on missing field")
	_expect(world.set_field(id, &"zeta", &"v", 3) and world.get_field(id, &"zeta", &"v") == 3, "set_field")
	_expect(not world.set_field(id, &"nope", &"v", 3), "set_field false when component missing")
	_expect(world.remove_component(id, &"zeta"), "remove_component")
	_expect(not world.remove_component(id, &"zeta"), "remove_component twice is false")
	_expect(not world.has_component(id, &"zeta"), "component gone after remove")
	_expect(world.components_of(id) == _names([&"alpha"]), "components_of after remove")


func _test_query() -> void:
	var world := SimWorld.new()
	var a := world.spawn()
	var b := world.spawn()
	var c := world.spawn()
	var d := world.spawn()
	# Added in non-ascending order.
	world.add_component(c, &"x")
	world.add_component(a, &"x")
	world.add_component(d, &"x")
	world.add_component(d, &"y")
	world.add_component(b, &"y")
	world.add_component(c, &"y")
	_expect(_q(world, [&"x"]) == [a, c, d], "query x ascending, got %s" % [_q(world, [&"x"])])
	_expect(_q(world, [&"y"]) == [b, c, d], "query y ascending, got %s" % [_q(world, [&"y"])])
	_expect(_q(world, [&"y", &"x"]) == [c, d], "query x+y, got %s" % [_q(world, [&"y", &"x"])])
	_expect(_q(world, []).is_empty(), "empty component list gives nothing")
	_expect(_q(world, [&"unknown"]).is_empty(), "unknown component gives nothing")
	_expect(_q(world, [&"x", &"unknown"]).is_empty(), "one unknown component gives nothing")
	world.remove_component(c, &"x")
	_expect(_q(world, [&"x", &"y"]) == [d], "query updates after remove_component")
	world.despawn(d)
	_expect(_q(world, [&"x", &"y"]).is_empty(), "query updates after despawn")
	_expect(_q(world, [&"y"]) == [b, c], "single query after despawn")


func _test_commands() -> void:
	var world := SimWorld.new()
	var id := world.spawn({&"health": {"hp": 10}})
	var dead := world.spawn()
	world.despawn(dead)
	world.take_changes()
	var reason := world.submit(SetHp.new(dead, 1))
	_expect(reason == "target is gone", "refused submit returns the reason, got '%s'" % reason)
	_expect(world.pending_commands() == 0, "refused submit queues nothing")
	reason = world.submit(SetHp.new(id, 20))
	_expect(reason == "", "accepted submit returns empty string")
	_expect(world.pending_commands() == 1, "accepted submit queues one")
	_expect(world.get_field(id, &"health", &"hp") == 10, "command not applied before apply_commands")
	world.apply_commands()
	_expect(world.get_field(id, &"health", &"hp") == 20, "command applied by apply_commands")
	_expect(world.pending_commands() == 0, "queue empty after apply")
	# Submission order.
	var log := []
	for label in ["a", "b", "c"]:
		world.submit(Note.new(log, label))
	_expect(log.is_empty(), "notes not applied before apply")
	world.apply_commands()
	_expect(log == ["a", "b", "c"], "commands applied in submission order, got %s" % [log])
	# Refused at apply time.
	world.take_changes()
	var victim := world.spawn({&"health": {"hp": 1}})
	world.take_changes()
	world.submit(SetHp.new(victim, 77, "player_9"))
	world.despawn(victim)
	world.apply_commands()
	var changes := world.take_changes()
	_expect(changes.refused.size() == 1, "one refused command expected, got %d" % changes.refused.size())
	if changes.refused.size() == 1:
		var entry: Dictionary = changes.refused[0]
		_expect(entry.get("command") == "set_hp", "refused command name, got %s" % [entry])
		_expect(entry.get("actor") == "player_9", "refused actor, got %s" % [entry])
		_expect(entry.get("reason") == "target is gone", "refused reason, got %s" % [entry])
	_expect(not world.has_component(victim, &"health"), "refused command wrote nothing")
	_expect(changes.changed.is_empty() and changes.spawned.is_empty(), "refused command left no other changes")


func _test_changes() -> void:
	var world := SimWorld.new()
	var keep := world.spawn({&"b": {"v": 1}, &"a": {"v": 1}})
	var gone := world.spawn()
	var first := world.take_changes()
	_expect(Array(first.spawned) == [keep, gone], "spawned list, got %s" % [Array(first.spawned)])
	_expect(first.from_revision == 0 and first.to_revision == 1, "first set revisions 0 to 1")
	_expect(world.revision == 1, "world revision 1")

	# Existing entity changes.
	world.despawn(gone)
	world.add_component(keep, &"c")
	world.remove_component(keep, &"b")
	world.set_field(keep, &"a", &"v", 2)
	var fresh := world.spawn({&"a": {"v": 1}})
	world.set_field(fresh, &"a", &"v", 5)
	var shortlived := world.spawn()
	world.despawn(shortlived)
	var second := world.take_changes()
	_expect(Array(second.spawned) == [fresh], "spawn+set only in spawned; spawn+despawn in neither, got %s"
			% [Array(second.spawned)])
	_expect(Array(second.despawned) == [gone], "despawned list, got %s" % [Array(second.despawned)])
	_expect(Array(second.changed) == [keep], "changed list, got %s" % [Array(second.changed)])
	_expect(second.components_changed(keep) == _names([&"a", &"b", &"c"]),
			"components_changed sorted, got %s" % [second.components_changed(keep)])
	_expect(second.components_changed(fresh).is_empty(), "spawned entity has no components_changed")
	_expect(second.from_revision == first.to_revision, "revisions continuous: %d vs %d"
			% [second.from_revision, first.to_revision])
	_expect(second.to_revision == 2, "second set to_revision 2")

	# Identical set_field records nothing.
	_expect(world.set_field(keep, &"a", &"v", 2), "identical set_field still returns true")
	_expect(world.take_changes().is_empty(), "identical set_field records no change")
	_expect(world.revision == 2, "revision did not rise for an empty set")

	# Empty twice in a row.
	var rev := world.revision
	var e1 := world.take_changes()
	var e2 := world.take_changes()
	_expect(e1.is_empty() and e2.is_empty(), "back-to-back takes are empty")
	_expect(world.revision == rev, "revision does not rise on empty takes")
	_expect(e2.from_revision == e2.to_revision, "empty set has equal revisions")

	# A real change after empties continues from the last revision.
	world.set_field(keep, &"a", &"v", 9)
	var third := world.take_changes()
	_expect(third.from_revision == rev and third.to_revision == rev + 1, "continuity after empties")
	# Despawn of a changed entity drops its component notes.
	world.set_field(keep, &"a", &"v", 10)
	world.despawn(keep)
	var fourth := world.take_changes()
	_expect(Array(fourth.despawned) == [keep] and fourth.changed.is_empty(), "changed then despawned is only despawned")


func _test_load_rejects() -> void:
	var world := SimWorld.new(3, 5.0)
	world.spawn({&"a": {"v": 1}})
	world.spawn({&"b": {"v": 2}})
	var before := world.to_data()
	var good := world.to_data()
	var bad_version := good.duplicate(true)
	bad_version["version"] = 99
	var dup := good.duplicate(true)
	dup["entities"][1]["id"] = dup["entities"][0]["id"]
	var bad_components := good.duplicate(true)
	bad_components["entities"][1]["components"] = [1, 2]
	var bad_row := good.duplicate(true)
	bad_row["entities"][1]["components"]["b"] = 5
	var no_entities := good.duplicate(true)
	no_entities.erase("entities")
	var zero_id := good.duplicate(true)
	zero_id["entities"][0]["id"] = 0
	var cases := {"null": null, "string": "nope", "wrong version": bad_version, "duplicate ids": dup,
			"non-dict components": bad_components, "non-dict row": bad_row,
			"no entities": no_entities, "zero id": zero_id}
	for label: String in cases:
		_expect(not world.load_data(cases[label]), "load_data should reject " + label)
		_expect(world.to_data() == before, "world must be unchanged after rejecting " + label)
	# And a valid round trip works.
	var copy := SimWorld.new()
	_expect(copy.load_data(before), "load_data accepts good data")
	_expect(copy.to_data() == before, "round trip is identical")
