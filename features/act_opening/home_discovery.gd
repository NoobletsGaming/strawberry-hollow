extends Node3D
## The shoes, box and discovery belong to the opening's temporary performance.
## The runner remains playable between the doorway and the box interaction.

const BOX := Vector3(0.81, 3.0, -1.68)
const WINDOW := Vector3(4.2, 3.0, -2.0)
const RETURN := Vector3(3.0, 0.0, -1.0)
const BOX_SECONDS := 5.2
const MUM := preload("res://features/act_opening/family/mum.gd")
const DAD := preload("res://features/act_opening/family/dad.gd")
var revealed := false
var window_seen := false
var window_view := false
var opening_box := false
var box_open_count := 0
var return_called := false
var box_time := 0.0
var entry_time := -1.0
var opening: Node
var shoes: Node3D
var loose_shoe: Node3D
var box_root: Node3D
var flaps: Array[Node3D] = []
var end_flaps: Array[Node3D] = []
var peel: Node3D
var goggles: Node3D
var box_trainers: Node3D
var box_scarf: Node3D
var parents: Node3D
var mum: Node3D
var dad: Node3D
var mother := MUM.new()
var father := DAD.new()
var _rigs: Dictionary = {}
var _socks: Array[Node3D] = []
var _sounds: Dictionary = {}
var _audio: AudioStreamPlayer
var _materials: Dictionary = {}
var _box_start := Vector3.ZERO
var _box_camera := Vector3.ZERO
var _box_pose: Dictionary = {}

func setup(owner: Node) -> void:
	opening = owner
	var old := owner.get_node("Survey/House/StrawberryBox") as Node3D
	old.visible = false
	_build_box()
	_build_shoes()
	_build_parents()
	_build_socks()
	if DisplayServer.get_name() != "headless":
		_audio = AudioStreamPlayer.new()
		add_child(_audio)
		_audio.volume_db = -15
		for kind in ["step", "tape", "paper", "tap", "call", "reply", "wonder"]:
			_sounds[kind] = _synth(kind)
	reset()

func reset() -> void:
	revealed = false
	window_seen = false
	window_view = false
	opening_box = false
	box_open_count = 0
	return_called = false
	box_time = 0.0
	entry_time = -1.0
	visible = true
	if is_instance_valid(shoes):
		shoes.visible = false
		loose_shoe.rotation.y = 0.85
	if is_instance_valid(parents):
		parents.visible = false
	for sock in _socks:
		sock.visible = false
	if is_instance_valid(box_root):
		for flap in flaps:
			flap.rotation.z = 0
		for flap: Node3D in end_flaps:
			flap.rotation.x = 0
		peel.visible = true
		peel.rotation.x = 0
		goggles.visible = true
		goggles.position = Vector3(0.81, 3.32, -1.68)
		goggles.rotation = Vector3.ZERO
		goggles.scale = Vector3.ONE
	set_gear_taken(&"trainers", false)
	set_gear_taken(&"scarf", false)
	_set_worn_shoes(true)

func enter() -> void:
	entry_time = 0.0
	shoes.visible = true
	parents.visible = true
	for sock in _socks:
		sock.visible = true
	_set_worn_shoes(false)
	_play("step")

func _set_worn_shoes(show: bool) -> void:
	if not is_instance_valid(opening):
		return
	var pivot: Node3D = opening.runner as Node3D
	if pivot:
		for shoe in pivot.find_children("TravelShoe*", "MeshInstance3D", true, false):
			if str(shoe.name).begins_with("TravelShoe"):
				shoe.visible = show

func can_open(pos: Vector3) -> bool:
	return not revealed and not opening_box and absf(pos.y - BOX.y) < 0.65 \
		and Vector2(pos.x - BOX.x, pos.z - BOX.z).length() < 1.1

