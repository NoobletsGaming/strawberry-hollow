extends Node3D
## Temporary wordless performance. The opening owns the runner and the handoff.

const S := preload("res://features/act_opening/ride_shapes.gd")
const SOUND := preload("res://features/act_opening/lunch_sound.gd")
const CHIBI := preload("res://features/character/chibi_visual.tscn")
const SeatedChibi := preload("res://features/act_opening/seated_chibi.gd")
const MUM := preload("res://features/act_opening/family/mum.gd")
const DAD := preload("res://features/act_opening/family/dad.gd")
const WALK := preload("res://assets/characters/animations/clips/Walk_Fwd.res")
const DETAILS := {
	"berry_tray": preload("res://features/houses/family_house/details/berry_tray.glb"),
	"sandwich": preload("res://features/houses/family_house/details/sandwich.glb"),
	"wrapper": preload("res://features/houses/family_house/details/wrapper.glb"),
	"napkin": preload("res://features/houses/family_house/details/napkin.glb"),
	"milk": preload("res://features/houses/family_house/details/milk.glb"),
	"coffee": preload("res://features/houses/family_house/details/coffee.glb"),
	"pen": preload("res://features/houses/family_house/details/pen.glb"),
	"binder": preload("res://features/houses/family_house/details/binder.glb"),
	"phone": preload("res://features/houses/family_house/details/phone.glb"),
	"keys": preload("res://features/houses/family_house/details/keys.glb"),
	"brochure_0": preload("res://features/houses/family_house/details/brochure_0.glb"),
	"brochure_1": preload("res://features/houses/family_house/details/brochure_1.glb"),
	"brochure_2": preload("res://features/houses/family_house/details/brochure_2.glb"),
}
const DURATION := 32.0
const CHILD_SEAT := Vector3(1.40, 0, -4.95)
const BESIDE_CHAIR := Vector3(1.00, 0, -4.95)
const MUM_SEAT := Vector3(2.05, 0, -5.78)
const DAD_SEAT := Vector3(3.05, 0, -5.78)
const HALL := Vector3(3, 0, -1)
const DOOR_NOTE := Vector3(2.91, 1.28, -0.06)
const WRITING := Vector3(2.18, 0.748, -5.12)
const MAP_REST := Vector3(1.815, 0.748, -4.89)
const BINDER_REST := Vector3(2.36, 0.742, -5.49)
const KEYS_REST := Vector3(3.14, 0.742, -5.39)
# The rim and the pad of Dad's little finger, in his palm's local frame.
const KEY_RIM := Vector3(0.003, 0.0051, 0.015)
const KEY_HOOK := Vector3(-0.030211, -0.056395, 0.085774)
const PAPER := Color("f2e2b9")
const INK := Color("386b68")

signal finished
var elapsed := 0.0
var attempt_count := 0
var note_on_door := false
var _opening: Node
var _child: Node3D
var _seated_chibi := SeatedChibi.new()
var _mum: Node3D
var _dad: Node3D
var mother := MUM.new()
var father := DAD.new()
var _child_rig: Skeleton3D
var _note: Node3D
var _panels: Array[Node3D] = []
var _sound: Node
const CUE_TIMES := [5.3, 6.2, 7.72, 10.85, 14.1, 16.4, 19.2, 21.4, 24.6, 25.1, 29.3]
const CUE_KINDS := ["slurp", "laugh", "child", "dad", "mum", "breath", "paper", "pen", "keys", "dad", "mum"]
var _cue_index := 0
var _done := false
var _drawing: ShaderMaterial
var _ink_segments: Array[Vector4] = []
var _wrapper_fold: Node3D
var _pen: Node3D
var _binder: Node3D
var _phone: Node3D
var _keys: Node3D
var _travel_shoe: Node3D
var _shoe_rest := Transform3D.IDENTITY
var _caption_layer: CanvasLayer
var _caption_text: Label
var _caption_panel: PanelContainer
var _lunch_chair: Node3D
var _chairs: Array[Node3D] = []
var _chair_visibility: Array[bool] = []

func start(opening: Node) -> void:
	_opening = opening
	elapsed = 0.0
	attempt_count = 0
	note_on_door = false
	_cue_index = 0
	_done = false
	_opening._disable_runner()
	_opening.runner.visible = false
	if is_instance_valid(_opening.stage):
		_opening.stage.mother.visible = false
		_opening.stage.father.visible = false
	_child = _make_chibi()
	_mum = mother.mount(self)
	_dad = father.mount(self)
	_arrange_chairs()
	_props()
	_build_goodbye_shoe()
	_build_captions()
	_sound = SOUND.new()
	add_child(_sound)
	_update()

