extends Node3D
## The sequence owner supplies the clock and chooses poses for the family.

var mother: Node3D
var father: Node3D
var mover: Node3D
var second_mover: Node3D
var third_mover: Node3D
var box_load: Node3D
var blanket_load: Node3D
var truck: Node3D
var car: Node3D
var dog: Node3D
var walker: Node3D
var trolley: Node3D
var _tree: Node3D
var camera_prop: Node3D
var door_hinge: Node3D
var door_spindle: Node3D
var door_latch: Node3D
const LANE_CHERRY := preload("res://features/hollow/art/cherry.scn")
const WILD_DAISIES := preload("res://features/hollow/art/daisy_verge.scn")
const DOOR_LEAF := preload("res://features/act_opening/porch_details/front_door_leaf.glb")
const DOOR_PLATES := preload("res://features/act_opening/porch_details/front_door_plates.glb")
const DOOR_SPINDLE := preload("res://features/act_opening/porch_details/front_door_spindle.glb")
const MUM := preload("res://features/act_opening/family/mum.gd")
const DAD := preload("res://features/act_opening/family/dad.gd")
const ROAD_GATE := preload("res://features/act_opening/road_gate.gd")
const BALL_MOTION := preload("res://features/act_opening/ball_motion.gd")
const DAD_RETURN := preload("res://features/act_opening/dad_return.gd")
const TUG_CAMERA := preload("res://features/act_opening/tug_camera.gd")
const RIDE_EXIT := preload("res://features/act_opening/ride_exit.gd")
const FOOTBALL_SKIN := preload("res://features/act_opening/football_skin.gd")
const DRIVE_GRADE := 0.18
const DAD_WAIT := Vector3(-3.2, 0.17, 7.0)
const MUM_WAIT := Vector3(-4.0, 0.17, 8.18)
const DAD_LOOK := Vector3(-5.0, 1.0, 7.5)
const SHAPES := preload("res://features/act_opening/ride_shapes.gd")
const CAR_DETAILS := preload("res://features/act_opening/car_details.gd")
const CREW := preload("res://features/act_opening/moving_crew.gd")
const LOADS := preload("res://features/act_opening/moving_load.gd")
const TERRIER := preload("res://features/act_opening/street_dog.gd")
var mother_rig := MUM.new()
var father_rig := DAD.new()
var road_gate: Node3D
var arrival_ball: Node3D
var ball_motion := BALL_MOTION.new()
var dad_return := DAD_RETURN.new()
var ride_exit := RIDE_EXIT.new()
var photo_ready := false
var photo_pose: StringName = &"smile"
var _scene_clock := 0.0
var _work_start := -1.0
var _dad_step := Vector3.ZERO
var _dad_step_target := Vector3.ZERO
var _dad_stride := 0.0
var _ball_camera_shift := 0.0
var _ball_camera_side := 1.0
var _ball_pitch_bias := 0.0
var _ball_orbit_yaw := INF
var _ball_orbit_pitch := INF
var _ball_camera_suppressed := false
var _tug_bias := Vector2.ZERO
var _tug_target := Vector2.ZERO
var _tug_orbit := Vector2.INF
var _tug_suppressed := false
var _tug_priority := false
var _tug_request := -1
var _tug_sampled := false
var _materials: Dictionary = {}
var _photo_shades: Array[MeshInstance3D] = []
var _lead: Array[MeshInstance3D] = []
var _lead_handle: MeshInstance3D