func begin_box(pos: Vector3) -> bool:
	if not can_open(pos):
		return false
	opening_box = true
	box_time = 0
	box_open_count += 1
	_box_start = pos
	_box_pose.clear()
	var rig: Skeleton3D = _rigs.get(opening.runner)
	if rig:
		for bone in ["spine_01", "upperarm_l", "lowerarm_l", "upperarm_r", "lowerarm_r"]:
			var idx := rig.find_bone(bone)
			if idx >= 0:
				_box_pose[idx] = rig.get_bone_pose_rotation(idx)
	# Choose a view across the lid from the child's side of the box.
	# Keep the lens inside the room and clear of the bed.
	var toward_child := Vector2(pos.x - BOX.x, pos.z - BOX.z).normalized()
	var best := -INF
	for i in 24:
		var dir := Vector2(cos(TAU * i / 24.0), sin(TAU * i / 24.0))
		var candidate := Vector3(BOX.x + dir.x * 1.45, 4.12, BOX.z + dir.y * 1.45)
		if candidate.x < 0.7 or candidate.x > 2.0 or candidate.z < -2.12 or candidate.z > -0.35:
			continue
		var score := -dir.dot(toward_child)
		if score > best:
			best = score
			_box_camera = candidate
	return true

func advance(delta: float, phase: StringName) -> void:
	if entry_time >= 0:
		entry_time += delta
	if phase == &"inside":
		_place_parents()
		var pos: Vector3 = opening.player_position()
		var cam: Camera3D = opening.gameplay_camera
		window_view = absf(pos.y - 3.0) < 0.65 and pos.distance_to(WINDOW) < 1.05 \
			and (-cam.global_basis.z).x > 0.45
		if window_view:
			var lens: Camera3D = opening.sequence_camera
			lens.global_position = Vector3(minf(pos.x, 4.38), 4.25, clampf(pos.z, -2.35, -1.65))
			lens.fov = 56
			lens.look_at(lens.global_position + Vector3(2.2, 0, 0.12))
			lens.make_current()
			if not window_seen:
				window_seen = true
				_play("wonder")
		else:
			cam.make_current()
	elif phase == &"box" and opening_box:
		var rig: Skeleton3D = _rigs.get(opening.runner)
		if rig:
			for idx in _box_pose:
				rig.set_bone_pose_rotation(idx, _box_pose[idx])
		var before := box_time
		box_time = minf(BOX_SECONDS, box_time + delta)
		for cue in [[0.45, "tape"], [1.25, "paper"], [2.4, "tap"], [4.35, "tap"], [4.65, "call"], [4.95, "reply"]]:
			if before < float(cue[0]) and box_time >= float(cue[0]):
				_play(cue[1])
		var u := smoothstep(0.65, 1.6, box_time)
		flaps[0].rotation.z = u * 2.25
		flaps[1].rotation.z = -u * 2.25
		var ends := smoothstep(0.85, 1.75, box_time)
		end_flaps[0].rotation.x = -ends * 1.95
		end_flaps[1].rotation.x = ends * 1.95
		peel.rotation.x = -smoothstep(0.18, 0.82, box_time) * 1.35
		peel.visible = box_time < 0.85
		var lift := smoothstep(1.9, 2.9, box_time) * (1.0 - smoothstep(3.65, 4.5, box_time))
		var actor: Node3D = opening.runner
		# The imported iris meshes sit at 0.83 m in the runner's local frame.
		var face: Vector3 = opening.player_transform() * Vector3(0, 0.83, -0.15)
		goggles.position = Vector3(0.81, 3.32, -1.68).lerp(face, lift)
		goggles.rotation.y = lerp_angle(0.0, opening.player_yaw(), lift)
		opening._place_scripted_runner(_box_start, BOX + Vector3.UP * 0.4, delta)
		var reach := smoothstep(0.1, 0.65, box_time) * (1.0 - smoothstep(4.6, BOX_SECONDS, box_time))
		var lean := reach * (1.0 - lift * 0.65)
		_turn(actor, "spine_01", Vector3.RIGHT, 0.55 * lean)
		_aim(actor, "hand_r", goggles.global_position + Vector3.UP * 0.035, reach * 0.88)
		_aim(actor, "hand_l", BOX + Vector3(0.12, 0.44, 0.10),
			reach * (1.0 - smoothstep(1.6, 2.3, box_time)))
		var cam: Camera3D = opening.sequence_camera
		cam.fov = 70
		cam.position = _box_camera
		cam.look_at((BOX + Vector3.UP * 0.4).lerp(face, lift * 0.4))
		cam.make_current()
		if box_time >= BOX_SECONDS:
			opening_box = false
			revealed = true
			return_called = true
			if rig:
				for idx in _box_pose:
					rig.set_bone_pose_rotation(idx, _box_pose[idx])