func _arrange_chairs() -> void:
	# Seat Chibi at the short end of the table, where all three faces can be
	# seen together. The original chairs return when the family leaves.
	for path: String in ["Survey/House/CommonRooms/Chair00", "Survey/House/CommonRooms/Chair10"]:
		var chair := _opening.get_node_or_null(path) as Node3D
		if not chair:
			continue
		if not _lunch_chair:
			_lunch_chair = chair.duplicate() as Node3D
			add_child(_lunch_chair)
			_lunch_chair.position = CHILD_SEAT
			_lunch_chair.rotation.y = PI * 0.5
		_chairs.append(chair)
		_chair_visibility.append(chair.visible)
		chair.hide()
	tree_exiting.connect(_restore_chairs, CONNECT_ONE_SHOT)

func _restore_chairs() -> void:
	for i in _chairs.size():
		if is_instance_valid(_chairs[i]):
			_chairs[i].visible = _chair_visibility[i]
	_chairs.clear()
	_chair_visibility.clear()
	if is_instance_valid(_lunch_chair):
		_lunch_chair.hide()

func _build_goodbye_shoe() -> void:
	var home = _opening.get_node_or_null("Home")
	if not home or not is_instance_valid(home.loose_shoe):
		return
	_travel_shoe = home.loose_shoe.duplicate() as Node3D
	add_child(_travel_shoe)
	_shoe_rest = home.loose_shoe.global_transform
	_travel_shoe.global_transform = _shoe_rest
	_travel_shoe.hide()

func _build_captions() -> void:
	_caption_layer = CanvasLayer.new()
	_caption_layer.layer = 14
	add_child(_caption_layer)
	_caption_panel = PanelContainer.new()
	_caption_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.15, 0.19, 0.15, 0.91)
	style.set_corner_radius_all(10)
	style.content_margin_left = 14
	style.content_margin_right = 14
	style.content_margin_top = 9
	style.content_margin_bottom = 9
	_caption_panel.add_theme_stylebox_override("panel", style)
	_caption_layer.add_child(_caption_panel)
	_caption_panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_caption_panel.anchor_right = 0.58
	_caption_panel.offset_left = 18
	_caption_panel.offset_right = -8
	_caption_panel.offset_top = -105
	_caption_panel.offset_bottom = -18
	_caption_text = Label.new()
	_caption_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_caption_text.add_theme_font_size_override("font_size", 18)
	_caption_panel.add_child(_caption_text)
	_caption_panel.hide()

func _update_captions(t: float) -> void:
	var lines := [
		[7.7, 10.65, "Chibi  ·  That’s the pink tree! Could we go there?"],
		[10.85, 14.0, "Dad  ·  The golf course is just past the park."],
		[14.1, 17.5, "Mum  ·  And the tennis courts are right beside it."],
		[25.1, 29.2, "Dad  ·  We’re off to the club, love. We won’t be long."],
		[29.3, 31.9, "Mum  ·  We’ll be back later. Your map is on the door."]
	]
	_caption_panel.hide()
	for line in lines:
		if t >= float(line[0]) and t < float(line[1]):
			_caption_text.text = line[2]
			_caption_panel.show()
			return

func _update_goodbye_shoe(t: float) -> void:
	if not is_instance_valid(_travel_shoe) or not _child_rig:
		return
	var home = _opening.get_node_or_null("Home")
	var lift := smoothstep(28.35, 29.65, t) * (1.0 - smoothstep(30.15, 31.55, t))
	var foot := _child_rig.find_bone("foot_r")
	if foot >= 0:
		var at: Vector3 = _child_rig.global_transform * _child_rig.get_bone_global_pose(foot).origin
		var contact := Transform3D(Basis(Vector3.UP, _child.rotation.y), at + Vector3(0, -0.04, -0.03))
		_travel_shoe.global_transform = _shoe_rest.interpolate_with(contact, lift)
		_travel_shoe.global_position.y += sin(PI * lift) * 0.06
	_travel_shoe.visible = lift > 0.001
	if home and is_instance_valid(home.loose_shoe):
		home.loose_shoe.visible = lift <= 0.001

func _make_chibi() -> Node3D:
	var actor := Node3D.new()
	actor.name = "Chibi"
	add_child(actor)
	var model := CHIBI.instantiate() as Node3D
	actor.add_child(model)
	model.rotation.y = PI
	var rigs := model.find_children("*", "Skeleton3D", true, false)
	if not rigs.is_empty():
		_child_rig = rigs[0] as Skeleton3D
	_seated_chibi.setup(actor, model, _child_rig)
	return actor