func _ready() -> void:
	# The local player smooths its orbit in _process. Apply the temporary
	# driveway bias afterwards, without modifying that player's orbit state.
	process_priority = 100
	if get_parent().has_signal("phase_changed"):
		get_parent().connect("phase_changed", _on_opening_phase_changed)
	mother = mother_rig.mount(self)
	father = father_rig.mount(self)
	var old_gate := get_parent().get_node_or_null("Survey/ResidentialGate") as Node3D
	if old_gate:
		old_gate.hide()
	road_gate = ROAD_GATE.new()
	road_gate.name = "RoadGate"
	add_child(road_gate)
	_build_arrival_ball()
	mover = _crew("CrewLead", CREW.LEAD)
	second_mover = _crew("BoxCarrier", CREW.BOX)
	third_mover = _crew("BlanketCarrier", CREW.BLANKET)
	walker = _crew("StreetWalker", CREW.WALKER)
	box_load = LOADS.make(CREW.BOX)
	blanket_load = LOADS.make(CREW.BLANKET)
	add_child(box_load)
	add_child(blanket_load)
	box_load.hide()
	blanket_load.hide()
	car = _vehicle(false)
	CAR_DETAILS.fit(car)
	truck = _vehicle(true)
	trolley = _pivot(self, Vector3.ZERO)
	_box(trolley, Vector3(0, 0.22, 0), Vector3(0.8, 0.09, 0.65), Color("62665c"))
	_box(trolley, Vector3(-0.35, 0.7, 0), Vector3(0.06, 0.95, 0.62), Color("62665c"))
	_box(trolley, Vector3(0, 0.49, 0), Vector3(0.66, 0.48, 0.56), Color("bc8e5d"))
	for z in [-0.32, 0.32]:
		_ball(trolley, Vector3(-0.27, 0.12, z), Vector3(0.22, 0.22, 0.12), Color("393b35"))
	dog = TERRIER.new()
	dog.name = "Terrier"
	add_child(dog)
	_build_lead()
	camera_prop = _pivot(self, Vector3.ZERO)
	_box(camera_prop, Vector3.ZERO, Vector3(0.27, 0.18, 0.12), Color("504638"))
	_ball(camera_prop, Vector3(0, 0, -0.075), Vector3(0.12, 0.12, 0.12), Color("34362f"))
	for foot in [Vector3(-0.28, -0.65, 0.2), Vector3(0.28, -0.65, 0.2), Vector3(0, -0.65, -0.3)]:
		var leg := _box(camera_prop, foot * 0.5, Vector3(0.025, foot.length(), 0.025), Color("504638"))
		leg.basis = Basis(Quaternion(Vector3.UP, foot.normalized()))
	_build_photo_shades()
	door_hinge = _pivot(self, Vector3(3.59, 0.02, 0))
	door_hinge.name = "FrontDoorHinge"
	# Fit the artwork to the casing while retaining the sequence's hinge origin.
	var door_art := _pivot(door_hinge, Vector3(-0.03, 0, 0))
	door_art.add_child(DOOR_LEAF.instantiate())
	var hardware := _pivot(door_art, Vector3(-1.025, 1.09, 0))
	hardware.add_child(DOOR_PLATES.instantiate())
	# The spindle and sliding tongue have their own local transforms.
	door_spindle = _pivot(door_art, hardware.position)
	door_spindle.name = "FrontDoorSpindle"
	door_spindle.add_child(DOOR_SPINDLE.instantiate())
	door_latch = _pivot(door_art, Vector3(-1.10, 1.09, 0))
	door_latch.name = "FrontDoorLatch"
	var tongue := _box(door_latch, Vector3(-0.025, 0, 0), Vector3(0.055, 0.042, 0.035), Color("d49a39"))
	var latch_material := StandardMaterial3D.new()
	latch_material.albedo_color = Color("d49a39")
	latch_material.metallic = 0.72
	latch_material.roughness = 0.28
	tongue.material_override = latch_material
	# The leaf swings north into the hall on the right jamb.
	door_hinge.rotation.y = -PI * 0.5
	var body := StaticBody3D.new()
	door_hinge.add_child(body)
	var shape := CollisionShape3D.new()
	var box_shape := BoxShape3D.new()
	box_shape.size = Vector3(1.18, 2.16, 0.085)
	shape.shape = box_shape
	shape.position = Vector3(-0.59, 1.08, 0)
	body.add_child(shape)
	# A younger form of the cherries outside the house. The level verge is
	# flush with the lawn at y=0. Keep the roots beyond the terrier's walk.
	_tree = _pivot(self, Vector3(-7.3, 0.0, 20.3))
	_tree.name = "WaysideCherry"
	var cherry := LANE_CHERRY.instantiate() as Node3D
	cherry.position.y = -0.025
	cherry.rotation.y = 1.19
	cherry.scale = Vector3(0.57, 0.71, 0.54)
	_tree.add_child(cherry)
	var flowers := WILD_DAISIES.instantiate() as Node3D
	flowers.position = Vector3(-0.19, -0.012, -0.24)
	flowers.rotation.y = 0.76
	flowers.scale = Vector3(1.22, 0.92, 1.09)
	_tree.add_child(flowers)

func _on_opening_phase_changed(next: StringName) -> void:
	# Loading a settled checkpoint can skip arrival in the same frame. Never
	# leave the covered camera cut over the resumed scene.
	if next != &"arrival":
		ride_exit.hide_cover()
		ride_exit.door.set_open(0.0)

func _process(delta: float) -> void:
	var opening := get_parent()
	if not opening:
		return
	var actor = opening.get("adaptive_actor")
	var controller: ChibiPlayer = actor.get("player") if actor else null
	if not controller or not controller.is_node_ready():
		return
	_update_tug_camera(delta, opening, controller)
	if _tug_priority or not _tug_bias.is_zero_approx():
		_set_tug_camera(controller)
	elif not is_zero_approx(_ball_pitch_bias) and opening.get("phase") == &"wait":
		_set_ball_pitch(controller, _ball_pitch_bias)

