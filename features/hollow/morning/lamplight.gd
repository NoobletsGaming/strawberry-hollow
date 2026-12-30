extends Node3D
## The sun sets once on the way home. After the first waking the same
## sky follows the saved adventure clock, including late-night visits.
var _sun: DirectionalLight3D
var _sky: WorldEnvironment
var _old: Environment
var _haze: Environment
var _energy := 1.0
var _light := Color.WHITE
var canopy_light := 0.
var _umbra := 1.
var _blur := 1.
var _opening: Node
var _chimes: Array[AudioStreamPlayer] = []
var _next := 0
var _song: Array = []
var _slot := 0
const TONES := {
	&"beat": preload("res://assets/audio/grove/SFX_Grove_DewTok.wav"),
	&"leaf": preload("res://assets/audio/grove/SFX_Grove_LeafDrip.wav"),
	&"hush": preload("res://assets/audio/SFX_TowerCloth.wav"),
	&"day": preload("res://assets/audio/grove/SFX_Grove_MorningMurmur.wav"),
	&"call": preload("res://assets/audio/SFX_FlowChime.wav"),
	&"wonder": preload("res://assets/audio/SFX_Chibi_Hmm.wav")
}
const NOTES := {
	&"trail": [[4.33,&"beat",0.78,-17], [4.84,&"beat",1.11,-19]],
	&"reveal": [[0.24,&"leaf",0.78,-17], [1.94,&"call",0.81,-18], [3.58,&"wonder",1.05,-13],
		[4.16,&"beat",0.78,-21], [4.59,&"beat",1.11,-22]],
	&"down": [[0.22,&"hush",0.91,-20], [2.6,&"hush",0.75,-24], [3.7,&"beat",0.69,-23]],
	&"dream": [[0.9,&"leaf",0.87,-26], [2.21,&"day",0.94,-23]],
	&"up": [[0.31,&"beat",0.78,-19], [0.79,&"beat",1.11,-20],
		[1.37,&"beat",1.29,-21], [1.89,&"hush",0.99,-23]],
}

func setup(owner_scene: Node) -> void:
	_opening = owner_scene
	_sun = _opening.get_node("Sun")
	_sky = _opening.get_node("Environment")
	_energy = _sun.light_energy
	_light = _sun.light_color
	_umbra = _sun.shadow_opacity
	_blur = _sun.shadow_blur
	_old = _sky.environment
	_haze = _old.duplicate()
	_sky.environment = _haze
	if DisplayServer.get_name() != "headless":
		for i in 4:
			var p := AudioStreamPlayer.new()
			p.bus = &"SFX"
			add_child(p)
			_chimes.append(p)

func enter(beat: StringName) -> void:
	_next = 0
	_song = NOTES.get(beat, [])

func play(t: float) -> void:
	while _next < _song.size() and t >= float(_song[_next][0]):
		var note: Array = _song[_next]
		_next += 1
		if _chimes.is_empty() or t - float(note[0]) > 0.33:
			continue
		var p := _chimes[_slot]
		_slot = (_slot + 1) % _chimes.size()
		p.stream = TONES[note[1]]
		p.pitch_scale = note[2]
		p.volume_db = note[3]
		p.play()

func set_hour(hour: float, indoors := 0.0, sky: Dictionary = {}) -> float:
	var height := sin((hour - 5.80) * PI / 12.65)
	var sun := smoothstep(-0.15, 0.47, height)
	var embers := smoothstep(-0.42, -0.03, height) * (1.0 - smoothstep(0.04, 0.54, height))
	var eastern := smoothstep(5.2,6.78,hour) * (1.0 - smoothstep(7.3,10.67,hour))
	_sun.light_energy = _energy * (0.155 + sun * 0.845 + embers * 0.19) * (1.0 - 0.36 * indoors * sun)
	_sun.light_color = Color("b1c3ff").lerp(_light, sun).lerp(Color("ff945e"), embers).lerp(Color("ffe0ae"), eastern)
	_haze.ambient_light_color = Color("8895db").lerp(_old.ambient_light_color, sun).lerp(Color("fbc7ab"), embers * 0.61)
	_haze.ambient_light_energy = _old.ambient_light_energy * (0.55 + 0.45 * sun + eastern * 0.19)
	_haze.background_color = Color("252448").lerp(_old.background_color, sun).lerp(Color("ffb289"), embers)
	_haze.fog_light_color = Color("464365").lerp(_old.fog_light_color, sun).lerp(Color("da986f"), embers * 0.72)
	_haze.fog_density = _old.fog_density + 0.0057 * (1.0 - sun)
	# The huge leaves over the path let some light through. Keep the sun
	# directional, with a softer penumbra and a little colour from the moss.
	var cloud:float = sky.get("cloud",.094)
	var mist:float = sky.get("mist",0.)
	var wet:float = sky.get("drizzle",0.)
	var clearing:=1. - clampf(indoors,0.,1.)
	var day:=sun*clearing
	var shade:=clampf(cloud*.72+wet*.28,0.,1.)
	canopy_light = day * (1.-shade) * float(sky.get("sky_exposed",false))
	_sun.shadow_opacity = _umbra * (1.- (.29 + .27*shade)*clearing)
	_sun.shadow_blur = lerpf(_blur,4.72+1.42*shade,clearing)
	_sun.light_energy *= 1. + (.065 - .41*shade)*day
	_sun.light_color = _sun.light_color.lerp(Color("ffefd2"),day*(1.-shade)*.36).lerp(Color("dfedff"),shade*day*.56)
	_haze.ambient_light_color = _haze.ambient_light_color.lerp(Color("ffe6bf"),.28*day*(1.-shade))
	_haze.ambient_light_energy *= 1. + day*(.072 + shade*.165)
	_haze.fog_light_color = _haze.fog_light_color.lerp(Color("c5d4cd"),mist*.52)
	_haze.fog_density += (.0063*mist+.002*wet) * clearing
	return maxf(sun, eastern)

func reset() -> void:
	canopy_light = .0
	if is_instance_valid(_sun):
		_sun.light_energy = _energy
		_sun.light_color = _light
		_sun.shadow_opacity = _umbra
		_sun.shadow_blur = _blur
	if is_instance_valid(_sky):
		_sky.environment = _old
	for p in _chimes:
		p.stop()
