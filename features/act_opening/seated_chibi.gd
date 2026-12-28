extends RefCounted
## Shared presentation for Chibi in the seated opening scenes.

const Outfit := preload("res://features/act_opening/chibi_outfit.gd")
const Shapes := preload("res://features/act_opening/ride_shapes.gd")
const HeroFaceScript := preload("res://features/character/hero_face.gd")

var _face: HeroFaceScript
var _face_values := Vector3(-1, -1, -1)


func setup(actor: Node3D, model: Node3D, rig: Skeleton3D) -> void:
	Outfit.hide_adventure_gear(model)
	_face = HeroFaceScript.new()
	_face.name = "HeroFace"
	actor.add_child(_face)
	_face.automatic_blink = false
	_face.transition_seconds = 0.0
	_face.set_process(false)
	_face.bind(model)
	_face_values = Vector3(-1, -1, -1)
	if rig == null:
		return
	for side in ["_l", "_r"]:
		var idx := rig.find_bone("foot" + side)
		if idx < 0:
			continue
		var socket := BoneAttachment3D.new()
		rig.add_child(socket)
		socket.bone_name = "foot" + side
		var sock := Shapes.oval(socket, Vector3.ZERO, Vector3.ONE, Color("#e8dfc9"))
		var rest := rig.get_bone_global_rest(idx)
		sock.transform = rest.affine_inverse() * Transform3D(Basis.IDENTITY, rest.origin + Vector3(0, -0.018, 0.038))
		sock.scale = Vector3(0.105, 0.078, 0.185)


func update_face(happy: float, worried: float, time: float) -> void:
	if _face == null:
		return
	# A short, repeatable blink follows the scene clock, including when seeking.
	var blink := 1.0 - smoothstep(0.0, 0.09, absf(fposmod(time + 0.4, 5.7) - 2.1))
	var values := Vector3(happy, worried, blink)
	if values.is_equal_approx(_face_values):
		return
	_face_values = values
	_face.set_control("Happy", happy)
	_face.set_control("Worried", worried)
	_face.set_control("Blink", blink)
	_face.advance_face(0.0)