## Ease a modest side view in only while Chibi is near Mum and standing still.
## A look gesture immediately returns the arm to the player's own orbit.
func _update_tug_camera(delta: float, opening: Node, controller: ChibiPlayer) -> void:
	var phase: StringName = opening.get("phase")
	var player := opening.get("runner") as CharacterBody3D
	if not player or not is_instance_valid(mother):
		_tug_priority = false
		_tug_bias = Vector2.ZERO
		return
	var offset := player.global_position - mother.global_position
	var distance := Vector2(offset.x, offset.z).length()
	var speed := Vector2(player.velocity.x, player.velocity.z).length()
	var age: float = _scene_clock - float(opening.get("_last_request"))
	var ready: bool = opening.get("photo_ready")
	var active := phase == &"wait" and distance < 1.85 and speed < 0.28 \
		and (not ready or age < 1.7)
	# Let football play take the camera before the first request.
	if age > 1.7 and is_instance_valid(arrival_ball):
		var ball_delta := arrival_ball.global_position - player.global_position
		if Vector2(ball_delta.x, ball_delta.z).length() < 0.85:
			active = false
	var orbit := Vector2(float(controller.get("_camera_yaw")), float(controller.get("_camera_pitch")))
	if active:
		if _tug_orbit.is_finite():
			if absf(angle_difference(_tug_orbit.x, orbit.x)) > 0.0005 or absf(_tug_orbit.y - orbit.y) > 0.0005:
				_tug_suppressed = true
		var request := int(opening.get("request_count"))
		# Recheck once the arm has actually risen. A resting hand is a poor
		# landmark for the finger, pat, or the final invitation.
		var sample_pose := request > 0 and age >= (0.43 if request >= 3 else 0.26) and age < 1.6
		if not _tug_orbit.is_finite() or _tug_request != request or (sample_pose and not _tug_sampled):
			var arm := controller.camera_arm
			var view := controller.camera
			var size := view.get_viewport().get_visible_rect().size
			var aspect := maxf(size.x / maxf(size.y, 1.0), 0.5)
			var reach := arm.global_position.distance_to(view.global_position)
			var hand := mother.to_global(Vector3(0.27, 1.25, 0.31))
			_tug_request = request
			_tug_sampled = sample_pose
			if sample_pose:
				hand = mother_rig.hand("r" if request >= 3 else "l")
			elif _tug_request == 2:
				hand = _child_head() if distance < 0.95 else mother.to_global(Vector3(0.14, 1.10, 0.18))
			elif _tug_request >= 3:
				hand = to_global(Vector3(-3.6, 1.43, 7.6))
			_tug_target = TUG_CAMERA.choose(arm.global_position, maxf(reach, 0.5), orbit.y, orbit.x,
				aspect, view.fov, _child_head() - Vector3.UP * 0.14, mother_rig.eyes(), hand, father_rig.eyes())
		_tug_orbit = orbit
		if not _tug_priority and (not is_zero_approx(_ball_camera_shift) or not is_zero_approx(_ball_pitch_bias)):
			_reset_ball_camera()
	else:
		_tug_orbit = Vector2.INF
		_tug_suppressed = false
		_tug_target = Vector2.ZERO
		_tug_request = -1
		_tug_sampled = false
	_tug_priority = active
	if _tug_suppressed or phase != &"wait":
		_tug_bias = Vector2.ZERO
	else:
		var target := _tug_target if active else Vector2.ZERO
		_tug_bias = _tug_bias.move_toward(target, delta * 1.8)

func _set_tug_camera(controller: ChibiPlayer) -> void:
	if not is_instance_valid(controller.camera_arm):
		return
	var pitch := float(controller.get("_display_pitch"))
	var yaw := float(controller.get("_display_yaw"))
	controller.camera_arm.global_rotation = Vector3(clampf(pitch + _tug_bias.y,
		ChibiPlayer.MIN_CAMERA_PITCH, ChibiPlayer.MAX_CAMERA_PITCH), yaw + _tug_bias.x, 0.0)

func _build_photo_shades() -> void:
	var shader := Shader.new()
	shader.code = """shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled;
void fragment() {
	vec2 p = (UV - vec2(.5)) * 2.;
	float edge = 1. - smoothstep(.22, 1., length(p));
	float feet = 1. - smoothstep(.06, .48, length(vec2(abs(p.x)-.32, p.y*.8)));
	ALBEDO = vec3(.055, .028, .012);
	ALPHA = .30 * edge + .29 * feet;
}"""
	var material := ShaderMaterial.new()
	material.shader = shader
	for i in 3:
		var shade := MeshInstance3D.new()
		shade.name = "PhotoFootContact%d" % i
		var plane := PlaneMesh.new()
		plane.size = Vector2(0.86, 0.56) if i < 2 else Vector2(0.62, 0.40)
		shade.mesh = plane
		shade.material_override = material
		shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		shade.hide()
		add_child(shade)
		_photo_shades.append(shade)

func _build_lead() -> void:
	var tube := CylinderMesh.new()
	tube.top_radius = 0.009
	tube.bottom_radius = 0.009
	tube.height = 1.0
	tube.radial_segments = 8
	for i in 3:
		var segment := _mesh(self, Vector3.ZERO, tube, Color("b84935"))
		segment.name = "LeadSegment%d" % i
		_lead.append(segment)
	var loop := TorusMesh.new()
	loop.inner_radius = 0.037
	loop.outer_radius = 0.048
	_lead_handle = _mesh(self, Vector3.ZERO, loop, Color("b84935"))
	_lead_handle.name = "LeadHandle"

func _place_street_walk(t: float) -> void:
	# An elliptical route gives the walker room to turn at either end.
	var a := t * 0.36
	var pos := Vector3(-12.0 + 3.0 * sin(a), 0.17, 18.1 + 0.55 * cos(a))
	var direction := Vector3(3.0 * cos(a), 0, -0.55 * sin(a)).normalized()
	var side := Vector3(direction.z, 0, -direction.x)
	var stride := t * 4.8
	pose(walker, pos, pos + direction, stride)
	# The left hand holds the closed loop above the sewn join.
	var hand: Vector3 = walker.call("hand_socket", 1)
	var dog_pos := pos + direction * 0.88 + side * 0.60
	dog.call("pose_walk", dog_pos, direction, stride * 1.65, 0.15 + 0.15 * sin(t * 1.3))
	var ring: Vector3 = dog.call("collar_point")
	var join := hand + direction * 0.035 + Vector3.DOWN * 0.045
	_lead_handle.global_position = hand + Vector3.DOWN * 0.028
	_lead_handle.global_rotation = Vector3(PI * 0.5, 0, 0)
	_lead_handle.show()
	var points := [join, join.lerp(ring, 0.33) + Vector3.DOWN * 0.09,
		join.lerp(ring, 0.67) + Vector3.DOWN * 0.09, ring]
	for i in 3:
		var start: Vector3 = points[i]
		var end: Vector3 = points[i + 1]
		var delta := end - start
		_lead[i].global_position = (start + end) * 0.5
		_lead[i].global_basis = Basis(Quaternion(Vector3.UP, delta.normalized())).scaled_local(Vector3(1, delta.length(), 1))
		_lead[i].show()

