class_name WorldSaveService
extends WorldService

## The world's records: a `sh_save` world scope at `user://worlds/<world_id>/`,
## open exactly as long as the session. Services and the level register their
## records in it (`WorldSaveService.of(session).scope.register(...)`).
##
## It passes the `SaveHub` moments `close`, `exit`, `background` and
## `interval` to `session.save()`, and writes the scope when the session saves.
## `scene_changed` is not passed on: it arrives after the old level, and its
## session, are gone, so the session saves itself with `level_exit` as it
## leaves the tree, and the scope is closed straight after.
##
## A LAN guest's scope has no authority, so host-only records (the room, the
## simulation) are neither read nor written there. `LivingWorld` passes the
## hub in; without one (some tests) the scope still works, but no moments
## reach it.

const SaveHubScript := preload("res://addons/sh_save/save_hub.gd")
const FORWARDED: Array[StringName] = [&"close", &"exit", &"background", &"interval"]

## The world's records. Open from `_attach` until `_close`.
var scope: SaveScope

var _hub: SaveHubScript
var _adventure_id := ""
var _role_has_authority := true
var _writes_enabled := true


func _init(hub: SaveHubScript, adventure_id := "") -> void:
	_hub = hub if is_instance_valid(hub) else null
	_adventure_id = adventure_id


static func of(world_session: WorldSession) -> WorldSaveService:
	return world_session.get_service(WorldSaveService) as WorldSaveService if world_session != null else null


func _attach(world_session: WorldSession) -> void:
	_role_has_authority = world_session.role != WorldSession.Role.GUEST
	var scope_id := String(world_session.world_id)
	if not _adventure_id.is_empty():
		scope_id = "adventures/%s/levels/%s" % [_adventure_id, scope_id]
	if _hub != null:
		scope = _hub.open_world(StringName(scope_id), _role_has_authority and _writes_enabled)
		_hub.moment.connect(_on_moment)
	else:
		scope = SaveScope.new("user://worlds".path_join(scope_id),
			_role_has_authority and _writes_enabled)
	world_session.role_changed.connect(_on_role_changed)


## Temporarily suppress world-scope writes while a disposable playtest is live.
## Role changes remain authoritative and are combined with this local gate.
func set_writes_enabled(enabled: bool) -> void:
	_writes_enabled = enabled
	if scope != null:
		scope.authority = _role_has_authority and _writes_enabled


func _save(reason: StringName) -> void:
	if scope != null:
		scope.save(reason)


func _close() -> void:
	if is_instance_valid(_hub):
		if _hub.moment.is_connected(_on_moment):
			_hub.moment.disconnect(_on_moment)
		_hub.close_world(scope)
	elif scope != null:
		scope.close(&"level_exit")
	if session != null and session.role_changed.is_connected(_on_role_changed):
		session.role_changed.disconnect(_on_role_changed)
	scope = null
	_hub = null


func _on_moment(reason: StringName) -> void:
	if session != null and FORWARDED.has(reason):
		session.save(reason)


func _on_role_changed(role: WorldSession.Role) -> void:
	_role_has_authority = role != WorldSession.Role.GUEST
	if scope != null:
		scope.authority = _role_has_authority and _writes_enabled
