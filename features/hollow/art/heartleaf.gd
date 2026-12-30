extends RefCounted
## Clover B. Each leaflet is folded about a raised vein, curls back at
## the edge and opens into two lobes with daylight between the leaves.
const Form := preload("res://features/hollow/art/forms.gd")

static func whorl(leaves: Form, rods: Form, at: Vector3, mid: Vector3, tip: Vector3,
		size: float, tilt: Vector3, angle: float, tone: Color, count := 3, large := false) -> void:
	var up := tilt.normalized()
	var axis := Vector3.RIGHT.slide(up).normalized().rotated(up,angle)
	var stem := size*0.065
	rods.path(at,mid,tip,stem*1.74,stem*0.74,tone.lerp(Color("81952b"),.44),15 if large else 7,16 if large else 8,0.088)
	for i in count:
		var ray := axis.rotated(up,TAU*i/count+sin(i*47.2+tip.x)*.036)
		var side := up.cross(ray).normalized()
		var length := size*(1.0+0.07*sin(i*4.612+mid.z*2.5))
		var height := .085+.09*cos(i*7.62+tip.x)
		_heart(leaves,tip,ray,side,up,length,height,tone.lightened(i*0.016),count,large)
	if large:
		rods.oval(tip,Vector3.ONE*stem,Color("b9bf47"))

static func _heart(f: Form, hub: Vector3, ray: Vector3, side: Vector3, up: Vector3,
		r: float, lift: float, green: Color, count: int, large: bool) -> void:
	var cross_steps := 28 if large else 10
	var rows := 17 if large else 8
	var half := 0.76 if count == 3 else .555
	var tint := green.srgb_to_linear()
	for j in rows+1:
		var t := 0.5-0.5*cos(PI*j/rows)
		var swell := pow(maxf(0.0,sin(PI*pow(t,1.35))),0.66)
		var span := half*swell
		var height := .144*sin(t*PI)+t*lift
		for i in cross_steps+1:
			var f_side := float(i)/cross_steps
			var s := f_side*2.0-1.0
			var u := absf(s)
			var lip := u*u
			var cleft := smoothstep(.46,1.,t)*(.135*exp(-22.*s*s)+.14*pow(u,4.0))
			# At t=1 a section is still wide enough to describe both lobes.
			var width := lerpf(span,.378,smoothstep(.71,1.0,t))
			var p := t-cleft
			var bend := (.163*lip-.064*lip*lip + .010*sin(8.25*s+7.*t))*swell
			var drop := .046*absf(s)*t
			var v := ray*p+side*(s*width)+up*(height-bend+drop)
			var normal := (up+side*(s*.43*swell)-ray*(lift+.45*cos(t*PI))).normalized()
			var col := tint.lerp(tint.lightened(.036),u*swell)
			f.put(hub+r*v,normal,col,Vector2(f_side,t))
		if j > 0:
			f.connect_strip(f.vertices.size()-2*(cross_steps+1),cross_steps,true)