func _place_photo_shades(phase: StringName) -> void:
	var show := phase in [&"photo", &"departure"]
	for shade in _photo_shades:
		shade.visible = show
	if not show:
		return
	var actors: Array[Node3D] = [mother, father, get_parent().get("runner") as Node3D]
	for i in actors.size():
		var actor := actors[i]
		var shade := _photo_shades[i]
		shade.visible = is_instance_valid(actor)
		if shade.visible:
			shade.position = to_local(actor.global_position) + Vector3.UP * 0.012
			shade.rotation.y = actor.global_rotation.y - global_rotation.y

func _pivot(parent: Node3D, pos: Vector3) -> Node3D:
	var n := Node3D.new()
	parent.add_child(n)
	n.position = pos
	return n

func _mat(c: Color) -> StandardMaterial3D:
	if not _materials.has(c):
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.roughness = 0.85
		_materials[c] = m
	return _materials[c]

func _box(parent: Node3D, pos: Vector3, size: Vector3, c: Color) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return _mesh(parent, pos, mesh, c)

func _ball(parent: Node3D, pos: Vector3, size: Vector3, c: Color) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = 0.5
	mesh.height = 1.0
	mesh.radial_segments = 12
	mesh.rings = 8
	var n := _mesh(parent, pos, mesh, c)
	n.scale = size
	return n

func _mesh(parent: Node3D, pos: Vector3, mesh: Mesh, c: Color) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.mesh = mesh
	n.material_override = _mat(c)
	parent.add_child(n)
	n.position = pos
	return n

func _crew(label: String, role: int) -> Node3D:
	var p := CREW.new()
	p.name = label
	add_child(p)
	p.configure(role)
	return p

func _vehicle(big: bool) -> Node3D:
	var p := _pivot(self, Vector3.ZERO)
	var paint := Color("b5a078") if big else Color("70999f")
	var length := 5.5 if big else 4.1
	var width := 2.1 if big else 1.9
	_box(p, Vector3(0, 0.68, 0), Vector3(width, 0.65, length), paint)
	if big:
		_box(p, Vector3(0, 1.75, 0.6), Vector3(width, 2.0, 3.8), Color("d3c4a1"))
		_box(p, Vector3(0, 1.3, -2.0), Vector3(width, 1.25, 1.35), paint)
	else:
		_box(p, Vector3(0, 1.33, 0.2), Vector3(1.65, 0.66, 2.0), paint)
	_box(p, Vector3(0, 1.47, -length * 0.5 + (0.09 if big else 1.22)), Vector3(width * 0.85, 0.45, 0.04), Color("526f75"))
	for x in [-width * 0.5, width * 0.5]:
		for z in [-length * 0.32, length * 0.32]:
			_ball(p, Vector3(x, 0.35, z), Vector3(0.24, 0.69, 0.69), Color("393b35"))
	return p

func pose(p: Node3D, pos: Vector3, target: Vector3, walk: float = 0.0, gesture: float = 0.0) -> void:
	if p == mother or p == father:
		var rig = mother_rig if p == mother else father_rig
		var d := target - pos
		var yaw := atan2(d.x, d.z) if Vector2(d.x, d.z).length_squared() > 0.001 else p.rotation.y
		rig.place(pos, yaw, walk * 0.12, 1.0 if walk != 0 else 0.0, _scene_clock)
		rig.look(to_global(target), 0.45 + clampf(gesture, 0.0, 0.35))
		return
	p.call("pose_at", pos, target, walk, 0.0)

## Sample a polyline by distance so changes of direction preserve walking speed.
func path_point(points: Array, progress: float) -> Vector3:
	var length := 0.0
	for i in range(1, points.size()):
		length += (points[i] as Vector3).distance_to(points[i - 1])
	var distance := clampf(progress, 0, 1) * length
	for i in range(1, points.size()):
		var a: Vector3 = points[i - 1]
		var b: Vector3 = points[i]
		var span := a.distance_to(b)
		if distance <= span and span > 0.0001:
			return a.lerp(b, distance / span)
		distance -= span
	return points[-1]

func _walk(person: Node3D, points: Array, u: float, t: float) -> void:
	var pos := path_point(points, u)
	var target := path_point(points, minf(1.0, u + 0.025))
	if u >= 0.999:
		target = pos + Vector3(0, 0, -1)
	pose(person, pos, target, t * 5 if u > 0 and u < 1 else 0)

