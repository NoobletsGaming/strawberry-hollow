class_name BuildRecord
extends SaveParticipant

## A `BuildLayout` as an `sh_save` record: register it in the world scope of
## the level it belongs to, and the arrangement saves with that world. The
## layout keeps its own ids and its own `version` inside the record; a save
## the layout cannot load (garbled, newer, or naming an item this build lacks)
## fails `_check`, so it is set aside and never copied over a good backup.
##
## Host-only: a LAN guest never writes a host's room.

var layout: BuildLayout
## A disposable editor playtest can keep periodic world saves at the baseline.
var snapshot_override: Variant = null
## Told after every write; false means the previous save is still on disk.
signal saved(ok: bool)


func _init(build_layout: BuildLayout, record_key: StringName = &"building") -> void:
	layout = build_layout
	key = record_key
	version = BuildLayout.SAVE_VERSION
	host_only = true


func _save_data() -> Dictionary:
	if snapshot_override != null:
		return (snapshot_override as Dictionary).duplicate(true)
	return layout.to_data()


func _load_data(data: Variant, _loaded: SaveLoad) -> void:
	if data != null:
		layout.load_data(data)


func _check(data: Dictionary) -> String:
	return "" if layout.accepts(data) else "the arrangement does not load"


func _written(ok: bool) -> void:
	saved.emit(ok)
