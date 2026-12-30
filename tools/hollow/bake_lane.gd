extends SceneTree
## Author municipal scenery against the same surveyed terrain used at runtime.
## Run with the renderer in a disposable launch profile. All artwork and glazing are
## generated in local mesh space and no game save or imported artwork is read.
const JOIN := preload("res://tools/hollow/street/town.gd")
const LIME := preload("res://features/hollow/art/limewash.gdshader")
const OUTPUT := "res://features/hollow/art/lane.scn"
var data: Object
var rng := RandomNumberGenerator.new()
var lime := ShaderMaterial.new()
var town := Node3D.new()
var vertices := 0

func _initialize() -> void:
	call_deferred("_go")

func _go() -> void:
	# A dummy rendering server discards the MultiMesh transform buffers.
	if DisplayServer.get_name() == "headless":
		push_error("Use a rendering profile to build the street.")
		quit(2)
		return
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.make_current()
	var terrain := preload("res://levels/act_i/terrain.tscn").instantiate()
	root.add_child(terrain)
	await physics_frame
	await process_frame
	town.name = "LakeAndLane"
	data = terrain.get("data")
	rng.seed = 6923498
	lime.shader = LIME
	_neighbours()
	# Low fronts in the northwest at the start of the ride, then just a few
	# windows visible through taller trees on the long shore and across town.
	_blocks(Vector2(-166,-127),Vector2(-105,-127),2,4,.001,true)
	_blocks(Vector2(-161,-141),Vector2(-45,-141),2,5,.0,false)
	_blocks(Vector2(-164,46),Vector2(-164,-51),2,4,PI*.5,false)
	_blocks(Vector2(-151,55),Vector2(-71,55),3,5,PI,false)
	_blocks(Vector2(-71,58),Vector2(24,63),3,5,PI,false)
	_blocks(Vector2(23,67),Vector2(109,62),3,4,PI,false)
	_blocks(Vector2(-74,-54),Vector2(-14,-54),2,4,.0,false)
	_blocks(Vector2(-10,-62),Vector2(78,-62),3,5,.0,false)
	preload("res://tools/hollow/street/verge.gd").new().build(town,data,lime)
	for n in town.get_children():
		n.owner = town
	var out := PackedScene.new()
	var err := out.pack(town)
	if err == OK and vertices > 6000:
		err = ResourceSaver.save(out,OUTPUT,ResourceSaver.FLAG_COMPRESS)
	else:
		err = FAILED
	print("Lake and lane. ",town.get_child_count()," surfaces, ",vertices," vertices. ",error_string(err))
	town.free()
	terrain.queue_free()
	await process_frame
	quit(err)

func _blocks(a: Vector2,b: Vector2,low: int,high: int,angle: float,near: bool) -> void:
	var styles := JOIN.new()
	styles.rng.seed = rng.randi()
	var count := roundi(a.distance_to(b)/10.5)
	var step := a.distance_to(b)/count
	var code := rng.randi_range(0,6)
	for i in count:
		var pos := a.lerp(b,(i+.5)/count) + Vector2(sin(angle),cos(angle))*rng.randf_range(-1.4,1.4)
		if near and pos.x < -138. and pos.x > -155.:
			continue
		if not near and i%4==2 and rng.randf()<.76:
			continue
		var p := Vector3(pos.x,.0,pos.y)
		p.y = data.get_height(p) - .34
		if not is_finite(p.y):
			continue
		var width := step*rng.randf_range(.78,.96)
		code += rng.randi_range(1,3)
		styles.apartment(p,angle,rng.randi_range(low,high),width,code,near)
	var row := styles.finish(town,"Shoreline%d" % town.get_child_count(),lime,near)
	row.visibility_range_end = 151. if near else 238.
	row.visibility_range_end_margin = 8.
	vertices += styles.vertices.size()

func _neighbours() -> void:
	var site := 0
	for xy in [Vector2(-39,7),Vector2(-29,7),Vector2(-19,4.88),Vector2(-45,-1),Vector2(-32,-4),Vector2(-20,-6)]:
		var model := JOIN.new()
		model.rng.seed = rng.randi()
		model.cottage(Vector3(xy.x,.0,xy.y),site)
		var house := model.finish(town,"Number%d" % (site+1),lime)
		house.visibility_range_end = 116.
		house.visibility_range_end_margin = 4.0
		vertices += model.vertices.size()
		site += 1
