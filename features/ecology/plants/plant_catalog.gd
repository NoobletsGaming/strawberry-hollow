class_name PlantCatalog
extends RefCounted

## Plant definitions by their stable `id`. Given to the plant rules when they
## are installed. An entity whose `identity.def` is not here is left as it is,
## so a save from a build with more plants keeps those plants untouched.

## The definitions every world gets. Listed, not scanned, so they load the
## same from an exported pack.
const DEFAULT_DEFS: Array[PlantDef] = [
	preload("res://features/ecology/plants/defs/meadow_flower.tres"),
]

var _defs: Dictionary[StringName, PlantDef] = {}


## A catalogue of `DEFAULT_DEFS`.
static func default() -> PlantCatalog:
	var catalog := PlantCatalog.new()
	for def in DEFAULT_DEFS:
		catalog.add(def)
	return catalog


## Add a definition. Returns false, adding nothing, if it is unusable or its id
## is taken.
func add(def: PlantDef) -> bool:
	if def == null or def.problem() != "":
		push_error("PlantCatalog: unusable definition %s: %s" % [def, def.problem() if def else "null"])
		return false
	if _defs.has(def.id):
		return false
	_defs[def.id] = def
	return true


## The definition with this id, or null.
func find(def_id: StringName) -> PlantDef:
	return _defs.get(def_id)


func ids() -> Array[StringName]:
	var found: Array[StringName] = []
	found.assign(_defs.keys())
	return found