func _detail(parent: Node3D, kind: String, pos: Vector3) -> Node3D:
	var item := (DETAILS[kind] as PackedScene).instantiate() as Node3D
	parent.add_child(item)
	item.position = pos
	return item

func _props() -> void:
	# Each sandwich is already folded into paper. The berries are shared.
	for pos: Vector3 in [Vector3(2.04, 0.742, -5.19), Vector3(3.04, 0.742, -5.19), Vector3(1.88, 0.742, -4.91)]:
		_detail(self, "sandwich", pos + Vector3(0, 0, 0.133))
		_detail(self, "napkin", pos + Vector3(0.143, 0, 0))
	_make_berry_box()
	_detail(self, "milk", Vector3(1.82, 0.742, -4.69))
	_detail(self, "coffee", Vector3(1.88, 0.742, -5.32))
	_detail(self, "coffee", Vector3(3.27, 0.742, -5.32))
	_pen = _detail(self, "pen", Vector3(2.18, 0.742, -5.1))
	_binder = _detail(self, "binder", BINDER_REST)
	_phone = _detail(self, "phone", BINDER_REST + Vector3.UP * 0.019)
	_keys = _detail(self, "keys", KEYS_REST)
	_build_note()
	_wrapper_fold = Node3D.new()
	_wrapper_fold.name = "FoldableWaxCorner"
	add_child(_wrapper_fold)
	# Keep the wrapper clear of the open map at Chibi's end of the table.
	_wrapper_fold.position = Vector3(1.75, 0.746, -4.78)
	_detail(_wrapper_fold, "wrapper", Vector3(-0.035, 0, 0))

func _make_berry_box() -> Node3D:
	var box := _detail(self, "berry_tray", Vector3(3.06, 0.742, -4.72))
	box.name = "SharedStrawberries"
	# Reuse the fruit pieces from the approved tray, keeping its paper shell.
	var fruit: Array[Node3D] = []
	for label: String in ["Berry", "Ivory", "Leaf"]:
		var piece := box.find_child(label, true, false) as Node3D
		if not piece:
			return box
		fruit.append(piece)
	var centers := [Vector3(-0.030, 0.010, -0.025), Vector3(0.030, 0.010, -0.025),
		Vector3(-0.030, 0.010, 0.025), Vector3(0.030, 0.010, 0.025)]
	var to_box := box.global_transform.affine_inverse()
	for piece: Node3D in fruit:
		var local := to_box * piece.global_transform
		for i in centers.size():
			var copy := piece.duplicate() as Node3D
			copy.name = "Fruit%s%d" % [piece.name, i]
			box.add_child(copy)
			var turn := Basis(Vector3.UP, float(i) * 1.4).scaled(Vector3.ONE * 0.53)
			copy.transform = Transform3D(turn, centers[i]) * local
		piece.hide()
	box.scale = Vector3.ONE * 1.45
	return box

func _build_note() -> void:
	_note = Node3D.new()
	_note.name = "Brochure"
	add_child(_note)
	# Each panel has its own printed front and reverse and pivots at its crease.
	for i in 3:
		var panel := Node3D.new()
		_note.add_child(panel)
		_panels.append(panel)
		var leaf := _detail(panel, "brochure_" + str(i), Vector3(-0.099 if i == 0 else 0, 0, 0))
		var inked := leaf.find_child("BrochureFront",true,false) as MeshInstance3D
		if inked:
			var paper := inked.get_active_material(0) as StandardMaterial3D
			if paper and paper.albedo_texture:
				var stock := ShaderMaterial.new()
				stock.shader = preload("res://features/hollow/bank/paper.gdshader")
				stock.set_shader_parameter(&"print_art",paper.albedo_texture)
				stock.set_shader_parameter(&"panel",float(i))
				inked.material_override = stock
	# The drawing sits in the clear margin of the middle panel.
	var middle := _panels[1]
	var hand := preload("res://features/hollow/bank/house_and_clock.gd").new()
	_drawing = hand.build(middle,INK)
	_ink_segments = hand.points

## Return the same open, printed map without starting the lunch scene.
static func printed_map() -> Node3D:
	# Load lazily to avoid a cyclic preload of this script.
	var maker: Node3D = load("res://features/act_opening/lunch.gd").new()
	maker.call("_build_note")
	var note := maker.get("_note") as Node3D
	maker.remove_child(note)
	maker.free()
	for i in 3:
		var panel := note.get_child(i) as Node3D
		panel.position = Vector3([0.099, 0.099, 0.198][i], 0, 0)
	return note

