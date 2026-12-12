extends Node

## Volatile, app-wide developer opt-in. The press counter and permission reset
## naturally when the game process starts again.

signal developer_mode_enabled

const PRESSES_TO_ENABLE := 3

var developer_mode_enabled_state := false
var title_berry_press_count := 0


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
