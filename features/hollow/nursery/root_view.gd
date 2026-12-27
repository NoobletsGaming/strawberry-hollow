extends RefCounted
## One decision before Chibi bends. Movement, input and the spring arm stay
## with the player. +Z is her reaching direction, origin at the soil.
const SLING := preload("res://features/hollow/nursery/soil_sling.gd")
const MOVE := preload("res://features/hollow/nursery/transplant.gd")
const RIM := Vector3.UP * MOVE.PLOT.DIRT
var _eye: Camera3D
var _lens: Camera3D
var _saved := Transform3D.IDENTITY
var _saved_fov := 0.0
var _station := Transform3D.IDENTITY
var _first := Transform3D.IDENTITY
var _aim := Vector3.ZERO
var _offset := Vector3.ZERO
var _angle := 0.0
var _length := 0.0


static func _crosses(eye: Vector3, point: Vector3, center: Vector3, radius: float) -> bool:
	var ray := eye - point
	var t := (center - point).dot(ray) / maxf(0.0001,ray.length_squared())
	return t > 0.0 and t < 1.0 and (point + ray*t).distance_squared_to(center) < radius*radius


## Conservative volumes for the folded torso and hair as she kneels.
## Test the tips of the two loops and the space the forearms move through.
static func obscured(eye: Vector3) -> bool:
	var chest := Vector3(0,0.325,-0.222)
	var fold := Vector3(0,0.205,-0.025)
	return _crosses(eye,RIM+SLING.GRIP_L,chest,0.176) \
		or _crosses(eye,RIM+SLING.GRIP_R,chest,0.176) \
		or _crosses(eye,fold,chest,0.166) \
		or _crosses(eye,fold,Vector3(0,0.635,-0.16),0.247)


static func _live(camera: Camera3D) -> bool:
	return is_instance_valid(camera) and camera.is_inside_tree() and not camera.is_queued_for_deletion()


func begin(garden: Node, task: MOVE) -> void:
	release()
	if not task.active or task.phase not in [&"lift",&"place",&"mend"] or not task.is_visible_in_tree() \
			or not is_instance_valid(task._pivot) or not task._pivot.is_visible_in_tree():
		return
	var opening: Node = garden.route.opening
	var eye: Camera3D = opening.gameplay_camera
	var lens: Camera3D = opening.sequence_camera
	if not _live(eye) or not _live(lens) or eye == lens or lens.current or not eye.current \
			or eye.get_viewport() != lens.get_viewport() or eye.get_viewport().get_camera_3d() != eye \
			or eye.projection != Camera3D.PROJECTION_PERSPECTIVE or lens.projection != eye.projection \
			or lens.keep_aspect != eye.keep_aspect or lens.near > 0.20 or lens.far < 5.0:
		return
	_station = task.global_transform * Transform3D(task._mark.basis,task.focus)
	_first = _station.affine_inverse() * eye.global_transform
	if not _first.is_finite() or not eye.is_position_in_frustum(_station * RIM) or not obscured(_first.origin):
		return
	_aim = Vector3(0,0.43 if task.phase == &"mend" else 0.54,-0.15)
	var distance := _first.origin.distance_to(_aim)
	if distance < 1.05 or distance > 4.25:
		return
	# Stay on the player's side of the stalk. A low three-quarter angle
	# separates the two hands in depth without crossing the line of action.
	var side := -1.0 if _first.origin.x < 0.0 else 1.0
	_offset = Vector3(1.79*side,0.49,0.36)
	var bank: Vector3 = _station.affine_inverse() * garden.terrain.reed_bank.global_position
	bank.y = 0.0
	var end := _aim + _offset
	end.y = 0.0
	if Geometry3D.get_closest_point_to_segment(bank,Vector3.ZERO,end).distance_to(bank) < 0.66:
		_offset.z = 0.05
		end.z = _aim.z + _offset.z
		if Geometry3D.get_closest_point_to_segment(bank,Vector3.ZERO,end).distance_to(bank) < 0.66:
			return
	var size := eye.get_viewport().get_visible_rect().size
	var aspect := size.x / maxf(1.0,size.y)
	_angle = clampf(rad_to_deg(2.0*atan(0.68/maxf(0.1,aspect*1.55))),48.5,72.0)
	_length = float(MOVE.LENGTH[task.phase])
	_eye = eye
	_lens = lens
	_saved = lens.transform
	_saved_fov = lens.fov
	lens.global_transform = eye.global_transform
	lens.fov = eye.fov
	lens.make_current()


func frame(t: float) -> void:
	if _lens == null:
		return
	if not _live(_eye) or not _live(_lens) or not _lens.current:
		release()
		return
	# Two eased arcs and a quiet hold at contact. Orbit the point of
	# interest to keep the path clear of the near shoulder on a turn.
	var u := smoothstep(0.0,0.81,t) * smoothstep(0.0,0.74,_length-t)
	var back := _first.basis.z
	var yaw := lerp_angle(atan2(back.x,back.z),atan2(_offset.x,_offset.z),u)
	var angle := lerpf(asin(clampf(back.y,-1.0,1.0)),asin(_offset.normalized().y),u)
	var orbit := Basis.from_euler(Vector3(-angle,yaw,0))
	var radius := _first.origin.distance_to(_aim)
	var center := (_first.origin - back*radius).lerp(_aim,u)
	var spot := center + orbit.z*lerpf(radius,_offset.length(),u)
	_lens.global_transform = _station * Transform3D(orbit,spot)
	_lens.fov = lerpf(_eye.fov,_angle,u)


func release() -> void:
	if is_instance_valid(_lens):
		if _live(_lens) and _lens.current and _live(_eye):
			_eye.make_current()
		_lens.transform = _saved
		_lens.fov = _saved_fov
	_lens = null
	_eye = null