## Rebuild only the folded map when resuming after the family has left.
func restore_brochure(opening: Node, carried: bool) -> Node3D:
	_opening = opening
	_build_note()
	_panels[0].position = Vector3(0.099, 0, 0)
	_panels[1].position = Vector3(0.099, 0, 0)
	_panels[2].position = Vector3(0.198, 0, 0)
	_panels[0].rotation.z = -PI
	_panels[2].rotation.z = PI
	_panels[2].position.y = 0.004
	var hinge: Node3D = opening.stage.door_hinge
	var on_door := Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), DOOR_NOTE)
	var closed_hinge := Transform3D(Basis.IDENTITY, Vector3(3.59, 0.02, 0))
	_note.global_transform = hinge.global_transform * closed_hinge.affine_inverse() * on_door
	_note.reparent(hinge, true)
	_note.visible = not carried
	note_on_door = true
	elapsed = DURATION
	_done = true
	return _note

func advance(delta: float) -> void:
	if _done or delta <= 0:
		return
	elapsed = minf(DURATION, elapsed + delta)
	while _cue_index < CUE_TIMES.size() and elapsed >= CUE_TIMES[_cue_index]:
		_sound.cue(CUE_KINDS[_cue_index], _cue_index)
		_cue_index += 1
	_update()
	if elapsed >= DURATION:
		_done = true
		_child.hide()
		_mum.hide()
		_dad.hide()
		_restore_chairs()
		finished.emit()

