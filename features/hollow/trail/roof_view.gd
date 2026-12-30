extends Node
## The little shelter has a solid back and an overhanging leaf roof. While
## viewing it from behind, cut away just the upper layers that cross the
## sightline to Chibi. The nest, occupant, posts and floor stay in place.
const NOOK := preload("res://features/hollow/moss/nook.gd")
const SHADOW := GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
var _task: Node
var _cover: Array = []
var _cut := false


func setup(errand: Node) -> void:
	_task=errand
	name="ShelterView"
	process_priority=143
	errand.add_child(self)
	for piece in [_task.nook.branch,_task.nook.cover]+_task.nook.ties:
		_cover.append([piece,piece.cast_shadow])


static func obscured(eye: Vector3, child: Vector3, was: bool) -> bool:
	var end := child+Vector3.UP*.685
	var ray:=end-eye
	if ray.length_squared()<.001:return false
	var mid:=NOOK.BED+Vector3(0.,.924,-.089)
	var reach:=clampf((mid-eye).dot(ray)/ray.length_squared(),0.,1.)
	var offset:=eye+ray*reach-mid
	var radius:=.804 if was else .693
	# Keep the roof when looking across it from above or at the nest
	# with Chibi on the near side. Allow some headroom on either side.
	return Vector3(offset.x,offset.y*1.26,offset.z*1.11).length_squared()<radius*radius


func _process(_dt:float) -> void:
	var opening=_task.opening
	var next:=false
	if is_instance_valid(opening) and _task.is_visible_in_tree() and is_instance_valid(opening.runner) \
			and opening.runner.is_visible_in_tree() and opening.gameplay_camera.is_current():
		var child:Vector3=_task.to_local(opening.runner.global_position)
		if child.distance_squared_to(NOOK.BED)<24.:
			next=obscured(_task.to_local(opening.gameplay_camera.global_position),child,_cut)
	if next==_cut:return
	_cut=next
	for row in _cover:
		row[0].cast_shadow = SHADOW if _cut else row[1]
