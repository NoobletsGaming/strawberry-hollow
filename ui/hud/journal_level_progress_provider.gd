class_name JournalLevelProgressProvider
extends RefCounted

## Level-owned area heading exposed through the HUD binding.

const EMPTY_AREA_NAME := "Area unavailable"

var _area_name := EMPTY_AREA_NAME


func _init(area_name: String = EMPTY_AREA_NAME) -> void:
	_area_name = _normalized_area_name(area_name)


func get_area_name() -> String:
	return _area_name


func _normalized_area_name(area_name: String) -> String:
	var normalized := area_name.strip_edges()
	return EMPTY_AREA_NAME if normalized.is_empty() else normalized