func _update() -> void:
	var t := elapsed
	var approach := smoothstep(0.0, 3.85, t)
	var leave := smoothstep(25.5, 30.0, t)
	var child_pos := _path([HALL, Vector3(1.0, 0, -2.9), BESIDE_CHAIR], approach)
	if t >= 24.7:
		# Leave a clear view of both parents as they reach the door.
		child_pos = _path([BESIDE_CHAIR, Vector3(1.0, 0, -2.9), Vector3(2.35, 0, -1.7)], leave)
		child_pos = child_pos.lerp(HALL, smoothstep(31.5, 32.0, t))
	var sit_child := smoothstep(3.8, 5.0, t) * (1.0 - smoothstep(24.7, 25.5, t))
	# Climb onto the front edge from the side. The chair is 0.477 m
	# high and Chibi's seated shorts are 0.25 m above her root.
	child_pos = child_pos.lerp(CHILD_SEAT, sit_child)
	var trace_lean := _beat(t, 11.7, 12.4, 13.4, 14.2)
	child_pos.x += 0.12 * trace_lean
	child_pos.y = 0.227 * sit_child + 0.12 * sin(PI * sit_child)
	var child_yaw := lerpf(-0.55, -PI * 0.5, smoothstep(2.5, 4.7, t))
	child_yaw = lerp_angle(child_yaw, PI, smoothstep(24.7, 26.0, t))
	var child_walk := smoothstep(0.0, 0.5, t) * (1.0 - smoothstep(3.7, 4.6, t))
	child_walk += smoothstep(25.2, 25.7, t) * (1.0 - smoothstep(29.0, 30.0, t))
	var adults_leave := smoothstep(25.0, 29.35, t)
	var mum_pos := _path([MUM_SEAT, Vector3(1.35, 0, -5.6), Vector3(1.35, 0, -2.5), Vector3(2.785, 0, -0.435)], adults_leave)
	var dad_pos := _path([DAD_SEAT, Vector3(3.95, 0, -5.7), Vector3(4.12, 0, -2.5), Vector3(3.41, 0, -1.46)], adults_leave)
	# After pinning the note, step clear of the inward swinging door.
	var step_back := smoothstep(29.38, 30.16, t)
	mum_pos += Vector3(-0.50, 0, -0.30) * step_back
	var departure := smoothstep(30.78, 32.0, t)
	var follow := smoothstep(30.99, 32.0, t)
	mum_pos = mum_pos.lerp(Vector3(2.81, 0, 1.24), departure)
	dad_pos = dad_pos.lerp(Vector3(3.06, 0, 0.69), follow)
	_mum.visible = t < 31.95
	_dad.visible = t < 32.0
	var farewell := _beat(t, 29.36, 30.06, 30.7, 31.15)
	var dad_turn := _beat(t, 28.4, 29.71, 30.5, 31.24)
	var fold_in := _beat(t, 18.05, 20.35, 24.6, 25.35)
	mum_pos += Vector3(0.16, 0, 0.23) * fold_in
	# Turn towards Chibi while they talk, keeping the hips over the seats.
	var mum_yaw := -0.30 * _beat(t, 2.0, 4.7, 17.0, 18.2) + 0.29 * fold_in - 1.27 * _beat(t, 24.9, 25.5, 25.7, 26.2)
	mum_yaw += 0.62 * _beat(t, 27.4, 28.25, 28.7, 29.15) + 2.58 * farewell + 0.28 * smoothstep(30.76, 31.3, t)
	var dad_yaw := -0.27 * _beat(t, 2.0, 4.7, 17.0, 18.2) + 1.27 * _beat(t, 24.9, 25.45, 25.66, 26.12) - 1.65 * dad_turn
	var adult_walk := _beat(t, 25.32, 25.86, 28.8, 29.35) + _beat(t, 30.68, 31.04, 31.88, 32.0)
	var seat := 1.0 - smoothstep(25.0, 25.72, t)
	mother.place(mum_pos, mum_yaw, 6.23 * adults_leave + 0.58 * step_back + 2.05 * departure,
		maxf(adult_walk, _beat(t, 29.38, 29.6, 29.96, 30.16)), t, seat, 0.80 * fold_in)
	father.place(dad_pos, dad_yaw, 5.57 * adults_leave + 2.18 * follow, adult_walk, t, seat)
	# Chibi first points out the view, then traces a route on the paper, then
	# quietly tries to speak. Each attempt recedes as the adults turn to work.
	var sharing := sharing_beat(t)
	var attempt: float = sharing.strength
	attempt_count = 0
	for i in 3:
		var at: float = [8.0, 11.7, 15.7][i]
		if t >= at:
			attempt_count = i + 1
	var joke := smoothstep(5.1, 5.8, t) * (1.0 - smoothstep(7.1, 7.7, t))
	var fold_reach := smoothstep(18.0, 18.8, t) * (1.0 - smoothstep(20.3, 21.0, t))
	_place_child(child_pos, child_yaw, sit_child, child_walk, t, maxf(maxf(attempt, fold_reach), trace_lean))
	# Suggest the window with a glance to the side, keeping the reaching
	# hand in front of her shoulder.
	var to_window: float = sharing.window
	var point := sharing_target(t)
	if t >= 11.7 and t <= 14.2:
		_seated_chibi.trace_index(_child_rig, point, trace_lean)
	else:
		_seated_chibi.reach(_child_rig, "hand_r" if t < 10.5 else "hand_l", point, attempt)
	_seated_chibi.reach(_child_rig, "hand_r", Vector3(1.94, 0.82, -4.90), joke)
	var corner := _wrapper_fold.global_position + Vector3.UP * (0.02 + 0.04 * smoothstep(18.8, 20.5, t))
	_seated_chibi.reach(_child_rig, "hand_r", corner, fold_reach)
	var focus := mother.eyes().lerp(father.eyes(), joke)
	focus = focus.lerp(Vector3(4.2, 1.16, -4.90), to_window)
	focus = focus.lerp(Vector3(1.78, 0.79, -4.84), float(sharing.paper))
	focus = focus.lerp(mother.eyes(), float(sharing.mum))
	focus = focus.lerp(father.eyes(), float(sharing.dad))
	focus = focus.lerp(Vector3(1.82, 0.75, -4.93), float(sharing.lower))
	focus = focus.lerp(corner, 0.80 * _beat(t, 17.55, 18.8, 20.3, 21.4))
	# Catch Dad's glance before turning to Mum as the door opens.
	var goodbye := _beat(t, 29.1, 29.65, 31.1, 31.6)
	focus = focus.lerp(father.eyes().lerp(mother.eyes(), smoothstep(29.8, 30.42, t)), goodbye)
	_seated_chibi.look_at(_child_rig, focus, maxf(sit_child, goodbye))
	var play := _beat(t, 6.8, 8.2, 19.0, 21.0)
	var stroke := sin(t * 2.0) * play
	# The open map is already under Chibi's tracing finger. Mum draws it
	# towards herself after the conversation to add the house and clock.
	var write := _beat(t, 20.55, 21.39, 23.07, 23.80)
	var map_turn := smoothstep(19.15, 20.25, t)
	var base := MAP_REST.lerp(WRITING, map_turn)
	var map_yaw := PI * 0.5 * (1.0 - map_turn)
	var ink_progress := clampf((t - 21.4) / 1.6, 0.0, 0.99999) * _ink_segments.size()
	var segment := _ink_segments[mini(int(ink_progress), _ink_segments.size() - 1)]
	var ink_point := Vector2(segment.x, segment.y).lerp(Vector2(segment.z, segment.w), fposmod(ink_progress, 1.0))
	var pen_tip := base + Vector3(0.099 + ink_point.x, 0.003, ink_point.y)
	var pen_rotation := Basis.from_euler(Vector3(0.7, 0.65, 0))
	var pen_at := pen_tip - pen_rotation * Vector3(0, 0.007, 0.072)
	_pen.position = Vector3(2.18, 0.742, -5.1).lerp(pen_at, write) + Vector3.UP * (0.057 * sin(PI * write))
	_pen.basis = Basis.IDENTITY.slerp(pen_rotation, write)
	var take := smoothstep(24.74, 25.52, t)
	mother.carry(take)
	var gaze := Vector3(2.6 + 0.35 * stroke, 0.79, -4.87)
	var toward := gaze.lerp(Vector3(3.05, 1.10, -5.6), joke)
	toward = toward.lerp(pen_tip, fold_in).lerp(Vector3(2.95, 1.26, -0.05), smoothstep(24.8, 25.6, t))
	# Mum catches the first movement in the corner of her eye, then follows
	# Dad back to the plan. Chibi sees the glance and waits for her turn.
	toward = toward.lerp(child_pos + Vector3.UP * 0.92, 0.68 * float(sharing.notice))
	mother.look(to_global(toward.lerp(child_pos + Vector3.UP * 0.92, farewell)), 0.4 + joke * 0.4 + 0.6 * farewell,
		-0.08 * farewell - 0.07 * float(sharing.notice), 0.048 * joke * sin(t * 12.0))
	var dad_gaze := gaze.lerp(Vector3(2.05, 1.1, -5.6), joke).lerp(Vector3(2.95, 1.25, 0), smoothstep(24.7, 26.2, t))
	father.look(to_global(dad_gaze.lerp(child_pos + Vector3.UP * 0.92, dad_turn)), 0.48 + 0.46 * farewell,
		0.09 * farewell, 0.044 * sin(t * 14.0) * joke)
	var chin := _beat(t, 5.3, 6.1, 7.4, 8.2) + _beat(t, 10.5, 11.3, 14.0, 15.0)
	# Keep the other forearm low on the table while she listens.
	var discuss := play * (0.31 + 0.69 * (_beat(t, 6.8, 7.6, 8.0, 8.5)
		+ _beat(t, 9.0, 9.6, 11.2, 12.0) + _beat(t, 13.1, 13.7, 15.3, 16.0)
		+ _beat(t, 16.8, 17.4, 18.6, 19.2)))
	mother.reach("l", to_global(Vector3(2.34 + stroke * 0.12, 0.79 + absf(stroke) * 0.05, -5.27)), maxf(discuss, chin))
	var dad_hand := to_global(Vector3(2.81 - stroke * 0.12,
		0.81 + absf(stroke) * 0.045 + 0.20 * joke, -5.34))
	father.explain("r", dad_hand, to_global(Vector3(2.48, 0.76 + 0.20 * joke, -4.98)) - dad_hand,
		maxf(discuss, joke))
	# Rest her chin on the near hand as she listens. The elbow opens towards
	# the table, and the hand lowers before Mum reaches for the folder.
	var chin_point := mother.eyes() - Vector3.UP * 0.12 - mother.actor.global_basis.x * 0.11 + mother.actor.global_basis.z * 0.022
	mother.reach("r", chin_point, chin, Vector3(-0.90, -0.65, 0.28))
	# Her free hand draws the sheet across the table before she takes the pen.
	var slide_edge := Vector3(0.26, 0.012, lerpf(0.080, -0.080, map_turn))
	var slide_grip := to_global(base + Basis(Vector3.UP, map_yaw) * slide_edge)
	mother.reach("r", slide_grip, _beat(t, 18.25, 18.95, 20.20, 20.65))
	mother.write(_pen.global_transform, _beat(t, 20.03, 20.57, 23.8, 24.1))
	var grab := _beat(t, 24.06, 24.73, 24.78, 25.53)
	mother.reach("r", to_global(BINDER_REST + Vector3(-0.04, 0.058, 0.07)), grab)
	var scoop := smoothstep(24.74, 25.04, t)
	var pick := Vector3(3.18, 0.823, -5.44) + Vector3(0, 0.15, -0.08) * scoop
	father.reach("l", to_global(pick), _beat(t, 24.06, 24.73, 25.04, 25.53))
	_binder.global_transform = global_transform.translated_local(BINDER_REST).interpolate_with(mother.binder(), take)
	_phone.global_transform = global_transform.translated_local(BINDER_REST + Vector3.UP * 0.019).interpolate_with(mother.phone(), take)
	var palm := father.socket("l")
	_keys.rotation.x = take * (1.1 + 0.18 * sin(t * 14))
	var hooked := to_local(palm * KEY_HOOK) - _keys.basis * KEY_RIM
	_keys.position = KEYS_REST.lerp(hooked, smoothstep(24.74, 24.79, t)).lerp(
		to_local(palm.origin), smoothstep(24.95, 25.52, t))
	_binder.visible = _mum.visible
	_phone.visible = _mum.visible
	_keys.visible = _dad.visible
	var fold := smoothstep(24.0, 24.7, t)
	note_on_door = t >= 29.4
	var lift := smoothstep(24.7, 25.46, t)
	var stick := smoothstep(28.54, 29.4, t)
	var carried := base.lerp(mum_pos + Basis(Vector3.UP, mum_yaw) * Vector3(0.08, 1.018, 0.28), lift)
	carried = carried.lerp(DOOR_NOTE, stick)
	_opening.stage.close_door(1.0 - smoothstep(30.46, 31.03, t) + smoothstep(31.83, 32.0, t))
	_note.position = carried
	_note.rotation = Vector3(-PI * 0.5 * smoothstep(28.5, 29.4, t), map_yaw, 0)
	if t >= 29.4:
		var hinge: Node3D = _opening.stage.door_hinge
		var on_door := Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), DOOR_NOTE)
		var closed_hinge := Transform3D(Basis.IDENTITY, Vector3(3.59, 0.02, 0))
		_note.global_transform = hinge.global_transform * closed_hinge.affine_inverse() * on_door
	_panels[0].position = Vector3(0.099, 0, 0)
	_panels[1].position = Vector3(0.099, 0, 0)
	_panels[2].position = Vector3(0.198, 0, 0)
	_panels[0].rotation.z = -PI * fold
	_panels[0].position.y = 0.002 * fold
	_panels[2].rotation.z = PI * fold
	_panels[2].position.y = 0.004 * fold
	_drawing.set_shader_parameter(&"written",clampf((t-21.4)/1.6,.0,1.))
	_wrapper_fold.rotation.x = -0.95 * smoothstep(18.8, 20.5, t)
	# Keep the note in Mum's left hand until it meets the door.
	var edge := _note.to_global(Vector3(0.131, 0.012, 0.05))
	mother.reach("l", edge, _beat(t, 23.92, 24.6, 29.41, 29.81))
	if t > 24.7 and t < 29.4:
		var grip := _beat(t, 24.7, 25.25, 29.13, 29.4)
		_note.global_position += (mother.hand("l") - edge) * grip
	mother.goodbye(farewell)
	father.wave("r", farewell, t)
	_seated_chibi.update_face(maxf(joke * 0.85, farewell * 0.55), maxf(attempt * 0.60, fold_reach * 0.45), t)
	_update_goodbye_shoe(t)
	_update_captions(t)
	_camera(t)


