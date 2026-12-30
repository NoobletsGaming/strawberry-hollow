extends "res://tests/test_hollow_goal_walk.gd"
## A close kick is a different sound from dragging the net. Use the real
## story controller and take the ordinary steps leading in and out too.

func _walk()->void:
	var feet=scene.footfalls
	var heard=feet.sounds
	_check(heard.steps==0 and heard.net==0 and heard.kicks==0,"The first frame is silent")
	for p in [Vector3(9.,0,-25.),Vector3(42.,0,-36.),Vector3(78.,0,-21.)]:
		_check(feet._ground(p)==feet.SOIL,"Dirt along the perimeter at %s"%p)
	for p in [Vector3(14.,0,-32.),Vector3(81.,0,-19.),Vector3(75.,0,-12.)]:
		_check(feet._ground(p)==feet.GRASS,"Grass off the path at %s"%p)
	await super._walk()
	_check(heard.steps>4 and heard.steps<40 and heard.last==feet.GRASS,
		"Several shoe contacts in the grass, not one per frame (%s)"%heard.steps)
	_check(heard.kicks==1 and heard.net==1,"One kick, then one sound as the back of the net takes the ball")
	_check(feet.contacts==0,"No sprint bursts in a walk")
	var sounds:int=heard.steps
	for i in 35:await _tick()
	_check(heard.steps==sounds,"Feet go quiet at rest")
	heard._notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	heard.sole(Vector3.ZERO,0,feet.STONE,2.,false)
	heard.ball(&"post",Vector3.ZERO,3.)
	heard.ball(&"kick",Vector3.ZERO,3.)
	_check(heard.steps==sounds and heard.kicks==1,"Focus loss vetoes contact sounds")
	heard._notification(NOTIFICATION_APPLICATION_FOCUS_IN)
	for i in [feet.SOIL,feet.GRASS,feet.STONE,feet.SMALL,feet.WOOD]:
		heard.sole(Vector3.ZERO,0,i,2.,false)
		_check(heard.last==i and heard.GROUPS[i].size()==3 and heard.GROUPS[i][0].get_length()>.14,
			"Corresponding surface %d plays a different sole"%i)
	heard.sole(Vector3.ZERO,0,feet.INSIDE,3.,true)
	_check(heard.steps==sounds+5,"The room and Glen puddle stay on their own soundscapes")
