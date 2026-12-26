extends Node3D
## Finishes for the family home. All coordinates are local survey metres.
## Apply to instances only. The same imported furniture may be used elsewhere.

const SURFACE = preload("res://features/houses/family_house/hearth/daylight.gdshader")
const FIELD = preload("res://features/houses/family_house/hearth/bounce.res")
const STYLING = preload("res://features/houses/family_house/hearth/objects.gd")
const RECEIVERS = ["Shell", "UpperFloor", "Stairs"]
const FINISHES = {
	"Honey oak":1, "Oak sunlit edges":1, "Oak end grain":1, "Walnut":1,
	"Quiet growth rings":1, "Oak grain":1, "Grain":1, "GrainDark":1,
	"Butter yellow quilt":5, "Quilt binding":4, "Warm ivory linen":4,
	"Cream wool":4, "Sage woven upholstery":4, "Sage piping":4,
	"Oat linen":4, "Wool ribs":4, "Brushed nickel":6, "Aged brass":6,
	"Brass":6, "Glass":6, "Smoky oven glass":6, "Warm opal glass":11,
}
const COLOURS = {
	"Butter yellow quilt":"ffcd58", "Quilt binding":"dd9038", "Honey oak":"bf7146",
	"Oak sunlit edges":"df9257", "Oak end grain":"9b5239", "Sage woven upholstery":"8ea18a",
	"Sage piping":"bcc497", "Cream wool":"ffdfb0", "Oat linen":"ffebc7",
	"Celadon enamel":"8eae95", "Enamel recessed panel":"709184", "Painted cream":"ffebc7",
	"Warm limestone":"ffeacf", "Aged brass":"eca752", "Kraft cardboard":"d59258"
}
var _materials = {}
var _receivers = []
var _opening
var _sky: MeshInstance3D
var _last_contact = false
var _rig: Skeleton3D
var _soles = []

func _ready():
	var house = get_parent()
	for group in RECEIVERS + ["FrontDoor/entry_arch","InteriorFinish","WallFinishes","Rooms","BedroomDoor","CommonRooms","Bed"]:
		for item in house.get_node(group).find_children("*","MeshInstance3D",true,false):
			_finish(item, group)
	var styling = STYLING.new()
	styling.furnish(self)
	_lamps(house.get_node("InteriorFinish"))
	_opening = house.get_parent().get_parent()
	var staged = is_instance_valid(_opening) and _opening.has_method("player_skeleton")
	set_process(staged and DisplayServer.get_name() != "headless")
	if is_processing():
		_sky = styling.make_sky()
	if staged:
		_finish_carton.call_deferred()

# The opening owns the interactive flaps. Finish only their cardboard and tape,
# leaving all gear, crayon strokes, transforms and visibility under its control.
func _finish_carton():
	if not is_instance_valid(_opening) or not is_instance_valid(_opening.home):
		return
	var home = _opening.home
	var cardboard = {"bd8955":"cd8850","d5a466":"e2a561","99683d":"84452b","ddba82":"f2c883","d6b078":"e8b574"}
	for board in [home.box_root,home.peel]+home.flaps+home.end_flaps:
		for item in board.get_children():
			if item is MeshInstance3D and item.mesh is BoxMesh and item.material_override is StandardMaterial3D:
				var key = item.material_override.albedo_color.to_html(false)
				if cardboard.has(key):
					item.material_override = paint(Color(cardboard[key]),12)

func paint(tint:Color, kind:int) -> ShaderMaterial:
	var key = str(tint.to_html(),"/",kind)
	if _materials.has(key):
		return _materials[key]
	var mat = ShaderMaterial.new()
	mat.shader = SURFACE
	mat.set_shader_parameter("distances",FIELD)
	mat.set_shader_parameter("dye",tint)
	mat.set_shader_parameter("finish",kind)
	if kind in [2,7,10]:
		_receivers.append(mat)
	_materials[key] = mat
	return mat