## A load stays where its carrier puts it down. The two carriers use separate
## approaches so they can turn through the doorway without crossing each other.
func _carry_worker(person: Node3D, load: Node3D, work: float, offset: float, side: float) -> void:
	# Set the loads on opposite edges of the upper tread. This keeps them
	# visible from the street and leaves the middle of the steps clear.
	var stop := Vector3(3.0 + side * 0.60, -0.45, 2.75)
	var drop := Vector3(3.0 + side * 0.60, -0.15 + (0.19 if side < 0 else 0.17), 2.15)
	var begin := Vector3(-18.7 - (0.6 if side > 0 else 0.0), 0.17, 10.5)
	# Both carriers use the paved approach and climb the porch steps before
	# turning toward their respective spots. A direct line crosses the flowerbed.
	var path := [begin, Vector3(-14.3, 0.17, 11.4), Vector3(-9.7, 0.17, 10.0), Vector3(-4.0, 0.17, 7.7),
		Vector3(1.7, 0.17, 7.6), Vector3(2.83, -0.45, 5.4), Vector3(3.0 + side * 0.12, -0.45, 3.5), stop]
	var enter := [stop, Vector3(3.0 + side * 0.10, -0.30, 2.45), Vector3(3.0 + side * 0.10, -0.15, 2.15),
		Vector3(3.0, 0, 1.80), Vector3(3.0, 0, 0.65),
		Vector3(3.0, 0, -0.75), Vector3(3.0 + side * 0.7, 0, -3.4)]
	# Let Chibi clear the view before the carriers cross the street.
	var travel := smoothstep(0.85 + offset, 5.25 + offset, work)
	var lower := smoothstep(5.25 + offset, 6.13 + offset, work)
	var rise := smoothstep(6.20 + offset, 6.95 + offset, work)
	var depart := smoothstep(6.80 + offset, 9.10 + offset, work)
	var pos := path_point(path, travel)
	var aim := path_point(path, minf(1.0, travel + 0.025))
	if travel >= 0.999:
		aim = drop
	if depart > 0:
		pos = path_point(enter, depart)
		aim = path_point(enter, minf(1.0, depart + 0.025))
	var walk := work * 5.8 if (travel > 0 and travel < 1) or (depart > 0 and depart < 1) else 0.0
	person.call("pose_at", pos, aim, walk, lower * (1.0 - rise))
	var carry_center := person.to_global(Vector3(0, 1.10, 0.35))
	load.global_position = carry_center.lerp(to_global(drop), lower)
	var rotation_y := person.global_rotation.y
	load.global_rotation = Vector3(0, rotation_y * (1.0 - lower), 0)
	if lower < 1.0:
		person.call("grip", load.global_position, 0.20 if side < 0 else 0.22, 1.0)
	elif rise < 1.0:
		person.call("grip", load.global_position, 0.20 if side < 0 else 0.22, 1.0 - rise)
	person.visible = depart < 1.0

func _animate_crew(t: float, phase: StringName, pt: float) -> void:
	if phase == &"arrival" and _work_start < 0:
		_work_start = t - pt
	var work := maxf(0.0, t - _work_start) if _work_start >= 0 else 30.0
	var outside := phase in [&"arrival", &"wait", &"photo", &"departure"]
	if outside:
		_carry_worker(second_mover, box_load, work, 0.0, -1.0)
		_carry_worker(third_mover, blanket_load, work, 0.55, 1.0)
	else:
		second_mover.hide()
		third_mover.hide()
	# On a resumed scene the carriers are already indoors.
	if _work_start < 0:
		box_load.position = Vector3(2.40, 0.04, 2.15)
		blanket_load.position = Vector3(3.60, 0.02, 2.15)
		box_load.rotation = Vector3.ZERO
		blanket_load.rotation = Vector3.ZERO
	box_load.visible = work > 0.15
	blanket_load.visible = work > 0.70
	trolley.position = Vector3(-18.6, 0.17, 10.5)
	trolley.visible = phase == &"arrival" and work < 6.5
	var lead_travel := smoothstep(0.85, 5.5, work)
	var lead_path := [Vector3(-18.2, 0.17, 10.4), Vector3(-13.8, 0.17, 11.3), Vector3(-7.4, 0.17, 9.3),
		Vector3(-1.4, -0.45, 5.9), Vector3(3.8, -0.45, 6.3)]
	var lead_pos := path_point(lead_path, lead_travel)
	var lead_aim := path_point(lead_path, minf(1.0, lead_travel + 0.025))
	if lead_travel >= 0.999:
		lead_aim = Vector3(1.58, -0.45, 4.25)
	pose(mover, lead_pos, lead_aim, work * 5 if lead_travel > 0 and lead_travel < 1 else 0)
	mover.visible = outside