func _place_parents() -> void:
	# Mum pauses at the entrance to straighten the sideways shoe.
	var stage = opening.stage
	stage.mother.visible = false
	stage.father.visible = false
	var t := maxf(entry_time, 0.0)
	var a := smoothstep(0.0, 1.2, t)
	var b := smoothstep(2.3, 5.0, t)
	var bend := smoothstep(0.8, 1.25, t) * (1.0 - smoothstep(2.1, 2.6, t))
	loose_shoe.rotation.y = lerpf(0.85, 0.0, smoothstep(1.25, 2.1, t))
	# Stop in front of the rack with the loose shoe under her right hand.
	var start := Vector3(3.4, 0, -2.5)
	var shoe_stop := Vector3(3.73, 0, -1.02)
	var finish := Vector3(3.7, 0, -4.15)
	var pos := start.lerp(shoe_stop, a).lerp(finish, b)
	# The studio grip sits above the fingertips. Follow the turning instep.
	var shoe_point := loose_shoe.to_global(Vector3(0, 0.17, -0.03))
	var family_point := Vector3(2.55, 1.25, -4.95)
	var turn := smoothstep(2.25, 2.95, t)
	var yaw := lerp_angle(_yaw_toward(pos, loose_shoe.position + Vector3.RIGHT * 0.13),
		_yaw_toward(pos, family_point), turn)
	var travel := start.distance_to(shoe_stop) * a + shoe_stop.distance_to(finish) * b
	var motion := clampf(4.0 * (a * (1.0 - a) + b * (1.0 - b)), 0.0, 1.0)
	mother.place(pos, yaw, travel, motion, t, 0.0, bend)
	mother.look(shoe_point.lerp(to_global(family_point), turn), 0.45)
	# In a squat her elbow must pass in front of the raised knee.
	mother.reach("r", shoe_point, bend, Vector3(-0.35, 0, 1.0))
	var dad_start := Vector3(3.05, 0, -2.75)
	var dad_finish := Vector3(3.7, 0, -5.6)
	var dad_pos := dad_start.lerp(dad_finish, b)
	var dad_yaw := lerp_angle(_yaw_toward(dad_start, loose_shoe.position),
		_yaw_toward(dad_pos, family_point), smoothstep(2.0, 2.85, t))
	father.place(dad_pos, dad_yaw, dad_start.distance_to(dad_finish) * b,
		4.0 * b * (1.0 - b), t)
	father.look(shoe_point.lerp(to_global(family_point), turn), 0.42)

func _yaw_toward(pos: Vector3, target: Vector3) -> float:
	var direction := target - pos
	return atan2(direction.x, direction.z)

func leave_for_lunch() -> void:
	parents.visible = false

func _build_parents() -> void:
	parents = Node3D.new()
	parents.name = "FamilyAtHome"
	add_child(parents)
	mum = mother.mount(parents)
	dad = father.mount(parents)

func _turn(actor: Node3D, bone: String, axis: Vector3, angle: float) -> void:
	var rig: Skeleton3D = _rigs.get(actor)
	if not rig:
		return
	var idx := rig.find_bone(bone)
	if idx < 0:
		return
	var rest := rig.get_bone_global_rest(idx).basis.get_rotation_quaternion()
	rig.set_bone_pose_rotation(idx, rig.get_bone_pose_rotation(idx) * Quaternion((rest.inverse() * axis).normalized(), angle))

