extends Node
## Local bridge between the opening's scripted performance and the playable actor.

const PLAYER := preload("res://features/character/chibi_player.tscn")
const HUD := preload("res://ui/hud/touch_controls.gd")
const IDLE := preload("res://assets/characters/animations/clips/Idle.res")
const WALK := preload("res://assets/characters/animations/clips/Walk_Fwd.res")

var player: ChibiPlayer
var body: ShCharacter3D
var rig: Skeleton3D
var _walk_phase := 0.0
var hud: TouchControlsHUD
var _mobile := OS.has_feature("mobile") or "--mobile-menu" in OS.get_cmdline_user_args()

func attach(owner: Node3D) -> void:
	player = PLAYER.instantiate() as ChibiPlayer
	player.name = "AdaptivePlayer"
	player.capture_pointer_on_ready = not _mobile
	player.camera_zoom_min = 1.5
	owner.add_child(player)
	body = player.chibi
	player.camera_arm.spring_length = 2.3
	player.camera.fov = 59.0
	var skeletons := body.find_children("*", "Skeleton3D", true, false)
	if not skeletons.is_empty():
		rig = skeletons[0] as Skeleton3D
	hud = HUD.new() as TouchControlsHUD
	hud.name = "TouchControlsHUD"
	owner.add_child(hud)
	hud.bind_adaptive_player(player)
	set_scripted(true)

func set_scripted(scripted: bool) -> void:
	player.set_controls_enabled(not scripted)
	if hud:
		if scripted and hud.menu_open:
			hud.set_menu_open(false)
		hud.set_gameplay_input_suppressed(scripted)
		hud.visible = not scripted
		hud.set_process_input(not scripted)
		hud.set_process_unhandled_input(not scripted)
	body.process_mode = Node.PROCESS_MODE_DISABLED if scripted else Node.PROCESS_MODE_INHERIT
	var presenter := body.get_node("AnimationPresenter") as ChibiAnimationPresenter
	if presenter.pose_modifier:
		presenter.pose_modifier.active = not scripted
	if not scripted:
		stage_walk(0.0, 0.0)
		body.reset_to(body.global_transform)
		player.refresh_camera_target()
		player.camera.make_current()

func stage_walk(speed: float, delta: float) -> void:
	if rig == null:
		return
	# Staging suspends physics and normal processing on the body. Sample its
	# authored face on the same clock as the bones during these performances.
	if delta > 0.0 and body.process_mode == Node.PROCESS_MODE_DISABLED:
		var face := body.get_node_or_null("HeroFace")
		if face != null and not face.can_process():
			face.advance_face(delta)
	rig.reset_bone_poses()
	var clip: Animation = IDLE if speed < 0.08 else WALK
	if speed >= 0.08:
		_walk_phase = fposmod(_walk_phase + delta * clampf(speed / 1.6, 0.25, 3.0), WALK.length)
	var sample := 0.0 if clip == IDLE else _walk_phase
	for track in clip.get_track_count():
		if clip.track_get_type(track) != Animation.TYPE_ROTATION_3D:
			continue
		var bone := rig.find_bone(str(clip.track_get_path(track)).get_slice(":", 1))
		if bone >= 0:
			rig.set_bone_pose_rotation(bone, clip.rotation_track_interpolate(track, sample))
