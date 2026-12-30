extends "res://features/hollow/meadow/palms.gd"
## The shared kneeling clip drives both arms. The fork tightens the
## nearest real rail and then the edge of the first board.
const FIX := preload("res://features/hollow/glen/land/bridge_repair.gd")
var span := 0.0
var gap := INF
var contact := Vector3.INF

func _bind(task: Node3D, hand: Vector3, p: float) -> void:
	var size := _span(p,.158,.25,.742,.816)
	var tool: Node3D = task._batten
	tool.visible = size > .001
	if not tool.visible:
		return
	var rail := FIX.hand_target(0,0,span,0).origin
	var plank := FIX.hand_target(0,2,span,1).origin
	var offset := .5*CROSSBAR
	contact = rail.lerp(plank,smoothstep(.21,.34,span))
	var handle: Vector3 = hand + task._mark.basis.x*offset
	var ready: Vector3 = handle + task._mark.basis * Vector3(.0,.13,.38)
	var end := ready.lerp(contact,_span(p,.23,.375,.714,.789))
	var ray := end-hand
	var yaw := atan2(ray.x,ray.z) - asin(clampf(offset/maxf(.06,Vector2(ray.x,ray.z).length()),-.97,.97))
	var shaft := ray-Basis(Vector3.UP,yaw).x*offset
	var axes := Basis.looking_at(-shaft.normalized(),Vector3.UP).scaled_local(Vector3(size,size,size*shaft.length()/.50))
	tool.transform = Transform3D(axes,hand+axes.x*offset)
	gap = (tool.transform*(Vector3.BACK*.50)).distance_to(contact)
