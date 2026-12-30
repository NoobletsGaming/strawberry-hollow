extends Node3D
## Look up from the little door, then turn round when both builders notice.
## There is no camera takeover during the walk with a load.
const ROOM := preload("res://features/hollow/moss/nook.gd")
const GLASS := preload("res://features/hollow/clearing_light.gdshader")
var _errand: Node
var _cam: Camera3D
var _focus: ShaderMaterial
var _glass: MeshInstance3D
var _time := 0.0

func setup(owner_stage: Node) -> void:
	_errand = owner_stage
	_cam = _errand.opening.sequence_camera
	if DisplayServer.get_name() == "headless":
		return
	_focus = ShaderMaterial.new()
	_focus.shader = GLASS
	_focus.render_priority = -125
	var surface := QuadMesh.new()
	surface.size = Vector2(2, 2)
	_glass = MeshInstance3D.new()
	_glass.mesh = surface
	_glass.material_override = _focus
	_glass.extra_cull_margin = 9
	_glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_glass)
	_glass.hide()

func _shot(position_local: Vector3, aim: Vector3, fov: float, depth := 0.55) -> void:
	_cam.global_transform = Transform3D(Basis.IDENTITY.looking_at(aim - position_local), to_global(position_local))
	_cam.fov = fov
	_cam.near = 0.05
	if not _cam.current:
		_cam.make_current()
	if _glass:
		_glass.show()
		_glass.global_transform = _cam.global_transform.translated_local(Vector3.FORWARD * 0.2)
		_focus.set_shader_parameter("sharp_to", position_local.distance_to(aim) + depth)
		_focus.set_shader_parameter("amount", 0.91)

