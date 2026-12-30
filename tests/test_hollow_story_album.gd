extends "res://tests/test_hollow_morning.gd"
## Stage the early approaches, then use the real movement course inherited
## from morning. Reconstruct each scene from disk, including an in-flight
## water drop. No injected stage record or fake home between these pages.
var pages := {}


func _write(index:int, title:String) -> bool:
	var album = scene.album
	var ok:bool=album.slots.manual(index,title)
	if not ok:
		print("SAVE ",index," ",album.problem," ",album.slots.problem," ",scene.trip.problem,
				" place ",album.AT.describe(scene))
	if not _check(ok,"Save "+title):return false
	pages[index] = FileAccess.get_file_as_string(album.slots.path(index))
	return true


func _read_page(index:int, phase:StringName) -> bool:
	if not _check(scene.album.slots.activate(index),"Choose page "+str(index)):return false
	scene.queue_free()
	await scene.tree_exited
	await process_frame
	root.get_node("WorldClock").load_saved()
	scene=_probe_open_slot()
	_refs()
	await physics_frame
	await process_frame
	for key in pages:
		if not _check(FileAccess.get_file_as_string(scene.album.slots.path(key))==pages[key],"Untouched page %s after reading %s"%[key,index]):return false
	return _check(scene.phase==phase and scene.album.owns() and not scene._read_problem,
		"Reconstructed "+String(phase)+" on page "+str(index)+", now "+String(scene.phase))


func _arrival() -> bool:
	scene.advance(57.3)
	for i in 3:
		scene.request_enter()
		scene.advance(1.4)
	scene.set_player_position(scene.PHOTO_MARK)
	scene.photo_pose=&"bunny"
	scene.request_photo_join()
	scene.advance(18.5)
	if not _check(scene.phase==&"inside" and scene.shutter_count==1,"One picture and a new bedroom"):return false
	if not _window():return false
	scene.set_player_position(Vector3(1.65,3.1,-1.68))
	scene.request_home_box()
	scene.advance(6.1)
	scene.set_player_position(Vector3(3.56,.12,-4.23))
	scene.request_interaction(&"lunch")
	scene.advance(33.6)
	if not _check(scene.phase==&"home_complete","A map drawn at lunch"):return false
	if not _window():return false
	scene.set_player_position(Vector3(1.65,3.1,-1.68))
	if not _check(scene.request_interaction(&"prepare"),"Get ready at the box"):return false
	scene.advance(1.4)
	scene.thoughts.refresh()
	if not _check(scene.gear.preparing and not scene.thoughts._active and scene.thoughts.current.is_empty(),"Quiet during dressing"):return false
	scene.advance(4.54)
	scene.thoughts.refresh()
	if not _check(scene.gear.ready_to_leave() and scene.thoughts.current.get("id")=="paper_map","Ready, then the map"):return false
	scene.set_player_position(Vector3(3,.12,-1))
	scene.request_interaction(&"door")
	scene.set_player_position(Vector3(3,.12,3))
	scene.advance(.36)
	if not _check(scene.map_taken and scene.phase==&"departed" and scene.runner.visible,"Take the map to the park"):return false
	scene.set_player_position(Vector3(61.64,.05,5))
	scene.runner.rotation.y=-PI*.5
	scene.advance(1.)
	if not _check(scene.trail.inviting and scene.sequence_camera.current,"One visitor"):return false
	scene.advance(2.55)
	if not _check(scene.trail.invited and scene.trail.invitation_count==1 and player._controls_enabled \
			and absf(angle_difference(scene.runner.rotation.y,-PI*.5))<.05,"Give control back facing down the path"):return false
	scene.set_player_position(Vector3(115,.12,-2)-Vector3(.894427,0,-.447214)*1.6)
	if not _check(scene.request_interaction(&"log"),"Cross the log"):return false
	scene.advance(2.15)
	if not _check(scene.trail.dirt and scene.trail.log_count==1,"A single crossing"):return false
	scene.set_player_position(Vector3(211,.10,-79))
	scene.advance(3.41)
	return _check(scene.phase==&"bank","The bank follows the same walk")


