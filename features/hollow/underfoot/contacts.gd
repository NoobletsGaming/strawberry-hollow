extends Node3D
## Use the sole on the ground, rather than the walk or sprint button.
## A sound only exists during a real contact. No timers or save state.

const GROUPS := [
	[],
	[preload("res://features/hollow/underfoot/clay0.wav"), preload("res://features/hollow/underfoot/clay1.wav"), preload("res://features/hollow/underfoot/clay2.wav")],
	[preload("res://features/hollow/underfoot/field0.wav"), preload("res://features/hollow/underfoot/field1.wav"), preload("res://features/hollow/underfoot/field2.wav")],
	[preload("res://features/hollow/underfoot/stone0.wav"), preload("res://features/hollow/underfoot/stone1.wav"), preload("res://features/hollow/underfoot/stone2.wav")],
	[preload("res://features/hollow/underfoot/timber0.wav"), preload("res://features/hollow/underfoot/timber1.wav"), preload("res://features/hollow/underfoot/timber2.wav")],
	[preload("res://features/hollow/underfoot/moss0.wav"), preload("res://features/hollow/underfoot/moss1.wav"), preload("res://features/hollow/underfoot/moss2.wav")]
]
const PITCH := {
	&"kick": preload("res://features/hollow/underfoot/leather.wav"),
	&"post": preload("res://features/hollow/underfoot/upright.wav"),
	&"cord": preload("res://features/hollow/underfoot/cord.wav")
}
const GAINS:=[0.,-24.,-25.,-24.,-26.,-26.5]
var _scene:Node
var _sounds:Array[AudioStreamPlayer3D]=[]
var _foreground:=true
var _recent:=-1
var _variety:=RandomNumberGenerator.new()
var steps:=0
var last:=0
var kicks:=0
var net:=0

func setup(stage: Node)->void:
	_scene=stage
	_variety.seed=32189
	if DisplayServer.get_name()=="headless":return
	for i in 4:
		var voice:=AudioStreamPlayer3D.new()
		voice.name="Contact%d"%i
		voice.unit_size=2.36
		voice.max_distance=14.
		voice.max_db=-13.
		voice.bus=&"SFX"
		voice.panning_strength=.63
		voice.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
		add_child(voice)
		_sounds.append(voice)

func _notification(what:int)->void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT,NOTIFICATION_WM_WINDOW_FOCUS_OUT,NOTIFICATION_APPLICATION_PAUSED,NOTIFICATION_PAUSED]:
		for voice in _sounds:voice.stop()
		if what!=NOTIFICATION_PAUSED:_foreground=false
	elif what in [NOTIFICATION_APPLICATION_FOCUS_IN,NOTIFICATION_WM_WINDOW_FOCUS_IN,NOTIFICATION_APPLICATION_RESUMED]:
		_foreground=true

func _live()->bool:
	return _foreground and is_instance_valid(_scene) and not _scene._leaving and not _scene._is_paused() and not _scene._entry_covered

func _play(index:int,clip:AudioStream,at:Vector3,level:float,pitch:float)->void:
	if _sounds.is_empty():return
	var voice:=_sounds[index]
	voice.global_position=at
	voice.stream=clip
	voice.pitch_scale=pitch
	voice.volume_db=level
	voice.play()

func sole(at:Vector3, foot:int, ground:int, speed:float, running:bool)->void:
	if not _live() or ground<=0 or ground>=GROUPS.size() or speed<.33:return
	var variant:=(_recent+1+_variety.randi_range(0,1))%3
	_recent=variant
	var pitch:=_variety.randf_range(.942,1.054)+(.027 if foot==0 else -.031)
	var level:float=GAINS[ground]+_variety.randf_range(-1.42,1.18)
	level+=1.85 if running else lerpf(-4.7,.0,smoothstep(.33,2.84,speed))
	steps+=1
	last=ground
	_play(foot,GROUPS[ground][variant],at,level,pitch)

func ball(kind:StringName, at:Vector3, speed:float)->void:
	if not _live() or _scene.phase!=&"departed" or speed<.66 or not PITCH.has(kind):return
	var gain:=lerpf(-25.,-15.1,smoothstep(.6,7.,speed))
	if kind==&"kick":
		kicks+=1
	elif kind==&"cord":
		net+=1
		gain+=1.25
	else:
		gain-=1.6
	_play(2 if kind==&"kick" else 3,PITCH[kind],at+Vector3.UP*.14,gain,_variety.randf_range(.917,1.078))
