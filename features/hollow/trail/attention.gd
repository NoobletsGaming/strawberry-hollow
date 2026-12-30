extends SkeletonModifier3D
## Chibi listens to the person speaking, even when the player stops to
## explore. The travel motor owns her heading. Story performances on the
## ground, at the map and in the Tree already have their own head marks.
const ACT := preload("res://features/character/finishes/chibi_attending.gd")
var _story: Node
var _face: Node
var _speaker_head := -1
var _rest := 0.
var _last := Vector3.INF
var _pose := {}
var _focus := Vector3.INF
var _move_head := false
var _owns_face := false
var _mode := &"off"
var _watching := false
var _by_nest := false
var _notice := Vector3.INF
var _turn := 0.
var _glance_left := 0.
var _next_glance := 0.


func bind(story:Node, rig:Skeleton3D) -> void:
	name="ChibiListening"
	_story=story
	_face=story.meeting._face
	rig.add_child(self)
	active=false


func _release() -> void:
	_by_nest=false
	if _owns_face:
		ACT.release_face(_face)
		_owns_face=false


func _look_away() -> void:
	if _watching and is_instance_valid(_face) and _face.has_method("clear_control"):
		_face.clear_control("LookLeft")
		_face.clear_control("LookRight")
	_watching=false
	_notice=Vector3.INF
	_glance_left=0.
	_turn=0.
	_next_glance=0.


func reset() -> void:
	_look_away()
	_focus=Vector3.INF
	_release()
	_move_head=false
	_mode=&"off"
	active=false
	_rest=0.
	_last=Vector3.INF
	_pose.clear()


func _eyes() -> Vector3:
	var rig:Skeleton3D=_story.meeting._pip_rig
	if not is_instance_valid(rig):return Vector3.INF
	if _speaker_head<0:_speaker_head=rig.find_bone("head")
	if _speaker_head<0:return Vector3.INF
	return rig.global_transform*rig.get_bone_global_pose(_speaker_head).origin


func _listen(talk:Node, free:bool) -> void:
	_look_away()
	var next: StringName=&"speak" if talk._speaker=="Chibi" else &"listen"
	if _mode!=next:_release()
	_mode=next
	_rest=0.
	_move_head=free
	_focus=_eyes() if free and talk._speaker in ["Chibi","Pip"] else Vector3.INF
	var age:float=talk._length-talk._life
	_pose=ACT.sample(_mode,age,talk.reaction,age)
	var leave:=smoothstep(0.,.32,talk._life)
	for key in ["weight","pitch","roll","gaze"]:_pose[key]*=leave
	active=free
	_owns_face=true
	# The face also updates when the mesh is out of view.
	ACT.apply_face(_face,ACT.face_weights(_pose))


func _notification(what:int) -> void:
	if _by_nest and what in [NOTIFICATION_PAUSED,NOTIFICATION_APPLICATION_PAUSED,
			NOTIFICATION_APPLICATION_FOCUS_OUT,NOTIFICATION_WM_WINDOW_FOCUS_OUT,NOTIFICATION_WM_GO_BACK_REQUEST]:
		reset()


func _listen_by_nest(cue:Dictionary) -> void:
	_look_away()
	if _mode!=cue.mode:_release()
	_by_nest=true
	_mode=cue.mode
	_rest=0.
	_move_head=true
	_focus=cue.focus
	_pose=ACT.sample(_mode,cue.elapsed,cue.tone,cue.age)
	for key in ["weight","pitch","roll","gaze"]:_pose[key]*=cue.weight
	active=true
	_owns_face=true
	ACT.apply_face(_face,ACT.face_weights(_pose))


