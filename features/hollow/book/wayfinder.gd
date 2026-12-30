extends CanvasLayer
## The compass follows Chibi’s view, never the absolute position of a UI
## sprite. One thought owns both the corner of the screen and the marker.
const RIBBON := preload("res://features/hollow/book/ribbon.gd")
const NEEDLE := preload("res://features/hollow/book/needle.gd")
const BOOK := preload("res://ui/menu/journal/pause_journal.gd")
var opening: Node
var thoughts
var ribbon := RIBBON.new()
var compass := NEEDLE.new()
var _size := Vector2.ZERO
var _last_origin := Vector3.INF
var _last_goal := Vector3.INF
var _first_turn := Vector3.ZERO
var _previous_rill := -1

func setup(s: Node,model: RefCounted) -> void:
	layer = 22
	opening = s
	thoughts = model
	add_child(ribbon)
	ribbon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ribbon.journal_requested.connect(func(): opening.book.open_to(BOOK.Page.JOURNAL))
	add_child(compass)
	compass.name = "WoodlandCompass"
	_layout()
	hide()

func _layout() -> void:
	_size = get_viewport().get_visible_rect().size
	var width := clampf(_size.x*.42,266.,552.)
	var height := width*NEEDLE.PLATE.y/NEEDLE.PLATE.x
	compass.size = Vector2(width,height)
	compass.position = Vector2((_size.x-width)*.5,6.)
	var inset := Vector2(14,16)
	if compass.position.x < (322 if _size.x<1100. else 366):
		inset.y = height + 8.
	ribbon.set_inset(inset)

func _input(event: InputEvent) -> void:
	if not visible or opening._is_paused() or opening._leaving:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode==KEY_F1 \
			and not (get_viewport().gui_get_focus_owner() is LineEdit):
		ribbon.toggle_expanded()
		get_viewport().set_input_as_handled()

func _unobstructed() -> bool:
	var route = opening.hollow.route
	if is_instance_valid(route) and is_instance_valid(route.day):
		var view = route.day.get("window_view")
		if is_instance_valid(view) and view.active:
			return false
	if opening._preparing_bank or opening._leaving or opening._is_paused() or opening.photo_choices.previewing() \
			or opening._invitation_frozen or opening.adaptive_actor.hud._world_modal or opening.gear.preparing \
			or opening.home.window_view or opening._read_problem:
		return false
	return opening.phase in [&"wait",&"inside",&"home_complete",&"porch",&"departed",&"small",&"hollow"] \
		and opening.gameplay_camera.is_current() and opening.runner.visible

func advance(dt: float) -> void:
	thoughts.advance(dt)
	var task: Dictionary = thoughts.current
	visible = thoughts._active and not task.is_empty() and _unobstructed()
	if not visible:
		return
	if _size!=get_viewport().get_visible_rect().size:
		_layout()
	var summary := {"title":task.title,"words":task.words,"checklist":task.checklist,
		"urgent":task.urgent,"id":task.id}
	ribbon.present(summary)
	var target: Vector3 = task.point
	compass.visible = target.is_finite()
	if not compass.visible:
		return
	var feet: Vector3 = opening.player_position()
	var look: Vector3 = -opening.gameplay_camera.global_basis.z
	var route = opening.hollow.route
	if opening.phase==&"hollow" and is_instance_valid(route):
		feet = route.traversal.to_local(feet)
		look = route.traversal.global_basis.inverse()*look
	var delta := target - feet
	var gap := Vector2(delta.x,delta.z).length()
	var reached: bool = gap<task.radius and absf(delta.y)<1.95
	var mark := target
	if not reached:
		if opening.phase==&"hollow":
			mark = direction(feet,target,route)
		elif opening.phase in [&"inside",&"home_complete"] and (absf(delta.y)>.75 or feet.z< -6.37):
			mark = _stairs(feet,target)
	var heading := atan2(look.x,-look.z)
	var bearing := atan2(mark.x-feet.x,feet.z-mark.z)-heading
	# A glow means search here. Ordinary destinations quietly hand over
	# to the close interaction prompt.
	compass.visible = not reached or task.search
	if compass.visible:
		compass.orient(bearing,reached and task.search,false,task.title,task.urgent,"",heading)

