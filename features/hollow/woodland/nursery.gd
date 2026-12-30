extends RefCounted
## Native resource cache for the fixed silhouettes at the log. Regenerate
## with tools/hollow/bake_woodland.gd after changing a form or its seed.
const SET := preload("res://features/hollow/woodland/specimens.gd")
const ROOT := "res://features/hollow/woodland/grown/"
var sculpt := false
var library := {}
var quantities := {}
var hits := 0
var faults := 0

func models(label: String) -> Array:
	if library.has(label):
		return library[label]
	if sculpt:
		return []
	var path := ROOT+label+".res"
	if not ResourceLoader.exists(path):
		return []
	var record := ResourceLoader.load(path) as SET
	if not record or record.specimen!=label:
		return []
	hits+=1
	library[label]=record.forms
	return record.forms

func remember(label: String, meshes: Array) -> void:
	faults+=1
	library[label]=meshes
	if not sculpt:return
	var record:=SET.new()
	record.forms=meshes
	record.specimen=label
	var vertices:=0
	for model: ArrayMesh in meshes:
		assert(model and model.get_surface_count()==1 and not model.surface_get_material(0))
		vertices+=model.surface_get_array_len(0)
	var result:=ResourceSaver.save(record,ROOT+label+".res",ResourceSaver.FLAG_COMPRESS)
	if result!=OK:
		push_error("Cannot bake "+label+" "+error_string(result))
		return
	quantities[label]=vertices
	print("STUDY ",label," vertices=",vertices," forms=",meshes.size())