func advance(dt:float) -> void:
	var route=_story.route
	var talk=_story.talk
	var on_trail:bool=is_instance_valid(route) and route.phase==&"trail"
	var speaking:bool=is_instance_valid(talk) and talk.visible and talk._life>0. and talk._speaker in ["Pip","Chibi"]
	if speaking and (not is_instance_valid(route) or route.phase==&"map"):
		_listen(talk,false)
		return
	if not is_instance_valid(route):
		reset()
		return
	var day=route.day
	var path=route.traversal
	# The morning has dedicated hand poses, including a parcel, carried
	# garden tools and the loom. Leave these alone even when standing still.
	var roam:bool=on_trail or (day._free_hands and path.local_feet.x<22.8 and
		(not day.glen or not day.glen.busy()))
	if not roam or not path.grounded or path._busy() or not _story.opening.gameplay_camera.current:
		reset()
		return
	var here:Vector3=_story.opening.runner.global_position
	var stationary:=_last.is_finite() and here.distance_squared_to(_last)<.0064*dt*dt
	_last=here
	if speaking and on_trail:
		_listen(talk,true)
		return
	if not on_trail and not speaking and stationary:
		var nest=day.get("briar_nest")
		if is_instance_valid(nest) and nest.busy():
			var cue:Dictionary=nest.attention()
			if not cue.is_empty():
				_listen_by_nest(cue)
				return
	_release()
	_rest=_rest+dt if stationary and not _story.opening._is_moving() else 0.
	if _rest<=2.8:
		_look_away()
		_focus=Vector3.INF
		active=false
		_mode=&"off"
		return
	var outfit=_story.opening.gear
	_mode=&"free"
	_move_head=true
	_focus=Vector3.INF
	_pose=ACT.sample(_mode,_rest,&"neutral",-1.,_rest,
		{"goggles":outfit.goggles_worn,"scarf":outfit.has_item(outfit.SCARF)})
	if not on_trail and not speaking and is_instance_valid(day.immersion):
		var point:Vector3=day.immersion.lookout(path.local_feet)
		_watch(path.to_global(point) if point.is_finite() else Vector3.INF,dt)
	else:
		_look_away()
	active=true


# A landing may earn a glance, never a forced turn or a new errand. Let
# her finish adjusting her scarf. Follow one bird until the next phrase,
# then ease back instead of snapping to the partner across the twig.
func _watch(point:Vector3,dt:float) -> void:
	var runner:Node3D=_story.opening.runner
	var eyes:=runner.global_position+Vector3.UP*.71
	var seen:=point.is_finite() and -runner.global_basis.z.normalized().dot(eyes.direction_to(point))>.14
	var busy:float=_pose.get("idle_weight",0.)
	_next_glance=maxf(0.,_next_glance-dt)
	if seen and _next_glance<=0. and not _notice.is_finite() and busy<.08:
		_notice=point
		_glance_left=2.28
		_next_glance=5.62
	if not _notice.is_finite():return
	_glance_left=maxf(0.,_glance_left-dt)
	var close:=seen and point.distance_squared_to(_notice)<1.34
	if close and _glance_left>0.:
		_notice=_notice.lerp(point,1.-exp(-dt*8.1))
	_turn=move_toward(_turn,1. if close and _glance_left>.28 else 0.,dt*2.46)
	if _turn<=0.:
		var delay:=_next_glance
		_look_away()
		_next_glance=delay
		return
	_focus=_notice
	_pose.mode=&"listen"
	_pose.weight*=smoothstep(0.,1.,_turn)*.91*(1.-smoothstep(.06,.48,busy))
	_watching=true


func _process_modification_with_delta(_delta:float) -> void:
	if not _move_head or _mode==&"off" or not is_instance_valid(_story):return
	var gaze:=ACT.apply_pose(get_skeleton(),_pose,_focus)
	if _owns_face:
		ACT.apply_face(_face,ACT.face_weights(_pose,gaze))
	elif _watching:
		# The ordinary face keeps its blink, smile and breathing controls.
		ACT.apply_face(_face,{"LookLeft":maxf(0.,gaze),"LookRight":maxf(0.,-gaze)})
