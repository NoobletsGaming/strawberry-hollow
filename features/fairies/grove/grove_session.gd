class_name GroveSession
extends Node

## Authoritative visit state for First Steps Grove encounters.
## Keeps local camera/opening perception separate from shared world facts
## so reloading or late arrival reconstructs settled state cleanly.

enum PorterPhase {
	WORKING,
	STRAIN_SLIP,
	HOIST_SETTLE,
	SETTLED,
}

# Shared world facts for the active grove session
var porter_phase: int = PorterPhase.WORKING
var berry_on_shelf: bool = false
var spider_cycle_count: int = 0
var bee_pollen_cycle_count: int = 0
var square_phase: StringName = &"working_morning"

# Local-only visit state (never forced onto remote avatars)
var opening_reveal_completed: bool = false


func set_porter_phase(next_phase: int) -> bool:
	if next_phase < porter_phase:
		return false
	porter_phase = next_phase
	if porter_phase >= PorterPhase.SETTLED:
		berry_on_shelf = true
	return true


func mark_opening_reveal_completed() -> void:
	opening_reveal_completed = true


func record_spider_cycle() -> void:
	spider_cycle_count += 1


func record_bee_pollen_cycle() -> void:
	bee_pollen_cycle_count += 1


func get_snapshot() -> Dictionary:
	return {
		"porter_phase": porter_phase,
		"berry_on_shelf": berry_on_shelf,
		"spider_cycle_count": spider_cycle_count,
		"bee_pollen_cycle_count": bee_pollen_cycle_count,
		"square_phase": String(square_phase),
	}


func apply_snapshot(snap: Dictionary) -> void:
	porter_phase = clampi(int(snap.get("porter_phase", PorterPhase.WORKING)), PorterPhase.WORKING, PorterPhase.SETTLED)
	berry_on_shelf = bool(snap.get("berry_on_shelf", porter_phase >= PorterPhase.SETTLED))
	spider_cycle_count = maxi(0, int(snap.get("spider_cycle_count", 0)))
	bee_pollen_cycle_count = maxi(0, int(snap.get("bee_pollen_cycle_count", 0)))
	square_phase = StringName(str(snap.get("square_phase", "working_morning")))