static func _beat(t: float, a: float, b: float, c: float, d: float) -> float:
	return smoothstep(a, b, t) * (1.0 - smoothstep(c, d, t))


## Targets are in room space. The near wrapper stays within the seated reach.
static func sharing_target(t: float) -> Vector3:
	if t < 10.5:
		return Vector3(1.86, 0.92, -4.94).lerp(Vector3(2.00, 1.08, -4.77), float(sharing_beat(t).window))
	if t < 15.5:
		var trace := smoothstep(12.15, 13.40, t)
		return Vector3(1.738 + 0.046 * trace, 0.755, -5.041 + 0.038 * trace)
	return Vector3(1.70, 1.035, -4.86).lerp(Vector3(1.91, 0.80, -4.98), smoothstep(16.65, 17.65, t))

## Separate holds let the child point, trace, then try a quieter word.
## The same curves drive her hands, gaze and the adults' brief response.
static func sharing_beat(t: float) -> Dictionary:
	var first := _beat(t, 8.0, 8.65, 9.65, 10.5)
	var second := _beat(t, 11.7, 12.4, 13.4, 14.2)
	var third := _beat(t, 15.7, 16.35, 16.85, 17.7)
	return {
		"strength": first + 0.75 * second + 0.50 * third,
		"window": _beat(t, 8.45, 9.18, 9.65, 10.5),
		"paper": _beat(t, 11.8, 12.35, 12.8, 13.3),
		"mum": _beat(t, 12.6, 13.12, 13.4, 14.2),
		"dad": _beat(t, 15.8, 16.23, 16.57, 17.12),
		"lower": _beat(t, 16.78, 17.6, 18.0, 18.8),
		"notice": _beat(t, 8.18, 8.52, 8.81, 9.26),
	}