func animate(t: float, phase: StringName, asks: int, pt: float, request_age := 99.0) -> void:
	_scene_clock = t
	if phase != &"wait" and (not is_zero_approx(_ball_camera_shift) or not is_zero_approx(_ball_pitch_bias)):
		_reset_ball_camera()
	arrival_ball.visible = phase in [&"arrival", &"wait"]
	var photo := phase in [&"photo", &"departure", &"dash", &"inside"]
	var leaving := phase in [&"departure", &"dash", &"inside"]
	var drive_time := 0.0
	if phase == &"departure":
		drive_time = maxf(0.0, pt - 5.6)
	elif phase == &"dash":
		drive_time = 2.4 + pt
	elif phase == &"inside":
		drive_time = 5.9 + pt
	var distance := 4.5 * (drive_time - 0.6 * (1.0 - exp(-drive_time / 0.6)))
	var road := [
		Vector3(-21.5, 0.17, 10.5), Vector3(-27, 0.17, 14),
		Vector3(-45, 0.17, 14), Vector3(-55, 0.17, 11),
		Vector3(-60, 0.17, 0), Vector3(-60, 0.17, -20),
		Vector3(-67, 0.17, -37), Vector3(-85, 0.17, -50),
		Vector3(-110, 0.17, -80), Vector3(-145, 0.17, -123)
	]
	var road_length := 0.0
	for i in range(1, road.size()):
		road_length += road[i - 1].distance_to(road[i])
	var truck_u := clampf(distance / road_length, 0, 1)
	truck.position = path_point(road, truck_u)
	var forward := path_point(road, minf(1, truck_u + 0.01)) - truck.position
	var road_yaw := atan2(-forward.x, -forward.z) if forward.length_squared() > 0.001 else 0.0
	truck.rotation.y = lerp_angle(PI * 0.5, road_yaw, smoothstep(0.0, 0.7, drive_time))
	car.position = Vector3(-8, 0.203, 5)
	car.rotation.y = PI
	if phase == &"arrival":
		ride_exit.door.install(car)
		ride_exit.door.set_open(RIDE_EXIT.door_open(pt))
	else:
		ride_exit.door.set_open(0.0)
		ride_exit.hide_cover()
	var mum_wait := MUM_WAIT
	# Stand a little farther into the drive so both faces read from Chibi's lens.
	var dad_wait := DAD_WAIT
	var mum_photo := Vector3(-0.80, -0.45, 3.5)
	var dad_photo := Vector3(0.80, -0.45, 3.5)
	var greet_dad := Vector3(1.58, -0.45, 4.25)
	var greet_mover := Vector3(2.22, -0.45, 4.25)
	pose(mother, mum_photo if photo else mum_wait, Vector3(0, 1, 8) if photo else dad_wait, 0, 0.12 * sin(t * 2))
	if phase == &"arrival":
		ride_exit.pose_dad(self, pt)
	elif phase == &"wait":
		pose(father, dad_wait + _dad_step, DAD_LOOK + _dad_step,
			_dad_stride if _dad_step.distance_to(_dad_step_target) > 0.005 else 0.0)
	else:
		pose(father, dad_photo if photo else dad_wait, Vector3(0, 1, 8) if photo else DAD_LOOK)
	if phase == &"photo":
		# Give the portrait a relaxed outline while leaving the centre clear for Chibi.
		# The two outer hands rest at the waist, with each head angled inwards.
		var lens := to_global(Vector3(0.30, 1.10, 7.25))
		mother_rig.look(lens, 0.90, -0.11)
		mother_rig.photo_lids()
		if photo_pose == &"silly":
			# Dad squints and tilts as the pose settles, matching Chibi's joke.
			var joke := smoothstep(1.55, 2.18, pt)
			father_rig.look(lens, 1.0, lerpf(0.08, -0.22, joke), -0.10 * joke)
			father_rig.photo_lids(joke)
		else:
			father_rig.look(lens, 0.86, 0.08)
			father_rig.photo_lids()
		mother_rig.reach("r", to_global(mum_photo + Vector3(-0.23, 0.88, 0.14)),
			0.90, Vector3(-0.95, -0.22, 0.16))
		father_rig.reach("l", to_global(dad_photo + Vector3(0.25, 0.91, 0.15)), 0.90)
	if phase == &"arrival":
		var u := smoothstep(0.1, 1.0, pt / 7.0)
		# Mum clears the passenger door before crossing to the far side of
		# Chibi. Her path stays clear of the child's silhouette from the street.
		_walk(mother, [Vector3(-6.7, 0.17, 4.8), Vector3(-4.5, 0.17, 6.6), mum_wait],
			smoothstep(0.12, 1.0, u), t)
	if phase == &"wait" and request_age < 1.6 and asks in [1, 2] and not photo_ready:
		mother_rig.answer_tug(asks, _child_head(), request_age)
	if phase == &"wait" and photo_ready:
		# Mum calls to Chibi, then points to the place between the parents.
		var lift := smoothstep(0.0, 0.4, request_age) if asks >= 3 else 1.0
		var wave := (0.68 + 0.25 * sin(t * 3.3)) * lift
		mother_rig.look(_child_head(), 0.99, 0.10 * lift, -0.04 * lift)
		mother_rig.reach("r", to_global(Vector3(-3.6, 1.43 + 0.13 * sin(t * 3.3), 7.6)), wave)
	if phase == &"wait":
		dad_return.pose(father_rig)
	elif dad_return.time >= 0.0:
		dad_return.reset()
	_animate_crew(t, phase, pt)
	if phase == &"departure":
		var join := smoothstep(0, 1.5, pt)
		var dad_now := path_point([dad_photo, Vector3(2.1, -0.45, 3.8), greet_dad], join)
		pose(father, dad_now, greet_mover, t * 4 if join < 1 else 0)
		var mover_now: Vector3
		if pt < 1.5:
			mover_now = path_point([Vector3(3.8, -0.45, 6.3), greet_mover], join)
		else:
			mover_now = path_point([
				greet_mover, Vector3(-2, -0.45, 5.8), Vector3(-4, 0.17, 8.5),
				Vector3(-15.0, 0.17, 11.4), Vector3(-18.7, 0.17, 10.5)
			], smoothstep(2.5, 5.6, pt))
		pose(mover, mover_now, dad_now if pt < 2.5 else truck.position, t * 5 if pt < 1.5 or pt > 2.5 else 0)
		if pt >= 1.5 and pt <= 2.5:
			var contact := (greet_dad + greet_mover) * 0.5 + Vector3(0, 1.18 + sin(pt * 12) * 0.025, 0.0)
			_reach_hand(father, contact)
			_reach_hand(mover, contact)
		if pt > 5.0:
			mover.position = mover_now.lerp(Vector3(-20.0, 1.0, 10.5), smoothstep(5.0, 5.6, pt))
		mover.visible = pt < 5.6
	if phase in [&"dash", &"inside"]:
		var time := pt if phase == &"dash" else 3.5
		var mum_path := [
			mum_photo, Vector3(-0.5, -0.45, 4.2), Vector3(2.8, -0.45, 3.5),
			Vector3(3, -0.30, 2.45), Vector3(3, -0.15, 2.15),
			Vector3(3, 0, 1.8), Vector3(3, 0, -0.2), Vector3(2.2, 0, -2.4)
		]
		var dad_path := [
			greet_dad, Vector3(3.5, -0.45, 4.1), Vector3(3, -0.30, 2.45),
			Vector3(3, -0.15, 2.15), Vector3(3, 0, 1.8),
			Vector3(3, 0, -0.2), Vector3(3.4, 0, -2.5)
		]
		_walk(mother, mum_path, smoothstep(0.55, 2.45, time), t)
		_walk(father, dad_path, smoothstep(1.25, 3.1, time), t)
		mover.visible = false
		second_mover.visible = false
		third_mover.visible = false
		trolley.visible = false
	if phase == &"inside":
		mover.visible = false
		second_mover.visible = false
		third_mover.visible = false
		trolley.visible = false
	_place_street_walk(t)
	# Place the camera just behind its optical centre so it never fills its own view.
	camera_prop.visible = phase in [&"photo", &"departure"]
	camera_prop.position = Vector3(0, 0.65, 8.62)
	door_hinge.rotation.y = -PI * 0.5
	_place_photo_shades(phase)