func _aim(actor: Node3D, hand: String, target: Vector3, weight: float) -> void:
	var rig: Skeleton3D = _rigs.get(actor)
	if not rig or weight <= 0:
		return
	var side := "_r" if hand.ends_with("_r") else "_l"
	var end := rig.find_bone(hand)
	if end < 0:
		return
	var local_target := rig.global_transform.affine_inverse() * target
	for bone in ["upperarm" + side, "lowerarm" + side]:
		var idx := rig.find_bone(bone)
		if idx < 0:
			continue
		var pose := rig.get_bone_global_pose(idx)
		var from := (rig.get_bone_global_pose(end).origin - pose.origin).normalized()
		var to := (local_target - pose.origin).normalized()
		if from.length_squared() < 0.01 or to.length_squared() < 0.01:
			continue
		var basis := pose.basis.orthonormalized().get_rotation_quaternion()
		var correction := basis.inverse() * Quaternion(from, to) * basis
		var rot := rig.get_bone_pose_rotation(idx)
		rig.set_bone_pose_rotation(idx, rot * Quaternion.IDENTITY.slerp(correction, weight * 0.85))

func _build_socks() -> void:
	var rig: Skeleton3D = opening.player_skeleton()
	if rig == null:
		return
	_rigs[opening.runner] = rig
	return


func _build_shoes() -> void:
	shoes = Node3D.new()
	shoes.name = "TravelShoes"
	add_child(shoes)
	for i in 2:
		var shoe := Node3D.new()
		shoes.add_child(shoe)
		shoe.position = Vector3(3.40 + i * 0.20, 0, -0.68)
		_ball(shoe, Vector3(0, 0.028, 0), Vector3(0.16, 0.055, 0.30), Color("665343"))
		_ball(shoe, Vector3(0, 0.069, -0.025), Vector3(0.15, 0.11, 0.25), Color("a77a58"))
		_ball(shoe, Vector3(0, 0.087, 0.085), Vector3(0.095, 0.018, 0.095), Color("685343"))
		_box(shoe, Vector3(0, 0.111, -0.035), Vector3(0.10, 0.014, 0.023), Color("d0a47b"))
		if i == 1:
			loose_shoe = shoe

