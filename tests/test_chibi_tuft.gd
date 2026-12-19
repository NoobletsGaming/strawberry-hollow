extends "res://tests/sandboxed_test.gd"

const MOODS := ["neutral","happy","excited","frightened","sad","curious","confused","embarrassed","angry","determined","sleepy","surprised","mischievous","affectionate","disappointed","relieved","worried"]
var failed := 0

func _initialize():
	call_deferred("_run")

func verify(ok, label):
	if not ok:
		failed += 1
		printerr("FAIL ",label)

func _run():
	var gym = load("res://levels/rooftop_gym/rooftop_gym_new_chibi.tscn").instantiate()
	root.add_child(gym)
	await physics_frame
	await physics_frame
	var actor = gym.get_node("Player/Chibi")
	var face = actor.get_node("HeroFace")
	var presenter = actor.get_node("AnimationPresenter")
	var skeleton = actor.find_children("*","Skeleton3D",true,false)[0]
	var previous = skeleton.find_bone("ahoge_driver")
	for i in range(1,8):
		var bone = skeleton.find_bone("ahoge_0"+str(i))
		verify(bone>=0 and skeleton.get_bone_parent(bone)==previous,"chain "+str(i))
		previous = bone
	# SkeletonModifier3D output only lives during the modifier stack.
	var capture := [Vector3.ZERO]
	var head = skeleton.find_bone("head")
	skeleton.skeleton_updated.connect(func():
		capture[0] = skeleton.get_bone_global_pose(head).affine_inverse() * skeleton.get_bone_global_pose(previous).origin
	)
	for mood in MOODS:
		verify(face.set_expression(mood),mood+" face")
		for frame in 3:
			await physics_frame
		verify(presenter.get_tuft_emotion()==mood or (mood=="frightened" and presenter.get_tuft_emotion()=="scared"),mood+" linked")
	face.set_expression("determined")
	presenter.set_tuft_emotion("frightened",1.0)
	var samples := []
	for i in 210:
		await physics_frame
		var tip = capture[0]
		verify(tip.is_finite(),"finite chain")
		if i in [12,28,80,175]:
			samples.append(tip)
			print("sample ", i, " ",presenter.tuft_controller.get_rolls_degrees(), " ",presenter.tuft_controller.get_collision_weight())
	print("Startle, hold, tuck and peek ",samples)
	verify(samples[0].y>samples[2].y+0.035,"fear folds after startle")
	verify(samples[3].y>samples[2].y+0.015,"tentative peek")
	verify(face.get_expression()=="determined","brave face")
	presenter.set_tuft_emotion("curious")
	var berry = gym.get_node("Zone1_FlowAndSlides/StrawberryPickup")
	var original_position = berry.global_position
	var head_world = skeleton.global_transform * skeleton.get_bone_global_pose(head)
	berry.global_position = head_world * Vector3(0.5,0.0,1.0)
	for i in 25:
		await physics_frame
	verify(presenter.tuft_controller._interest()==berry,"automatic strawberry attention")
	var target := Node3D.new()
	gym.add_child(target)
	presenter.set_tuft_emotion("curious")
	presenter.set_tuft_attention_target(target)
	verify(presenter.tuft_controller._interest()==target,"scripted attention priority")
	berry.global_position = original_position
	var positions := []
	for side in [-1,1]:
		target.global_position=actor.global_position+Vector3(side*2,1.2,0)
		for i in 60:
			await physics_frame
		positions.append(capture[0])
	print("Attention ",positions)
	verify(positions[0].distance_to(positions[1])>0.01,"tracks moving target")
	target.queue_free()
	await physics_frame
	await physics_frame
	presenter.set_tuft_attention_target(null)
	presenter.set_tuft_intensity(0.0)
	presenter.clear_tuft_emotion_override()
	presenter.set_tuft_follow_face(true)
	for i in 10:
		await physics_frame
	verify(presenter.get_tuft_emotion()=="determined","restore linked mode")
	gym.free()
	print("TUFT ", "PASS" if failed==0 else "FAIL")
	quit(0 if failed==0 else 1)
