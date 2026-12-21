extends Node

## Volatile, app-wide developer opt-in. The press counter and permission reset
## naturally when the game process starts again.

signal developer_mode_enabled
signal lan_enabled_changed(enabled: bool)

const PRESSES_TO_ENABLE := 3

var developer_mode_enabled_state := false
var title_berry_press_count := 0
var _lan_enabled := false


## Counts one deliberate press from the title's BerryButton. Returns true only
## for the press that enables developer mode.
func record_title_berry_press() -> bool:
	if developer_mode_enabled_state:
		return false
	title_berry_press_count += 1
	if title_berry_press_count < PRESSES_TO_ENABLE:
		return false
	developer_mode_enabled_state = true
	developer_mode_enabled.emit()
	return true


func is_developer_mode_enabled() -> bool:
	return developer_mode_enabled_state


## A title visit is the unit for the hidden press sequence. Keep an enabled
## developer session enabled if the player leaves and returns to the title.
func reset_partial_title_berry_presses() -> void:
	if not developer_mode_enabled_state:
		title_berry_press_count = 0


## LAN is a separate opt-in for this process, available after developer unlock.
func is_lan_enabled() -> bool:
	return developer_mode_enabled_state and _lan_enabled


func set_lan_enabled(value: bool) -> bool:
	if value and not developer_mode_enabled_state:
		return false
	if _lan_enabled == value:
		return true
	var lan := get_node_or_null("/root/ColonyLan")
	if not value and lan != null:
		var connection := StringName(lan.get("connection_state"))
		if bool(lan.call("is_host")) or StringName(lan.get("hosting_state")) == &"starting" \
				or connection not in [&"disconnected", &"failed"]:
			return false
	_lan_enabled = value
	lan_enabled_changed.emit(value)
	return true