func advance(delta: float, beat: StringName, t: float, feet: Vector3) -> void:
	_time += delta
	if beat in [&"escort", &"twig", &"moss", &"carry", &"help", &"weave", &"rest"]:
		reset()
		return
	var bed := ROOM.BED
	var briar: Vector3 = _errand.builder.position
	var watching := to_local(_errand.mouse.eyes.global_position)
	var child := feet + Vector3.UP * 0.67
	var drift := sin(_time * 1.74) * 0.012
	# If the player approached from below the bed, look round her shoulder.
	var side := -1.0 if feet.x > bed.x else 1.0
	var side_step := smoothstep(0.17, 0.87, feet.z - bed.z) * side
	match beat:
		&"pluck":
			var pick := ROOM.STICK.lerp(feet, 0.26 + 0.33 * smoothstep(0.18, 0.74, t)) + Vector3.UP * 0.49
			_shot(pick + Vector3(0.85,0.70,1.55), pick, 42.0)
		&"lift":
			# A tuft, a little heave, and an armful with two boots underneath.
			var direction := ROOM.MOSS - feet
			direction.y = 0.0
			direction = direction.normalized()
			if direction.length() < 0.6:
				direction = Vector3.RIGHT
			var angle := 0.17 + 0.86 * (1.0 - smoothstep(0.17, 1.20, t))
			# When Chibi comes from the low bank, the last part of the
			# original arc would put the lens beside Briar’s cheek.
			var low_bank := smoothstep(0.51, 0.97, -direction.z)
			var front := direction.rotated(Vector3.UP, -angle - 0.43 * low_bank)
			var pickup := feet.lerp(ROOM.MOSS, 0.39) + Vector3.UP * (0.55 + 0.178 * smoothstep(0.33, 1.19, t))
			_shot(pickup + front * 2.64 - Vector3.UP * 0.24, pickup, 39.5)
		&"pass":
			var meet := (feet + briar) * 0.5 + Vector3.UP * 0.56
			var focus := meet.lerp(_errand.bundle.position + Vector3.UP * 0.38, 0.31)
			var approach := (briar - feet).normalized().cross(Vector3.UP)
			if approach.length() < 0.3:
				approach = Vector3.BACK
			if approach.z > 0.0:
				approach = -approach
			# Look from Briar’s side of the roll. Give her hands space to
			# appear beside the cord instead of wiping out the smaller actor.
			approach.y = 0.0
			if not _errand.nook._unrolled:
				# Look from the open path, away from the hanging bells.
				approach = Vector3(-0.40, 0.0, 0.92).normalized()
			else:
				approach = approach.normalized().rotated(Vector3.UP, 0.28)
			var eye := focus + approach * (2.40 + feet.distance_to(briar) * 0.24) + Vector3.UP * 0.60
			_shot(eye, focus, 40.0)
			# Very near petals can fill the lens on a path chosen by the player.
			# Keep the roll and both actors in front of the clipping plane.
			_cam.near = clampf(eye.distance_to(focus) - 0.80, 0.05, 1.85)
		&"place":
			var aim := bed.lerp(_errand.bundle.position, 0.54).lerp(feet, 0.12) + Vector3.UP * 0.31
			if _errand.helped:
				aim = aim.lerp(briar + Vector3.UP * 0.38, 0.27)
				var behind := smoothstep(0.38, 1.33, feet.z - bed.z)
				_shot(aim + Vector3(0.24 - 1.58 * behind, 1.17 + 0.31 * behind, -2.60), aim, 41.0)
			else:
				_shot(aim + Vector3(-0.13 + 1.32 * side_step, 0.90, 2.51), aim, 39.0)
		&"arrive":
			var sight := watching.lerp(ROOM.PILLOW, 0.38) - Vector3.UP * 0.022
			sight.y += 0.051 * sin(PI * smoothstep(0.22, 0.96, t))
			_shot(bed + Vector3(-0.08 + side_step * 0.73, 0.90, 1.58), sight, 35.0, 0.26)
		&"tie":
			var right: bool = _errand.seams > 0
			var aim := bed + Vector3(0.24 if right else -0.25, 0.57, -0.023)
			var hand: Vector3 = briar if _errand.delegated else feet
			aim = aim.lerp(hand + Vector3.UP * 0.54, 0.20)
			var eye := Vector3(-0.17 if right else 0.15, 0.58, 2.16)
			eye.x += 0.89 * side_step + 0.12 * sin(t)
			eye.z += 0.27 if _errand.delegated or absf(side_step) > 0.39 else 0.05
			_shot(eye + aim, aim, 37.0)
		&"settle":
			var ease := smoothstep(0.12, 2.47, t)
			var chin := watching.lerp(ROOM.PILLOW + Vector3.UP * 0.27, 0.55)
			var eye := bed + Vector3(-0.32 + 0.14 * ease + 0.62 * side_step, 0.69 + drift, 1.37 - 0.11 * ease)
			_shot(eye, chin - Vector3.UP * 0.015, 34.5, 0.15)
		&"notice":
			var glance := smoothstep(0.14, 1.81, t)
			var group := (child + briar + Vector3.UP * 0.49) * 0.5
			var aim := watching.lerp(group, glance * 0.76)
			_shot(bed + Vector3(-0.20 + side_step, 1.06, 1.91 + 0.74 * glance), aim, 39.0 + glance)
		&"laugh":
			var talk := child.lerp(briar + Vector3.UP * 0.58, 0.5)
			var distance := maxf(2.49, feet.distance_to(briar) * 1.05 + 0.64)
			var ahead := Vector3(0.13 + 0.08 * sin(t), 0.25 + drift, distance)
			if absf(feet.x - briar.x) < 0.91:
				ahead = ahead.rotated(Vector3.UP, -0.93)
			_shot(talk + ahead, talk - Vector3.UP * 0.06, 35.0)

func reset() -> void:
	if is_instance_valid(_cam):
		_cam.near = 0.05
	if _glass:
		_glass.hide()

func watch(t: float, feet: Vector3) -> void:
	# Keep the lens on the sleeping mouse from the side the player approached.
	var side := clampf((feet.x - ROOM.BED.x) * 0.34, -0.55, 0.55)
	var lean := smoothstep(0.0, 2.7, t)
	var aim: Vector3 = to_local(_errand.mouse.eyes.global_position) - Vector3.UP * 0.025
	var eye := ROOM.BED + Vector3(-0.28 + side, 0.72 - 0.05*lean, 1.45 - 0.16*lean)
	_shot(eye, aim, 35.0 - 2.0*lean, 0.15)