func _child_head() -> Vector3:
	var adaptive := get_parent().get_node_or_null("AdaptiveActor") if get_parent() else null
	if adaptive:
		var child := adaptive.get("body") as Node3D
		if is_instance_valid(child):
			return child.global_position + Vector3.UP * 1.02
	return to_global(Vector3(-5.0, 1.1, 7.5))

func _reach_hand(person: Node3D, target: Vector3) -> void:
	if person == mother:
		mother_rig.reach("r", to_global(target), 1.0)
		return
	if person == father:
		father_rig.reach("r", to_global(target), 1.0)
		return
	person.call("reach_hand", to_global(target))

func close_door(amount: float) -> void:
	door_hinge.rotation.y = lerpf(-PI * 0.5, 0.0, clampf(amount, 0.0, 1.0))

func set_ride_mode(enabled: bool) -> void:
	for item in [mother, father, mover, second_mover, third_mover, car, dog, walker, trolley, camera_prop]:
		item.visible = not enabled
	box_load.hide()
	blanket_load.hide()
	_lead_handle.visible = not enabled
	for segment in _lead:
		segment.visible = not enabled
	_work_start = -1.0
	truck.visible = true
	truck.position = Vector3(-21.5, 0.17, 10.5)
	truck.rotation.y = PI * 0.5
	if is_instance_valid(road_gate):
		road_gate.set_closed(0.0 if enabled else 1.0)
	if enabled:
		ball_motion.reset(Vector3(-4.8, 0, 7.25))
		dad_return.reset()
		_dad_step = Vector3.ZERO
		_dad_step_target = Vector3.ZERO
		_dad_stride = 0.0
		_reset_ball_camera()
	if is_instance_valid(arrival_ball):
		arrival_ball.visible = not enabled

func set_gate_closed(amount: float) -> void:
	if is_instance_valid(road_gate):
		road_gate.set_closed(maxf(road_gate.closed, amount))

func _build_arrival_ball() -> void:
	arrival_ball = Node3D.new()
	arrival_ball.name = "DrivewayFootball"
	add_child(arrival_ball)
	FOOTBALL_SKIN.new().build(arrival_ball, BALL_MOTION.RADIUS)
	ball_motion.reset(Vector3(-4.8, 0, 7.25))
	arrival_ball.position = Vector3(-4.8, DRIVE_GRADE + BALL_MOTION.RADIUS + 0.002, 7.25)

func advance_ball(delta: float, player: CharacterBody3D, phase: StringName) -> void:
	if phase != &"wait" or not is_instance_valid(arrival_ball):
		return
	ball_motion.advance(delta, player.global_position, player.velocity, Rect2(-10.5, 5.45, 10.0, 5.7),
		DRIVE_GRADE + BALL_MOTION.RADIUS + 0.002)
	arrival_ball.position = ball_motion.position + Vector3.UP * (DRIVE_GRADE + BALL_MOTION.RADIUS + 0.002)
	var centre := to_global(arrival_ball.position)
	_shift_ball_camera(delta, player, centre)
	_step_dad(delta, centre)
	# The interception is planned from the current feet, after the side step.
	pose(father, DAD_WAIT + _dad_step, DAD_LOOK + _dad_step,
		_dad_stride if _dad_step.distance_to(_dad_step_target) > 0.005 else 0.0)
	if dad_return.time >= 0.0 or _dad_step.distance_to(_dad_step_target) <= 0.035:
		dad_return.advance(delta, ball_motion, centre, player.global_position, father_rig)
	arrival_ball.basis = ball_motion.orientation

