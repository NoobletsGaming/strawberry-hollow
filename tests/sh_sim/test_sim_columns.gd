extends SceneTree
## SimColumns: a component stored as packed columns behaves like dictionary
## rows through every SimWorld method, and the batch writes keep the change list.

const FIELDS := {&"level": 0.0, &"stage": 0, &"kind": &""}

var _failures: Array[String] = []


func _initialize() -> void:
	_test_row_parity()
	_test_define_moves_rows()
	_test_swap_remove()
	_test_batch_writes()
	_test_batch_changes()
	_test_save_shape()
	if _failures.is_empty():
		print("PASS sim columns")
		quit(0)
		return
	for failure in _failures:
		printerr("FAIL " + failure)
	quit(1)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


## Runs the same edits on a row world and a column world.
func _build(columnar: bool) -> SimWorld:
	var world := SimWorld.new(7)
	if columnar:
		_expect(world.define_columns(&"plant", FIELDS), "define_columns accepts float, int and name fields")
	var a := world.spawn({&"plant": {&"level": 0.5, &"stage": 1, &"kind": &"daisy"}})
	var b := world.spawn({&"plant": {&"level": 0.25, &"stage": 0, &"kind": &"tulip"}, &"tag": {}})
	world.spawn({&"tag": {}})
	world.take_changes()
	world.set_field(a, &"plant", &"level", 0.75)
	world.set_field(b, &"plant", &"stage", 2)
	return world


func _test_row_parity() -> void:
	var rows := _build(false)
	var cols := _build(true)
	_expect(cols.columns(&"plant") != null and rows.columns(&"plant") == null, "columns() only for defined components")
	_expect(cols.get_field(1, &"plant", &"level") == 0.75, "get_field reads a column")
	_expect(cols.get_field(1, &"plant", &"missing", 9) == 9, "unknown field falls back")
	_expect(cols.get_field(99, &"plant", &"level", -1.0) == -1.0, "unknown entity falls back")
	_expect(cols.get_component(2, &"plant") == rows.get_component(2, &"plant"), "get_component matches rows")
	_expect(Array(cols.query([&"plant", &"tag"])) == [2], "query over a columnar and a row component")
	var rc := rows.take_changes()
	var cc := cols.take_changes()
	_expect(Array(cc.changed) == Array(rc.changed), "same changed list as rows: %s" % [cc.changed])
	_expect(cols.set_field(1, &"plant", &"level", 0.75), "setting the same value still succeeds")
	_expect(cols.take_changes().is_empty(), "setting the same value changes nothing")
	_expect(not cols.set_field(1, &"plant", &"nope", 1), "a field that is not a column is refused")
	_expect(cols.set_field(1, &"plant", &"stage", 3.0) and cols.get_field(1, &"plant", &"stage") == 3,
			"an int column stores a float as an int")
	_expect(cols.add_component(3, &"plant", {&"level": 1.0}), "add_component to a columnar table")
	_expect(cols.get_component(3, &"plant") == {&"level": 1.0, &"stage": 0, &"kind": &""}, "missing fields take defaults")
	_expect(not cols.add_component(3, &"plant"), "add_component twice is refused")
	_expect(cols.remove_component(3, &"plant") and not cols.has_component(3, &"plant"), "remove_component")
	_expect(cols.define_columns(&"plant", FIELDS), "defining the same columns again is fine")
	_expect(not cols.define_columns(&"plant", {&"level": 0.0}), "redefining with other fields is refused")
	_expect(not cols.define_columns(&"bad", {&"v": []}), "a field with no column type is refused")


func _test_define_moves_rows() -> void:
	var world := SimWorld.new()
	var a := world.spawn({&"plant": {&"level": 0.5, &"stage": 2, &"kind": &"daisy"}})
	world.define_columns(&"plant", FIELDS)
	_expect(world.get_field(a, &"plant", &"stage") == 2 and world.columns(&"plant").size() == 1,
			"define_columns moves existing rows into columns")


func _test_swap_remove() -> void:
	var world := SimWorld.new()
	world.define_columns(&"plant", FIELDS)
	var ids: Array[int] = []
	for i in 5:
		ids.append(world.spawn({&"plant": {&"level": float(i), &"stage": i, &"kind": StringName("k%d" % i)}}))
	world.despawn(ids[1])
	world.remove_component(ids[3], &"plant")
	for i in [0, 2, 4]:
		var row := world.get_component(ids[i], &"plant")
		_expect(row == {&"level": float(i), &"stage": i, &"kind": StringName("k%d" % i)},
				"entity %d keeps its values after swap-remove: %s" % [i, row])
	var cols := world.columns(&"plant")
	_expect(cols.size() == 3 and not cols.has(ids[1]) and not cols.has(ids[3]), "removed rows are gone")
	_expect(Array(cols.indices(PackedInt64Array([ids[3]]))) == [-1], "indices gives -1 for a missing entity")