func _path(points: Array, u: float) -> Vector3:
	var total := 0.0
	for i in range(1, points.size()):
		total += (points[i] as Vector3).distance_to(points[i - 1])
	var d := total * clampf(u, 0, 1)
	for i in range(1, points.size()):
		var a: Vector3 = points[i - 1]
		var b: Vector3 = points[i]
		var length := a.distance_to(b)
		if d <= length and length > 0.0001:
			return a.lerp(b, d / length)
		d -= length
	return points[-1]

func _place_child(pos: Vector3, yaw: float, seated: float, walk: float, t: float,
		lean: float = 0.0) -> void:
	_child.position = pos
	_child.rotation.y = yaw
	var rig := _child_rig
	if rig == null:
		return
	rig.reset_bone_poses()
	if walk > 0 and WALK.length > 0:
		var sample := fmod(t * 1.3, WALK.length)
		for track in WALK.get_track_count():
			if WALK.track_get_type(track) != Animation.TYPE_ROTATION_3D:
				continue
			var idx := rig.find_bone(str(WALK.track_get_path(track)).get_slice(":", 1))
			if idx >= 0:
				rig.set_bone_pose_rotation(idx, rig.get_bone_pose_rotation(idx).slerp(WALK.rotation_track_interpolate(track, sample), walk))
	_seated_chibi.pose(rig, seated, lean)

