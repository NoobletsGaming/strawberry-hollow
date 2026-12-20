class_name DeveloperBuild
extends Node

const GroundLayout := preload("res://features/building/layout/ground_build_layout.gd")
const Catalog := preload("res://features/building/build_catalog.gd")

## The shared, solo developer Arrange host for a playable level.
## Each world owns its own record; the original bedroom retains its own builder.
var layout := GroundLayout.new()
var builder: Builder
var build_view: BuildView
var record: BuildRecord

var _runner: ChibiPlayer
var _session: WorldSession
var _world: BuildWorld
var _save_failed := false
var _disposable_snapshot: Dictionary = {}


func setup(runner: ChibiPlayer, session: WorldSession, hud: TouchControlsHUD = null) -> void:
	if build_view != null or runner == null or session == null:
		return
	_runner = runner
	_session = session
	_world = BuildWorld.new()
	_world.name = "Arrangement"
	add_child(_world)
	layout.setup(runner, _world)
	var offered: Array[StringName] = []
	for item in Catalog.ITEMS:
		layout.add_def(item)
		offered.append(item.id)
	var save_service := WorldSaveService.of(session)
	if save_service != null and save_service.scope != null:
		record = BuildRecord.new(layout, &"developer_build")
		if not save_service.scope.register(record):
			record = null
	_world.setup(layout)
	build_view = BuildView.new()
	build_view.name = "BuildView"
	add_child(build_view)
	build_view.setup(runner, hud, Rect2(), null)
	builder = Builder.new()
	builder.name = "Builder"
	add_child(builder)
	builder.setup(layout, _world, build_view, offered)
	if record != null and record.load_result == SaveLoad.Result.BACKUP:
		builder.warning = "The previous arrangement was restored from backup."
	elif record != null and record.load_result == SaveLoad.Result.UNREADABLE:
		builder.warning = "The saved arrangement could not be read and was kept aside."
	layout.changed.connect(_save)
	set_process(false)
	build_view.entered.connect(func() -> void:
		layout.set_visitor(_runner.get_read_view().get_world_position())
		set_process(true))
	build_view.leaving.connect(func() -> void:
		set_process(false)
		layout.set_visitor(null)
		if _save_failed:
			_save())


func _process(_delta: float) -> void:
	if is_instance_valid(_runner):
		layout.set_visitor(_runner.get_read_view().get_world_position())


func enter() -> ShConsoleResult:
	if not is_inside_tree() or not is_instance_valid(_runner) or not _runner.is_inside_tree() \
			or _session == null or not _session.is_running() or _session.role != WorldSession.Role.LOCAL \
			or build_view == null or record == null:
		return ShConsoleResult.failure("Arrange is unavailable in this world.")
	if build_view.active:
		return ShConsoleResult.failure("Arrange is already open.")
	build_view.focus_on(_runner.get_read_view().get_world_position())
	build_view.enter()
	return ShConsoleResult.success("Arrange opened.") if build_view.active else ShConsoleResult.failure("No gameplay camera is available.")


## Designer playtests can use Arrange without changing the level's durable layout.
func begin_disposable_playtest() -> void:
	if _disposable_snapshot.is_empty():
		_disposable_snapshot = layout.to_data()
		if record != null:
			record.snapshot_override = _disposable_snapshot


func end_disposable_playtest() -> void:
	if _disposable_snapshot.is_empty():
		return
	reset_disposable_playtest()
	if record != null:
		record.snapshot_override = null
	_disposable_snapshot = {}


func reset_disposable_playtest() -> void:
	if not _disposable_snapshot.is_empty():
		layout.load_data(_disposable_snapshot)


func _save() -> void:
	if record == null or builder == null or not _disposable_snapshot.is_empty():
		return
	_save_failed = not record.save_now()
	if _save_failed:
		builder.warning = "The arrangement could not be saved. It will retry on your next change."
