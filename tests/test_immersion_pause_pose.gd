extends "res://tests/sandboxed_test.gd"
## A real tree pause stops advance() and _process() together. The book can
## open during a hop. It must not leave the answer or its shadow behind.
const LIFE := preload("res://features/hollow/immersion/immersion.gd")
const STEP := preload("res://features/hollow/immersion/verge/sidestep.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var life := LIFE.new()
	life.process_mode = Node.PROCESS_MODE_PAUSABLE
	root.add_child(life)
	life.twig = LIFE.VERGE.new()
	life.twig.setup()
	life.family = LIFE.FAMILY.new()
	life.lights = LIFE.LIGHTS.new()
	life.shelter = LIFE.SHELTER.new()
	life.shelter.setup()
	life.sounds = LIFE.SOUNDS.new()
	life.stream = LIFE.STREAM.new()
	for node: Node in [life.twig, life.family, life.lights, life.shelter, life.sounds, life.stream]:
		life.add_child(node)
	for i in 2:
		var visitor := LIFE.VISITOR.new()
		visitor.setup(LIFE.RISE.MARK + life.twig.perch(i), i)
		visitor.phase = LIFE.VISITOR.Phase.REST
		visitor.feet = visitor.seat
		visitor.yaw = -.67 if i==0 else .67
		life.visitors.append(visitor)
		var bird := LIFE.WREN.new()
		life.add_child(bird)
		bird.setup(i)
		bird.position = visitor.feet
		bird.rotation.y = visitor.yaw
		bird.pose(0., 0., 0., 0., 0., 0., 0., 0., 0.)
		life.birds.append(bird)
	life._active = true
	var failures := 0
	for i in 2:
		var wren := life.birds[i]
		var foot := wren._feet[0].transform
		var body := wren._body.transform
		var wing := wren._wings[0].transform
		life.echo.phase = LIFE.COPYCAT.Phase.HOP
		life.echo.which = i
		life.echo.age = STEP.OUT*(STEP.TAKEOFF + STEP.LAND)*.5
		life.echo.direction = -1. if i==1 else 1.
		life.echo._answer = true
		life._feet = Vector3(19.1, 2.215, -31.8)
		life.echo.present(life.birds,life.visitors)
		life._contacts(0)
		var lift := wren.position.y-life.visitors[i].seat.y
		paused = true
		var cleared: bool = life.echo.phase == LIFE.COPYCAT.Phase.LISTEN and not life.echo._answer \
				and life.echo.which==-1 and not life._feet.is_finite()
		var grounded := wren.position.distance_to(life.visitors[i].seat)<.0001 and \
				foot.is_equal_approx(wren._feet[0].transform) and body.is_equal_approx(wren._body.transform) \
				and wing.is_equal_approx(wren._wings[0].transform)
		var clean: bool = life.twig._bark_material.get_shader_parameter(&"hop")==Vector2.ZERO
		print("Real journal pause, side ",i," lift ",lift," quiet ",cleared," grounded ",grounded," shadow ",clean)
		if not (lift>.12 and cleared and grounded and clean):failures+=1
		paused = false
	life._active = false
	life.free()
	if failures>0:printerr("FAIL: a paused step was carried forwards")
	quit(int(failures>0))