func direction(feet: Vector3, goal: Vector3, route: Node) -> Vector3:
	if not is_instance_valid(route) or not is_instance_valid(route.day) or not is_instance_valid(route.day.glen):
		return _turns(feet,goal)
	var glen=route.day.glen
	if feet.x<31.48:
		return _turns(feet,glen.GATE if goal.x>31.5 else goal)
	# Once Chibi can walk straight through the opening, aim past it so
	# the arrow never turns back on itself in the middle of the gate.
	var west:=goal.x<=31.5
	if west and feet.x<=32.16 and absf(feet.z-glen.GATE.z)<1.5:
		return Vector3(31.06,2.2,glen.GATE.z)
	var to: Vector3=glen.GATE if west else goal
	var rill: int=glen.record.state.restoration
	# A held camera turn does not need to search the same route every frame.
	if _previous_rill==rill and feet.distance_squared_to(_last_origin)<.025 \
			and to.distance_squared_to(_last_goal)<.008 and _first_turn.distance_squared_to(feet)>.28:
		return _first_turn
	var points: PackedVector3Array=glen.trail_points(feet,to)
	_previous_rill=rill
	_last_origin=feet
	_last_goal=to
	_first_turn=points[0] if not points.is_empty() else to
	return _first_turn

static func _turns(p: Vector3,goal: Vector3) -> Vector3:
	# The bedroom has just one door. Never tell a child to walk through a
	# wall, across the pool or through the inside of the cottage bend.
	if p.z< -39.92 and goal.z> -39.9 and p.x>23.:
		return Vector3(27.,2.2,-39.35)
	if goal.z< -39.9 and goal.x>23. and p.z> -39.2 and p.x>23. and p.x<31.55:
		return Vector3(27.,2.2,-39.9)
	if p.x>31.55 and goal.x<31.45:
		return Vector3(31.25,2.2,-35.4)
	if p.x<31.48 and p.x>23.68 and goal.x>31.62:
		return Vector3(31.67,2.2,-35.4)
	if p.x>23.6 and goal.x<23.6 and p.z< -32.0:
		return Vector3(24.46,2.2,-31.03)
	if p.x<23.6 and goal.x>23.6 and p.x>18.:
		return Vector3(24.46,2.2,-31.03)
	if goal.x>18. and p.x<=18. and p.x>4.:
		return Vector3(18.54,2.2,-31.28)
	if goal.x>4. and p.x<=4. and p.z> -30.:
		return Vector3(1.,2.2,-31.86)
	if goal.distance_squared_to(Vector3(11.85,2.2,-33.85))<.016:
		if p.x>13.4 or p.x<10.3:
			return Vector3(11.8,2.2,-32.39)
	if goal.x<4. and p.x>4. and goal.z> -30.:
		return Vector3(2.,2.2,-31.)
	return goal

# Hall, stair foot, handrail, landing, bedroom door. The closest point on
# the walkable line determines the next turn, even after a look around.
const STAIRS := [
	Vector3(3.,.12,-1.4), Vector3(2.,.12,-2.), Vector3(0.,.12,-5.5),
	Vector3(-4.35,.12,-6.2), Vector3(-4.25,.12,-7.15), Vector3(-3.7,.12,-7.15),
	Vector3(.55,3.1,-7.15), Vector3(1.7,3.1,-6.9),
	Vector3(1.65,3.1,-3.9), Vector3(1.65,3.1,-3.15), Vector3(1.65,3.1,-1.6)]
static func _stairs(p: Vector3,goal: Vector3) -> Vector3:
	var up := goal.y>2.
	var closest := INF
	var mark := goal
	for i in STAIRS.size()-1:
		var a: Vector3 = STAIRS[i]
		var b: Vector3 = STAIRS[i+1]
		var spot := Geometry3D.get_closest_point_to_segment(p,a,b)
		if p.distance_squared_to(spot)<closest:
			closest = p.distance_squared_to(spot)
			var j := i+1 if up else i
			if spot.distance_to(STAIRS[j])<.53:
				j += 1 if up else -1
			mark = STAIRS[j] if j>=0 and j<STAIRS.size() else goal
	return mark
