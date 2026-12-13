extends RefCounted

## Game-owned `/lan` handler. `open` and `close` send the same request as the
## Strawberry tab's Open to LAN and Close LAN buttons, through the HUD, so the
## console never drives the transport by a separate path.

const ResultScript := preload("res://addons/sh_console/types/sh_console_result.gd")
const USAGE := "Usage: /lan status | open | close"
## Opening binds on the next frame; wait this long for the result.
const OPEN_RESULT_FRAMES := 30

var _hud: TouchControlsHUD
var _lan: Node


func bind(hud: TouchControlsHUD, lan: Node) -> void:
	_hud = hud
	_lan = lan


## Empty when `/lan` may run. Guests never control the host's session.
func denial_reason() -> String:
	if not is_instance_valid(_lan) or not _lan.has_method("hosting_snapshot"):
		return "LAN is unavailable in this build."
	if bool(_lan.call("is_guest")):
		return "Only the host can open or close LAN."
	return ""


func execute(_context: Variant, arguments: PackedStringArray) -> ShConsoleResult:
	var reason := denial_reason()
	if not reason.is_empty():
		return ResultScript.failure(reason)
	if arguments.size() != 1:
		return ResultScript.failure(USAGE)
	match String(arguments[0]).to_lower():
		"status":
			return ResultScript.success(status_text())
		"open":
			return await _open()
		"close":
			return _close()
	return ResultScript.failure(USAGE)


func status_text() -> String:
	var snapshot: Dictionary = _lan.call("hosting_snapshot")
	var state := StringName(str(snapshot.get("state", &"solo")))
	var hosting_reason := str(snapshot.get("reason", ""))
	var region := str(snapshot.get("region_id", ""))
	var guests := 0
	for entry: Variant in _lan.call("roster_snapshot"):
		if entry is Dictionary and not bool(entry.get("local", false)) \
				and bool(entry.get("connected", false)):
			guests += 1
	var parts: PackedStringArray = [
		"LAN %s" % state,
		"region %s" % (region if not region.is_empty() else "none"),
		"port %d" % int(snapshot.get("port", 0)),
		"listening %s" % ("yes" if bool(_lan.call("is_host")) else "no"),
		"guests %d" % guests,
	]
	if not hosting_reason.is_empty():
		parts.append("reason %s" % hosting_reason)
	return " · ".join(parts) + "."


func _open() -> ShConsoleResult:
	var snapshot: Dictionary = _lan.call("hosting_snapshot")
	if StringName(str(snapshot.get("state", &""))) == &"open":
		return ResultScript.success("Already open to LAN. " + status_text())
	if str(snapshot.get("region_id", "")).is_empty():
		return ResultScript.failure("This level cannot be opened to LAN.")
	if not _request(true):
		return ResultScript.failure("The Strawberry tab controls are unavailable.")
	var tree := _lan.get_tree()
	for _frame in OPEN_RESULT_FRAMES:
		if StringName(str(_lan.get("hosting_state"))) != &"starting":
			break
		await tree.process_frame
	var state := StringName(str(_lan.get("hosting_state")))
	if state == &"open":
		return ResultScript.success("Opened to LAN. " + status_text())
	if state == &"starting":
		return ResultScript.success("Still opening to LAN. Check /lan status.")
	return ResultScript.failure("Could not open to LAN. " + status_text())


func _close() -> ShConsoleResult:
	var state := StringName(str(_lan.get("hosting_state")))
	if state not in [&"open", &"starting"]:
		return ResultScript.failure("LAN is not open. " + status_text())
	if not _request(false):
		return ResultScript.failure("The Strawberry tab controls are unavailable.")
	if StringName(str(_lan.get("hosting_state"))) != &"solo":
		return ResultScript.failure("LAN stays open until the region change finishes.")
	return ResultScript.success("Closed LAN. " + status_text())


func _request(open: bool) -> bool:
	if not is_instance_valid(_hud) or not _hud.has_signal("lan_hosting_requested"):
		return false
	_hud.lan_hosting_requested.emit(open)
	return true