func _window() -> bool:
	var original:Environment=scene.sequence_camera.environment
	scene.set_player_position(Vector3(4.18,3.04,-2.))
	if not _check(scene.request_interaction(&"look_window"),"An invitation to look outside"):return false
	scene.advance(.9)
	if not _check(scene.home.window_view and scene.sequence_camera.current and scene.sequence_camera.fov<42. \
			and not scene.runner.visible,"Look out with the correct horizontal angle"):return false
	scene.advance(3.24)
	return _check(not scene.home.window_view and scene.runner.visible and scene.sequence_camera.environment==original \
			and scene.gameplay_camera.current,"Look away and leave the camera and player free")


func _under_leaf() -> bool:
	if not _write(1,"Beside the ribbon") or not await _read_page(1,&"bank"):return false
	scene.advance(9.2)
	if not _check(scene.phase==&"small" and player._controls_enabled and scene.trail.dirt and scene.gear.ready_to_leave(),"The same traveller below"):return false
	scene.set_player_position(scene.trail.mini_point(190,45,0))
	scene.advance(8.3)
	if not _check(scene.phase==&"meeting","Pip has found me"):return false
	var t:float=scene.meeting.time
	if not _write(2,"The clearing") or not await _read_page(2,&"meeting"):return false
	if not _check(absf(scene.meeting.time-t)<.07 and scene.photo_pose==&"bunny","Same sentence, same photo"):return false
	for i in 850:
		scene.advance(.05)
		if story.phase==&"offer" and story.armed:break
	if not _check(story.phase==&"offer" and story.armed,"Pip offers the dipper"):return false
	_tap(KEY_E)
	scene.advance(1.67)
	for i in 2:
		_tap(KEY_E)
		scene.advance(.65)
	_tap(KEY_E)
	scene.advance(.12)
	if not _write(3,"One last drop") or not await _read_page(3,&"hollow"):return false
	if not _check(story.web.count==2 and not story._landed and story._dip_time>.1,"The last drop is still falling"):return false
	scene.advance(.11)
	if not _check(story.web.count==3 and story.took_dipper and story._landed,"One landing after reopening, no duplicated water"):return false
	_tap(KEY_Q)
	if not _write(4,"Handing it back") or not await _read_page(4,&"hollow"):return false
	if not _check(story.web.count==3 and story._landed and story._waiting_to_return and story._high_note,"After contact the same handback is queued"):return false
	scene.advance(.32)
	if not _check(story.phase==&"return" and story.web.count==3,"Dipper returned exactly once"):return false
	scene.advance(2.64)
	_refs()
	if not _check(is_instance_valid(route) and route.phase==&"map" and route.silk.count==3,"Three drops stay in the web"):return false
	if not _write(4,"An unfolded map") or not await _read_page(4,&"hollow"):return false
	for i in 490:
		scene.advance(.05)
		if route.phase==&"trail":break
	return _check(route.phase==&"trail" and route.silk.count==3 and scene.gameplay_camera.current,"Pip leads the way after the page opens")


func _run() -> void:
	dt=1./Engine.physics_ticks_per_second
	if not _probe_first_character():
		quit(1)
		return
	scene=_probe_open_slot()
	_refs()
	if _arrival() and await _under_leaf():
		await _walk()
		if failures==0:
			await _right_fork()
		if failures==0:
			await _welcome()
		# _welcome ends with the temporary replay. Only a reopened adventure
		# owns the pages, so reselect our original world before writing.
		if failures==0 and await _reopen("morning") and _write(4,"Another morning"):
			var minute:float=root.get_node("WorldClock").world_minutes
			if await _read_page(2,&"meeting"):
				_check(scene.trip.read().is_empty() and not is_instance_valid(route),"No later work in the old clearing")
				if await _read_page(4,&"hollow"):
					await _ticks(6)
					_check(route.day.awake and route.moss.completed and route.silk.count==3 and is_instance_valid(route.day.glen) \
						and absf(minute-root.get_node("WorldClock").world_minutes)<2.,"Reopen the much later day with the original three drops")
	if is_instance_valid(scene):
		scene.queue_free()
		await scene.tree_exited
	for i in 4:await process_frame
	print("HOLLOW STORY ALBUM failures=",failures)
	quit(0 if failures==0 else 1)