func _build_box() -> void:
	box_root = Node3D.new()
	box_root.name = "StrawberryBoxContents"
	add_child(box_root)
	var cardboard := Color("bd8955")
	var light := Color("d5a466")
	var edge := Color("99683d")
	_box(box_root, Vector3(0.81, 3.03, -1.68), Vector3(0.43, 0.06, 0.65), cardboard)
	for x in [0.605, 1.015]:
		_box(box_root, Vector3(x, 3.24, -1.68), Vector3(0.02, 0.4, 0.65), cardboard)
	for z in [-1.995, -1.365]:
		_box(box_root, Vector3(0.81, 3.24, z), Vector3(0.41, 0.4, 0.02), cardboard)
	# The drawing stays on the side panel as the lid opens.
	_crayon(Vector2(-1.68, 3.20), Color("c44b3e"), [
		[Vector2(-0.078, 0.030), Vector2(-0.053, 0.052), Vector2(-0.017, 0.044),
		 Vector2(0.008, 0.048), Vector2(0.044, 0.039), Vector2(0.070, 0.012),
		 Vector2(0.049, -0.032), Vector2(0.004, -0.072), Vector2(-0.025, -0.054),
		 Vector2(-0.062, -0.015), Vector2(-0.078, 0.030)],
		[Vector2(-0.062, 0.015), Vector2(-0.025, -0.030), Vector2(0.032, 0.026)],
		[Vector2(-0.050, 0.031), Vector2(-0.013, 0.008), Vector2(0.047, 0.028)]
	])
	_crayon(Vector2(-1.68, 3.20), Color("627b39"), [
		[Vector2(0, 0.044), Vector2(-0.047, 0.070), Vector2(-0.069, 0.066),
		 Vector2(-0.029, 0.043), Vector2(0, 0.044), Vector2(-0.008, 0.094),
		 Vector2(0.008, 0.101), Vector2(0.015, 0.057), Vector2(0.051, 0.079),
		 Vector2(0.063, 0.075), Vector2(0.027, 0.045), Vector2(0, 0.044)]
	])
	_crayon(Vector2(-1.68, 3.20), Color("e8ac47"), [
		[Vector2(-0.039, 0.014), Vector2(-0.033, 0.002)],
		[Vector2(0.005, 0.024), Vector2(0.010, 0.010)],
		[Vector2(0.043, 0.005), Vector2(0.035, -0.007)],
		[Vector2(-0.020, -0.018), Vector2(-0.012, -0.030)],
		[Vector2(0.012, -0.025), Vector2(0.008, -0.039)]
	])
	for i in 2:
		var flap := Node3D.new()
		box_root.add_child(flap)
		flap.position = Vector3(0.595 if i == 0 else 1.025, 3.44, -1.68)
		flaps.append(flap)
		var side := 1.0 if i == 0 else -1.0
		_box(flap, Vector3(side * 0.1075, 0, 0), Vector3(0.215, 0.022, 0.65), light)
		_box(flap, Vector3(side * 0.1075, -0.011, 0), Vector3(0.20, 0.003, 0.63), cardboard)
		# A thin exposed edge catches light at the fold.
		_box(flap, Vector3(side * 0.213, 0, 0), Vector3(0.004, 0.014, 0.63), edge)
	for i in 2:
		var flap := Node3D.new()
		box_root.add_child(flap)
		flap.position = Vector3(0.81, 3.425, -1.995 if i == 0 else -1.365)
		end_flaps.append(flap)
		var direction := 1.0 if i == 0 else -1.0
		_box(flap, Vector3(0, 0, direction * 0.12), Vector3(0.39, 0.016, 0.24), cardboard)
	peel = Node3D.new()
	box_root.add_child(peel)
	peel.position = Vector3(0.81, 3.455, -1.995)
	_box(peel, Vector3(0, 0, 0.32), Vector3(0.065, 0.004, 0.64), Color("ddba82"))
	_box(peel, Vector3(0, -0.046, 0.638), Vector3(0.065, 0.09, 0.004), Color("ddba82"))
	# Torn tape ends remain on the carton after the centre strip is lifted.
	_box(box_root, Vector3(0.81, 3.403, -1.352), Vector3(0.064, 0.07, 0.004), Color("d6b078"))
	box_trainers = Node3D.new()
	box_trainers.name = "PackedTrainers"
	box_root.add_child(box_trainers)
	for x in [0.70, 0.83]:
		_ball(box_trainers, Vector3(x, 3.17, -1.79), Vector3(0.105, 0.045, 0.25), Color("e3c29a"))
		_ball(box_trainers, Vector3(x, 3.22, -1.79), Vector3(0.098, 0.115, 0.235), Color("f3a587"))
		_ball(box_trainers, Vector3(x, 3.264, -1.708), Vector3(0.064, 0.025, 0.082), Color("b47a65"))
		for z in [-1.83, -1.78]:
			_box(box_trainers, Vector3(x, 3.27, z), Vector3(0.082, 0.009, 0.018), Color("ac92d2"))
		for z in [-1.865, -1.84]:
			_box(box_trainers, Vector3(x, 3.277, z), Vector3(0.05, 0.009, 0.008), Color("f4d8b1"))
	box_scarf = Node3D.new()
	box_scarf.name = "PackedScarf"
	box_root.add_child(box_scarf)
	for j in 3:
		_box(box_scarf, Vector3(0.81, 3.18 + j * 0.027, -1.49), Vector3(0.32, 0.026, 0.14), Color("dd8178"))
	for j in 7:
		_box(box_scarf, Vector3(0.68 + j * 0.042, 3.18, -1.412), Vector3(0.016, 0.018, 0.048), Color("d27269"))
	# A small closed notebook stays packed beneath the gear.
	_box(box_root, Vector3(0.81, 3.092, -1.68), Vector3(0.33, 0.018, 0.51), Color("8d777d"))
	_box(box_root, Vector3(0.81, 3.103, -1.68), Vector3(0.31, 0.008, 0.49), Color("e0cda9"))
	goggles = Node3D.new()
	box_root.add_child(goggles)
	for x in [-0.065, 0.065]:
		var ring := TorusMesh.new()
		ring.inner_radius = 0.042
		ring.outer_radius = 0.059
		var frame := _mesh(goggles, Vector3(x, 0, 0), ring, Color("da994d"))
		frame.rotation.x = PI / 2
		_ball(goggles, Vector3(x, 0, 0), Vector3(0.083, 0.083, 0.018), Color("79aeb8"))
	_box(goggles, Vector3.ZERO, Vector3(0.04, 0.025, 0.025), Color("da994d"))
	goggles.position = Vector3(0.81, 3.32, -1.68)

