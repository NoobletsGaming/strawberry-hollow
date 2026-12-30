extends MeshInstance3D
## A single fledgling feather, caught in the old cradle in early autumn.
## Coordinates at the attachment and tip are relative to the bank mark.
const SCRAP := preload("res://features/hollow/immersion/family/remnant.gd")
const SIGHT := preload("res://features/hollow/immersion/wren/sight.gd")
const YEAR := preload("res://features/hollow/immersion/year.gd")
const MARK := preload("res://features/hollow/immersion/rise.gd").MARK
const NAP := preload("res://features/hollow/immersion/family/down.gdshader")
const FIRST := Vector3(-.065,.125,-.023)
const SECOND := Vector3(-.215,.135,-.057)
const TIP := Vector3(-.304,.205,-.102)
const ACROSS := Vector3(-.40,-.78,-.48)
const STEPS := 28
const SPAN := 6
const FLAX := Color("eed4a4")
const HONEY := Color("dca86a")
const BUFF := Color("bf8050")
const RUSSET := Color("975636")
var source_day := -1
var _motion := Vector2.ZERO
var _phase := .0
var _wet := .0
var _veiled := false


static func eligible(year: YEAR, stage: int, flower_day: int) -> bool:
	# A recorded first cross predating the young bird's independent
	# flights is unambiguous after a reload or many years away.
	return year.index==2 and year.day>=0 and year.day<11 and stage in [2,3] \
		and flower_day>=0 and flower_day<year.absolute-year.day-6


static func _basis() -> Basis:
	var axis := TIP.normalized()
	var x := ACROSS.slide(axis).normalized()
	return Basis(x,axis,x.cross(axis))


static func _spine(t: float) -> Vector3:
	return _basis().transposed()*Vector3.ZERO.bezier_interpolate(FIRST,SECOND,TIP,t)


static func _point(t: float, s: float) -> Vector3:
	var x := clampf((t-.16)/.84,.0,1.)
	var hull := pow(maxf(.0,sin(PI*pow(x,.91))),.65)
	var width := (.0011+.068*hull)*(1.+.086*s)
	# Two small separations between barbs. Keep a continuous centre.
	var gap := .0
	if s>.0:
		gap = .24*(1.-smoothstep(.0,.034,absf(x-.607)))
	else:
		gap = .19*(1.-smoothstep(.0,.032,absf(x-.393)))+.14*(1.-smoothstep(.0,.032,absf(x-.75)))
	var u := s*width*(1.-gap*pow(absf(s),3.))
	var curl := -.011*s*s*hull+.004*s*sin(3.8*x)*hull
	var lift := .019*absf(s)*hull*(1.-.26*x)
	return _spine(t)+Vector3(u,lift,curl)


static func _normal(t: float, s: float) -> Vector3:
	var down := _point(minf(1.,t+.001),s)-_point(maxf(.16,t-.001),s)
	var across := _point(t,minf(1.,s+.001))-_point(t,maxf(-1.,s-.001))
	return across.cross(down).normalized()


static func _shade(t: float, s: float) -> Color:
	var a := absf(s)
	var field := FLAX.lerp(BUFF,smoothstep(.18,.60,t))
	var stripe := .45+.55*sin(26.*(t-.043*a)+.6)
	field = field.lerp(RUSSET,.31*stripe*smoothstep(.24,.56,t))
	field = field.lerp(HONEY,.39*a+.23*smoothstep(.66,.93,t))
	return field.lerp(FLAX,.68*smoothstep(.86,1.,t))


static func _filament(builder: SCRAP.MeshBuilder, i: int) -> void:
	var s := 1. if i%2==0 else -1.
	var root := .09+.007*i
	var origin := _spine(root)
	var delta := Vector3(s*(.032+.016*sin(2.53*i)),.042+.016*cos(6.18*i),.009*sin(i))
	var bend := Vector3(.016*s,-.004,.008)
	var side := delta.cross(Vector3.BACK).normalized()
	var start := builder.points.size()
	for k in 5:
		var t := k*.25
		var p := origin+delta*t+bend*sin(PI*t*.84)
		var half := side*(.00028+.0028*(1.-t*t))
		for edge: float in [-1.,1.]:
			builder.vertex(p+edge*half, Vector3.BACK+edge*.17*side,HONEY.lerp(FLAX,.52+.39*t))
	builder.grid(start,4,1)


static func form() -> ArrayMesh:
	var b := SCRAP.MeshBuilder.new()
	for i in STEPS+1:
		var t := .16+.84*float(i)/STEPS
		for j in SPAN+1:
			var s := 2.*float(j)/SPAN-1.
			b.vertex(_point(t,s),_normal(t,s),_shade(t,s))
	b.grid(0,STEPS,SPAN)
	var path := PackedVector3Array()
	var radii := PackedFloat32Array()
	for i in 19:
		var t := .94*float(i)/18.
		path.append(_spine(t))
		radii.append(.00015+.0043*(1.-t))
	b.tube(path,radii,HONEY,FLAX,5)
	for i in 12:
		_filament(b,i)
	return b.mesh()


func seat(rim: SCRAP, stage: int, source: int) -> void:
	if not mesh:
		mesh = form()
		var mat := ShaderMaterial.new()
		mat.shader = NAP
		material_override = mat
		cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		extra_cull_margin = .07
	source_day = source
	position = MARK+rim._section(-2.70,.81,.92,stage)
	basis = _basis()
	_phase = fposmod(float(source)*.79,TAU)
	_wet = .0
	_motion = Vector2.ZERO
	_veiled = false
	visible = true
	_apply()


func empty() -> void:
	source_day = -1
	visible = false


func tip() -> Vector3:
	return position-MARK+TIP+basis*Vector3(_motion.x,.0,_motion.y)


func _apply() -> void:
	set_instance_shader_parameter(&"curl",Vector4(_motion.x,_motion.y,_wet,1./TIP.length()))


func stir(dt: float, air: float, wet: float) -> void:
	if not visible or source_day<0 or not is_finite(dt) or dt<=.0 \
			or not is_finite(air) or not is_finite(wet):
		return
	var wind := clampf(air,.0,1.)
	var step := minf(.12,dt)
	_phase = fposmod(_phase+step*(2.75+1.87*wind),TAU*4.)
	_wet = move_toward(_wet,clampf(wet,.0,1.),step*.49)
	var lean := .006*wind+.008*_wet
	var sway := wind*(1.-.58*_wet)
	var aim := Vector2(lean+.030*sway*sin(_phase),.019*sway*cos(1.25*_phase)+.014*_wet)
	_motion = _motion.lerp(aim,1.-exp(-7.*step))
	_apply()


func lens(eye: Vector3, focus: Vector3) -> void:
	if source_day<0:
		return
	var hide_now := false
	if eye.is_finite() and focus.is_finite() and eye.distance_squared_to(position)<14.:
		var end := eye.lerp(focus,.88)
		var reach := .226 if _veiled else .17
		for u: float in [.0,.4,.83]:
			if SIGHT._crosses(position.lerp(MARK+tip(),u),eye,end,reach):
				hide_now = true
				break
	if _veiled!=hide_now:
		_veiled = hide_now
		visible = not _veiled