func _test_batch_writes() -> void:
	var world := SimWorld.new()
	world.define_columns(&"plant", FIELDS)
	var a := world.spawn({&"plant": {&"level": 0.1}})
	var b := world.spawn({&"plant": {&"level": 0.2}})
	var c := world.spawn({&"plant": {&"level": 0.3}})
	world.take_changes()
	var cols := world.columns(&"plant")
	var levels := cols.floats(&"level")
	var slot := cols.indices(PackedInt64Array([b]))[0]
	levels[slot] = 0.9
	_expect(cols.floats(&"level")[slot] == 0.2, "floats() hands out a copy")
	_expect(world.write_floats(&"plant", &"level", levels), "write_floats accepts a full column")
	_expect(world.get_field(b, &"plant", &"level") == 0.9 and world.get_field(a, &"plant", &"level") == 0.1,
			"write_floats stores the new values")
	var changes := world.take_changes()
	_expect(Array(changes.changed) == [b], "only the entity whose value changed is listed: %s" % [changes.changed])
	var stages := cols.ints(&"stage")
	stages[cols.indices(PackedInt64Array([c]))[0]] = 4
	_expect(world.write_ints(&"plant", &"stage", stages) and world.get_field(c, &"plant", &"stage") == 4, "write_ints")
	_expect(not world.write_floats(&"plant", &"level", PackedFloat64Array([1.0])), "a wrong length is refused")
	_expect(not world.write_floats(&"plant", &"stage", cols.floats(&"level")), "an int column is not a float column")
	_expect(not world.write_floats(&"nothing", &"level", PackedFloat64Array()), "a missing component is refused")


## Batch writes join the change list the same way single writes do.
func _test_batch_changes() -> void:
	var world := SimWorld.new()
	world.define_columns(&"plant", FIELDS)
	var ids: Array[int] = []
	for i in 5:
		ids.append(world.spawn({&"plant": {&"level": 0.5}}))
	world.take_changes()
	var fresh := world.spawn({&"plant": {&"level": 0.5}})
	world.set_field(ids[3], &"plant", &"stage", 1)
	var levels := world.columns(&"plant").floats(&"level")
	for i in levels.size():
		levels[i] += 0.1
	world.write_floats(&"plant", &"level", levels)
	world.write_floats(&"plant", &"level", levels)
	levels[0] += 0.1
	world.write_floats(&"plant", &"level", levels)
	world.despawn(ids[2])
	var changes := world.take_changes()
	_expect(Array(changes.spawned) == [fresh] and Array(changes.despawned) == [ids[2]], "spawned and despawned as usual")
	_expect(Array(changes.changed) == [ids[3], ids[0], ids[1], ids[4]],
			"single writes first, then batch writes in ID order, without spawned or despawned: %s" % [changes.changed])
	_expect(changes.components_changed(ids[1]) == [&"plant"], "components_changed sees a batch write")
	_expect(changes.components_changed(fresh).is_empty(), "a new entity lists no changed components")
	_expect(world.take_changes().is_empty(), "the next set starts empty")


func _test_save_shape() -> void:
	var rows := _build(false)
	var cols := _build(true)
	var saved := cols.to_data()
	_expect(JSON.stringify(saved) == JSON.stringify(rows.to_data()), "to_data has the same shape as rows")
	var loaded := SimWorld.new()
	loaded.define_columns(&"plant", FIELDS)
	_expect(loaded.load_data(JSON.parse_string(JSON.stringify(saved))), "load JSON into a columnar world")
	_expect(loaded.columns(&"plant").size() == 2, "loaded rows go into the columns")
	_expect(loaded.get_component(2, &"plant") == cols.get_component(2, &"plant"), "loaded values match, types included")
	# rng_state is a 64-bit int that JSON numbers cannot hold exactly; the
	# world save (#9) has to store it another way. Compare the rest.
	var resaved := loaded.to_data()
	resaved.erase("rng_state")
	var original := saved.duplicate()
	original.erase("rng_state")
	_expect(JSON.stringify(resaved) == JSON.stringify(original), "save, load and save again is identical")
	var again := SimWorld.new()
	again.define_columns(&"plant", FIELDS)
	again.load_data(saved)
	_expect(again.columns(&"plant") != null, "columns survive load_data")