func _finish(item:MeshInstance3D, group:String):
	var src = item.get_active_material(0) as StandardMaterial3D
	if not src or src.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
		return
	var label = src.resource_name
	var tint = Color(COLOURS[label]) if COLOURS.has(label) else src.albedo_color
	var kind = FINISHES.get(label,0)
	if label in ["Quiet growth rings","Oak grain"]:
		item.hide()
		return
	if group in ["Shell","UpperFloor"]:
		kind = 2
		tint = tint.lerp(Color("d98a58"),.52)
		if label=="Oak end grain":
			tint = Color("b7724b")
	elif group=="Stairs":
		kind = 7 if label!="Painted cream" else 0
	if group=="WallFinishes" and src.albedo_texture:
		var panels = "painted_beadboard" in src.albedo_texture.resource_path
		var mat = paint(Color("88a68b") if panels else Color.WHITE,9 if panels else 3).duplicate()
		mat.set_shader_parameter("paper",src.albedo_texture)
		var s = src.uv1_scale
		var o = src.uv1_offset
		mat.set_shader_parameter("repeat_offset",Vector4(s.x,s.y,o.x,o.y))
		mat.set_shader_parameter("print_weight",.115 if item.position.y>3. else .37)
		item.material_override = mat
		# The orbit can slip just behind the landing paper at both turns.
		# Line the inside of these two solid walls so the lens still sees plaster.
		if item.position.is_equal_approx(Vector3(0,4.5,-7.815)) or item.position.is_equal_approx(Vector3(2.335,4.48,-6.325)):
			var lining = item.duplicate()
			lining.position -= item.basis.z.normalized() * (.034 if item.position.x == 0.0 else .105)
			add_child(lining)
			# At a grazing angle the view runs lengthwise inside the north wall.
			# Short returns close the cavity between paper and plaster.
			if item.position.x == 0.0:
				for i in 10:
					var stop = item.duplicate()
					stop.transform = Transform3D(Basis(Vector3.UP,-PI/2),Vector3(.32+i*.23,4.5,-7.86))
					stop.scale = Vector3(.089,3.,1.)
					add_child(stop)
	else:
		item.material_override = paint(tint,kind)

func _lamps(lights):
	# Practical pools are held within the shell. The exterior sun is shared.
	for pair in [["BedroomWindow",2.1],["KitchenWindow",1.8],["LoungeWindow",2.0],["DiningLight",.76]]:
		var light = lights.get_node(pair[0])
		light.light_energy = pair[1]
		if "Window" in pair[0]:
			light.light_color = Color("fff0d7")
			light.shadow_enabled = true
			light.shadow_blur = 2.5

# The actors own their poses. Sample the visible feet without changing them.
func _process(_delta):
	_sky.visible = _opening.phase in [&"inside", &"box", &"lunch", &"home_complete", &"porch"]
	var child = _opening.runner
	var active = is_instance_valid(child) and child.visible and child.global_position.length_squared() < 144.
	if not active and not _last_contact:
		return
	_last_contact = active
	var away = Vector3(-20,-20,-20)
	var pos = child.global_position if active else away
	var home = _opening.home
	var parents = active and home and home.parents.is_visible_in_tree()
	var left = away
	var right = away
	if active:
		if not is_instance_valid(_rig):
			_rig = _opening.player_skeleton()
			_soles.clear()
			if _rig:
				for bone in [&"foot_l",&"foot_r"]:
					_soles.append([_rig.find_bone(bone),ChibiPosePreset._sole_offset_for_bone(_rig,bone).origin])
		if _rig and _soles[0][0]>=0 and _soles[1][0]>=0:
			left = _rig.global_transform * _rig.get_bone_global_pose(_soles[0][0]) * _soles[0][1]
			right = _rig.global_transform * _rig.get_bone_global_pose(_soles[1][0]) * _soles[1][1]
	for mat in _receivers:
		mat.set_shader_parameter("left_sole",left)
		mat.set_shader_parameter("right_sole",right)
		mat.set_shader_parameter("foot",pos)
		mat.set_shader_parameter("second",home.mum.global_position if parents else away)
		mat.set_shader_parameter("third",home.dad.global_position if parents else away)