## A small shoulder offset keeps the ball visible beside the feet. Orbit and
## zoom remain entirely under the player's control.
func _shift_ball_camera(delta: float, player: CharacterBody3D, centre: Vector3) -> void:
	if _tug_priority or not _tug_bias.is_zero_approx():
		return
	var follow := get_parent().get("gameplay_camera") as Camera3D
	var actor = get_parent().get("adaptive_actor")
	var controller: ChibiPlayer = actor.get("player") if actor else null
	if not follow or not controller:
		return
	var relative := centre - player.global_position
	relative.y = 0.0
	# Read the controller's orbit without changing its stored user angles. The
	# opening applies its bias after the controller has positioned the arm.
	var yaw := float(controller.get("_camera_yaw"))
	var pitch := float(controller.get("_camera_pitch"))
	if relative.length() > 2.4:
		_ball_camera_suppressed = false
	elif is_finite(_ball_orbit_yaw) and (absf(angle_difference(_ball_orbit_yaw, yaw)) > 0.0005
			or absf(_ball_orbit_pitch - pitch) > 0.0005):
		# Respect an orbit gesture for the rest of this approach.
		_ball_camera_suppressed = true
	_ball_orbit_yaw = yaw
	_ball_orbit_pitch = pitch
	var across := relative.dot(follow.global_basis.x)
	if absf(across) > 0.16:
		_ball_camera_side = signf(across)
	var amount := 1.0 - smoothstep(0.45, 1.8, relative.length())
	if _ball_camera_suppressed:
		amount = 0.0
	_ball_pitch_bias = move_toward(_ball_pitch_bias, -0.26 * amount, delta * 1.2)
	_set_ball_pitch(controller, _ball_pitch_bias)
	_ball_camera_shift = move_toward(_ball_camera_shift, _ball_camera_side * amount * 0.85, delta * 4.0)
	follow.h_offset = _ball_camera_shift

func _reset_ball_camera() -> void:
	_ball_camera_shift = 0.0
	_ball_pitch_bias = 0.0
	_ball_camera_side = 1.0
	_ball_orbit_yaw = INF
	_ball_orbit_pitch = INF
	_ball_camera_suppressed = false
	var follow := get_parent().get("gameplay_camera") as Camera3D if get_parent() else null
	if follow:
		follow.h_offset = 0.0
	var actor = get_parent().get("adaptive_actor") if get_parent() else null
	var controller: ChibiPlayer = actor.get("player") if actor else null
	if controller:
		_set_ball_pitch(controller, 0.0)

func _set_ball_pitch(controller: ChibiPlayer, bias: float) -> void:
	if not controller.is_node_ready() or not is_instance_valid(controller.camera_arm):
		return
	var pitch := float(controller.get("_display_pitch"))
	var yaw := float(controller.get("_display_yaw"))
	controller.camera_arm.global_rotation = Vector3(clampf(pitch + bias,
		ChibiPlayer.MIN_CAMERA_PITCH, ChibiPlayer.MAX_CAMERA_PITCH), yaw, 0.0)

## A short lateral step gives Dad a second reachable lane. Keep his body clear
## of Mum and hold the step through the strike before easing back to his mark.
func _step_dad(delta: float, centre: Vector3) -> void:
	if dad_return.time < 0.0:
		_dad_step_target = Vector3.ZERO
		var velocity: Vector3 = ball_motion.velocity
		velocity.y = 0.0
		var speed := velocity.length()
		if ball_motion.kick_count > 0 and speed > 0.65:
			var direction := velocity / speed
			var facing: Vector3 = father.global_basis.z
			facing.y = 0.0
			facing = facing.normalized()
			var approach := direction.dot(facing)
			if approach < -0.45:
				var lateral := facing.cross(Vector3.UP).normalized()
				var best := INF
				var shift := 0.0
				for side: String in ["l", "r"]:
					var anchor: Vector3 = father_rig.rest_toe(side) - global_basis * _dad_step \
						+ facing * (DAD_RETURN.CONTACT_SIDE + 0.105) + Vector3.UP * DAD_RETURN.CONTACT_DROP
					var run := (anchor - centre).dot(facing) / approach
					var offset := (centre + direction * run - anchor).dot(lateral)
					if run > 0.0 and run < speed * 0.75 and absf(offset) < best:
						best = absf(offset)
						shift = offset
				if best > 0.14 and best < 0.70:
					var candidate := lateral * signf(shift) * clampf(best - 0.09, 0.0, 0.52)
					var local_step := global_basis.inverse() * candidate
					var proposed := to_global(DAD_WAIT + local_step)
					if proposed.distance_to(to_global(MUM_WAIT)) >= 0.68:
						_dad_step_target = local_step
	var previous := _dad_step
	_dad_step = _dad_step.move_toward(_dad_step_target, delta * 2.2)
	if previous.distance_squared_to(_dad_step) > 0.000001:
		_dad_stride += delta * 5.0
	else:
		_dad_stride = 0.0