func _crayon(center: Vector2, color: Color, strokes: Array) -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for stroke in strokes:
		for i in range(1, stroke.size()):
			var a: Vector2 = center + stroke[i - 1]
			var b: Vector2 = center + stroke[i]
			var normal := (b - a).orthogonal().normalized() * (0.0025 if i % 2 else 0.0035)
			var corners := [a - normal, a + normal, b + normal, b - normal]
			for k in [0, 1, 2, 0, 2, 3]:
				var pt: Vector2 = corners[k]
				surface.set_normal(Vector3.RIGHT)
				surface.add_vertex(Vector3(1.027, pt.y, pt.x))
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	surface.set_material(mat)
	var mark := MeshInstance3D.new()
	mark.mesh = surface.commit()
	box_root.add_child(mark)

## Hide only the selected item, leaving the other available in the box.
func set_gear_taken(item: StringName, taken: bool) -> void:
	var prop: Node3D = box_trainers if item == &"trainers" else box_scarf if item == &"scarf" else null
	if is_instance_valid(prop):
		prop.visible = not taken

func _mesh(parent: Node3D, pos: Vector3, mesh: Mesh, color: Color) -> MeshInstance3D:
	if not _materials.has(color):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		_materials[color] = mat
	var item := MeshInstance3D.new()
	item.mesh = mesh
	item.material_override = _materials[color]
	parent.add_child(item)
	item.position = pos
	return item

func _box(parent: Node3D, pos: Vector3, size: Vector3, color: Color) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	_mesh(parent, pos, mesh, color)

func _ball(parent: Node3D, pos: Vector3, size: Vector3, color: Color) -> void:
	var mesh := SphereMesh.new()
	mesh.radius = 0.5
	mesh.height = 1.0
	mesh.radial_segments = 12
	mesh.rings = 6
	var item := _mesh(parent, pos, mesh, color)
	item.scale = size

func _play(kind: String) -> void:
	if is_instance_valid(_audio) and _sounds.has(kind):
		_audio.stream = _sounds[kind]
		_audio.play()

func _synth(kind: String) -> AudioStreamWAV:
	var rate := 22050
	var seconds := 0.5
	var data := PackedByteArray()
	data.resize(int(rate * seconds) * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 293
	for i in int(rate * seconds):
		var t := float(i) / rate
		var n := rng.randf_range(-1, 1)
		var value := 0.0
		match kind:
			"tape":
				value = n * sin(PI * t / seconds) * 0.48
			"paper", "step", "tap":
				value = n * exp(-t * (18.0 if kind == "paper" else 45.0)) * 0.48
			_:
				var hz := 420.0 if kind == "call" else 580.0
				value = sin(TAU * (hz * t + 12 * sin(t * 9))) * sin(PI * t / seconds) * 0.22
		data.encode_s16(i * 2, int(clampf(value, -1, 1) * 28000))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = rate
	stream.data = data
	return stream