func _camera(t: float) -> void:
	var cam: Camera3D = _opening.sequence_camera
	# The angle separates the child, Mum and Dad across the frame, with the
	# table in front and the kitchen behind them, as in the lunch study.
	var pos := Vector3(3.18, 1.28, -2.76)
	var focus := Vector3(2.25, 1.13, -5.12)
	cam.fov = 32.0
	if t < 2.6:
		# Keep the entering child off the parents' faces. Cut to the table
		# angle once she sits rather than moving through the kitchen counter.
		pos = Vector3(0.55, 1.33, -2.85)
		focus = Vector3(2.65, 1.02, -4.72).lerp(_child.position + Vector3.UP * 0.93, 0.22)
		cam.fov = 72.0
	elif t < 8:
		pass
	elif t < 10.5:
		pos = Vector3(2.50, 1.10, -5.21)
		focus = Vector3(1.44, 1.02, -4.95)
		cam.fov = 56.0
	elif t < 14.25:
		# Look across the near corner, just above the paper. The tabletop
		# otherwise hides the tracing fingers and the child's seated knees.
		pos = Vector3(2.38, 1.22, -4.52)
		focus = Vector3(1.63, 0.91, -4.98)
		cam.fov = 55.0
	elif t < 15.5:
		# Return to the table as she waits for a response.
		pass
	elif t < 17.4:
		pass
	elif t < 20:
		pos = Vector3(3.71, 1.13, -5.22)
		focus = Vector3(1.72, 1.015, -4.95)
		cam.fov = 58.0
	elif t < 24.7:
		pos = Vector3(2.41, 1.28, -4.52)
		focus = WRITING + Vector3(0.15, 0, 0.055)
		cam.fov = 26.0
	elif t < 28.45:
		# See the child in profile as the adults cross towards the door.
		pos = Vector3(1.55, 1.52, -2.65)
		focus = _child.position.lerp((_mum.position + _dad.position) * 0.5, 0.42) + Vector3.UP * 1.0
		cam.fov = 60.0
	else:
		# Cut to the other side of the hall as the map goes on the door.
		# The lower angle separates the child's head from the adults' faces.
		var follow := smoothstep(29.4, 32.0, t)
		pos = Vector3(4.05, 1.43, -3.55).lerp(Vector3(3.85, 1.43, -3.45), follow)
		focus = _child.position.lerp((_mum.position + _dad.position) * 0.5, 0.50) + Vector3.UP * 1.02
		cam.fov = 60.0
	cam.global_position = pos
	cam.look_at(focus, Vector3.UP)
	cam.near = 0.045
	cam.make_current()

## Keep the very same folded sheet on the moving door after the goodbye.
func attach_brochure_to_door() -> void:
	if not is_instance_valid(_note):
		return
	var hinge: Node3D = _opening.stage.door_hinge
	_note.reparent(hinge, true)

func hide_brochure() -> void:
	if is_instance_valid(_note):
		_note.hide()
